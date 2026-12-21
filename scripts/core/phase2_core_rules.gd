extends RefCounted
## Phase 2 코어 규칙 — 스탯·피해·회복·보호막 정수 산식 (PHASE2-CORE-RULES-SPEC §1.3, §3.3~3.5, §5.1)
##
## - Node/SceneTree/delta 를 모르는 순수 로직. float 변환 금지(정수 곱셈 + floor 나눗셈만, int64).
## - 수치는 모두 phase2_data.json 에서 읽는다(생성자에 로드된 데이터 전달).
## - 종족·배지·상극·고립·광란·일시 버프·메타 등 PR2 이후 가산 항은 `t`(terms) 딕셔너리 인자로
##   이미 열려 있다. 키가 없으면 0. PR1 전투는 장비·기량·등급·줄 보정만 채운다.
##
## terms 키(전부 선택, 기본 0):
##   race_hp race_atk race_period  weapon_hp weapon_atk weapon_period weapon_skill_cd weapon_reduction
##   g(등급)  opt_sword opt_bow opt_staff opt_shield(옵션 점수)  badge_hp badge_atk badge_skill badge_reduction
##   badge_period badge_skill_cd badge_heal  meta_hp meta_atk(랭크)  greedy_bonus isolated_atk isolated_period
##   frenzy_atk frenzy_reduction temp_atk collision_atk collision_period  row_in row_period  row_skill(PR4a 줄·장비 스킬 보너스)
##   PR2 성향 상태: mood_atk(인싸 시무룩 -/반짝 +, 부호 포함)  rage_atk rage_incoming(다혈질 폭주)

const SHIELD_ID: String = "shield"  # 방패 착용 시 줄 불리 보정 해제 판정 대상 장비 ID

var data: Dictionary = {}
var c: Dictionary = {}            # constants
var classes: Dictionary = {}      # id -> class
var weapons: Dictionary = {}      # id -> weapon
var skills: Dictionary = {}       # id -> skill
var skill_by_combo: Dictionary = {}  # "W|sword" -> skill
var options: Dictionary = {}      # id -> option_def
var prog: Dictionary = {}
var training: Dictionary = {}
var meta_upgrades: Dictionary = {}  # id -> upgrade
var scaling: Array = []
## PR8-a: 소질·무기 역할. 역할은 classes 와 같은 모양(hp/atk/basic_ticks/basic_target/row_mods)이라
## 엔진의 기존 직업 조회(rules.classes[class_id])가 그대로 동작한다. classes 사전에 함께 색인하고
## 역할×무기 스킬 조합도 skill_by_combo 에 등록한다.
var pr8: Dictionary = {}
var pr9: Dictionary = {}            # PR9-a: 2라운드 교대 결전 규칙(라운드 주기·페이즈·보호 %·충전 배율·소질 연결)
var roles_by_weapon: Dictionary = {}   # weapon_id -> role
var roles_by_id: Dictionary = {}       # role id -> role
var talents: Dictionary = {}           # talent id -> talent
## PR8-b: 연쇄 장신구 6종 · 1차 전직 3종(데이터 순서 보존).
var accessories: Array = []
var accessory_by_id: Dictionary = {}
var first_classes: Array = []
var first_class_by_id: Dictionary = {}


func _init(d: Dictionary) -> void:
	data = d
	c = d["constants"]
	for x in d["classes"]:
		classes[x["id"]] = x
	for x in d["weapons"]:
		weapons[x["id"]] = x
	for x in d["skills"]:
		skills[x["id"]] = x
		skill_by_combo["%s|%s" % [x["class_id"], x["weapon_id"]]] = x
	pr8 = d.get("pr8", {})
	pr9 = d.get("pr9", {})
	for r in pr8.get("roles", []):
		var rid: String = str(r["id"])
		classes[rid] = r
		roles_by_id[rid] = r
		roles_by_weapon[str(r["weapon_id"])] = r
		var sid: String = str(r.get("skill_id", ""))
		if sid != "" and skills.has(sid):
			skill_by_combo["%s|%s" % [rid, str(r["weapon_id"])]] = skills[sid]
	for t in pr8.get("talents", []):
		talents[str(t["id"])] = t
	for a in pr8.get("accessories", []):
		accessories.append(a)
		accessory_by_id[str(a["id"])] = a
	for fc in pr8.get("first_classes", []):
		first_classes.append(fc)
		first_class_by_id[str(fc["id"])] = fc
	for x in d["option_defs"]:
		options[x["id"]] = x
	prog = d["equipment_progression"]
	training = d["training"]
	for x in d["meta"]["upgrades"]:
		meta_upgrades[x["id"]] = x
	scaling = d["party_scaling"]


# ───────────────────────── 정수 도우미 ─────────────────────────

## 정수 floor 나눗셈(음수도 floor). float 를 거치지 않는다.
@warning_ignore("integer_division")
static func fdiv(a: int, b: int) -> int:
	var q: int = a / b
	if (a % b != 0) and ((a < 0) != (b < 0)):
		q -= 1
	return q


static func clampi_inc(v: int, lo: int, hi: int) -> int:
	if v < lo:
		return lo
	if v > hi:
		return hi
	return v


static func tm(t: Dictionary, key: String) -> int:
	return int(t.get(key, 0))


# ───────────────────────── 장비·등급 ─────────────────────────

## xp(0..15)에서 등급 g 를 파생한다(저장하지 않음).
func grade_of(xp: int) -> int:
	var th: Array = prog["grade_thresholds"]
	var g: int = 0
	for i in range(th.size()):
		if xp >= int(th[i]):
			g = i
	return g


func option_per_point(weapon_id: String) -> int:
	return int(options[weapon_id]["per_point"])


## 장비 인스턴스 {weapon_id,xp,options} 에서 전투 산식용 terms(장비 몫)를 만든다.
func gear_terms(gear: Dictionary) -> Dictionary:
	var w: Dictionary = weapons[gear["weapon_id"]]
	var opts: Dictionary = gear.get("options", {})
	return {
		"weapon_hp": int(w["hp_pct_add"]),
		"weapon_atk": int(w["atk_pct_add"]),
		"weapon_period": int(w["basic_ticks_add"]),
		"weapon_skill_cd": int(w["skill_ticks_add"]),
		"weapon_reduction": int(w["damage_reduction_pct"]),
		"g": grade_of(int(gear.get("xp", 0))),
		"opt_sword": int(opts.get("sword", 0)),
		"opt_bow": int(opts.get("bow", 0)),
		"opt_staff": int(opts.get("staff", 0)),
		"opt_shield": int(opts.get("shield", 0)),
	}


func skill_for(class_id: String, weapon_id: String) -> Dictionary:
	return skill_by_combo.get("%s|%s" % [class_id, weapon_id], {})


# ───────────────────────── PR8-a: 역할·소질 ─────────────────────────

## 무기 → 기본 역할(검=전사 · 방패=탱커 · 지팡이=마법사 · 활=궁수). 없으면 {}.
func role_for_weapon(weapon_id: String) -> Dictionary:
	return roles_by_weapon.get(weapon_id, {})


func role_id_for_weapon(weapon_id: String) -> String:
	return str(roles_by_weapon.get(weapon_id, {}).get("id", ""))


func is_role_id(id: String) -> bool:
	return roles_by_id.has(id)


func role_of_id(id: String) -> Dictionary:
	return roles_by_id.get(id, {})


func talent_of(id: String) -> Dictionary:
	return talents.get(id, {})


# ───────────────────────── PR8-b: 연쇄 장신구 · 1차 전직 ─────────────────────────

func accessory_of(id: String) -> Dictionary:
	return accessory_by_id.get(id, {})


func has_accessory(id: String) -> bool:
	return accessory_by_id.has(id)


func first_class_of(id: String) -> Dictionary:
	return first_class_by_id.get(id, {})


func is_first_class_id(id: String) -> bool:
	return first_class_by_id.has(id)


## 이 소질로 도달할 수 있는 1차 전직 후보(데이터 순서).
func first_classes_for_talent(talent_id: String) -> Array:
	var out: Array = []
	for fc in first_classes:
		if str(fc["talent_id"]) == talent_id:
			out.append(fc)
	return out


## 현재 장착 무기에서 활성인 1차 전직 id. 조건: 해금 목록에 있고 그 전직의 무기를 장착 중.
## (다른 전직의 무기를 끼고 있으면 기본 직업으로 돌아가고, 재장착하면 그 전직이 다시 활성화된다.)
func active_first_class_id(unlocked: Array, weapon_id: String) -> String:
	for fc in first_classes:
		if str(fc["weapon_id"]) == weapon_id and unlocked.has(str(fc["id"])):
			return str(fc["id"])
	return ""


## 보호막 합산 상한 = 최대 HP 의 shield_cap_pct%(PR8-a §1 공통 규칙). 0 이하 max_hp 는 0.
func shield_cap(max_hp: int) -> int:
	if max_hp <= 0:
		return 0
	return fdiv(max_hp * int(pr8.get("shield_cap_pct", 20)), 100)


# ───────────────────────── 줄(앞/뒤열) 보정 §3.3 ─────────────────────────

## row_kind: "F"/"B". 방패 착용 시 shield_removes_negative 로 불리한 보정만 치환.
## 반환: {out_pct, incoming_add, period_add, warn(노란 경고)}
func row_mods(class_id: String, row_kind: String, weapon_id: String) -> Dictionary:
	var out_pct: int = 100
	var inc: int = 0
	var per: int = 0
	var remove: bool = false
	for rm in classes[class_id]["row_mods"]:
		if rm["row"] == row_kind:
			out_pct = int(rm["out_pct"])
			inc = int(rm["incoming_pct_add"])
			per = int(rm["period_add"])
			remove = bool(rm["shield_removes_negative"])
	if remove and weapon_id == SHIELD_ID:
		if out_pct < 100:
			out_pct = 100
		if inc > 0:
			inc = 0
		if per > 0:
			per = 0
	var warn: bool = out_pct < 100 or inc > 0 or per > 0
	return {"out_pct": out_pct, "incoming_add": inc, "period_add": per, "warn": warn}


# ───────────────────────── 스탯 §1.3 ─────────────────────────

func max_hp(h0: int, k: int, t: Dictionary = {}) -> int:
	var pct: int = 100 + int(training["hp_pct_per_k"]) * k + tm(t, "race_hp") + tm(t, "weapon_hp") \
		+ int(prog["grade_hp_pct"]) * tm(t, "g") \
		+ option_per_point("shield") * tm(t, "opt_shield") + tm(t, "badge_hp") \
		+ int(meta_upgrades["meta_hp"]["hp_pct_per_rank"]) * tm(t, "meta_hp")
	return fdiv(h0 * clampi_inc(pct, 1, int(c["max_hp_pct"])), 100)


func atk_pct(k: int, t: Dictionary = {}) -> int:
	var pct: int = 100 + int(training["atk_pct_per_k"]) * k + tm(t, "race_atk") + tm(t, "weapon_atk") \
		+ int(prog["grade_atk_pct"]) * tm(t, "g") \
		+ option_per_point("sword") * tm(t, "opt_sword") + tm(t, "badge_atk") \
		+ int(meta_upgrades["meta_atk"]["atk_pct_per_rank"]) * tm(t, "meta_atk") \
		+ tm(t, "greedy_bonus") + tm(t, "isolated_atk") + tm(t, "frenzy_atk") + tm(t, "temp_atk") \
		+ tm(t, "mood_atk") + tm(t, "rage_atk") - tm(t, "collision_atk")
	return clampi_inc(pct, int(c["min_atk_pct"]), int(c["max_atk_pct"]))


## 스킬 피해 전용 추가 보정(%p). 회복에는 적용하지 않는다.
func skill_extra(t: Dictionary = {}) -> int:
	return tm(t, "badge_skill") + option_per_point("staff") * tm(t, "opt_staff") + tm(t, "row_skill")


## PR4a: 직업 데이터 weapon_row_bonus — 특정 줄·장비 조합의 스킬 피해 보너스(%p). 마법사 뒷줄 지팡이만 데이터에 있다.
## row_mods 의 반환 형태(줄 불리 미리보기 표)는 건드리지 않으려고 별도 함수로 둔다.
func row_weapon_skill_bonus(class_id: String, row_kind: String, weapon_id: String) -> int:
	for b in classes[class_id].get("weapon_row_bonus", []):
		if str(b["row"]) == row_kind and str(b["weapon_id"]) == weapon_id:
			return int(b["skill_atk_pct_add"])
	return 0


func crowd_factor(sociopath_crowded: bool) -> int:
	if sociopath_crowded:
		return int(data["personality_balance"]["crowd_factor"])
	return 100


func incoming_pct(t: Dictionary = {}) -> int:
	var pct: int = 100 + tm(t, "row_in") - tm(t, "weapon_reduction") - tm(t, "badge_reduction") \
		- tm(t, "frenzy_reduction") + tm(t, "rage_incoming")
	return clampi_inc(pct, int(c["min_incoming_pct"]), int(c["max_incoming_pct"]))


func basic_ticks(p0: int, t: Dictionary = {}) -> int:
	var v: int = p0 + tm(t, "race_period") + tm(t, "weapon_period") + option_per_point("bow") * tm(t, "opt_bow") \
		+ tm(t, "badge_period") + tm(t, "row_period") + tm(t, "collision_period") + tm(t, "isolated_period")
	return clampi_inc(v, int(c["min_basic_ticks"]), int(c["max_basic_ticks"]))


func skill_ticks(skill_cd: int, t: Dictionary = {}) -> int:
	var v: int = skill_cd + tm(t, "weapon_skill_cd") + tm(t, "badge_skill_cd")
	return clampi_inc(v, int(c["min_skill_ticks"]), int(c["max_skill_ticks"]))


## UI 표시 공격력(피해 방어·계수·스킬 보정 제외). 실제 계산에는 쓰지 않는다(§1.3).
func display_attack(a0: int, atk_pct_v: int, crowd: int, row_out: int) -> int:
	return fdiv(a0 * atk_pct_v * crowd * row_out, 1000000)


# ───────────────────────── 피해·보호막·회복 ─────────────────────────

## 캐릭터 1타 피해. 분모 100^5, 중간 floor 없음, 최소 1 피해 없음.
func hit_damage(a0: int, coeff_pct: int, atk_pct_v: int, skill_extra_v: int, is_skill: bool,
		crowd: int, row_out: int, target_incoming: int) -> int:
	var pct: int = atk_pct_v + (skill_extra_v if is_skill else 0)
	pct = clampi_inc(pct, int(c["min_atk_pct"]), int(c["max_atk_pct"]))
	return fdiv(a0 * coeff_pct * pct * crowd * row_out * target_incoming, 10000000000)


## 사건 고정 피해(성향 반응·환경). 공격자 스탯과 무관.
func fixed_damage(amount: int, target_incoming: int) -> int:
	return fdiv(amount * target_incoming, 100)


func heal_pct(k: int, t: Dictionary = {}) -> int:
	return 100 + int(training["atk_pct_per_k"]) * k + int(prog["grade_atk_pct"]) * tm(t, "g") \
		+ option_per_point("sword") * tm(t, "opt_sword") \
		+ int(meta_upgrades["meta_atk"]["atk_pct_per_rank"]) * tm(t, "meta_atk")


## 회복 원량(초과분 포함). 공격력·충돌·고립·광란·일시공격·줄·피해감소와 무관.
func heal_amount(a0: int, heal_coeff: int, k: int, t: Dictionary = {}) -> int:
	return fdiv(a0 * heal_coeff * heal_pct(k, t) * (100 + tm(t, "badge_heal")), 1000000)


## unit: {hp, shield}. 보호막이 먼저 흡수. 반환 {damage, shield_loss, hp_loss, hp_after}
func apply_damage(unit: Dictionary, damage: int) -> Dictionary:
	var shield: int = int(unit["shield"])
	var hp_loss: int = maxi(0, damage - shield)
	var shield_loss: int = mini(shield, damage)
	unit["shield"] = shield - shield_loss
	if int(unit["shield"]) == 0:
		unit["shield_expires_at"] = 0
	unit["hp"] = maxi(0, int(unit["hp"]) - hp_loss)
	return {"damage": damage, "shield_loss": shield_loss, "hp_loss": hp_loss, "hp_after": int(unit["hp"])}


## 보호막은 하나의 잔량만. amount >= 잔량이면 교체(+만료 t+duration), 작으면 잔량·만료 모두 유지.
## cap > 0 이면 보호막 잔량을 cap 이하로 제한한다(PR8-a: 최대 HP 20% 상한). 반환 true=교체됨.
## 잔량 0 이면 만료 상태 제거.
func grant_shield(unit: Dictionary, amount: int, duration: int, t_now: int, cap: int = 0) -> bool:
	var rem: int = int(unit["shield"])
	if rem <= 0:
		unit["shield"] = 0
		unit["shield_expires_at"] = 0
		rem = 0
	var eff: int = mini(amount, cap) if cap > 0 else amount
	if eff >= rem:
		unit["shield"] = eff
		unit["shield_expires_at"] = t_now + duration
		if eff <= 0:
			unit["shield_expires_at"] = 0
		return true
	return false


## 틱 시작 만료 제거(t >= expires_at). 제거된 항목 이름 배열을 돌려준다.
func expire(unit: Dictionary, t_now: int) -> Array:
	var gone: Array = []
	if int(unit["shield"]) > 0 and t_now >= int(unit["shield_expires_at"]):
		unit["shield"] = 0
		unit["shield_expires_at"] = 0
		gone.append("shield")
	if int(unit.get("react_atk", 0)) > 0 and t_now >= int(unit.get("react_atk_expires_at", 0)):
		unit["react_atk"] = 0
		unit["react_atk_expires_at"] = 0
		gone.append("react_atk")
	return gone


# ───────────────────────── 적 §5.1 ─────────────────────────

func party_scale(n: int) -> Dictionary:
	return scaling[n - 1]


func enemy_hp(base_hp: int, n: int, region_hp_pct: int) -> int:
	return fdiv(base_hp * int(scaling[n - 1]["enemy_hp_pct"]) * region_hp_pct, 10000)


## 적 타격(기본·특수) 피해. 판정은 항상 원본 raw 로 계산(중간 floor 금지).
## PR8-b: floor_dmg_pct > 0 이면 한 층 더 보스 공격력 강화(누적 +%)를 raw 에 곱한다(기본 0 = 기존과 100% 동일).
func enemy_hit_damage(raw: int, n: int, region_damage_pct: int, target_incoming: int, floor_dmg_pct: int = 0) -> int:
	return fdiv(raw * int(scaling[n - 1]["enemy_damage_pct"]) * region_damage_pct * target_incoming * (100 + floor_dmg_pct), 100000000)
