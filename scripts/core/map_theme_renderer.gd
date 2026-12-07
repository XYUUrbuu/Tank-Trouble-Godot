class_name MapThemeRenderer
extends RefCounted
## Renders distinct visual themes (outer scenery, floor motifs, architectural walls, corner ornaments,
## and ambient weather particles) strictly decoupled from physics colliders and A* navigation.


## Looks up a map theme definition from GameConfig's constant dictionary (safe in --script mode).
static func get_theme_def(theme_id: StringName) -> Dictionary:
	var defs: Dictionary = GameConfig.MAP_THEME_DEFS
	if defs.has(theme_id):
		return defs[theme_id] as Dictionary
	return defs[&"classic"] as Dictionary


## Builds the full-viewport themed backdrop and outer panoramic scenery behind the arena board.
static func build_backdrop(
	parent: Node2D,
	outer_rect: Rect2,
	theme_id: StringName,
	def: Dictionary,
	seed_val: int
) -> Node2D:
	var root := Node2D.new()
	root.name = "ThemeBackdrop"
	root.z_index = -10
	parent.add_child(root)

	var canvas := ThemeBackdropCanvas.new()
	canvas.outer_rect = outer_rect
	canvas.theme_id = theme_id
	canvas.def = def
	canvas.seed_val = seed_val
	root.add_child(canvas)

	if theme_id != &"classic":
		var anim := ThemeAnimatedCanvas.new()
		anim.name = "ThemeAnimatedDecor"
		anim.z_index = 4 # Effective z = -6 under z_index = -10 parent
		anim.outer_rect = outer_rect
		anim.theme_id = theme_id
		anim.def = def
		anim.seed_val = seed_val
		root.add_child(anim)

	return root


## Builds interior floor grid lines and subtle low-contrast themed tile motifs (preserves tank contrast).
static func build_floor_motifs(
	parent: Node2D,
	origin: Vector2,
	cols: int,
	rows: int,
	cell_size: float,
	theme_id: StringName,
	def: Dictionary,
	seed_val: int
) -> Node2D:
	var floor_canvas := ThemeFloorCanvas.new()
	floor_canvas.name = "ThemeFloorDecor"
	floor_canvas.z_index = -2
	floor_canvas.origin = origin
	floor_canvas.cols = cols
	floor_canvas.rows = rows
	floor_canvas.cell_size = cell_size
	floor_canvas.theme_id = theme_id
	floor_canvas.def = def
	floor_canvas.seed_val = seed_val
	parent.add_child(floor_canvas)
	return floor_canvas


## Adds theme-styled multi-layer architectural wall visuals inside a StaticBody2D without altering physics.
static func build_themed_wall_visuals(
	body: StaticBody2D,
	is_horizontal: bool,
	span_len: float,
	phys_size: Vector2,
	theme_id: StringName,
	def: Dictionary
) -> void:
	var wall_vis := ThemeWallCanvas.new()
	wall_vis.name = "ThemeWallVisual"
	wall_vis.z_index = 3
	wall_vis.is_horizontal = is_horizontal
	wall_vis.span_len = span_len
	wall_vis.phys_size = phys_size
	wall_vis.theme_id = theme_id
	wall_vis.def = def
	body.add_child(wall_vis)


## Adds a distinctive themed pillar and optional perimeter hero ornament at a wall intersection vertex.
static func build_corner_pillar(
	parent: Node2D,
	pos: Vector2,
	wall_thickness: float,
	is_outer_corner: bool,
	is_outer_edge: bool,
	vx: int,
	vy: int,
	theme_id: StringName,
	def: Dictionary
) -> void:
	var corner := ThemeCornerCanvas.new()
	corner.position = pos
	corner.wall_thickness = wall_thickness
	corner.is_outer_corner = is_outer_corner
	corner.is_outer_edge = is_outer_edge
	corner.vx = vx
	corner.vy = vy
	corner.theme_id = theme_id
	corner.def = def
	if is_outer_corner:
		corner.z_index = 1 # Effective z = 5 inside WallCorners (z = 4)
	parent.add_child(corner)


## Creates a subtle, low-alpha atmospheric CPUParticles2D weather layer across the arena.
static func build_ambient_particles(
	parent: Node2D,
	outer_rect: Rect2,
	theme_id: StringName,
	_def: Dictionary
) -> CPUParticles2D:
	if theme_id == &"classic":
		return null

	var particles := CPUParticles2D.new()
	particles.name = "ThemeAmbientParticles"
	particles.z_index = 9
	particles.position = outer_rect.get_center()
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	var extents := outer_rect.size * 0.5 + Vector2(210.0, 90.0)
	particles.emission_rect_extents = extents
	particles.local_coords = true
	particles.preprocess = 2.0

	match theme_id:
		&"new_year":
			particles.amount = 24
			particles.lifetime = 3.4
			particles.direction = Vector2(0.18, -1.0)
			particles.spread = 32.0
			particles.gravity = Vector2(4.0, -8.0)
			particles.initial_velocity_min = 12.0
			particles.initial_velocity_max = 26.0
			particles.scale_amount_min = 1.8
			particles.scale_amount_max = 3.6
			var grad := Gradient.new()
			grad.add_point(0.0, Color(1.0, 0.85, 0.35, 0.0))
			grad.add_point(0.25, Color(1.0, 0.78, 0.25, 0.45))
			grad.add_point(0.75, Color(0.98, 0.45, 0.22, 0.34))
			grad.add_point(1.0, Color(1.0, 0.75, 0.25, 0.0))
			particles.color_ramp = grad
		&"christmas":
			particles.amount = 44
			particles.lifetime = 4.6
			particles.direction = Vector2(0.14, 1.0)
			particles.spread = 22.0
			particles.gravity = Vector2(3.0, 10.0)
			particles.initial_velocity_min = 18.0
			particles.initial_velocity_max = 38.0
			particles.scale_amount_min = 2.0
			particles.scale_amount_max = 4.4
			var grad := Gradient.new()
			grad.add_point(0.0, Color(0.94, 0.98, 1.0, 0.0))
			grad.add_point(0.2, Color(0.95, 0.98, 1.0, 0.52))
			grad.add_point(0.85, Color(0.84, 0.94, 1.0, 0.42))
			grad.add_point(1.0, Color(0.84, 0.94, 1.0, 0.0))
			particles.color_ramp = grad
		&"dragon_boat":
			particles.amount = 22
			particles.lifetime = 4.2
			particles.direction = Vector2(1.0, 0.35)
			particles.spread = 26.0
			particles.gravity = Vector2(8.0, 6.0)
			particles.initial_velocity_min = 20.0
			particles.initial_velocity_max = 42.0
			particles.angular_velocity_min = -45.0
			particles.angular_velocity_max = 45.0
			particles.scale_amount_min = 2.2
			particles.scale_amount_max = 4.0
			var grad := Gradient.new()
			grad.add_point(0.0, Color(0.22, 0.78, 0.52, 0.0))
			grad.add_point(0.22, Color(0.25, 0.80, 0.55, 0.42))
			grad.add_point(0.82, Color(0.18, 0.68, 0.46, 0.32))
			grad.add_point(1.0, Color(0.18, 0.68, 0.46, 0.0))
			particles.color_ramp = grad
		&"west_lake":
			particles.amount = 28
			particles.lifetime = 4.4
			particles.direction = Vector2(-0.35, 1.0)
			particles.spread = 28.0
			particles.gravity = Vector2(-6.0, 5.0)
			particles.initial_velocity_min = 14.0
			particles.initial_velocity_max = 28.0
			particles.angular_velocity_min = -35.0
			particles.angular_velocity_max = 35.0
			particles.scale_amount_min = 2.0
			particles.scale_amount_max = 3.8
			var grad := Gradient.new()
			grad.add_point(0.0, Color(0.98, 0.68, 0.80, 0.0))
			grad.add_point(0.22, Color(0.98, 0.66, 0.78, 0.46))
			grad.add_point(0.82, Color(0.94, 0.74, 0.82, 0.32))
			grad.add_point(1.0, Color(0.94, 0.74, 0.82, 0.0))
			particles.color_ramp = grad
		_: # &"alpine"
			particles.amount = 34
			particles.lifetime = 3.2
			particles.direction = Vector2(1.0, 0.22)
			particles.spread = 16.0
			particles.gravity = Vector2(14.0, 6.0)
			particles.initial_velocity_min = 32.0
			particles.initial_velocity_max = 62.0
			particles.scale_amount_min = 1.6
			particles.scale_amount_max = 3.2
			var grad := Gradient.new()
			grad.add_point(0.0, Color(0.90, 0.95, 1.0, 0.0))
			grad.add_point(0.25, Color(0.92, 0.96, 1.0, 0.44))
			grad.add_point(0.80, Color(0.80, 0.90, 0.98, 0.30))
			grad.add_point(1.0, Color(0.80, 0.90, 0.98, 0.0))
			particles.color_ramp = grad

	particles.emitting = true
	parent.add_child(particles)
	return particles


# ==============================================================================
# Inner Helper Nodes (fast single-canvas _draw rendering)
# ==============================================================================

class ThemeBackdropCanvas extends Node2D:
	var outer_rect: Rect2 = Rect2(-480, -336, 960, 672)
	var theme_id: StringName = &"classic"
	var def: Dictionary = {}
	var seed_val: int = 1

	func _draw() -> void:
		var bg_outer: Color = def.get("bg_outer", Color("#232A35")) as Color
		var bg_edge: Color = def.get("bg_edge", bg_outer.darkened(0.35)) as Color
		draw_rect(outer_rect.grow(1000.0), bg_edge, true)
		draw_rect(outer_rect.grow(420.0), bg_outer, true)

		if theme_id != &"classic":
			var hi: Color = bg_outer.lightened(0.22)
			for i: int in range(10):
				var grow_amt: float = lerpf(10.0, 260.0, float(i) / 9.0)
				draw_rect(outer_rect.grow(grow_amt), Color(hi.r, hi.g, hi.b, 0.015), true)

		var rng := RandomNumberGenerator.new()
		rng.seed = seed_val + 911

		match theme_id:
			&"classic":
				_draw_classic_drafting()
			&"new_year":
				_draw_new_year_scenery(rng)
			&"christmas":
				_draw_christmas_scenery(rng)
			&"dragon_boat":
				_draw_dragon_boat_scenery(rng)
			&"west_lake":
				_draw_west_lake_scenery(rng)
			&"alpine":
				_draw_alpine_scenery(rng)

	func _draw_soft_glow(pos: Vector2, max_rad: float, col: Color, peak_alpha: float, rings: int = 8) -> void:
		for i: int in range(rings):
			var t: float = float(i) / float(maxi(1, rings))
			var rad: float = lerpf(max_rad, max_rad * 0.22, t)
			var alpha: float = peak_alpha * (1.0 - t) * (1.0 - t) / float(rings) * 2.4
			draw_circle(pos, rad, Color(col.r, col.g, col.b, alpha))

	func _draw_classic_drafting() -> void:
		var line_col := Color(1.0, 1.0, 1.0, 0.032)
		var step: float = 96.0
		var half_w: float = 1248.0
		var half_h: float = 864.0
		var x: float = -half_w
		while x <= half_w:
			draw_line(Vector2(x, -half_h), Vector2(x, half_h), line_col, 1.0)
			x += step
		var y: float = -half_h
		while y <= half_h:
			draw_line(Vector2(-half_w, y), Vector2(half_w, y), line_col, 1.0)
			y += step

	func _draw_new_year_scenery(_rng: RandomNumberGenerator) -> void:
		var lx: float = outer_rect.position.x
		var rx: float = outer_rect.end.x
		var ty: float = outer_rect.position.y
		var by: float = outer_rect.end.y
		var cy: float = (ty + by) * 0.5
		var span_h: float = outer_rect.size.y

		# Subtle crimson-gold diagonal lattice along flanking halls
		var lattice_col := Color(0.96, 0.78, 0.30, 0.055)
		for side: float in [-1.0, 1.0]:
			var base_x: float = (lx - 115.0) if side < 0.0 else (rx + 115.0)
			for k: int in range(-4, 5):
				var yc: float = cy + float(k) * 76.0
				draw_line(Vector2(base_x - 80.0, yc - 76.0), Vector2(base_x + 80.0, yc + 76.0), lattice_col, 1.2, true)
				draw_line(Vector2(base_x + 80.0, yc - 76.0), Vector2(base_x - 80.0, yc + 76.0), lattice_col, 1.2, true)

		# Festive red & gold Spring Couplets (春联) framing outer arena walls
		var couplet_font: Font = ResourceLoader.load("res://assets/fonts/SourceHanSansSC-Bold.otf") as Font
		if couplet_font == null:
			couplet_font = ThemeDB.fallback_font
		var couplet_texts: Array[String] = ["铁甲迎新岁", "金弹贺丰年"]
		for side_idx: int in range(2):
			var sx: float = (lx - 46.0) if side_idx == 0 else (rx + 18.0)
			var scroll_rect := Rect2(sx, cy - 118.0, 28.0, 236.0)
			draw_rect(scroll_rect.grow(2.0), Color("#D89E34"), true)
			draw_rect(scroll_rect, Color("#9B1520"), true)
			draw_rect(scroll_rect.grow(-2.0), Color(0.95, 0.78, 0.34, 0.42), false, 1.2)
			var chars_str: String = couplet_texts[side_idx]
			for g: int in range(5):
				var gy: float = scroll_rect.position.y + 32.0 + float(g) * 42.0
				var gc := Vector2(scroll_rect.get_center().x, gy)
				var ch: String = chars_str.substr(g, 1)
				draw_string(couplet_font, gc + Vector2(-12.0, 6.0), ch, HORIZONTAL_ALIGNMENT_CENTER, 24.0, 16, Color("#FDE047"))

		# Plum blossom branches & golden clouds in outer corners
		var gold := Color("#F5C852")
		_draw_plum_bough(Vector2(lx - 185.0, ty + 18.0), Vector2(1.0, 0.38), 1.0)
		_draw_plum_bough(Vector2(rx + 185.0, by - 18.0), Vector2(-1.0, -0.35), 1.0)
		_draw_cloud_swirl(Vector2(lx - 135.0, by - 48.0), 1.15, Color(gold.r, gold.g, gold.b, 0.20))
		_draw_cloud_swirl(Vector2(rx + 135.0, ty + 48.0), 1.15, Color(gold.r, gold.g, gold.b, 0.20))

		# Six ornate glowing red palace lanterns along left & right channels
		var lantern_ys: Array[float] = [ty + span_h * 0.22, cy, by - span_h * 0.22]
		for ly: float in lantern_ys:
			_draw_palace_lantern(Vector2(lx - 122.0, ly), 24.0)
			_draw_palace_lantern(Vector2(rx + 122.0, ly), 24.0)

	func _draw_palace_lantern(pos: Vector2, rad: float) -> void:
		# Smooth multi-ring optical amber lantern halo
		_draw_soft_glow(pos, rad * 2.8, Color(1.0, 0.52, 0.16), 0.24, 8)
		# Cord & wooden bracket shadow
		draw_line(pos + Vector2(0.0, -rad * 1.45), pos + Vector2(0.0, -rad * 0.9), Color("#F5C852"), 2.0, true)
		# Lantern silk body (flattened circle via multi-layer ovals/polygons)
		draw_set_transform(pos, 0.0, Vector2(1.18, 0.92))
		draw_circle(Vector2.ZERO, rad, Color("#C61D28"))
		draw_circle(Vector2(-rad * 0.18, -rad * 0.16), rad * 0.72, Color("#E3343B"))
		draw_circle(Vector2.ZERO, rad * 0.42, Color(1.0, 0.72, 0.28, 0.46))
		draw_arc(Vector2.ZERO, rad * 0.70, -PI * 0.48, PI * 0.48, 14, Color(0.97, 0.78, 0.30, 0.65), 1.3, true)
		draw_arc(Vector2.ZERO, rad * 0.70, PI * 0.52, PI * 1.48, 14, Color(0.97, 0.78, 0.30, 0.65), 1.3, true)
		draw_arc(Vector2.ZERO, rad, 0.0, TAU, 28, Color("#7A0D15"), 1.6, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# Top & bottom golden caps
		draw_rect(Rect2(pos.x - rad * 0.52, pos.y - rad * 0.98, rad * 1.04, 6.0), Color("#F5C852"), true)
		draw_rect(Rect2(pos.x - rad * 0.46, pos.y + rad * 0.80, rad * 0.92, 6.0), Color("#F5C852"), true)
		# Center gold diamond seal
		var dm := PackedVector2Array([
			pos + Vector2(0.0, -9.0),
			pos + Vector2(9.0, 0.0),
			pos + Vector2(0.0, 9.0),
			pos + Vector2(-9.0, 0.0),
		])
		draw_colored_polygon(dm, Color("#F5C852"))
		draw_colored_polygon(PackedVector2Array([
			pos + Vector2(0.0, -5.0),
			pos + Vector2(5.0, 0.0),
			pos + Vector2(0.0, 5.0),
			pos + Vector2(-5.0, 0.0),
		]), Color("#B81622"))
		# Hanging crimson/gold tassels
		for tx: float in [-4.5, 0.0, 4.5]:
			draw_line(
				pos + Vector2(tx, rad * 0.96),
				pos + Vector2(tx * 1.2, rad * 1.62),
				Color("#F5C852") if absf(tx) < 1.0 else Color("#DF2C35"),
				2.0,
				true
			)

	func _draw_plum_bough(origin_pt: Vector2, dir: Vector2, sc: float) -> void:
		var d: Vector2 = dir.normalized()
		var n := Vector2(-d.y, d.x)
		var p1: Vector2 = origin_pt + d * (68.0 * sc) + n * (14.0 * sc)
		var p2: Vector2 = p1 + d * (62.0 * sc) - n * (22.0 * sc)
		draw_line(origin_pt, p1, Color("#4D231C"), 4.2, true)
		draw_line(p1, p2, Color("#5E2B22"), 2.8, true)
		draw_line(p1, p1 + d * 24.0 + n * 28.0, Color("#5E2B22"), 2.2, true)
		for bp: Vector2 in [p1 + n * 8.0, p1 + d * 24.0 + n * 28.0, p2, origin_pt.lerp(p1, 0.55) - n * 6.0]:
			for k: int in range(5):
				var ang: float = TAU * float(k) / 5.0
				draw_circle(bp + Vector2.from_angle(ang) * 4.5, 3.6, Color(0.95, 0.36, 0.48, 0.85))
			draw_circle(bp, 2.3, Color("#FDE047"))

	func _draw_cloud_swirl(center_pt: Vector2, sc: float, col: Color) -> void:
		draw_arc(center_pt + Vector2(-14.0 * sc, 2.0), 12.0 * sc, PI * 0.4, PI * 1.8, 14, col, 2.2, true)
		draw_arc(center_pt + Vector2(2.0 * sc, -4.0), 15.0 * sc, PI * 0.9, PI * 2.1, 14, col, 2.2, true)
		draw_arc(center_pt + Vector2(18.0 * sc, 2.0), 11.0 * sc, -PI * 0.6, PI * 0.7, 14, col, 2.2, true)

	func _draw_christmas_scenery(rng: RandomNumberGenerator) -> void:
		var lx: float = outer_rect.position.x
		var rx: float = outer_rect.end.x
		var ty: float = outer_rect.position.y
		var by: float = outer_rect.end.y

		# Distant snow stars in deep pine night
		for _i: int in range(58):
			var side_left: bool = rng.randf() < 0.5
			var sx: float = rng.randf_range(lx - 245.0, lx - 22.0) if side_left else rng.randf_range(rx + 22.0, rx + 245.0)
			var sy: float = rng.randf_range(ty - 45.0, by + 45.0)
			var sr: float = rng.randf_range(1.0, 2.3)
			draw_circle(Vector2(sx, sy), sr, Color(0.86, 0.94, 1.0, rng.randf_range(0.18, 0.55)))

		# Crescent moon upper-left outside board
		var moon_pos := Vector2(lx - 178.0, ty + 28.0)
		_draw_soft_glow(moon_pos, 46.0, Color(0.75, 0.90, 1.0), 0.14, 7)
		draw_circle(moon_pos, 22.0, Color("#FEF3C7"))
		draw_circle(moon_pos + Vector2(8.0, -5.0), 19.0, Color("#0F2436"))

		# Rolling snowy hills along left, right, and lower edges
		for s: int in range(2):
			var sign_x: float = -1.0 if s == 0 else 1.0
			var edge_x: float = lx if s == 0 else rx
			var hill_col := Color("#163449")
			var cap_col := Color("#DCECF8")
			var pts := PackedVector2Array([
				Vector2(edge_x + sign_x * 260.0, by + 160.0),
				Vector2(edge_x + sign_x * 260.0, ty + outer_rect.size.y * 0.45),
				Vector2(edge_x + sign_x * 165.0, ty + outer_rect.size.y * 0.58),
				Vector2(edge_x + sign_x * 85.0, ty + outer_rect.size.y * 0.72),
				Vector2(edge_x + sign_x * 12.0, by + 35.0),
				Vector2(edge_x + sign_x * 12.0, by + 160.0),
			])
			draw_colored_polygon(pts, hill_col)
			draw_polyline(PackedVector2Array([
				Vector2(edge_x + sign_x * 255.0, ty + outer_rect.size.y * 0.45),
				Vector2(edge_x + sign_x * 165.0, ty + outer_rect.size.y * 0.58),
				Vector2(edge_x + sign_x * 85.0, ty + outer_rect.size.y * 0.72),
				Vector2(edge_x + sign_x * 12.0, by + 35.0),
			]), Color(cap_col.r, cap_col.g, cap_col.b, 0.35), 4.0, true)

		# Snow-laden Christmas pine trees decorated with star toppers & ornaments
		var tree_specs: Array[Dictionary] = [
			{"pos": Vector2(lx - 86.0, ty + outer_rect.size.y * 0.25), "scale": 1.02},
			{"pos": Vector2(lx - 152.0, ty + outer_rect.size.y * 0.50), "scale": 1.18},
			{"pos": Vector2(lx - 78.0, ty + outer_rect.size.y * 0.76), "scale": 0.96},
			{"pos": Vector2(lx - 165.0, ty + outer_rect.size.y * 0.88), "scale": 0.84},
			{"pos": Vector2(rx + 86.0, ty + outer_rect.size.y * 0.26), "scale": 0.98},
			{"pos": Vector2(rx + 150.0, ty + outer_rect.size.y * 0.52), "scale": 1.16},
			{"pos": Vector2(rx + 80.0, ty + outer_rect.size.y * 0.78), "scale": 1.04},
			{"pos": Vector2(rx + 164.0, ty + outer_rect.size.y * 0.90), "scale": 0.82},
		]
		for spec: Dictionary in tree_specs:
			_draw_christmas_tree(spec["pos"] as Vector2, float(spec["scale"]))

		# Gift boxes tucked beside lower trees
		_draw_gift_box(Vector2(lx - 118.0, by - 36.0), Vector2(22.0, 18.0), Color("#D62828"), Color("#FACC15"))
		_draw_gift_box(Vector2(lx - 96.0, by - 32.0), Vector2(16.0, 14.0), Color("#15803D"), Color("#F8FAFC"))
		_draw_gift_box(Vector2(rx + 106.0, by - 34.0), Vector2(22.0, 18.0), Color("#2563EB"), Color("#FDE047"))

	func _draw_christmas_tree(base_pos: Vector2, sc: float) -> void:
		_draw_soft_glow(base_pos + Vector2(0.0, -34.0 * sc), 56.0 * sc, Color(0.95, 0.84, 0.44), 0.12, 7)
		# Trunk
		draw_rect(Rect2(base_pos.x - 5.0 * sc, base_pos.y - 4.0 * sc, 10.0 * sc, 16.0 * sc), Color("#4A2E1B"), true)
		# Three snowy pine tiers
		var tiers: Array[Dictionary] = [
			{"top_y": -32.0, "bot_y": -2.0, "half_w": 28.0, "col": Color("#144D2E")},
			{"top_y": -54.0, "bot_y": -22.0, "half_w": 22.0, "col": Color("#1A603A")},
			{"top_y": -74.0, "bot_y": -44.0, "half_w": 15.0, "col": Color("#217548")},
		]
		for t: Dictionary in tiers:
			var ty_pt := base_pos + Vector2(0.0, float(t["top_y"]) * sc)
			var bl_pt := base_pos + Vector2(-float(t["half_w"]) * sc, float(t["bot_y"]) * sc)
			var br_pt := base_pos + Vector2(float(t["half_w"]) * sc, float(t["bot_y"]) * sc)
			draw_colored_polygon(PackedVector2Array([ty_pt, br_pt, bl_pt]), t["col"] as Color)
			# Snow crust on top edges
			draw_polyline(PackedVector2Array([
				bl_pt.lerp(ty_pt, 0.25),
				ty_pt,
				br_pt.lerp(ty_pt, 0.25),
			]), Color(0.92, 0.97, 1.0, 0.90), 2.8 * sc, true)
		# Ornaments
		var bulbs: Array[Dictionary] = [
			{"off": Vector2(-9.0, -16.0), "c": Color("#EF4444")},
			{"off": Vector2(10.0, -12.0), "c": Color("#FACC15")},
			{"off": Vector2(-6.0, -36.0), "c": Color("#38BDF8")},
			{"off": Vector2(7.0, -32.0), "c": Color("#EF4444")},
			{"off": Vector2(0.0, -54.0), "c": Color("#FDE047")},
		]
		for b: Dictionary in bulbs:
			var bp: Vector2 = base_pos + (b["off"] as Vector2) * sc
			var bc: Color = b["c"] as Color
			draw_circle(bp, 3.2 * sc, bc)
			draw_circle(bp, 6.2 * sc, Color(bc.r, bc.g, bc.b, 0.24))
		# Star topper
		var star_pos := base_pos + Vector2(0.0, -78.0 * sc)
		draw_circle(star_pos, 5.0 * sc, Color("#FDE047"))
		draw_circle(star_pos, 11.0 * sc, Color(1.0, 0.90, 0.35, 0.25))

	func _draw_gift_box(pos: Vector2, sz: Vector2, box_col: Color, rib_col: Color) -> void:
		var r := Rect2(pos - sz * 0.5, sz)
		draw_rect(r, box_col, true)
		draw_rect(Rect2(r.position.x + sz.x * 0.40, r.position.y, sz.x * 0.20, sz.y), rib_col, true)
		draw_rect(Rect2(r.position.x, r.position.y + sz.y * 0.38, sz.x, sz.y * 0.24), rib_col, true)

	func _draw_dragon_boat_scenery(_rng: RandomNumberGenerator) -> void:
		var lx: float = outer_rect.position.x
		var rx: float = outer_rect.end.x
		var ty: float = outer_rect.position.y
		var by: float = outer_rect.end.y
		var cy: float = (ty + by) * 0.5

		# Flowing river currents down left and right channels
		for s: int in range(2):
			var sign_x: float = -1.0 if s == 0 else 1.0
			var cx: float = (lx - 110.0) if s == 0 else (rx + 110.0)
			for lane: int in range(3):
				var x_off: float = (float(lane) - 1.0) * 52.0
				var stream_pts := PackedVector2Array()
				for step_i: int in range(18):
					var t: float = float(step_i) / 17.0
					var py: float = lerpf(ty - 60.0, by + 60.0, t)
					var px: float = cx + x_off + sin(t * 7.5 + float(lane) + sign_x) * 14.0
					stream_pts.append(Vector2(px, py))
				draw_polyline(stream_pts, Color(0.24, 0.72, 0.66, 0.14), 5.0, true)

		# Two sculpted top-down racing dragon boats (left paddling north, right paddling south)
		_draw_dragon_boat(Vector2(lx - 112.0, cy + 12.0), -PI * 0.5, 1.05)
		_draw_dragon_boat(Vector2(rx + 112.0, cy - 12.0), PI * 0.5, 1.05)

		# Jointed emerald bamboo clusters overhanging outer corners
		_draw_bamboo_clump(Vector2(lx - 195.0, ty + 20.0), Vector2(0.75, 0.66))
		_draw_bamboo_clump(Vector2(lx - 195.0, by - 16.0), Vector2(0.82, -0.58))
		_draw_bamboo_clump(Vector2(rx + 195.0, ty + 20.0), Vector2(-0.75, 0.66))
		_draw_bamboo_clump(Vector2(rx + 195.0, by - 16.0), Vector2(-0.82, -0.58))

		# Floating triangular zongzi leaf boats near bottom margins
		_draw_zongzi_motif(Vector2(lx - 58.0, by - 30.0), -0.22)
		_draw_zongzi_motif(Vector2(rx + 58.0, ty + 34.0), 0.28)

	func _draw_dragon_boat(center_pt: Vector2, rot: float, sc: float) -> void:
		draw_set_transform(center_pt, rot, Vector2(sc, sc))
		# White water V-wake
		draw_polyline(PackedVector2Array([Vector2(66.0, 0.0), Vector2(-42.0, -34.0)]), Color(0.82, 0.96, 0.95, 0.26), 2.5, true)
		draw_polyline(PackedVector2Array([Vector2(66.0, 0.0), Vector2(-42.0, 34.0)]), Color(0.82, 0.96, 0.95, 0.26), 2.5, true)
		# Paired oars & splashes
		for ox: float in [-34.0, -18.0, -2.0, 14.0, 30.0]:
			draw_line(Vector2(ox, -10.0), Vector2(ox - 12.0, -28.0), Color("#D8A447"), 2.4, true)
			draw_line(Vector2(ox, 10.0), Vector2(ox - 12.0, 28.0), Color("#D8A447"), 2.4, true)
			draw_circle(Vector2(ox - 13.0, -29.0), 3.6, Color(0.85, 0.97, 0.96, 0.35))
			draw_circle(Vector2(ox - 13.0, 29.0), 3.6, Color(0.85, 0.97, 0.96, 0.35))
		# Hull
		var hull := PackedVector2Array([
			Vector2(68.0, 0.0),
			Vector2(42.0, 10.5),
			Vector2(-46.0, 9.0),
			Vector2(-70.0, 0.0),
			Vector2(-46.0, -9.0),
			Vector2(42.0, -10.5),
		])
		draw_colored_polygon(hull, Color("#B91C1C"))
		draw_polyline(hull, Color("#F5C852"), 1.8, true)
		# Gold center keel & rowers bench stripes
		draw_line(Vector2(-46.0, 0.0), Vector2(44.0, 0.0), Color("#F5C852"), 2.4, true)
		for bx: float in [-34.0, -18.0, -2.0, 14.0, 30.0]:
			draw_circle(Vector2(bx, -5.0), 2.8, Color("#0F766E"))
			draw_circle(Vector2(bx, 5.0), 2.8, Color("#0F766E"))
		# Bow drum + dragon head
		draw_circle(Vector2(43.0, 0.0), 5.0, Color("#DC2626"))
		draw_arc(Vector2(43.0, 0.0), 5.0, 0.0, TAU, 14, Color("#FDE047"), 1.4)
		draw_colored_polygon(PackedVector2Array([
			Vector2(66.0, -7.0), Vector2(84.0, 0.0), Vector2(66.0, 7.0)
		]), Color("#15803D"))
		draw_line(Vector2(70.0, -6.0), Vector2(62.0, -13.0), Color("#F5C852"), 2.0, true)
		draw_line(Vector2(70.0, 6.0), Vector2(62.0, 13.0), Color("#F5C852"), 2.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_bamboo_clump(base_pt: Vector2, dir: Vector2) -> void:
		var d: Vector2 = dir.normalized()
		var n := Vector2(-d.y, d.x)
		var lengths: Array[float] = [66.0, 88.0, 58.0]
		for k: int in range(-1, 2):
			var stalk_dir: Vector2 = (d + n * float(k) * 0.22).normalized()
			var sn := Vector2(-stalk_dir.y, stalk_dir.x)
			var seg_len: float = lengths[k + 1] * 0.5
			var p0: Vector2 = base_pt + n * (float(k) * 9.0)
			var p1: Vector2 = p0 + stalk_dir * seg_len
			var bend_dir: Vector2 = stalk_dir.rotated(float(k) * 0.09)
			var p2: Vector2 = p1 + bend_dir * seg_len
			draw_line(p0, p1, Color("#1D6B4E"), 3.8, true)
			draw_line(p1, p2, Color("#247A59"), 3.2, true)
			draw_line(p1 - sn * 3.6, p1 + sn * 3.6, Color("#D8A447"), 1.8)
			# Asymmetric side-sprouting bamboo leaf pairs along nodes
			for node_pt: Vector2 in [p1, p2]:
				var side_s: float = -1.0 if node_pt == p1 else 1.0
				for ang_off: float in [0.42 * side_s, 0.78 * side_s]:
					var ld: Vector2 = bend_dir.rotated(ang_off)
					var ln := Vector2(-ld.y, ld.x)
					draw_colored_polygon(PackedVector2Array([
						node_pt,
						node_pt + ld * 12.0 + ln * 3.2,
						node_pt + ld * 24.0,
						node_pt + ld * 12.0 - ln * 3.2,
					]), Color("#2F9368"))

	func _draw_zongzi_motif(pos: Vector2, rot: float) -> void:
		draw_set_transform(pos, rot, Vector2.ONE)
		var tri := PackedVector2Array([Vector2(0.0, -14.0), Vector2(14.0, 10.0), Vector2(-14.0, 10.0)])
		draw_colored_polygon(tri, Color("#1E7B4F"))
		draw_polyline(tri, Color("#0E4A2D"), 1.6, true)
		draw_line(Vector2(-7.0, -2.0), Vector2(8.0, 10.0), Color("#E4B65B"), 2.0, true)
		draw_line(Vector2(7.0, -2.0), Vector2(-8.0, 10.0), Color("#E4B65B"), 2.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_west_lake_scenery(_rng: RandomNumberGenerator) -> void:
		var lx: float = outer_rect.position.x
		var rx: float = outer_rect.end.x
		var ty: float = outer_rect.position.y
		var by: float = outer_rect.end.y
		var cy: float = (ty + by) * 0.5

		# Soft distant ink-wash hills framing upper horizons
		var mist_l := PackedVector2Array([
			Vector2(lx - 260.0, ty + 140.0),
			Vector2(lx - 185.0, ty - 25.0),
			Vector2(lx - 105.0, ty + 35.0),
			Vector2(lx - 35.0, ty - 8.0),
			Vector2(lx + 15.0, ty + 140.0),
		])
		draw_colored_polygon(mist_l, Color(0.08, 0.25, 0.29, 0.55))
		var mist_r := PackedVector2Array([
			Vector2(rx - 15.0, ty + 145.0),
			Vector2(rx + 60.0, ty - 12.0),
			Vector2(rx + 145.0, ty + 38.0),
			Vector2(rx + 230.0, ty - 30.0),
			Vector2(rx + 265.0, ty + 145.0),
		])
		draw_colored_polygon(mist_r, Color(0.08, 0.25, 0.29, 0.55))

		# Lush lotus pad & pink lotus blossom clusters on West Lake surface
		var pads: Array[Dictionary] = [
			{"pos": Vector2(lx - 78.0, ty + 96.0), "r": 28.0, "notch": 0.4, "flower": true},
			{"pos": Vector2(lx - 148.0, ty + 160.0), "r": 22.0, "notch": -0.9, "flower": false},
			{"pos": Vector2(lx - 132.0, by - 120.0), "r": 32.0, "notch": 1.1, "flower": true},
			{"pos": Vector2(lx - 66.0, by - 58.0), "r": 20.0, "notch": -0.3, "flower": false},
			{"pos": Vector2(rx + 84.0, ty + 125.0), "r": 30.0, "notch": 2.4, "flower": true},
			{"pos": Vector2(rx + 154.0, ty + 195.0), "r": 21.0, "notch": 0.6, "flower": false},
			{"pos": Vector2(rx + 74.0, by - 105.0), "r": 26.0, "notch": -1.8, "flower": false},
			{"pos": Vector2(rx + 148.0, by - 56.0), "r": 30.0, "notch": 0.8, "flower": true},
		]
		for p: Dictionary in pads:
			var ppos: Vector2 = p["pos"] as Vector2
			var pr: float = float(p["r"])
			_draw_lotus_pad(ppos, pr, float(p["notch"]))
			if bool(p["flower"]):
				_draw_lotus_flower(ppos + Vector2(pr * 0.25, -pr * 0.25), pr * 0.62)

		# Three Pools Mirroring the Moon (三潭印月) iconic glowing stone pagodas
		for lantern_pos: Vector2 in [
			Vector2(lx - 138.0, cy + 4.0),
			Vector2(rx + 136.0, cy - 18.0),
			Vector2(lx - 80.0, by - 165.0),
		]:
			_draw_stone_moon_pagoda(lantern_pos)

		# Graceful swaying weeping-willow branches entering top outer corners
		_draw_willow_branch(Vector2(lx - 215.0, ty - 28.0), Vector2(0.75, 0.68))
		_draw_willow_branch(Vector2(rx + 215.0, ty - 28.0), Vector2(-0.75, 0.68))

	func _draw_lotus_pad(pos: Vector2, rad: float, notch_ang: float) -> void:
		var pts := PackedVector2Array([pos])
		for i: int in range(22):
			var a: float = notch_ang + 0.35 + (TAU - 0.55) * float(i) / 21.0
			pts.append(pos + Vector2.from_angle(a) * rad)
		draw_colored_polygon(pts, Color("#1E6F54"))
		draw_polyline(pts, Color("#3B9E7A"), 1.6, true)
		for k: int in range(6):
			var va: float = notch_ang + 0.7 + (TAU - 1.1) * float(k) / 5.0
			draw_line(pos, pos + Vector2.from_angle(va) * (rad * 0.78), Color(0.55, 0.86, 0.72, 0.35), 1.1)

	func _draw_lotus_flower(pos: Vector2, rad: float) -> void:
		for k: int in range(8):
			var a: float = TAU * float(k) / 8.0
			var d := Vector2.from_angle(a)
			var n := Vector2(-d.y, d.x)
			var petal := PackedVector2Array([
				pos,
				pos + d * (rad * 0.55) + n * (rad * 0.34),
				pos + d * rad,
				pos + d * (rad * 0.55) - n * (rad * 0.34),
			])
			draw_colored_polygon(petal, Color("#F48FB1") if k % 2 == 0 else Color("#F8BBD0"))
		draw_circle(pos, rad * 0.30, Color("#FDE047"))

	func _draw_stone_moon_pagoda(pos: Vector2) -> void:
		_draw_soft_glow(pos, 38.0, Color(1.0, 0.80, 0.34), 0.30, 8)
		draw_circle(pos, 14.0, Color("#B4C6C6"))
		draw_circle(pos, 10.5, Color("#DCE6E6"))
		draw_circle(pos, 5.2, Color("#FEF08A"))
		draw_arc(pos, 14.0, 0.0, TAU, 20, Color("#4D656A"), 1.5)

	func _draw_willow_branch(origin_pt: Vector2, dir: Vector2) -> void:
		var d: Vector2 = dir.normalized()
		for i: int in range(5):
			var start_p: Vector2 = origin_pt + d * (float(i) * 34.0)
			var sway: float = 10.0 * sin(float(i) * 1.1)
			var end_p: Vector2 = start_p + Vector2(sway, 92.0 + float(i % 2) * 28.0)
			draw_line(start_p, end_p, Color("#3B7A57"), 1.6, true)
			for s: int in range(1, 6):
				var t: float = float(s) / 6.0
				var lp: Vector2 = start_p.lerp(end_p, t)
				draw_circle(lp + Vector2(-3.0, 2.0), 2.8, Color("#56A876"))
				draw_circle(lp + Vector2(3.0, 5.0), 2.5, Color("#68BE89"))

	func _draw_alpine_scenery(_rng: RandomNumberGenerator) -> void:
		var lx: float = outer_rect.position.x
		var rx: float = outer_rect.end.x
		var ty: float = outer_rect.position.y
		var by: float = outer_rect.end.y

		# High-mountain angular faceted snowy peaks positioned cleanly below TopBar
		_draw_snow_peak(Vector2(lx - 132.0, ty + 240.0), 135.0, 195.0)
		_draw_snow_peak(Vector2(lx - 72.0, ty + 395.0), 102.0, 150.0)
		_draw_snow_peak(Vector2(rx + 132.0, ty + 230.0), 135.0, 190.0)
		_draw_snow_peak(Vector2(rx + 74.0, ty + 395.0), 102.0, 150.0)

		# Two-tiered alpine conifer silhouettes along foothill slopes
		for tree_p: Vector2 in [
			Vector2(lx - 168.0, by - 118.0), Vector2(lx - 130.0, by - 104.0),
			Vector2(lx - 86.0, by - 110.0), Vector2(rx + 166.0, by - 116.0),
			Vector2(rx + 126.0, by - 102.0), Vector2(rx + 84.0, by - 108.0),
		]:
			var tp: Vector2 = tree_p
			draw_colored_polygon(PackedVector2Array([
				tp + Vector2(0.0, -32.0), tp + Vector2(15.0, 0.0), tp + Vector2(-15.0, 0.0)
			]), Color("#162938"))
			draw_colored_polygon(PackedVector2Array([
				tp + Vector2(0.0, -50.0), tp + Vector2(11.0, -18.0), tp + Vector2(-11.0, -18.0)
			]), Color("#1C3446"))
			draw_polyline(PackedVector2Array([
				tp + Vector2(-5.5, -34.0), tp + Vector2(0.0, -50.0), tp + Vector2(5.5, -34.0)
			]), Color(0.86, 0.94, 0.99, 0.70), 2.0, true)

		# Unified seamless billowing Sea of Clouds (云海) along left and right valleys
		_draw_cloud_sea(lx - 260.0, lx + 8.0, by - 46.0, by + 120.0, Color(0.76, 0.86, 0.96, 0.19), 18.0, 0.0)
		_draw_cloud_sea(lx - 260.0, lx + 4.0, by - 22.0, by + 120.0, Color(0.88, 0.94, 1.0, 0.28), 14.0, 1.3)
		_draw_cloud_sea(rx - 8.0, rx + 260.0, by - 44.0, by + 120.0, Color(0.76, 0.86, 0.96, 0.19), 18.0, 2.1)
		_draw_cloud_sea(rx - 4.0, rx + 260.0, by - 20.0, by + 120.0, Color(0.88, 0.94, 1.0, 0.28), 14.0, 0.7)

	func _draw_snow_peak(base_center: Vector2, half_w: float, height: float) -> void:
		var apex := base_center + Vector2(0.0, -height)
		var bl := base_center + Vector2(-half_w, 0.0)
		var br := base_center + Vector2(half_w, 0.0)
		var ridge := base_center + Vector2(-half_w * 0.08, -height * 0.15)
		# Left sunlit rock + right shadow rock
		draw_colored_polygon(PackedVector2Array([apex, ridge, bl]), Color("#36485E"))
		draw_colored_polygon(PackedVector2Array([apex, br, ridge]), Color("#223042"))
		# Jagged snow cap
		var sl: Vector2 = apex.lerp(bl, 0.44)
		var sr: Vector2 = apex.lerp(br, 0.42)
		var sm: Vector2 = apex.lerp(ridge, 0.52)
		draw_colored_polygon(PackedVector2Array([apex, sm, sl]), Color("#E8F2FA"))
		draw_colored_polygon(PackedVector2Array([apex, sr, sm]), Color("#B6CDE2"))

	func _draw_cloud_sea(x0: float, x1: float, crest_y: float, bot_y: float, col: Color, amp: float, phase: float) -> void:
		var pts := PackedVector2Array([Vector2(x0, bot_y)])
		var steps: int = 24
		for i: int in range(steps + 1):
			var t: float = float(i) / float(steps)
			var px: float = lerpf(x0, x1, t)
			var wave: float = absf(sin(t * PI * 3.5 + phase)) * amp
			pts.append(Vector2(px, crest_y - wave))
		pts.append(Vector2(x1, bot_y))
		draw_colored_polygon(pts, col)


class ThemeAnimatedCanvas extends Node2D:
	var outer_rect: Rect2 = Rect2()
	var theme_id: StringName = &"classic"
	var def: Dictionary = {}
	var seed_val: int = 1
	var _elapsed: float = 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_elapsed += delta
		queue_redraw()

	func _draw() -> void:
		var lx: float = outer_rect.position.x
		var rx: float = outer_rect.end.x
		var ty: float = outer_rect.position.y
		var by: float = outer_rect.end.y
		var cy: float = (ty + by) * 0.5

		match theme_id:
			&"new_year":
				for i: int in range(3):
					var ly: float = lerpf(ty + outer_rect.size.y * 0.22, by - outer_rect.size.y * 0.22, float(i) * 0.5)
					var pulse: float = 0.5 + 0.5 * sin(_elapsed * 2.4 + float(i) * 1.4)
					for ring_i: int in range(4):
						var rf: float = lerpf(1.0, 0.35, float(ring_i) / 4.0)
						var a: float = (0.014 + 0.018 * pulse) * (1.0 - float(ring_i) / 4.5)
						var pcol := Color(1.0, 0.65, 0.20, a)
						draw_circle(Vector2(lx - 122.0, ly), (64.0 + 6.0 * pulse) * rf, pcol)
						draw_circle(Vector2(rx + 122.0, ly), (64.0 + 6.0 * pulse) * rf, pcol)
			&"christmas":
				for i: int in range(6):
					var side: float = -1.0 if i < 3 else 1.0
					var bx: float = (lx - 86.0 - float(i % 3) * 32.0) if side < 0.0 else (rx + 86.0 + float(i % 3) * 32.0)
					var by_p: float = ty + 65.0 + float(i % 3) * 120.0
					var twk: float = 0.4 + 0.6 * absf(sin(_elapsed * 2.8 + float(i) * 1.1))
					draw_circle(Vector2(bx, by_p), 2.5 * twk + 1.0, Color(0.95, 0.98, 1.0, 0.55 * twk))
			&"dragon_boat", &"west_lake":
				var r_col: Color = Color(0.75, 0.95, 0.92, 0.22) if theme_id == &"west_lake" else Color(0.65, 0.95, 0.88, 0.18)
				for idx: int in range(4):
					var phase: float = fmod(_elapsed * 0.35 + float(idx) * 0.25, 1.0)
					var side_x: float = (lx - 110.0) if idx % 2 == 0 else (rx + 110.0)
					var py: float = cy + (float(idx) - 1.5) * 90.0
					var radius: float = lerpf(8.0, 34.0, phase)
					draw_arc(Vector2(side_x, py), radius, 0.0, TAU, 24, Color(r_col.r, r_col.g, r_col.b, (1.0 - phase) * r_col.a), 1.3, true)
			&"alpine":
				var drift: float = fmod(_elapsed * 14.0, 120.0) - 60.0
				for wisp: Dictionary in [
					{"pos": Vector2(lx - 120.0 + drift * 0.4, ty + 230.0), "r": 24.0},
					{"pos": Vector2(rx + 120.0 - drift * 0.4, ty + 210.0), "r": 26.0},
				]:
					var wp: Vector2 = wisp["pos"] as Vector2
					var wr: float = float(wisp["r"])
					draw_set_transform(wp, 0.0, Vector2(2.8, 0.42))
					for r_i: int in range(3):
						draw_circle(Vector2.ZERO, wr * (1.0 - float(r_i) * 0.25), Color(0.86, 0.93, 1.0, 0.045))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class ThemeFloorCanvas extends Node2D:
	var origin: Vector2 = Vector2.ZERO
	var cols: int = 10
	var rows: int = 7
	var cell_size: float = 96.0
	var theme_id: StringName = &"classic"
	var def: Dictionary = {}
	var seed_val: int = 1

	func _draw() -> void:
		var floor_alt: Color = def.get("floor_alt", Color("#E4E8EE")) as Color
		var grid_col: Color = def.get("grid_color", Color("#D5DBE3")) as Color
		var trim_col: Color = def.get("wall_trim", Color("#94A3B8")) as Color
		var w: float = float(cols) * cell_size
		var h: float = float(rows) * cell_size
		var center := origin + Vector2(w * 0.5, h * 0.5)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_val + 313

		# Alternating subtle stone/tile modulation + theme tile geometry
		for y: int in range(rows):
			for x: int in range(cols):
				var cell_rect := Rect2(origin + Vector2(float(x) * cell_size, float(y) * cell_size), Vector2(cell_size, cell_size))
				if theme_id == &"west_lake":
					# Staggered bluestone slab rows
					var offset_x: float = (cell_size * 0.5) if (y % 2 == 1) else 0.0
					for sub_i: int in range(2):
						var sr := Rect2(cell_rect.position.x + float(sub_i) * cell_size * 0.5, cell_rect.position.y, cell_size * 0.5, cell_size * 0.5)
						if (x + y + sub_i) % 2 == 0:
							draw_rect(sr, Color(floor_alt.r, floor_alt.g, floor_alt.b, 0.48), true)
					draw_line(
						Vector2(cell_rect.position.x + offset_x * 0.25, cell_rect.position.y + cell_size * 0.5),
						Vector2(cell_rect.end.x, cell_rect.position.y + cell_size * 0.5),
						Color(grid_col.r, grid_col.g, grid_col.b, 0.55),
						1.0
					)
				elif rng.randf() < 0.28:
					draw_rect(cell_rect, Color(floor_alt.r, floor_alt.g, floor_alt.b, 0.60), true)

		# Crisp floor tile seams
		for x: int in range(1, cols):
			var lx: float = origin.x + float(x) * cell_size
			draw_line(Vector2(lx, origin.y), Vector2(lx, origin.y + h), grid_col, 1.0)
		for y: int in range(1, rows):
			var ly: float = origin.y + float(y) * cell_size
			draw_line(Vector2(origin.x, ly), Vector2(origin.x + w, ly), grid_col, 1.0)

		# Interior theme watermarks & delicate accents (low alpha to keep 4 tank colors clear)
		match theme_id:
			&"new_year":
				# Corner key-fret L-fillets in perimeter cells
				var f_col := Color(0.84, 0.56, 0.14, 0.20)
				for k: int in range(cols):
					draw_rect(Rect2(origin + Vector2(float(k) * cell_size + 8.0, 8.0), Vector2(cell_size - 16.0, cell_size - 16.0)), f_col, false, 1.0)
					draw_rect(Rect2(origin + Vector2(float(k) * cell_size + 8.0, h - cell_size + 8.0), Vector2(cell_size - 16.0, cell_size - 16.0)), f_col, false, 1.0)
				# Central octagonal Fu courtyard medallion (subtle watermark)
				draw_circle(center, 66.0, Color(0.82, 0.18, 0.20, 0.08))
				draw_arc(center, 64.0, 0.0, TAU, 8, Color(0.84, 0.56, 0.14, 0.22), 2.0, true)
				draw_arc(center, 52.0, 0.0, TAU, 8, Color(0.82, 0.18, 0.20, 0.20), 1.4, true)
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(0.0, -30.0), center + Vector2(30.0, 0.0),
					center + Vector2(0.0, 30.0), center + Vector2(-30.0, 0.0),
				]), Color(0.84, 0.18, 0.22, 0.12))
				var fu_font: Font = ResourceLoader.load("res://assets/fonts/SourceHanSansSC-Bold.otf") as Font
				if fu_font == null:
					fu_font = ThemeDB.fallback_font
				draw_string(fu_font, center + Vector2(-24.0, 14.0), "福", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 40, Color(0.76, 0.14, 0.18, 0.17))
			&"christmas":
				# Subtle snowflake watermarks & corner frost triangles
				var ice_col := Color(0.55, 0.76, 0.94, 0.26)
				for y: int in range(rows):
					for x: int in range(cols):
						if (x * 3 + y * 5) % 4 == 1:
							var sc: Vector2 = origin + Vector2((float(x) + 0.5) * cell_size, (float(y) + 0.5) * cell_size)
							for k: int in range(3):
								var d := Vector2.from_angle(float(k) * PI / 3.0)
								draw_line(sc - d * 14.0, sc + d * 14.0, ice_col, 1.2, true)
						if rng.randf() < 0.22:
							var cp: Vector2 = origin + Vector2(float(x) * cell_size + 14.0, float(y) * cell_size + 14.0)
							draw_circle(cp, 11.0, Color(1.0, 1.0, 1.0, 0.45))
			&"dragon_boat":
				# Woven bamboo grain + central river-drum medallion + delicate bamboo-leaf watermarks
				var grain_col := Color(0.16, 0.46, 0.36, 0.08)
				for y: int in range(rows):
					for x: int in range(cols):
						if (x + y) % 2 == 0:
							var p0: Vector2 = origin + Vector2(float(x) * cell_size, float(y) * cell_size)
							for g: int in range(3):
								var off: float = 24.0 + float(g) * 24.0
								draw_line(p0 + Vector2(12.0, off), p0 + Vector2(cell_size - 12.0, off), grain_col, 1.0)
						if (x + y * 2) % 5 == 0:
							var lc: Vector2 = origin + Vector2((float(x) + 0.5) * cell_size, (float(y) + 0.5) * cell_size)
							var stem: Vector2 = lc + Vector2(-10.0, 6.0)
							for l_ang: float in [-0.25, -0.82]:
								var ld: Vector2 = Vector2.from_angle(l_ang)
								var ln := Vector2(-ld.y, ld.x)
								draw_colored_polygon(PackedVector2Array([
									stem,
									stem + ld * 10.0 + ln * 2.8,
									stem + ld * 21.0,
									stem + ld * 10.0 - ln * 2.8,
								]), Color(0.14, 0.52, 0.38, 0.14))
				draw_arc(center, 58.0, 0.0, TAU, 36, Color(trim_col.r, trim_col.g, trim_col.b, 0.22), 2.0, true)
				draw_circle(center, 34.0, Color(0.12, 0.48, 0.38, 0.09))
			&"west_lake":
				# Subtle ink-stone rain ripples & central pale pink lotus rosette
				for y: int in range(rows):
					for x: int in range(cols):
						if (x * 7 + y * 3) % 5 == 2:
							var rc: Vector2 = origin + Vector2((float(x) + 0.5) * cell_size, (float(y) + 0.5) * cell_size)
							draw_arc(rc, 14.0, 0.0, TAU, 20, Color(0.24, 0.52, 0.56, 0.14), 1.0, true)
							draw_arc(rc, 24.0, 0.0, TAU, 24, Color(0.24, 0.52, 0.56, 0.09), 1.0, true)
				for k: int in range(8):
					var d := Vector2.from_angle(TAU * float(k) / 8.0)
					var n := Vector2(-d.y, d.x)
					draw_colored_polygon(PackedVector2Array([
						center, center + d * 28.0 + n * 14.0, center + d * 50.0, center + d * 28.0 - n * 14.0
					]), Color(0.92, 0.50, 0.64, 0.11))
				draw_circle(center, 12.0, Color(0.92, 0.78, 0.30, 0.16))
			&"alpine":
				# Continuous sweeping topographic contour ellipses & small altitude markers
				var topo_col := Color(0.35, 0.44, 0.56, 0.16)
				for r_step: float in [42.0, 88.0, 144.0, 210.0]:
					draw_arc(center + Vector2(-48.0, 16.0), r_step, -0.4, PI + 1.2, 32, topo_col, 1.1, true)
					draw_arc(center + Vector2(96.0, -28.0), r_step * 0.78, -0.8, PI * 1.4, 28, topo_col, 1.0, true)
				draw_arc(center, 36.0, 0.0, TAU, 24, Color(0.32, 0.42, 0.54, 0.22), 1.4, true)
				draw_line(center + Vector2(-18.0, 0.0), center + Vector2(18.0, 0.0), topo_col, 1.4)
				draw_line(center + Vector2(0.0, -18.0), center + Vector2(0.0, 18.0), topo_col, 1.4)


class ThemeWallCanvas extends Node2D:
	var is_horizontal: bool = true
	var span_len: float = 96.0
	var phys_size: Vector2 = Vector2(108.0, 12.0)
	var theme_id: StringName = &"classic"
	var def: Dictionary = {}

	func _draw() -> void:
		var hx: float = phys_size.x * 0.5
		var hy: float = phys_size.y * 0.5
		var full_r := Rect2(-hx, -hy, phys_size.x, phys_size.y)
		var wall_col: Color = def.get("wall_color", Color("#3A414C")) as Color
		var wall_dark: Color = def.get("wall_dark", wall_col.darkened(0.4)) as Color
		var wall_hi: Color = def.get("wall_highlight", wall_col.lightened(0.25)) as Color
		var trim_col: Color = def.get("wall_trim", Color("#F5C852")) as Color

		draw_rect(full_r, wall_dark, true)
		draw_rect(full_r.grow(-1.4), wall_col, true)

		match theme_id:
			&"new_year":
				# Vermilion highlight strip + crisp gold lacquer ridge & nailheads
				if is_horizontal:
					draw_rect(Rect2(-hx + 2.0, -hy + 1.4, phys_size.x - 4.0, 2.5), wall_hi, true)
					draw_line(Vector2(-hx + 4.0, 0.0), Vector2(hx - 4.0, 0.0), trim_col, 2.0)
					var sx: float = -hx + 24.0
					while sx < hx - 12.0:
						draw_circle(Vector2(sx, 0.0), 1.8, trim_col)
						sx += 48.0
				else:
					draw_rect(Rect2(-hx + 1.4, -hy + 2.0, 2.5, phys_size.y - 4.0), wall_hi, true)
					draw_line(Vector2(0.0, -hy + 4.0), Vector2(0.0, hy - 4.0), trim_col, 2.0)
					var sy: float = -hy + 24.0
					while sy < hy - 12.0:
						draw_circle(Vector2(0.0, sy), 1.8, trim_col)
						sy += 48.0
			&"christmas":
				# Pine timber + diagonal crimson candy ticks + fluffy white snow ridge cap
				if is_horizontal:
					var sx: float = -hx + 18.0
					while sx < hx - 10.0:
						draw_line(Vector2(sx - 3.0, hy - 2.0), Vector2(sx + 3.0, -hy + 4.0), trim_col, 2.2)
						sx += 36.0
					draw_rect(Rect2(-hx + 1.2, -hy + 1.0, phys_size.x - 2.4, 4.0), wall_hi, true)
					draw_line(Vector2(-hx + 1.4, -hy + 4.8), Vector2(hx - 1.4, -hy + 4.8), Color("#BFD8EE"), 1.0)
				else:
					var sy: float = -hy + 18.0
					while sy < hy - 10.0:
						draw_line(Vector2(-hx + 4.0, sy - 3.0), Vector2(hx - 2.0, sy + 3.0), trim_col, 2.2)
						sy += 36.0
					draw_rect(Rect2(-hx + 1.0, -hy + 1.2, 4.0, phys_size.y - 2.4), wall_hi, true)
			&"dragon_boat":
				# Jade highlight + amber bamboo joint nodes every 32px
				if is_horizontal:
					draw_rect(Rect2(-hx + 2.0, -hy + 1.6, phys_size.x - 4.0, 2.8), wall_hi, true)
					var sx: float = -hx + 16.0
					while sx < hx - 8.0:
						draw_line(Vector2(sx, -hy + 1.2), Vector2(sx, hy - 1.2), wall_dark, 2.8)
						draw_line(Vector2(sx, -hy + 1.4), Vector2(sx, hy - 1.4), trim_col, 1.4)
						sx += 32.0
				else:
					draw_rect(Rect2(-hx + 1.6, -hy + 2.0, 2.8, phys_size.y - 4.0), wall_hi, true)
					var sy: float = -hy + 16.0
					while sy < hy - 8.0:
						draw_line(Vector2(-hx + 1.2, sy), Vector2(hx - 1.2, sy), wall_dark, 2.8)
						draw_line(Vector2(-hx + 1.4, sy), Vector2(hx - 1.4, sy), trim_col, 1.4)
						sy += 32.0
			&"west_lake":
				# White plaster outer trim (粉墙) + charcoal tiled roof spine (黛瓦) with tile ribs
				if is_horizontal:
					draw_rect(Rect2(-hx + 1.2, -hy + 1.2, phys_size.x - 2.4, 2.2), wall_hi, true)
					draw_rect(Rect2(-hx + 1.2, hy - 3.4, phys_size.x - 2.4, 2.2), wall_hi, true)
					var sx: float = -hx + 10.0
					while sx < hx - 6.0:
						draw_line(Vector2(sx, -hy + 3.2), Vector2(sx, hy - 3.2), trim_col, 1.1)
						sx += 12.0
				else:
					draw_rect(Rect2(-hx + 1.2, -hy + 1.2, 2.2, phys_size.y - 2.4), wall_hi, true)
					draw_rect(Rect2(hx - 3.4, -hy + 1.2, 2.2, phys_size.y - 2.4), wall_hi, true)
					var sy: float = -hy + 10.0
					while sy < hy - 6.0:
						draw_line(Vector2(-hx + 3.2, sy), Vector2(hx - 3.2, sy), trim_col, 1.1)
						sy += 12.0
			&"alpine":
				# Granite facets + crisp snow-ridge cap
				if is_horizontal:
					var sx: float = -hx + 12.0
					while sx < hx - 10.0:
						draw_line(Vector2(sx - 4.0, hy - 1.6), Vector2(sx + 4.0, -hy + 3.6), trim_col, 1.3)
						sx += 22.0
					draw_rect(Rect2(-hx + 1.2, -hy + 1.0, phys_size.x - 2.4, 3.6), wall_hi, true)
				else:
					var sy: float = -hy + 12.0
					while sy < hy - 10.0:
						draw_line(Vector2(-hx + 3.6, sy - 4.0), Vector2(hx - 1.6, sy + 4.0), trim_col, 1.3)
						sy += 22.0
					draw_rect(Rect2(-hx + 1.0, -hy + 1.2, 3.6, phys_size.y - 2.4), wall_hi, true)


class ThemeCornerCanvas extends Node2D:
	var wall_thickness: float = 12.0
	var is_outer_corner: bool = false
	var is_outer_edge: bool = false
	var vx: int = 0
	var vy: int = 0
	var theme_id: StringName = &"classic"
	var def: Dictionary = {}

	func _draw() -> void:
		var corner_col: Color = def.get("corner_color", Color("#2E3540")) as Color
		var corner_acc: Color = def.get("corner_accent", Color("#F5C852")) as Color
		var wall_dark: Color = def.get("wall_dark", Color("#111827")) as Color
		var half: float = wall_thickness * 0.5 + 1.5
		var box := Rect2(-half, -half, half * 2.0, half * 2.0)

		draw_rect(box.grow(0.8), wall_dark, true)
		draw_rect(box, corner_col, true)
		draw_rect(box.grow(-2.2), corner_acc, false, 1.4)

		match theme_id:
			&"new_year":
				draw_circle(Vector2.ZERO, 2.4, corner_acc)
				if is_outer_corner or (is_outer_edge and (vx + vy) % 2 == 0):
					# Miniature glowing red palace lantern finial
					draw_circle(Vector2.ZERO, 13.0, Color(1.0, 0.52, 0.16, 0.24))
					draw_circle(Vector2.ZERO, 5.2, Color("#E11D2E"))
					draw_circle(Vector2(-1.0, -1.0), 2.4, Color("#FB923C"))
					draw_arc(Vector2.ZERO, 5.2, 0.0, TAU, 14, corner_acc, 1.2, true)
			&"christmas":
				draw_rect(Rect2(-half * 0.72, -half * 0.72, half * 1.44, half * 0.7), Color("#F4FAFF"), true)
				if is_outer_corner:
					draw_arc(Vector2.ZERO, 6.2, 0.0, TAU, 16, Color("#15803D"), 3.2, true)
					draw_circle(Vector2(-3.0, 4.5), 1.8, Color("#EF4444"))
					draw_circle(Vector2(3.0, 4.5), 1.8, Color("#EF4444"))
					draw_circle(Vector2(0.0, 5.5), 1.8, Color("#FACC15"))
				elif is_outer_edge and (vx + vy) % 2 == 0:
					var bulb_cols: Array[Color] = [Color("#EF4444"), Color("#FACC15"), Color("#38BDF8")]
					var bc: Color = bulb_cols[(vx + vy) % 3]
					draw_circle(Vector2.ZERO, 8.0, Color(bc.r, bc.g, bc.b, 0.26))
					draw_circle(Vector2.ZERO, 2.8, bc)
			&"dragon_boat":
				draw_line(Vector2(-half + 2.0, -half + 2.0), Vector2(half - 2.0, half - 2.0), corner_acc, 1.4)
				draw_line(Vector2(half - 2.0, -half + 2.0), Vector2(-half + 2.0, half - 2.0), corner_acc, 1.4)
				draw_circle(Vector2.ZERO, 2.2, corner_acc)
				if is_outer_corner:
					draw_circle(Vector2.ZERO, 5.5, Color("#B91C1C"))
					draw_arc(Vector2.ZERO, 5.5, 0.0, TAU, 14, corner_acc, 1.6, true)
			&"west_lake":
				# White stone cap with charcoal finial square
				draw_rect(Rect2(-3.2, -3.2, 6.4, 6.4), corner_acc, true)
				if is_outer_corner:
					draw_circle(Vector2.ZERO, 12.0, Color(1.0, 0.80, 0.34, 0.26))
					draw_circle(Vector2.ZERO, 4.5, Color("#FEF08A"))
					draw_arc(Vector2.ZERO, 5.2, 0.0, TAU, 14, corner_acc, 1.2, true)
			&"alpine":
				draw_colored_polygon(PackedVector2Array([
					Vector2(0.0, -half + 1.0), Vector2(half - 1.0, 0.0),
					Vector2(0.0, half - 1.0), Vector2(-half + 1.0, 0.0),
				]), corner_acc)
				if is_outer_corner:
					draw_line(Vector2.ZERO, Vector2(0.0, -11.0), Color("#E2E8F0"), 1.6)
					draw_colored_polygon(PackedVector2Array([
						Vector2(0.0, -11.0), Vector2(8.0, -8.0), Vector2(0.0, -5.0)
					]), Color("#EF4444"))
