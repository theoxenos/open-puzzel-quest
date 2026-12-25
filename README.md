# OATHFALL

**A grimdark match-three RPG.** Swap sigils, match three, and shatter your foes with Oathstrikes before the Hollow Crown breaks you.

Built with **Godot 4.8** (GL Compatibility renderer). Everything in this repository is original and runs offline: hand-drawn vector UI, AI-painted backgrounds and portraits in an old-school tabletop fantasy mood, and a fully synthesized dark-fantasy score and SFX set.

![Title screen](screenshots/01_title.png)

## Quick start

```bash
# from this folder
godot --path .            # play
godot --editor --path .   # open in the editor
```

If the `.godot` import cache is ever removed, run `godot --headless --import` once first. The test suite and asset pipelines live under `tools/`.

## How it plays

OATHFALL is **match-three as an RPG boss fight**.

- You and your foe duel on a shared **8×8 board** of six kinds of sigils. Neither side owns the sigils — both of you swap the same pieces.
- On your turn, swap two orthogonally adjacent sigils. A swap is legal only if it forms a line of **3+ matching sigils** — an **Oathline**. Illegal swaps bounce back and do not end your turn.
- A match of 3 is **1 Oathstrike trigger**, 4 is **2**, and 5+ is **3**; a horizontal and a vertical match that cross (an L or T shape) each count separately. Every trigger restores **1 Aether** and triggers your Oathstrike plus hero passives and relics.
- Matched sigils **shatter**, the remaining sigils fall, and new sigils fill the board from above. Cascades of 3+ resolve automatically in waves (**CHAIN ×N**), and every wave's triggers belong to the side whose turn it is — one swap can chain several Oathstrikes.
- The enemy plays the same game: it chooses a legal swap with its AI and collects its own cascades on its turn.
- When it is your turn, **pulsing gold markers** highlight one suggested swap (the AI's recommended pair).
- If the board settles with no legal swaps, the sigils shift and it is redealt automatically.
- Reduce the enemy's HP to zero before they do the same to you.

### Turn flow

1. **Your turn:** gain Aether (and trigger start-of-turn effects), cast any number of abilities you can afford, optionally drink one Healing Draught, then swap two orthogonally adjacent sigils. An illegal swap bounces back and does not end your turn; a legal swap forms an Oathline, resolves with all its cascades, and ends your turn.
2. **Enemy turn:** their Block expires, Blight ticks, their special countdown advances (and fires at zero), then they choose and swap a legal pair using their match-three AI. Their cascades resolve on their turn.
3. Your Block expires at the start of your next turn. Weak, Vulnerable, and Blight tick down as described in the in-game primer.

### Statuses & keywords

| Term | Effect |
|---|---|
| **Block** | Absorbs incoming damage, then expires at the start of that side's next turn. |
| **Weak** | Outgoing Oathstrike and ability damage is reduced by 25% for N turns. |
| **Vulnerable** | Incoming damage is increased by 50% for N turns. |
| **Blight** | At the start of your turn, take N damage (ignores Block), then N decreases by 1. |
| **Oathline** | A line of 3+ matching sigils. 3 = 1 trigger, 4 = 2, 5+ = 3; crossing horizontal and vertical matches each count separately. Shatters after resolving. |
| **Oathstrike** | The effect triggered per Oathline trigger. |
| **Aether** | Spell/ability resource (max 10). Gain 1 per turn; every Oathstrike trigger grants +1. |
| **Suggested swap** | Pulsing gold markers highlight one recommended legal swap at the start of your turn. |
| **Chain** | Automatic cascades after a match resolves, shown as CHAIN ×N; every wave's triggers belong to the side whose turn it is. |

### The three Oathbound

| Hero | Role | HP | Oathstrike | Passive | Abilities |
|---|---|---|---|---|---|
| **Ser Aldric Vane** | Knight of the Ember Watch | 66 | 8 dmg + 3 Block | **Bulwark:** each Oathstrike trigger grants 3 Block. | **Shield Bash** (2): 6 dmg, +8 Block. **Lay on Hands** (3): heal 14. **Iron Vow** (3): +12 Block; next Oathstrike +6 dmg. |
| **Wren Shadowmoor** | Hunter of the Gallowswood | 56 | 10 dmg, ignores Block | **Predator:** Oathstrikes ignore enemy Block. | **Pinning Shot** (2): 8 dmg, +6 Block, 2 Weak for 2 turns. **Hunter's Mark** (2): 2 Vulnerable. **Volley** (2): next Oathstrike triggers one extra time. |
| **Elowen Grimm** | Last Apprentice of the Pyre | 48 | 7 dmg | **Emberheart:** spells deal +2 damage. | **Arcane Bolt** (3): 8 dmg. **Siphon Flame** (2): 4 dmg, heal 4. **Pyre of Judgement** (5): 12 dmg, 2 Vulnerable. |

### The pilgrimage

- **Three acts, branching routes:** each act offers a choice between two encounters, then an elite/boss and a camp. A run is six real battles: **The Ashen Road → The Drowned Marches → The Obsidian Keep**.
- **Enemies:** Grikk the Toll-Taker, Marrow-Eater, Grulnak the Bridge-Tyrant, Sister Mordra, the Barrow Knight, Bolg the Bloated, Cinder-Adept Vey, the Blackguard, and final boss **Malrec, the Hollow King**. Each has its own Oathstrike, telegraphed special with a countdown, portrait, lore, and match-three AI.
- **Camp & merchant:** one free boon per camp (rest for 35% max HP, train for +2 Oathstrike damage, or meditate for +6 max HP), plus two rotating relics, Healing Draughts, and a once-per-camp Tempered Edge (+1 Oathstrike).
- **Rewards & relics:** every victory offers a choice of three relics from a pool of 13, each changing how you play — extra Aether, healing on Oathstrikes, starting Vulnerable, first-Oathstrike double triggers, a one-time survival charm, and more.
- **Levelling:** battles grant XP and gold. Each level grants +7 max HP, +1 Oathstrike damage, and healing.
- **Autosave & retry:** the run autosaves at camp and after every reward. Fallen heroes can retry the battle immediately with their exact pre-battle state, or return to the title and continue from the last save.

### Controls

| Input | Action |
|---|---|
| Mouse | Click one sigil, then click an orthogonally adjacent sigil to swap. Click the same sigil again to deselect. Click abilities, cards, and buttons. |
| Arrow keys / `W` `A` `S` `D` | Move the board cursor. |
| `Space` / `Enter` | Select a sigil, then move the cursor to an adjacent sigil and press again to swap. |
| `1` `2` `3` | Cast the matching ability. |
| `P` | Drink a Healing Draught (once per turn). |
| `H` or `F1` | Open/close the in-game primer. |
| `M` | Toggle sound. |
| `Esc` | Close overlays / back out of dialogs. |
| `1`–`9` on the map | Travel to the numbered available node. |

## Screenshots

| | |
|---|---|
| ![Hero select](screenshots/02_hero_select.png) **Choose your Oathbound** | ![World map](screenshots/03_world_map.png) **The pilgrimage map** |
| ![Battle](screenshots/04_battle.png) **Battle with suggested swap** | ![Oathline](screenshots/05_oathline.png) **An Oathline resolves** |
| ![Rewards](screenshots/06_rewards.png) **Spoils of battle** | ![Camp](screenshots/07_camp.png) **Camp & merchant** |
| ![Final boss](screenshots/08_final_boss.png) **Malrec, the Hollow King** | ![Ending](screenshots/09_ending.png) **Victory epilogue** |
| ![How to play](screenshots/10_how_to_play.png) **The Pilgrim's Primer** | ![Defeat](screenshots/11_defeat.png) **Defeat & retry** |

## Project layout

```
project.godot            Godot 4.8 project config (autoloads: GameData, Audio)
main.tscn                Root scene (Main Control)
scripts/
  main.gd                Screen flow, save/load, reward/camp/ending transitions
  core/
    game_data.gd         Autoload: heroes, abilities, relics, enemies, acts, map graph
    run_state.gd         RunState: HP, XP, gold, relics, potions, route, save dict
    audio_manager.gd     Autoload: music crossfades, pooled SFX, persistent mute
  battle/
    board_logic.gd       8×8 match-3 rules: swaps, Oathlines, shattering, gravity, refill, cascades, reshuffle
    battle_ai.gd         Swap-selection AI for the shared board (depth-1/2 search)
  screens/
    battle_screen.gd     Full combat controller, UI and animations
    map_screen.gd        Illustrated map, nodes, route lines, HUD, info bar
    camp_screen.gd       Camp boons + relic merchant
    reward_screen.gd     Three-card reward picker
    title_screen.gd, hero_select_screen.gd, defeat_screen.gd, ending_screen.gd
  ui/
    grim_ui.gd           Palette, fonts, styleboxes, gradients, bar/button helpers
    grim_sigils.gd       Hand-drawn vector sigils (sigils, crests, relics, icons)
    board_view.gd        Custom-drawn procedural gem board: sigils, cursor, suggested swap, shatters, shake
    ability_button.gd, reward_card.gd, hero_card.gd, map_node_button.gd,
    backdrop.gd, ember_field.gd, sigil_badge.gd, stat_bar.gd, aether_meter.gd,
    ornament.gd, help_overlay.gd
assets/
  art/                   20 painted scenes/portraits (2048×1152 scenes, 1024² portraits)
  audio/                 music/ (4 OGG loops), sfx/ (16 sounds), README.md
  fonts/                 Cinzel, Cinzel Decorative, Crimson Pro + OFL licences
  icon.svg               App icon
screenshots/             Captured from the running game at 1600×900
tools/                   Dev tests and asset generators (not needed to play)
```

## Assets & credits

- **Engine:** [Godot Engine](https://godotengine.org) 4.8, GL Compatibility renderer.
- **Art:** Original AI-generated paintings created for this project (FLUX.1 Krea / Pollinations / Z-Image-Turbo pipelines), chosen for a classic old-school tabletop RPG and grimdark fantasy feel. No third-party characters, logos, or external art are included.
- **All in-game iconography, sigils, crests, UI frames, board, cards, and effects:** drawn procedurally in GDScript (`grim_sigils.gd`, `board_view.gd`, `grim_ui.gd`, etc.).
- **Music & SFX:** 100% original procedural synthesis, generated by `tools/audio/generate_audio.py` (NumPy + ffmpeg). Details and levels are in `assets/audio/README.md`.
- **Fonts:** *Cinzel*, *Cinzel Decorative*, and *Crimson Pro* by their respective authors, licensed under the SIL Open Font License 1.1. Licence texts are in `assets/fonts/OFL-*.txt`.

## Verification & development tools

Run from the project root:

```bash
# 1. Rules + AI unit checks (headless)
godot --headless --path . --script tools/test_logic.gd

# 2. Full end-to-end playthrough using the real screens (headless, ~15s with time scaling)
godot --headless --path . --script tools/e2e_runner.gd
#    -> starts a Knight run, plays real turn cycles, tests defeat+retry, camp boons/purchases,
#       autosave + Continue, all six battles, reward claims, ending, and save cleanup.

# 3. Visual tour producing screenshots (needs a display; writes to /tmp/opencode/shots)
DISPLAY=:1 godot --path . --resolution 1600x900 --audio-driver Dummy --script tools/tour_runner.gd

# 4. Monte-Carlo balance simulation (pure Python 3, mirrors the rules)
python3 tools/balance_sim.py 16
#    Simulates complete runs across all hero and route combinations and reports
#    first-attempt win rates; every battle is retryable in-game.
```

Notes for testers:

- The save file lives at `user://oathfall_save.json`; audio preferences at `user://oathfall_settings.cfg`. Delete the save to see a fresh title menu.
- The E2E and tour harnesses drive the real `Main` scene and real screen transitions; they only shorten waits via `Engine.time_scale` / explicit capture timing.
- Battle AI runs at depth 1 (early foes) to depth 2 (elites and the final boss). It searches legal swaps on the shared 8×8 board and collects cascades on its own turn; the suggested-swap hint shows the AI's recommended pair. Depth-2 search stays fast per turn.

## Design notes

- **Why match-3 + Puzzle Quest:** swapping, matching, cascades, and a shared board are pure match-three; the RPG layer lives in what a completed line *does*, how shattering changes the board, and how Aether converts board success into spells. Every swap reshapes the board for both sides, and cascades can hand either side resources, so each turn has tactical and strategic weight.
- **Readable AI:** enemies never cheat and never see your hand. They evaluate legal swaps on the shared board, prefer matches with more Oathline triggers, and collect every cascade their own swap produces. The suggested-swap markers come from the same recommendation logic.
- **No dead ends:** lost battles can be retried with the exact pre-battle state; the run autosaves between nodes; the title menu offers Continue with the hero, level, and act last reached.
- **Balance:** numbers were checked with the Monte-Carlo simulator in `tools/balance_sim.py`, which mirrors the match-3 rules, AI, relics and the full pilgrimage. A 24-run/path sample (576 runs) clears the run on the first attempt about 94% of the time with the Knight, 99% with the Ranger and 84% with the Sorcerer; Orc Grulnak is the main early wall, and every battle remains retryable in-game. Sorcerer has the highest burst ceiling but the smallest health pool, Knight is the forgiving bulwark, and Ranger is the strongest when played tightly.
