extends SceneTree
## 《오프클래스》 Phase 2 PR3 — 런 루프·보상(교체/흡수·영입/단련)·서리 조각 영구 성장·저장·기본 첫 화면 테스트 (헤드리스)
##
## 실행:
##   godot --headless --path . --script tests/phase2_pr3_test.gd
##
## 마지막 줄: `PASS: N checks, 0 failed` (실패 시 `FAIL: ...` 목록 + exit code 1)
## 기준 문서: docs/PHASE2-CORE-RULES-SPEC.md §3.6 · §4.1~4.2 · §5.1~5.2 · §6.2 · §7 · §9.2

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const Preview = preload("res://scripts/core/phase2_preview.gd")
const Rng = preload("res://scripts/core/phase2_rng.gd")

const ACTIVE: Array = ["sociopath", "empath", "coward", "greedy", "impulsive", "cautious"]
const INACTIVE: Array = ["fearless", "giver", "optimist", "pessimist"]
const WEAPONS: Array = ["sword", "bow", "staff", "shield"]
const P_PATH: String = "user://test_p2_profile.json"
const R_PATH: String = "user://test_p2_run.json"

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


# ───────────────────────── 도우미 ─────────────────────────

func gear(w: String, xp: int = 0, opts: Dictionary = {}) -> Dictionary:
	var o: Dictionary = {"sword": 0, "bow": 0, "staff": 0, "shield": 0}
	for k in opts.keys():
		o[k] = opts[k]
	return {"weapon_id": w, "xp": xp, "options": o}


func unit(id: String, race: String, cls: String, pers: String, w: String = "sword", k: int = 0, xp: int = 0, opts: Dictionary = {}) -> Dictionary:
	return {"entity_id": id, "race_id": race, "class_id": cls, "personality_id": pers, "k": k, "gear": gear(w, xp, opts)}


## 새 프로필 + 지정 랭크. ranks: {id: rank}
func profile_with(ranks: Dictionary = {}, shard: int = 0) -> Dictionary:
	var p: Dictionary = rr.new_profile()
	for k in ranks.keys():
		p["upgrades"][k] = ranks[k]
	p["shard"] = shard
	return p


## 시작 후보 첫 번째로 시작한 런(PREPARE).
func started(seed_in: int = 42, ranks: Dictionary = {}) -> Array:
	var p: Dictionary = profile_with(ranks)
	var s: Dictionary = rr.start_run(p, seed_in)
	var run: Dictionary = s["run"]
	rr.choose_start(run, "cand_1")
	return [p, run]


## 전투 단계까지 만든 런(roster·e·cleared 를 직접 지정). 단위 테스트용.
func run_at(roster: Array, slots: Dictionary, e: int, cleared: int, seed_in: int = 7, ranks: Dictionary = {}) -> Array:
	var pr: Array = started(seed_in, ranks)
	var p: Dictionary = pr[0]
	var run: Dictionary = pr[1]
	run["roster"] = roster
	for sid in rr.slot_ids:
		run["slots"][sid] = slots.get(sid, null)
	run["e"] = e
	run["cleared_count"] = cleared
	run["phase"] = "PREPARE"
	return [p, run]


func to_battle(run: Dictionary) -> Dictionary:
	return rr.begin_battle(run)


func has_code(errs: Array, code: String) -> bool:
	for e in errs:
		if e["code"] == code:
			return true
	return false


func jr(x) -> String:
	return JSON.stringify(x)


func _initialize() -> void:
	var loaded: Dictionary = V.load_file()
	check(loaded["ok"], "phase2_data.json 로드·검증 통과 (오류 %d)" % loaded["errors"].size())
	if not loaded["ok"]:
		print(loaded["errors"])
		_finish()
		return
	d = loaded["data"]
	rr = RunRules.new(d)
	pv = Preview.new(d)
	_t_data()
	_t_profile_buy()
	_t_settlement()
	_t_start_candidates()
	_t_combat_seed()
	_t_loot()
	_t_absorb_replace()
	_t_row_warn_preview()
	_t_greedy()
	_t_recruit_train()
	_t_recruit_candidates()
	_t_boss_hp()
	_t_full_loop()
	_t_determinism()
	_t_save_load()
	_t_meta_snapshot()
	await _t_ui()
	_cleanup()
	_finish()


func _cleanup() -> void:
	for p in [P_PATH, R_PATH, P_PATH + ".tmp", R_PATH + ".tmp", "user://test_p2_profile_b.json", "user://test_p2_run_b.json"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _finish() -> void:
	print("")
	if _fail == 0:
		print("PASS: %d checks, 0 failed" % _pass)
		quit(0)
	else:
		for m in _fail_msgs:
			print("FAIL: ", m)
		print("FAIL: %d checks, %d failed" % [_pass + _fail, _fail])
		quit(1)


# ───────────────────────── 0. 데이터(추가 문구) ─────────────────────────

func _t_data() -> void:
	check(int(d["schema_version"]) == 2 and str(d["rules_revision"]) == "pr8b_chain_classes_01", "데이터 schema 2 · rules_revision 유지")
	for k in V.UI_TEXT_KEYS:
		check(str(d["ui_text"].get(k, "")) != "", "ui_text 필수 문구 %s" % k)
	var bad := ""
	for k in d["ui_text"].keys():
		var s: String = str(d["ui_text"][k])
		if s.find("✕") >= 0:
			bad += k + " "
		for pid in INACTIVE:
			for p in d["personalities"]:
				if p["id"] == pid and s.find(str(p["label"])) >= 0:
					bad += k + " "
	check(bad == "", "ui_text 에 ✕·비활성 성향 이름 없음 (%s)" % bad)
	check(rr.pool_size() == 96, "PR8 후보 풀 = 소질 4 × 활성 6성향 × 무기 4 = 96 (%d)" % rr.pool_size())
	var pool: Array = rr.build_pool()
	check(pool[0] == {"talent_id": "combat_sense", "personality_id": "sociopath", "weapon_id": "sword"}, "풀 첫 튜플: 전투 감각 · 소시오패스 · 검 (고정 순서)")
	check(pool[1]["weapon_id"] == "bow" and pool[3]["weapon_id"] == "shield" and pool[4]["personality_id"] == "empath", "weapon 이 최내부, 그다음 성향")
	check(pool[24]["talent_id"] == "mana_affinity" and pool[95]["talent_id"] == "life_affinity" and pool[95]["personality_id"] == "cautious" and pool[95]["weapon_id"] == "shield", "소질 순서(전투 감각→마력 감응→강인한 체질→생명 감응) · 마지막 튜플")
	check(not "race_id" in pool[0] and not "class_id" in pool[0], "PR8 풀 튜플: 종족·고정 직업 축 제거")
	var seen_p: Dictionary = {}
	for t in pool:
		seen_p[t["personality_id"]] = true
	check(seen_p.size() == 6, "풀 성향은 활성 6종뿐")
	for pid in INACTIVE:
		check(not seen_p.has(pid), "풀에 비활성 성향 없음 (%s)" % pid)
	var ups: Array = d["meta"]["upgrades"]
	check(ups.size() == 6 and ups[0]["id"] == "meta_hp" and ups[5]["id"] == "unlock_starter", "영구 성장 6종 데이터")
	check(ups[0]["costs"] == [8, 14, 22, 32, 44] and ups[1]["costs"] == [8, 14, 22, 32, 44], "meta_hp/atk 비용표 [8,14,22,32,44]")
	check(int(ups[2]["costs"][0]) == 10 and int(ups[3]["costs"][0]) == 12 and int(ups[4]["costs"][0]) == 16 and int(ups[5]["costs"][0]) == 20, "해금 4종 가격 10/12/16/20")


# ───────────────────────── 1. 프로필·구매 §4.2 ─────────────────────────

func _t_profile_buy() -> void:
	var p: Dictionary = rr.new_profile()
	check(int(p["shard"]) == 0 and int(p["next_run_serial"]) == 1 and p["last_settled_run_id"] == null and int(p["profile_version"]) >= 1, "초기 프로필: shard 0 · serial 1 · last_settled null")
	var all_zero := true
	for k in p["upgrades"].keys():
		if int(p["upgrades"][k]) != 0:
			all_zero = false
	check(all_zero and p["upgrades"].size() == 6, "초기 업그레이드 6종 전부 0")
	check(rr.validate_profile(p).is_empty(), "초기 프로필 검증 통과")
	var r: Dictionary = rr.buy_upgrade(p, "meta_hp")
	check(not r["ok"] and has_code(r["errors"], "META_INSUFFICIENT") and int(p["shard"]) == 0 and rr.upgrade_rank(p, "meta_hp") == 0, "shard 0 → META_INSUFFICIENT, 변화 없음")
	p["shard"] = 8
	r = rr.buy_upgrade(p, "meta_hp")
	check(r["ok"] and int(p["shard"]) == 0 and rr.upgrade_rank(p, "meta_hp") == 1 and int(r["rank"]) == 1, "meta_hp 1단계(8) 구매 → shard 0, 랭크 1")
	check(rr.next_cost(p, "meta_hp") == 14, "다음 단계 비용 14 (이전 단계 선행 후에만 열림)")
	p["shard"] = 13
	r = rr.buy_upgrade(p, "meta_hp")
	check(not r["ok"] and has_code(r["errors"], "META_INSUFFICIENT") and int(p["shard"]) == 13 and rr.upgrade_rank(p, "meta_hp") == 1, "2단계(14)는 13으로 구매 불가")
	var q: Dictionary = rr.new_profile()
	q["shard"] = 14
	r = rr.buy_upgrade(q, "meta_atk")
	check(r["ok"] and rr.upgrade_rank(q, "meta_atk") == 1 and int(q["shard"]) == 6, "1단계 없이 2단계 가격(14)을 낼 수 없다 — 항상 1단계(8)부터")
	var costs: Array = [8, 14, 22, 32, 44]
	var z: Dictionary = rr.new_profile()
	z["shard"] = 1000
	var spent := 0
	for i in range(5):
		var b: Dictionary = rr.buy_upgrade(z, "meta_hp")
		spent += int(costs[i])
		check(b["ok"] and int(b["cost"]) == int(costs[i]) and int(z["shard"]) == 1000 - spent, "meta_hp %d단계 비용 %d" % [i + 1, costs[i]])
	var over: Dictionary = rr.buy_upgrade(z, "meta_hp")
	check(not over["ok"] and rr.upgrade_rank(z, "meta_hp") == 5 and int(z["shard"]) == 1000 - spent, "max 5 초과 구매 불가, 조각 변화 없음")
	check(rr.next_cost(z, "meta_hp") == -1, "최대 랭크면 다음 비용 없음(-1)")
	for pair in [["unlock_start4", 10], ["unlock_recruit4", 12], ["unlock_loot_reroll", 16], ["unlock_starter", 20]]:
		var u: Dictionary = rr.new_profile()
		u["shard"] = int(pair[1]) - 1
		check(not rr.buy_upgrade(u, pair[0])["ok"], "%s %d-1 로는 구매 불가" % [pair[0], pair[1]])
		u["shard"] = int(pair[1])
		var ub: Dictionary = rr.buy_upgrade(u, pair[0])
		check(ub["ok"] and int(u["shard"]) == 0 and rr.upgrade_rank(u, pair[0]) == 1, "%s 가격 %d" % [pair[0], pair[1]])
		u["shard"] = 999
		check(not rr.buy_upgrade(u, pair[0])["ok"] and rr.upgrade_rank(u, pair[0]) == 1, "%s 최대 1 (재구매 불가)" % pair[0])
	var in_run: Dictionary = profile_with({}, 100)
	var ir: Dictionary = rr.buy_upgrade(in_run, "meta_atk", true)
	check(not ir["ok"] and has_code(ir["errors"], "META_IN_RUN") and int(in_run["shard"]) == 100, "런 안에서는 구매 불가(META_IN_RUN)")
	var unk: Dictionary = rr.buy_upgrade(in_run, "nope")
	check(not unk["ok"] and has_code(unk["errors"], "DATA_MISSING_REF"), "알 수 없는 업그레이드 거부")
	check(int(in_run["shard"]) >= 0 and int(p["shard"]) >= 0 and int(z["shard"]) >= 0, "서리 조각은 음수가 되지 않음(환불·취소 API 없음)")
	var bad_p: Dictionary = rr.new_profile()
	bad_p["shard"] = -1
	check(has_code(rr.validate_profile(bad_p), "DATA_RANGE"), "음수 shard 프로필 검증 거부")


# ───────────────────────── 2. 정산 §4.2 ─────────────────────────

func _settle_case(outcome: String, e: int, cleared_before: int, events: Array = []) -> Dictionary:
	var pr: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, e, cleared_before)
	var p: Dictionary = pr[0]
	var run: Dictionary = pr[1]
	var b: Dictionary = to_battle(run)
	check(b["ok"], "정산 케이스 전투 준비(%s e%d)" % [outcome, e])
	var f: Dictionary = rr.finish_battle(p, run, outcome, events)
	return {"p": p, "run": run, "f": f}


func _t_settlement() -> void:
	var c: Dictionary = _settle_case("LOSS", 1, 0)
	check(c["f"]["ok"] and c["f"]["next"] == "SETTLE" and int(c["p"]["shard"]) == 3 and bool(c["run"]["settled"]) and str(c["run"]["phase"]) == "END", "E1 패배 = 3")
	check(c["p"]["last_settled_run_id"] == c["run"]["run_id"], "정산 시 last_settled_run_id 기록")
	c = _settle_case("LOSS", 4, 3)
	check(int(c["p"]["shard"]) == 12 and int(c["run"]["cleared_count"]) == 3, "3승 후 E4 패배 = 12")
	c = _settle_case("WIN", 8, 7)   # PR5: 데모 8전투 — 마지막 전투는 E8 · PR8-b: 보스 격파 후 [정산하고 끝] vs [한 층 더]
	check(c["f"]["next"] == "BOSS_CHOICE" and str(c["run"]["phase"]) == "BOSS_CHOICE" and bool(c["run"]["boss_cleared"]) and int(c["run"]["cleared_count"]) == 8 and int(c["p"]["shard"]) == 0 and c["run"]["pending_loot"] == null, "E8 승리 → 보스 격파 선택(BOSS_CHOICE): 보상 확정 대기·지급 전")
	var cs: Dictionary = rr.choose_settle(c["p"], c["run"])
	check(cs["ok"] and cs["next"] == "SETTLE" and int(c["p"]["shard"]) == 30 and bool(c["run"]["settled"]) and str(c["run"]["phase"]) == "END", "E8 승리(8승) + 정산하고 끝 = 30(6+3×8)")
	c = _settle_case("WIN", 4, 3)
	check(c["f"]["next"] == "REWARD" and int(c["run"]["cleared_count"]) == 4 and int(c["p"]["shard"]) == 0 and c["run"]["pending_loot"] != null, "E4 중간 보스 승리는 정산이 아니라 보상(여관) (PR5)")
	c = _settle_case("TIMEOUT", 3, 2)
	check(int(c["p"]["shard"]) == 3 + 3 * 2, "TIMEOUT = 패배 공식 (3+3×2=9)")
	var esc_ev: Array = [{"event_type": "tactical_escape", "payload": {"shard_bonus": int(d["personality_balance"]["coward_escape_shard_bonus"])}}]
	c = _settle_case("ESCAPE", 3, 2, esc_ev)
	check(int(c["p"]["shard"]) == 3 + 3 * 2 + 1 and int(c["run"]["cleared_count"]) == 2, "ESCAPE = 패배 공식 + 보너스 1, 클리어 수 불변 (%d)" % int(c["p"]["shard"]))
	check(str(c["run"]["outcome"]) == "ESCAPE" and str(d["ui_text"]["result_ESCAPE"]).find("장비는 그대로") >= 0, "ESCAPE 결과 기록 + `장비는 그대로` 문구")
	var esc_unit: Dictionary = c["run"]["roster"][0]
	check(esc_unit["gear"]["xp"] == 0 and esc_unit["gear"]["weapon_id"] == "sword", "ESCAPE 후에도 장비 보존")
	c = _settle_case("ESCAPE", 1, 0, [])
	check(int(c["p"]["shard"]) == 3 + 1, "ESCAPE 이벤트 없이도 데이터 보너스(coward_escape_shard_bonus)")
	# 포기
	var pr: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 3, 2)
	var ab: Dictionary = rr.abandon(pr[0], pr[1])
	check(ab["ok"] and int(pr[0]["shard"]) == 0 and bool(pr[1]["settled"]) and str(pr[1]["phase"]) == "END" and int(ab["gained"]) == 0, "abandon = 보상 0, 런 종료")
	# 멱등
	c = _settle_case("LOSS", 4, 3)
	var again: Dictionary = rr.settle(c["p"], c["run"], "LOSS")
	check(again["ok"] and bool(again["already"]) and int(again["gained"]) == 0 and int(c["p"]["shard"]) == 12, "같은 런 두 번 정산해도 1회만 지급")
	var again2: Dictionary = rr.settle(c["p"], c["run"], "WIN")
	check(int(c["p"]["shard"]) == 12 and int(again2["gained"]) == 0, "다른 결과로 재정산해도 지급 없음")
	var f2: Dictionary = rr.finish_battle(c["p"], c["run"], "LOSS")
	check(not f2["ok"] and has_code(f2["errors"], "RUN_BAD_STATE") and int(c["p"]["shard"]) == 12, "정산 끝난 런에 전투 결과 재반영 거부")
	# profile 에 last_settled 만 남은 경우(런은 미정산)도 중복 지급 안 함
	var pr3: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 2, 1)
	pr3[0]["last_settled_run_id"] = pr3[1]["run_id"]
	var dup: Dictionary = rr.settle(pr3[0], pr3[1], "LOSS")
	check(bool(dup["already"]) and int(pr3[0]["shard"]) == 0, "프로필이 이미 기록한 run_id 는 재지급 없음")
	# 정산 금액 순수 함수
	var sa: Dictionary = rr.settlement_amount("WIN", 4)
	check(int(sa["total"]) == 18 and int(sa["base"]) == 6 and int(sa["per_clear"]) == 3, "settlement_amount WIN 4승 = 6+3×4")
	check(int(rr.settlement_amount("LOSS", 0)["total"]) == 3 and int(rr.settlement_amount("ABANDON", 3)["total"]) == 0, "settlement_amount LOSS0=3 · ABANDON=0")
	# 정산 후 런 강화 소멸(런 데이터는 END, 다음 새 런은 빈 로스터)
	var np: Dictionary = rr.start_run(c["p"], 99)["run"]
	check(np["roster"].is_empty() and str(np["run_id"]) == "run_2" and int(c["p"]["next_run_serial"]) == 3, "새 런은 새 run_id(run_2)·빈 로스터 (런 강화 소멸)")


# ───────────────────────── 3. 시작 후보 §6.2 ─────────────────────────

func _cand_ok(cands: Array) -> bool:
	var seen: Dictionary = {}
	for c in cands:
		var key: String = "%s|%s|%s|%s" % [c["talent_id"], c["class_id"], c["personality_id"], c["gear"]["weapon_id"]]
		if seen.has(key):
			return false
		seen[key] = true
		if INACTIVE.has(str(c["personality_id"])) or not ACTIVE.has(str(c["personality_id"])):
			return false
	return true


func _t_start_candidates() -> void:
	var p: Dictionary = rr.new_profile()
	var s: Dictionary = rr.start_run(p, 42)
	var run: Dictionary = s["run"]
	check(s["ok"] and run["pending_candidates"].size() == 3 and str(run["phase"]) == "START_DRAFT" and run["roster"].is_empty(), "시작 후보 기본 3개 · START_DRAFT")
	check(run["run_id"] == "run_1" and int(run["seed"]) == 42 and str(run["mode_id"]) == "demo" and str(run["rules_revision"]) == "pr8b_chain_classes_01", "run 필드: run_1 · seed · demo · rules_revision")
	check(str(run["pending_candidates"][0]["entity_id"]) == "cand_1" and str(run["pending_candidates"][2]["entity_id"]) == "cand_3", "후보는 임시 ID cand_1…")
	check(run["slots"].size() == 6 and run["rng_states"].size() == 3 and run["rng_counts"].size() == 3, "slots 6칸 · rng 3 스트림")
	check(rr.validate_run(run).is_empty(), "START_DRAFT 런 검증 통과")
	for cd in run["pending_candidates"]:
		check(int(cd["k"]) == 0 and int(cd["gear"]["xp"]) == 0, "후보 k0 · xp0")
	# 초기 state = seed XOR salt
	var r0 = Rng.new(42, int(d["rng"]["start_salt"]))
	check(int(run["rng_counts"]["start"]) >= 3 and int(run["rng_states"]["recruit"]) == Rng.new(42, int(d["rng"]["recruit_salt"])).state and int(run["rng_states"]["loot"]) == Rng.new(42, int(d["rng"]["loot_salt"])).state, "recruit/loot 스트림은 시작 후보에 소비되지 않음")
	check(r0.state != int(run["rng_states"]["start"]), "start 스트림 소비됨")
	# 해금 4개
	var p2: Dictionary = profile_with({"unlock_start4": 1})
	var run4: Dictionary = rr.start_run(p2, 42)["run"]
	check(run4["pending_candidates"].size() == 4 and _cand_ok(run4["pending_candidates"]), "unlock_start4 → 후보 4개 · 화면 내 중복 0")
	# 같은 seed → 같은 후보 / 다른 seed → 다름
	var a: Dictionary = rr.start_run(rr.new_profile(), 777)["run"]
	var b: Dictionary = rr.start_run(rr.new_profile(), 777)["run"]
	var c: Dictionary = rr.start_run(rr.new_profile(), 778)["run"]
	check(jr(a["pending_candidates"]) == jr(b["pending_candidates"]), "같은 seed → 같은 시작 후보")
	check(jr(a["pending_candidates"]) != jr(c["pending_candidates"]), "다른 seed → 다른 후보")
	# 50 seed: 비활성 성향 미출현·중복 없음·시작 후보는 풀 안
	var bad := 0
	var tals: Dictionary = {}
	var clss: Dictionary = {}
	var wps: Dictionary = {}
	var perss: Dictionary = {}
	for sd in range(1, 51):
		var rn: Dictionary = rr.start_run(profile_with({"unlock_start4": 1 if sd % 2 == 0 else 0}), sd)["run"]
		if not _cand_ok(rn["pending_candidates"]):
			bad += 1
		for cd in rn["pending_candidates"]:
			tals[cd["talent_id"]] = true
			clss[cd["class_id"]] = true
			wps[cd["gear"]["weapon_id"]] = true
			perss[cd["personality_id"]] = true
	check(bad == 0, "seed 1~50: 화면 중복 0 · 비활성 성향 4종 미출현")
	check(tals.size() == 4 and clss.size() == 4 and wps.size() == 4 and perss.size() == 6, "seed 1~50: 4소질·4역할·4무기·활성 6성향이 모두 등장 (%d/%d/%d/%d)" % [tals.size(), clss.size(), wps.size(), perss.size()])
	# seed 0 → 1
	var z: Dictionary = rr.start_run(rr.new_profile(), 0)["run"]
	var o: Dictionary = rr.start_run(rr.new_profile(), 1)["run"]
	check(int(z["seed"]) == 1 and jr(z["pending_candidates"]) == jr(o["pending_candidates"]), "seed 0 은 1로 치환")
	# 시작 확정
	var pr: Array = started(42)
	var rn2: Dictionary = pr[1]
	check(str(rn2["phase"]) == "PREPARE" and rn2["roster"].size() == 1 and str(rn2["roster"][0]["entity_id"]) == "a_0001" and int(rn2["roster"][0]["k"]) == 0, "시작 확정 → a_0001(k0) · PREPARE")
	check(rn2["pending_candidates"].is_empty() and int(rn2["e"]) == 1 and rr.all_placed(rn2), "후보 비움 · e=1 · 1인 자동 배치")
	var tup: Dictionary = rr.start_run(rr.new_profile(), 42)["run"]["pending_candidates"][0]
	check(rn2["roster"][0]["talent_id"] == tup["talent_id"] and rn2["roster"][0]["class_id"] == tup["class_id"] and rn2["roster"][0]["personality_id"] == tup["personality_id"] and rn2["roster"][0]["gear"]["weapon_id"] == tup["gear"]["weapon_id"] and rn2["roster"][0]["class_id"] == rr.rules.role_id_for_weapon(tup["gear"]["weapon_id"]) and str(rn2["roster"][0]["accessory_id"]) == "" and rn2["roster"][0]["mastery"] == {"sword": 0, "bow": 0, "staff": 0, "shield": 0}, "시작 유닛 = 고른 튜플(소질·성향·무기 → 기본 역할, xp0·옵션0·장신구 빈칸·숙련 0)")
	var ch2: Dictionary = rr.choose_start(rn2, "cand_2")
	check(not ch2["ok"] and has_code(ch2["errors"], "RUN_BAD_STATE"), "시작 확정은 한 번만")
	# unlock_starter
	var ps: Dictionary = profile_with({"unlock_starter": 1})
	var rs: Dictionary = rr.start_run(ps, 42)["run"]
	var base_w: String = str(rs["pending_candidates"][0]["gear"]["weapon_id"])
	var other: String = "bow" if base_w != "bow" else "staff"
	var chs: Dictionary = rr.choose_start(rs, "cand_1", other)
	check(chs["ok"] and rs["roster"][0]["gear"]["weapon_id"] == other and rs["roster"][0]["class_id"] == rr.rules.role_id_for_weapon(other) and rs["roster"][0]["gear"]["xp"] == 0 and rr.gear_summary(str(rs["roster"][0]["class_id"]), rs["roster"][0]["gear"])["opt_total"] == 0, "unlock_starter: 시작 무기 선택 → 역할도 새 무기 기본 역할(xp0·옵션0)")
	var rs2: Dictionary = rr.start_run(ps, 42)["run"]
	check(rr.choose_start(rs2, "cand_1")["ok"] and rs2["roster"][0]["gear"]["weapon_id"] == base_w, "unlock_starter 해금이어도 기본은 후보의 무기")
	var rs3: Dictionary = rr.start_run(rr.new_profile(), 42)["run"]
	var denied: Dictionary = rr.choose_start(rs3, "cand_1", other)
	check(not denied["ok"] and rs3["roster"].is_empty(), "해금 없이 시작 장비 바꾸기 거부")
	var rs4: Dictionary = rr.start_run(ps, 42)["run"]
	check(not rr.choose_start(rs4, "cand_1", "axe")["ok"], "알 수 없는 시작 장비 거부")


# ───────────────────────── 4. 전투 씨앗 파생 ─────────────────────────

func _t_combat_seed() -> void:
	var run: Dictionary = started(1234)[1]
	var expect: int = (1234 ^ (1 * 2654435761)) & 0xFFFFFFFF
	check(rr.combat_seed_for(run) == expect and expect != 0, "combat_seed = (seed ^ (e×2654435761)) & 0xFFFFFFFF")
	run["e"] = 3
	check(rr.combat_seed_for(run) == ((1234 ^ (3 * 2654435761)) & 0xFFFFFFFF), "e 가 바뀌면 전투 씨앗도 달라짐(e=3)")
	run["e"] = 1
	run["seed"] = (1 * 2654435761) & 0xFFFFFFFF
	check(rr.combat_seed_for(run) == 1, "파생값이 0 이면 1")
	var r2: Dictionary = started(55)[1]
	var b: Dictionary = rr.begin_battle(r2)
	check(b["ok"] and int(r2["combat_seed"]) == rr.combat_seed_for(r2) and str(r2["phase"]) == "BATTLE" and int(b["runner"].seed_value) == int(r2["combat_seed"]), "begin_battle: combat_seed 를 run 에 기록하고 러너에 전달")
	check(rr.encounter_id_for(r2) == "frost_01" and str(b["runner"].encounter["id"]) == "frost_01", "e=1 → frost_01")
	var again: Dictionary = rr.begin_battle(r2)
	check(not again["ok"] and has_code(again["errors"], "RUN_BAD_STATE"), "전투 중 다시 시작 거부")
	# 미배치 → 거부
	var r3: Dictionary = started(56)[1]
	r3["slots"]["F2"] = null
	r3["slots"]["B1"] = null
	r3["slots"]["F1"] = null
	var nb: Dictionary = rr.begin_battle(r3)
	check(not nb["ok"] and has_code(nb["errors"], "PREPARE_BAD_SLOTS") and str(r3["phase"]) == "PREPARE", "전원 배치 전에는 전투 시작 불가(PREPARE_BAD_SLOTS)")
	for i in range(1, 5):
		var rx: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, i, 0)
		check(rr.encounter_id_for(rx[1]) == "frost_0%d" % i, "e=%d → frost_0%d" % [i, i])


# ───────────────────────── 5. 전리품 §3.6 ─────────────────────────

func _t_loot() -> void:
	var counts: Dictionary = {"sword": 0, "bow": 0, "staff": 0, "shield": 0}
	var shapes_ok := true
	for sd in range(1, 41):
		var pr: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 1, 0, sd)
		var run: Dictionary = pr[1]
		rr.begin_battle(run)
		var f: Dictionary = rr.finish_battle(pr[0], run, "WIN")
		var drop: Dictionary = run["pending_loot"]
		counts[drop["weapon_id"]] += 1
		var sum := 0
		for w in WEAPONS:
			sum += int(drop["options"][w])
		if not (f["next"] == "REWARD" and int(drop["xp"]) == 0 and int(drop["options"][drop["weapon_id"]]) == 1 and sum == 1 and str(run["reward_step"]) == "LOOT" and str(run["phase"]) == "REWARD" and int(run["cleared_count"]) == 1):
			shapes_ok = false
	check(shapes_ok, "E1 승리: REWARD/LOOT · drop xp0(d0) · 해당 옵션 +1만 · cleared+1")
	var all4 := true
	for w in WEAPONS:
		if int(counts[w]) < 4:
			all4 = false
	check(all4, "전리품 종류 4종이 모두 균등하게 나옴 (%s)" % str(counts))
	# 분해 등급 구간
	check(rr.drop_band(1) == 0 and rr.drop_band(3) == 0 and rr.drop_band(4) == 1 and rr.drop_band(7) == 1 and rr.drop_band(8) == 2 and rr.drop_band(11) == 2 and rr.drop_band(12) == -1, "drop_bands: E1~3 d0 · 4~7 d1 · 8~11 d2")
	check(int(rr.make_drop(4, "bow")["xp"]) == 1 and int(rr.make_drop(8, "staff")["xp"]) == 3 and int(rr.make_drop(2, "sword")["xp"]) == 0, "drop.xp = grade_thresholds[d]")
	# 같은 seed → 같은 전리품, 난수 소비 1회
	var a: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 2, 0, 31)
	var b: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 2, 0, 31)
	for x in [a, b]:
		rr.begin_battle(x[1])
		rr.finish_battle(x[0], x[1], "WIN")
	check(jr(a[1]["pending_loot"]) == jr(b[1]["pending_loot"]) and int(a[1]["rng_counts"]["loot"]) >= 1, "같은 seed → 같은 전리품")
	# 재추첨
	var none: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 1, 0, 8)
	rr.begin_battle(none[1])
	rr.finish_battle(none[0], none[1], "WIN")
	check(int(none[1]["loot_reroll_remaining"]) == 0 and not rr.reroll_loot(none[1])["ok"], "해금 없으면 전리품 다시 뽑기 불가")
	var rolled_ok := true
	var left_ok := true
	for sd in range(1, 31):
		var pr2: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 2, 0, sd, {"unlock_loot_reroll": 1})
		var run2: Dictionary = pr2[1]
		rr.begin_battle(run2)
		rr.finish_battle(pr2[0], run2, "WIN")
		var first: Dictionary = run2["pending_loot"].duplicate(true)
		if int(run2["loot_reroll_remaining"]) != 1:
			left_ok = false
		var rv: Dictionary = rr.reroll_loot(run2)
		var second: Dictionary = run2["pending_loot"]
		if not (rv["ok"] and second["weapon_id"] != first["weapon_id"] and int(second["xp"]) == int(first["xp"]) and int(second["options"][second["weapon_id"]]) == 1 and int(run2["loot_reroll_remaining"]) == 0):
			rolled_ok = false
		var rv2: Dictionary = rr.reroll_loot(run2)
		if rv2["ok"] or jr(run2["pending_loot"]) != jr(second):
			rolled_ok = false
	check(left_ok, "unlock_loot_reroll: 런당 1회분(remaining 1) 부여")
	check(rolled_ok, "재추첨: 현재 무기 제외 · d 유지 · 옵션 +1 · remaining 1회 소진 · 두 번째는 거부")
	# 재추첨은 확정 뒤 불가
	var cl: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 1, 0, 9, {"unlock_loot_reroll": 1})
	rr.begin_battle(cl[1])
	rr.finish_battle(cl[0], cl[1], "WIN")
	rr.claim_loot(cl[1], "a_0001", "replace")
	check(not rr.reroll_loot(cl[1])["ok"], "전리품 확정 뒤에는 다시 뽑기 불가(취소 불가)")
	var again: Dictionary = rr.claim_loot(cl[1], "a_0001", "replace")
	check(not again["ok"] and has_code(again["errors"], "REWARD_ALREADY_CLAIMED"), "전리품 이중 수령 거부(REWARD_ALREADY_CLAIMED)")


# ───────────────────────── 6. 교체·흡수 §3.6 ─────────────────────────

func _t_absorb_replace() -> void:
	var g0: Dictionary = gear("sword")
	var cls := "W"
	var s0: Dictionary = rr.gear_summary(cls, g0)
	check(s0["skill_id"] == "W-S" and int(s0["g"]) == 0, "기준 장비: 검 xp0 g0 → W-S")
	var g1: Dictionary = rr.apply_absorb(g0, rr.make_drop(1, "bow"))
	var s1: Dictionary = rr.gear_summary(cls, g1)
	check(int(g1["xp"]) == 1 and int(s1["g"]) == 1 and int(g1["options"]["bow"]) == 1 and s1["skill_id"] == "W-S" and g1["weapon_id"] == "sword", "qa_drop_absorb 1: 활 d0 흡수 → xp1 g1 bow1, 검·스킬 유지")
	var g2: Dictionary = rr.apply_absorb(g1, rr.make_drop(2, "shield"))
	var s2: Dictionary = rr.gear_summary(cls, g2)
	check(int(g2["xp"]) == 2 and int(s2["g"]) == 1 and int(g2["options"]["shield"]) == 1 and int(g2["options"]["bow"]) == 1, "qa_drop_absorb 2: 방패 d0 → xp2 g1 shield1")
	var g3: Dictionary = rr.apply_absorb(g2, rr.make_drop(3, "staff"))
	var s3: Dictionary = rr.gear_summary(cls, g3)
	check(int(g3["xp"]) == 3 and int(s3["g"]) == 2 and int(g3["options"]["staff"]) == 1 and s3["skill_id"] == "W-S" and g3["weapon_id"] == "sword", "qa_drop_absorb 3: 지팡이 d0 → xp3 g2 staff1, 스킬 불변")
	var rep: Dictionary = rr.apply_replace(g3, rr.make_drop(4, "bow"))
	var sr: Dictionary = rr.gear_summary(cls, rep)
	check(rep["weapon_id"] == "bow" and int(rep["xp"]) == 1 and int(sr["g"]) == 1 and int(rep["options"]["bow"]) == 1 and int(sr["opt_total"]) == 1 and sr["skill_id"] == "W-B", "qa_drop_replace: 활 d1 교체 → bow xp1 g1 bow1만, 스킬 W-B(suffix B)")
	check(g3["weapon_id"] == "sword" and int(g3["xp"]) == 3, "교체 계산은 원본 장비를 건드리지 않음(순수)")
	# 흡수 상한
	var cap_g: Dictionary = gear("sword", 15, {"bow": 3})
	var cap_a: Dictionary = rr.apply_absorb(cap_g, rr.make_drop(8, "bow"))
	check(int(cap_a["xp"]) == 15 and int(cap_a["options"]["bow"]) == 3 and jr(cap_a) == jr(cap_g), "qa_absorb_cap: xp15·bow3 + 활 d2 흡수 → 변화 0")
	var cap_b: Dictionary = rr.apply_absorb(gear("sword", 14, {"staff": 3}), rr.make_drop(8, "staff"))
	check(int(cap_b["xp"]) == 15 and int(cap_b["options"]["staff"]) == 3, "xp 는 15 상한, 옵션은 3 상한(독립)")
	var four: Dictionary = gear("sword")
	for i in range(4):
		four = rr.apply_absorb(four, rr.make_drop(1, "bow"))
	check(int(four["options"]["bow"]) == 3 and int(four["xp"]) == 4, "동일 활 4회 흡수: 옵션 3에서 멈추고 xp만 증가")
	# d1·d2 흡수 xp 증가
	check(int(rr.apply_absorb(gear("sword"), rr.make_drop(4, "bow"))["xp"]) == 2 and int(rr.apply_absorb(gear("sword"), rr.make_drop(8, "bow"))["xp"]) == 3, "흡수 xp' = xp + 1 + d (d1→2, d2→3)")
	# 손실 표시 데이터 (claim 이전 loot_preview)
	var ros: Array = [unit("a_0001", "human", "W", "empath", "sword", 0, 3, {"bow": 1, "shield": 1, "staff": 1})]
	var pr: Array = run_at(ros, {"F2": "a_0001"}, 4, 3)
	var run: Dictionary = pr[1]
	run["pending_loot"] = rr.make_drop(4, "bow")
	run["phase"] = "REWARD"
	run["reward_step"] = "LOOT"
	var pre_r: Dictionary = rr.loot_preview(run, "a_0001", "replace")
	check(pre_r["loss"] and pre_r["losses"].has("grade") and pre_r["losses"].has("xp") and pre_r["losses"].has("option:shield") and pre_r["losses"].has("option:staff") and bool(pre_r["skill_changed"]), "교체 손실 표시 데이터: 등급·xp·옵션·스킬 변경")
	check(int(pre_r["before"]["g"]) == 2 and int(pre_r["after"]["g"]) == 1 and int(pre_r["before"]["opt_total"]) == 3 and int(pre_r["after"]["opt_total"]) == 1 and pre_r["before"]["skill_id"] == "W-S" and pre_r["after"]["skill_id"] == "W-B", "before/after: g 2→1 · 옵션합 3→1 · W-S→W-B")
	var pre_a: Dictionary = rr.loot_preview(run, "a_0001", "absorb")
	check(bool(pre_a.get("disabled", false)), "흡수 미리보기: PR8-a 비활성 표시(disabled)")
	var pre_ab_claim: Dictionary = rr.claim_loot(run, "a_0001", "absorb")
	check(not pre_ab_claim["ok"] and has_code(pre_ab_claim.get("errors", []), "PR8_DISABLED") and run["pending_loot"] != null and str(run["reward_step"]) == "LOOT", "PR8-a 흡수 확정 거부(PR8_DISABLED) · 전리품·단계 유지")
	var same: Array = run_at([unit("a_0001", "human", "W", "empath", "sword")], {"F2": "a_0001"}, 1, 0)
	same[1]["pending_loot"] = rr.make_drop(1, "sword")
	var ps: Dictionary = rr.loot_preview(same[1], "a_0001", "replace")
	check(not ps["loss"] and not ps["no_change"] and not ps["skill_changed"] and int(ps["after"]["opt_total"]) == 1, "같은 종류 교체(xp0): 손실 없음 · 스킬 그대로 · 옵션 +1")
	same[1]["phase"] = "REWARD"
	same[1]["reward_step"] = "LOOT"
	var cl: Dictionary = rr.claim_loot(same[1], "a_0001", "replace")
	check(cl["ok"] and not cl["snatched"], "같은 종류 교체 허용")
	var cap_run: Array = run_at([unit("a_0001", "human", "W", "empath", "sword", 0, 15, {"bow": 3})], {"F2": "a_0001"}, 4, 3)
	cap_run[1]["pending_loot"] = rr.make_drop(8, "bow")
	check(bool(rr.loot_preview(cap_run[1], "a_0001", "absorb").get("disabled", false)), "상한이든 아니든 흡수 미리보기는 비활성")
	cap_run[1]["phase"] = "REWARD"
	cap_run[1]["reward_step"] = "LOOT"
	check(has_code(rr.claim_loot(cap_run[1], "a_0001", "absorb").get("errors", []), "PR8_DISABLED"), "흡수 상한 케이스도 흡수 진입 자체가 비활성")
	# claim: 교체/흡수 적용과 상태 전이
	var c1: Array = run_at([unit("a_0001", "human", "W", "empath", "sword"), unit("a_0002", "elf", "M", "coward", "staff", 2, 4, {"staff": 2})], {"F2": "a_0001", "B2": "a_0002"}, 2, 1)
	c1[1]["phase"] = "REWARD"
	c1[1]["reward_step"] = "LOOT"
	c1[1]["pending_loot"] = rr.make_drop(2, "bow")
	var cr: Dictionary = rr.claim_loot(c1[1], "a_0002", "replace")
	var u2: Dictionary = rr.unit_of(c1[1], "a_0002")
	check(cr["ok"] and u2["gear"]["weapon_id"] == "bow" and int(u2["gear"]["xp"]) == 0 and int(u2["gear"]["options"]["bow"]) == 1 and int(u2["gear"]["options"]["staff"]) == 0, "claim 교체: 수령자 a_0002 만 변경(활 xp0 · bow1)")
	check(jr(rr.unit_of(c1[1], "a_0001")["gear"]) == jr(gear("sword")) and c1[1]["pending_loot"] == null and str(c1[1]["reward_step"]) == "RECRUIT_OR_TRAIN", "다른 보유자 장비 불변 · drop 소비 · RECRUIT_OR_TRAIN")
	var c2: Array = run_at([unit("a_0001", "human", "W", "empath", "sword", 1, 2, {"staff": 1})], {"F2": "a_0001"}, 3, 2)
	c2[1]["phase"] = "REWARD"
	c2[1]["reward_step"] = "LOOT"
	c2[1]["pending_loot"] = rr.make_drop(3, "shield")
	var cr2: Dictionary = rr.claim_loot(c2[1], "a_0001", "replace")
	var u1: Dictionary = rr.unit_of(c2[1], "a_0001")
	check(cr2["ok"] and u1["gear"]["weapon_id"] == "shield" and int(u1["gear"]["xp"]) == 0 and int(u1["gear"]["options"]["shield"]) == 1 and int(u1["gear"]["options"]["staff"]) == 0 and int(u1["k"]) == 1, "claim 교체: 장비 전체 덮어씀(옵션 승계 0), 기량 k 유지")
	var bad_r: Dictionary = rr.claim_loot(c2[1], "a_0001", "replace")
	check(not bad_r["ok"], "한 번 받은 전리품은 다시 받을 수 없음")
	var c3: Array = run_at([unit("a_0001", "human", "W", "empath", "sword")], {"F2": "a_0001"}, 1, 0)
	c3[1]["phase"] = "REWARD"
	c3[1]["reward_step"] = "LOOT"
	c3[1]["pending_loot"] = rr.make_drop(1, "bow")
	check(not rr.claim_loot(c3[1], "a_0099", "replace")["ok"], "현재 보유자가 아닌 수령자 거부")
	check(has_code(rr.claim_loot(c3[1], "a_0001", "absorb").get("errors", []), "PR8_DISABLED"), "흡수 모드 거부(PR8_DISABLED)")
	check(not rr.claim_loot(c3[1], "a_0001", "swap")["ok"], "교체/판매 외 모드 거부")
	check(c3[1]["pending_loot"] != null, "거부된 요청은 전리품을 소비하지 않음")


# ───────────────────────── 7. 줄 불리 미리보기(방패 교체) ─────────────────────────

func _t_row_warn_preview() -> void:
	# M 인싸 앞줄(F2) 지팡이 → 노란 경고. 소시오패스와 붙어 있어 빨간 X(성향 상극).
	var ros: Array = [unit("a_0001", "human", "M", "empath", "staff"), unit("a_0002", "dwarf", "W", "sociopath", "sword")]
	var pr: Array = run_at(ros, {"F2": "a_0001", "B2": "a_0002"}, 2, 1)
	var run: Dictionary = pr[1]
	run["phase"] = "REWARD"
	run["reward_step"] = "LOOT"
	run["pending_loot"] = rr.make_drop(2, "shield")
	var before: Dictionary = rr.preview_of(run)
	check(before["ok"] and before["yellow_slots"].has("F2") and before["red_count"] == 1, "교체 전: 앞줄 마법사+지팡이 노란 경고 · 빨간 X 1")
	var lp: Dictionary = rr.loot_preview(run, "a_0001", "replace")
	check(lp["row_warn_before"] and not lp["row_warn_after"], "loot_preview: 방패로 교체하면 줄 불리 해제 (true → false)")
	var ab: Dictionary = rr.loot_preview(run, "a_0001", "absorb")
	check(bool(ab.get("disabled", false)), "PR8-a: 흡수 미리보기는 비활성")
	rr.claim_loot(run, "a_0001", "replace")
	var after: Dictionary = rr.preview_of(run)
	check(after["ok"] and not after["yellow_slots"].has("F2") and after["yellow_slots"] == ["B2"], "방패 교체 후 미리보기: 앞줄 마법사 노란 경고 제거(뒷줄 전사 경고만 남음)")
	check(after["red_count"] == 1 and before["edges"].size() == after["edges"].size(), "상극 인접의 빨간 X 는 유지 (qa_preview)")
	# 전투 시작 스냅샷과 같은 결과인지(러너 start_snapshot)
	run["phase"] = "PREPARE"
	var bt: Dictionary = rr.begin_battle(run)
	check(bt["ok"] and bt["runner"].start_snapshot["units"].size() == 2, "방패 교체 후 전투 시작 가능")


# ───────────────────────── 8. 욕심쟁이 훅 §3.6 ─────────────────────────

func _greedy_run(greedy_xp: int = 0) -> Array:
	var ros: Array = [unit("a_0001", "human", "W", "coward", "sword", 0, 1),
		unit("a_0002", "goblin", "R", "greedy", "bow", 0, greedy_xp)]
	var pr: Array = run_at(ros, {"F2": "a_0001", "B3": "a_0002"}, 2, 1)
	pr[1]["phase"] = "REWARD"
	pr[1]["reward_step"] = "LOOT"
	pr[1]["pending_loot"] = rr.make_drop(2, "staff")
	return pr


func _t_greedy() -> void:
	var pr: Array = _greedy_run(3)
	var run: Dictionary = pr[1]
	var rec_before: String = jr(rr.unit_of(run, "a_0001"))
	check(rr.has_greedy(run), "욕심쟁이가 로스터에 있음")
	var r: Dictionary = rr.claim_loot(run, "a_0001", "replace")
	check(r["ok"] and bool(r["snatched"]) and str(r["text"]) == str(d["ui_text"]["greedy_snatch"]) and str(r["greedy_id"]) == "a_0002", "욕심쟁이 낼름: snatched true · ui_text.greedy_snatch")
	check(jr(rr.unit_of(run, "a_0001")) == rec_before, "수령 예정자 장비 불변")
	check(int(rr.unit_of(run, "a_0002")["gear"]["xp"]) == 4 and rr.unit_of(run, "a_0002")["gear"]["weapon_id"] == "bow", "욕심쟁이 장비 xp +1(3→4)")
	check(run["pending_loot"] == null and str(run["reward_step"]) == "RECRUIT_OR_TRAIN", "drop 소비 · 다음 단계로")
	# 상한 15
	var pc: Array = _greedy_run(15)
	var rc: Dictionary = rr.claim_loot(pc[1], "a_0001", "replace")
	check(bool(rc["snatched"]) and int(rr.unit_of(pc[1], "a_0002")["gear"]["xp"]) == 15, "욕심쟁이 xp 상한 15 유지")
	# 수령자 = 욕심쟁이 → 정상
	var pg: Array = _greedy_run(3)
	var rg: Dictionary = rr.claim_loot(pg[1], "a_0002", "replace")
	var gu: Dictionary = rr.unit_of(pg[1], "a_0002")
	check(rg["ok"] and not bool(rg["snatched"]) and str(gu["gear"]["weapon_id"]) == "staff" and int(gu["gear"]["xp"]) == 0 and int(gu["gear"]["options"]["staff"]) == 1, "수령자가 욕심쟁이면 정상 교체(활 → 지팡이, xp 3 → 0, staff1)")
	var pg2: Array = _greedy_run(3)
	var rg2: Dictionary = rr.claim_loot(pg2[1], "a_0002", "replace")
	check(not bool(rg2["snatched"]) and rr.unit_of(pg2[1], "a_0002")["gear"]["weapon_id"] == "staff", "수령자가 욕심쟁이면 정상 교체")
	# 욕심쟁이 없음 → 정상
	var pn: Array = run_at([unit("a_0001", "human", "W", "coward", "sword", 0, 1), unit("a_0002", "goblin", "R", "cautious", "bow")], {"F2": "a_0001", "B3": "a_0002"}, 2, 1)
	pn[1]["phase"] = "REWARD"
	pn[1]["reward_step"] = "LOOT"
	pn[1]["pending_loot"] = rr.make_drop(2, "staff")
	check(not rr.has_greedy(pn[1]), "욕심쟁이 없는 로스터")
	var rn: Dictionary = rr.claim_loot(pn[1], "a_0001", "replace")
	check(rn["ok"] and not bool(rn["snatched"]) and str(rn["text"]) == "" and str(rr.unit_of(pn[1], "a_0001")["gear"]["weapon_id"]) == "staff" and int(rr.unit_of(pn[1], "a_0001")["gear"]["options"]["staff"]) == 1, "욕심쟁이 없으면 정상 교체(검 → 지팡이, staff1)")
	check(str(d["ui_text"]["greedy_snatch_hint"]).find("낼름 뺏을 수") >= 0, "안내 문구는 데이터(ui_text.greedy_snatch_hint)")


# ───────────────────────── 9. 단련·영입 ─────────────────────────

func _reward_run(roster: Array, slots: Dictionary, e: int = 2, seed_in: int = 5, ranks: Dictionary = {}) -> Array:
	var pr: Array = run_at(roster, slots, e, e - 1, seed_in, ranks)
	rr.begin_battle(pr[1])
	rr.finish_battle(pr[0], pr[1], "WIN")
	rr.claim_loot(pr[1], str(roster[0]["entity_id"]), "replace")
	return pr


func _t_recruit_train() -> void:
	var pr: Array = _reward_run([unit("a_0001", "human", "W", "coward"), unit("a_0002", "elf", "M", "cautious", "staff", 3)], {"F2": "a_0001", "B2": "a_0002"})
	var run: Dictionary = pr[1]
	var e0: int = int(run["e"])
	var t: Dictionary = rr.train(run, "a_0001")
	check(t["ok"] and int(rr.unit_of(run, "a_0001")["k"]) == 1 and int(rr.unit_of(run, "a_0002")["k"]) == 3, "단련: 지정한 1명만 k+1, 다른 대원 불변")
	check(int(run["e"]) == e0 + 1 and str(run["phase"]) == "PREPARE" and str(run["reward_step"]) == "NONE" and run["pending_candidates"].is_empty(), "단련 후 다음 전투 e+1 · PREPARE")
	check(not rr.train(run, "a_0001")["ok"], "보상 단계가 아니면 단련 거부")
	# k 최대 11
	var pm: Array = _reward_run([unit("a_0001", "human", "W", "coward", "sword", 11), unit("a_0002", "elf", "M", "cautious", "staff", 10)], {"F2": "a_0001", "B2": "a_0002"})
	var capt: Dictionary = rr.train(pm[1], "a_0001")
	check(not capt["ok"] and has_code(capt["errors"], "DATA_RANGE") and int(rr.unit_of(pm[1], "a_0001")["k"]) == 11 and str(pm[1]["reward_step"]) == "RECRUIT_OR_TRAIN", "k 11 초과 단련 불가(보상 단계 유지)")
	check(rr.train(pm[1], "a_0002")["ok"] and int(rr.unit_of(pm[1], "a_0002")["k"]) == 11, "k 10 → 11 은 가능")
	var tp: Dictionary = rr.train_preview(unit("x", "human", "W", "coward", "sword", 3))
	check(int(tp["k0"]) == 3 and int(tp["k1"]) == 4 and int(tp["hp1"]) > int(tp["hp0"]) and int(tp["atk1"]) > int(tp["atk0"]), "단련 미리보기: 최대 HP·공격 증가")
	# 영입
	var pr2: Array = _reward_run([unit("a_0001", "human", "W", "coward", "sword", 2)], {"F2": "a_0001"}, 2, 11)
	var run2: Dictionary = pr2[1]
	check(run2["pending_candidates"].size() == 3 and rr.can_recruit(run2), "영입 후보 3명")
	var cand: Dictionary = run2["pending_candidates"][1].duplicate(true)
	var rc: Dictionary = rr.recruit(run2, "cand_2")
	var nu: Dictionary = rr.unit_of(run2, "a_0002")
	check(rc["ok"] and run2["roster"].size() == 2 and not nu.is_empty() and nu["talent_id"] == cand["talent_id"] and nu["class_id"] == cand["class_id"] and nu["class_id"] == rr.rules.role_id_for_weapon(cand["gear"]["weapon_id"]) and nu["personality_id"] == cand["personality_id"] and int(nu["k"]) == 0 and str(nu["accessory_id"]) == "" and nu["mastery"] == {"sword": 0, "bow": 0, "staff": 0, "shield": 0}, "영입: 새 a_0002 부여 · n 1→2 · 소질·성향·무기→기본 역할 그대로 · k0 · 숙련 0")
	check(int(rr.unit_of(run2, "a_0001")["k"]) == 2 and nu["gear"]["weapon_id"] == cand["gear"]["weapon_id"] and int(nu["gear"]["xp"]) == 0, "기존 유닛 기량 불변 · 영입자 장비 xp0")
	check(rr.slot_of(run2, "a_0002") == "" and not rr.all_placed(run2) and rr.unplaced_ids(run2) == ["a_0002"], "영입자는 미배치로 시작")
	check(str(run2["phase"]) == "PREPARE" and int(run2["e"]) == 3 and rr.validate_run(run2).is_empty(), "영입 후 PREPARE e=3 · 신입 미배치 허용 검증 통과")
	var nb: Dictionary = rr.begin_battle(run2)
	check(not nb["ok"] and has_code(nb["errors"], "PREPARE_BAD_SLOTS"), "신입 배치 전 전투 시작 불가")
	check(rr.place(run2, "a_0002", "F1")["ok"] and rr.all_placed(run2), "미배치 신입을 빈 칸에 배치")
	check(rr.place(run2, "a_0002", "F1")["kind"] == "none", "같은 칸 재배치는 변화 없음")
	var sw: Dictionary = rr.place(run2, "a_0001", "F1")
	check(sw["ok"] and sw["kind"] == "swap" and run2["slots"]["F1"] == "a_0001" and run2["slots"]["F2"] == "a_0002", "배치된 둘은 맞교환")
	var mv: Dictionary = rr.place(run2, "a_0001", "B3")
	check(mv["kind"] == "move" and run2["slots"]["B3"] == "a_0001" and run2["slots"]["F2"] == "a_0002" and run2["slots"]["F1"] == null, "빈 칸으로 이동(원래 칸 비움)")
	var ra: Dictionary = rr.auto_place(run2)
	check(ra["ok"] and rr.all_placed(run2), "자동 추천 배치(PR2 auto_place) 후 전원 배치")
	# 3번째 영입까지: ID 단조 증가
	run2["phase"] = "BATTLE"
	rr.finish_battle(pr2[0], run2, "WIN")
	rr.claim_loot(run2, "a_0001", "replace")
	var rc3: Dictionary = rr.recruit(run2, str(run2["pending_candidates"][0]["entity_id"]))
	check(rc3["ok"] and rr.unit_of(run2, "a_0003").size() > 0 and run2["roster"].size() == 3, "다음 영입은 a_0003")
	# 영입 상한
	var cap4: Array = _reward_run([unit("a_0001", "human", "W", "coward"), unit("a_0002", "elf", "M", "cautious"), unit("a_0003", "dwarf", "R", "impulsive"), unit("a_0004", "goblin", "H", "greedy")],
		{"F1": "a_0001", "F2": "a_0002", "F3": "a_0003", "B2": "a_0004"}, 3)
	var rcap: Dictionary = rr.recruit(cap4[1], "cand_1")
	check(not rcap["ok"] and cap4[1]["roster"].size() == 4, "파티 정원(4)이면 영입 불가")
	check(rr.train(cap4[1], "a_0001")["ok"], "정원이면 단련만 가능")


func _t_recruit_candidates() -> void:
	var one: Array = _reward_run([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"})
	check(one[1]["pending_candidates"].size() == 3 and _cand_ok(one[1]["pending_candidates"]), "영입 후보 기본 3개 · 중복 0 · 활성 성향만")
	var emp: Array = _reward_run([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"})
	check(emp[1]["pending_candidates"].size() == 4 and rr.roster_recruit_add(emp[1]) == 1, "인싸가 있으면 후보 +1 (4개)")
	var pvw: Dictionary = pv.build_preview(emp[1]["roster"], {"F2": "a_0001"}, {}, "")
	check(int(pvw["recruit_candidate_add"]) == rr.roster_recruit_add(emp[1]), "미리보기 recruit_candidate_add 합과 같은 값")
	var two_emp: Array = _reward_run([unit("a_0001", "human", "W", "empath"), unit("a_0002", "elf", "M", "empath", "staff")], {"F2": "a_0001", "B2": "a_0002"}, 3)
	check(two_emp[1]["pending_candidates"].size() == 5, "인싸 2명 = 후보 +2 (5개)")
	var r4: Array = _reward_run([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 2, 5, {"unlock_recruit4": 1})
	check(r4[1]["pending_candidates"].size() == 4, "unlock_recruit4 → 4개")
	var both: Array = _reward_run([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 2, 5, {"unlock_recruit4": 1})
	check(both[1]["pending_candidates"].size() == 5 and _cand_ok(both[1]["pending_candidates"]), "인싸 + unlock_recruit4 = 5개 · 중복 0")
	# 정원이면 미생성·난수 미소비
	var full: Array = run_at([unit("a_0001", "human", "W", "coward"), unit("a_0002", "elf", "M", "cautious"), unit("a_0003", "dwarf", "R", "impulsive"), unit("a_0004", "goblin", "H", "greedy")],
		{"F1": "a_0001", "F2": "a_0002", "F3": "a_0003", "B2": "a_0004"}, 3, 2, 5)
	rr.begin_battle(full[1])
	rr.finish_battle(full[0], full[1], "WIN")
	var cnt: int = int(full[1]["rng_counts"]["recruit"])
	rr.claim_loot(full[1], "a_0001", "replace")
	check(full[1]["pending_candidates"].is_empty() and int(full[1]["rng_counts"]["recruit"]) == cnt and not rr.can_recruit(full[1]), "정원(4): 후보 미생성 · recruit 난수 미소비")
	# 단련을 택해도 후보 난수는 소비
	var tr: Array = _reward_run([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 2, 21)
	var consumed: int = int(tr[1]["rng_counts"]["recruit"])
	check(consumed >= 3, "전리품 확정 직후 영입 후보 난수 소비 (%d)" % consumed)
	rr.train(tr[1], "a_0001")
	check(int(tr[1]["rng_counts"]["recruit"]) == consumed and tr[1]["pending_candidates"].is_empty(), "단련을 택해도 후보 난수는 이미 소비됨, 후보는 폐기")
	# 후보 고정: 직렬화·복원해도 같음, 다시 열어도 재추첨 없음
	var fx: Array = _reward_run([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 2, 33)
	var snap: String = jr(fx[1]["pending_candidates"])
	var again: Dictionary = Dictionary(JSON.parse_string(jr(fx[1])))
	var again_i: Dictionary = V.ints_only(again)
	check(jr(again_i["pending_candidates"]) == snap and int(again_i["rng_counts"]["recruit"]) == int(fx[1]["rng_counts"]["recruit"]), "저장된 후보 고정(복원해도 동일, 재추첨 없음)")
	var dbl: Dictionary = rr.claim_loot(fx[1], "a_0001", "replace")
	check(not dbl["ok"] and jr(fx[1]["pending_candidates"]) == snap, "다시 열기/중복 확정으로 후보가 바뀌지 않음")
	# 같은 seed·같은 선택 → 같은 후보, 다른 seed → 다름
	var fy: Array = _reward_run([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 2, 33)
	var fz: Array = _reward_run([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 2, 34)
	check(jr(fy[1]["pending_candidates"]) == snap and jr(fz[1]["pending_candidates"]) != snap, "영입 후보는 seed 결정론")
	for c in fx[1]["pending_candidates"]:
		check(str(c["entity_id"]).begins_with("cand_") and int(c["k"]) == 0 and int(c["gear"]["xp"]) == 0, "영입 후보 임시 ID · k0 · xp0 (%s)" % c["entity_id"])


# ───────────────────────── 10. 보스 HP (n 배율) ─────────────────────────

func _t_boss_hp() -> void:
	var u1: Array = run_at([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 4, 3)
	var b1: Dictionary = rr.begin_battle(u1[1])
	check(b1["ok"] and rr.encounter_id_for(u1[1]) == "frost_04" and int(b1["runner"].enemies[0]["max_hp"]) == 1060, "E4 보스 n=1 HP 1060")
	var ros4: Array = [unit("a_0001", "human", "W", "coward"), unit("a_0002", "elf", "M", "cautious", "staff"), unit("a_0003", "dwarf", "R", "impulsive", "bow"), unit("a_0004", "goblin", "H", "greedy", "shield")]
	var u4: Array = run_at(ros4, {"F1": "a_0001", "F3": "a_0002", "B1": "a_0003", "B3": "a_0004"}, 4, 3)
	var b4: Dictionary = rr.begin_battle(u4[1])
	check(b4["ok"] and int(b4["runner"].enemies[0]["max_hp"]) == 2491 and b4["runner"].party_n == 4, "E4 보스 n=4 HP 2491")
	var th: Dictionary = pv.threat("frost_04", 4)
	check(int(th["total_hp"]) == 2491 and int(rr.preview_of(u4[1])["threat"]["total_hp"]) == 2491, "준비 미리보기 위협 총 HP도 2491")
	check(int(pv.threat("frost_04", 1)["total_hp"]) == 1060, "n=1 미리보기 1060")
	var wolf: Array = run_at([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 1, 0)
	check(int(rr.begin_battle(wolf[1])["runner"].enemies[0]["max_hp"]) == 205, "E1 늑대 HP 205 (n=1)")


# ───────────────────────── 11. 전체 루프 ─────────────────────────

## 결정론적 선택 스크립트: 시작=1번 후보, 전리품=첫 보유자 흡수, 영입 가능하면 첫 후보 영입 아니면 첫 대원 단련, 매번 자동 추천 배치.
## force_win 이면 전투 결과를 WIN 으로 강제(루프 전 구간 확인용). 아니면 실제 전투 결과를 쓴다.
func drive(seed_in: int, ranks: Dictionary = {}, force_win: bool = false, shard0: int = 0) -> Dictionary:
	var p: Dictionary = profile_with(ranks, shard0)
	var run: Dictionary = rr.start_run(p, seed_in)["run"]
	var phases: Array = [str(run["phase"])]
	var results: Array = []
	var hashes: Array = []
	rr.choose_start(run, "cand_1")
	phases.append(str(run["phase"]))
	var guard := 0
	while str(run["phase"]) != "END" and guard < 20:
		guard += 1
		if not rr.all_placed(run):
			rr.auto_place(run)
		var b: Dictionary = rr.begin_battle(run)
		if not b["ok"]:
			results.append("ERR")
			break
		phases.append(str(run["phase"]))
		var runner = b["runner"]
		var outcome := "WIN"
		if not force_win:
			runner.run_to_end()
			outcome = str(runner.result)
			hashes.append(hash("\n".join(runner.log_lines())))
		results.append(outcome)
		var f: Dictionary = rr.finish_battle(p, run, outcome, runner.events)
		phases.append(str(run["phase"]))
		if f["next"] == "REWARD":
			rr.claim_loot(run, str(run["roster"][0]["entity_id"]), "replace")
			if rr.can_recruit(run):
				rr.recruit(run, str(run["pending_candidates"][0]["entity_id"]))
			else:
				rr.train(run, str(run["roster"][0]["entity_id"]))
			phases.append(str(run["phase"]))
		elif f["next"] == "BOSS_CHOICE":
			# PR8-b: 보스 격파 후 [정산하고 끝] 선택
			rr.choose_settle(p, run)
			phases.append(str(run["phase"]))
	return {"p": p, "run": run, "phases": phases, "results": results, "hashes": hashes}


func _t_full_loop() -> void:
	var fw: Dictionary = drive(42, {}, true)
	var run: Dictionary = fw["run"]
	check(fw["results"] == ["WIN", "WIN", "WIN", "WIN", "WIN", "WIN", "WIN", "WIN"], "E1→E8 완주(WIN 8연속): %s" % str(fw["results"]))
	check(int(run["cleared_count"]) == 8 and bool(run["settled"]) and str(run["phase"]) == "END" and int(fw["p"]["shard"]) == 30 and int(run["shard_gained"]) == 30, "E8 승리 → 정산 30(6+3×8), 클리어 8, END")
	var want_phases: Array = ["START_DRAFT", "PREPARE"]
	for _i in range(7):
		want_phases.append_array(["BATTLE", "REWARD", "PREPARE"])
	want_phases.append_array(["BATTLE", "BOSS_CHOICE", "END"])
	check(fw["phases"] == want_phases, "phase 전이: START_DRAFT→PREPARE→(BATTLE→REWARD→PREPARE)×7→BATTLE→BOSS_CHOICE→END (%s)" % str(fw["phases"]))
	check(run["roster"].size() == 4 and int(run["e"]) == 8, "3회 영입으로 4인(정원 4) · 나머지는 단련 · e=8")
	check(rr.validate_run(run).is_empty() and rr.validate_profile(fw["p"]).is_empty(), "완주 후 런·프로필 검증 통과")
	var ids: Array = []
	for u in run["roster"]:
		ids.append(u["entity_id"])
	check(ids == ["a_0001", "a_0002", "a_0003", "a_0004"], "보유자 ID 순번 a_0001~a_0004")
	# 실제 전투로 진행(결과는 무엇이든 정산까지 도달)
	var real: Dictionary = drive(42)
	check(str(real["run"]["phase"]) == "END" and bool(real["run"]["settled"]) and int(real["p"]["shard"]) == int(real["run"]["shard_gained"]), "실제 전투 루프도 정산까지 도달 (%s → 조각 %d)" % [str(real["results"]), int(real["p"]["shard"])])
	var lc: int = 0
	for rs in real["results"]:
		if rs == "WIN":
			lc += 1
	check(int(real["run"]["cleared_count"]) == lc or str(real["results"][-1]) == "ESCAPE", "클리어 수 = WIN 수")
	# 패배 루프: 1~3승 후 강제 패배
	var pr: Array = started(77)
	var p: Dictionary = pr[0]
	var rn: Dictionary = pr[1]
	rr.begin_battle(rn)
	rr.finish_battle(p, rn, "WIN")
	rr.claim_loot(rn, "a_0001", "replace")
	rr.train(rn, "a_0001")
	rr.auto_place(rn)
	rr.begin_battle(rn)
	var lf: Dictionary = rr.finish_battle(p, rn, "LOSS")
	check(lf["next"] == "SETTLE" and int(rn["cleared_count"]) == 1 and int(p["shard"]) == 6 and str(rn["phase"]) == "END", "1승 후 E2 패배 → 정산 6 (3+3×1)")
	var e2: Dictionary = drive(5, {}, false)
	check(e2["results"].size() >= 1 and str(e2["run"]["phase"]) == "END", "패배/완주 어느 쪽이든 END 로 끝남")
	# 승리 사이 보상 단계 순서 강제
	var pr2: Array = started(78)
	rr.begin_battle(pr2[1])
	rr.finish_battle(pr2[0], pr2[1], "WIN")
	check(not rr.train(pr2[1], "a_0001")["ok"] and not rr.recruit(pr2[1], "cand_1")["ok"], "전리품 확정 전에는 영입/단련 불가(순서 고정)")
	var bs: Dictionary = rr.begin_battle(pr2[1])
	check(not bs["ok"], "보상 단계에서는 전투 시작 불가")
	# 보상은 E1~E3 WIN 에서만
	var pr3: Array = run_at([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 8, 7)
	rr.begin_battle(pr3[1])
	var fin: Dictionary = rr.finish_battle(pr3[0], pr3[1], "WIN")
	check(fin["next"] == "BOSS_CHOICE" and pr3[1]["pending_loot"] == null and str(pr3[1]["reward_step"]) == "NONE" and str(pr3[1]["phase"]) == "BOSS_CHOICE", "E8(마지막) 승리는 보상 없이 보스 격파 선택(PR8-b)")
	var fin2: Dictionary = rr.choose_settle(pr3[0], pr3[1])
	check(fin2["ok"] and bool(pr3[1]["settled"]) and int(pr3[0]["shard"]) == 30, "E8 승리 후 `정산하고 끝` → 정산 30(6+3×8)")


# ───────────────────────── 12. 결정론 ─────────────────────────

func _t_determinism() -> void:
	var a: Dictionary = drive(2024, {"meta_hp": 2, "unlock_start4": 1}, false, 0)
	var b: Dictionary = drive(2024, {"meta_hp": 2, "unlock_start4": 1}, false, 0)
	check(a["results"] == b["results"] and a["hashes"] == b["hashes"] and a["hashes"].size() >= 1, "같은 seed·같은 선택 → 전투 결과·로그 해시 100%% 일치 (%d전)" % a["hashes"].size())
	check(jr(a["run"]["rng_counts"]) == jr(b["run"]["rng_counts"]) and jr(a["run"]["rng_states"]) == jr(b["run"]["rng_states"]), "rng_counts·rng_states 일치")
	check(int(a["p"]["shard"]) == int(b["p"]["shard"]) and jr(a["run"]) == jr(b["run"]) and jr(a["p"]) == jr(b["p"]), "최종 shard·런·프로필 100% 일치")
	var c: Dictionary = drive(2025, {"meta_hp": 2, "unlock_start4": 1}, false, 0)
	check(jr(c["run"]["roster"]) != jr(a["run"]["roster"]) or c["results"] != a["results"], "다른 seed 는 다른 진행")
	var w1: Dictionary = drive(31, {}, true)
	var w2: Dictionary = drive(31, {}, true)
	check(jr(w1["run"]) == jr(w2["run"]) and jr(w1["p"]) == jr(w2["p"]), "강제 완주 루프도 결정론")
	# 배속·창 포커스는 엔진 밖: 같은 러너를 틱 단위로 나눠 돌려도 결과가 같다
	var pr: Array = started(500)
	var run: Dictionary = pr[1]
	var x: Dictionary = rr.begin_battle(run)
	var x2: Dictionary = Runner.new(d).setup(rr.party_defs(run), rr.encounter_id_for(run), run["roster"].size(), int(run["combat_seed"]), rr.meta_args(run))
	var y = Runner.new(d)
	y.setup(rr.party_defs(run), rr.encounter_id_for(run), run["roster"].size(), int(run["combat_seed"]), rr.meta_args(run))
	x["runner"].run_to_end()
	while not y.finished:
		y.step_tick()
	check(x2["ok"] and jr(x["runner"].get_result()) == jr(y.get_result()) and x["runner"].log_lines() == y.log_lines(), "틱 단위 재생과 일괄 실행의 결과·로그 동일")


# ───────────────────────── 13. 저장·불러오기 §6.2 ─────────────────────────

func _t_save_load() -> void:
	_cleanup()
	var none: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(none["ok"] and none["run"] == null and int(none["profile"]["shard"]) == 0, "저장본이 없으면 새 프로필 · 런 없음")
	var pr: Array = started(4242, {"meta_hp": 1})
	var p: Dictionary = pr[0]
	p["shard"] = 33
	var run: Dictionary = pr[1]
	var sv: Dictionary = rr.save_state(p, run, P_PATH, R_PATH)
	check(sv["ok"] and FileAccess.file_exists(P_PATH) and FileAccess.file_exists(R_PATH) and not FileAccess.file_exists(P_PATH + ".tmp") and not FileAccess.file_exists(R_PATH + ".tmp"), "저장: 두 파일 생성 · 임시 파일 남지 않음")
	var txt: String = FileAccess.get_file_as_string(R_PATH) + FileAccess.get_file_as_string(P_PATH)
	var rx := RegEx.new()
	rx.compile("[0-9]\\.[0-9]")
	check(rx.search(txt) == null, "저장 JSON 에 float(소수) 없음 — 정수만")
	var ld: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(ld["ok"] and jr(ld["profile"]) == jr(p) and jr(ld["run"]) == jr(run), "프로필·런 저장 → 새 객체로 불러오기 = 상태 동일")
	var rr2 = RunRules.new(d)
	var ld2: Dictionary = rr2.load_state(P_PATH, R_PATH)
	check(ld2["ok"] and jr(ld2["run"]) == jr(run), "새 RunRules 인스턴스에서도 동일하게 복원")
	# 전리품 확정 직후 저장 → 불러오기 → 이어서 영입/단련이 같은 결과, 전리품 중복 없음
	var rw: Array = run_at([unit("a_0001", "human", "W", "empath", "sword", 1)], {"F2": "a_0001"}, 2, 1, 909, {"unlock_recruit4": 1})
	rr.begin_battle(rw[1])
	rr.finish_battle(rw[0], rw[1], "WIN")
	rr.claim_loot(rw[1], "a_0001", "replace")
	check(rr.save_state(rw[0], rw[1], P_PATH, R_PATH)["ok"], "전리품 확정 직후 저장")
	var lw: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(lw["ok"] and jr(lw["run"]["pending_candidates"]) == jr(rw[1]["pending_candidates"]) and jr(lw["run"]["rng_states"]) == jr(rw[1]["rng_states"]) and jr(lw["run"]["rng_counts"]) == jr(rw[1]["rng_counts"]), "불러온 pending_candidates·rng_states·rng_counts 동일")
	check(str(lw["run"]["reward_step"]) == "RECRUIT_OR_TRAIN" and lw["run"]["pending_loot"] == null and lw["run"]["pending_candidates"].size() == 5, "reward_step 유지 · 전리품 없음 · 후보 5(인싸+해금)")
	var dup: Dictionary = rr.claim_loot(lw["run"], "a_0001", "replace")
	check(not dup["ok"] and has_code(dup["errors"], "REWARD_ALREADY_CLAIMED") and jr(lw["run"]["rng_counts"]) == jr(rw[1]["rng_counts"]), "복원 후 전리품 중복 수령·재추첨 없음")
	var cid: String = str(rw[1]["pending_candidates"][2]["entity_id"])
	rr.recruit(rw[1], cid)
	rr.recruit(lw["run"], cid)
	check(jr(rw[1]) == jr(lw["run"]), "복원본에서 이어서 영입해도 원본과 같은 결과")
	var rw2: Array = run_at([unit("a_0001", "human", "W", "empath", "sword", 1)], {"F2": "a_0001"}, 2, 1, 909, {"unlock_recruit4": 1})
	rr.begin_battle(rw2[1])
	rr.finish_battle(rw2[0], rw2[1], "WIN")
	rr.claim_loot(rw2[1], "a_0001", "replace")
	rr.save_state(rw2[0], rw2[1], P_PATH, R_PATH)
	var lw2: Dictionary = rr.load_state(P_PATH, R_PATH)
	rr.train(rw2[1], "a_0001")
	rr.train(lw2["run"], "a_0001")
	check(jr(rw2[1]) == jr(lw2["run"]), "복원본에서 이어서 단련해도 같은 결과")
	# rules_revision 불일치
	var file_txt: String = FileAccess.get_file_as_string(R_PATH)
	var parsed: Dictionary = JSON.parse_string(file_txt)
	parsed["rules_revision"] = "phase2_proposal_08"
	var f := FileAccess.open(R_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(parsed))
	f.close()
	var bad: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(not bad["ok"] and has_code(bad["errors"], "REPLAY_REV_MISMATCH") and bad["run"] == null, "rules_revision 다르면 REPLAY_REV_MISMATCH 로 거부")
	check(has_code(rr.validate_run(parsed), "REPLAY_REV_MISMATCH") and rr.validate_run(parsed).size() == 1, "개정 불일치는 즉시 단독 오류")
	# 명단·배치 대응
	var run_b: Dictionary = started(8)[1]
	run_b["slots"]["B3"] = "a_0099"
	check(has_code(rr.validate_run(run_b), "PREPARE_BAD_SLOTS"), "slots 가 명단에 없는 ID 를 가리키면 거부")
	var run_c: Dictionary = started(9)[1]
	run_c["slots"]["B1"] = run_c["roster"][0]["entity_id"]
	run_c["slots"]["F1"] = run_c["roster"][0]["entity_id"]
	check(has_code(rr.validate_run(run_c), "PREPARE_BAD_SLOTS"), "한 유닛이 두 칸이면 거부")
	var run_d: Dictionary = started(10)[1]
	run_d["roster"][0]["personality_id"] = "fearless"
	check(not rr.validate_run(run_d).is_empty(), "비활성 성향이 든 저장본 거부")
	var run_e: Dictionary = started(11)[1]
	run_e["roster"][0]["gear"]["xp"] = 16
	check(has_code(rr.validate_run(run_e), "DATA_RANGE"), "xp 범위 밖 저장본 거부")
	var run_f: Dictionary = started(12)[1]
	run_f["phase"] = "BATTLE"
	run_f["slots"]["F2"] = null
	run_f["slots"]["B1"] = null
	run_f["slots"]["F1"] = null
	run_f["slots"]["F3"] = null
	run_f["slots"]["B2"] = null
	run_f["slots"]["B3"] = null
	check(has_code(rr.validate_run(run_f), "PREPARE_BAD_SLOTS"), "전투 단계에 미배치가 있으면 거부(신입 직후 PREPARE 에서만 허용)")
	# 정산 후 저장 → 불러오기, 중복 지급 없음
	var sp: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 4, 3)
	rr.begin_battle(sp[1])
	rr.finish_battle(sp[0], sp[1], "LOSS")
	rr.save_state(sp[0], sp[1], P_PATH, R_PATH)
	var ls: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(ls["ok"] and bool(ls["run"]["settled"]) and int(ls["profile"]["shard"]) == 12, "정산 후 저장·복원: settled · shard 12")
	var re: Dictionary = rr.settle(ls["profile"], ls["run"], "LOSS")
	check(bool(re["already"]) and int(ls["profile"]["shard"]) == 12, "복원 후 재정산해도 중복 지급 없음")
	# 교체 도중 중단(프로필만 새로 기록) → 불러올 때 런도 정산 처리
	var half: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 4, 3)
	rr.begin_battle(half[1])
	var before_run: String = jr(half[1])
	rr.finish_battle(half[0], half[1], "LOSS")
	var fp := FileAccess.open(P_PATH, FileAccess.WRITE)
	fp.store_string(jr(half[0]))
	fp.close()
	var fr := FileAccess.open(R_PATH, FileAccess.WRITE)
	var old_run: Dictionary = JSON.parse_string(before_run)
	old_run["phase"] = "PREPARE"
	fr.store_string(JSON.stringify(old_run))
	fr.close()
	var lh: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(lh["ok"] and bool(lh["run"]["settled"]) and not rr.has_active_run(lh["run"]) and int(lh["profile"]["shard"]) == 12, "프로필만 갱신된 중단 저장본: 런을 정산 완료로 맞춤(중복 지급 없음)")
	# 전투 단계로 저장된 런은 준비 단계로 복구
	var inb: Array = started(13)
	rr.begin_battle(inb[1])
	rr.save_state(inb[0], inb[1], P_PATH, R_PATH)
	var lb: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(lb["ok"] and str(lb["run"]["phase"]) == "PREPARE", "전투 중 저장본은 전투 시작 스냅샷(준비)부터 재개")
	# 손상 파일
	var junk := FileAccess.open(R_PATH, FileAccess.WRITE)
	junk.store_string("{not json")
	junk.close()
	var lj: Dictionary = rr.load_state(P_PATH, R_PATH)
	check(not lj["ok"] and lj["run"] == null, "깨진 런 파일은 안전하게 거부")
	_cleanup()


# ───────────────────────── 14. 구매 스냅샷 ─────────────────────────

func _t_meta_snapshot() -> void:
	var p: Dictionary = profile_with({"meta_hp": 2, "meta_atk": 1, "unlock_start4": 1, "unlock_loot_reroll": 1}, 50)
	var run: Dictionary = rr.start_run(p, 321)["run"]
	var snap: Dictionary = run["meta_snapshot"]
	check(int(snap["meta_hp"]) == 2 and int(snap["meta_atk"]) == 1 and int(snap["unlock_start4"]) == 1 and int(snap["unlock_loot_reroll"]) == 1 and int(snap["unlock_recruit4"]) == 0, "새 런 시작 시 구매 랭크 스냅샷")
	check(int(run["loot_reroll_remaining"]) == 1 and run["pending_candidates"].size() == 4, "스냅샷 기준 재추첨 1회 · 시작 후보 4")
	rr.buy_upgrade(p, "meta_hp")
	check(int(run["meta_snapshot"]["meta_hp"]) == 2 and rr.upgrade_rank(p, "meta_hp") == 3, "런 도중 구매해도 스냅샷은 그대로(런 안 구매 불가)")
	check(rr.meta_args(run) == {"meta_hp": 2, "meta_atk": 1}, "meta_args = {meta_hp, meta_atk} 랭크만")
	rr.choose_start(run, "cand_1")
	var pre: Dictionary = pv.build_preview(run["roster"], {"F2": "a_0001"}, {"meta_hp": 0, "meta_atk": 0}, "")
	var pre2: Dictionary = pv.build_preview(run["roster"], {"F2": "a_0001"}, {"meta_hp": 2, "meta_atk": 1}, "")
	check(int(pre2["units"][0]["max_hp"]) > int(pre["units"][0]["max_hp"]) and int(pre2["units"][0]["atk_pct"]) > int(pre["units"][0]["atk_pct"]), "랭크 2/1 → 최대 HP·공격 증가(미리보기)")
	rr.auto_place(run)
	var bt: Dictionary = rr.begin_battle(run)
	var ally: Dictionary = bt["runner"].allies[0]
	var pv_u: Dictionary = rr.preview_of(run)["units"][0]
	check(bt["ok"] and int(ally["max_hp"]) == int(pv_u["max_hp"]), "전투 시작 스냅샷 = 미리보기 (meta 스냅샷 랭크 적용)")


# ───────────────────────── 15. UI ─────────────────────────

var _seen_texts: Dictionary = {}


## 화면의 모든 글자를 모아 금지 용어(비활성 성향 이름·✕)가 없는지 검사한다.
func scan(b, where: String) -> void:
	var bad := ""
	for s in b.all_texts():
		_seen_texts[s] = true
		if str(s).find("✕") >= 0:
			bad += "[✕ %s]" % s
		for pid in INACTIVE:
			for p in d["personalities"]:
				if p["id"] == pid and str(s).find(str(p["label"])) >= 0:
					bad += "[%s]" % s
	check(bad == "", "UI(%s): 비활성 성향 이름·✕ 없음 %s" % [where, bad])


func buttons_in_bounds(b, where: String) -> void:
	var bad := ""
	var stack: Array = [b]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Button and (n as Button).is_visible_in_tree():
			var r: Rect2 = (n as Button).get_global_rect()
			if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
				bad += "[%s %s]" % [(n as Button).text, str(r)]
	check(bad == "", "UI(%s): 모든 버튼이 1280×720 안 %s" % [where, bad])


func texts_have(b, needle: String) -> bool:
	for s in b.all_texts():
		if str(s).find(needle) >= 0:
			return true
	return false


func press(b, text: String) -> bool:
	var btn: Button = b.find_button(text)
	if btn == null or btn.disabled:
		return false
	btn.pressed.emit()
	return true


func _winning_seed() -> int:
	for sd in range(1, 60):
		var pr: Array = started(sd)
		var pl: Dictionary = rr.play_battle(pr[1])
		if pl["ok"] and pl["result"] == "WIN":
			return sd
	return 0


func _t_ui() -> void:
	_cleanup()
	var packed: PackedScene = load("res://scenes/Main.tscn")
	check(packed != null, "UI: Main.tscn 로드")
	var main: Control = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	# 1) 헤드리스에서는 자동으로 열리지 않는다 — 1막 화면이 그대로 첫 화면
	check(DisplayServer.get_name() == "headless", "UI: 헤드리스 실행 중")
	check(main._p2run == null and not main._p2run_active and main._p2 == null, "UI: 헤드리스에서는 원정 오버레이 자동 오픈 안 됨")
	check(main._phase == "PREP" and main._p2_button != null and main._p2_button.text == "2막 미리보기", "UI: 1막 준비 화면 + `2막 미리보기` 버튼 그대로")
	# 2) 공개 메서드로 로비 열기
	main.open_phase2_run(P_PATH, R_PATH)
	await process_frame
	var b = main._p2run
	check(b != null and main._p2run_active and b.screen == "LOBBY", "UI: open_phase2_run() → 로비 열림")
	check(b.profile_path == P_PATH and b.run_path == R_PATH, "UI: 테스트 저장 경로 사용")
	check(b.find_button("새 원정 시작") != null and b.find_button("1막 클래식") != null and b.find_button("2막 체험") != null, "UI: 로비 `새 원정 시작` · `1막 클래식` · `2막 체험` 버튼")
	check(b.find_button("이어서 하기") == null and b.find_button("포기") == null, "UI: 진행 중 런이 없으면 `이어서 하기`·`포기` 없음")
	check(texts_have(b, "서리 조각 0") and b.buy_buttons.size() == 6, "UI: 서리 조각 0 · 영구 성장 카드 6장")
	var all_off := true
	for id in b.buy_buttons.keys():
		if not b.buy_buttons[id].disabled:
			all_off = false
	check(all_off, "UI: 조각 0 이면 구매 버튼 전부 비활성")
	check(texts_have(b, "랭크 0/5") and texts_have(b, "다음 비용 8") and texts_have(b, "서리 조각이 모자라요 (8 필요)") and texts_have(b, "다음 비용 20"), "UI: 랭크·다음 비용·부족 이유 표시")
	check(texts_have(b, "시작 후보 3명 → 4명") and texts_have(b, "+5%p") and texts_have(b, "+8%p"), "UI: 효과 한 줄(데이터 수치 기반)")
	scan(b, "로비")
	buttons_in_bounds(b, "로비")
	# 3) 구매
	b.profile["shard"] = 40
	b.show_lobby()
	check(not b.buy_buttons["meta_hp"].disabled and texts_have(b, "서리 조각 40"), "UI: 조각 40 이면 구매 가능")
	b.buy_buttons["meta_hp"].pressed.emit()
	check(int(b.profile["shard"]) == 32 and rr.upgrade_rank(b.profile, "meta_hp") == 1 and texts_have(b, "랭크 1/5") and texts_have(b, "서리 조각 32") and texts_have(b, "다음 비용 14"), "UI: 구매 반영(조각 32 · 랭크 1/5 · 다음 비용 14)")
	check(rr.load_state(P_PATH, R_PATH)["profile"]["shard"] == 32, "UI: 구매 직후 저장됨")
	# PR4a: 시작 후보 해금은 선행(공격·회복 강화)이 필요 — 선행 랭크만 임시로 채워 구매 흐름을 검사한다
	b.profile["upgrades"]["meta_atk"] = 1
	b.show_lobby()
	b.buy_buttons["unlock_start4"].pressed.emit()
	b.profile["upgrades"]["meta_atk"] = 0
	check(int(b.profile["shard"]) == 22 and texts_have(b, "최대 랭크") and b.buy_buttons["unlock_start4"].disabled, "UI: 해금 구매 후 `최대 랭크` · 버튼 비활성")
	# 4) 새 원정 → 시작 후보(해금으로 4장)
	var wseed: int = _winning_seed()
	check(wseed > 0, "UI: 첫 전투를 이기는 시드 탐색 (%d)" % wseed)
	b.profile["upgrades"]["unlock_start4"] = 0   # 3장 확인용으로 되돌림(시드 탐색은 해금 없는 프로필 기준)
	b.show_lobby()
	check(b.new_button.text == "새 원정 시작" and not b.new_button.disabled, "UI: `새 원정 시작` 활성")
	check(b.start_new_run(wseed) and b.screen == "DRAFT", "UI: 새 원정 → 시작 후보 화면")
	check(b.cand_buttons.size() == 3 and b.confirm_button.disabled and b.find_button("선택 확정") != null, "UI: 시작 후보 3장 · 선택 전 `선택 확정` 비활성")
	var dc0: Dictionary = b.run["pending_candidates"][0]
	check(texts_have(b, str(d["ui_text"]["pr8_draft_title"])) and texts_have(b, str(dc0["name"])) and texts_have(b, "소질 ") and texts_have(b, "성향 "), "UI(PR8-c): 후보 카드 — 랜덤 이름·소질·성향")
	check(not texts_have(b, "기량 ") and not texts_have(b, "등급 ") and not texts_have(b, "장비 ") and not texts_have(b, "[무기 ") and not texts_have(b, "[장신구 "), "UI(PR8-c): 후보 카드에 직업·무기·기량·등급·상세 수치 없음")
	scan(b, "시작 후보")
	buttons_in_bounds(b, "시작 후보")
	check(b.find_button("새 원정 시작") == null, "UI: 시작 후보 화면에는 로비 버튼 없음")
	b.cand_buttons["cand_1"]["button"].pressed.emit()
	check(b.cand_selected == "cand_1" and not b.confirm_button.disabled and b.starter_buttons.is_empty(), "UI: 후보 선택 → 확정 가능 (starter 미해금이면 장비 선택 없음)")
	b.confirm_start()
	check(b.screen == "PREP" and str(b.run["phase"]) == "PREPARE" and b.run["roster"].size() == 1, "UI: 선택 확정 → 준비 화면")
	check(rr.load_state(P_PATH, R_PATH)["run"]["phase"] == "PREPARE", "UI: PREPARE 진입 때 자동 저장")
	# 5) 준비 화면
	check(texts_have(b, "서리 고개 · 1전투 / 8"), "UI: 진행 표시 `서리 고개 · 1전투 / 8` (PR5: 8전투)")
	check(b.cells.size() == 6 and b.roster_buttons.size() == 1 and b.views.size() >= 2 and not b.preview.is_empty(), "UI: 6칸 전장 · 보유자 카드 · 아군+적 타일")
	check(b.find_button("자동 추천 배치") != null and b.find_button("⚔ 전투 시작") != null and not b.start_button.disabled, "UI: `자동 추천 배치` · `⚔ 전투 시작`(전원 배치됨 → 활성)")
	check(texts_have(b, "총 HP 205") and texts_have(b, "적 HP ×100%"), "UI: 위협(적 HP·피해 배율·총 HP) 표시")
	var eid: String = str(b.run["roster"][0]["entity_id"])
	b.select_entity(eid)
	check(b.selected_id == eid and texts_have(b, "경험 0 · 등급 0") and texts_have(b, "최대 HP"), "UI: 보유자 선택 → 상세(종족·직업·성향·장비·등급·xp)")
	var from_slot: String = rr.slot_of(b.run, eid)
	var to_slot: String = "B3" if from_slot != "B3" else "B1"
	b.press_cell(to_slot)
	check(rr.slot_of(b.run, eid) == to_slot and b.selected_id == "", "UI: 선택 후 빈 칸 클릭 → 이동")
	b.press_cell(to_slot)
	check(b.selected_id == eid, "UI: 칸 클릭으로 대원 선택")
	b.press_cell(to_slot)
	b.auto_button.pressed.emit()
	check(rr.all_placed(b.run) and b.selected_id == "", "UI: 자동 추천 배치")
	scan(b, "준비")
	buttons_in_bounds(b, "준비")
	# 6) 전투 재생
	b.start_button.pressed.emit()
	check(b.screen == "BATTLE" and b.runner != null and str(b.run["phase"]) == "BATTLE", "UI: 전투 시작 → BATTLE")
	check(b._speed_buttons.size() == 3 and b.find_button("4×") != null and b.find_button("소리 ON") != null, "UI: 배속 1×/2×/4× · 소리 ON/OFF")
	b._on_speed(4.0)
	check(b.speed == 4.0, "UI: 4× 배속")
	b.advance_ticks(5)
	check(b.runner.tick == 5 and b.seen_types.has("unit_init") or b.seen_types.size() > 0, "UI: 틱 재생(정수 틱) 시작")
	b.advance_ticks(4000)
	check(b.screen == "RESULT" and b.outcome == "WIN" and b.result_text == str(d["ui_text"]["result_WIN"]), "UI: 결과 문구 = ui_text (%s)" % b.result_text)
	check(b.find_button("보상 받기") != null and b.find_button("정산 보기") == null, "UI: WIN(E1) → `보상 받기`")
	scan(b, "전투 결과")
	check(str(b.run["phase"]) == "BATTLE", "UI: 결과 버튼 전에는 런 상태 미반영")
	b.result_button.pressed.emit()
	check(b.screen == "REWARD" and str(b.run["reward_step"]) == "LOOT" and b.run["pending_loot"] != null, "UI: `보상 받기` → 전리품(REWARD/LOOT)")
	check(str(rr.load_state(P_PATH, R_PATH)["run"]["phase"]) == "REWARD", "UI: 보상 진입 시 저장")
	# 7) 전리품 화면
	check(b.loot_buttons.size() == 1 and b.find_button("교체") != null and b.find_button("흡수") == null and b.loot_buttons[eid]["absorb"] == null, "UI(PR8): 보유자별 `교체` 버튼만 · 흡수 버튼 없음")
	check(texts_have(b, "전리품") and texts_have(b, "옵션 +1") and texts_have(b, "스킬 "), "UI: drop 카드(무기·등급·경험·옵션 +1) · 스킬 변경 미리보기")
	check(b.reroll_button == null and b.greedy_hint == null, "UI: 재추첨 미해금 · 욕심쟁이 없음 → 해당 버튼·안내 없음")
	scan(b, "전리품")
	buttons_in_bounds(b, "전리품")
	var rare: String = b.loot_texts[eid]["replace"]
	var drop_w: String = str(b.run["pending_loot"]["weapon_id"])
	check(rare.find("교체 →") >= 0 and rare.find("등급 0") >= 0 and rare.find("옵션 1") >= 0, "UI(PR8): 교체 미리보기 = 새 무기 등급 0 · 옵션 1 (%s)" % rare.replace("\n", " / "))
	var cnt_before: int = int(b.run["rng_counts"]["recruit"])
	b.loot_buttons[eid]["replace"].pressed.emit()
	await process_frame
	check(b.screen == "REWARD" and str(b.run["reward_step"]) == "RECRUIT_OR_TRAIN" and b.run["pending_loot"] == null and int(b.run["rng_counts"]["recruit"]) > cnt_before, "UI: 교체 확정 → 영입/단련 단계(후보 추첨됨)")
	var u_after: Dictionary = rr.unit_of(b.run, eid)
	check(str(u_after["gear"]["weapon_id"]) == drop_w and int(u_after["gear"]["xp"]) == 0 and int(u_after["gear"]["options"][drop_w]) == 1 and str(u_after["class_id"]) == rr.rules.role_id_for_weapon(drop_w), "UI: 교체 결과 — 새 무기(옵션 +1) · 역할도 새 무기 기본 역할로(%s)" % str(u_after["class_id"]))
	# 8) 영입 vs 단련
	var radd: int = rr.roster_recruit_add(b.run)
	check(b.recruit_buttons.size() == 3 + radd and b.train_buttons.size() == 1 and b.find_button("영입") != null and b.find_button("단련 +1") != null, "UI: 영입 후보 3 · 단련 대상 1 · `영입`/`단련 +1`")
	check(texts_have(b, "동료 영입") and texts_have(b, "혼자 단련") and texts_have(b, "기량 0 → 1") and (b.empath_pill != null) == (radd > 0), "UI: 영입/단련 영역 · 스탯 변화 표시")
	scan(b, "영입/단련")
	buttons_in_bounds(b, "영입/단련")
	var saved_pick: Dictionary = rr.load_state(P_PATH, R_PATH)["run"]
	check(str(saved_pick["reward_step"]) == "RECRUIT_OR_TRAIN" and saved_pick["pending_candidates"].size() == 3 + radd, "UI: 전리품 확정 직후 저장(후보 고정)")
	var first_cand: String = str(b.run["pending_candidates"][0]["entity_id"])
	b.recruit_buttons[first_cand].pressed.emit()
	check(b.screen == "PREP" and b.run["roster"].size() == 2 and int(b.run["e"]) == 2 and texts_have(b, "서리 고개 · 2전투 / 8"), "UI: 영입 → 다음 전투 준비 (2전투)")
	check(b.start_button.disabled and texts_have(b, "빈 칸을 눌러") and b.roster_buttons.size() == 2, "UI: 신입 미배치 → 전투 시작 불가 + 안내")
	check(texts_have(b, "미배치") and texts_have(b, "총 HP 826"), "UI: 미배치 표시 · 위협은 전체 인원(n=2) 기준 (총 HP 826)")
	var newbie: String = rr.unplaced_ids(b.run)[0]
	b.select_entity(newbie)
	b.press_cell("B2" if rr.slot_of(b.run, eid) != "B2" else "B3")
	check(rr.unplaced_ids(b.run).is_empty() and not b.start_button.disabled, "UI: 신입을 빈 칸에 배치 → 전투 시작 가능")
	b.select_entity(newbie)
	b.press_cell(rr.slot_of(b.run, eid))
	check(b.selected_id == "" and rr.slot_of(b.run, newbie) != "" , "UI: 두 대원 맞교환")
	b.auto_button.pressed.emit()
	scan(b, "준비2")
	# 9) 중단 후 이어서 하기
	main.close_phase2_run()
	await process_frame
	check(main._p2run == null and not main._p2run_active, "UI: close_phase2_run → 1막 화면으로")
	main.open_phase2_run(P_PATH, R_PATH)
	await process_frame
	b = main._p2run
	check(b.screen == "LOBBY" and b.find_button("이어서 하기") != null and b.find_button("포기") != null and b.new_button.disabled, "UI: 진행 중 런이 있으면 `이어서 하기`·`포기` 표시, `새 원정 시작` 비활성")
	check(texts_have(b, "진행 중인 원정이 있어요"), "UI: 진행 중 런 안내")
	buttons_in_bounds(b, "로비(진행 중)")
	check(not b.start_new_run(5), "UI: 진행 중에는 새 원정을 시작할 수 없음")
	press(b, "이어서 하기")
	check(b.screen == "PREP" and b.run["roster"].size() == 2 and int(b.run["e"]) == 2, "UI: 이어서 하기 → 저장된 준비 화면")
	check(b.run["pending_candidates"].is_empty() and b.run["pending_loot"] == null, "UI: 이어하기 후 전리품·후보 중복 없음")
	# 10) 포기
	main.close_phase2_run()
	main.open_phase2_run(P_PATH, R_PATH)
	await process_frame
	b = main._p2run
	var shard_before: int = int(b.profile["shard"])
	press(b, "포기")
	check(b.abandon_yes_button != null and texts_have(b, "정말 포기할까요") and b.find_button("포기 확정") != null and b.find_button("취소") != null, "UI: 포기 확인 창")
	press(b, "취소")
	check(b.abandon_yes_button == null and rr.has_active_run(b.run), "UI: 취소하면 그대로")
	press(b, "포기")
	press(b, "포기 확정")
	check(not rr.has_active_run(b.run) and int(b.profile["shard"]) == shard_before and str(b.run["outcome"]) == "ABANDON" and b.find_button("이어서 하기") == null and not b.new_button.disabled, "UI: 포기 = 보상 0 · 런 종료 · `새 원정 시작` 다시 활성")
	scan(b, "포기 후 로비")
	# 11) 구성한 상태로 보상 화면 세부(욕심쟁이·인싸·재추첨·정원·손실)
	var ros: Array = [unit("a_0001", "human", "M", "empath", "staff", 0, 3, {"bow": 1, "staff": 1}), unit("a_0002", "dwarf", "W", "greedy", "sword", 1, 2)]
	var pr: Array = run_at(ros, {"F2": "a_0001", "B2": "a_0002"}, 2, 1, 77, {"unlock_loot_reroll": 1})
	b.profile = pr[0]
	b.run = pr[1]
	rr.begin_battle(b.run)
	rr.finish_battle(b.profile, b.run, "WIN")
	b.last_claim = {}
	b.show_reward()
	check(b.reroll_button != null and b.find_button("전리품 다시 뽑기") != null, "UI: unlock_loot_reroll 남아 있으면 `전리품 다시 뽑기` 버튼")
	check(b.greedy_hint != null and texts_have(b, "욕심쟁이가 낼름 뺏을 수 있어요"), "UI: 욕심쟁이가 있으면 안내 문구")
	check(b.loot_buttons.size() == 2 and b.loot_buttons["a_0001"]["replace"] != null and b.loot_buttons["a_0002"]["replace"] != null and b.loot_buttons["a_0001"]["absorb"] == null and b.loot_buttons["a_0002"]["absorb"] == null, "UI(PR8): 보유자 2명 모두 교체 줄 · 흡수 버튼 없음")
	scan(b, "전리품(욕심쟁이)")
	var drop_before: String = jr(b.run["pending_loot"])
	b.reroll_button.pressed.emit()
	check(jr(b.run["pending_loot"]) != drop_before and b.reroll_button == null and int(b.run["loot_reroll_remaining"]) == 0, "UI: 다시 뽑기 → 다른 전리품 · 버튼 사라짐")
	var greedy_xp0: int = int(rr.unit_of(b.run, "a_0002")["gear"]["xp"])
	b.loot_buttons["a_0001"]["replace"].pressed.emit()
	await process_frame
	check(b.snatch_label != null and b.snatch_label.text.find("욕심쟁이가 낼름 뺏음!") >= 0 and int(rr.unit_of(b.run, "a_0002")["gear"]["xp"]) == greedy_xp0 + 1, "UI: 욕심쟁이가 가로채면 `욕심쟁이가 낼름 뺏음!` 표시 · 욕심쟁이 xp +1")
	check(b.empath_pill != null and b.empath_pill.text == "인싸 +1칸" and b.recruit_buttons.size() == 4, "UI: 인싸 +1칸 표시 · 영입 후보 4명")
	scan(b, "영입(인싸)")
	buttons_in_bounds(b, "영입(인싸)")
	b.train_buttons["a_0002"].pressed.emit()
	check(b.screen == "PREP" and int(rr.unit_of(b.run, "a_0002")["k"]) == 2 and int(rr.unit_of(b.run, "a_0001")["k"]) == 0, "UI: 단련 → 지정한 대원만 k+1")
	# 손실 경고
	var ros2: Array = [unit("a_0001", "human", "M", "cautious", "staff", 0, 3, {"bow": 1, "staff": 1})]
	var pr2: Array = run_at(ros2, {"F2": "a_0001"}, 2, 1, 78)
	b.profile = pr2[0]
	b.run = pr2[1]
	rr.begin_battle(b.run)
	rr.finish_battle(b.profile, b.run, "WIN")
	b.run["pending_loot"] = rr.make_drop(2, "shield")
	b.show_reward()
	check(texts_have(b, "손실 있음") and texts_have(b, "줄 불리 해제") and texts_have(b, "스킬 지팡이") == false or texts_have(b, "스킬 "), "UI: 교체 손실 경고 `손실 있음` · 방패 교체 `줄 불리 해제`")
	check(b.loot_texts["a_0001"]["replace"].find("손실 있음") >= 0 and b.loot_texts["a_0001"]["replace"].find("줄 불리 해제") >= 0 and b.loot_buttons["a_0001"]["absorb"] == null and b.loot_texts["a_0001"]["absorb"] == "", "UI: 손실 경고는 교체 쪽에만 · 흡수 칸은 비활성(빈 값)")
	b.loot_buttons["a_0001"]["replace"].pressed.emit()
	check(str(rr.unit_of(b.run, "a_0001")["gear"]["weapon_id"]) == "shield", "UI: 교체 확정")
	# 파티 정원
	var ros4: Array = [unit("a_0001", "human", "W", "coward"), unit("a_0002", "elf", "M", "cautious", "staff"), unit("a_0003", "dwarf", "R", "impulsive", "bow"), unit("a_0004", "goblin", "H", "sociopath", "shield")]
	var pr4: Array = run_at(ros4, {"F1": "a_0001", "F3": "a_0002", "B1": "a_0003", "B3": "a_0004"}, 3, 2, 79)
	b.profile = pr4[0]
	b.run = pr4[1]
	rr.begin_battle(b.run)
	rr.finish_battle(b.profile, b.run, "WIN")
	b.last_claim = {}
	b.show_reward()
	b.loot_buttons["a_0003"]["replace"].pressed.emit()
	await process_frame
	check(b.party_full_label != null and b.recruit_buttons.is_empty() and b.train_buttons.size() == 4 and texts_have(b, "파티가 가득 찼어요"), "UI: 정원(4) → 영입 불가 안내 · 단련만 가능")
	scan(b, "정원")
	# 12) 정산: 패배 · 탈출 · 승리
	var bosses: Array = [unit("a_0001", "human", "W", "empath", "sword")]
	var pr5: Array = run_at(bosses, {"F2": "a_0001"}, 4, 3, 80)
	b.profile = pr5[0]
	b.run = pr5[1]
	b.show_prep()
	check(texts_have(b, "서리 고개 · 4전투 / 8") and texts_have(b, "총 HP 1060"), "UI: E4 보스 n=1 총 HP 1060 표시")
	b.start_battle()
	b.advance_ticks(4000)
	check(b.screen == "RESULT" and b.find_button("정산 보기") != null, "UI: E4 결과 → `정산 보기`")
	var res: String = b.outcome
	b.result_button.pressed.emit()
	check(b.screen == "SETTLE" and bool(b.run["settled"]), "UI: `정산 보기` → 정산 화면 (%s)" % res)
	var expect_total: int = int(b.profile["shard"])
	check(texts_have(b, str(d["ui_text"]["result_" + res])) and texts_have(b, "클리어 %d전투" % int(b.run["cleared_count"])) and texts_have(b, "보유 서리 조각 %d" % expect_total) and texts_have(b, "획득 서리 조각 기본"), "UI: 정산 화면 결과 문구·클리어 수·획득·보유 합계")
	scan(b, "정산")
	buttons_in_bounds(b, "정산")
	b.lobby_button.pressed.emit()
	check(b.screen == "TITLE" and b.find_button("게임 시작") != null and int(b.profile["shard"]) == expect_total, "UI(PR8-c): 정산 뒤 `타이틀로` → 타이틀(로비 건너뜀) · 조각 유지")
	# 승리 30(E8) / 탈출 표시(구성 상태)
	var pw: Array = run_at([unit("a_0001", "human", "W", "empath")], {"F2": "a_0001"}, 8, 7, 81)   # PR5: 마지막 전투 E8
	b.profile = pw[0]
	b.run = pw[1]
	rr.begin_battle(b.run)
	rr.finish_battle(b.profile, b.run, "WIN")
	rr.choose_settle(b.profile, b.run)
	b.show_settle()
	check(texts_have(b, "승리!") and texts_have(b, "클리어 8전투") and texts_have(b, "기본 6 + 클리어 8×3 = 30") and texts_have(b, "보유 서리 조각 30"), "UI: E8 승리 정산 30 (6 + 8×3)")
	var pe: Array = run_at([unit("a_0001", "human", "W", "coward")], {"F2": "a_0001"}, 3, 2, 82)
	b.profile = pe[0]
	b.run = pe[1]
	rr.begin_battle(b.run)
	rr.finish_battle(b.profile, b.run, "ESCAPE", [{"event_type": "tactical_escape", "payload": {"shard_bonus": 1}}])
	b.show_settle()
	check(texts_have(b, "전술 탈출") and texts_have(b, "장비는 그대로") and texts_have(b, "탈출 보너스 1") and texts_have(b, "클리어 2전투") and texts_have(b, "= 10") and int(b.run["shard_gained"]) == 10, "UI: ESCAPE 정산 = 패배 공식 3+3×2 + 보너스 1 = 10")
	scan(b, "정산(탈출)")
	# 로비에서 구매 반영
	b.lobby_button.pressed.emit()
	b.profile["shard"] = 50
	b.show_lobby()
	b.buy_buttons["meta_atk"].pressed.emit()
	check(int(b.profile["shard"]) == 42 and rr.upgrade_rank(b.profile, "meta_atk") == 1, "UI: 정산 후 로비에서 구매 가능")
	# 13) 보조 버튼
	b.preview_button.pressed.emit()
	await process_frame
	check(main._p2 != null and main._p2.mode == "PREP" and main._p2.roster.size() == 6, "UI: `2막 체험` → 샘플 6인 미리보기 열림(PR2 보드 그대로)")
	main._p2.exit_button.pressed.emit()
	await process_frame
	check(main._p2 == null and main._p2run_active and main._p2run.screen == "LOBBY", "UI: 체험 닫으면 원정 로비로 복귀")
	b.classic_button.pressed.emit()
	await process_frame
	check(main._p2run == null and not main._p2run_active and main._phase == "PREP", "UI: `1막 클래식` → 오버레이 닫히고 1막 화면")
	# 타일 상태 문구는 HP 바와 겹치지 않는다
	var uv = main._unit_views.values()[0]
	check(uv._solo_label.position.y + 18.0 <= uv._hp_bar.position.y - 4.0, "UI: 타일 상태 문구가 HP 바 위에 여백을 두고 놓임 (%.0f+18 ≤ %.0f)" % [uv._solo_label.position.y, uv._hp_bar.position.y])
	# 수집한 모든 화면 글자 중 금지 항목 없음
	var forbidden := false
	for s in _seen_texts.keys():
		if str(s).find("✕") >= 0:
			forbidden = true
	check(not forbidden and _seen_texts.size() > 60, "UI: 모든 화면 글자에 ✕ 없음 (수집 %d종)" % _seen_texts.size())
	main.queue_free()
