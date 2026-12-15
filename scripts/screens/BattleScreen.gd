extends Control
## The battle: HUD (wave, streak, mana, gold, hearts, gamble), the board, summon button,
## per-unit power upgrades, perk picks, pause, victory / defeat / revive, then review or ad.

var main: Node
var info: Dictionary = {}
var sim: BattleSim
var view: BattleView

var wave_pill: PanelContainer
var streak_pill: PanelContainer
var mana_pill: PanelContainer
var gold_pill: PanelContainer
var hearts_bar: ProgressBar
var hearts_label: Label
var gamble_btn: Button
var speed_btn: Button
var hint_label: Label
var summon_btn: Button
var mana_video_btn: Button
var power_btns := {}

var speed := 1.0
var _ended := false
var _mana_video_used := false
var _ui_t := 0.0
var _tip_i := 0
var _tip_t := 0.0
var _tutorial := false
var _tut_step := 0

const TIPS := [
	"Tap two identical units (same picture + same stars) to fuse them.",
	"You can also drag one unit onto its twin to fuse.",
	"Frost slows monsters, Mage ignores shield armour.",
	"Bombs are great against big groups. Venom melts bosses.",
	"Spend gold on POWER (bottom row) to boost a whole unit type.",
	"Feeling lucky? GAMBLE gives a random unit +1 star (50% chance).",
	"Every 4 waves you pick a perk. Build around your strongest unit!",
	"Upgrade cards in the Deck tab to make every battle easier.",
]


func setup(params: Dictionary) -> void:
	info = params.get("info", GameManager.stage_info(GameManager.next_stage()))


func _ready() -> void:
	sim = BattleSim.new()
	sim.setup(info, GameManager.deck, GameManager.card_levels(), int(info.get("seed", 0)))
	sim.sfx.connect(_on_sfx)
	sim.finished.connect(_on_finished)
	sim.perk_offered.connect(_on_perk)
	sim.wave_started.connect(_on_wave)
	speed = 2.0 if bool(GameManager.stats.get("speed2", false)) else 1.0
	_tutorial = not GameManager.tutorial_done and int(info.get("stage", 1)) == 1 and not info.get("daily", false)
	_build()
	_refresh()
	Studio.log_event("battle_start", {"stage": int(info.get("stage", 1)), "daily": bool(info.get("daily", false))})
	if info.get("modifier", "") != "":
		var m: Dictionary = Defs.MODIFIERS[info["modifier"]]
		_set_hint("DAILY: %s. %s" % [m["name"], m["desc"]])
	elif _tutorial:
		_set_hint("Monsters are coming! Tap SUMMON to call a unit (costs mana).")
	elif bool(info.get("boss", false)):
		_set_hint("BOSS STAGE! If the boss reaches your fort, the battle is lost.")
	else:
		_set_hint(TIPS[0])


func _build() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 14)
	add_child(col)

	# --- row 1: pause, wave, streak, mana, gold
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 12)
	col.add_child(r1)
	var pause := UITheme.icon_button("pause", UITheme.GREY, UITheme.GREY_DARK, 96)
	pause.pressed.connect(_show_pause)
	r1.add_child(pause)
	var title := "DAILY" if info.get("daily", false) else "STAGE %d" % int(info.get("stage", 1))
	wave_pill = UITheme.pill(title, UITheme.BLUE, UITheme.BLUE_DARK, "", 32)
	wave_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r1.add_child(wave_pill)
	streak_pill = UITheme.pill(str(GameManager.win_streak), Color("#5A3A12"), UITheme.GOLD_DARK, "flame", 30)
	streak_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r1.add_child(streak_pill)
	r1.add_child(UITheme.spacer(0, 0, true))
	mana_pill = UITheme.pill("0", Color("#0E3B5C"), UITheme.SKY_DARK, "mana", 32)
	mana_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r1.add_child(mana_pill)
	gold_pill = UITheme.pill("0", Color("#4A3608"), UITheme.GOLD_DARK, "coin", 32)
	gold_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r1.add_child(gold_pill)

	# --- row 2: hearts + gamble + speed
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 12)
	col.add_child(r2)
	var heart := IconRect.new()
	heart.kind = "heart"
	heart.custom_minimum_size = Vector2(64, 64)
	r2.add_child(heart)
	hearts_bar = UITheme.progress_bar(UITheme.PINK, Color("#2A1030"), 36)
	hearts_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hearts_bar.max_value = sim.max_hearts
	r2.add_child(hearts_bar)
	hearts_label = UITheme.label("20/20", 36, UITheme.PINK, Color(0, 0, 0, 0))
	hearts_label.custom_minimum_size = Vector2(120, 0)
	r2.add_child(hearts_label)
	gamble_btn = UITheme.make_button("GAMBLE %d" % sim.gamble_cost(), UITheme.PURPLE, UITheme.PURPLE_DARK, 32, 88)
	gamble_btn.custom_minimum_size.x = 250
	gamble_btn.pressed.connect(func() -> void:
		if not sim.gamble() and sim.gold < sim.gamble_cost():
			main.toast("Not enough gold. Clear waves to earn more.")
		_refresh())
	r2.add_child(gamble_btn)
	speed_btn = UITheme.make_button("x1", UITheme.GREY, UITheme.GREY_DARK, 34, 88)
	speed_btn.custom_minimum_size.x = 100
	speed_btn.pressed.connect(func() -> void:
		speed = 1.0 if speed > 1.0 else 2.0
		GameManager.stats["speed2"] = speed > 1.0
		_refresh())
	r2.add_child(speed_btn)

	# --- hint banner
	var hp := PanelContainer.new()
	hp.add_theme_stylebox_override("panel", UITheme.box(Color("#1E1A4D"), Color("#4C3FB0"), 20, 0, 3, 16))
	hint_label = UITheme.label("", 30, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.custom_minimum_size = Vector2(0, 76)
	hp.add_child(hint_label)
	col.add_child(hp)

	# --- the board
	view = BattleView.new()
	view.sim = sim
	view.world = info.get("world", Defs.WORLDS[0])
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.cell_tapped.connect(_on_cell)
	col.add_child(view)

	# --- summon row
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 14)
	col.add_child(r3)
	summon_btn = UITheme.make_button("SUMMON", Color("#1AA7EC"), Color("#0B6A9E"), 44, 130)
	summon_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summon_btn.pressed.connect(func() -> void:
		if sim.summon() < 0:
			if sim.free_slots().is_empty():
				main.toast("Board full! Fuse identical units to free space.")
			else:
				main.toast("Not enough mana. Defeat monsters to earn more.")
				AudioSynth.play_error()
		_refresh())
	r3.add_child(summon_btn)
	mana_video_btn = UITheme.make_button("+%d" % LiveOps.get_int("fusefort.manaVideoAmount", 100), UITheme.RED, UITheme.RED_DARK, 34, 130)
	mana_video_btn.custom_minimum_size.x = 210
	var vic := IconRect.new()
	vic.kind = "video"
	vic.custom_minimum_size = Vector2(56, 56)
	vic.position = Vector2(8, 6)
	vic.size = Vector2(56, 40)
	mana_video_btn.add_child(vic)
	mana_video_btn.pressed.connect(func() -> void:
		Studio.show_rewarded("boosters", func() -> void:
			_mana_video_used = true
			sim.add_mana(LiveOps.get_int("fusefort.manaVideoAmount", 100))
			main.toast("+%d mana!" % LiveOps.get_int("fusefort.manaVideoAmount", 100))
			_refresh()))
	r3.add_child(mana_video_btn)

	# --- power row (one per deck unit)
	var r4 := HBoxContainer.new()
	r4.add_theme_constant_override("separation", 12)
	col.add_child(r4)
	for t in sim.deck:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 150)
		UITheme.style_button(b, Defs.unit_color(t).darkened(0.55), Defs.unit_color(t).darkened(0.2), 26)
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 0)
		var ic := IconRect.new()
		ic.kind = "unit_" + t
		ic.custom_minimum_size = Vector2(0, 66)
		v.add_child(ic)
		var lv := UITheme.label("", 24, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
		lv.name = "Lv"
		lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(lv)
		var cost := UITheme.label("", 24, UITheme.GOLD, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
		cost.name = "Cost"
		cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(cost)
		b.add_child(v)
		b.pressed.connect(func() -> void:
			if not sim.power_up(t):
				if sim.power_cost(t) < 0:
					main.toast("%s power is maxed!" % Defs.UNITS[t]["name"])
				else:
					main.toast("Needs %d gold." % sim.power_cost(t))
			_refresh())
		r4.add_child(b)
		power_btns[t] = b


# --- Loop --------------------------------------------------------------------
func _process(delta: float) -> void:
	if sim == null:
		return
	var paused: bool = main != null and main.has_modal()
	if not paused and not _ended:
		var left := minf(delta, 0.1) * speed
		while left > 0.0:
			var dt := minf(left, 1.0 / 30.0)
			sim.step(dt)
			left -= dt
	_ui_t -= delta
	if _ui_t <= 0.0:
		_ui_t = 0.1
		_refresh()
	_tip_t += delta
	if not _tutorial and _tip_t > 9.0 and info.get("modifier", "") == "":
		_tip_t = 0.0
		_tip_i = (_tip_i + 1) % TIPS.size()
		_set_hint(TIPS[_tip_i])


func _refresh() -> void:
	if sim == null or wave_pill == null:
		return
	UITheme.set_pill_text(wave_pill, "WAVE %d/%d" % [maxi(1, sim.wave), sim.waves_total])
	UITheme.set_pill_text(mana_pill, str(int(sim.mana)))
	UITheme.set_pill_text(gold_pill, str(sim.gold))
	UITheme.set_pill_text(streak_pill, str(GameManager.win_streak))
	hearts_bar.max_value = sim.max_hearts
	hearts_bar.value = sim.hearts
	hearts_label.text = "%d/%d" % [sim.hearts, sim.max_hearts]
	gamble_btn.disabled = not sim.can_gamble()
	speed_btn.text = "x2" if speed > 1.0 else "x1"
	summon_btn.text = "SUMMON  ·  %d mana" % sim.summon_cost()
	summon_btn.disabled = not sim.can_summon()
	mana_video_btn.visible = not _mana_video_used and Studio.rewarded_enabled("boosters") and sim.wave >= 2
	for t in power_btns:
		var b: Button = power_btns[t]
		var lv: Label = b.find_child("Lv", true, false)
		var cost: Label = b.find_child("Cost", true, false)
		lv.text = "POWER %d" % int(sim.power.get(t, 0))
		var c := sim.power_cost(t)
		cost.text = "MAX" if c < 0 else "%d gold" % c
		b.disabled = not sim.can_power(t)
	_tutorial_tick()


func _set_hint(text: String) -> void:
	if hint_label:
		hint_label.text = text


func _tutorial_tick() -> void:
	if not _tutorial:
		return
	var units := 0
	for u in sim.grid:
		if u != null:
			units += 1
	match _tut_step:
		0:
			if units >= 2:
				_tut_step = 1
		1:
			if sim.any_merge():
				_tut_step = 2
				_set_hint("Two units match! Tap one, then tap its twin to FUSE them into ★★.")
			elif units >= 1:
				_set_hint("Nice! Summon more units. Look for two that match.")
		2:
			if int(sim.stats["merges"]) > 0:
				_tut_step = 3
				_set_hint("Fused! Stronger stars hit much harder. Keep fusing!")
		3:
			if sim.gold >= 30:
				_tut_step = 4
				_set_hint("You earned gold! Tap a POWER button below to boost that unit type.")
		4:
			if sim.wave >= 3:
				_tutorial = false
				_set_hint("Don't let monsters reach your fort. Good luck, Commander!")


# --- Events ------------------------------------------------------------------
func _on_cell(_i: int, result: String) -> void:
	if result == "select" and sim.selected >= 0 and sim.partners_of(sim.selected).is_empty():
		var u: Dictionary = sim.grid[sim.selected]
		_set_hint("No twin yet for this %s %s. Summon more!" % ["★".repeat(int(u["star"])), Defs.UNITS[u["type"]]["name"]])
	_refresh()


func _on_wave(w: int) -> void:
	if w == sim.waves_total:
		main.toast("FINAL WAVE!" if not bool(info.get("boss", false)) else "BOSS INCOMING!")


func _on_sfx(kind: String) -> void:
	match kind:
		"summon": AudioSynth.play_summon()
		"merge": AudioSynth.play_merge()
		"power": AudioSynth.play_coin()
		"lucky": AudioSynth.play_unlock()
		"miss": AudioSynth.play_error()
		"kill": AudioSynth.play_pop()
		"bigkill": AudioSynth.play_coin()
		"boom": AudioSynth.play_boom()
		"leak": AudioSynth.play_leak()
		"wave": AudioSynth.play_whoosh()
		"boss": AudioSynth.play_alarm()
		"perk": AudioSynth.play_unlock()
		"nope": AudioSynth.play_error()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _ended and main and not main.has_modal():
		_show_pause()
	elif what == NOTIFICATION_APPLICATION_PAUSED and not _ended and main and not main.has_modal():
		_show_pause()


# --- Perks -------------------------------------------------------------------
func _on_perk(options: Array) -> void:
	var vb: VBoxContainer = main.open_modal("CHOOSE A PERK", UITheme.PURPLE, false, 940)
	vb.add_child(UITheme.rich("Wave %d cleared! Pick one bonus for this battle." % sim.wave, 32, UITheme.INK_SOFT, true))
	for id in options:
		var p: Dictionary = Defs.PERKS[id]
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 150)
		var c: Color = Defs.unit_color(p["unit"]) if p["unit"] != "" else UITheme.GOLD
		UITheme.style_button(b, c.darkened(0.6), c.darkened(0.2), 30)
		var h := HBoxContainer.new()
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 20
		h.offset_right = -20
		h.add_theme_constant_override("separation", 18)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := IconRect.new()
		ic.kind = ("unit_" + p["unit"]) if p["unit"] != "" else {"well": "mana", "rush": "coin", "fortify": "heart", "thrift": "dice", "crit": "star", "haste": "bolt"}.get(id, "star")
		ic.custom_minimum_size = Vector2(96, 96)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var tv := VBoxContainer.new()
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n := UITheme.label(p["name"], 38, Color.WHITE, c.darkened(0.5))
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(n)
		var d := UITheme.label(p["desc"], 28, UITheme.INK_SOFT)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(d)
		h.add_child(tv)
		b.add_child(h)
		b.pressed.connect(func() -> void:
			main.close_modal()
			sim.choose_perk(id)
			Studio.log_event("perk_pick", {"perk": id})
			main.toast(p["name"] + "!"))
		vb.add_child(b)


# --- Pause ---------------------------------------------------------------------
func _show_pause() -> void:
	if _ended or main.has_modal():
		return
	var vb: VBoxContainer = main.open_modal("PAUSED", UITheme.BLUE, false, 820)
	var perk_names := []
	for id in sim.perks:
		perk_names.append(Defs.PERKS[id]["name"])
	vb.add_child(UITheme.rich("Wave %d of %d · %d kills\nPerks: %s" % [maxi(1, sim.wave), sim.waves_total, sim.stats["kills"], ", ".join(perk_names) if not perk_names.is_empty() else "none yet"], 32, UITheme.INK, true))
	var snd := UITheme.make_button("Sound: " + ("ON" if not AudioSynth.muted else "OFF"), UITheme.SKY, UITheme.SKY_DARK, 36, 100)
	snd.pressed.connect(func() -> void:
		var m := AudioSynth.toggle_mute()
		snd.text = "Sound: " + ("OFF" if m else "ON"))
	vb.add_child(snd)
	main.modal_buttons(vb, [
		["Give up", UITheme.RED, UITheme.RED_DARK, func() -> void:
			main.close_modal()
			_give_up()],
		["Resume", UITheme.GREEN, UITheme.GREEN_DARK, main.close_modal],
	])


func _give_up() -> void:
	sim.hearts = 0
	sim.state = "lost"
	sim.revived = true   # no revive offer after quitting
	_on_finished(false)


# --- End of battle ----------------------------------------------------------------
func _on_finished(won: bool) -> void:
	if _ended:
		return
	if not won and sim.can_revive() and _revive_available():
		_ended = true
		get_tree().create_timer(0.6).timeout.connect(_show_revive)
		return
	_ended = true
	get_tree().create_timer(0.8 if won else 0.6).timeout.connect(func() -> void: _show_result(won))


func _revive_available() -> bool:
	return Studio.rewarded_enabled("continue") or GameManager.gems >= LiveOps.get_int("fusefort.reviveGemPrice", 25)


func _show_revive() -> void:
	AudioSynth.play_fail()
	var vb: VBoxContainer = main.open_modal("THE FORT IS FALLING!", UITheme.RED, false, 860)
	vb.add_child(UITheme.rich("You reached wave %d of %d.\nRevive with [b]10 hearts[/b] and push the monsters back?" % [maxi(1, sim.wave), sim.waves_total], 34, UITheme.INK, true))
	var price := LiveOps.get_int("fusefort.reviveGemPrice", 25)
	if Studio.rewarded_enabled("continue"):
		var v := UITheme.make_button("REVIVE  (watch video)", UITheme.GREEN, UITheme.GREEN_DARK, 38, 120)
		v.pressed.connect(func() -> void:
			Studio.show_rewarded("continue", func() -> void:
				main.close_modal()
				_do_revive()))
		vb.add_child(v)
	var g := UITheme.make_button("REVIVE  ·  %d gems" % price, UITheme.SKY, UITheme.SKY_DARK, 36, 110)
	g.disabled = GameManager.gems < price
	g.pressed.connect(func() -> void:
		if GameManager.spend_gems(price):
			Studio.log_event("revive_gems")
			main.close_modal()
			_do_revive())
	vb.add_child(g)
	var no := UITheme.make_button("No thanks", UITheme.GREY, UITheme.GREY_DARK, 32, 90)
	no.pressed.connect(func() -> void:
		main.close_modal()
		_show_result(false))
	vb.add_child(no)


func _do_revive() -> void:
	sim.revive()
	_ended = false
	main.toast("Revived! Hold the line!")
	AudioSynth.play_unlock()


func _show_result(won: bool) -> void:
	var stars := sim.stars_earned() if won else 0
	var bstats: Dictionary = sim.stats.duplicate()
	bstats["wave"] = sim.wave
	var res := GameManager.finish_battle(info, won, stars, bstats)
	if won and not GameManager.tutorial_done:
		GameManager.tutorial_done = true
		GameManager.save_game()
	Studio.log_event("battle_end", {"stage": int(info.get("stage", 1)), "won": won, "stars": stars, "wave": sim.wave, "daily": bool(info.get("daily", false))})
	if won:
		_show_victory(res, stars)
	else:
		_show_defeat(res)


func _show_victory(res: Dictionary, stars: int) -> void:
	AudioSynth.play_victory()
	var vb: VBoxContainer = main.open_modal("VICTORY!", UITheme.GREEN_DARK, false, 900)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	for i in 3:
		var s := IconRect.new()
		s.kind = "star" if i < stars else "star_empty"
		s.custom_minimum_size = Vector2(120 if i == 1 else 96, 120 if i == 1 else 96)
		s.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(s)
		s.modulate.a = 0.0
		var tw := s.create_tween()
		tw.tween_interval(0.25 + i * 0.25)
		tw.tween_property(s, "modulate:a", 1.0, 0.15)
		if i < stars:
			tw.tween_callback(func() -> void: AudioSynth.play_star(i))
	var lines := ["[b]+%s coins[/b]" % UITheme.format_int(int(res["coins"]))]
	if int(res.get("streak_bonus", 0)) > 0:
		lines.append("Daily streak bonus included: +%d" % int(res["streak_bonus"]))
	if int(res.get("gems", 0)) > 0:
		lines.append("+%d gems for beating the boss!" % int(res["gems"]))
	if GameManager.win_streak >= 3:
		lines.append("Win streak x%d bonus included" % GameManager.win_streak)
	vb.add_child(UITheme.rich("\n".join(lines), 36, UITheme.INK, true))
	var chest_box := VBoxContainer.new()
	vb.add_child(chest_box)
	if res["chest"] != "":
		var opened := GameManager.open_chest(res["chest"])
		chest_box.add_child(chest_reward_view(opened))
	if res["unlocked"] != "":
		var u: Dictionary = Defs.UNITS[res["unlocked"]]
		vb.add_child(UITheme.rich("[b]NEW UNIT UNLOCKED: %s![/b]\n%s Add it to your deck in the Deck tab." % [u["name"].to_upper(), u["desc"]], 32, Defs.unit_color(res["unlocked"]), true))
	var btns := []
	if Studio.rewarded_enabled("doubleCoins") and int(res["coins"]) > 0:
		btns.append(["x2 coins (video)", UITheme.RED, UITheme.RED_DARK, func() -> void:
			Studio.show_rewarded("doubleCoins", func() -> void:
				GameManager.add_coins(int(res["coins"]))
				main.toast("+%d coins!" % int(res["coins"]))
				main.close_modal()
				_after_battle(true, stars))])
	btns.append(["Continue", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
		main.close_modal()
		_after_battle(true, stars)])
	main.modal_buttons(vb, btns)


## Small card row showing what a chest gave (used by victory, shop and home).
static func chest_reward_view(opened: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color("#141A3A"), Color("#3A4590"), 20, 0, 3, 18))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 12)
	var ic := IconRect.new()
	ic.kind = "chest_" + str(opened.get("kind", "wood"))
	ic.custom_minimum_size = Vector2(110, 110)
	head.add_child(ic)
	var c: Dictionary = Defs.CHESTS.get(opened.get("kind", "wood"), {})
	var extra := "+%d coins" % int(opened.get("coins", 0))
	if int(opened.get("gems", 0)) > 0:
		extra += "  +%d gems" % int(opened["gems"])
	head.add_child(UITheme.label("%s\n%s" % [c.get("name", "Chest"), extra], 32, UITheme.INK))
	v.add_child(head)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	var copies: Dictionary = opened.get("copies", {})
	for t in copies:
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 0)
		var u := IconRect.new()
		u.kind = "unit_" + str(t)
		u.custom_minimum_size = Vector2(84, 84)
		cv.add_child(u)
		cv.add_child(UITheme.label("x%d" % int(copies[t]), 30, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		row.add_child(cv)
	v.add_child(row)
	return p


func _show_defeat(res: Dictionary) -> void:
	AudioSynth.play_fail()
	var vb: VBoxContainer = main.open_modal("THE FORT FELL", UITheme.RED_DARK, false, 860)
	vb.add_child(UITheme.rich("You held out until wave %d.\n[b]+%d coins[/b]" % [sim.wave, int(res["coins"])], 36, UITheme.INK, true))
	var tip := "Upgrade your cards in the Deck tab, then try again!"
	if GameManager.any_upgrade_ready():
		tip = "[color=#2EE6A6]A card upgrade is ready in the Deck tab![/color]"
	vb.add_child(UITheme.rich(tip, 30, UITheme.INK_SOFT, true))
	main.modal_buttons(vb, [
		["Deck", UITheme.PURPLE, UITheme.PURPLE_DARK, func() -> void:
			main.close_modal()
			_after_battle(false, 0, "deck")],
		["Retry", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
			main.close_modal()
			_after_battle(false, 0, "retry")],
	])


## Review prompt (studio rule) OR a full-screen ad, never both, then leave.
func _after_battle(won: bool, stars: int, go: String = "home") -> void:
	var leave := func() -> void:
		if go == "retry":
			main.start_battle(info)
		else:
			main.show_screen(go)
	if won and Studio.should_ask_review(stars):
		main.show_review_prompt(leave)
	else:
		Studio.maybe_show_interstitial(not won, leave)
