# CLAUDE-HISTORY.md — CLAUDE.md 전문 이력 (다이어트 전 원문)

> 2026-12-20 `CLAUDE.md` 다이어트(47.9KB · 264줄 → 약 6.9KB · 70줄) 때 **내용 누락 없이** 옮겨 둔 전문이다.
> 평소에는 읽지 말고, PR1~PR6 상세 상수·이력·예외 조항이 필요할 때만 해당 절을 찾아 읽는다.
> 절 번호(§0~§13)는 다이어트 전 `CLAUDE.md` 와 같다. 요약본은 [`CLAUDE.md`](../CLAUDE.md).

---

# CLAUDE.md — 엇박자 원정대 Godot 프로젝트 작업 규칙

이 문서는 **클로드 코드 / 코덱스**가 이 저장소를 이어받았을 때 지켜야 할 아키텍처와 코딩 규칙입니다.
기획 판단이 필요하면 `../DESIGN-V1.md` 와 `../PHASE1-SPEC.md`(우선순위는 PHASE1-SPEC > DESIGN-V1), 실행 전 검증은 `../PHASE1-VERIFY.py` 를 기준으로 합니다.

## 0. 프로젝트 정체성 (이걸 흔드는 변경은 하지 않는다)

- 《엇박자 원정대》는 **성격 반응 릴레이 자동전투 로그라이트**다. 핵심은 "같은 캐릭터라도 **배치**에 따라 연쇄가 이어지거나 끊겨 승패가 뒤집힘"이다.
- 캐릭터·무기·적 수를 늘려 경쟁하지 않는다. 사건 태그 5개와 성격 6종의 조합으로 재미를 만든다.
- 랜덤 배신·실시간 조작·3D·멀티플레이·영구 스탯 강화는 Phase 1 범위 밖이다. 무작위 보정으로 밸런스를 맞추지 않는다.

## 1. 절대 규칙 (위반 = PR 반려)

1. **엔진과 UI 완전 분리**
   - 규칙 판정은 `scripts/core/combat_engine.gd` + `scripts/core/relay_system.gd` 에서만 한다.
   - `scripts/ui/*` 는 엔진의 `events[]` 를 소비해 그리기만 한다. UI에 규칙(데미지 계산, 인접 판정, 쿨다운, 우선순위)을 하드코딩하지 않는다. 화면에 보여줄 연결 후보·이유도 엔진 함수/이벤트에서 읽는다.
   - 엔진은 `Node`·`SceneTree`·프레임률·애니메이션 시간·`delta` 를 몰라야 한다.
2. **정수 틱 결정론**
   - 논리 단위는 50ms 고정 틱(20틱/초). 시간은 `tick:int` 로만 다룬다. `float` 누적 시간으로 판정하지 않는다.
   - RNG는 `data/phase1_data.json > balance` 의 LCG 상수만 사용: `state = (1664525 * state + 1013904223) & 0xFFFFFFFF`.
   - 전투 씨앗: `combat_seed = (run_seed + 1009 * (stage_idx - 1)) & 0xFFFFFFFF`. 준비/영입 RNG와 전투 RNG는 분리한다.
   - 같은 시드·배치·장비·입력 → 같은 `get_result()` 와 같은 `log_lines`. 배속(1×/2×/4×)·창 포커스·렌더러는 결과를 바꾸지 않는다.
3. **데이터 주도**
   - 모든 수치(HP, 공격력, 계수, 쿨다운, 피해량, 지연 틱, 적 편성, 보상)는 `data/phase1_data.json` 에서 읽는다. 코드에 매직 넘버를 새로 박지 않는다.
   - JSON 숫자는 `DataLoader.load_data()` 의 `ints_only()` 를 거쳐 정수로 정규화한다(JSON은 float로 들어옴). 런타임에 문자열 수식 실행·`Expression` 사용 금지.
   - ID는 대소문자까지 명세 그대로(`W-S`, `F1`, `genius`, `frost_pass`). 새 데이터 추가 시 참조 무결성(직업·성격·출생지·적·태그)을 반드시 검증한다.
4. **사건 태그 5개 고정**: `N` 노출, `C` 공명, `T` 추격, `P` 보호, `W` 경고. 추가·이름 변경 금지(태그를 늘리려면 제이 검수 + 명세 개정).
   - 새 효과 타입(`effect.type`)을 늘리려면 `relay_system.gd`, `phase1_data.json`, `PHASE1-SPEC.md`, 테스트를 **함께** 수정한다.
5. **릴레이 규칙 (PHASE1-SPEC §2·§3.2)**
   - 후보: 기준점(anchor)과 자신 또는 상하좌우 인접(맨해튼 ≤1)한 살아 있는 아군 · 입력 태그·진영·세부 조건 일치 · `ready_tick <= tick` · 이번 `chain_id` 에서 미발동.
   - 후보가 여럿이면 슬롯 순서 `F1,F2,F3,B1,B2,B3` 첫 번째 **한 명만**. 선택되지 않은 후보는 쿨다운을 쓰지 않는다.
   - 반응 실행 직전 `ready_tick = tick + 80`. 한 연쇄 최대 반응 3회(기점 포함 4단계). 한 유닛은 한 연쇄에서 1회(기점 발행자 자신도 첫 반응은 가능).
   - 반응이 일어나면 다음 사건의 **기준점은 반응한 유닛**으로 이동, **대상과 대상 진영은 연쇄 끝까지 고정**.
   - 종료: 후보 없음 / 출력 없음(null) / 대상 KO / 3반응 도달. KO 대상 재선정·격파 태그로 새 루트 만들기는 금지.
   - 성격 반응 피해·보호막·버프는 **고정값**(기량·공격력·무기 배율 미적용).
5-1. **소시오패스 (솔로 특화 성격, `personalities[].passive.type == "solo_awaken"`)**
   - 판정은 엔진만: `solo_state_of(u)` = `awakened`(살아 있는 아군이 상하좌우에 없음) / `crowded`(인접 아군 있음). 대각선·먼 칸은 인접이 아니다.
   - 각성: 공격 배율 `awake_power_pct`, 기본 공격 간격 `-awake_basic_period_delta_ticks`틱, 🎯 노출(적)에 고정 피해(`input.target_condition == "solo_only"`). 붙어 있음: 공격 배율 `crowded_power_pct` · 연쇄 불참.
   - 광란: 각성 중 HP ≤ `awake_low_hp_pct`% → 배율 `+awake_low_hp_power_bonus_pct`, 받는 피해 `awake_low_hp_taken_pct`%(보호막 앞에서 floor 한 번).
   - 배율은 `atk0*(100+10k)*power/10000` 처럼 분자 전체에 곱한 뒤 floor 한 번. 일반 성격은 배율 100이라 기존 수치가 그대로다. 수치는 전부 데이터(`passive`)에 있다.
6. **전투 산술**
   - 반올림: 정수 분자/분모로 계산 후 `floor` 한 번. `max_hp = hp0*(100+12k)/100`, `basic = atk0*(100+10k)/100`, `skill = atk0*coeff*(100+10k)/10000`. 별도 최소 1 피해 없음.
   - 보호막: 단일 현재값. 새 부여량 ≥ 잔량일 때만 교체 + 만료 `tick+duration`, 작으면 잔량·만료 유지.
   - 침착함 버프: `next_basic_bonus = 8`, `bonus_expires = tick+80`. 기본 공격 1회에만 합산·소비(스킬·성격 반응 미적용). 재부여 시 만료 갱신.
   - 만료는 **틱 시작**에 `tick >= expiry` 제거. 같은 틱 공격은 적용받지 못한다.
   - 서리 지연: 피해를 받고 **살아남으면** 다음 기본 공격 예정 틱 +20(서리 출신) / +40(타 출신). 보호막으로 전부 막아도 적용. 스킬·성격 CD에는 영향 없음.
   - 종료 판정: 현재 행동(다중 타격·광역·릴레이 포함) 종료 시. **아군 전멸 LOSS 우선**, 그 다음 적 전멸 WIN, 1,200틱 생존 TIMEOUT(패배).
   - 적이 예고 후 KO되면 예약 공격 취소(재선택 없음). 광역 예고는 대상별 독립 루트(슬롯 순), 성격 `ready_tick` 은 공유.
7. **숨은 보정 금지**: 파티 인원수·빌드에 맞춰 적 HP·공격력·수를 몰래 조정하지 않는다. 밸런스는 데이터·규칙·플레이테스트로만.
8. **① 정석 무기 기본 장착 (주경님 피드백)**
   - 시작·영입 카드의 기본 장착은 `standard_weapon = {W: S, M: T, R: B}` (전사=검 / 마법사=지팡이 / 정찰자=활).
   - `cards[].weapon_id` 는 정석 무기다. 제이 원본 카드 무기는 `design_weapon_id` 로만 보존(참고·표시용). 영입/전리품으로 바꿔 끼우는 무기는 `weapon_kind_for(class, weapon)` 로 `standard` / `variation` 판정하고, 변칙이면 UI에 `변칙 · 스킬명` 배지를 단다.
   - 전투 중 무기 교체 금지(준비 단계만). **원정 모드**에서는 준비 단계에서 바꿔도 전투가 시작되지 않고, `전투 시작`을 눌러야 시작한다. 끼울 수 있는 무기는 자기 정석 무기(무한) + 보관함 사본(`Expedition.can_equip`). 옛 **빠른 데모**(`_quick_demo`)만 교체 시 그 전투를 처음부터 다시 시작한다.
8-1. **원정 루프 (준비 → 전투 → 보상) — 규칙은 `scripts/core/expedition.gd`, 판정은 엔진**
   - 단계: `PREP`(자리 이동·무기 교체·연쇄 예상선) → `BATTLE` → 승리 시 `REWARD`(전투 1~3) / `VICTORY`(전투 4 보스) · 패배/시간 초과는 `DEFEAT`. 끝나면 `새 원정 시작`만 가능.
   - 시작 파티·후보 수·단련 증가량 등은 `data > expedition`, 특성은 `data > traits[]`, 표시 문구는 `labels.expedition`. 게임을 열면 자동 전투가 아니라 **준비 단계**로 대기한다(기본: 브룬 1인, 앞2).
   - 자리 이동: 선택 → 빈 칸이면 `move`, 다른 아군이면 `swap`(`Expedition.move_hero`). 연쇄 예상선·소시오패스 각성/붙어 있음 미리보기는 `engine.preview_links()` / `solo_state_of()` 에서 읽는다(UI 에 인접·태그 규칙 하드코딩 금지).
   - 보상: ① 전리품 무기 후보 = 그 전투의 `reward_weapon_id` + 나머지 무기 중 추첨(최대 `loot_choices`), 1개 고르거나 넘김, 보관함 `stash_capacity` 4칸(가득이면 자동 종료). ② **동료 영입(후보 3, 정석 무기, 파티 3명이면 불가) vs 혼자 단련(특성 후보 3 중 1개 + 단련 +`train_rank_gain`, `rank_max` 한도)** — 둘 중 하나. 단련은 대장(첫 대원)이 받고 이미 가진 특성은 후보에서 제외.
   - **후보 추첨은 전투 RNG 와 분리된 별도 LCG 스트림**(결정론): `trait_seed / loot_seed / recruit_seed(stage)` 는 모두 `run_seed`·전투 번호·`balance` 상수에서 계산하고 Fisher–Yates(`(state>>8) % (i+1)`)로 섞는다. 전투 씨앗은 여전히 `combat_seed() = (run_seed + 1009*(stage-1)) & 0xFFFFFFFF` 하나. 추첨은 전투 결과를 바꾸지 않는다.
   - 숨은 보정 금지는 그대로: 파티 인원·특성에 따라 적 HP·공격력·수를 바꾸지 않는다.
8-2. **혼자 단련 특성 (`traits[]`, `engine.traits_of(u, kind)`) — 수치는 전부 데이터, 무작위 없음**
   - `on_basic_extra_damage`(번개): 기본 공격 직후 고정 추가 피해 `amount`. `on_basic_repeat`(2연타): 같은 대상에게 기본 피해의 `pct`% 한 번 더(floor 한 번). 둘 다 대상이 이미 쓰러졌으면 발동 안 함, 피해 category 는 `trait`.
   - `on_kill_shield`(승전 방패): 적을 쓰러뜨린 대원(성격 반응 포함)이 살아 있으면 자신에게 보호막(`amount`, `duration_ticks`, 보호막 교체 규칙 그대로).
   - `on_hurt_shield`(버티기 방패): 피해(광란 감소 후 > 0)를 받고 **살아남으면** 보호막, `cooldown_ticks` 마다 한 번(`trait_ready_tick`).
   - `basic_period_delta`(빠른 손): 기본 공격 간격 `delta_ticks` 단축(최소 1틱, 소시오패스 각성 단축과 합산).
   - 새 특성 종류(`kind`)를 늘리려면 `combat_engine.gd`, `phase1_data.json`, 이 문서, `test_runner.gd`(손계산 픽스처 `qa_fixtures.trait_cases`)를 함께 고친다. 표시 아이콘은 번들 폰트(NotoEmoji/NotoSansKR)에 있는 글리프만 쓴다(없으면 네모로 보임).
9. **② 쉬운 한글 용어 (주경님 피드백)**
   - UI 라벨: 슬롯 `앞1~3 / 뒤1~3`, `단련 0`, `단련 +1`, 태그 `🎯 노출 · ⚡ 공명 · 🔥 추격 · 🛡️ 보호 · ❄️ 경고`, 줄 이름 `앞줄/뒷줄`, 대상 우선순위 `앞줄부터 / 뒷줄부터 / …`.
   - 내부 ID·로그·데이터는 영문 그대로. 표시 문자열은 `data/phase1_data.json > tags / labels` 를 우선 사용한다.
   - 어려운 용어를 새로 만들지 않는다. 새 용어는 `labels`/`ui_rules_ko` 에 함께 등록.
10. **③ 옛날 노트북 호환 (주경님 피드백)**
    - `rendering_method="gl_compatibility"` (mobile 포함), `1280×720`, `stretch/mode="canvas_items"`, `aspect="keep"`. UI는 1280×720 논리 해상도 기준으로 확인.
    - 파티클·고해상도 셰이더·과한 광원·고해상도 전용 효과 금지. 목표는 주경님 PC(i5-9400F / GTX 1650 / RAM 16GB)에서 60fps, 최소 30fps 안정. 2D 도형·`Line2D`·`Label`·`ProgressBar` 수준을 선호.
    - 화면 흔들림/강한 섬광은 기본 끔. 사건은 색만이 아니라 아이콘+이름으로 병기.
    - **7차 예외(주경님 직접 요청)**: 적중 시 `battle_board.gd` 의 `_hit_juice()` 만 전장을 2~4px·0.1초 흔들고 흰 번쩍임(알파 ≤0.10)을 낸다. 상수는 `SHAKE_PX_*`/`SHAKE_SEC`/`FLASH_ALPHA`. 이 이상 강하게·길게 만들지 않는다. 눈발은 `CPUParticles2D` 50개(반투명, 캐릭터·글자 뒤).
    - 번들 폰트(NotoSansKR + NotoEmoji)에 없는 이모지는 새로 쓰지 않는다. 소리 버튼은 글자(`소리 ON`/`소리 OFF`)만 쓴다.

## 2. 코드 구조와 소유권

```
project.godot                    Godot 4.3 설정(렌더러·해상도·입력 맵)
scenes/Main.tscn                 메인 씬 (루트 Control + battle_board.gd)
data/phase1_data.json            모든 규칙 데이터 + QA 픽스처
scripts/core/data_loader.gd      JSON 로드, 정수 정규화, 표시 도우미
scripts/core/combat_engine.gd    틱 루프, 대상 선택, 피해/보호막/버프/지연, 적·지역 예고, 결과
scripts/core/relay_system.gd     기점 사건 → 성격 후보 검색 → 반응 효과 → 다음 사건
scripts/core/expedition.gd       원정 루프 규칙(준비·자리 이동·무기 보관함·보상 후보 추첨·영입/단련·승패 단계). Node 를 모른다
scripts/ui/battle_board.gd       보드·로그·배속·준비 화면(선택/이동·예상선)·보상/결과 오버레이·이벤트→연출(빔, 떠오르는 라벨)
scripts/ui/unit_view.gd          캐릭터 타일(Polygon2D 몸체·무기 아이콘·HP바·보호막·KO·선택 테두리)
scripts/ui/audio_manager.gd      Main 씬의 `AudioManager` 노드: BGM 루프·SFX 8종·음소거(연출 전용, 규칙 무관)
assets/audio/*                   CC0 오디오 9개(+CREDITS.md). 파일 이름·경로 고정 — 소리만 갈아끼울 수 있게 코드는 이름으로만 참조
tests/test_runner.gd             엔진 회귀 테스트 (SceneTree 스크립트)
tests/ui_smoke.gd                메인 씬 스모크 테스트 (SceneTree 스크립트)
```

### 엔진 API (바꿀 때 호출부까지 확인)

- `engine.load_phase1(path)` → 데이터 로드+configure. `engine.configure(data)` → 색인만.
- `engine.setup(data, stage_idx, combat_seed, hero_defs, origin_enabled=true)` — `hero_defs` 각 항목 `{id, slot, class_id, weapon_id, personality_id, rank, card_id?, origin_id?}`.
- `engine.start_battle(stage_idx, combat_seed, hero_defs, origin_enabled=true)` — 이미 configure 된 데이터로 재시작(무기 교체·재시도용).
- `engine.step_tick() -> bool` — 한 틱 진행. `engine.events` 가 그 틱의 이벤트 배열로 교체됨. `engine.run_to_end()` — 끝까지 진행 후 `get_result()`.
- `engine.finished`, `engine.result` (`WIN`/`LOSS`/`TIMEOUT`), `engine.tick`, `engine.heroes`, `engine.enemies` (Dictionary 배열, 참조 공유), `engine.get_unit(id)`, `engine.alive_heroes()`, `engine.alive_enemies()`.
- 특성: `engine.traits_by_id`, `traits_of(u, kind="")`, hero_defs 의 `trait_ids: Array`(선택). 유닛 Dictionary 에 `trait_ids`, `trait_ready_tick` 추가.
- 준비 미리보기: `engine.preview_links() -> [{from_id, to_id, tag, source:"skill"|"personality"}]` — 배치·성격·무기만으로 이어질 수 있는 정적 연결(앵커 인접 근사, 판정 아님, 엔진 상태 불변). 소시오패스는 `solo_state_of(u)`.
- 원정(`Expedition`): `new_run(seed)`, `combat_seed()`, `hero_defs()`, `move_hero(from_slot,to_slot)->"move"|"swap"|"none"`, `can_equip/equip`, `begin_battle()`, `report_result(res)->phase`, `take_loot/skip_loot/recruit/train`, `can_advance()/advance()`, `draw_trait_candidates/draw_loot_candidates/draw_recruit_candidates(stage)`, `summary()`, 상태 `phase/stage_idx/party/stash/offers`.
- 도우미: `select_target(actor_slot, candidates, mode)`, `select_row_targets(...)`, `slot_adjacent(a,b)`, `standard_weapon_for(class)`, `weapon_kind_for`, `weapon_kind_label_for`, `card_default_weapon(card_id)`, `skill_of(class, weapon)`, `hero_base_damage(u)`, `hero_skill_damage(u, coeff_pct)`, `hero_max_hp_for(class, rank)`, `hero_skill_damage_preview(class, weapon, rank)`.
- `engine.run_relay(tag, anchor_id, target_id, source_kind, source_id, target_team)` → RelaySystem. 반환 `{chain_id, reactions, max_depth, stop_reason, tags}`.
- `get_result()` 키: `result, tick, t, hp, ko, enemy_hp, nom, actual, in_nom, in_actual, absorbed, react_dmg, reactions, max_chain` (문자열 `hp`/`ko`/`enemy_hp` 형식은 PHASE1-VERIFY 결과와 동일하게 유지).

### `engine.events[]` 종류 (UI 계약)

`root` · `reaction` · `chain_end` · `skill_cast` · `basic_cast` · `enemy_basic_cast` · `damage` · `shield` · `shield_kept` · `buff` · `warning`(kind=`hazard`/`enemy`) · `impact` · `delay` · `ko` · `solo_state`(소시오패스 상태 변화) · `trait`(혼자 단련 특성 발동: unit_id, trait_id, target_id, amount) · `result`.
이 배열은 **연출 전용**이며 판정에 영향을 주지 않는다. 새 이벤트를 추가해도 `get_result()`·로그·기대값이 바뀌면 안 된다.

### UI 계층

- `battle_board.gd`: `_ready` → 데이터 로드 → `Expedition` 생성 → `_build_ui()` → `_begin_new_expedition()` → `_enter_prep()`(**자동 전투 시작 없음**). `_phase`(`PREP/BATTLE/REWARD/VICTORY/DEFEAT`)가 `BATTLE` 일 때만 `_process` 가 틱을 소비한다.
- 준비 입력: 타일/빈 칸 `gui_input` → `_on_cell_input` → `_on_cell_pressed(slot)`(선택 → 이동/맞교환 → `_refresh_prep()`; 마우스 클릭과 터치(마우스 변환) 공용). `_refresh_prep()` 는 현재 배치로 틱 0 엔진을 다시 만들어 보드·무기 패널·예상선(`_preview_layer`, `engine.preview_links()`)을 즉시 갱신. `_on_start_pressed()` → `Expedition.begin_battle()` → `_start_stage()`.
- 보상/결과: 전투가 끝나면 `_consume_result` 가 `Expedition.report_result()` 를 부르고 `★ 보상 고르기`/`원정 결과 보기` 버튼(`_next_button`)을 띄운다. 누르면 오버레이(`_show_reward_overlay` / `_show_end_overlay`, z_index 80)가 열린다. 선택은 `_on_loot_pressed / _on_recruit_pressed / _on_train_pressed / _on_advance_pressed / _on_new_run_pressed`.
- 빠른 데모: `_quick_demo=true`(좌측 `⚡ 빠른 데모 보기` / `▶ 원정으로 돌아가기`). 예전 방식(자동 전투 시작 · `다음 전투` · 파티 시험 소시오패스 데모)이며 `_set_demo_mode()` 가 진입점. 원정 상태(`_exp`)는 보존된다.
- 틱 소비: `_process(delta)` 가 `_acc += delta * _speed` 후 50ms마다 `_advance_one_tick()` 호출 → `engine.step_tick()` → `_consume_events(engine.events)`.
- 연출: `_spawn_beam(from_id, to_id, color, width)` (`Line2D`), `_spawn_float(text, world_pos, color, font_size, offset)` (`Label` 트윈). 좌표는 `_unit_center(uid)` (타일 전역 중심 → `_beam_layer` 로컬).
- 타일 갱신: `_refresh_unit_view(uid)` → `UnitView.refresh(unit)`. 새 상태 키를 타일에 보여주려면 `unit_view.gd` 도 수정.
- 무기 교체: `_on_weapon_choice(hero_idx, weapon_id)` — 원정은 `PREP` 에서만 `Expedition.equip()` 후 `_refresh_prep()`(전투 시작 안 함), 빠른 데모는 `_start_stage(_stage_idx)` 재시작.
- 7차 화면: 아군·적 블록 사이 가운데 간격 `MID_GAP_W`(250px), 타일 192×178(스프라이트 160px, 이름은 위 `NAME_H` 머리글 영역). 대원 정보/무기 바는 가운데 간격 안. 전투 시작·보상 고르기·다음 전투·원정 결과 보기 버튼은 모두 하단 중앙 같은 자리(`START_TOP`, 높이 56). `[로그]` 패널은 사용자가 눌렀을 때만 열린다(자동 열림 없음).
- 떠오르는 라벨은 `_spawn_float(text, pos, color, size, lane)` — 레인 `damage`(상단 중앙) / `buff`(좌측 아래: 흡수·보호막·버프) / `event`(오른쪽 위: 사건·경고·특성·KO). 같은 레인 연속 출현은 10px 스태거.
- 소리: `_sfx("sword" 등)` → `AudioManager.play_sfx()`. 같은 소리 최소 간격·동시 6음 제한, headless 에서는 재생 없이 판정·집계만. BGM 은 첫 클릭/탭/키 뒤 시작.
- 테스트 주의: headless 는 MSDF 글꼴 줄 높이를 ×3 으로 부풀려 측정한다(Label/Button `size` 신뢰 불가). 레이아웃 검사는 선언된 오프셋·상수로 하고, 실제 모습은 Xvfb(`xvfb-run … --rendering-driver opengl3`)로 캡처해 확인한다.
- 스테이지 이동: 원정은 보상 오버레이의 `다음 준비 단계 →`(`Expedition.advance()` → `_enter_prep()`). 빠른 데모의 `_on_next_pressed()` 만 WIN이면 다음 전투(4전투 후 처음으로), 아니면 같은 전투 재시도.
- 아이콘은 번들 폰트에 있는 글리프(★ ◆ ▲ ♪ ❖ ☀ ✓ ▶ 등)만 쓴다. 🎁🎉🧭🎒🔗✔ 등은 네모로 나오므로 금지.

## 3. 테스트 · 검증 규칙

- 기본 회귀: `godot --headless --path . --script res://tests/test_runner.gd` → **0 failed** 여야 한다(현재 858 checks).
- 씬 스모크: `godot --headless --path . --script res://tests/ui_smoke.gd` → **0 failed**(현재 189 checks: 원정 루프 73 + 빠른 데모 회귀 116).
- Godot 이 없으면 GitHub 릴리스(`Godot_v4.3-stable_linux.x86_64.zip`)를 받아 실행할 수 있다. 화면 확인은 `xvfb-run` + `--rendering-driver opengl3` + `get_viewport().get_texture().get_image().save_png()`.
- 새 기대값은 엔진 출력을 베끼지 말고 손계산 또는 독립 구현(Python)으로 만든다. 예: `qa_fixtures.trait_cases`(손계산), `qa_fixtures.expedition.draw_cases`(독립 Python 추첨 구현으로 교차 계산).
- 참조 대조: 루트의 `../PHASE1-VERIFY.py`(stdlib)는 명세의 독립 참조 시뮬레이터다. 엔진 수치·순서를 바꾸면 양쪽 결과가 같은지 확인하고, 다르면 **규칙 문서 → 참조 → 엔진 → 데이터 → 테스트** 순으로 함께 고친다.
- 회귀 기대값은 `data/phase1_data.json > qa_fixtures` 와 `test_runner.gd` 에 있다. 데이터 수치를 바꾸면 기대값을 "통과하도록" 임의 수정하지 말고, 명세 변경 근거를 커밋 메시지에 남긴다.
- 새 성격·효과·대상 모드·적 패턴을 추가하면 최소 1개의 결정론적 픽스처(고정 시드·배치·기대값)를 `qa_fixtures` 와 `test_runner.gd` 에 추가한다.
- Phase 1 통과 기준(명세 §7): 같은 파티 배치만 바꿔 승패가 뒤집히는 재현 테스트 5개 이상, 영입/단련 둘 다 보스 클리어, 100시드×3정책에서 재현 불일치·무한 연쇄·진행 불능 0.

## 4. 작업 순서 (남은 Phase 1 작업을 이어받을 때)

1. ~~준비 화면 · 영입 vs 단련 · 보관함~~ **1차 완료**(`expedition.gd`). 남은 것: 명세 §4.6 의 정적 연결 우선 추첨과 seed42 고정 후보 목록(M01,M02,R01 / R01,R02,W04) 맞추기(현재는 동일 직업 최대 2장만 적용, 후보 목록은 명세와 다름), 전리품 교체·폐기 UI, 단련 대상 선택(현재 대장 고정).
2. ~~배치 편집·연쇄 미리보기~~ **1차 완료**(탭 선택 이동/맞교환 · `preview_links`). 남은 것: 드래그, 실선/점선 구분, 끊김 이유 문구, 상황부(❄️/⚠️) 배지.
3. **결과 역추적**: 최대 콤보 타임라인(기점→반응1→반응2), 기여도, 패배 원인, 최근 사건 로그 확장.
4. **저장/복구**(준비 스냅샷·run_seed·단계), 재현·재시도.
5. **자동 시뮬레이션 스윕** (`--sweep` 동등: 100시드 × S1·S2·P1·P2, 고정 로스터)과 회귀 케이스 편입.
6. **정식 아트/사운드**: 자산마다 출처·라이선스·검수 이력 기록(자산 매니페스트). 유명 캐릭터·기존 게임 UI 모방 금지.

## 5. PR · 커밋 규칙

- PR 하나에 기능 하나 + 테스트 하나. 작은 단위로.
- 커밋 메시지에 **바꾼 규칙 / 추가한 테스트 / 알려진 제약**을 적는다.
- 유료 API·생성·등록·구매, 큰 콘텐츠 증량(직업·지역·성격 대량 추가)은 사전 승인(주경님/아루).
- Phase 1에서 재미 코어가 검증되지 않으면 Phase 2 콘텐츠 양산을 시작하지 않는다(명세 게이트).
- AI 생성 코드는 작은 PR + 데이터 계약 + 회귀 테스트로 부채를 막는다. 엔진 결과와 무관하게 화면만 바꾸는 리팩터는 `ui_smoke.gd` 로 확인한다.

## 6. 커밋 전 체크리스트

- [ ] `tests/test_runner.gd` 0 failed, `tests/ui_smoke.gd` 0 failed
- [ ] 새 아이콘이 번들 폰트에 있는 글리프인가(네모로 보이지 않는가)
- [ ] 새 수치가 `phase1_data.json` 에 있고 코드에 매직 넘버 없음
- [ ] UI에 규칙 하드코딩 없음(라벨·설명은 `tags`/`labels`/`ui_rules_ko` 또는 엔진 이벤트에서)
- [ ] UI 문구가 쉬운 한글(`앞1~3/뒤1~3`, `단련 0`, `🎯 노출 · ⚡ 공명 · 🔥 추격 · 🛡️ 보호 · ❄️ 경고`)인가
- [ ] 정석 무기 기본 장착 규칙(`standard_weapon`, `weapon_kind_for`)이 유지되는가
- [ ] `gl_compatibility` / 1280×720 / 무거운 효과 없음
- [ ] 같은 시드 두 번 실행 결과·로그 동일(결정론)
- [ ] 유료/승인 필요 작업이 없는가

## 7. Phase 2 (《오프클래스》 2막 미리보기) — 성향·배지·미리보기 규칙

Phase 1 규칙(위 전부)은 그대로다. Phase 2 는 `data/phase2_data.json` + `docs/PHASE2-CORE-RULES-SPEC.md` 를 따르며 Phase 1 파일(`phase1_data.json`, `combat_engine.gd`, `relay_system.gd`, `expedition.gd`)은 건드리지 않는다. 용어는 `성향`(성격 아님).

- **활성 성향 6종**: 소시오패스·인싸(`empath`)·다혈질·침착함·겁쟁이·욕심쟁이. 나머지 4종(fearless/giver/optimist/pessimist)은 `enabled:false` 로 데이터만 보존하고, 플레이어·샘플·무작위·UI·배지·연쇄·상극 어디에도 노출하지 않는다(`setup` 은 DATA_BAD_ENUM). 상극은 양쪽 모두 활성일 때만(소시오패스↔인싸, 다혈질↔침착함).
- **배지**: 종족/직업별 2인 이상 1종씩, 전투 시작 스냅샷 기준. 인접 상극(고블린↔엘프, 반대 성향)은 간선당 빨간 ✕ 하나(이유 여러 개 가능), 유닛별 상한 적용.
- **미리보기 = 전투 시작 스냅샷**: `phase2_preview.gd`(`build_preview`, `auto_place`)가 `Synergy.compute_party` 를 러너와 공유한다. UI(`scripts/ui/phase2_board.gd`)는 이 결과와 러너 `events[]` 만 그리고 규칙을 하드코딩하지 않는다. 문구는 `phase2_data.json > ui_text`.
- **자동 추천 배치**: 6칸 순열 전수, 정책 P 점수 최대(빨간 간선 최소가 항상 보장되지는 않음).
- **화면**: 상단 `2막 미리보기` 버튼으로 오버레이를 열고 `원정으로 돌아가기` 로 닫는다. Phase 1 흐름·첫 화면·상단 바 높이는 그대로. 번들 폰트에 있는 글리프만 사용(✕ 등은 Line2D 로 그림), 화면 흔들림/섬광 없음.
- **테스트**: `tests/phase2_pr2_test.gd`(조합 규칙·성향 6종·미리보기·자동 배치·UI) — Phase 1 3종과 함께 모두 0 failed 여야 한다.

## 8. Phase 2 PR3 — 런 루프·보상·서리 조각·저장 규칙

위 규칙은 모두 그대로다. PR3 는 `phase1_*`·`combat_engine/relay_system/expedition/data_loader` 를 건드리지 않고 `data/phase2_data.json`(키만 추가, schema 2 · `phase2_proposal_09` 유지)에 `ui_text` 를 더한다. 새 `ui_text` 키는 검증기 `UI_TEXT_KEYS` 에 함께 등록한다.

- **코어** `scripts/core/phase2_run.gd`(`RunRules`, RefCounted): 프로필(서리 조각·영구 성장 6종 랭크)·런(`START_DRAFT → PREPARE → BATTLE → REWARD(LOOT → RECRUIT_OR_TRAIN) → PREPARE … → END`)·배치·전투·정산·전리품·영입/단련·저장/복원 규칙은 전부 여기. UI 는 호출만 한다.
- **정산**: 승리 `6 + 3×클리어`, 패배/시간 초과 `3 + 3×클리어`, 탈출 = 패배식 + `tactical_escape` payload `shard_bonus`(클리어 수 불변), 포기 0. 한 번만 지급(`run.settled` + `profile.last_settled_run_id` + 조각 증가를 같은 저장에 묶는다).
- **RNG**: 시작/영입/전리품 xorshift32 3줄기(초기값 `seed ^ salt`), 후보 풀 = 종족4×직업4×활성 성향 6×무기4 = 384(비활성 4종 절대 불포함). 전투 씨앗 `(seed ^ (e*2654435761)) & 0xFFFFFFFF`, 0 이면 1.
- **전리품**: 낙하 등급 구간 E1~3 → 0, E4~7 → 1, E8~11 → 2. 흡수 `xp = min(15, xp+1+d)` · 옵션 `min(3, +1)`, 교체는 장비 통째 덮어쓰기, 다시 뽑기는 현재 무기 제외·구간 유지·1회. 욕심쟁이는 `Synergy.greedy_snatch`. 영입 후보는 전리품 확정 직후 한 번만 뽑고(정원 4 미만일 때), 수 = 3 + 시작 해금 + 인싸 `recruit_candidate_add`. 단련은 k+1(최대 11).
- **저장** `user://oddbeat_p2_profile.json` · `oddbeat_p2_run.json`(테스트는 경로 주입). 자동 저장은 단계 경계에서만, 개정 불일치는 `REPLAY_REV_MISMATCH`. 불러올 때 이미 정산된 런은 이중 지급하지 않고, `BATTLE` 은 `PREPARE` 로 되돌린다.
- **화면** `scripts/ui/phase2_run_board.gd`: 로비 → 시작 후보 → 준비 → 전투 재생 → 결과/보상 → 정산. 규칙 하드코딩 금지(코어 호출·`ui_text` 만). `battle_board.gd` 는 비헤드리스일 때만 `open_phase2_run()` 으로 자동 오픈하고, 헤드리스는 1막 준비 화면이 첫 화면이다. 오버레이가 열려 있으면 1막 `_process`/입력은 멈춘다. `2막 미리보기` 버튼(PR2)은 그대로이며 로비의 `2막 체험` 도 같은 오버레이를 연다.
- **테스트**: `godot --headless --path . --script res://tests/phase2_pr3_test.gd` → `PASS: 461 checks, 0 failed`. 기존 4종(858 / 364 / 764 / 396)과 함께 모두 0 failed.
- **알려진 한계**: 소시오패스 단련 +1칸은 명세·데이터에 없어 제외. 100시드 밸런스 고정은 별도 작업. 12전투 전체 UI·아트 교체·신규 효과음은 범위 밖.

## 9. Phase 2 PR4a — 여관 상점 · 노드 트리 · 파티 5인 · 난이도

위 규칙은 모두 그대로다. 수치·문구는 `data/phase2_data.json`(`tavern`, `meta.node_tree`, `ui_text`)에 있고 새 `ui_text` 키는 검증기 `UI_TEXT_KEYS` 에 등록한다. 기록: `docs/PR4A-BALANCE.md`.

- **파티 5인**: `RunRules.party_cap(run)` = 모드 상한 + `unlock_party5` 스냅샷 효과(최대 `constants.max_party`). 6칸 보드·`party_scaling` 은 그대로, 숨은 보정 없음.
- **동전(런 한정)**: 시작 0(+노드), E1~E3 승리 +3, 이월, 런이 끝나면 소멸. 저장·복원·`validate_run` 검사 대상. 영입 -3, 리롤 -1(노드: 첫 리롤 무료), 혼자 단련 0, 판매 +동전(욕심쟁이가 뺏지 않음). 새 필드는 `run.get("coins", 0)` 처럼 기본값으로 읽는다.
- **여관 상점**: 보상 화면은 한 화면(`b.screen=="REWARD"`). 왼쪽 전리품(`교체`/`흡수`/`판매`) 또는 혼자 단련, 오른쪽 동료 후보(`영입` · 영입용 `리롤`=`b.recruit_reroll_button`, 전리품 리롤 `b.reroll_button` 과 별개). 잭팟은 순수 코어 함수 `jackpot_info`, UI 는 금색 테두리 + `잭팟!` 만 그린다.
- **노드 트리 11개**(파티·솔로·여관 길): 기존 6종 id·`meta.upgrades`·`buy_upgrade` 는 유지, 신규 5종은 `profile.node_ranks` 와 런 스냅샷 `nodes`. API `node_rank/can_buy_node/buy_node/node_state`, 코드 `NODE_LOCKED`·`META_INSUFFICIENT`·`DATA_RANGE`·`META_IN_RUN`. 로비는 `b.node_buttons`(11) + `b.buy_buttons`(기존 6).
- **난이도**: E1 은 0노드·초보 배치로 384조합 전부 승리, E2~E4 는 상향. 얼음왕 주기·기본/특수 피해(7/12)는 PR1/PR2 고정값이라 불변.
- **직업·무기**: 마법사 뒷줄 지팡이 스킬 +20%(`classes[].weapon_row_bonus`). 생존 전사방패앞 > 마법사방패앞 > 마법사지팡이앞.
- **초보 자동 배치** `Preview.auto_place_beginner`(`RunRules.auto_place`): 전수 탐색 아님. PR2 `auto_place`(순열 최적)와 `phase2_board.gd` 는 그대로.
- **테스트**: `godot --headless --path . --script tests/phase2_pr4a_test.gd` → `PASS: 169 checks, 0 failed`. 기존 5종(858 / 364 / 764 / 396 / 493)과 함께 모두 0 failed.
- **시작 2명(후속)**: `start_pick_count(run)` = 1 + (스냅샷 `party_cap_add` > 0 ? 1 : 0). `choose_start` 는 한 번에 1명, 남은 선택이 있으면 START_DRAFT 유지(고른 후보 제외). 미해금은 1회 → PREPARE. 해금이면 E4 에 5명 풀파티. 문구 `run_draft_title_multi`.
- **잭팟 연출**: 후보 한 벌당 효과음 1회(PR4b 부터 `jackpot_chime`, 그전엔 `chain`)(첫 표시·리롤 공통, `_build_pick`), 잭팟 카드 금색 오버레이 알파 Tween(0.55↔1.0, 1초). 셰이더·흔들림·섬광 금지.
- **알려진 한계**: 힐러 점·모션·이펙트는 PR4b.

## 10. Phase 2 PR4b — 힐러 도트 · 모션/이펙트 · 게임 UI 테마 · 효과음 4종

위 규칙은 모두 그대로다. 이번 절은 **연출·UI·에셋 매핑만** 다룬다. 규칙·수치·RNG·코인 경제·잭팟 판정·`qa_fixtures` 는 건드리지 않는다. 새 ui_text 키는 `run_party_cap` 하나뿐(검증기 `UI_TEXT_KEYS` 등록).

- **힐러(H) 도트**: 스프라이트 매핑은 `unit_view.gd` 의 `CLASS_SPRITES`(`H → healer.png`) 한 곳. `sprite_path_for(false,"H",…)` 는 성향과 무관하게 healer.png(소시오패스 힐러도 동일). board 의 `cls if CLASS_SPRITES.has(cls) else "M"` 폴백은 H 에서 더 이상 마법사로 떨어지지 않는다.
- **0원 코드 이펙트(phase2_run_board.gd)**: Tween·Line2D·Polygon2D 만. 셰이더·고밀도 파티클·화면 흔들림·`Engine.time_scale` 금지. 이펙트 노드는 `_fx_layer` 에만 붙이고 0.1~0.8초 안에 `queue_free`(상한 `FX_NODE_CAP` 48 / 절대 `FX_HARD_CAP` 64 / 파티클 `PARTICLE_CAP` 8). `_clear_overlays`·`apply_result`·화면 전환 때 `_clear_fx()` 로 정리. 판정·틱·이벤트 순서는 읽기만 한다.
  - 근접: `UnitView.play_attack(dir, distance=44, tilt_deg=7)` 돌진 + 진행 방향 기울기, `_reset_motion()` 이 rotation 0·scale 1 을 정확히 복원. 타격(`damage`)에서 베기 선(`_fx_slash`)과 히트스톱.
  - 원거리: 무기 bow/staff(힐러 포함), 적은 `ENEMY_RANGED`(사냥꾼=활, 얼음왕=구슬) → `_fire_projectile`(0.16초) + 도착 별. 치유만 하는 힐러 시전에는 투사체 없음.
  - 힐러 치유: `heal` 이벤트의 `payload.healed`(없으면 `amount`)로 `+N` 팝업(0이면 생략), 링 2개·점 5개, `heal_cast`.
  - 연쇄: `_chain_light`(굵은 반투명 + 가는 밝은 선 + 화살촉, 도착 링/별) + 기존 점프·`연쇄!`·`chain` 유지, 타일 펀치 스케일 1.08.
- **히트스톱**: `hitstop_left`(실시간 0.05초, 4× 배속은 절반, 최소 간격 0.25초)는 `_process` 의 `_acc` 누적만 멈춘다. `advance_ticks(n)`(테스트·논리 틱)은 영향받지 않는다 — 결정론 보존.
- **게임 UI 테마**: 버튼은 `_button`(→`_style_button`), 카드는 `_panel`(기본 `PANEL_FILL`/`PANEL_BORDER` 청동, 모서리 10, 그림자), 바는 `_bar`. 기본 Button/Panel 회색 테마를 쓰지 않는다. 버튼을 직접 `Button.new()` 하지 말 것(예외: 카드 전체 투명 선택 버튼 `_style_card_button`). 노드 카드 상태색은 border 로 넘겨 유지. 버튼 문구에 장식 문자 금지, 크기는 기존 계약 유지.
- **레이아웃 계약**: 전리품 부제 y=104, 카드 y=138, 행 높이 80(보유 1~5명 동일). 미리보기 텍스트(3줄)와 `교체`/`흡수` 버튼은 **가로로** 나란히(텍스트 190px + 버튼 80px) — 줄이 늘어도 겹칠 수 없다. `_label` 은 요청 크기를 `want_size` 메타로 남긴다: 헤드리스는 폰트 줄 높이가 약 3배로 부풀려 측정되므로(실제 렌더는 정상) 레이아웃 테스트는 `want_size` 를 쓴다.
- **준비 화면 `최대 인원 N명`**: `b.party_cap_label`(x 1164, y 98), 전투가 시작되면 숨김.
- **효과음 12종**: 기존 8종 + `coin_sell`(판매) · `reroll_shuffle`(동료 리롤·전리품 다시 뽑기) · `jackpot_chime`(`잭팟!` 후보 한 벌당 1회, `솔로 잭팟`만 있으면 무음) · `heal_cast`(치유 1회당 요청). 간격/볼륨은 `audio_manager.gd` 표.
- **소리 토글**: `_sound_button` 은 모든 화면에서 보인다(전투는 배속 버튼 오른쪽 x 1018, 그 밖은 x 870 — 로비 `1막 클래식`과 겹치지 않음).
- **검증**: 시각 확인은 `xvfb-run -a godot --path . --rendering-driver opengl3 --script …` 로 스크린샷(`get_viewport().get_texture().get_image().save_png`)을 찍는다.
- **테스트**: `godot --headless --path . --script tests/phase2_pr4b_test.gd` → `PASS: 614 checks, 0 failed`. 기존 6종은 858 / 364 / 764 / 396 / **495** / 169(pr3 의 +1 은 `UI_TEXT_KEYS` 순회 검사가 새 키를 하나 더 보기 때문).

## 11. Phase 2 PR5 — 타이틀 · 8전투(잿불 숲) · 종족 도트 · 밸런스

위 규칙은 모두 그대로다. 이번 절은 **UI·에셋 매핑·8전투 편성 데이터**만 다룬다. 규칙 코드(`phase2_run.gd` 판정, 전투 러너, RNG, 동전 경제, 잭팟)·`qa_fixtures`·`phase1_*` 는 건드리지 않는다. 기록: `docs/PR5-BALANCE.md`.

- **타이틀 화면** `phase2_run_board.gd`: `screen == "TITLE"`, `show_title()`(profile/run 은 건드리지 않음, `message=""`), `b.start_game_button`(`게임 시작` → `show_lobby()`), 로비 `b.title_button`(`타이틀로`, **LOBBY 에서만** 보임). 타이틀에서는 상단 바 판·제목/진행/조각 라벨·`1막 클래식`·`2막 체험`·배속이 숨고 `소리 ON/OFF` 만 우측 상단(x 1176)에 남는다. 문구는 `ui_text`(`run_title_logo` · `run_btn_start_game` · `run_btn_to_title`, 검증기 `UI_TEXT_KEYS` 등록).
- **첫 진입 스위치**: `battle_board.open_phase2_run(profile_path := "", run_path := "", start_at_title := false)`. **비헤드리스 `_ready()` 만 `open_phase2_run("", "", true)`** 로 타이틀부터 시작한다. 기본값(false)·기존 2인자 호출은 `setup()` 이 `show_lobby()` 로 끝나는 계약(`screen == "LOBBY"`) 그대로이고, 헤드리스는 자동 오픈 없이 1막 준비 화면이 첫 화면이다. 1막 클래식 보드(`battle_board.gd` 의 1막 동작·문구)와 `frost_pass_bg.png` + `CLASS_SPRITES` 는 불변.
- **8전투 데모**: `modes[demo].encounter_ids` = `frost_01..04` + `ash_01..04`(정원 4 그대로, `full` 12전투 불변). E4(`frost_04`, boss)=중간 보스 → 일반 승리처럼 보상(여관)을 거쳐 E5, **E8(`ash_04`)** 승리에서만 정산(`6 + 3×8 = 30`, 패배식 `3 + 3×클리어`). 규칙 코드는 `final_battle_no(run)`(=모드 전투 수)만 읽으므로 그대로다. 검증기 demo 검사는 "정확히 첫 8전투". `regions[ash_mine].label` 은 `잿불 숲`(id·배율·환경·전투 순서 불변).
- **지역 배경 전환(단일 지점)**: `_topbar(mode)` → `_apply_region_theme(mode)`. TITLE=`title_bg.png`(어두운 층 알파 0.10), PREP/BATTLE/RESULT/REWARD=현재 전투의 지역(`RunRules.region_id_for(run)` → `REGION_BG`: `frost_pass`→`frost_pass_bg.png`, `ash_mine`→`ember_forest_bg.png`, 어두운 층 0.62), 그 밖(로비·시작 후보·정산)=`frost_pass_bg.png`. **여관(REWARD)도 같은 규칙**: E4 승리 직후는 아직 e=4 라 서리 고개, E5~E7 승리 직후는 잿불 숲. 진행 라벨은 `{지역} · {e}전투 / 8`. 지역 판정을 UI 에서 하드코딩하지 말고 코어 헬퍼만 쓴다.
- **종족 도트 우선**: `UnitView.RACE_SPRITES`(human/dwarf/goblin/elf → `race_*.png`)·`race_sprite_path_for(race_id)`(없으면 `""`). Phase 2 아군 창구(`_build_cand_card` · `_make_ally_view` · `_cand_mini_small` · `_cand_mini`, 2막 체험 `phase2_board._make_ally_view`)는 `_ally_sprite_path(u)` 로 종족 도트를 먼저 쓰고 없을 때만 기존 직업 도트로 폴백한다. `CLASS_SPRITES`·`sprite_path_for`·`sprite_flip_h_for` 와 적 스프라이트는 **무수정**(1막 클래식·pr4b 정적 검사 보호). 종족만으로는 직업을 알 수 없으므로 **직업 배지(1글자: 전·마·정·힐, 전사=적동 · 마법사=보라 · 정찰자=초록 · 힐러=금)** 를 타일(`configure` info `class_id`/`class_icon`, 무기 배지 바로 위)과 카드(`ClassBadge`/`WeaponBadge` 노드)에 함께 둔다. 배지 글자는 `classes[]`/`weapons[]` label 첫 글자뿐(새 한글 문구 없음).
- **밸런스(8전투 봇 시뮬)**: `tests/balance_report_pr5.gd` 는 표만 출력하는 리포트(판정 아님, 마지막 줄 `BALANCE_REPORT_DONE`, `-- --n0=40 --ns=30` 으로 빠르게). E5~E7·E8 수치는 데이터만(`ash_02~04` hp_override) 조정했고 `enemies[]` 기본값·지역 배율·파티 스케일링·E1~E4·`ash_01`·동전/정산 수치는 그대로다. 동전은 8전투에서 스마트 봇 평균 24.9개가 남지만 `win_coins`(E1 첫 보상 3 = 영입 비용 3)를 낮추면 영입 흐름이 바뀌므로 유지하고 근거만 기록했다.
- **금지 재확인**: 비활성 성향 4종 노출 금지 · 번들 폰트에 없는 기호(✕ 등) 금지 · 6칸 1280×720 `gl_compatibility` · 셰이더/고밀도 파티클/화면 흔들림 금지(타이틀 로고는 Label 그림자·테두리뿐).
- **테스트**: `godot --headless --path . --script res://tests/phase2_pr5_test.gd` → `PASS: 305 checks, 0 failed`. 기존 7종은 858 / 364 / 764 / 396 / **500** / **170** / **615**(pr3·pr4a·pr4b 의 수정 목록은 PR 본문 표).

## 12. Phase 2 PR6 — 전투 중 칸 숨김 · 그림자/확대 · 다키스트 타격 연출 · 여관 장비 강화(동전 소비처)

위 규칙은 모두 그대로다. 이번 절은 **연출·UI와, 동전을 쓰는 코어 함수 한 가지**(`forge_gear`)만 다룬다. 전투·적·보상 수치, RNG, `qa_fixtures`, `phase1_*` 는 건드리지 않는다. 데이터는 `tavern` 새 키 3개(`forge_cost` 10 · `forge_xp_gain` 1 · `forge_limit` 2 — 비용은 밸런스 리포트로 5→10 조정, 근거는 `docs/PR6-BALANCE.md`)와 `ui_text` 6키(`tavern_forge_*`, 검증기 `UI_TEXT_KEYS`·`TAVERN_KEYS` 등록)뿐이다.

- **UnitView 기본 모습 불변(1막 클래식 보호)**: `SPRITE_AREA`(184×160)·`NAME_H`·`ATTACK_DISTANCE`(44)·`ATTACK_TILT_DEG`(7)·`PUNCH_SCALE`(1.08)와 기본 `configure()`·`play_attack(dir)`·`play_hit()`·`play_punch()`·`play_reaction_jump()` 는 그대로다. PR6 의 모양은 **Phase 2 보드만** `set_p2_look(true)` + `set_tile_mode("prep"/"battle")` 로 켠다(`_apply_p2_look`). 1막(`battle_board.gd`)은 이 API 를 부르지 않는다.
- **칸 숨김**: 준비(PREP)에서는 사각 카드(채움 알파 0.04 · 테두리 1px 알파 0.22)·발판(알파 0.18)·6칸 슬롯 프레임(`cell_frames`, 테두리 0.22 · 채움 0.03)을 은은하게만 남기고, `start_battle()` 에서 카드 테두리 0 · 발판 숨김 · 슬롯 프레임/셀 `visible=false`. `cells`·좌표·준비 전용 클릭(`_on_cell_input` 은 `screen != "PREP"` 이면 무시)은 유지. 이름·HP 바·직업/장비 배지·상태 문구·보호막과 초록 화살표/빨간 선(`_line_layer`)은 위치·크기 그대로 선명하게 남긴다. 전투 중 `pulse_border` 는 사각 테두리를 되살리지 않고, 사각 히트/KO 플래시 알파는 0(스프라이트 붉은 틴트·흐림만).
- **그림자·확대(Phase 2 만)**: 발밑 타원 `Polygon2D`(28각 · 가로 114 × 세로 22 · `Color(0.02,0.04,0.10,0.38)` · 중심 (96,173))를 `_bg → _platform → 그림자 → 본체/스프라이트` 순서로 타일 직계에 둔다(숨쉬기와 무관하게 고정). 스프라이트는 `P2_SPRITE_SCALE` 1.16배(약 213×186)로 **발밑 기준선(y 178)·가로 중심 고정**, 위·좌우로만 확대. 숨쉬기 기준 y 는 `_sprite_rect()`. 테스트 훅: `has_ground_shadow()` · `shadow_rect()` · `sprite_display_rect()` · `is_tile_frame_hidden()` · `tile_frame_alpha()` · `tile_frame_mode()`.
- **돌진 + 잔상**: 근접 `skill_cast`/`basic_cast`/`enemy_basic_cast`(+ `enemy_special_cast` 는 `payload.target_ids[0]` 방향)는 `dash = clampf(타일 중심 간 거리 - TILE.x * 0.85, MELEE_DASH_MIN 60, MELEE_DASH_MAX 240)` 를 `play_attack(dir, dash)` 에 넘긴다(기본 44px 는 그대로, 0.07초 전진 · 0.13초 복귀 · 기울기 7°). 출발·중간 자리에 스프라이트 반투명 복사본 `TextureRect` 2장(알파 `AFTERIMAGE_ALPHA` 0.28 · 0.2초 fade → `queue_free`)을 `_fx_layer` 에 남기고 `_fx_ok()` 로 상한을 지킨다. 원거리(`RANGED_RECOIL` 14px + 투사체)는 불변. 돌진하는 타일은 0.25초 동안 `z_index 1`.
- **강타(순수 연출 판정 · 규칙 아님)**: `damage` 의 `outcome` 이 `skill`/`enemy_special`, 또는 `basic`/`enemy_basic` 이면서 `hp_after == 0`, 또는 대상 최대 HP 의 `HEAVY_HP_PCT` 20% 이상(피해 > 0)이면 강타. 연쇄 `reaction`·`environment` 는 제외. 강타 → 기존 `_request_hitstop()`(0.05초) + 줌/흔들림.
  - 줌: 전장 3레이어(`_field`·`_line_layer`·`_fx_layer`)를 감싼 `_battle_fx_root`(상단·하단 바·버튼은 밖)를 공격자·대상 중점 피벗으로 `HEAVY_ZOOM_SCALE` 1.05 · `HEAVY_ZOOM_SEC` 0.18초 당겼다 **정확히 `Vector2.ONE`** 로 복원.
  - 흔들림: 공격 방향 축으로 `HEAVY_SHAKE_PX` 6px 감쇠 5스텝(0.18초) 뒤 **정확히 `Vector2.ZERO`** 복원. 최소 간격 `HEAVY_FX_GAP_SEC` 0.3초(실시간, `_process` 가 `_heavy_cd` 를 깎음 — 헤드리스 `advance_ticks` 만으로는 한 번 발동 뒤 간격이 풀리지 않는다).
  - 정리: `_clear_fx()`·`_clear_content()` 가 줌·흔들림 트윈을 kill 하고 scale 1 · position 0 으로 복원. 새 노드는 만들지 않고 Tween 만 쓴다. 테스트 훅: `heavy_hit_count` · `zoom_active()` · `battle_zoom_scale()` · `battle_shake_offset()`.
  - **예외 명시**: §1-10 "화면 흔들림 기본 끔(7차 예외 2~4px)" 에 대한 **Phase 2 전투 강타 한정 예외**(PR6 요청). 강타에만, 위 간격으로, 최대 ±6px. 1막 클래식·그 밖의 화면·섬광·`Engine.time_scale` 은 여전히 금지.
- **여관 장비 강화(동전 소비처)**: 코어 `RunRules.forge_cost/forge_used/forge_remaining/can_forge/forge_gear`. `REWARD` 의 `RECRUIT_OR_TRAIN` 에서만, 비용 `forge_cost` 동전으로 보유자 `gear.xp = min(xp_cap, xp + forge_xp_gain)`(등급은 `rules.grade_of` 가 자동), 여관당 `forge_limit` 회. **`_advance` 하지 않고(화면·단계 유지) RNG 소비·후보 재생성·욕심쟁이 훅 없음.** 실패 코드 `REWARD_ALREADY_CLAIMED`(단계 아님)·`DATA_MISSING_REF`(보유자 아님)·`DATA_RANGE`(경험 최대/한도)·`COIN_INSUFFICIENT`, 실패하면 상태 불변. `run.forge_used` 는 `start_run`·`_advance` 에서 0, 저장·복원 대상, `validate_run` 은 0..`forge_limit` 정수(없으면 0 으로 취급). 읽기는 항상 `run.get("forge_used", 0)`.
- **강화 UI** `_build_pick` → `_build_forge`: 왼쪽 열 `혼자 단련` 행 아래 `forge_panel`(700×70, 단련 행 높이는 `min(76, 450/n)`), 제목 `forge_title_label` · 안내 `forge_hint_label`(`동전 10 → 장비 경험 +1 (이번 여관 0/2)`) · 사유 `forge_reason_label`(동전 부족 `tavern_need_coins` / 한도 `tavern_forge_max` / 경험 최대 `tavern_forge_xp_max`) · 보유자별 `forge_buttons[eid]`(`엘프 힐러 강화`, 높이 34). 파티가 가득 차 오른쪽 영입 영역이 조기 return 해도 보인다. 누르면 `forge(eid)`: 클릭음 → `forge_gear` → 저장 → `tavern_forge_done` 메시지 → `show_reward()`(화면 유지).
- **밸런스 리포트**: `tests/balance_report_pr5.gd -- --sink=0`(기본, PR5 정책 그대로) / `--sink=1`(여분 동전으로 강화). 표는 PR 본문, 수치는 `docs/PR6-BALANCE.md`.
- **테스트**: `godot --headless --path . --script res://tests/phase2_pr6_test.gd` → `PASS: N checks, 0 failed`(신규). 기존 8종은 858 / 364 / 764 / 396 / **506** / 170 / 615 / 305 (pr3 의 +6 은 `UI_TEXT_KEYS` 순회 검사가 새 키 6개를 더 보기 때문 — 검사 코드 수정 없음).

## 13. 타격감·도트·UI 참고 문서

수치·체크리스트만 따로 모은 `docs/GAME-FEEL-AND-UI-GUIDE.md` (히트스톱·피격 번쩍임·화면 흔들림·도트 정수 스냅·다키스트 8요소·Godot 4 UI/테마 주의). **연출·UI 를 새로 만들거나 손볼 때만** 읽는다 — 최종 기준은 위 규칙(§1-10·§10·§12)이고 이 문서는 참고·출발점이다.

## 14. Phase 2 PR7 — 던파식 바닥 띠 재배치 · 발바닥 기준점 + 타원 그림자 PIN · Y-Sort · HP 숫자 잘림 수정

위 규칙은 모두 그대로다. 이번 절은 **UI 레이아웃·연출만** 바꾼다(규칙·RNG·판정·`phase1_*`·1막 클래식 무수정). 데이터·`ui_text`·코어 변경 없음.

- **바닥 띠(벨트스크롤)**: `phase2_run_board.gd` — `GROUND_BAND_TOP` 452 · `GROUND_BAND_BOTTOM` 638(하단 바 윗선) · `ROW_STEP` 70 · `FOOT_Y0` 462 · `FIELD_Y0` 294(= 462 − `UnitView.P2_FOOT_Y` 168). `_ally_pos`/`_enemy_pos` 는 그대로 `FIELD_Y0 + ROW_STEP*row` → 3줄 발바닥 462/532/602 가 서리 고개·잿불 숲 배경 모두의 돌바닥/지면 띠 안에 들어간다(앞줄 HP 바 밑 636 ≤ 638).
- **발바닥 기준점**: `UnitView` — `P2_FOOT_X` 96 · `P2_FOOT_Y` 168 · `P2_SPRITE_FOOT_U` 0.5 · `P2_SPRITE_FOOT_V` 244/256(스프라이트 13종 PNG 불투명 bbox 세로 12..244 · 가로 중심 128 로 동일 — `phase2_pr7_test` 가 픽셀 대조). `_sprite_rect()` 가 1.16배(213.44×185.6) 표시 사각형에서 발바닥 지점을 (96,168)에 맞춘다. 훅: `foot_local()` · `sprite_foot_local()`.
- **그림자**: `P2_SHADOW_CENTER` (96,172) · `P2_SHADOW_RADIUS` (57,10) → 114×20 · 28각 · `Color(0.02,0.04,0.10,0.42)` — 발바닥 바로 아래, HP 바(y 184~)보다 위. 그리기 순서 `bg → platform → 그림자 → body/sprite → UI`. 그림자는 **바닥 고정**: `_apply_pose`/`_pin_shadow_to_ground`(타일 위치·회전·스케일의 역변환으로 그림자를 `home + P2_SHADOW_CENTER` 에 고정 — 돌진·반동·피격 흔들림·연쇄 점프·펀치 스케일 중에도 Δ0) · `_reset_shadow_to_home()` · 훅 `shadow_global_center()` · `shadow_expected_rect()`.
- **Y-Sort**: 유닛 `z_index` = `YSORT_Z_BASE` 10 + 발바닥 y 오름차순(같은 y 는 id 순) = 10..15, `_line_layer` 40 · `_fx_layer` 50 아래. `ground_y` 메타(배치 당시 타일 y)로 정렬해 돌진·점프로 타일이 움직여도 순서가 흔들리지 않는다. `_apply_y_sort()` 를 `_refresh_prep()`·`start_battle()` 에서 호출. 돌진 lift 는 `YSORT_LIFT_Z` 39(0.25초 뒤 `ysort_z` 복원). 훅 `_ground_foot_y(v)`.
- **HP 숫자 잘림**: Phase 2 HP 바 `P2_HP_BAR_POS` (8,184) · `P2_HP_BAR_W` 106 · `P2_HP_BAR_H` 18 · `P2_HP_FONT_SIZE` 10(줄 높이 14.5px + 여백 3.5). 라벨은 바와 같은 사각형·가운데 정렬, 밝은 글자 `#f4f8ff` + 어두운 테두리 3px(남은 HP 가 적어 어두운 바탕 위에서도 읽힘). 1막 클래식 HP 바 (8,164,140,11) · 라벨 (8,163,140,13) 9px 어두운 글자 그대로(`set_p2_look(false)` 시 정확히 복원).
- **준비 화면**: 사각 카드(`_bg`)·선택 테두리(`_select_frame`)·슬롯 프레임(`cell_frames`)을 발밑 바닥 발판 `P2_PLATE_RECT` (0,137,192,64)로 — 겹친 줄에서도 6개 발판이 겹치지 않는다(은은한 알파 0.04/0.22 · 발판 알파 0.18 유지, 전투 시 숨김 그대로). `_bg`·`_select_frame` 앵커를 TOP_LEFT 고정으로 바꿔 크기 변경이 가능하게 함(클래식 크기 192×178 동일).
- **간선 마커**: 겹친 줄에서 마커가 유닛 UI 와 겹치지 않게 크기·자리 조정 — `EDGE_RED_BAR_HALF` 20 · `EDGE_RED_X_HALF` 10 · `EDGE_RED_W` 4 · `EDGE_GREEN_HALF` 18 · `EDGE_GREEN_HEAD` 7 · `EDGE_GREEN_W` 3.5 · `EDGE_GREEN_OFF` 5. `_edge_point`: 가로(같은 줄)는 `EDGE_H_DY [44,34,31]`(줄마다 유저 UI 밴드 사이 빈 줄) · 세로(다른 줄)는 `lower.x + EDGE_V_X` 135(이름·HP 바 끝 114 와 배지 156 사이 42px 통로) · y = 두 타일 중심 중간 − 8. `WARN_PILL_DY` −24(머리 위). 훅: `_edge_point(e)`.
- **명시적 갱신(PR6 테스트 3곳)**: `tests/phase2_pr6_test.gd` — ① HP 바 위치 기대값 (8,164)→`UnitView.P2_HP_BAR_POS`, ② HP 바 rect 높이 11→`v._hp_bar.size`, ③ 이웃 스프라이트 겹침 검사를 다른 열끼리만(같은 열 다른 줄은 PR7 Y-Sort 의도된 겹침).
- **알려진 한계**: 같은 열에서 앞줄 유닛이 뒷줄 유닛을 가리면(벨트스크롤 겹침) 뒷줄의 HP 바·배지도 앞 유닛 스프라이트에 가려질 수 있다 — 전투 중 Y-Sort 의도된 결과. 이름·후면 발판은 가려지지 않는다.
- **테스트**: `godot --headless --path . --script res://tests/phase2_pr7_test.gd` → `PASS: 90 checks, 0 failed`. 기존 9종 무수정 통과(pr6 는 위 3곳만 갱신): 858 / 364 / 764 / 396 / 506 / 170 / 615 / 305 / 272 → 합계 **4,340 checks, 0 failed**.

## 15. Phase 2 PR8-a — 소질 4종 · 무기 기본 역할 · 무기+장신구 2슬롯 · 무기 맞바꾸기 · 공통 전투 이벤트 버스 · 보호막 20% 상한 · 무기별 숙련 · 밀집 열 겹침 완화

위 규칙은 모두 그대로다(1막 클래식·`phase1_*`·`combat_engine` 등 동결 파일 무수정). 이번 절은 **Phase 2 규칙 계층의 첫 대개편**이다 — `종족` 효과와 고정 `종족 상극` 을 제거하고, 영입 용병을 **소질 1 + 성향 1 + 무기 1** 로 바꿨다(직업은 무기에서 파생하는 기본 역할). 연쇄 장신구 6종 실제 효과·팝업, 1차 전직 3종, 보스 후 `[한 층 더]` 는 **PR8-b 범위**라 넣지 않았고(장신구 칸·이벤트 버스·숙련 데이터의 구조만), 흡수·강화·추가 슬롯은 **UI/진입 비활성화**로 안전 정리했다(데이터·함수 보존). 기준 문서 `GAME-VISION-B.md` 는 저장소 `docs/` 에 복사하지 않는다.

- **데이터(`data/phase2_data.json`, `rules_revision` = `pr8a_proposal_01`, schema 2 유지)**: 최상위 `pr8` 블록 신설 — `shield_cap_pct` 20 · `mark_bonus_pct` 25 · `mastery_per_win` 1 · `event_hooks` 8종(순서 고정: `on_attack_hit` · `on_damage_taken` · `on_heal` · `on_shield_gained` · `on_shield_broken` · `on_mark_applied` · `on_kill` · `on_bonus_damage`) · `roles` 4종 · `role_badges` 4종 · `talents` 4종 · `role_badges` · `accessories` `[]`(구조만). `ui_text` 신규 21키(`pr8_*`). 검증기(`phase2_data_validator.gd`): `UI_TEXT_KEYS` 등록 + `PR8_HOOKS`/`PR8_ROLE_WEAPONS`/`PR8_TALENT_TYPES` 계약 검사 `_validate_pr8`. `races`·`classes`·`badges`·`race_conflicts`·`absorb`·`forge` 데이터는 삭제하지 않고 남겼다(legacy 단위·저장본 호환).
- **역할 4종(`pr8.roles`, `CoreRules.role_for_weapon/role_id_for_weapon/role_of_id`)**: `검 sword` → `warrior` 전사(HP 100 · 공격 110% · 기본 30틱 · 스킬 `W-S` · 앞줄 우선 · 근접 돌진 후 복귀, 전열) · `방패 shield` → `tanker` 탱커(HP 100+방패 20% · 스킬 `W-D` · `start_shield_pct` 20 · `start_shield_ticks` 1200 → 전투 시작 시 최대 HP 20% 보호막 · 돌진 후 복귀, 전열) · `지팡이 staff` → `mage` 마법사(HP 82 · 공격 108% · 기본 28틱 · 스킬 `M-T` · 제자리 원거리, 전열) · `활 bow` → `archer` 궁수(HP 90 · 공격 105% · 기본 24틱 · 스킬 `R-B` · `basic_target` BACK · 제자리 원거리, 후열). 스킬은 `skill_by_combo`(역할 id|무기 → 기존 스킬)로 기존 `W-S/W-D/M-T/R-B` 를 그대로 쓴다. 역할 2인 배지 `role_warrior_2` HP+8% · `role_tanker_2` 받는 피해 −8% · `role_mage_2` 스킬 공격 +8% · `role_archer_2` 기본 −2틱(`Synergy.badges_def = badges + pr8.role_badges`; 구 배지는 legacy `class_id` W/M/R/H 단위에만 매칭).
- **소질 4종(`pr8.talents`, 전투 중 소질 보유 단위에만 적용)**:
  - `combat_sense` 전투 감각 — 기본 공격 2회 적중마다(같은 대상) 기본 공격 피해량의 50% 추가 피해. 피해 이벤트 `outcome` `"bonus_damage"`(기본 공격 판정 아님 → `on_attack_hit` 미발행, 마력 표식 미소모, 횟수 미포함).
  - `mana_affinity` 마력 감응 — 기본 공격 2회 적중마다 대상에게 `마력 표식`(대상 `mana_mark` 불리언, 중첩 불가 · 이미 있으면 신규 부여 없음). 다음 기본 공격 피해 `fdiv(dmg × 125, 100)` 후 소멸(`mark_consumed` 이벤트), 스킬 피해·스킬 적중에는 미적용·미소모.
  - `tough_body` 강인한 체질 — 전투 중 최초 HP 피해(보호막이 흡수해 `hp_loss` 0 인 피해 제외) 1회 → 최대 HP 20% 보호막(`tough_used`).
  - `life_affinity` 생명 감응 — 기본 공격 2회 적중마다 자신의 최대 HP 15% 회복(실제 회복 0 이면 이벤트·훅 없음, `heal` 이벤트 `outcome: "talent"`).
- **단위 모양(PR8)**: `{entity_id, talent_id, personality_id, class_id(무기에서 파생한 역할 id), k, gear:{weapon_id,xp,options}, accessory_id:"", mastery:{sword:0,bow:0,staff:0,shield:0}}`. `race_id` 없음(PR8 단위에 `race_id` 가 있으면 검증·러너 모두 `DATA_BAD_ENUM`). 후보 풀 = 소질 4 × 활성 성향 6 × 무기 4 = **96** (`build_pool`). `class_id` 가 무기 기본 역할과 다르면 거부. legacy 모양(race_id/class_id 있고 talent_id 없음) 단위는 옛 규칙 그대로 허용(기존 테스트·저장본 보호) — 단 `class_id` 가 역할 id 인 legacy 모양 단위는 `is_role_id` 로 판별해 PR8 경로를 타므로 주의.
- **2슬롯 · 무기 맞바꾸기**: 장비 슬롯 = 무기 1칸(`gear`) + 장신구 1칸(`accessory_id`, PR8-a 는 빈 문자열만 허용 — 콘텐츠 없음). `RunRules.swap_weapons(run, eid_a, eid_b)` — **PREPARE 에서만**(아니면 `RUN_BAD_STATE`), 같은 대원 거부(`DATA_RANGE`), 없는 대원 `DATA_MISSING_REF`. `gear`(무기·경험·옵션)만 맞바꾸고 `class_id` 를 새 무기의 역할로 동기화(`_sync_role`), 소질·성향·기량·장신구·`mastery` 는 캐릭터에 유지. 전리품 교체(`claim_loot` replace) · 시작 무기 변경(`choose_start` weapon)도 `class_id` 동기화. UI: 준비 화면 선택 상세 아래 `pr8_swap_btn`(`무기 맞바꾸기`) → 모드(`swap_source_id`) → 다른 보유자 카드/점유 칸 클릭으로 즉시 교환(`pr8_swap_done` 메시지, 선택은 원래 대원 유지). `b.toggle_swap_mode()` · `b.swap_weapon_with(other)` · `b.swap_button` · `b.swap_source_id`.
- **흡수·강화 비활성(안전 정리)**: `claim_loot` mode `absorb` → `PR8_DISABLED` · `loot_preview(..., "absorb")` → `{mode, disabled:true}` · UI 전리품 행은 교체 열만(흡수 버튼·미리보기 없음, `loot_buttons[eid]["absorb"] == null` · `loot_texts[eid]["absorb"] == ""`) · `can_forge` → `ok:false, code:"PR8_DISABLED"` · `forge_gear` → `PR8_DISABLED` · `_build_pick` 에서 `_build_forge` 호출 안 함(강화 패널·버튼·문구 없음). `apply_absorb·forge_*·tavern.forge_*·ui_text.tavern_forge_*` 데이터/함수는 안전 정리용으로 보존.
- **공통 전투 이벤트 버스(`phase2_combat_runner.gd`)**: 소질 보유 아군이 있으면 `_pr8 = true`. `_bus_emit(hook, actor_id, target_id, payload)` — `hook_log` 에 `{hook, tick, action_order, actor_id, target_id, payload}` 를 **발생 순서대로** 남기고 등록 순서(아군 슬롯순)대로 즉시 처리(깊이 우선). 소질은 `_register_bus_listeners()` 로 `on_attack_hit`(전투 감각·마력 감응·생명 감응) / `on_damage_taken`(강인한 체질)을 듣는다. 훅별 인자 규약: `on_attack_hit` actor=공격자·target=피격자(기본·스킬·적 공격만; `bonus_damage`·`reaction`·`environment` 제외, `payload.is_basic`) · `on_damage_taken` actor=맞은 유닛·target=공격자(HP 피해 있을 때만) · `on_shield_broken` actor=보호막 주인(보호막이 0 이 된 순간만 — 만료 `shield_expire` 는 아님) · `on_kill` actor=처치자·target=사망자 · `on_heal` actor=회복원·target=회복 대상(`payload.healed`) · `on_shield_gained` actor=보호막 주인·target=원천(실제 증가분 >0 일 때만) · `on_mark_applied` actor=부여자·target=대상 · `on_bonus_damage` actor=원천·target=피격자. `_apply_hit` 은 이제 결과 Dictionary(`down/damage/shield_loss/hp_loss/hp_after/shield_broken`)를 돌려준다(기존 호출부는 반환값 무시 — 호환). `bonus_damage` 는 기본 공격 판정이 아니어서 `on_attack_hit` 을 내지 않고 마력 표식도 소모하지 않는다.
- **보호막 상한**: PR8 단위(소질 보유) 보호막 합산 상한 = `CoreRules.shield_cap(max_hp)` = `floor(max_hp × 20 / 100)` (`rules.grant_shield(u, amount, duration, tick, cap)` — 교체 시 `min(amount, cap)`, 잔량 이상일 때만 교체). 탱커 시작 보호막·`tough_body`·스킬(방패 돌진)·성향 반응 보호막 모두 같은 상한을 쓰고, `on_shield_gained` 는 **실제 증가분(delta) > 0 일 때만** 발동한다(이미 상한이면 이벤트 없음). UI 는 `shield`/`shield_kept` 이벤트의 `payload.gained` 가 양수일 때만 `막 +N` 팝업.
- **무기별 숙련**: `run.roster[i].mastery = {sword,bow,staff,shield}`. `RunRules.grant_mastery(run)` — `finish_battle` 이 `WIN` 일 때만 호출, **출전(배치된) 캐릭터**의 장착 무기 `mastery[weapon_id] += 1`(`pr8.mastery_per_win`). 패배·시간초과·탈출 때는 증가 없음(함수 미호출). 무기별 독립, 교체·맞바꾸기·전리품 교체에도 기록은 캐릭터에 남는다. `finish_battle` 반환에 `mastery_gained` 배열 추가(정산 반환에도 포함). `validate_run`: `mastery.<w>` 0 이상 정수.
- **타깃팅(PR8 단위)**: `Runner.select_targets_pr8(attacker_row, mode, units)` — FRONT/BACK 우선 줄에 살아있는 적이 없으면 다른 줄, 같은 우선순위는 슬롯 index 순. `select_targets`(legacy)는 그대로 둔다. 적 타깃팅은 기존 규칙 그대로.
- **겹침 완화(`phase2_run_board.gd` · `unit_view.gd`, 밀집 열)**: 같은 열에 3명 이상(`CROWD_MIN_UNITS`)이면 그 열만 — ① 줄별 가로 엇갈림 `CROWD_F_DX [-32, 20, -32]` / `CROWD_B_DX [32, -20, 32]`(발바닥 y 불변) ② 스프라이트 표시 배율 `CROWD_ZOOM` 0.86(발바닥 기준, `UnitView.set_sprite_zoom` — `sprite_display_rect()` 기준 사각형은 그대로) ③ 가운데 줄(2줄) 이름·HP 바 오른쪽 정렬(`UnitView.set_label_align("right")`). `_ally_pos`(기준 좌표) · 2명 이하 열 레이아웃은 불변. 간선 마커 `_edge_point`·경고 pill 은 화면 타일의 실제 홈 좌표(`_slot_tile_pos`, 세로 간선은 왼쪽 타일 기준 `min(px) + EDGE_V_X`)를 따른다. 준비·전투 모두 적용, Y-Sort(`ground_y`) 유지.
- **스프라이트**: `UnitView.ROLE_SPRITES`(warrior→`warrior.png` · tanker→`healer.png` 임시 · mage→`mage.png` · archer→`ranger.png`) · `ROLE_BADGE_COLORS` · `role_sprite_path_for`. PR8 단위는 `_ally_sprite_path` 가 역할 도트, legacy 단위는 종전대로 종족 도트 → 직업 도트. 타일 이름 `"{역할} {소질}"`, 배지 글자는 역할/무기 label 첫 글자(전·탱·마·궁 / 검·방·지·활).
- **UI 문구(모두 `ui_text`)**: 후보 카드 — `소질 · 역할` / `성향 …` / `무기 …` / `[무기 …] [장신구 없음]` / `기량 0 · 등급 0`. 준비 보유자 카드 `pr8_roster_line` = `"{t} · {r}\n{s} · {p} · {w} {m}승"`, 선택 상세 `pr8_role_line`+`pr8_talent_line` · 소질 설명 · 성향·슬롯 · `[무기 …] [장신구 없음]` · 무기 스킬 줄 · `{w} 숙련 {m}승 · 경험 n · 등급 g` · 최대 HP·공격% · 기본·스킬 수치(9줄 이내). 전투 연출: `talent_trigger` → `소질 발동!` · `mark_applied` → `마력 표식!` · `mark_consumed` → `마력 표식 폭발!` 팝업.
- **명시적 테스트 갱신(PR8 규칙 변경으로 기대값을 바꾼 곳)**: `rules_revision` 리터럴 7종 → `pr8a_proposal_01`. pr3 — 풀 384→96·튜플, `_cand_ok`/후보 커버리지(소질·역할), 흡수 확정 → 교체 확정과 `PR8_DISABLED` 거부, `loot_preview(absorb)` = disabled, 욕심쟁이 낼름은 교체에서 검증, 영입 단위 대조는 `talent_id`. pr4a — 풀 96·E1 96/96 승리, `_reward_random/_reward_smart` 교체 사용, 잭팟 후보 조건, 흡수 버튼 null. pr4b — 전리품 행 흡수 칸 없음, 드래프트/여관 후보 카드 스프라이트를 역할 도트로, 솔로 잭팟(소시오패스+변칙 무기)은 PR8 후보에 성립하지 않음(legacy 전용). pr5 — `_reward_step` 교체, 드래프트·여관 카드 역할 도트/배지, E1 96/96. pr6 — 장비 강화는 `PR8_DISABLED`·UI 숨김으로 검사 전면 교체(데이터·`forge_used` 검증·저장 호환은 보존 검사). pr7 — HP 바 레이아웃 검사가 밀집 열 가운데 줄 오른쪽 정렬 허용. pr1/pr2 — `rules_revision` 리터럴만. 신규 `tests/test_pr8a.gd` 261 checks.
- **알려진 한계(PR8-a)**: 장신구 콘텐츠·팝업 없음(빈 칸) · `apply_absorb`·`forge_*` 는 호출 불가(데이터만 보존) · 솔로 잭팟은 legacy 단위 전용 · 탱커·궁수 도트는 기존 직업 도트 임시 사용(탱커 `healer.png`) · `select_targets_pr8` 은 PR8 단위에만 적용(적·legacy 단위는 기존 규칙).
- **테스트**: `godot --headless --path . --script res://tests/test_pr8a.gd` → `PASS: 261 checks, 0 failed`. 전체 11종 = 858 / 364 / 764 / 396 / 531 / 169 / 502 / 310 / 224 / 90 / 261 → 합계 **4,469 checks, 0 failed · SCRIPT ERROR 0**.

## 16. Phase 2 PR8-b — 연쇄 장신구 6종 · 1차 전직 3종 · 보스 후 [정산하고 끝]/[한 층 더] · 클릭 고정 정보 카드 · 전투 화면 대청소 · 외부 재미 검증 모드

위 규칙(§15 PR8-a 포함)은 그대로다. 1막 클래식·`phase1_*`·동결 파일 무수정. 최우선 UX 원칙(주경님 직접 지시): **"전투 화면은 무조건 깔끔하고 심플하게 만들어야 해."**

- **데이터(`data/phase2_data.json`, `rules_revision` = `pr8b_chain_classes_01`)**: `pr8.accessories` 6종(순서 고정: `life_amulet` 생명의 부적 · `engrave_crystal` 각인의 수정 · `resonance_ring` 공명의 반지 · `rupture_stone` 파열석 · `revenge_emblem` 복수의 문장 · `vampire_ring` 흡혈의 반지; `trigger` on_heal/on_shield_gained/on_mark_applied/on_shield_broken/on_damage_taken/on_kill; `effect` heal_shield/shield_mark/mark_bonus_damage/break_bonus_damage/taken_bonus_damage/kill_heal; `pct` 15/0/50/50/50/15; `popup_key`·`desc_key`). `pr8.first_classes` 3종 — `spellblade` 마검사(마력 감응 + 검 2승 → `basic_apply_mark`) · `guardian_mage` 수호술사(마력 감응 + 방패 2승 → `shield_break_apply_mark`) · `paladin` 성기사(생명 감응 + 검 2승 → `heal_lowest_ally`). `pr8.extra_floor` = {hp_pct_add 25, atk_pct_add 10, gold_per_floor 9, accessory_drop 1}. `pr8.verify` = {seed 20261221, encounter_id frost_03, slots F1 a_0001·F2 a_0002·F3 a_0003·B1 a_0004, party 4명(생명 감응 활·마력 감응 검·강인한 체질 방패·전투 감각 지팡이, 침착함)}. `rng.accessory_salt`. `ui_text` 신규 ~50키(`pr8_acc_*_popup/desc`·`pr8_class_*`·`pr8_card_*`·`pr8_verify_*`·`pr8_boss_*`·`pr8_roster_chip`·`pr8_detail_talent`·`pr8_swap_*`·`pr8_gain_extra`·`pr8_progress_extra`·`pr8_run_battling`). `run_prep_hint` 을 대청소 문구로 교체. 검증기: `PR8_ACCESSORY_*`·`PR8_FIRST_CLASS_*`·`PR8_EXTRA_FLOOR_KEYS` 계약(`_validate_pr8`) — 6종/3종 개수·순서·트리거/효과·pct 범위·참조(소질·무기·ui 키)·verify 파티·슬롯.
- **연쇄 장신구 6종(`phase2_combat_runner.gd`)**: 기존 공통 이벤트 버스의 청취자(`kind: "accessory"`, 데이터 `trigger` 훅 하나만 청취, 아군 슬롯순·소질→전직→장신구 순 등록). `acc_used` 로 **전투당 1회**, 살아 있는 장착자만, 아군 범위=자신 포함, **실제 효과(보호막 증가·새 표식·추가 피해>0·회복>0)가 날 때만** `accessory_trigger` 이벤트(payload `accessory_id·popup_key·effect`)로 소모+팝업. 효과: 부적 = 아군 HP 회복(`on_heal` healed>0) → 그 아군에게 `fdiv(max_hp×15,100)` 보호막(상한 20%·`_shield_would_gain` 불발 시 소모 안 함) → `on_shield_gained` 로 고리 연결 · 수정 = 아군 보호막 획득 → `select_targets_pr8(0,"FRONT",enemies)[0]` 전열 우선 적에게 `_apply_mark(..., "accessory:<id>")`(이미 표식이면 불발) · 반지 = `on_mark_applied`(아군 표식을 적에게 새로 부여) → 그 적에게 `fdiv(장착자 기본 공격 피해량 ×50,100)` 추가 피해(`_apply_hit(..., "bonus_damage", {"source": "accessory:<id>"})` — 기본 공격 미판정·표식 미소모·`hit_streak` 미증가) · 파열석 = 아군 보호막 파괴(`on_shield_broken`, 공격자=적일 때만) → 파괴한 적에게 50% 추가 피해 · 복수의 문장 = 자신이 HP 피해(`on_damage_taken` actor=자신, hp_loss>0, 쓰러지면 불발) → 공격자 적에게 50% 추가 피해 · 흡혈의 반지 = 자신이 적 처치(`on_kill`) → `fdiv(max_hp×15,100)` 회복(최대 HP 까지, healed>0 만, `heal` outcome accessory + `on_heal` cause accessory). 추가 피해 공용 계산 `_basic_damage_against`(rules.hit_damage 기본공격 기준) · `_bonus_damage_amount`. `_apply_hit` 은 `extra.source` 를 damage 이벤트 `payload.source` 에도 남긴다.
- **1차 전직 3종(`phase2_run.gd`·`phase2_combat_runner.gd`·`phase2_synergy.gd`)**: 유닛에 `unlocked_classes: []`(선택). `check_class_unlocks(run)` 이 `finish_battle` WIN 정산 때 출전(배치) 대원만 판정 — 소질별 후보 중 무기 숙련 ≥ req 이고 미해금이면 추가, 반환 `class_unlocked [{entity_id,class_id,label,popup_key,desc_key,weapon_id}]`(최초 1회만·데이터 순서). 활성 전직 = `active_first_class_id(unlocked, weapon_id)` — **해당 무기 장착 중에만**(재장착 시 복구, 숙련 기록은 무기별 독립·유지). 러너 `active_first_class(u)` → ally `first_class`(비면 청취자 미등록 = 비활성). 마검사 = `on_attack_hit` 기본 공격(is_basic)마다 대상에게 표식 `class:spellblade` · 수호술사 = `on_shield_broken`(자신·공격자 적) → 공격자에게 표식 `class:guardian_mage` · 성기사 = `_talent_self_heal` 대상이 `select_low_hp_ratio(allies)`(자신 포함, `first_class` payload)로 바뀜. 표시 직업명 `class_display_of(u)`(활성 전직명 우선) · 조건 힌트 `class_hint_lines(u)`/`class_hints_of(u)` — 미해금은 `{소질} · {무기} 숙련 {n}/{req}` 만(결과 이름 절대 미노출), 해금 뒤 `✓ {전직} 전직 — {설명}`. `validate_run`/`Runner.setup`: 알 수 없거나 소질과 맞지 않는 해금 전직 → `DATA_BAD_ENUM`.
- **보스 후 [정산하고 끝] vs [한 층 더](`phase2_run.gd`·`phase2_preview.gd`)**: `phases` 에 `BOSS_CHOICE` 추가. 최종 보스 첫 격파 = `cleared_count=8`·`boss_cleared=true`·`extra_floor=0`·`reward_step NONE`·`pending_loot null`·보상 100% 확정(아직 프로필 미지급) → `next: "BOSS_CHOICE"`(반환에 `boss_first·extra_floor·accessory_drops·confirmed·next_floor_line`). `choose_settle(profile, run)` → `settle(...,"WIN")` → 30(6+3×8)+`gold_per_floor×extra_floor` → SETTLE/END·멱등. `choose_deeper(run)` → PREPARE 복귀, `floor_level(run)` = `extra_floor+1`(검증 런은 `verify_floor`). `begin_battle` → `meta.floor_level` → Runner `_build_enemy`: HP `fdiv(hp×(100+25×lv),100)`, `floor_dmg_pct = 10×lv` → `enemy_hit_damage(raw,n,region,incoming,floor_dmg_pct)` = `fdiv(raw×scale×region×incoming×(100+floor),100000000)`(기존 0 이면 동일). 추가층 승리: `extra_floor += 1`, `cleared_count` 는 8 유지, 랜덤 장신구 `accessory_drop`개 드랍(`loot` 스트림·같은 씨앗 같은 드랍·가방 `run.accessories` 추가), 다시 BOSS_CHOICE. 추가층 패배/시간초과: `extra_failed=true`, `run.outcome="WIN"`, 확정 보상 `boss_settlement_amount` 100% 지급·`settle` 멱등(재정산·choose_settle·finish_battle 모두 중복 없음). `boss_cleared` 런은 `abandon` 도 확정 보상 유지(몰수 없음). `preview.threat(enc, n, floor_level=0)` 도 같은 배율(`hp_mult_pct·dmg_mult_pct·floor_level`). `validate_run`: `accessories` 배열·`boss_cleared`·`extra_floor`·`extra_failed`·`verify`·`verify_floor`·유닛 `accessory_id`·`unlocked_classes`.
- **시작 장신구·장착(`phase2_run.gd`)**: `start_run` 이 `accessory_salt` 전용 RNG 로 랜덤 장신구 1개를 `run.accessories`(공용 가방)에 지급(스트림 미소비·같은 씨앗 같은 장신구). `equip_accessory(run, eid, acc_id)` — PREPARE 전용(`RUN_BAD_STATE`), 가방에 있는 것만(`DATA_MISSING_REF`), 한 개는 한 명만, 빈 문자열 해제, 이미 같은 것 `kind: none`. 추가층 드랍도 같은 가방에 쌓인다.
- **검증 모드(`phase2_run.gd`)**: `start_verify_run()` = 고정 씨앗 20261221·전투 frost_03·파티 4인·슬롯·장신구 6종 전부 가방·숙련 0·해금 전직 없음·`verify: true`·`run_id verify_1`·프로필 불변. `set_weapon_verify(run, eid, w)` — 검증 모드 전용 직접 무기 교체(역할 동기화, 일반 런 `PR8_DISABLED`). `cancel_battle(run)` → PREPARE. 같은 장비 → 완전히 같은 전투(결과·틱·로그 해시), 장비 교체로 역전 가능(기본 무기 [활·검·방패·지팡이] + 장신구 없음 = 패배 → a_0004 방패 + 부적·수정·반지 장착 = 승리).
- **UI 대청소(`unit_view.gd`·`phase2_run_board.gd`)**: Phase 2 타일 `set_p2_look(true)` → `_clean_look=true`. 평소(준비·전투) = 스프라이트+발밑 그림자+**얇은 HP 바**(`P2_HP_BAR_POS (8,186)` · `P2_HP_BAR_H 8` · 폭 106)만. 이름표·직업/무기 배지·`선택됨` 글자(금 테두리만)·HP 숫자·상태 문구(hidden)·보호막은 값이 있을 때만 작게 `막 N`(`P2_CLEAN_SHIELD_POS (114,170)` · 11px · `P2_CLEAN_SHIELD_FONT`). `UnitView.class_badge_value()/weapon_badge_value()/name_text()`(값 유지)·`is_clean_look()`. 보드: `_draw_edges`/`_draw_warnings` 는 노드 비움, `_draw_badges` 는 준비 화면 하단 `_badge_box` 전용(전투 숨김), `_apply_bubble` 은 항상 지움(`bubble_labels` 비움). `CLEAN_FIELD` 상수.
- **준비 화면 고정 정보 카드**: 좌측 상단 컴팩트 대원 칩 `roster_buttons[eid]`(`pr8_roster_chip` = `{슬롯} · {소질}`, `ROSTER_CHIP_*` 196×34 · 3열 · 11px). 칩/타일 클릭 → 상단 오른쪽 `card_panel`(`CARD_POS (640,82)` `CARD_SIZE (628,200)` — 필드 y294 위, 유닛과 비겹침, 말풍선 금지) + `card_title` = `pr8_card_title` `{슬롯} · {직업} · {소질}` + `_info`(11px·`line_spacing -15`·최대 6줄): `소질 X — 설명` / `직업 X · 성향 Y · [무기 W] [장신구 A]` / (장착 시) 장신구 규칙 1줄 / `{무기} 숙련 n승 · 경험 · 등급 · 최대 HP·공격%·기본·스킬` / `전직 조건 — {힌트(이름 숨김)}` 또는 `✓ {전직} 전직 — {효과}`(다 해금 시) / 전직 없는 소질은 `전직 조건 — 전직 조건 없음`. 선택 전에는 `pr8_card_hint` 한 줄만. 카드 버튼(y240·높이 38·`_compact_button`): 일반 `swap_button`(`pr8_swap_btn`/`pr8_swap_pick`, 맞바꾸기 그대로) + `acc_button`(`pr8_acc_btn` 장신구 바꾸기 → `acc_pick_buttons` 없음+가방/현재 장착 총 n개 균등 폭 → `pick_accessory(id)` → `rr.equip_accessory`·`pr8_acc_done`), 검증 모드 `swap_button`=`pr8_weapon_pick`(무기 바꾸기 → `weapon_pick_buttons` 4종 → `pick_weapon(w)` `rr.set_weapon_verify`·`pr8_weapon_done`). `_compact_button` = `_button` + 위아래 content_margin 0(눌림 top 1) — 한글 폰트 줄 높이 ×3 때문에 작은 버튼 크기 유지(테마 계약 유지). `party_cap_label` 은 상단 바(x936)로 이동(준비 전용), `_threat` 는 준비 전용, 전투 시작 시 칩·카드·버튼·`_threat`·`_badge_box` 정리.
- **전투 팝업**: `_consume` — `accessory_trigger` → `ui[popup_key]` 1줄(`회복이 방벽으로!`·`방벽의 마력 각인!`·`마력 공명!`·`방벽 파열!`·`복수의 반격!`·`생명 흡수!`) 금색 21px 외곽선 팝업(3줄 레인 엇갈림·장착자 펀치·추가 피해 고리는 `_chain_light`). `_float` 에 어두운 외곽선 4px 추가. 전투 배너 `pr8_run_battling`(`전투 중`).
- **보스 선택 화면·전직 팝업·검증 모드 UI**: 결과 버튼 — 보스 승리 `pr8_boss_confirm_btn`(`보상 확정`), 검증 모드 `pr8_verify_retry`(`다시 도전`). `apply_result` → `finish_battle` next 가 `BOSS_CHOICE` 면 `show_boss_choice(f)`(제목 `보스를 물리쳤어요!`·힌트·`확정 보상: 서리 조각 N`·누적 줄·`장신구 획득: …`·다음 층 `한 층 더: 보스 HP +{h}% · 공격력 +{a}% · 보상 서리 조각 +{g} · 장신구 1개`·버튼 `boss_settle_button`=`정산하고 끝` → `choose_boss_settle()`·`boss_deeper_button`=`한 층 더` → `choose_boss_deeper()`), 해금이 있으면 `_show_class_popup`(금테 패널 2.8초·`class_popup_labels` `마검사 전직!`+설명). `show_settle` 는 보스 런이면 `boss_settlement_amount` + `pr8_gain_extra`(` + 한 층 더 보상 9`), 추가층 패배 시 `pr8_boss_lost_line`(`한 층 더 도전은 여기까지 — 확정된 보상은 그대로 받아요.`), 보스 런은 결과 `반영 WIN 유지`. 타이틀 `verify_button`(`검증 모드`·`VerifyButton`) → `start_verify()`(원래 런 백업·`_save()` 검증 런은 저장 안 함), 상단 `verify_exit_button`(`타이틀로`·검증 중에만) → `exit_verify()` 원래 런 로비 복귀. 진행 라벨: 검증 `pr8_verify_progress` · 보스 후 `pr8_progress_extra`(`{지역} · 보스 +{n}층`) · 배너 `pr8_verify_banner`. `continue_run` 이 `BOSS_CHOICE` 도 이어 간다.
- **명시적 테스트 갱신(PR8-b 로 기대값을 바꾼 곳)**: `rules_revision` 리터럴 8파일 → `pr8b_chain_classes_01`. pr3 — E8 WIN → `BOSS_CHOICE` 후 `choose_settle`, drive 에 `BOSS_CHOICE→choose_settle`, phase 전이 기대값. pr4a — `_sim` 이 `BOSS_CHOICE` 를 `choose_settle` 로 종료. pr5 — E8 `정산 보기`→`보상 확정`+`BOSS_CHOICE`+`정산하고 끝`, 배지 검사는 `class_badge_value()`+숨김. pr6 — 선택 `선택됨` 글자 숨김·전투 이름/숫자/배지/화살표/경고 pill 없음(대청소)·타일 UI 레이아웃 얇은 HP 바만·E8 보스 선택. pr7 — HP 바 상수(8px·y186·밑 194·앞줄 628)·마커 0개·얇은 바 레이아웃(숫자 라벨 숨김·보호막 `막 N`). test_pr8a — 장신구 6종·최종 승리 `BOSS_CHOICE`·칩/카드·대원 칩 `배치 · 소질`·배지 값·전직 없는 시작 상세. 신규 `tests/test_pr8b.gd` 276 checks(3단 연쇄 `생명 감응 → 생명의 부적 → 각인의 수정 → 공명의 반지` 자동 검증·전직 3종·보스 선택/한 층 더·중복 지급 방지·검증 모드·대청소 UI·팝업·보스 선택 화면 포함).
- **알려진 한계(PR8-b)**: 추가층 적은 기존 최종 보스(ash_04 두 적)의 HP·공격력 배율만 강화(새 적·패턴 없음) · 2차 전직·아트 교체 없음 · 검증 모드 1개 전투 고정(frost_03) · 장신구 규칙 수치(15/50%)는 데이터 조정 가능한 초기값 · 한글 폴백 폰트 줄 높이가 글자 크기의 3배라 헤드리스 레이아웃은 `want_size`/선언 오프셋 기준(작은 버튼은 `_compact_button`).
- **테스트**: `godot --headless --path . --script res://tests/test_pr8b.gd` → `PASS: 276 checks, 0 failed`. 전체 12종 = 858 / 364 / 764 / 396 / 583 / 169 / 502 / 313 / 224 / 90 / 268 / 276 → 합계 **4,807 checks, 0 failed · SCRIPT ERROR 0**.

## 17. Phase 2 PR8-c — 시작 화면 단순화: 로비/노드 우회 · 시작 캐릭터 3장 중 1명 · 랜덤 이름 · 최소 카드 · 검증 모드 재도전

위 규칙(§15 PR8-a·§16 PR8-b 포함)은 그대로다. 1막 클래식·`phase1_*`·동결 파일 무수정. 아트 교체·전투 엔진 수정·신규 성향/전직/스탯 편차 없음.

- **로비/노드 우회(삭제 금지)**: `show_lobby()`·노드 구매·`buy_buttons`·`node_buttons` 코드는 그대로 보존. 타이틀 `게임 시작`(`start_game()`) → 진행 중 원정이 있으면 `continue_run()`, 없으면 `start_new_run()` → 바로 `DRAFT`(시작 후보 3장). 정산 뒤 버튼은 `타이틀로`(→`show_title()`), 검증 모드 `타이틀로`(`exit_verify()`)도 `show_title()`. 함수명 `back_to_lobby`/`lobby_button` 은 테스트 호환용으로 유지.
- **단순 시작(`phase2_run.gd`)**: `start_run(profile, seed, mode_id=\"demo\", simple_start=false)` — UI 는 `simple_start=true`. `run.simple_start=true` → `pending_candidates` 는 기본 3장(`constants.default_candidates`) · `start_pick_count(run)==1`(해금 무관) · `choose_start` 1번으로 PREPARE. 기존 `start_run(..., simple_start=false)` 의 unlock_start4=4장·unlock_party5=2명 동작은 그대로 보존. `run.starter_accessory` 에 시작 장신구 id 기록. `validate_run`: `simple_start`(bool)·`name_state`(int)·`starter_accessory`(id)·유닛 `name`(문자열 ≤16자, 선택).
- **랜덤 이름**: `rng.name_salt` 전용 난수(`run.name_state`, 3스트림과 별개·`rng_counts` 미소비)로 `pr8.name_pool`(32개 짧은 이름)에서 뽑는다. `assign_names(run, units)` — 파티+현재 후보(+같은 묶음) 안 중복 금지(used 집합, 최대 풀 크기 재시도 후 미사용 스캔), 소질·성향·무기·능력치와 무관(튜플 순서를 바꿔도 같은 이름 순서), 같은 씨앗 → 같은 이름. 후보→`choose_start` 대원→영입 후보·리롤까지 이름 유지·중복 0. 후보 유닛 필드는 표준만(기본 능력치 편차 없음). 기본 능력치 랜덤화는 보류.
- **후보 카드 최소 정보(`phase2_run_board.gd`)**: PR8 후보 카드 = 임시 도트 · 랜덤 `이름`(28pt `CandName`) · `소질 X`(`TalentLabel`) · `성향 Y`(`PersLabel`)만. 직업·무기·기량·등급·슬롯·배지(`ClassBadge`/`WeaponBadge`) 없음. 소질·성향 줄 위에 투명 호버 영역(`cand_tips[cid]={talent,personality}`, 클릭해도 선택) → `mouse_entered` 시 하단 `draft_tip_panel` 에 1줄 설명(`pr8_talent_*` / `pr8_pers_tip_*`), `mouse_exited` 시 숨김. 단순 시작 후보 제목 `pr8_draft_title`(`함께 떠날 동료를 골라요`), 기존 `선택 확정` 버튼 유지. 시작 무기 고르기(`unlock_starter`) UI는 단순 시작에서 숨김 — 후보의 랜덤 무기를 그대로 들고 나온다.
- **준비 화면 안내 문구 3줄**: ① 초기 장신구가 가방에 남아 있고 `cleared_count==0` 인 일반 런의 준비 화면 좌측 상단(대원 칩 아래) `GuideLabel` = `pr8_guide_accessory`(`장신구 1개 획득! 원하는 동료에게 장착하세요.`) — 검증 모드·장착 완료·둘째 전투부터 숨김. ② 첫 전투(E1) 승리 결과 화면 배너 = `pr8_guide_swap`(`무기를 맞바꾸면 다른 전직을 발견할 수 있습니다.`) — 둘째 전투 결과부터는 `run_result_hint`. ③ 전직 힌트는 기존 `pr8_class_hint`(`{소질} · {무기} 숙련 {n}/{req}`, 미발견 전직명 숨김) 준비 정보 카드 유지. 준비 대원 칩·정보 카드 제목에는 이름 포함(`pr8_roster_chip_name` `{슬롯} · {이름}` / `pr8_card_title_name` `{슬롯} · {이름} · {직업} · {소질}`, 이름 없는 구형 유닛은 기존 문구).
- **검증 모드 재도전 확인**: 같은 파티 4인·같은 적 `frost_03`·같은 씨앗 20261221(전투 씨앗 파생 동일)로, 무기 직접 교체(`무기 바꾸기`)·장신구 장착 뒤에도 적 구성·HP·파티 슬롯이 그대로이고 `다시 도전`(결과 버튼 → `apply_result` → `cancel_battle` → PREPARE)을 반복할 수 있음. 기본 장비 첫 도전은 불리한 결과(당시 TIMEOUT != WIN), 바꾼 조합은 같은 적에게 WIN. 검증 모드는 저장본을 건드리지 않음.
- **명시적 테스트 갱신(PR8-c)**: pr3 — 후보 카드 기대값을 최소 정보(이름·소질·성향만)로, 정산 뒤 `타이틀로`→TITLE. pr4a — UI 드래프트 2명 테스트를 단순 시작(해금과 무관하게 3장 중 1명·정원 5명 유지)으로 교체. pr5 — 타이틀 `게임 시작`→DRAFT, 숨긴 로비 코드 보존 검사, 진행 중 원정 이어가기, 정산 뒤 TITLE, 드래프트 카드 배지 없음·이름/소질/성향 검사. pr6·pr7·test_pr8a — 타이틀 → DRAFT 흐름. test_pr8b — 검증 모드 나가기 TITLE. 신규 `tests/test_pr8c.gd` 110 checks.
- **테스트**: `godot --headless --path . --script res://tests/test_pr8c.gd` → `PASS: 110 checks, 0 failed`. 전체 13종 = 858 / 364 / 764 / 396 / 595 / 167 / 502 / 308 / 224 / 90 / 268 / 276 / 110 → 합계 **4,922 checks, 0 failed · SCRIPT ERROR 0**.


## 18. Phase 2 PR9-a — 2라운드 교대 결전 · PVFX CC0 전투 연출 · 클릭 정보/화살표 · 1R 자리 맞바꾸기 1회(ON/OFF)

위 규칙(§15 PR8-a·§16 PR8-b·§17 PR8-c 포함)은 그대로다. 1막 클래식·`phase1_*`·동결 파일 무수정. `rules_revision` 유지(저장 런 호환). 신규 캐릭터·전직·무기·용량(Capacity)·사기/항복 도박·과반수 보너스·`3-3-3-1` 확장·전체 아트 교체 없음. **임의 AI 이미지 생성 없음** — 이펙트는 `pvfx.deimos.studio` 공식 CC0 Godot 4 스프라이트시트 7종(`assets/pvfx/<name>/`, `assets/pvfx/CREDITS.md`에 출처·individual 해시·프레임 기록).

- **2라운드 교대 엔진(`phase2_combat_runner.gd`)**: 소질 보유(PR8 단위) 파티에서만 `_pr9` ON(PR1~7 legacy 유닛은 기존 틱 엔진 그대로). `pr9.round_ticks=60`, 페이즈 오프셋 `protect 2 · bow_preempt 8 · melee_exchange 15 · staff_charge 22 · round1_end 29 · staff_burst 33 · resolve 39 · bow_follow 46 · melee_reattack 52 · judge 58`(모두 20의 배수가 아니어 적 특수·환경 틱과 불충돌). 1R: 방패 후열 보호(20%, 방패 수 무관 중첩 없음, 양 라운드 시작 재확인) → 활 선제 사격(후열) → 검·방패 근접 교환(아군·적 전원 동시) → 지팡이 충전(`mana_charge`, 공격 없음) → 1R 종료(자리 교체 1회). 2R: 지팡이 충전 폭발(`staff_charge_mult_pct=300` — 일반 공격 2회 상당(200%) 이상에서 밸런스 튜닝, 스킬 준비 시 스킬(225%)도 함께) → 피격·회복·보호막·연쇄 처리(`resolve`, 폭발 성향 연쇄 지연분) → 활 후속 → 검·방패 재공격 → 승패 판정. 양측 생존 시 사이클 반복·`max_ticks` TIMEOUT 유지. 같은 페이즈 양측 공격은 현재 상태 스냅샷으로 피해를 먼저 계산해 함께 반영(아군 선공으로 적 공격 취소 불가·쓰러져도 이미 계산된 공격 들어감, `_sim_depth` 중 종료 판정 보류). 적은 자기 `basic_ticks` 주기일 때만 교환 페이즈에 기본 공격(초기 `next_basic=0`). 스킬이 준비되면 같은 무기 행동에 기본 공격이 함께 나간다(기존 틱 엔진처럼 스킬이 기본 공격을 막지 않음 — 밸런스 기준선 유지). 숙련도·장신구 1회 제한·기본 적중 누적은 라운드 전환에 초기화하지 않음.
- **소질 4종 연결(`pr9.talent_links`)**: 전투 감각 — 2R 후속·재공격(followup) 추가타에 `followup_bonus_add_pct` 25%p 더해 75%. 마력 감응 — 1R 선제 행동(활 8·검·방패 15·지팡이 22틱)에서 주 대상에 선제 마력 표식(`r1_mark`), 충전 폭발이 표식을 소모해 +25%(기본 폭발 `_cast_basic(burst)`도 payload `burst`로 소모). 강인한 체질 — 최초 HP 피해 시 보호막 20%(기존) + 그 공격자에게 보호막 반격(`tough_body.counter_pct` 50%, cause `counter`). 생명 감응 — 공격 사이 회복(2타마다 15%, 기존과 동일·2타는 2R 후속/재공격).
- **1R 자리 맞바꾸기 1회(기본 ON)**: `runner.awaiting_swap` 이면 `step_tick()` 이 false(틱 정지). `choose_swap_keep()`(기본 강조 `[그대로 진행]`), `choose_swap_positions(a,b)`(생존 아군 2명 슬롯·index·col·row·row_kind 교환 → allies 재정렬 → `terms` 줄 보정·`syn.apply_dynamic` 재계산 → 보호 재적용; 무기·체력·장신구 그대로; 전투당 1회·반복 사이클에 다시 묻지 않음; 런 `slots`(다음 전투 배치)는 미변경), `set_swap_enabled(v)`(대기 중 OFF면 keep로 닫힘). 옵션 `run.swap_once`(기본 true)·`meta_args` 는 `{meta_hp, meta_atk}` 그대로(별도로 `begin_battle` 이 `swap_once` 전달). 상단 바 토글 버튼 `1R 자리교체 ON/OFF`(전투·준비·검증 모드). `run_to_end()` 는 awaiting 이면 자동 keep(헤드리스·검증 모드 흐름 무정지).
- **PVFX Foundry CC0 연출**: `assets/pvfx/{hit-spark,crit-hit,counter-hit-burst,magic-circle,arcane-burst,healing-circle,aegis-ward}/` — damage 일반 `hit-spark`, 강타/스킬 `crit-hit`, 폭발 `arcane-burst`, 반격 `counter-hit-burst`, 보호막/후열 보호 `aegis-ward`, 회복 `healing-circle`, 충전 `magic-circle`. 히트 프레임 = 이펙트 프레임 동기(같은 `_consume` 안에서 `play_hit`·PVFX·흔들림·팝업). 피격: 1프레임 화이트 실루엣(셰이더 없이 `self_modulate` 포화, 0.045초) → 붉은 틴트 → 복귀 + 피격 방향 약한 넉백(일반 5px·강타 9px·폭발 14px; 인자 없는 `play_hit()` 는 기존 ±5px 타임라인 유지). 강한 흔들림 `STRONG_SHAKE_PX=9`(PR9 치명타·스킬·폭발·반격만; `HEAVY_SHAKE_PX=6` 유지). 적 붉은 외곽선(`UnitView._outline`: 같은 도트를 붉게 살짝 크게 뒤에 깔기). 1R 충전 표시(`set_charged`, 머리 위 보라 다이아). 팝업은 타일별 4레인(`_float_at`, 최대 동시 4줄). 이펙트 노드 상한(`FX_HARD_CAP 64`) 유지.
- **클릭 정보 + 예상 대상 화살표**: 평소 전투 화면은 스프라이트+그림자+얇은 HP 바만(대청소 유지). 전투 중 캐릭터 클릭(`inspect_unit`, 다시 누르면 해제) 시에만 정보 카드(공격 타이밍 · 대상 우선 순위 · 보호 효과 + 충전 상태)와 `_line_layer` 금색 화살표(`InspectArrow`: Line2D×2 + 촉 + 점, meta `from_id`/`to_id`) 표시. 활=후열 우선, 나머지=전열 우선. 상성표 없음. 조회는 코어 `pr9_info`/`expected_target_ids`.
- **명시적 테스트 갱신**: test_pr8a — 2회째 적중 52틱(2R 재공격)·전투 감각 75%·마력 감응 선제 표식 22틱·강인한 체질 반격 추가·생명 감응 46틱·데이터 주도 105%·잿불 숲 UI 루프에서 swap keep. test_pr8b — `step_auto` 로 awaiting 시 keep · 마검사 활 비활성은 class:spellblade 표식 기준 · 검증/팝업 UI 루프 keep. test_pr8c — 전투 루프 keep. 신규 `tests/test_pr9a.gd` 161 checks(데이터 계약·검증기 음성 12종·페이즈 순서/틱·동시 처리·방패 보호 중첩 불가·충전→폭발·소질 4종·자리 교체 ON/OFF/실행·런 옵션·UI 클릭 카드/화살표·PVFX·팝업 레인·토글).
- **후속(PR #23)**: `_show_swap_prompt()` 가 열릴 때 클릭 정보 카드·예상 대상 화살표를 닫아 패널과 겹치지 않게 함 — test_pr9a 161 checks 로 늘고 전체 14종 합계 **5,116 checks, 0 failed** (858 / 364 / 764 / 396 / 627 / 167 / 502 / 308 / 224 / 90 / 269 / 276 / 110 / 161).
