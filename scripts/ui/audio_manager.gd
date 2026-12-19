extends Node
## 오디오 관리자 (Main 씬의 `AudioManager` 노드) — BGM 루프 + SFX 12종 + 음소거.
##
## · 규칙 판정과 무관한 연출 전용이다. battle_board.gd 가 엔진 이벤트를 보고 `play_sfx("sword")` 처럼 부른다.
## · 파일 이름·경로는 고정(주경님이 나중에 소리만 갈아끼울 수 있게): res://assets/audio/ 아래 아래 표 그대로.
## · 웹 자동재생 정책: BGM 은 첫 클릭/탭/키 입력 뒤에야 시작한다(그 전에는 조용히 대기).
## · headless(테스트) 에서는 실제 재생·로드를 하지 않지만, 겹침 제한 같은 판정과 재생 횟수 집계는 똑같이 돈다.
## · 오디오 파일 로드에 실패해도 게임 진행에는 지장이 없다(그냥 소리만 안 남).
##
## API: play_sfx(name, now_ms=-1) -> bool · start_bgm() · set_muted(bool) · toggle_muted() · is_muted()
##      is_bgm_started() · is_bgm_playing() · get_play_count(name) · SFX_FILES · BGM_FILE

const AUDIO_DIR := "res://assets/audio/"
const BGM_FILE := "bgm_frost_pass.ogg"
## 이름 → 파일. 이 표의 파일 이름은 바꾸지 않는다.
const SFX_FILES := {
	"sword": "sfx_sword.wav",    # 검 / 타격
	"bow": "sfx_bow.wav",        # 활
	"magic": "sfx_magic.wav",    # 마법 / 얼음
	"chain": "sfx_chain.wav",    # 연쇄 릴레이 발동
	"shield": "sfx_shield.ogg",  # 보호막 / 방어
	"win": "sfx_win.wav",        # 승리
	"lose": "sfx_lose.wav",      # 패배
	"click": "sfx_click.ogg",    # UI 클릭 · 무기/자리 스왑
	## PR4b 추가 4종(CC0) — 여관 상점·힐러 연출
	"coin_sell": "sfx_coin_sell.ogg",            # 전리품 판매
	"reroll_shuffle": "sfx_reroll_shuffle.ogg",  # 리롤(카드 섞기)
	"jackpot_chime": "sfx_jackpot_chime.ogg",    # `잭팟!` 후보 등장
	"heal_cast": "sfx_heal_cast.wav"             # 힐러 치유
}
## 같은 소리의 최소 간격(ms). 한 틱(50ms)에 여러 번 겹쳐 울리지 않게 한다.
const MIN_GAP_MS := {
	"sword": 90, "bow": 90, "magic": 110, "chain": 130,
	"shield": 140, "win": 600, "lose": 600, "click": 50,
	"coin_sell": 60, "reroll_shuffle": 80, "jackpot_chime": 250, "heal_cast": 150
}
## 볼륨(dB). BGM 은 SFX 보다 작게.
const SFX_VOLUME_DB := {
	"sword": -6.0, "bow": -6.0, "magic": -7.0, "chain": -5.0,
	"shield": -8.0, "win": -3.0, "lose": -3.0, "click": -8.0,
	"coin_sell": -4.0, "reroll_shuffle": -2.0, "jackpot_chime": -3.0, "heal_cast": -4.0
}
const BGM_VOLUME_DB := -18.0
const SFX_VOICES := 6          # 동시에 울릴 수 있는 SFX 수 (넘치면 새 소리는 건너뜀)

var enabled: bool = true       # false(headless)면 로드·재생을 하지 않는다
var _muted: bool = false
var _bgm_started: bool = false
var _bgm: AudioStreamPlayer = null
var _sfx_players: Array = []
var _streams: Dictionary = {}
var _last_ms: Dictionary = {}
var _counts: Dictionary = {}


func _ready() -> void:
	name = "AudioManager"
	enabled = DisplayServer.get_name() != "headless"
	if not enabled:
		return
	_bgm = AudioStreamPlayer.new()
	_bgm.name = "Bgm"
	_bgm.volume_db = BGM_VOLUME_DB
	add_child(_bgm)
	_bgm.stream = _load_stream(BGM_FILE)
	_bgm.finished.connect(_on_bgm_finished)
	for i in range(SFX_VOICES):
		var p := AudioStreamPlayer.new()
		p.name = "Sfx%d" % i
		add_child(p)
		_sfx_players.append(p)
	for key in SFX_FILES.keys():
		_streams[key] = _load_stream(str(SFX_FILES[key]))


func _load_stream(file: String) -> AudioStream:
	var path: String = AUDIO_DIR + file
	if not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStream


## 첫 사용자 입력(클릭·탭·키) 뒤에 BGM 시작. 입력은 가로채지 않는다.
func _input(event: InputEvent) -> void:
	if _bgm_started:
		return
	var gesture: bool = false
	if event is InputEventMouseButton and event.pressed:
		gesture = true
	elif event is InputEventScreenTouch and event.pressed:
		gesture = true
	elif event is InputEventKey and event.pressed:
		gesture = true
	if gesture:
		start_bgm()


## BGM 시작(이미 시작했으면 무시). 음소거 중이어도 "시작됨"으로 기록하고, 해제하면 들린다.
func start_bgm() -> void:
	if _bgm_started:
		return
	_bgm_started = true
	if _bgm != null and _bgm.stream != null:
		_bgm.play()


func _on_bgm_finished() -> void:
	# 루프 import 가 꺼진 파일로 갈아끼워도 BGM 이 이어지게 한다
	if _bgm_started and _bgm != null and _bgm.stream != null:
		_bgm.play()


func is_bgm_started() -> bool:
	return _bgm_started


func is_bgm_playing() -> bool:
	return _bgm != null and _bgm.playing


## 효과음 재생 요청. 재생을 받아들였으면 true. 음소거·최소 간격·동시 재생 수 제한에 걸리면 false.
## now_ms 를 주면(테스트) 그 시각을 쓰고, 없으면 실제 시계를 쓴다.
func play_sfx(sfx_name: String, now_ms: int = -1) -> bool:
	if not SFX_FILES.has(sfx_name) or _muted:
		return false
	var now: int = now_ms if now_ms >= 0 else Time.get_ticks_msec()
	var gap: int = int(MIN_GAP_MS.get(sfx_name, 80))
	if _last_ms.has(sfx_name) and now - int(_last_ms[sfx_name]) < gap:
		return false
	var player: AudioStreamPlayer = null
	if enabled:
		if _streams.get(sfx_name) == null:
			return false
		for p in _sfx_players:
			if not (p as AudioStreamPlayer).playing:
				player = p
				break
		if player == null:
			return false     # 동시 재생 수 제한
	_last_ms[sfx_name] = now
	_counts[sfx_name] = int(_counts.get(sfx_name, 0)) + 1
	if player != null:
		player.stream = _streams[sfx_name]
		player.volume_db = float(SFX_VOLUME_DB.get(sfx_name, -6.0))
		player.play()
	return true


func get_play_count(sfx_name: String) -> int:
	return int(_counts.get(sfx_name, 0))


func reset_counts() -> void:
	_counts.clear()
	_last_ms.clear()


## 음소거: BGM·SFX 모두. 마스터 버스를 끄고 SFX 요청도 받지 않는다.
func set_muted(on: bool) -> void:
	_muted = on
	if enabled:
		var bus: int = AudioServer.get_bus_index("Master")
		if bus >= 0:
			AudioServer.set_bus_mute(bus, on)


func toggle_muted() -> bool:
	set_muted(not _muted)
	return _muted


func is_muted() -> bool:
	return _muted
