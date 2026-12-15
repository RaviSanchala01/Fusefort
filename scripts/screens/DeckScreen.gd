extends Control
## Deck: choose 4 of 6 units, upgrade cards with copies (from chests) + coins.

var main: Node


func build_header(slot: HBoxContainer) -> void:
	slot.add_child(UITheme.label("DECK", 50, UITheme.NEON, Color("#0A3D2E")))


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 20)
	scroll.add_child(col)

	col.add_child(UITheme.label("BATTLE DECK (4 units)", 34, UITheme.INK_SOFT))
	var deck_row := HBoxContainer.new()
	deck_row.add_theme_constant_override("separation", 14)
	col.add_child(deck_row)
	for t in GameManager.deck:
		deck_row.add_child(_card(t, true))
	col.add_child(UITheme.label("ALL UNITS  ·  tap a card for details", 34, UITheme.INK_SOFT))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	col.add_child(grid)
	for t in Defs.UNIT_ORDER:
		grid.add_child(_card(t, false))
	col.add_child(UITheme.rich("Cards come from chests. Win stages, open the free chest every few hours, or buy chests in the Shop.", 28, UITheme.INK_SOFT, true))


func refresh() -> void:
	pass


func _card(t: String, in_deck_row: bool) -> Control:
	var u: Dictionary = Defs.UNITS[t]
	var col := Defs.unit_color(t)
	var unlocked := GameManager.is_unlocked(t)
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 300 if not in_deck_row else 250)
	UITheme.style_button(b, col.darkened(0.72) if unlocked else Color("#151A36"), col.darkened(0.3) if unlocked else Color("#2A3060"), 26)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 10
	v.offset_right = -10
	v.offset_top = 10
	v.offset_bottom = -10
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	b.add_child(v)
	var ic := IconRect.new()
	ic.kind = "unit_" + t
	ic.custom_minimum_size = Vector2(0, 110 if not in_deck_row else 100)
	if not unlocked:
		ic.modulate = Color(0.3, 0.3, 0.4)
	v.add_child(ic)
	v.add_child(_lbl(u["name"], 32, Color.WHITE))
	if not unlocked:
		v.add_child(_lbl("Clear stage %d" % int(Defs.UNLOCK_AT.get(t, 1)), 24, UITheme.INK_SOFT))
	else:
		v.add_child(_lbl("Lv %d" % GameManager.card_level(t), 30, col))
		if not in_deck_row:
			var need := GameManager.upgrade_need(t)
			var pb := UITheme.progress_bar(UITheme.GREEN if GameManager.can_upgrade_card(t) else col, Color("#0A0F24"), 26)
			pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if need.is_empty():
				pb.max_value = 1
				pb.value = 1
			else:
				pb.max_value = maxi(1, int(need["copies"]))
				pb.value = mini(GameManager.card_copies(t), int(need["copies"]))
			v.add_child(pb)
			v.add_child(_lbl("MAX" if need.is_empty() else "%d/%d" % [GameManager.card_copies(t), int(need["copies"])], 24, UITheme.INK))
			if GameManager.can_upgrade_card(t):
				v.add_child(_lbl("UPGRADE!", 26, UITheme.NEON))
		elif GameManager.can_upgrade_card(t):
			v.add_child(_lbl("UPGRADE!", 24, UITheme.NEON))
	b.pressed.connect(func() -> void: _details(t))
	return b


func _lbl(text: String, size: int, c: Color) -> Label:
	var l := UITheme.label(text, size, c, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _details(t: String) -> void:
	var u: Dictionary = Defs.UNITS[t]
	var col := Defs.unit_color(t)
	var lv := GameManager.card_level(t)
	var vb: VBoxContainer = main.open_modal(str(u["name"]).to_upper(), col.darkened(0.35), true, 900)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	vb.add_child(top)
	var ic := IconRect.new()
	ic.kind = "unit_" + t
	ic.custom_minimum_size = Vector2(180, 180)
	top.add_child(ic)
	var dmg := float(u["dmg"]) * (1.0 + Defs.CARD_LEVEL_BONUS * (lv - 1))
	var next := float(u["dmg"]) * (1.0 + Defs.CARD_LEVEL_BONUS * lv)
	var info := "[b]Level %d[/b]\n%s\n\nDamage (1★): [b]%d[/b]%s\nAttack every %.2f s\n%s damage" % [
		lv, u["desc"], int(dmg), ("  →  [color=#2EE6A6]%d[/color]" % int(next)) if lv < Defs.MAX_CARD_LEVEL else "",
		float(u["interval"]), "Magic (ignores armour)" if u["kind"] == "magic" else "Physical"]
	top.add_child(UITheme.rich(info, 30, UITheme.INK))
	if not GameManager.is_unlocked(t):
		vb.add_child(UITheme.rich("Unlocks when you clear [b]stage %d[/b]." % int(Defs.UNLOCK_AT.get(t, 1)), 32, UITheme.GOLD, true))
		return
	var need := GameManager.upgrade_need(t)
	if not need.is_empty():
		var up := UITheme.make_button("UPGRADE  ·  %s coins" % UITheme.format_int(int(need["coins"])), UITheme.GREEN, UITheme.GREEN_DARK, 38, 120)
		up.disabled = not GameManager.can_upgrade_card(t)
		vb.add_child(UITheme.label("Cards: %d / %d" % [GameManager.card_copies(t), int(need["copies"])], 30, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		up.pressed.connect(func() -> void:
			if GameManager.upgrade_card(t):
				AudioSynth.play_unlock()
				main.close_modal()
				main.toast("%s is now level %d!" % [u["name"], GameManager.card_level(t)])
				main.show_screen("deck")
			elif GameManager.coins < int(need["coins"]) and LiveOps.get_bool("shop.notEnoughCoinsOpensShop", true):
				main.close_modal()
				main.toast("Not enough coins.")
				main.show_screen("shop"))
		vb.add_child(up)
	if not GameManager.deck.has(t):
		vb.add_child(UITheme.label("Put in deck instead of:", 30, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		vb.add_child(row)
		for i in 4:
			var old: String = GameManager.deck[i]
			var sb := UITheme.icon_button("unit_" + old, Defs.unit_color(old).darkened(0.6), Defs.unit_color(old).darkened(0.2), 150)
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb.pressed.connect(func() -> void:
				GameManager.set_deck_slot(i, t)
				main.close_modal()
				main.toast("%s joined your deck!" % u["name"])
				main.show_screen("deck"))
			row.add_child(sb)
	else:
		vb.add_child(UITheme.label("In your battle deck", 30, UITheme.NEON, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
