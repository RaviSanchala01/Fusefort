extends Control
## Home: next stage card + BATTLE, daily challenge, free chest timer, video chest,
## starter-pack offer, Live Ops announcement, and the 7-day login calendar.

var main: Node
var _chest_label: Label
var _chest_btn: Button
var _t := 0.0


func build_header(slot: HBoxContainer) -> void:
	var logo := UITheme.label("FUSE FORT", 50, UITheme.NEON, Color("#0A3D2E"))
	slot.add_child(logo)


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 22)
	scroll.add_child(col)

	if LiveOps.get_bool("announce.enabled", false) and LiveOps.get_str("announce.text", "") != "":
		col.add_child(_announcement())
	col.add_child(_stage_card())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	col.add_child(row)
	if LiveOps.get_bool("features.dailyChallenge", true):
		row.add_child(_daily_card())
	row.add_child(_chest_card())
	if not GameManager.starter_bought and LiveOps.get_bool("shop.starterPack.enabled", true) and GameManager.battles_played >= 2:
		col.add_child(_starter_banner())
	if Studio.rewarded_enabled("boosters") and GameManager.ad_chests_left() > 0 and GameManager.battles_played >= 1:
		col.add_child(_video_chest())
	_check_login.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	if _t > 1.0:
		_t = 0.0
		_update_chest()


func refresh() -> void:
	_update_chest()


# --- Cards ------------------------------------------------------------------
func _stage_card() -> Control:
	var n := GameManager.next_stage()
	var done_all := GameManager.highest_cleared() >= Defs.STAGE_COUNT
	var inf := GameManager.stage_info(n)
	var w: Dictionary = inf["world"]
	var accent := Color(w["accent"])
	var card := UITheme.card(Color(w["bg"]).lightened(0.06), accent.darkened(0.3), 30)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	card.add_child(v)
	v.add_child(UITheme.label(str(w["name"]).to_upper(), 32, accent, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var title := "STAGE %d" % n
	if done_all:
		title = "ALL STAGES CLEARED!"
	v.add_child(UITheme.label(title, 72, Color.WHITE, accent.darkened(0.55), HORIZONTAL_ALIGNMENT_CENTER))
	# preview: your deck vs the monster
	var pv := HBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 6)
	for t in GameManager.deck:
		var ic := IconRect.new()
		ic.kind = "unit_" + t
		ic.custom_minimum_size = Vector2(110, 110)
		pv.add_child(ic)
	var vs := UITheme.label("VS", 40, UITheme.PINK, Color(0, 0, 0, 0))
	pv.add_child(vs)
	var mon := _MonsterIcon.new()
	mon.boss = bool(inf["boss"])
	mon.custom_minimum_size = Vector2(150, 150)
	pv.add_child(mon)
	v.add_child(pv)
	var sub := "%d waves" % int(inf["waves"])
	if inf["boss"]:
		sub += "  ·  BOSS STAGE"
	var st := GameManager.stars_for(n)
	if st > 0:
		sub += "  ·  best " + "★".repeat(st)
	v.add_child(UITheme.label(sub, 32, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var b := UITheme.primary_button("BATTLE!", 64, 150)
	b.pressed.connect(func() -> void: main.start_battle(GameManager.stage_info(n)))
	v.add_child(b)
	var pulse := b.create_tween().set_loops()
	pulse.tween_property(b, "modulate", Color(1.12, 1.12, 1.12), 0.6)
	pulse.tween_property(b, "modulate", Color.WHITE, 0.6)
	return card


func _small_card(icon: String, title: String, accent: Color) -> Array:
	var card := UITheme.card(Color("#1B2147"), accent.darkened(0.3), 22)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(0, 120)
	v.add_child(ic)
	v.add_child(UITheme.label(title, 34, accent, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	return [card, v]


func _daily_card() -> Control:
	var inf := GameManager.daily_info()
	var m: Dictionary = Defs.MODIFIERS[inf["modifier"]]
	var parts := _small_card("calendar", "DAILY CHALLENGE", UITheme.GOLD)
	var v: VBoxContainer = parts[1]
	var l := UITheme.label(m["name"], 30, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(l)
	var streak := GameManager.daily_streak()
	v.add_child(UITheme.label("Streak: %d day%s" % [streak, "" if streak == 1 else "s"], 28, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var done := GameManager.is_daily_done()
	var b := UITheme.make_button("DONE" if done else "PLAY", UITheme.GREY if done else UITheme.ORANGE, UITheme.GREY_DARK if done else UITheme.ORANGE_DARK, 36, 100)
	b.pressed.connect(func() -> void:
		if done:
			main.toast("Come back tomorrow for a new challenge!")
			return
		var vb: VBoxContainer = main.open_modal("DAILY CHALLENGE", UITheme.ORANGE_DARK, true, 880)
		vb.add_child(UITheme.rich("[b]%s[/b]\n%s\n\n12 waves with a boss at the end.\nReward: [b]%d coins + Gold Chest[/b]. Keep a streak for bonus gems on days 3, 7, 14 and 30!" % [m["name"], m["desc"], LiveOps.get_int("daily.reward", 150)], 34, UITheme.INK, true))
		var go := UITheme.primary_button("START", 50, 120)
		go.pressed.connect(func() -> void:
			main.close_modal()
			main.start_battle(GameManager.daily_info()))
		vb.add_child(go))
	v.add_child(b)
	return parts[0]


func _chest_card() -> Control:
	var parts := _small_card("chest_silver", "FREE CHEST", UITheme.SKY)
	var v: VBoxContainer = parts[1]
	_chest_label = UITheme.label("", 30, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_chest_label)
	v.add_child(UITheme.label("Silver Chest", 28, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	_chest_btn = UITheme.make_button("OPEN", UITheme.GREEN, UITheme.GREEN_DARK, 36, 100)
	_chest_btn.pressed.connect(func() -> void:
		var opened := GameManager.claim_free_chest()
		if opened.is_empty():
			return
		AudioSynth.play_unlock()
		_show_chest(opened)
		_update_chest())
	v.add_child(_chest_btn)
	_update_chest()
	return parts[0]


func _update_chest() -> void:
	if _chest_label == null:
		return
	if GameManager.free_chest_ready():
		_chest_label.text = "Ready!"
		_chest_btn.disabled = false
		_chest_btn.text = "OPEN"
	else:
		var s := GameManager.free_chest_seconds_left()
		_chest_label.text = "%dh %02dm" % [s / 3600, (s % 3600) / 60] if s >= 3600 else "%dm %02ds" % [s / 60, s % 60]
		_chest_btn.disabled = true
		_chest_btn.text = "WAIT"


func _video_chest() -> Control:
	var b := UITheme.make_button("", UITheme.RED, UITheme.RED_DARK, 34, 120)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["video", "chest_silver"]:
		var ic := IconRect.new()
		ic.kind = k
		ic.custom_minimum_size = Vector2(90, 90)
		h.add_child(ic)
	var l := UITheme.label("Watch a video: free Silver Chest (%d left today)" % GameManager.ad_chests_left(), 30, Color.WHITE, UITheme.RED_DARK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	b.add_child(h)
	b.pressed.connect(func() -> void:
		Studio.show_rewarded("boosters", func() -> void:
			var opened := GameManager.claim_ad_chest()
			_show_chest(opened)
			main.show_screen("home")))
	return b


func _starter_banner() -> Control:
	var b := UITheme.make_button("", UITheme.PURPLE, UITheme.PURPLE_DARK, 34, 150)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := IconRect.new()
	ic.kind = "chest_epic"
	ic.custom_minimum_size = Vector2(120, 120)
	h.add_child(ic)
	var l := UITheme.label("STARTER PACK  ·  %s\nEpic Chest + 250 gems + 3,000 coins" % Studio.product_price("starter_pack"), 30, Color.WHITE, UITheme.PURPLE_DARK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	b.add_child(h)
	b.pressed.connect(func() -> void: main.show_screen("shop"))
	return b


func _announcement() -> Control:
	var card := UITheme.card(Color("#1E1A4D"), UITheme.GOLD_DARK, 22)
	var v := VBoxContainer.new()
	card.add_child(v)
	if LiveOps.get_str("announce.title", "") != "":
		v.add_child(UITheme.label(LiveOps.get_str("announce.title", ""), 38, UITheme.GOLD))
	v.add_child(UITheme.rich(LiveOps.get_str("announce.text", ""), 30, UITheme.INK))
	var btn_text := LiveOps.get_str("announce.button", "")
	var link := LiveOps.get_str("announce.link", "")
	if btn_text != "" and link != "":
		var b := UITheme.make_button(btn_text, UITheme.GOLD, UITheme.GOLD_DARK, 32, 90)
		b.pressed.connect(func() -> void:
			if link.begins_with("http"):
				OS.shell_open(link)
			elif main.SCREENS.has(link):
				main.show_screen(link))
		v.add_child(b)
	return card


func _show_chest(opened: Dictionary) -> void:
	var vb: VBoxContainer = main.open_modal("CHEST OPENED!", UITheme.BLUE, false, 860)
	vb.add_child(preload("res://scripts/screens/BattleScreen.gd").chest_reward_view(opened))
	var ok := UITheme.primary_button("Collect", 44, 110)
	ok.pressed.connect(main.close_modal)
	vb.add_child(ok)


# --- Login calendar ----------------------------------------------------------------
func _check_login() -> void:
	if main == null or main.has_modal():
		return
	var info := GameManager.check_login_reward()
	if info.is_empty() or OS.get_cmdline_user_args().has("--selftest"):
		return
	var vb: VBoxContainer = main.open_modal("DAILY LOGIN · DAY %d" % int(info["day"]), UITheme.GOLD_DARK, false, 900)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 8)
	vb.add_child(grid)
	var rewards: Array = LiveOps.get_list("login.rewards", [60, 80, 100, 130, 160, 200, 300])
	for d in 7:
		var p := PanelContainer.new()
		var today := d + 1 == int(info["day"])
		var past := d + 1 < int(info["day"])
		p.add_theme_stylebox_override("panel", UITheme.box(UITheme.GOLD if today else (Color("#2A3060") if not past else Color("#14855E")), Color.BLACK, 14, 4, 0, 6))
		var cv := VBoxContainer.new()
		cv.add_child(UITheme.label("D%d" % (d + 1), 24, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		var ic := IconRect.new()
		ic.kind = "chest_gold" if d == 6 else "coin"
		ic.custom_minimum_size = Vector2(80, 60)
		cv.add_child(ic)
		cv.add_child(UITheme.label(str(rewards[mini(d, rewards.size() - 1)]), 22, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		p.add_child(cv)
		grid.add_child(p)
	vb.add_child(UITheme.rich("Come back every day! Day 7 gives a [b]Gold Chest[/b].", 30, UITheme.INK, true))
	var specs := [["Claim", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
		main.close_modal()
		var chest := GameManager.claim_login_reward(info, 1)
		AudioSynth.play_coin()
		if not chest.is_empty():
			_show_chest(chest)]]
	if LiveOps.get_bool("rewards.doubleWithVideo", true) and Studio.rewarded_enabled("doubleCoins"):
		specs.push_front(["x2 (video)", UITheme.RED, UITheme.RED_DARK, func() -> void:
			Studio.show_rewarded("doubleCoins", func() -> void:
				main.close_modal()
				var chest := GameManager.claim_login_reward(info, 2)
				AudioSynth.play_coin()
				if not chest.is_empty():
					_show_chest(chest))])
	main.modal_buttons(vb, specs)


## Little animated monster for the stage card.
class _MonsterIcon extends Control:
	var boss := false
	var _t := 0.0

	func _process(d: float) -> void:
		_t += d
		queue_redraw()

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.34
		var e := {"type": "boss" if boss else "brute", "r": r, "hit": 0.0, "id": 1, "slow_t": 0.0, "poison_t": 0.0, "hp": 1.0, "max": 1.0}
		UnitArt.paint_enemy(self, size / 2.0 + Vector2(0, r * 0.15), e, _t)
