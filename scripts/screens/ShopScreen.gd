extends Control
## Shop: starter pack, VIP No-Ads, gem packs (real money), chests + coins (gems), free video coins.

var main: Node

const COIN_PACKS := [[100, 1500], [400, 7000]]


func build_header(slot: HBoxContainer) -> void:
	slot.add_child(UITheme.label("SHOP", 50, UITheme.GOLD, Color("#5A3A08")))


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 20)
	scroll.add_child(col)
	Studio.log_event("shop_open")

	if not GameManager.starter_bought and LiveOps.get_bool("shop.starterPack.enabled", true):
		col.add_child(_offer("chest_epic", "STARTER PACK", "One-time offer: Epic Chest (110 cards) + 250 gems + 3,000 coins", Studio.product_price("starter_pack"), UITheme.PURPLE, func() -> void: _buy("starter_pack")))
	if not GameManager.no_ads:
		col.add_child(_offer("noads", "VIP NO-ADS", "Removes all full-screen and banner ads forever. Reward videos stay optional.", Studio.product_price(LiveOps.get_str("shop.removeAdsProductId", "remove_ads")), UITheme.RED, func() -> void: _buy(LiveOps.get_str("shop.removeAdsProductId", "remove_ads"))))

	col.add_child(UITheme.label("GEMS", 36, UITheme.SKY))
	var gems := HBoxContainer.new()
	gems.add_theme_constant_override("separation", 14)
	col.add_child(gems)
	for id in ["gems_small", "gems_medium", "gems_large"]:
		gems.add_child(_tile("gem", "%s gems" % UITheme.format_int(int(Studio.PRODUCT_GEMS[id])), Studio.product_price(id), UITheme.SKY, func() -> void: _buy(id), "BEST VALUE" if id == "gems_large" else ""))

	col.add_child(UITheme.label("CHESTS", 36, UITheme.GOLD))
	var chests := HBoxContainer.new()
	chests.add_theme_constant_override("separation", 14)
	col.add_child(chests)
	for kind in ["gold", "epic"]:
		var c: Dictionary = Defs.CHESTS[kind]
		var price := int(Defs.CHEST_GEM_PRICE[kind])
		chests.add_child(_tile("chest_" + kind, "%s\n%d cards" % [c["name"], int(c["copies"])], "%d gems" % price, Color(c["color"]), func() -> void: _buy_chest(kind)))

	col.add_child(UITheme.label("COINS", 36, UITheme.GOLD))
	var coins := HBoxContainer.new()
	coins.add_theme_constant_override("separation", 14)
	col.add_child(coins)
	if Studio.rewarded_enabled("freeCoins"):
		var amt := LiveOps.get_int("economy.videoCoins", 120)
		coins.add_child(_tile("video", "%d coins" % amt, "FREE", UITheme.RED, func() -> void:
			Studio.show_rewarded("freeCoins", func() -> void:
				GameManager.add_coins(amt)
				AudioSynth.play_coin()
				main.toast("+%d coins!" % amt)
				main.show_screen("shop"))))
	for pk in COIN_PACKS:
		coins.add_child(_tile("coin", "%s coins" % UITheme.format_int(int(pk[1])), "%d gems" % int(pk[0]), UITheme.GOLD, func() -> void:
			if GameManager.spend_gems(int(pk[0])):
				GameManager.add_coins(int(pk[1]))
				AudioSynth.play_coin()
				main.toast("+%s coins!" % UITheme.format_int(int(pk[1])))
			else:
				main.toast("Not enough gems.")))

	var restore := UITheme.make_button("Restore purchases", UITheme.GREY, UITheme.GREY_DARK, 30, 90)
	restore.pressed.connect(func() -> void:
		Studio.restore_purchases()
		main.toast("Purchases restored."))
	col.add_child(restore)


func _offer(icon: String, title: String, desc: String, price: String, c: Color, cb: Callable) -> Control:
	var card := UITheme.card(c.darkened(0.6), c.darkened(0.2), 24)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	card.add_child(h)
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(150, 150)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UITheme.label(title, 40, Color.WHITE, c.darkened(0.5)))
	v.add_child(UITheme.rich(desc, 28, UITheme.INK))
	var b := UITheme.make_button(price, UITheme.GREEN, UITheme.GREEN_DARK, 36, 96)
	b.pressed.connect(cb)
	v.add_child(b)
	h.add_child(v)
	return card


func _tile(icon: String, title: String, price: String, c: Color, cb: Callable, tag: String = "") -> Control:
	var card := UITheme.card(Color("#1B2147"), c.darkened(0.3), 16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	if tag != "":
		v.add_child(UITheme.label(tag, 22, UITheme.PINK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(0, 110)
	v.add_child(ic)
	var l := UITheme.label(title, 28, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var b := UITheme.make_button(price, UITheme.GREEN, UITheme.GREEN_DARK, 30, 84)
	b.pressed.connect(cb)
	v.add_child(b)
	return card


func _buy(id: String) -> void:
	Studio.purchase(id, func(ok: bool) -> void:
		if ok:
			main.toast("Thank you! Purchase complete.")
			main.show_screen("shop"))


func _buy_chest(kind: String) -> void:
	var opened := GameManager.buy_chest_with_gems(kind)
	if opened.is_empty():
		main.toast("Not enough gems.")
		return
	AudioSynth.play_unlock()
	var vb: VBoxContainer = main.open_modal("CHEST OPENED!", UITheme.BLUE, false, 860)
	vb.add_child(preload("res://scripts/screens/BattleScreen.gd").chest_reward_view(opened))
	var ok := UITheme.primary_button("Collect", 44, 110)
	ok.pressed.connect(main.close_modal)
	vb.add_child(ok)
