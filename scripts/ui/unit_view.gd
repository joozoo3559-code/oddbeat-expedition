extends Control
## 2D 캐릭터 타일 — 플레이스홀더 Polygon2D 몸체 + 무기 아이콘 + HP 바 + 보호막 표시
## (정식 아트 전까지 쓰는 회색박스 캐릭터. 나중에 Sprite2D/AnimatedSprite2D 로 교체)

const TILE_W := 180.0
const TILE_H := 120.0

var unit_id: String = ""
var is_enemy: bool = false
var slot: String = ""

var _body: Polygon2D
var _weapon_label: Label
var _name_label: Label
var _slot_label: Label
var _person_label: Label
var _badge_label: Label
var _shield_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _ko_overlay: ColorRect
var _ko_label: Label
var _bg: Panel
var _built: bool = false
var _body_color: Color = Color("#8fb4ff")


func _init() -> void:
	custom_minimum_size = Vector2(TILE_W, TILE_H)
	size = Vector2(TILE_W, TILE_H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false


func configure(info: Dictionary) -> void:
	_ensure_built()
	unit_id = str(info.get("id", ""))
	is_enemy = bool(info.get("is_enemy", false))
	slot = str(info.get("slot", ""))
	_body_color = Color(str(info.get("body_color", "#8fb4ff")))
	_body.color = _body_color
	_name_label.text = str(info.get("name", ""))
	_slot_label.text = str(info.get("slot_text", ""))
	_person_label.text = str(info.get("person_text", ""))
	_badge_label.text = str(info.get("badge_text", ""))
	var badge_color: Color = Color(str(info.get("badge_color", "#9fb3d9")))
	_badge_label.add_theme_color_override("font_color", badge_color)
	_weapon_label.text = str(info.get("weapon_icon", ""))
	_weapon_label.visible = _weapon_label.text != ""
	_ko_overlay.visible = false
	_ko_label.visible = false
	modulate = Color(1, 1, 1, 1)


func refresh(unit: Dictionary) -> void:
	if unit.is_empty():
		return
	var hp: int = int(unit.get("hp", 0))
	var max_hp: int = int(unit.get("max_hp", 1))
	var shield: int = int(unit.get("shield", 0))
	_hp_bar.max_value = maxf(1.0, float(max_hp))
	_hp_bar.value = float(hp)
	_hp_label.text = "%d / %d" % [hp, max_hp]
	if shield > 0:
		_shield_label.text = "🛡️ 보호막 %d" % shield
		_shield_label.visible = true
	else:
		_shield_label.text = ""
		_shield_label.visible = false
	var ko: bool = hp <= 0
	_ko_overlay.visible = ko
	_ko_label.visible = ko
	if ko:
		_body.color = Color(_body_color.r, _body_color.g, _body_color.b, 0.35)
	else:
		_body.color = _body_color


## 반응·피해 순간의 짧은 깜빡임
func flash(color: Color = Color(1, 1, 1, 1)) -> void:
	modulate = Color(color.r, color.g, color.b, 1.0).lerp(Color.WHITE, 0.35)
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color(1, 1, 1, 1), 0.22)


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	_bg = Panel.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1b2135")
	sb.border_color = Color("#2e3858")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	_bg.add_theme_stylebox_override("panel", sb)
	add_child(_bg)

	# 몸체: Polygon2D 육각형 플레이스홀더
	_body = Polygon2D.new()
	_body.position = Vector2(38, 60)
	_body.polygon = PackedVector2Array([
		Vector2(0, -28), Vector2(22, -13), Vector2(22, 13),
		Vector2(0, 28), Vector2(-22, 13), Vector2(-22, -13)
	])
	_body.color = _body_color
	add_child(_body)

	# 무기 아이콘 (이모지 텍스트)
	_weapon_label = Label.new()
	_weapon_label.position = Vector2(16, 38)
	_weapon_label.size = Vector2(44, 44)
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_weapon_label.add_theme_font_size_override("font_size", 24)
	_weapon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_weapon_label)

	_name_label = Label.new()
	_name_label.position = Vector2(8, 4)
	_name_label.size = Vector2(116, 18)
	_name_label.add_theme_font_size_override("font_size", 13)
	_name_label.add_theme_color_override("font_color", Color("#f2f6ff"))
	_name_label.clip_text = true
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_label)

	_slot_label = Label.new()
	_slot_label.position = Vector2(122, 4)
	_slot_label.size = Vector2(52, 18)
	_slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_slot_label.add_theme_font_size_override("font_size", 12)
	_slot_label.add_theme_color_override("font_color", Color("#9fb3d9"))
	_slot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slot_label)

	_person_label = Label.new()
	_person_label.position = Vector2(66, 20)
	_person_label.size = Vector2(110, 32)
	_person_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_person_label.add_theme_font_size_override("font_size", 10)
	_person_label.add_theme_color_override("font_color", Color("#c6d4f0"))
	_person_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_person_label)

	_badge_label = Label.new()
	_badge_label.position = Vector2(66, 50)
	_badge_label.size = Vector2(112, 16)
	_badge_label.clip_text = true
	_badge_label.add_theme_font_size_override("font_size", 10)
	_badge_label.add_theme_color_override("font_color", Color("#9fb3d9"))
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_badge_label)

	_shield_label = Label.new()
	_shield_label.position = Vector2(66, 66)
	_shield_label.size = Vector2(112, 16)
	_shield_label.add_theme_font_size_override("font_size", 11)
	_shield_label.add_theme_color_override("font_color", Color("#7ad7ff"))
	_shield_label.visible = false
	_shield_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shield_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.position = Vector2(8, 98)
	_hp_bar.size = Vector2(164, 14)
	_hp_bar.show_percentage = false
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#6fe3a1")
	fill.set_corner_radius_all(4)
	var back := StyleBoxFlat.new()
	back.bg_color = Color("#2a3350")
	back.set_corner_radius_all(4)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	_hp_bar.add_theme_stylebox_override("background", back)
	add_child(_hp_bar)

	_hp_label = Label.new()
	_hp_label.position = Vector2(8, 98)
	_hp_label.size = Vector2(164, 14)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_label.add_theme_font_size_override("font_size", 9)
	_hp_label.add_theme_color_override("font_color", Color("#0b0f1a"))
	_hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hp_label)

	_ko_overlay = ColorRect.new()
	_ko_overlay.position = Vector2(0, 0)
	_ko_overlay.size = Vector2(TILE_W, TILE_H)
	_ko_overlay.color = Color(0.05, 0.07, 0.12, 0.55)
	_ko_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ko_overlay.visible = false
	add_child(_ko_overlay)

	_ko_label = Label.new()
	_ko_label.position = Vector2(0, 0)
	_ko_label.size = Vector2(TILE_W, TILE_H)
	_ko_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ko_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ko_label.text = "KO"
	_ko_label.add_theme_font_size_override("font_size", 30)
	_ko_label.add_theme_color_override("font_color", Color("#ff8a8a"))
	_ko_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_ko_label.add_theme_constant_override("outline_size", 5)
	_ko_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ko_label.visible = false
	add_child(_ko_label)
