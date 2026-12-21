# CLAUDE.md — 《오프클래스》(Oddbeat Expedition) 작업 규칙

클로드 코드/코덱스용 **핵심 규칙 요약**. 매 세션 로드되므로 < 7KB 로 유지하고, 상세 규칙·상수·이력은 §5 표의 `docs/` 문서를 **필요할 때만** 연다.

## 1. 개요 · 기술 스택

- 《오프클래스 (Off-Class)》 — `oddbeat-expedition`(엇박자 원정대). **2D 도트 성격·성향 반응 릴레이 자동전투 로그라이트**: 6칸(2×3) **배치**로 연쇄가 이어지거나 끊겨 승패가 갈린다. 랜덤 배신·실시간 조작·3D·멀티·영구 강화는 Phase 1 밖.
- **Godot 4.3** · GDScript · **1280×720** · `gl_compatibility`(mobile·web) · `canvas_items`/`keep` · 50ms 고정 틱(20틱/초, 최대 1,200틱) · i5-9400F/GTX 1650 60fps 목표. 메인 씬 `scenes/Main.tscn`(`Control`+`battle_board.gd`).
- **Phase 1(1막 클래식)**: 성격 6 · 태그 5 · 서리 고개 4전투. **Phase 2(2막, PR8-a~)**: 성향 6 · **소질 4 · 무기→기본 역할 4** · 8전투(서리 고개→잿불 숲) · 여관·노드·서리 조각 · 무기+장신구 2슬롯(장신구 6종·전직 3종·[한 층 더]·검증 모드·대청소 UI = PR8-b) · 이벤트 버스 8훅. 종족·고정 직업 축은 PR8-a 제거(legacy 데이터 보존).

## 2. 핵심 폴더 구조

| 경로 | 역할 |
|---|---|
| `data/` | `phase1_data.json`(규칙+QA 픽스처, **동결**) · `phase2_data.json`(성향·소질·역할(`pr8`)·무기·여관·노드·`ui_text`) |
| `scripts/core/` | 규칙 엔진(`Node`·`delta` 모름). 동결: `combat_engine.gd`·`relay_system.gd`·`expedition.gd`·`data_loader.gd` / Phase 2: `phase2_run.gd`(`RunRules`)·`phase2_combat_runner.gd`·`phase2_synergy.gd`·`phase2_preview.gd` 등 |
| `scripts/ui/` | `events[]` 를 그리기만: `battle_board.gd`(1막 클래식)·`phase2_run_board.gd`(2막 본편)·`phase2_board.gd`(미리보기)·`unit_view.gd`·`audio_manager.gd` |
| `assets/`·`fonts/` | `sprites/`·`bg/`·`audio/`(CC0 `CREDITS.md`) · `GameFont.tres`(번들 글리프만) |
| `tests/`·`docs/` | 회귀 9종(§3)+`balance_report_pr5.gd`(표만) · 상세 문서(§5) |

## 3. 실행 · 테스트 (13종 모두 0 failed · 합계 4,922 checks)

새 클론이면 먼저 `godot --headless --path . --import`(에셋 캐시; 없으면 UI 계열이 폰트·텍스처 로드 실패).

```bash
# 실행: godot --headless --path . --script res://tests/<파일>.gd
test_runner.gd        # Phase 1 엔진  858
ui_smoke.gd           # 1막 스모크    364
phase2_pr1_test.gd    # 764
phase2_pr2_test.gd    # 396
phase2_pr3_test.gd    # 627
phase2_pr4a_test.gd   # 167
phase2_pr4b_test.gd   # 502
phase2_pr5_test.gd    # 308
phase2_pr6_test.gd    # 224
phase2_pr7_test.gd    # 90
test_pr8a.gd          # 269  (PR8-a: 소질·역할·2슬롯·맞바꾸기·버스·보호막·숙련·겹침 — PR9-a 2라운드 기대값 반영)
test_pr8b.gd          # 276  (PR8-b: 장신구 6종·전직 3종·한 층 더·정보 카드·대청소 UI·검증 모드)
test_pr8c.gd          # 110  (PR8-c: 로비 우회·3장 중 1명·랜덤 이름·최소 카드·안내·검증 재도전)
test_pr9a.gd          # 161  (PR9-a: 2라운드 교대 결전·무기 4종 순서·소질 연결·PVFX CC0 연출·클릭 화살표/카드·1R 자리 교체 1회 ON/OFF)
```

- 화면 확인 `xvfb-run -a godot --path . --rendering-driver opengl3 --script …` + `get_viewport().get_texture().get_image().save_png()`; 헤드리스 MSDF 줄 높이는 ×3 이라 레이아웃 검사는 `want_size`·선언 오프셋으로. 밸런스 표 `tests/balance_report_pr5.gd -- --sink=0|1`. Godot 없으면 4.3 stable Linux. 새 기대값은 손계산·독립 구현.

## 4. 절대 규칙 (위반 = PR 반려)

1. **엔진/UI 분리** — 판정은 `scripts/core/` 만. UI 는 `events[]` 를 그리기만(피해·인접·쿨다운·우선순위 하드코딩 금지). 엔진은 `Node`·`SceneTree`·`delta` 모름.
2. **정수 틱 결정론** — 50ms 고정 틱, 시간은 `tick:int` 만. RNG 는 `balance` LCG, `combat_seed = (run_seed + 1009*(stage_idx-1)) & 0xFFFFFFFF`. 같은 시드·배치·장비·입력 → 같은 결과·로그(배속·렌더러 무관). **`advance_ticks(n)` 은 히트스톱·연출과 무관하게 결정론 보존**.
3. **데이터 주도** — 수치·문구는 `data/*.json`(매직 넘버·`Expression` 금지), `ints_only()` 정규화, ID 대소문자 그대로. 새 `ui_text` 키는 `UI_TEXT_KEYS` 등록.
4. **사건 태그 5개 고정** — `N` 노출 · `C` 공명 · `T` 추격 · `P` 보호 · `W` 경고(추가·개명 금지). 새 효과 타입은 엔진·데이터·`PHASE1-SPEC.md`·테스트를 함께.
5. **숨은 보정 금지** — 인원·빌드에 맞춰 적 HP·공격력·수를 몰래 조정하지 않는다.
6. **Phase 1 파일 무수정** — Phase 2 작업은 `phase1_data.json`·`combat_engine.gd`·`relay_system.gd`·`expedition.gd`·`data_loader.gd` 와 1막 클래식(`battle_board.gd`)을 건드리지 않는다(`PHASE2-CORE-RULES-SPEC.md`·용어 `성향`).
7. **활성 성향 6종** — 소시오패스·인싸(`empath`)·다혈질·침착함·겁쟁이·욕심쟁이. 비활성 4종(fearless/giver/optimist/pessimist)은 데이터만 두고 어디에도 노출 금지(`DATA_BAD_ENUM`). 상극은 양쪽 활성일 때만(소시오패스↔인싸, 다혈질↔침착함, 고블린↔엘프).
8. **`Engine.time_scale = 0` 금지** — 히트스톱은 `hitstop_left`(실시간 0.05초·간격 0.25초·4× 절반)로 `_acc` 누적만 멈춘다. 강타 줌 1.05배·흔들림 ±6px·0.18초·0.3초 간격은 Phase 2 강타 한정 예외(정확히 원복). 1막·섬광·시간 배율 0 금지.
9. **셰이더·과한 연출 금지** — 셰이더·고밀도 파티클·과한 광원 금지(`Line2D`·`Polygon2D`·Tween 만). 이펙트는 `_fx_layer` 에만(`FX_NODE_CAP` 48/`FX_HARD_CAP` 64/`PARTICLE_CAP` 8), 0.1~0.8초 뒤 `queue_free`. 흔들림·섬광 기본 끔(1막 적중 2~4px·0.1초·번쩍임 ≤0.10 만). 사건은 색+아이콘+이름.
10. **기본 회색 Button/Panel 금지** — 2막 UI 는 `_button`/`_panel`/`_bar` 커스텀 스타일만(`Button.new()` 직접 생성 금지, 예외 `_style_card_button`). 번들 폰트에 없는 이모지·글리프 금지(✕ 은 `Line2D`), 아이콘은 ★ ◆ ▲ ♪ ❖ ☀ ✓ ▶ 만.
11. **쉬운 한글 용어** — 슬롯 `앞1~3/뒤1~3`, `단련 0/+1`, 태그 `🎯 노출 · ⚡ 공명 · 🔥 추격 · 🛡️ 보호 · ❄️ 경고`, `앞줄/뒷줄`. 내부 ID·로그는 영문, 표시는 `tags`/`labels`/`ui_text` 우선.
12. **PR 단위 작업** — 한 PR에 기능 하나+테스트 하나. 커밋에 바꾼 규칙·테스트·제약. 유료·구매·증량은 사전 승인(주경님/아루). `dev` 머지 전 12종 0 failed.

## 5. 상세 참조 포인터 (필요할 때만)

| 문서 | 언제 읽나 |
|---|---|
| `docs/CLAUDE-HISTORY.md` | PR1~PR8-b 상세 상수·이력 원문(§0~§16) |
| `docs/GAME-FEEL-AND-UI-GUIDE.md` | 타격감·도트·UI 연출을 만들거나 손볼 때(히트스톱·번쩍임·흔들림·스냅·Godot UI) |
| `docs/PHASE2-CORE-RULES-SPEC.md` | Phase 2 규칙·수치·API 명세 |
| `docs/PR5-BALANCE.md`·`docs/PR6-BALANCE.md` | 8전투 밸런스·강화 비용 근거 |
| `docs/PR4A-BALANCE.md` | 여관·노드·파티 5인·난이도 근거 |

## 6. 커밋 전 체크리스트

- [ ] 11종 0 failed(새 클론은 `--import` 후) · 같은 시드 두 번 결과·로그 동일
- [ ] `data/*.json` 수치·문구, 새 `ui_text` 는 `UI_TEXT_KEYS`, UI 규칙 하드코딩 없음
- [ ] 번들 글리프만 · 회색 Button/Panel·셰이더 없음 · `gl_compatibility`/1280×720
- [ ] Phase 1 동결 파일·1막 클래식 무수정 · 유료/승인 작업 없음
