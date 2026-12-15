extends Node
## Player progress for Fuse Fort: currencies, unit cards + deck, stages, chests,
## daily challenge, login calendar, free chest timer and the JSON save.

signal currency_changed
signal progress_changed
signal settings_changed

const SAVE_PATH := "user://save_data.json"
const SAVE_VERSION := 1
const START_COINS := 200
const START_GEMS := 30

# --- Saved state -----------------------------------------------------------
var coins: int = START_COINS
var gems: int = START_GEMS
var cards: Dictionary = {}               # type -> {"level", "copies", "unlocked"}
var deck: Array = ["archer", "frost", "mage", "bomb"]
var stage_stars: Dictionary = {}         # "1" -> 3
var unlocked_stage: int = 1
var win_streak: int = 0
var sound_on: bool = true
var no_ads: bool = false
var is_payer: bool = false
var starter_bought: bool = false
var rated: bool = false
var first_play_unix: int = 0
var levels_played: int = 0               # battles WON (ad + review pacing, Live Ops engagement)
var battles_played: int = 0
var losses_in_row: int = 0
var tutorial_done: bool = false
var free_chest_at: int = 0               # unix time when the free chest is ready
var daily: Dictionary = {"last_done": "", "streak": 0, "best": 0}
var login: Dictionary = {"last_date": "", "day": 0}
var stats: Dictionary = {"kills": 0, "merges": 0, "best_star": 1, "wins": 0, "losses": 0, "chests": 0, "daily_wins": 0}

var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	_init_cards()
	load_game()
	if first_play_unix == 0:
		first_play_unix = now()
		free_chest_at = now()     # first free chest is ready straight away
		save_game()


func now() -> int:
	return int(Time.get_unix_time_from_system())


func _init_cards() -> void:
	for t in Defs.UNIT_ORDER:
		if not cards.has(t):
			cards[t] = {"level": 1, "copies": 0, "unlocked": Defs.STARTER_UNITS.has(t)}


# --- Cards + deck ----------------------------------------------------------
func card_level(t: String) -> int:
	return int(cards.get(t, {}).get("level", 1))


func card_copies(t: String) -> int:
	return int(cards.get(t, {}).get("copies", 0))


func is_unlocked(t: String) -> bool:
	return bool(cards.get(t, {}).get("unlocked", false))


func unlocked_units() -> Array:
	var out := []
	for t in Defs.UNIT_ORDER:
		if is_unlocked(t):
			out.append(t)
	return out


func card_levels() -> Dictionary:
	var d := {}
	for t in Defs.UNIT_ORDER:
		d[t] = card_level(t)
	return d


func upgrade_need(t: String) -> Dictionary:
	var lv := card_level(t)
	if lv >= Defs.MAX_CARD_LEVEL:
		return {}
	return {"copies": Defs.CARD_COPIES[lv], "coins": Defs.CARD_COINS[lv]}


func can_upgrade_card(t: String) -> bool:
	var need := upgrade_need(t)
	return is_unlocked(t) and not need.is_empty() and card_copies(t) >= int(need["copies"]) and coins >= int(need["coins"])


func upgrade_card(t: String) -> bool:
	if not can_upgrade_card(t):
		return false
	var need := upgrade_need(t)
	coins -= int(need["coins"])
	cards[t]["copies"] = card_copies(t) - int(need["copies"])
	cards[t]["level"] = card_level(t) + 1
	save_game()
	currency_changed.emit()
	progress_changed.emit()
	Studio.log_event("card_upgrade", {"unit": t, "level": card_level(t)})
	return true


## Any card that can be upgraded right now (for the red dot on the Deck tab).
func any_upgrade_ready() -> bool:
	for t in Defs.UNIT_ORDER:
		if can_upgrade_card(t):
			return true
	return false


func set_deck_slot(slot: int, t: String) -> void:
	if not is_unlocked(t) or slot < 0 or slot >= 4:
		return
	var old: String = deck[slot]
	var j := deck.find(t)
	if j >= 0:
		deck[j] = old
	deck[slot] = t
	save_game()
	progress_changed.emit()


# --- Chests -----------------------------------------------------------------
## Opens a chest and grants it. Returns {"kind", "coins", "gems", "copies": {type: n}}.
func open_chest(kind: String) -> Dictionary:
	var c: Dictionary = Defs.CHESTS[kind]
	var pool := unlocked_units()
	var total := int(c["copies"])
	var stacks := mini(pool.size(), 2 if kind == "wood" else 3)
	var copies := {}
	pool.shuffle()
	var left := total
	for i in stacks:
		var n := left if i == stacks - 1 else int(round(total * rng.randf_range(0.25, 0.45)))
		n = clampi(n, 1, left)
		left -= n
		copies[pool[i]] = int(copies.get(pool[i], 0)) + n
		if left <= 0:
			break
	var coin_amt := int(round(int(c["coins"]) * rng.randf_range(0.85, 1.2)))
	for t in copies:
		cards[t]["copies"] = card_copies(t) + int(copies[t])
	coins += coin_amt
	gems += int(c["gems"])
	stats["chests"] = int(stats.get("chests", 0)) + 1
	save_game()
	currency_changed.emit()
	progress_changed.emit()
	Studio.log_event("chest_open", {"kind": kind})
	return {"kind": kind, "coins": coin_amt, "gems": int(c["gems"]), "copies": copies}


func free_chest_ready() -> bool:
	return now() >= free_chest_at


func free_chest_seconds_left() -> int:
	return maxi(0, free_chest_at - now())


func claim_free_chest() -> Dictionary:
	if not free_chest_ready():
		return {}
	free_chest_at = now() + int(LiveOps.get_float("fusefort.freeChestHours", 4.0) * 3600.0)
	return open_chest("silver")


func ad_chests_left() -> int:
	if stats.get("ad_chest_date", "") != today():
		return LiveOps.get_int("fusefort.adChestsPerDay", 3)
	return maxi(0, LiveOps.get_int("fusefort.adChestsPerDay", 3) - int(stats.get("ad_chest_count", 0)))


func claim_ad_chest() -> Dictionary:
	if stats.get("ad_chest_date", "") != today():
		stats["ad_chest_date"] = today()
		stats["ad_chest_count"] = 0
	stats["ad_chest_count"] = int(stats.get("ad_chest_count", 0)) + 1
	return open_chest("silver")


func buy_chest_with_gems(kind: String) -> Dictionary:
	var price := int(Defs.CHEST_GEM_PRICE.get(kind, 0))
	if price <= 0 or not spend_gems(price):
		return {}
	return open_chest(kind)


# --- Stages -----------------------------------------------------------------
func stars_for(stage: int) -> int:
	return int(stage_stars.get(str(stage), 0))


func total_stars() -> int:
	var t := 0
	for k in stage_stars:
		t += int(stage_stars[k])
	return t


func highest_cleared() -> int:
	return unlocked_stage - 1


func next_stage() -> int:
	return mini(unlocked_stage, Defs.STAGE_COUNT)


func stage_info(stage: int) -> Dictionary:
	return Defs.stage_info(stage)


## Daily challenge: same for everybody on a UTC day.
func daily_info() -> Dictionary:
	var dn := _day_number(today())
	var stage := clampi(highest_cleared(), 3, Defs.STAGE_COUNT)
	var inf := Defs.stage_info(stage)
	inf["waves"] = 12
	inf["boss"] = true
	inf["modifier"] = Defs.MODIFIER_ORDER[posmod(dn, Defs.MODIFIER_ORDER.size())]
	inf["daily"] = true
	inf["seed"] = dn * 7919 + 17
	return inf


## Applies the end of a battle. Returns reward info for the result screen.
func finish_battle(inf: Dictionary, won: bool, stars: int, battle_stats: Dictionary) -> Dictionary:
	battles_played += 1
	stats["kills"] = int(stats.get("kills", 0)) + int(battle_stats.get("kills", 0))
	stats["merges"] = int(stats.get("merges", 0)) + int(battle_stats.get("merges", 0))
	stats["best_star"] = maxi(int(stats.get("best_star", 1)), int(battle_stats.get("best_star", 1)))
	var stage := int(inf.get("stage", 1))
	var is_daily := bool(inf.get("daily", false))
	var res := {"won": won, "coins": 0, "gems": 0, "chest": "", "first_clear": false, "unlocked": "", "streak_bonus": 0, "stars": stars}
	if not won:
		losses_in_row += 1
		win_streak = 0
		stats["losses"] = int(stats.get("losses", 0)) + 1
		res["coins"] = 10 + 2 * int(battle_stats.get("wave", 0))
		coins += int(res["coins"])
		save_game()
		currency_changed.emit()
		return res
	levels_played += 1
	losses_in_row = 0
	win_streak += 1
	stats["wins"] = int(stats.get("wins", 0)) + 1
	if is_daily and is_daily_done():
		res["coins"] = 40      # replaying today's challenge: small reward only
		res["chest"] = "wood"
	elif is_daily:
		res["coins"] = LiveOps.get_int("daily.reward", 150)
		res["chest"] = "gold"
		var sb := _complete_daily()
		res["streak_bonus"] = sb
		res["coins"] = int(res["coins"]) + sb
		stats["daily_wins"] = int(stats.get("daily_wins", 0)) + 1
	else:
		var first := stars_for(stage) == 0
		res["first_clear"] = first
		var base := LiveOps.get_int("economy.coinsPerWin", 40) + 12 * stage + stars * LiveOps.get_int("economy.coinsPerStar", 10)
		res["coins"] = base if first else int(base * 0.5)
		res["chest"] = ("gold" if Defs.is_boss_stage(stage) else "silver") if first else "wood"
		if stars > stars_for(stage):
			stage_stars[str(stage)] = stars
		if stage >= unlocked_stage:
			unlocked_stage = mini(stage + 1, Defs.STAGE_COUNT + 1)
		for t in Defs.UNLOCK_AT:
			if stage == int(Defs.UNLOCK_AT[t]) and not is_unlocked(t):
				cards[t]["unlocked"] = true
				res["unlocked"] = t
		if first and Defs.is_boss_stage(stage):
			res["gems"] = 10
	# win-streak bonus coins (the 🔥 counter)
	if win_streak >= 3:
		res["coins"] = int(res["coins"]) + 5 * mini(win_streak, 10)
	coins += int(res["coins"])
	gems += int(res["gems"])
	save_game()
	currency_changed.emit()
	progress_changed.emit()
	return res


# --- Currency ---------------------------------------------------------------
func add_coins(n: int) -> void:
	coins += n
	save_game()
	currency_changed.emit()


func spend_coins(n: int) -> bool:
	if coins < n:
		return false
	coins -= n
	save_game()
	currency_changed.emit()
	return true


func add_gems(n: int) -> void:
	gems += n
	save_game()
	currency_changed.emit()


func spend_gems(n: int) -> bool:
	if gems < n:
		return false
	gems -= n
	save_game()
	currency_changed.emit()
	return true


func set_sound(on: bool) -> void:
	sound_on = on
	save_game()
	settings_changed.emit()


func mark_payer() -> void:
	is_payer = true
	save_game()
	LiveOps.recompute()


# --- Dates / engagement -----------------------------------------------------
func today() -> String:
	return Time.get_date_string_from_system(true)  # UTC, matches Live Ops schedules


func _day_number(date: String) -> int:
	if date == "":
		return -99999
	return int(Time.get_unix_time_from_datetime_string(date + "T00:00:00") / 86400)


func install_days() -> int:
	return int((Time.get_unix_time_from_system() - first_play_unix) / 86400.0)


func engagement() -> String:
	var per_day := float(battles_played) / float(maxi(1, install_days() + 1))
	if per_day < 3.0:
		return "light"
	if per_day >= 15.0:
		return "heavy"
	return "normal"


# --- Daily challenge (studio rule) -------------------------------------------
func is_daily_done() -> bool:
	return daily.get("last_done", "") == today()


func daily_streak() -> int:
	var gap := _day_number(today()) - _day_number(daily.get("last_done", ""))
	return int(daily.get("streak", 0)) if gap <= 1 else 0


func _complete_daily() -> int:
	if is_daily_done():
		return 0
	var streak := daily_streak() + 1
	daily["streak"] = streak
	daily["best"] = maxi(int(daily.get("best", 0)), streak)
	daily["last_done"] = today()
	var marks := [3, 7, 14, 30]
	var rewards: Array = LiveOps.get_list("streak.rewards", [100, 300, 700, 1500])
	for i in marks.size():
		if streak == marks[i] and i < rewards.size():
			gems += 5 * (i + 1)
			return int(rewards[i])
	return 0


## 7-day login calendar. Returns {} if already claimed today.
func check_login_reward() -> Dictionary:
	if not LiveOps.get_bool("features.loginCalendar", true):
		return {}
	if login.get("last_date", "") == today():
		return {}
	var gap := _day_number(today()) - _day_number(login.get("last_date", ""))
	var day := int(login.get("day", 0))
	day = (day % 7) + 1 if gap == 1 else 1
	var rewards: Array = LiveOps.get_list("login.rewards", [60, 80, 100, 130, 160, 200, 300])
	var amount := int(rewards[mini(day - 1, rewards.size() - 1)])
	return {"day": day, "coins": amount, "chest": day == 7}


func claim_login_reward(info: Dictionary, multiplier: int = 1) -> Dictionary:
	login["last_date"] = today()
	login["day"] = int(info.get("day", 1))
	coins += int(info.get("coins", 0)) * multiplier
	var chest := {}
	save_game()
	if info.get("chest", false):
		chest = open_chest("gold")
	currency_changed.emit()
	return chest


# --- Save / load -------------------------------------------------------------
func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION, "coins": coins, "gems": gems, "cards": cards, "deck": deck,
		"stage_stars": stage_stars, "unlocked_stage": unlocked_stage, "win_streak": win_streak,
		"sound_on": sound_on, "no_ads": no_ads, "is_payer": is_payer, "starter_bought": starter_bought,
		"rated": rated, "first_play_unix": first_play_unix, "levels_played": levels_played,
		"battles_played": battles_played, "losses_in_row": losses_in_row, "tutorial_done": tutorial_done,
		"free_chest_at": free_chest_at, "daily": daily, "login": login, "stats": stats,
	}


func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict(), "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		push_warning("Save file unreadable, starting fresh")
		return
	coins = int(d.get("coins", coins))
	gems = int(d.get("gems", gems))
	var cd: Dictionary = d.get("cards", {})
	for t in cd:
		if cards.has(t):
			cards[t] = {"level": int(cd[t].get("level", 1)), "copies": int(cd[t].get("copies", 0)), "unlocked": bool(cd[t].get("unlocked", false))}
	var dk: Array = d.get("deck", deck)
	if dk.size() == 4:
		deck = []
		for t in dk:
			deck.append(str(t))
	stage_stars = {}
	var ss: Dictionary = d.get("stage_stars", {})
	for k in ss:
		stage_stars[str(k)] = int(ss[k])
	unlocked_stage = int(d.get("unlocked_stage", 1))
	win_streak = int(d.get("win_streak", 0))
	sound_on = bool(d.get("sound_on", true))
	no_ads = bool(d.get("no_ads", false))
	is_payer = bool(d.get("is_payer", false))
	starter_bought = bool(d.get("starter_bought", false))
	rated = bool(d.get("rated", false))
	first_play_unix = int(d.get("first_play_unix", 0))
	levels_played = int(d.get("levels_played", 0))
	battles_played = int(d.get("battles_played", 0))
	losses_in_row = int(d.get("losses_in_row", 0))
	tutorial_done = bool(d.get("tutorial_done", false))
	free_chest_at = int(d.get("free_chest_at", 0))
	daily = d.get("daily", daily)
	login = d.get("login", login)
	stats = d.get("stats", stats)


func reset_progress() -> void:
	var keep_payer := is_payer
	var keep_no_ads := no_ads
	var keep_starter := starter_bought
	var keep_first := first_play_unix
	coins = START_COINS
	gems = START_GEMS
	cards = {}
	_init_cards()
	deck = ["archer", "frost", "mage", "bomb"]
	stage_stars = {}
	unlocked_stage = 1
	win_streak = 0
	levels_played = 0
	battles_played = 0
	losses_in_row = 0
	tutorial_done = false
	free_chest_at = now()
	daily = {"last_done": "", "streak": 0, "best": 0}
	stats = {"kills": 0, "merges": 0, "best_star": 1, "wins": 0, "losses": 0, "chests": 0, "daily_wins": 0}
	is_payer = keep_payer        # purchases survive a progress reset
	no_ads = keep_no_ads
	starter_bought = keep_starter
	first_play_unix = keep_first
	save_game()
	currency_changed.emit()
	progress_changed.emit()
