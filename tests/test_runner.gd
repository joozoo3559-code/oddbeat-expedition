extends SceneTree
## 《엇박자 원정대》 Phase 1 — 기본 회귀 테스트 골격
##
## 실행:
##   godot --headless --path . --script res://tests/test_runner.gd
##
## 검증 범위:
##  1) 데이터 무결성 (직업 3 × 무기 3 = 스킬 9, 성격 6, 카드 13, 적 4, 편성 4, 참조)
##  2) ① 정석 무기 기본 장착 규칙 (전사=검 / 마법사=지팡이 / 정찰자=활, 변칙 스킬 열림)
##  3) QA-01 ~ QA-03 A/B (같은 파티, 배치만 바꿔 승리가 패배로 뒤집힘)
##  4) 대표 4경로 S1·S2·P1·P2 × 4전투 = 16전투 (PHASE1-VERIFY.py 기대값)
##  4-b) 서리 고개 2~4전투 난이도: 연쇄 배치 승리(잔여 HP 15~45%) vs 대충 배치(연쇄 없음) 패배
##  5) U01 4연쇄 풀콤보, U02 후보 충돌, 소형 단위 검사(보호막 교체·기량 수치·재현성)

const CombatEngine = preload("res://scripts/core/combat_engine.gd")
const DataLoader = preload("res://scripts/core/data_loader.gd")

var _pass: int = 0
var _fail: int = 0
var _fail_msgs: Array = []
var _data: Dictionary = {}


func _initialize() -> void:
	_data = DataLoader.load_data()
	if _data.is_empty():
		print("[FAIL] phase1_data.json 로드 실패")
		quit(1)
		return

	_run_data_integrity()
	_run_standard_weapon_rules()
	_run_qa_cases()
	_run_paths()
	_run_difficulty_cases()
	_run_u01_u02()
	_run_small_units()

	print("")
	if _fail == 0:
		print("PASS: %d checks, 0 failed" % _pass)
	else:
		print("FAIL: %d failed / %d checks" % [_fail, _pass + _fail])
		for m in _fail_msgs:
			print("  - " + m)
	quit(1 if _fail > 0 else 0)


# ---------------- 검사 도우미 ----------------

func check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		_fail_msgs.append(label)
		print("[FAIL] " + label)


func _new_engine(stage: int, seed: int, hero_defs: Array, origin_enabled: bool = true) -> CombatEngine:
	var e := CombatEngine.new()
	e.setup(_data, stage, seed, hero_defs, origin_enabled)
	return e


func _check_int(r: Dictionary, exp: Dictionary, key: String, prefix: String) -> void:
	if exp.has(key):
		check(int(r.get(key, -999)) == int(exp[key]), "%s %s: got %s / expected %s" % [prefix, key, str(r.get(key)), str(exp[key])])


func _check_str(r: Dictionary, exp: Dictionary, key: String, prefix: String) -> void:
	if exp.has(key):
		check(str(r.get(key, "")) == str(exp[key]), "%s %s: got '%s' / expected '%s'" % [prefix, key, str(r.get(key)), str(exp[key])])


func _check_float(r: Dictionary, exp: Dictionary, key: String, prefix: String) -> void:
	if exp.has(key):
		check(absf(float(r.get(key, -1.0)) - float(exp[key])) < 0.001, "%s %s: got %s / expected %s" % [prefix, key, str(r.get(key)), str(exp[key])])


# ---------------- 1. 데이터 무결성 ----------------

func _run_data_integrity() -> void:
	var b: Dictionary = _data["balance"]
	check(int(b["tick_ms"]) == 50, "balance.tick_ms == 50")
	check(int(b["timeout_ticks"]) == 1200, "balance.timeout_ticks == 1200")
	check(int(b["max_reactions"]) == 3, "balance.max_reactions == 3")
	check(int(b["reaction_cooldown_ticks"]) == 80, "balance.reaction_cooldown_ticks == 80")

	var classes: Array = _data["classes"]
	var weapons: Array = _data["weapons"]
	var skills: Array = _data["skills"]
	var personalities: Array = _data["personalities"]
	var enemies: Array = _data["enemies"]
	var cards: Array = _data["cards"]
	var encounters: Array = _data["encounters"]
	var tags: Dictionary = _data["tags"]
	var origins: Dictionary = DataLoader.index_by_id(_data["origins"])

	check(classes.size() == 3, "직업 3종")
	check(weapons.size() == 3, "무기 3종")
	check(skills.size() == 9, "주력 기술 9개 (직업 3 × 무기 3)")
	check(personalities.size() == 6, "성격 6종")
	check(enemies.size() == 4, "적 4종 (일반 3 + 보스 1)")
	check(cards.size() == 13, "카드 13장")
	check(encounters.size() == 4, "서리 고개 4전투")
	check(tags.size() == 5, "사건 태그 5개 (추가 금지)")
	check(str(tags["N"]["label"]) == "🎯 노출", "태그 표시 🎯 노출")
	check(str(tags["C"]["label"]) == "⚡ 공명", "태그 표시 ⚡ 공명")
	check(str(tags["T"]["label"]) == "🔥 추격", "태그 표시 🔥 추격")
	check(str(tags["P"]["label"]) == "🛡️ 보호", "태그 표시 🛡️ 보호")
	check(str(tags["W"]["label"]) == "❄️ 경고", "태그 표시 ❄️ 경고")
	check(str(_data["labels"]["slot_names"]["F1"]) == "앞1" and str(_data["labels"]["slot_names"]["B3"]) == "뒤3", "슬롯 한글 이름 앞1~3 / 뒤1~3")
	check(str(_data["labels"]["rank_zero"]) == "단련 0", "단련 0 표기")

	# 스킬 9개가 직업×무기를 빠짐없이 한 번씩 덮는가
	var skill_ids: Dictionary = {}
	for sk in skills:
		skill_ids[str(sk["class_id"]) + "-" + str(sk["weapon_id"])] = true
		check(tags.has(str(sk["event"]["tag"])), "스킬 %s 기점 태그 유효" % str(sk["id"]))
		check(int(sk["hit_count"]) in [1, 2], "스킬 %s hit_count 1 또는 2" % str(sk["id"]))
	for c in classes:
		for w in weapons:
			var key: String = str(c["id"]) + "-" + str(w["id"])
			check(skill_ids.has(key), "직업×무기 스킬 존재: " + key)

	# 성격 6종 입력/출력 참조
	for p in personalities:
		check(tags.has(str(p["input"]["tag"])), "성격 %s 입력 태그 유효" % str(p["id"]))
		check(str(p["input"]["team"]) in ["ally", "enemy"], "성격 %s 입력 진영 유효" % str(p["id"]))
		check(int(p["cooldown_ticks"]) == 80, "성격 %s 쿨다운 80틱" % str(p["id"]))
		check(str(p["effect"]["type"]) in ["shield", "damage_fixed", "buff_next_basic"], "성격 %s 효과 타입 허용" % str(p["id"]))
		if p["output"] != null:
			check(tags.has(str(p["output"]["tag"])), "성격 %s 출력 태그 유효" % str(p["id"]))

	# 카드 13장 참조 + 정석 무기 기본 장착
	var class_ids: Dictionary = DataLoader.index_by_id(classes)
	var pers_ids: Dictionary = DataLoader.index_by_id(personalities)
	var std: Dictionary = _data["standard_weapon"]
	for card in cards:
		var cid: String = str(card["id"])
		check(class_ids.has(str(card["class_id"])), "카드 %s 직업 참조" % cid)
		check(pers_ids.has(str(card["personality_id"])), "카드 %s 성격 참조" % cid)
		check(origins.has(str(card["origin_id"])), "카드 %s 출생지 참조" % cid)
		check(str(card["weapon_id"]) == str(std[str(card["class_id"])]), "카드 %s 기본 장착 = 정석 무기" % cid)

	# 편성 4개 참조
	var enemy_ids: Dictionary = DataLoader.index_by_id(enemies)
	for enc in encounters:
		check(not bool(enc["hazard_enabled"]) if int(enc["order"]) == 1 else bool(enc["hazard_enabled"]), "편성 %s 서리 환경 활성 규칙" % str(enc["id"]))
		for en in enc["enemies"]:
			check(enemy_ids.has(str(en["enemy_id"])), "편성 %s 적 참조 %s" % [str(enc["id"]), str(en["enemy_id"])])
	print("[PASS] 데이터 무결성")


# ---------------- 2. ① 정석 무기 기본 장착 ----------------

func _run_standard_weapon_rules() -> void:
	var e := _new_engine(1, 42, [])
	check(e.standard_weapon_for("W") == "S", "전사 정석 무기 = 검")
	check(e.standard_weapon_for("M") == "T", "마법사 정석 무기 = 지팡이")
	check(e.standard_weapon_for("R") == "B", "정찰자 정석 무기 = 활")

	# 시작 카드(브룬·전사)는 검을 기본 장착하고, 활로 바꾸면 변칙 스킬(활대 강타)이 열린다.
	check(e.card_default_weapon("W01") == "S", "브룬 기본 무기 = 검(정석)")
	check(e.card_default_weapon("M01") == "T", "리아 기본 무기 = 지팡이(정석)")
	check(e.card_default_weapon("R01") == "B", "팁 기본 무기 = 활(정석)")
	check(e.weapon_kind_for("W", "S") == "standard", "전사+검 = 정석")
	check(e.weapon_kind_for("W", "B") == "variation", "전사+활 = 변칙")
	check(e.weapon_kind_label_for("W", "S") == "정석", "정석 라벨")
	check(e.weapon_kind_label_for("W", "B") == "변칙", "변칙 라벨")
	check(str(e.skill_of("W", "S")["name"]) == "힘으로 베기", "전사 정석 스킬 = 힘으로 베기")
	check(str(e.skill_of("W", "B")["name"]) == "활대 강타", "전사 변칙 스킬 = 활대 강타")
	check(str(e.skill_of("M", "T")["name"]) == "공명 탄환", "마법사 정석 스킬 = 공명 탄환")
	check(str(e.skill_of("R", "B")["name"]) == "정밀 사격", "정찰자 정석 스킬 = 정밀 사격")

	# 무기를 바꾸면 주력 스킬 ID·기점 태그가 실제로 달라진다
	var a := _new_engine(1, 42, [{"id": "A", "slot": "F2", "class_id": "W", "weapon_id": "S", "personality_id": "sensitive", "rank": 0}])
	var b := _new_engine(1, 42, [{"id": "A", "slot": "F2", "class_id": "W", "weapon_id": "B", "personality_id": "sensitive", "rank": 0}])
	var ua: Dictionary = a.heroes[0]
	var ub: Dictionary = b.heroes[0]
	check(str(ua["skill_id"]) == "W-S" and int(ua["skill_due_tick"]) == 100, "정석 검 장착 시 힘으로 베기(100틱)")
	check(str(ub["skill_id"]) == "W-B" and int(ub["skill_due_tick"]) == 100, "변칙 활 장착 시 활대 강타(100틱)")
	check(str(ub["weapon_kind"]) == "variation", "변칙 표시")
	print("[PASS] 정석 무기 기본 장착 · 변칙 스킬 열림")


# ---------------- 3. QA-01 ~ QA-03 ----------------

func _run_qa_cases() -> void:
	var cases: Array = _data["qa_fixtures"]["qa_cases"]
	for c in cases:
		for variant in ["A", "B"]:
			var heroes: Array = c["heroes_" + variant]
			var exp: Dictionary = c["expected_" + variant]
			var eng := _new_engine(int(c["stage"]), int(c["combat_seed"]), heroes)
			var r: Dictionary = eng.run_to_end()
			var prefix: String = "%s[%s]" % [str(c["id"]), variant]
			_check_str(r, exp, "result", prefix)
			_check_float(r, exp, "t", prefix)
			_check_int(r, exp, "nom", prefix)
			_check_int(r, exp, "actual", prefix)
			_check_int(r, exp, "in_actual", prefix)
			_check_int(r, exp, "absorbed", prefix)
			_check_int(r, exp, "react_dmg", prefix)
			_check_int(r, exp, "max_chain", prefix)
			_check_str(r, exp, "ko", prefix)
			_check_str(r, exp, "hp", prefix)
	print("[PASS] QA-01~03 A/B (배치 연결 vs 단절)")


# ---------------- 4. 대표 4경로 × 4전투 ----------------

func _run_paths() -> void:
	var paths: Dictionary = _data["qa_fixtures"]["paths"]
	for path_id in ["S1", "S2", "P1", "P2"]:
		var stages: Array = paths[path_id]["stages"]
		for st in stages:
			var eng := _new_engine(int(st["stage"]), int(st["combat_seed"]), st["heroes"])
			var r: Dictionary = eng.run_to_end()
			var exp: Dictionary = st["expected"]
			var prefix: String = "%s %d전투" % [path_id, int(st["stage"])]
			_check_str(r, exp, "result", prefix)
			_check_float(r, exp, "t", prefix)
			_check_int(r, exp, "nom", prefix)
			_check_int(r, exp, "actual", prefix)
			_check_str(r, exp, "hp", prefix)
	print("[PASS] 대표 4경로 × 4전투 = 16전투")


# ---------------- 4-b. 난이도 회귀 (2~4전투) ----------------

## "A:70/100,B:14/82" 형식의 hp 문자열 → 파티 잔여 HP 합계 / 최대 HP 합계 (정수 % 내림)
func _hp_percent(hp_text: String) -> int:
	var cur: int = 0
	var mx: int = 0
	for part in hp_text.split(","):
		var nums: PackedStringArray = part.split(":")[1].split("/")
		cur += int(nums[0])
		mx += int(nums[1])
	return (cur * 100) / maxi(1, mx)


func _run_difficulty_cases() -> void:
	var cases: Array = _data["qa_fixtures"]["difficulty_cases"]
	check(cases.size() == 3, "난이도 회귀 케이스 3개 (2~4전투)")
	for c in cases:
		var prefix: String = str(c["id"])
		var chain_eng := _new_engine(int(c["stage"]), int(c["combat_seed"]), c["heroes_chain"])
		var rc: Dictionary = chain_eng.run_to_end()
		var sloppy_eng := _new_engine(int(c["stage"]), int(c["combat_seed"]), c["heroes_sloppy"])
		var rs: Dictionary = sloppy_eng.run_to_end()
		for key in ["result", "ko", "hp"]:
			_check_str(rc, c["expected_chain"], key, prefix + "[연쇄]")
			_check_str(rs, c["expected_sloppy"], key, prefix + "[대충]")
		_check_float(rc, c["expected_chain"], "t", prefix + "[연쇄]")
		_check_int(rc, c["expected_chain"], "nom", prefix + "[연쇄]")
		_check_int(rs, c["expected_sloppy"], "nom", prefix + "[대충]")
		check(str(rc["result"]) == "WIN", "%s 성격 연쇄 배치는 승리" % prefix)
		check(int(rc["max_chain"]) >= 2, "%s 연쇄 배치 최대 연쇄 2단 이상 (got %d)" % [prefix, int(rc["max_chain"])])
		var pct: int = _hp_percent(str(rc["hp"]))
		check(pct >= int(c["chain_hp_pct_min"]) and pct <= int(c["chain_hp_pct_max"]), "%s 연쇄 배치 잔여 HP %d%% (15~45%% 아슬아슬)" % [prefix, pct])
		check(str(rs["result"]) != "WIN", "%s 대충 배치(연쇄 없음)는 패배" % prefix)
		check(int(rs["reactions"]) == 0, "%s 대충 배치는 성격 반응 0회 (got %d)" % [prefix, int(rs["reactions"])])
	# 대표 경로 P1·P2 의 2~4전투도 모두 승리 + 잔여 HP 15~45%
	for path_id in ["P1", "P2"]:
		for st in _data["qa_fixtures"]["paths"][path_id]["stages"]:
			if int(st["stage"]) < 2:
				continue
			var pe := _new_engine(int(st["stage"]), int(st["combat_seed"]), st["heroes"])
			var rp: Dictionary = pe.run_to_end()
			var pp: int = _hp_percent(str(rp["hp"]))
			check(str(rp["result"]) == "WIN" and pp >= 15 and pp <= 45, "%s %d전투 승리 · 잔여 HP %d%% (15~45%%)" % [path_id, int(st["stage"]), pp])
	# 1전투는 튜토리얼: 서리 환경 없이 무난히 승리(정석 배치 · 잔여 HP 50% 이상)
	var p1_first: Dictionary = _data["qa_fixtures"]["paths"]["P1"]["stages"][0]
	var tut := _new_engine(1, int(p1_first["combat_seed"]), p1_first["heroes"])
	var rt: Dictionary = tut.run_to_end()
	check(str(rt["result"]) == "WIN" and _hp_percent(str(rt["hp"])) >= 50, "1전투 튜토리얼 무난히 승리 (HP %d%%)" % _hp_percent(str(rt["hp"])))
	print("[PASS] 난이도 회귀 (연쇄 승리 vs 대충 패배)")


# ---------------- 5. U01 · U02 ----------------

func _run_u01_u02() -> void:
	var uc: Dictionary = _data["qa_fixtures"]["unit_cases"]

	# U01: W-B 활대 강타 → 천재 → 노력형 → 경쟁심 (기점 포함 4단계)
	var u01: Dictionary = uc["u01"]
	var e1 := _new_engine(int(u01["stage"]), int(u01["combat_seed"]), u01["heroes"])
	while not e1.finished and e1.tick < 100:
		e1.step_tick()
	var reaction_events: Array = []
	for ev in e1.events:
		if str(ev["type"]) == "reaction":
			reaction_events.append(ev)
	check(reaction_events.size() == 3, "U01 tick100 반응 3회 (got %d)" % reaction_events.size())
	var amount_sum: int = 0
	for ev in reaction_events:
		amount_sum += int(ev["amount"])
	check(amount_sum == 44, "U01 반응 피해 18+14+12 = 44 (got %d)" % amount_sum)
	var wolf: Dictionary = e1.get_unit("E1")
	check(int(wolf["hp"]) == 258, "U01 tick100 적 HP 258 (got %d)" % int(wolf["hp"]))
	var ready_ok: bool = true
	for u in e1.heroes:
		if int(u["ready_tick"]) != 180:
			ready_ok = false
	check(ready_ok, "U01 반응한 세 유닛 ready_tick=180")
	var r1: Dictionary = e1.run_to_end()
	check(r1["result"] == "WIN", "U01 계속 진행하면 승리")
	check(int(r1["max_chain"]) == 3, "U01 max_chain == 3")

	# U02: 후보 충돌(두 예민함) — 슬롯 우선순위
	var u02: Dictionary = uc["u02_collision"]
	for v in u02["variants"]:
		var slots: Array = v["slots"]
		var heroes: Array = [
			{"id": "A", "slot": str(slots[0]), "class_id": "W", "weapon_id": "B", "personality_id": "sensitive", "rank": 0},
			{"id": "B", "slot": str(slots[1]), "class_id": "W", "weapon_id": "B", "personality_id": "sensitive", "rank": 0},
			{"id": "C", "slot": str(slots[2]), "class_id": "M", "weapon_id": "T", "personality_id": "calm", "rank": 0}
		]
		var eng := _new_engine(int(u02["stage"]), int(u02["combat_seed"]), heroes)
		eng.tick = int(u02["tick"])
		var res: Dictionary = eng.run_relay("W", "B", "B", "test", "test", "ally")
		var tag_lbl: String = "U02[%s]" % str(slots)
		check(int(res["reactions"]) == int(v["expected_reactions"]), "%s 반응 %s회 (got %s)" % [tag_lbl, str(v["expected_reactions"]), str(res["reactions"])])
		var bunit: Dictionary = eng.get_unit("B")
		check(int(bunit["shield"]) == int(v["expected_shield_on_B"]), "%s B 보호막 (got %d)" % [tag_lbl, int(bunit["shield"])])
		check(int(bunit["next_basic_bonus"]) == int(v["expected_buff_on_B"]), "%s B 강화 +8 여부 (got %d)" % [tag_lbl, int(bunit["next_basic_bonus"])])
	print("[PASS] U01 4연쇄 · U02 후보 충돌")


# ---------------- 6. 소형 단위 검사 ----------------

func _run_small_units() -> void:
	var e := _new_engine(1, 42, [])

	# U09 기량 k1 무기 수치
	check(e.hero_skill_damage_preview("W", "B", 1) == 28, "U09 W-B k1 = 28")
	check(e.hero_skill_damage_preview("M", "B", 1) == 26, "U09 M-B k1 = 26")
	check(e.hero_skill_damage_preview("R", "S", 1) == 9, "U09 R-S k1 = 9×2")
	check(e.hero_max_hp_for("W", 1) == 112, "W k1 최대 HP 112")
	check(e.hero_max_hp_for("W", 4) == 148, "W k4 최대 HP 148")

	# U05 보호막 8에 피해 12 → 흡수 8, HP 손실 4
	var eng := _new_engine(1, 42, [{"id": "A", "slot": "F2", "class_id": "W", "weapon_id": "S", "personality_id": "sensitive", "rank": 0}])
	var a: Dictionary = eng.get_unit("A")
	eng.tick = 50
	eng.apply_shield(a, 8, 60, "test")
	eng.apply_damage("E1", a, 12, "enemy_basic")
	check(int(a["hp"]) == 96 and int(a["shield"]) == 0, "U05 보호막 8 · 피해 12 → HP -4")

	# U06 보호막 잔량 6, 새 부여 12 → 12로 교체(18 아님)
	var b: Dictionary = eng.get_unit("A")
	b["shield"] = 6
	b["shield_expires_tick"] = 200
	eng.apply_shield(b, 12, 60, "test")
	check(int(b["shield"]) == 12, "U06 새 부여 12 >= 잔량 6 → 12로 교체")
	check(int(b["shield_expires_tick"]) == 110, "U06 만료 tick 갱신")

	# U07 보호막 잔량 12, 새 부여 6 → 기존 12/만료 유지
	b["shield"] = 12
	b["shield_expires_tick"] = 200
	eng.apply_shield(b, 6, 60, "test")
	check(int(b["shield"]) == 12 and int(b["shield_expires_tick"]) == 200, "U07 새 부여 6 < 잔량 12 → 기존 유지")

	# 만료 tick 시작 제거 (U11)
	b["shield"] = 12
	b["shield_expires_tick"] = 60
	b["next_basic_bonus"] = 8
	b["bonus_expires_tick"] = 60
	eng.tick = 59
	eng._expire_unit(b)
	check(int(b["shield"]) == 12 and int(b["next_basic_bonus"]) == 8, "만료 전 tick 59 유지")
	eng.tick = 60
	eng._expire_unit(b)
	check(int(b["shield"]) == 0 and int(b["next_basic_bonus"]) == 0, "만료 tick 60 시작에 제거")

	# U10 재현성: 같은 시드·배치 두 번 → 결과·로그 완전 일치
	var heroes: Array = _data["qa_fixtures"]["qa_cases"][0]["heroes_A"]
	var run1 := _new_engine(4, 1001, heroes)
	var run2 := _new_engine(4, 1001, heroes)
	var r1: Dictionary = run1.run_to_end()
	var r2: Dictionary = run2.run_to_end()
	check(r1 == r2, "U10 같은 시드·배치 두 번 → 결과 완전 일치")
	check(run1.log_lines == run2.log_lines, "U10 로그 완전 일치")

	# 다른 시드면 보스 서리 열 등 결과가 달라질 수 있음(결정론은 시드 의존)
	var eng_seed := _new_engine(4, 1002, heroes)
	eng_seed.run_to_end()
	check(eng_seed.tick >= 1, "시드 변경 실행 정상")

	# 출생지 효과 OFF 대조군도 대표 경로 승리 (PHASE1-SPEC §4.7)
	var p1_stage1: Dictionary = _data["qa_fixtures"]["paths"]["P1"]["stages"][0]
	var neutral := _new_engine(int(p1_stage1["stage"]), int(p1_stage1["combat_seed"]), p1_stage1["heroes"], false)
	var rn: Dictionary = neutral.run_to_end()
	check(rn["result"] == "WIN", "출생지 효과 OFF 대조군 P1 1전투 WIN")
	print("[PASS] 소형 단위 검사 (U05·U06·U07·U09·U10·U11·대조군)")
