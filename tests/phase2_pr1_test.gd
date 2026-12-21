extends SceneTree
## 《오프클래스》 Phase 2 PR1 — 코어·데이터 회귀 테스트 (헤드리스)
##
## 실행:
##   godot --headless --path . --script tests/phase2_pr1_test.gd
##
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` 목록 + exit code 1)
## 기준 문서: docs/PHASE2-CORE-RULES-SPEC.md. 수치 기대값은 문서 표에서 옮겼으며,
## 데이터(phase2_data.json)·코어 산식이 문서와 어긋나면 여기서 잡힌다.

const V = preload("res://scripts/core/phase2_data_validator.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const Rng = preload("res://scripts/core/phase2_rng.gd")

var _pass: int = 0
var _fail: int = 0
var _fail_msgs: Array = []
var d: Dictionary = {}
var rules
var fx_used: Dictionary = {}


func check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		_fail_msgs.append(msg)
		print("[FAIL] ", msg)


func _initialize() -> void:
	var loaded: Dictionary = V.load_file()
	check(loaded["ok"], "phase2_data.json 로드·검증 통과 (오류 %d)" % loaded["errors"].size())
	if not loaded["ok"]:
		for e in loaded["errors"]:
			print(e)
		_finish()
		return
	d = loaded["data"]
	rules = CoreRules.new(d)

	_t_data()
	_t_injection()
	_t_rules()
	_t_geometry_and_targets()
	_t_skills()
	_t_heal_and_shield()
	_t_multi_hit()
	_t_enemy_hp()
	_t_battles()
	_t_boss_phase()
	_t_environment()
	_t_tick_order_and_limits()
	_t_telegraph_cancel()
	_t_setup_errors()
	_t_determinism()
	_t_fixtures_all_used()
	_finish()


func _finish() -> void:
	print("")
	if _fail > 0:
		for m in _fail_msgs:
			print("FAIL: ", m)
		print("FAIL: %d checks, %d failed" % [_pass + _fail, _fail])
		quit(1)
		return
	print("PASS: %d checks, 0 failed" % _pass)
	quit(0)


# ───────────────────────── 도우미 ─────────────────────────

func _u(id: String, cls: String, weapon: String, slot: String, k: int = 0, xp: int = 0, opts: Dictionary = {}) -> Dictionary:
	return {"entity_id": id, "class_id": cls, "k": k, "slot": slot, "gear": {"weapon_id": weapon, "xp": xp, "options": opts}}


func _new(party: Array, enc: String, seed_in: int = 1) -> Object:
	var r = Runner.new(d)
	var s: Dictionary = r.setup(party, enc, 0, seed_in)
	check(s["ok"], "setup 성공 %s (%s)" % [enc, str(s["errors"])])
	return r


func _huge(r, who: String = "both") -> void:
	for u in r.allies:
		if who != "enemy":
			u["max_hp"] = 100000000
			u["hp"] = 100000000
	for u in r.enemies:
		if who != "ally":
			u["max_hp"] = 100000000
			u["hp"] = 100000000


func _step_to(r, t: int) -> void:
	while r.tick < t and not r.finished:
		r.step_tick()


func _ev(r, type: String, tick_filter: int = -1) -> Array:
	var out: Array = []
	for e in r.events:
		if e["event_type"] == type and (tick_filter < 0 or e["tick"] == tick_filter):
			out.append(e)
	return out


func fx(id: String) -> Dictionary:
	fx_used[id] = true
	for f in d["qa_fixtures"]:
		if f["id"] == id:
			return f
	check(false, "qa_fixture 없음: " + id)
	return {"inputs": {}, "expected": {}}


# ───────────────────────── 1. 데이터 스키마·이름·표 ─────────────────────────

func _t_data() -> void:
	check(d["schema_version"] == 2 and d["rules_revision"] == "pr8b_chain_classes_01", "schema_version 2 / rules_revision")
	var counts: Dictionary = {"slots": 6, "classes": 4, "races": 4, "badges": 8, "personalities": 10, "personality_pairs": 5,
		"tags": 5, "weapons": 4, "skills": 16, "option_defs": 4, "party_scaling": 6, "enemies": 4, "environments": 2,
		"regions": 3, "encounters": 12, "modes": 2, "race_conflicts": 1}
	for k in counts.keys():
		check(d[k].size() == counts[k], "정확 개수 %s = %d" % [k, counts[k]])
	var c: Dictionary = d["constants"]
	var want_c: Dictionary = {"tick_ms": 50, "max_ticks": 1200, "max_party": 6, "reaction_cd": 80, "max_depth": 3, "shield_duration": 60,
		"min_basic_ticks": 12, "max_basic_ticks": 90, "min_skill_ticks": 50, "max_skill_ticks": 200, "min_atk_pct": 50, "max_atk_pct": 350,
		"min_incoming_pct": 40, "max_incoming_pct": 160, "max_hp_pct": 400, "collision_atk_cap": 30, "collision_period_cap": 6,
		"personality_edge_atk": 8, "personality_edge_period": 2, "default_candidates": 3}
	for k in want_c.keys():
		check(c.get(k, -1) == want_c[k], "constants.%s = %d" % [k, want_c[k]])

	# 성향 10종: 확정 표시 이름 · ID · 쌍 · 입력/출력 태그
	var want: Array = [
		["sociopath", "소시오패스", "pair_01", "N", "T"], ["empath", "인싸", "pair_01", "P", "C"],
		["coward", "겁쟁이", "pair_02", "W", "P"], ["fearless", "겁 없는 자", "pair_02", "T", "N"],
		["greedy", "욕심쟁이", "pair_03", "C", "T"], ["giver", "나눔쟁이", "pair_03", "C", "P"],
		["impulsive", "다혈질", "pair_04", "N", "C"], ["cautious", "침착함", "pair_04", "W", "C"],
		["optimist", "긍정왕", "pair_05", "T", "W"], ["pessimist", "걱정꾼", "pair_05", "P", "W"]]
	for i in range(10):
		var p: Dictionary = d["personalities"][i]
		check(p["id"] == want[i][0] and p["label"] == want[i][1], "성향 %s = %s" % [want[i][0], want[i][1]])
		check(p["pair_id"] == want[i][2] and p["input_tag"] == want[i][3] and p["output_tag"] == want[i][4],
			"성향 %s pair/입력/출력 = %s %s→%s" % [want[i][0], want[i][2], want[i][3], want[i][4]])
	var pairs_want: Array = [["pair_01", "sociopath", "empath"], ["pair_02", "coward", "fearless"], ["pair_03", "greedy", "giver"],
		["pair_04", "impulsive", "cautious"], ["pair_05", "optimist", "pessimist"]]
	for i in range(5):
		var pr: Dictionary = d["personality_pairs"][i]
		check(pr["id"] == pairs_want[i][0] and pr["a"] == pairs_want[i][1] and pr["b"] == pairs_want[i][2], "성향 쌍 " + pairs_want[i][0])
	var raw: String = FileAccess.get_file_as_string("res://data/phase2_data.json")
	for old in ["공감가", "충동파", "신중파", "낙천가", "비관론자"]:
		check(not raw.contains(old), "옛 성향 이름 '%s' 데이터에 없음" % old)
	var ef: Dictionary = d["personalities"][0]["effect"]
	check(ef["type"] == "fixed_damage" and ef["amount"] == 16 and ef["duration_ticks"] == 0, "소시오패스 효과 고정 피해 16")
	check(d["personalities"][8]["effect"]["type"] == "attack_buff" and d["personalities"][8]["effect"]["amount"] == 12, "긍정왕 공격 +12% 버프")
	var tag_ids: Array = []
	for t in d["tags"]:
		tag_ids.append(t["id"])
	check(tag_ids == ["N", "C", "T", "P", "W"], "사건 태그 N,C,T,P,W")
	var pb: Dictionary = d["personality_balance"]
	check(pb["isolated_atk"] == 20 and pb["isolated_period"] == -4 and pb["crowd_factor"] == 70 and pb["frenzy_hp_pct"] == 25
		and pb["frenzy_atk"] == 60 and pb["frenzy_reduction"] == 30 and pb["greedy_atk_per_grade"] == 4, "personality_balance 값")

	# 직업·종족·배지·장비
	var cls: Dictionary = {"W": [100, 10, 30], "M": [82, 8, 28], "R": [90, 7, 24], "H": [92, 7, 28]}
	for x in d["classes"]:
		check([x["hp"], x["atk"], x["basic_ticks"]] == cls[x["id"]] and x["basic_target"] == "FRONT", "직업 %s H0/A0/P0" % x["id"])
	check(d["classes"][3]["id"] == "H" and d["classes"][3]["label"] == "힐러", "신규 직업 H 힐러")
	check(d["race_conflicts"][0]["a"] == "goblin" and d["race_conflicts"][0]["b"] == "elf" and d["race_conflicts"][0]["atk_penalty"] == 10, "종족 상극 goblin↔elf 10")
	var bd: Dictionary = {}
	for b in d["badges"]:
		bd[b["id"]] = b
		check(b["min_count"] == 2 and b["max_stacks"] == 1, "배지 %s min_count2 max_stacks1" % b["id"])
	check(bd["race_human_2"]["hp_pct_add"] == 6 and bd["race_human_2"]["atk_pct_add"] == 6 and bd["race_dwarf_2"]["damage_reduction_pct"] == 8
		and bd["race_goblin_2"]["basic_ticks_add"] == -2 and bd["race_elf_2"]["skill_ticks_add"] == -10 and bd["class_W_2"]["hp_pct_add"] == 8
		and bd["class_M_2"]["skill_atk_pct_add"] == 8 and bd["class_R_2"]["basic_ticks_add"] == -2 and bd["class_H_2"]["heal_pct_add"] == 10, "배지 8종 효과")
	var wp: Dictionary = {}
	for w in d["weapons"]:
		wp[w["id"]] = w
	check(wp["sword"]["atk_pct_add"] == 10 and wp["bow"]["atk_pct_add"] == 5 and wp["bow"]["basic_ticks_add"] == -2
		and wp["staff"]["atk_pct_add"] == 8 and wp["staff"]["skill_ticks_add"] == -8
		and wp["shield"]["hp_pct_add"] == 20 and wp["shield"]["damage_reduction_pct"] == 15, "장비 4종 기본 효과(방패 HP+20·감소15)")
	var ps: Array = d["party_scaling"]
	var ps_want: Array = [[100, 100], [145, 125], [190, 150], [235, 175], [275, 195], [315, 215]]
	for i in range(6):
		check(ps[i]["n"] == i + 1 and ps[i]["enemy_hp_pct"] == ps_want[i][0] and ps[i]["enemy_damage_pct"] == ps_want[i][1], "party_scaling n=%d" % (i + 1))
	check(d["meta"]["loss_base"] == 3 and d["meta"]["win_base"] == 6 and d["meta"]["per_clear"] == 3 and d["meta"]["currency_id"] == "shard", "meta 정산 상수")
	check(d["meta"]["upgrades"][0]["costs"] == [8, 14, 22, 32, 44] and d["meta"]["upgrades"][5]["starter_choice"] == true, "meta 영구 강화 가격·starter_choice")
	check(d["rng"]["start_salt"] == 324508639 and d["rng"]["recruit_salt"] == 610839777 and d["rng"]["loot_salt"] == 2779096485
		and d["rng"]["environment_salt"] == 1515870810 and d["rng"]["environment_salt"] == 0x5a5a5a5a, "rng salt 4종")

	# 16 스킬 표(§3.5) 그대로: id → [class, weapon, label, coeff, hits, target, cd, heal, shield, tag]
	var sw: Dictionary = {
		"W-S": ["W", "sword", "힘으로 베기", 200, 1, "FRONT", 100, 0, 6, "T"], "W-B": ["W", "bow", "활대 강타", 260, 1, "FRONT", 100, 0, 0, "N"],
		"W-T": ["W", "staff", "깨부수기", 180, 1, "FRONT", 90, 0, 12, "P"], "W-D": ["W", "shield", "방패 돌진", 180, 1, "FRONT", 90, 0, 18, "P"],
		"M-S": ["M", "sword", "마력 칼날", 250, 1, "FRONT", 120, 0, 6, "C"], "M-B": ["M", "bow", "마력 저격", 300, 1, "BACK", 120, 0, 0, "N"],
		"M-T": ["M", "staff", "공명 탄환", 225, 1, "FRONT", 100, 0, 0, "C"], "M-D": ["M", "shield", "마력 방벽", 190, 1, "FRONT", 100, 0, 14, "P"],
		"R-S": ["R", "sword", "연격", 120, 2, "FRONT", 80, 0, 0, "T"], "R-B": ["R", "bow", "정밀 사격", 300, 1, "BACK", 110, 0, 0, "N"],
		"R-T": ["R", "staff", "표식 광선", 200, 1, "FRONT", 80, 0, 6, "T"], "R-D": ["R", "shield", "재빠른 방어", 170, 1, "FRONT", 80, 0, 10, "P"],
		"H-S": ["H", "sword", "치유의 칼끝", 150, 1, "FRONT", 100, 130, 0, "C"], "H-B": ["H", "bow", "엄호 사격", 130, 1, "BACK", 100, 160, 0, "W"],
		"H-T": ["H", "staff", "온기 지팡이", 100, 1, "FRONT", 100, 240, 0, "P"], "H-D": ["H", "shield", "수호 치유", 120, 1, "FRONT", 100, 150, 10, "P"]}
	for s in d["skills"]:
		var w: Array = sw[s["id"]]
		check([s["class_id"], s["weapon_id"], s["label"], s["damage_coeff"], s["hit_count"], s["target"], s["cd_ticks"], s["heal_coeff"], s["shield_amount"], s["output_tag"]] == w,
			"스킬 %s 표 일치" % s["id"])
		check(s["heal_target"] == ("LOW_HP_RATIO" if w[7] > 0 else "NONE") and s["shield_ticks"] == (60 if w[8] > 0 else 0), "스킬 %s heal_target/shield_ticks" % s["id"])
	# 적·환경·전투
	var en: Dictionary = {}
	for e in d["enemies"]:
		en[e["id"]] = e
	check(en["frost_wolf"]["hp"] == 205 and en["frost_wolf"]["basic_damage"] == 4 and en["frost_wolf"]["basic_ticks"] == 55
		and en["frost_wolf"]["special"]["damage"] == 7 and en["frost_wolf"]["special"]["start_tick"] == 160 and en["frost_wolf"]["special"]["period_ticks"] == 200, "frost_wolf")
	check(en["frost_hunter"]["hp"] == 100 and en["frost_hunter"]["basic_target"] == "BACK" and en["frost_hunter"]["special"]["target"] == "BACK"
		and en["frost_hunter"]["special"]["start_tick"] == 140 and en["frost_hunter"]["special"]["period_ticks"] == 240, "frost_hunter")
	check(en["pass_guard"]["hp"] == 245 and en["pass_guard"]["special"]["target"] == "FRONT_ALL" and en["pass_guard"]["special"]["damage"] == 18
		and en["pass_guard"]["special"]["start_tick"] == 180 and en["pass_guard"]["special"]["period_ticks"] == 220, "pass_guard")
	var ik: Dictionary = en["ice_king"]["special"]
	check(en["ice_king"]["hp"] == 1060 and en["ice_king"]["basic_damage"] == 7 and en["ice_king"]["basic_ticks"] == 50 and ik["damage"] == 12
		and ik["phase2_start_tick"] == 400 and ik["phase2_damage"] == 30 and ik["phase2_target"] == "FRONT_ALL" and ik["warn_ticks"] == 20, "ice_king 2페이즈")
	check(en["frost_wolf"]["special"]["phase2_start_tick"] == 0 and en["frost_wolf"]["special"]["phase2_damage"] == 0 and en["frost_wolf"]["special"]["phase2_target"] == "NONE", "비보스 phase2 = 0/NONE")
	check(d["environments"][0]["id"] == "none" and d["environments"][0]["hit_ticks"].is_empty() and d["environments"][1]["hit_ticks"] == [120, 360, 600, 840, 1080]
		and d["environments"][1]["damage"] == 6 and d["environments"][1]["warn_ticks"] == 20 and d["environments"][1]["target"] == "RANDOM_COLUMN", "환경 none / frost_column")
	var reg_want: Array = [["frost_pass", 100, 100, "frost_column"], ["ash_mine", 130, 115, "none"], ["glass_ruins", 160, 130, "frost_column"]]
	for i in range(3):
		var rg: Dictionary = d["regions"][i]
		check([rg["id"], rg["hp_pct"], rg["damage_pct"], rg["environment_id"]] == reg_want[i], "지역 " + reg_want[i][0])
	var bosses: Array = []
	for e in d["encounters"]:
		check(e["e"] == d["encounters"].find(e) + 1, "전투 e 연속 %d" % e["e"])
		for x in e["enemies"]:
			check(x["hp_override"] > 0, "hp_override 명시 %s %s" % [e["id"], x["slot_id"]])
		if e["boss"]:
			bosses.append(e["e"])
	check(bosses == [4, 8, 12], "boss=true 는 e4/e8/e12")
	var demo: Array = []
	for e in d["encounters"].slice(0, 4):
		demo.append("%s:%s" % [e["id"], ",".join(e["enemies"].map(func(x): return "%s %s:%d" % [x["slot_id"], x["enemy_id"], x["hp_override"]]))])
	check(demo == ["frost_01:F2 frost_wolf:205", "frost_02:F2 frost_wolf:360,B2 frost_hunter:210",
		"frost_03:F2 pass_guard:540,B2 frost_hunter:270", "frost_04:F2 ice_king:1060"], "데모 E1~E4 편성")
	check(d["modes"][0]["id"] == "demo" and d["modes"][0]["party_cap"] == 4 and d["modes"][0]["encounter_ids"].size() == 8
		and d["modes"][1]["id"] == "full" and d["modes"][1]["party_cap"] == 6 and d["modes"][1]["encounter_ids"].size() == 12, "모드 demo(cap4 · 8전투, PR5) / full(cap6)")
	# 정수만: 정규화 후 float 0
	check(_count_floats(d) == 0, "데이터에 float 0개(정수 JSON number만)")


func _count_floats(v) -> int:
	var n: int = 0
	match typeof(v):
		TYPE_FLOAT:
			return 1
		TYPE_DICTIONARY:
			for k in v.keys():
				n += _count_floats(v[k])
		TYPE_ARRAY:
			for x in v:
				n += _count_floats(x)
	return n


# ───────────────────────── 2. 고의 오류 주입 ─────────────────────────

func _inject(desc: String, mut: Callable, code: String) -> void:
	var bad: Dictionary = d.duplicate(true)
	mut.call(bad)
	var res: Dictionary = V.validate(bad)
	check(not res["ok"] and V.has_code(res, code), "오류 주입 [%s] → %s 로 거부" % [desc, code])


func _t_injection() -> void:
	var good: Dictionary = V.validate(d)
	check(good["ok"] and good["errors"].is_empty(), "정상 데이터 validate ok:true")
	# 오류 레코드 형태 {code,path,id,message}
	var bad: Dictionary = d.duplicate(true)
	bad["skills"][1]["id"] = "W-S"
	var r: Dictionary = V.validate(bad)
	var shape_ok: bool = not r["errors"].is_empty()
	for e in r["errors"]:
		shape_ok = shape_ok and e.has("code") and e.has("path") and e.has("id") and e.has("message")
	check(shape_ok, "오류 레코드 {code,path,id,message}")
	var found_path: bool = false
	for e in r["errors"]:
		if e["code"] == "DATA_DUP_ID" and e["id"] == "W-S" and String(e["path"]).begins_with("skills["):
			found_path = true
	check(found_path, "중복 ID 오류에 키 경로·ID 포함")

	_inject("중복 스킬 ID", func(x): x["skills"][1]["id"] = "W-S", "DATA_DUP_ID")
	_inject("중복 종족 ID", func(x): x["races"][1]["id"] = "human", "DATA_DUP_ID")
	_inject("중복 성향 ID", func(x): x["personalities"][3]["id"] = "sociopath", "DATA_DUP_ID")
	_inject("같은 전투 적 슬롯 중복", func(x): x["encounters"][1]["enemies"][1]["slot_id"] = "F2", "DATA_DUP_ID")
	_inject("스킬 class_id 누락 참조", func(x): x["skills"][0]["class_id"] = "X", "DATA_MISSING_REF")
	_inject("스킬 output_tag 누락 참조", func(x): x["skills"][0]["output_tag"] = "Z", "DATA_MISSING_REF")
	_inject("성향 pair_id 누락 참조", func(x): x["personalities"][0]["pair_id"] = "pair_99", "DATA_MISSING_REF")
	_inject("성향 input_tag 누락 참조", func(x): x["personalities"][2]["input_tag"] = "Q", "DATA_MISSING_REF")
	_inject("배지 member_id 누락 참조", func(x): x["badges"][0]["member_id"] = "orc", "DATA_MISSING_REF")
	_inject("전투 enemy_id 누락 참조", func(x): x["encounters"][0]["enemies"][0]["enemy_id"] = "dragon", "DATA_MISSING_REF")
	_inject("전투 slot_id 누락 참조", func(x): x["encounters"][0]["enemies"][0]["slot_id"] = "F9", "DATA_MISSING_REF")
	_inject("전투 region_id 누락 참조", func(x): x["encounters"][2]["region_id"] = "nowhere", "DATA_MISSING_REF")
	_inject("지역↔전투 양방향 불일치", func(x): x["regions"][0]["encounter_ids"].pop_back(), "DATA_MISSING_REF")
	_inject("지역 environment_id 누락 참조", func(x): x["regions"][0]["environment_id"] = "lava", "DATA_MISSING_REF")
	_inject("쌍의 성향 누락 참조", func(x): x["personality_pairs"][0]["a"] = "ghost", "DATA_MISSING_REF")
	_inject("enum 오타: 적 대상", func(x): x["enemies"][0]["basic_target"] = "FRONTT", "DATA_BAD_ENUM")
	_inject("enum 오타: heal_target", func(x): x["skills"][12]["heal_target"] = "ALL", "DATA_BAD_ENUM")
	_inject("enum 오타: 성향 효과 type", func(x): x["personalities"][0]["effect"]["type"] = "explode", "DATA_BAD_ENUM")
	_inject("enum 오타: 배지 axis", func(x): x["badges"][0]["axis"] = "raze", "DATA_BAD_ENUM")
	_inject("enum 오타: 환경 target", func(x): x["environments"][1]["target"] = "RANDOM_ROW", "DATA_BAD_ENUM")
	_inject("enum: 태그 6번째 이름 변경", func(x): x["tags"][0]["id"] = "X", "DATA_BAD_ENUM")
	_inject("범위: 직업 HP 0", func(x): x["classes"][0]["hp"] = 0, "DATA_RANGE")
	_inject("범위: 스킬 쿨다운 상한 초과", func(x): x["skills"][0]["cd_ticks"] = 500, "DATA_RANGE")
	_inject("범위: 옵션 최대 점수 초과", func(x): x["option_defs"][0]["max_points"] = 9, "DATA_RANGE")
	_inject("범위: xp_cap 초과", func(x): x["equipment_progression"]["xp_cap"] = 16, "DATA_RANGE")
	_inject("범위: 기량 상한 초과", func(x): x["training"]["max_k"] = 12, "DATA_RANGE")
	_inject("범위: party_scaling 감소", func(x): x["party_scaling"][3]["enemy_hp_pct"] = 150, "DATA_RANGE")
	_inject("범위: 예고 틱 ≥ 첫 타격", func(x): x["enemies"][0]["special"]["warn_ticks"] = 160, "DATA_RANGE")
	_inject("범위: phase2_start_tick=0 인데 phase2_damage>0", func(x): x["enemies"][0]["special"]["phase2_damage"] = 5, "DATA_RANGE")
	_inject("범위: 배지 min_count 3", func(x): x["badges"][0]["min_count"] = 3, "DATA_RANGE")
	_inject("범위: 환경 hit_ticks 비증가", func(x): x["environments"][1]["hit_ticks"] = [360, 120], "DATA_RANGE")
	_inject("범위: hp_override 누락", func(x): x["encounters"][0]["enemies"][0].erase("hp_override"), "DATA_RANGE")
	_inject("범위: 전투 e 연속 위반", func(x): x["encounters"][3]["e"] = 9, "DATA_RANGE")
	_inject("범위: 소수 수치(100.5)", func(x): x["classes"][0]["hp"] = 100.5, "DATA_RANGE")
	_inject("범위: 문자열 수치", func(x): x["classes"][0]["atk"] = "10", "DATA_RANGE")
	_inject("범위: 스킬 heal_coeff↔heal_target 불일치", func(x): x["skills"][0]["heal_coeff"] = 50, "DATA_RANGE")
	_inject("개수: 스킬 15개", func(x): x["skills"].pop_back(), "DATA_COUNT")
	_inject("개수: 성향 11개", func(x): x["personalities"].append(x["personalities"][0].duplicate(true)), "DATA_COUNT")
	_inject("개수: 전투 11개", func(x): x["encounters"].pop_back(), "DATA_COUNT")
	_inject("개수: 직업×장비 조합 중복/누락", func(x): x["skills"][1]["weapon_id"] = "sword", "DATA_COUNT")
	_inject("개수: 쌍이 10성향을 분할하지 못함", func(x): x["personality_pairs"][4]["b"] = "optimist", "DATA_RANGE")
	_inject("개수: 데모 모드가 첫 8전투가 아님", func(x): x["modes"][0]["encounter_ids"] = ["frost_01", "frost_02", "frost_03"], "DATA_COUNT")
	var no_phase1: bool = true
	var raw: Dictionary = V.validate({})
	no_phase1 = not raw["ok"] and raw["errors"].size() > 0
	check(no_phase1, "빈 데이터는 조용히 통과하지 않음")


# ───────────────────────── 3. 정수 산식 · 픽스처 ─────────────────────────

func _t_rules() -> void:
	# 검산 1: A0=10 200% → 20, k=1 → 22, W k=1 max_hp 112, 기본 공격 11
	check(rules.hit_damage(10, 200, rules.atk_pct(0), 0, true, 100, 100, 100) == 20, "검산1 무보정 스킬 20")
	check(rules.hit_damage(10, 200, rules.atk_pct(1), 0, true, 100, 100, 100) == 22, "검산1 k=1 스킬 22")
	check(rules.max_hp(100, 1) == 112, "검산1 max_hp k=1 = 112")
	check(rules.hit_damage(10, 100, rules.atk_pct(1), 0, false, 100, 100, 100) == 11, "검산1 k=1 기본 공격 11")
	# 검산 2 (qa_floor)
	var f: Dictionary = fx("qa_floor")["inputs"]
	check(rules.hit_damage(f["a0"], f["coeff"], f["atk_pct"], f["skill_extra"], true, f["crowd"], f["row_out"], f["incoming"]) == fx("qa_floor")["expected"]["damage"], "qa_floor 19 (중간 내림 미사용)")
	check(rules.hit_damage(8, 225, 110, 0, true, 100, 100, 100) == 19, "검산2 A0=8 225% atk110 → 19")
	check(rules.display_attack(8, 110, 100, 100) == 8, "표시 공격력 8(재사용 금지: 계산에는 원본 분자)")
	# 검산 3
	check(rules.hit_damage(10, 100, 100, 0, false, 70, 80, 85) == 4, "검산3 crowd70 row_out80 incoming85 → 4")
	var unit: Dictionary = {"hp": 100, "shield": 6, "shield_expires_at": 60}
	var r3: Dictionary = rules.apply_damage(unit, 4)
	check(r3["hp_loss"] == 0 and unit["shield"] == 2 and unit["hp"] == 100, "검산3 막 6 → HP 피해 0, 잔량 2")
	var sh: Dictionary = fx("qa_shield_hit")
	var u2: Dictionary = {"hp": sh["inputs"]["hp"], "shield": sh["inputs"]["shield"], "shield_expires_at": 60}
	rules.apply_damage(u2, sh["inputs"]["damage"])
	check(u2["shield"] == sh["expected"]["shield"] and u2["hp"] == sh["expected"]["hp"], "qa_shield_hit 막2 HP100")
	# 막 초과 피해
	var u3: Dictionary = {"hp": 10, "shield": 3, "shield_expires_at": 60}
	var r4: Dictionary = rules.apply_damage(u3, 8)
	check(r4["shield_loss"] == 3 and r4["hp_loss"] == 5 and u3["hp"] == 5 and u3["shield"] == 0 and u3["shield_expires_at"] == 0, "막 초과 피해: 잔량 0·만료 제거·HP 5")
	var u4: Dictionary = {"hp": 3, "shield": 0, "shield_expires_at": 0}
	rules.apply_damage(u4, 99)
	check(u4["hp"] == 0, "HP는 0 미만으로 내려가지 않음")
	# 검산 4 (qa_heal)
	var h: Dictionary = fx("qa_heal")
	var heal: int = rules.heal_amount(h["inputs"]["a0"], h["inputs"]["heal_coeff"], h["inputs"]["k"], {"g": h["inputs"]["g"], "badge_heal": h["inputs"]["badge_heal"]})
	check(heal == h["expected"]["heal"], "검산4 qa_heal 회복 16")
	check(mini(heal, h["inputs"]["missing_hp"]) == h["expected"]["healed"], "검산4 HP 6 부족이면 실제 회복 6")
	check(rules.heal_amount(7, 240, 0, {}) == rules.heal_amount(7, 240, 0, {"row_in": 25, "collision_atk": 30, "weapon_reduction": 15}), "회복은 incoming·충돌·피해감소와 무관")
	check(rules.heal_amount(7, 240, 0, {"opt_staff": 3, "badge_skill": 8}) == 16, "회복은 스킬 피해 보정(staff 옵션·배지)에 무관")
	check(rules.heal_amount(7, 240, 1, {}) == 18 and rules.heal_amount(7, 240, 0, {"badge_heal": 10}) == 18, "heal_pct(k)·badge_heal 반영")
	# qa_zero
	var z: Dictionary = fx("qa_zero")
	check(rules.fixed_damage(z["inputs"]["fixed"], z["inputs"]["incoming"]) == z["expected"]["damage"], "qa_zero 고정 피해1·incoming40 → 0 (최소 1 없음)")
	check(rules.fixed_damage(16, 125) == 20 and rules.fixed_damage(6, 85) == 5, "고정 피해는 incoming 만 반영 (16→20, 환경 6→5)")
	# qa_hp_train
	var ht: Dictionary = fx("qa_hp_train")
	check(rules.max_hp(ht["inputs"]["h0"], ht["inputs"]["k"]) == ht["expected"]["max_hp"], "qa_hp_train 112")
	check(rules.max_hp(100, 0, {"weapon_hp": 20}) == 120 and rules.max_hp(82, 0, {"weapon_hp": 20}) == 98, "방패 HP+20%p: 100→120, 82→98(floor)")
	check(rules.max_hp(100, 11, {"g": 5, "opt_shield": 3, "weapon_hp": 20, "meta_hp": 5, "race_hp": 100}) == 400, "max_hp% 상한 clamp 400")
	check(rules.max_hp(100, 11, {"g": 5, "opt_shield": 3, "meta_hp": 5}) == 309, "상한 미만은 그대로(100+132+40+12+25=309%)")
	check(rules.max_hp(10, 0, {"race_hp": -500}) == 0, "max_hp% 하한 clamp 1 → floor(10×1/100)=0")
	# 클램프
	check(rules.atk_pct(11, {"g": 5, "opt_sword": 3, "weapon_atk": 10, "meta_atk": 5, "isolated_atk": 20, "frenzy_atk": 60}) == 350, "atk_pct 상한 350")
	check(rules.atk_pct(0, {"collision_atk": 30, "race_atk": 0}) == 70 and rules.atk_pct(0, {"collision_atk": 100}) == 50, "atk_pct 하한 50, 충돌 차감")
	check(rules.incoming_pct({"row_in": 25}) == 125 and rules.incoming_pct({"row_in": 25, "weapon_reduction": 15}) == 110 and rules.incoming_pct({"weapon_reduction": 15}) == 85, "incoming_pct 합산")
	check(rules.incoming_pct({"weapon_reduction": 90}) == 40 and rules.incoming_pct({"row_in": 99}) == 160, "incoming_pct clamp 40..160")
	check(rules.basic_ticks(30, {"opt_bow": 3, "weapon_period": -2}) == 25 and rules.basic_ticks(12, {"opt_bow": 3}) == 12 and rules.basic_ticks(80, {"collision_period": 20}) == 90, "basic_ticks 합산·clamp 12..90")
	check(rules.skill_ticks(100, {"weapon_skill_cd": -8}) == 92 and rules.skill_ticks(60, {"weapon_skill_cd": -50}) == 50 and rules.skill_ticks(190, {"badge_skill_cd": 50}) == 200, "skill_ticks 합산·clamp 50..200")
	check(rules.hit_damage(10, 200, 100, 15, true, 100, 100, 100) == 23 and rules.hit_damage(10, 200, 100, 15, false, 100, 100, 100) == 20, "skill_extra 는 스킬 피해에만 적용(+15%p: 23 / 기본 20)")
	check(rules.crowd_factor(true) == 70 and rules.crowd_factor(false) == 100, "crowd_factor 70/100")
	# 보호막 qa_shield
	var qs: Dictionary = fx("qa_shield")
	var su: Dictionary = {"hp": 100, "shield": 0, "shield_expires_at": 0}
	var steps: Array = qs["inputs"]["steps"]
	for i in range(steps.size()):
		rules.grant_shield(su, steps[i]["amount"], steps[i]["duration"], steps[i]["t"])
		var ex: Dictionary = qs["expected"]["after"][i]
		check(su["shield"] == ex["remaining"] and su["shield_expires_at"] == ex["expires_at"], "qa_shield 단계 %d: 잔량 %d 만료 %d" % [i, ex["remaining"], ex["expires_at"]])
	rules.expire(su, 89)
	check(su["shield"] == 12, "t89 아직 유효")
	rules.expire(su, 90)
	check(su["shield"] == qs["expected"]["remaining_at_90"] and su["shield_expires_at"] == 0, "qa_shield t90 잔량 0 (t>=expires 제거)")
	var su2: Dictionary = {"hp": 1, "shield": 0, "shield_expires_at": 0}
	check(rules.grant_shield(su2, 6, 60, 5) == true and su2["shield_expires_at"] == 65, "잔량 0 에서 부여 → 교체")
	check(rules.grant_shield(su2, 6, 60, 30) == true and su2["shield_expires_at"] == 90, "같은 수치(≥) 재부여는 교체+만료 갱신")
	# 보호막 만료 후 정리 체인
	var su3: Dictionary = {"hp": 1, "shield": 5, "shield_expires_at": 50, "react_atk": 12, "react_atk_expires_at": 40}
	var gone: Array = rules.expire(su3, 45)
	check(gone == ["react_atk"] and su3["shield"] == 5, "일시 버프만 먼저 만료")
	# 줄 보정 (qa_shield_row / qa_w_back / qa_r_front)
	var sr: Dictionary = fx("qa_shield_row")
	for wid in ["staff", "shield"]:
		var rm: Dictionary = rules.row_mods("M", "F", wid)
		var ex2: Dictionary = sr["expected"][wid]
		var inc: int = rules.incoming_pct({"row_in": rm["incoming_add"], "weapon_reduction": rules.weapons[wid]["damage_reduction_pct"]})
		check(rm["incoming_add"] == ex2["row_in"] and inc == ex2["incoming"] and rm["warn"] == ex2["warn"], "qa_shield_row M 앞열 %s: row_in %d / 수신 %d / 경고 %s" % [wid, ex2["row_in"], ex2["incoming"], str(ex2["warn"])])
		check(rules.enemy_hit_damage(100, 1, 100, inc) == ex2["incoming"], "qa_shield_row 기본 타격 수신 %d%%" % ex2["incoming"])
	var wb: Dictionary = fx("qa_w_back")
	for wid in ["sword", "shield"]:
		var rm2: Dictionary = rules.row_mods("W", "B", wid)
		check(rm2["out_pct"] == wb["expected"][wid]["row_out"] and rm2["warn"] == wb["expected"][wid]["warn"], "qa_w_back W 뒤열 %s: row_out %d 경고 %s" % [wid, wb["expected"][wid]["row_out"], str(wb["expected"][wid]["warn"])])
	check(rules.hit_damage(10, 100, 100, 0, false, 100, rules.row_mods("W", "B", "sword")["out_pct"], 100) == 8 and rules.hit_damage(10, 100, 100, 0, false, 100, rules.row_mods("W", "B", "shield")["out_pct"], 100) == 10, "W 뒤열 검 8 / 방패 10")
	var rf: Dictionary = fx("qa_r_front")
	for wid in ["sword", "shield"]:
		var rm3: Dictionary = rules.row_mods("R", "F", wid)
		check(rm3["out_pct"] == rf["expected"][wid]["row_out"] and rm3["incoming_add"] == rf["expected"][wid]["row_in"], "qa_r_front R 앞열 %s: row_out %d row_in %d" % [wid, rf["expected"][wid]["row_out"], rf["expected"][wid]["row_in"]])
	check(rules.row_mods("R", "F", "shield")["warn"] == false and rules.row_mods("R", "F", "bow")["warn"] == true, "R 앞열 방패 경고 해제 / 활 경고")
	check(rules.row_mods("R", "B", "sword")["period_add"] == -2 and rules.row_mods("R", "B", "sword")["warn"] == false, "R 뒤열 주기 -2 (유리: 해제 대상 아님)")
	check(rules.row_mods("R", "B", "shield")["period_add"] == -2, "방패여도 R 뒤열 -2 유지")
	check(rules.row_mods("H", "F", "staff")["incoming_add"] == 20 and rules.row_mods("H", "F", "shield")["incoming_add"] == 0, "H 앞열 +20 / 방패 해제")
	check(rules.row_mods("W", "F", "sword")["warn"] == false and rules.row_mods("M", "B", "sword")["warn"] == false, "중립 줄 경고 없음")
	# 방패 실제 수신: 전열 M 방패 85 / 전열 H 방패 85 / R 앞열 방패 85
	for cls in ["M", "H", "R"]:
		var rmx: Dictionary = rules.row_mods(cls, "F", "shield")
		check(rules.incoming_pct({"row_in": rmx["incoming_add"], "weapon_reduction": 15}) == 85, "%s 앞열 방패 수신 85%%" % cls)
	# 적 산식
	check(rules.enemy_hp(165, 2, 100) == 239 and rules.enemy_hp(100, 2, 100) == 145 and rules.enemy_hp(980, 4, 100) == 2303, "enemy_hp 산식 239/145/2303")
	check(rules.enemy_hit_damage(7, 4, 100, 100) == 12 and rules.enemy_hit_damage(18, 4, 100, 100) == 31 and rules.enemy_hit_damage(7, 1, 100, 100) == 7, "enemy_hit_damage n=4 12/31, n=1 7")
	check(rules.enemy_hp(165, 1, 130) == 214 and rules.enemy_hit_damage(7, 1, 115, 100) == 8, "지역 배율(ash_mine) 적용")
	# xorshift32
	var rg1 = Rng.new(1, 0)
	check(rg1.state == 1 and rg1.next_u32() == 270369 and rg1.count == 1, "xorshift32 seed1 첫 출력 270369")
	var rg0 = Rng.new(0, 0)
	check(rg0.state == 1, "seed 0 → 1 치환")
	var rgs = Rng.new(0x5a5a5a5a, 0x5a5a5a5a)
	check(rgs.state == 1, "(seed XOR salt)=0 → state 1")
	var rgu = Rng.new(7, 1515870810)
	var okr: bool = true
	for i in range(200):
		okr = okr and rgu.uniform(2) in [0, 1]
	check(okr, "uniform(2) ∈ {0,1}")
	var ra = Rng.new(12345, 1515870810)
	var rb = Rng.new(12345, 1515870810)
	var same: bool = true
	for i in range(50):
		same = same and ra.uniform(4) == rb.uniform(4)
	check(same and ra.count == rb.count, "같은 seed·salt → 같은 열 + 소비 횟수")


# ───────────────────────── 4. 전장·대상 ─────────────────────────

func _fake_units(slots: Array, r) -> Array:
	var out: Array = []
	for sid in slots:
		var s: Dictionary = r.slot_defs[sid]
		out.append({"id": sid, "index": s["index"], "row": s["row"], "row_kind": String(sid).substr(0, 1), "hp": 10, "max_hp": 10})
	out.sort_custom(func(a, b): return a["index"] < b["index"])
	return out


func _t_geometry_and_targets() -> void:
	var r = Runner.new(d)
	var q: Dictionary = fx("qa_slots")["expected"]
	var edges: Array = r.slot_edges()
	check(edges.size() == q["edge_count"], "qa_slots 간선 %d개" % q["edge_count"])
	var deg: Dictionary = {}
	for e in edges:
		deg[e[0]] = int(deg.get(e[0], 0)) + 1
		deg[e[1]] = int(deg.get(e[1], 0)) + 1
	for sid in q["degree"].keys():
		check(int(deg.get(sid, 0)) == q["degree"][sid], "qa_slots 차수 %s = %d" % [sid, q["degree"][sid]])
	for pr in q["nonadjacent"]:
		check(not r.slot_adjacent(pr[0], pr[1]), "비인접 %s-%s" % [pr[0], pr[1]])
	var want_edges: Array = [["F1", "F2"], ["F2", "F3"], ["B1", "B2"], ["B2", "B3"], ["F1", "B1"], ["F2", "B2"], ["F3", "B3"]]
	for we in want_edges:
		check(r.slot_adjacent(we[0], we[1]) and r.slot_adjacent(we[1], we[0]), "간선 %s-%s (양방향)" % [we[0], we[1]])
	check(not r.slot_adjacent("F1", "B2") and not r.slot_adjacent("F3", "B2") and not r.slot_adjacent("B1", "B3"), "대각선·2칸 비인접")
	# qa_target
	var qt: Dictionary = fx("qa_target")
	var att_row: int = r.slot_defs[qt["inputs"]["attacker_slot"]]["row"]
	for cs in qt["inputs"]["cases"]:
		var picked: Array = Runner.select_targets(att_row, cs["mode"], _fake_units(cs["alive"], r))
		var ids: Array = picked.map(func(u): return u["id"])
		check(ids == cs["expect"], "qa_target %s %s → %s (got %s)" % [cs["mode"], str(cs["alive"]), str(cs["expect"]), str(ids)])
	# 행 차이 우선: 공격자 F3(row2) → B1(row0) B3(row2) 중 B3
	var p3: Array = Runner.select_targets(2, "FRONT", _fake_units(["B1", "B3"], r))
	check(p3[0]["id"] == "B3", "열 안에서 행 차이 최소(F3→B3)")
	var p4: Array = Runner.select_targets(0, "FRONT", _fake_units(["F2", "F3"], r))
	check(p4[0]["id"] == "F2", "행 차이 최소(F1→F2)")
	check(Runner.select_targets(1, "FRONT", []).is_empty(), "대상 없음 → 빈 배열")
	# HP 0 제외
	var dead: Array = _fake_units(["F1", "F2"], r)
	dead[0]["hp"] = 0
	check(Runner.select_targets(1, "FRONT", dead)[0]["id"] == "F2", "HP0 대상 제외")
	# qa_heal_ratio
	var hr: Dictionary = fx("qa_heal_ratio")
	var units: Array = []
	for x in hr["inputs"]["units"]:
		var s: Dictionary = r.slot_defs[x["slot"]]
		units.append({"id": x["slot"], "index": s["index"], "hp": x["hp"], "max_hp": x["max_hp"]})
	check(Runner.select_low_hp_ratio(units)["id"] == hr["expected"]["target_slot"], "qa_heal_ratio 40/80 vs 50/100 동률 → index 낮은 쪽")
	units[0]["hp"] = 41
	check(Runner.select_low_hp_ratio(units)["id"] == "F2", "분수 교차곱: 41/80 > 50/100 → F2")
	units[0]["hp"] = 0
	units[1]["hp"] = 0
	units[2]["hp"] = 3
	check(Runner.select_low_hp_ratio(units)["id"] == "F3", "HP0 제외")
	var full: Array = [{"id": "B1", "index": 3, "hp": 10, "max_hp": 10}, {"id": "F3", "index": 2, "hp": 10, "max_hp": 10}]
	check(Runner.select_low_hp_ratio(full)["id"] == "F3", "모두 최대 HP면 index 최소")
	check(Runner.select_low_hp_ratio([{"id": "x", "index": 0, "hp": 0, "max_hp": 5}]) == null, "살아 있는 대상 없으면 null")
	# 실제 전투에서 적이 대상을 고른다: 적 F2(row1) → 아군 F1/F3 동률 → F1
	var rr = _new([_u("a_0001", "W", "sword", "F1"), _u("a_0002", "W", "sword", "F3")], "frost_01")
	_step_to(rr, 55)
	var eb: Array = _ev(rr, "enemy_basic_cast", 55)
	check(eb.size() == 1 and eb[0]["target_id"] == "a_0001", "적 FRONT 기본 공격: F1/F3 동률 → F1")
	# 아군 BACK 스킬
	var rs = _new([_u("a_0001", "R", "bow", "F2")], "frost_02")
	_step_to(rs, 110)
	var sc: Array = _ev(rs, "skill_cast")
	check(sc.size() >= 1 and sc[0]["target_id"] == "e_2_4", "R-B(BACK) 는 뒤열 적 우선")
	var rs2 = _new([_u("a_0001", "R", "bow", "F2")], "frost_01")
	_step_to(rs2, 110)
	check(_ev(rs2, "skill_cast")[0]["target_id"] == "e_1_1", "BACK 대상이 없으면 앞열로")


# ───────────────────────── 5. 16 스킬 ─────────────────────────

func _t_skills() -> void:
	var cw: Dictionary = fx("qa_class_weapon")
	var seen: Dictionary = {}
	for cls in cw["inputs"]["classes"]:
		for wid in cw["inputs"]["weapons"]:
			var sk: Dictionary = rules.skill_for(cls, wid)
			check(not sk.is_empty(), "스킬 매핑 %s×%s" % [cls, wid])
			var n: int = 0
			for s in d["skills"]:
				if s["class_id"] == cls and s["weapon_id"] == wid:
					n += 1
			check(n == 1, "%s×%s 정확히 1스킬" % [cls, wid])
			seen[sk["id"]] = true
	check(seen.size() == cw["expected"]["skill_count"], "qa_class_weapon 유일 스킬 16개")
	# 16 스킬 전원 실제 발동(skill_cast) + 올바른 ID로 로그
	var cast: Dictionary = {}
	for cls in ["W", "M", "R", "H"]:
		for wid in ["sword", "bow", "staff", "shield"]:
			var r = _new([_u("a_0001", cls, wid, "F2")], "frost_02")
			var want_id: String = rules.skill_for(cls, wid)["id"]
			_step_to(r, 200)
			var casts: Array = _ev(r, "skill_cast")
			var hit: bool = false
			for e in casts:
				if e["skill_id"] == want_id:
					hit = true
			cast[want_id] = hit
			check(hit, "스킬 %s 실제 발동 (skill_cast)" % want_id)
			# 첫 시전 틱 = effective_skill_ticks
			if not casts.is_empty():
				check(casts[0]["tick"] == r.get_unit("a_0001")["skill_ticks"], "스킬 %s 첫 시전 tick = effective_skill_ticks (%d)" % [want_id, r.get_unit("a_0001")["skill_ticks"]])
	check(cast.size() == 16, "발동 확인한 스킬 16종")
	# 지팡이: 스킬 주기 -8
	var rst = _new([_u("a_0001", "M", "staff", "B2")], "frost_01")
	check(rst.get_unit("a_0001")["skill_ticks"] == 92 and rst.get_unit("a_0001")["next_skill"] == 92, "M 지팡이 스킬 주기 100-8=92")
	var rbw = _new([_u("a_0001", "W", "bow", "F2")], "frost_01")
	check(rbw.get_unit("a_0001")["basic_ticks"] == 28, "W 활 기본 주기 30-2=28")
	var rop = _new([_u("a_0001", "W", "bow", "F2", 0, 6, {"bow": 3})], "frost_01")
	check(rop.get_unit("a_0001")["basic_ticks"] == 25 and rop.get_unit("a_0001")["g"] == 3, "활 옵션3 → 기본 주기 -3, xp6 → g3")
	var rsw = _new([_u("a_0001", "W", "sword", "F2", 3, 3, {"sword": 3, "staff": 3})], "frost_01")
	var ru = rsw.get_unit("a_0001")
	check(ru["g"] == 2 and ru["atk_pct"] == 100 + 30 + 10 + 16 + 9 and ru["skill_extra"] == 15, "k3 g2 검+옵션: atk_pct 165, skill_extra 15")
	# 장비 ↔ 스킬 교체 시 스킬만 바뀐다
	check(rules.skill_for("W", "sword")["id"] == "W-S" and rules.skill_for("W", "shield")["id"] == "W-D", "장비를 바꾸면 해당 직업×장비 스킬로 교체")
	# 스킬 순서: 같은 tick 스킬 → 기본 공격 (W 방패 skill 90, 기본 30 → t=90 둘 다)
	var rb = _new([_u("a_0001", "W", "shield", "F2")], "frost_01")
	_step_to(rb, 90)
	var ord: Array = []
	for e in rb.events:
		if e["tick"] == 90 and (e["event_type"] == "skill_cast" or e["event_type"] == "basic_cast"):
			ord.append(e["event_type"])
	check(ord == ["skill_cast", "basic_cast"], "같은 tick: 스킬 먼저 → 기본 공격 (%s)" % str(ord))
	# 스킬 효과 순서: 타격→회복→보호막→(태그)
	var rh = _new([_u("a_0001", "H", "shield", "F2")], "frost_01")
	_step_to(rh, 100)
	var seq: Array = []
	for e in rh.events:
		if e["tick"] == 100 and e["action_order"] == _ev(rh, "skill_cast", 100)[0]["action_order"]:
			seq.append(e["event_type"])
	check(seq == ["skill_cast", "damage", "heal", "shield", "root"], "H-D 효과 순서 타격→회복→보호막→태그 (%s)" % str(seq))
	var rt: Array = _ev(rh, "root", 100).filter(func(e): return e["skill_id"] == "H-D")
	check(rt.size() == 1 and rt[0]["reaction_tag"] == "P" and rt[0]["depth"] == 0, "스킬 출력 태그 P 로그(H-D, depth 0)")


# ───────────────────────── 6. 힐러·방패·보호막 ─────────────────────────

func _t_heal_and_shield() -> void:
	# 자기 회복: 솔로 H-T(스킬 주기 92), 직전에 HP 6 부족 → 실제 회복 6, 원량 16
	var h: Dictionary = fx("qa_heal")
	var r = _new([_u("a_0001", "H", "staff", "F2")], "frost_01")
	_step_to(r, 91)
	var hu: Dictionary = r.get_unit("a_0001")
	hu["hp"] = hu["max_hp"] - h["inputs"]["missing_hp"]
	_step_to(r, 92)
	var he: Array = _ev(r, "heal", 92)
	check(he.size() == 1 and he[0]["target_id"] == "a_0001" and he[0]["payload"]["amount"] == h["expected"]["heal"], "H-T 자기 회복 원량 16")
	check(he[0]["payload"]["healed"] == h["expected"]["healed"] and hu["hp"] == hu["max_hp"], "HP 6 부족 → 실제 회복 6, 초과 소멸")
	# 파티: 가장 낮은 비율의 동료 회복
	var r2 = _new([_u("a_0001", "W", "sword", "F1"), _u("a_0002", "H", "staff", "F2")], "frost_01")
	_step_to(r2, 91)
	r2.get_unit("a_0001")["hp"] = 10
	_step_to(r2, 92)
	var he2: Array = _ev(r2, "heal", 92)
	check(he2.size() == 1 and he2[0]["target_id"] == "a_0001" and he2[0]["payload"]["healed"] == 16 and r2.get_unit("a_0001")["hp"] == 26, "H-T 저체력 아군(LOW_HP_RATIO) 회복 +16")
	# 모두 최대 HP 면 index 최소 대상, 초과 회복 소멸
	var r3 = _new([_u("a_0001", "W", "sword", "F1"), _u("a_0002", "H", "staff", "F2")], "frost_01")
	_step_to(r3, 91)
	for uu in r3.allies:
		uu["hp"] = uu["max_hp"]
	_step_to(r3, 92)
	var he3: Array = _ev(r3, "heal", 92)
	check(he3.size() == 1 and he3[0]["target_id"] == "a_0001" and he3[0]["payload"]["amount"] == 16 and he3[0]["payload"]["healed"] == 0, "모두 최대 HP → index 최소(a_0001), 회복 16 전부 초과 소멸")
	# 힐러 산식 k/g/배지 반영 (스킬 계수별)
	check(rules.heal_amount(7, 130, 0, {}) == 9 and rules.heal_amount(7, 160, 0, {}) == 11 and rules.heal_amount(7, 150, 0, {}) == 10, "H-S/B/D 회복 9/11/10")
	check(rules.heal_amount(7, 240, 3, {"g": 2, "opt_sword": 3}) == fdiv_test(7 * 240 * (100 + 30 + 16 + 9) * 100, 1000000), "회복 heal_pct = 100+10k+8g+3·opt_sword")

	# 방패 D: HP+20%p, 받는 피해 -15%p
	var rd = _new([_u("a_0001", "W", "shield", "F1", 0, 0), _u("a_0002", "M", "shield", "F2")], "frost_01")
	var w: Dictionary = rd.get_unit("a_0001")
	var m: Dictionary = rd.get_unit("a_0002")
	check(w["max_hp"] == 120 and w["incoming_pct"] == 85, "방패 W: max_hp 120, 수신 85%")
	check(m["max_hp"] == 98 and m["incoming_pct"] == 85, "방패 M 앞열: max_hp 98, 수신 85% (row_in 해제)")
	var rn = _new([_u("a_0001", "M", "staff", "F2")], "frost_01")
	check(rn.get_unit("a_0001")["incoming_pct"] == 125 and rn.get_unit("a_0001")["max_hp"] == 82, "비방패 M 앞열: 수신 125%")
	# 방패 돌진 W-D: 보호막 18, 첫 시전에서 적용(교체) → 이후 피해 흡수
	var rsd = _new([_u("a_0001", "W", "shield", "F2")], "frost_01")
	_step_to(rsd, 90)
	var u: Dictionary = rsd.get_unit("a_0001")
	var se: Array = _ev(rsd, "shield", 90)
	check(se.size() == 1 and se[0]["raw_coeff_or_fixed"] == 18 and se[0]["payload"]["remaining"] == 18 and se[0]["payload"]["expires_at"] == 150, "W-D 자신 보호막 18, 만료 t+60=150")
	# 보호막이 환경/적 피해를 먼저 흡수 (t=110 늑대 기본 4 → 85% = 3)
	_step_to(rsd, 110)
	var dm: Array = _ev(rsd, "damage", 110)
	var dd: Array = dm.filter(func(e): return e["target_id"] == "a_0001")
	check(dd.size() == 1 and dd[0]["damage"] == 3 and dd[0]["shield_loss"] == 3 and dd[0]["hp_loss"] == 0 and u["shield"] == 15, "방패 W: 늑대 기본 4×0.85=3 → 막 흡수(잔량 15)")
	# 만료: t=150 틱 시작에 제거
	_step_to(rsd, 149)
	var before: int = u["shield"]
	_step_to(rsd, 150)
	check(before > 0 and u["shield"] == 0 and _ev(rsd, "shield_expire", 150).size() == 1, "보호막 t>=만료 틱 시작에 제거")
	# 단일 잔량 교체/유지 (qa_shield 를 전투 안에서): 잔량 10 만료 500 상태에서 W-S(막 6) → 유지
	var rk = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	_step_to(rk, 99)
	var ku: Dictionary = rk.get_unit("a_0001")
	ku["shield"] = 10
	ku["shield_expires_at"] = 500
	_step_to(rk, 100)
	check(_ev(rk, "shield_kept", 100).size() == 1 and ku["shield"] == 10 and ku["shield_expires_at"] == 500, "새 막 6 < 잔량 10 → 잔량·만료 유지(shield_kept)")
	var rk2 = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	_step_to(rk2, 99)
	var ku2: Dictionary = rk2.get_unit("a_0001")
	ku2["shield"] = 6
	ku2["shield_expires_at"] = 120
	_step_to(rk2, 100)
	check(_ev(rk2, "shield", 100).size() == 1 and ku2["shield"] == 6 and ku2["shield_expires_at"] == 160, "새 막 6 ≥ 잔량 6 → 교체, 만료 160")


func fdiv_test(a: int, b: int) -> int:
	return CoreRules.fdiv(a, b)


# ───────────────────────── 7. 다중 타격 ─────────────────────────

func _t_multi_hit() -> void:
	var mh: Dictionary = fx("qa_multi_hit")
	var r = _new([_u("a_0001", "R", "sword", "F2")], mh["inputs"]["enemy_encounter"])
	_step_to(r, 79)
	var wolf: Dictionary = r.get_unit("e_2_1")
	var hunter: Dictionary = r.get_unit("e_2_4")
	var hunter_before: int = hunter["hp"]
	wolf["hp"] = mh["inputs"]["first_target_hp"]
	_step_to(r, 80)
	var casts: Array = _ev(r, "skill_cast", 80)
	check(casts.size() == 1 and casts[0]["skill_id"] == mh["inputs"]["skill_id"], "R-S(연격) t=80 시전")
	var hits: Array = _ev(r, "damage", 80).filter(func(e): return e["skill_id"] == "R-S")
	check(hits.size() == mh["expected"]["hit_events"] and hits[0]["target_id"] == "e_2_1" and wolf["hp"] == 0, "qa_multi_hit 첫 타로 표적 사망 → 두 번째 타격 미발동")
	check(hunter["hp"] == hunter_before and mh["expected"]["second_target_untouched"], "재표적 없음: 다른 적(사냥꾼) 피해 0")
	check(not r.finished and _ev(r, "ko", 80).size() == 1, "한 적만 쓰러지면 전투 계속")
	# 대조: 사망하지 않으면 두 타격 모두 발동 (타격당 9)
	var r2 = _new([_u("a_0001", "R", "sword", "F2")], "frost_02")
	_step_to(r2, 80)
	var h2: Array = _ev(r2, "damage", 80).filter(func(e): return e["skill_id"] == "R-S")
	check(h2.size() == 2 and h2[0]["damage"] == 9 and h2[1]["damage"] == 9, "대조: 생존 시 2타 각 9")


# ───────────────────────── 8. 적 HP ─────────────────────────

func _t_enemy_hp() -> void:
	var r = Runner.new(d)
	var q: Dictionary = fx("qa_enemy_hp")
	var hp: Array = r.preview_enemy_hp(q["inputs"]["encounter_id"], q["inputs"]["n"])
	check(hp == q["expected"]["hp"] and r.preview_enemy_total(q["inputs"]["encounter_id"], q["inputs"]["n"]) == q["expected"]["total"], "qa_enemy_hp E2 n=2 개별 522/304 총 826")
	check(r.preview_enemy_hp("frost_03", 3) == [1026, 513] and r.preview_enemy_total("frost_03", 3) == 1539, "E3 n=3 1026/513 총 1539")
	check(r.preview_enemy_hp("frost_04", 4) == [2491] and r.preview_enemy_hp("frost_04", 1) == [1060], "E4 n=4 보스 2491 / n=1 1060")
	check(r.preview_enemy_total("frost_01", 1) == 205 and r.preview_enemy_total("frost_02", 1) == 570, "E1 205 / E2 n=1 570")
	# 실제 전투 유닛 HP 도 동일
	var party4: Array = [_u("a_0001", "W", "sword", "F1"), _u("a_0002", "W", "sword", "F3"), _u("a_0003", "M", "staff", "B1"), _u("a_0004", "H", "staff", "B3")]
	var rr = _new(party4, "frost_04")
	check(rr.get_unit("e_4_1")["hp"] == 2491 and rr.get_unit("e_4_1")["max_hp"] == 2491, "전투 유닛 보스 HP 2491 (n=4)")
	var r2 = _new([_u("a_0001", "W", "sword", "F2"), _u("a_0002", "R", "bow", "B2")], "frost_02")
	check(r2.get_unit("e_2_1")["hp"] == 522 and r2.get_unit("e_2_4")["hp"] == 304, "전투 유닛 E2 n=2 522/304")
	# 정식 지역 배율은 HP 에 적용(ash_01 n=1: 165×130%=214, 120×130%=156)
	check(r.preview_enemy_hp("ash_01", 1) == [214, 156] and r.preview_enemy_hp("glass_04", 1) == [1568, 192, 192], "지역 배율 ash/glass HP")
	# 숨은 보정 없음: 같은 n이면 파티 구성·기량에 무관
	var r3 = _new([_u("a_0001", "W", "sword", "F2", 11, 15, {"sword": 3})], "frost_04")
	check(r3.get_unit("e_4_1")["hp"] == 1060, "파티가 강해져도 적 HP 보정 없음")


# ───────────────────────── 9. E1~E4 승패 ─────────────────────────

func _reps() -> Dictionary:
	return {
		"frost_01": [_u("a_0001", "W", "sword", "F2")],
		"frost_02": [_u("a_0001", "W", "shield", "F1", 1), _u("a_0002", "R", "bow", "B2", 1)],
		"frost_03": [_u("a_0001", "W", "shield", "F1", 2, 3, {"sword": 1}), _u("a_0002", "H", "staff", "B1", 2), _u("a_0003", "R", "bow", "B3", 2, 1, {"bow": 1})],
		"frost_04": [_u("a_0001", "W", "shield", "F1", 3, 3, {"shield": 1}), _u("a_0002", "W", "sword", "F3", 3, 3),
			_u("a_0003", "H", "staff", "B1", 3), _u("a_0004", "M", "staff", "B3", 3, 3, {"staff": 1})],
	}


func _t_battles() -> void:
	var reps: Dictionary = _reps()
	for enc in ["frost_01", "frost_02", "frost_03", "frost_04"]:
		var r = _new(reps[enc], enc)
		var res: String = r.run_to_end()
		check(res in ["WIN", "LOSS", "TIMEOUT"] and r.finished and r.tick <= 1200 and r.tick >= 1, "%s 대표 편성 정상 종료 (%s, tick %d)" % [enc, res, r.tick])
		print("  [info] %s n=%d → %s tick=%d ally_hp=%s enemy_hp=%s" % [enc, reps[enc].size(), res, r.tick, str(r.get_result()["ally_hp"]), str(r.get_result()["enemy_hp"])])
		check(not r.step_tick(), "종료 후 step_tick 은 아무것도 하지 않음 (%s)" % enc)
		check(_ev(r, "result").size() == 1 and _ev(r, "result")[0]["outcome"] == res, "result 이벤트 1회 (%s)" % enc)
	# E1 승리 조합
	var w = _new(reps["frost_01"], "frost_01")
	check(w.run_to_end() == "WIN", "E1 솔로 전사(검, 무보정) 승리")
	var w2 = _new(reps["frost_01"], "frost_01")
	check(w2.run_to_end() == "WIN" and w2.tick == w.tick, "E1 승리 재현(같은 tick)")
	# E1 의 전제: 이론 화력이 늑대 HP 보다 큼 (재현 가능한 조건)
	var a0: int = d["classes"][0]["atk"]
	var basic: int = rules.hit_damage(a0, 100, rules.atk_pct(0, {"weapon_atk": 10}), 0, false, 100, 100, 100)
	var skill: int = rules.hit_damage(a0, 200, rules.atk_pct(0, {"weapon_atk": 10}), 0, true, 100, 100, 100)
	var bt: int = d["classes"][0]["basic_ticks"]
	var st: int = rules.skill_for("W", "sword")["cd_ticks"]
	var dps_total: int = basic * (1200 / bt) + skill * (1200 / st)
	check(basic == 11 and skill == 22 and dps_total == 704, "전제: 무보정 W 검 기본 11·스킬 22·1200틱 합 704 (스펙 §5.4)")
	check(dps_total > 205, "전제: 704 > 늑대 205 (E1 승리 가능)")
	# E4 솔로 무보정은 패배
	var boss_hp: int = rules.enemy_hp(980, 1, 100)
	check(boss_hp == 980 and dps_total < boss_hp, "전제: 이론 최대 화력 704 < 보스 HP 980 → 솔로 무보정은 보스를 쓰러뜨릴 수 없음")
	var b = _new([_u("a_0001", "W", "sword", "F2")], "frost_04")
	var br: String = b.run_to_end()
	check(br == "LOSS" or br == "TIMEOUT", "E4 솔로 무보정 전사 패배 (%s tick %d)" % [br, b.tick])
	check(b.get_unit("e_4_1")["hp"] > 0, "E4 솔로: 보스 생존")
	# 솔로 사냥꾼 취약 확인: E4 솔로 M(마법사) 도 패배
	var bm = _new([_u("a_0001", "M", "staff", "B2")], "frost_04")
	var bmr: String = bm.run_to_end()
	check(bmr == "LOSS" or bmr == "TIMEOUT", "E4 솔로 마법사 무보정 패배 (%s)" % bmr)
	# 정식 12전투 모두 헤드리스로 끝까지 실행 가능 (진행 불능 0)
	for e in d["encounters"]:
		var rf = _new([_u("a_0001", "W", "sword", "F2")], e["id"])
		var rr: String = rf.run_to_end()
		check(rr in ["WIN", "LOSS", "TIMEOUT"] and rf.tick <= 1200, "정식 전투 %s 솔로 헤드리스 종료 (%s)" % [e["id"], rr])


# ───────────────────────── 10. 보스 2페이즈 ─────────────────────────

func _t_boss_phase() -> void:
	var q: Dictionary = fx("qa_enemy_special")
	# n=2 (F1,F3): 단일은 index 최소 F1, 광역은 F1+F3
	var r = _new([_u("a_0001", "W", "sword", "F1"), _u("a_0002", "W", "sword", "F3")], q["inputs"]["encounter_id"])
	_huge(r, "ally")
	r.get_unit("e_4_1")["hp"] = 100000000
	r.get_unit("e_4_1")["max_hp"] = 100000000
	var res: String = r.run_to_end()
	check(res == "TIMEOUT" and r.tick == 1200, "보스전 불사 파티 → TIMEOUT tick 1200")
	var tel: Array = _ev(r, "telegraph_enemy")
	var tel_ticks: Array = tel.map(func(e): return e["tick"])
	check(tel_ticks.slice(0, 3) == q["expected"]["warn_ticks"], "qa_enemy_special 예고 t=140/300/460")
	var casts: Array = _ev(r, "enemy_special_cast")
	check(casts.map(func(e): return e["tick"]) == [160, 320, 480, 640, 800, 960, 1120], "보스 특수 타격 t=160,320,480,640,800,960,1120")
	for i in range(3):
		check(casts[i]["payload"]["target_ids"].size() == q["expected"]["targets"][i], "특수 %d회째 대상 수 %d (%s)" % [i + 1, q["expected"]["targets"][i], str(casts[i]["payload"]["target_ids"])])
	check(casts[0]["payload"]["target_ids"] == ["a_0001"] and casts[1]["payload"]["target_ids"] == ["a_0001"], "t=160·320 단일(FRONT, 동률 index 최소 F1)")
	check(casts[2]["payload"]["target_ids"] == ["a_0001", "a_0002"], "t=480 부터 광역(FRONT_ALL)")
	for i in range(3, 7):
		check(casts[i]["payload"]["phase"] == 2 and casts[i]["payload"]["target_ids"].size() == 2, "특수 %d회째 광역 2페이즈" % (i + 1))
	check(casts[0]["payload"]["phase"] == 1 and casts[1]["payload"]["phase"] == 1 and casts[2]["payload"]["phase"] == 2, "예정 tick 기준 페이즈(400틱 전후)")
	check(casts[0]["raw_coeff_or_fixed"] == 12 and casts[1]["raw_coeff_or_fixed"] == 12 and casts[2]["raw_coeff_or_fixed"] == 30, "특수 raw 12/12/30")
	for i in range(3):
		var tk: int = casts[i]["tick"]
		var dm: Array = _ev(r, "damage", tk).filter(func(e): return e["outcome"] == "enemy_special")
		check(dm.size() == q["expected"]["targets"][i] and dm[0]["damage"] == q["expected"]["damage"][i], "t=%d 특수 피해 %d × %d명" % [tk, q["expected"]["damage"][i], q["expected"]["targets"][i]])
	# 예고→타격 간격 20틱, 예고에 N·W 사건
	for i in range(tel.size()):
		check(tel[i]["payload"]["hit_tick"] - tel[i]["tick"] == 20, "예고 %d: 타격 20틱 전" % (i + 1))
	var roots_at_140: Array = _ev(r, "root", 140)
	check(roots_at_140.map(func(e): return e["reaction_tag"]).slice(0, 2) == ["N", "W"] and roots_at_140[0]["actor_id"] == "a_0001" and roots_at_140[0]["payload"]["enemy_slot"] == "F2",
		"예고 tick: origin=위협 대상 index 최소, N 1회 → W 1회(enemy_slot=공격자)")
	# n=4: 단일 12→21? (n=4 damage 175%): raw12 → 21, raw18 → 31, 기본 7 → 12
	var p4: Array = [_u("a_0001", "W", "sword", "F1"), _u("a_0002", "W", "sword", "F3"), _u("a_0003", "H", "staff", "B1"), _u("a_0004", "M", "staff", "B3")]
	var r4 = _new(p4, "frost_04")
	_huge(r4, "ally")
	_step_to(r4, 480)
	var dm4: Array = _ev(r4, "damage", 480).filter(func(e): return e["outcome"] == "enemy_special")
	check(dm4.size() == 2 and dm4[0]["damage"] == 52 and dm4[1]["damage"] == 52, "n=4 2페이즈 광역 52 (30×175%)")
	var dm4a: Array = _ev(r4, "damage", 160).filter(func(e): return e["outcome"] == "enemy_special")
	check(dm4a.size() == 1 and dm4a[0]["damage"] == 21, "n=4 1페이즈 단일 12×1.75=21")
	var eb4: Array = _ev(r4, "damage", 50).filter(func(e): return e["outcome"] == "enemy_basic")
	check(eb4.size() == 1 and eb4[0]["damage"] == 12, "n=4 보스 기본 7→12 (스펙 §5.2)")
	# n=1: 기본 7, 광역 18
	var r1 = _new([_u("a_0001", "W", "sword", "F2")], "frost_04")
	_huge(r1, "ally")
	_step_to(r1, 480)
	check(_ev(r1, "damage", 50).filter(func(e): return e["outcome"] == "enemy_basic")[0]["damage"] == 7, "n=1 보스 기본 7")
	check(_ev(r1, "damage", 480).filter(func(e): return e["outcome"] == "enemy_special")[0]["damage"] == 30, "n=1 보스 광역 30")
	# 광역 대상은 예고 시점의 열 전원: 앞열이 모두 죽어도 B로 새로 지정하지 않는다
	var rk = _new([_u("a_0001", "W", "sword", "F1"), _u("a_0002", "W", "sword", "F3"), _u("a_0003", "H", "staff", "B2")], "frost_04")
	_huge(rk, "ally")
	_step_to(rk, 465)
	check(_ev(rk, "telegraph_enemy", 460)[0]["payload"]["target_ids"] == ["a_0001", "a_0002"], "예고 시점(t=460)에 F열 전원 잠금")
	rk.get_unit("a_0001")["hp"] = 0
	_step_to(rk, 480)
	var dmk: Array = _ev(rk, "damage", 480).filter(func(e): return e["outcome"] == "enemy_special")
	check(dmk.size() == 1 and dmk[0]["target_id"] == "a_0002", "예고 후 죽은 대상만 타격하지 않음(재표적 없음)")


# ───────────────────────── 11. 환경 ─────────────────────────

func _t_environment() -> void:
	var q: Dictionary = fx("qa_environment")
	# 독립 RNG 로 기대 열 계산 (seed → 5회)
	var seed_mixed: int = 0
	for sd in range(1, 400):
		var rg = Rng.new(sd, d["rng"]["environment_salt"])
		var picks: Array = []
		for i in range(5):
			picks.append(rg.uniform(2))
		if 0 in picks and 1 in picks:
			seed_mixed = sd
			break
	check(seed_mixed > 0, "F/B 가 모두 나오는 시드를 찾음 (%d)" % seed_mixed)
	var rg2 = Rng.new(seed_mixed, d["rng"]["environment_salt"])
	var picks2: Array = []
	for i in range(5):
		picks2.append(rg2.uniform(2))
	var r = _new([_u("a_0001", "W", "sword", "F2")], q["inputs"]["encounter_id"], seed_mixed)
	_huge(r)
	var res: String = r.run_to_end()
	check(res == "TIMEOUT", "환경 검증 전투 TIMEOUT")
	var tel: Array = _ev(r, "telegraph_env")
	check(tel.map(func(e): return e["tick"]) == [100, 340, 580, 820, 1060], "환경 예고 tick = hit-20")
	check(tel.map(func(e): return e["payload"]["rng_pick"]) == picks2, "환경 열 선택 = 독립 xorshift32(salt 0x5a5a5a5a) uniform(2) 순서")
	check(tel.map(func(e): return e["payload"]["col"]) == picks2.map(func(p): return "F" if p == 0 else "B"), "0=F, 1=B")
	var hits: Array = _ev(r, "environment_hit")
	check(hits.map(func(e): return e["tick"]) == q["inputs"]["hit_ticks"], "환경 타격 tick 120/360/600/840/1080 (아직 6)")
	var f_picks: int = picks2.count(0)
	var env_dmg: Array = r.events.filter(func(e): return e["event_type"] == "damage" and e["outcome"] == "environment")
	check(env_dmg.size() == f_picks, "F열 선택 횟수(%d)만큼만 피해 발생, 빈 열(B)은 피해 0" % f_picks)
	for e in env_dmg:
		check(e["damage"] == 6 and e["actor_id"] == null, "환경 피해 6 (공격자 없음, 적 배율 미적용)")
	var w_env: Array = r.events.filter(func(e): return e["event_type"] == "root" and e["reaction_tag"] == "W" and e["payload"]["enemy_slot"] == null)
	check(w_env.size() == f_picks, "qa_environment 빈 열이면 W 사건 0 (F열 %d회만 W)" % f_picks)
	for i in range(5):
		var tk: int = tel[i]["tick"]
		var wt: Array = _ev(r, "root", tk).filter(func(e): return e["payload"]["enemy_slot"] == null)
		check(wt.size() == (1 if picks2[i] == 0 else 0), "환경 예고 %d(%s열): W %d회" % [i + 1, "F" if picks2[i] == 0 else "B", 1 if picks2[i] == 0 else 0])
		if picks2[i] == 1:
			check(q["expected"]["empty_column_damage"] == 0 and _ev(r, "damage", hits[i]["tick"]).filter(func(e): return e["outcome"] == "environment").is_empty(), "빈 열 타격(t=%d) 피해 0" % hits[i]["tick"])
	# 같은 seed 재현
	var r2 = _new([_u("a_0001", "W", "sword", "F2")], q["inputs"]["encounter_id"], seed_mixed)
	_huge(r2)
	r2.run_to_end()
	check(var_to_str(r.events) == var_to_str(r2.events) and r.get_result()["rng_count"] == r2.get_result()["rng_count"], "같은 seed → 환경 로그·RNG 소비 동일")
	check(r.get_result()["rng_count"] >= 5, "환경 RNG 소비 기록(>=5)")
	# 방패: 환경 6 → 85% = 5, 보호막 흡수
	var seed_f: int = 0
	for sd in range(1, 400):
		if Rng.new(sd, d["rng"]["environment_salt"]).uniform(2) == 0:
			seed_f = sd
			break
	var rs = _new([_u("a_0001", "W", "shield", "F2")], "frost_01", seed_f)
	_huge(rs)
	_step_to(rs, 120)
	var ed: Array = _ev(rs, "damage", 120).filter(func(e): return e["outcome"] == "environment")
	check(ed.size() == 1 and ed[0]["damage"] == 5, "방패 착용: 환경 floor(6×85/100)=5")
	# 두 열 모두 있는 파티: 선택된 열만 맞는다
	var seed_b: int = 0
	for sd in range(1, 400):
		if Rng.new(sd, d["rng"]["environment_salt"]).uniform(2) == 1:
			seed_b = sd
			break
	var rb = _new([_u("a_0001", "W", "sword", "F1"), _u("a_0002", "R", "bow", "B2")], "frost_01", seed_b)
	_huge(rb)
	_step_to(rb, 120)
	var eb: Array = _ev(rb, "damage", 120).filter(func(e): return e["outcome"] == "environment")
	check(eb.size() == 1 and eb[0]["target_id"] == "a_0002", "B열 선택 시 B열 아군만 피해(R 뒤열)")
	# 환경 none 지역에서는 예약이 없다 (RNG 미소비)
	var rn = _new([_u("a_0001", "W", "sword", "F2")], "ash_01")
	_huge(rn)
	rn.run_to_end()
	check(_ev(rn, "telegraph_env").is_empty() and _ev(rn, "environment_hit").is_empty() and rn.get_result()["rng_count"] == 0, "환경 none: 예고·타격 없음, RNG 소비 0")
	# 전투가 이미 끝났으면 환경 RNG 호출 금지: E1 승리(t≈390) 이후 소비 수 = 그때까지의 예고 수
	var rw = _new([_u("a_0001", "W", "sword", "F2")], "frost_01", seed_mixed)
	rw.run_to_end()
	var tel_cnt: int = _ev(rw, "telegraph_env").size()
	check(rw.get_result()["rng_count"] == tel_cnt and tel_cnt < 5, "전투 종료 후 환경 RNG 미호출 (예고 %d회 = 소비 %d)" % [tel_cnt, rw.get_result()["rng_count"]])
	# 피해 대상 집합은 예고 시점에 잠긴다(예고 후 죽은 대상 제외)
	var rl = _new([_u("a_0001", "W", "sword", "F1"), _u("a_0002", "W", "sword", "F3")], "frost_01", seed_f)
	_huge(rl)
	_step_to(rl, 110)
	rl.get_unit("a_0001")["hp"] = 0
	_step_to(rl, 120)
	var el: Array = _ev(rl, "damage", 120).filter(func(e): return e["outcome"] == "environment")
	check(el.size() == 1 and el[0]["target_id"] == "a_0002", "환경 잠금 대상 중 예고 후 죽은 아군은 제외")


# ───────────────────────── 12. 틱 순서·종료 ─────────────────────────

func _t_tick_order_and_limits() -> void:
	var q: Dictionary = fx("qa_tick_order")
	for pair in [[q["inputs"]["odd_tick"], "ally"], [q["inputs"]["even_tick"], "enemy"]]:
		var t: int = pair[0]
		var r = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
		_huge(r)
		_step_to(r, t - 1)
		r.get_unit("a_0001")["next_basic"] = t
		r.get_unit("e_1_1")["next_basic"] = t
		_step_to(r, t)
		var order: Array = []
		for e in r.events:
			if e["tick"] == t and (e["event_type"] == "basic_cast" or e["event_type"] == "enemy_basic_cast"):
				order.append("ally" if e["event_type"] == "basic_cast" else "enemy")
		var want: Array = ["ally", "enemy"] if pair[1] == "ally" else ["enemy", "ally"]
		check(order == want, "qa_tick_order t=%d(%s): %s 먼저 (%s)" % [t, "홀수" if t % 2 == 1 else "짝수", pair[1], str(order)])
		check(pair[1] == (q["expected"]["odd_first"] if t % 2 == 1 else q["expected"]["even_first"]), "fixture 기대값 일치 t=%d" % t)
	# 사망자는 행동 X: 홀수 tick — 아군이 먼저 적을 쓰러뜨리면 적은 행동하지 않는다
	var ro = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	_step_to(ro, 8)
	ro.get_unit("a_0001")["next_basic"] = 9
	ro.get_unit("e_1_1")["next_basic"] = 9
	ro.get_unit("e_1_1")["hp"] = 1
	_step_to(ro, 9)
	check(ro.result == "WIN" and ro.tick == 9 and _ev(ro, "enemy_basic_cast", 9).is_empty(), "홀수 tick: 아군 선공으로 적 전멸 → 적 행동 없음, 즉시 WIN")
	# 짝수 tick — 적이 먼저 행동하고 그 뒤 아군이 쓰러뜨린다
	var re = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	_step_to(re, 9)
	re.get_unit("a_0001")["next_basic"] = 10
	re.get_unit("e_1_1")["next_basic"] = 10
	re.get_unit("e_1_1")["hp"] = 1
	_step_to(re, 10)
	check(re.result == "WIN" and _ev(re, "enemy_basic_cast", 10).size() == 1, "짝수 tick: 적 선공 후 아군이 적을 쓰러뜨림")
	# 아군이 먼저 죽으면 해당 아군은 행동하지 않는다(짝수 tick)
	var rd = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	_step_to(rd, 9)
	rd.get_unit("a_0001")["next_basic"] = 10
	rd.get_unit("e_1_1")["next_basic"] = 10
	rd.get_unit("a_0001")["hp"] = 1
	_step_to(rd, 10)
	check(rd.result == "LOSS" and _ev(rd, "basic_cast", 10).is_empty(), "짝수 tick: 적 선공으로 아군 전멸 → 아군 행동 없음, LOSS")
	# qa_tick_limit
	var tl: Dictionary = fx("qa_tick_limit")
	var r1 = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	_huge(r1)
	check(r1.run_to_end() == tl["expected"]["both_alive"] and r1.tick == tl["inputs"]["max_ticks"], "qa_tick_limit t=1200 양측 생존 → TIMEOUT")
	var r2 = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	_huge(r2)
	_step_to(r2, 1199)
	check(not r2.finished, "t=1199 까지는 계속")
	r2.get_unit("e_1_1")["hp"] = 1
	_step_to(r2, 1200)
	check(r2.result == tl["expected"]["only_enemy_dead"] and r2.tick == 1200, "qa_tick_limit t=1200 적만 전멸 → WIN (TIMEOUT 아님)")
	var r3 = _new([_u("a_0001", "W", "sword", "F2")], "frost_02")
	_huge(r3)
	_step_to(r3, 1199)
	r3.get_unit("a_0001")["hp"] = 1
	_step_to(r3, 1200)
	check(r3.result == "LOSS" and r3.tick == 1200 and _ev(r3, "basic_cast", 1200).is_empty(), "t=1200 아군 전멸(사냥꾼 기본 60틱) → LOSS, 아군 행동 없음")
	# 동시 전멸 LOSS (판정 우선순위)
	var r4 = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	r4.get_unit("a_0001")["hp"] = 0
	r4.get_unit("e_1_1")["hp"] = 0
	check(r4.evaluate_result() == tl["expected"]["both_dead"], "qa_tick_limit 양쪽 전멸 → LOSS(아군 전멸 우선)")
	r4.get_unit("a_0001")["hp"] = 5
	check(r4.evaluate_result() == "WIN", "적만 전멸 → WIN")
	r4.get_unit("a_0001")["hp"] = 0
	r4.get_unit("e_1_1")["hp"] = 5
	check(r4.evaluate_result() == "LOSS", "아군만 전멸 → LOSS")
	r4.get_unit("a_0001")["hp"] = 5
	check(r4.evaluate_result() == "CONTINUE", "양쪽 생존 → CONTINUE")
	# 종료 즉시 이후 행동 폐기: 아군 스킬로 적 전멸 → 같은 그룹 뒤 기본 공격/태그 없음
	var r5 = _new([_u("a_0001", "W", "shield", "F2")], "frost_01")
	_step_to(r5, 89)
	r5.get_unit("e_1_1")["hp"] = 1
	_step_to(r5, 90)
	check(r5.result == "WIN" and _ev(r5, "basic_cast", 90).is_empty() and _ev(r5, "root", 90).is_empty(), "종결 즉시 남은 행동(기본 공격)·태그 폐기")
	# 만료는 틱 시작: 만료 tick 의 적 타격은 보호막 없이 들어간다
	var r6 = _new([_u("a_0001", "W", "sword", "F2")], "frost_01")
	_huge(r6)
	_step_to(r6, 99)
	var ua: Dictionary = r6.get_unit("a_0001")
	ua["shield"] = 50
	ua["shield_expires_at"] = 110
	_step_to(r6, 110)
	var dm: Array = _ev(r6, "damage", 110).filter(func(e): return e["outcome"] == "enemy_basic")
	check(dm.size() == 1 and dm[0]["shield_loss"] == 0 and dm[0]["hp_loss"] == 4, "t>=만료 틱: 같은 tick 적 공격은 보호막 적용 못 받음")


# ───────────────────────── 13. 예고 취소 ─────────────────────────

func _t_telegraph_cancel() -> void:
	# 공격자(늑대 F2)가 예고(t=140) 후 타격 전(t=150)에 사망 → 예약 전체 취소
	var r = _new([_u("a_0001", "W", "sword", "F2")], "frost_02")
	_huge(r, "ally")
	_step_to(r, 149)
	check(_ev(r, "telegraph_enemy").filter(func(e): return e["actor_id"] == "e_2_1").size() == 1, "t=140 늑대 특수 예고 발생")
	r.get_unit("e_2_1")["hp"] = 1
	_step_to(r, 150)
	check(r.get_unit("e_2_1")["hp"] == 0, "t=150 아군 기본 공격이 늑대를 쓰러뜨림")
	_step_to(r, 160)
	check(_ev(r, "special_cancel", 160).size() == 1 and _ev(r, "enemy_special_cast", 160).filter(func(e): return e["actor_id"] == "e_2_1").is_empty(), "qa_telegraph_cancel 공격자 사망 → 예약 취소")
	var wolf_dmg: Array = r.events.filter(func(e): return e["event_type"] == "damage" and e["actor_id"] == "e_2_1" and e["tick"] > 150)
	check(wolf_dmg.is_empty(), "취소 후 늑대 피해 0")
	# 취소된 늑대는 이후 예고도 하지 않는다
	_step_to(r, 400)
	check(_ev(r, "telegraph_enemy").filter(func(e): return e["actor_id"] == "e_2_1" and e["tick"] > 150).is_empty(), "사망한 적은 이후 예고 없음")
	# 대상 사망: 고개 파수꾼(FRONT_ALL) 예고(160) 후 대상 1명이 죽으면 그 대상만 타격 안 함
	var r2 = _new([_u("a_0001", "W", "sword", "F1"), _u("a_0002", "W", "sword", "F3"), _u("a_0003", "H", "staff", "B2")], "frost_03")
	_huge(r2, "ally")
	_step_to(r2, 161)
	check(_ev(r2, "telegraph_enemy", 160)[0]["payload"]["target_ids"] == ["a_0001", "a_0002"], "예고 t=160 에 F열 전원 잠금")
	r2.get_unit("a_0002")["hp"] = 0
	_step_to(r2, 180)
	var d2: Array = _ev(r2, "damage", 180).filter(func(e): return e["outcome"] == "enemy_special")
	check(d2.size() == 1 and d2[0]["target_id"] == "a_0001", "예고 후 사망한 대상은 제외, 새 표적 없음")
	# 예고에 N·W: 위협 슬롯이 비면(대상 없음) 사건 없음 — 전원 사망 직후 예고는 전투 종료이므로 대신 root 순서만 확인
	var rt: Array = _ev(r2, "root", 160)
	check(rt.size() >= 2 and rt[0]["reaction_tag"] == "N" and rt[1]["reaction_tag"] == "W" and rt[0]["root_id"] + 1 == rt[1]["root_id"], "N → W 는 개별 root(root_id 연속)")


# ───────────────────────── 14. setup 오류 ─────────────────────────

func _t_setup_errors() -> void:
	var r = Runner.new(d)
	var base: Dictionary = _u("a_0001", "W", "sword", "F2")
	var cases: Array = [
		["빈 파티", [], "frost_01", "PREPARE_BAD_SLOTS"],
		["슬롯 중복", [_u("a_0001", "W", "sword", "F2"), _u("a_0002", "R", "bow", "F2")], "frost_01", "PREPARE_BAD_SLOTS"],
		["알 수 없는 슬롯", [_u("a_0001", "W", "sword", "Z9")], "frost_01", "PREPARE_BAD_SLOTS"],
		["7명(상한 초과)", [_u("a1", "W", "sword", "F1"), _u("a2", "W", "sword", "F2"), _u("a3", "W", "sword", "F3"), _u("a4", "W", "sword", "B1"),
			_u("a5", "W", "sword", "B2"), _u("a6", "W", "sword", "B3"), _u("a7", "W", "sword", "B3")], "frost_01", "PREPARE_BAD_SLOTS"],
		["알 수 없는 직업", [_u("a_0001", "X", "sword", "F2")], "frost_01", "DATA_BAD_ENUM"],
		["알 수 없는 장비", [_u("a_0001", "W", "axe", "F2")], "frost_01", "DATA_BAD_ENUM"],
		["기량 범위 초과", [_u("a_0001", "W", "sword", "F2", 12)], "frost_01", "DATA_RANGE"],
		["xp 범위 초과", [_u("a_0001", "W", "sword", "F2", 0, 16)], "frost_01", "DATA_RANGE"],
		["옵션 범위 초과", [_u("a_0001", "W", "sword", "F2", 0, 0, {"bow": 4})], "frost_01", "DATA_RANGE"],
		["entity_id 중복", [_u("a_0001", "W", "sword", "F1"), _u("a_0001", "R", "bow", "F2")], "frost_01", "DATA_DUP_ID"],
		["없는 전투", [base], "frost_99", "DATA_MISSING_REF"],
	]
	for c in cases:
		var res: Dictionary = r.setup(c[1], c[2], 0, 1)
		var has: bool = false
		for e in res["errors"]:
			if e["code"] == c[3]:
				has = true
		check(not res["ok"] and has, "setup 거부 [%s] → %s" % [c[0], c[3]])
	var rn: Dictionary = r.setup([base], "frost_01", 2, 1)
	check(not rn["ok"] and rn["errors"][0]["code"] == "DATA_RANGE", "출전 인원 n 이 파티 인원과 다르면 거부")
	check(not r.step_tick(), "setup 실패 후에는 step_tick 불가")
	# 6인 풀파티 + 빈칸 없음 허용
	var full: Array = []
	for i in range(6):
		full.append(_u("a_%04d" % (i + 1), ["W", "M", "R", "H"][i % 4], "sword", ["F1", "F2", "F3", "B1", "B2", "B3"][i]))
	check(r.setup(full, "frost_04", 0, 1)["ok"] and r.party_n == 6 and r.get_unit("e_4_1")["hp"] == 3339, "6인 파티 허용, 보스 HP 1060×315% = 3339")
	# gear 없이 최상위 weapon_id 만 줘도 xp0·옵션0 장비로 생성
	var legacy: Dictionary = {"entity_id": "a_0001", "class_id": "W", "weapon_id": "bow", "k": 0, "slot": "F2"}
	check(r.setup([legacy], "frost_01", 0, 1)["ok"] and r.get_unit("a_0001")["weapon_id"] == "bow", "최상위 weapon_id 만 있는 정의도 허용")
	var conflict: Dictionary = {"entity_id": "a_0001", "class_id": "W", "weapon_id": "bow", "k": 0, "slot": "F2", "gear": {"weapon_id": "sword"}}
	check(not r.setup([conflict], "frost_01", 0, 1)["ok"], "weapon_id 와 gear.weapon_id 불일치 거부")


# ───────────────────────── 15. 결정론 ─────────────────────────

func _t_determinism() -> void:
	var reps: Dictionary = _reps()
	for enc in ["frost_01", "frost_02", "frost_03", "frost_04"]:
		for sd in [1, 50, 100]:
			var a = _new(reps[enc], enc, sd)
			var b = _new(reps[enc], enc, sd)
			var ra: String = a.run_to_end()
			var rb: String = b.run_to_end()
			check(ra == rb and var_to_str(a.events) == var_to_str(b.events) and var_to_str(a.final_state()) == var_to_str(b.final_state()) and a.log_lines() == b.log_lines(),
				"결정론 %s seed %d: 이벤트 로그 %d줄·최종 상태 100%% 일치" % [enc, sd, a.events.size()])
	# 단계별 step 과 run_to_end 는 같은 결과
	var s1 = _new(reps["frost_02"], "frost_02", 7)
	while s1.step_tick():
		pass
	var s2 = _new(reps["frost_02"], "frost_02", 7)
	s2.run_to_end()
	check(var_to_str(s1.events) == var_to_str(s2.events) and s1.result == s2.result, "step_tick 반복 = run_to_end")
	# 같은 파티·편성에서 seed 만 바꾸면 환경 열이 달라질 수 있으나 전투 규칙 자체는 난수 없음
	var seeds_differ: bool = false
	var base_log: Array = []
	for sd in range(1, 30):
		var x = _new(reps["frost_01"], "frost_01", sd)
		x.run_to_end()
		var picks: Array = _ev(x, "telegraph_env").map(func(e): return e["payload"]["rng_pick"])
		if sd == 1:
			base_log = picks
		elif picks != base_log:
			seeds_differ = true
	check(seeds_differ, "seed 에 따라 환경 열 선택이 달라짐(환경 RNG 연결)")
	# 로그 필드 계약(§7.1)
	var lg = _new(reps["frost_02"], "frost_02")
	lg.run_to_end()
	var keys_ok: bool = true
	var need: Array = ["event_type", "tick", "action_order", "actor_id", "target_id", "skill_id", "raw_coeff_or_fixed", "damage", "shield_loss", "hp_loss", "hp_after", "reaction_tag", "root_id", "depth", "outcome"]
	for e in lg.events:
		for k in need:
			keys_ok = keys_ok and e.has(k)
	check(keys_ok and lg.events.size() > 20, "이벤트 로그 필드 15종 전부 존재")
	var types: Dictionary = {}
	for e in lg.events:
		types[e["event_type"]] = true
	for t in ["battle_start", "unit_init", "basic_cast", "skill_cast", "enemy_basic_cast", "damage", "telegraph_enemy", "telegraph_env", "environment_hit", "root", "result"]:
		check(types.has(t), "고유 event_type '%s' 기록" % t)
	var ticks_sorted: bool = true
	var last_t: int = 0
	var last_ao: int = 0
	for e in lg.events:
		ticks_sorted = ticks_sorted and e["tick"] >= last_t and e["action_order"] >= last_ao
		last_t = e["tick"]
		last_ao = e["action_order"]
	check(ticks_sorted, "로그 tick·action_order 단조 증가")
	check(lg.log_lines().size() == lg.events.size() and String(lg.log_lines()[0]).contains("battle_start"), "텍스트 로그 조회 가능")
	# 최종 결과 요약
	var gr: Dictionary = lg.get_result()
	check(gr["result"] == lg.result and gr["tick"] == lg.tick and gr["ally_hp"].size() == 2, "get_result 요약")


# ───────────────────────── 16. 픽스처 전수 사용 ─────────────────────────

func _t_fixtures_all_used() -> void:
	for f in d["qa_fixtures"]:
		check(fx_used.has(f["id"]), "qa_fixture %s 가 테스트에서 사용됨" % f["id"])
	for id in ["qa_slots", "qa_target", "qa_heal_ratio", "qa_floor", "qa_zero", "qa_shield", "qa_shield_hit", "qa_multi_hit", "qa_hp_train",
			"qa_heal", "qa_class_weapon", "qa_shield_row", "qa_w_back", "qa_r_front", "qa_enemy_hp", "qa_enemy_special", "qa_environment",
			"qa_tick_limit", "qa_tick_order"]:
		var present: bool = false
		for f in d["qa_fixtures"]:
			present = present or f["id"] == id
		check(present, "qa_fixtures 에 %s 존재" % id)
