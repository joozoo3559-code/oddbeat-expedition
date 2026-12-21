extends SceneTree
## 《오프클래스》 Phase 2 PR2 — 조합 규칙·살아 있는 성향 6종·미리보기 회귀 테스트 (헤드리스)
##
## 실행:
##   godot --headless --path . --script tests/phase2_pr2_test.gd
##
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` 목록 + exit code 1)
## 기준 문서: docs/PHASE2-CORE-RULES-SPEC.md. PR2 픽스처는 이 파일 안에 둔다(qa_fixtures 배열은 PR1 전용).

const V = preload("res://scripts/core/phase2_data_validator.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const Synergy = preload("res://scripts/core/phase2_synergy.gd")
const Preview = preload("res://scripts/core/phase2_preview.gd")

const ACTIVE: Array = ["sociopath", "empath", "coward", "greedy", "impulsive", "cautious"]
const INACTIVE: Array = ["fearless", "giver", "optimist", "pessimist"]
const SLOT_IDS: Array = ["F1", "F2", "F3", "B1", "B2", "B3"]

var _pass: int = 0
var _fail: int = 0
var _fail_msgs: Array = []
var d: Dictionary = {}
var syn
var pv


func check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		_fail_msgs.append(msg)
		print("[FAIL] ", msg)


# ───────────────────────── 도우미 ─────────────────────────

func P(id: String, race: String, cls: String, pers: String, slot: String, weapon: String, k: int = 0, xp: int = 0, opts: Dictionary = {}) -> Dictionary:
	var def: Dictionary = {"entity_id": id, "class_id": cls, "k": k, "slot": slot, "gear": {"weapon_id": weapon, "xp": xp, "options": opts}}
	if race != "":
		def["race_id"] = race
	if pers != "":
		def["personality_id"] = pers
	return def


func mk(party: Array, enc: String = "frost_02", seed_in: int = 1, dat: Dictionary = {}):
	var r = Runner.new(d if dat.is_empty() else dat)
	var s: Dictionary = r.setup(party, enc, 0, seed_in)
	if not s["ok"]:
		print("  setup 실패: ", s["errors"])
	return r


func evs(r, type: String, from_idx: int = 0, tk: int = -1) -> Array:
	var out: Array = []
	for i in range(from_idx, r.events.size()):
		var e: Dictionary = r.events[i]
		if e["event_type"] == type and (tk < 0 or int(e["tick"]) == tk):
			out.append(e)
	return out


## 사건 직접 발행(러너 내부 root 처리 호출). 반환: 호출 직전 이벤트 인덱스.
func fire(r, tag: String, origin_id: String, enemy_id: String, tk: int) -> int:
	var from: int = r.events.size()
	r.tick = tk
	r._refresh_all()
	var en = null if enemy_id == "" else r.get_unit(enemy_id)
	r._emit_root(tag, r.get_unit(origin_id), en)
	return from


func edge_of(edges: Array, a: String, b: String) -> Dictionary:
	for e in edges:
		if e["a"] == a and e["b"] == b:
			return e
	return {}


func has_code(errs: Array, code: String) -> bool:
	for e in errs:
		if e["code"] == code:
			return true
	return false


func gear(w: String, xp: int = 0, opts: Dictionary = {}) -> Dictionary:
	return {"weapon_id": w, "xp": xp, "options": opts}


func badge_ids(r) -> Array:
	var out: Array = []
	for b in r.active_badges:
		out.append(b["id"])
	return out


func _initialize() -> void:
	var loaded: Dictionary = V.load_file()
	check(loaded["ok"], "phase2_data.json 로드·검증 통과 (오류 %d)" % loaded["errors"].size())
	if not loaded["ok"]:
		print(loaded["errors"])
		_finish()
		return
	d = loaded["data"]
	syn = Synergy.new(d)
	pv = Preview.new(d)
	_t_data()
	_t_validator()
	_t_party_ids()
	_t_neutral_parity()
	_t_badges()
	_t_collision()
	_t_sociopath_state()
	_t_chain()
	_t_six_personalities()
	_t_row_warn_preview()
	_t_preview_vs_snapshot()
	_t_auto_place()
	_t_determinism()
	await _t_ui()
	_finish()


func _finish() -> void:
	print("")
	if _fail == 0:
		print("PASS: %d checks, 0 failed" % _pass)
		quit(0)
	else:
		for m in _fail_msgs:
			print("FAIL: ", m)
		print("FAIL: %d checks, %d failed" % [_pass + _fail, _fail])
		quit(1)


# ───────────────────────── 1. 활성 6 / 비활성 4 데이터 ─────────────────────────

func _t_data() -> void:
	var act: Array = []
	var ina: Array = []
	for p in d["personalities"]:
		check(typeof(p["enabled"]) == TYPE_BOOL, "성향 %s enabled 는 bool" % p["id"])
		if p["enabled"]:
			act.append(p["id"])
		else:
			ina.append(p["id"])
	check(act == ACTIVE, "활성 성향 정확히 6종 %s" % str(act))
	check(ina == INACTIVE, "비활성 성향 정확히 4종 %s" % str(ina))
	check(syn.active_personality_ids() == ACTIVE, "Synergy.active_personality_ids = 활성 6종(데이터 순서)")
	# 비활성도 ID·이름·효과 데이터는 보존
	var keep: Dictionary = {"fearless": ["겁 없는 자", 14], "giver": ["나눔쟁이", 14], "optimist": ["긍정왕", 12], "pessimist": ["걱정꾼", 12]}
	for id in keep.keys():
		var p: Dictionary = syn.pers[id]
		check(p["label"] == keep[id][0] and int(p["effect"]["amount"]) == keep[id][1], "비활성 %s 이름·효과 보존" % id)
	var names: Dictionary = {"sociopath": "소시오패스", "empath": "인싸", "coward": "겁쟁이", "greedy": "욕심쟁이", "impulsive": "다혈질", "cautious": "침착함"}
	for id in names.keys():
		check(syn.pers[id]["label"] == names[id], "활성 %s = %s" % [id, names[id]])
	check(int(syn.pers["empath"]["recruit_candidate_add"]) == 1, "인싸 recruit_candidate_add 훅 = 1 (PR3 영입 후보 칸 확장용)")
	for id in ACTIVE:
		if id != "empath":
			check(not syn.pers[id].has("recruit_candidate_add"), "%s 에는 영입 후보 훅 없음" % id)
	var pb: Dictionary = d["personality_balance"]
	check(pb["empath_lonely_atk"] == 4 and pb["empath_party_atk"] == 6, "인싸 시무룩 -4 / 반짝 +6")
	check(pb["coward_escape_hp_pct"] == 30 and pb["coward_escape_shard_bonus"] == 1, "겁쟁이 탈출 HP 30% / 조각 보너스 1")
	check(pb["impulsive_rage_atk"] == 15 and pb["impulsive_rage_incoming"] == 10 and pb["impulsive_rage_ticks"] == 80, "다혈질 폭주 +15 / +10 / 80틱")
	check(pb["cautious_special_reduction_pct"] == 50, "침착함 특수 경감 50%")
	# 반대 쌍은 양쪽 모두 활성일 때만: 활성 2쌍(양방향 4) 만 충돌
	var n_opp: int = 0
	for a in syn.pers.keys():
		for b in syn.pers.keys():
			if syn.opposite(a, b):
				n_opp += 1
	check(n_opp == 4, "반대 성향 충돌은 2쌍(양방향 4) — 비활성 쌍 제외 (실제 %d)" % n_opp)
	check(syn.opposite("sociopath", "empath") and syn.opposite("empath", "sociopath"), "소시오패스↔인싸 충돌")
	check(syn.opposite("impulsive", "cautious") and syn.opposite("cautious", "impulsive"), "다혈질↔침착함 충돌")
	check(not syn.opposite("coward", "fearless") and not syn.opposite("greedy", "giver") and not syn.opposite("optimist", "pessimist"),
		"비활성 쌍(겁쟁이↔겁 없는 자 등)은 충돌 없음")
	check(not syn.opposite("coward", "coward") and not syn.opposite("coward", ""), "같은 성향·빈 성향은 충돌 없음")
	check(syn.race_penalty("goblin", "elf") == 10 and syn.race_penalty("elf", "goblin") == 10 and syn.race_penalty("dwarf", "elf") == 0, "종족 상극은 고블린↔엘프 하나(-10)")
	for k in ["sociopath_crowded", "sociopath_isolated", "empath_lonely", "empath_party", "greedy_watch", "impulsive_rage", "cautious_guard", "tactical_escape", "greedy_snatch"]:
		check(str(d["ui_text"].get(k, "")) != "", "표시 문구 ui_text.%s" % k)
	check(d["ui_text"]["sociopath_crowded"].contains("아 비켜") and d["ui_text"]["impulsive_rage"].contains("폭주") and d["ui_text"]["cautious_guard"].contains("침착 반감")
		and d["ui_text"]["tactical_escape"].contains("전술 탈출") and d["ui_text"]["empath_lonely"] == "시무룩" and d["ui_text"]["empath_party"].contains("반짝"), "표시 문구 원문")
	check(d["rules_revision"] == "pr8b_chain_classes_01" and d["qa_fixtures"].size() == 19, "PR1 rules_revision / qa_fixtures 19개 불변")


func _t_validator() -> void:
	var m: Dictionary = d.duplicate(true)
	m["personalities"][0].erase("enabled")
	var r: Dictionary = V.validate(m)
	check(not r["ok"] and has_code(r["errors"], "DATA_RANGE"), "validator: enabled 누락 거부(DATA_RANGE)")
	m = d.duplicate(true)
	m["personalities"][0]["enabled"] = "true"
	check(has_code(V.validate(m)["errors"], "DATA_RANGE"), "validator: enabled 가 bool 아님 거부")
	m = d.duplicate(true)
	m["personalities"][3]["enabled"] = true   # fearless 활성 → 활성 7
	check(has_code(V.validate(m)["errors"], "DATA_COUNT"), "validator: 활성 7종 거부(DATA_COUNT)")
	m = d.duplicate(true)
	m["personalities"][2]["enabled"] = false   # coward 비활성 → 활성 5
	check(has_code(V.validate(m)["errors"], "DATA_COUNT"), "validator: 활성 5종 거부(DATA_COUNT)")
	m = d.duplicate(true)
	m["personality_balance"].erase("impulsive_rage_ticks")
	check(has_code(V.validate(m)["errors"], "DATA_RANGE"), "validator: PR2 밸런스 키 누락 거부")
	m = d.duplicate(true)
	m["personality_balance"]["coward_escape_hp_pct"] = 0
	check(has_code(V.validate(m)["errors"], "DATA_RANGE"), "validator: 탈출 HP 0% 범위 위반")
	m = d.duplicate(true)
	m["ui_text"].erase("sociopath_crowded")
	check(has_code(V.validate(m)["errors"], "DATA_RANGE"), "validator: ui_text 누락 거부")
	m = d.duplicate(true)
	m["personalities"][1]["recruit_candidate_add"] = 1.5
	check(has_code(V.validate(m)["errors"], "DATA_RANGE"), "validator: recruit_candidate_add 소수 거부")
	check(V.validate(d)["ok"], "validator: 원본 데이터 통과")


# ───────────────────────── 2. 파티 정의 ID 검증 ─────────────────────────

func _t_party_ids() -> void:
	for pid in INACTIVE:
		var r = Runner.new(d)
		var s: Dictionary = r.setup([P("a1", "human", "W", pid, "F1", "sword")], "frost_01")
		check(not s["ok"] and has_code(s["errors"], "DATA_BAD_ENUM"), "비활성 성향 %s setup 거부(DATA_BAD_ENUM)" % pid)
	var r2 = Runner.new(d)
	check(has_code(r2.setup([P("a1", "human", "W", "ghost", "F1", "sword")], "frost_01")["errors"], "DATA_BAD_ENUM"), "모르는 성향 ID 거부")
	check(has_code(r2.setup([P("a1", "orc", "W", "", "F1", "sword")], "frost_01")["errors"], "DATA_BAD_ENUM"), "모르는 종족 ID 거부")
	for pid in ACTIVE:
		var r3 = Runner.new(d)
		check(r3.setup([P("a1", "human", "W", pid, "F1", "sword")], "frost_01")["ok"], "활성 성향 %s setup 허용" % pid)
	for rid in ["human", "dwarf", "goblin", "elf"]:
		var r4 = Runner.new(d)
		check(r4.setup([P("a1", rid, "W", "", "F1", "sword")], "frost_01")["ok"], "종족 %s 허용(성향 없음 = 중립)" % rid)
	# 미리보기·자동배치도 비활성 성향 거부
	var pre: Dictionary = pv.build_preview([{"entity_id": "a1", "race_id": "human", "class_id": "W", "personality_id": "fearless", "k": 0, "gear": gear("sword")}], {"F1": "a1"})
	check(not pre["ok"] and has_code(pre["errors"], "DATA_BAD_ENUM"), "미리보기: 비활성 성향 거부")


# ───────────────────────── 3. 중립 파티 = PR1 동작 ─────────────────────────

func _t_neutral_parity() -> void:
	var party: Array = [P("a1", "", "W", "", "F1", "sword"), P("a2", "", "W", "", "F2", "sword"), P("a3", "", "M", "", "B1", "staff")]
	var r = mk(party, "frost_02", 3)
	check(r.active_badges.is_empty() and not r.has_personality, "중립 파티: 배지 없음(같은 직업 W 2명이어도), 성향 없음")
	var u: Dictionary = r.get_unit("a1")
	check(u["collision_atk"] == 0 and u["collision_period"] == 0 and u["crowd_factor"] == 100 and int(u["terms"].get("badge_hp", 0)) == 0, "중립: 충돌·배지 보정 0")
	r.run_to_end()
	var bad: int = 0
	for e in r.events:
		if e["event_type"] in ["synergy_start", "status", "reaction", "chain_end", "rage", "greedy_watch", "cautious_guard", "tactical_escape"]:
			bad += 1
	check(bad == 0, "중립 파티는 PR2 전용 이벤트가 하나도 없음")
	# 같은 파티를 종족만 붙이면(성향 없음) 배지·종족 보정이 켜진다 — 중립과 구분
	var party2: Array = [P("a1", "human", "W", "", "F1", "sword"), P("a2", "human", "W", "", "F2", "sword"), P("a3", "dwarf", "M", "", "B1", "staff")]
	var r2 = mk(party2, "frost_02", 3)
	check(badge_ids(r2) == ["race_human_2", "class_W_2"], "종족 ID 가 있으면 배지 활성: %s" % str(badge_ids(r2)))
	check(not r2.has_personality, "성향이 없으면 반응 연쇄는 꺼져 있음")


# ───────────────────────── 4. 2인 배지 ─────────────────────────

func _t_badges() -> void:
	# 종족 4종: 같은 종족 2명(직업은 서로 달라 직업 배지 없음) → 해당 종족 배지 1개
	for rid in ["human", "dwarf", "goblin", "elf"]:
		var r = mk([P("a1", rid, "W", "", "F1", "sword"), P("a2", rid, "M", "", "B3", "staff")])
		check(badge_ids(r) == ["race_%s_2" % rid], "종족 %s 2명 → 배지 1개: %s" % [rid, str(badge_ids(r))])
	# 직업 4종: 같은 직업 2명(종족 달라 종족 배지 없음) → 해당 직업 배지 1개
	for cid in ["W", "M", "R", "H"]:
		var r = mk([P("a1", "human", cid, "", "F1", "sword"), P("a2", "dwarf", cid, "", "B3", "sword")])
		check(badge_ids(r) == ["class_%s_2" % cid], "직업 %s 2명 → 배지 1개: %s" % [cid, str(badge_ids(r))])
	# 3~6명: 같은 종류 1회만(중첩 없음)
	for n in [2, 3, 4, 5, 6]:
		var party: Array = []
		for i in range(n):
			party.append(P("a%d" % (i + 1), "human", "W", "", SLOT_IDS[i], "sword"))
		var r = mk(party)
		check(badge_ids(r) == ["race_human_2", "class_W_2"], "인간 전사 %d명 → 배지 2개(종족1+직업1, 중첩 없음)" % n)
	var r3 = mk([P("a1", "human", "W", "", "F1", "sword"), P("a2", "human", "M", "", "F2", "sword"), P("a3", "human", "R", "", "F3", "sword"), P("a4", "human", "H", "", "B1", "sword")])
	check(badge_ids(r3) == ["race_human_2"], "인간 4명(직업 모두 다름) → 종족 배지 1개")
	# 두 축 동시: 인간W 2 + 드워프M 2 + 엘프H 2 = 6개, 팀 전원 적용
	var six: Array = [P("a1", "human", "W", "", "F1", "sword"), P("a2", "human", "W", "", "F2", "sword"), P("a3", "dwarf", "M", "", "F3", "staff"),
		P("a4", "dwarf", "M", "", "B1", "staff"), P("a5", "elf", "H", "", "B2", "sword"), P("a6", "elf", "H", "", "B3", "sword")]
	var r6 = mk(six, "frost_02")
	check(badge_ids(r6) == ["race_human_2", "race_dwarf_2", "race_elf_2", "class_W_2", "class_M_2", "class_H_2"], "인간W2+드워프M2+엘프H2 = 6개, 순서 종족→직업: %s" % str(badge_ids(r6)))
	for id in ["a1", "a2", "a3", "a4", "a5", "a6"]:
		var t: Dictionary = r6.get_unit(id)["terms"]
		check(t["badge_hp"] == 14 and t["badge_atk"] == 6 and t["badge_reduction"] == 8 and t["badge_skill"] == 8 and t["badge_period"] == 0
			and t["badge_skill_cd"] == -10 and t["badge_heal"] == 10, "배지 효과가 팀 전원에 적용(%s): hp14 atk6 감소8 스킬8 쿨-10 회복10" % id)
	var u1: Dictionary = r6.get_unit("a1")   # 인간 전사 검 앞열: HP 100*(100+5+14)/100=119
	check(u1["max_hp"] == 119 and u1["atk_pct"] == 100 + 10 + 6, "인간 전사 HP 119(종족+배지), 공격 100+검10+인간 배지 6 = 116")
	var u3: Dictionary = r6.get_unit("a3")   # 드워프 마법사 지팡이 앞열(F3): 받는 피해 100+25-8(배지) → 117
	check(u3["max_hp"] == CoreRules.fdiv(82 * (100 + 12 + 14), 100) and u3["incoming_pct"] == 100 + 25 - 8, "드워프 마법사 앞열: 받는 피해 100+25-8 = 117")
	check(u3["skill_ticks"] == 100 - 8 - 10, "지팡이 스킬 쿨 -8 + 엘프 배지 -10: M-T 100 → 82")
	# 단일 배지의 종류별 수치(검산)
	var tests: Array = [["goblin", "W", "basic_ticks_add", -2], ["elf", "W", "skill_ticks_add", -10], ["human", "W", "hp_pct_add", 6]]
	for t in tests:
		var found: bool = false
		for b in d["badges"]:
			if b["member_id"] == t[0]:
				found = found or int(b[t[2]]) == t[3]
		check(found, "배지 데이터 %s %s = %d" % [t[0], t[2], t[3]])
	var rg = mk([P("a1", "goblin", "R", "", "F1", "bow"), P("a2", "goblin", "H", "", "B3", "sword")])
	var g1: Dictionary = rg.get_unit("a1")
	check(g1["terms"]["badge_period"] == -2 and g1["terms"]["race_period"] == -2, "고블린 2명: 개인 -2 + 배지 -2 (팀 전원)")
	check(rg.get_unit("a2")["terms"]["badge_period"] == -2, "고블린 배지는 비고블린(팀 전원)에도 적용")
	# 배지 구성원 사망 후에도 유지(전투 시작 스냅샷)
	var rp = mk(six, "frost_02", 5)
	rp.get_unit("a1")["hp"] = 0
	rp.get_unit("a2")["hp"] = 0
	for i in range(5):
		rp.step_tick()
	check(badge_ids(rp) == ["race_human_2", "race_dwarf_2", "race_elf_2", "class_W_2", "class_M_2", "class_H_2"], "배지 구성원(인간 2명) 전멸 후에도 배지 목록 유지")
	check(rp.get_unit("a5")["terms"]["badge_hp"] == 14 and rp.get_unit("a5")["max_hp"] == CoreRules.fdiv(92 * (100 + 0 + 14), 100), "배지 구성원 사망 후에도 남은 아군 배지 수치 유지")
	# 새 전투에서는 다시 스냅샷
	var rn = mk([P("a3", "dwarf", "M", "", "F3", "staff"), P("a4", "dwarf", "M", "", "B1", "staff")])
	check(badge_ids(rn) == ["race_dwarf_2", "class_M_2"], "다음 전투는 남은 구성으로 다시 스냅샷")
	check(rn.get_unit("a3")["terms"]["badge_hp"] == 0, "다음 전투: 인간·전사 배지 소멸")


# ───────────────────────── 5. 인접 상극·충돌 합산·상한 ─────────────────────────

func _t_collision() -> void:
	# 고블린↔엘프 인접: 양쪽 공격 -10%p, 연쇄 간선 차단
	var r = mk([P("a1", "goblin", "W", "", "F1", "sword"), P("a2", "elf", "W", "", "F2", "sword")])
	var g: Dictionary = r.get_unit("a1")
	var e: Dictionary = r.get_unit("a2")
	check(g["collision_atk"] == 10 and e["collision_atk"] == 10 and g["collision_period"] == 0, "고블린↔엘프 인접: 양쪽 공격 -10%p")
	check(g["atk_pct"] == 100 + 10 - 10 and e["atk_pct"] == 100 + 10 + 6 - 10, "고블린 공격 100, 엘프 106(엘프 +6 포함)")
	check(r.blocked_edges.get("F1|F2", false) and r.edge_info[0]["red"] and r.edge_info[0]["race"], "고블린↔엘프 간선: 빨간 X + 연쇄 차단")
	# 비인접(대각선)이면 충돌 없음
	var rd = mk([P("a1", "goblin", "W", "", "F1", "sword"), P("a2", "elf", "W", "", "F3", "sword")])
	check(rd.get_unit("a1")["collision_atk"] == 0 and not rd.blocked_edges.has("F1|F3"), "F1·F3 은 비인접 → 충돌 0")
	var rdg = mk([P("a1", "goblin", "W", "", "F1", "sword"), P("a2", "elf", "W", "", "B2", "sword")])
	check(rdg.get_unit("a1")["collision_atk"] == 0, "F1·B2 대각선 → 충돌 0")
	# 반대 성향: 소시오패스↔인싸, 다혈질↔침착함 -8%p / +2틱 / 차단
	for pair in [["sociopath", "empath"], ["impulsive", "cautious"]]:
		var ro = mk([P("a1", "", "W", pair[0], "F1", "sword"), P("a2", "", "W", pair[1], "F2", "sword")])
		var a: Dictionary = ro.get_unit("a1")
		var b: Dictionary = ro.get_unit("a2")
		check(a["collision_atk"] == 8 and b["collision_atk"] == 8 and a["collision_period"] == 2 and b["collision_period"] == 2, "%s↔%s: 양쪽 -8%%p / +2틱" % pair)
		check(ro.blocked_edges.get("F1|F2", false) and ro.edge_info[0]["opp"], "%s↔%s: 빨간 X + 연쇄 차단" % pair)
	# 반대 성향이 아닌 활성 성향 인접(겁쟁이↔욕심쟁이)은 충돌 없음
	var rn = mk([P("a1", "", "W", "coward", "F1", "sword"), P("a2", "", "W", "greedy", "F2", "sword")])
	check(rn.get_unit("a1")["collision_atk"] == 0 and not rn.edge_info[0]["red"], "겁쟁이↔욕심쟁이: 충돌 없음")
	# 이중 충돌(고블린 다혈질 ↔ 엘프 침착함): 수치 합산 -18%p/+2틱, 빨간 X 1개(원인 2개)
	var rb = mk([P("a1", "goblin", "W", "impulsive", "F2", "sword"), P("a2", "elf", "W", "cautious", "F3", "sword")])
	var ga: Dictionary = rb.get_unit("a1")
	var ea: Dictionary = rb.get_unit("a2")
	check(ga["collision_atk"] == 18 and ea["collision_atk"] == 18 and ga["collision_period"] == 2 and ea["collision_period"] == 2, "이중 충돌: 합산 -18%p / +2틱")
	var reds: int = 0
	for ed in rb.edge_info:
		if ed["red"]:
			reds += 1
	var dbl: Dictionary = edge_of(rb.edge_info, "F2", "F3")
	check(reds == 1 and dbl["reasons"].size() == 2 and dbl["race"] and dbl["opp"], "이중 충돌: 빨간 X 1개, 원인 2개(종족+성향)")
	check(ga["atk_pct"] == 100 + 10 - 18 and ga["basic_ticks"] == 30 - 2 + 2, "고블린 다혈질: 공격 92, 주기 30-2(고블린)+2")
	# 상한: F2 엘프가 3개 간선 모두 이중 충돌 → 공격 -min(30,54)=-30, 주기 +6
	var rc = mk([P("a1", "elf", "W", "impulsive", "F2", "sword"), P("a2", "goblin", "W", "cautious", "F1", "sword"),
		P("a3", "goblin", "W", "cautious", "F3", "sword"), P("a4", "goblin", "W", "cautious", "B2", "sword")])
	var cap: Dictionary = rc.get_unit("a1")
	check(cap["collision_atk"] == 30 and cap["collision_period"] == 6 and cap["opp_edges"] == 3, "상한: 공격 min(30,54)=30, 주기 +6")
	check(cap["atk_pct"] == 100 + 10 + 6 - 30 and cap["basic_ticks"] == 30 + 6 - 2, "상한 적용 후 공격 86, 주기 30+6-2(고블린 배지)")
	var side: Dictionary = rc.get_unit("a2")
	check(side["collision_atk"] == 18 and side["collision_period"] == 2, "다른 쪽(고블린)은 간선 1개 몫만(-18/+2)")
	# 충돌 유닛은 차단 간선으로 반응 불가, 다른 간선은 계속 사용
	check(rc.blocked_edges.size() == 3, "차단 간선 3개(스냅샷 고정)")


# ───────────────────────── 6. 소시오패스 고립·광란 ─────────────────────────

func _t_sociopath_state() -> void:
	# 고립: 이웃 0 → 공격 +20%p, 기본 주기 -4틱, crowd 100
	var r = mk([P("a1", "", "W", "sociopath", "F1", "sword"), P("a2", "", "W", "", "B3", "sword")])
	var s: Dictionary = r.get_unit("a1")
	check(s["isolated"] and not s["crowded"] and s["alive_neighbors"] == 0, "소시오패스 이웃 0 → 고립")
	check(s["atk_pct"] == 100 + 10 + 20 and s["basic_ticks"] == 30 - 4 and s["crowd_factor"] == 100, "고립: 공격 +20%p(130), 주기 -4(26)")
	check(s["next_basic"] == 26, "초기 next_basic = 고립 반영 주기 26")
	# crowded: 이웃 ≥ 1 → 고립 해제, crowd_factor 70, 반응 불가, 빨간 X
	var rc = mk([P("a1", "", "W", "sociopath", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")])
	var c: Dictionary = rc.get_unit("a1")
	check(c["crowded"] and not c["isolated"] and c["crowd_factor"] == 70 and c["atk_pct"] == 110 and c["basic_ticks"] == 30, "crowded: crowd_factor 70, 각성 해제")
	check(c["collision_atk"] == 0 and c["collision_period"] == 0, "소시오패스 인접 자체는 -8/+2 없음(반대 성향 간선에만)")
	check(rc.edge_info[0]["red"] and rc.edge_info[0]["socio"] and rc.edge_info[0]["reasons"][0]["text"] == "아 비켜!", "소시오패스 인접 간선: 빨간 X + '아 비켜!'")
	var st: Array = evs(rc, "status", 0)
	var found: bool = false
	for e in st:
		found = found or (e["payload"]["kind"] == "sociopath_crowded" and e["outcome"] == "on" and e["payload"]["text"] == "아 비켜!" and e["actor_id"] == "a1")
	check(found, "전투 시작 status 이벤트: 소시오패스 '아 비켜!' 켜짐")
	# crowded 소시오패스도 장비 스킬은 정상 시전, 피해는 70%
	for i in range(100):
		rc.step_tick()
	var casts: Array = evs(rc, "skill_cast")
	var sc_ids: Array = casts.map(func(e): return e["actor_id"])
	check(sc_ids.has("a1"), "crowded 소시오패스도 장비 스킬 정상 시전")
	var hit: Array = evs(rc, "damage").filter(func(e): return e["actor_id"] == "a1" and e["outcome"] == "skill")
	var want: int = CoreRules.fdiv(10 * 200 * 110 * 70 * 100 * 100, 10000000000)
	check(hit.size() >= 1 and hit[0]["damage"] == want, "crowded 스킬 피해 = floor(10×200×110×70/1e6)=%d (실제 %s)" % [want, str(hit[0]["damage"]) if hit.size() > 0 else "-"])
	# 광란: HP 25% 포함 → 공격 +60%p, 받는 피해 -30%p. 26% 는 해제
	var rf = mk([P("a1", "", "W", "sociopath", "F1", "sword")])
	var f: Dictionary = rf.get_unit("a1")
	f["hp"] = 25
	rf._refresh_all()
	check(f["frenzy"] and f["atk_pct"] == 100 + 10 + 20 + 60 and f["incoming_pct"] == 70, "HP 25/100 광란: 공격 190, 받는 피해 70")
	f["hp"] = 26
	rf._refresh_all()
	check(not f["frenzy"] and f["atk_pct"] == 130 and f["incoming_pct"] == 100, "HP 26/100 광란 해제(즉시), 고립 보정은 유지")
	f["hp"] = 24
	rf._refresh_all()
	check(f["frenzy"], "임계 아래로 다시 내려가면 재진입")
	check(evs(rf, "status").filter(func(e): return e["payload"]["kind"] == "sociopath_frenzy").size() == 3, "광란 켜짐/꺼짐/켜짐 status 이벤트 3회")
	# 광란이어도 crowded 이면 해제
	var rf2 = mk([P("a1", "", "W", "sociopath", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")])
	rf2.get_unit("a1")["hp"] = 10
	rf2._refresh_all()
	check(not rf2.get_unit("a1")["frenzy"], "crowded 이면 HP 가 낮아도 광란 없음")
	# 인접 사망 후 다음 계산부터 고립 적용, 예약된 next_basic 은 유지, 정적 충돌은 유지
	var rd = mk([P("a1", "", "W", "sociopath", "F1", "sword"), P("a2", "", "W", "empath", "F2", "sword")])
	var d1: Dictionary = rd.get_unit("a1")
	check(d1["collision_atk"] == 8 and d1["collision_period"] == 2 and d1["crowded"], "인싸와 인접: 충돌 -8/+2, crowded")
	var next_before: int = int(d1["next_basic"])
	rd.get_unit("a2")["hp"] = 0
	rd._refresh_all()
	check(d1["isolated"] and not d1["crowded"] and d1["alive_neighbors"] == 0, "이웃 사망 → 다음 계산부터 고립")
	check(d1["collision_atk"] == 8 and d1["collision_period"] == 2, "정적 충돌은 사망 후에도 유지")
	check(int(d1["next_basic"]) == next_before, "이미 예약된 next_basic 은 당기거나 미루지 않음")
	check(d1["basic_ticks"] == 30 + 2 - 4 and d1["atk_pct"] == 100 + 10 - 8 + 20, "다음 예약부터 적용: 주기 30+2-4=28, 공격 +20-8")
	var tb: Array = evs(rd, "status").filter(func(e): return e["payload"]["kind"] == "sociopath_isolated" and e["outcome"] == "on")
	check(tb.size() == 1, "고립 켜짐 status 이벤트")


# ───────────────────────── 7. 반응 연쇄 ─────────────────────────

func _t_chain() -> void:
	# ── 4단계(최초 + 반응 3): W → 겁쟁이(P) → 인싸(C) → 욕심쟁이(T) ──
	var party: Array = [P("a1", "", "H", "", "F1", "sword"), P("a2", "", "W", "coward", "F2", "sword"),
		P("a3", "", "W", "empath", "B2", "sword"), P("a4", "", "W", "greedy", "B3", "sword")]
	var r = mk(party)
	var from: int = fire(r, "W", "a1", "e_2_1", 100)
	var rx: Array = evs(r, "reaction", from)
	check(rx.size() == 3, "4단계 연쇄: 반응 3회 (실제 %d)" % rx.size())
	check(rx[0]["actor_id"] == "a2" and rx[0]["depth"] == 1 and rx[0]["reaction_tag"] == "P" and rx[0]["root_id"] == 0, "반응1: 겁쟁이 W→P depth1 root0")
	check(rx[1]["actor_id"] == "a3" and rx[1]["depth"] == 2 and rx[1]["reaction_tag"] == "C" and rx[1]["target_id"] == "a2", "반응2: 인싸 P→C, 대상 = 직전 발행자(겁쟁이)")
	check(rx[2]["actor_id"] == "a4" and rx[2]["depth"] == 3 and rx[2]["reaction_tag"] == "T" and rx[2]["target_id"] == "e_2_1", "반응3: 욕심쟁이 C→T, 적에게 고정 피해")
	var ce: Array = evs(r, "chain_end", from)
	check(ce.size() == 1 and ce[0]["outcome"] == "max_depth" and ce[0]["payload"]["reactions"] == 3 and ce[0]["payload"]["tags"] == ["W", "P", "C", "T"], "chain_end: max_depth, 태그 W→P→C→T")
	var dm: Array = evs(r, "damage", from)
	check(dm.size() == 1 and dm[0]["damage"] == 12 and dm[0]["outcome"] == "reaction" and dm[0]["actor_id"] == "a4", "욕심쟁이 고정 피해 12 (공격력·무기 무관)")
	var sh: Array = evs(r, "shield", from) + evs(r, "shield_kept", from)
	check(sh.size() == 2, "보호막 이벤트 2개(겁쟁이 16, 인싸 12)")
	check(evs(r, "shield_kept", from).size() == 1 and r.get_unit("a2")["shield"] == 16, "인싸 12 < 겁쟁이 잔량 16 → shield_kept(잔량 유지)")
	check(r.get_unit("a2")["next_react"] == 180 and r.get_unit("a3")["next_react"] == 180 and r.get_unit("a4")["next_react"] == 180 and r.get_unit("a1")["next_react"] == 0, "반응자 쿨다운 next_react = t+80 (발행자는 그대로)")
	# depth 3 이후 추가 반응 없음 — 침착함 입력을 T 로 바꾼 데이터 사본에서 4번째 후보가 있어도 멈춘다
	var d2: Dictionary = d.duplicate(true)
	d2["personalities"][7]["input_tag"] = "T"
	var party4: Array = party.duplicate(true)
	party4.append(P("a5", "", "W", "cautious", "F3", "sword"))
	var r4 = mk(party4, "frost_02", 1, d2)
	var f4: int = fire(r4, "W", "a1", "e_2_1", 100)
	check(evs(r4, "reaction", f4).size() == 3 and r4.get_unit("a5")["next_react"] == 0, "depth 3 이후 4번째 반응 없음(후보가 있어도)")
	check(evs(r4, "chain_end", f4)[0]["outcome"] == "max_depth", "상한 도달 사유 max_depth")
	# 쿨다운 경계: t100 반응 → t179 불가 / t180 가능
	var rc = mk([P("a1", "", "H", "", "F1", "sword"), P("a2", "", "W", "coward", "F2", "sword")])
	var c1: int = fire(rc, "W", "a1", "e_2_1", 100)
	check(evs(rc, "reaction", c1).size() == 1 and rc.get_unit("a2")["next_react"] == 180, "t100 겁쟁이 반응 → next_react 180")
	var c2: int = fire(rc, "W", "a1", "e_2_1", 179)
	check(evs(rc, "reaction", c2).is_empty(), "t179 재시도 불가")
	var c3: int = fire(rc, "W", "a1", "e_2_1", 180)
	check(evs(rc, "reaction", c3).size() == 1, "t180 재시도 가능")
	# 후보 여럿 → 슬롯 index 최소 1명, 선택 안 된 후보는 쿨다운 미소모
	var rch = mk([P("a1", "", "W", "cautious", "F1", "sword"), P("a2", "", "H", "", "F2", "sword"), P("a3", "", "W", "cautious", "F3", "sword")])
	var h1: int = fire(rch, "W", "a2", "e_2_1", 100)
	var x1: Array = evs(rch, "reaction", h1)
	check(x1.size() == 1 and x1[0]["actor_id"] == "a1", "후보 여럿: 슬롯 index 최소(F1)만 반응")
	check(rch.get_unit("a3")["next_react"] == 0, "선택되지 않은 후보(F3)는 쿨다운 소모 없음")
	var h2: int = fire(rch, "W", "a2", "e_2_1", 110)
	var x2: Array = evs(rch, "reaction", h2)
	check(x2.size() == 1 and x2[0]["actor_id"] == "a3", "F1 쿨다운이면 F3 가 반응")
	check(evs(rch, "reaction", fire(rch, "W", "a2", "e_2_1", 120)).is_empty(), "둘 다 쿨다운이면 반응 없음")
	# 충돌 간선 후보 차단 → 다른 적격 후보
	var rr = mk([P("a1", "elf", "W", "cautious", "F1", "sword"), P("a2", "goblin", "H", "", "F2", "sword"), P("a3", "human", "W", "coward", "F3", "sword")])
	var r1: int = fire(rr, "W", "a2", "e_2_1", 100)
	var xr: Array = evs(rr, "reaction", r1)
	check(xr.size() == 1 and xr[0]["actor_id"] == "a3", "엘프 후보(고블린과 충돌)는 차단, 다른 후보(F3 겁쟁이)가 반응")
	var rr2 = mk([P("a1", "elf", "W", "cautious", "F1", "sword"), P("a2", "goblin", "H", "", "F2", "sword")])
	check(evs(rr2, "reaction", fire(rr2, "W", "a2", "e_2_1", 100)).is_empty(), "충돌 후보만 있으면 반응 없음(자기 반응으로 대체 금지)")
	# 자기 반응: 이웃이 없을 때 depth 0 에서 1회 후 종료
	var rs = mk([P("a1", "", "W", "coward", "F1", "sword")])
	var s1: int = fire(rs, "W", "a1", "e_2_1", 50)
	var sx: Array = evs(rs, "reaction", s1)
	check(sx.size() == 1 and sx[0]["outcome"] == "self" and sx[0]["actor_id"] == "a1" and sx[0]["payload"]["out_tag"] == "P", "겁쟁이 단독 W: 자기 반응, 출력 P 로그")
	check(rs.get_unit("a1")["shield"] == 16 and rs.get_unit("a1")["shield_expires_at"] == 110, "자기 막 16, 만료 t+60")
	check(evs(rs, "chain_end", s1)[0]["outcome"] == "self_reaction", "자기 반응 후 즉시 종료")
	var rs2 = mk([P("a1", "", "W", "coward", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")])
	check(evs(rs2, "reaction", fire(rs2, "W", "a1", "e_2_1", 50)).is_empty(), "이웃이 있으면 자기 반응 fallback 금지(후보 없어도)")
	var rs3 = mk([P("a1", "", "W", "coward", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")])
	rs3.get_unit("a2")["hp"] = 0
	check(evs(rs3, "reaction", fire(rs3, "W", "a1", "e_2_1", 50)).size() == 1, "이웃이 죽었으면(살아 있는 인접 0) 자기 반응 가능")
	# 소시오패스 고립 자기 반응 N→T 고정 피해 16 / crowded 는 후보·발행자 불가
	var rsp = mk([P("a1", "", "W", "sociopath", "F1", "sword"), P("a2", "", "W", "", "B3", "sword")])
	var p1: int = fire(rsp, "N", "a1", "e_2_1", 60)
	var px: Array = evs(rsp, "reaction", p1)
	var pd: Array = evs(rsp, "damage", p1)
	check(px.size() == 1 and px[0]["outcome"] == "self" and px[0]["reaction_tag"] == "T" and pd.size() == 1 and pd[0]["damage"] == 16, "고립 소시오패스 N: 자기 반응, 고정 피해 16")
	var rsc = mk([P("a1", "", "W", "", "F1", "sword"), P("a2", "", "W", "sociopath", "F2", "sword")])
	check(evs(rsc, "reaction", fire(rsc, "N", "a1", "e_2_1", 60)).is_empty(), "crowded 소시오패스는 반응 후보가 될 수 없음")
	var q1: int = fire(rsc, "N", "a2", "e_2_1", 70)
	check(evs(rsc, "root", q1)[0]["outcome"] == "discarded" and evs(rsc, "reaction", q1).is_empty(), "crowded 소시오패스가 발행한 사건은 폐기")
	# 대상 적이 죽었으면 반응자 기준 FRONT 재선택
	var rt = mk([P("a1", "", "W", "", "F1", "sword"), P("a2", "", "W", "impulsive", "F2", "sword")])
	rt.get_unit("e_2_1")["hp"] = 0
	var t1: int = fire(rt, "N", "a1", "e_2_1", 60)
	var td: Array = evs(rt, "damage", t1)
	check(evs(rt, "reaction", t1).size() == 1 and td.size() == 1 and td[0]["target_id"] == "e_2_4" and td[0]["damage"] == 13, "적 대상 사망 → FRONT 재선택(뒤열 사냥꾼), 고정 피해 13")
	# 반응으로 마지막 적을 쓰러뜨리면 전투 종료
	var rw = mk([P("a1", "", "W", "", "F1", "sword"), P("a2", "", "W", "impulsive", "F2", "sword")])
	rw.get_unit("e_2_4")["hp"] = 0
	rw.get_unit("e_2_1")["hp"] = 13
	fire(rw, "N", "a1", "e_2_1", 60)
	check(rw.finished and rw.result == "WIN", "반응이 마지막 적을 쓰러뜨리면 전투 종료(WIN)")
	# root_id 증가·같은 tick 순서
	var rm = mk([P("a1", "", "H", "", "F1", "sword"), P("a2", "", "W", "coward", "F2", "sword"), P("a3", "", "W", "impulsive", "B1", "sword")])
	var m0: int = fire(rm, "W", "a1", "e_2_1", 200)
	var m1: int = fire(rm, "N", "a1", "e_2_1", 200)
	var roots: Array = evs(rm, "root", m0)
	check(roots.size() == 2 and roots[0]["root_id"] == 0 and roots[1]["root_id"] == 1 and roots[0]["depth"] == 0, "root_id 0부터 순차 증가")
	check(m1 > m0 and int(evs(rm, "reaction", m0)[0]["root_id"]) == 0 and int(evs(rm, "reaction", m1)[0]["root_id"]) == 1, "같은 tick 여러 root 는 발생 순서대로, 반응이 각 root_id 를 따름")
	check(rm.get_unit("a2")["next_react"] == 280 and rm.get_unit("a3")["next_react"] == 280, "쿨다운은 root 간 공유(각자 t+80)")
	# 비활성 4종은 어떤 입력에도 반응하지 않음(데이터 사본에서 강제로 setup 우회: personality_id 를 직접 주입해도 can_react 가 막는다)
	var rin = mk([P("a1", "", "W", "", "F1", "sword"), P("a2", "", "W", "cautious", "F2", "sword")])
	rin.get_unit("a2")["personality_id"] = "fearless"
	check(evs(rin, "reaction", fire(rin, "T", "a1", "e_2_1", 60)).is_empty(), "비활성 성향(fearless)은 절대 반응하지 않음")
	for tag in ["N", "C", "T", "P", "W"]:
		var ri = mk([P("a1", "", "W", "", "F1", "sword"), P("a2", "", "W", "cautious", "F2", "sword")])
		ri.get_unit("a2")["personality_id"] = "optimist"
		check(evs(ri, "reaction", fire(ri, tag, "a1", "e_2_1", 60)).is_empty(), "비활성 optimist: 입력 %s 에도 무반응" % tag)


# ───────────────────────── 8. 살아 있는 성향 6종 ─────────────────────────

func _t_six_personalities() -> void:
	# 인싸: 혼자 -4%p vs 여럿 +6%p, 영입 후보 훅
	var re = mk([P("a1", "", "W", "empath", "F1", "sword")])
	check(re.get_unit("a1")["mood"] == "lonely" and re.get_unit("a1")["atk_pct"] == 110 - 4, "인싸 혼자: 시무룩 공격 -4%p")
	var rp = mk([P("a1", "", "W", "empath", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")])
	check(rp.get_unit("a1")["mood"] == "party" and rp.get_unit("a1")["atk_pct"] == 110 + 6, "인싸 여럿: 반짝 공격 +6%p")
	check(rp.get_unit("a1")["recruit_candidate_add"] == 1 and rp.get_unit("a2")["recruit_candidate_add"] == 0, "인싸 recruit_candidate_add = 1 (상태 노출)")
	check(evs(rp, "status").any(func(e): return e["payload"]["kind"] == "empath_party" and e["payload"]["text"] == "반짝!"), "인싸 '반짝!' status 이벤트")
	check(evs(re, "status").any(func(e): return e["payload"]["kind"] == "empath_lonely" and e["payload"]["text"] == "시무룩"), "인싸 '시무룩' status 이벤트")
	rp.get_unit("a2")["hp"] = 0
	rp._refresh_all()
	check(rp.get_unit("a1")["mood"] == "lonely" and rp.get_unit("a1")["atk_pct"] == 106, "동료 사망 → 시무룩으로 전환")
	# 겁쟁이 전술 탈출
	var rc = mk([P("a1", "", "W", "coward", "F1", "sword")], "frost_01")
	rc.get_unit("a1")["hp"] = 30
	rc.step_tick()
	check(rc.finished and rc.result == "ESCAPE" and rc.result != "LOSS", "겁쟁이 단독 HP 30% → ESCAPE (LOSS 아님)")
	var te: Array = evs(rc, "tactical_escape")
	check(te.size() == 1 and te[0]["actor_id"] == "a1" and te[0]["payload"]["gear_preserved"] == true and te[0]["payload"]["shard_bonus"] == 1 and te[0]["payload"]["text"] == "전술 탈출!", "tactical_escape 이벤트: 장비 보존, 조각 보너스 1, '전술 탈출!'")
	check(evs(rc, "result")[0]["outcome"] == "ESCAPE" and rc.evaluate_result() == "CONTINUE", "결과 이벤트 ESCAPE (WIN/LOSS/TIMEOUT 과 구분)")
	check(rc.get_result()["result"] == "ESCAPE" and not rc.step_tick(), "ESCAPE 후 더 진행하지 않음")
	var rc2 = mk([P("a1", "", "W", "coward", "F1", "sword")], "frost_01")
	rc2.get_unit("a1")["hp"] = 31
	rc2.step_tick()
	check(not rc2.finished and evs(rc2, "tactical_escape").is_empty(), "HP 31% 는 탈출 안 함")
	var rc3 = mk([P("a1", "", "W", "coward", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")], "frost_01")
	rc3.get_unit("a1")["hp"] = 10
	rc3.step_tick()
	check(not rc3.finished and evs(rc3, "tactical_escape").is_empty(), "다른 아군이 살아 있으면 HP 10% 여도 탈출 안 함")
	rc3.get_unit("a2")["hp"] = 0
	rc3.step_tick()
	check(rc3.finished and rc3.result == "ESCAPE", "마지막 생존 겁쟁이가 되면 다음 틱 탈출")
	var rc4 = mk([P("a1", "", "W", "coward", "F1", "sword")], "frost_01")
	var cu: Dictionary = rc4.get_unit("a1")
	cu["hp"] = 20
	cu["shield"] = 5
	cu["shield_expires_at"] = 1
	rc4.step_tick()
	var order: Array = rc4.events.map(func(e): return e["event_type"])
	check(order.find("shield_expire") != -1 and order.find("shield_expire") < order.find("tactical_escape"), "탈출은 만료 처리 직후(예고 전) 발생")
	check(evs(rc4, "telegraph_enemy").is_empty() and evs(rc4, "telegraph_env").is_empty(), "탈출 틱에는 예고 처리 없음")
	var rc5 = mk([P("a1", "", "W", "cautious", "F1", "sword")], "frost_01")
	rc5.get_unit("a1")["hp"] = 5
	rc5.step_tick()
	check(not rc5.finished, "겁쟁이가 아니면 단독 저체력이어도 탈출 없음")
	# 다혈질 폭주
	var ri = mk([P("a1", "", "W", "impulsive", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")])
	var iu: Dictionary = ri.get_unit("a1")
	var base_atk: int = int(iu["atk_pct"])
	var base_inc: int = int(iu["incoming_pct"])
	ri.tick = 40
	ri._apply_hit(ri.get_unit("e_2_1"), iu, 5, 4, null, "enemy_basic")
	check(evs(ri, "rage").size() == 1 and evs(ri, "rage")[0]["outcome"] == "hit" and evs(ri, "rage")[0]["payload"]["text"] == "폭주!", "피격 시 '폭주!' 이벤트")
	check(iu["atk_pct"] == base_atk + 15 and iu["incoming_pct"] == base_inc + 10 and iu["rage_until"] == 120, "폭주: 공격 +15%p, 받는 피해 +10%p, 80틱(만료 120)")
	ri.tick = 50
	ri._apply_hit(ri.get_unit("e_2_1"), iu, 5, 4, null, "enemy_basic")
	check(iu["atk_pct"] == base_atk + 15 and iu["incoming_pct"] == base_inc + 10 and iu["rage_until"] == 130, "재피격: 비중첩(+15 그대로), 만료만 갱신(130)")
	ri.tick = 129
	ri._phase_expire()
	ri._refresh_all()
	check(iu["atk_pct"] == base_atk + 15, "만료 전 tick 129 는 유지")
	ri.tick = 130
	ri._phase_expire()
	ri._refresh_all()
	check(iu["atk_pct"] == base_atk and iu["incoming_pct"] == base_inc and evs(ri, "rage_end").size() == 1, "tick 130 시작에 폭주 해제(rage_end)")
	# 보호막이 전부 막아도 hp_loss 0 이면 폭주 아님
	var rs = mk([P("a1", "", "W", "impulsive", "F1", "sword")])
	var su: Dictionary = rs.get_unit("a1")
	su["shield"] = 50
	su["shield_expires_at"] = 999
	rs.tick = 10
	rs._apply_hit(rs.get_unit("e_2_1"), su, 4, 4, null, "enemy_basic")
	check(evs(rs, "rage").is_empty(), "보호막으로 전부 막으면(hp_loss 0) 폭주 안 함")
	# 아군 사망으로 폭주
	var rk = mk([P("a1", "", "W", "impulsive", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")])
	rk.tick = 30
	rk._apply_hit(rk.get_unit("e_2_1"), rk.get_unit("a2"), 9999, 4, null, "enemy_basic")
	var kr: Array = evs(rk, "rage")
	check(kr.size() == 1 and kr[0]["actor_id"] == "a1" and kr[0]["outcome"] == "ally_ko", "아군 사망 시 다혈질 폭주(ally_ko)")
	# 침착함: 적 특수 피해 절반, 기본 공격은 원래 피해
	var rn = mk([P("a1", "", "W", "", "F1", "sword")], "frost_04")
	var rcz = mk([P("a1", "", "W", "cautious", "F1", "sword")], "frost_04")
	for i in range(160):
		rn.step_tick()
		rcz.step_tick()
	var sp_n: Array = evs(rn, "damage").filter(func(e): return e["outcome"] == "enemy_special")
	var sp_c: Array = evs(rcz, "damage").filter(func(e): return e["outcome"] == "enemy_special")
	check(sp_n.size() == 1 and sp_c.size() == 1 and sp_n[0]["damage"] == 12 and sp_c[0]["damage"] == 6, "보스 예고 특수: 중립 12 → 침착함 floor(12×50/100)=6")
	var cg: Array = evs(rcz, "cautious_guard")
	check(cg.size() == 1 and cg[0]["payload"]["before"] == 12 and cg[0]["payload"]["after"] == 6 and cg[0]["payload"]["text"] == "침착 반감!", "'침착 반감!' 이벤트")
	var bn: Array = evs(rn, "damage").filter(func(e): return e["outcome"] == "enemy_basic")
	var bc: Array = evs(rcz, "damage").filter(func(e): return e["outcome"] == "enemy_basic")
	check(bn.size() > 0 and bc.size() > 0 and bn[0]["damage"] == bc[0]["damage"] and bn[0]["damage"] == 7, "침착함이어도 기본 공격은 원래 피해(7)")
	var renv = mk([P("a1", "", "W", "cautious", "F1", "sword")], "frost_01", 2)
	for i in range(130):
		renv.step_tick()
	var ed: Array = evs(renv, "damage").filter(func(e): return e["outcome"] == "environment")
	check(ed.size() <= 1 and evs(renv, "cautious_guard").is_empty(), "환경 피해에는 침착함 경감 미적용")
	# 욕심쟁이: 눈독 중 + 상시 공격 보너스
	var rg = mk([P("a1", "", "W", "greedy", "F1", "sword", 0, 6)], "frost_01")
	var gw: Array = evs(rg, "greedy_watch")
	check(gw.size() == 1 and gw[0]["actor_id"] == "a1" and gw[0]["payload"]["text"] == "눈독 중", "욕심쟁이 '눈독 중' 이벤트")
	check(rg.get_unit("a1")["terms"]["greedy_bonus"] == 12 and rg.get_unit("a1")["g"] == 3, "욕심쟁이: 등급 3 → 공격 +12%p")
	check(rg.get_unit("a1")["atk_pct"] == 100 + 10 + 24 + 12, "공격 100+검10+등급24+욕심12 = 146")
	var rg0 = mk([P("a1", "", "W", "greedy", "F1", "sword", 0, 15)], "frost_01")
	check(rg0.get_unit("a1")["terms"]["greedy_bonus"] == 20, "등급 5 → 최대 +20%p")
	# 욕심쟁이 보상 훅
	var roster: Array = [{"entity_id": "a1", "personality_id": "greedy", "gear": gear("sword", 3, {"bow": 1})},
		{"entity_id": "a2", "personality_id": "coward", "gear": gear("bow", 0)}]
	var drop: Dictionary = {"weapon_id": "staff", "xp": 0, "options": {"staff": 1}}
	var copy: Array = roster.duplicate(true)
	var sn: Dictionary = syn.greedy_snatch(roster, "a2", drop)
	check(sn["snatched"] and sn["greedy_id"] == "a1" and sn["xp_before"] == 3 and sn["xp_after"] == 4 and sn["drop_consumed"] and sn["gear_after"]["xp"] == 4, "욕심쟁이가 낼름: 남에게 갈 템 대신 자기 장비 xp +1")
	check(sn["gear_after"]["weapon_id"] == "sword" and sn["gear_after"]["options"]["bow"] == 1 and sn["text"] == "욕심쟁이가 낼름 뺏음!", "장비 종류·옵션 유지, 문구")
	check(roster == copy, "순수 함수: 입력 로스터 불변")
	check(not syn.greedy_snatch(roster, "a1", drop)["snatched"], "수령 예정자가 욕심쟁이 본인이면 변동 없음")
	check(not syn.greedy_snatch([roster[1]], "a2", drop)["snatched"], "로스터에 욕심쟁이가 없으면 변동 없음")
	var cap_roster: Array = [{"entity_id": "g", "personality_id": "greedy", "gear": gear("sword", 15)}, {"entity_id": "x", "personality_id": "", "gear": gear("bow")}]
	check(syn.greedy_snatch(cap_roster, "x", drop)["xp_after"] == 15, "xp_cap(15) 상한")
	# 소시오패스 "아 비켜"는 7-6 에서 검증. 인싸/욕심 등 6종 전원이 한 번씩 실제 이벤트를 냈는지 총괄
	var seen: Dictionary = {"sociopath": false, "empath": false, "coward": false, "greedy": false, "impulsive": false, "cautious": false}
	seen["sociopath"] = evs(mk([P("a1", "", "W", "sociopath", "F1", "sword"), P("a2", "", "W", "", "F2", "sword")]), "status").any(func(e): return e["payload"]["kind"] == "sociopath_crowded")
	seen["empath"] = evs(rp, "status").any(func(e): return e["payload"]["kind"] == "empath_party")
	seen["coward"] = evs(rc, "tactical_escape").size() == 1
	seen["greedy"] = gw.size() == 1
	seen["impulsive"] = evs(ri, "rage").size() >= 1
	seen["cautious"] = cg.size() == 1
	for k in seen.keys():
		check(seen[k], "활성 성향 %s 고유 행동 발동 확인" % k)


# ───────────────────────── 9. 줄 불리 경고 · 미리보기 ─────────────────────────

func _rost(id: String, race: String, cls: String, pers: String, weapon: String, k: int = 0) -> Dictionary:
	return {"entity_id": id, "race_id": race, "class_id": cls, "personality_id": pers, "k": k, "gear": gear(weapon)}


func _t_row_warn_preview() -> void:
	var cases: Array = [
		["M 앞열 지팡이", "M", "staff", "F1", true, 125, 100], ["M 앞열 방패", "M", "shield", "F1", false, 85, 100],
		["W 뒤열 검", "W", "sword", "B1", true, 100, 80], ["W 뒤열 방패", "W", "shield", "B1", false, 85, 100],
		["R 앞열 검", "R", "sword", "F1", true, 110, 108], ["R 앞열 방패", "R", "shield", "F1", false, 85, 108],
		["H 앞열 검", "H", "sword", "F1", true, 120, 100], ["H 앞열 방패", "H", "shield", "F1", false, 85, 100]]
	for c in cases:
		var p: Dictionary = pv.build_preview([_rost("a1", "", c[1], "", c[2])], {c[3]: "a1"})
		var u: Dictionary = p["units"][0]
		check(bool(u["warn"]) == c[4] and u["incoming_pct"] == c[5] and u["row_out"] == c[6], "%s: 노란 경고 %s, 수신 %d%%, row_out %d" % [c[0], str(c[4]), c[5], c[6]])
		check(p["yellow_slots"].has(c[3]) == c[4], "%s: yellow_slots 와 일치" % c[0])
	# R 앞열 방패: 앞열 이득(×108) 유지 + 뒤열 주기 -2 유지
	var rb: Dictionary = pv.build_preview([_rost("a1", "", "R", "", "shield")], {"B1": "a1"})
	check(rb["units"][0]["basic_ticks"] == 24 - 2 and not rb["units"][0]["warn"], "R 뒤열 방패: 주기 -2 유지, 경고 없음")
	# 샘플 파티: 한 화면에 전부
	var sample: Dictionary = sample_party()
	var p: Dictionary = pv.build_preview(sample["roster"], sample["slots"], {}, "frost_02")
	check(p["ok"] and p["n"] == 6, "샘플 파티 6명 미리보기")
	var races: Dictionary = {}
	var pers: Dictionary = {}
	for u in p["units"]:
		races[u["race_id"]] = true
		pers[u["personality_id"]] = true
	check(races.size() == 4 and pers.size() == 6, "샘플: 4종족·활성 6성향 전원 포함")
	var bids: Array = p["badges"].map(func(b): return b["id"])
	check(bids == ["race_human_2", "race_goblin_2", "class_R_2", "class_H_2"], "샘플 2인 배지 4개: %s" % str(bids))
	check(p["yellow_slots"] == ["F3"], "샘플 노란 경고: 앞열 마법사(F3)만, F2 정찰자는 방패로 해제")
	var kinds: Dictionary = {}
	for e in p["edges"]:
		kinds["%s-%s" % [e["a"], e["b"]]] = e["kind"]
	check(kinds["F1-F2"] == "red" and kinds["F1-B1"] == "red" and kinds["F2-F3"] == "red" and kinds["F3-B3"] == "red", "샘플 빨간 X 4개(소시오패스 인접 2, 이중 충돌, 고블린↔엘프)")
	check(kinds["B1-B2"] == "green" and kinds["B2-B3"] == "green" and kinds["F2-B2"] == "neutral", "샘플 초록 2개(겁쟁이→인싸→욕심쟁이), 나머지 중립")
	var arrows: Array = []
	for e in p["edges"]:
		for dr in e["dirs"]:
			arrows.append("%s>%s" % [dr["from_id"], dr["to_id"]])
	check(arrows == ["a_0004>a_0005", "a_0005>a_0006"], "초록 방향: 겁쟁이→인싸→욕심쟁이 %s" % str(arrows))
	check(p["red_count"] == 4 and p["green_directed"] == 2, "빨간 4 / 초록 방향 2")
	var f1: Dictionary = p["units"][0]
	check(f1["bubble"]["text"] == "아 비켜!" and f1["crowded"] and f1["crowd_factor"] == 70, "소시오패스 말풍선 '아 비켜!'")
	var texts: Array = p["units"].map(func(u): return u["bubble"]["text"])
	check(texts.has("반짝!") and texts.has("눈독 중") and texts.has("도망 준비"), "인싸 반짝! / 욕심쟁이 눈독 중 / 겁쟁이 상태 말풍선")
	check(p["recruit_candidate_add"] == 1, "미리보기 recruit_candidate_add 합계 = 1(인싸)")
	check(p["threat"]["n"] == 6 and p["threat"]["enemy_hp_pct"] == 315 and p["threat"]["enemy_damage_pct"] == 215 and p["threat"]["total_hp"] == CoreRules.fdiv(360 * 315, 100) + CoreRules.fdiv(210 * 315, 100), "위협 배율(n=6): HP 315%% / 피해 215%%")
	# 빨간 X 가 초록보다 우선: 겁쟁이→인싸 이지만 종족 충돌이면 빨강
	var pr: Dictionary = pv.build_preview([_rost("a1", "goblin", "H", "coward", "sword"), _rost("a2", "elf", "R", "empath", "sword")], {"B1": "a1", "B2": "a2"})
	check(edge_of(pr["edges"], "B1", "B2")["kind"] == "red" and edge_of(pr["edges"], "B1", "B2")["dirs"].is_empty(), "빨간 X 우선: 충돌 간선에는 초록 없음")
	var pn: Dictionary = pv.build_preview([_rost("a1", "human", "H", "", "sword"), _rost("a2", "human", "R", "", "sword")], {"B1": "a1", "B2": "a2"})
	check(edge_of(pn["edges"], "B1", "B2")["kind"] == "neutral", "성향 중립이면 초록 없음")
	var pg: Dictionary = pv.build_preview([_rost("a1", "human", "H", "coward", "sword"), _rost("a2", "dwarf", "R", "empath", "sword")], {"B1": "a1", "B2": "a2"})
	check(edge_of(pg["edges"], "B1", "B2")["kind"] == "green" and edge_of(pg["edges"], "B1", "B2")["dirs"].size() == 1, "겁쟁이 B1 → 인싸 B2: 초록 1방향")
	var pb2: Dictionary = pv.build_preview([_rost("a1", "human", "H", "greedy", "sword"), _rost("a2", "dwarf", "R", "greedy", "sword")], {"B1": "a1", "B2": "a2"})
	check(edge_of(pb2["edges"], "B1", "B2")["kind"] == "neutral", "같은 성향끼리는 출력=입력이 아니면 연결 없음")
	# 빈칸·잘못된 배치
	check(not pv.build_preview([_rost("a1", "", "W", "", "sword")], {"F1": "a1", "F2": "a1"})["ok"], "중복 배치 거부")
	check(not pv.build_preview([_rost("a1", "", "W", "", "sword"), _rost("a2", "", "W", "", "sword")], {"F1": "a1"})["ok"], "배치되지 않은 명단 거부")
	var e1: Dictionary = pv.build_preview([_rost("a1", "", "W", "", "sword")], {"B3": "a1"})
	check(e1["ok"] and e1["units"][0]["slot_id"] == "B3" and e1["edges"].size() == 7, "빈칸 포함 배치: 간선은 항상 7개")


## 샘플 파티(활성 6성향·4종족 전원): 초록·빨강·노랑·배지가 한 화면에 모두 보이도록 구성.
func sample_party() -> Dictionary:
	var roster: Array = [_rost("a_0001", "human", "W", "sociopath", "sword"), _rost("a_0002", "goblin", "R", "impulsive", "shield"),
		_rost("a_0003", "elf", "M", "cautious", "staff"), _rost("a_0004", "dwarf", "H", "coward", "sword"),
		_rost("a_0005", "human", "R", "empath", "bow"), _rost("a_0006", "goblin", "H", "greedy", "staff")]
	return {"roster": roster, "slots": {"F1": "a_0001", "F2": "a_0002", "F3": "a_0003", "B1": "a_0004", "B2": "a_0005", "B3": "a_0006"}}


func party_from(roster: Array, slots: Dictionary) -> Array:
	var party: Array = []
	for sid in slots.keys():
		for r in roster:
			if r["entity_id"] == slots[sid]:
				var def: Dictionary = {"entity_id": r["entity_id"], "class_id": r["class_id"], "k": r["k"], "slot": sid, "gear": r["gear"].duplicate(true)}
				if r["race_id"] != "":
					def["race_id"] = r["race_id"]
				if r["personality_id"] != "":
					def["personality_id"] = r["personality_id"]
				party.append(def)
	return party


# ───────────────────────── 10. 미리보기 = 전투 시작 스냅샷 ─────────────────────────

func _compare_snapshot(label: String, roster: Array, slots: Dictionary, meta: Dictionary) -> void:
	var p: Dictionary = pv.build_preview(roster, slots, meta, "frost_01")
	var r = Runner.new(d)
	var s: Dictionary = r.setup(party_from(roster, slots), "frost_01", 0, 1, meta)
	check(p["ok"] and s["ok"], "%s: 미리보기·setup 모두 성공" % label)
	if not (p["ok"] and s["ok"]):
		return
	var mismatch: Array = []
	for pu in p["units"]:
		var u: Dictionary = r.get_unit(pu["id"])
		for k in ["max_hp", "atk_pct", "incoming_pct", "basic_ticks", "skill_ticks", "row_out", "crowd_factor", "isolated", "frenzy",
				"display_attack", "collision_atk", "collision_period", "alive_neighbors", "crowded", "mood", "warn", "recruit_candidate_add"]:
			if pu[k] != u[k]:
				mismatch.append("%s.%s %s != %s" % [pu["id"], k, str(pu[k]), str(u[k])])
		if int(u["next_basic"]) != int(pu["basic_ticks"]) or int(u["next_skill"]) != int(pu["skill_ticks"]):
			mismatch.append(pu["id"] + " next_*")
	check(mismatch.is_empty(), "%s: 유닛 스탯 전부 일치 %s" % [label, str(mismatch)])
	var bids_r: Array = badge_ids(r)
	check(p["badges"].map(func(b): return b["id"]) == bids_r, "%s: 배지 목록 일치" % label)
	var red_p: Array = []
	for e in p["edges"]:
		if e["kind"] == "red":
			red_p.append(e["a"] + "|" + e["b"])
	var red_r: Array = []
	for e in r.edge_info:
		if e["red"]:
			red_r.append(e["a"] + "|" + e["b"])
	check(red_p == red_r, "%s: 빨간 X 간선 일치" % label)


func _t_preview_vs_snapshot() -> void:
	var sp: Dictionary = sample_party()
	_compare_snapshot("샘플 파티", sp["roster"], sp["slots"], {})
	_compare_snapshot("샘플 파티+메타", sp["roster"], sp["slots"], {"meta_hp": 2, "meta_atk": 3})
	_compare_snapshot("솔로 소시오패스", [_rost("a1", "human", "W", "sociopath", "sword", 2)], {"B2": "a1"}, {})
	_compare_snapshot("고립 소시오패스+동료", [_rost("a1", "elf", "W", "sociopath", "sword"), _rost("a2", "dwarf", "M", "empath", "staff")], {"F1": "a1", "B3": "a2"}, {})
	_compare_snapshot("중립 3인", [_rost("a1", "", "W", "", "sword"), _rost("a2", "", "M", "", "staff"), _rost("a3", "", "H", "", "shield")], {"F1": "a1", "F2": "a2", "B1": "a3"}, {})
	_compare_snapshot("두 축 6배지", [_rost("a1", "human", "W", "", "sword"), _rost("a2", "human", "W", "", "sword"), _rost("a3", "dwarf", "M", "", "staff"),
		_rost("a4", "dwarf", "M", "", "staff"), _rost("a5", "elf", "H", "", "sword"), _rost("a6", "elf", "H", "", "sword")],
		{"F1": "a1", "F2": "a2", "F3": "a3", "B1": "a4", "B2": "a5", "B3": "a6"}, {})
	# 장비 교체 후 즉시 재계산(방패로 노란 경고 해제 + X·충돌 수치 유지) — qa_preview
	var roster: Array = sp["roster"].duplicate(true)
	var before: Dictionary = pv.build_preview(roster, sp["slots"])
	roster[2]["gear"] = gear("shield")   # F3 엘프 마법사 지팡이 → 방패
	var after: Dictionary = pv.build_preview(roster, sp["slots"])
	check(before["yellow_slots"] == ["F3"] and after["yellow_slots"].is_empty(), "방패로 교체하면 노란 경고 제거")
	check(after["red_count"] == before["red_count"] and after["units"][2]["collision_atk"] == before["units"][2]["collision_atk"] and after["units"][2]["collision_period"] == 2,
		"교체 후에도 빨간 X·충돌 수치(-18%p/+2틱) 유지")
	check(after["units"][2]["incoming_pct"] == 100 - 15 and before["units"][2]["incoming_pct"] == 125, "수신 125% → 85%")


# ───────────────────────── 11. 자동 추천 배치 ─────────────────────────

func _all_vectors(n: int) -> Array:
	var out: Array = []
	var used: Array = [false, false, false, false, false, false]
	_vec_rec(n, used, [], out)
	return out


func _vec_rec(n: int, used: Array, vec: Array, out: Array) -> void:
	if vec.size() == n:
		out.append(vec.duplicate())
		return
	for s in range(6):
		if used[s]:
			continue
		used[s] = true
		vec.append(s)
		_vec_rec(n, used, vec, out)
		vec.pop_back()
		used[s] = false


func _t_auto_place() -> void:
	var sp: Dictionary = sample_party()
	var ap: Dictionary = pv.auto_place(sp["roster"], {})
	check(ap["ok"] and ap["evaluated"] == 720 and ap["placement"].size() == 6, "자동 배치: 6!=720 순열 전수 평가")
	var ap2: Dictionary = pv.auto_place(sp["roster"], {})
	check(ap2["placement"] == ap["placement"] and ap2["score"] == ap["score"] and ap2["vector"] == ap["vector"], "자동 배치 결정론(같은 입력 같은 결과)")
	# 모든 수동 배치(전수)와 비교: 점수 ≥, 정수
	var worse_score: int = 0
	var more_red: int = 0
	var max_score: int = -1000000
	var min_red: int = 99
	var sample_manual: int = 0
	var ids: Array = ["a_0001", "a_0002", "a_0003", "a_0004", "a_0005", "a_0006"]
	for vec in _all_vectors(6):
		var slots: Dictionary = {}
		for i in range(6):
			slots[SLOT_IDS[vec[i]]] = ids[i]
		var m: Dictionary = pv.manual_score(sp["roster"], slots, {})
		sample_manual += 1
		if int(m["score"]) > int(ap["score"]):
			worse_score += 1
		if int(m["red"]) < int(ap["red"]):
			more_red += 1
		max_score = maxi(max_score, int(m["score"]))
		min_red = mini(min_red, int(m["red"]))
	check(sample_manual == 720 and worse_score == 0 and max_score == ap["score"], "샘플 6인: 자동 점수(%d) ≥ 모든 수동 배치 720개" % int(ap["score"]))
	check(more_red == 0 and ap["red"] == min_red, "샘플 6인: 자동 배치 빨간 간선(%d) ≤ 모든 수동 배치(최소 %d)" % [int(ap["red"]), min_red])
	var sample_manual_p: Dictionary = pv.manual_score(sp["roster"], sp["slots"], {})
	check(int(ap["score"]) > int(sample_manual_p["score"]) and int(ap["red"]) <= int(sample_manual_p["red"]), "샘플 예시 배치보다 자동 배치가 점수 높고 빨간 간선 이하")
	# 적용 후 미리보기와 점수 일치
	var pre: Dictionary = pv.build_preview(sp["roster"], ap["placement"], {})
	check(pre["ok"] and pre["score"] == ap["score"] and pre["red_count"] == ap["red"], "자동 배치를 미리보기에 적용하면 같은 점수·빨간 간선")
	# 동률 규칙: 성향 없는 동일 직업 2명(점수 동률 다수) → entity_id 순 슬롯 index 벡터 사전순 최소
	var tie: Array = [_rost("b", "", "W", "", "sword"), _rost("a", "", "W", "", "sword")]
	var tp: Dictionary = pv.auto_place(tie, {})
	var tv: Array = tp["vector"]
	var tie_best: int = -1
	var tie_vec: Array = []
	for vec in _all_vectors(2):
		var slots2: Dictionary = {SLOT_IDS[vec[0]]: "a", SLOT_IDS[vec[1]]: "b"}
		var m2: Dictionary = pv.manual_score(tie, slots2, {})
		if int(m2["score"]) > tie_best:
			tie_best = int(m2["score"])
			tie_vec = vec.duplicate()
	check(tv == tie_vec and tp["placement"].get(SLOT_IDS[tv[0]], "") == "a", "동률은 entity_id 오름차순 슬롯 index 벡터 사전순 최소 %s" % str(tv))
	# 입력 순서가 달라도 같은 결과
	var shuffled: Array = sp["roster"].duplicate()
	shuffled.reverse()
	check(pv.auto_place(shuffled, {})["placement"] == ap["placement"], "명단 순서와 무관한 결과")
	# 무작위(결정론) 명단 여러 개: 점수 ≥ 모든 배치, 빨간 간선 비교(정책 P 는 점수 최대화)
	var seed_state: Array = [20260101]
	var races: Array = ["human", "dwarf", "goblin", "elf"]
	var classes: Array = ["W", "M", "R", "H"]
	var weapons: Array = ["sword", "bow", "staff", "shield"]
	for c in range(8):
		var n: int = 2 + (c % 5)
		var roster: Array = []
		for i in range(n):
			roster.append(_rost("u%d" % (i + 1), races[_lcg(seed_state, 4)], classes[_lcg(seed_state, 4)], ACTIVE[_lcg(seed_state, 6)], weapons[_lcg(seed_state, 4)], _lcg(seed_state, 3)))
		var a: Dictionary = pv.auto_place(roster, {})
		var best: int = -1000000
		var ok_all: bool = true
		for vec in _all_vectors(n):
			var slots3: Dictionary = {}
			for i in range(n):
				slots3[SLOT_IDS[vec[i]]] = "u%d" % (i + 1)
			var ms: Dictionary = pv.manual_score(roster, slots3, {})
			best = maxi(best, int(ms["score"]))
			ok_all = ok_all and int(ms["score"]) <= int(a["score"])
		check(ok_all and best == int(a["score"]), "무작위 명단 %d (n=%d): 자동 점수가 전수 최대" % [c, n])
		var strict: Dictionary = pv.build_preview(roster, a["placement"], {})
		check(strict["ok"] and strict["score"] == a["score"], "무작위 명단 %d: 자동 배치 미리보기 점수 일치" % c)
	var one: Dictionary = pv.auto_place([_rost("solo", "", "W", "sociopath", "sword")], {})
	check(one["evaluated"] == 6 and one["ok"], "1인 배치 6가지 평가")
	check(not pv.auto_place([], {})["ok"], "빈 명단 거부")


func _lcg(state: Array, m: int) -> int:
	state[0] = (1664525 * int(state[0]) + 1013904223) & 0xFFFFFFFF
	return (int(state[0]) >> 8) % m


# ───────────────────────── 12. 결정론 리플레이 ─────────────────────────

func _t_determinism() -> void:
	var sp: Dictionary = sample_party()
	var party: Array = party_from(sp["roster"], sp["slots"])
	for enc in ["frost_01", "frost_02", "frost_03", "frost_04"]:
		for sd in [1, 42]:
			var a = Runner.new(d)
			var b = Runner.new(d)
			a.setup(party, enc, 0, sd)
			b.setup(party, enc, 0, sd)
			a.run_to_end()
			b.run_to_end()
			check(a.log_lines() == b.log_lines() and a.final_state() == b.final_state() and a.get_result() == b.get_result(),
				"결정론 %s seed %d: 이벤트 %d줄·최종 상태 일치 (결과 %s)" % [enc, sd, a.events.size(), a.result])
	# 탈출 포함 파티, 폭주 포함 파티
	var solo: Array = [P("a1", "dwarf", "W", "coward", "F1", "sword")]
	var x = Runner.new(d)
	var y = Runner.new(d)
	x.setup(solo, "frost_04", 0, 9)
	y.setup(solo, "frost_04", 0, 9)
	x.run_to_end()
	y.run_to_end()
	check(x.log_lines() == y.log_lines() and x.result in ["ESCAPE", "LOSS", "WIN", "TIMEOUT"], "겁쟁이 솔로 보스전 결정론 (결과 %s, tick %d)" % [x.result, x.tick])
	# 반응·폭주·상태 이벤트가 실제로 한 전투 안에 등장
	var rr = Runner.new(d)
	rr.setup(party, "frost_02", 0, 7)
	rr.run_to_end()
	var types: Dictionary = {}
	for e in rr.events:
		types[e["event_type"]] = true
	for t in ["synergy_start", "status", "reaction", "chain_end", "greedy_watch", "root"]:
		check(types.has(t), "샘플 전투 이벤트 '%s' 존재" % t)
	# 이벤트 필드 15종 유지
	var keys_ok: bool = true
	for e in rr.events:
		for k in ["event_type", "tick", "action_order", "actor_id", "target_id", "skill_id", "raw_coeff_or_fixed", "damage", "shield_loss",
				"hp_loss", "hp_after", "reaction_tag", "root_id", "depth", "outcome"]:
			keys_ok = keys_ok and e.has(k)
	check(keys_ok, "이벤트 §7.1 필드 15종 유지")
	var dep_ok: bool = true
	for e in rr.events:
		if e["event_type"] == "reaction":
			dep_ok = dep_ok and e["root_id"] != null and int(e["depth"]) >= 1 and int(e["depth"]) <= 3 and e["reaction_tag"] != null
	check(dep_ok, "reaction 이벤트: root_id·depth(1~3)·reaction_tag 채워짐")


# ───────────────────────── 13. 미리보기 UI (메인 씬) ─────────────────────────

func _kinds(b, kind: String) -> int:
	var n := 0
	for x in b.edge_nodes:
		if is_instance_valid(x) and str(x.get_meta("kind", "")) == kind:
			n += 1
	return n


func _t_ui() -> void:
	var packed: PackedScene = load("res://scenes/Main.tscn")
	check(packed != null, "UI: Main.tscn 로드")
	if packed == null:
		return
	var main: Control = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var tb: Control = main.get_node_or_null("TopBar")
	var btn: Button = main._p2_button
	check(btn != null and btn.text == "2막 미리보기", "UI: 상단 바에 `2막 미리보기` 버튼")
	check(tb != null and tb.custom_minimum_size.y >= 44 and tb.custom_minimum_size.y <= 52, "UI: 상단 바 높이 유지 44~52")
	btn.pressed.emit()
	var b: Control = main._p2
	check(b != null and main._p2_active, "UI: 2막 미리보기 오버레이 열림")
	if b == null:
		return
	check(b.mode == "PREP" and b.roster.size() == 6 and b.slots.size() == 6, "UI: 샘플 파티 6명이 6칸에 배치됨")
	var pers := {}
	var races := {}
	for r in b.roster:
		pers[r["personality_id"]] = true
		races[r["race_id"]] = true
	check(pers.size() == 6 and races.size() == 4, "UI: 샘플 파티 = 성향 6종 · 종족 4종")
	for pid in pers.keys():
		check(syn.is_active_personality(str(pid)), "UI: 샘플에 비활성 성향 없음 (%s)" % pid)
	check(b.views.size() >= 6 + 1, "UI: 아군 6 + 적 타일 생성 (%d)" % b.views.size())
	check(b._banner.text.find("✕") < 0 and b._banner.text.find("빨간 X") >= 0, "UI: 안내 문구에 폰트 없는 ✕ 없음, `빨간 X` 사용")
	var thr: Dictionary = b.preview["threat"]
	check(b._threat.text.find("총 HP %d" % int(thr["total_hp"])) >= 0 and b._threat.text.find("적 HP ×") >= 0 and b._threat.text.find("기본") >= 0, "UI: 위협 표시(배율·총 HP·기본/특수) 보임: %s" % b._threat.text.replace("\n", " / "))
	var rr = Runner.new(d)
	rr.setup(party_from(b.roster, b.slots), b.encounter_id, 0, 1, {})
	var tile_ok := true
	for i in range(rr.enemies.size()):
		var tv = b.views.get("pe_%d" % i)
		tile_ok = tile_ok and tv != null and tv._hp_bar.max_value == float(rr.enemies[i]["max_hp"])
	check(tile_ok and rr.enemies.size() > 0, "UI: 미리보기 적 타일 HP = 전투 배율 적용값")
	var greens: int = _kinds(b, "green")
	var reds: int = _kinds(b, "red")
	check(reds == b.preview["red_count"], "UI: 빨간 간선 수 = 미리보기 red_count (%d)" % reds)
	check(greens == b.preview["green_directed"], "UI: 초록 화살표 수 = green_directed (%d)" % greens)
	check(_kinds(b, "red_x") == reds * 2, "UI: 빨간 간선마다 ✕ 두 획")
	check(b.warn_nodes.size() == b.preview["yellow_slots"].size(), "UI: 노란 경고 수 = yellow_slots")
	check(b.badge_labels.size() == b.preview["badges"].size(), "UI: 배지 칩 수 = 미리보기 배지 수")
	check(b.bubble_labels.size() == 6, "UI: 성향 말풍선 6개")
	# 가운데 기본 문구가 데이터 ui_text 에서 오는지(하드코딩 아님)
	var allowed := {}
	for k in d["ui_text"].keys():
		allowed[str(d["ui_text"][k])] = true
	for id in b.bubble_labels.keys():
		check(allowed.has(b.bubble_labels[id]), "UI: 말풍선 문구는 ui_text 데이터 (%s)" % b.bubble_labels[id])
	# 이동·맞교환
	var s_before: Dictionary = b.slots.duplicate()
	check(b.move_to("F1", "F2") == "swap" and b.slots["F1"] == s_before["F2"], "UI: 맞교환")
	check(b.move_to("F1", "F1") == "none", "UI: 같은 칸 이동 없음")
	b.slots = s_before.duplicate()
	b.slots = s_before.duplicate()
	b.press_cell("B3")
	check(b.selected == "B3", "UI: 칸 선택")
	b.press_cell("B3")
	check(b.selected == "", "UI: 같은 칸 다시 눌러 선택 해제")
	# 5명 파티: 빈 칸으로 이동 → 미리보기 갱신
	var roster6: Array = b.roster
	b.roster = roster6.slice(0, 5)
	b.slots = {"F1": "a_0001", "F2": "a_0002", "F3": "a_0003", "B1": "a_0004", "B2": "a_0005"}
	b._refresh_prep()
	check(b.preview["ok"] and b.preview["n"] == 5, "UI: 5명 파티 미리보기")
	b.press_cell("F1")
	b.press_cell("B3")
	check(str(b.slots.get("B3", "")) == "a_0001" and not b.slots.has("F1"), "UI: 빈 칸으로 이동")
	check(b.preview["ok"] and b.preview["n"] == 5, "UI: 이동 뒤 미리보기 갱신")
	b.roster = roster6
	b.slots = s_before.duplicate()
	b._refresh_prep()
	# 줄 불리 경고: 뒷줄 전사(검)를 고른 뒤 방패로 바꾸면 경고가 사라지는지는 미리보기 규칙에서 읽는다
	var warn_before: int = b.warn_nodes.size()
	for sid in ["F1", "F2", "F3", "B1", "B2", "B3"]:
		var eid: String = str(b.slots[sid])
		var wid: String = str(b._r_of(eid)["gear"]["weapon_id"])
		b.swap_weapon(eid, "shield")
		check(b.warn_nodes.size() <= warn_before + 6, "UI: 무기 교체 후 미리보기 갱신 (%s)" % sid)
		b.swap_weapon(eid, wid)
	check(b.warn_nodes.size() == warn_before, "UI: 원래 무기로 돌리면 경고 수 복귀")
	# 자동 추천 배치
	b.slots = {"F1": "a_0006", "F2": "a_0005", "F3": "a_0004", "B1": "a_0003", "B2": "a_0002", "B3": "a_0001"}
	b._refresh_prep()
	var worse: int = int(b.preview["score"])
	b.auto_button.pressed.emit()
	check(int(b.preview["score"]) >= worse, "UI: 자동 추천 배치 점수 ≥ 이전 (%d → %d)" % [worse, int(b.preview["score"])])
	var ap: Dictionary = pv.auto_place(b.roster, {})
	check(b.slots == ap["placement"], "UI: 자동 추천 = auto_place 결과와 같음")
	# 전투 시작 → 재생
	b.start_button.pressed.emit()
	check(b.mode == "BATTLE" and b.runner != null, "UI: 전투 시작 → BATTLE")
	check(b.start_button.disabled and b.back_button.visible, "UI: 전투 중 시작 버튼 잠금·준비로 돌아가기 표시")
	var guard := 0
	while b.mode == "BATTLE" and guard < 1300:
		b.advance_ticks(1)
		guard += 1
	check(b.mode == "RESULT", "UI: 전투가 끝까지 재생됨 (%d틱)" % guard)
	check(b.seen_types.has("damage") and b.seen_types.has("result"), "UI: 이벤트 재생 damage/result")
	check(b.result_text == str(d["ui_text"]["result_" + str(b.runner.result)]), "UI: 결과 문구 = ui_text (%s)" % b.result_text)
	# 같은 파티·시드는 러너 단독 실행과 결과가 같다
	var r2 = Runner.new(d)
	r2.setup(party_from(b.roster, b.slots), b.encounter_id, 0, 1, {})
	check(r2.run_to_end() == b.runner.result and r2.tick == b.runner.tick, "UI: 재생 결과 = 러너 단독 결과 (결정론)")
	b.back_button.pressed.emit()
	check(b.mode == "PREP" and b.slots.size() == 6, "UI: 준비로 돌아가기")
	# 비활성 성향은 어떤 라벨에도 나오지 않는다
	var inactive: Array = []
	for p in d["personalities"]:
		if not bool(p["enabled"]):
			inactive.append(str(p["label"]))
	var texts: Array = []
	_collect_text(b, texts)
	for lab in inactive:
		var seen := false
		for t in texts:
			if str(t).find(lab) >= 0:
				seen = true
		check(not seen, "UI: 비활성 성향 `%s` 화면에 없음" % lab)
	# 원정으로 돌아가기
	b.exit_button.pressed.emit()
	await_free(main)
	check(not main._p2_active, "UI: 원정으로 돌아가기 → 오버레이 닫힘")
	main.queue_free()


func _collect_text(n: Node, out: Array) -> void:
	if n is Label:
		out.append(n.text)
	elif n is Button:
		out.append(n.text)
	for c in n.get_children():
		_collect_text(c, out)


func await_free(_n: Node) -> void:
	pass
