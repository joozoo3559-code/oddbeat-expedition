extends RefCounted
## Phase 2 데이터 로드·검증기 (PHASE2-CORE-RULES-SPEC §9.1, §9.3)
##
## 실패 시 {ok:false, errors:[{code,path,id,message}]}. 조용히 기본값으로 진행하지 않는다.
## 오류 코드: DATA_DUP_ID · DATA_MISSING_REF · DATA_BAD_ENUM · DATA_RANGE · DATA_COUNT
##   (필수 필드 누락·타입 오류·float/문자열 수치는 DATA_RANGE 로 보고)

const DEFAULT_PATH: String = "res://data/phase2_data.json"
const ID_REGEX: String = "^[A-Za-z0-9_:-]+$"
const BIG: int = 4294967295

const CONSTANT_KEYS: Array = ["tick_ms", "max_ticks", "max_party", "reaction_cd", "max_depth", "shield_duration",
	"min_basic_ticks", "max_basic_ticks", "min_skill_ticks", "max_skill_ticks", "min_atk_pct", "max_atk_pct",
	"min_incoming_pct", "max_incoming_pct", "max_hp_pct", "collision_atk_cap", "collision_period_cap",
	"personality_edge_atk", "personality_edge_period", "default_candidates"]
const TARGET_MODES: Array = ["FRONT", "BACK", "FRONT_ALL"]
const WEAPON_SUFFIX: Dictionary = {"sword": "S", "bow": "B", "staff": "T", "shield": "D"}
const EXPECTED_TAGS: Array = ["N", "C", "T", "P", "W"]
const EXPECTED_WEAPONS: Array = ["sword", "bow", "staff", "shield"]
const EXPECTED_CLASSES: Array = ["W", "M", "R", "H"]
## PR2: 활성 성향 6종(사용자 확정). 나머지 4종은 enabled=false 로 데이터만 보존한다.
const ACTIVE_PERSONALITY_COUNT: int = 6
const PR2_BALANCE_KEYS: Array = ["empath_lonely_atk", "empath_party_atk", "coward_escape_hp_pct", "coward_escape_shard_bonus",
	"impulsive_rage_atk", "impulsive_rage_incoming", "impulsive_rage_ticks", "cautious_special_reduction_pct"]
const UI_TEXT_KEYS: Array = ["sociopath_crowded", "sociopath_isolated", "sociopath_frenzy", "empath_lonely", "empath_party",
	"greedy_watch", "coward_ready", "impulsive_rage", "cautious_guard", "tactical_escape", "greedy_snatch",
	"impulsive_ready", "cautious_ready", "badge_suffix", "edge_blocked", "warn_row", "result_WIN", "result_LOSS", "result_TIMEOUT", "result_ESCAPE",
	## PR3: 런 루프·로비·보상·정산 화면 문구
	"run_title", "run_shard", "run_lobby_hint", "run_btn_new", "run_btn_continue", "run_btn_abandon",
	"run_abandon_confirm", "run_abandon_yes", "run_abandon_no", "run_btn_classic", "run_btn_preview",
	"run_btn_buy", "run_rank", "run_next_cost", "run_max_rank", "run_short", "run_active_run",
	"meta_label_meta_hp", "meta_label_meta_atk", "meta_label_unlock_start4", "meta_label_unlock_recruit4",
	"meta_label_unlock_loot_reroll", "meta_label_unlock_starter", "meta_desc_meta_hp", "meta_desc_meta_atk",
	"meta_desc_unlock_start4", "meta_desc_unlock_recruit4", "meta_desc_unlock_loot_reroll",
	"meta_desc_unlock_starter", "run_draft_title", "run_draft_title_multi", "run_draft_confirm", "run_starter_title", "run_unit_line",
	"run_unit_pers", "run_unit_weapon", "run_unit_grade", "run_progress", "run_prep_hint", "run_place_hint",
	"run_need_place", "run_party_cap", "run_auto", "run_start", "run_battling", "run_sound_on", "run_sound_off",
	"run_btn_reward", "run_btn_settle", "run_loot_title", "run_drop_line", "run_btn_replace", "run_btn_absorb",
	"run_loss", "run_no_change", "run_reroll", "greedy_snatch_hint", "run_gear_line", "run_skill_same",
	"run_skill_change", "run_row_warn_gone", "run_row_warn_keep", "run_row_warn_new", "run_recruit_title",
	"run_train_title", "run_btn_recruit", "run_btn_train", "run_party_full", "run_empath_plus",
	"run_cand_count", "run_k_max", "run_train_line", "run_recruit_info", "run_settle_title", "run_cleared",
	"run_gain", "run_gain_base", "run_gain_escape", "run_gain_zero", "run_total", "run_btn_lobby", "run_saved",
	"run_load_failed", "run_row_front", "run_row_back", "run_unplaced", "run_detail_hint", "run_claimed", "run_snatch_detail", "run_result_hint",
	## PR4a: 여관 상점(동전·판매·리롤·잭팟) · 3갈래 노드 트리
	"tavern_title", "tavern_coins", "tavern_win_coins", "tavern_btn_sell", "tavern_sell_gain", "tavern_sell_note", "tavern_sold",
	"tavern_btn_reroll", "tavern_cost", "tavern_free", "tavern_train_cost", "tavern_need_coins", "tavern_reroll_hint",
	"tavern_jackpot", "tavern_jackpot_hint", "tavern_solo_jackpot", "tavern_loot_note",
	## PR6: 여관 장비 강화(동전 소비처)
	"tavern_forge_title", "tavern_forge_hint", "tavern_forge_btn", "tavern_forge_done", "tavern_forge_max", "tavern_forge_xp_max",
	"node_branch_party", "node_branch_solo", "node_branch_tavern", "node_locked", "node_done",
	"meta_label_unlock_party5", "meta_desc_unlock_party5", "meta_label_solo_train_boost", "meta_desc_solo_train_boost",
	"meta_label_tavern_start_coin", "meta_desc_tavern_start_coin", "meta_label_tavern_sell_bonus", "meta_desc_tavern_sell_bonus",
	"meta_label_tavern_reroll_discount", "meta_desc_tavern_reroll_discount",
	## PR5: 타이틀 화면
	"run_title_logo", "run_btn_start_game", "run_btn_to_title",
	## PR8-a: 소질·무기 역할·2슬롯(무기/장신구)·무기 맞바꾸기·마력 표식
	"pr8_talent_line", "pr8_role_line", "pr8_slots_line", "pr8_slot_empty", "pr8_roster_line", "pr8_swap_btn",
	"pr8_swap_pick", "pr8_swap_done", "pr8_swap_same", "pr8_swap_state", "pr8_mastery_line", "pr8_detail_talent",
	"pr8_talent_combat_sense", "pr8_talent_mana_affinity", "pr8_talent_tough_body", "pr8_talent_life_affinity",
	"pr8_mark_applied", "pr8_mark_consumed", "pr8_talent_trigger", "pr8_absorb_off", "pr8_forge_off",
	## PR8-b: 연쇄 장신구 6종 · 1차 전직 3종 · 보스 후 한 층 더 · 검증 모드 · 클릭 정보 카드
	"pr8_acc_life_amulet_popup", "pr8_acc_engrave_crystal_popup", "pr8_acc_resonance_ring_popup", "pr8_acc_rupture_stone_popup",
	"pr8_acc_revenge_emblem_popup", "pr8_acc_vampire_ring_popup", "pr8_acc_life_amulet_desc", "pr8_acc_engrave_crystal_desc",
	"pr8_acc_resonance_ring_desc", "pr8_acc_rupture_stone_desc", "pr8_acc_revenge_emblem_desc", "pr8_acc_vampire_ring_desc",
	"pr8_class_spellblade_popup", "pr8_class_guardian_mage_popup", "pr8_class_paladin_popup", "pr8_class_spellblade_desc",
	"pr8_class_guardian_mage_desc", "pr8_class_paladin_desc", "pr8_class_hint", "pr8_class_hint_title", "pr8_class_none",
	"pr8_class_unlocked", "pr8_acc_slot_none", "pr8_card_title", "pr8_card_hint", "pr8_roster_chip", "pr8_weapon_pick",
	"pr8_acc_btn", "pr8_acc_pick", "pr8_acc_none_btn", "pr8_acc_done", "pr8_weapon_done", "pr8_verify_btn", "pr8_verify_banner",
	"pr8_verify_retry", "pr8_verify_win", "pr8_verify_progress", "pr8_boss_choice_title", "pr8_boss_choice_hint",
	"pr8_boss_confirm_btn", "pr8_boss_settle_btn", "pr8_boss_deeper_btn", "pr8_boss_floor_line", "pr8_boss_confirm_line", "pr8_boss_extra_line",
	"pr8_boss_drop_line", "pr8_boss_lost_line", "pr8_gain_extra", "pr8_progress_extra", "pr8_run_battling",
	## PR8-c: 단순 시작(3장 중 1명) · 랜덤 이름 · 안내 문구 3줄 · 소질/성향 툴팁
	"pr8_draft_title", "pr8_guide_accessory", "pr8_guide_swap",
	"pr8_pers_tip_sociopath", "pr8_pers_tip_empath", "pr8_pers_tip_coward", "pr8_pers_tip_greedy", "pr8_pers_tip_impulsive", "pr8_pers_tip_cautious",
	"pr8_roster_chip_name", "pr8_card_title_name",
	"pr8_cand_pers_line", "pr8_cand_talent_line", "pr8_cand_weapon_line",
	## PR9-a: 2라운드 교대 결전 · 1R 자리 교체 1회 · 클릭 정보 카드(공격 타이밍·우선순위·보호)
	"pr9_banner_r1", "pr9_banner_r2", "pr9_protect_float", "pr9_charge_float", "pr9_burst_float", "pr9_counter_float",
	"pr9_swap_title", "pr9_swap_hint", "pr9_swap_pick_hint", "pr9_swap_keep_btn", "pr9_swap_done_float",
	"pr9_swap_toggle_on", "pr9_swap_toggle_off", "pr9_timing_sword", "pr9_timing_shield", "pr9_timing_bow",
	"pr9_timing_staff", "pr9_timing_enemy", "pr9_timing_enemy_ranged", "pr9_priority_front", "pr9_priority_back",
	"pr9_protect_shield", "pr9_protect_shield_back", "pr9_protect_target", "pr9_protect_none",
	"pr9_card_timing", "pr9_card_priority", "pr9_card_protect", "pr9_card_charge"]
## PR9-a: 2라운드 교대 결전 — 페이즈 순서(고정) · 소질 연결 4종
const PR9_PHASES: Array = ["protect", "bow_preempt", "melee_exchange", "staff_charge", "round1_end",
	"staff_burst", "resolve", "bow_follow", "melee_reattack", "judge"]
const PR9_TALENT_LINKS: Array = ["combat_sense", "mana_affinity", "tough_body", "life_affinity"]
## PR8-a: 공통 전투 이벤트 버스 훅 8종(순서 고정)
const PR8_HOOKS: Array = ["on_attack_hit", "on_damage_taken", "on_heal", "on_shield_gained",
	"on_shield_broken", "on_mark_applied", "on_kill", "on_bonus_damage"]
## PR8-a: 무기 4종 → 기본 역할 4종(검/방패/지팡이/활). 역할 id 순서는 데이터 순서.
const PR8_ROLE_WEAPONS: Array = ["sword", "shield", "staff", "bow"]
const PR8_TALENT_TYPES: Array = ["bonus_damage", "apply_mark", "first_hp_shield", "self_heal"]
const PR8_TALENT_COUNT: int = 4
## PR8-b: 연쇄 장신구 6종 — (id, trigger 훅, effect 타입) 계약. 순서는 데이터 순서(표시 순서).
const PR8_ACCESSORY_COUNT: int = 6
const PR8_ACCESSORY_TRIGGERS: Array = ["on_heal", "on_shield_gained", "on_mark_applied", "on_shield_broken", "on_damage_taken", "on_kill"]
const PR8_ACCESSORY_EFFECTS: Array = ["heal_shield", "shield_mark", "mark_bonus_damage", "break_bonus_damage", "taken_bonus_damage", "kill_heal"]
## PR8-b: 1차 전직 3종 (id, talent, weapon, effect). 체크리스트 순서(마검사·수호술사·성기사).
const PR8_FIRST_CLASS_COUNT: int = 3
const PR8_FIRST_CLASS_KEYS: Array = ["spellblade", "guardian_mage", "paladin"]
const PR8_FIRST_CLASS_EFFECTS: Array = ["basic_apply_mark", "shield_break_apply_mark", "heal_lowest_ally"]
const PR8_EXTRA_FLOOR_KEYS: Array = ["hp_pct_add", "atk_pct_add", "gold_per_floor", "accessory_drop"]
const TAVERN_KEYS: Array = ["start_coins", "win_coins", "recruit_cost", "reroll_cost", "sell_base", "sell_grade_bonus", "sell_option_bonus",
	"forge_cost", "forge_xp_gain", "forge_limit"]
const NODE_BRANCHES: Array = ["party", "solo", "tavern"]
const NODE_EFFECT_KEYS: Array = ["party_cap_add", "train_extra", "start_coins_add", "sell_add", "free_rerolls_per_reward"]
const NODE_COUNT: int = 11

# ───────────────────────── 로드 ─────────────────────────

## JSON 숫자는 float 로 들어오므로 정수값이면 int 로 바꾼다. 소수는 float 로 남겨 검증기가 거부한다.
static func ints_only(v):
	match typeof(v):
		TYPE_FLOAT:
			if v == floor(v) and absf(v) < 9007199254740992.0:
				return int(v)
			return v
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v.keys():
				out[k] = ints_only(v[k])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for x in v:
				arr.append(ints_only(x))
			return arr
	return v


## 파일을 읽고 정수 정규화 + 검증한다. 반환 {ok, data, errors}
static func load_file(path: String = DEFAULT_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "data": {}, "errors": [_e("DATA_MISSING_REF", path, "", "데이터 파일이 없습니다")]}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "data": {}, "errors": [_e("DATA_RANGE", path, "", "JSON 파싱 실패 또는 최상위가 객체가 아님")]}
	var d: Dictionary = ints_only(parsed)
	var res: Dictionary = validate(d)
	return {"ok": res["ok"], "data": d, "errors": res["errors"]}


static func _e(code: String, path: String, id: String, msg: String) -> Dictionary:
	return {"code": code, "path": path, "id": id, "message": msg}


static func has_code(res: Dictionary, code: String) -> bool:
	for e in res["errors"]:
		if e["code"] == code:
			return true
	return false


## PR2 미리보기 샘플 파티: 활성 성향·실제 종족/직업/장비만 쓰고 슬롯 배치가 명단과 1:1 이어야 한다.
static func _validate_sample_party(d: Dictionary, errs: Array) -> void:
	var sp: Dictionary = _obj(d, "sample_party", "", "", errs)
	if sp.is_empty():
		return
	var races: Dictionary = {}
	for r in d.get("races", []):
		races[r.get("id", "")] = true
	var classes: Dictionary = {}
	for c in d.get("classes", []):
		classes[c.get("id", "")] = true
	var weapons: Dictionary = {}
	for w in d.get("weapons", []):
		weapons[w.get("id", "")] = true
	var active: Dictionary = {}
	for p in d.get("personalities", []):
		if typeof(p) == TYPE_DICTIONARY and typeof(p.get("enabled", null)) == TYPE_BOOL and p.get("enabled") == true:
			active[p.get("id", "")] = true
	var enc_ok: bool = false
	for e in d.get("encounters", []):
		enc_ok = enc_ok or e.get("id", "") == sp.get("encounter_id", null)
	if not enc_ok:
		errs.append(_e("DATA_MISSING_REF", "sample_party.encounter_id", str(sp.get("encounter_id", "")), "전투 편성 없음"))
	var roster = sp.get("roster", [])
	if typeof(roster) != TYPE_ARRAY or roster.is_empty() or roster.size() > 6:
		errs.append(_e("DATA_COUNT", "sample_party.roster", "", "샘플 명단은 1~6명"))
		return
	var ids: Dictionary = {}
	for i in range(roster.size()):
		var u = roster[i]
		var p: String = "sample_party.roster[%d]" % i
		if typeof(u) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", p, "", "객체가 아님"))
			continue
		var id: String = str(u.get("entity_id", ""))
		if ids.has(id):
			errs.append(_e("DATA_DUP_ID", p + ".entity_id", id, "entity_id 중복"))
		ids[id] = true
		if not races.has(u.get("race_id", "")):
			errs.append(_e("DATA_MISSING_REF", p + ".race_id", id, "종족 없음"))
		if not classes.has(u.get("class_id", "")):
			errs.append(_e("DATA_MISSING_REF", p + ".class_id", id, "직업 없음"))
		if not active.has(u.get("personality_id", "")):
			errs.append(_e("DATA_BAD_ENUM", p + ".personality_id", id, "샘플 파티는 활성 성향만 쓸 수 있음"))
		var gear = u.get("gear", {})
		if typeof(gear) != TYPE_DICTIONARY or not weapons.has(gear.get("weapon_id", "")):
			errs.append(_e("DATA_MISSING_REF", p + ".gear.weapon_id", id, "장비 없음"))
	var slots = sp.get("slots", {})
	var seen: Dictionary = {}
	if typeof(slots) == TYPE_DICTIONARY:
		for sid in slots.keys():
			var eid: String = str(slots[sid])
			if not ids.has(eid) or seen.has(eid):
				errs.append(_e("PREPARE_BAD_SLOTS", "sample_party.slots." + str(sid), eid, "배치가 명단과 1:1 이 아님"))
			seen[eid] = true
		if slots.size() != roster.size():
			errs.append(_e("PREPARE_BAD_SLOTS", "sample_party.slots", "", "명단 전원이 배치되어야 함"))
	else:
		errs.append(_e("DATA_RANGE", "sample_party.slots", "", "객체가 아님"))


## PR2 표시 문구(UI 는 이 문구만 읽는다).
static func _validate_ui_text(d: Dictionary, errs: Array) -> void:
	var ut: Dictionary = _obj(d, "ui_text", "", "", errs)
	for k in UI_TEXT_KEYS:
		_str(ut, k, "ui_text", "", errs)


## PR4a: 여관 상점 수치(동전 경제). 코드에 매직 넘버를 두지 않도록 전부 여기서 읽는다.
static func _validate_tavern(d: Dictionary, errs: Array) -> void:
	var tv: Dictionary = _obj(d, "tavern", "", "", errs)
	for k in TAVERN_KEYS:
		_int(tv, k, "tavern", "", errs, 0, 1000)
	if int(_geti(tv, "recruit_cost", 1)) < 1:
		errs.append(_e("DATA_RANGE", "tavern.recruit_cost", "", "영입 비용은 1 이상"))
	if int(_geti(tv, "forge_cost", 1)) < 1:
		errs.append(_e("DATA_RANGE", "tavern.forge_cost", "", "강화 비용은 1 이상"))
	if int(_geti(tv, "forge_xp_gain", 1)) < 1:
		errs.append(_e("DATA_RANGE", "tavern.forge_xp_gain", "", "강화 경험 증가는 1 이상"))
	var fl: int = int(_geti(tv, "forge_limit", 1))
	if fl < 1 or fl > 5:
		errs.append(_e("DATA_RANGE", "tavern.forge_limit", "", "강화 한도는 1~5"))
	var sw: Dictionary = _obj(tv, "standard_weapons", "tavern", "", errs)
	for c in EXPECTED_CLASSES:
		var w: String = _str(sw, c, "tavern.standard_weapons", "", errs)
		if w != "" and not (w in EXPECTED_WEAPONS):
			errs.append(_e("DATA_BAD_ENUM", "tavern.standard_weapons." + c, "", "알 수 없는 장비 '%s'" % w))
	var sr: Dictionary = _obj(tv, "standard_rows", "tavern", "", errs)
	for c2 in EXPECTED_CLASSES:
		_enum(sr, c2, ["F", "B"], "tavern.standard_rows", "", errs)
	_int(tv, "beginner_passes", "tavern", "", errs, 0, 5)


## PR4a: meta.node_tree — 노드 11개(기존 6 + 신규 5), 3갈래, 선행 참조 무결성, 기존 6종은 meta.upgrades 와 같은 랭크·비용.
static func _validate_node_tree(_d: Dictionary, meta: Dictionary, errs: Array) -> void:
	var nt = meta.get("node_tree", null)
	if typeof(nt) != TYPE_DICTIONARY:
		errs.append(_e("DATA_RANGE", "meta.node_tree", "", "필수 객체 누락 또는 타입 오류"))
		return
	var branches = nt.get("branches", null)
	if typeof(branches) != TYPE_ARRAY or branches.size() != NODE_BRANCHES.size():
		errs.append(_e("DATA_COUNT", "meta.node_tree.branches", "", "갈래 3개(party/solo/tavern) 필요"))
	var nodes = nt.get("nodes", null)
	if typeof(nodes) != TYPE_ARRAY or nodes.size() != NODE_COUNT:
		errs.append(_e("DATA_COUNT", "meta.node_tree.nodes", "", "노드 %d개 필요" % NODE_COUNT))
	if typeof(nodes) != TYPE_ARRAY:
		return
	var ups_by_id: Dictionary = {}
	var ups = meta.get("upgrades", [])
	if typeof(ups) == TYPE_ARRAY:
		for u in ups:
			if typeof(u) == TYPE_DICTIONARY:
				ups_by_id[str(u.get("id", ""))] = u
	var idx: Dictionary = {}
	for i in range(nodes.size()):
		var path: String = "meta.node_tree.nodes[%d]" % i
		if typeof(nodes[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", path, "", "객체 아님"))
			continue
		var nd: Dictionary = nodes[i]
		var id: String = _str(nd, "id", path, "", errs, true)
		if idx.has(id):
			errs.append(_e("DATA_DUP_ID", path + ".id", id, "노드 ID 중복"))
		idx[id] = nd
	for i in range(nodes.size()):
		if typeof(nodes[i]) != TYPE_DICTIONARY:
			continue
		var nd2: Dictionary = nodes[i]
		var path2: String = "meta.node_tree.nodes[%d]" % i
		var id2: String = str(nd2.get("id", ""))
		_enum(nd2, "branch", NODE_BRANCHES, path2, id2, errs)
		var tier: int = _int(nd2, "tier", path2, id2, errs, 1, 5)
		_int(nd2, "row", path2, id2, errs, 0, 9)
		_int(nd2, "col", path2, id2, errs, 0, 2)
		var mr: int = _int(nd2, "max_rank", path2, id2, errs, 1, 10)
		var costs = nd2.get("costs", null)
		if typeof(costs) != TYPE_ARRAY or costs.size() != mr:
			errs.append(_e("DATA_COUNT", path2 + ".costs", id2, "costs 개수는 max_rank 와 같아야 함"))
		else:
			for j in range(costs.size()):
				if typeof(costs[j]) != TYPE_INT or costs[j] <= 0:
					errs.append(_e("DATA_RANGE", "%s.costs[%d]" % [path2, j], id2, "가격은 양의 정수"))
		var req = nd2.get("requires", null)
		if typeof(req) != TYPE_ARRAY:
			errs.append(_e("DATA_RANGE", path2 + ".requires", id2, "배열 필요"))
		else:
			for r in req:
				if not idx.has(str(r)):
					errs.append(_e("DATA_MISSING_REF", path2 + ".requires", id2, "선행 노드 없음: %s" % str(r)))
				elif int(_geti(idx[str(r)], "tier", 0)) >= tier:
					errs.append(_e("DATA_RANGE", path2 + ".requires", id2, "선행 노드는 더 앞 티어여야 함: %s" % str(r)))
		var ef = nd2.get("effect", null)
		if typeof(ef) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", path2 + ".effect", id2, "객체 필요"))
		else:
			for k in ef.keys():
				if not (str(k) in NODE_EFFECT_KEYS):
					errs.append(_e("DATA_BAD_ENUM", path2 + ".effect." + str(k), id2, "알 수 없는 노드 효과"))
				elif typeof(ef[k]) != TYPE_INT or ef[k] < 0 or ef[k] > 10:
					errs.append(_e("DATA_RANGE", path2 + ".effect." + str(k), id2, "0..10 정수"))
		# 기존 업그레이드 노드는 meta.upgrades 와 같은 랭크·비용(랭크 저장처 = profile.upgrades)
		if ups_by_id.has(id2):
			var up: Dictionary = ups_by_id[id2]
			if int(up.get("max_rank", -1)) != mr or JSON.stringify(up.get("costs", [])) != JSON.stringify(costs):
				errs.append(_e("DATA_RANGE", path2, id2, "meta.upgrades 와 max_rank·costs 가 같아야 함"))
	for u_id in ups_by_id.keys():
		if not idx.has(u_id):
			errs.append(_e("DATA_MISSING_REF", "meta.node_tree.nodes", u_id, "기존 업그레이드가 노드 트리에 없음"))
	for b in NODE_BRANCHES:
		var n: int = 0
		for k in idx.keys():
			if str(idx[k].get("branch", "")) == b:
				n += 1
		if n == 0:
			errs.append(_e("DATA_COUNT", "meta.node_tree.nodes", b, "갈래에 노드가 없음"))


## PR4a: classes[].weapon_row_bonus(선택) — 특정 줄·장비 조합의 스킬 피해 보너스(%p).
static func _validate_weapon_row_bonus(d: Dictionary, errs: Array) -> void:
	var cl = d.get("classes", [])
	if typeof(cl) != TYPE_ARRAY:
		return
	for i in range(cl.size()):
		if typeof(cl[i]) != TYPE_DICTIONARY or not cl[i].has("weapon_row_bonus"):
			continue
		var cid: String = str(cl[i].get("id", ""))
		var wb = cl[i]["weapon_row_bonus"]
		var path: String = "classes[%d].weapon_row_bonus" % i
		if typeof(wb) != TYPE_ARRAY:
			errs.append(_e("DATA_RANGE", path, cid, "배열 필요"))
			continue
		for j in range(wb.size()):
			if typeof(wb[j]) != TYPE_DICTIONARY:
				errs.append(_e("DATA_RANGE", "%s[%d]" % [path, j], cid, "객체 아님"))
				continue
			_enum(wb[j], "row", ["F", "B"], "%s[%d]" % [path, j], cid, errs)
			_enum(wb[j], "weapon_id", EXPECTED_WEAPONS, "%s[%d]" % [path, j], cid, errs)
			_int(wb[j], "skill_atk_pct_add", "%s[%d]" % [path, j], cid, errs, 0, 100)


static func encs_in(d: Dictionary) -> Dictionary:
	var m: Dictionary = {}
	for e in d.get("encounters", []):
		if typeof(e) == TYPE_DICTIONARY:
			m[str(e.get("id", ""))] = true
	return m


## 활성 성향 id 인지(비활성은 금지).
static func _is_active_personality(d: Dictionary, id: String) -> bool:
	for p in d.get("personalities", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == id:
			return bool(p.get("enabled", true))
	return false


## PR8-a: 소질 4종·무기 역할 4종·이벤트 훅·역할 2인 배지·장신구 슬롯(구조만). 기존 classes/races/badges 는 그대로 둔다.
static func _validate_pr8(d: Dictionary, errs: Array) -> void:
	if not d.has("pr8"):
		errs.append(_e("DATA_RANGE", "pr8", "", "PR8 규칙 객체 누락"))
		return
	var p8: Dictionary = _obj(d, "pr8", "", "", errs)
	if p8.is_empty():
		return
	_int(p8, "shield_cap_pct", "pr8", "", errs, 1, 100)
	_int(p8, "mark_bonus_pct", "pr8", "", errs, 1, 200)
	_int(p8, "mastery_per_win", "pr8", "", errs, 1, 10)
	var hooks = p8.get("event_hooks", null)
	if typeof(hooks) != TYPE_ARRAY or hooks.size() != PR8_HOOKS.size():
		errs.append(_e("DATA_COUNT", "pr8.event_hooks", "", "이벤트 훅은 정확히 %d종" % PR8_HOOKS.size()))
	else:
		for i in range(PR8_HOOKS.size()):
			if hooks[i] != PR8_HOOKS[i]:
				errs.append(_e("DATA_BAD_ENUM", "pr8.event_hooks[%d]" % i, "", "훅 순서·이름은 %s" % PR8_HOOKS[i]))
	# 역할 4종: 무기 4종과 1:1, 직업 배지·스킬 참조 무결성
	var weapons: Dictionary = {}
	for w in d.get("weapons", []):
		if typeof(w) == TYPE_DICTIONARY:
			weapons[w.get("id", "")] = true
	var skills: Dictionary = {}
	for sk in d.get("skills", []):
		if typeof(sk) == TYPE_DICTIONARY:
			skills[sk.get("id", "")] = true
	var roles_a = p8.get("roles", null)
	var role_ids: Dictionary = {}
	var role_weapons: Dictionary = {}
	if typeof(roles_a) != TYPE_ARRAY or roles_a.size() != PR8_ROLE_WEAPONS.size():
		errs.append(_e("DATA_COUNT", "pr8.roles", "", "역할은 정확히 %d종(무기 4종과 1:1)" % PR8_ROLE_WEAPONS.size()))
		roles_a = []
	for i in range(roles_a.size()):
		if typeof(roles_a[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", "pr8.roles[%d]" % i, "", "객체 아님"))
			continue
		var rl: Dictionary = roles_a[i]
		var p: String = "pr8.roles[%d]" % i
		var rid: String = _str(rl, "id", p, "", errs, true)
		if role_ids.has(rid):
			errs.append(_e("DATA_DUP_ID", p + ".id", rid, "역할 ID 중복"))
		role_ids[rid] = true
		_str(rl, "label", p, rid, errs)
		var wid: String = _str(rl, "weapon_id", p, rid, errs)
		_ref(wid, weapons, p + ".weapon_id", rid, errs)
		if wid != "" and role_weapons.has(wid):
			errs.append(_e("DATA_DUP_ID", p + ".weapon_id", rid, "같은 무기에 역할이 둘 이상"))
		role_weapons[wid] = rid
		_int(rl, "hp", p, rid, errs, 1, BIG)
		_int(rl, "atk", p, rid, errs, 1, BIG)
		_int(rl, "basic_ticks", p, rid, errs, _geti(d["constants"], "min_basic_ticks", 12), _geti(d["constants"], "max_basic_ticks", 90))
		_enum(rl, "basic_target", TARGET_MODES, p, rid, errs)
		_enum(rl, "preferred_row", ["F", "B"], p, rid, errs)
		_enum(rl, "range", ["melee", "ranged"], p, rid, errs)
		var sid: String = _str(rl, "skill_id", p, rid, errs)
		_ref(sid, skills, p + ".skill_id", rid, errs)
		if rl.has("start_shield_pct"):
			_int(rl, "start_shield_pct", p, rid, errs, 1, 100)
			_int(rl, "start_shield_ticks", p, rid, errs, 1, _geti(d["constants"], "max_ticks", 1200))
		var rms = rl.get("row_mods", null)
		if typeof(rms) != TYPE_ARRAY or rms.size() != 2:
			errs.append(_e("DATA_COUNT", p + ".row_mods", rid, "row_mods 는 F,B 2개"))
		else:
			var want: Array = ["F", "B"]
			for j in range(2):
				if typeof(rms[j]) != TYPE_DICTIONARY:
					errs.append(_e("DATA_RANGE", "%s.row_mods[%d]" % [p, j], rid, "객체 아님"))
					continue
				var rp: String = "%s.row_mods[%d]" % [p, j]
				if _enum(rms[j], "row", want, rp, rid, errs) != want[j]:
					errs.append(_e("DATA_BAD_ENUM", rp + ".row", rid, "row 순서는 F,B"))
				_int(rms[j], "out_pct", rp, rid, errs, 1, 300)
				_int(rms[j], "incoming_pct_add", rp, rid, errs, 0, 160)
				_int(rms[j], "period_add", rp, rid, errs, -90, 90)
				_bool(rms[j], "shield_removes_negative", rp, rid, errs)
	for w2 in weapons.keys():
		if not role_weapons.has(w2):
			errs.append(_e("DATA_COUNT", "pr8.roles", w2, "무기 %s 에 대응하는 역할이 없음" % w2))
	# 소질 4종: 효과 타입·수치
	var talents_a = p8.get("talents", null)
	var talent_ids: Dictionary = {}
	if typeof(talents_a) != TYPE_ARRAY or talents_a.size() != PR8_TALENT_COUNT:
		errs.append(_e("DATA_COUNT", "pr8.talents", "", "소질은 정확히 %d종" % PR8_TALENT_COUNT))
		talents_a = []
	for i in range(talents_a.size()):
		if typeof(talents_a[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", "pr8.talents[%d]" % i, "", "객체 아님"))
			continue
		var tl: Dictionary = talents_a[i]
		var p: String = "pr8.talents[%d]" % i
		var tid: String = _str(tl, "id", p, "", errs, true)
		if talent_ids.has(tid):
			errs.append(_e("DATA_DUP_ID", p + ".id", tid, "소질 ID 중복"))
		talent_ids[tid] = true
		_str(tl, "label", p, tid, errs)
		var dk: String = _str(tl, "desc_key", p, tid, errs)
		if dk != "" and not d.get("ui_text", {}).has(dk):
			errs.append(_e("DATA_MISSING_REF", p + ".desc_key", tid, "ui_text 에 문구 없음: %s" % dk))
		var ef = tl.get("effect", null)
		if typeof(ef) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", p + ".effect", tid, "객체 필요"))
			continue
		var et: String = _enum(ef, "type", PR8_TALENT_TYPES, p + ".effect", tid, errs)
		if et == "bonus_damage" or et == "apply_mark" or et == "self_heal":
			var ev: int = _int(ef, "every", p + ".effect", tid, errs, 1, 10)
			if ev != 2:
				errs.append(_e("DATA_RANGE", p + ".effect.every", tid, "기본 공격 적중 간격은 2"))
		if et == "bonus_damage" or et == "first_hp_shield" or et == "self_heal":
			_int(ef, "pct", p + ".effect", tid, errs, 1, 100)
	# 역할 2인 배지 4종(구 classes 배지와 같은 구조, member_id = 역할 id)
	var rb_a = p8.get("role_badges", null)
	var rb_ids: Dictionary = {}
	if typeof(rb_a) != TYPE_ARRAY or rb_a.size() != PR8_ROLE_WEAPONS.size():
		errs.append(_e("DATA_COUNT", "pr8.role_badges", "", "역할 배지는 정확히 %d종" % PR8_ROLE_WEAPONS.size()))
		rb_a = []
	for i in range(rb_a.size()):
		if typeof(rb_a[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", "pr8.role_badges[%d]" % i, "", "객체 아님"))
			continue
		var bd: Dictionary = rb_a[i]
		var p: String = "pr8.role_badges[%d]" % i
		var bid: String = _str(bd, "id", p, "", errs, true)
		if rb_ids.has(bid):
			errs.append(_e("DATA_DUP_ID", p + ".id", bid, "역할 배지 ID 중복"))
		rb_ids[bid] = true
		if _enum(bd, "axis", ["class"], p, bid, errs) == "class":
			_ref(_str(bd, "member_id", p, bid, errs), role_ids, p + ".member_id", bid, errs)
		_int(bd, "min_count", p, bid, errs, 2, 2)
		_int(bd, "max_stacks", p, bid, errs, 1, 1)
		_int(bd, "hp_pct_add", p, bid, errs, 0, 400)
		_int(bd, "atk_pct_add", p, bid, errs, 0, 350)
		_int(bd, "damage_reduction_pct", p, bid, errs, 0, 100)
		_int(bd, "skill_atk_pct_add", p, bid, errs, 0, 350)
		_int(bd, "basic_ticks_add", p, bid, errs, -90, 90)
		_int(bd, "skill_ticks_add", p, bid, errs, -200, 200)
		_int(bd, "heal_pct_add", p, bid, errs, 0, 400)
	# PR8-b: 연쇄 장신구 6종 — 트리거 훅·효과·수치·문구 참조
	var acc = p8.get("accessories", null)
	if typeof(acc) != TYPE_ARRAY:
		errs.append(_e("DATA_RANGE", "pr8.accessories", "", "장신구 목록은 배열"))
		acc = []
	elif acc.size() != PR8_ACCESSORY_COUNT:
		errs.append(_e("DATA_COUNT", "pr8.accessories", "", "장신구는 정확히 %d종" % PR8_ACCESSORY_COUNT))
	var acc_ids: Dictionary = {}
	for i in range(acc.size()):
		if typeof(acc[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", "pr8.accessories[%d]" % i, "", "객체 아님"))
			continue
		var ac: Dictionary = acc[i]
		var pa: String = "pr8.accessories[%d]" % i
		var aid: String = _str(ac, "id", pa, "", errs, true)
		if acc_ids.has(aid):
			errs.append(_e("DATA_DUP_ID", pa + ".id", aid, "장신구 ID 중복"))
		acc_ids[aid] = true
		_str(ac, "label", pa, aid, errs)
		var trig: String = _enum(ac, "trigger", PR8_HOOKS, pa, aid, errs)
		var eff: String = _enum(ac, "effect", PR8_ACCESSORY_EFFECTS, pa, aid, errs)
		var need_trig: String = str(PR8_ACCESSORY_TRIGGERS[i]) if i < PR8_ACCESSORY_TRIGGERS.size() else ""
		var need_eff: String = str(PR8_ACCESSORY_EFFECTS[i]) if i < PR8_ACCESSORY_EFFECTS.size() else ""
		if trig != "" and trig != need_trig:
			errs.append(_e("DATA_BAD_ENUM", pa + ".trigger", aid, "장신구 %d 의 청취 훅은 %s" % [i, need_trig]))
		if eff != "" and eff != need_eff:
			errs.append(_e("DATA_BAD_ENUM", pa + ".effect", aid, "장신구 %d 의 효과는 %s" % [i, need_eff]))
		if eff == "heal_shield" or eff == "kill_heal":
			_int(ac, "pct", pa, aid, errs, 1, 100)
		elif eff == "mark_bonus_damage" or eff == "break_bonus_damage" or eff == "taken_bonus_damage":
			_int(ac, "pct", pa, aid, errs, 1, 200)
		else:
			_int(ac, "pct", pa, aid, errs, 0, 0)
		var pk: String = _str(ac, "popup_key", pa, aid, errs)
		if pk != "" and not d.get("ui_text", {}).has(pk):
			errs.append(_e("DATA_MISSING_REF", pa + ".popup_key", aid, "ui_text 에 팝업 문구 없음: %s" % pk))
		var dk2: String = _str(ac, "desc_key", pa, aid, errs)
		if dk2 != "" and not d.get("ui_text", {}).has(dk2):
			errs.append(_e("DATA_MISSING_REF", pa + ".desc_key", aid, "ui_text 에 설명 문구 없음: %s" % dk2))
	# PR8-b: 1차 전직 3종 — 소질·무기·숙련 조건·효과·문구 참조
	var fc = p8.get("first_classes", null)
	if typeof(fc) != TYPE_ARRAY or fc.size() != PR8_FIRST_CLASS_COUNT:
		errs.append(_e("DATA_COUNT", "pr8.first_classes", "", "1차 전직은 정확히 %d종" % PR8_FIRST_CLASS_COUNT))
		fc = []
	var fc_ids: Dictionary = {}
	for i in range(fc.size()):
		if typeof(fc[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", "pr8.first_classes[%d]" % i, "", "객체 아님"))
			continue
		var fcl: Dictionary = fc[i]
		var pf: String = "pr8.first_classes[%d]" % i
		var fid: String = _str(fcl, "id", pf, "", errs, true)
		if fc_ids.has(fid):
			errs.append(_e("DATA_DUP_ID", pf + ".id", fid, "전직 ID 중복"))
		fc_ids[fid] = true
		if i < PR8_FIRST_CLASS_KEYS.size() and fid != "" and fid != str(PR8_FIRST_CLASS_KEYS[i]):
			errs.append(_e("DATA_BAD_ENUM", pf + ".id", fid, "전직 %d 의 id 는 %s" % [i, str(PR8_FIRST_CLASS_KEYS[i])]))
		_str(fcl, "label", pf, fid, errs)
		_ref(_str(fcl, "talent_id", pf, fid, errs), talent_ids, pf + ".talent_id", fid, errs)
		_ref(_str(fcl, "weapon_id", pf, fid, errs), weapons, pf + ".weapon_id", fid, errs)
		_int(fcl, "mastery_req", pf, fid, errs, 1, 99)
		var fe: String = _enum(fcl, "effect", PR8_FIRST_CLASS_EFFECTS, pf, fid, errs)
		if i < PR8_FIRST_CLASS_EFFECTS.size() and fe != "" and fe != str(PR8_FIRST_CLASS_EFFECTS[i]):
			errs.append(_e("DATA_BAD_ENUM", pf + ".effect", fid, "전직 %d 의 효과는 %s" % [i, str(PR8_FIRST_CLASS_EFFECTS[i])]))
		var fpk: String = _str(fcl, "popup_key", pf, fid, errs)
		if fpk != "" and not d.get("ui_text", {}).has(fpk):
			errs.append(_e("DATA_MISSING_REF", pf + ".popup_key", fid, "ui_text 에 팝업 문구 없음: %s" % fpk))
		var fdk: String = _str(fcl, "desc_key", pf, fid, errs)
		if fdk != "" and not d.get("ui_text", {}).has(fdk):
			errs.append(_e("DATA_MISSING_REF", pf + ".desc_key", fid, "ui_text 에 설명 문구 없음: %s" % fdk))
	# PR8-b: 보스 후 한 층 더 — 강화 수치·보상
	var ef8: Dictionary = _obj(p8, "extra_floor", "pr8", "", errs)
	if not ef8.is_empty():
		_int(ef8, "hp_pct_add", "pr8.extra_floor", "", errs, 1, 200)
		_int(ef8, "atk_pct_add", "pr8.extra_floor", "", errs, 1, 200)
		_int(ef8, "gold_per_floor", "pr8.extra_floor", "", errs, 0, BIG)
		_int(ef8, "accessory_drop", "pr8.extra_floor", "", errs, 0, 6)
	# PR8-c: 랜덤 이름 풀 — 짧은 이름 8개 이상, 중복 없음, 16자 이하
	var np = p8.get("name_pool", null)
	if typeof(np) != TYPE_ARRAY or (np as Array).size() < 8:
		errs.append(_e("DATA_COUNT", "pr8.name_pool", "", "이름 풀은 8개 이상 배열"))
	else:
		var seen_nm: Dictionary = {}
		for i in range((np as Array).size()):
			var nm = np[i]
			if typeof(nm) != TYPE_STRING or str(nm).strip_edges() == "" or str(nm).length() > 16:
				errs.append(_e("DATA_RANGE", "pr8.name_pool[%d]" % i, "", "이름은 1~16자 문자열"))
			elif seen_nm.has(str(nm)):
				errs.append(_e("DATA_DUP_ID", "pr8.name_pool[%d]" % i, str(nm), "이름 풀 중복"))
			seen_nm[str(nm)] = true
	# PR8-b: 검증 모드 — 고정 전투·고정 시드·고정 파티(파티원은 후보 풀에 존재하는 조합)
	var vf: Dictionary = _obj(p8, "verify", "pr8", "", errs)
	if not vf.is_empty():
		_int(vf, "seed", "pr8.verify", "", errs, 1, BIG)
		var ven: String = _str(vf, "encounter_id", "pr8.verify", "", errs)
		_ref(ven, encs_in(d), "pr8.verify.encounter_id", "", errs)
		var vp = vf.get("party", null)
		var vids: Dictionary = {}
		if typeof(vp) != TYPE_ARRAY or vp.size() < 1 or vp.size() > 4:
			errs.append(_e("DATA_RANGE", "pr8.verify.party", "", "검증 파티는 1..4명"))
		else:
			for j in range(vp.size()):
				if typeof(vp[j]) != TYPE_DICTIONARY:
					errs.append(_e("DATA_RANGE", "pr8.verify.party[%d]" % j, "", "객체 아님"))
					continue
				var pv2: String = "pr8.verify.party[%d]" % j
				var veid: String = _str(vp[j], "entity_id", pv2, "", errs, true)
				if vids.has(veid):
					errs.append(_e("DATA_DUP_ID", pv2 + ".entity_id", veid, "검증 파티 entity_id 중복"))
				vids[veid] = true
				_ref(_str(vp[j], "talent_id", pv2, veid, errs), talent_ids, pv2 + ".talent_id", veid, errs)
				_ref(_str(vp[j], "weapon_id", pv2, veid, errs), weapons, pv2 + ".weapon_id", veid, errs)
				var vp_id: String = _str(vp[j], "personality_id", pv2, veid, errs)
				if vp_id != "" and not _is_active_personality(d, vp_id):
					errs.append(_e("DATA_BAD_ENUM", pv2 + ".personality_id", veid, "활성 성향이 아님: %s" % vp_id))
		var vs = vf.get("slots", null)
		if typeof(vs) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", "pr8.verify.slots", "", "객체 필요"))
		else:
			var slot_set: Dictionary = {}
			for sl in d.get("slots", []):
				if typeof(sl) == TYPE_DICTIONARY:
					slot_set[str(sl.get("id", ""))] = true
			for k in vs.keys():
				if not slot_set.has(str(k)):
					errs.append(_e("DATA_BAD_ENUM", "pr8.verify.slots", str(k), "알 수 없는 슬롯"))
				elif typeof(vs[k]) == TYPE_ARRAY:
					for eid2 in vs[k]:
						if not vids.has(str(eid2)):
							errs.append(_e("DATA_MISSING_REF", "pr8.verify.slots." + str(k), str(eid2), "검증 파티에 없는 대원"))
				elif vs[k] != null and not vids.has(str(vs[k])):
					errs.append(_e("DATA_MISSING_REF", "pr8.verify.slots." + str(k), str(vs[k]), "검증 파티에 없는 대원"))


# ───────────────────────── 필드 도우미 ─────────────────────────

## PR9-a: 2라운드 교대 결전 데이터 계약 — 라운드 주기(틱)·페이즈 오프셋(증가·주기 안)·방패 후열 보호 %(중첩 없음)·
## 지팡이 충전 폭발 배율(200% 이상 = 일반 공격 2회 상당)·소질 연결 4종·자리 교체 기본값·적 교환 페이즈.
static func _validate_pr9(d: Dictionary, errs: Array) -> void:
	if not d.has("pr9"):
		errs.append(_e("DATA_RANGE", "pr9", "", "PR9 규칙 객체 누락"))
		return
	var p9: Dictionary = _obj(d, "pr9", "", "", errs)
	var rt: int = _int(p9, "round_ticks", "pr9", "", errs, 40, 400)
	var order = p9.get("phase_order", null)
	if typeof(order) != TYPE_ARRAY or order.size() != PR9_PHASES.size():
		errs.append(_e("DATA_COUNT", "pr9.phase_order", "", "페이즈 순서는 정확히 %d개" % PR9_PHASES.size()))
	else:
		for i in range(PR9_PHASES.size()):
			if typeof(order[i]) != TYPE_STRING or str(order[i]) != str(PR9_PHASES[i]):
				errs.append(_e("DATA_BAD_ENUM", "pr9.phase_order[%d]" % i, "", "페이즈 순서는 %s" % str(PR9_PHASES[i])))
	var ph: Dictionary = _obj(p9, "phases", "", "", errs)
	var prev: int = 0
	for key in PR9_PHASES:
		var v: int = _int(ph, key, "pr9.phases", "", errs, 1, BIG)
		if v <= prev:
			errs.append(_e("DATA_RANGE", "pr9.phases.%s" % key, "", "페이즈 오프셋은 엄격히 증가해야 함(%d <= %d)" % [v, prev]))
		if rt > 0 and v >= rt:
			errs.append(_e("DATA_RANGE", "pr9.phases.%s" % key, "", "페이즈 오프셋은 라운드 주기 %d 안이어야 함" % rt))
		prev = v
	_int(p9, "shield_protect_pct", "pr9", "", errs, 1, 90)
	_int(p9, "staff_charge_mult_pct", "pr9", "", errs, 200, 400)
	_bool(p9, "swap_once_default", "pr9", "", errs)
	var tl: Dictionary = _obj(p9, "talent_links", "", "", errs)
	for tid in PR9_TALENT_LINKS:
		_obj(tl, tid, "pr9.talent_links", tid, errs)
	if tl.has("combat_sense") and typeof(tl["combat_sense"]) == TYPE_DICTIONARY:
		_int(tl["combat_sense"], "followup_bonus_add_pct", "pr9.talent_links.combat_sense", "", errs, 0, 200)
	if tl.has("mana_affinity") and typeof(tl["mana_affinity"]) == TYPE_DICTIONARY:
		_bool(tl["mana_affinity"], "r1_mark", "pr9.talent_links.mana_affinity", "", errs)
		_bool(tl["mana_affinity"], "burst_consumes_mark", "pr9.talent_links.mana_affinity", "", errs)
	if tl.has("tough_body") and typeof(tl["tough_body"]) == TYPE_DICTIONARY:
		_int(tl["tough_body"], "counter_pct", "pr9.talent_links.tough_body", "", errs, 0, 200)
	if tl.has("life_affinity") and typeof(tl["life_affinity"]) == TYPE_DICTIONARY:
		_bool(tl["life_affinity"], "between_attacks", "pr9.talent_links.life_affinity", "", errs)
	var ep = p9.get("enemy_exchange_phases", null)
	if typeof(ep) != TYPE_ARRAY or ep.is_empty():
		errs.append(_e("DATA_COUNT", "pr9.enemy_exchange_phases", "", "적 교환 페이즈는 1개 이상"))
	else:
		for x in ep:
			if typeof(x) != TYPE_STRING or not (str(x) in ["melee_exchange", "melee_reattack"]):
				errs.append(_e("DATA_BAD_ENUM", "pr9.enemy_exchange_phases", "", "교환 페이즈는 melee_exchange/melee_reattack 만"))


static func _int(rec: Dictionary, key: String, path: String, id: String, errs: Array, lo: int = -BIG, hi: int = BIG) -> int:
	var p: String = "%s.%s" % [path, key]
	if not rec.has(key):
		errs.append(_e("DATA_RANGE", p, id, "필수 필드 누락"))
		return lo if lo > -BIG else 0
	var v = rec[key]
	if typeof(v) != TYPE_INT:
		errs.append(_e("DATA_RANGE", p, id, "정수가 아님(소수·문자열·null 금지): %s" % str(v)))
		return lo if lo > -BIG else 0
	if v < lo or v > hi:
		errs.append(_e("DATA_RANGE", p, id, "범위 밖 %d (허용 %d..%d)" % [v, lo, hi]))
	return v


static func _str(rec: Dictionary, key: String, path: String, id: String, errs: Array, id_format: bool = false) -> String:
	var p: String = "%s.%s" % [path, key]
	if not rec.has(key) or typeof(rec[key]) != TYPE_STRING or String(rec[key]) == "":
		errs.append(_e("DATA_RANGE", p, id, "필수 문자열 누락 또는 타입 오류"))
		return ""
	var s: String = rec[key]
	if id_format:
		var re := RegEx.new()
		re.compile(ID_REGEX)
		if re.search(s) == null:
			errs.append(_e("DATA_RANGE", p, id, "ID 형식 위반: %s" % s))
	return s


static func _bool(rec: Dictionary, key: String, path: String, id: String, errs: Array) -> bool:
	var p: String = "%s.%s" % [path, key]
	if not rec.has(key) or typeof(rec[key]) != TYPE_BOOL:
		errs.append(_e("DATA_RANGE", p, id, "필수 bool 누락 또는 타입 오류"))
		return false
	return rec[key]


static func _enum(rec: Dictionary, key: String, allowed: Array, path: String, id: String, errs: Array) -> String:
	var p: String = "%s.%s" % [path, key]
	if not rec.has(key) or typeof(rec[key]) != TYPE_STRING:
		errs.append(_e("DATA_BAD_ENUM", p, id, "enum 값 누락 또는 타입 오류"))
		return ""
	if not (rec[key] in allowed):
		errs.append(_e("DATA_BAD_ENUM", p, id, "허용되지 않는 값 '%s' (허용 %s)" % [str(rec[key]), str(allowed)]))
	return rec[key]


static func _obj(rec: Dictionary, key: String, path: String, id: String, errs: Array) -> Dictionary:
	if not rec.has(key) or typeof(rec[key]) != TYPE_DICTIONARY:
		errs.append(_e("DATA_RANGE", "%s.%s" % [path, key], id, "필수 객체 누락 또는 타입 오류"))
		return {}
	return rec[key]


## 최상위 배열을 가져와 정확 개수를 검사한다. 레코드가 객체가 아니면 건너뛴다.
static func _coll(d: Dictionary, key: String, count: int, errs: Array) -> Array:
	if not d.has(key) or typeof(d[key]) != TYPE_ARRAY:
		errs.append(_e("DATA_COUNT", key, "", "필수 배열 누락 또는 타입 오류"))
		return []
	var arr: Array = d[key]
	if count >= 0 and arr.size() != count:
		errs.append(_e("DATA_COUNT", key, "", "개수 %d (정확히 %d 필요)" % [arr.size(), count]))
	return arr


## id → 레코드 색인을 만들며 중복 ID 를 보고한다.
static func _index(arr: Array, key: String, errs: Array) -> Dictionary:
	var idx: Dictionary = {}
	for i in range(arr.size()):
		var path: String = "%s[%d]" % [key, i]
		if typeof(arr[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", path, "", "레코드가 객체가 아님"))
			continue
		var id: String = _str(arr[i], "id", path, "", errs, true)
		if id == "":
			continue
		if idx.has(id):
			errs.append(_e("DATA_DUP_ID", "%s.id" % path, id, "컬렉션 내 ID 중복"))
		else:
			idx[id] = arr[i]
	return idx


static func _ref(id: String, pool: Dictionary, path: String, owner: String, errs: Array) -> void:
	if id != "" and not pool.has(id):
		errs.append(_e("DATA_MISSING_REF", path, owner, "참조 대상 없음: %s" % id))


## 정수가 아니거나 없으면 기본값(검증은 _int 가 따로 보고한다).
static func _geti(rec: Dictionary, key: String, default_value: int) -> int:
	if rec.has(key) and typeof(rec[key]) == TYPE_INT:
		return rec[key]
	return default_value


static func _scan_floats(v, path: String, errs: Array) -> void:
	match typeof(v):
		TYPE_FLOAT:
			errs.append(_e("DATA_RANGE", path, "", "소수/비정수 수치 금지: %s" % str(v)))
		TYPE_DICTIONARY:
			for k in v.keys():
				_scan_floats(v[k], "%s.%s" % [path, str(k)] if path != "" else str(k), errs)
		TYPE_ARRAY:
			for i in range(v.size()):
				_scan_floats(v[i], "%s[%d]" % [path, i], errs)


# ───────────────────────── 검증 본체 ─────────────────────────

static func validate(d: Dictionary) -> Dictionary:
	var errs: Array = []
	_scan_floats(d, "", errs)

	# 최상위 스칼라
	if not d.has("schema_version") or typeof(d["schema_version"]) != TYPE_INT or d["schema_version"] != 2:
		errs.append(_e("DATA_RANGE", "schema_version", "", "schema_version 은 정수 2 여야 함"))
	if not d.has("rules_revision") or typeof(d["rules_revision"]) != TYPE_STRING or String(d["rules_revision"]) == "":
		errs.append(_e("DATA_RANGE", "rules_revision", "", "rules_revision 문자열 필요"))

	# constants
	var consts: Dictionary = _obj(d, "constants", "", "", errs)
	for k in CONSTANT_KEYS:
		_int(consts, k, "constants", "", errs, 0, BIG)
	var max_ticks: int = _geti(consts, "max_ticks", 1200)
	var min_skill: int = _geti(consts, "min_skill_ticks", 0)
	var max_skill: int = _geti(consts, "max_skill_ticks", BIG)
	var min_basic: int = _geti(consts, "min_basic_ticks", 0)
	var max_basic: int = _geti(consts, "max_basic_ticks", BIG)
	if min_basic > max_basic:
		errs.append(_e("DATA_RANGE", "constants.min_basic_ticks", "", "min_basic_ticks > max_basic_ticks"))
	if min_skill > max_skill:
		errs.append(_e("DATA_RANGE", "constants.min_skill_ticks", "", "min_skill_ticks > max_skill_ticks"))

	# 컬렉션 정확 개수 + ID 색인
	var slots_a: Array = _coll(d, "slots", 6, errs)
	var classes_a: Array = _coll(d, "classes", 4, errs)
	var races_a: Array = _coll(d, "races", 4, errs)
	var rc_a: Array = _coll(d, "race_conflicts", -1, errs)
	var badges_a: Array = _coll(d, "badges", 8, errs)
	var pers_a: Array = _coll(d, "personalities", 10, errs)
	var pairs_a: Array = _coll(d, "personality_pairs", 5, errs)
	var tags_a: Array = _coll(d, "tags", 5, errs)
	var weapons_a: Array = _coll(d, "weapons", 4, errs)
	var skills_a: Array = _coll(d, "skills", 16, errs)
	var opts_a: Array = _coll(d, "option_defs", 4, errs)
	var scaling_a: Array = _coll(d, "party_scaling", 6, errs)
	var enemies_a: Array = _coll(d, "enemies", 4, errs)
	var envs_a: Array = _coll(d, "environments", 2, errs)
	var regions_a: Array = _coll(d, "regions", 3, errs)
	var enc_a: Array = _coll(d, "encounters", 12, errs)
	var modes_a: Array = _coll(d, "modes", 2, errs)
	var fx_a: Array = _coll(d, "qa_fixtures", -1, errs)

	var slots: Dictionary = _index(slots_a, "slots", errs)
	var classes: Dictionary = _index(classes_a, "classes", errs)
	var races: Dictionary = _index(races_a, "races", errs)
	var badges: Dictionary = _index(badges_a, "badges", errs)
	var pers: Dictionary = _index(pers_a, "personalities", errs)
	var pairs: Dictionary = _index(pairs_a, "personality_pairs", errs)
	var tags: Dictionary = _index(tags_a, "tags", errs)
	var weapons: Dictionary = _index(weapons_a, "weapons", errs)
	var skills: Dictionary = _index(skills_a, "skills", errs)
	var opts: Dictionary = _index(opts_a, "option_defs", errs)
	var enemies: Dictionary = _index(enemies_a, "enemies", errs)
	var envs: Dictionary = _index(envs_a, "environments", errs)
	var regions: Dictionary = _index(regions_a, "regions", errs)
	var encs: Dictionary = _index(enc_a, "encounters", errs)
	var modes: Dictionary = _index(modes_a, "modes", errs)
	_index(fx_a, "qa_fixtures", errs)

	# slots
	var seen_idx: Dictionary = {}
	var seen_cell: Dictionary = {}
	for i in range(slots_a.size()):
		if typeof(slots_a[i]) != TYPE_DICTIONARY:
			continue
		var s: Dictionary = slots_a[i]
		var p: String = "slots[%d]" % i
		var id: String = str(s.get("id", ""))
		var idx: int = _int(s, "index", p, id, errs, 0, 5)
		var col: int = _int(s, "col", p, id, errs, 0, 1)
		var row: int = _int(s, "row", p, id, errs, 0, 2)
		if idx != i:
			errs.append(_e("DATA_RANGE", p + ".index", id, "index 는 배열 순서(0..5)와 같아야 함"))
		if seen_idx.has(idx):
			errs.append(_e("DATA_DUP_ID", p + ".index", id, "slot index 중복"))
		seen_idx[idx] = true
		var cell: String = "%d,%d" % [col, row]
		if seen_cell.has(cell):
			errs.append(_e("DATA_DUP_ID", p + ".col", id, "(col,row) 중복"))
		seen_cell[cell] = true

	# tags
	for tid in tags.keys():
		if not (tid in EXPECTED_TAGS):
			errs.append(_e("DATA_BAD_ENUM", "tags", tid, "사건 태그는 N,C,T,P,W 5개 고정"))
	for i in range(tags_a.size()):
		if typeof(tags_a[i]) == TYPE_DICTIONARY:
			_str(tags_a[i], "label", "tags[%d]" % i, str(tags_a[i].get("id", "")), errs)

	# classes
	for i in range(classes_a.size()):
		if typeof(classes_a[i]) != TYPE_DICTIONARY:
			continue
		var cl: Dictionary = classes_a[i]
		var p: String = "classes[%d]" % i
		var id: String = str(cl.get("id", ""))
		if not (id in EXPECTED_CLASSES):
			errs.append(_e("DATA_BAD_ENUM", p + ".id", id, "직업 ID 는 W,M,R,H"))
		_str(cl, "label", p, id, errs)
		_int(cl, "hp", p, id, errs, 1, BIG)
		_int(cl, "atk", p, id, errs, 1, BIG)
		_int(cl, "basic_ticks", p, id, errs, min_basic, max_basic)
		_enum(cl, "basic_target", TARGET_MODES, p, id, errs)
		var rms = cl.get("row_mods", null)
		if typeof(rms) != TYPE_ARRAY or rms.size() != 2:
			errs.append(_e("DATA_COUNT", p + ".row_mods", id, "row_mods 는 F,B 2개"))
		else:
			var want: Array = ["F", "B"]
			for j in range(2):
				if typeof(rms[j]) != TYPE_DICTIONARY:
					errs.append(_e("DATA_RANGE", "%s.row_mods[%d]" % [p, j], id, "객체 아님"))
					continue
				var rp: String = "%s.row_mods[%d]" % [p, j]
				var rr: String = _enum(rms[j], "row", want, rp, id, errs)
				if rr != "" and rr != want[j]:
					errs.append(_e("DATA_BAD_ENUM", rp + ".row", id, "row 순서는 F,B"))
				_int(rms[j], "out_pct", rp, id, errs, 1, 300)
				_int(rms[j], "incoming_pct_add", rp, id, errs, 0, 160)
				_int(rms[j], "period_add", rp, id, errs, -90, 90)
				_bool(rms[j], "shield_removes_negative", rp, id, errs)

	# races / race_conflicts
	for i in range(races_a.size()):
		if typeof(races_a[i]) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = races_a[i]
		var p: String = "races[%d]" % i
		var id: String = str(r.get("id", ""))
		_str(r, "label", p, id, errs)
		_int(r, "hp_pct_add", p, id, errs, 0, 400)
		_int(r, "atk_pct_add", p, id, errs, 0, 350)
		_int(r, "basic_ticks_add", p, id, errs, -90, 90)
	var seen_pairs: Dictionary = {}
	for i in range(rc_a.size()):
		if typeof(rc_a[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", "race_conflicts[%d]" % i, "", "객체 아님"))
			continue
		var rc: Dictionary = rc_a[i]
		var p: String = "race_conflicts[%d]" % i
		var a: String = _str(rc, "a", p, "", errs)
		var b: String = _str(rc, "b", p, "", errs)
		_ref(a, races, p + ".a", "", errs)
		_ref(b, races, p + ".b", "", errs)
		if a == b and a != "":
			errs.append(_e("DATA_RANGE", p, a, "종족 상극 쌍은 서로 달라야 함"))
		_int(rc, "atk_penalty", p, a + "|" + b, errs, 1, 100)
		var key: String = (a + "|" + b) if a < b else (b + "|" + a)
		if seen_pairs.has(key):
			errs.append(_e("DATA_DUP_ID", p, key, "무순서 종족 상극 쌍 중복"))
		seen_pairs[key] = true

	# badges
	for i in range(badges_a.size()):
		if typeof(badges_a[i]) != TYPE_DICTIONARY:
			continue
		var bd: Dictionary = badges_a[i]
		var p: String = "badges[%d]" % i
		var id: String = str(bd.get("id", ""))
		var axis: String = _enum(bd, "axis", ["race", "class"], p, id, errs)
		var mid: String = _str(bd, "member_id", p, id, errs)
		if axis == "race":
			_ref(mid, races, p + ".member_id", id, errs)
		elif axis == "class":
			_ref(mid, classes, p + ".member_id", id, errs)
		_int(bd, "min_count", p, id, errs, 2, 2)
		_int(bd, "max_stacks", p, id, errs, 1, 1)
		_int(bd, "hp_pct_add", p, id, errs, 0, 400)
		_int(bd, "atk_pct_add", p, id, errs, 0, 350)
		_int(bd, "damage_reduction_pct", p, id, errs, 0, 100)
		_int(bd, "skill_atk_pct_add", p, id, errs, 0, 350)
		_int(bd, "basic_ticks_add", p, id, errs, -90, 90)
		_int(bd, "skill_ticks_add", p, id, errs, -200, 200)
		_int(bd, "heal_pct_add", p, id, errs, 0, 400)

	# weapons / option_defs
	for wid in weapons.keys():
		if not (wid in EXPECTED_WEAPONS):
			errs.append(_e("DATA_BAD_ENUM", "weapons", wid, "장비 ID 는 sword,bow,staff,shield"))
	for i in range(weapons_a.size()):
		if typeof(weapons_a[i]) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = weapons_a[i]
		var p: String = "weapons[%d]" % i
		var id: String = str(w.get("id", ""))
		_str(w, "label", p, id, errs)
		_int(w, "hp_pct_add", p, id, errs, 0, 400)
		_int(w, "atk_pct_add", p, id, errs, 0, 350)
		_int(w, "basic_ticks_add", p, id, errs, -90, 90)
		_int(w, "skill_ticks_add", p, id, errs, -200, 200)
		_int(w, "damage_reduction_pct", p, id, errs, 0, 100)
		var oid: String = _str(w, "option_id", p, id, errs)
		_ref(oid, opts, p + ".option_id", id, errs)
		if oid != "" and oid != id:
			errs.append(_e("DATA_RANGE", p + ".option_id", id, "option_id 는 장비 ID 와 같아야 함"))
	for i in range(opts_a.size()):
		if typeof(opts_a[i]) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = opts_a[i]
		var p: String = "option_defs[%d]" % i
		var id: String = str(o.get("id", ""))
		_ref(id, weapons, p + ".id", id, errs)
		_enum(o, "stat", ["atk_pct_add", "basic_ticks_add", "skill_atk_pct_add", "hp_pct_add"], p, id, errs)
		var pp: int = _int(o, "per_point", p, id, errs, -100, 100)
		if pp == 0:
			errs.append(_e("DATA_RANGE", p + ".per_point", id, "per_point 는 0 이 될 수 없음"))
		_int(o, "max_points", p, id, errs, 1, 3)

	# equipment_progression / training
	var prog: Dictionary = _obj(d, "equipment_progression", "", "", errs)
	var th = prog.get("grade_thresholds", null)
	if typeof(th) != TYPE_ARRAY or th.size() != 6:
		errs.append(_e("DATA_COUNT", "equipment_progression.grade_thresholds", "", "등급 임계값은 6개(g0..g5)"))
	else:
		for i in range(th.size()):
			if typeof(th[i]) != TYPE_INT or th[i] < 0 or th[i] > 15 or (i > 0 and typeof(th[i - 1]) == TYPE_INT and th[i] <= th[i - 1]):
				errs.append(_e("DATA_RANGE", "equipment_progression.grade_thresholds[%d]" % i, "", "0..15 엄격 증가 정수여야 함"))
		if typeof(th[0]) == TYPE_INT and th[0] != 0:
			errs.append(_e("DATA_RANGE", "equipment_progression.grade_thresholds[0]", "", "g0 임계값은 0"))
	_int(prog, "grade_hp_pct", "equipment_progression", "", errs, 0, 100)
	_int(prog, "grade_atk_pct", "equipment_progression", "", errs, 0, 100)
	_int(prog, "xp_cap", "equipment_progression", "", errs, 1, 15)
	_int(prog, "absorb_base_xp", "equipment_progression", "", errs, 0, 15)
	_int(prog, "drop_option_points", "equipment_progression", "", errs, 0, 3)
	var bands = prog.get("drop_bands", null)
	if typeof(bands) != TYPE_ARRAY or bands.size() == 0:
		errs.append(_e("DATA_COUNT", "equipment_progression.drop_bands", "", "drop_bands 필요"))
	else:
		for i in range(bands.size()):
			if typeof(bands[i]) != TYPE_DICTIONARY:
				errs.append(_e("DATA_RANGE", "equipment_progression.drop_bands[%d]" % i, "", "객체 아님"))
				continue
			var bp: String = "equipment_progression.drop_bands[%d]" % i
			var f: int = _int(bands[i], "from", bp, "", errs, 1, 12)
			var t2: int = _int(bands[i], "to", bp, "", errs, 1, 12)
			if f > t2:
				errs.append(_e("DATA_RANGE", bp, "", "from > to"))
			_int(bands[i], "grade", bp, "", errs, 0, 5)
	var tr: Dictionary = _obj(d, "training", "", "", errs)
	_int(tr, "max_k", "training", "", errs, 1, 11)
	_int(tr, "hp_pct_per_k", "training", "", errs, 1, 100)
	_int(tr, "atk_pct_per_k", "training", "", errs, 1, 100)
	_int(tr, "per_win_points", "training", "", errs, 1, 10)

	# personality_balance
	var pb: Dictionary = _obj(d, "personality_balance", "", "", errs)
	_int(pb, "isolated_atk", "personality_balance", "", errs, 0, 350)
	_int(pb, "isolated_period", "personality_balance", "", errs, -90, 0)
	_int(pb, "crowd_factor", "personality_balance", "", errs, 1, 100)
	_int(pb, "frenzy_hp_pct", "personality_balance", "", errs, 1, 100)
	_int(pb, "frenzy_atk", "personality_balance", "", errs, 0, 350)
	_int(pb, "frenzy_reduction", "personality_balance", "", errs, 0, 100)
	_int(pb, "greedy_atk_per_grade", "personality_balance", "", errs, 0, 100)
	# PR2: 살아 있는 성향 6종 수치
	for k in PR2_BALANCE_KEYS:
		_int(pb, k, "personality_balance", "", errs, 0, 1000)
	_int(pb, "coward_escape_hp_pct", "personality_balance", "", errs, 1, 100)
	_int(pb, "cautious_special_reduction_pct", "personality_balance", "", errs, 0, 100)
	_int(pb, "impulsive_rage_ticks", "personality_balance", "", errs, 1, max_ticks)
	_validate_ui_text(d, errs)
	_validate_sample_party(d, errs)

	# personalities / pairs (PR1: 스키마·ID·기본 데이터만, PR2: enabled 플래그)
	var active_cnt: int = 0
	var inactive_cnt: int = 0
	for i in range(pers_a.size()):
		if typeof(pers_a[i]) != TYPE_DICTIONARY:
			continue
		var ps: Dictionary = pers_a[i]
		var p: String = "personalities[%d]" % i
		var id: String = str(ps.get("id", ""))
		_str(ps, "label", p, id, errs)
		_str(ps, "icon", p, id, errs)
		_str(ps, "short_desc", p, id, errs)
		var pid: String = _str(ps, "pair_id", p, id, errs)
		_ref(pid, pairs, p + ".pair_id", id, errs)
		if pid != "" and pairs.has(pid) and typeof(pairs[pid]) == TYPE_DICTIONARY:
			if pairs[pid].get("a", "") != id and pairs[pid].get("b", "") != id:
				errs.append(_e("DATA_RANGE", p + ".pair_id", id, "pair_id 쌍에 이 성향이 속하지 않음"))
		var it: String = _str(ps, "input_tag", p, id, errs)
		var ot: String = _str(ps, "output_tag", p, id, errs)
		_ref(it, tags, p + ".input_tag", id, errs)
		_ref(ot, tags, p + ".output_tag", id, errs)
		var ef: Dictionary = _obj(ps, "effect", p, id, errs)
		var etype: String = _enum(ef, "type", ["fixed_damage", "grant_shield", "attack_buff"], p + ".effect", id, errs)
		_int(ef, "amount", p + ".effect", id, errs, 1, 1000)
		_enum(ef, "target", ["enemy", "self", "origin"], p + ".effect", id, errs)
		var dur: int = _int(ef, "duration_ticks", p + ".effect", id, errs, 0, max_ticks)
		if etype == "fixed_damage" and dur != 0:
			errs.append(_e("DATA_RANGE", p + ".effect.duration_ticks", id, "피해 효과 duration 은 0"))
		if (etype == "grant_shield" or etype == "attack_buff") and dur <= 0:
			errs.append(_e("DATA_RANGE", p + ".effect.duration_ticks", id, "보호막/버프 duration 은 양수"))
		_enum(ps, "passive_id", ["sociopath", "greedy", "none"], p, id, errs)
		# PR2: 활성/비활성 플래그. 비활성 성향도 ID·이름·효과 데이터는 보존한다.
		if _bool(ps, "enabled", p, id, errs):
			active_cnt += 1
		else:
			inactive_cnt += 1
		if ps.has("recruit_candidate_add"):
			_int(ps, "recruit_candidate_add", p, id, errs, 0, 3)
	if pers_a.size() == 10 and (active_cnt != ACTIVE_PERSONALITY_COUNT or inactive_cnt != 10 - ACTIVE_PERSONALITY_COUNT):
		errs.append(_e("DATA_COUNT", "personalities.enabled", "", "활성 성향은 정확히 %d종, 비활성 %d종이어야 함 (활성 %d / 비활성 %d)" % [
			ACTIVE_PERSONALITY_COUNT, 10 - ACTIVE_PERSONALITY_COUNT, active_cnt, inactive_cnt]))
	var covered: Dictionary = {}
	for i in range(pairs_a.size()):
		if typeof(pairs_a[i]) != TYPE_DICTIONARY:
			continue
		var pr: Dictionary = pairs_a[i]
		var p: String = "personality_pairs[%d]" % i
		var id: String = str(pr.get("id", ""))
		var a: String = _str(pr, "a", p, id, errs)
		var b: String = _str(pr, "b", p, id, errs)
		_ref(a, pers, p + ".a", id, errs)
		_ref(b, pers, p + ".b", id, errs)
		if a == b and a != "":
			errs.append(_e("DATA_RANGE", p, id, "쌍의 양쪽이 같은 성향"))
		for m in [a, b]:
			if m == "":
				continue
			if covered.has(m):
				errs.append(_e("DATA_DUP_ID", p, m, "성향이 두 쌍 이상에 속함"))
			covered[m] = true
	for pid2 in pers.keys():
		if not covered.has(pid2):
			errs.append(_e("DATA_COUNT", "personality_pairs", pid2, "성향이 어느 쌍에도 속하지 않음(10종을 5쌍으로 분할해야 함)"))

	# skills
	var combos: Dictionary = {}
	for i in range(skills_a.size()):
		if typeof(skills_a[i]) != TYPE_DICTIONARY:
			continue
		var sk: Dictionary = skills_a[i]
		var p: String = "skills[%d]" % i
		var id: String = str(sk.get("id", ""))
		var cid: String = _str(sk, "class_id", p, id, errs)
		var wid: String = _str(sk, "weapon_id", p, id, errs)
		_str(sk, "label", p, id, errs)
		_ref(cid, classes, p + ".class_id", id, errs)
		_ref(wid, weapons, p + ".weapon_id", id, errs)
		if classes.has(cid) and weapons.has(wid):
			var want_id: String = "%s-%s" % [cid, WEAPON_SUFFIX.get(wid, "?")]
			if id != want_id:
				errs.append(_e("DATA_BAD_ENUM", p + ".id", id, "스킬 ID 는 직업-장비접미(S/B/T/D) 규칙: %s" % want_id))
			var ck: String = cid + "|" + wid
			combos[ck] = int(combos.get(ck, 0)) + 1
		_int(sk, "damage_coeff", p, id, errs, 1, 1000)
		_int(sk, "hit_count", p, id, errs, 1, 10)
		_enum(sk, "target", TARGET_MODES, p, id, errs)
		_int(sk, "cd_ticks", p, id, errs, min_skill, max_skill)
		var hc: int = _int(sk, "heal_coeff", p, id, errs, 0, 1000)
		var ht: String = _enum(sk, "heal_target", ["NONE", "LOW_HP_RATIO"], p, id, errs)
		if ht != "" and ((hc == 0) != (ht == "NONE")):
			errs.append(_e("DATA_RANGE", p + ".heal_target", id, "heal_coeff 0 ↔ heal_target NONE 이어야 함"))
		var sa: int = _int(sk, "shield_amount", p, id, errs, 0, 1000)
		var st: int = _int(sk, "shield_ticks", p, id, errs, 0, max_ticks)
		if (sa == 0) != (st == 0):
			errs.append(_e("DATA_RANGE", p + ".shield_ticks", id, "shield_amount 0 ↔ shield_ticks 0 이어야 함"))
		var ot2: String = _str(sk, "output_tag", p, id, errs)
		_ref(ot2, tags, p + ".output_tag", id, errs)
	for cid2 in classes.keys():
		for wid2 in weapons.keys():
			var n: int = int(combos.get(cid2 + "|" + wid2, 0))
			if n != 1:
				errs.append(_e("DATA_COUNT", "skills", "%s|%s" % [cid2, wid2], "직업×장비 조합당 정확히 1스킬 필요(현재 %d)" % n))

	# party_scaling
	var prev_h: int = 0
	var prev_d: int = 0
	for i in range(scaling_a.size()):
		if typeof(scaling_a[i]) != TYPE_DICTIONARY:
			errs.append(_e("DATA_RANGE", "party_scaling[%d]" % i, "", "객체 아님"))
			continue
		var p: String = "party_scaling[%d]" % i
		var n2: int = _int(scaling_a[i], "n", p, "", errs, 1, 6)
		if n2 != i + 1:
			errs.append(_e("DATA_RANGE", p + ".n", "", "n 은 1..6 오름차순"))
		var h: int = _int(scaling_a[i], "enemy_hp_pct", p, "", errs, 100, 400)
		var dm: int = _int(scaling_a[i], "enemy_damage_pct", p, "", errs, 100, 400)
		if h < prev_h or dm < prev_d:
			errs.append(_e("DATA_RANGE", p, "", "party_scaling 은 n 에 대해 비감소여야 함"))
		prev_h = h
		prev_d = dm

	# enemies
	for i in range(enemies_a.size()):
		if typeof(enemies_a[i]) != TYPE_DICTIONARY:
			continue
		var en: Dictionary = enemies_a[i]
		var p: String = "enemies[%d]" % i
		var id: String = str(en.get("id", ""))
		_str(en, "label", p, id, errs)
		_int(en, "hp", p, id, errs, 1, 100000)
		_int(en, "basic_damage", p, id, errs, 1, 10000)
		_int(en, "basic_ticks", p, id, errs, 1, max_ticks)
		_enum(en, "basic_target", TARGET_MODES, p, id, errs)
		var sp: Dictionary = _obj(en, "special", p, id, errs)
		var sp_p: String = p + ".special"
		var start: int = _int(sp, "start_tick", sp_p, id, errs, 1, max_ticks)
		var period: int = _int(sp, "period_ticks", sp_p, id, errs, 1, max_ticks)
		var warn: int = _int(sp, "warn_ticks", sp_p, id, errs, 1, max_ticks)
		if warn >= start:
			errs.append(_e("DATA_RANGE", sp_p + ".warn_ticks", id, "예고 틱은 첫 타격 틱보다 작아야 함"))
		if warn >= period:
			errs.append(_e("DATA_RANGE", sp_p + ".warn_ticks", id, "예고 틱은 반복 주기보다 작아야 함"))
		_int(sp, "damage", sp_p, id, errs, 1, 10000)
		_enum(sp, "target", TARGET_MODES, sp_p, id, errs)
		var p2s: int = _int(sp, "phase2_start_tick", sp_p, id, errs, 0, max_ticks)
		var p2d: int = _int(sp, "phase2_damage", sp_p, id, errs, 0, 10000)
		var p2t: String = _enum(sp, "phase2_target", TARGET_MODES + ["NONE"], sp_p, id, errs)
		if p2s == 0:
			if p2d != 0 or p2t != "NONE":
				errs.append(_e("DATA_RANGE", sp_p + ".phase2_start_tick", id, "phase2_start_tick=0 이면 phase2_damage=0, phase2_target=NONE"))
		else:
			if p2d <= 0 or p2t == "NONE":
				errs.append(_e("DATA_RANGE", sp_p + ".phase2_damage", id, "2페이즈가 있으면 damage>0, target 유효"))

	# environments
	for i in range(envs_a.size()):
		if typeof(envs_a[i]) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = envs_a[i]
		var p: String = "environments[%d]" % i
		var id: String = str(ev.get("id", ""))
		var dmg: int = _int(ev, "damage", p, id, errs, 0, 10000)
		var warn2: int = _int(ev, "warn_ticks", p, id, errs, 0, max_ticks)
		var tgt: String = _enum(ev, "target", ["NONE", "RANDOM_COLUMN"], p, id, errs)
		var hts = ev.get("hit_ticks", null)
		if typeof(hts) != TYPE_ARRAY:
			errs.append(_e("DATA_RANGE", p + ".hit_ticks", id, "hit_ticks 배열 필요"))
			continue
		var last: int = 0
		for j in range(hts.size()):
			if typeof(hts[j]) != TYPE_INT or hts[j] < 1 or hts[j] > max_ticks or hts[j] <= last:
				errs.append(_e("DATA_RANGE", "%s.hit_ticks[%d]" % [p, j], id, "1..max_ticks 엄격 증가 정수여야 함"))
			else:
				last = hts[j]
				if warn2 >= hts[j]:
					errs.append(_e("DATA_RANGE", "%s.warn_ticks" % p, id, "예고 틱은 타격 틱보다 작아야 함"))
		if hts.size() == 0:
			if dmg != 0 or warn2 != 0 or tgt != "NONE":
				errs.append(_e("DATA_RANGE", p, id, "예약 없는 환경은 damage 0, warn_ticks 0, target NONE"))
		else:
			if dmg <= 0 or warn2 <= 0 or tgt != "RANDOM_COLUMN":
				errs.append(_e("DATA_RANGE", p, id, "예약 있는 환경은 damage>0, warn_ticks>0, target RANDOM_COLUMN"))

	# regions / encounters
	for i in range(regions_a.size()):
		if typeof(regions_a[i]) != TYPE_DICTIONARY:
			continue
		var rg: Dictionary = regions_a[i]
		var p: String = "regions[%d]" % i
		var id: String = str(rg.get("id", ""))
		_str(rg, "label", p, id, errs)
		_int(rg, "hp_pct", p, id, errs, 100, 400)
		_int(rg, "damage_pct", p, id, errs, 100, 400)
		var eid: String = _str(rg, "environment_id", p, id, errs)
		_ref(eid, envs, p + ".environment_id", id, errs)
		var eids = rg.get("encounter_ids", null)
		if typeof(eids) != TYPE_ARRAY or eids.size() == 0:
			errs.append(_e("DATA_COUNT", p + ".encounter_ids", id, "encounter_ids 필요"))
			continue
		for j in range(eids.size()):
			var ref_id: String = str(eids[j])
			_ref(ref_id, encs, "%s.encounter_ids[%d]" % [p, j], id, errs)
			if encs.has(ref_id) and typeof(encs[ref_id]) == TYPE_DICTIONARY and encs[ref_id].get("region_id", "") != id:
				errs.append(_e("DATA_MISSING_REF", "%s.encounter_ids[%d]" % [p, j], id, "전투 %s 의 region_id 가 이 지역이 아님(양방향 불일치)" % ref_id))
	for i in range(enc_a.size()):
		if typeof(enc_a[i]) != TYPE_DICTIONARY:
			continue
		var ec: Dictionary = enc_a[i]
		var p: String = "encounters[%d]" % i
		var id: String = str(ec.get("id", ""))
		var en_no: int = _int(ec, "e", p, id, errs, 1, 12)
		if en_no != i + 1:
			errs.append(_e("DATA_RANGE", p + ".e", id, "e 는 1..12 연속(배열 순서)이어야 함"))
		var rid: String = _str(ec, "region_id", p, id, errs)
		_ref(rid, regions, p + ".region_id", id, errs)
		if regions.has(rid) and typeof(regions[rid]) == TYPE_DICTIONARY:
			var listed = regions[rid].get("encounter_ids", [])
			if typeof(listed) == TYPE_ARRAY and not (id in listed):
				errs.append(_e("DATA_MISSING_REF", p + ".region_id", id, "지역 %s 의 encounter_ids 에 이 전투가 없음(양방향 불일치)" % rid))
		_bool(ec, "boss", p, id, errs)
		var es = ec.get("enemies", null)
		if typeof(es) != TYPE_ARRAY or es.size() == 0 or es.size() > 6:
			errs.append(_e("DATA_COUNT", p + ".enemies", id, "적 1..6 필요"))
			continue
		var used: Dictionary = {}
		for j in range(es.size()):
			if typeof(es[j]) != TYPE_DICTIONARY:
				errs.append(_e("DATA_RANGE", "%s.enemies[%d]" % [p, j], id, "객체 아님"))
				continue
			var ep: String = "%s.enemies[%d]" % [p, j]
			var enid: String = _str(es[j], "enemy_id", ep, id, errs)
			var slid: String = _str(es[j], "slot_id", ep, id, errs)
			_ref(enid, enemies, ep + ".enemy_id", id, errs)
			_ref(slid, slots, ep + ".slot_id", id, errs)
			_int(es[j], "hp_override", ep, id, errs, 1, 100000)
			if slid != "":
				if used.has(slid):
					errs.append(_e("DATA_DUP_ID", ep + ".slot_id", id, "같은 전투 안 적 슬롯 중복: %s" % slid))
				used[slid] = true

	# modes
	var all_ids: Array = []
	for r in enc_a:
		if typeof(r) == TYPE_DICTIONARY:
			all_ids.append(str(r.get("id", "")))
	for i in range(modes_a.size()):
		if typeof(modes_a[i]) != TYPE_DICTIONARY:
			continue
		var md: Dictionary = modes_a[i]
		var p: String = "modes[%d]" % i
		var id: String = str(md.get("id", ""))
		var cap: int = _int(md, "party_cap", p, id, errs, 1, _geti(consts, "max_party", 6))
		var mids = md.get("encounter_ids", null)
		if typeof(mids) != TYPE_ARRAY:
			errs.append(_e("DATA_RANGE", p + ".encounter_ids", id, "배열 필요"))
			continue
		for j in range(mids.size()):
			_ref(str(mids[j]), encs, "%s.encounter_ids[%d]" % [p, j], id, errs)
		if id == "demo" and (mids.size() != 8 or mids != all_ids.slice(0, 8)):
			errs.append(_e("DATA_COUNT", p + ".encounter_ids", id, "demo 는 정확히 첫 8전투(e1..8)"))
		if id == "full" and mids != all_ids:
			errs.append(_e("DATA_COUNT", p + ".encounter_ids", id, "full 은 e1..12 전체(순서대로)"))
		if cap == 0:
			pass
	for need in ["demo", "full"]:
		if not modes.has(need):
			errs.append(_e("DATA_MISSING_REF", "modes", need, "필수 모드 없음"))

	# meta
	var meta: Dictionary = _obj(d, "meta", "", "", errs)
	_str(meta, "currency_id", "meta", "", errs)
	_int(meta, "loss_base", "meta", "", errs, 0, 1000)
	_int(meta, "win_base", "meta", "", errs, 0, 1000)
	_int(meta, "per_clear", "meta", "", errs, 0, 1000)
	var ups = meta.get("upgrades", null)
	if typeof(ups) != TYPE_ARRAY or ups.size() != 6:
		errs.append(_e("DATA_COUNT", "meta.upgrades", "", "영구 강화 6종 필요"))
	if typeof(ups) == TYPE_ARRAY:
		var seen_up: Dictionary = {}
		for i in range(ups.size()):
			if typeof(ups[i]) != TYPE_DICTIONARY:
				errs.append(_e("DATA_RANGE", "meta.upgrades[%d]" % i, "", "객체 아님"))
				continue
			var p: String = "meta.upgrades[%d]" % i
			var id: String = _str(ups[i], "id", p, "", errs, true)
			if seen_up.has(id):
				errs.append(_e("DATA_DUP_ID", p + ".id", id, "영구 강화 ID 중복"))
			seen_up[id] = true
			var mr: int = _int(ups[i], "max_rank", p, id, errs, 1, 10)
			var costs = ups[i].get("costs", null)
			if typeof(costs) != TYPE_ARRAY or costs.size() != mr:
				errs.append(_e("DATA_COUNT", p + ".costs", id, "costs 개수는 max_rank 와 같아야 함"))
			else:
				for j in range(costs.size()):
					if typeof(costs[j]) != TYPE_INT or costs[j] <= 0:
						errs.append(_e("DATA_RANGE", "%s.costs[%d]" % [p, j], id, "가격은 양의 정수"))
			_int(ups[i], "hp_pct_per_rank", p, id, errs, 0, 100)
			_int(ups[i], "atk_pct_per_rank", p, id, errs, 0, 100)
			_int(ups[i], "start_candidate_add", p, id, errs, 0, 3)
			_int(ups[i], "recruit_candidate_add", p, id, errs, 0, 3)
			_int(ups[i], "loot_reroll_per_run", p, id, errs, 0, 3)
			_bool(ups[i], "starter_choice", p, id, errs)
		for need2 in ["meta_hp", "meta_atk"]:
			if not seen_up.has(need2):
				errs.append(_e("DATA_MISSING_REF", "meta.upgrades", need2, "필수 영구 강화 없음"))

	_validate_node_tree(d, meta, errs)
	_validate_tavern(d, errs)
	_validate_weapon_row_bonus(d, errs)
	_validate_pr8(d, errs)
	_validate_pr9(d, errs)

	# rng
	var rng: Dictionary = _obj(d, "rng", "", "", errs)
	_enum(rng, "algorithm", ["xorshift32"], "rng", "", errs)
	for k in ["start_salt", "recruit_salt", "loot_salt", "environment_salt"]:
		_int(rng, k, "rng", "", errs, 0, BIG)
	if rng.has("name_salt"):
		_int(rng, "name_salt", "rng", "", errs, 0, BIG)

	# qa_fixtures 스키마
	for i in range(fx_a.size()):
		if typeof(fx_a[i]) != TYPE_DICTIONARY:
			continue
		var p: String = "qa_fixtures[%d]" % i
		var id: String = str(fx_a[i].get("id", ""))
		_obj(fx_a[i], "inputs", p, id, errs)
		_obj(fx_a[i], "expected", p, id, errs)

	return {"ok": errs.is_empty(), "errors": errs}
