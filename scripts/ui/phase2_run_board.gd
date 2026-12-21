extends Control
## 《오프클래스》 Phase 2 원정 화면 — 로비(영구 성장) → 시작 후보 → 준비 → 전투 재생 → 보상(교체/흡수 · 영입/단련) → 정산.
##
## 규칙은 전부 core(phase2_run / phase2_preview / phase2_synergy / phase2_combat_runner)에서 읽고, 여기서는 그리기만 한다.
## 문구·수치는 phase2_data.json(ui_text · meta · labels)에서 읽는다. 1280×720, gl_compatibility, 흔들림·번쩍임 없음.
## 번들 폰트에 없는 기호는 쓰지 않는다(빨간 X 는 글자 `X`, 아이콘은 ★ ◆ ▲ ♪ ❖ ☀ ✓ ▶ 정도).
##
## 테스트 훅: screen · profile · run · selected_id · cells · views · *_buttons · find_button(text) · all_texts()

const UnitView = preload("res://scripts/ui/unit_view.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")

signal classic_requested      # `1막 클래식` — 오버레이를 닫고 기존 1막 화면으로
signal preview_requested      # `2막 체험` — 샘플 6인 미리보기 오버레이 열기

const DEFAULT_PROFILE_PATH := "user://oddbeat_p2_profile.json"
const DEFAULT_RUN_PATH := "user://oddbeat_p2_run.json"
const TILE := Vector2(192, 178)
const ROW_STEP := 70.0              # PR7: 벨트스크롤 3줄 간격(발바닥 Y 차). 겹치는 줄은 Y-Sort 로 앞줄이 앞에 선다.
const ALLY_X0 := 123.0
const FRONT_DX := 200.0
const ENEMY_X0 := 765.0
## PR7: 던파식 바닥 띠 — 서리 고개·잿불 숲 배경 모두에서 돌바닥/지면이 보이는 화면 하단 [452, 638) 안에 3줄 발바닥을 내려 앉힌다.
## (638 은 하단 바 윗선. 발바닥 y = 필드 타일 y + UnitView.P2_FOOT_Y(168).)
const GROUND_BAND_TOP := 452.0
const GROUND_BAND_BOTTOM := 638.0
const FOOT_Y0 := 462.0              # 맨 뒷줄(1번 칸) 발바닥 월드 y — 띠 시작 452 보다 10px 아래
const FIELD_Y0 := 294.0             # = FOOT_Y0(462) - UnitView.P2_FOOT_Y(168). 타일(UnitView) top-left y
const YSORT_Z_BASE := 10            # PR7: 유닛 z_index 밴드(10..) — _line_layer(40)·_fx_layer(50) 아래
const YSORT_LIFT_Z := 39            # 돌진하는 타일 잠깐 맨 앞(같은 유닛 레이어 안) → 0.25초 뒤 Y-Sort z 복원
const WARN_PILL_DY := -24.0         # (PR8-b 대청소: 평소에는 경고 pill 을 그리지 않는다 — 상수만 유지)
## PR8-b UI 대청소: 평소 전투·준비 화면에는 스프라이트 + 발밑 그림자 + 얇은 HP 바만. 이름표·배지·경고 pill·상태 문구·연쇄 화살표·상극 X 를 그리지 않는다.
## 클릭한 대원은 상단 오른쪽 고정 정보 카드 1칸(소질·성향·직업·[무기][장신구]·숙련·전직 조건 힌트)에 보여 준다.
const CLEAN_FIELD := true
const CARD_POS := Vector2(640, 82)
const CARD_SIZE := Vector2(628, 200)
const ROSTER_CHIP_X0 := 12.0
const ROSTER_CHIP_Y0 := 84.0
const ROSTER_CHIP_W := 196.0
const ROSTER_CHIP_H := 34.0
const ROSTER_CHIP_DX := 202.0
const ROSTER_CHIP_DY := 38.0
const ROSTER_CHIP_COLS := 3
const FX_FLOAT_W := 280.0             # PR8-b: 떠오르는 1줄 팝업 폭 — 긴 한글 문구(`방벽의 마력 각인!`)도 줄바꿈 없이
const CLASS_POPUP_POS := Vector2(400, 246)
const CLASS_POPUP_SIZE := Vector2(480, 150)
## PR8-a: 같은 열에 3명 이상 몰릴 때 겹침 완화 — 줄별 가로 엇갈림(앞열 중간이 오른쪽) · 스프라이트 축소 · 가운데 줄 이름/HP 바 오른쪽 정렬
const CROWD_MIN_UNITS := 3
const CROWD_ZOOM := 0.86
const CROWD_F_DX := [-32.0, 20.0, -32.0]
const CROWD_B_DX := [32.0, -20.0, 32.0]
## PR7: 연쇄 화살표·상극 X 마커 — 겹친 줄에서도 유닛 UI(이름·HP 바·상태 문구·배지)와 겹치지 않게 크기·자리를 조정
const EDGE_RED_BAR_HALF := 20.0
const EDGE_RED_X_HALF := 10.0
const EDGE_RED_W := 4.0
const EDGE_GREEN_HALF := 18.0
const EDGE_GREEN_HEAD := 7.0
const EDGE_GREEN_W := 3.5
const EDGE_GREEN_OFF := 5.0
const EDGE_V_X := 135.0             # 세로 간선 마커 x = 아래쪽 타일 x + 135 (이름·HP 바 끝 114 와 배지 시작 156 사이 통로)
const EDGE_V_DY := -8.0             # 세로 간선 마커 y = 두 타일 중심 중간 − 8 (앞줄 상태 문구 밴드를 비킨다)
const EDGE_H_DY := [44.0, 34.0, 31.0]   # 가로 간선 마커 y = 그 줄 타일 top + 값 (줄마다 유닛 UI 밴드 사이 빈 줄)
const GREEN := Color("#4be38a")
const RED := Color("#ff5a5a")
const YELLOW := Color("#ffd24a")
const INK := Color("#e6eeff")
const DIM_INK := Color("#9fb3d9")
const GOLD := Color("#ffd166")
const ENEMY_SPRITE := {"frost_wolf": "wolf", "frost_hunter": "hunter", "pass_guard": "guard", "ice_king": "boss"}
## 적 중 원거리 공격(연출 전용 매핑 — 판정·데이터와 무관). 나머지 적은 근접.
const ENEMY_RANGED := {"frost_hunter": "bow", "ice_king": "staff"}
## PR4b 0원 코드 이펙트 상한/길이(Tween · Line2D · Polygon2D 만, 셰이더·고밀도 파티클 없음)
const HITSTOP_SEC := 0.05          # 근접 타격 순간 재생 정지(실시간 누적 _acc 에만 적용)
const HITSTOP_GAP_SEC := 0.25      # 연속 히트스톱 최소 간격(실시간)
const HITSTOP_FAST_SPEED := 4.0    # 이 배속 이상이면 히트스톱을 절반으로
const PROJECTILE_SEC := 0.16
const RANGED_RECOIL := 14.0         # 원거리 시전 반동(px)
const RANGED_TILT_DEG := 3.0
const FX_NODE_CAP := 48            # _fx_layer 동시 노드 상한(넘으면 장식 이펙트는 건너뜀)
const FX_HARD_CAP := 64            # 절대 상한(떠오르는 글자 포함) — 넘으면 가장 오래된 노드부터 정리
const PARTICLE_CAP := 8            # 화면 동시 파티클(작은 점) 상한
const HEAL_PARTICLES := 5
## PR6: 《다키스트 던전》식 타격감 — 깊은 돌진 + 잔상 · 강타 줌인/흔들림(Phase 2 전투 한정 예외, CLAUDE.md §12) · 칸 숨김
const MELEE_DASH_MIN := 60.0          # 근접 돌진 거리 하한/상한(px). 거리 = 타일 중심 간 거리 - TILE.x * MELEE_STOP_FRAC
const MELEE_DASH_MAX := 240.0
const MELEE_STOP_FRAC := 0.85
const AFTERIMAGE_ALPHA := 0.28        # 돌진 잔상(스프라이트 복사본) 알파 · 수명
const AFTERIMAGE_SEC := 0.2
const AFTERIMAGE_TINT := Color(0.72, 0.88, 1.0, 1.0)
const HEAVY_ZOOM_SCALE := 1.05        # 강타 순간 전장 레이어 미세 줌인(정확히 1.0 으로 복원)
const HEAVY_ZOOM_SEC := 0.18
const HEAVY_SHAKE_PX := 6.0           # 강타 화면 흔들림 진폭(px) · 시간 · 최소 간격(실시간)
const STRONG_SHAKE_PX := 9.0          # PR9-a: 치명타·지팡이 충전 폭발은 더 강하게(0.18초·최소 간격 그대로)
const HEAVY_SHAKE_SEC := 0.18
const HEAVY_FX_GAP_SEC := 0.3
const HEAVY_HP_PCT := 20              # 대상 최대 HP 의 이 % 이상 한 방이면 강타(순수 연출 판정 · 규칙 아님)
const HEAVY_OUTCOMES := ["skill", "basic", "enemy_special", "enemy_basic"]   # 연쇄 반응·환경 피해는 제외
const FORGE_H := 70.0                 # 여관 `장비 강화` 칸 높이
const FORGE_BTN_H := 34.0
const FORGE_GAP := 6.0
const FX_MINT := Color("#7dffc4")
const FX_HEAL_GOLD := Color("#ffe9a0")
const FX_CHAIN := Color("#5dff9a")
## ── PR4b 게임 UI 테마(다크 판타지 + 금/청동). 기본 Button/Panel 회색 테마를 쓰지 않고 StyleBoxFlat 으로 통일한다.
const TH_BG_DEEP := Color("#0c1222")        # 짙은 남청(바·카드 바탕)
const TH_BTN := Color("#1c2438")
const TH_BTN_HOVER := Color("#2b3858")
const TH_BTN_PRESSED := Color("#0e1424")
const TH_BTN_OFF := Color("#232b3b")
const TH_BRONZE := Color("#a9783a")
const TH_GOLD_EDGE := Color("#e0b252")
const TH_GOLD_BRIGHT := Color("#ffe08a")
const TH_TEXT := Color("#f6ead0")           # 밝은 크림
const TH_TEXT_OFF := Color("#7d89a3")
const PANEL_FILL := Color(0.055, 0.075, 0.14, 0.94)
const PANEL_BORDER := Color("#a9783a")      # 청동(카드 기본 테두리)
const SOUND_X_BATTLE := 1018.0
const SOUND_X_OTHER := 870.0
## PR9-a: PVFX Foundry CC0 이펙트(assets/pvfx/CREDITS.md) — 히트 프레임 = 이펙트 프레임 동기로 같은 _consume 안에서 재생
const PVFX_DIR := "res://assets/pvfx/"
const PVFX_ASSET := {
	"hit-spark": "hit-spark/hit-spark.tres", "crit-hit": "crit-hit/crit-hit.tres",
	"counter-hit-burst": "counter-hit-burst/counter-hit-burst.tres", "magic-circle": "magic-circle/magic-circle.tres",
	"arcane-burst": "arcane-burst/arcane-burst.tres", "healing-circle": "healing-circle/healing-circle.tres",
	"aegis-ward": "aegis-ward/aegis-ward.tres"}
const PVFX_SCALE := {"hit-spark": 1.7, "crit-hit": 1.9, "counter-hit-burst": 1.9, "magic-circle": 2.2,
	"arcane-burst": 2.6, "healing-circle": 2.2, "aegis-ward": 2.2}
const PR9_POPUP_LANES := 4            # PR9-a: 같은 타일에 동시에 뜨는 팝업 최대 줄 수 · 줄 간격
const PR9_POPUP_LANE_DY := 30.0
const PR9_POPUP_BASE_DY := -40.0
const PR9_POPUP_RISE := 14.0
const PR9_CARD_OFFSET := Vector2(640, 82)   # 전투 중 클릭 정보 카드(준비 화면 고정 카드와 같은 자리)
const PR9_SWAP_POS := Vector2(360, 228)
const PR9_SWAP_SIZE := Vector2(560, 236)
const SWAP_TOGGLE_X := 692.0
const SWAP_TOGGLE_W := 170.0
## ── PR5 배경 · 타이틀 (연출 매핑 — 규칙 아님. 현재 지역은 코어 `region_id_for(run)` 에서 읽는다)
const BG_TITLE := "res://assets/bg/title_bg.png"
const BG_DEFAULT := "res://assets/bg/frost_pass_bg.png"        # 런 밖 화면(로비·시작 후보·정산) 기본
const REGION_BG := {"frost_pass": "res://assets/bg/frost_pass_bg.png", "ash_mine": "res://assets/bg/ember_forest_bg.png"}
const DIM_ALPHA := 0.62          # 기본 어둡게(글자·버튼이 읽히는 정도)
const DIM_ALPHA_TITLE := 0.10    # 타이틀은 일러스트가 그대로 보이게 아주 옅게
const SOUND_X_TITLE := 1176.0    # 타이틀: 우측 상단
const TITLE_LOGO_FONT := 88
const TITLE_LOGO_Y := 150.0
const TITLE_BTN_SIZE := Vector2(320, 64)
const TITLE_BTN_Y := 450.0
const RACE_COLOR := {"human": "#8fb4ff", "dwarf": "#d9a066", "goblin": "#8fd36a", "elf": "#c79cff"}

var d: Dictionary = {}
var rr                                   # RunRules
var pv                                   # Preview (rr.pv)
var ui: Dictionary = {}                  # ui_text
var profile: Dictionary = {}
var run = null                           # Dictionary | null
var profile_path: String = DEFAULT_PROFILE_PATH
var run_path: String = DEFAULT_RUN_PATH
var screen: String = ""                  # TITLE / LOBBY / DRAFT / PREP / BATTLE / RESULT / REWARD / SETTLE
var speed: float = 1.0
var message: String = ""                 # 화면 아래쪽 한 줄 안내(오류·확인)
var load_error: String = ""

# 시작 후보
var cand_selected: String = ""
var starter_weapon: String = ""
var cand_buttons: Dictionary = {}
var starter_buttons: Dictionary = {}
var confirm_button: Button
var cand_tips: Dictionary = {}           # PR8-c: cid -> {talent: Control, personality: Control} 호버 툴팁 영역
var draft_tip_panel: Panel = null        # PR8-c: 후보 카드 소질·성향 1줄 설명 툴팁
var draft_tip_label: Label = null
var guide_label: Label = null            # PR8-c: 준비 화면 안내 문구(초기 장신구 등)
var guide_text: String = ""
# 로비
var upgrade_cards: Dictionary = {}       # node id -> {panel, buy:Button, reason:Label, state:String}
var buy_buttons: Dictionary = {}         # 기존 6종 노드 id -> 구매 버튼
var node_buttons: Dictionary = {}        # 전체 11개 노드 id -> 구매 버튼
var node_lines: Array = []               # 노드 사이 연결선(Line2D)
var new_button: Button
var continue_button: Button
var abandon_button: Button
var abandon_yes_button: Button
var abandon_no_button: Button
var _abandon_panel: Control
var classic_button: Button
var preview_button: Button
var title_button: Button                 # 로비 `타이틀로`(LOBBY 에서만 보임)
var start_game_button: Button            # 타이틀 `게임 시작`
var title_logo: Label                    # 타이틀 로고 `오프클래스`
# 준비·전투
var selected_id: String = ""
var swap_source_id: String = ""            # PR8-a: 무기 맞바꾸기 모드의 원본 대원
var swap_button: Button
var acc_button: Button                     # PR8-b: 장신구 바꾸기 버튼
var acc_pick_for: String = ""              # PR8-b: 장신구 고르기 열린 대원
var acc_pick_buttons: Dictionary = {}      # accessory_id(""=없음) -> Button
var weapon_pick_for: String = ""           # PR8-b(검증 모드): 무기 바꾸기 열린 대원
var weapon_pick_buttons: Dictionary = {}   # weapon_id -> Button
var card_panel: Panel                      # PR8-b: 고정 정보 카드 1칸
var card_title: Label
var verify_button: Button                  # 타이틀 `검증 모드`
var verify_exit_button: Button             # 검증 모드에서 로비로 나가기
var boss_settle_button: Button             # 보스 격파 후 `정산하고 끝`
var boss_deeper_button: Button             # 보스 격파 후 `한 층 더`
var boss_lines: Array = []
var class_popup_labels: Array = []         # 전직 해금 팝업 라벨(테스트·스크린샷 확인용)
var class_popup_panel: Panel = null
var _verify_backup_run = null             # 검증 모드 들어가기 전 활성 런 복원용
var _popup_seq: int = 0                    # 연계 팝업 세로 엇갈림
var runner = null
var preview: Dictionary = {}
var cells: Dictionary = {}
var views: Dictionary = {}
var roster_buttons: Dictionary = {}
var edge_nodes: Array = []
var warn_nodes: Array = []
var badge_labels: Array = []
var bubble_labels: Dictionary = {}
var auto_button: Button
var start_button: Button
var result_button: Button
var played_events: int = 0
var seen_types: Dictionary = {}
var outcome: String = ""
var result_text: String = ""
# 보상
var loot_buttons: Dictionary = {}        # entity_id -> {replace: Button, absorb: Button}
var loot_texts: Dictionary = {}          # entity_id -> {replace: String, absorb: String}
var reroll_button: Button
var recruit_reroll_button: Button        # 영입 후보 리롤(전리품 리롤 reroll_button 과 별개)
var sell_button: Button
var coins_label: Label
var jackpot_labels: Dictionary = {}      # cand id -> Label(`잭팟!` / `솔로 잭팟`)
var jackpot_pulses: Dictionary = {}      # cand id -> {glow, tween} (잭팟 카드 펄스)
var _jackpot_sfx_key: String = ""
var jackpot_cards: Dictionary = {}       # cand id -> {jackpot:bool, solo_jackpot:bool}
var recruit_cost_labels: Dictionary = {}
var train_cost_labels: Dictionary = {}
var sell_price_label: Label
var recruit_buttons: Dictionary = {}     # cand id -> Button
var train_buttons: Dictionary = {}       # entity id -> Button
var last_claim: Dictionary = {}
var greedy_hint: Label
var loot_title_label: Label              # 전리품 부제(`전리품 — 누구에게 줄까요?`)
var loot_card: Panel                     # 전리품 카드(부제와 겹치지 않게 아래로)
var loot_preview_labels: Dictionary = {} # entity_id -> {replace: Label, absorb: Label} (겹침 검사용)
var party_cap_label: Label               # 준비 화면 `최대 인원 N명`
var snatch_label: Label
var empath_pill: Label
var party_full_label: Label
# 정산
var lobby_button: Button
var settle_lines: Array = []

var _audio: Node = null
var _acc: float = 0.0
var _tick_len: float = 0.05
var _bg: TextureRect
var _dim: ColorRect
var _bar_panel: Panel
var _bar_style: StyleBox
var _content: Control
var _field: Control
var _line_layer: Control
var _fx_layer: Control
var _banner: Label
var _title_lbl: Label
var _progress_lbl: Label
var _shard_lbl: Label
var _threat: Label
var _info: Label
var _result_label: Label
var _badge_box: HBoxContainer
var _speed_buttons: Dictionary = {}
var _sound_button: Button
var _slot_of_entity: Dictionary = {}
var hitstop_left: float = 0.0            # 남은 히트스톱(초, 실시간). 테스트 훅
var _hitstop_cd: float = 0.0
var _melee_pending: bool = false         # 방금 근접 공격 시전 → 다음 damage 에서 베기 선·히트스톱
var _particles_live: int = 0
var _battle_fx_root: Control = null      # PR6: _field · _line_layer · _fx_layer 를 함께 줌/흔들기 위한 전장 래퍼(상단·하단 바·버튼은 밖)
var _zoom_tween: Tween = null
var _shake_tween: Tween = null
# ── PR9-a: 전투 클릭 정보(예상 대상 화살표·카드) · 1R 자리 교체 1회 · PVFX · 팝업 줄 관리 ──
var inspect_id: String = ""              # 전투 중 클릭한 유닛(빈 문자열=없음)
var inspect_arrow: Node2D = null         # 예상 대상 화살표 노드(테스트 훅)
var inspect_target_ids: Array = []
var swap_prompt_open: bool = false       # 1R 종료 자리 교체 선택 패널 열림
var swap_pick_first: String = ""         # 자리 교체 첫 번째로 고른 대원
var swap_panel: Panel = null
var swap_title_label: Label = null
var swap_hint_label: Label = null
var swap_keep_button: Button = null
var swap_pick_buttons: Dictionary = {}
var swap_toggle_button: Button = null    # 상단(전투) · 하단(준비/검증) ON/OFF 토글
var _swap_prep_toggle: Button = null
var _melee_pending_ids: Array = []       # 동시 교환처럼 같은 틱에 여러 시전 모션이 있을 때 베기 선을 시전자별로 맞춘다
var _popup_slots: Dictionary = {}        # 타일 key -> [Label × PR9_POPUP_LANES]
var _popup_rr: Dictionary = {}           # 타일 key -> 다음에 재사용할 줄
var _pvfx_cache: Dictionary = {}          # 에셋 이름 -> SpriteFrames
var pvfx_played: Array = []              # 테스트 훅: 재생한 PVFX 이름 기록
var white_flash_count: int = 0           # 테스트 훅: 1프레임 화이트 실루엣이 발동한 횟수
var heavy_hit_count: int = 0             # 강타 연출이 실제로 시작된 횟수(테스트 훅)
var _heavy_cd: float = 0.0
var cell_frames: Dictionary = {}         # 슬롯 id -> 칸 테두리 Panel(전투 중 숨김)
var forge_buttons: Dictionary = {}       # 보유자 entity id -> `OOO 강화` 버튼
var forge_panel: Panel
var forge_title_label: Label
var forge_hint_label: Label
var forge_reason_label: Label


# ───────────────────────── 시작 ─────────────────────────

## 저장 경로(테스트는 임시 경로). setup() 전에 호출한다.
func configure_paths(p_profile: String, p_run: String) -> void:
	if p_profile != "":
		profile_path = p_profile
	if p_run != "":
		run_path = p_run


func setup(data: Dictionary, audio: Node = null) -> void:
	d = data
	_audio = audio
	rr = RunRules.new(d)
	pv = rr.pv
	ui = d["ui_text"]
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 90
	_build_frame()
	var ld: Dictionary = rr.load_state(profile_path, run_path)
	profile = ld["profile"]
	run = ld["run"]
	if not ld["ok"]:
		load_error = T("run_load_failed", {"c": str(ld["errors"][0]["code"])})
	show_lobby()


func T(key: String, r: Dictionary = {}) -> String:
	var s: String = str(ui.get(key, key))
	for k in r.keys():
		s = s.replace("{" + str(k) + "}", str(r[k]))
	return s


func _label_of(list_key: String, id: String) -> String:
	for e in d[list_key]:
		if e["id"] == id:
			return str(e["label"])
	return id


# ───────────────────────── PR8-a 단위 도우미 ─────────────────────────

func _is_pr8_unit(u: Dictionary) -> bool:
	return u.has("talent_id")


func _is_pr8_run() -> bool:
	if run == null:
		return false
	for u in run["roster"]:
		if _is_pr8_unit(u):
			return true
	return false


## 직업/역할 이름: PR8 역할 id(warrior/tanker/mage/archer)는 역할 표를, 구 직업 id 는 classes 표를 읽는다.
func _class_label(class_id: String) -> String:
	var rl: Dictionary = rr.rules.role_of_id(class_id)
	if not rl.is_empty():
		return str(rl["label"])
	return _label_of("classes", class_id)


func _talent_label(u: Dictionary) -> String:
	var tid: String = str(u.get("talent_id", ""))
	return str(rr.rules.talent_of(tid).get("label", tid))


func _talent_desc(u: Dictionary) -> String:
	var tid: String = str(u.get("talent_id", ""))
	var dk: String = str(rr.rules.talent_of(tid).get("desc_key", ""))
	return str(ui.get(dk, ""))


## 표시용 직업명: 활성 1차 전직이 있으면 전직 이름(예: 마검사), 없으면 무기 기본 역할명.
func _class_display(u: Dictionary) -> String:
	if _is_pr8_unit(u) and rr != null:
		return rr.class_display_of(u)
	return _class_label(str(u.get("class_id", "")))


func _acc_label(acc_id: String) -> String:
	if acc_id == "":
		return T("pr8_slot_empty")
	var ad: Dictionary = rr.rules.accessory_of(acc_id)
	return str(ad.get("label", acc_id))


func _acc_desc(acc_id: String) -> String:
	var ad: Dictionary = rr.rules.accessory_of(acc_id)
	return str(ui.get(str(ad.get("desc_key", "")), ""))


func _mastery_of(u: Dictionary, weapon_id: String) -> int:
	var m = u.get("mastery", {})
	return int(m.get(weapon_id, 0)) if typeof(m) == TYPE_DICTIONARY else 0


## 목록·문장용 짧은 이름(PR8: 소질 + 역할 / legacy: 종족 + 직업).
func _unit_display_name(u: Dictionary) -> String:
	if _is_pr8_unit(u):
		return "%s %s" % [_talent_label(u), _class_label(str(u["class_id"]))]
	return "%s %s" % [_label_of("races", str(u.get("race_id", ""))), _label_of("classes", str(u["class_id"]))]


func _unit_color(u: Dictionary) -> Color:
	if _is_pr8_unit(u):
		return UnitView.class_badge_color_for(str(u["class_id"]))
	return Color(RACE_COLOR.get(str(u.get("race_id", "")), "#ffffff"))


# ───────────────────────── 공통 위젯 ─────────────────────────

func _label(parent: Node, text: String, size: int, color: Color, pos: Vector2 = Vector2.ZERO, w: float = 0.0, h: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.position = pos
	if w > 0.0:
		l.size = Vector2(w, h if h > 0.0 else size + 10)
		l.set_meta("want_size", Vector2(w, h if h > 0.0 else size + 10))   # 요청한 크기(헤드리스는 폰트 높이가 부풀려 측정되므로 레이아웃 검사는 이 값을 쓴다)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _box(fill: Color, border: Color, bw: int, radius: int, shadow: bool = false) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = fill
	st.border_color = border
	st.set_border_width_all(bw)
	st.set_corner_radius_all(radius)
	if shadow:
		st.shadow_color = Color(0, 0, 0, 0.38)
		st.shadow_size = 4
		st.shadow_offset = Vector2(0, 2)
	return st


## 모든 버튼은 여기서 만든다: 남청 바탕 + 금/청동 테두리 2px + 둥근 모서리, 호버(밝아짐)·눌림(어둡게+안쪽으로 내려감)·비활성(탁하지만 읽힘)·포커스(금 테두리).
## 호버/눌림은 StyleBoxFlat 만(셰이더 없음). 토글 버튼의 눌림(선택) 상태도 같은 스타일을 쓴다. 문구는 호출자가 정한다(장식 문자 없음).
func _button(parent: Node, text: String, pos: Vector2, sz: Vector2, font: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", font)
	_style_button(b)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## PR8-b: 작은 버튼(대원 칩·카드 버튼·고르기 버튼) — 글자 줄 높이가 커서(한글 폰트 3배) 위/아래 여백 0 + 요청 크기 유지.
func _compact_button(parent: Node, text: String, pos: Vector2, sz: Vector2, font: int, cb: Callable) -> Button:
	var b := _button(parent, text, pos, sz, font, cb)
	for sn in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var st = b.get_theme_stylebox(sn)
		if st != null:
			st.content_margin_top = 1 if (sn == "pressed" or sn == "hover_pressed") else 0
			st.content_margin_bottom = 0
			st.content_margin_left = 4
			st.content_margin_right = 4
	b.size = sz
	return b


func _style_button(b: Button) -> void:
	var normal := _box(TH_BTN, TH_BRONZE, 2, 9, true)
	var hover := _box(TH_BTN_HOVER, TH_GOLD_BRIGHT, 2, 9, true)
	var pressed := _box(TH_BTN_PRESSED, TH_GOLD_EDGE, 2, 9)
	var off := _box(TH_BTN_OFF, Color("#454f66"), 1, 9)
	var focus := _box(Color(0, 0, 0, 0), TH_GOLD_EDGE, 2, 9)
	focus.draw_center = false
	# 안쪽 여백은 기본 테마보다 작게(버튼 크기가 글자 때문에 커지지 않게) — 눌림은 1~2px 아래로
	for st in [normal, hover, off, focus]:
		(st as StyleBoxFlat).content_margin_left = 4
		(st as StyleBoxFlat).content_margin_right = 4
		(st as StyleBoxFlat).content_margin_top = 2
		(st as StyleBoxFlat).content_margin_bottom = 3
	pressed.content_margin_left = 4
	pressed.content_margin_right = 4
	pressed.content_margin_top = 4
	pressed.content_margin_bottom = 1
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_color_override("font_color", TH_TEXT)
	b.add_theme_color_override("font_hover_color", Color("#fff7dc"))
	b.add_theme_color_override("font_pressed_color", TH_GOLD_BRIGHT)
	b.add_theme_color_override("font_hover_pressed_color", TH_GOLD_BRIGHT)
	b.add_theme_color_override("font_focus_color", TH_TEXT)
	b.add_theme_color_override("font_disabled_color", TH_TEXT_OFF)


## 카드/패널: 짙은 남청 바탕 + 금/청동 테두리 + 모서리 10px + 은은한 그림자. 상태 색(노드 카드·경고)은 호출자가 border 로 넘긴다.
func _panel(parent: Node, pos: Vector2, sz: Vector2, fill: Color = PANEL_FILL, border: Color = PANEL_BORDER, bw: int = 2) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.add_theme_stylebox_override("panel", _box(fill, border, bw, 10, true))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


## 상단/하단 바: 짙은 판 + 안쪽 가장자리에 금 라인(상단 바=아래, 하단 바=위).
func _bar(parent: Node, pos: Vector2, sz: Vector2, edge_bottom: bool) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	var st := _box(Color(TH_BG_DEEP.r, TH_BG_DEEP.g, TH_BG_DEEP.b, 0.95), TH_GOLD_EDGE, 0, 0)
	if edge_bottom:
		st.border_width_bottom = 2
	else:
		st.border_width_top = 2
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


## 카드 전체를 덮는 투명 선택 버튼: 평소엔 아무것도 안 그리고 호버 때만 은은한 금빛(기본 회색 호버 금지).
func _style_card_button(b: Button) -> void:
	var empty := StyleBoxEmpty.new()
	var hover := _box(Color(1.0, 0.85, 0.4, 0.08), Color(0, 0, 0, 0), 0, 10)
	for k in ["normal", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, empty)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("hover_pressed", hover)


func _set_panel_border(p: Panel, border: Color, bw: int) -> void:
	var st: StyleBoxFlat = p.get_theme_stylebox("panel").duplicate()
	st.border_color = border
	st.set_border_width_all(bw)
	p.add_theme_stylebox_override("panel", st)


func _sfx(n: String) -> void:
	if _audio != null and _audio.has_method("play_sfx"):
		_audio.play_sfx(n)


func _build_frame() -> void:
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.texture = UnitView.load_sprite("res://assets/bg/frost_pass_bg.png")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.03, 0.05, 0.1, DIM_ALPHA)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_content = Control.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	var bar: Panel = _bar(self, Vector2.ZERO, Vector2(1280, 48), true)
	bar.z_index = 5
	_bar_panel = bar
	_bar_style = bar.get_theme_stylebox("panel")
	_title_lbl = _label(bar, T("run_title"), 20, TH_GOLD_BRIGHT, Vector2(14, 8))
	_progress_lbl = _label(bar, "", 20, GOLD, Vector2(250, 8), 340)
	_shard_lbl = _label(bar, "", 18, Color("#bfe6ff"), Vector2(640, 10), 220)
	party_cap_label = _label(bar, "", 14, GOLD, Vector2(936, 13), 130, 24)
	party_cap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	party_cap_label.visible = false
	verify_exit_button = _compact_button(bar, T("run_btn_to_title"), Vector2(1140, 6), Vector2(120, 36), 12, exit_verify)   # PR8-c: 준비 화면 `최대 인원`(936~1066)·소리 버튼과 겹치지 않게 우측 끝으로
	verify_exit_button.visible = false
	var x: float = 870.0
	for sp in [1.0, 2.0, 4.0]:
		var sb := _button(bar, "%d×" % int(sp), Vector2(x, 6), Vector2(44, 36), 15, _on_speed.bind(sp))
		sb.toggle_mode = true
		sb.button_pressed = sp == speed
		_speed_buttons[sp] = sb
		x += 48.0
	_sound_button = _button(bar, T("run_sound_on"), Vector2(x + 4, 6), Vector2(90, 36), 14, _on_sound)
	# PR9-a: 1라운드 종료 뒤 1회 자리 맞바꾸기 옵션 ON/OFF — 전투 상단 바 + 준비·검증 모드에서 보인다
	swap_toggle_button = _compact_button(bar, T("pr9_swap_toggle_on"), Vector2(SWAP_TOGGLE_X, 6), Vector2(SWAP_TOGGLE_W, 36), 12, toggle_swap_once)
	swap_toggle_button.name = "SwapToggleButton"
	swap_toggle_button.visible = false
	title_button = _button(bar, T("run_btn_to_title"), Vector2(250, 6), Vector2(100, 36), 14, show_title_pressed)
	classic_button = _button(bar, T("run_btn_classic"), Vector2(1010, 6), Vector2(120, 36), 14, func(): classic_requested.emit())
	preview_button = _button(bar, T("run_btn_preview"), Vector2(1140, 6), Vector2(120, 36), 14, func(): preview_requested.emit())
	_banner = _label(self, "", 15, Color("#dfe8ff"), Vector2(14, 52), 1250)
	_banner.z_index = 6


func _clear_content() -> void:
	_kill_battle_zoom()
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	cells.clear()
	views.clear()
	roster_buttons.clear()
	cand_buttons.clear()
	starter_buttons.clear()
	upgrade_cards.clear()
	buy_buttons.clear()
	node_buttons.clear()
	node_lines.clear()
	loot_buttons.clear()
	loot_texts.clear()
	recruit_buttons.clear()
	train_buttons.clear()
	cell_frames.clear()
	forge_buttons.clear()
	forge_panel = null
	forge_title_label = null
	forge_hint_label = null
	forge_reason_label = null
	edge_nodes.clear()
	warn_nodes.clear()
	badge_labels.clear()
	bubble_labels.clear()
	settle_lines.clear()
	boss_lines.clear()
	boss_settle_button = null
	boss_deeper_button = null
	acc_button = null
	acc_pick_for = ""
	acc_pick_buttons.clear()
	weapon_pick_for = ""
	weapon_pick_buttons.clear()
	card_panel = null
	card_title = null
	class_popup_labels.clear()
	class_popup_panel = null
	confirm_button = null
	cand_tips.clear()
	draft_tip_panel = null
	draft_tip_label = null
	guide_label = null
	guide_text = ""
	inspect_id = ""
	inspect_arrow = null
	inspect_target_ids = []
	swap_prompt_open = false
	swap_pick_first = ""
	swap_panel = null
	swap_title_label = null
	swap_hint_label = null
	swap_keep_button = null
	swap_pick_buttons.clear()
	_swap_prep_toggle = null
	_melee_pending_ids.clear()
	_popup_slots.clear()
	_popup_rr.clear()
	pvfx_played.clear()
	_clear_pvfx_cache()
	swap_button = null
	swap_source_id = ""
	start_game_button = null
	verify_button = null
	title_logo = null
	new_button = null
	continue_button = null
	abandon_button = null
	abandon_yes_button = null
	abandon_no_button = null
	_abandon_panel = null
	auto_button = null
	start_button = null
	result_button = null
	reroll_button = null
	recruit_reroll_button = null
	sell_button = null
	coins_label = null
	sell_price_label = null
	jackpot_labels.clear()
	jackpot_cards.clear()
	jackpot_pulses.clear()
	recruit_cost_labels.clear()
	train_cost_labels.clear()
	lobby_button = null
	greedy_hint = null
	loot_title_label = null
	loot_card = null
	loot_preview_labels.clear()
	snatch_label = null
	empath_pill = null
	party_full_label = null
	_threat = null
	_info = null
	_result_label = null
	_badge_box = null
	_field = null
	_line_layer = null
	_fx_layer = null
	_battle_fx_root = null


func _topbar(mode: String) -> void:
	var in_battle: bool = mode == "BATTLE"
	for k in _speed_buttons.keys():
		_speed_buttons[k].visible = in_battle
	# 소리 토글은 모든 화면에서 보인다. 전투에선 배속 버튼(x 870~1010) 오른쪽, 그 밖에선 배속 자리(x 870)에 놓는다
	# (LOBBY 의 `1막 클래식`(x 1010~)·`2막 미리보기` 와 겹치지 않음).
	var on_title: bool = mode == "TITLE"
	# PR9-a: 전투·준비 상단 바에는 `1R 자리교체 ON/OFF` 버튼 자리(692~862)를 비우고 진행·조각 글자를 왼쪽으로 당긴다
	var roomy: bool = in_battle or mode == "PREP"
	_progress_lbl.size = Vector2(300 if roomy else 340, 30)
	_shard_lbl.position = Vector2(548 if roomy else 640, 10)
	_shard_lbl.size = Vector2(136 if roomy else 220, 24)
	_title_lbl.visible = not on_title
	_progress_lbl.visible = not on_title
	_shard_lbl.visible = not on_title
	_bar_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if on_title else _bar_style)   # 타이틀은 바 판을 감춰 일러스트를 가리지 않는다
	title_button.visible = mode == "LOBBY"
	_sound_button.visible = true
	_sound_button.position = Vector2(SOUND_X_TITLE if on_title else (SOUND_X_BATTLE if in_battle else SOUND_X_OTHER), 6)
	_sound_button.text = T("run_sound_off") if _audio != null and _audio.has_method("is_muted") and _audio.is_muted() else T("run_sound_on")
	classic_button.visible = mode == "LOBBY"
	preview_button.visible = mode == "LOBBY"
	party_cap_label.visible = mode == "PREP"
	verify_exit_button.visible = run != null and bool(run.get("verify", false)) and mode != "TITLE"
	_update_swap_toggle_button(roomy)
	_progress_lbl.text = ""
	if run != null and (mode == "PREP" or mode == "BATTLE" or mode == "RESULT" or mode == "REWARD" or mode == "BOSS_CHOICE"):
		if bool(run.get("verify", false)):
			_progress_lbl.text = T("pr8_verify_progress")
		elif bool(run.get("boss_cleared", false)):
			_progress_lbl.text = T("pr8_progress_extra", {"region": rr.region_label_for(run), "n": rr.floor_level(run)})
		else:
			_progress_lbl.text = T("run_progress", {"region": rr.region_label_for(run), "e": int(run["e"]), "n": rr.final_battle_no(run)})
	_shard_lbl.text = T("run_shard", {"n": int(profile["shard"])})
	_banner.text = "" if on_title else message
	_apply_region_theme(mode)


## 배경·어둡게를 한 곳에서 정한다. 타이틀 = title_bg, 전투 지역 화면(준비·전투·결과·여관) = 현재 전투의 지역 배경,
## 그 밖(로비·시작 후보·정산) = 서리 고개. 현재 지역은 코어(`region_id_for`)에서 읽고 UI 는 그림만 고른다.
func _apply_region_theme(mode: String) -> void:
	var path: String = BG_DEFAULT
	var alpha: float = DIM_ALPHA
	if mode == "TITLE":
		path = BG_TITLE
		alpha = DIM_ALPHA_TITLE
	elif run != null and (mode == "PREP" or mode == "BATTLE" or mode == "RESULT" or mode == "REWARD" or mode == "BOSS_CHOICE"):
		path = str(REGION_BG.get(rr.region_id_for(run), BG_DEFAULT))
	var tex: Texture2D = UnitView.load_sprite(path)
	if tex != null and _bg.texture != tex:
		_bg.texture = tex
	_dim.color = Color(_dim.color.r, _dim.color.g, _dim.color.b, alpha)


func _save() -> bool:
	if run != null and typeof(run) == TYPE_DICTIONARY and bool(run.get("verify", false)):
		return true   # 검증 모드는 저장본을 건드리지 않는다
	var s: Dictionary = rr.save_state(profile, run, profile_path, run_path)
	if not s["ok"]:
		message = "저장 실패: %s" % str(s["errors"][0]["message"])
		return false
	return true


func _set_message(m: String) -> void:
	message = m
	if _banner != null:
		_banner.text = m


## 보이는 모든 버튼에서 정확히 같은 글자의 버튼을 찾는다(테스트·키보드 보조).
func find_button(text: String, node: Node = null) -> Button:
	var n: Node = self if node == null else node
	if n is Button and (n as Button).text == text and (n as Button).is_visible_in_tree():
		return n as Button
	for c in n.get_children():
		var r: Button = find_button(text, c)
		if r != null:
			return r
	return null


## 화면에 보이는 모든 글자(라벨·버튼) — 금지 용어 검사용.
func all_texts(node: Node = null) -> Array:
	var n: Node = self if node == null else node
	var out: Array = []
	if n is Label and (n as Label).is_visible_in_tree():
		out.append((n as Label).text)
	elif n is Button and (n as Button).is_visible_in_tree():
		out.append((n as Button).text)
	for c in n.get_children():
		out.append_array(all_texts(c))
	return out


# ───────────────────────── 타이틀 ─────────────────────────

## 첫 화면(비헤드리스 첫 진입) · 로비 `타이틀로`. profile/run 은 건드리지 않는다(불러온 값 유지).
## 배경 일러스트 위 빈 하늘 자리에 로고, 그 아래 `게임 시작`. 상단 바는 `소리 ON/OFF` 만 남긴다.
func show_title() -> void:
	screen = "TITLE"
	message = ""
	_clear_content()
	_topbar("TITLE")
	# 로고 뒤 반투명 판(일러스트 위에서도 묻히지 않게) + 그림자·어두운 테두리 글자
	var plate := Panel.new()
	plate.position = Vector2(300, TITLE_LOGO_Y - 14.0)
	plate.size = Vector2(680, 150)
	plate.add_theme_stylebox_override("panel", _box(Color(0.03, 0.05, 0.1, 0.38), Color(TH_GOLD_EDGE.r, TH_GOLD_EDGE.g, TH_GOLD_EDGE.b, 0.55), 2, 14))
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(plate)
	title_logo = _label(_content, T("run_title_logo"), TITLE_LOGO_FONT, TH_GOLD_BRIGHT, Vector2(0, TITLE_LOGO_Y), 1280.0, 122.0)
	title_logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_logo.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02, 0.95))
	title_logo.add_theme_constant_override("outline_size", 14)
	title_logo.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	title_logo.add_theme_constant_override("shadow_offset_x", 4)
	title_logo.add_theme_constant_override("shadow_offset_y", 5)
	start_game_button = _button(_content, T("run_btn_start_game"), Vector2((1280.0 - TITLE_BTN_SIZE.x) * 0.5, TITLE_BTN_Y), TITLE_BTN_SIZE, 26, start_game)
	# PR8-b: 외부 재미 검증 모드 — 같은 전투·같은 운으로 장비만 바꿔 다시 도전하는 작은 진입 버튼
	verify_button = _compact_button(_content, T("pr8_verify_btn"), Vector2((1280.0 - 220.0) * 0.5, TITLE_BTN_Y + TITLE_BTN_SIZE.y + 16.0), Vector2(220, 46), 16, start_verify)
	verify_button.name = "VerifyButton"


## PR8-b: 검증 모드 시작(타이틀의 `검증 모드`). 활성 런이 있으면 복원용으로 비켜 둔다. 프로필·저장본은 건드리지 않는다.
func start_verify() -> void:
	if screen != "TITLE":
		return
	var r: Dictionary = rr.start_verify_run(profile)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return
	if run != null and not (typeof(run) == TYPE_DICTIONARY and bool(run.get("verify", false))):
		_verify_backup_run = run   # 이미 검증 모드로 들어와 있으면 원래 런 백업을 덮어쓰지 않는다
	elif run == null:
		_verify_backup_run = null
	run = r["run"]
	message = ""
	selected_id = ""
	swap_source_id = ""
	acc_pick_for = ""
	weapon_pick_for = ""
	_sfx("click")
	show_prep()


## 검증 모드 종료 → 원래 활성 런(또는 없음)으로 돌아가 로비.
func exit_verify() -> void:
	if run == null or not bool(run.get("verify", false)):
		return
	run = _verify_backup_run
	_verify_backup_run = null
	message = ""
	_sfx("click")
	show_title()   # PR8-c: 로비 숨김 — 검증 모드 종료 후 타이틀로


## PR8-c: 타이틀 `게임 시작` → 노드 로비를 건너뛰고 바로 시작 후보 3장(진행 중 원정이 있으면 이어서).
## 로비/노드 화면 함수(show_lobby 등)는 나중을 위해 그대로 두고 진입만 우회한다.
func start_game() -> void:
	if screen != "TITLE":
		return
	_sfx("click")
	message = ""
	if rr.has_active_run(run):
		continue_run()
		return
	start_new_run()


func show_title_pressed() -> void:
	if screen != "LOBBY":
		return
	_sfx("click")
	show_title()


# ───────────────────────── 로비 ─────────────────────────

const PULSE_MIN := 0.55
const PULSE_MAX := 1.0
const PULSE_SEC := 1.0
const NODE_X0 := 40.0
const NODE_DX := 410.0
const NODE_Y0 := 132.0
const NODE_DY := 106.0
const NODE_W := 380.0
const NODE_H := 98.0
const NODE_STATE_COLOR := {"done": Color("#4be38a"), "buyable": Color("#ffd166"), "short": Color("#8fb4ff"), "locked": Color("#6c7488")}


func show_lobby() -> void:
	screen = "LOBBY"
	_clear_content()
	_topbar("LOBBY")
	_label(_content, T("run_lobby_hint"), 15, Color("#dfe8ff"), Vector2(40, 72), 800)
	_label(_content, T("run_shard", {"n": int(profile["shard"])}), 24, Color("#bfe6ff"), Vector2(900, 66), 340)
	for br in d["meta"]["node_tree"]["branches"]:
		_label(_content, T("node_branch_" + str(br["id"])), 17, GOLD, Vector2(NODE_X0 + float(br["col"]) * NODE_DX, 102), 300)
	# 연결선은 카드 뒤에 먼저 그린다
	for nd in rr.node_defs:
		for rid in nd["requires"]:
			_node_line(str(rid), str(nd["id"]))
	for nd in rr.node_defs:
		_build_node_card(nd)
	var active: bool = rr.has_active_run(run)
	if active:
		var info: String = T("run_active_run")
		_label(_content, info, 14, YELLOW, Vector2(40, 556), 1200)
	if load_error != "":
		_label(_content, load_error, 14, RED, Vector2(40, 574), 1200)
	new_button = _button(_content, T("run_btn_new"), Vector2(40, 600), Vector2(300, 64), 24, start_new_run)
	new_button.disabled = active
	continue_button = _button(_content, T("run_btn_continue"), Vector2(360, 600), Vector2(260, 64), 22, continue_run)
	continue_button.visible = active
	abandon_button = _button(_content, T("run_btn_abandon"), Vector2(640, 600), Vector2(140, 64), 20, ask_abandon)
	abandon_button.visible = active
	if run != null and bool(run.get("settled", false)) and str(run.get("outcome", "")) == "ABANDON":
		_label(_content, T("run_gain_zero"), 15, DIM_INK, Vector2(820, 620), 420)
	_banner.text = message


func _node_pos(id: String) -> Vector2:
	var nd: Dictionary = rr.node_by_id[id]
	return Vector2(NODE_X0 + float(nd["col"]) * NODE_DX, NODE_Y0 + float(nd["row"]) * NODE_DY)


func _node_line(from_id: String, to_id: String) -> void:
	var a: Vector2 = _node_pos(from_id) + Vector2(NODE_W * 0.5, NODE_H)
	var b: Vector2 = _node_pos(to_id) + Vector2(NODE_W * 0.5, 0.0)
	var st: String = rr.node_state(profile, to_id)
	var unlocked: bool = rr.node_rank(profile, from_id) >= 1
	var ln := Line2D.new()
	ln.width = 4.0
	ln.default_color = Color("#4be38a") if unlocked else Color("#6c7488")
	if unlocked and st == "buyable":
		ln.default_color = GOLD
	ln.add_point(a)
	ln.add_point(b)
	_content.add_child(ln)
	node_lines.append({"from": from_id, "to": to_id, "node": ln, "unlocked": unlocked})


func _build_node_card(nd: Dictionary) -> void:
	var id: String = str(nd["id"])
	var rank: int = rr.node_rank(profile, id)
	var mx: int = int(nd["max_rank"])
	var st: String = rr.node_state(profile, id)
	var col: Color = NODE_STATE_COLOR[st]
	var p := _panel(_content, _node_pos(id), Vector2(NODE_W, NODE_H), PANEL_FILL, col, 3 if st == "buyable" else 2)
	_label(p, T("meta_label_" + id), 17, Color("#f2f6ff"), Vector2(10, 4), 250)
	var rank_txt: String = T("run_rank", {"a": rank, "b": mx})
	if st == "done":
		rank_txt = rank_txt + " ✓"
	_label(p, rank_txt, 14, GOLD, Vector2(262, 6), 112)
	_label(p, _node_desc(id), 13, INK, Vector2(10, 28), 360, 34)
	var cost: int = rr.node_next_cost(profile, id)
	var cost_text: String = T("run_max_rank") if cost < 0 else T("run_next_cost", {"n": cost})
	_label(p, cost_text, 14, Color("#bfe6ff"), Vector2(10, 74), 130)
	var reason := _label(p, "", 12, YELLOW, Vector2(10, 60), 270, 16)
	var c: Dictionary = rr.can_buy_node(profile, id, false)
	var b := _button(p, T("run_btn_buy"), Vector2(286, 58), Vector2(86, 34), 15, buy.bind(id))
	b.disabled = not c["ok"]
	if not c["ok"]:
		if cost < 0:
			reason.text = T("node_done")
		elif str(c["code"]) == "NODE_LOCKED":
			reason.text = str(c["reason"])
			if int(profile["shard"]) < cost:
				_label(p, T("run_short", {"n": cost}), 12, DIM_INK, Vector2(130, 76), 150, 16)
		else:
			reason.text = T("run_short", {"n": cost})
	node_buttons[id] = b
	if rr.upgrade_by_id.has(id):
		buy_buttons[id] = b
	upgrade_cards[id] = {"panel": p, "buy": b, "reason": reason, "state": st}


func _upgrade_desc(u: Dictionary) -> String:
	var id: String = str(u["id"])
	var def: int = int(d["constants"]["default_candidates"])
	return T("meta_desc_" + id, {"n": int(u["hp_pct_per_rank"]) + int(u["atk_pct_per_rank"]),
		"a": def, "b": def + int(u["start_candidate_add"]) + int(u["recruit_candidate_add"])})


func _node_desc(id: String) -> String:
	if rr.upgrade_by_id.has(id):
		return _upgrade_desc(rr.upgrade_by_id[id])
	var ef: Dictionary = rr.node_by_id[id]["effect"]
	var n: int = 0
	for k in ef.keys():
		n = int(ef[k])
	var cap: int = int(d["modes"][0]["party_cap"])
	return T("meta_desc_" + id, {"n": n, "a": cap, "b": cap + n})


func buy(id: String) -> bool:
	var r: Dictionary = rr.buy_node(profile, id, false)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	_sfx("click")
	message = T("run_saved")
	_save()
	show_lobby()
	return true


func start_new_run(seed_in: int = 0) -> bool:
	if rr.has_active_run(run):
		_set_message(T("run_active_run"))
		return false
	var s: int = seed_in if seed_in != 0 else _fresh_seed()
	var r: Dictionary = rr.start_run(profile, s, "demo", true)   # PR8-c: 단순 시작 — 후보 3장 · 1명 선택 · 랜덤 이름
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	run = r["run"]
	message = ""
	load_error = ""
	cand_selected = ""
	starter_weapon = ""
	_save()
	_sfx("click")
	show_draft()
	return true


## 새 원정 씨앗(UI 쪽 시간 기반) — 엔진이 아니라 호출자가 정한다. 같은 씨앗이면 후보·전리품이 똑같이 재현된다.
func _fresh_seed() -> int:
	var t: int = int(Time.get_unix_time_from_system()) * 1103515245 + int(Time.get_ticks_usec()) + int(profile["next_run_serial"]) * 7919
	return RunRules.norm_seed(t)


func continue_run() -> void:
	if not rr.has_active_run(run):
		return
	_sfx("click")
	message = ""
	match str(run["phase"]):
		"START_DRAFT":
			show_draft()
		"REWARD":
			show_reward()
		"BOSS_CHOICE":
			show_boss_choice()
		_:
			show_prep()


func ask_abandon() -> void:
	if _abandon_panel != null or not rr.has_active_run(run):
		return
	_sfx("click")
	_abandon_panel = _panel(_content, Vector2(340, 250), Vector2(600, 200), Color(0.07, 0.06, 0.1, 0.98), RED, 2)
	_abandon_panel.z_index = 20
	_label(_abandon_panel, T("run_abandon_confirm"), 18, Color("#fff0f0"), Vector2(24, 28), 552, 70)
	abandon_yes_button = _button(_abandon_panel, T("run_abandon_yes"), Vector2(60, 120), Vector2(220, 56), 20, confirm_abandon)
	abandon_no_button = _button(_abandon_panel, T("run_abandon_no"), Vector2(320, 120), Vector2(220, 56), 20, cancel_abandon)


func cancel_abandon() -> void:
	if _abandon_panel != null:
		_content.remove_child(_abandon_panel)
		_abandon_panel.queue_free()
		_abandon_panel = null
		abandon_yes_button = null
		abandon_no_button = null


func confirm_abandon() -> void:
	if not rr.has_active_run(run):
		return
	rr.abandon(profile, run)
	message = T("run_gain_zero")
	_save()
	show_lobby()


# ───────────────────────── 시작 후보 ─────────────────────────

func show_draft() -> void:
	screen = "DRAFT"
	cand_tips.clear()
	_clear_content()
	_topbar("DRAFT")
	var simple: bool = bool(run.get("simple_start", false))
	var cands: Array = run["pending_candidates"]
	var picks: int = rr.start_pick_count(run)
	var title: String
	if simple:
		title = T("pr8_draft_title")
	else:
		title = T("run_draft_title") if picks <= 1 else T("run_draft_title_multi", {"n": picks, "a": run["roster"].size() + 1})
	_label(_content, title, 28, TH_GOLD_BRIGHT, Vector2(40, 70), 1200)
	var n: int = cands.size()
	var cw: float = 300.0 if n <= 3 else 262.0
	var gap: float = 36.0 if n <= 3 else 24.0
	var x0: float = (1280.0 - (cw * n + gap * (n - 1))) * 0.5
	for i in range(n):
		_build_cand_card(cands[i], Vector2(x0 + float(i) * (cw + gap), 126), cw, true)
	if rr.starter_choice_unlocked(run["meta_snapshot"]) and not simple:
		_label(_content, T("run_starter_title"), 17, Color("#dfe8ff"), Vector2(40, 480), 700)
	confirm_button = _button(_content, T("run_draft_confirm"), Vector2(490, 600), Vector2(300, 64), 24, confirm_start)
	confirm_button.disabled = cand_selected == ""
	_refresh_draft()


## PR8: 소질 단위는 역할 도트(무기→기본 역할). legacy 단위는 종족 대표 도트 우선, 없으면 직업 도트로 폴백.
func _ally_sprite_path(u: Dictionary) -> String:
	if _is_pr8_unit(u):
		return UnitView.role_sprite_path_for(str(u["class_id"]))
	var rp: String = UnitView.race_sprite_path_for(str(u["race_id"]))
	if rp != "":
		return rp
	var cls: String = str(u["class_id"])
	var sprite_cls: String = cls if UnitView.CLASS_SPRITES.has(cls) else "M"
	return UnitView.sprite_path_for(false, sprite_cls, str(u["personality_id"]), "")


## 직업/장비 배지 글자(1글자). PR8 역할·구 classes[]·weapons[] 의 label 첫 글자만 쓴다(새 문구 없음).
func _class_icon(class_id: String) -> String:
	return _class_label(class_id).substr(0, 1)


func _weapon_icon(weapon_id: String) -> String:
	return _label_of("weapons", weapon_id).substr(0, 1)


## 카드용 작은 pill 배지(테두리+배경+1글자). 노드 이름으로 테스트가 찾는다.
func _badge_pill(parent: Node, text: String, color: Color, pos: Vector2, sz: Vector2, font: int, node_name: String) -> Panel:
	var pill := Panel.new()
	pill.name = node_name
	pill.position = pos
	pill.size = sz
	pill.add_theme_stylebox_override("panel", _box(Color(0.04, 0.06, 0.11, 0.82), color, 2, 7))
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pill)
	var l := Label.new()
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(l)
	return pill


func _card_badges(card: Control, u: Dictionary, class_pos: Vector2, weapon_pos: Vector2, sz: Vector2, font: int) -> void:
	var cls: String = str(u["class_id"])
	_badge_pill(card, _class_icon(cls), UnitView.class_badge_color_for(cls), class_pos, sz, font, "ClassBadge")
	_badge_pill(card, _weapon_icon(str(u["gear"]["weapon_id"])), Color("#9fb3d9"), weapon_pos, sz, font, "WeaponBadge")


func _gear_name_line(u: Dictionary) -> String:
	var g: Dictionary = u["gear"]
	var sk: Dictionary = rr.rules.skill_for(str(u["class_id"]), str(g["weapon_id"]))
	return "%s · %s" % [_label_of("weapons", str(g["weapon_id"])), str(sk.get("label", ""))]


func _unit_name(u: Dictionary) -> String:
	return str(u.get("name", ""))


## PR8-c: 성향 1줄 설명(툴팁) — 데이터 ui_text, 없으면 성향 short_desc.
func _pers_tip(u: Dictionary) -> String:
	var pid: String = str(u.get("personality_id", ""))
	var k: String = "pr8_pers_tip_" + pid
	if ui.has(k):
		return str(ui[k])
	for p in d.get("personalities", []):
		if str(p["id"]) == pid:
			return str(p.get("short_desc", pid))
	return pid


## PR8-c: 후보 카드의 소질·성향 호버 영역(1줄 설명 툴팁). 영역을 눌러도 후보가 선택된다.
func _hover_tip_zone(parent: Control, cid: String, pos: Vector2, sz: Vector2, tip: String, node_name: String) -> Control:
	var z := Control.new()
	z.name = node_name
	z.position = pos
	z.size = sz
	z.mouse_filter = Control.MOUSE_FILTER_STOP
	z.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	z.set_meta("tip_text", tip)
	z.mouse_entered.connect(_show_draft_tip.bind(tip))
	z.mouse_exited.connect(_hide_draft_tip)
	z.gui_input.connect(_on_tip_input.bind(cid))
	parent.add_child(z)
	return z


func _on_tip_input(event: InputEvent, cid: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_hide_draft_tip()
		select_candidate(cid)
	elif event is InputEventScreenTouch and event.pressed:
		_hide_draft_tip()
		select_candidate(cid)


func _show_draft_tip(tip: String) -> void:
	if screen != "DRAFT":
		return
	if draft_tip_panel == null or not is_instance_valid(draft_tip_panel):
		draft_tip_panel = _panel(_content, Vector2(270, 466), Vector2(740, 38), Color(0.07, 0.09, 0.16, 0.98), TH_GOLD_EDGE, 2)
		draft_tip_panel.z_index = 30
		draft_tip_panel.name = "DraftTipPanel"
		draft_tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		draft_tip_label = _label(draft_tip_panel, "", 14, TH_TEXT, Vector2(12, 6), 716, 26)
		draft_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		draft_tip_label.name = "DraftTipLabel"
	draft_tip_label.text = tip
	draft_tip_panel.visible = true


func _hide_draft_tip() -> void:
	if draft_tip_panel != null and is_instance_valid(draft_tip_panel):
		draft_tip_panel.visible = false


func _build_cand_card(u: Dictionary, pos: Vector2, w: float, clickable: bool) -> Panel:
	var cid: String = str(u["entity_id"])
	var p := _panel(_content, pos, Vector2(w, 330), PANEL_FILL, PANEL_BORDER)
	var cls: String = str(u["class_id"])
	var tr := TextureRect.new()
	tr.texture = UnitView.load_sprite(_ally_sprite_path(u))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = Vector2(w * 0.5 - 76, 14) if _is_pr8_unit(u) else Vector2(w * 0.5 - 70, 10)
	tr.size = Vector2(152, 152) if _is_pr8_unit(u) else Vector2(140, 140)
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(tr)
	if _is_pr8_unit(u):
		# PR8-c: 후보 카드는 랜덤 이름 · 외형(임시 도트) · 성향 · 소질 · 무기만 표시 (직업·기량·등급·수치 숨김)
		var nm: String = _unit_name(u)
		var name_l := _label(p, nm, 28, TH_GOLD_BRIGHT, Vector2(14, 170), w - 28.0, 38)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.name = "CandName"
		# 주경님 지정 순서: 이름 → 성향 → 소질 → (무기를 들고 있으면) 무기 (툴팁 1줄 설명은 호버 영역이 그대로 보여 준다)
		var per_l := _label(p, T("pr8_cand_pers_line", {"p": _label_of("personalities", str(u["personality_id"]))}), 20, Color("#cfe0ff"), Vector2(14, 210), w - 28.0, 29)
		per_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		per_l.name = "PersLabel"
		var tal_l := _label(p, T("pr8_cand_talent_line", {"t": _talent_label(u)}), 20, Color("#eaf2ff"), Vector2(14, 244), w - 28.0, 29)
		tal_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tal_l.name = "TalentLabel"
		var wid: String = str(u.get("gear", {}).get("weapon_id", ""))
		if wid != "":
			var wpn_l := _label(p, T("pr8_cand_weapon_line", {"w": _label_of("weapons", wid)}), 20, Color("#dfe8ff"), Vector2(14, 278), w - 28.0, 29)
			wpn_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			wpn_l.name = "WeaponLabel"
	else:
		_card_badges(p, u, Vector2(12, 14), Vector2(w - 12.0 - 38.0, 14), Vector2(38, 32), 18)
		_label(p, T("run_unit_line", {"race": _label_of("races", str(u["race_id"])), "cls": _label_of("classes", cls)}), 21, Color(RACE_COLOR.get(str(u["race_id"]), "#ffffff")), Vector2(14, 158), w - 28)
		_label(p, T("run_unit_pers", {"p": _label_of("personalities", str(u["personality_id"]))}), 17, INK, Vector2(14, 194), w - 28)
		_label(p, T("run_unit_weapon", {"w": _gear_name_line(u)}), 15, INK, Vector2(14, 226), w - 28)
		var gs: Dictionary = rr.gear_summary(cls, u["gear"])
		_label(p, T("run_unit_grade", {"k": int(u["k"]), "g": int(gs["g"])}), 15, DIM_INK, Vector2(14, 262), w - 28)
	if clickable:
		var b := Button.new()
		b.flat = true
		_style_card_button(b)
		b.position = Vector2.ZERO
		b.size = p.size
		b.text = ""
		b.name = "Cand_" + cid
		b.pressed.connect(select_candidate.bind(cid))
		p.add_child(b)
		cand_buttons[cid] = {"panel": p, "button": b}
	if clickable and _is_pr8_unit(u):
		var t_tip: Control = _hover_tip_zone(p, cid, Vector2(10, 244), Vector2(w - 20.0, 29), _talent_desc(u), "TalentTip")
		var p_tip: Control = _hover_tip_zone(p, cid, Vector2(10, 210), Vector2(w - 20.0, 29), _pers_tip(u), "PersTip")
		cand_tips[cid] = {"talent": t_tip, "personality": p_tip}
	return p


func select_candidate(cid: String) -> void:
	if screen != "DRAFT":
		return
	_hide_draft_tip()
	cand_selected = cid
	starter_weapon = ""
	for c in run["pending_candidates"]:
		if str(c["entity_id"]) == cid:
			starter_weapon = str(c["gear"]["weapon_id"])
	_sfx("click")
	_refresh_draft()


func select_starter_weapon(w: String) -> void:
	if screen != "DRAFT" or cand_selected == "" or bool(run.get("simple_start", false)) or not rr.starter_choice_unlocked(run["meta_snapshot"]):
		return
	starter_weapon = w
	_sfx("click")
	_refresh_draft()


func _refresh_draft() -> void:
	for cid in cand_buttons.keys():
		_set_panel_border(cand_buttons[cid]["panel"], GOLD if cid == cand_selected else PANEL_BORDER, 4 if cid == cand_selected else 2)
	for c in starter_buttons.values():
		_free_node(c)
	starter_buttons.clear()
	var starter_ok: bool = rr.starter_choice_unlocked(run["meta_snapshot"]) and not bool(run.get("simple_start", false))
	if starter_ok and cand_selected != "":
		var x: float = 40.0
		for w in rr.weapon_ids:
			var b := _button(_content, _label_of("weapons", w), Vector2(x, 512), Vector2(120, 48), 18, select_starter_weapon.bind(w))
			b.toggle_mode = true
			b.button_pressed = w == starter_weapon
			starter_buttons[w] = b
			x += 130.0
	if confirm_button != null:
		confirm_button.disabled = cand_selected == ""


func confirm_start() -> bool:
	if screen != "DRAFT" or cand_selected == "":
		return false
	var weapon: String = starter_weapon if (rr.starter_choice_unlocked(run["meta_snapshot"]) and not bool(run.get("simple_start", false))) else ""
	var r: Dictionary = rr.choose_start(run, cand_selected, weapon)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	message = ""
	selected_id = ""
	_save()
	_sfx("click")
	if str(run["phase"]) == "START_DRAFT":   # 시작 대원을 더 골라야 함(최대 인원 5명 해금)
		cand_selected = ""
		starter_weapon = ""
		show_draft()
		return true
	show_prep()
	return true


# ───────────────────────── 준비 ─────────────────────────

func _ally_pos(sid: String) -> Vector2:
	var row: int = int(sid.substr(1, 1)) - 1
	var col_x: float = ALLY_X0 + (FRONT_DX if sid.begins_with("F") else 0.0)
	return Vector2(col_x, FIELD_Y0 + ROW_STEP * row)


func _enemy_pos(sid: String) -> Vector2:
	var row: int = int(sid.substr(1, 1)) - 1
	var col_x: float = ENEMY_X0 + (0.0 if sid.begins_with("F") else FRONT_DX)
	return Vector2(col_x, FIELD_Y0 + ROW_STEP * row)


## PR7: 유닛의 바닥(발바닥) 월드 y — 배치 당시 타일 y(ground_y 메타) + 발바닥 기준선. 돌진·점프로 타일이 움직여도 값이 변하지 않는다.
func _ground_foot_y(v: Control) -> float:
	return float(v.get_meta("ground_y", v.position.y)) + UnitView.P2_FOOT_Y


## PR7: Y-Sort — 모든 유닛(아군·적)을 발바닥 Y 오름차순으로 z_index 정렬한다.
## 아래쪽(카메라에 가까운) 유닛이 더 높은 z 로 그려져 위쪽(먼) 유닛 앞에 자연스럽게 겹친다. 같은 Y 는 id 순으로 결정한다.
func _apply_y_sort() -> void:
	var ids: Array = views.keys()
	ids.sort_custom(func(a, b):
		var ya: float = _ground_foot_y(views[a])
		var yb: float = _ground_foot_y(views[b])
		if absf(ya - yb) > 0.001:
			return ya < yb
		return str(a) < str(b))
	for i in range(ids.size()):
		var v: Control = views[ids[i]]
		var z: int = mini(YSORT_Z_BASE + i, YSORT_LIFT_Z - 1)
		v.z_index = z
		v.set_meta("ysort_z", z)


func _tile_center(uid: String) -> Vector2:
	if views.has(uid):
		var v: Control = views[uid]
		return v.position + v.size * 0.5
	return Vector2(640, 360)


func _slot_display(sid: String) -> String:
	if sid == "":
		return T("run_unplaced")
	return (T("run_row_front") if sid.begins_with("F") else T("run_row_back")) + sid.substr(1, 1)


func show_prep() -> void:
	screen = "PREP"
	runner = null
	outcome = ""
	_clear_content()
	_topbar("PREP")
	_battle_fx_root = Control.new()          # PR6: 세 전장 레이어를 감싸 강타 줌/흔들림을 한 번에 적용
	_battle_fx_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_fx_root.size = Vector2(1280, 720)
	_content.add_child(_battle_fx_root)
	_field = Control.new()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_fx_root.add_child(_field)
	_line_layer = Control.new()
	_line_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line_layer.z_index = 40
	_battle_fx_root.add_child(_line_layer)
	_fx_layer = Control.new()
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.z_index = 50
	_battle_fx_root.add_child(_fx_layer)
	_bar(_content, Vector2(0, 638), Vector2(1280, 82), false)
	_badge_box = HBoxContainer.new()
	_badge_box.position = Vector2(12, 646)
	_badge_box.size = Vector2(420, 60)
	_badge_box.add_theme_constant_override("separation", 6)
	_content.add_child(_badge_box)
	auto_button = _button(_content, T("run_auto"), Vector2(440, 650), Vector2(190, 56), 17, auto_place)
	start_button = _button(_content, T("run_start"), Vector2(640, 646), Vector2(340, 56), 22, start_battle)
	result_button = _button(_content, "", Vector2(640, 646), Vector2(340, 56), 22, apply_result)
	result_button.visible = false
	_threat = _label(_content, "", 13, Color("#b8c8e8"), Vector2(990, 646), 285, 66)
	_info = _label(_content, "", 12, INK, CARD_POS + Vector2(14, 30), CARD_SIZE.x - 28, 130)
	_info.z_index = 21
	card_panel = _panel(_content, CARD_POS, CARD_SIZE, PANEL_FILL, PANEL_BORDER, 2)
	card_panel.z_index = 20
	card_panel.visible = false
	card_title = _label(_content, "", 17, TH_GOLD_BRIGHT, CARD_POS + Vector2(14, -2), CARD_SIZE.x - 28, 24)
	card_title.z_index = 21
	card_title.visible = false
	_result_label = _label(_content, "", 30, GOLD, Vector2(515, 300), 250, 120)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.z_index = 60
	for sid in rr.slot_ids:
		var c := Control.new()
		c.position = _ally_pos(sid)
		c.size = TILE
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.gui_input.connect(_on_cell_input.bind(sid))
		var frame := Panel.new()
		frame.position = Vector2(0, UnitView.P2_PLATE_TOP)      # PR7: 준비 바닥 발판(은은한 테두리)은 발밑 띠에만 — 겹친 줄에서도 서로 겹치지 않는다
		frame.size = Vector2(TILE.x, UnitView.P2_PLATE_H)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.45, 0.70, 1.0, 0.03)       # PR6: 은은한 칸(표에 갇힌 느낌 제거) — 전투가 시작되면 숨긴다
		st.border_color = Color(0.62, 0.82, 1.0, 0.22)
		st.set_border_width_all(1)
		frame.add_theme_stylebox_override("panel", st)
		c.add_child(frame)
		_field.add_child(c)
		cells[sid] = c
		cell_frames[sid] = frame
	_refresh_prep()


func _r_of(eid: String) -> Dictionary:
	return rr.unit_of(run, eid)


func _make_ally_view(eid: String, sid: String) -> UnitView:
	var r: Dictionary = _r_of(eid)
	var v := UnitView.new()
	_field.add_child(v)
	v.position = _ally_view_pos(sid)
	v.set_meta("home_pos", v.position)
	v.set_meta("ground_y", v.position.y)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cls: String = str(r["class_id"])
	if _is_pr8_unit(r):
		v.configure({"id": eid, "is_enemy": false, "slot": sid,
			"body_color": str(UnitView.ROLE_BADGE_COLORS.get(cls, "#8fb4ff")),
			"sprite": _ally_sprite_path(r),
			"name": "%s %s" % [_class_display(r), _talent_label(r)],
			"weapon_icon": _weapon_icon(str(r["gear"]["weapon_id"])),
			"class_id": cls, "class_icon": _class_icon(cls)})
	else:
		v.configure({"id": eid, "is_enemy": false, "slot": sid,
			"body_color": RACE_COLOR.get(str(r["race_id"]), "#8fb4ff"),
			"sprite": _ally_sprite_path(r),
			"name": "%s %s" % [_label_of("races", str(r["race_id"])), _label_of("classes", cls)],
			"weapon_icon": _weapon_icon(str(r["gear"]["weapon_id"])),
			"class_id": cls, "class_icon": _class_icon(cls)})
	_apply_p2_look(v)
	_apply_crowd_look(v, sid)
	views[eid] = v
	return v


## 같은 열에 3명 이상이면 겹침 완화: 줄별 가로 엇갈림 + 스프라이트 축소 + 가운데 줄 이름/HP 바 오른쪽 정렬.
func _ally_column_crowded(col: String) -> bool:
	if run == null:
		return false
	var n: int = 0
	for sid in rr.slot_ids:
		if String(sid).substr(0, 1) == col and run["slots"].get(sid, null) != null:
			n += 1
	return n >= CROWD_MIN_UNITS


func _ally_view_pos(sid: String) -> Vector2:
	var p: Vector2 = _ally_pos(sid)
	var col: String = String(sid).substr(0, 1)
	if _ally_column_crowded(col):
		var row: int = clampi(int(String(sid).substr(1, 1)) - 1, 0, 2)
		p.x += CROWD_F_DX[row] if col == "F" else CROWD_B_DX[row]
	return p


func _apply_crowd_look(v: UnitView, sid: String) -> void:
	if not _ally_column_crowded(String(sid).substr(0, 1)):
		v.set_sprite_zoom(1.0)
		v.set_label_align("left")
		return
	v.set_sprite_zoom(CROWD_ZOOM)
	v.set_label_align("right" if int(String(sid).substr(1, 1)) == 2 else "left")


## 간선 마커·경고 pill 용 현위치: 화면 타일에 있으면 실제 홈 좌표(가로 엇갈림 포함), 없으면 기본 슬롯 좌표.
func _slot_tile_pos(sid: String) -> Vector2:
	if run != null:
		var eid = run["slots"].get(sid, null)
		if eid != null and views.has(str(eid)):
			var v: Control = views[str(eid)]
			if v.has_meta("home_pos"):
				return v.get_meta("home_pos")
	return _ally_pos(sid)


func _make_enemy_view(uid: String, sid: String, enemy_id: String, label: String) -> UnitView:
	var v := UnitView.new()
	_field.add_child(v)
	v.position = _enemy_pos(sid)
	v.set_meta("ground_y", v.position.y)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sprite_key: String = str(ENEMY_SPRITE.get(enemy_id, "wolf"))
	v.configure({"id": uid, "is_enemy": true, "slot": sid, "body_color": "#ff8a7a",
		"sprite": UnitView.sprite_path_for(true, "", "", sprite_key),
		"sprite_flip_h": UnitView.sprite_flip_h_for(true, sprite_key), "name": label, "weapon_icon": ""})
	_apply_p2_look(v)
	views[uid] = v
	return v


## PR6: Phase 2 타일 표현(확대 스프라이트 + 발밑 그림자 + 은은한 카드). 전투 화면이면 카드·발판을 숨긴다. 1막 클래식은 이 함수를 쓰지 않는다.
func _apply_p2_look(v: UnitView) -> void:
	v.set_p2_look(true)
	v.set_tile_mode(UnitView.TILE_MODE_BATTLE if screen == "BATTLE" else UnitView.TILE_MODE_PREP)


func _free_node(n: Node) -> void:
	if is_instance_valid(n):
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		n.queue_free()


func _clear_views() -> void:
	for k in views.keys():
		_free_node(views[k])
	views.clear()
	bubble_labels.clear()


func _clear_overlays() -> void:
	_clear_fx()
	for n in edge_nodes + warn_nodes:
		_free_node(n)
	edge_nodes.clear()
	warn_nodes.clear()


## 준비 화면 전체 갱신. 미배치 대원이 있으면 배치된 대원만으로 미리보기를 만들고 위협은 전체 인원 기준으로 표시한다.
func _refresh_prep() -> void:
	_clear_views()
	_clear_overlays()
	_slot_of_entity.clear()
	var placed_roster: Array = []
	for sid in rr.slot_ids:
		var eid = run["slots"].get(sid, null)
		if eid != null:
			_slot_of_entity[str(eid)] = sid
	for u in run["roster"]:
		if _slot_of_entity.has(str(u["entity_id"])):
			placed_roster.append(u)
	var slots_clean: Dictionary = {}
	for eid in _slot_of_entity.keys():
		slots_clean[_slot_of_entity[eid]] = eid
	var enc_id: String = rr.encounter_id_for(run)
	preview = pv.build_preview(placed_roster, slots_clean, rr.meta_args(run), enc_id) if not placed_roster.is_empty() else {"ok": true, "units": [], "edges": [], "badges": [], "yellow_slots": [], "red_count": 0, "green_directed": 0}
	if not preview["ok"]:
		_set_message("미리보기 오류: %s" % str(preview["errors"]))
		return
	if placed_roster.size() != run["roster"].size():
		preview["threat"] = pv.threat(enc_id, run["roster"].size(), rr.floor_level(run))
	elif bool(run.get("boss_cleared", false)):
		preview["threat"] = pv.threat(enc_id, run["roster"].size(), rr.floor_level(run))   # 한 층 더 보스 강화 반영
	for sid in rr.slot_ids:
		if slots_clean.has(sid):
			_make_ally_view(str(slots_clean[sid]), sid)
	for u in preview["units"]:
		var v: UnitView = views[u["id"]]
		v.refresh({"hp": u["max_hp"], "max_hp": u["max_hp"], "shield": 0})
		v.clear_solo_badge()   # PR8-b: 상태 문구 pill 은 평소 숨김(대청소)
		v.set_selected(selected_id == str(u["id"]))
	_spawn_enemies_preview(enc_id)
	_apply_y_sort()
	_draw_edges()
	_draw_warnings()
	_draw_badges()
	_update_roster_panel()
	_update_guide()
	_update_threat()
	_update_party_cap()
	_update_prep_buttons()
	if not rr.unplaced_ids(run).is_empty():
		_banner.text = T("run_place_hint") + "  " + T("run_need_place")
	elif swap_source_id != "":
		_banner.text = T("pr8_swap_pick")
	elif acc_pick_for != "" or weapon_pick_for != "":
		_banner.text = T("pr8_acc_pick") if acc_pick_for != "" else T("pr8_weapon_pick")
	elif message != "":
		_banner.text = message
	elif bool(run.get("verify", false)):
		_banner.text = T("pr8_verify_banner")
	else:
		_banner.text = T("run_prep_hint")


func _spawn_enemies_preview(enc_id: String) -> void:
	var enc: Dictionary = {}
	for e in d["encounters"]:
		if e["id"] == enc_id:
			enc = e
	if enc.is_empty():
		return
	var thr_hp: Dictionary = {}
	for te in preview.get("threat", {}).get("enemies", []):
		thr_hp[str(te["slot_id"])] = int(te["hp"])
	for i in range(enc["enemies"].size()):
		var en: Dictionary = enc["enemies"][i]
		var v := _make_enemy_view("pe_%d" % i, str(en["slot_id"]), str(en["enemy_id"]), _label_of("enemies", str(en["enemy_id"])))
		var hp: int = int(thr_hp.get(str(en["slot_id"]), 1))
		v.refresh({"hp": hp, "max_hp": hp, "shield": 0})


func _bubble_color(kind: String) -> Color:
	if kind == "impulsive_rage" or kind == "sociopath_crowded":
		return RED
	if kind == "sociopath_frenzy":
		return Color("#ff9a4a")
	if kind == "empath_lonely":
		return Color("#8fa3c8")
	return Color("#ffe08a")


func _edge_point(e: Dictionary) -> Vector2:
	var pa: Vector2 = _slot_tile_pos(str(e["a"]))
	var pb: Vector2 = _slot_tile_pos(str(e["b"]))
	var da: String = str(e["a"]).substr(1, 1)
	var db: String = str(e["b"]).substr(1, 1)
	if da == db:
		# 같은 줄(가로 이웃): 열 사이 가운데 · 그 줄 타일 top 에서 유닛 UI 밴드 사이 빈 줄
		var row: int = int(da) - 1
		var dy: float = float(EDGE_H_DY[clampi(row, 0, EDGE_H_DY.size() - 1)])
		return Vector2((pa.x + pb.x) * 0.5 + TILE.x * 0.5, minf(pa.y, pb.y) + dy)
	# 다른 줄(세로 이웃): 두 타일의 왼쪽 기준 오른쪽 통로(x + 135) · 두 타일 중심의 중간보다 살짝 위
	# PR8-a: 붐비는 열의 가로 엇갈림이 있어도 마커가 이름·HP 바와 배지 사이 통로에 서도록 왼쪽 타일을 기준으로 삼는다.
	return Vector2(minf(pa.x, pb.x) + EDGE_V_X, (pa.y + pb.y) * 0.5 + TILE.y * 0.5 + EDGE_V_DY)


func _line(a: Vector2, b: Vector2, color: Color, w: float, kind: String) -> void:
	var l := Line2D.new()
	l.add_point(a)
	l.add_point(b)
	l.width = w
	l.default_color = color
	l.set_meta("kind", kind)
	_line_layer.add_child(l)
	edge_nodes.append(l)


## PR8-b UI 대청소: 평소에는 연쇄 화살표·상극 X·경고 pill·상태 말풍선을 그리지 않는다.
## (규칙 판정·미리보기 데이터는 코어에 그대로 있고, 화면에는 캐릭터·그림자·얇은 HP 바와 정보 카드만 보여 준다.)
func _draw_edges() -> void:
	for n in edge_nodes:
		_free_node(n)
	edge_nodes.clear()


func _draw_warnings() -> void:
	for n in warn_nodes:
		_free_node(n)
	warn_nodes.clear()


func _draw_badges() -> void:
	for n in badge_labels:
		_free_node(n)
	badge_labels.clear()
	if _badge_box == null or screen == "BATTLE":
		return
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
		_label(pill, "★ " + str(b["label"]), 13, Color("#eaf2ff"))
		_badge_box.add_child(pill)
		badge_labels.append(pill)


## PR8-b: 준비 화면 머리 — 좌측 상단 대원 칩(작게) + 선택한 대원의 고정 정보 카드 1칸(상단 오른쪽) + 카드 안 버튼.
func _update_roster_panel() -> void:
	for c in roster_buttons.values():
		_free_node(c)
	roster_buttons.clear()
	for c in acc_pick_buttons.values():
		_free_node(c)
	acc_pick_buttons.clear()
	for c in weapon_pick_buttons.values():
		_free_node(c)
	weapon_pick_buttons.clear()
	if swap_button != null:
		_free_node(swap_button)
		swap_button = null
	if acc_button != null:
		_free_node(acc_button)
		acc_button = null
	for i in range(run["roster"].size()):
		var u0: Dictionary = run["roster"][i]
		var eid: String = str(u0["entity_id"])
		var sid: String = str(_slot_of_entity.get(eid, ""))
		var txt: String
		if _is_pr8_unit(u0):
			var nm0: String = _unit_name(u0)
			if nm0 != "":
				txt = T("pr8_roster_chip_name", {"s": _slot_display(sid), "n": nm0})
			else:
				txt = T("pr8_roster_chip", {"s": _slot_display(sid), "t": _talent_label(u0)})
		else:
			txt = "%s · %s" % [_slot_display(sid), _label_of("classes", str(u0["class_id"]))]
		var col: int = i % ROSTER_CHIP_COLS
		var row: int = int(floor(float(i) / float(ROSTER_CHIP_COLS)))
		var b := _compact_button(_content, txt, Vector2(ROSTER_CHIP_X0 + float(col) * ROSTER_CHIP_DX, ROSTER_CHIP_Y0 + float(row) * ROSTER_CHIP_DY), Vector2(ROSTER_CHIP_W, ROSTER_CHIP_H), 11, select_entity.bind(eid))
		b.toggle_mode = true
		b.button_pressed = eid == selected_id or swap_source_id == eid
		b.name = "Roster_" + eid
		b.z_index = 22
		roster_buttons[eid] = b
	var sel_u: Dictionary = _r_of(selected_id) if selected_id != "" else {}
	var has_sel: bool = not sel_u.is_empty()
	if card_panel != null:
		card_panel.visible = has_sel
	if card_title != null:
		card_title.visible = has_sel
	if not has_sel:
		acc_pick_for = ""
		weapon_pick_for = ""
		_info.position = CARD_POS + Vector2(10, 12)
		_info.size = Vector2(CARD_SIZE.x - 20, 44)
		_info.text = _detail_text()
		return
	var sid2: String = str(_slot_of_entity.get(selected_id, ""))
	var nm_sel: String = _unit_name(sel_u)
	if nm_sel != "" and _is_pr8_unit(sel_u):
		card_title.text = T("pr8_card_title_name", {"s": _slot_display(sid2), "n": nm_sel, "r": _class_display(sel_u), "t": _talent_label(sel_u)})
	else:
		card_title.text = T("pr8_card_title", {"s": _slot_display(sid2), "r": _class_display(sel_u),
			"t": _talent_label(sel_u) if _is_pr8_unit(sel_u) else _label_of("races", str(sel_u.get("race_id", "")))})
	_info.position = CARD_POS + Vector2(14, 30)
	_info.size = Vector2(CARD_SIZE.x - 28, 124)
	_info.text = _detail_text()
	if not _is_pr8_unit(sel_u):
		return
	var verify: bool = bool(run.get("verify", false))
	var phase_ok: bool = str(run["phase"]) == "PREPARE"
	var btn_y: float = CARD_POS.y + CARD_SIZE.y - 42.0
	var btn_x: float = CARD_POS.x + 14.0
	# 1) 검증 모드 무기 고르기(무기만 교체)
	if weapon_pick_for == selected_id:
		var ws: Array = rr.weapon_ids
		var bw: float = (CARD_SIZE.x - 28.0 - 4.0 * float(ws.size() - 1)) / float(ws.size())
		for i in range(ws.size()):
			var w: String = str(ws[i])
			var wb := _compact_button(_content, _label_of("weapons", w), Vector2(btn_x + float(i) * (bw + 4.0), btn_y), Vector2(bw, 38), 13, pick_weapon.bind(w))
			wb.toggle_mode = true
			wb.button_pressed = w == str(sel_u["gear"]["weapon_id"])
			wb.name = "WeaponPick_" + w
			wb.z_index = 22
			weapon_pick_buttons[w] = wb
		return
	# 2) 장신구 고르기(가진 것 + 지금 장착 중인 것 + 없음)
	if acc_pick_for == selected_id:
		var opts: Array = [""]
		var cur_acc: String = str(sel_u.get("accessory_id", ""))
		for a in rr.accessory_ids():
			if a == cur_acc or run.get("accessories", []).has(a):
				if not opts.has(a):
					opts.append(str(a))
		var n: int = opts.size()
		var bw2: float = (CARD_SIZE.x - 28.0 - 4.0 * float(n - 1)) / float(n)
		for i in range(n):
			var aid: String = str(opts[i])
			var lab: String = T("pr8_acc_none_btn") if aid == "" else _acc_label(aid)
			var ab := _compact_button(_content, lab, Vector2(btn_x + float(i) * (bw2 + 4.0), btn_y), Vector2(bw2, 38), 11, pick_accessory.bind(aid))
			ab.toggle_mode = true
			ab.button_pressed = aid == cur_acc
			ab.name = "AccPick_" + (aid if aid != "" else "none")
			ab.z_index = 22
			acc_pick_buttons[aid] = ab
		return
	# 3) 평소: [무기 맞바꾸기(검증 모드: 무기 바꾸기)] [장신구 바꾸기]
	var sb_text: String
	if verify:
		sb_text = T("pr8_weapon_pick")
	else:
		sb_text = T("pr8_swap_pick") if swap_source_id == selected_id else T("pr8_swap_btn")
	swap_button = _compact_button(_content, sb_text, Vector2(btn_x, btn_y), Vector2(186, 38), 12, toggle_swap_mode)
	swap_button.name = "SwapButton"
	swap_button.z_index = 22
	if not phase_ok:
		swap_button.disabled = true
	acc_button = _compact_button(_content, T("pr8_acc_btn"), Vector2(btn_x + 194, btn_y), Vector2(186, 38), 12, toggle_acc_picker)
	acc_button.name = "AccButton"
	acc_button.z_index = 22
	if not phase_ok:
		acc_button.disabled = true


## PR8-c: 준비 화면 안내 문구 — 초기 장신구가 아직 가방에 있을 때 1줄.
func _guide_text() -> String:
	if run == null or bool(run.get("verify", false)):
		return ""
	if int(run.get("cleared_count", 0)) != 0:
		return ""
	var bag: Array = run.get("accessories", [])
	if bag.is_empty():
		return ""
	var start_acc: String = str(run.get("starter_accessory", ""))
	if start_acc != "" and not bag.has(start_acc):
		return ""
	return T("pr8_guide_accessory")


func _update_guide() -> void:
	guide_text = _guide_text()
	if guide_text == "":
		if guide_label != null and is_instance_valid(guide_label):
			guide_label.visible = false
		return
	if guide_label == null or not is_instance_valid(guide_label):
		guide_label = _label(_content, guide_text, 15, GOLD, Vector2(ROSTER_CHIP_X0, 0), 610, 24)
		guide_label.name = "GuideLabel"
		guide_label.z_index = 22
		guide_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.95))
		guide_label.add_theme_constant_override("outline_size", 3)
	var rows: int = int(ceil(float(run["roster"].size()) / float(ROSTER_CHIP_COLS)))
	guide_label.position = Vector2(ROSTER_CHIP_X0, ROSTER_CHIP_Y0 + float(maxi(rows, 1)) * ROSTER_CHIP_DY + 2.0)
	guide_label.text = guide_text
	guide_label.visible = true


## PR8-b 정보 카드 본문: 소질·성향·직업·[무기][장신구]·숙련·전직 조건 힌트(이름 숨김).
func _detail_text() -> String:
	if selected_id == "" or _r_of(selected_id).is_empty():
		return T("pr8_card_hint")
	var u: Dictionary = _r_of(selected_id)
	if _is_pr8_unit(u):
		var wid: String = str(u["gear"]["weapon_id"])
		var gs: Dictionary = rr.gear_summary(str(u["class_id"]), u["gear"])
		var acc_id: String = str(u.get("accessory_id", ""))
		var lines: Array = []
		lines.append(T("pr8_detail_talent", {"t": _talent_label(u), "d": _talent_desc(u)}))
		lines.append(T("pr8_role_line", {"r": _class_display(u)}) + " · " + T("run_unit_pers", {"p": _label_of("personalities", str(u["personality_id"]))}) + " · " + T("pr8_slots_line", {"w": _label_of("weapons", wid), "a": _acc_label(acc_id)}))
		if acc_id != "":
			lines.append(_acc_desc(acc_id))
		var stat4: String = ""
		for pu in preview.get("units", []):
			if str(pu["id"]) == selected_id:
				stat4 = " · 최대 HP %d · 공격 %d%% · 기본 %d · 스킬 %d" % [int(pu["max_hp"]), int(pu["atk_pct"]), int(pu["pred_basic"]), int(pu["pred_skill"])]
		lines.append(T("pr8_mastery_line", {"w": _label_of("weapons", wid), "n": _mastery_of(u, wid)}) + " · 경험 %d · 등급 %d" % [int(gs["xp"]), int(gs["g"])] + stat4)
		var hints: Array = rr.class_hint_lines(u)
		if hints.is_empty():
			lines.append(T("pr8_class_hint_title") + " — " + T("pr8_class_none"))
		else:
			for h in hints:
				if bool(h["unlocked"]):
					lines.append(str(h["text"]))
				else:
					lines.append(T("pr8_class_hint_title") + " — " + str(h["text"]))
		return "\n".join(lines)
	var gs2: Dictionary = rr.gear_summary(str(u["class_id"]), u["gear"])
	var opts: Array = []
	for w in rr.weapon_ids:
		if int(u["gear"]["options"].get(w, 0)) > 0:
			opts.append("%s +%d" % [_label_of("weapons", w), int(u["gear"]["options"][w])])
	var line: String = "%s · %s\n%s\n%s\n경험 %d · 등급 %d\n옵션 %s" % [_label_of("races", str(u["race_id"])), _label_of("classes", str(u["class_id"])),
		T("run_unit_pers", {"p": _label_of("personalities", str(u["personality_id"]))}), T("run_unit_weapon", {"w": _gear_name_line(u)}),
		int(gs2["xp"]), int(gs2["g"]), "없음" if opts.is_empty() else ", ".join(opts)]
	for pu in preview.get("units", []):
		if str(pu["id"]) == selected_id:
			line += "\n최대 HP %d · 공격 %d%%\n기본 %d · 스킬 %d" % [int(pu["max_hp"]), int(pu["atk_pct"]), int(pu["pred_basic"]), int(pu["pred_skill"])]
	return line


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
		int(t["enemy_hp_pct"]) * int(t["region_hp_pct"]) * int(t.get("hp_mult_pct", 100)) / 10000,
		int(t["enemy_damage_pct"]) * int(t["region_damage_pct"]) * int(t.get("dmg_mult_pct", 100)) / 10000,
		int(t["total_hp"]), "·".join(hps), "·".join(basics), "·".join(specials)]


func _update_party_cap() -> void:
	if party_cap_label != null:
		party_cap_label.text = T("run_party_cap", {"n": rr.party_cap(run)})


func _update_prep_buttons() -> void:
	var ready: bool = rr.all_placed(run)
	auto_button.disabled = false
	start_button.disabled = not ready
	start_button.text = T("run_start")


func _on_cell_input(event: InputEvent, sid: String) -> void:
	if screen != "PREP":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press_cell(sid)


func select_entity(eid: String) -> void:
	if screen != "PREP":
		return
	if swap_source_id != "":
		if eid != swap_source_id:
			_do_swap(swap_source_id, eid)
			return
		swap_source_id = ""
	selected_id = "" if selected_id == eid else eid
	acc_pick_for = ""
	weapon_pick_for = ""
	_sfx("click")
	message = ""
	_refresh_prep()


## PR8-a 무기 맞바꾸기 모드 켜기/끄기. PR8-b: 검증 모드에서는 무기 고르기(무기만 교체) 열기/닫기.
func toggle_swap_mode() -> void:
	if screen != "PREP" or selected_id == "":
		return
	if bool(run.get("verify", false)):
		weapon_pick_for = "" if weapon_pick_for == selected_id else selected_id
		acc_pick_for = ""
		message = ""
		_sfx("click")
		_refresh_prep()
		return
	swap_source_id = "" if swap_source_id == selected_id else selected_id
	acc_pick_for = ""
	message = ""
	_sfx("click")
	_refresh_prep()


## PR8-b: 장신구 고르기 열기/닫기.
func toggle_acc_picker() -> void:
	if screen != "PREP" or selected_id == "":
		return
	acc_pick_for = "" if acc_pick_for == selected_id else selected_id
	weapon_pick_for = ""
	swap_source_id = ""
	message = ""
	_sfx("click")
	_refresh_prep()


## PR8-b: 고른 장신구를 선택한 대원에게 장착(빈 문자열이면 해제).
func pick_accessory(acc_id: String) -> bool:
	if screen != "PREP" or selected_id == "":
		return false
	var u: Dictionary = _r_of(selected_id)
	if u.is_empty():
		return false
	var who: String = _talent_label(u) if _is_pr8_unit(u) else selected_id
	var r: Dictionary = rr.equip_accessory(run, selected_id, acc_id)
	if not r["ok"]:
		message = str(r["errors"][0]["message"])
		_refresh_prep()
		return false
	acc_pick_for = ""
	message = T("pr8_acc_done", {"who": who, "a": _acc_label(acc_id) if acc_id != "" else T("pr8_slot_empty")})
	_save()
	_sfx("click")
	_refresh_prep()
	return true


## PR8-b(검증 모드): 선택한 대원의 무기를 바꿔요.
func pick_weapon(w: String) -> bool:
	if screen != "PREP" or selected_id == "":
		return false
	var u: Dictionary = _r_of(selected_id)
	if u.is_empty():
		return false
	var who: String = _talent_label(u) if _is_pr8_unit(u) else selected_id
	var r: Dictionary = rr.set_weapon_verify(run, selected_id, w)
	if not r["ok"]:
		message = str(r["errors"][0]["message"])
		_refresh_prep()
		return false
	weapon_pick_for = ""
	message = T("pr8_weapon_done", {"who": who, "w": _label_of("weapons", w)})
	_save()
	_sfx("click")
	_refresh_prep()
	return true


## 선택한 대원과 다른 대원의 무기를 맞바꿔요(테스트·버튼 공용).
func swap_weapon_with(other_id: String) -> bool:
	if screen != "PREP" or selected_id == "":
		return false
	return _do_swap(selected_id, other_id)


func _do_swap(eid_a: String, eid_b: String) -> bool:
	var a_before: Dictionary = _r_of(eid_a)
	var b_before: Dictionary = _r_of(eid_b)
	var ta: String = _talent_label(a_before) if not a_before.is_empty() else eid_a
	var tb: String = _talent_label(b_before) if not b_before.is_empty() else eid_b
	var r: Dictionary = rr.swap_weapons(run, eid_a, eid_b)
	swap_source_id = ""
	acc_pick_for = ""
	weapon_pick_for = ""
	if not r["ok"]:
		message = str(r["errors"][0]["message"])
		_refresh_prep()
		return false
	message = T("pr8_swap_done", {"a": ta, "b": tb, "ra": str(r["a"]["label"]), "rb": str(r["b"]["label"])})
	selected_id = eid_a
	_save()
	_sfx("click")
	_refresh_prep()
	return true


## 칸 클릭: 아무도 고르지 않았으면 그 칸의 대원을 고르고, 골랐으면 그 칸으로 이동(빈 칸)·맞교환(점유 칸).
func press_cell(sid: String) -> void:
	if screen != "PREP":
		return
	_sfx("click")
	var occupant = run["slots"].get(sid, null)
	if swap_source_id != "":
		if occupant != null and str(occupant) != swap_source_id:
			_do_swap(swap_source_id, str(occupant))
			return
		if occupant != null and str(occupant) == swap_source_id:
			swap_source_id = ""
			selected_id = ""
			_refresh_prep()
			return
	if selected_id == "":
		if occupant != null:
			selected_id = str(occupant)
		_refresh_prep()
		return
	if occupant != null and str(occupant) == selected_id:
		selected_id = ""
		_refresh_prep()
		return
	var r: Dictionary = rr.place(run, selected_id, sid)
	if not r["ok"]:
		message = str(r["errors"][0]["message"])
		_refresh_prep()
		_banner.text = message
		return
	message = ""
	selected_id = ""
	_refresh_prep()


func auto_place() -> void:
	if screen != "PREP":
		return
	rr.auto_place(run)
	selected_id = ""
	message = ""
	_sfx("click")
	_refresh_prep()


# ───────────────────────── 전투 ─────────────────────────

func start_battle() -> void:
	if screen != "PREP":
		return
	if not rr.all_placed(run):
		_set_message(T("run_need_place"))
		return
	var b: Dictionary = rr.begin_battle(run)
	if not b["ok"]:
		_set_message("전투를 시작할 수 없어요: %s" % str(b["errors"][0]["message"]))
		return
	runner = b["runner"]
	screen = "BATTLE"
	_topbar("BATTLE")
	played_events = 0
	seen_types.clear()
	_acc = 0.0
	selected_id = ""
	message = ""
	_clear_views()
	_clear_overlays()
	inspect_id = ""
	inspect_arrow = null
	inspect_target_ids = []
	swap_prompt_open = false
	swap_pick_first = ""
	_melee_pending_ids.clear()
	_popup_slots.clear()
	_popup_rr.clear()
	pvfx_played.clear()
	white_flash_count = 0
	for u in runner.allies:
		var v: UnitView = _make_ally_view(str(u["id"]), str(u["slot_id"]))
		v.refresh(u)
		_apply_bubble(u)
		_wire_battle_click(v, str(u["id"]))
	for u in runner.enemies:
		var ev: UnitView = _make_enemy_view(str(u["id"]), str(u["slot_id"]), str(u["enemy_id"]), _label_of("enemies", str(u["enemy_id"])))
		ev.refresh(u)
		_wire_battle_click(ev, str(u["id"]))
	_apply_y_sort()
	preview = pv.build_preview(run["roster"], rr.placed_slots(run), rr.meta_args(run), rr.encounter_id_for(run))
	_slot_of_entity.clear()
	for sid in rr.slot_ids:
		var eid = run["slots"].get(sid, null)
		if eid != null:
			_slot_of_entity[str(eid)] = sid
	_draw_edges()
	_draw_warnings()
	for c in roster_buttons.values():
		_free_node(c)
	roster_buttons.clear()
	for c in acc_pick_buttons.values():
		_free_node(c)
	acc_pick_buttons.clear()
	for c in weapon_pick_buttons.values():
		_free_node(c)
	weapon_pick_buttons.clear()
	for c in badge_labels:
		_free_node(c)
	badge_labels.clear()
	if _badge_box != null:
		_badge_box.visible = false
	if card_panel != null:
		card_panel.visible = false
	if card_title != null:
		card_title.visible = false
	if guide_label != null and is_instance_valid(guide_label):
		guide_label.visible = false
	if _info != null:
		_info.text = ""
		_info.visible = false
	if _threat != null:
		_threat.visible = false
	if swap_button != null:                     # PR8-a: 무기 맞바꾸기 버튼은 준비 화면 전용
		_free_node(swap_button)
		swap_button = null
	if acc_button != null:
		_free_node(acc_button)
		acc_button = null
	swap_source_id = ""
	acc_pick_for = ""
	weapon_pick_for = ""
	for sid in cell_frames.keys():               # PR6: 전투 중에는 6칸 격자(표)를 숨긴다. cells(좌표·클릭 로직)는 유지.
		cell_frames[sid].visible = false
		if cells.has(sid):
			cells[sid].visible = false
	start_button.visible = false
	auto_button.visible = false
	if party_cap_label != null:
		party_cap_label.visible = false   # 최대 인원은 준비 화면 전용
	_banner.text = T("pr8_run_battling")
	_popup_seq = 0
	_update_swap_toggle_button(true)
	_sfx("click")
	if runner.has_method("set_swap_enabled"):
		runner.set_swap_enabled(rr.swap_once_of(run))


## PR8-b 대청소: 전투 중에는 상태 문구 pill 을 띄우지 않는다(엔진 상태는 preview/core 그대로).
func _apply_bubble(u: Dictionary) -> void:
	if not views.has(u["id"]):
		return
	var v: UnitView = views[u["id"]]
	v.clear_solo_badge()
	bubble_labels.erase(u["id"])


func _process(delta: float) -> void:
	if screen != "BATTLE" or runner == null:
		return
	if swap_prompt_open or runner.awaiting_swap:
		return   # PR9-a: 1R 자리 교체 선택을 기다리는 동안 전투 재생을 멈춘다
	if _hitstop_cd > 0.0:
		_hitstop_cd -= delta
	if _heavy_cd > 0.0:
		_heavy_cd -= delta
	if hitstop_left > 0.0:
		hitstop_left -= delta     # 히트스톱: 재생(_acc 누적)만 멈춘다. advance_ticks(n) 는 영향받지 않는다.
		return
	_acc += delta * speed
	var guard := 0
	while _acc >= _tick_len and screen == "BATTLE" and guard < 8:
		_acc -= _tick_len
		guard += 1
		advance_ticks(1)


## 테스트·재생 공용: n 틱 진행하고 그 틱의 이벤트를 화면에 반영한다(배속과 무관한 정수 틱).
## PR9-a: 1R 종료로 자리 교체를 기다리면(awaiting_swap) 멈추고 선택 패널을 띄운다. 선택 후이어야 다시 진행된다.
func advance_ticks(n: int) -> void:
	for _i in range(n):
		if runner == null or runner.finished:
			break
		if runner.awaiting_swap or swap_prompt_open:
			break
		runner.step_tick()
		_consume(runner.events.slice(played_events))
		played_events = runner.events.size()
		if screen != "BATTLE":
			break
		for u in runner.allies:
			if views.has(u["id"]):
				views[u["id"]].refresh(u)
				_apply_bubble(u)
		for u in runner.enemies:
			if views.has(u["id"]):
				views[u["id"]].refresh(u)
	if runner != null and screen == "BATTLE":
		if runner.awaiting_swap and not swap_prompt_open:
			_show_swap_prompt()
		elif swap_prompt_open and not runner.awaiting_swap:
			_close_swap_prompt()
		if inspect_id != "":
			_update_inspect()


func _consume(evs: Array) -> void:
	var batch_motion: Dictionary = {}
	for e in evs:
		var t: String = str(e["event_type"])
		seen_types[t] = int(seen_types.get(t, 0)) + 1
		var actor = e["actor_id"]
		var target = e["target_id"]
		match t:
			"round_phase":
				pass
			"round_start":
				var rnd: int = int(e["payload"].get("round", 1))
				_banner.text = T("pr9_banner_r1") if rnd == 1 else T("pr9_banner_r2")
			"shield_protect":
				# PR9-a: 방패 후열 보호 활성 — 보호받는 후열마다 짧은 방패막 이펙트, 방패에게 `후열 보호` 한 줄
				if bool(e["payload"].get("active", false)):
					for pid in e["payload"].get("protected_ids", []):
						if views.has(str(pid)):
							_fx_pvfx("aegis-ward", _tile_center(str(pid)) + Vector2(0, 12), 0.7, 0.32)
					if actor != null and views.has(str(actor)):
						_float_at(T("pr9_protect_float"), str(actor), Color("#8fe3ff"), 16)
			"mana_charge":
				if actor != null and views.has(str(actor)):
					var mc: Vector2 = _tile_center(str(actor))
					_fx_pvfx("magic-circle", mc + Vector2(0, 30), 0.95, 0.5)
					views[str(actor)].set_charged(true)
					views[str(actor)].play_punch()
					_float_at(T("pr9_charge_float"), str(actor), Color("#c9a8ff"), 20)
					_sfx("magic")
			"swap_decision":
				if str(e["payload"].get("outcome", "")) == "swap" and actor != null and views.has(str(actor)):
					_float_at(T("pr9_swap_done_float"), str(actor), GOLD, 20)
			"skill_cast", "basic_cast", "enemy_basic_cast":
				if actor != null and target != null and views.has(actor) and views.has(target):
					var heal_only: bool = t == "skill_cast" and int(e["raw_coeff_or_fixed"]) <= 0 and int(e["payload"].get("heal_coeff", 0)) > 0
					if not batch_motion.has(str(actor)):
						batch_motion[str(actor)] = true
						_play_cast_motion(str(actor), str(target), heal_only)
					if t != "enemy_basic_cast":
						_sfx(_skill_sfx(str(actor)))
					if bool(e["payload"].get("burst", false)):
						views[str(actor)].set_charged(false)
			"enemy_special_cast":
				# PR6: 적 특수도 같은 돌진/투사체 연출(첫 대상 방향). 판정은 읽지 않고 payload.target_ids 만 본다.
				var tids: Array = e["payload"].get("target_ids", [])
				if actor != null and not tids.is_empty() and views.has(actor) and views.has(str(tids[0])):
					if not batch_motion.has(str(actor)):
						batch_motion[str(actor)] = true
						_play_cast_motion(str(actor), str(tids[0]), false)
			"damage":
				if target != null and views.has(target):
					var tid_s: String = str(target)
					var tv: UnitView = views[tid_s]
					var dmg_v: int = int(e["damage"])
					var outcome: String = str(e.get("outcome", ""))
					var burst: bool = bool(e["payload"].get("burst", false))
					var dir := Vector2.ZERO
					if actor != null and views.has(str(actor)):
						dir = _tile_center(tid_s) - _tile_center(str(actor))
					var heavy: bool = _is_heavy_hit(e, tid_s) or burst
					var kb: float = 0.0
					if heavy:
						kb = 14.0 if burst else 9.0
					elif dmg_v > 0:
						kb = 5.0
					# PR9-a: 1프레임 화이트 실루엣 + 약한 넉백(피격 방향) + 붉은 틴트
					if kb > 0.0:
						tv.play_hit(dir, kb)
					else:
						tv.play_hit(dir if dir.length() > 0.01 else Vector2.RIGHT, 1.0)
					white_flash_count += 1
					if _melee_pending and actor != null and views.has(str(actor)):
						var a_id: String = str(actor)
						if _melee_pending_ids.is_empty() or _melee_pending_ids.has(a_id):
							_fx_slash(a_id, tid_s)
							_request_hitstop()
							_melee_pending_ids.erase(a_id)
							if _melee_pending_ids.is_empty():
								_melee_pending = false
					if heavy:
						_request_hitstop()
						var pr9_on: bool = runner != null and bool(runner.get("_pr9"))
						_fx_heavy(str(actor) if actor != null and views.has(str(actor)) else "", tid_s, pr9_on and (burst or outcome == "skill" or outcome == "counter"))
					# PVFX Foundry CC0 히트 이펙트 — 히트 프레임과 같은 순간(프레임 동기)
					if burst:
						_fx_pvfx("arcane-burst", _tile_center(tid_s) + Vector2(0, -4), 1.0)
					elif outcome == "counter":
						_fx_pvfx("counter-hit-burst", _tile_center(tid_s) + Vector2(0, -4), 1.0)
					elif heavy:
						_fx_pvfx("crit-hit", _tile_center(tid_s) + Vector2(0, -6), 1.0)
					elif dmg_v > 0 or outcome == "basic" or outcome == "enemy_basic":
						_fx_pvfx("hit-spark", _tile_center(tid_s) + Vector2(0, -6), 0.9)
					var txt := "-%d" % dmg_v if dmg_v > 0 else "막음"
					_float_at(txt, tid_s, Color("#ff8a7a") if not tv.is_enemy else Color("#ffffff"), 20)
					if burst:
						_float_at(T("pr9_burst_float"), tid_s, Color("#ffb0ff"), 22)
			"heal":
				if target != null and views.has(target):
					# 실제 회복량은 payload.healed(없으면 amount). 0 이면 팝업만 생략.
					var healed: int = int(e["payload"].get("healed", e["payload"].get("amount", 0)))
					_fx_heal(str(target), healed)
					if healed > 0:
						_fx_pvfx("healing-circle", _tile_center(str(target)) + Vector2(0, 24), 0.8, 0.45)
					_sfx("heal_cast")
			"shield", "shield_kept":
				if target != null and views.has(target):
					# PR8-a: 보호막 합산 상한 20% — 실제 증가분이 있을 때만 띄운다.
					var gained_s: int = int(e["payload"].get("gained", int(e["raw_coeff_or_fixed"])))
					if gained_s > 0:
						_float_at("막 +%d" % gained_s, str(target), Color("#7fd0ff"), 18)
						_fx_pvfx("aegis-ward", _tile_center(str(target)) + Vector2(0, 8), 0.85, 0.4)
						_sfx("shield")
			"talent_trigger":
				if actor != null and views.has(str(actor)):
					if str(e["payload"].get("effect", "")) == "counter":
						_float_at(T("pr9_counter_float"), str(actor), Color("#ffb066"), 20)
					else:
						_float_at(str(ui["pr8_talent_trigger"]), str(actor), GOLD, 20)
			"accessory_trigger":
				# PR8-b 연쇄 장신구 발동 — 짧은 한글 1줄 팝업만 잠깐 띄운다
				var pk: String = str(e["payload"].get("popup_key", ""))
				var ptxt: String = str(ui.get(pk, ""))
				if ptxt != "" and actor != null and views.has(str(actor)):
					_float_at(ptxt, str(actor), Color("#ffe08a"), 20)
					views[str(actor)].play_punch()
					var ae: String = str(e["payload"].get("effect", ""))
					if ae == "mark_bonus_damage" or ae == "break_bonus_damage" or ae == "taken_bonus_damage":
						if target != null and views.has(str(target)) and views.has(str(actor)):
							_chain_light(str(actor), str(target))
					_sfx("chain" if ae != "heal_shield" and ae != "shield_mark" and ae != "kill_heal" else "shield")
			"mark_applied":
				if target != null and views.has(str(target)):
					_float_at(str(ui["pr8_mark_applied"]), str(target), Color("#c9a8ff"), 18)
			"mark_consumed":
				if target != null and views.has(str(target)):
					_float_at(str(ui["pr8_mark_consumed"]), str(target), GOLD, 20)
			"reaction":
				if actor != null and target != null and views.has(actor) and views.has(target):
					_chain_light(str(actor), str(target))
					views[actor].play_reaction_jump()
					views[actor].play_punch()
					_sfx("chain")
					_float_at("연쇄!", str(actor), Color("#ffe08a"), 18)
			"status":
				if actor != null and e["outcome"] == "on":
					_float_at(str(e["payload"].get("text", "")), str(actor), Color("#ffe08a"), 18)
			"rage":
				if actor != null:
					_float_at(str(ui["impulsive_rage"]), str(actor), RED, 24)
			"cautious_guard":
				if actor != null:
					_float_at(str(ui["cautious_guard"]), str(actor), Color("#7fd0ff"), 20)
					_sfx("shield")
			"tactical_escape":
				if actor != null:
					_float_at(str(ui["tactical_escape"]), str(actor), GOLD, 24)
			"ko":
				if target != null and views.has(target):
					views[target].refresh({"hp": 0, "max_hp": 1, "shield": 0})
					views[target].set_charged(false)
			"result":
				_finish_battle(str(e["outcome"]))


## 시전 모션: 근접이면 대상 코앞까지 깊게 돌진 + 잔상, 원거리면 짧은 반동 + 투사체. 연출 전용(판정 불변).
func _play_cast_motion(actor_id: String, target_id: String, heal_only: bool) -> void:
	var av: UnitView = views[actor_id]
	var style: String = _attack_style(actor_id)
	var adir: Vector2 = UnitView.attack_direction(av.is_enemy, _tile_center(actor_id), _tile_center(target_id))
	if heal_only:
		return
	if style == "melee":
		var dash: float = _melee_dash(actor_id, target_id)
		av.play_attack(adir, dash)
		_lift_view(av)
		_fx_afterimages(actor_id, adir, dash)
		_melee_pending = true
		if not _melee_pending_ids.has(actor_id):
			_melee_pending_ids.append(actor_id)
	else:
		av.play_attack(adir, RANGED_RECOIL, RANGED_TILT_DEG)   # 원거리: 짧은 반동 + 투사체
		_fire_projectile(actor_id, target_id, style)


## 근접 돌진 거리(px): 타일 중심 간 거리에서 타일 폭 85% 를 뺀 값(대상 코앞), MELEE_DASH_MIN..MAX 로 제한.
func _melee_dash(actor_id: String, target_id: String) -> float:
	var dist: float = _tile_center(actor_id).distance_to(_tile_center(target_id))
	return clampf(dist - TILE.x * MELEE_STOP_FRAC, MELEE_DASH_MIN, MELEE_DASH_MAX)


## 돌진하는 타일이 같은 줄 동료 타일에 가리지 않게 잠깐 맨 앞으로(z_index 39 → 0.25초 뒤 Y-Sort z 복원).
func _lift_view(v: UnitView) -> void:
	var base: int = int(v.get_meta("ysort_z", YSORT_Z_BASE))
	v.z_index = YSORT_LIFT_Z
	var tw: Tween = v.create_tween()
	tw.tween_interval(0.25)
	tw.tween_callback(func(): v.z_index = base)


## 강타 판정(순수 연출 · 규칙 아님): 특수 공격 · 치명타/처치(hp_after 0) · 대상 최대 HP 의 HEAVY_HP_PCT% 이상 한 방.
func _is_heavy_hit(e: Dictionary, target_id: String) -> bool:
	var oc: String = str(e.get("outcome", ""))
	var dmg: int = int(e.get("damage", 0))
	if not HEAVY_OUTCOMES.has(oc) or dmg <= 0 or not views.has(target_id):
		return false
	if oc == "skill" or oc == "enemy_special":
		return true
	var after = e.get("hp_after", null)
	if after != null and int(after) <= 0:
		return true
	var max_hp: float = (views[target_id] as UnitView).max_hp_value()
	return float(dmg * 100) >= max_hp * float(HEAVY_HP_PCT)


## 공격 연출 종류: "melee" / "bow" / "staff". 아군은 무기, 적은 ENEMY_RANGED 로 정한다(연출 전용).
func _attack_style(actor_id: String) -> String:
	if runner == null:
		return "melee"
	var u: Dictionary = runner.get_unit(actor_id)
	if u.is_empty():
		return "melee"
	if u.has("enemy_id"):
		return str(ENEMY_RANGED.get(str(u["enemy_id"]), "melee"))
	match str(u.get("weapon_id", "")):
		"bow":
			return "bow"
		"staff":
			return "staff"
	return "melee"


func _skill_sfx(actor_id: String) -> String:
	var u: Dictionary = runner.get_unit(actor_id)
	match str(u.get("weapon_id", "")):
		"bow":
			return "bow"
		"staff":
			return "magic"
		"shield":
			return "shield"
	return "sword"


func _finish_battle(res: String) -> void:
	_close_swap_prompt()
	_clear_inspect_ui()
	screen = "RESULT"
	outcome = res
	result_text = str(ui["result_" + res])
	_result_label.text = result_text
	_sfx("win" if res == "WIN" or res == "ESCAPE" else "lose")
	var verify: bool = run != null and bool(run.get("verify", false))
	if verify:
		result_button.text = T("pr8_verify_retry")
		_banner.text = T("pr8_verify_win") if res == "WIN" else T("run_result_hint")
	else:
		var to_reward: bool = res == "WIN" and int(run["e"]) < rr.final_battle_no(run)
		var boss_win: bool = res == "WIN" and int(run["e"]) >= rr.final_battle_no(run)
		if to_reward:
			result_button.text = T("run_btn_reward")
		elif boss_win:
			result_button.text = T("pr8_boss_confirm_btn")
		else:
			result_button.text = T("run_btn_settle")
		# PR8-c: 첫 전투(승리) 종료 안내 — 무기 맞바꾸기 → 다른 전직 발견
		if res == "WIN" and int(run["e"]) == 1:
			_banner.text = T("pr8_guide_swap")
		else:
			_banner.text = T("run_result_hint")
	result_button.visible = true


## `보상 받기` / `보상 확정` / `정산 보기` / `다시 도전`: 전투 결과를 런에 반영하고 저장한다.
func apply_result() -> void:
	if screen != "RESULT" or runner == null:
		return
	_clear_fx()
	if bool(run.get("verify", false)):
		# PR8-b 검증 모드: 같은 전투·같은 씨앗 그대로 준비 화면으로 돌아가 장비만 바꿔 재도전
		rr.cancel_battle(run)
		runner = null
		outcome = ""
		message = ""
		_sfx("click")
		show_prep()
		return
	var f: Dictionary = rr.finish_battle(profile, run, outcome, runner.events)
	if not f["ok"]:
		_set_message(str(f["errors"][0]["message"]))
		return
	runner = null
	last_claim = {}
	_save()
	_sfx("click")
	var unlocked: Array = f.get("class_unlocked", [])
	if f["next"] == "REWARD":
		show_reward()
		_show_class_popup(unlocked)
	elif f["next"] == "BOSS_CHOICE":
		show_boss_choice(f)
		_show_class_popup(unlocked)
	else:
		show_settle(f)
		_show_class_popup(unlocked)


## PR8-b: 1차 전직 해금 팝업(`마검사 전직!` 등) — 화면 전환 뒤 잠깐 떠서 사라진다.
func _show_class_popup(unlocked: Array) -> void:
	if unlocked.is_empty() or _content == null:
		return
	class_popup_panel = _panel(_content, CLASS_POPUP_POS, CLASS_POPUP_SIZE, Color(0.07, 0.08, 0.14, 0.97), TH_GOLD_EDGE, 3)
	class_popup_panel.z_index = 80
	var y: float = 12.0
	for item in unlocked:
		var pk: String = str(item.get("popup_key", ""))
		var dd: Dictionary = item
		var l := _label(class_popup_panel, str(ui.get(pk, str(dd.get("label", "")) + " 전직!")), 26, TH_GOLD_BRIGHT, Vector2(14, y), CLASS_POPUP_SIZE.x - 28, 36)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		class_popup_labels.append(l)
		y += 36.0
		var dk: String = str(dd.get("desc_key", ""))
		var l2 := _label(class_popup_panel, str(ui.get(dk, "")), 13, INK, Vector2(14, y), CLASS_POPUP_SIZE.x - 28, 22)
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		class_popup_labels.append(l2)
		y += 28.0
	if class_popup_panel != null and class_popup_panel.tree_exited.is_connected(_on_class_popup_gone) == false:
		class_popup_panel.tree_exited.connect(_on_class_popup_gone.bind(class_popup_panel))
	var tw: Tween = class_popup_panel.create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(class_popup_panel, "modulate:a", 0.0, 0.4)
	tw.tween_callback(class_popup_panel.queue_free)


func _on_class_popup_gone(which) -> void:
	if class_popup_panel == which:
		class_popup_panel = null
		class_popup_labels.clear()


func _float(text: String, pos: Vector2, color: Color, size: int) -> void:
	if _fx_layer == null:
		return
	_fx_trim()
	var l := _label(_fx_layer, text, size, color, pos - Vector2(140, 0), FX_FLOAT_W)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.95))
	l.add_theme_constant_override("outline_size", 4)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", pos.y - 30, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


func _beam(from_id: String, to_id: String, color: Color) -> void:
	if _fx_layer == null:
		return
	_fx_trim()
	var l := Line2D.new()
	l.add_point(_tile_center(from_id))
	l.add_point(_tile_center(to_id))
	l.width = 5.0
	l.default_color = color
	_fx_layer.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 0.0, 0.45)
	tw.tween_callback(l.queue_free)


# ───────────────────────── 0원 코드 이펙트(PR4b) ─────────────────────────
## 전부 `_fx_layer` 자식이고 0.1~0.8초 안에 queue_free 된다. 판정·틱·이벤트 순서와 무관한 연출이다.

func fx_count() -> int:
	return 0 if _fx_layer == null else _fx_layer.get_child_count()


func _fx_ok() -> bool:
	return _fx_layer != null and _fx_layer.get_child_count() < FX_NODE_CAP


## 절대 상한: 오래된 이펙트부터 정리(재생을 오래 틀어도 노드가 누적되지 않는다).
func _fx_trim() -> void:
	if _fx_layer == null:
		return
	while _fx_layer.get_child_count() >= FX_HARD_CAP:
		var old: Node = _fx_layer.get_child(0)
		if old.has_meta("particle"):
			_particles_live = maxi(_particles_live - 1, 0)
		_free_node(old)


## 이펙트 노드의 수명: delay 뒤에 alpha 1→0 으로 fade_sec 동안 사라지고 해제된다.
func _fx_life(n: CanvasItem, fade_sec: float, delay: float = 0.0) -> Tween:
	var tw: Tween = n.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(n, "modulate:a", 0.0, fade_sec)
	tw.tween_callback(n.queue_free)
	return tw


func _clear_fx() -> void:
	_kill_battle_zoom()
	if _fx_layer != null:
		for c in _fx_layer.get_children():
			_free_node(c)
	_particles_live = 0
	hitstop_left = 0.0
	_melee_pending = false
	_melee_pending_ids.clear()
	_popup_slots.clear()
	_popup_rr.clear()


func _request_hitstop() -> void:
	if hitstop_left > 0.0 or _hitstop_cd > 0.0:
		return
	hitstop_left = HITSTOP_SEC * (0.5 if speed >= HITSTOP_FAST_SPEED else 1.0)
	_hitstop_cd = HITSTOP_GAP_SEC


## 돌진 잔상: 공격자 스프라이트 반투명 복사본 2장(출발 자리 · 돌진 중간 자리). 0.2초 안에 사라진다. TextureRect(Control)라 투사체(Node2D) 탐색과 섞이지 않는다.
func _fx_afterimages(actor_id: String, dir: Vector2, dash: float) -> void:
	if _fx_layer == null or not views.has(actor_id):
		return
	var av: UnitView = views[actor_id]
	var info: Dictionary = av.afterimage_info()
	if info.is_empty():
		return
	var rect: Rect2 = info["rect"]
	var nd: Vector2 = dir.normalized() if dir.length() > 0.01 else (Vector2.LEFT if av.is_enemy else Vector2.RIGHT)
	for i in range(2):
		if not _fx_ok():
			return
		var tr := TextureRect.new()
		tr.texture = info["texture"]
		tr.flip_h = bool(info["flip_h"])
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.size = rect.size
		tr.position = av.position + rect.position + nd * dash * (0.0 if i == 0 else 0.5)
		tr.self_modulate = AFTERIMAGE_TINT
		tr.modulate = Color(1, 1, 1, AFTERIMAGE_ALPHA)
		_fx_layer.add_child(tr)
		var tw: Tween = tr.create_tween()
		tw.tween_property(tr, "modulate:a", 0.0, AFTERIMAGE_SEC - 0.04 * float(i))
		tw.tween_callback(tr.queue_free)


## 강타 연출: 전장 레이어 미세 줌인(정확히 1.0 복원) + 짧은 감쇠 흔들림(정확히 0 복원). 최소 간격 HEAVY_FX_GAP_SEC(실시간, _process 로 감소).
## PR9-a strong=true(치명타·지팡이 충전 폭발): 흔들림 진폭만 STRONG_SHAKE_PX 로 더 강하게(줌·시간·간격은 그대로).
func _fx_heavy(actor_id: String, target_id: String, strong: bool = false) -> void:
	if _battle_fx_root == null or not views.has(target_id) or _heavy_cd > 0.0:
		return
	_heavy_cd = HEAVY_FX_GAP_SEC
	heavy_hit_count += 1
	_kill_battle_zoom()
	var tc: Vector2 = _tile_center(target_id)
	var ac: Vector2 = _tile_center(actor_id) if actor_id != "" and views.has(actor_id) else tc
	var root: Control = _battle_fx_root
	root.pivot_offset = (tc + ac) * 0.5
	var half: float = HEAVY_ZOOM_SEC * 0.5
	_zoom_tween = root.create_tween()
	_zoom_tween.tween_property(root, "scale", Vector2(HEAVY_ZOOM_SCALE, HEAVY_ZOOM_SCALE), half).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_zoom_tween.tween_property(root, "scale", Vector2.ONE, half).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_zoom_tween.tween_callback(func(): root.scale = Vector2.ONE)
	var amp: float = STRONG_SHAKE_PX if strong else HEAVY_SHAKE_PX
	var axis: Vector2 = (tc - ac).normalized() if tc.distance_to(ac) > 1.0 else Vector2.RIGHT
	var steps: Array = [axis * amp, -axis * amp * 0.7, axis * amp * 0.4, -axis * amp * 0.15, Vector2.ZERO]
	var step_sec: float = HEAVY_SHAKE_SEC / float(steps.size())
	_shake_tween = root.create_tween()
	for off in steps:
		_shake_tween.tween_property(root, "position", off, step_sec)
	_shake_tween.tween_callback(func(): root.position = Vector2.ZERO)


## 줌·흔들림 트윈을 끊고 전장 레이어를 원래 자리(scale 1 · position 0)로 되돌린다.
func _kill_battle_zoom() -> void:
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_zoom_tween = null
	_shake_tween = null
	if _battle_fx_root != null and is_instance_valid(_battle_fx_root):
		_battle_fx_root.scale = Vector2.ONE
		_battle_fx_root.position = Vector2.ZERO


func zoom_active() -> bool:
	return (_zoom_tween != null and _zoom_tween.is_valid() and _zoom_tween.is_running()) or (_shake_tween != null and _shake_tween.is_valid() and _shake_tween.is_running())


func battle_zoom_scale() -> float:
	return 1.0 if _battle_fx_root == null else _battle_fx_root.scale.x


func battle_shake_offset() -> Vector2:
	return Vector2.ZERO if _battle_fx_root == null else _battle_fx_root.position


func _star_points(r: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, -r), Vector2(r * 0.22, -r * 0.3), Vector2(r, 0), Vector2(r * 0.22, r * 0.3),
		Vector2(0, r), Vector2(-r * 0.22, r * 0.3), Vector2(-r, 0), Vector2(-r * 0.22, -r * 0.3)])


func _circle_points(r: float, n: int = 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts


## 작은 별 섬광(0.1초): 투사체 도착·연쇄 도착용.
func _fx_star(pos: Vector2, color: Color, r: float = 18.0, sec: float = 0.1) -> void:
	if not _fx_ok():
		return
	var st := Polygon2D.new()
	st.polygon = _star_points(r)
	st.color = color
	st.position = pos
	st.scale = Vector2(0.4, 0.4)
	_fx_layer.add_child(st)
	var tw: Tween = st.create_tween()
	tw.tween_property(st, "scale", Vector2(1.2, 1.2), sec)
	tw.parallel().tween_property(st, "modulate:a", 0.0, sec)
	tw.tween_callback(st.queue_free)


## 퍼지며 사라지는 링(Line2D 닫힌 원).
func _fx_ring(pos: Vector2, color: Color, r: float, grow: float, sec: float, delay: float = 0.0, width: float = 3.0) -> void:
	if not _fx_ok():
		return
	var ln := Line2D.new()
	ln.points = _circle_points(r)
	ln.closed = true
	ln.width = width
	ln.default_color = color
	ln.position = pos
	ln.scale = Vector2(0.5, 0.5)
	ln.modulate.a = 0.0 if delay > 0.0 else 1.0
	_fx_layer.add_child(ln)
	var tw: Tween = ln.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func(): ln.modulate.a = 1.0)
	tw.tween_property(ln, "scale", Vector2(grow, grow), sec).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(ln, "modulate:a", 0.0, sec)
	tw.tween_callback(ln.queue_free)


## 근접 타격: 대상 쪽에 흰/금색 짧은 호(베기 선) 0.12초 페이드. 공격자 돌진이 닿는 타이밍에 맞춰 살짝 늦게 켜진다.
func _fx_slash(actor_id: String, target_id: String) -> void:
	if not _fx_ok():
		return
	var c: Vector2 = _tile_center(target_id)
	var dir: Vector2 = UnitView.attack_direction(views[actor_id].is_enemy, _tile_center(actor_id), c)
	var sx: float = 1.0 if dir.x >= 0.0 else -1.0
	var ln := Line2D.new()
	for i in range(5):
		var t: float = -1.0 + 0.5 * float(i)          # -1 … 1
		ln.add_point(c + Vector2(-sx * (1.0 - t * t) * 12.0 + sx * t * 4.0, t * 34.0))
	ln.width = 6.0
	ln.default_color = Color("#fff3c4")
	ln.modulate.a = 0.0
	_fx_layer.add_child(ln)
	var tw: Tween = ln.create_tween()
	tw.tween_interval(0.05)
	tw.tween_callback(func(): ln.modulate.a = 1.0)
	tw.tween_property(ln, "modulate:a", 0.0, 0.12)
	tw.tween_callback(ln.queue_free)


## 원거리 투사체: 활=가는 화살, 지팡이=작은 구슬+꼬리. 0.16초에 날아가 도착하면 작은 임팩트 별.
## 연출 전용 — 도착 전에 다음 이벤트가 와도 판정과 무관하다.
func _fire_projectile(actor_id: String, target_id: String, style: String) -> void:
	if not _fx_ok():
		return
	var a: Vector2 = _tile_center(actor_id)
	var b: Vector2 = _tile_center(target_id)
	var node := Node2D.new()
	node.position = a
	node.rotation = (b - a).angle()
	var col: Color
	if style == "bow":
		col = Color("#d8ffd0")
		var shaft := Line2D.new()
		shaft.points = PackedVector2Array([Vector2(-18, 0), Vector2(12, 0)])
		shaft.width = 3.0
		shaft.default_color = Color("#9cf08a")
		node.add_child(shaft)
		var head := Polygon2D.new()
		head.polygon = PackedVector2Array([Vector2(12, -5), Vector2(22, 0), Vector2(12, 5)])
		head.color = col
		node.add_child(head)
	else:
		col = Color("#b9a8ff")
		var tail := Line2D.new()
		tail.points = PackedVector2Array([Vector2(-26, 0), Vector2(-4, 0)])
		tail.width = 6.0
		tail.default_color = Color(0.6, 0.78, 1.0, 0.55)
		node.add_child(tail)
		var orb := Polygon2D.new()
		orb.polygon = _circle_points(8.0, 12)
		orb.color = col
		node.add_child(orb)
	_fx_layer.add_child(node)
	var tw: Tween = node.create_tween()
	tw.tween_property(node, "position", b, PROJECTILE_SEC)
	tw.tween_callback(func():
		_fx_star(b, col, 16.0, 0.1)
		node.queue_free()
	)


## 힐러 치유: 민트/금 링 2개 + 떠오르는 점 4~6개 + 큼직한 `+N` 팝업. 대상 타일은 민트로 반짝.
func _fx_heal(target_id: String, healed: int) -> void:
	if _fx_layer == null:
		return
	var c: Vector2 = _tile_center(target_id)
	var foot: Vector2 = c + Vector2(0, 40)
	_fx_ring(foot, FX_MINT, 34.0, 1.7, 0.45)
	_fx_ring(foot, FX_HEAL_GOLD, 34.0, 2.1, 0.5, 0.1)
	if views.has(target_id):
		views[target_id].flash(FX_MINT)
	var offs: Array = [-52.0, -26.0, 0.0, 26.0, 52.0]
	var n: int = mini(HEAL_PARTICLES, PARTICLE_CAP - _particles_live)
	for i in range(maxi(n, 0)):
		if not _fx_ok():
			break
		var dot := Polygon2D.new()
		var r: float = 3.0 + float(i % 2)
		dot.polygon = PackedVector2Array([Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)])
		dot.set_meta("particle", true)
		dot.color = FX_MINT if i % 2 == 0 else FX_HEAL_GOLD
		dot.position = c + Vector2(float(offs[i % offs.size()]), 30.0 + float(i % 3) * 8.0)
		_fx_layer.add_child(dot)
		_particles_live += 1
		var tw: Tween = dot.create_tween()
		var rise: float = 44.0 + float(i % 3) * 12.0
		tw.tween_property(dot, "position:y", dot.position.y - rise, 0.55 + float(i % 3) * 0.05)
		tw.parallel().tween_property(dot, "modulate:a", 0.0, 0.6)
		tw.tween_callback(func():
			_particles_live = maxi(_particles_live - 1, 0)
			dot.queue_free()
		)
	_fx_trim()
	if healed > 0:
		_float_at("+%d" % healed, target_id, Color("#9dffc8"), 26)


## 시너지/연쇄 빛: 굵은 반투명 초록 + 가는 밝은 금/초록 선이 actor→target 으로 0.12초 흘러 가고 0.3초 안에 사라진다.
## 끝에 작은 화살촉이 따라가고, 도착점에 초록 링과 별이 번쩍인다.
func _chain_light(from_id: String, to_id: String) -> void:
	if not _fx_ok():
		return
	var a: Vector2 = _tile_center(from_id)
	var b: Vector2 = _tile_center(to_id)
	var wide := Line2D.new()
	wide.points = PackedVector2Array([a, a])
	wide.width = 12.0
	wide.default_color = Color(FX_CHAIN.r, FX_CHAIN.g, FX_CHAIN.b, 0.35)
	var thin := Line2D.new()
	thin.points = PackedVector2Array([a, a])
	thin.width = 4.0
	thin.default_color = Color("#eaffd0")
	var head := Polygon2D.new()
	head.polygon = PackedVector2Array([Vector2(0, -9), Vector2(16, 0), Vector2(0, 9)])
	head.color = FX_CHAIN
	head.position = a
	head.rotation = (b - a).angle()
	var holder := Node2D.new()
	holder.add_child(wide)
	holder.add_child(thin)
	holder.add_child(head)
	_fx_layer.add_child(holder)
	var tw: Tween = holder.create_tween()
	tw.tween_method(func(t: float):
		var p: Vector2 = a.lerp(b, t)
		wide.set_point_position(1, p)
		thin.set_point_position(1, p)
		head.position = p, 0.0, 1.0, 0.12)
	tw.tween_callback(func():
		_fx_ring(b, FX_CHAIN, 26.0, 1.5, 0.25)
		_fx_star(b, Color("#d8ffb0"), 16.0, 0.12)
	)
	tw.tween_property(holder, "modulate:a", 0.0, 0.2)
	tw.tween_callback(holder.queue_free)


func _on_speed(s: float) -> void:
	speed = s
	for k in _speed_buttons.keys():
		_speed_buttons[k].button_pressed = k == s


func _on_sound() -> void:
	if _audio == null:
		return
	_audio.toggle_muted()
	_sound_button.text = T("run_sound_off") if _audio.is_muted() else T("run_sound_on")


# ───────────────────────── PR9-a: 1R 자리 교체 ON/OFF · 팝업 줄 관리 · PVFX ─────────────────────────

func _clear_pvfx_cache() -> void:
	_pvfx_cache.clear()


## 상단 바의 `1R 자리교체 ON/OFF` 버튼 표시·문구 갱신. 전투·준비·검증 모드에서만 보인다.
func _update_swap_toggle_button(show_in_bar: bool = false) -> void:
	if swap_toggle_button == null or not is_instance_valid(swap_toggle_button):
		return
	var on: bool = true if run == null else rr.swap_once_of(run)
	swap_toggle_button.visible = show_in_bar and run != null
	swap_toggle_button.text = T("pr9_swap_toggle_on") if on else T("pr9_swap_toggle_off")
	swap_toggle_button.button_pressed = on


## 1라운드 종료 뒤 1회 자리 맞바꾸기 옵션 ON/OFF(준비·검증 모드·전투 상단 공용).
func toggle_swap_once() -> bool:
	if run == null:
		return false
	var v: bool = not rr.swap_once_of(run)
	rr.set_swap_once(run, v)
	if runner != null and runner.has_method("set_swap_enabled"):
		runner.set_swap_enabled(v)
		if not v and swap_prompt_open:
			choose_swap_keep()
	_update_swap_toggle_button(screen == "BATTLE" or screen == "PREP")
	_save()
	_sfx("click")
	return true


## 같은 타일에 뜨는 떠오르는 팝업을 4줄 레인으로 나눠 겹침을 막는다. 빈 줄이 없으면 가장 오래된 줄을 재사용.
func _popup_lane(key: String) -> int:
	var arr: Array = _popup_slots.get(key, [])
	if arr.size() < PR9_POPUP_LANES:
		arr = []
		for _i in range(PR9_POPUP_LANES):
			arr.append(null)
		_popup_slots[key] = arr
	for i in range(PR9_POPUP_LANES):
		var l = arr[i]
		if l == null or not is_instance_valid(l) or (l is Node and (l as Node).is_queued_for_deletion()):
			arr[i] = null
			return i
	var rr_i: int = int(_popup_rr.get(key, 0)) % PR9_POPUP_LANES
	var old = arr[rr_i]
	if old != null and is_instance_valid(old):
		_free_node(old)
	arr[rr_i] = null
	_popup_rr[key] = (rr_i + 1) % PR9_POPUP_LANES
	return rr_i


## 타일 기준 떠오르는 1줄 팝업(레인 배정). 반환한 Label 은 0.8초 뒤 자동 해제된다.
func _float_at(text: String, key: String, color: Color, size: int) -> Label:
	if _fx_layer == null or text == "":
		return null
	_fx_trim()
	var lane: int = _popup_lane(key)
	var c: Vector2 = _tile_center(key)
	var pos: Vector2 = c + Vector2(0, PR9_POPUP_BASE_DY + PR9_POPUP_LANE_DY * float(lane))
	var l := _label(_fx_layer, text, size, color, pos - Vector2(140, 0), FX_FLOAT_W)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.95))
	l.add_theme_constant_override("outline_size", 4)
	l.set_meta("popup_key", key)
	l.set_meta("popup_lane", lane)
	var arr: Array = _popup_slots.get(key, [null, null, null, null])
	while arr.size() < PR9_POPUP_LANES:
		arr.append(null)
	arr[lane] = l
	_popup_slots[key] = arr
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", pos.y - PR9_POPUP_RISE, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)
	return l


## 같은 타일에 동시에 살아 있는 팝업 라벨 수(겹침 검사용).
func _live_popups(key: String) -> Array:
	var out: Array = []
	var arr: Array = _popup_slots.get(key, [])
	for l in arr:
		if l != null and is_instance_valid(l) and not (l as Node).is_queued_for_deletion():
			out.append(l)
	return out


## PVFX Foundry CC0 SpriteFrames 로드(실패하면 null — 연출만 생략).
func _pvfx_frames(name: String) -> SpriteFrames:
	if _pvfx_cache.has(name):
		return _pvfx_cache[name]
	var rel: String = str(PVFX_ASSET.get(name, ""))
	var fr: SpriteFrames = null
	if rel != "":
		var path: String = PVFX_DIR + rel
		if ResourceLoader.exists(path):
			fr = load(path) as SpriteFrames
	_pvfx_cache[name] = fr
	return fr


## PVFX 이펙트를 대상 타일 중앙에 재생(히트 프레임과 같은 _consume 에서 바로 → 프레임 동기).
## loop_hold > 0 이거나 루프 에셋이면 그 시간만 보여 주고 페이드 후 해제. 아닌 에셋은 전체 프레임 길이만큼 보여 준다.
func _fx_pvfx(name: String, center: Vector2, scale_mul: float = 1.0, loop_hold: float = 0.0) -> AnimatedSprite2D:
	if _fx_layer == null or not _fx_ok():
		return null
	var fr: SpriteFrames = _pvfx_frames(name)
	if fr == null:
		return null
	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = fr
	sp.animation = "default"
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.centered = true
	sp.position = center
	var sc: float = float(PVFX_SCALE.get(name, 1.8)) * scale_mul
	sp.scale = Vector2(sc, sc)
	sp.set_meta("pvfx", name)
	sp.z_index = 1
	_fx_layer.add_child(sp)
	sp.play("default")
	pvfx_played.append(name)
	var n: int = fr.get_frame_count("default")
	var dur: float = 0.0
	for i in range(n):
		dur += fr.get_frame_duration("default", i)
	var tw: Tween = sp.create_tween()
	if loop_hold > 0.0 or fr.get_animation_loop("default"):
		var hold: float = loop_hold if loop_hold > 0.0 else 0.45
		tw.tween_interval(hold)
		tw.tween_property(sp, "modulate:a", 0.0, 0.22)
		tw.tween_callback(sp.queue_free)
	else:
		tw.tween_interval(maxf(dur, 0.12))
		tw.tween_callback(sp.queue_free)
	return sp


# ───────────────────────── 보상 ─────────────────────────

func show_reward() -> void:
	screen = "REWARD"
	_clear_content()
	_topbar("REWARD")
	_build_tavern()
	_banner.text = message


## 여관 상점 — 한 화면. 왼쪽: 전리품(교체/흡수/판매) 또는 혼자 단련 · 오른쪽: 동료 후보(영입/리롤).
func _build_tavern() -> void:
	_label(_content, T("tavern_title"), 24, TH_GOLD_BRIGHT, Vector2(40, 68), 300, 30)
	coins_label = _label(_content, T("tavern_coins", {"n": rr.coins_of(run)}), 22, GOLD, Vector2(900, 72), 340)
	_label(_content, T("tavern_win_coins", {"n": int(rr.tavern["win_coins"])}), 14, DIM_INK, Vector2(400, 80), 400)
	if str(run["reward_step"]) == "LOOT":
		_build_loot()
	else:
		_build_pick()


func _cand_area_title() -> void:
	_label(_content, T("run_recruit_title"), 22, Color("#f2f6ff"), Vector2(770, 94), 250, 32)
	if rr.roster_recruit_add(run) > 0:
		empath_pill = _label(_content, T("run_empath_plus", {"n": rr.roster_recruit_add(run)}), 15, GOLD, Vector2(1010, 100), 200)


func _gear_line(class_id: String, gear: Dictionary) -> String:
	var gs: Dictionary = rr.gear_summary(class_id, gear)
	return T("run_gear_line", {"w": _label_of("weapons", str(gs["weapon_id"])), "g": int(gs["g"]), "xp": int(gs["xp"]), "o": int(gs["opt_total"])})


func _preview_text(u: Dictionary, lp: Dictionary, verb: String) -> String:
	var a: Dictionary = lp["after"]
	var lines: Array = [verb + " → " + T("run_gear_line", {"w": _label_of("weapons", str(a["weapon_id"])), "g": int(a["g"]), "xp": int(a["xp"]), "o": int(a["opt_total"])})]
	if bool(lp["skill_changed"]):
		lines.append(T("run_skill_change", {"a": str(lp["before"]["skill_label"]), "b": str(a["skill_label"])}))
	else:
		lines.append(T("run_skill_same", {"s": str(a["skill_label"])}))
	var tail: Array = []
	if bool(lp["loss"]):
		tail.append(T("run_loss"))
	elif bool(lp["no_change"]):
		tail.append(T("run_no_change"))
	if bool(lp["row_warn_before"]) and not bool(lp["row_warn_after"]):
		tail.append(T("run_row_warn_gone"))
	elif bool(lp["row_warn_before"]) and bool(lp["row_warn_after"]):
		tail.append(T("run_row_warn_keep"))
	elif not bool(lp["row_warn_before"]) and bool(lp["row_warn_after"]):
		tail.append(T("run_row_warn_new"))
	if not tail.is_empty():
		lines.append(" · ".join(tail))
	return "\n".join(lines)


const LOOT_TITLE_Y := 104.0
const LOOT_CARD_Y := 138.0          # 부제(y 104~134)와 카드 사이 10px 확보(PR4a 겹침 수정)
const LOOT_ROW_STEP := 84.0         # 보유자 1~5명 모두 같은 행 높이(80)
const LOOT_ROW_H := 80.0
## 행 안 배치(가로): 미리보기 텍스트(3줄까지) 바로 옆에 버튼을 둬서, 줄이 늘어도 버튼과 세로로 겹칠 수 없다.
const LOOT_TXT_W := 190.0
const LOOT_BTN_W := 80.0
const LOOT_BTN_H := 32.0
const LOOT_COL_X := [144.0, 422.0]  # 교체 열 · 흡수 열의 시작 x


func _build_loot() -> void:
	var drop: Dictionary = run["pending_loot"]
	loot_title_label = _label(_content, T("run_loot_title"), 20, Color("#f2f6ff"), Vector2(40, LOOT_TITLE_Y), 700, 30)
	loot_card = _panel(_content, Vector2(40, LOOT_CARD_Y), Vector2(700, 42), Color(0.12, 0.15, 0.25, 0.96), GOLD, 2)
	var card: Panel = loot_card
	var dgrade: int = rr.rules.grade_of(int(drop["xp"]))
	_label(card, T("run_drop_line", {"w": _label_of("weapons", str(drop["weapon_id"])), "d": dgrade, "xp": int(drop["xp"]),
		"o": int(drop["options"][str(drop["weapon_id"])])}), 19, GOLD, Vector2(14, 7), 500)
	if int(run["loot_reroll_remaining"]) > 0:
		reroll_button = _button(card, T("run_reroll"), Vector2(528, 4), Vector2(164, 34), 14, reroll_loot)
	var y: float = LOOT_CARD_Y + 42.0 + 6.0
	if rr.has_greedy(run):
		greedy_hint = _label(_content, T("greedy_snatch_hint"), 13, YELLOW, Vector2(40, y), 700, 18)
		y += 22.0
	loot_preview_labels.clear()
	for u in run["roster"]:
		var eid: String = str(u["entity_id"])
		var row := _panel(_content, Vector2(40, y), Vector2(700, LOOT_ROW_H), PANEL_FILL, PANEL_BORDER)
		var sid: String = rr.slot_of(run, eid)
		var cls: String = str(u["class_id"])
		if _is_pr8_unit(u):
			_label(row, "%s · %s" % [_talent_label(u), _class_label(cls)], 15, _unit_color(u), Vector2(8, 4), 132)
		else:
			_label(row, "%s · %s" % [_label_of("races", str(u["race_id"])), _label_of("classes", cls)], 15, Color(RACE_COLOR.get(str(u["race_id"]), "#ffffff")), Vector2(8, 4), 130)
		_label(row, _label_of("personalities", str(u["personality_id"])) + " · " + _slot_display(sid), 12, INK, Vector2(8, 24), 132, 16)
		_label(row, _gear_line(cls, u["gear"]), 10, DIM_INK, Vector2(8, 42), 132, 32)
		var rep: Dictionary = rr.loot_preview(run, eid, "replace")
		var rt: String = _preview_text(u, rep, T("run_btn_replace"))
		var lr: Label = _loot_preview_label(row, rt, RED if bool(rep.get("loss", false)) else INK, float(LOOT_COL_X[0]))
		var by: float = (LOOT_ROW_H - LOOT_BTN_H) * 0.5
		var br := _button(row, T("run_btn_replace"), Vector2(float(LOOT_COL_X[0]) + LOOT_TXT_W + 4.0, by), Vector2(LOOT_BTN_W, LOOT_BTN_H), 15, claim.bind(eid, "replace"))
		# PR8-a: 2슬롯(무기 1칸) — 흡수는 이번 버전에서 비활성/숨김. 교체·판매만 고를 수 있다.
		loot_preview_labels[eid] = {"replace": lr, "absorb": null}
		loot_buttons[eid] = {"replace": br, "absorb": null}
		loot_texts[eid] = {"replace": rt, "absorb": ""}
		y += LOOT_ROW_STEP
	# 판매 (보유자 5명이어도 y ≤ 640 → 버튼 아래 끝 ≤ 680)
	var price: int = rr.sell_price(run, drop)
	var sy: float = minf(y + 4.0, 640.0)
	sell_button = _button(_content, T("tavern_btn_sell"), Vector2(40, sy), Vector2(120, 40), 19, sell_loot)
	sell_price_label = _label(_content, T("tavern_sell_gain", {"n": price}), 20, GOLD, Vector2(172, sy + 8.0), 140)
	_label(_content, T("tavern_sell_note"), 12, DIM_INK, Vector2(320, sy + 2.0), 420, 36)
	# 오른쪽: 동료 후보는 전리품을 정한 뒤에 나온다
	_cand_area_title()
	_label(_content, T("tavern_loot_note"), 15, DIM_INK, Vector2(770, 140), 470, 44)


## 전리품 미리보기 한 칸: 줄바꿈 없이(문구의 `\n` 만 줄 구분) 영역에 맞춰 자르고, 넘치면 …로 줄인다.
func _loot_preview_label(row: Control, text: String, color: Color, x: float) -> Label:
	var l: Label = _label(row, text, 11, color, Vector2(x, 4), LOOT_TXT_W, LOOT_ROW_H - 8.0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_constant_override("line_separation", 1)
	l.size = Vector2(LOOT_TXT_W, LOOT_ROW_H - 8.0)   # 줄바꿈을 끈 뒤 크기를 다시 고정(처음 만들 때 커진 폭이 남지 않게)
	return l


func sell_loot() -> bool:
	if screen != "REWARD" or str(run["reward_step"]) != "LOOT":
		return false
	var r: Dictionary = rr.sell_loot(run)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	last_claim = r
	_sfx("coin_sell")
	_save()
	show_reward()
	return true


func reroll_loot() -> bool:
	var r: Dictionary = rr.reroll_loot(run)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	_sfx("reroll_shuffle")
	_save()
	show_reward()
	return true


## 전리품 확정(교체/흡수). 욕심쟁이가 있으면 낼름 뺏길 수 있다.
func claim(eid: String, mode: String) -> bool:
	if screen != "REWARD" or str(run["reward_step"]) != "LOOT":
		return false
	var r: Dictionary = rr.claim_loot(run, eid, mode)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	last_claim = r
	_sfx("shield" if bool(r["snatched"]) else "click")
	_save()
	show_reward()
	return true


func _build_pick() -> void:
	var step_y: float = 160.0
	_label(_content, T("run_train_title"), 20, Color("#f2f6ff"), Vector2(40, 104), 400, 30)
	if not last_claim.is_empty():
		var msg: String
		if bool(last_claim.get("sold", false)):
			msg = T("tavern_sold", {"n": int(last_claim["price"])})
			_label(_content, msg, 14, GOLD, Vector2(40, 134), 700, 22)
		elif bool(last_claim["snatched"]):
			msg = "%s  (%s)" % [str(last_claim["text"]), T("run_snatch_detail")]
			snatch_label = _label(_content, msg, 16, Color("#ff9a4a"), Vector2(40, 134), 700, 22)
		else:
			var who: Dictionary = rr.unit_of(run, str(last_claim["recipient_id"]))
			msg = T("run_claimed", {"n": _unit_display_name(who)})
			_label(_content, msg, 14, DIM_INK, Vector2(40, 134), 700, 22)
	var n: int = run["roster"].size()
	var rstep: float = minf(76.0, 450.0 / float(maxi(n, 1)))   # PR6: 아래에 장비 강화 칸이 들어가므로 행 높이를 살짝 줄임(5명이어도 ≥ 72)
	var y2: float = step_y
	var pts: int = rr.train_points(run)
	for u in run["roster"]:
		var eid: String = str(u["entity_id"])
		var p2 := _panel(_content, Vector2(40, y2), Vector2(700, rstep - 4.0), PANEL_FILL, PANEL_BORDER)
		var head_txt: String
		if _is_pr8_unit(u):
			head_txt = "%s · %s · %s" % [_talent_label(u), _class_label(str(u["class_id"])), _label_of("personalities", str(u["personality_id"]))]
		else:
			head_txt = "%s · %s · %s" % [_label_of("races", str(u["race_id"])), _label_of("classes", str(u["class_id"])), _label_of("personalities", str(u["personality_id"]))]
		_label(p2, head_txt, 15, _unit_color(u), Vector2(10, 4), 520)
		var tp: Dictionary = rr.train_preview(u, pts)
		var bt: Button
		if int(u["k"]) >= int(d["training"]["max_k"]):
			_label(p2, T("run_k_max"), 13, DIM_INK, Vector2(10, 32), 520)
			bt = _button(p2, T("run_btn_train"), Vector2(540, 14), Vector2(96, 38), 16, train.bind(eid))
			bt.disabled = true
		else:
			_label(p2, T("run_train_line", {"a": int(tp["k0"]), "b": int(tp["k1"]), "h0": int(tp["hp0"]), "h1": int(tp["hp1"]), "p0": int(tp["atk0"]), "p1": int(tp["atk1"])}), 12, INK, Vector2(10, 28), 520, 34)
			bt = _button(p2, T("run_btn_train"), Vector2(540, 14), Vector2(96, 38), 16, train.bind(eid))
		train_buttons[eid] = bt
		train_cost_labels[eid] = _label(p2, T("tavern_train_cost"), 14, GOLD, Vector2(644, 24), 50, 20)
		y2 += rstep
	# PR8-a: `장비 강화` 칸은 이번 버전에서 숨김(_build_forge 는 데이터·함수 보존용으로만 남김)
	# 오른쪽: 동료 후보
	_cand_area_title()
	if n >= rr.party_cap(run):
		party_full_label = _label(_content, T("run_party_full"), 15, YELLOW, Vector2(770, 140), 470, 60)
		return
	var cands: Array = run["pending_candidates"]
	_label(_content, T("run_cand_count", {"n": cands.size()}), 13, DIM_INK, Vector2(770, 130), 470, 18)
	var cy: float = 154.0
	var any_jackpot: bool = false
	var cstep: float = minf(68.0, 326.0 / float(maxi(cands.size(), 1)))
	for c in cands:
		var cid: String = str(c["entity_id"])
		var jp: Dictionary = rr.jackpot_info(run, c)
		jackpot_cards[cid] = jp
		var border: Color = PANEL_BORDER
		var bw: int = 1
		if bool(jp["jackpot"]):
			border = GOLD
			bw = 3
			any_jackpot = true
		var pc := _panel(_content, Vector2(770, cy), Vector2(470, cstep - 4.0), PANEL_FILL, border, bw)
		_cand_mini_small(pc, c, cstep - 4.0)
		if bool(jp["jackpot"]):
			_add_pulse(pc, cid, Vector2(470, cstep - 4.0))
		recruit_buttons[cid] = _button(pc, T("run_btn_recruit"), Vector2(368, 6), Vector2(90, 32), 16, pick_recruit.bind(cid))
		recruit_cost_labels[cid] = _label(pc, T("tavern_cost", {"n": rr.recruit_cost(run)}), 13, GOLD, Vector2(372, 40), 90, 18)
		if bool(jp["jackpot"]):
			jackpot_labels[cid] = _label(pc, T("tavern_jackpot"), 14, GOLD, Vector2(300, cstep - 26.0), 70, 18)
		elif bool(jp["solo_jackpot"]):
			jackpot_labels[cid] = _label(pc, T("tavern_solo_jackpot"), 12, Color("#ffe9a8"), Vector2(290, cstep - 26.0), 80, 18)
		cy += cstep
	# 후보 한 벌(목록)당 한 번만: 첫 표시(판매/교체/흡수 직후)와 리롤 모두 이 경로
	var key: String = ",".join(cands.map(func(c): return str(c["entity_id"]) + str(c.get("talent_id", c.get("race_id", ""))) + str(c["class_id"]) + str(c["gear"]["weapon_id"])))
	if any_jackpot and key != _jackpot_sfx_key:
		_sfx("jackpot_chime")
		for jcid in jackpot_pulses.keys():
			_punch_node(jackpot_pulses[jcid]["glow"].get_parent())
	_jackpot_sfx_key = key if any_jackpot else ""
	var ry: float = 490.0
	recruit_reroll_button = _button(_content, T("tavern_btn_reroll"), Vector2(770, ry), Vector2(110, 38), 17, reroll_candidates)
	var rc: int = rr.reroll_cost(run)
	_label(_content, T("tavern_free") if rc == 0 else T("tavern_cost", {"n": rc}), 15, GOLD, Vector2(890, ry + 8), 120, 22)
	_label(_content, T("tavern_reroll_hint"), 12, DIM_INK, Vector2(770, ry + 44), 470, 32)
	if rr.coins_of(run) < rr.recruit_cost(run):
		_label(_content, T("tavern_need_coins", {"n": rr.recruit_cost(run)}), 12, YELLOW, Vector2(1010, ry + 10), 230, 34)


## PR6 여관 `장비 강화` 칸: 동전으로 보유자 장비 경험을 올린다. 규칙(비용·한도·경험)은 코어(forge_gear/can_forge)만 안다.
func _build_forge(y: float) -> void:
	var cf: Dictionary = rr.can_forge(run)
	var cap: int = int(d["equipment_progression"]["xp_cap"])
	forge_panel = _panel(_content, Vector2(40, y), Vector2(700, FORGE_H), PANEL_FILL, PANEL_BORDER, 1)
	forge_title_label = _label(forge_panel, T("tavern_forge_title"), 17, TH_GOLD_BRIGHT, Vector2(10, 4), 96, 24)
	forge_hint_label = _label(forge_panel, T("tavern_forge_hint", {"c": int(cf["cost"]), "x": int(cf["xp_gain"]), "u": rr.forge_used(run), "l": int(rr.tavern["forge_limit"])}), 13, GOLD, Vector2(108, 7), 320, 20)
	forge_reason_label = _label(forge_panel, "", 12, YELLOW, Vector2(430, 8), 260, 20)
	forge_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var n: int = run["roster"].size()
	var bw: float = (680.0 - FORGE_GAP * float(n - 1)) / float(maxi(n, 1))
	var xp_max_n: int = 0
	var i: int = 0
	for u in run["roster"]:
		var eid: String = str(u["entity_id"])
		var who: String = "%s %s" % [_label_of("races", str(u["race_id"])), _label_of("classes", str(u["class_id"]))]
		var fb := _button(forge_panel, T("tavern_forge_btn", {"n": who}), Vector2(10.0 + float(i) * (bw + FORGE_GAP), 30), Vector2(bw, FORGE_BTN_H), 13, forge.bind(eid))
		var capped: bool = int(u["gear"]["xp"]) >= cap
		if capped:
			xp_max_n += 1
		fb.disabled = capped or not bool(cf["ok"])
		forge_buttons[eid] = fb
		i += 1
	# 비활성 사유는 가장 흔한 하나만(전체 막힘 사유가 있으면 그것, 아니면 경험 최대)
	if not bool(cf["ok"]):
		forge_reason_label.text = str(cf["reason"])
	elif xp_max_n > 0:
		forge_reason_label.text = T("tavern_forge_xp_max")


## `OOO 강화`: 동전을 쓰고 장비 경험을 올린다. 화면·단계는 그대로(진행 안 함), 같은 여관 화면을 다시 그린다.
func forge(eid: String) -> bool:
	if screen != "REWARD" or str(run["reward_step"]) != "RECRUIT_OR_TRAIN":
		return false
	_sfx("click")
	var r: Dictionary = rr.forge_gear(run, eid)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	_save()
	var u: Dictionary = rr.unit_of(run, eid)
	message = T("tavern_forge_done", {"n": "%s %s" % [_label_of("races", str(u["race_id"])), _label_of("classes", str(u["class_id"]))],
		"a": int(r["xp_before"]), "b": int(r["xp_after"]), "g": int(r["grade_after"])})
	show_reward()
	return true


## 잭팟 카드 위에 금색 테두리 오버레이를 얹고 알파만 천천히 오르내린다(Tween · CPU · 셰이더/흔들림 없음).
## 카드(Control) 짧은 펀치 스케일 1.0→1.08→1.0(0.12초). 위치·판정과 무관.
func _punch_node(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	c.pivot_offset = c.size * 0.5
	var tw: Tween = c.create_tween()
	tw.tween_property(c, "scale", Vector2(UnitView.PUNCH_SCALE, UnitView.PUNCH_SCALE), 0.05)
	tw.tween_property(c, "scale", Vector2.ONE, 0.07)
	tw.tween_callback(func(): c.scale = Vector2.ONE)


func _add_pulse(card: Control, cid: String, sz: Vector2) -> void:
	var glow := _panel(card, Vector2.ZERO, sz, Color(1, 0.82, 0.3, 0.0), GOLD, 3)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.modulate.a = PULSE_MAX
	var tw: Tween = glow.create_tween()
	tw.set_loops()
	tw.tween_property(glow, "modulate:a", PULSE_MIN, PULSE_SEC * 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(glow, "modulate:a", PULSE_MAX, PULSE_SEC * 0.5).set_trans(Tween.TRANS_SINE)
	jackpot_pulses[cid] = {"glow": glow, "tween": tw}


func reroll_candidates() -> bool:
	if screen != "REWARD" or str(run["reward_step"]) != "RECRUIT_OR_TRAIN":
		return false
	var r: Dictionary = rr.reroll_candidates(run)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	last_claim = {} if last_claim.is_empty() else last_claim
	_sfx("reroll_shuffle")
	message = ""
	_save()
	show_reward()   # 잭팟 효과음·펄스는 후보를 그리는 _build_pick 이 한 번만 처리한다
	return true


func _cand_mini_small(p: Control, u: Dictionary, h: float) -> void:
	var cls: String = str(u["class_id"])
	var tr := TextureRect.new()
	tr.texture = UnitView.load_sprite(_ally_sprite_path(u))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = Vector2(6, 4)
	tr.size = Vector2(h - 8.0, h - 8.0)
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(tr)
	# 직업·장비 배지: 스프라이트 아래쪽 두 모서리(글자 줄은 x ≥ h 에서 시작하므로 겹치지 않는다)
	_card_badges(p, u, Vector2(2, h - 24.0), Vector2(h - 26.0, h - 24.0), Vector2(24, 20), 12)
	var x0: float = h
	if _is_pr8_unit(u):
		_label(p, "%s · %s · %s" % [_talent_label(u), _class_label(cls), _label_of("personalities", str(u["personality_id"]))],
			14, _unit_color(u), Vector2(x0, 4), 300 - x0 + 60, 20)
	else:
		_label(p, T("run_unit_line", {"race": _label_of("races", str(u["race_id"])), "cls": _label_of("classes", cls)}) + " · " + T("run_unit_pers", {"p": _label_of("personalities", str(u["personality_id"]))}),
			14, Color(RACE_COLOR.get(str(u["race_id"]), "#ffffff")), Vector2(x0, 4), 300 - x0 + 60, 20)
	_label(p, T("run_unit_weapon", {"w": _gear_name_line(u)}), 12, INK, Vector2(x0, 28), 280 - x0 + 80, 18)


func _cand_mini(p: Control, u: Dictionary) -> void:
	var cls: String = str(u["class_id"])
	var tr := TextureRect.new()
	tr.texture = UnitView.load_sprite(_ally_sprite_path(u))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = Vector2(8, 8)
	tr.size = Vector2(68, 68)
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(tr)
	if _is_pr8_unit(u):
		_label(p, "%s · %s · %s" % [_talent_label(u), _class_label(cls), _label_of("personalities", str(u["personality_id"]))],
			16, _unit_color(u), Vector2(86, 8), 390)
	else:
		_label(p, T("run_unit_line", {"race": _label_of("races", str(u["race_id"])), "cls": _label_of("classes", cls)}) + " · " + T("run_unit_pers", {"p": _label_of("personalities", str(u["personality_id"]))}),
			16, Color(RACE_COLOR.get(str(u["race_id"]), "#ffffff")), Vector2(86, 8), 390)
	_label(p, T("run_unit_weapon", {"w": _gear_name_line(u)}), 14, INK, Vector2(86, 42), 390)


func pick_recruit(cid: String) -> bool:
	if screen != "REWARD" or str(run["reward_step"]) != "RECRUIT_OR_TRAIN":
		return false
	var r: Dictionary = rr.recruit(run, cid)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	_after_pick()
	return true


func train(eid: String) -> bool:
	if screen != "REWARD" or str(run["reward_step"]) != "RECRUIT_OR_TRAIN":
		return false
	var r: Dictionary = rr.train(run, eid)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return false
	_after_pick()
	return true


func _after_pick() -> void:
	selected_id = ""
	last_claim = {}
	message = ""
	_save()
	_sfx("click")
	show_prep()


# ───────────────────────── 정산 ─────────────────────────

## PR8-b: 보스 격파 후 발라트로식 선택 화면 — [정산하고 끝] vs [한 층 더].
func show_boss_choice(f: Dictionary = {}) -> void:
	screen = "BOSS_CHOICE"
	_clear_content()
	_topbar("BOSS_CHOICE")
	var panel := _panel(_content, Vector2(320, 96), Vector2(640, 496), PANEL_FILL, GOLD, 2)
	_label(panel, T("pr8_boss_choice_title"), 30, TH_GOLD_BRIGHT, Vector2(24, 20), 592, 40)
	_label(panel, T("pr8_boss_choice_hint"), 14, INK, Vector2(24, 64), 592, 40)
	var confirmed: Dictionary = rr.boss_settlement_amount(run)
	boss_lines.append(_label(panel, T("pr8_boss_confirm_line", {"n": int(confirmed["total"])}), 22, GOLD, Vector2(24, 112), 592, 30))
	var ef: Dictionary = rr.rules.pr8.get("extra_floor", {})
	var extra_n: int = int(run.get("extra_floor", 0))
	if extra_n > 0:
		var ex_line: String = T("pr8_boss_extra_line", {"n": int(ef.get("gold_per_floor", 0)) * extra_n, "d": extra_n * int(ef.get("accessory_drop", 1))})
		boss_lines.append(_label(panel, ex_line, 15, DIM_INK, Vector2(24, 144), 592, 24))
	if not f.is_empty() and f.has("accessory_drops") and not (f["accessory_drops"] as Array).is_empty():
		var names: Array = []
		for aid in f["accessory_drops"]:
			names.append(_acc_label(str(aid)))
		boss_lines.append(_label(panel, T("pr8_boss_drop_line", {"a": ", ".join(names)}), 16, Color("#9dffc8"), Vector2(24, 170), 592, 24))
	# 다음 한 층 더 강화
	var next_lv: int = extra_n + 1
	var nf: String = T("pr8_boss_floor_line", {"h": int(ef.get("hp_pct_add", 0)) * next_lv, "a": int(ef.get("atk_pct_add", 0)) * next_lv, "g": int(ef.get("gold_per_floor", 0))})
	boss_lines.append(_label(panel, nf, 14, Color("#dfe8ff"), Vector2(24, 214), 592, 24))
	boss_settle_button = _button(panel, T("pr8_boss_settle_btn"), Vector2(60, 396), Vector2(240, 64), 22, choose_boss_settle)
	boss_settle_button.name = "BossSettleButton"
	boss_deeper_button = _button(panel, T("pr8_boss_deeper_btn"), Vector2(340, 396), Vector2(240, 64), 22, choose_boss_deeper)
	boss_deeper_button.name = "BossDeeperButton"
	message = ""
	_banner.text = ""


## `정산하고 끝`: 확정된 보상으로 원정 종료.
func choose_boss_settle() -> void:
	if screen != "BOSS_CHOICE":
		return
	var r: Dictionary = rr.choose_settle(profile, run)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return
	message = ""
	_save()
	_sfx("click")
	show_settle(r)


## `한 층 더`: 파티·장비 유지, 강화된 보스에게 재도전(PREPARE).
func choose_boss_deeper() -> void:
	if screen != "BOSS_CHOICE":
		return
	var r: Dictionary = rr.choose_deeper(run)
	if not r["ok"]:
		_set_message(str(r["errors"][0]["message"]))
		return
	message = ""
	selected_id = ""
	_save()
	_sfx("click")
	show_prep()


func show_settle(_f: Dictionary = {}) -> void:
	screen = "SETTLE"
	_clear_content()
	_topbar("SETTLE")
	var out: String = str(run["outcome"])
	var panel := _panel(_content, Vector2(300, 90), Vector2(680, 500), PANEL_FILL, GOLD, 2)
	_label(panel, T("run_settle_title"), 20, DIM_INK, Vector2(30, 22), 620)
	var head := _label(panel, str(ui["result_" + out]) if ui.has("result_" + out) else out, 40, GOLD, Vector2(30, 60), 620, 60)
	settle_lines.append(head)
	var cleared: int = int(run["cleared_count"])
	var gained: int = int(run["shard_gained"])
	var boss: bool = bool(run.get("boss_cleared", false))
	var plain: Dictionary = rr.settlement_amount("WIN", cleared, 0) if boss else rr.settlement_amount(out, cleared, 0)
	var bonus: int = gained - int(plain["total"])
	var formula: String = T("run_gain_base", {"b": int(plain["base"]), "n": cleared, "p": int(plain["per_clear"]), "t": int(plain["total"])})
	if bonus > 0:
		formula += T("pr8_gain_extra", {"x": bonus}) if boss else T("run_gain_escape", {"x": bonus, "t": gained})
	settle_lines.append(_label(panel, T("run_cleared", {"n": cleared}), 24, INK, Vector2(30, 150), 620))
	settle_lines.append(_label(panel, T("run_gain", {"f": formula}), 22, Color("#bfe6ff"), Vector2(30, 200), 620, 70))
	settle_lines.append(_label(panel, T("run_total", {"n": int(profile["shard"])}), 26, GOLD, Vector2(30, 290), 620))
	if out == "ESCAPE":
		settle_lines.append(_label(panel, str(ui["result_ESCAPE"]), 18, DIM_INK, Vector2(30, 340), 620))
	elif boss and bool(run.get("extra_failed", false)):
		settle_lines.append(_label(panel, T("pr8_boss_lost_line"), 17, DIM_INK, Vector2(30, 340), 620, 44))
	# PR8-c: 로비(노드) 숨김 — 정산 뒤에는 타이틀로 (버튼 변수명은 테스트 호환을 위해 lobby_button 유지)
	lobby_button = _button(panel, T("run_btn_to_title"), Vector2(190, 400), Vector2(300, 64), 24, back_to_lobby)
	message = ""
	_banner.text = ""


func back_to_lobby() -> void:
	_sfx("click")
	message = ""
	show_title()


# ───────────────────────── PR9-a: 전투 클릭 정보 카드 · 예상 대상 화살표 ─────────────────────────

## 전투 중 유닛 타일 클릭 연결(대원·적 모두). 타일 위 아무 곳이나 누르면 그 유닛을 선택한다.
func _wire_battle_click(v: UnitView, uid: String) -> void:
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	if not v.gui_input.is_connected(_on_battle_unit_input):
		v.gui_input.connect(_on_battle_unit_input.bind(uid))


func _on_battle_unit_input(event: InputEvent, uid: String) -> void:
	if screen != "BATTLE":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		inspect_unit(uid)


## 캐릭터 클릭(다시 누르면 해제): 선택한 유닛의 예상 공격 대상 화살표 + 정보 카드(공격 타이밍·우선순위·보호)를 띄운다.
func inspect_unit(uid: String) -> void:
	if screen != "BATTLE" or runner == null or swap_prompt_open:
		return
	if not views.has(uid):
		return
	inspect_id = "" if inspect_id == uid else uid
	_sfx("click")
	_update_inspect()


func _clear_inspect_ui() -> void:
	if inspect_arrow != null and is_instance_valid(inspect_arrow):
		_free_node(inspect_arrow)
	inspect_arrow = null
	inspect_target_ids = []
	for k in views.keys():
		if views[k] != null and is_instance_valid(views[k]):
			(views[k] as UnitView).set_selected(false, "")
	if screen == "BATTLE":
		if card_panel != null and is_instance_valid(card_panel):
			card_panel.visible = false
		if card_title != null and is_instance_valid(card_title):
			card_title.visible = false
		if _info != null and is_instance_valid(_info):
			_info.visible = false
			_info.text = ""


func _update_inspect() -> void:
	if runner == null or screen != "BATTLE":
		return
	if inspect_id == "":
		_clear_inspect_ui()
		return
	var u: Dictionary = runner.get_unit(inspect_id)
	if u.is_empty() or int(u["hp"]) <= 0 or not views.has(inspect_id):
		_clear_inspect_ui()
		inspect_id = ""
		return
	for k in views.keys():
		if views[k] != null and is_instance_valid(views[k]):
			(views[k] as UnitView).set_selected(str(k) == inspect_id, "")
	var info: Dictionary = runner.pr9_info(inspect_id) if runner.has_method("pr9_info") else {}
	if info.is_empty():
		return
	if card_panel != null and is_instance_valid(card_panel):
		card_panel.visible = true
	if card_title != null and is_instance_valid(card_title):
		card_title.visible = true
		card_title.text = _inspect_title(inspect_id, u, info)
	if _info != null and is_instance_valid(_info):
		_info.visible = true
		_info.position = PR9_CARD_OFFSET + Vector2(14, 28)
		_info.size = Vector2(CARD_SIZE.x - 28, 150)
		_info.text = _inspect_text(info)
	_draw_inspect_arrow(info)


func _inspect_title(uid: String, u: Dictionary, info: Dictionary) -> String:
	if str(info.get("team", "")) == "ally":
		var sid: String = str(info.get("slot", u.get("slot_id", "")))
		var ru: Dictionary = _r_of(uid)
		var nm: String = _unit_name(ru) if not ru.is_empty() else ""
		if nm != "":
			return T("pr8_card_title_name", {"s": _slot_display(sid), "n": nm, "r": _class_display(ru), "t": _talent_label(ru)})
		return T("pr8_card_title", {"s": _slot_display(sid), "r": _class_display(ru), "t": _talent_label(ru)})
	return _label_of("enemies", str(info.get("enemy_id", "")))


func _inspect_text(info: Dictionary) -> String:
	var lines: Array = []
	if str(info.get("team", "")) == "ally":
		var tk: String = str(info.get("timing_key", ""))
		lines.append(T("pr9_card_timing", {"t": T(tk)}))
		lines.append(T("pr9_card_priority", {"p": T("pr9_priority_back") if str(info.get("priority", "")) == "BACK" else T("pr9_priority_front")}))
		var total_pct: int = int(info.get("shield_protect_pct", 0))
		var prot: String = ""
		if str(info.get("weapon_id", "")) == "shield":
			if bool(info.get("is_shield_front", false)):
				prot = T("pr9_protect_shield", {"p": total_pct})
			else:
				prot = T("pr9_protect_shield_back")
		elif int(info.get("protect_pct", 0)) > 0:
			prot = T("pr9_protect_target", {"p": int(info.get("protect_pct", 0))})
		else:
			prot = T("pr9_protect_none")
		lines.append(T("pr9_card_protect", {"p": prot}))
		if bool(info.get("charged", false)):
			lines.append(T("pr9_card_charge"))
		return "\n".join(lines)
	var ranged: bool = ENEMY_RANGED.has(str(info.get("enemy_id", "")))
	lines.append(T("pr9_card_timing", {"t": T("pr9_timing_enemy_ranged") if ranged else T("pr9_timing_enemy")}))
	lines.append(T("pr9_card_priority", {"p": T("pr9_priority_back") if str(info.get("priority", "")) == "BACK" else T("pr9_priority_front")}))
	lines.append(T("pr9_card_protect", {"p": T("pr9_protect_none")}))
	return "\n".join(lines)


## 선택한 유닛 → 최초 예상 공격 대상 첫 번째에게 금색 화살표(Line2D + 촉). _line_layer 는 전투 중에는 비어 있다.
func _draw_inspect_arrow(info: Dictionary) -> void:
	if inspect_arrow != null and is_instance_valid(inspect_arrow):
		_free_node(inspect_arrow)
	inspect_arrow = null
	var tids: Array = info.get("target_ids", [])
	inspect_target_ids = tids.duplicate()
	if _line_layer == null or tids.is_empty() or not views.has(inspect_id) or not views.has(str(tids[0])):
		return
	var from_id: String = inspect_id
	var to_id: String = str(tids[0])
	var a: Vector2 = _tile_center(from_id) + Vector2(0, -6)
	var b: Vector2 = _tile_center(to_id) + Vector2(0, -6)
	var dir: Vector2 = b - a
	if dir.length() < 1.0:
		return
	dir = dir.normalized()
	var start_p: Vector2 = a + dir * 62.0
	var end_p: Vector2 = b - dir * 74.0
	if start_p.distance_to(end_p) < 24.0:
		start_p = a + dir * 36.0
		end_p = b - dir * 48.0
	var holder := Node2D.new()
	holder.name = "InspectArrow"
	holder.set_meta("from_id", from_id)
	holder.set_meta("to_id", to_id)
	holder.set_meta("target_ids", tids)
	holder.set_meta("kind", "inspect_arrow")
	var under := Line2D.new()
	under.points = PackedVector2Array([start_p, end_p])
	under.width = 10.0
	under.default_color = Color(0.05, 0.04, 0.02, 0.85)
	holder.add_child(under)
	var line := Line2D.new()
	line.points = PackedVector2Array([start_p, end_p])
	line.width = 5.0
	line.default_color = GOLD
	holder.add_child(line)
	var head := Polygon2D.new()
	head.polygon = PackedVector2Array([Vector2(20, 0), Vector2(-10, -13), Vector2(-10, 13)])
	head.color = GOLD
	head.position = end_p
	head.rotation = dir.angle()
	holder.add_child(head)
	var dot := Polygon2D.new()
	dot.polygon = _circle_points(7.0, 10)
	dot.color = GOLD
	dot.position = start_p
	holder.add_child(dot)
	_line_layer.add_child(holder)
	inspect_arrow = holder


# ───────────────────────── PR9-a: 1라운드 종료 후 1회 자리 맞바꾸기 선택 ─────────────────────────

func _show_swap_prompt() -> void:
	if swap_prompt_open or runner == null or screen != "BATTLE":
		return
	# 선택 패널이 정보 카드·화살표와 겹치지 않도록 클릭 정보는 닫고 연다
	if inspect_id != "":
		inspect_id = ""
		_clear_inspect_ui()
	swap_prompt_open = true
	swap_pick_first = ""
	if swap_panel == null or not is_instance_valid(swap_panel):
		swap_panel = _panel(_content, PR9_SWAP_POS, PR9_SWAP_SIZE, Color(0.055, 0.075, 0.14, 0.97), TH_GOLD_EDGE, 3)
		swap_panel.z_index = 70
		swap_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		swap_title_label = _label(swap_panel, T("pr9_swap_title"), 22, TH_GOLD_BRIGHT, Vector2(16, 10), PR9_SWAP_SIZE.x - 32.0, 32)
		swap_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		swap_hint_label = _label(swap_panel, T("pr9_swap_hint"), 13, INK, Vector2(16, 44), PR9_SWAP_SIZE.x - 32.0, 22)
		swap_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		swap_keep_button = _compact_button(swap_panel, T("pr9_swap_keep_btn"), Vector2((PR9_SWAP_SIZE.x - 200.0) * 0.5, PR9_SWAP_SIZE.y - 48.0), Vector2(200, 40), 16, _on_swap_keep_pressed)
		swap_keep_button.name = "SwapKeepButton"
		# 기본 강조: 금테 + 밝은 금 글자(기본 선택지)
		swap_keep_button.add_theme_stylebox_override("normal", _box(Color(0.24, 0.18, 0.06, 1.0), TH_GOLD_EDGE, 3, 9, true))
		swap_keep_button.add_theme_stylebox_override("hover", _box(Color(0.32, 0.24, 0.08, 1.0), TH_GOLD_BRIGHT, 3, 9, true))
		swap_keep_button.add_theme_color_override("font_color", TH_GOLD_BRIGHT)
	swap_panel.visible = true
	swap_hint_label.text = T("pr9_swap_hint")
	_refresh_swap_prompt_buttons()
	if swap_keep_button != null:
		swap_keep_button.grab_focus()   # 기본 강조 — Enter 로 바로 [그대로 진행]
	_sfx("click")


func _refresh_swap_prompt_buttons() -> void:
	for c in swap_pick_buttons.values():
		_free_node(c)
	swap_pick_buttons.clear()
	if runner == null or swap_panel == null:
		return
	var alive: Array = runner.alive_allies()
	for i in range(alive.size()):
		var u: Dictionary = alive[i]
		var uid: String = str(u["id"])
		var sid: String = str(u["slot_id"])
		var ru: Dictionary = _r_of(uid)
		var nm: String = _unit_name(ru) if not ru.is_empty() else ""
		var txt: String = T("pr8_roster_chip_name", {"s": _slot_display(sid), "n": nm}) if nm != "" else T("pr8_roster_chip", {"s": _slot_display(sid), "t": _talent_label(ru)})
		var col: int = i % 2
		var row: int = int(i / 2)
		var b := _compact_button(swap_panel, txt, Vector2(16.0 + float(col) * 266.0, 72.0 + float(row) * 36.0), Vector2(258, 32), 12, _on_swap_pick.bind(uid))
		b.name = "SwapPick_" + uid
		b.toggle_mode = true
		b.button_pressed = swap_pick_first == uid
		b.z_index = 71
		swap_pick_buttons[uid] = b


func _on_swap_pick(uid: String) -> void:
	if not swap_prompt_open or runner == null:
		return
	_sfx("click")
	if swap_pick_first == "":
		swap_pick_first = uid
		if swap_hint_label != null:
			swap_hint_label.text = T("pr9_swap_pick_hint")
		_refresh_swap_prompt_buttons()
		return
	if swap_pick_first == uid:
		swap_pick_first = ""
		if swap_hint_label != null:
			swap_hint_label.text = T("pr9_swap_hint")
		_refresh_swap_prompt_buttons()
		return
	var a_id: String = swap_pick_first
	var r: Dictionary = runner.choose_swap_positions(a_id, uid)
	if not bool(r.get("ok", false)):
		swap_pick_first = ""
		if swap_hint_label != null:
			swap_hint_label.text = T("pr9_swap_hint")
		_refresh_swap_prompt_buttons()
		return
	_apply_swap_views(a_id, uid)
	_close_swap_prompt()
	_float_at(T("pr9_swap_done_float"), uid, GOLD, 20)
	_sfx("shield")


## 엔진에서 자리가 바뀐 두 아군 타일을 새 슬롯 자리로 옮기고 Y-Sort·충돌 완화·클릭 카드를 갱신한다.
func _apply_swap_views(a_id: String, b_id: String) -> void:
	for id in [a_id, b_id]:
		if not views.has(id) or runner == null:
			continue
		var u: Dictionary = runner.get_unit(id)
		var v: UnitView = views[id]
		var sid: String = str(u["slot_id"])
		var np: Vector2 = _ally_view_pos(sid)
		v.set_home(np)
		v.set_meta("home_pos", np)
		v.set_meta("ground_y", np.y)
		_apply_crowd_look(v, sid)
		_slot_of_entity[id] = sid
	_apply_y_sort()


func _on_swap_keep_pressed() -> void:
	choose_swap_keep()


## [그대로 진행](기본). 엔진의 자리 교체 대기를 닫고 전투를 이어 간다.
func choose_swap_keep() -> void:
	if runner == null or not swap_prompt_open:
		return
	runner.choose_swap_keep()
	_close_swap_prompt()
	_sfx("click")


func _close_swap_prompt() -> void:
	swap_prompt_open = false
	swap_pick_first = ""
	for c in swap_pick_buttons.values():
		_free_node(c)
	swap_pick_buttons.clear()
	if swap_panel != null and is_instance_valid(swap_panel):
		swap_panel.visible = false
