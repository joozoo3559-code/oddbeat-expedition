extends Control
## 2D 캐릭터 타일 — 플레이스홀더 Polygon2D 몸체 + 무기 아이콘 + HP 바 + 보호막 표시
## 몸체는 32비트 도트 스프라이트(TextureRect). 텍스처를 못 불러오면 Polygon2D 육각형 폴백.

## 스프라이트 매핑은 이 파일 한 곳에서만 정한다(battle_board 는 sprite_path_for 결과만 넘김).
const SPRITE_DIR := "res://assets/sprites/"
const CLASS_SPRITES := {"W": "warrior.png", "M": "mage.png", "R": "ranger.png"}
const ENEMY_SPRITES := {"wolf": "enemy_wolf.png", "hunter": "enemy_hunter.png", "guard": "enemy_guard.png", "boss": "enemy_boss.png"}
## 원본이 오른쪽을 보는 적만 뒤집는다(적은 왼쪽을 봐야 함). 늑대·경비병·보스는 원본이 이미 왼쪽.
const ENEMY_FLIP_H := {"hunter": true}
const SOCIO_RANGER_SPRITE := "sociopath_ranger.png"
const SPRITE_AREA := Rect2(2, 20, 64, 76)

const TILE_W := 180.0
const TILE_H := 120.0

var unit_id: String = ""
var is_enemy: bool = false
var slot: String = ""

var _body: Polygon2D
var _sprite: TextureRect
var _sprite_path: String = ""
var _flip_h: bool = false
var _ko: bool = false
var _flash_tween: Tween = null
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
var _bg_style: StyleBoxFlat
var _solo_label: Label
var _weapon_shape: Polygon2D
var _weapon_id: String = ""
var _motion_tween: Tween = null
var _home: Vector2 = Vector2.ZERO
var _spark: Polygon2D
var _hit_overlay: ColorRect
var _built: bool = false
var _body_color: Color = Color("#8fb4ff")
var _select_frame: Panel
var _select_label: Label
var _selected: bool = false


## 아군(class_id, personality_id) / 적(enemy_id) → 스프라이트 경로. 없으면 "".
static func sprite_path_for(is_enemy: bool, class_id: String, personality_id: String, enemy_id: String) -> String:
	if is_enemy:
		return SPRITE_DIR + str(ENEMY_SPRITES[enemy_id]) if ENEMY_SPRITES.has(enemy_id) else ""
	if class_id == "R" and personality_id == "sociopath":
		return SPRITE_DIR + SOCIO_RANGER_SPRITE
	return SPRITE_DIR + str(CLASS_SPRITES[class_id]) if CLASS_SPRITES.has(class_id) else ""


## 좌우 반전 여부. 아군은 원본이 오른쪽이라 항상 false.
static func sprite_flip_h_for(is_enemy: bool, enemy_id: String) -> bool:
	return is_enemy and bool(ENEMY_FLIP_H.get(enemy_id, false))


static func load_sprite(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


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
	_flip_h = bool(info.get("sprite_flip_h", false))
	_set_sprite(str(info.get("sprite", "")))
	_ko = false
	_name_label.text = str(info.get("name", ""))
	_slot_label.text = str(info.get("slot_text", ""))
	_person_label.text = str(info.get("person_text", ""))
	_badge_label.text = str(info.get("badge_text", ""))
	var badge_color: Color = Color(str(info.get("badge_color", "#9fb3d9")))
	_badge_label.add_theme_color_override("font_color", badge_color)
	_weapon_label.text = str(info.get("weapon_icon", ""))
	_weapon_label.visible = _weapon_label.text != ""
	_weapon_id = str(info.get("weapon_id", ""))
	_set_weapon_shape(_weapon_id)
	_ko_overlay.visible = false
	_ko_label.visible = false
	_reset_motion()
	modulate = Color(1, 1, 1, 1)
	_apply_sprite_state()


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
	if ko and not _ko:
		_reset_motion()  # KO 뒤에 붉은 플래시·흰 깜빡임이 남지 않게 정리
	_ko = ko
	_apply_sprite_state()


## 소시오패스 상태 배지: 문구와 색(테두리 포함)만 그린다. 규칙 판정은 엔진.
func set_solo_badge(text: String, color: Color) -> void:
	_ensure_built()
	_solo_label.text = text
	_solo_label.add_theme_color_override("font_color", color)
	_solo_label.visible = true
	_bg_style.border_color = color
	_bg_style.set_border_width_all(2)


func clear_solo_badge() -> void:
	_ensure_built()
	_solo_label.text = ""
	_solo_label.visible = false
	_bg_style.border_color = Color("#2e3858")
	_bg_style.set_border_width_all(1)


## 준비 단계 선택 표시: 두꺼운 금색 테두리 + "선택됨" 이름표(색만이 아니라 글자도 병기).
func set_selected(on: bool, text: String = "선택됨") -> void:
	_ensure_built()
	_selected = on
	_select_frame.visible = on
	_select_label.visible = on
	_select_label.text = "✓ " + text


func is_selected() -> bool:
	return _selected


## 반응·피해 순간의 짧은 깜빡임
func flash(color: Color = Color(1, 1, 1, 1)) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	modulate = Color(color.r, color.g, color.b, 1.0).lerp(Color.WHITE, 0.35)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", Color(1, 1, 1, 1), 0.22)
	_flash_tween.tween_callback(func(): modulate = Color(1, 1, 1, 1))


func _set_sprite(path: String) -> void:
	_sprite_path = path
	var tex: Texture2D = load_sprite(path)
	_sprite.texture = tex
	_sprite.visible = tex != null
	_body.visible = tex == null
	_sprite.flip_h = _flip_h  # 마주보기: 아군은 오른쪽, 적은 왼쪽(원본 방향별 보정)
	_apply_sprite_state()


## 스프라이트 색 상태를 한 곳에서 정리: 평상시 흰색(원래 색), KO면 흐리게.
func _apply_sprite_state() -> void:
	if _sprite == null:
		return
	_sprite.self_modulate = Color(1, 1, 1, 1)
	_sprite.modulate = Color(1, 1, 1, 0.35) if _ko else Color(1, 1, 1, 1)


func sprite_path() -> String:
	return _sprite_path


## 무기별 2D 도형 (정식 아트 전 플레이스홀더). S=검 · T=지팡이 · B=활. 이모지 라벨은 그대로 둔다.
const WEAPON_SHAPES := {
	"S": {"color": "#e6ecff", "pts": [Vector2(-2, -22), Vector2(2, -22), Vector2(4, 6), Vector2(9, 6), Vector2(9, 9), Vector2(-9, 9), Vector2(-9, 6), Vector2(-4, 6)]},
	"T": {"color": "#d7a8ff", "pts": [Vector2(-2, -12), Vector2(2, -12), Vector2(2, 20), Vector2(-2, 20)], "tip": [Vector2(0, -26), Vector2(7, -17), Vector2(0, -9), Vector2(-7, -17)]},
	"B": {"color": "#ffd9a0", "pts": [Vector2(-9, -20), Vector2(-5, -20), Vector2(5, -2), Vector2(-5, 16), Vector2(-9, 16), Vector2(0, -2)]}
}


func _set_weapon_shape(weapon_id: String) -> void:
	for c in _weapon_shape.get_children():
		c.queue_free()
	var def: Dictionary = WEAPON_SHAPES.get(weapon_id, {})
	_weapon_shape.visible = not def.is_empty()
	if def.is_empty():
		return
	_weapon_shape.color = Color(str(def["color"]))
	_weapon_shape.polygon = PackedVector2Array(def["pts"])
	if def.has("tip"):
		var tip := Polygon2D.new()
		tip.polygon = PackedVector2Array(def["tip"])
		tip.color = Color("#7ad7ff")
		_weapon_shape.add_child(tip)


## 타격 모션: 대상 방향(전역 방향 벡터)으로 짧게 돌진했다가 제자리로 돌아온다. 연출 전용.
func play_attack(direction: Vector2, distance: float = 26.0) -> void:
	_reset_motion()
	_home = position
	var dir: Vector2 = direction.normalized() if direction.length() > 0.01 else Vector2(0, -1)
	var home: Vector2 = _home
	_motion_tween = create_tween()
	_motion_tween.tween_property(self, "position", home + dir * distance, 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_motion_tween.tween_property(self, "position", home, 0.13).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_motion_tween.tween_callback(func(): position = home)


## 피격 모션: 붉은 플래시 + 작은 좌우 흔들림(화면 전체 흔들림 아님).
func play_hit() -> void:
	_reset_motion()
	_home = position
	var home: Vector2 = _home
	_hit_overlay.color = Color(1.0, 0.18, 0.18, 0.5)
	_hit_overlay.visible = true
	_sprite.self_modulate = Color(1.0, 0.45, 0.45, 1.0)
	_motion_tween = create_tween()
	_motion_tween.tween_property(self, "position", home + Vector2(5, 0), 0.04)
	_motion_tween.tween_property(self, "position", home + Vector2(-5, 0), 0.06)
	_motion_tween.tween_property(self, "position", home, 0.05)
	_motion_tween.parallel().tween_property(_hit_overlay, "color:a", 0.0, 0.18)
	_motion_tween.parallel().tween_property(_sprite, "self_modulate", Color(1, 1, 1, 1), 0.18)
	_motion_tween.tween_callback(func():
		position = home
		_hit_overlay.visible = false
		_apply_sprite_state()
	)


## 성격 연쇄 발동 모션: 짧은 점프 + 반짝임(Polygon2D 별).
func play_reaction_jump(color: Color = Color(1, 0.9, 0.5, 1)) -> void:
	_reset_motion()
	_home = position
	var home: Vector2 = _home
	_spark.color = Color(color.r, color.g, color.b, 0.95)
	_spark.visible = true
	_spark.scale = Vector2(0.6, 0.6)
	_motion_tween = create_tween()
	_motion_tween.tween_property(self, "position", home + Vector2(0, -14), 0.09).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_motion_tween.parallel().tween_property(_spark, "scale", Vector2(1.4, 1.4), 0.09)
	_motion_tween.tween_property(self, "position", home, 0.11).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_motion_tween.parallel().tween_property(_spark, "color:a", 0.0, 0.11)
	_motion_tween.tween_callback(func():
		position = home
		_spark.visible = false
	)


func _reset_motion() -> void:
	if _motion_tween != null and _motion_tween.is_valid():
		_motion_tween.kill()
		position = _home
	_motion_tween = null
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	if _built:
		modulate = Color(1, 1, 1, 1)
		_apply_sprite_state()
	# 끊긴 모션이 남기는 잔상 정리 (붉은 플래시 · 반짝임)
	if _hit_overlay != null:
		_hit_overlay.visible = false
		_hit_overlay.color = Color(1.0, 0.18, 0.18, 0.0)
	if _spark != null:
		_spark.visible = false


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
	_bg_style = sb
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

	# 스프라이트: 256×256 도트를 비율 유지·가운데 정렬·nearest 로 표시
	_sprite = TextureRect.new()
	_sprite.position = SPRITE_AREA.position
	_sprite.size = SPRITE_AREA.size
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.visible = false
	add_child(_sprite)

	# 무기 아이콘 (이모지 텍스트)
	_weapon_label = Label.new()
	_weapon_label.position = Vector2(40, 68)
	_weapon_label.size = Vector2(28, 28)
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_weapon_label.add_theme_font_size_override("font_size", 16)
	_weapon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_weapon_label)

	# 무기 모양(검/지팡이/활) — 몸체 오른쪽 아래에 비스듬히
	_weapon_shape = Polygon2D.new()
	_weapon_shape.position = Vector2(14, 84)
	_weapon_shape.rotation = 0.5
	_weapon_shape.scale = Vector2(0.55, 0.55)
	_weapon_shape.visible = false
	add_child(_weapon_shape)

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

	# 소시오패스 상태 배지(각성 / 광란 / 붙어 있음) — 엔진 상태를 읽어 battle_board 가 채운다
	_solo_label = Label.new()
	_solo_label.position = Vector2(66, 80)
	_solo_label.size = Vector2(112, 16)
	_solo_label.clip_text = true
	_solo_label.add_theme_font_size_override("font_size", 10)
	_solo_label.visible = false
	_solo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_solo_label)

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

	_hit_overlay = ColorRect.new()
	_hit_overlay.size = Vector2(TILE_W, TILE_H)
	_hit_overlay.color = Color(1.0, 0.18, 0.18, 0.0)
	_hit_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_overlay.visible = false
	add_child(_hit_overlay)

	_spark = Polygon2D.new()
	_spark.position = Vector2(38, 60)
	_spark.polygon = PackedVector2Array([
		Vector2(0, -34), Vector2(7, -10), Vector2(30, 0), Vector2(7, 10),
		Vector2(0, 34), Vector2(-7, 10), Vector2(-30, 0), Vector2(-7, -10)
	])
	_spark.visible = false
	add_child(_spark)

	_select_frame = Panel.new()
	_select_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_select_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sel := StyleBoxFlat.new()
	sel.bg_color = Color(1.0, 0.82, 0.25, 0.10)
	sel.border_color = Color("#ffd166")
	sel.set_border_width_all(4)
	sel.set_corner_radius_all(8)
	_select_frame.add_theme_stylebox_override("panel", sel)
	_select_frame.visible = false
	add_child(_select_frame)

	_select_label = Label.new()
	_select_label.position = Vector2(8, 74)
	_select_label.size = Vector2(56, 18)
	_select_label.add_theme_font_size_override("font_size", 11)
	_select_label.add_theme_color_override("font_color", Color("#ffd166"))
	_select_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_select_label.add_theme_constant_override("outline_size", 4)
	_select_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_select_label.visible = false
	add_child(_select_label)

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
