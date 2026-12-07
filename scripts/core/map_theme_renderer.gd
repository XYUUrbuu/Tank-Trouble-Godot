class_name MapThemeRenderer
extends RefCounted
## Renders HD full-art theme backgrounds (aligned so the central ~72% playable clearing matches
## the maze outer_rect), subtle interior grid guides, cel-shaded themed walls/corners, and gentle
## ambient weather particles — strictly decoupled from physics colliders and A* navigation.


## Looks up a map theme definition from GameConfig's constant dictionary (safe in --script mode).
static func get_theme_def(theme_id: StringName) -> Dictionary:
	var defs: Dictionary = GameConfig.MAP_THEME_DEFS
	if defs.has(theme_id):
		return defs[theme_id] as Dictionary
	return defs[&"classic"] as Dictionary


## Places the full-art 1280x720 theme PNG at z_index = -5 with uniform aspect scaling and aligns
## its central safe_area (~72%) directly over the maze outer_rect. Returns the ThemeBackdrop root.
static func build_scenic_background(
	parent: Node2D,
	outer_rect: Rect2,
	_theme_id: StringName,
	def: Dictionary
) -> Node2D:
	var root := Node2D.new()
	root.name = "ThemeBackdrop"
	root.z_index = -5
	parent.add_child(root)

	# Safety solid edge fill far outside viewport so camera shake never reveals raw clear color.
	var edge_fill := Polygon2D.new()
	edge_fill.name = "EdgeFill"
	edge_fill.z_index = -5 # Effective z = -10
	edge_fill.color = def.get("bg_edge", Color("#171C24")) as Color
	var pad_rect: Rect2 = outer_rect.grow(1400.0)
	edge_fill.polygon = PackedVector2Array([
		pad_rect.position,
		Vector2(pad_rect.end.x, pad_rect.position.y),
		pad_rect.end,
		Vector2(pad_rect.position.x, pad_rect.end.y),
	])
	root.add_child(edge_fill)

	var bg_path: String = str(def.get("bg_texture", ""))
	var bg_tex: Texture2D = null
	if not bg_path.is_empty() and ResourceLoader.exists(bg_path):
		bg_tex = ResourceLoader.load(bg_path) as Texture2D

	if bg_tex != null:
		var tex_sz: Vector2 = bg_tex.get_size()
		var safe: Vector2 = def.get("safe_area", Vector2(0.72, 0.72)) as Vector2
		var sx: float = outer_rect.size.x / maxf(1.0, tex_sz.x * safe.x)
		var sy: float = outer_rect.size.y / maxf(1.0, tex_sz.y * safe.y)
		var uniform_scale: float = maxf(sx, sy)

		var sprite := Sprite2D.new()
		sprite.name = "ThemeBgSprite"
		sprite.texture = bg_tex
		sprite.centered = true
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sprite.position = outer_rect.get_center()
		sprite.scale = Vector2(uniform_scale, uniform_scale)
		root.add_child(sprite)

	return root


## Ensures the scenic background Sprite2D uniformly covers the fitted Camera2D viewport + shake margin.
static func ensure_backdrop_covers_camera(
	maze_root: Node2D,
	camera: Camera2D,
	viewport_size: Vector2,
	shake_margin: float = 24.0
) -> void:
	if not is_instance_valid(maze_root) or camera == null:
		return
	var sprite: Sprite2D = maze_root.get_node_or_null("ThemeBackdrop/ThemeBgSprite") as Sprite2D
	if sprite == null or sprite.texture == null:
		return
	var tex_sz: Vector2 = sprite.texture.get_size()
	if tex_sz.x <= 1.0 or tex_sz.y <= 1.0:
		return

	var zx: float = maxf(camera.zoom.x, 0.01)
	var zy: float = maxf(camera.zoom.y, 0.01)
	var half_vp := Vector2(viewport_size.x * 0.5 / zx, viewport_size.y * 0.5 / zy)
	var req_pos: Vector2 = camera.position - half_vp - Vector2(shake_margin, shake_margin)
	var req_end: Vector2 = camera.position + half_vp + Vector2(shake_margin, shake_margin)

	# Keep sprite centered very close to maze center (shift slightly toward camera Y for top HUD margin).
	sprite.position = Vector2(0.0, camera.position.y * 0.55)
	var need_half_w: float = maxf(absf(req_pos.x - sprite.position.x), absf(req_end.x - sprite.position.x))
	var need_half_h: float = maxf(absf(req_pos.y - sprite.position.y), absf(req_end.y - sprite.position.y))
	var cover_s: float = maxf((need_half_w * 2.0) / tex_sz.x, (need_half_h * 2.0) / tex_sz.y)
	var final_s: float = maxf(maxf(sprite.scale.x, sprite.scale.y), cover_s)
	sprite.scale = Vector2(final_s, final_s)


## Draws ultra-subtle transparent cell reference lines over the illustrated courtyard (alpha <= 0.14).
static func build_subtle_grid(
	parent: Node2D,
	origin: Vector2,
	cols: int,
	rows: int,
	cell_size: float,
	def: Dictionary,
	line_alpha: float = 0.10
) -> Node2D:
	var grid := ThemeGridCanvas.new()
	grid.name = "ThemeGridLines"
	grid.z_index = -3
	grid.origin = origin
	grid.cols = cols
	grid.rows = rows
	grid.cell_size = cell_size
	var base_col: Color = def.get("grid_color", Color("#475569")) as Color
	grid.line_color = Color(base_col.r, base_col.g, base_col.b, clampf(line_alpha, 0.0, 0.14))
	parent.add_child(grid)
	return grid


## Adds cel-shaded themed wall visuals inside a StaticBody2D without altering CollisionShape2D.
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


## Adds a distinctive themed pillar and subtle perimeter finial at a wall intersection vertex.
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


## Creates a gentle, low-alpha atmospheric CPUParticles2D weather layer across the arena.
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
	particles.emission_rect_extents = outer_rect.size * 0.5 + Vector2(260.0, 140.0)
	particles.local_coords = true
	particles.preprocess = 2.0

	var grad := Gradient.new()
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
			particles.scale_amount_max = 3.4
			grad.add_point(0.0, Color(1.0, 0.85, 0.35, 0.0))
			grad.add_point(0.25, Color(1.0, 0.78, 0.25, 0.44))
			grad.add_point(0.75, Color(0.98, 0.45, 0.22, 0.32))
			grad.add_point(1.0, Color(1.0, 0.75, 0.25, 0.0))
		&"christmas":
			particles.amount = 44
			particles.lifetime = 4.6
			particles.direction = Vector2(0.14, 1.0)
			particles.spread = 22.0
			particles.gravity = Vector2(3.0, 10.0)
			particles.initial_velocity_min = 18.0
			particles.initial_velocity_max = 38.0
			particles.scale_amount_min = 2.0
			particles.scale_amount_max = 4.2
			grad.add_point(0.0, Color(0.94, 0.98, 1.0, 0.0))
			grad.add_point(0.2, Color(0.96, 0.99, 1.0, 0.52))
			grad.add_point(0.85, Color(0.84, 0.94, 1.0, 0.40))
			grad.add_point(1.0, Color(0.84, 0.94, 1.0, 0.0))
		&"dragon_boat":
			particles.amount = 22
			particles.lifetime = 4.2
			particles.direction = Vector2(1.0, 0.35)
			particles.spread = 26.0
			particles.gravity = Vector2(8.0, 6.0)
			particles.initial_velocity_min = 20.0
			particles.initial_velocity_max = 40.0
			particles.angular_velocity_min = -45.0
			particles.angular_velocity_max = 45.0
			particles.scale_amount_min = 2.2
			particles.scale_amount_max = 3.8
			grad.add_point(0.0, Color(0.22, 0.78, 0.52, 0.0))
			grad.add_point(0.22, Color(0.25, 0.80, 0.55, 0.42))
			grad.add_point(0.82, Color(0.18, 0.68, 0.46, 0.30))
			grad.add_point(1.0, Color(0.18, 0.68, 0.46, 0.0))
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
			particles.scale_amount_max = 3.6
			grad.add_point(0.0, Color(0.98, 0.68, 0.80, 0.0))
			grad.add_point(0.22, Color(0.98, 0.66, 0.78, 0.46))
			grad.add_point(0.82, Color(0.94, 0.74, 0.82, 0.30))
			grad.add_point(1.0, Color(0.94, 0.74, 0.82, 0.0))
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
			grad.add_point(0.0, Color(0.90, 0.95, 1.0, 0.0))
			grad.add_point(0.25, Color(0.92, 0.96, 1.0, 0.44))
			grad.add_point(0.80, Color(0.80, 0.90, 0.98, 0.28))
			grad.add_point(1.0, Color(0.80, 0.90, 0.98, 0.0))

	particles.color_ramp = grad
	particles.emitting = true
	parent.add_child(particles)
	return particles


# ==============================================================================
# Lightweight Single-Canvas _draw Helper Nodes
# ==============================================================================

class ThemeGridCanvas extends Node2D:
	var origin: Vector2 = Vector2.ZERO
	var cols: int = 10
	var rows: int = 7
	var cell_size: float = 96.0
	var line_color: Color = Color(0.28, 0.33, 0.41, 0.10)

	func _draw() -> void:
		var w: float = float(cols) * cell_size
		var h: float = float(rows) * cell_size
		for x: int in range(1, cols):
			var lx: float = origin.x + float(x) * cell_size
			draw_line(Vector2(lx, origin.y), Vector2(lx, origin.y + h), line_color, 1.0)
		for y: int in range(1, rows):
			var ly: float = origin.y + float(y) * cell_size
			draw_line(Vector2(origin.x, ly), Vector2(origin.x + w, ly), line_color, 1.0)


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
		var wall_dark: Color = def.get("wall_dark", wall_col.darkened(0.45)) as Color
		var wall_hi: Color = def.get("wall_highlight", wall_col.lightened(0.25)) as Color
		var trim_col: Color = def.get("wall_trim", Color("#F5C852")) as Color

		# Bold cel-shaded dark outline matching the arcade cartoon PNG style
		draw_rect(full_r, wall_dark, true)
		draw_rect(full_r.grow(-1.6), wall_col, true)

		match theme_id:
			&"new_year":
				if is_horizontal:
					draw_rect(Rect2(-hx + 2.0, -hy + 1.6, phys_size.x - 4.0, 2.4), wall_hi, true)
					draw_line(Vector2(-hx + 4.0, 0.0), Vector2(hx - 4.0, 0.0), trim_col, 2.0)
					var sx: float = -hx + 24.0
					while sx < hx - 12.0:
						draw_circle(Vector2(sx, 0.0), 1.8, trim_col)
						sx += 48.0
				else:
					draw_rect(Rect2(-hx + 1.6, -hy + 2.0, 2.4, phys_size.y - 4.0), wall_hi, true)
					draw_line(Vector2(0.0, -hy + 4.0), Vector2(0.0, hy - 4.0), trim_col, 2.0)
					var sy: float = -hy + 24.0
					while sy < hy - 12.0:
						draw_circle(Vector2(0.0, sy), 1.8, trim_col)
						sy += 48.0
			&"christmas":
				if is_horizontal:
					var sx: float = -hx + 18.0
					while sx < hx - 10.0:
						draw_line(Vector2(sx - 3.0, hy - 2.0), Vector2(sx + 3.0, -hy + 4.0), trim_col, 2.2)
						sx += 36.0
					draw_rect(Rect2(-hx + 1.4, -hy + 1.2, phys_size.x - 2.8, 3.8), wall_hi, true)
					draw_line(Vector2(-hx + 1.6, -hy + 4.8), Vector2(hx - 1.6, -hy + 4.8), Color("#BFD8EE"), 1.0)
				else:
					var sy: float = -hy + 18.0
					while sy < hy - 10.0:
						draw_line(Vector2(-hx + 4.0, sy - 3.0), Vector2(hx - 2.0, sy + 3.0), trim_col, 2.2)
						sy += 36.0
					draw_rect(Rect2(-hx + 1.2, -hy + 1.4, 3.8, phys_size.y - 2.8), wall_hi, true)
			&"dragon_boat":
				if is_horizontal:
					draw_rect(Rect2(-hx + 2.0, -hy + 1.6, phys_size.x - 4.0, 2.8), wall_hi, true)
					var sx: float = -hx + 16.0
					while sx < hx - 8.0:
						draw_line(Vector2(sx, -hy + 1.4), Vector2(sx, hy - 1.4), wall_dark, 2.8)
						draw_line(Vector2(sx, -hy + 1.6), Vector2(sx, hy - 1.6), trim_col, 1.4)
						sx += 32.0
				else:
					draw_rect(Rect2(-hx + 1.6, -hy + 2.0, 2.8, phys_size.y - 4.0), wall_hi, true)
					var sy: float = -hy + 16.0
					while sy < hy - 8.0:
						draw_line(Vector2(-hx + 1.4, sy), Vector2(hx - 1.4, sy), wall_dark, 2.8)
						draw_line(Vector2(-hx + 1.6, sy), Vector2(hx - 1.6, sy), trim_col, 1.4)
						sy += 32.0
			&"west_lake":
				if is_horizontal:
					draw_rect(Rect2(-hx + 1.4, -hy + 1.4, phys_size.x - 2.8, 2.2), wall_hi, true)
					draw_rect(Rect2(-hx + 1.4, hy - 3.6, phys_size.x - 2.8, 2.2), wall_hi, true)
					var sx: float = -hx + 10.0
					while sx < hx - 6.0:
						draw_line(Vector2(sx, -hy + 3.4), Vector2(sx, hy - 3.4), trim_col, 1.1)
						sx += 12.0
				else:
					draw_rect(Rect2(-hx + 1.4, -hy + 1.4, 2.2, phys_size.y - 2.8), wall_hi, true)
					draw_rect(Rect2(hx - 3.6, -hy + 1.4, 2.2, phys_size.y - 2.8), wall_hi, true)
					var sy: float = -hy + 10.0
					while sy < hy - 6.0:
						draw_line(Vector2(-hx + 3.4, sy), Vector2(hx - 3.4, sy), trim_col, 1.1)
						sy += 12.0
			&"alpine":
				if is_horizontal:
					var sx: float = -hx + 12.0
					while sx < hx - 10.0:
						draw_line(Vector2(sx - 4.0, hy - 1.6), Vector2(sx + 4.0, -hy + 3.6), trim_col, 1.3)
						sx += 22.0
					draw_rect(Rect2(-hx + 1.4, -hy + 1.2, phys_size.x - 2.8, 3.6), wall_hi, true)
				else:
					var sy: float = -hy + 12.0
					while sy < hy - 10.0:
						draw_line(Vector2(-hx + 3.6, sy - 4.0), Vector2(hx - 1.6, sy + 4.0), trim_col, 1.3)
						sy += 22.0
					draw_rect(Rect2(-hx + 1.2, -hy + 1.4, 3.6, phys_size.y - 2.8), wall_hi, true)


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

		draw_rect(box.grow(1.0), wall_dark, true)
		draw_rect(box, corner_col, true)
		draw_rect(box.grow(-2.2), corner_acc, false, 1.4)

		match theme_id:
			&"new_year":
				draw_circle(Vector2.ZERO, 2.4, corner_acc)
				if is_outer_corner or (is_outer_edge and (vx + vy) % 2 == 0):
					draw_circle(Vector2.ZERO, 5.0, Color("#E11D2E"))
					draw_circle(Vector2(-1.0, -1.0), 2.2, Color("#FB923C"))
					draw_arc(Vector2.ZERO, 5.0, 0.0, TAU, 14, corner_acc, 1.2, true)
			&"christmas":
				draw_rect(Rect2(-half * 0.72, -half * 0.72, half * 1.44, half * 0.7), Color("#F4FAFF"), true)
				if is_outer_corner:
					draw_arc(Vector2.ZERO, 5.8, 0.0, TAU, 16, Color("#15803D"), 3.0, true)
					draw_circle(Vector2(-2.6, 4.2), 1.6, Color("#EF4444"))
					draw_circle(Vector2(2.6, 4.2), 1.6, Color("#EF4444"))
					draw_circle(Vector2(0.0, 5.2), 1.6, Color("#FACC15"))
				elif is_outer_edge and (vx + vy) % 2 == 0:
					var bulb_cols: Array[Color] = [Color("#EF4444"), Color("#FACC15"), Color("#38BDF8")]
					var bc: Color = bulb_cols[(vx + vy) % 3]
					draw_circle(Vector2.ZERO, 2.8, bc)
			&"dragon_boat":
				draw_line(Vector2(-half + 2.0, -half + 2.0), Vector2(half - 2.0, half - 2.0), corner_acc, 1.4)
				draw_line(Vector2(half - 2.0, -half + 2.0), Vector2(-half + 2.0, half - 2.0), corner_acc, 1.4)
				draw_circle(Vector2.ZERO, 2.2, corner_acc)
				if is_outer_corner:
					draw_circle(Vector2.ZERO, 5.2, Color("#B91C1C"))
					draw_arc(Vector2.ZERO, 5.2, 0.0, TAU, 14, corner_acc, 1.6, true)
			&"west_lake":
				draw_rect(Rect2(-3.2, -3.2, 6.4, 6.4), corner_acc, true)
				if is_outer_corner:
					draw_circle(Vector2.ZERO, 4.4, Color("#FEF08A"))
					draw_arc(Vector2.ZERO, 5.0, 0.0, TAU, 14, corner_acc, 1.2, true)
			&"alpine":
				draw_colored_polygon(PackedVector2Array([
					Vector2(0.0, -half + 1.0), Vector2(half - 1.0, 0.0),
					Vector2(0.0, half - 1.0), Vector2(-half + 1.0, 0.0),
				]), corner_acc)
				if is_outer_corner:
					draw_line(Vector2.ZERO, Vector2(0.0, -10.0), Color("#E2E8F0"), 1.6)
					draw_colored_polygon(PackedVector2Array([
						Vector2(0.0, -10.0), Vector2(7.5, -7.2), Vector2(0.0, -4.4)
					]), Color("#EF4444"))
