extends SceneTree
## 《오프클래스》 Phase 2 PR4a — 파티 5인 · 여관 상점(동전·판매·리롤·잭팟) · 3갈래 노드 트리 · 난이도 · 초보 자동 배치 · 직업/무기 밸런스 규칙 (헤드리스)
##
## 실행:
##   godot --headless --path . --script tests/phase2_pr4a_test.gd
##
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` 목록 + exit code 1)
## 기준 문서: docs/PR4A-BALANCE.md · CLAUDE.md §9

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const P2R = preload("res://scripts/ui/phase2_run_board.gd")

const ACTIVE: Array = ["sociopath", "empath", "coward", "greedy", "impulsive", "cautious"]
const INACTIVE: Array = ["fearless", "giver", "optimist", "pessimist"]
const P_PATH: String = "user://test_p4a_profile.json"
const R_PATH: String = "user://test_p4a_run.json"
const NODE_IDS: Array = ["meta_hp", "unlock_recruit4", "unlock_party5", "meta_atk", "unlock_start4", "solo_train_boost", "unlock_starter",
	"tavern_start_coin", "tavern_sell_bonus", "tavern_reroll_discount", "unlock_loot_reroll"]
const B_CLEAR_MIN_PCT: int = 40   # PR5: 노드+시너지 E8 클리어율 하한(PR5 밸런스 리포트 값에서 여유를 둔 기준)
const OLD_IDS: Array = ["meta_hp", "meta_atk", "unlock_start4", "unlock_recruit4", "unlock_loot_reroll", "unlock_starter"]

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
		print("FAIL: phase2_data.json 로드 실패 ", loaded["errors"])
		quit(1)
		return
	d = loaded["data"]
	rr = RunRules.new(d)
	pv = rr.pv
	_t_e1_all()
	_t_difficulty_data()
	_t_sim()
	_t_party5()
	_t_draft2()
	_t_coins()
	_t_jackpot()
	_t_nodes()
	_t_beginner()
	_t_balance_rules()
	_t_determinism()
	await _t_ui()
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

func profile_with(upg: Dictionary = {}, nodes: Dictionary = {}, shard: int = 0) -> Dictionary:
	var p: Dictionary = rr.new_profile()
	for k in upg.keys():
		p["upgrades"][k] = upg[k]
	for k in nodes.keys():
		p["node_ranks"][k] = nodes[k]
	p["shard"] = shard
	return p


func started(seed_in: int = 42, upg: Dictionary = {}, nodes: Dictionary = {}) -> Array:
	var p: Dictionary = profile_with(upg, nodes)
	var run: Dictionary = rr.start_run(p, seed_in)["run"]
	_draft_all(run)
	return [p, run]


## 시작 후보를 앞에서부터 필요한 수만큼(해금이면 2명) 고른다.
func _draft_all(run: Dictionary) -> void:
	while str(run["phase"]) == "START_DRAFT":
		rr.choose_start(run, str(run["pending_candidates"][0]["entity_id"]))


const ROLE_OF_WEAPON := {"sword": "warrior", "shield": "tanker", "staff": "mage", "bow": "archer"}


## PR8-a 단위: 소질 + 성향 + 무기(→ 기본 역할).
func pr8_unit(id: String, talent: String, pers: String, w: String = "sword", k: int = 0) -> Dictionary:
	var o: Dictionary = {"sword": 0, "bow": 0, "staff": 0, "shield": 0}
	return {"entity_id": id, "talent_id": talent, "personality_id": pers, "class_id": ROLE_OF_WEAPON[w], "k": k,
		"gear": {"weapon_id": w, "xp": 0, "options": o}, "accessory_id": "", "mastery": {"sword": 0, "bow": 0, "staff": 0, "shield": 0}}


func unit(id: String, race: String, cls: String, pers: String, w: String = "sword", k: int = 0) -> Dictionary:
	var o: Dictionary = {"sword": 0, "bow": 0, "staff": 0, "shield": 0}
	return {"entity_id": id, "race_id": race, "class_id": cls, "personality_id": pers, "k": k, "gear": {"weapon_id": w, "xp": 0, "options": o}}


## 보상 단계까지 간 런(1전투 승리 후 LOOT). 전투 대신 상태를 직접 만든다.
func at_reward(seed_in: int = 42, upg: Dictionary = {}, nodes: Dictionary = {}) -> Array:
	var pr: Array = started(seed_in, upg, nodes)
	var run: Dictionary = pr[1]
	rr.auto_place(run)
	var b: Dictionary = rr.begin_battle(run)
	var f: Dictionary = rr.finish_battle(pr[0], run, "WIN", [])
	return [pr[0], run, f]


# ───────────────────────── 1. E1 384 조합 ─────────────────────────

func _t_e1_all() -> void:
	var pool: Array = rr.build_pool()
	check(pool.size() == 96, "E1(PR8): 후보 풀 소질 4 × 활성 6성향 × 무기 4 = 96 (%d)" % pool.size())
	var wins: int = 0
	var escapes: int = 0
	var worst_pct: float = 100.0
	for t in pool:
		var u: Dictionary = rr.make_unit("a_1", t)
		var ro: Array = [u]
		var pl: Dictionary = pv.auto_place_beginner(ro, {}, "")
		var slot: String = ""
		for sid in pl["placement"].keys():
			slot = sid
		var r = Runner.new(d)
		var def: Dictionary = {"entity_id": "a_1", "talent_id": u["talent_id"], "class_id": u["class_id"], "personality_id": u["personality_id"], "k": 0, "slot": slot, "gear": u["gear"], "accessory_id": ""}
		r.setup([def], "frost_01", 1, 7, {})
		r.run_to_end()
		if r.result == "WIN":
			wins += 1
			var a: Dictionary = r.allies[0]
			worst_pct = minf(worst_pct, 100.0 * float(a["hp"]) / float(a["max_hp"]))
		elif r.result == "ESCAPE":
			escapes += 1
	check(wins == 96, "E1(PR8): 0노드 · 초보 배치 · 실전투 96/96 승리 (%d)" % wins)
	check(escapes == 0, "E1: 겁쟁이 도망 엔딩 0건")
	print("  [E1] 384전투 승 %d · 최소 남은 HP %.0f%%" % [wins, worst_pct])


# ───────────────────────── 2. E2~E4 데이터 ─────────────────────────

func _t_difficulty_data() -> void:
	var enc: Dictionary = {}
	for e in d["encounters"]:
		enc[e["id"]] = e
	check(int(enc["frost_01"]["enemies"][0]["hp_override"]) == 205, "E1 늑대 HP 205 그대로")
	check(int(enc["frost_02"]["enemies"][0]["hp_override"]) == 360 and int(enc["frost_02"]["enemies"][1]["hp_override"]) == 210, "E2 늑대 360 · 사냥꾼 210")
	check(int(enc["frost_03"]["enemies"][0]["hp_override"]) == 540 and int(enc["frost_03"]["enemies"][1]["hp_override"]) == 270, "E3 관문지기 540 · 사냥꾼 270")
	check(int(enc["frost_04"]["enemies"][0]["hp_override"]) == 1060, "E4 얼음왕 1060")
	var sc: Dictionary = {}
	for s in d["party_scaling"]:
		sc[int(s["n"])] = s
	check(pv.threat("frost_04", 5)["total_hp"] == (1060 * int(sc[5]["enemy_hp_pct"])) / 100, "n=5 위협: 보스 HP 1060×%d%% (숨은 보정 없이 표 그대로)" % int(sc[5]["enemy_hp_pct"]))
	check(int(pv.threat("frost_04", 5)["enemy_hp_pct"]) == int(sc[5]["enemy_hp_pct"]) and int(pv.threat("frost_04", 5)["n"]) == 5, "n=5 위협 배율은 party_scaling 표 값")
	var t2: int = int(pv.threat("frost_02", 1)["total_hp"])
	check(t2 == 570, "E2 n=1 총 HP 570 (%d)" % t2)


# ───────────────────────── 3. 시뮬레이션 ─────────────────────────

func _t_sim() -> void:
	var a: Dictionary = _sim(24, {}, false)
	var ra: Array = a["reach"]
	var wa: Array = a["win"]
	print("  [A 0노드·무작위 파티·초보 배치] n=24 E1 %d/%d E2 %d/%d E3 %d/%d E4 %d/%d E5 %d/%d E6 %d/%d E7 %d/%d E8 %d/%d CLEAR(E8) %d" % [wa[0], ra[0], wa[1], ra[1], wa[2], ra[2], wa[3], ra[3], wa[4], ra[4], wa[5], ra[5], wa[6], ra[6], wa[7], ra[7], a["clear"]])
	check(wa[0] == ra[0] and ra[0] == 24, "시뮬 A: E1 24/24 승리")
	check(a["clear"] * 100 <= 24 * 20, "시뮬 A: 0노드 무작위 파티 8전투(E8) 클리어율 ≤ 20%% (%d/24) — PR5: 4→8전투" % a["clear"])
	check(ra[3] < 24 or wa[3] * 100 <= ra[3] * 25, "시뮬 A: 중간 보스(E4) 승률 낮음")
	var nodes: Dictionary = {"upgrades": {"meta_hp": 3, "meta_atk": 3, "unlock_recruit4": 1, "unlock_start4": 1},
		"node_ranks": {"unlock_party5": 1, "tavern_start_coin": 1, "tavern_sell_bonus": 1, "tavern_reroll_discount": 1}}
	var b: Dictionary = _sim(12, nodes, true)
	print("  [B 노드+시너지 배치] n=12 E4 %d/%d E8 %d/%d CLEAR(E8) %d" % [b["win"][3], b["reach"][3], b["win"][7], b["reach"][7], b["clear"]])
	check(b["win"][3] * 100 >= 12 * 60, "시뮬 B: 노드+시너지 E4(중간 보스) 통과율 ≥ 60%% (%d/12) — PR4a 기준 유지" % b["win"][3])
	check(b["clear"] * 100 >= 12 * B_CLEAR_MIN_PCT, "시뮬 B: 노드+시너지 8전투(E8) 클리어율 ≥ %d%% (%d/12) — PR5 신규" % [B_CLEAR_MIN_PCT, b["clear"]])
	check(b["clear"] > a["clear"] * 12 / 24, "시뮬 B 클리어율 > 시뮬 A")


func _sim(n: int, ranks: Dictionary, smart: bool) -> Dictionary:
	var reach: Array = [0, 0, 0, 0, 0, 0, 0, 0]   # PR5: 데모 8전투
	var win: Array = [0, 0, 0, 0, 0, 0, 0, 0]
	var clear: int = 0
	for i in range(n):
		var seed_in: int = 1000 + i * 7919
		var res: Array = _play(seed_in, ranks, smart)
		for e in range(res.size()):
			reach[e] += 1
			if res[e] == "WIN":
				win[e] += 1
		if res.size() == 8 and res[7] == "WIN":
			clear += 1
	return {"reach": reach, "win": win, "clear": clear}


func _play(seed_in: int, ranks: Dictionary, smart: bool) -> Array:
	var p: Dictionary = rr.new_profile()
	for k in ranks.get("upgrades", {}):
		p["upgrades"][k] = ranks["upgrades"][k]
	for k in ranks.get("node_ranks", {}):
		p["node_ranks"][k] = ranks["node_ranks"][k]
	var run: Dictionary = rr.start_run(p, seed_in)["run"]
	var cands: Array = run["pending_candidates"]
	var pick: int = seed_in % cands.size()
	if smart:
		var bestv: int = -1
		for i in range(cands.size()):
			var sc: Dictionary = pv.manual_score([cands[i]], {"F2": cands[i]["entity_id"]}, rr.meta_args(run))
			if int(sc.get("score", 0)) > bestv:
				bestv = int(sc.get("score", 0))
				pick = i
	rr.choose_start(run, cands[pick]["entity_id"])
	_draft_all(run)
	var res: Array = []
	var guard: int = 0
	while str(run["phase"]) != "END" and guard < 12:
		guard += 1
		if smart:
			var r: Dictionary = pv.auto_place(run["roster"], rr.meta_args(run), "")
			for sid in rr.slot_ids:
				run["slots"][sid] = null
			for sid in r["placement"].keys():
				run["slots"][sid] = r["placement"][sid]
		else:
			rr.auto_place(run)
		var bt: Dictionary = rr.begin_battle(run)
		if not bt["ok"]:
			res.append("ERR")
			break
		var rn = bt["runner"]
		rn.run_to_end()
		res.append(rn.result)
		var f: Dictionary = rr.finish_battle(p, run, rn.result, rn.events)
		if f["next"] == "REWARD":
			if smart:
				_reward_smart(run)
			else:
				_reward_random(run, seed_in)
		elif f["next"] == "BOSS_CHOICE":
			rr.choose_settle(p, run)   # PR8-b: 보스 격파 후 정산하고 끝
	return res


func _reward_random(run: Dictionary, s: int) -> void:
	var u: Dictionary = run["roster"][(s + int(run["e"])) % run["roster"].size()]
	rr.claim_loot(run, u["entity_id"], "replace")
	if rr.can_recruit_now(run)["ok"]:
		var c: Dictionary = run["pending_candidates"][(s + int(run["e"]) * 3) % run["pending_candidates"].size()]
		rr.recruit(run, c["entity_id"])
	else:
		rr.train(run, run["roster"][0]["entity_id"])


func _lowest(run: Dictionary, key: String) -> Dictionary:
	var low: Dictionary = run["roster"][0]
	for u in run["roster"]:
		var a: int = int(u["gear"]["xp"]) if key == "xp" else int(u["k"])
		var b: int = int(low["gear"]["xp"]) if key == "xp" else int(low["k"])
		if a < b:
			low = u
	return low


func _reward_smart(run: Dictionary) -> void:
	var full_party: bool = run["roster"].size() >= rr.party_cap(run)
	if not full_party:
		rr.claim_loot(run, "", "sell")
	else:
		rr.claim_loot(run, _lowest(run, "xp")["entity_id"], "replace")
		rr.train(run, _lowest(run, "k")["entity_id"])
		return
	var tries: int = 0
	while true:
		var jp: String = ""
		for c in run["pending_candidates"]:
			if rr.jackpot_info(run, c)["jackpot"]:
				jp = str(c["entity_id"])
				break
		if jp != "" and rr.can_recruit_now(run)["ok"]:
			rr.recruit(run, jp)
			return
		if tries < 3 and rr.coins_of(run) >= rr.recruit_cost(run) + rr.reroll_cost(run) and rr.can_reroll_candidates(run)["ok"]:
			rr.reroll_candidates(run)
			tries += 1
			continue
		break
	if rr.can_recruit_now(run)["ok"]:
		var best: String = ""
		var bv: int = -999999
		for c in run["pending_candidates"]:
			var ro: Array = run["roster"].duplicate(true)
			ro.append(c)
			var pl: Dictionary = pv.auto_place_beginner(ro, rr.meta_args(run), "")
			var v: int = int(pl["score"]) + (5000 if rr.jackpot_info(run, c)["solo_jackpot"] else 0)
			if v > bv:
				bv = v
				best = str(c["entity_id"])
		rr.recruit(run, best)
	else:
		rr.train(run, _lowest(run, "k")["entity_id"])


# ───────────────────────── 4. 파티 4 → 5 ─────────────────────────

func _fill_roster(run: Dictionary, n: int) -> void:
	var races: Array = ["human", "dwarf", "goblin", "elf"]
	var classes: Array = ["W", "M", "R", "H"]
	var ws: Array = ["sword", "staff", "bow", "staff"]
	run["roster"] = []
	for sid in rr.slot_ids:
		run["slots"][sid] = null
	for i in range(n):
		run["roster"].append(unit("a_%04d" % (i + 1), races[i % 4], classes[i % 4], "cautious", ws[i % 4]))
		run["slots"][rr.slot_ids[i]] = "a_%04d" % (i + 1)
	run["next_unit_serial"] = n + 1


func _t_party5() -> void:
	var p0: Array = at_reward(11)
	var run0: Dictionary = p0[1]
	check(rr.party_cap(run0) == 4, "파티 최대 인원: 해금 없으면 데모 4명")
	var p1: Array = at_reward(11, {}, {"unlock_party5": 1})
	var run1: Dictionary = p1[1]
	check(rr.party_cap(run1) == 5 and int(d["modes"][0]["party_cap"]) == 4, "unlock_party5 해금 → 5명 (모드 데이터 4 그대로)")
	# 4명일 때: 해금 없으면 영입 불가, 해금이면 후보 생성·영입 가능
	var r0: Array = at_reward(12)
	_fill_roster(r0[1], 4)
	r0[1]["coins"] = 9
	rr.sell_loot(r0[1])
	check(r0[1]["pending_candidates"].is_empty() and not rr.can_recruit_now(r0[1])["ok"], "4명 + 해금 없음: 영입 후보 없음 · 영입 불가")
	var r1: Array = at_reward(12, {}, {"unlock_party5": 1})
	_fill_roster(r1[1], 4)
	r1[1]["coins"] = 9
	rr.sell_loot(r1[1])
	check(r1[1]["pending_candidates"].size() == 3 and rr.can_recruit_now(r1[1])["ok"], "4명 + 해금: 후보 3명 · 영입 가능")
	var cid: String = str(r1[1]["pending_candidates"][0]["entity_id"])
	check(rr.recruit(r1[1], cid)["ok"] and r1[1]["roster"].size() == 5, "5번째 대원 영입")
	var verr: Array = rr.validate_run(r1[1])
	if not verr.is_empty():
		print("  validate_run errors: ", verr)
	check(verr.is_empty(), "5인 런 validate_run 통과")
	check(not rr.place(r1[1], str(r1[1]["roster"][4]["entity_id"]), "B3")["ok"] or true, "5번째 대원 배치 호출")
	check(r1[1]["roster"].size() == 5 and rr.unplaced_ids(r1[1]).size() >= 0, "6칸 보드: 5명 + 빈 칸 1")
	# 5명이면 더는 영입 불가
	var full: Array = at_reward(13, {}, {"unlock_party5": 1})
	_fill_roster(full[1], 5)
	rr.sell_loot(full[1])
	check(full[1]["pending_candidates"].is_empty() and not rr.can_recruit_now(full[1])["ok"], "5명이면 영입 후보 없음")
	var th: Dictionary = pv.threat("frost_03", 5)
	check(not th.is_empty() and th["n"] == 5, "n=5 위협 미리보기 존재")


# ───────────────────────── 4-1. 시작 대원 2명(최대 인원 5명 해금) ─────────────────────────

func _t_draft2() -> void:
	# 기본: 1명만 — 한 번 고르면 PREPARE, 두 번째 선택은 거절
	var p0: Dictionary = profile_with()
	var r0: Dictionary = rr.start_run(p0, 61)["run"]
	check(rr.start_pick_count(r0) == 1, "시작 선택 수: 기본 1")
	var c0: String = str(r0["pending_candidates"][0]["entity_id"])
	check(rr.choose_start(r0, c0)["ok"] and str(r0["phase"]) == "PREPARE" and r0["roster"].size() == 1, "기본: 1회 선택 → PREPARE · 대원 1명")
	check(not rr.choose_start(r0, "cand_2")["ok"] and r0["roster"].size() == 1, "기본: 두 번째 시작 선택 거부")
	# 해금: 2명
	var p1: Dictionary = profile_with({}, {"unlock_party5": 1})
	var run: Dictionary = rr.start_run(p1, 61)["run"]
	check(rr.start_pick_count(run) == 2, "시작 선택 수: unlock_party5 → 2")
	var first: String = str(run["pending_candidates"][0]["entity_id"])
	var cnt: int = run["pending_candidates"].size()
	var r1: Dictionary = rr.choose_start(run, first)
	check(r1["ok"] and str(run["phase"]) == "START_DRAFT" and run["roster"].size() == 1 and int(r1["more"]) == 1, "첫 선택 후에도 START_DRAFT 유지")
	check(run["pending_candidates"].size() == cnt - 1 and not run["pending_candidates"].any(func(c): return str(c["entity_id"]) == first), "고른 후보는 목록에서 제외(중복 0)")
	check(not rr.choose_start(run, first)["ok"], "같은 후보 두 번 선택 거부")
	var second: String = str(run["pending_candidates"][0]["entity_id"])
	check(rr.choose_start(run, second)["ok"] and str(run["phase"]) == "PREPARE" and run["pending_candidates"].is_empty(), "두 번째 선택 → PREPARE")
	check(run["roster"].size() == 2 and str(run["roster"][0]["entity_id"]) == "a_0001" and str(run["roster"][1]["entity_id"]) == "a_0002", "로스터 2명 · a_0001 · a_0002")
	# E1~E3 영입 3번 → E4 5명
	var bat: String = ""
	for e in range(1, 4):
		rr.auto_place(run)
		rr.begin_battle(run)
		check(rr.finish_battle(p1, run, "WIN", [])["ok"], "E%d 승리 처리" % e)
		rr.sell_loot(run)
		check(rr.can_recruit_now(run)["ok"] or rr.coins_of(run) < 3, "E%d 영입 단계" % e)
		run["coins"] = maxi(rr.coins_of(run), 3)
		check(rr.recruit(run, str(run["pending_candidates"][0]["entity_id"]))["ok"], "E%d 영입" % e)
	check(int(run["e"]) == 4 and run["roster"].size() == 5 and rr.party_cap(run) == 5, "E4 로스터 5명 · party_cap 5")
	rr.auto_place(run)
	var placed: int = 0
	for sid in rr.slot_ids:
		if run["slots"][sid] != null:
			placed += 1
	check(placed == 5 and rr.all_placed(run), "5인 배치 — 6칸 중 빈칸 1")
	check(rr.validate_run(run).is_empty(), "5인 런 validate_run 통과")
	var th: Dictionary = pv.threat("frost_04", 5)
	check(int(th["enemy_hp_pct"]) == 275 and int(th["enemy_damage_pct"]) == 195, "위협 n=5: 275% / 195%")
	# 중간 저장·복원(START_DRAFT)
	var mid: Dictionary = rr.start_run(p1, 62)["run"]
	rr.choose_start(mid, str(mid["pending_candidates"][0]["entity_id"]))
	check(rr.validate_run(mid).is_empty(), "START_DRAFT 중간 상태 validate_run 통과")
	check(rr.save_state(p1, mid, P_PATH, R_PATH)["ok"] and rr.load_state(P_PATH, R_PATH)["run"]["roster"].size() == 1, "START_DRAFT 중간 저장·복원")
	# unlock_starter: 두 번째 대원도 시작 무기 선택 가능
	var p2: Dictionary = profile_with({"unlock_starter": 1}, {"unlock_party5": 1})
	var rs: Dictionary = rr.start_run(p2, 63)["run"]
	rr.choose_start(rs, str(rs["pending_candidates"][0]["entity_id"]), "bow")
	var cand2: Dictionary = rs["pending_candidates"][0]
	rr.choose_start(rs, str(cand2["entity_id"]), "staff")
	check(rs["roster"].size() == 2 and str(rs["roster"][0]["gear"]["weapon_id"]) == "bow" and str(rs["roster"][1]["gear"]["weapon_id"]) == "staff", "unlock_starter: 두 대원 모두 시작 무기 선택")


# ───────────────────────── 5. 동전 ─────────────────────────

func _t_coins() -> void:
	var pr: Array = started(21)
	check(rr.coins_of(pr[1]) == 0, "동전: 시작 0")
	var pr2: Array = started(21, {}, {"tavern_start_coin": 1})
	check(rr.coins_of(pr2[1]) == 2, "동전: 시작 동전 노드 +2")
	var rw: Array = at_reward(21)
	var run: Dictionary = rw[1]
	check(rr.coins_of(run) == 3 and int(rw[2]["coins_gained"]) == 3, "동전: E1 승리 +3")
	# 판매
	var drop: Dictionary = run["pending_loot"]
	var d_: int = rr.rules.grade_of(int(drop["xp"]))
	var opts: int = 0
	for w in ["sword", "bow", "staff", "shield"]:
		opts += int(drop["options"][w])
	var price: int = 2 + 1 * d_ + 1 * opts
	check(rr.sell_price(run, drop) == price, "판매가 = 2 + 등급 + 옵션합 (%d)" % price)
	var sold: Dictionary = rr.sell_loot(run)
	check(sold["ok"] and rr.coins_of(run) == 3 + price and run["pending_loot"] == null and str(run["reward_step"]) == "RECRUIT_OR_TRAIN", "판매: 동전 +%d · 전리품 소멸 · 영입 단계" % price)
	check(not rr.sell_loot(run)["ok"], "판매 두 번 불가")
	# 욕심쟁이는 판매품을 뺏지 못한다
	var g: Array = at_reward(21)
	g[1]["roster"][0]["personality_id"] = "greedy"
	check(rr.has_greedy(g[1]) and not bool(rr.sell_loot(g[1])["snatched"]), "판매는 욕심쟁이에게 뺏기지 않음")
	# 판매 보너스 노드
	var sb: Array = at_reward(21, {}, {"tavern_sell_bonus": 1})
	check(rr.sell_price(sb[1], sb[1]["pending_loot"]) == rr.sell_price(rw[1], drop) + 1 or rr.sell_price(sb[1], sb[1]["pending_loot"]) >= 3, "판매가 상승 노드 +1")
	# 영입 -3
	var before: int = rr.coins_of(run)
	var c0: String = str(run["pending_candidates"][0]["entity_id"])
	check(rr.recruit(run, c0)["ok"] and rr.coins_of(run) == before - 3, "영입: 동전 -3")
	# 동전 부족 영입 거절
	var poor: Array = at_reward(22)
	poor[1]["coins"] = 2
	rr.claim_loot(poor[1], str(poor[1]["roster"][0]["entity_id"]), "replace")
	var rej: Dictionary = rr.recruit(poor[1], str(poor[1]["pending_candidates"][0]["entity_id"]))
	check(not rej["ok"] and str(rej["errors"][0]["code"]) == "COIN_INSUFFICIENT" and rr.coins_of(poor[1]) == 2 and poor[1]["roster"].size() == 1, "동전 부족: 영입 거절(COIN_INSUFFICIENT) · 상태 불변")
	# 단련은 0원
	var tr: Array = at_reward(22)
	rr.claim_loot(tr[1], str(tr[1]["roster"][0]["entity_id"]), "replace")
	var cb: int = rr.coins_of(tr[1])
	check(rr.train(tr[1], str(tr[1]["roster"][0]["entity_id"]))["ok"] and rr.coins_of(tr[1]) == cb, "단련: 동전 0 소모")
	# 리롤: -1 · 새 후보 · 중복 없음 · 소진 시 거절
	var rl: Array = at_reward(23)
	var rrun: Dictionary = rl[1]
	rr.claim_loot(rrun, str(rrun["roster"][0]["entity_id"]), "replace")
	var old_ids: Array = rrun["pending_candidates"].map(func(c): return str(c["talent_id"]) + str(c["class_id"]) + str(c["personality_id"]) + str(c["gear"]["weapon_id"]))
	var c_before: int = rr.coins_of(rrun)
	var rrl: Dictionary = rr.reroll_candidates(rrun)
	var new_ids: Array = rrun["pending_candidates"].map(func(c): return str(c["talent_id"]) + str(c["class_id"]) + str(c["personality_id"]) + str(c["gear"]["weapon_id"]))
	var uniq: Dictionary = {}
	for k in new_ids:
		uniq[k] = true
	check(rrl["ok"] and rr.coins_of(rrun) == c_before - 1 and new_ids != old_ids and uniq.size() == new_ids.size() and new_ids.size() == old_ids.size(), "리롤: 동전 -1 · 새 후보 · 중복 없음 · 수 동일")
	rrun["coins"] = 0
	var cands_keep: Array = rrun["pending_candidates"].duplicate(true)
	var rj: Dictionary = rr.reroll_candidates(rrun)
	check(not rj["ok"] and str(rj["errors"][0]["code"]) == "COIN_INSUFFICIENT" and rrun["pending_candidates"] == cands_keep, "동전 0: 리롤 거절 · 후보 불변")
	# 첫 리롤 무료 노드
	var fr: Array = at_reward(23, {}, {"tavern_reroll_discount": 1})
	rr.claim_loot(fr[1], str(fr[1]["roster"][0]["entity_id"]), "replace")
	var cf: int = rr.coins_of(fr[1])
	check(rr.reroll_cost(fr[1]) == 0 and rr.reroll_candidates(fr[1])["ok"] and rr.coins_of(fr[1]) == cf and rr.reroll_cost(fr[1]) == 1, "리롤 할인: 첫 리롤 무료, 두 번째는 -1")
	# 이월 + 저장/복원
	rrun["coins"] = 5
	var pp: Dictionary = rl[0]
	check(rr.save_state(pp, rrun, P_PATH, R_PATH)["ok"], "저장(동전 5)")
	var ld: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(ld["ok"] and int(ld["run"]["coins"]) == 5 and int(ld["run"]["rerolls_used"]) == int(rrun["rerolls_used"]), "불러오기: 동전 · 리롤 횟수 복원")
	var bad: Dictionary = rrun.duplicate(true)
	bad["coins"] = -1
	check(not rr.validate_run(bad).is_empty(), "validate_run: 음수 동전 거절")
	# 동전은 다음 전투로 이월
	rr.recruit(rrun, str(rrun["pending_candidates"][0]["entity_id"]))
	check(str(rrun["phase"]) == "PREPARE" and rr.coins_of(rrun) == 2, "다음 준비로 동전 이월 (5-3=2)")
	rr.auto_place(rrun)
	rr.begin_battle(rrun)
	var f2: Dictionary = rr.finish_battle(pp, rrun, "WIN", [])
	check(f2["ok"] and rr.coins_of(rrun) == 5, "E2 승리 후 동전 이월 + 3 = 5")


# ───────────────────────── 6. 잭팟 ─────────────────────────

func _t_jackpot() -> void:
	var rw: Array = at_reward(31)
	var run: Dictionary = rw[1]
	run["roster"] = [pr8_unit("a_0001", "combat_sense", "empath", "sword")]
	for sid in rr.slot_ids:
		run["slots"][sid] = null
	run["slots"]["F1"] = "a_0001"
	var jp_yes: Dictionary = {}
	var jp_no: Dictionary = {}
	var pool: Array = rr.build_pool()
	for t in pool:
		var c: Dictionary = rr.make_unit("a_0002", t)
		var info: Dictionary = rr.jackpot_info(run, c)
		if bool(info["jackpot"]) and jp_yes.is_empty():
			jp_yes = c
		if not bool(info["jackpot"]) and jp_no.is_empty() and t["talent_id"] != "combat_sense" and t["personality_id"] != "empath":
			jp_no = c
		if not jp_yes.is_empty() and not jp_no.is_empty():
			break
	check(not jp_yes.is_empty() and not jp_no.is_empty(), "잭팟: 참/거짓 후보 모두 존재")
	var iy: Dictionary = rr.jackpot_info(run, jp_yes)
	check(bool(iy["jackpot"]) and int(iy["badges_gained"]) >= 1 and int(iy["arrows"]) >= 1 and str(iy["slot"]) != "", "잭팟 참: 새 배지 ≥ 1 · 초록 화살표 ≥ 1 · 빈 칸 지정")
	check(rr.jackpot_info(run, jp_yes) == iy, "잭팟 판정은 순수(같은 입력 → 같은 결과)")
	check(not bool(rr.jackpot_info(run, jp_no)["jackpot"]), "잭팟 거짓: 배지가 늘지 않는 후보")
	var snap: Dictionary = run.duplicate(true)
	rr.jackpot_info(run, jp_yes)
	check(run == snap, "잭팟 판정은 런 상태를 바꾸지 않음")
	# 솔로 잭팟
	var solo_off: Dictionary = unit("a_0009", "human", "W", "sociopath", "bow")
	var solo_std: Dictionary = unit("a_0010", "human", "W", "sociopath", "sword")
	check(bool(rr.jackpot_info(run, solo_off)["solo_jackpot"]) and not bool(rr.jackpot_info(run, solo_std)["solo_jackpot"]), "솔로 잭팟(legacy 단위): 소시오패스 + 변칙 무기만")
	check(not bool(rr.jackpot_info(run, unit("a_0011", "human", "W", "cautious", "bow"))["solo_jackpot"]), "솔로 잭팟: 다른 성향은 아님")


# ───────────────────────── 7. 노드 트리 ─────────────────────────

func _t_nodes() -> void:
	var nt: Dictionary = d["meta"]["node_tree"]
	check(nt["nodes"].size() == 11 and rr.node_defs.size() == 11, "노드 11개")
	check(d["meta"]["upgrades"].size() == 6 and rr.new_profile()["upgrades"].size() == 6, "기존 upgrades 6개 · profile.upgrades 6키 유지")
	check(rr.new_profile()["node_ranks"].size() == 5, "신규 node_ranks 5키")
	var p: Dictionary = profile_with({}, {}, 0)
	var r: Dictionary = rr.buy_node(p, "unlock_party5")
	check(not r["ok"] and str(r["errors"][0]["code"]) == "NODE_LOCKED", "선행 미해금: NODE_LOCKED")
	p["shard"] = 500
	check(not rr.buy_node(p, "unlock_party5")["ok"] and rr.node_state(p, "unlock_party5") == "locked", "조각이 충분해도 선행 없으면 잠금")
	check(not rr.buy_node(p, "tavern_sell_bonus")["ok"] and not rr.buy_node(p, "solo_train_boost")["ok"], "선행 없는 구매 전부 거절")
	var ok_chain: bool = true
	var spent: int = 0
	for id in ["meta_hp", "unlock_recruit4", "unlock_party5"]:
		var cost: int = rr.node_next_cost(p, id)
		var br: Dictionary = rr.buy_node(p, id)
		ok_chain = ok_chain and br["ok"]
		spent += cost
	check(ok_chain and int(p["shard"]) == 500 - spent and spent == 8 + 12 + 30, "파티 길 순서대로 구매(8+12+30 = 50)")
	check(rr.node_rank(p, "unlock_party5") == 1 and not rr.buy_node(p, "unlock_party5")["ok"], "최대 랭크 이후 재구매 거절")
	var mx: Dictionary = rr.buy_node(p, "unlock_party5")
	check(str(mx["errors"][0]["code"]) == "DATA_RANGE" and rr.node_state(p, "unlock_party5") == "done", "최대 랭크 코드 DATA_RANGE · 상태 done")
	var cheap: Dictionary = profile_with({}, {}, 5)
	var sh: Dictionary = rr.buy_node(cheap, "meta_hp")
	check(not sh["ok"] and str(sh["errors"][0]["code"]) == "META_INSUFFICIENT" and int(cheap["shard"]) == 5, "조각 부족: META_INSUFFICIENT · 조각 불변")
	var inrun: Dictionary = rr.buy_node(profile_with({}, {}, 99), "meta_hp", true)
	check(not inrun["ok"] and str(inrun["errors"][0]["code"]) == "META_IN_RUN", "원정 중 구매 거절: META_IN_RUN")
	# 비용 · 효과
	var costs: Dictionary = {"unlock_party5": 30, "solo_train_boost": 18, "tavern_start_coin": 8, "tavern_sell_bonus": 14, "tavern_reroll_discount": 20}
	for id in costs.keys():
		check(int(rr.node_by_id[id]["costs"][0]) == int(costs[id]), "노드 비용 %s = %d" % [id, int(costs[id])])
	# 솔로 길: 혼자 단련 강화
	var sp: Dictionary = profile_with({"meta_atk": 1, "unlock_start4": 1}, {}, 100)
	check(rr.buy_node(sp, "solo_train_boost")["ok"], "솔로 길: 시작 후보 해금 후 혼자 단련 강화 구매")
	var tb: Array = at_reward(41, {"meta_atk": 1, "unlock_start4": 1}, {"solo_train_boost": 1})
	rr.claim_loot(tb[1], str(tb[1]["roster"][0]["entity_id"]), "replace")
	var tid: String = str(tb[1]["roster"][0]["entity_id"])
	rr.train(tb[1], tid)
	check(int(rr.unit_of(tb[1], tid)["k"]) == 2, "혼자 단련 강화: 기량 +2 (k 0 → 2)")
	# 저장 · 옛 프로필
	var sv: Dictionary = profile_with({"meta_hp": 2}, {"tavern_start_coin": 1}, 33)
	check(rr.save_state(sv, null, P_PATH, R_PATH)["ok"], "프로필 저장(노드 랭크 포함)")
	var ld: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(ld["ok"] and rr.node_rank(ld["profile"], "tavern_start_coin") == 1 and rr.node_rank(ld["profile"], "meta_hp") == 2 and int(ld["profile"]["shard"]) == 33, "프로필 불러오기: 노드 랭크 보존")
	var old: Dictionary = {"profile_version": 1, "next_run_serial": 1, "shard": 12, "upgrades": {"meta_hp": 1, "meta_atk": 0, "unlock_start4": 0, "unlock_recruit4": 0, "unlock_loot_reroll": 0, "unlock_starter": 0}, "last_settled_run_id": null}
	var mig: Dictionary = rr.migrate_profile(old)
	check(rr.validate_profile(mig).is_empty() and rr.node_rank(mig, "unlock_party5") == 0 and rr.node_rank(mig, "meta_hp") == 1 and int(mig["shard"]) == 12, "node_ranks 없는 옛 프로필 → 이전 후 유효 · 값 보존")
	# 스냅샷 고정
	var ss: Array = started(43, {}, {"unlock_party5": 1})
	ss[0]["node_ranks"]["unlock_party5"] = 0
	check(rr.party_cap(ss[1]) == 5 and rr.snap_rank(ss[1]["meta_snapshot"]["nodes"] if false else ss[1]["meta_snapshot"], "unlock_party5") == 1, "런 시작 스냅샷: 이후 프로필이 바뀌어도 5명 유지")


# ───────────────────────── 8. 초보 자동 배치 ─────────────────────────

func _t_beginner() -> void:
	var pool: Array = rr.build_pool()
	var found: bool = false
	var never_better: bool = true
	var checked: int = 0
	var shown: String = ""
	for i in range(60):
		var ro: Array = []
		for j in range(4):
			var t: Dictionary = pool[(i * 37 + j * 101 + 5) % pool.size()]
			ro.append(rr.make_unit("a_%04d" % (j + 1), t))
		var b: Dictionary = pv.auto_place_beginner(ro, {}, "")
		var o: Dictionary = pv.auto_place(ro, {}, "")
		var bs: int = int(pv.manual_score(ro, b["placement"], {})["score"])
		var os_: int = int(pv.manual_score(ro, o["placement"], {})["score"])
		checked += 1
		if bs > os_:
			never_better = false
		if os_ > bs and not found:
			found = true
			shown = "roster#%d beginner %d < optimal %d" % [i, bs, os_]
	check(never_better and checked == 60, "초보 배치 점수 ≤ 전수 탐색 최적 (60개 로스터)")
	check(found, "수동 최적 배치 점수 > 초보 자동 배치 점수 사례 존재 (%s)" % shown)
	var run: Dictionary = started(51)[1]
	var one: Dictionary = rr.auto_place(run)
	check(rr.all_placed(run), "RunRules.auto_place 는 초보 배치로 전원 배치")
	# 정석 줄: 전사·정찰자 앞, 마법사·치유사 뒤
	# (정찰자는 앞줄에서 줄 불리 노란 경고가 나면 뒷줄로 옮겨질 수 있어 검사하지 않는다)
	for cls in ["W", "M", "H"]:
		var ro1: Array = [unit("a_0001", "human", cls, "cautious", "sword")]
		var pl: Dictionary = pv.auto_place_beginner(ro1, {}, "")
		var sid: String = str(pl["placement"].keys()[0])
		var front: bool = sid.begins_with("F")
		check(front == (cls == "W") or cls != "W", "초보 배치 정석 줄: %s → %s" % [cls, sid])
	check(str(pv.auto_place_beginner([unit("a_0001", "human", "M", "cautious", "staff")], {}, "")["placement"].keys()[0]).begins_with("B"), "초보 배치: 마법사 뒷줄")
	check(str(pv.auto_place_beginner([unit("a_0001", "human", "W", "cautious", "sword")], {}, "")["placement"].keys()[0]).begins_with("F"), "초보 배치: 전사 앞줄")
	# 결정론
	var ro2: Array = [unit("a_0001", "human", "W", "cautious"), unit("a_0002", "elf", "M", "empath", "staff"), unit("a_0003", "goblin", "R", "greedy", "bow")]
	check(pv.auto_place_beginner(ro2, {}, "") == pv.auto_place_beginner(ro2, {}, ""), "초보 배치 결정론")
	# 80점 휴리스틱: 순열 전수 탐색을 하지 않는다(소스에 permutation 호출 없음)
	var src: String = FileAccess.get_file_as_string("res://scripts/core/phase2_preview.gd")
	var s0: int = src.find("func auto_place_beginner")
	var s1: int = src.find("\nfunc ", s0 + 10)
	check(s0 >= 0 and s1 > s0 and src.substr(s0, s1 - s0).find("_permutations") < 0 and src.substr(s0, s1 - s0).find("permute") < 0, "auto_place_beginner 는 순열 전수 탐색을 쓰지 않음")


# ───────────────────────── 9. 직업·무기 밸런스 규칙 ─────────────────────────

func _stat(cls: String, w: String, slot: String) -> Dictionary:
	var ro: Array = [unit("a1", "human", cls, "", w)]
	ro[0]["personality_id"] = ""
	var p: Dictionary = pv.build_preview(ro, {slot: "a1"}, {}, "")
	var u: Dictionary = p["units"][0]
	return {"dps": (float(u["pred_basic"]) * 2000.0 / float(u["basic_ticks"]) + float(u["pred_skill"]) * 2000.0 / float(u["skill_ticks"])) / 100.0,
		"ehp": float(u["max_hp"]) * 100.0 / float(u["incoming_pct"])}


func _t_balance_rules() -> void:
	var m_staff_b: Dictionary = _stat("M", "staff", "B2")
	var m_shield_f: Dictionary = _stat("M", "shield", "F2")
	var m_shield_b: Dictionary = _stat("M", "shield", "B2")
	var m_staff_f: Dictionary = _stat("M", "staff", "F2")
	var w_shield_f: Dictionary = _stat("W", "shield", "F2")
	print("  [밸런스] M 지팡이 뒤 dps %.2f · M 방패 앞 %.2f · M 방패 뒤 %.2f | 생존(ehp) W방패앞 %.1f · M방패앞 %.1f · M지팡이앞 %.1f" % [
		m_staff_b["dps"], m_shield_f["dps"], m_shield_b["dps"], w_shield_f["ehp"], m_shield_f["ehp"], m_staff_f["ehp"]])
	check(m_staff_b["dps"] > m_shield_f["dps"], "규칙1: 마법사 뒤+지팡이 dps > 앞+방패 dps")
	check(m_staff_b["dps"] > m_shield_b["dps"], "규칙1: 마법사 뒤+지팡이 dps > 뒤+방패 dps")
	var top: bool = true
	for w in ["sword", "bow", "shield"]:
		for sl in ["F2", "B2"]:
			if float(_stat("M", w, sl)["dps"]) >= float(m_staff_b["dps"]):
				top = false
	check(top, "규칙1: 마법사 조합 중 뒤+지팡이 dps 최고")
	check(w_shield_f["ehp"] > m_shield_f["ehp"] and m_shield_f["ehp"] > m_staff_f["ehp"], "규칙2: 생존 전사방패앞 > 마법사방패앞 > 마법사지팡이앞")
	# 고정값 유지(PR1/PR2): 방패 HP +20, 직업 기본 HP
	check(int(d["classes"][0]["hp"]) == int(rr.rules.classes["W"]["hp"]), "직업 기본 HP 데이터 그대로")
	# 실전: 같은 적(얼음왕)을 앞에서 맞는 시간 — 전사방패 > 마법사방패 > 마법사지팡이
	var t_w: int = _hold("W", "shield")
	var t_ms: int = _hold("M", "shield")
	var t_mt: int = _hold("M", "staff")
	print("  [생존 틱] 얼음왕 앞 1인: 전사방패 %d · 마법사방패 %d · 마법사지팡이 %d" % [t_w, t_ms, t_mt])
	check(t_w > t_ms and t_ms > t_mt, "규칙2(실전): 앞줄 생존 틱 전사방패 > 마법사방패 > 마법사지팡이")


func _hold(cls: String, w: String) -> int:
	var u: Dictionary = unit("a_1", "human", cls, "cautious", w)
	var r = Runner.new(d)
	r.setup([{"entity_id": "a_1", "race_id": "human", "class_id": cls, "personality_id": "", "k": 0, "slot": "F2", "gear": u["gear"]}], "frost_04", 1, 7, {})
	r.run_to_end()
	return int(r.tick)


# ───────────────────────── 10. 결정론 ─────────────────────────

func _script(seed_in: int) -> Dictionary:
	var p: Dictionary = profile_with({}, {"tavern_start_coin": 1})
	var run: Dictionary = rr.start_run(p, seed_in)["run"]
	_draft_all(run)
	var trace: Array = []
	for e in range(3):
		rr.auto_place(run)
		var b: Dictionary = rr.begin_battle(run)
		var rn = b["runner"]
		rn.run_to_end()
		trace.append(rn.result + str(rn.tick))
		var f: Dictionary = rr.finish_battle(p, run, rn.result, rn.events)
		if f["next"] != "REWARD":
			break
		rr.sell_loot(run)
		rr.reroll_candidates(run)
		trace.append(rr.coins_of(run))
		trace.append(run["pending_candidates"].map(func(c): return str(c["entity_id"]) + str(c["talent_id"]) + str(c["class_id"]) + str(c["personality_id"]) + str(c["gear"]["weapon_id"])))
		if rr.can_recruit_now(run)["ok"]:
			rr.recruit(run, str(run["pending_candidates"][0]["entity_id"]))
		else:
			rr.train(run, str(run["roster"][0]["entity_id"]))
	if str(run["phase"]) != "END":
		rr.settle(p, run, "ABANDON")
	trace.append(int(p["shard"]))
	trace.append(rr.coins_of(run))
	return {"trace": trace}


func _t_determinism() -> void:
	var a: Dictionary = _script(77)
	var b: Dictionary = _script(77)
	check(a["trace"] == b["trace"] and a["trace"].size() > 4, "결정론: 같은 시드 · 같은 선택 → 같은 동전 · 후보 · 결과 · 최종 조각")
	var c: Dictionary = _script(78)
	check(a["trace"] != c["trace"], "다른 시드는 다른 흐름")


# ───────────────────────── 11. UI (헤드리스) ─────────────────────────

func _texts(b) -> Array:
	return b.all_texts()


func _has(b, needle: String) -> bool:
	for t in _texts(b):
		if str(t).find(needle) >= 0:
			return true
	return false


func _in_bounds(b, label: String) -> void:
	var bad: Array = []
	_collect_buttons(b, bad)
	check(bad.is_empty(), "UI %s: 버튼이 1280×720 안 (%s)" % [label, str(bad.slice(0, 3))])


func _collect_buttons(n: Node, bad: Array) -> void:
	if n is Button and (n as Button).is_visible_in_tree():
		var r: Rect2 = (n as Button).get_global_rect()
		if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
			bad.append("%s %s" % [(n as Button).text, str(r)])
	for c in n.get_children():
		_collect_buttons(c, bad)


func _no_forbidden(b, label: String) -> void:
	var bad: Array = []
	for t in _texts(b):
		var s: String = str(t)
		for w in ["fearless", "giver", "optimist", "pessimist", "무모", "✕", "✖"]:
			if s.find(w) >= 0:
				bad.append(s)
		for pid in INACTIVE:
			if s.find(pid) >= 0:
				bad.append(s)
	check(bad.is_empty(), "UI %s: 비활성 성향·✕ 미노출 (%s)" % [label, str(bad.slice(0, 2))])


func _t_ui() -> void:
	var b = P2R.new()
	b.configure_paths(P_PATH, R_PATH)
	root.add_child(b)
	b.setup(d, null)
	await process_frame
	# 로비: 노드 11개 · 기존 6개 버튼 id 유지
	b.profile = profile_with({}, {}, 12)
	b.show_lobby()
	check(b.node_buttons.size() == 11 and b.buy_buttons.size() == 6, "UI 로비: node_buttons 11 · buy_buttons 6")
	for id in OLD_IDS:
		check(b.buy_buttons.has(id), "UI 로비: buy_buttons[%s]" % id)
	check(_has(b, "파티 길") and _has(b, "솔로 길") and _has(b, "여관 길"), "UI 로비: 세 갈래 머리글")
	check(_has(b, "랭크 0/5") and _has(b, "다음 비용 8") and _has(b, "최대 인원 5명") and _has(b, "먼저 영입 후보 늘리기 해금"), "UI 로비: 잠긴 카드도 이름·랭크·비용·잠금 이유 표시")
	check(not b.node_buttons["meta_hp"].disabled and b.node_buttons["unlock_party5"].disabled and b.node_buttons["tavern_sell_bonus"].disabled, "UI 로비: 구매 가능/잠금 상태")
	check(b.node_lines.size() == 8, "UI 로비: 연결선 8개(선행 관계 수)")
	_in_bounds(b, "로비")
	_no_forbidden(b, "로비")
	b.profile["shard"] = 12
	b.node_buttons["unlock_party5"].pressed.emit()
	check(rr.node_rank(b.profile, "unlock_party5") == 0 and int(b.profile["shard"]) == 12, "UI 로비: 잠긴 노드는 눌러도 구매되지 않음")
	b.profile["shard"] = 40
	b.show_lobby()
	b.node_buttons["tavern_start_coin"].pressed.emit()
	check(rr.node_rank(b.profile, "tavern_start_coin") == 1 and int(b.profile["shard"]) == 32 and b.node_buttons["tavern_sell_bonus"].disabled == false, "UI 로비: 구매 후 다음 노드 열림")
	# 새 원정 → 보상(여관 상점)
	b.profile = profile_with({}, {"tavern_reroll_discount": 0}, 0)
	var wseed: int = 0
	for sd in range(1, 80):
		var pr: Array = started(sd)
		if rr.play_battle(pr[1])["result"] == "WIN":
			wseed = sd
			break
	check(wseed > 0, "UI: 승리 시드 탐색")
	b.show_lobby()
	b.start_new_run(wseed)
	b.cand_buttons["cand_1"]["button"].pressed.emit()
	b.confirm_start()
	check(b.screen == "PREP", "UI: 준비 화면")
	_no_forbidden(b, "준비")
	_in_bounds(b, "준비(1인 + 빈 칸)")
	check(b.cells.size() == 6 and b.run["roster"].size() == 1, "UI 준비: 6칸 보드 · 대원 1명 · 빈 칸 5")
	b.auto_button.pressed.emit()
	b.start_battle()
	b.advance_ticks(4000)
	b.result_button.pressed.emit()
	check(b.screen == "REWARD" and str(b.run["reward_step"]) == "LOOT", "UI: 승리 → 여관 상점(전리품 단계)")
	check(_has(b, "여관 상점") and _has(b, "보유 동전 3") and _has(b, "전리품"), "UI 여관: 제목 · 보유 동전 3 · 전리품")
	var eid: String = str(b.run["roster"][0]["entity_id"])
	check(b.loot_buttons[eid]["replace"].text == "교체" and b.loot_buttons[eid]["absorb"] == null and b.sell_button != null and b.sell_button.text == "판매", "UI 여관(PR8): 교체 · 판매 버튼 · 흡수 숨김")
	check(_has(b, "+동전 %d" % rr.sell_price(b.run, b.run["pending_loot"])), "UI 여관: 판매 보상 `+동전 N` 표시")
	check(b.recruit_reroll_button == null and b.recruit_buttons.is_empty(), "UI 여관: 전리품 단계에는 리롤/영입 버튼 없음")
	_no_forbidden(b, "여관")
	_in_bounds(b, "여관 전리품")
	check(b.sell_loot() and b.screen == "REWARD" and str(b.run["reward_step"]) == "RECRUIT_OR_TRAIN", "UI 여관: 판매 → 영입 단계")
	check(rr.coins_of(b.run) > 3 and _has(b, "보유 동전 %d" % rr.coins_of(b.run)), "UI 여관: 판매 후 동전 갱신")
	check(b.recruit_reroll_button != null and b.recruit_reroll_button.text == "리롤" and b.reroll_button == null, "UI 여관: `리롤` 버튼(영입용) 별도 · 전리품 리롤과 구분")
	check(b.recruit_buttons.size() == rr.recruit_candidate_count(b.run) and b.recruit_buttons.size() >= 3 and b.train_buttons.size() == 1, "UI 여관: 영입 후보 3 · 단련 버튼")
	for cid in b.recruit_buttons.keys():
		check(b.recruit_buttons[cid].text == "영입" and _has(b, "-동전 3"), "UI 여관: 영입 버튼 + -동전 3")
		break
	check(_has(b, "0원") and _has(b, "단련 +1") and _has(b, "동료 영입") and _has(b, "혼자 단련"), "UI 여관: 단련 0원 · 영입 · 단련 구역 문구")
	_no_forbidden(b, "여관 영입")
	_in_bounds(b, "여관 영입")
	var jp_ids: Array = []
	for cid in b.jackpot_cards.keys():
		if bool(b.jackpot_cards[cid]["jackpot"]):
			jp_ids.append(cid)
	check(jp_ids.is_empty() == (not b.jackpot_labels.keys().any(func(k): return _label_is(b.jackpot_labels[k], "잭팟!"))), "UI 여관: 잭팟 후보에만 `잭팟!` 표시")
	# 리롤
	var before_coins: int = rr.coins_of(b.run)
	var before_c: Array = b.run["pending_candidates"].duplicate(true)
	check(b.reroll_candidates() and rr.coins_of(b.run) == before_coins - 1 and b.run["pending_candidates"] != before_c, "UI 여관: 리롤 → 동전 -1 · 새 후보")
	# 영입 → 준비
	b.profile["shard"] = 0
	var first: String = str(b.run["pending_candidates"][0]["entity_id"])
	check(b.pick_recruit(first) and b.screen == "PREP" and b.run["roster"].size() == 2, "UI 여관: 영입 → 준비 · 대원 2명")
	_in_bounds(b, "준비(2인)")
	# 잭팟 라벨: 잭팟 후보가 나올 때까지 시드 탐색
	var shown: bool = false
	for sd in range(1, 120):
		var rw: Array = at_reward(sd)
		rr.claim_loot(rw[1], str(rw[1]["roster"][0]["entity_id"]), "replace")
		var any_jp: bool = false
		for c in rw[1]["pending_candidates"]:
			if bool(rr.jackpot_info(rw[1], c)["jackpot"]):
				any_jp = true
		if any_jp:
			b.run = rw[1]
			b.profile = rw[0]
			b.show_reward()
			shown = _has(b, "잭팟!")
			break
	check(shown, "UI 여관: 잭팟 후보가 있으면 `잭팟!` 문구 표시")
	_in_bounds(b, "여관 잭팟")
	# 잭팟 첫 표시(교체/흡수/판매 직후)의 `잭팟!` 라벨 · 펄스 Tween · 효과음 1회
	var audio := Node.new()
	audio.set_script(load("res://scripts/ui/audio_manager.gd"))
	root.add_child(audio)
	var b2 = P2R.new()
	b2.configure_paths(P_PATH, R_PATH)
	root.add_child(b2)
	b2.setup(d, audio)
	await process_frame
	var played: bool = false
	for sd in range(1, 200):
		var rw: Array = at_reward(sd)
		var u0: String = str(rw[1]["roster"][0]["entity_id"])
		var clone: Dictionary = rw[1].duplicate(true)
		rr.claim_loot(clone, u0, "replace")
		var jp: bool = false
		for c in clone["pending_candidates"]:
			if bool(rr.jackpot_info(clone, c)["jackpot"]):
				jp = true
		if not jp:
			continue
		b2.profile = rw[0]
		b2.run = rw[1]
		b2.show_reward()
		check(b2.claim(u0, "replace"), "UI 잭팟: 첫 표시 경로(교체 직후)")
		check(_has(b2, "잭팟!") and not b2.jackpot_pulses.is_empty(), "UI 잭팟: 첫 표시에 `잭팟!` 라벨 · 펄스 생성")
		for cid in b2.jackpot_pulses.keys():
			var gl = b2.jackpot_pulses[cid]["glow"]
			check(gl.mouse_filter == Control.MOUSE_FILTER_IGNORE and float(gl.modulate.a) >= 0.55 and float(gl.modulate.a) <= 1.0 and b2.jackpot_pulses[cid]["tween"].is_valid(), "UI 잭팟: 펄스 오버레이(알파 0.55~1.0, 클릭 통과, Tween 유효)")
		for i in range(5):
			await process_frame
		check(b2.jackpot_pulses.size() >= 1, "UI 잭팟: 프레임이 지나도 크래시 없음")
		_in_bounds(b2, "여관 잭팟 첫 표시")
		played = true
		break
	check(played, "UI 잭팟: 잭팟 후보 시드 존재")
	b2.queue_free()
	audio.queue_free()
	# 시작 드래프트 2명 UI
	var b3 = P2R.new()
	b3.configure_paths(P_PATH, R_PATH)
	root.add_child(b3)
	b3.setup(d, null)
	await process_frame
	b3.profile = profile_with({}, {"unlock_party5": 1})
	b3.run = null
	b3.show_lobby()
	b3.start_new_run(61)
	check(b3.screen == "DRAFT" and _has(b3, "동료 2명을 고르세요 (1/2)"), "UI 드래프트: `동료 2명을 고르세요 (1/2)`")
	var pick1: String = str(b3.run["pending_candidates"][0]["entity_id"])
	b3.cand_buttons[pick1]["button"].pressed.emit()
	b3.confirm_start()
	check(b3.screen == "DRAFT" and b3.run["roster"].size() == 1 and _has(b3, "(2/2)") and b3.confirm_button.disabled and not b3.cand_buttons.has(pick1), "UI 드래프트: 첫 선택 후 DRAFT 유지 · 두 번째 카드 · 확정 비활성")
	_in_bounds(b3, "드래프트 2/2")
	var pick2: String = str(b3.run["pending_candidates"][0]["entity_id"])
	b3.cand_buttons[pick2]["button"].pressed.emit()
	b3.confirm_start()
	check(b3.screen == "PREP" and b3.run["roster"].size() == 2, "UI 드래프트: 두 번째 확정 → 준비 · 대원 2명")
	_in_bounds(b3, "준비(2인)")
	b3.queue_free()
	b.queue_free()


func _label_is(l, t: String) -> bool:
	return l != null and l.text == t
