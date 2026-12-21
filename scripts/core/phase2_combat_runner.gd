extends RefCounted
## Phase 2 헤드리스 전투 러너 (PHASE2-CORE-RULES-SPEC §1.1·§1.2·§5, PR1 범위)
##
## - Node/SceneTree/delta 를 모르는 순수 로직. 논리 단위는 50ms 정수 틱(20Hz), 시간은 tick:int 만 사용.
## - 같은 데이터·파티·편성·seed → 같은 events[] / 최종 상태(난수는 환경 예고 열 선택 1곳뿐, xorshift32).
## - PR1: 장비 스킬·기본 공격·보호막·회복, 적 기본/특수(예고), 환경(서리 기둥), 승패.
##   성향 반응 연쇄·배지·종족/성향 상극·고립·광란은 PR2: 파티 정의에 race_id/personality_id 가 있을 때만 켜진다.
##   둘 다 없는 파티(PR1 방식)는 완전 중립 — 배지·상극·반응 없이 PR1 과 결과가 100% 같다(사건 태그는 로그만).
##
## 사용:
##   var r = Runner.new(data)                       # data = Phase2DataValidator.load_file().data
##   var s = r.setup(party_defs, "frost_01", 0, 1)  # {ok, errors}
##   var result = r.run_to_end()                    # "WIN" / "LOSS" / "TIMEOUT"
##   r.events / r.log_lines() / r.final_state() / r.get_result()
##
## 파티 정의(테스트용 직접 주입): {entity_id, race_id?, class_id, personality_id?, k, slot, gear:{weapon_id, xp, options:{sword,bow,staff,shield}}}
##   race_id/personality_id 는 선택. 있는데 모르는 ID(또는 비활성 성향)면 setup 이 DATA_BAD_ENUM 으로 거부한다.
##   (gear 가 없으면 최상위 weapon_id 로 xp0·옵션0 장비를 만든다)
##
## 이벤트 필드(§7.1): event_type, tick, action_order, actor_id, target_id, skill_id|null, raw_coeff_or_fixed,
##   damage, shield_loss, hp_loss, hp_after|null, reaction_tag|null, root_id|null, depth|null, outcome, payload
## action_order = 전투 내 처리된 행동 그룹(스킬/기본/특수/환경/예고) 일련번호. 행동 밖 이벤트(초기화·만료·결과)는 직전 값을 쓴다.

const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const Rng = preload("res://scripts/core/phase2_rng.gd")
const Validator = preload("res://scripts/core/phase2_data_validator.gd")
const Synergy = preload("res://scripts/core/phase2_synergy.gd")

var data: Dictionary = {}
var rules                       # CoreRules
var syn                         # Synergy (조합 규칙: 배지·상극·고립·반응 후보)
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
# ── PR2: 조합 스냅샷(전투 시작 시 고정) ──
var has_personality: bool = false    # 성향이 하나라도 있으면 반응 연쇄·동적 상태를 켠다
var start_snapshot: Dictionary = {}  # Synergy.compute_party 결과(배지·간선·유닛 스탯) — 미리보기와 같은 값
var active_badges: Array = []
var edge_info: Array = []
var blocked_edges: Dictionary = {}   # "slotA|slotB" -> true (연쇄 차단 간선)
var _status_sig: Dictionary = {}     # unit id -> 마지막으로 알린 상태 서명
# ── PR8-a: 공통 전투 이벤트 버스·소질·마력 표식 ──
var hook_log: Array = []         # 버스 발행 기록 [{hook, tick, action_order, actor_id, target_id, payload}] (발생 순서)
var _bus: Dictionary = {}        # hook -> Array of listener {owner_id, talent_id}
var _pr8: bool = false           # 소질(talent_id)을 가진 아군이 한 명이라도 있으면 PR8 규칙(버스·상한)을 켠다
var floor_level: int = 0         # PR8-b: 보스 후 추가층 레벨(0=기본, n=추가층 n번째). 보스 HP·공격력 누적 강화.
# ── PR9-a: 2라운드 교대 결전 (PR8 단위 파티에서만 켜진다 — legacy 단위 파티는 기존 틱 엔진 그대로) ──
var pr9: Dictionary = {}         # 데이터 pr9 규칙(라운드 주기·페이즈 오프셋·보호 %·충전 배율·소질 연결)
var _pr9: bool = false           # 2라운드 교대 엔진 사용 여부
var round_cycle: int = 1         # 현재 사이클(1R→2R 한 바퀴) 번호
var round_no: int = 1            # 지금 진행 중인 라운드(1 또는 2)
var awaiting_swap: bool = false  # 1라운드 종료 후 1회 자리 맞바꾸기 결정 대기(대기 중에는 틱이 흐르지 않는다)
var swap_enabled: bool = true    # 자리 교체 기회 ON/OFF 옵션
var swap_used: bool = false      # 이번 전투에서 자리 교체를 썼는지(전투당 1회)
var swap_prompt_done: bool = false   # 1R 자리 교체 기회가 이미 지나갔는지(반복 사이클에서 다시 뜨지 않음)
var pending_chains: Array = []   # R2 피격·연쇄 처리 페이즈로 미뤄 둔 성향 연쇄 root
var _defer_chains: bool = false  # true 면 _emit_root 의 연쇄를 지금 바로 돌리지 않고 pending_chains 에 쌓는다
var _pr9_tag: Dictionary = {}    # 현재 행동의 라운드/페이즈/후속/폭발 표시(이벤트 payload 에 병합)
var _sim_depth: int = 0          # 동시 처리 배치 중에는 종료 판정을 미룬다(같은 타이밍 양측 공격 보장)
var _pr9_counter_attacker: Dictionary = {}   # 강인한 체질 보호막 반격 대상(피해 직전 기록)


func _init(d: Dictionary) -> void:
	data = d
	rules = CoreRules.new(d)
	syn = Synergy.new(d, rules)
	max_ticks = int(d["constants"]["max_ticks"])
	pr9 = d.get("pr9", {})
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


## PR8-a 기본 공격 대상 선택: 우선 줄(F/B)이 없으면 생존한 다른 줄, 동일 우선순위에서는 슬롯 index 순.
## (구 select_targets 의 |행 차| 최소 규칙은 legacy 단위 전용으로 그대로 둔다.)
static func select_targets_pr8(_attacker_row: int, mode: String, units: Array) -> Array:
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
	for u in pool:
		if best == null or int(u["index"]) < int(best["index"]):
			best = u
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
## meta: 영구 강화 랭크 {meta_hp, meta_atk}(선택, 기본 0).
func setup(party: Array, encounter_id: String, n: int = 0, seed_in: int = 1, meta: Dictionary = {}) -> Dictionary:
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
		var race_id: String = ""
		var pers_id: String = ""
		for key in ["race_id", "personality_id"]:
			if def.has(key) and typeof(def[key]) != TYPE_STRING:
				_err(errs, "DATA_BAD_ENUM", p + "." + key, id, "%s 는 문자열이어야 함" % key)
		race_id = str(def.get("race_id", ""))
		pers_id = str(def.get("personality_id", ""))
		syn.check_ids(race_id, pers_id, p, id, errs)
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
		# PR8-a: 소질 단위(talent_id 있음) — 종족 없음 · 역할 id 가 무기에서 파생된 값과 같아야 함 · 장신구 칸은 구조만
		var talent_id: String = ""
		if def.has("talent_id"):
			if typeof(def["talent_id"]) != TYPE_STRING:
				_err(errs, "DATA_BAD_ENUM", p + ".talent_id", id, "talent_id 는 문자열이어야 함")
			else:
				talent_id = str(def["talent_id"])
		var acc_id: String = ""
		if def.has("accessory_id"):
			if typeof(def["accessory_id"]) != TYPE_STRING:
				_err(errs, "DATA_BAD_ENUM", p + ".accessory_id", id, "accessory_id 는 문자열이어야 함")
			else:
				acc_id = str(def["accessory_id"])
		if talent_id != "":
			if not rules.talents.has(talent_id):
				_err(errs, "DATA_BAD_ENUM", p + ".talent_id", id, "알 수 없는 소질 '%s'" % talent_id)
			if race_id != "":
				_err(errs, "DATA_BAD_ENUM", p + ".race_id", id, "PR8 단위에는 종족이 없음")
			if not rules.is_role_id(cls) or rules.role_id_for_weapon(wid) != cls:
				_err(errs, "DATA_BAD_ENUM", p + ".class_id", id, "PR8 역할 '%s' 은 무기 '%s' 의 기본 역할이 아님" % [cls, wid])
			if acc_id != "" and not _has_accessory(acc_id):
				_err(errs, "DATA_BAD_ENUM", p + ".accessory_id", id, "알 수 없는 장신구 '%s'" % acc_id)
		var unlocked: Array = []
		if def.has("unlocked_classes"):
			if typeof(def["unlocked_classes"]) != TYPE_ARRAY:
				_err(errs, "DATA_BAD_ENUM", p + ".unlocked_classes", id, "해금 전직 목록은 배열이어야 함")
			elif talent_id != "":
				for cid in def["unlocked_classes"]:
					var cid_s: String = str(cid)
					var fcd: Dictionary = rules.first_class_of(cid_s)
					if fcd.is_empty() or str(fcd["talent_id"]) != talent_id:
						_err(errs, "DATA_BAD_ENUM", p + ".unlocked_classes", id, "알 수 없거나 소질이 맞지 않는 전직 '%s'" % cid_s)
					elif not unlocked.has(cid_s):
						unlocked.append(cid_s)
		built.append({"id": id, "race_id": race_id, "class_id": cls, "personality_id": pers_id, "slot_id": slot_id, "k": k, "gear": gear,
			"talent_id": talent_id, "accessory_id": acc_id, "unlocked_classes": unlocked})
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
	hook_log = []
	_bus = {}
	_pr8 = false
	party_n = n
	seed_value = seed_in
	floor_level = maxi(int(meta.get("floor_level", 0)), 0)
	encounter = encounters[encounter_id]
	region = regions[encounter["region_id"]]
	env_def = envs[region["environment_id"]]
	env_rng = Rng.new(seed_in, int(data["rng"]["environment_salt"]))
	allies = []
	enemies = []
	_status_sig = {}
	start_snapshot = syn.compute_party(built, meta)
	active_badges = start_snapshot["badges"]
	edge_info = start_snapshot["edges"]
	blocked_edges = syn.blocked_map(edge_info)
	has_personality = false
	for b in built:
		if b["personality_id"] != "":
			has_personality = true
		if b["talent_id"] != "":
			_pr8 = true
	for snap in start_snapshot["units"]:
		allies.append(_build_ally(snap))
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
			"basic_ticks": u["basic_ticks"], "skill_ticks": u["skill_ticks"], "skill_id": u["skill_id"], "a0": u["a0"]}.merged(_init_extra(u))})
	for u in enemies:
		_emit("unit_init", {"actor_id": u["id"], "hp_after": u["hp"], "payload": {"team": "enemy", "slot": u["slot_id"],
			"enemy_id": u["enemy_id"], "max_hp": u["max_hp"], "basic_ticks": u["basic_ticks"]}})
	# ── PR9-a 상태 초기화 (PR8 단위 파티일 때만 2라운드 교대 엔진) ──
	_pr9 = _pr8 and not pr9.is_empty()
	round_cycle = 1
	round_no = 1
	awaiting_swap = false
	swap_used = false
	swap_prompt_done = false
	pending_chains = []
	_defer_chains = false
	_pr9_tag = {}
	_sim_depth = 0
	_pr9_counter_attacker = {}
	swap_enabled = bool(meta.get("swap_once", bool(pr9.get("swap_once_default", true)))) if _pr9 else false
	if _pr9:
		for en in enemies:
			en["next_basic"] = 0   # PR9-a: 첫 교환 페이즈부터 적이 자기 주기를 채울 수 있게
		_pr9_apply_protect_silent()   # 첫 보호 페이즈 전에도 정보 카드의 보호 효과가 실제와 같도록
	if _pr8:
		_register_bus_listeners()
		_apply_start_shields()
	if has_personality or not active_badges.is_empty():
		_emit_synergy_start()
	_ready_to_run = true
	return {"ok": true, "errors": []}


func _has_accessory(acc_id: String) -> bool:
	for a in data.get("pr8", {}).get("accessories", []):
		if typeof(a) == TYPE_DICTIONARY and str(a.get("id", "")) == acc_id:
			return true
	return false


## 이 유닛의 현재 활성 1차 전직 id(장착 무기의 해금 전직). 없으면 "".
func active_first_class(u: Dictionary) -> String:
	if str(u.get("talent_id", "")) == "":
		return ""
	return rules.active_first_class_id(u.get("unlocked_classes", []), str(u.get("weapon_id", "")))


## 조합 스냅샷(Synergy.compute_party)의 유닛 스탯에 전투 런타임 필드를 얹는다. 스탯은 미리보기와 같은 값이다.
func _build_ally(snap: Dictionary) -> Dictionary:
	var u: Dictionary = snap.duplicate()
	u["team"] = "ally"
	u["shield"] = 0
	u["shield_expires_at"] = 0
	u["react_atk"] = 0
	u["react_atk_expires_at"] = 0
	u["next_basic"] = int(snap["basic_ticks"])
	u["next_skill"] = int(snap["skill_ticks"])
	u["next_react"] = 0
	u["rage_until"] = 0
	# PR8-a 런타임 상태
	u["hit_streak"] = 0        # 기본 공격 적중 횟수(소질 2회 적중 판정용)
	u["tough_used"] = false    # 강인한 체형 1회 보호막 사용 여부
	u["acc_used"] = false      # PR8-b: 장신구 전투당 1회 소모 여부
	u["first_class"] = active_first_class(snap)   # PR8-b: 활성 1차 전직 id(없으면 "")
	u["charged"] = false       # PR9-a: 1R 지팡이 마력 충전 상태(2R 폭발까지 유지)
	u["protect_pct"] = 0        # PR9-a: 방패 후열 보호로 받는 피해 감소 %(중첩 없음)
	return u


## PR2 에서 늘어난 unit_init 페이로드(성향 파티일 때만). 중립 파티는 PR1 과 동일.
func _init_extra(u: Dictionary) -> Dictionary:
	if u["race_id"] == "" and u["personality_id"] == "":
		if str(u.get("talent_id", "")) == "":
			return {}
	var out: Dictionary = {"race_id": u["race_id"], "personality_id": u["personality_id"], "collision_atk": u["collision_atk"],
		"collision_period": u["collision_period"], "crowd_factor": u["crowd_factor"], "isolated": u["isolated"],
		"frenzy": u["frenzy"], "display_attack": u["display_attack"], "alive_neighbors": u["alive_neighbors"],
		"recruit_candidate_add": u["recruit_candidate_add"]}
	if str(u.get("talent_id", "")) != "":
		out["talent_id"] = u["talent_id"]
		out["accessory_id"] = str(u.get("accessory_id", ""))
		out["unlocked_classes"] = u.get("unlocked_classes", [])
		out["first_class"] = str(u.get("first_class", ""))
	return out


func _build_enemy(en: Dictionary) -> Dictionary:
	var proto: Dictionary = enemy_defs[en["enemy_id"]]
	var slot: Dictionary = slot_defs[en["slot_id"]]
	var hp: int = rules.enemy_hp(int(en["hp_override"]), party_n, int(region["hp_pct"]))
	var floor_dmg_pct: int = 0
	if floor_level > 0:
		# PR8-b: 한 층 더 보스 강화 — 기존 보스 기준 HP +hp_pct_add% · 공격력 +atk_pct_add% 누적(층수 곱)
		var ef: Dictionary = data.get("pr8", {}).get("extra_floor", {})
		hp = CoreRules.fdiv(hp * (100 + int(ef.get("hp_pct_add", 0)) * floor_level), 100)
		floor_dmg_pct = int(ef.get("atk_pct_add", 0)) * floor_level
	var sp: Dictionary = proto["special"]
	return {
		"id": "e_%d_%d" % [int(encounter["e"]), int(slot["index"])], "team": "enemy", "slot_id": en["slot_id"],
		"index": int(slot["index"]), "col": int(slot["col"]), "row": int(slot["row"]), "row_kind": String(en["slot_id"]).substr(0, 1),
		"enemy_id": en["enemy_id"], "max_hp": hp, "hp": hp, "shield": 0, "shield_expires_at": 0,
		"incoming_pct": 100, "basic_damage": int(proto["basic_damage"]), "basic_ticks": int(proto["basic_ticks"]),
		"basic_target": proto["basic_target"], "next_basic": int(proto["basic_ticks"]),
		"special": sp, "special_next": int(sp["start_tick"]), "mana_mark": false, "talent_id": "", "accessory_id": "",
		"floor_dmg_pct": floor_dmg_pct,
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
	if _sim_depth > 0:
		return false   # PR9-a 동시 처리 배치 중: 모든 타격이 반영된 뒤에 판정한다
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
		if awaiting_swap:
			choose_swap_keep()   # 헤드리스 편의: 1R 자리 교체는 기본값 [그대로 진행]
			continue
		step_tick()
	return result


## 논리 틱 1개 처리. 이미 끝났으면 false. 순서: 만료 → 예고 → 환경/특수 타격 → 일반 행동 → 종료 검사.
func step_tick() -> bool:
	if finished or not _ready_to_run:
		return false
	if _pr9:
		return _step_tick_pr9()
	tick += 1
	_phase_expire()
	_refresh_all()
	if _phase_escape():
		return true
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
		if int(u.get("rage_until", 0)) > 0 and tick >= int(u["rage_until"]):
			u["rage_until"] = 0
			_emit("rage_end", {"actor_id": u["id"], "hp_after": u["hp"], "payload": {"slot": u["slot_id"]}})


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


func _emit_root(tag: String, origin: Dictionary, enemy_unit, skill_id = null) -> void:
	var rid: int = next_root_id
	next_root_id += 1
	# 크라우디드 소시오패스가 발행한 사건은 폐기(반응 자격 없음, 스펙 §2.3-1). 중립 파티는 해당 없음.
	var discarded: bool = has_personality and bool(origin.get("crowded", false))
	_emit("root", {"actor_id": origin["id"], "target_id": null if enemy_unit == null else enemy_unit["id"],
		"skill_id": skill_id, "reaction_tag": tag, "root_id": rid, "depth": 0, "outcome": "discarded" if discarded else "logged",
		"payload": {"origin_slot": origin["slot_id"], "enemy_slot": null if enemy_unit == null else enemy_unit["slot_id"]}})
	if has_personality and not discarded:
		if _defer_chains:
			# PR9-a: 2라운드 폭발의 연쇄는 R2 `피격·회복·보호막·연쇄 처리` 페이즈에서 돌린다
			pending_chains.append({"rid": rid, "tag": tag, "origin_id": origin["id"],
				"enemy_id": null if enemy_unit == null else enemy_unit["id"], "skill_id": skill_id})
		else:
			_run_chain(rid, tag, origin, enemy_unit)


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
			var dmg: int = rules.enemy_hit_damage(int(ps["raw"]), party_n, int(region["damage_pct"]), int(t["incoming_pct"]), int(en.get("floor_dmg_pct", 0)))
			if t.get("personality_id", "") == "cautious":
				# 침착함: 적 특수(예고 후 타격) 피해 50% 경감. 기본 공격·환경은 해당 없음.
				var cut: int = CoreRules.fdiv(dmg * (100 - int(data["personality_balance"]["cautious_special_reduction_pct"])), 100)
				_emit("cautious_guard", {"actor_id": t["id"], "target_id": en["id"], "raw": dmg, "damage": cut, "hp_after": t["hp"],
					"payload": {"before": dmg, "after": cut, "text": str(data["ui_text"]["cautious_guard"]), "slot": t["slot_id"]}})
				dmg = cut
			var pr_s: int = int(t.get("protect_pct", 0))
			dmg = _pr9_mitigate(t, dmg)
			_apply_hit(en, t, dmg, int(ps["raw"]), null, "enemy_special", {"payload": {"protect_pct": pr_s}} if pr_s > 0 else {})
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


## 피해 1타를 적용하고 로그를 남긴다. 반환 {down, damage, shield_loss, hp_loss, hp_after, shield_broken}.
## PR8-a(_pr8)이면 피해 결과 순서대로 공통 이벤트 버스를 발행한다:
##   on_damage_taken(HP 피해) → on_shield_broken(보호막 0) → on_kill(사망) → on_attack_hit(기본·스킬 적중)
##   → (추가 피해cause="bonus_damage" 이면) on_bonus_damage. bonus_damage 는 기본 공격 판정이 아니므로 on_attack_hit 을 내지 않는다.
func _apply_hit(actor, target: Dictionary, dmg: int, raw: int, skill_id, cause: String, extra: Dictionary = {}) -> Dictionary:
	var shield_before: int = int(target.get("shield", 0))
	var r: Dictionary = rules.apply_damage(target, dmg)
	var actor_id = null if actor == null else actor["id"]
	var payload: Dictionary = {}
	if extra.has("payload") and typeof(extra["payload"]) == TYPE_DICTIONARY:
		payload = extra["payload"].duplicate(true)
	if extra.has("source"):
		payload["source"] = str(extra["source"])
	_emit("damage", {"actor_id": actor_id, "target_id": target["id"], "skill_id": skill_id,
		"raw": raw, "damage": r["damage"], "shield_loss": r["shield_loss"], "hp_loss": r["hp_loss"], "hp_after": r["hp_after"],
		"outcome": cause, "payload": payload})
	var down: bool = int(target["hp"]) <= 0
	if down:
		_emit("ko", {"actor_id": actor_id, "target_id": target["id"], "hp_after": 0, "outcome": cause})
	if has_personality and target["team"] == "ally":
		_after_ally_hit(target, int(r["hp_loss"]), down)
	var shield_broken: bool = shield_before > 0 and int(target["shield"]) == 0
	if _pr8:
		if int(r["hp_loss"]) > 0:
			if _pr9 and actor != null and str(actor.get("team", "")) == "enemy" and str(target.get("talent_id", "")) == "tough_body":
				_pr9_counter_attacker[target["id"]] = actor_id
			_bus_emit("on_damage_taken", target["id"], actor_id, {"hp_loss": int(r["hp_loss"]), "damage": int(r["damage"]),
				"shield_loss": int(r["shield_loss"]), "cause": cause, "skill_id": skill_id})
		if shield_broken:
			_bus_emit("on_shield_broken", target["id"], actor_id, {"shield_before": shield_before, "cause": cause})
		if down:
			_bus_emit("on_kill", actor_id, target["id"], {"cause": cause})
		if cause == "basic" or cause == "skill" or cause == "enemy_basic" or cause == "enemy_special":
			_bus_emit("on_attack_hit", actor_id, target["id"], {"is_basic": cause == "basic", "damage": int(r["damage"]),
				"hp_loss": int(r["hp_loss"]), "shield_loss": int(r["shield_loss"]), "down": down, "cause": cause})
		elif cause == "bonus_damage":
			_bus_emit("on_bonus_damage", actor_id, target["id"], {"amount": int(r["damage"]), "hp_loss": int(r["hp_loss"]),
				"shield_loss": int(r["shield_loss"]), "down": down, "source": str(extra.get("source", ""))})
	return {"down": down, "damage": int(r["damage"]), "shield_loss": int(r["shield_loss"]), "hp_loss": int(r["hp_loss"]),
		"hp_after": int(r["hp_after"]), "shield_broken": shield_broken}


func _cast_skill(u: Dictionary, burst: bool = false) -> void:
	var sk: Dictionary = rules.skills[u["skill_id"]]
	_begin_action()
	u["next_skill"] = tick + int(u["skill_ticks"])
	if _pr9:
		u["next_basic"] = tick + int(u["basic_ticks"])
	var targets: Array = select_targets_pr8(int(u["row"]), sk["target"], enemies) if _is_pr8_unit(u) else select_targets(int(u["row"]), sk["target"], enemies)
	var tids: Array = []
	for t in targets:
		tids.append(t["id"])
	var sk_pl: Dictionary = {"target_ids": tids, "hit_count": int(sk["hit_count"]),
		"heal_coeff": int(sk["heal_coeff"]), "shield_amount": int(sk["shield_amount"]), "output_tag": sk["output_tag"]}
	if _pr9:
		sk_pl.merge(_pr9_tag)
		if burst:
			sk_pl["burst"] = true
	_emit("skill_cast", {"actor_id": u["id"], "target_id": null if targets.is_empty() else targets[0]["id"], "skill_id": sk["id"],
		"raw": int(sk["damage_coeff"]), "payload": sk_pl})
	# ① 타격(전 타격) — 타격별 판정, 대상 사망 시 남은 타격 폐기(재표적 없음)
	for t in targets:
		for h in range(int(sk["hit_count"])):
			if int(t["hp"]) <= 0:
				break
			var dmg: int = rules.hit_damage(int(u["a0"]), int(sk["damage_coeff"]), int(u["atk_pct"]), int(u["skill_extra"]), true,
				int(u["crowd_factor"]), int(u["row_out"]), int(t["incoming_pct"]))
			var hit_extra: Dictionary = {}
			if _pr9 and burst:
				# PR9-a 지팡이 충전 폭발: 마력 표식을 소모해 +mark_bonus_pct% (첫 타격만)
				if h == 0 and bool(t.get("mana_mark", false)) and bool(pr9.get("talent_links", {}).get("mana_affinity", {}).get("burst_consumes_mark", true)):
					var mark_pct: int = int(rules.pr8.get("mark_bonus_pct", 25))
					var boosted: int = CoreRules.fdiv(dmg * (100 + mark_pct), 100)
					t["mana_mark"] = false
					t["mana_mark_by"] = ""
					_emit("mark_consumed", {"actor_id": u["id"], "target_id": t["id"], "raw": mark_pct,
						"payload": {"bonus_pct": mark_pct, "base_damage": dmg, "damage": boosted, "burst": true}})
					dmg = boosted
				hit_extra = {"payload": {"burst": true}}
			_apply_hit(u, t, dmg, int(sk["damage_coeff"]), sk["id"], "skill", hit_extra)
	# ② 회복 (LOW_HP_RATIO, 자신 포함)
	if int(sk["heal_coeff"]) > 0:
		var ht = select_low_hp_ratio(allies)
		if ht != null:
			var amount: int = rules.heal_amount(int(u["a0"]), int(sk["heal_coeff"]), int(u["k"]), u["terms"])
			var healed: int = mini(amount, int(ht["max_hp"]) - int(ht["hp"]))
			ht["hp"] = int(ht["hp"]) + healed
			_emit("heal", {"actor_id": u["id"], "target_id": ht["id"], "skill_id": sk["id"], "raw": int(sk["heal_coeff"]),
				"hp_after": ht["hp"], "outcome": "heal", "payload": {"amount": amount, "healed": healed}})
			if _pr8 and healed > 0:
				_bus_emit("on_heal", u["id"], ht["id"], {"amount": amount, "healed": healed, "cause": "skill"})
			_refresh_all()
	# ③ 자신 보호막
	if int(sk["shield_amount"]) > 0:
		_grant_shield(u, int(sk["shield_amount"]), int(sk["shield_ticks"]), sk["id"])
	# ④ 생존 확인 → ⑤ 태그 발행(성향 파티는 같은 root 에서 반응 연쇄까지 즉시 처리)
	if _check_end():
		return
	if int(u["hp"]) > 0:
		_emit_root(sk["output_tag"], u, null if targets.is_empty() else targets[0], sk["id"])


## 보호막 부여. PR8 단위(소질 보유)는 최대 HP 20% 상한(rules.shield_cap)이 붙고, 실제 증가분이 있을 때만 on_shield_gained 발동.
func _grant_shield(u: Dictionary, amount: int, duration: int, skill_id, cause: String = "skill") -> Dictionary:
	var cap: int = rules.shield_cap(int(u["max_hp"])) if _is_pr8_unit(u) else 0
	var before: int = int(u.get("shield", 0))
	var replaced: bool = rules.grant_shield(u, amount, duration, tick, cap)
	var gained: int = maxi(int(u["shield"]) - before, 0)
	_emit("shield" if replaced else "shield_kept", {"actor_id": u["id"], "target_id": u["id"], "skill_id": skill_id,
		"raw": amount, "hp_after": u["hp"], "outcome": "replaced" if replaced else "kept",
		"payload": {"remaining": u["shield"], "expires_at": u["shield_expires_at"], "gained": gained, "cap": cap}})
	if _pr8 and gained > 0:
		_bus_emit("on_shield_gained", u["id"], u["id"], {"amount": gained, "before": before, "after": int(u["shield"]), "cause": cause})
	return {"replaced": replaced, "gained": gained, "shield": int(u["shield"])}


func _cast_basic(u: Dictionary, burst: bool = false) -> void:
	_begin_action()
	u["next_basic"] = tick + int(u["basic_ticks"])
	if _pr9:
		u["next_skill"] = int(u["next_skill"])   # 기본 공격은 스킬 쿨다운을 건드리지 않는다
	var coeff: int = int(pr9.get("staff_charge_mult_pct", 200)) if (burst and _pr9) else 100
	var targets: Array = select_targets_pr8(int(u["row"]), u["basic_target"], enemies) if _is_pr8_unit(u) else select_targets(int(u["row"]), u["basic_target"], enemies)
	var tids: Array = []
	for t in targets:
		tids.append(t["id"])
	var pl: Dictionary = {"target_ids": tids}
	if _pr9:
		pl.merge(_pr9_tag)
		if burst:
			pl["burst"] = true
	_emit("basic_cast", {"actor_id": u["id"], "target_id": null if targets.is_empty() else targets[0]["id"], "raw": coeff,
		"payload": pl})
	for t in targets:
		if int(t["hp"]) <= 0:
			continue
		var dmg: int = rules.hit_damage(int(u["a0"]), coeff, int(u["atk_pct"]), int(u["skill_extra"]), false,
			int(u["crowd_factor"]), int(u["row_out"]), int(t["incoming_pct"]))
		if _pr8 and bool(t.get("mana_mark", false)):
			# 마력 표식: 이번 기본 공격 피해 25% 증가 후 소멸(중첩 불가).
			var mark_pct: int = int(rules.pr8.get("mark_bonus_pct", 25))
			var boosted: int = CoreRules.fdiv(dmg * (100 + mark_pct), 100)
			t["mana_mark"] = false
			t["mana_mark_by"] = ""
			_emit("mark_consumed", {"actor_id": u["id"], "target_id": t["id"], "raw": mark_pct,
				"payload": {"bonus_pct": mark_pct, "base_damage": dmg, "damage": boosted, "burst": burst}})
			dmg = boosted
		_apply_hit(u, t, dmg, coeff, null, "basic", {"payload": {"burst": true}} if (burst and _pr9) else {})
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
		var dmg: int = rules.enemy_hit_damage(int(en["basic_damage"]), party_n, int(region["damage_pct"]), int(t["incoming_pct"]), int(en.get("floor_dmg_pct", 0)))
		var pr: int = int(t.get("protect_pct", 0))
		dmg = _pr9_mitigate(t, dmg)
		_apply_hit(en, t, dmg, int(en["basic_damage"]), null, "enemy_basic", {"payload": {"protect_pct": pr}} if pr > 0 else {})
	_check_end()


# ───────────────────────── PR2: 동적 상태·성향 행동 ─────────────────────────

func _allies_by_slot() -> Dictionary:
	var m: Dictionary = {}
	for u in allies:
		m[u["slot_id"]] = u
	return m


## 살아 있는 이웃 수(고립/크라우디드/광란/인싸 분위기)·다혈질 폭주·일시 버프를 반영해 스탯을 다시 계산한다.
## 이미 예약된 next_basic 은 건드리지 않는다(다음 예약에만 적용). 성향이 없는 파티는 아무것도 하지 않는다.
func _refresh_all() -> void:
	if not has_personality:
		return
	var by_slot: Dictionary = _allies_by_slot()
	for u in allies:
		if int(u["hp"]) <= 0:
			continue
		syn.apply_dynamic(u, syn.alive_neighbor_count(u["slot_id"], by_slot), tick < int(u["rage_until"]))
	_emit_status_changes()


func _status_flags(u: Dictionary) -> Dictionary:
	return {"sociopath_crowded": bool(u["crowded"]), "sociopath_isolated": bool(u["isolated"]) and not bool(u["frenzy"]),
		"sociopath_frenzy": bool(u["frenzy"]), "empath_lonely": u["mood"] == "lonely", "empath_party": u["mood"] == "party"}


## 상태가 바뀐 유닛에 status 이벤트(켜짐/꺼짐)를 낸다. UI 말풍선·상태 표시용(판정에 영향 없음).
func _emit_status_changes() -> void:
	for u in allies:
		if int(u["hp"]) <= 0 or u["personality_id"] == "":
			continue
		var now: Dictionary = _status_flags(u)
		var old: Dictionary = _status_sig.get(u["id"], {})
		for k in now.keys():
			var was: bool = bool(old.get(k, false))
			if bool(now[k]) != was:
				_emit("status", {"actor_id": u["id"], "hp_after": u["hp"], "outcome": "on" if bool(now[k]) else "off",
					"payload": {"kind": k, "text": str(data["ui_text"][k]), "slot": u["slot_id"],
						"alive_neighbors": u["alive_neighbors"], "atk_pct": u["atk_pct"], "crowd_factor": u["crowd_factor"]}})
		_status_sig[u["id"]] = now


## 전투 시작 스냅샷 이벤트: 배지 목록·상극 간선·눈독 중(욕심쟁이)·초기 상태.
func _emit_synergy_start() -> void:
	var bids: Array = []
	for b in active_badges:
		bids.append(b["id"])
	var reds: Array = []
	for e in edge_info:
		if e["red"]:
			reds.append({"a": e["a"], "b": e["b"], "reasons": e["reasons"]})
	_emit("synergy_start", {"payload": {"badges": bids, "red_edges": reds, "blocked": blocked_edges.keys()}})
	_refresh_all()
	for u in allies:
		if u["personality_id"] == "greedy":
			_emit("greedy_watch", {"actor_id": u["id"], "hp_after": u["hp"], "payload": {"text": str(data["ui_text"]["greedy_watch"]),
				"slot": u["slot_id"], "greedy_bonus": int(u["terms"].get("greedy_bonus", 0))}})


## 다혈질 폭주: 피격(hp_loss>0) 또는 아군 사망 시 공격·받는 피해 증가, 80틱(비중첩·재트리거 시 만료 갱신).
func _after_ally_hit(target: Dictionary, hp_loss: int, down: bool) -> void:
	if hp_loss > 0 and int(target["hp"]) > 0 and target["personality_id"] == "impulsive":
		_trigger_rage(target, "hit")
	if down:
		for u in allies:
			if u["id"] != target["id"] and int(u["hp"]) > 0 and u["personality_id"] == "impulsive":
				_trigger_rage(u, "ally_ko")
	_refresh_all()


func _trigger_rage(u: Dictionary, cause: String) -> void:
	var refreshed: bool = tick < int(u["rage_until"])
	u["rage_until"] = tick + int(data["personality_balance"]["impulsive_rage_ticks"])
	_emit("rage", {"actor_id": u["id"], "hp_after": u["hp"], "outcome": cause, "payload": {"slot": u["slot_id"],
		"text": str(data["ui_text"]["impulsive_rage"]), "until": u["rage_until"], "refreshed": refreshed}})


## 겁쟁이 전술 탈출: 살아 있는 아군이 자신 1명뿐이고 HP ≤ 30% 이면 다음 틱 시작(만료 직후·예고 전)에 ESCAPE 로 종료.
## 즉사·강제 게임오버가 아니다(WIN/LOSS/TIMEOUT 과 구분). 장비는 보존, 서리 조각 보너스는 데이터에서.
func _phase_escape() -> bool:
	if not has_personality:
		return false
	var alive: Array = alive_allies()
	if alive.size() != 1:
		return false
	var u: Dictionary = alive[0]
	if u["personality_id"] != "coward":
		return false
	if int(u["hp"]) * 100 > int(u["max_hp"]) * int(data["personality_balance"]["coward_escape_hp_pct"]):
		return false
	_begin_action()
	_emit("tactical_escape", {"actor_id": u["id"], "hp_after": u["hp"], "outcome": "ESCAPE", "payload": {
		"gear_preserved": true, "shard_bonus": int(data["personality_balance"]["coward_escape_shard_bonus"]),
		"text": str(data["ui_text"]["tactical_escape"]), "slot": u["slot_id"]}})
	_finish("ESCAPE")
	return true


## 성향 반응 연쇄 §2.3: 최초 사건(depth 0) + 반응 depth 1~3(최대 4단계). 분기·동시 반응 없음.
func _run_chain(rid: int, tag: String, origin: Dictionary, enemy_unit) -> void:
	var reacted: Dictionary = {}
	var by_slot: Dictionary = _allies_by_slot()
	var cur: Dictionary = origin
	var cur_tag: String = tag
	var depth: int = 0
	var count: int = 0
	var stop: String = "no_candidate"
	var tags: Array = [tag]
	var reactors: Array = []
	var max_depth: int = int(data["constants"]["max_depth"])
	while true:
		if finished:
			stop = "combat_end"
			break
		if int(cur["hp"]) <= 0:
			stop = "origin_dead"
			break
		if depth >= max_depth:
			stop = "max_depth"
			break
		var reactor: Dictionary = syn.find_reactor(cur, cur_tag, tick, by_slot, reacted, blocked_edges)
		var is_self: bool = false
		if reactor.is_empty():
			# 살아 있는 인접이 0 이고 depth 0 일 때만 자기 반응 1회. 인접이 있는데 후보가 없으면 자기 반응 금지.
			if depth == 0 and syn.alive_neighbor_count(cur["slot_id"], by_slot) == 0 and syn.can_react(cur, cur_tag, tick):
				reactor = cur
				is_self = true
			else:
				break
		reacted[reactor["id"]] = true
		reactor["next_react"] = tick + int(data["constants"]["reaction_cd"])
		depth += 1
		count += 1
		var out_tag: String = _apply_reaction(reactor, cur, enemy_unit, rid, depth, cur_tag, is_self)
		tags.append(out_tag)
		reactors.append(reactor["id"])
		cur_tag = out_tag
		if is_self:
			stop = "self_reaction"
			break
		cur = reactor
	if count > 0:
		_emit("chain_end", {"actor_id": cur["id"], "reaction_tag": cur_tag, "root_id": rid, "depth": depth, "outcome": stop,
			"payload": {"reactions": count, "stop_reason": stop, "tags": tags, "reactors": reactors}})


## 반응 1회 실행. 반환 = 출력 태그. 고정 피해는 적, 보호막/버프는 self 또는 직전 origin(사건 발행자).
func _apply_reaction(reactor: Dictionary, origin: Dictionary, enemy_unit, rid: int, depth: int, in_tag: String, is_self: bool) -> String:
	_begin_action()
	var pdef: Dictionary = syn.pers[reactor["personality_id"]]
	var ef: Dictionary = pdef["effect"]
	var out_tag: String = str(pdef["output_tag"])
	var amount: int = int(ef["amount"])
	var target: Dictionary = {}
	if ef["type"] == "fixed_damage":
		if enemy_unit != null and int(enemy_unit["hp"]) > 0:
			target = enemy_unit
		else:
			var pick: Array = select_targets(int(reactor["row"]), "FRONT", enemies)
			if not pick.is_empty():
				target = pick[0]
	else:
		target = reactor if ef["target"] == "self" else origin
	_emit("reaction", {"actor_id": reactor["id"], "target_id": null if target.is_empty() else target["id"], "raw": amount,
		"reaction_tag": out_tag, "root_id": rid, "depth": depth, "outcome": "self" if is_self else "relay",
		"payload": {"personality_id": reactor["personality_id"], "in_tag": in_tag, "out_tag": out_tag, "effect": ef["type"],
			"origin_id": origin["id"], "self": is_self, "slot": reactor["slot_id"], "origin_slot": origin["slot_id"]}})
	if not target.is_empty():
		match ef["type"]:
			"fixed_damage":
				_apply_hit(reactor, target, rules.fixed_damage(amount, int(target["incoming_pct"])), amount, null, "reaction")
			"grant_shield":
				var cap_r: int = rules.shield_cap(int(target["max_hp"])) if _is_pr8_unit(target) else 0
				var before_r: int = int(target.get("shield", 0))
				var replaced: bool = rules.grant_shield(target, amount, int(ef["duration_ticks"]), tick, cap_r)
				var gained_r: int = maxi(int(target["shield"]) - before_r, 0)
				_emit("shield" if replaced else "shield_kept", {"actor_id": reactor["id"], "target_id": target["id"], "raw": amount,
					"hp_after": target["hp"], "reaction_tag": out_tag, "root_id": rid, "depth": depth,
					"outcome": "replaced" if replaced else "kept", "payload": {"remaining": target["shield"],
						"expires_at": target["shield_expires_at"], "cause": "reaction", "gained": gained_r, "cap": cap_r}})
				if _pr8 and gained_r > 0:
					_bus_emit("on_shield_gained", target["id"], reactor["id"], {"amount": gained_r, "before": before_r, "after": int(target["shield"]), "cause": "reaction"})
			"attack_buff":
				if amount >= int(target.get("react_atk", 0)):
					target["react_atk"] = amount
					target["react_atk_expires_at"] = tick + int(ef["duration_ticks"])
				_refresh_all()
				_emit("buff", {"actor_id": reactor["id"], "target_id": target["id"], "raw": amount, "hp_after": target["hp"],
					"root_id": rid, "depth": depth, "outcome": "react_atk", "payload": {"expires_at": target["react_atk_expires_at"]}})
	_check_end()
	return out_tag


# ───────────────────────── PR8-a: 공통 이벤트 버스 · 소질 효과 ─────────────────────────
## 훅 이름(순서): on_attack_hit · on_damage_taken · on_heal · on_shield_gained · on_shield_broken ·
##   on_mark_applied · on_kill · on_bonus_damage. 발생한 그 자리에서 바로 처리하고 hook_log 에 순서를 남긴다.
## 청취자(listener)는 아군 슬롯 순서로 등록된다. PR8-a 에서는 소질 4종만 듣고, PR8-b 의 연쇄 장신구가 같은 자리에 붙는다.

func _is_pr8_unit(u: Dictionary) -> bool:
	if u == null or typeof(u) != TYPE_DICTIONARY:
		return false
	return str(u.get("talent_id", "")) != ""


func _bus_register(hook: String, listener: Dictionary) -> void:
	if not _bus.has(hook):
		_bus[hook] = []
	_bus[hook].append(listener)


## 훅 발행: 기록 → 등록 순서대로 즉시 처리(처리 중 다른 훅이 발생하면 그 자리에서 다시 발행 = 깊이 우선, 발생 순서).
## 청취자 종류(kind): talent(소질) · first_class(전직 효과) · accessory(연쇄 장신구). 같은 아군 안에서는 talent → first_class → accessory 순으로 등록된다.
func _bus_emit(hook: String, actor_id, target_id, payload: Dictionary = {}) -> void:
	hook_log.append({"hook": hook, "tick": tick, "action_order": action_order, "actor_id": actor_id,
		"target_id": target_id, "payload": payload.duplicate(true)})
	if not _bus.has(hook):
		return
	for l in _bus[hook].duplicate():
		var owner: Dictionary = get_unit(str(l["owner_id"]))
		if owner.is_empty():
			continue
		match str(l.get("kind", "talent")):
			"talent":
				_handle_talent_hook(l, owner, hook, actor_id, target_id, payload)
			"first_class":
				_handle_class_hook(l, owner, hook, actor_id, target_id, payload)
			"accessory":
				_handle_accessory_hook(l, owner, hook, actor_id, target_id, payload)


## 아군 슬롯 순으로 소질·활성 1차 전직·장신구 청취자를 등록한다.
## - 소질: bonus_damage/apply_mark/self_heal → on_attack_hit · first_hp_shield → on_damage_taken
## - 1차 전직: basic_apply_mark → on_attack_hit · shield_break_apply_mark → on_shield_broken (heal_lowest_ally 는 소질 회복 함수에서 처리)
## - 장신구: 데이터의 trigger 훅 하나만 청취
func _register_bus_listeners() -> void:
	for u in allies:
		var tid: String = str(u.get("talent_id", ""))
		if tid == "":
			continue
		var eff: Dictionary = rules.talent_of(tid).get("effect", {})
		var hook: String = ""
		match str(eff.get("type", "")):
			"bonus_damage", "apply_mark", "self_heal":
				hook = "on_attack_hit"
			"first_hp_shield":
				hook = "on_damage_taken"
		if hook != "":
			_bus_register(hook, {"owner_id": u["id"], "kind": "talent", "talent_id": tid})
		var fc_id: String = str(u.get("first_class", ""))
		if fc_id != "":
			var fce: String = str(rules.first_class_of(fc_id).get("effect", ""))
			if fce == "basic_apply_mark":
				_bus_register("on_attack_hit", {"owner_id": u["id"], "kind": "first_class", "class_id": fc_id})
			elif fce == "shield_break_apply_mark":
				_bus_register("on_shield_broken", {"owner_id": u["id"], "kind": "first_class", "class_id": fc_id})
		var acc_id: String = str(u.get("accessory_id", ""))
		if acc_id != "":
			var ad: Dictionary = rules.accessory_of(acc_id)
			var trig: String = str(ad.get("trigger", ""))
			if trig != "":
				_bus_register(trig, {"owner_id": u["id"], "kind": "accessory", "accessory_id": acc_id})


## 탄커(방패) 기본 효과: 전투 시작 시 최대 HP 의 start_shield_pct% 보호막(상한도 같은 20% 금액).
func _apply_start_shields() -> void:
	for u in allies:
		if not _is_pr8_unit(u):
			continue
		var role: Dictionary = rules.role_of_id(str(u["class_id"]))
		var pct: int = int(role.get("start_shield_pct", 0))
		if pct <= 0:
			continue
		var amount: int = CoreRules.fdiv(int(u["max_hp"]) * pct, 100)
		var ticks: int = int(role.get("start_shield_ticks", int(data["constants"]["shield_duration"])))
		_grant_shield(u, amount, ticks, null, "role_start")


func _handle_talent_hook(l: Dictionary, owner: Dictionary, hook: String, actor_id, target_id, payload: Dictionary) -> void:
	var tid: String = str(l["talent_id"])
	var eff: Dictionary = rules.talent_of(tid).get("effect", {})
	var etype: String = str(eff.get("type", ""))
	match etype:
		"bonus_damage", "apply_mark", "self_heal":
			# 기본 공격 적중만 센다(스킬·추가 피해·연쇄·환경 제외). 죽은 소유자는 발동하지 않는다.
			if hook != "on_attack_hit" or actor_id == null or str(actor_id) != str(owner["id"]):
				return
			if not bool(payload.get("is_basic", false)) or int(owner["hp"]) <= 0:
				return
			var every: int = maxi(int(eff.get("every", 2)), 1)
			owner["hit_streak"] = int(owner.get("hit_streak", 0)) + 1
			if int(owner["hit_streak"]) % every != 0:
				return
			match etype:
				"bonus_damage":
					_talent_bonus_damage(owner, tid, eff, target_id, int(payload.get("damage", 0)))
				"apply_mark":
					_talent_apply_mark(owner, tid, target_id)
				"self_heal":
					_talent_self_heal(owner, tid, eff)
		"first_hp_shield":
			# 전투 중 최초 HP 피해(보호막에 막힌 것은 제외) 1회. on_damage_taken: actor_id=맞은 유닛, target_id=공격자
			if hook != "on_damage_taken" or actor_id == null or str(actor_id) != str(owner["id"]):
				return
			if bool(owner.get("tough_used", false)) or int(payload.get("hp_loss", 0)) <= 0 or int(owner["hp"]) <= 0:
				return
			owner["tough_used"] = true
			_talent_tough_body(owner, tid, eff)


## 전투 감각: 같은 대상에게 기본 공격 피해량의 pct% 추가 피해. 추가 피해는 기본 공격 판정이 아니다(on_bonus_damage).
## PR9-a: 2R 후속 사격·재공격(followup=true)에서 발동하면 추가 피해 %에 followup_bonus_add_pct 를 더한다.
func _talent_bonus_damage(owner: Dictionary, tid: String, eff: Dictionary, target_id, base_damage: int) -> void:
	var t: Dictionary = get_unit(str(target_id))
	if t.is_empty() or int(t["hp"]) <= 0:
		return
	var pct: int = int(eff.get("pct", 50))
	if _pr9 and bool(_pr9_tag.get("followup", false)):
		pct += int(pr9.get("talent_links", {}).get("combat_sense", {}).get("followup_bonus_add_pct", 0))
	var amount: int = CoreRules.fdiv(base_damage * pct, 100)
	if amount <= 0:
		return
	_emit("talent_trigger", {"actor_id": owner["id"], "target_id": t["id"], "raw": amount,
		"payload": {"talent_id": tid, "effect": "bonus_damage", "base_damage": base_damage, "amount": amount, "pct": pct}})
	_apply_hit(owner, t, amount, amount, null, "bonus_damage", {"source": "talent:" + tid})
	_check_end()


## 마력 감응: 대상에게 마력 표식 신규 부여(중첩 불가 — 이미 표식이 있으면 새 부여가 아니므로 훅도 내지 않는다).
func _talent_apply_mark(owner: Dictionary, tid: String, target_id) -> void:
	var t: Dictionary = get_unit(str(target_id))
	if t.is_empty() or int(t["hp"]) <= 0:
		return
	if bool(t.get("mana_mark", false)):
		return
	t["mana_mark"] = true
	t["mana_mark_by"] = owner["id"]
	_emit("talent_trigger", {"actor_id": owner["id"], "target_id": t["id"], "payload": {"talent_id": tid, "effect": "apply_mark"}})
	_emit("mark_applied", {"actor_id": owner["id"], "target_id": t["id"], "payload": {"talent_id": tid, "source": "talent:" + tid}})
	if _pr8:
		_bus_emit("on_mark_applied", owner["id"], t["id"], {"source": "talent:" + tid})


## 공통 마력 표식 부여(소질·1차 전직·장신구). 이미 표식이 있거나 대상이 죽었으면 false(새 부여 아님 — 훅 없음).
func _apply_mark(owner: Dictionary, t: Dictionary, source: String, extra: Dictionary = {}) -> bool:
	if t.is_empty() or int(t["hp"]) <= 0:
		return false
	if bool(t.get("mana_mark", false)):
		return false
	t["mana_mark"] = true
	t["mana_mark_by"] = owner["id"]
	var pl: Dictionary = {"source": source}.merged(extra, true)
	_emit("mark_applied", {"actor_id": owner["id"], "target_id": t["id"], "payload": pl})
	if _pr8:
		_bus_emit("on_mark_applied", owner["id"], t["id"], {"source": source})
	return true


## 생명 감응: 기본 공격 2회 적중마다 최대 HP pct% 회복(실제 회복 0 이면 이벤트·훅 없음).
## PR8-b 성기사(활성 1차 전직 heal_lowest_ally): 자신 대신 체력 비율이 가장 낮은 아군(자신 포함)을 회복한다.
func _talent_self_heal(owner: Dictionary, tid: String, eff: Dictionary) -> void:
	var target: Dictionary = owner
	var via_class: String = ""
	if str(owner.get("first_class", "")) != "" and str(rules.first_class_of(str(owner["first_class"])).get("effect", "")) == "heal_lowest_ally":
		var low = select_low_hp_ratio(allies)
		if low != null:
			target = low
			via_class = str(owner["first_class"])
	var amount: int = CoreRules.fdiv(int(owner["max_hp"]) * int(eff.get("pct", 15)), 100)
	var healed: int = mini(amount, int(target["max_hp"]) - int(target["hp"]))
	if healed <= 0:
		return
	target["hp"] = int(target["hp"]) + healed
	_emit("talent_trigger", {"actor_id": owner["id"], "target_id": target["id"], "raw": amount,
		"payload": {"talent_id": tid, "effect": "self_heal", "amount": amount, "healed": healed, "first_class": via_class}})
	_emit("heal", {"actor_id": owner["id"], "target_id": target["id"], "raw": amount, "hp_after": target["hp"], "outcome": "talent",
		"payload": {"amount": amount, "healed": healed, "talent_id": tid, "first_class": via_class}})
	if _pr8:
		_bus_emit("on_heal", owner["id"], target["id"], {"amount": amount, "healed": healed, "cause": "talent"})
	_refresh_all()


# ───────────────────────── PR8-b: 1차 전직 효과 · 연쇄 장신구 ─────────────────────────

## 1차 전직 패시브(버스 청취자). 해당 무기를 장착 중일 때만 활성(first_class 가 비면 등록되지 않는다).
func _handle_class_hook(l: Dictionary, owner: Dictionary, hook: String, actor_id, target_id, payload: Dictionary) -> void:
	if int(owner["hp"]) <= 0:
		return
	var fc: Dictionary = rules.first_class_of(str(l["class_id"]))
	match str(fc.get("effect", "")):
		"basic_apply_mark":
			# 마검사: 검 기본 공격마다(적중 시) 대상에게 마력 표식
			if hook != "on_attack_hit" or actor_id == null or str(actor_id) != str(owner["id"]):
				return
			if not bool(payload.get("is_basic", false)) or target_id == null:
				return
			_apply_mark(owner, get_unit(str(target_id)), "class:" + str(fc["id"]))
		"shield_break_apply_mark":
			# 수호술사: 자신의 보호막이 파괴되면 그 공격자(적)에게 마력 표식
			if hook != "on_shield_broken" or actor_id == null or str(actor_id) != str(owner["id"]) or target_id == null:
				return
			var atk: Dictionary = get_unit(str(target_id))
			if atk.is_empty() or atk["team"] != "enemy":
				return
			_apply_mark(owner, atk, "class:" + str(fc["id"]))


## 연쇄 장신구(버스 청취자). 장신구별 전투당 1회 · 살아 있는 장착자만 · 실제 효과가 났을 때만 소모+팝업.
func _handle_accessory_hook(l: Dictionary, owner: Dictionary, hook: String, actor_id, target_id, payload: Dictionary) -> void:
	if int(owner["hp"]) <= 0 or bool(owner.get("acc_used", false)):
		return
	var acc_id: String = str(l["accessory_id"])
	var def: Dictionary = rules.accessory_of(acc_id)
	if hook != str(def.get("trigger", "")):
		return
	match str(def.get("effect", "")):
		"heal_shield":
			# 생명의 부적: 아군 HP 회복 → 그 아군에게 최대 HP pct% 보호막
			if target_id == null or int(payload.get("healed", 0)) <= 0:
				return
			var ht: Dictionary = get_unit(str(target_id))
			if ht.is_empty() or ht["team"] != "ally" or int(ht["hp"]) <= 0:
				return
			var amount: int = CoreRules.fdiv(int(ht["max_hp"]) * int(def.get("pct", 15)), 100)
			if not _shield_would_gain(ht, amount):
				return
			_trigger_accessory(owner, acc_id, ht["id"], {"healed": int(payload.get("healed", 0)), "shield": amount})
			_grant_shield(ht, amount, int(data["constants"]["shield_duration"]), null, "accessory")
		"shield_mark":
			# 각인의 수정: 아군 보호막 획득 → 전열 우선 적에게 마력 표식 (신규 부여일 때만)
			if actor_id == null:
				return
			var sp: Dictionary = get_unit(str(actor_id))
			if sp.is_empty() or sp["team"] != "ally":
				return
			var pick: Array = select_targets_pr8(0, "FRONT", enemies)
			if pick.is_empty():
				return
			var et: Dictionary = pick[0]
			if bool(et.get("mana_mark", false)) or int(et["hp"]) <= 0:
				return
			_trigger_accessory(owner, acc_id, et["id"], {"shield_owner": str(actor_id)})
			_apply_mark(owner, et, "accessory:" + acc_id, {"accessory_id": acc_id})
		"mark_bonus_damage":
			# 공명의 반지: 아군의 마력 표식 신규 부여 → 해당 적에게 추가 피해(기본 공격 미판정)
			if target_id == null:
				return
			var mt: Dictionary = get_unit(str(target_id))
			if mt.is_empty() or mt["team"] != "enemy" or int(mt["hp"]) <= 0:
				return
			var amt: int = _bonus_damage_amount(owner, mt, int(def.get("pct", 50)))
			if amt <= 0:
				return
			_trigger_accessory(owner, acc_id, mt["id"], {"amount": amt})
			_apply_hit(owner, mt, amt, amt, null, "bonus_damage", {"source": "accessory:" + acc_id})
			_check_end()
		"break_bonus_damage":
			# 파열석: 아군 보호막 파괴 → 파괴한 적에게 추가 피해
			if actor_id == null or target_id == null:
				return
			var sb: Dictionary = get_unit(str(actor_id))
			var bt: Dictionary = get_unit(str(target_id))
			if sb.is_empty() or sb["team"] != "ally" or bt.is_empty() or bt["team"] != "enemy" or int(bt["hp"]) <= 0:
				return
			var amt2: int = _bonus_damage_amount(owner, bt, int(def.get("pct", 50)))
			if amt2 <= 0:
				return
			_trigger_accessory(owner, acc_id, bt["id"], {"amount": amt2, "shield_owner": str(actor_id)})
			_apply_hit(owner, bt, amt2, amt2, null, "bonus_damage", {"source": "accessory:" + acc_id})
			_check_end()
		"taken_bonus_damage":
			# 복수의 문장: 자신이 HP 피해를 받음 → 공격자에게 추가 피해
			if actor_id == null or str(actor_id) != str(owner["id"]) or target_id == null:
				return
			var rt: Dictionary = get_unit(str(target_id))
			if rt.is_empty() or rt["team"] != "enemy" or int(rt["hp"]) <= 0:
				return
			var amt3: int = _bonus_damage_amount(owner, rt, int(def.get("pct", 50)))
			if amt3 <= 0:
				return
			_trigger_accessory(owner, acc_id, rt["id"], {"amount": amt3, "hp_loss": int(payload.get("hp_loss", 0))})
			_apply_hit(owner, rt, amt3, amt3, null, "bonus_damage", {"source": "accessory:" + acc_id})
			_check_end()
		"kill_heal":
			# 흡혈의 반지: 자신이 적을 처치 → 자신의 최대 HP pct% 회복 (실제 회복 > 0 일 때만)
			if actor_id == null or str(actor_id) != str(owner["id"]) or target_id == null:
				return
			var kt: Dictionary = get_unit(str(target_id))
			if kt.is_empty() or kt["team"] != "enemy":
				return
			var amount2: int = CoreRules.fdiv(int(owner["max_hp"]) * int(def.get("pct", 15)), 100)
			var healed: int = mini(amount2, int(owner["max_hp"]) - int(owner["hp"]))
			if healed <= 0:
				return
			_trigger_accessory(owner, acc_id, owner["id"], {"healed": healed, "amount": amount2})
			owner["hp"] = int(owner["hp"]) + healed
			_emit("heal", {"actor_id": owner["id"], "target_id": owner["id"], "raw": amount2, "hp_after": owner["hp"], "outcome": "accessory",
				"payload": {"amount": amount2, "healed": healed, "accessory_id": acc_id}})
			_bus_emit("on_heal", owner["id"], owner["id"], {"amount": amount2, "healed": healed, "cause": "accessory"})
			_refresh_all()


## 장신구 소모 + 팝업 이벤트(accessory_trigger). 실제 효과를 적용하기 직전에 부른다.
func _trigger_accessory(owner: Dictionary, acc_id: String, target_id, info: Dictionary = {}) -> void:
	owner["acc_used"] = true
	var def: Dictionary = rules.accessory_of(acc_id)
	var pl: Dictionary = {"accessory_id": acc_id, "popup_key": str(def.get("popup_key", "")), "effect": str(def.get("effect", ""))}.merged(info, true)
	_emit("accessory_trigger", {"actor_id": owner["id"], "target_id": target_id, "payload": pl})


## "발동 캐릭터의 기본 공격 피해량"(해당 대상 기준). 추가 피해 = fdiv(기본 공격 피해량 × pct, 100).
func _basic_damage_against(u: Dictionary, target: Dictionary) -> int:
	return rules.hit_damage(int(u["a0"]), 100, int(u["atk_pct"]), int(u["skill_extra"]), false,
		int(u["crowd_factor"]), int(u["row_out"]), int(target["incoming_pct"]))


func _bonus_damage_amount(u: Dictionary, target: Dictionary, pct: int) -> int:
	return CoreRules.fdiv(_basic_damage_against(u, target) * pct, 100)


## 보호막 부여가 실제로 잔량을 늘리는지(상한·잔량 이상 교체 규칙 그대로). 실제 효과 없으면 이벤트를 내지 않기 위해 먼저 확인한다.
func _shield_would_gain(u: Dictionary, amount: int) -> bool:
	var cap: int = rules.shield_cap(int(u["max_hp"])) if _is_pr8_unit(u) else 0
	var eff: int = mini(amount, cap) if cap > 0 else amount
	return eff > int(u.get("shield", 0))


## 강인한 체질: 최초 HP 피해 시 최대 HP 의 pct% 보호막(보호막 상한 20% 적용 — 실제 증가분만 on_shield_gained).
## PR9-a: 보호막을 두르고 그 공격자에게 보호막 반격(기본 공격 피해량의 counter_pct%).
func _talent_tough_body(owner: Dictionary, tid: String, eff: Dictionary) -> void:
	var amount: int = CoreRules.fdiv(int(owner["max_hp"]) * int(eff.get("pct", 20)), 100)
	_emit("talent_trigger", {"actor_id": owner["id"], "target_id": owner["id"], "raw": amount,
		"payload": {"talent_id": tid, "effect": "first_hp_shield", "shield": amount}})
	_grant_shield(owner, amount, int(data["constants"]["shield_duration"]), null, "talent")
	if _pr9:
		var cpct: int = int(pr9.get("talent_links", {}).get("tough_body", {}).get("counter_pct", 0))
		var atk_id = _pr9_counter_attacker.get(owner["id"], null)
		_pr9_counter_attacker.erase(owner["id"])
		if cpct > 0 and atk_id != null:
			var atk: Dictionary = get_unit(str(atk_id))
			if not atk.is_empty() and atk["team"] == "enemy" and int(atk["hp"]) > 0 and int(owner["hp"]) > 0:
				var cdmg: int = CoreRules.fdiv(_basic_damage_against(owner, atk) * cpct, 100)
				if cdmg > 0:
					_emit("talent_trigger", {"actor_id": owner["id"], "target_id": atk["id"], "raw": cdmg,
						"payload": {"talent_id": tid, "effect": "counter", "counter_pct": cpct}})
					_apply_hit(owner, atk, cdmg, cdmg, null, "counter", {"source": "talent:tough_body"})
					_check_end()


# ═════════════════════════ PR9-a: 2라운드 교대 결전 엔진 ═════════════════════════
## PR8 단위(소질 보유) 파티에서만 켜진다(_pr9). 라운드 주기 = pr9.round_ticks 틱.
## 사이클: 1라운드(방패 보호 → 활 선제 → 검·방패 근접 교환 → 지팡이 충전 → 1R 종료·자리 교체 1회)
##       → 2라운드(지팡이 충전 폭발 → 피격·회복·보호막·연쇄 처리 → 활 후속 → 검·방패 재공격 → 승패 판정)
## → 양측 생존 시 사이클 반복(max_ticks TIMEOUT 유지). 같은 페이즈의 아군·적군 공격은 미리 계산한 값을 함께 반영한다.
## 라운드 전환에도 숙련도·장신구 1회 제한·강인한 체질 1회·기본 적중 누적은 초기화하지 않는다.

func _step_tick_pr9() -> bool:
	if awaiting_swap:
		return false   # 1R 자리 교체 결정을 기다리는 동안 틱이 흐르지 않는다
	tick += 1
	_phase_expire()
	_refresh_all()
	if _phase_escape():
		return true
	_phase_telegraph()
	if _phase_hits():
		return true
	_pr9_actions_at_tick()
	if not finished and tick >= max_ticks:
		_finish("TIMEOUT")
	return true


func _pr9_actions_at_tick() -> void:
	var rticks: int = maxi(int(pr9.get("round_ticks", 100)), 1)
	var cyc: int = (tick - 1) / rticks
	var off: int = tick - cyc * rticks
	var ph: Dictionary = pr9.get("phases", {})
	var order: Array = pr9.get("phase_order", ["protect", "bow_preempt", "melee_exchange", "staff_charge", "round1_end",
		"staff_burst", "resolve", "bow_follow", "melee_reattack", "judge"])
	var pname: String = ""
	for key in order:
		if int(ph.get(str(key), -1)) == off:
			pname = str(key)
			break
	if pname == "":
		return
	var rnd: int = 1 if pname in ["protect", "bow_preempt", "melee_exchange", "staff_charge", "round1_end"] else 2
	round_cycle = cyc + 1
	round_no = rnd
	_pr9_tag = {"round": rnd, "cycle": round_cycle, "phase": pname}
	_emit("round_phase", {"payload": {"round": rnd, "cycle": round_cycle, "phase": pname}})
	match pname:
		"protect":
			_pr9_round1_protect()
		"bow_preempt":
			_pr9_bow_shots(false)
		"melee_exchange":
			_pr9_melee_exchange(false)
		"staff_charge":
			_pr9_staff_charge()
		"round1_end":
			_pr9_round1_end()
		"staff_burst":
			_pr9_staff_burst()
		"resolve":
			_pr9_resolve()
		"bow_follow":
			_pr9_bow_shots(true)
		"melee_reattack":
			_pr9_melee_exchange(true)
		"judge":
			_pr9_judge()
	_pr9_tag = {}


## 방패 후열 보호: 살아 있는 전열 방패가 1명이라도 있으면 아군 후열이 받는 피해를 shield_protect_pct% 줄인다.
## 방패 수와 무관하게 같은 % 한 번만(중첩 불가). 양 라운드 시작 시점에 다시 확인한다.
func _pr9_apply_protect_silent() -> void:
	var pct: int = int(pr9.get("shield_protect_pct", 0))
	var active: bool = false
	for u in allies:
		if int(u["hp"]) > 0 and str(u.get("weapon_id", "")) == "shield" and str(u["row_kind"]) == "F":
			active = true
			break
	for u in allies:
		u["protect_pct"] = pct if (active and int(u["hp"]) > 0 and str(u["row_kind"]) == "B") else 0


func _pr9_round1_protect() -> void:
	_emit("round_start", {"payload": {"round": 1, "cycle": round_cycle}})
	_pr9_update_protect()


func _pr9_update_protect() -> Dictionary:
	var pct: int = int(pr9.get("shield_protect_pct", 0))
	var shields: int = 0
	var shield_id = null
	for u in allies:
		if int(u["hp"]) <= 0:
			continue
		if str(u.get("weapon_id", "")) == "shield" and str(u["row_kind"]) == "F":
			shields += 1
			if shield_id == null:
				shield_id = u["id"]
	var active: bool = shields > 0
	var protected_ids: Array = []
	for u in allies:
		var p: int = pct if (active and int(u["hp"]) > 0 and str(u["row_kind"]) == "B") else 0
		u["protect_pct"] = p
		if p > 0:
			protected_ids.append(u["id"])
	_emit("shield_protect", {"actor_id": shield_id, "payload": {"active": active, "pct": pct if active else 0,
		"shield_count": shields, "protected_ids": protected_ids, "round": round_no, "cycle": round_cycle}})
	return {"active": active, "pct": pct if active else 0, "protected_ids": protected_ids, "shield_count": shields}


func _pr9_shield_active() -> bool:
	for u in allies:
		if int(u["hp"]) > 0 and str(u.get("weapon_id", "")) == "shield" and str(u["row_kind"]) == "F":
			return true
	return false


## PR9 방패 후열 보호 피해 경감(정수 floor). 보호 없는 유닛·legacy 는 그대로.
func _pr9_mitigate(t: Dictionary, dmg: int) -> int:
	if not _pr9:
		return dmg
	var p: int = int(t.get("protect_pct", 0))
	if p <= 0:
		return dmg
	return CoreRules.fdiv(dmg * (100 - p), 100)


## 1R·2R 활 사격(선제/후속). 대상은 후열 우선(select_targets_pr8 BACK → 없으면 전열).
## R1 선제 사격에서 마력 감응 유닛은 맞힌 대상을 향해 선제 마력 표식을 남긴다(중첩 불가).
func _pr9_bow_shots(followup: bool) -> void:
	for u in allies:
		if finished:
			return
		if int(u["hp"]) <= 0 or str(u.get("weapon_id", "")) != "bow":
			continue
		_pr9_shot(u, followup)


func _pr9_shot(u: Dictionary, followup: bool) -> void:
	var t0: Dictionary = {}
	var pick: Array = select_targets_pr8(int(u["row"]), "BACK", enemies)
	if not pick.is_empty():
		t0 = pick[0]
	var prior: Dictionary = _pr9_tag.duplicate()
	_pr9_tag["followup"] = followup
	var sk: Dictionary = rules.skill_for(str(u["class_id"]), str(u["weapon_id"]))
	if not sk.is_empty() and tick >= int(u["next_skill"]):
		_cast_skill(u)
	# PR9-a: 스킬이 준비되면 같은 사거리에서 기본 사격도 함께 나간다(기존 틱 엔진처럼 스킬이 기본 공격을 막지 않는다)
	if not finished and int(u["hp"]) > 0:
		_cast_basic(u)
	_pr9_tag = prior
	if (not followup) and not finished and str(u.get("talent_id", "")) == "mana_affinity" and int(u["hp"]) > 0 \
			and not t0.is_empty() and int(t0["hp"]) > 0:
		if bool(pr9.get("talent_links", {}).get("mana_affinity", {}).get("r1_mark", true)):
			_apply_mark(u, t0, "talent:mana_affinity:r1")


## 1R 지팡이 마력 충전: 생존한 지팡이 아군이 충전 상태가 된다(2R 폭발까지 유지, 시각 표시는 UI).
## 마력 감응 지팡이는 충전과 동시에 전열 대상에게 마력 표식을 남긴다(2R 폭발이 소모).
func _pr9_staff_charge() -> void:
	for u in allies:
		if int(u["hp"]) <= 0 or str(u.get("weapon_id", "")) != "staff":
			continue
		_begin_action()
		u["charged"] = true
		_emit("mana_charge", {"actor_id": u["id"], "hp_after": u["hp"],
			"payload": {"round": 1, "cycle": round_cycle, "charged": true}})
		if str(u.get("talent_id", "")) == "mana_affinity" and bool(pr9.get("talent_links", {}).get("mana_affinity", {}).get("r1_mark", true)):
			var pick: Array = select_targets_pr8(int(u["row"]), "FRONT", enemies)
			if not pick.is_empty():
				_apply_mark(u, pick[0], "talent:mana_affinity:charge")


## 1R 종료: 자리 맞바꾸기 1회 기회(ON 이고 아직 안 썼고 반복 사이클이 아닐 때만). 결정 전에는 awaiting_swap 로 정지.
func _pr9_round1_end() -> void:
	var can_swap: bool = swap_enabled and not swap_prompt_done and not swap_used and alive_allies().size() >= 2
	_emit("round_end", {"payload": {"round": 1, "cycle": round_cycle, "swap_available": can_swap}})
	if can_swap:
		awaiting_swap = true
	else:
		swap_prompt_done = true


## 2R 시작: 지팡이 충전 폭발. 기본 공격은 staff_charge_mult_pct%(200 = 일반 공격 2회 상당) 배율,
## 스킬이 준비돼 있으면 스킬(225%)로 터진다. 폭발의 성향 연쇄는 resolve 페이즈에서 처리한다.
func _pr9_staff_burst() -> void:
	_emit("round_start", {"payload": {"round": 2, "cycle": round_cycle}})
	_pr9_update_protect()
	var was_defer: bool = _defer_chains
	_defer_chains = true
	for u in allies:
		if finished:
			break
		if int(u["hp"]) <= 0 or str(u.get("weapon_id", "")) != "staff":
			continue
		u["charged"] = false
		var prior: Dictionary = _pr9_tag.duplicate()
		_pr9_tag["burst"] = true
		_pr9_tag["followup"] = false
		var sk: Dictionary = rules.skill_for(str(u["class_id"]), str(u["weapon_id"]))
		if not sk.is_empty() and tick >= int(u["next_skill"]):
			_cast_skill(u, true)
		# 충전 폭발: 기본 공격의 staff_charge_mult_pct% 배율(>= 200 = 일반 공격 2회 상당)이 항상 터지고,
		# 스킬이 준비돼 있으면 같은 폭발에 스킬도 함께 터진다.
		if not finished and int(u["hp"]) > 0:
			_cast_basic(u, true)
		_pr9_tag = prior
	_defer_chains = was_defer
	if not finished:
		_check_end()


## 2R `피격·회복·보호막·연쇄 처리` 페이즈: 폭발로 쌓인 성향 연쇄 root 를 순서대로 처리한다.
func _pr9_resolve() -> void:
	_pr9_flush_chains()
	if not finished:
		_check_end()


func _pr9_flush_chains() -> void:
	while not pending_chains.is_empty() and not finished:
		var pc: Dictionary = pending_chains.pop_front()
		if not has_personality:
			continue
		var origin: Dictionary = get_unit(str(pc["origin_id"]))
		if origin.is_empty():
			continue
		var en = null
		if pc.get("enemy_id", null) != null:
			var e: Dictionary = get_unit(str(pc["enemy_id"]))
			if not e.is_empty():
				en = e
		_run_chain(int(pc["rid"]), str(pc["tag"]), origin, en)


## 2R 승패 판정 페이즈(양측 생존 시 다음 틱부터 다음 사이클 1R).
func _pr9_judge() -> void:
	_emit("round_end", {"payload": {"round": 2, "cycle": round_cycle, "swap_available": false}})
	_check_end()


## 검·방패 근접 공격 교환(1R) / 재공격(2R). 같은 페이즈의 아군 검·방패와 적 전체 기본 공격을
## 현재 상태 스냅샷으로 먼저 계산한 뒤 함께 반영한다 → 아군이 먼저 죽여서 적 공격을 취소시키는 선공 특혜가 없다.
func _pr9_melee_exchange(reattack: bool) -> void:
	var prior: Dictionary = _pr9_tag.duplicate()
	_pr9_tag["followup"] = reattack
	var casts: Array = []
	for u in allies:
		if int(u["hp"]) <= 0:
			continue
		var w: String = str(u.get("weapon_id", ""))
		if w != "sword" and w != "shield":
			continue
		var sk: Dictionary = rules.skill_for(str(u["class_id"]), w)
		var use_skill: bool = not sk.is_empty() and tick >= int(u["next_skill"])
		if use_skill:
			casts.append({"side": "ally", "actor": u, "skill": sk, "targets": select_targets_pr8(int(u["row"]), str(sk["target"]), enemies)})
		# 스킬이 준비되면 같은 페이즈에 스킬 → 기본 공격을 연달아 넣는다(스킬이 기본 공격을 막지 않음)
		casts.append({"side": "ally", "actor": u, "skill": {}, "targets": select_targets_pr8(int(u["row"]), str(u["basic_target"]), enemies)})
	for en in enemies:
		if int(en["hp"]) <= 0:
			continue
		if tick < int(en["next_basic"]):
			continue   # PR9-a: 적은 자기 basic_ticks 주기가 되었을 때만 교환 페이즈에 기본 공격
		var etargets: Array = select_targets(int(en["row"]), str(en["basic_target"]), allies)
		casts.append({"side": "enemy", "actor": en, "skill": {}, "targets": etargets})
	_sim_depth += 1
	var hits: Array = []
	var extras: Array = []
	for c in casts:
		var a: Dictionary = c["actor"]
		_begin_action()
		if c["side"] == "ally":
			var sk: Dictionary = c["skill"]
			if not sk.is_empty():
				a["next_skill"] = tick + int(a["skill_ticks"])
				a["next_basic"] = tick + int(a["basic_ticks"])
				var tids: Array = []
				for t in c["targets"]:
					tids.append(t["id"])
				var pl: Dictionary = {"target_ids": tids, "hit_count": int(sk["hit_count"]), "heal_coeff": int(sk["heal_coeff"]),
					"shield_amount": int(sk["shield_amount"]), "output_tag": sk["output_tag"]}
				if _pr9:
					pl.merge(_pr9_tag)
				_emit("skill_cast", {"actor_id": a["id"], "target_id": null if c["targets"].is_empty() else c["targets"][0]["id"],
					"skill_id": sk["id"], "raw": int(sk["damage_coeff"]), "payload": pl})
				for t in c["targets"]:
					if int(t["hp"]) <= 0:
						continue
					for _h in range(int(sk["hit_count"])):
						var dmg: int = rules.hit_damage(int(a["a0"]), int(sk["damage_coeff"]), int(a["atk_pct"]), int(a["skill_extra"]), true,
							int(a["crowd_factor"]), int(a["row_out"]), int(t["incoming_pct"]))
						hits.append({"actor": a, "target": t, "dmg": dmg, "raw": int(sk["damage_coeff"]), "skill_id": sk["id"], "cause": "skill"})
				extras.append({"actor": a, "skill": sk, "targets": c["targets"]})
			else:
				var tids2: Array = []
				for t in c["targets"]:
					tids2.append(t["id"])
				var pl2: Dictionary = {"target_ids": tids2}
				if _pr9:
					pl2.merge(_pr9_tag)
				_emit("basic_cast", {"actor_id": a["id"], "target_id": null if c["targets"].is_empty() else c["targets"][0]["id"],
					"raw": 100, "payload": pl2})
				for t in c["targets"]:
					if int(t["hp"]) <= 0:
						continue
					var dmg2: int = rules.hit_damage(int(a["a0"]), 100, int(a["atk_pct"]), int(a["skill_extra"]), false,
						int(a["crowd_factor"]), int(a["row_out"]), int(t["incoming_pct"]))
					hits.append({"actor": a, "target": t, "dmg": dmg2, "raw": 100, "skill_id": null, "cause": "basic"})
				extras.append({"actor": a, "skill": {}, "targets": c["targets"]})
		else:
			var tids3: Array = []
			for t in c["targets"]:
				tids3.append(t["id"])
			var pl3: Dictionary = {"target_ids": tids3}
			if _pr9:
				pl3.merge(_pr9_tag)
			_emit("enemy_basic_cast", {"actor_id": a["id"], "target_id": null if c["targets"].is_empty() else c["targets"][0]["id"],
				"raw": int(a["basic_damage"]), "payload": pl3})
			a["next_basic"] = tick + int(a["basic_ticks"])
			for t in c["targets"]:
				if int(t["hp"]) <= 0:
					continue
				var dmg3: int = rules.enemy_hit_damage(int(a["basic_damage"]), party_n, int(region["damage_pct"]), int(t["incoming_pct"]), int(a.get("floor_dmg_pct", 0)))
				var pr: int = int(t.get("protect_pct", 0))
				dmg3 = _pr9_mitigate(t, dmg3)
				hits.append({"actor": a, "target": t, "dmg": dmg3, "raw": int(a["basic_damage"]), "skill_id": null, "cause": "enemy_basic", "protect_pct": pr})
	# 적용: 미리 계산한 피해를 순서대로 반영(시전자가 죽어도 이미 계산된 공격은 들어간다)
	for h in hits:
		var a2: Dictionary = h["actor"]
		var t2: Dictionary = h["target"]
		if int(t2["hp"]) <= 0:
			continue
		var dmg_h: int = int(h["dmg"])
		var extra: Dictionary = {}
		if h["cause"] == "basic" and _pr8 and bool(t2.get("mana_mark", false)):
			var mark_pct: int = int(rules.pr8.get("mark_bonus_pct", 25))
			var boosted: int = CoreRules.fdiv(dmg_h * (100 + mark_pct), 100)
			t2["mana_mark"] = false
			t2["mana_mark_by"] = ""
			_emit("mark_consumed", {"actor_id": a2["id"], "target_id": t2["id"], "raw": mark_pct,
				"payload": {"bonus_pct": mark_pct, "base_damage": dmg_h, "damage": boosted}})
			dmg_h = boosted
		if int(h.get("protect_pct", 0)) > 0:
			extra = {"payload": {"protect_pct": int(h["protect_pct"])}}
		_apply_hit(a2, t2, dmg_h, int(h["raw"]), h["skill_id"], str(h["cause"]), extra)
	# 스킬 비피해 효과(회복·보호막) — 아군 시전 순서
	for ex in extras:
		var sk2: Dictionary = ex["skill"]
		if sk2.is_empty():
			continue
		var a3: Dictionary = ex["actor"]
		if int(a3["hp"]) <= 0:
			continue
		if int(sk2["heal_coeff"]) > 0:
			var ht = select_low_hp_ratio(allies)
			if ht != null:
				var amount: int = rules.heal_amount(int(a3["a0"]), int(sk2["heal_coeff"]), int(a3["k"]), a3["terms"])
				var healed: int = mini(amount, int(ht["max_hp"]) - int(ht["hp"]))
				ht["hp"] = int(ht["hp"]) + healed
				_emit("heal", {"actor_id": a3["id"], "target_id": ht["id"], "skill_id": sk2["id"], "raw": int(sk2["heal_coeff"]),
					"hp_after": ht["hp"], "outcome": "heal", "payload": {"amount": amount, "healed": healed}})
				if _pr8 and healed > 0:
					_bus_emit("on_heal", a3["id"], ht["id"], {"amount": amount, "healed": healed, "cause": "skill"})
				_refresh_all()
		if int(sk2["shield_amount"]) > 0:
			_grant_shield(a3, int(sk2["shield_amount"]), int(sk2["shield_ticks"]), sk2["id"])
	_sim_depth -= 1
	if not _check_end():
		for ex in extras:
			var sk3: Dictionary = ex["skill"]
			if sk3.is_empty():
				continue
			var a4: Dictionary = ex["actor"]
			if int(a4["hp"]) > 0 and not finished:
				_emit_root(sk3["output_tag"], a4, null if ex["targets"].is_empty() else ex["targets"][0], sk3["id"])
	if (not reattack) and not finished:
		for ex in extras:
			var a5: Dictionary = ex["actor"]
			if int(a5["hp"]) <= 0 or str(a5.get("talent_id", "")) != "mana_affinity":
				continue
			if not bool(pr9.get("talent_links", {}).get("mana_affinity", {}).get("r1_mark", true)):
				continue
			var tg: Array = ex["targets"]
			if tg.is_empty():
				continue
			var m: Dictionary = tg[0]
			if int(m["hp"]) > 0:
				_apply_mark(a5, m, "talent:mana_affinity:r1")
	_pr9_tag = prior


# ───────────────────────── PR9-a: 자리 맞바꾸기 1회 · 조회 API ─────────────────────────

## 자리 교체 옵션 ON/OFF. OFF 로 바꿨는데 대기 중이면 [그대로 진행] 으로 닫는다.
func set_swap_enabled(v: bool) -> void:
	swap_enabled = v
	if not v and awaiting_swap:
		choose_swap_keep()


## 1라운드 종료 뒤 [그대로 진행](기본). 기회는 한 번뿐이라 다시 뜨지 않는다.
func choose_swap_keep() -> bool:
	if not awaiting_swap:
		return false
	awaiting_swap = false
	swap_prompt_done = true
	_emit("swap_decision", {"payload": {"outcome": "keep", "round": 1, "cycle": round_cycle}})
	return true


## 1라운드 종료 뒤 아군 2명 자리 맞바꾸기(전투당 1회). 무기·장신구·체력은 그대로, 슬롯·줄 보정·동적 스탯만 다시 계산한다.
func choose_swap_positions(id_a: String, id_b: String) -> Dictionary:
	if not awaiting_swap:
		return {"ok": false, "error": "swap_not_available"}
	if id_a == id_b:
		return {"ok": false, "error": "same_unit"}
	var ua: Dictionary = get_unit(id_a)
	var ub: Dictionary = get_unit(id_b)
	if ua.is_empty() or ub.is_empty() or ua["team"] != "ally" or ub["team"] != "ally":
		return {"ok": false, "error": "bad_unit"}
	if int(ua["hp"]) <= 0 or int(ub["hp"]) <= 0:
		return {"ok": false, "error": "dead_unit"}
	var sa: String = str(ua["slot_id"])
	var sb: String = str(ub["slot_id"])
	_swap_unit_slot(ua, sb)
	_swap_unit_slot(ub, sa)
	allies.sort_custom(func(x, y): return int(x["index"]) < int(y["index"]))
	_pr9_recompute_position(ua)
	_pr9_recompute_position(ub)
	swap_used = true
	swap_prompt_done = true
	awaiting_swap = false
	_pr9_update_protect()
	_emit("swap_decision", {"actor_id": id_a, "target_id": id_b, "payload": {"outcome": "swap", "a": id_a, "b": id_b,
		"slot_a": sb, "slot_b": sa, "round": 1, "cycle": round_cycle}})
	return {"ok": true, "slot_a": sb, "slot_b": sa}


func _swap_unit_slot(u: Dictionary, slot_id: String) -> void:
	var sd: Dictionary = slot_defs[slot_id]
	u["slot_id"] = slot_id
	u["index"] = int(sd["index"])
	u["col"] = int(sd["col"])
	u["row"] = int(sd["row"])
	u["row_kind"] = slot_id.substr(0, 1)


## 자리 이동 뒤 줄 보정(row_out·받는 피해·스킬 보너스)과 동적 스탯(성향·고립 등)을 새 슬롯 기준으로 다시 계산.
func _pr9_recompute_position(u: Dictionary) -> void:
	if int(u["hp"]) <= 0:
		return
	var rm: Dictionary = rules.row_mods(str(u["class_id"]), str(u["row_kind"]), str(u["weapon_id"]))
	var terms: Dictionary = u["terms"]
	terms["row_in"] = int(rm["incoming_add"])
	terms["row_period"] = int(rm["period_add"])
	terms["row_skill"] = rules.row_weapon_skill_bonus(str(u["class_id"]), str(u["row_kind"]), str(u["weapon_id"]))
	u["row_out"] = int(rm["out_pct"])
	u["row_in"] = int(rm["incoming_add"])
	u["row_period"] = int(rm["period_add"])
	u["warn"] = bool(rm["warn"])
	u["skill_extra"] = rules.skill_extra(terms)
	var by_slot: Dictionary = _allies_by_slot()
	syn.apply_dynamic(u, syn.alive_neighbor_count(str(u["slot_id"]), by_slot), tick < int(u.get("rage_until", 0)))


## 클릭 정보 카드용: 선택한 유닛의 공격 타이밍·대상 우선순위·보호 효과·예상 대상(순수 조회).
func pr9_info(unit_id: String) -> Dictionary:
	var u: Dictionary = get_unit(unit_id)
	if u.is_empty():
		return {}
	var out: Dictionary = {"id": unit_id, "team": str(u["team"]), "alive": int(u["hp"]) > 0, "slot": str(u["slot_id"]),
		"round": round_no, "cycle": round_cycle, "protect_pct": int(u.get("protect_pct", 0)),
		"charged": bool(u.get("charged", false)), "shield_protect_pct": int(pr9.get("shield_protect_pct", 0)),
		"shield_protect_active": _pr9_shield_active(), "target_ids": expected_target_ids(unit_id)}
	if u["team"] == "ally":
		var w: String = str(u.get("weapon_id", ""))
		out["weapon_id"] = w
		out["role_id"] = str(u.get("class_id", ""))
		out["priority"] = "BACK" if (_pr9 and w == "bow") else "FRONT"
		out["timing_key"] = "pr9_timing_" + w if _pr9 else ""
		out["is_shield_front"] = (w == "shield" and str(u["row_kind"]) == "F")
		out["skill_ready"] = tick >= int(u.get("next_skill", 0))
		out["talent_id"] = str(u.get("talent_id", ""))
	else:
		out["enemy_id"] = str(u.get("enemy_id", ""))
		out["priority"] = str(u.get("basic_target", "FRONT"))
		out["weapon_id"] = ""
		out["timing_key"] = "pr9_timing_enemy"
	return out


## 선택한 유닛의 최초 예상 공격 대상 id 목록(화살표용). 활은 후열 우선, 나머지 아군은 전열 우선.
func expected_target_ids(unit_id: String) -> Array:
	var u: Dictionary = get_unit(unit_id)
	if u.is_empty() or int(u["hp"]) <= 0:
		return []
	var picked: Array = []
	if u["team"] == "ally":
		var mode: String = str(u.get("basic_target", "FRONT"))
		if _pr9 and str(u.get("weapon_id", "")) == "bow":
			mode = "BACK"
		picked = select_targets_pr8(int(u["row"]), mode, enemies) if _pr8 else select_targets(int(u["row"]), mode, enemies)
	else:
		picked = select_targets(int(u["row"]), str(u.get("basic_target", "FRONT")), allies)
	var out: Array = []
	for t in picked:
		out.append(t["id"])
	return out
