class_name MazeGenerator
extends Node2D
## Procedural maze builder (Randomized DFS + loop carving) with merged StaticBody2D walls and AStar2D graph.

@export_group("Dimensions")
@export var default_cols: int = 10
@export var default_rows: int = 7
@export var min_cols: int = 8
@export var max_cols: int = 12
@export var min_rows: int = 6
@export var max_rows: int = 8
@export var randomize_dimensions: bool = true
@export var cell_size: float = 96.0
@export var wall_thickness: float = 12.0

@export_group("Generation")
@export_range(0.0, 0.5, 0.01) var loop_carve_probability: float = 0.18
@export var min_spawn_grid_distance: int = 3

@export_group("Visuals")
@export var use_sprite_art: bool = true
@export var show_grid_lines: bool = true
@export var map_theme: StringName = &"classic"
@export var enable_ambient_particles: bool = true

@export_group("Polish")
@export var enable_wall_shadows: bool = true
@export var wall_shadow_offset: Vector2 = Vector2(4.0, 6.0)
@export var wall_shadow_color: Color = Color(0.04, 0.06, 0.10, 0.30)
@export var enable_board_frame: bool = true
@export var enable_floor_variation: bool = true
@export_range(0.0, 0.5, 0.02) var floor_variation_ratio: float = 0.16

var cols: int = 10
var rows: int = 7
var astar: AStar2D = AStar2D.new()
var h_walls: Array = []
var v_walls: Array = []

var _origin: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _merged_wall_count: int = 0
var _wall_shadows_root: Node2D = null

var _tex_floor: Texture2D = null
var _tex_wall_h: Texture2D = null
var _tex_wall_v: Texture2D = null
var _tex_wall_corner: Texture2D = null
var _theme_def: Dictionary = {}
var _theme_seed: int = 0


func _init() -> void:
	_rng.randomize()


## Generates a fresh connected maze, physics walls, visuals, and returns the AStar2D navigation graph.
func generate(p_cols: int = -1, p_rows: int = -1, p_seed: int = -1) -> AStar2D:
	_clear_children()
	if p_seed >= 0:
		_rng.seed = p_seed

	if p_cols > 0:
		cols = p_cols
	elif randomize_dimensions:
		cols = _rng.randi_range(min_cols, max_cols)
	else:
		cols = default_cols

	if p_rows > 0:
		rows = p_rows
	elif randomize_dimensions:
		rows = _rng.randi_range(min_rows, max_rows)
	else:
		rows = default_rows

	cols = maxi(2, cols)
	rows = maxi(2, rows)
	_origin = Vector2(-float(cols) * cell_size * 0.5, -float(rows) * cell_size * 0.5)

	_theme_def = MapThemeRenderer.get_theme_def(map_theme)
	map_theme = _theme_def.get("id", &"classic") as StringName

	_init_wall_arrays()
	_carve_dfs_spanning_tree()
	_carve_loops()
	_theme_seed = _rng.randi()
	_load_textures()
	_build_floor_visuals()
	_build_wall_nodes()
	_build_astar_graph()
	if enable_ambient_particles:
		MapThemeRenderer.build_ambient_particles(self, get_outer_bounds_rect(), map_theme, _theme_def)
	return astar


func get_theme_id() -> StringName:
	return map_theme


func get_theme_label() -> String:
	return str(_theme_def.get("label", "经典工坊"))


func get_theme_def() -> Dictionary:
	return _theme_def


func _clear_children() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_merged_wall_count = 0
	_wall_shadows_root = null


func _init_wall_arrays() -> void:
	h_walls.clear()
	for _y: int in range(rows + 1):
		var row: Array[bool] = []
		row.resize(cols)
		row.fill(true)
		h_walls.append(row)

	v_walls.clear()
	for _y: int in range(rows):
		var row: Array[bool] = []
		row.resize(cols + 1)
		row.fill(true)
		v_walls.append(row)


func _carve_dfs_spanning_tree() -> void:
	var visited: Array = []
	for _y: int in range(rows):
		var row: Array[bool] = []
		row.resize(cols)
		row.fill(false)
		visited.append(row)

	var start := Vector2i(_rng.randi_range(0, cols - 1), _rng.randi_range(0, rows - 1))
	var stack: Array[Vector2i] = [start]
	visited[start.y][start.x] = true

	var dirs: Array[Vector2i] = [
		Vector2i(0, -1),
		Vector2i(1, 0),
		Vector2i(0, 1),
		Vector2i(-1, 0),
	]

	while not stack.is_empty():
		var curr: Vector2i = stack.back()
		var unvisited: Array[Vector2i] = []
		for d: Vector2i in dirs:
			var nx: int = curr.x + d.x
			var ny: int = curr.y + d.y
			if nx >= 0 and nx < cols and ny >= 0 and ny < rows and not bool(visited[ny][nx]):
				unvisited.append(Vector2i(nx, ny))

		if unvisited.is_empty():
			stack.pop_back()
			continue

		var next: Vector2i = unvisited[_rng.randi_range(0, unvisited.size() - 1)]
		if next.x == curr.x + 1:
			v_walls[curr.y][curr.x + 1] = false
		elif next.x == curr.x - 1:
			v_walls[curr.y][curr.x] = false
		elif next.y == curr.y + 1:
			h_walls[curr.y + 1][curr.x] = false
		elif next.y == curr.y - 1:
			h_walls[curr.y][curr.x] = false

		visited[next.y][next.x] = true
		stack.append(next)


func _carve_loops() -> void:
	if loop_carve_probability <= 0.0:
		return

	for y: int in range(1, rows):
		for x: int in range(cols):
			if bool(h_walls[y][x]) and _rng.randf() < loop_carve_probability:
				h_walls[y][x] = false

	for y: int in range(rows):
		for x: int in range(1, cols):
			if bool(v_walls[y][x]) and _rng.randf() < loop_carve_probability:
				v_walls[y][x] = false


func _load_textures() -> void:
	if not use_sprite_art:
		_tex_floor = null
		_tex_wall_h = null
		_tex_wall_v = null
		_tex_wall_corner = null
		return
	_tex_floor = _try_load_texture(GameConfig.TEXTURE_FLOOR)
	_tex_wall_h = _try_load_texture(GameConfig.TEXTURE_WALL_H)
	_tex_wall_v = _try_load_texture(GameConfig.TEXTURE_WALL_V)
	_tex_wall_corner = _try_load_texture(GameConfig.TEXTURE_WALL_CORNER)


func _try_load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path) as Texture2D


func _build_floor_visuals() -> void:
	var width: float = float(cols) * cell_size
	var height: float = float(rows) * cell_size

	MapThemeRenderer.build_backdrop(self, get_outer_bounds_rect(), map_theme, _theme_def, _theme_seed)
	if enable_board_frame:
		_build_board_frame()

	var use_classic_sprites: bool = bool(_theme_def.get("use_classic_sprites", map_theme == &"classic"))
	if not use_classic_sprites:
		var floor_base := Polygon2D.new()
		floor_base.name = "FloorBase"
		floor_base.z_index = -3
		floor_base.color = _theme_def.get("floor_color", GameConfig.COLOR_FLOOR) as Color
		floor_base.polygon = _make_rect_polygon(Rect2(_origin, Vector2(width, height)))
		add_child(floor_base)
		MapThemeRenderer.build_floor_motifs(self, _origin, cols, rows, cell_size, map_theme, _theme_def, _theme_seed)
		return

	if use_sprite_art and _tex_floor != null:
		var floor_sprite := Sprite2D.new()
		floor_sprite.name = "FloorSprite"
		floor_sprite.texture = _tex_floor
		floor_sprite.centered = false
		floor_sprite.position = _origin
		floor_sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		floor_sprite.region_enabled = true
		floor_sprite.region_rect = Rect2(0.0, 0.0, width, height)
		floor_sprite.z_index = -3
		add_child(floor_sprite)
	else:
		var floor_poly := Polygon2D.new()
		floor_poly.name = "FloorWhitebox"
		floor_poly.z_index = -3
		floor_poly.color = GameConfig.COLOR_FLOOR
		floor_poly.polygon = _make_rect_polygon(Rect2(_origin, Vector2(width, height)))
		add_child(floor_poly)

		if show_grid_lines:
			var grid_root := Node2D.new()
			grid_root.name = "GridLines"
			grid_root.z_index = -2
			add_child(grid_root)
			for x: int in range(1, cols):
				var lx: float = _origin.x + float(x) * cell_size
				var v_line := Line2D.new()
				v_line.width = 1.0
				v_line.default_color = GameConfig.COLOR_GRID_LINE
				v_line.points = PackedVector2Array([Vector2(lx, _origin.y), Vector2(lx, _origin.y + height)])
				grid_root.add_child(v_line)
			for y: int in range(1, rows):
				var ly: float = _origin.y + float(y) * cell_size
				var h_line := Line2D.new()
				h_line.width = 1.0
				h_line.default_color = GameConfig.COLOR_GRID_LINE
				h_line.points = PackedVector2Array([Vector2(_origin.x, ly), Vector2(_origin.x + width, ly)])
				grid_root.add_child(h_line)

	if enable_floor_variation:
		_build_floor_variation()


func _build_board_frame() -> void:
	var outer: Rect2 = get_outer_bounds_rect()
	var frame := Node2D.new()
	frame.name = "BoardFrame"
	add_child(frame)

	var bezel_rect: Rect2 = outer.grow(6.0)
	for shadow_spec: Dictionary in [
		{"offset": Vector2(12.0, 18.0), "alpha": 0.16},
		{"offset": Vector2(6.0, 10.0), "alpha": 0.36},
	]:
		var s_poly := Polygon2D.new()
		s_poly.z_index = -5
		s_poly.color = Color(0.03, 0.04, 0.07, float(shadow_spec["alpha"]))
		var off: Vector2 = shadow_spec["offset"]
		s_poly.polygon = _make_rect_polygon(Rect2(bezel_rect.position + off, bezel_rect.size))
		frame.add_child(s_poly)

	var bezel := Polygon2D.new()
	bezel.z_index = -4
	bezel.color = _theme_def.get("bezel_color", Color("#151A22")) as Color
	bezel.polygon = _make_rect_polygon(bezel_rect)
	frame.add_child(bezel)

	var rim := Line2D.new()
	rim.z_index = -4
	rim.width = 2.0 if map_theme != &"classic" else 1.5
	rim.default_color = _theme_def.get("bezel_rim", Color("#4D596C")) as Color
	if map_theme == &"new_year" or map_theme == &"dragon_boat" or map_theme == &"west_lake":
		rim.closed = true
		rim.points = PackedVector2Array([
			bezel_rect.position + Vector2(1.0, 1.0),
			Vector2(bezel_rect.end.x - 1.0, bezel_rect.position.y + 1.0),
			bezel_rect.end - Vector2(1.0, 1.0),
			Vector2(bezel_rect.position.x + 1.0, bezel_rect.end.y - 1.0),
		])
	else:
		rim.points = PackedVector2Array([
			bezel_rect.position + Vector2(0.0, 1.0),
			Vector2(bezel_rect.end.x, bezel_rect.position.y + 1.0),
		])
	frame.add_child(rim)


func _build_floor_variation() -> void:
	var var_root := Node2D.new()
	var_root.name = "FloorVariation"
	var_root.z_index = -2
	add_child(var_root)

	for y: int in range(rows):
		for x: int in range(cols):
			if _rng.randf() >= floor_variation_ratio:
				continue
			var tile_rect := Rect2(
				_origin + Vector2(float(x) * cell_size, float(y) * cell_size),
				Vector2(cell_size, cell_size)
			)
			var overlay := Polygon2D.new()
			overlay.color = Color(0.06, 0.08, 0.12, 0.048) if _rng.randf() < 0.55 else Color(1.0, 1.0, 1.0, 0.052)
			overlay.polygon = _make_rect_polygon(tile_rect)
			var_root.add_child(overlay)


func _make_rect_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])


## Renders fading octagonal spawn pad highlights directly under MazeRoot.
func spawn_pad_markers(spawns: Array[Dictionary], colors: Array[Color], duration: float = 1.6) -> void:
	var pads_root := Node2D.new()
	pads_root.name = "SpawnPads"
	pads_root.z_index = -2
	add_child(pads_root)

	for i: int in range(spawns.size()):
		var world_pos: Vector2 = spawns[i]["position"]
		var col: Color = colors[i] if i < colors.size() else GameConfig.COLOR_BLUE

		var pad := Node2D.new()
		pad.position = world_pos
		pads_root.add_child(pad)

		var fill := Polygon2D.new()
		fill.color = Color(col.r, col.g, col.b, 0.18)
		var fill_pts := PackedVector2Array()
		var ring_pts := PackedVector2Array()
		for k: int in range(8):
			var ang: float = TAU * float(k) / 8.0 + PI / 8.0
			var dir := Vector2(cos(ang), sin(ang))
			fill_pts.append(dir * 26.0)
			ring_pts.append(dir * 28.0)
		fill.polygon = fill_pts
		pad.add_child(fill)

		var ring := Line2D.new()
		ring.closed = true
		ring.width = 2.0
		ring.default_color = Color(col.r, col.g, col.b, 0.55)
		ring.points = ring_pts
		pad.add_child(ring)

	pads_root.scale = Vector2.ONE
	var tw: Tween = pads_root.create_tween()
	tw.tween_property(pads_root, "modulate:a", 0.0, duration).set_delay(duration * 0.35)
	tw.tween_callback(pads_root.queue_free)


func _build_wall_nodes() -> void:
	if enable_wall_shadows:
		_wall_shadows_root = Node2D.new()
		_wall_shadows_root.name = "WallShadows"
		_wall_shadows_root.z_index = -1
		add_child(_wall_shadows_root)

	# Merge contiguous horizontal wall segments along each row edge
	for y: int in range(rows + 1):
		var x: int = 0
		while x < cols:
			if not bool(h_walls[y][x]):
				x += 1
				continue
			var x_start: int = x
			while x + 1 < cols and bool(h_walls[y][x + 1]):
				x += 1
			_create_merged_wall(true, x_start, x, y)
			x += 1

	# Merge contiguous vertical wall segments along each column edge
	for x: int in range(cols + 1):
		var y: int = 0
		while y < rows:
			if not bool(v_walls[y][x]):
				y += 1
				continue
			var y_start: int = y
			while y + 1 < rows and bool(v_walls[y + 1][x]):
				y += 1
			_create_merged_wall(false, y_start, y, x)
			y += 1

	# Place corner/junction/endcap pillars on walls
	var use_classic_sprites: bool = bool(_theme_def.get("use_classic_sprites", map_theme == &"classic"))
	if use_classic_sprites:
		if use_sprite_art and _tex_wall_corner != null:
			var corner_scale: float = wall_thickness / 24.0
			var corners_root := Node2D.new()
			corners_root.name = "WallCorners"
			corners_root.z_index = 4
			add_child(corners_root)

			for vy: int in range(rows + 1):
				for vx: int in range(cols + 1):
					var has_left: bool = vx > 0 and bool(h_walls[vy][vx - 1])
					var has_right: bool = vx < cols and bool(h_walls[vy][vx])
					var has_up: bool = vy > 0 and bool(v_walls[vy - 1][vx])
					var has_down: bool = vy < rows and bool(v_walls[vy][vx])
					if not (has_left or has_right or has_up or has_down):
						continue
					if (has_left and has_right and not has_up and not has_down) or (has_up and has_down and not has_left and not has_right):
						continue

					var corner_sprite := Sprite2D.new()
					corner_sprite.texture = _tex_wall_corner
					corner_sprite.position = _origin + Vector2(float(vx) * cell_size, float(vy) * cell_size)
					corner_sprite.scale = Vector2(corner_scale, corner_scale)
					corners_root.add_child(corner_sprite)
	else:
		var corners_root := Node2D.new()
		corners_root.name = "WallCorners"
		corners_root.z_index = 4
		add_child(corners_root)

		for vy: int in range(rows + 1):
			for vx: int in range(cols + 1):
				var has_left: bool = vx > 0 and bool(h_walls[vy][vx - 1])
				var has_right: bool = vx < cols and bool(h_walls[vy][vx])
				var has_up: bool = vy > 0 and bool(v_walls[vy - 1][vx])
				var has_down: bool = vy < rows and bool(v_walls[vy][vx])
				if not (has_left or has_right or has_up or has_down):
					continue
				var is_outer_corner: bool = (vx == 0 or vx == cols) and (vy == 0 or vy == rows)
				var is_outer_edge: bool = (vx == 0 or vx == cols or vy == 0 or vy == rows) and not is_outer_corner
				var is_straight: bool = (has_left and has_right and not has_up and not has_down) or (has_up and has_down and not has_left and not has_right)
				var want_edge_ornament: bool = is_outer_edge and (map_theme == &"new_year" or map_theme == &"christmas") and ((vx + vy) % 2 == 0)
				if is_straight and not want_edge_ornament:
					continue

				var pos: Vector2 = _origin + Vector2(float(vx) * cell_size, float(vy) * cell_size)
				MapThemeRenderer.build_corner_pillar(
					corners_root,
					pos,
					wall_thickness,
					is_outer_corner,
					is_outer_edge,
					vx,
					vy,
					map_theme,
					_theme_def
				)


func _create_merged_wall(is_horizontal: bool, seg_start: int, seg_end: int, fixed_index: int) -> void:
	var seg_count: int = seg_end - seg_start + 1
	var span_len: float = float(seg_count) * cell_size
	var center_pos: Vector2
	var phys_size: Vector2

	if is_horizontal:
		center_pos = _origin + Vector2((float(seg_start) + float(seg_count) * 0.5) * cell_size, float(fixed_index) * cell_size)
		phys_size = Vector2(span_len + wall_thickness, wall_thickness)
	else:
		center_pos = _origin + Vector2(float(fixed_index) * cell_size, (float(seg_start) + float(seg_count) * 0.5) * cell_size)
		phys_size = Vector2(wall_thickness, span_len + wall_thickness)

	var body := StaticBody2D.new()
	body.name = "%sWall_%d_%d" % ["H" if is_horizontal else "V", fixed_index, seg_start]
	body.position = center_pos
	body.collision_layer = GameConfig.LAYER_WALLS
	body.collision_mask = 0
	body.add_to_group(GameConfig.GROUP_WALLS)

	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = phys_size
	collider.shape = shape
	body.add_child(collider)

	var use_classic_sprites: bool = bool(_theme_def.get("use_classic_sprites", map_theme == &"classic"))
	if not use_classic_sprites:
		MapThemeRenderer.build_themed_wall_visuals(body, is_horizontal, span_len, phys_size, map_theme, _theme_def)
	elif is_horizontal and use_sprite_art and _tex_wall_h != null:
		var wall_sprite := Sprite2D.new()
		wall_sprite.texture = _tex_wall_h
		wall_sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		wall_sprite.region_enabled = true
		wall_sprite.region_rect = Rect2(0.0, 0.0, span_len, 24.0)
		wall_sprite.scale = Vector2(1.0, wall_thickness / 24.0)
		wall_sprite.z_index = 3
		body.add_child(wall_sprite)
	elif (not is_horizontal) and use_sprite_art and _tex_wall_v != null:
		var wall_sprite := Sprite2D.new()
		wall_sprite.texture = _tex_wall_v
		wall_sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		wall_sprite.region_enabled = true
		wall_sprite.region_rect = Rect2(0.0, 0.0, 24.0, span_len)
		wall_sprite.scale = Vector2(wall_thickness / 24.0, 1.0)
		wall_sprite.z_index = 3
		body.add_child(wall_sprite)
	else:
		var hx: float = phys_size.x * 0.5
		var hy: float = phys_size.y * 0.5
		var poly := Polygon2D.new()
		poly.color = GameConfig.COLOR_WALL
		poly.z_index = 3
		poly.polygon = PackedVector2Array([
			Vector2(-hx, -hy),
			Vector2(hx, -hy),
			Vector2(hx, hy),
			Vector2(-hx, hy),
		])
		body.add_child(poly)

	if is_instance_valid(_wall_shadows_root):
		var shx: float = phys_size.x * 0.5
		var shy: float = phys_size.y * 0.5
		var shadow := Polygon2D.new()
		shadow.position = center_pos + wall_shadow_offset
		shadow.color = _theme_def.get("shadow_color", wall_shadow_color) as Color
		shadow.polygon = PackedVector2Array([
			Vector2(-shx, -shy),
			Vector2(shx, -shy),
			Vector2(shx, shy),
			Vector2(-shx, shy),
		])
		_wall_shadows_root.add_child(shadow)

	add_child(body)
	_merged_wall_count += 1


func _build_astar_graph() -> void:
	astar = AStar2D.new()
	for y: int in range(rows):
		for x: int in range(cols):
			var cell := Vector2i(x, y)
			astar.add_point(cell_to_id(cell), cell_to_world(cell))

	for y: int in range(rows):
		for x: int in range(cols):
			var id_a: int = y * cols + x
			if x + 1 < cols and not bool(v_walls[y][x + 1]):
				astar.connect_points(id_a, y * cols + (x + 1))
			if y + 1 < rows and not bool(h_walls[y + 1][x]):
				astar.connect_points(id_a, (y + 1) * cols + x)


func cell_to_id(cell: Vector2i) -> int:
	return cell.y * cols + cell.x


func id_to_cell(id: int) -> Vector2i:
	return Vector2i(id % cols, int(id / cols))


func cell_to_world(cell: Vector2i) -> Vector2:
	return _origin + Vector2((float(cell.x) + 0.5) * cell_size, (float(cell.y) + 0.5) * cell_size)


func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local: Vector2 = world_pos - _origin
	var cx: int = clampi(int(floor(local.x / cell_size)), 0, cols - 1)
	var cy: int = clampi(int(floor(local.y / cell_size)), 0, rows - 1)
	return Vector2i(cx, cy)


func get_maze_rect() -> Rect2:
	return Rect2(_origin, Vector2(float(cols) * cell_size, float(rows) * cell_size))


func get_outer_bounds_rect() -> Rect2:
	var half_t: float = wall_thickness * 0.5
	return Rect2(
		_origin - Vector2(half_t, half_t),
		Vector2(float(cols) * cell_size + wall_thickness, float(rows) * cell_size + wall_thickness)
	)


func get_open_neighbors(cell: Vector2i) -> Array[Vector2i]:
	var neighbors: Array[Vector2i] = []
	if cell.y > 0 and not bool(h_walls[cell.y][cell.x]):
		neighbors.append(Vector2i(cell.x, cell.y - 1))
	if cell.x + 1 < cols and not bool(v_walls[cell.y][cell.x + 1]):
		neighbors.append(Vector2i(cell.x + 1, cell.y))
	if cell.y + 1 < rows and not bool(h_walls[cell.y + 1][cell.x]):
		neighbors.append(Vector2i(cell.x, cell.y + 1))
	if cell.x > 0 and not bool(v_walls[cell.y][cell.x]):
		neighbors.append(Vector2i(cell.x - 1, cell.y))
	return neighbors


func get_nav_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	var from_id: int = cell_to_id(world_to_cell(from_world))
	var to_id: int = cell_to_id(world_to_cell(to_world))
	if not astar.has_point(from_id) or not astar.has_point(to_id):
		return PackedVector2Array()
	return astar.get_point_path(from_id, to_id)


func get_wall_signature() -> String:
	var parts: PackedStringArray = []
	parts.append("%dx%d:" % [cols, rows])
	for y: int in range(rows + 1):
		for x: int in range(cols):
			parts.append("1" if bool(h_walls[y][x]) else "0")
	parts.append("|")
	for y: int in range(rows):
		for x: int in range(cols + 1):
			parts.append("1" if bool(v_walls[y][x]) else "0")
	return "".join(parts)


func get_merged_wall_count() -> int:
	return _merged_wall_count


func get_open_edge_count() -> int:
	var open_count: int = 0
	for y: int in range(1, rows):
		for x: int in range(cols):
			if not bool(h_walls[y][x]):
				open_count += 1
	for y: int in range(rows):
		for x: int in range(1, cols):
			if not bool(v_walls[y][x]):
				open_count += 1
	return open_count


## Fits Camera2D zoom and offset so the full maze fits comfortably beneath the top HUD bar.
func fit_camera(
	camera: Camera2D,
	viewport_size: Vector2 = Vector2(1280.0, 720.0),
	top_hud_margin: float = 68.0,
	padding: float = 20.0
) -> void:
	if camera == null:
		return
	var total := Vector2(float(cols) * cell_size + wall_thickness, float(rows) * cell_size + wall_thickness)
	var avail := Vector2(
		maxf(100.0, viewport_size.x - padding * 2.0),
		maxf(100.0, viewport_size.y - top_hud_margin - padding * 1.5)
	)
	var z: float = minf(minf(avail.x / total.x, avail.y / total.y), 1.05)
	camera.zoom = Vector2(z, z)
	camera.position = Vector2(0.0, -top_hud_margin * 0.5 / z)


## Selects well-separated spawn cells with minimum Manhattan distance and open-corridor facing.
func pick_spawn_points(count: int = 4, min_dist: int = -1) -> Array[Dictionary]:
	var target_dist: int = min_dist if min_dist >= 0 else min_spawn_grid_distance
	var all_cells: Array[Vector2i] = []
	for y: int in range(rows):
		for x: int in range(cols):
			all_cells.append(Vector2i(x, y))

	var best_cells: Array[Vector2i] = []
	var best_score: int = -1

	for threshold: int in range(target_dist, 0, -1):
		for _attempt: int in range(40):
			var shuffled: Array[Vector2i] = all_cells.duplicate()
			_shuffle_cells(shuffled)
			var chosen: Array[Vector2i] = []
			for candidate: Vector2i in shuffled:
				var ok: bool = true
				for existing: Vector2i in chosen:
					var manhattan: int = absi(candidate.x - existing.x) + absi(candidate.y - existing.y)
					if manhattan < threshold:
						ok = false
						break
				if ok:
					chosen.append(candidate)
					if chosen.size() == count:
						break
			if chosen.size() == count:
				var min_path_steps: int = _compute_min_pair_path_steps(chosen)
				if min_path_steps > best_score:
					best_score = min_path_steps
					best_cells = chosen
		if best_cells.size() == count:
			break

	if best_cells.size() < count:
		var fallback: Array[Vector2i] = all_cells.duplicate()
		_shuffle_cells(fallback)
		best_cells = fallback.slice(0, mini(count, fallback.size()))

	var spawns: Array[Dictionary] = []
	for cell: Vector2i in best_cells:
		var world_pos: Vector2 = cell_to_world(cell)
		var rot: float = 0.0
		var open_neighbors: Array[Vector2i] = get_open_neighbors(cell)
		if not open_neighbors.is_empty():
			var face_cell: Vector2i = open_neighbors[_rng.randi_range(0, open_neighbors.size() - 1)]
			rot = (cell_to_world(face_cell) - world_pos).angle()
		else:
			rot = _rng.randf_range(-PI, PI)
		spawns.append({
			"cell": cell,
			"position": world_pos,
			"rotation": rot,
		})
	return spawns


func _shuffle_cells(cells: Array[Vector2i]) -> void:
	for i: int in range(cells.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp


func _compute_min_pair_path_steps(cells: Array[Vector2i]) -> int:
	var min_steps: int = 999999
	for i: int in range(cells.size()):
		for j: int in range(i + 1, cells.size()):
			var p: PackedVector2Array = astar.get_point_path(cell_to_id(cells[i]), cell_to_id(cells[j]))
			if p.size() < min_steps:
				min_steps = p.size()
	return min_steps
