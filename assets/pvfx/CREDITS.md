# PVFX Foundry CC0 1.0 전투 이펙트 (PR9-a) — 자산 매니페스트

2026-12-21 PR9-a(2라운드 교대 · 전투 연출 강화)에서 넣은 **전투 이펙트 7종**. 전부 **CC0 1.0**(출처 표기 불필요, 수정·재배포·상업 이용 가능)이며 `pvfx.deimos.studio` 공식 Export 탭의 **Godot 4 · Lit · 1×** 프로필로 직접 내려받은 zip 원본을 그대로 풀었다(파일 수정 없음).
(`recipe.json` 의 `revision` 해시가 원본과 동일하면 재현 가능. 다운로드 zip 원본: `work/game-project-01/godot-oddbeat/assets/pvfx/<name>/`)

| 게임 폴더 | 원본 이펙트 | 페이지 | 프레임 · 길이 | 루프 | 해시(revision) | 용도 |
|---|---|---|---|---|---|---|
| `hit-spark/` | Impacts / Hit spark | https://pvfx.deimos.studio/fx/impacts/hit-spark | 64×64 · 8f · 80ms | 없음 | `e3b477530225` | 일반 타격(기본 공격·후속 사격·재공격) 히트 프레임 |
| `crit-hit/` | Impacts / Crit hit | https://pvfx.deimos.studio/fx/impacts/crit-hit | 96×80 · 11f · 70ms | 없음 | `91b3ad7a9934` | 강타·치명타(충전 폭발·스킬) |
| `counter-hit-burst/` | Impacts / Counter hit burst | https://pvfx.deimos.studio/fx/impacts/counter-hit-burst | 96×96 · 10f · 65ms | 없음 | `027cc48755a6` | 반격(강인한 체질 반격)·강한 타격 |
| `magic-circle/` | Arcane / Magic circle summon | https://pvfx.deimos.studio/fx/arcane/magic-circle | 96×64 · 20f · 80ms | 없음 | `d52338db3cee` | 1R 지팡이 마력 충전 표시 |
| `arcane-burst/` | Explosions / Arcane burst | https://pvfx.deimos.studio/fx/explosions/arcane-burst | 72×72 · 20f · 65ms | 없음 | `360acda529bd` | 2R 지팡이 충전 폭발 |
| `healing-circle/` | Holy / Healing circle | https://pvfx.deimos.studio/fx/holy/healing-circle | 96×64 · 20f · 75ms | 루프 | `aab103a8f273` | 회복(생명 감응·성기사) |
| `aegis-ward/` | Holy / Aegis ward | https://pvfx.deimos.studio/fx/holy/aegis-ward | 64×64 · 20f · 75ms | 루프 | `bdf8bf2b2acc` | 보호막(방패 후열 보호·보호막 부여) |

- 각 폴더에는 zip 원본 그대로 `sprite-sheet.png` · `<name>.tres`(Godot 4 `SpriteFrames`, 애니메이션 이름 `default`, 프레임별 duration 보존) · `manifest.json` · `recipe.json` · `IMPORTING.md` 가 있다.
- 라이선스: 사이트 About 문구 "Download CC0 zips for Godot 4, Unity, Phaser, Aseprite, GameMaker, GIF, or WebP" 및 zip 내 라이선스 표기(CC0 1.0). 라이선스 판단은 원문 표기 기준이며 법률 자문이 아니다.
- 코드 사용처: `scripts/ui/phase2_run_board.gd` 의 `PVFX_*` 상수와 `_fx_pvfx()`(히트 프레임 = 이펙트 프레임 동기).
