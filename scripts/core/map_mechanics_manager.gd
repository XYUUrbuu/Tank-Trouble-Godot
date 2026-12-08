class_name MapMechanicsManager
extends Node2D
## Manages theme-specific light terrain mechanics and mid-air missile interception each round:
## - classic: pure hardcore arena (no extra interference)
## - christmas: ice micro-drift inertia on all tanks
## - west_lake: linked pair of lotus teleport pools for tanks & bullets (0.6s cooldown)
## - new_year: 2-3 destructible firecracker/lantern barrels in maze corners (AoE blast)
## - dragon_boat: horizontal middle-row river current boost strip (+45% tank speed)
## - alpine: periodic 2.5s mountain wind gusts every 6.0s deflecting flying bullets

signal barrel_exploded(world_pos: Vector2, blast_radius: float, killer_id: int)
signal entity_teleported(from_pos: Vector2, to_pos: Vector2, is_tank: bool)
signal wind_state_changed(active: bool, wind_dir: Vector2)
signal missile_intercepted(world_pos: Vector2)

@export_group("West Lake Portals")
@export var portal_cooldown: float = 0.6
@export var portal_tank_radius: float = 23.0
@export var portal_bullet_radius: float = 19.0

@export_group("New Year Barrels")
@export var barrel_hit_radius: float = 20.0
@export var barrel_blast_radius: float = 115.0

@export_group("Dragon Boat Current")
@export var boost_speed_multiplier: float = 1.45
@export var boost_height_ratio: float = 0.68

@export_group("Alpine Wind")
@export var wind_interval: float = 6.0
@export var wind_duration: float = 2.5
@export var wind_bullet_accel: float = 98.0

@export_group("Missile Interception")
@export var missile_intercept_radius: float = 15.0
@export var missile_intercept_min_age: float = 0.15

var active_theme: StringName = &"classic"

var _maze: MazeGenerator = null
var _tanks_container: Node2D = null
var _bullets_container: Node2D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# West Lake: [{"cell": Vector2i, "pos": Vector2, "node": Node2D}]
var _portals: Array[Dictionary] = []
var _portal_cooldowns: Dictionary = {}

# New Year: [{"cell": Vector2i, "pos": Vector2, "node": Node2D, "exploded": bool}]
var _barrels: Array[Dictionary] = []

# Dragon Boat
var _boost_rect: Rect2 = Rect2()
var _has_boost_zone: bool = false

# Alpine Wind
var _wind_active: bool = false
var _wind_timer: float = 0.0
var _wind_dir: Vector2 = Vector2.RIGHT
var _wind_streaks_node: WindStreaksVisual = null
var _ambient_particles: CPUParticles2D = null
var _calm_particle_dir: Vector2 = Vector2(1.0, 0.22)
var _calm_particle_gravity: Vector2 = Vector2(14.0, 6.0)
var _calm_particle_vmin: float = 32.0
var _calm_particle_vmax: float = 62.0
var _calm_particle_speed_scale: float = 1.0


func _ready() -> void:
	_rng.randomize()


## Returns a short player-facing mechanic summary banner string (empty for classic).
static func get_mechanic_summary(theme_id: StringName) -> String:
	match theme_id:
		&"christmas":
			return "❄ 圣诞冰面 · 急停与转弯带轻微漂移惯性"
		&"west_lake":
			return "🪷 荷花传送池 · 坦克与炮弹可穿梭双池"
		&"new_year":
			return "🧨 新春灯笼桶 · 击爆拐角爆竹桶可炸毁周边坦克"
		&"dragon_boat":
			return "🐉 江流加速带 · 驶入中段水道移速 +45%"
		&"alpine":
			return "🌬 高山阵风 · 每 6 秒一阵山风偏转飞行弹道"
		_:
			return ""


## Initializes terrain features for a new round and binds live arena containers.
func setup_round(
	theme_id: StringName,
	maze: MazeGenerator,
	tanks_container: Node2D,
	bullets_container: Node2D,
	spawn_cells: Array[Vector2i] = []
) -> void:
	clear_all()
	active_theme = theme_id
	_maze = maze
	_tanks_container = tanks_container
	_bullets_container = bullets_container

	# Ensure default movement state for all freshly spawned tanks
	_apply_ice_drift_to_tanks(theme_id == &"christmas")
	_reset_tank_speed_multipliers()

	if not is_instance_valid(_maze):
		return

	match theme_id:
		&"christmas":
			_spawn_christmas_frost_overlay()
		&"west_lake":
			_spawn_west_lake_portals(spawn_cells)
		&"new_year":
			_spawn_new_year_barrels(spawn_cells)
		&"dragon_boat":
			_spawn_dragon_boat_boost()
		&"alpine":
			_setup_alpine_wind()
		_:
			pass


## Clears all active terrain nodes, timers, and cached references.
func clear_all() -> void:
	_restore_ambient_particles()
	if _wind_active:
		_wind_active = false
		wind_state_changed.emit(false, Vector2.ZERO)

	_portals.clear()
	_portal_cooldowns.clear()
	_barrels.clear()
	_boost_rect = Rect2()
	_has_boost_zone = false
	_wind_timer = 0.0
	_wind_dir = Vector2.RIGHT
	_wind_streaks_node = null
	_ambient_particles = null
	active_theme = &"classic"

	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


func _physics_process(delta: float) -> void:
	_check_missile_interceptions()

	if not is_instance_valid(_maze):
		return

	match active_theme:
		&"west_lake":
			_update_portals(delta)
		&"new_year":
			_update_barrels()
		&"dragon_boat":
			_update_boost_zone()
		&"alpine":
			_update_alpine_wind(delta)
		_:
			pass


# ==============================================================================
# Public Query & Testing Helpers
# ==============================================================================

func get_portal_positions() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for entry: Dictionary in _portals:
		pts.append(entry["pos"] as Vector2)
	return pts


func get_active_barrel_count() -> int:
	var n: int = 0
	for entry: Dictionary in _barrels:
		if not bool(entry["exploded"]):
			n += 1
	return n


func get_barrel_positions() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for entry: Dictionary in _barrels:
		if not bool(entry["exploded"]):
			pts.append(entry["pos"] as Vector2)
	return pts


func get_boost_rect() -> Rect2:
	return _boost_rect if _has_boost_zone else Rect2()


func is_wind_active() -> bool:
	return _wind_active


func get_wind_direction() -> Vector2:
	return _wind_dir if _wind_active else Vector2.ZERO


## Immediately starts an Alpine wind gust (used for deterministic verification).
func trigger_wind_gust_now(dir_x: float = 1.0) -> void:
	if active_theme != &"alpine":
		return
	var sign_x: float = -1.0 if dir_x < 0.0 else 1.0
	_wind_dir = Vector2(sign_x, 0.0)
	_set_wind_active(true)
	_wind_timer = wind_duration


## Checks whether a bouncing laser beam intersects any active New Year barrel or flying missile.
func check_laser_barrel_hits(beam_points: PackedVector2Array, killer_id: int) -> int:
	var hits: int = 0
	if beam_points.size() < 2:
		return hits

	if active_theme == &"new_year":
		var hit_r: float = barrel_hit_radius + 3.0
		var hit_r_sq: float = hit_r * hit_r
		for idx: int in range(_barrels.size()):
			if bool(_barrels[idx]["exploded"]):
				continue
			var b_pos: Vector2 = _barrels[idx]["pos"] as Vector2
			if _polyline_hits_circle(beam_points, b_pos, hit_r_sq):
				_detonate_barrel(idx, killer_id)
				hits += 1

	# Also allow zapping incoming homing missiles mid-air with a laser beam
	if is_instance_valid(_bullets_container):
		var m_r_sq: float = (missile_intercept_radius + 4.0) * (missile_intercept_radius + 4.0)
		for child: Node in _bullets_container.get_children():
			if not (child is Bullet):
				continue
			var b: Bullet = child as Bullet
			if not is_instance_valid(b) or b.is_queued_for_deletion():
				continue
			if b.projectile_kind != &"missile" or b.get_age() < missile_intercept_min_age:
				continue
			if _polyline_hits_circle(beam_points, b.global_position, m_r_sq):
				var m_pos: Vector2 = b.global_position
				b.detonate_early()
				missile_intercepted.emit(m_pos)
	return hits


# ==============================================================================
# Christmas: Ice Micro-Drift
# ==============================================================================

func _apply_ice_drift_to_tanks(enabled: bool) -> void:
	if not is_instance_valid(_tanks_container):
		return
	for child: Node in _tanks_container.get_children():
		if child is Tank:
			(child as Tank).set_ice_drift(enabled)


func _reset_tank_speed_multipliers() -> void:
	if not is_instance_valid(_tanks_container):
		return
	for child: Node in _tanks_container.get_children():
		if child is Tank:
			(child as Tank).speed_multiplier = 1.0


func _spawn_christmas_frost_overlay() -> void:
	var frost := IceFrostOverlay.new()
	frost.name = "ChristmasIceFrost"
	frost.z_index = -2
	frost.maze_rect = _maze.get_maze_rect()
	add_child(frost)


# ==============================================================================
# West Lake: Linked Lotus Teleport Pools
# ==============================================================================

func _spawn_west_lake_portals(spawn_cells: Array[Vector2i]) -> void:
	var candidates: Array[Vector2i] = []
	for y: int in range(_maze.rows):
		for x: int in range(_maze.cols):
			var c := Vector2i(x, y)
			if not _has_cell(spawn_cells, c):
				candidates.append(c)
	if candidates.size() < 2:
		return

	_shuffle_vec2i(candidates)
	var cell_a: Vector2i = candidates[0]
	var cell_b: Vector2i = candidates[1]
	var min_manhattan: int = maxi(3, int((_maze.cols + _maze.rows) / 3))
	var found: bool = false

	for threshold: int in range(min_manhattan, 1, -1):
		for i: int in range(candidates.size()):
			var ca: Vector2i = candidates[i]
			for j: int in range(i + 1, candidates.size()):
				var cb: Vector2i = candidates[j]
				var dist: int = absi(ca.x - cb.x) + absi(ca.y - cb.y)
				if dist >= threshold:
					cell_a = ca
					cell_b = cb
					found = true
					break
			if found:
				break
		if found:
			break

	var pos_a: Vector2 = _maze.cell_to_world(cell_a)
	var pos_b: Vector2 = _maze.cell_to_world(cell_b)

	var link_vis := PortalLinkVisual.new()
	link_vis.name = "LotusPortalLink"
	link_vis.z_index = -2
	link_vis.pos_a = pos_a
	link_vis.pos_b = pos_b
	add_child(link_vis)

	var pair_cells: Array[Vector2i] = [cell_a, cell_b]
	var pair_colors: Array[Color] = [Color("#2DD4BF"), Color("#38BDF8")]
	for i: int in range(2):
		var c: Vector2i = pair_cells[i]
		var wp: Vector2 = _maze.cell_to_world(c)
		var vis := LotusPortalVisual.new()
		vis.name = "LotusPortal_%d" % i
		vis.position = wp
		vis.z_index = -1
		vis.ring_color = pair_colors[i]
		vis.phase_offset = float(i) * PI
		add_child(vis)
		_portals.append({
			"cell": c,
			"pos": wp,
			"node": vis,
		})


func _update_portals(delta: float) -> void:
	if _portals.size() < 2:
		return

	var expired_ids: Array[int] = []
	for key: Variant in _portal_cooldowns.keys():
		var eid: int = int(key)
		var rem: float = float(_portal_cooldowns[eid]) - delta
		if rem <= 0.0:
			expired_ids.append(eid)
		else:
			_portal_cooldowns[eid] = rem
	for eid: int in expired_ids:
		_portal_cooldowns.erase(eid)

	var pos_a: Vector2 = _portals[0]["pos"] as Vector2
	var pos_b: Vector2 = _portals[1]["pos"] as Vector2
	var tank_r_sq: float = portal_tank_radius * portal_tank_radius
	var bullet_r_sq: float = portal_bullet_radius * portal_bullet_radius

	if is_instance_valid(_tanks_container):
		for child: Node in _tanks_container.get_children():
			if not (child is Tank):
				continue
			var tank: Tank = child as Tank
			if not is_instance_valid(tank) or not tank.is_alive or tank.is_queued_for_deletion():
				continue
			var tid_key: int = tank.get_instance_id()
			if _portal_cooldowns.has(tid_key):
				continue
			var src_pos: Vector2 = Vector2.ZERO
			var dst_pos: Vector2 = Vector2.ZERO
			var hit: bool = false
			if tank.global_position.distance_squared_to(pos_a) <= tank_r_sq:
				src_pos = pos_a
				dst_pos = pos_b
				hit = true
			elif tank.global_position.distance_squared_to(pos_b) <= tank_r_sq:
				src_pos = pos_b
				dst_pos = pos_a
				hit = true
			if hit:
				tank.global_position = dst_pos
				tank.reset_track_origin()
				_portal_cooldowns[tid_key] = portal_cooldown
				_pulse_portal_pair()
				entity_teleported.emit(src_pos, dst_pos, true)

	if is_instance_valid(_bullets_container):
		for child: Node in _bullets_container.get_children():
			if not (child is Bullet):
				continue
			var bullet: Bullet = child as Bullet
			if not is_instance_valid(bullet) or bullet.is_queued_for_deletion():
				continue
			var bid_key: int = bullet.get_instance_id()
			if _portal_cooldowns.has(bid_key):
				continue
			var src_b: Vector2 = Vector2.ZERO
			var dst_b: Vector2 = Vector2.ZERO
			var hit_b: bool = false
			if bullet.global_position.distance_squared_to(pos_a) <= bullet_r_sq:
				src_b = pos_a
				dst_b = pos_b
				hit_b = true
			elif bullet.global_position.distance_squared_to(pos_b) <= bullet_r_sq:
				src_b = pos_b
				dst_b = pos_a
				hit_b = true
			if hit_b:
				var exit_pos: Vector2 = dst_b
				if bullet.velocity.length_squared() > 0.01:
					var nudged: Vector2 = dst_b + bullet.velocity.normalized() * 10.0
					if _has_wall_los(dst_b, nudged):
						exit_pos = nudged
				bullet.global_position = exit_pos
				bullet.reset_trail_after_teleport()
				_portal_cooldowns[bid_key] = portal_cooldown
				_pulse_portal_pair()
				entity_teleported.emit(src_b, exit_pos, false)


func _pulse_portal_pair() -> void:
	for entry: Dictionary in _portals:
		var vis: Variant = entry["node"]
		if vis is LotusPortalVisual and is_instance_valid(vis):
			(vis as LotusPortalVisual).trigger_warp_pulse()


# ==============================================================================
# New Year: Destructible Firecracker / Red Lantern Barrels
# ==============================================================================

func _spawn_new_year_barrels(spawn_cells: Array[Vector2i]) -> void:
	var target_count: int = 2 if (_maze.cols * _maze.rows <= 54) else 3
	var corners: Array[Vector2i] = []
	var fallback: Array[Vector2i] = []

	for y: int in range(_maze.rows):
		for x: int in range(_maze.cols):
			var c := Vector2i(x, y)
			if _has_cell(spawn_cells, c):
				continue
			var open_nb: Array[Vector2i] = _maze.get_open_neighbors(c)
			# Corner or dead-end cell: <= 2 open edges (i.e. >= 2 surrounding walls)
			if open_nb.size() <= 2:
				corners.append(c)
			else:
				fallback.append(c)

	_shuffle_vec2i(corners)
	_shuffle_vec2i(fallback)
	var chosen: Array[Vector2i] = []

	for pool: Array[Vector2i] in [corners, fallback]:
		for c: Vector2i in pool:
			if chosen.size() >= target_count:
				break
			var far_enough: bool = true
			for existing: Vector2i in chosen:
				if absi(c.x - existing.x) + absi(c.y - existing.y) < 2:
					far_enough = false
					break
			if far_enough:
				chosen.append(c)

	for i: int in range(chosen.size()):
		var c: Vector2i = chosen[i]
		var wp: Vector2 = _maze.cell_to_world(c)
		var barrel := LanternBarrelVisual.new()
		barrel.name = "LanternBarrel_%d" % i
		barrel.position = wp
		barrel.z_index = 1
		barrel.phase_offset = float(i) * 1.9
		add_child(barrel)
		_barrels.append({
			"cell": c,
			"pos": wp,
			"node": barrel,
			"exploded": false,
		})


func _update_barrels() -> void:
	if _barrels.is_empty() or not is_instance_valid(_bullets_container):
		return
	var hit_r_sq: float = barrel_hit_radius * barrel_hit_radius
	for child: Node in _bullets_container.get_children():
		if not (child is Bullet):
			continue
		var bullet: Bullet = child as Bullet
		if not is_instance_valid(bullet) or bullet.is_queued_for_deletion():
			continue
		var b_pos: Vector2 = bullet.global_position
		for idx: int in range(_barrels.size()):
			if bool(_barrels[idx]["exploded"]):
				continue
			var barrel_pos: Vector2 = _barrels[idx]["pos"] as Vector2
			if b_pos.distance_squared_to(barrel_pos) <= hit_r_sq:
				var killer_id: int = bullet.owner_id
				bullet.detonate_early()
				_detonate_barrel(idx, killer_id)
				break


func _detonate_barrel(idx: int, killer_id: int) -> void:
	if idx < 0 or idx >= _barrels.size():
		return
	var entry: Dictionary = _barrels[idx]
	if bool(entry["exploded"]):
		return
	entry["exploded"] = true
	var pos: Vector2 = entry["pos"] as Vector2
	var node: Variant = entry["node"]
	if node is Node and is_instance_valid(node):
		(node as Node).queue_free()
	entry["node"] = null

	barrel_exploded.emit(pos, barrel_blast_radius, killer_id)

	var blast_sq: float = barrel_blast_radius * barrel_blast_radius
	if is_instance_valid(_tanks_container):
		var victims: Array[Tank] = []
		for child: Node in _tanks_container.get_children():
			if not (child is Tank):
				continue
			var tank: Tank = child as Tank
			if not is_instance_valid(tank) or not tank.is_alive or tank.is_queued_for_deletion():
				continue
			if tank.global_position.distance_squared_to(pos) <= blast_sq:
				if _has_wall_los(pos, tank.global_position):
					victims.append(tank)
		for tank: Tank in victims:
			if is_instance_valid(tank) and tank.is_alive:
				tank.take_hit(killer_id, 0, &"barrel")

	# Chain-detonate any nearby unexploded barrel with line of sight
	var chain_sq: float = (barrel_blast_radius * 1.15) * (barrel_blast_radius * 1.15)
	for other_idx: int in range(_barrels.size()):
		if other_idx == idx or bool(_barrels[other_idx]["exploded"]):
			continue
		var other_pos: Vector2 = _barrels[other_idx]["pos"] as Vector2
		if other_pos.distance_squared_to(pos) <= chain_sq and _has_wall_los(pos, other_pos):
			_detonate_barrel(other_idx, killer_id)


# ==============================================================================
# Dragon Boat: Horizontal River Current Boost Strip
# ==============================================================================

func _spawn_dragon_boat_boost() -> void:
	var maze_rect: Rect2 = _maze.get_maze_rect()
	var mid_row: int = int(_maze.rows / 2)
	var row_center_y: float = maze_rect.position.y + (float(mid_row) + 0.5) * _maze.cell_size
	var strip_h: float = _maze.cell_size * boost_height_ratio
	var inset_x: float = _maze.wall_thickness * 0.5
	_boost_rect = Rect2(
		maze_rect.position.x + inset_x,
		row_center_y - strip_h * 0.5,
		maxf(32.0, maze_rect.size.x - inset_x * 2.0),
		strip_h
	)
	_has_boost_zone = true

	var vis := RiverBoostVisual.new()
	vis.name = "RiverBoostStrip"
	vis.z_index = -2
	vis.boost_rect = _boost_rect
	add_child(vis)


func _update_boost_zone() -> void:
	if not _has_boost_zone or not is_instance_valid(_tanks_container):
		return
	for child: Node in _tanks_container.get_children():
		if not (child is Tank):
			continue
		var tank: Tank = child as Tank
		if not is_instance_valid(tank) or not tank.is_alive:
			continue
		tank.speed_multiplier = boost_speed_multiplier if _boost_rect.has_point(tank.global_position) else 1.0


# ==============================================================================
# Alpine: Periodic Mountain Wind Gusts
# ==============================================================================

func _setup_alpine_wind() -> void:
	_wind_active = false
	_wind_timer = wind_interval
	_wind_dir = Vector2.RIGHT if _rng.randf() >= 0.5 else Vector2.LEFT

	var p_node: Node = _maze.get_node_or_null("ThemeAmbientParticles")
	if p_node is CPUParticles2D:
		_ambient_particles = p_node as CPUParticles2D
		_calm_particle_dir = _ambient_particles.direction
		_calm_particle_gravity = _ambient_particles.gravity
		_calm_particle_vmin = _ambient_particles.initial_velocity_min
		_calm_particle_vmax = _ambient_particles.initial_velocity_max
		_calm_particle_speed_scale = _ambient_particles.speed_scale

	_wind_streaks_node = WindStreaksVisual.new()
	_wind_streaks_node.name = "AlpineWindStreaks"
	_wind_streaks_node.z_index = 6
	_wind_streaks_node.maze_rect = _maze.get_maze_rect().grow(36.0)
	add_child(_wind_streaks_node)


func _update_alpine_wind(delta: float) -> void:
	_wind_timer -= delta
	if _wind_timer <= 0.0:
		if _wind_active:
			_set_wind_active(false)
			_wind_timer = wind_interval
		else:
			_wind_dir = -_wind_dir
			_set_wind_active(true)
			_wind_timer = wind_duration

	if _wind_active and is_instance_valid(_bullets_container):
		var accel: Vector2 = _wind_dir * wind_bullet_accel
		for child: Node in _bullets_container.get_children():
			if not (child is Bullet):
				continue
			var bullet: Bullet = child as Bullet
			if is_instance_valid(bullet) and not bullet.is_queued_for_deletion():
				bullet.apply_wind_impulse(accel, delta)


func _set_wind_active(active: bool) -> void:
	if _wind_active == active and not active:
		return
	_wind_active = active
	if is_instance_valid(_wind_streaks_node):
		_wind_streaks_node.set_gust(active, _wind_dir.x)
	if is_instance_valid(_ambient_particles):
		if active:
			_ambient_particles.speed_scale = 2.8
			_ambient_particles.direction = Vector2(_wind_dir.x, 0.08)
			_ambient_particles.gravity = Vector2(_wind_dir.x * 95.0, 4.0)
			_ambient_particles.initial_velocity_min = 135.0
			_ambient_particles.initial_velocity_max = 240.0
		else:
			_restore_ambient_particles()
	wind_state_changed.emit(active, _wind_dir if active else Vector2.ZERO)


func _restore_ambient_particles() -> void:
	if is_instance_valid(_ambient_particles):
		_ambient_particles.speed_scale = _calm_particle_speed_scale
		_ambient_particles.direction = _calm_particle_dir
		_ambient_particles.gravity = _calm_particle_gravity
		_ambient_particles.initial_velocity_min = _calm_particle_vmin
		_ambient_particles.initial_velocity_max = _calm_particle_vmax


# ==============================================================================
# All Themes: Bullet-vs-Missile Early Interception
# ==============================================================================

func _check_missile_interceptions() -> void:
	if not is_instance_valid(_bullets_container):
		return
	var active_bullets: Array[Bullet] = []
	for child: Node in _bullets_container.get_children():
		if child is Bullet:
			var b: Bullet = child as Bullet
			if is_instance_valid(b) and not b.is_queued_for_deletion():
				active_bullets.append(b)
	if active_bullets.size() < 2:
		return

	var r_sq: float = missile_intercept_radius * missile_intercept_radius
	var consumed: Dictionary = {}
	for i: int in range(active_bullets.size()):
		var a: Bullet = active_bullets[i]
		if a.projectile_kind != &"missile" or consumed.has(i) or a.get_age() < missile_intercept_min_age:
			continue
		for j: int in range(active_bullets.size()):
			if i == j or consumed.has(j):
				continue
			var b: Bullet = active_bullets[j]
			if b.owner_id == a.owner_id and b.get_age() < missile_intercept_min_age:
				continue
			if a.global_position.distance_squared_to(b.global_position) <= r_sq:
				consumed[i] = true
				consumed[j] = true
				var mid: Vector2 = (a.global_position + b.global_position) * 0.5
				a.detonate_early()
				b.detonate_early()
				missile_intercepted.emit(mid)
				break


# ==============================================================================
# Utility Helpers
# ==============================================================================

func _has_cell(list: Array[Vector2i], target: Vector2i) -> bool:
	for c: Vector2i in list:
		if c == target:
			return true
	return false


func _shuffle_vec2i(arr: Array[Vector2i]) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _has_wall_los(from_pos: Vector2, to_pos: Vector2) -> bool:
	if from_pos.distance_squared_to(to_pos) < 4.0:
		return true
	var world_2d: World2D = get_world_2d()
	if world_2d == null:
		return true
	var q := PhysicsRayQueryParameters2D.create(from_pos, to_pos, GameConfig.LAYER_WALLS)
	q.collide_with_bodies = true
	q.collide_with_areas = false
	return world_2d.direct_space_state.intersect_ray(q).is_empty()


func _polyline_hits_circle(pts: PackedVector2Array, center: Vector2, radius_sq: float) -> bool:
	for i: int in range(pts.size() - 1):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(center, pts[i], pts[i + 1])
		if closest.distance_squared_to(center) <= radius_sq:
			return true
	return false


# ==============================================================================
# Procedural Cel-Shaded Terrain Visual Nodes
# ==============================================================================

class IceFrostOverlay extends Node2D:
	var maze_rect: Rect2 = Rect2()

	func _draw() -> void:
		if maze_rect.size.x <= 1.0 or maze_rect.size.y <= 1.0:
			return
		draw_rect(maze_rect, Color(0.76, 0.93, 1.0, 0.08), true)
		var step: float = 112.0
		var x: float = maze_rect.position.x - maze_rect.size.y
		while x < maze_rect.end.x + maze_rect.size.y:
			var p0 := Vector2(x, maze_rect.position.y)
			var p1 := Vector2(x + maze_rect.size.y * 0.65, maze_rect.end.y)
			draw_line(
				Vector2(clampf(p0.x, maze_rect.position.x, maze_rect.end.x), p0.y),
				Vector2(clampf(p1.x, maze_rect.position.x, maze_rect.end.x), p1.y),
				Color(0.92, 0.98, 1.0, 0.09),
				10.0
			)
			x += step


class PortalLinkVisual extends Node2D:
	var pos_a: Vector2 = Vector2.ZERO
	var pos_b: Vector2 = Vector2.ZERO
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var diff: Vector2 = pos_b - pos_a
		var dist: float = diff.length()
		if dist < 40.0:
			return
		var dir: Vector2 = diff / dist
		var dash: float = 10.0
		var gap: float = 20.0
		var offset: float = fmod(_t * 28.0, dash + gap)
		var cur: float = 28.0 + offset
		var col := Color(0.28, 0.90, 0.84, 0.17)
		while cur < dist - 28.0:
			var a: Vector2 = pos_a + dir * cur
			var b: Vector2 = pos_a + dir * minf(cur + dash, dist - 28.0)
			draw_line(a, b, col, 2.0, true)
			cur += dash + gap


class LotusPortalVisual extends Node2D:
	var ring_color: Color = Color("#2DD4BF")
	var phase_offset: float = 0.0
	var _t: float = 0.0
	var _warp_pulse: float = 0.0

	func trigger_warp_pulse() -> void:
		_warp_pulse = 1.0

	func _process(delta: float) -> void:
		_t += delta
		if _warp_pulse > 0.0:
			_warp_pulse = maxf(0.0, _warp_pulse - delta * 2.8)
		queue_redraw()

	func _draw() -> void:
		var pulse: float = 0.5 + 0.5 * sin(_t * 3.2 + phase_offset)
		var boost: float = _warp_pulse * 7.0

		# Outer water pond halo + animated ripple
		draw_circle(Vector2.ZERO, 27.0 + boost * 0.4, Color(0.04, 0.28, 0.32, 0.56))
		draw_circle(Vector2.ZERO, 22.0 + boost * 0.3, Color(ring_color.r, ring_color.g, ring_color.b, 0.30 + 0.14 * pulse))
		var rip_r: float = 19.0 + fmod(_t * 14.0 + phase_offset * 4.0, 14.0)
		var rip_a: float = clampf(1.0 - (rip_r - 19.0) / 14.0, 0.0, 1.0) * 0.58
		draw_arc(Vector2.ZERO, rip_r, 0.0, TAU, 28, Color(0.75, 0.99, 0.95, rip_a), 2.0, true)

		# Jade lily-pad notch leaves
		var pad_rot: float = _t * 0.35 + phase_offset
		draw_arc(Vector2.ZERO, 24.5, pad_rot + 0.25, pad_rot + TAU - 0.25, 24, Color("#15803D"), 4.2, true)
		draw_arc(Vector2.ZERO, 24.5, pad_rot + 0.25, pad_rot + TAU - 0.25, 24, Color("#4ADE80", 0.55), 1.6, true)

		# Slowly rotating pink-white lotus petals (8 petals)
		var petal_rot: float = -_t * 0.85 + phase_offset
		for i: int in range(8):
			var a: float = petal_rot + TAU * float(i) / 8.0
			var fwd := Vector2(cos(a), sin(a))
			var side := Vector2(-fwd.y, fwd.x)
			var pts := PackedVector2Array([
				fwd * 7.0,
				fwd * 14.0 + side * 4.4,
				fwd * (20.5 + pulse * 1.5),
				fwd * 14.0 - side * 4.4,
			])
			draw_colored_polygon(pts, Color(0.99, 0.68, 0.80, 0.88) if i % 2 == 0 else Color(1.0, 0.88, 0.93, 0.92))

		# Luminous teleport vortex core
		draw_circle(Vector2.ZERO, 9.5 + pulse * 1.8 + boost * 0.25, Color(ring_color.r, ring_color.g, ring_color.b, 0.85))
		draw_circle(Vector2.ZERO, 5.2 + pulse * 1.0, Color(0.94, 1.0, 0.99, 0.95))
		draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 28, Color(0.04, 0.14, 0.18, 0.72), 1.8, true)


class LanternBarrelVisual extends Node2D:
	var phase_offset: float = 0.0
	var _t: float = 0.0

	func _ready() -> void:
		var lbl := Label.new()
		lbl.text = "爆"
		lbl.position = Vector2(-14.0, -10.5)
		lbl.size = Vector2(28.0, 21.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", Color("#FFF199"))
		lbl.add_theme_color_override("font_outline_color", Color("#4A0810"))
		lbl.add_theme_constant_override("outline_size", 3)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lbl)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var pulse: float = 0.5 + 0.5 * sin(_t * 4.6 + phase_offset)

		# Subtle danger aura ring
		draw_arc(Vector2.ZERO, 20.0 + pulse * 2.0, 0.0, TAU, 24, Color(1.0, 0.42, 0.20, 0.26 + 0.18 * pulse), 1.8, true)

		# Soft contact shadow
		draw_circle(Vector2(3.0, 5.0), 15.8, Color(0.08, 0.02, 0.02, 0.36))

		# Dark cel-shaded outline + festive crimson lantern/firecracker drum
		draw_circle(Vector2.ZERO, 16.5, Color("#3B0A0D"))
		draw_circle(Vector2.ZERO, 14.4, Color("#D61F2C"))
		draw_circle(Vector2(-3.0, -3.2), 10.5, Color(0.96, 0.28, 0.25, 0.55))

		# Gold decorative rim rings & lantern ribs
		draw_arc(Vector2.ZERO, 13.6, 0.0, TAU, 24, Color("#F6C445"), 2.2, true)
		draw_arc(Vector2.ZERO, 10.2, 0.0, TAU, 20, Color("#FFE28A", 0.35), 1.0, true)

		# Top-right glowing fuse & animated spark
		var fuse_tip := Vector2(11.0, -12.5)
		draw_line(Vector2(6.0, -7.5), fuse_tip, Color("#5A3E28"), 2.2, true)
		var spark_r: float = 3.2 + 1.8 * sin(_t * 18.0 + phase_offset)
		draw_circle(fuse_tip, spark_r + 1.5, Color(1.0, 0.52, 0.12, 0.45))
		draw_circle(fuse_tip, spark_r, Color("#FFF3A1"))


class RiverBoostVisual extends Node2D:
	var boost_rect: Rect2 = Rect2()
	var _scroll: float = 0.0

	func _process(delta: float) -> void:
		_scroll = fmod(_scroll + delta * 82.0, 72.0)
		queue_redraw()

	func _draw() -> void:
		if boost_rect.size.x <= 4.0 or boost_rect.size.y <= 4.0:
			return
		# Translucent jade-aqua river current lane
		draw_rect(boost_rect, Color(0.05, 0.68, 0.66, 0.24), true)
		var inner := Rect2(
			boost_rect.position.x,
			boost_rect.position.y + boost_rect.size.y * 0.20,
			boost_rect.size.x,
			boost_rect.size.y * 0.60
		)
		draw_rect(inner, Color(0.24, 0.92, 0.88, 0.14), true)

		# Crisp top & bottom foam bank borders
		var top_y: float = boost_rect.position.y
		var bot_y: float = boost_rect.end.y
		draw_line(Vector2(boost_rect.position.x, top_y), Vector2(boost_rect.end.x, top_y), Color(0.75, 1.0, 0.96, 0.62), 2.4)
		draw_line(Vector2(boost_rect.position.x, bot_y), Vector2(boost_rect.end.x, bot_y), Color(0.75, 1.0, 0.96, 0.62), 2.4)

		# Scrolling bright aqua flow chevrons (>>>)
		var cy: float = boost_rect.get_center().y
		var chev_h: float = boost_rect.size.y * 0.29
		var chev_w: float = 14.0
		var spacing: float = 72.0
		var x: float = boost_rect.position.x + _scroll
		while x < boost_rect.end.x - 16.0:
			var tip_x: float = x + chev_w
			if x > boost_rect.position.x + 4.0 and tip_x < boost_rect.end.x - 4.0:
				var col_main := Color(0.84, 1.0, 0.98, 0.56)
				draw_polyline(
					PackedVector2Array([
						Vector2(x, cy - chev_h),
						Vector2(tip_x, cy),
						Vector2(x, cy + chev_h),
					]),
					col_main,
					3.0,
					true
				)
				if x - 11.0 > boost_rect.position.x + 4.0:
					draw_polyline(
						PackedVector2Array([
							Vector2(x - 11.0, cy - chev_h * 0.78),
							Vector2(tip_x - 11.0, cy),
							Vector2(x - 11.0, cy + chev_h * 0.78),
						]),
						Color(0.56, 0.96, 0.92, 0.36),
						2.0,
						true
					)
			x += spacing


class WindStreaksVisual extends Node2D:
	var maze_rect: Rect2 = Rect2()
	var _active: bool = false
	var _dir_x: float = 1.0
	var _alpha: float = 0.0
	var _t: float = 0.0

	func set_gust(active: bool, dir_x: float) -> void:
		_active = active
		_dir_x = -1.0 if dir_x < 0.0 else 1.0

	func _process(delta: float) -> void:
		var target_a: float = 1.0 if _active else 0.0
		_alpha = move_toward(_alpha, target_a, delta * 3.8)
		if _alpha > 0.005:
			_t += delta
			visible = true
			queue_redraw()
		elif visible:
			visible = false

	func _draw() -> void:
		if _alpha <= 0.005 or maze_rect.size.x <= 4.0:
			return
		var rows_count: int = 9
		var w: float = maze_rect.size.x
		for i: int in range(rows_count):
			var frac_y: float = (float(i) + 0.5) / float(rows_count)
			var y: float = maze_rect.position.y + frac_y * maze_rect.size.y
			var spd: float = 420.0 + float(i % 3) * 110.0
			var seg_len: float = 75.0 + float((i * 29) % 55)
			var phase: float = fmod(_t * spd + float(i) * 173.0, w + seg_len * 2.0) - seg_len
			var sx: float = maze_rect.position.x + (phase if _dir_x > 0.0 else (w - phase))
			var ex: float = sx + _dir_x * seg_len
			# Subtle cool slate-blue under-stroke keeps wind gusts readable over bright snow
			draw_line(Vector2(sx, y + 1.5), Vector2(ex, y + 7.5), Color(0.28, 0.52, 0.74, 0.34 * _alpha), 3.6, true)
			draw_line(Vector2(sx, y), Vector2(ex, y + 6.0), Color(0.95, 0.99, 1.0, 0.62 * _alpha), 2.2, true)
			draw_line(Vector2(sx + _dir_x * 16.0, y + 1.5), Vector2(ex - _dir_x * 8.0, y + 5.2), Color(0.62, 0.86, 1.0, 0.42 * _alpha), 1.4, true)
