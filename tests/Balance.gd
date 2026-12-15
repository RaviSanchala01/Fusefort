extends Node
## Balance check: the bot plays stages with a given card level. Run:
##   godot --headless --path . res://tests/Balance.tscn -- --levels=1 --from=1 --to=10 --runs=3

func _ready() -> void:
	var lv := 1
	var from := 1
	var to := 10
	var runs := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--levels="): lv = int(a.substr(9))
		if a.begins_with("--from="): from = int(a.substr(7))
		if a.begins_with("--to="): to = int(a.substr(5))
		if a.begins_with("--runs="): runs = int(a.substr(7))
	var levels := {}
	for t in Defs.UNIT_ORDER:
		levels[t] = lv
	for st in range(from, to + 1):
		var line := "stage %2d (waves %2d, hp x%.2f) L%d:" % [st, Defs.stage_waves(st), Defs.stage_hp_mult(st), lv]
		var wins := 0
		for r in runs:
			var sim := BattleSim.new()
			sim.setup(Defs.stage_info(st), ["archer", "frost", "mage", "bomb"], levels, 1000 + r * 31 + st)
			var res := sim.bot_run()
			if res["won"]: wins += 1
			line += "  %s w%d h%d %ds" % ["WIN " if res["won"] else "lose", res["wave"], res["hearts"], int(res["time"])]
		print(line, "   -> ", wins, "/", runs)
	get_tree().quit()
