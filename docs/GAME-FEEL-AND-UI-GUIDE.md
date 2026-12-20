# 타격감 · 도트 · UI 알짜 규칙 (참고 가이드)

> `CLAUDE.md` 를 더 키우지 않으려고 따로 둔 **참고 문서**다. 규칙의 최종 기준은 `CLAUDE.md` §4 와 상세 원문 `docs/CLAUDE-HISTORY.md`(특히 §1-10 옛날 노트북 호환 · §10 · §12)이고, 이 문서는 새 연출·UI 를 만들거나 손볼 때 **수치의 출발점**만 준다. 값이 다르면 `CLAUDE.md`·`docs/CLAUDE-HISTORY.md` 가 이긴다. **이 문서 때문에 게임 코드·테스트를 바꾸지 않는다.**

## 1. 히트스톱 (hitstop) — 타격 순간 멈춤

| 등급 | 정지 시간 (60fps) | 이 프로젝트 현재 |
|---|---|---|
| 약한 타격 | 16~33ms (1~2프레임) | 생략 가능 |
| 보통 타격 | 50~80ms (3~5프레임) | `HITSTOP_SEC` 0.05초 |
| 강타 | 100~167ms (6~10프레임) | 0.05초 + 줌·흔들림 (`_request_hitstop()`) |
| 치명타·처치 | 133~250ms (8~15프레임) | 쓰지 않음 → 0.15초가 상한 |

- **`Engine.time_scale = 0` 금지!** 애니메이션 시간이 깨진다. 이 프로젝트는 `Engine.time_scale` 자체를 쓰지 않는다 — `phase2_run_board.gd` 의 `hitstop_left` 가 `_acc` 누적만 멈춘다(논리 틱 `advance_ticks(n)` 은 영향 없음 → 결정론 보존).
- 한 타격에 한 번, 최소 간격 `HITSTOP_GAP_SEC` 0.25초, 4배속 이상은 절반(`HITSTOP_FAST_SPEED`).
- 멈춘 동안에도 흔들림·파티클·떠오르는 글자는 실시간으로 진행. 0.15초를 넘기면 입력이 늦어 보인다.

## 2. 피격 하얀 번쩍임 (색 플래시)

- 참고 수치: **2~3프레임 = 60~120ms**, 맞은 쪽이 하얗게(또는 팔레트색으로) 한 번.
- 구현: 셰이더 `_FlashColor` 알파 1→0 감쇠, 또는 스프라이트 `modulate`/`self_modulate` 를 60~120ms 짧게.
- 이 프로젝트: 2막은 **셰이더 금지**(Tween·Line2D·Polygon2D 만) — 짧은 Tween 으로 색·알파만. 1막 `_hit_juice()` 흰 번쩍임은 알파 ≤0.10(`FLASH_ALPHA`)이 상한(`CLAUDE-HISTORY.md` §1-10).
- 큰 섬광은 초당 3회 이하(WCAG 2.3.1). 더 큰 피드백은 번쩍임 대신 색 틴트로.

## 3. 화면 흔들림 (screen shake)

- 감쇠는 **제곱**: `offset = intensity * (1 - t/d)^2` — 선형보다 훅 끊어져 "타격"답다. 또는 trauma 모델(`trauma += 0.15 약 ~ 0.8 강`, 초당 1.0~1.5 감소, `offset = max_offset * trauma^2 * noise(t)`). 매 프레임 `rand()` 금지(정전기처럼 떨림) — 사인 합성.
- **공격 방향 흔들림 우선**: 공격 방향 축을 따라 밀었다 복원(현재 강타가 이 방식).

| 등급 | 진폭 | 시간 | 이 프로젝트 현재 |
|---|---|---|---|
| 일반 타격 | 1~3px | 100~300ms | 1막 2~4px · 0.1초 (`SHAKE_PX_LIGHT/HEAVY`, `SHAKE_SEC`) |
| 강타 | 4~8px | 100~300ms | 2막 ±6px · 5스텝 · 0.18초 · 최소 간격 0.3초 (`HEAVY_SHAKE_PX`, `HEAVY_FX_GAP_SEC`) |
| 보스·지진 | 10px+ | 500~1000ms | 미사용 — §1-10 상한 밖이라 넣지 않는다 |

- 끝나면 **정확히 원점(`Vector2.ZERO`)** 복원. 흔들림은 전장 래퍼(`_battle_fx_root`)에만 — 타일·충돌체를 흔들지 않는다. UI·상단 바는 밖.
- 이 이상 강하게·길게 만들지 않는다(`CLAUDE-HISTORY.md` §1-10·§12 예외). `intensity` 는 한 줄 상수로 끌 수 있게.

## 4. 도트 떨림 방지 (정수 좌표 스냅)

- 파티클·움직이는 스프라이트·이펙트는 **그릴 때 좌표를 정수로**: `Vector2(roundf(p.x), roundf(p.y))`. 반픽셀에 걸리면 픽셀 아트가 깜빡이거나 뿌옇다.
- 논리 좌표(타일·판정)는 실수 그대로 두고, **화면에 그릴 때만** 스냅한다.
- 비정수 스케일(`P2_SPRITE_SCALE` 1.16)을 쓰는 Tween 도 끝값은 정확히 복원: `scale 1` · `position 0` · `rotation 0` (`_reset_motion()`).
- 파티클은 `CPUParticles2D` 작은 점만, 동시 `PARTICLE_CAP` 8개 이하, 캐릭터·글자 뒤에.

## 5. 다키스트식 타격감 8요소 체크리스트

| # | 요소 | 이 프로젝트 현재 |
|---|---|---|
| 1 | 스쿼시/스트레치 | `UnitView.play_punch()` 1.08배, `_reset_motion()` 로 복원 |
| 2 | 히트스톱 | `_request_hitstop()` 0.05초 (4× 배속 절반) |
| 3 | 색 플래시 | 1막 흰 번쩍임 α ≤0.10 · 2막은 붉은 틴트·흐림만 |
| 4 | 파티클 | `_fx_layer` 안 작은 점 ≤8개, 힐러 치유 5개 |
| 5 | 화면 흔들림 | 강타만 ±6px, 공격 방향 축 |
| 6 | 사운드 | `AudioManager` 효과음 12종, 최소 간격·동시 6음 제한 |
| 7 | 잔상/트레일 | 돌진 잔상 2장, α 0.28 · 0.2초 (`AFTERIMAGE_*`) |
| 8 | 지속 흔적 | 미사용 — 넣는다면 아래 상한과 0.8초 정리 안에 |

- **하나만 쓰면 밋밋하다.** 작은 것 2~3개를 겹치고, 무거운 것(흔들림·줌·긴 히트스톱)은 강타에만 얹는다. 강타 판정은 순수 연출: 특수 공격 · HP 0(처치) · 대상 최대 HP 의 `HEAVY_HP_PCT` 20% 이상.
- **웹 발열 방지 · `_fx_layer` 상한 준수**: 이펙트 노드는 전부 `_fx_layer` 에만 붙이고 `FX_NODE_CAP` 48 / `FX_HARD_CAP` 64 / `PARTICLE_CAP` 8, 0.1~0.8초 안에 `queue_free`, 화면 전환·`apply_result` 때 `_clear_fx()`. 셰이더·고밀도 파티클·`Engine.time_scale` 금지.
- 판정 아님: 규칙·틱·RNG·`get_result()`·로그는 읽기만 한다. 1막 클래식(`battle_board.gd`·`UnitView` 기본)은 PR6 처럼 건드리지 않는다.

## 6. Godot 4 UI — 기본 컨트롤 주의

- **기본 Button/Panel 회색 테마를 쓰지 않는다.** 버튼은 `_button` → `_style_button`, 카드는 `_panel`, 바는 `_bar` (청동 테마). `Button.new()` 직접 생성 금지(예외: 카드 전체 투명 선택 버튼 `_style_card_button`).
- 테마는 상속이 기본 — 한 곳(루트 Control)에 두고 `add_theme_*_override` 는 예외에만. 노드별 오버라이드가 많아지면 한꺼번에 바꾸기 어려워진다.
- 컨테이너(`VBox/HBox/Grid/Margin`) 안 자식의 `position`·`anchor` 는 컨테이너가 덮어쓴다. 펀치·흔들림 Tween 은 컨테이너 자식이 아니라 연출 레이어/시각 전용 래퍼에 건다.
- 보이지 않는 전면 패널이 클릭을 삼키지 않게 장식 패널·오버레이 루트는 `mouse_filter = MOUSE_FILTER_IGNORE` (예: `_fx_layer`).
- `project.godot` 고정값: `1280×720`, `stretch/mode=canvas_items`, `aspect=keep`, `gl_compatibility`. 레이아웃 계약(버튼 y·높이·카드 행)은 `CLAUDE-HISTORY.md` §10·§12 수치 유지.
- 확인: `tests/*_test.gd` 헤드리스 0 failed. 헤드리스는 폰트 줄 높이가 ×3 로 측정되니 레이아웃 검사는 `want_size`·상수로, 실제 그림은 `xvfb-run` 캡처로 본다. 포커스·게임패드 내비게이션은 범위 밖(마우스·터치).

## 7. 출처 · 라이선스 · 되돌리기

- 수치 출처(이 게임용으로 다시 쓴 한국어 요약): Vlambeer "The Art of Screenshake" · `claude-dev-suite/claude-dev-suite` `skills/gamedev/2d-art/vfx-2d/SKILL.md` (MIT) · `gamedev-skills/awesome-gamedev-agent-skills` `godot-ui-control` · `game-feel` (Apache-2.0) · `Dennishagstrom/godot-claude-kit` (MIT, `CLAUDE.md` 슬림 유지 원칙).
- **언제든 끌 수 있다**: 참고 문서일 뿐이다. 이 파일과 `CLAUDE.md` §5 포인터 표의 한 줄만 지우면 코드 무변경 그대로 원래처럼 돌아간다.
