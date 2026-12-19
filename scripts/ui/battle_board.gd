extends Control
## 《엇박자 원정대》 Phase 1 — 가로(좌↔우) 전투 보드 UI (왼쪽 아군 2열×3행 · 오른쪽 적 2열×3행)
##
## · engine.combat_engine.gd 만 규칙을 판정한다. 이 스크립트는 engine.events[] 를 소비해
##   캐릭터 타일 갱신 · Line2D 연쇄 빔 · 떠오르는 피해/보호막 라벨 · 최근 사건 로그를 그린다.
## · 배속 1×/2×/4× 는 UI가 틱을 소비하는 속도만 바꾼다(논리 결과 동일, PHASE1-SPEC U10).
## · ① 정석 무기 기본 장착: 대원은 정석 무기(전사=검 / 마법사=지팡이 / 정찰자=활)로 시작하고,
##   준비 단계에서 대원을 눌러 뜨는 하단 정보 바에서 무기를 바꿔 끼우면 변칙 스킬이 열린다(전투 다시 시작).

const CombatEngine = preload("res://scripts/core/combat_engine.gd")
const DataLoader = preload("res://scripts/core/data_loader.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")
const Expedition = preload("res://scripts/core/expedition.gd")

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
## 가로(좌↔우) 전장 — 2열×3행 GridContainer 에 위→아래, 왼쪽→오른쪽 순서로 넣는다.
## 아군: 왼쪽 열 = 뒷줄(뒤1~3), 오른쪽 열 = 앞줄(앞1~3). 적: 왼쪽 열 = 앞줄(적 앞1~3), 오른쪽 열 = 뒷줄.
## core 의 슬롯 의미(F1~F3 앞줄, B1~B3 뒷줄)와 상하좌우 인접 규칙은 그대로이고 화면 배치만 바뀐다.
const ALLY_CELL_ORDER := ["B1", "F1", "B2", "F2", "B3", "F3"]
const ENEMY_CELL_ORDER := ["F1", "B1", "F2", "B2", "F3", "B3"]
const BG_PATH := "res://assets/bg/frost_pass_bg.png"
const ALLY_HINT := "위·아래·양옆으로 붙어야 연쇄! (대각선 X)"
const TOP_BAR_H := 48.0
const FIELD_TOP := 72.0
const MID_GAP_W := 250.0        # 아군 블록 ↔ 적 블록 사이 가운데 간격 (220~280)
const GRID_H_SEP := 8
const GRID_V_SEP := 2
const START_TOP := 646.0        # 하단 중앙 큰 버튼(전투 시작 / 보상 고르기 / 다음 전투 / 원정 결과 보기)
const BIG_BUTTON_H := 56.0
const INFO_BAR_TOP := 196.0     # 대원 정보/무기 바: 가운데 간격 안(세로로 쌓음)
## 떠오르는 라벨 레인(타일 중심 기준 오프셋): 피해 숫자는 상단 중앙, 흡수·보호막·버프는 좌측 아래,
## 사건 태그·경고·특성·소시오패스·KO 는 오른쪽 위. 같은 레인에 연달아 뜨면 STAGGER 만큼씩 비켜 쌓는다.
const FLOAT_LANES := {
	"damage": Vector2(0, -34),
	"buff": Vector2(-58, 30),
	"event": Vector2(64, -78)
}
const FLOAT_STAGGER_PX := 10.0
const FLOAT_STAGGER_STEPS := 3
const FLOAT_RISE_PX := 30.0
## 타격감: 아주 짧고 약한 흔들림(2~4px, 0.1초) + 약한 번쩍임. 주경님 직접 요청 예외(CLAUDE.md §1.10).
const SHAKE_PX_LIGHT := 2.0
const SHAKE_PX_HEAVY := 4.0
const SHAKE_SEC := 0.1
const FLASH_ALPHA := 0.10
const SNOW_COUNT := 50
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
var _demo_box: VBoxContainer          # 파티 시험(소시오패스 데모) — 빠른 데모에서만 보인다
var _mode_button: Button              # 원정 ↔ 빠른 데모 전환
var _restart_button: Button
var _start_button: Button             # ⚔ 전투 시작 (준비 단계에서만)
var _ally_title: Label
var _stash_label: Label
var _bg_rect: TextureRect              # 가장 뒤(자식 0번)에 깔리는 서리 고개 배경
var _rules_panel: PanelContainer       # [규칙] 오버레이 패널 (기본 닫힘)
var _log_panel: PanelContainer         # [로그] 오버레이 패널 (기본 닫힘)
var _rules_button: Button
var _log_button: Button
var _new_run_button: Button
var _audio: Node = null                # Main 씬의 AudioManager (없어도 게임은 돌아간다)
var _sound_button: Button
var _p2: Control = null               # 2막 미리보기 오버레이(열려 있을 때만)
var _p2_active: bool = false
var _p2run: Control = null            # 2막 원정 화면(기본 첫 화면). 열려 있을 때만
var _p2run_active: bool = false
var _p2_button: Button
var _snow: CPUParticles2D
var _field: HBoxContainer
var _field_home: Vector2 = Vector2.ZERO
var _shake_tween: Tween = null
var _flash_rect: ColorRect
var _flash_tween: Tween = null
var _float_seq: Dictionary = {}        # 레인 → 지금까지 띄운 개수 (스태거용)
var _hit_seen: int = 0                 # 이번 틱 소비에서 실제로 HP 가 깎인 횟수 (흔들림 판단)
var _shake_power: float = 0.0
var _info_bar: PanelContainer          # 대원을 눌러 선택했을 때만 뜨는 하단 정보/무기 바
var _info_label: Label
var _enemy_cells: Dictionary = {}      # "F1" -> 적 UnitView 또는 빈 발판

# --- 원정 루프 (준비 → 전투 → 보상) : 규칙은 expedition.gd / combat_engine.gd, 여기는 그리기·입력만 ---
var _exp: Expedition = null
var _quick_demo: bool = false         # true 면 예전 방식(자동 전투 시작 · 다음 전투) 빠른 데모
var _phase: String = "BATTLE"         # PREP / BATTLE / REWARD / VICTORY / DEFEAT
var _selected_slot: String = ""
var _run_no: int = 0
var _ally_cells: Dictionary = {}      # "F2" -> UnitView 또는 빈칸 Panel (눌러서 자리 이동)
var _preview_layer: Control
var _preview_dirty: bool = false
var _preview_wait: int = 0
var _overlay: Control = null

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
var _weapon_rows: VBoxContainer       # 정보 바 안: 선택한 대원의 무기 교체 줄
var _status_label: Label
var _rules_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_audio = get_node_or_null("AudioManager")
	_data = DataLoader.load_data()
	_exp = Expedition.new(_data)
	_init_demo_loadout()
	_build_ui()
	_begin_new_expedition()
	# 웹/데스크톱 실행의 첫 화면은 2막 원정 로비. 헤드리스(테스트)에서는 열지 않아 기존 1막 화면이 그대로 첫 화면이다.
	if DisplayServer.get_name() != "headless":
		open_phase2_run("", "", true)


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

func _full_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_ui() -> void:
	# ---- 1) 가장 뒤: 서리 고개 배경 + 어두운 톤 + 약한 비네트 ----
	_bg_rect = TextureRect.new()
	_bg_rect.name = "Background"
	_bg_rect.texture = UnitView.load_sprite(BG_PATH)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_rect(_bg_rect)
	add_child(_bg_rect)
	move_child(_bg_rect, 0)   # Main 씬의 AudioManager 보다도 뒤(자식 0번)

	var dim := ColorRect.new()
	dim.name = "BackgroundDim"
	dim.color = Color(0.04, 0.06, 0.12, 0.38) if _bg_rect.texture != null else Color("#121624")
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_rect(dim)
	add_child(dim)

	var vg_grad := Gradient.new()
	vg_grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	vg_grad.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.55)])
	var vg_tex := GradientTexture2D.new()
	vg_tex.gradient = vg_grad
	vg_tex.fill = GradientTexture2D.FILL_RADIAL
	vg_tex.fill_from = Vector2(0.5, 0.5)
	vg_tex.fill_to = Vector2(1.0, 0.5)
	vg_tex.width = 256
	vg_tex.height = 144
	var vignette := TextureRect.new()
	vignette.name = "Vignette"
	vignette.texture = vg_tex
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_rect(vignette)
	add_child(vignette)

	# 은은한 눈발 (CPUParticles2D 50개, 느리게·반투명) — 캐릭터·글자보다 뒤라 가독성을 해치지 않는다
	_build_snow()

	# ---- 2) 가로 전장: 왼쪽 = 아군(2열×3행), 오른쪽 = 적(2열×3행) ----
	# 아군 블록 + 가운데 간격(MID_GAP_W) + 적 블록을 화면 가운데에 밀착 배치 (6차 가운데 여백 약 500px → 250px)
	var field := HBoxContainer.new()
	field.name = "Field"
	var block_w: float = UnitView.TILE_W * 2.0 + float(GRID_H_SEP)
	var half_w: float = (block_w * 2.0 + MID_GAP_W) * 0.5
	field.anchor_left = 0.5
	field.anchor_right = 0.5
	field.offset_left = -half_w
	field.offset_right = half_w
	field.offset_top = FIELD_TOP
	field.offset_bottom = FIELD_TOP + 560.0
	field.add_theme_constant_override("separation", 0)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(field)
	_field = field
	_field_home = _field_home_pos()

	var ally_box := VBoxContainer.new()
	ally_box.add_theme_constant_override("separation", 2)
	ally_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(ally_box)
	ally_box.add_child(_make_column_header(["뒷줄", "앞줄"], Color("#a1f0c9")))
	_ally_grid = GridContainer.new()
	_ally_grid.columns = 2
	_ally_grid.add_theme_constant_override("h_separation", GRID_H_SEP)
	_ally_grid.add_theme_constant_override("v_separation", GRID_V_SEP)
	ally_box.add_child(_ally_grid)

	# 가운데 빈 공간: 전투 이름 + 연결 안내 한 줄 (연쇄 빔이 지나가는 곳이라 위쪽에만)
	var mid_gap := VBoxContainer.new()
	mid_gap.name = "MidGap"
	mid_gap.custom_minimum_size = Vector2(MID_GAP_W, 0)
	mid_gap.size_flags_horizontal = Control.SIZE_FILL
	mid_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(mid_gap)
	_enemy_title = _make_label("적", 14, Color("#ffd2c6"))
	_enemy_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enemy_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enemy_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_enemy_title.add_theme_constant_override("outline_size", 5)
	mid_gap.add_child(_enemy_title)
	_ally_title = _make_label(ALLY_HINT, 12, Color("#a1f0c9"))
	_ally_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ally_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ally_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_ally_title.add_theme_constant_override("outline_size", 4)
	mid_gap.add_child(_ally_title)

	var enemy_box := VBoxContainer.new()
	enemy_box.add_theme_constant_override("separation", 2)
	enemy_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(enemy_box)
	enemy_box.add_child(_make_column_header(["앞줄", "뒷줄"], Color("#ffb3a1")))
	_enemy_grid = GridContainer.new()
	_enemy_grid.columns = 2
	_enemy_grid.add_theme_constant_override("h_separation", GRID_H_SEP)
	_enemy_grid.add_theme_constant_override("v_separation", GRID_V_SEP)
	enemy_box.add_child(_enemy_grid)

	# ---- 3) 선택 안내·서리 안내 한 줄 (상단 바 바로 아래) ----
	_banner_label = _make_label("", 12, Color("#cfe0ff"))
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_label.clip_text = true
	_banner_label.anchor_right = 1.0
	_banner_label.offset_top = 50.0
	_banner_label.offset_bottom = 70.0
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var banner_sb := StyleBoxFlat.new()
	banner_sb.bg_color = Color(0.03, 0.05, 0.10, 0.5)
	banner_sb.content_margin_left = 10.0
	banner_sb.content_margin_right = 10.0
	_banner_label.add_theme_stylebox_override("normal", banner_sb)
	add_child(_banner_label)

	# ---- 4) 하단: 대원 정보/무기 바(선택했을 때만) · 전투 시작 · 작은 안내 ----
	_info_bar = PanelContainer.new()
	_info_bar.name = "InfoBar"
	_info_bar.anchor_left = 0.5
	_info_bar.anchor_right = 0.5
	_info_bar.offset_left = -(MID_GAP_W * 0.5 - 4.0)
	_info_bar.offset_right = MID_GAP_W * 0.5 - 4.0
	_info_bar.offset_top = INFO_BAR_TOP
	_info_bar.offset_bottom = INFO_BAR_TOP + 10.0
	var info_sb := StyleBoxFlat.new()
	info_sb.bg_color = Color(0.05, 0.07, 0.14, 0.88)
	info_sb.border_color = Color("#ffd166")
	info_sb.set_border_width_all(1)
	info_sb.set_corner_radius_all(10)
	info_sb.set_content_margin_all(8)
	_info_bar.add_theme_stylebox_override("panel", info_sb)
	_info_bar.visible = false
	add_child(_info_bar)
	var info_box := VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 4)
	_info_bar.add_child(info_box)
	_info_label = _make_label("", 12, Color("#f2f6ff"))
	_info_label.custom_minimum_size = Vector2(MID_GAP_W - 32.0, 0)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_box.add_child(_info_label)
	_weapon_rows = VBoxContainer.new()
	_weapon_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_child(_weapon_rows)
	_stash_label = _make_label("", 11, Color("#ffb347"))
	_stash_label.custom_minimum_size = Vector2(MID_GAP_W - 32.0, 0)
	_stash_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_box.add_child(_stash_label)

	_start_button = Button.new()
	_start_button.name = "StartButton"
	_start_button.text = str(_data.get("labels", {}).get("expedition", {}).get("start_button", "⚔ 전투 시작"))
	_start_button.anchor_left = 0.5
	_start_button.anchor_right = 0.5
	_start_button.offset_left = -170.0
	_start_button.offset_right = 170.0
	_start_button.offset_top = START_TOP
	_start_button.offset_bottom = START_TOP + BIG_BUTTON_H
	_start_button.custom_minimum_size = Vector2(340, BIG_BUTTON_H)
	_start_button.add_theme_font_size_override("font_size", 22)
	_style_primary_button(_start_button)
	_start_button.visible = false
	_start_button.pressed.connect(_on_start_pressed)
	add_child(_start_button)

	# 전투가 끝나면 같은 자리·같은 강조 스타일로 뜨는 큰 버튼 (보상 고르기 / 다음 전투 / 원정 결과 보기)
	_next_button = Button.new()
	_next_button.name = "NextButton"
	_next_button.text = "다음 전투 →"
	_next_button.anchor_left = 0.5
	_next_button.anchor_right = 0.5
	_next_button.offset_left = -170.0
	_next_button.offset_right = 170.0
	_next_button.offset_top = START_TOP
	_next_button.offset_bottom = START_TOP + BIG_BUTTON_H
	_next_button.custom_minimum_size = Vector2(340, BIG_BUTTON_H)
	_next_button.add_theme_font_size_override("font_size", 22)
	_style_primary_button(_next_button)
	_next_button.visible = false
	_next_button.pressed.connect(_on_next_pressed)
	add_child(_next_button)

	_status_label = _make_label("키보드: 1 / 2 / 4 배속 · Space 일시정지 · R 다시 시작 · N 다음 전투", 10, Color("#a9b6d3"))
	_status_label.offset_left = 12.0
	_status_label.offset_top = 702.0
	_status_label.offset_right = 452.0
	_status_label.offset_bottom = 718.0
	_status_label.clip_text = true
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_status_label.add_theme_constant_override("outline_size", 3)
	add_child(_status_label)

	# ---- 5) 상단 슬림 바 ----
	_build_top_bar()

	# ---- 6) 연출 레이어 (Line2D 빔 + 떠오르는 라벨) — 패널보다 아래 ----
	_preview_layer = Control.new()
	_full_rect(_preview_layer)
	_preview_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_layer.z_index = 40
	add_child(_preview_layer)

	_flash_rect = ColorRect.new()
	_flash_rect.name = "HitFlash"
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_rect(_flash_rect)
	_flash_rect.z_index = 45
	add_child(_flash_rect)

	_beam_layer = Control.new()
	_full_rect(_beam_layer)
	_beam_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam_layer.z_index = 50
	add_child(_beam_layer)

	# ---- 7) 접이식 오버레이 패널 (기본 닫힘) ----
	_build_rules_panel()
	_build_log_panel()

	_set_speed_visual(1.0)


func _build_top_bar() -> void:
	var top := PanelContainer.new()
	top.name = "TopBar"
	top.anchor_right = 1.0
	top.offset_bottom = TOP_BAR_H
	top.custom_minimum_size = Vector2(0, TOP_BAR_H)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.12, 0.88)
	sb.border_color = Color(0.25, 0.32, 0.50, 0.7)
	sb.border_width_bottom = 1
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	top.add_theme_stylebox_override("panel", sb)
	add_child(top)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	top.add_child(row)

	var title := _make_label("⚔ 엇박자 원정대", 20, Color("#f2f6ff"))
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)

	_stage_label = _make_label("", 14, Color("#b8c8e8"))
	_stage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_stage_label)

	_timer_label = _make_label("0.0초", 18, Color("#ffd166"))
	_timer_label.text = "0.0초"
	_timer_label.custom_minimum_size = Vector2(76, 0)
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_timer_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var group := ButtonGroup.new()
	for entry in [["1×", 1.0], ["2×", 2.0], ["4×", 4.0]]:
		var sbtn := Button.new()
		sbtn.text = str(entry[0])
		sbtn.toggle_mode = true
		sbtn.button_group = group
		sbtn.custom_minimum_size = Vector2(52, 36)
		sbtn.add_theme_font_size_override("font_size", 15)
		sbtn.pressed.connect(_on_speed_button.bind(float(entry[1])))
		row.add_child(sbtn)
		_speed_buttons[float(entry[1])] = sbtn

	_p2_button = Button.new()
	_p2_button.name = "Phase2Button"
	_p2_button.text = "2막 미리보기"
	_p2_button.custom_minimum_size = Vector2(118, 36)
	_p2_button.add_theme_font_size_override("font_size", 14)
	_p2_button.pressed.connect(open_phase2)
	row.add_child(_p2_button)

	_sound_button = Button.new()
	_sound_button.name = "SoundButton"
	_sound_button.custom_minimum_size = Vector2(92, 36)
	_sound_button.add_theme_font_size_override("font_size", 14)
	_sound_button.pressed.connect(_on_sound_button)
	row.add_child(_sound_button)
	_update_sound_button()

	_rules_button = Button.new()
	_rules_button.text = "규칙"
	_rules_button.toggle_mode = true
	_rules_button.custom_minimum_size = Vector2(70, 36)
	_rules_button.add_theme_font_size_override("font_size", 14)
	_rules_button.pressed.connect(_on_rules_button)
	row.add_child(_rules_button)

	_log_button = Button.new()
	_log_button.text = "로그"
	_log_button.toggle_mode = true
	_log_button.custom_minimum_size = Vector2(70, 36)
	_log_button.add_theme_font_size_override("font_size", 14)
	_log_button.pressed.connect(_on_log_button)
	row.add_child(_log_button)

	_new_run_button = Button.new()
	_new_run_button.text = "새 원정"
	_new_run_button.custom_minimum_size = Vector2(92, 36)
	_new_run_button.add_theme_font_size_override("font_size", 14)
	_new_run_button.pressed.connect(_on_new_run_pressed)
	row.add_child(_new_run_button)


## 반투명 어두운 오버레이 패널 하나를 만들고 (패널, 내용 VBox) 를 돌려준다. 기본은 닫힘.
func _make_overlay_panel(panel_name: String, title_text: String, left: float, width: float, close_cb: Callable) -> Array:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.offset_left = left
	panel.offset_top = 56.0
	panel.offset_right = left + width
	panel.offset_bottom = START_TOP - 8.0
	panel.z_index = 60
	panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.12, 0.86)
	sb.border_color = Color(0.35, 0.45, 0.68, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var t := _make_label(title_text, 16, Color("#f2f6ff"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close_btn := Button.new()
	close_btn.text = "닫기"
	close_btn.custom_minimum_size = Vector2(64, 30)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.pressed.connect(close_cb)
	head.add_child(close_btn)
	return [panel, box]


func _build_rules_panel() -> void:
	var made: Array = _make_overlay_panel("RulesPanel", "규칙", 12.0, 420.0, _on_rules_button.bind(false))
	_rules_panel = made[0]
	var box: VBoxContainer = made[1]
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 4)
	scroll.add_child(inner)

	inner.add_child(_make_label("사건 표시", 15, Color("#f2f6ff")))
	var tags: Dictionary = _data.get("tags", {})
	var tag_desc := {
		"N": "🎯 노출 — 적 공격의 시작 · 적 특수 예고",
		"C": "⚡ 공명 — 노력형이 받아 🔥 추격",
		"T": "🔥 추격 — 경쟁심이 받아 +12",
		"P": "🛡️ 보호 — 침착함이 받아 기본공격 +8",
		"W": "❄️ 경고 — 서리 1초 전 예고 · 예민함"
	}
	for t in ["N", "C", "T", "P", "W"]:
		var tag_row := _make_label(str(tag_desc.get(t, str(tags.get(t, {}).get("label", t)))), 12, TAG_COLORS.get(t, Color("#c6d4f0")))
		tag_row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(tag_row)

	inner.add_child(HSeparator.new())
	inner.add_child(_make_label("꼭 알아둘 규칙", 14, Color("#f2f6ff")))
	var rules: Array = _data.get("ui_rules_ko", [])
	var rule_lines: Array = []
	for i in range(mini(rules.size(), 6)):
		rule_lines.append("· " + str(rules[i]))
	_rules_label = _make_label("\n".join(rule_lines), 11, Color("#b8c6e2"))
	_rules_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(_rules_label)

	inner.add_child(HSeparator.new())
	_mode_button = Button.new()
	_mode_button.custom_minimum_size = Vector2(0, 34)
	_mode_button.add_theme_font_size_override("font_size", 13)
	_mode_button.pressed.connect(_on_mode_button)
	inner.add_child(_mode_button)
	_demo_box = VBoxContainer.new()
	_demo_box.add_theme_constant_override("separation", 4)
	inner.add_child(_demo_box)
	_demo_box.add_child(_make_label("파티 시험", 14, Color("#f2f6ff")))
	_demo_button = Button.new()
	_demo_button.custom_minimum_size = Vector2(0, 30)
	_demo_button.add_theme_font_size_override("font_size", 12)
	_demo_button.pressed.connect(_on_demo_button)
	_demo_box.add_child(_demo_button)
	var demo_hint := _make_label("눌러서 바꿔요. 소시오패스는 위·아래·양옆에 동료가 없을 때만 각성해요.", 11, Color("#9fb3d9"))
	demo_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_demo_box.add_child(demo_hint)
	_update_demo_button()
	_restart_button = Button.new()
	_restart_button.text = "처음부터"
	_restart_button.custom_minimum_size = Vector2(0, 32)
	_restart_button.add_theme_font_size_override("font_size", 12)
	_restart_button.pressed.connect(_on_restart_pressed)
	inner.add_child(_restart_button)


func _build_log_panel() -> void:
	var made: Array = _make_overlay_panel("LogPanel", "최근 사건", 858.0, 410.0, _on_log_button.bind(false))
	_log_panel = made[0]
	var box: VBoxContainer = made[1]
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_log_label = _make_label("", 12, Color("#d3def5"))
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(_log_label)
	_result_label = _make_label("", 15, Color("#ffd166"))
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_result_label)


## 패널 열기/닫기. 인자가 없으면 (버튼으로) 반전, 있으면 그 값으로.
func _on_rules_button(open: Variant = null) -> void:
	_sfx("click")
	_set_panel_open(_rules_panel, _rules_button, (not _rules_panel.visible) if open == null else bool(open))


func _on_log_button(open: Variant = null) -> void:
	_sfx("click")
	_set_panel_open(_log_panel, _log_button, (not _log_panel.visible) if open == null else bool(open))


func _set_panel_open(panel: Control, btn: Button, open: bool) -> void:
	if panel == null:
		return
	panel.visible = open
	if btn != null:
		btn.set_pressed_no_signal(open)
	if open and panel == _log_panel:
		_redraw_log()


# ---- 소리 / 눈발 / 타격감 ----

func _sfx(sfx_name: String) -> void:
	if _audio != null and _audio.has_method("play_sfx"):
		_audio.play_sfx(sfx_name)


func _on_sound_button() -> void:
	if _audio == null:
		return
	_audio.toggle_muted()
	_update_sound_button()
	_sfx("click")   # 음소거 상태면 자동으로 무시된다


func _update_sound_button() -> void:
	if _sound_button == null:
		return
	var muted: bool = _audio != null and bool(_audio.is_muted())
	_sound_button.text = "소리 OFF" if muted else "소리 ON"
	_sound_button.tooltip_text = "눌러서 소리를 %s" % ("켜요" if muted else "꺼요")


## 서리 고개 눈발: 작은 둥근 점 50개가 느리게 내려온다. 화면 전체, 반투명, CPU 파티클(gl_compatibility·웹 호환).
func _build_snow() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 8
	tex.height = 8
	_snow = CPUParticles2D.new()
	_snow.name = "SnowParticles"
	_snow.amount = SNOW_COUNT
	_snow.lifetime = 16.0
	_snow.preprocess = 16.0
	_snow.texture = tex
	_snow.position = Vector2(640, -12)
	_snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_snow.emission_rect_extents = Vector2(660, 4)
	_snow.direction = Vector2(0.18, 1.0)
	_snow.spread = 14.0
	_snow.gravity = Vector2(0, 0)
	_snow.initial_velocity_min = 24.0
	_snow.initial_velocity_max = 46.0
	_snow.scale_amount_min = 0.5
	_snow.scale_amount_max = 1.1
	_snow.color = Color(0.92, 0.96, 1.0, 0.5)
	_snow.local_coords = true
	_snow.z_index = 0
	add_child(_snow)


## 한 번의 틱 소비에서 실제로 HP 가 깎인 적중이 있었을 때만 호출: 아주 짧고 약한 흔들림 + 번쩍임.
func _hit_juice(power_px: float) -> void:
	_shake_field(power_px)
	_flash_screen()


## 전장 블록의 기준 위치(앵커·오프셋에서 계산 — 창 크기가 바뀌어도 맞다)
func _field_home_pos() -> Vector2:
	return Vector2(size.x * 0.5 + _field.offset_left, FIELD_TOP)


func _shake_field(power_px: float) -> void:
	if _field == null:
		return
	var p: float = clampf(power_px, SHAKE_PX_LIGHT, SHAKE_PX_HEAVY)
	_field_home = _field_home_pos()
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_field.position = _field_home
	_shake_tween = create_tween()
	var step: float = SHAKE_SEC / 4.0
	_shake_tween.tween_property(_field, "position", _field_home + Vector2(p, 0), step)
	_shake_tween.tween_property(_field, "position", _field_home + Vector2(-p, p * 0.5), step)
	_shake_tween.tween_property(_field, "position", _field_home + Vector2(p * 0.5, -p * 0.5), step)
	_shake_tween.tween_property(_field, "position", _field_home, step)
	_shake_tween.tween_callback(func(): _field.position = _field_home)


func _flash_screen() -> void:
	if _flash_rect == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_rect.color = Color(1, 1, 1, FLASH_ALPHA)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, SHAKE_SEC)


func _make_column_header(names: Array, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GRID_H_SEP)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in names:
		var lbl := _make_label(str(n), 12, color)
		lbl.custom_minimum_size = Vector2(UnitView.TILE_W, 0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		lbl.add_theme_constant_override("outline_size", 4)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lbl)
	return row


func _style_primary_button(b: Button) -> void:
	var names := {"normal": Color("#e9b730"), "hover": Color("#ffd166"), "pressed": Color("#c99a1e"), "disabled": Color("#6b6350")}
	for k in names.keys():
		var sb := StyleBoxFlat.new()
		sb.bg_color = names[k]
		sb.border_color = Color("#fff2c2")
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(14)
		b.add_theme_stylebox_override(str(k), sb)
	b.add_theme_color_override("font_color", Color("#1a1405"))
	b.add_theme_color_override("font_hover_color", Color("#1a1405"))
	b.add_theme_color_override("font_pressed_color", Color("#1a1405"))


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
	if _quick_demo:
		_sync_demo_ranks()
	_phase = "BATTLE"
	_selected_slot = ""
	_clear_preview_layer()
	_close_overlay()
	if _start_button != null:
		_start_button.visible = false
	_acc = 0.0
	_paused = false
	_last_result = ""
	_log_lines = []
	_float_seq.clear()
	_result_label.text = ""
	_next_button.visible = false
	_clear_beam_layer()

	var seed: int = (42 + (_stage_idx - 1) * int(_data["balance"].get("combat_seed_step", 1009))) & 0xFFFFFFFF
	if not _quick_demo:
		seed = _exp.combat_seed()
	var hero_defs: Array = []
	for h in _hero_loadout:
		hero_defs.append({
			"id": str(h["id"]), "card_id": str(h["card_id"]), "name": str(h["name"]),
			"slot": str(h["slot"]), "class_id": str(h["class_id"]),
			"weapon_id": str(h["weapon_id"]), "personality_id": str(h["personality_id"]),
			"rank": int(h["rank"]), "trait_ids": (h.get("trait_ids", []) as Array).duplicate()
		})
	_engine = CombatEngine.new()
	_engine.setup(_data, _stage_idx, seed, hero_defs, true)

	var enc: Dictionary = _engine.encounter
	_update_stage_labels()
	_ally_title.text = ALLY_HINT
	_banner_label.text = _stage_banner_text()

	_rebuild_boards()
	_rebuild_weapon_panel()
	_update_mode_ui()
	_append_log("전투 %d — %s 시작 (시드 %d)" % [_stage_idx, str(enc.get("name", "")), seed])
	_update_timer()


func _update_stage_labels() -> void:
	var enc: Dictionary = _engine.encounter
	_stage_label.text = "서리 고개 %d/4 · %s" % [_stage_idx, str(enc.get("name", ""))]
	_enemy_title.text = "적 — %s" % str(enc.get("name", ""))


func _stage_banner_text() -> String:
	if _engine == null:
		return ""
	if bool(_engine.hazard_enabled):
		return "❄️ 서리: 6·18·30·42·54초에 가로줄 하나가 얼어붙어 6 피해 (1초 전 경고 · 맞으면 다음 기본 공격 지연)"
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
	_ally_cells.clear()
	_enemy_cells.clear()

	# 적 보드(오른쪽): 왼쪽 열 = 적 앞1~3, 오른쪽 열 = 적 뒤1~3 — 우리 대원과 마주 본다
	for slot in ENEMY_CELL_ORDER:
		var enemy: Dictionary = {}
		for e in _engine.enemies:
			if str(e["slot"]) == slot:
				enemy = e
				break
		if enemy.is_empty():
			var eph := _make_placeholder("", true)
			_enemy_grid.add_child(eph)
			_enemy_cells[slot] = eph
		else:
			var view := _make_unit_view(enemy, "enemy:" + slot)
			_enemy_grid.add_child(view)
			_enemy_cells[slot] = view

	# 아군 보드(왼쪽): 왼쪽 열 = 뒤1~3, 오른쪽 열 = 앞1~3
	for slot in ALLY_CELL_ORDER:
		var hero: Dictionary = {}
		for h in _engine.heroes:
			if str(h["slot"]) == slot:
				hero = h
				break
		if hero.is_empty():
			var ph := _make_placeholder(DataLoader.slot_name(_data, slot), false)
			ph.mouse_filter = Control.MOUSE_FILTER_STOP
			ph.gui_input.connect(_on_cell_input.bind(slot))
			_ally_grid.add_child(ph)
			_ally_cells[slot] = ph
		else:
			var view := _make_unit_view(hero, "ally:" + slot)
			view.gui_input.connect(_on_cell_input.bind(slot))
			_ally_grid.add_child(view)
			_ally_cells[slot] = view
	_apply_selection()


## 빈 칸: 거의 투명한 옅은 발판. 준비 단계에서 대원을 고른 동안에만 금색으로 강조(자리 이동 가능 표시).
func _make_placeholder(text: String, is_enemy_side: bool) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(UnitView.TILE_W, UnitView.TILE_H)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	p.add_theme_stylebox_override("panel", sb)
	var strip := Panel.new()
	strip.position = Vector2(12, 150)
	strip.size = Vector2(UnitView.TILE_W - 24.0, 26)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ssb := StyleBoxFlat.new()
	ssb.set_corner_radius_all(14)
	strip.add_theme_stylebox_override("panel", ssb)
	p.add_child(strip)
	var lbl := _make_label(text, 12, Color(0.8, 0.88, 1.0, 0.55))
	lbl.position = Vector2(0, 154)
	lbl.size = Vector2(UnitView.TILE_W, 18)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	p.set_meta("enemy_side", is_enemy_side)
	p.set_meta("label", lbl)
	_style_placeholder(p, false)
	return p


func _style_placeholder(p: Panel, active: bool) -> void:
	var sb: StyleBoxFlat = p.get_theme_stylebox("panel") as StyleBoxFlat
	var strip: Panel = p.get_child(0) as Panel
	var ssb: StyleBoxFlat = strip.get_theme_stylebox("panel") as StyleBoxFlat
	var lbl: Label = p.get_meta("label") as Label
	var enemy_side: bool = bool(p.get_meta("enemy_side", false))
	if active:
		sb.bg_color = Color(1.0, 0.84, 0.35, 0.14)
		sb.border_color = Color(1.0, 0.84, 0.35, 0.85)
		sb.set_border_width_all(2)
		ssb.bg_color = Color(1.0, 0.84, 0.35, 0.30)
		lbl.add_theme_color_override("font_color", Color("#ffd166"))
		if lbl.text != "" and not lbl.text.begins_with("▶"):
			lbl.text = "▶ " + lbl.text
	else:
		var tint: Color = Color(1.0, 0.5, 0.45) if enemy_side else Color(0.6, 0.8, 1.0)
		sb.bg_color = Color(tint.r, tint.g, tint.b, 0.04)
		sb.border_color = Color(tint.r, tint.g, tint.b, 0.14)
		sb.set_border_width_all(1)
		ssb.bg_color = Color(tint.r, tint.g, tint.b, 0.10)
		lbl.add_theme_color_override("font_color", Color(0.8, 0.88, 1.0, 0.55))
		if lbl.text.begins_with("▶ "):
			lbl.text = lbl.text.substr(2)


func _make_unit_view(unit: Dictionary, key: String) -> UnitView:
	var view := UnitView.new()
	var info: Dictionary = {}
	if bool(unit["is_enemy"]):
		var edef: Dictionary = _engine.enemies_by_id.get(str(unit["enemy_id"]), {})
		info = {
			"id": str(unit["id"]), "is_enemy": true, "slot": str(unit["slot"]),
			"name": str(unit["name"]),
			"body_color": str(edef.get("color", "#8fa7c9")),
			"sprite": UnitView.sprite_path_for(true, "", "", str(unit["enemy_id"])),
			"sprite_flip_h": UnitView.sprite_flip_h_for(true, str(unit["enemy_id"]))
		}
	else:
		var cls: Dictionary = _engine.classes_by_id.get(str(unit["class_id"]), {})
		var wpn: Dictionary = _engine.weapons_by_id.get(str(unit["weapon_id"]), {})
		var is_variation: bool = _engine.weapon_kind_for(str(unit["class_id"]), str(unit["weapon_id"])) == "variation"
		info = {
			"id": str(unit["id"]), "is_enemy": false, "slot": str(unit["slot"]),
			"name": "%s · %s%s" % [str(unit["name"]), str(cls.get("name", "")), _trait_icons(unit)],
			"body_color": str(cls.get("color", "#8fb4ff")),
			"weapon_icon": str(wpn.get("icon", "")),
			"weapon_variation": is_variation,
			"sprite": UnitView.sprite_path_for(false, str(unit["class_id"]), str(unit["personality_id"]), "")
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


## 하단 정보/무기 바: 준비 단계에서 대원(아군) 타일을 눌러 선택했을 때만 보인다.
## 이름·직업·성격·장착 무기·스킬 1줄 + 가진 무기만 활성인 교체 버튼. 선택 해제·전투 중에는 닫힌다.
func _rebuild_weapon_panel() -> void:
	if _weapon_rows == null or _info_bar == null:
		return
	for c in _weapon_rows.get_children():
		_weapon_rows.remove_child(c)
		c.queue_free()
	_weapon_buttons.clear()
	var i: int = -1
	if _phase == "PREP" and not _quick_demo and _exp != null and _selected_slot != "" and _engine != null:
		i = _exp.hero_index_at(_selected_slot)
	_info_bar.visible = i >= 0
	if i < 0:
		return
	var h: Dictionary = _hero_loadout[i]
	var cid: String = str(h["class_id"])
	var cls: Dictionary = _engine.classes_by_id.get(cid, {})
	var pers: Dictionary = _engine.personalities_by_id.get(str(h["personality_id"]), {})
	var cur_w: Dictionary = _engine.weapons_by_id.get(str(h["weapon_id"]), {})
	var sk: Dictionary = _engine.skill_of(cid, str(h["weapon_id"]))
	var kind: String = _engine.weapon_kind_label_for(cid, str(h["weapon_id"]))
	var is_var: bool = _engine.weapon_kind_for(cid, str(h["weapon_id"])) == "variation"
	var ev: Dictionary = sk.get("event", {})
	var tag_text: String = str(_data["tags"].get(str(ev.get("tag", "")), {}).get("label", ""))
	_info_label.text = "%s · %s · %s(%s → %s) · %s %s [%s] · 스킬 %s %s" % [
		str(h["name"]), str(cls.get("name", "")), str(pers.get("name", "")),
		str(pers.get("input_ko", "")), str(pers.get("output_ko", "")),
		str(cur_w.get("icon", "")), str(cur_w.get("name", "")), kind, str(sk.get("name", "")), tag_text
	]
	_info_label.add_theme_color_override("font_color", Color("#ffcf8a") if is_var else Color("#f2f6ff"))
	var line := VBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	for wid in WEAPON_ORDER:
		var wkind: String = _engine.weapon_kind_label_for(cid, wid)
		var wvar: bool = _engine.weapon_kind_for(cid, wid) == "variation"
		var wbtn := Button.new()
		wbtn.text = "%s %s · %s" % [str(_engine.weapons_by_id.get(wid, {}).get("icon", "")), str(_engine.weapons_by_id.get(wid, {}).get("name", wid)), wkind]
		wbtn.toggle_mode = true
		wbtn.add_theme_font_size_override("font_size", 12)
		if wvar:
			wbtn.add_theme_color_override("font_color", Color("#ffb347"))
		wbtn.custom_minimum_size = Vector2(0, 30)
		wbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wbtn.set_pressed_no_signal(str(h["weapon_id"]) == wid)
		# 원정: 정석 무기 + 보관함에 있는 전리품만 끼울 수 있고, 준비 단계에서만 바꾼다
		var can_use: bool = _exp.can_equip(i, wid)
		wbtn.disabled = (not can_use) or _phase != "PREP"
		if not can_use:
			wbtn.text = "잠김 " + wbtn.text
			wbtn.tooltip_text = str(_data.get("labels", {}).get("expedition", {}).get("weapon_locked", ""))
		wbtn.pressed.connect(_on_weapon_choice.bind(i, wid))
		line.add_child(wbtn)
		_weapon_buttons["%d:%s" % [i, wid]] = wbtn
	_weapon_rows.add_child(line)
	_update_stash_label()


func _update_stash_label() -> void:
	if _stash_label == null:
		return
	if _quick_demo or _exp == null:
		_stash_label.text = ""
		return
	var L: Dictionary = _data.get("labels", {}).get("expedition", {})
	var names: Array = []
	for w in _exp.stash:
		names.append(str(_engine.weapons_by_id.get(str(w), {}).get("full_name", w)))
	_stash_label.text = "◆ %s %d/%d: %s" % [str(L.get("stash_title", "보관함")), _exp.stash.size(), int(_data["balance"].get("stash_capacity", 4)), ", ".join(names) if not names.is_empty() else str(L.get("stash_empty", "비어 있음"))]


# ============================================================
# 파티 시험 (소시오패스 솔로 / 동료 붙임) — 대원 구성만 바꾼다. 규칙은 엔진.
# ============================================================

func _on_demo_button() -> void:
	_set_demo_mode(_demo_mode + 1)


func _set_demo_mode(mode: int) -> void:
	_quick_demo = true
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
	if _p2_active or _p2run_active:
		return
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
	_sfx("click")
	_speed = speed
	_set_speed_visual(speed)


func _set_speed_visual(speed: float) -> void:
	for s in _speed_buttons.keys():
		var btn: Button = _speed_buttons[s]
		btn.set_pressed_no_signal(absf(float(s) - speed) < 0.001)
	_status_label.text = "배속 ×%d · Space 일시정지 · R 다시 시작 · N 다음 전투" % int(speed)


func _on_restart_pressed() -> void:
	_sfx("click")
	if _quick_demo:
		_start_stage(1)
	else:
		_run_no += 1
		_begin_new_expedition()


func _on_next_pressed() -> void:
	_sfx("click")
	if not _quick_demo:
		# 원정: 결과를 본 뒤 보상 선택 / 원정 결과 화면을 연다
		if _phase == "REWARD":
			_show_reward_overlay()
		elif _phase == "VICTORY" or _phase == "DEFEAT":
			_show_end_overlay()
		return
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
	if not _quick_demo:
		# 준비 단계에서만 교체. 교체해도 전투는 시작되지 않는다.
		if _phase != "PREP" or not _exp.equip(hero_idx, weapon_id):
			_rebuild_weapon_panel()
			return
		_sfx("click")      # 무기 교체
		_refresh_prep()
		_append_log("무기 교체 — %s: %s(%s · %s)" % [str(h["name"]), str(_engine.weapons_by_id.get(weapon_id, {}).get("name", weapon_id)), _engine.weapon_kind_label_for(str(h["class_id"]), weapon_id), str(_engine.skill_of(str(h["class_id"]), weapon_id).get("name", ""))])
		return
	h["weapon_id"] = weapon_id
	_sfx("click")
	var kind: String = _engine.weapon_kind_label_for(str(h["class_id"]), weapon_id)
	var sk: Dictionary = _engine.skill_of(str(h["class_id"]), weapon_id)
	# 준비 단계 규칙: 전투 중에는 바꿀 수 없으므로 이 전투를 처음부터 다시 시작한다.
	_start_stage(_stage_idx)
	_append_log("무기 교체 — %s: %s(%s · %s)" % [str(h["name"]), str(_engine.weapons_by_id.get(weapon_id, {}).get("name", weapon_id)), kind, str(sk.get("name", ""))])


# ============================================================
# 틱 진행 (배속은 여기서만 다르다)
# ============================================================

## 2막 미리보기(Phase 2) 오버레이 열기/닫기. 1막 원정 상태는 그대로 보존된다.
func open_phase2() -> void:
	if _p2_active:
		return
	var P2 = load("res://scripts/ui/phase2_board.gd")
	var V = load("res://scripts/core/phase2_data_validator.gd")
	var loaded: Dictionary = V.load_file()
	if not loaded["ok"]:
		push_warning("phase2_data.json 로드 실패: %s" % str(loaded["errors"]))
		return
	_p2 = P2.new()
	add_child(_p2)
	_p2.setup(loaded["data"], _audio)
	_p2.exit_requested.connect(close_phase2)
	_p2_active = true


func close_phase2() -> void:
	if _p2 != null:
		_p2.queue_free()
		_p2 = null
	_p2_active = false


## 2막 원정 화면(로비 → 시작 후보 → 준비 → 전투 → 보상 → 정산). 웹/데스크톱의 첫 화면이며,
## 저장 경로를 넘기면(테스트) 그 경로를 쓴다. 열려 있는 동안 1막 _process·입력은 멈춘다.
## start_at_title=true(비헤드리스 첫 진입)면 setup() 뒤에 타이틀 화면부터 보여 준다. 기본(false)·기존 2인자 호출은 로비.
func open_phase2_run(profile_path: String = "", run_path: String = "", start_at_title: bool = false) -> void:
	if _p2run_active:
		return
	var P2R = load("res://scripts/ui/phase2_run_board.gd")
	var V = load("res://scripts/core/phase2_data_validator.gd")
	var loaded: Dictionary = V.load_file()
	if not loaded["ok"]:
		push_warning("phase2_data.json 로드 실패: %s" % str(loaded["errors"]))
		return
	_p2run = P2R.new()
	_p2run.configure_paths(profile_path, run_path)
	add_child(_p2run)
	_p2run.setup(loaded["data"], _audio)
	_p2run.classic_requested.connect(close_phase2_run)
	_p2run.preview_requested.connect(open_phase2)
	_p2run_active = true
	if start_at_title:
		_p2run.show_title()


func close_phase2_run() -> void:
	if _p2 != null:
		close_phase2()
	if _p2run != null:
		_p2run.queue_free()
		_p2run = null
	_p2run_active = false


func _process(delta: float) -> void:
	if _p2_active or _p2run_active:
		return
	if _preview_dirty and _phase == "PREP":
		_preview_wait -= 1
		if _preview_wait <= 0:
			_preview_dirty = false
			_draw_preview_links()    # 레이아웃이 잡힌 뒤 한 번 더 그려 좌표를 맞춘다
	if _engine == null or _engine.finished or _paused or _phase != "BATTLE":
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
	_hit_seen = 0
	_shake_power = 0.0
	for ev in evs:
		var etype: String = str(ev.get("type", ""))
		match etype:
			"root":
				var tag: String = str(ev["tag"])
				var col: Color = TAG_COLORS.get(tag, Color.WHITE)
				_spawn_beam(str(ev["anchor_id"]), str(ev["target_id"]), col, 6.0)
				_spawn_float(DataLoader.tag_label(_data, tag), _unit_center(str(ev["anchor_id"])), col, 22, "event")
				_sfx("chain")
				_pulse_unit(str(ev["target_id"]), Color("#7ad7ff"))
				_append_log("%s · %s 시작 (%s → %s)" % [_time_text(int(ev["tick"])), DataLoader.tag_label(_data, tag), _unit_name(str(ev["anchor_id"])), _unit_name(str(ev["target_id"]))])
			"reaction":
				var in_tag: String = str(ev["input_tag"])
				var col2: Color = TAG_COLORS.get(in_tag, Color.WHITE)
				var actor_id: String = str(ev["actor_id"])
				_spawn_beam(str(ev["anchor_id"]), actor_id, col2, 7.0)
				_spawn_beam(actor_id, str(ev["target_id"]), col2, 10.0)
				_pulse_unit(str(ev["target_id"]), Color("#7ad7ff"))
				var pers: Dictionary = _engine.personalities_by_id.get(str(ev["personality_id"]), {})
				var out_tag: String = str(ev.get("output_tag", ""))
				var out_icon: String = str(_data["tags"].get(out_tag, {}).get("icon", ""))
				_spawn_float("%s %s" % [str(pers.get("name", "")), out_icon], _unit_center(actor_id), col2, 24, "event")
				_sfx("chain")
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
				_sfx(_attack_sfx_for(u))
			"basic_cast":
				_sfx(_attack_sfx_for(_engine.get_unit(str(ev["actor_id"]))))
				_flash_unit(str(ev["actor_id"]), Color("#dfe7ff"))
				_play_attack_motion(str(ev["actor_id"]), str(ev["target_id"]))
			"enemy_basic_cast":
				_sfx("sword")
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
				var fsize: int = 22
				if is_enemy_target:
					if cat == "reaction":
						fcolor = Color("#ff9f6e")
						fsize = 30
					elif cat == "skill":
						fcolor = Color("#ffe08a")
						fsize = 28
					elif cat == "trait":
						fcolor = Color("#ffd98a")
						fsize = 24
					else:
						fcolor = Color("#f2f6ff")
						fsize = 22
				else:
					fcolor = Color("#ff7b7b")
					fsize = 28 if cat == "special" or cat == "hazard" else 22
				_spawn_float("-%d" % nominal, _unit_center(tid), fcolor, fsize, "damage")
				if absorb > 0:
					_spawn_float("🛡️ 흡수 %d" % absorb, _unit_center(tid), Color("#7ad7ff"), 18, "buff")
					_sfx("shield")
				if int(ev.get("reduced_by", 0)) > 0:
					_spawn_float("%s -%d" % [str(_data.get("labels", {}).get("solo_states", {}).get("frenzy", {}).get("icon", "")), int(ev["reduced_by"])], _unit_center(tid), SOLO_COLORS["frenzy"], 18, "buff")
				changed[tid] = true
				if loss > 0:
					_play_hit_motion(tid)
					_hit_seen += 1
					_shake_power = maxf(_shake_power, SHAKE_PX_HEAVY if (cat == "reaction" or cat == "skill" or cat == "special" or cat == "hazard") else SHAKE_PX_LIGHT)
			"shield":
				var sid: String = str(ev["target_id"])
				_spawn_float("🛡️ +%d" % int(ev["amount"]), _unit_center(sid), Color("#7ad7ff"), 24, "buff")
				_sfx("shield")
				_append_log("%s · 🛡️ 보호막 %d → %s" % [_time_text(int(ev["tick"])), int(ev["amount"]), _unit_name(sid)])
				changed[sid] = true
			"shield_kept":
				changed[str(ev["target_id"])] = true
			"buff":
				var bid: String = str(ev["target_id"])
				_spawn_float("⬆ +%d" % int(ev["amount"]), _unit_center(bid), Color("#ffe08a"), 24, "buff")
				_append_log("%s · ⬆ 다음 기본 공격 +%d → %s" % [_time_text(int(ev["tick"])), int(ev["amount"]), _unit_name(bid)])
				changed[bid] = true
			"trait":
				_consume_trait(ev, changed)
			"solo_state":
				_consume_solo_state(ev, changed)
			"warning":
				_consume_warning(ev, changed)
			"impact":
				_sfx("magic" if str(ev.get("kind", "")) == "hazard" else "sword")
				if str(ev.get("kind", "")) == "hazard":
					_append_log("%s · ❄️ 서리 충격 %d" % [_time_text(int(ev["tick"])), int(ev["damage"])])
				else:
					_append_log("%s · ⚠️ 특수 공격 적중 %d" % [_time_text(int(ev["tick"])), int(ev["damage"])])
			"delay":
				_append_log("%s · ❄️ %s 다음 기본 공격 %s 지연" % [_time_text(int(ev["tick"])), _unit_name(str(ev["unit_id"])), ("1초" if bool(ev["is_origin"]) else "2초")])
			"ko":
				var kid: String = str(ev["unit_id"])
				_spawn_float("KO!", _unit_center(kid), Color("#ff8a8a"), 36, "event")
				_append_log("%s · KO — %s" % [_time_text(int(ev["tick"])), _unit_name(kid)])
				changed[kid] = true
			"result":
				_consume_result(ev)
	# 타일 갱신
	for uid in changed.keys():
		_refresh_unit_view(str(uid))
	# 이번 틱에 HP 가 실제로 깎인 적중이 있었다면 짧은 흔들림 + 번쩍임 (틱당 한 번)
	if _hit_seen > 0:
		_hit_juice(_shake_power)


## 혼자 단련 특성이 터진 순간: 아이콘+이름으로 병기(색만 쓰지 않는다).
func _consume_trait(ev: Dictionary, changed: Dictionary) -> void:
	var tr: Dictionary = _engine.traits_by_id.get(str(ev.get("trait_id", "")), {})
	var uid: String = str(ev["unit_id"])
	_spawn_float("%s %s" % [str(tr.get("icon", "")), str(tr.get("name", ""))], _unit_center(uid), Color("#ffd166"), 20, "event")
	var kind: String = str(tr.get("kind", ""))
	if kind == "on_kill_shield" or kind == "on_hurt_shield":
		_append_log("%s · %s %s — %s 보호막 %d" % [_time_text(int(ev["tick"])), str(tr.get("icon", "")), str(tr.get("name", "")), _unit_name(uid), int(ev["amount"])])
	changed[uid] = true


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
	_spawn_float("%s %s!" % [str(info.get("icon", "")), str(info.get("name", key))], _unit_center(uid), col, 22, "event")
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
		_banner_label.text = "❄️ 서리 경고 — %d번째 가로줄 (%s) · 1초 뒤 %d 피해" % [col_num, names_text, int(ev["damage"])]
		for tid in targets:
			_spawn_float("❄️ 경고", _unit_center(str(tid)), Color("#a8c8ff"), 20, "event")
		_append_log("%s · ❄️ 서리 경고 — %d번째 가로줄 (%s)" % [_time_text(t), col_num, names_text])
	else:
		_banner_label.text = "⚠️ %s 예고 — %s · 1초 뒤 %d 피해" % [str(ev.get("special_name", "")), names_text, int(ev["damage"])]
		for tid in targets:
			_spawn_float("🎯 노출 예고", _unit_center(str(tid)), Color("#ffd166"), 20, "event")
		_append_log("%s · ⚠️ %s 예고 → %s" % [_time_text(t), str(ev.get("special_name", "")), names_text])


## 공격 효과음: 무기 종류(검 S / 활 B / 지팡이 T) 로 고른다. 규칙이 아니라 소리 연결표일 뿐이다.
func _attack_sfx_for(unit: Dictionary) -> String:
	match str(unit.get("weapon_id", "")):
		"B":
			return "bow"
		"T":
			return "magic"
	return "sword"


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
	_banner_label.text = stats      # 로그 패널을 열지 않아도 결과가 보이게 상단 한 줄에도 표시
	_sfx("win" if res == "WIN" else "lose")
	_result_label.add_theme_color_override("font_color", Color("#ffd166") if res == "WIN" else Color("#ff9a9a"))
	if not _quick_demo:
		var ph: String = _exp.report_result(res)
		_phase = ph
		match ph:
			"REWARD":
				_next_button.text = "★ 보상 고르기"
			"VICTORY":
				_next_button.text = "★ 원정 결과 보기"
			_:
				_next_button.text = "💀 원정 결과 보기"
		_next_button.visible = true
		_append_log("%s %.1f초" % [head, t_sec])
		return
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
# 원정 루프: 준비(PREP) · 자리 이동 · 연쇄 예상선 · 보상 선택
# ============================================================

func _exp_labels() -> Dictionary:
	return _data.get("labels", {}).get("expedition", {})


## 새 원정: 시드는 데이터(expedition.start_seed + new_run_seed_step × 원정 번호). 게임을 열면 곧바로 준비 단계.
func _begin_new_expedition() -> void:
	var cfg: Dictionary = _data.get("expedition", {})
	_quick_demo = false
	_demo_mode = 0
	_update_demo_button()
	_exp.new_run(int(cfg.get("start_seed", 42)) + _run_no * int(cfg.get("new_run_seed_step", 101)))
	_enter_prep()


func _enter_prep() -> void:
	_quick_demo = false
	_phase = "PREP"
	_stage_idx = _exp.stage_idx
	_hero_loadout = _exp.party
	_selected_slot = ""
	_acc = 0.0
	_paused = false
	_last_result = ""
	_log_lines = []
	_result_label.text = ""
	_next_button.visible = false
	_clear_beam_layer()
	_close_overlay()
	_refresh_prep()
	_append_log("▶ 준비 단계 — 전투 %d (자리·무기를 정하고 '전투 시작')" % _stage_idx)


## 준비 화면 갱신: 현재 배치로 전투 직전 상태의 엔진을 만들어 보드·예상선을 다시 그린다(틱은 진행하지 않음).
func _refresh_prep() -> void:
	var seed: int = _exp.combat_seed()
	_engine = CombatEngine.new()
	_engine.setup(_data, _exp.stage_idx, seed, _exp.hero_defs(), true)
	_update_stage_labels()
	_banner_label.text = _stage_banner_text()
	_rebuild_boards()
	_rebuild_weapon_panel()
	_update_mode_ui()
	_update_timer()
	_start_button.visible = _phase == "PREP"
	_ally_title.text = ALLY_HINT
	_ally_title.tooltip_text = str(_exp_labels().get("prep_help", ""))
	_draw_preview_links()
	_preview_dirty = _phase == "PREP"
	_preview_wait = 2


func _on_start_pressed() -> void:
	if _phase != "PREP" or _exp == null:
		return
	_sfx("click")
	if _exp.begin_battle():
		_start_stage(_exp.stage_idx)


## 칸(대원/빈칸)을 눌렀을 때: 마우스 클릭과 터치(마우스로 변환됨) 모두 여기로 들어온다.
func _on_cell_input(event: InputEvent, slot: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_cell_pressed(slot)


## 선택 → 이동/맞교환. 같은 칸을 다시 누르면 선택 취소. 규칙(이동·맞교환)은 expedition.gd.
func _on_cell_pressed(slot: String) -> void:
	if _quick_demo or _phase != "PREP" or _exp == null:
		return
	if _selected_slot == "":
		if _exp.hero_index_at(slot) >= 0:
			_selected_slot = slot
			_sfx("click")
			_apply_selection()
		return
	if slot == _selected_slot:
		_selected_slot = ""
		_sfx("click")
		_apply_selection()
		return
	var kind: String = _exp.move_hero(_selected_slot, slot)
	_selected_slot = ""
	if kind != "none":
		_sfx("click")      # 자리 이동 · 맞교환
		_refresh_prep()
		_append_log("자리 %s — 연쇄 예상선이 바뀌었어요" % ("이동" if kind == "move" else "맞교환"))
	else:
		_apply_selection()


func _apply_selection() -> void:
	var sel_name: String = ""
	for slot in _ally_cells.keys():
		var cell = _ally_cells[slot]
		if cell is UnitView:
			(cell as UnitView).set_selected(str(slot) == _selected_slot, str(_exp_labels().get("selected", "선택됨")))
			if str(slot) == _selected_slot:
				sel_name = _unit_name((cell as UnitView).unit_id)
		elif cell is Panel:
			# 빈 칸은 평소엔 거의 투명, 대원을 고른 동안에만 "여기로 옮길 수 있어요" 강조
			_style_placeholder(cell as Panel, _phase == "PREP" and not _quick_demo and _selected_slot != "")
	_rebuild_weapon_panel()
	if _phase == "PREP" and _banner_label != null:
		if _selected_slot != "":
			_banner_label.text = str(_exp_labels().get("move_hint", "%s")) % sel_name
		else:
			_banner_label.text = _preview_summary_text()


func _clear_preview_layer() -> void:
	if _preview_layer == null:
		return
	for c in _preview_layer.get_children():
		_preview_layer.remove_child(c)
		c.queue_free()


## 엔진이 알려 주는 정적 연결(preview_links)을 Line2D 로 그린다. 규칙 계산은 엔진.
func _draw_preview_links() -> void:
	_clear_preview_layer()
	if _engine == null or _phase != "PREP":
		return
	var links: Array = _engine.preview_links()
	for lk in links:
		_add_preview_line(str(lk["from_id"]), str(lk["to_id"]), str(lk["tag"]), str(lk["source"]) == "skill")
	if _selected_slot == "" and _banner_label != null:
		_banner_label.text = _preview_summary_text()


func _preview_summary_text() -> String:
	var L: Dictionary = _exp_labels()
	var links: Array = _engine.preview_links() if _engine != null else []
	if links.is_empty():
		return str(L.get("links_none", ""))
	var parts: Array = []
	for lk in links:
		if parts.size() >= 3:
			break
		var f: String = _unit_name(str(lk["from_id"]))
		var t: String = _unit_name(str(lk["to_id"]))
		parts.append("%s → %s %s" % [f, t, str(_data["tags"].get(str(lk["tag"]), {}).get("icon", ""))])
	return "%s · %s" % [str(L.get("links_head", "%d")) % links.size(), " / ".join(parts)]


func _add_preview_line(from_id: String, to_id: String, tag: String, is_skill: bool) -> void:
	var a: Vector2 = _unit_center(from_id)
	var b: Vector2 = _unit_center(to_id)
	var col: Color = TAG_COLORS.get(tag, Color.WHITE)
	col.a = 0.85
	var line := Line2D.new()
	line.width = 4.0 if is_skill else 7.0
	line.default_color = col
	line.antialiased = true
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	var mid: Vector2
	if from_id == to_id:
		line.points = PackedVector2Array([a + Vector2(-34, -20), a + Vector2(-20, -70), a + Vector2(0, -84), a + Vector2(20, -70), a + Vector2(34, -20)])
		mid = a + Vector2(0, -84)
	else:
		# 서로 반대 방향 연결이 겹치지 않도록 진행 방향의 오른쪽으로 살짝 비켜 그린다
		var dir: Vector2 = (b - a).normalized() if (b - a).length() > 0.01 else Vector2(1, 0)
		var off: Vector2 = Vector2(-dir.y, dir.x) * 7.0
		line.points = PackedVector2Array([a + off, b + off])
		mid = (a + b) * 0.5 + off
	line.z_index = 1
	_preview_layer.add_child(line)
	var icon := _make_label(str(_data["tags"].get(tag, {}).get("icon", "")), 22, col)
	icon.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	icon.add_theme_constant_override("outline_size", 6)
	icon.position = mid - Vector2(12, 16)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.z_index = 2
	_preview_layer.add_child(icon)


# ---- 보상 / 결과 오버레이 ----

func _close_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		remove_child(_overlay)
		_overlay.queue_free()
	_overlay = null


## 화면 가운데에 패널을 띄우고 내용 VBox 를 돌려준다. 뒤 화면은 누를 수 없게 막는다.
func _open_overlay(width: float) -> VBoxContainer:
	_close_overlay()
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.z_index = 80
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.09, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(cc)
	var panel := _make_panel()
	panel.custom_minimum_size = Vector2(width, 0)
	cc.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	return box


func _overlay_button(text: String, enabled: bool, cb: Callable, min_h: float = 52.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 13)
	b.disabled = not enabled
	b.pressed.connect(cb)
	b.pressed.connect(_sfx.bind("click"))
	return b


## 영입 카드 버튼에 작은 도트 스프라이트(48~64px, 비율 유지, nearest)를 왼쪽에 붙인다.
func _set_button_sprite(b: Button, path: String) -> void:
	var tex: Texture2D = UnitView.load_sprite(path)
	if tex == null:
		return
	b.icon = tex
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_constant_override("icon_max_width", 56)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _weapon_standard_for_text(weapon_id: String) -> String:
	var names: Array = []
	for cid in _data.get("standard_weapon", {}).keys():
		if str(_data["standard_weapon"][cid]) == weapon_id:
			names.append(str(_engine.classes_by_id.get(str(cid), {}).get("name", cid)))
	return "%s 정석 · 나머지가 끼면 변칙" % "/".join(names)


func _show_reward_overlay() -> void:
	if _exp == null or _exp.phase != "REWARD":
		return
	var L: Dictionary = _exp_labels()
	var box := _open_overlay(860.0)
	box.add_child(_make_label(str(L.get("reward_title", "%d")) % _exp.stage_idx, 20, Color("#ffd166")))

	# ① 무기 전리품
	box.add_child(_make_label(str(L.get("loot_title", "")), 14, Color("#f2f6ff")))
	var loot_row := HBoxContainer.new()
	loot_row.add_theme_constant_override("separation", 8)
	box.add_child(loot_row)
	var can_loot: bool = not _exp.loot_resolved
	for wid in _exp.offers.get("loot", []):
		var w: Dictionary = _engine.weapons_by_id.get(str(wid), {})
		var txt: String = "%s %s\n%s" % [str(w.get("icon", "")), str(w.get("full_name", wid)), _weapon_standard_for_text(str(wid))]
		var lb := _overlay_button(txt, can_loot, _on_loot_pressed.bind(str(wid)))
		lb.name = "Loot_" + str(wid)
		loot_row.add_child(lb)
	var skip := _overlay_button(str(L.get("loot_skip", "")), can_loot, _on_skip_loot_pressed)
	skip.name = "LootSkip"
	loot_row.add_child(skip)

	# ② 동료 영입 vs 혼자 단련
	box.add_child(HSeparator.new())
	box.add_child(_make_label(str(L.get("growth_title", "")), 14, Color("#f2f6ff")))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	box.add_child(cols)
	var can_grow: bool = not _exp.growth_done
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	left.add_child(_make_label(str(L.get("recruit_title", "")), 13, Color("#a1f0c9")))
	if _exp.offers.get("recruits", []).is_empty():
		left.add_child(_make_label(str(L.get("party_full", "")), 12, Color("#9fb3d9")))
	for cid in _exp.offers.get("recruits", []):
		var card: Dictionary = _exp.cards_by_id.get(str(cid), {})
		var cls: Dictionary = _engine.classes_by_id.get(str(card.get("class_id", "")), {})
		var pers: Dictionary = _engine.personalities_by_id.get(str(card.get("personality_id", "")), {})
		var ctext: String = "%s · %s · %s\n%s → %s" % [str(card.get("name", cid)), str(cls.get("name", "")), str(pers.get("name", "")), str(pers.get("input_ko", "")), str(pers.get("output_ko", ""))]
		var rb := _overlay_button(ctext, can_grow and _exp.can_recruit(), _on_recruit_pressed.bind(str(cid)))
		rb.name = "Recruit_" + str(cid)
		_set_button_sprite(rb, UnitView.sprite_path_for(false, str(card.get("class_id", "")), str(card.get("personality_id", "")), ""))
		left.add_child(rb)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	right.add_child(_make_label(str(L.get("train_title", "")), 13, Color("#ffb347")))
	for tid in _exp.offers.get("traits", []):
		var tr: Dictionary = _exp.traits_by_id.get(str(tid), {})
		var ttext: String = "%s %s\n%s" % [str(tr.get("icon", "")), str(tr.get("name", tid)), str(tr.get("desc", ""))]
		var tb := _overlay_button(ttext, can_grow, _on_train_pressed.bind(str(tid)))
		tb.name = "Train_" + str(tid)
		right.add_child(tb)
	right.add_child(_make_label(str(L.get("leader_note", "")), 10, Color("#9fb3d9")))

	# 안내 + 다음
	box.add_child(HSeparator.new())
	var notes: Array = []
	if _exp.loot_resolved:
		notes.append(str(L.get("loot_taken", "%s")) % _stash_text() if _exp.stash.size() > 0 and _loot_taken_this_stage() else str(L.get("loot_skipped", "")))
	if _exp.growth_done:
		notes.append("✓ %s" % _exp.growth_note)
	else:
		notes.append(str(L.get("need_growth", "")))
	box.add_child(_make_label("  ·  ".join(notes), 12, Color("#c6d4f0")))
	var nxt := _overlay_button(str(L.get("next_prep", "")), _exp.can_advance(), _on_advance_pressed, 46.0)
	nxt.name = "Advance"
	box.add_child(nxt)


func _stash_text() -> String:
	var names: Array = []
	for w in _exp.stash:
		names.append(str(_engine.weapons_by_id.get(str(w), {}).get("full_name", w)))
	return ", ".join(names)


var _loot_taken_stage: int = -1


func _loot_taken_this_stage() -> bool:
	return _loot_taken_stage == _exp.stage_idx


func _on_loot_pressed(weapon_id: String) -> void:
	if _exp.take_loot(weapon_id):
		_loot_taken_stage = _exp.stage_idx
		_show_reward_overlay()


func _on_skip_loot_pressed() -> void:
	if _exp.skip_loot():
		_show_reward_overlay()


func _on_recruit_pressed(card_id: String) -> void:
	if _exp.recruit(card_id):
		_show_reward_overlay()


func _on_train_pressed(trait_id: String) -> void:
	if _exp.train(trait_id):
		_show_reward_overlay()


func _on_advance_pressed() -> void:
	if _exp.advance():
		_enter_prep()


func _show_end_overlay() -> void:
	if _exp == null or (_exp.phase != "VICTORY" and _exp.phase != "DEFEAT"):
		return
	var L: Dictionary = _exp_labels()
	var sm: Dictionary = _exp.summary()
	var won: bool = _exp.phase == "VICTORY"
	var box := _open_overlay(700.0)
	box.add_child(_make_label(str(L.get("victory_title" if won else "defeat_title", "")), 22, Color("#ffd166") if won else Color("#ff9a9a")))
	box.add_child(_make_label("돌파한 전투: %d / %d" % [int(sm["stages_cleared"]), int(sm["final_stage"])], 15, Color("#f2f6ff")))
	if not won:
		box.add_child(_make_label("쓰러진 곳: 전투 %d" % int(sm["stage_idx"]), 13, Color("#c6d4f0")))
	for m in sm["members"]:
		var cname: String = str(_engine.classes_by_id.get(str(m["class_id"]), {}).get("name", ""))
		var wname: String = str(_engine.weapons_by_id.get(str(m["weapon_id"]), {}).get("name", ""))
		var kind: String = _engine.weapon_kind_label_for(str(m["class_id"]), str(m["weapon_id"]))
		var tline: String = ", ".join(m["traits"]) if not (m["traits"] as Array).is_empty() else "없음"
		var line := "· %s (%s) · %s · %s %s · 특수 능력: %s" % [str(m["name"]), cname, DataLoader.rank_label(_data, int(m["rank"])), kind, wname, tline]
		var ml := _make_label(line, 12, Color("#c6d4f0"))
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(ml)
	box.add_child(HSeparator.new())
	var nb := _overlay_button(str(L.get("new_run", "새 원정 시작")), true, _on_new_run_pressed, 52.0)
	nb.name = "NewRun"
	box.add_child(nb)


func _on_new_run_pressed() -> void:
	_sfx("click")
	_run_no += 1
	_begin_new_expedition()


# ---- 원정 ↔ 빠른 데모 전환 ----

func _on_mode_button() -> void:
	_sfx("click")
	if _quick_demo:
		_resume_expedition()
	else:
		_enter_quick_demo()


## 빠른 데모(예전 방식): 기본 파티 · 1전투부터 자동 시작. 원정 상태(_exp)는 그대로 보존된다.
func _enter_quick_demo() -> void:
	_stage_idx = 1
	_set_demo_mode(0)


func _resume_expedition() -> void:
	_quick_demo = false
	_demo_mode = 0
	_update_demo_button()
	if _exp.phase == "BATTLE":
		_exp.phase = "PREP"      # 전투 도중 떠났다면 같은 전투의 준비 단계부터
	_phase = _exp.phase
	if _phase == "PREP":
		_enter_prep()
		return
	_stage_idx = _exp.stage_idx
	_hero_loadout = _exp.party
	_clear_beam_layer()
	_refresh_prep()
	_next_button.visible = true
	_next_button.text = "★ 보상 고르기" if _phase == "REWARD" else "★ 원정 결과 보기"
	_on_next_pressed()


func _update_mode_ui() -> void:
	if _mode_button == null:
		return
	var L: Dictionary = _exp_labels()
	_mode_button.text = str(L.get("to_expedition", "")) if _quick_demo else str(L.get("to_quick", ""))
	if _demo_box != null:
		_demo_box.visible = _quick_demo
	if _restart_button != null:
		_restart_button.text = "처음부터" if _quick_demo else str(L.get("new_run", "새 원정"))
	if _start_button != null and _quick_demo:
		_start_button.visible = false


# ============================================================
# 연출 도우미
# ============================================================

func _time_text(tick: int) -> String:
	return "%.2f초" % (float(tick) / 20.0)


func _trait_icons(unit: Dictionary) -> String:
	if _engine == null or bool(unit.get("is_enemy", false)):
		return ""
	var icons: String = ""
	for tr in _engine.traits_of(unit):
		icons += str(tr.get("icon", ""))
	return (" " + icons) if icons != "" else ""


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


func _pulse_unit(uid: String, color: Color) -> void:
	var view: UnitView = _unit_views.get(uid)
	if view != null and is_instance_valid(view):
		view.pulse_border(color)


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
	# 가로 전장: 아군은 오른쪽(+x), 적은 왼쪽(-x)으로 돌진 (엔진 이벤트의 actor/target 만 사용)
	var dir: Vector2 = UnitView.attack_direction(view.is_enemy, view.get_global_rect().get_center(), target_view.get_global_rect().get_center())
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


## Line2D 연쇄 빔 (같은 자리면 작은 아치). 굵은 본선 + 옅은 바깥 빛으로 큼직하고 선명하게.
func _spawn_beam(from_id: String, to_id: String, color: Color, width: float) -> void:
	if _beam_layer == null:
		return
	var a: Vector2 = _unit_center(from_id)
	var b: Vector2 = _unit_center(to_id)
	if a == Vector2.ZERO and b == Vector2.ZERO:
		return
	var pts: PackedVector2Array
	if from_id == to_id:
		# 자기 반응: 머리 위로 작은 아치
		pts = PackedVector2Array([
			a + Vector2(-34, -20), a + Vector2(-20, -70), a + Vector2(0, -84),
			a + Vector2(20, -70), a + Vector2(34, -20)
		])
	else:
		pts = PackedVector2Array([a, b])
	var line := Line2D.new()
	line.width = width
	line.default_color = color
	line.antialiased = true
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.points = pts
	line.z_index = 5
	_beam_layer.add_child(line)
	var glow := Line2D.new()
	glow.width = width * 2.4
	glow.default_color = Color(color.r, color.g, color.b, 0.28)
	glow.joint_mode = Line2D.LINE_JOINT_ROUND
	glow.begin_cap_mode = Line2D.LINE_CAP_ROUND
	glow.end_cap_mode = Line2D.LINE_CAP_ROUND
	glow.points = pts
	glow.z_index = -1
	line.add_child(glow)
	line.modulate = Color(1, 1, 1, 1)
	var tw := line.create_tween()
	tw.tween_interval(0.12)
	tw.tween_property(line, "modulate:a", 0.0, 0.40)
	tw.tween_callback(func():
		if is_instance_valid(line):
			line.queue_free()
	)


## 떠오르는 라벨 (두꺼운 외곽선). 종류별 레인(FLOAT_LANES)에서 시작하고, 같은 레인에 연달아 뜨면
## 10px 씩 비켜 쌓는다(3칸 순환). 텍스트 크기에 맞춰 라벨 상자를 줄여 서로 덜 겹친다.
func _spawn_float(text: String, world_pos: Vector2, color: Color, font_size: int = 22, lane: String = "event") -> Label:
	if _beam_layer == null:
		return null
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	lbl.add_theme_constant_override("outline_size", 8)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var seq: int = int(_float_seq.get(lane, 0))
	_float_seq[lane] = seq + 1
	var k: int = seq % FLOAT_STAGGER_STEPS
	# 순번 0,1,2 → 왼쪽 아래 / 오른쪽 가운데 / 왼쪽 위 로 번갈아 비껴 겹침을 줄인다 (각 10px)
	var stagger := Vector2(-FLOAT_STAGGER_PX if k % 2 == 0 else FLOAT_STAGGER_PX, -float(k) * FLOAT_STAGGER_PX)
	var box: Vector2 = lbl.get_minimum_size()
	lbl.size = box
	var p: Vector2 = world_pos + (FLOAT_LANES.get(lane, FLOAT_LANES["event"]) as Vector2) + stagger - box * 0.5
	lbl.position = p
	lbl.z_index = 20
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.set_meta("lane", lane)
	lbl.set_meta("center", world_pos + (FLOAT_LANES.get(lane, FLOAT_LANES["event"]) as Vector2) + stagger)
	_beam_layer.add_child(lbl)
	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position", p + Vector2(0, -FLOAT_RISE_PX), 0.85).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75).set_delay(0.30)
	tw.set_parallel(false)
	tw.tween_callback(func():
		if is_instance_valid(lbl):
			lbl.queue_free()
	)
	return lbl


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
