extends SceneTree
## 《오프클래스》 Phase 2 PR5 — 8전투 데모 대량 봇 시뮬레이션 밸런스 리포트 (헤드리스, 판정 아님: 표만 출력)
##
## 실행:
##   godot --headless --path . --script res://tests/balance_report_pr5.gd
##   (빠른 점검) godot --headless --path . --script res://tests/balance_report_pr5.gd -- --n0=40 --ns=30
##   (PR6 전/후 비교) `-- --sink=0`(기본 · PR5 정책 그대로) / `-- --sink=1`(여관 장비 강화로 남는 동전 소비)
##
## 마지막 줄: BALANCE_REPORT_DONE
## 봇 정책은 phase2_pr4a_test.gd `_play`/`_reward_random`/`_reward_smart` 와 같다(같은 규칙·같은 씨앗 공식).
##  A) 0노드 · 무작위 파티(무작위 시작·무작위 영입/흡수) · 초보 배치(auto_place_beginner)
##  B) 노드+시너지: pr4a B 조건과 같은 노드 랭크 + 스마트 시작 후보 + 스마트 자동 배치(auto_place) + 스마트 보상
## 규칙·RNG·수치는 읽기만 한다(숨은 보정 없음).

const V = preload("res://scripts/core/phase2_data_validator.gd")
const RunRules = preload("res://scripts/core/phase2_run.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")

const BATTLES: int = 8
const RACES: Array = ["human", "dwarf", "goblin", "elf"]
const CLASSES: Array = ["W", "M", "R", "H"]
const PERS: Array = ["sociopath", "empath", "coward", "greedy", "impulsive", "cautious"]
const WEAPONS: Array = ["sword", "bow", "staff", "shield"]
const SMART_NODES: Dictionary = {"upgrades": {"meta_hp": 3, "meta_atk": 3, "unlock_recruit4": 1, "unlock_start4": 1},
	"node_ranks": {"unlock_party5": 1, "tavern_start_coin": 1, "tavern_sell_bonus": 1, "tavern_reroll_discount": 1}}

var d: Dictionary = {}
var rr
var pv
var n_random: int = 120
var n_smart: int = 80
var sink: int = 0            # PR6: 1 이면 봇이 여관에서 영입/단련 전에 여분 동전으로 장비 강화(rr.forge_gear)를 쓴다
var _forged: int = 0         # 현재 런에서 쓴 강화 횟수


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--n0="):
			n_random = int(str(a).substr(5))
		elif str(a).begins_with("--ns="):
			n_smart = int(str(a).substr(5))
		elif str(a).begins_with("--sink="):
			sink = int(str(a).substr(7))
	var loaded: Dictionary = V.load_file()
	if not loaded["ok"]:
		print("데이터 로드 실패: ", loaded["errors"])
		quit(1)
		return
	d = loaded["data"]
	rr = RunRules.new(d)
	pv = rr.pv
	print("== 오프클래스 PR5/PR6 밸런스 리포트 · rules_revision %s · 데모 %d전투 · sink=%d (장비 강화 %s: 비용 %d · 경험 +%d · 여관당 최대 %d회) ==" % [str(d["rules_revision"]), rr.mode_of({"mode_id": "demo"})["encounter_ids"].size(), sink,
		"사용" if sink == 1 else "미사용", int(d["tavern"]["forge_cost"]), int(d["tavern"]["forge_xp_gain"]), int(d["tavern"]["forge_limit"])])
	_print_encounters()
	_section_e1_combos()
	var a: Array = _batch(n_random, {}, false, 1000)
	var b: Array = _batch(n_smart, SMART_NODES, true, 1000)
	_print_battle_table("A) 0노드 · 무작위 파티 · 초보 배치 · 무작위 보상 (n=%d)" % n_random, a)
	_print_battle_table("B) 노드+시너지 · 스마트 배치 · 스마트 보상 (n=%d)" % n_smart, b)
	_print_factor_runs("C-ii) 0노드 무작위 런 — 요소가 파티에 포함된 전투의 승률 / 그 런의 E8 클리어율", a)
	_print_economy("D) 경제 · 보상 (A)", a)
	_print_economy("D) 경제 · 보상 (B)", b)
	print("BALANCE_REPORT_DONE")
	quit(0)


# ───────────────────────── 표 도우미 ─────────────────────────

func _pct(a: int, b: int) -> float:
	return 100.0 * float(a) / float(b) if b > 0 else 0.0


func _print_encounters() -> void:
	print("\n[전투 편성 · 지역 배율 적용 총 HP (n=1 / n=4 파티 스케일)]")
	var ids: Array = rr.mode_of({"mode_id": "demo"})["encounter_ids"]
	for i in range(ids.size()):
		var t1: Dictionary = pv.threat(str(ids[i]), 1)
		var t4: Dictionary = pv.threat(str(ids[i]), 4)
		print("  E%d %-9s %s  총HP n=1 %5d · n=4 %5d  기본 %s 특수 %s" % [i + 1, ids[i], str(rr.region_label_for({"mode_id": "demo", "e": i + 1})),
			int(t1["total_hp"]), int(t4["total_hp"]), str(t1["enemies"].map(func(x): return x["basic_shown"])), str(t1["enemies"].map(func(x): return x["special_shown"]))])


# ───────────────────────── C-i) E1 384 단판 ─────────────────────────

func _section_e1_combos() -> void:
	var pool: Array = rr.build_pool()
	var rows: Array = []
	for t in pool:
		var u: Dictionary = rr.make_unit("a_1", t)
		var pl: Dictionary = pv.auto_place_beginner([u], {}, "")
		var slot: String = ""
		for sid in pl["placement"].keys():
			slot = sid
		var r = Runner.new(d)
		var def: Dictionary = {"entity_id": "a_1", "race_id": u["race_id"], "class_id": u["class_id"], "personality_id": u["personality_id"], "k": 0, "slot": slot, "gear": u["gear"]}
		r.setup([def], "frost_01", 1, 7, {})
		r.run_to_end()
		var hp_pct: float = 100.0 * float(r.allies[0]["hp"]) / float(r.allies[0]["max_hp"]) if r.result == "WIN" else 0.0
		rows.append({"race": str(u["race_id"]), "class": str(u["class_id"]), "pers": str(u["personality_id"]), "weapon": str(u["gear"]["weapon_id"]), "win": r.result == "WIN", "hp": hp_pct, "tick": int(r.tick)})
	var wins: int = 0
	for r in rows:
		if r["win"]:
			wins += 1
	print("\n[C-i) E1 단판 %d조합 · 0노드 · 초보 배치 · 1인] 승리 %d/%d" % [rows.size(), wins, rows.size()])
	for key in ["race", "class", "pers", "weapon"]:
		var vals: Array = {"race": RACES, "class": CLASSES, "pers": PERS, "weapon": WEAPONS}[key]
		for v in vals:
			var n: int = 0
			var w: int = 0
			var hp_sum: float = 0.0
			var tk: int = 0
			for r in rows:
				if r[key] == v:
					n += 1
					if r["win"]:
						w += 1
						hp_sum += r["hp"]
						tk += int(r["tick"])
			print("  %-6s %-10s 표본 %3d · 승률 %5.1f%% · 승리 시 남은 HP 평균 %5.1f%% · 평균 틱 %d" % [key, v, n, _pct(w, n), hp_sum / float(maxi(w, 1)), tk / maxi(w, 1)])


# ───────────────────────── 시뮬 ─────────────────────────

func _batch(n: int, ranks: Dictionary, smart: bool, base: int) -> Array:
	var out: Array = []
	for i in range(n):
		out.append(_play(base + i * 7919, ranks, smart))
	return out


func _draft_all(run: Dictionary) -> void:
	while str(run["phase"]) == "START_DRAFT":
		rr.choose_start(run, str(run["pending_candidates"][0]["entity_id"]))


func _snap(run: Dictionary) -> Array:
	var out: Array = []
	for u in run["roster"]:
		out.append({"race": str(u["race_id"]), "class": str(u["class_id"]), "pers": str(u["personality_id"]), "weapon": str(u["gear"]["weapon_id"])})
	return out


func _play(seed_in: int, ranks: Dictionary, smart: bool) -> Dictionary:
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
	var rec: Dictionary = {"res": [], "party": [], "coins": [], "recruits": 0, "trains": 0, "shard": 0, "cleared": 0, "forged": 0}
	_forged = 0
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
			rec["res"].append("ERR")
			break
		rec["party"].append(_snap(run))
		rec["coins"].append(rr.coins_of(run))
		var rn = bt["runner"]
		rn.run_to_end()
		rec["res"].append(str(rn.result))
		var f: Dictionary = rr.finish_battle(p, run, rn.result, rn.events)
		if f["next"] == "REWARD":
			var size0: int = run["roster"].size()
			var k0: int = 0
			for u in run["roster"]:
				k0 += int(u["k"])
			if smart:
				_reward_smart(run)
			else:
				_reward_random(run, seed_in)
			var k1: int = 0
			for u in run["roster"]:
				k1 += int(u["k"])
			rec["recruits"] += run["roster"].size() - size0
			if k1 > k0:
				rec["trains"] += 1
	rec["shard"] = int(run.get("shard_gained", 0))
	rec["cleared"] = int(run["cleared_count"])
	rec["coins_end"] = rr.coins_of(run)
	rec["forged"] = _forged
	return rec


func _reward_random(run: Dictionary, s: int) -> void:
	var u: Dictionary = run["roster"][(s + int(run["e"])) % run["roster"].size()]
	rr.claim_loot(run, u["entity_id"], "absorb")
	_sink(run, s, false)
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


## PR6 `--sink=1`: 당장 영입할 비용(+리롤 1회분)은 남기고, 남는 동전으로 허용되는 만큼 장비 강화.
## 스마트 봇은 장비 경험이 가장 낮은 보유자, 무작위 봇은 시드 기반 결정론적 보유자(경험 최대면 건너뜀).
func _sink(run: Dictionary, s: int, smart: bool) -> void:
	if sink != 1:
		return
	var reserve: int = 0
	if rr.can_recruit_now(run)["ok"]:
		reserve = rr.recruit_cost(run) + int(d["tavern"]["reroll_cost"])
	var cap: int = int(d["equipment_progression"]["xp_cap"])
	var k: int = 0
	while rr.can_forge(run)["ok"] and rr.coins_of(run) - rr.forge_cost(run) >= reserve:
		var target: Dictionary = {}
		if smart:
			for u in run["roster"]:
				if int(u["gear"]["xp"]) < cap and (target.is_empty() or int(u["gear"]["xp"]) < int(target["gear"]["xp"])):
					target = u
		else:
			for i in range(run["roster"].size()):
				var cu: Dictionary = run["roster"][(s + int(run["e"]) + k + i) % run["roster"].size()]
				if int(cu["gear"]["xp"]) < cap:
					target = cu
					break
		if target.is_empty():
			return
		if not bool(rr.forge_gear(run, str(target["entity_id"]))["ok"]):
			return
		_forged += 1
		k += 1


func _reward_smart(run: Dictionary) -> void:
	var full_party: bool = run["roster"].size() >= rr.party_cap(run)
	if not full_party:
		rr.claim_loot(run, "", "sell")
	else:
		rr.claim_loot(run, _lowest(run, "xp")["entity_id"], "absorb")
		_sink(run, 0, true)
		rr.train(run, _lowest(run, "k")["entity_id"])
		return
	_sink(run, 0, true)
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


# ───────────────────────── 집계 출력 ─────────────────────────

func _print_battle_table(title: String, recs: Array) -> void:
	var n: int = recs.size()
	var reach: Array = []
	var win: Array = []
	for _i in range(BATTLES):
		reach.append(0)
		win.append(0)
	var total_cleared: int = 0
	for r in recs:
		total_cleared += int(r["cleared"])
		for e in range(r["res"].size()):
			reach[e] += 1
			if r["res"][e] == "WIN":
				win[e] += 1
	print("\n[%s]" % title)
	print("  전투      도달   승리  승률(도달 대비)  통과율(전체 대비)")
	for e in range(BATTLES):
		print("  E%d %s %5d %5d      %5.1f%%          %5.1f%%" % [e + 1, "★보스" if e == 3 or e == 7 else "     ", reach[e], win[e], _pct(win[e], reach[e]), _pct(win[e], n)])
	print("  ▶ E1 클리어율 %.1f%% · E4 중간 보스 통과율 %.1f%% (도달 대비 %.1f%%) · E8 최종 클리어율 %.1f%% · 평균 클리어 수 %.2f/8" % [
		_pct(win[0], n), _pct(win[3], n), _pct(win[3], reach[3]), _pct(win[7], n), float(total_cleared) / float(maxi(n, 1))])


func _print_factor_runs(title: String, recs: Array) -> void:
	print("\n[%s]" % title)
	for key in ["race", "class", "pers", "weapon"]:
		var vals: Array = {"race": RACES, "class": CLASSES, "pers": PERS, "weapon": WEAPONS}[key]
		for v in vals:
			var bn: int = 0
			var bw: int = 0
			var rn: int = 0
			var rc: int = 0
			for r in recs:
				var last_has: bool = false
				for e in range(r["party"].size()):
					var has: bool = false
					for u in r["party"][e]:
						if u[key] == v:
							has = true
					if has:
						bn += 1
						if r["res"][e] == "WIN":
							bw += 1
					if e == r["party"].size() - 1:
						last_has = has
				if last_has:
					rn += 1
					if r["res"].size() == BATTLES and r["res"][BATTLES - 1] == "WIN":
						rc += 1
			print("  %-6s %-10s 전투 표본 %4d · 승률 %5.1f%% · 런 표본 %3d · E8 클리어율 %5.1f%%" % [key, v, bn, _pct(bw, bn), rn, _pct(rc, rn)])


func _print_economy(title: String, recs: Array) -> void:
	var n: int = maxi(recs.size(), 1)
	var shard: int = 0
	var rec_n: int = 0
	var tr_n: int = 0
	var coin_e8: int = 0
	var coin_e8_n: int = 0
	var coin_end: int = 0
	var coin_max: int = 0
	var coin_by: Array = []
	var coin_by_n: Array = []
	for _i in range(BATTLES):
		coin_by.append(0)
		coin_by_n.append(0)
	for r in recs:
		shard += int(r["shard"])
		rec_n += int(r["recruits"])
		tr_n += int(r["trains"])
		coin_end += int(r["coins_end"])
		for e in range(r["coins"].size()):
			coin_by[e] += int(r["coins"][e])
			coin_by_n[e] += 1
			coin_max = maxi(coin_max, int(r["coins"][e]))
		if r["coins"].size() == BATTLES:
			coin_e8 += int(r["coins"][BATTLES - 1])
			coin_e8_n += 1
	print("\n[%s]" % title)
	var forged_total: int = 0
	for r in recs:
		forged_total += int(r["forged"])
	print("  평균 획득 서리 조각 %.2f · 평균 영입 %.2f명 · 평균 단련 %.2f회 (보상 화면당 1회 선택)" % [float(shard) / float(n), float(rec_n) / float(n), float(tr_n) / float(n)])
	print("  장비 강화 사용 평균 %.2f회/런 (총 %d회 · 비용 %d)" % [float(forged_total) / float(n), forged_total, forged_total * int(d["tavern"]["forge_cost"])])
	var line: String = "  전투 시작 시 보유 동전 평균:"
	for e in range(BATTLES):
		line += " E%d %.1f" % [e + 1, float(coin_by[e]) / float(maxi(coin_by_n[e], 1))]
	print(line)
	print("  E8 시작 시 미사용 동전 평균 %.1f (E8 도달 %d런) · 런 종료 시 평균 %.1f · 관측 최대 %d" % [float(coin_e8) / float(maxi(coin_e8_n, 1)), coin_e8_n, float(coin_end) / float(n), coin_max])
