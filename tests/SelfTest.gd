extends Node
## Automated test. Run:  godot --headless --path . -- --selftest --offline
## Screenshots (xvfb):   godot --path . -- --selftest --offline --shots=/abs/out/dir
## Checks the battle rules, difficulty curve (bot), economy, Live Ops resolver, and plays
## a full battle + every screen through the real UI.

var main: Node
var errors: Array[String] = []
var shots_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		errors.append(msg)


func frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func shot(shot_name: String) -> void:
	if shots_dir == "":
		return
	await frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(shot_name + ".png"))
	print("  shot ", shot_name)


func _run() -> void:
	print("== Fuse Fort self-test ==")
	GameManager.reset_progress()
	GameManager.login["last_date"] = GameManager.today()   # skip login modal for a deterministic flow
	_test_rules()
	_test_balance()
	_test_economy()
	_test_resolver()
	await _test_ui()
	print("== %s (%d failures) ==" % ["PASS" if errors.is_empty() else "FAIL", errors.size()])
	for e in errors:
		print("   - ", e)
	GameManager.reset_progress()
	get_tree().quit(0 if errors.is_empty() else 1)


func _new_sim(stage: int = 1, lv: int = 1, seed_value: int = 5) -> BattleSim:
	var levels := {}
	for t in Defs.UNIT_ORDER:
		levels[t] = lv
	var s := BattleSim.new()
	s.setup(Defs.stage_info(stage), ["archer", "frost", "mage", "bomb"], levels, seed_value)
	return s


func _test_rules() -> void:
	print("-- battle rules")
	var s := _new_sim()
	check(s.mana == 100.0 and s.hearts == 20 and s.gold == 0, "starts with 100 mana, 20 hearts, 0 gold")
	check(s.summon_cost() == 10, "first summon costs 10")
	var i := s.summon()
	check(i >= 0 and s.grid[i] != null and int(s.grid[i]["star"]) == 1, "summon places a 1-star unit")
	check(s.summon_cost() == 15 and is_equal_approx(s.mana, 90.0), "summon cost rises by 5")
	# force two identical units and fuse them
	s.grid[0] = {"type": "archer", "star": 1, "cd": 0.0, "pop": 0.0}
	s.grid[1] = {"type": "archer", "star": 1, "cd": 0.0, "pop": 0.0}
	s.grid[2] = {"type": "frost", "star": 1, "cd": 0.0, "pop": 0.0}
	check(not s.can_merge(0, 2), "different types can't fuse")
	check(s.tap_cell(0) == "select" and s.selected == 0, "tap selects a unit")
	check(s.partners_of(0).has(1), "twin is highlighted as a partner")
	check(s.tap_cell(1) == "merge", "tapping the twin fuses")
	check(s.grid[0] == null and int(s.grid[1]["star"]) == 2, "fused into one 2-star unit, slot freed")
	s.grid[3] = {"type": "archer", "star": 1, "cd": 0.0, "pop": 0.0}
	check(not s.can_merge(1, 3), "different stars can't fuse")
	check(s.unit_damage(s.grid[1]) > s.unit_damage(s.grid[3]) * 2.0, "2-star hits more than twice as hard")
	# power + gamble
	s.gold = 1000
	var before := s.unit_damage(s.grid[1])
	check(s.power_up("archer") and s.unit_damage(s.grid[1]) > before, "power upgrade raises damage")
	var stars_before := 0
	for u in s.grid:
		if u != null:
			stars_before += int(u["star"])
	var lucky := 0
	for k in 20:
		if s.gamble():
			lucky += 1
	var stars_after := 0
	for u in s.grid:
		if u != null:
			stars_after += int(u["star"])
	check(stars_after - stars_before == lucky and lucky > 2 and lucky < 18, "gamble adds a star when lucky (%d/20)" % lucky)
	# fill the board
	var s2 := _new_sim()
	s2.mana = 99999.0
	for k in 12:
		s2.summon()
	check(s2.free_slots().is_empty() and s2.summon() == -1, "can't summon on a full board")
	# waves, perks, armour, leaks
	var s3 := _new_sim(3)
	var q := s3.build_wave(6)
	check(q.has("shield") and q.has("runner") and q.has("brute"), "wave 6 mixes monster types")
	check(_new_sim(5).build_wave(Defs.stage_waves(5)).has("boss"), "boss stage ends with a boss")
	var e := {"hp": 100.0, "armor": true, "hit": 0.0, "type": "shield", "s": 0.0, "r": 20.0, "id": 1}
	s3.enemies.append(e)
	s3._damage(e, 40.0, "physical", false)
	check(is_equal_approx(e["hp"], 80.0), "armour halves physical damage")
	s3._damage(e, 40.0, "magic", false)
	check(is_equal_approx(e["hp"], 40.0), "magic ignores armour")
	s3.enemies.clear()
	s3.state = "wave"
	s3._queue = ["grunt"]
	s3.hearts = 1
	s3.grid.fill(null)
	s3.wave = 1
	s3._spawn("grunt")
	s3._queue.clear()
	var guard := 0
	while s3.state == "wave" and guard < 2000:
		s3.step(0.05)
		guard += 1
	check(s3.state == "lost" and s3.can_revive(), "a leak on the last heart loses the battle (revive offered)")
	s3.revive()
	check(s3.hearts >= 10 and not s3.can_revive() and s3.state != "lost", "revive once with 10 hearts")
	check(s3.stars_earned() == 1, "revived battle can only earn 1 star")
	var s4 := _new_sim(2)
	s4.wave = 3
	s4.state = "wave"
	s4._wave_cleared()
	check(s4.state == "break", "normal wave -> short break")
	s4.wave = 4
	s4.state = "wave"
	s4._wave_cleared()
	check(s4.state == "perk" and s4.perk_options.size() == 3, "every 4th wave offers 3 perks")
	var pid: String = s4.perk_options[0]
	s4.choose_perk(pid)
	check(s4.perks.has(pid) and s4.state == "break", "picking a perk resumes the battle")


func _test_balance() -> void:
	print("-- difficulty curve (bot)")
	var r1 := _new_sim(1, 1, 11).bot_run()
	check(r1["won"] and int(r1["stars"]) == 3, "stage 1 is an easy 3-star win with starter cards")
	check(float(r1["time"]) < 120.0, "stage 1 takes under 2 minutes (%ds)" % int(r1["time"]))
	var wins := 0
	for sd in 3:
		if _new_sim(8, 1, 100 + sd).bot_run()["won"]:
			wins += 1
	check(wins >= 2, "stage 8 is winnable with starter cards (%d/3)" % wins)
	wins = 0
	for sd in 3:
		if _new_sim(40, 1, 200 + sd).bot_run()["won"]:
			wins += 1
	check(wins == 0, "stage 40 is NOT winnable with level-1 cards (upgrades matter)")
	wins = 0
	for sd in 3:
		if _new_sim(40, 10, 300 + sd).bot_run()["won"]:
			wins += 1
	check(wins >= 2, "stage 40 is winnable with level-10 cards (%d/3)" % wins)
	var r30 := _new_sim(30, 8, 9).bot_run()
	check(float(r30["time"]) < 600.0, "a late stage takes under 10 minutes (%ds)" % int(r30["time"]))


func _test_economy() -> void:
	print("-- cards, chests, stages")
	GameManager.reset_progress()
	check(GameManager.unlocked_units().size() == 4 and not GameManager.is_unlocked("storm"), "4 starter units, Storm locked")
	var c := GameManager.coins
	var opened := GameManager.open_chest("silver")
	var total := 0
	for t in opened["copies"]:
		total += int(opened["copies"][t])
		check(GameManager.is_unlocked(t), "chest only gives unlocked units (%s)" % t)
	check(total == 14 and GameManager.coins > c, "silver chest gives 14 cards + coins")
	GameManager.cards["archer"]["copies"] = 2
	GameManager.coins = 1000
	check(GameManager.can_upgrade_card("archer") and GameManager.upgrade_card("archer"), "archer upgrades with 2 cards + 40 coins")
	check(GameManager.card_level("archer") == 2 and GameManager.coins == 960, "level 2, coins spent")
	var res := GameManager.finish_battle(Defs.stage_info(1), true, 3, {"kills": 10, "merges": 3, "best_star": 2, "wave": 6})
	check(res["first_clear"] and res["chest"] == "silver" and GameManager.unlocked_stage == 2, "first clear: silver chest, stage 2 unlocked")
	res = GameManager.finish_battle(Defs.stage_info(1), true, 2, {"wave": 6})
	check(res["chest"] == "wood" and GameManager.stars_for(1) == 3, "replay: wooden chest, best stars kept")
	res = GameManager.finish_battle(Defs.stage_info(5), true, 3, {"wave": 10})
	check(res["unlocked"] == "storm" and GameManager.is_unlocked("storm") and res["chest"] == "gold" and int(res["gems"]) == 10, "boss stage 5: Storm unlocked, gold chest, 10 gems")
	GameManager.set_deck_slot(0, "storm")
	check(GameManager.deck[0] == "storm" and GameManager.deck.size() == 4, "Storm added to deck")
	GameManager.set_deck_slot(1, "storm")
	check(GameManager.deck.count("storm") == 1, "a unit can't be in the deck twice")
	var d1 := GameManager.daily_info()
	var d2 := GameManager.daily_info()
	check(d1["modifier"] == d2["modifier"] and d1["seed"] == d2["seed"] and d1["daily"], "daily challenge is the same all day")
	res = GameManager.finish_battle(d1, true, 3, {"wave": 12})
	check(GameManager.is_daily_done() and GameManager.daily_streak() == 1 and res["chest"] == "gold", "daily win: streak 1 + gold chest")
	res = GameManager.finish_battle(d1, true, 3, {"wave": 12})
	check(res["chest"] == "wood" and int(res["coins"]) <= 90, "replaying the daily gives only a small reward")
	check(GameManager.free_chest_ready(), "first free chest is ready")
	GameManager.claim_free_chest()
	check(not GameManager.free_chest_ready() and GameManager.free_chest_seconds_left() > 3 * 3600, "free chest timer restarts (4 h)")
	var gems := GameManager.gems
	GameManager.gems = 500
	check(not GameManager.buy_chest_with_gems("epic").is_empty() and GameManager.gems == 215, "epic chest costs 300 gems (and gives 15 back)")
	GameManager.gems = gems
	# review + ad pacing (studio rules)
	GameManager.rated = false
	GameManager.levels_played = 3
	check(Studio.should_ask_review(3) and not Studio.should_ask_review(1), "review asked after the 3rd win with 2+ stars")
	GameManager.levels_played = 8
	check(Studio.should_ask_review(2), "then every 5 wins")
	GameManager.levels_played = 1
	check(not Studio.interstitial_allowed(false), "no full-screen ads in the first battles")
	GameManager.reset_progress()


func _test_resolver() -> void:
	print("-- live ops resolver")
	var p := {
		"schema": 1, "version": 7,
		"values": {"ads.interstitial.startLevel": 6, "daily.reward": 80, "fusefort.gambleChance": 0.4},
		"countryTiers": {"T1": ["US"], "T2": ["AE"]},
		"segments": [
			{"enabled": true, "when": {"countryTiers": ["T3"]}, "values": {"daily.reward": 120}},
			{"enabled": true, "when": {"payer": "payer"}, "values": {"ads.interstitial.enabled": false}},
			{"enabled": false, "when": {}, "values": {"daily.reward": 1}},
		],
		"schedules": [{"enabled": true, "from": "2026-12-20", "to": "2026-12-26", "values": {"theme.active": "christmas"}}],
		"abKeys": {"fusefort.summonCostStep": "lo_fusefort_summonCostStep"},
	}
	var ctx := {"country": "IN", "installDays": 0, "payer": false, "engagement": "light", "appVersion": 1, "today": "2026-12-24"}
	var v := LiveOps.resolve(p, ctx)
	check(int(v["ads.interstitial.startLevel"]) == 6, "server value overrides default")
	check(is_equal_approx(float(v["fusefort.gambleChance"]), 0.4), "game extra key comes from the server")
	check(int(v["daily.reward"]) == 120, "T3 segment applies (India)")
	check(bool(v["ads.interstitial.enabled"]) == true, "payer segment skipped for non-payer")
	check(str(v["theme.active"]) == "christmas", "schedule applies inside date range")
	Studio._remote_config = {"lo_fusefort_summonCostStep": 8}
	v = LiveOps.resolve(p, ctx)
	check(int(v["fusefort.summonCostStep"]) == 8, "Firebase A/B value wins (abKeys)")
	Studio._remote_config = {}
	ctx["country"] = "US"
	ctx["payer"] = true
	ctx["today"] = "2026-12-27"
	v = LiveOps.resolve(p, ctx)
	check(int(v["daily.reward"]) == 80 and bool(v["ads.interstitial.enabled"]) == false, "T1 payer segment")
	check(str(v["theme.active"]) == "default", "schedule ends after 'to' date")
	p["values"]["liveops.enabled"] = false
	v = LiveOps.resolve(p, ctx)
	check(int(v["ads.interstitial.startLevel"]) == 3, "kill switch restores defaults")


func _find_button(root: Node, text_part: String) -> Button:
	if root is Button and (root as Button).text.findn(text_part) >= 0 and not (root as Button).disabled:
		return root
	for c in root.get_children():
		var b := _find_button(c, text_part)
		if b:
			return b
	return null


func _test_ui() -> void:
	print("-- screens")
	GameManager.reset_progress()
	GameManager.login["last_date"] = GameManager.today()
	for s in ["home", "stages", "deck", "shop"]:
		main.show_screen(s)
		await frames(4)
		check(main.current_name == s and is_instance_valid(main.current), "screen %s opens" % s)
		await shot("screen_" + s)
	main.show_settings()
	await frames(3)
	await shot("modal_settings")
	main.close_all_modals()

	print("-- first battle through the UI")
	main.start_battle(GameManager.stage_info(1))
	await frames(6)
	var bs: Node = main.current
	check(main.current_name == "gameplay" and bs.sim != null, "battle screen opens")
	check(bs._tutorial, "first battle shows the tutorial")
	bs.summon_btn.pressed.emit()
	bs.summon_btn.pressed.emit()
	await frames(2)
	var units := 0
	for u in bs.sim.grid:
		if u != null:
			units += 1
	check(units == 2, "SUMMON button places units")
	# make a twin pair and fuse it with taps on the board
	bs.sim.grid[0] = {"type": "mage", "star": 1, "cd": 0.0, "pop": 0.0}
	bs.sim.grid[5] = {"type": "mage", "star": 1, "cd": 0.0, "pop": 0.0}
	await frames(2)
	_tap(bs.view, 0)
	_tap(bs.view, 5)
	await frames(2)
	check(bs.sim.grid[0] == null and bs.sim.grid[5] != null and int(bs.sim.grid[5]["star"]) == 2, "tapping twins on the board fuses them")
	for k in 4:
		bs.sim.summon()
	for k in 240:
		bs.sim.step(1.0 / 30.0)
	await frames(2)
	await shot("battle_wave")
	# play the rest with the bot at high speed
	var guard := 0
	while bs.sim.state != "won" and bs.sim.state != "lost" and guard < 20000:
		if bs.sim.state == "perk":
			if guard < 5000 and main.has_modal():
				await shot("battle_perk")
			main.close_all_modals()
			bs.sim.bot_act()
		bs.sim.step(1.0 / 20.0)
		if guard % 10 == 0:
			bs.sim.bot_act()
		guard += 1
	check(bs.sim.state == "won", "stage 1 won through the battle screen")
	await get_tree().create_timer(1.4).timeout
	check(main.has_modal() and _find_button(main.modal_layer, "Continue") != null, "victory screen shown")
	await shot("modal_victory")
	check(GameManager.unlocked_stage == 2 and GameManager.tutorial_done, "progress saved: stage 2 unlocked, tutorial done")
	_find_button(main.modal_layer, "Continue").pressed.emit()
	await frames(6)
	check(main.current_name == "home", "back to home after the battle")
	await shot("screen_home_after")

	print("-- defeat + revive")
	main.start_battle(GameManager.stage_info(2))
	await frames(4)
	bs = main.current
	bs.sim.hearts = 1
	bs.sim.state = "wave"
	bs.sim._spawn("grunt")
	bs.sim.enemies[0]["s"] = bs.sim.path_length() - 1.0
	bs.sim.enemies[0]["hp"] = 1.0e9
	for k in 5:
		bs.sim.step(0.05)
	await get_tree().create_timer(1.0).timeout
	check(main.has_modal() and _find_button(main.modal_layer, "REVIVE") != null, "revive offer shown on defeat")
	await shot("modal_revive")
	_find_button(main.modal_layer, "REVIVE").pressed.emit()   # simulated rewarded video
	await get_tree().create_timer(2.4).timeout
	var claim := _find_button(main.modal_layer, "Claim")
	if claim:
		claim.pressed.emit()
	await frames(4)
	check(bs.sim.hearts >= 10 and bs.sim.state != "lost", "revive works after the video")
	main.close_all_modals()
	bs._give_up()
	await get_tree().create_timer(1.0).timeout
	check(_find_button(main.modal_layer, "Retry") != null, "defeat screen offers Retry")
	await shot("modal_defeat")
	main.close_all_modals()
	main.show_screen("home")
	await frames(3)


func _tap(view: BattleView, cell: int) -> void:
	var p := view.cell_screen_center(cell)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	view._gui_input(down)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = p
	view._gui_input(up)
