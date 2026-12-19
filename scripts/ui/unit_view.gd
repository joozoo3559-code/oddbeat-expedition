extends Control
## 2D 캐릭터 타일 (가로 전장) — 반투명 발판 + 큰 도트 스프라이트 + HP 바 + 보호막 + 작은 무기 뱃지
## 타일 안에는 설명 글자를 두지 않는다(이름·상태 배지·HP·보호막·무기 아이콘만).
## 몸체는 32비트 도트 스프라이트(TextureRect). 텍스처를 못 불러오면 Polygon2D 육각형 폴백.

## 스프라이트 매핑은 이 파일 한 곳에서만 정한다(battle_board 는 sprite_path_for 결과만 넘김).
const SPRITE_DIR := "res://assets/sprites/"
const CLASS_SPRITES := {"W": "warrior.png", "M": "mage.png", "R": "ranger.png", "H": "healer.png"}
const ENEMY_SPRITES := {"wolf": "enemy_wolf.png", "hunter": "enemy_hunter.png", "guard": "enemy_guard.png", "boss": "enemy_boss.png"}
## 원본이 오른쪽을 보는 적만 뒤집는다(적은 왼쪽을 봐야 함). 늑대·경비병·보스는 원본이 이미 왼쪽.
const ENEMY_FLIP_H := {"hunter": true}
const SOCIO_RANGER_SPRITE := "sociopath_ranger.png"
## PR5: 2막(Phase 2) 아군은 종족 대표 도트를 우선 쓴다(직업 도트 CLASS_SPRITES 는 1막 클래식·폴백용으로 그대로).
const RACE_SPRITES := {"human": "race_human.png", "dwarf": "race_dwarf.png", "goblin": "race_goblin.png", "elf": "race_elf.png"}
## PR5: 직업 배지 색(전사=적동 · 마법사=보라 · 정찰자=초록 · 힐러=금/민트). 글자는 호출자가 `classes[].label` 첫 글자로 넘긴다.
const CLASS_BADGE_COLORS := {"W": "#e0894a", "M": "#b48cff", "R": "#6fe3a1", "H": "#ffe08a"}
## 스프라이트 표시 영역: 높이 160px (6차 134px → 7차 160px, 256×256 원본 비율 유지).
## 위쪽 NAME_H 만큼은 이름 머리글 영역이라 스프라이트와 겹치지 않는다.
const NAME_H := 18.0
const SPRITE_AREA := Rect2(4, NAME_H, 184, 160)

## PR4b 공격 모션: 돌진 거리(px)·기울기(도)·펀치 스케일 (연출 전용 — 판정과 무관)
const ATTACK_DISTANCE := 44.0
const ATTACK_TILT_DEG := 7.0
const PUNCH_SCALE := 1.08

const TILE_W := 192.0
const TILE_H := 178.0

## PR6: Phase 2 타일 전용 표현(기본 off → 1막 클래식은 그대로). `set_p2_look(true)` 로만 켜진다.
## 스프라이트는 발밑 기준선(SPRITE_AREA.end.y)·가로 중심을 고정한 채 위·좌우로 키우고, 발밑에 타원 그림자를 깐다.
const P2_SPRITE_SCALE := 1.16
const P2_SHADOW_CENTER := Vector2(96, 173)      # 발바닥 선 근처(타일 좌표)
const P2_SHADOW_RADIUS := Vector2(57, 11)       # 가로 114 · 세로 22
const P2_SHADOW_SEGMENTS := 28
const P2_SHADOW_COLOR := Color(0.02, 0.04, 0.10, 0.38)
const P2_PREP_FILL_ALPHA := 0.04               # 준비: 사각 카드는 은은한 바닥 표시만
const P2_PREP_EDGE_ALPHA := 0.22
const P2_PREP_PLATFORM_ALPHA := 0.18
const P2_BATTLE_PLATFORM_ALPHA := 0.0          # 전투: 발판 숨김(발밑 그림자가 대신)
const P2_NAME_BACK := Color(0.04, 0.06, 0.11, 0.55)
const P2_KO_OVERLAY_ALPHA := 0.0
const P2_HIT_OVERLAY_ALPHA := 0.0               # 전투 중 사각 플래시 대신 스프라이트 붉은 틴트만
const TILE_MODE_CLASSIC := "classic"
const TILE_MODE_PREP := "prep"
const TILE_MODE_BATTLE := "battle"

## 숨쉬기(idle bob): 스프라이트 자식의 y 만 아주 조금 움직인다(타일 position 돌진·피격 트윈과 충돌 없음).
const BOB_AMP_MIN := 2.0
const BOB_AMP_MAX := 4.0
const BOB_PERIOD_MIN := 1.2
const BOB_PERIOD_MAX := 2.2

const ALLY_FILL := Color(0.45, 0.70, 1.0, 0.13)
const ALLY_EDGE := Color(0.62, 0.82, 1.0, 0.50)
const ALLY_PLATFORM := Color(0.62, 0.84, 1.0, 0.36)
const ENEMY_FILL := Color(1.0, 0.40, 0.35, 0.13)
const ENEMY_EDGE := Color(1.0, 0.52, 0.46, 0.50)
const ENEMY_PLATFORM := Color(1.0, 0.56, 0.50, 0.36)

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
var _weapon_badge: Panel
var _weapon_style: StyleBoxFlat
var _class_badge: Panel
var _class_label: Label
var _class_style: StyleBoxFlat
var _solo_label: Label
var _platform: Panel
var _platform_style: StyleBoxFlat
var _hp_fill: StyleBoxFlat
var _has_solo: bool = false
var _solo_color: Color = Color.WHITE
var _pulse_tween: Tween = null
var _last_attack_dir: Vector2 = Vector2.ZERO
var _name_label: Label
var _shield_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _ko_overlay: ColorRect
var _ko_label: Label
var _bg: Panel
var _bg_style: StyleBoxFlat
var _motion_tween: Tween = null
var _punch_tween: Tween = null
var _home: Vector2 = Vector2.ZERO
var _spark: Polygon2D
var _hit_overlay: ColorRect
var _built: bool = false
var _body_color: Color = Color("#8fb4ff")
var _select_frame: Panel
var _select_label: Label
var _selected: bool = false
var _bob_tween: Tween = null
var _bob_amp: float = 3.0
var _bob_period: float = 1.8
var _bob_phase: float = 0.0
var _p2_look: bool = false
var _tile_mode: String = TILE_MODE_CLASSIC
var _shadow: Polygon2D = null


## 아군(class_id, personality_id) / 적(enemy_id) → 스프라이트 경로. 없으면 "".
static func sprite_path_for(is_enemy: bool, class_id: String, personality_id: String, enemy_id: String) -> String:
	if is_enemy:
		return SPRITE_DIR + str(ENEMY_SPRITES[enemy_id]) if ENEMY_SPRITES.has(enemy_id) else ""
	if class_id == "R" and personality_id == "sociopath":
		return SPRITE_DIR + SOCIO_RANGER_SPRITE
	return SPRITE_DIR + str(CLASS_SPRITES[class_id]) if CLASS_SPRITES.has(class_id) else ""


## 종족 id → 종족 대표 도트 경로. 모르는 종족이면 "".
static func race_sprite_path_for(race_id: String) -> String:
	return SPRITE_DIR + str(RACE_SPRITES[race_id]) if RACE_SPRITES.has(race_id) else ""


static func class_badge_color_for(class_id: String) -> Color:
	return Color(str(CLASS_BADGE_COLORS.get(class_id, "#9fb3d9")))


## 좌우 반전 여부. 아군은 원본이 오른쪽이라 항상 false.
static func sprite_flip_h_for(is_enemy: bool, enemy_id: String) -> bool:
	return is_enemy and bool(ENEMY_FLIP_H.get(enemy_id, false))


static func load_sprite(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D




## 공격 돌진 방향(좌↔우 기준): 대상이 오른쪽이면 +x, 왼쪽이면 -x. 높이 차이는 살짝만 기울인다.
## 같은 x 라면 진영 기본값(아군=오른쪽, 적=왼쪽). 순수 연출 계산이라 판정과 무관.
static func attack_direction(from_is_enemy: bool, from_center: Vector2, to_center: Vector2) -> Vector2:
	var dx: float = to_center.x - from_center.x
	var sx: float = -1.0 if from_is_enemy else 1.0
	if dx > 0.5:
		sx = 1.0
	elif dx < -0.5:
		sx = -1.0
	var ty: float = 0.0
	if absf(dx) > 1.0:
		ty = clampf((to_center.y - from_center.y) / absf(dx), -0.35, 0.35)
	return Vector2(sx, ty)


func _init() -> void:
	custom_minimum_size = Vector2(TILE_W, TILE_H)
	size = Vector2(TILE_W, TILE_H)
	pivot_offset = Vector2(TILE_W * 0.5, TILE_H * 0.5)   # 공격 기울기·펀치 스케일의 중심
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false


func _ready() -> void:
	_start_idle()


## 유닛 id 로 진폭(2~4px)·주기(1.2~2.2초)·위상을 정한다(같은 id → 항상 같은 값, RNG 미사용).
func _setup_bob_params() -> void:
	var h: int = absi(unit_id.hash())
	_bob_amp = BOB_AMP_MIN + float(h % 3) * (BOB_AMP_MAX - BOB_AMP_MIN) * 0.5
	_bob_period = BOB_PERIOD_MIN + float(floori(float(h) / 3.0) % 11) * 0.1
	_bob_phase = float(floori(float(h) / 33.0) % 10) / 10.0


func _start_idle() -> void:
	if not _built or not is_inside_tree():
		return
	_stop_idle()
	if _ko:
		return
	_setup_bob_params()
	_bob_tween = create_tween()
	_bob_tween.tween_interval(_bob_phase * _bob_period)
	_bob_tween.tween_callback(_begin_bob_loop)


func _begin_bob_loop() -> void:
	if _ko or not is_inside_tree():
		return
	var base_y: float = _sprite_rect().position.y
	_bob_tween = create_tween().set_loops()
	_bob_tween.tween_property(_sprite, "position:y", base_y - _bob_amp, _bob_period * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob_tween.tween_property(_sprite, "position:y", base_y + _bob_amp * 0.5, _bob_period * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_idle() -> void:
	if _bob_tween != null and _bob_tween.is_valid():
		_bob_tween.kill()
	_bob_tween = null
	if _sprite != null:
		_sprite.position.y = _sprite_rect().position.y


## 숨쉬기 동작 중인지(테스트·디버그용)
func is_idle_bobbing() -> bool:
	return _bob_tween != null and _bob_tween.is_valid()


func configure(info: Dictionary) -> void:
	_ensure_built()
	unit_id = str(info.get("id", ""))
	is_enemy = bool(info.get("is_enemy", false))
	slot = str(info.get("slot", ""))
	_body_color = Color(str(info.get("body_color", "#8fb4ff")))
	_body.color = _body_color
	_flip_h = bool(info.get("sprite_flip_h", false))
	_apply_team_style()
	_set_sprite(str(info.get("sprite", "")))
	_ko = false
	_name_label.text = str(info.get("name", ""))
	_weapon_label.text = str(info.get("weapon_icon", ""))
	_weapon_badge.visible = _weapon_label.text != ""
	var class_icon: String = str(info.get("class_icon", ""))
	var ccol: Color = class_badge_color_for(str(info.get("class_id", "")))
	_class_label.text = class_icon
	_class_badge.visible = class_icon != ""
	_class_style.border_color = ccol
	_class_label.add_theme_color_override("font_color", ccol)
	var is_variation: bool = bool(info.get("weapon_variation", false))
	var wcol: Color = Color("#ffb347") if is_variation else Color("#9fb3d9")
	_weapon_style.border_color = wcol
	_weapon_style.set_border_width_all(2 if is_variation else 1)
	_weapon_label.add_theme_color_override("font_color", wcol)
	_has_solo = false
	_ko_overlay.visible = false
	_ko_label.visible = false
	_reset_motion()
	modulate = Color(1, 1, 1, 1)
	_apply_border()
	_apply_sprite_state()
	_start_idle()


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
		_shield_label.text = "🛡️ %d" % shield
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
	var was_ko: bool = _ko
	_ko = ko
	if ko and not was_ko:
		_stop_idle()      # 쓰러지면 숨쉬기 멈춤
	elif was_ko and not ko:
		_start_idle()
	_apply_sprite_state()


## 소시오패스 상태 배지: 문구와 색(테두리 포함)만 그린다. 규칙 판정은 엔진.
func set_solo_badge(text: String, color: Color) -> void:
	_ensure_built()
	_solo_label.text = text
	_solo_label.add_theme_color_override("font_color", color)
	_solo_label.visible = true
	_has_solo = true
	_solo_color = color
	_apply_border()


func clear_solo_badge() -> void:
	_ensure_built()
	_solo_label.text = ""
	_solo_label.visible = false
	_has_solo = false
	_apply_border()


## 준비 단계 선택 표시: 두꺼운 금색 테두리 + "선택됨" 이름표(색만이 아니라 글자도 병기).
func set_selected(on: bool, text: String = "선택됨") -> void:
	_ensure_built()
	_selected = on
	_select_frame.visible = on
	_select_label.visible = on
	_select_label.text = "✓ " + text


func is_selected() -> bool:
	return _selected


## 연쇄 대상 등을 잠깐 하늘색/금색 테두리로 알린다(연출 전용).
func pulse_border(color: Color) -> void:
	_ensure_built()
	if _p2_look and _tile_mode == TILE_MODE_BATTLE:
		return   # 전투 중에는 사각 테두리를 그리지 않는다
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_bg_style.border_color = Color(color.r, color.g, color.b, 0.95)
	_bg_style.set_border_width_all(3)
	_pulse_tween = create_tween()
	_pulse_tween.tween_interval(0.45)
	_pulse_tween.tween_callback(_apply_border)


## 반응·피해 순간의 짧은 깜빡임
func flash(color: Color = Color(1, 1, 1, 1)) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	modulate = Color(color.r, color.g, color.b, 1.0).lerp(Color.WHITE, 0.35)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", Color(1, 1, 1, 1), 0.22)
	_flash_tween.tween_callback(func(): modulate = Color(1, 1, 1, 1))


func _apply_team_style() -> void:
	_bg_style.bg_color = ENEMY_FILL if is_enemy else ALLY_FILL
	_platform_style.bg_color = ENEMY_PLATFORM if is_enemy else ALLY_PLATFORM
	_platform_style.border_color = ENEMY_EDGE if is_enemy else ALLY_EDGE
	_hp_fill.bg_color = Color("#ff7a6b") if is_enemy else Color("#6fe3a1")
	_apply_p2_tile_style()


## 테두리: 소시오패스 상태가 있으면 그 색(2px), 없으면 진영색(1px).
func _apply_border() -> void:
	if _bg_style == null:
		return
	if _p2_look:
		_apply_p2_tile_style()
		return
	if _has_solo:
		_bg_style.border_color = _solo_color
		_bg_style.set_border_width_all(2)
	else:
		_bg_style.border_color = ENEMY_EDGE if is_enemy else ALLY_EDGE
		_bg_style.set_border_width_all(1)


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


## 테스트 훅: 직업/무기 배지 글자와 보임 여부.
func class_badge_text() -> String:
	return _class_label.text if _class_label != null and _class_badge.visible else ""


func weapon_badge_text() -> String:
	return _weapon_label.text if _weapon_label != null and _weapon_badge.visible else ""


# ───────────────────────── PR6: Phase 2 타일 표현 ─────────────────────────

## 스프라이트 표시 영역(타일 좌표). 기본은 SPRITE_AREA, Phase 2 는 발밑 중심 고정으로 P2_SPRITE_SCALE 배.
func _sprite_rect() -> Rect2:
	if not _p2_look:
		return SPRITE_AREA
	var sz: Vector2 = SPRITE_AREA.size * P2_SPRITE_SCALE
	var foot_x: float = SPRITE_AREA.position.x + SPRITE_AREA.size.x * 0.5
	return Rect2(foot_x - sz.x * 0.5, SPRITE_AREA.end.y - sz.y, sz.x, sz.y)


func sprite_display_rect() -> Rect2:
	return _sprite_rect()


## Phase 2 타일 표현 켜기/끄기: 확대 스프라이트 + 발밑 타원 그림자 + 은은한 사각 카드. 규칙·판정과 무관한 연출 옵션.
func set_p2_look(on: bool) -> void:
	_ensure_built()
	_p2_look = on
	if on:
		_ensure_shadow()
		_tile_mode = TILE_MODE_PREP if _tile_mode == TILE_MODE_CLASSIC else _tile_mode
	else:
		_tile_mode = TILE_MODE_CLASSIC
	if _shadow != null:
		_shadow.visible = on
	_sprite.position = _sprite_rect().position
	_sprite.size = _sprite_rect().size
	if on:
		_name_label.add_theme_stylebox_override("normal", _name_back_style())
	else:
		_name_label.remove_theme_stylebox_override("normal")
	_ko_overlay.color = Color(0.05, 0.07, 0.12, P2_KO_OVERLAY_ALPHA if on else 0.45)
	_apply_team_style()
	_apply_border()
	_stop_idle()
	_start_idle()


func _name_back_style() -> StyleBoxFlat:
	var nb := StyleBoxFlat.new()
	nb.bg_color = P2_NAME_BACK
	nb.set_corner_radius_all(4)
	nb.content_margin_left = 3.0
	nb.content_margin_right = 3.0
	nb.content_margin_top = 0.0
	nb.content_margin_bottom = 0.0
	return nb


## 타일 모드: "prep"(은은한 카드·발판) / "battle"(카드·발판 숨김, 그림자만). Phase 2 look 이 꺼져 있으면 무시.
func set_tile_mode(mode: String) -> void:
	_ensure_built()
	if not _p2_look:
		return
	_tile_mode = TILE_MODE_BATTLE if mode == TILE_MODE_BATTLE else TILE_MODE_PREP
	_apply_p2_tile_style()


func is_p2_look() -> bool:
	return _p2_look


func tile_frame_mode() -> String:
	return _tile_mode


func is_tile_frame_hidden() -> bool:
	return _p2_look and _tile_mode == TILE_MODE_BATTLE


## 사각 카드(채움·테두리) 중 가장 진한 알파. 숨김이면 0.
func tile_frame_alpha() -> float:
	if _bg_style == null:
		return 0.0
	var a: float = _bg_style.bg_color.a
	if _bg_style.border_width_left > 0:
		a = maxf(a, _bg_style.border_color.a)
	return a


## 현재 HP 바의 최대값(강타 판정 같은 연출용 읽기 전용).
func max_hp_value() -> float:
	return _hp_bar.max_value if _hp_bar != null else 1.0


func platform_alpha() -> float:
	if _platform_style == null or not _platform.visible:
		return 0.0
	return maxf(_platform_style.bg_color.a, _platform_style.border_color.a if _platform_style.border_width_left > 0 else 0.0)


func has_ground_shadow() -> bool:
	return _p2_look and _shadow != null and _shadow.visible


## 발밑 그림자 사각 영역(타일 좌표). 없으면 빈 Rect2.
func shadow_rect() -> Rect2:
	if _shadow == null:
		return Rect2()
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for p in _shadow.polygon:
		mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
		mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
	return Rect2(_shadow.position + mn, mx - mn)


func shadow_node() -> Polygon2D:
	return _shadow


func _ensure_shadow() -> void:
	if _shadow != null:
		return
	_shadow = Polygon2D.new()
	_shadow.position = P2_SHADOW_CENTER
	var pts := PackedVector2Array()
	for i in range(P2_SHADOW_SEGMENTS):
		var a: float = TAU * float(i) / float(P2_SHADOW_SEGMENTS)
		pts.append(Vector2(cos(a) * P2_SHADOW_RADIUS.x, sin(a) * P2_SHADOW_RADIUS.y))
	_shadow.polygon = pts
	_shadow.color = P2_SHADOW_COLOR
	add_child(_shadow)
	move_child(_shadow, _platform.get_index() + 1)   # 스프라이트·본체 뒤, 사각 카드·발판 앞


func _apply_p2_tile_style() -> void:
	if not _p2_look or _bg_style == null or _platform_style == null:
		return
	var team_edge: Color = ENEMY_EDGE if is_enemy else ALLY_EDGE
	var team_fill: Color = ENEMY_FILL if is_enemy else ALLY_FILL
	if _tile_mode == TILE_MODE_BATTLE:
		_bg_style.bg_color = Color(team_fill.r, team_fill.g, team_fill.b, 0.0)
		_bg_style.border_color = Color(team_edge.r, team_edge.g, team_edge.b, 0.0)
		_bg_style.set_border_width_all(0)
		var pc: Color = ENEMY_PLATFORM if is_enemy else ALLY_PLATFORM
		_platform_style.bg_color = Color(pc.r, pc.g, pc.b, P2_BATTLE_PLATFORM_ALPHA)
		_platform_style.border_color = Color(team_edge.r, team_edge.g, team_edge.b, 0.0)
		_platform_style.set_border_width_all(0)
		_platform.visible = false
	else:
		_bg_style.bg_color = Color(team_fill.r, team_fill.g, team_fill.b, P2_PREP_FILL_ALPHA)
		_bg_style.border_color = Color(team_edge.r, team_edge.g, team_edge.b, P2_PREP_EDGE_ALPHA)
		_bg_style.set_border_width_all(1)
		var pc2: Color = ENEMY_PLATFORM if is_enemy else ALLY_PLATFORM
		_platform_style.bg_color = Color(pc2.r, pc2.g, pc2.b, P2_PREP_PLATFORM_ALPHA)
		_platform_style.border_color = Color(team_edge.r, team_edge.g, team_edge.b, P2_PREP_EDGE_ALPHA)
		_platform_style.set_border_width_all(1)
		_platform.visible = true


## 잔상용 정보: 현재 스프라이트 텍스처·좌우 반전·타일 좌표 표시 영역. 텍스처가 없으면 빈 딕셔너리.
func afterimage_info() -> Dictionary:
	if _sprite == null or _sprite.texture == null or not _sprite.visible:
		return {}
	return {"texture": _sprite.texture, "flip_h": _sprite.flip_h, "rect": _sprite_rect()}


## 공격 모션(PR4b): 앞으로 돌진(기본 44px) + 진행 방향으로 살짝 기울기(±7°) → 제자리·0° 복귀. 연출 전용.
## 방향 벡터가 없으면 아군은 오른쪽(+x), 적은 왼쪽(-x). 기울기는 돌진 방향의 x 부호를 따른다(오른쪽이면 시계 방향).
func play_attack(direction: Vector2, distance: float = ATTACK_DISTANCE, tilt_deg: float = ATTACK_TILT_DEG) -> void:
	_reset_motion()
	_home = position
	var dir: Vector2 = Vector2.LEFT if is_enemy else Vector2.RIGHT
	if direction.length() > 0.01:
		dir = direction.normalized()
	_last_attack_dir = dir
	var home: Vector2 = _home
	var tilt: float = deg_to_rad(tilt_deg) * (1.0 if dir.x >= 0.0 else -1.0)
	_motion_tween = create_tween()
	_motion_tween.tween_property(self, "position", home + dir * distance, 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_motion_tween.parallel().tween_property(self, "rotation", tilt, 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_motion_tween.tween_property(self, "position", home, 0.13).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_motion_tween.parallel().tween_property(self, "rotation", 0.0, 0.13).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_motion_tween.tween_callback(func():
		position = home
		rotation = 0.0
	)


## 짧은 펀치 스케일(1.0→1.08→1.0, 0.12초): 연쇄·잭팟 같은 순간용. 위치·판정과 무관.
func play_punch() -> void:
	if _punch_tween != null and _punch_tween.is_valid():
		_punch_tween.kill()
	scale = Vector2.ONE
	_punch_tween = create_tween()
	_punch_tween.tween_property(self, "scale", Vector2(PUNCH_SCALE, PUNCH_SCALE), 0.05)
	_punch_tween.tween_property(self, "scale", Vector2.ONE, 0.07)
	_punch_tween.tween_callback(func(): scale = Vector2.ONE)


## 피격 모션: 붉은 플래시 + 작은 좌우 흔들림(화면 전체 흔들림 아님).
func play_hit() -> void:
	_reset_motion()
	_home = position
	var home: Vector2 = _home
	_hit_overlay.color = Color(1.0, 0.18, 0.18, P2_HIT_OVERLAY_ALPHA if _p2_look else 0.5)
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
	_spark.scale = Vector2(0.9, 0.9)
	_motion_tween = create_tween()
	_motion_tween.tween_property(self, "position", home + Vector2(0, -16), 0.09).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_motion_tween.parallel().tween_property(_spark, "scale", Vector2(2.0, 2.0), 0.09)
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
	rotation = 0.0   # 끊긴 공격 기울기가 남지 않게 정확히 복원
	if _punch_tween != null and _punch_tween.is_valid():
		_punch_tween.kill()
	_punch_tween = null
	scale = Vector2.ONE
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


func _make_text(pos: Vector2, sz: Vector2, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.position = pos
	lbl.size = sz
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	# 타일 바탕: 거의 투명한 얇은 얼음/돌 판 (불투명 카드 아님)
	_bg = Panel.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = ALLY_FILL
	sb.border_color = ALLY_EDGE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	_bg.add_theme_stylebox_override("panel", sb)
	_bg_style = sb
	add_child(_bg)

	# 발판: 캐릭터 발밑의 납작한 반투명 얼음판
	_platform = Panel.new()
	_platform.position = Vector2(12, 150)
	_platform.size = Vector2(TILE_W - 24.0, 26)
	_platform.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = ALLY_PLATFORM
	psb.border_color = ALLY_EDGE
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(14)
	_platform.add_theme_stylebox_override("panel", psb)
	_platform_style = psb
	add_child(_platform)

	# 몸체: Polygon2D 육각형 플레이스홀더 (스프라이트를 못 불러올 때만 보임)
	_body = Polygon2D.new()
	_body.position = Vector2(TILE_W * 0.5, 98)
	_body.scale = Vector2(2.2, 2.2)
	_body.polygon = PackedVector2Array([
		Vector2(0, -28), Vector2(22, -13), Vector2(22, 13),
		Vector2(0, 28), Vector2(-22, 13), Vector2(-22, -13)
	])
	_body.color = _body_color
	add_child(_body)

	# 스프라이트: 256×256 도트를 비율 유지·가운데 정렬·nearest 로 크게 표시
	_sprite = TextureRect.new()
	_sprite.position = SPRITE_AREA.position
	_sprite.size = SPRITE_AREA.size
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.visible = false
	add_child(_sprite)

	# 이름(작게) — 타일 맨 위 머리글 영역(스프라이트보다 위, 겹치지 않음)
	_name_label = _make_text(Vector2(6, 0), Vector2(TILE_W - 84.0, NAME_H), 12, Color("#f2f6ff"))
	_name_label.clip_text = true
	add_child(_name_label)

	# 소시오패스 상태 배지(각성 / 광란 / 붙어 있음) — 엔진 상태를 읽어 battle_board 가 채운다
	# HP 바(y 163~)와 붙어 보이지 않도록 위로 올리고(y 138~156) 어두운 반투명 배경을 깐다.
	_solo_label = _make_text(Vector2(6, 138), Vector2(TILE_W - 52.0, 18), 11, Color("#c9a8ff"))
	_solo_label.clip_text = true
	var solo_bg := StyleBoxFlat.new()
	solo_bg.bg_color = Color(0.04, 0.06, 0.11, 0.72)
	solo_bg.set_corner_radius_all(4)
	solo_bg.content_margin_left = 4.0
	solo_bg.content_margin_right = 4.0
	_solo_label.add_theme_stylebox_override("normal", solo_bg)
	_solo_label.visible = false
	add_child(_solo_label)

	# 보호막 표시: 🛡️ N
	_shield_label = _make_text(Vector2(TILE_W - 74.0, 0), Vector2(68, NAME_H), 12, Color("#7ad7ff"))
	_shield_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_shield_label.visible = false
	add_child(_shield_label)

	# 발치의 얇은 HP 바
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false  # 먼저 꺼야 최소 높이가 글자 높이로 커지지 않는다
	_hp_bar.custom_minimum_size = Vector2(TILE_W - 52.0, 11)
	_hp_bar.position = Vector2(8, 164)
	_hp_bar.size = Vector2(TILE_W - 52.0, 11)
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_fill = StyleBoxFlat.new()
	_hp_fill.bg_color = Color("#6fe3a1")
	_hp_fill.set_corner_radius_all(4)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.06, 0.08, 0.14, 0.75)
	back.set_corner_radius_all(4)
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill)
	_hp_bar.add_theme_stylebox_override("background", back)
	add_child(_hp_bar)

	_hp_label = Label.new()
	_hp_label.position = Vector2(8, 163)
	_hp_label.size = Vector2(TILE_W - 52.0, 13)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_label.add_theme_font_size_override("font_size", 9)
	_hp_label.add_theme_color_override("font_color", Color("#0b0f1a"))
	_hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hp_label)

	# 무기 아이콘 — 오른쪽 아래 작은 뱃지(변칙이면 주황 테두리)
	_weapon_badge = Panel.new()
	_weapon_badge.position = Vector2(TILE_W - 36.0, 148)
	_weapon_badge.size = Vector2(28, 26)
	_weapon_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_style = StyleBoxFlat.new()
	_weapon_style.bg_color = Color(0.04, 0.06, 0.11, 0.75)
	_weapon_style.border_color = Color("#9fb3d9")
	_weapon_style.set_border_width_all(1)
	_weapon_style.set_corner_radius_all(7)
	_weapon_badge.add_theme_stylebox_override("panel", _weapon_style)
	_weapon_badge.visible = false
	add_child(_weapon_badge)
	_weapon_label = Label.new()
	_weapon_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_weapon_label.add_theme_font_size_override("font_size", 15)
	_weapon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_badge.add_child(_weapon_label)

	# 직업 배지(PR5) — 무기 배지 바로 위. 종족 도트만으로는 직업을 알 수 없어 1글자 pill 로 병기한다.
	_class_badge = Panel.new()
	_class_badge.position = Vector2(TILE_W - 36.0, 120)
	_class_badge.size = Vector2(28, 24)
	_class_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_class_style = StyleBoxFlat.new()
	_class_style.bg_color = Color(0.04, 0.06, 0.11, 0.8)
	_class_style.border_color = Color("#9fb3d9")
	_class_style.set_border_width_all(2)
	_class_style.set_corner_radius_all(7)
	_class_badge.add_theme_stylebox_override("panel", _class_style)
	_class_badge.visible = false
	add_child(_class_badge)
	_class_label = Label.new()
	_class_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_class_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_class_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_class_label.add_theme_font_size_override("font_size", 13)
	_class_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_class_badge.add_child(_class_label)

	_hit_overlay = ColorRect.new()
	_hit_overlay.size = Vector2(TILE_W, TILE_H)
	_hit_overlay.color = Color(1.0, 0.18, 0.18, 0.0)
	_hit_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_overlay.visible = false
	add_child(_hit_overlay)

	_spark = Polygon2D.new()
	_spark.position = Vector2(TILE_W * 0.5, 98)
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
	sel.set_corner_radius_all(10)
	_select_frame.add_theme_stylebox_override("panel", sel)
	_select_frame.visible = false
	add_child(_select_frame)

	_select_label = _make_text(Vector2(TILE_W - 74.0, 0), Vector2(68, NAME_H), 12, Color("#ffd166"))
	_select_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_select_label.visible = false
	add_child(_select_label)

	_ko_overlay = ColorRect.new()
	_ko_overlay.position = Vector2(0, 0)
	_ko_overlay.size = Vector2(TILE_W, TILE_H)
	_ko_overlay.color = Color(0.05, 0.07, 0.12, 0.45)
	_ko_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ko_overlay.visible = false
	add_child(_ko_overlay)

	_ko_label = Label.new()
	_ko_label.position = Vector2(0, 0)
	_ko_label.size = Vector2(TILE_W, TILE_H)
	_ko_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ko_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ko_label.text = "KO"
	_ko_label.add_theme_font_size_override("font_size", 34)
	_ko_label.add_theme_color_override("font_color", Color("#ff8a8a"))
	_ko_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_ko_label.add_theme_constant_override("outline_size", 6)
	_ko_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ko_label.visible = false
	add_child(_ko_label)
