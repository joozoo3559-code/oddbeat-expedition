extends RefCounted
## 원정 루프 규칙: 준비(PREP) → 전투(BATTLE) → 보상(REWARD) → … → 원정 성공/실패
##
## · 전투 판정은 combat_engine.gd 가 한다. 이 파일은 "전투 사이"의 규칙(자리 이동 · 무기 보유함 ·
##   보상 후보 추첨 · 영입/단련)만 다룬다. Node · SceneTree · 프레임을 모른다(UI 는 읽기만).
## · 모든 수치는 data/phase1_data.json (balance / expedition / traits) 에서 읽는다.
## · 후보 추첨은 전투 RNG 와 분리된 별도 LCG 스트림(정수 · 결정론). 같은 run_seed → 같은 후보.
##     특성  seed = (run_seed*rng_multiplier + trait_seed_const + trait_seed_step*stage) & mask
##     전리품 seed = (run_seed*rng_multiplier + loot_seed_const  + combat_seed_step*stage) & mask
##     영입  seed = (run_seed*order_seed_mult + prep_seed_const  + combat_seed_step*stage) & mask
##   추첨은 Fisher–Yates(LCG 상위 비트 사용). 전투 씨앗은 combat_seed() 하나뿐이다.

const DataLoader = preload("res://scripts/core/data_loader.gd")

const SLOTS: Array = ["F1", "F2", "F3", "B1", "B2", "B3"]
const HERO_IDS: Array = ["A", "B", "C"]

const PHASE_PREP := "PREP"
const PHASE_BATTLE := "BATTLE"
const PHASE_REWARD := "REWARD"
const PHASE_VICTORY := "VICTORY"
const PHASE_DEFEAT := "DEFEAT"

var data: Dictionary = {}
var balance: Dictionary = {}
var cfg: Dictionary = {}
var cards_by_id: Dictionary = {}
var traits_by_id: Dictionary = {}
var classes_by_id: Dictionary = {}

var run_seed: int = 42
var stage_idx: int = 1
var phase: String = PHASE_PREP
var party: Array = []          # [{id, card_id, name, class_id, personality_id, weapon_id, slot, rank, trait_ids}]
var stash: Array = []          # 보유 전리품 무기 id (중복 가능). 정석 무기는 무한이라 여기 없다.
var offers: Dictionary = {}    # {loot:[weapon ids], recruits:[card ids], traits:[trait ids]}
var loot_resolved: bool = false
var growth_done: bool = false
var growth_note: String = ""
var last_result: String = ""
var stages_cleared: int = 0


func _init(loaded_data: Dictionary = {}) -> void:
	if not loaded_data.is_empty():
		configure(loaded_data)


func configure(loaded_data: Dictionary) -> void:
	data = loaded_data
	balance = data.get("balance", {})
	cfg = data.get("expedition", {})
	cards_by_id = DataLoader.index_by_id(data.get("cards", []))
	traits_by_id = DataLoader.index_by_id(data.get("traits", []))
	classes_by_id = DataLoader.index_by_id(data.get("classes", []))


func final_stage() -> int:
	return (data.get("encounters", []) as Array).size()


# ============================================================
# 새 원정
# ============================================================

func new_run(seed_value: int) -> void:
	run_seed = seed_value & int(balance.get("rng_mask", 0xFFFFFFFF))
	stage_idx = 1
	phase = PHASE_PREP
	party = []
	stash = []
	offers = {}
	loot_resolved = false
	growth_done = false
	growth_note = ""
	last_result = ""
	stages_cleared = 0
	for entry in cfg.get("start_party", []):
		add_card_to_party(str(entry.get("card_id", "")), str(entry.get("slot", "")))


## 전투 씨앗: (run_seed + 1009 * (stage_idx - 1)) & 0xFFFFFFFF  (준비/영입/특성 RNG 와 별개)
func combat_seed() -> int:
	return (run_seed + int(balance.get("combat_seed_step", 1009)) * (stage_idx - 1)) & int(balance.get("rng_mask", 0xFFFFFFFF))


func standard_weapon_for(class_id: String) -> String:
	return str(data.get("standard_weapon", {}).get(class_id, "S"))


## 카드 → 파티 합류. 정석 무기 기본 장착(①). 자리가 비어 있지 않으면 채우기 순서대로 첫 빈칸.
func add_card_to_party(card_id: String, slot: String = "") -> bool:
	var card: Dictionary = cards_by_id.get(card_id, {})
	if card.is_empty() or party.size() >= int(balance.get("max_party", 3)):
		return false
	var use_slot: String = slot if (slot in SLOTS and hero_index_at(slot) < 0) else first_empty_slot()
	if use_slot == "":
		return false
	var hid: String = ""
	for cand in HERO_IDS:
		if hero_index_by_id(str(cand)) < 0:
			hid = str(cand)
			break
	if hid == "":
		return false
	var class_id: String = str(card.get("class_id", "W"))
	party.append({
		"id": hid, "card_id": card_id, "name": str(card.get("name", card_id)),
		"class_id": class_id, "personality_id": str(card.get("personality_id", "genius")),
		"weapon_id": standard_weapon_for(class_id), "slot": use_slot, "rank": 0, "trait_ids": []
	})
	return true


func first_empty_slot() -> String:
	for s in cfg.get("ally_slot_fill_order", SLOTS):
		if hero_index_at(str(s)) < 0:
			return str(s)
	return ""


func hero_index_at(slot: String) -> int:
	for i in range(party.size()):
		if str(party[i]["slot"]) == slot:
			return i
	return -1


func hero_index_by_id(hero_id: String) -> int:
	for i in range(party.size()):
		if str(party[i]["id"]) == hero_id:
			return i
	return -1


## 엔진 setup()/start_battle() 에 넘길 대원 정의(복사본).
func hero_defs() -> Array:
	var out: Array = []
	for h in party:
		var d: Dictionary = (h as Dictionary).duplicate(true)
		out.append(d)
	return out


# ============================================================
# 준비 단계: 자리 이동 / 맞교환 · 무기 장착
# ============================================================

## from_slot 의 대원을 to_slot 으로. 빈 칸이면 "move", 다른 대원이 있으면 "swap", 아니면 "none".
func move_hero(from_slot: String, to_slot: String) -> String:
	if phase != PHASE_PREP or from_slot == to_slot:
		return "none"
	if not (from_slot in SLOTS) or not (to_slot in SLOTS):
		return "none"
	var i: int = hero_index_at(from_slot)
	if i < 0:
		return "none"
	var j: int = hero_index_at(to_slot)
	if j < 0:
		party[i]["slot"] = to_slot
		return "move"
	party[i]["slot"] = to_slot
	party[j]["slot"] = from_slot
	return "swap"


## 비정석 무기를 끼고 있는 대원 수(해당 무기 종류) — 보관함 사본을 하나씩 쓴다.
func stash_copies_used(weapon_id: String, except_idx: int = -1) -> int:
	var n: int = 0
	for i in range(party.size()):
		if i == except_idx:
			continue
		var h: Dictionary = party[i]
		if str(h["weapon_id"]) == weapon_id and weapon_id != standard_weapon_for(str(h["class_id"])):
			n += 1
	return n


func stash_count(weapon_id: String) -> int:
	var n: int = 0
	for w in stash:
		if str(w) == weapon_id:
			n += 1
	return n


## 이 대원이 지금 끼울 수 있는 무기: 자기 정석 무기(무한) + 보관함에 남은 사본이 있는 무기.
func can_equip(hero_idx: int, weapon_id: String) -> bool:
	if hero_idx < 0 or hero_idx >= party.size():
		return false
	var h: Dictionary = party[hero_idx]
	if str(h["weapon_id"]) == weapon_id:
		return true
	if weapon_id == standard_weapon_for(str(h["class_id"])):
		return true
	return stash_count(weapon_id) - stash_copies_used(weapon_id, hero_idx) > 0


## 준비 단계에서만 교체할 수 있다(전투 중 금지). 성공하면 true.
func equip(hero_idx: int, weapon_id: String) -> bool:
	if phase != PHASE_PREP or not can_equip(hero_idx, weapon_id):
		return false
	party[hero_idx]["weapon_id"] = weapon_id
	return true


# ============================================================
# 단계 전환
# ============================================================

func begin_battle() -> bool:
	if phase != PHASE_PREP or party.is_empty():
		return false
	phase = PHASE_BATTLE
	return true


## 전투 결과(WIN/LOSS/TIMEOUT)를 받아 다음 단계로. 반환: 새 phase.
func report_result(result: String) -> String:
	if phase != PHASE_BATTLE:
		return phase
	last_result = result
	if result == "WIN":
		stages_cleared = stage_idx
		if stage_idx >= final_stage():
			phase = PHASE_VICTORY
		else:
			phase = PHASE_REWARD
			_make_offers()
	else:
		phase = PHASE_DEFEAT
	return phase


func can_advance() -> bool:
	return phase == PHASE_REWARD and growth_done and loot_resolved


func advance() -> bool:
	if not can_advance():
		return false
	stage_idx += 1
	phase = PHASE_PREP
	offers = {}
	loot_resolved = false
	growth_done = false
	growth_note = ""
	return true


# ============================================================
# 보상: 전리품 · 영입 · 단련
# ============================================================

func take_loot(weapon_id: String) -> bool:
	if phase != PHASE_REWARD or loot_resolved:
		return false
	if not (weapon_id in offers.get("loot", [])):
		return false
	if stash.size() >= int(balance.get("stash_capacity", 4)):
		return false
	stash.append(weapon_id)
	loot_resolved = true
	return true


func skip_loot() -> bool:
	if phase != PHASE_REWARD or loot_resolved:
		return false
	loot_resolved = true
	return true


func can_recruit() -> bool:
	return party.size() < int(balance.get("max_party", 3))


func recruit(card_id: String) -> bool:
	if phase != PHASE_REWARD or growth_done or not can_recruit():
		return false
	if not (card_id in offers.get("recruits", [])):
		return false
	if not add_card_to_party(card_id):
		return false
	growth_done = true
	growth_note = str(cards_by_id.get(card_id, {}).get("name", card_id))
	return true


func leader_index() -> int:
	return 0


## 혼자 단련: 대장에게 특수 능력 1개 + 단련 +train_rank_gain (rank_max 한도).
func train(trait_id: String) -> bool:
	if phase != PHASE_REWARD or growth_done or party.is_empty():
		return false
	if not (trait_id in offers.get("traits", [])):
		return false
	var h: Dictionary = party[leader_index()]
	(h["trait_ids"] as Array).append(trait_id)
	h["rank"] = mini(int(balance.get("rank_max", 4)), int(h["rank"]) + int(cfg.get("train_rank_gain", 1)))
	growth_done = true
	growth_note = str(traits_by_id.get(trait_id, {}).get("name", trait_id))
	return true


# ---- 후보 추첨 (결정론 · 전투 RNG 와 분리) ----

func _mask() -> int:
	return int(balance.get("rng_mask", 0xFFFFFFFF))


func trait_seed(stage: int) -> int:
	return (run_seed * int(balance.get("rng_multiplier", 1664525)) + int(balance.get("trait_seed_const", 0)) + int(balance.get("trait_seed_step", 0)) * stage) & _mask()


func loot_seed(stage: int) -> int:
	return (run_seed * int(balance.get("rng_multiplier", 1664525)) + int(balance.get("loot_seed_const", 0)) + int(balance.get("combat_seed_step", 1009)) * stage) & _mask()


func recruit_seed(stage: int) -> int:
	return (run_seed * int(balance.get("order_seed_mult", 1)) + int(balance.get("prep_seed_const", 0)) + int(balance.get("combat_seed_step", 1009)) * stage) & _mask()


## Fisher–Yates 섞기. LCG 한 걸음마다 상위 비트(>>8)로 위치를 고른다.
func shuffled(pool: Array, seed_value: int) -> Array:
	var arr: Array = pool.duplicate()
	var mult: int = int(balance.get("rng_multiplier", 1664525))
	var inc: int = int(balance.get("rng_increment", 1013904223))
	var st: int = (mult * (seed_value & _mask()) + inc) & _mask()   # 시드 섞기 1걸음
	for i in range(arr.size() - 1, 0, -1):
		st = (mult * st + inc) & _mask()
		var j: int = (st >> 8) % (i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
	return arr


func draw_trait_candidates(stage: int) -> Array:
	var owned: Array = []
	if not party.is_empty():
		owned = party[leader_index()].get("trait_ids", [])
	var pool: Array = []
	for t in data.get("traits", []):
		if not (str(t["id"]) in owned):
			pool.append(str(t["id"]))
	return shuffled(pool, trait_seed(stage)).slice(0, int(cfg.get("trait_choices", 3)))


## 전리품: 이 전투의 보상 무기(데이터) + 나머지 무기 중 무작위로 채움(최대 loot_choices).
func draw_loot_candidates(stage: int) -> Array:
	var encs: Array = data.get("encounters", [])
	var out: Array = []
	var main_w = encs[stage - 1].get("reward_weapon_id", null) if stage >= 1 and stage <= encs.size() else null
	if main_w != null:
		out.append(str(main_w))
	var rest: Array = []
	for w in data.get("weapons", []):
		if str(w["id"]) != str(main_w):
			rest.append(str(w["id"]))
	for w in shuffled(rest, loot_seed(stage)):
		if out.size() >= int(cfg.get("loot_choices", 2)):
			break
		out.append(str(w))
	return out


## 영입 후보: 파티에 없는 카드를 섞은 뒤 같은 직업은 최대 recruit_max_same_class 장까지.
func draw_recruit_candidates(stage: int) -> Array:
	var in_party: Array = []
	for h in party:
		in_party.append(str(h["card_id"]))
	var pool: Array = []
	for c in data.get("cards", []):
		if not (str(c["id"]) in in_party):
			pool.append(str(c["id"]))
	var out: Array = []
	var per_class: Dictionary = {}
	for cid in shuffled(pool, recruit_seed(stage)):
		if out.size() >= int(cfg.get("recruit_choices", 3)):
			break
		var cl: String = str(cards_by_id[str(cid)].get("class_id", ""))
		if int(per_class.get(cl, 0)) >= int(cfg.get("recruit_max_same_class", 2)):
			continue
		per_class[cl] = int(per_class.get(cl, 0)) + 1
		out.append(str(cid))
	return out


func _make_offers() -> void:
	offers = {
		"loot": draw_loot_candidates(stage_idx),
		"recruits": draw_recruit_candidates(stage_idx) if can_recruit() else [],
		"traits": draw_trait_candidates(stage_idx)
	}
	# 보관함이 가득 차 받을 수 없으면 전리품 단계는 자동으로 끝난다.
	loot_resolved = stash.size() >= int(balance.get("stash_capacity", 4))
	growth_done = false
	growth_note = ""


# ============================================================
# 요약 (원정 끝 화면)
# ============================================================

func summary() -> Dictionary:
	var members: Array = []
	for h in party:
		var tn: Array = []
		for tid in h.get("trait_ids", []):
			tn.append(str(traits_by_id.get(str(tid), {}).get("name", tid)))
		members.append({
			"id": str(h["id"]), "name": str(h["name"]), "class_id": str(h["class_id"]),
			"rank": int(h["rank"]), "weapon_id": str(h["weapon_id"]), "traits": tn
		})
	return {
		"outcome": phase, "stages_cleared": stages_cleared, "final_stage": final_stage(),
		"stage_idx": stage_idx, "last_result": last_result, "members": members, "stash": stash.duplicate()
	}
