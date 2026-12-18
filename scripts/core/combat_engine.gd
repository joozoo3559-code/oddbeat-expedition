extends RefCounted
## 《엇박자 원정대》 Phase 1 — 결정론적 전투 엔진 골격 (Godot 4.3 · GDScript)
##
## · 50ms 고정 논리 틱(20틱/초). 화면 Node·프레임률·연출 시간을 전혀 모른다.
## · 모든 규칙은 data/phase1_data.json 에서 읽는다(데이터 주도).
## · 화면(UI)은 step_tick() 뒤의 events[] 만 소비한다.
## · PHASE1-SPEC.md / PHASE1-VERIFY.py(참조 시뮬레이터)와 같은 결과를 목표로 1:1 이식했다.
##
## 사용 예:
##   var engine := CombatEngine.new()
##   engine.setup(phase1_data, 1, 42, [{"id":"A","slot":"F2","class_id":"W","weapon_id":"S","personality_id":"sensitive","rank":0}])
##   while not engine.finished:
##       engine.step_tick()
##   var r := engine.get_result()

const DataLoader = preload("res://scripts/core/data_loader.gd")
const RelaySystem = preload("res://scripts/core/relay_system.gd")

const SLOTS: Array = ["F1", "F2", "F3", "B1", "B2", "B3"]
const SLOT_INDEX := {"F1": 0, "F2": 1, "F3": 2, "B1": 3, "B2": 4, "B3": 5}

# ---- 고정 데이터(설정 시 채움) ----
var data: Dictionary = {}
var balance: Dictionary = {}
var labels: Dictionary = {}
var tags: Dictionary = {}
var standard_weapon: Dictionary = {}
var weapon_kind_label: Dictionary = {}
var classes_by_id: Dictionary = {}
var weapons_by_id: Dictionary = {}
var skills_by_id: Dictionary = {}
var personalities_by_id: Dictionary = {}
var enemies_by_id: Dictionary = {}
var origins_by_id: Dictionary = {}
var traits_by_id: Dictionary = {}
var regions_by_id: Dictionary = {}
var cards_by_id: Dictionary = {}
var encounters: Array = []

# ---- 현재 전투 상태 ----
var stage_idx: int = 1
var encounter: Dictionary = {}
var region: Dictionary = {}
var hazard: Dictionary = {}
var origin: Dictionary = {}
var hazard_enabled: bool = false
var hazard_first_warn_tick: int = 0
var origin_enabled: bool = true
var combat_seed: int = 0
var rng_state: int = 0
var tick: int = 0
var finished: bool = false
var result: String = ""

var heroes: Array = []      # 아군 Dictionary 배열 (A, B, C ...)
var enemies: Array = []     # 적 Dictionary 배열 (E1, E2 ...)
var pending: Array = []     # 예약 충격 [{due_tick, source_kind, source_id, target_ids, damage}]
var events: Array = []      # 마지막 step_tick() 한 틱의 연출용 이벤트
var log_lines: Array = []   # 개발용 텍스트 로그

# ---- 집계 지표 ----
var next_event_id: int = 1
var next_chain_id: int = 1
var nom: int = 0
var actual: int = 0
var in_nom: int = 0
var in_actual: int = 0
var absorbed: int = 0
var react_dmg: int = 0
var reactions: int = 0
var max_chain: int = 0
var shield_grants: int = 0

var _relay: RelaySystem = null


func _init() -> void:
	_relay = RelaySystem.new()


# ============================================================
# 준비
# ============================================================

## 데이터 로드와 색인까지 한 번에. 여러 전투를 돌릴 때 재사용한다.
func load_phase1(path: String = DataLoader.DATA_PATH) -> bool:
	var loaded: Dictionary = DataLoader.load_data(path)
	if loaded.is_empty():
		return false
	configure(loaded)
	return true


func configure(loaded_data: Dictionary) -> void:
	data = loaded_data
	balance = data.get("balance", {})
	labels = data.get("labels", {})
	tags = data.get("tags", {})
	standard_weapon = data.get("standard_weapon", {})
	weapon_kind_label = data.get("weapon_kind_label", {})
	classes_by_id = DataLoader.index_by_id(data.get("classes", []))
	weapons_by_id = DataLoader.index_by_id(data.get("weapons", []))
	skills_by_id = DataLoader.index_by_id(data.get("skills", []))
	personalities_by_id = DataLoader.index_by_id(data.get("personalities", []))
	enemies_by_id = DataLoader.index_by_id(data.get("enemies", []))
	origins_by_id = DataLoader.index_by_id(data.get("origins", []))
	traits_by_id = DataLoader.index_by_id(data.get("traits", []))
	regions_by_id = DataLoader.index_by_id(data.get("regions", []))
	cards_by_id = DataLoader.index_by_id(data.get("cards", []))
	encounters = data.get("encounters", [])


## 전투 하나를 초기화한다.
## hero_defs: [{id, slot, class_id, weapon_id, personality_id, rank, origin_id?}]
## origin_enabled=false 면 출생지(서리 지연 1초) 효과를 끈다(QA 대조군).
func setup(loaded_data: Dictionary, stage_idx_: int, combat_seed_: int, hero_defs: Array, origin_effect_enabled: bool = true) -> void:
	configure(loaded_data)
	_start_battle(stage_idx_, combat_seed_, hero_defs, origin_effect_enabled)


## 이미 configure 된 데이터로 같은 전투를 다시 시작한다(재시도·무기 교체용).
func start_battle(stage_idx_: int, combat_seed_: int, hero_defs: Array, origin_effect_enabled: bool = true) -> void:
	_start_battle(stage_idx_, combat_seed_, hero_defs, origin_effect_enabled)


func _start_battle(stage_idx_: int, combat_seed_: int, hero_defs: Array, origin_effect_enabled: bool) -> void:
	stage_idx = clampi(stage_idx_, 1, maxi(1, encounters.size()))
	encounter = encounters[stage_idx - 1] if encounters.size() >= stage_idx else {}
	region = regions_by_id.get(str(encounter.get("region_id", "frost_pass")), {})
	hazard = region.get("hazard", {})
	origin = origins_by_id.get(str(region.get("id", "frost_pass")), {})
	origin_enabled = origin_effect_enabled
	combat_seed = combat_seed_ & 0xFFFFFFFF
	rng_state = combat_seed

	var hazard_stages: Array = hazard.get("enabled_stage_indexes", [])
	hazard_enabled = bool(encounter.get("hazard_enabled", false)) and (stage_idx in hazard_stages)
	var lead: int = int(hazard.get("warning_lead_ticks", 20))
	hazard_first_warn_tick = int(hazard.get("first_impact_tick", 0)) - lead

	tick = 0
	finished = false
	result = ""
	events = []
	log_lines = []
	pending = []
	next_event_id = 1
	next_chain_id = 1
	nom = 0
	actual = 0
	in_nom = 0
	in_actual = 0
	absorbed = 0
	react_dmg = 0
	reactions = 0
	max_chain = 0
	shield_grants = 0

	heroes = []
	for i in range(hero_defs.size()):
		if i >= int(balance.get("max_party", 3)):
			break
		heroes.append(_make_hero(hero_defs[i], i))
	refresh_solo_states(false)

	enemies = []
	var enemy_list: Array = encounter.get("enemies", [])
	for i in range(enemy_list.size()):
		enemies.append(_make_enemy(enemy_list[i], i))


func _make_hero(def: Dictionary, index: int) -> Dictionary:
	var class_id: String = str(def.get("class_id", "W"))
	var weapon_id: String = str(def.get("weapon_id", str(standard_weapon.get(class_id, "S"))))
	var cls: Dictionary = classes_by_id.get(class_id, {})
	var rank: int = int(def.get("rank", 0))
	var rank_hp_pct: int = int(balance.get("rank_hp_pct", 12))
	var rank_dmg_pct: int = int(balance.get("rank_dmg_pct", 10))
	var hp0: int = int(cls.get("hp0", 100))
	var atk0: int = int(cls.get("atk0", 10))
	var max_hp: int = (hp0 * (100 + rank_hp_pct * rank)) / 100
	var skill_id: String = class_id + "-" + weapon_id
	var skill: Dictionary = skills_by_id.get(skill_id, {})
	var origin_id: String = str(def.get("origin_id", str(origin.get("id", "frost_pass"))))
	var u: Dictionary = {
		"id": str(def.get("id", "A")),
		"is_enemy": false,
		"slot": str(def.get("slot", "F1")),
		"class_id": class_id,
		"weapon_id": weapon_id,
		"skill_id": skill_id,
		"weapon_kind": weapon_kind_for(class_id, weapon_id),
		"personality_id": str(def.get("personality_id", "genius")),
		"origin_id": origin_id,
		"rank": rank,
		"max_hp": max_hp,
		"hp": max_hp,
		"atk0": atk0,
		"basic_period_ticks": int(cls.get("basic_period_ticks", 30)),
		"basic_target": str(cls.get("basic_target", "FRONT")),
		"basic_due_tick": int(cls.get("basic_period_ticks", 30)),
		"skill_due_tick": int(skill.get("cooldown_ticks", 100)),
		"ready_tick": 0,
		"shield": 0,
		"shield_expires_tick": 0,
		"next_basic_bonus": 0,
		"bonus_expires_tick": 0,
		"ko_tick": -1,
		"solo_state": "none",     # 소시오패스 표시용: none / awakened / crowded (판정은 solo_state_of 가 현재 상태로 계산)
		"solo_frenzy": false,
		"trait_ids": (def.get("trait_ids", []) as Array).duplicate(),   # 혼자 단련으로 얻은 특수 능력(데이터: traits[])
		"trait_ready_tick": 0,    # on_hurt_shield 쿨다운
		"name": str(def.get("name", str(def.get("id", "A"))))
	}
	if not cards_by_id.is_empty() and def.has("card_id"):
		var card: Dictionary = cards_by_id.get(str(def["card_id"]), {})
		if not card.is_empty():
			u["name"] = str(card.get("name", u["name"]))
	return u


func _make_enemy(entry: Dictionary, index: int) -> Dictionary:
	var enemy_id: String = str(entry.get("enemy_id", entry.get("enemy", "wolf")))
	var edef: Dictionary = enemies_by_id.get(enemy_id, {})
	var hp: int = int(edef.get("hp", 1))
	var basic: Dictionary = edef.get("basic", {})
	return {
		"id": "E%d" % (index + 1),
		"is_enemy": true,
		"enemy_id": enemy_id,
		"name": str(edef.get("name", enemy_id)),
		"slot": str(entry.get("slot", "F2")),
		"class_id": "",
		"weapon_id": "",
		"skill_id": "",
		"personality_id": "",
		"origin_id": "",
		"rank": 0,
		"max_hp": hp,
		"hp": hp,
		"atk0": int(basic.get("damage", 0)),
		"basic_period_ticks": int(basic.get("period_ticks", 50)),
		"basic_target": str(basic.get("target", "FRONT")),
		"basic_due_tick": int(basic.get("period_ticks", 50)),
		"skill_due_tick": -1,
		"ready_tick": 0,
		"shield": 0,
		"shield_expires_tick": 0,
		"next_basic_bonus": 0,
		"bonus_expires_tick": 0,
		"ko_tick": -1
	}


# ============================================================
# 정적 도우미 (UI·테스트도 같은 규칙을 묻는다)
# ============================================================

## ① 정석 무기 기본 장착: 전사=검(S), 마법사=지팡이(T), 정찰자=활(B)
func standard_weapon_for(class_id: String) -> String:
	return str(standard_weapon.get(class_id, "S"))


func weapon_kind_for(class_id: String, weapon_id: String) -> String:
	return "standard" if weapon_id == standard_weapon_for(class_id) else "variation"


func weapon_kind_label_for(class_id: String, weapon_id: String) -> String:
	var kind: String = weapon_kind_for(class_id, weapon_id)
	return str(weapon_kind_label.get(kind, ("정석" if kind == "standard" else "변칙")))


## 카드 기본 장착(시작·영입 캐릭터): 카드의 정석 무기.
func card_default_weapon(card_id: String) -> String:
	var card: Dictionary = cards_by_id.get(card_id, {})
	if card.is_empty():
		return "S"
	return standard_weapon_for(str(card.get("class_id", "W")))


func skill_of(class_id: String, weapon_id: String) -> Dictionary:
	return skills_by_id.get(class_id + "-" + weapon_id, {})


## 기본 공격 피해. 소시오패스 보정(solo_power_pct_for, 일반 성격은 100)까지 합쳐 floor 한 번.
func hero_base_damage(u: Dictionary) -> int:
	if bool(u.get("is_enemy", false)):
		return int(u.get("atk0", 0))
	var pct: int = int(balance.get("rank_dmg_pct", 10))
	return (int(u.get("atk0", 0)) * (100 + pct * int(u.get("rank", 0))) * solo_power_pct_for(u)) / 10000


func hero_skill_damage(u: Dictionary, coeff_pct: int) -> int:
	var pct: int = int(balance.get("rank_dmg_pct", 10))
	return (int(u.get("atk0", 0)) * coeff_pct * (100 + pct * int(u.get("rank", 0))) * solo_power_pct_for(u)) / 1000000


func hero_max_hp_for(class_id: String, rank: int) -> int:
	var cls: Dictionary = classes_by_id.get(class_id, {})
	var pct: int = int(balance.get("rank_hp_pct", 12))
	return (int(cls.get("hp0", 100)) * (100 + pct * rank)) / 100


func hero_skill_damage_preview(class_id: String, weapon_id: String, rank: int) -> int:
	var cls: Dictionary = classes_by_id.get(class_id, {})
	var sk: Dictionary = skill_of(class_id, weapon_id)
	var pct: int = int(balance.get("rank_dmg_pct", 10))
	if sk.is_empty():
		return 0
	return (int(cls.get("atk0", 10)) * int(sk.get("damage_coeff_pct", 100)) * (100 + pct * rank)) / 10000


# ---- 소시오패스(솔로 특화 성격) — 판정은 엔진에서만 ----
# 각성(awakened): 살아 있는 아군이 상하좌우(맨해튼 ≤1)에 한 명도 없을 때. 대각선·먼 칸은 인접이 아니다.
# 붙어 있음(crowded): 인접한 살아 있는 아군이 있을 때 → 공격 배율 하락 + 성격 반응(solo_only)에 끼지 못함.
# 광란(frenzy): 각성 중 HP가 awake_low_hp_pct% 이하 → 공격 배율 추가 · 받는 피해 비율 감소.
# 모든 수치는 personalities[].passive(데이터)에서 읽는다. 일반 성격은 passive 가 없어 영향 없음.

func passive_of(u: Dictionary) -> Dictionary:
	if bool(u.get("is_enemy", false)):
		return {}
	var pers: Dictionary = personalities_by_id.get(str(u.get("personality_id", "")), {})
	var p: Dictionary = pers.get("passive", {})
	return p


func solo_state_of(u: Dictionary) -> String:
	if passive_of(u).is_empty() or int(u.get("hp", 0)) <= 0:
		return "none"
	for o in heroes:
		if str(o["id"]) == str(u["id"]) or int(o["hp"]) <= 0:
			continue
		if slot_adjacent(str(o["slot"]), str(u["slot"])):
			return "crowded"
	return "awakened"


func solo_frenzy_of(u: Dictionary) -> bool:
	var p: Dictionary = passive_of(u)
	if p.is_empty() or solo_state_of(u) != "awakened":
		return false
	return int(u["hp"]) * 100 <= int(u["max_hp"]) * int(p.get("awake_low_hp_pct", 0))


## 공격 배율(%). 100 = 보정 없음.
func solo_power_pct_for(u: Dictionary) -> int:
	var p: Dictionary = passive_of(u)
	if p.is_empty():
		return 100
	var st: String = solo_state_of(u)
	if st == "crowded":
		return int(p.get("crowded_power_pct", 100))
	if st == "awakened":
		var pw: int = int(p.get("awake_power_pct", 100))
		if solo_frenzy_of(u):
			pw += int(p.get("awake_low_hp_power_bonus_pct", 0))
		return pw
	return 100


## 기본 공격 간격(틱). 각성 중이면 데이터의 단축 틱만큼 짧아진다.
func basic_period_for(u: Dictionary) -> int:
	var period: int = int(u.get("basic_period_ticks", 30))
	var p: Dictionary = passive_of(u)
	if not p.is_empty() and solo_state_of(u) == "awakened":
		period = maxi(1, period - int(p.get("awake_basic_period_delta_ticks", 0)))
	for tr in traits_of(u, "basic_period_delta"):
		period = maxi(1, period - int(tr.get("delta_ticks", 0)))
	return period


## 광란 중 받는 피해(정수, floor 한 번). 보호막 계산 앞에서 적용한다.
func solo_taken_damage(u: Dictionary, dmg: int) -> int:
	if solo_frenzy_of(u):
		var p: Dictionary = passive_of(u)
		return (dmg * int(p.get("awake_low_hp_taken_pct", 100))) / 100
	return dmg


## 상태가 바뀐 소시오패스만 표시용 키를 갱신하고 solo_state 이벤트를 낸다(연출 전용 · 판정 무관).
func refresh_solo_states(emit_changes: bool = true) -> void:
	for u in heroes:
		if passive_of(u).is_empty():
			continue
		var st: String = solo_state_of(u)
		var fr: bool = solo_frenzy_of(u)
		if st == str(u.get("solo_state", "none")) and fr == bool(u.get("solo_frenzy", false)):
			continue
		u["solo_state"] = st
		u["solo_frenzy"] = fr
		if emit_changes:
			emit_event({
				"type": "solo_state", "tick": tick, "unit_id": str(u["id"]),
				"state": st, "frenzy": fr,
				"power_pct": solo_power_pct_for(u), "basic_period_ticks": basic_period_for(u)
			})


# ---- 혼자 단련 특성(traits[]) — 모든 수치는 데이터. 무작위 없음(결정론) ----
# on_basic_extra_damage : 기본 공격 직후 고정 추가 피해(amount)
# on_basic_repeat       : 기본 공격 직후 같은 대상에게 기본 피해의 pct% 한 번 더(floor 한 번)
# on_kill_shield        : 적을 쓰러뜨리면(성격 반응·스킬 포함) 자신에게 보호막(amount, duration_ticks)
# on_hurt_shield        : 피해를 받고 살아남으면 보호막(amount, duration_ticks), cooldown_ticks 마다 한 번
# basic_period_delta    : 기본 공격 간격 delta_ticks 단축(최소 1틱)
func traits_of(u: Dictionary, kind: String = "") -> Array:
	var out: Array = []
	if bool(u.get("is_enemy", false)):
		return out
	for tid in u.get("trait_ids", []):
		var tr: Dictionary = traits_by_id.get(str(tid), {})
		if tr.is_empty():
			continue
		if kind == "" or str(tr.get("kind", "")) == kind:
			out.append(tr)
	return out


func _emit_trait(u: Dictionary, tr: Dictionary, target_id: String, amount: int) -> void:
	emit_event({
		"type": "trait", "tick": tick, "unit_id": str(u["id"]), "trait_id": str(tr.get("id", "")),
		"target_id": target_id, "amount": amount
	})


## 기본 공격 직후 특성(번개 · 2연타). 대상이 이미 쓰러졌으면 발동하지 않는다.
func _apply_basic_traits(u: Dictionary, target: Dictionary) -> void:
	for tr in traits_of(u):
		if int(u["hp"]) <= 0 or int(target["hp"]) <= 0:
			return
		var kind: String = str(tr.get("kind", ""))
		if kind == "on_basic_extra_damage":
			var amt: int = int(tr.get("amount", 0))
			_emit_trait(u, tr, str(target["id"]), amt)
			apply_damage(str(u["id"]), target, amt, "trait")
		elif kind == "on_basic_repeat":
			var rep_dmg: int = (hero_base_damage(u) * int(tr.get("pct", 0))) / 100
			_emit_trait(u, tr, str(target["id"]), rep_dmg)
			apply_damage(str(u["id"]), target, rep_dmg, "trait")


## 적이 쓰러졌을 때 공을 세운 대원(source_id)의 승전 방패.
func _apply_kill_traits(source_id: String) -> void:
	var src: Dictionary = get_unit(source_id)
	if src.is_empty() or bool(src.get("is_enemy", false)) or int(src["hp"]) <= 0:
		return
	for tr in traits_of(src, "on_kill_shield"):
		_emit_trait(src, tr, str(src["id"]), int(tr.get("amount", 0)))
		apply_shield(src, int(tr.get("amount", 0)), int(tr.get("duration_ticks", 0)), str(src["id"]))


## 피해를 받고 살아남은 대원의 버티기 방패(쿨다운 틱 기준).
func _apply_hurt_traits(u: Dictionary) -> void:
	if int(u["hp"]) <= 0:
		return
	for tr in traits_of(u, "on_hurt_shield"):
		if tick < int(u.get("trait_ready_tick", 0)):
			continue
		u["trait_ready_tick"] = tick + int(tr.get("cooldown_ticks", 0))
		_emit_trait(u, tr, str(u["id"]), int(tr.get("amount", 0)))
		apply_shield(u, int(tr.get("amount", 0)), int(tr.get("duration_ticks", 0)), str(u["id"]))


# ---- 준비 단계 연쇄 예상선 (UI 는 이 결과만 그린다) ----
# 배치(슬롯)·성격·무기만으로 "이어질 수 있는" 정적 연결을 계산한다.
#  · skill       : 대원의 주력 스킬 사건 → 자신 또는 상하좌우 인접 대원의 성격이 받을 수 있으면 연결
#  · personality : 성격 출력 사건 → 상하좌우 인접 다른 대원의 성격이 받을 수 있으면 연결
# 사건 대상의 실제 위치는 전투 중에 정해지므로 근사(앵커 인접)이며, 판정에는 쓰이지 않는다.
func preview_links() -> Array:
	var links: Array = []
	var alive: Array = _alive_sorted(heroes)
	for h in alive:
		var sk: Dictionary = skills_by_id.get(str(h["skill_id"]), {})
		var ev: Dictionary = sk.get("event", {})
		var tag: String = str(ev.get("tag", ""))
		if tag != "":
			var side: String = str(ev.get("team", "enemy"))
			for v in alive:
				if _preview_accepts(v, h, tag, side):
					links.append({"from_id": str(h["id"]), "to_id": str(v["id"]), "tag": tag, "source": "skill"})
	for u in alive:
		var pers: Dictionary = personalities_by_id.get(str(u["personality_id"]), {})
		var out = pers.get("output", null)
		if out == null:
			continue
		var otag: String = str(out.get("tag", ""))
		var oside: String = str(out.get("team", "ally"))
		for v in alive:
			if str(v["id"]) == str(u["id"]):
				continue
			if _preview_accepts(v, u, otag, oside):
				links.append({"from_id": str(u["id"]), "to_id": str(v["id"]), "tag": otag, "source": "personality"})
	return links


func _preview_accepts(candidate: Dictionary, anchor: Dictionary, tag: String, side: String) -> bool:
	if not slot_adjacent(str(candidate["slot"]), str(anchor["slot"])):
		return false
	var pers: Dictionary = personalities_by_id.get(str(candidate["personality_id"]), {})
	if pers.is_empty():
		return false
	return _relay._accepts(self, pers, tag, side, candidate, anchor)


func slot_row(slot: String) -> int:
	var i: int = int(SLOT_INDEX.get(slot, 0))
	return 1 if i >= 3 else 0


func slot_col(slot: String) -> int:
	var i: int = int(SLOT_INDEX.get(slot, 0))
	return i % 3


## 같은 진영 상하좌우 거리 <= 1 (자기 자신 포함). 대각선 불가.
func slot_adjacent(a_slot: String, b_slot: String) -> bool:
	if not SLOT_INDEX.has(a_slot) or not SLOT_INDEX.has(b_slot):
		return false
	var d: int = absi(slot_row(a_slot) - slot_row(b_slot)) + absi(slot_col(a_slot) - slot_col(b_slot))
	return d <= 1


func slot_slot_distance(a_slot: String, b_slot: String) -> int:
	return absi(slot_row(a_slot) - slot_row(b_slot)) + absi(slot_col(a_slot) - slot_col(b_slot))


func get_unit(unit_id: String) -> Dictionary:
	for u in heroes:
		if str(u["id"]) == unit_id:
			return u
	for e in enemies:
		if str(e["id"]) == unit_id:
			return e
	return {}


func alive_heroes() -> Array:
	return _alive_sorted(heroes)


func alive_enemies() -> Array:
	return _alive_sorted(enemies)


func _alive_sorted(units: Array) -> Array:
	var out: Array = []
	for u in units:
		if int(u["hp"]) > 0:
			out.append(u)
	out.sort_custom(func(x, y): return int(SLOT_INDEX.get(str(x["slot"]), 99)) < int(SLOT_INDEX.get(str(y["slot"]), 99)))
	return out


## 대상 선택 (PHASE1-SPEC §1.2) — 결정론적.
## FRONT / BACK / FRONT_LOW / BACK_LOW / FRONT_ROW / SELF
func select_target(actor_slot: String, candidates: Array, mode: String) -> Dictionary:
	var mode_u: String = mode.to_upper()
	if mode_u == "SELF":
		for u in candidates:
			if int(u["hp"]) > 0 and str(u["slot"]) == actor_slot:
				return u
		return {}
	var live: Array = _alive_sorted(candidates)
	if live.is_empty():
		return {}
	if mode_u == "FRONT_ROW":
		return live[0]
	var want_back: bool = mode_u.begins_with("BACK")
	var low: bool = mode_u.ends_with("_LOW")
	var want_row: int = 1 if want_back else 0
	var priority: Array = []
	for u in live:
		if slot_row(str(u["slot"])) == want_row:
			priority.append(u)
	if priority.is_empty():
		priority = live.duplicate()
	var col: int = slot_col(actor_slot)
	priority.sort_custom(func(a, b):
		if low and int(a["hp"]) != int(b["hp"]):
			return int(a["hp"]) < int(b["hp"])
		var da: int = absi(slot_col(str(a["slot"])) - col)
		var db: int = absi(slot_col(str(b["slot"])) - col)
		if da != db:
			return da < db
		return int(SLOT_INDEX[str(a["slot"])]) < int(SLOT_INDEX[str(b["slot"])])
	)
	return priority[0]


## FRONT_ROW 광역: 앞줄 생존자 전부(없으면 뒷줄 전부), 슬롯 순.
func select_row_targets(actor_slot: String, candidates: Array, mode: String) -> Array:
	var mode_u: String = mode.to_upper()
	var live: Array = _alive_sorted(candidates)
	if live.is_empty():
		return []
	if mode_u == "FRONT_ROW":
		var front: Array = []
		for u in live:
			if slot_row(str(u["slot"])) == 0:
				front.append(u)
		if not front.is_empty():
			return front
		return live
	var one: Dictionary = select_target(actor_slot, live, mode_u)
	return [one] if not one.is_empty() else []


# ============================================================
# 이벤트 기록 (연출용 · 판정과 무관)
# ============================================================

func emit_event(ev: Dictionary) -> void:
	events.append(ev)


func add_log(msg: String) -> void:
	log_lines.append(msg)


# ============================================================
# 피해 · 보호막 · 강화
# ============================================================

func apply_damage(source_id: String, target: Dictionary, dmg: int, category: String) -> void:
	if target.is_empty() or int(target["hp"]) <= 0:
		return
	var dmg_in: int = dmg
	if not bool(target.get("is_enemy", false)):
		dmg = solo_taken_damage(target, dmg)
	var hp_before: int = int(target["hp"])
	var shield_before: int = int(target["shield"])
	var absorb: int = mini(shield_before, dmg)
	target["shield"] = shield_before - absorb
	var remaining: int = dmg - absorb
	var loss: int = mini(hp_before, remaining)
	target["hp"] = hp_before - loss
	var is_enemy_target: bool = bool(target.get("is_enemy", false))
	if is_enemy_target:
		nom += dmg
		actual += loss
		if category == "reaction":
			react_dmg += dmg
	else:
		in_nom += dmg
		in_actual += loss
		absorbed += absorb
	emit_event({
		"type": "damage",
		"tick": tick,
		"source_id": source_id,
		"target_id": str(target["id"]),
		"target_is_enemy": is_enemy_target,
		"nominal": dmg,
		"absorbed": absorb,
		"hp_loss": loss,
		"hp_before": hp_before,
		"hp_after": int(target["hp"]),
		"category": category,
		"reduced_by": dmg_in - dmg
	})
	if int(target["hp"]) <= 0:
		target["ko_tick"] = tick
		emit_event({"type": "ko", "tick": tick, "unit_id": str(target["id"]), "slot": str(target["slot"])})
		add_log("%.2f KO %s" % [float(tick) / 20.0, str(target["id"])])
		if is_enemy_target:
			_apply_kill_traits(source_id)
	elif not is_enemy_target and dmg > 0:
		_apply_hurt_traits(target)
	if not is_enemy_target:
		refresh_solo_states()


func apply_shield(target: Dictionary, amount: int, duration_ticks: int, source_id: String) -> void:
	if target.is_empty() or int(target["hp"]) <= 0:
		return
	# 보호막 교체 규칙: 새 부여량 >= 현재 잔량일 때만 교체 + 만료 갱신
	if amount >= int(target["shield"]):
		target["shield"] = amount
		target["shield_expires_tick"] = tick + duration_ticks
		shield_grants += amount
		emit_event({
			"type": "shield", "tick": tick, "target_id": str(target["id"]),
			"amount": amount, "expires_tick": int(target["shield_expires_tick"]),
			"source_id": source_id, "replaced": true
		})
	else:
		emit_event({
			"type": "shield_kept", "tick": tick, "target_id": str(target["id"]),
			"amount": int(target["shield"]), "source_id": source_id, "replaced": false
		})


func apply_buff(target: Dictionary, amount: int, duration_ticks: int, source_id: String) -> void:
	if target.is_empty() or int(target["hp"]) <= 0:
		return
	target["next_basic_bonus"] = amount
	target["bonus_expires_tick"] = tick + duration_ticks
	emit_event({
		"type": "buff", "tick": tick, "target_id": str(target["id"]),
		"amount": amount, "expires_tick": int(target["bonus_expires_tick"]),
		"source_id": source_id
	})


# ============================================================
# 전투 틱 처리 (PHASE1-SPEC §3.4)
# ============================================================

## 한 틱(50ms)을 진행한다. 진행했으면 true, 이미 끝났으면 false.
## 이번 틱에 일어난 연출용 사건은 events[] 에 담긴다(호출 전에 비워짐).
func step_tick() -> bool:
	if finished:
		return false
	if tick >= int(balance.get("timeout_ticks", 1200)):
		_finish("TIMEOUT")
		return false

	tick += 1
	events = []

	# 1) 만료된 보호막/강화 제거 (tick 시작)
	for u in heroes:
		_expire_unit(u)
	for e in enemies:
		_expire_unit(e)
	refresh_solo_states()

	# 2) 환경(서리) 경고: 열을 시드로 결정, 생존 대상 고정, 20틱 뒤 충격 예약
	if hazard_enabled and not hazard.is_empty():
		var h_period: int = int(hazard.get("period_ticks", 240))
		if tick >= hazard_first_warn_tick and (tick - hazard_first_warn_tick) % h_period == 0:
			_do_hazard_warning()

	# 3) 적 특수 공격 예고 (1초 전) — 대상 고정
	for e in _alive_sorted(enemies):
		_do_enemy_warning_if_due(e)

	# 4) 이번 틱에 예약된 충격/특수 공격 처리 (삽입 순서 = 환경 먼저, 그 다음 적 슬롯 순)
	var due: Array = []
	var remaining: Array = []
	for p in pending:
		if int(p["due_tick"]) == tick:
			due.append(p)
		else:
			remaining.append(p)
	pending = remaining
	for p in due:
		_process_due_impact(p)
		if _check_terminal():
			return true

	# 5) 아군 슬롯 순: 기본 공격(먼저) → 주력 스킬(모든 반응까지 즉시)
	for u in _alive_sorted(heroes):
		if int(u["hp"]) <= 0:
			continue
		if tick >= int(u["basic_due_tick"]):
			var btarget: Dictionary = select_target(str(u["slot"]), enemies, str(u["basic_target"]))
			if not btarget.is_empty():
				var dmg: int = hero_base_damage(u) + int(u["next_basic_bonus"])
				u["next_basic_bonus"] = 0
				emit_event({
					"type": "basic_cast", "tick": tick, "actor_id": str(u["id"]),
					"target_id": str(btarget["id"]), "bonus": dmg - hero_base_damage(u)
				})
				apply_damage(str(u["id"]), btarget, dmg, "basic")
				_apply_basic_traits(u, btarget)
				u["basic_due_tick"] = tick + basic_period_for(u)
			if _check_terminal():
				return true
		if tick >= int(u["skill_due_tick"]):
			var sk: Dictionary = skills_by_id.get(str(u["skill_id"]), {})
			if not sk.is_empty():
				var starget: Dictionary = select_target(str(u["slot"]), enemies, str(sk.get("target", "FRONT")))
				if not starget.is_empty():
					emit_event({
						"type": "skill_cast", "tick": tick, "actor_id": str(u["id"]),
						"target_id": str(starget["id"]), "skill_id": str(u["skill_id"]),
						"weapon_kind": str(u["weapon_kind"])
					})
					var hits: int = int(sk.get("hit_count", 1))
					for _h in range(hits):
						if int(starget["hp"]) > 0:
							apply_damage(str(u["id"]), starget, hero_skill_damage(u, int(sk.get("damage_coeff_pct", 100))), "skill")
					for ef in sk.get("effects", []):
						if str(ef.get("type", "")) == "shield_self" and int(u["hp"]) > 0:
							apply_shield(u, int(ef.get("amount", 0)), int(ef.get("duration_ticks", 0)), str(u["id"]))
					var ev: Dictionary = sk.get("event", {})
					var ev_tag: String = str(ev.get("tag", ""))
					var ev_team: String = str(ev.get("team", "enemy"))
					if ev_tag == "P" or str(ev.get("target", "")) == "self":
						# W-T(깨부수기): 자신이 살아 있으면 공격 대상이 KO여도 P를 발행
						if int(u["hp"]) > 0:
							run_relay(ev_tag, str(u["id"]), str(u["id"]), "skill", str(u["id"]), ev_team)
					elif int(starget["hp"]) > 0:
						run_relay(ev_tag, str(u["id"]), str(starget["id"]), "skill", str(u["id"]), ev_team)
					u["skill_due_tick"] = tick + int(sk.get("cooldown_ticks", 100))
			if _check_terminal():
				return true

	# 6) 적 슬롯 순 기본 공격
	for e in _alive_sorted(enemies):
		if tick >= int(e["basic_due_tick"]):
			var edef: Dictionary = enemies_by_id.get(str(e["enemy_id"]), {})
			var basic: Dictionary = edef.get("basic", {})
			var atarget: Dictionary = select_target(str(e["slot"]), heroes, str(basic.get("target", "FRONT")))
			if not atarget.is_empty():
				emit_event({
					"type": "enemy_basic_cast", "tick": tick, "actor_id": str(e["id"]),
					"target_id": str(atarget["id"])
				})
				apply_damage(str(e["id"]), atarget, int(basic.get("damage", 0)), "enemy_basic")
				e["basic_due_tick"] = tick + int(basic.get("period_ticks", 50))
			if _check_terminal():
				return true

	# 7) 60초(1,200틱) 강제 종료
	if tick >= int(balance.get("timeout_ticks", 1200)):
		_finish("TIMEOUT")
	return true


func _expire_unit(u: Dictionary) -> void:
	if int(u["shield"]) > 0 and tick >= int(u["shield_expires_tick"]):
		u["shield"] = 0
	if int(u["next_basic_bonus"]) != 0 and tick >= int(u["bonus_expires_tick"]):
		u["next_basic_bonus"] = 0


func _roll_column() -> int:
	var mult: int = int(balance.get("rng_multiplier", 1664525))
	var inc: int = int(balance.get("rng_increment", 1013904223))
	var mask: int = int(balance.get("rng_mask", 0xFFFFFFFF))
	rng_state = (mult * rng_state + inc) & mask
	return rng_state % 3


func _do_hazard_warning() -> void:
	var col: int = _roll_column()
	var lead: int = int(hazard.get("warning_lead_ticks", 20))
	var due_tick: int = tick + lead
	var targets: Array = []
	for u in _alive_sorted(heroes):
		if slot_col(str(u["slot"])) == col:
			targets.append(u)
	var target_ids: Array = []
	for u in targets:
		target_ids.append(str(u["id"]))
	var tag: String = str(hazard.get("warning_tag", "W"))
	emit_event({
		"type": "warning", "tick": tick, "kind": "hazard",
		"source_id": str(region.get("id", "frost_pass")),
		"col": col, "target_ids": target_ids, "impact_tick": due_tick,
		"damage": int(hazard.get("damage", 0)), "tag": tag,
		"name": str(hazard.get("name", "서리 충격"))
	})
	add_log("%.2f frost warning col=%d targets=%s" % [float(tick) / 20.0, col + 1, ",".join(target_ids)])
	pending.append({
		"due_tick": due_tick, "source_kind": "hazard", "source_id": str(region.get("id", "frost_pass")),
		"target_ids": target_ids, "damage": int(hazard.get("damage", 0))
	})
	# 경고 루트: 대상 슬롯 순, 대상이 기준점 (W·아군)
	for u in targets:
		run_relay(tag, str(u["id"]), str(u["id"]), "hazard_warning", str(region.get("id", "frost_pass")), "ally")


func _do_enemy_warning_if_due(e: Dictionary) -> void:
	var edef: Dictionary = enemies_by_id.get(str(e["enemy_id"]), {})
	var sp: Dictionary = edef.get("special", {})
	if sp.is_empty():
		return
	var lead: int = int(sp.get("warning_lead_ticks", 20))
	var first_warn: int = int(sp.get("first_impact_tick", 0)) - lead
	var period: int = int(sp.get("period_ticks", 100))
	if tick < first_warn or (tick - first_warn) % period != 0:
		return
	var impact_tick: int = tick + lead
	var mode: String = str(sp.get("target", "FRONT"))
	var dmg: int = int(sp.get("damage", 0))
	# 보스 2페이즈: 예고 시점에 정해진 충격 시각이 기준 이상이면 모드/피해 변경
	for ov in sp.get("phase_overrides", []):
		if impact_tick >= int(ov.get("from_impact_tick", 0)):
			mode = str(ov.get("target", mode))
			dmg = int(ov.get("damage", dmg))
	var targets: Array = select_row_targets(str(e["slot"]), heroes, mode)
	var target_ids: Array = []
	for u in targets:
		target_ids.append(str(u["id"]))
	var tag: String = str(sp.get("warning_tag", "N"))
	emit_event({
		"type": "warning", "tick": tick, "kind": "enemy", "source_id": str(e["id"]),
		"enemy_id": str(e["enemy_id"]), "special_name": str(sp.get("name", "특수 공격")),
		"target_ids": target_ids, "impact_tick": impact_tick, "damage": dmg,
		"mode": mode, "tag": tag
	})
	add_log("%.2f %s warning impact=%.2f targets=%s" % [float(tick) / 20.0, str(e["id"]), float(impact_tick) / 20.0, ",".join(target_ids)])
	pending.append({
		"due_tick": impact_tick, "source_kind": "enemy", "source_id": str(e["id"]),
		"target_ids": target_ids, "damage": dmg
	})
	# 예고 루트: 대상별 N·아군 (친절함이 받는다)
	for u in targets:
		run_relay(tag, str(u["id"]), str(u["id"]), "enemy_warning", str(e["id"]), "ally")


func _process_due_impact(p: Dictionary) -> void:
	var source_kind: String = str(p.get("source_kind", ""))
	var source_id: String = str(p.get("source_id", ""))
	var dmg: int = int(p.get("damage", 0))
	if source_kind == "enemy":
		var src: Dictionary = get_unit(source_id)
		if src.is_empty() or int(src["hp"]) <= 0:
			return  # 예고한 적이 KO되면 예약 공격 취소, 재선택 없음
		emit_event({"type": "impact", "tick": tick, "kind": "enemy", "source_id": source_id, "target_ids": p.get("target_ids", []), "damage": dmg})
		for tid in p.get("target_ids", []):
			var u: Dictionary = get_unit(str(tid))
			if u.is_empty() or int(u["hp"]) <= 0:
				continue  # 사망한 대상 스킵, 재지정 금지
			apply_damage(source_id, u, dmg, "special")
	else:
		emit_event({"type": "impact", "tick": tick, "kind": "hazard", "source_id": source_id, "target_ids": p.get("target_ids", []), "damage": dmg})
		var origin_delay: int = int(origin.get("hazard_delay_ticks", 20))
		var other_delay: int = int(hazard.get("origin_delay_ticks", 40))
		for tid in p.get("target_ids", []):
			var u: Dictionary = get_unit(str(tid))
			if u.is_empty() or int(u["hp"]) <= 0:
				continue
			apply_damage(source_id, u, dmg, "hazard")
			if int(u["hp"]) > 0:
				var is_origin: bool = origin_enabled and str(u.get("origin_id", "")) == str(origin.get("id", ""))
				var delay: int = origin_delay if is_origin else other_delay
				u["basic_due_tick"] = int(u["basic_due_tick"]) + delay
				emit_event({"type": "delay", "tick": tick, "unit_id": str(u["id"]), "delay_ticks": delay, "is_origin": is_origin})


func _check_terminal() -> bool:
	if finished:
		return true
	# 아군 전멸 우선 LOSS, 그 다음 적 전멸 WIN
	if _alive_sorted(heroes).is_empty():
		_finish("LOSS")
		return true
	if _alive_sorted(enemies).is_empty():
		_finish("WIN")
		return true
	return false


func _finish(res: String) -> void:
	finished = true
	result = res
	emit_event({"type": "result", "tick": tick, "result": res})
	add_log("RESULT %s at %.2f" % [res, float(tick) / 20.0])


## 반응 릴레이 시작 — relay_system.gd 로 위임
func run_relay(tag: String, anchor_id: String, target_id: String, source_kind: String, source_id: String, target_team: String) -> Dictionary:
	return _relay.resolve_root(self, tag, anchor_id, target_id, source_kind, source_id, target_team)


func run_to_end() -> Dictionary:
	var guard: int = 0
	while not finished and guard < 100000:
		step_tick()
		guard += 1
	return get_result()


# ============================================================
# 결과
# ============================================================

func get_result() -> Dictionary:
	var hp_parts: Array = []
	for u in heroes:
		hp_parts.append("%s:%d/%d" % [str(u["id"]), int(u["hp"]), int(u["max_hp"])])
	var ko_parts: Array = []
	for u in heroes:
		if int(u["ko_tick"]) >= 0:
			ko_parts.append("%s:%.2f" % [str(u["id"]), float(u["ko_tick"]) / 20.0])
	for e in enemies:
		if int(e["ko_tick"]) >= 0:
			ko_parts.append("%s:%.2f" % [str(e["id"]), float(e["ko_tick"]) / 20.0])
	var eh_parts: Array = []
	for e in enemies:
		eh_parts.append("%s:%d" % [str(e["id"]), int(e["hp"])])
	return {
		"result": result,
		"tick": tick,
		"t": float(tick) / 20.0,
		"hp": ",".join(hp_parts),
		"ko": ",".join(ko_parts),
		"enemy_hp": ",".join(eh_parts),
		"nom": nom,
		"actual": actual,
		"in_nom": in_nom,
		"in_actual": in_actual,
		"absorbed": absorbed,
		"react_dmg": react_dmg,
		"reactions": reactions,
		"max_chain": max_chain
	}
