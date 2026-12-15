extends Control
## Root controller: backdrop, top HUD, bottom navigation, screen switching, modals, toasts,
## and the simulated ad / purchase / review screens used by the Studio kit.

const SCREENS := {
	"home": preload("res://scripts/screens/HomeScreen.gd"),
	"stages": preload("res://scripts/screens/StagesScreen.gd"),
	"deck": preload("res://scripts/screens/DeckScreen.gd"),
	"shop": preload("res://scripts/screens/ShopScreen.gd"),
	"gameplay": preload("res://scripts/screens/BattleScreen.gd"),
}
const NAV := [["home", "Battle", "swords"], ["stages", "Stages", "map"], ["deck", "Deck", "deck"], ["shop", "Shop", "shop"]]

var backdrop: Control
var ui_layer: CanvasLayer
var modal_layer: CanvasLayer
var top_hud: HBoxContainer
var header_slot: HBoxContainer
var coins_pill: PanelContainer
var gems_pill: PanelContainer
var screen_host: Control
var banner_slot: PanelContainer
var bottom_nav: HBoxContainer
var nav_buttons := {}
var current: Control
var current_name := ""
var _modal: Control
var _modal_stack: Array[Control] = []
var _toast: PanelContainer
var _safe: MarginContainer
var _t := 0.0


func _ready() -> void:
	_apply_theme()
	backdrop = Control.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.draw.connect(_draw_backdrop)
	add_child(backdrop)

	ui_layer = CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)
	var safe := _safe_margin()
	_safe = safe
	ui_layer.add_child(safe)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	safe.add_child(col)

	top_hud = HBoxContainer.new()
	top_hud.add_theme_constant_override("separation", 10)
	top_hud.custom_minimum_size = Vector2(0, 120)
	col.add_child(top_hud)
	header_slot = HBoxContainer.new()
	header_slot.add_theme_constant_override("separation", 10)
	header_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_slot.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_hud.add_child(header_slot)
	coins_pill = UITheme.pill("0", UITheme.GOLD, UITheme.GOLD_DARK, "coin", 34)
	gems_pill = UITheme.pill("0", UITheme.SKY, UITheme.SKY_DARK, "gem", 34)
	for p in [coins_pill, gems_pill]:
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_hud.add_child(p)
	coins_pill.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed: show_screen("shop"))
	gems_pill.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed: show_screen("shop"))
	var gear := UITheme.icon_button("gear", UITheme.BLUE, UITheme.BLUE_DARK, 96)
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear.pressed.connect(show_settings)
	top_hud.add_child(gear)

	screen_host = Control.new()
	screen_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen_host.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(screen_host)

	banner_slot = PanelContainer.new()
	banner_slot.custom_minimum_size = Vector2(0, 100)
	banner_slot.add_theme_stylebox_override("panel", UITheme.box(Color(0.05, 0.07, 0.16, 0.95), Color.BLACK, 12, 0, 0, 8))
	banner_slot.add_child(UITheme.label("TEST AD · banner 320x50 (simulated)", 26, Color("#B0BEC5"), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(banner_slot)

	bottom_nav = HBoxContainer.new()
	bottom_nav.add_theme_constant_override("separation", 0)
	bottom_nav.custom_minimum_size = Vector2(0, 150)
	col.add_child(bottom_nav)
	for n in NAV:
		var b := _nav_button(n[0], n[1], n[2])
		bottom_nav.add_child(b)
		nav_buttons[n[0]] = b

	modal_layer = CanvasLayer.new()
	modal_layer.layer = 10
	add_child(modal_layer)

	Studio.host = self
	GameManager.currency_changed.connect(_refresh_hud)
	GameManager.progress_changed.connect(_refresh_hud)
	LiveOps.updated.connect(_apply_live_messages)
	Studio.ads_state_changed.connect(_update_banner)
	_refresh_hud()
	show_screen("home")
	_apply_live_messages()

	if OS.get_cmdline_user_args().has("--selftest") or OS.get_cmdline_user_args().has("--shots"):
		var st: Node = load("res://tests/SelfTest.gd").new()
		st.main = self
		add_child(st)


func _process(delta: float) -> void:
	_t += delta
	if int(_t * 4.0) != int((_t - delta) * 4.0):
		backdrop.queue_redraw()


func _apply_theme() -> void:
	var t := Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Nunito", "Baloo 2", "Fredoka", "Arial Rounded MT Bold", "Roboto", "Noto Sans", "sans-serif"])
	f.font_weight = 800
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	t.default_font = f
	t.default_font_size = 36
	t.set_color("font_color", "Label", UITheme.INK)
	get_window().theme = t
	theme = t


func _safe_margin() -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_top", 48)
	m.add_theme_constant_override("margin_bottom", 48)
	m.add_theme_constant_override("margin_left", 32)
	m.add_theme_constant_override("margin_right", 32)
	return m


func _nav_button(id: String, caption: String, icon: String) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 150)
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("id", id)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(0, 84)
	v.add_child(ic)
	var l := UITheme.label(caption, 32, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	l.name = "Caption"
	var dot := ColorRect.new()
	dot.name = "Dot"
	dot.color = UITheme.PINK
	dot.size = Vector2(22, 22)
	dot.position = Vector2(20, 14)
	dot.visible = false
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(dot)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	b.add_child(v)
	b.pressed.connect(func() -> void:
		UITheme.bounce(b)
		show_screen(id))
	return b


func _style_nav() -> void:
	var i := 0
	for id in nav_buttons:
		var b: Button = nav_buttons[id]
		var active: bool = id == current_name
		var bg := UITheme.PURPLE if active else Color("#1B2147")
		var edge := UITheme.PURPLE_DARK if active else Color("#3A4590")
		var sb := UITheme.box(bg, edge, 0, 6, 0, 0)
		if i == 0:
			sb.corner_radius_top_left = 24
			sb.corner_radius_bottom_left = 24
		if i == nav_buttons.size() - 1:
			sb.corner_radius_top_right = 24
			sb.corner_radius_bottom_right = 24
		for s in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(s, sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		for c in b.get_child(0).get_children():
			if c is Label:
				c.add_theme_color_override("font_color", Color.WHITE if active else UITheme.INK_SOFT)
				c.add_theme_constant_override("outline_size", 6 if active else 0)
				c.add_theme_color_override("font_outline_color", UITheme.PURPLE_DARK)
		i += 1


# --- Screens ----------------------------------------------------------------
func show_screen(screen_name: String, params: Dictionary = {}) -> void:
	if not SCREENS.has(screen_name):
		return
	close_all_modals()
	if current:
		current.queue_free()
		current = null
	var s: Control = SCREENS[screen_name].new()
	s.set("main", self)
	if s.has_method("setup"):
		s.setup(params)
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	current = s
	current_name = screen_name
	screen_host.add_child(s)
	var full := screen_name == "gameplay"
	top_hud.visible = not full
	bottom_nav.visible = not full
	for c in header_slot.get_children():
		c.queue_free()
	if s.has_method("build_header"):
		s.build_header(header_slot)
	_style_nav()
	_update_banner()
	s.modulate.a = 0.0
	var tw := s.create_tween()
	tw.tween_property(s, "modulate:a", 1.0, 0.18)
	Studio.log_event("screen_view", {"screen": screen_name})


func _update_banner() -> void:
	var where := "gameplay" if current_name == "gameplay" else "menus"
	var show := Studio.banner_visible(where)
	Studio.update_banner(where)
	# The grey placeholder strip only appears in SIMULATED mode (editor / desktop).
	banner_slot.visible = show and Studio.is_simulated()


## Real banner sits at the bottom edge of the screen: push the UI up by its height.
func set_banner_inset(px: int) -> void:
	var win_h := float(DisplayServer.window_get_size().y)
	var vp_h := get_viewport().get_visible_rect().size.y
	var inset := int(px * vp_h / max(1.0, win_h)) if px > 0 else 0
	_safe.add_theme_constant_override("margin_bottom", 48 if inset == 0 else inset + 12)


func _refresh_hud() -> void:
	UITheme.set_pill_text(coins_pill, UITheme.format_int(GameManager.coins))
	UITheme.set_pill_text(gems_pill, UITheme.format_int(GameManager.gems))
	if nav_buttons.has("deck"):
		var dot: Control = nav_buttons["deck"].get_node_or_null("Dot")
		if dot:
			dot.visible = GameManager.any_upgrade_ready()
	if current and current.has_method("refresh"):
		current.refresh()


## Starts a battle. info = GameManager.stage_info(n) or GameManager.daily_info().
func start_battle(info: Dictionary) -> void:
	show_screen("gameplay", {"info": info})


# --- Modals -----------------------------------------------------------------
func open_modal(title: String = "", accent: Color = UITheme.BLUE, closable: bool = true, width: int = 900) -> VBoxContainer:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.08, 0.15, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var safe := _safe_margin()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(safe)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(center)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	outer.custom_minimum_size = Vector2(width, 0)
	center.add_child(outer)
	if title != "":
		var head := PanelContainer.new()
		var hs := UITheme.box(accent, accent.darkened(0.3), 24, 6, 0, 24)
		hs.corner_radius_bottom_left = 0
		hs.corner_radius_bottom_right = 0
		head.add_theme_stylebox_override("panel", hs)
		var hh := HBoxContainer.new()
		head.add_child(hh)
		var tl := UITheme.label(title, 46, Color.WHITE, accent.darkened(0.45), HORIZONTAL_ALIGNMENT_CENTER)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hh.add_child(tl)
		if closable:
			var x := UITheme.icon_button("close", UITheme.RED, UITheme.RED_DARK, 76)
			x.pressed.connect(close_modal)
			hh.add_child(x)
		outer.add_child(head)
	var card := UITheme.card()
	if title != "":
		var cs: StyleBoxFlat = card.get_theme_stylebox("panel").duplicate()
		cs.corner_radius_top_left = 0
		cs.corner_radius_top_right = 0
		card.add_theme_stylebox_override("panel", cs)
	outer.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 24)
	card.add_child(vb)
	outer.resized.connect(func() -> void: outer.pivot_offset = outer.size / 2.0)
	outer.scale = Vector2(0.86, 0.86)
	var tw := outer.create_tween()
	tw.tween_property(outer, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_modal_stack.append(root)
	_modal = root
	return vb


func close_modal() -> void:
	if _modal_stack.is_empty():
		return
	var m: Control = _modal_stack.pop_back()
	if is_instance_valid(m):
		m.queue_free()
	_modal = _modal_stack.back() if not _modal_stack.is_empty() else null


func close_all_modals() -> void:
	while not _modal_stack.is_empty():
		close_modal()


func has_modal() -> bool:
	return not _modal_stack.is_empty()


func modal_buttons(vb: VBoxContainer, specs: Array) -> HBoxContainer:
	## specs: [[text, bg, edge, callable], ...]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	for s in specs:
		var b := UITheme.make_button(s[0], s[1], s[2], 40, 110)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(s[3])
		h.add_child(b)
	vb.add_child(h)
	return h


func toast(text: String) -> void:
	if _toast and is_instance_valid(_toast):
		_toast.queue_free()
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", UITheme.box(Color(0.12, 0.15, 0.22, 0.94), Color.BLACK, 30, 4, 0, 28))
	var l := UITheme.label(text, 34, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(760, 0)
	_toast.add_child(l)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_layer.add_child(_toast)
	_toast.reset_size()
	var vw := get_viewport_rect().size
	_toast.position = Vector2((vw.x - _toast.size.x) / 2.0, vw.y * 0.16)
	_toast.modulate.a = 0.0
	var t := _toast
	var tw := t.create_tween()
	tw.tween_property(t, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.0)
	tw.tween_property(t, "modulate:a", 0.0, 0.3)
	tw.tween_callback(t.queue_free)


# --- Studio hooks (SIMULATED mode) ------------------------------------------
func show_simulated_ad(kind: String, done: Callable) -> void:
	var vb := open_modal("TEST AD", Color("#455A64"), false, 820)
	var what := {"interstitial": "Full-screen ad", "rewarded": "Rewarded video", "app_open": "App-open ad"}
	vb.add_child(UITheme.rich("[b]%s[/b]\nOn the phone AdMob shows a real ad here. This is the simulated test ad used on a computer." % what.get(kind, kind), 34, UITheme.INK, true))
	var ic := IconRect.new()
	ic.kind = "video"
	ic.custom_minimum_size = Vector2(0, 160)
	vb.add_child(ic)
	var btn := UITheme.make_button("Close (2)", UITheme.GREY, UITheme.GREY_DARK, 40, 110)
	btn.disabled = true
	vb.add_child(btn)
	var finished := [false]
	btn.pressed.connect(func() -> void:
		if finished[0]:
			return
		finished[0] = true
		close_modal()
		done.call(true))
	var tw := create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(func() -> void: btn.text = "Close (1)")
	tw.tween_interval(1.0)
	tw.tween_callback(func() -> void:
		btn.text = "Close" if kind != "rewarded" else "Claim reward"
		btn.disabled = false
		UITheme.style_button(btn, UITheme.GREEN, UITheme.GREEN_DARK, 40))


func show_simulated_purchase(id: String, product: Dictionary, done: Callable) -> void:
	var vb := open_modal("TEST PURCHASE", UITheme.PURPLE, false, 820)
	vb.add_child(UITheme.rich("[b]%s[/b]  %s\nGoogle Play Billing takes over here once the plugin is added." % [product.get("title", id), product.get("test_price", "")], 34, UITheme.INK, true))
	modal_buttons(vb, [
		["Cancel", UITheme.GREY, UITheme.GREY_DARK, func() -> void:
			close_modal()
			done.call(false)],
		["Buy", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
			close_modal()
			AudioSynth.play_coin()
			done.call(true)],
	])


## Our own pre-prompt: happy players go to Google Play, unhappy ones to feedback.
func show_review_prompt(on_close: Callable = func() -> void: pass) -> void:
	Studio.log_event("review_prompt")
	var vb := open_modal("ENJOYING FUSE FORT?", UITheme.GOLD_DARK, false, 860)
	vb.add_child(UITheme.rich("Your rating helps other commanders find the fort!", 36, UITheme.INK, true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	for i in 5:
		var star := Button.new()
		star.flat = true
		star.custom_minimum_size = Vector2(130, 130)
		star.focus_mode = Control.FOCUS_NONE
		var ic := IconRect.new()
		ic.kind = "star"
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		star.add_child(ic)
		var rating := i + 1
		star.pressed.connect(func() -> void:
			close_modal()
			if rating >= 4:
				Studio.open_store_review()
				toast("Thank you, Commander!")
				on_close.call()
			else:
				_show_feedback(on_close))
		row.add_child(star)
	var later := UITheme.make_button("Not now", UITheme.GREY, UITheme.GREY_DARK, 36, 96)
	later.pressed.connect(func() -> void:
		close_modal()
		on_close.call())
	vb.add_child(later)


func _show_feedback(on_close: Callable) -> void:
	var vb := open_modal("HELP US IMPROVE", UITheme.BLUE, false, 820)
	vb.add_child(UITheme.rich("Sorry it's not 5 stars yet! Tell us what to fix and we'll work on it.", 34, UITheme.INK, true))
	modal_buttons(vb, [
		["Close", UITheme.GREY, UITheme.GREY_DARK, func() -> void:
			close_modal()
			on_close.call()],
		["Send feedback", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
			close_modal()
			Studio.send_feedback()
			on_close.call()],
	])


func show_settings() -> void:
	var vb := open_modal("SETTINGS", UITheme.BLUE)
	var snd := UITheme.make_button("Sound: " + ("ON" if not AudioSynth.muted else "OFF"), UITheme.SKY, UITheme.SKY_DARK, 40, 110)
	snd.pressed.connect(func() -> void:
		var m := AudioSynth.toggle_mute()
		snd.text = "Sound: " + ("OFF" if m else "ON"))
	vb.add_child(snd)
	var rate := UITheme.make_button("Rate Fuse Fort", UITheme.GOLD, UITheme.GOLD_DARK, 40, 110)
	rate.pressed.connect(func() -> void:
		close_modal()
		show_review_prompt())
	vb.add_child(rate)
	var restore := UITheme.make_button("Restore purchases", UITheme.PURPLE, UITheme.PURPLE_DARK, 40, 110)
	restore.pressed.connect(func() -> void:
		Studio.restore_purchases()
		toast("Purchases restored."))
	vb.add_child(restore)
	if Studio.ads:
		var privacy := UITheme.make_button("Privacy choices", UITheme.GREY, UITheme.GREY_DARK, 36, 100)
		privacy.pressed.connect(func() -> void: Studio.ads.show_privacy_options())
		vb.add_child(privacy)
	vb.add_child(UITheme.label(LiveOps.status_line() + ("  ·  ads: simulated" if Studio.is_simulated() else ("  ·  ads: AdMob TEST units" if Studio.ads.using_test_units() else "  ·  ads: AdMob live")), 26, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))


# --- Live Ops messages ------------------------------------------------------
func _apply_live_messages() -> void:
	if LiveOps.get_bool("maintenance.enabled", false):
		close_all_modals()
		var vb := open_modal("MAINTENANCE", UITheme.ORANGE_DARK, false)
		vb.add_child(UITheme.rich(LiveOps.get_str("maintenance.message", "Back soon!"), 36, UITheme.INK, true))
		return
	if LiveOps.get_int("update.minVersionCode", 0) > LiveOps.APP_VERSION_CODE:
		var forced := LiveOps.get_str("update.mode", "soft") == "forced"
		var vb := open_modal("UPDATE READY", UITheme.GREEN_DARK, false)
		vb.add_child(UITheme.rich(LiveOps.get_str("update.message", "Please update."), 36, UITheme.INK, true))
		var specs := [["Update", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void: OS.shell_open(Studio.STORE_URL)]]
		if not forced:
			specs.push_front(["Later", UITheme.GREY, UITheme.GREY_DARK, close_modal])
		modal_buttons(vb, specs)
	if current and current.has_method("refresh"):
		current.refresh()


# --- Backdrop ---------------------------------------------------------------
func _draw_backdrop() -> void:
	var s := backdrop.size
	var top := Color("#0A0F24")
	var mid := Color("#151C45")
	var bot := Color("#0C1230")
	backdrop.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, s.y * 0.5), Vector2(0, s.y * 0.5)]), PackedColorArray([top, top, mid, mid]))
	backdrop.draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.5), Vector2(s.x, s.y * 0.5), Vector2(s.x, s.y), Vector2(0, s.y)]), PackedColorArray([mid, mid, bot, bot]))
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for i in 90:
		var p := Vector2(r.randf() * s.x, r.randf() * s.y)
		var tw := 0.35 + 0.35 * sin(_t * 1.5 + i)
		backdrop.draw_circle(p, r.randf_range(1.0, 3.2), Color(0.7, 0.8, 1.0, tw * 0.5))
	for g in [[Vector2(0.15, 0.2), Color("#6A1FB0")], [Vector2(0.9, 0.65), Color("#14855E")], [Vector2(0.3, 0.9), Color("#2D37B0")]]:
		var c: Vector2 = g[0] * s
		for k in 6:
			backdrop.draw_circle(c, s.x * (0.12 + k * 0.05), Color(g[1].r, g[1].g, g[1].b, 0.045))
