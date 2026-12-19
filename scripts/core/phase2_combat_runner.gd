extends RefCounted
## Phase 2 헤드리스 전투 러너 (PHASE2-CORE-RULES-SPEC §1.1·§1.2·§5, PR1 범위)
##
## - Node/SceneTree/delta 를 모르는 순수 로직. 논리 단위는 50ms 정수 틱(20Hz), 시간은 tick:int 만 사용.
## - 같은 데이터·파티·편성·seed → 같은 events[] / 최종 상태(난수는 환경 예고 열 선택 1곳뿐, xorshift32).
## - PR1: 장비 스킬·기본 공격·보호막·회복, 적 기본/특수(예고), 환경(서리 기둥), 승패.
##   성향 반응 연쇄·배지·종족/성향 상극·고립·광란은 PR2 (사건 N/W/스킬 태그는 로그만 남긴다).
##
## 사용:
##   var r = Runner.new(data)                       # data = Phase2DataValidator.load_file().data
##   var s = r.setup(party_defs, "frost_01", 0, 1)  # {ok, errors}
##   var result = r.run_to_end()                    # "WIN" / "LOSS" / "TIMEOUT"
##   r.events / r.log_lines() / r.final_state() / r.get_result()
##
## 파티 정의(테스트용 직접 주입): {entity_id, class_id, k, slot, gear:{weapon_id, xp, options:{sword,bow,staff,shield}}}
##   (gear 가 없으면 최상위 weapon_id 로 xp0·옵션0 장비를 만든다)
##
## 이벤트 필드(§7.1): event_type, tick, action_order, actor_id, target_id, skill_id|null, raw_coeff_or_fixed,
##   damage, shield_loss, hp_loss, hp_after|null, reaction_tag|null, root_id|null, depth|null, outcome, payload
## action_order = 전투 내 처리된 행동 그룹(스킬/기본/특수/환경/예고) 일련번호. 행동 밖 이벤트(초기화·만료·결과)는 직전 값을 쓴다.

const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const Rng = preload("res://scripts/core/phase2_rng.gd")
const Validator = preload("res://scripts/core/phase2_data_validator.gd")

var data: Dictionary = {}
var rules                       # CoreRules
var max_ticks: int = 1200
var slot_defs: Dictionary = {}  # slot id -> {id,index,col,row}
var slot_by_index: Array = []
var enemy_defs: Dictionary = {}
var encounters: Dictionary = {}
var regions: Dictionary = {}
var envs: Dictionary = {}

# ── 전투 상태 ──
var tick: int = 0
var result: String = "CONTINUE"
var finished: bool = false
var party_n: int = 0
var seed_value: int = 1
var encounter: Dictionary = {}
var region: Dictionary = {}
var env_def: Dictionary = {}
var allies: Array = []          # 슬롯 index 오름차순
var enemies: Array = []         # 슬롯 index 오름차순
var events: Array = []
var action_order: int = 0
var next_root_id: int = 0
var pending_specials: Array = []
var pending_envs: Array = []
var env_rng                     # Rng
var _ready_to_run: bool = false


func _init(d: Dictionary) -> void:
	data = d
	rules = CoreRules.new(d)
	max_ticks = int(d["constants"]["max_ticks"])
	for s in d["slots"]:
		slot_defs[s["id"]] = s
	slot_by_index.resize(d["slots"].size())
	for s in d["slots"]:
		slot_by_index[int(s["index"])] = s
	for e in d["enemies"]:
		enemy_defs[e["id"]] = e
	for e in d["encounters"]:
		encounters[e["id"]] = e
	for r in d["regions"]:
		regions[r["id"]] = r
	for e in d["environments"]:
		envs[e["id"]] = e


# ───────────────────────── 전장 기하 §1.1 ─────────────────────────

## 같은 진영 Manhattan 거리 1 (대각선 금지).
func slot_adjacent(a: String, b: String) -> bool:
	var sa: Dictionary = slot_defs[a]
	var sb: Dictionary = slot_defs[b]
	return absi(int(sa["col"]) - int(sb["col"])) + absi(int(sa["row"]) - int(sb["row"])) == 1


## 전체 간선(슬롯 index 오름차순 쌍). 6칸에서 7개.
func slot_edges() -> Array:
	var out: Array = []
	for i in range(slot_by_index.size()):
		for j in range(i + 1, slot_by_index.size()):
			if slot_adjacent(slot_by_index[i]["id"], slot_by_index[j]["id"]):
				out.append([slot_by_index[i]["id"], slot_by_index[j]["id"]])
	return out


## 대상 선택(순수 함수). units 는 index 오름차순 배열이며 각 원소는 {index,row,row_kind,hp} 필요.
## FRONT: 살아 있는 F 우선, 없으면 B. BACK: 반대. 열 안에서는 공격자 행과의 |차| 최소, 동률은 index 오름차순.
## FRONT_ALL: 살아 있는 F 전원, 없으면 B 전원(index 순). 반환은 유닛 배열(단일 모드는 0~1개).
static func select_targets(attacker_row: int, mode: String, units: Array) -> Array:
	var front: Array = []
	var back: Array = []
	for u in units:
		if int(u["hp"]) <= 0:
			continue
		if u["row_kind"] == "F":
			front.append(u)
		else:
			back.append(u)
	var pool: Array
	if mode == "BACK":
		pool = back if not back.is_empty() else front
	else:
		pool = front if not front.is_empty() else back
	if mode == "FRONT_ALL":
		return pool
	var best = null
	var best_diff: int = 0
	for u in pool:
		var diff: int = absi(int(u["row"]) - attacker_row)
		if best == null or diff < best_diff or (diff == best_diff and int(u["index"]) < int(best["index"])):
			best = u
			best_diff = diff
	return [] if best == null else [best]


## LOW_HP_RATIO: 살아 있는 유닛 중 hp/max_hp 최소(분수 교차곱), 동률은 index 오름차순.
static func select_low_hp_ratio(units: Array):
	var best = null
	for u in units:
		if int(u["hp"]) <= 0:
			continue
		if best == null:
			best = u
			continue
		var lhs: int = int(u["hp"]) * int(best["max_hp"])
		var rhs: int = int(best["hp"]) * int(u["max_hp"])
		if lhs < rhs or (lhs == rhs and int(u["index"]) < int(best["index"])):
			best = u
	return best


# ───────────────────────── 편성 미리보기 (적 HP) ─────────────────────────

func preview_enemy_hp(encounter_id: String, n: int) -> Array:
	var enc: Dictionary = encounters[encounter_id]
	var reg: Dictionary = regions[enc["region_id"]]
	var out: Array = []
	for en in enc["enemies"]:
		out.append(rules.enemy_hp(int(en["hp_override"]), n, int(reg["hp_pct"])))
	return out


func preview_enemy_total(encounter_id: String, n: int) -> int:
	var t: int = 0
	for h in preview_enemy_hp(encounter_id, n):
		t += int(h)
	return t


# ───────────────────────── 준비 ─────────────────────────

func _err(errs: Array, code: String, path: String, id: String, msg: String) -> void:
	errs.append({"code": code, "path": path, "id": id, "message": msg})


## 파티·편성을 검사하고 전투 초기 상태(t=0)를 만든다. 반환 {ok, errors}.
## n=0 이면 파티 인원을 쓴다. n 이 주어지면 파티 인원과 같아야 한다(출전 인원 = 보유 인원).
func setup(party: Array, encounter_id: String, n: int = 0, seed_in: int = 1) -> Dictionary:
	var errs: Array = []
	_ready_to_run = false
	if not encounters.has(encounter_id):
		_err(errs, "DATA_MISSING_REF", "encounter_id", encounter_id, "전투 편성 없음")
		return {"ok": false, "errors": errs}
	var pn: int = party.size()
	if n == 0:
		n = pn
	if pn < 1 or pn > int(data["constants"]["max_party"]):
		_err(errs, "PREPARE_BAD_SLOTS", "party", "", "출전 인원은 1..%d (현재 %d)" % [int(data["constants"]["max_party"]), pn])
	if n < 1 or n > int(data["constants"]["max_party"]) or n != pn:
		_err(errs, "DATA_RANGE", "n", "", "출전 인원 n 은 1..6 이며 파티 인원과 같아야 함 (n=%d, 파티=%d)" % [n, pn])
	var used_slots: Dictionary = {}
	var used_ids: Dictionary = {}
	var built: Array = []
	for i in range(party.size()):
		var def = party[i]
		var p: String = "party[%d]" % i
		if typeof(def) != TYPE_DICTIONARY:
			_err(errs, "DATA_RANGE", p, "", "파티 항목이 객체가 아님")
			continue
		var id: String = str(def.get("entity_id", ""))
		if id == "":
			_err(errs, "DATA_RANGE", p + ".entity_id", "", "entity_id 필요")
		elif used_ids.has(id):
			_err(errs, "DATA_DUP_ID", p + ".entity_id", id, "entity_id 중복")
		used_ids[id] = true
		var cls: String = str(def.get("class_id", ""))
		if not rules.classes.has(cls):
			_err(errs, "DATA_BAD_ENUM", p + ".class_id", id, "알 수 없는 직업 '%s'" % cls)
		var slot_id: String = str(def.get("slot", ""))
		if not slot_defs.has(slot_id):
			_err(errs, "PREPARE_BAD_SLOTS", p + ".slot", id, "알 수 없는 슬롯 '%s'" % slot_id)
		elif used_slots.has(slot_id):
			_err(errs, "PREPARE_BAD_SLOTS", p + ".slot", id, "슬롯 중복 '%s'" % slot_id)
		used_slots[slot_id] = true
		var k = def.get("k", 0)
		if typeof(k) != TYPE_INT or k < 0 or k > int(data["training"]["max_k"]):
			_err(errs, "DATA_RANGE", p + ".k", id, "기량 k 는 0..%d 정수" % int(data["training"]["max_k"]))
			k = 0
		var gear: Dictionary = {}
		if def.has("gear") and typeof(def["gear"]) == TYPE_DICTIONARY:
			gear = def["gear"].duplicate(true)
		if not gear.has("weapon_id") and def.has("weapon_id"):
			gear["weapon_id"] = def["weapon_id"]
		elif def.has("weapon_id") and gear.has("weapon_id") and def["weapon_id"] != gear["weapon_id"]:
			_err(errs, "DATA_RANGE", p + ".weapon_id", id, "weapon_id 와 gear.weapon_id 가 다름")
		var wid: String = str(gear.get("weapon_id", ""))
		if not rules.weapons.has(wid):
			_err(errs, "DATA_BAD_ENUM", p + ".gear.weapon_id", id, "알 수 없는 장비 '%s'" % wid)
		var xp = gear.get("xp", 0)
		if typeof(xp) != TYPE_INT or xp < 0 or xp > int(data["equipment_progression"]["xp_cap"]):
			_err(errs, "DATA_RANGE", p + ".gear.xp", id, "xp 는 0..%d 정수" % int(data["equipment_progression"]["xp_cap"]))
			xp = 0
		var raw_opts = gear.get("options", {})
		var opts: Dictionary = {}
		for ok_ in rules.options.keys():
			var ov = raw_opts.get(ok_, 0) if typeof(raw_opts) == TYPE_DICTIONARY else 0
			if typeof(ov) != TYPE_INT or ov < 0 or ov > int(rules.options[ok_]["max_points"]):
				_err(errs, "DATA_RANGE", p + ".gear.options." + ok_, id, "옵션 점수는 0..%d 정수" % int(rules.options[ok_]["max_points"]))
				ov = 0
			opts[ok_] = ov
		gear = {"weapon_id": wid, "xp": xp, "options": opts}
		built.append({"id": id, "class_id": cls, "slot_id": slot_id, "k": k, "gear": gear})
	if not errs.is_empty():
		return {"ok": false, "errors": errs}

	# ── 상태 초기화 ──
	tick = 0
	result = "CONTINUE"
	finished = false
	events = []
	action_order = 0
	next_root_id = 0
	pending_specials = []
	pending_envs = []
	party_n = n
	seed_value = seed_in
	encounter = encounters[encounter_id]
	region = regions[encounter["region_id"]]
	env_def = envs[region["environment_id"]]
	env_rng = Rng.new(seed_in, int(data["rng"]["environment_salt"]))
	allies = []
	enemies = []
	for b in built:
		allies.append(_build_ally(b))
	allies.sort_custom(func(x, y): return int(x["index"]) < int(y["index"]))
	for en in encounter["enemies"]:
		enemies.append(_build_enemy(en))
	enemies.sort_custom(func(x, y): return int(x["index"]) < int(y["index"]))

	_emit("battle_start", {"payload": {"encounter_id": encounter_id, "n": n, "seed": seed_in,
		"enemy_hp_pct": int(rules.party_scale(n)["enemy_hp_pct"]), "enemy_damage_pct": int(rules.party_scale(n)["enemy_damage_pct"]),
		"region_hp_pct": int(region["hp_pct"]), "region_damage_pct": int(region["damage_pct"]), "environment_id": env_def["id"]}})
	for u in allies:
		_emit("unit_init", {"actor_id": u["id"], "hp_after": u["hp"], "payload": {"team": "ally", "slot": u["slot_id"],
			"class_id": u["class_id"], "weapon_id": u["weapon_id"], "k": u["k"], "g": u["g"], "max_hp": u["max_hp"],
			"atk_pct": u["atk_pct"], "skill_extra": u["skill_extra"], "row_out": u["row_out"], "incoming_pct": u["incoming_pct"],
			"basic_ticks": u["basic_ticks"], "skill_ticks": u["skill_ticks"], "skill_id": u["skill_id"], "a0": u["a0"]}})
	for u in enemies:
		_emit("unit_init", {"actor_id": u["id"], "hp_after": u["hp"], "payload": {"team": "enemy", "slot": u["slot_id"],
			"enemy_id": u["enemy_id"], "max_hp": u["max_hp"], "basic_ticks": u["basic_ticks"]}})
	_ready_to_run = true
	return {"ok": true, "errors": []}


func _build_ally(b: Dictionary) -> Dictionary:
	var cl: Dictionary = rules.classes[b["class_id"]]
	var slot: Dictionary = slot_defs[b["slot_id"]]
	var row_kind: String = String(b["slot_id"]).substr(0, 1)
	var gear: Dictionary = b["gear"]
	var terms: Dictionary = rules.gear_terms(gear)
	var rm: Dictionary = rules.row_mods(b["class_id"], row_kind, gear["weapon_id"])
	terms["row_in"] = rm["incoming_add"]
	terms["row_period"] = rm["period_add"]
	var sk: Dictionary = rules.skill_for(b["class_id"], gear["weapon_id"])
	var mhp: int = rules.max_hp(int(cl["hp"]), int(b["k"]), terms)
	var bt: int = rules.basic_ticks(int(cl["basic_ticks"]), terms)
	var st: int = rules.skill_ticks(int(sk["cd_ticks"]), terms)
	return {
		"id": b["id"], "team": "ally", "slot_id": b["slot_id"], "index": int(slot["index"]),
		"col": int(slot["col"]), "row": int(slot["row"]), "row_kind": row_kind,
		"class_id": b["class_id"], "weapon_id": gear["weapon_id"], "k": b["k"], "g": int(terms["g"]), "gear": gear,
		"terms": terms, "a0": int(cl["atk"]), "h0": int(cl["hp"]),
		"max_hp": mhp, "hp": mhp, "shield": 0, "shield_expires_at": 0,
		"react_atk": 0, "react_atk_expires_at": 0,
		"atk_pct": rules.atk_pct(int(b["k"]), terms), "skill_extra": rules.skill_extra(terms),
		"crowd_factor": rules.crowd_factor(false), "row_out": int(rm["out_pct"]), "incoming_pct": rules.incoming_pct(terms),
		"basic_ticks": bt, "skill_ticks": st, "basic_target": cl["basic_target"], "skill_id": sk["id"],
		"next_basic": bt, "next_skill": st, "next_react": 0,
	}


func _build_enemy(en: Dictionary) -> Dictionary:
	var proto: Dictionary = enemy_defs[en["enemy_id"]]
	var slot: Dictionary = slot_defs[en["slot_id"]]
	var hp: int = rules.enemy_hp(int(en["hp_override"]), party_n, int(region["hp_pct"]))
	var sp: Dictionary = proto["special"]
	return {
		"id": "e_%d_%d" % [int(encounter["e"]), int(slot["index"])], "team": "enemy", "slot_id": en["slot_id"],
		"index": int(slot["index"]), "col": int(slot["col"]), "row": int(slot["row"]), "row_kind": String(en["slot_id"]).substr(0, 1),
		"enemy_id": en["enemy_id"], "max_hp": hp, "hp": hp, "shield": 0, "shield_expires_at": 0,
		"incoming_pct": 100, "basic_damage": int(proto["basic_damage"]), "basic_ticks": int(proto["basic_ticks"]),
		"basic_target": proto["basic_target"], "next_basic": int(proto["basic_ticks"]),
		"special": sp, "special_next": int(sp["start_tick"]),
	}


# ───────────────────────── 이벤트 로그 ─────────────────────────

func _emit(type: String, f: Dictionary = {}) -> void:
	events.append({
		"event_type": type,
		"tick": tick,
		"action_order": action_order,
		"actor_id": f.get("actor_id", null),
		"target_id": f.get("target_id", null),
		"skill_id": f.get("skill_id", null),
		"raw_coeff_or_fixed": int(f.get("raw", 0)),
		"damage": int(f.get("damage", 0)),
		"shield_loss": int(f.get("shield_loss", 0)),
		"hp_loss": int(f.get("hp_loss", 0)),
		"hp_after": f.get("hp_after", null),
		"reaction_tag": f.get("reaction_tag", null),
		"root_id": f.get("root_id", null),
		"depth": f.get("depth", null),
		"outcome": String(f.get("outcome", "")),
		"payload": f.get("payload", {}),
	})


func _begin_action() -> void:
	action_order += 1


func log_lines() -> Array:
	var out: Array = []
	for e in events:
		out.append("t=%04d #%03d %s actor=%s target=%s skill=%s raw=%d dmg=%d shield_loss=%d hp_loss=%d hp_after=%s tag=%s root=%s depth=%s outcome=%s payload=%s" % [
			int(e["tick"]), int(e["action_order"]), e["event_type"], str(e["actor_id"]), str(e["target_id"]), str(e["skill_id"]),
			int(e["raw_coeff_or_fixed"]), int(e["damage"]), int(e["shield_loss"]), int(e["hp_loss"]), str(e["hp_after"]),
			str(e["reaction_tag"]), str(e["root_id"]), str(e["depth"]), e["outcome"], var_to_str(e["payload"]).replace("\n", " ")])
	return out


# ───────────────────────── 조회 ─────────────────────────

## 테스트 훅: 살아 있는 상태 딕셔너리 참조(수정 가능). 픽스처에서 HP 등을 맞출 때만 사용한다.
func get_unit(id: String) -> Dictionary:
	for u in allies:
		if u["id"] == id:
			return u
	for u in enemies:
		if u["id"] == id:
			return u
	return {}


func alive_allies() -> Array:
	return allies.filter(func(u): return int(u["hp"]) > 0)


func alive_enemies() -> Array:
	return enemies.filter(func(u): return int(u["hp"]) > 0)


func final_state() -> Array:
	var out: Array = []
	for u in allies + enemies:
		out.append({"id": u["id"], "team": u["team"], "slot": u["slot_id"], "hp": u["hp"], "max_hp": u["max_hp"],
			"shield": u["shield"], "shield_expires_at": u["shield_expires_at"], "next_basic": u["next_basic"],
			"next_skill": u.get("next_skill", 0), "next_react": u.get("next_react", 0), "special_next": u.get("special_next", 0)})
	return out


func get_result() -> Dictionary:
	var ahp: Array = []
	var ehp: Array = []
	for u in allies:
		ahp.append(int(u["hp"]))
	for u in enemies:
		ehp.append(int(u["hp"]))
	return {"result": result, "tick": tick, "ally_hp": ahp, "enemy_hp": ehp,
		"rng_count": env_rng.count if env_rng != null else 0, "roots": next_root_id}


## 부작용 없는 승패 판정. 양쪽 전멸 LOSS > 아군 전멸 LOSS > 적 전멸 WIN > CONTINUE.
func evaluate_result() -> String:
	var a: int = alive_allies().size()
	var e: int = alive_enemies().size()
	if a == 0:
		return "LOSS"
	if e == 0:
		return "WIN"
	return "CONTINUE"


func _check_end() -> bool:
	if finished:
		return true
	var r: String = evaluate_result()
	if r == "CONTINUE":
		return false
	_finish(r)
	return true


func _finish(r: String) -> void:
	result = r
	finished = true
	_emit("result", {"outcome": r, "payload": {"tick": tick}})


# ───────────────────────── 틱 루프 §1.2 ─────────────────────────

func run_to_end() -> String:
	while not finished:
		step_tick()
	return result


## 논리 틱 1개 처리. 이미 끝났으면 false. 순서: 만료 → 예고 → 환경/특수 타격 → 일반 행동 → 종료 검사.
func step_tick() -> bool:
	if finished or not _ready_to_run:
		return false
	tick += 1
	_phase_expire()
	_phase_telegraph()
	if _phase_hits():
		return true
	_phase_actions()
	if not finished and tick >= max_ticks:
		_finish("TIMEOUT")
	return true


# ① 만료 제거
func _phase_expire() -> void:
	for u in allies + enemies:
		if int(u["hp"]) <= 0:
			continue
		var gone: Array = rules.expire(u, tick)
		for g in gone:
			_emit(g + "_expire", {"actor_id": u["id"], "hp_after": u["hp"]})


# ② 환경 → 적 특수 예고
func _phase_telegraph() -> void:
	var warn: int = int(env_def["warn_ticks"])
	for h in env_def["hit_ticks"]:
		if tick == int(h) - warn:
			_telegraph_env(int(h))
			if finished:
				return
	for en in enemies:
		if int(en["hp"]) <= 0:
			continue
		var w: int = int(en["special"]["warn_ticks"])
		if tick == int(en["special_next"]) - w:
			_telegraph_enemy(en)
			if finished:
				return


func _emit_root(tag: String, origin: Dictionary, enemy_unit) -> void:
	var rid: int = next_root_id
	next_root_id += 1
	_emit("root", {"actor_id": origin["id"], "target_id": null if enemy_unit == null else enemy_unit["id"],
		"reaction_tag": tag, "root_id": rid, "depth": 0, "outcome": "logged",
		"payload": {"origin_slot": origin["slot_id"], "enemy_slot": null if enemy_unit == null else enemy_unit["slot_id"]}})


func _telegraph_env(hit_tick: int) -> void:
	_begin_action()
	var pick: int = env_rng.uniform(2)  # 0=F, 1=B
	var col_kind: String = "F" if pick == 0 else "B"
	var locked: Array = []
	for u in alive_allies():
		if u["row_kind"] == col_kind:
			locked.append(u["id"])
	pending_envs.append({"hit_tick": hit_tick, "col_kind": col_kind, "target_ids": locked})
	_emit("telegraph_env", {"outcome": "locked", "payload": {"hit_tick": hit_tick, "col": col_kind, "target_ids": locked, "rng_pick": pick}})
	if not locked.is_empty():
		_emit_root("W", get_unit(locked[0]), null)


func _telegraph_enemy(en: Dictionary) -> void:
	_begin_action()
	var sp: Dictionary = en["special"]
	var hit_tick: int = int(en["special_next"])
	en["special_next"] = hit_tick + int(sp["period_ticks"])
	var phase: int = 1
	var raw: int = int(sp["damage"])
	var mode: String = sp["target"]
	if int(sp["phase2_start_tick"]) > 0 and hit_tick >= int(sp["phase2_start_tick"]):
		phase = 2
		raw = int(sp["phase2_damage"])
		mode = sp["phase2_target"]
	var picked: Array = select_targets(int(en["row"]), mode, allies)
	var locked: Array = []
	for u in picked:
		locked.append(u["id"])
	pending_specials.append({"enemy_id": en["id"], "hit_tick": hit_tick, "target_ids": locked, "raw": raw, "phase": phase})
	_emit("telegraph_enemy", {"actor_id": en["id"], "raw": raw, "outcome": "locked",
		"payload": {"hit_tick": hit_tick, "phase": phase, "mode": mode, "target_ids": locked}})
	if locked.is_empty():
		return
	var origin: Dictionary = get_unit(locked[0])  # 위협 대상 중 index 최소
	_emit_root("N", origin, en)
	if int(en["hp"]) > 0 and int(origin["hp"]) > 0 and not finished:
		_emit_root("W", origin, en)


# ③ 환경 타격 → 예고된 적 특수 타격(index 오름차순). 종료되면 true.
func _phase_hits() -> bool:
	for pe in pending_envs.duplicate():
		if int(pe["hit_tick"]) != tick:
			continue
		pending_envs.erase(pe)
		_begin_action()
		_emit("environment_hit", {"raw": int(env_def["damage"]), "payload": {"col": pe["col_kind"], "target_ids": pe["target_ids"]}})
		for id in pe["target_ids"]:
			var t: Dictionary = get_unit(id)
			if int(t["hp"]) <= 0:
				continue
			var dmg: int = rules.fixed_damage(int(env_def["damage"]), int(t["incoming_pct"]))
			_apply_hit(null, t, dmg, int(env_def["damage"]), null, "environment")
		if _check_end():
			return true
	var due: Array = []
	for ps in pending_specials:
		if int(ps["hit_tick"]) == tick:
			due.append(ps)
	due.sort_custom(func(x, y): return int(get_unit(x["enemy_id"])["index"]) < int(get_unit(y["enemy_id"])["index"]))
	for ps in due:
		pending_specials.erase(ps)
		var en: Dictionary = get_unit(ps["enemy_id"])
		if int(en["hp"]) <= 0:
			_begin_action()
			_emit("special_cancel", {"actor_id": en["id"], "outcome": "attacker_ko", "payload": {"hit_tick": tick}})
			continue
		_begin_action()
		_emit("enemy_special_cast", {"actor_id": en["id"], "raw": int(ps["raw"]), "payload": {"phase": ps["phase"], "target_ids": ps["target_ids"]}})
		for id in ps["target_ids"]:
			var t: Dictionary = get_unit(id)
			if int(t["hp"]) <= 0:
				continue  # 예고 후 죽은 대상은 타격하지 않음(재표적 없음)
			var dmg: int = rules.enemy_hit_damage(int(ps["raw"]), party_n, int(region["damage_pct"]), int(t["incoming_pct"]))
			_apply_hit(en, t, dmg, int(ps["raw"]), null, "enemy_special")
		if _check_end():
			return true
	return false


# ④ 일반 행동: 홀수 tick 아군→적, 짝수 tick 적→아군
func _phase_actions() -> void:
	if tick % 2 == 1:
		_ally_actions()
		if not finished:
			_enemy_actions()
	else:
		_enemy_actions()
		if not finished:
			_ally_actions()


func _ally_actions() -> void:
	for u in allies:
		if finished:
			return
		if int(u["hp"]) > 0 and tick >= int(u["next_skill"]):
			_cast_skill(u)
			if finished:
				return
		if int(u["hp"]) > 0 and tick >= int(u["next_basic"]):
			_cast_basic(u)


func _enemy_actions() -> void:
	for en in enemies:
		if finished:
			return
		if int(en["hp"]) > 0 and tick >= int(en["next_basic"]):
			_cast_enemy_basic(en)


## 피해 1타를 적용하고 로그를 남긴다. 대상이 쓰러지면 true.
func _apply_hit(actor, target: Dictionary, dmg: int, raw: int, skill_id, cause: String) -> bool:
	var r: Dictionary = rules.apply_damage(target, dmg)
	_emit("damage", {"actor_id": null if actor == null else actor["id"], "target_id": target["id"], "skill_id": skill_id,
		"raw": raw, "damage": r["damage"], "shield_loss": r["shield_loss"], "hp_loss": r["hp_loss"], "hp_after": r["hp_after"],
		"outcome": cause})
	if int(target["hp"]) <= 0:
		_emit("ko", {"actor_id": null if actor == null else actor["id"], "target_id": target["id"], "hp_after": 0, "outcome": cause})
		return true
	return false


func _cast_skill(u: Dictionary) -> void:
	var sk: Dictionary = rules.skills[u["skill_id"]]
	_begin_action()
	u["next_skill"] = tick + int(u["skill_ticks"])
	var targets: Array = select_targets(int(u["row"]), sk["target"], enemies)
	var tids: Array = []
	for t in targets:
		tids.append(t["id"])
	_emit("skill_cast", {"actor_id": u["id"], "target_id": null if targets.is_empty() else targets[0]["id"], "skill_id": sk["id"],
		"raw": int(sk["damage_coeff"]), "payload": {"target_ids": tids, "hit_count": int(sk["hit_count"]),
			"heal_coeff": int(sk["heal_coeff"]), "shield_amount": int(sk["shield_amount"]), "output_tag": sk["output_tag"]}})
	# ① 타격(전 타격) — 타격별 판정, 대상 사망 시 남은 타격 폐기(재표적 없음)
	for t in targets:
		for h in range(int(sk["hit_count"])):
			if int(t["hp"]) <= 0:
				break
			var dmg: int = rules.hit_damage(int(u["a0"]), int(sk["damage_coeff"]), int(u["atk_pct"]), int(u["skill_extra"]), true,
				int(u["crowd_factor"]), int(u["row_out"]), int(t["incoming_pct"]))
			_apply_hit(u, t, dmg, int(sk["damage_coeff"]), sk["id"], "skill")
	# ② 회복 (LOW_HP_RATIO, 자신 포함)
	if int(sk["heal_coeff"]) > 0:
		var ht = select_low_hp_ratio(allies)
		if ht != null:
			var amount: int = rules.heal_amount(int(u["a0"]), int(sk["heal_coeff"]), int(u["k"]), u["terms"])
			var healed: int = mini(amount, int(ht["max_hp"]) - int(ht["hp"]))
			ht["hp"] = int(ht["hp"]) + healed
			_emit("heal", {"actor_id": u["id"], "target_id": ht["id"], "skill_id": sk["id"], "raw": int(sk["heal_coeff"]),
				"hp_after": ht["hp"], "outcome": "heal", "payload": {"amount": amount, "healed": healed}})
	# ③ 자신 보호막
	if int(sk["shield_amount"]) > 0:
		_grant_shield(u, int(sk["shield_amount"]), int(sk["shield_ticks"]), sk["id"])
	# ④ 생존 확인 → ⑤ 태그 발행(로그만, 반응은 PR2)
	if _check_end():
		return
	if int(u["hp"]) > 0:
		_emit_root(sk["output_tag"], u, null if targets.is_empty() else targets[0])
		events[events.size() - 1]["skill_id"] = sk["id"]


func _grant_shield(u: Dictionary, amount: int, duration: int, skill_id) -> void:
	var replaced: bool = rules.grant_shield(u, amount, duration, tick)
	_emit("shield" if replaced else "shield_kept", {"actor_id": u["id"], "target_id": u["id"], "skill_id": skill_id,
		"raw": amount, "hp_after": u["hp"], "outcome": "replaced" if replaced else "kept",
		"payload": {"remaining": u["shield"], "expires_at": u["shield_expires_at"]}})


func _cast_basic(u: Dictionary) -> void:
	_begin_action()
	u["next_basic"] = tick + int(u["basic_ticks"])
	var targets: Array = select_targets(int(u["row"]), u["basic_target"], enemies)
	var tids: Array = []
	for t in targets:
		tids.append(t["id"])
	_emit("basic_cast", {"actor_id": u["id"], "target_id": null if targets.is_empty() else targets[0]["id"], "raw": 100,
		"payload": {"target_ids": tids}})
	for t in targets:
		if int(t["hp"]) <= 0:
			continue
		var dmg: int = rules.hit_damage(int(u["a0"]), 100, int(u["atk_pct"]), int(u["skill_extra"]), false,
			int(u["crowd_factor"]), int(u["row_out"]), int(t["incoming_pct"]))
		_apply_hit(u, t, dmg, 100, null, "basic")
	_check_end()


func _cast_enemy_basic(en: Dictionary) -> void:
	_begin_action()
	en["next_basic"] = tick + int(en["basic_ticks"])
	var targets: Array = select_targets(int(en["row"]), en["basic_target"], allies)
	var tids: Array = []
	for t in targets:
		tids.append(t["id"])
	_emit("enemy_basic_cast", {"actor_id": en["id"], "target_id": null if targets.is_empty() else targets[0]["id"],
		"raw": int(en["basic_damage"]), "payload": {"target_ids": tids}})
	for t in targets:
		if int(t["hp"]) <= 0:
			continue
		var dmg: int = rules.enemy_hit_damage(int(en["basic_damage"]), party_n, int(region["damage_pct"]), int(t["incoming_pct"]))
		_apply_hit(en, t, dmg, int(en["basic_damage"]), null, "enemy_basic")
	_check_end()
