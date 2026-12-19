extends SceneTree
## 메인 씬 스모크 테스트 — Godot이 없어도/있어도 씬이 실제로 열리고 도는지 확인한다.
##
## 실행:
##   godot --headless --path . --script res://tests/ui_smoke.gd
##
## 확인: Main.tscn 인스턴스화 · 타일 4개(3대원+늑대) · 1×/2×/4× 버튼 · Line2D 빔/떠오르는 라벨 생성 ·
##       전투 승리 후 결과 라벨·다음 전투 버튼 · 무기 교체(정석→변칙) · 다음 전투 이동
##       가로(좌↔우) 전장: 배경 최하층 · 열 배치(x 좌표) · 스프라이트 ≥130px · 타일 안 설명 글자 없음 ·
##       규칙/로그 접이식 패널 · 대원 선택 시에만 하단 정보/무기 바 · 돌진 방향(아군 +x / 적 -x)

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

	_run_layout_checks()
	_run_v7_layout_checks()
	_run_expedition_checks()
	# ---- 여기부터는 기존 '빠른 데모' (예전 방식: 자동 전투 시작 · 다음 전투) 회귀 ----
	_board._enter_quick_demo()
	_check(_board._quick_demo and _board._phase == "BATTLE", "빠른 데모: 전투 상태로 바로 시작")

	_check(_board._engine != null, "전투 엔진 생성")
	_check(_board._unit_views.size() == 4, "스테이지1 타일 4개(대원 3 + 늑대 1) — 실제 %d" % _board._unit_views.size())
	_check(_board._enemy_grid.get_child_count() == 6, "적 2×3 보드 칸 6개")

	# 스프라이트: 매핑·리소스·마주보기
	var sp_expect := {"W": "warrior", "M": "mage", "R": "ranger"}
	for cc in sp_expect.keys():
		_check(UnitViewScript.sprite_path_for(false, cc, "effort", "") == "res://assets/sprites/%s.png" % sp_expect[cc], "스프라이트 매핑 %s" % cc)
	_check(UnitViewScript.sprite_path_for(false, "R", "sociopath", "") == "res://assets/sprites/sociopath_ranger.png", "소시오패스 정찰자 → sociopath_ranger")
	_check(UnitViewScript.sprite_path_for(false, "W", "sociopath", "") == "res://assets/sprites/warrior.png", "소시오패스 전사는 전사 스프라이트")
	for eid in ["wolf", "hunter", "guard", "boss"]:
		var ep: String = UnitViewScript.sprite_path_for(true, "", "", eid)
		_check(ep == "res://assets/sprites/enemy_%s.png" % eid, "적 스프라이트 매핑 %s" % eid)
		_check(ResourceLoader.exists(ep) and UnitViewScript.load_sprite(ep) != null, "적 스프라이트 로드 %s" % eid)
	for pth in ["warrior", "mage", "ranger", "sociopath_ranger"]:
		_check(UnitViewScript.load_sprite("res://assets/sprites/%s.png" % pth) != null, "아군 스프라이트 로드 %s" % pth)
	var av = _board._unit_views["A"]
	_run_v7_quick_demo_checks()
	_check(av._sprite.visible and av._sprite.texture != null and not av._sprite.flip_h and av.sprite_path().ends_with("warrior.png"), "아군 타일: 전사 스프라이트 · flip 없음(오른쪽)")
	var ev = _board._unit_views["E1"]
	_check(ev._sprite.visible and not ev._sprite.flip_h and ev.sprite_path().ends_with("enemy_wolf.png"), "적 타일: 늑대 스프라이트 · flip 없음(원본이 왼쪽)")
	for flip_eid in ["wolf", "guard", "boss", "hunter"]:
		var want_flip: bool = (flip_eid == "hunter")
		_check(UnitViewScript.sprite_flip_h_for(true, flip_eid) == want_flip, "적 flip_h %s" % flip_eid)
	for fc in ["W", "M", "R"]:
		_check(not UnitViewScript.sprite_flip_h_for(false, ""), "아군 %s flip 없음" % fc)
	var hv = UnitViewScript.new()
	hv.configure({"id": "H", "is_enemy": true, "sprite": "res://assets/sprites/enemy_hunter.png", "sprite_flip_h": true})
	_check(hv._sprite.flip_h, "사냥꾼 타일: flip_h=true(원본이 오른쪽)")
	hv.free()
	_check(av._sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "스프라이트 nearest 필터")
	# 붉은 잔상 방지: 피격 → 모션 중단 → 색 복원
	av.play_hit()
	av.play_attack(Vector2.RIGHT)
	_check(av._sprite.self_modulate == Color(1, 1, 1, 1) and not av._hit_overlay.visible and av.modulate == Color(1, 1, 1, 1), "피격 후 모션 중단해도 붉은 잔상 없음")
	av.flash(Color(1, 0.3, 0.3))
	av.refresh({"hp": 0, "max_hp": 10, "shield": 0})
	_check(av.modulate == Color(1, 1, 1, 1) and av._sprite.modulate.a < 1.0 and av._ko_overlay.visible, "KO: 깜빡임 정리 + 스프라이트 흐려짐")
	av.refresh({"hp": 10, "max_hp": 10, "shield": 0})
	_check(av._sprite.modulate.a == 1.0, "KO 해제 시 스프라이트 원래 투명도")
	_check(_board._ally_grid.get_child_count() == 6 and _board._ally_grid.columns == 2, "아군 2열×3행 보드 칸 6개")
	_check(_board._enemy_grid.columns == 2, "적 2열×3행 보드")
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
	_check(not _board._log_panel.visible and _board._next_button.visible, "전투가 끝나도 로그 패널은 자동으로 열리지 않고, 하단 중앙 큰 버튼이 바로 보임")
	_run_v7_battle_end_checks()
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
	_check(not _board._log_panel.visible, "재시작 후에도 로그 패널은 닫혀 있음")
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

	# 빠른 데모 → 원정으로 돌아가기: 진행 중이던 원정(준비 단계)이 그대로 이어진다
	_board._on_mode_button()
	_check(not _board._quick_demo and _board._phase == "PREP", "원정으로 돌아가기 → 준비 단계")
	_check(not _board._demo_box.visible and _board._start_button.visible, "원정에서는 파티 시험 숨김 · 전투 시작 버튼 표시")

	print("")
	if _fail == 0:
		print("PASS: UI smoke %d checks, 0 failed" % _pass)
	else:
		print("FAIL: UI smoke %d failed / %d checks" % [_fail, _pass + _fail])
		for m in _msgs:
			print("  - " + m)
	quit(1 if _fail > 0 else 0)


# ============================================================
# 가로(좌↔우) 전장 개편: 배경 · 열 배치 · 큰 스프라이트 · 글자 최소 · 접이식 패널 · 하단 바 · 돌진 방향
# 시작 직후(준비 단계, 브룬 앞2 + 늑대)에서만 실행하고, 상태를 원래대로 되돌린다.
# ============================================================

func _run_layout_checks() -> void:
	# ① 배경: 텍스처·경로·꽉 채움 · 보드보다 뒤(자식 0번)
	var bg = _board._bg_rect
	_check(bg != null and bg is TextureRect and bg.texture != null, "배경 텍스처 로드됨")
	_check(bg != null and bg.texture != null and bg.texture.resource_path == "res://assets/bg/frost_pass_bg.png", "배경 경로 res://assets/bg/frost_pass_bg.png")
	_check(bg.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and bg.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED, "배경: EXPAND_IGNORE_SIZE + KEEP_ASPECT_COVERED")
	_check(bg.get_parent() == _board and bg.get_index() == 0, "배경은 최하층(자식 0번)")
	_check(bg.get_rect().size.is_equal_approx(_board.get_rect().size), "배경은 화면 전체 크기")
	var top_child: Node = _board._ally_grid
	while top_child.get_parent() != _board:
		top_child = top_child.get_parent()
	_check(top_child.get_index() > bg.get_index(), "보드(아군 격자)는 배경보다 위")
	_check(_board.get_node("TopBar").offset_bottom >= 44.0 and _board.get_node("TopBar").offset_bottom <= 52.0, "상단 슬림 바 높이 44~52")

	# ② 좌↔우 매핑 (화면 x 좌표): 아군 뒤1=왼쪽 열 / 앞2=오른쪽 열, 적 앞1=왼쪽 열 / 뒤1=오른쪽 열
	var ac: Dictionary = _board._ally_cells
	var ec: Dictionary = _board._enemy_cells
	_check(ac.size() == 6 and ec.size() == 6, "아군 칸 6개 · 적 칸 6개")
	_check(ac["B1"].global_position.x < ac["F2"].global_position.x, "아군 뒤1(왼쪽 열) < 앞2(오른쪽 열)")
	_check(is_equal_approx(ac["B1"].global_position.x, ac["B2"].global_position.x) and is_equal_approx(ac["B2"].global_position.x, ac["B3"].global_position.x), "아군 뒤1~3은 같은 왼쪽 열")
	_check(is_equal_approx(ac["F1"].global_position.x, ac["F2"].global_position.x) and is_equal_approx(ac["F2"].global_position.x, ac["F3"].global_position.x), "아군 앞1~3은 같은 오른쪽 열")
	_check(ac["B1"].global_position.y < ac["B2"].global_position.y and ac["B2"].global_position.y < ac["B3"].global_position.y, "아군 뒤1→뒤3 위에서 아래")
	_check(ac["F1"].global_position.y < ac["F2"].global_position.y and ac["F2"].global_position.y < ac["F3"].global_position.y, "아군 앞1→앞3 위에서 아래")
	_check(is_equal_approx(ac["B1"].global_position.y, ac["F1"].global_position.y), "아군 뒤1과 앞1은 같은 행")
	_check(ec["F1"].global_position.x < ec["B1"].global_position.x, "적 앞1(왼쪽 열) < 뒤1(오른쪽 열)")
	_check(is_equal_approx(ec["F1"].global_position.x, ec["F3"].global_position.x) and is_equal_approx(ec["B1"].global_position.x, ec["B3"].global_position.x), "적 앞줄·뒷줄 각각 같은 열")
	_check(ec["F1"].global_position.y < ec["F2"].global_position.y and ec["B2"].global_position.y < ec["B3"].global_position.y, "적도 1→3 위에서 아래")
	_check(ac["F1"].global_position.x < ec["F1"].global_position.x and ac["F3"].global_position.x + ac["F3"].size.x <= ec["F1"].global_position.x, "아군 블록은 왼쪽, 적 블록은 오른쪽(마주 봄)")
	var av = _board._unit_views["A"]
	var ev = _board._unit_views["E1"]
	_check(av.global_position.x < ev.global_position.x, "아군 대원이 적보다 왼쪽")

	# ③ 스프라이트 2배 확대(표시 높이 ≥ 130px) · 타일 크기
	_check(av._sprite.size.y >= 130.0 and minf(av._sprite.size.x, av._sprite.size.y) >= 130.0, "아군 스프라이트 표시 높이 ≥130px (%s)" % str(av._sprite.size))
	_check(ev._sprite.size.y >= 130.0, "적 스프라이트 표시 높이 ≥130px")
	_check(av.custom_minimum_size.x >= 160.0 and av.custom_minimum_size.y >= 140.0 and av.custom_minimum_size.y * 3.0 + 40.0 < 620.0, "타일은 이전(180×120)보다 높고 3행이 화면에 들어감")

	# ④ 타일 안 설명 글자 없음 (성격 설명·스킬 문장·슬롯 문구 제거)
	for uid in _board._unit_views.keys():
		var v = _board._unit_views[uid]
		_check(v.get("_person_label") == null and v.get("_badge_label") == null and v.get("_slot_label") == null, "타일 %s: 설명 라벨(_person/_badge/_slot) 없음" % uid)
		var long_text: bool = false
		for n in v.find_children("*", "Label", true, false):
			var lb: Label = n
			if lb.is_visible_in_tree() and lb.text.length() > 24:
				long_text = true
		_check(not long_text, "타일 %s: 보이는 글자는 이름·배지·HP 등 짧은 것뿐" % uid)
	_check(av._weapon_badge.visible and av._weapon_label.text != "", "무기 아이콘 뱃지 표시(우하단)")
	var sv = UnitViewScript.new()
	sv.configure({"id": "V", "is_enemy": false, "weapon_icon": "X", "weapon_variation": true, "sprite": "res://assets/sprites/mage.png"})
	_check(sv._weapon_style.border_color == Color("#ffb347"), "변칙 무기 뱃지는 주황색")
	sv.refresh({"hp": 5, "max_hp": 10, "shield": 3})
	_check(sv._shield_label.visible and sv._shield_label.text.find("3") >= 0 and sv._hp_bar.value == 5.0, "보호막 N 표시 + HP 바")
	sv.free()

	# ⑤ 규칙/로그 접이식 패널: 기본 닫힘 → 버튼으로 열고 닫기, 열려 있을 때 실시간 갱신
	_check(not _board._rules_panel.visible and not _board._log_panel.visible, "기본 상태에서 규칙/로그 패널 숨김")
	_check(_board._rules_panel.is_ancestor_of(_board._mode_button) and _board._rules_panel.is_ancestor_of(_board._demo_box) and _board._rules_panel.is_ancestor_of(_board._rules_label), "규칙 패널 안: 사건 표시·규칙·빠른 데모 전환")
	_check(_board._log_panel.is_ancestor_of(_board._log_label) and _board._log_panel.is_ancestor_of(_board._result_label) and not _board._log_panel.is_ancestor_of(_board._next_button), "로그 패널 안: 기록(최근 사건·결과)만 — 다음 버튼은 하단 중앙으로 분리")
	_check(_board._new_run_button.custom_minimum_size.y >= 34.0 and _board._new_run_button.custom_minimum_size.y <= 40.0, "[새 원정] 버튼 높이 34~40")
	_check(_board._new_run_button.pressed.is_connected(_board._on_new_run_pressed), "[새 원정] → _on_new_run_pressed")
	_board._rules_button.emit_signal("pressed")
	_check(_board._rules_panel.visible and not _board._log_panel.visible and _board._rules_button.button_pressed, "[규칙] 눌러 열기")
	_board._rules_button.emit_signal("pressed")
	_check(not _board._rules_panel.visible and not _board._rules_button.button_pressed, "[규칙] 다시 눌러 닫기")
	_board._log_button.emit_signal("pressed")
	_check(_board._log_panel.visible and not _board._rules_panel.visible, "[로그] 눌러 열기")
	_board._append_log("레이아웃 검사 줄")
	_check(_board._log_label.text.find("레이아웃 검사 줄") >= 0, "로그 패널이 열려 있을 때도 실시간 갱신")
	_board._log_button.emit_signal("pressed")
	_check(not _board._log_panel.visible, "[로그] 다시 눌러 닫기")
	_board._on_rules_button(true)
	_check(_board._rules_panel.visible, "규칙 패널 열기(코드)")
	_board._on_rules_button(false)
	_check(not _board._rules_panel.visible, "규칙 패널 닫기 버튼 경로")

	# ⑥ 대원을 눌렀을 때만 하단 정보/무기 바 · 빈 칸은 이동 안내만 · 선택 중에만 빈 칸 강조
	_check(not _board._info_bar.visible and _board._start_button.visible, "아무도 선택하지 않으면 정보 바 없음 · 전투 시작 버튼 표시")
	_check(_board._start_button.custom_minimum_size.y >= 52.0 and _board._start_button.custom_minimum_size.y <= 60.0, "전투 시작 버튼 높이 52~60")
	var empty_cell: Panel = _board._ally_cells["F1"]
	var idle_alpha: float = (empty_cell.get_theme_stylebox("panel") as StyleBoxFlat).border_color.a
	_board._on_cell_pressed("F1")
	_check(not _board._info_bar.visible and _board._selected_slot == "", "빈 칸을 눌러도 정보 바 없음")
	_board._on_cell_pressed("F2")
	_check(_board._info_bar.visible and _board._selected_slot == "F2", "대원 선택 → 하단 정보/무기 바 표시")
	_check(_board._info_label.text.find("브룬") >= 0 and _board._info_label.text.find("전사") >= 0, "정보 바: 이름·직업 (%s)" % _board._info_label.text)
	_check(_board._weapon_buttons.size() == 3 and not _board._weapon_buttons["0:S"].disabled and _board._weapon_buttons["0:B"].disabled and _board._weapon_buttons["0:T"].disabled, "무기 교체 버튼: 가진 무기(정석 검)만 활성")
	_check(_board._banner_label.text.find("선택됨") >= 0, "선택 안내는 상단 배너 한 줄")
	var hl_alpha: float = (_board._ally_cells["F1"].get_theme_stylebox("panel") as StyleBoxFlat).border_color.a
	_check(hl_alpha > idle_alpha + 0.3, "선택 중에는 빈 칸이 금색으로 강조")
	_board._on_cell_pressed("F2")
	_check(not _board._info_bar.visible and _board._selected_slot == "", "선택 해제 → 정보 바 닫힘")
	_check((_board._ally_cells["F1"].get_theme_stylebox("panel") as StyleBoxFlat).border_color.a <= idle_alpha + 0.01, "선택 해제 → 빈 칸 강조 꺼짐")

	# ⑦ 돌진 방향: 아군 = 오른쪽(+x), 적 = 왼쪽(-x)
	_board._play_attack_motion("A", "E1")
	_check(av._last_attack_dir.x > 0.0, "아군 돌진 방향 +x (%s)" % str(av._last_attack_dir))
	_board._play_attack_motion("E1", "A")
	_check(ev._last_attack_dir.x < 0.0, "적 돌진 방향 -x (%s)" % str(ev._last_attack_dir))
	_check(UnitViewScript.attack_direction(false, Vector2(100, 50), Vector2(900, 200)).x > 0.0, "attack_direction: 아군 → 오른쪽")
	_check(UnitViewScript.attack_direction(true, Vector2(900, 200), Vector2(100, 50)).x < 0.0, "attack_direction: 적 → 왼쪽")
	_check(UnitViewScript.attack_direction(false, Vector2.ZERO, Vector2.ZERO).x > 0.0 and UnitViewScript.attack_direction(true, Vector2.ZERO, Vector2.ZERO).x < 0.0, "attack_direction: 같은 x 면 진영 기본 방향")
	av._reset_motion()
	ev._reset_motion()


# ============================================================
# 원정 루프: 준비(PREP) → 전투 → 보상 → … → 결과
# ============================================================

func _run_to_end() -> void:
	var guard: int = 0
	while not _board._engine.finished and guard < 2400:
		_board._advance_one_tick()
		guard += 1


func _press(node_name: String) -> bool:
	var b = _board._overlay.find_child(node_name, true, false) if _board._overlay != null else null
	if b == null or b.disabled:
		return false
	b.emit_signal("pressed")
	return true


func _run_expedition_checks() -> void:
	# 1) 게임을 열면 자동 전투가 아니라 준비 단계로 대기
	_check(not _board._quick_demo and _board._phase == "PREP", "기본 진입 = 준비 단계(PREP)")
	_check(_board._exp.party.size() == 1 and str(_board._exp.party[0]["card_id"]) == "W01", "기본 원정: 브룬 1인 시작")
	_check(_board._engine.tick == 0 and not _board._engine.finished, "준비 단계: 전투 틱 0")
	_check(_board._unit_views.size() == 2, "준비 단계 타일 2개(대원 1 + 늑대 1) — 실제 %d" % _board._unit_views.size())
	_check(_board._start_button.visible and _board._start_button.text.find("전투 시작") >= 0, "'전투 시작' 버튼 표시")
	_check(not _board._demo_box.visible, "원정 모드에서는 파티 시험(데모) 숨김")
	_check(_board._mode_button.text.find("빠른 데모") >= 0, "빠른 데모 전환 버튼 존재")
	for i in range(60):
		_board._process(0.5)
	_check(_board._engine.tick == 0, "준비 단계는 시간이 지나도 전투가 시작되지 않음")
	_check(_board._ally_cells.size() == 6, "아군 칸 6개 모두 눌러서 이동 가능(빈 칸 포함)")
	_check(_board._ally_cells["F2"] is UnitViewScript and _board._ally_cells["F2"].custom_minimum_size.y >= 100.0, "터치하기 쉬운 큰 타일(높이 100 이상)")
	_check(_board._ally_cells["F1"].mouse_filter == Control.MOUSE_FILTER_STOP, "빈 칸도 눌림(mouse_filter STOP)")

	# 2) 선택 → 빈 칸으로 이동
	_board._on_cell_pressed("F1")
	_check(_board._selected_slot == "", "빈 칸을 먼저 누르면 선택 없음")
	_board._on_cell_pressed("F2")
	_check(_board._selected_slot == "F2" and _board._ally_cells["F2"].is_selected(), "대원 선택 → 선택 표시")
	_check(_board._banner_label.text.find("선택됨") >= 0, "선택 안내 문구(쉬운 한글)")
	_board._on_cell_pressed("F2")
	_check(_board._selected_slot == "" and not _board._ally_cells["F2"].is_selected(), "같은 칸 다시 누르면 선택 취소")
	_board._on_cell_pressed("F2")
	_board._on_cell_pressed("B1")
	_check(str(_board._exp.party[0]["slot"]) == "B1" and str(_board._engine.heroes[0]["slot"]) == "B1", "빈 칸으로 이동(앞2 → 뒤1)")
	_check(_board._engine.tick == 0 and _board._phase == "PREP", "자리를 바꿔도 전투는 시작되지 않음")

	# 3) 둘이 되면: 맞교환 · 연쇄 예상선 · 소시오패스 미리보기
	_check(_board._exp.add_card_to_party("M01", "B2"), "동료(리아) 합류")
	_board._refresh_prep()
	var ids: Array = []
	for h in _board._engine.heroes:
		ids.append(str(h["id"]))
	_check(ids == ["A", "B"], "엔진 대원 A,B")
	var links_adj: Array = _board._engine.preview_links()
	_check(links_adj.size() == 1 and str(links_adj[0]["from_id"]) == "A" and str(links_adj[0]["to_id"]) == "B" and str(links_adj[0]["tag"]) == "N", "브룬(뒤1)→리아(뒤2) 붙어 있으면 🎯 연결 1개 (got %d)" % links_adj.size())
	_check(_board._preview_layer.get_child_count() == 2 * links_adj.size(), "예상선 Line2D + 아이콘 그려짐")
	_check(_board._banner_label.text.find("연쇄 예상선 1개") >= 0, "예상선 요약 문구")
	_board._on_cell_pressed("B1")
	_board._on_cell_pressed("B2")     # 다른 아군 칸 → 맞교환
	_check(str(_board._exp.party[0]["slot"]) == "B2" and str(_board._exp.party[1]["slot"]) == "B1", "다른 아군 칸을 누르면 맞교환")
	_check(_board._engine.preview_links().size() == 1, "맞교환 뒤에도 바로 옆이라 연결 유지")
	_board._on_cell_pressed("B1")
	_board._on_cell_pressed("F3")     # 리아(뒤1) → 앞3 : 브룬(뒤2)과 대각선
	_check(str(_board._exp.party[1]["slot"]) == "F3", "리아를 앞3으로 이동")
	_check(_board._engine.preview_links().is_empty(), "대각선이면 연쇄 예상선이 사라짐 (즉시 갱신)")
	_check(_board._preview_layer.get_child_count() == 0, "예상선 노드도 즉시 사라짐")
	_check(_board._banner_label.text.find("이어지는 곳이 없어요") >= 0, "끊김 안내 문구")
	_board._on_cell_pressed("F3")
	_board._on_cell_pressed("F2")     # 리아 → 앞2 (브룬 뒤2와 상하 인접)
	_check(_board._engine.preview_links().size() == 1, "다시 붙이면 연결 1개로 복구")

	# 소시오패스 각성/붙어 있음 미리보기(엔진 상태를 타일 배지로)
	var saved_party: Array = _board._exp.party.duplicate(true)
	_board._exp.party = [
		{"id": "A", "card_id": "R05", "name": "녹", "class_id": "R", "personality_id": "sociopath", "weapon_id": "B", "slot": "F2", "rank": 0, "trait_ids": []},
		{"id": "B", "card_id": "W01", "name": "브룬", "class_id": "W", "personality_id": "sensitive", "weapon_id": "S", "slot": "B3", "rank": 0, "trait_ids": []}
	]
	_board._hero_loadout = _board._exp.party
	_board._refresh_prep()
	_check(_board._engine.solo_state_of(_board._engine.get_unit("A")) == "awakened" and _board._unit_views["A"]._solo_label.text.find("각성") >= 0, "소시오패스 멀리 있으면 미리보기 '각성'")
	_board._on_cell_pressed("B3")
	_board._on_cell_pressed("F1")     # 브룬 → 앞1 (녹 앞2와 좌우 인접)
	_check(_board._engine.solo_state_of(_board._engine.get_unit("A")) == "crowded" and _board._unit_views["A"]._solo_label.text.find("붙어 있음") >= 0, "붙이면 미리보기 즉시 '붙어 있음'")
	_board._exp.party = saved_party
	_board._hero_loadout = _board._exp.party
	_board._refresh_prep()

	# 4) 준비 단계 무기 교체: 전투 시작 안 함 · 보관함에 없는 무기는 잠김
	_check(not _board._exp.can_equip(0, "B") and not _board._exp.equip(0, "B"), "보관함에 없는 무기는 못 끼움")
	_board._exp.stash.append("B")
	_board._on_weapon_choice(0, "B")
	_check(str(_board._exp.party[0]["weapon_id"]) == "B" and str(_board._engine.get_unit("A")["skill_id"]) == "W-B", "보관함 활 장착 → 변칙 스킬(활대 강타)")
	_check(str(_board._engine.get_unit("A")["weapon_kind"]) == "variation", "변칙 표시")
	_check(_board._engine.tick == 0 and _board._phase == "PREP" and _board._start_button.visible, "무기 교체해도 전투는 시작되지 않음")
	_board._on_weapon_choice(0, "S")
	_check(str(_board._engine.get_unit("A")["skill_id"]) == "W-S", "정석 검으로 되돌리기")
	_board._exp.stash.clear()
	_board._exp.party.remove_at(1)          # 리아 제거 → 브룬 1인으로 되돌려 아래 루프 확인
	_board._exp.party[0]["slot"] = "F2"
	_board._refresh_prep()

	# 5) 전투 시작 → 승리 → 보상 선택 (전리품 + 영입)
	_board._on_start_pressed()
	_check(_board._phase == "BATTLE" and _board._exp.phase == "BATTLE" and not _board._start_button.visible, "'전투 시작' → 전투 진행 상태")
	_check(not _board._info_bar.visible and _board._selected_slot == "", "전투 중에는 하단 정보/무기 바가 닫힘")
	_board._on_weapon_choice(0, "T")
	_check(str(_board._exp.party[0]["weapon_id"]) == "S", "전투 중 무기 교체 금지")
	_run_to_end()
	_check(_board._last_result == "WIN" and _board._phase == "REWARD", "1전투 승리 → 보상 단계 (got %s / %s)" % [_board._last_result, _board._phase])
	_check(_board._next_button.visible and _board._next_button.text.find("보상") >= 0 and _board._overlay == null, "'보상 고르기' 버튼 (아직 자동으로 넘어가지 않음)")
	_board._on_next_pressed()
	_check(_board._overlay != null and _board._overlay.find_child("Advance", true, false) != null, "보상 선택 패널 표시")
	var loot: Array = _board._exp.offers["loot"]
	_check(loot.size() == 2 and str(loot[0]) == "S", "전리품 후보 2개(첫째는 이 전투 보상: 일반 검)")
	_check(_board._exp.offers["recruits"].size() == 3 and _board._exp.offers["traits"].size() == 3, "영입 후보 3명 · 단련 후보 3개")
	_check(_board._overlay.find_child("Advance", true, false).disabled, "고르기 전에는 '다음 준비 단계' 비활성")
	var extra: String = str(loot[1])
	_check(_press("Loot_" + extra) and _board._exp.stash == [extra], "전리품 1개 → 보관함에 추가")
	_check(not _press("Loot_S"), "전리품은 1개만 고를 수 있음")
	var recruit_id: String = str(_board._exp.offers["recruits"][0])
	var rbtn: Button = _board._overlay.find_child("Recruit_" + recruit_id, true, false)
	_check(rbtn != null and rbtn.icon != null and rbtn.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "영입 카드 버튼에 스프라이트 아이콘")
	_check(_press("Recruit_" + recruit_id) and _board._exp.party.size() == 2, "동료 영입 → 파티 2명")
	_check(str(_board._exp.party[1]["weapon_id"]) == _board._exp.standard_weapon_for(str(_board._exp.party[1]["class_id"])), "영입 동료는 정석 무기 착용")
	_check(not _press("Train_" + str(_board._exp.offers["traits"][0])), "영입했으면 단련은 선택할 수 없음(둘 중 하나)")
	_check(_press("Advance") and _board._phase == "PREP" and _board._exp.stage_idx == 2, "다음 준비 단계 → 전투 2 준비")
	_check(_board._engine.tick == 0 and _board._stage_idx == 2 and _board._engine.encounter["id"] == "stage_2", "전투 2 준비 화면(적 편성 표시)")
	_check(str(_board._exp.stash[0]) == extra, "보관함 무기는 다음 준비 단계에서도 유지")
	var can_use: bool = _board._exp.can_equip(0, extra)
	_board._on_weapon_choice(0, extra)
	_check(can_use and str(_board._engine.get_unit("A")["weapon_id"]) == extra, "보관함 전리품을 전사에게 장착(체험)")

	# 6) 새 원정 → 혼자 단련(특수 능력 선택)
	_board._on_new_run_pressed()
	_check(_board._run_no == 1 and _board._phase == "PREP" and _board._exp.stage_idx == 1 and _board._exp.party.size() == 1, "새 원정 시작 → 1전투 준비")
	_board._on_start_pressed()
	_run_to_end()
	_check(_board._phase == "REWARD", "새 원정도 1전투 승리 → 보상")
	_board._on_next_pressed()
	_check(_press("LootSkip") and _board._exp.stash.is_empty(), "전리품 받지 않고 넘기기")
	var trait_id: String = str(_board._exp.offers["traits"][1])
	_check(_press("Train_" + trait_id), "혼자 단련 → 특수 능력 선택")
	_check((_board._exp.party[0]["trait_ids"] as Array) == [trait_id] and int(_board._exp.party[0]["rank"]) == 1, "대장에게 특수 능력 + 단련 +1")
	_check(not _press("Recruit_" + str(_board._exp.offers["recruits"][0])), "단련했으면 영입은 선택할 수 없음")
	_check(_press("Advance") and _board._phase == "PREP", "단련 후 다음 준비 단계")
	_check((_board._engine.get_unit("A")["trait_ids"] as Array) == [trait_id], "전투 엔진에 특수 능력 전달")
	_check(_board._unit_views["A"]._name_label.text.find(str(_board._engine.traits_by_id[trait_id]["icon"])) >= 0, "타일에 특수 능력 아이콘 표시 (%s)" % _board._unit_views["A"]._name_label.text)

	# 7) 전멸 패배 → 결과 요약 + 새 원정 시작
	_board._exp.stage_idx = 3
	_board._enter_prep()
	_board._on_start_pressed()
	_run_to_end()
	_check(_board._last_result != "WIN" and _board._phase == "DEFEAT", "혼자서 3전투는 패배 → DEFEAT (got %s)" % _board._phase)
	_check(_board._next_button.visible and _board._next_button.text.find("결과") >= 0, "패배도 '원정 결과 보기'")
	_board._on_next_pressed()
	_check(_board._overlay != null and _board._overlay.find_child("NewRun", true, false) != null, "결과 요약 + '새 원정 시작' 버튼")
	_check(_press("NewRun") and _board._run_no == 2 and _board._phase == "PREP" and _board._exp.stage_idx == 1, "새 원정 시작 → 처음부터")

	# 8) 보스(4전투) 승리 → 원정 성공 요약
	var p1: Array = _board._data["qa_fixtures"]["paths"]["P1"]["stages"][3]["heroes"]
	_board._exp.run_seed = 42
	_board._exp.stage_idx = 4
	_board._exp.party = []
	for h in p1:
		var hh: Dictionary = (h as Dictionary).duplicate(true)
		hh["name"] = str(hh["id"])
		hh["card_id"] = "W01"
		hh["trait_ids"] = []
		_board._exp.party.append(hh)
	_board._enter_prep()
	_check(_board._engine.encounter["id"] == "stage_4", "보스 전투 준비")
	_board._on_start_pressed()
	_run_to_end()
	_check(_board._last_result == "WIN" and _board._phase == "VICTORY", "4전투 보스 승리 → VICTORY (got %s / %s)" % [_board._last_result, _board._phase])
	_board._on_next_pressed()
	_check(_board._overlay != null and _board._overlay.find_child("NewRun", true, false) != null, "원정 성공 요약 + 새 원정 시작")
	_check(_press("NewRun") and _board._phase == "PREP" and _board._exp.stage_idx == 1, "성공 후 새 원정")

# ============================================================
# 7차: 전장 밀착·캐릭터 확대 · 플로팅 텍스트 레인 · 하단 중앙 버튼 · 숨쉬기/눈발/타격감 · 오디오·음소거
# ============================================================

func _rect_of(c: Control) -> Rect2:
	return Rect2(c.global_position, c.size)


## 프로젝트 글꼴의 실제 줄 높이 ≈ 글자 크기 × 1.5. headless 는 MSDF 글꼴 높이를 부풀려(×3) 측정하므로
## 라벨 상자 대신 이 값을 쓴다. (Xvfb 실제 렌더 캡처에서 12px 글자 한 줄 = 18px, 시작 버튼 56px, 상단 바 48px 확인)
func _real_line_h(font_size: int) -> float:
	return float(font_size) * 1.5


func _run_v7_layout_checks() -> void:
	var ac: Dictionary = _board._ally_cells
	var ec: Dictionary = _board._enemy_cells
	var av = _board._unit_views["A"]
	var ev = _board._unit_views["E1"]

	# 1) 가운데 간격 220~280px (6차 약 500px)
	var gap: float = ec["F1"].global_position.x - (ac["F1"].global_position.x + ac["F1"].size.x)
	_check(gap >= 220.0 and gap <= 280.0, "아군↔적 가운데 간격 220~280px (실제 %.1f)" % gap)
	# 2) 스프라이트 표시 높이 155~175px
	_check(av._sprite.size.y >= 155.0 and av._sprite.size.y <= 175.0, "아군 스프라이트 표시 높이 155~175px (%s)" % str(av._sprite.size))
	_check(ev._sprite.size.y >= 155.0 and ev._sprite.size.y <= 175.0, "적 스프라이트 표시 높이 155~175px (%s)" % str(ev._sprite.size))
	# 3) 이름 라벨이 스프라이트와 겹치지 않음 + 타일 위쪽 머리글 영역에 있음
	#    (headless 는 글꼴 줄 높이가 부풀려 측정되므로 라벨 상자 대신 글꼴의 실제 줄 높이로 계산한다)
	for uid in _board._unit_views.keys():
		var v = _board._unit_views[uid]
		var text_h: float = _real_line_h(12)
		var name_bottom: float = v._name_label.position.y + text_h
		_check(v._name_label.position.y >= 0.0 and name_bottom <= v._sprite.position.y + 0.01 and v.NAME_H <= v._sprite.position.y, "타일 %s: 이름은 스프라이트 위 머리글 영역(겹침 없음) — 글자 아래 %.1f ≤ 스프라이트 위 %.1f" % [uid, name_bottom, v._sprite.position.y])
	# 4) 필드·헤더·타일·하단 큰 버튼이 720 안에서 서로 겹치지 않음 (버튼·라벨은 선언된 오프셋으로 계산)
	var tiles: Array = []
	for k in ac.keys():
		tiles.append(_rect_of(ac[k]))
	for k in ec.keys():
		tiles.append(_rect_of(ec[k]))
	var all_inside: bool = true
	var tiles_bottom: float = 0.0
	for r in tiles:
		if r.position.x < 0.0 or r.position.y < 0.0 or r.end.x > 1280.0 or r.end.y > 720.0:
			all_inside = false
		tiles_bottom = maxf(tiles_bottom, r.end.y)
	_check(all_inside, "타일 12칸이 모두 1280×720 안")
	var sbtn: Button = _board._start_button
	_check(sbtn.offset_bottom - sbtn.offset_top >= 56.0 and sbtn.custom_minimum_size.y >= 56.0 and sbtn.offset_bottom <= 720.0, "전투 시작 버튼 높이 ≥56 · 화면 안")
	_check(sbtn.offset_top >= _board.FIELD_TOP + (_board._ally_grid.get_parent().get_child(0) as Control).position.y * 0.0 + 0.0 and sbtn.offset_top >= tiles_bottom - 0.5 - (36.0 - 18.0) * 3.0, "전투 시작 버튼은 타일 3행 아래")
	# 실제 글꼴 줄 높이(18px, 헤더 12px 글자) 기준 세로 쌓임: 상단 바 → 안내 한 줄 → 헤더 → 타일 → 큰 버튼
	var hdr_h: float = _real_line_h(12)
	var field_rows_h: float = UnitViewScript.TILE_H * 3.0 + float(_board.GRID_V_SEP) * 2.0
	var real_tiles_bottom: float = _board.FIELD_TOP + hdr_h + 2.0 + field_rows_h
	_check(_board.get_node("TopBar").offset_bottom <= _board._banner_label.offset_top + 0.01, "상단 바(48) → 안내 한 줄(50~70)")
	_check(_board._banner_label.offset_bottom <= _board.FIELD_TOP + 0.01, "안내 한 줄은 헤더(뒷줄/앞줄) 시작(72) 위에서 끝남")
	_check(real_tiles_bottom <= sbtn.offset_top - 4.0, "타일 3행 끝(%.0f)이 큰 버튼 시작(%.0f) 위" % [real_tiles_bottom, sbtn.offset_top])
	_check(_board._log_panel.offset_bottom <= sbtn.offset_top, "로그 패널 아래끝이 큰 버튼 위")
	var ally_header: Control = _board._ally_grid.get_parent().get_child(0)
	_check(ally_header.global_position.y + hdr_h <= ac["B1"].global_position.y + 0.5, "헤더(뒷줄/앞줄) 글자는 첫 줄 타일 위에 있고 겹치지 않음")
	var tile_overlap: bool = false
	for i in range(tiles.size()):
		for j in range(i + 1, tiles.size()):
			if (tiles[i] as Rect2).intersects(tiles[j]):
				tile_overlap = true
	_check(not tile_overlap, "타일끼리 겹치지 않음")
	_check(_board._status_label.offset_right <= sbtn.global_position.x + 0.5 and _board._status_label.offset_bottom <= 720.0, "하단 작은 안내는 큰 버튼과 가로로 겹치지 않음")
	# 5) 대원 정보/무기 바는 가운데 간격 안(좌우 타일 사이) → 타일과 가로로 겹치지 않음
	_board._on_cell_pressed("F2")
	var info_left: float = 640.0 + _board._info_bar.offset_left
	var info_right: float = 640.0 + _board._info_bar.offset_right
	var ally_right: float = ac["F1"].global_position.x + ac["F1"].size.x
	var enemy_left: float = ec["F1"].global_position.x
	_check(_board._info_bar.visible and info_left >= ally_right and info_right <= enemy_left, "정보/무기 바는 아군·적 타일 사이 가운데 간격 안 (%.0f~%.0f ⊂ %.0f~%.0f)" % [info_left, info_right, ally_right, enemy_left])
	_check(_board._info_bar.offset_top >= _board.FIELD_TOP and _board._info_bar.offset_top < sbtn.offset_top, "정보/무기 바 위치가 필드 높이 안")
	_board._on_cell_pressed("F2")

	# 6) 플로팅 텍스트 레인: 타입별 시작 자리가 서로 다르고, 같은 타입은 6~10px 스태거
	var lanes: Dictionary = _board.FLOAT_LANES
	_check(lanes.has("damage") and lanes.has("buff") and lanes.has("event"), "플로팅 레인 3종(damage / buff / event)")
	_check(lanes["buff"].x < lanes["damage"].x and lanes["event"].x > lanes["damage"].x and lanes["event"].y < lanes["damage"].y and lanes["buff"].y > lanes["damage"].y, "레인: 피해=상단 중앙 · 흡수/버프=좌측 아래 · 사건=오른쪽 위")
	_board._clear_beam_layer()
	_board._float_seq.clear()
	var center: Vector2 = _board._unit_center("A")
	var f_dmg: Label = _board._spawn_float("-10", center, Color.WHITE, 28, "damage")
	var f_abs: Label = _board._spawn_float("🛡️ 흡수 10", center, Color.WHITE, 18, "buff")
	var f_evt: Label = _board._spawn_float("🎯 노출", center, Color.WHITE, 22, "event")
	# 글자 크기 기준의 대략적 상자(가로 = 글자 수 × 크기 × 0.75, 세로 = 크기 × 1.3)로 겹침을 검사
	var boxes: Array = []
	for pair in [[f_dmg, "-10", 28], [f_abs, "🛡️ 흡수 10", 18], [f_evt, "🎯 노출", 22]]:
		var c: Vector2 = (pair[0] as Label).get_meta("center")
		var bs := Vector2(float((pair[1] as String).length()) * float(pair[2]) * 0.75, float(pair[2]) * 1.3)
		boxes.append(Rect2(c - bs * 0.5, bs))
	_check(not boxes[0].intersects(boxes[1]) and not boxes[0].intersects(boxes[2]) and not boxes[1].intersects(boxes[2]), "-10 / 🛡️ 흡수 / 🎯 노출 라벨이 같은 순간에 떠도 서로 겹치지 않음")
	var f_dmg2: Label = _board._spawn_float("-11", center, Color.WHITE, 28, "damage")
	var f_dmg3: Label = _board._spawn_float("-12", center, Color.WHITE, 28, "damage")
	var d12: float = (f_dmg.get_meta("center") as Vector2).distance_to(f_dmg2.get_meta("center"))
	var d23: float = (f_dmg2.get_meta("center") as Vector2).distance_to(f_dmg3.get_meta("center"))
	_check(d12 >= 6.0 and d23 >= 6.0 and absf((f_dmg2.get_meta("center") as Vector2).x - (f_dmg.get_meta("center") as Vector2).x) <= 20.0 and absf((f_dmg2.get_meta("center") as Vector2).y - (f_dmg.get_meta("center") as Vector2).y) <= 10.5, "같은 종류가 연달아 뜨면 10px 안팎으로 스태거 (%.1f / %.1f)" % [d12, d23])
	_check(str(f_abs.get_meta("lane")) == "buff" and str(f_evt.get_meta("lane")) == "event", "라벨에 레인 기록")
	_board._clear_beam_layer()
	_board._float_seq.clear()

	# 7) 눈발 파티클 · 숨쉬기
	var snow = _board.get_node_or_null("SnowParticles")
	_check(snow != null and snow is CPUParticles2D, "눈발 CPUParticles2D 존재")
	_check(snow != null and snow.amount >= 40 and snow.amount <= 70 and snow.emitting, "눈발 40~70개 · 방출 중 (%d)" % (snow.amount if snow != null else -1))
	_check(snow != null and snow.color.a > 0.0 and snow.color.a <= 0.6 and snow.initial_velocity_max <= 60.0, "눈발은 반투명·느림")
	_check(snow != null and snow.get_index() < _board._field.get_index(), "눈발은 전장(캐릭터·글자)보다 뒤")
	_check(av.is_idle_bobbing() and ev.is_idle_bobbing(), "대기 중인 캐릭터 숨쉬기 트윈 동작")
	for uid in _board._unit_views.keys():
		var uv = _board._unit_views[uid]
		_check(uv._bob_amp >= 2.0 and uv._bob_amp <= 4.0 and uv._bob_period >= 1.2 and uv._bob_period <= 2.2, "타일 %s: 숨쉬기 진폭 2~4px · 주기 1.2~2.2초 (%.1f / %.2f)" % [uid, uv._bob_amp, uv._bob_period])
	_check(av._sprite.position.y >= 14.0 and av._sprite.position.y <= 22.0, "숨쉬기는 스프라이트 자식만 움직임(타일 position 은 돌진 트윈용으로 그대로)")

	# 8) 타격감: 아주 짧고 약하게
	_check(_board.SHAKE_PX_LIGHT >= 2.0 and _board.SHAKE_PX_HEAVY <= 4.0 and _board.SHAKE_SEC <= 0.12 and _board.FLASH_ALPHA <= 0.15, "흔들림 2~4px·0.1초, 번쩍임 알파 ≤0.15")
	_board._hit_juice(3.0)
	_check(_board._shake_tween != null and _board._shake_tween.is_valid() and _board._flash_rect.color.a > 0.0 and _board._flash_rect.color.a <= 0.15, "적중 주스: 흔들림 + 약한 번쩍임 시작")
	_check(_board._flash_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "번쩍임 레이어는 입력을 막지 않음")

	# 9) 오디오 · 소리 버튼
	var audio = _board.get_node_or_null("AudioManager")
	_check(audio != null and audio == _board._audio, "Main 씬에 AudioManager 노드 존재")
	_check(audio != null and audio.has_method("play_sfx") and audio.has_method("set_muted") and audio.has_method("start_bgm") and audio.has_method("is_muted"), "AudioManager API: play_sfx / set_muted / start_bgm / is_muted")
	_check(not audio.enabled, "headless 에서는 실제 재생을 끄고 조용히 동작")
	var AudioScript = preload("res://scripts/ui/audio_manager.gd")
	_check(ResourceLoader.exists(AudioScript.AUDIO_DIR + AudioScript.BGM_FILE) and AudioScript.BGM_FILE == "bgm_frost_pass.ogg", "BGM 파일 bgm_frost_pass.ogg")
	var want_sfx := {"sword": "sfx_sword.wav", "bow": "sfx_bow.wav", "magic": "sfx_magic.wav", "chain": "sfx_chain.wav", "shield": "sfx_shield.ogg", "win": "sfx_win.wav", "lose": "sfx_lose.wav", "click": "sfx_click.ogg"}
	for k in want_sfx.keys():
		_check(AudioScript.SFX_FILES.get(k) == want_sfx[k] and ResourceLoader.exists(AudioScript.AUDIO_DIR + want_sfx[k]), "SFX %s → %s (파일명·경로 고정)" % [k, want_sfx[k]])
	var bgm_res = load(AudioScript.AUDIO_DIR + AudioScript.BGM_FILE)
	_check(bgm_res is AudioStreamOggVorbis and bgm_res.loop, "BGM 은 루프 import")
	_check(AudioScript.BGM_VOLUME_DB < AudioScript.SFX_VOLUME_DB.values().min(), "BGM 볼륨이 모든 SFX 보다 작음")
	var sb: Button = _board._sound_button
	_check(sb != null and sb.get_parent() == _board._new_run_button.get_parent(), "소리 버튼이 상단 바에 있음")
	_check(sb.custom_minimum_size.y == _board._new_run_button.custom_minimum_size.y and sb.get_theme_font_size("font_size") == _board._new_run_button.get_theme_font_size("font_size"), "소리 버튼은 기존 버튼과 같은 높이·글자 크기")
	_check(sb.text == "소리 ON" and not audio.is_muted(), "처음엔 소리 ON")
	sb.emit_signal("pressed")
	_check(audio.is_muted() and sb.text == "소리 OFF", "눌러서 음소거 → 버튼에 소리 OFF 표시")
	_check(not audio.play_sfx("sword", 5000), "음소거 중에는 효과음 요청을 받지 않음")
	sb.emit_signal("pressed")
	_check(not audio.is_muted() and sb.text == "소리 ON", "다시 눌러 해제 → 소리 ON")
	# 겹침 제한: 같은 소리는 최소 간격 안에서 한 번만, 다른 소리는 따로
	audio.reset_counts()
	_check(audio.play_sfx("sword", 10000), "sword 첫 재생 허용")
	_check(not audio.play_sfx("sword", 10020), "같은 틱(50ms) 안의 sword 는 건너뜀")
	_check(audio.play_sfx("magic", 10020), "다른 종류(magic)는 따로 허용")
	_check(audio.play_sfx("sword", 10000 + AudioScript.MIN_GAP_MS["sword"]), "최소 간격 뒤에는 다시 허용")
	_check(not audio.play_sfx("nope", 20000), "없는 이름은 무시")
	_check(audio.get_play_count("sword") == 2 and audio.get_play_count("magic") == 1, "재생 집계 sword 2 · magic 1")
	# BGM: 첫 입력 전에는 대기, 첫 클릭 뒤 시작
	_check(not audio.is_bgm_started(), "첫 입력 전에는 BGM 대기(자동재생 정책)")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	audio._input(click)
	_check(audio.is_bgm_started(), "첫 클릭/탭 뒤 BGM 시작")
	audio.reset_counts()
	_board._sfx("click")
	_check(audio.get_play_count("click") == 1, "보드의 _sfx('click') 가 AudioManager 로 연결")
	audio.reset_counts()
	# 하단 큰 버튼 자리/스타일: 전투 시작 = 다음(보상) 버튼
	var nb: Button = _board._next_button
	_check(nb.get_parent() == _board and nb.custom_minimum_size.y >= 56.0 and nb.offset_bottom - nb.offset_top >= 56.0, "다음/보상 버튼은 로그 패널 밖 하단에 있고 높이 ≥56")
	_check(is_equal_approx(nb.offset_top, _board._start_button.offset_top) and is_equal_approx(nb.offset_left, _board._start_button.offset_left) and is_equal_approx(nb.offset_right, _board._start_button.offset_right) and nb.anchor_left == _board._start_button.anchor_left, "다음/보상 버튼은 전투 시작 버튼과 같은 자리")
	_check((nb.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == (_board._start_button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color and nb.get_theme_font_size("font_size") == _board._start_button.get_theme_font_size("font_size"), "다음/보상 버튼은 전투 시작과 같은 강조 스타일")


func _run_v7_quick_demo_checks() -> void:
	# 빠른 데모 4타일: 숨쉬기 위상·주기가 유닛마다 다름
	var combos: Dictionary = {}
	for uid in _board._unit_views.keys():
		var uv = _board._unit_views[uid]
		combos["%.1f/%.1f" % [uv._bob_phase, uv._bob_period]] = true
		_check(uv.is_idle_bobbing(), "빠른 데모 타일 %s 숨쉬기 동작" % uid)
	_check(combos.size() >= 2, "숨쉬기 위상/주기가 유닛마다 다름 (%d종)" % combos.size())
	var kv = _board._unit_views["A"]
	kv.refresh({"hp": 0, "max_hp": 10, "shield": 0})
	_check(not kv.is_idle_bobbing() and is_equal_approx(kv._sprite.position.y, kv.SPRITE_AREA.position.y), "쓰러지면(KO) 숨쉬기 멈추고 제자리")
	kv.refresh({"hp": 10, "max_hp": 10, "shield": 0})
	_check(kv.is_idle_bobbing(), "KO 해제 시 숨쉬기 재개")


func _run_v7_battle_end_checks() -> void:
	var audio = _board._audio
	_check(audio.get_play_count("win") >= 1, "승리 효과음 요청")
	_check(audio.get_play_count("sword") + audio.get_play_count("bow") + audio.get_play_count("magic") >= 1, "전투 중 무기 효과음 요청")
	_check(_board._banner_label.text.find("승리") >= 0, "로그 패널 없이도 상단 한 줄에 결과 표시")
	var nb: Button = _board._next_button
	_check(nb.visible and nb.get_parent() == _board and nb.offset_bottom - nb.offset_top >= 56.0 and nb.offset_bottom <= 720.0, "전투 종료: 하단 중앙 큰 버튼(높이 ≥56) 표시")
	_check(is_equal_approx(nb.offset_left + nb.offset_right, 0.0) and nb.anchor_left == 0.5 and nb.anchor_right == 0.5, "다음 버튼은 가로 가운데")
	# 로그는 [로그] 버튼을 눌렀을 때만
	_board._log_button.emit_signal("pressed")
	_check(_board._log_panel.visible and _board._log_label.text.length() > 0, "[로그] 를 눌렀을 때만 열리고 기록이 들어 있음")
	_board._log_button.emit_signal("pressed")
	_check(not _board._log_panel.visible, "[로그] 다시 눌러 닫기")
	_check(_board._log_panel.offset_bottom <= nb.offset_top, "로그 패널이 큰 버튼과 겹치지 않음")
	# 적중 주스가 실제 전투에서 한 번 이상 일어났는지
	_check(_board._shake_tween != null, "전투 중 적중 시 짧은 흔들림이 일어남")
	_check((_board._field.position - _board._field_home).length() <= 4.5, "전장 흔들림은 4px 이내")
	_check(_board._float_seq.get("damage", 0) > 0, "피해 숫자가 damage 레인으로 뜸")


const UnitViewScript = preload("res://scripts/ui/unit_view.gd")
