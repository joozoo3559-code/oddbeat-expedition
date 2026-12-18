extends SceneTree
## 메인 씬 스모크 테스트 — Godot이 없어도/있어도 씬이 실제로 열리고 도는지 확인한다.
##
## 실행:
##   godot --headless --path . --script res://tests/ui_smoke.gd
##
## 확인: Main.tscn 인스턴스화 · 타일 4개(3대원+늑대) · 1×/2×/4× 버튼 · Line2D 빔/떠오르는 라벨 생성 ·
##       전투 승리 후 결과 라벨·다음 전투 버튼 · 무기 교체(정석→변칙) · 다음 전투 이동

var _board: Control
var _frames: int = 0
var _done: bool = false
var _pass: int = 0
var _fail: int = 0
var _msgs: Array = []


func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/Main.tscn")
	if packed == null:
		print("[FAIL] Main.tscn 로드 실패")
		quit(1)
		_done = true
		return
	_board = packed.instantiate()
	root.add_child(_board)


func _check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		_msgs.append(label)
		print("[FAIL] " + label)


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	if _frames < 4:
		return false
	_done = true
	_run_checks()
	return true


func _run_checks() -> void:
	_check(_board != null, "Main.tscn 인스턴스화")
	_check(_board.get_viewport() != null, "뷰포트 연결")
	_check(ProjectSettings.get_setting("display/window/size/viewport_width") == 1280, "뷰포트 너비 1280")
	_check(ProjectSettings.get_setting("display/window/size/viewport_height") == 720, "뷰포트 높이 720")
	_check(str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items", "stretch mode = canvas_items")
	_check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "gl_compatibility", "renderer = gl_compatibility")
	_check(ProjectSettings.has_setting("input/speed_1"), "입력 맵 speed_1")
	_check(ProjectSettings.has_setting("input/speed_2"), "입력 맵 speed_2")
	_check(ProjectSettings.has_setting("input/speed_4"), "입력 맵 speed_4")
	_check(ProjectSettings.has_setting("input/toggle_pause"), "입력 맵 toggle_pause")

	_check(_board._engine != null, "전투 엔진 생성")
	_check(_board._unit_views.size() == 4, "스테이지1 타일 4개(대원 3 + 늑대 1) — 실제 %d" % _board._unit_views.size())
	_check(_board._enemy_grid.get_child_count() == 6, "적 2×3 보드 칸 6개")
	_check(_board._ally_grid.get_child_count() == 6, "아군 2×3 보드 칸 6개")
	_check(_board._speed_buttons.size() == 3, "배속 버튼 3개 (1×/2×/4×)")

	# ① 정석 무기 기본 장착: 브룬=검, 리아=지팡이, 팁=활
	var a: Dictionary = _board._engine.get_unit("A")
	var b: Dictionary = _board._engine.get_unit("B")
	var c: Dictionary = _board._engine.get_unit("C")
	_check(str(a["weapon_id"]) == "S" and str(a["weapon_kind"]) == "standard", "브룬(전사) 정석 검 장착")
	_check(str(b["weapon_id"]) == "T" and str(b["weapon_kind"]) == "standard", "리아(마법사) 정석 지팡이 장착")
	_check(str(c["weapon_id"]) == "B" and str(c["weapon_kind"]) == "standard", "팁(정찰자) 정석 활 장착")

	# 배속 버튼
	_board._on_speed_button(2.0)
	_check(absf(_board._speed - 2.0) < 0.001, "2× 버튼 → 배속 2.0")
	_board._on_speed_button(4.0)
	_check(absf(_board._speed - 4.0) < 0.001, "4× 버튼 → 배속 4.0")
	_check(_board._speed_buttons[4.0].button_pressed, "4× 버튼 눌림 표시")

	var center_a: Vector2 = _board._unit_center("A")
	_check(center_a != Vector2.ZERO, "타일 화면 좌표 계산")

	# 틱을 끝까지 진행하며 연출 노드 생성 확인
	var saw_beam_or_float: bool = false
	var guard: int = 0
	while not _board._engine.finished and guard < 2000:
		_board._advance_one_tick()
		if _board._beam_layer.get_child_count() > 0:
			saw_beam_or_float = true
		guard += 1
	_check(_board._engine.finished, "전투가 끝남 (tick %d)" % _board._engine.tick)
	_check(saw_beam_or_float, "Line2D 빔 / 떠오르는 라벨 생성됨")
	_check(_board._last_result == "WIN", "스테이지1 승리 (got %s)" % _board._last_result)
	_check(_board._result_label.text.find("승리") >= 0, "결과 라벨에 승리 표시")
	_check(_board._next_button.visible, "다음 전투 버튼 표시")
	_check(_board._log_label.text.length() > 0, "최근 사건 로그 채워짐")
	_check(str(_board._engine.get_unit("E1")["hp"]) == "0", "늑대 HP 0")
	_check(_board._unit_views["E1"]._ko_overlay.visible, "KO 오버레이 표시")

	# 무기 교체(정석 → 변칙): 브룬 활 → 활대 강타 열림, 전투 재시작
	_board._on_weapon_choice(0, "B")
	_check(str(_board._hero_loadout[0]["weapon_id"]) == "B", "브룬 무기 활로 교체")
	_check(str(_board._engine.get_unit("A")["skill_id"]) == "W-B", "변칙 스킬 활대 강타 장착")
	_check(str(_board._engine.get_unit("A")["weapon_kind"]) == "variation", "변칙 표시")
	_check(_board._engine.tick == 0 and not _board._engine.finished, "무기 교체 후 전투 재시작")
	_check(_board._result_label.text == "" and not _board._next_button.visible, "재시작 시 결과/버튼 초기화")
	# 되돌리기: 다시 검(정석)
	_board._on_weapon_choice(0, "S")
	_check(str(_board._engine.get_unit("A")["skill_id"]) == "W-S", "검으로 되돌리면 힘으로 베기")

	# 스테이지1 다시 끝내고 다음 전투로 이동
	guard = 0
	while not _board._engine.finished and guard < 2000:
		_board._advance_one_tick()
		guard += 1
	_check(_board._last_result == "WIN", "재시작 후 다시 승리")
	_board._on_next_pressed()
	_check(_board._stage_idx == 2, "다음 전투 → 스테이지 2")
	_check(_board._engine.enemies.size() == 2, "스테이지2 적 2명")
	_check(_board._engine.hazard_enabled, "스테이지2 서리 환경 활성")
	_check(bool(_board._engine.hazard_enabled) and _board._banner_label.text.find("서리") >= 0, "서리 배너 표시")

	# 소시오패스: '파티 시험' 버튼 — 혼자면 각성 배지(엔진 상태), 동료를 붙이면 '붙어 있음'
	_board._set_demo_mode(1)
	_check(_board._hero_loadout.size() == 1 and str(_board._hero_loadout[0]["personality_id"]) == "sociopath", "솔로 시험: 소시오패스 1인 파티")
	var sa: Dictionary = _board._engine.get_unit("A")
	_check(int(sa["rank"]) == 2 and _board._stage_idx == 2, "솔로 시험: 2전투는 단련 +2 (S3 경로)")
	_check(_board._engine.solo_state_of(sa) == "awakened", "솔로 시험: 엔진 상태 = 각성")
	var sv = _board._unit_views["A"]
	_check(sv._solo_label.visible and sv._solo_label.text.find("각성") >= 0, "솔로 시험: 타일에 '각성' 배지 (%s)" % sv._solo_label.text)
	var saw_frenzy: bool = false
	guard = 0
	while not _board._engine.finished and guard < 2000:
		_board._advance_one_tick()
		if bool(_board._engine.get_unit("A")["solo_frenzy"]):
			saw_frenzy = true
			_check(sv._solo_label.text.find("광란") >= 0 or _board._engine.finished, "광란 중 타일 배지 '광란'")
		guard += 1
	_check(_board._last_result == "WIN", "솔로 시험 2전투 승리 (got %s)" % _board._last_result)
	_check(saw_frenzy, "솔로 시험: HP가 낮아지면 광란 상태가 보임")
	_board._set_demo_mode(2)
	_check(_board._hero_loadout.size() == 2, "동료 붙임: 대원 2명")
	_check(_board._engine.solo_state_of(_board._engine.get_unit("A")) == "crowded", "동료 붙임: 엔진 상태 = 붙어 있음")
	var cv = _board._unit_views["A"]
	_check(cv._solo_label.visible and cv._solo_label.text.find("붙어 있음") >= 0, "동료 붙임: 타일에 '붙어 있음' 배지 (%s)" % cv._solo_label.text)
	_board._set_demo_mode(0)
	_check(_board._hero_loadout.size() == 3 and not _board._unit_views["A"]._solo_label.visible, "기본 파티로 복귀: 배지 없음")

	print("")
	if _fail == 0:
		print("PASS: UI smoke %d checks, 0 failed" % _pass)
	else:
		print("FAIL: UI smoke %d failed / %d checks" % [_fail, _pass + _fail])
		for m in _msgs:
			print("  - " + m)
	quit(1 if _fail > 0 else 0)
