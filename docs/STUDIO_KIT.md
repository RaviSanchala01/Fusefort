# Fuse Fort Studio Kit status

| Must-have | Status | Where |
|---|---|---|
| Review prompt | ✅ Own 5-star pre-prompt: 4-5 → Google Play, 1-3 → feedback email. After the **3rd won battle** with ≥2 stars, then every 5 wins, never after a loss, shown **instead of** the full-screen ad | `Studio.should_ask_review`, `Main.show_review_prompt`, `BattleScreen._after_battle` |
| Ads | ✅ Real AdMob on Android (Poing Studios plugin 5.1), copied from BrainQuest: GDPR consent, banner (menus only, from battle 3), interstitial between battles (from battle 3, gap ≥60 s, ≤40/day, payers/VIP ad-free), rewarded (revive, x2 coins, +100 mana once per battle, free Silver Chest 3×/day, free coins, x2 login), app open (after 4 h away). ⏳ **Google test ad units** until real IDs go into `REAL_UNITS` in `scripts/studio/AdMobAds.gd` and the app ID into `project.godot` → `[admob] general/android/app_id` | `Studio.gd`, `scripts/studio/AdMobAds.gd` |
| In-app purchases | ✅ `remove_ads` $2.99, `starter_pack` $1.99 (Epic Chest + 250 gems + 3,000 coins, one time), `gems_small` 120 / `gems_medium` 650 / `gems_large` 1,400. Gem sinks: Gold Chest 120, Epic Chest 300, revive 25, coin packs. ⏳ Test-purchase screen until the Play Billing plugin is added | `Studio.purchase`, `ShopScreen.gd` |
| Firebase A/B testing | ✅ Live Ops `abKeys` step + `Studio.set_remote_config()`; self-test covers it. ⏳ Needs the Firebase plugin. First test ideas: `fusefort.summonCostStep` 5 vs 4, `fusefort.gambleChance` 0.5 vs 0.4, `ads.interstitial.startLevel` 3 vs 5 | `LiveOps.resolve`, `Studio.firebase_remote_value` |
| Daily challenge + rewards | ✅ Daily Challenge (same for everyone, 4 rotating modifiers, boss), streak gems on days 3/7/14/30, 7-day login calendar (day 7 = Gold Chest), free chest every 4 h, win streak bonus, video chest | `GameManager.gd`, `HomeScreen.gd` |
| Snug Live Ops | ✅ Client, resolver, cache, 5 s timeout, kill switch, maintenance / update / announcement, build stamp in Settings. ⏳ Add the card below to the dashboard | `autoload/LiveOps.gd` |

## Plugins still to add (same as BrainQuest)
Search `PLUGIN:` in `autoload/Studio.gd`: Play Billing, in-app review, Firebase Analytics + Remote Config.

## Live Ops dashboard entry (`snug-liveops` → `src/lib/blueprint/games.ts`)
```ts
{
  id: "fusefort",
  name: "Fuse Fort: Merge Defense",
  family: "B",
  packageName: "com.snugpuzzle.fusefort",
  status: "built",
  tagline: "Merge units, stop the monster waves",
  color: "#2EE6A6",
  repo: "RaviSanchala01/Fusefort",
  connected: ["liveops.*", "maintenance.*", "update.*", "announce.*", "ads.interstitial.*", "ads.graceLevels",
    "ads.payersNoInterstitials", "ads.rewardedResetsTimer", "ads.rewarded.*", "ads.banner.*", "ads.appOpen.*",
    "economy.coinsPerWin", "economy.coinsPerStar", "economy.videoCoins", "shop.removeAdsProductId",
    "shop.notEnoughCoinsOpensShop", "shop.starterPack.enabled", "features.dailyChallenge", "features.loginCalendar",
    "daily.reward", "streak.rewards", "login.rewards", "rewards.doubleWithVideo", "rating.*", "difficulty.multiplier",
    "fusefort.*"],
  defaults: { "rating.firstLevel": 3, "rating.every": 5, "ads.interstitial.startLevel": 3, "ads.graceLevels": 2,
    "ads.banner.startLevel": 3, "ads.appOpen.startLevel": 4, "economy.coinsPerWin": 40, "economy.coinsPerStar": 10,
    "economy.videoCoins": 120, "daily.reward": 150, "streak.rewards": [100, 300, 700, 1500],
    "login.rewards": [60, 80, 100, 130, 160, 200, 300] },
  extras: [{ id: "fusefort", title: "Fuse Fort battle", description: "Mana, gold, gamble, hearts, difficulty and chests",
    params: [
      p("fusefort.startMana", "Starting mana", "int", 100, "P1", ["retention"], { min: 40, max: 300 }),
      p("fusefort.summonBaseCost", "First summon cost (mana)", "int", 10, "P1", ["retention"], { min: 5, max: 40 }),
      p("fusefort.summonCostStep", "Summon cost increase per summon", "int", 5, "P1", ["retention"], { min: 1, max: 20, abTestable: true }),
      p("fusefort.waveGold", "Gold per cleared wave (base)", "int", 20, "P1", ["retention"], { min: 5, max: 80 }),
      p("fusefort.gambleCost", "Gamble price (gold)", "int", 50, "P2", ["retention"], { min: 10, max: 200 }),
      p("fusefort.gambleChance", "Gamble success chance", "number", 0.5, "P2", ["retention"], { min: 0.1, max: 0.9, step: 0.05, abTestable: true }),
      p("fusefort.hearts", "Hearts per battle", "int", 20, "P1", ["retention"], { min: 5, max: 40 }),
      p("fusefort.stageHpStep", "Difficulty growth per card level", "number", 0.15, "P1", ["retention", "purchases"], { min: 0.05, max: 0.3, step: 0.01 }),
      p("fusefort.freeChestHours", "Free chest every (hours)", "number", 4, "P1", ["retention"], { min: 1, max: 24 }),
      p("fusefort.adChestsPerDay", "Video chests per day", "int", 3, "P1", ["ads"], { min: 0, max: 10 }),
      p("fusefort.reviveGemPrice", "Revive price (gems)", "int", 25, "P1", ["purchases"], { min: 5, max: 100 }),
      p("fusefort.manaVideoAmount", "Mana from the in-battle video", "int", 100, "P1", ["ads"], { min: 20, max: 300 }),
    ] }],
}
```
Check `difficulty.multiplier`, `shop.starterPack.enabled` and the `announce.*` names against the blueprint; if a shared key doesn't exist yet, add it there first.
Built-in defaults live in `LiveOps.DEFAULTS` and must match.
