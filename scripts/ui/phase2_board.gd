extends Control
## 2막 미리보기 보드 — 준비(배치·무기·미리보기) → 전투 재생 → 결과.
## 규칙 판정은 전부 core(phase2_preview / phase2_synergy / phase2_combat_runner)에서 읽고, 여기서는 그리기만 한다.
## 기존 1막 전장(배경·도트 스프라이트·UnitView·효과음)을 재사용한다. 화면 흔들림·번쩍임 없음.

const UnitView = preload("res://scripts/ui/unit_view.gd")
const Preview = preload("res://scripts/core/phase2_preview.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const Validator = preload("res://scripts/core/phase2_data_validator.gd")

signal exit_requested

const SLOT_ORDER := ["F1", "F2", "F3", "B1", "B2", "B3"]
const TILE := Vector2(192, 178)
const ROW_STEP := 180.0
const ALLY_X0 := 123.0
const FRONT_DX := 200.0
const ENEMY_X0 := 765.0
const FIELD_Y0 := 94.0
const GREEN := Color("#4be38a")
const RED := Color("#ff5a5a")
const YELLOW := Color("#ffd24a")
const ENEMY_SPRITE := {"frost_wolf": "wolf", "frost_hunter": "hunter", "pass_guard": "guard", "ice_king": "boss"}
const RACE_COLOR := {"human": "#8fb4ff", "dwarf": "#d9a066", "goblin": "#8fd36a", "elf": "#c79cff"}

var d: Dictionary = {}
var pv                              # Preview
var roster: Array = []
var slots: Dictionary = {}          # slot_id -> entity_id
var encounter_id: String = "frost_02"
var preview: Dictionary = {}
var mode: String = "PREP"           # PREP / BATTLE / RESULT
var selected: String = ""           # 선택한 칸(slot_id)
var runner = null
var result_text: String = ""
var speed: float = 1.0

var cells: Dictionary = {}          # ally slot_id -> Control(클릭 영역)
var views: Dictionary = {}          # unit id -> UnitView (아군 entity_id / 적 id)
var edge_nodes: Array = []          # 그려진 간선 표시 노드(meta kind)
var warn_nodes: Array = []
var badge_labels: Array = []
var bubble_labels: Dictionary = {}  # entity_id -> 말풍선 문구
var weapon_buttons: Dictionary = {}
var _audio: Node = null
var _acc: float = 0.0
var _tick_len: float = 0.05
var _bg: TextureRect
var _field: Control
var _line_layer: Control
var _fx_layer: Control
var _banner: Label
var _badge_box: HBoxContainer
var _info: Label
var _threat: Label
var _result_label: Label
var auto_button: Button
var start_button: Button
var back_button: Button
var exit_button: Button
var _speed_buttons: Dictionary = {}
var _weapon_row: HBoxContainer
var _enc_buttons: Array = []
var _sound_button: Button
var _slot_of_entity: Dictionary = {}
var played_events: int = 0
var seen_types: Dictionary = {}


func setup(data: Dictionary, audio: Node = null) -> void:
	d = data
	_audio = audio
	pv = Preview.new(d)
	var sp: Dictionary = d["sample_party"]
	roster = sp["roster"].duplicate(true)
	slots = sp["slots"].duplicate(true)
	encounter_id = str(sp["encounter_id"])
	_build()
	_refresh_prep()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 90


# ───────────────────────── 화면 구성 ─────────────────────────

func _label(text: String, size: int, color: Color, pos: Vector2 = Vector2.ZERO, w: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.position = pos
	if w > 0.0:
		l.size = Vector2(w, size + 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, pos: Vector2, sz: Vector2, font: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", font)
	b.pressed.connect(cb)
	add_child(b)
	return b


func _build() -> void:
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.texture = UnitView.load_sprite("res://assets/bg/frost_pass_bg.png")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.05, 0.1, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	# 상단 바
	var bar := ColorRect.new()
	bar.color = Color(0.04, 0.06, 0.12, 0.92)
	bar.position = Vector2.ZERO
	bar.size = Vector2(1280, 48)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	add_child(_label("⚔ 2막 미리보기", 20, Color("#f2f6ff"), Vector2(14, 8)))
	var x: float = 470.0
	for sp in [1.0, 2.0, 4.0]:
		var sb := _button("%d×" % int(sp), Vector2(x, 6), Vector2(48, 36), 15, _on_speed.bind(sp))
		sb.toggle_mode = true
		sb.button_pressed = sp == 1.0
		_speed_buttons[sp] = sb
		x += 52.0
	_sound_button = _button("소리 ON", Vector2(x + 4, 6), Vector2(84, 36), 14, _on_sound)
	back_button = _button("준비로 돌아가기", Vector2(x + 94, 6), Vector2(150, 36), 14, back_to_prep)
	exit_button = _button("원정으로 돌아가기", Vector2(x + 250, 6), Vector2(180, 36), 14, exit_to_expedition)
	# 필드
	_field = Control.new()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_field)
	_line_layer = Control.new()
	_line_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line_layer.z_index = 40
	add_child(_line_layer)
	_fx_layer = Control.new()
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.z_index = 50
	add_child(_fx_layer)
	_banner = _label("", 15, Color("#dfe8ff"), Vector2(14, 52), 1250)
	add_child(_banner)
	# 가운데 정보창
	_info = _label("", 14, Color("#e6eeff"), Vector2(520, 100), 240)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.size = Vector2(240, 260)
	add_child(_info)
	_weapon_row = HBoxContainer.new()
	_weapon_row.position = Vector2(520, 380)
	_weapon_row.size = Vector2(240, 40)
	_weapon_row.add_theme_constant_override("separation", 4)
	add_child(_weapon_row)
	_result_label = _label("", 30, Color("#ffd166"), Vector2(515, 300), 250)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_label.size = Vector2(250, 120)
	_result_label.z_index = 60
	add_child(_result_label)
	# 하단 바
	var bot := ColorRect.new()
	bot.color = Color(0.04, 0.06, 0.12, 0.88)
	bot.position = Vector2(0, 638)
	bot.size = Vector2(1280, 82)
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot)
	_badge_box = HBoxContainer.new()
	_badge_box.position = Vector2(12, 646)
	_badge_box.size = Vector2(420, 60)
	_badge_box.add_theme_constant_override("separation", 6)
	add_child(_badge_box)
	auto_button = _button("자동 추천 배치", Vector2(440, 650), Vector2(190, 56), 17, auto_place)
	start_button = _button("⚔ 전투 시작", Vector2(640, 646), Vector2(340, 56), 22, start_battle)
	_threat = _label("", 13, Color("#b8c8e8"), Vector2(990, 646), 280)
	_threat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_threat.size = Vector2(285, 66)
	add_child(_threat)
	# 아군 칸(클릭 영역)
	for sid in SLOT_ORDER:
		var c := Control.new()
		c.position = _ally_pos(sid)
		c.size = TILE
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.gui_input.connect(_on_cell_input.bind(sid))
		var frame := Panel.new()
		frame.size = TILE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.45, 0.70, 1.0, 0.08)
		st.border_color = Color(0.62, 0.82, 1.0, 0.35)
		st.set_border_width_all(1)
		frame.add_theme_stylebox_override("panel", st)
		c.add_child(frame)
		_field.add_child(c)
		cells[sid] = c


func _ally_pos(sid: String) -> Vector2:
	var row: int = int(sid.substr(1, 1)) - 1
	var col_x: float = ALLY_X0 + (FRONT_DX if sid.begins_with("F") else 0.0)
	return Vector2(col_x, FIELD_Y0 + ROW_STEP * row)


func _enemy_pos(sid: String) -> Vector2:
	var row: int = int(sid.substr(1, 1)) - 1
	var col_x: float = ENEMY_X0 + (0.0 if sid.begins_with("F") else FRONT_DX)
	return Vector2(col_x, FIELD_Y0 + ROW_STEP * row)


func _tile_center(uid: String) -> Vector2:
	if views.has(uid):
		var v: Control = views[uid]
		return v.position + v.size * 0.5
	return Vector2(640, 360)


func _clear_views() -> void:
	for k in views.keys():
		if is_instance_valid(views[k]):
			views[k].queue_free()
	views.clear()
	bubble_labels.clear()


func _r_of(eid: String) -> Dictionary:
	for r in roster:
		if r["entity_id"] == eid:
			return r
	return {}


func _label_of(list_key: String, id: String) -> String:
	for e in d[list_key]:
		if e["id"] == id:
			return str(e["label"])
	return id


func _weapon_icon(wid: String) -> String:
	var l: String = _label_of("weapons", wid)
	return l.substr(0, 1)


func _make_ally_view(eid: String, sid: String) -> UnitView:
	var r: Dictionary = _r_of(eid)
	var v := UnitView.new()
	_field.add_child(v)
	v.position = _ally_pos(sid)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cls: String = str(r["class_id"])
	var sprite_cls: String = cls if UnitView.CLASS_SPRITES.has(cls) else "M"
	var race_sprite: String = UnitView.race_sprite_path_for(str(r["race_id"]))
	v.configure({"id": eid, "is_enemy": false, "slot": sid,
		"body_color": RACE_COLOR.get(str(r["race_id"]), "#8fb4ff"),
		"sprite": race_sprite if race_sprite != "" else UnitView.sprite_path_for(false, sprite_cls, str(r["personality_id"]), ""),   # PR5: 종족 도트 우선
		"name": "%s %s" % [_label_of("races", str(r["race_id"])), _label_of("classes", cls)],
		"weapon_icon": _weapon_icon(str(r["gear"]["weapon_id"])),
		"class_id": cls, "class_icon": _label_of("classes", cls).substr(0, 1)})
	views[eid] = v
	return v


# ───────────────────────── 준비 단계 ─────────────────────────

func _meta() -> Dictionary:
	return {}


func _refresh_prep() -> void:
	mode = "PREP"
	runner = null
	result_text = ""
	_result_label.text = ""
	_clear_views()
	_slot_of_entity.clear()
	for sid in slots.keys():
		_slot_of_entity[str(slots[sid])] = sid
	preview = pv.build_preview(roster, slots, _meta(), encounter_id)
	if not preview["ok"]:
		_banner.text = "미리보기 오류: %s" % str(preview["errors"])
		return
	for sid in SLOT_ORDER:
		if slots.has(sid):
			_make_ally_view(str(slots[sid]), sid)
	for u in preview["units"]:
		var v: UnitView = views[u["id"]]
		v.refresh({"hp": u["max_hp"], "max_hp": u["max_hp"], "shield": 0})
		var b: Dictionary = u["bubble"]
		if str(b["text"]) != "":
			v.set_solo_badge(str(b["text"]), _bubble_color(str(b["kind"])))
			bubble_labels[u["id"]] = str(b["text"])
		else:
			v.clear_solo_badge()
		v.set_selected(selected != "" and slots.get(selected, "") == u["id"])
	_spawn_enemies_preview()
	_draw_edges()
	_draw_warnings()
	_draw_badges()
	_update_info()
	_update_weapon_row()
	_update_threat()
	_update_buttons()
	_banner.text = "대원을 눌러 선택 → 다른 칸을 누르면 이동·맞교환. 초록 화살표=연쇄 이어짐 · 빨간 X=서로 방해 · ⚠=줄 불리."


func _spawn_enemies_preview() -> void:
	var enc: Dictionary = {}
	for e in d["encounters"]:
		if e["id"] == encounter_id:
			enc = e
	if enc.is_empty():
		return
	var thr_hp: Dictionary = {}
	for te in preview.get("threat", {}).get("enemies", []):
		thr_hp[str(te["slot_id"])] = int(te["hp"])
	for i in range(enc["enemies"].size()):
		var en: Dictionary = enc["enemies"][i]
		var def: Dictionary = {}
		for x in d["enemies"]:
			if x["id"] == en["enemy_id"]:
				def = x
		var uid := "pe_%d" % i
		var v := _make_enemy_view(uid, str(en["slot_id"]), str(en["enemy_id"]), str(def.get("label", "")))
		var hp: int = int(thr_hp.get(str(en["slot_id"]), 1))   # 전투와 같은 배율 적용값(threat)
		v.refresh({"hp": hp, "max_hp": hp, "shield": 0})


func _make_enemy_view(uid: String, sid: String, enemy_id: String, name: String) -> UnitView:
	var v := UnitView.new()
	_field.add_child(v)
	v.position = _enemy_pos(sid)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sprite_key: String = str(ENEMY_SPRITE.get(enemy_id, "wolf"))
	v.configure({"id": uid, "is_enemy": true, "slot": sid, "body_color": "#ff8a7a",
		"sprite": UnitView.sprite_path_for(true, "", "", sprite_key),
		"sprite_flip_h": UnitView.sprite_flip_h_for(true, sprite_key), "name": name, "weapon_icon": ""})
	views[uid] = v
	return v


func _bubble_color(kind: String) -> Color:
	if kind == "impulsive_rage" or kind == "sociopath_crowded":
		return RED
	if kind == "sociopath_frenzy":
		return Color("#ff9a4a")
	if kind == "empath_lonely":
		return Color("#8fa3c8")
	return Color("#ffe08a")


func _edge_point(e: Dictionary) -> Vector2:
	var pa: Vector2 = _ally_pos(str(e["a"]))
	var pb: Vector2 = _ally_pos(str(e["b"]))
	if str(e["a"]).substr(1, 1) == str(e["b"]).substr(1, 1):
		return Vector2((pa.x + pb.x) * 0.5 + TILE.x * 0.5, pa.y + 92.0)   # 앞줄↔뒷줄(가로)
	var lower: Vector2 = pa if pa.y > pb.y else pb
	return Vector2(lower.x + 124.0, lower.y)                              # 위아래(세로)


func _clear_edges() -> void:
	for n in edge_nodes:
		if is_instance_valid(n):
			n.queue_free()
	edge_nodes.clear()
	for n in warn_nodes:
		if is_instance_valid(n):
			n.queue_free()
	warn_nodes.clear()


func _line(a: Vector2, b: Vector2, color: Color, w: float, kind: String) -> Line2D:
	var l := Line2D.new()
	l.add_point(a)
	l.add_point(b)
	l.width = w
	l.default_color = color
	l.set_meta("kind", kind)
	_line_layer.add_child(l)
	edge_nodes.append(l)
	return l


func _draw_edges() -> void:
	_clear_edges()
	for e in preview["edges"]:
		if not bool(e["occupied"]):
			continue
		var c: Vector2 = _edge_point(e)
		var horizontal: bool = str(e["a"]).substr(1, 1) == str(e["b"]).substr(1, 1)
		var axis: Vector2 = Vector2(1, 0) if horizontal else Vector2(0, 1)
		var perp: Vector2 = Vector2(0, 1) if horizontal else Vector2(1, 0)
		if e["kind"] == "red":
			_line(c - axis * 24 - perp * 0, c + axis * 24, RED, 4.0, "red")
			_line(c + Vector2(-12, -12), c + Vector2(12, 12), RED, 5.0, "red_x")
			_line(c + Vector2(-12, 12), c + Vector2(12, -12), RED, 5.0, "red_x")
		elif e["kind"] == "green":
			var dirs: Array = e["dirs"]
			for i in range(dirs.size()):
				var dr: Dictionary = dirs[i]
				var from_slot: String = str(_slot_of_entity.get(str(dr["from_id"]), ""))
				var forward: bool = from_slot == str(e["a"])
				var sgn: float = 1.0 if forward else -1.0
				# 서로 나가는 화살표가 겹치지 않도록 방향별로 살짝 비켜 그린다
				var off: Vector2 = perp * (7.0 if dirs.size() > 1 and i == 1 else (-7.0 if dirs.size() > 1 else 0.0))
				var p0: Vector2 = c + off - axis * 26 * sgn
				var p1: Vector2 = c + off + axis * 26 * sgn
				_line(p0, p1, GREEN, 4.0, "green")
				_line(p1, p1 - axis * 11 * sgn + perp * 8, GREEN, 4.0, "green_head")
				_line(p1, p1 - axis * 11 * sgn - perp * 8, GREEN, 4.0, "green_head")


func _draw_warnings() -> void:
	for sid in preview["yellow_slots"]:
		var l := _label("⚠ " + str(d["ui_text"]["warn_row"]), 13, Color("#2b2200"), _ally_pos(str(sid)) + Vector2(4, 20))
		var pill := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = YELLOW
		st.set_corner_radius_all(8)
		st.content_margin_left = 6
		st.content_margin_right = 6
		pill.add_theme_stylebox_override("panel", st)
		pill.position = _ally_pos(str(sid)) + Vector2(4, 20)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.position = Vector2.ZERO
		pill.add_child(l)
		pill.set_meta("kind", "warn")
		_line_layer.add_child(pill)
		warn_nodes.append(pill)


func _draw_badges() -> void:
	for n in badge_labels:
		if is_instance_valid(n):
			n.queue_free()
	badge_labels.clear()
	for b in preview["badges"]:
		var pill := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.2, 0.3, 0.5, 0.9)
		st.border_color = Color(0.62, 0.82, 1.0, 0.8)
		st.set_border_width_all(1)
		st.set_corner_radius_all(8)
		st.content_margin_left = 6
		st.content_margin_right = 6
		pill.add_theme_stylebox_override("panel", st)
		var l := _label("★ " + str(b["label"]), 13, Color("#eaf2ff"))
		pill.add_child(l)
		_badge_box.add_child(pill)
		badge_labels.append(pill)


func _update_info() -> void:
	var txt := ""
	if selected != "" and slots.has(selected):
		for u in preview["units"]:
			if u["id"] == slots[selected]:
				var r: Dictionary = _r_of(str(u["id"]))
				txt = "%s %s\n성향: %s\n무기: %s\n체력 %d · 공격 %d%%\n기본 %d · 스킬 %d" % [
					_label_of("races", str(u["race_id"])), _label_of("classes", str(u["class_id"])),
					_label_of("personalities", str(u["personality_id"])) if str(u["personality_id"]) != "" else "없음",
					_label_of("weapons", str(r["gear"]["weapon_id"])), int(u["max_hp"]), int(u["atk_pct"]),
					int(u["pred_basic"]), int(u["pred_skill"])]
	elif selected != "":
		txt = "빈 칸 선택됨 — 옮길 대원을 눌러요."
	else:
		txt = "대원을 눌러 선택하세요."
	_info.text = txt


func _update_weapon_row() -> void:
	for c in _weapon_row.get_children():
		c.queue_free()
	weapon_buttons.clear()
	if selected == "" or not slots.has(selected):
		return
	var eid: String = str(slots[selected])
	var cur: String = str(_r_of(eid)["gear"]["weapon_id"])
	for w in d["weapons"]:
		var b := Button.new()
		b.text = str(w["label"])
		b.toggle_mode = true
		b.button_pressed = w["id"] == cur
		b.custom_minimum_size = Vector2(54, 36)
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(swap_weapon.bind(eid, str(w["id"])))
		_weapon_row.add_child(b)
		weapon_buttons[w["id"]] = b


func _update_threat() -> void:
	var t: Dictionary = preview.get("threat", {})
	_threat.text = ""
	if t.is_empty():
		return
	var hps: Array = []
	var basics: Array = []
	var specials: Array = []
	for te in t["enemies"]:
		hps.append(str(te["hp"]))
		basics.append(str(te["basic_shown"]))
		specials.append(str(te["special_shown"]))
	_threat.text = "적 HP ×%d%% · 피해 ×%d%%\n총 HP %d (%s)\n기본 %s · 특수 %s" % [
		_pct(int(t["enemy_hp_pct"]), int(t["region_hp_pct"])), _pct(int(t["enemy_damage_pct"]), int(t["region_damage_pct"])),
		int(t["total_hp"]), "·".join(hps), "·".join(basics), "·".join(specials)]


## 파티 배율 × 지역 배율(표시용 곱, 정수 내림).
func _pct(a: int, b: int) -> int:
	return a * b / 100


func _update_buttons() -> void:
	var prep: bool = mode == "PREP"
	auto_button.disabled = not prep
	start_button.disabled = not prep
	start_button.text = "⚔ 전투 시작" if prep else ("전투 중…" if mode == "BATTLE" else "결과")
	back_button.visible = mode != "PREP"


# ───────────────────────── 준비 조작 ─────────────────────────

func _on_cell_input(event: InputEvent, sid: String) -> void:
	if mode != "PREP":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press_cell(sid)


func press_cell(sid: String) -> void:
	_sfx("click")
	if mode != "PREP":
		return
	if selected == "":
		if slots.has(sid):
			selected = sid
		_refresh_prep()
		return
	if selected == sid:
		selected = ""
		_refresh_prep()
		return
	move_to(selected, sid)
	selected = ""
	_refresh_prep()


## from → to: 빈 칸이면 이동, 다른 대원이면 맞교환.
func move_to(from_slot: String, to_slot: String) -> String:
	if not slots.has(from_slot) or from_slot == to_slot:
		return "none"
	if slots.has(to_slot):
		var t = slots[to_slot]
		slots[to_slot] = slots[from_slot]
		slots[from_slot] = t
		return "swap"
	slots[to_slot] = slots[from_slot]
	slots.erase(from_slot)
	return "move"


func swap_weapon(eid: String, weapon_id: String) -> void:
	if mode != "PREP":
		return
	var r: Dictionary = _r_of(eid)
	if r.is_empty():
		return
	r["gear"]["weapon_id"] = weapon_id
	_sfx("click")
	_refresh_prep()


func auto_place() -> void:
	if mode != "PREP":
		return
	var res: Dictionary = pv.auto_place(roster, _meta())
	if res["ok"]:
		slots = res["placement"].duplicate(true)
		for sid in slots.keys():
			slots[sid] = str(slots[sid])
	selected = ""
	_sfx("click")
	_refresh_prep()


func _sfx(n: String) -> void:
	if _audio != null and _audio.has_method("play_sfx"):
		_audio.play_sfx(n)


func _on_speed(s: float) -> void:
	speed = s
	for k in _speed_buttons.keys():
		_speed_buttons[k].button_pressed = k == s


func _on_sound() -> void:
	if _audio == null:
		return
	_audio.toggle_muted()
	_sound_button.text = "소리 OFF" if _audio.is_muted() else "소리 ON"


func exit_to_expedition() -> void:
	exit_requested.emit()


# ───────────────────────── 전투 ─────────────────────────

func start_battle() -> void:
	if mode != "PREP" or not preview.get("ok", false):
		return
	runner = Runner.new(d)
	var party: Array = []
	for sid in slots.keys():
		var r: Dictionary = _r_of(str(slots[sid]))
		var def: Dictionary = {"entity_id": r["entity_id"], "class_id": r["class_id"], "k": r["k"], "slot": sid, "gear": r["gear"].duplicate(true)}
		if r["race_id"] != "":
			def["race_id"] = r["race_id"]
		if r["personality_id"] != "":
			def["personality_id"] = r["personality_id"]
		party.append(def)
	var s: Dictionary = runner.setup(party, encounter_id, 0, 1, _meta())
	if not s["ok"]:
		_banner.text = "전투를 시작할 수 없어요: %s" % str(s["errors"])
		runner = null
		return
	mode = "BATTLE"
	played_events = 0
	seen_types.clear()
	_acc = 0.0
	selected = ""
	_clear_views()
	_clear_edges()
	for u in runner.allies:
		var v: UnitView = _make_ally_view(str(u["id"]), str(u["slot_id"]))
		v.refresh(u)
		_apply_bubble(u)
	for u in runner.enemies:
		var ev: UnitView = _make_enemy_view(str(u["id"]), str(u["slot_id"]), str(u["enemy_id"]), _label_of("enemies", str(u["enemy_id"])))
		ev.refresh(u)
	# 전투 시작 스냅샷의 간선(방해·연결)을 그대로 보여준다
	preview = pv.build_preview(roster, slots, _meta(), encounter_id)
	_slot_of_entity.clear()
	for sid in slots.keys():
		_slot_of_entity[str(slots[sid])] = sid
	_draw_edges()
	_draw_warnings()
	_update_buttons()
	_update_weapon_row()
	_banner.text = "전투 중 — 초록 화살표 방향으로 연쇄가 이어집니다."
	_info.text = ""
	_sfx("click")


func _apply_bubble(u: Dictionary) -> void:
	if not views.has(u["id"]):
		return
	var b: Dictionary = pv.bubble_for(u, runner.tick if runner != null else -1)
	var v: UnitView = views[u["id"]]
	if int(u["hp"]) > 0 and str(b["text"]) != "":
		v.set_solo_badge(str(b["text"]), _bubble_color(str(b["kind"])))
		bubble_labels[u["id"]] = str(b["text"])
	else:
		v.clear_solo_badge()
		bubble_labels.erase(u["id"])


func _process(delta: float) -> void:
	if mode != "BATTLE" or runner == null:
		return
	_acc += delta * speed
	var guard := 0
	while _acc >= _tick_len and mode == "BATTLE" and guard < 8:
		_acc -= _tick_len
		guard += 1
		advance_ticks(1)


## 테스트·재생 공용: n 틱 진행하고 그 틱의 이벤트를 화면에 반영한다.
func advance_ticks(n: int) -> void:
	for _i in range(n):
		if runner == null or runner.finished:
			break
		runner.step_tick()
		_consume(runner.events.slice(played_events))
		played_events = runner.events.size()
		for u in runner.allies:
			if views.has(u["id"]):
				views[u["id"]].refresh(u)
				_apply_bubble(u)
		for u in runner.enemies:
			if views.has(u["id"]):
				views[u["id"]].refresh(u)
		if runner.finished:
			break


func _consume(evs: Array) -> void:
	for e in evs:
		var t: String = str(e["event_type"])
		seen_types[t] = int(seen_types.get(t, 0)) + 1
		var actor = e["actor_id"]
		var target = e["target_id"]
		match t:
			"skill_cast", "basic_cast", "enemy_basic_cast":
				if actor != null and target != null and views.has(actor) and views.has(target):
					var av: UnitView = views[actor]
					av.play_attack(UnitView.attack_direction(av.is_enemy, _tile_center(str(actor)), _tile_center(str(target))))
					if t == "skill_cast":
						_sfx(_skill_sfx(str(actor)))
					elif t == "basic_cast":
						_sfx(_skill_sfx(str(actor)))
			"damage":
				if target != null and views.has(target):
					views[target].play_hit()
					var txt := "-%d" % int(e["damage"]) if int(e["damage"]) > 0 else "막음"
					_float(txt, _tile_center(str(target)) + Vector2(0, -40), Color("#ff8a7a") if not views[target].is_enemy else Color("#ffffff"), 20)
			"heal":
				if target != null:
					_float("+%d" % int(e["damage"] if int(e["damage"]) > 0 else e["raw_coeff_or_fixed"]), _tile_center(str(target)) + Vector2(0, -40), Color("#7dffb0"), 18)
			"shield", "shield_kept":
				if target != null and views.has(target):
					_float("🛡 %d" % int(e["raw_coeff_or_fixed"]), _tile_center(str(target)) + Vector2(0, -60), Color("#7fd0ff"), 18)
					_sfx("shield")
			"reaction":
				if actor != null and target != null and views.has(actor) and views.has(target):
					_beam(str(actor), str(target), Color("#ffe08a"))
					views[actor].play_reaction_jump()
					_sfx("chain")
					_float("연쇄!", _tile_center(str(actor)) + Vector2(0, -70), Color("#ffe08a"), 18)
			"status":
				if actor != null and e["outcome"] == "on":
					_float(str(e["payload"].get("text", "")), _tile_center(str(actor)) + Vector2(0, -80), Color("#ffe08a"), 18)
			"rage":
				if actor != null:
					_float(str(d["ui_text"]["impulsive_rage"]), _tile_center(str(actor)) + Vector2(0, -80), RED, 24)
			"cautious_guard":
				if actor != null:
					_float(str(d["ui_text"]["cautious_guard"]), _tile_center(str(actor)) + Vector2(0, -80), Color("#7fd0ff"), 20)
					_sfx("shield")
			"tactical_escape":
				if actor != null:
					_float(str(d["ui_text"]["tactical_escape"]), _tile_center(str(actor)) + Vector2(0, -80), Color("#ffd166"), 24)
			"ko":
				if target != null and views.has(target):
					views[target].refresh({"hp": 0, "max_hp": 1, "shield": 0})
			"result":
				_finish_battle(str(e["outcome"]))


func _skill_sfx(actor_id: String) -> String:
	var u: Dictionary = runner.get_unit(actor_id)
	if u.is_empty():
		return "sword"
	match str(u.get("weapon_id", "")):
		"bow":
			return "bow"
		"staff":
			return "magic"
		"shield":
			return "shield"
	return "sword"


func _finish_battle(outcome: String) -> void:
	mode = "RESULT"
	result_text = str(d["ui_text"]["result_" + outcome])
	_result_label.text = result_text
	_sfx("win" if outcome == "WIN" or outcome == "ESCAPE" else "lose")
	_update_buttons()
	_banner.text = "전투 끝 — 준비로 돌아가 배치를 바꿔 다시 해 볼 수 있어요."


func back_to_prep() -> void:
	if mode == "PREP":
		return
	runner = null
	selected = ""
	_refresh_prep()


func _float(text: String, pos: Vector2, color: Color, size: int) -> void:
	var l := _label(text, size, color, pos - Vector2(40, 0), 120)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fx_layer.add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", pos.y - 30, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


func _beam(from_id: String, to_id: String, color: Color) -> void:
	var l := Line2D.new()
	l.add_point(_tile_center(from_id))
	l.add_point(_tile_center(to_id))
	l.width = 5.0
	l.default_color = color
	_fx_layer.add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", 0.0, 0.45)
	tw.tween_callback(l.queue_free)
