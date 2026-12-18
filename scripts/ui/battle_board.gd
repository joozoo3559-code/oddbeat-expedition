extends Control
## 《엇박자 원정대》 Phase 1 — 전투 보드 UI (적 보드 + 2×3 아군 보드)
##
## · engine.combat_engine.gd 만 규칙을 판정한다. 이 스크립트는 engine.events[] 를 소비해
##   캐릭터 타일 갱신 · Line2D 연쇄 빔 · 떠오르는 피해/보호막 라벨 · 최근 사건 로그를 그린다.
## · 배속 1×/2×/4× 는 UI가 틱을 소비하는 속도만 바꾼다(논리 결과 동일, PHASE1-SPEC U10).
## · ① 정석 무기 기본 장착: 대원은 정석 무기(전사=검 / 마법사=지팡이 / 정찰자=활)로 시작하고,
##   왼쪽 패널에서 무기를 바꿔 끼우면 변칙 스킬이 열린다(전투 다시 시작).

const CombatEngine = preload("res://scripts/core/combat_engine.gd")
const DataLoader = preload("res://scripts/core/data_loader.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")

const TAG_COLORS := {
	"N": Color("#ffd166"),
	"C": Color("#7ad7ff"),
	"T": Color("#ff8a5c"),
	"P": Color("#6fe3a1"),
	"W": Color("#a8c8ff")
}
# 소시오패스 상태 색: 각성 / 광란 / 붙어 있음 (색만이 아니라 아이콘+이름으로 병기)
const SOLO_COLORS := {
	"awakened": Color("#c9a8ff"),
	"frenzy": Color("#ff6b9a"),
	"crowded": Color("#9aa7bd")
}
const ENEMY_CELL_ORDER := ["B1", "B2", "B3", "F1", "F2", "F3"]
const ALLY_CELL_ORDER := ["F1", "F2", "F3", "B1", "B2", "B3"]
const WEAPON_ORDER := ["S", "B", "T"]

var _data: Dictionary = {}
var _engine: CombatEngine = null
var _stage_idx: int = 1
var _hero_loadout: Array = []
var _speed: float = 1.0
var _paused: bool = false
var _acc: float = 0.0
var _log_lines: Array = []
var _last_result: String = ""

var _unit_views: Dictionary = {}     # unit_id -> UnitView
var _slot_views: Dictionary = {}     # "ally:F2" -> UnitView / "enemy:F2" -> UnitView
var _weapon_buttons: Dictionary = {} # "0:S" -> Button
var _demo_mode: int = 0              # 0 기본 파티 / 1 소시오패스 혼자 / 2 소시오패스 + 동료 붙임 (labels.demo_modes)
var _demo_button: Button

# --- 노드 ---
var _beam_layer: Control
var _enemy_grid: GridContainer
var _ally_grid: GridContainer
var _timer_label: Label
var _stage_label: Label
var _banner_label: Label
var _enemy_title: Label
var _log_label: Label
var _result_label: Label
var _next_button: Button
var _speed_buttons: Dictionary = {}
var _weapon_rows: VBoxContainer
var _status_label: Label
var _rules_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_data = DataLoader.load_data()
	_init_demo_loadout()
	_build_ui()
	_start_stage(1)


# ============================================================
# 초기 대원 구성 (① 정석 무기 기본 장착)
# ============================================================

func _init_demo_loadout() -> void:
	# 기본 예시 파티: 브룬(전사·예민함·검) + 리아(마법사·천재·지팡이) + 팁(정찰자·노력형·활)
	# 세 명 모두 정석 무기로 시작한다.
	_hero_loadout = [
		{"card_id": "W01", "id": "A", "name": "브룬", "class_id": "W", "personality_id": "sensitive", "weapon_id": "S", "slot": "F2", "rank": 0},
		{"card_id": "M01", "id": "B", "name": "리아", "class_id": "M", "personality_id": "genius", "weapon_id": "T", "slot": "B2", "rank": 0},
		{"card_id": "R01", "id": "C", "name": "팁", "class_id": "R", "personality_id": "effort", "weapon_id": "B", "slot": "B3", "rank": 0}
	]
	# 카드 기본 무기는 데이터의 정석 무기를 따른다
	var cards: Dictionary = DataLoader.index_by_id(_data.get("cards", []))
	for h in _hero_loadout:
		var card: Dictionary = cards.get(str(h["card_id"]), {})
		if not card.is_empty():
			h["name"] = str(card.get("name", h["name"]))
			h["personality_id"] = str(card.get("personality_id", h["personality_id"]))
		var std: Dictionary = _data.get("standard_weapon", {})
		h["weapon_id"] = str(std.get(str(h["class_id"]), h["weapon_id"]))


# ============================================================
# 화면 구성
# ============================================================

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#121624")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 6)
	margin.add_child(main)

	# ---- 상단 바 ----
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	main.add_child(top)

	var title := Label.new()
	title.text = "⚔ 엇박자 원정대"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#f2f6ff"))
	top.add_child(title)

	_stage_label = Label.new()
	_stage_label.add_theme_font_size_override("font_size", 15)
	_stage_label.add_theme_color_override("font_color", Color("#9fb3d9"))
	_stage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_stage_label)

	_timer_label = Label.new()
	_timer_label.text = "0.0초"
	_timer_label.custom_minimum_size = Vector2(84, 0)
	_timer_label.add_theme_font_size_override("font_size", 20)
	_timer_label.add_theme_color_override("font_color", Color("#ffd166"))
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_timer_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	var group := ButtonGroup.new()
	for entry in [["1×", 1.0], ["2×", 2.0], ["4×", 4.0]]:
		var sbtn := Button.new()
		sbtn.text = str(entry[0])
		sbtn.toggle_mode = true
		sbtn.button_group = group
		sbtn.custom_minimum_size = Vector2(56, 34)
		sbtn.add_theme_font_size_override("font_size", 15)
		sbtn.pressed.connect(_on_speed_button.bind(float(entry[1])))
		top.add_child(sbtn)
		_speed_buttons[float(entry[1])] = sbtn

	var restart_btn := Button.new()
	restart_btn.text = "⟲ 처음부터"
	restart_btn.custom_minimum_size = Vector2(96, 34)
	restart_btn.add_theme_font_size_override("font_size", 13)
	restart_btn.pressed.connect(_on_restart_pressed)
	top.add_child(restart_btn)

	# ---- 가운데 3열 ----
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 10)
	main.add_child(middle)

	# 왼쪽 패널: 사건 표시 + 무기 바꾸기
	var left_panel := _make_panel()
	left_panel.custom_minimum_size = Vector2(252, 0)
	middle.add_child(left_panel)
	var left_box := VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 4)
	left_panel.add_child(left_box)

	left_box.add_child(_make_label("사건 표시", 15, Color("#f2f6ff")))
	var tags: Dictionary = _data.get("tags", {})
	var tag_desc := {
		"N": "🎯 노출 — 적 공격의 시작 · 적 특수 예고",
		"C": "⚡ 공명 — 노력형이 받아 🔥 추격",
		"T": "🔥 추격 — 경쟁심이 받아 +12",
		"P": "🛡️ 보호 — 침착함이 받아 기본공격 +8",
		"W": "❄️ 경고 — 서리 1초 전 예고 · 예민함"
	}
	for t in ["N", "C", "T", "P", "W"]:
		var tag_row := _make_label(str(tag_desc.get(t, str(tags.get(t, {}).get("label", t)))), 10, TAG_COLORS.get(t, Color("#c6d4f0")))
		tag_row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left_box.add_child(tag_row)

	var sep0 := HSeparator.new()
	left_box.add_child(sep0)
	left_box.add_child(_make_label("파티 시험", 14, Color("#f2f6ff")))
	_demo_button = Button.new()
	_demo_button.custom_minimum_size = Vector2(0, 28)
	_demo_button.add_theme_font_size_override("font_size", 11)
	_demo_button.pressed.connect(_on_demo_button)
	left_box.add_child(_demo_button)
	var demo_hint := _make_label("눌러서 바꿔요. 소시오패스는 위·아래·양옆에 동료가 없을 때만 각성해요.", 10, Color("#9fb3d9"))
	demo_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_box.add_child(demo_hint)
	_update_demo_button()

	var sep1 := HSeparator.new()
	left_box.add_child(sep1)
	left_box.add_child(_make_label("무기 바꾸기 (정석 ↔ 변칙)", 14, Color("#f2f6ff")))
	var swap_hint := _make_label("정석 무기(전사=검 · 마법사=지팡이 · 정찰자=활)로 시작해요. 전리품 무기로 바꿔 끼우면 변칙 스킬이 열립니다.", 10, Color("#9fb3d9"))
	swap_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_box.add_child(swap_hint)
	_weapon_rows = VBoxContainer.new()
	_weapon_rows.add_theme_constant_override("separation", 3)
	left_box.add_child(_weapon_rows)

	# 가운데: 적 보드 + 2×3 아군 보드
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 4)
	middle.add_child(center)

	_enemy_title = _make_label("적", 14, Color("#ffb3a1"))
	center.add_child(_enemy_title)
	var enemy_center := CenterContainer.new()
	center.add_child(enemy_center)
	_enemy_grid = GridContainer.new()
	_enemy_grid.columns = 3
	_enemy_grid.add_theme_constant_override("h_separation", 8)
	_enemy_grid.add_theme_constant_override("v_separation", 6)
	enemy_center.add_child(_enemy_grid)

	_banner_label = _make_label("", 12, Color("#a8c8ff"))
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.custom_minimum_size = Vector2(0, 22)
	_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	center.add_child(_banner_label)

	var ally_title := _make_label("우리 대원 — 위·아래·양옆으로 붙어야 연쇄! (대각선 X)", 14, Color("#a1f0c9"))
	center.add_child(ally_title)
	var ally_center := CenterContainer.new()
	center.add_child(ally_center)
	_ally_grid = GridContainer.new()
	_ally_grid.columns = 3
	_ally_grid.add_theme_constant_override("h_separation", 8)
	_ally_grid.add_theme_constant_override("v_separation", 6)
	ally_center.add_child(_ally_grid)

	# 오른쪽 패널: 최근 사건 + 결과 + 규칙 요약
	var right_panel := _make_panel()
	right_panel.custom_minimum_size = Vector2(292, 0)
	middle.add_child(right_panel)
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 4)
	right_panel.add_child(right_box)

	right_box.add_child(_make_label("최근 사건", 15, Color("#f2f6ff")))
	_log_label = _make_label("", 11, Color("#c6d4f0"))
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(_log_label)

	_result_label = _make_label("", 16, Color("#ffd166"))
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(_result_label)

	_next_button = Button.new()
	_next_button.text = "다음 전투 →"
	_next_button.custom_minimum_size = Vector2(0, 34)
	_next_button.visible = false
	_next_button.pressed.connect(_on_next_pressed)
	right_box.add_child(_next_button)

	var sep2 := HSeparator.new()
	right_box.add_child(sep2)
	right_box.add_child(_make_label("꼭 알아둘 규칙", 13, Color("#f2f6ff")))
	var rules: Array = _data.get("ui_rules_ko", [])
	var rule_lines: Array = []
	for i in range(mini(rules.size(), 6)):
		rule_lines.append("· " + str(rules[i]))
	_rules_label = _make_label("\n".join(rule_lines), 9, Color("#9fb3d9"))
	_rules_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(_rules_label)

	# ---- 하단 바 ----
	var bottom := HBoxContainer.new()
	main.add_child(bottom)
	_status_label = _make_label("키보드: 1 / 2 / 4 배속 · Space 일시정지 · R 다시 시작 · N 다음 전투", 11, Color("#7f90b3"))
	bottom.add_child(_status_label)
	var bspacer := Control.new()
	bspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(bspacer)
	var seed_note := _make_label("서리 고개 4전투 · Phase 1 뼈대", 11, Color("#7f90b3"))
	bottom.add_child(seed_note)

	# ---- 연출 레이어 (Line2D 빔 + 떠오르는 라벨) ----
	_beam_layer = Control.new()
	_beam_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_beam_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam_layer.z_index = 50
	add_child(_beam_layer)

	_set_speed_visual(1.0)


func _make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1b2135")
	sb.border_color = Color("#2e3858")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	return panel


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


# ============================================================
# 전투 시작 · 보드 구성
# ============================================================

func _start_stage(stage_idx: int) -> void:
	_stage_idx = clampi(stage_idx, 1, maxi(1, _data.get("encounters", []).size()))
	_sync_demo_ranks()
	_acc = 0.0
	_paused = false
	_last_result = ""
	_log_lines = []
	_result_label.text = ""
	_next_button.visible = false
	_clear_beam_layer()

	var seed: int = (42 + (_stage_idx - 1) * int(_data["balance"].get("combat_seed_step", 1009))) & 0xFFFFFFFF
	var hero_defs: Array = []
	for h in _hero_loadout:
		hero_defs.append({
			"id": str(h["id"]), "card_id": str(h["card_id"]), "name": str(h["name"]),
			"slot": str(h["slot"]), "class_id": str(h["class_id"]),
			"weapon_id": str(h["weapon_id"]), "personality_id": str(h["personality_id"]),
			"rank": int(h["rank"])
		})
	_engine = CombatEngine.new()
	_engine.setup(_data, _stage_idx, seed, hero_defs, true)

	var enc: Dictionary = _engine.encounter
	_stage_label.text = "서리 고개 %d/4 · %s" % [_stage_idx, str(enc.get("name", ""))]
	_enemy_title.text = "적 — %s" % str(enc.get("name", ""))
	_banner_label.text = _stage_banner_text()

	_rebuild_boards()
	_rebuild_weapon_panel()
	_append_log("전투 %d — %s 시작 (시드 %d)" % [_stage_idx, str(enc.get("name", "")), seed])
	_update_timer()


func _stage_banner_text() -> String:
	if _engine == null:
		return ""
	if bool(_engine.hazard_enabled):
		return "❄️ 서리: 6·18·30·42·54초에 세로줄 하나가 얼어붙어 6 피해 (1초 전 경고 · 맞으면 다음 기본 공격 지연)"
	return "❄️ 서리 없음 — 첫 전투에는 서리 경고가 없어요."


func _rebuild_boards() -> void:
	for c in _enemy_grid.get_children():
		_enemy_grid.remove_child(c)
		c.queue_free()
	for c in _ally_grid.get_children():
		_ally_grid.remove_child(c)
		c.queue_free()
	_unit_views.clear()
	_slot_views.clear()

	# 적 보드: 위쪽 = 적 뒷줄(B1~B3), 아래쪽 = 적 앞줄(F1~F3) — 우리 앞줄과 마주 본다
	for slot in ENEMY_CELL_ORDER:
		var enemy: Dictionary = {}
		for e in _engine.enemies:
			if str(e["slot"]) == slot:
				enemy = e
				break
		if enemy.is_empty():
			_enemy_grid.add_child(_make_placeholder("적 " + DataLoader.slot_name(_data, slot)))
		else:
			var view := _make_unit_view(enemy, "enemy:" + slot)
			_enemy_grid.add_child(view)

	# 아군 보드: 위쪽 = 앞줄(F1~F3), 아래쪽 = 뒷줄(B1~B3)
	for slot in ALLY_CELL_ORDER:
		var hero: Dictionary = {}
		for h in _engine.heroes:
			if str(h["slot"]) == slot:
				hero = h
				break
		if hero.is_empty():
			_ally_grid.add_child(_make_placeholder("빈칸 · " + DataLoader.slot_name(_data, slot)))
		else:
			var view := _make_unit_view(hero, "ally:" + slot)
			_ally_grid.add_child(view)


func _make_placeholder(text: String) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(UnitView.TILE_W, UnitView.TILE_H)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.105, 0.13, 0.21, 0.55)
	sb.border_color = Color(0.25, 0.31, 0.47, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	p.add_theme_stylebox_override("panel", sb)
	var lbl := _make_label(text, 11, Color(0.55, 0.63, 0.78, 0.8))
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p


func _make_unit_view(unit: Dictionary, key: String) -> UnitView:
	var view := UnitView.new()
	var info: Dictionary = {}
	if bool(unit["is_enemy"]):
		var edef: Dictionary = _engine.enemies_by_id.get(str(unit["enemy_id"]), {})
		var sp: Dictionary = edef.get("special", {})
		info = {
			"id": str(unit["id"]), "is_enemy": true, "slot": str(unit["slot"]),
			"name": str(unit["name"]), "slot_text": "적 " + DataLoader.slot_name(_data, str(unit["slot"])),
			"person_text": "%s\n%s %d" % [str(edef.get("glyph", "👾")), str(sp.get("name", "")), int(sp.get("damage", 0))],
			"badge_text": "1초 전 🎯 노출 예고",
			"badge_color": "#ffb3a1",
			"body_color": str(edef.get("color", "#8fa7c9")),
			"weapon_icon": str(edef.get("glyph", ""))
		}
	else:
		var cls: Dictionary = _engine.classes_by_id.get(str(unit["class_id"]), {})
		var pers: Dictionary = _engine.personalities_by_id.get(str(unit["personality_id"]), {})
		var wpn: Dictionary = _engine.weapons_by_id.get(str(unit["weapon_id"]), {})
		var sk: Dictionary = _engine.skill_of(str(unit["class_id"]), str(unit["weapon_id"]))
		var kind_label: String = _engine.weapon_kind_label_for(str(unit["class_id"]), str(unit["weapon_id"]))
		var is_variation: bool = _engine.weapon_kind_for(str(unit["class_id"]), str(unit["weapon_id"])) == "variation"
		var ev: Dictionary = sk.get("event", {})
		var ev_tag: String = str(ev.get("tag", ""))
		info = {
			"id": str(unit["id"]), "is_enemy": false, "slot": str(unit["slot"]),
			"name": "%s · %s" % [str(unit["name"]), str(cls.get("name", ""))],
			"slot_text": "%s · %s" % [DataLoader.slot_name(_data, str(unit["slot"])), DataLoader.rank_label(_data, int(unit["rank"]))],
			"person_text": "%s\n%s → %s" % [str(pers.get("name", "")), str(pers.get("input_ko", "")), str(pers.get("output_ko", ""))],
			"badge_text": "%s · %s · %s %s" % [kind_label, str(wpn.get("name", "")), str(sk.get("name", "")), str(_data["tags"].get(ev_tag, {}).get("icon", ""))],
			"badge_color": "#ffb347" if is_variation else "#9fb3d9",
			"body_color": str(cls.get("color", "#8fb4ff")),
			"weapon_icon": str(wpn.get("icon", "")),
				"weapon_id": str(unit["weapon_id"])
		}
	view.configure(info)
	view.refresh(unit)
	_apply_solo_badge(view, unit)
	if bool(unit["is_enemy"]):
		_unit_views[str(unit["id"])] = view
		_slot_views[key] = view
	else:
		_unit_views[str(unit["id"])] = view
		_slot_views[key] = view
	return view


func _rebuild_weapon_panel() -> void:
	for c in _weapon_rows.get_children():
		_weapon_rows.remove_child(c)
		c.queue_free()
	_weapon_buttons.clear()
	for i in range(_hero_loadout.size()):
		var h: Dictionary = _hero_loadout[i]
		var row_box := VBoxContainer.new()
		row_box.add_theme_constant_override("separation", 1)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 3)
		var nm := _make_label("%s (%s)" % [str(h["name"]), str(_engine.classes_by_id.get(str(h["class_id"]), {}).get("name", ""))], 11, Color("#c6d4f0"))
		nm.custom_minimum_size = Vector2(58, 0)
		nm.clip_text = true
		line.add_child(nm)
		for wid in WEAPON_ORDER:
			var wbtn := Button.new()
			wbtn.text = str(_engine.weapons_by_id.get(wid, {}).get("name", wid))
			wbtn.toggle_mode = true
			wbtn.add_theme_font_size_override("font_size", 10)
			wbtn.custom_minimum_size = Vector2(0, 24)
			wbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wbtn.set_pressed_no_signal(str(h["weapon_id"]) == wid)
			wbtn.pressed.connect(_on_weapon_choice.bind(i, wid))
			line.add_child(wbtn)
			_weapon_buttons["%d:%s" % [i, wid]] = wbtn
		row_box.add_child(line)
		var sk: Dictionary = _engine.skill_of(str(h["class_id"]), str(h["weapon_id"]))
		var kind: String = _engine.weapon_kind_label_for(str(h["class_id"]), str(h["weapon_id"]))
		var is_var: bool = _engine.weapon_kind_for(str(h["class_id"]), str(h["weapon_id"])) == "variation"
		var ev: Dictionary = sk.get("event", {})
		var tag_text: String = str(_data["tags"].get(str(ev.get("tag", "")), {}).get("label", ""))
		var summary := _make_label("  %s · %s · %s" % [kind, str(sk.get("name", "")), tag_text], 10, Color("#ffb347") if is_var else Color("#8fd6b0"))
		summary.clip_text = true
		row_box.add_child(summary)
		_weapon_rows.add_child(row_box)


# ============================================================
# 파티 시험 (소시오패스 솔로 / 동료 붙임) — 대원 구성만 바꾼다. 규칙은 엔진.
# ============================================================

func _on_demo_button() -> void:
	_set_demo_mode(_demo_mode + 1)


func _set_demo_mode(mode: int) -> void:
	var names: Array = _data.get("labels", {}).get("demo_modes", [])
	_demo_mode = posmod(mode, maxi(1, names.size()))
	_init_demo_loadout()
	if _demo_mode >= 1:
		var cards: Dictionary = DataLoader.index_by_id(_data.get("cards", []))
		var card: Dictionary = cards.get("R05", {})
		var soc: Dictionary = {
			"card_id": "R05", "id": "A", "name": str(card.get("name", "소시오패스")),
			"class_id": str(card.get("class_id", "R")), "personality_id": str(card.get("personality_id", "sociopath")),
			"weapon_id": str(_data.get("standard_weapon", {}).get(str(card.get("class_id", "R")), "B")),
			"slot": "F2", "rank": 0
		}
		_hero_loadout = [soc]
		if _demo_mode == 2:
			_hero_loadout.append({
				"card_id": "W01", "id": "B", "name": "브룬", "class_id": "W", "personality_id": "sensitive",
				"weapon_id": str(_data.get("standard_weapon", {}).get("W", "S")), "slot": "F1", "rank": 0
			})
	_update_demo_button()
	_start_stage(_stage_idx)


func _update_demo_button() -> void:
	if _demo_button == null:
		return
	var names: Array = _data.get("labels", {}).get("demo_modes", [])
	if _demo_mode < names.size():
		_demo_button.text = "파티: %s" % str(names[_demo_mode])


## 솔로 단련 루트: 소시오패스 대원의 단련 단계는 qa_fixtures 의 S3 경로(전투 번호별)를 따른다.
func _sync_demo_ranks() -> void:
	if _demo_mode == 0:
		return
	var s3: Dictionary = _data.get("qa_fixtures", {}).get("paths", {}).get("S3", {})
	var stages: Array = s3.get("stages", [])
	if _stage_idx < 1 or _stage_idx > stages.size():
		return
	var heroes: Array = stages[_stage_idx - 1].get("heroes", [])
	if heroes.is_empty():
		return
	for h in _hero_loadout:
		if str(h["personality_id"]) == "sociopath":
			h["rank"] = int(heroes[0].get("rank", 0))


# ============================================================
# 입력 · 버튼
# ============================================================

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("speed_1"):
		_on_speed_button(1.0)
	elif event.is_action_pressed("speed_2"):
		_on_speed_button(2.0)
	elif event.is_action_pressed("speed_4"):
		_on_speed_button(4.0)
	elif event.is_action_pressed("toggle_pause"):
		_paused = not _paused
		_status_label.text = "일시정지 — Space 로 다시 진행" if _paused else "키보드: 1 / 2 / 4 배속 · Space 일시정지 · R 다시 시작 · N 다음 전투"
	elif event.is_action_pressed("restart_battle"):
		_on_restart_pressed()
	elif event.is_action_pressed("next_stage") and _next_button.visible:
		_on_next_pressed()


func _on_speed_button(speed: float) -> void:
	_speed = speed
	_set_speed_visual(speed)


func _set_speed_visual(speed: float) -> void:
	for s in _speed_buttons.keys():
		var btn: Button = _speed_buttons[s]
		btn.set_pressed_no_signal(absf(float(s) - speed) < 0.001)
	_status_label.text = "배속 ×%d · Space 일시정지 · R 다시 시작 · N 다음 전투" % int(speed)


func _on_restart_pressed() -> void:
	_start_stage(1)


func _on_next_pressed() -> void:
	if _last_result == "WIN":
		if _stage_idx < _data.get("encounters", []).size():
			_start_stage(_stage_idx + 1)
		else:
			_start_stage(1)
	else:
		_start_stage(_stage_idx)


func _on_weapon_choice(hero_idx: int, weapon_id: String) -> void:
	if hero_idx < 0 or hero_idx >= _hero_loadout.size():
		return
	var h: Dictionary = _hero_loadout[hero_idx]
	if str(h["weapon_id"]) == weapon_id:
		# 이미 그 무기면 표시만 되돌린다
		_rebuild_weapon_panel()
		return
	h["weapon_id"] = weapon_id
	var kind: String = _engine.weapon_kind_label_for(str(h["class_id"]), weapon_id)
	var sk: Dictionary = _engine.skill_of(str(h["class_id"]), weapon_id)
	# 준비 단계 규칙: 전투 중에는 바꿀 수 없으므로 이 전투를 처음부터 다시 시작한다.
	_start_stage(_stage_idx)
	_append_log("무기 교체 — %s: %s(%s · %s)" % [str(h["name"]), str(_engine.weapons_by_id.get(weapon_id, {}).get("name", weapon_id)), kind, str(sk.get("name", ""))])


# ============================================================
# 틱 진행 (배속은 여기서만 다르다)
# ============================================================

func _process(delta: float) -> void:
	if _engine == null or _engine.finished or _paused:
		return
	var tick_sec: float = float(_data["balance"].get("tick_ms", 50)) / 1000.0
	_acc += delta * _speed
	var guard: int = 0
	while _acc >= tick_sec and not _engine.finished and guard < 400:
		_acc -= tick_sec
		_advance_one_tick()
		guard += 1
	_update_timer()


## 한 논리 틱 진행 + 이벤트 소비. (테스트·건너뛰기에서도 같은 함수를 쓴다)
func _advance_one_tick() -> void:
	if _engine == null or _engine.finished:
		return
	_engine.step_tick()
	_consume_events(_engine.events)
	_update_timer()


func _update_timer() -> void:
	if _engine == null:
		return
	_timer_label.text = "%.1f초" % (float(_engine.tick) / 20.0)


func _clear_beam_layer() -> void:
	if _beam_layer == null:
		return
	for c in _beam_layer.get_children():
		_beam_layer.remove_child(c)
		c.queue_free()


# ============================================================
# 엔진 이벤트 → 연출
# ============================================================

func _consume_events(evs: Array) -> void:
	var changed: Dictionary = {}
	for ev in evs:
		var etype: String = str(ev.get("type", ""))
		match etype:
			"root":
				var tag: String = str(ev["tag"])
				var col: Color = TAG_COLORS.get(tag, Color.WHITE)
				_spawn_beam(str(ev["anchor_id"]), str(ev["target_id"]), col, 3.0)
				_spawn_float(DataLoader.tag_label(_data, tag), _unit_center(str(ev["anchor_id"])), col, 14, Vector2(0, -30))
				_append_log("%s · %s 시작 (%s → %s)" % [_time_text(int(ev["tick"])), DataLoader.tag_label(_data, tag), _unit_name(str(ev["anchor_id"])), _unit_name(str(ev["target_id"]))])
			"reaction":
				var in_tag: String = str(ev["input_tag"])
				var col2: Color = TAG_COLORS.get(in_tag, Color.WHITE)
				var actor_id: String = str(ev["actor_id"])
				_spawn_beam(str(ev["anchor_id"]), actor_id, col2, 4.0)
				_spawn_beam(actor_id, str(ev["target_id"]), col2, 6.0)
				var pers: Dictionary = _engine.personalities_by_id.get(str(ev["personality_id"]), {})
				var out_tag: String = str(ev.get("output_tag", ""))
				var out_icon: String = str(_data["tags"].get(out_tag, {}).get("icon", ""))
				_spawn_float("%s %s" % [str(pers.get("name", "")), out_icon], _unit_center(actor_id), col2, 15, Vector2(0, -34))
				_append_log("%s · %s(%s) %s %s%s" % [
					_time_text(int(ev["tick"])), str(pers.get("name", "")), _unit_name(actor_id),
					str(pers.get("effect_ko", "")),
					("→ " + DataLoader.tag_label(_data, out_tag)) if out_tag != "" else "→ 연쇄 끝",
					(" (" + _unit_name(str(ev["target_id"])) + ")") if str(ev["target_id"]) != actor_id else ""
				])
				changed[actor_id] = true
				_flash_unit(actor_id, col2)
				_play_reaction_motion(actor_id, col2)
			"skill_cast":
				var sk: Dictionary = _engine.skills_by_id.get(str(ev["skill_id"]), {})
				var u: Dictionary = _engine.get_unit(str(ev["actor_id"]))
				var kind: String = _engine.weapon_kind_label_for(str(u.get("class_id", "")), str(u.get("weapon_id", "")))
				_append_log("%s · %s — %s [%s]" % [_time_text(int(ev["tick"])), _unit_name(str(ev["actor_id"])), str(sk.get("name", "")), kind])
				_flash_unit(str(ev["actor_id"]), Color("#ffd166"))
				_play_attack_motion(str(ev["actor_id"]), str(ev["target_id"]))
			"basic_cast":
				_flash_unit(str(ev["actor_id"]), Color("#dfe7ff"))
				_play_attack_motion(str(ev["actor_id"]), str(ev["target_id"]))
			"enemy_basic_cast":
				_flash_unit(str(ev["actor_id"]), Color("#ffb3a1"))
				_play_attack_motion(str(ev["actor_id"]), str(ev["target_id"]))
			"damage":
				var tid: String = str(ev["target_id"])
				var is_enemy_target: bool = bool(ev.get("target_is_enemy", false))
				var cat: String = str(ev["category"])
				var loss: int = int(ev["hp_loss"])
				var absorb: int = int(ev["absorbed"])
				var nominal: int = int(ev["nominal"])
				var fcolor: Color = Color("#ffd166")
				var fsize: int = 16
				if is_enemy_target:
					if cat == "reaction":
						fcolor = Color("#ff9f6e")
						fsize = 24
					elif cat == "skill":
						fcolor = Color("#ffe08a")
						fsize = 21
					else:
						fcolor = Color("#e6ecff")
						fsize = 14
				else:
					fcolor = Color("#ff7b7b")
					fsize = 22 if cat == "special" or cat == "hazard" else 15
				var jitter := Vector2(float((int(ev["tick"]) * 7 + tid.hash() % 11) % 5 - 2) * 12.0, 0)
				_spawn_float("-%d" % nominal, _unit_center(tid), fcolor, fsize, jitter)
				if absorb > 0:
					_spawn_float("🛡️ 흡수 %d" % absorb, _unit_center(tid), Color("#7ad7ff"), 13, jitter + Vector2(0, 18))
				if int(ev.get("reduced_by", 0)) > 0:
					_spawn_float("%s -%d" % [str(_data.get("labels", {}).get("solo_states", {}).get("frenzy", {}).get("icon", "")), int(ev["reduced_by"])], _unit_center(tid), SOLO_COLORS["frenzy"], 13, jitter + Vector2(0, 34))
				changed[tid] = true
				if loss > 0:
					_play_hit_motion(tid)
			"shield":
				var sid: String = str(ev["target_id"])
				_spawn_float("🛡️ +%d" % int(ev["amount"]), _unit_center(sid), Color("#7ad7ff"), 18, Vector2(0, 12))
				_append_log("%s · 🛡️ 보호막 %d → %s" % [_time_text(int(ev["tick"])), int(ev["amount"]), _unit_name(sid)])
				changed[sid] = true
			"shield_kept":
				changed[str(ev["target_id"])] = true
			"buff":
				var bid: String = str(ev["target_id"])
				_spawn_float("⬆ +%d" % int(ev["amount"]), _unit_center(bid), Color("#ffe08a"), 18, Vector2(0, 14))
				_append_log("%s · ⬆ 다음 기본 공격 +%d → %s" % [_time_text(int(ev["tick"])), int(ev["amount"]), _unit_name(bid)])
				changed[bid] = true
			"solo_state":
				_consume_solo_state(ev, changed)
			"warning":
				_consume_warning(ev, changed)
			"impact":
				if str(ev.get("kind", "")) == "hazard":
					_append_log("%s · ❄️ 서리 충격 %d" % [_time_text(int(ev["tick"])), int(ev["damage"])])
				else:
					_append_log("%s · ⚠️ 특수 공격 적중 %d" % [_time_text(int(ev["tick"])), int(ev["damage"])])
			"delay":
				_append_log("%s · ❄️ %s 다음 기본 공격 %s 지연" % [_time_text(int(ev["tick"])), _unit_name(str(ev["unit_id"])), ("1초" if bool(ev["is_origin"]) else "2초")])
			"ko":
				var kid: String = str(ev["unit_id"])
				_spawn_float("KO!", _unit_center(kid), Color("#ff8a8a"), 28, Vector2(0, -10))
				_append_log("%s · KO — %s" % [_time_text(int(ev["tick"])), _unit_name(kid)])
				changed[kid] = true
			"result":
				_consume_result(ev)
	# 타일 갱신
	for uid in changed.keys():
		_refresh_unit_view(str(uid))


## 소시오패스 상태가 바뀐 순간(각성 / 광란 / 붙어 있음 / 해제)을 아이콘+이름으로 알린다.
func _consume_solo_state(ev: Dictionary, changed: Dictionary) -> void:
	var uid: String = str(ev["unit_id"])
	var key: String = ""
	match str(ev["state"]):
		"awakened":
			key = "frenzy" if bool(ev.get("frenzy", false)) else "awakened"
		"crowded":
			key = "crowded"
	changed[uid] = true
	if key == "":
		return
	var info: Dictionary = _data.get("labels", {}).get("solo_states", {}).get(key, {})
	var col: Color = SOLO_COLORS.get(key, Color.WHITE)
	_spawn_float("%s %s!" % [str(info.get("icon", "")), str(info.get("name", key))], _unit_center(uid), col, 16, Vector2(0, -34))
	_append_log("%s · %s %s — %s (공격 %d%%)" % [
		_time_text(int(ev["tick"])), str(info.get("icon", "")), _unit_name(uid), str(info.get("desc", "")), int(ev.get("power_pct", 100))
	])
	_flash_unit(uid, col)


func _consume_warning(ev: Dictionary, changed: Dictionary) -> void:
	var t: int = int(ev["tick"])
	var targets: Array = ev.get("target_ids", [])
	var target_names: Array = []
	for tid in targets:
		target_names.append(_unit_name(str(tid)))
	var names_text: String = ", ".join(target_names) if not target_names.is_empty() else "빗나감(빈 줄)"
	if str(ev.get("kind", "")) == "hazard":
		var col_num: int = int(ev["col"]) + 1
		_banner_label.text = "❄️ 서리 경고 — %d번째 세로줄 (%s) · 1초 뒤 %d 피해" % [col_num, names_text, int(ev["damage"])]
		for tid in targets:
			_spawn_float("❄️ 경고", _unit_center(str(tid)), Color("#a8c8ff"), 15, Vector2(0, -28))
		_append_log("%s · ❄️ 서리 경고 — %d번째 세로줄 (%s)" % [_time_text(t), col_num, names_text])
	else:
		_banner_label.text = "⚠️ %s 예고 — %s · 1초 뒤 %d 피해" % [str(ev.get("special_name", "")), names_text, int(ev["damage"])]
		for tid in targets:
			_spawn_float("🎯 노출 예고", _unit_center(str(tid)), Color("#ffd166"), 14, Vector2(0, -28))
		_append_log("%s · ⚠️ %s 예고 → %s" % [_time_text(t), str(ev.get("special_name", "")), names_text])


func _consume_result(ev: Dictionary) -> void:
	var res: String = str(ev.get("result", ""))
	var t_sec: float = float(ev.get("tick", 0)) / 20.0
	_last_result = res
	var head: String = ""
	match res:
		"WIN":
			head = "🏆 승리!"
		"LOSS":
			head = "💀 패배"
		"TIMEOUT":
			head = "⏱ 시간 초과 (패배)"
	var stats: String = "%s %.1f초 · 최대 연쇄 %d · 반응 %d회 · 명목 피해 %d · 흡수 %d" % [
		head, t_sec, int(_engine.max_chain), int(_engine.reactions), int(_engine.nom), int(_engine.absorbed)
	]
	_result_label.text = stats
	_result_label.add_theme_color_override("font_color", Color("#ffd166") if res == "WIN" else Color("#ff9a9a"))
	if _last_result == "WIN":
		if _stage_idx < _data.get("encounters", []).size():
			var next_enc: Dictionary = _data["encounters"][_stage_idx]
			_next_button.text = "다음 전투 → %s" % str(next_enc.get("name", ""))
		else:
			_next_button.text = "원정 완료! 처음부터 다시"
	else:
		_next_button.text = "이 전투 다시 시도"
	_next_button.visible = true
	_append_log("%s %.1f초" % [head, t_sec])


# ============================================================
# 연출 도우미
# ============================================================

func _time_text(tick: int) -> String:
	return "%.2f초" % (float(tick) / 20.0)


func _unit_name(uid: String) -> String:
	if _engine == null:
		return uid
	var u: Dictionary = _engine.get_unit(uid)
	if u.is_empty():
		return uid
	return str(u.get("name", uid))


func _unit_center(uid: String) -> Vector2:
	var view: UnitView = _unit_views.get(uid)
	if view == null or not is_instance_valid(view):
		return Vector2.ZERO
	var g: Vector2 = view.get_global_rect().get_center()
	return _beam_layer.get_global_transform().affine_inverse() * g


func _flash_unit(uid: String, color: Color) -> void:
	var view: UnitView = _unit_views.get(uid)
	if view != null and is_instance_valid(view):
		view.flash(color)


## 타격 모션: 공격자가 대상 방향으로 짧게 돌진 후 복귀 (엔진 이벤트의 actor/target 만 사용)
func _play_attack_motion(actor_id: String, target_id: String) -> void:
	var view: UnitView = _unit_views.get(actor_id)
	var target_view: UnitView = _unit_views.get(target_id)
	if view == null or target_view == null or not is_instance_valid(view) or not is_instance_valid(target_view):
		return
	var dir: Vector2 = target_view.get_global_rect().get_center() - view.get_global_rect().get_center()
	view.play_attack(dir)


## 피격 모션: 붉은 플래시 + 짧은 흔들림 (HP 가 실제로 깎인 피해에만)
func _play_hit_motion(uid: String) -> void:
	var view: UnitView = _unit_views.get(uid)
	if view != null and is_instance_valid(view):
		view.play_hit()


## 성격 연쇄 발동 모션: 짧은 점프 + 반짝임
func _play_reaction_motion(uid: String, color: Color) -> void:
	var view: UnitView = _unit_views.get(uid)
	if view != null and is_instance_valid(view):
		view.play_reaction_jump(color)


func _refresh_unit_view(uid: String) -> void:
	if _engine == null:
		return
	var view: UnitView = _unit_views.get(uid)
	if view == null or not is_instance_valid(view):
		return
	var u: Dictionary = _engine.get_unit(uid)
	if not u.is_empty():
		view.refresh(u)
		_apply_solo_badge(view, u)


## 소시오패스 상태 배지: 상태·배율은 엔진 함수에서 읽고, 문구는 labels.solo_states 에서 가져온다.
func _apply_solo_badge(view: UnitView, u: Dictionary) -> void:
	if _engine == null or bool(u.get("is_enemy", false)) or _engine.passive_of(u).is_empty():
		return
	var st: String = _engine.solo_state_of(u)
	var key: String = ""
	if st == "awakened":
		key = "frenzy" if _engine.solo_frenzy_of(u) else "awakened"
	elif st == "crowded":
		key = "crowded"
	if key == "":
		view.clear_solo_badge()
		return
	var info: Dictionary = _data.get("labels", {}).get("solo_states", {}).get(key, {})
	view.set_solo_badge("%s %s · 공격 %d%%" % [str(info.get("icon", "")), str(info.get("name", key)), _engine.solo_power_pct_for(u)], SOLO_COLORS.get(key, Color.WHITE))


func _refresh_all_views() -> void:
	if _engine == null:
		return
	for uid in _unit_views.keys():
		_refresh_unit_view(str(uid))


## Line2D 연쇄 빔 (같은 자리면 작은 아치)
func _spawn_beam(from_id: String, to_id: String, color: Color, width: float) -> void:
	if _beam_layer == null:
		return
	var a: Vector2 = _unit_center(from_id)
	var b: Vector2 = _unit_center(to_id)
	if a == Vector2.ZERO and b == Vector2.ZERO:
		return
	var line := Line2D.new()
	line.width = width
	line.default_color = color
	line.antialiased = true
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	if from_id == to_id:
		# 자기 반응: 머리 위로 작은 아치
		line.points = PackedVector2Array([
			a + Vector2(-26, -6), a + Vector2(-16, -46), a + Vector2(0, -56),
			a + Vector2(16, -46), a + Vector2(26, -6)
		])
	else:
		line.points = PackedVector2Array([a, b])
	line.z_index = 5
	_beam_layer.add_child(line)
	line.modulate = Color(1, 1, 1, 1)
	var tw := line.create_tween()
	tw.tween_interval(0.10)
	tw.tween_property(line, "modulate:a", 0.0, 0.38)
	tw.tween_callback(func():
		if is_instance_valid(line):
			line.queue_free()
	)


## 떠오르는 피해/보호막 라벨
func _spawn_float(text: String, world_pos: Vector2, color: Color, font_size: int = 20, offset: Vector2 = Vector2.ZERO) -> void:
	if _beam_layer == null:
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 6)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(160, 26)
	var p: Vector2 = world_pos + offset - Vector2(80, 40)
	lbl.position = p
	lbl.z_index = 20
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam_layer.add_child(lbl)
	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position", p + Vector2(0, -40), 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75).set_delay(0.20)
	tw.set_parallel(false)
	tw.tween_callback(func():
		if is_instance_valid(lbl):
			lbl.queue_free()
	)


# ============================================================
# 최근 사건 로그
# ============================================================

func _append_log(line: String) -> void:
	_log_lines.append(line)
	while _log_lines.size() > 30:
		_log_lines.pop_front()
	_redraw_log()


func _redraw_log() -> void:
	if _log_label == null:
		return
	var start: int = maxi(0, _log_lines.size() - 13)
	var shown: Array = []
	for i in range(start, _log_lines.size()):
		shown.append(str(_log_lines[i]))
	_log_label.text = "\n".join(shown)
