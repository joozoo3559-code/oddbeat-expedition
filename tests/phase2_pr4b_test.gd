extends SceneTree
## 《오프클래스》 Phase 2 PR4b — 힐러 도트 · 0원 코드 모션/이펙트 · 게임 UI 테마 · 효과음 4종 · 겹침 수정 · `최대 인원` 라벨 (헤드리스)
##
## 실행:
##   godot --headless --path . --script tests/phase2_pr4b_test.gd
##
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` 목록 + exit code 1)
## 이 PR 은 연출·UI·에셋 매핑만 바꾼다 — 규칙·수치·RNG 는 phase2_pr1~4a 가 지킨다.

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")
const AudioMgr = preload("res://scripts/ui/audio_manager.gd")
const P2B = preload("res://scripts/ui/phase2_board.gd")

const HEALER_PNG := "res://assets/sprites/healer.png"
const MAGE_PNG := "res://assets/sprites/mage.png"
## PR5: Phase 2 UI 는 종족 도트 우선 — 힐러 유닛의 종족 도트(인간·엘프)를 기대한다
const RACE_HUMAN_PNG := "res://assets/sprites/race_human.png"
const RACE_ELF_PNG := "res://assets/sprites/race_elf.png"
const P_PATH: String = "user://test_p4b_profile.json"
const R_PATH: String = "user://test_p4b_run.json"
const NEW_SFX := {"coin_sell": "sfx_coin_sell.ogg", "reroll_shuffle": "sfx_reroll_shuffle.ogg",
	"jackpot_chime": "sfx_jackpot_chime.ogg", "heal_cast": "sfx_heal_cast.wav"}
const OLD_SFX := {"sword": "sfx_sword.wav", "bow": "sfx_bow.wav", "magic": "sfx_magic.wav", "chain": "sfx_chain.wav",
	"shield": "sfx_shield.ogg", "win": "sfx_win.wav", "lose": "sfx_lose.wav", "click": "sfx_click.ogg"}
const INACTIVE: Array = ["fearless", "giver", "optimist", "pessimist"]

var _pass: int = 0
var _fail: int = 0
var _fail_msgs: Array = []
var d: Dictionary = {}
var rr


func check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		_fail_msgs.append(msg)
		print("[FAIL] ", msg)


func _initialize() -> void:
	var loaded: Dictionary = V.load_file()
	if not loaded["ok"]:
		print("FAIL: phase2_data.json 로드 실패 ", loaded["errors"])
		quit(1)
		return
	d = loaded["data"]
	rr = RunRules.new(d)
	_t_data_contract()
	_t_sprite_static()
	await _t_audio_static()
	await _t_unit_motion()
	await _t_ui_theme()
	await _t_prep_party_cap_and_healer()
	await _t_tavern_layout_and_sfx()
	await _t_battle_fx()
	print("")
	if _fail == 0:
		print("PASS: %d checks, 0 failed" % _pass)
		quit(0)
	else:
		print("FAIL: %d checks, %d failed" % [_pass + _fail, _fail])
		for m in _fail_msgs:
			print("  - ", m)
		quit(1)


# ───────────────────────── 도우미 ─────────────────────────

func profile_with(nodes: Dictionary = {}, shard: int = 0, upg: Dictionary = {}) -> Dictionary:
	var p: Dictionary = rr.new_profile()
	for k in upg.keys():
		p["upgrades"][k] = upg[k]
	for k in nodes.keys():
		p["node_ranks"][k] = nodes[k]
	p["shard"] = shard
	return p


func unit(id: String, race: String, cls: String, pers: String, w: String = "sword", k: int = 0) -> Dictionary:
	var o: Dictionary = {"sword": 0, "bow": 0, "staff": 0, "shield": 0}
	return {"entity_id": id, "race_id": race, "class_id": cls, "personality_id": pers, "k": k, "gear": {"weapon_id": w, "xp": 0, "options": o}}


func _draft_all(run: Dictionary) -> void:
	while str(run["phase"]) == "START_DRAFT":
		rr.choose_start(run, str(run["pending_candidates"][0]["entity_id"]))


func started(seed_in: int = 42, nodes: Dictionary = {}, upg: Dictionary = {}) -> Array:
	var p: Dictionary = profile_with(nodes, 0, upg)
	var run: Dictionary = rr.start_run(p, seed_in)["run"]
	_draft_all(run)
	return [p, run]


## 보상(여관 상점) 전리품 단계까지 간 런.
func at_reward(seed_in: int = 42, nodes: Dictionary = {}, upg: Dictionary = {}) -> Array:
	var pr: Array = started(seed_in, nodes, upg)
	var run: Dictionary = pr[1]
	rr.auto_place(run)
	rr.begin_battle(run)
	var f: Dictionary = rr.finish_battle(pr[0], run, "WIN", [])
	return [pr[0], run, f]


func _make_board(audio: Node = null):
	var b = P2R.new()
	b.configure_paths(P_PATH, R_PATH)
	root.add_child(b)
	b.setup(d, audio)
	return b


func _texts(b) -> Array:
	return b.all_texts()


func _has(b, needle: String) -> bool:
	for t in _texts(b):
		if str(t).find(needle) >= 0:
			return true
	return false


func _collect_buttons(n: Node, bad: Array) -> void:
	if n is Button and (n as Button).is_visible_in_tree():
		var r: Rect2 = (n as Button).get_global_rect()
		if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
			bad.append("%s %s" % [(n as Button).text, str(r)])
	for c in n.get_children():
		_collect_buttons(c, bad)


func _in_bounds(b, label: String) -> void:
	var bad: Array = []
	_collect_buttons(b, bad)
	check(bad.is_empty(), "UI %s: 버튼이 1280×720 안 (%s)" % [label, str(bad.slice(0, 3))])


func _no_forbidden(b, label: String) -> void:
	var bad: Array = []
	for t in _texts(b):
		var s: String = str(t)
		for w in ["fearless", "giver", "optimist", "pessimist", "무모", "✕", "✖"]:
			if s.find(w) >= 0:
				bad.append(s)
	check(bad.is_empty(), "UI %s: 비활성 성향·✕ 미노출 (%s)" % [label, str(bad.slice(0, 2))])


func _textures(n: Node, out: Array) -> void:
	if n is TextureRect and (n as TextureRect).texture != null:
		out.append((n as TextureRect).texture)
	for c in n.get_children():
		_textures(c, out)


func _uses_healer_texture(n: Node, path: String = HEALER_PNG) -> bool:
	var tex: Array = []
	_textures(n, tex)
	var want: Texture2D = UnitView.load_sprite(path)
	return want != null and tex.has(want)


## 레이아웃 rect: 라벨은 요청한 크기(want_size)를 쓴다 — 헤드리스는 폰트 줄 높이가 3배로 부풀려 측정되기 때문(실제 렌더 값과 다름).
func _wr(c: Control) -> Rect2:
	var r: Rect2 = c.get_global_rect()
	if c is Label and c.has_meta("want_size"):
		r.size = c.get_meta("want_size")
	return r


func _rect_hit(a: Control, b: Control) -> bool:
	return _wr(a).intersects(_wr(b))


# ───────────────────────── 1. 데이터 계약 ─────────────────────────

func _t_data_contract() -> void:
	check(int(d["schema_version"]) == 2 and str(d["rules_revision"]) == "pr8b_chain_classes_01", "데이터: schema_version 2 · rules_revision pr8b_chain_classes_01 유지")
	check(d["qa_fixtures"].size() == 19, "데이터: qa_fixtures 19개 유지")
	check(str(d["ui_text"].get("run_party_cap", "")) == "최대 인원 {n}명" and V.UI_TEXT_KEYS.has("run_party_cap"), "데이터: ui_text.run_party_cap 등록(+ validator UI_TEXT_KEYS)")
	check(V.validate(d)["ok"], "데이터: 검증 통과")
	# 문자열 리터럴 바깥에서 `숫자.숫자` 가 나오면 float (JSON 파서는 정수도 float 로 읽으므로 원문을 본다)
	var floats: int = 0
	var txt: String = FileAccess.get_file_as_string("res://data/phase2_data.json")
	var in_str: bool = false
	var esc: bool = false
	var prev: String = ""
	for i in range(txt.length()):
		var ch: String = txt[i]
		if in_str:
			if esc:
				esc = false
			elif ch == "\\":
				esc = true
			elif ch == "\"":
				in_str = false
		elif ch == "\"":
			in_str = true
		elif ch == "." and prev >= "0" and prev <= "9" and i + 1 < txt.length() and txt[i + 1] >= "0" and txt[i + 1] <= "9":
			floats += 1
		prev = ch
	check(floats == 0, "데이터: float 0개 (%d)" % floats)


# ───────────────────────── 2. 힐러 스프라이트(정적) ─────────────────────────

func _t_sprite_static() -> void:
	check(str(UnitView.CLASS_SPRITES.get("H", "")) == "healer.png", "스프라이트: CLASS_SPRITES[H] == healer.png")
	for pid in ["effort", "sociopath", "cautious", "coward", "empath", "greedy", "impulsive"]:
		check(UnitView.sprite_path_for(false, "H", pid, "") == HEALER_PNG, "스프라이트: H·%s → healer.png (소시오패스도 동일)" % pid)
	check(UnitView.sprite_path_for(false, "H", "effort", "") != UnitView.sprite_path_for(false, "M", "effort", ""), "스프라이트: 힐러 ≠ 마법사 경로")
	check(UnitView.sprite_path_for(false, "M", "effort", "") == MAGE_PNG and UnitView.sprite_path_for(false, "W", "x", "") == "res://assets/sprites/warrior.png" and UnitView.sprite_path_for(false, "R", "x", "") == "res://assets/sprites/ranger.png", "스프라이트: W/M/R 매핑 불변")
	check(UnitView.sprite_path_for(false, "R", "sociopath", "") == "res://assets/sprites/sociopath_ranger.png", "스프라이트: 소시오패스 레인저 도트 불변")
	check(ResourceLoader.exists(HEALER_PNG) and UnitView.load_sprite(HEALER_PNG) != null, "스프라이트: healer.png 존재 · 로드")
	var t: Texture2D = UnitView.load_sprite(HEALER_PNG)
	check(t != null and t.get_width() == 256 and t.get_height() == 256, "스프라이트: healer.png 256×256")
	check(UnitView.sprite_flip_h_for(false, "") == false, "스프라이트: 아군은 뒤집지 않음")


# ───────────────────────── 3. 오디오(정적) ─────────────────────────

func _t_audio_static() -> void:
	await process_frame
	for k in NEW_SFX.keys():
		check(str(AudioMgr.SFX_FILES.get(k, "")) == NEW_SFX[k], "오디오: SFX_FILES[%s] == %s" % [k, NEW_SFX[k]])
		check(ResourceLoader.exists(AudioMgr.AUDIO_DIR + NEW_SFX[k]) and load(AudioMgr.AUDIO_DIR + NEW_SFX[k]) is AudioStream, "오디오: %s 로드" % NEW_SFX[k])
		check(AudioMgr.MIN_GAP_MS.has(k) and AudioMgr.SFX_VOLUME_DB.has(k), "오디오: MIN_GAP_MS · SFX_VOLUME_DB 엔트리 %s" % k)
	check(int(AudioMgr.MIN_GAP_MS["coin_sell"]) == 60 and int(AudioMgr.MIN_GAP_MS["reroll_shuffle"]) == 80 and int(AudioMgr.MIN_GAP_MS["jackpot_chime"]) == 250 and int(AudioMgr.MIN_GAP_MS["heal_cast"]) == 150, "오디오: 최소 간격 60/80/250/150ms")
	check(is_equal_approx(float(AudioMgr.SFX_VOLUME_DB["coin_sell"]), -4.0) and is_equal_approx(float(AudioMgr.SFX_VOLUME_DB["reroll_shuffle"]), -2.0) and is_equal_approx(float(AudioMgr.SFX_VOLUME_DB["jackpot_chime"]), -3.0) and is_equal_approx(float(AudioMgr.SFX_VOLUME_DB["heal_cast"]), -4.0), "오디오: 볼륨 -4/-2/-3/-4 dB")
	for k in OLD_SFX.keys():
		check(str(AudioMgr.SFX_FILES.get(k, "")) == OLD_SFX[k], "오디오: 기존 %s 키·파일명 불변" % k)
	check(AudioMgr.SFX_FILES.size() == 12, "오디오: SFX 12종")
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	await process_frame
	for k in NEW_SFX.keys():
		check(audio.play_sfx(k, 10000), "오디오: headless %s 재생 요청 허용" % k)
		check(audio.get_play_count(k) == 1, "오디오: %s 집계 1" % k)
	check(not audio.play_sfx("coin_sell", 10010) and audio.get_play_count("coin_sell") == 1, "오디오: 최소 간격 안의 재요청 거부")
	check(audio.play_sfx("coin_sell", 10100) and audio.get_play_count("coin_sell") == 2, "오디오: 간격 뒤 재요청 허용 → 집계 2")
	audio.set_muted(true)
	for k in NEW_SFX.keys():
		check(not audio.play_sfx(k, 20000), "오디오: 음소거 중 %s 거부" % k)
	check(audio.get_play_count("heal_cast") == 1, "오디오: 음소거 중에는 집계가 늘지 않음")
	audio.set_muted(false)
	check(audio.play_sfx("heal_cast", 30000), "오디오: 음소거 해제 뒤 재생 허용")
	audio.queue_free()


# ───────────────────────── 4. 유닛 모션(돌진 + 기울기 + 복원) ─────────────────────────

func _t_unit_motion() -> void:
	var holder := Control.new()
	root.add_child(holder)
	var v := UnitView.new()
	holder.add_child(v)
	v.configure({"id": "t1", "is_enemy": false, "slot": "F1", "sprite": HEALER_PNG, "name": "t", "weapon_icon": ""})
	v.position = Vector2(300, 200)
	await process_frame
	v.play_attack(Vector2.RIGHT)
	var tw: Tween = v._motion_tween
	tw.custom_step(0.07)
	check(v.position.x > 300.0 + 40.0 - 0.5 and v.position.x <= 300.0 + 48.0 + 0.5, "모션: 근접 돌진 40~48px (%f)" % (v.position.x - 300.0))
	check(v.rotation > deg_to_rad(6.0) - 0.001 and v.rotation <= deg_to_rad(8.0) + 0.001, "모션: 진행 방향(오른쪽)으로 6~8° 기울기 (%f°)" % rad_to_deg(v.rotation))
	tw.custom_step(0.5)
	check(is_zero_approx(v.rotation) and v.position == Vector2(300, 200), "모션: 끝나면 rotation 0 · 제자리 정확히 복원")
	v.play_attack(Vector2.LEFT)
	v._motion_tween.custom_step(0.07)
	check(v.rotation < 0.0, "모션: 왼쪽 공격은 반대로 기울기")
	v.play_hit()   # 공격 도중 피격으로 끊어도 기울기가 남지 않아야 한다
	check(is_zero_approx(v.rotation), "모션: 끊긴 공격의 기울기 정리(_reset_motion)")
	v._motion_tween.custom_step(1.0)
	check(v.position == Vector2(300, 200) and is_zero_approx(v.rotation), "모션: 피격 뒤에도 제자리·0°")
	v.play_attack(Vector2.RIGHT, UnitView.ATTACK_DISTANCE, 3.0)
	v._motion_tween.custom_step(0.07)
	check(v.rotation > 0.0 and v.rotation < deg_to_rad(4.0), "모션: 원거리 반동은 작은 기울기(3°)")
	v._motion_tween.custom_step(1.0)
	v.play_punch()
	v._punch_tween.custom_step(0.05)
	check(is_equal_approx(v.scale.x, UnitView.PUNCH_SCALE), "모션: 펀치 스케일 1.08")
	v._punch_tween.custom_step(0.5)
	check(v.scale == Vector2.ONE, "모션: 펀치 뒤 스케일 1.0 복원")
	check(UnitView.ATTACK_DISTANCE >= 40.0 and UnitView.ATTACK_DISTANCE <= 48.0 and UnitView.ATTACK_TILT_DEG >= 6.0 and UnitView.ATTACK_TILT_DEG <= 8.0, "모션: 상수 범위(돌진 40~48 · 기울기 6~8°)")
	holder.queue_free()


# ───────────────────────── 5. UI 테마 ─────────────────────────

func _themed(btn: Button, label: String) -> void:
	var ok: bool = true
	for k in ["normal", "hover", "pressed", "disabled"]:
		ok = ok and btn.has_theme_stylebox_override(k) and btn.get_theme_stylebox(k) is StyleBoxFlat
	check(ok, "테마: %s — normal/hover/pressed/disabled StyleBoxFlat 오버라이드" % label)
	if not ok:
		return
	var n: StyleBoxFlat = btn.get_theme_stylebox("normal")
	var h: StyleBoxFlat = btn.get_theme_stylebox("hover")
	var p: StyleBoxFlat = btn.get_theme_stylebox("pressed")
	var o: StyleBoxFlat = btn.get_theme_stylebox("disabled")
	check(n.border_width_left >= 2 and n.corner_radius_top_left >= 8 and n.corner_radius_top_left <= 10, "테마: %s — 테두리 2px · 모서리 8~10" % label)
	check(h.bg_color.get_luminance() > n.bg_color.get_luminance() and p.bg_color.get_luminance() < n.bg_color.get_luminance(), "테마: %s — 호버는 밝게 · 눌림은 어둡게" % label)
	check(p.content_margin_top > n.content_margin_top, "테마: %s — 눌림은 안쪽으로 내려감" % label)
	check(o.bg_color != n.bg_color and btn.has_theme_color_override("font_disabled_color") and btn.has_theme_color_override("font_hover_color") and btn.has_theme_color_override("font_pressed_color"), "테마: %s — 비활성 배경·글자색 구분" % label)
	check(btn.has_theme_stylebox_override("focus"), "테마: %s — 포커스 스타일" % label)


func _t_ui_theme() -> void:
	var b = _make_board(null)
	await process_frame
	b.profile = profile_with({}, 12)
	b.run = null
	b.show_lobby()
	_themed(b.new_button, "로비 `새 원정 시작`")
	_themed(b.node_buttons["meta_hp"], "노드 구매 버튼(구매 가능)")
	_themed(b.node_buttons["unlock_party5"], "노드 구매 버튼(잠김)")
	_themed(b.classic_button, "`1막 클래식`")
	_themed(b.preview_button, "`2막 미리보기`")
	_themed(b._sound_button, "소리 토글")
	for sp in b._speed_buttons.keys():
		_themed(b._speed_buttons[sp], "배속 %s" % str(sp))
	var card: Panel = b.upgrade_cards["meta_hp"]["panel"]
	var cst: StyleBoxFlat = card.get_theme_stylebox("panel")
	check(cst is StyleBoxFlat and cst.corner_radius_top_left == 10 and cst.border_width_left >= 2 and cst.shadow_size > 0, "테마: 노드 카드 — 모서리 10 · 테두리 · 그림자")
	var states: Dictionary = {}
	for id in b.upgrade_cards.keys():
		states[b.upgrade_cards[id]["state"]] = b.upgrade_cards[id]["panel"].get_theme_stylebox("panel").border_color
	check(states.size() >= 2 and states.values().size() == states.values().filter(func(c): return c is Color).size(), "테마: 노드 카드 상태색 구분 유지")
	_in_bounds(b, "로비(테마)")
	_no_forbidden(b, "로비(테마)")

	# 드래프트 카드/버튼
	b.start_new_run(61)
	check(b.screen == "DRAFT", "테마: 시작 후보 화면")
	_themed(b.confirm_button, "`전투 시작`급 확정 버튼")
	var cid: String = b.cand_buttons.keys()[0]
	var cpan: Panel = b.cand_buttons[cid]["panel"]
	var cs: StyleBoxFlat = cpan.get_theme_stylebox("panel")
	check(cs.border_color == P2R.PANEL_BORDER and cs.bg_color.get_luminance() < 0.15 and cs.corner_radius_top_left == 10, "테마: 드래프트 카드 — 청동 테두리 · 짙은 남청 · 모서리 10")
	b.cand_buttons[cid]["button"].pressed.emit()
	check(b.cand_buttons[cid]["panel"].get_theme_stylebox("panel").border_color == P2R.GOLD, "테마: 선택한 카드는 금색 테두리")
	_in_bounds(b, "드래프트(테마)")
	b.confirm_start()

	# 준비
	check(b.screen == "PREP", "테마: 준비 화면")
	_themed(b.start_button, "`전투 시작`")
	_themed(b.auto_button, "`자동 추천 배치`")
	for rb in b.roster_buttons.values():
		_themed(rb, "준비 보유자 버튼")
		break
	_in_bounds(b, "준비(테마)")
	_no_forbidden(b, "준비(테마)")

	# 여관 상점(전리품 → 영입)
	var rw: Array = at_reward(42)
	b.profile = rw[0]
	b.run = rw[1]
	b.show_reward()
	var eid: String = str(b.run["roster"][0]["entity_id"])
	_themed(b.loot_buttons[eid]["replace"], "`교체`")
	check(b.loot_buttons[eid]["absorb"] == null, "테마(PR8): 흡수 버튼 없음(비활성·숨김)")
	_themed(b.sell_button, "`판매`")
	_in_bounds(b, "여관 전리품(테마)")
	_no_forbidden(b, "여관 전리품(테마)")
	check(b.sell_loot(), "테마: 판매 → 영입 단계")
	_themed(b.recruit_reroll_button, "`리롤`")
	for rid in b.recruit_buttons.keys():
		_themed(b.recruit_buttons[rid], "`영입`")
		break
	for tid in b.train_buttons.keys():
		_themed(b.train_buttons[tid], "`단련 +1`")
		break
	_in_bounds(b, "여관 영입(테마)")
	_no_forbidden(b, "여관 영입(테마)")

	# 정산
	var st: Array = started(7)
	b.profile = st[0]
	b.run = st[1]
	b.run["outcome"] = "LOSS"
	b.run["cleared_count"] = 0
	b.run["shard_gained"] = 0
	b.show_settle()
	check(b.screen == "SETTLE" and b.lobby_button != null, "테마: 정산 화면")
	_themed(b.lobby_button, "`로비로 돌아가기`")
	_in_bounds(b, "정산(테마)")
	_no_forbidden(b, "정산(테마)")
	b.queue_free()


# ───────────────────────── 6. 준비 화면: 최대 인원 · 힐러 스프라이트 · 소리 토글 ─────────────────────────

func _t_prep_party_cap_and_healer() -> void:
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	var b = _make_board(audio)
	await process_frame
	# 기본 런 → 최대 인원 4명
	b.profile = profile_with({}, 0)
	b.run = null
	b.show_lobby()
	check(b.find_button("소리 ON") != null, "소리: 로비에서도 `소리 ON` 이 보임")
	check(not b._sound_button.get_global_rect().intersects(b.classic_button.get_global_rect()) and not b._sound_button.get_global_rect().intersects(b.preview_button.get_global_rect()), "소리: 로비에서 `1막 클래식`·`2막 미리보기`와 겹치지 않음")
	_in_bounds(b, "로비 소리 버튼")
	b._sound_button.pressed.emit()
	check(audio.is_muted() and b.find_button("소리 OFF") != null, "소리: 로비에서 끄기 → `소리 OFF`")
	b.start_new_run(61)
	check(b.find_button("소리 OFF") != null and b._sound_button.visible, "소리: 화면을 옮겨도 음소거 상태 표시 유지")
	b._sound_button.pressed.emit()
	check(not audio.is_muted() and b.find_button("소리 ON") != null, "소리: 다시 켜기")
	b.cand_buttons[b.cand_buttons.keys()[0]]["button"].pressed.emit()
	b.confirm_start()
	check(b.screen == "PREP" and b.party_cap_label != null, "최대 인원: 준비 화면에 party_cap_label")
	check(b.party_cap_label.text == "최대 인원 4명", "최대 인원: 기본 런 `최대 인원 4명` (%s)" % b.party_cap_label.text)
	var pr: Rect2 = _wr(b.party_cap_label)
	check(pr.position.x >= 0.0 and pr.end.x <= 1280.0 and pr.position.y >= 0.0 and pr.end.y <= 638.0, "최대 인원: 1280×720 안 · 하단 바 위")
	var clash: Array = []
	for vid in b.views.keys():
		if pr.intersects((b.views[vid] as Control).get_global_rect()):
			clash.append(vid)
	for ctl in [b.auto_button, b.start_button, b._threat, b._info, b._banner]:
		if ctl != null and ctl.is_visible_in_tree() and pr.intersects(_wr(ctl)):
			clash.append(str(ctl.name))
	for rbtn in b.roster_buttons.values():
		if pr.intersects((rbtn as Control).get_global_rect()):
			clash.append("roster")
	check(clash.is_empty(), "최대 인원: 타일·버튼·안내와 겹치지 않음 (%s)" % str(clash))
	_in_bounds(b, "준비(최대 인원)")
	_no_forbidden(b, "준비(최대 인원)")
	# 해금 → 5명
	var b5 = _make_board(null)
	await process_frame
	b5.profile = profile_with({"unlock_party5": 1})
	b5.run = null
	b5.show_lobby()
	b5.start_new_run(61)
	while b5.screen == "DRAFT":
		b5.cand_buttons[b5.cand_buttons.keys()[0]]["button"].pressed.emit()
		b5.confirm_start()
	check(b5.screen == "PREP" and b5.party_cap_label != null and b5.party_cap_label.text == "최대 인원 5명", "최대 인원: unlock_party5 런 `최대 인원 5명`")
	b5.queue_free()

	# 힐러 스프라이트: 준비 타일 · 드래프트 카드 · 여관 후보 카드
	var pr2: Array = started(42)
	var run: Dictionary = pr2[1]
	var hu: Dictionary = unit("a_h", "human", "H", "cautious", "staff")
	run["roster"] = [hu]
	run["slots"] = {"F1": null, "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}
	rr.auto_place(run)
	b.profile = pr2[0]
	b.run = run
	b.show_prep()
	check(b.views.has("a_h") and b.views["a_h"].sprite_path() == RACE_HUMAN_PNG, "힐러: 준비 화면 타일 스프라이트 = 종족 도트 race_human.png (PR5)")
	check(b.views["a_h"].sprite_path() != MAGE_PNG, "힐러: 마법사 도트로 폴백하지 않음")
	_no_forbidden(b, "준비(힐러)")
	# PR8-a: 시작 후보(드래프트)·여관 후보 카드 스프라이트 = 무기 기본 역할 도트
	var drun2: Dictionary = rr.start_run(profile_with(), 44)["run"]
	var cands: Array = drun2["pending_candidates"]
	cands[0]["gear"]["weapon_id"] = "staff"
	cands[0]["class_id"] = "mage"
	cands[1]["gear"]["weapon_id"] = "sword"
	cands[1]["class_id"] = "warrior"
	b.profile = profile_with()
	b.run = drun2
	b.show_draft()
	var card0: Panel = b.cand_buttons[str(cands[0]["entity_id"])]["panel"]
	var card1: Panel = b.cand_buttons[str(cands[1]["entity_id"])]["panel"]
	check(_uses_healer_texture(card0, UnitView.role_sprite_path_for("mage")), "PR8: 시작 후보(드래프트) 카드 스프라이트 = 역할 도트(마법사 → mage.png)")
	check(not _uses_healer_texture(card1, UnitView.role_sprite_path_for("mage")) and _uses_healer_texture(card1, UnitView.role_sprite_path_for("warrior")), "PR8: 다른 역할 카드는 해당 역할 도트(전사 → warrior.png)")
	check(UnitView.role_sprite_path_for("tanker").ends_with("healer.png") and UnitView.role_sprite_path_for("archer").ends_with("ranger.png"), "PR8: 탱커·궁수 역할 도트 매핑(탱커는 임시 healer.png · 궁수 ranger.png)")
	# 여관 영입 후보
	var rw: Array = at_reward(42)
	rr.sell_loot(rw[1])
	rw[1]["pending_candidates"][0]["gear"]["weapon_id"] = "staff"
	rw[1]["pending_candidates"][0]["class_id"] = "mage"
	b.profile = rw[0]
	b.run = rw[1]
	b.show_reward()
	var first: String = str(rw[1]["pending_candidates"][0]["entity_id"])
	check(b.recruit_buttons.has(first), "PR8: 여관 후보 카드 존재")
	var shop_ok: bool = false
	for c in b._content.get_children():
		if c is Panel and _uses_healer_texture(c, UnitView.role_sprite_path_for("mage")):
			shop_ok = true
	check(shop_ok, "PR8: 여관 상점 후보 카드 스프라이트 = 역할 도트(마법사 → mage.png)")
	# 2막 체험 보드(phase2_board)도 UnitView 매핑을 공유
	check(UnitView.sprite_path_for(false, "H", "cautious", "") == HEALER_PNG and P2B.UnitView.CLASS_SPRITES.get("H", "") == "healer.png", "힐러: 2막 체험 보드도 같은 매핑(H → healer.png)")
	b.queue_free()
	audio.queue_free()


# ───────────────────────── 7. 여관 상점: 겹침 수정 · 효과음 ─────────────────────────

func _loot_run_with(n: int, seed_in: int = 42) -> Array:
	var rw: Array = at_reward(seed_in)
	var run: Dictionary = rw[1]
	var extra: Array = [unit("a_x1", "elf", "R", "coward", "bow", 1), unit("a_x2", "dwarf", "M", "greedy", "staff", 2),
		unit("a_x3", "goblin", "H", "empath", "staff", 0), unit("a_x4", "human", "W", "impulsive", "shield", 1)]
	while run["roster"].size() < n:
		run["roster"].append(extra[run["roster"].size() - 1])
	return rw


func _check_loot_layout(b, n: int) -> void:
	var tag: String = "보유 %d명" % n
	check(b.loot_title_label != null and b.loot_card != null, "겹침(%s): 전리품 부제·카드 참조" % tag)
	check(not _rect_hit(b.loot_title_label, b.loot_card), "겹침(%s): 부제 `전리품 — 누구에게 줄까요?` 와 전리품 카드 rect 교차 없음" % tag)
	check(b.loot_card.get_global_rect().position.y - _wr(b.loot_title_label).end.y >= 4.0, "겹침(%s): 부제와 카드 사이 간격 ≥ 4px" % tag)
	if b.greedy_hint != null:
		check(not _rect_hit(b.greedy_hint, b.loot_card), "겹침(%s): 욕심쟁이 안내와 전리품 카드 교차 없음" % tag)
	var last_row_bottom: float = 0.0
	var any_loss: bool = false
	var font: Font = b.loot_title_label.get_theme_default_font()
	for eid in b.loot_buttons.keys():
		var row: Control = b.loot_buttons[eid]["replace"].get_parent()
		last_row_bottom = maxf(last_row_bottom, row.get_global_rect().end.y)
		check(row.size.y >= 80.0 - 0.5, "겹침(%s): 행 높이 80 확보" % tag)
		check(b.loot_buttons[eid]["absorb"] == null and b.loot_preview_labels[eid]["absorb"] == null, "겹침(%s): %s 흡수 칸 없음(PR8 비활성·숨김)" % [tag, eid])
		for mode in ["replace"]:
			var lbl: Label = b.loot_preview_labels[eid][mode]
			var btn: Button = b.loot_buttons[eid][mode]
			check(not _rect_hit(lbl, btn), "겹침(%s): %s %s 미리보기 텍스트와 버튼 rect 교차 없음" % [tag, eid, mode])
			check(_wr(lbl).end.x <= btn.get_global_rect().position.x + 0.5, "겹침(%s): %s %s 버튼은 텍스트 오른쪽 옆" % [tag, eid, mode])
			check(btn.get_global_rect().position.y >= row.get_global_rect().position.y and btn.position.y + 32.0 <= row.size.y + 0.5, "겹침(%s): %s %s 버튼이 행 안" % [tag, eid, mode])
			check(lbl.text == b.loot_texts[eid][mode], "겹침(%s): 표시 문구 == loot_texts (문구 불변)" % tag)
			var lines: PackedStringArray = lbl.text.split("\n")
			check(lines.size() <= 4, "겹침(%s): %s %s 텍스트 %d줄" % [tag, eid, mode, lines.size()])
			var widest: float = 0.0
			for ln in lines:
				widest = maxf(widest, font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
			check(widest <= lbl.get_meta("want_size").x, "겹침(%s): %s %s 가장 긴 줄 %.0f ≤ %.0f (잘리지 않음)" % [tag, eid, mode, widest, lbl.get_meta("want_size").x])
			if lbl.text.find("손실 있음") >= 0:
				any_loss = true
				check(not _rect_hit(lbl, btn) and _wr(lbl).end.x <= btn.get_global_rect().position.x + 0.5, "겹침(%s): `손실 있음` 문구가 `교체` 버튼과 겹치지 않음" % tag)
	check(b.sell_button.get_global_rect().position.y >= last_row_bottom, "겹침(%s): 판매 버튼은 마지막 행 아래" % tag)
	check(b.sell_button.position.y + 40.0 <= 720.0, "겹침(%s): 판매 버튼 1280×720 안" % tag)
	_in_bounds(b, "여관 전리품 " + tag)
	_no_forbidden(b, "여관 전리품 " + tag)
	print("  [레이아웃 %s] 손실 문구 %s · 판매 버튼 y %.0f" % [tag, "있음" if any_loss else "없음", b.sell_button.position.y])


func _t_tavern_layout_and_sfx() -> void:
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	var b = _make_board(audio)
	await process_frame
	# 보유자 1·3·4·5명 레이아웃(세 번째 이후에서 겹치던 PR4a 경미 겹침 2건)
	for n in [1, 3, 4, 5]:
		var rw: Array = _loot_run_with(n)
		b.profile = rw[0]
		b.run = rw[1]
		b.show_reward()
		check(b.run["roster"].size() == n and b.loot_buttons.size() == n, "겹침: 보유 %d명 전리품 행 %d개" % [n, b.loot_buttons.size()])
		_check_loot_layout(b, n)
	# 손실 문구가 실제로 나오는 구성을 하나 보장: 좋은 장비를 가진 대원
	var rw2: Array = _loot_run_with(5, 77)
	rw2[1]["roster"][0]["gear"]["xp"] = 40
	b.profile = rw2[0]
	b.run = rw2[1]
	b.show_reward()
	_check_loot_layout(b, 5)
	# 욕심쟁이가 있을 때(힌트 줄)
	var rw3: Array = _loot_run_with(3, 91)
	rw3[1]["roster"][1]["personality_id"] = "greedy"
	b.profile = rw3[0]
	b.run = rw3[1]
	b.show_reward()
	check(b.greedy_hint != null, "겹침: 욕심쟁이 보유 시 안내 줄 표시")
	_check_loot_layout(b, 3)
	# 혼자 단련 쪽(_build_pick) 제목·메시지·행 겹침 없음
	var rw4: Array = _loot_run_with(4, 42)
	rr.sell_loot(rw4[1])
	b.profile = rw4[0]
	b.run = rw4[1]
	b.last_claim = {"sold": true, "price": 2}
	b.show_reward()
	var titles: Array = []
	for c in b._content.get_children():
		if c is Label and (c as Label).text == "혼자 단련":
			titles.append(c)
	check(titles.size() == 1, "겹침: `혼자 단련` 제목 1개")
	var rows: Array = []
	for tid in b.train_buttons.keys():
		rows.append(b.train_buttons[tid].get_parent())
	check(rows.size() == 4, "겹침: 단련 행 4개")
	var bad: int = 0
	for r in rows:
		if _rect_hit(titles[0], r):
			bad += 1
	check(bad == 0, "겹침: `혼자 단련` 제목과 단련 행 교차 없음")
	for lbl in b._content.get_children():
		if lbl is Label and (lbl as Label).text.begins_with("판매했어요") or (lbl is Label and (lbl as Label).text.find("동전") >= 0 and (lbl as Label).position.y > 120 and (lbl as Label).position.y < 140):
			for r in rows:
				check(not _rect_hit(lbl, r), "겹침: 판매 안내 문구와 단련 행 교차 없음")
				break
	_in_bounds(b, "여관 영입 4명")

	# ── 효과음 트리거 ──
	var rw5: Array = at_reward(42)
	b.profile = rw5[0]
	b.run = rw5[1]
	b.last_claim = {}
	b.show_reward()
	audio.reset_counts()
	check(b.sell_loot(), "효과음: 판매 성공")
	check(audio.get_play_count("coin_sell") == 1 and audio.get_play_count("click") == 0, "효과음: 판매 → coin_sell 1 (click 아님)")
	audio.reset_counts()
	check(rr.coins_of(b.run) >= 1 and b.reroll_candidates(), "효과음: 리롤 성공")
	check(audio.get_play_count("reroll_shuffle") == 1 and audio.get_play_count("click") == 0, "효과음: 리롤 → reroll_shuffle 1")
	var rw7: Array = at_reward(43, {}, {"unlock_loot_reroll": 1})
	b.profile = rw7[0]
	b.run = rw7[1]
	b.last_claim = {}
	b.show_reward()
	audio.reset_counts()
	check(b.reroll_button != null and b.reroll_loot(), "효과음: 전리품 다시 뽑기 성공")
	check(audio.get_play_count("reroll_shuffle") == 1 and audio.get_play_count("click") == 0, "효과음: 전리품 다시 뽑기 → reroll_shuffle 1")
	# 잭팟 첫 표시 → jackpot_chime 1회 · chain 아님
	var jp_done: bool = false
	var solo_done: bool = false
	for sd in range(1, 400):
		var rw: Array = at_reward(sd)
		var u0: String = str(rw[1]["roster"][0]["entity_id"])
		var clone: Dictionary = rw[1].duplicate(true)
		rr.claim_loot(clone, u0, "replace")
		var jp: bool = false
		var solo: bool = false
		for c in clone["pending_candidates"]:
			var info: Dictionary = rr.jackpot_info(clone, c)
			if bool(info["jackpot"]):
				jp = true
			elif bool(info["solo_jackpot"]):
				solo = true
		if jp and not jp_done:
			b._jackpot_sfx_key = ""
			b.profile = rw[0]
			b.run = rw[1]
			b.show_reward()
			audio.reset_counts()
			check(b.claim(u0, "replace"), "효과음: 잭팟 첫 표시 경로(교체 직후)")
			check(audio.get_play_count("jackpot_chime") == 1 and audio.get_play_count("chain") == 0, "효과음: `잭팟!` 첫 표시 → jackpot_chime 1 · chain 0")
			b.show_reward()   # 같은 후보 한 벌을 다시 그려도 중복 재생 없음
			check(audio.get_play_count("jackpot_chime") == 1, "효과음: 같은 후보 한 벌은 한 번만(중복 재생 금지)")
			audio.reset_counts()
			jp_done = true
		elif solo and not jp and not solo_done:
			b._jackpot_sfx_key = ""
			b.profile = rw[0]
			b.run = rw[1]
			b.show_reward()
			audio.reset_counts()
			check(b.claim(u0, "replace"), "효과음: 솔로 잭팟 후보 경로")
			check(audio.get_play_count("jackpot_chime") == 0, "효과음: `솔로 잭팟`만 있으면 jackpot_chime 미재생(기존 동작 유지)")
			solo_done = true
		if jp_done and solo_done:
			break
	check(jp_done, "효과음: 잭팟 후보 시드 존재")
	check(not solo_done, "효과음(PR8): 솔로 잭팟(소시오패스+변칙 무기)은 없음 — 무기가 곧 역할이라 변칙 무기 없음 (legacy 전용)")
	# PR8-a: 후보의 직업 = 무기의 기본 역할이라 `소시오패스 + 변칙 무기` 솔로 잭팟은 성립하지 않는다(legacy 단위 전용 규칙).
	b.queue_free()
	audio.queue_free()


# ───────────────────────── 8. 전투 재생: 힐러·이펙트·히트스톱·정리 ─────────────────────────

func _healer_run(seed_in: int) -> Array:
	var pr: Array = started(seed_in)
	var run: Dictionary = pr[1]
	var a: Dictionary = unit("a_w", "human", "W", "cautious", "sword")
	var h: Dictionary = unit("a_h", "elf", "H", "empath", "staff")
	var m: Dictionary = unit("a_m", "human", "M", "greedy", "staff")
	var r: Dictionary = unit("a_r", "dwarf", "R", "coward", "bow")
	run["roster"] = [a, h, m, r]
	run["slots"] = {"F1": null, "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}
	rr.place(run, "a_w", "F1")
	rr.place(run, "a_r", "F2")
	rr.place(run, "a_h", "B1")
	rr.place(run, "a_m", "B2")
	return pr


func _t_battle_fx() -> void:
	var audio := Node.new()
	audio.set_script(AudioMgr)
	root.add_child(audio)
	var b = _make_board(audio)
	await process_frame
	var pr: Array = _healer_run(11)
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	b.start_battle()
	check(b.screen == "BATTLE" and b.runner != null, "전투: 힐러 포함 파티 전투 시작")
	check(b.views["a_h"].sprite_path() == RACE_ELF_PNG, "전투: 힐러(엘프) 타일 스프라이트 = race_elf.png (PR5)")
	check(b.find_button("소리 ON") != null and b._speed_buttons.size() == 3, "전투: 배속 3개 + 소리 버튼 표시")
	var sb: Rect2 = b._sound_button.get_global_rect()
	var overlap: bool = false
	for sp in b._speed_buttons.keys():
		if sb.intersects(b._speed_buttons[sp].get_global_rect()):
			overlap = true
	check(not overlap, "전투: 소리 버튼이 배속 버튼과 겹치지 않음")
	_in_bounds(b, "전투(힐러)")
	_no_forbidden(b, "전투(힐러)")
	check(Engine.time_scale == 1.0, "히트스톱: Engine.time_scale 은 1.0 그대로")

	# 히트스톱: _process 의 _acc 에만 적용, advance_ticks 는 영향 없음
	b._acc = 0.0
	b.hitstop_left = 0.0
	b._hitstop_cd = 0.0
	b.speed = 1.0
	b._request_hitstop()
	check(is_equal_approx(b.hitstop_left, P2R.HITSTOP_SEC) and P2R.HITSTOP_SEC >= 0.04 and P2R.HITSTOP_SEC <= 0.06, "히트스톱: 0.04~0.06초 (%f)" % b.hitstop_left)
	var t0: int = b.runner.tick
	b._process(0.03)
	check(is_zero_approx(b._acc) and b.runner.tick == t0, "히트스톱: 중에는 _acc 가 쌓이지 않고 틱이 안 감")
	b.advance_ticks(3)
	check(b.runner.tick == t0 + 3, "히트스톱: advance_ticks(n)은 항상 그대로 진행(테스트 결정론)")
	b._process(0.05)
	check(b.hitstop_left <= 0.0, "히트스톱: 끝나면 해제")
	var t1: int = b.runner.tick
	b._process(0.06)
	check(b.runner.tick > t1, "히트스톱: 해제 뒤 재생 재개")
	b._hitstop_cd = 0.0
	b.hitstop_left = 0.0
	b._request_hitstop()
	var first_left: float = b.hitstop_left
	b.hitstop_left = 0.0
	b._request_hitstop()
	check(is_zero_approx(b.hitstop_left) and first_left > 0.0, "히트스톱: 연속 요청은 최소 간격 동안 무시(과하지 않게)")
	b._hitstop_cd = 0.0
	b.speed = 4.0
	b._request_hitstop()
	check(is_equal_approx(b.hitstop_left, P2R.HITSTOP_SEC * 0.5), "히트스톱: 4× 배속에서는 절반")
	b.hitstop_left = 0.0
	b._hitstop_cd = 0.0
	b.speed = 1.0

	# 이벤트 직접 주입: 힐 · 연쇄 · 원거리 · 근접
	audio.reset_counts()
	b._clear_fx()
	var heal_ev: Dictionary = {"event_type": "heal", "tick": 1, "actor_id": "a_h", "target_id": "a_w", "skill_id": "x", "raw_coeff_or_fixed": 99, "damage": 0,
		"outcome": "heal", "payload": {"amount": 17, "healed": 9}}
	b._consume([heal_ev])
	check(audio.get_play_count("heal_cast") == 1, "힐: heal 이벤트 → heal_cast 1회")
	var popup: bool = false
	var popup_zero: bool = false
	for c in b._fx_layer.get_children():
		if c is Label and (c as Label).text == "+9":
			popup = true
	check(popup, "힐: `+N` 은 payload.healed(9) — raw_coeff(99) 가 아님")
	var ring_n: int = 0
	var dots: int = 0
	for c in b._fx_layer.get_children():
		if c is Line2D and (c as Line2D).closed:
			ring_n += 1
		if c is Polygon2D and (c as Polygon2D).polygon.size() == 4:
			dots += 1
	check(ring_n >= 1 and ring_n <= 2 and dots >= 4 and dots <= 6, "힐: 치유 링 1~2개 · 상승 점 4~6개 (링 %d · 점 %d)" % [ring_n, dots])
	var big: bool = false
	for c in b._fx_layer.get_children():
		if c is Label and (c as Label).text == "+9":
			big = (c as Label).get_theme_font_size("font_size") > 18
	check(big, "힐: 팝업이 기존 `+N`(18)보다 큼")
	b._clear_fx()
	check(b.fx_count() == 0 and b._particles_live == 0, "정리: _clear_fx 로 이펙트·파티클 카운터 0")
	for i in range(6):
		b._consume([heal_ev])
	var particles: int = 0
	for c in b._fx_layer.get_children():
		if c is Polygon2D and (c as Polygon2D).polygon.size() == 4:
			particles += 1
	check(particles <= P2R.PARTICLE_CAP and b.fx_count() <= P2R.FX_NODE_CAP, "성능: 파티클 %d ≤ %d · 노드 %d ≤ %d" % [particles, P2R.PARTICLE_CAP, b.fx_count(), P2R.FX_NODE_CAP])
	var zero_heal: Dictionary = heal_ev.duplicate(true)
	zero_heal["payload"] = {"amount": 12, "healed": 0}
	b._clear_fx()
	audio.reset_counts()
	b._consume([zero_heal])
	for c in b._fx_layer.get_children():
		if c is Label and (c as Label).text.begins_with("+"):
			popup_zero = true
	check(not popup_zero and audio.get_play_count("heal_cast") == 1, "힐: 회복량 0 이면 팝업 생략(링·소리는 유지)")
	b._clear_fx()

	# 연쇄 빛
	audio.reset_counts()
	var react: Dictionary = {"event_type": "reaction", "tick": 2, "actor_id": "a_w", "target_id": "a_r", "skill_id": null, "raw_coeff_or_fixed": 0, "damage": 0, "outcome": "", "payload": {}}
	b._consume([react])
	var thick: bool = false
	var thin: bool = false
	for c in b._fx_layer.get_children():
		for cc in c.get_children():
			if cc is Line2D:
				if (cc as Line2D).width >= 10.0:
					thick = true
				if (cc as Line2D).width <= 5.0:
					thin = true
	check(thick and thin, "연쇄: 2겹 빛줄기(굵은 반투명 + 가는 밝은 선)")
	check(audio.get_play_count("chain") == 1, "연쇄: chain 효과음 유지")
	check(b.views["a_w"].scale == Vector2.ONE or b.views["a_w"].scale.x <= UnitView.PUNCH_SCALE + 0.001, "연쇄: 펀치 스케일 1.08 이내")
	var lbls: int = 0
	for c in b._fx_layer.get_children():
		if c is Label and (c as Label).text == "연쇄!":
			lbls += 1
	check(lbls == 1, "연쇄: `연쇄!` 텍스트 유지")
	b._clear_fx()

	# 원거리/근접 연출 종류
	check(b._attack_style("a_w") == "melee" and b._attack_style("a_r") == "bow" and b._attack_style("a_m") == "staff" and b._attack_style("a_h") == "staff", "연출: 검=근접 · 활=화살 · 지팡이/힐러=구슬")
	var enemy_ids: Array = []
	for u in b.runner.enemies:
		enemy_ids.append(str(u["id"]))
	check(not enemy_ids.is_empty() and b._attack_style(enemy_ids[0]) in ["melee", "bow", "staff"], "연출: 적도 연출 종류 판정")
	b._consume([{"event_type": "basic_cast", "tick": 3, "actor_id": "a_r", "target_id": enemy_ids[0], "skill_id": null, "raw_coeff_or_fixed": 0, "damage": 0, "outcome": "", "payload": {}}])
	var proj: Node2D = null
	for c in b._fx_layer.get_children():
		if c is Node2D and not (c is Line2D) and not (c is Polygon2D):
			proj = c
	check(proj != null and proj.get_child_count() >= 2, "원거리: 활 화살 투사체 노드 생성")
	if proj != null:
		var a_pos: Vector2 = b._tile_center("a_r")
		var t_pos: Vector2 = b._tile_center(enemy_ids[0])
		check(proj.position.distance_to(a_pos) < 1.0, "원거리: 투사체는 시전자 타일 중앙에서 출발")
		var tws: Array = []
		# 도착: 트윈을 끝까지 돌린다
		var ptw: Tween = null
		for tw in get_processed_tweens():
			pass
		await create_timer(0.3).timeout
		check(not is_instance_valid(proj) or proj.is_queued_for_deletion(), "원거리: 도착 뒤 투사체 해제")
	b._clear_fx()
	b._melee_pending = false
	b._consume([{"event_type": "skill_cast", "tick": 4, "actor_id": "a_w", "target_id": enemy_ids[0], "skill_id": "x", "raw_coeff_or_fixed": 100, "damage": 0, "outcome": "", "payload": {"target_ids": [enemy_ids[0]], "heal_coeff": 0}}])
	check(b._melee_pending and b.views["a_w"].rotation != 0.0 or b.views["a_w"]._motion_tween != null, "근접: 시전 시 돌진 모션 시작 · 베기 대기")
	b._hitstop_cd = 0.0
	b.hitstop_left = 0.0
	b._consume([{"event_type": "damage", "tick": 4, "actor_id": "a_w", "target_id": enemy_ids[0], "skill_id": "x", "raw_coeff_or_fixed": 100, "damage": 5, "outcome": "skill", "payload": {}}])
	check(b.hitstop_left > 0.0 and not b._melee_pending, "근접: 타격 순간 히트스톱 요청")
	var slash: bool = false
	for c in b._fx_layer.get_children():
		if c is Line2D and not (c as Line2D).closed and (c as Line2D).points.size() >= 4:
			slash = true
	check(slash, "근접: 대상 쪽 베기 선 생성")
	b._clear_fx()
	b.hitstop_left = 0.0

	# 전투 끝까지 재생(에러 없이 종료) → 잔여 이펙트 자연 소멸
	var b2 = _make_board(audio)
	await process_frame
	var pr2: Array = _healer_run(11)
	b2.profile = pr2[0]
	b2.run = pr2[1]
	b2.show_prep()
	b2.start_battle()
	var max_nodes: int = 0
	var heals: int = 0
	var casts: int = 0
	var steps: int = 0
	while b2.screen == "BATTLE" and steps < 4000:
		b2.advance_ticks(1)
		steps += 1
		max_nodes = maxi(max_nodes, b2.fx_count())
	check(b2.runner.finished and b2.screen == "RESULT", "재생: 힐러 파티 전투가 오류 없이 끝까지 재생 (%d틱 · %s)" % [steps, b2.outcome])
	heals = int(b2.seen_types.get("heal", 0))
	casts = int(b2.seen_types.get("skill_cast", 0)) + int(b2.seen_types.get("basic_cast", 0))
	check(casts > 0, "재생: 시전 이벤트 소비 (%d)" % casts)
	check(max_nodes <= P2R.FX_HARD_CAP, "재생: 이펙트 노드 동시 %d ≤ 절대 상한 %d (시간이 안 흐르는 최악 경우)" % [max_nodes, P2R.FX_HARD_CAP])
	print("  [재생] 틱 %d · heal %d · 시전 %d · 최대 이펙트 노드 %d · heal_cast 집계 %d" % [steps, heals, casts, max_nodes, audio.get_play_count("heal_cast")])
	check(b2.views["a_h"].sprite_path() == RACE_ELF_PNG, "재생: 전투 끝까지 힐러(엘프) 타일 race_elf.png (PR5)")
	await create_timer(1.3).timeout
	check(b2.fx_count() == 0, "정리: 1.3초 뒤 이펙트 노드 자동 해제 (남은 %d)" % b2.fx_count())
	var wr: String = b2.outcome
	b2.apply_result()
	check(b2.screen == "REWARD" or b2.screen == "SETTLE", "재생: apply_result 정상 (%s → %s)" % [wr, b2.screen])
	_in_bounds(b2, "전투 종료 뒤")
	# 결정론: 같은 시드 → 같은 결과(연출이 판정에 영향 없음)
	var rA = rr.begin_battle(_healer_run(11)[1])["runner"]
	rA.run_to_end()
	var rB = rr.begin_battle(_healer_run(11)[1])["runner"]
	rB.run_to_end()
	check(rA.result == rB.result and rA.tick == rB.tick and rA.events.size() == rB.events.size() and rA.result == wr, "결정론: 같은 시드·배치 → 같은 결과/틱/이벤트 수 (보드 재생과 일치)")
	b2.queue_free()
	b.queue_free()
	audio.queue_free()
