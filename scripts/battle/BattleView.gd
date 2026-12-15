class_name BattleView
extends Control
## Draws a BattleSim (board, perimeter path, units, monsters, effects) and turns taps and
## drags into fuse actions. Drawing happens in simulation space (Defs.BOARD) scaled to fit.

signal cell_tapped(index: int, result: String)

var sim: BattleSim
var world: Dictionary = {}
var _k := 1.0
var _off := Vector2.ZERO
var _drag_from := -1
var _drag_pos := Vector2.ZERO
var _dragging := false
var _press_pos := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	_k = minf(size.x / Defs.BOARD.x, size.y / Defs.BOARD.y)
	_off = (size - Defs.BOARD * _k) / 2.0


func to_board(p: Vector2) -> Vector2:
	return (p - _off) / _k


func cell_at(local: Vector2) -> int:
	if sim == null:
		return -1
	var b := to_board(local)
	for i in sim.grid.size():
		if sim.cell_rect(i).grow(Defs.GAP * 0.5).has_point(b):
			return i
	return -1


## Screen-space centre of a cell (for tutorial pointers / tests).
func cell_screen_center(i: int) -> Vector2:
	return _off + sim.cell_center(i) * _k


func _gui_input(event: InputEvent) -> void:
	if sim == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_pos = event.position
			_drag_pos = event.position
			var c := cell_at(event.position)
			_drag_from = c if c >= 0 and sim.grid[c] != null else -1
			_dragging = false
		else:
			var target := cell_at(event.position)
			if _dragging and _drag_from >= 0 and target >= 0 and target != _drag_from:
				if sim.can_merge(_drag_from, target):
					sim.selected = -1
					sim.merge(_drag_from, target)
					cell_tapped.emit(target, "merge")
				else:
					sim.selected = -1
					sim.sfx.emit("nope")
			elif not _dragging:
				var res := sim.tap_cell(target)
				cell_tapped.emit(target, res)
			_drag_from = -1
			_dragging = false
		accept_event()
	elif event is InputEventMouseMotion and _drag_from >= 0:
		_drag_pos = event.position
		if not _dragging and _drag_pos.distance_to(_press_pos) > 24.0:
			_dragging = true
			sim.selected = _drag_from
		accept_event()


func _process(_d: float) -> void:
	queue_redraw()


# --- Drawing ------------------------------------------------------------------
func _draw() -> void:
	if sim == null:
		return
	var t := sim.time
	var accent := Color(world.get("accent", "#2EE6A6"))
	draw_set_transform(_off, 0.0, Vector2(_k, _k))
	_draw_board(accent, t)
	_draw_cells(t)
	var order := sim.enemies.duplicate()
	order.sort_custom(func(a, b): return a["s"] < b["s"])
	for e in order:
		UnitArt.paint_enemy(self, sim.pos_at(e["s"]), e, t)
	draw_set_transform(_off, 0.0, Vector2(_k, _k))
	_draw_fx()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _dragging and _drag_from >= 0 and sim.grid[_drag_from] != null:
		var u: Dictionary = sim.grid[_drag_from]
		var side := Defs.CELL * _k * 0.9
		draw_set_transform(_drag_pos - Vector2(side, side) / 2.0, 0.0, Vector2.ONE * side / 100.0)
		UnitArt.paint_unit(self, u["type"])
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _rrect(r: Rect2, rad: float, col: Color) -> void:
	IconRect.rounded_rect(self, r, rad, col)


func _draw_board(accent: Color, t: float) -> void:
	var b := Rect2(Vector2.ZERO, Defs.BOARD)
	_rrect(b, 40, Color("#0B1029"))
	_rrect(b.grow(-4), 38, Color("#121a3f"))
	# lane along the perimeter path
	var lane := PackedVector2Array(Defs.PATH)
	draw_polyline(lane, Color("#1d2758"), 96.0, true)
	draw_polyline(lane, Color("#232e66"), 84.0, true)
	for i in Defs.PATH.size():
		draw_circle(Defs.PATH[i], 42.0, Color("#232e66"))
	# moving chevrons show the direction
	var L := sim.path_length()
	var step := 90.0
	var shift := fmod(t * 60.0, step)
	var s := shift
	while s < L:
		var p := sim.pos_at(s)
		var dir := (sim.pos_at(s + 4.0) - p).normalized()
		var n := Vector2(-dir.y, dir.x)
		var c := Color(accent.r, accent.g, accent.b, 0.22)
		draw_polyline(PackedVector2Array([p - dir * 10 + n * 14, p + dir * 6, p - dir * 10 - n * 14]), c, 5.0, true)
		s += step
	# portal (start) and gate (end)
	var a: Vector2 = Defs.PATH[0]
	for k in 4:
		draw_arc(a, 30.0 + k * 9.0 + sin(t * 3.0 + k) * 3.0, 0, TAU, 32, Color(1.0, 0.3, 0.45, 0.35 - k * 0.07), 4.0, true)
	draw_circle(a, 24.0, Color("#3a0d22"))
	var g: Vector2 = Defs.PATH[-1]
	draw_set_transform(_off + (g - Vector2(46, 60)) * _k, 0.0, Vector2(_k, _k) * 0.92)
	UnitArt.paint_icon(self, "fort")
	draw_set_transform(_off, 0.0, Vector2(_k, _k))
	# hint label
	var font := get_theme_default_font()
	draw_string(font, Vector2(130, 138), "ENEMY PATH", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.6, 0.66, 0.85, 0.55))


func _draw_cells(t: float) -> void:
	var font := get_theme_default_font()
	var partners := sim.partners_of(sim.selected) if sim.selected >= 0 else []
	var gr := Rect2(sim.cell_rect(0).position - Vector2(16, 16), sim.cell_rect(sim.grid.size() - 1).end - sim.cell_rect(0).position + Vector2(32, 32))
	_rrect(gr, 30, Color("#0d1330"))
	for i in sim.grid.size():
		var r := sim.cell_rect(i)
		var u = sim.grid[i]
		if u == null:
			_rrect(r, 22, Color("#0a0f26"))
			_rrect(r.grow(-3), 20, Color("#141b40"))
			draw_string(font, r.get_center() + Vector2(-12, 14), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(0.5, 0.56, 0.8, 0.35))
			continue
		var col := Defs.unit_color(u["type"])
		var pop: float = u["pop"]
		var rr := r.grow(pop * 8.0)
		if i == _drag_from and _dragging:
			rr = r
		var edge := col
		var width := 6.0
		if i == sim.selected:
			edge = Color.WHITE
			width = 9.0
		elif partners.has(i):
			edge = col.lerp(Color.WHITE, 0.5 + 0.5 * sin(t * 10.0))
			width = 8.0
		_rrect(rr, 24, edge)
		_rrect(rr.grow(-width), 20, col.darkened(0.78))
		_rrect(Rect2(rr.position + Vector2(width, width), Vector2(rr.size.x - width * 2, rr.size.y * 0.45)), 18, Color(col.r, col.g, col.b, 0.12))
		if i == _drag_from and _dragging:
			continue
		var icon := rr.size.x * 0.62
		draw_set_transform(_off + (rr.position + Vector2((rr.size.x - icon) / 2.0, rr.size.y * 0.08)) * _k, 0.0, Vector2.ONE * _k * icon / 100.0)
		UnitArt.paint_unit(self, u["type"])
		draw_set_transform(_off, 0.0, Vector2(_k, _k))
		UnitArt.paint_stars(self, Vector2(rr.get_center().x, rr.end.y - 26.0), int(u["star"]), 26.0)


func _draw_fx() -> void:
	var font := get_theme_default_font()
	for f in sim.fx:
		var a: float = clampf(f["ttl"] / f["max"], 0.0, 1.0)
		var col: Color = f["color"]
		match f["kind"]:
			"bolt":
				var head: Vector2 = f["from"].lerp(f["to"], 1.0 - a * 0.6)
				var tail: Vector2 = f["from"].lerp(f["to"], maxf(0.0, 1.0 - a * 0.6 - 0.25))
				draw_line(tail, head, Color(col.r, col.g, col.b, a), f.get("w", 6.0), true)
				draw_circle(head, f.get("w", 6.0) * 0.9, Color(1, 1, 1, a))
			"zap":
				var pts := PackedVector2Array()
				var from: Vector2 = f["from"]
				var to: Vector2 = f["to"]
				var n := (to - from).orthogonal().normalized()
				for k in 7:
					var p := from.lerp(to, k / 6.0)
					if k > 0 and k < 6:
						p += n * sin(k * 2.7 + f["ttl"] * 60.0) * 14.0
					pts.append(p)
				draw_polyline(pts, Color(col.r, col.g, col.b, a), 6.0, true)
				draw_polyline(pts, Color(1, 1, 1, a), 2.0, true)
			"boom":
				var rr: float = f["r"] * (1.0 - a * 0.5)
				draw_circle(f["pos"], rr, Color(col.r, col.g, col.b, a * 0.25))
				draw_arc(f["pos"], rr, 0, TAU, 36, Color(1, 0.9, 0.6, a), 6.0, true)
			"pop":
				for k in 8:
					var ang := k * TAU / 8.0
					var d: float = f["r"] * (1.0 + (1.0 - a) * 1.6)
					draw_circle(f["pos"] + Vector2(cos(ang), sin(ang)) * d, 6.0 * a + 1.0, Color(col.r, col.g, col.b, a))
			"merge":
				var p: Vector2 = f["from"].lerp(f["to"], 1.0 - a)
				draw_circle(p, 26.0, Color(col.r, col.g, col.b, 0.8 * a))
				draw_arc(f["to"], 90.0 * (1.0 - a) + 20.0, 0, TAU, 32, Color(1, 1, 1, a), 5.0, true)
			"text":
				var p: Vector2 = f["pos"] + Vector2(0, -60.0 * (1.0 - a))
				var txt: String = f["text"]
				var fs := 40
				var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string_outline(font, p - Vector2(w / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, a * 0.8))
				draw_string(font, p - Vector2(w / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.r, col.g, col.b, a))
