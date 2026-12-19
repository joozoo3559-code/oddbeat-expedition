# 서리 고개 기본 오디오 (CC0 1.0) — 자산 매니페스트

2026-12-19 7차 작업에서 넣은 **임시 기본 사운드** 9개. 전부 **CC0 1.0**(출처 표기 불필요, 수정·재배포·상업 이용 가능) 파일만 골랐다.
(CC-BY 3개 파일은 크레딧 표기가 필요해 제외했다. 원본 후보·검수 기록: `work/game-project-01/audio-candidates/INDEX.md`)

| 게임 파일 | 원본 후보 파일 | 길이 | 출처(원본 페이지) | 라이선스 |
|---|---|---:|---|---|
| `bgm_frost_pass.ogg` | `01_BGM/ARU_01_snow_stage_mintodog_cc0.ogg` | 62.2초 | MintoDog — Snow Stage (OpenGameArt) https://opengameart.org/content/snow-stage | CC0 1.0 |
| `sfx_sword.wav` | `02_SFX_sword/ARU_06_retro_sword_hit_8bit.wav` | 0.11초 | SubspaceAudio (Juhani Junkala) — 512 Sound Effects (8-bit style) https://opengameart.org/content/512-sound-effects-8-bit-style | CC0 1.0 |
| `sfx_bow.wav` | `03_SFX_bow/ARU_04_arrow_whoosh_tinysized.wav` | 0.48초 | Vehicle — Fantasy Sound Effects (Tinysized SFX) https://opengameart.org/content/fantasy-sound-effects-tinysized-sfx | CC0 1.0 |
| `sfx_magic.wav` | `04_SFX_magic/ARU_07_ice_spell_impact_1_lentikula.wav` | 2.43초 | untamedpixels — 150 Combat Sound Effects ( Ice Spell Impact 1 / lentikula ) https://opengameart.org/content/150-combat-sound-effects | CC0 1.0 |
| `sfx_chain.wav` | `05_SFX_chain_relay/ARU_01_powerup_01_8bit.wav` | 0.84초 | SubspaceAudio (Juhani Junkala) — 512 Sound Effects (8-bit style) https://opengameart.org/content/512-sound-effects-8-bit-style | CC0 1.0 |
| `sfx_shield.ogg` | `06_SFX_hit_shield/ARU_06_shield_block_starninjas.ogg` | 0.81초 | StarNinjas — 10 Impact/Shield Blocks https://opengameart.org/content/10-impactshield-blocks | CC0 1.0 |
| `sfx_win.wav` | `07_SFX_jingles/ARU_01_win_fanfare_1_8bit.wav` | 0.52초 | SubspaceAudio (Juhani Junkala) — 512 Sound Effects (8-bit style) https://opengameart.org/content/512-sound-effects-8-bit-style | CC0 1.0 |
| `sfx_lose.wav` | `07_SFX_jingles/ARU_06_lose_game_over_chiptune.wav` | 3.66초 | FrogPog — Chiptune SFX Pack https://opengameart.org/content/chiptune-sfx-pack | CC0 1.0 |
| `sfx_click.ogg` | `08_SFX_ui_swap/ARU_01_click_kenney_1.ogg` | 0.09초 | Kenney — UI Audio https://kenney.nl/assets/ui-audio | CC0 1.0 |

- 소리는 아무도 귀를 들어보고 고른 것이 아니라 파일 설명·길이 기준으로 고른 임시본이다. 마음에 안 들면 **같은 파일 이름으로 교체**하면 된다(코드 수정 불필요).
- 라이선스 판단은 각 원문 페이지 표기를 기준으로 한 것이며 법률 자문이 아니다.

---

# PR4b 추가 효과음 4종 (CC0 1.0) — 2026-12-19

여관 상점·전투 연출용으로 넣은 효과음 4개. 전부 **CC0 1.0**(출처 표기 불필요, 수정·재배포·상업 이용 가능).
(원본 후보·검수 기록: `work/game-project-01/audio-candidates-pr4/INDEX.md` · 원본 파일명 매핑은 아래 표 그대로)

| 게임 파일 | 원본 후보 파일 | 길이 | 출처(원본 페이지) | 라이선스 |
|---|---|---:|---|---|
| `sfx_coin_sell.ogg` | `01_coin_sell/MU_handleCoins.ogg` | 0.85초 | Kenney — RPG Audio (`handleCoins`) https://kenney.nl/assets/rpg-audio | CC0 1.0 |
| `sfx_reroll_shuffle.ogg` | `02_reroll_shuffle/MU_cardSlide1.ogg` | 0.60초 | Kenney — Casino Audio (`cardSlide1`) https://kenney.nl/assets/casino-audio | CC0 1.0 |
| `sfx_jackpot_chime.ogg` | `03_jackpot_chime/MU_jingles_STEEL00.ogg` | 0.93초 | Kenney — Music Jingles (`jingles_STEEL00`, Steel) https://kenney.nl/assets/music-jingles | CC0 1.0 |
| `sfx_heal_cast.wav` | `04_heal_cast/ARU_spritepilot_heal.wav` | 1.90초 | SpritePilot — Free Magic and Spell Sound Effects (`Heal`) https://spritepilot.com/free-game-assets/sound-effects/magic | CC0 1.0 |

- 소리는 아무도 귀를 들어보고 고른 것이 아니라 파일 설명·길이 기준으로 고른 임시본이다. 마음에 안 들면 **같은 파일 이름으로 교체**하면 된다(코드 수정 불필요).
- 어떤 효과음인지: `sfx_coin_sell` = 전리품 판매 "동전 짤랑" / `sfx_reroll_shuffle` = 여관 동료 리롤 "카드 넘김" / `sfx_jackpot_chime` = `잭팟!` 후보 등장 "차임" / `sfx_heal_cast` = 힐러 치유 "맑은 회복음". 매핑은 `scripts/ui/audio_manager.gd` 의 `SFX_FILES`.
- 라이선스 판단은 각 원문 페이지 표기를 기준으로 한 것이며 법률 자문이 아니다.
