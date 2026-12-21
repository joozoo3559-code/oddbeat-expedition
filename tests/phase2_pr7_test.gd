extends SceneTree
## 《오프클래스》 Phase 2 PR7 — 던파(벨트스크롤)식 바닥 띠 재배치 · 발바닥 기준점 + 타원 그림자(PIN) · Y-Sort · HP 숫자 잘림 수정 (헤드리스)
##
## 실행:
##   godot --headless --path . --script res://tests/phase2_pr7_test.gd
##
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` 목록 + exit code 1)
## UI·연출만 바꾼다 — 규칙·RNG·판정·Phase 1 파일은 건드리지 않는다(결정론 검사 포함).

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")
const AudioMgr = preload("res://scripts/ui/audio_manager.gd")

const P_PATH: String = "user://test_p7_profile.json"
const R_PATH: String = "user://test_p7_run.json"
const P_PATH2: String = "user://test_p7_profile_b.json"
const R_PATH2: String = "user://test_p7_run_b.json"
const INACTIVE: Array = ["fearless", "giver", "optimist", "pessimist"]

const BOTTOM_BAR_Y: float = 638.0        # 하단 바 패널 윗선(show_prep 의 _bar(_content, Vector2(0, 638), ...))
const LINE_LAYER_Z: int = 40             # _line_layer.z_index (보드 상수와 같은 값 — 바꾸면 여기서 잡는다)
const FX_LAYER_Z: int = 50               # _fx_layer.z_index
const FONT_LINE_RATIO: float = 1.45      # NotoSansKR hhea (1160+288)/1000 = 1.448 — 글자 한 줄 높이 배수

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
	_t_constants_and_assets()
	await _t_classic_unitview()
	await _t_ground_band()
	await _t_ground_band_both_regions()
	await _t_foot_anchor_and_shadow()
	await _t_hp_label_layout()
	await _t_y_sort()
	await _t_shadow_pinned_on_motion()
	await _t_determinism_and_flow()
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


## 아군 4명: 같은 열(F 3줄) + 다른 열(B 1줄) — Y-Sort 가 실제로 필요한 배치.
func party_run(seed_in: int = 11) -> Array:
	var pr: Array = started(seed_in)
	var run: Dictionary = pr[1]
	run["roster"] = [unit("a_w", "human", "W", "cautious", "sword"), unit("a_h", "elf", "H", "empath", "staff"),
		unit("a_m", "human", "M", "greedy", "staff"), unit("a_r", "dwarf", "R", "coward", "bow")]
	run["slots"] = {"F1": null, "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}
	rr.place(run, "a_w", "F1")
	rr.place(run, "a_r", "F2")
	rr.place(run, "a_m", "F3")
	rr.place(run, "a_h", "B1")
	return pr


func _marker_run(variant: String) -> Array:
	var pr: Array = started(11)
	var run: Dictionary = pr[1]
	if variant == "green":
		run["roster"] = [unit("a_w", "human", "W", "cautious", "sword"), unit("a_h", "elf", "H", "empath", "staff"),
			unit("a_m", "human", "M", "greedy", "staff"), unit("a_r", "dwarf", "R", "coward", "bow")]
		run["slots"] = {"F1": "a_w", "F2": "a_r", "F3": null, "B1": "a_h", "B2": "a_m", "B3": null}
	else:
		run["roster"] = [unit("a_w", "human", "W", "cautious", "sword"), unit("a_g", "goblin", "M", "impulsive", "staff"),
			unit("a_e", "elf", "H", "empath", "staff"), unit("a_s", "human", "R", "sociopath", "bow")]
		run["slots"] = {"F1": "a_w", "F2": "a_g", "F3": "a_e", "B1": "a_s", "B2": null, "B3": null}
	return [pr[0], run]


func _units_of(b) -> Array:
	var out: Array = []
	for k in b.views.keys():
		out.append(b.views[k])
	return out


func _overlap(a: Rect2, c: Rect2) -> bool:
	return a.intersects(c)


func _bg_path(b) -> String:
	return b._bg.texture.resource_path if b._bg != null and b._bg.texture != null else ""


func _texts(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		out.append_array(_texts(c))
	return out


func _no_forbidden(b, where: String) -> void:
	var bad := ""
	for s in _texts(b):
		if str(s).find("✕") >= 0:
			bad += "[✕ %s]" % s
		for pid in INACTIVE:
			for p in d["personalities"]:
				if p["id"] == pid and str(s).find(str(p["label"])) >= 0:
					bad += "[%s]" % s
	check(bad == "", "UI(%s): 비활성 성향 이름·✕ 없음 %s" % [where, bad])


func _sprite_paths() -> Array:
	var out: Array = []
	for k in UnitView.CLASS_SPRITES.keys():
		out.append(UnitView.SPRITE_DIR + str(UnitView.CLASS_SPRITES[k]))
	for k in UnitView.ENEMY_SPRITES.keys():
		out.append(UnitView.SPRITE_DIR + str(UnitView.ENEMY_SPRITES[k]))
	for k in UnitView.RACE_SPRITES.keys():
		out.append(UnitView.SPRITE_DIR + str(UnitView.RACE_SPRITES[k]))
	out.append(UnitView.SPRITE_DIR + UnitView.SOCIO_RANGER_SPRITE)
	return out


# ───────────────────────── 1. 상수 · 스프라이트 픽셀 대조 ─────────────────────────

func _t_constants_and_assets() -> void:
	check(int(d["schema_version"]) == 2 and str(d["rules_revision"]) == "pr8b_chain_classes_01" and V.validate(d)["ok"], "데이터: schema 2 · rules_revision 유지 · 검증기 통과")
	# 바닥 띠 상수
	check(P2R.GROUND_BAND_TOP == 452.0 and P2R.GROUND_BAND_BOTTOM == BOTTOM_BAR_Y, "상수: 바닥 띠 = [%s, %s] (하단 바 638 윗선)" % [str(P2R.GROUND_BAND_TOP), str(P2R.GROUND_BAND_BOTTOM)])
	check(P2R.ROW_STEP == 70.0 and P2R.FOOT_Y0 == 462.0 and P2R.FIELD_Y0 == P2R.FOOT_Y0 - UnitView.P2_FOOT_Y, "상수: 3줄 발바닥 = FOOT_Y0 462 + ROW_STEP 70 · FIELD_Y0 294 = 462 - P2_FOOT_Y 168")
	check(P2R.FOOT_Y0 - P2R.GROUND_BAND_TOP >= 8.0 and P2R.FOOT_Y0 + P2R.ROW_STEP + P2R.ROW_STEP + (UnitView.P2_HP_BAR_POS.y + UnitView.P2_HP_BAR_H - UnitView.P2_FOOT_Y) <= P2R.GROUND_BAND_BOTTOM + 0.001, "상수: 뒷줄 발바닥 ≥ 띠 시작+8 · 앞줄 HP 바 밑 ≤ 638")
	check(P2R.YSORT_Z_BASE >= 1 and P2R.YSORT_Z_BASE + 6 < P2R.YSORT_LIFT_Z and P2R.YSORT_LIFT_Z < LINE_LAYER_Z and LINE_LAYER_Z < FX_LAYER_Z, "상수: Y-Sort z 밴드(10..) < 돌진 lift 39 < _line_layer 40 < _fx_layer 50")
	# 발바닥·그림자·HP 상수
	check(UnitView.P2_FOOT_X == UnitView.TILE_W * 0.5 and UnitView.P2_FOOT_Y == 168.0, "상수: 발바닥 기준점 = 타일 하단 중앙 (96, 168)")
	check(UnitView.P2_SPRITE_FOOT_U == 0.5 and is_equal_approx(UnitView.P2_SPRITE_FOOT_V, 244.0 / 256.0), "상수: 스프라이트 발바닥 비율 (u 0.5 · v 244/256)")
	check(UnitView.P2_SPRITE_SCALE >= 1.15 and UnitView.P2_SPRITE_SCALE <= 1.20, "상수: 스프라이트 확대 1.16 유지")
	var sh_cy: float = UnitView.P2_SHADOW_CENTER.y
	check(UnitView.P2_SHADOW_CENTER.x == UnitView.P2_FOOT_X and sh_cy - UnitView.P2_FOOT_Y >= 2.0 and sh_cy - UnitView.P2_FOOT_Y <= 8.0, "상수: 그림자 중심 = 발바닥 바로 아래(%.0f + %.0f)" % [UnitView.P2_FOOT_Y, sh_cy - UnitView.P2_FOOT_Y])
	check(UnitView.P2_SHADOW_RADIUS.x >= 45.0 and UnitView.P2_SHADOW_RADIUS.x <= 70.0 and UnitView.P2_SHADOW_RADIUS.y >= 7.0 and UnitView.P2_SHADOW_RADIUS.y <= 15.0 and UnitView.P2_SHADOW_SEGMENTS >= 24 and UnitView.P2_SHADOW_SEGMENTS <= 32, "상수: 타원 그림자 114×20 · 28각")
	var sh_bottom: float = UnitView.P2_SHADOW_CENTER.y + UnitView.P2_SHADOW_RADIUS.y
	check(UnitView.P2_HP_BAR_POS.y >= sh_bottom + 1.0, "상수: HP 바(top %.0f)는 그림자 밑선(%.0f)보다 아래 — 서로 겹치지 않는다" % [UnitView.P2_HP_BAR_POS.y, sh_bottom])
	check(UnitView.P2_HP_BAR_H >= 6.0 and UnitView.P2_HP_BAR_H <= 10.0 and UnitView.P2_HP_BAR_H == 8.0 and UnitView.P2_HP_FONT_SIZE == 10, "상수(PR8-b 대청소): 얇은 HP 바 높이 8 · 숫자 라벨은 평소 숨김(10px 유지)")
	# 실제 스프라이트 PNG 픽셀과 발바닥 비율 대조(256×256 · 불투명 bbox 세로 12..244 · 가로 중심 128)
	var paths: Array = _sprite_paths()
	check(paths.size() == 13, "에셋: 스프라이트 13종(직업 4 · 적 4 · 종족 4 · 소시오패스 1)")
	var bbox_ok: bool = true
	var detail := ""
	for p in paths:
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(str(p)))
		if img == null:
			bbox_ok = false
			detail += "[%s 로드 실패]" % str(p).get_file()
			continue
		if img.get_width() != 256 or img.get_height() != 256:
			bbox_ok = false
			detail += "[%s 크기 %s]" % [str(p).get_file(), str(img.get_size())]
			continue
		var top: int = -1
		var bot: int = -1
		var l: int = 999
		var r: int = -1
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if img.get_pixel(x, y).a8 > 16:
					if top < 0:
						top = y
					bot = y
					if x < l:
						l = x
					if x > r:
						r = x
		var cx: float = float(l + r) * 0.5
		if top < 12 or top > 13 or bot < 242 or bot > 243 or absf(cx - 128.0) > 1.5:
			bbox_ok = false
			detail += "[%s bbox top %d bot %d cx %.1f]" % [str(p).get_file(), top, bot, cx]
	check(bbox_ok, "에셋: 13종 모두 불투명 bbox 세로 12~13..242~243(하단선 244/256 ±1px) · 가로 중심 128±1.5 → 발바닥 비율 상수와 일치 %s" % detail)


# ───────────────────────── 2. 1막 클래식 UnitView 불변 ─────────────────────────

func _t_classic_unitview() -> void:
	var v := UnitView.new()
	root.add_child(v)
	await process_frame
	v.configure({"id": "x", "is_enemy": false, "slot": "F1", "sprite": UnitView.sprite_path_for(false, "W", "cautious", ""), "name": "전사", "weapon_icon": "검", "class_id": "W", "class_icon": "전"})
	check(not v.is_p2_look() and not v.has_ground_shadow() and v.shadow_node() == null, "1막: 기본 configure 는 p2 look 꺼짐 · 그림자 없음")
	check(v._sprite.size == Vector2(184, 160) and v._sprite.position == UnitView.SPRITE_AREA.position and v.sprite_display_rect() == UnitView.SPRITE_AREA, "1막: 스프라이트 184×160 · y 18 그대로")
	check(v._bg.position == Vector2.ZERO and v._bg.size == Vector2(192, 178) and v._select_frame.size == Vector2(192, 178), "1막: 사각 카드·선택 테두리 192×178 전체 그대로")
	check(v._hp_bar.position == Vector2(8, 164) and v._hp_bar.size == Vector2(140, 11) and v._hp_label.position == Vector2(8, 163) and v._hp_label.get_theme_font_size("font_size") == 9, "1막: HP 바 (8,164,140,11) · 라벨 9px 그대로")
	check(v._hp_label.get_theme_color("font_color").get_luminance() < 0.2, "1막: HP 숫자 어두운 글자(#0b0f1a) 그대로")
	check(v._platform.position == Vector2(12, 150) and v._platform.size == Vector2(168, 26), "1막: 발판 (12,150,168,26) 그대로")
	check(v.foot_local() == Vector2(96, 178), "1막: 발바닥 기준점은 기존 스프라이트 영역 하단(96, 178)")
	# p2 look 켰다가 끄면 클래식 값으로 정확히 복원
	v.set_p2_look(true)
	check(v._bg.size == UnitView.P2_PLATE_RECT.size and v._hp_bar.size == Vector2(UnitView.P2_HP_BAR_W, UnitView.P2_HP_BAR_H) and v._hp_label.get_theme_font_size("font_size") == UnitView.P2_HP_FONT_SIZE and v.has_ground_shadow(), "전환: set_p2_look(true) → 발밑 발판·HP 106×18·그림자")
	v.set_p2_look(false)
	check(v._bg.position == Vector2.ZERO and v._bg.size == Vector2(192, 178) and v._hp_bar.position == Vector2(8, 164) and v._hp_bar.size == Vector2(140, 11) and v._hp_label.position == Vector2(8, 163) and v._hp_label.get_theme_font_size("font_size") == 9 and not v.has_ground_shadow(), "전환: set_p2_look(false) → 1막 클래식 값 그대로 복원")
	v.queue_free()
	await process_frame


# ───────────────────────── 3. 바닥 띠 — 6칸 좌표가 화면 하단 지면 띠 안 ─────────────────────────

func _t_ground_band() -> void:
	check(P2R.GROUND_BAND_BOTTOM == 638.0, "참고: 하단 바 y=638 은 show_prep 의 _bar(_content, Vector2(0,638), ...) 와 같다")
	var b = _make_board(null)
	await process_frame
	var pr: Array = party_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	# 6칸 슬롯 좌표(아군 6칸 + 적 6칸)의 발바닥 y 가 띠 안, 줄 순서대로 70px 간격
	var slot_ok: bool = true
	var detail := ""
	var prev_foot: float = -9999.0
	for row in range(3):
		for sid in ["F%d" % (row + 1), "B%d" % (row + 1)]:
			for pos in [b._ally_pos(sid), b._enemy_pos(sid)]:
				var foot_y: float = pos.y + UnitView.P2_FOOT_Y
				if foot_y < P2R.GROUND_BAND_TOP or foot_y > P2R.GROUND_BAND_BOTTOM:
					slot_ok = false
					detail += "[%s 발 %.0f]" % [sid, foot_y]
				if foot_y + (UnitView.P2_HP_BAR_POS.y + UnitView.P2_HP_BAR_H - UnitView.P2_FOOT_Y) > P2R.GROUND_BAND_BOTTOM:
					slot_ok = false
					detail += "[%s HP 바가 하단 바 침범]" % sid
				if row == 0:
					if foot_y < prev_foot + P2R.ROW_STEP - 0.01:
						slot_ok = false
			if row > 0:
				var fy: float = b._ally_pos(sid).y + UnitView.P2_FOOT_Y
				if absf(fy - prev_foot - P2R.ROW_STEP) > 0.01:
					slot_ok = false
					detail += "[%s 간격]" % sid
		prev_foot = b._ally_pos("F%d" % (row + 1)).y + UnitView.P2_FOOT_Y
	check(slot_ok, "바닥 띠: 6칸(아군·적) 발바닥 y = 462/532/602 — 모두 [%s, %s] 안 · HP 바 밑 ≤ 638 · 줄 간격 70 %s" % [str(P2R.GROUND_BAND_TOP), str(P2R.GROUND_BAND_BOTTOM), detail])
	# 화면에 놓인 타일(아군 + 미리보기 적)의 발밖선·그림자·HP 바
	var view_ok: bool = true
	var vdetail := ""
	for v in _units_of(b):
		var foot_y: float = v.position.y + UnitView.P2_FOOT_Y
		if absf(foot_y - float(v.get_meta("ground_y", -1.0)) - UnitView.P2_FOOT_Y) > 0.01:
			view_ok = false
			vdetail += "[%s ground_y]" % v.unit_id
		if foot_y < P2R.GROUND_BAND_TOP or foot_y > P2R.GROUND_BAND_BOTTOM:
			view_ok = false
			vdetail += "[%s 발 %.0f]" % [v.unit_id, foot_y]
		var sh: Rect2 = v.shadow_rect()
		if v.position.y + sh.position.y < P2R.GROUND_BAND_TOP + 3.0 and v.position.y < P2R.FIELD_Y0 + 1.0:
			view_ok = false
			vdetail += "[%s 그림자 윗선 %.0f]" % [v.unit_id, v.position.y + sh.position.y]
		var hp_bottom: float = v.position.y + v._hp_bar.position.y + v._hp_bar.size.y
		if hp_bottom > BOTTOM_BAR_Y:
			view_ok = false
			vdetail += "[%s HP 바 밑 %.0f > 638]" % [v.unit_id, hp_bottom]
	check(view_ok and b.views.size() >= 5, "바닥 띠: 화면 타일 %d개 모두 발바닥이 띠 안 · 그림자 윗선 ≥ 455 · HP 바 밑 ≤ 638 %s" % [b.views.size(), vdetail])
	# 맨 앞줄(3행, 발바닥 602) 유닛의 HP 바 밑까지 하단 바(638) 위
	var front: UnitView = b.views.get("a_m", null)
	check(front != null and b._ground_foot_y(front) == 602.0 and front.position.y + front._hp_bar.position.y + front._hp_bar.size.y == 628.0 and front.position.y + front._hp_bar.position.y + front._hp_bar.size.y <= 638.0, "바닥 띠: 맨 앞줄(발 602) 얇은 HP 바 밑 628 ≤ 638 (하단 바와 10px 여유)")
	# 준비 화면 슬롯 발판(프레임) 6개는 바닥 띠 안에서 서로 겹치지 않는다
	var plates: Array = []
	for sid in b.cell_frames.keys():
		var f: Control = b.cell_frames[sid]
		var c: Control = b.cells[sid]
		plates.append([[sid, Rect2(c.position + f.position, f.size)]])
	var plate_ok: bool = true
	var pd := ""
	for i in range(plates.size()):
		var sid_a: String = str(plates[i][0][0])
		var ra: Rect2 = plates[i][0][1]
		if ra.position.y < P2R.GROUND_BAND_TOP - 40.0 or ra.end.y > BOTTOM_BAR_Y:
			plate_ok = false
			pd += "[%s 띠 밖 %s]" % [sid_a, str(ra)]
		for j in range(i + 1, plates.size()):
			var sid_b: String = str(plates[j][0][0])
			var rb: Rect2 = plates[j][0][1]
			if ra.intersects(rb):
				plate_ok = false
				pd += "[%s·%s 겹침]" % [sid_a, sid_b]
	check(plate_ok, "준비: 슬롯 발판 6개가 겹치지 않고 바닥 띠 안(높이 %.0f) %s" % [UnitView.P2_PLATE_H, pd])
	_no_forbidden(b, "준비")
	b.queue_free()
	await process_frame


func _t_ground_band_both_regions() -> void:
	# 서리 고개(E1) 와 잿불 숲(E5) 모두 같은 바닥 띠·같은 줄 좌표 — 배경만 바뀐다
	var feet_by_region: Dictionary = {}
	var band_ok: bool = true
	var detail := ""
	for e in [1, 5]:
		var b = _make_board(null)
		await process_frame
		var pr: Array = party_run(11)
		var run: Dictionary = pr[1]
		run["e"] = e
		run["phase"] = "PREPARE"
		b.profile = pr[0]
		b.run = run
		b.show_prep()
		await process_frame
		var want_bg: String = "res://assets/bg/frost_pass_bg.png" if e == 1 else "res://assets/bg/ember_forest_bg.png"
		check(_bg_path(b) == want_bg, "지역 E%d: 배경 %s" % [e, want_bg.get_file()])
		var feet: Array = []
		var ally_feet: Array = []
		for v in _units_of(b):
			var fy: float = v.position.y + UnitView.P2_FOOT_Y
			feet.append(snappedf(fy, 0.01))
			if not v.is_enemy:
				ally_feet.append(snappedf(fy, 0.01))
			if fy < P2R.GROUND_BAND_TOP or fy > P2R.GROUND_BAND_BOTTOM:
				band_ok = false
				detail += "[E%d %s %.0f]" % [e, v.unit_id, fy]
			if v.position.y + v._hp_bar.position.y + v._hp_bar.size.y > BOTTOM_BAR_Y:
				band_ok = false
				detail += "[E%d %s HP]" % [e, v.unit_id]
		feet.sort()
		ally_feet.sort()
		feet_by_region[e] = ally_feet
		b.queue_free()
		await process_frame
	check(band_ok, "지역: 서리 고개·잿불 숲 모두 타일 발바닥·HP 바가 같은 바닥 띠 안 %s" % detail)
	check(feet_by_region[1] == feet_by_region[5] and feet_by_region[1].size() == 4, "지역: 두 배경의 아군 발바닥 y 목록이 동일 %s" % str(feet_by_region.get(1, [])))


# ───────────────────────── 4. 발바닥 기준점 · 그림자 가시성 · HP 바 비겹침 ─────────────────────────

func _t_foot_anchor_and_shadow() -> void:
	var b = _make_board(null)
	await process_frame
	var pr: Array = party_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	for phase in ["PREP", "BATTLE"]:
		if phase == "BATTLE":
			b.start_battle()
			await process_frame
		var anchor_ok: bool = true
		var a_detail := ""
		var shadow_ok: bool = true
		var s_detail := ""
		for v in _units_of(b):
			# 기준점: 스프라이트 불투명 하단 중앙 = 타일 로컬 (96,168)
			if v.foot_local().distance_to(Vector2(UnitView.P2_FOOT_X, UnitView.P2_FOOT_Y)) > 0.001:
				anchor_ok = false
				a_detail += "[%s foot_local %s]" % [v.unit_id, str(v.foot_local())]
			if v.sprite_foot_local().distance_to(v.foot_local()) > 0.01:
				anchor_ok = false
				a_detail += "[%s sprite_foot %s]" % [v.unit_id, str(v.sprite_foot_local())]
			var disp: Rect2 = v.sprite_display_rect()
			if absf(disp.size.x - 213.44) > 0.5 or absf(disp.size.y - 185.6) > 0.5:
				anchor_ok = false
				a_detail += "[%s 표시 크기 %s]" % [v.unit_id, str(disp.size)]
			if absf((disp.position.x + disp.size.x * 0.5) - 96.0) > 0.01:
				anchor_ok = false
				a_detail += "[%s 가로 중심]" % v.unit_id
			# 그림자
			var sh: Polygon2D = v.shadow_node()
			if sh == null or sh.get_parent() != v or not v.has_ground_shadow() or not sh.visible:
				shadow_ok = false
				s_detail += "[%s 그림자 없음]" % v.unit_id
				continue
			var col: Color = sh.color
			if col.a < 0.28 or col.a > 0.55 or col.r > 0.2 or col.g > 0.2 or col.b > 0.25:
				shadow_ok = false
				s_detail += "[%s 색 %s]" % [v.unit_id, str(col)]
			if sh.polygon.size() != UnitView.P2_SHADOW_SEGMENTS:
				shadow_ok = false
				s_detail += "[%s 각 %d]" % [v.unit_id, sh.polygon.size()]
			var sr: Rect2 = v.shadow_rect()
			var want_r: Rect2 = Rect2(Vector2(UnitView.P2_FOOT_X - UnitView.P2_SHADOW_RADIUS.x, UnitView.P2_SHADOW_CENTER.y - UnitView.P2_SHADOW_RADIUS.y), UnitView.P2_SHADOW_RADIUS * 2.0)
			if sr.position.distance_to(want_r.position) > 0.01 or sr.size.distance_to(want_r.size) > 0.01:
				shadow_ok = false
				s_detail += "[%s 그림자 rect %s]" % [v.unit_id, str(sr)]
			# 발바닥 바로 아래(중심 y 가 발바닥보다 2~8px 아래)
			var scy: float = sr.position.y + sr.size.y * 0.5
			if absf(sr.position.x + sr.size.x * 0.5 - UnitView.P2_FOOT_X) > 0.01 or scy - UnitView.P2_FOOT_Y < 2.0 or scy - UnitView.P2_FOOT_Y > 8.0:
				shadow_ok = false
				s_detail += "[%s 그림자 중심]" % v.unit_id
			# 그리기 순서: bg → platform → 그림자 → 본체/스프라이트 → (이름·HP 등 UI)
			if not (sh.get_index() > v._bg.get_index() and sh.get_index() > v._platform.get_index() and sh.get_index() < v._body.get_index() and sh.get_index() < v._sprite.get_index()):
				shadow_ok = false
				s_detail += "[%s 자식 순서]" % v.unit_id
			for c in [v._name_label, v._class_badge, v._weapon_badge, v._hp_bar, v._hp_label, v._solo_label, v._shield_label]:
				if c.get_index() < v._sprite.get_index():
					shadow_ok = false
					s_detail += "[%s UI 순서]" % v.unit_id
			# HP 바와 비겹침 (실제 렉트 + 로컬 좌표 모두)
			var hp_r: Rect2 = Rect2(v._hp_bar.position, v._hp_bar.size)
			var hp_lbl_r: Rect2 = Rect2(v._hp_label.position, Vector2(UnitView.P2_HP_BAR_W, UnitView.P2_HP_BAR_H))
			if _overlap(sr, hp_r) or _overlap(sr, hp_lbl_r) or sr.end.y > hp_r.position.y:
				shadow_ok = false
				s_detail += "[%s 그림자·HP 바 겹침 sr %s hp %s]" % [v.unit_id, str(sr), str(hp_r)]
			# 그림자와 다른 UI(이름·상태 문구·배지)도 서로 겹치지 않는다
			var nm_r := Rect2(v._name_label.position, Vector2(UnitView.TILE_W - 84.0, UnitView.NAME_H))
			var so_r := Rect2(v._solo_label.position, Vector2(UnitView.TILE_W - 52.0, 18))
			var cb_r := Rect2(v._class_badge.position, v._class_badge.size)
			var wb_r := Rect2(v._weapon_badge.position, v._weapon_badge.size)
			for pair in [[sr, nm_r], [sr, so_r], [sr, cb_r], [sr, wb_r]]:
				if _overlap(pair[0], pair[1]):
					shadow_ok = false
					s_detail += "[%s 그림자·UI 겹침]" % v.unit_id
			# 이름·HP 바·상태 문구·배지 서로 겹침 없음
			for pair in [[nm_r, hp_r], [nm_r, so_r], [nm_r, cb_r], [nm_r, wb_r], [so_r, hp_r], [so_r, cb_r], [so_r, wb_r], [hp_r, cb_r], [hp_r, wb_r], [cb_r, wb_r]]:
				if _overlap(pair[0], pair[1]):
					shadow_ok = false
					s_detail += "[%s UI 겹침 %s %s]" % [v.unit_id, str(pair[0]), str(pair[1])]
			# 발밑 발판(카드)은 바닥 띠 영역 — 발바닥을 감싼다
			if v._bg.position != UnitView.P2_PLATE_RECT.position or v._bg.size != UnitView.P2_PLATE_RECT.size:
				shadow_ok = false
				s_detail += "[%s 발판 %s %s]" % [v.unit_id, str(v._bg.position), str(v._bg.size)]
		check(anchor_ok, "%s: 모든 유닛 발바닥 기준점 = 스프라이트 불투명 하단 중앙 (96,168) · 확대 1.16배(213×186) %s" % [phase, a_detail])
		check(shadow_ok, "%s: 그림자(어두운 타원 114×20 · 스프라이트 뒤 · 발바닥 바로 아래 · HP 바/이름/문구/배지와 비겹침 · 발밑 발판) %s" % [phase, s_detail])
	# 초록 연쇄 화살표·빨간 상극 X 표시가 유닛의 이름·HP 바·직업/장비 배지·그림자·서로와 겹치지 않는다
	# (초록 간선이 생기는 배치 / 빨간 상극 간선이 생기는 배치 둘 다)
	for variant in ["green", "red"]:
		var bm = _make_board(null)
		await process_frame
		var pm: Array = _marker_run(variant)
		bm.profile = pm[0]
		bm.run = pm[1]
		bm.show_prep()
		await process_frame
		var mk_bad := ""
		var ui_rects: Array = []
		for v in _units_of(bm):
			ui_rects.append([v.unit_id, "이름", Rect2(v.position + v._name_label.position, Vector2(UnitView.TILE_W - 84.0, UnitView.NAME_H))])
			ui_rects.append([v.unit_id, "HP", Rect2(v.position + v._hp_bar.position, v._hp_bar.size)])
			ui_rects.append([v.unit_id, "직업", Rect2(v.position + v._class_badge.position, v._class_badge.size)])
			ui_rects.append([v.unit_id, "장비", Rect2(v.position + v._weapon_badge.position, v._weapon_badge.size)])
			ui_rects.append([v.unit_id, "상태", Rect2(v.position + v._solo_label.position, Vector2(UnitView.TILE_W - 52.0, 18))])
		# 같은 마커의 획(선·X 두 획·화살촉)은 중심이 가까우므로 하나로 묶어 합친다
		var groups: Array = []      # [center, rect]
		var stroke_n: int = 0
		for n in bm.edge_nodes:
			if not (n is Line2D) or not is_instance_valid(n):
				continue
			var ln: Line2D = n
			var pts: PackedVector2Array = ln.points
			if pts.size() < 2:
				continue
			stroke_n += 1
			var mn := Vector2(INF, INF)
			var mx := Vector2(-INF, -INF)
			for p in pts:
				mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
				mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
			var hw: float = ln.width * 0.5
			var mr: Rect2 = Rect2(mn - Vector2(hw, hw), (mx - mn) + Vector2(hw, hw) * 2.0)
			var center: Vector2 = mr.position + mr.size * 0.5
			var merged: bool = false
			for g in groups:
				if (g[0] as Vector2).distance_to(center) < 18.0:
					g[1] = (g[1] as Rect2).merge(mr)
					merged = true
					break
			if not merged:
				groups.append([center, mr])
		for g in groups:
			var gr: Rect2 = g[1]
			for ur in ui_rects:
				if gr.intersects(ur[2]):
					mk_bad += "[%s %s]" % [str(ur[0]), str(ur[1])]
		for i in range(groups.size()):
			for j in range(i + 1, groups.size()):
				if (groups[i][1] as Rect2).intersects(groups[j][1]):
					mk_bad += "[마커끼리 %d-%d]" % [i, j]
		check(groups.size() == 0 and stroke_n == 0 and bm.edge_nodes.is_empty() and bm.warn_nodes.is_empty(), "대청소(%s): 연쇄 화살표·상극 X 마커·경고 pill 을 그리지 않는다(마커 %d개)" % [variant, groups.size()])
		bm.queue_free()
		await process_frame
	# 돌진 중에도 그림자 노드는 켜져 있고 타일 자식 그대로
	var v0: UnitView = b.views["a_w"]
	check(v0.shadow_node().visible and v0.shadow_node().get_parent() == v0, "그림자: 돌진 중에도 타일 자식 · visible 유지")
	b.queue_free()
	await process_frame


# ───────────────────────── 5. HP 바 · 숫자 잘림 방지 수치 ─────────────────────────

func _t_hp_label_layout() -> void:
	var b = _make_board(null)
	await process_frame
	var pr: Array = party_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	b.start_battle()
	await process_frame
	var v: UnitView = b.views["a_w"]
	v.refresh({"hp": 127, "max_hp": 130, "shield": 0})
	check(v._hp_label.text == "127 / 130", "HP 숫자: 라벨 문구 `127 / 130`")
	var bar_pos: Vector2 = v._hp_bar.position
	var bar_sz: Vector2 = v._hp_bar.size
	check(bar_pos == UnitView.P2_HP_BAR_POS and bar_pos == Vector2(8, 186) and bar_sz == Vector2(106, 8) and UnitView.P2_HP_BAR_W == 106.0, "PR8-b 얇은 HP 바: 위치 (8,186) · 크기 106×8 · 오른쪽 42px 통로 확보")
	check(v._hp_label.position == bar_pos and v._hp_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and v._hp_label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER and v._hp_label.text == "127 / 130", "HP 숫자 라벨: 바와 같은 자리·가운데 정렬·문구 유지(대청소 모드에서는 숨김)")
	var fsize: int = v._hp_label.get_theme_font_size("font_size")
	check(fsize == UnitView.P2_HP_FONT_SIZE and fsize == 10, "HP 숫자 라벨 글자 크기 10px(설정 유지)")
	check(v.is_clean_look() and not v._hp_label.visible and not v._name_label.visible and not v._class_badge.visible and not v._weapon_badge.visible and not v._solo_label.visible and v._hp_bar.visible, "PR8-b 대청소: 이름·숫자·직업/장비 배지·상태 문구 숨김 · 얇은 HP 바만 보임")
	check(UnitView.P2_HP_BAR_H == 8.0 and UnitView.P2_HP_BAR_H < UnitView.P2_HP_BAR_W * 0.1, "얇은 HP 바: 높이 8px(폭 106의 10%% 미만) — 스프라이트·그림자를 가리지 않는다")
	# 보호막 수치가 있을 때만 작게 표시(대청소)
	v.refresh({"hp": 127, "max_hp": 130, "shield": 6})
	check(v._shield_label.visible and v._shield_label.text == "막 6" and v._shield_label.position == UnitView.P2_CLEAN_SHIELD_POS and v._shield_label.get_theme_font_size("font_size") == UnitView.P2_CLEAN_SHIELD_FONT, "보호막 수치: 있을 때만 작게 `막 6` (HP 바 위 오른쪽 · %dpx)" % UnitView.P2_CLEAN_SHIELD_FONT)
	v.refresh({"hp": 127, "max_hp": 130, "shield": 0})
	check(not v._shield_label.visible, "보호막 수치: 없으면 숨김")
	# 아군·적 모두 같은 얇은 바 레이아웃 (PR8-a: 같은 열 3명 이상 밀집 시 가운데 줄만 오른쪽 정렬 허용)
	var same_ok: bool = true
	for k in b.views.keys():
		var u: UnitView = b.views[k]
		var x_ok: bool = u._hp_bar.position.x == bar_pos.x or (u.label_align() == "right" and u._hp_bar.position.x == UnitView.TILE_W - 8.0 - UnitView.P2_HP_BAR_W)
		if not x_ok or u._hp_bar.position.y != bar_pos.y or u._hp_bar.size != bar_sz or u._hp_label.position != u._hp_bar.position or u._hp_label.get_theme_font_size("font_size") != fsize:
			same_ok = false
	check(same_ok, "HP 바: 아군·적 모든 타일이 같은 얇은 바 레이아웃(PR8-a 밀집 열 가운데 줄 오른쪽 정렬 포함)")
	check(bar_pos.y + bar_sz.y == 194.0 and UnitView.P2_HP_BAR_POS.y > UnitView.P2_SHADOW_CENTER.y + UnitView.P2_SHADOW_RADIUS.y, "HP 바: 그림자(y162~182) 바로 아래 4px · 바 밑 y194")
	# 간선 마커 전용 통로: 이름(6..114) · HP 바(8..114) 끝과 직업 배지(156..) 사이 42px
	check(UnitView.P2_HP_BAR_POS.x + UnitView.P2_HP_BAR_W == 114.0 and 156.0 - 114.0 == 42.0 and UnitView.TILE_W - 36.0 == 156.0, "HP 바: 오른쪽 통로 x 114~156(42px) — 세로 연쇄 화살표·상극 X 자리")
	b.queue_free()
	await process_frame


# ───────────────────────── 6. Y-Sort ─────────────────────────

func _t_y_sort() -> void:
	var b = _make_board(null)
	await process_frame
	var pr: Array = party_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	# 준비 화면에서도 Y-Sort z 적용
	var prep_ok: bool = true
	for v in _units_of(b):
		var base: int = int(v.get_meta("ysort_z", -1))
		if v.z_index != base or base < P2R.YSORT_Z_BASE or base >= P2R.YSORT_LIFT_Z:
			prep_ok = false
	var keys: Array = b.views.keys()
	for i in range(keys.size()):
		for j in range(i + 1, keys.size()):
			var va: UnitView = b.views[keys[i]]
			var vb: UnitView = b.views[keys[j]]
			var fa: float = b._ground_foot_y(va)
			var fb: float = b._ground_foot_y(vb)
			if fa < fb - 0.001 and not (va.z_index < vb.z_index):
				prep_ok = false
			if fa > fb + 0.001 and not (va.z_index > vb.z_index):
				prep_ok = false
	check(prep_ok, "Y-Sort(준비): 발바닥 y 가 작은(먼) 유닛일수록 z_index 작다 — 아래(가까운) 유닛이 앞")
	b.start_battle()
	await process_frame
	check(b.screen == "BATTLE", "Y-Sort: 전투 시작")
	# 같은 열(F1·F2·F3) 발바닥 462 < 532 < 602 → z_index 도 증가
	var f1: UnitView = b.views["a_w"]
	var f2: UnitView = b.views["a_r"]
	var f3: UnitView = b.views["a_m"]
	check(b._ground_foot_y(f1) == 462.0 and b._ground_foot_y(f2) == 532.0 and b._ground_foot_y(f3) == 602.0, "Y-Sort: 같은 열 3줄 발바닥 y = 462 / 532 / 602")
	check(f1.z_index < f2.z_index and f2.z_index < f3.z_index, "Y-Sort: F1 z%d < F2 z%d < F3 z%d (앞줄이 위에 그려짐)" % [f1.z_index, f2.z_index, f3.z_index])
	check(f3.z_index > b.views["a_h"].z_index and b._ground_foot_y(b.views["a_h"]) == 462.0, "Y-Sort: 다른 열 B1(발 462)보다 F3(발 602)가 앞")
	# 아군·적 혼합 정렬: 모든 쌍에서 발바닥 y 순 = z 순 (같은 y 는 id 순)
	var all_ok: bool = true
	var detail := ""
	var ks: Array = b.views.keys()
	for i in range(ks.size()):
		for j in range(i + 1, ks.size()):
			var va: UnitView = b.views[ks[i]]
			var vb: UnitView = b.views[ks[j]]
			var fa: float = b._ground_foot_y(va)
			var fb: float = b._ground_foot_y(vb)
			if fa < fb - 0.001 and not (va.z_index < vb.z_index):
				all_ok = false
				detail += "[%s< %s<]" % [va.unit_id, vb.unit_id]
			if fa > fb + 0.001 and not (va.z_index > vb.z_index):
				all_ok = false
				detail += "[%s> %s>]" % [va.unit_id, vb.unit_id]
			if absf(fa - fb) <= 0.001:
				if str(va.unit_id) < str(vb.unit_id) and va.z_index >= vb.z_index:
					all_ok = false
				if str(va.unit_id) > str(vb.unit_id) and va.z_index <= vb.z_index:
					all_ok = false
			if va.z_index < P2R.YSORT_Z_BASE or va.z_index >= P2R.YSORT_LIFT_Z:
				all_ok = false
	check(all_ok and b.views.size() >= 5, "Y-Sort(전투): 아군·적 %d개 모두 발바닥 y 오름차순 = z_index 오름차순 · z 는 [%d, %d) 밴드 %s" % [b.views.size(), P2R.YSORT_Z_BASE, P2R.YSORT_LIFT_Z, detail])
	check(b._line_layer.z_index == LINE_LAYER_Z and b._fx_layer.z_index == FX_LAYER_Z and b._line_layer.z_index > P2R.YSORT_LIFT_Z and b._fx_layer.z_index > P2R.YSORT_LIFT_Z, "Y-Sort: 연쇄 화살표·빨간 X 레이어(40)와 이펙트 레이어(50)는 유닛(≤39)보다 위")
	# 돌진 lift: 잠깐 39(맨 앞) → 0.25초 뒤 Y-Sort z 복원
	var z0: int = f1.z_index
	b._lift_view(f1)
	check(f1.z_index == P2R.YSORT_LIFT_Z and f1.z_index > f3.z_index, "돌진 lift: 타일 z 39 로 잠깐 모든 유닛 앞")
	await create_timer(0.3).timeout
	check(f1.z_index == z0 and f1.z_index == int(f1.get_meta("ysort_z", -1)), "돌진 lift: 0.25초 뒤 Y-Sort z(%d)로 복원" % z0)
	# 타일 y 가 바뀌어도(돌진 중) Y-Sort 키(발바닥 y)는 그대로
	var gy0: float = b._ground_foot_y(f1)
	f1.position.y += 40.0
	check(b._ground_foot_y(f1) == gy0, "Y-Sort: 돌진 중 타일이 잠깐 움직여도 정렬 키(바닥 발바닥 y) 불변")
	f1.position.y -= 40.0
	_no_forbidden(b, "전투 Y-Sort")
	b.queue_free()
	await process_frame


# ───────────────────────── 7. 돌진·반동·피격·점프·펀치 중 그림자 고정 ─────────────────────────

func _skill_cast(a: String, t: String) -> Dictionary:
	return {"event_type": "skill_cast", "tick": 4, "actor_id": a, "target_id": t, "skill_id": "x", "raw_coeff_or_fixed": 100, "damage": 0, "outcome": "", "payload": {"target_ids": [t], "heal_coeff": 0}}


func _t_shadow_pinned_on_motion() -> void:
	var b = _make_board(null)
	await process_frame
	var pr: Array = party_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	b.start_battle()
	await process_frame
	var v: UnitView = b.views["a_w"]
	var home: Vector2 = v.position
	var g0: Vector2 = v.shadow_global_center()
	check(g0.distance_to(home + UnitView.P2_SHADOW_CENTER) < 0.01, "그림자: 제자리에서 월드 중심 = 타일 위치 + (96,172)")
	# 1) 근접 돌진 240px + 7° — 0.07초 정점에서 타일은 크게 이동 · 그림자는 제자리
	v.play_attack(Vector2(1, 0.1), 240.0, 7.0)
	check(v._motion_tween != null and v._motion_tween.is_valid(), "돌진: 모션 트윈 시작")
	v._motion_tween.custom_step(0.07)
	var moved: Vector2 = v.position - home
	check(moved.length() > 200.0 and absf(rad_to_deg(v.rotation) - 7.0) < 0.01, "돌진 정점: 타일 %.0fpx 이동 · %.0f° 기울기" % [moved.length(), rad_to_deg(v.rotation)])
	check(v.shadow_global_center().distance_to(g0) < 0.01, "돌진 정점: 그림자 월드 중심 고정 (Δ %.3fpx)" % v.shadow_global_center().distance_to(g0))
	check(absf(v.shadow_node().global_rotation) < 0.001 and v.shadow_node().global_scale.distance_to(Vector2.ONE) < 0.001, "돌진 정점: 그림자는 수평(0°)·원래 크기 유지")
	check(v.shadow_node().position.distance_to(UnitView.P2_SHADOW_CENTER) > 50.0, "돌진 정점: 그림자 로컬 좌표는 타일 이동을 역보정")
	v._motion_tween.custom_step(0.065)
	check(v.position.distance_to(home) > 60.0 and v.shadow_global_center().distance_to(g0) < 0.01, "돌진 복귀 중: 그림자 여전히 고정 (Δ %.3fpx)" % v.shadow_global_center().distance_to(g0))
	v._motion_tween.custom_step(0.3)
	check(v.position == home and v.rotation == 0.0 and v.shadow_node().position == UnitView.P2_SHADOW_CENTER and v.shadow_global_center().distance_to(g0) < 0.01, "돌진 종료: 타일 제자리 · 그림자 로컬 원위치 복귀")
	# 2) 원거리 반동(14px)
	v.play_attack(Vector2(1, 0), 14.0, 3.0)
	v._motion_tween.custom_step(0.07)
	check(absf((v.position - home).length() - 14.0) < 0.5 and v.shadow_global_center().distance_to(g0) < 0.01, "반동 정점: 타일 14px · 그림자 고정")
	v._motion_tween.custom_step(0.3)
	# 3) 피격 좌우 흔들림
	v.play_hit()
	v._motion_tween.custom_step(0.04)
	check(absf(v.position.x - home.x - 5.0) < 0.01 and v.shadow_global_center().distance_to(g0) < 0.01, "피격 정점: 타일 +5px · 그림자 고정")
	v._motion_tween.custom_step(0.06)
	check(absf(v.position.x - home.x + 5.0) < 0.01 and v.shadow_global_center().distance_to(g0) < 0.01, "피격 반대 정점: 타일 -5px · 그림자 고정")
	v._motion_tween.custom_step(0.3)
	check(v.position == home and v.shadow_global_center().distance_to(g0) < 0.01, "피격 종료: 제자리 복귀")
	# 4) 연쇄 점프(-16px)
	v.play_reaction_jump()
	v._motion_tween.custom_step(0.09)
	check(absf(v.position.y - (home.y - 16.0)) < 0.01 and v.shadow_global_center().distance_to(g0) < 0.01, "점프 정점: 타일 -16px · 그림자는 바닥에 남음")
	v._motion_tween.custom_step(0.3)
	check(v.position == home and v.shadow_global_center().distance_to(g0) < 0.01, "점프 종료: 제자리 복귀")
	# 5) 펀치 스케일 1.08
	v.play_punch()
	v._punch_tween.custom_step(0.05)
	check(is_equal_approx(v.scale.x, UnitView.PUNCH_SCALE) and v.shadow_global_center().distance_to(g0) < 0.01 and v.shadow_node().global_scale.distance_to(Vector2.ONE) < 0.01, "펀치 정점: 타일 1.08배 · 그림자 중심·크기 고정")
	v._punch_tween.custom_step(0.3)
	check(v.scale == Vector2.ONE and v.shadow_global_center().distance_to(g0) < 0.01, "펀치 종료: 스케일 1 복원 · 그림자 고정")
	# 6) 보드 이벤트 경로: skill_cast → 깊은 돌진 + lift 에서도 그림자 고정
	var et: String = str(b.runner.enemies[0]["id"])
	b._clear_fx()
	b._heavy_cd = 0.0
	b.hitstop_left = 0.0
	b._hitstop_cd = 0.0
	b._melee_pending = false
	b._consume([_skill_cast("a_w", et)])
	check(v._motion_tween != null and v._motion_tween.is_valid() and v.z_index == P2R.YSORT_LIFT_Z, "이벤트 돌진: skill_cast → 돌진 트윈 + lift(z 39)")
	v._motion_tween.custom_step(0.07)
	check((v.position - home).length() > 150.0 and v.shadow_global_center().distance_to(g0) < 0.01, "이벤트 돌진 정점: %.0fpx 전진 · 그림자 고정 (Δ %.3fpx)" % [(v.position - home).length(), v.shadow_global_center().distance_to(g0)])
	v._motion_tween.custom_step(0.3)
	await create_timer(0.3).timeout
	check(v.position == home and v.z_index == int(v.get_meta("ysort_z", -1)) and v.shadow_global_center().distance_to(g0) < 0.01, "이벤트 돌진 종료: 제자리 · Y-Sort z 복원 · 그림자 고정")
	# 7) 적 돌진(왼쪽)
	var en: UnitView = b.views[et]
	var ehome: Vector2 = en.position
	var eg0: Vector2 = en.shadow_global_center()
	en.play_attack(Vector2(-1, 0), 180.0)
	en._motion_tween.custom_step(0.07)
	check(en.position.x < ehome.x - 150.0 and en.shadow_global_center().distance_to(eg0) < 0.01, "적 돌진: 왼쪽 %.0fpx · 그림자 고정" % (ehome.x - en.position.x))
	en._motion_tween.custom_step(0.3)
	check(en.position == ehome and en.shadow_global_center().distance_to(eg0) < 0.01, "적 돌진 종료: 제자리 복귀")
	b._clear_fx()
	b.queue_free()
	await process_frame


# ───────────────────────── 8. 결정론 · 전체 흐름 에러 0 ─────────────────────────

func _t_determinism_and_flow() -> void:
	_cleanup()
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	var b = _make_board(audio)
	await process_frame
	b.show_title()
	b.find_button("게임 시작").pressed.emit()
	check(b.screen == "DRAFT" and b.cand_buttons.size() == 3, "흐름(PR8-c): 타이틀 → 로비 건너뛰고 시작 후보 3장")
	b.run = null
	b.start_new_run(42)
	while b.screen == "DRAFT":
		b.cand_buttons[b.cand_buttons.keys()[0]]["button"].pressed.emit()
		b.confirm_start()
	check(b.screen == "PREP" and int(b.run["e"]) == 1, "흐름: 드래프트 → 준비(E1)")
	b.auto_place()
	b.start_battle()
	check(b.screen == "BATTLE" and b.views.size() >= 2, "흐름: 전투 시작 · 타일 %d개" % b.views.size())
	var steps: int = 0
	while b.screen == "BATTLE" and steps < 4000:
		b.advance_ticks(10)
		steps += 10
	check(b.screen == "RESULT" and b.outcome == "WIN", "흐름: advance_ticks 만으로 E1 끝까지 재생(%d틱 · %s)" % [steps, b.outcome])
	# 같은 시드 → 같은 결과/틱/이벤트 수 (UI 연출이 판정에 영향 없음)
	var ra = rr.begin_battle(party_run(11)[1])["runner"]
	ra.run_to_end()
	var rb = rr.begin_battle(party_run(11)[1])["runner"]
	rb.run_to_end()
	check(ra.result == rb.result and ra.tick == rb.tick and ra.events.size() == rb.events.size(), "결정론: 같은 시드 → 같은 결과·틱·이벤트 수 (%s · %d틱 · %d)" % [ra.result, ra.tick, ra.events.size()])
	check(b.fx_count() == 0 or b._fx_layer == null or b.fx_count() <= P2R.FX_HARD_CAP, "흐름: 이펙트 노드 상한 이내")
	b.result_button.pressed.emit()
	check(b.screen == "REWARD", "흐름: 보상 받기 → 여관")
	b.queue_free()
	audio.queue_free()
	await process_frame
