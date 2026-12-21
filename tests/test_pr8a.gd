extends SceneTree
## 《오프클래스》 PR8-a — 소질 4종 · 무기 기본 역할(종족/고정 직업 제거) · 무기+장신구 2슬롯 · 무기 맞바꾸기 ·
## 공통 전투 이벤트 버스(8훅) · 보호막 20% 상한 · 무기별 숙련 · 잿불 숲 같은 열 3~4인 겹침 완화 (헤드리스)
##
## 실행: godot --headless --path . --script res://tests/test_pr8a.gd
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` + exit 1)

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const Synergy = preload("res://scripts/core/phase2_synergy.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")

const P_PATH: String = "user://test_pr8a_profile.json"
const R_PATH: String = "user://test_pr8a_run.json"
const P_PATH2: String = "user://test_pr8a_profile_b.json"
const R_PATH2: String = "user://test_pr8a_run_b.json"
const ACTIVE: Array = ["sociopath", "empath", "coward", "greedy", "impulsive", "cautious"]
const INACTIVE: Array = ["fearless", "giver", "optimist", "pessimist"]
const WEAPONS: Array = ["sword", "bow", "staff", "shield"]
const ROLE_OF_WEAPON: Dictionary = {"sword": "warrior", "shield": "tanker", "staff": "mage", "bow": "archer"}
const ROLE_LABEL: Dictionary = {"warrior": "전사", "tanker": "탱커", "mage": "마법사", "archer": "궁수"}
const TALENTS: Array = ["combat_sense", "mana_affinity", "tough_body", "life_affinity"]
const HOOKS: Array = ["on_attack_hit", "on_damage_taken", "on_heal", "on_shield_gained", "on_shield_broken", "on_mark_applied", "on_kill", "on_bonus_damage"]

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
	_t_roles_and_stats()
	_t_pool_and_units()
	_t_swap_and_slots()
	_t_mastery()
	_t_disabled_legacy()
	_t_bus_and_shields()
	_t_talents()
	_t_run_flow()
	_t_determinism()
	await _t_ui_draft_prep()
	await _t_ui_swap()
	await _t_ui_loot_pick()
	await _t_ui_battle_ember()
	await _t_ui_crowd_layout()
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
	for p in [P_PATH, R_PATH, P_PATH2, R_PATH2]:
		for suffix in ["", ".tmp"]:
			if FileAccess.file_exists(p + suffix):
				DirAccess.remove_absolute(p + suffix)


func _gear(weapon: String, xp: int = 0, opts: Dictionary = {}) -> Dictionary:
	var o: Dictionary = {"sword": 0, "bow": 0, "staff": 0, "shield": 0}
	for k in opts.keys():
		o[k] = int(opts[k])
	return {"weapon_id": weapon, "xp": xp, "options": o}


func unit(id: String, talent: String, pers: String, weapon: String = "sword", k: int = 0, slot: String = "") -> Dictionary:
	return {"entity_id": id, "talent_id": talent, "personality_id": pers, "class_id": ROLE_OF_WEAPON[weapon], "k": k,
		"gear": _gear(weapon), "accessory_id": "", "mastery": {"sword": 0, "bow": 0, "staff": 0, "shield": 0}, "slot": slot}


func unit_msg(u: Dictionary, slot: String) -> Dictionary:
	var c: Dictionary = u.duplicate(true)
	c["slot"] = slot
	return c


func mk(party: Array, enc: String = "frost_01", seed_in: int = 7, data_override = null):
	var runner = Runner.new(d if data_override == null else data_override)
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


func jr(x) -> String:
	return var_to_str(x)


func has_code(res: Dictionary, code: String) -> bool:
	for e in res.get("errors", []):
		if e is Dictionary and e.get("code", "") == code:
			return true
	return false


func profile_with(ranks: Dictionary) -> Dictionary:
	var p: Dictionary = rr.new_profile()
	for k in ranks.keys():
		if p["upgrades"].has(k):
			p["upgrades"][k] = int(ranks[k])
		else:
			p["node_ranks"][k] = int(ranks[k])
	return p


func started(seed_in: int = 42, ranks: Dictionary = {}) -> Array:
	var p: Dictionary = rr.new_profile() if ranks.is_empty() else profile_with(ranks)
	var run: Dictionary = rr.start_run(p, seed_in)["run"]
	while str(run["phase"]) == "START_DRAFT":
		rr.choose_start(run, str(run["pending_candidates"][0]["entity_id"]))
	return [p, run]


func _make_board(audio: Node = null):
	var b = P2R.new()
	b.configure_paths(P_PATH, R_PATH)
	root.add_child(b)
	b.setup(d, audio)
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


# ───────────────────────── 1. 데이터 계약 ─────────────────────────

func _t_data_contract() -> void:
	check(int(d["schema_version"]) == 2 and str(d["rules_revision"]) == "pr8b_chain_classes_01" and V.validate(d)["ok"], "데이터: schema 2 · rules_revision pr8b_chain_classes_01 · 검증기 통과")
	var p8: Dictionary = d["pr8"]
	check(int(p8["shield_cap_pct"]) == 20 and int(p8["mark_bonus_pct"]) == 25 and int(p8["mastery_per_win"]) == 1, "PR8 상수: 보호막 상한 20% · 마력 표식 +25% · 승리 숙련 +1")
	check(p8["event_hooks"] == HOOKS, "PR8 이벤트 훅 8종(순서 고정): %s" % str(p8["event_hooks"]))
	check(p8.has("accessories") and p8["accessories"] is Array and p8["accessories"].size() == 6, "PR8-b: 연쇄 장신구 6종 등록")
	check(p8.has("first_classes") and p8["first_classes"].size() == 3 and p8.has("extra_floor") and p8.has("verify"), "PR8-b: 1차 전직 3종 · 한 층 더 · 검증 모드 데이터" )
	check(p8["roles"].size() == 4 and p8["role_badges"].size() == 4, "역할 4종 · 역할 2인 배지 4종")
	var by_w: Dictionary = {}
	var by_id: Dictionary = {}
	for rl in p8["roles"]:
		by_w[str(rl["weapon_id"])] = rl
		by_id[str(rl["id"])] = rl
	for w in WEAPONS:
		var rl2: Dictionary = by_w.get(w, {})
		check(not rl2.is_empty() and str(rl2["id"]) == ROLE_OF_WEAPON[w] and str(rl2["label"]) == ROLE_LABEL[ROLE_OF_WEAPON[w]],
			"무기 %s → 기본 역할 %s(%s)" % [w, ROLE_OF_WEAPON[w], ROLE_LABEL[ROLE_OF_WEAPON[w]]])
	check(str(by_id["archer"]["basic_target"]) == "BACK" and int(by_id["archer"]["basic_ticks"]) == 24, "궁수: 우선 대상 후열(BACK) · 기본 24틱(R 기준)")
	check(str(by_id["warrior"]["basic_target"]) == "FRONT" and str(by_id["mage"]["basic_target"]) == "FRONT" and str(by_id["tanker"]["basic_target"]) == "FRONT", "전사·탱커·마법사: 우선 대상 전열(FRONT)")
	check(int(by_id["tanker"]["start_shield_pct"]) == 20 and int(by_id["tanker"]["hp"]) == 100, "탱커: 전투 시작 보호막 20% · 기본 HP 100")
	check(str(by_id["warrior"]["skill_id"]) == "W-S" and str(by_id["tanker"]["skill_id"]) == "W-D" and str(by_id["mage"]["skill_id"]) == "M-T" and str(by_id["archer"]["skill_id"]) == "R-B", "역할 스킬: 검 W-S · 방패 W-D · 지팡이 M-T · 활 R-B")
	var tal_by: Dictionary = {}
	for t in p8["talents"]:
		tal_by[str(t["id"])] = t
	var want_lab: Dictionary = {"combat_sense": "전투 감각", "mana_affinity": "마력 감응", "tough_body": "강인한 체질", "life_affinity": "생명 감응"}
	for tid in TALENTS:
		check(tal_by.has(tid) and str(tal_by[tid]["label"]) == want_lab[tid], "소질 %s = %s" % [tid, want_lab[tid]])
		check(str(d["ui_text"].get(str(tal_by[tid]["desc_key"]), "")) != "", "소질 %s 설명 문구 존재" % tid)
	check(str(tal_by["combat_sense"]["effect"]["type"]) == "bonus_damage" and int(tal_by["combat_sense"]["effect"]["every"]) == 2 and int(tal_by["combat_sense"]["effect"]["pct"]) == 50, "전투 감각: 기본 공격 2회 적중마다 50% 추가 피해")
	check(str(tal_by["mana_affinity"]["effect"]["type"]) == "apply_mark" and int(tal_by["mana_affinity"]["effect"]["every"]) == 2, "마력 감응: 기본 공격 2회 적중마다 마력 표식")
	check(str(tal_by["tough_body"]["effect"]["type"]) == "first_hp_shield" and int(tal_by["tough_body"]["effect"]["pct"]) == 20, "강인한 체질: 최초 HP 피해 시 20% 보호막")
	check(str(tal_by["life_affinity"]["effect"]["type"]) == "self_heal" and int(tal_by["life_affinity"]["effect"]["every"]) == 2 and int(tal_by["life_affinity"]["effect"]["pct"]) == 15, "생명 감응: 기본 공격 2회 적중마다 최대 HP 15% 회복")
	for k in ["pr8_talent_line", "pr8_role_line", "pr8_slots_line", "pr8_slot_empty", "pr8_swap_btn", "pr8_swap_pick", "pr8_swap_done", "pr8_mastery_line", "pr8_mark_applied", "pr8_mark_consumed", "pr8_talent_trigger", "pr8_absorb_off", "pr8_forge_off"]:
		check(str(d["ui_text"].get(k, "")) != "", "ui_text.%s 문구" % k)
	# 검증기 오류 주입
	var m: Dictionary = d.duplicate(true)
	m["pr8"]["event_hooks"].pop_back()
	check(not V.validate(m)["ok"], "validator: 이벤트 훅 누락 거부")
	m = d.duplicate(true)
	m["pr8"]["talents"][0]["effect"]["pct"] = 0
	check(has_code(V.validate(m), "DATA_RANGE"), "validator: 소질 수치 0 거부(DATA_RANGE)")
	m = d.duplicate(true)
	m["pr8"]["roles"][3]["weapon_id"] = "sword"
	check(V.validate(m)["ok"] == false, "validator: 역할 무기 중복 거부")
	m = d.duplicate(true)
	m["pr8"]["talents"][0]["desc_key"] = "pr8_missing_key"
	check(has_code(V.validate(m), "DATA_MISSING_REF"), "validator: 소질 설명 키 없음 거부(DATA_MISSING_REF)")
	m = d.duplicate(true)
	m["pr8"]["accessories"] = {}
	check(has_code(V.validate(m), "DATA_RANGE"), "validator: 장신구 목록 타입 오류 거부")
	# 규칙 사전
	check(rr.rules.role_for_weapon("sword")["id"] == "warrior" and rr.rules.role_id_for_weapon("shield") == "tanker", "CoreRules: 무기 → 역할 조회")
	check(rr.rules.skill_for("warrior", "sword")["id"] == "W-S" and rr.rules.skill_for("archer", "bow")["id"] == "R-B", "CoreRules: 역할×무기 스킬 조합 등록")
	check(rr.rules.shield_cap(120) == 24 and rr.rules.shield_cap(82) == 16 and rr.rules.shield_cap(0) == 0, "CoreRules.shield_cap = floor(최대 HP × 20%)")


# ───────────────────────── 2. 무기→역할 스탯·2인 배지 ─────────────────────────

func _t_roles_and_stats() -> void:
	var want: Dictionary = {
		"sword": {"hp": 100, "atk_pct": 110, "ticks": 30, "skill_ticks": 100, "skill": "W-S", "target": "FRONT"},
		"shield": {"hp": 120, "atk_pct": 100, "ticks": 30, "skill_ticks": 90, "skill": "W-D", "target": "FRONT"},
		"staff": {"hp": 82, "atk_pct": 108, "ticks": 28, "skill_ticks": 92, "skill": "M-T", "target": "FRONT"},
		"bow": {"hp": 90, "atk_pct": 105, "ticks": 22, "skill_ticks": 110, "skill": "R-B", "target": "BACK"},
	}
	for w in WEAPONS:
		var r = mk([unit_msg(unit("a1", "combat_sense", "", w), "F1")], "frost_01", 7)
		var u: Dictionary = r.get_unit("a1")
		var x: Dictionary = want[w]
		check(int(u["max_hp"]) == int(x["hp"]) and int(u["atk_pct"]) == int(x["atk_pct"]), "역할 스탯 %s: 최대 HP %d · 공격 %d%%" % [w, int(x["hp"]), int(x["atk_pct"])])
		check(int(u["basic_ticks"]) == int(x["ticks"]) and int(u["skill_ticks"]) == int(x["skill_ticks"]) and str(u["skill_id"]) == str(x["skill"]), "역할 스탯 %s: 기본 %d틱 · 스킬 %s/%d틱" % [w, int(x["ticks"]), str(x["skill"]), int(x["skill_ticks"])])
		check(str(u["basic_target"]) == str(x["target"]), "역할 우선 대상 %s: %s" % [w, str(x["target"])])
		check(int(u["terms"].get("race_hp", 0)) == 0 and int(u["terms"].get("race_atk", 0)) == 0 and str(u["race_id"]) == "", "역할 %s: 종족 보정 없음" % w)
	# 탱커 전투 시작 보호막 20%
	var rt = mk([unit_msg(unit("a1", "combat_sense", "", "shield"), "F1")], "frost_01", 7)
	check(int(rt.get_unit("a1")["shield"]) == 24 and int(rt.get_unit("a1")["shield_expires_at"]) == 1200, "탱커: 전투 시작 시 최대 HP 20%(24) 보호막 · 만료 1200틱")
	check(hooks(rt, "on_shield_gained").size() == 1 and int(hooks(rt, "on_shield_gained")[0]["payload"]["amount"]) == 24, "탱커 시작 보호막: on_shield_gained(24)")
	# 두 명 같은 역할 → 역할 2인 배지, 다른 역할이면 없음
	var r2 = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1"), unit_msg(unit("a2", "life_affinity", "", "sword"), "F2")], "frost_01", 7)
	var bids: Array = []
	for b in r2.active_badges:
		bids.append(str(b["id"]))
	check(bids == ["role_warrior_2"], "전사 2인 → 역할 배지 role_warrior_2 (%s)" % str(bids))
	check(int(r2.get_unit("a1")["terms"].get("badge_hp", 0)) == 8 and int(r2.get_unit("a1")["max_hp"]) == 108, "역할 배지: 전사 2인 팀 전원 HP +8% (100 → 108)")
	var r3 = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1"), unit_msg(unit("a2", "life_affinity", "", "bow"), "B1")], "frost_01", 7)
	check(r3.active_badges.is_empty(), "다른 역할끼리는 역할 배지 없음")
	var r4 = mk([unit_msg(unit("a1", "combat_sense", "", "shield"), "F1"), unit_msg(unit("a2", "life_affinity", "", "shield"), "F2")], "frost_01", 7)
	check(r4.active_badges.size() == 1 and str(r4.active_badges[0]["id"]) == "role_tanker_2" and int(r4.get_unit("a1")["terms"].get("badge_reduction", 0)) == 8, "탱커 2인 → role_tanker_2 · 받는 피해 감소 +8")
	# 2막 체험 미리보기(Preview)도 역할 스냅샷을 쓴다
	var pv = rr.pv
	var pre: Dictionary = pv.build_preview([{"entity_id": "a1", "talent_id": "combat_sense", "personality_id": "", "class_id": "warrior", "k": 0, "accessory_id": "", "gear": _gear("sword")}], {"F1": "a1"})
	check(pre["ok"] and pre["units"].size() == 1 and int(pre["units"][0]["max_hp"]) == 100 and pre["badges"].size() == 0, "미리보기: PR8 단위(전사 검) 최대 HP 100")
	# PR8 금지 위반은 거부
	var bad_race: Dictionary = unit("a1", "combat_sense", "", "sword")
	bad_race["race_id"] = "human"
	check(has_code(Runner.new(d).setup([unit_msg(bad_race, "F1")], "frost_01"), "DATA_BAD_ENUM"), "PR8 단위에 종족(race_id) → 거부(종족 제거)")
	var bad_cls: Dictionary = unit("a1", "combat_sense", "", "sword")
	bad_cls["class_id"] = "archer"
	check(has_code(Runner.new(d).setup([unit_msg(bad_cls, "F1")], "frost_01"), "DATA_BAD_ENUM"), "무기와 다른 역할(class_id) → 거부")
	var bad_talent: Dictionary = unit("a1", "ghost_talent", "", "sword")
	check(has_code(Runner.new(d).setup([unit_msg(bad_talent, "F1")], "frost_01"), "DATA_BAD_ENUM"), "모르는 소질 → 거부")
	var bad_acc: Dictionary = unit("a1", "combat_sense", "", "sword")
	bad_acc["accessory_id"] = "life_charm"
	check(has_code(Runner.new(d).setup([unit_msg(bad_acc, "F1")], "frost_01"), "DATA_BAD_ENUM"), "PR8-a 장신구 콘텐츠 없음 → 모르는 장신구 거부")
	# legacy 단위(종족·구 직업)는 종전 규칙 그대로 — 회귀 보존
	var legacy: Dictionary = {"entity_id": "l1", "race_id": "human", "class_id": "W", "personality_id": "", "k": 0, "slot": "F1", "gear": _gear("sword")}
	var rl = Runner.new(d)
	check(rl.setup([legacy], "frost_01")["ok"] and int(rl.get_unit("l1")["max_hp"]) == 105, "legacy 단위(인간 전사)는 종전 규칙 유지 (HP 105)")


# ───────────────────────── 3. 영입 풀 · 시작 후보 ─────────────────────────

func _t_pool_and_units() -> void:
	var pool: Array = rr.build_pool()
	check(pool.size() == 96, "후보 풀 = 소질 4 × 성향 6 × 무기 4 = 96 (%d)" % pool.size())
	var seen_t: Dictionary = {}
	var seen_p: Dictionary = {}
	var seen_w: Dictionary = {}
	var only_active := true
	for t in pool:
		seen_t[t["talent_id"]] = true
		seen_p[t["personality_id"]] = true
		seen_w[t["weapon_id"]] = true
		if not ACTIVE.has(t["personality_id"]):
			only_active = false
	check(only_active and seen_p.size() == 6, "풀: 활성 성향 6종만")
	check(seen_t.size() == 4 and seen_w.size() == 4, "풀: 소질 4종 · 무기 4종 모두 포함")
	check(not "race_id" in pool[0] and not "class_id" in pool[0], "풀 튜플: 종족·고정 직업 축 제거")
	var p: Dictionary = rr.new_profile()
	var s: Dictionary = rr.start_run(p, 42)
	var run: Dictionary = s["run"]
	check(s["ok"] and run["pending_candidates"].size() == 3 and str(run["phase"]) == "START_DRAFT", "새 원정: 시작 후보 3명 · START_DRAFT")
	var c0: Dictionary = run["pending_candidates"][0]
	check(c0.has("talent_id") and TALENTS.has(c0["talent_id"]) and ACTIVE.has(c0["personality_id"]) and WEAPONS.has(c0["gear"]["weapon_id"]), "시작 후보 = 소질 1 + 성향 1 + 무기 1")
	check(not c0.has("race_id") and str(c0["class_id"]) == ROLE_OF_WEAPON[str(c0["gear"]["weapon_id"])], "시작 후보: 종족 없음 · 직업 = 무기 기본 역할(%s)" % str(c0["class_id"]))
	check(str(c0["accessory_id"]) == "" and c0.has("mastery") and c0["mastery"] == {"sword": 0, "bow": 0, "staff": 0, "shield": 0}, "시작 후보: 장신구 빈 칸 · 무기별 숙련 0")
	check(rr.validate_run(run).is_empty(), "START_DRAFT 런 검증 통과")
	var dup := 0
	var seen: Dictionary = {}
	for c in run["pending_candidates"]:
		var key: String = "%s|%s|%s" % [c["talent_id"], c["personality_id"], c["gear"]["weapon_id"]]
		if seen.has(key):
			dup += 1
		seen[key] = true
	check(dup == 0, "시작 후보 화면 내 중복 0")
	var bad := 0
	for sd in range(1, 41):
		var rn: Dictionary = rr.start_run(rr.new_profile(), sd)["run"]
		for c in rn["pending_candidates"]:
			if not TALENTS.has(c["talent_id"]) or not ACTIVE.has(c["personality_id"]) or INACTIVE.has(c["personality_id"]):
				bad += 1
			if str(c.get("race_id", "")) != "":
				bad += 1
	check(bad == 0, "seed 1~40: 소질·활성 성향·무기만, 비활성 성향·종족 없음")
	check(jr(rr.start_run(rr.new_profile(), 777)["run"]["pending_candidates"]) == jr(rr.start_run(rr.new_profile(), 777)["run"]["pending_candidates"]), "같은 seed → 같은 시작 후보")
	check(jr(rr.start_run(rr.new_profile(), 777)["run"]["pending_candidates"]) != jr(rr.start_run(rr.new_profile(), 778)["run"]["pending_candidates"]), "다른 seed → 다른 후보")
	check(rr.start_run(profile_with({"unlock_start4": 1}), 42)["run"]["pending_candidates"].size() == 4, "unlock_start4 → 후보 4명")
	# 시작 확정
	var pr: Array = started(42)
	var rn2: Dictionary = pr[1]
	var u: Dictionary = rn2["roster"][0]
	check(str(rn2["phase"]) == "PREPARE" and str(u["entity_id"]) == "a_0001" and str(u["class_id"]) == ROLE_OF_WEAPON[str(u["gear"]["weapon_id"])], "시작 확정 → a_0001 · 직업 = 무기 기본 역할 · PREPARE")
	check(rr.validate_run(rn2).is_empty() and rr.all_placed(rn2), "시작 확정 런 검증 · 자동 배치")
	# unlock_starter: 시작 무기 변경 → 역할도 같이 바뀐다
	var ps: Dictionary = profile_with({"unlock_starter": 1})
	var rs: Dictionary = rr.start_run(ps, 42)["run"]
	var base_w: String = str(rs["pending_candidates"][0]["gear"]["weapon_id"])
	var other: String = "bow" if base_w != "bow" else "staff"
	var chs: Dictionary = rr.choose_start(rs, "cand_1", other)
	check(chs["ok"] and str(rs["roster"][0]["gear"]["weapon_id"]) == other and str(rs["roster"][0]["class_id"]) == ROLE_OF_WEAPON[other], "시작 무기 변경 → 역할도 새 무기의 기본 역할로 즉시 변경")
	check(rr.validate_run(rs).is_empty(), "무기 변경 후에도 런 검증 통과")
	# 잘못된 단위 거부
	var vr: Dictionary = rn2.duplicate(true)
	vr["roster"][0]["class_id"] = "archer" if str(vr["roster"][0]["class_id"]) != "archer" else "warrior"
	check(not rr.validate_run(vr).is_empty(), "런 검증: 무기와 다른 역할은 거부")
	var vr2: Dictionary = rn2.duplicate(true)
	vr2["roster"][0]["mastery"]["sword"] = -1
	check(not rr.validate_run(vr2).is_empty(), "런 검증: 숙련 음수 거부")
	var vr3: Dictionary = rn2.duplicate(true)
	vr3["roster"][0]["accessory_id"] = "life_charm"
	check(not rr.validate_run(vr3).is_empty(), "런 검증: PR8-a 에 없는 장신구 거부")
	var vr4: Dictionary = rn2.duplicate(true)
	vr4["roster"][0]["race_id"] = "human"
	check(not rr.validate_run(vr4).is_empty(), "런 검증: PR8 단위의 종족 거부")
	var vr5: Dictionary = rn2.duplicate(true)
	vr5["roster"][0]["talent_id"] = "ghost"
	check(not rr.validate_run(vr5).is_empty(), "런 검증: 모르는 소질 거부")


# ───────────────────────── 4. 2슬롯 · 무기 맞바꾸기 ─────────────────────────

func _t_swap_and_slots() -> void:
	var pr: Array = started(42)
	var run: Dictionary = pr[1]
	run["roster"].append(unit("a_0002", "life_affinity", "cautious", "bow", 2))
	run["roster"][0]["gear"] = _gear("sword", 3, {"sword": 1})
	run["roster"][0]["mastery"]["sword"] = 2
	run["roster"][1]["gear"] = _gear("bow", 1, {"bow": 2})
	run["roster"][1]["mastery"]["bow"] = 1
	run["slots"] = {"F1": "a_0001", "F2": "a_0002", "F3": null, "B1": null, "B2": null, "B3": null}
	var a0: Dictionary = run["roster"][0].duplicate(true)
	var b0: Dictionary = run["roster"][1].duplicate(true)
	var sw: Dictionary = rr.swap_weapons(run, "a_0001", "a_0002")
	var a1: Dictionary = rr.unit_of(run, "a_0001")
	var b1: Dictionary = rr.unit_of(run, "a_0002")
	check(sw["ok"] and str(a1["gear"]["weapon_id"]) == "bow" and str(b1["gear"]["weapon_id"]) == "sword", "무기 맞바꾸기: 즉시 교환(A 검→활, B 활→검)")
	check(int(a1["gear"]["xp"]) == 1 and int(a1["gear"]["options"]["bow"]) == 2 and int(b1["gear"]["xp"]) == 3 and int(b1["gear"]["options"]["sword"]) == 1, "무기 맞바꾸기: 무기 경험·옵션도 함께 이동")
	check(str(a1["class_id"]) == "archer" and str(b1["class_id"]) == "warrior" and str(sw["a"]["label"]) == "궁수" and str(sw["b"]["label"]) == "전사", "무기 맞바꾸기: 역할 즉시 변경 (A 궁수 · B 전사)")
	check(a1["talent_id"] == a0["talent_id"] and a1["personality_id"] == a0["personality_id"] and a1["k"] == a0["k"] and a1["accessory_id"] == a0["accessory_id"], "무기 맞바꾸기: 소질·성향·기량·장신구는 캐릭터에 유지(A)")
	check(b1["talent_id"] == b0["talent_id"] and b1["personality_id"] == b0["personality_id"] and b1["k"] == b0["k"] and b1["accessory_id"] == b0["accessory_id"], "무기 맞바꾸기: 소질·성향·기량·장신구는 캐릭터에 유지(B)")
	check(a1["mastery"] == {"sword": 2, "bow": 0, "staff": 0, "shield": 0} and b1["mastery"] == {"sword": 0, "bow": 1, "staff": 0, "shield": 0}, "무기 맞바꾸기: 무기별 숙련 기록은 캐릭터에 유지(초기화 안 됨)")
	check(rr.validate_run(run).is_empty(), "맞바꾸기 후 런 검증 통과")
	check(rr.swap_weapons(run, "a_0001", "a_0002")["ok"] and str(rr.unit_of(run, "a_0001")["gear"]["weapon_id"]) == "sword", "다시 맞바꾸면 원상 복구")
	# 오류들
	check(not rr.swap_weapons(run, "a_0001", "a_0001")["ok"], "같은 대원끼리 맞바꾸기 거부")
	check(has_code(rr.swap_weapons(run, "a_0001", "a_9999"), "DATA_MISSING_REF"), "없는 대원 맞바꾸기 거부")
	run["phase"] = "BATTLE"
	check(has_code(rr.swap_weapons(run, "a_0001", "a_0002"), "RUN_BAD_STATE"), "전투 중 무기 맞바꾸기 거부(준비 중만)")
	run["phase"] = "PREPARE"
	# 2슬롯 구조: 무기 칸 1 + 장신구 칸 1 (unit)
	check(a1.has("accessory_id") and a1["accessory_id"] == "" and a1["gear"].has("weapon_id"), "장비 슬롯 구조: 무기 1칸(gear) + 장신구 1칸(accessory_id 빈 칸)")
	# 전투 스냅샷에도 소질·장신구가 실린다
	var r = mk([unit_msg(rr.unit_of(run, "a_0001"), "F1")], "frost_01", 7)
	check(str(r.get_unit("a_0001")["talent_id"]) == str(a1["talent_id"]) and str(r.get_unit("a_0001")["accessory_id"]) == "", "전투 유닛 스냅샷: 소질·장신구 칸 유지")


# ───────────────────────── 5. 무기별 숙련 기록 ─────────────────────────

func _t_mastery() -> void:
	var pr: Array = started(42)
	var run: Dictionary = pr[1]
	run["roster"] = [unit("a_0001", "combat_sense", "cautious", "sword"), unit("a_0002", "life_affinity", "empath", "bow")]
	run["slots"] = {"F1": "a_0001", "F2": null, "F3": null, "B1": "a_0002", "B2": null, "B3": null}
	run["phase"] = "PREPARE"
	var b: Dictionary = rr.begin_battle(run)
	check(b["ok"], "숙련: 전투 시작(검+활 2인)")
	var f: Dictionary = rr.finish_battle(pr[0], run, "WIN")
	check(f["ok"] and str(f["next"]) == "REWARD", "숙련: 승리 → REWARD")
	var u1: Dictionary = rr.unit_of(run, "a_0001")
	var u2: Dictionary = rr.unit_of(run, "a_0002")
	check(int(u1["mastery"]["sword"]) == 1 and int(u2["mastery"]["bow"]) == 1, "승리 시 출전 캐릭터의 장착 무기 숙련 +1 (검 1 · 활 1)")
	check(int(u1["mastery"]["bow"]) == 0 and int(u1["mastery"]["staff"]) == 0 and int(u1["mastery"]["shield"]) == 0 and int(u2["mastery"]["sword"]) == 0, "무기별 독립 기록: 다른 무기 숙련은 그대로 0")
	# 패배는 증가 없음
	var pr2: Array = started(43)
	var run2: Dictionary = pr2[1]
	run2["roster"] = [unit("a_0001", "combat_sense", "cautious", "sword")]
	run2["slots"] = {"F1": "a_0001", "F2": null, "F3": null, "B1": null, "B2": null, "B3": null}
	rr.begin_battle(run2)
	var fl: Dictionary = rr.finish_battle(pr2[0], run2, "LOSS")
	check(fl["ok"] and int(rr.unit_of(run2, "a_0001")["mastery"]["sword"]) == 0, "패배 시 숙련 증가 없음")
	# 무기 교체 후에도 기록 유지 + 새로 장착한 무기 숙련이 오른다
	run["phase"] = "PREPARE"   # (테스트: REWARD 단계 대신 준비로 되돌려 맞바꾸기)
	rr.swap_weapons(run, "a_0001", "a_0002")
	check(int(u1["mastery"]["sword"]) == 1 and int(u2["mastery"]["bow"]) == 1, "무기 교체해도 숙련 기록 초기화 안 됨")
	run["phase"] = "PREPARE"
	var b2: Dictionary = rr.begin_battle(run)
	check(b2["ok"], "숙련: 맞바꾼 무기로 두 번째 전투 시작")
	rr.finish_battle(pr[0], run, "WIN")
	check(int(u1["mastery"]["bow"]) == 1 and int(u1["mastery"]["sword"]) == 1 and int(u2["mastery"]["sword"]) == 1 and int(u2["mastery"]["bow"]) == 1, "두 번째 승리: 이제 장착한 무기(활/검) 각 +1 · 이전 숙련 유지")
	# 미출전(미배치) 캐릭터는 숙련 증가 없음
	run["roster"].append(unit("a_0003", "tough_body", "cautious", "staff"))
	var gained: Array = rr.grant_mastery(run)
	var u3: Dictionary = rr.unit_of(run, "a_0003")
	check(gained.size() == 2 and int(u3["mastery"]["staff"]) == 0, "미배치 대원은 출전하지 않아 숙련 증가 없음")
	# 최종 전투 승리(정산)에서도 숙련 +1
	var run3: Dictionary = rr.start_run(rr.new_profile(), 44)["run"]
	rr.choose_start(run3, str(run3["pending_candidates"][0]["entity_id"]))
	run3["e"] = 8
	run3["roster"][0]["talent_id"] = "combat_sense"
	run3["roster"][0]["class_id"] = ROLE_OF_WEAPON[str(run3["roster"][0]["gear"]["weapon_id"])]
	run3["phase"] = "PREPARE"
	rr.begin_battle(run3)
	var w3: String = str(run3["roster"][0]["gear"]["weapon_id"])
	var fs: Dictionary = rr.finish_battle(pr[0].duplicate(true), run3, "WIN")
	check(fs["ok"] and str(fs["next"]) == "BOSS_CHOICE" and int(run3["roster"][0]["mastery"][w3]) == 1, "최종 전투 승리에서도 장착 무기 숙련 +1 (PR8-b: 보스 격파 선택으로)")


# ───────────────────────── 6. 흡수·강화 비활성(안전 정리) ─────────────────────────

func _t_disabled_legacy() -> void:
	var pr: Array = started(42)
	var run: Dictionary = pr[1]
	run["e"] = 1
	run["phase"] = "REWARD"
	run["reward_step"] = "LOOT"
	run["pending_loot"] = rr.make_drop(1, "bow")
	var eid: String = str(run["roster"][0]["entity_id"])
	var ca: Dictionary = rr.claim_loot(run, eid, "absorb")
	check(not ca["ok"] and has_code(ca, "PR8_DISABLED") and run["pending_loot"] != null and str(run["reward_step"]) == "LOOT", "흡수 비활성: PR8_DISABLED · 전리품·단계 그대로")
	var lp: Dictionary = rr.loot_preview(run, eid, "absorb")
	check(lp.get("disabled", false), "흡수 미리보기 비활성 표시")
	var cr: Dictionary = rr.claim_loot(run, eid, "replace")
	check(cr["ok"] and str(run["roster"][0]["gear"]["weapon_id"]) == "bow" and str(run["roster"][0]["class_id"]) == "archer", "전리품 교체: 무기·역할 즉시 갱신(활→궁수)")
	check(rr.validate_run(run).is_empty(), "교체 후 런 검증 통과")
	# 강화 비활성
	run["reward_step"] = "RECRUIT_OR_TRAIN"
	var cf: Dictionary = rr.can_forge(run)
	check(not cf["ok"] and str(cf["code"]) == "PR8_DISABLED", "장비 강화 비활성: can_forge → PR8_DISABLED")
	var coins0: int = rr.coins_of(run)
	var fg: Dictionary = rr.forge_gear(run, eid)
	check(not fg["ok"] and has_code(fg, "PR8_DISABLED") and rr.coins_of(run) == coins0, "강화 비활성: forge_gear → PR8_DISABLED · 동전·경험 불변")
	# 데이터·함수는 삭제하지 않음
	check(rr.apply_absorb(_gear("sword"), rr.make_drop(1, "bow"))["xp"] == 1, "apply_absorb 함수·데이터는 안전 정리에 남아 있음(진입만 막음)")
	check(int(rr.tavern["forge_cost"]) == 10 and int(rr.tavern["forge_limit"]) == 2, "강화 데이터(비용·한도) 보존")


# ───────────────────────── 7. 보호막 상한 · 공통 이벤트 버스 ─────────────────────────

func _t_bus_and_shields() -> void:
	# grant_shield cap 직접
	var su: Dictionary = {"shield": 0, "shield_expires_at": 0}
	check(rr.rules.grant_shield(su, 100, 60, 10, 20) and int(su["shield"]) == 20 and int(su["shield_expires_at"]) == 70, "grant_shield: 상한 20 초과분 잘림(100 → 20)")
	check(not rr.rules.grant_shield(su, 15, 60, 20, 20) and int(su["shield"]) == 20, "grant_shield: 잔량보다 작은 보호막은 무시(잔량 유지)")
	su["shield"] = 5
	check(rr.rules.grant_shield(su, 12, 60, 30, 20) and int(su["shield"]) == 12 and int(su["shield_expires_at"]) == 90, "grant_shield: 잔량보다 큰 새 보호막은 상한 이하로 교체(5 → 12)")
	check(rr.rules.grant_shield(su, 50, 60, 40, 20) and int(su["shield"]) == 20 and int(su["shield_expires_at"]) == 100, "grant_shield: 상한 초과 새 보호막은 20으로 잘려 교체")
	# 러너 보호막 hook — 실제 증가분만
	var r = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 7)   # max_hp 100 → cap 20
	var u: Dictionary = r.get_unit("a1")
	r._grant_shield(u, 12, 60, null, "test")
	check(int(u["shield"]) == 12 and hooks(r, "on_shield_gained").size() == 1 and int(hooks(r, "on_shield_gained")[0]["payload"]["amount"]) == 12, "보호막 12: on_shield_gained(증가분 12)")
	r._grant_shield(u, 30, 60, null, "test")   # cap 20 → 20, 증가분 8
	check(int(u["shield"]) == 20 and hooks(r, "on_shield_gained").size() == 2 and int(hooks(r, "on_shield_gained")[1]["payload"]["amount"]) == 8, "보호막 30(상한 20): 12 → 20 · on_shield_gained(증가분 8)")
	var h_n: int = hooks(r, "on_shield_gained").size()
	r._grant_shield(u, 25, 60, null, "test")   # 이미 상한 → 증가 0
	check(int(u["shield"]) == 20 and hooks(r, "on_shield_gained").size() == h_n, "이미 상한이면 실제 증가 0 → on_shield_gained 없음")
	# 보호막 파괴 hook vs 만료
	var r2 = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 7)
	var u2: Dictionary = r2.get_unit("a1")
	var en: Dictionary = r2.get_unit("e_1_1")
	r2._grant_shield(u2, 10, 500, null, "test")
	r2._apply_hit(en, u2, 4, 4, null, "enemy_basic")   # 보호막만 감소
	check(hooks(r2, "on_shield_broken").is_empty() and hooks(r2, "on_damage_taken").is_empty() and int(u2["hp"]) == 100, "보호막이 흡수한 피해는 on_damage_taken 없음 · 남은 보호막 6")
	r2._apply_hit(en, u2, 10, 10, null, "enemy_basic")   # 보호막 6 → 0, hp -4
	check(hooks(r2, "on_shield_broken").size() == 1 and hooks(r2, "on_damage_taken").size() == 1, "보호막 파괴 → on_shield_broken + HP 피해 → on_damage_taken")
	check(int(hooks(r2, "on_shield_broken")[0]["actor_id"] if hooks(r2, "on_shield_broken")[0]["actor_id"] != null else "") == 0 or str(hooks(r2, "on_shield_broken")[0]["actor_id"]) == "a1", "on_shield_broken: 보호막 주인(a1)이 actor")
	var r3 = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 7)
	var u3: Dictionary = r3.get_unit("a1")
	r3._grant_shield(u3, 10, 1, null, "test")   # tick 0 + 1 → tick 1 만료
	r3.tick = 0
	r3.step_tick()
	check(int(u3["shield"]) == 0 and hooks(r3, "on_shield_broken").is_empty() and hooks(r3, "on_shield_gained").size() == 1, "보호막 만료(shield_expire)는 파괴가 아님 → on_shield_broken 없음")
	# 이벤트 버스 8훅: 4소질 파티 실제 전투
	var party: Array = [
		unit_msg(unit("a1", "combat_sense", "cautious", "sword"), "F1"),
		unit_msg(unit("a2", "mana_affinity", "empath", "staff"), "B1"),
		unit_msg(unit("a3", "tough_body", "coward", "shield"), "F2"),
		unit_msg(unit("a4", "life_affinity", "greedy", "bow"), "B2"),
	]
	var r4 = mk(party, "frost_02", 11)
	check(r4._pr8, "PR8 파티(소질 있음) → 이벤트 버스 켜짐")
	r4.run_to_end()
	var seen: Dictionary = {}
	for h in r4.hook_log:
		seen[str(h["hook"])] = true
	for hname in HOOKS:
		check(seen.has(hname), "이벤트 버스 훅 발생: %s" % hname)
	var order_ok: bool = true
	var prev_tick: int = -1
	var prev_act: int = -1
	for h in r4.hook_log:
		if int(h["tick"]) < prev_tick or (int(h["tick"]) == prev_tick and int(h["action_order"]) < prev_act):
			order_ok = false
		prev_tick = int(h["tick"])
		prev_act = int(h["action_order"])
	check(order_ok, "hook_log: 발생 순서(틱·행동 순서 비감소)로 기록")
	# 한 기본 공격의 훅 순서: on_damage_taken → on_attack_hit → (2회째) talent_trigger → 보너스 피해 on_damage_taken → on_bonus_damage
	var seq: Array = []
	for h in r4.hook_log:
		if int(h["tick"]) == 30 and str(h["action_order"]) == str(r4.hook_log[0]["action_order"]) or false:
			pass
	# a1 전투 감각: 30틱 첫 기본 적중 (이웃/성향 영향 없는 훅만 추림)
	var r5 = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 7)
	r5.run_to_end()
	var h5: Array = r5.hook_log
	var seq5: Array = []
	for h in h5.slice(0, 8):
		seq5.append("%s:%s" % [h["hook"], str(h["actor_id"]) if h["actor_id"] != null else "-"])
	check(seq5[0] == "on_damage_taken:e_1_1" and seq5[1] == "on_attack_hit:a1", "기본 공격 1회: on_damage_taken(대상) → on_attack_hit(공격자) (%s)" % str(seq5))
	check(seq5[2] == "on_damage_taken:a1" and seq5[3] == "on_attack_hit:e_1_1", "적 기본 공격: on_damage_taken(a1) → on_attack_hit(적)")
	# 2회째 기본 적중(PR9: 52틱 2R 재공격)에서 추가 피해
	var seq60: Array = []
	for h in h5:
		if int(h["tick"]) == 52 and str(h["action_order"]) == str(h5[4]["action_order"]):
			seq60.append("%s:%s" % [h["hook"], str(h["actor_id"]) if h["actor_id"] != null else "-"])
	check(seq60.size() == 4 and seq60[0].begins_with("on_damage_taken:e_1_1") and seq60[1] == "on_attack_hit:a1" and seq60[2].begins_with("on_damage_taken:e_1_1") and seq60[3] == "on_bonus_damage:a1", "2회째 적중: 기본 피해 → on_attack_hit → 추가 피해 on_damage_taken → on_bonus_damage (%s)" % str(seq60))
	# bonus_damage 는 기본 공격 미판정: on_attack_hit 을 내지 않고, 적의 마력 표식도 소모하지 않는다
	var r6 = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 7)
	var en6: Dictionary = r6.get_unit("e_1_1")
	en6["mana_mark"] = true
	var ah_before: int = hooks(r6, "on_attack_hit").size()
	r6._apply_hit(r6.get_unit("a1"), en6, 10, 10, null, "bonus_damage", {"source": "test"})
	check(hooks(r6, "on_attack_hit").size() == ah_before and hooks(r6, "on_bonus_damage").size() == 1, "추가 피해(bonus_damage): on_attack_hit 없이 on_bonus_damage 만")
	check(bool(en6["mana_mark"]) == true, "추가 피해는 기본 공격이 아니므로 마력 표식을 소모하지 않음")


# ───────────────────────── 8. 소질 4종 ─────────────────────────

func _t_talents() -> void:
	# ── 전투 감각: 기본 공격 2회 적중마다 같은 대상에게 기본 공격 피해량 50% 추가 피해 ──
	var r = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 7)
	var u: Dictionary = r.get_unit("a1")
	var en: Dictionary = r.get_unit("e_1_1")
	# 1회째 적중(30틱)은 발동 없음, 2회째(60틱) 발동
	var t30: int = 0
	var guard: int = 0
	var first_trig: Dictionary = {}
	var basic_hits: int = 0
	var bonus_events: Array = []
	while not r.finished and guard < 400 and bonus_events.size() < 5:
		r.step_tick()
		guard += 1
		for e in r.events:
			if int(e["tick"]) != r.tick:
				continue
			if e["event_type"] == "damage" and e["actor_id"] == "a1" and e["outcome"] == "basic":
				basic_hits += 1
			if e["event_type"] == "damage" and e["outcome"] == "bonus_damage":
				bonus_events.append(e)
	check(bonus_events.size() >= 3, "전투 감각: 추가 피해 발생 (%d회)" % bonus_events.size())
	var trigs: Array = evs(r, "talent_trigger")
	check(trigs.size() >= 3 and str(trigs[0]["payload"]["talent_id"]) == "combat_sense" and str(trigs[0]["payload"]["effect"]) == "bonus_damage", "전투 감각: talent_trigger(소질 발동) 기록")
	var b0: Dictionary = bonus_events[0]
	check(str(b0["actor_id"]) == "a1" and str(b0["target_id"]) == "e_1_1" and int(b0["tick"]) == 52, "전투 감각(PR9): 2회째 적중한 52틱(2R 재공격)에 같은 대상(e_1_1)에게 추가 피해")
	var trig0: Dictionary = trigs[0]
	check(int(trig0["raw_coeff_or_fixed"]) == int(b0["damage"]) and int(b0["damage"]) == CoreRules.fdiv(int(trig0["payload"]["base_damage"]) * 75, 100) and int(trig0["payload"]["base_damage"]) > 0 and int(trig0["payload"].get("pct", 0)) == 75, "전투 감각(PR9): 2R 후속·재공격 추가타 = 기본 피해 50%%+후속 25%%=75%% (%d = floor(%d×75/100))" % [int(b0["damage"]), int(trig0["payload"]["base_damage"])])
	# 기본 공격 횟수에 포함되지 않음: 기본 적중 수와 무관하게 발동은 기본 적중 2회마다 1번
	var r_a = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 7)
	r_a.run_to_end()
	var n_basic_a: int = 0
	for e in r_a.events:
		if e["event_type"] == "damage" and e["actor_id"] == "a1" and e["outcome"] == "basic":
			n_basic_a += 1
	check(evs(r_a, "talent_trigger").size() == n_basic_a / 2, "전투 감각: 발동 수 = 기본 공격 적중 수/2 (%d = %d/2) — 추가 피해는 횟수에 미포함" % [evs(r_a, "talent_trigger").size(), n_basic_a])
	# 스킬 적중은 기본 공격 횟수에 포함되지 않는다
	var r_sk = mk([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 7)
	r_sk.run_to_end()
	var sk_hits: int = 0
	var basic_hits_sk: int = 0
	for e in r_sk.events:
		if e["event_type"] == "damage" and e["actor_id"] == "a1":
			if e["outcome"] == "skill":
				sk_hits += 1
			elif e["outcome"] == "basic":
				basic_hits_sk += 1
	var streak_a1: int = int(r_sk.get_unit("a1")["hit_streak"])
	check(sk_hits >= 1 and streak_a1 == basic_hits_sk and evs(r_sk, "talent_trigger").size() == basic_hits_sk / 2, "전투 감각: 스킬 적중(%d회)은 누적 횟수에 안 들어감 — 누적 %d = 기본 적중 %d · 발동 %d" % [sk_hits, streak_a1, basic_hits_sk, evs(r_sk, "talent_trigger").size()])

	# ── 마력 감응: 기본 공격 2회 적중마다 마력 표식(다음 기본 공격 +25%, 중첩 불가) ──
	var rm = mk([unit_msg(unit("a1", "mana_affinity", "", "staff"), "F1")], "frost_02", 7)   # E2: 적 2명
	var em: Dictionary = rm.get_unit("e_2_1")
	var applied: Array = []
	var consumed: Array = []
	guard = 0
	while not rm.finished and guard < 300 and consumed.size() < 1:
		rm.step_tick()
		guard += 1
	for e in rm.events:
		if e["event_type"] == "mark_applied":
			applied.append(e)
		elif e["event_type"] == "mark_consumed":
			consumed.append(e)
	check(applied.size() >= 1 and int(applied[0]["tick"]) == 22 and str(applied[0]["payload"].get("source", "")).find("mana_affinity") >= 0, "마력 감응(PR9): 1R 지팡이 충전(22틱)의 선제 마력 표식 신규 부여 (t=%d)" % (int(applied[0]["tick"]) if applied.size() > 0 else -1))
	check(consumed.size() >= 1, "마력 감응: 다음 기본 공격에서 마력 표식 소모(mark_consumed)")
	var ce: Dictionary = consumed[0]
	check(ce.has("payload") and int(ce["payload"]["damage"]) == CoreRules.fdiv(int(ce["payload"]["base_damage"]) * 125, 100) and int(ce["payload"]["base_damage"]) > 0, "마력 표식: 다음 기본 공격 피해 +25%% (base %d → %d)" % [int(ce["payload"].get("base_damage", 0)), int(ce["payload"].get("damage", 0))])
	# 소모된 공격의 damage 이벤트 값이 증가한 값과 같다
	var hit_after: Array = rm.events.filter(func(e): return e["event_type"] == "damage" and e["outcome"] == "basic" and int(e["tick"]) == int(ce["tick"]) and e["actor_id"] == "a1")
	check(hit_after.size() == 1 and int(hit_after[0]["damage"]) == int(ce["payload"]["damage"]), "마력 표식 소모 공격의 실제 피해 = 증가된 값")
	# 표식은 중첩 불가: 이미 표식이 있으면 새 부여(이벤트) 없음
	var rm2 = mk([unit_msg(unit("a1", "mana_affinity", "", "staff"), "F1")], "frost_01", 7)
	var em2: Dictionary = rm2.get_unit("e_1_1")
	rm2._talent_apply_mark(rm2.get_unit("a1"), "mana_affinity", "e_1_1")
	var ma1: int = evs(rm2, "mark_applied").size()
	rm2._talent_apply_mark(rm2.get_unit("a1"), "mana_affinity", "e_1_1")
	check(bool(em2["mana_mark"]) == true and evs(rm2, "mark_applied").size() == ma1, "마력 표식 중첩 불가: 이미 있으면 신규 부여 이벤트 없음")
	# 스킬 피해에는 마력 표식 보너스가 붙지 않는다(다음 '기본 공격'만)
	var rm3 = mk([unit_msg(unit("a1", "mana_affinity", "", "staff"), "F1")], "frost_01", 7)
	var em3: Dictionary = rm3.get_unit("e_1_1")
	em3["mana_mark"] = true
	var before_sk: int = rm3.events.size()
	rm3._cast_skill(rm3.get_unit("a1"))
	var sk_dmg: Array = []
	for i in range(before_sk, rm3.events.size()):
		if rm3.events[i]["event_type"] == "damage" and rm3.events[i]["outcome"] == "skill":
			sk_dmg.append(rm3.events[i])
	var exp_sk: int = CoreRules.fdiv(8 * 225 * 108 * 100 * 100 * 100, 10000000000)
	check(sk_dmg.size() == 1 and int(sk_dmg[0]["damage"]) == exp_sk and bool(em3["mana_mark"]) == true, "마력 표식은 스킬 피해·스킬 적중에 소모/적용되지 않음 (스킬 피해 %d)" % exp_sk)

	# ── 강인한 체질: 전투 중 최초 HP 피해를 받으면 최대 HP 20% 보호막 ──
	var rt = mk([unit_msg(unit("a1", "tough_body", "", "sword"), "F1")], "frost_01", 7)
	var ut: Dictionary = rt.get_unit("a1")
	check(int(ut["max_hp"]) == 100 and int(ut["shield"]) == 0, "강인한 체질: 시작 보호막 없음(전사) · 최대 HP 100")
	var first_hp_tick: int = -1
	var hp_drops: int = 0
	guard = 0
	while not rt.finished and guard < 400 and first_hp_tick < 0:
		var hp_before: int = int(ut["hp"])
		var sh_before: int = int(ut["shield"])
		rt.step_tick()
		guard += 1
		if int(ut["hp"]) < hp_before:
			hp_drops += 1
			if first_hp_tick < 0:
				first_hp_tick = rt.tick
				check(int(ut["shield"]) == 20, "강인한 체질: 최초 HP 피해(%d틱) 직후 최대 HP 20%% 보호막 20" % rt.tick)
	check(first_hp_tick > 0 and hp_drops == 1, "강인한 체질: 최초 HP 피해에서 발동")
	var tt: Array = evs(rt, "talent_trigger").filter(func(e): return str(e["payload"]["effect"]) == "first_hp_shield")
	check(tt.size() == 1 and int(tt[0]["tick"]) == first_hp_tick, "강인한 체질: talent_trigger(first_hp_shield) 1회")
	# 이후 HP 피해에는 다시 발동하지 않는다 (보호막 상한 덕에 1회뿐)
	ut["shield"] = 0
	rt._apply_hit(rt.get_unit("e_1_1"), ut, 5, 5, null, "enemy_basic")
	var tt2: Array = evs(rt, "talent_trigger").filter(func(e): return str(e["payload"]["effect"]) == "first_hp_shield")
	check(tt2.size() == 1 and int(ut["shield"]) == 0, "강인한 체질: 두 번째 HP 피해에는 발동하지 않음(전투 중 1회)")
	# 보호막에 막힌 피해(HP 피해 0)는 최초 HP 피해가 아니다
	var rt2 = mk([unit_msg(unit("a1", "tough_body", "", "sword"), "F1")], "frost_01", 7)
	var ut2: Dictionary = rt2.get_unit("a1")
	rt2._grant_shield(ut2, 10, 60, null, "test")
	var hp0: int = int(ut2["hp"])
	rt2._apply_hit(rt2.get_unit("e_1_1"), ut2, 4, 4, null, "enemy_basic")
	check(int(ut2["hp"]) == hp0 and int(ut2["shield"]) == 6 and evs(rt2, "talent_trigger").is_empty(), "강인한 체질: 보호막이 흡수한 피해(HP 피해 0)는 발동 조건이 아님")
	rt2._apply_hit(rt2.get_unit("e_1_1"), ut2, 10, 10, null, "enemy_basic")   # 보호막 6 소진 + hp -4
	var tt2h: Array = evs(rt2, "talent_trigger").filter(func(e): return str(e["payload"]["effect"]) == "first_hp_shield")
	var tt2c: Array = evs(rt2, "talent_trigger").filter(func(e): return str(e["payload"]["effect"]) == "counter")
	check(tt2h.size() == 1 and int(ut2["shield"]) == 20, "강인한 체질: 보호막이 깨지며 HP 피해 → 최대 HP 20% 보호막 20 생성 (남은 보호막 0에서)")
	check(tt2c.size() == 1 and evs(rt2, "damage").filter(func(e): return str(e["outcome"]) == "counter").size() == 1, "강인한 체질(PR9): 보호막을 두르고 그 공격자에게 보호막 반격(추가타, 피해 %) %d)" % int(tt2c[0]["raw_coeff_or_fixed"]))
	check(hooks(rt2, "on_shield_gained").size() == 2 and int(hooks(rt2, "on_shield_gained")[1]["payload"]["amount"]) == 20, "강인한 체질 보호막: on_shield_gained 실제 증가분 20")
	# 이미 보호막이 남은 상태에서 발동되면 상한(20)까지만 실제 증가한다
	var rt3 = mk([unit_msg(unit("a1", "tough_body", "", "sword"), "F1")], "frost_01", 7)
	var ut3: Dictionary = rt3.get_unit("a1")
	ut3["shield"] = 14
	rt3._talent_tough_body(ut3, "tough_body", {"pct": 20})
	check(int(ut3["shield"]) == 20 and int(hooks(rt3, "on_shield_gained")[0]["payload"]["amount"]) == 6, "강인한 체질: 남은 보호막 14 + 20% → 상한 20까지만 실제 증가 6")

	# ── 생명 감응: 기본 공격 2회 적중마다 자신의 최대 HP 15% 회복 ──
	var rl = mk([unit_msg(unit("a1", "life_affinity", "", "bow"), "F1")], "frost_01", 7)
	var ul: Dictionary = rl.get_unit("a1")
	check(int(ul["max_hp"]) == 90, "생명 감응(궁수): 최대 HP 90")
	# 일부러 HP를 깎아 두고 2회째 기본 적중(44틱)에서 회복 확인
	ul["hp"] = 40
	var healed_ev: Array = []
	guard = 0
	while not rl.finished and guard < 100 and healed_ev.is_empty():
		rl.step_tick()
		guard += 1
		for e in rl.events:
			if e["event_type"] == "heal" and e["outcome"] == "talent":
				healed_ev.append(e)
	check(healed_ev.size() >= 1 and int(healed_ev[0]["tick"]) == 46, "생명 감응(PR9): 2회째 기본 적중(46틱 2R 후속 사격)에 자기 회복")
	var he0: Dictionary = healed_ev[0]
	check(int(he0["payload"]["amount"]) == CoreRules.fdiv(90 * 15, 100) and int(he0["payload"]["healed"]) == 13, "생명 감응: 최대 HP 15%% = floor(90×15/100)=13 회복")
	check(int(he0["raw_coeff_or_fixed"]) == 13 and str(he0["actor_id"]) == "a1" and str(he0["target_id"]) == "a1", "생명 감응: 자신이 회복 대상 (raw=%d %s→%s)" % [int(he0["raw_coeff_or_fixed"]), str(he0["actor_id"]), str(he0["target_id"])])
	check(hooks(rl, "on_heal").size() >= 1 and int(hooks(rl, "on_heal")[0]["payload"]["healed"]) == 13, "생명 감응: on_heal 훅(실제 회복량)")
	# 만피면 실제 회복 0 → heal 이벤트 없음
	var rl2 = mk([unit_msg(unit("a1", "life_affinity", "", "bow"), "F1")], "frost_01", 7)
	guard = 0
	var full_heal_ev: int = 0
	while not rl2.finished and rl2.tick < 50:   # PR9: 적 첫 공격이 15틱에 오므로 만피를 유지한 채 2회째 적중(46틱)까지
		rl2.step_tick()
		guard += 1
		var u2: Dictionary = rl2.get_unit("a1")
		u2["hp"] = int(u2["max_hp"])
	for e in rl2.events:
		if e["event_type"] == "heal" and e["outcome"] == "talent":
			full_heal_ev += 1
	check(int(rl2.get_unit("a1")["hit_streak"]) == 2 and full_heal_ev == 0 and evs(rl2, "talent_trigger").is_empty(), "생명 감응: 만피일 때 실제 회복 0 → 이벤트·훅 없음 (적중 %d회)" % int(rl2.get_unit("a1")["hit_streak"]))


# ───────────────────────── 9. 전체 런 흐름 ─────────────────────────

func _t_run_flow() -> void:
	var p: Dictionary = rr.new_profile()
	var run: Dictionary = rr.start_run(p, 123)["run"]
	var guard: int = 0
	while str(run["phase"]) != "END" and guard < 40:
		guard += 1
		match str(run["phase"]):
			"START_DRAFT":
				var r: Dictionary = rr.choose_start(run, str(run["pending_candidates"][0]["entity_id"]))
				check(r["ok"], "흐름: 시작 후보 확정")
			"PREPARE":
				rr.auto_place(run)
				check(rr.validate_run(run).is_empty(), "흐름: 준비 단계 런 검증(e=%d)" % int(run["e"]))
				var pl: Dictionary = rr.play_battle(run)
				check(pl["ok"], "흐름: 전투 재생(e=%d)" % int(run["e"]))
				var fb: Dictionary = rr.finish_battle(p, run, str(pl["result"]), pl["runner"].events)
				check(fb["ok"], "흐름: 전투 결과 반영(e=%d · %s)" % [int(run["e"]), str(pl["result"])])
			"REWARD":
				if str(run["reward_step"]) == "LOOT":
					var eid: String = str(run["roster"][0]["entity_id"])
					var cl: Dictionary = rr.claim_loot(run, eid, "replace")
					check(cl["ok"], "흐름: 전리품 교체")
				else:
					var acted: bool = false
					if rr.can_recruit(run) and rr.can_recruit_now(run)["ok"]:
						acted = rr.recruit(run, str(run["pending_candidates"][0]["entity_id"]))["ok"]
					if not acted:
						acted = rr.train(run, str(run["roster"][0]["entity_id"]))["ok"]
					check(acted, "흐름: 영입 또는 단련")
			_:
				break
	check(str(run["phase"]) == "END" and bool(run["settled"]) and rr.validate_run(run).is_empty(), "흐름: 8전투 끝 정산 완료 · 최종 런 검증 통과 (outcome=%s)" % str(run.get("outcome", "")))
	check(int(run["cleared_count"]) >= 1, "흐름: 클리어 수 기록")
	var any_mastery: bool = false
	for u in run["roster"]:
		for w in WEAPONS:
			if int(u["mastery"][w]) > 0:
				any_mastery = true
	check(any_mastery, "흐름: 승리한 출전 캐릭터의 무기 숙련이 기록됨")


# ───────────────────────── 10. 결정론 ─────────────────────────

func _t_determinism() -> void:
	var party: Array = [unit_msg(unit("a1", "combat_sense", "cautious", "sword"), "F1"),
		unit_msg(unit("a2", "mana_affinity", "empath", "staff"), "B1"),
		unit_msg(unit("a3", "tough_body", "coward", "shield"), "F2"),
		unit_msg(unit("a4", "life_affinity", "greedy", "bow"), "B2")]
	var a = mk(party, "frost_02", 11)
	a.run_to_end()
	var b = mk(party, "frost_02", 11)
	b.run_to_end()
	check(a.result == b.result and a.tick == b.tick and a.events.size() == b.events.size() and a.hook_log.size() == b.hook_log.size(), "결정론: 같은 시드 → 같은 결과·틱·이벤트·훅 수 (%s · %d틱 · %d)" % [a.result, a.tick, a.events.size()])
	check(var_to_str(a.events) == var_to_str(b.events) and var_to_str(a.hook_log) == var_to_str(b.hook_log), "결정론: 이벤트·훅 로그 완전 일치")
	# 데이터 사본으로 무기 스탯·소질 수치 주도 확인
	var d2: Dictionary = d.duplicate(true)
	d2["pr8"]["talents"][0]["effect"]["pct"] = 80
	var r2 = Runner.new(d2)
	r2.setup([unit_msg(unit("a1", "combat_sense", "", "sword"), "F1")], "frost_01", 0, 7, {})
	r2.run_to_end()
	var be: Array = r2.events.filter(func(e): return e["event_type"] == "damage" and e["outcome"] == "bonus_damage")
	var bt: Array = r2.events.filter(func(e): return e["event_type"] == "talent_trigger")
	check(be.size() >= 1 and int(bt[0]["payload"].get("pct", 0)) == 105 and int(be[0]["damage"]) == CoreRules.fdiv(int(bt[0]["payload"]["base_damage"]) * 105, 100), "데이터 주도: 전투 감각 pct 80(+PR9 2R 후속 25)으로 바꾸면 추가 피해도 105%로 계산")


# ───────────────────────── 11. UI: 드래프트 · 준비(소질·역할·2슬롯) ─────────────────────────

func _t_ui_draft_prep() -> void:
	_cleanup()
	var b = _make_board(null)
	await process_frame
	b.show_title()
	await process_frame
	b.find_button("게임 시작").pressed.emit()
	check(b.screen == "DRAFT" and b.cand_buttons.size() == 3, "UI 흐름(PR8-c): 타이틀 → 로비 건너뛰고 시작 후보 3장")
	b.run = null
	b.start_new_run(42)
	await process_frame
	check(b.screen == "DRAFT" and b.cand_buttons.size() == 3, "UI 흐름: 새 원정 → 시작 후보 3장")
	var cands: Array = b.run["pending_candidates"]
	var c0: Dictionary = cands[0]
	var draft_txt: String = _joined(b)
	check(draft_txt.find(str(dd_label(c0["talent_id"]))) >= 0 and draft_txt.find(str(c0["name"])) >= 0, "시작 후보 카드(PR8-c): 랜덤 이름·소질 표시")
	check(draft_txt.find(ROLE_LABEL[str(c0["class_id"])]) < 0 and draft_txt.find("[무기 ") < 0 and draft_txt.find("[장신구 ") < 0, "시작 후보 카드(PR8-c): 직업·무기·장신구 숨김")
	var cid: String = str(c0["entity_id"])
	b.cand_buttons[cid]["button"].pressed.emit()
	await process_frame
	check(b.cand_selected == cid, "후보 카드 선택")
	b.confirm_start()
	await process_frame
	check(b.screen == "PREP" and b.run["roster"].size() == 1, "시작 확정 → 준비 화면")
	var u: Dictionary = b.run["roster"][0]
	var u_txt: String = _joined(b)
	check(u_txt.find("앞") >= 0 and u_txt.find("숙련 0승") < 0, "준비 화면(PR8-b 대청소): 대원 칩에 소질·배치 표시 · 숙련은 클릭 전에는 안 보임")
	# 대원을 클릭하기 전에는 정보 카드가 숨겨져 있다(평소 깔끔)
	check(b.card_panel != null and not b.card_panel.visible and b._info.text == b.T("pr8_card_hint"), "준비 화면: 선택 전에는 정보 카드 숨김 + 한 줄 안내만")
	# 선택 → 고정 정보 카드: 소질 설명 · [무기][장신구] · 숙련 · 직업 · 전직 조건 힌트(이름 숨김)
	b.select_entity(str(u["entity_id"]))
	await process_frame
	check(b.card_panel.visible and b.card_title.visible, "대원 클릭 → 고정 정보 카드 1칸 열림(%s)" % b.card_title.text)
	check(b._info.text.find("소질 ") >= 0 and b._info.text.find("직업 ") >= 0, "선택 상세: 소질·직업 줄")
	check(b._info.text.find("[무기 ") >= 0 and b._info.text.find("[장신구 없음]") >= 0, "선택 상세: [무기 X] [장신구 없음] 2슬롯")
	check(b._info.text.find("숙련 0승") >= 0, "선택 상세: 무기 숙련 0승")
	check(b._info.text.find("성향 ") >= 0, "선택 상세: 성향 표시")
	check(b.swap_button != null and b.swap_button.text == "무기 맞바꾸기" and b.acc_button != null and b.acc_button.text == "장신구 바꾸기", "카드 안: 무기 맞바꾸기 · 장신구 바꾸기 버튼")
	var v: UnitView = b.views[str(u["entity_id"])]
	check(v.sprite_path() == UnitView.role_sprite_path_for(str(u["class_id"])), "준비 타일: 역할 도트(%s)" % v.sprite_path().get_file())
	check(v.is_clean_look() and not v._name_label.visible and not v._class_badge.visible and not v._weapon_badge.visible and v._hp_bar.visible and v._hp_bar.size.y == 8.0, "준비 타일(PR8-b 대청소): 이름·배지 숨김 · 그림자·얇은 HP 바만")
	check(v.class_badge_value() == ROLE_LABEL[str(u["class_id"])].substr(0, 1), "준비 타일: 직업 배지 값 1글자(%s) — 표시는 대청소로 숨김" % v.class_badge_value())
	check(v.weapon_badge_value() == str(d["weapons"].filter(func(w): return w["id"] == str(u["gear"]["weapon_id"]))[0]["label"]).substr(0, 1), "준비 타일: 무기 배지 값 1글자")
	check(b.edge_nodes.is_empty() and b.warn_nodes.is_empty(), "준비 화면(대청소): 연쇄 화살표·경고 pill 없음")
	b.queue_free()
	await process_frame


func dd_label(tid: String) -> String:
	for t in d["pr8"]["talents"]:
		if t["id"] == tid:
			return str(t["label"])
	return tid


# ───────────────────────── 12. UI: 무기 맞바꾸기 ─────────────────────────

func _t_ui_swap() -> void:
	_cleanup()
	var b = _make_board(null)
	await process_frame
	var pr: Array = started(42)
	var run: Dictionary = pr[1]
	run["roster"] = [
		unit("a_0001", "combat_sense", "cautious", "sword", 0),
		unit("a_0002", "mana_affinity", "empath", "bow", 0),
	]
	run["roster"][0]["mastery"]["sword"] = 2
	run["slots"] = {"F1": "a_0001", "F2": null, "F3": null, "B1": "a_0002", "B2": null, "B3": null}
	run["phase"] = "PREPARE"
	b.profile = pr[0]
	b.run = run
	b.show_prep()
	await process_frame
	check(b.views["a_0001"].class_badge_value() == "전" and b.views["a_0002"].class_badge_value() == "궁", "맞바꾸기 전: A 전사(전) · B 궁수(궁) — 배지 값")
	check(not b.views["a_0001"]._class_badge.visible and not b.views["a_0001"]._weapon_badge.visible and not b.views["a_0001"]._name_label.visible, "타일 배지·이름표는 숨김(대청소)")
	check(b.views["a_0001"].sprite_path().get_file() == "warrior.png" and b.views["a_0002"].sprite_path().get_file() == "ranger.png", "맞바꾸기 전: 스프라이트 전사/궁수")
	check(b.roster_buttons["a_0001"].text == "앞1 · 전투 감각" and b.roster_buttons["a_0002"].text == "뒤1 · 마력 감응", "맞바꾸기 전: 대원 칩 `배치 · 소질`")
	b.select_entity("a_0001")
	await process_frame
	check(b._info.text.find("직업 전사") >= 0 and b._info.text.find("소질 전투 감각") >= 0, "맞바꾸기 전: 정보 카드 '소질 · 직업'")
	check(b.swap_button != null and b.swap_button.text == "무기 맞바꾸기", "선택 후 무기 맞바꾸기 버튼")
	b.toggle_swap_mode()
	await process_frame
	check(b.swap_source_id == "a_0001" and b._banner.text == "무기를 바꿀 대원을 골라요" and b.swap_button.text == "무기를 바꿀 대원을 골라요", "맞바꾸기 모드: 안내 문구")
	b.select_entity("a_0002")     # 상대를 누르면 즉시 맞바꾸기
	await process_frame
	var ua: Dictionary = rr.unit_of(b.run, "a_0001")
	var ub: Dictionary = rr.unit_of(b.run, "a_0002")
	check(b.swap_source_id == "" and str(ua["gear"]["weapon_id"]) == "bow" and str(ub["gear"]["weapon_id"]) == "sword", "맞바꾸기 실행: A 활 · B 검")
	check(str(ua["class_id"]) == "archer" and str(ub["class_id"]) == "warrior" and ua["talent_id"] == "combat_sense" and ub["talent_id"] == "mana_affinity", "맞바꾸기 후: 역할만 바뀌고 소질은 그대로(A 궁수·B 전사)")
	check(int(ua["mastery"]["sword"]) == 2 and int(ua["mastery"]["bow"]) == 0 and int(ub["mastery"]["sword"]) == 0, "맞바꾸기 후: 숙련 기록은 캐릭터에 유지(A 검 2승)")
	check(b.views["a_0001"].class_badge_value() == "궁" and b.views["a_0002"].class_badge_value() == "전", "맞바꾸기 후 타일 배지 값: A 궁 · B 전")
	check(b.views["a_0001"].sprite_path().get_file() == "ranger.png" and b.views["a_0002"].sprite_path().get_file() == "warrior.png", "맞바꾸기 후 스프라이트: A 궁수 · B 전사")
	check(b.views["a_0001"].name_text() == "궁수 전투 감각" and b.views["a_0002"].name_text() == "전사 마력 감응", "맞바꾸기 후 타일 이름 값: 역할·소질 갱신(표시는 숨김)")
	check(b.message.find("무기 맞바꿈") >= 0 and b.message.find("궁수") >= 0 and b.message.find("전사") >= 0, "맞바꾸기 완료 안내: %s" % b.message)
	check(b.roster_buttons["a_0001"].text == "앞1 · 전투 감각" and b.roster_buttons["a_0002"].text == "뒤1 · 마력 감응", "맞바꾸기 후 칩은 그대로(소질·배치 불변)")
	check(b._info.text.find("직업 궁수") >= 0 and b._info.text.find("활 숙련 0승") >= 0, "맞바꾸기 후 상세: 직업 궁수 · 활 0승 (이전 검 2승은 캐릭터 기록으로 남음)")
	check(rr.validate_run(b.run).is_empty(), "맞바꾸기 후 런 검증 통과")
	# 칸 클릭으로도 맞바꾸기: 모드 켜고 다른 대원이 있는 칸 클릭 (맞바꾸기 뒤 선택은 원래 A 로 유지)
	b.toggle_swap_mode()
	await process_frame
	b.press_cell("B1")
	await process_frame
	check(str(rr.unit_of(b.run, "a_0001")["gear"]["weapon_id"]) == "sword" and str(rr.unit_of(b.run, "a_0002")["gear"]["weapon_id"]) == "bow", "칸 클릭으로 맞바꾸기: B1(a_0002)을 눌러 원래 무기로 복귀")
	# 선택된 채로 바로 전투 시작해도 무기 맞바꾸기 버튼이 남지 않는다(준비 화면 전용)
	if b.selected_id != "a_0001":
		b.select_entity("a_0001")
		await process_frame
	check(b.selected_id == "a_0001" and b.swap_button != null, "전투 시작 전: 선택·맞바꾸기 버튼 있음")
	b.start_battle()
	await process_frame
	check(b.screen == "BATTLE" and b.swap_button == null and b.swap_source_id == "", "전투 중에는 무기 맞바꾸기 버튼 없음(전투 시작 시 정리)")
	var swap_node = b._content.find_child("SwapButton", true, false)
	check(swap_node == null or not is_instance_valid(swap_node) or not (swap_node as Control).is_visible_in_tree(), "전투 시작 후 내부 버튼도 안 보임")
	b.queue_free()
	await process_frame


# ───────────────────────── 13. UI: 여관(전리품 교체만 · 강화 숨김 · 영입 후보) ─────────────────────────

func _t_ui_loot_pick() -> void:
	_cleanup()
	var b = _make_board(null)
	await process_frame
	var pr: Array = started(42)
	var run: Dictionary = pr[1]
	run["roster"] = [unit("a_0001", "combat_sense", "cautious", "sword", 0), unit("a_0002", "mana_affinity", "empath", "staff", 0)]
	run["slots"] = {"F1": "a_0001", "F2": null, "F3": null, "B1": "a_0002", "B2": null, "B3": null}
	run["e"] = 2
	run["phase"] = "REWARD"
	run["reward_step"] = "LOOT"
	run["pending_loot"] = rr.make_drop(1, "bow")
	run["pending_candidates"] = []
	b.profile = pr[0]
	b.run = run
	b.show_reward()
	await process_frame
	var txt: String = _joined(b)
	check(b.screen == "REWARD" and b.loot_buttons.has("a_0001"), "여관: 전리품 LOOT 화면")
	check(b.loot_buttons["a_0001"]["absorb"] == null and b.loot_buttons["a_0002"]["absorb"] == null, "PR8: 흡수 버튼 없음(비활성/숨김)")
	check(txt.find("흡수") < 0, "PR8: 화면 글자에 '흡수' 없음")
	check(txt.find("교체") >= 0 and b.loot_buttons["a_0001"]["replace"] != null, "PR8: 교체 버튼은 있음")
	# 교체 실행 → 역할 변경
	var cl: bool = b.claim("a_0001", "replace")
	await process_frame
	check(cl and str(rr.unit_of(b.run, "a_0001")["gear"]["weapon_id"]) == "bow" and str(rr.unit_of(b.run, "a_0001")["class_id"]) == "archer", "전리품 교체 후 역할 변경(활 → 궁수)")
	# RECRUIT_OR_TRAIN: 강화 숨김 · 후보 카드
	check(b.screen == "REWARD" and str(b.run["reward_step"]) == "RECRUIT_OR_TRAIN", "여관: 영입/단련 단계")
	var txt2: String = _joined(b)
	check(b.forge_panel == null and txt2.find("장비 강화") < 0 and txt2.find("강화") < 0, "PR8: 장비 강화 UI 숨김(패널·버튼 없음)")
	check(b.run["pending_candidates"].size() >= 1 and b.recruit_buttons.size() == b.run["pending_candidates"].size(), "여관: 영입 후보 카드")
	var c0: Dictionary = b.run["pending_candidates"][0]
	check(txt2.find(dd_label(c0["talent_id"])) >= 0 and txt2.find(ROLE_LABEL[str(c0["class_id"])]) >= 0, "영입 후보 카드: 소질·역할 표시")
	check(txt2.find("단련") >= 0 and b.train_buttons.size() == 2, "여관: 혼자 단련은 유지")
	b.queue_free()
	await process_frame


# ───────────────────────── 14. UI: 잿불 숲 전투(연출 스타일 · 소질 이벤트 · 결과) ─────────────────────────

func _t_ui_battle_ember() -> void:
	_cleanup()
	var b = _make_board(null)
	await process_frame
	var pr: Array = started(42)
	var run: Dictionary = pr[1]
	run["roster"] = [
		unit("a_0001", "combat_sense", "cautious", "sword", 0),
		unit("a_0002", "mana_affinity", "cautious", "staff", 0),
		unit("a_0003", "tough_body", "cautious", "shield", 0),
		unit("a_0004", "life_affinity", "cautious", "bow", 0),
	]
	run["slots"] = {"F1": "a_0001", "F2": "a_0003", "F3": null, "B1": "a_0002", "B2": "a_0004", "B3": null}
	run["e"] = 5
	run["phase"] = "PREPARE"
	b.profile = pr[0]
	b.run = run
	b.show_prep()
	await process_frame
	check(b._bg.texture.resource_path.ends_with("ember_forest_bg.png"), "잿불 숲(E5) 준비 배경 = ember_forest_bg.png")
	b.auto_place()
	await process_frame
	b.start_battle()
	await process_frame
	check(b.screen == "BATTLE" and b.runner != null, "잿불 숲 전투 시작")
	check(b._bg.texture.resource_path.ends_with("ember_forest_bg.png"), "잿불 숲 전투 배경")
	check(b._attack_style("a_0001") == "melee" and b._attack_style("a_0003") == "melee" and b._attack_style("a_0002") == "staff" and b._attack_style("a_0004") == "bow", "역할별 공격 연출: 전사·탱커 근접 돌진 · 마법사 구슬 · 궁수 화살")
	var steps: int = 0
	while b.screen == "BATTLE" and steps < 3000:
		if b.swap_prompt_open:
			b.choose_swap_keep()   # PR9: 1R 종료 1회 자리 교체는 기본 [그대로 진행]
		b.advance_ticks(10)
		steps += 10
	check(b.screen == "RESULT", "잿불 숲 전투: advance_ticks 로 끝까지 재생 (%d틱 · %s)" % [steps, b.outcome])
	check(int(b.seen_types.get("talent_trigger", 0)) >= 1, "전투 화면: 소질 발동(talent_trigger) 이벤트 소비")
	check(int(b.seen_types.get("mark_applied", 0)) >= 1 and int(b.seen_types.get("mark_consumed", 0)) >= 1, "전투 화면: 마력 표식 부여·소모 이벤트 소비")
	check(b.fx_count() <= P2R.FX_HARD_CAP, "전투 화면: 이펙트 노드 상한 이내 (%d)" % b.fx_count())
	b.queue_free()
	await process_frame


# ───────────────────────── 15. UI: 같은 열 3~4인 겹침 완화 ─────────────────────────

func _t_ui_crowd_layout() -> void:
	_cleanup()
	var b = _make_board(null)
	await process_frame
	var pr: Array = started(42)
	var run: Dictionary = pr[1]
	run["roster"] = [
		unit("a1", "combat_sense", "cautious", "sword", 0),
		unit("a2", "mana_affinity", "cautious", "staff", 0),
		unit("a3", "tough_body", "cautious", "shield", 0),
		unit("a4", "life_affinity", "cautious", "bow", 0),
	]
	# 앞열 3명(F1,F2,F3) + 뒷열 1명(B1) = 같은 열 3인 밀집
	run["slots"] = {"F1": "a1", "F2": "a2", "F3": "a3", "B1": "a4", "B2": null, "B3": null}
	run["e"] = 5
	run["phase"] = "PREPARE"
	b.profile = pr[0]
	b.run = run
	b.show_prep()
	await process_frame
	check(b._ally_column_crowded("F") and not b._ally_column_crowded("B"), "밀집 판정: 앞열 3명 = 붐빔 · 뒷열 1명 = 아님")
	var v1: UnitView = b.views["a1"]
	var v2: UnitView = b.views["a2"]
	var v3: UnitView = b.views["a3"]
	var v4: UnitView = b.views["a4"]
	check(v1.position.x == b._ally_pos("F1").x + P2R.CROWD_F_DX[0] and v2.position.x == b._ally_pos("F2").x + P2R.CROWD_F_DX[1] and v3.position.x == b._ally_pos("F3").x + P2R.CROWD_F_DX[2], "겹침 완화 좌표: 앞열 줄별 가로 엇갈림 (%s / %s / %s)" % [str(v1.position.x), str(v2.position.x), str(v3.position.x)])
	check(v1.position.y == b._ally_pos("F1").y and v2.position.y == b._ally_pos("F2").y and v3.position.y == b._ally_pos("F3").y, "겹침 완화: 발바닥 y(줄)는 그대로")
	check(v1.sprite_zoom() == P2R.CROWD_ZOOM and v2.sprite_zoom() == P2R.CROWD_ZOOM and v3.sprite_zoom() == P2R.CROWD_ZOOM, "겹침 완화: 붐비는 열 스프라이트 축소 %.2f배" % P2R.CROWD_ZOOM)
	check(v4.sprite_zoom() == 1.0 and v4.position.x == b._ally_pos("B1").x and v4.label_align() == "left", "겹침 완화: 붐비지 않은 열은 그대로(1.0배 · 기본 좌표)")
	check(v2.label_align() == "right" and v1.label_align() == "left" and v3.label_align() == "left", "겹침 완화: 붐비는 열 가운데 줄(2줄)만 이름·HP 바 오른쪽 정렬")
	check(v2._hp_bar.position.x == UnitView.TILE_W - 8.0 - UnitView.P2_HP_BAR_W and v2._hp_bar.position.y == UnitView.P2_HP_BAR_POS.y and v2._hp_bar.size == Vector2(UnitView.P2_HP_BAR_W, UnitView.P2_HP_BAR_H), "가운데 줄 HP 바: 오른쪽 정렬 · 크기 그대로")
	check(v2._name_label.position.x == UnitView.TILE_W - 6.0 - (UnitView.TILE_W - 84.0), "가운데 줄 이름: 오른쪽 정렬")
	# 시각적 분리 확인: 이웃한 두 줄의 몸통 중심 간 거리가 엇갈리기 전(0°)보다 커졌고, 이름·HP 바가 서로의 가로 영역을 줄였다
	var d12_before: float = Vector2(0, 70).length()
	var d12_after: float = Vector2(v2.position.x - v1.position.x, v2.position.y - v1.position.y).length()
	var d23_before: float = Vector2(0, 70).length()
	var d23_after: float = Vector2(v2.position.x - v3.position.x, v2.position.y - v3.position.y).length()
	check(d12_after > d12_before + 5.0 and d23_after > d23_before + 5.0, "겹침 완화: 이웃 줄 중심 간격 %.1f → %.1f / %.1f (대각 엇갈림)" % [d12_before, d12_after, d23_after])
	# 세로 간선 마커도 엇갈린 타일 사이 통로를 따른다 (마커와 타일 UI 겹침 없음)
	var p_vert: Vector2 = b._edge_point({"a": "F1", "b": "F2"})
	check(p_vert.x == minf(v1.position.x, v2.position.x) + P2R.EDGE_V_X, "세로 간선 마커: 엇갈린 두 타일의 왼쪽 기준 통로(x=%.1f)" % p_vert.x)
	# 전투 시작 후에도 같은 완화 유지 + Y-Sort 발바닥 y 순서 (배치 그대로 시작)
	b.start_battle()
	await process_frame
	check(b.views["a1"].sprite_zoom() == P2R.CROWD_ZOOM and b.views["a2"].label_align() == "right", "전투 화면에서도 겹침 완화 유지")
	var y_order_ok: bool = int(b.views["a1"].z_index) < int(b.views["a2"].z_index) and int(b.views["a2"].z_index) < int(b.views["a3"].z_index)
	check(y_order_ok, "전투 화면: Y-Sort z 순서 유지(앞줄 1→2→3)")
	b.queue_free()
	await process_frame
	# 2명 이하 열은 완화 미적용(종전 레이아웃 그대로)
	var b2 = _make_board(null)
	await process_frame
	var run2: Dictionary = started(42)[1]
	run2["roster"] = [unit("b1", "combat_sense", "cautious", "sword", 0), unit("b2", "mana_affinity", "cautious", "staff", 0)]
	run2["slots"] = {"F1": "b1", "F2": null, "F3": null, "B1": "b2", "B2": null, "B3": null}
	run2["phase"] = "PREPARE"
	b2.profile = started(42)[0]
	b2.run = run2
	b2.show_prep()
	await process_frame
	check(b2.views["b1"].position == b2._ally_pos("F1") and b2.views["b1"].sprite_zoom() == 1.0 and b2.views["b1"].label_align() == "left", "2명 이하 열: 완화 미적용 (기본 좌표·1.0배)")
	b2.queue_free()
	await process_frame
