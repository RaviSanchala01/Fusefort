class_name UnitArt
extends RefCounted
## Procedural neon art for Fuse Fort (units, monsters, chests, game icons).
## Every function paints into a 100x100 box. Real art can replace any of it:
## drop PNGs into res://assets/sprites/units/<id>.png or enemies/<id>.png (see README).

static var _tex_cache := {}


static func texture_for(folder: String, id: String) -> Texture2D:
	var key := folder + "/" + id
	if _tex_cache.has(key):
		return _tex_cache[key]
	var path := "res://assets/sprites/%s/%s.png" % [folder, id]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[key] = t
	return t


static func poly(points: Array, origin: Vector2 = Vector2.ZERO, scale: float = 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(origin + p * scale)
	return out


static func glow(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	for i in 4:
		ci.draw_circle(c, r * (1.0 + i * 0.22), Color(col.r, col.g, col.b, 0.10 - i * 0.02))


# --- Units ------------------------------------------------------------------
static func paint_unit(ci: CanvasItem, t: String) -> void:
	var tex := texture_for("units", t)
	if tex:
		ci.draw_texture_rect(tex, Rect2(4, 4, 92, 92), false)
		return
	var col := Defs.unit_color(t)
	var W := Color.WHITE
	glow(ci, Vector2(50, 50), 30, col)
	match t:
		"archer":
			ci.draw_arc(Vector2(34, 50), 36, -1.05, 1.05, 24, col.darkened(0.25), 9, true)
			ci.draw_arc(Vector2(34, 50), 36, -1.05, 1.05, 24, col, 5, true)
			var top := Vector2(34, 50) + Vector2(cos(-1.05), sin(-1.05)) * 36
			var bot := Vector2(34, 50) + Vector2(cos(1.05), sin(1.05)) * 36
			ci.draw_line(top, bot, Color(1, 1, 1, 0.85), 2.5, true)
			ci.draw_line(Vector2(16, 50), Vector2(86, 50), Color("#E8D5B0"), 5, true)
			ci.draw_colored_polygon(poly([Vector2(92, 50), Vector2(78, 42), Vector2(78, 58)]), W)
			ci.draw_colored_polygon(poly([Vector2(16, 50), Vector2(8, 42), Vector2(22, 44)]), col)
			ci.draw_colored_polygon(poly([Vector2(16, 50), Vector2(8, 58), Vector2(22, 56)]), col)
		"frost":
			for i in 6:
				var a := i * TAU / 6.0 - PI / 2.0
				var d := Vector2(cos(a), sin(a))
				var n := Vector2(-d.y, d.x)
				ci.draw_line(Vector2(50, 50), Vector2(50, 50) + d * 40, col, 8, true)
				ci.draw_line(Vector2(50, 50), Vector2(50, 50) + d * 40, W, 3, true)
				var m := Vector2(50, 50) + d * 26
				ci.draw_line(m, m + (d + n) * 9, W, 3, true)
				ci.draw_line(m, m + (d - n) * 9, W, 3, true)
			ci.draw_circle(Vector2(50, 50), 9, W)
		"mage":
			ci.draw_circle(Vector2(50, 54), 34, col.darkened(0.45))
			ci.draw_circle(Vector2(50, 50), 34, col.darkened(0.15))
			ci.draw_circle(Vector2(46, 46), 26, col)
			ci.draw_circle(Vector2(42, 40), 14, col.lightened(0.35))
			ci.draw_circle(Vector2(38, 35), 6, Color(1, 1, 1, 0.9))
			ci.draw_colored_polygon(IconRect.star_points(Vector2(66, 64), 9, 4), W)
			ci.draw_colored_polygon(poly([Vector2(30, 88), Vector2(70, 88), Vector2(62, 80), Vector2(38, 80)]), Color("#3B2A6B"))
		"bomb":
			ci.draw_circle(Vector2(46, 58), 32, Color("#2A2F45"))
			ci.draw_circle(Vector2(46, 58), 32, Color("#3A4060"))
			ci.draw_circle(Vector2(36, 48), 9, Color(1, 1, 1, 0.35))
			ci.draw_rect(Rect2(56, 24, 16, 14), Color("#5A607E"))
			ci.draw_polyline(poly([Vector2(64, 24), Vector2(70, 14), Vector2(80, 12)]), Color("#D7C29A"), 4, true)
			ci.draw_circle(Vector2(82, 11), 9, col)
			ci.draw_circle(Vector2(82, 11), 5, Color("#FFF3B0"))
			for i in 5:
				var a := i * TAU / 5.0
				ci.draw_line(Vector2(82, 11) + Vector2(cos(a), sin(a)) * 9, Vector2(82, 11) + Vector2(cos(a), sin(a)) * 15, col, 3, true)
		"storm":
			var bolt := poly([Vector2(58, 6), Vector2(24, 54), Vector2(46, 54), Vector2(36, 94), Vector2(78, 40), Vector2(54, 40), Vector2(66, 6)])
			ci.draw_colored_polygon(bolt, col.darkened(0.2))
			ci.draw_colored_polygon(poly([Vector2(58, 12), Vector2(30, 50), Vector2(50, 50), Vector2(42, 82), Vector2(72, 44), Vector2(50, 44), Vector2(62, 12)]), col)
			ci.draw_polyline(poly([Vector2(56, 18), Vector2(36, 48)]), Color(1, 1, 1, 0.8), 3, true)
		"venom":
			ci.draw_colored_polygon(poly([Vector2(40, 10), Vector2(60, 10), Vector2(60, 34), Vector2(82, 74), Vector2(74, 90), Vector2(26, 90), Vector2(18, 74), Vector2(40, 34)]), Color("#D7F5C0"))
			ci.draw_colored_polygon(poly([Vector2(32, 56), Vector2(68, 56), Vector2(80, 76), Vector2(72, 86), Vector2(28, 86), Vector2(20, 76)]), col)
			ci.draw_rect(Rect2(36, 4, 28, 10), Color("#8D6E63"))
			ci.draw_circle(Vector2(42, 70), 5, Color(1, 1, 1, 0.7))
			ci.draw_circle(Vector2(58, 76), 3.5, Color(1, 1, 1, 0.6))
			ci.draw_circle(Vector2(54, 64), 3, Color(1, 1, 1, 0.6))
		_:
			ci.draw_circle(Vector2(50, 50), 30, col)


## Star row (1-7) below a unit; 6+ stars turn into a crown.
static func paint_stars(ci: CanvasItem, center: Vector2, star: int, size: float) -> void:
	var col := Color("#FFE14D")
	if star >= 5:
		col = Color("#FF7AE6")
	var n := mini(star, 4) if star < 5 else star - 4
	var gap := size * 0.95
	var x0 := center.x - (n - 1) * gap / 2.0
	for i in n:
		var c := Vector2(x0 + i * gap, center.y)
		ci.draw_colored_polygon(IconRect.star_points(c + Vector2(0, 1.5), size * 0.55, size * 0.24), Color(0, 0, 0, 0.5))
		ci.draw_colored_polygon(IconRect.star_points(c, size * 0.55, size * 0.24), col)


# --- Monsters ----------------------------------------------------------------
static func paint_enemy(ci: CanvasItem, pos: Vector2, e: Dictionary, t_now: float) -> void:
	var t: String = e["type"]
	var d: Dictionary = Defs.ENEMIES[t]
	var r: float = e["r"]
	var col := Color(d["color"])
	if e["hit"] > 0.0:
		col = col.lerp(Color.WHITE, e["hit"] * 0.6)
	var bob := sin(t_now * 9.0 + float(e["id"])) * r * 0.06
	var p := pos + Vector2(0, bob)
	var tex := texture_for("enemies", t)
	ci.draw_circle(pos + Vector2(0, r * 0.85), r * 0.8, Color(0, 0, 0, 0.35))
	if tex:
		ci.draw_texture_rect(tex, Rect2(p - Vector2(r, r) * 1.2, Vector2(r, r) * 2.4), false)
	else:
		if t in ["miniboss", "boss"]:
			glow(ci, p, r, col)
		# horns for brutes and bosses
		if t in ["brute", "boss", "miniboss"]:
			ci.draw_colored_polygon(poly([Vector2(-0.7, -0.5), Vector2(-0.95, -1.15), Vector2(-0.35, -0.8)], p, r), Color("#F5E6C8"))
			ci.draw_colored_polygon(poly([Vector2(0.7, -0.5), Vector2(0.95, -1.15), Vector2(0.35, -0.8)], p, r), Color("#F5E6C8"))
		ci.draw_circle(p, r, col.darkened(0.35))
		ci.draw_circle(p - Vector2(0, r * 0.08), r * 0.92, col)
		ci.draw_circle(p + Vector2(-r * 0.35, -r * 0.4), r * 0.22, Color(1, 1, 1, 0.35))
		# eyes
		var ex := r * 0.34
		var ey := -r * 0.08
		for sx in [-1.0, 1.0]:
			ci.draw_circle(p + Vector2(sx * ex, ey), r * 0.24, Color.WHITE)
			ci.draw_circle(p + Vector2(sx * ex + r * 0.05, ey + r * 0.04), r * 0.12, Color("#141428"))
		# angry brows
		ci.draw_line(p + Vector2(-ex - r * 0.22, ey - r * 0.32), p + Vector2(-ex + r * 0.2, ey - r * 0.18), Color("#141428"), maxf(2.0, r * 0.1), true)
		ci.draw_line(p + Vector2(ex + r * 0.22, ey - r * 0.32), p + Vector2(ex - r * 0.2, ey - r * 0.18), Color("#141428"), maxf(2.0, r * 0.1), true)
		if t == "runner":
			for k in 3:
				ci.draw_line(p + Vector2(-r * 1.2, -r * 0.4 + k * r * 0.4), p + Vector2(-r * 1.8, -r * 0.4 + k * r * 0.4), Color(1, 1, 1, 0.35), 3, true)
		if bool(d["armor"]) and t != "boss":
			ci.draw_arc(p, r * 1.12, 0, TAU, 32, Color("#B9C4FF"), maxf(3.0, r * 0.14), true)
		if t == "boss":
			ci.draw_colored_polygon(poly([Vector2(-0.55, -0.82), Vector2(-0.5, -1.35), Vector2(-0.22, -1.05), Vector2(0, -1.45), Vector2(0.22, -1.05), Vector2(0.5, -1.35), Vector2(0.55, -0.82)], p, r), Color("#FFC93C"))
	# status effects
	if e["slow_t"] > 0.0:
		ci.draw_arc(p, r * 1.05, 0, TAU, 28, Color(0.55, 0.85, 1.0, 0.8), 4, true)
	if e["poison_t"] > 0.0:
		ci.draw_circle(p + Vector2(r * 0.7, -r * 0.8), r * 0.18 + 2, Color("#A3E635"))
	# health bar (only when hurt, or big monsters)
	var frac := clampf(e["hp"] / e["max"], 0.0, 1.0)
	if frac < 0.999 or t in ["miniboss", "boss"]:
		var w := maxf(44.0, r * 2.0)
		var y := p.y - r - 18.0
		ci.draw_rect(Rect2(p.x - w / 2.0 - 2, y - 2, w + 4, 11), Color(0, 0, 0, 0.6))
		ci.draw_rect(Rect2(p.x - w / 2.0, y, w * frac, 7), Color("#FF4D6D") if t != "boss" else Color("#E040FB"))


# --- Chests + icons ------------------------------------------------------------
static func paint_chest(ci: CanvasItem, kind: String) -> void:
	var tex := texture_for("icons", "chest_" + kind)
	if tex:
		ci.draw_texture_rect(tex, Rect2(0, 0, 100, 100), false)
		return
	var c := Color(Defs.CHESTS.get(kind, {}).get("color", "#B07A4A"))
	var dark := c.darkened(0.45)
	glow(ci, Vector2(50, 58), 34, c)
	IconRect.rounded_rect(ci, Rect2(10, 44, 80, 46), 8, dark)
	IconRect.rounded_rect(ci, Rect2(14, 46, 72, 40), 6, c)
	ci.draw_colored_polygon(poly([Vector2(10, 46), Vector2(14, 22), Vector2(30, 12), Vector2(70, 12), Vector2(86, 22), Vector2(90, 46)]), dark)
	ci.draw_colored_polygon(poly([Vector2(15, 43), Vector2(18, 24), Vector2(32, 16), Vector2(68, 16), Vector2(82, 24), Vector2(85, 43)]), c.lightened(0.15))
	ci.draw_rect(Rect2(10, 42, 80, 7), dark)
	ci.draw_rect(Rect2(44, 36, 12, 22), Color("#FFE08A"))
	ci.draw_rect(Rect2(47, 46, 6, 6), dark)
	ci.draw_line(Vector2(24, 20), Vector2(24, 86), Color(0, 0, 0, 0.18), 5)
	ci.draw_line(Vector2(76, 20), Vector2(76, 86), Color(0, 0, 0, 0.18), 5)


static func paint_icon(ci: CanvasItem, k: String) -> bool:
	var W := Color.WHITE
	if k.begins_with("unit_"):
		paint_unit(ci, k.substr(5))
		return true
	if k.begins_with("chest_"):
		paint_chest(ci, k.substr(6))
		return true
	match k:
		"heart":
			ci.draw_circle(Vector2(32, 40), 22, Color("#FF4D6D"))
			ci.draw_circle(Vector2(68, 40), 22, Color("#FF4D6D"))
			ci.draw_colored_polygon(poly([Vector2(12, 48), Vector2(88, 48), Vector2(50, 90)]), Color("#FF4D6D"))
			ci.draw_circle(Vector2(28, 34), 7, Color(1, 1, 1, 0.6))
		"mana":
			ci.draw_colored_polygon(poly([Vector2(50, 6), Vector2(78, 52), Vector2(72, 76), Vector2(50, 92), Vector2(28, 76), Vector2(22, 52)]), Color("#29B6F6"))
			ci.draw_circle(Vector2(50, 64), 27, Color("#29B6F6"))
			ci.draw_circle(Vector2(40, 60), 8, Color(1, 1, 1, 0.65))
		"deck":
			for i in 3:
				var off := Vector2(-14 + i * 14, 6 - i * 6)
				IconRect.rounded_rect(ci, Rect2(Vector2(26, 18) + off, Vector2(42, 60)), 7, [Color("#2EE6A6"), Color("#4FC3F7"), Color("#B57BFF")][i])
				ci.draw_rect(Rect2(Vector2(32, 26) + off, Vector2(30, 30)), Color(1, 1, 1, 0.3))
		"swords", "battle":
			ci.draw_line(Vector2(18, 18), Vector2(78, 78), Color("#E0E6FF"), 10, true)
			ci.draw_line(Vector2(82, 18), Vector2(22, 78), Color("#E0E6FF"), 10, true)
			ci.draw_line(Vector2(62, 74), Vector2(74, 62), Color("#FFC93C"), 10)
			ci.draw_line(Vector2(38, 74), Vector2(26, 62), Color("#FFC93C"), 10)
			ci.draw_circle(Vector2(84, 84), 7, Color("#8D6E63"))
			ci.draw_circle(Vector2(16, 84), 7, Color("#8D6E63"))
		"dice":
			IconRect.rounded_rect(ci, Rect2(12, 12, 76, 76), 14, W)
			for p in [Vector2(32, 32), Vector2(68, 32), Vector2(50, 50), Vector2(32, 68), Vector2(68, 68)]:
				ci.draw_circle(p, 7, Color("#9B30FF"))
		"speed":
			ci.draw_colored_polygon(poly([Vector2(14, 20), Vector2(50, 50), Vector2(14, 80)]), W)
			ci.draw_colored_polygon(poly([Vector2(48, 20), Vector2(84, 50), Vector2(48, 80)]), W)
		"pause":
			ci.draw_rect(Rect2(24, 18, 18, 64), W)
			ci.draw_rect(Rect2(58, 18, 18, 64), W)
		"fort":
			ci.draw_rect(Rect2(16, 40, 68, 50), Color("#6C7BFF"))
			for i in 4:
				ci.draw_rect(Rect2(16 + i * 18, 28, 12, 14), Color("#6C7BFF"))
			ci.draw_rect(Rect2(40, 60, 20, 30), Color("#1B2147"))
			ci.draw_colored_polygon(poly([Vector2(50, 4), Vector2(66, 12), Vector2(50, 18)]), Color("#2EE6A6"))
			ci.draw_line(Vector2(50, 4), Vector2(50, 28), W, 3)
		"bolt":
			ci.draw_colored_polygon(poly([Vector2(58, 6), Vector2(24, 54), Vector2(46, 54), Vector2(36, 94), Vector2(78, 40), Vector2(54, 40), Vector2(66, 6)]), Color("#FFE14D"))
		"up":
			ci.draw_colored_polygon(poly([Vector2(50, 10), Vector2(88, 52), Vector2(64, 52), Vector2(64, 90), Vector2(36, 90), Vector2(36, 52), Vector2(12, 52)]), W)
		"skull":
			ci.draw_circle(Vector2(50, 44), 34, W)
			ci.draw_rect(Rect2(32, 66, 36, 20), W)
			ci.draw_circle(Vector2(37, 44), 10, Color("#141428"))
			ci.draw_circle(Vector2(63, 44), 10, Color("#141428"))
			for i in 3:
				ci.draw_rect(Rect2(36 + i * 11, 72, 5, 14), Color("#141428"))
		_:
			return false
	return true
