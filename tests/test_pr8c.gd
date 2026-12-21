extends SceneTree
## 《오프클래스》 PR8-c — 시작 화면 단순화: 로비/노드 우회 · 시작 캐릭터 3장 중 1명 · 랜덤 이름 ·
## 후보 카드 최소 정보(이름·외형·소질·성향 + 호버 1줄 툴팁) · 랜덤 무기 들고 나오기 · 안내 문구 3줄 ·
## 검증 모드 동일 적 재도전 (헤드리스)
##
## 실행: godot --headless --path . --script res://tests/test_pr8c.gd
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` + exit 1)

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const Preview = preload("res://scripts/core/phase2_preview.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")
const UnitView = preload("res://scripts/ui/unit_view.gd")
const Rng = preload("res://scripts/core/phase2_rng.gd")

const P_PATH: String = "user://test_pr8c_profile.json"
const R_PATH: String = "user://test_pr8c_run.json"
const ROLE_OF_WEAPON: Dictionary = {"sword": "warrior", "shield": "tanker", "staff": "mage", "bow": "archer"}
const ROLE_LABEL: Dictionary = {"warrior": "전사", "tanker": "탱커", "mage": "마법사", "archer": "궁수"}
const W_LABEL: Dictionary = {"sword": "검", "bow": "활", "staff": "지팡이", "shield": "방패"}
const ACC_IDS: Array = ["life_amulet", "engrave_crystal", "resonance_ring", "rupture_stone", "revenge_emblem", "vampire_ring"]
const GUIDE_ACC: String = "장신구 1개 획득! 원하는 동료에게 장착하세요."
const GUIDE_SWAP: String = "무기를 맞바꾸면 다른 전직을 발견할 수 있습니다."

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
	_t_names()
	_t_simple_start()
	_t_verify_core()
	await _t_ui_start_3cards()
	await _t_ui_prep_guides()
	await _t_ui_first_battle_guide()
	await _t_ui_class_hint()
	await _t_ui_swap_and_weapon()
	await _t_ui_verify_retry()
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


func unit(id: String, talent: String, pers: String, weapon: String, slot: String = "", acc: String = "", unlocked: Array = []) -> Dictionary:
	return {"entity_id": id, "talent_id": talent, "personality_id": pers, "class_id": ROLE_OF_WEAPON[weapon], "k": 0,
		"gear": _gear(weapon), "accessory_id": acc, "mastery": {"sword": 0, "bow": 0, "staff": 0, "shield": 0}, "unlocked_classes": unlocked.duplicate(), "slot": slot}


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


func _profile_with(upgrades: Dictionary = {}, nodes: Dictionary = {}) -> Dictionary:
	var p: Dictionary = rr.new_profile()
	for k in upgrades.keys():
		p["upgrades"][k] = int(upgrades[k])
	for k in nodes.keys():
		p["node_ranks"][k] = int(nodes[k])
	return p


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


func _labels_of(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		out.append_array(_labels_of(c))
	return out


func _find_named(n: Node, node_name: String) -> Node:
	if n.name == node_name:
		return n
	for c in n.get_children():
		var r: Node = _find_named(c, node_name)
		if r != null:
			return r
	return null


func _all_views(b) -> Array:
	var out: Array = []
	for v in b.views.values():
		out.append(v)
	return out


func _cand_names(run: Dictionary) -> Array:
	var out: Array = []
	for c in run["pending_candidates"]:
		out.append(str(c.get("name", "")))
	return out


# ───────────────────────── 1. 데이터 계약 ─────────────────────────

func _t_data_contract() -> void:
	var v: Dictionary = V.validate(d)
	check(v["ok"], "데이터(PR8-c): 검증기 통과 %s" % str(v.get("errors", []).slice(0, 2)))
	var ut: Dictionary = d["ui_text"]
	check(str(ut.get("pr8_guide_accessory", "")) == GUIDE_ACC, "ui_text: 준비 화면 안내 `%s`" % GUIDE_ACC)
	check(str(ut.get("pr8_guide_swap", "")) == GUIDE_SWAP, "ui_text: 첫 전투 종료 안내 `%s`" % GUIDE_SWAP)
	check(str(ut.get("pr8_class_hint", "")) == "{t} · {w} 숙련 {n}/{req}", "ui_text: 전직 힌트 형식 `{t} · {w} 숙련 {n}/{req}` 유지")
	check(str(ut.get("pr8_draft_title", "")) == "함께 떠날 동료를 골라요", "ui_text: 단순 시작 후보 제목")
	var new_keys: Array = ["pr8_draft_title", "pr8_guide_accessory", "pr8_guide_swap", "pr8_roster_chip_name", "pr8_card_title_name",
		"pr8_cand_pers_line", "pr8_cand_talent_line", "pr8_cand_weapon_line",
		"pr8_pers_tip_sociopath", "pr8_pers_tip_empath", "pr8_pers_tip_coward", "pr8_pers_tip_greedy", "pr8_pers_tip_impulsive", "pr8_pers_tip_cautious"]
	var reg_ok: bool = true
	for k in new_keys:
		if not V.UI_TEXT_KEYS.has(k) or str(ut.get(k, "")) == "":
			reg_ok = false
	check(reg_ok, "검증기: PR8-c 새 ui_text 키 %d개 등록·문구 있음" % new_keys.size())
	# 활성 성향 6종 모두 1줄 툴팁
	var tips_ok: bool = true
	for p in d["personalities"]:
		if not bool(p.get("enabled", true)):
			continue
		var tk: String = "pr8_pers_tip_" + str(p["id"])
		if not ut.has(tk) or str(ut[tk]) == "" or str(ut[tk]).find("\n") >= 0:
			tips_ok = false
	check(tips_ok, "성향 6종: 1줄 툴팁 문구(줄바꿈 없음)")
	# 소질 4종 설명 1줄
	var tt_ok: bool = true
	for t in d["pr8"]["talents"]:
		if str(ut.get(str(t["desc_key"]), "")) == "" or str(ut[str(t["desc_key"])]).find("\n") >= 0:
			tt_ok = false
	check(tt_ok, "소질 4종: 1줄 설명 문구")
	# 이름 풀
	var pool: Array = d["pr8"].get("name_pool", [])
	var uniq: Dictionary = {}
	var pool_ok: bool = pool.size() >= 24
	for n in pool:
		if typeof(n) != TYPE_STRING or str(n).strip_edges() == "" or str(n).length() > 16 or uniq.has(str(n)):
			pool_ok = false
		uniq[str(n)] = true
	check(pool_ok and uniq.size() == pool.size(), "이름 풀: 짧은 이름 %d개 · 중복 없음" % pool.size())
	check(int(d["rng"].get("name_salt", 0)) > 0 and int(d["rng"]["name_salt"]) != int(d["rng"]["start_salt"]) and int(d["rng"]["name_salt"]) != int(d["rng"]["accessory_salt"]), "이름 전용 난수 솔트(name_salt) 분리")
	# 검증기: 이름 풀 중복·부족 거부
	var bad_dup: Dictionary = d.duplicate(true)
	bad_dup["pr8"]["name_pool"][1] = bad_dup["pr8"]["name_pool"][0]
	var e1: Array = V.validate(bad_dup).get("errors", [])
	check(e1.any(func(e): return str(e["code"]) == "DATA_DUP_ID" and str(e["path"]).find("name_pool") >= 0), "검증기: 이름 풀 중복 → DATA_DUP_ID")
	var bad_short: Dictionary = d.duplicate(true)
	bad_short["pr8"]["name_pool"] = ["레온", "루카"]
	var e2: Array = V.validate(bad_short).get("errors", [])
	check(e2.any(func(e): return str(e["code"]) == "DATA_COUNT" and str(e["path"]) == "pr8.name_pool"), "검증기: 이름 풀 부족 → DATA_COUNT")


# ───────────────────────── 2. 랜덤 이름 ─────────────────────────

func _t_names() -> void:
	var pool: Array = d["pr8"]["name_pool"]
	var p: Dictionary = rr.new_profile()
	var s1: Dictionary = rr.start_run(p, 42, "demo", true)
	var run: Dictionary = s1["run"]
	check(s1["ok"] and run["pending_candidates"].size() == 3, "이름: 단순 시작 후보 3명")
	var n1: Array = _cand_names(run)
	var all_in: bool = true
	for nm in n1:
		if not pool.has(nm):
			all_in = false
	check(all_in and n1[0] != n1[1] and n1[1] != n1[2] and n1[0] != n1[2], "이름: 후보 3명 모두 이름 풀에서 · 후보 내 중복 0 (%s)" % str(n1))
	# 같은 씨앗 → 같은 이름, 다른 씨앗 → 다른 이름
	var s2: Dictionary = rr.start_run(rr.new_profile(), 42, "demo", true)
	check(_cand_names(s2["run"]) == n1, "이름: 같은 씨앗 → 같은 후보 이름")
	var s3: Dictionary = rr.start_run(rr.new_profile(), 778, "demo", true)
	check(_cand_names(s3["run"]) != n1, "이름: 다른 씨앗 → 다른 후보 이름")
	# 이름은 소질·성향·무기와 무관 — 후보 튜플을 서로 바꿔도 이름 순서 그대로
	var runB: Dictionary = rr.start_run(rr.new_profile(), 42, "demo", true)["run"]
	var cs: Array = runB["pending_candidates"]
	var t0 = cs[0]["talent_id"]; var p0 = cs[0]["personality_id"]; var w0 = cs[0]["gear"]; var c0 = cs[0]["class_id"]
	cs[0]["talent_id"] = cs[1]["talent_id"]; cs[0]["personality_id"] = cs[1]["personality_id"]; cs[0]["gear"] = cs[1]["gear"]; cs[0]["class_id"] = cs[1]["class_id"]
	cs[1]["talent_id"] = cs[2]["talent_id"]; cs[1]["personality_id"] = cs[2]["personality_id"]; cs[1]["gear"] = cs[2]["gear"]; cs[1]["class_id"] = cs[2]["class_id"]
	cs[2]["talent_id"] = t0; cs[2]["personality_id"] = p0; cs[2]["gear"] = w0; cs[2]["class_id"] = c0
	for c in cs:
		c.erase("name")
	runB["name_state"] = Rng.new(int(runB["seed"]), int(d["rng"]["name_salt"])).state
	rr.assign_names(runB, cs, false)
	check(_cand_names(runB) == n1, "이름: 소질·성향·무기를 맞바꿔도 같은 이름 순서(독립 난수)")
	# 씨앗 1~120: 후보 3명 이름 항상 중복 0 · 이름 풀 안
	var bad: int = 0
	for sd in range(1, 121):
		var rn: Dictionary = rr.start_run(rr.new_profile(), sd, "demo", true)["run"]
		var nm: Array = _cand_names(rn)
		var uniq: Dictionary = {}
		for x in nm:
			if str(x) == "" or not pool.has(x) or uniq.has(x):
				bad += 1
			uniq[x] = true
	check(bad == 0, "이름: 씨앗 1~120 × 3명 모두 풀 안 · 중복 0")
	# 이름 난수는 rng 3스트림(start/recruit/loot)을 소모하지 않는다
	var r0 = Rng.new(42, int(d["rng"]["start_salt"]))
	check(int(run["rng_counts"]["start"]) >= 3 and int(run["rng_states"]["recruit"]) == Rng.new(42, int(d["rng"]["recruit_salt"])).state and int(run["rng_states"]["loot"]) == Rng.new(42, int(d["rng"]["loot_salt"])).state, "이름: rng 3스트림(recruit/loot) 상태 안 바뀜")
	# 영입 후보·리롤에도 이름 중복 금지(파티 + 현재 후보)
	var runR: Dictionary = rr.start_run(rr.new_profile(), 42, "demo", true)["run"]
	var chosen: Dictionary = runR["pending_candidates"][0]
	rr.choose_start(runR, str(chosen["entity_id"]))
	var eid: String = str(runR["roster"][0]["entity_id"])
	check(str(runR["roster"][0].get("name", "")) == str(chosen["name"]), "이름: 고른 후보의 이름이 대원으로 이어짐")
	runR["phase"] = "BATTLE"
	rr.finish_battle(_profile_with(), runR, "WIN")
	rr.claim_loot(runR, eid, "sell")
	check(str(runR["reward_step"]) == "RECRUIT_OR_TRAIN" and not runR["pending_candidates"].is_empty(), "이름: 승리 → 전리품 판매 → 영입 후보 생성")
	var rc: Array = runR["pending_candidates"]
	var seen2: Dictionary = {}
	var dup2: bool = false
	seen2[str(runR["roster"][0]["name"])] = true
	for c in rc:
		var nm2: String = str(c.get("name", ""))
		if nm2 == "" or seen2.has(nm2):
			dup2 = true
		seen2[nm2] = true
	check(not dup2 and seen2.size() == 1 + rc.size(), "이름: 파티 + 영입 후보 이름 중복 0 (%s)" % str(seen2.keys()))
	# unit 필드 — 기본 능력치 편차 없음(표준 필드만)
	var allowed: Array = ["entity_id", "talent_id", "personality_id", "class_id", "k", "gear", "accessory_id", "mastery", "name"]
	var extra_ok: bool = true
	for k in run["pending_candidates"][0].keys():
		if not allowed.has(str(k)):
			extra_ok = false
	check(extra_ok and int(run["pending_candidates"][0]["k"]) == 0, "기본 능력치 차이 없음: 후보 유닛은 표준 필드만(k 0) — 랜덤 스탯 편차 필드 없음")
	check(rr.validate_run(run).is_empty(), "이름: START_DRAFT 런 검증 통과")


# ───────────────────────── 3. 단순 시작(3장 중 1명) ─────────────────────────

func _t_simple_start() -> void:
	var p: Dictionary = rr.new_profile()
	var s: Dictionary = rr.start_run(p, 42, "demo", true)
	var run: Dictionary = s["run"]
	check(bool(run.get("simple_start", false)) and run["pending_candidates"].size() == 3, "단순 시작: 후보 정확히 3장 · simple_start")
	check(rr.start_pick_count(run) == 1, "단순 시작: 선택 인원 1명")
	check(str(run.get("starter_accessory", "")) != "" and (run["accessories"] as Array).has(str(run["starter_accessory"])), "단순 시작: 시작 장신구 1개 기록(starter_accessory)")
	# 해금이 있어도 단순 시작은 3장·1명
	var p_rich: Dictionary = _profile_with({"unlock_start4": 1, "unlock_starter": 1}, {"unlock_party5": 1})
	var rs: Dictionary = rr.start_run(p_rich, 42, "demo", true)
	var runS: Dictionary = rs["run"]
	check(rs["ok"] and runS["pending_candidates"].size() == 3 and rr.start_pick_count(runS) == 1, "단순 시작: unlock_start4·unlock_party5 해금이어도 3장 중 1명")
	var cid: String = str(runS["pending_candidates"][0]["entity_id"])
	var ch: Dictionary = rr.choose_start(runS, cid)
	check(ch["ok"] and str(runS["phase"]) == "PREPARE" and runS["roster"].size() == 1 and int(ch["more"]) == 0, "단순 시작: 1명 확정 → 바로 PREPARE (추가 선택 없음)")
	# 노드 코드 보존: 단순 시작이 아닌 기존 start_run 은 해금 효과 그대로
	var p_old: Dictionary = _profile_with({"unlock_start4": 1}, {"unlock_party5": 1})
	var old: Dictionary = rr.start_run(p_old, 42)["run"]
	check(old["pending_candidates"].size() == 4 and rr.start_pick_count(old) == 2 and not bool(old.get("simple_start", false)), "노드 코드 보존: 기존 start_run(해금)은 4장·2명 그대로")
	# 시작 무기 = 후보의 랜덤 무기를 들고 나온다 · 역할 동기화 · 자동 배치
	var run2: Dictionary = rr.start_run(rr.new_profile(), 42, "demo", true)["run"]
	var c2: Dictionary = run2["pending_candidates"][1]
	var ch2: Dictionary = rr.choose_start(run2, str(c2["entity_id"]))
	var u: Dictionary = run2["roster"][0]
	check(ch2["ok"] and str(u["gear"]["weapon_id"]) == str(c2["gear"]["weapon_id"]) and str(u["class_id"]) == ROLE_OF_WEAPON[str(c2["gear"]["weapon_id"])], "시작 무기: 후보의 랜덤 무기 그대로 장착 · 역할 일치 (%s)" % str(u["gear"]["weapon_id"]))
	check(str(u.get("name", "")) == str(c2["name"]) and rr.all_placed(run2) and rr.validate_run(run2).is_empty(), "시작 확정: 이름 유지 · 자동 배치 · 런 검증 통과")
	# 씨앗별 랜덤 무기 4종 등장
	var wseen: Dictionary = {}
	for sd in range(1, 31):
		for c in rr.start_run(rr.new_profile(), sd, "demo", true)["run"]["pending_candidates"]:
			wseen[str(c["gear"]["weapon_id"])] = true
	check(wseen.size() == 4, "시작 무기: 씨앗에 따라 검·방패·지팡이·활 모두 등장 (%d종)" % wseen.size())


# ───────────────────────── 4. 검증 모드(코어) ─────────────────────────

func _enemy_sig(r) -> String:
	var arr: Array = []
	for e in r.enemies:
		arr.append([str(e["slot_id"]), str(e["enemy_id"]), int(e["max_hp"])])
	return JSON.stringify(arr)


func _party_sig(r) -> String:
	var arr: Array = []
	for u in r.allies:
		arr.append([str(u["slot_id"]), str(u["id"])])
	return JSON.stringify(arr)


func _t_verify_core() -> void:
	var vr: Dictionary = rr.start_verify_run()
	check(vr["ok"], "검증 모드: 런 생성")
	var vrun: Dictionary = vr["run"]
	check(bool(vrun["verify"]) and int(vrun["seed"]) == 20261221 and int(vrun["e"]) == 3 and rr.encounter_id_for(vrun) == "frost_03", "검증 모드: 고정 씨앗·E3·같은 적 frost_03")
	var ws: Array = []
	for u in vrun["roster"]:
		ws.append(str(u["gear"]["weapon_id"]))
	check(ws == ["bow", "sword", "shield", "staff"], "검증 모드: 고정 파티 4인 무기 [활·검·방패·지팡이]")
	var b1: Dictionary = rr.begin_battle(vrun)
	check(b1["ok"], "검증 모드: 첫 전투 시작")
	var r1 = b1["runner"]
	var enc1: String = str(r1.encounter["id"])
	var seed1: int = int(r1.seed_value)
	var esig1: String = _enemy_sig(r1)
	var psig1: String = _party_sig(r1)
	r1.run_to_end()
	var res1: String = str(r1.result)
	rr.cancel_battle(vrun)
	check(res1 != "WIN" and str(vrun["phase"]) == "PREPARE", "검증 모드: 기본 장비 첫 도전은 불리한 결과(%s) → 준비 복귀" % res1)
	# 기본 장비와 똑같이 재도전 → 완전히 같은 전투
	var b1b: Dictionary = rr.begin_battle(vrun)
	var r1b = b1b["runner"]
	r1b.run_to_end()
	check(str(r1b.result) == res1 and int(r1b.tick) == int(r1.tick) and _enemy_sig(r1b) == esig1 and _party_sig(r1b) == psig1, "검증 모드: 장비 그대로 재도전 → 같은 적·같은 결과")
	rr.cancel_battle(vrun)
	# 무기·장신구 교체 → 재도전해도 같은 적·같은 씨앗·같은 파티
	rr.set_weapon_verify(vrun, "a_0004", "shield")
	rr.equip_accessory(vrun, "a_0002", "life_amulet")
	rr.equip_accessory(vrun, "a_0003", "engrave_crystal")
	rr.equip_accessory(vrun, "a_0004", "resonance_ring")
	check(rr.validate_run(vrun).is_empty(), "검증 모드: 무기·장신구 교체 뒤 런 검증 통과")
	var b2: Dictionary = rr.begin_battle(vrun)
	var r2 = b2["runner"]
	check(str(r2.encounter["id"]) == enc1 and int(r2.seed_value) == seed1 and _enemy_sig(r2) == esig1 and _party_sig(r2) == psig1, "검증 모드: 장비를 바꿔도 같은 적·같은 랜덤 시드·같은 파티(슬롯)")
	var a4: Dictionary = r2.get_unit("a_0004")
	var a2: Dictionary = r2.get_unit("a_0002")
	check(str(a4["weapon_id"]) == "shield" and str(a4["accessory_id"]) == "resonance_ring" and str(a2["accessory_id"]) == "life_amulet", "검증 모드: 러너에 바꾼 무기·장신구 반영")
	r2.run_to_end()
	check(str(r2.result) == "WIN", "검증 모드: 바꾼 조합으로 같은 적에게 역전 승리")
	rr.cancel_battle(vrun)
	# 승리 뒤에도 같은 장비로 다시 같은 적 — 반복 재도전 가능
	var b3: Dictionary = rr.begin_battle(vrun)
	var r3 = b3["runner"]
	check(str(r3.encounter["id"]) == enc1 and int(r3.seed_value) == seed1 and _enemy_sig(r3) == esig1 and _party_sig(r3) == psig1, "검증 모드: 승리 뒤 재도전도 같은 적·씨앗·파티")
	r3.run_to_end()
	check(str(r3.result) == str(r2.result) and int(r3.tick) == int(r2.tick), "검증 모드: 같은 장비 반복 재도전 → 완전히 같은 전투(결과·틱)")
	rr.cancel_battle(vrun)


# ───────────────────────── 5. UI: 로비 우회 · 시작 3장 최소 정보 ─────────────────────────

func _t_ui_start_3cards() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	# 로비·노드 코드는 남아 있다(삭제 금지)
	check(rr.node_defs.size() == 11, "로비: 노드 정의 11종 코드·데이터 보존")
	# 타이틀 → 게임 시작 → 로비 건너뛰고 바로 시작 후보 3장
	b.show_title()
	await process_frame
	var sb = b.find_button("게임 시작")
	check(sb != null and sb == b.start_game_button, "타이틀: `게임 시작` 버튼")
	sb.pressed.emit()
	await process_frame
	check(b.screen == "DRAFT" and b.run != null and bool(b.run.get("simple_start", false)), "PR8-c: `게임 시작` → 로비(노드) 건너뛰고 바로 시작 후보")
	check(b.cand_buttons.size() == 3 and b.cand_tips.size() == 3, "시작 후보: 카드 정확히 3장 + 호버 툴팁 영역 3쌍")
	check(b.find_button("새 원정 시작") == null and b.find_button("구매") == null and b.find_button("1막 클래식") == null, "시작 후보: 노드·로비 버튼 없음")
	check(_joined(b._content).find(str(d["ui_text"]["pr8_draft_title"])) >= 0, "시작 후보: 제목 `함께 떠날 동료를 골라요`")
	check(b.confirm_button != null and b.confirm_button.text == "선택 확정" and b.confirm_button.disabled, "시작 후보: `선택 확정` 비활성(선택 전)")
	var cands: Array = b.run["pending_candidates"]
	var ut: Dictionary = d["ui_text"]
	var cards_ok: bool = true
	var detail: String = ""
	for c in cands:
		var cid: String = str(c["entity_id"])
		var card: Panel = b.cand_buttons[cid]["panel"]
		var labels: Array = _labels_of(card)
		var want_name: String = str(c["name"])
		var want_t: String = "소질 : " + str(dd_label(str(c["talent_id"])))
		var want_p: String = "성향 : " + str(pers_label(str(c["personality_id"])))
		var want_w: String = "무기 : " + str(W_LABEL[str(c["gear"]["weapon_id"])])
		var has_sprite: bool = false
		for ch in card.get_children():
			if ch is TextureRect and (ch as TextureRect).texture != null:
				has_sprite = true
		if labels.size() != 4 or labels.size() > 0 and labels[0] != want_name or labels.size() > 1 and labels[1] != want_p or labels.size() > 2 and labels[2] != want_t or labels.size() > 3 and labels[3] != want_w or not has_sprite:
			cards_ok = false
			detail += "[%s labels=%s sprite=%s] " % [cid, str(labels), str(has_sprite)]
		# 주경님 지정 순서: 이름 → 성향 → 소질 → 무기 (y좌표도 내려가는 순서)
		var nm_n = _find_named(card, "CandName")
		var ps_n = _find_named(card, "PersLabel")
		var tl_n = _find_named(card, "TalentLabel")
		var wp_n = _find_named(card, "WeaponLabel")
		if not (nm_n is Label and ps_n is Label and tl_n is Label and wp_n is Label) or not (nm_n.position.y < ps_n.position.y and ps_n.position.y < tl_n.position.y and tl_n.position.y < wp_n.position.y):
			cards_ok = false
			detail += "[%s 순서어긋남] " % cid
		# 최소 정보: 직업·기량·등급·슬롯·배지 없음 (무기는 `무기 : {이름}` 한 줄만)
		var joined: String = "\n".join(labels)
		if joined.find("기량") >= 0 or joined.find("등급") >= 0 or joined.find("장비") >= 0 or joined.find("[무기") >= 0 or joined.find("[장신구") >= 0:
			cards_ok = false
			detail += "[%s 상세노출] " % cid
		var rl: String = ROLE_LABEL[ROLE_OF_WEAPON[str(c["gear"]["weapon_id"])]]
		if joined.find(rl) >= 0 or _find_named(card, "ClassBadge") != null or _find_named(card, "WeaponBadge") != null:
			cards_ok = false
			detail += "[%s 직업/배지노출] " % cid
	check(cards_ok, "후보 카드(PR8-c): 이름 → 성향 : → 소질 : → 무기 : 순서 4줄만 (직업·기량·등급·배지 숨김) %s" % detail)
	# 호버 툴팁: 소질·성향 각각 1줄 설명
	var tips: Dictionary = b.cand_tips[cands[0]["entity_id"]]
	var tz: Control = tips["talent"]
	var pz: Control = tips["personality"]
	var tid: String = str(cands[0]["talent_id"])
	var pid: String = str(cands[0]["personality_id"])
	check(str(tz.get_meta("tip_text", "")) == str(ut["pr8_talent_" + tid]) and str(pz.get_meta("tip_text", "")) == str(ut["pr8_pers_tip_" + pid]), "툴팁: 소질·성향 영역에 각각 1줄 설명 등록")
	tz.mouse_entered.emit()
	await process_frame
	check(b.draft_tip_panel != null and b.draft_tip_panel.visible and b.draft_tip_label.text == str(ut["pr8_talent_" + tid]) and b.draft_tip_label.text.find("\n") < 0, "툴팁: 소질에 마우스 올리면 1줄 설명 표시")
	tz.mouse_exited.emit()
	upz(pz, b)
	await process_frame
	check(b.draft_tip_label.text == str(ut["pr8_pers_tip_" + pid]) and b.draft_tip_label.text.find("\n") < 0 and b.draft_tip_panel.visible, "툴팁: 성향에 마우스 올리면 1줄 설명 표시 (%s)" % b.draft_tip_label.text)
	pz.mouse_exited.emit()
	await process_frame
	check(b.draft_tip_panel != null and not b.draft_tip_panel.visible, "툴팁: 마우스 벗어나면 숨김")
	# 툴팁 영역 클릭도 후보 선택으로 동작
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	pz.gui_input.emit(ev)
	await process_frame
	check(b.cand_selected == str(cands[0]["entity_id"]) and not b.confirm_button.disabled, "후보 카드: 소질/성향 영역을 눌러도 선택")
	# 다른 카드 선택 시 선택 테두리 이동
	var cid1: String = str(cands[1]["entity_id"])
	b.cand_buttons[cid1]["button"].pressed.emit()
	await process_frame
	check(b.cand_selected == cid1, "후보 카드: 카드 클릭으로 선택 변경")
	# 선택 확정 → 1명만 출발 · 랜덤 무기 들고 나오기
	var chosen: Dictionary = cands[1]
	b.confirm_button.pressed.emit()
	await process_frame
	check(b.screen == "PREP" and b.run["roster"].size() == 1, "확정: 1명만 준비 화면으로 출발 (3명 전원 아님)")
	var u: Dictionary = b.run["roster"][0]
	check(str(u.get("name", "")) == str(chosen["name"]) and str(u["gear"]["weapon_id"]) == str(chosen["gear"]["weapon_id"]) and str(u["class_id"]) == ROLE_OF_WEAPON[str(chosen["gear"]["weapon_id"])], "확정: 고른 대원의 이름·랜덤 무기 그대로 장착")
	b.queue_free()
	await process_frame


func upz(pz: Control, b) -> void:
	# 성향 툴팁 영역으로 같은 1줄 설명이 뜨는지 — mouse_entered 신호 호출(테스트 헬퍼)
	pz.mouse_entered.emit()


func dd_label(tid: String) -> String:
	for t in d["pr8"]["talents"]:
		if str(t["id"]) == tid:
			return str(t["label"])
	return tid


func pers_label(pid: String) -> String:
	for p in d["personalities"]:
		if str(p["id"]) == pid:
			return str(p["label"])
	return pid


# ───────────────────────── 6. UI: 준비 화면 안내 문구 · 대청소 유지 ─────────────────────────

func _t_ui_prep_guides() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	b.show_title()
	await process_frame
	b.find_button("게임 시작").pressed.emit()
	await process_frame
	var cid: String = str(b.run["pending_candidates"][0]["entity_id"])
	b.cand_buttons[cid]["button"].pressed.emit()
	b.confirm_start()
	await process_frame
	check(b.screen == "PREP", "준비: 진입")
	var u: Dictionary = b.run["roster"][0]
	var eid: String = str(u["entity_id"])
	var nm: String = str(u["name"])
	# 안내 1: 초기 장신구 1개 — 아직 가방에 있을 때 준비 화면에 표시
	check(b.guide_label != null and b.guide_label.visible and b.guide_label.text == str(d["ui_text"]["pr8_guide_accessory"]), "준비 안내(PR8-c): `장신구 1개 획득! 원하는 동료에게 장착하세요.`")
	check(b.guide_text == GUIDE_ACC and b._banner.text == str(d["ui_text"]["run_prep_hint"]), "준비: 안내 문구는 별도 1줄 · 아래 배너는 기존 준비 힌트 유지")
	check(b.guide_label.position.y > b.ROSTER_CHIP_Y0 and b.guide_label.position.x < b.CARD_POS.x, "준비 안내: 대원 칩 아래·정보 카드 왼쪽에 겹치지 않게")
	# 대원 칩·정보 카드에 랜덤 이름
	var sid: String = rr.slot_of(b.run, eid)
	check(b.roster_buttons.size() == 1 and b.roster_buttons[eid].text == b.T("pr8_roster_chip_name", {"s": b._slot_display(sid), "n": nm}), "준비: 대원 칩 `%s`" % b.roster_buttons[eid].text)
	check(b.card_panel != null and not b.card_panel.visible, "준비(대청소 유지): 선택 전에는 정보 카드 숨김")
	b.select_entity(eid)
	await process_frame
	check(b.card_panel.visible and b.card_title.text == b.T("pr8_card_title_name", {"s": b._slot_display(sid), "n": nm, "r": b._class_display(u), "t": b._talent_label(u)}), "준비: 정보 카드 제목에 이름 포함 `%s`" % b.card_title.text)
	var clean_ok: bool = b.edge_nodes.is_empty() and b.warn_nodes.is_empty() and b.bubble_labels.is_empty()
	for v in _all_views(b):
		if v._name_label.visible or v._class_badge.visible or v._weapon_badge.visible or v._solo_label.visible:
			clean_ok = false
	check(clean_ok, "준비(대청소 유지): 타일은 스프라이트·그림자·얇은 HP 바만 · 연쇄선·경고·상태 문구 없음")
	# 장신구를 장착하면 가방이 비고 안내가 사라진다
	var acc0: String = str(b.run["accessories"][0])
	b.toggle_acc_picker()
	await process_frame
	check(b.acc_pick_buttons.has(acc0) and b.acc_pick_buttons.has(""), "준비: 장신구 고르기에 가방 장신구 + 없음")
	b.pick_accessory(acc0)
	await process_frame
	check(str(u.get("accessory_id", "")) == acc0 and (b.run["accessories"] as Array).is_empty(), "준비: 시작 장신구 장착 → 가방 비움")
	check(not b.guide_label.visible and b._guide_text() == "", "준비 안내: 장착을 마치면 `장신구 1개 획득!` 문구 사라짐")
	check(b._info.text.find("전직 조건 — ") >= 0 and b._info.text.find("[무기 ") >= 0 and b._info.text.find("[장신구 ") >= 0, "준비 정보 카드: 무기·장신구·전직 힌트 유지")
	b.queue_free()
	await process_frame


# ───────────────────────── 7. UI: 첫 전투 종료 안내 · 전직 힌트 ─────────────────────────

func _t_ui_first_battle_guide() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	b.show_title()
	await process_frame
	b.find_button("게임 시작").pressed.emit()
	await process_frame
	var cid: String = str(b.run["pending_candidates"][0]["entity_id"])
	b.cand_buttons[cid]["button"].pressed.emit()
	b.confirm_start()
	await process_frame
	var eid: String = str(b.run["roster"][0]["entity_id"])
	b.start_battle()
	await process_frame
	check(b.screen == "BATTLE", "첫 전투: 시작")
	var steps: int = 0
	while b.screen == "BATTLE" and steps < 4000:
		if b.swap_prompt_open:
			b.choose_swap_keep()   # PR9: 1R 종료 1회 자리 교체는 기본 [그대로 진행]
		b.advance_ticks(10)
		steps += 10
		await process_frame
	check(b.screen == "RESULT" and b.outcome == "WIN", "첫 전투(E1): 승리로 종료 (%s · %d틱)" % [b.outcome, steps])
	check(b._banner.text == str(d["ui_text"]["pr8_guide_swap"]), "첫 전투 종료 안내: `무기를 맞바꾸면 다른 전직을 발견할 수 있습니다.`")
	check(b.result_button.visible and b.result_button.text == "보상 받기", "첫 전투 결과: `보상 받기` 버튼")
	b.apply_result()
	await process_frame
	check(b.screen == "REWARD" and str(b.run["reward_step"]) == "LOOT", "첫 전투 뒤: 여관 상점(전리품)")
	var u: Dictionary = rr.unit_of(b.run, eid)
	var w: String = str(u["gear"]["weapon_id"])
	check(int(u["mastery"][w]) == 1, "첫 전투 승리: 낸 무기 숙련 +1 (%s 1승)" % W_LABEL[w])
	# 첫 전투 종료 뒤 결과 화면 안내는 한 번만 — 두 번째 전투 결과에서는 일반 안내
	b.run["phase"] = "PREPARE"
	b.run["e"] = 2
	b.show_prep()
	await process_frame
	b.start_battle()
	await process_frame
	b._finish_battle("WIN")
	await process_frame
	check(b.screen == "RESULT" and b._banner.text == str(d["ui_text"]["run_result_hint"]), "둘째 전투 결과: 첫 전투 안내가 다시 나오지 않음")
	check(b.guide_text == "" or b.guide_label == null or not b.guide_label.visible, "둘째 전투 준비: 초기 장신구 안내는 첫 준비 화면에서만")
	b.queue_free()
	await process_frame


# ───────────────────────── 8. UI: 전직 힌트 형식(미발견 이름 숨김) ─────────────────────────

func _t_ui_class_hint() -> void:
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
	check(b._info.text.find("전직 조건 — 마력 감응 · 검 숙련 1/2") >= 0, "전직 힌트: `마력 감응 · 검 숙련 1/2` 형태")
	check(b._info.text.find("전직 조건 — 마력 감응 · 방패 숙련 0/2") >= 0, "전직 힌트: 다른 무기 조건도 같은 형태(방패 숙련 0/2)")
	check(b._info.text.find("마검사") < 0 and b._info.text.find("수호술사") < 0, "전직 힌트: 미발견 전직명 숨김")
	b.queue_free()
	await process_frame


# ───────────────────────── 9. UI: 준비 화면 무기 교체(맞바꾸기 · 검증 모드 직접) ─────────────────────────

func _t_ui_swap_and_weapon() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	var roster: Array = [unit("a_0001", "combat_sense", "cautious", "sword"), unit("a_0002", "mana_affinity", "empath", "bow")]
	var pr: Array = _run_with(roster, {"F1": "a_0001", "F2": "a_0002", "F3": null, "B1": null, "B2": null, "B3": null}, 1, 42, 0)
	pr[1]["accessories"] = []
	b.profile = pr[0]
	b.run = pr[1]
	b.show_prep()
	await process_frame
	b.select_entity("a_0001")
	await process_frame
	check(b.swap_button != null and b.swap_button.text == "무기 맞바꾸기" and not b.swap_button.disabled, "준비: 시작 무기 확인 + `무기 맞바꾸기` 버튼")
	check(b._info.text.find("[무기 검]") >= 0 and b._info.text.find("직업 전사") >= 0, "준비: 들고 나온 무기 표시 ([무기 검])")
	b.toggle_swap_mode()
	b.select_entity("a_0002")
	await process_frame
	check(str(rr.unit_of(b.run, "a_0001")["gear"]["weapon_id"]) == "bow" and str(rr.unit_of(b.run, "a_0002")["gear"]["weapon_id"]) == "sword", "준비: 무기 맞바꾸기 — a1 검↔활 · a2 활↔검")
	check(str(rr.unit_of(b.run, "a_0001")["class_id"]) == "archer" and str(rr.unit_of(b.run, "a_0002")["class_id"]) == "warrior", "준비: 무기 맞바꾸기 뒤 역할도 즉시 동기화")
	b.queue_free()
	await process_frame


# ───────────────────────── 10. UI: 검증 모드 — 장비 바꿔 같은 적 재도전 ─────────────────────────

func _run_verified(b) -> void:
	var steps: int = 0
	while b.screen == "BATTLE" and steps < 5000:
		if b.swap_prompt_open:
			b.choose_swap_keep()   # PR9: 1R 종료 1회 자리 교체는 기본 [그대로 진행]
		b.advance_ticks(10)
		steps += 10
		await process_frame


func _t_ui_verify_retry() -> void:
	_cleanup()
	var b = _make_board()
	await process_frame
	b.show_title()
	await process_frame
	b.verify_button.pressed.emit()
	await process_frame
	check(b.screen == "PREP" and bool(b.run["verify"]) and str(b.run["run_id"]) == "verify_1", "검증 모드: 타이틀 → 같은 전투 준비")
	check(b.guide_text == "" and (b.guide_label == null or not b.guide_label.visible), "검증 모드: 시작 장신구 안내는 뜨지 않음(검증 배너만)")
	check(b.roster_buttons.size() == 4 and rr.all_placed(b.run), "검증 모드: 고정 파티 4인 배치")
	check(not b.verify_exit_button.get_global_rect().intersects(b.party_cap_label.get_global_rect()) and not b.verify_exit_button.get_global_rect().intersects(b._sound_button.get_global_rect()) and b.verify_exit_button.get_global_rect().end.x <= 1280.0, "검증 모드: 상단 `타이틀로` 버튼이 `최대 인원`·소리 버튼과 겹치지 않고 화면 안")
	# 첫 전투(기본 장비)
	b.start_battle()
	await process_frame
	var r1 = b.runner
	var enc1: String = str(r1.encounter["id"])
	var seed1: int = int(r1.seed_value)
	var esig1: String = _enemy_sig(r1)
	var psig1: String = _party_sig(r1)
	check(enc1 == "frost_03" and int(b.run["seed"]) == 20261221 and seed1 == rr.combat_seed_for(b.run), "검증 모드 UI: 같은 적 frost_03 · 고정 씨앗 20261221에서 나온 전투 씨앗")
	await _run_verified(b)
	check(b.screen == "RESULT" and b.outcome != "WIN", "검증 모드 UI: 기본 장비 첫 도전은 불리한 결과(%s)" % b.outcome)
	check(b.result_button.text == "다시 도전" and b.result_button.visible, "검증 모드 UI: 결과 버튼 `다시 도전`")
	b.result_button.pressed.emit()
	await process_frame
	check(b.screen == "PREP" and str(b.run["phase"]) == "PREPARE" and int(b.run["e"]) == 3 and int(b.run["seed"]) == 20261221, "검증 모드 UI: `다시 도전` → 같은 전투 준비 화면(PREPARE)")
	# 무기·장신구 바꾸기
	b.select_entity("a_0004")
	await process_frame
	check(b.swap_button != null and b.swap_button.text == "무기 바꾸기", "검증 모드 UI: 카드 버튼 `무기 바꾸기`")
	b.toggle_swap_mode()
	await process_frame
	check(b.weapon_pick_buttons.size() == 4 and b.pick_weapon("shield"), "검증 모드 UI: a_0004 무기 지팡이→방패")
	b.select_entity("a_0002")
	b.toggle_acc_picker()
	await process_frame
	check(b.acc_pick_buttons.size() == 7 and b.pick_accessory("life_amulet"), "검증 모드 UI: a_0002 생명의 부적")
	b.select_entity("a_0003")
	b.toggle_acc_picker()
	await process_frame
	check(b.pick_accessory("engrave_crystal"), "검증 모드 UI: a_0003 각인의 수정")
	b.select_entity("a_0004")
	b.toggle_acc_picker()
	await process_frame
	check(b.pick_accessory("resonance_ring"), "검증 모드 UI: a_0004 공명의 반지")
	# 같은 적 재도전
	b.start_battle()
	await process_frame
	var r2 = b.runner
	check(str(r2.encounter["id"]) == enc1 and int(r2.seed_value) == seed1 and _enemy_sig(r2) == esig1 and _party_sig(r2) == psig1, "검증 모드 UI: 장비를 바꿔 재도전해도 같은 적·같은 씨앗·같은 파티")
	await _run_verified(b)
	check(b.screen == "RESULT" and b.outcome == "WIN", "검증 모드 UI: 바꾼 장비로 같은 적 역전 승리")
	check(b.result_button.text == "다시 도전" and b._banner.text == str(d["ui_text"]["pr8_verify_win"]), "검증 모드 UI: 승리 결과 `다시 도전` · 한 줄 설명 안내")
	b.result_button.pressed.emit()
	await process_frame
	check(b.screen == "PREP" and str(b.run["phase"]) == "PREPARE", "검증 모드 UI: 승리 뒤 `다시 도전` → 준비")
	var u4: Dictionary = rr.unit_of(b.run, "a_0004")
	check(str(u4["gear"]["weapon_id"]) == "shield" and str(u4["accessory_id"]) == "resonance_ring" and str(rr.unit_of(b.run, "a_0002")["accessory_id"]) == "life_amulet", "검증 모드 UI: 바꾼 무기·장신구 유지")
	# 한 번 더 — 같은 장비로 또 같은 적
	b.start_battle()
	await process_frame
	var r3 = b.runner
	check(str(r3.encounter["id"]) == enc1 and int(r3.seed_value) == seed1 and _enemy_sig(r3) == esig1 and _party_sig(r3) == psig1, "검증 모드 UI: 반복 재도전도 같은 적·씨앗·파티")
	await _run_verified(b)
	check(b.screen == "RESULT" and b.outcome == "WIN", "검증 모드 UI: 같은 장비 반복 재도전 → 같은 승리")
	# 나가면 타이틀(로비 숨김) · 검증 모드는 저장본을 건드리지 않음
	b.verify_exit_button.pressed.emit()
	await process_frame
	check(b.screen == "TITLE" and b.find_button("게임 시작") != null, "검증 모드 `타이틀로` → 타이틀로 복귀(로비 건너뜀)")
	check(not FileAccess.file_exists(R_PATH), "검증 모드: 런 저장본을 만들지 않음")
	b.queue_free()
	await process_frame
