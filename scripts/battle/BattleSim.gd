class_name BattleSim
extends RefCounted
## Pure battle simulation (no drawing). BattleView draws it; the self-test bot plays it headless.
## Monsters walk the perimeter path around a 4x3 grid. The player summons random units from
## their 4-card deck with mana, fuses two identical units (same type + same stars) into a
## higher star, spends gold on per-type power upgrades or a gamble, and picks a roguelike perk
## every 4 waves.

signal changed
signal sfx(kind: String)
signal wave_started(wave: int)
signal perk_offered(options: Array)
signal finished(won: bool)

const HP_BASE := 62.0
const SPAWN_GAP := 0.62
const BREAK_TIME := 1.8
const INTRO_TIME := 1.5

# --- Setup ---------------------------------------------------------------------
var info: Dictionary
var deck: Array = []
var card_levels: Dictionary = {}
var rng := RandomNumberGenerator.new()

# --- State -----------------------------------------------------------------------
var grid: Array = []              # COLS*ROWS entries: null or {"type", "star", "cd", "pop"}
var enemies: Array = []
var fx: Array = []
var mana: float = 100.0
var gold: int = 0
var hearts: int = 20
var max_hearts: int = 20
var wave: int = 0
var waves_total: int = 10
var summons: int = 0
var power: Dictionary = {}
var perks: Array = []
var state: String = "intro"       # intro | wave | break | perk | won | lost
var selected: int = -1
var revived: bool = false
var time: float = 0.0
var perk_options: Array = []
var stats := {"kills": 0, "merges": 0, "best_star": 1, "leaked": 0, "summons": 0, "gambles": 0, "lucky": 0}

var _queue: Array = []
var _spawn_t := 0.0
var _timer := 0.0
var _next_id := 1
var _path_len := 0.0
var _seg_len: Array = []
var _modifier := ""
var _p := {}   # tunables read once from LiveOps


func setup(stage_info: Dictionary, deck_ids: Array, levels: Dictionary, seed_value: int = 0) -> void:
	info = stage_info
	deck = deck_ids.duplicate()
	card_levels = levels.duplicate()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	_modifier = str(info.get("modifier", ""))
	_p = {
		"start_mana": float(LiveOps.get_int("fusefort.startMana", 100)),
		"summon_base": float(LiveOps.get_int("fusefort.summonBaseCost", 10)),
		"summon_step": float(LiveOps.get_int("fusefort.summonCostStep", 5)),
		"wave_gold": float(LiveOps.get_int("fusefort.waveGold", 20)),
		"gamble_cost": LiveOps.get_int("fusefort.gambleCost", 50),
		"gamble_chance": LiveOps.get_float("fusefort.gambleChance", 0.5),
		"hearts": LiveOps.get_int("fusefort.hearts", 20),
	}
	grid.clear()
	grid.resize(Defs.COLS * Defs.ROWS)
	waves_total = int(info.get("waves", 10))
	max_hearts = 8 if _modifier == "glass" else int(_p["hearts"])
	hearts = max_hearts
	mana = _p["start_mana"]
	gold = 0
	for t in deck:
		power[t] = 0
	_seg_len.clear()
	_path_len = 0.0
	for i in Defs.PATH.size() - 1:
		var l: float = (Defs.PATH[i + 1] - Defs.PATH[i]).length()
		_seg_len.append(l)
		_path_len += l
	state = "intro"
	_timer = INTRO_TIME


# --- Path -------------------------------------------------------------------------
func path_length() -> float:
	return _path_len


func pos_at(s: float) -> Vector2:
	var d := clampf(s, 0.0, _path_len)
	for i in _seg_len.size():
		if d <= _seg_len[i] or i == _seg_len.size() - 1:
			return Defs.PATH[i].lerp(Defs.PATH[i + 1], clampf(d / _seg_len[i], 0.0, 1.0))
		d -= _seg_len[i]
	return Defs.PATH[-1]


func cell_rect(i: int) -> Rect2:
	var gw := Defs.COLS * Defs.CELL + (Defs.COLS - 1) * Defs.GAP
	var gh := Defs.ROWS * Defs.CELL + (Defs.ROWS - 1) * (Defs.GAP + 24.0)
	var origin := Vector2((Defs.BOARD.x - gw) / 2.0, (Defs.BOARD.y - gh) / 2.0 + 10.0)
	var c := i % Defs.COLS
	var r := i / Defs.COLS
	return Rect2(origin + Vector2(c * (Defs.CELL + Defs.GAP), r * (Defs.CELL + Defs.GAP + 24.0)), Vector2(Defs.CELL, Defs.CELL))


func cell_center(i: int) -> Vector2:
	return cell_rect(i).get_center()


# --- Economy ------------------------------------------------------------------------
func summon_cost() -> int:
	var c: float = _p["summon_base"] + _p["summon_step"] * summons
	if _modifier == "drought":
		c *= 1.4
	if perks.has("thrift"):
		c *= 0.8
	return int(round(c))


func free_slots() -> Array:
	var out := []
	for i in grid.size():
		if grid[i] == null:
			out.append(i)
	return out


func can_summon() -> bool:
	return _active() and mana >= summon_cost() and not free_slots().is_empty()


func summon() -> int:
	if not can_summon():
		return -1
	mana -= summon_cost()
	summons += 1
	stats["summons"] += 1
	var slots := free_slots()
	var i: int = slots[rng.randi_range(0, slots.size() - 1)]
	var t: String = deck[rng.randi_range(0, deck.size() - 1)]
	grid[i] = {"type": t, "star": 1, "cd": rng.randf_range(0.1, 0.5), "pop": 1.0}
	_fx_text(cell_center(i), "+1", Defs.unit_color(t))
	sfx.emit("summon")
	changed.emit()
	return i


func power_cost(t: String) -> int:
	var lv := int(power.get(t, 0))
	return Defs.POWER_COST[lv] if lv < Defs.POWER_MAX else -1


func can_power(t: String) -> bool:
	var c := power_cost(t)
	return _active() and c > 0 and gold >= c


func power_up(t: String) -> bool:
	if not can_power(t):
		return false
	gold -= power_cost(t)
	power[t] = int(power[t]) + 1
	for i in grid.size():
		if grid[i] != null and grid[i]["type"] == t:
			grid[i]["pop"] = 1.0
	sfx.emit("power")
	changed.emit()
	return true


func gamble_cost() -> int:
	return int(_p["gamble_cost"])


func can_gamble() -> bool:
	if not _active() or gold < gamble_cost():
		return false
	for u in grid:
		if u != null and int(u["star"]) < Defs.MAX_STAR:
			return true
	return false


## 50% (Live Ops) chance: a random unit gains a star. Returns true when lucky.
func gamble() -> bool:
	if not can_gamble():
		return false
	gold -= gamble_cost()
	stats["gambles"] += 1
	var cands := []
	for i in grid.size():
		if grid[i] != null and int(grid[i]["star"]) < Defs.MAX_STAR:
			cands.append(i)
	var lucky := rng.randf() < float(_p["gamble_chance"])
	if lucky:
		var i: int = cands[rng.randi_range(0, cands.size() - 1)]
		grid[i]["star"] = int(grid[i]["star"]) + 1
		grid[i]["pop"] = 1.0
		stats["best_star"] = maxi(stats["best_star"], int(grid[i]["star"]))
		stats["lucky"] += 1
		_fx_text(cell_center(i), "LUCKY! +1★", Color("#FFE14D"))
		sfx.emit("lucky")
	else:
		_fx_text(Defs.BOARD / 2.0, "So close…", Color("#9AA3C7"))
		sfx.emit("miss")
	changed.emit()
	return lucky


func add_mana(n: int) -> void:
	mana += n
	changed.emit()


# --- Merging -----------------------------------------------------------------------
func can_merge(a: int, b: int) -> bool:
	if a == b or a < 0 or b < 0 or grid[a] == null or grid[b] == null:
		return false
	return grid[a]["type"] == grid[b]["type"] and int(grid[a]["star"]) == int(grid[b]["star"]) and int(grid[a]["star"]) < Defs.MAX_STAR


func merge(a: int, b: int) -> bool:
	if not can_merge(a, b):
		return false
	var star := int(grid[b]["star"]) + 1
	grid[b]["star"] = star
	grid[b]["pop"] = 1.4
	grid[b]["cd"] = 0.2
	grid[a] = null
	stats["merges"] += 1
	stats["best_star"] = maxi(stats["best_star"], star)
	fx.append({"kind": "merge", "from": cell_center(a), "to": cell_center(b), "ttl": 0.35, "max": 0.35, "color": Defs.unit_color(grid[b]["type"])})
	sfx.emit("merge")
	changed.emit()
	return true


## Tap handling: select a unit, tap a matching unit to fuse, tap again to deselect.
func tap_cell(i: int) -> String:
	if state in ["won", "lost", "perk"]:
		return "ignored"
	if i < 0 or i >= grid.size():
		selected = -1
		return "none"
	if grid[i] == null:
		selected = -1
		changed.emit()
		return "empty"
	if selected == -1 or selected == i:
		selected = i if selected == -1 else -1
		changed.emit()
		return "select" if selected == i else "deselect"
	if merge(selected, i):
		selected = -1
		return "merge"
	selected = i
	sfx.emit("nope")
	changed.emit()
	return "select"


## Indices that could fuse with `i` (used for highlighting).
func partners_of(i: int) -> Array:
	var out := []
	for j in grid.size():
		if can_merge(i, j):
			out.append(j)
	return out


func any_merge() -> bool:
	for i in grid.size():
		if not partners_of(i).is_empty():
			return true
	return false


# --- Perks -------------------------------------------------------------------------
func _offer_perks() -> void:
	var pool := []
	for id in Defs.PERK_ORDER:
		var u: String = Defs.PERKS[id]["unit"]
		if perks.has(id) and id != "fortify" and id != "well" and id != "rush":
			continue
		if u != "" and not deck.has(u):
			continue
		pool.append(id)
	perk_options.clear()
	while perk_options.size() < 3 and not pool.is_empty():
		var k: int = rng.randi_range(0, pool.size() - 1)
		perk_options.append(pool[k])
		pool.remove_at(k)
	state = "perk"
	perk_offered.emit(perk_options)
	changed.emit()


func choose_perk(id: String) -> void:
	if state != "perk" or not perk_options.has(id):
		return
	perks.append(id)
	match id:
		"well":
			mana += 80
		"rush":
			gold += 60
		"fortify":
			hearts = mini(max_hearts, hearts + 6)
	perk_options.clear()
	state = "break"
	_timer = BREAK_TIME
	sfx.emit("perk")
	changed.emit()


# --- Revive --------------------------------------------------------------------------
func can_revive() -> bool:
	return state == "lost" and not revived


func revive() -> void:
	if not can_revive():
		return
	revived = true
	hearts = maxi(10, max_hearts / 2)
	for e in enemies:
		if e["s"] > _path_len * 0.55:
			e["s"] = 0.0
	state = "wave" if (not _queue.is_empty() or not enemies.is_empty()) else "break"
	_timer = BREAK_TIME
	_fx_text(Defs.BOARD / 2.0, "REVIVED!", Color("#2EE6A6"))
	changed.emit()


func stars_earned() -> int:
	var lost := max_hearts - hearts
	if revived:
		return 1
	if lost == 0:
		return 3
	if lost <= 5:
		return 2
	return 1


# --- Main loop -----------------------------------------------------------------------
func _active() -> bool:
	return state in ["intro", "wave", "break"]


func step(dt: float) -> void:
	time += dt
	_step_fx(dt)
	for u in grid:
		if u != null and u["pop"] > 0.0:
			u["pop"] = maxf(0.0, u["pop"] - dt * 3.0)
	match state:
		"intro", "break":
			_timer -= dt
			_move_enemies(dt)
			_attack(dt)
			if _timer <= 0.0:
				_start_wave()
		"wave":
			_spawn_t -= dt
			if _spawn_t <= 0.0 and not _queue.is_empty():
				_spawn(_queue.pop_front())
				_spawn_t = SPAWN_GAP * (0.6 if _modifier == "swift" else 1.0)
			_move_enemies(dt)
			_attack(dt)
			if state == "wave" and _queue.is_empty() and enemies.is_empty():
				_wave_cleared()


func _start_wave() -> void:
	wave += 1
	_queue = build_wave(wave)
	_spawn_t = 0.0
	state = "wave"
	sfx.emit("boss" if _queue.has("boss") else "wave")
	wave_started.emit(wave)
	changed.emit()


## Wave composition: more and tougher monsters as waves go on.
func build_wave(w: int) -> Array:
	var st := int(info.get("stage", 1))
	var n := 4 + w + st / 6
	var q := []
	for k in n:
		var t := "grunt"
		if w >= 3 and k % 4 == 1:
			t = "runner"
		if (w >= 6 or st >= 3) and k % 5 == 3:
			t = "shield"
		if w >= 4 and k % 6 == 5:
			t = "brute"
		q.append(t)
	if w == waves_total:
		q.append("boss" if bool(info.get("boss", false)) else "miniboss")
	elif w == 6 and waves_total >= 10:
		q.append("miniboss")
	return q


func enemy_hp(t: String, w: int) -> float:
	var hp: float = HP_BASE * float(info.get("hp_mult", 1.0)) * pow(1.16, w - 1) * float(Defs.ENEMIES[t]["hp"])
	if _modifier == "iron":
		hp *= 1.35
	return hp


func _spawn(t: String) -> void:
	var d: Dictionary = Defs.ENEMIES[t]
	var hp := enemy_hp(t, wave)
	enemies.append({
		"id": _next_id, "type": t, "hp": hp, "max": hp, "s": 0.0,
		"speed": float(d["speed"]) * (1.35 if _modifier == "swift" else 1.0) * _path_len / Defs.BALANCE_PATH_LEN,
		"slow": 0.0, "slow_t": 0.0, "poison": 0.0, "poison_t": 0.0,
		"armor": bool(d["armor"]), "r": float(d["r"]), "hit": 0.0,
	})
	_next_id += 1


func _move_enemies(dt: float) -> void:
	var leaked := false
	for e in enemies.duplicate():
		if e["poison_t"] > 0.0:
			e["poison_t"] -= dt
			_damage(e, e["poison"] * dt, "magic", false)
			if e["hp"] <= 0.0:
				continue
		if e["slow_t"] > 0.0:
			e["slow_t"] -= dt
			if e["slow_t"] <= 0.0:
				e["slow"] = 0.0
		e["hit"] = maxf(0.0, e["hit"] - dt * 4.0)
		e["s"] += e["speed"] * (1.0 - e["slow"]) * dt
		if e["s"] >= _path_len:
			enemies.erase(e)
			var leak := int(Defs.ENEMIES[e["type"]]["leak"])
			hearts -= leak
			stats["leaked"] += 1
			leaked = true
			_fx_text(Defs.PATH[-1] + Vector2(0, -40), "-%d ♥" % mini(leak, 99), Color("#FF4D6D"))
	if leaked:
		sfx.emit("leak")
		if hearts <= 0:
			hearts = 0
			state = "lost"
			selected = -1
			finished.emit(false)
		changed.emit()


func _wave_cleared() -> void:
	var g: float = _p["wave_gold"] + 4.0 * wave
	if perks.has("rush"):
		g *= 1.4
	if _modifier == "iron":
		g *= 1.6
	gold += int(g)
	mana += 15 + 4 * wave
	_fx_text(Defs.BOARD / 2.0 + Vector2(0, 60), "+%d gold" % int(g), Color("#FFC93C"))
	if wave >= waves_total:
		state = "won"
		selected = -1
		sfx.emit("win")
		finished.emit(true)
	elif wave % 4 == 0:
		_offer_perks()
	else:
		state = "break"
		_timer = BREAK_TIME
	changed.emit()


# --- Combat --------------------------------------------------------------------------
func unit_damage(u: Dictionary) -> float:
	var t: String = u["type"]
	var d: float = float(Defs.UNITS[t]["dmg"]) * float(Defs.STAR_MULT[int(u["star"])])
	d *= 1.0 + Defs.CARD_LEVEL_BONUS * (int(card_levels.get(t, 1)) - 1)
	d *= 1.0 + Defs.POWER_BONUS * int(power.get(t, 0))
	match t:
		"archer":
			if perks.has("sharp"): d *= 1.35
		"frost":
			if perks.has("freeze"): d *= 1.6
		"mage":
			if perks.has("arcane"): d *= 1.35
		"bomb":
			if perks.has("blast"): d *= 1.2
		"venom":
			if perks.has("toxic"): d *= 1.45
	if _modifier == "glass":
		d *= 1.4
	return d


func _attack(dt: float) -> void:
	if enemies.is_empty():
		return
	var haste := 1.12 if perks.has("haste") else 1.0
	for i in grid.size():
		var u = grid[i]
		if u == null:
			continue
		u["cd"] -= dt * haste
		if u["cd"] > 0.0:
			continue
		var t: String = u["type"]
		var target := _pick_target(str(Defs.UNITS[t]["target"]))
		if target.is_empty():
			u["cd"] = 0.1
			continue
		u["cd"] = float(Defs.UNITS[t]["interval"])
		_fire(i, u, target)
		if enemies.is_empty():
			return


func _pick_target(mode: String) -> Dictionary:
	var best: Dictionary = {}
	for e in enemies:
		if e["hp"] <= 0.0:
			continue
		match mode:
			"strongest":
				if best.is_empty() or e["hp"] > best["hp"]:
					best = e
			"unslowed":
				if e["slow_t"] <= 0.3 and (best.is_empty() or e["s"] > best["s"]):
					best = e
			"unpoisoned":
				if e["poison_t"] <= 0.5 and (best.is_empty() or e["s"] > best["s"]):
					best = e
			_:
				if best.is_empty() or e["s"] > best["s"]:
					best = e
	if best.is_empty() and mode != "front":
		return _pick_target("front")
	return best


func _fire(i: int, u: Dictionary, target: Dictionary) -> void:
	var t: String = u["type"]
	var star := int(u["star"])
	var dmg := unit_damage(u)
	var crit := perks.has("crit") and rng.randf() < 0.12
	if crit:
		dmg *= 2.0
	var from := cell_center(i)
	var to := pos_at(target["s"])
	var col := Defs.unit_color(t)
	u["pop"] = maxf(u["pop"], 0.35)
	var kind := str(Defs.UNITS[t]["kind"])
	match t:
		"frost":
			var amt := minf(0.75, 0.24 + 0.05 * star + (0.15 if perks.has("freeze") else 0.0))
			target["slow"] = maxf(target["slow"], amt)
			target["slow_t"] = maxf(target["slow_t"], 1.6 + 0.3 * star)
			_damage(target, dmg, kind, crit)
			fx.append({"kind": "bolt", "from": from, "to": to, "ttl": 0.18, "max": 0.18, "color": col, "w": 6.0 + star})
		"bomb":
			var radius := (100.0 + 8.0 * star) * (1.35 if perks.has("blast") else 1.0)
			for e in enemies.duplicate():
				if pos_at(e["s"]).distance_to(to) <= radius + e["r"]:
					_damage(e, dmg, kind, crit)
			fx.append({"kind": "bolt", "from": from, "to": to, "ttl": 0.16, "max": 0.16, "color": col, "w": 8.0})
			fx.append({"kind": "boom", "pos": to, "r": radius, "ttl": 0.35, "max": 0.35, "color": col})
			sfx.emit("boom")
		"storm":
			var hops := star + (2 if perks.has("chain") else 0)
			var hit := [target]
			var last := to
			var d := dmg
			_damage(target, d, kind, crit)
			fx.append({"kind": "zap", "from": from, "to": to, "ttl": 0.2, "max": 0.2, "color": col})
			for h in hops:
				var nxt: Dictionary = {}
				var best_d := 260.0
				for e in enemies:
					if hit.has(e) or e["hp"] <= 0.0:
						continue
					var dd := pos_at(e["s"]).distance_to(last)
					if dd < best_d:
						best_d = dd
						nxt = e
				if nxt.is_empty():
					break
				d *= 0.85
				var p2 := pos_at(nxt["s"])
				fx.append({"kind": "zap", "from": last, "to": p2, "ttl": 0.2, "max": 0.2, "color": col})
				_damage(nxt, d, kind, false)
				hit.append(nxt)
				last = p2
		"venom":
			target["poison"] = maxf(target["poison"], dmg * 0.6)
			target["poison_t"] = 4.0
			_damage(target, dmg * 0.4, kind, crit)
			fx.append({"kind": "bolt", "from": from, "to": to, "ttl": 0.2, "max": 0.2, "color": col, "w": 7.0})
		_:
			_damage(target, dmg, kind, crit)
			fx.append({"kind": "bolt", "from": from, "to": to, "ttl": 0.14 if t == "archer" else 0.22, "max": 0.22, "color": col, "w": 5.0 if t == "archer" else 10.0 + star})
	if crit:
		_fx_text(to + Vector2(0, -50), "CRIT!", Color("#FFE14D"))


func _damage(e: Dictionary, amount: float, kind: String, _crit: bool) -> void:
	if e["hp"] <= 0.0:
		return
	if e["armor"] and kind == "physical":
		amount *= 0.5
	e["hp"] -= amount
	e["hit"] = 1.0
	if e["hp"] <= 0.0:
		_kill(e)


func _kill(e: Dictionary) -> void:
	enemies.erase(e)
	var d: Dictionary = Defs.ENEMIES[e["type"]]
	var m: float = float(d["mana"]) * (1.0 + 0.12 * (wave - 1))
	if perks.has("well"):
		m *= 1.25
	mana += m
	gold += int(d["gold"])
	stats["kills"] += 1
	var p := pos_at(e["s"])
	fx.append({"kind": "pop", "pos": p, "r": e["r"], "ttl": 0.3, "max": 0.3, "color": Color(d["color"])})
	if e["type"] in ["miniboss", "boss"]:
		_fx_text(p, "+%d gold" % int(d["gold"]), Color("#FFC93C"))
		sfx.emit("bigkill")
	else:
		sfx.emit("kill")


# --- Effects --------------------------------------------------------------------------
func _fx_text(p: Vector2, text: String, col: Color) -> void:
	fx.append({"kind": "text", "pos": p, "text": text, "ttl": 1.0, "max": 1.0, "color": col})


func _step_fx(dt: float) -> void:
	var i := fx.size() - 1
	while i >= 0:
		fx[i]["ttl"] -= dt
		if fx[i]["ttl"] <= 0.0:
			fx.remove_at(i)
		i -= 1
	if fx.size() > 160:
		fx = fx.slice(fx.size() - 160)


# --- Bot (self-test + balance checks) ------------------------------------------------
## Plays like a decent casual player: summon, fuse lowest pairs, upgrade, gamble when full.
func bot_act() -> void:
	if state == "perk":
		choose_perk(perk_options[0])
		return
	if not _active():
		return
	for k in 3:
		if summon() < 0:
			break
	var merged := true
	while merged:
		merged = false
		for star in range(1, Defs.MAX_STAR):
			for a in grid.size():
				if grid[a] == null or int(grid[a]["star"]) != star:
					continue
				var ps := partners_of(a)
				if not ps.is_empty():
					merge(a, ps[0])
					merged = true
					break
			if merged:
				break
	var cheapest := ""
	for t in deck:
		if power_cost(t) > 0 and (cheapest == "" or power_cost(t) < power_cost(cheapest)):
			cheapest = t
	if cheapest != "" and can_power(cheapest):
		power_up(cheapest)
	elif free_slots().is_empty() and not any_merge() and can_gamble():
		gamble()


## Runs a whole battle with the bot. Returns {"won", "wave", "hearts", "stars", "time"}.
func bot_run(max_seconds: float = 2400.0) -> Dictionary:
	var dt := 1.0 / 20.0
	var acc := 0.0
	while state != "won" and state != "lost" and time < max_seconds:
		step(dt)
		acc += dt
		if acc >= 0.5:
			acc = 0.0
			bot_act()
		if state == "perk":
			bot_act()
	return {"won": state == "won", "wave": wave, "hearts": hearts, "stars": stars_earned() if state == "won" else 0, "time": time}
