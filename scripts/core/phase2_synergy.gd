extends RefCounted
## Phase 2 조합 규칙 — 종족·직업 2인 배지, 인접 상극, 고립/광란, 성향 반응 후보 (PHASE2-CORE-RULES-SPEC §2·§3)
##
## - Node/SceneTree/delta 를 모르는 순수 로직. 정수 산식만 쓴다(float 변환 금지).
## - 전투 러너(phase2_combat_runner.gd)와 준비 미리보기(phase2_preview.gd)가 **같은 함수**를 호출한다.
##   그래서 "미리보기 값 = 전투 시작 스냅샷"이 구조적으로 보장된다.
## - 수치는 모두 phase2_data.json 에서 읽는다(배지·상극·personality_balance·ui_text).
##
## 파티 유닛(정규화된 입력): {id, race_id, class_id, personality_id, k, slot_id, gear:{weapon_id,xp,options}}
##   race_id/personality_id 가 "" 이면 그 축은 중립(보정·배지·상극·반응 없음).
##   파티 전원이 둘 다 "" 이면 완전 중립 → PR1 과 결과가 100% 같다(배지도 없음).
##
## compute_party(units, meta) 반환:
##   {units:[snap…], by_slot:{slot_id:snap}, badges:[badge…], edges:[edge×7], synergy_mode:bool}
##   snap = 유닛 정적 terms + 시작 시점 동적 상태(고립·광란·인싸 분위기)에서 계산한 스탯.

const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")

var data: Dictionary = {}
var rules                          # CoreRules
var pb: Dictionary = {}            # personality_balance
var consts: Dictionary = {}
var ui_text: Dictionary = {}
var pers: Dictionary = {}          # id -> personality
var pair_of: Dictionary = {}       # personality id -> pair id
var races: Dictionary = {}
var race_conflicts: Array = []
var badges_def: Array = []
var slot_by_index: Array = []
var slot_defs: Dictionary = {}
var edge_list: Array = []          # [[slot_id_a, slot_id_b] × 7], index 오름차순
var neighbors: Dictionary = {}     # slot_id -> [slot_id…] (index 오름차순)


func _init(d: Dictionary, core_rules = null) -> void:
	data = d
	rules = core_rules if core_rules != null else CoreRules.new(d)
	pb = d["personality_balance"]
	consts = d["constants"]
	ui_text = d.get("ui_text", {})
	for p in d["personalities"]:
		pers[p["id"]] = p
	for pr in d["personality_pairs"]:
		pair_of[pr["a"]] = pr["id"]
		pair_of[pr["b"]] = pr["id"]
	for r in d["races"]:
		races[r["id"]] = r
	race_conflicts = d["race_conflicts"]
	# PR8-a: 역할 2인 배지(무기→기본 역할) 4종을 구 배지 목록 뒤에 이어 붙인다.
	# 구 종족/직업 배지는 legacy 단위(race_id/class_id 가 W·M·R·H)에서만 매칭되고,
	# PR8 단위(class_id = 역할 id)는 아래 역할 배지만 매칭한다.
	badges_def = d["badges"] + d.get("pr8", {}).get("role_badges", [])
	slot_by_index.resize(d["slots"].size())
	for s in d["slots"]:
		slot_defs[s["id"]] = s
		slot_by_index[int(s["index"])] = s
	for s in slot_by_index:
		neighbors[s["id"]] = []
	for i in range(slot_by_index.size()):
		for j in range(i + 1, slot_by_index.size()):
			if _adjacent(slot_by_index[i], slot_by_index[j]):
				edge_list.append([slot_by_index[i]["id"], slot_by_index[j]["id"]])
				neighbors[slot_by_index[i]["id"]].append(slot_by_index[j]["id"])
				neighbors[slot_by_index[j]["id"]].append(slot_by_index[i]["id"])
	for k in neighbors.keys():
		neighbors[k].sort_custom(func(x, y): return int(slot_defs[x]["index"]) < int(slot_defs[y]["index"]))


static func _adjacent(a: Dictionary, b: Dictionary) -> bool:
	return absi(int(a["col"]) - int(b["col"])) + absi(int(a["row"]) - int(b["row"])) == 1


# ───────────────────────── 성향·종족 조회 ─────────────────────────

func is_active_personality(pid: String) -> bool:
	return pers.has(pid) and bool(pers[pid].get("enabled", false))


## 활성 성향 ID(데이터 순서). 샘플 파티·UI 목록은 이것만 쓴다.
func active_personality_ids() -> Array:
	var out: Array = []
	for p in data["personalities"]:
		if bool(p.get("enabled", false)):
			out.append(p["id"])
	return out


## 파티 정의의 race_id/personality_id 검사. 있는데 모르는 ID/비활성이면 DATA_BAD_ENUM 오류를 errs 에 추가.
func check_ids(race_id: String, personality_id: String, path: String, id: String, errs: Array) -> void:
	if race_id != "" and not races.has(race_id):
		errs.append({"code": "DATA_BAD_ENUM", "path": path + ".race_id", "id": id, "message": "알 수 없는 종족 '%s'" % race_id})
	if personality_id != "":
		if not pers.has(personality_id):
			errs.append({"code": "DATA_BAD_ENUM", "path": path + ".personality_id", "id": id, "message": "알 수 없는 성향 '%s'" % personality_id})
		elif not is_active_personality(personality_id):
			errs.append({"code": "DATA_BAD_ENUM", "path": path + ".personality_id", "id": id,
				"message": "비활성 성향 '%s' 은 파티에 쓸 수 없음(활성 6종만)" % personality_id})


## 반대 성향 쌍 — 양쪽 모두 활성일 때만 충돌한다(활성 쌍: 소시오패스↔인싸, 다혈질↔침착함).
func opposite(pa: String, pb_id: String) -> bool:
	if pa == "" or pb_id == "" or pa == pb_id:
		return false
	if not is_active_personality(pa) or not is_active_personality(pb_id):
		return false
	return pair_of.get(pa, "x") == pair_of.get(pb_id, "y")


## 종족 상극 atk_penalty (없으면 0). 순서 무관.
func race_penalty(ra: String, rb: String) -> int:
	if ra == "" or rb == "" or ra == rb:
		return 0
	for rc in race_conflicts:
		if (rc["a"] == ra and rc["b"] == rb) or (rc["a"] == rb and rc["b"] == ra):
			return int(rc["atk_penalty"])
	return 0


func has_race_conflict(ra: String, rb: String) -> bool:
	if ra == "" or rb == "" or ra == rb:
		return false
	for rc in race_conflicts:
		if (rc["a"] == ra and rc["b"] == rb) or (rc["a"] == rb and rc["b"] == ra):
			return true
	return false


# ───────────────────────── 2인 배지 §3.1 ─────────────────────────

## 팀 전체 2인 배지(자리 무관). 종류당 1개(2~6명 모두 1회). 표시 순서 = 데이터 순서(종족 → 직업 → PR8 역할).
## 종족·성향 ID·소질 ID 가 하나도 없는 파티(PR1 방식)는 배지 없음.
func active_badges(units: Array) -> Array:
	var mode: bool = false
	for u in units:
		if str(u.get("race_id", "")) != "" or str(u.get("personality_id", "")) != "" or str(u.get("talent_id", "")) != "":
			mode = true
	var out: Array = []
	if not mode:
		return out
	for b in badges_def:
		var n: int = 0
		for u in units:
			var key: String = str(u.get("race_id", "")) if b["axis"] == "race" else str(u.get("class_id", ""))
			if key == b["member_id"]:
				n += 1
		if n >= int(b["min_count"]):
			out.append(b)
	return out


## 활성 배지 효과 합(팀 전원). 키는 CoreRules terms 이름.
func badge_terms(active: Array) -> Dictionary:
	var t: Dictionary = {"badge_hp": 0, "badge_atk": 0, "badge_reduction": 0, "badge_skill": 0,
		"badge_period": 0, "badge_skill_cd": 0, "badge_heal": 0}
	for b in active:
		t["badge_hp"] += int(b["hp_pct_add"])
		t["badge_atk"] += int(b["atk_pct_add"])
		t["badge_reduction"] += int(b["damage_reduction_pct"])
		t["badge_skill"] += int(b["skill_atk_pct_add"])
		t["badge_period"] += int(b["basic_ticks_add"])
		t["badge_skill_cd"] += int(b["skill_ticks_add"])
		t["badge_heal"] += int(b["heal_pct_add"])
	return t


# ───────────────────────── 인접 간선·상극 §3.2 ─────────────────────────

func label_of_race(rid: String) -> String:
	return str(races[rid]["label"]) if races.has(rid) else rid


func label_of_pers(pid: String) -> String:
	return str(pers[pid]["label"]) if pers.has(pid) else pid


## 7개 간선 전부 분석. by_slot: slot_id -> {id, race_id, personality_id}(점유 칸만).
## 간선 항목: {a,b (slot_id), a_id,b_id, occupied, red, blocked, race, opp, socio, race_atk, opp_atk, opp_period,
##             reasons:[{kind,text,atk,period}], green, dirs:[{from_id,to_id,tag}]}
func analyze_edges(by_slot: Dictionary) -> Array:
	var out: Array = []
	for e in edge_list:
		var ua = by_slot.get(e[0], null)
		var ub = by_slot.get(e[1], null)
		var item: Dictionary = {"a": e[0], "b": e[1], "a_id": "" if ua == null else str(ua["id"]), "b_id": "" if ub == null else str(ub["id"]),
			"occupied": ua != null and ub != null, "red": false, "blocked": false, "race": false, "opp": false, "socio": false,
			"race_atk": 0, "opp_atk": 0, "opp_period": 0, "reasons": [], "green": false, "dirs": []}
		if ua != null and ub != null:
			var ra: String = str(ua.get("race_id", ""))
			var rb: String = str(ub.get("race_id", ""))
			var pa: String = str(ua.get("personality_id", ""))
			var pbb: String = str(ub.get("personality_id", ""))
			if has_race_conflict(ra, rb):
				item["race"] = true
				item["race_atk"] = race_penalty(ra, rb)
				item["reasons"].append({"kind": "race", "text": "%s↔%s" % [label_of_race(ra), label_of_race(rb)],
					"atk": int(item["race_atk"]), "period": 0})
			if opposite(pa, pbb):
				item["opp"] = true
				item["opp_atk"] = int(consts["personality_edge_atk"])
				item["opp_period"] = int(consts["personality_edge_period"])
				item["reasons"].append({"kind": "personality", "text": "%s↔%s" % [label_of_pers(pa), label_of_pers(pbb)],
					"atk": int(item["opp_atk"]), "period": int(item["opp_period"])})
			if pa == "sociopath" or pbb == "sociopath":
				item["socio"] = true
				item["reasons"].append({"kind": "sociopath", "text": str(ui_text.get("sociopath_crowded", "")), "atk": 0, "period": 0})
			item["red"] = item["race"] or item["opp"] or item["socio"]
			item["blocked"] = item["red"]
			if not item["red"]:
				for pair in [[ua, ub], [ub, ua]]:
					var x: Dictionary = pair[0]
					var y: Dictionary = pair[1]
					var px: String = str(x.get("personality_id", ""))
					var py: String = str(y.get("personality_id", ""))
					if reaction_capable(px) and reaction_capable(py) and pers[px]["output_tag"] == pers[py]["input_tag"]:
						item["dirs"].append({"from_id": str(x["id"]), "to_id": str(y["id"]), "tag": str(pers[px]["output_tag"])})
				item["green"] = not item["dirs"].is_empty()
		out.append(item)
	return out


## 인접 반응 자격이 있는 성향인가(활성 && 소시오패스 아님). 소시오패스는 고립 자기 반응만 가능.
func reaction_capable(pid: String) -> bool:
	return pid != "" and is_active_personality(pid) and pid != "sociopath"


# ───────────────────────── 파티 계산 (미리보기 = 전투 스냅샷) ─────────────────────────

## units: 정규화된 파티 유닛 배열(slot_id 필수). meta: {meta_hp, meta_atk} 랭크(선택).
func compute_party(units: Array, meta: Dictionary = {}) -> Dictionary:
	var by_slot_min: Dictionary = {}
	for u in units:
		by_slot_min[u["slot_id"]] = u
	var edges: Array = analyze_edges(by_slot_min)
	var active: Array = active_badges(units)
	var bterms: Dictionary = badge_terms(active)
	var snaps: Array = []
	var by_slot: Dictionary = {}
	for u in units:
		# 유닛별 충돌 합산(상한 적용): 종족 벌점 합 + 반대 성향 간선 수 × 8 → 최대 30, 주기 최대 6
		var race_sum: int = 0
		var opp_n: int = 0
		var red_n: int = 0
		for e in edges:
			if e["a_id"] != u["id"] and e["b_id"] != u["id"]:
				continue
			if e["race"]:
				race_sum += int(e["race_atk"])
			if e["opp"]:
				opp_n += 1
			if e["red"]:
				red_n += 1
		var c_atk: int = mini(int(consts["collision_atk_cap"]), race_sum + int(consts["personality_edge_atk"]) * opp_n)
		var c_per: int = mini(int(consts["collision_period_cap"]), int(consts["personality_edge_period"]) * opp_n)
		snaps.append(_build_snap(u, bterms, c_atk, c_per, opp_n, red_n, meta))
	snaps.sort_custom(func(x, y): return int(x["index"]) < int(y["index"]))
	for s in snaps:
		by_slot[s["slot_id"]] = s
	# 시작 시점 동적 상태(고립·광란·분위기)
	for s in snaps:
		apply_dynamic(s, alive_neighbor_count(s["slot_id"], by_slot), false)
	var mode: bool = false
	for u in units:
		if str(u.get("race_id", "")) != "" or str(u.get("personality_id", "")) != "" or str(u.get("talent_id", "")) != "":
			mode = true
	return {"units": snaps, "by_slot": by_slot, "badges": active, "edges": edges, "synergy_mode": mode}


func _build_snap(u: Dictionary, bterms: Dictionary, c_atk: int, c_per: int, opp_n: int, red_n: int, meta: Dictionary) -> Dictionary:
	var cls: Dictionary = rules.classes[u["class_id"]]
	var slot: Dictionary = slot_defs[u["slot_id"]]
	var row_kind: String = String(u["slot_id"]).substr(0, 1)
	var gear: Dictionary = u["gear"]
	var terms: Dictionary = rules.gear_terms(gear)
	var rm: Dictionary = rules.row_mods(u["class_id"], row_kind, gear["weapon_id"])
	terms["row_in"] = rm["incoming_add"]
	terms["row_period"] = rm["period_add"]
	terms["row_skill"] = rules.row_weapon_skill_bonus(str(u["class_id"]), row_kind, str(gear["weapon_id"]))
	var rid: String = str(u.get("race_id", ""))
	var pid: String = str(u.get("personality_id", ""))
	if rid != "":
		terms["race_hp"] = int(races[rid]["hp_pct_add"])
		terms["race_atk"] = int(races[rid]["atk_pct_add"])
		terms["race_period"] = int(races[rid]["basic_ticks_add"])
	for key in bterms.keys():
		terms[key] = int(bterms[key])
	terms["meta_hp"] = int(meta.get("meta_hp", 0))
	terms["meta_atk"] = int(meta.get("meta_atk", 0))
	if pid == "greedy":
		terms["greedy_bonus"] = int(pb["greedy_atk_per_grade"]) * int(terms["g"])
	terms["collision_atk"] = c_atk
	terms["collision_period"] = c_per
	var sk: Dictionary = rules.skill_for(u["class_id"], gear["weapon_id"])
	var mhp: int = rules.max_hp(int(cls["hp"]), int(u["k"]), terms)
	return {
		"id": u["id"], "slot_id": u["slot_id"], "index": int(slot["index"]), "col": int(slot["col"]), "row": int(slot["row"]),
		"row_kind": row_kind, "race_id": rid, "class_id": u["class_id"], "personality_id": pid, "k": int(u["k"]),
		"talent_id": str(u.get("talent_id", "")), "accessory_id": str(u.get("accessory_id", "")), "unlocked_classes": u.get("unlocked_classes", []),
		"gear": gear, "weapon_id": gear["weapon_id"], "g": int(terms["g"]), "terms": terms,
		"a0": int(cls["atk"]), "h0": int(cls["hp"]), "p0": int(cls["basic_ticks"]), "skill_id": sk["id"], "skill_cd": int(sk["cd_ticks"]),
		"basic_target": cls["basic_target"], "max_hp": mhp, "hp": mhp,
		"row_out": int(rm["out_pct"]), "row_in": int(rm["incoming_add"]), "row_period": int(rm["period_add"]), "warn": bool(rm["warn"]),
		"skill_extra": rules.skill_extra(terms), "skill_ticks": rules.skill_ticks(int(sk["cd_ticks"]), terms),
		"collision_atk": c_atk, "collision_period": c_per, "opp_edges": opp_n, "red_edges": red_n,
		"recruit_candidate_add": int(pers[pid].get("recruit_candidate_add", 0)) if pid != "" else 0,
		# 동적(apply_dynamic 이 채움)
		"atk_pct": 100, "incoming_pct": 100, "crowd_factor": 100, "basic_ticks": int(cls["basic_ticks"]), "display_attack": 0,
		"alive_neighbors": 0, "isolated": false, "crowded": false, "frenzy": false, "mood": "",
	}


## 살아 있는 상하좌우 아군 수(자신 제외, 사망자 제외, 슬롯 고정). units_by_slot: slot_id -> {hp}
func alive_neighbor_count(slot_id: String, units_by_slot: Dictionary) -> int:
	var n: int = 0
	for ns in neighbors[slot_id]:
		if units_by_slot.has(ns) and int(units_by_slot[ns]["hp"]) > 0:
			n += 1
	return n


## 동적 상태(고립/광란/인싸 분위기/다혈질 폭주)를 반영해 u 의 스탯을 다시 계산한다(스펙 §2.2).
## 정적 terms 는 건드리지 않는다. 이미 예약된 next_basic 은 러너가 유지한다(다음 예약에만 적용).
func apply_dynamic(u: Dictionary, alive_neighbors: int, rage_active: bool) -> void:
	var t: Dictionary = u["terms"].duplicate()
	var pid: String = u["personality_id"]
	var isolated: bool = false
	var crowded: bool = false
	var frenzy: bool = false
	var mood: String = ""
	if pid == "sociopath":
		isolated = alive_neighbors == 0
		crowded = not isolated
		if isolated:
			t["isolated_atk"] = int(pb["isolated_atk"])
			t["isolated_period"] = int(pb["isolated_period"])
			var hp: int = int(u["hp"])
			frenzy = hp > 0 and hp * 100 <= int(u["max_hp"]) * int(pb["frenzy_hp_pct"])
			if frenzy:
				t["frenzy_atk"] = int(pb["frenzy_atk"])
				t["frenzy_reduction"] = int(pb["frenzy_reduction"])
	elif pid == "empath":
		if alive_neighbors == 0:
			mood = "lonely"
			t["mood_atk"] = -int(pb["empath_lonely_atk"])
		else:
			mood = "party"
			t["mood_atk"] = int(pb["empath_party_atk"])
	if int(u.get("react_atk", 0)) > 0:
		t["temp_atk"] = int(u["react_atk"])
	if rage_active:
		t["rage_atk"] = int(pb["impulsive_rage_atk"])
		t["rage_incoming"] = int(pb["impulsive_rage_incoming"])
	u["alive_neighbors"] = alive_neighbors
	u["isolated"] = isolated
	u["crowded"] = crowded
	u["frenzy"] = frenzy
	u["mood"] = mood
	u["rage"] = rage_active
	u["dyn_terms"] = t
	u["atk_pct"] = rules.atk_pct(int(u["k"]), t)
	u["incoming_pct"] = rules.incoming_pct(t)
	u["crowd_factor"] = rules.crowd_factor(crowded)
	u["basic_ticks"] = rules.basic_ticks(int(u["p0"]), t)
	u["display_attack"] = rules.display_attack(int(u["a0"]), int(u["atk_pct"]), int(u["crowd_factor"]), int(u["row_out"]))


# ───────────────────────── 성향 반응 후보 §2.3 ─────────────────────────

## 이 유닛이 사건 입력 태그에 반응할 자격이 있는가. (a)(b)(c) 조건. (d)(e) 는 호출 쪽에서 본다.
func can_react(u: Dictionary, tag: String, tick: int) -> bool:
	var pid: String = str(u.get("personality_id", ""))
	if pid == "" or not is_active_personality(pid):
		return false
	if int(u["hp"]) <= 0 or bool(u.get("crowded", false)):
		return false
	if pers[pid]["input_tag"] != tag:
		return false
	return tick >= int(u.get("next_react", 0))


## origin 의 살아 있는 상하좌우 인접 동료 중 적격 후보 index 최소 1명(없으면 {}).
## blocked: 간선 키 "slotA|slotB"(index 오름차순) -> true (종족·성향·소시오패스 충돌 간선)
## reacted: 이 root 에서 이미 반응한 유닛 id -> true
func find_reactor(origin: Dictionary, tag: String, tick: int, by_slot: Dictionary, reacted: Dictionary, blocked: Dictionary) -> Dictionary:
	for ns in neighbors[origin["slot_id"]]:
		if not by_slot.has(ns):
			continue
		var u: Dictionary = by_slot[ns]
		if int(u["hp"]) <= 0 or reacted.has(u["id"]):
			continue
		if blocked.get(edge_key(origin["slot_id"], ns), false):
			continue
		if can_react(u, tag, tick):
			return u
	return {}


func edge_key(sa: String, sb: String) -> String:
	if int(slot_defs[sa]["index"]) <= int(slot_defs[sb]["index"]):
		return sa + "|" + sb
	return sb + "|" + sa


## 간선 분석 결과에서 차단 간선 사전을 만든다(전투 시작 스냅샷, 고정).
func blocked_map(edges: Array) -> Dictionary:
	var m: Dictionary = {}
	for e in edges:
		if e["blocked"]:
			m[edge_key(e["a"], e["b"])] = true
	return m


# ───────────────────────── 욕심쟁이 보상 훅 (PR3 보상 화면이 그대로 호출) ─────────────────────────

## 순수 함수. roster 항목: {entity_id, personality_id, gear:{weapon_id,xp,options}}.
## 로스터에 욕심쟁이가 있고 수령 예정자가 욕심쟁이가 아니면 → 욕심쟁이가 낼름 가져가며
## 템을 받는 대신 자기 현재 장비 xp +1(xp_cap 상한). 그 밖에는 변동 없음.
## 반환 {snatched, greedy_id, recipient_id, drop_consumed, xp_before, xp_after, gear_after, text}
func greedy_snatch(roster: Array, intended_recipient_id: String, drop: Dictionary) -> Dictionary:
	var res: Dictionary = {"snatched": false, "greedy_id": "", "recipient_id": intended_recipient_id, "drop_consumed": false,
		"xp_before": 0, "xp_after": 0, "gear_after": {}, "text": ""}
	var greedy: Dictionary = {}
	for r in roster:
		if str(r.get("personality_id", "")) == "greedy":
			greedy = r
			break
	if greedy.is_empty():
		return res
	var gid: String = str(greedy.get("entity_id", ""))
	res["greedy_id"] = gid
	if gid == intended_recipient_id:
		return res
	var gear: Dictionary = greedy.get("gear", {}).duplicate(true)
	var cap: int = int(data["equipment_progression"]["xp_cap"])
	var xp0: int = int(gear.get("xp", 0))
	var xp1: int = mini(cap, xp0 + 1)
	gear["xp"] = xp1
	res["snatched"] = true
	res["drop_consumed"] = true
	res["xp_before"] = xp0
	res["xp_after"] = xp1
	res["gear_after"] = gear
	res["text"] = str(ui_text.get("greedy_snatch", ""))
	return res
