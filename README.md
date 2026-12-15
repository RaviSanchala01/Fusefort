# Fuse Fort: Merge Defense

Snug Puzzle Studio · Godot 4.8 · Android portrait · package `com.snugpuzzle.fusefort` · Live Ops id `fusefort`

Monsters walk around the edge of the board. Summon random units from your 4-card deck with mana,
**fuse two identical units** (same type + same stars) into a stronger one, spend gold on POWER
upgrades or a GAMBLE, and pick a roguelike perk every 4 waves. Don't let them reach the fort.

## The game
- **6 units:** Archer (fast), Frost (slows), Mage (magic, hits the toughest), Bomb (area), Storm (chain lightning, unlocks at stage 5), Venom (poison, unlocks at stage 11). Up to 7 stars.
- **6 monsters:** grunt, runner, brute, shield (armour halves physical damage), mini-boss, boss (reaching the fort = defeat).
- **40 stages in 4 worlds**, boss every 5th stage, 6-12 waves, 1-3 stars by hearts lost.
- **Meta:** card levels 1-12 (cards from chests + coins), deck of 4, chests (wood / silver / gold / epic).
- **Retention:** daily challenge with a modifier + streak gems (3/7/14/30 days), 7-day login calendar, free Silver Chest every 4 h, win streak bonus, video chest 3×/day.
- **Money:** interstitial between battles (from battle 3), rewarded videos (revive, x2 coins, +100 mana, free chest, free coins, x2 login), banner on menus, IAP (VIP No-Ads, Starter Pack, 3 gem packs), gem sinks (chests, revive, coins).
- **Review prompt** after the 3rd won battle with 2+ stars, then every 5 wins, instead of the ad.

## Run the tests
```bash
godot --headless --path . -- --selftest --offline           # rules, bot balance, economy, Live Ops, full UI run
godot --headless --path . res://tests/Balance.tscn -- --levels=4 --from=1 --to=40 --runs=3   # bot vs every stage
godot --headless --path . res://tests/Cliff.tscn             # strongest HP the bot survives per card level
```
Screenshots: `xvfb-run godot --path . --rendering-driver opengl3 --resolution 540x960 -- --selftest --offline --shots=/abs/dir`

## Difficulty
`Defs.stage_hp_mult()`: stages 1-8 are beatable with starter cards. After that each stage expects
about +1 card level every 3.6 stages (level 4 at stage 19, 7 at stage 30, 10 at stage 40). Bot results
(3 runs per stage): level-1 cards hit a wall at the stage 15/20 bosses, level 4 reaches ~stage 29,
level 7 ~stage 39, level 10 clears everything. Live tuning: `difficulty.multiplier`, `fusefort.stageHpStep`.

## Art swap
Everything is drawn in code. Drop PNGs to replace it, no code change:
`assets/sprites/units/<archer|frost|mage|bomb|storm|venom>.png`, `assets/sprites/enemies/<grunt|runner|brute|shield|miniboss|boss>.png`,
`assets/sprites/icons/chest_<wood|silver|gold|epic>.png` and any icon name (`coin`, `gem`, `heart`, `mana`…).
Launcher icons: `tools/IconMaker.tscn` (renders `assets/icon/*`).

## Build
GitHub Actions (public repo → free): every push to `main` builds a debug APK →
**https://github.com/RaviSanchala01/Fusefort/releases/tag/test-build**. See `docs/STUDIO_KIT.md` for ads/IAP/Firebase/Live Ops status.
