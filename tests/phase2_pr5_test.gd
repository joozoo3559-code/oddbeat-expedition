extends SceneTree
## 《오프클래스》 Phase 2 PR5 — 타이틀 화면 · 4→8전투 데모(서리 고개 / 잿불 숲) · 지역 배경 전환 · 종족 도트 · 직업/장비 배지 (헤드리스)
##
## 실행:
##   godot --headless --path . --script res://tests/phase2_pr5_test.gd
##
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` 목록 + exit code 1)
## 이 PR 은 UI·연출·데이터(8전투 편성) 만 바꾼다. 규칙 코드·RNG·qa_fixtures 는 phase2_pr1~4b 가 지킨다.

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")
const AudioMgr = preload("res://scripts/ui/audio_manager.gd")

const P_PATH: String = "user://test_p5_profile.json"
const R_PATH: String = "user://test_p5_run.json"
const P_PATH2: String = "user://test_p5_profile_b.json"
const R_PATH2: String = "user://test_p5_run_b.json"
const BG_TITLE := "res://assets/bg/title_bg.png"
const BG_FROST := "res://assets/bg/frost_pass_bg.png"
const BG_EMBER := "res://assets/bg/ember_forest_bg.png"
const RACE_PNG := {"human": "res://assets/sprites/race_human.png", "dwarf": "res://assets/sprites/race_dwarf.png",
	"goblin": "res://assets/sprites/race_goblin.png", "elf": "res://assets/sprites/race_elf.png"}
const WARRIOR_PNG := "res://assets/sprites/warrior.png"
const INACTIVE: Array = ["fearless", "giver", "optimist", "pessimist"]
const DEMO_IDS: Array = ["frost_01", "frost_02", "frost_03", "frost_04", "ash_01", "ash_02", "ash_03", "ash_04"]

var _pass: int = 0
var _fail: int = 0
var _fail_msgs: Array = []
var d: Dictionary = {}
var rr
var pv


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
	pv = rr.pv
	_cleanup()
	_t_data()
	_t_core_eight()
	_t_race_static()
	await _t_title()
	await _t_main_entry()
	await _t_flow_eight()
	await _t_loss_path()
	await _t_sprites_ui()
	await _t_real_playback()
	_t_e1_all()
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


func _make_board(audio: Node = null, pp: String = P_PATH, rp: String = R_PATH):
	var b = P2R.new()
	b.configure_paths(pp, rp)
	root.add_child(b)
	b.setup(d, audio)
	return b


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


func bg_path(b) -> String:
	return b._bg.texture.resource_path if b._bg != null and b._bg.texture != null else ""


## 라벨은 요청 크기(want_size)를 쓴다 — 헤드리스는 폰트 줄 높이가 부풀려 측정된다.
func _wr(c: Control) -> Rect2:
	var r: Rect2 = c.get_global_rect()
	if c is Label and c.has_meta("want_size"):
		r.size = c.get_meta("want_size")
	return r


func unit(id: String, race: String, cls: String, pers: String, w: String = "sword", k: int = 0) -> Dictionary:
	var o: Dictionary = {"sword": 0, "bow": 0, "staff": 0, "shield": 0}
	return {"entity_id": id, "race_id": race, "class_id": cls, "personality_id": pers, "k": k, "gear": {"weapon_id": w, "xp": 0, "options": o}}


func _textures(n: Node, out: Array) -> void:
	if n is TextureRect and (n as TextureRect).texture != null:
		out.append((n as TextureRect).texture)
	for c in n.get_children():
		_textures(c, out)


func _uses(n: Node, path: String) -> bool:
	var tex: Array = []
	_textures(n, tex)
	var want: Texture2D = UnitView.load_sprite(path)
	return want != null and tex.has(want)


func _find_named(n: Node, node_name: String) -> Node:
	if n.name == node_name:
		return n
	for c in n.get_children():
		var r: Node = _find_named(c, node_name)
		if r != null:
			return r
	return null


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


# ───────────────────────── 1. 데이터 계약 ─────────────────────────

func _t_data() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/phase2_data.json"))
	check(int(raw["schema_version"]) == 2 and str(raw["rules_revision"]) == "pr8b_chain_classes_01", "데이터: schema 2 · rules_revision pr8b_chain_classes_01 유지")
	check(d["regions"].size() == 3 and d["encounters"].size() == 12 and d["modes"].size() == 2 and d["enemies"].size() == 4 and d["qa_fixtures"].size() == 19, "데이터: regions 3 · encounters 12 · modes 2 · enemies 4 · qa_fixtures 19 불변")
	check(_count_floats(d) == 0, "데이터: float 0개(정수만)")
	check(d["modes"][0]["id"] == "demo" and d["modes"][0]["encounter_ids"] == DEMO_IDS and int(d["modes"][0]["party_cap"]) == 4, "데이터: demo = frost_01..04 + ash_01..04, 정원 4")
	check(d["modes"][1]["id"] == "full" and d["modes"][1]["encounter_ids"].size() == 12 and int(d["modes"][1]["party_cap"]) == 6, "데이터: full 12전투 · 정원 6 불변")
	var reg: Dictionary = {}
	for r in d["regions"]:
		reg[r["id"]] = r
	check(str(reg["ash_mine"]["label"]) == "잿불 숲" and int(reg["ash_mine"]["hp_pct"]) == 130 and int(reg["ash_mine"]["damage_pct"]) == 115 and str(reg["ash_mine"]["environment_id"]) == "none", "데이터: ash_mine 라벨 `잿불 숲` · 130/115/none")
	check(reg["ash_mine"]["encounter_ids"] == ["ash_01", "ash_02", "ash_03", "ash_04"] and str(reg["frost_pass"]["label"]) == "서리 고개", "데이터: ash_mine 전투 순서 · 서리 고개 라벨 불변")
	var enc: Dictionary = {}
	for e in d["encounters"]:
		enc[e["id"]] = e
	check(bool(enc["frost_04"]["boss"]) and bool(enc["ash_04"]["boss"]) and not bool(enc["ash_01"]["boss"]), "데이터: E4(frost_04)=중간 보스 · E8(ash_04)=최종 보스")
	check(int(enc["ash_01"]["enemies"][0]["hp_override"]) == 165 and int(enc["ash_01"]["enemies"][1]["hp_override"]) == 120, "데이터: ash_01 165/120 유지(pr1 고정)")
	check(int(enc["frost_01"]["enemies"][0]["hp_override"]) == 205 and int(enc["frost_04"]["enemies"][0]["hp_override"]) == 1060, "데이터: E1 205 · E4 1060 불변")
	var ut: Dictionary = d["ui_text"]
	check(ut["run_title_logo"] == "오프클래스" and ut["run_btn_start_game"] == "게임 시작" and ut["run_btn_to_title"] == "타이틀로", "ui_text: 타이틀 3키 문구")
	for k in ["run_title_logo", "run_btn_start_game", "run_btn_to_title"]:
		check(V.UI_TEXT_KEYS.has(k), "검증기: UI_TEXT_KEYS 에 %s 등록" % k)
	check(V.validate(d)["ok"], "검증기: 8전투 데이터 통과")
	# demo 가 4전투면 거부(정확히 첫 8전투)
	var bad: Dictionary = d.duplicate(true)
	bad["modes"][0]["encounter_ids"] = ["frost_01", "frost_02", "frost_03", "frost_04"]
	var vr: Dictionary = V.validate(bad)
	var code_ok: bool = false
	for e in vr["errors"]:
		if str(e["code"]) == "DATA_COUNT":
			code_ok = true
	check(not vr["ok"] and code_ok, "검증기: demo 4전투는 DATA_COUNT 로 거부")
	check(int(d["tavern"]["win_coins"]) == 3 and int(d["meta"]["win_base"]) == 6 and int(d["meta"]["per_clear"]) == 3 and int(d["meta"]["loss_base"]) == 3, "데이터: 동전·정산 수치 불변(win_coins 3 · 6+3×n · 3+3×n)")
	var inactive_shown: bool = false
	for p in d["personalities"]:
		if INACTIVE.has(str(p["id"])) and bool(p.get("enabled", true)):
			inactive_shown = true
	check(not inactive_shown, "데이터: 비활성 성향 4종 enabled=false 유지")


func _t_core_eight() -> void:
	var p: Dictionary = rr.new_profile()
	var run: Dictionary = rr.start_run(p, 42)["run"]
	check(rr.final_battle_no(run) == 8 and rr.mode_of(run)["encounter_ids"] == DEMO_IDS, "코어: final_battle_no == 8 · 데모 8전투")
	var want: Array = [["frost_pass", "서리 고개"], ["frost_pass", "서리 고개"], ["frost_pass", "서리 고개"], ["frost_pass", "서리 고개"],
		["ash_mine", "잿불 숲"], ["ash_mine", "잿불 숲"], ["ash_mine", "잿불 숲"], ["ash_mine", "잿불 숲"]]
	var ok: bool = true
	for e in range(1, 9):
		run["e"] = e
		if rr.region_id_for(run) != want[e - 1][0] or rr.region_label_for(run) != want[e - 1][1] or rr.encounter_id_for(run) != DEMO_IDS[e - 1]:
			ok = false
	check(ok, "코어: region_id_for / region_label_for / encounter_id_for 가 E1..E8 에서 서리 고개 ×4 → 잿불 숲 ×4")
	# E4 승리는 정산이 아니라 보상, E8 승리만 정산
	var pr: Dictionary = rr.new_profile()
	var r2: Dictionary = rr.start_run(pr, 7)["run"]
	while str(r2["phase"]) == "START_DRAFT":
		rr.choose_start(r2, str(r2["pending_candidates"][0]["entity_id"]))
	r2["e"] = 4
	rr.auto_place(r2)
	rr.begin_battle(r2)
	var f4: Dictionary = rr.finish_battle(pr, r2, "WIN", [])
	check(f4["next"] == "REWARD" and not bool(r2.get("settled", false)) and int(pr["shard"]) == 0, "코어: E4 승리 → REWARD(정산 없음)")
	var r3: Dictionary = rr.start_run(pr, 8)["run"]
	while str(r3["phase"]) == "START_DRAFT":
		rr.choose_start(r3, str(r3["pending_candidates"][0]["entity_id"]))
	r3["e"] = 8
	r3["cleared_count"] = 7
	rr.auto_place(r3)
	rr.begin_battle(r3)
	var f8: Dictionary = rr.finish_battle(pr, r3, "WIN", [])
	check(f8["next"] == "BOSS_CHOICE" and bool(r3["boss_cleared"]) and int(pr["shard"]) == 0, "코어(PR8-b): E8 승리 → 보스 격파 선택(보상 확정·지급 전)")
	var f8b: Dictionary = rr.choose_settle(pr, r3)
	check(f8b["ok"] and int(pr["shard"]) == 30 and bool(r3["settled"]), "코어: E8 승리 + 정산하고 끝 → 정산 30 (6+3×8)")
	# 8전투 프리뷰 위협(지역 배율은 데이터 그대로)
	check(pv.threat("ash_04", 1)["enemy_hp_pct"] == 100 and int(pv.threat("ash_04", 4)["region_hp_pct"]) == 130, "코어: E8 위협 — 지역 HP 배율 130 · 숨은 보정 없음")
	var t4: int = int(pv.threat("frost_04", 4)["total_hp"])
	var t8: int = int(pv.threat("ash_04", 4)["total_hp"])
	check(t8 >= t4 and int(pv.threat("ash_04", 4)["region_damage_pct"]) > int(pv.threat("frost_04", 4)["region_damage_pct"]), "코어: 최종 보스 E8 위협(총 HP·피해 배율)이 중간 보스 E4 이상 (%d ≥ %d)" % [t8, t4])


func _t_race_static() -> void:
	check(UnitView.RACE_SPRITES.size() == 4, "종족 도트: RACE_SPRITES 4종")
	for r in RACE_PNG.keys():
		var path: String = UnitView.race_sprite_path_for(r)
		check(path == RACE_PNG[r], "종족 도트: race_sprite_path_for(%s) == %s" % [r, RACE_PNG[r]])
		check(ResourceLoader.exists(path) and FileAccess.file_exists(path + ".import"), "종족 도트: %s 존재 · .import" % path)
		var t: Texture2D = UnitView.load_sprite(path)
		check(t != null and t.get_width() == 256 and t.get_height() == 256, "종족 도트: %s 로드 256×256" % path)
	check(UnitView.race_sprite_path_for("nope") == "" and UnitView.race_sprite_path_for("") == "", "종족 도트: 모르는 종족은 빈 경로")
	check(UnitView.CLASS_SPRITES == {"W": "warrior.png", "M": "mage.png", "R": "ranger.png", "H": "healer.png"}, "직업 도트: CLASS_SPRITES W/M/R/H 무수정")
	check(UnitView.sprite_path_for(false, "W", "x", "") == WARRIOR_PNG and UnitView.sprite_path_for(false, "H", "x", "") == "res://assets/sprites/healer.png", "직업 도트: sprite_path_for 무수정")
	for bg in [BG_TITLE, BG_FROST, BG_EMBER]:
		var t: Texture2D = UnitView.load_sprite(bg)
		check(t != null and t.get_width() == 1344 and t.get_height() == 756, "배경: %s 로드 1344×756" % bg)
	var cols: Dictionary = UnitView.CLASS_BADGE_COLORS
	check(cols.size() == 4 and cols["W"] != cols["M"] and cols["M"] != cols["R"] and cols["R"] != cols["H"], "직업 배지: 직업별 색 4종")


# ───────────────────────── 2. 타이틀 ─────────────────────────

func _t_title() -> void:
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	var b = _make_board(audio)
	await process_frame
	check(b.screen == "LOBBY" and b.title_button != null and b.title_button.visible, "타이틀: setup() 은 여전히 LOBBY 로 끝남 + `타이틀로` 보임")
	var profile_before: Dictionary = b.profile.duplicate(true)
	b.message = "남은 안내"
	b.show_title()
	await process_frame
	check(b.screen == "TITLE", "타이틀: show_title() → screen == TITLE")
	check(bg_path(b) == BG_TITLE, "타이틀: 배경 title_bg.png (%s)" % bg_path(b))
	check(b._dim.color.a >= 0.0 and b._dim.color.a <= 0.20, "타이틀: 어두운 층 알파 0~0.20 (%.2f)" % b._dim.color.a)
	check(b.message == "" and b.profile == profile_before, "타이틀: message 비움 · profile 불변")
	check(texts_have(b, "오프클래스") and b.all_texts().has("오프클래스"), "타이틀: 로고 글자 `오프클래스`")
	check(b.title_logo != null and b.title_logo.get_theme_font_size("font_size") >= 72 and b.title_logo.get_theme_font_size("font_size") <= 96, "타이틀: 로고 72~96pt (%d)" % b.title_logo.get_theme_font_size("font_size"))
	var lr: Rect2 = _wr(b.title_logo)
	check(lr.position.y >= 100.0 and lr.end.y <= 320.0 and absf((lr.position.x + lr.size.x * 0.5) - 640.0) < 1.0, "타이틀: 로고는 상단~중앙(y 100~320) 가운데 정렬 (%s)" % str(lr))
	check(b.title_logo.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and b.title_logo.get_theme_constant("outline_size") > 0 and b.title_logo.get_theme_constant("shadow_offset_x") > 0, "타이틀: 로고 가운데 정렬 + 어두운 테두리·그림자")
	var sb = b.find_button("게임 시작")
	check(sb != null and sb == b.start_game_button, "타이틀: `게임 시작` 버튼 존재")
	var sr: Rect2 = sb.get_global_rect()
	check(sr.size.x >= 300.0 and sr.size.y >= 60.0 and sr.position.y >= lr.end.y and absf((sr.position.x + sr.size.x * 0.5) - 640.0) < 1.0, "타이틀: `게임 시작` 가운데 정렬 · 로고 아래 (%s)" % str(sr))
	check(sb.get_theme_font_size("font_size") >= 24 and sb.get_theme_stylebox("normal") is StyleBoxFlat, "타이틀: `게임 시작` 게임 UI 테마 버튼(26pt)")
	# 상단 바: 소리 버튼만
	check(b._sound_button.visible and b.find_button("소리 ON") != null, "타이틀: `소리 ON` 보임")
	for k in b._speed_buttons.keys():
		check(not b._speed_buttons[k].visible, "타이틀: 배속 %d× 숨김" % int(k))
	check(b.find_button("1막 클래식") == null and b.find_button("2막 체험") == null and b.find_button("타이틀로") == null, "타이틀: `1막 클래식`·`2막 체험`·`타이틀로` 숨김")
	check(not b._title_lbl.visible and not b._progress_lbl.visible and not b._shard_lbl.visible, "타이틀: 상단 제목·진행·조각 라벨 숨김")
	check(not b.all_texts().has(d["ui_text"]["run_title"]) and not texts_have(b, "서리 조각"), "타이틀: 화면 글자는 로고·버튼·소리뿐")
	var snd: Rect2 = b._sound_button.get_global_rect()
	check(snd.position.x >= 1100.0 and snd.position.y < 60.0 and snd.end.x <= 1280.0, "타이틀: 소리 버튼 우측 상단 (%s)" % str(snd))
	check(not snd.intersects(lr) and not snd.intersects(sr), "타이틀: 소리 버튼이 로고·시작 버튼과 겹치지 않음")
	buttons_in_bounds(b, "타이틀")
	no_forbidden(b, "타이틀")
	# 소리 토글
	b._sound_button.pressed.emit()
	check(audio.is_muted() and b.find_button("소리 OFF") != null and b.find_button("소리 ON") == null, "타이틀: 소리 버튼 → `소리 OFF`")
	b._sound_button.pressed.emit()
	check(not audio.is_muted() and b.find_button("소리 ON") != null, "타이틀: 다시 누르면 `소리 ON`")
	# PR8-c: 게임 시작 → 노드 로비 건너뛰고 바로 시작 후보 3장 + 서리 고개 배경 + 상단 바 복귀
	sb.pressed.emit()
	await process_frame
	check(b.screen == "DRAFT" and b.run != null and b.cand_buttons.size() == 3 and b.cand_tips.size() == 3, "타이틀(PR8-c): `게임 시작` → 로비 건너뛰고 시작 후보 3장")
	check(bg_path(b) == BG_FROST, "후보: 배경 frost_pass_bg.png")
	check(b._dim.color.a > 0.5 and b._title_lbl.visible and b._progress_lbl.visible and b._shard_lbl.visible, "후보: 어두운 층 0.62 복귀 · 상단 라벨 복귀")
	check(b.find_button("1막 클래식") == null and b.find_button("2막 체험") == null and b.find_button("새 원정 시작") == null, "후보(PR8-c): 숨긴 로비 버튼 보이지 않음")
	check(not b.title_button.visible and b.find_button("타이틀로") == null, "시작 후보: `타이틀로` 숨김")
	# 로비·노드 코드는 삭제하지 않고 보존 — 플레이 길에서는 우회되지만 직접 호출로 기존 화면 확인
	b.show_lobby()
	await process_frame
	check(b.screen == "LOBBY" and b.find_button("1막 클래식") != null and b.find_button("2막 체험") != null and b.find_button("새 원정 시작") != null, "숨긴 로비 코드 보존: `show_lobby()` 로 기존 노드 화면 그대로")
	check(b._bar_panel.get_theme_stylebox("panel") is StyleBoxFlat, "로비: 상단 바 판 복귀")
	var tb = b.find_button("타이틀로")
	check(tb != null and tb == b.title_button and tb.visible, "로비: `타이틀로` 버튼 보임")
	var tr: Rect2 = tb.get_global_rect()
	check(tr.size.x >= 90.0 and tr.size.y >= 30.0 and tr.end.y <= 60.0, "로비: `타이틀로` 작은 버튼 (%s)" % str(tr))
	for other in [b.classic_button, b.preview_button, b._sound_button, b._title_lbl]:
		check(not tr.intersects(_wr(other)), "로비: `타이틀로` 가 %s 와 겹치지 않음" % str(other.name))
	check(not tr.intersects(_wr(b._progress_lbl)) or b._progress_lbl.text == "", "로비: 진행 라벨이 비어 있어 `타이틀로` 와 글자가 겹치지 않음")
	buttons_in_bounds(b, "로비(타이틀로)")
	b.start_game_button = null
	tb.pressed.emit()
	await process_frame
	check(b.screen == "TITLE" and bg_path(b) == BG_TITLE and b.find_button("게임 시작") != null, "로비: `타이틀로` → TITLE")
	# 런이 있어도 타이틀은 run 을 건드리지 않는다 · `게임 시작` 은 진행 중 원정을 이어서
	var run_ref = b.run
	var serial_before: int = int(b.profile["next_run_serial"])
	b.show_title()
	check(b.screen == "TITLE" and b.run == run_ref and b.run["roster"].size() == 0, "타이틀: 진행 중 런(run)도 건드리지 않음")
	b.find_button("게임 시작").pressed.emit()
	check(b.screen == "DRAFT" and b.run == run_ref and int(b.profile["next_run_serial"]) == serial_before, "타이틀(PR8-c): `게임 시작` → 진행 중 원정 이어서(새 런 안 만듦)")
	# 다른 화면에서는 `타이틀로` 가 안 보인다
	b.cand_buttons[b.cand_buttons.keys()[0]]["button"].pressed.emit()
	b.confirm_start()
	check(b.screen == "PREP" and not b.title_button.visible and b.find_button("타이틀로") == null, "준비: `타이틀로` 숨김")
	b.start_battle()
	check(b.screen == "BATTLE" and not b.title_button.visible, "전투: `타이틀로` 숨김")
	b._finish_battle("WIN")
	check(b.screen == "RESULT" and not b.title_button.visible, "결과: `타이틀로` 숨김")
	b.apply_result()
	check(b.screen == "REWARD" and not b.title_button.visible, "보상: `타이틀로` 숨김")
	b.queue_free()
	audio.queue_free()
	_cleanup()


func _t_main_entry() -> void:
	var packed: PackedScene = load("res://scenes/Main.tscn")
	check(packed != null, "첫 진입: Main.tscn 로드")
	var main: Control = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	check(DisplayServer.get_name() == "headless" and main._p2run == null and not main._p2run_active and main._phase == "PREP", "첫 진입: 헤드리스는 자동 오픈 없음 · 1막 준비 화면이 첫 화면")
	main.open_phase2_run(P_PATH, R_PATH, true)
	await process_frame
	check(main._p2run != null and main._p2run_active and main._p2run.screen == "TITLE", "첫 진입: open_phase2_run(P, R, true) → TITLE")
	check(bg_path(main._p2run) == BG_TITLE and main._p2run.find_button("게임 시작") != null, "첫 진입: 타이틀 배경 · `게임 시작`")
	main._p2run.start_game_button.pressed.emit()
	check(main._p2run.screen == "DRAFT" and main._p2run.cand_buttons.size() == 3, "첫 진입(PR8-c): `게임 시작` → 로비 건너뛰고 시작 후보 3장")
	main.close_phase2_run()
	await process_frame
	check(main._p2run == null and not main._p2run_active and main._phase == "PREP", "첫 진입: 닫으면 1막 화면")
	main.open_phase2_run(P_PATH2, R_PATH2)
	await process_frame
	check(main._p2run != null and main._p2run.screen == "LOBBY", "기존 계약: open_phase2_run(P, R) 2인자 → LOBBY")
	main.close_phase2_run()
	main.open_phase2_run(P_PATH2, R_PATH2, false)
	await process_frame
	check(main._p2run != null and main._p2run.screen == "LOBBY", "기존 계약: start_at_title=false → LOBBY")
	main._p2run.classic_button.pressed.emit()
	await process_frame
	check(main._p2run == null and main._phase == "PREP", "1막 클래식 버튼: 그대로 1막 복귀")
	var src: String = FileAccess.get_file_as_string("res://scripts/ui/battle_board.gd")
	check(src.find('open_phase2_run("", "", true)') >= 0, "첫 진입: 비헤드리스 _ready 는 open_phase2_run(\"\", \"\", true)")
	main.queue_free()
	_cleanup()


# ───────────────────────── 3. 8전투 완주 · 배경 전환 ─────────────────────────

func _boot_run(b, seed_in: int) -> void:
	b.start_new_run(seed_in)
	while b.screen == "DRAFT":
		b.cand_buttons[b.cand_buttons.keys()[0]]["button"].pressed.emit()
		b.confirm_start()


## 여관 한 번: 첫 대원이 전리품 흡수 → 영입 가능하면 영입, 아니면 첫 대원 혼자 단련.
func _reward_step(b) -> void:
	if b.screen != "REWARD":
		return
	var eid: String = str(b.run["roster"][0]["entity_id"])
	b.claim(eid, "replace")
	_pick_step(b, eid)


func _pick_step(b, eid: String) -> void:
	if not b.recruit_buttons.is_empty() and rr.can_recruit_now(b.run)["ok"]:
		b.pick_recruit(b.recruit_buttons.keys()[0])
	else:
		b.train(eid)


func _progress_text(b, region: String, e: int) -> String:
	return "%s · %d전투 / 8" % [region, e]


func _t_flow_eight() -> void:
	var b = _make_board(null)
	await process_frame
	b.show_title()
	b.find_button("게임 시작").pressed.emit()
	_boot_run(b, 42)
	check(b.screen == "PREP", "8전투: 시작 후보 → 준비")
	var results: Array = []
	var regions: Array = ["서리 고개", "서리 고개", "서리 고개", "서리 고개", "잿불 숲", "잿불 숲", "잿불 숲", "잿불 숲"]
	for e in range(1, 9):
		var region: String = regions[e - 1]
		var want_bg: String = BG_FROST if e <= 4 else BG_EMBER
		check(b.screen == "PREP" and int(b.run["e"]) == e, "E%d: 준비 화면" % e)
		check(texts_have(b, _progress_text(b, region, e)) and b._progress_lbl.text == _progress_text(b, region, e), "E%d: 진행 라벨 `%s`" % [e, _progress_text(b, region, e)])
		check(bg_path(b) == want_bg, "E%d: 준비 배경 %s (%s)" % [e, want_bg.get_file(), bg_path(b).get_file()])
		check(rr.region_label_for(b.run) == region and str(b.run["slots"].size()) == "6", "E%d: region_label_for == %s" % [e, region])
		if e == 5:
			check(texts_have(b, "잿불 숲") and not texts_have(b, "잿빛"), "E5: 잿불 숲 라벨(잿빛 갱도 문구 없음)")
		buttons_in_bounds(b, "E%d 준비" % e)
		no_forbidden(b, "E%d 준비" % e)
		if not rr.all_placed(b.run):
			b.auto_place()
		b.start_battle()
		check(b.screen == "BATTLE" and bg_path(b) == want_bg and b._progress_lbl.text == _progress_text(b, region, e), "E%d: 전투 배경·라벨 일치" % e)
		b._finish_battle("WIN")
		check(b.screen == "RESULT" and bg_path(b) == want_bg, "E%d: 결과 배경 유지" % e)
		var last: bool = e == 8
		check(b.result_button.visible and b.result_button.text == ("보상 확정" if last else "보상 받기"), "E%d: 결과 버튼 `%s`" % [e, "보상 확정" if last else "보상 받기"])
		b.apply_result()
		results.append("WIN")
		if last:
			check(b.screen == "BOSS_CHOICE" and b.boss_settle_button != null and b.boss_deeper_button != null, "E8 승리 → [정산하고 끝] vs [한 층 더] (PR8-b)")
			b.choose_boss_settle()
			check(b.screen == "SETTLE" and bool(b.run["settled"]) and str(b.run["phase"]) == "END", "E8 승리 → 정산하고 끝 → 정산(SETTLE)")
			break
		check(b.screen == "REWARD" and int(b.run["e"]) == e, "E%d 승리 → 여관(REWARD) · 아직 e=%d" % [e, e])
		# 여관: 서리 고개(E1~E4) / 잿불 숲(E5~E7) 분위기 + 같은 진행 라벨
		check(bg_path(b) == want_bg, "E%d 여관: 배경 %s (%s)" % [e, want_bg.get_file(), bg_path(b).get_file()])
		check(b._progress_lbl.text == _progress_text(b, region, e), "E%d 여관: 진행 라벨 `%s`" % [e, _progress_text(b, region, e)])
		if e >= 5:
			check(texts_have(b, "잿불 숲"), "E%d 여관: `잿불 숲` 라벨" % e)
		buttons_in_bounds(b, "E%d 여관" % e)
		no_forbidden(b, "E%d 여관" % e)
		var eid: String = str(b.run["roster"][0]["entity_id"])
		b.claim(eid, "replace")
		check(b.screen == "REWARD" and str(b.run["reward_step"]) == "RECRUIT_OR_TRAIN" and bg_path(b) == want_bg, "E%d 여관: 전리품 후에도 같은 배경" % e)
		_pick_step(b, eid)
		check(b.screen == "PREP" and int(b.run["e"]) == e + 1, "E%d 보상 후 → E%d 준비" % [e, e + 1])
	check(results.size() == 8 and int(b.run["cleared_count"]) == 8 and int(b.profile["shard"]) == 30, "8전투 완주: 클리어 8 · 서리 조각 30 (6+3×8)")
	check(b.screen == "SETTLE" and bg_path(b) == BG_FROST and b._progress_lbl.text == "", "정산: 배경 서리 고개 · 진행 라벨 없음")
	check(texts_have(b, "클리어 8전투") and texts_have(b, "기본 6 + 클리어 8×3 = 30"), "정산 화면: 클리어 8전투 · 6 + 8×3 = 30")
	buttons_in_bounds(b, "정산")
	b.lobby_button.pressed.emit()
	check(b.screen == "TITLE" and bg_path(b) == BG_TITLE and int(b.profile["shard"]) == 30, "정산(PR8-c): `타이틀로` → 타이틀(로비 건너뜀) · 조각 30 유지")
	b.queue_free()
	_cleanup()


func _t_loss_path() -> void:
	var b = _make_board(null)
	await process_frame
	_boot_run(b, 43)
	# E1~E4 승리 → E5 에서 패배 → 정산 보기
	for _e in range(1, 5):
		b.auto_place()
		b.start_battle()
		b._finish_battle("WIN")
		b.apply_result()
		_reward_step(b)
	check(b.screen == "PREP" and int(b.run["e"]) == 5 and bg_path(b) == BG_EMBER, "패배 경로: E5 준비 = 잿불 숲 배경")
	b.auto_place()
	b.start_battle()
	check(bg_path(b) == BG_EMBER, "패배 경로: E5 전투 = 잿불 숲 배경")
	b._finish_battle("LOSS")
	check(b.screen == "RESULT" and b.result_button.text == "정산 보기", "패배 경로: 도중 LOSS → `정산 보기`")
	b.result_button.pressed.emit()
	check(b.screen == "SETTLE" and bool(b.run["settled"]) and int(b.run["cleared_count"]) == 4, "패배 경로: SETTLE · 클리어 4")
	check(int(b.profile["shard"]) == 3 + 3 * 4 and texts_have(b, "기본 3 + 클리어 4×3 = 15"), "패배 경로: 3 + 3×4 = 15 조각")
	check(bg_path(b) == BG_FROST, "패배 경로: 정산은 서리 고개 배경")
	buttons_in_bounds(b, "패배 정산")
	b.queue_free()
	_cleanup()


# ───────────────────────── 4. 종족 도트 · 배지 UI ─────────────────────────

func _t_sprites_ui() -> void:
	var b = _make_board(null)
	await process_frame
	var p: Dictionary = rr.new_profile()
	var run: Dictionary = rr.start_run(p, 44)["run"]
	while str(run["phase"]) == "START_DRAFT":
		rr.choose_start(run, str(run["pending_candidates"][0]["entity_id"]))
	var gob: Dictionary = unit("a_gw", "goblin", "W", "impulsive", "sword")
	var elf: Dictionary = unit("a_em", "elf", "M", "cautious", "staff")
	var dwa: Dictionary = unit("a_dr", "dwarf", "R", "coward", "bow")
	var hum: Dictionary = unit("a_hh", "human", "H", "empath", "staff")
	run["roster"] = [gob, elf, dwa, hum]
	run["slots"] = {"F1": null, "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}
	rr.place(run, "a_gw", "F1")
	rr.place(run, "a_dr", "F2")
	rr.place(run, "a_em", "B1")
	rr.place(run, "a_hh", "B2")
	run["e"] = 5
	run["phase"] = "PREPARE"
	b.profile = p
	b.run = run
	b.show_prep()
	var want: Dictionary = {"a_gw": [RACE_PNG["goblin"], "전", "검"], "a_em": [RACE_PNG["elf"], "마", "지"], "a_dr": [RACE_PNG["dwarf"], "정", "활"], "a_hh": [RACE_PNG["human"], "힐", "지"]}
	check(bg_path(b) == BG_EMBER, "스프라이트(준비): E5 배경 잿불 숲")
	for eid in want.keys():
		var v = b.views[eid]
		check(v.sprite_path() == want[eid][0], "준비 타일 %s: 종족 도트 %s (%s)" % [eid, want[eid][0].get_file(), v.sprite_path().get_file()])
		check(v.class_badge_value() == want[eid][1] and v.weapon_badge_value() == want[eid][2] and not v._class_badge.visible and not v._weapon_badge.visible, "준비 타일 %s(PR8-b 대청소): 배지 값 `%s`/`%s` 유지 · 화면에는 숨김 (%s/%s)" % [eid, want[eid][1], want[eid][2], v.class_badge_text(), v.weapon_badge_text()])
	check(b.views["a_gw"].sprite_path() != WARRIOR_PNG, "준비 타일: 고블린 전사는 warrior.png(수염 아저씨)가 아님")
	check(b.views["a_hh"].class_badge_value() == "힐" and b.views["a_em"].class_badge_value() != b.views["a_dr"].class_badge_value(), "준비 타일: 직업 배지 값이 직업마다 다름")
	# 타일 안에서 직업/장비 배지가 다른 요소와 겹치지 않음(로컬 좌표)
	var uv = b.views["a_gw"]
	var cb: Rect2 = Rect2(uv._class_badge.position, uv._class_badge.size)
	var wb: Rect2 = Rect2(uv._weapon_badge.position, uv._weapon_badge.size)
	var hp: Rect2 = Rect2(uv._hp_bar.position, uv._hp_bar.size)
	var nm: Rect2 = Rect2(uv._name_label.position, uv._name_label.size)
	var so: Rect2 = Rect2(uv._solo_label.position, uv._solo_label.size)
	var sh: Rect2 = Rect2(uv._shield_label.position, uv._shield_label.size)
	var tile: Rect2 = Rect2(Vector2.ZERO, Vector2(UnitView.TILE_W, UnitView.TILE_H))
	check(tile.encloses(cb) and tile.encloses(wb), "타일: 직업·장비 배지가 타일 안")
	check(not cb.intersects(wb) and not cb.intersects(hp) and not cb.intersects(nm) and not cb.intersects(so) and not cb.intersects(sh), "타일: 직업 배지가 장비 배지·HP 바·이름·상태 문구·보호막과 겹치지 않음")
	check(not wb.intersects(hp) and not wb.intersects(so), "타일: 장비 배지는 기존 자리 그대로(HP 바·상태 문구와 겹치지 않음)")
	b.start_battle()
	check(b.screen == "BATTLE" and bg_path(b) == BG_EMBER, "스프라이트(전투): E5 전투 배경 잿불 숲")
	for eid in want.keys():
		var v2 = b.views[eid]
		check(v2.sprite_path() == want[eid][0] and v2.class_badge_value() == want[eid][1] and v2.weapon_badge_value() == want[eid][2] and not v2._class_badge.visible and not v2._weapon_badge.visible, "전투 타일 %s(대청소): 종족 도트 + 배지 값 · 이름/배지는 숨김" % eid)
	for k in b.views.keys():
		if str(k).begins_with("e_"):
			check(b.views[k].class_badge_text() == "" and b.views[k].sprite_path().find("enemy_") >= 0, "전투 타일 %s: 적은 직업 배지 없음 · 적 스프라이트 그대로" % k)
	# 드래프트 카드 (PR8: 무기의 기본 역할 도트 · 역할/장비 배지)
	var run2: Dictionary = rr.start_run(rr.new_profile(), 45)["run"]
	var cands: Array = run2["pending_candidates"]
	var kinds: Array = [["warrior", "sword"], ["mage", "staff"], ["archer", "bow"]]
	for i in range(3):
		cands[i]["class_id"] = kinds[i][0]
		cands[i]["gear"]["weapon_id"] = kinds[i][1]
	b.profile = rr.new_profile()
	b.run = run2
	b.show_draft()
	check(bg_path(b) == BG_FROST, "스프라이트(드래프트): 서리 고개 배경")
	for i in range(3):
		var card: Panel = b.cand_buttons[str(cands[i]["entity_id"])]["panel"]
		check(_uses(card, UnitView.role_sprite_path_for(kinds[i][0])), "드래프트 카드(%s %s): 역할 도트 %s" % [kinds[i][0], kinds[i][1], UnitView.role_sprite_path_for(kinds[i][0]).get_file()])
		if i > 0:
			check(not _uses(card, WARRIOR_PNG), "드래프트 카드(%s): 전사 도트 아님" % kinds[i][0])
		# PR8-c: 시작 후보 카드는 이름·외형·소질·성향만 — 역할/장비 배지 없음
		check(_find_named(card, "ClassBadge") == null and _find_named(card, "WeaponBadge") == null, "드래프트 카드(%s): 직업·무기 배지 숨김(노드 없음)" % kinds[i][0])
		var nm_l = _find_named(card, "CandName")
		var tl_l = _find_named(card, "TalentLabel")
		var pl_l = _find_named(card, "PersLabel")
		check(nm_l is Label and (nm_l as Label).text == str(cands[i]["name"]) and tl_l is Label and (tl_l as Label).text.find("소질 ") == 0 and pl_l is Label and (pl_l as Label).text.find("성향 ") == 0, "드래프트 카드(%s): 랜덤 이름·소질·성향만" % kinds[i][0])
	buttons_in_bounds(b, "드래프트(역할)")
	# 여관 후보 카드(잿불 숲 분위기)
	var prw: Dictionary = rr.new_profile()
	var rw: Dictionary = rr.start_run(prw, 46)["run"]
	while str(rw["phase"]) == "START_DRAFT":
		rr.choose_start(rw, str(rw["pending_candidates"][0]["entity_id"]))
	rw["e"] = 5
	rw["cleared_count"] = 4
	rr.auto_place(rw)
	rr.begin_battle(rw)
	rr.finish_battle(prw, rw, "WIN", [])
	rr.sell_loot(rw)
	var rc: Array = rw["pending_candidates"]
	var rk: Array = [["warrior", "sword"], ["mage", "staff"], ["archer", "bow"]]
	for i in range(3):
		rc[i]["class_id"] = rk[i][0]
		rc[i]["gear"]["weapon_id"] = rk[i][1]
	b.profile = prw
	b.run = rw
	b.show_reward()
	check(bg_path(b) == BG_EMBER and b._progress_lbl.text == "잿불 숲 · 5전투 / 8", "스프라이트(여관): E5 여관 = 잿불 숲 배경 · `잿불 숲 · 5전투 / 8`")
	var shop_n: int = 0
	for c in b._content.get_children():
		if c is Panel and b.recruit_buttons.values().has(_first_button(c)):
			var idx: int = b.recruit_buttons.values().find(_first_button(c))
			var cid: String = str(b.recruit_buttons.keys()[idx])
			var cand: Dictionary = {}
			for u in rc:
				if str(u["entity_id"]) == cid:
					cand = u
			var rid: String = str(cand["class_id"])
			if UnitView.ROLE_SPRITES.has(rid):
				shop_n += 1
				check(_uses(c, UnitView.role_sprite_path_for(rid)), "여관 후보 카드(%s %s): 역할 도트 %s" % [rid, str(cand["gear"]["weapon_id"]), UnitView.role_sprite_path_for(rid).get_file()])
				if rid != "warrior":
					check(not _uses(c, WARRIOR_PNG), "여관 후보 카드(%s): 전사 도트 아님" % rid)
				var cbs: Control = _find_named(c, "ClassBadge")
				var wbs: Control = _find_named(c, "WeaponBadge")
				check(cbs != null and wbs != null and _label_text(cbs) == b._class_icon(str(cand["class_id"])) and _label_text(wbs) == b._weapon_icon(str(cand["gear"]["weapon_id"])), "여관 후보 카드(%s): 역할·장비 배지 글자" % rid)
				var clash2: Array = []
				for l in _labels_of(c, [cbs, wbs]):
					if _wr(cbs).intersects(_wr(l)) or _wr(wbs).intersects(_wr(l)):
						clash2.append(l.text)
				check(clash2.is_empty() and not _wr(cbs).intersects(_wr(wbs)), "여관 후보 카드(%s): 배지가 글자·서로와 겹치지 않음 %s" % [rid, str(clash2)])
				var rb: Button = _first_button(c)
				check(not _wr(cbs).intersects(rb.get_global_rect()) and not _wr(wbs).intersects(rb.get_global_rect()), "여관 후보 카드(%s): 배지가 `영입` 버튼과 겹치지 않음" % rid)
	check(shop_n >= 3, "여관 후보 카드: 역할 도트 카드 %d장 확인" % shop_n)
	buttons_in_bounds(b, "여관(역할)")
	no_forbidden(b, "여관(역할)")
	# 종족 도트가 없는 종족 id 는 직업 도트로 폴백(방어)
	var odd: Dictionary = unit("a_odd", "unknown", "H", "empath", "staff")
	check(b._ally_sprite_path(odd) == "res://assets/sprites/healer.png", "폴백: 모르는 종족은 직업 도트(healer.png)")
	b.queue_free()
	_cleanup()


func _first_button(n: Node) -> Button:
	for c in n.get_children():
		if c is Button and (c as Button).text == "영입":
			return c
	return null


func _labels_of(n: Node, skip: Array) -> Array:
	var out: Array = []
	for c in n.get_children():
		if skip.has(c):
			continue
		if c is Label:
			out.append(c)
		else:
			out.append_array(_labels_of(c, skip))
	return out


func _label_text(badge: Node) -> String:
	for c in badge.get_children():
		if c is Label:
			return (c as Label).text
	return ""


# ───────────────────────── 5. 실제 전투 재생(잿불 숲) ─────────────────────────

func _t_real_playback() -> void:
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	var b = _make_board(audio)
	await process_frame
	var p: Dictionary = rr.new_profile()
	var run: Dictionary = rr.start_run(p, 47)["run"]
	while str(run["phase"]) == "START_DRAFT":
		rr.choose_start(run, str(run["pending_candidates"][0]["entity_id"]))
	var units: Array = [unit("a_1", "goblin", "W", "impulsive", "sword", 6), unit("a_2", "elf", "M", "cautious", "staff", 6),
		unit("a_3", "dwarf", "R", "coward", "bow", 6), unit("a_4", "human", "H", "empath", "staff", 6)]
	run["roster"] = units
	run["slots"] = {"F1": null, "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}
	rr.place(run, "a_1", "F1")
	rr.place(run, "a_3", "F2")
	rr.place(run, "a_2", "B1")
	rr.place(run, "a_4", "B2")
	run["e"] = 8
	run["cleared_count"] = 7
	run["phase"] = "PREPARE"
	b.profile = p
	b.run = run
	b.show_prep()
	check(b._progress_lbl.text == "잿불 숲 · 8전투 / 8" and bg_path(b) == BG_EMBER, "재생: E8 준비 `잿불 숲 · 8전투 / 8` · 잿불 숲 배경")
	check(texts_have(b, "총 HP") and b.views.size() >= 4 + 2, "재생: E8 위협·아군 4 + 적 2 타일")
	b.start_battle()
	var ticks: int = 0
	while b.screen == "BATTLE" and ticks < 4000:
		b.advance_ticks(10)
		ticks += 10
		await process_frame
	check(b.screen == "RESULT" and ticks > 0, "재생: E8 전투가 결과까지 재생됨 (%s · 틱 ~%d)" % [b.outcome, ticks])
	check(bg_path(b) == BG_EMBER and b.result_button.text == "보상 확정", "재생: 결과 화면도 잿불 숲 · `보상 확정`")
	b.result_button.pressed.emit()
	check(b.screen == "BOSS_CHOICE" and b.boss_settle_button != null, "재생: `보상 확정` → [정산하고 끝] vs [한 층 더]")
	b.choose_boss_settle()
	check(b.screen == "SETTLE" and bool(b.run["settled"]), "재생: `정산하고 끝` → SETTLE")
	b.lobby_button.pressed.emit()
	b.queue_free()
	audio.queue_free()
	_cleanup()


# ───────────────────────── 6. E1 0노드 안전 ─────────────────────────

func _t_e1_all() -> void:
	var pool: Array = rr.build_pool()
	check(pool.size() == 96, "E1(PR8): 후보 풀 소질 4 × 활성 6성향 × 무기 4 = 96 (%d)" % pool.size())
	var wins: int = 0
	for t in pool:
		var u: Dictionary = rr.make_unit("a_1", t)
		var pl: Dictionary = pv.auto_place_beginner([u], {}, "")
		var slot: String = ""
		for sid in pl["placement"].keys():
			slot = sid
		var r = Runner.new(d)
		var def: Dictionary = {"entity_id": "a_1", "talent_id": u["talent_id"], "class_id": u["class_id"], "personality_id": u["personality_id"], "k": 0, "slot": slot, "gear": u["gear"], "accessory_id": ""}
		r.setup([def], "frost_01", 1, 7, {})
		r.run_to_end()
		if r.result == "WIN":
			wins += 1
	check(wins == 96, "E1(PR8): 0노드 · 초보 배치 · 실전투 96/96 승리 (%d) — 8전투 확장 후에도 불변" % wins)
