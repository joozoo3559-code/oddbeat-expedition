# 《오프클래스 (Off-Class)》 Phase 2 코어 규칙·수치 명세서 (구현 계약)

- 문서 ID: `PHASE2-CORE-RULES-SPEC` / v0.9 / 2026-12-19 (원본: 제이 하이추론 `GPT-6.2 Sol · 높음` 작성본 `PHASE2-CORE-RULES-SPEC.md`에서 구현에 필요한 §0~§7, §9를 옮김. §8 냉정 점검과 부록은 생략)
- **용어 확정: 분류 축은 `종족 · 성향 · 직업`(+장비)이며, 표기 용어는 `성향`으로 통일한다.** Phase 1의 옛 성향 6종은 전면 교체되어 Phase 2 문서·데이터에는 등장하지 않는다.
- **확정 성향 한국어 이름 (10종 · 5쌍)** — ID는 고정, 미확정 4종은 가칭이며 추후 이름만 교체한다.

| 쌍 | A: ID / 표시 이름 | B: ID / 표시 이름 | 비고 |
|---|---|---|---|
| pair_01 | `sociopath` / **소시오패스** | `empath` / **인싸** | 확정 (긍정왕 통합) |
| pair_02 | `coward` / **겁쟁이** | `fearless` / 겁 없는 자 | 겁쟁이 확정 · 겁 없는 자 가칭 |
| pair_03 | `greedy` / **욕심쟁이** | `giver` / 나눔쟁이 | 욕심쟁이 확정 · 나눔쟁이 가칭 |
| pair_04 | `impulsive` / **다혈질** | `cautious` / **침착함** | 확정 |
| pair_05 | `optimist` / 긍정왕 | `pessimist` / 걱정꾼 | 둘 다 가칭 |

## PR1 범위와 불변 원칙 (읽기 전에)

- **PR1(코어·데이터 뼈대)**: `data/phase2_data.json` 신규 생성과 스키마·참조 검증, 직업 `H`(힐러), 장비 `shield`(방패), 16스킬, 정수(int64) 전투 산식, 틱 처리 순서·대상 선택·보호막, 2×3 6칸 전장, 적 기본 공격·특수 예고·환경(서리 기둥) 예고/피해, 승패 판정, 같은 시드 리플레이 결정론. **성향 10종은 `phase2_data.json`의 스키마·ID·기본 데이터 검증까지만** 다룬다(§2.1 데이터와 ID 고정).
- **PR1에서 하지 않는 것(PR2~PR3)**: 살아 있는 성향 반응 연쇄(§2.3~§2.4)의 전투 내 발동, 종족·직업 2인 배지(§3.1) 적용, 종족 상극(§3.2)·성향 상극의 충돌 페널티, 고립·광란(§2.2) 전투 적용, 교체·흡수·영입·단련·저장·메타 루프(§3.6·§4.2·§6.2), 준비 화면 미리보기 선(§6.1)과 UI, 웹 재배포. 단, 코어 산식·스탯 함수는 PR2에서 배지·상극·줄·성향 보정을 그대로 얹을 수 있게 정수 가산 항(race, badge, collision, isolated, frenzy, temp, greedy 등)을 인자로 받되 기본 0으로 둔다.
- **Phase 1 절대 불변**: 기존 `data/phase1_data.json`, `scripts/core/*`, `scripts/ui/*`, `scenes/Main.tscn`, `tests/test_runner.gd`(858 checks), `tests/ui_smoke.gd`(364 checks)는 그대로 통과해야 한다. Phase 2는 **새 파일·새 모듈로 분리**하고(예: `data/phase2_data.json`, `scripts/core/phase2_*.gd`, `tests/phase2_pr1_test.gd`), 기존 Phase 1 파일은 원칙적으로 수정하지 않는다. Phase 2 런타임은 `phase2_data.json`만 사용하며 옛 JSON의 누락 항목을 조용히 채우지 않는다.
- **수치는 JSON 단일 출처**: 산식·처리 순서는 코드, 가변 수치는 `phase2_data.json`(§9). 코드에 같은 수치를 중복 하드코딩하지 않는다.
- 상태 구분: **[확정]**은 주경님 결정 또는 계승, **[제안]**은 주경님 승인 전 제안값. 아래 신규 수치·함수·이름·ID·판정은 별도 표기가 없어도 제안값이다.

---

## 0. 플레이 구조와 동결 기준

**핵심 재미:** 무작위로 주어진 캐릭터·장비로 혼자 강해지거나, 최대 6명까지 모아 배치와 케미를 맞춘다. 종족이 맞아도 성향이 충돌할 수 있고, 직업이 불리한 자리라도 장비로 해결할 수 있다. 모든 캐릭터는 모든 장비를 착용할 수 있다.

| 구간 | 실행 규칙 |
|---|---|
| 시작 | 무작위 후보 3명 중 1명 선택. 레벨·기량·장비 강화점 0. 최초 전투는 반드시 1인 |
| 준비 | 보유 인원을 1~6칸에 자유 배치, 선택 장비·능력치·시너지 미리보기. 준비 완료 후 전투 중 조작 없음 |
| 승리(최종전 외) | 전리품 1개 수령 → 기존 보유자 1명에게 교체/흡수 → 영입 후보 3명 중 1명 영입 **또는** 기존 보유자 1명을 단련(+1) → 다음 준비 |
| 패배·최종전 승리 | 런 종료, 메타 재화 정산. 런 캐릭터·장비·기량 소멸 |
| 데모 | 4전투, 최대 보유 4명(승리 1~3회 후 영입 가능), 6칸은 처음부터 전부 사용 가능 |
| 정식 | 12전투, 최대 보유 6명. 5회 영입 시 전투 6부터 6인 가능 |

- 보유자 전원을 반드시 출전 배치한다. 빈칸은 자유. 전투 외 사망 상태는 남지 않으며, 다음 준비에서 전원 HP 완전 회복. 방출·대기 명단 없음. 영입을 거절한 대신 단련을 선택하면 영입 기회는 해당 보상 화면에서 소멸한다.
- 6명(데모 4명) 보유 시 영입 비활성, 단련만 가능. 단련은 항상 한 명만 강화하며 비용·중복 보상 없음. 준비 중 위치 변경은 무제한이며 슬롯 두 개를 맞교환할 수 있다.
- 결제 순서상 새 영입자는 직전 전투 전리품 수령 대상이 아니다. 영입자도 기본 장비 1개를 갖고 들어오며 강화점·옵션·기량은 0.
- 던전 분위기: 서리 고개는 눈 덮인 좁은 길, 잿빛 갱도는 어두운 바위 굴, 유리 폐허는 깨진 얼음과 석재. 소개는 짧은 배경 텍스트만. 캐릭터 대사: 전사 “앞은 내가 맡지.” / 마법사 “거리만 벌려 줘.” / 정찰자 “빈틈을 봤어.” / 힐러 “아직 버틸 수 있어.”

## 1. 좌표·전투 시간·공통 연산

### 1.1 전장 및 정렬 [확정]

각 진영 별 독립 좌표. F는 상대에 가까운 앞열, B는 뒤열(적 화면에서는 좌우 거울 배치). 행은 위에서 아래.

| 슬롯 ID | index | col,row |
|---|---:|---|
| F1 | 0 | 0,0 |
| F2 | 1 | 0,1 |
| F3 | 2 | 0,2 |
| B1 | 3 | 1,0 |
| B2 | 4 | 1,1 |
| B3 | 5 | 1,2 |

- 같은 진영에서 `abs(col_a-col_b)+abs(row_a-row_b)==1`일 때만 인접. 대각선 및 상대 진영 인접 금지. 전체 가능한 간선 7개: F1-F2, F2-F3, B1-B2, B2-B3, F1-B1, F2-B2, F3-B3.
- 살아 있는 대상만 공격·회복·반응 후보. HP 0은 즉시 전투 이탈. 슬롯 ID는 전투 도중 고정되어 앞으로 자동 이동하지 않음.
- 일반 대상 선택 `FRONT`: 살아 있는 F 우선, 없으면 B. `BACK`: B 우선, 없으면 F. 열 안에서는 공격자와 상대의 행 차이 절댓값 최소, 동률은 슬롯 index 오름차순. `FRONT_ALL`: 살아 있는 F 전원, 없으면 B 전원, index 순. 적과 아군 모두 동일. 정찰자라도 기본 대상은 FRONT.
- 회복 `LOW_HP_RATIO`: 살아 있는 아군(자신 포함) 중 현재 HP/max_hp가 가장 작은 대상, 분수 교차곱으로 비교, 동률 index 순. 모두 최대 HP여도 index 최소 대상 선택, 초과 회복은 소멸.

### 1.2 상태와 틱 처리 [기존 계승 + 순서 제안]

- 초기 상태 t=0: HP=max_hp, 보호막 0, 일시 버프 없음, `next_basic=effective_basic_ticks`, `next_skill=effective_skill_ticks`, `next_react=0`. 즉시 공격 없음. 모든 대기시간 단위는 tick.
- t=1부터 t=1200까지 포함해 1씩 처리. 렌더 FPS와 무관하며 한 논리 호출에 tick 하나. 프레임 지연 시 누락하지 않고 밀린 틱을 순서대로 처리한다. UI 연출은 판정에 관여하지 않는다.
- 틱 내 순서(고정):
  1. 만료 제거(`t>=expires_at`), 살아 있는 유닛의 현재 HP 기반 상태 산출.
  2. 환경 및 적 특수 예고(환경 우선, 적 index 오름차순). 예고가 만든 사건과 반응을 즉시 완료한다.
  3. 환경 타격 → 예고된 적 특수 타격(index 오름차순).
  4. 일반 행동: 홀수 tick은 아군→적, 짝수 tick은 적→아군. 진영 안 index 오름차순. 아군 각 유닛의 준비된 장비 스킬 먼저, 이어서 준비된 기본 공격(두 행동 모두 같은 tick 가능). 적은 기본 공격만 여기서 처리. 스킬·기본 공격의 next 값을 실제 행동 시작 tick+해당 주기로 갱신.
  5. 종료 검사. t=1200의 모든 허용 행동 뒤 양측 생존이면 TIMEOUT.
- 개별 행동 직전 생존·대상 유효성 재검사. 한 행동의 모든 타격/회복/보호막은 그 행동 그룹에서 순차 적용한다. 다중 타격은 타격별 판정, 대상 사망 시 남은 타격 폐기(새 표적 없음); 광역은 잠근 모든 살아 있는 대상에게 각 1회. 그룹 완결 후 생존 검사, 양쪽 전멸 LOSS > 아군 전멸 LOSS > 적 전멸 WIN > 양쪽 생존 CONTINUE. 종결 직후 아직 처리되지 않은 행동·반응은 폐기. 단계 중에 종결되면 이후 단계 미실행. TIMEOUT은 패배와 동일한 정산.
- HP·보호막 감소, 회복, 버프 변경 직후 다음 피해 계산에는 새 상태를 사용. 광란도 현재 HP 기준으로 재판정. 고정 슬롯에서 사망한 동료는 성향의 현재 인접 수에는 포함하지 않는다. 배지·충돌·줄·장비·메타로 얻은 **전투 시작 시 계산된 정적 스탯**은 사망 후에도 변하지 않는다. 단, 고립 상태·광란·일시 버프만 동적. 기본 주기의 동적 변경은 이미 예약된 next_basic을 당기거나 미루지 않고 다음 예약에 적용.

### 1.3 정수 수치 공식 [제안]

기량 `k`는 데모 0~3(획득 가능 범위), 정식 0~11, 데이터 허용 0~11. 원래의 기량당 HP +12%, 공격 +10%를 유지한다. 초기 수치 H0/A0/P0는 직업 표. 장비·배지·종족·메타는 아래 표 전부 합산. 모든 퍼센트는 정수. `clamp`는 양 끝 포함.

```text
max_hp = floor(H0 * clamp(100+12*k+race_hp+weapon_hp+8*g
                 +4*opt_shield+badge_hp+5*meta_hp, 1, 400)/100)
atk_pct = clamp(100+10*k+race_atk+weapon_atk+8*g+3*opt_sword
          +badge_atk+8*meta_atk+greedy_bonus+isolated_atk
          +frenzy_atk+temp_atk-collision_atk, 50, 350)
skill_extra = badge_skill+5*opt_staff  # 스킬 피해 전용, 회복에 미적용
crowd_factor = 70 if sociopath and alive_neighbors>=1 else 100
row_out = 80 if class=W and row=BACK and weapon!=shield else 100
          # R 앞열 검·활·지팡이·방패 모두 row_out=108
          # 그 밖에는 100
incoming_pct = clamp(100+row_in-weapon_reduction-badge_reduction
                     -frenzy_reduction, 40, 160)
basic_ticks = clamp(P0+race_period+weapon_period-opt_bow
                   +badge_period+row_period+collision_period
                   +isolated_period, 12, 90)
skill_ticks = clamp(skill_cd+weapon_skill_cd+badge_skill_cd, 50, 200)

# 공격 1타 / 장비 스킬 1타
damage = floor(A0 * coeff_pct
          * clamp(atk_pct+(skill_extra if skill else 0),50,350)
          * crowd_factor * row_out * target.incoming_pct / 10000000000)
# 보호막은 계산된 피해를 먼저 흡수
hp_loss = max(0,damage-shield_remaining)
shield_remaining = max(0,shield_remaining-damage)
hp = max(0,hp-hp_loss)

# 사건 고정 피해는 공격자 A0/기량/장비/광란/줄의 영향을 받지 않음
reaction_damage = floor(fixed_amount * target.incoming_pct/100)
# 회복은 별도 산식, 공격력·충돌·고립·광란·일시공격·줄·피해 감소와 무관
heal_pct = 100+10*k+8*g+3*opt_sword+8*meta_atk
heal = floor(A0 * heal_coeff * heal_pct * (100+badge_heal)/1000000)
hp = min(max_hp,hp+heal)
```

- 기본 공격 coeff_pct=100, 장비 스킬 계수는 표에서 가져온다. 산식 분모 100^5=10,000,000,000 / 회복 100^3=1,000,000. 중간 정수 공격력의 내림을 재사용하지 않는다. UI 표시 공격력은 피해 방어·계수·스킬 보정 제외 `floor(A0*atk_pct*crowd_factor*row_out/1000000)`이며, 실제 계산은 항상 원본 분자 사용. 무료 정수 피해 최소 1 처리 없음. 유형 단일, 명중 100%, 랜덤 크리티컬 없음.
- 모든 곱은 signed int64. 현재 상한에서 캐릭터 피해 분자 최대 약 10×300×350×100×108×160=1,814,400,000,000(안전). 정수 나눗셈만 사용하고 비율 비교는 교차곱. GDScript에서 float 변환 금지.
- 보호막: 하나의 잔량만. `grant_shield(unit, amount, duration)`: amount>=현재 잔량이면 amount로 **교체**, expires_at=t+duration; amount<잔량이면 잔량과 만료 둘 다 유지. 잔량 0이면 만료 상태 제거. 만료 tick부터 효력 없음. 모든 스킬/성향 보호막 60틱 지속 unless 명시. 보호막은 회복이나 HP에 포함하지 않는다.
- 일시 공격 +% 버프는 종류 `react_atk` 하나. 동일 효과가 재부여되면 큰 수치 유지; 같거나 더 크면 만료 갱신, 작으면 유지. 다른 출처로 무한 중첩되지 않음. HP/공격/속도 이외 능력(회피·크리티컬 등) 추가 금지.

검산:
- 무보정 W A0=10, 200% 스킬: 20; 기량 k=1이면 22. max_hp는 k=1에서 112(무보정). k=1, 기본 10% 성장, 방어 보정 없을 때 기본 11.
- 8의 공격, 225% 스킬, 기량 1, 기타 무보정: floor(8×225×110/10000)=19. 공격력 표시값 8을 다시 곱하면 틀림.
- 공격 계수 100, A0=10, atk_pct=100, crowd_factor=70, row_out=80, incoming_pct=85 → floor(476/100)=4. 막 6이면 HP 피해 0, 잔량 2.
- 회복: H A0=7, 계수 240, k=0 g=0, badge_heal=0 → 16. HP가 6 부족하면 실제 회복 6.

## 2. 성향 10종 (5쌍 상극) — 전 항목 수치 제안

확정 한국어 이름 6종: `sociopath` 소시오패스 ↔ `empath` **인싸**(긍정왕 통합), `impulsive` 다혈질 ↔ `cautious` 침착함, `coward` 겁쟁이, `greedy` 욕심쟁이. 나머지 4종은 가칭이며 ID를 고정한 채 추후 이름만 교체한다: `fearless` 겁 없는 자, `giver` 나눔쟁이, `optimist` 긍정왕, `pessimist` 걱정꾼. 명칭은 게임 내 가상의 행동 특성을 뜻한다. 실제 사람을 분류하거나 진단하는 표현으로 사용하지 않는다. 이 문서는 원본 초안의 임시 이름들을 위 확정·가칭 이름으로 바꿔 표기했으며, 수치·규칙은 원본과 같다.

| 쌍 ID | 성향 A | 성향 B | 직관적 충돌 |
|---|---|---|---|
| pair_01 | 🕶 소시오패스 | 🤝 인싸 | 혼자 처리 vs 옆 사람 챙김 |
| pair_02 | 🐇 겁쟁이 | 🦁 겁 없는 자 | 피하기 vs 뛰어들기 |
| pair_03 | 💰 욕심쟁이 | 🎁 나눔쟁이 | 내 몫 vs 함께 쓰기 |
| pair_04 | ⚡ 다혈질 | 🧠 침착함 | 바로 행동 vs 생각 후 행동 |
| pair_05 | ☀ 긍정왕 | ☁ 걱정꾼 | 잘될 거야 vs 최악 대비 |

아이콘은 UI용 임시 문자; 구현에서는 대응 ID로 픽셀 아이콘 연결. 캐릭터 선택 카드에는 이름, 아이콘, 한 줄, 입력/출력 사건만 보여주고 상세 수치는 펼침.

### 2.1 개별 성향 데이터

**모든 반응 공통:** 준비 상태면 1회 발동, 사용 후 80틱 쿨다운(전투별 리셋). 입력 사건과 출력 사건은 N 노출 / C 공명 / T 추격 / P 보호 / W 경고. 특수 광란·욕심 보너스 이외 상시 효과 없음. 표의 고정 피해는 공격 대상 적에게, 보호막은 지정 아군에게 적용. 같은 입력에 여러 후보 있으면 2.3의 순서만 사용.

| ID / 성향 | 설명(1줄) | 입력 → 출력 | 발동 효과 / 대상 | 좋은 짝(방향 명시) |
|---|---|---|---|---|
| sociopath / 소시오패스 | “내가 혼자 끝내지.” | N→T | 고립 상태에서만 적에게 고정 피해 16, 자신 고유 각성·광란(아래) | 인접 좋은 짝 없음. 비인접 나눔쟁이·힐러 등과 배지는 가능, 고립 본인 반응으로 연결 |
| empath / 인싸 | “옆 사람부터 지킬게.” | P→C | 사건 발행자 아군 보호막 12 | 나눔쟁이→인싸→욕심쟁이(마지막 두 성향은 서로 상극 아님) |
| coward / 겁쟁이 | “일단 뒤로 숨을래.” | W→P | 자신 보호막 16 | 긍정왕→겁쟁이→인싸 권장 |
| fearless / 겁 없는 자 | “빈틈은 내가 파고들지.” | T→N | 적 고정 피해 14 | 욕심쟁이→겁 없는 자→다혈질 |
| greedy / 욕심쟁이 | “좋은 건 전부 내 거야.” | C→T | 적 고정 피해 12; 현재 장비 g당 공격 +4%(최대 +20%) 상시 | 다혈질→욕심쟁이→겁 없는 자 |
| giver / 나눔쟁이 | “내 힘도 나눠 줄게.” | C→P | 사건 발행자 보호막 14 | 다혈질→나눔쟁이→인싸 |
| impulsive / 다혈질 | “생각은 나중에!” | N→C | 적 고정 피해 13 | 겁 없는 자→다혈질→욕심쟁이 |
| cautious / 침착함 | “먼저 막고 빈틈을 만들자.” | W→C | 자신 보호막 10 | 걱정꾼→침착함→나눔쟁이 |
| optimist / 긍정왕 | “이 정도면 이길 수 있어!” | T→W | 사건 발행자 공격 +12%, 60틱 | 욕심쟁이→긍정왕→겁쟁이 |
| pessimist / 걱정꾼 | “만약을 대비해야 해.” | P→W | 자신 보호막 12 | 나눔쟁이→걱정꾼→침착함 |

> **상극 규칙(전 5쌍 공통):** 반대 성향이 상하좌우로 인접하면 양쪽 각각 공격 보정 -8%p 및 기본 공격 주기 +2틱(전투 시작 고정). 동일 성향은 충돌 없음, 자동 추가 배지 없음. 같은 성향/짝은 해당 사건의 입력·출력 연결이 실제로 가능할 때만 연쇄 혜택. 충돌 간선은 반응 전달 불가. 다른 간선은 계속 사용 가능. 최대 3인접이므로 성향 페널티만 최대 -24%p/+6틱.

### 2.2 소시오패스 조정(핵심 솔로 안전장치)

- `isolated = alive_neighbors == 0` (솔로 및 빈칸으로 떨어진 파티 멤버도 가능). 고립 각성: 공격 +20%p, 기본 주기 -4틱, 고립 본인이 N 사건의 자기 반응에서만 고정 피해 16. 버프 지속은 고립인 동안.
- `crowded = alive_neighbors >=1`: 고립 각성 및 광란 해제, crowd_factor=70(공격 및 스킬 피해에 적용), 반응 후보/발행자 자격 없음. 장비 스킬 자체는 정상 시전, 피해/회복/보호막은 정상 규칙. 사망한 이웃이 사라지면 다음 효과 계산부터 각성 가능.
- 광란 `isolated && hp*4<=max_hp && hp>0`: 공격 +60%p(각성과 합산), 받는 피해 -30%p. HP가 임계점을 넘으면 즉시 해제, 재진입 가능. 별도 타이머·쿨다운 없음. HP 25%는 포함.
- 기존 수치 대비: 공격 +1500%는 보정 없는 공격 10을 160으로 만들고, +20%까지 합하면 162(동일 가산 해석). 새 안은 10→18(각성 포함, 무장비·무기량·기타 보정 전). 기존 피해 감소 -70%는 유효 HP를 100/30배로 늘렸으나, 새 -30%는 100/70배. 둘 다 공격과 생존에 동시에 큰 폭을 주므로 기존 광란은 솔로 및 고립 파티를 모두 무너뜨릴 위험이 높다.
- [비교안, 비활성] 광란 공격 +40%p·피해 감소 -20%p(더 보수적). 권장 +60/-30으로 첫 수치 테스트, 다른 솔로 성향 대비 승률 격차 20%p 초과 혹은 광란 고립 전사의 보스 생존시간 격차 3/2배 초과 시 비교안 채택 검토. 종족·장비 조정 전에 이 두 값만 낮춘다.

### 2.3 사건과 반응 처리 (최대 4단계)

사건 구조: `{root_id, seq, tick, tag, origin_slot, enemy_slot|null, depth, reacted_slots[]}`. 깊이 0 최초 사건 + 깊이 1~3 성향 반응 = 총 4단계. 분기·동시 반응 없음.

1. 장비 스킬은 표의 출력 태그를 해당 시전자(origin)에서 1개 발행. 기본 공격은 발행하지 않는다. 적 특수 예고/환경 예고의 최초 사건은 5절. 발행자가 죽었거나 crowded 소시오패스면 사건 폐기.
2. 깊이 0~2인 사건에서 origin의 살아 있는 상하좌우 인접 동료 중 (a) 입력 태그 일치 (b) `t>=next_react` (c) 반응자 생존 및 crowded 소시오패스 아님 (d) origin-후보 간선에 종족/성향 충돌 없음 (e) 해당 root에서 아직 반응하지 않았음, 을 만족하는 후보를 찾는다.
3. 적격 후보 index 최소 1명으로 확정. 후보가 없고 **origin 자체의 살아 있는 인접 수가 0이며 depth=0**이면 해당 origin의 입력 태그와 쿨다운이 맞을 때 자기 반응 1회 허용(신규: 최저 인원도 기능 사용). 인접 수가 1 이상인데 후보가 없는 경우 자기 반응으로 대체 금지. 자기 반응 후 즉시 종료하며 다음 출력 태그는 로그에만 기록한다.
4. `next_react=t+80` 먼저 기록 → 반응 발동 → 생존 검사 → 출력 사건(origin=반응자, depth+1)을 즉시 같은 root에서 처리한다. 적 대상이 null 또는 사망하면 반응자 기준 FRONT를 다시 선택한다. 보호막/버프의 사건 발행자 대상은 직전 origin(자기 반응은 자신). 더 이상 살아 있는 적이 없으면 전투 종료.
5. depth=3에서는 출력 태그 로그만 남기고 후속 반응 없음. 후보 부재 또는 쿨다운 불충족 시 해당 root 종료. 별도 중첩 큐 없음. 같은 tick의 여러 root는 발생 순서대로 완결. root_id는 전투별 0부터 증가, seq는 root 내부 0~3. 다른 root에서의 쿨다운 공유.

### 2.4 입력→출력 그래프

| 입력 사건 | 반응 성향 | 출력 | 비고 |
|---|---|---|---|
| N | sociopath / impulsive | T / C | sociopath는 고립 자기 반응만 |
| C | greedy / giver | T / P | 같은 입력 경쟁 |
| T | fearless / optimist | N / W | 다음 입력 생성 |
| P | empath / pessimist | C / W | 보호 뒤 전달 |
| W | coward / cautious | P / C | 대비 뒤 전달 |

- 태그 그래프는 전체 5종 연결: N→C→T→N, C→P→W→C, T→W→P→C. 모든 입력과 출력 최소 1회 사용, 유형상 미사용 성향 0. 단, **고립형은 의도적으로 인접 연쇄에서 제외**한다. 자기 사건 공급: N은 W-B/M-B/R-B, C는 M-S/M-T/H-S, T는 W-S/R-S/R-T, P는 방패 및 H-T, W는 H-B(3절 스킬 ID 참조), 예고에서도 N/W 생성.
- 권장 4단계 실예: F1 전사의 W-S가 T 발생 → F2 겁 없는 자 N → F3 다혈질 C → B3 나눔쟁이 P. F3-B3의 인접만 필요. 각 쿨다운 모두 준비, 종족 충돌 없음. 최초 포함 4단계, B3 뒤 다른 적격 후보가 있어도 추가 발동 0.
- P/W 등 입력에 맞는 스킬로 시작했는지, 각 간선이 막히지 않았는지가 중요하다. 좋은 짝은 보장 발동이 아닌 연결 가능성이다.

## 3. 종족·직업 배지와 위치·장비

### 3.1 팀 전체 2인 배지 [확정 원칙, 수치 제안]

같은 종족 또는 같은 직업이 출전 명단에 2명 이상이면 종류당 1개 활성. **2/3/4/5/6명 모두 같은 종류 1회**, 두 쌍 또는 세 쌍도 추가 배지 없음. 서로 다른 종류는 동시 가능. 배지 효과는 해당 분류 구성원뿐 아니라 팀의 전원에게 적용한다. 전투 개시 스냅샷 이후 유지. 장비는 배지 분류에 관여하지 않음.

| 종족 ID / 이름 | 개인 상시 보정 | 해당 2인 배지 ID | 팀 전원 효과 |
|---|---|---|---|
| human / 인간 | HP +5%p | race_human_2 | HP +6%p, 공격 +6%p |
| dwarf / 드워프 | HP +12%p | race_dwarf_2 | 받는 피해 -8%p |
| goblin / 고블린 | 기본 주기 -2틱 | race_goblin_2 | 기본 주기 -2틱 |
| elf / 엘프 | 공격 +6%p | race_elf_2 | 장비 스킬 주기 -10틱 |

| 직업 ID / 이름 | H0 | A0 | P0 | 기본 대상 | 배지 ID | 팀 전원 효과 |
|---|---:|---:|---:|---:|---|---|---|
| W / 전사 | 100 | 10 | 30 | FRONT | class_W_2 | HP +8%p |
| M / 마법사 | 82 | 8 | 28 | FRONT | class_M_2 | 스킬 피해 공격 보정 +8%p |
| R / 정찰자 | 90 | 7 | 24 | FRONT | class_R_2 | 기본 주기 -2틱 |
| H / 힐러(신규) | 92 | 7 | 28 | FRONT | class_H_2 | 회복량 최종 +10%p(badge_heal=10) |

| 출전 인원 n | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---:|---:|---:|---:|---:|---:|
| 종족 배지 이론 최대 | 0 | 1 | 1 | 2 | 2 | 3 |
| 직업 배지 이론 최대 | 0 | 1 | 1 | 2 | 2 | 3 |
| 두 축 합 최대 | 0 | 2 | 2 | 4 | 4 | 6 |

예: 인간 전사 2명은 race_human_2와 class_W_2를 얻는다. 인간 전사 4명이어도 위와 동일하며 종류 다양성을 노릴 이유가 생긴다. 인간 전사 2 + 드워프 마법사 2 + 엘프 힐러 2면 총 6배지. 준비 화면 배지 순서 종족 human,dwarf,goblin,elf → 직업 W,M,R,H.

### 3.2 종족 인접 상극 및 비교안

| 규칙 | 권장 활성 | 양쪽 개별 페널티/간선 | 연쇄 간선 |
|---|---|---|---|
| goblin ↔ elf | 예 [확정 상극 존재] | 공격 -10%p | 차단 |
| dwarf ↔ elf | 아니오(비교안만) | 비교: 공격 -6%p | 비교: 차단 |
| 그 외 | 아니오 | 0 | 허용 |

- 기본 실행 데이터 `race_conflicts=[{a:"goblin",b:"elf",atk_penalty:10}]`. 같은 두 유닛 사이 종족·성향 충돌이 모두 있으면 두 수치는 합산하고 간선은 빨간 X 하나(원인 두 개).
- 전투 시작 시 각 유닛 `collision_atk=min(30, sum_race_penalties+8*opposite_personality_edge_count)`; `collision_period=min(6,2*opposite_personality_edge_count)`.
- 권장 1쌍만 두는 이유: 무작위 균등 종족에서 임의 간선의 종족 상극 가능성 2/16=1/8. 2쌍이면 4/16=1/4. 성향 상극 1/10이 독립일 때 전체 충돌 확률은 권장 17/80, 비교안 13/40. 미배치 임의 6인 전장의 7간선 기대 충돌은 각각 119/80과 91/40. 이는 실제 최적 배치 확률이 아니라 무작위 배치 모델. 데모에서 2쌍 사용 시 빨간 X가 지나치게 늘고 엘프 선택 기피 가능.
- 비교 실행은 별도 fixture 플래그 또는 별도 설정 파일에서만. 100시드에서 2쌍안의 평균 빨간 간선 수/승률과 비교하며 권장안 대비 클리어율 하락 10%p 초과 또는 배치 후 빨간 간선 2개 이상인 비율 30% 초과 시 보류.

### 3.3 앞/뒤열 역할 보정

| 직업 | 앞열 F | 뒤열 B | 방패 착용 시 |
|---|---|---|---|
| W | 변경 없음 | 모든 공격·스킬 타격 피해 ×80/100(row_out) | B의 ×80/100 해제 → 100/100. 뒤에서 보호 기능 유지 |
| M | 받는 피해 +25%p(row_in) | 변경 없음 | F의 +25 제거. 방패 자체 보호 기능도 적용 |
| R | 공격/스킬 타격 ×108/100, 받는 피해 +10%p | 기본 주기 -2틱 | F의 +10 제거, ×108/100 유지. B의 -2도 유지 |
| H | 받는 피해 +20%p | 변경 없음 | F의 +20 제거. 전열 회복·보호 가능 |

- row_mods에서 shield_removes_negative는 row_out<100이면 100으로, row_in>0이면 0으로, row_period>0이면 0으로 치환한다. 방패는 현재 장비 ID로 판정(등급·보호막 잔량·특수 옵션과 무관). 각 직업 줄의 불리한 보정만 해제; 유리한 효과 유지. 성향·종족 충돌은 해제하지 않는다. "노란 경고 해제"는 실제 수치 제거와 같은 함수 사용.
- 무보정 전열 M은 받는 피해 125%, 방패 전열 M은 row_in=0 및 장비 피해 감소 15%p → 85%. 전열 H 동일. W 후열 지팡이는 row_out=80, 후열 방패는 100이며 방패 기본 공격 보정은 아래 표 적용. R 앞열 방패는 row_out=108, incoming_pct=85(다른 보정 없음).

### 3.4 장비 4종의 기본 효과(등급 무관)

| ID / 이름 | weapon_hp | weapon_atk | weapon_period | weapon_skill_cd | weapon_reduction |
|---|---:|---:|---:|---:|---:|
| sword / 검 | 0 | +10 | 0 | 0 | 0 |
| bow / 활 | 0 | +5 | -2 | 0 | 0 |
| staff / 지팡이 | 0 | +8 | 0 | -8 | 0 |
| shield / 방패 | +20 | 0 | 0 | 0 | 15 |

HP/공격/감소 열 단위 %p, 주기 열 tick. 각 무기는 기본 공격을 유지하며 기본 대상 FRONT. 장비를 바꾸면 해당 직업×장비 스킬 1개가 바뀐다. 방패/보호막은 별도 개념(장비 vs 전투 상태). 특수 옵션은 장비의 출처와 무관하게 흡수를 통해 한 장비에 모을 수 있다.

### 3.5 4×4=16개 스킬

ID의 접두 직업 문자와 접미 S/B/T/D는 sword/bow/staff/shield 고정. cd는 장비·배지 차감 전 기본값. 실제 첫 시전은 effective_skill_ticks 후. 피해 계수 %×횟수는 동일 대상, 모든 스킬 피해 대상 FRONT(표에 BACK 명시된 경우 제외). 보호막은 자신, 회복은 LOW_HP_RATIO. 효과 순서: 타격(전 타격 완료)→회복→자신 보호막→생존 확인→태그 발행. 쿨다운은 개별 유닛. 아래 9개의 기존 스킬 계수·cd·보호막 계승, 태그/대상 일부 지정 신규.

| ID | 스킬 | 피해 %×타 | 대상 | cd(tick) | 추가 효과 | 출력 |
|---|---|---|---|---:|---|---|
| W-S | 힘으로 베기 | 200×1 | FRONT | 100 | 자신 막 6 | T |
| W-B | 활대 강타 | 260×1 | FRONT | 100 | 없음 | N |
| W-T | 깨부수기 | 180×1 | FRONT | 90 | 자신 막 12 | P |
| W-D | 방패 돌진 | 180×1 | FRONT | 90 | 자신 막 18 | P |
| M-S | 마력 칼날 | 250×1 | FRONT | 120 | 자신 막 6 | C |
| M-B | 마력 저격 | 300×1 | BACK | 120 | 없음 | N |
| M-T | 공명 탄환 | 225×1 | FRONT | 100 | 없음 | C |
| M-D | 마력 방벽 | 190×1 | FRONT | 100 | 자신 막 14 | P |
| R-S | 연격 | 120×2 | FRONT | 80 | 없음 | T |
| R-B | 정밀 사격 | 300×1 | BACK | 110 | 없음 | N |
| R-T | 표식 광선 | 200×1 | FRONT | 80 | 자신 막 6 | T |
| R-D | 재빠른 방어 | 170×1 | FRONT | 80 | 자신 막 10 | P |
| H-S | 치유의 칼끝 | 150×1 | FRONT | 100 | 회복 계수 130% | C |
| H-B | 엄호 사격 | 130×1 | BACK | 100 | 회복 계수 160% | W |
| H-T | 온기 지팡이 | 100×1 | FRONT | 100 | 회복 계수 240% | P |
| H-D | 수호 치유 | 120×1 | FRONT | 100 | 회복 계수 150%, 자신 막 10 | P |

전부 막 지속 60틱. H는 혼자라면 자기 회복, 파티라면 비율상 가장 약한 동료 회복. 초과 회복·재활성·회복 연쇄 루프 없음. 치유량과 막은 구별. 정찰자 방패의 기본 주기가 빠르며 앞열에서 장비로 취약성을 없애는 조합.

### 3.6 전리품: 교체 vs 흡수 — 장비 등급·옵션 누적

장비 인스턴스 `{weapon_id,xp,options:{sword,bow,staff,shield}}`. 등급 g는 xp로 파생(별도 저장 없이 표시). xp 0~15.

| g | 0 | 1 | 2 | 3 | 4 | 5 |
|---|---:|---:|---:|---:|---:|---:|
| 최소 xp | 0 | 1 | 3 | 6 | 10 | 15 |
| 등급 HP·공격 각각 +%p | 0 | 8 | 16 | 24 | 32 | 40 |

| 옵션 key | 1점당 | 최대(각 3점) |
|---|---|---|
| sword | 공격 +3%p, 회복 산식 포함 | +9%p |
| bow | 기본 주기 -1틱 | -3틱 |
| staff | 스킬 피해 공격 보정 +5%p | +15%p |
| shield | 최대 HP +4%p | +12%p |

- 전리품 1개(아이템 종류 4종 중 균등, RNG loot 스트림). 전투 번호 e, 최종전 제외: e=1~3 분해 등급 d=0, e=4~7 d=1, e=8~11 d=2. drop.xp=threshold[d], 해당 weapon_id 옵션 1점. 교체 또는 흡수 선택지 각각 예상 등급·수치·스킬 변경 미리보기.
- **교체:** 선택한 유닛의 현재 장비 전체를 폐기하고 drop 그대로 착용(`weapon_id,xp,options` 모두 덮어씀). 이전 강화·옵션 승계 0, 다른 동료에게 이전 불가. 같은 종류 교체는 허용하되 손실이 있으면 화면 표시.
- **흡수:** 현재 종류 및 스킬 유지, `xp'=min(15,xp+1+d)`, `options[drop.weapon_id]'=min(3,old+1)`; 그 외 옵션 유지. 흡수한 drop 소멸. xp와 옵션은 독립 상한, 둘 다 상한이면 변화 0(확인 후 허용). 종류 변경 없이 옵션을 쌓는 것이 핵심.
- 1승 보상 예: 검 xp0, 옵션0에 활 d0 흡수 → 검 xp1(g1), bow 옵션1(-1틱). 2승 방패 d0 흡수 → xp2(g1), shield 옵션1(+4%HP). 3승 지팡이 d0 흡수 → xp3(g2), staff 옵션1(+5% 스킬 공격). 동일 활 4회 흡수 시 활 옵션3에서 더 증가하지 않고 xp만 상한까지 증가.
- 전리품은 팀 전체 1개, 공유 인벤토리 없음. 한 캐릭터 몰빵한 파티도 가능하므로 솔로 전용 숨은 보정 없음. 파티는 전리품을 몰빵할지 분산할지 선택하며, 초기 장비 교체로 역할 충돌을 해결할 수 있음.
- 단련: `k'=k+1` (대상 한 명, k<11). 캐릭터 고유, 장비 교체 후 유지. 데모에서 솔로 3승 → k3, 한 장비 xp3(g2) 가능. 정식 솔로 최대 11승 후 k11 및 xp15(g5) 가능. k11은 11회 단련해야 하므로 마지막 보상 전에는 모든 보유자가 상한에 이르는 상황이 발생하지 않는다.

## 4. 인원수별 성장·밸런스·메타 루프

### 4.1 인원 선택의 기회비용

출전 인원 n은 보유 인원과 동일, 전투 시작에 고정. 전투 중 사망 후 적 HP·피해 재보정 없음. 동일 출전 인원 내 종족/직업/성향/장비에 따른 숨은 적 보정도 없음.

| n | 유형 | 장점 | 약점 | 성장 선택 예(5승 시점, 정식) |
|---:|---|---|---|---|
| 1 | 솔로 | 단련/흡수 전부 집중, 충돌 0, 고립 반응 | 모든 적 공격 집중, 한 명 전멸 즉시 패배, 배지/다인 연쇄 0 | 5단련, 전리품 5개 1명 |
| 2 | 소수 | 최대 2배지, 인접 또는 고립 선택 | 케미 후보가 적음, 한 명 쓰러지면 불안정 | 1영입+4단련 |
| 3 | 소수 | 2배지와 3인 경로, 분담 | 최적 후보 재료 부족, 성장 분산 | 2영입+3단련 |
| 4 | 풀파티 | 4단계 연쇄 가능, 배지 최대4 | 자리 충돌·장비 분산 | 3영입+2단련 |
| 5 | 풀파티 | 여러 대응 경로, 빈칸 1개 | 상극 회피 어려움 | 4영입+1단련 |
| 6 | 풀파티 | 최대 배지6, 최대 선택지 | 빈칸 0, 소시오패스 고립 불가 | 5영입+0단련 |

- 3인도 3명이 서로 반응할 수 있다면 최초 사건 포함 4단계 가능(최초 발행자가 뒤에서 반응자로 참여하는 경우). 4인 이상은 최초 발행자와 3반응자를 모두 서로 다른 유닛으로 구성할 수 있어 유리. **살아 있는 인접이 많은 쪽을 보호할 별도 포위 보정은 없다.** 단일 유닛에 적별 표적이 집중되는 것으로 자연스럽게 위험이 커진다.
- 솔로 여부로 장비/기량에 별도 가중치를 곱하지 않는다. 팀 총 성장 자원 수 동일. 데모 4전투 도달 시 n+단련 횟수=4(초기 n=1, 보상 3회), 정식 최종전 e12 도달 시 n+단련 횟수=12. 따라서 기량 합= e-n.
- 적 보정은 출전 인원 수에 따른 **명시적 위협 단계**. 준비 UI에서 해당 전투의 총 HP와 기본 피해 보정 표시. 선택 즉시 갱신, 런 능력치에 맞춰 몰래 강화하지 않는다.

| n | enemy_hp_pct | enemy_damage_pct |
|---:|---:|---:|
| 1 | 100 | 100 |
| 2 | 145 | 125 |
| 3 | 190 | 150 |
| 4 | 235 | 175 |
| 5 | 275 | 195 |
| 6 | 315 | 215 |

적 정원은 encounter대로 고정. 인원 증가에 대한 HP 배율은 선형 인원수 증가보다 작게 잡아 파티의 장기 화력 이점을 보장하되, 적 피해 증가와 기량/장비 분산으로 상쇄한다. 예: n=4의 HP 배율 235/100, n=6의 315/100. 피해 배율은 모든 적 타격에 적용, 환경에는 미적용. 실제 우열은 7절 검증에서 확인·조정.

### 4.2 메타 성장 (영구, 런 종료 시 1회 정산)

- 재화 ID `shard` = 서리 조각. 패배/TIMEOUT: `3+3*cleared_count`, 최종 승리: `6+3*cleared_count`. 클리어 수는 해당 런에서 WIN 확정 난 전투 수. 데모 E4 패배 시 12개, E1 패배도 3개. 정식 E12 승리 42개. 중도 포기(명시적 abandon)는 보상 0, 런 종료 처리. 정산은 run_id 기준 멱등 처리, 재실행·로드 중복 지급 금지.
- 시작 보유 0, 영구 상점은 런 외부에서만. 각 단계 구매는 이전 단계 선행 필수, 음수 재화 불가, 구매 취소/환불 없음. 유료 재화·실시간 대기 없음.

| ID | 효과 | 단계별 가격 | 상한 |
|---|---|---|---:|
| meta_hp | 전 출전자의 최대 HP +5%p/단계 | 8,14,22,32,44 | 5 |
| meta_atk | 전 출전자의 공격 및 회복 산식 +8%p/단계 | 8,14,22,32,44 | 5 |
| unlock_start4 | 시작 후보 3→4 | 10 | 1 |
| unlock_recruit4 | 영입 후보 3→4 | 12 | 1 |
| unlock_loot_reroll | 전투 보상 화면에서 한 런 1회 전리품 종류 재추첨 | 16 | 1 |
| unlock_starter | 시작 후보를 고른 직후 초기 장비 종류를 4종 중 직접 선택 (xp0·옵션0) | 20 | 1 |

- 4종족·4직업·10성향·4장비는 미해금 상태에서도 모두 자연 등장. 영구 해금은 새 선택 가능한 조합·장비 경로를 늘리며, 신규 콘텐츠 종류를 만들지 않음. 시작 장비 선택은 최초 유닛 1명 한정. 영입자는 생성된 장비 유지. 전리품 재추첨은 최초 선택 커밋 전 기존 아이템을 폐기하고 다른 3종에서 균등 추첨, d 동일. 재추첨 취소 불가. 런 시작 시 구매 상태 스냅샷.
- 첫 도전 보스는 동일 수치의 강한 벽이다. 새 계정에만 다른 피해나 보스 HP를 적용하거나 강제 패배 플래그를 두지 않는다. **목표:** 영구 강화 0 상태의 100시드 시험에서 모든 인원 전략별 클리어 0회, 대다수 E3/E4 도달. 성장 후 같은 벽을 뚫는 체감이 핵심. 이 목표는 수치 검증이 필요한 출시 조건이며, 아직 수학적으로 모든 플레이의 첫 승리를 금지하는 설계는 아니다.
- 초회 벽이 E1에서 발생하면 실패. E1 승리율·E3 도달률을 먼저 확보하고 E4 HP/피해만 조정한다. 초회 클리어가 1회라도 관찰되면 보스 수치를 조정하여 재시험한다. 100시드 0회는 QA 합격 조건이며 모든 무작위 시드·선택의 수학적 불가능성이 증명된 것은 아니다.

## 5. 적·던전·전투 4/12편 수치

### 5.1 서리 고개 적 기본 프로토타입(제안 조정)

아래 prototype HP는 개별 encounter에서 override될 수 있음. 적에 종족/직업/성향/장비·배지 없음, inbound=100. 피해 숫자는 A0 대신 정수 고정값으로 스케일. 모든 시간 tick. 보스 2페이즈는 전투 경과 400틱부터(20초), HP 기준 아님.

| ID / 이름 | hp | basic 피해 / 간격 / 대상 | special 피해 / 최초 / 반복 / 대상 | 예고 |
|---|---:|---|---|---|
| frost_wolf / 서리 늑대 | 205 | 4 / 55 / FRONT | 7 / 160 / 200 / FRONT | 20틱 |
| frost_hunter / 서리 사냥꾼 | 100 | 3 / 60 / BACK | 6 / 140 / 240 / BACK | 20틱 |
| pass_guard / 고개 파수꾼 | 245 | 5 / 70 / FRONT | 10 / 180 / 220 / FRONT_ALL | 20틱 |
| ice_king / 얼음 심장 파수왕 | 980 | 7 / 50 / FRONT | 1페이즈 12 / 160 / 160 / FRONT; 2페이즈 18 / 160 / 160 / FRONT_ALL | 20틱 |

- enemy_hp = floor(hp_override_or_proto * enemy_hp_pct[n] * region_hp_pct / 10000).
- enemy 타격(기본·특수) damage = floor(raw * enemy_damage_pct[n] * region_damage_pct * target.incoming_pct / 1000000). 막 적용. 중간 floor 금지. UI 위협 단계 표기는 스케일 적용 전 raw와 배율 또는 방어 없는 표시 피해(판정 산식은 항상 원본 raw).
- 적 기본 첫 타격 = P0 tick. 스킬 시전 타이밍과 독립. 적은 피격 시 스턴·이동·재생 없음. 복수 적의 ID 중복은 허용하되 슬롯 및 entity_id 유일. 보스 특수 예정 t=160,320,480,640,800,960,1120. 따라서 앞의 2회 단일, 이후 5회 광역. 예정 타격 tick 기준 페이즈 결정(예고 시 확정).
- **특수 예고:** 예정 tick의 20틱 전 공격자/대상 셀(들)을 고정. 그 순간의 대상 선택 규칙대로 살아 있는 대상 슬롯을 잠근다. FRONT_ALL은 해당 열의 현재 전원. 대상이 예고 이후 죽으면 해당 대상만 타격하지 않는다. 새 표적 지정 없음. 공격자가 사망하면 해당 예약 전체 취소. 예고 tick에 위협 대상을 index 최소 1명(origin)으로 N 1회(enemy_slot=공격자) → 이후 둘 다 살아 있고 전투가 계속되면 W 1회 생성한다. 두 root는 개별 완결. 위협 슬롯이 비면 W 추가 발행하지 않는다. 예고에 대한 성향 반응으로 적을 죽여 예약을 취소할 수 있다.
- 환경 frost_column: 120,360,600,840,1080 tick, 20틱 전(F/B 각각 1/2 균등) 열 1개 선택, 해당 열에 그때 살아 있는 아군 전원 슬롯 잠금. 빈 열 선택도 유효(그때 대상 0). 환경 RNG는 후보/전리품 RNG와 독립. 위협 origin=index 최소, W 1회(enemy_slot=null)만 생성. 타격 시 살아 있는 잠긴 대상에게 `floor(6*incoming_pct/100)` 피해, 보호막 적용. 적 보정·지역 HP/피해 보정 미적용. 모든 지역의 환경 규칙은 아래 표 확인.

### 5.2 4월 데모 전투별 정확 데이터(출시 전 검증용 초기값)

evict/재배치 없이 표의 적 슬롯 사용. E1~E3 전투가 끝나면 해당 보상. n의 가능한 범위는 1~e. E4는 보스만. 적 HP 값은 위 배율 전 기본치.

| e / ID | 장소·분위기 | 적 슬롯(ID: 원본 HP) | 기본 총 HP | n 범위 | 환경 |
|---|---|---|---:|---|---|
| 1 / frost_01 | 눈길 초입 | F2 frost_wolf:205 | 205 | 1 | frost_column |
| 2 / frost_02 | 눈 덮인 매복지 | F2 frost_wolf:165; B2 frost_hunter:100 | 265 | 1~2 | frost_column |
| 3 / frost_03 | 얼음 바위 통로 | F2 pass_guard:245; B2 frost_hunter:120 | 365 | 1~3 | frost_column |
| 4 / frost_04 | 얼음 심장, 보스 | F2 ice_king:980 | 980 | 1~4 | frost_column |

예제: E2 n=2 총 HP=floor(165×145/100)+floor(100×145/100)=239+145=384. E3 n=3 총 HP=465+228=693. E4 n=4 boss HP=2303, 기본 피해 방어 없는 표시 floor(7×175/100)=12, 2페이즈 광역 31. n=1 보스 HP980, 기본7, 광역18. 환경 피해는 동일.

### 5.3 정식 12전투 확장(권장 데이터 기본안)

데모 모드는 E1~E4 이후 종료. 정식 모드는 E4도 일반 승리 보상 후 E5로 진행. 데모 데이터는 정식 최초 4전투와 완전히 동일. 추가 지역은 기존 적 엔진과 수치를 재사용할 수 있도록 데이터만 교체. 신규 아트/별도 기믹은 후속 범위.

| 지역 ID | e | region_hp_pct | region_damage_pct | 환경 | 분위기 |
|---|---|---:|---:|---|---|
| frost_pass / 서리 고개 | 1~4 | 100 | 100 | frost_column | 눈길 |
| ash_mine / 잿빛 갱도 | 5~8 | 130 | 115 | none | 어두운 굴 |
| glass_ruins / 유리 폐허 | 9~12 | 160 | 130 | frost_column | 얼음 조각 |

| e / ID | 적 슬롯과 HP override(지역 배율 전) |
|---|---|
| 5 / ash_01 | F1 frost_wolf:165, B2 frost_hunter:120 |
| 6 / ash_02 | F2 pass_guard:245, B1 frost_hunter:100 |
| 7 / ash_03 | F1 frost_wolf:165, F3 pass_guard:245, B2 frost_hunter:120 |
| 8 / ash_04 | F2 ice_king:980, B2 frost_hunter:100 |
| 9 / glass_01 | F1 frost_wolf:165, F3 frost_wolf:165, B2 frost_hunter:120 |
| 10 / glass_02 | F2 pass_guard:245, B1 frost_hunter:120, B3 frost_hunter:120 |
| 11 / glass_03 | F1 pass_guard:245, F3 pass_guard:245, B2 frost_hunter:120 |
| 12 / glass_04 | F2 ice_king:980, B1 frost_hunter:120, B3 frost_hunter:120 |

정식 수치는 최초 밸런스 측정용이며 별도 지역 적 아트나 완성된 난도 곡선이 검증됐다는 뜻은 아니다. 특히 e>=8은 적 수와 지역 배율 동시 증가로 높은 위험; 4월 이전에는 E1~E4를 우선 동결한다.

### 5.4 벽 수치 조정 지침(실측 전 가설)

- 단순 산술 화력 검산(막·회복·환경·사망·반응 제외, 주기별 시전 횟수 포함): 무보정 정면 인간 검 전사 k0,g0 기본 11×floor(1200/30)=440, 스킬 22×floor(1200/100)=264, 합 704. E1 HP205는 공격만 고려하면 약 20초 안팎. 보스에게는 강화가 필수.
- 같은 전사 k3,g2, 다른 옵션/배지/성향/메타 없음: atk_pct=156, 기본 15, 스킬 31. 60초 이론 합 15×40+31×12=972로 보스 HP980에 근소하게 미달. 실제로는 적·환경의 피해도 버텨야 함. **단 실전에서는 흡수 옵션 및 성향 반응이 붙으므로 972를 전 조합의 최대 화력으로 해석하면 안 된다.**
- E1 생존률 먼저 보정: 늑대 hp 205±20 범위, 기본 피해 4→3 또는 특수 7→6 한 변수씩. E4 초회 고점 클리어가 과하면 보스 hp 980→1080(우선), 이후 2페이즈 피해 18→20(생존율이 과할 때만). 반대로 성장 후에도 TIMEOUT 과다이면 980→900, 전멸 과다이면 18→16 순으로 조정. 수정안은 실행 데이터에 자동 적용하지 말고 QA 결과와 승인으로 반영.
- n별 차이가 과하면 적 HP 배율 중 해당 n만 10%p씩 조정(하한100, 상한400, 단조 비감소), 생존 문제가 아닌 한 피해 배율은 유지. 정식에서 n1 고전이 심하면 기량을 무작정 더 올리는 대신 정식 지역 HP 배율/후반 적 수를 먼저 검토.

## 6. 준비 UI 판정과 결정론적 데이터 생성

### 6.1 미리보기

준비 화면은 전투 공식과 같은 순수 함수 `build_preview(roster,slots,meta,encounter)`를 사용. 전투의 틱/사건은 시뮬레이션하지 않음. 1280×720 중앙 6칸, 왼쪽 아군 배치, 오른쪽 적 편성(읽기 전용), 카드/상세 영역. 텍스트 외에도 색상과 기호를 함께 보여준다.

| 우선순위 | 표시 | 정확 판정 |
|---:|---|---|
| 1 | 빨간 X 선 | 인접 두 캐릭터가 종족/성향 중 하나 이상 반대쌍. 선 하나, 원인·양측 페널티 표시 |
| 2 | 초록 선(방향 화살표) | 충돌 없는 실제 인접 간선이고, 두 유닛 중 하나의 성향 출력이 다른 입력과 일치하며 양쪽 모두 인접 반응 자격을 갖는 경우. 방향별 표시 가능 |
| 3 | 중립(선 없음) | 인접하지만 1·2 미해당, 또는 비인접 |
| 별도 슬롯 | 노란 경고 | W 후열, M/H/R 앞열 불이익 중 하나가 실제로 남아 있음. 방패 착용 시 정확히 0개(해제), R 앞열 이익 유지 |

- 빨간 X는 항상 초록 선보다 우선. 노란 경고는 간선이 아니라 슬롯 모서리 표시라 X와 동시에 표시 가능. 배지 활성은 별도 팀 리스트, 위치와 무관. 인원이 변하거나 장비 교체/흡수 후 즉시 다시 계산.
- 초록은 **성향 연쇄의 가능 방향**이며 발동 확정·쿨다운 예측이 아님. 최초 스킬/예고의 입력 사건에 대한 실제 경로는 카드의 입력·출력 태그로 표시. 격리된 소시오패스는 슬롯 각성 아이콘 표시, 초록 선을 가짜로 만들지 않는다. crowded는 각성 없음/공격 70% 표시.
- 선 상세에 실제 충돌 차감은 유닛별 합산 상한 적용값을 표기. 예: 고블린/엘프이면서 겁쟁이/겁 없는 자인 이웃이면 양측 해당 간선 -18%p/+2틱, 반응 전달 금지. 노란 경고는 장비 교체 시 실시간 삭제. 2인 배지 활성 수량/효과, 예상 전투 위협 배율, 보상 전후 예상 스탯 변화는 숫자 직접 비교.
- 키보드/마우스 공통으로 선택→슬롯 클릭(점유 슬롯은 교환). 빈칸 클릭 시 이동. 준비 완료는 모든 보유자가 중복 없는 유효 슬롯을 갖고 있을 때만. 빈 전장/중복/상한 초과는 start_battle 거부, 오류 코드 기록.

### 6.2 결정론적 난수와 후보 생성(신규 엔진 독립 규약)

정수 seed 1~4294967295. seed 0은 1로 치환. `xorshift32` 구현(모든 연산 int64 후 마스크, 오른쪽 시프트는 0 이상 값에서 수행):

```text
next_u32(state):
    x = state & 0xffffffff
    x = (x ^ (x << 13)) & 0xffffffff
    x = (x ^ (x >> 17)) & 0xffffffff
    x = (x ^ (x << 5)) & 0xffffffff
    state = x   # seed가 비제로면 결과 비제로
    return x

uniform(m): # m>=1, xorshift의 비제로 출력 공간 처리
    limit = floor(4294967295/m)*m
    repeat: y = next_u32(state)-1
    until y < limit
    return y % m
```

스트림별 초기 state = `(seed XOR salt)&0xffffffff`, 0이면 1. salt: start=0x13579bdf, recruit=0x2468ace1, loot=0xa5a5a5a5, environment=0x5a5a5a5a. 테스트/리플레이에는 각 스트림 state와 소비 횟수, seed, 데이터 버전, 런 구매 상태 스냅샷 저장.
- 후보: 고정 순서 race=[human,dwarf,goblin,elf], class=[W,M,R,H], personality=[sociopath,empath,coward,fearless,greedy,giver,impulsive,cautious,optimist,pessimist], weapon=[sword,bow,staff,shield]. 640 튜플을 이 중첩 순서(weapon 최내부)로 생성. 균등 추첨은 `i=uniform(pool.size); chosen=pool.pop_at(i)` 반복으로 해당 화면 3개 또는 해금 4개. 화면 내 완전 동일 튜플 없음. 새 화면에서는 전체 풀 복구(기존 보유자와 같은 튜플 합법).
- 영입 후보는 전리품 처리 직후, 영입 가능할 때만 1회 생성하여 선택 UI와 이미 저장된 상태에 고정. 단련을 택해도 해당 후보 난수는 소비. 영입 상한에서는 후보 미생성. 다시 열기/취소·복원으로 재추첨 금지.
- 전리품은 승리 보상 최초 진입 시 loot uniform(4). 해금 재추첨은 현재 weapon_id 제외 고정 weapon 순으로 uniform(3). 장비 종류별 동일 확률. 환경은 각 예정 타격의 예고 tick에 uniform(2) (0=F,1=B), 전투가 끝났으면 호출 금지. 전투 판정 자체는 난수 없음.
- 유닛 ID `a_0001`부터 런 내 영입 순서 증가; 적 ID `e_<encounter_index>_<slot_index>`. 모든 정렬은 정의된 배열 또는 슬롯 index, Dictionary 삽입 순서·문자열 정렬·엔진 노드 순서 사용 금지.
- 저장: 준비/보상 단계 경계에서만 자동 저장(phase, encounter_no, roster, slots, pending_loot, pending_candidates, reward_step, RNG 상태, run_id, settled). 전투 중 저장 재개는 전투 시작 스냅샷부터 동일 재실행. 승리 보상·재화 정산은 단계 변경과 함께 한 번 저장. 버전 다른 데이터로 리플레이 검증 거부.

## 7. 구현 분할(PR 1~3) 및 QA 합격 기준

### 7.1 크롱 PR 3단계

| PR | 범위 | 완료 기준 |
|---|---|---|
| PR1 코어·데이터 | phase2_data.json 스키마/참조 검증, 직업 H, 방패, 16스킬, 정수 산식·틱 순서·대상·보호막, 6칸 전장, 적·예고·환경, 승패 | 기존 피해/틱/승패 회귀 통과, 16×장비 스킬 테스트 전부 통과, 같은 시드 리플레이 일치. 준비 UI 단순 표시로도 헤드리스 구동 |
| PR2 조합·배치 | 4종족, 10성향, 배지, 상극, 줄, 사건 반응 및 고립/광란, 인접 미리보기 | 타입/간선/상한/4단계 케이스 전부, 준비 계산과 전투 시작 스냅샷 동일. 초록·빨간 X·노란 경고 동기화 |
| PR3 런·영구 성장 | 후보 RNG, 교체/흡수/단련/영입, n 보정, 데모 진행, 보상·저장·메타, 100시드 밸런스, 정식 확장 데이터 | 저장 멱등/시드 결정론/대표 케이스 전부 및 아래 데모 밸런스 목표 통과 후 데모 수치 동결. 정식은 데이터 로드/12전 진행 검증만 먼저 |

- PR마다 기존 Phase 1 독립 테스트 실행. Phase 2 런타임은 phase2_data.json만 사용하며 옛 JSON의 누락 항목을 조용히 채워 넣지 않는다. 앞 단계 미통과 시 다음 PR 병합 금지.
- 권장 구조: `CoreRules`(스탯/틱/피해), `RelayRules`(사건), `RunRules`(보상/시드), `PreviewRules`(공통 스탯 함수 호출), `DataValidator`(로드/참조), `CombatRunner`(헤드리스). 화면·사운드는 이벤트 로그를 소비하는 별도 계층.
- 캐릭터별 상태·틱 이벤트·피해 계산을 텍스트 로그로 조회 가능. 로그 필드 tick, action_order, actor_id, target_id, skill_id|null, raw_coeff_or_fixed, damage, shield_loss, hp_loss, hp_after, reaction_tag, root_id, depth, outcome. 예고·버프·보상·난수 소비도 고유 event_type으로 기록. 저장/테스트에 불필요한 시각 연출은 제외.

### 7.2 필수 대표 케이스(정적/헤드리스, 모두 통과 필수)

아래 `base fixture`는 별도 명시 없으면 메타0, k0,g0, 옵션0, 배지·종족·장비 보정·환경·줄·일시 효과를 선택적으로 0으로 주입한 순수 함수 테스트. 실제 통합 전투에서는 모든 보정 활성.

| fixture ID | 입력 | 기대값 |
|---|---|---|
| qa_slots | 6칸 전부 배치 | 간선 7, F2/B2 차수 3, F1/B2는 비인접 |
| qa_target | F2 공격자, 적 F1/F3 동률 | FRONT→F1; 두 F 전멸 후 B2 존재→B2; BACK은 B 우선 |
| qa_heal_ratio | H 40/80, W 50/100, H index 낮음 | H 선택(비율 동률). HP0 제외 |
| qa_floor | A0=8, coeff225, atk_pct110, 나머지100 | 피해19, 중간 내림 미사용 |
| qa_zero | 고정 피해1, incoming40 | 피해0 |
| qa_shield | t10 막12/60, t20 액수8, t30 액수12 | t20 기존 유지(expires70), t30 새 만료90, t90 잔량0 |
| qa_shield_hit | 피해4, 막6, HP100 | 막2, HP100 |
| qa_multi_hit | 2타 첫 타가 표적 HP0으로 만듦 | 두 번째 미발동, 재표적 없음 |
| qa_hp_train | H0=100,k1, 기타0 | max_hp112 |
| qa_heal | H A0=7, heal_coeff240, 나머지 보정0 | 회복16(부족 HP까지), 치유는 incoming과 무관 |
| qa_class_weapon | 4직업×4장비 전체 | 정확히 16 unique skill, 유효한 장비 4종 모두 착용 가능 |
| qa_shield_row | M 앞열 무기=staff/shield | row_in25/0, 기본 타격 수신125%/85%, 노란 경고 true/false |
| qa_w_back | W 뒤열 sword/shield | row_out80/100, 노란 경고 true/false |
| qa_r_front | R 앞열 sword/shield | row_out108 둘 다, row_in10/0 |
| qa_badge | 인간 전사 2→4→6 | race_human_2와 class_W_2 각각 1, 반복 활성 없음 |
| qa_badge_two_axes | 인간W 2, 드워프M 2, 엘프H 2 | 배지 6개, 전체 아군 효과 적용 |
| qa_badge_persist | 배지 유닛 E1 사망 | 나머지의 전투 중 배지 수치 유지, 다음 전투 재스냅샷 |
| qa_opposites | 5쌍 각각 이웃 | 각 -8%p/+2틱, 빨간 X, 해당 간선 반응 금지 |
| qa_double_conflict | goblin/coward ↔ elf/fearless | 각 -18%p/+2틱, 빨간 X 1 |
| qa_cap_conflict | F2가 종족·성향 동시충돌 3간선 | 공격 차감 min(30,54)=30, 기본 주기+6 |
| qa_socio | alive_neighbors=0/1, HP 25/26%, 광란 포함 | 고립+20 및 -4틱; 25%에서 공격 보정 추가60 및 수신 -30, 26% 해제. 인접 crowd_factor70, 반응·발행 금지 |
| qa_socio_neighbor_death | 인접 1명 사망 후 다음 효과 계산 | 정적 충돌 유지, 고립 각성 적용. 기존 next_basic 유지 |
| qa_chain4 | 2.4의 T→N→C→P 예 | 최초+반응3, 4번째 반응 없음, 반응자 쿨다운 t+80 |
| qa_reaction_choice | F2 origin, F1/F3 모두 입력 일치·ready | F1만 반응; F1 쿨다운이면 F3 |
| qa_reaction_red | 입력 일치 후보가 종족 충돌 | 전달 금지, 다른 적격 후보가 있으면 그 후보 |
| qa_self_reaction | 겁쟁이 단독 W 원점, ready | 자기 막16, 출력 P 로그 후 종료. 이웃 존재 시 self fallback 금지 |
| qa_cd_boundary | t100 반응, t179/t180 재시도 | t179 불가, t180 가능 |
| qa_temp_buff | +12% 버프 t50, 같은 +12% t80 | 증가량 12만 유지, 새 expires140, t140부터 제거 |
| qa_drop_absorb | 검 xp0 → 활 d0 → 방패 d0 → 지팡이 d0 | 검 유지, xp3,g2, bow1/shield1/staff1, 스킬 불변 |
| qa_drop_replace | 위 장비를 활 d1로 교체 | bow,xp1,g1, bow1만 남음, skill suffix B |
| qa_absorb_cap | xp15, bow3인 상태 활 d2 흡수 | xp15, bow3, 추가 증가 없음 |
| qa_recruit | e1~e3 영입, 데모 | n 1→2→3→4, 기존 유닛 기량 불변 |
| qa_train | e1~e3 모두 단련, 데모 | n1, k3. 파티 단련은 지정자만 +1 |
| qa_choice_order | 보상에서 신규 영입 예정 | 전리품 수령 대상은 현재 보유자만 |
| qa_enemy_hp | E2 n2 | 총 HP384, 개별 239/145 |
| qa_enemy_special | 보스 예정 t=160,320,480; 예고 t=140,300,460 | 앞 2회 단일, 3회째 광역. HP 비율 무관 |
| qa_telegraph_cancel | 예고 반응으로 공격자 사망 | 예약 취소, 이후 피해 0 |
| qa_environment | 빈 F열 선택 | 피해0, W 사건 발행0 |
| qa_tick_limit | t1200 양측 생존 / 적만 전멸 / 동시전멸 | TIMEOUT/ WIN/ LOSS |
| qa_tick_order | 같은 틱 양측 기본 ready | 홀수 아군 먼저·짝수 적 먼저, 사망자는 행동 X |
| qa_meta | E4 패배, 3승, settlement 두 번 | 12조각 1회, 런 강화 소멸 |
| qa_preview | 줄 불리 캐릭터에 방패 교체, 상극 인접 유지 | 노란 경고 제거, X 및 충돌 수치 유지 |
| qa_rng | 같은 seed와 선택 목록으로 2번 실행 | 후보/전리품/환경·전투 로그·최종 상태 동일 |
| qa_save | 전리품 확정 후 재시작, 영입 선택 전 | 전리품 중복 없음, 생성된 후보·RNG 상태 동일 |
| qa_graph | 10종 입력/출력 유효 및 상극 차단 후 연결 검사 | 모든 종류 입력 공급 가능, sociopath 자기 반응, 다른 9종 각각 비충돌 인접 입력·출력 경로 최소1 |
| qa_data | 보상/스킬/ID 참조 누락, 중복, 범위 초과, enum 오타 | 로드 거부, 키 경로와 오류 코드 출력 |

추가 전수 정적 테스트: 640 조합별 앞/뒤열 및 모든 16 스킬의 실제 ID 매핑, 서로 다른 두 성향 45쌍과 동일 10쌍, 종족 쌍 6종과 동일 4종, 7간선/비인접 조합, 옵션·XP 모든 경계값, 배지 0/1/2/3/4/5/6 수량. 고립형을 제외한 각 성향에 대해 입력/출력 링크 예시를 자동 탐색해 실패 시 로드 데이터 QA 실패.

### 7.3 100시드 검증(실행 전 계획, 아직 미측정)

목적: 무작위 행운만으로 특정 인원이 항상 우세하지 않고, 영구 강화·조합·배치로 승률이 상승하는지 평가. 밸런스 테스트는 deterministic headless, 연출 비활성. CPU 시간은 QA 기기에서 측정. seed=1~100 포함 고정.

**전수 전략 프로파일:**
- demo desired_n=1,2,3,4; formal desired_n=1,2,3,4,5,6. 각 desired_n마다 기본 정책 100런. 시작 1인, 보상 때 n<desired_n이면 영입, 아니면 단련. 실제 전투에서 사망한 인원은 보유에서 빠지지 않는다.
- 정책 P(재현 가능한 수치 휴리스틱): 현재 보유 인원을 각각의 가능한 슬롯에 배치하는 모든 순열(6!/(6-n)!, 최대720)을 평가해 최고 score 배치. 동률은 보유자 entity_id 오름차순의 슬롯 index 벡터 사전순 최소. score 정의:
  ```text
  score = sum( floor(max_hp*100/incoming_pct)
             + 20*floor(pred_basic_damage*20/basic_ticks)
             + 20*floor(pred_skill_damage*20/skill_ticks)
             + 10*floor(pred_heal*20/skill_ticks) )
          + 18*active_badge_count + 12*green_directed_edges
          - 20*red_edges - 12*yellow_slots
  ```
  pred_basic_damage는 수신100, pred_skill_damage는 1타 산식×타수(사망 무시), pred_heal은 회복 원량, H 외 0, 버프/광란 제외(고립 상태는 준비 기준). 보호막 기대값은 이 휴리스틱에서 직접 점수화하지 않음. badge_count 종류 수, X 간선 수, 초록 방향 수(양방향이면2). 모든 점수는 정수.
- 후보 선택: 시작 후보 중 최대 score. 영입 후보마다 명단에 추가한 최적 배치 score 최대. 단련 후보마다 k+1 가정한 최적 배치 score 최대. 전리품은 모든 보유자에 대해 교체·흡수 후 최적 배치 score 최대. 동률은 화면 후보 순, 보유자 ID, 흡수 우선. 해금 시 시작 장비도 4종 최대 score(동률 고정 장비 배열 순); 재추첨 해금 시험은 별도 fixture, 기본 정책 중에는 사용하지 않는다. 각 상태 평가 후 실제 행동 한 번만 커밋; 평가 중 RNG 소비 없음.
- 정책 Q(집중 비교): 보유자 ID 최소 1명에게 단련·흡수 고정(대체 대상 선택 없음), 시작/영입/배치는 P와 동일. 소수·풀파티가 자원을 몰아줬을 때 우열 비교. 정책 R(배치 스트레스): P가 선택한 영입·장비·단련 기준, 전투 배치만 보유 순 F1,F2,F3,B1,B2,B3에 고정(새 보상 평가 시에도 고정 배치 score).
- 프로파일별 같은 초기 seed를 사용해 짝비교. 서로 다른 의사결정 때문에 RNG 소비량이 갈리는 것은 정상이며 로그 기록. 기본 판정은 P, Q/R은 민감도 검증용. seed 전체를 골라 버리지 않는다.

| 검증 묶음 | 메타 스냅샷 | 기본 시험 수 | 합격 목표(실측 전) |
|---|---|---:|---|
| fresh_demo | rank_hp=0, rank_atk=0, 해금 없음 | 4×100 | 각 전략 E1 WIN ≥80/100. E3 진입 ≥55/100. E4 진입 ≥35/100. E4 WIN=0/100(각 인원 필수) |
| grown_demo | rank_hp=3, rank_atk=3, unlock_start4=1, unlock_recruit4=1, 그 외0 | 4×100 | 각 n별 E4 WIN 35~80/100; 최고-최저 인원 승률 차 ≤25%p, fresh 대비 각 ≥25%p 개선 |
| stress_demo | grown_demo 동일, 정책 Q와 R | 2×4×100 | 특정 n의 Q-P 승률 격차 절댓값 ≤25%p; 파티 R보다 P 평균 클리어율이 높고, R 대비 P 개선 ≥5%p(2~4인 합산) |
| formal_smoke | rank_hp=5,rank_atk=5, 두 후보 해금 및 starter 해금 | 6×100 | E1~E12 유효 진행/종료 100%, 오류0; 별도 강제 승리 fixture로 n=5/6 영입 및 풀파티 배치 검증. 정식 출시 전 별도 승률·난도 목표 동결 |
| repeatability | 위 각 정책 중 seed1,50,100으로 재실행 | 최소 3/케이스 | 이벤트 로그, 상태, RNG 소비 횟수·최종 승패 100% 일치 |

- fresh 목표에서 1회 이상이면 5.4 순서대로 보스 강화한 뒤 전부 재실행. 보스의 수치벽이 원칙이며 화면에서 임의 강제 실패시키지 않는다. E1/E3 목표 실패는 보스 HP를 만지지 않고 일반 적 먼저 조정.
- 상세 리포트 필수: n별 전투별 도달/승리/LOSS/TIMEOUT, 평균 완료 tick(정수 내림), HP 잔여율(분자/분모 보존), 사망 수, 배지 수, 초록/빨간 간선 수, 0/1/2/3반응 root 분포, 성향/직업/장비별 등장 수와 선택 수와 승률, 광란 활성 tick 수, 등급·기량 분포. 특정 성향 비교는 각 최소 표본 30런 확보 전 확정 판단 금지(추가 시드 수집).
- 솔로/소수/풀파티 차이는 grown_demo에서 모집한 목표 n 기준과 실제 해당 전투 시작 n 모두 나누어 보고. 정식 데이터는 아직 승률을 동결하지 않으며, 4월 데모 통과 후 각 n에 대해 재밸런스 수행.
- DLC·기형적인 특수 옵션·추가 장비·다중 장비 슬롯은 테스트 범위 외. 현재 문서의 계산 예시는 산술 검산이지 100시드 실전 결과가 아니다. 크롱이 QA 결과를 제출하고 수치 확정 요청할 것.


## 9. phase2_data.json 데이터 스키마 초안 (구현 계약)

본 절은 전체 JSON 파일 자체가 아니라, 위 표를 그대로 데이터화할 필드 목록과 검증 규칙이다. 키는 ASCII, 정수 JSON number(소수·NaN·문자열 수치 금지). 배열은 이 문서에서 정의된 순서. 모든 필수 필드는 누락 없이 작성, nullable 명시된 것 외 null 금지. 표시 이름·설명은 UTF-8. 산식·처리 순서 자체는 코드이고 가변 수치는 JSON 단일 출처.

### 9.1 최상위 필드 및 레코드

| 키 | 타입 / 하위 필드(필수) | 값 출처 |
|---|---|---|
| schema_version | int | 2 |
| rules_revision | string | "phase2_proposal_09" |
| constants | object | tick_ms:50, max_ticks:1200, max_party:6, reaction_cd:80, max_depth:3, shield_duration:60, min_basic_ticks:12, max_basic_ticks:90, min_skill_ticks:50, max_skill_ticks:200, min_atk_pct:50, max_atk_pct:350, min_incoming_pct:40, max_incoming_pct:160, max_hp_pct:400, collision_atk_cap:30, collision_period_cap:6, personality_edge_atk:8, personality_edge_period:2, default_candidates:3 |
| slots | array[6] of {id:string,index:int,col:int,row:int} | 1.1 |
| classes | array[4] of {id,label,hp,atk,basic_ticks,basic_target,row_mods:[{row,out_pct,incoming_pct_add,period_add,shield_removes_negative:bool}]} | 3.1,3.3 (row=F/B, 중립 항목 out_pct100/나머지0) |
| races | array[4] of {id,label,hp_pct_add,atk_pct_add,basic_ticks_add} | 3.1 |
| race_conflicts | array of {a,b,atk_penalty} | 3.2 권장안 1개 |
| badges | array[8] of {id,axis,member_id,min_count,max_stacks,hp_pct_add,atk_pct_add,damage_reduction_pct,skill_atk_pct_add,basic_ticks_add,skill_ticks_add,heal_pct_add} | 3.1; axis=race/class, min_count2,max_stacks1, 미적용 0 |
| personalities | array[10] of {id,label,icon,short_desc,pair_id,input_tag,output_tag,effect:{type,amount,target,duration_ticks},passive_id} | 2.1; type=fixed_damage/grant_shield/attack_buff, target=enemy/self/origin, 피해 duration0, 그 외60. passive_id=sociopath/greedy/none |
| personality_pairs | array[5] of {id,a,b} | 2절 |
| personality_balance | object | isolated_atk:20, isolated_period:-4, crowd_factor:70, frenzy_hp_pct:25, frenzy_atk:60, frenzy_reduction:30, greedy_atk_per_grade:4 |
| tags | array[5] of {id,label} | N,C,T,P,W, 2.1 |
| weapons | array[4] of {id,label,hp_pct_add,atk_pct_add,basic_ticks_add,skill_ticks_add,damage_reduction_pct,option_id} | 3.4; option_id=동일 weapon ID |
| skills | array[16] of {id,class_id,weapon_id,label,damage_coeff,hit_count,target,cd_ticks,heal_coeff,heal_target,shield_amount,shield_ticks,output_tag} | 3.5; heal_coeff0 및 heal_target="NONE" if no heal; 있으면 LOW_HP_RATIO, shield_amount0/ shield_ticks0 if 없음, 있으면 60 |
| option_defs | array[4] of {id,stat,per_point,max_points} | 3.6; stat=atk_pct_add/basic_ticks_add/skill_atk_pct_add/hp_pct_add, per_point=3/-1/5/4, max_points3 |
| equipment_progression | object | grade_thresholds:[0,1,3,6,10,15], grade_hp_pct:8, grade_atk_pct:8, xp_cap:15, absorb_base_xp:1, drop_option_points:1, drop_bands:[{from:1,to:3,grade:0},{from:4,to:7,grade:1},{from:8,to:11,grade:2}] |
| training | object | max_k:11, hp_pct_per_k:12, atk_pct_per_k:10, per_win_points:1 |
| party_scaling | array[6] of {n,enemy_hp_pct,enemy_damage_pct} | 4.1 |
| enemies | array[4] of {id,label,hp,basic_damage,basic_ticks,basic_target,special:{start_tick,period_ticks,warn_ticks,damage,target,phase2_start_tick,phase2_damage,phase2_target}} | 5.1; phase2_start_tick:0, phase2_damage:0, phase2_target:"NONE" if nonboss. 보스 phase2_start_tick400 |
| environments | array[2] of {id,damage,hit_ticks:[int],warn_ticks,target} | none:damage0,hit_ticks[],warn_ticks0,target:"NONE"; frost_column:damage6,hit_ticks:[120,360,600,840,1080],warn_ticks20,target:"RANDOM_COLUMN" |
| regions | array[3] of {id,label,hp_pct,damage_pct,environment_id,encounter_ids:[string]} | 5.3 |
| encounters | array[12] of {id,e,region_id,enemies:[{enemy_id,slot_id,hp_override}],boss:bool} | 5.2/5.3; boss=true e4/8/12, 모든 HP override는 명시 |
| modes | array[2] of {id,encounter_ids:[string],party_cap} | demo e1~4 cap4; full e1~12 cap6 |
| meta | object | currency_id:"shard",loss_base:3,win_base:6,per_clear:3, upgrades:[{id,max_rank,costs:[int],hp_pct_per_rank,atk_pct_per_rank,start_candidate_add,recruit_candidate_add,loot_reroll_per_run,starter_choice:bool}] (4.2; 미적용 수치0/false) |
| rng | object | algorithm:"xorshift32",start_salt:324508639,recruit_salt:610839777,loot_salt:2779096485,environment_salt:1515870810 |
| qa_fixtures | array of {id,inputs:object,expected:object} | 7.2 전 케이스; 입력과 출력은 각 fixture별 typed object |

참조 예(값의 형식이며 전체 데이터 파일 아님):

```json
{
  "id": "H-D",
  "class_id": "H",
  "weapon_id": "shield",
  "label": "수호 치유",
  "damage_coeff": 120,
  "hit_count": 1,
  "target": "FRONT",
  "cd_ticks": 100,
  "heal_coeff": 150,
  "heal_target": "LOW_HP_RATIO",
  "shield_amount": 10,
  "shield_ticks": 60,
  "output_tag": "P"
}
```

```json
{
  "id": "cautious",
  "label": "침착함",
  "icon": "🧠",
  "short_desc": "먼저 막고 빈틈을 만들자.",
  "pair_id": "pair_04",
  "input_tag": "W",
  "output_tag": "C",
  "effect": {
    "type": "grant_shield",
    "amount": 10,
    "target": "self",
    "duration_ticks": 60
  },
  "passive_id": "none"
}
```

### 9.2 런타임 상태 (별도 저장; 정의 데이터에 섞지 않음)

| 레코드 | 필수 필드 |
|---|---|
| profile | profile_version:int, shard:int, upgrades:{meta_hp:int,meta_atk:int,unlock_start4:int,unlock_recruit4:int,unlock_loot_reroll:int,unlock_starter:int}, next_run_serial:int, last_settled_run_id:string|null |
| run | run_id:string, seed:int, rules_revision:string, mode_id:string, e:int, phase:enum, roster:[unit], slots:{slot_id:entity_id|null}, cleared_count:int, meta_snapshot:object, rng_states:object, rng_counts:object, pending_loot:gear|null, pending_candidates:[unit], reward_step:enum, loot_reroll_remaining:int, settled:bool |
| unit | entity_id, race_id, class_id, personality_id, k:int, gear:{weapon_id,xp:int,options:{sword:int,bow:int,staff:int,shield:int}}; 후보는 임시 ID, 실제 영입 확정 때 a_ID 부여 |
| battle | tick:int, encounter_id, alive_slots, start_stat_snapshot, unit_states, enemy_states, pending_specials, pending_environment, next_root_id:int, action_order:int, result:enum |
| unit_state | entity_id, hp:int,max_hp:int,shield:int,shield_expires_at:int,react_atk:int,react_atk_expires_at:int,next_basic:int,next_skill:int,next_react:int |
| pending_special | enemy_id, hit_tick:int, target_slots:[string], raw_damage:int, phase:int |
| pending_environment | hit_tick:int, chosen_col:int, target_slots:[string] |
| event | event_type, tick:int, action_order:int, actor_id:string|null, target_id:string|null, root_id:int|null, depth:int|null, payload:object |

- phase enum START_DRAFT/PREPARE/BATTLE/REWARD/END. reward_step=NONE/LOOT/RECRUIT_OR_TRAIN/DONE. result=CONTINUE/WIN/LOSS/TIMEOUT. 로드 후 보유 ID와 배치 ID가 완전 대응해야 한다. 배치가 아직 되지 않은 START_DRAFT 또는 보상 중 신입 생성 직후 PREPARE에서만 임시 미배치 허용, 전투 진입 전 전원 배치 필수.
- run_id는 profile 내부에서 `run_<serial>` (프로필별 단조 증가). 한 번에 활성 런1개, 정산/구매/새 런 생성 시 프로필과 런 저장본의 원자적 커밋(한 파일 임시 쓰기 후 교체 권장); last_settled_run_id 중복 체크와 settled=true를 같은 커밋에 반영.
- RNG 초기 seed와 state는 unsigned 32-bit 범위를 갖는 int64. tick/HP/XP/배열 인덱스는 int, 문자열 ID는 regex `^[A-Za-z0-9_:-]+$` (설명/표시 이름 제외).

### 9.3 시작 시 데이터 검증 및 단일 출처

- ID는 해당 컬렉션 내부 unique. 모든 FK 참조 대상 존재: skill→class/weapon/tag, personality→pair/tag, pair 양쪽 서로 다름 및 정확히 10종을 1쌍씩 분할, badge→race/class, enemy→enum, encounter→enemy/slot/region, region/mode→encounter. 클래스별 장비 조합마다 정확히 1스킬; 각 성향 입력/출력 enum 유효.
- 4종족/4직업/10성향/4장비/16스킬/8배지/6슬롯/5태그/5쌍/4적/3지역/12전투 정확 개수. slot index 0..5 unique, (col,row) unique. 비교안은 로드 데이터 기본 세트에 포함하지 않음.
- HP/피해/계수/기간/가격 양의 정수(미적용 0 명시 허용), 기량 0..11, xp0..15, 옵션0..3, enemy_hp_pct/damage_pct 양의 정수 및 n 오름차순 비감소, 쿨다운 범위 및 예고<첫 타격, 공격력·피해 분자 int64 안전 상한 확인. phase2_start_tick=0 이면 phase2_damage=0/target NONE.
- badge min_count=2, max_stacks=1. 환경 none은 예약 없음. race_conflicts는 무순서 쌍 unique. 정식 e1..12 연속, 데모 정확 첫 4 ID, 동일 encounter 내 적 슬롯 unique, encounter.region_id와 region.encounter_ids 양방향 일치. 전체 배치/장비/전투 상태 경계값 검증.
- 오류코드 예: `DATA_DUP_ID`, `DATA_MISSING_REF`, `DATA_BAD_ENUM`, `DATA_RANGE`, `DATA_COUNT`, `PREPARE_BAD_SLOTS`, `REWARD_ALREADY_CLAIMED`, `META_INSUFFICIENT`, `REPLAY_REV_MISMATCH`. 오류를 숨겨 기본값으로 진행하지 말고 필드 경로 및 ID 로그 후 안전하게 런 시작 중단.
- 데이터 수치 변화는 rules_revision 갱신. Phase 1을 별도로 유지하고 Phase 2를 독립 실행. 시스템마다 동일 수치를 중복 하드코딩하지 않는다. 비교안 실험은 별도 revision으로 기록하며 승인 후 권장 데이터에 반영.

---

**승인 요청:** 신규 성향 7종, 광란 +60/-30, 종족 상극 1쌍 유지, 방패 줄 페널티 해제, 인원별 적 배율, 기량 상한 11 및 첫 도전 보스 난도 목표를 검토해 주십시오. 승인 대상이 동결된 후 크롱 PR1 착수, 실제 100시드 결과와 함께 최종 밸런스 승인을 별도로 진행합니다.

---

