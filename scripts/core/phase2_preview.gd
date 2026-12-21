extends RefCounted
## Phase 2 준비 미리보기·자동 추천 배치 (PHASE2-CORE-RULES-SPEC §6.1·§7.3) — 순수 함수, 틱/사건 시뮬레이션 없음.
##
## - 전투와 **같은** Synergy.compute_party / CoreRules 함수를 쓰므로 미리보기 값 = 전투 시작 스냅샷이다.
## - UI 는 이 결과만 읽어 그린다(선·배지·말풍선·위협 배율). 규칙을 UI 에 하드코딩하지 않는다.
##
## roster 항목: {entity_id, race_id?, class_id, personality_id?, k, gear:{weapon_id,xp,options}}  (weapon_id 만 있어도 됨)
## slots: {slot_id: entity_id|null}  (6칸 전부 키가 있을 필요는 없다)
## meta: {meta_hp, meta_atk} 랭크(선택)

const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const Synergy = preload("res://scripts/core/phase2_synergy.gd")

var data: Dictionary = {}
var rules
var syn
var enc_by_id: Dictionary = {}
var reg_by_id: Dictionary = {}
var enemy_defs: Dictionary = {}
var ui_text: Dictionary = {}
var _slot_ids: Array = []        # index 오름차순 슬롯 ID


func _init(d: Dictionary) -> void:
	data = d
	rules = CoreRules.new(d)
	syn = Synergy.new(d, rules)
	ui_text = d.get("ui_text", {})
	for e in d["encounters"]:
		enc_by_id[e["id"]] = e
	for r in d["regions"]:
		reg_by_id[r["id"]] = r
	for e in d["enemies"]:
		enemy_defs[e["id"]] = e
	for s in syn.slot_by_index:
		_slot_ids.append(s["id"])


# ───────────────────────── 정규화 ─────────────────────────

## roster+slots → Synergy 가 먹는 정규화 유닛 배열. 오류는 errs 에 쌓는다(DATA_*/PREPARE_BAD_SLOTS).
func normalize(roster: Array, slots: Dictionary, errs: Array) -> Array:
	var by_id: Dictionary = {}
	for i in range(roster.size()):
		var r: Dictionary = roster[i]
		var id: String = str(r.get("entity_id", ""))
		if id == "" or by_id.has(id):
			errs.append({"code": "DATA_DUP_ID", "path": "roster[%d].entity_id" % i, "id": id, "message": "entity_id 없음 또는 중복"})
		by_id[id] = r
	var out: Array = []
	var used: Dictionary = {}
	for sid in _slot_ids:
		var eid = slots.get(sid, null)
		if eid == null:
			continue
		eid = str(eid)
		if not by_id.has(eid):
			errs.append({"code": "PREPARE_BAD_SLOTS", "path": "slots." + sid, "id": eid, "message": "배치된 유닛이 명단에 없음"})
			continue
		if used.has(eid):
			errs.append({"code": "PREPARE_BAD_SLOTS", "path": "slots." + sid, "id": eid, "message": "같은 유닛이 두 칸에 배치됨"})
			continue
		used[eid] = true
		var r: Dictionary = by_id[eid]
		var gear: Dictionary = {}
		if r.has("gear") and typeof(r["gear"]) == TYPE_DICTIONARY:
			gear = r["gear"].duplicate(true)
		if not gear.has("weapon_id"):
			gear["weapon_id"] = str(r.get("weapon_id", ""))
		var opts: Dictionary = {}
		var raw_opts = gear.get("options", {})
		for ok_ in rules.options.keys():
			opts[ok_] = int(raw_opts.get(ok_, 0)) if typeof(raw_opts) == TYPE_DICTIONARY else 0
		gear = {"weapon_id": gear["weapon_id"], "xp": int(gear.get("xp", 0)), "options": opts}
		var cls: String = str(r.get("class_id", ""))
		if not rules.classes.has(cls):
			errs.append({"code": "DATA_BAD_ENUM", "path": "roster." + eid + ".class_id", "id": eid, "message": "알 수 없는 직업 '%s'" % cls})
			continue
		if not rules.weapons.has(gear["weapon_id"]):
			errs.append({"code": "DATA_BAD_ENUM", "path": "roster." + eid + ".gear.weapon_id", "id": eid, "message": "알 수 없는 장비"})
			continue
		syn.check_ids(str(r.get("race_id", "")), str(r.get("personality_id", "")), "roster." + eid, eid, errs)
		# PR8-a: 소질 단위면 종족 없음 · 역할은 무기에서 파생된 기본 역할이어야 한다.
		var talent_id: String = str(r.get("talent_id", ""))
		if talent_id != "":
			if not rules.talents.has(talent_id):
				errs.append({"code": "DATA_BAD_ENUM", "path": "roster." + eid + ".talent_id", "id": eid, "message": "알 수 없는 소질 '%s'" % talent_id})
			if str(r.get("race_id", "")) != "":
				errs.append({"code": "DATA_BAD_ENUM", "path": "roster." + eid + ".race_id", "id": eid, "message": "PR8 단위에는 종족이 없음"})
			if rules.role_id_for_weapon(str(gear["weapon_id"])) != cls:
				errs.append({"code": "DATA_BAD_ENUM", "path": "roster." + eid + ".class_id", "id": eid, "message": "PR8 역할이 무기의 기본 역할과 다름"})
		out.append({"id": eid, "race_id": str(r.get("race_id", "")), "class_id": cls, "personality_id": str(r.get("personality_id", "")),
			"talent_id": talent_id, "accessory_id": str(r.get("accessory_id", "")),
			"k": int(r.get("k", 0)), "slot_id": sid, "gear": gear})
	for eid in by_id.keys():
		if not used.has(eid):
			errs.append({"code": "PREPARE_BAD_SLOTS", "path": "slots", "id": eid, "message": "명단의 유닛이 배치되지 않음"})
	return out


# ───────────────────────── 위협 배율 (표시용) ─────────────────────────

## 해당 전투의 명시적 위협 단계(§4.1). 숨은 보정 없음 — 표시 전용.
func threat(encounter_id: String, n: int, floor_level: int = 0) -> Dictionary:
	if not enc_by_id.has(encounter_id) or n < 1 or n > int(data["constants"]["max_party"]):
		return {}
	var enc: Dictionary = enc_by_id[encounter_id]
	var reg: Dictionary = reg_by_id[enc["region_id"]]
	var sc: Dictionary = rules.party_scale(n)
	# PR8-b: 보스 후 한 층 더(floor_level > 0) — 기존 보스 기준 HP·공격력 누적 강화(엔진과 같은 수식).
	var ef: Dictionary = data.get("pr8", {}).get("extra_floor", {}) if floor_level > 0 else {}
	var hp_mult: int = 100 + int(ef.get("hp_pct_add", 0)) * floor_level
	var dmg_mult: int = 100 + int(ef.get("atk_pct_add", 0)) * floor_level
	var list: Array = []
	var total: int = 0
	for en in enc["enemies"]:
		var proto: Dictionary = enemy_defs[en["enemy_id"]]
		var hp: int = CoreRules.fdiv(rules.enemy_hp(int(en["hp_override"]), n, int(reg["hp_pct"])) * hp_mult, 100)
		total += hp
		list.append({"enemy_id": en["enemy_id"], "label": proto["label"], "slot_id": en["slot_id"], "hp": hp,
			"basic_raw": int(proto["basic_damage"]),
			"basic_shown": CoreRules.fdiv(int(proto["basic_damage"]) * int(sc["enemy_damage_pct"]) * int(reg["damage_pct"]) * dmg_mult, 1000000),
			"special_raw": int(proto["special"]["damage"]),
			"special_shown": CoreRules.fdiv(int(proto["special"]["damage"]) * int(sc["enemy_damage_pct"]) * int(reg["damage_pct"]) * dmg_mult, 1000000)})
	return {"encounter_id": encounter_id, "n": n, "enemy_hp_pct": int(sc["enemy_hp_pct"]), "enemy_damage_pct": int(sc["enemy_damage_pct"]),
		"region_hp_pct": int(reg["hp_pct"]), "region_damage_pct": int(reg["damage_pct"]), "enemies": list, "total_hp": total,
		"floor_level": floor_level, "hp_mult_pct": hp_mult, "dmg_mult_pct": dmg_mult}


# ───────────────────────── 미리보기 ─────────────────────────

## 말풍선/상태 한 줄(준비 미리보기와 전투 중 타일이 같은 함수를 쓴다). u 는 스냅샷 유닛 또는 러너 유닛.
## tick >= 0 이면 다혈질 폭주 중인지(rage_until)도 본다.
func bubble_for(u: Dictionary, tick: int = -1) -> Dictionary:
	var pid: String = str(u.get("personality_id", ""))
	match pid:
		"sociopath":
			if bool(u.get("frenzy", false)):
				return {"kind": "sociopath_frenzy", "text": str(ui_text["sociopath_frenzy"])}
			if bool(u.get("crowded", false)):
				return {"kind": "sociopath_crowded", "text": str(ui_text["sociopath_crowded"])}
			return {"kind": "sociopath_isolated", "text": str(ui_text["sociopath_isolated"])}
		"empath":
			return {"kind": "empath_" + str(u.get("mood", "party")), "text": str(ui_text["empath_" + str(u.get("mood", "party"))])}
		"greedy":
			return {"kind": "greedy_watch", "text": str(ui_text["greedy_watch"])}
		"coward":
			return {"kind": "coward_ready", "text": str(ui_text["coward_ready"])}
		"impulsive":
			if tick >= 0 and tick < int(u.get("rage_until", 0)):
				return {"kind": "impulsive_rage", "text": str(ui_text["impulsive_rage"])}
			return {"kind": "impulsive_ready", "text": str(ui_text["impulsive_ready"])}
		"cautious":
			return {"kind": "cautious_ready", "text": str(ui_text["cautious_ready"])}
	return {"kind": "", "text": ""}


## 점수 계산용 예측 피해/회복(수신 100, 보호막·광란·버프 제외).
func _pred(u: Dictionary) -> Dictionary:
	var sk: Dictionary = rules.skills[u["skill_id"]]
	var basic: int = rules.hit_damage(int(u["a0"]), 100, int(u["atk_pct"]), int(u["skill_extra"]), false, int(u["crowd_factor"]), int(u["row_out"]), 100)
	var one: int = rules.hit_damage(int(u["a0"]), int(sk["damage_coeff"]), int(u["atk_pct"]), int(u["skill_extra"]), true, int(u["crowd_factor"]), int(u["row_out"]), 100)
	var heal: int = 0
	if int(sk["heal_coeff"]) > 0:
		heal = rules.heal_amount(int(u["a0"]), int(sk["heal_coeff"]), int(u["k"]), u["terms"])
	return {"basic": basic, "skill": one * int(sk["hit_count"]), "heal": heal}


## 정책 P 점수(§7.3). party = Synergy.compute_party 결과. 전부 정수.
func score_party(party: Dictionary) -> Dictionary:
	var total: int = 0
	for u in party["units"]:
		var pr: Dictionary = _pred(u)
		total += CoreRules.fdiv(int(u["max_hp"]) * 100, int(u["incoming_pct"]))
		total += 20 * CoreRules.fdiv(int(pr["basic"]) * 20, int(u["basic_ticks"]))
		total += 20 * CoreRules.fdiv(int(pr["skill"]) * 20, int(u["skill_ticks"]))
		total += 10 * CoreRules.fdiv(int(pr["heal"]) * 20, int(u["skill_ticks"]))
	var red: int = 0
	var green_dirs: int = 0
	for e in party["edges"]:
		if e["red"]:
			red += 1
		green_dirs += e["dirs"].size()
	var yellow: int = 0
	for u in party["units"]:
		if bool(u["warn"]):
			yellow += 1
	var score: int = total + 18 * party["badges"].size() + 12 * green_dirs - 20 * red - 12 * yellow
	return {"score": score, "base": total, "badges": party["badges"].size(), "green_directed": green_dirs, "red": red, "yellow": yellow}


## 전체 미리보기. encounter_id 가 "" 이면 위협 정보는 비운다.
func build_preview(roster: Array, slots: Dictionary, meta: Dictionary = {}, encounter_id: String = "") -> Dictionary:
	var errs: Array = []
	var units: Array = normalize(roster, slots, errs)
	if not errs.is_empty():
		return {"ok": false, "errors": errs}
	var party: Dictionary = syn.compute_party(units, meta)
	var sc: Dictionary = score_party(party)
	var out_units: Array = []
	var recruit_add: int = 0
	for u in party["units"]:
		var pr: Dictionary = _pred(u)
		recruit_add += int(u["recruit_candidate_add"])
		out_units.append({
			"id": u["id"], "slot_id": u["slot_id"], "index": u["index"], "row_kind": u["row_kind"], "race_id": u["race_id"],
			"class_id": u["class_id"], "personality_id": u["personality_id"], "k": u["k"], "weapon_id": u["weapon_id"], "g": u["g"],
			"talent_id": str(u.get("talent_id", "")), "accessory_id": str(u.get("accessory_id", "")),
			"skill_id": u["skill_id"], "max_hp": u["max_hp"], "atk_pct": u["atk_pct"], "incoming_pct": u["incoming_pct"],
			"basic_ticks": u["basic_ticks"], "skill_ticks": u["skill_ticks"], "row_out": u["row_out"], "crowd_factor": u["crowd_factor"],
			"isolated": u["isolated"], "crowded": u["crowded"], "frenzy": u["frenzy"], "mood": u["mood"], "alive_neighbors": u["alive_neighbors"],
			"display_attack": u["display_attack"], "collision_atk": u["collision_atk"], "collision_period": u["collision_period"],
			"opp_edges": u["opp_edges"], "red_edges": u["red_edges"], "warn": u["warn"], "row_in": u["row_in"], "row_period": u["row_period"],
			"recruit_candidate_add": u["recruit_candidate_add"], "bubble": bubble_for(u),
			"pred_basic": pr["basic"], "pred_skill": pr["skill"], "pred_heal": pr["heal"]})
	var edges: Array = []
	for e in party["edges"]:
		var kind: String = "neutral"
		if e["red"]:
			kind = "red"
		elif e["green"]:
			kind = "green"
		var c: Dictionary = e.duplicate(true)
		c["kind"] = kind
		edges.append(c)
	var yellow_slots: Array = []
	for u in out_units:
		if bool(u["warn"]):
			yellow_slots.append(u["slot_id"])
	var badges: Array = []
	for b in party["badges"]:
		var lab: String = ""
		if b["axis"] == "race":
			lab = syn.label_of_race(str(b["member_id"]))
		else:
			lab = str(rules.classes[b["member_id"]]["label"])
		badges.append({"id": b["id"], "axis": b["axis"], "member_id": b["member_id"], "label": lab + str(ui_text.get("badge_suffix", "")),
			"hp_pct_add": b["hp_pct_add"], "atk_pct_add": b["atk_pct_add"], "damage_reduction_pct": b["damage_reduction_pct"],
			"skill_atk_pct_add": b["skill_atk_pct_add"], "basic_ticks_add": b["basic_ticks_add"],
			"skill_ticks_add": b["skill_ticks_add"], "heal_pct_add": b["heal_pct_add"]})
	return {"ok": true, "errors": [], "n": units.size(), "units": out_units, "badges": badges, "edges": edges,
		"yellow_slots": yellow_slots, "red_count": sc["red"], "green_directed": sc["green_directed"], "score": sc["score"],
		"score_parts": sc, "recruit_candidate_add": recruit_add, "synergy_mode": party["synergy_mode"],
		"threat": threat(encounter_id, units.size()) if encounter_id != "" else {}}


# ───────────────────────── 자동 추천 배치 §7.3 ─────────────────────────

## 6칸 순열 전수(≤720)로 점수 최대 배치. 동률은 entity_id 오름차순 슬롯 index 벡터 사전순 최소.
## 반환 {ok, placement:{slot_id:entity_id}, vector:[slot index…], score, red, green_directed, yellow, evaluated}
func auto_place(roster: Array, meta: Dictionary = {}, _encounter_id: String = "") -> Dictionary:
	var ids: Array = []
	var by_id: Dictionary = {}
	for r in roster:
		ids.append(str(r["entity_id"]))
		by_id[str(r["entity_id"])] = r
	ids.sort()
	var n: int = ids.size()
	if n < 1 or n > _slot_ids.size():
		return {"ok": false, "errors": [{"code": "PREPARE_BAD_SLOTS", "path": "roster", "id": "", "message": "출전 인원은 1..6"}]}
	var best: Dictionary = {"score": -2147483647, "vector": []}
	var vec: Array = []
	var used: Array = []
	used.resize(_slot_ids.size())
	used.fill(false)
	var counter: Array = [0]
	_search(0, n, ids, by_id, meta, vec, used, best, counter)
	var placement: Dictionary = {}
	for i in range(n):
		placement[_slot_ids[int(best["vector"][i])]] = ids[i]
	return {"ok": true, "placement": placement, "vector": best["vector"], "score": best["score"], "red": best["red"],
		"green_directed": best["green"], "yellow": best["yellow"], "evaluated": counter[0]}


func _search(i: int, n: int, ids: Array, by_id: Dictionary, meta: Dictionary, vec: Array, used: Array, best: Dictionary, counter: Array) -> void:
	if i == n:
		counter[0] += 1
		var units: Array = normalize_fast(ids, by_id, vec)
		var sc: Dictionary = score_party(syn.compute_party(units, meta))
		# 엄격히 클 때만 교체: 순열을 사전순으로 훑으므로 동률이면 먼저 나온(사전순 최소) 배치가 남는다.
		if int(sc["score"]) > int(best["score"]):
			best["score"] = sc["score"]
			best["vector"] = vec.duplicate()
			best["red"] = sc["red"]
			best["green"] = sc["green_directed"]
			best["yellow"] = sc["yellow"]
		return
	for s in range(_slot_ids.size()):
		if used[s]:
			continue
		used[s] = true
		vec.append(s)
		_search(i + 1, n, ids, by_id, meta, vec, used, best, counter)
		vec.pop_back()
		used[s] = false


# ───────────────────────── 80점 초보자 도우미 (PR4a) ─────────────────────────

## 자동 추천 배치(원정 모드 `자동 추천 배치` 버튼)의 기본 휴리스틱. 전수 탐색을 하지 않는다.
##   1) 직업 정석 줄(tavern.standard_rows: 전사·정찰자 앞줄 / 마법사·힐러 뒷줄)로 낮은 칸부터 채운다. 넘치면 반대 줄로.
##   2) 빨간 상극 간선(빨간 X)과 줄 불리(노란 경고)만 줄이도록 두 칸씩 맞바꿔 본다(최대 beginner_passes 번 훑기, 개선될 때만 채택).
## 소시오패스 고립·다혈질 앞열 폭주·방패 미끼·연쇄 순서 최적화 같은 고급 판단은 하지 않는다 → 직접 배치가 더 높은 점수를 낼 수 있다.
## 결정론(입력 순서·난수 없음). 반환 형식은 auto_place 와 같다: {ok, placement, vector, score, red, green_directed, yellow, evaluated}
func auto_place_beginner(roster: Array, meta: Dictionary = {}, _encounter_id: String = "") -> Dictionary:
	var ids: Array = []
	var by_id: Dictionary = {}
	for r in roster:
		ids.append(str(r["entity_id"]))
		by_id[str(r["entity_id"])] = r
	ids.sort()
	var n: int = ids.size()
	if n < 1 or n > _slot_ids.size():
		return {"ok": false, "errors": [{"code": "PREPARE_BAD_SLOTS", "path": "roster", "id": "", "message": "출전 인원은 1..6"}]}
	var std_rows: Dictionary = data["tavern"]["standard_rows"]
	# 줄별 슬롯: index 순(앞1·앞2·앞3 / 뒤1·뒤2·뒤3). 전수 배치와 같은 낮은 칸부터 채워 결과가 예측 가능하다.
	var rows_of: Dictionary = {"F": [], "B": []}
	for sid in _slot_ids:
		rows_of[String(sid).substr(0, 1)].append(sid)
	var want: Dictionary = {"F": [], "B": []}
	for id in ids:
		# PR8-a 단위(소질 있음)는 역할의 preferred_row 로 기본 줄을 정한다(전사·탱커 앞 / 마법사·궁수 뒤).
		var pref: String = ""
		if str(by_id[id].get("talent_id", "")) != "":
			pref = str(rules.role_of_id(str(by_id[id]["class_id"])).get("preferred_row", "F"))
		else:
			pref = str(std_rows.get(str(by_id[id]["class_id"]), "F"))
		want[pref if pref == "B" else "F"].append(id)
	# 넘치는 인원은 반대 줄로
	var cap_f: int = rows_of["F"].size()
	var cap_b: int = rows_of["B"].size()
	while want["F"].size() > cap_f:
		want["B"].append(want["F"].pop_back())
	while want["B"].size() > cap_b:
		want["F"].append(want["B"].pop_back())
	var slot_of_id: Dictionary = {}
	for kind in ["F", "B"]:
		for i in range(want[kind].size()):
			slot_of_id[want[kind][i]] = rows_of[kind][i]
	var evaluated: int = 0
	var cur: Dictionary = _beginner_eval(ids, by_id, slot_of_id, meta)
	evaluated += 1
	var passes: int = int(data["tavern"]["beginner_passes"])
	for _p in range(passes):
		var improved: bool = false
		for i in range(_slot_ids.size()):
			for j in range(i + 1, _slot_ids.size()):
				var trial: Dictionary = _swap_slots(slot_of_id, _slot_ids[i], _slot_ids[j])
				if trial.is_empty():
					continue
				var ev: Dictionary = _beginner_eval(ids, by_id, trial, meta)
				evaluated += 1
				if int(ev["bad"]) < int(cur["bad"]):
					cur = ev
					slot_of_id = trial
					improved = true
		if not improved:
			break
	var placement: Dictionary = {}
	var vec: Array = []
	for id in ids:
		placement[slot_of_id[id]] = id
		vec.append(int(syn.slot_defs[slot_of_id[id]]["index"]))
	var sc: Dictionary = cur["sc"]
	return {"ok": true, "placement": placement, "vector": vec, "score": sc["score"], "red": sc["red"],
		"green_directed": sc["green_directed"], "yellow": sc["yellow"], "evaluated": evaluated}


## 두 칸의 내용을 맞바꾼(또는 빈 칸으로 옮긴) 새 배치. 둘 다 비었으면 {}.
func _swap_slots(slot_of_id: Dictionary, a: String, b: String) -> Dictionary:
	var ida: String = ""
	var idb: String = ""
	for id in slot_of_id.keys():
		if slot_of_id[id] == a:
			ida = id
		elif slot_of_id[id] == b:
			idb = id
	if ida == "" and idb == "":
		return {}
	var out: Dictionary = slot_of_id.duplicate()
	if ida != "":
		out[ida] = b
	if idb != "":
		out[idb] = a
	return out


## 초보자 도우미가 보는 값: 빨간 간선 ×2 + 노란 경고 수(작을수록 좋음). 점수는 보고용.
func _beginner_eval(ids: Array, by_id: Dictionary, slot_of_id: Dictionary, meta: Dictionary) -> Dictionary:
	var vec: Array = []
	for id in ids:
		vec.append(int(syn.slot_defs[slot_of_id[id]]["index"]))
	var party: Dictionary = syn.compute_party(normalize_fast(ids, by_id, vec), meta)
	var sc: Dictionary = score_party(party)
	return {"bad": int(sc["red"]) * 2 + int(sc["yellow"]), "sc": sc}


## 순열 탐색용: 검증 없이 정규화(roster 는 이미 검증됐다고 가정).
func normalize_fast(ids: Array, by_id: Dictionary, vec: Array) -> Array:
	var out: Array = []
	for j in range(ids.size()):
		var r: Dictionary = by_id[ids[j]]
		var gear: Dictionary = r["gear"] if r.has("gear") else {"weapon_id": r.get("weapon_id", ""), "xp": 0, "options": {}}
		if not gear.has("options"):
			gear = {"weapon_id": gear["weapon_id"], "xp": int(gear.get("xp", 0)), "options": {}}
		out.append({"id": ids[j], "race_id": str(r.get("race_id", "")), "class_id": r["class_id"],
			"personality_id": str(r.get("personality_id", "")), "talent_id": str(r.get("talent_id", "")),
			"accessory_id": str(r.get("accessory_id", "")), "k": int(r.get("k", 0)), "slot_id": _slot_ids[int(vec[j])], "gear": gear})
	return out


## 주어진 수동 배치의 점수(자동 배치와 비교용).
func manual_score(roster: Array, slots: Dictionary, meta: Dictionary = {}) -> Dictionary:
	var errs: Array = []
	var units: Array = normalize(roster, slots, errs)
	if not errs.is_empty():
		return {"ok": false, "errors": errs}
	var sc: Dictionary = score_party(syn.compute_party(units, meta))
	sc["ok"] = true
	return sc
