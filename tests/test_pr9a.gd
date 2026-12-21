extends SceneTree
## 《오프클래스》 PR9-a — 2라운드 교대 결전 · 무기 4종 발동 순서 · 소질 연결 · PVFX CC0 전투 연출 ·
## 클릭 시 예상 대상 화살표/정보 카드 · 1라운드 종료 후 1회 자리 맞바꾸기(ON/OFF) (헤드리스)
##
## 실행: godot --headless --path . --script res://tests/test_pr9a.gd
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` + exit 1)

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")

const P_PATH: String = "user://test_pr9a_profile.json"
const R_PATH: String = "user://test_pr9a_run.json"
const ROLE_OF_WEAPON: Dictionary = {"sword": "warrior", "shield": "tanker", "staff": "mage", "bow": "archer"}
const PHASES: Array = ["protect", "bow_preempt", "melee_exchange", "staff_charge", "round1_end", "staff_burst", "resolve", "bow_follow", "melee_reattack", "judge"]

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
		print("FAIL: phase2_data.json 로드 실패 ", loaded["errors"].slice(0, 5))
		quit(1)
		return
	d = loaded["data"]
	rr = RunRules.new(d)
	_cleanup()
	_t_data_contract()
	_t_order_and_rounds()
	_t_simultaneous()
	_t_shield_protect()
	_t_staff_charge_burst()
	_t_talents_pr9()
	_t_swap_once()
	_t_run_level()
	await _t_ui_battle_pr9()
	_cleanup()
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

func _cleanup() -> void:
	for p in [P_PATH, R_PATH]:
		for suffix in ["", ".tmp"]:
			if FileAccess.file_exists(p + suffix):
				DirAccess.remove_absolute(p + suffix)


func _gear(weapon: String, xp: int = 0) -> Dictionary:
	return {"weapon_id": weapon, "xp": xp, "options": {"sword": 0, "bow": 0, "staff": 0, "shield": 0}}


func unit(id: String, talent: String, pers: String, weapon: String, slot: String, acc: String = "", fc: Array = []) -> Dictionary:
	var u: Dictionary = {"entity_id": id, "talent_id": talent, "personality_id": pers, "class_id": ROLE_OF_WEAPON[weapon], "k": 0,
		"gear": _gear(weapon), "accessory_id": acc, "mastery": {"sword": 0, "bow": 0, "staff": 0, "shield": 0}, "slot": slot}
	if not fc.is_empty():
		u["unlocked_classes"] = fc
	return u


func mk(party: Array, enc: String = "frost_01", seed_in: int = 7, meta: Dictionary = {}, data_override = null):
	var runner = Runner.new(d if data_override == null else data_override)
	var s: Dictionary = runner.setup(party, enc, 0, seed_in, meta)
	if not s["ok"]:
		print("[setup error] ", s["errors"])
	return runner


func evs(r, type: String, since: int = 0) -> Array:
	var out: Array = []
	for i in range(since, r.events.size()):
		if r.events[i]["event_type"] == type:
			out.append(r.events[i])
	return out


func v_errs(dic: Dictionary) -> Array:
	return V.validate(dic).get("errors", [])


func has_code(errs: Array, code: String) -> bool:
	for e in errs:
		if e is Dictionary and str(e.get("code", "")) == code:
			return true
	return false


## awaiting_swap 이면 기본 [그대로 진행]으로 닫고 틱을 진행한다.
func step_auto(r) -> bool:
	if r.awaiting_swap:
		r.choose_swap_keep()
	return r.step_tick()


func step_until(r, target_tick: int, auto_keep: bool = true) -> void:
	var guard: int = 0
	while r.tick < target_tick and not r.finished and guard < 500:
		guard += 1
		if auto_keep:
			step_auto(r)
		elif not r.step_tick():
			break


func _texts(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		out.append_array(_texts(c))
	return out


func _make_board():
	var b = P2R.new()
	b.configure_paths(P_PATH, R_PATH)
	root.add_child(b)
	b.setup(d, null)
	return b


# ───────────────────────── 1. 데이터 계약 · 검증기 ─────────────────────────

func _t_data_contract() -> void:
	var p9: Dictionary = d["pr9"]
	check(int(p9["round_ticks"]) == 60, "PR9 데이터: 라운드 주기 60틱(1× 3초)")
	check(p9["phase_order"] == PHASES, "PR9 데이터: 페이즈 순서 10단계 고정 계약")
	var ph: Dictionary = p9["phases"]
	var prev: int = 0
	var inc_ok: bool = true
	var safe_ok: bool = true
	for k in PHASES:
		var v: int = int(ph[k])
		if v <= prev or v >= int(p9["round_ticks"]):
			inc_ok = false
		if v % 20 == 0:
			safe_ok = false   # 적 특수·환경 틱(모두 20의 배수)과 절대 겹치지 않는다
		prev = v
	check(inc_ok, "PR9 데이터: 페이즈 오프셋은 주기 안에서 엄격히 증가 %s" % str(ph))
	check(safe_ok, "PR9 데이터: 페이즈 틱(60k+off)은 적 특수·환경 틱(20의 배수)과 겹치지 않음")
	check(int(p9["shield_protect_pct"]) == 20, "PR9 데이터: 방패 후열 보호 20%")
	check(int(p9["staff_charge_mult_pct"]) >= 200, "PR9 데이터: 지팡이 충전 폭발은 일반 공격 2회 상당(200%%) 이상부터 (%d%%)" % int(p9["staff_charge_mult_pct"]))
	check(bool(p9["swap_once_default"]) == true, "PR9 데이터: 1R 자리 교체 1회 옵션 기본 ON")
	var tl: Dictionary = p9["talent_links"]
	check(int(tl["combat_sense"]["followup_bonus_add_pct"]) == 25 and bool(tl["mana_affinity"]["r1_mark"]) and bool(tl["mana_affinity"]["burst_consumes_mark"]) \
		and int(tl["tough_body"]["counter_pct"]) == 50 and bool(tl["life_affinity"]["between_attacks"]), "PR9 데이터: 소질 4종 연결값(전투 감각 후속 +25 · 마력 감응 선제 표식/폭발 소모 · 강인한 체질 반격 50 · 생명 감응 공격 사이 회복)")
	check(p9["enemy_exchange_phases"] == ["melee_exchange", "melee_reattack"], "PR9 데이터: 적 교환 페이즈 = melee_exchange · melee_reattack")
	# ui_text 키
	var keys: Array = ["pr9_banner_r1", "pr9_banner_r2", "pr9_protect_float", "pr9_charge_float", "pr9_burst_float", "pr9_counter_float",
		"pr9_swap_title", "pr9_swap_hint", "pr9_swap_pick_hint", "pr9_swap_keep_btn", "pr9_swap_done_float", "pr9_swap_toggle_on", "pr9_swap_toggle_off",
		"pr9_timing_sword", "pr9_timing_shield", "pr9_timing_bow", "pr9_timing_staff", "pr9_timing_enemy", "pr9_timing_enemy_ranged",
		"pr9_priority_front", "pr9_priority_back", "pr9_protect_shield", "pr9_protect_shield_back", "pr9_protect_target", "pr9_protect_none",
		"pr9_card_timing", "pr9_card_priority", "pr9_card_protect", "pr9_card_charge"]
	var miss: Array = []
	for k in keys:
		if str(d["ui_text"].get(k, "")) == "":
			miss.append(k)
	check(miss.is_empty(), "PR9 ui_text 키 29개 채워짐 %s" % str(miss))
	check(str(d["ui_text"]["pr9_swap_keep_btn"]) == "그대로 진행", "PR9 문구: 기본 선택지 `그대로 진행`")
	# 검증기 음성 테스트
	var m: Dictionary = d.duplicate(true)
	m["pr9"]["phases"].erase("staff_burst")
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: pr9.phases 필수 키 누락 → DATA_RANGE")
	m = d.duplicate(true); m["pr9"]["phase_order"][0] = "staff_burst"; m["pr9"]["phase_order"][5] = "protect"
	check(has_code(v_errs(m), "DATA_BAD_ENUM"), "validator: phase_order 순서/값 오류 → DATA_BAD_ENUM")
	m = d.duplicate(true); m["pr9"]["phases"]["judge"] = 60
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: 페이즈 오프셋 ≥ 라운드 주기 → DATA_RANGE")
	m = d.duplicate(true); m["pr9"]["phases"]["bow_preempt"] = 2
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: 페이즈 오프셋 비증가 → DATA_RANGE")
	m = d.duplicate(true); m["pr9"]["staff_charge_mult_pct"] = 150
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: 충전 폭발 배율 < 200% → DATA_RANGE")
	m = d.duplicate(true); m["pr9"]["shield_protect_pct"] = 0
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: 방패 보호 0% → DATA_RANGE")
	m = d.duplicate(true); m["pr9"]["talent_links"].erase("tough_body")
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: 소질 연결 누락 → DATA_RANGE")
	m = d.duplicate(true); m["pr9"]["enemy_exchange_phases"] = []
	check(has_code(v_errs(m), "DATA_COUNT"), "validator: 적 교환 페이즈 없음 → DATA_COUNT")
	m = d.duplicate(true); m["pr9"]["enemy_exchange_phases"] = ["bow_preempt"]
	check(has_code(v_errs(m), "DATA_BAD_ENUM"), "validator: 적 교환 페이즈에 교환 외 페이즈 → DATA_BAD_ENUM")
	m = d.duplicate(true); m["pr9"]["swap_once_default"] = "yes"
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: swap_once_default 비-bool → DATA_RANGE")
	m = d.duplicate(true); m.erase("pr9")
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: pr9 섹션 누락 → DATA_RANGE")
	# 원본 데이터는 여전히 통과
	check(v_errs(d).is_empty(), "validator: 실제 phase2_data.json 통과")


# ───────────────────────── 2. 2라운드 순서 · 무기 4종 발동 순서 ─────────────────────────

func _t_order_and_rounds() -> void:
	var party: Array = [
		unit("a1", "combat_sense", "", "sword", "F1"),
		unit("a2", "tough_body", "", "shield", "F2"),
		unit("a3", "mana_affinity", "", "staff", "B1"),
		unit("a4", "life_affinity", "", "bow", "B2")]
	var r = mk(party, "frost_03", 7)
	check(r._pr9 == true and r.swap_enabled == true, "PR9 엔진: 소질 보유 파티에서 2라운드 엔진 켜짐(자리 교체 기본 ON)")
	r.run_to_end()
	var rp: Array = evs(r, "round_phase")
	# 사이클 1(틱 2..58) 페이즈 순서
	var c1: Array = []
	var c1_ticks: Array = []
	for e in rp:
		if int(e["tick"]) <= 60:
			c1.append(str(e["payload"]["phase"]))
			c1_ticks.append(int(e["tick"]))
	check(c1 == PHASES, "PR9 순서: 1사이클 페이즈 순서 = 보호→활 선제→근접 교환→지팡이 충전→1R 종료→지팡이 폭발→연쇄 처리→활 후속→근접 재공격→판정 %s" % str(c1))
	check(c1_ticks == [2, 8, 15, 22, 29, 33, 39, 46, 52, 58], "PR9 순서: 1사이클 페이즈 틱 %s" % str(c1_ticks))
	var round_of: Dictionary = {}
	for e in rp:
		round_of[str(e["payload"]["phase"])] = int(e["payload"]["round"])
	check(int(round_of["bow_preempt"]) == 1 and int(round_of["melee_exchange"]) == 1 and int(round_of["staff_charge"]) == 1 and int(round_of["round1_end"]) == 1 \
		and int(round_of["staff_burst"]) == 2 and int(round_of["resolve"]) == 2 and int(round_of["bow_follow"]) == 2 and int(round_of["melee_reattack"]) == 2 and int(round_of["judge"]) == 2,
		"PR9 라운드: 1R=활 선제·근접 교환·지팡이 충전·1R 종료 / 2R=폭발·연쇄 처리·활 후속·근접 재공격·판정")
	# 2사이클도 같은 순서로 반복(양측 생존 시)
	var c2: Array = []
	for e in rp:
		if int(e["tick"]) > 60 and int(e["tick"]) <= 120:
			c2.append(str(e["payload"]["phase"]))
	check(c2 == PHASES, "PR9 반복: 2사이클도 같은 10페이즈 순서 반복")
	# 사이클 1 각 페이즈의 행동 주체
	var s1: Array = []
	for e in evs(r, "basic_cast"):
		if int(e["tick"]) == 8:
			s1.append("%s>%s" % [str(e["actor_id"]), str(e["target_id"])])
	check(s1 == ["a4>e_3_4"], "PR9 1R 선제: 8틱 활(a4)이 후열 적(e_3_4, 궁수)을 먼저 사격 %s" % str(s1))
	var t15_casts: Array = []
	for t in ["basic_cast", "skill_cast", "enemy_basic_cast"]:
		for e in evs(r, t):
			if int(e["tick"]) == 15 and str(e["payload"].get("phase", "")) == "melee_exchange":
				t15_casts.append(str(e["actor_id"]))
	check(t15_casts.has("a1") and t15_casts.has("a2") and t15_casts.has("e_3_1") and t15_casts.has("e_3_4"), "PR9 1R 근접 교환(15틱): 검·방패 아군과 적 전체가 같은 페이즈에 교환 %s" % str(t15_casts))
	var staff_r1: Array = []
	for t in ["basic_cast", "skill_cast"]:
		for e in evs(r, t):
			if str(e["actor_id"]) == "a3" and int(e["payload"].get("round", 0)) == 1:
				staff_r1.append(t)
	check(staff_r1.is_empty(), "PR9 1R 지팡이: 1라운드에는 공격 없이 마력 충전만(22틱)")
	var ch: Array = evs(r, "mana_charge")
	check(ch.size() >= 1 and int(ch[0]["tick"]) == 22 and str(ch[0]["actor_id"]) == "a3" and bool(ch[0]["payload"]["charged"]), "PR9 1R 충전: 22틱 a3 마력 충전 이벤트")
	var burst: Array = []
	for e in evs(r, "basic_cast"):
		if int(e["tick"]) == 33 and str(e["actor_id"]) == "a3":
			burst.append(e)
	check(burst.size() == 1 and int(burst[0]["raw_coeff_or_fixed"]) == int(d["pr9"]["staff_charge_mult_pct"]) and bool(burst[0]["payload"]["burst"]) and str(burst[0]["payload"]["round"]) == "2", "PR9 2R 폭발: 33틱 a3 충전 폭발(배율 %d%%)" % int(d["pr9"]["staff_charge_mult_pct"]))
	var burst_dmg: Array = []
	for e in evs(r, "damage"):
		if int(e["tick"]) == 33 and str(e["actor_id"]) == "a3":
			burst_dmg.append(e)
	check(burst_dmg.size() >= 1 and bool(burst_dmg[0]["payload"].get("burst", false)) and int(burst_dmg[0]["damage"]) > 0, "PR9 2R 폭발: 폭발 피해 이벤트(payload.burst)")
	var bf: Array = []
	for e in evs(r, "basic_cast"):
		if int(e["tick"]) == 46 and str(e["actor_id"]) == "a4":
			bf.append(e)
	check(bf.size() == 1 and bool(bf[0]["payload"]["followup"]) and str(bf[0]["payload"]["phase"]) == "bow_follow", "PR9 2R 후속: 46틱 활 후속 사격")
	var ra: Array = []
	for e in evs(r, "basic_cast"):
		if int(e["tick"]) == 52 and str(e["payload"].get("phase", "")) == "melee_reattack":
			if str(e["actor_id"]) == "a1" or str(e["actor_id"]) == "a2":
				ra.append(str(e["actor_id"]))
	check(ra.has("a1") and ra.has("a2"), "PR9 2R 재공격: 52틱 검·방패 재공격 %s" % str(ra))
	# 결정론: 같은 입력 → 같은 사건 순서
	var r2 = mk(party, "frost_03", 7)
	r2.run_to_end()
	var sig1: Array = []
	var sig2: Array = []
	for e in r.events:
		sig1.append("%d|%d|%s|%s|%s|%d" % [int(e["tick"]), int(e["action_order"]), str(e["event_type"]), str(e["actor_id"]), str(e["target_id"]), int(e["damage"])])
	for e in r2.events:
		sig2.append("%d|%d|%s|%s|%s|%d" % [int(e["tick"]), int(e["action_order"]), str(e["event_type"]), str(e["actor_id"]), str(e["target_id"]), int(e["damage"])])
	check(r.result == r2.result and r.tick == r2.tick and sig1 == sig2, "PR9 결정론: 같은 파티·씨앗 → 같은 틱·같은 사건 순서")
	# 숙련도·장신구 1회 제한은 라운드 전환에 초기화되지 않음
	check(bool(r.pr9.get("enemy_exchange_phases", []) == ["melee_exchange", "melee_reattack"]), "PR9 데이터: 적 교환 페이즈 계약 유지")


# ───────────────────────── 3. 같은 타이밍 동시 처리 ─────────────────────────

func _t_simultaneous() -> void:
	# (a) 아군이 먼저 때려 적을 죽여도, 그 적의 미리 계산된 반격이 같은 틱에 들어간다
	var r = mk([unit("a1", "combat_sense", "", "sword", "F1")], "frost_01", 7)
	var e: Dictionary = r.get_unit("e_1_1")
	var u: Dictionary = r.get_unit("a1")
	e["hp"] = 1
	var hp0: int = int(u["hp"])
	step_until(r, 15)
	var d15: Array = []
	for ev in evs(r, "damage"):
		if int(ev["tick"]) == 15:
			d15.append("%s>%s:%d:%s" % [str(ev["actor_id"]), str(ev["target_id"]), int(ev["damage"]), str(ev["outcome"])])
	var enemy_hit: bool = false
	var ally_hit: bool = false
	for ev in evs(r, "damage"):
		if int(ev["tick"]) == 15 and str(ev["outcome"]) == "enemy_basic" and str(ev["target_id"]) == "a1":
			enemy_hit = true
		if int(ev["tick"]) == 15 and str(ev["actor_id"]) == "a1" and str(ev["outcome"]) == "basic":
			ally_hit = true
	check(ally_hit and enemy_hit and int(u["hp"]) < hp0 and int(e["hp"]) <= 0, "PR9 동시 처리: 아군 공격으로 적이 죽어도 적의 같은 페이즈 기본 공격이 그대로 명중(%s)" % str(d15))
	# (b) 적이 먼저 계산돼 아군이 죽어도 아군의 미리 계산된 공격이 같은 틱에 들어간다
	var r2 = mk([unit("a1", "combat_sense", "", "sword", "F1")], "frost_01", 7)
	var e2: Dictionary = r2.get_unit("e_1_1")
	var u2: Dictionary = r2.get_unit("a1")
	u2["hp"] = 1
	var ehp0: int = int(e2["hp"])
	step_until(r2, 15)
	var ally_dmg: int = 0
	var ko_at15: bool = false
	for ev in r2.events:
		if int(ev["tick"]) == 15 and str(ev["event_type"]) == "damage" and str(ev["actor_id"]) == "a1" and str(ev["target_id"]) == "e_1_1":
			ally_dmg += int(ev["damage"])
		if str(ev["event_type"]) == "ko" and int(ev["tick"]) == 15 and str(ev["target_id"]) == "a1":
			ko_at15 = true
	check(ko_at15 and int(u2["hp"]) <= 0 and ally_dmg > 0 and int(e2["hp"]) == ehp0 - ally_dmg, "PR9 동시 처리: 적 기본 공격으로 아군이 쓰러져도 아군의 같은 페이즈 공격이 그대로 반영(%d 피해)" % ally_dmg)
	# (c) 2대2 교환: 같은 페이즈의 양측 피해가 모두 반영되고, 아군·적군 각각의 피해량이 서로의 공격 순서에 좌우되지 않음
	var r3 = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "tough_body", "", "shield", "F2")], "frost_02", 7)
	step_until(r3, 15)
	var ally_hits_15: int = 0
	var enemy_hits_15: int = 0
	for ev in evs(r3, "damage"):
		if int(ev["tick"]) == 15:
			if str(ev["outcome"]) == "basic":
				ally_hits_15 += 1
			elif str(ev["outcome"]) == "enemy_basic":
				enemy_hits_15 += 1
	check(ally_hits_15 == 2 and enemy_hits_15 == 2, "PR9 동시 교환(2대2): 15틱에 아군 %d타·적 %d타 모두 반영" % [ally_hits_15, enemy_hits_15])


# ───────────────────────── 4. 방패 후열 보호(중첩 불가) ─────────────────────────

func _hunter_back_hit_dmg(r, tick: int) -> Dictionary:
	for ev in evs(r, "damage"):
		if int(ev["tick"]) == tick and str(ev["outcome"]) == "enemy_basic" and str(ev["actor_id"]) == str(r.enemies[1]["id"]):
			return ev
	return {}


func _t_shield_protect() -> void:
	# 적: frost_03 = e_3_1 pass_guard(F2, FRONT) · e_3_4 frost_hunter(B2, BACK)
	# 아군: a1 활 B2(후열, 궁수 기본 BACK 대상) · a2 방패 F1(전열) · a3 지팡이 B1 · a4 검 F2
	var with_shield = mk([unit("a1", "life_affinity", "", "bow", "B2"), unit("a2", "tough_body", "", "shield", "F1"),
		unit("a3", "mana_affinity", "", "staff", "B1"), unit("a4", "combat_sense", "", "sword", "F2")], "frost_03", 7)
	step_until(with_shield, 15)
	var sp: Array = evs(with_shield, "shield_protect")
	check(sp.size() >= 1 and bool(sp[0]["payload"]["active"]) and int(sp[0]["payload"]["pct"]) == 20 and sp[0]["payload"]["protected_ids"].has("a1") and sp[0]["payload"]["protected_ids"].has("a3") and not sp[0]["payload"]["protected_ids"].has("a2") and not sp[0]["payload"]["protected_ids"].has("a4"),
		"PR9 보호: 전열 방패(a2)가 살아 있으면 후열(a1·a3)만 받는 피해 -20%%")
	var a1: Dictionary = with_shield.get_unit("a1")
	check(int(a1["protect_pct"]) == 20, "PR9 보호: 후열 유닛 protect_pct 20")
	var hit_prot: Dictionary = _hunter_back_hit_dmg(with_shield, 15)
	check(not hit_prot.is_empty() and int(hit_prot["payload"].get("protect_pct", 0)) == 20, "PR9 보호: 후열 대상 적 기본 공격에 protect_pct 20 payload")
	# 같은 대상·같은 시점의 원래 적 기본 피해(공식)와 비교: 80% floor
	var tgt_prot: Dictionary = with_shield.get_unit(str(hit_prot["target_id"]))
	var en_h: Dictionary = with_shield.enemies[1]
	var raw_prot: int = rr.rules.enemy_hit_damage(int(en_h["basic_damage"]), 4, int(with_shield.region["damage_pct"]), int(tgt_prot["incoming_pct"]), int(en_h.get("floor_dmg_pct", 0)))
	check(int(hit_prot["damage"]) == CoreRules.fdiv(raw_prot * 80, 100) and raw_prot > 0, "PR9 보호: 실제 피해 = 원래 피해의 80%% floor (%d = floor(%d×80/100))" % [int(hit_prot["damage"]), raw_prot])
	# 방패 없는 파티(방패→검): 보호 비활성 · 원래 피해 그대로
	var no_shield = mk([unit("a1", "life_affinity", "", "bow", "B2"), unit("a2", "tough_body", "", "sword", "F1"),
		unit("a3", "mana_affinity", "", "staff", "B1"), unit("a4", "combat_sense", "", "sword", "F2")], "frost_03", 7)
	step_until(no_shield, 15)
	var sp0: Array = evs(no_shield, "shield_protect")
	var hit_raw: Dictionary = _hunter_back_hit_dmg(no_shield, 15)
	var tgt_raw: Dictionary = no_shield.get_unit(str(hit_raw["target_id"]))
	var raw_np: int = rr.rules.enemy_hit_damage(int(en_h["basic_damage"]), 4, int(no_shield.region["damage_pct"]), int(tgt_raw["incoming_pct"]), 0)
	check(sp0.size() >= 1 and not bool(sp0[0]["payload"]["active"]) and int(no_shield.get_unit("a1")["protect_pct"]) == 0, "PR9 보호: 전열에 방패가 없으면 보호 비활성")
	check(not hit_raw.is_empty() and int(hit_raw["damage"]) == raw_np and not hit_raw["payload"].has("protect_pct"), "PR9 보호: 보호 없으면 원래 피해 그대로(%d)" % raw_np)
	# 방패 2명 전열 → 중첩 불가(같은 20% 한 번, 피해 동일)
	var two_shields = mk([unit("a1", "life_affinity", "", "bow", "B2"), unit("a2", "tough_body", "", "shield", "F1"),
		unit("a3", "mana_affinity", "", "staff", "B1"), unit("a5", "tough_body", "", "shield", "F3")], "frost_03", 7)
	step_until(two_shields, 15)
	var sp2: Array = evs(two_shields, "shield_protect")
	var hit_two: Dictionary = _hunter_back_hit_dmg(two_shields, 15)
	var tgt_two: Dictionary = two_shields.get_unit(str(hit_two["target_id"]))
	var raw_two: int = rr.rules.enemy_hit_damage(int(en_h["basic_damage"]), 4, int(two_shields.region["damage_pct"]), int(tgt_two["incoming_pct"]), 0)
	check(int(sp2[0]["payload"]["shield_count"]) == 2 and int(sp2[0]["payload"]["pct"]) == 20 and int(two_shields.get_unit("a1")["protect_pct"]) == 20 \
		and int(hit_two["damage"]) == CoreRules.fdiv(raw_two * 80, 100) and int(hit_two["payload"].get("protect_pct", 0)) == 20,
		"PR9 보호 중첩 불가: 전열 방패 2명이어도 보호는 20%% 한 번(%d = floor(%d×80/100))" % [int(hit_two["damage"]), raw_two])
	# 방패가 후열로 → 보호 비활성(전열에 방패 없음)
	var back_shield = mk([unit("a1", "life_affinity", "", "bow", "B2"), unit("a2", "tough_body", "", "shield", "B1"),
		unit("a3", "mana_affinity", "", "staff", "F1"), unit("a4", "combat_sense", "", "sword", "F2")], "frost_03", 7)
	step_until(back_shield, 15)
	var spb: Array = evs(back_shield, "shield_protect")
	var hit_bs: Dictionary = _hunter_back_hit_dmg(back_shield, 15)
	var tgt_bs: Dictionary = back_shield.get_unit(str(hit_bs["target_id"]))
	var raw_bs: int = rr.rules.enemy_hit_damage(int(en_h["basic_damage"]), 4, int(back_shield.region["damage_pct"]), int(tgt_bs["incoming_pct"]), 0)
	check(spb.size() >= 1 and not bool(spb[0]["payload"]["active"]) and int(hit_bs["damage"]) == raw_bs, "PR9 보호: 방패가 후열이면 전열 보호 없음 → 원래 피해(%d)" % raw_bs)
	# 2라운드 시작 때 보호를 다시 확인: 33틱(2R 시작)에 shield_protect 재발행
	step_until(with_shield, 33)
	var sp33: Array = []
	for e in evs(with_shield, "shield_protect"):
		if int(e["tick"]) == 33:
			sp33.append(e)
	check(sp33.size() == 1 and int(sp33[0]["payload"]["round"]) == 2 and bool(sp33[0]["payload"]["active"]), "PR9 보호: 2라운드 시작(33틱)에 보호 상태 재확인 이벤트")


# ───────────────────────── 5. 지팡이 충전 → 폭발 ─────────────────────────

func _t_staff_charge_burst() -> void:
	# solo 지팡이(combat_sense 로 표식 간섭 제거) vs frost_01
	var r = mk([unit("a1", "combat_sense", "", "staff", "F1")], "frost_01", 7)
	var u: Dictionary = r.get_unit("a1")
	var e: Dictionary = r.get_unit("e_1_1")
	step_until(r, 22)
	check(bool(u["charged"]) == true and evs(r, "mana_charge").size() == 1 and int(evs(r, "mana_charge")[0]["tick"]) == 22, "PR9 충전: 22틱(1R 지팡이 페이즈)에 charged=true")
	var r1_attack: bool = false
	for t in ["basic_cast", "skill_cast"]:
		for ev in evs(r, t):
			if int(ev["payload"].get("round", 0)) == 1:
				r1_attack = true
	check(not r1_attack, "PR9 충전: 1라운드 지팡이는 공격하지 않는다(충전만)")
	step_until(r, 33)
	check(bool(u["charged"]) == false, "PR9 폭발: 2R 폭발(33틱) 후 charged=false")
	var bc: Array = []
	for ev in evs(r, "basic_cast"):
		if int(ev["tick"]) == 33:
			bc.append(ev)
	var dmg: Array = []
	for ev in evs(r, "damage"):
		if int(ev["tick"]) == 33 and str(ev["outcome"]) == "basic":
			dmg.append(ev)
	var exp: int = rr.rules.hit_damage(int(u["a0"]), int(d["pr9"]["staff_charge_mult_pct"]), int(u["atk_pct"]), int(u["skill_extra"]), false,
		int(u["crowd_factor"]), int(u["row_out"]), int(e["incoming_pct"]))
	check(bc.size() == 1 and dmg.size() == 1 and int(dmg[0]["damage"]) == exp, "PR9 폭발: 피해 = 일반 공격 공식 × %d%% (기대 %d · 실제 %d) — 일반 공격 2회 상당 이상" % [int(d["pr9"]["staff_charge_mult_pct"]), exp, int(dmg[0]["damage"]) if dmg.size() > 0 else -1])
	# 데이터 주도: 배율을 210%로 바꾸면 폭발 피해도 함께 바뀐다
	var d2: Dictionary = d.duplicate(true)
	d2["pr9"]["staff_charge_mult_pct"] = 210
	var r2 = mk([unit("a1", "combat_sense", "", "staff", "F1")], "frost_01", 7, {}, d2)
	step_until(r2, 33)
	var bc2: Array = []
	for ev in evs(r2, "basic_cast"):
		if int(ev["tick"]) == 33:
			bc2.append(ev)
	check(bc2.size() == 1 and int(bc2[0]["raw_coeff_or_fixed"]) == 210, "PR9 폭발 데이터 주도: staff_charge_mult_pct 210 → 33틱 폭발 계수 210")
	# 마력 감응 지팡이: 1R 충전(22틱)에 선제 표식 → 2R 폭발이 소모해 +25%
	var rm = mk([unit("a1", "mana_affinity", "", "staff", "F1")], "frost_01", 7)
	step_until(rm, 33)
	var ma: Array = []
	var mc: Array = []
	for ev in rm.events:
		if ev["event_type"] == "mark_applied":
			ma.append(ev)
		elif ev["event_type"] == "mark_consumed":
			mc.append(ev)
	check(ma.size() >= 1 and int(ma[0]["tick"]) == 22 and str(ma[0]["payload"].get("source", "")).find("mana_affinity") >= 0, "PR9 마력 감응: 1R 충전(22틱)에 선제 마력 표식 부여")
	check(mc.size() == 1 and int(mc[0]["tick"]) == 33 and bool(mc[0]["payload"].get("burst", false)) and int(mc[0]["payload"]["damage"]) == CoreRules.fdiv(int(mc[0]["payload"]["base_damage"]) * 125, 100), "PR9 마력 감응: 2R 충전 폭발이 표식을 소모해 +25%% (base %d → %d)" % [int(mc[0]["payload"]["base_damage"]) if mc.size() > 0 else 0, int(mc[0]["payload"]["damage"]) if mc.size() > 0 else 0])
	var burst_hit: Array = []
	for ev in rm.events:
		if ev["event_type"] == "damage" and int(ev["tick"]) == 33 and str(ev["outcome"]) == "basic":
			burst_hit.append(ev)
	check(burst_hit.size() == 1 and int(burst_hit[0]["damage"]) == int(mc[0]["payload"]["damage"]), "PR9 마력 감응: 실제 폭발 피해 = 표식 증가값")
	# 스킬이 준비된 폭발: 2사이클 93틱에는 스킬(225%) + 충전 폭발(300%)이 함께 터진다
	var rs = mk([unit("a1", "combat_sense", "", "staff", "F1")], "frost_02", 7)
	step_until(rs, 93)
	var sk93: Array = []
	var bc93: Array = []
	for ev in evs(rs, "skill_cast"):
		if int(ev["tick"]) == 93:
			sk93.append(ev)
	for ev in evs(rs, "basic_cast"):
		if int(ev["tick"]) == 93:
			bc93.append(ev)
	check(sk93.size() == 1 and bool(sk93[0]["payload"].get("burst", false)) and bc93.size() == 1 and bool(bc93[0]["payload"].get("burst", false)) and int(bc93[0]["raw_coeff_or_fixed"]) == int(d["pr9"]["staff_charge_mult_pct"]),
		"PR9 폭발+스킬: 스킬이 준비된 2R 폭발(93틱)은 스킬과 충전 폭발이 함께 터진다")


# ───────────────────────── 6. 소질 4종 연결 ─────────────────────────

func _t_talents_pr9() -> void:
	# 전투 감각: 2R 후속·재공격 추가타에 +25%p (50 → 75%)
	var r = mk([unit("a1", "combat_sense", "", "sword", "F1")], "frost_01", 7)
	r.run_to_end()
	var tt: Array = evs(r, "talent_trigger")
	var add_pct: int = int(d["pr9"]["talent_links"]["combat_sense"]["followup_bonus_add_pct"])
	var tt_ok: bool = tt.size() >= 1
	for ev in tt:
		if int(ev["tick"]) == 52:
			tt_ok = tt_ok and int(ev["payload"]["pct"]) == 50 + add_pct and str(ev["payload"]["effect"]) == "bonus_damage"
		if int(ev["tick"]) == 75:
			tt_ok = false   # 75틱(2사이클 1R 교환)은 후속이 아니므로 발동하지 않음(3회째 적중)
	check(tt_ok and tt.size() >= 1 and int(tt[0]["tick"]) == 52, "PR9 전투 감각: 2R 재공격(52틱) 추가타 +50+%d=%d%% (1R 교환 75틱은 후속 아님)" % [add_pct, 50 + add_pct])
	var bd: Array = []
	for ev in evs(r, "damage"):
		if str(ev["outcome"]) == "bonus_damage":
			bd.append(ev)
	check(bd.size() >= 1 and int(bd[0]["tick"]) == 52 and int(bd[0]["damage"]) == CoreRules.fdiv(int(tt[0]["payload"]["base_damage"]) * 75, 100), "PR9 전투 감각: 추가 피해량 = floor(기본 피해×75/100)")
	# 강인한 체질: 첫 공격(15틱)에서 보호막 20% + 그 공격자(적)에게 보호막 반격
	var rt = mk([unit("a1", "tough_body", "", "sword", "F1")], "frost_01", 7)
	var ut: Dictionary = rt.get_unit("a1")
	var et: Dictionary = rt.get_unit("e_1_1")
	var ehp0: int = int(et["hp"])
	step_until(rt, 15)
	var c_ev: Array = []
	for ev in evs(rt, "damage"):
		if str(ev["outcome"]) == "counter":
			c_ev.append(ev)
	var c_tt: Array = []
	for ev in evs(rt, "talent_trigger"):
		if str(ev["payload"]["effect"]) == "counter":
			c_tt.append(ev)
	var basic_exp: int = rr.rules.hit_damage(int(ut["a0"]), 100, int(ut["atk_pct"]), int(ut["skill_extra"]), false, int(ut["crowd_factor"]), int(ut["row_out"]), int(et["incoming_pct"]))
	var exp_c: int = CoreRules.fdiv(basic_exp * 50, 100)
	check(int(ut["shield"]) == 20 and c_ev.size() == 1 and int(c_ev[0]["tick"]) == 15 and str(c_ev[0]["target_id"]) == "e_1_1" and int(c_ev[0]["damage"]) == exp_c and int(et["hp"]) == ehp0 - basic_exp - exp_c,
		"PR9 강인한 체질: 최초 HP 피해(15틱) → 보호막 20 + 공격자에게 보호막 반격 %d 피해" % exp_c)
	check(c_tt.size() == 1 and int(c_tt[0]["payload"].get("counter_pct", 0)) == 50 and str(c_tt[0]["payload"]["talent_id"]) == "tough_body", "PR9 강인한 체질: talent_trigger effect=counter · counter_pct 50")
	# 마력 감응: 1R 선제 행동에서 무기별 선제 표식 (활 8 · 검·방패 15 · 지팡이 22)
	var want_tick: Dictionary = {"bow": 8, "sword": 15, "shield": 15, "staff": 22}
	for w in ["bow", "sword", "shield", "staff"]:
		var rw = mk([unit("a1", "mana_affinity", "", w, "F1")], "frost_01", 7)
		step_until(rw, 30)
		var ap: Array = []
		for ev in evs(rw, "mark_applied"):
			ap.append(ev)
		check(ap.size() == 1 and int(ap[0]["tick"]) == int(want_tick[w]) and str(ap[0]["payload"].get("source", "")).find("mana_affinity") >= 0, "PR9 마력 감응: %s 1R 선제 표식 %d틱" % [w, int(want_tick[w])])
	# 생명 감응: 공격 사이 회복 — 활 1타(8틱) → 2타(46틱) 사이에 자기 회복, 검 2타는 52틱(2R 재공격)에서
	var rl = mk([unit("a1", "life_affinity", "", "bow", "F1")], "frost_01", 7)
	var ul: Dictionary = rl.get_unit("a1")
	ul["hp"] = 40
	step_until(rl, 50)
	var hl: Array = []
	for ev in evs(rl, "heal"):
		if str(ev["outcome"]) == "talent":
			hl.append(ev)
	check(hl.size() == 1 and int(hl[0]["tick"]) == 46 and str(hl[0]["target_id"]) == "a1", "PR9 생명 감응: 공격 사이(46틱 2R 후속 사격 적중)에 자기 회복")
	# 장신구 전투당 1회 제한은 라운드 전환에 초기화되지 않는다
	var ra = mk([unit("a1", "life_affinity", "", "bow", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "life_amulet")], "frost_01", 7)
	var ua1: Dictionary = ra.get_unit("a1")
	ua1["hp"] = 20
	ra.run_to_end()
	var at3: Array = []
	for ev in evs(ra, "accessory_trigger"):
		if str(ev["payload"].get("accessory_id", "life_amulet")) == "life_amulet":
			at3.append(ev)
	check(bool(ra.get_unit("a2")["acc_used"]) == true and evs(ra, "heal").size() >= 2 and at3.size() == 1, "PR9 1회 제한 유지: 여러 라운드에 걸쳐 여러 번 회복해도 생명의 부적은 전투당 1회")


# ───────────────────────── 7. 1R 종료 후 1회 자리 맞바꾸기 ─────────────────────────

func _swap_party() -> Array:
	return [unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "tough_body", "", "shield", "F2"),
		unit("a3", "mana_affinity", "", "staff", "B1"), unit("a4", "life_affinity", "", "bow", "B2")]


func _t_swap_once() -> void:
	# (a) 기본 ON: 1R 종료(29틱)에서 대기 → step_tick 은 false, 틱이 흐르지 않는다
	var r = mk(_swap_party(), "frost_03", 7)
	check(r.swap_enabled == true and r.awaiting_swap == false, "PR9 자리 교체: 기본 ON · 시작은 대기 아님")
	step_until(r, 29, false)
	check(r.tick == 29 and r.awaiting_swap == true, "PR9 자리 교체: 1R 종료(29틱)에서 결정 대기")
	var re29: Array = evs(r, "round_end")
	check(re29.size() == 1 and bool(re29[0]["payload"]["swap_available"]) and int(re29[0]["payload"]["round"]) == 1, "PR9 자리 교체: 1R round_end swap_available=true")
	var st: bool = r.step_tick()
	check(st == false and r.tick == 29, "PR9 자리 교체: 결정 전에는 틱이 흐르지 않는다(step_tick false)")
	check(r.choose_swap_keep() == true and r.awaiting_swap == false, "PR9 자리 교체: [그대로 진행] → 대기 해제")
	var sd: Array = evs(r, "swap_decision")
	check(sd.size() == 1 and str(sd[0]["payload"]["outcome"]) == "keep", "PR9 자리 교체: keep 결정 이벤트")
	check(r.choose_swap_keep() == false, "PR9 자리 교체: 대기 상태가 아니면 keep 무시")
	check(r.step_tick() == true and r.tick == 30, "PR9 자리 교체: [그대로 진행] 뒤 30틱부터 재개")
	# 2사이클 1R 종료(89틱)에는 다시 묻지 않는다
	step_until(r, 89, false)
	check(r.tick == 89 and r.awaiting_swap == false, "PR9 자리 교체: 다음 사이클 1R 종료에는 다시 묻지 않음")
	var re89: Array = []
	for e in evs(r, "round_end"):
		if int(e["tick"]) == 89:
			re89.append(e)
	check(re89.size() == 1 and not bool(re89[0]["payload"]["swap_available"]), "PR9 자리 교체: 2사이클 round_end swap_available=false")
	r.run_to_end()
	check(r.finished, "PR9 자리 교체: keep 후 전투 끝까지 정상 진행(%s)" % r.result)

	# (b) 자리 맞바꾸기 실행: a1(F1 검) ↔ a3(B1 지팡이)
	var r2 = mk(_swap_party(), "frost_03", 7)
	step_until(r2, 29, false)
	var u1: Dictionary = r2.get_unit("a1")
	var u3: Dictionary = r2.get_unit("a3")
	var hp1_before: int = int(u1["hp"])
	var hp3_before: int = int(u3["hp"])
	var w1_before: String = str(u1["weapon_id"])
	var w3_before: String = str(u3["weapon_id"])
	var res: Dictionary = r2.choose_swap_positions("a1", "a3")
	check(bool(res.get("ok", false)) and str(res.get("slot_a", "")) == "B1" and str(res.get("slot_b", "")) == "F1", "PR9 자리 교체 실행: a1↔a3 슬롯 교환 반환 %s" % str(res))
	check(str(u1["slot_id"]) == "B1" and str(u1["row_kind"]) == "B" and int(u1["index"]) == int(r2.slot_defs["B1"]["index"]) and int(u1["row"]) == int(r2.slot_defs["B1"]["row"]), "PR9 자리 교체 실행: a1 슬롯·줄·인덱스가 B1 기준으로 갱신")
	check(str(u3["slot_id"]) == "F1" and str(u3["row_kind"]) == "F" and int(u3["index"]) == int(r2.slot_defs["F1"]["index"]), "PR9 자리 교체 실행: a3 슬롯이 F1(전열)로 갱신")
	var sorted_ok: bool = true
	for i in range(r2.allies.size()):
		if i > 0 and int(r2.allies[i - 1]["index"]) > int(r2.allies[i]["index"]):
			sorted_ok = false
	check(sorted_ok and str(r2.allies[0]["id"]) == "a3" and str(r2.allies[2]["id"]) == "a1" and str(r2.allies[3]["id"]) == "a4", "PR9 자리 교체 실행: allies 가 슬롯 인덱스 순으로 재정렬(a3 F1 · a1 B1)")
	var rm1: Dictionary = r2.rules.row_mods(str(u1["class_id"]), "B", str(u1["weapon_id"]))
	var exp_u1_out: int = int(rm1["out_pct"])
	var exp_u1_in: int = int(rm1["incoming_add"])
	check(int(u1["row_out"]) == exp_u1_out and int(u1["terms"]["row_in"]) == exp_u1_in and int(u1["row_in"]) == exp_u1_in, "PR9 자리 교체 실행: 줄 보정 재계산(a1 row_out %d · row_in %d)" % [int(u1["row_out"]), int(u1["row_in"])])
	check(int(u1["hp"]) == hp1_before and int(u3["hp"]) == hp3_before and str(u1["weapon_id"]) == w1_before and str(u3["weapon_id"]) == w3_before, "PR9 자리 교체 실행: 무기·체력은 그대로")
	check(r2.awaiting_swap == false and r2.swap_used == true and r2.choose_swap_positions("a1", "a4")["ok"] == false, "PR9 자리 교체 실행: 전투당 1회 — 두 번째 교체는 거부")
	var sds: Array = evs(r2, "swap_decision")
	check(sds.size() == 1 and str(sds[0]["payload"]["outcome"]) == "swap" and str(sds[0]["payload"]["a"]) == "a1" and str(sds[0]["payload"]["b"]) == "a3", "PR9 자리 교체 실행: swap_decision 이벤트(outcome=swap)")
	# 방패 a2 는 여전히 전열(F2) → 후열 a3(B1)·a4(B2) 보호, a1(B1)도 보호
	var sp_sw: Array = []
	for e in evs(r2, "shield_protect"):
		if int(e["tick"]) == 29:
			sp_sw.append(e)
	check(sp_sw.size() == 1 and bool(sp_sw[0]["payload"]["active"]) and sp_sw[0]["payload"]["protected_ids"].has("a1") and sp_sw[0]["payload"]["protected_ids"].has("a4") and not sp_sw[0]["payload"]["protected_ids"].has("a3") and not sp_sw[0]["payload"]["protected_ids"].has("a2") and int(u1["protect_pct"]) == 20 and int(u3["protect_pct"]) == 0,
		"PR9 자리 교체 실행: 보호 재적용 — 후열 a1·a4 -20% · 전열로 간 a3 0% · a2 0%")
	check(r2.step_tick() == true and r2.tick == 30, "PR9 자리 교체 실행: 교체 후 30틱부터 재개")
	# 교체 후 2사이클 1R: 활 a1(B1) 선제 사격, 지팡이 a3(F1) 충전
	step_until(r2, 68)
	var s68: Array = []
	for e in evs(r2, "basic_cast"):
		if int(e["tick"]) == 68:
			s68.append(str(e["actor_id"]))
	check(s68.has("a4"), "PR9 자리 교체 실행: 바뀐 자리 기준 2사이클 활 선제 사격(68틱)")

	# (c) 방패를 후열로 맞바꾸면 보호가 꺼진다: a2(F2 방패) ↔ a3(B1 지팡이)
	var r3 = mk(_swap_party(), "frost_03", 7)
	step_until(r3, 29, false)
	var res3: Dictionary = r3.choose_swap_positions("a2", "a3")
	check(bool(res3.get("ok", true)) and str(r3.get_unit("a2")["row_kind"]) == "B" and str(r3.get_unit("a3")["row_kind"]) == "F", "PR9 자리 교체(방패→후열): a2 방패 후열 · a3 지팡이 전열")
	var sp_off: Array = []
	for e in evs(r3, "shield_protect"):
		if int(e["tick"]) == 29:
			sp_off.append(e)
	check(sp_off.size() == 1 and not bool(sp_off[0]["payload"]["active"]) and int(r3.get_unit("a4")["protect_pct"]) == 0, "PR9 자리 교체(방패→후열): 전열에 방패가 없어 보호 비활성 · 후열 protect_pct 0")
	r3.run_to_end()
	check(r3.finished, "PR9 자리 교체(방패→후열): 이후 전투 정상 진행(%s)" % r3.result)

	# (d) OFF 옵션: meta swap_once=false → 묻지 않는다
	var r4 = mk(_swap_party(), "frost_03", 7, {"swap_once": false})
	check(r4.swap_enabled == false, "PR9 자리 교체 OFF: meta swap_once=false → swap_enabled false")
	step_until(r4, 30, false)
	check(r4.tick == 30 and r4.awaiting_swap == false, "PR9 자리 교체 OFF: 29틱에서 멈추지 않고 30틱으로 진행")
	var re_off: Array = evs(r4, "round_end")
	check(re_off.size() == 1 and not bool(re_off[0]["payload"]["swap_available"]), "PR9 자리 교체 OFF: round_end swap_available=false")
	r4.run_to_end()
	check(r4.finished and evs(r4, "swap_decision").is_empty(), "PR9 자리 교체 OFF: swap_decision 없음 · 전투 정상 진행(%s)" % r4.result)

	# (e) 대기 중 OFF 로 바꾸면 [그대로 진행] 으로 닫힌다
	var r5 = mk(_swap_party(), "frost_03", 7)
	step_until(r5, 29, false)
	r5.set_swap_enabled(false)
	check(r5.awaiting_swap == false and evs(r5, "swap_decision").size() == 1 and str(evs(r5, "swap_decision")[0]["payload"]["outcome"]) == "keep", "PR9 자리 교체: 대기 중 OFF 전환 → keep 로 닫힘")

	# (f) 정보 조회 API: 예상 공격 대상 · 우선순위 · 보호 효과
	var r6 = mk(_swap_party(), "frost_03", 7)
	step_until(r6, 2)
	var inf_bow: Dictionary = r6.pr9_info("a4")
	var inf_staff: Dictionary = r6.pr9_info("a3")
	var inf_shield: Dictionary = r6.pr9_info("a2")
	var inf_sword: Dictionary = r6.pr9_info("a1")
	var inf_enemy: Dictionary = r6.pr9_info("e_3_4")
	check(str(inf_bow["timing_key"]) == "pr9_timing_bow" and str(inf_bow["priority"]) == "BACK" and r6.expected_target_ids("a4") == ["e_3_4"], "PR9 정보: 활 = 1R 선제→2R 후속 · 후열 우선 · 예상 대상 e_3_4(후열)")
	check(str(inf_staff["timing_key"]) == "pr9_timing_staff" and str(inf_staff["priority"]) == "FRONT" and r6.expected_target_ids("a3") == ["e_3_1"], "PR9 정보: 지팡이 = 1R 충전→2R 폭발 · 전열 우선 · 예상 대상 e_3_1")
	check(str(inf_staff["protect_pct"]) == "20" and int(inf_staff["protect_pct"]) == 20 and int(inf_shield["protect_pct"]) == 0, "PR9 정보: 후열 지팡이 protect_pct 20 · 전열 방패 0")
	check(str(inf_shield["timing_key"]) == "pr9_timing_shield" and bool(inf_shield["is_shield_front"]) and str(inf_sword["timing_key"]) == "pr9_timing_sword", "PR9 정보: 방패(전열=후열 보호) · 검 타이밍 키")
	check(str(inf_enemy["team"]) == "enemy" and str(inf_enemy["priority"]) == "BACK" and str(inf_enemy["timing_key"]) == "pr9_timing_enemy" and r6.expected_target_ids("e_3_4").size() >= 1, "PR9 정보: 적(frost_hunter) = 후열 우선 · 예상 대상 존재")


# ───────────────────────── 8. 런 연결(옵션 전달 · 저장 호환) ─────────────────────────

func _t_run_level() -> void:
	var p: Dictionary = rr.new_profile()
	var sv: Dictionary = rr.start_verify_run(p)
	check(sv.get("ok", false) and bool(sv["run"].get("verify", false)), "PR9 런: 검증 모드 런 생성")
	var run: Dictionary = sv["run"]
	check(bool(run.get("swap_once", false)) == true and rr.swap_once_of(run) == true, "PR9 런: 시작 런에 swap_once 기본 ON")
	check(rr.meta_args(run).keys().size() == 2 and rr.meta_args(run).has("meta_hp") and rr.meta_args(run).has("meta_atk"), "PR9 런: meta_args 는 {meta_hp, meta_atk} 랭크만 유지(기존 계약)")
	rr.set_swap_once(run, false)
	check(bool(run["swap_once"]) == false and rr.swap_once_of(run) == false and rr.validate_run(run).is_empty(), "PR9 런: set_swap_once(false) → 저장 값 반영 · validate_run 통과")
	var bt: Dictionary = rr.begin_battle(run)
	check(bt.get("ok", false) and bt["runner"].swap_enabled == false, "PR9 런: OFF 옵션이 전투 러너에 전달(swap_enabled false)")
	rr.set_swap_once(run, true)
	var res0: String = bt["runner"].run_to_end()
	if bt["runner"].finished:
		rr.finish_battle(p, run, res0, bt["runner"].events)
	run["phase"] = "PREPARE"
	run["e"] = 3
	var bt2: Dictionary = rr.begin_battle(run)
	check(bt2.get("ok", false) and bt2["runner"].swap_enabled == true, "PR9 런: ON 옵션이 전투 러너에 전달(swap_enabled true)")
	bt2["runner"].run_to_end()
	var bad: Dictionary = run.duplicate(true)
	bad["swap_once"] = "yes"
	var errs: Array = rr.validate_run(bad)
	check(errs.size() >= 1, "PR9 런: swap_once 비-bool 런은 validate_run 에서 거부")
	# 일반 런도 기본 ON, 시작 후보 카드 4줄·무기 1칸·장신구 1칸·1차 전직 3종 계약은 그대로(회귀 가드)
	var st: Dictionary = rr.start_run(p, 42)
	check(bool(st["run"].get("swap_once", false)) == true, "PR9 런: 일반 런도 swap_once 기본 ON")
	check(rr.has_method("start_verify_run") and d["pr8"]["first_classes"].size() == 3 and d["pr8"]["accessories"].size() == 6, "PR9 회귀 가드: 1차 전직 3종 · 장신구 6종 데이터 유지")


# ───────────────────────── 9. UI: 클릭 정보 · 화살표 · 자리 교체 · PVFX ─────────────────────────

func _t_ui_battle_pr9() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	b.show_title()
	await process_frame
	b.start_verify()
	await process_frame
	check(b.screen == "PREP" and bool(b.run.get("verify", false)), "PR9 UI: 검증 모드(4인 파티 · frost_03 · 고정 씨앗) 준비 화면")
	# 상단 바 토글 버튼: 준비·전투에서 보이고, 이웃 버튼과 겹치지 않는다
	check(b.swap_toggle_button != null and b.swap_toggle_button.visible and b.swap_toggle_button.text == str(d["ui_text"]["pr9_swap_toggle_on"]), "PR9 UI: 준비 화면 상단 `1R 자리교체 ON` 버튼")
	var r_t: Rect2 = b.swap_toggle_button.get_global_rect()
	var r_s: Rect2 = b._sound_button.get_global_rect()
	var r_p: Rect2 = b.swap_toggle_button.get_parent().get_node_or_null("SwapToggleButton").get_global_rect() if b.swap_toggle_button.get_parent().get_node_or_null("SwapToggleButton") != null else r_t
	check(not r_t.intersects(r_s) and r_t.end.x <= b.verify_exit_button.get_global_rect().position.x and r_p == r_t, "PR9 UI: 토글 버튼이 소리 버튼·검증 종료 버튼과 겹치지 않음")
	b.start_battle()
	await process_frame
	check(b.screen == "BATTLE" and b.runner != null and b.runner._pr9, "PR9 UI: 전투 시작 · 2라운드 엔진")
	check(b.swap_toggle_button.visible and b.swap_toggle_button.text == "1R 자리교체 ON", "PR9 UI: 전투 중에도 상단 토글 표시")
	# 평소 전투 화면: 대청소 유지(카드·화살표 없음) + 적 붉은 외곽선
	check(not b._info.visible and b.inspect_arrow == null and b._line_layer.get_child_count() == 0, "PR9 UI: 평소 전투 화면 — 정보 카드·화살표 없음(대청소 유지)")
	var enemy_outline_ok: bool = true
	var ally_outline_none: bool = true
	for u in b.runner.enemies:
		var v: UnitView = b.views[str(u["id"])]
		var orr: Rect2 = v.outline_rect()
		if not v.outline_visible() or orr.size.x <= 0.0:
			enemy_outline_ok = false
	for u in b.runner.allies:
		if b.views[str(u["id"])].outline_visible():
			ally_outline_none = false
	check(enemy_outline_ok and ally_outline_none, "PR9 UI: 적 붉은 외곽선 표시 · 아군은 외곽선 없음(피아 구분)")
	# 클릭: 지팡이 a_0004(B1) → 정보 카드(공격 타이밍·대상 우선순위·보호 효과) + 예상 대상 화살표
	b.inspect_unit("a_0004")
	await process_frame
	var card_txt: String = b._info.text
	check(b.card_panel.visible and b._info.visible and b.inspect_id == "a_0004", "PR9 UI 클릭: 정보 카드 표시")
	check(card_txt.find("공격 타이밍 : " + str(d["ui_text"]["pr9_timing_staff"])) >= 0 and card_txt.find("대상 우선순위 : " + str(d["ui_text"]["pr9_priority_front"])) >= 0 and card_txt.find("보호 효과 : " + str(d["ui_text"]["pr9_protect_target"]).replace("{p}", "20")) >= 0,
		"PR9 UI 클릭: 카드 3항목 — 공격 타이밍(1R 충전→2R 폭발) · 대상 우선순위(전열 우선) · 보호 효과(-20%% 후열 보호) [%s]" % card_txt.replace("\n", " / "))
	check(card_txt.find("\n") >= 0 and not card_txt.contains("상성"), "PR9 UI 클릭: 별도 상성표 없음 — 정보 카드만")
	check(b.inspect_arrow != null and is_instance_valid(b.inspect_arrow) and str(b.inspect_arrow.get_meta("from_id", "")) == "a_0004" and str(b.inspect_arrow.get_meta("to_id", "")) == "e_3_1" and b.inspect_target_ids == ["e_3_1"],
		"PR9 UI 클릭: 예상 공격 대상 화살표 a_0004 → e_3_1(전열)")
	check(b.inspect_arrow.get_child_count() >= 4 and b._line_layer.get_child_count() == 1, "PR9 UI 클릭: 화살표는 _line_layer 위 Line2D+촉(4피스)")
	# 활 a_0001(F1) → 후열 우선(e_3_4)
	b.inspect_unit("a_0001")
	await process_frame
	check(str(b.inspect_arrow.get_meta("to_id", "")) == "e_3_4" and b._info.text.find("공격 타이밍 : " + str(d["ui_text"]["pr9_timing_bow"])) >= 0 and b._info.text.find("대상 우선순위 : " + str(d["ui_text"]["pr9_priority_back"])) >= 0,
		"PR9 UI 클릭: 활은 1R 선제→2R 후속 · 후열 우선 · 화살표 e_3_4(후열)")
	# 적 클릭: 적 정보(공격 타이밍·우선순위) + 예상 대상 화살표(→아군)
	b.inspect_unit("e_3_4")
	await process_frame
	check(b.inspect_arrow != null and str(b.inspect_arrow.get_meta("from_id", "")) == "e_3_4" and b._info.text.find("공격 타이밍 : " + str(d["ui_text"]["pr9_timing_enemy_ranged"])) >= 0 and b._info.text.find("대상 우선순위 : " + str(d["ui_text"]["pr9_priority_back"])) >= 0,
		"PR9 UI 클릭: 적(frost_hunter) 정보 카드 — 원거리 타이밍 · 후열 우선 · 예상 대상 화살표")
	# 같은 유닛 다시 클릭 → 선택 해제
	b.inspect_unit("e_3_4")
	await process_frame
	check(b.inspect_id == "" and b.inspect_arrow == null and not b.card_panel.visible and not b._info.visible, "PR9 UI 클릭: 다시 누르면 해제(카드·화살표 숨김)")
	# 8틱 활 선제 사격: PVFX hit-spark + 1프레임 화이트 실루엣 + 약한 넉백
	var guard: int = 0
	while b.runner.tick < 8 and guard < 20:
		b.advance_ticks(1)
		guard += 1
	await process_frame
	check(int(b.seen_types.get("basic_cast", 0)) >= 1 and b.white_flash_count >= 1, "PR9 UI 연출: 8틱 활 선제 사격 — 피격 1프레임 화이트 실루엣 발동(%d회)" % b.white_flash_count)
	check(b.pvfx_played.has("hit-spark") or b.pvfx_played.has("crit-hit"), "PR9 UI PVFX: 히트 프레임에 hit-spark/crit-hit 재생 %s" % str(b.pvfx_played))
	# 22틱 지팡이 충전: magic-circle + 마력 충전 표시 + `마력 충전!` 팝업
	while b.runner.tick < 22 and guard < 40:
		b.advance_ticks(1)
		guard += 1
	await process_frame
	check(b.pvfx_played.has("magic-circle") and b.views["a_0004"].charged_mark_visible() and _texts(b._fx_layer).has(str(d["ui_text"]["pr9_charge_float"])),
		"PR9 UI 연출: 1R 지팡이 충전(22틱) — magic-circle · 머리 위 충전 표시 · `마력 충전!`")
	check(b.pvfx_played.has("aegis-ward"), "PR9 UI PVFX: 1R 방패 후열 보호(aegis-ward) 재생 %s" % str(b.pvfx_played))
	# 29틱: 1R 종료 → 자리 교체 선택 패널(기본 강조 [그대로 진행]) — 열 때 클릭 정보 카드·화살표는 정리
	b.inspect_unit("a_0001")
	await process_frame
	check(b.inspect_id == "a_0001" and b.inspect_arrow != null, "PR9 UI: 패널 전 클릭 정보 표시 중")
	while b.runner.tick < 29 and not b.swap_prompt_open and guard < 80:
		b.advance_ticks(1)
		guard += 1
	await process_frame
	check(b.runner.tick == 29 and b.swap_prompt_open and b.swap_panel.visible, "PR9 UI 자리 교체: 28→29틱에서 선택 패널 열림 · 틱 정지")
	check(b.inspect_id == "" and b.inspect_arrow == null and not b.card_panel.visible and not b._info.visible, "PR9 UI 자리 교체: 패널이 열릴 때 정보 카드·화살표를 닫아 겹치지 않음")
	check(b.swap_keep_button != null and b.swap_keep_button.text == str(d["ui_text"]["pr9_swap_keep_btn"]) and b.swap_keep_button.name == "SwapKeepButton", "PR9 UI 자리 교체: 기본 버튼 `그대로 진행`")
	check(b.swap_keep_button.has_focus() and b.swap_pick_buttons.size() == 4, "PR9 UI 자리 교체: [그대로 진행] 기본 포커스 · 생존 아군 4명 칩")
	check(_texts(b.swap_panel).has(str(d["ui_text"]["pr9_swap_hint"])), "PR9 UI 자리 교체: 안내 문구 표시(전투당 1회)")
	var tick_before: int = b.runner.tick
	b.advance_ticks(5)
	check(b.runner.tick == tick_before and b.swap_prompt_open, "PR9 UI 자리 교체: 선택 전에는 advance_ticks 도 진행하지 않음")
	b.inspect_unit("a_0001")
	check(b.inspect_id == "" and b.inspect_arrow == null, "PR9 UI 자리 교체: 선택 패널 중에는 클릭 정보 표시 안 함")
	# 실제 교체: a_0001(활 F1) ↔ a_0003(방패 F3)
	var pos_before_1: Vector2 = b.views["a_0001"].position
	var pos_before_3: Vector2 = b.views["a_0003"].position
	b.swap_pick_buttons["a_0001"].pressed.emit()
	await process_frame
	check(b.swap_pick_first == "a_0001" and b.swap_hint_label.text == str(d["ui_text"]["pr9_swap_pick_hint"]) and b.swap_prompt_open, "PR9 UI 자리 교체: 첫 대원 선택 → 두 번째 대원 안내")
	b.swap_pick_buttons["a_0003"].pressed.emit()
	await process_frame
	check(not b.swap_prompt_open and not b.swap_panel.visible, "PR9 UI 자리 교체: 두 번째 대원 선택 → 교체 완료 · 패널 닫힘")
	check(str(b.runner.get_unit("a_0001")["slot_id"]) == "F3" and str(b.runner.get_unit("a_0003")["slot_id"]) == "F1", "PR9 UI 자리 교체: 엔진 슬롯 a_0001=F3 · a_0003=F1")
	check(b.views["a_0001"].position != pos_before_1 and b.views["a_0003"].position != pos_before_3 and b.views["a_0001"].position == b._ally_view_pos("F3") and b.views["a_0003"].position == b._ally_view_pos("F1") and b.views["a_0001"].get_meta("home_pos") == b.views["a_0001"].position,
		"PR9 UI 자리 교체: 타일 위치도 새 슬롯으로 이동(홈 좌표 갱신)")
	check(str(b._slot_of_entity.get("a_0001", "")) == "F3" and str(b._slot_of_entity.get("a_0003", "")) == "F1", "PR9 UI 자리 교체: 슬롯 캐시 갱신")
	check(_texts(b._fx_layer).has(str(d["ui_text"]["pr9_swap_done_float"])), "PR9 UI 자리 교체: `자리 교체!` 팝업")
	check(str(b.run["slots"]["F1"]) == "a_0001" and str(b.run["slots"]["F3"]) == "a_0003" and str(b.run["slots"]["B1"]) == "a_0004", "PR9 UI 자리 교체: 런 저장 slots(다음 전투 배치)는 건드리지 않는 전투 한정 교체")
	check(b.runner.swap_used == true and b.runner.awaiting_swap == false, "PR9 UI 자리 교체: 사용 표시 · 대기 해제")
	# 교체 후 화살표·카드도 새 자리 기준: 활 a_0001(F3, 전열) → 이제 후열 우선은 그대로 BACK 우선(활) · 방패 a_0003(F1, 전열) → 보호 효과 문구
	b.inspect_unit("a_0003")
	await process_frame
	check(b._info.text.find("보호 효과 : " + str(d["ui_text"]["pr9_protect_shield"]).replace("{p}", "20")) >= 0 and b.inspect_arrow != null, "PR9 UI 자리 교체 후: 전열 방패 정보 카드에 보호 효과 문구 · 화살표")
	b.inspect_unit("a_0003")
	await process_frame
	# 33틱: 2R 지팡이 충전 폭발 → arcane-burst · `충전 폭발!` · 충전 표시 해제 · 흰 실루엣
	while b.runner.tick < 33 and guard < 60:
		b.advance_ticks(1)
		guard += 1
	await process_frame
	check(b.pvfx_played.has("arcane-burst") and _texts(b._fx_layer).has(str(d["ui_text"]["pr9_burst_float"])), "PR9 UI 연출: 2R 충전 폭발(33틱) — arcane-burst · `충전 폭발!`")
	check(not b.views["a_0004"].charged_mark_visible(), "PR9 UI 연출: 폭발 뒤 지팡이 충전 표시 해제")
	var live: Array = b._live_popups("e_3_1")
	var lanes: Dictionary = {}
	var y_ok: bool = true
	for l in live:
		lanes[int(l.get_meta("popup_lane", -1))] = true
	check(live.size() >= 1 and live.size() <= P2R.PR9_POPUP_LANES and lanes.size() == live.size(), "PR9 UI 팝업: 같은 타일 동시 팝업 %d줄 ≤ %d레인 · 레인 겹침 없음" % [live.size(), P2R.PR9_POPUP_LANES])
	check(b.fx_count() <= P2R.FX_HARD_CAP, "PR9 UI: 이펙트 노드 상한 이내 (%d ≤ %d)" % [b.fx_count(), P2R.FX_HARD_CAP])
	# 39틱 연쇄 처리 → 끝까지 진행: 두 번째 1R 종료(89틱)에는 자리 교체 패널이 다시 뜨지 않는다
	var prompt_count: int = 1
	var was_open: bool = false
	var steps: int = 0
	while b.screen == "BATTLE" and steps < 3000:
		if b.swap_prompt_open:
			prompt_count += 1
			b.choose_swap_keep()
		b.advance_ticks(10)
		steps += 10
		if b.screen == "BATTLE" and b.runner.tick >= 89 and not was_open:
			was_open = true
			check(not b.swap_prompt_open and not b.runner.awaiting_swap, "PR9 UI 자리 교체: 2사이클 1R 종료(89틱 이후)에는 선택 패널이 다시 뜨지 않음")
	check(b.screen == "RESULT" and prompt_count == 1, "PR9 UI: 끝까지 진행 — 자리 교체 기회는 딱 1회만(%d회) · 결과 %s" % [prompt_count, b.outcome])
	check(b.pvfx_played.has("aegis-ward") and b.pvfx_played.has("hit-spark") and b.pvfx_played.has("magic-circle") and b.pvfx_played.has("arcane-burst"), "PR9 UI PVFX: 전투 중 CC0 이펙트 4종 이상 실제 재생 %s" % str(b.pvfx_played))
	b.queue_free()
	await process_frame

	# OFF 토글: OFF 로 켜면 1R 종료에서 패널이 뜨지 않고, 전투 중 ON 으로 되돌릴 수 있다
	_cleanup()
	var b2 = _make_board()
	await process_frame
	b2.show_title()
	await process_frame
	b2.start_verify()
	await process_frame
	b2.toggle_swap_once()
	await process_frame
	check(b2.run["swap_once"] == false and b2.swap_toggle_button.text == str(d["ui_text"]["pr9_swap_toggle_off"]) and b2.swap_toggle_button.button_pressed == false, "PR9 UI OFF 토글: 준비 화면에서 OFF → 문구 `1R 자리교체 OFF`")
	b2.start_battle()
	await process_frame
	check(b2.runner.swap_enabled == false, "PR9 UI OFF 토글: 전투 러너 swap_enabled false")
	var g2: int = 0
	while b2.runner.tick < 30 and b2.screen == "BATTLE" and g2 < 60:
		b2.advance_ticks(1)
		g2 += 1
	check(b2.runner.tick == 30 and not b2.swap_prompt_open and not b2.runner.awaiting_swap, "PR9 UI OFF 토글: 29틱에서 멈추지 않고 30틱으로 진행(패널 없음)")
	b2.toggle_swap_once()
	await process_frame
	check(b2.run["swap_once"] == true and b2.runner.swap_enabled == true and b2.swap_toggle_button.text == str(d["ui_text"]["pr9_swap_toggle_on"]), "PR9 UI ON 토글: 전투 중 ON 으로 되돌리면 runner 에 즉시 반영")
	while b2.screen == "BATTLE" and g2 < 2000:
		g2 += 10
		if b2.swap_prompt_open:
			b2.choose_swap_keep()
		b2.advance_ticks(10)
	check(b2.screen == "RESULT", "PR9 UI OFF→ON 토글: 전투 정상 종료(%s)" % b2.outcome)
	b2.queue_free()
	await process_frame
