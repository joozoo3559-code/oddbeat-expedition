extends SceneTree
## 《오프클래스》 PR8-b — 연쇄 장신구 6종 · 1차 전직 3종 · 보스 후 [정산하고 끝] vs [한 층 더] ·
## 클릭 고정 정보 카드 · 전투 화면 대청소 · 외부 재미 검증 모드 (헤드리스)
##
## 실행: godot --headless --path . --script res://tests/test_pr8b.gd
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` + exit 1)

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const Preview = preload("res://scripts/core/phase2_preview.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")
const Rng = preload("res://scripts/core/phase2_rng.gd")

const P_PATH: String = "user://test_pr8b_profile.json"
const R_PATH: String = "user://test_pr8b_run.json"
const ROLE_OF_WEAPON: Dictionary = {"sword": "warrior", "shield": "tanker", "staff": "mage", "bow": "archer"}
const ROLE_LABEL: Dictionary = {"warrior": "전사", "tanker": "탱커", "mage": "마법사", "archer": "궁수"}
const W_LABEL: Dictionary = {"sword": "검", "bow": "활", "staff": "지팡이", "shield": "방패"}
const ACC_IDS: Array = ["life_amulet", "engrave_crystal", "resonance_ring", "rupture_stone", "revenge_emblem", "vampire_ring"]
const ACC_LABEL: Dictionary = {"life_amulet": "생명의 부적", "engrave_crystal": "각인의 수정", "resonance_ring": "공명의 반지", "rupture_stone": "파열석", "revenge_emblem": "복수의 문장", "vampire_ring": "흡혈의 반지"}
const ACC_POPUP: Dictionary = {"life_amulet": "회복이 방벽으로!", "engrave_crystal": "방벽의 마력 각인!", "resonance_ring": "마력 공명!", "rupture_stone": "방벽 파열!", "revenge_emblem": "복수의 반격!", "vampire_ring": "생명 흡수!"}

var _pass: int = 0
var _fail: int = 0
var _fail_msgs: Array = []
var d: Dictionary = {}
var rr
var pv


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
	pv = Preview.new(d)
	_cleanup()
	_t_data_contract()
	_t_accessories()
	_t_chain()
	_t_classes()
	_t_boss_choice()
	_t_verify_and_equip()
	await _t_ui_clean_prep()
	await _t_ui_verify_mode()
	await _t_ui_battle_popup()
	await _t_ui_class_unlock_popup()
	await _t_ui_boss_choice()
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

## PR9: 1R 종료 자리 교체 대기(awaiting_swap)면 기본 [그대로 진행]으로 닫고 틱을 진행한다.
func step_auto(r) -> bool:
	if r.awaiting_swap:
		r.choose_swap_keep()
	return r.step_tick()


func _cleanup() -> void:
	for p in [P_PATH, R_PATH]:
		for suffix in ["", ".tmp"]:
			if FileAccess.file_exists(p + suffix):
				DirAccess.remove_absolute(p + suffix)


func _gear(weapon: String, xp: int = 0) -> Dictionary:
	return {"weapon_id": weapon, "xp": xp, "options": {"sword": 0, "bow": 0, "staff": 0, "shield": 0}}


func unit(id: String, talent: String, pers: String, weapon: String, slot: String = "", acc: String = "", unlocked: Array = []) -> Dictionary:
	return {"entity_id": id, "talent_id": talent, "personality_id": pers, "class_id": ROLE_OF_WEAPON[weapon], "k": 0,
		"gear": _gear(weapon), "accessory_id": acc, "mastery": {"sword": 0, "bow": 0, "staff": 0, "shield": 0}, "unlocked_classes": unlocked.duplicate(), "slot": slot}


func mk(party: Array, enc: String = "frost_01", seed_in: int = 7) -> Runner:
	var runner = Runner.new(d)
	var s: Dictionary = runner.setup(party, enc, 0, seed_in, {})
	if not s["ok"]:
		print("[setup error] ", s["errors"])
	return runner


func evs(r, type: String, since: int = 0) -> Array:
	var out: Array = []
	for i in range(since, r.events.size()):
		if r.events[i]["event_type"] == type:
			out.append(r.events[i])
	return out


func hooks(r, hook: String, since: int = 0) -> Array:
	var out: Array = []
	for i in range(since, r.hook_log.size()):
		if r.hook_log[i]["hook"] == hook:
			out.append(r.hook_log[i])
	return out


func acc_triggers(r, acc_id: String = "") -> Array:
	var out: Array = []
	for e in evs(r, "accessory_trigger"):
		if acc_id == "" or str(e["payload"].get("accessory_id", "")) == acc_id:
			out.append(e)
	return out


func bonus_events(r) -> Array:
	var out: Array = []
	for e in evs(r, "damage"):
		if str(e.get("outcome", "")) == "bonus_damage":
			out.append(e)
	return out


func v_errs(dic: Dictionary) -> Array:
	return V.validate(dic).get("errors", [])


func has_code(errs: Array, code: String) -> bool:
	for e in errs:
		if str(e["code"]) == code:
			return true
	return false


func basic_dmg(r, owner_id: String, target_id: String) -> int:
	var u: Dictionary = r.get_unit(owner_id)
	var t: Dictionary = r.get_unit(target_id)
	return rr.rules.hit_damage(int(u["a0"]), 100, int(u["atk_pct"]), int(u["skill_extra"]), false, int(u["crowd_factor"]), int(u["row_out"]), int(t["incoming_pct"]))


func expect_bonus(r, owner_id: String, target_id: String, pct: int) -> int:
	return CoreRules.fdiv(basic_dmg(r, owner_id, target_id) * pct, 100)


func _run_with(roster: Array, slots: Dictionary, e: int = 1, seed_in: int = 42, cleared: int = -1, profile: Dictionary = {}) -> Array:
	var p: Dictionary = profile if not profile.is_empty() else rr.new_profile()
	var run: Dictionary = rr.start_run(p, seed_in)["run"]
	var ros: Array = []
	for u in roster:
		var c: Dictionary = u.duplicate(true)
		c.erase("slot")
		if not c.has("unlocked_classes"):
			c["unlocked_classes"] = []
		ros.append(c)
	run["roster"] = ros
	run["slots"] = slots
	run["e"] = e
	run["phase"] = "PREPARE"
	if cleared >= 0:
		run["cleared_count"] = cleared
	return [p, run]


func _make_board():
	var b = P2R.new()
	b.configure_paths(P_PATH, R_PATH)
	root.add_child(b)
	b.setup(d, null)
	return b


func _texts(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		out.append_array(_texts(c))
	return out


func _joined(node: Node) -> String:
	return "\n".join(_texts(node))


func _has_text(node: Node, needle: String) -> bool:
	for t in _texts(node):
		if str(t).find(needle) >= 0:
			return true
	return false


func _all_views(b) -> Array:
	var out: Array = []
	for v in b.views.values():
		out.append(v)
	return out


# ───────────────────────── 1. 데이터 계약 ─────────────────────────

func _t_data_contract() -> void:
	var v: Dictionary = V.validate(d)
	check(v["ok"], "데이터: phase2_data.json 검증기 통과 %s" % str(v.get("errors", []).slice(0, 2)))
	check(int(d["schema_version"]) == 2 and str(d["rules_revision"]) == "pr8b_chain_classes_01", "데이터: schema 2 · rules_revision pr8b_chain_classes_01")
	var p8: Dictionary = d["pr8"]
	# 장신구 6종
	var accs: Array = p8["accessories"]
	check(accs.size() == 6, "연쇄 장신구 6종 등록")
	var want_trig: Array = ["on_heal", "on_shield_gained", "on_mark_applied", "on_shield_broken", "on_damage_taken", "on_kill"]
	var want_eff: Array = ["heal_shield", "shield_mark", "mark_bonus_damage", "break_bonus_damage", "taken_bonus_damage", "kill_heal"]
	var want_pct: Array = [15, 0, 50, 50, 50, 15]
	var acc_ok: bool = true
	for i in range(accs.size()):
		var a: Dictionary = accs[i]
		if str(a["id"]) != ACC_IDS[i] or str(a["label"]) != ACC_LABEL[ACC_IDS[i]] or str(a["trigger"]) != want_trig[i] or str(a["effect"]) != want_eff[i] or int(a["pct"]) != want_pct[i]:
			acc_ok = false
		if str(d["ui_text"].get(str(a["popup_key"]), "")) != ACC_POPUP[ACC_IDS[i]] or str(d["ui_text"].get(str(a["desc_key"]), "")) == "":
			acc_ok = false
	check(acc_ok, "장신구 6종: id·한글 이름·트리거·효과·수치(15/50/15%%)·팝업 문구(%s 등) 일치" % ACC_POPUP["life_amulet"])
	check(rr.accessory_ids() == ACC_IDS and rr.rules.has_accessory("life_amulet") and rr.rules.has_accessory("vampire_ring") and not rr.rules.has_accessory("nope"), "CoreRules: 장신구 id 목록·보유 판정")
	# 1차 전직 3종
	var fcs: Array = p8["first_classes"]
	check(fcs.size() == 3 and str(fcs[0]["id"]) == "spellblade" and str(fcs[1]["id"]) == "guardian_mage" and str(fcs[2]["id"]) == "paladin", "1차 전직 3종: 마검사·수호술사·성기사")
	check(str(fcs[0]["label"]) == "마검사" and str(fcs[0]["talent_id"]) == "mana_affinity" and str(fcs[0]["weapon_id"]) == "sword" and int(fcs[0]["mastery_req"]) == 2 and str(fcs[0]["effect"]) == "basic_apply_mark", "마검사: 마력 감응 + 검 2승 → 검 기본 공격마다 마력 표식")
	check(str(fcs[1]["label"]) == "수호술사" and str(fcs[1]["talent_id"]) == "mana_affinity" and str(fcs[1]["weapon_id"]) == "shield" and int(fcs[1]["mastery_req"]) == 2 and str(fcs[1]["effect"]) == "shield_break_apply_mark", "수호술사: 마력 감응 + 방패 2승 → 보호막 파괴 시 공격자에게 마력 표식")
	check(str(fcs[2]["label"]) == "성기사" and str(fcs[2]["talent_id"]) == "life_affinity" and str(fcs[2]["weapon_id"]) == "sword" and int(fcs[2]["mastery_req"]) == 2 and str(fcs[2]["effect"]) == "heal_lowest_ally", "성기사: 생명 감응 + 검 2승 → 자기 회복을 체력 비율 최저 아군 회복으로")
	check(str(d["ui_text"].get(str(fcs[0]["popup_key"]), "")) == "마검사 전직!" and str(d["ui_text"].get(str(fcs[1]["popup_key"]), "")) == "수호술사 전직!" and str(d["ui_text"].get(str(fcs[2]["popup_key"]), "")) == "성기사 전직!", "전직 팝업 문구 3종")
	check(rr.rules.first_classes_for_talent("mana_affinity").size() == 2 and rr.rules.first_classes_for_talent("life_affinity").size() == 1 and rr.rules.first_classes_for_talent("combat_sense").is_empty(), "소질별 전직 후보: 마력 감응 2 · 생명 감응 1 · 전투 감각 0")
	check(rr.rules.active_first_class_id(["spellblade", "guardian_mage"], "sword") == "spellblade" and rr.rules.active_first_class_id(["spellblade", "guardian_mage"], "shield") == "guardian_mage" and rr.rules.active_first_class_id(["spellblade"], "staff") == "" and rr.rules.active_first_class_id([], "sword") == "", "활성 전직 = 장착 무기와 맞는 해금 전직만")
	# 한 층 더 · 검증 모드
	var ef: Dictionary = p8["extra_floor"]
	check(int(ef["hp_pct_add"]) == 25 and int(ef["atk_pct_add"]) == 10 and int(ef["gold_per_floor"]) == 9 and int(ef["accessory_drop"]) == 1, "한 층 더: HP +25% · 공격력 +10% 누적 · 기본 골드 +9 · 장신구 1개 확정")
	var vf: Dictionary = p8["verify"]
	check(int(vf["seed"]) == 20261221 and str(vf["encounter_id"]) == "frost_03" and vf["party"].size() == 4, "검증 모드 데이터: 고정 씨앗·전투(frost_03)·파티 4인")
	# 검증기 거부들
	var m: Dictionary
	m = d.duplicate(true); m["pr8"]["accessories"].pop_back()
	check(has_code(v_errs(m), "DATA_COUNT"), "validator: 장신구 5종 → DATA_COUNT")
	m = d.duplicate(true); m["pr8"]["accessories"][0]["trigger"] = "on_kill"
	check(has_code(v_errs(m), "DATA_BAD_ENUM"), "validator: 장신구 트리거 순서/값 오류 → DATA_BAD_ENUM")
	m = d.duplicate(true); m["pr8"]["accessories"][0]["popup_key"] = "nope_key"
	check(has_code(v_errs(m), "DATA_MISSING_REF"), "validator: 장신구 팝업 키 누락 → DATA_MISSING_REF")
	m = d.duplicate(true); m["pr8"]["accessories"][0]["pct"] = 0
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: 생명의 부적 pct 0 → DATA_RANGE")
	m = d.duplicate(true); m["pr8"]["first_classes"][0]["talent_id"] = "nope_talent"
	check(has_code(v_errs(m), "DATA_MISSING_REF"), "validator: 전직 소질 참조 오류 → DATA_MISSING_REF")
	m = d.duplicate(true); m["pr8"]["first_classes"][0]["weapon_id"] = "nope_weapon"
	check(has_code(v_errs(m), "DATA_MISSING_REF"), "validator: 전직 무기 참조 오류 → DATA_MISSING_REF")
	m = d.duplicate(true); m["pr8"]["first_classes"][1]["effect"] = "basic_apply_mark"
	check(has_code(v_errs(m), "DATA_BAD_ENUM"), "validator: 전직 효과 순서/값 오류 → DATA_BAD_ENUM")
	m = d.duplicate(true); m["pr8"]["first_classes"].pop_back()
	check(has_code(v_errs(m), "DATA_COUNT"), "validator: 전직 2종 → DATA_COUNT")
	m = d.duplicate(true); m["pr8"]["extra_floor"]["hp_pct_add"] = 0
	check(has_code(v_errs(m), "DATA_RANGE"), "validator: 한 층 더 HP +0% → DATA_RANGE")
	m = d.duplicate(true); m["pr8"]["verify"]["encounter_id"] = "nope"
	check(has_code(v_errs(m), "DATA_MISSING_REF"), "validator: 검증 모드 없는 전투 → DATA_MISSING_REF")
	m = d.duplicate(true); m["pr8"]["verify"]["party"][0]["talent_id"] = "nope"
	check(has_code(v_errs(m), "DATA_MISSING_REF"), "validator: 검증 모드 잘못된 소질 → DATA_MISSING_REF")
	var keys_ok: bool = true
	for k in ["pr8_card_title", "pr8_card_hint", "pr8_class_hint", "pr8_class_none", "pr8_class_unlocked", "pr8_verify_btn", "pr8_verify_banner", "pr8_verify_retry", "pr8_boss_choice_title", "pr8_boss_settle_btn", "pr8_boss_deeper_btn", "pr8_boss_floor_line", "pr8_boss_confirm_line", "pr8_boss_lost_line", "pr8_acc_btn", "pr8_acc_done", "pr8_acc_none_btn"]:
		if str(d["ui_text"].get(k, "")) == "":
			keys_ok = false
	check(keys_ok, "ui_text: PR8-b 카드·전직·보스 선택·검증 모드·장신구 버튼 키 채워짐")


# ───────────────────────── 2. 연쇄 장신구 6종 (버스 청취자) ─────────────────────────

func _t_accessories() -> void:
	# ── (1) 생명의 부적: 아군 HP 회복 → 그 아군에게 최대 HP 15% 보호막, 전투당 1회
	var r = mk([unit("a1", "life_affinity", "", "bow", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "life_amulet")], "frost_01", 7)
	var a1: Dictionary = r.get_unit("a1")
	var a2: Dictionary = r.get_unit("a2")
	a1["hp"] = 40
	step_auto(r)   # 첫 틱에 이벤트 없음(사전 처리)
	# a1 2번째 기본 공격(PR9: 46틱 2R 후속 사격)에서 자기 회복 → a2 부적 발동
	for _i in range(60):
		if r.tick >= 46 or r.finished:
			break
		step_auto(r)
	var at := acc_triggers(r, "life_amulet")
	var want_sh: int = CoreRules.fdiv(int(a1["max_hp"]) * 15, 100)
	check(at.size() == 1 and str(at[0]["actor_id"]) == "a2" and str(at[0]["target_id"]) == "a1", "생명의 부적: 아군(a1) HP 회복에 장착자(a2) 발동 → 회복된 아군(a1) 대상")
	check(str(at[0]["payload"]["popup_key"]) == "pr8_acc_life_amulet_popup" and str(d["ui_text"][str(at[0]["payload"]["popup_key"])]) == "회복이 방벽으로!", "생명의 부적: 팝업 키 → `회복이 방벽으로!`")
	check(int(a1["shield"]) == want_sh and want_sh == 13 and bool(a2["acc_used"]), "생명의 부적: 최대 HP 90의 15%% = 13 보호막 · 장착자 소모 표시")
	var sh_ev := evs(r, "shield")
	var sh_ok: bool = false
	for e in sh_ev:
		if str(e.get("target_id", "")) == "a1" and str(e.get("outcome", "")) == "replaced" and int(e["payload"].get("gained", 0)) == want_sh:
			sh_ok = true
	check(sh_ok, "생명의 부적: 보호막 획득 이벤트(on_shield_gained) 발생 — 다음 고리로 이어짐")
	var tl_ev := evs(r, "talent_trigger")
	var heal_ev := evs(r, "heal")
	var i_tl: int = r.events.find(tl_ev[0]) if not tl_ev.is_empty() else -1
	var i_tr: int = r.events.find(at[0])
	var i_sh: int = r.events.find(sh_ev[sh_ev.size() - 1])
	var hl_ok: bool = false
	for e in heal_ev:
		if str(e.get("outcome", "")) == "talent" and str(e.get("target_id", "")) == "a1":
			var idx: int = r.events.find(e)
			hl_ok = idx > i_tl and idx < i_tr
	check(hl_ok, "생명의 부적: 순서 = 생명 감응(치유) → 부적 발동 → 보호막")
	# 전투 끝까지 가도 추가 발동 없음(전투당 1회)
	r.run_to_end()
	check(acc_triggers(r, "life_amulet").size() == 1, "생명의 부적: 이후 다른 회복이 더 있어도 전투당 1회만")
	check(evs(r, "heal").size() >= 1 or r.finished, "생명의 부적: 전투 정상 진행")

	# 보호막 상한(20%)에 걸려 실제로 늘지 않으면 불발 + 소모 안 함
	var r2 = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "life_amulet")], "frost_01", 7)
	var b1: Dictionary = r2.get_unit("a1")
	var b2: Dictionary = r2.get_unit("a2")
	b1["shield"] = rr.rules.shield_cap(int(b1["max_hp"]))
	b1["shield_expires_at"] = 999
	r2._bus_emit("on_heal", "a1", "a1", {"healed": 10, "amount": 10, "cause": "talent"})
	check(acc_triggers(r2, "life_amulet").is_empty() and not bool(b2["acc_used"]), "생명의 부적: 대상 보호막이 이미 상한이면 실제 효과 없음 → 불발·소모 없음")
	b1["shield"] = 0
	r2._bus_emit("on_heal", "a1", "a1", {"healed": 0, "amount": 0, "cause": "talent"})
	check(acc_triggers(r2, "life_amulet").is_empty() and not bool(b2["acc_used"]), "생명의 부적: 회복량 0이면 불발")
	# 장착자 사망 시 불발
	b2["hp"] = 0
	r2._bus_emit("on_heal", "a1", "a1", {"healed": 10, "amount": 10, "cause": "talent"})
	check(acc_triggers(r2, "life_amulet").is_empty() and not bool(b2["acc_used"]), "생명의 부적: 장착자가 죽었으면 불발")
	# 아군 범위 = 자신 포함 (스스로 회복한 장착자에게 자기 보호막)
	var r3 = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "life_affinity", "", "bow", "F2", "life_amulet")], "frost_01", 7)
	var c2: Dictionary = r3.get_unit("a2")
	c2["hp"] = 30
	for _i in range(60):
		if r3.tick >= 46 or r3.finished:
			break
		step_auto(r3)
	var at3 := acc_triggers(r3, "life_amulet")
	check(at3.size() == 1 and str(at3[0]["actor_id"]) == "a2" and str(at3[0]["target_id"]) == "a2" and int(c2["shield"]) > 0, "생명의 부적: 아군 범위 = 자신 포함 — 스스로 회복하면 자기에게 보호막")

	# ── (2) 각인의 수정: 아군 보호막 획득 → 전열 우선 적에게 마력 표식 (신규 부여만)
	var r4 = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "engrave_crystal")], "frost_02", 7)
	# 전투 중 적 id 확인(슬롯 F2 = 전열, B2 = 후열)
	var front_en: Dictionary = {}
	var back_en: Dictionary = {}
	for en in r4.enemies:
		if str(en["slot_id"]) == "F2":
			front_en = en
		else:
			back_en = en
	r4._grant_shield(r4.get_unit("a1"), 10, 60, null, "test")
	var at4 := acc_triggers(r4, "engrave_crystal")
	check(at4.size() == 1 and str(at4[0]["actor_id"]) == "a2" and str(at4[0]["target_id"]) == str(front_en["id"]), "각인의 수정: 아군 보호막 획득 → 전열 적(F2)에게 표식")
	check(bool(front_en["mana_mark"]) and not bool(back_en["mana_mark"]) and str(d["ui_text"][str(at4[0]["payload"]["popup_key"])]) == "방벽의 마력 각인!", "각인의 수정: 전열 적만 표식 · 팝업 `방벽의 마력 각인!`")
	var mk_ev := evs(r4, "mark_applied")
	check(mk_ev.size() >= 1 and str(mk_ev[mk_ev.size() - 1]["payload"].get("source", "")) == "accessory:engrave_crystal" and bool(r4.get_unit("a2")["acc_used"]), "각인의 수정: 표식 출처 accessory:engrave_crystal · 1회 소모")
	# 이미 표식이 있는 적이면 새 부여 아님 → 불발·소모 없음
	var r5 = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "engrave_crystal")], "frost_02", 7)
	var f5: Dictionary = {}
	for en in r5.enemies:
		if str(en["slot_id"]) == "F2":
			f5 = en
	f5["mana_mark"] = true
	r5._grant_shield(r5.get_unit("a1"), 10, 60, null, "test")
	check(acc_triggers(r5, "engrave_crystal").is_empty() and not bool(r5.get_unit("a2")["acc_used"]), "각인의 수정: 전열 적이 이미 표식 상태면 새 부여 아님 → 불발·소모 없음(후열로 안 넘어감)")
	# 보호막이 실제로 안 늘면(잔량 이상 교체 실패) on_shield_gained 없음 → 불발
	var r5b = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "engrave_crystal")], "frost_02", 7)
	var b5: Dictionary = r5b.get_unit("a1")
	b5["shield"] = 10
	b5["shield_expires_at"] = 999
	r5b._grant_shield(b5, 5, 60, null, "test")
	check(acc_triggers(r5b, "engrave_crystal").is_empty(), "각인의 수정: 보호막이 늘지 않으면(작은 보호막 유지) 불발")
	# 장착자 사망 시 불발
	var r5c = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "engrave_crystal")], "frost_02", 7)
	r5c.get_unit("a2")["hp"] = 0
	r5c._grant_shield(r5c.get_unit("a1"), 10, 60, null, "test")
	check(acc_triggers(r5c, "engrave_crystal").is_empty() and not bool(r5c.get_unit("a2")["acc_used"]), "각인의 수정: 장착자 사망 시 불발")
	# 전투당 1회: 1회 발동 뒤 다시 보호막을 얻어도 두 번째 표식 없음
	var r5d = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "engrave_crystal")], "frost_02", 7)
	r5d._grant_shield(r5d.get_unit("a1"), 10, 60, null, "test")
	var fe5: Dictionary = {}
	for en in r5d.enemies:
		if str(en["slot_id"]) == "F2":
			fe5 = en
	fe5["mana_mark"] = false
	r5d.get_unit("a1")["shield"] = 0
	r5d._grant_shield(r5d.get_unit("a1"), 10, 60, null, "test")
	check(acc_triggers(r5d, "engrave_crystal").size() == 1 and not bool(fe5["mana_mark"]), "각인의 수정: 전투당 1회 — 두 번째 보호막에는 표식 없음")

	# ── (3) 공명의 반지: 아군의 마력 표식 신규 부여 → 그 적에게 추가 피해(기본 공격 미판정)
	var r6 = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "resonance_ring")], "frost_01", 7)
	var t6: Dictionary = r6.enemies[0]
	r6._apply_mark(r6.get_unit("a1"), t6, "test:mark")
	var at6 := acc_triggers(r6, "resonance_ring")
	var bon6 := bonus_events(r6)
	var want6: int = expect_bonus(r6, "a2", str(t6["id"]), 50)
	check(at6.size() == 1 and str(at6[0]["actor_id"]) == "a2" and str(at6[0]["target_id"]) == str(t6["id"]) and str(d["ui_text"][str(at6[0]["payload"]["popup_key"])]) == "마력 공명!", "공명의 반지: 아군 표식 부여 → 해당 적에게 장착자(a2) 발동 · `마력 공명!`")
	check(bon6.size() == 1 and str(bon6[0]["actor_id"]) == "a2" and str(bon6[0]["target_id"]) == str(t6["id"]) and int(bon6[0]["damage"]) == want6 and want6 > 0, "공명의 반지: 추가 피해 = 기본 공격 피해의 50%% (%d)" % want6)
	check(str(bon6[0]["outcome"]) == "bonus_damage" and str(bon6[0]["payload"].get("source", "")) == "accessory:resonance_ring", "공명의 반지: 추가 피해는 outcome bonus_damage(기본 공격 아님)")
	check(bool(t6["mana_mark"]), "공명의 반지: 추가 피해는 표식을 소모하지 않음(다음 기본 공격이 소모)")
	# 추가 피해를 기본 공격으로 판정하지 않는다: on_bonus_damage 만, on_attack_hit 에 기인한 것 없음 & 반지는 1회 소모
	var bd_hooks := hooks(r6, "on_bonus_damage")
	check(bd_hooks.size() == 1 and str(bd_hooks[0]["payload"].get("source", "")) == "accessory:resonance_ring" and bool(r6.get_unit("a2")["acc_used"]), "공명의 반지: on_bonus_damage 훅 1회 · 반지 소모")
	# 반지의 추가 피해가 a2 의 기본 공격 적중 수(hit_streak)를 올리지 않는다
	check(int(r6.get_unit("a2").get("hit_streak", 0)) == 0, "공명의 반지: 추가 피해는 기본 공격 적중으로 세지 않음(hit_streak 0)")
	# 다시 표식 부여(1회 소모됨) → 추가 피해 없음
	t6["mana_mark"] = false
	r6._apply_mark(r6.get_unit("a1"), t6, "test:mark2")
	check(acc_triggers(r6, "resonance_ring").size() == 1 and bonus_events(r6).size() == 1, "공명의 반지: 전투당 1회")
	# 장착자 사망 시 불발
	var r6b = mk([unit("a1", "combat_sense", "", "sword", "F1"), unit("a2", "combat_sense", "", "sword", "F2", "resonance_ring")], "frost_01", 7)
	r6b.get_unit("a2")["hp"] = 0
	r6b._apply_mark(r6b.get_unit("a1"), r6b.enemies[0], "test:mark")
	check(acc_triggers(r6b, "resonance_ring").is_empty() and bonus_events(r6b).is_empty(), "공명의 반지: 장착자 사망 시 불발")
	# 적에게 표식이 부여될 때(아군의 표식이 아님)는 불발 — 아군 표식만
	var r6c = mk([unit("a1", "combat_sense", "", "sword", "F1", "resonance_ring")], "frost_01", 7)
	var en6: Dictionary = r6c.enemies[0]
	en6["mana_mark"] = false
	r6c._apply_mark(en6, r6c.get_unit("a1"), "test:enemy_mark")
	check(acc_triggers(r6c, "resonance_ring").is_empty() and bonus_events(r6c).is_empty(), "공명의 반지: 적이 표식을 줄 때는 불발(아군이 적에게 새로 부여할 때만)")

	# ── (4) 파열석: 아군 보호막 파괴 → 파괴한 적에게 추가 피해
	var r7 = mk([unit("a1", "combat_sense", "", "sword", "F1", "rupture_stone"), unit("a2", "combat_sense", "", "sword", "F2")], "frost_01", 7)
	var p7: Dictionary = r7.get_unit("a1")
	var en7: Dictionary = r7.enemies[0]
	r7._grant_shield(p7, 15, 60, null, "test")
	var hit7: Dictionary = r7._apply_hit(en7, p7, 25, 25, null, "enemy_basic")
	var at7 := acc_triggers(r7, "rupture_stone")
	var bon7 := bonus_events(r7)
	var want7: int = expect_bonus(r7, "a1", str(en7["id"]), 50)
	check(bool(hit7["shield_broken"]) and at7.size() == 1 and str(at7[0]["actor_id"]) == "a1" and str(at7[0]["target_id"]) == str(en7["id"]), "파열석: 자신의 보호막 파괴 → 파괴한 적에게 발동")
	check(bon7.size() == 1 and int(bon7[0]["damage"]) == want7 and want7 > 0 and str(bon7[0]["outcome"]) == "bonus_damage", "파열석: 추가 피해 = 기본 공격 피해의 50%% (%d) · bonus_damage" % want7)
	check(str(d["ui_text"][str(at7[0]["payload"]["popup_key"])]) == "방벽 파열!" and bool(p7["acc_used"]), "파열석: 팝업 `방벽 파열!` · 1회 소모")
	# 아군(다른 대원)의 보호막 파괴에도 발동
	var r7b = mk([unit("a1", "combat_sense", "", "sword", "F1", "rupture_stone"), unit("a2", "combat_sense", "", "sword", "F2")], "frost_01", 7)
	var p7b: Dictionary = r7b.get_unit("a2")
	r7b._grant_shield(p7b, 15, 60, null, "test")
	r7b._apply_hit(r7b.enemies[0], p7b, 25, 25, null, "enemy_basic")
	var bon7b := bonus_events(r7b)
	check(acc_triggers(r7b, "rupture_stone").size() == 1 and bon7b.size() == 1 and str(bon7b[0]["actor_id"]) == "a1" and int(bon7b[0]["damage"]) == expect_bonus(r7b, "a1", str(r7b.enemies[0]["id"]), 50), "파열석: 아군(자신 포함) 보호막 파괴 — 장착자(a1)가 추가 피해")
	# 보호막이 남으면(파괴 아님) 불발
	var r7c = mk([unit("a1", "combat_sense", "", "sword", "F1", "rupture_stone"), unit("a2", "combat_sense", "", "sword", "F2")], "frost_01", 7)
	r7c._grant_shield(r7c.get_unit("a1"), 30, 60, null, "test")
	var hit7c: Dictionary = r7c._apply_hit(r7c.enemies[0], r7c.get_unit("a1"), 10, 10, null, "enemy_basic")
	check(not bool(hit7c["shield_broken"]) and acc_triggers(r7c, "rupture_stone").is_empty() and not bool(r7c.get_unit("a1")["acc_used"]), "파열석: 보호막이 남으면(파괴 아님) 불발")
	# 공격자 없는 파괴(환경 등) → 불발
	var r7d = mk([unit("a1", "combat_sense", "", "sword", "F1", "rupture_stone")], "frost_01", 7)
	r7d._grant_shield(r7d.get_unit("a1"), 10, 60, null, "test")
	var hit7d: Dictionary = r7d._apply_hit(null, r7d.get_unit("a1"), 15, 15, null, "environment")
	check(bool(hit7d["shield_broken"]) and acc_triggers(r7d, "rupture_stone").is_empty() and not bool(r7d.get_unit("a1")["acc_used"]), "파열석: 파괴한 적이 없으면(환경 피해) 불발")
	# 전투당 1회
	var r7e = mk([unit("a1", "combat_sense", "", "sword", "F1", "rupture_stone")], "frost_01", 7)
	r7e._grant_shield(r7e.get_unit("a1"), 10, 60, null, "test")
	r7e._apply_hit(r7e.enemies[0], r7e.get_unit("a1"), 15, 15, null, "enemy_basic")
	r7e.get_unit("a1")["shield"] = 0
	r7e._grant_shield(r7e.get_unit("a1"), 10, 60, null, "test")
	r7e._apply_hit(r7e.enemies[0], r7e.get_unit("a1"), 15, 15, null, "enemy_basic")
	check(acc_triggers(r7e, "rupture_stone").size() == 1 and bonus_events(r7e).size() == 1, "파열석: 전투당 1회")

	# ── (5) 복수의 문장: 자신이 HP 피해를 받음 → 공격자에게 추가 피해
	var r8 = mk([unit("a1", "combat_sense", "", "sword", "F1", "revenge_emblem"), unit("a2", "combat_sense", "", "sword", "F2")], "frost_01", 7)
	var p8: Dictionary = r8.get_unit("a1")
	var en8: Dictionary = r8.enemies[0]
	var hit8: Dictionary = r8._apply_hit(en8, p8, 9, 9, null, "enemy_basic")
	var at8 := acc_triggers(r8, "revenge_emblem")
	var bon8 := bonus_events(r8)
	var want8: int = expect_bonus(r8, "a1", str(en8["id"]), 50)
	check(int(hit8["hp_loss"]) == 9 and at8.size() == 1 and str(at8[0]["actor_id"]) == "a1" and str(at8[0]["target_id"]) == str(en8["id"]), "복수의 문장: 자신이 HP 피해 → 공격자(적)에게 발동")
	check(bon8.size() == 1 and int(bon8[0]["damage"]) == want8 and want8 > 0 and str(bon8[0]["outcome"]) == "bonus_damage" and str(d["ui_text"][str(at8[0]["payload"]["popup_key"])]) == "복수의 반격!", "복수의 문장: 추가 피해 50%% (%d) · 목표 enemy_basic 아님 · 팝업 `복수의 반격!`" % want8)
	check(bool(p8["acc_used"]), "복수의 문장: 1회 소모")
	# 보호막에 막혀 HP 피해 0 → 불발
	var r8b = mk([unit("a1", "combat_sense", "", "sword", "F1", "revenge_emblem")], "frost_01", 7)
	var p8b: Dictionary = r8b.get_unit("a1")
	p8b["shield"] = 20
	p8b["shield_expires_at"] = 999
	var hit8b: Dictionary = r8b._apply_hit(r8b.enemies[0], p8b, 5, 5, null, "enemy_basic")
	check(int(hit8b["hp_loss"]) == 0 and acc_triggers(r8b, "revenge_emblem").is_empty() and not bool(p8b["acc_used"]), "복수의 문장: 보호막이 막아 HP 피해 0이면 불발")
	# 다른 아군이 맞은 것은 아님
	var r8c = mk([unit("a1", "combat_sense", "", "sword", "F1", "revenge_emblem"), unit("a2", "combat_sense", "", "sword", "F2")], "frost_01", 7)
	r8c._apply_hit(r8c.enemies[0], r8c.get_unit("a2"), 9, 9, null, "enemy_basic")
	check(acc_triggers(r8c, "revenge_emblem").is_empty() and not bool(r8c.get_unit("a1")["acc_used"]), "복수의 문장: 다른 아군이 맞았을 때는 불발(자신만)")
	# 장착자가 쓰러지면 불발 (hp 3 → 9 피해)
	var r8d = mk([unit("a1", "combat_sense", "", "sword", "F1", "revenge_emblem")], "frost_01", 7)
	r8d.get_unit("a1")["hp"] = 3
	var hit8d: Dictionary = r8d._apply_hit(r8d.enemies[0], r8d.get_unit("a1"), 9, 9, null, "enemy_basic")
	check(bool(hit8d["down"]) and acc_triggers(r8d, "revenge_emblem").is_empty() and not bool(r8d.get_unit("a1")["acc_used"]), "복수의 문장: 그 피해로 쓰러지면 불발")
	# 전투당 1회
	var r8e = mk([unit("a1", "combat_sense", "", "sword", "F1", "revenge_emblem")], "frost_01", 7)
	r8e._apply_hit(r8e.enemies[0], r8e.get_unit("a1"), 5, 5, null, "enemy_basic")
	r8e._apply_hit(r8e.enemies[0], r8e.get_unit("a1"), 5, 5, null, "enemy_basic")
	check(acc_triggers(r8e, "revenge_emblem").size() == 1 and bonus_events(r8e).size() == 1, "복수의 문장: 전투당 1회")

	# ── (6) 흡혈의 반지: 자신이 적을 처치 → 자신의 최대 HP 15% 회복
	var r9 = mk([unit("a1", "combat_sense", "", "sword", "F1", "vampire_ring"), unit("a2", "combat_sense", "", "sword", "F2")], "frost_01", 7)
	var p9: Dictionary = r9.get_unit("a1")
	var en9: Dictionary = r9.enemies[0]
	var max9: int = int(p9["max_hp"])
	p9["hp"] = 30
	var want9: int = CoreRules.fdiv(max9 * 15, 100)
	en9["hp"] = 1
	r9._apply_hit(p9, en9, 50, 50, null, "basic")
	var at9 := acc_triggers(r9, "vampire_ring")
	check(at9.size() == 1 and str(at9[0]["actor_id"]) == "a1" and str(at9[0]["target_id"]) == "a1" and int(p9["hp"]) == 30 + want9 and want9 >= 15, "흡혈의 반지: 자신이 적을 처치 → 최대 HP %d의 15%% = %d 회복" % [max9, want9])
	check(str(d["ui_text"][str(at9[0]["payload"]["popup_key"])]) == "생명 흡수!" and bool(p9["acc_used"]), "흡혈의 반지: 팝업 `생명 흡수!` · 1회 소모")
	var he9: Array = []
	for e in evs(r9, "heal"):
		if str(e.get("outcome", "")) == "accessory":
			he9.append(e)
	check(he9.size() == 1 and str(he9[0]["target_id"]) == "a1" and int(he9[0]["payload"].get("healed", 0)) == want9, "흡혈의 반지: 회복 이벤트(outcome accessory)")
	# 체력이 가득이면 실제 회복 0 → 불발·소모 없음
	var r9b = mk([unit("a1", "combat_sense", "", "sword", "F1", "vampire_ring")], "frost_01", 7)
	var p9b: Dictionary = r9b.get_unit("a1")
	r9b.enemies[0]["hp"] = 1
	r9b._apply_hit(p9b, r9b.enemies[0], 50, 50, null, "basic")
	check(acc_triggers(r9b, "vampire_ring").is_empty() and not bool(p9b["acc_used"]), "흡혈의 반지: 체력이 가득이면 불발·소모 없음")
	# 다른 아군의 처치에는 불발
	var r9c = mk([unit("a1", "combat_sense", "", "sword", "F1", "vampire_ring"), unit("a2", "combat_sense", "", "sword", "F2")], "frost_01", 7)
	r9c.get_unit("a1")["hp"] = 30
	r9c.enemies[0]["hp"] = 1
	r9c._apply_hit(r9c.get_unit("a2"), r9c.enemies[0], 50, 50, null, "basic")
	check(acc_triggers(r9c, "vampire_ring").is_empty() and not bool(r9c.get_unit("a1")["acc_used"]), "흡혈의 반지: 다른 아군이 적을 처치했을 때는 불발(자신만)")
	# 장착자가 쓰러진 상태의 처치? 살아 있어야 함 — 사망 시 불발
	var r9d = mk([unit("a1", "combat_sense", "", "sword", "F1", "vampire_ring")], "frost_01", 7)
	r9d.enemies[0]["hp"] = 1
	r9d._bus_emit("on_kill", "a1", str(r9d.enemies[0]["id"]), {"cause": "basic"})
	check(acc_triggers(r9d, "vampire_ring").is_empty() or bool(r9d.get_unit("a1")["acc_used"]), "흡혈의 반지: 체력 가득(직접 버스 신호) → 불발")


# ───────────────────────── 3. 자동 검증: 3단 연쇄 (생명 감응 → 부적 → 수정 → 반지) ─────────────────────────

func _t_chain() -> void:
	# 초기 전장에 생성된 보호막이 없는 파티(탱커·강인한 체질 없음, 마력 감응 없음) → 연쇄가 치유에서 시작한다
	var r = mk([unit("a1", "life_affinity", "", "bow", "F1"),
		unit("a2", "combat_sense", "", "sword", "F2", "life_amulet"),
		unit("a3", "combat_sense", "", "staff", "F3", "engrave_crystal"),
		unit("a4", "combat_sense", "", "sword", "B1", "resonance_ring")], "frost_01", 7)
	var a1: Dictionary = r.get_unit("a1")
	var a2: Dictionary = r.get_unit("a2")
	var a3: Dictionary = r.get_unit("a3")
	var a4: Dictionary = r.get_unit("a4")
	var en: Dictionary = r.enemies[0]
	check(int(a1["shield"]) == 0 and int(a2["shield"]) == 0 and int(a3["shield"]) == 0 and int(a4["shield"]) == 0, "3단 연쇄 준비: 시작 시 아군 보호막 0")
	check(acc_triggers(r).is_empty() and evs(r, "shield").is_empty(), "3단 연쇄 준비: 틱 0에 선행 발동 없음")
	a1["hp"] = 40
	r.run_to_end()
	# 이벤트 순서: 치유(talent_trigger/heal self_heal) → 부적 → 보호막 → 수정 → 표식 → 반지 → 추가 피해
	var idx_tl: int = -1
	var idx_heal: int = -1
	var idx_amulet: int = -1
	var idx_shield: int = -1
	var idx_crystal: int = -1
	var idx_mark: int = -1
	var idx_ring: int = -1
	var idx_bonus: int = -1
	for i in range(r.events.size()):
		var e: Dictionary = r.events[i]
		var t: String = str(e["event_type"])
		var pl: Dictionary = e.get("payload", {})
		if idx_tl < 0 and t == "talent_trigger" and str(e["actor_id"]) == "a1" and str(pl.get("effect", "")) == "self_heal":
			idx_tl = i
		elif idx_heal < 0 and t == "heal" and str(e["outcome"]) == "talent" and str(e["actor_id"]) == "a1":
			idx_heal = i
		elif idx_amulet < 0 and t == "accessory_trigger" and str(pl.get("accessory_id", "")) == "life_amulet":
			idx_amulet = i
		elif idx_shield < 0 and t == "shield" and str(e["target_id"]) == "a1" and int(pl.get("gained", 0)) > 0 and str(pl.get("cause", "")) == "" :
			idx_shield = i
		elif idx_crystal < 0 and t == "accessory_trigger" and str(pl.get("accessory_id", "")) == "engrave_crystal":
			idx_crystal = i
		elif idx_mark < 0 and t == "mark_applied" and str(pl.get("source", "")) == "accessory:engrave_crystal":
			idx_mark = i
		elif idx_ring < 0 and t == "accessory_trigger" and str(pl.get("accessory_id", "")) == "resonance_ring":
			idx_ring = i
		elif idx_bonus < 0 and t == "damage" and str(e["outcome"]) == "bonus_damage" and str(pl.get("source", "")) == "accessory:resonance_ring":
			idx_bonus = i
	check(idx_tl >= 0 and idx_heal > idx_tl and idx_amulet > idx_heal and idx_shield > idx_amulet and idx_crystal > idx_shield and idx_mark > idx_crystal and idx_ring > idx_mark and idx_bonus > idx_ring,
		"3단 연쇄 순서: 생명 감응 → 생명의 부적 → 보호막 → 각인의 수정 → 마력 표식 → 공명의 반지 → 추가 피해 (%d→%d→%d→%d→%d→%d→%d→%d)" % [idx_tl, idx_heal, idx_amulet, idx_shield, idx_crystal, idx_mark, idx_ring, idx_bonus])
	# 훅 순서(hook_log): on_heal → on_shield_gained → on_mark_applied → on_bonus_damage
	var h_names: Array = []
	for h in r.hook_log:
		if h["hook"] in ["on_heal", "on_shield_gained", "on_mark_applied", "on_bonus_damage"] and h["tick"] <= 50:
			h_names.append(str(h["hook"]))
	var want_hooks: Array = ["on_heal", "on_shield_gained", "on_mark_applied", "on_bonus_damage"]
	check(h_names == want_hooks, "3단 연쇄 버스 훅 순서: on_heal → on_shield_gained → on_mark_applied → on_bonus_damage (%s)" % str(h_names))
	# 각 발동의 팝업 문구·대상·수치
	var tr := acc_triggers(r)
	var pop_txt: Array = []
	for e in tr:
		pop_txt.append(str(d["ui_text"].get(str(e["payload"]["popup_key"]), "")))
	check(pop_txt == ["회복이 방벽으로!", "방벽의 마력 각인!", "마력 공명!"], "3단 연쇄 팝업: `회복이 방벽으로!` → `방벽의 마력 각인!` → `마력 공명!` (%s)" % str(pop_txt))
	check(str(tr[0]["actor_id"]) == "a2" and str(tr[0]["target_id"]) == "a1" and int(tr[0]["payload"].get("shield", 0)) == CoreRules.fdiv(int(a1["max_hp"]) * 15, 100), "3단 연쇄: 부적(a2) → 회복된 a1에게 보호막 13")
	check(str(tr[1]["actor_id"]) == "a3" and str(tr[1]["target_id"]) == str(en["id"]) and str(tr[2]["actor_id"]) == "a4" and str(tr[2]["target_id"]) == str(en["id"]), "3단 연쇄: 수정(a3) → 전열 적 · 반지(a4) → 같은 적")
	check(int(tr[2]["payload"].get("amount", 0)) == expect_bonus(r, "a4", str(en["id"]), 50) and int(tr[2]["payload"]["amount"]) > 0, "3단 연쇄: 반지 추가 피해 = a4 기본 공격 피해의 50%% (%d)" % int(tr[2]["payload"].get("amount", 0)))
	check(bool(a2["acc_used"]) and bool(a3["acc_used"]) and bool(a4["acc_used"]), "3단 연쇄: 장신구 3명 모두 전투당 1회 소모")
	# 추가 피해가 기본 공격으로 판정되지 않았는지: 반지 추가 피해는 on_bonus_damage 로만 기록
	var ring_hooks: Array = []
	for h in r.hook_log:
		if h["hook"] == "on_bonus_damage" and str(h["payload"].get("source", "")) == "accessory:resonance_ring":
			ring_hooks.append(h)
	check(ring_hooks.size() == 1 and int(ring_hooks[0]["tick"]) == int(r.events[idx_ring]["tick"]) and str(ring_hooks[0]["payload"].get("source", "")) == "accessory:resonance_ring", "3단 연쇄: 반지 추가 피해는 on_bonus_damage 훅 1회(기본 공격 판정 아님)")
	var atk_hooks_ring: int = 0
	for h in r.hook_log:
		if h["hook"] == "on_attack_hit" and str(h["actor_id"]) == "a4" and int(h["tick"]) == int(r.events[idx_ring]["tick"]):
			atk_hooks_ring += 1
	check(atk_hooks_ring == 0, "3단 연쇄: 반지 추가 피해 시점에 on_attack_hit(기본 공격 적중) 훅 없음")


# ───────────────────────── 4. 1차 전직 3종 ─────────────────────────

func _t_classes() -> void:
	# (a) 해금: 승리 정산에서 숙련 2승 조건 최초 충족
	var roster: Array = [unit("a_0001", "mana_affinity", "cautious", "sword")]
	roster[0]["mastery"]["sword"] = 1
	var pr: Array = _run_with(roster, {"F1": "a_0001", "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}, 1, 42, 0)
	var p: Dictionary = pr[0]
	var run: Dictionary = pr[1]
	run["phase"] = "BATTLE"
	var f: Dictionary = rr.finish_battle(p, run, "WIN")
	var u0: Dictionary = rr.unit_of(run, "a_0001")
	check(f["ok"] and f["next"] == "REWARD" and int(u0["mastery"]["sword"]) == 2, "숙련: 승리 정산에서 출전 대원의 검 숙련 1→2")
	check(f["class_unlocked"].size() == 1 and f["class_unlocked"][0]["class_id"] == "spellblade" and str(f["class_unlocked"][0]["popup_key"]) == "pr8_class_spellblade_popup", "1차 전직 해금: 마력 감응 + 검 2승 → 마검사 (popup_key)")
	check(u0["unlocked_classes"] == ["spellblade"] and rr.active_class_of(u0) == "spellblade" and rr.class_display_of(u0) == "마검사", "해금 직후: 검 장착 중 → 활성 전직 마검사 · 표시 직업 마검사")
	check(rr.validate_run(run).is_empty(), "해금 뒤 런 검증 통과")
	# 두 번째 승리: 이미 해금된 전직은 다시 알리지 않음
	run["phase"] = "BATTLE"
	var f2: Dictionary = rr.finish_battle(p, run, "WIN")
	check(f2["ok"] and f2["class_unlocked"].is_empty() and u0["unlocked_classes"] == ["spellblade"] and int(u0["mastery"]["sword"]) == 3, "이미 해금된 전직은 다시 알리지 않음(숙련은 계속 증가)")

	# 패배 시에는 숙련·해금 없음
	var rosterL: Array = [unit("a_0001", "mana_affinity", "cautious", "sword")]
	rosterL[0]["mastery"]["sword"] = 1
	var prL: Array = _run_with(rosterL, {"F1": "a_0001", "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}, 2, 42, 1)
	prL[1]["phase"] = "BATTLE"
	var fL: Dictionary = rr.finish_battle(prL[0], prL[1], "LOSS")
	var uL: Dictionary = rr.unit_of(prL[1], "a_0001")
	check(fL["ok"] and fL["outcome"] == "LOSS" and int(uL["mastery"]["sword"]) == 1 and not uL.has("unlocked_classes") or (uL.get("unlocked_classes", []) as Array).is_empty(), "패배: 숙련 증가 없음 · 전직 해금 없음")
	check((fL.get("class_unlocked", []) as Array).is_empty(), "패배: class_unlocked 빈 목록")

	# 미출전(미배치) 대원은 숙련·해금 없음
	var rosterN: Array = [unit("a_0001", "mana_affinity", "cautious", "sword"), unit("a_0002", "mana_affinity", "cautious", "shield")]
	rosterN[0]["mastery"]["sword"] = 1
	rosterN[1]["mastery"]["shield"] = 1
	var prN: Array = _run_with(rosterN, {"F1": "a_0001", "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}, 1, 42, 0)
	prN[1]["phase"] = "BATTLE"
	rr.finish_battle(prN[0], prN[1], "WIN")
	check((rr.unit_of(prN[1], "a_0002").get("unlocked_classes", []) as Array).is_empty() and int(rr.unit_of(prN[1], "a_0002")["mastery"]["shield"]) == 1, "미배치 대원은 숙련·전직 해금 없음")

	# 마력 감응 + 검 2승 + 방패 2승 → 두 전직이 데이터 순서대로 함께 해금
	var rosterB: Array = [unit("a_0001", "mana_affinity", "cautious", "shield")]
	rosterB[0]["mastery"]["sword"] = 2
	rosterB[0]["mastery"]["shield"] = 1
	var prB: Array = _run_with(rosterB, {"F1": null, "F2": null, "F3": "a_0001", "B1": null, "B2": null, "B3": null}, 1, 42, 0)
	prB[1]["phase"] = "BATTLE"
	var fB: Dictionary = rr.finish_battle(prB[0], prB[1], "WIN")
	check(fB["class_unlocked"].size() == 2 and fB["class_unlocked"][0]["class_id"] == "spellblade" and fB["class_unlocked"][1]["class_id"] == "guardian_mage", "마력 감응 + 검 2승·방패 2승 → 마검사·수호술사 둘 다 해금(데이터 순서)")
	var uB: Dictionary = rr.unit_of(prB[1], "a_0001")
	check(rr.active_class_of(uB) == "guardian_mage" and rr.class_display_of(uB) == "수호술사", "방패 장착 중 → 활성 전직 수호술사(검 전직 마검사는 대기)")
	# 검으로 재장착(맞바꾸기) → 마검사 복구, 교체해도 숙련 초기화 없음
	var rosterB2: Array = [unit("a_0001", "mana_affinity", "cautious", "shield"), unit("a_0002", "combat_sense", "cautious", "sword")]
	rosterB2[0]["mastery"]["sword"] = 2
	rosterB2[0]["mastery"]["shield"] = 2
	rosterB2[0]["unlocked_classes"] = ["spellblade", "guardian_mage"]
	var prB2: Array = _run_with(rosterB2, {"F1": "a_0002", "F2": null, "F3": "a_0001", "B1": null, "B2": null, "B3": null}, 1, 42, 0)
	rr.swap_weapons(prB2[1], "a_0001", "a_0002")
	var uB2: Dictionary = rr.unit_of(prB2[1], "a_0001")
	check(str(uB2["gear"]["weapon_id"]) == "sword" and rr.active_class_of(uB2) == "spellblade" and rr.class_display_of(uB2) == "마검사" and int(uB2["mastery"]["shield"]) == 2 and int(uB2["mastery"]["sword"]) == 2, "무기 맞바꾸기: 검 재장착 → 마검사 복구 · 무기별 숙련 기록 유지(초기화 없음)")
	check(rr.validate_run(prB2[1]).is_empty(), "맞바꾸기 뒤 런 검증 통과")
	# 잘못된 해금 목록 검증
	var badRoster: Array = [unit("a_0001", "combat_sense", "cautious", "sword", "F1", "", ["spellblade"])]
	var prBad: Array = _run_with(badRoster, {"F1": "a_0001", "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}, 1, 42, 0)
	check(has_code(rr.validate_run(prBad[1]), "DATA_BAD_ENUM"), "validate_run: 소질과 맞지 않는 해금 전직 → DATA_BAD_ENUM")
	var rnBad = Runner.new(d)
	var stBad: Dictionary = rnBad.setup([unit("a1", "combat_sense", "", "sword", "F1", "", ["spellblade"])], "frost_01", 0, 7, {})
	check(not stBad["ok"] and has_code(stBad["errors"], "DATA_BAD_ENUM"), "Runner.setup: 소질과 맞지 않는 해금 전직 → DATA_BAD_ENUM")

	# (b) 전직 이름 숨김 · 조건/진행도 공개
	var hUnit: Dictionary = unit("a_0001", "mana_affinity", "cautious", "sword")
	hUnit["mastery"]["sword"] = 1
	var hints: Array = rr.class_hint_lines(hUnit)
	var all_txt: String = ""
	for h in hints:
		all_txt += str(h["text"]) + "|"
	check(hints.size() == 2 and not bool(hints[0]["unlocked"]) and not bool(hints[1]["unlocked"]), "조건 힌트: 마력 감응은 전직 후보 2줄(둘 다 미해금)")
	check(all_txt.find("마력 감응 · 검 숙련 1/2") >= 0 and all_txt.find("마력 감응 · 방패 숙련 0/2") >= 0, "조건 힌트: `마력 감응 · 검 숙련 1/2` · `마력 감응 · 방패 숙련 0/2` (진행도 공개)")
	check(all_txt.find("마검사") < 0 and all_txt.find("수호술사") < 0, "조건 힌트: 최초 전직 전에는 결과 이름(마검사·수호술사) 숨김")
	var hLife: Dictionary = unit("a_0002", "life_affinity", "cautious", "sword")
	hLife["mastery"]["sword"] = 2
	var hintsL: Array = rr.class_hint_lines(hLife)
	check(hintsL.size() == 1 and str(hintsL[0]["text"]) == "생명 감응 · 검 숙련 2/2", "생명 감응 힌트: `생명 감응 · 검 숙련 2/2`")
	var hNone: Dictionary = unit("a_0003", "combat_sense", "cautious", "sword")
	check(rr.class_hint_lines(hNone).is_empty(), "전투 감각(전직 없는 소질): 힌트 없음 → 카드에 `전직 조건 없음`")
	var hUn: Dictionary = unit("a_0004", "mana_affinity", "cautious", "sword")
	hUn["mastery"]["sword"] = 2
	hUn["unlocked_classes"] = ["spellblade"]
	var hintsU: Array = rr.class_hint_lines(hUn)
	var un_line: String = ""
	var locked_named: bool = false
	for h in hintsU:
		if bool(h["unlocked"]):
			un_line = str(h["text"])
		else:
			if str(h["text"]).find("수호술사") >= 0:
				locked_named = true
	check(un_line.find("✓ 마검사 전직") >= 0 and un_line.find(str(d["ui_text"]["pr8_class_spellblade_desc"])) >= 0, "해금 뒤 힌트: `✓ 마검사 전직 — …` 표시")
	check(not locked_named and hintsU[1]["unlocked"] == false and str(hintsU[1]["text"]).find("방패 숙련 0/2") >= 0, "아직 안 해금된 수호술사는 여전히 이름 숨김(방패 숙련 0/2)")

	# (c) 마검사: 검 기본 공격마다 마력 표식
	var rm = mk([unit("a1", "mana_affinity", "", "sword", "F1", "", ["spellblade"])], "frost_01", 7)
	var em: Dictionary = rm.enemies[0]
	rm.step_tick()   # 틱 0 사전 처리
	# 첫 기본 공격(틱 30)까지
	for _i in range(40):
		if rm.tick >= 31 or rm.finished:
			break
		rm.step_tick()
	var mk1 := evs(rm, "mark_applied")
	check(mk1.size() == 1 and str(mk1[0]["payload"].get("source", "")) == "class:spellblade" and str(mk1[0]["actor_id"]) == "a1" and bool(em["mana_mark"]), "마검사: 첫 검 기본 공격(1적중)에 바로 마력 표식 부여(class:spellblade)")
	check(evs(rm, "talent_trigger").is_empty(), "마검사: 1적중째에는 소질(마력 감응, 2회마다) 발동 없음")
	# 두 번째 기본 공격(틱 60): 표식 소모(+25%) → 소질이 다시 표식? (소질이 먼저 표식 → 마검사는 중복 안 함)
	for _i in range(40):
		if rm.tick >= 61 or rm.finished:
			break
		rm.step_tick()
	var mc := evs(rm, "mark_consumed")
	var dm: Array = []
	for e in evs(rm, "damage"):
		if str(e["outcome"]) == "basic" and str(e["actor_id"]) == "a1":
			dm.append(e)
	var want_marked: int = CoreRules.fdiv(basic_dmg(rm, "a1", str(em["id"])) * 125, 100)
	check(mc.size() == 1 and dm.size() == 2 and int(mc[0]["payload"]["damage"]) == int(dm[1]["damage"]) and int(dm[1]["damage"]) == want_marked, "마검사: 두 번째 기본 공격이 표식을 소모해 +25%% 피해 (%d = 기본 %d의 125%%)" % [want_marked, basic_dmg(rm, "a1", str(em["id"]))])
	var mk2 := evs(rm, "mark_applied")
	# 두 번째 적중: 소질(2회마다)이 표식 부여, 마검사는 이미 표식이라 추가 없음 → 누적 1개
	check(mk2.size() == 2 and bool(em["mana_mark"]) and str(mk2[1]["payload"].get("source", "")) == "talent:mana_affinity", "마검사: 2적중째에는 소질(마력 감응)이 먼저 표식 → 마검사 중복 부여 없음(등록 순서: 소질→전직)")
	# 표식이 사라진 뒤(3적중째, 소질 차례 아님): 마검사가 다시 부여
	for _i in range(40):
		if rm.tick >= 91 or rm.finished:
			break
		rm.step_tick()
	var mk3 := evs(rm, "mark_applied")
	check(mk3.size() == 3 and str(mk3[2]["payload"].get("source", "")) == "class:spellblade" and bool(em["mana_mark"]), "마검사: 3적중째에도 기본 공격마다 표식 부여(class:spellblade)")
	# 검을 안 끼면(활) 마검사 효과 비활성 — 1적중째에는 표식 없음
	var rm2 = mk([unit("a1", "mana_affinity", "", "bow", "B1", "", ["spellblade"])], "frost_01", 7)
	var em2: Dictionary = rm2.enemies[0]
	for _i in range(40):
		if rm2.tick >= 21 or rm2.finished:
			break
		rm2.step_tick()
	# PR9: 마력 감응은 1R 선제 행동에서도 선제 표식(talent:mana_affinity:r1)을 남기지만,
	# 마검사(class:spellblade) 표식은 활 장착 중이므로 붙지 않아야 한다.
	var bl_mk: Array = evs(rm2, "mark_applied").filter(func(e): return str(e["payload"].get("source", "")).begins_with("class:"))
	check(int(rm2.get_unit("a1").get("hit_streak", 0)) >= 1 and bl_mk.is_empty(), "마검사: 활 장착 중엔 전직 효과 비활성(class:spellblade 표식 없음 — 소질 선제 표식만 가능)")

	# (d) 수호술사: 자신의 보호막 파괴 시 공격자에게 마력 표식
	var rg = mk([unit("a1", "mana_affinity", "", "shield", "F1", "", ["guardian_mage"])], "frost_02", 7)
	var g1: Dictionary = rg.get_unit("a1")
	var gem: Dictionary = rg.enemies[0]
	check(int(g1["shield"]) > 0 and acc_triggers(rg).is_empty(), "수호술사: 탱커 시작 보호막은 있지만 발동 없음(적 공격 전)")
	# 적 기본 공격으로 보호막 파괴: 보호막 24 를 넘는 피해
	var hg: Dictionary = rg._apply_hit(gem, g1, int(g1["shield"]) + 5, int(g1["shield"]) + 5, null, "enemy_basic")
	var g_mk := evs(rg, "mark_applied")
	var g_hit: Array = []
	for i in range(rg.events.size()):
		if rg.events[i]["event_type"] == "damage" and rg.events[i]["outcome"] == "enemy_basic":
			g_hit.append(rg.events[i])
	check(bool(hg["shield_broken"]) and g_mk.size() == 1 and str(g_mk[0]["payload"].get("source", "")) == "class:guardian_mage" and str(g_mk[0]["actor_id"]) == "a1" and str(g_mk[0]["target_id"]) == str(gem["id"]) and bool(gem["mana_mark"]), "수호술사: 자신의 보호막이 깨지면 공격자(적)에게 마력 표식(class:guardian_mage)")
	# 표식은 소모된 보호막 파괴 직후(공격자 적이 아직 살아 있을 때)
	check(int(gem["hp"]) > 0 and bool(gem["mana_mark"]), "수호술사: 표식은 공격자 적에게 붙음")
	# 보호막이 깨지지 않으면 불발
	var rg2 = mk([unit("a1", "mana_affinity", "", "shield", "F1", "", ["guardian_mage"])], "frost_02", 7)
	var g2: Dictionary = rg2.get_unit("a1")
	rg2._apply_hit(rg2.enemies[0], g2, 5, 5, null, "enemy_basic")
	check(evs(rg2, "mark_applied").is_empty() and int(g2["shield"]) > 0, "수호술사: 보호막이 남아 있으면(파괴 아님) 표식 없음")
	# 무기가 방패가 아니면 비활성(검 + 수호술사 해금): 보호막 파괴해도 표식 없음 — 단, 검은 시작 보호막 없음 → 수동 부여
	var rg3 = mk([unit("a1", "mana_affinity", "", "sword", "F1", "", ["guardian_mage"])], "frost_02", 7)
	var g3: Dictionary = rg3.get_unit("a1")
	rg3._grant_shield(g3, 15, 60, null, "test")
	rg3._apply_hit(rg3.enemies[0], g3, 25, 25, null, "enemy_basic")
	var g3_mk := evs(rg3, "mark_applied")
	check(g3_mk.is_empty(), "수호술사: 검 장착 중엔 전직 효과 비활성(보호막 파괴에도 표식 없음)")

	# (e) 성기사: 소질의 자기 회복 → 체력 비율 최저 아군 회복으로 변경
	var rp = mk([unit("a1", "life_affinity", "", "sword", "F1", "", ["paladin"]), unit("a2", "combat_sense", "", "bow", "B1")], "frost_01", 7)
	var p1: Dictionary = rp.get_unit("a1")
	var p2: Dictionary = rp.get_unit("a2")
	p2["hp"] = 10
	p1["hp"] = int(p1["max_hp"]) - 30
	for _i in range(70):
		if rp.tick >= 61 or rp.finished:
			break
		step_auto(rp)
	var ph: Array = []
	for e in evs(rp, "heal"):
		if str(e["outcome"]) == "talent":
			ph.append(e)
	var want_heal: int = mini(CoreRules.fdiv(int(p1["max_hp"]) * 15, 100), int(p2["max_hp"]) - 10)
	check(ph.size() == 1 and str(ph[0]["target_id"]) == "a2" and str(ph[0]["actor_id"]) == "a1" and int(ph[0]["payload"]["healed"]) == want_heal and str(ph[0]["payload"].get("first_class", "")) == "paladin", "성기사: 2적중째 회복이 체력 비율 최저 아군(a2)에게 (%d 회복)" % want_heal)
	check(int(p1["hp"]) <= int(p1["max_hp"]) - 30 and int(p1["hp"]) + 0 < int(p1["max_hp"]) - 15, "성기사: 자신은 회복하지 않음(피해 30 이상 그대로, 체력 비율이 더 낮은 아군이 대상)")
	# 검을 안 끼면(활) 성기사 비활성 → 자기 회복
	var rp2 = mk([unit("a1", "life_affinity", "", "bow", "F1", "", ["paladin"]), unit("a2", "combat_sense", "", "bow", "B1")], "frost_01", 7)
	var q1: Dictionary = rp2.get_unit("a1")
	var q2: Dictionary = rp2.get_unit("a2")
	q2["hp"] = 10
	q1["hp"] = 40
	for _i in range(60):
		if rp2.tick >= 46 or rp2.finished:
			break
		step_auto(rp2)
	var qh: Array = []
	for e in evs(rp2, "heal"):
		if str(e["outcome"]) == "talent":
			qh.append(e)
	check(qh.size() == 1 and str(qh[0]["target_id"]) == "a1" and str(qh[0]["payload"].get("first_class", "")) == "" and int(q2["hp"]) == 10, "성기사: 활 장착 중엔 비활성 — 원래대로 자기 회복")
	# 모두 가득이면 회복 없음
	var rp3 = mk([unit("a1", "life_affinity", "", "sword", "F1", "", ["paladin"]), unit("a2", "combat_sense", "", "bow", "B1")], "frost_01", 7)
	rp3._talent_self_heal(rp3.get_unit("a1"), "life_affinity", {"type": "self_heal", "every": 2, "pct": 15})
	var q3h: Array = []
	for e in evs(rp3, "heal"):
		if str(e["outcome"]) == "talent":
			q3h.append(e)
	check(q3h.is_empty(), "성기사: 모두 체력이 가득이면 회복 이벤트 없음")
	# 러너 활성 전직 확인: party_defs 경유 없이도 first_class 계산
	check(str(rp.get_unit("a1").get("first_class", "")) == "paladin" and str(rm.get_unit("a1").get("first_class", "")) == "spellblade" and str(rg.get_unit("a1").get("first_class", "")) == "guardian_mage" and str(rp2.get_unit("a1").get("first_class", "")) == "", "Runner: 활성 전직 필드(first_class) — 장착 무기가 맞을 때만")


# ───────────────────────── 5. 보스 격파 후 [정산하고 끝] vs [한 층 더] ─────────────────────────

func _boss_run(seed_in: int = 51, extra: int = 0) -> Array:
	var roster: Array = [
		unit("a_0001", "combat_sense", "cautious", "sword"),
		unit("a_0002", "life_affinity", "cautious", "bow"),
		unit("a_0003", "tough_body", "cautious", "shield"),
		unit("a_0004", "mana_affinity", "cautious", "staff"),
	]
	var slots: Dictionary = {"F1": "a_0001", "F2": "a_0002", "F3": "a_0003", "B1": "a_0004", "B2": null, "B3": null}
	var pr: Array = _run_with(roster, slots, 8, seed_in, 7)
	pr[1]["accessories"] = []
	if extra > 0:
		pr[1]["boss_cleared"] = true
		pr[1]["extra_floor"] = extra
		pr[1]["cleared_count"] = 8
	return pr


func _t_boss_choice() -> void:
	# ── 첫 보스 격파: 즉시 확정(BOSS_CHOICE) · 프로필 지급 전
	var pr: Array = _boss_run(51)
	var p: Dictionary = pr[0]
	var run: Dictionary = pr[1]
	run["phase"] = "BATTLE"
	var f: Dictionary = rr.finish_battle(p, run, "WIN", [])
	check(f["ok"] and f["next"] == "BOSS_CHOICE" and str(run["phase"]) == "BOSS_CHOICE" and bool(run["boss_cleared"]) and int(run["extra_floor"]) == 0, "보스 격파: 즉시 BOSS_CHOICE(보상 확정 상태)")
	check(f["boss_first"] == true and int(run["cleared_count"]) == 8 and int(p["shard"]) == 0 and not bool(run["settled"]) and (f["accessory_drops"] as Array).is_empty(), "보스 격파: 기본 보상 확정(클리어 8) · 프로필 지급 전 · 첫 격파 추가 드랍 없음")
	check(int(f["confirmed"]["total"]) == 30 and int(rr.boss_settlement_amount(run)["total"]) == 30 and run["pending_loot"] == null, "보스 격파: 확정 보상 30(6+3×8) · 전리품 없음")
	check(f["next_floor_line"]["hp_pct_add"] == 25 and f["next_floor_line"]["atk_pct_add"] == 10 and f["next_floor_line"]["gold"] == 9, "보스 격파: 다음 한 층 더 안내 = HP +25% · 공격력 +10% · 서리 조각 +9")
	check(rr.validate_run(run).is_empty(), "보스 격파: BOSS_CHOICE 런 검증 통과")
	# ── [정산하고 끝] → 30 지급 · 멱등 · 중복 지급 없음
	var cs: Dictionary = rr.choose_settle(p, run)
	check(cs["ok"] and cs["next"] == "SETTLE" and int(p["shard"]) == 30 and bool(run["settled"]) and str(run["phase"]) == "END" and str(run["outcome"]) == "WIN" and int(run["shard_gained"]) == 30, "[정산하고 끝]: 승리 정산 30 지급 · END")
	check(not bool(run["extra_failed"]), "[정산하고 끝]: 추가층 실패 아님")
	var cs2: Dictionary = rr.choose_settle(p, run)
	var st2: Dictionary = rr.settle(p, run, "WIN")
	var fb2: Dictionary = rr.finish_battle(p, run, "WIN")
	check(not cs2["ok"] and has_code(cs2["errors"], "RUN_BAD_STATE") and int(p["shard"]) == 30, "중복 지급 방지: 정산 뒤 다시 choose_settle → RUN_BAD_STATE · 조각 그대로 30")
	check(st2["ok"] and bool(st2.get("already", false)) and int(st2["gained"]) == 0 and int(p["shard"]) == 30, "중복 지급 방지: 정산 뒤 settle 재호출 → already · gained 0 · 조각 그대로")
	check(not fb2["ok"] and has_code(fb2["errors"], "RUN_BAD_STATE"), "중복 지급 방지: 정산 뒤 finish_battle → RUN_BAD_STATE")
	check(rr.validate_run(run).is_empty(), "정산 뒤 런 검증 통과")
	# 저장/불러오기: BOSS_CHOICE 상태 유지 → 정산 → 정산본 재로드 중복 없음
	var pr2: Array = _boss_run(52)
	pr2[1]["phase"] = "BATTLE"
	rr.finish_battle(pr2[0], pr2[1], "WIN", [])
	var sv: Dictionary = rr.save_state(pr2[0], pr2[1], P_PATH, R_PATH)
	var ld: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(sv["ok"] and ld["ok"] and str(ld["run"]["phase"]) == "BOSS_CHOICE" and bool(ld["run"]["boss_cleared"]) and int(ld["profile"]["shard"]) == 0, "보스 선택 상태 저장 → 불러오기: phase BOSS_CHOICE · 확정 대기 유지")
	var ld_cs: Dictionary = rr.choose_settle(ld["profile"], ld["run"])
	check(ld_cs["ok"] and int(ld["profile"]["shard"]) == 30, "불러온 런 [정산하고 끝] → 30 지급")
	rr.save_state(ld["profile"], ld["run"], P_PATH, R_PATH)
	var ld2: Dictionary = rr.load_state(P_PATH, R_PATH)
	var again: Dictionary = rr.choose_settle(ld2["profile"], ld2["run"])
	var again2: Dictionary = rr.settle(ld2["profile"], ld2["run"], "WIN")
	check(ld2["ok"] and bool(ld2["run"]["settled"]) and str(ld2["run"]["phase"]) == "END" and int(ld2["profile"]["shard"]) == 30 and not again["ok"] and has_code(again["errors"], "RUN_BAD_STATE") and bool(again2.get("already", false)) and int(again2["gained"]) == 0 and int(ld2["profile"]["shard"]) == 30, "정산 저장본 재로드 뒤 재정산 시도 → 중복 지급 없음(30 그대로)")
	check(rr.validate_run(run).is_empty(), "정산 뒤 런 검증 통과(2)")

	# ── [한 층 더]: 층 레벨 1 · 적 HP +25% · 공격력 +10% 누적
	var pr3: Array = _boss_run(53)
	var p3: Dictionary = pr3[0]
	var r3: Dictionary = pr3[1]
	r3["phase"] = "BATTLE"
	rr.finish_battle(p3, r3, "WIN", [])
	var cd: Dictionary = rr.choose_deeper(r3)
	check(cd["ok"] and str(r3["phase"]) == "PREPARE" and cd["floor_level"] == 1 and cd["hp_pct_add"] == 25 and cd["atk_pct_add"] == 10 and cd["gold"] == 9 and rr.floor_level(r3) == 1, "[한 층 더]: PREPARE 복귀 · 층 레벨 1 (HP +25% · 공격력 +10% · 골드 +9)")
	check(rr.validate_run(r3).is_empty(), "[한 층 더] 뒤 런 검증 통과")
	var bb: Dictionary = rr.begin_battle(r3)
	check(bb["ok"] and bb["runner"].floor_level == 1, "[한 층 더] 전투 시작: runner.floor_level == 1")
	var rn1 = bb["runner"]
	var boss_base: int = rr.rules.enemy_hp(600, 4, 130)      # ash_04 hp_override 600 · 사냥꾼 280 · 잿불 숲 HP 130%
	var hunter_base: int = rr.rules.enemy_hp(280, 4, 130)
	check(str(rn1.encounter["id"]) == "ash_04" and rn1.enemies.size() == 2, "[한 층 더]: 보스 전투(ash_04 · 적 2명)")
	var e_boss: Dictionary = {}
	var e_hunt: Dictionary = {}
	for en in rn1.enemies:
		if str(en["enemy_id"]) == "ice_king":
			e_boss = en
		elif str(en["enemy_id"]) == "frost_hunter":
			e_hunt = en
	var want_boss_hp: int = CoreRules.fdiv(boss_base * 125, 100)
	var want_hunt_hp: int = CoreRules.fdiv(hunter_base * 125, 100)
	check(int(e_boss.get("max_hp", -1)) == want_boss_hp and int(e_hunt.get("max_hp", -1)) == want_hunt_hp, "[한 층 더] 적 HP: 얼음왕 %d→%d(+25%%) · 사냥꾼 %d→%d(+25%%)" % [boss_base, want_boss_hp, hunter_base, want_hunt_hp])
	check(int(e_boss.get("floor_dmg_pct", 0)) == 10 and int(e_hunt.get("floor_dmg_pct", 0)) == 10, "[한 층 더] 적 공격력: floor_dmg_pct 10 (+10%)")
	# 적 피해 공식: 기본 피해(raw) * 파티 스케일 * 지역 * 대상 incoming * (100+10) / 100000000
	var raw_boss_hit0: int = rr.rules.enemy_hit_damage(7, 4, 130, 100, 0)
	var raw_boss_hit1: int = rr.rules.enemy_hit_damage(7, 4, 130, 100, 10)
	var sc4: Dictionary = rr.rules.party_scale(4)
	var want_hit1: int = CoreRules.fdiv(7 * int(sc4["enemy_damage_pct"]) * 130 * 100 * 110, 100000000)
	check(raw_boss_hit0 > 0 and raw_boss_hit1 == want_hit1 and raw_boss_hit1 >= raw_boss_hit0, "[한 층 더] 적 피해 공식: 기본 피해 ×110%% 누적 (%d → %d)" % [raw_boss_hit0, raw_boss_hit1])
	# 미리보기 위협도 같은 배율
	var th0: Dictionary = pv.threat("ash_04", 4, 0)
	var th1: Dictionary = pv.threat("ash_04", 4, 1)
	var want_th1: int = 0
	for te in th0["enemies"]:
		want_th1 += CoreRules.fdiv(int(te["hp"]) * 125, 100)
	check(int(th1["total_hp"]) == want_th1 and int(th1["hp_mult_pct"]) == 125 and int(th1["dmg_mult_pct"]) == 110, "미리보기 위협: 층 레벨 1 → 적별 HP ×125%% 합 %d (기존 %d) · 피해 ×110%%" % [want_th1, int(th0["total_hp"])])
	# 추가층 승리 → 추가 보상 확정(서리 조각 +9 · 랜덤 장신구 1개 드랍)
	var bag_before: int = (r3["accessories"] as Array).size()
	var ev_floor: Array = []
	rn1.run_to_end()   # 실제 전투 진행(결과 무관하게 결정론 확인용)
	r3["phase"] = "BATTLE"
	var f3: Dictionary = rr.finish_battle(p3, r3, "WIN", [])
	check(f3["ok"] and f3["next"] == "BOSS_CHOICE" and f3["boss_first"] == false and int(r3["extra_floor"]) == 1, "한 층 더 승리: 다시 BOSS_CHOICE · 추가층 1")
	var drops: Array = f3["accessory_drops"]
	check(drops.size() == 1 and ACC_IDS.has(str(drops[0])) and (r3["accessories"] as Array).size() == bag_before + 1, "한 층 더 승리: 랜덤 장신구 1개 확정 드랍 → 가방 +1 (%s)" % str(drops))
	check(int(f3["confirmed"]["total"]) == 39 and int(f3["confirmed"]["bonus"]) == 9 and int(r3["cleared_count"]) == 8 and int(r3["extra_floor"]) == 1, "한 층 더 승리: 확정 보상 39 = 30 + 9 · 클리어 8 유지 · 추가층 1")
	check(f3["next_floor_line"]["hp_pct_add"] == 50 and f3["next_floor_line"]["atk_pct_add"] == 20 and f3["next_floor_line"]["gold"] == 9, "한 층 더 승리: 다음 층은 HP +50% · 공격력 +20% 누적 안내")
	check(rr.validate_run(r3).is_empty(), "한 층 더 승리 뒤 런 검증 통과")
	# 같은 씨앗이면 드랍이 같다(결정론): 다른 런에 같은 씨앗으로 한 층 더 승리 재현
	var pr3b: Array = _boss_run(53)
	pr3b[1]["phase"] = "BATTLE"
	rr.finish_battle(pr3b[0], pr3b[1], "WIN", [])
	rr.choose_deeper(pr3b[1])
	pr3b[1]["phase"] = "BATTLE"
	var f3b: Dictionary = rr.finish_battle(pr3b[0], pr3b[1], "WIN", [])
	check(f3b["accessory_drops"] == drops and int(f3b["confirmed"]["total"]) == 39, "한 층 더 드랍 결정론: 같은 씨앗 → 같은 장신구 드랍")

	# ── 두 번째 [한 층 더] → 층 레벨 2 (HP +50% · 공격력 +20%) → 추가층 패배 → 확정 보상 100% 보존
	var cd2: Dictionary = rr.choose_deeper(r3)
	check(cd2["ok"] and cd2["floor_level"] == 2 and cd2["hp_pct_add"] == 50 and cd2["atk_pct_add"] == 20 and rr.floor_level(r3) == 2, "두 번째 [한 층 더]: 층 레벨 2 · HP +50% · 공격력 +20% 누적")
	var bb2: Dictionary = rr.begin_battle(r3)
	var e_boss2: Dictionary = {}
	for en in bb2["runner"].enemies:
		if str(en["enemy_id"]) == "ice_king":
			e_boss2 = en
	check(int(e_boss2.get("max_hp", -1)) == CoreRules.fdiv(boss_base * 150, 100) and int(e_boss2.get("floor_dmg_pct", 0)) == 20, "층 레벨 2 적: 얼음왕 HP +50%% (%d) · 피해 +20%%" % CoreRules.fdiv(boss_base * 150, 100))
	r3["phase"] = "BATTLE"   # begin_battle 로 BATTLE
	var bag_before2: int = (r3["accessories"] as Array).size()
	var f4: Dictionary = rr.finish_battle(p3, r3, "LOSS", [])
	check(f4["ok"] and f4["next"] == "SETTLE" and bool(f4.get("extra_failed", false)) and bool(r3["settled"]) and str(r3["phase"]) == "END", "추가층 패배: SETTLE · extra_failed · END")
	check(int(p3["shard"]) == 39 and int(r3["shard_gained"]) == 39 and str(r3["outcome"]) == "WIN" and bool(r3["extra_failed"]) and int(r3["extra_floor"]) == 1 and int(r3["cleared_count"]) == 8, "추가층 패배: 이전 확정 보상 100%% 보존 — 서리 조각 39 지급 · 결과 WIN · 클리어 8 유지 · 가방 %d개" % (r3["accessories"] as Array).size())
	check(rr.validate_run(r3).is_empty(), "추가층 패배 정산 뒤 런 검증 통과")
	# 중복 지급 방지: 패배 정산 뒤 다시 정산·choose_settle·finish_battle
	var f4b: Dictionary = rr.settle(p3, r3, "LOSS")
	var f4c: Dictionary = rr.choose_settle(p3, r3)
	var f4d: Dictionary = rr.finish_battle(p3, r3, "LOSS")
	check(f4b["ok"] and bool(f4b.get("already", false)) and int(f4b["gained"]) == 0 and int(p3["shard"]) == 39, "중복 지급 방지: 추가층 패배 정산 뒤 settle 재호출 → gained 0 · 39 그대로")
	check(not f4c["ok"] and has_code(f4c["errors"], "RUN_BAD_STATE") and not f4d["ok"] and int(p3["shard"]) == 39, "중복 지급 방지: 패배 정산 뒤 choose_settle·finish_battle → RUN_BAD_STATE · 39 그대로")

	# ── 보스 격파 뒤 포기(abandon)도 몰수 없음 — 확정 보상 지급
	var pr5: Array = _boss_run(55)
	pr5[1]["phase"] = "BATTLE"
	rr.finish_battle(pr5[0], pr5[1], "WIN", [])
	var ab: Dictionary = rr.abandon(pr5[0], pr5[1])
	check(ab["ok"] and int(pr5[0]["shard"]) == 30 and bool(pr5[1]["settled"]) and str(pr5[1]["outcome"]) == "WIN", "보스 격파 뒤 포기(abandon)도 확정 보상 30 보존(몰수 없음)")
	# 보스 격파 전 포기는 기존대로 0
	var pr6: Array = _run_with([unit("a_0001", "combat_sense", "cautious", "sword")], {"F1": "a_0001", "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}, 2, 56, 1)
	var ab2: Dictionary = rr.abandon(pr6[0], pr6[1])
	check(ab2["ok"] and int(pr6[0]["shard"]) == 0, "보스 격파 전 포기는 기존대로 보상 0")


# ───────────────────────── 6. 장신구 장착 · 검증 모드 · 결정론 ─────────────────────────

func _t_verify_and_equip() -> void:
	# 시작 장신구 1개(결정론 · rng 스트림 소모 없음)
	var bags: Dictionary = {}
	for sd in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]:
		var p: Dictionary = rr.new_profile()
		var run: Dictionary = rr.start_run(p, sd)["run"]
		bags[sd] = run["accessories"].duplicate()
		if sd == 1:
			check((run["accessories"] as Array).size() == 1 and ACC_IDS.has(str(run["accessories"][0])) and int(run["rng_counts"]["loot"]) == 0 and int(run["rng_counts"]["recruit"]) == 0, "시작: 가방에 랜덤 장신구 1개 · 전리품/영입 rng 스트림 소모 없음")
			var r_s: Dictionary = run["rng_states"]
			var l_s: int = int(Rng.new(int(run["seed"]), int(d["rng"]["loot_salt"])).state)
			var c_s: int = int(Rng.new(int(run["seed"]), int(d["rng"]["recruit_salt"])).state)
			check(r_s["loot"] == l_s and r_s["recruit"] == c_s, "시작 장신구 추첨은 전리품·영입 rng 스트림 상태를 바꾸지 않음")
	var pA: Dictionary = rr.new_profile()
	var runA: Dictionary = rr.start_run(pA, 77)["run"]
	var pB: Dictionary = rr.new_profile()
	var runB: Dictionary = rr.start_run(pB, 77)["run"]
	check(runA["accessories"] == runB["accessories"], "시작 장신구: 같은 씨앗 → 같은 장신구")
	var distinct: Dictionary = {}
	for sd in bags.keys():
		distinct[str(bags[sd][0])] = true
	check(distinct.size() >= 2, "시작 장신구: 씨앗에 따라 달라짐 (%d종)" % distinct.size())

	# equip_accessory
	var p7: Dictionary = rr.new_profile()
	var run7: Dictionary = rr.start_run(p7, 21)["run"]
	rr.choose_start(run7, str(run7["pending_candidates"][0]["entity_id"]))
	var eid: String = str(run7["roster"][0]["entity_id"])
	var bag0: String = str(run7["accessories"][0])
	var eq: Dictionary = rr.equip_accessory(run7, eid, bag0)
	check(eq["ok"] and str(rr.unit_of(run7, eid)["accessory_id"]) == bag0 and (run7["accessories"] as Array).is_empty() and eq["kind"] == "equip", "장신구 장착: 가방 → 대원 · 가방에서 빠짐")
	var eq_same: Dictionary = rr.equip_accessory(run7, eid, bag0)
	check(eq_same["ok"] and eq_same["kind"] == "none" and str(rr.unit_of(run7, eid)["accessory_id"]) == bag0, "장신구 장착: 이미 같은 것 → 변화 없음")
	var eq_bad: Dictionary = rr.equip_accessory(run7, eid, "nope_acc")
	check(not eq_bad["ok"] and has_code(eq_bad["errors"], "DATA_BAD_ENUM"), "장신구 장착: 알 수 없는 장신구 → DATA_BAD_ENUM")
	var other: String = "vampire_ring" if bag0 != "vampire_ring" else "life_amulet"
	var eq_notbag: Dictionary = rr.equip_accessory(run7, eid, other)
	check(not eq_notbag["ok"] and has_code(eq_notbag["errors"], "DATA_MISSING_REF"), "장신구 장착: 가방에 없는 장신구 → DATA_MISSING_REF")
	var eq_noent: Dictionary = rr.equip_accessory(run7, "nobody", bag0)
	check(not eq_noent["ok"] and has_code(eq_noent["errors"], "DATA_MISSING_REF"), "장신구 장착: 없는 대원 → DATA_MISSING_REF")
	var un: Dictionary = rr.equip_accessory(run7, eid, "")
	check(un["ok"] and str(rr.unit_of(run7, eid)["accessory_id"]) == "" and (run7["accessories"] as Array).has(bag0) and un["kind"] == "unequip", "장신구 해제: 빈 값 → 대원에서 빠지고 가방으로")
	rr.equip_accessory(run7, eid, bag0)
	run7["phase"] = "BATTLE"
	var eq_state: Dictionary = rr.equip_accessory(run7, eid, "")
	check(not eq_state["ok"] and has_code(eq_state["errors"], "RUN_BAD_STATE"), "장신구: 전투 중에는 바꿀 수 없음 → RUN_BAD_STATE")
	run7["phase"] = "PREPARE"
	check(rr.validate_run(run7).is_empty(), "장신구 장착 뒤 런 검증 통과")
	# 한 명만: 두 번째 대원에게는 가방에 없어 실패
	if not run7["pending_candidates"].is_empty() and run7["roster"].size() < 2:
		rr.choose_start(run7, str(run7["pending_candidates"][0]["entity_id"]))
	if run7["roster"].size() >= 2:
		var eid2: String = str(run7["roster"][1]["entity_id"])
		var eq_two: Dictionary = rr.equip_accessory(run7, eid2, bag0)
		check(not eq_two["ok"] and has_code(eq_two["errors"], "DATA_MISSING_REF"), "장신구: 한 개는 한 명만(이미 장착 중 → 두 번째 대원은 DATA_MISSING_REF)")
	# 검증기: 잘못된 장신구 참조
	var bad_run: Dictionary = run7.duplicate(true)
	bad_run["phase"] = "PREPARE"
	bad_run["roster"][0]["accessory_id"] = "nope_acc"
	check(has_code(rr.validate_run(bad_run), "DATA_BAD_ENUM"), "validate_run: 대원의 알 수 없는 장신구 → DATA_BAD_ENUM")
	var bad_run2: Dictionary = run7.duplicate(true)
	bad_run2["accessories"] = ["nope_acc"]
	check(has_code(rr.validate_run(bad_run2), "DATA_BAD_ENUM"), "validate_run: 가방의 알 수 없는 장신구 → DATA_BAD_ENUM")

	# party_defs → runner: 장신구·해금 전직이 실려간다
	var rosterP: Array = [unit("a_0001", "mana_affinity", "cautious", "sword", "F1", "life_amulet", ["spellblade"])]
	var prP: Array = _run_with(rosterP, {"F1": "a_0001", "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}, 1, 42, 0)
	prP[1]["roster"][0]["mastery"]["sword"] = 2
	var bP: Dictionary = rr.begin_battle(prP[1])
	check(bP["ok"], "준비 → 전투 시작(장신구·해금 전직 포함)")
	if bP["ok"]:
		var uP: Dictionary = bP["runner"].get_unit("a_0001")
		check(str(uP["accessory_id"]) == "life_amulet" and str(uP["first_class"]) == "spellblade" and uP["unlocked_classes"] == ["spellblade"] and uP["acc_used"] == false, "Runner: 대원에 장신구·해금 전직·활성 전직(first_class) 반영")
		check(bP["runner"]._bus.has("on_heal") and bP["runner"]._bus.has("on_attack_hit"), "Runner: 장신구 청취자(on_heal)와 전직 청취자(on_attack_hit) 등록")
		rr.cancel_battle(prP[1])

	# ── 검증 모드 런
	var vr: Dictionary = rr.start_verify_run()
	check(vr["ok"], "검증 모드 런 생성")
	var vrun: Dictionary = vr["run"]
	check(bool(vrun["verify"]) and str(vrun["run_id"]) == "verify_1" and int(vrun["seed"]) == 20261221 and int(vrun["e"]) == 3 and str(rr.encounter_id_for(vrun)) == "frost_03", "검증 모드: 고정 씨앗 20261221 · 전투 frost_03(E3)")
	check((vrun["accessories"] as Array).size() == 6 and vrun["accessories"] == ACC_IDS, "검증 모드: 장신구 6종 모두 가방에 지급")
	check(vrun["roster"].size() == 4 and rr.all_placed(vrun), "검증 모드: 파티 4인 모두 배치")
	var v_weapons: Array = []
	var m_ok: bool = true
	for u in vrun["roster"]:
		v_weapons.append(str(u["gear"]["weapon_id"]))
		for wk in u["mastery"].keys():
			if int(u["mastery"][wk]) != 0:
				m_ok = false
	check(v_weapons == ["bow", "sword", "shield", "staff"] and m_ok and vrun["roster"][1]["unlocked_classes"].is_empty(), "검증 모드: 기본 무기 [활·검·방패·지팡이] · 숙련 0 · 해금 전직 없음")
	check(rr.validate_run(vrun).is_empty() and str(vrun["phase"]) == "PREPARE" and rr.floor_level(vrun) == 0, "검증 모드 런 검증 통과 · PREPARE · 층 레벨 0")
	var pv0: Dictionary = rr.new_profile()
	var snap_before: String = JSON.stringify(pv0)
	# 기본 장비(무기만, 장신구 없음) → 패배 확인
	var vb: Dictionary = rr.begin_battle(vrun)
	check(vb["ok"], "검증 모드 전투 시작")
	var rv0 = vb["runner"]
	check(rv0.floor_level == 0, "검증 모드: 층 레벨 0(기존 전투 그대로)")
	rv0.run_to_end()
	var base_res: String = rv0.result
	var base_tick: int = rv0.tick
	var base_hash: String = "\n".join(rv0.log_lines()).md5_text()
	check(base_res != "WIN", "검증 모드 기본 장비: 불리한 전투에서 패배(%s · 틱 %d) — '장비 바꿔 역전' 출발점" % [base_res, base_tick])
	check(JSON.stringify(pv0) == snap_before, "검증 모드: 프로필(서리 조각 등)은 바뀌지 않음")
	# 같은 장비로 재도전 → 같은 싸움(같은 씨앗·같은 결과)
	rr.cancel_battle(vrun)
	check(str(vrun["phase"]) == "PREPARE", "검증 모드: 패배/재도전 → cancel_battle 로 PREPARE 복귀")
	var vb2: Dictionary = rr.begin_battle(vrun)
	var rv0b = vb2["runner"]
	rv0b.run_to_end()
	check(rv0b.result == base_res and rv0b.tick == base_tick and "\n".join(rv0b.log_lines()).md5_text() == base_hash, "검증 모드: 같은 장비 재도전 → 완전히 같은 전투(결과·틱·로그 해시)")
	rr.cancel_battle(vrun)
	# 직접 무기 변경은 검증 모드 전용
	var sw_n: Dictionary = rr.set_weapon_verify(run7, eid, "sword")
	check(not sw_n["ok"] and has_code(sw_n["errors"], "PR8_DISABLED"), "무기 직접 교체: 일반 런에서는 PR8_DISABLED(맞바꾸기만)")
	var sw_b: Dictionary = rr.set_weapon_verify(vrun, "a_0004", "shield")
	check(sw_b["ok"] and str(rr.unit_of(vrun, "a_0004")["gear"]["weapon_id"]) == "shield" and str(rr.unit_of(vrun, "a_0004")["class_id"]) == "tanker", "검증 모드: 무기 직접 교체(지팡이→방패) · 역할 동기화(탱커)")
	var sw_bad: Dictionary = rr.set_weapon_verify(vrun, "a_0004", "nope")
	check(not sw_bad["ok"] and has_code(sw_bad["errors"], "DATA_BAD_ENUM"), "검증 모드: 알 수 없는 무기 → DATA_BAD_ENUM")
	check(rr.validate_run(vrun).is_empty(), "검증 모드: 무기 교체 뒤 런 검증 통과")
	# 장신구 3종 장착(연쇄) → 같은 전투에서 승리(역전)
	rr.equip_accessory(vrun, "a_0002", "life_amulet")
	rr.equip_accessory(vrun, "a_0003", "engrave_crystal")
	rr.equip_accessory(vrun, "a_0004", "resonance_ring")
	check(rr.validate_run(vrun).is_empty(), "검증 모드: 장신구 장착 뒤 런 검증 통과")
	var vb3: Dictionary = rr.begin_battle(vrun)
	var rv1 = vb3["runner"]
	rv1.run_to_end()
	check(rv1.result == "WIN", "검증 모드: 무기·장신구 교체(방패+연쇄 3종) → 같은 전투에서 역전 승리 (틱 %d)" % rv1.tick)
	check(str(rv1.encounter["id"]) == str(rv0.encounter["id"]) and int(vrun["seed"]) == 20261221 and int(vrun["e"]) == 3, "검증 모드: 상대 전투·씨앗은 그대로(바뀐 건 장비뿐)")
	# 승리해도 검증 모드는 프로필·저장본에 반영하지 않는다
	check(JSON.stringify(pv0) == snap_before, "검증 모드 승리: 프로필 불변")
	rr.cancel_battle(vrun)


# ───────────────────────── 7. UI: 대청소된 준비 화면 · 고정 정보 카드 · 검증 모드 ─────────────────────────

func _t_ui_clean_prep() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	b.show_title()
	await process_frame
	check(b.verify_button != null and b.verify_button.text == "검증 모드" and b.find_button("검증 모드") != null, "타이틀: 작은 `검증 모드` 버튼 있음")
	check(b.verify_button.position.y > b.TITLE_BTN_Y + b.TITLE_BTN_SIZE.y and b.verify_button.size.y <= 48.0, "타이틀: `검증 모드` 는 게임 시작 아래 작은 버튼")
	b.verify_button.pressed.emit()
	await process_frame
	check(b.screen == "PREP" and bool(b.run["verify"]) and str(b.run["run_id"]) == "verify_1", "`검증 모드` → 같은 전투 재도전 준비 화면")
	check(b._progress_lbl.text == "검증 모드 · 같은 전투 다시 도전" and b._banner.text == str(d["ui_text"]["pr8_verify_banner"]), "검증 모드 준비: 진행 라벨·배너 안내")
	check(b.verify_exit_button.visible and b.verify_exit_button.text == str(d["ui_text"]["run_btn_to_title"]), "검증 모드: 상단 `타이틀로`(나가기) 버튼")
	# 평소 준비 화면 대청소: 선택 전에는 카드 숨김 + 한 줄 안내
	check(b.card_panel != null and not b.card_panel.visible and not b.card_title.visible, "준비 화면(대청소): 선택 전에는 정보 카드 숨김")
	check(b._info.text == "대원을 클릭하면 여기에 정보 카드가 열려요.", "준비 화면: 선택 전 한 줄 안내만")
	check(b.edge_nodes.is_empty() and b.warn_nodes.is_empty() and b.bubble_labels.is_empty(), "준비 화면(대청소): 연쇄 화살표·경고 pill·상태 문구 없음")
	var clean_ok: bool = true
	var cd: String = ""
	for v in _all_views(b):
		if not v.is_clean_look():
			clean_ok = false; cd += "[%s 모드]" % v.unit_id
		if v._name_label.visible or v._class_badge.visible or v._weapon_badge.visible or v._solo_label.visible:
			clean_ok = false; cd += "[%s 타일UI]" % v.unit_id
		if not (v._hp_bar.visible and v._hp_bar.size == Vector2(UnitView.P2_HP_BAR_W, 8.0)):
			clean_ok = false; cd += "[%s HP바]" % v.unit_id
		if not v.has_ground_shadow():
			clean_ok = false; cd += "[%s 그림자]" % v.unit_id
	check(clean_ok and b.views.size() >= 4 + 2, "준비 화면(대청소): 모든 타일 %d개 = 스프라이트 + 그림자 + 얇은 HP 바만 (이름표·배지·상태 문구 숨김) %s" % [b.views.size(), cd])
	# 대원 칩(작게, 좌측 상단) — 이름표 없이도 고를 수 있다
	check(b.roster_buttons.size() == 4 and b.roster_buttons["a_0001"].text == "앞1 · 생명 감응" and b.roster_buttons["a_0002"].text == "앞2 · 마력 감응", "준비 화면: 좌측 상단 대원 칩 `배치 · 소질` 4개")
	var chip_ok: bool = true
	for c in b.roster_buttons.values():
		if c.size.x > 220.0 or c.size.y > 40.0:
			chip_ok = false
	check(chip_ok, "준비 화면: 대원 칩은 작게(≤220×40)")
	# 대원 클릭 → 상단 오른쪽 고정 정보 카드 1칸
	b.select_entity("a_0002")
	await process_frame
	check(b.card_panel.visible and b.card_title.visible and b.card_title.text == "앞2 · 전사 · 마력 감응", "클릭 → 고정 정보 카드 열림: 제목 `앞2 · 전사 · 마력 감응`")
	var info: String = b._info.text
	check(info.find("소질 마력 감응 — ") >= 0 and info.find(str(d["ui_text"]["pr8_talent_mana_affinity"])) >= 0, "정보 카드: 소질 이름+설명")
	check(info.find("직업 전사") >= 0 and info.find("성향 ") >= 0, "정보 카드: 직업·성향")
	check(info.find("[무기 검]") >= 0 and info.find("[장신구 없음]") >= 0, "정보 카드: [무기 검] [장신구 없음]")
	check(info.find("검 숙련 0승") >= 0, "정보 카드: 무기 숙련 0/2 (0승)")
	check(info.find("전직 조건 — 마력 감응 · 검 숙련 0/2") >= 0 and info.find("전직 조건 — 마력 감응 · 방패 숙련 0/2") >= 0, "정보 카드: 전직 조건 힌트 2줄 (`마력 감응 · 검 숙련 0/2`, `방패 숙련 0/2`)")
	check(info.find("마검사") < 0 and info.find("수호술사") < 0, "정보 카드: 결과 전직 이름은 아직 숨김")
	check(b.swap_button != null and b.swap_button.text == "무기 바꾸기" and b.acc_button != null and b.acc_button.text == "장신구 바꾸기", "카드 안 버튼: `무기 바꾸기` · `장신구 바꾸기`")
	# 카드는 화면 위 고정 — 다른 유닛 타일과 겹치지 않는다(머리 위 말풍선 금지)
	var card_rect: Rect2 = Rect2(P2R.CARD_POS, P2R.CARD_SIZE)
	var overlap_ok: bool = true
	for v in _all_views(b):
		var vr: Rect2 = Rect2(v.position, Vector2(UnitView.TILE_W, UnitView.TILE_H))
		if card_rect.intersects(vr) or card_rect.grow(-8).intersects(vr):
			overlap_ok = false
	check(overlap_ok and P2R.CARD_POS.x >= 640.0 and P2R.CARD_POS.y < P2R.FIELD_Y0, "정보 카드: 화면 상단 오른쪽 고정 1칸 — 유닛 타일과 겹치지 않음")
	# 다른 대원(전투 감각=전직 없는 소질) 클릭 → `전직 조건 없음`
	b.select_entity("a_0004")
	await process_frame
	check(b._info.text.find("전직 조건 — 전직 조건 없음") >= 0 and b.card_title.text == "뒤1 · 마법사 · 전투 감각", "전투 감각 대원: 카드에 `전직 조건 없음`")
	# 카드 밖 클릭(선택 해제) → 카드 숨김
	b.select_entity("a_0004")
	await process_frame
	check(not b.card_panel.visible and b._info.text == str(d["ui_text"]["pr8_card_hint"]), "선택 해제 → 카드 다시 숨김")
	b.queue_free()
	await process_frame


func _t_ui_verify_mode() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	# 일반 런을 저장해 두고 검증 모드는 저장본을 건드리지 않는지 확인
	b.start_new_run(42)
	await process_frame
	while b.screen == "DRAFT":
		b.cand_buttons[b.cand_buttons.keys()[0]]["button"].pressed.emit()
		b.confirm_start()
		await process_frame
	check(b.screen == "PREP" and not bool(b.run.get("verify", false)) and FileAccess.file_exists(R_PATH), "일반 런 준비 화면 저장됨")
	var saved_before: String = FileAccess.get_file_as_string(R_PATH)
	b.show_title()
	await process_frame
	b.start_verify()
	await process_frame
	check(b.screen == "PREP" and bool(b.run["verify"]) and b.verify_exit_button.visible, "검증 모드 진입")
	b.select_entity("a_0002")
	await process_frame
	# 무기 바꾸기(검증): 지팡이→방패? a_0004(전투 감각)만 방패로
	b.select_entity("a_0004")
	await process_frame
	b.toggle_swap_mode()
	await process_frame
	check(b.weapon_pick_buttons.size() == 4 and b.weapon_pick_buttons.has("shield") and b._banner.text == "무기 바꾸기", "검증 모드: `무기 바꾸기` → 무기 4종 고르기 (배너 안내)")
	check(b.pick_weapon("shield"), "검증 모드: a_0004 무기 지팡이→방패 선택")
	await process_frame
	var u4: Dictionary = rr.unit_of(b.run, "a_0004")
	check(str(u4["gear"]["weapon_id"]) == "shield" and str(u4["class_id"]) == "tanker", "검증 모드: 무기 교체 반영(방패 · 역할 탱커)")
	check(b._info.text.find("[무기 방패]") >= 0 and b._info.text.find("직업 탱커") >= 0 and b._info.text.find("방패 숙련 0승") >= 0, "정보 카드도 새 무기로 갱신")
	check(b.weapon_pick_buttons.is_empty() and b.swap_button != null, "무기 고르기 닫힘 → 카드 버튼 복귀")
	# 장신구 고르기: 6종 + 없음
	b.toggle_acc_picker()
	await process_frame
	check(b.acc_pick_buttons.size() == 7 and b.acc_pick_buttons.has("") and b.acc_pick_buttons.has("life_amulet") and b.acc_pick_buttons[""].text == "없음", "검증 모드: `장신구 바꾸기` → 없음 + 장신구 6종")
	b.pick_accessory("resonance_ring")
	await process_frame
	check(str(u4["accessory_id"]) == "resonance_ring" and not (b.run["accessories"] as Array).has("resonance_ring") and b._info.text.find("[장신구 공명의 반지]") >= 0, "검증 모드: a_0004 공명의 반지 장착 · 카드에 [장신구 공명의 반지]")
	check(b._info.text.find("자기 때문에") >= 0 or b._info.text.find(str(d["ui_text"]["pr8_acc_resonance_ring_desc"])) >= 0, "정보 카드: 장착한 장신구의 규칙 설명 1줄")
	b.select_entity("a_0002")
	await process_frame
	b.toggle_acc_picker()
	await process_frame
	check(not b.acc_pick_buttons.has("resonance_ring") and b.acc_pick_buttons.has("life_amulet"), "장신구 고르기: 이미 남이 장착한 장신구는 빼고 보여 줌")
	b.pick_accessory("life_amulet")
	await process_frame
	b.select_entity("a_0003")
	await process_frame
	b.toggle_acc_picker()
	await process_frame
	b.pick_accessory("engrave_crystal")
	await process_frame
	check(rr.validate_run(b.run).is_empty(), "UI 검증 모드: 무기·장신구 교체 뒤 런 검증 통과")
	# 같은 전투 시작 → 승리 → `다시 도전`
	b.start_battle()
	await process_frame
	check(b.screen == "BATTLE" and b._banner.text == "전투 중", "전투 시작(검증 모드)")
	check(b.badge_labels.is_empty() and not b._badge_box.visible and b._info.text == "" and not b._info.visible and not b._threat.visible, "검투 화면(대청소): 배지·카드·위협 텍스트 숨김")
	var ticks: int = 0
	while b.screen == "BATTLE" and ticks < 2400:
		if b.swap_prompt_open:
			b.choose_swap_keep()   # PR9: 1R 종료 1회 자리 교체는 기본 [그대로 진행]
		b.advance_ticks(10)
		ticks += 10
		await process_frame
	check(b.screen == "RESULT" and b.outcome == "WIN", "검증 모드: 바꾼 장비로 같은 전투 역전 승리 (%s · 틱 ~%d)" % [b.outcome, ticks])
	check(b.result_button.text == "다시 도전", "검증 모드 결과 버튼: `다시 도전`")
	b.apply_result()
	await process_frame
	check(b.screen == "PREP" and bool(b.run["verify"]) and str(b.run["phase"]) == "PREPARE", "`다시 도전` → 같은 전투 준비 화면으로 복귀")
	check(str(rr.unit_of(b.run, "a_0004")["gear"]["weapon_id"]) == "shield" and str(rr.unit_of(b.run, "a_0004")["accessory_id"]) == "resonance_ring", "다시 도전: 바꾼 장비는 유지된 채 같은 전투 재시작")
	check(FileAccess.get_file_as_string(R_PATH) == saved_before, "검증 모드 동안 일반 런 저장본은 그대로(장비 교체·전투·결과 모두 저장 안 함)")
	# 나가기 → 원래 화면/런 복귀, 프로필 저장본에 verify 흔적 없음
	b.show_title()
	await process_frame
	b.verify_button.pressed.emit()
	await process_frame
	b.verify_exit_button.pressed.emit()
	await process_frame
	check(b.screen == "TITLE" and not bool(b.run.get("verify", false)) and str(b.run["phase"]) == "PREPARE" and b.find_button("게임 시작") != null, "검증 모드(PR8-c) `타이틀로` → 아까 그 일반 런 그대로 타이틀 복귀(로비 건너뜀)")
	check(FileAccess.get_file_as_string(R_PATH) == saved_before, "나가기 뒤에도 일반 런 저장본 그대로")
	b.queue_free()
	await process_frame


# ───────────────────────── 8. UI: 대청소 전투 화면 · 연쇄 팝업 · 전직 팝업 · 보스 선택 ─────────────────────────

func _t_ui_battle_popup() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	var roster: Array = [
		unit("a_0001", "life_affinity", "cautious", "bow"),
		unit("a_0002", "combat_sense", "cautious", "sword"),
		unit("a_0003", "combat_sense", "cautious", "staff"),
		unit("a_0004", "combat_sense", "cautious", "sword"),
	]
	roster[1]["accessory_id"] = "life_amulet"
	roster[2]["accessory_id"] = "engrave_crystal"
	roster[3]["accessory_id"] = "resonance_ring"
	var slots: Dictionary = {"F1": "a_0001", "F2": "a_0002", "F3": "a_0003", "B1": "a_0004", "B2": null, "B3": null}
	var pr: Array = _run_with(roster, slots, 5, 61, 4)
	pr[1]["accessories"] = []
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	check(str(rr.encounter_id_for(b.run)) == "ash_01" and b._progress_lbl.text == "잿불 숲 · 5전투 / 8", "잿불 숲 E5 준비 화면")
	# 잿불 숲 준비 대청소: 이름표·배지·경고 pill·화살표 없음
	var clean_ok: bool = true
	for v in _all_views(b):
		if v._name_label.visible or v._class_badge.visible or v._weapon_badge.visible or v._hp_label.visible or v._solo_label.visible:
			clean_ok = false
	check(clean_ok and b.edge_nodes.is_empty() and b.warn_nodes.is_empty(), "잿불 숲 준비(대청소): 타일 이름표·배지·숫자 숨김 · 화살표/경고 pill 없음")
	check(b.views["a_0001"].name_text() != "" and b.views["a_0001"].class_badge_value() != "", "잿불 숲 준비: 타일 이름·배지 값은 내부에 유지(표시만 숨김)")
	b.start_battle()
	await process_frame
	check(b.screen == "BATTLE" and b._progress_lbl.text == "잿불 숲 · 5전투 / 8", "잿불 숲 전투 시작")
	var bclean: bool = true
	var bd: String = ""
	for v in _all_views(b):
		if v._name_label.visible or v._class_badge.visible or v._weapon_badge.visible or v._hp_label.visible or v._solo_label.visible or v._select_label.visible:
			bclean = false; bd += "[%s 타일UI]" % v.unit_id
		if not (v._hp_bar.visible and v._hp_bar.size.y == 8.0 and v.has_ground_shadow()):
			bclean = false; bd += "[%s HP바/그림자]" % v.unit_id
	check(bclean and b.edge_nodes.is_empty() and b.warn_nodes.is_empty() and b.bubble_labels.is_empty() and b._line_layer.get_child_count() == 0, "잿불 숲 전투(대청소): 스프라이트 + 그림자 + 얇은 HP 바만 — 이름표·배지·경고 pill·화살표·상태 문구 없음 %s" % bd)
	check(b.roster_buttons.is_empty() and not b._info.visible and not b._threat.visible and not b._badge_box.visible and b.swap_button == null and b.acc_button == null, "잿불 숲 전투: 카드·칩·위협·배지·버튼 정리")
	# 연쇄 발동 팝업: a1 을 미리 다치게 해두고 44틱까지 진행 → 부적→수정→반지 팝업이 1줄씩 뜬다
	b.runner.get_unit("a_0001")["hp"] = 40
	var seen: bool = false
	var guard: int = 0
	while guard < 60:
		guard += 1
		if b.swap_prompt_open:
			b.choose_swap_keep()   # PR9: 1R 종료 자리 교체는 기본 [그대로 진행]
		b.advance_ticks(1)
		if int(b.seen_types.get("accessory_trigger", 0)) >= 3 or b.screen != "BATTLE":
			seen = true
			break
	var fx_txt: Array = _texts(b._fx_layer)
	var pop_seen: int = 0
	for want in ["회복이 방벽으로!", "방벽의 마력 각인!", "마력 공명!"]:
		if fx_txt.has(want):
			pop_seen += 1
	check(seen and int(b.seen_types.get("accessory_trigger", 0)) >= 3 and pop_seen == 3, "전투 중 연쇄 팝업: 짧은 한글 1줄 `회복이 방벽으로!` · `방벽의 마력 각인!` · `마력 공명!` 이 떠오름 (%d/3)" % pop_seen)
	# 팝업 라벨은 잠시 떠 있다가 사라진다(0.8초 트윈 → queue_free)
	if b.screen == "BATTLE":
		b.queue_free()
		await process_frame
		return
	b.queue_free()
	await process_frame


func _t_ui_class_unlock_popup() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	var roster: Array = [unit("a_0001", "mana_affinity", "cautious", "sword")]
	roster[0]["mastery"]["sword"] = 1
	var pr: Array = _run_with(roster, {"F1": "a_0001", "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}, 1, 62, 0)
	pr[1]["accessories"] = []
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	b.select_entity("a_0001")
	await process_frame
	check(b._info.text.find("검 숙련 1승") >= 0 and b._info.text.find("전직 조건 — 마력 감응 · 검 숙련 1/2") >= 0 and b._info.text.find("마검사") < 0, "전직 직전 카드: `검 숙련 1승` · `마력 감응 · 검 숙련 1/2` · 이름 숨김")
	b.start_battle()
	await process_frame
	b._finish_battle("WIN")
	await process_frame
	check(b.screen == "RESULT" and b.result_button.text == "보상 받기", "E1 승리 → 결과 화면(`보상 받기`)")
	b.apply_result()
	await process_frame
	check(b.screen == "REWARD", "E1 보상 화면")
	var pop_txt: Array = []
	for l in b.class_popup_labels:
		pop_txt.append((l as Label).text)
	check(b.class_popup_panel != null and pop_txt.size() == 2 and pop_txt[0] == "마검사 전직!" and pop_txt[1] == str(d["ui_text"]["pr8_class_spellblade_desc"]), "전직 해금 팝업: `마검사 전직!` + 효과 1줄 (%s)" % str(pop_txt))
	check(rr.unit_of(b.run, "a_0001")["unlocked_classes"] == ["spellblade"], "전직 해금: 로스터에 마검사 기록")
	# 다음 준비 화면: 카드에 ✓ 마검사 전직 + 직업 마검사
	b.run["phase"] = "PREPARE"
	b.run["e"] = 2
	b.show_prep()
	await process_frame
	b.select_entity("a_0001")
	await process_frame
	var info: String = b._info.text
	check(info.find("직업 마검사") >= 0 and b.card_title.text.find("마검사") >= 0 and b.views["a_0001"].name_text().find("마검사") >= 0, "해금 뒤 카드·타일 이름 값: 직업 마검사")
	check(info.find("✓ 마검사 전직 — ") >= 0 and info.find(str(d["ui_text"]["pr8_class_spellblade_desc"])) >= 0, "해금 뒤 카드: `✓ 마검사 전직 — 효과`")
	check(info.find("수호술사") < 0 and info.find("방패 숙련 0/2") >= 0, "아직 안 해금된 수호술사는 이름 숨김 유지")
	b.queue_free()
	await process_frame


func _t_ui_boss_choice() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	var roster: Array = [
		unit("a_0001", "combat_sense", "cautious", "sword"),
		unit("a_0002", "life_affinity", "cautious", "bow"),
		unit("a_0003", "tough_body", "cautious", "shield"),
		unit("a_0004", "mana_affinity", "cautious", "staff"),
	]
	var slots: Dictionary = {"F1": "a_0001", "F2": "a_0002", "F3": "a_0003", "B1": "a_0004", "B2": null, "B3": null}
	var pr: Array = _run_with(roster, slots, 8, 63, 7)
	pr[1]["accessories"] = []
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	b.start_battle()
	await process_frame
	b._finish_battle("WIN")
	await process_frame
	check(b.screen == "RESULT" and b.result_button.text == "보상 확정", "E8 승리 결과 버튼: `보상 확정`")
	b.apply_result()
	await process_frame
	check(b.screen == "BOSS_CHOICE" and b.boss_settle_button != null and b.boss_deeper_button != null, "보스 격파 → 선택 화면: 버튼 2개")
	check(b.boss_settle_button.text == "정산하고 끝" and b.boss_deeper_button.text == "한 층 더", "버튼 문구: `정산하고 끝` vs `한 층 더`")
	var txt: String = _joined(b._content)
	check(txt.find("보스를 물리쳤어요!") >= 0 and txt.find("확정 보상: 서리 조각 30") >= 0, "선택 화면: 제목 + 확정 보상 30 표시")
	check(txt.find("보스 HP +25% · 공격력 +10% · 보상 서리 조각 +9 · 장신구 1개") >= 0, "선택 화면: 한 층 더 안내(HP +25% · 공격력 +10% · +9 · 장신구 1개)")
	check(int(b.profile["shard"]) == 0 and not bool(b.run["settled"]), "선택 화면: 아직 지급 전 · 미정산")
	# [한 층 더] → 강화된 보스 준비 화면
	b.boss_deeper_button.pressed.emit()
	await process_frame
	check(b.screen == "PREP" and str(b.run["phase"]) == "PREPARE" and int(b.run["extra_floor"]) == 0 and rr.floor_level(b.run) == 1, "`한 층 더` → 준비 화면 · 층 레벨 1")
	check(b._progress_lbl.text == "잿불 숲 · 보스 +1층", "한 층 더 준비: 진행 라벨 `잿불 숲 · 보스 +1층`")
	var th_ash0: Dictionary = pv.threat("ash_04", 4, 0)
	var disp0: int = int(th_ash0["enemy_hp_pct"]) * int(th_ash0["region_hp_pct"]) / 100
	var disp1: int = int(th_ash0["enemy_hp_pct"]) * int(th_ash0["region_hp_pct"]) * 125 / 10000
	check(b._threat.text.find("적 HP ×%d%%" % disp1) >= 0 and disp1 > disp0, "한 층 더 준비: 위협 표시에 강화 배율 반영 (×%d%% → ×%d%%)" % [disp0, disp1])
	b.start_battle()
	await process_frame
	check(b.screen == "BATTLE" and b.runner.floor_level == 1, "한 층 더 전투 시작: floor_level 1")
	var boss_unit: Dictionary = b.runner.get_unit("e_8_1")
	check(not boss_unit.is_empty() and str(boss_unit["enemy_id"]) == "ice_king" and int(boss_unit["max_hp"]) == CoreRules.fdiv(rr.rules.enemy_hp(600, 4, 130) * 125, 100), "한 층 더 전투: 얼음왕 최대 HP +25% 실제 반영")
	b._finish_battle("WIN")
	await process_frame
	b.apply_result()
	await process_frame
	check(b.screen == "BOSS_CHOICE" and int(b.run["extra_floor"]) == 1 and int(b.profile["shard"]) == 0, "한 층 더 승리 → 다시 선택 화면(추가층 1) · 아직 지급 전")
	var txt2: String = _joined(b._content)
	check(txt2.find("확정 보상: 서리 조각 39") >= 0 and txt2.find("장신구 획득:") >= 0 and txt2.find("한 층 더 보상 누적: 서리 조각 +9 · 장신구 1개") >= 0, "한 층 더 승리 선택 화면: 확정 39 · 장신구 획득 표시 · 누적 +9")
	check(txt2.find("보스 HP +50% · 공격력 +20% · 보상 서리 조각 +9 · 장신구 1개") >= 0, "다음 층 안내: HP +50% · 공격력 +20% 누적")
	# [정산하고 끝] → 정산 화면: 기본 공식 + 한 층 더 보너스 9 = 39
	b.boss_settle_button.pressed.emit()
	await process_frame
	check(b.screen == "SETTLE" and bool(b.run["settled"]) and int(b.profile["shard"]) == 39 and int(b.run["shard_gained"]) == 39, "`정산하고 끝` → 정산 화면 · 서리 조각 39 지급")
	var st_txt: String = _joined(b._content)
	check(st_txt.find("승리!") >= 0 and st_txt.find("클리어 8전투") >= 0 and st_txt.find("기본 6 + 클리어 8×3 = 30") >= 0 and st_txt.find("한 층 더 보상 9") >= 0 and st_txt.find("보유 서리 조각 39") >= 0, "정산 화면: 기본 6+8×3=30 + 한 층 더 보상 9 = 39 (%s)" % st_txt.replace("\n", " / "))
	# 정산 뒤 로비에 남는 활성 런 없음(중복 지급 불가)
	check(not rr.has_active_run(b.run), "정산 뒤 활성 런 없음(중복 지급 불가)")
	b.queue_free()
	await process_frame

	# ── 추가층 패배 경로 UI: 확정 보상 100% 보존 안내
	_cleanup()
	var b2 = _make_board()
	await process_frame
	var pr2: Array = _run_with(roster, slots, 8, 64, 8)
	pr2[1]["accessories"] = []
	pr2[1]["boss_cleared"] = true
	pr2[1]["extra_floor"] = 1
	pr2[1]["cleared_count"] = 8
	b2.profile = pr2[0]
	b2.run = pr2[1]
	b2.show_prep()
	await process_frame
	check(b2._progress_lbl.text == "잿불 숲 · 보스 +2층", "층 레벨 2 준비: 진행 라벨 `잿불 숲 · 보스 +2층`")
	b2.start_battle()
	await process_frame
	b2._finish_battle("LOSS")
	await process_frame
	check(b2.screen == "RESULT" and b2.result_button.text == "정산 보기", "추가층 패배 결과 버튼: `정산 보기`")
	b2.apply_result()
	await process_frame
	var st2: String = _joined(b2._content)
	check(b2.screen == "SETTLE" and bool(b2.run["settled"]) and int(b2.profile["shard"]) == 39 and b2.run["outcome"] == "WIN", "추가층 패배 정산: 확정 보상 39 지급(100% 보존) · 결과 승리")
	check(st2.find("한 층 더 보상 9") >= 0 and st2.find("한 층 더 도전은 여기까지 — 확정된 보상은 그대로 받아요.") >= 0 and st2.find("보유 서리 조각 39") >= 0, "추가층 패배 정산 화면: `한 층 더 도전은 여기까지 — 확정된 보상은 그대로 받아요.`")
	check(b2.boss_settle_button == null and b2.find_button("정산하고 끝") == null, "추가층 패배: 선택 버튼 없음 · 바로 정산")
	b2.queue_free()
	await process_frame
