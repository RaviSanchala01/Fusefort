extends Control
## Stage select: 40 stages in 4 worlds. Boss every 5th stage, stars, locks.

var main: Node


func build_header(slot: HBoxContainer) -> void:
	slot.add_child(UITheme.pill("%d / %d" % [GameManager.total_stars(), Defs.STAGE_COUNT * 3], UITheme.GOLD_DARK, Color("#7A5206"), "star", 34))


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 18)
	scroll.add_child(col)
	var focus: Control = null
	for wi in Defs.WORLDS.size():
		var w: Dictionary = Defs.WORLDS[wi]
		var accent := Color(w["accent"])
		var first := wi * 10 + 1
		var locked_world := first > GameManager.unlocked_stage
		var head := UITheme.label("%s%s" % [str(w["name"]).to_upper(), "  (locked)" if locked_world else ""], 40, accent if not locked_world else UITheme.INK_SOFT, Color(0, 0, 0, 0))
		col.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 14)
		col.add_child(grid)
		for k in 10:
			var n := first + k
			var b := _stage_button(n, accent)
			grid.add_child(b)
			if n == GameManager.next_stage():
				focus = b
	if focus:
		(func() -> void:
			await get_tree().process_frame
			scroll.ensure_control_visible(focus)).call_deferred()


func _stage_button(n: int, accent: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(180, 180)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unlocked := n <= GameManager.unlocked_stage
	var current := n == GameManager.next_stage() and GameManager.highest_cleared() < Defs.STAGE_COUNT
	var boss := Defs.is_boss_stage(n)
	var bg := Color("#1B2147")
	var edge := Color("#3A4590")
	if current:
		bg = accent.darkened(0.2)
		edge = accent.darkened(0.55)
	elif unlocked:
		bg = Color("#24306A")
		edge = accent.darkened(0.4)
	if boss and unlocked and not current:
		bg = Color("#4A1240")
		edge = Color("#B0208C")
	UITheme.style_button(b, bg, edge, 30)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	b.add_child(v)
	if not unlocked:
		var lk := IconRect.new()
		lk.kind = "lock"
		lk.custom_minimum_size = Vector2(0, 70)
		v.add_child(lk)
		v.add_child(_lbl(str(n), 30, UITheme.INK_SOFT))
		b.disabled = true
		return b
	if boss:
		var sk := IconRect.new()
		sk.kind = "skull"
		sk.custom_minimum_size = Vector2(0, 44)
		v.add_child(sk)
	v.add_child(_lbl(str(n), 52 if not boss else 42, Color.WHITE))
	var stars := HBoxContainer.new()
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars.add_theme_constant_override("separation", 0)
	var got := GameManager.stars_for(n)
	for i in 3:
		var s := IconRect.new()
		s.kind = "star" if i < got else "star_empty"
		s.custom_minimum_size = Vector2(38, 38)
		s.modulate.a = 1.0 if i < got else 0.35
		stars.add_child(s)
	v.add_child(stars)
	b.pressed.connect(func() -> void: _confirm(n))
	return b


func _lbl(t: String, size: int, c: Color) -> Label:
	var l := UITheme.label(t, size, c, Color(0, 0, 0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _confirm(n: int) -> void:
	var inf := GameManager.stage_info(n)
	var vb: VBoxContainer = main.open_modal("STAGE %d" % n, Color(inf["world"]["accent"]).darkened(0.35), true, 840)
	var lines := ["[b]%s[/b]" % inf["world"]["name"], "%d waves%s" % [int(inf["waves"]), "  ·  BOSS STAGE" if inf["boss"] else ""]]
	var need := int(ceil(Defs.needed_level(n)))
	var avg := 0.0
	for t in GameManager.deck:
		avg += GameManager.card_level(t)
	avg /= 4.0
	lines.append("Suggested card level: %d  (your deck: %.1f)" % [need, avg])
	if GameManager.stars_for(n) > 0:
		lines.append("Replay reward: half coins + Wooden Chest")
	else:
		lines.append("First clear: coins + %s" % ("Gold Chest + 10 gems" if inf["boss"] else "Silver Chest"))
	vb.add_child(UITheme.rich("\n".join(lines), 34, UITheme.INK, true))
	var go := UITheme.primary_button("BATTLE!", 50, 120)
	go.pressed.connect(func() -> void:
		main.close_modal()
		main.start_battle(GameManager.stage_info(n)))
	vb.add_child(go)
