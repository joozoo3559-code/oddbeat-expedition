extends RefCounted
## 반응 릴레이 — 《엇박자 원정대》의 심장 (PHASE1-SPEC §2·§3.2)
##
## 사건(태그) 하나가 성격을 만나 반응을 실행하고, 그 반응이 새 사건을 만들어
## 다음 동료에게 이어지는 규칙. 판정에는 이 파일과 combat_engine.gd 만 쓴다.
##
## 고정 규칙:
##  · 후보 = 기준점(anchor)과 상하좌우 인접(자기 자신 포함)한 살아 있는 아군 중
##          입력 태그·진영·세부 조건이 맞고, 쿨다운이 끝났고(ready_tick ≤ tick),
##          이번 연쇄에서 아직 반응하지 않은 유닛.
##  · 한 사건에서 후보가 여럿이면 슬롯 순서(앞1→앞2→앞3→뒤1→뒤2→뒤3) 첫 번째 한 명만 반응.
##    선택되지 않은 후보는 쿨다운을 쓰지 않는다.
##  · 반응한 유닛은 ready_tick = tick + 성격 쿨다운(80틱 = 4초).
##  · 반응이 일어나면 다음 사건의 기준점은 그 반응한 유닛으로 옮겨가고,
##    대상(target)과 대상 진영은 연쇄 끝까지 그대로다.
##  · 한 연쇄 최대 반응 3회(기점 포함 4단계). 한 유닛은 한 연쇄에서 1회만.
##  · 출력이 없으면(null) 종료. 대상이 KO되면 즉시 종료(재선정 없음).
##  · 소시오패스(target_condition "solo_only")는 인접 아군이 없어 각성한 때만 후보가 된다.
##
## 연출(Line2D 빔·떠오르는 숫자)은 engine.events[] 의 root/reaction/shield/damage 이벤트를
## UI가 소비한다. 규칙 판정은 여기서 끝난다.

var max_reactions_override: int = -1


## 기점 사건 하나를 받아 릴레이를 끝까지 해결한다.
## 반환: {chain_id, reactions, max_depth, stop_reason, tags}
func resolve_root(engine, tag: String, anchor_id: String, target_id: String, source_kind: String, source_id: String, target_team: String) -> Dictionary:
	var max_reactions: int = int(engine.balance.get("max_reactions", 3))
	if max_reactions_override >= 0:
		max_reactions = max_reactions_override

	var chain_id: int = engine.next_chain_id
	engine.next_chain_id += 1
	var origin_event_id: int = engine.next_event_id
	engine.next_event_id += 1
	var parent_event_id: int = -1
	var current_tag: String = tag
	var current_anchor_id: String = anchor_id
	var current_target_id: String = target_id
	var count: int = 0
	var used: Array = []
	var stop_reason: String = "NO_ELIGIBLE"
	var used_tags: Array = [current_tag] if current_tag != "" else []

	engine.emit_event({
		"type": "root", "tick": engine.tick, "chain_id": chain_id,
		"event_id": origin_event_id, "parent_event_id": parent_event_id,
		"tag": current_tag, "anchor_id": current_anchor_id, "target_id": current_target_id,
		"source_kind": source_kind, "source_id": source_id, "target_team": target_team,
		"reaction_index": 0
	})

	while count < max_reactions and current_tag != "":
		var anchor: Dictionary = engine.get_unit(current_anchor_id)
		var target: Dictionary = engine.get_unit(current_target_id)
		if anchor.is_empty() or target.is_empty() or int(anchor["hp"]) <= 0 or int(target["hp"]) <= 0:
			stop_reason = "INVALID_TARGET"
			break

		# 이 사건의 대상 진영 (연쇄 끝까지 동일)
		var side: String = "enemy" if bool(target.get("is_enemy", false)) else "ally"

		# 후보 찾기: 살아 있는 아군, 슬롯 순
		var candidates: Array = []
		for u in engine._alive_sorted(engine.heroes):
			var uid: String = str(u["id"])
			if uid in used:
				continue
			if not engine.slot_adjacent(str(u["slot"]), str(anchor["slot"])):
				continue
			var pers: Dictionary = engine.personalities_by_id.get(str(u["personality_id"]), {})
			if pers.is_empty():
				continue
			if not _accepts(engine, pers, current_tag, side, u, target):
				continue
			if int(u["ready_tick"]) > int(engine.tick):
				continue
			candidates.append(u)

		if candidates.is_empty():
			stop_reason = "NO_ELIGIBLE"
			break

		# 슬롯 우선순위 첫 번째 후보 한 명만
		var actor: Dictionary = candidates[0]
		var actor_id: String = str(actor["id"])
		var pers_actor: Dictionary = engine.personalities_by_id[str(actor["personality_id"])]
		used.append(actor_id)
		count += 1
		engine.reactions += 1
		actor["ready_tick"] = int(engine.tick) + int(pers_actor.get("cooldown_ticks", 80))

		var effect: Dictionary = pers_actor.get("effect", {})
		var eff_type: String = str(effect.get("type", ""))
		var amount: int = int(effect.get("amount", 0))
		var output = pers_actor.get("output", null)
		var output_tag: String = "" if output == null else str(output.get("tag", ""))

		# 연출용 반응 이벤트(효과 적용 전에 기록 → UI가 빔을 먼저 그린다)
		engine.emit_event({
			"type": "reaction", "tick": engine.tick, "chain_id": chain_id,
			"event_id": parent_event_id, "reaction_index": count,
			"actor_id": actor_id, "personality_id": str(actor["personality_id"]),
			"input_tag": current_tag, "target_id": str(target["id"]),
			"effect_type": eff_type, "amount": amount,
			"output_tag": output_tag, "anchor_id": current_anchor_id
		})
		engine.add_log("%.2f react %s %s on %s target=%s" % [float(engine.tick) / 20.0, actor_id, str(actor["personality_id"]), current_tag, str(target["id"])])

		# 효과 실행 (성격 반응 수치는 기량·무기 배율의 영향을 받지 않는 고정값)
		match eff_type:
			"shield":
				engine.apply_shield(target, amount, int(effect.get("duration_ticks", 0)), actor_id)
			"damage_fixed":
				engine.apply_damage(actor_id, target, amount, "reaction")
			"buff_next_basic":
				engine.apply_buff(target, amount, int(effect.get("duration_ticks", 0)), actor_id)
			_:
				push_warning("[RelaySystem] 알 수 없는 성격 효과: %s (%s)" % [eff_type, str(actor["personality_id"])])

		# 종료 조건
		if int(target["hp"]) <= 0:
			stop_reason = "TARGET_KO"
			break
		if output == null:
			stop_reason = "NO_OUTPUT"
			break
		if count >= max_reactions:
			stop_reason = "CHAIN_CAP"
			break

		# 다음 사건: 기준점은 반응한 유닛으로 이동, 대상은 그대로
		parent_event_id = engine.next_event_id
		engine.next_event_id += 1
		current_anchor_id = actor_id
		current_tag = output_tag
		used_tags.append(current_tag)

	engine.max_chain = maxi(int(engine.max_chain), count)
	engine.emit_event({
		"type": "chain_end", "tick": engine.tick, "chain_id": chain_id,
		"reactions": count, "stop_reason": stop_reason,
		"end_tag": current_tag, "target_id": current_target_id
	})
	return {
		"chain_id": chain_id,
		"reactions": count,
		"max_depth": count + 1 if count > 0 else 0,
		"stop_reason": stop_reason,
		"tags": used_tags
	}


## 성격이 이 사건을 받을 수 있는가 (입력 태그·진영·세부 조건).
func _accepts(engine, pers: Dictionary, tag: String, side: String, candidate: Dictionary, target: Dictionary) -> bool:
	var inp: Dictionary = pers.get("input", {})
	if str(inp.get("tag", "")) != tag:
		return false
	if str(inp.get("team", "")) != side:
		return false
	var cond: String = str(inp.get("target_condition", "alive"))
	if cond == "self_or_adjacent":
		# 예민함·친절함: 대상이 후보 자신이거나 후보에게 상하좌우 인접해야 한다
		if not engine.slot_adjacent(str(candidate["slot"]), str(target["slot"])):
			return false
	elif cond == "solo_only":
		# 소시오패스: 인접한 살아 있는 아군이 없어 '각성' 상태일 때만 연쇄에 낀다(판정은 엔진).
		if engine.solo_state_of(candidate) != "awakened":
			return false
	return true
