extends SceneTree
## 《오프클래스》 Phase 2 PR6 — 전투 중 칸 숨김 · 발밑 그림자/1.16배 확대 · 다키스트 던전식 타격 연출 · 여관 장비 강화(동전 소비처) (헤드리스)
##
## 실행:
##   godot --headless --path . --script res://tests/phase2_pr6_test.gd
##
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` 목록 + exit code 1)
## 연출·UI 는 판정을 읽기만 한다. 코어는 `forge_*`(동전 소비) 한 가지만 새로 더했고 RNG 는 쓰지 않는다.

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")
const AudioMgr = preload("res://scripts/ui/audio_manager.gd")

const P_PATH: String = "user://test_p6_profile.json"
const R_PATH: String = "user://test_p6_run.json"
const P_PATH2: String = "user://test_p6_profile_b.json"
const R_PATH2: String = "user://test_p6_run_b.json"
const INACTIVE: Array = ["fearless", "giver", "optimist", "pessimist"]
const FORGE_KEYS: Array = ["tavern_forge_title", "tavern_forge_hint", "tavern_forge_btn", "tavern_forge_done", "tavern_forge_max", "tavern_forge_xp_max"]

var _pass: int = 0
var _fail: int = 0
var _fail_msgs: Array = []
var d: Dictionary = {}
var rr


func check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		_fail_msgs.append(msg)
		print("[FAIL] ", msg)


func _initialize() -> void:
	var loaded: Dictionary = V.load_file()
	if not loaded["ok"]:
		print("FAIL: phase2_data.json 로드 실패 ", loaded["errors"])
		quit(1)
		return
	d = loaded["data"]
	rr = RunRules.new(d)
	_cleanup()
	_t_data()
	_t_core_forge()
	await _t_classic_unitview()
	await _t_prep_battle_look()
	await _t_shadow_scale()
	await _t_darkest_fx()
	await _t_tavern_ui()
	await _t_flow()
	_cleanup()
	print("")
	if _fail == 0:
		print("PASS: %d checks, 0 failed" % _pass)
		quit(0)
	else:
		print("FAIL: %d checks, %d failed" % [_pass + _fail, _fail])
		for m in _fail_msgs:
			print("  - ", m)
		quit(1)


# ───────────────────────── 도우미 ─────────────────────────

func _cleanup() -> void:
	for p in [P_PATH, R_PATH, P_PATH2, R_PATH2]:
		for suffix in ["", ".tmp"]:
			if FileAccess.file_exists(p + suffix):
				DirAccess.remove_absolute(p + suffix)


func _make_board(audio: Node = null):
	var b = P2R.new()
	b.configure_paths(P_PATH, R_PATH)
	root.add_child(b)
	b.setup(d, audio)
	return b


func unit(id: String, race: String, cls: String, pers: String, w: String = "sword", k: int = 0) -> Dictionary:
	var o: Dictionary = {"sword": 0, "bow": 0, "staff": 0, "shield": 0}
	return {"entity_id": id, "race_id": race, "class_id": cls, "personality_id": pers, "k": k, "gear": {"weapon_id": w, "xp": 0, "options": o}}


func started(seed_in: int = 42) -> Array:
	var p: Dictionary = rr.new_profile()
	var run: Dictionary = rr.start_run(p, seed_in)["run"]
	while str(run["phase"]) == "START_DRAFT":
		rr.choose_start(run, str(run["pending_candidates"][0]["entity_id"]))
	return [p, run]


## 4명(전사·정찰자 앞 / 힐러·마법사 뒤) 배치된 준비 단계 런.
func party_run(seed_in: int = 11) -> Array:
	var pr: Array = started(seed_in)
	var run: Dictionary = pr[1]
	run["roster"] = [unit("a_w", "human", "W", "cautious", "sword"), unit("a_h", "elf", "H", "empath", "staff"),
		unit("a_m", "human", "M", "greedy", "staff"), unit("a_r", "dwarf", "R", "coward", "bow")]
	run["slots"] = {"F1": null, "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}
	rr.place(run, "a_w", "F1")
	rr.place(run, "a_r", "F2")
	rr.place(run, "a_h", "B1")
	rr.place(run, "a_m", "B2")
	return pr


## 여관 RECRUIT_OR_TRAIN 단계(전리품은 판매해서 넘김).
func at_tavern(seed_in: int = 42) -> Array:
	var pr: Array = started(seed_in)
	var run: Dictionary = pr[1]
	rr.auto_place(run)
	rr.begin_battle(run)
	rr.finish_battle(pr[0], run, "WIN", [])
	rr.sell_loot(run)
	return pr


func texts_have(b, needle: String) -> bool:
	for s in b.all_texts():
		if str(s).find(needle) >= 0:
			return true
	return false


func buttons_in_bounds(b, where: String) -> void:
	var bad := ""
	var stack: Array = [b]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Button and (n as Button).is_visible_in_tree():
			var r: Rect2 = (n as Button).get_global_rect()
			if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
				bad += "[%s %s]" % [(n as Button).text, str(r)]
	check(bad == "", "UI(%s): 모든 버튼이 1280×720 안 %s" % [where, bad])


func no_forbidden(b, where: String) -> void:
	var bad := ""
	for s in b.all_texts():
		if str(s).find("✕") >= 0:
			bad += "[✕ %s]" % s
		for pid in INACTIVE:
			for p in d["personalities"]:
				if p["id"] == pid and str(s).find(str(p["label"])) >= 0:
					bad += "[%s]" % s
	check(bad == "", "UI(%s): 비활성 성향 이름·✕ 없음 %s" % [where, bad])


## 라벨은 요청 크기(want_size)를 쓴다 — 헤드리스는 폰트 줄 높이가 부풀려 측정된다.
func _wr(c: Control) -> Rect2:
	var r: Rect2 = c.get_global_rect()
	if c is Label and c.has_meta("want_size"):
		r.size = c.get_meta("want_size")
	return r


func _count_floats(v) -> int:
	var n: int = 0
	if typeof(v) == TYPE_FLOAT:
		return 1
	if typeof(v) == TYPE_DICTIONARY:
		for k in v.keys():
			n += _count_floats(v[k])
	elif typeof(v) == TYPE_ARRAY:
		for x in v:
			n += _count_floats(x)
	return n


func _units_of(b) -> Array:
	var out: Array = []
	for k in b.views.keys():
		out.append(b.views[k])
	return out


func _tex_rects(layer: Node) -> Array:
	var out: Array = []
	for c in layer.get_children():
		if c is TextureRect and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _pick_step(b, eid: String) -> void:
	if not b.recruit_buttons.is_empty() and rr.can_recruit_now(b.run)["ok"]:
		b.pick_recruit(b.recruit_buttons.keys()[0])
	else:
		b.train(eid)


# ───────────────────────── 1. 데이터 계약 ─────────────────────────

func _t_data() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/phase2_data.json"))
	check(int(raw["schema_version"]) == 2 and str(raw["rules_revision"]) == "phase2_proposal_09", "데이터: schema 2 · rules_revision phase2_proposal_09 유지")
	check(d["regions"].size() == 3 and d["encounters"].size() == 12 and d["modes"].size() == 2 and d["enemies"].size() == 4 and d["qa_fixtures"].size() == 19, "데이터: regions 3 · encounters 12 · modes 2 · enemies 4 · qa_fixtures 19 불변")
	check(_count_floats(d) == 0, "데이터: float 0개(정수만)")
	var tv: Dictionary = d["tavern"]
	check(int(tv["forge_cost"]) == 10 and int(tv["forge_xp_gain"]) == 1 and int(tv["forge_limit"]) == 2, "데이터: tavern forge_cost 10(밸런스 리포트로 5→10 조정) · forge_xp_gain 1 · forge_limit 2")
	check(int(tv["win_coins"]) == 3 and int(tv["recruit_cost"]) == 3 and int(tv["reroll_cost"]) == 1 and int(tv["sell_base"]) == 2, "데이터: 기존 tavern 수치 불변(win 3 · 영입 3 · 리롤 1 · 판매 2)")
	check(V.TAVERN_KEYS.has("forge_cost") and V.TAVERN_KEYS.has("forge_xp_gain") and V.TAVERN_KEYS.has("forge_limit"), "검증기: TAVERN_KEYS 에 forge 3키 등록")
	for k in FORGE_KEYS:
		check(V.UI_TEXT_KEYS.has(k) and str(d["ui_text"].get(k, "")) != "", "검증기: UI_TEXT_KEYS 에 %s 등록 · 문구 있음" % k)
	check(str(d["ui_text"]["tavern_forge_title"]) == "장비 강화" and str(d["ui_text"]["tavern_forge_max"]) == "이번 여관 강화를 다 썼어요" and str(d["ui_text"]["tavern_forge_xp_max"]) == "장비 경험이 최대예요", "문구: 장비 강화 · 한도 소진 · 경험 최대")
	check(V.validate(d)["ok"], "검증기: 현재 데이터 통과")
	# 범위 위반
	var bad: Dictionary = d.duplicate(true)
	bad["tavern"]["forge_cost"] = 0
	check(not V.validate(bad)["ok"], "검증기: forge_cost 0 거절")
	bad = d.duplicate(true)
	bad["tavern"]["forge_xp_gain"] = 0
	check(not V.validate(bad)["ok"], "검증기: forge_xp_gain 0 거절")
	for lim in [0, 6]:
		bad = d.duplicate(true)
		bad["tavern"]["forge_limit"] = lim
		check(not V.validate(bad)["ok"], "검증기: forge_limit %d 거절(1~5)" % lim)
	for lim in [1, 5]:
		bad = d.duplicate(true)
		bad["tavern"]["forge_limit"] = lim
		check(V.validate(bad)["ok"], "검증기: forge_limit %d 허용" % lim)
	bad = d.duplicate(true)
	bad["ui_text"].erase("tavern_forge_hint")
	check(not V.validate(bad)["ok"], "검증기: tavern_forge_hint 누락 거절")


# ───────────────────────── 2. 코어: 장비 강화 ─────────────────────────

func _t_core_forge() -> void:
	var cost: int = int(d["tavern"]["forge_cost"])
	var limit: int = int(d["tavern"]["forge_limit"])
	var cap: int = int(d["equipment_progression"]["xp_cap"])
	var pr: Array = at_tavern(42)
	var run: Dictionary = pr[1]
	check(str(run["phase"]) == "REWARD" and str(run["reward_step"]) == "RECRUIT_OR_TRAIN", "코어: 여관 RECRUIT_OR_TRAIN 단계")
	check(int(run["forge_used"]) == 0 and rr.forge_used(run) == 0 and rr.forge_remaining(run) == limit and rr.forge_cost(run) == cost, "코어: 런 시작·여관 진입 forge_used 0 · 남은 %d · 비용 %d" % [limit, cost])
	var eid: String = str(run["roster"][0]["entity_id"])
	run["coins"] = 4 * cost
	var cf: Dictionary = rr.can_forge(run)
	check(bool(cf["ok"]) and int(cf["cost"]) == cost and int(cf["xp_gain"]) == 1 and int(cf["remaining"]) == limit and str(cf["reason"]) == "", "코어: can_forge ok · cost/xp_gain/remaining")
	var rng_before: String = JSON.stringify([run["rng_states"], run["rng_counts"]])
	var cand_before: String = JSON.stringify(run["pending_candidates"])
	var u: Dictionary = rr.unit_of(run, eid)
	var xp0: int = int(u["gear"]["xp"])
	var g0: int = int(rr.gear_summary(str(u["class_id"]), u["gear"])["g"])
	var r: Dictionary = rr.forge_gear(run, eid)
	check(bool(r["ok"]) and int(run["coins"]) == 4 * cost - cost and int(r["cost"]) == cost and int(r["coins"]) == 4 * cost - cost, "코어: 강화 성공 → 동전 정확히 -%d" % cost)
	check(int(r["xp_before"]) == xp0 and int(r["xp_after"]) == xp0 + 1 and int(rr.unit_of(run, eid)["gear"]["xp"]) == xp0 + 1, "코어: 장비 경험 +1")
	check(int(r["grade_before"]) == g0 and int(r["grade_after"]) == int(rr.gear_summary(str(u["class_id"]), u["gear"])["g"]), "코어: 결과의 등급 전/후가 gear_summary 와 일치")
	check(int(run["forge_used"]) == 1 and rr.forge_remaining(run) == limit - 1, "코어: forge_used +1 · 남은 횟수 -1")
	check(str(run["phase"]) == "REWARD" and str(run["reward_step"]) == "RECRUIT_OR_TRAIN" and int(run["e"]) == 1, "코어: 단계·전투 번호 미진행")
	check(JSON.stringify([run["rng_states"], run["rng_counts"]]) == rng_before and JSON.stringify(run["pending_candidates"]) == cand_before, "코어: RNG 상태·영입 후보 불변(난수 소비 없음)")
	# 한도
	var r2: Dictionary = rr.forge_gear(run, eid)
	check(bool(r2["ok"]) and int(run["forge_used"]) == limit and rr.forge_remaining(run) == 0, "코어: 한도(%d)번째까지 성공" % limit)
	var snap: String = JSON.stringify(run)
	var r3: Dictionary = rr.forge_gear(run, eid)
	check(not bool(r3["ok"]) and str(r3["errors"][0]["code"]) == "DATA_RANGE" and JSON.stringify(run) == snap, "코어: 한도 초과 거절(DATA_RANGE) · 상태 불변")
	var cf2: Dictionary = rr.can_forge(run)
	check(not bool(cf2["ok"]) and str(cf2["code"]) == "DATA_RANGE" and str(cf2["reason"]) == "이번 여관 강화를 다 썼어요", "코어: can_forge 한도 소진 사유")
	# 동전 부족
	var run2: Dictionary = at_tavern(43)[1]
	run2["coins"] = cost - 1
	var snap2: String = JSON.stringify(run2)
	var eid2: String = str(run2["roster"][0]["entity_id"])
	var rc: Dictionary = rr.forge_gear(run2, eid2)
	check(not bool(rc["ok"]) and str(rc["errors"][0]["code"]) == "COIN_INSUFFICIENT" and JSON.stringify(run2) == snap2, "코어: 동전 부족 COIN_INSUFFICIENT · 상태 불변")
	check(str(rr.can_forge(run2)["reason"]) == "동전이 모자라요 (%d 필요)" % cost, "코어: 동전 부족 사유 = tavern_need_coins")
	# 보유자 아님 / 단계 아님
	run2["coins"] = 4 * cost
	snap2 = JSON.stringify(run2)
	var rm: Dictionary = rr.forge_gear(run2, "a_nobody")
	check(not bool(rm["ok"]) and str(rm["errors"][0]["code"]) == "DATA_MISSING_REF" and JSON.stringify(run2) == snap2, "코어: 보유자 아님 DATA_MISSING_REF · 상태 불변")
	var pr_loot: Array = started(44)
	rr.auto_place(pr_loot[1])
	rr.begin_battle(pr_loot[1])
	rr.finish_battle(pr_loot[0], pr_loot[1], "WIN", [])
	check(str(pr_loot[1]["reward_step"]) == "LOOT", "코어: 전리품 단계 준비")
	pr_loot[1]["coins"] = 4 * cost
	var rl: Dictionary = rr.forge_gear(pr_loot[1], str(pr_loot[1]["roster"][0]["entity_id"]))
	check(not bool(rl["ok"]) and str(rl["errors"][0]["code"]) == "REWARD_ALREADY_CLAIMED" and int(pr_loot[1]["coins"]) == 4 * cost, "코어: 전리품 단계에서는 REWARD_ALREADY_CLAIMED · 동전 불변")
	var pr_prep: Array = started(45)
	check(not bool(rr.can_forge(pr_prep[1])["ok"]), "코어: 준비 단계에서는 강화 불가")
	# 등급 경계 1·3·6·10·15
	var th: Array = d["equipment_progression"]["grade_thresholds"]
	var run3: Dictionary = at_tavern(46)[1]
	var eid3: String = str(run3["roster"][0]["entity_id"])
	var cls3: String = str(run3["roster"][0]["class_id"])
	for bnd in [1, 3, 6, 10, 15]:
		run3["coins"] = 4 * cost
		run3["forge_used"] = 0
		rr.unit_of(run3, eid3)["gear"]["xp"] = bnd - 1
		var gb: int = int(rr.gear_summary(cls3, rr.unit_of(run3, eid3)["gear"])["g"])
		var rg: Dictionary = rr.forge_gear(run3, eid3)
		var ga: int = int(rr.gear_summary(cls3, rr.unit_of(run3, eid3)["gear"])["g"])
		check(bool(rg["ok"]) and ga == gb + 1 and int(rr.unit_of(run3, eid3)["gear"]["xp"]) == bnd, "코어: 경험 %d→%d 에서 등급 %d→%d (+1)" % [bnd - 1, bnd, gb, ga])
	check(th == [0, 1, 3, 6, 10, 15], "코어: 등급 경계 데이터 [0,1,3,6,10,15] 불변")
	# xp_cap 도달 시 거절
	run3["coins"] = 4 * cost
	run3["forge_used"] = 0
	rr.unit_of(run3, eid3)["gear"]["xp"] = cap
	var snap3: String = JSON.stringify(run3)
	var rx: Dictionary = rr.forge_gear(run3, eid3)
	check(not bool(rx["ok"]) and str(rx["errors"][0]["code"]) == "DATA_RANGE" and JSON.stringify(run3) == snap3, "코어: 장비 경험 최대(%d) 거절 DATA_RANGE · 상태 불변" % cap)
	# recruit/train 으로 _advance → forge_used 리셋
	var run4: Dictionary = at_tavern(47)[1]
	run4["coins"] = 4 * cost
	var eid4: String = str(run4["roster"][0]["entity_id"])
	rr.forge_gear(run4, eid4)
	check(int(run4["forge_used"]) == 1, "코어: 강화 1회 뒤 forge_used 1")
	var rt: Dictionary = rr.train(run4, eid4)
	check(bool(rt["ok"]) and str(run4["phase"]) == "PREPARE" and int(run4["forge_used"]) == 0, "코어: 단련으로 다음 준비 → forge_used 0 리셋")
	var run5: Dictionary = at_tavern(48)[1]
	run5["coins"] = 4 * cost
	rr.forge_gear(run5, str(run5["roster"][0]["entity_id"]))
	var cid: String = str(run5["pending_candidates"][0]["entity_id"])
	var rrc: Dictionary = rr.recruit(run5, cid)
	check(bool(rrc["ok"]) and int(run5["forge_used"]) == 0 and int(run5["coins"]) == 4 * cost - cost - int(d["tavern"]["recruit_cost"]), "코어: 영입으로 다음 준비 → forge_used 0 · 동전 -강화 -영입")
	# validate_run
	var vr: Dictionary = at_tavern(49)[1]
	vr["forge_used"] = 1
	check(rr.validate_run(vr).is_empty(), "검증: forge_used 1 정상 통과")
	vr["forge_used"] = limit
	check(rr.validate_run(vr).is_empty(), "검증: forge_used = 한도 통과")
	for badv in [-1, limit + 1]:
		vr["forge_used"] = badv
		var er: Array = rr.validate_run(vr)
		check(not er.is_empty() and str(er[0]["code"]) == "DATA_RANGE", "검증: forge_used %d 거절(DATA_RANGE)" % badv)
	vr["forge_used"] = 1.5
	check(not rr.validate_run(vr).is_empty(), "검증: forge_used 정수 아님 거절")
	vr.erase("forge_used")
	check(rr.validate_run(vr).is_empty() and rr.forge_used(vr) == 0 and rr.forge_remaining(vr) == limit, "검증: 필드 없는 구버전 저장본도 통과 · 0 으로 취급")
	# 저장·복원
	var sv: Array = at_tavern(50)
	sv[1]["coins"] = 4 * cost
	rr.forge_gear(sv[1], str(sv[1]["roster"][0]["entity_id"]))
	var sres: Dictionary = rr.save_state(sv[0], sv[1], P_PATH2, R_PATH2)
	check(bool(sres["ok"]), "저장: 성공")
	var ld: Dictionary = rr.load_state(P_PATH2, R_PATH2)
	check(bool(ld["ok"]) and int(ld["run"]["forge_used"]) == 1 and int(ld["run"]["coins"]) == 4 * cost - cost, "복원: forge_used 1 · 동전 보존")
	var txt: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(R_PATH2))
	txt.erase("forge_used")
	var f := FileAccess.open(R_PATH2, FileAccess.WRITE)
	f.store_string(JSON.stringify(txt))
	f.close()
	var ld2: Dictionary = rr.load_state(P_PATH2, R_PATH2)
	check(bool(ld2["ok"]) and rr.forge_used(ld2["run"]) == 0, "복원: forge_used 없는 저장본도 불러오기 성공")
	# 결정론: 같은 시드의 강화 결과
	var ra: Dictionary = at_tavern(51)[1]
	var rb: Dictionary = at_tavern(51)[1]
	ra["coins"] = 4 * cost
	rb["coins"] = 4 * cost
	rr.forge_gear(ra, str(ra["roster"][0]["entity_id"]))
	rr.forge_gear(rb, str(rb["roster"][0]["entity_id"]))
	check(JSON.stringify(ra) == JSON.stringify(rb), "결정론: 같은 시드·같은 강화 → 같은 런 상태")


# ───────────────────────── 3. 1막 UnitView 불변 ─────────────────────────

func _t_classic_unitview() -> void:
	check(UnitView.SPRITE_AREA == Rect2(4, 18, 184, 160) and UnitView.NAME_H == 18.0 and UnitView.ATTACK_DISTANCE == 44.0 and UnitView.ATTACK_TILT_DEG == 7.0 and UnitView.PUNCH_SCALE == 1.08, "1막: SPRITE_AREA·NAME_H·ATTACK_DISTANCE·ATTACK_TILT_DEG·PUNCH_SCALE 상수 불변")
	var v := UnitView.new()
	root.add_child(v)
	v.configure({"id": "x", "is_enemy": false, "slot": "F1", "sprite": UnitView.sprite_path_for(false, "W", "cautious", ""), "name": "전사", "weapon_icon": "검", "class_id": "W", "class_icon": "전"})
	check(not v.is_p2_look() and v.tile_frame_mode() == "classic" and not v.has_ground_shadow() and v.shadow_node() == null, "1막: 기본 configure 는 p2 look 꺼짐 · 그림자 없음")
	check(v._sprite.size == Vector2(184, 160) and v._sprite.position == UnitView.SPRITE_AREA.position and v.sprite_display_rect() == UnitView.SPRITE_AREA, "1막: 스프라이트 184×160 · y 18 그대로")
	check(v._bg_style.bg_color == UnitView.ALLY_FILL and v._bg_style.border_color == UnitView.ALLY_EDGE and v._bg_style.border_width_left == 1, "1막: 사각 카드 채움·테두리 그대로")
	check(v._platform.visible and v._platform_style.bg_color == UnitView.ALLY_PLATFORM, "1막: 발판 그대로")
	check(not v.is_tile_frame_hidden(), "1막: 카드 숨김 아님")
	v.set_tile_mode("battle")
	check(not v.is_tile_frame_hidden() and v._bg_style.border_width_left == 1, "1막: set_tile_mode 는 p2 look 이 꺼져 있으면 무시")
	await process_frame
	v.play_attack(Vector2.RIGHT)
	v._motion_tween.custom_step(0.07)
	check(absf(v.position.x - 44.0) < 1.5 and absf(rad_to_deg(v.rotation) - 7.0) < 1.0, "1막: play_attack 기본 44px · 7° 그대로")
	v._motion_tween.custom_step(0.2)
	check(v.position == Vector2.ZERO and v.rotation == 0.0, "1막: 복귀 뒤 제자리")
	v.queue_free()


# ───────────────────────── 4. 준비/전투 칸 숨김 ─────────────────────────

func _frame_style(frame: Control) -> StyleBoxFlat:
	return frame.get_theme_stylebox("panel") as StyleBoxFlat


func _t_prep_battle_look() -> void:
	var b = _make_board(null)
	await process_frame
	var pr: Array = party_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	check(b.cell_frames.size() == 6 and b.cells.size() == 6, "준비: 6칸 셀 · 프레임")
	var cells_ok: bool = true
	for sid in b.cell_frames.keys():
		var f: Control = b.cell_frames[sid]
		var st: StyleBoxFlat = _frame_style(f)
		if not f.visible or st.border_color.a > 0.35 or st.border_color.a < 0.1 or st.bg_color.a > 0.04 or st.border_width_left != 1:
			cells_ok = false
	check(cells_ok, "준비: 6칸 슬롯 프레임이 보이고 은은함(테두리 알파 ≤ 0.35, 채움 ≤ 0.04, 1px)")
	var views_ok: bool = true
	for v in _units_of(b):
		if not (v.is_p2_look() and v.tile_frame_mode() == "prep" and not v.is_tile_frame_hidden() and v._bg_style.bg_color.a <= 0.12 and v._bg_style.border_color.a <= 0.35 and v.tile_frame_alpha() <= 0.35 and v.has_ground_shadow()):
			views_ok = false
	check(views_ok and b.views.size() >= 5, "준비: 아군·적 타일 모두 prep 모드(카드 알파 ≤ 0.12, 테두리 ≤ 0.35) · 그림자 (%d개)" % b.views.size())
	var plat_ok: bool = true
	for v in _units_of(b):
		if not v._platform.visible or v.platform_alpha() > 0.4 or v.platform_alpha() < 0.1:
			plat_ok = false
	check(plat_ok, "준비: 발판은 은은하게 유지")
	# 선택 금색 테두리·선택됨 라벨 유지
	b.select_entity("a_w")
	check(b.views["a_w"]._select_frame.visible and b.views["a_w"]._select_label.visible and b.views["a_w"]._select_label.text.find("선택됨") >= 0, "준비: 선택 금색 테두리 + `선택됨` 유지")
	b.select_entity("a_w")
	# 전투
	b.start_battle()
	check(b.screen == "BATTLE", "전투 시작")
	var frames_hidden: bool = true
	for sid in b.cell_frames.keys():
		if b.cell_frames[sid].visible:
			frames_hidden = false
	check(frames_hidden and b.cells.size() == 6, "전투: 6칸 슬롯 프레임 모두 visible=false (cells 는 유지)")
	var battle_ok: bool = true
	var detail := ""
	for v in _units_of(b):
		var ok: bool = v.is_tile_frame_hidden() and v.tile_frame_mode() == "battle" and v._bg_style.border_width_left == 0 and v._bg_style.border_color.a <= 0.05 and v._bg_style.bg_color.a <= 0.03 \
			and v.tile_frame_alpha() <= 0.03 and v.platform_alpha() <= 0.10 and v.has_ground_shadow()
		if not ok:
			battle_ok = false
			detail += "[%s]" % v.unit_id
	check(battle_ok, "전투: 모든 타일 카드·테두리·발판 숨김 %s" % detail)
	var keep_ok: bool = true
	for v in _units_of(b):
		if not (v._name_label.visible and v._name_label.text != "" and v._hp_bar.visible and v._hp_label.visible):
			keep_ok = false
		if not v.is_enemy and not (v._class_badge.visible and v.class_badge_text() != "" and v._weapon_badge.visible and v.weapon_badge_text() != ""):
			keep_ok = false
	check(keep_ok, "전투: 이름·HP 바(+숫자)·직업/장비 배지 계속 보임")
	var solo_seen: bool = false
	for v in _units_of(b):
		if v._solo_label.visible and v._solo_label.text != "":
			solo_seen = true
	check(solo_seen or b.bubble_labels.is_empty(), "전투: 소시오패스/성향 상태 문구 pill 유지(있을 때)")
	check(b.edge_nodes.size() > 0, "전투: 연쇄·상극 간선 노드 생성 (%d개)" % b.edge_nodes.size())
	var edges_alive: bool = true
	for n in b.edge_nodes:
		if not is_instance_valid(n) or not n.is_inside_tree() or not (n as CanvasItem).visible:
			edges_alive = false
	check(edges_alive and b._line_layer.get_child_count() >= b.edge_nodes.size(), "전투: 초록 화살표/빨간 선 노드가 살아 있음")
	# 보호막 라벨은 숨기지 않음(값이 있을 때만 보임)
	var v0: UnitView = b.views["a_w"]
	v0.refresh({"hp": 10, "max_hp": 20, "shield": 4})
	check(v0._shield_label.visible and v0._shield_label.text.find("4") >= 0, "전투: 보호막 라벨 표시")
	v0.refresh({"hp": 10, "max_hp": 20, "shield": 0})
	# 전투 중 선택 테두리 펄스는 사각 테두리를 되살리지 않는다
	v0.pulse_border(Color.WHITE)
	check(v0._bg_style.border_width_left == 0 and v0.is_tile_frame_hidden(), "전투: pulse_border 가 사각 테두리를 되살리지 않음")
	buttons_in_bounds(b, "전투")
	no_forbidden(b, "전투")
	b.queue_free()
	await process_frame


# ───────────────────────── 5. 그림자 · 확대 ─────────────────────────

func _overlap(a: Rect2, c: Rect2) -> bool:
	return a.intersects(c)


func _t_shadow_scale() -> void:
	var b = _make_board(null)
	await process_frame
	var pr: Array = party_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	for phase in ["PREP", "BATTLE"]:
		if phase == "BATTLE":
			b.start_battle()
		var bad := ""
		for v in _units_of(b):
			var sh: Polygon2D = v.shadow_node()
			if sh == null or sh.get_parent() != v or not v.has_ground_shadow():
				bad += "[%s 그림자 없음]" % v.unit_id
				continue
			var col: Color = sh.color
			if col.a < 0.25 or col.a > 0.5 or col.r > 0.2 or col.g > 0.2 or col.b > 0.25:
				bad += "[%s 색 %s]" % [v.unit_id, str(col)]
			var sr: Rect2 = v.shadow_rect()
			if sr.size.x < 90.0 or sr.size.x > 140.0 or sr.size.y < 14.0 or sr.size.y > 30.0:
				bad += "[%s 크기 %s]" % [v.unit_id, str(sr.size)]
			var cy: float = sr.position.y + sr.size.y * 0.5
			if cy < 166.0 or cy > 180.0:
				bad += "[%s 중심 y %.1f]" % [v.unit_id, cy]
			if sh.polygon.size() < 24 or sh.polygon.size() > 32:
				bad += "[%s 각 %d]" % [v.unit_id, sh.polygon.size()]
			if not (sh.get_index() < v._sprite.get_index() and sh.get_index() < v._body.get_index() and sh.get_index() > v._bg.get_index()):
				bad += "[%s 자식 순서]" % v.unit_id
			if v._sprite.get_parent() != v or sh.get_parent() == v._sprite:
				bad += "[%s 부모]" % v.unit_id
			var disp: Rect2 = v.sprite_display_rect()
			if disp.size.y < 184.0 or disp.size.y > 192.0 or disp.size.x < 211.0 or disp.size.x > 221.0:
				bad += "[%s 표시 %s]" % [v.unit_id, str(disp.size)]
			if disp.end.y < 175.0 or disp.end.y > 181.0:
				bad += "[%s 발밑 %.1f]" % [v.unit_id, disp.end.y]
			if absf(disp.position.x + disp.size.x * 0.5 - (UnitView.SPRITE_AREA.position.x + UnitView.SPRITE_AREA.size.x * 0.5)) > 0.5:
				bad += "[%s 가로 중심]" % v.unit_id
			if absf(v._sprite.size.y - disp.size.y) > 0.01 or absf(v._sprite.size.x - disp.size.x) > 0.01 or absf(v._sprite.position.x - disp.position.x) > 0.01:
				bad += "[%s 스프라이트 노드 크기]" % v.unit_id
		check(bad == "", "%s: 그림자(진한 어두운 타원 · 스프라이트 뒤 · 발밑) · 스프라이트 1.16배(211~221 × 184~192) · 발밑 기준선 %s" % [phase, bad])
		# 컨트롤 위치·겹침(pr5 와 동일)
		var lay := ""
		for v in _units_of(b):
			var nm := Rect2(v._name_label.position, Vector2(UnitView.TILE_W - 84.0, UnitView.NAME_H))
			var sd := Rect2(v._shield_label.position, Vector2(68, UnitView.NAME_H))
			var hp := Rect2(v._hp_bar.position, v._hp_bar.size)
			var cb := Rect2(v._class_badge.position, v._class_badge.size)
			var wb := Rect2(v._weapon_badge.position, v._weapon_badge.size)
			var so := Rect2(v._solo_label.position, Vector2(UnitView.TILE_W - 52.0, 18))
			if v._name_label.position != Vector2(6, 0) or v._hp_bar.position != UnitView.P2_HP_BAR_POS or v._class_badge.position != Vector2(UnitView.TILE_W - 36.0, 120) \
					or v._weapon_badge.position != Vector2(UnitView.TILE_W - 36.0, 148) or v._solo_label.position != Vector2(6, 138) or v._shield_label.position != Vector2(UnitView.TILE_W - 74.0, 0):
				lay += "[%s 위치 변경]" % v.unit_id
			if cb.position.y < 120.0 or cb.end.y > 144.0 or wb.position.y < 148.0 or wb.end.y > 174.0 or hp.position.y < 164.0:
				lay += "[%s 범위]" % v.unit_id
			for pair in [[nm, sd], [nm, cb], [nm, wb], [nm, hp], [nm, so], [sd, cb], [sd, wb], [so, hp], [so, cb], [so, wb], [hp, cb], [hp, wb], [cb, wb], [sd, hp]]:
				if _overlap(pair[0], pair[1]):
					lay += "[%s 겹침 %s %s]" % [v.unit_id, str(pair[0]), str(pair[1])]
			# 이름·배지·HP 바·상태 문구는 확대된 스프라이트보다 위(뒤 자식)에 그려진다
			for c in [v._name_label, v._class_badge, v._weapon_badge, v._hp_bar, v._hp_label, v._solo_label, v._shield_label]:
				if c.get_index() < v._sprite.get_index():
					lay += "[%s 그리기 순서]" % v.unit_id
		check(lay == "", "%s: 이름·HP 바·직업/장비 배지·상태 문구 위치 그대로 · 서로 겹치지 않음 · 스프라이트 위에 그림 %s" % [phase, lay])
	# 이웃 타일과 심하게 겹치지 않음(스프라이트 폭 213 vs 타일 간격 200). PR7: 같은 열의 다른 줄은 바닥 띠 Y-Sort 겹침이 의도된 것 — 다른 열끼리만 본다.
	var sp_ok: bool = true
	var col_rects: Dictionary = {}
	for k in b.views.keys():
		var v: UnitView = b.views[k]
		var r: Rect2 = v.sprite_display_rect()
		col_rects[k] = [v.position.x, Rect2(v.position + r.position, r.size)]
	for ka in col_rects.keys():
		for kb in col_rects.keys():
			if str(ka) >= str(kb):
				continue
			if absf(float(col_rects[ka][0]) - float(col_rects[kb][0])) < 1.0:
				continue
			var inter: Rect2 = (col_rects[ka][1] as Rect2).intersection(col_rects[kb][1])
			if inter.size.x > 20.0 and inter.size.y > 20.0:
				sp_ok = false
	check(sp_ok, "확대: 다른 열 스프라이트와 가로 20px 넘게 겹치지 않음(같은 열 다른 줄은 PR7 Y-Sort 겹침)")
	# 숨쉬기(bob) 와 충돌 없음: 기준 y = 확대 영역 y, 그림자는 제자리
	var v1: UnitView = b.views["a_w"]
	var sh_pos: Vector2 = v1.shadow_node().position
	v1._begin_bob_loop()
	v1._bob_tween.custom_step(v1._bob_period * 0.5)
	check(absf(v1._sprite.position.y - (v1.sprite_display_rect().position.y - v1._bob_amp)) < 0.6 and v1.shadow_node().position == sh_pos, "확대: bob 기준 y = 확대 영역 y · 그림자 제자리 고정")
	v1._stop_idle()
	check(absf(v1._sprite.position.y - v1.sprite_display_rect().position.y) < 0.001, "확대: bob 정지 시 확대 영역 y 로 복귀")
	# 돌진·피격 뒤 그림자 위치(타일 자식) 유지, KO
	v1.refresh({"hp": 0, "max_hp": 10, "shield": 0})
	check(v1.has_ground_shadow() and v1._ko_overlay.color.a <= 0.15, "KO: 그림자 유지 · KO 어둠 사각형은 옅게")
	b.queue_free()
	await process_frame


# ───────────────────────── 6. 다키스트 던전식 타격 연출 ─────────────────────────

func _basic_cast(a: String, t: String) -> Dictionary:
	return {"event_type": "basic_cast", "tick": 3, "actor_id": a, "target_id": t, "skill_id": null, "raw_coeff_or_fixed": 100, "damage": 0, "outcome": "", "payload": {}}


func _skill_cast(a: String, t: String) -> Dictionary:
	return {"event_type": "skill_cast", "tick": 4, "actor_id": a, "target_id": t, "skill_id": "x", "raw_coeff_or_fixed": 100, "damage": 0, "outcome": "", "payload": {"target_ids": [t], "heal_coeff": 0}}


func _dmg(a, t: String, dmg: int, outcome: String, hp_after = 50) -> Dictionary:
	return {"event_type": "damage", "tick": 4, "actor_id": a, "target_id": t, "skill_id": "x", "raw_coeff_or_fixed": 100, "damage": dmg, "outcome": outcome, "hp_after": hp_after, "payload": {}}


func _reset_fx_state(b) -> void:
	b._clear_fx()
	b._heavy_cd = 0.0
	b._hitstop_cd = 0.0
	b.hitstop_left = 0.0
	b._melee_pending = false


func _t_darkest_fx() -> void:
	# 상수 계약
	check(P2R.HEAVY_ZOOM_SCALE >= 1.04 and P2R.HEAVY_ZOOM_SCALE <= 1.06 and P2R.HEAVY_ZOOM_SEC >= 0.16 and P2R.HEAVY_ZOOM_SEC <= 0.20, "상수: 줌 1.04~1.06 · 0.16~0.20초")
	check(P2R.HEAVY_SHAKE_PX >= 4.0 and P2R.HEAVY_SHAKE_PX <= 8.0 and P2R.HEAVY_SHAKE_SEC >= 0.14 and P2R.HEAVY_SHAKE_SEC <= 0.20 and P2R.HEAVY_FX_GAP_SEC >= 0.25 and P2R.HEAVY_FX_GAP_SEC <= 0.35, "상수: 흔들림 ±4~8px · 0.14~0.20초 · 최소 간격 0.25~0.35초")
	check(P2R.MELEE_DASH_MIN == 60.0 and P2R.MELEE_DASH_MAX == 240.0 and P2R.AFTERIMAGE_ALPHA >= 0.22 and P2R.AFTERIMAGE_ALPHA <= 0.35 and P2R.AFTERIMAGE_SEC >= 0.16 and P2R.AFTERIMAGE_SEC <= 0.25, "상수: 돌진 60~240 · 잔상 알파 0.22~0.35 · 0.16~0.25초")
	check(P2R.HITSTOP_SEC >= 0.04 and P2R.HITSTOP_SEC <= 0.06 and P2R.FX_NODE_CAP == 48 and P2R.FX_HARD_CAP == 64 and P2R.PARTICLE_CAP == 8, "상수: 히트스톱 0.05 · FX 상한 48/64 · 파티클 8 유지")
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	var b = _make_board(audio)
	await process_frame
	var pr: Array = party_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	check(b._battle_fx_root != null and b._field.get_parent() == b._battle_fx_root and b._line_layer.get_parent() == b._battle_fx_root and b._fx_layer.get_parent() == b._battle_fx_root, "구조: 전장 3레이어가 한 래퍼(_battle_fx_root) 아래")
	check(b._bar_panel.get_parent() == b and b._battle_fx_root.get_parent() == b._content, "구조: 상단 바는 줌 래퍼 밖")
	b.start_battle()
	var enemy_ids: Array = []
	for u in b.runner.enemies:
		enemy_ids.append(str(u["id"]))
	var et: String = enemy_ids[0]
	_reset_fx_state(b)

	# ── 돌진 + 잔상 ──
	var av: UnitView = b.views["a_w"]
	var home: Vector2 = av.position
	b._consume([_skill_cast("a_w", et)])
	check(av._motion_tween != null and av._motion_tween.is_valid(), "돌진: 근접 시전 → 모션 트윈 시작")
	var dash_want: float = b._melee_dash("a_w", et)
	check(dash_want > UnitView.ATTACK_DISTANCE and dash_want >= 150.0 and dash_want <= 240.0, "돌진: 동적 거리 %.0fpx (> 44, 60~240)" % dash_want)
	av._motion_tween.custom_step(0.07)
	var moved: Vector2 = av.position - home
	check(absf(moved.length() - dash_want) < 3.0 and moved.x > 100.0, "돌진: 0.07초에 %.0fpx 전진 · 대상(오른쪽) 방향 (+x)" % moved.length())
	check(absf(rad_to_deg(av.rotation) - UnitView.ATTACK_TILT_DEG) < 1.0, "돌진: 기울기 7° 유지")
	var tex_rects: Array = _tex_rects(b._fx_layer)
	var tex_ok: bool = tex_rects.size() >= 1 and tex_rects.size() <= 2
	for t in tex_rects:
		if t.modulate.a < 0.2 or t.modulate.a > 0.36 or t.texture != av._sprite.texture or t.size != av.sprite_display_rect().size:
			tex_ok = false
	check(tex_ok, "잔상: 반투명 TextureRect %d장(같은 텍스처·확대 크기·알파 0.2~0.36)" % tex_rects.size())
	var no_node2d: bool = true
	for c in b._fx_layer.get_children():
		if c is Node2D and not (c is Line2D) and not (c is Polygon2D):
			no_node2d = false
	check(no_node2d, "잔상: Node2D 투사체 탐색에 섞이지 않음")
	av._motion_tween.custom_step(0.3)
	check(av.position == home and av.rotation == 0.0, "돌진: 복귀 뒤 제자리 · rotation 0")
	check(b.fx_count() <= P2R.FX_HARD_CAP, "잔상: 노드 상한 이내")
	await create_timer(0.35).timeout
	check(_tex_rects(b._fx_layer).is_empty(), "잔상: 0.3초 뒤 모두 사라짐(queue_free)")
	# 적 돌진: 왼쪽 방향
	_reset_fx_state(b)
	var en: UnitView = b.views[et]
	var ehome: Vector2 = en.position
	b._consume([{"event_type": "enemy_basic_cast", "tick": 5, "actor_id": et, "target_id": "a_w", "skill_id": null, "raw_coeff_or_fixed": 7, "damage": 0, "outcome": "", "payload": {}}])
	if b._attack_style(et) == "melee":
		en._motion_tween.custom_step(0.07)
		check((en.position - ehome).x < -100.0, "돌진: 적(근접)은 왼쪽으로 깊게 돌진")
		en._motion_tween.custom_step(0.3)
		check(en.position == ehome and en.rotation == 0.0, "돌진: 적 복귀 뒤 제자리")
	else:
		en._motion_tween.custom_step(0.3)
	# 적 특수 시전도 같은 연출(첫 대상 방향)
	_reset_fx_state(b)
	b._consume([{"event_type": "enemy_special_cast", "tick": 6, "actor_id": et, "target_id": null, "skill_id": null, "raw_coeff_or_fixed": 12, "damage": 0, "outcome": "", "payload": {"phase": 1, "target_ids": ["a_w"]}}])
	check(en._motion_tween != null and en._motion_tween.is_valid(), "적 특수: 시전 모션 시작(payload.target_ids[0] 방향)")
	en._motion_tween.custom_step(0.3)
	b._clear_fx()
	# 원거리(활)는 기존 반동 14px 유지
	_reset_fx_state(b)
	var arch: UnitView = b.views["a_r"]
	var ahome: Vector2 = arch.position
	b._consume([_basic_cast("a_r", et)])
	arch._motion_tween.custom_step(0.07)
	check(absf((arch.position - ahome).length() - P2R.RANGED_RECOIL) < 2.0, "원거리: 반동 14px 그대로")
	check(_tex_rects(b._fx_layer).is_empty(), "원거리: 잔상 없음(근접 전용)")
	arch._motion_tween.custom_step(0.3)

	# ── 강타 판정 ──
	_reset_fx_state(b)
	var maxhp: float = b.views[et].max_hp_value()
	check(b._is_heavy_hit(_dmg("a_w", et, 1, "skill"), et), "강타: 특수(skill) 피해")
	check(b._is_heavy_hit(_dmg(et, "a_w", 1, "enemy_special"), "a_w"), "강타: 적 특수(enemy_special) 피해")
	check(b._is_heavy_hit(_dmg("a_w", et, 1, "basic", 0), et), "강타: 기본 공격 처치(hp_after 0)")
	check(b._is_heavy_hit(_dmg(et, "a_w", 1, "enemy_basic", 0), "a_w"), "강타: 적 기본 처치")
	var big: int = int(ceil(maxhp * 0.2))
	var small: int = maxi(int(floor(maxhp * 0.19)), 1)
	if float(small) * 100.0 >= maxhp * 20.0:
		small = 0
	check(b._is_heavy_hit(_dmg("a_w", et, big, "basic"), et), "강타: 최대 HP 20%% 이상(%d / %d)" % [big, int(maxhp)])
	check(small == 0 or not b._is_heavy_hit(_dmg("a_w", et, small, "basic"), et), "비강타: 20%% 미만 생존 기본 피해(%d / %d)" % [small, int(maxhp)])
	check(not b._is_heavy_hit(_dmg("a_w", et, 999, "reaction"), et) and not b._is_heavy_hit(_dmg(null, "a_w", 999, "environment", 0), "a_w"), "비강타: 연쇄 반응·환경 피해는 제외")
	check(not b._is_heavy_hit(_dmg("a_w", et, 0, "skill"), et), "비강타: 피해 0(막음)")
	check(not b._is_heavy_hit(_dmg("a_w", "nobody", 5, "skill"), "nobody"), "비강타: 타일 없는 대상")

	# ── 강타 연출: 줌 + 흔들림 + 히트스톱 ──
	var n0: int = b.heavy_hit_count
	b._consume([_skill_cast("a_w", et)])
	av._motion_tween.custom_step(0.3)
	b._consume([_dmg("a_w", et, 5, "skill")])
	check(b.heavy_hit_count == n0 + 1 and b.zoom_active(), "강타: heavy_hit_count +1 · zoom_active")
	check(b.hitstop_left > 0.0 and absf(b.hitstop_left - P2R.HITSTOP_SEC) < 0.001, "강타: 히트스톱 0.05초 요청 유지")
	check(absf(b._heavy_cd - P2R.HEAVY_FX_GAP_SEC) < 0.001, "강타: 최소 간격 타이머 시작")
	var mid: Vector2 = (b._tile_center("a_w") + b._tile_center(et)) * 0.5
	check(b._battle_fx_root.pivot_offset.distance_to(mid) < 1.0, "강타: 줌 피벗 = 공격자·대상 중점")
	b._zoom_tween.custom_step(P2R.HEAVY_ZOOM_SEC * 0.5)
	var zs: float = b.battle_zoom_scale()
	check(zs >= 1.04 and zs <= 1.06, "강타: 줌인 정점 %.3f (1.04~1.06)" % zs)
	var peak: float = 0.0
	b._shake_tween.custom_step(P2R.HEAVY_SHAKE_SEC / 5.0)
	peak = maxf(peak, b.battle_shake_offset().length())
	check(peak >= 4.0 and peak <= 8.0, "강타: 흔들림 진폭 %.1fpx (4~8)" % peak)
	var shake_changes: int = 1
	var last_off: Vector2 = b.battle_shake_offset()
	for _i in range(4):
		b._shake_tween.custom_step(P2R.HEAVY_SHAKE_SEC / 5.0) if b._shake_tween != null and b._shake_tween.is_valid() else false
		var off: Vector2 = b.battle_shake_offset()
		peak = maxf(peak, off.length())
		if off != last_off:
			shake_changes += 1
		last_off = off
	check(peak <= 8.0 and shake_changes >= 3, "강타: 감쇠 흔들림 %d번 · 최대 %.1fpx" % [shake_changes, peak])
	if b._zoom_tween != null and b._zoom_tween.is_valid():
		b._zoom_tween.custom_step(1.0)
	if b._shake_tween != null and b._shake_tween.is_valid():
		b._shake_tween.custom_step(1.0)
	check(b.battle_zoom_scale() == 1.0 and b._battle_fx_root.scale == Vector2.ONE and b.battle_shake_offset() == Vector2.ZERO and b._battle_fx_root.position == Vector2.ZERO, "강타: 끝나면 scale Vector2.ONE · position Vector2.ZERO 정확히 복원")
	check(not b.zoom_active(), "강타: 끝나면 zoom_active false")
	# 최소 간격: 같은 순간 또 강타 → 연출 중복 시작 안 함
	_reset_fx_state(b)
	b._consume([_dmg("a_w", et, 5, "skill")])
	var n1: int = b.heavy_hit_count
	b._consume([_dmg("a_w", et, 5, "skill")])
	check(b.heavy_hit_count == n1, "강타: 최소 간격 안의 연속 강타는 연출 한 번만")
	b._heavy_cd = 0.0
	b._consume([_dmg("a_w", et, 5, "skill")])
	check(b.heavy_hit_count == n1 + 1, "강타: 간격이 지나면 다시 발동")
	# 정리: _clear_fx 가 줌·흔들림을 즉시 복원
	check(b.zoom_active(), "정리 전: 줌 진행 중")
	b._clear_fx()
	check(not b.zoom_active() and b._battle_fx_root.scale == Vector2.ONE and b._battle_fx_root.position == Vector2.ZERO, "정리: _clear_fx 가 줌·흔들림 트윈 kill + scale 1 · position 0 복원")
	# 작은 기본 피해 / 반응 / 환경은 줌·흔들림 없음
	_reset_fx_state(b)
	var n2: int = b.heavy_hit_count
	if small > 0:
		b._consume([_dmg("a_w", et, small, "basic")])
	b._consume([_dmg("a_w", et, 999, "reaction")])
	b._consume([_dmg(null, "a_w", 999, "environment", 20)])
	check(b.heavy_hit_count == n2 and not b.zoom_active() and b.battle_zoom_scale() == 1.0, "비강타: 작은 기본 피해·반응·환경 피해는 줌·흔들림 미발동")
	# 근접 일반 타격은 기존 히트스톱 유지(강타 아님)
	b._consume([_basic_cast("a_w", et)])
	b._consume([_dmg("a_w", et, 1, "basic", 50)])
	check(b.hitstop_left > 0.0, "근접: 일반 타격도 기존 히트스톱 유지")
	_reset_fx_state(b)
	check(audio.get_play_count("sword") >= 1, "소리: 근접 시전 효과음(sword) 유지")
	b.queue_free()
	audio.queue_free()
	await process_frame

	# ── 끝까지 재생(advance_ticks) · 결정론 ──
	var b2 = _make_board(null)
	await process_frame
	var pr2: Array = party_run(11)
	b2.profile = pr2[0]
	b2.run = pr2[1]
	b2.show_prep()
	b2.start_battle()
	var steps: int = 0
	var max_nodes: int = 0
	var zoom_seen: bool = false
	while b2.screen == "BATTLE" and steps < 4000:
		b2.advance_ticks(1)
		steps += 1
		max_nodes = maxi(max_nodes, b2.fx_count())
		zoom_seen = zoom_seen or b2.zoom_active()
		b2._heavy_cd = 0.0 if steps % 7 == 0 else b2._heavy_cd
		if steps % 40 == 0:
			await process_frame
	check(b2.runner.finished and b2.screen == "RESULT", "재생: advance_ticks 만으로 끝까지 재생(%d틱 · %s)" % [steps, b2.outcome])
	check(max_nodes <= P2R.FX_HARD_CAP, "재생: 이펙트 노드 최대 %d ≤ %d" % [max_nodes, P2R.FX_HARD_CAP])
	check(b2.heavy_hit_count > 0 and zoom_seen, "재생: 실제 전투에서 강타 연출 %d회 발동" % b2.heavy_hit_count)
	var wr: String = b2.outcome
	b2._clear_fx()
	check(b2.fx_count() == 0 and b2.battle_zoom_scale() == 1.0 and b2.battle_shake_offset() == Vector2.ZERO, "재생: _clear_fx 뒤 이펙트 0 · 줌/흔들림 복원")
	check(b2._particles_live == 0, "재생: 파티클 카운터 0")
	var rA = rr.begin_battle(party_run(11)[1])["runner"]
	rA.run_to_end()
	var rB = rr.begin_battle(party_run(11)[1])["runner"]
	rB.run_to_end()
	check(rA.result == rB.result and rA.tick == rB.tick and rA.events.size() == rB.events.size() and rA.result == wr and rA.events.size() == b2.runner.events.size(), "결정론: 같은 시드 → 같은 결과/틱/이벤트 수 (연출이 판정에 영향 없음)")
	b2.queue_free()
	await process_frame


# ───────────────────────── 7. 여관 장비 강화 UI ─────────────────────────

func _tavern_board(n: int, coins: int, seed_in: int = 60) -> Array:
	var b = _make_board(null)
	var pr: Array = at_tavern(seed_in)
	var run: Dictionary = pr[1]
	var pool: Array = [unit("a_1", "human", "W", "cautious", "sword"), unit("a_2", "elf", "H", "empath", "staff"), unit("a_3", "dwarf", "R", "coward", "bow"),
		unit("a_4", "goblin", "M", "impulsive", "staff"), unit("a_5", "human", "R", "greedy", "bow")]
	run["roster"] = pool.slice(0, n)
	run["slots"] = {"F1": null, "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}
	run["coins"] = coins
	run["forge_used"] = 0
	b.profile = pr[0]
	b.run = run
	b.last_claim = {"sold": true, "price": 2}
	b.screen = "REWARD"
	b.show_reward()
	return [b, run]


func _t_tavern_ui() -> void:
	var cost: int = int(d["tavern"]["forge_cost"])
	for n in [1, 3, 4, 5]:
		var tb: Array = _tavern_board(n, 6 * cost)
		var b = tb[0]
		var run: Dictionary = tb[1]
		await process_frame
		check(b.screen == "REWARD" and str(run["reward_step"]) == "RECRUIT_OR_TRAIN", "여관 %d명: RECRUIT_OR_TRAIN 화면" % n)
		check(b.forge_buttons.size() == n and b.train_buttons.size() == n, "여관 %d명: 강화 버튼 %d개 · 단련 버튼 %d개" % [n, b.forge_buttons.size(), b.train_buttons.size()])
		check(b.forge_title_label != null and b.forge_title_label.text == "장비 강화" and texts_have(b, "장비 강화"), "여관 %d명: 제목 `장비 강화`" % n)
		check(b.forge_hint_label != null and b.forge_hint_label.text == "동전 %d → 장비 경험 +1 (이번 여관 0/%d)" % [cost, int(d["tavern"]["forge_limit"])], "여관 %d명: 안내 `%s`" % [n, b.forge_hint_label.text])
		var names_ok: bool = true
		for u in run["roster"]:
			var want: String = "%s %s 강화" % [b._label_of("races", str(u["race_id"])), b._label_of("classes", str(u["class_id"]))]
			if not b.forge_buttons.has(str(u["entity_id"])) or b.forge_buttons[str(u["entity_id"])].text != want:
				names_ok = false
		check(names_ok, "여관 %d명: 버튼 글자 `종족 직업 강화`" % n)
		# 파티 정원이 가득 차면 오른쪽 영입 영역이 조기 return — 왼쪽 강화 칸은 그대로 보여야 한다
		var full: bool = n >= rr.party_cap(run)
		check((b.party_full_label != null) == full, "여관 %d명: 정원 가득=%s · 가득 안내 라벨 %s" % [n, str(full), str(b.party_full_label != null)])
		var fp: Rect2 = b.forge_panel.get_global_rect()
		check(b.forge_panel.is_visible_in_tree() and fp.position.x >= 40.0 and fp.end.x <= 742.0 and fp.end.y <= 634.0, "여관 %d명: 강화 칸 왼쪽 열(x 40~740) · y ≤ 634 (끝 %.0f)" % [n, fp.end.y])
		var titles: Array = []
		for c in b._content.get_children():
			if c is Label and (c as Label).text == "혼자 단련":
				titles.append(c)
		check(titles.size() == 1 and not fp.intersects(_wr(titles[0])), "여관 %d명: `혼자 단련` 제목 1개 · 강화 칸과 교차 없음" % n)
		var bad_rows: int = 0
		for tid in b.train_buttons.keys():
			var row: Control = b.train_buttons[tid].get_parent()
			if fp.intersects(row.get_global_rect()):
				bad_rows += 1
			for tid2 in b.train_buttons.keys():
				if tid2 != tid and row.get_global_rect().intersects(b.train_buttons[tid2].get_parent().get_global_rect()):
					bad_rows += 1
			if row.get_global_rect().size.y < 66.0:
				bad_rows += 1
		check(bad_rows == 0, "여관 %d명: 단련 행(높이 ≥ 66)과 강화 칸·행끼리 교차 없음" % n)
		var sell_bad: int = 0
		for c in b._content.get_children():
			if c is Label and (((c as Label).text.begins_with("판매했어요")) or (c as Label).text.begins_with("판매")) and fp.intersects(_wr(c)):
				sell_bad += 1
		check(sell_bad == 0, "여관 %d명: 판매 안내 문구와 교차 없음" % n)
		check(fp.end.y <= 638.0, "여관 %d명: 하단 바(y 638) 위" % n)
		# 버튼들: 강화 칸 안 · 서로 교차 없음 · 높이 32~36
		var btn_bad: int = 0
		var bl: Array = b.forge_buttons.values()
		for i in range(bl.size()):
			# 헤드리스는 버튼 높이를 글꼴 줄 높이로 부풀려 측정하므로 폭·위치는 실제값, 높이는 선언값(FORGE_BTN_H)으로 본다
			var br := Rect2(bl[i].get_global_position(), Vector2(bl[i].size.x, P2R.FORGE_BTN_H))
			if not fp.encloses(br) or P2R.FORGE_BTN_H < 32.0 or P2R.FORGE_BTN_H > 36.0:
				btn_bad += 1
			for j in range(i + 1, bl.size()):
				if br.intersects(Rect2(bl[j].get_global_position(), Vector2(bl[j].size.x, P2R.FORGE_BTN_H))):
					btn_bad += 1
		check(btn_bad == 0, "여관 %d명: 강화 버튼 높이 32~36 · 칸 안 · 서로 교차 없음" % n)
		check(b.forge_hint_label.get_global_rect().position.y >= fp.position.y and not _wr(b.forge_hint_label).intersects(_wr(b.forge_title_label)), "여관 %d명: 제목·안내 줄 겹침 없음" % n)
		buttons_in_bounds(b, "여관 %d명" % n)
		no_forbidden(b, "여관 %d명" % n)
		var any_enabled: bool = false
		for eid in b.forge_buttons.keys():
			any_enabled = any_enabled or not b.forge_buttons[eid].disabled
		check(any_enabled and b.forge_reason_label.text == "", "여관 %d명: 동전 충분 → 강화 가능 · 사유 없음" % n)
		b.queue_free()
		await process_frame

	# 클릭 흐름
	var tb2: Array = _tavern_board(3, 3 * cost)
	var b3 = tb2[0]
	var run3: Dictionary = tb2[1]
	await process_frame
	var eid: String = str(run3["roster"][1]["entity_id"])
	var xp0: int = int(run3["roster"][1]["gear"]["xp"])
	b3.forge_buttons[eid].pressed.emit()
	check(int(run3["coins"]) == 3 * cost - cost and int(rr.unit_of(run3, eid)["gear"]["xp"]) == xp0 + 1, "클릭: 동전 -%d · 장비 경험 +1" % cost)
	check(b3.screen == "REWARD" and str(run3["reward_step"]) == "RECRUIT_OR_TRAIN" and int(run3["e"]) == 1, "클릭: 화면·단계 그대로(REWARD · RECRUIT_OR_TRAIN)")
	check(b3.forge_hint_label.text == "동전 %d → 장비 경험 +1 (이번 여관 1/2)" % cost, "클릭: 안내 1/2 로 갱신 (%s)" % b3.forge_hint_label.text)
	check(b3.coins_label.text.find(str(3 * cost - cost)) >= 0 and b3.coins_label.text.find("보유 동전") >= 0, "클릭: `보유 동전 N` 갱신 (%s)" % b3.coins_label.text)
	var who: String = "%s %s" % [b3._label_of("races", str(run3["roster"][1]["race_id"])), b3._label_of("classes", str(run3["roster"][1]["class_id"]))]
	var want_msg: String = "%s 장비 강화! 경험 %d → %d (등급 %d)" % [who, xp0, xp0 + 1, rr.rules.grade_of(xp0 + 1)]
	check(b3.message == want_msg and b3._banner.text == want_msg, "클릭: 메시지 `%s`" % want_msg)
	check(b3.forge_buttons.size() == 3 and b3.last_claim.get("sold", false), "클릭: 같은 여관 화면 다시 그림(판매 안내 유지)")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(R_PATH))
	check(int(saved["forge_used"]) == 1 and int(saved["coins"]) == 3 * cost - cost, "클릭: 자동 저장에 forge_used·동전 반영")
	b3.forge_buttons[eid].pressed.emit()
	check(int(run3["coins"]) == 3 * cost - 2 * cost and b3.forge_hint_label.text.find("2/2") >= 0, "클릭: 두 번째 강화 → 2/2")
	var all_off: bool = true
	for k in b3.forge_buttons.keys():
		all_off = all_off and b3.forge_buttons[k].disabled
	check(all_off and b3.forge_reason_label.text == "이번 여관 강화를 다 썼어요", "한도 소진: 모든 버튼 disabled · 사유 `이번 여관 강화를 다 썼어요`")
	var snap: String = JSON.stringify(run3)
	var direct: bool = b3.forge(eid)
	check(not direct and JSON.stringify(run3) == snap, "한도 소진: 직접 호출해도 거절 · 상태 불변")
	check(int(run3["coins"]) == 3 * cost - 2 * cost and int(run3["forge_used"]) == 2, "한도 소진: 직접 호출해도 상태 불변")
	b3.queue_free()
	await process_frame

	# 동전 부족
	var tb3: Array = _tavern_board(3, cost - 1)
	var b4 = tb3[0]
	await process_frame
	var off4: bool = true
	for k in b4.forge_buttons.keys():
		off4 = off4 and b4.forge_buttons[k].disabled
	check(off4 and b4.forge_reason_label.text == "동전이 모자라요 (%d 필요)" % cost, "동전 부족: 모든 버튼 disabled · 사유 `동전이 모자라요 (%d 필요)`" % cost)
	b4.queue_free()
	await process_frame

	# 장비 경험 최대: 일부만 최대면 그 버튼만 disabled · 전부면 사유
	var tb4: Array = _tavern_board(3, 6 * cost)
	var b5 = tb4[0]
	var run5: Dictionary = tb4[1]
	await process_frame
	run5["roster"][0]["gear"]["xp"] = int(d["equipment_progression"]["xp_cap"])
	b5.show_reward()
	await process_frame
	var e0: String = str(run5["roster"][0]["entity_id"])
	var e1: String = str(run5["roster"][1]["entity_id"])
	check(b5.forge_buttons[e0].disabled and not b5.forge_buttons[e1].disabled and b5.forge_reason_label.text == "장비 경험이 최대예요", "경험 최대: 해당 버튼만 disabled · 사유 `장비 경험이 최대예요`")
	for u in run5["roster"]:
		u["gear"]["xp"] = int(d["equipment_progression"]["xp_cap"])
	b5.show_reward()
	await process_frame
	var off5: bool = true
	for k in b5.forge_buttons.keys():
		off5 = off5 and b5.forge_buttons[k].disabled
	check(off5 and b5.forge_reason_label.text == "장비 경험이 최대예요", "경험 최대: 전원 최대 → 모두 disabled")
	# 기존 단련 버튼·0원 라벨은 그대로
	check(b5.train_buttons.size() == 3 and texts_have(b5, "단련 +1") and texts_have(b5, "0원"), "기존: `단련 +1` 버튼 · `0원` 라벨 그대로")
	# 전리품 단계에는 강화 칸 없음
	b5.queue_free()
	await process_frame
	# 전리품 단계(LOOT)에는 강화 칸이 없다
	var pl: Array = started(61)
	rr.auto_place(pl[1])
	rr.begin_battle(pl[1])
	rr.finish_battle(pl[0], pl[1], "WIN", [])
	var b6 = _make_board(null)
	b6.profile = pl[0]
	b6.run = pl[1]
	b6.screen = "REWARD"
	b6.show_reward()
	await process_frame
	check(str(pl[1]["reward_step"]) == "LOOT" and b6.forge_buttons.is_empty() and b6.forge_panel == null and not texts_have(b6, "장비 강화"), "전리품 단계: 강화 칸 없음")
	b6.queue_free()
	await process_frame


# ───────────────────────── 8. 전체 흐름(에러 0) ─────────────────────────

func _t_flow() -> void:
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	_cleanup()
	var b = _make_board(audio)
	await process_frame
	b.show_title()
	check(b.screen == "TITLE", "흐름: 타이틀")
	b.find_button("게임 시작").pressed.emit()
	check(b.screen == "LOBBY", "흐름: 로비")
	b.start_new_run(42)
	while b.screen == "DRAFT":
		b.cand_buttons[b.cand_buttons.keys()[0]]["button"].pressed.emit()
		b.confirm_start()
	check(b.screen == "PREP", "흐름: 준비")
	var forged: int = 0
	var recruited: int = 0
	var trained: int = 0
	var real_fights: int = 0
	for e in range(1, 9):
		check(b.screen == "PREP" and int(b.run["e"]) == e, "흐름 E%d: 준비" % e)
		if not rr.all_placed(b.run):
			b.auto_place()
		b.start_battle()
		check(b.screen == "BATTLE" and not b.cell_frames.is_empty() and not b.cell_frames.values()[0].visible, "흐름 E%d: 전투 · 칸 숨김" % e)
		if e == 1:
			var steps: int = 0
			while b.screen == "BATTLE" and steps < 4000:
				b.advance_ticks(10)
				steps += 10
				await process_frame
			real_fights += 1
			if b.outcome != "WIN":
				break
		else:
			b._finish_battle("WIN")
		b.apply_result()
		if e == 8:
			check(b.screen == "SETTLE", "흐름: E8 → 정산")
			break
		check(b.screen == "REWARD", "흐름 E%d: 여관" % e)
		var eid: String = str(b.run["roster"][0]["entity_id"])
		b.claim(eid, "absorb")
		b.run["coins"] = int(b.run["coins"]) + int(d["tavern"]["forge_cost"]) + 4   # 강화·영입 모두 해 볼 수 있게 동전 보충(테스트용)
		b.show_reward()
		if not b.forge_buttons.is_empty() and not b.forge_buttons[eid].disabled:
			b.forge_buttons[eid].pressed.emit()
			forged += 1
			check(b.screen == "REWARD" and str(b.run["reward_step"]) == "RECRUIT_OR_TRAIN", "흐름 E%d: 강화 뒤에도 여관 화면" % e)
		buttons_in_bounds(b, "흐름 E%d 여관" % e)
		if not b.recruit_buttons.is_empty() and rr.can_recruit_now(b.run)["ok"]:
			b.pick_recruit(b.recruit_buttons.keys()[0])
			recruited += 1
		else:
			b.train(eid)
			trained += 1
		check(b.screen == "PREP" and int(b.run["forge_used"]) == 0, "흐름 E%d: 다음 준비 · forge_used 0" % e)
	check(forged >= 3 and recruited + trained >= 3, "흐름: 강화 %d회 · 영입 %d · 단련 %d" % [forged, recruited, trained])
	check(b.fx_count() == 0 or b._fx_layer == null, "흐름: 화면 전환 뒤 이펙트 잔여 없음")
	b.queue_free()
	audio.queue_free()
	await process_frame
