extends Node
## For each card level, find the largest HP multiplier the bot still beats (stage 20 layout).
func _ready() -> void:
	for lv in [1, 4, 7, 10]:
		var levels := {}
		for t in Defs.UNIT_ORDER:
			levels[t] = lv
		var m := 4.0
		var best := 0.0
		while m < 400.0:
			var ok := true
			for r in 3:
				var inf := Defs.stage_info(29)
				inf["hp_mult"] = m
				var sim := BattleSim.new()
				sim.setup(inf, ["archer", "frost", "mage", "bomb"], levels, 77 + r * 13)
				if not sim.bot_run()["won"]:
					ok = false
					break
			if not ok:
				break
			best = m
			m *= 1.1
		print("L%d  max hp mult %.1f" % [lv, best])
	get_tree().quit()
