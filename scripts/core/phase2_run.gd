extends RefCounted
## Phase 2 런 루프·보상·영구 성장·저장 (PHASE2-CORE-RULES-SPEC §3.6, §4.1~4.2, §6.2, §9.2) — PR3
##
## - Node/SceneTree/delta 를 모르는 순수 로직(헤드리스). 파일 입출력은 save_state/load_state 두 곳뿐.
## - 수치·표시 문구는 전부 phase2_data.json 에서 읽는다. 난수는 phase2_rng.gd(xorshift32) 3개 스트림(start/recruit/loot).
## - 모든 변경 함수는 profile / run Dictionary 를 제자리에서 고치고 {ok, errors, ...} 를 돌려준다.
##   오류 코드: META_INSUFFICIENT · META_IN_RUN · REWARD_ALREADY_CLAIMED · REPLAY_REV_MISMATCH · PREPARE_BAD_SLOTS ·
##   RUN_BAD_STATE · DATA_RANGE · DATA_BAD_ENUM · DATA_MISSING_REF (스펙 §9.3 예시 코드 + RUN_BAD_STATE).
##
## 단계(phase): START_DRAFT → PREPARE → BATTLE → REWARD(LOOT → RECRUIT_OR_TRAIN) → PREPARE … → END
##
## run:     {run_id, seed, rules_revision, mode_id, e, phase, roster, slots, cleared_count, meta_snapshot,
##           rng_states, rng_counts, pending_loot, pending_candidates, reward_step, loot_reroll_remaining, settled,
##           (추가) next_unit_serial, combat_seed, outcome, shard_gained,
##           (PR4a) coins(한정 동전·런 안에서만), rerolls_used(이번 보상 리롤 횟수), (PR6) forge_used(이번 여관 장비 강화 횟수)}
## unit:    {entity_id, race_id, class_id, personality_id, k, gear:{weapon_id, xp, options:{sword,bow,staff,shield}}}
## profile: {profile_version, shard, upgrades:{…6종}, next_run_serial, last_settled_run_id, (PR4a) node_ranks:{신규 5노드}}
##
## PR4a: 3갈래 노드 트리(meta.node_tree) · 여관 상점(tavern: 동전·판매·리롤·잭팟) · 파티 4→5명 해금.
##   추가 오류 코드: NODE_LOCKED(선행 노드 미해금) · COIN_INSUFFICIENT(동전 부족)

const CoreRules = preload("res://scripts/core/phase2_core_rules.gd")
const Rng = preload("res://scripts/core/phase2_rng.gd")
const Synergy = preload("res://scripts/core/phase2_synergy.gd")
const Preview = preload("res://scripts/core/phase2_preview.gd")
const Runner = preload("res://scripts/core/phase2_combat_runner.gd")
const Validator = preload("res://scripts/core/phase2_data_validator.gd")

const PROFILE_VERSION: int = 2   # 2 = node_ranks 추가(1 은 불러올 때 0 으로 이전)
const MASK32: int = 0xffffffff
const COMBAT_SEED_MUL: int = 2654435761   # 전투 씨앗 파생용 곱(Knuth) — 파생식 자체는 코드 규약, 수치 규칙 아님

const PHASES: Array = ["START_DRAFT", "PREPARE", "BATTLE", "REWARD", "END", "BOSS_CHOICE"]
const REWARD_STEPS: Array = ["NONE", "LOOT", "RECRUIT_OR_TRAIN", "DONE"]
const STREAMS: Array = ["start", "recruit", "loot"]
const OUTCOMES: Array = ["WIN", "LOSS", "TIMEOUT", "ESCAPE", "ABANDON"]
const MODE_REPLACE: String = "replace"
const MODE_ABSORB: String = "absorb"
const MODE_SELL: String = "sell"

var data: Dictionary = {}
var rules                       # CoreRules
var syn                         # Synergy (욕심쟁이 훅·활성 성향)
var pv                          # Preview (자동 배치·줄 불리 미리보기)
var ui_text: Dictionary = {}
var upgrades: Array = []        # meta.upgrades (데이터 순서)
var upgrade_by_id: Dictionary = {}
var slot_ids: Array = []        # 슬롯 index 오름차순
var weapon_ids: Array = []      # 데이터 순서 [sword,bow,staff,shield]
var _pool: Array = []           # 후보 풀(384 튜플)
var _mode_by_id: Dictionary = {}
var _enc_by_id: Dictionary = {}
var _region_by_id: Dictionary = {}
var tavern: Dictionary = {}               # 여관 상점 수치(데이터)
var node_defs: Array = []                 # meta.node_tree.nodes (데이터 순서)
var node_by_id: Dictionary = {}
var new_node_ids: Array = []              # 기존 6종이 아닌 신규 노드(랭크 저장처 = profile.node_ranks)


func _init(d: Dictionary) -> void:
	data = d
	rules = CoreRules.new(d)
	syn = Synergy.new(d, rules)
	pv = Preview.new(d)
	ui_text = d.get("ui_text", {})
	upgrades = d["meta"]["upgrades"]
	for u in upgrades:
		upgrade_by_id[str(u["id"])] = u
	var by_index: Array = []
	by_index.resize(d["slots"].size())
	for s in d["slots"]:
		by_index[int(s["index"])] = str(s["id"])
	slot_ids = by_index
	for w in d["weapons"]:
		weapon_ids.append(str(w["id"]))
	for m in d["modes"]:
		_mode_by_id[str(m["id"])] = m
	for e in d["encounters"]:
		_enc_by_id[str(e["id"])] = e
	for r in d["regions"]:
		_region_by_id[str(r["id"])] = r
	tavern = d["tavern"]
	node_defs = d["meta"]["node_tree"]["nodes"]
	for nd in node_defs:
		node_by_id[str(nd["id"])] = nd
		if not upgrade_by_id.has(str(nd["id"])):
			new_node_ids.append(str(nd["id"]))
	_pool = build_pool()


static func _err(code: String, path: String, id: String, msg: String) -> Dictionary:
	return {"code": code, "path": path, "id": id, "message": msg}


static func _fail(code: String, path: String, id: String, msg: String) -> Dictionary:
	return {"ok": false, "errors": [_err(code, path, id, msg)]}


# ───────────────────────── 프로필 · 영구 성장 §4.2 ─────────────────────────

func new_profile() -> Dictionary:
	var ups: Dictionary = {}
	for u in upgrades:
		ups[str(u["id"])] = 0
	var nr: Dictionary = {}
	for id in new_node_ids:
		nr[id] = 0
	return {"profile_version": PROFILE_VERSION, "shard": 0, "upgrades": ups, "next_run_serial": 1, "last_settled_run_id": null, "node_ranks": nr}


## 구버전 프로필(node_ranks 없음)을 제자리에서 이전한다: 없으면 신규 노드 랭크 0. 이미 있으면 빠진 키만 0 으로 채운다.
func migrate_profile(p: Dictionary) -> Dictionary:
	if typeof(p.get("node_ranks", null)) != TYPE_DICTIONARY:
		p["node_ranks"] = {}
	for id in new_node_ids:
		if not p["node_ranks"].has(id):
			p["node_ranks"][id] = 0
	if typeof(p.get("profile_version", null)) == TYPE_INT and int(p["profile_version"]) < PROFILE_VERSION:
		p["profile_version"] = PROFILE_VERSION
	return p


func upgrade_rank(profile: Dictionary, id: String) -> int:
	return int(profile["upgrades"].get(id, 0))


## 다음 단계 비용. 최대 랭크면 -1.
func next_cost(profile: Dictionary, id: String) -> int:
	if not upgrade_by_id.has(id):
		return -1
	var rank: int = upgrade_rank(profile, id)
	var costs: Array = upgrade_by_id[id]["costs"]
	if rank >= int(upgrade_by_id[id]["max_rank"]) or rank >= costs.size():
		return -1
	return int(costs[rank])


## 구매 가능 여부와 이유: {ok, code, cost}. 이전 단계 선행은 랭크 순차 구매(다음 단계만 살 수 있음)로 보장된다.
func can_buy(profile: Dictionary, id: String, in_run: bool = false) -> Dictionary:
	if in_run:
		return {"ok": false, "code": "META_IN_RUN", "cost": -1}
	if not upgrade_by_id.has(id):
		return {"ok": false, "code": "DATA_MISSING_REF", "cost": -1}
	var cost: int = next_cost(profile, id)
	if cost < 0:
		return {"ok": false, "code": "DATA_RANGE", "cost": -1}   # 이미 최대 랭크
	if int(profile["shard"]) < cost:
		return {"ok": false, "code": "META_INSUFFICIENT", "cost": cost}
	return {"ok": true, "code": "", "cost": cost}


## 로비 구매. 환불·취소 없음, 음수 불가. 반환 {ok, errors, shard, rank, cost}.
func buy_upgrade(profile: Dictionary, id: String, in_run: bool = false) -> Dictionary:
	var c: Dictionary = can_buy(profile, id, in_run)
	if not c["ok"]:
		var msg: String = "구매할 수 없음"
		match str(c["code"]):
			"META_INSUFFICIENT":
				msg = "서리 조각 부족 (필요 %d, 보유 %d)" % [int(c["cost"]), int(profile["shard"])]
			"META_IN_RUN":
				msg = "원정 중에는 구매할 수 없음"
			"DATA_RANGE":
				msg = "이미 최대 랭크"
		return _fail(str(c["code"]), "profile.upgrades." + id, id, msg)
	profile["shard"] = int(profile["shard"]) - int(c["cost"])
	profile["upgrades"][id] = upgrade_rank(profile, id) + 1
	return {"ok": true, "errors": [], "shard": int(profile["shard"]), "rank": upgrade_rank(profile, id), "cost": int(c["cost"])}


# ───────────────────────── 3갈래 노드 트리 (PR4a) ─────────────────────────
## 기존 6종 노드는 id = 업그레이드 id(랭크는 profile.upgrades), 신규 5종은 profile.node_ranks. 비용·최대 랭크는 노드 데이터.
## 선행(requires): 나열된 노드가 모두 랭크 1 이상이어야 구매할 수 있다. buy_upgrade 는 PR3 계약 그대로(선행 없음).

func node_rank(profile: Dictionary, id: String) -> int:
	if upgrade_by_id.has(id):
		return upgrade_rank(profile, id)
	var nr = profile.get("node_ranks", {})
	return int(nr.get(id, 0)) if typeof(nr) == TYPE_DICTIONARY else 0


func node_max_rank(id: String) -> int:
	return int(node_by_id[id]["max_rank"]) if node_by_id.has(id) else 0


## 다음 단계 비용. 최대 랭크이거나 모르는 노드면 -1.
func node_next_cost(profile: Dictionary, id: String) -> int:
	if not node_by_id.has(id):
		return -1
	var rank: int = node_rank(profile, id)
	var costs: Array = node_by_id[id]["costs"]
	if rank >= int(node_by_id[id]["max_rank"]) or rank >= costs.size():
		return -1
	return int(costs[rank])


## 아직 해금하지 않은 선행 노드 ID 목록.
func node_missing_requires(profile: Dictionary, id: String) -> Array:
	var out: Array = []
	if not node_by_id.has(id):
		return out
	for r in node_by_id[id]["requires"]:
		if node_rank(profile, str(r)) < 1:
			out.append(str(r))
	return out


func node_label(id: String) -> String:
	return str(ui_text.get("meta_label_" + id, id))


## 구매 가능 여부: {ok, code, cost, reason}. 코드 순서: META_IN_RUN → DATA_MISSING_REF → DATA_RANGE(최대) → NODE_LOCKED → META_INSUFFICIENT.
func can_buy_node(profile: Dictionary, id: String, in_run: bool = false) -> Dictionary:
	if in_run:
		return {"ok": false, "code": "META_IN_RUN", "cost": -1, "reason": "원정 중에는 구매할 수 없음"}
	if not node_by_id.has(id):
		return {"ok": false, "code": "DATA_MISSING_REF", "cost": -1, "reason": "알 수 없는 노드"}
	var cost: int = node_next_cost(profile, id)
	if cost < 0:
		return {"ok": false, "code": "DATA_RANGE", "cost": -1, "reason": str(ui_text.get("run_max_rank", "최대 랭크"))}
	var miss: Array = node_missing_requires(profile, id)
	if not miss.is_empty():
		var names: Array = []
		for m in miss:
			names.append(node_label(str(m)))
		return {"ok": false, "code": "NODE_LOCKED", "cost": cost, "reason": str(ui_text.get("node_locked", "먼저 {n} 해금")).replace("{n}", ", ".join(names))}
	if int(profile["shard"]) < cost:
		return {"ok": false, "code": "META_INSUFFICIENT", "cost": cost, "reason": str(ui_text.get("run_short", "")).replace("{n}", str(cost))}
	return {"ok": true, "code": "", "cost": cost, "reason": ""}


## 노드 상태: "done"(최대 랭크) · "locked"(선행 미해금) · "short"(조각 부족) · "buyable".
func node_state(profile: Dictionary, id: String) -> String:
	if not node_by_id.has(id):
		return "locked"
	if node_next_cost(profile, id) < 0:
		return "done"
	if not node_missing_requires(profile, id).is_empty():
		return "locked"
	if int(profile["shard"]) < node_next_cost(profile, id):
		return "short"
	return "buyable"


## 노드 구매. 환불·취소 없음. 반환 {ok, errors, shard, rank, cost}.
func buy_node(profile: Dictionary, id: String, in_run: bool = false) -> Dictionary:
	var c: Dictionary = can_buy_node(profile, id, in_run)
	if not c["ok"]:
		return _fail(str(c["code"]), "profile.node." + id, id, str(c["reason"]))
	profile["shard"] = int(profile["shard"]) - int(c["cost"])
	if upgrade_by_id.has(id):
		profile["upgrades"][id] = upgrade_rank(profile, id) + 1
	else:
		if typeof(profile.get("node_ranks", null)) != TYPE_DICTIONARY:
			profile["node_ranks"] = {}
		profile["node_ranks"][id] = node_rank(profile, id) + 1
	return {"ok": true, "errors": [], "shard": int(profile["shard"]), "rank": node_rank(profile, id), "cost": int(c["cost"])}


## 스냅샷의 노드 랭크(기존 6종은 최상위 키, 신규는 snapshot.nodes).
func snap_rank(snapshot: Dictionary, id: String) -> int:
	if upgrade_by_id.has(id):
		return int(snapshot.get(id, 0))
	var n = snapshot.get("nodes", {})
	return int(n.get(id, 0)) if typeof(n) == TYPE_DICTIONARY else 0


## 신규 노드 효과 합(랭크 × effect[field]). 스냅샷만 읽는다 — 런 중 변하지 않는다.
func node_effect(snapshot: Dictionary, field: String) -> int:
	var t: int = 0
	for nd in node_defs:
		var ef: Dictionary = nd.get("effect", {})
		if ef.has(field):
			t += snap_rank(snapshot, str(nd["id"])) * int(ef[field])
	return t


## 업그레이드 합산 효과(스냅샷의 랭크 × 데이터 단계 효과).
func _sum_effect(ranks: Dictionary, field: String) -> int:
	var t: int = 0
	for u in upgrades:
		t += int(ranks.get(str(u["id"]), 0)) * int(u[field])
	return t


## 전투·미리보기에 넘기는 meta 인자 {meta_hp, meta_atk}(랭크).
func meta_args(run: Dictionary) -> Dictionary:
	var s: Dictionary = run["meta_snapshot"]
	return {"meta_hp": int(s.get("meta_hp", 0)), "meta_atk": int(s.get("meta_atk", 0))}


## PR9-a: 1라운드 종료 뒤 1회 자리 맞바꾸기 옵션(기본 ON).
func swap_once_of(run: Dictionary) -> bool:
	return bool(run.get("swap_once", bool(rules.pr9.get("swap_once_default", true)))) if typeof(run) == TYPE_DICTIONARY else bool(rules.pr9.get("swap_once_default", true))


## PR9-a: 옵션 켜기/끄기(준비·검증 모드·전투 상단 토글). 진행 중 전투가 있으면 러너에도 즉시 반영한다.
func set_swap_once(run: Dictionary, on: bool) -> void:
	run["swap_once"] = bool(on)


func start_candidate_count(snapshot: Dictionary) -> int:
	return int(data["constants"]["default_candidates"]) + _sum_effect(snapshot, "start_candidate_add")


func starter_choice_unlocked(snapshot: Dictionary) -> bool:
	for u in upgrades:
		if bool(u["starter_choice"]) and int(snapshot.get(str(u["id"]), 0)) > 0:
			return true
	return false


# ───────────────────────── 후보 풀 · 균등 추첨 §6.2 ─────────────────────────

## PR8-a: 고정 순서 소질 × 성향(활성만) × 무기. 활성 6성향이면 4×6×4 = 96.
## (종족·고정 직업 축은 제거 — 직업은 무기에서 파생하는 기본 역할이다.)
func build_pool() -> Array:
	var pers: Array = []
	for p in data["personalities"]:
		if bool(p.get("enabled", true)):
			pers.append(str(p["id"]))
	var out: Array = []
	for t in rules.pr8.get("talents", []):
		for p in pers:
			for w in weapon_ids:
				out.append({"talent_id": str(t["id"]), "personality_id": p, "weapon_id": w})
	return out


func pool_size() -> int:
	return _pool.size()


## PR8-b: 장신구 id 목록(데이터 순서).
func accessory_ids() -> Array:
	var out: Array = []
	for a in rules.accessories:
		out.append(str(a["id"]))
	return out


## 유닛의 현재 활성 1차 전직 id(장착 무기의 해금 전직) / 라벨.
func active_class_of(u: Dictionary) -> String:
	if not _is_pr8_unit(u):
		return ""
	return rules.active_first_class_id(u.get("unlocked_classes", []), str(u["gear"]["weapon_id"]))


func _is_pr8_unit(u: Dictionary) -> bool:
	return u.has("talent_id")


## 표시용 직업명: 활성 1차 전직이 있으면 그 이름, 없으면 무기 기본 역할의 이름.
func class_display_of(u: Dictionary) -> String:
	var cid: String = active_class_of(u)
	if cid != "":
		return str(rules.first_class_of(cid).get("label", cid))
	return str(rules.role_of_id(str(u["class_id"])).get("label", _class_label_fallback(str(u["class_id"]))))


func _class_label_fallback(cls: String) -> String:
	for c in data["classes"]:
		if str(c["id"]) == cls:
			return str(c["label"])
	return cls


## 유닛의 전직 조건 힌트 목록(이름 숨김): [{class_id, talent_id, weapon_id, mastery, req, unlocked, label, desc_key, popup_key}]
## 그 소질로 도달할 수 있는 1차 전직의 조건·진행도. class_id/label 은 해금 전 UI 에서 노출하지 않는다.
func class_hints_of(u: Dictionary) -> Array:
	var out: Array = []
	if not _is_pr8_unit(u):
		return out
	var unl: Array = u.get("unlocked_classes", [])
	var mst = u.get("mastery", {})
	for fc in rules.first_classes_for_talent(str(u["talent_id"])):
		var wid: String = str(fc["weapon_id"])
		out.append({"class_id": str(fc["id"]), "talent_id": str(fc["talent_id"]), "weapon_id": wid,
			"mastery": int(mst.get(wid, 0)) if typeof(mst) == TYPE_DICTIONARY else 0, "req": int(fc["mastery_req"]),
			"unlocked": unl.has(str(fc["id"])), "active": active_class_of(u) == str(fc["id"]),
			"label": str(fc["label"]), "desc_key": str(fc["desc_key"]), "popup_key": str(fc["popup_key"])})
	return out


## 전직 조건 텍스트(이름 숨김): 예 `마력 감응 · 검 숙련 0/2`. 해금된 전직은 `✓ 마검사 전직 — ...` (호출자가 문구 조합).
## 반환 [{unlocked, active, text, popup_key, class_id}] — text 는 data 의 pr8_class_hint 템플릿으로 만든다.
func class_hint_lines(u: Dictionary) -> Array:
	var out: Array = []
	for h in class_hints_of(u):
		var wlab: String = _label_of_list("weapons", str(h["weapon_id"]))
		var tlab: String = str(rules.talent_of(str(h["talent_id"])).get("label", ""))
		if bool(h["unlocked"]):
			var dtxt: String = str(ui_text.get(str(h["desc_key"]), ""))
			var l: String = str(ui_text.get("pr8_class_unlocked", "✓ {c} 전직 — {d}")).replace("{c}", str(h["label"])).replace("{d}", dtxt)
			var wline: String = str(ui_text.get("pr8_class_hint", "{t} · {w} 숙련 {n}/{req}")).replace("{t}", tlab).replace("{w}", wlab).replace("{n}", str(h["mastery"])).replace("{req}", str(h["req"]))
			out.append({"unlocked": true, "active": bool(h["active"]), "text": l, "condition": wline, "class_id": str(h["class_id"]), "popup_key": str(h["popup_key"])})
		else:
			var line: String = str(ui_text.get("pr8_class_hint", "{t} · {w} 숙련 {n}/{req}")).replace("{t}", tlab).replace("{w}", wlab).replace("{n}", str(h["mastery"])).replace("{req}", str(h["req"]))
			out.append({"unlocked": false, "active": false, "text": line, "condition": line, "class_id": str(h["class_id"]), "popup_key": str(h["popup_key"])})
	return out


func _label_of_list(list_key: String, id: String) -> String:
	for e in data.get(list_key, []):
		if str(e["id"]) == id:
			return str(e["label"])
	return id


## PR8-b: 승리 시 출전(배치된) 캐릭터의 1차 전직 해금 판정(마력 감응/생명 감응 + 무기 숙련 req승).
## 최초 조건 충족과 동시에 해금 — 이미 해금된 전직은 다시 넣지 않는다. 반환 [{entity_id, class_id, label, popup_key, desc_key, weapon_id}].
func check_class_unlocks(run: Dictionary) -> Array:
	var out: Array = []
	for sid in slot_ids:
		var eid = run["slots"].get(sid, null)
		if eid == null:
			continue
		var u: Dictionary = unit_of(run, str(eid))
		if u.is_empty() or not _is_pr8_unit(u):
			continue
		if not u.has("unlocked_classes") or typeof(u["unlocked_classes"]) != TYPE_ARRAY:
			u["unlocked_classes"] = []
		var mst = u.get("mastery", {})
		for fc in rules.first_classes_for_talent(str(u["talent_id"])):
			var cid: String = str(fc["id"])
			var wid: String = str(fc["weapon_id"])
			var have: int = int(mst.get(wid, 0)) if typeof(mst) == TYPE_DICTIONARY else 0
			if have >= int(fc["mastery_req"]) and not u["unlocked_classes"].has(cid):
				u["unlocked_classes"].append(cid)
				out.append({"entity_id": str(eid), "class_id": cid, "label": str(fc["label"]), "popup_key": str(fc["popup_key"]),
					"desc_key": str(fc["desc_key"]), "weapon_id": wid})
	return out


# ───────────────────────── PR8-b: 장신구 장착 · 검증 모드 ─────────────────────────

## 준비 중 장신구 장착/교체/해제. acc_id == "" 이면 해제. 가방(run.accessories)에 있는 장신구만 장착 가능(한 개는 한 명만).
func equip_accessory(run: Dictionary, entity_id: String, acc_id: String) -> Dictionary:
	if str(run["phase"]) != "PREPARE":
		return _fail("RUN_BAD_STATE", "run.phase", str(run["run_id"]), str(ui_text.get("pr8_swap_state", "준비 중에만 바꿀 수 있어요")))
	var u: Dictionary = unit_of(run, entity_id)
	if u.is_empty() or not _is_pr8_unit(u):
		return _fail("DATA_MISSING_REF", "entity_id", entity_id, "그런 대원이 없음")
	var bag: Array = _bag_of(run)
	var old: String = str(u.get("accessory_id", ""))
	if acc_id != "":
		if rules.accessory_of(acc_id).is_empty():
			return _fail("DATA_BAD_ENUM", "accessory_id", acc_id, "알 수 없는 장신구")
		if old == acc_id:
			return {"ok": true, "errors": [], "kind": "none", "accessory_id": acc_id}
		var idx: int = bag.find(acc_id)
		if idx < 0:
			return _fail("DATA_MISSING_REF", "accessories", acc_id, "가방에 없는 장신구")
		bag.remove_at(idx)
	if old != "":
		bag.append(old)
	u["accessory_id"] = acc_id
	return {"ok": true, "errors": [], "kind": "equip" if acc_id != "" else "unequip", "accessory_id": acc_id, "before": old}


## 검증 모드 전용: 무기 직접 교체(기본 역할 동기화). 검증 모드가 아니면 PR8_DISABLED.
func set_weapon_verify(run: Dictionary, entity_id: String, weapon_id: String) -> Dictionary:
	if not bool(run.get("verify", false)):
		return _fail("PR8_DISABLED", "weapon_id", entity_id, "직접 무기 변경은 검증 모드에서만")
	if str(run["phase"]) != "PREPARE":
		return _fail("RUN_BAD_STATE", "run.phase", str(run["run_id"]), "준비 중에만 바꿀 수 있어요")
	var u: Dictionary = unit_of(run, entity_id)
	if u.is_empty() or not _is_pr8_unit(u):
		return _fail("DATA_MISSING_REF", "entity_id", entity_id, "그런 대원이 없음")
	if not rules.weapons.has(weapon_id):
		return _fail("DATA_BAD_ENUM", "weapon_id", weapon_id, "알 수 없는 무기")
	u["gear"]["weapon_id"] = weapon_id
	_sync_role(u)
	return {"ok": true, "errors": [], "weapon_id": weapon_id, "class_id": str(u["class_id"])}


func _bag_of(run: Dictionary) -> Array:
	if not run.has("accessories") or typeof(run["accessories"]) != TYPE_ARRAY:
		run["accessories"] = []
	return run["accessories"]


## PR8-b: 외부 재미 검증 모드 런 — 고정 전투·고정 씨앗·고정 파티, 장신구 6종을 모두 가방에 지급. 프로필은 건드리지 않는다.
func start_verify_run(_profile = null) -> Dictionary:
	var vf: Dictionary = rules.pr8.get("verify", {})
	if vf.is_empty():
		return _fail("DATA_MISSING_REF", "pr8.verify", "", "검증 모드 설정 없음")
	var seed_v: int = norm_seed(int(vf.get("seed", 1)))
	var snap: Dictionary = {}
	for u in upgrades:
		snap[str(u["id"])] = 0
	var nodes_snap: Dictionary = {}
	for nid in new_node_ids:
		nodes_snap[nid] = 0
	snap["nodes"] = nodes_snap
	var enc_ids: Array = mode_of({"mode_id": "demo"})["encounter_ids"]
	var e_idx: int = enc_ids.find(str(vf.get("encounter_id", enc_ids[enc_ids.size() - 1])))
	if e_idx < 0:
		e_idx = enc_ids.size() - 1
	var slots: Dictionary = {}
	for sid in slot_ids:
		slots[sid] = null
	for k in vf.get("slots", {}).keys():
		var v = vf["slots"][k]
		if slots.has(str(k)):
			slots[str(k)] = str(v) if v != null else null
	var roster: Array = []
	for p in vf.get("party", []):
		var w: String = str(p["weapon_id"])
		roster.append({"entity_id": str(p["entity_id"]), "talent_id": str(p["talent_id"]), "personality_id": str(p.get("personality_id", "")),
			"class_id": rules.role_id_for_weapon(w), "k": 0, "gear": {"weapon_id": w, "xp": 0, "options": empty_options()},
			"accessory_id": "", "mastery": _zero_mastery(), "unlocked_classes": []})
	var run: Dictionary = {
		"run_id": "verify_1", "seed": seed_v, "rules_revision": str(data["rules_revision"]), "mode_id": "demo",
		"e": e_idx + 1, "phase": "PREPARE", "roster": roster, "slots": slots, "cleared_count": 0, "meta_snapshot": snap,
		"rng_states": {}, "rng_counts": {}, "pending_loot": null, "pending_candidates": [], "reward_step": "NONE",
		"loot_reroll_remaining": 0, "settled": false, "next_unit_serial": roster.size() + 1, "combat_seed": 0, "outcome": "", "shard_gained": 0,
		"coins": 0, "rerolls_used": 0, "forge_used": 0,
		"accessories": accessory_ids().duplicate(), "boss_cleared": false, "extra_floor": 0, "extra_failed": false, "verify": true,
		"verify_floor": maxi(int(vf.get("floor_level", 0)), 0), "swap_once": bool(rules.pr9.get("swap_once_default", true))}
	var salts: Dictionary = {"start": int(data["rng"]["start_salt"]), "recruit": int(data["rng"]["recruit_salt"]), "loot": int(data["rng"]["loot_salt"])}
	for name in STREAMS:
		var r = Rng.new(seed_v, int(salts[name]))
		run["rng_states"][name] = r.state
		run["rng_counts"][name] = 0
	return {"ok": true, "errors": [], "run": run}


func _zero_mastery() -> Dictionary:
	var m: Dictionary = {}
	for w in weapon_ids:
		m[w] = 0
	return m


## PR8-b: 보스 후 추가층 레벨. boss_cleared 가 아니면 0, 보스 격파 후에는 (지금까지 클리어한 추가층 + 1).
## 이 레벨이 다음 전투 적 강화(HP +25%×n · 공격력 +10%×n 누적)에 쓰인다.
func floor_level(run: Dictionary) -> int:
	if run == null:
		return 0
	if bool(run.get("verify", false)):
		return maxi(int(run.get("verify_floor", 0)), 0)
	if not bool(run.get("boss_cleared", false)):
		return 0
	return int(run.get("extra_floor", 0)) + 1


func empty_options() -> Dictionary:
	var o: Dictionary = {}
	for w in weapon_ids:
		o[w] = 0
	return o


## PR8-a 무직 용병 = 소질 1 + 성향 1 + 기본 무기 1. 직업(class_id)은 무기에서 파생한 기본 역할, 장신구칸·무기별 숙련 기록을 함께 둔다.
func make_unit(entity_id: String, tuple: Dictionary, weapon_id: String = "") -> Dictionary:
	var w: String = weapon_id if weapon_id != "" else str(tuple.get("weapon_id", ""))
	var mastery: Dictionary = {}
	for wid in weapon_ids:
		mastery[wid] = 0
	var u: Dictionary = {"entity_id": entity_id, "talent_id": str(tuple.get("talent_id", "")), "personality_id": str(tuple.get("personality_id", "")),
		"class_id": rules.role_id_for_weapon(w), "k": 0,
		"gear": {"weapon_id": w, "xp": 0, "options": empty_options()}, "accessory_id": "", "mastery": mastery}
	if str(tuple.get("name", "")) != "":
		u["name"] = str(tuple["name"])
	return u


# ───────────────────────── PR8-c: 랜덤 이름 · 단순 시작 ─────────────────────────

## PR8-c: 짧은 판타지풍 이름 풀(데이터 순서). 소질·성향·능력치와 무관하게 전용 난수로만 뽑는다.
func name_pool() -> Array:
	var out: Array = []
	for n in rules.pr8.get("name_pool", []):
		out.append(str(n))
	return out


func _name_rng(run: Dictionary):
	if run.has("name_state") and typeof(run["name_state"]) == TYPE_INT:
		var r = Rng.new(1, 0)
		r.state = int(run["name_state"])
		return r
	return Rng.new(norm_seed(int(run["seed"])), int(data["rng"].get("name_salt", 0)))


## PR8-c: 대원 후보들에게 랜덤 이름을 붙인다. 파티(roster)와 지금 후보(pending_candidates) 안에서 중복 금지.
## 이름은 전용 이름 난수(name_salt)로만 뽑아 소질·성향·무기·능력치와 무관하다. 같은 씨앗 → 같은 이름 순서.
func assign_names(run: Dictionary, units: Array, include_pending: bool = true) -> void:
	var pool: Array = name_pool()
	if pool.is_empty():
		return
	var used: Dictionary = {}
	for u in run.get("roster", []):
		var nm: String = str(u.get("name", ""))
		if nm != "":
			used[nm] = true
	if include_pending:
		for c in run.get("pending_candidates", []):
			var cn: String = str(c.get("name", ""))
			if cn != "":
				used[cn] = true
	var r = _name_rng(run)
	for u in units:
		var picked: String = ""
		for _try in range(pool.size()):
			var c2: String = str(pool[r.uniform(pool.size())])
			if not used.has(c2):
				picked = c2
				break
		if picked == "":
			for cand_n in pool:
				if not used.has(str(cand_n)):
					picked = str(cand_n)
					break
		if picked == "":
			picked = str(pool[used.size() % pool.size()])
		used[picked] = true
		u["name"] = picked
	run["name_state"] = r.state


## 무기 변경(교체·맞바꾸기) 뒤 파생 역할(class_id)을 무기의 기본 역할로 맞춘다.
func _sync_role(u: Dictionary) -> void:
	u["class_id"] = rules.role_id_for_weapon(str(u["gear"]["weapon_id"]))


## 풀 복원 후 count 개를 균등 추첨(중복 없음). rng 상태가 소비된다.
func draw_candidates(rng, count: int) -> Array:
	var pool: Array = _pool.duplicate()
	var n: int = mini(count, pool.size())
	var out: Array = []
	for i in range(n):
		var idx: int = rng.uniform(pool.size())
		var t: Dictionary = pool.pop_at(idx)
		out.append(make_unit("cand_%d" % (i + 1), t))
	return out


func _rng(run: Dictionary, name: String):
	var r = Rng.new(1, 0)
	r.state = int(run["rng_states"][name])
	r.count = int(run["rng_counts"][name])
	return r


func _store_rng(run: Dictionary, name: String, r) -> void:
	run["rng_states"][name] = r.state
	run["rng_counts"][name] = r.count


static func norm_seed(s: int) -> int:
	var v: int = s & MASK32
	return 1 if v == 0 else v


# ───────────────────────── 런 생성 · 시작 후보 ─────────────────────────

func has_active_run(run) -> bool:
	return run != null and typeof(run) == TYPE_DICTIONARY and not bool(run.get("settled", false)) and str(run.get("phase", "END")) != "END"


## 새 런(START_DRAFT). profile.next_run_serial 을 올린다. 호출자가 활성 런 유무를 먼저 확인한다.
## PR8-c simple_start=true: 단순 시작 — 시작 후보는 기본 3장, 선택은 1명(노드 해금과 무관), 랜덤 이름 부여.
func start_run(profile: Dictionary, seed_in: int, mode_id: String = "demo", simple_start: bool = false) -> Dictionary:
	if not _mode_by_id.has(mode_id):
		return _fail("DATA_MISSING_REF", "mode_id", mode_id, "알 수 없는 모드")
	var seed_v: int = norm_seed(seed_in)
	var serial: int = int(profile["next_run_serial"])
	profile["next_run_serial"] = serial + 1
	var snap: Dictionary = {}
	for u in upgrades:
		snap[str(u["id"])] = upgrade_rank(profile, str(u["id"]))
	var slots: Dictionary = {}
	for sid in slot_ids:
		slots[sid] = null
	var nodes_snap: Dictionary = {}
	for nid in new_node_ids:
		nodes_snap[nid] = node_rank(profile, nid)
	snap["nodes"] = nodes_snap
	var run: Dictionary = {
		"run_id": "run_%d" % serial, "seed": seed_v, "rules_revision": str(data["rules_revision"]), "mode_id": mode_id,
		"e": 1, "phase": "START_DRAFT", "roster": [], "slots": slots, "cleared_count": 0, "meta_snapshot": snap,
		"rng_states": {}, "rng_counts": {}, "pending_loot": null, "pending_candidates": [], "reward_step": "NONE",
		"loot_reroll_remaining": _sum_effect(snap, "loot_reroll_per_run"), "settled": false,
		"next_unit_serial": 1, "combat_seed": 0, "outcome": "", "shard_gained": 0,
		"coins": int(tavern["start_coins"]) + node_effect(snap, "start_coins_add"), "rerolls_used": 0, "forge_used": 0,
		"accessories": [], "boss_cleared": false, "extra_floor": 0, "extra_failed": false,
		"swap_once": bool(rules.pr9.get("swap_once_default", true))}
	if simple_start:
		run["simple_start"] = true
	# PR8-b: 시작 시 장신구 1개 지급(전용 솔트·스트림 미소비 — 같은 씨앗이면 같은 장신구).
	var acc_ids: Array = accessory_ids()
	if not acc_ids.is_empty():
		var ar = Rng.new(seed_v, int(data["rng"].get("accessory_salt", 0)))
		var start_acc: String = str(acc_ids[ar.uniform(acc_ids.size())])
		run["accessories"].append(start_acc)
		run["starter_accessory"] = start_acc
	var salts: Dictionary = {"start": int(data["rng"]["start_salt"]), "recruit": int(data["rng"]["recruit_salt"]), "loot": int(data["rng"]["loot_salt"])}
	for name in STREAMS:
		var r = Rng.new(seed_v, int(salts[name]))
		run["rng_states"][name] = r.state
		run["rng_counts"][name] = 0
	# PR8-c: 이름 전용 난수 상태(스트림 3종과 별개 · rng_counts 미소비)
	run["name_state"] = Rng.new(seed_v, int(data["rng"].get("name_salt", 0))).state
	var rng = _rng(run, "start")
	var draw_n: int = int(data["constants"]["default_candidates"]) if simple_start else start_candidate_count(snap)
	run["pending_candidates"] = draw_candidates(rng, draw_n)
	_store_rng(run, "start", rng)
	assign_names(run, run["pending_candidates"], false)
	return {"ok": true, "errors": [], "run": run}


## 시작 대원 선택 수 = 1 + (최대 인원 5명 해금이면 1). 런 시작 스냅샷만 읽는다.
## PR8-c 단순 시작(simple_start)은 해금과 무관하게 항상 1명.
func start_pick_count(run: Dictionary) -> int:
	if bool(run.get("simple_start", false)):
		return 1
	return 1 + (1 if node_effect(run["meta_snapshot"], "party_cap_add") > 0 else 0)


func _next_entity_id(run: Dictionary) -> String:
	var n: int = int(run["next_unit_serial"])
	run["next_unit_serial"] = n + 1
	return "a_%04d" % n


## 시작 후보 확정. unlock_starter 가 있으면 starter_weapon 으로 초기 장비 종류를 바꿀 수 있다(xp0·옵션0).
func choose_start(run: Dictionary, cand_id: String, starter_weapon: String = "") -> Dictionary:
	if str(run["phase"]) != "START_DRAFT":
		return _fail("RUN_BAD_STATE", "run.phase", str(run["run_id"]), "시작 후보를 고르는 단계가 아님")
	var cand: Dictionary = {}
	for c in run["pending_candidates"]:
		if str(c["entity_id"]) == cand_id:
			cand = c
	if cand.is_empty():
		return _fail("DATA_MISSING_REF", "pending_candidates", cand_id, "그런 시작 후보가 없음")
	var weapon: String = str(cand["gear"]["weapon_id"])
	if starter_weapon != "" and starter_weapon != weapon:
		if not starter_choice_unlocked(run["meta_snapshot"]):
			return _fail("DATA_RANGE", "starter_weapon", starter_weapon, "시작 장비 고르기가 해금되지 않음")
		if not weapon_ids.has(starter_weapon):
			return _fail("DATA_BAD_ENUM", "starter_weapon", starter_weapon, "알 수 없는 장비")
		weapon = starter_weapon
	var unit: Dictionary = make_unit(_next_entity_id(run), cand, weapon)
	if str(cand.get("name", "")) != "":
		unit["name"] = str(cand["name"])   # PR8-c: 고른 후보의 랜덤 이름을 그대로 이어받는다
	run["roster"].append(unit)
	# 최대 인원 5명 해금이면 시작 대원을 2명 고른다: 남은 선택이 있으면 같은 후보 목록(고른 후보 제외)에서 계속 START_DRAFT
	if run["roster"].size() < start_pick_count(run):
		run["pending_candidates"] = run["pending_candidates"].filter(func(c): return str(c["entity_id"]) != cand_id)
		return {"ok": true, "errors": [], "unit": unit, "placed": false, "more": start_pick_count(run) - run["roster"].size()}
	run["pending_candidates"] = []
	run["phase"] = "PREPARE"
	run["e"] = 1
	var placed: Dictionary = auto_place(run)
	return {"ok": true, "errors": [], "unit": unit, "placed": placed["ok"], "more": 0}


# ───────────────────────── 준비 · 배치 ─────────────────────────

func mode_of(run: Dictionary) -> Dictionary:
	return _mode_by_id[str(run["mode_id"])]


## 최대 인원 = 모드 정원 + 노드(unlock_party5) 효과. 런 스냅샷 값만 쓰므로 런 중 변하지 않는다. 6칸 한도(max_party)를 넘지 않는다.
func party_cap(run: Dictionary) -> int:
	var add: int = node_effect(run["meta_snapshot"], "party_cap_add") if typeof(run.get("meta_snapshot", null)) == TYPE_DICTIONARY else 0
	return mini(int(data["constants"]["max_party"]), int(mode_of(run)["party_cap"]) + add)


func final_battle_no(run: Dictionary) -> int:
	return mode_of(run)["encounter_ids"].size()


func encounter_id_for(run: Dictionary) -> String:
	return str(mode_of(run)["encounter_ids"][int(run["e"]) - 1])


## 현재 전투가 속한 지역 id (UI 배경·분위기 전환용 — 규칙 판정에는 쓰지 않는다).
func region_id_for(run: Dictionary) -> String:
	return str(_enc_by_id[encounter_id_for(run)]["region_id"])


func region_label_for(run: Dictionary) -> String:
	return str(_region_by_id[region_id_for(run)]["label"])


func unit_of(run: Dictionary, entity_id: String) -> Dictionary:
	for u in run["roster"]:
		if str(u["entity_id"]) == entity_id:
			return u
	return {}


func slot_of(run: Dictionary, entity_id: String) -> String:
	for sid in slot_ids:
		if run["slots"].get(sid, null) != null and str(run["slots"][sid]) == entity_id:
			return sid
	return ""


func all_placed(run: Dictionary) -> bool:
	for u in run["roster"]:
		if slot_of(run, str(u["entity_id"])) == "":
			return false
	return not run["roster"].is_empty()


func unplaced_ids(run: Dictionary) -> Array:
	var out: Array = []
	for u in run["roster"]:
		if slot_of(run, str(u["entity_id"])) == "":
			out.append(str(u["entity_id"]))
	return out


## 배치 이동: 빈 칸이면 이동, 점유 칸이면 맞교환(둘 다 배치된 경우). 미배치 유닛은 빈 칸에만 놓을 수 있다.
func place(run: Dictionary, entity_id: String, to_slot: String) -> Dictionary:
	if str(run["phase"]) != "PREPARE":
		return _fail("RUN_BAD_STATE", "run.phase", entity_id, "준비 단계가 아님")
	if unit_of(run, entity_id).is_empty() or not run["slots"].has(to_slot):
		return _fail("PREPARE_BAD_SLOTS", "slots." + to_slot, entity_id, "알 수 없는 유닛 또는 칸")
	var from_slot: String = slot_of(run, entity_id)
	if from_slot == to_slot:
		return {"ok": true, "errors": [], "kind": "none"}
	var occupant = run["slots"][to_slot]
	if occupant == null:
		if from_slot != "":
			run["slots"][from_slot] = null
		run["slots"][to_slot] = entity_id
		return {"ok": true, "errors": [], "kind": "move"}
	if from_slot == "":
		return _fail("PREPARE_BAD_SLOTS", "slots." + to_slot, entity_id, "미배치 대원은 빈 칸에만 놓을 수 있음")
	run["slots"][from_slot] = occupant
	run["slots"][to_slot] = entity_id
	return {"ok": true, "errors": [], "kind": "swap"}


## 자동 추천 배치(PR4a: 80점 초보자 도우미 auto_place_beginner). 전원을 다시 배치한다.
## 전수 최적 배치(PR2 auto_place)는 2막 체험 보드가 그대로 쓴다.
func auto_place(run: Dictionary) -> Dictionary:
	var res: Dictionary = pv.auto_place_beginner(run["roster"], meta_args(run), encounter_id_for(run) if str(run["phase"]) != "START_DRAFT" else "")
	if not res["ok"]:
		return res
	for sid in slot_ids:
		run["slots"][sid] = null
	for sid in res["placement"].keys():
		run["slots"][sid] = str(res["placement"][sid])
	return res


## 준비 미리보기(PR2 build_preview). meta 는 스냅샷 랭크.
func preview_of(run: Dictionary) -> Dictionary:
	return pv.build_preview(run["roster"], placed_slots(run), meta_args(run), encounter_id_for(run))


func placed_slots(run: Dictionary) -> Dictionary:
	var s: Dictionary = {}
	for sid in slot_ids:
		if run["slots"].get(sid, null) != null:
			s[sid] = str(run["slots"][sid])
	return s


# ───────────────────────── 전투 연결 ─────────────────────────

func combat_seed_for(run: Dictionary) -> int:
	var v: int = (int(run["seed"]) ^ (int(run["e"]) * COMBAT_SEED_MUL)) & MASK32
	return 1 if v == 0 else v


func party_defs(run: Dictionary) -> Array:
	var out: Array = []
	for sid in slot_ids:
		var eid = run["slots"].get(sid, null)
		if eid == null:
			continue
		var u: Dictionary = unit_of(run, str(eid))
		var d: Dictionary = {"entity_id": str(eid), "class_id": u["class_id"], "personality_id": u["personality_id"],
			"k": int(u["k"]), "slot": sid, "gear": u["gear"].duplicate(true)}
		if u.has("talent_id"):
			d["talent_id"] = str(u["talent_id"])
			d["accessory_id"] = str(u.get("accessory_id", ""))
			d["unlocked_classes"] = u.get("unlocked_classes", [])
		else:
			d["race_id"] = str(u.get("race_id", ""))
		out.append(d)
	return out


## PR8-a: 무기별 숙련 기록. 승리 시 출전(배치된) 캐릭터의 장착 무기 숙련 +1 — 무기별 독립, 교체해도 초기화되지 않는다.
## 패배·시간초과·탈출 때는 호출하지 않는다(증가 없음).
func grant_mastery(run: Dictionary) -> Array:
	var out: Array = []
	var add: int = int(rules.pr8.get("mastery_per_win", 1))
	for sid in slot_ids:
		var eid = run["slots"].get(sid, null)
		if eid == null:
			continue
		var u: Dictionary = unit_of(run, str(eid))
		if u.is_empty() or not u.has("mastery"):
			continue
		var w: String = str(u["gear"]["weapon_id"])
		u["mastery"][w] = int(u["mastery"].get(w, 0)) + add
		out.append({"entity_id": str(eid), "weapon_id": w, "mastery": int(u["mastery"][w])})
	return out


## PR8-a: 전투 준비 중 파티 내 캐릭터 간 무기 맞바꾸기(즉시 처리).
## 장비(무기·경험·옵션)만 맞바꾸고 장신구·소질·성향·숙련 기록은 캐릭터에게 유지한다. 직업은 새 무기에서 파생한다.
func swap_weapons(run: Dictionary, entity_a: String, entity_b: String) -> Dictionary:
	if str(run["phase"]) != "PREPARE":
		return _fail("RUN_BAD_STATE", "run.phase", str(run["run_id"]), str(ui_text.get("pr8_swap_state", "준비 중에만 무기를 바꿀 수 있어요")))
	var ua: Dictionary = unit_of(run, entity_a)
	var ub: Dictionary = unit_of(run, entity_b)
	if ua.is_empty() or ub.is_empty():
		return _fail("DATA_MISSING_REF", "entity_id", entity_a + "/" + entity_b, "그런 대원이 없음")
	if entity_a == entity_b:
		return _fail("DATA_RANGE", "entity_id", entity_a, str(ui_text.get("pr8_swap_same", "같은 대원끼리는 바꿀 수 없어요")))
	var ga: Dictionary = ua["gear"]
	ua["gear"] = ub["gear"]
	ub["gear"] = ga
	_sync_role(ua)
	_sync_role(ub)
	return {"ok": true, "errors": [],
		"a": {"entity_id": entity_a, "weapon_id": str(ua["gear"]["weapon_id"]), "class_id": str(ua["class_id"]),
			"label": str(rules.role_of_id(str(ua["class_id"])).get("label", ""))},
		"b": {"entity_id": entity_b, "weapon_id": str(ub["gear"]["weapon_id"]), "class_id": str(ub["class_id"]),
			"label": str(rules.role_of_id(str(ub["class_id"])).get("label", ""))}}


## 전투 시작: 전원 배치 확인 → phase BATTLE, combat_seed 기록, 준비된 러너 반환.
func begin_battle(run: Dictionary) -> Dictionary:
	if str(run["phase"]) != "PREPARE":
		return _fail("RUN_BAD_STATE", "run.phase", str(run["run_id"]), "준비 단계가 아님")
	if not all_placed(run):
		return _fail("PREPARE_BAD_SLOTS", "slots", str(run["run_id"]), "전원을 배치해야 전투를 시작할 수 있음")
	var runner = Runner.new(data)
	var cs: int = combat_seed_for(run)
	var m: Dictionary = meta_args(run)
	m["floor_level"] = floor_level(run)
	m["swap_once"] = swap_once_of(run)   # PR9-a: 1R 자리 교체 1회 옵션
	var s: Dictionary = runner.setup(party_defs(run), encounter_id_for(run), run["roster"].size(), cs, m)
	if not s["ok"]:
		return {"ok": false, "errors": s["errors"]}
	run["phase"] = "BATTLE"
	run["combat_seed"] = cs
	return {"ok": true, "errors": [], "runner": runner}


## 전투 취소/복구(저장 불러오기에서 BATTLE 로 남은 경우): 준비로 되돌린다.
func cancel_battle(run: Dictionary) -> void:
	if str(run["phase"]) == "BATTLE":
		run["phase"] = "PREPARE"


## 러너를 끝까지 돌려 결과 문자열(WIN/LOSS/TIMEOUT/ESCAPE)을 얻는다(헤드리스 편의).
func play_battle(run: Dictionary) -> Dictionary:
	var b: Dictionary = begin_battle(run)
	if not b["ok"]:
		return b
	var runner = b["runner"]
	runner.run_to_end()
	return {"ok": true, "errors": [], "runner": runner, "result": str(runner.result)}


func escape_bonus_from(events: Array) -> int:
	for e in events:
		if str(e["event_type"]) == "tactical_escape":
			return int(e["payload"].get("shard_bonus", 0))
	return int(data["personality_balance"]["coward_escape_shard_bonus"])


## 전투 결과 반영. WIN(마지막 전 제외)→REWARD/LOOT(전리품 추첨) · WIN(최종 보스)→BOSS_CHOICE(확정 후 선택) ·
## LOSS/TIMEOUT/ESCAPE→정산(보스 격파 후 추가층 패배는 확정 보상 그대로 정산).
## 반환 {ok, errors, outcome, next:"REWARD"|"BOSS_CHOICE"|"SETTLE", mastery_gained?, class_unlocked?, …}
func finish_battle(profile: Dictionary, run: Dictionary, outcome: String, events: Array = []) -> Dictionary:
	if str(run["phase"]) != "BATTLE":
		return _fail("RUN_BAD_STATE", "run.phase", str(run["run_id"]), "전투 중이 아님")
	if not ["WIN", "LOSS", "TIMEOUT", "ESCAPE"].has(outcome):
		return _fail("DATA_BAD_ENUM", "outcome", outcome, "알 수 없는 전투 결과")
	run["outcome"] = outcome
	var mastery_gained: Array = []
	var class_unlocked: Array = []
	if outcome == "WIN":
		# PR8-b: 추가층 승리는 cleared_count 를 늘리지 않는다(최종 보스 첫 격파까지 8 유지 · 추가층은 extra_floor 로 기록)
		run["cleared_count"] = mini(int(run["cleared_count"]) + 1, final_battle_no(run))
		mastery_gained = grant_mastery(run)
		class_unlocked = check_class_unlocks(run)
		if int(run["e"]) < final_battle_no(run):
			var r: Dictionary = roll_loot(run)
			if not r["ok"]:
				return r
			run["phase"] = "REWARD"
			run["reward_step"] = "LOOT"
			run["rerolls_used"] = 0
			run["coins"] = coins_of(run) + int(tavern["win_coins"])   # E1~E3 승리 보상: 여관 동전 지급(이월 가능)
			return {"ok": true, "errors": [], "outcome": outcome, "next": "REWARD", "coins_gained": int(tavern["win_coins"]), "mastery_gained": mastery_gained, "class_unlocked": class_unlocked}
		return _finish_boss_win(run, mastery_gained, class_unlocked)
	if bool(run.get("boss_cleared", false)):
		# PR8-b: 추가층 패배 — 이전에 확정된 기본·추가층 보상 100% 보존(정산은 WIN 공식 + 추가층 보너스).
		var st2: Dictionary = settle(profile, run, outcome, 0)
		st2["outcome"] = outcome
		st2["next"] = "SETTLE"
		st2["mastery_gained"] = mastery_gained
		st2["class_unlocked"] = class_unlocked
		st2["extra_failed"] = true
		return st2
	var st: Dictionary = settle(profile, run, outcome, escape_bonus_from(events) if outcome == "ESCAPE" else 0)
	st["outcome"] = outcome
	st["next"] = "SETTLE"
	st["mastery_gained"] = mastery_gained
	st["class_unlocked"] = class_unlocked
	return st


## PR8-b: 최종 보스 격파 — 기본 보상 100% 확정 후 [정산하고 끝] vs [한 층 더] 선택 상태(BOSS_CHOICE).
## 첫 보스 격파는 확정만(추가 보상 없음), 추가층 승리는 서리 조각 gold_per_floor + 랜덤 장신구 확정 드랍.
func _finish_boss_win(run: Dictionary, mastery_gained: Array, class_unlocked: Array) -> Dictionary:
	var first: bool = not bool(run.get("boss_cleared", false))
	var drops: Array = []
	if first:
		run["boss_cleared"] = true
		run["extra_floor"] = 0
	else:
		run["extra_floor"] = int(run.get("extra_floor", 0)) + 1
		drops = _roll_extra_accessories(run)
	run["phase"] = "BOSS_CHOICE"
	run["reward_step"] = "NONE"
	run["pending_loot"] = null
	run["pending_candidates"] = []
	run["outcome"] = "WIN"
	var confirmed: Dictionary = boss_settlement_amount(run)
	var ef: Dictionary = rules.pr8.get("extra_floor", {})
	return {"ok": true, "errors": [], "outcome": "WIN", "next": "BOSS_CHOICE", "boss_first": first,
		"mastery_gained": mastery_gained, "class_unlocked": class_unlocked, "extra_floor": int(run["extra_floor"]),
		"accessory_drops": drops, "confirmed": confirmed,
		"next_floor_line": {"hp_pct_add": int(ef.get("hp_pct_add", 0)) * (int(run["extra_floor"]) + 1), "atk_pct_add": int(ef.get("atk_pct_add", 0)) * (int(run["extra_floor"]) + 1), "gold": int(ef.get("gold_per_floor", 0))}}


## PR8-b: 추가층 승리 보상 — 기본 골드 보상(gold_per_floor)은 정산에 누적, 랜덤 장신구 accessory_drop 개 확정 드랍(가방).
func _roll_extra_accessories(run: Dictionary) -> Array:
	var out: Array = []
	var ids: Array = accessory_ids()
	var cnt: int = int(rules.pr8.get("extra_floor", {}).get("accessory_drop", 1))
	if ids.is_empty() or cnt <= 0:
		return out
	var rng = _rng(run, "loot")
	var bag: Array = _bag_of(run)
	for _i in range(cnt):
		var aid: String = str(ids[rng.uniform(ids.size())])
		bag.append(aid)
		out.append(aid)
	_store_rng(run, "loot", rng)
	return out


## PR8-b: [정산하고 끝] — 보스 격파 후 확정된 보상으로 원정 종료(멱등·중복 지급 없음).
func choose_settle(profile: Dictionary, run: Dictionary) -> Dictionary:
	if str(run["phase"]) != "BOSS_CHOICE":
		return _fail("RUN_BAD_STATE", "run.phase", str(run["run_id"]), "보스 격파 선택 단계가 아님")
	var st: Dictionary = settle(profile, run, "WIN", 0)
	st["outcome"] = "WIN"
	st["next"] = "SETTLE"
	st["mastery_gained"] = []
	st["class_unlocked"] = []
	return st


## PR8-b: [한 층 더] — 파티·장비 유지, 강화된 보스에게 재도전(PREPARE). 층 레벨 = extra_floor + 1.
func choose_deeper(run: Dictionary) -> Dictionary:
	if str(run["phase"]) != "BOSS_CHOICE":
		return _fail("RUN_BAD_STATE", "run.phase", str(run["run_id"]), "보스 격파 선택 단계가 아님")
	run["phase"] = "PREPARE"
	run["reward_step"] = "NONE"
	run["pending_loot"] = null
	run["pending_candidates"] = []
	var ef: Dictionary = rules.pr8.get("extra_floor", {})
	var lv: int = int(run.get("extra_floor", 0)) + 1
	return {"ok": true, "errors": [], "floor_level": lv, "hp_pct_add": int(ef.get("hp_pct_add", 0)) * lv,
		"atk_pct_add": int(ef.get("atk_pct_add", 0)) * lv, "gold": int(ef.get("gold_per_floor", 0))}


# ───────────────────────── 정산 §4.2 ─────────────────────────

## 정산 금액(순수). ESCAPE = 패배 공식 + escape_bonus. ABANDON = 0.
func settlement_amount(outcome: String, cleared: int, escape_bonus: int = 0) -> Dictionary:
	var m: Dictionary = data["meta"]
	var base: int = 0
	var bonus: int = 0
	match outcome:
		"WIN":
			base = int(m["win_base"])
		"LOSS", "TIMEOUT":
			base = int(m["loss_base"])
		"ESCAPE":
			base = int(m["loss_base"])
			bonus = escape_bonus
		_:
			return {"base": 0, "per_clear": int(m["per_clear"]), "cleared": cleared, "bonus": 0, "total": 0}
	var total: int = base + int(m["per_clear"]) * cleared + bonus
	return {"base": base, "per_clear": int(m["per_clear"]), "cleared": cleared, "bonus": bonus, "total": total}


## PR8-b: 보스 격파 런의 확정 보상 = 기본 보스 클리어 정산(WIN 공식) + 추가층마다 gold_per_floor.
func boss_settlement_amount(run: Dictionary) -> Dictionary:
	var base: Dictionary = settlement_amount("WIN", int(run["cleared_count"]))
	var extra_n: int = int(run.get("extra_floor", 0))
	var gold: int = int(rules.pr8.get("extra_floor", {}).get("gold_per_floor", 0)) * extra_n
	var out: Dictionary = base.duplicate()
	out["bonus"] = gold
	out["total"] = int(base["total"]) + gold
	out["extra_floor"] = extra_n
	return out


## 런 종료 정산(멱등). run.settled·profile.last_settled_run_id·shard 증가를 한 번에 반영한다.
## PR8-b: 보스 격파(boss_cleared) 런은 추가층 패배·정산 모두 확정 보상(boss_settlement_amount)을 그대로 지급하고 결과는 WIN 으로 남긴다.
func settle(profile: Dictionary, run: Dictionary, outcome: String, escape_bonus: int = 0) -> Dictionary:
	var boss: bool = bool(run.get("boss_cleared", false)) and outcome != "ABANDON"
	if bool(run["settled"]) or profile.get("last_settled_run_id", null) == run["run_id"]:
		run["settled"] = true
		run["phase"] = "END"
		var amt0: Dictionary = boss_settlement_amount(run) if boss else settlement_amount(str(run.get("outcome", outcome)), int(run["cleared_count"]), escape_bonus)
		return {"ok": true, "errors": [], "already": true, "gained": 0, "shard": int(profile["shard"]), "amount": amt0}
	if not OUTCOMES.has(outcome):
		return _fail("DATA_BAD_ENUM", "outcome", outcome, "알 수 없는 정산 결과")
	var amount: Dictionary = boss_settlement_amount(run) if boss else settlement_amount(outcome, int(run["cleared_count"]), escape_bonus)
	profile["shard"] = int(profile["shard"]) + int(amount["total"])
	profile["last_settled_run_id"] = run["run_id"]
	run["settled"] = true
	run["phase"] = "END"
	run["reward_step"] = "NONE"
	run["pending_loot"] = null
	run["pending_candidates"] = []
	if boss:
		if outcome != "WIN":
			run["extra_failed"] = true
		run["outcome"] = "WIN"
	else:
		run["outcome"] = outcome
	run["shard_gained"] = int(amount["total"])
	return {"ok": true, "errors": [], "already": false, "gained": int(amount["total"]), "shard": int(profile["shard"]), "amount": amount}


## 명시적 포기: 보상 0, 런 종료. PR8-b: 보스를 이미 격파한 런은 확정 보상이 있으므로 포기해도 그대로 정산한다(몰수 없음).
func abandon(profile: Dictionary, run: Dictionary) -> Dictionary:
	if bool(run.get("boss_cleared", false)) and str(run["phase"]) != "END" and str(run["phase"]) != "SETTLE":
		return settle(profile, run, "WIN")
	return settle(profile, run, "ABANDON")


# ───────────────────────── 전리품 §3.6 ─────────────────────────

## 전투 번호 e 의 분해 등급 d (drop_bands). 범위 밖이면 -1.
func drop_band(e: int) -> int:
	for b in data["equipment_progression"]["drop_bands"]:
		if e >= int(b["from"]) and e <= int(b["to"]):
			return int(b["grade"])
	return -1


func make_drop(e: int, weapon_id: String) -> Dictionary:
	var d: int = drop_band(e)
	var opts: Dictionary = empty_options()
	opts[weapon_id] = int(data["equipment_progression"]["drop_option_points"])
	return {"weapon_id": weapon_id, "xp": int(data["equipment_progression"]["grade_thresholds"][d]), "options": opts}


## 승리 보상 최초 진입 시 1회: loot uniform(4) → 고정 장비 순서.
func roll_loot(run: Dictionary) -> Dictionary:
	if drop_band(int(run["e"])) < 0:
		return _fail("DATA_RANGE", "e", str(run["e"]), "이 전투에는 전리품 등급 구간이 없음")
	var rng = _rng(run, "loot")
	var w: String = weapon_ids[rng.uniform(weapon_ids.size())]
	_store_rng(run, "loot", rng)
	run["pending_loot"] = make_drop(int(run["e"]), w)
	return {"ok": true, "errors": []}


## 해금 재추첨: 현재 종류를 뺀 나머지를 고정 순서로 uniform(n-1). d 동일, 기존 drop 폐기, 취소 불가.
func reroll_loot(run: Dictionary) -> Dictionary:
	if str(run["phase"]) != "REWARD" or str(run["reward_step"]) != "LOOT" or run["pending_loot"] == null:
		return _fail("REWARD_ALREADY_CLAIMED", "pending_loot", str(run["run_id"]), "다시 뽑을 전리품이 없음")
	if int(run["loot_reroll_remaining"]) <= 0:
		return _fail("DATA_RANGE", "loot_reroll_remaining", str(run["run_id"]), "다시 뽑기를 모두 썼거나 해금되지 않음")
	var cur: String = str(run["pending_loot"]["weapon_id"])
	var others: Array = []
	for w in weapon_ids:
		if w != cur:
			others.append(w)
	var rng = _rng(run, "loot")
	var w2: String = others[rng.uniform(others.size())]
	_store_rng(run, "loot", rng)
	run["pending_loot"] = make_drop(int(run["e"]), w2)
	run["loot_reroll_remaining"] = int(run["loot_reroll_remaining"]) - 1
	return {"ok": true, "errors": [], "drop": run["pending_loot"]}


## 교체: 장비 전체를 drop 으로 덮어씀. 순수 함수 — 새 gear 반환.
func apply_replace(_gear: Dictionary, drop: Dictionary) -> Dictionary:
	return drop.duplicate(true)


## 흡수: 종류·스킬 유지, xp' = min(cap, xp + base + d), options[drop.weapon]' = min(max, old + points).
func apply_absorb(gear: Dictionary, drop: Dictionary) -> Dictionary:
	var prog: Dictionary = data["equipment_progression"]
	var d: int = rules.grade_of(int(drop["xp"]))
	var out: Dictionary = gear.duplicate(true)
	out["xp"] = mini(int(prog["xp_cap"]), int(gear["xp"]) + int(prog["absorb_base_xp"]) + d)
	var wid: String = str(drop["weapon_id"])
	var cap: int = int(rules.options[wid]["max_points"])
	out["options"][wid] = mini(cap, int(gear["options"].get(wid, 0)) + int(prog["drop_option_points"]))
	return out


func gear_summary(class_id: String, gear: Dictionary) -> Dictionary:
	var sk: Dictionary = rules.skill_for(class_id, str(gear["weapon_id"]))
	var total: int = 0
	for w in weapon_ids:
		total += int(gear["options"].get(w, 0))
	return {"weapon_id": str(gear["weapon_id"]), "xp": int(gear["xp"]), "g": rules.grade_of(int(gear["xp"])), "opt_total": total,
		"options": gear["options"].duplicate(), "skill_id": str(sk.get("id", "")), "skill_label": str(sk.get("label", ""))}


## 교체/흡수 결과 미리보기(손실 경고 데이터). 반환 {mode, before, after, loss, losses, skill_changed, no_change, row_warn_before, row_warn_after}
## PR8-a: 흡수는 비활성화({disabled:true}), 교체 후 스킬은 새 무기에서 파생한 역할 기준.
func loot_preview(run: Dictionary, entity_id: String, mode: String) -> Dictionary:
	var u: Dictionary = unit_of(run, entity_id)
	var drop = run["pending_loot"]
	if u.is_empty() or drop == null:
		return {}
	if mode == MODE_ABSORB:
		return {"mode": mode, "disabled": true}
	var new_gear: Dictionary = apply_replace(u["gear"], drop)
	var b: Dictionary = gear_summary(str(u["class_id"]), u["gear"])
	var after_cls: String = rules.role_id_for_weapon(str(new_gear["weapon_id"])) if u.has("talent_id") else str(u["class_id"])
	var a: Dictionary = gear_summary(after_cls, new_gear)
	var losses: Array = []
	if int(a["g"]) < int(b["g"]):
		losses.append("grade")
	if int(a["xp"]) < int(b["xp"]):
		losses.append("xp")
	for w in weapon_ids:
		if int(new_gear["options"].get(w, 0)) < int(u["gear"]["options"].get(w, 0)):
			losses.append("option:" + w)
	var no_change: bool = JSON.stringify(new_gear) == JSON.stringify(u["gear"])
	var warn_b: bool = _row_warn(run, entity_id, u["gear"])
	var warn_a: bool = _row_warn(run, entity_id, new_gear)
	return {"mode": mode, "before": b, "after": a, "loss": not losses.is_empty(), "losses": losses,
		"skill_changed": str(a["skill_id"]) != str(b["skill_id"]), "no_change": no_change,
		"row_warn_before": warn_b, "row_warn_after": warn_a, "new_gear": new_gear}


## 해당 대원의 장비를 gear 로 가정했을 때 노란 경고(줄 불리)가 남는가 — 미리보기와 같은 build_preview.
func _row_warn(run: Dictionary, entity_id: String, gear: Dictionary) -> bool:
	if not all_placed(run):
		return false
	var ros: Array = run["roster"].duplicate(true)
	for r in ros:
		if str(r["entity_id"]) == entity_id:
			r["gear"] = gear.duplicate(true)
			if r.has("talent_id"):
				r["class_id"] = rules.role_id_for_weapon(str(gear["weapon_id"]))
	var p: Dictionary = pv.build_preview(ros, placed_slots(run), meta_args(run), "")
	if not p["ok"]:
		return false
	for u in p["units"]:
		if str(u["id"]) == entity_id:
			return bool(u["warn"])
	return false


func has_greedy(run: Dictionary) -> bool:
	for u in run["roster"]:
		if str(u["personality_id"]) == "greedy":
			return true
	return false


## 전리품 확정. 욕심쟁이 훅(Synergy.greedy_snatch) 적용. 확정 직후 영입 후보를 1회 생성(영입 가능할 때만).
## 반환 {ok, errors, snatched, text, greedy_id, recipient_id, mode, before, after}
func claim_loot(run: Dictionary, recipient_id: String, mode: String) -> Dictionary:
	if run["pending_loot"] == null or str(run["reward_step"]) != "LOOT":
		return _fail("REWARD_ALREADY_CLAIMED", "pending_loot", str(run["run_id"]), "이미 받았거나 받을 전리품이 없음")
	if mode == MODE_SELL:
		return sell_loot(run)   # 판매는 욕심쟁이 훅을 거치지 않는다(동전으로만 받음)
	if mode == MODE_ABSORB:
		return _fail("PR8_DISABLED", "mode", recipient_id, str(ui_text.get("pr8_absorb_off", "흡수는 이번 버전에서 쉬어요")))
	if mode != MODE_REPLACE:
		return _fail("DATA_BAD_ENUM", "mode", mode, "교체/판매 중 하나여야 함(흡수는 PR8에서 쉬어요)")
	var u: Dictionary = unit_of(run, recipient_id)
	if u.is_empty():
		return _fail("DATA_MISSING_REF", "recipient", recipient_id, "현재 보유자만 받을 수 있음")
	var drop: Dictionary = run["pending_loot"]
	var snatch: Dictionary = syn.greedy_snatch(run["roster"], recipient_id, drop)
	var res: Dictionary = {"ok": true, "errors": [], "snatched": bool(snatch["snatched"]), "text": str(snatch["text"]),
		"greedy_id": str(snatch["greedy_id"]), "recipient_id": recipient_id, "mode": mode}
	if snatch["snatched"]:
		var g: Dictionary = unit_of(run, str(snatch["greedy_id"]))
		res["before"] = g["gear"].duplicate(true)
		g["gear"] = snatch["gear_after"].duplicate(true)
		res["after"] = g["gear"].duplicate(true)
	else:
		res["before"] = u["gear"].duplicate(true)
		u["gear"] = apply_replace(u["gear"], drop)
		if u.has("talent_id"):
			_sync_role(u)
		res["after"] = u["gear"].duplicate(true)
	run["pending_loot"] = null
	run["reward_step"] = "RECRUIT_OR_TRAIN"
	_gen_recruit_candidates(run)
	return res


# ───────────────────────── 여관 상점 · 동전 (PR4a) ─────────────────────────
## 동전(run.coins)은 런 안에서만 쓰는 한정 재화다. 승리 보상 진입마다 +win_coins, 안 쓴 동전은 다음 전투로 이월,
## 런이 끝나면 소멸(서리 조각과 무관 · 환전 없음). 수치는 전부 data.tavern / 노드 효과에서 읽는다.

func coins_of(run: Dictionary) -> int:
	return int(run.get("coins", 0))


## 전리품 판매가 = sell_base + sell_grade_bonus × 등급 d + sell_option_bonus × drop 옵션 합 + 노드(판매가 상승).
func sell_price(run: Dictionary, drop: Dictionary) -> int:
	var d_: int = rules.grade_of(int(drop["xp"]))
	var opts: int = 0
	for w in weapon_ids:
		opts += int(drop["options"].get(w, 0))
	return int(tavern["sell_base"]) + int(tavern["sell_grade_bonus"]) * d_ + int(tavern["sell_option_bonus"]) * opts \
		+ node_effect(run["meta_snapshot"], "sell_add")


## 전리품 판매: drop 소멸 · 동전 + 판매가 · 욕심쟁이에게 뺏기지 않음. 확정 직후 영입 후보를 1회 생성한다(교체/흡수와 같음).
func sell_loot(run: Dictionary) -> Dictionary:
	if run["pending_loot"] == null or str(run["reward_step"]) != "LOOT":
		return _fail("REWARD_ALREADY_CLAIMED", "pending_loot", str(run["run_id"]), "이미 받았거나 팔 전리품이 없음")
	var price: int = sell_price(run, run["pending_loot"])
	run["coins"] = coins_of(run) + price
	run["pending_loot"] = null
	run["reward_step"] = "RECRUIT_OR_TRAIN"
	_gen_recruit_candidates(run)
	return {"ok": true, "errors": [], "snatched": false, "text": "", "greedy_id": "", "recipient_id": "", "mode": MODE_SELL,
		"sold": true, "price": price, "coins": coins_of(run)}


func recruit_cost(_run: Dictionary) -> int:
	return int(tavern["recruit_cost"])


## 이번 보상 단계의 리롤 비용. 노드(리롤 할인)가 있으면 전투마다 처음 N번은 0.
func reroll_cost(run: Dictionary) -> int:
	var free: int = node_effect(run["meta_snapshot"], "free_rerolls_per_reward")
	if int(run.get("rerolls_used", 0)) < free:
		return 0
	return int(tavern["reroll_cost"])


## 영입 가능 여부(동전 포함): {ok, code, cost, reason}.
func can_recruit_now(run: Dictionary) -> Dictionary:
	var cost: int = recruit_cost(run)
	if str(run["reward_step"]) != "RECRUIT_OR_TRAIN":
		return {"ok": false, "code": "REWARD_ALREADY_CLAIMED", "cost": cost, "reason": ""}
	if run["roster"].size() >= party_cap(run):
		return {"ok": false, "code": "DATA_RANGE", "cost": cost, "reason": str(ui_text.get("run_party_full", ""))}
	if coins_of(run) < cost:
		return {"ok": false, "code": "COIN_INSUFFICIENT", "cost": cost, "reason": str(ui_text.get("tavern_need_coins", "")).replace("{n}", str(cost))}
	return {"ok": true, "code": "", "cost": cost, "reason": ""}


## 리롤 가능 여부: {ok, code, cost, reason}. RECRUIT_OR_TRAIN 단계 · 정원 미만 · 동전 충분.
func can_reroll_candidates(run: Dictionary) -> Dictionary:
	var cost: int = reroll_cost(run)
	if str(run["reward_step"]) != "RECRUIT_OR_TRAIN":
		return {"ok": false, "code": "REWARD_ALREADY_CLAIMED", "cost": cost, "reason": ""}
	if run["roster"].size() >= party_cap(run):
		return {"ok": false, "code": "DATA_RANGE", "cost": cost, "reason": str(ui_text.get("run_party_full", ""))}
	if coins_of(run) < cost:
		return {"ok": false, "code": "COIN_INSUFFICIENT", "cost": cost, "reason": str(ui_text.get("tavern_need_coins", "")).replace("{n}", str(cost))}
	return {"ok": true, "code": "", "cost": cost, "reason": ""}


## 동료 후보 리롤: recruit 난수 줄기로 후보를 새로 뽑는다(수 동일 · 화면 내 중복 0 · 본 후보는 버려짐). 횟수 제한 없음(동전이 한도).
func reroll_candidates(run: Dictionary) -> Dictionary:
	var c: Dictionary = can_reroll_candidates(run)
	if not c["ok"]:
		return _fail(str(c["code"]), "reward_step", str(run["run_id"]), str(c["reason"]) if str(c["reason"]) != "" else "리롤할 수 있는 단계가 아님")
	run["coins"] = coins_of(run) - int(c["cost"])
	run["rerolls_used"] = int(run.get("rerolls_used", 0)) + 1
	_gen_recruit_candidates(run)
	return {"ok": true, "errors": [], "cost": int(c["cost"]), "coins": coins_of(run), "candidates": run["pending_candidates"]}


# ───────────────────────── 장비 강화(PR6 · 동전 소비처) ─────────────────────────
## 여관(RECRUIT_OR_TRAIN)에서 동전으로 보유자 장비 경험(xp)을 올린다. 화면·단계는 진행하지 않고 RNG 도 쓰지 않는다.
## 수치는 전부 data.tavern(forge_cost/forge_xp_gain/forge_limit) · equipment_progression.xp_cap 에서 읽는다.

func forge_cost(_run: Dictionary) -> int:
	return int(tavern["forge_cost"])


func forge_used(run: Dictionary) -> int:
	return int(run.get("forge_used", 0))   # 구버전 저장본에는 없음 → 0


func forge_remaining(run: Dictionary) -> int:
	return maxi(int(tavern["forge_limit"]) - forge_used(run), 0)


## 강화 가능 여부(대상 무관): {ok, code, cost, xp_gain, remaining, reason}.
## PR8-a: 기존 장비 강화는 비활성화(데이터·함수는 안전 정리용으로 남기고 진입을 막는다). 어느 단계든 PR8_DISABLED.
func can_forge(run: Dictionary) -> Dictionary:
	var cost: int = forge_cost(run)
	return {"ok": false, "code": "PR8_DISABLED", "cost": cost, "xp_gain": int(tavern["forge_xp_gain"]), "remaining": forge_remaining(run),
		"reason": str(ui_text.get("pr8_forge_off", "장비 강화는 이번 버전에서 쉬어요"))}


## 장비 강화 1회(PR8-a 비활성화). 실패하면 아무것도 바꾸지 않는다.
func forge_gear(run: Dictionary, entity_id: String) -> Dictionary:
	return _fail("PR8_DISABLED", "forge", entity_id, str(ui_text.get("pr8_forge_off", "장비 강화는 이번 버전에서 쉬어요")))


# ───────────────────────── 잭팟 판정 (PR4a) ─────────────────────────

## 영입 후보의 잭팟 판정(순수 함수 — UI 는 결과만 그린다).
##   jackpot      = 현재 로스터·배치의 빈 칸 어디든 후보를 놓았을 때 새 2인 배지가 완성되고(배지 수 증가)
##                  후보가 낀 초록 화살표(방향 있는 연쇄)가 1개 이상 생기는 칸이 있음. 칸 하나하나 Preview.build_preview 로 시험한다.
##   solo_jackpot = 소시오패스 후보가 직업 정석 무기(tavern.standard_weapons)가 아닌 변칙 무기를 듦.
## 반환 {jackpot, solo_jackpot, slot, badges_gained, arrows, badges_before}
func jackpot_info(run: Dictionary, cand: Dictionary) -> Dictionary:
	var res: Dictionary = {"jackpot": false, "solo_jackpot": false, "slot": "", "badges_gained": 0, "arrows": 0, "badges_before": 0}
	var cls: String = str(cand.get("class_id", ""))
	if str(cand.get("personality_id", "")) == "sociopath" and tavern["standard_weapons"].has(cls) \
			and str(cand["gear"]["weapon_id"]) != str(tavern["standard_weapons"][cls]):
		res["solo_jackpot"] = true
	if run["roster"].size() >= party_cap(run):
		return res
	var placed: Array = []
	for u in run["roster"]:
		if slot_of(run, str(u["entity_id"])) != "":
			placed.append(u)
	if placed.is_empty():
		return res
	var slots: Dictionary = placed_slots(run)
	var meta: Dictionary = meta_args(run)
	var base: Dictionary = pv.build_preview(placed, slots, meta, "")
	if not base["ok"]:
		return res
	res["badges_before"] = base["badges"].size()
	var with_c: Array = placed.duplicate()
	with_c.append(cand)
	for sid in slot_ids:
		if slots.has(sid):
			continue
		var trial: Dictionary = slots.duplicate()
		trial[sid] = str(cand["entity_id"])
		var p: Dictionary = pv.build_preview(with_c, trial, meta, "")
		if not p["ok"]:
			continue
		var gained: int = p["badges"].size() - base["badges"].size()
		var arrows: int = 0
		for e in p["edges"]:
			if str(e["kind"]) != "green":
				continue
			for dr in e["dirs"]:
				if str(dr["from_id"]) == str(cand["entity_id"]) or str(dr["to_id"]) == str(cand["entity_id"]):
					arrows += 1
		if gained > 0 and arrows > 0:
			res["jackpot"] = true
			res["slot"] = sid
			res["badges_gained"] = gained
			res["arrows"] = arrows
			break
	return res


# ───────────────────────── 영입 · 단련 §3.6 ─────────────────────────

## 인싸 등 로스터 성향의 영입 후보 가산 합(미리보기 recruit_candidate_add 와 같은 데이터).
func roster_recruit_add(run: Dictionary) -> int:
	var t: int = 0
	for u in run["roster"]:
		if syn.is_active_personality(str(u["personality_id"])):
			t += int(syn.pers[str(u["personality_id"])].get("recruit_candidate_add", 0))
	return t


func recruit_candidate_count(run: Dictionary) -> int:
	var n: int = int(data["constants"]["default_candidates"]) + _sum_effect(run["meta_snapshot"], "recruit_candidate_add") + roster_recruit_add(run)
	return mini(n, _pool.size())


## 전리품 확정 직후 1회. 영입 상한이면 미생성·난수 미소비. 단련을 택해도 이미 소비됨.
func _gen_recruit_candidates(run: Dictionary) -> void:
	run["pending_candidates"] = []
	if run["roster"].size() >= party_cap(run):
		return
	var rng = _rng(run, "recruit")
	run["pending_candidates"] = draw_candidates(rng, recruit_candidate_count(run))
	_store_rng(run, "recruit", rng)
	assign_names(run, run["pending_candidates"], false)


func can_recruit(run: Dictionary) -> bool:
	return run["roster"].size() < party_cap(run) and not run["pending_candidates"].is_empty()


func _advance(run: Dictionary) -> void:
	run["e"] = int(run["e"]) + 1
	run["phase"] = "PREPARE"
	run["reward_step"] = "NONE"
	run["pending_candidates"] = []
	run["pending_loot"] = null
	run["forge_used"] = 0   # PR6: 다음 여관은 새 강화 한도


## 후보 1명 영입: 새 a_번호 부여, 미배치로 roster 에 추가, 다음 전투 준비로.
func recruit(run: Dictionary, cand_id: String) -> Dictionary:
	if str(run["reward_step"]) != "RECRUIT_OR_TRAIN":
		return _fail("REWARD_ALREADY_CLAIMED", "reward_step", str(run["run_id"]), "영입/단련을 고르는 단계가 아님")
	if run["roster"].size() >= party_cap(run):
		return _fail("DATA_RANGE", "roster", str(run["run_id"]), "파티가 가득 차 영입할 수 없음")
	var cand: Dictionary = {}
	for c in run["pending_candidates"]:
		if str(c["entity_id"]) == cand_id:
			cand = c
	if cand.is_empty():
		return _fail("DATA_MISSING_REF", "pending_candidates", cand_id, "그런 영입 후보가 없음")
	var cost: int = recruit_cost(run)
	if coins_of(run) < cost:
		return _fail("COIN_INSUFFICIENT", "coins", str(run["run_id"]), str(ui_text.get("tavern_need_coins", "")).replace("{n}", str(cost)))
	run["coins"] = coins_of(run) - cost
	var unit: Dictionary = cand.duplicate(true)
	unit["entity_id"] = _next_entity_id(run)
	unit["k"] = 0
	run["roster"].append(unit)
	_advance(run)
	return {"ok": true, "errors": [], "unit": unit}


## 혼자 단련: 지정자만 k+1 (k < max_k).
func train_points(run_or_snapshot: Dictionary) -> int:
	var snap: Dictionary = run_or_snapshot.get("meta_snapshot", run_or_snapshot)
	return int(data["training"]["per_win_points"]) + node_effect(snap, "train_extra")


func train(run: Dictionary, entity_id: String) -> Dictionary:
	if str(run["reward_step"]) != "RECRUIT_OR_TRAIN":
		return _fail("REWARD_ALREADY_CLAIMED", "reward_step", str(run["run_id"]), "영입/단련을 고르는 단계가 아님")
	var u: Dictionary = unit_of(run, entity_id)
	if u.is_empty():
		return _fail("DATA_MISSING_REF", "entity_id", entity_id, "보유자가 아님")
	if int(u["k"]) >= int(data["training"]["max_k"]):
		return _fail("DATA_RANGE", "k", entity_id, "기량이 이미 최대")
	u["k"] = mini(int(data["training"]["max_k"]), int(u["k"]) + train_points(run))   # 동전 0원. 노드(혼자 단련 강화)가 있으면 +1 더
	_advance(run)
	return {"ok": true, "errors": [], "unit": u}


## 단련 전후 표시용 수치(순수): 기량 k→k+1 의 최대 HP·공격 %.
func train_preview(unit: Dictionary, points: int = -1) -> Dictionary:
	var hp0: int = int(rules.classes[str(unit["class_id"])]["hp"])
	var k0: int = int(unit["k"])
	var k1: int = mini(k0 + (int(data["training"]["per_win_points"]) if points < 0 else points), int(data["training"]["max_k"]))
	return {"k0": k0, "k1": k1, "hp0": rules.max_hp(hp0, k0), "hp1": rules.max_hp(hp0, k1), "atk0": rules.atk_pct(k0), "atk1": rules.atk_pct(k1)}


# ───────────────────────── 검증 · 저장 · 불러오기 §6.2 §9.2 ─────────────────────────

func validate_profile(p) -> Array:
	var errs: Array = []
	if typeof(p) != TYPE_DICTIONARY:
		return [_err("DATA_RANGE", "profile", "", "프로필이 객체가 아님")]
	for k in ["profile_version", "shard", "next_run_serial"]:
		if typeof(p.get(k, null)) != TYPE_INT:
			errs.append(_err("DATA_RANGE", "profile." + k, "", "정수여야 함"))
	if typeof(p.get("shard", null)) == TYPE_INT and int(p["shard"]) < 0:
		errs.append(_err("DATA_RANGE", "profile.shard", "", "서리 조각은 음수 불가"))
	if typeof(p.get("next_run_serial", null)) == TYPE_INT and int(p["next_run_serial"]) < 1:
		errs.append(_err("DATA_RANGE", "profile.next_run_serial", "", "1 이상"))
	var lsr = p.get("last_settled_run_id", null)
	if lsr != null and typeof(lsr) != TYPE_STRING:
		errs.append(_err("DATA_RANGE", "profile.last_settled_run_id", "", "문자열 또는 null"))
	var ups = p.get("upgrades", null)
	if typeof(ups) != TYPE_DICTIONARY:
		errs.append(_err("DATA_RANGE", "profile.upgrades", "", "객체여야 함"))
	else:
		for u in upgrades:
			var id: String = str(u["id"])
			var v = ups.get(id, null)
			if typeof(v) != TYPE_INT or int(v) < 0 or int(v) > int(u["max_rank"]):
				errs.append(_err("DATA_RANGE", "profile.upgrades." + id, id, "랭크는 0..%d 정수" % int(u["max_rank"])))
	# PR4a: 신규 노드 랭크. 없으면(구버전) load_state 가 0 으로 이전하므로 여기서는 있을 때만 검사한다.
	if p.has("node_ranks"):
		var nr = p["node_ranks"]
		if typeof(nr) != TYPE_DICTIONARY:
			errs.append(_err("DATA_RANGE", "profile.node_ranks", "", "객체여야 함"))
		else:
			for id in new_node_ids:
				var v = nr.get(id, 0)
				if typeof(v) != TYPE_INT or int(v) < 0 or int(v) > node_max_rank(id):
					errs.append(_err("DATA_RANGE", "profile.node_ranks." + id, id, "랭크는 0..%d 정수" % node_max_rank(id)))
	return errs


func _validate_unit(u, path: String, errs: Array) -> void:
	if typeof(u) != TYPE_DICTIONARY:
		errs.append(_err("DATA_RANGE", path, "", "유닛이 객체가 아님"))
		return
	var id: String = str(u.get("entity_id", ""))
	if id == "":
		errs.append(_err("DATA_RANGE", path + ".entity_id", "", "entity_id 필요"))
	var is_pr8: bool = u.has("talent_id")
	if u.has("name"):
		if typeof(u["name"]) != TYPE_STRING:
			errs.append(_err("DATA_RANGE", path + ".name", id, "이름은 문자열"))
		elif str(u["name"]).length() > 16:
			errs.append(_err("DATA_RANGE", path + ".name", id, "이름은 16자 이하"))
	if is_pr8:
		# PR8-a 무직 용병: 소질·성향·무기(파생 역할)·장신구칸·무기별 숙련. 종족 없음.
		var tid: String = str(u.get("talent_id", ""))
		if not rules.talents.has(tid):
			errs.append(_err("DATA_BAD_ENUM", path + ".talent_id", id, "알 수 없는 소질"))
		if str(u.get("race_id", "")) != "":
			errs.append(_err("DATA_BAD_ENUM", path + ".race_id", id, "PR8 단위에는 종족이 없음"))
		syn.check_ids("", str(u.get("personality_id", "")), path, id, errs)
		if str(u.get("personality_id", "")) == "":
			errs.append(_err("DATA_RANGE", path + ".personality_id", id, "성향이 필요"))
		var g0 = u.get("gear", null)
		var w0: String = str(g0.get("weapon_id", "")) if typeof(g0) == TYPE_DICTIONARY else ""
		if not rules.weapons.has(w0) or str(u.get("class_id", "")) != rules.role_id_for_weapon(w0):
			errs.append(_err("DATA_BAD_ENUM", path + ".class_id", id, "PR8 역할이 무기의 기본 역할과 다름"))
		var acc = u.get("accessory_id", "")
		if typeof(acc) != TYPE_STRING:
			errs.append(_err("DATA_RANGE", path + ".accessory_id", id, "accessory_id 는 문자열"))
		elif acc != "" and not rules.has_accessory(acc):
			errs.append(_err("DATA_BAD_ENUM", path + ".accessory_id", id, "알 수 없는 장신구 '%s'" % acc))
		# PR8-b: 해금 전직 목록(선택 키). 소질이 맞는 1차 전직 id만, 중복 금지.
		if u.has("unlocked_classes"):
			if typeof(u["unlocked_classes"]) != TYPE_ARRAY:
				errs.append(_err("DATA_RANGE", path + ".unlocked_classes", id, "해금 전직 목록은 배열"))
			else:
				var seen_cls: Dictionary = {}
				for cid in u["unlocked_classes"]:
					var fc: Dictionary = rules.first_class_of(str(cid))
					if fc.is_empty() or (is_pr8 and str(fc["talent_id"]) != str(u.get("talent_id", ""))):
						errs.append(_err("DATA_BAD_ENUM", path + ".unlocked_classes", id, "알 수 없거나 소질이 맞지 않는 전직 '%s'" % str(cid)))
					elif seen_cls.has(str(cid)):
						errs.append(_err("DATA_DUP_ID", path + ".unlocked_classes", id, "해금 전직 중복 '%s'" % str(cid)))
					seen_cls[str(cid)] = true
		var mst = u.get("mastery", null)
		if typeof(mst) != TYPE_DICTIONARY:
			errs.append(_err("DATA_RANGE", path + ".mastery", id, "무기별 숙련 객체 필요"))
		else:
			for w in weapon_ids:
				var mv = mst.get(w, null)
				if typeof(mv) != TYPE_INT or int(mv) < 0:
					errs.append(_err("DATA_RANGE", path + ".mastery." + w, id, "숙련은 0 이상 정수"))
	else:
		if not rules.classes.has(str(u.get("class_id", ""))):
			errs.append(_err("DATA_BAD_ENUM", path + ".class_id", id, "알 수 없는 직업"))
		syn.check_ids(str(u.get("race_id", "")), str(u.get("personality_id", "")), path, id, errs)
		if str(u.get("race_id", "")) == "" or str(u.get("personality_id", "")) == "":
			errs.append(_err("DATA_RANGE", path, id, "종족·성향이 필요"))
	var k = u.get("k", null)
	if typeof(k) != TYPE_INT or int(k) < 0 or int(k) > int(data["training"]["max_k"]):
		errs.append(_err("DATA_RANGE", path + ".k", id, "기량 k 는 0..max_k 정수"))
	var g = u.get("gear", null)
	if typeof(g) != TYPE_DICTIONARY or not rules.weapons.has(str(g.get("weapon_id", ""))):
		errs.append(_err("DATA_BAD_ENUM", path + ".gear.weapon_id", id, "알 수 없는 장비"))
		return
	var xp = g.get("xp", null)
	if typeof(xp) != TYPE_INT or int(xp) < 0 or int(xp) > int(data["equipment_progression"]["xp_cap"]):
		errs.append(_err("DATA_RANGE", path + ".gear.xp", id, "xp 는 0..xp_cap 정수"))
	var opts = g.get("options", null)
	if typeof(opts) != TYPE_DICTIONARY:
		errs.append(_err("DATA_RANGE", path + ".gear.options", id, "옵션 객체 필요"))
		return
	for w in weapon_ids:
		var ov = opts.get(w, null)
		if typeof(ov) != TYPE_INT or int(ov) < 0 or int(ov) > int(rules.options[w]["max_points"]):
			errs.append(_err("DATA_RANGE", path + ".gear.options." + w, id, "옵션 점수는 0..max_points 정수"))


## 런 검증. rules_revision 불일치는 REPLAY_REV_MISMATCH 하나만 돌려주고 즉시 멈춘다.
func validate_run(r) -> Array:
	if typeof(r) != TYPE_DICTIONARY:
		return [_err("DATA_RANGE", "run", "", "런이 객체가 아님")]
	if str(r.get("rules_revision", "")) != str(data["rules_revision"]):
		return [_err("REPLAY_REV_MISMATCH", "run.rules_revision", str(r.get("run_id", "")), "규칙 개정(%s)이 현재(%s)와 달라 불러올 수 없음" % [str(r.get("rules_revision", "")), str(data["rules_revision"])])]
	var errs: Array = []
	var rid: String = str(r.get("run_id", ""))
	if rid == "":
		errs.append(_err("DATA_RANGE", "run.run_id", "", "run_id 필요"))
	if typeof(r.get("seed", null)) != TYPE_INT or int(r["seed"]) < 1 or int(r["seed"]) > MASK32:
		errs.append(_err("DATA_RANGE", "run.seed", rid, "seed 는 1..4294967295 정수"))
	if not _mode_by_id.has(str(r.get("mode_id", ""))):
		errs.append(_err("DATA_MISSING_REF", "run.mode_id", rid, "알 수 없는 모드"))
		return errs
	if not PHASES.has(str(r.get("phase", ""))):
		errs.append(_err("DATA_BAD_ENUM", "run.phase", rid, "알 수 없는 단계"))
	if not REWARD_STEPS.has(str(r.get("reward_step", ""))):
		errs.append(_err("DATA_BAD_ENUM", "run.reward_step", rid, "알 수 없는 보상 단계"))
	var nb: int = final_battle_no(r)
	if typeof(r.get("e", null)) != TYPE_INT or int(r["e"]) < 1 or int(r["e"]) > nb:
		errs.append(_err("DATA_RANGE", "run.e", rid, "전투 번호는 1..%d" % nb))
	if typeof(r.get("cleared_count", null)) != TYPE_INT or int(r["cleared_count"]) < 0 or int(r["cleared_count"]) > nb:
		errs.append(_err("DATA_RANGE", "run.cleared_count", rid, "클리어 수 범위 오류"))
	if typeof(r.get("settled", null)) != TYPE_BOOL:
		errs.append(_err("DATA_RANGE", "run.settled", rid, "bool 필요"))
	if typeof(r.get("loot_reroll_remaining", null)) != TYPE_INT or int(r["loot_reroll_remaining"]) < 0:
		errs.append(_err("DATA_RANGE", "run.loot_reroll_remaining", rid, "0 이상 정수"))
	if r.has("coins") and (typeof(r["coins"]) != TYPE_INT or int(r["coins"]) < 0):
		errs.append(_err("DATA_RANGE", "run.coins", rid, "동전은 0 이상 정수"))
	if r.has("rerolls_used") and (typeof(r["rerolls_used"]) != TYPE_INT or int(r["rerolls_used"]) < 0):
		errs.append(_err("DATA_RANGE", "run.rerolls_used", rid, "0 이상 정수"))
	if r.has("forge_used") and (typeof(r["forge_used"]) != TYPE_INT or int(r["forge_used"]) < 0 or int(r["forge_used"]) > int(tavern["forge_limit"])):
		errs.append(_err("DATA_RANGE", "run.forge_used", rid, "강화 횟수는 0..forge_limit 정수"))
	# PR8-b: 장신구 가방 · 보스 후 추가층 상태(선택 키)
	if r.has("accessories"):
		if typeof(r["accessories"]) != TYPE_ARRAY:
			errs.append(_err("DATA_RANGE", "run.accessories", rid, "장신구 가방은 배열"))
		else:
			for aid in r["accessories"]:
				if typeof(aid) != TYPE_STRING or not rules.has_accessory(aid):
					errs.append(_err("DATA_BAD_ENUM", "run.accessories", rid, "알 수 없는 장신구 '%s'" % str(aid)))
	if r.has("boss_cleared") and typeof(r["boss_cleared"]) != TYPE_BOOL:
		errs.append(_err("DATA_RANGE", "run.boss_cleared", rid, "bool 필요"))
	if r.has("extra_floor") and (typeof(r["extra_floor"]) != TYPE_INT or int(r["extra_floor"]) < 0):
		errs.append(_err("DATA_RANGE", "run.extra_floor", rid, "0 이상 정수"))
	if r.has("extra_failed") and typeof(r["extra_failed"]) != TYPE_BOOL:
		errs.append(_err("DATA_RANGE", "run.extra_failed", rid, "bool 필요"))
	if r.has("verify") and typeof(r["verify"]) != TYPE_BOOL:
		errs.append(_err("DATA_RANGE", "run.verify", rid, "bool 필요"))
	if r.has("verify_floor") and (typeof(r["verify_floor"]) != TYPE_INT or int(r["verify_floor"]) < 0):
		errs.append(_err("DATA_RANGE", "run.verify_floor", rid, "0 이상 정수"))
	if r.has("swap_once") and typeof(r["swap_once"]) != TYPE_BOOL:
		errs.append(_err("DATA_RANGE", "run.swap_once", rid, "bool 필요"))
	# PR8-c: 단순 시작 · 랜덤 이름 상태 · 시작 장신구(선택 키)
	if r.has("simple_start") and typeof(r["simple_start"]) != TYPE_BOOL:
		errs.append(_err("DATA_RANGE", "run.simple_start", rid, "bool 필요"))
	if r.has("name_state") and (typeof(r["name_state"]) != TYPE_INT or int(r["name_state"]) < 1 or int(r["name_state"]) > MASK32):
		errs.append(_err("DATA_RANGE", "run.name_state", rid, "state 는 1..4294967295 정수"))
	if r.has("starter_accessory") and (typeof(r["starter_accessory"]) != TYPE_STRING or (str(r["starter_accessory"]) != "" and not rules.has_accessory(str(r["starter_accessory"])))):
		errs.append(_err("DATA_BAD_ENUM", "run.starter_accessory", rid, "알 수 없는 시작 장신구"))
	var snap = r.get("meta_snapshot", null)
	if typeof(snap) != TYPE_DICTIONARY:
		errs.append(_err("DATA_RANGE", "run.meta_snapshot", rid, "객체 필요"))
	else:
		for u in upgrades:
			var v = snap.get(str(u["id"]), null)
			if typeof(v) != TYPE_INT or int(v) < 0 or int(v) > int(u["max_rank"]):
				errs.append(_err("DATA_RANGE", "run.meta_snapshot." + str(u["id"]), rid, "랭크 범위 오류"))
		if snap.has("nodes"):   # PR4a: 신규 노드 랭크(구버전 런에는 없음 → 0 으로 취급)
			if typeof(snap["nodes"]) != TYPE_DICTIONARY:
				errs.append(_err("DATA_RANGE", "run.meta_snapshot.nodes", rid, "객체 필요"))
			else:
				for nid in new_node_ids:
					var nv = snap["nodes"].get(nid, 0)
					if typeof(nv) != TYPE_INT or int(nv) < 0 or int(nv) > node_max_rank(nid):
						errs.append(_err("DATA_RANGE", "run.meta_snapshot.nodes." + nid, rid, "랭크 범위 오류"))
	for name in STREAMS:
		var st = r.get("rng_states", {}).get(name, null) if typeof(r.get("rng_states", null)) == TYPE_DICTIONARY else null
		var ct = r.get("rng_counts", {}).get(name, null) if typeof(r.get("rng_counts", null)) == TYPE_DICTIONARY else null
		if typeof(st) != TYPE_INT or int(st) < 1 or int(st) > MASK32:
			errs.append(_err("DATA_RANGE", "run.rng_states." + name, rid, "state 는 1..4294967295 정수"))
		if typeof(ct) != TYPE_INT or int(ct) < 0:
			errs.append(_err("DATA_RANGE", "run.rng_counts." + name, rid, "count 는 0 이상 정수"))
	# 명단·배치 대응
	var roster = r.get("roster", null)
	var ids: Dictionary = {}
	if typeof(roster) != TYPE_ARRAY:
		errs.append(_err("DATA_RANGE", "run.roster", rid, "배열 필요"))
		return errs
	for i in range(roster.size()):
		_validate_unit(roster[i], "run.roster[%d]" % i, errs)
		if typeof(roster[i]) == TYPE_DICTIONARY:
			var eid: String = str(roster[i].get("entity_id", ""))
			if ids.has(eid):
				errs.append(_err("DATA_DUP_ID", "run.roster[%d].entity_id" % i, eid, "entity_id 중복"))
			ids[eid] = true
	if roster.size() > party_cap(r):
		errs.append(_err("DATA_RANGE", "run.roster", rid, "파티 상한 초과"))
	var slots = r.get("slots", null)
	var seen: Dictionary = {}
	if typeof(slots) != TYPE_DICTIONARY:
		errs.append(_err("PREPARE_BAD_SLOTS", "run.slots", rid, "객체 필요"))
	else:
		for sid in slot_ids:
			if not slots.has(sid):
				errs.append(_err("PREPARE_BAD_SLOTS", "run.slots." + sid, rid, "칸 키 누락"))
				continue
			var v = slots[sid]
			if v == null:
				continue
			if not ids.has(str(v)):
				errs.append(_err("PREPARE_BAD_SLOTS", "run.slots." + sid, str(v), "배치된 ID 가 명단에 없음"))
			elif seen.has(str(v)):
				errs.append(_err("PREPARE_BAD_SLOTS", "run.slots." + sid, str(v), "한 유닛이 두 칸에 배치됨"))
			seen[str(v)] = true
		# 전투 단계는 전원 배치 필수. 준비 단계의 미배치는 신입 직후에만 허용된다.
		if str(r.get("phase", "")) == "BATTLE" and seen.size() != ids.size():
			errs.append(_err("PREPARE_BAD_SLOTS", "run.slots", rid, "전투 중에는 전원이 배치되어 있어야 함"))
	return errs


func _to_json(x) -> String:
	return JSON.stringify(x)


## 프로필과 런을 같은 커밋으로 저장(각각 임시 쓰기 후 교체; 프로필 먼저). 불러오기 때 last_settled_run_id 로 정합을 맞춘다.
func save_state(profile: Dictionary, run, profile_path: String, run_path: String) -> Dictionary:
	var ptxt: String = _to_json(profile)
	var rtxt: String = _to_json(run) if run != null else "null"
	var tmp_p: String = profile_path + ".tmp"
	var tmp_r: String = run_path + ".tmp"
	# 1) 둘 다 임시 파일에 완전히 쓰고 검증 → 2) 교체. 쓰기 실패 시 기존 저장본은 그대로 남는다.
	for pair in [[tmp_p, ptxt], [tmp_r, rtxt]]:
		var f := FileAccess.open(pair[0], FileAccess.WRITE)
		if f == null:
			return _fail("DATA_RANGE", pair[0], "", "저장 파일을 열 수 없음")
		f.store_string(pair[1])
		f.close()
		if FileAccess.get_file_as_string(pair[0]) != pair[1]:
			return _fail("DATA_RANGE", pair[0], "", "저장 내용 확인 실패")
	if not _commit(tmp_p, profile_path) or not _commit(tmp_r, run_path):
		return _fail("DATA_RANGE", profile_path, "", "저장 교체 실패")
	return {"ok": true, "errors": []}


func _commit(tmp: String, dest: String) -> bool:
	if DirAccess.rename_absolute(tmp, dest) == OK:
		return true
	if FileAccess.file_exists(dest):
		DirAccess.remove_absolute(dest)
	return DirAccess.rename_absolute(tmp, dest) == OK


## JSON 파일 파싱(오류 로그 없이). 반환 {ok, value}
func _parse_file(path: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"ok": false, "value": null}
	return {"ok": true, "value": j.data}


## 불러오기. 프로필 파일이 없으면 새 프로필. 반환 {ok, errors, profile, run}. 개정 불일치는 REPLAY_REV_MISMATCH.
func load_state(profile_path: String, run_path: String) -> Dictionary:
	var profile: Dictionary = new_profile()
	if FileAccess.file_exists(profile_path):
		var pj: Dictionary = _parse_file(profile_path)
		if not pj["ok"] or typeof(pj["value"]) != TYPE_DICTIONARY:
			return {"ok": false, "errors": [_err("DATA_RANGE", profile_path, "", "프로필 JSON 을 읽을 수 없음")], "profile": profile, "run": null}
		profile = Validator.ints_only(pj["value"])
		if not (profile.has("node_ranks") and typeof(profile["node_ranks"]) != TYPE_DICTIONARY):
			migrate_profile(profile)   # 구버전(node_ranks 없음) → 신규 노드 랭크 0. 잘못된 형식은 validate_profile 이 거부
		var perrs: Array = validate_profile(profile)
		if not perrs.is_empty():
			return {"ok": false, "errors": perrs, "profile": new_profile(), "run": null}
	var run = null
	if FileAccess.file_exists(run_path):
		var rj: Dictionary = _parse_file(run_path)
		if not rj["ok"] or (rj["value"] != null and typeof(rj["value"]) != TYPE_DICTIONARY):
			return {"ok": false, "errors": [_err("DATA_RANGE", run_path, "", "런 JSON 을 읽을 수 없음")], "profile": profile, "run": null}
		if rj["value"] != null:
			run = Validator.ints_only(rj["value"])
			var rerrs: Array = validate_run(run)
			if not rerrs.is_empty():
				return {"ok": false, "errors": rerrs, "profile": profile, "run": null}
			# 프로필이 이미 정산을 기록했다면(교체 사이 중단) 런도 정산 완료로 맞춘다 — 중복 지급 방지.
			if profile.get("last_settled_run_id", null) == run["run_id"] and not bool(run["settled"]):
				run["settled"] = true
				run["phase"] = "END"
			# 전투 중 저장은 전투 시작 스냅샷부터 다시 하므로 준비 단계로 되돌린다.
			cancel_battle(run)
	return {"ok": true, "errors": [], "profile": profile, "run": run}
