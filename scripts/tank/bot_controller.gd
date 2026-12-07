class_name BotController
extends Node
## Personality-driven AI controller: bullet evasion, direct LOS fire, 1-bounce ricochet, and A* navigation.

enum State { NAVIGATE, ENGAGE_DIRECT, ENGAGE_RICOCHET, EVADE, UNSTUCK }

@export var personality: StringName = &"aggro"
@export var decision_interval: float = 0.12
@export var evade_radius: float = 220.0
@export var evade_ricochet_range: float = 340.0
@export var evade_ttc: float = 0.65
@export var engage_weave_speed: float = 0.48
@export var engage_weave_interval: float = 0.65
@export var aim_jitter_deg: float = 4.0
@export var aim_fire_tolerance_deg: float = 8.0
@export var fire_delay_bonus: float = 0.12
@export var enable_ricochet: bool = true
@export_range(0.0, 1.0, 0.05) var ricochet_check_chance: float = 0.45
@export var ricochet_max_range: float = 380.0
@export var ricochet_sample_count: int = 16
@export var preferred_range: float = 180.0
@export var max_burst_bullets: int = 4
@export_range(0.0, 1.0, 0.05) var patrol_chance: float = 0.1
@export var stuck_check_window: float = 0.8
@export var stuck_min_displacement: float = 14.0
@export var unstuck_duration: float = 0.45

var current_state: State = State.NAVIGATE

var _tank: Tank = null
var _maze: MazeGenerator = null
var _tanks_container: Node2D = null
var _bullets_container: Node2D = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _decision_timer: float = 0.0
var _fire_bonus_timer: float = 0.0
var _jitter_timer: float = 0.0
var _current_jitter_rad: float = 0.0
var _nav_repath_timer: float = 0.0

var _desired_move: float = 0.0
var _desired_angle: float = 0.0
var _has_desired_angle: bool = false
var _wants_to_fire: bool = false

var _nav_path: PackedVector2Array = PackedVector2Array()
var _nav_index: int = 0
var _ricochet_phase: int = 0

var _stuck_timer: float = 0.0
var _last_progress_pos: Vector2 = Vector2.ZERO
var _unstuck_remaining: float = 0.0
var _unstuck_move: float = -0.85
var _unstuck_turn: float = 1.0
var _weave_timer: float = 0.0
var _weave_dir: float = 1.0


func _init() -> void:
	_rng.randomize()
	_weave_dir = 1.0 if _rng.randf() < 0.5 else -1.0


## Configures personality parameters before or after attaching to a tank.
func apply_personality(p_type: StringName) -> void:
	personality = p_type
	match p_type:
		&"aggro":
			decision_interval = 0.11
			evade_radius = 185.0
			evade_ttc = 0.55
			aim_jitter_deg = 5.0
			aim_fire_tolerance_deg = 9.0
			fire_delay_bonus = 0.08
			enable_ricochet = true
			ricochet_check_chance = 0.30
			ricochet_max_range = 320.0
			preferred_range = 120.0
			max_burst_bullets = 4
			patrol_chance = 0.05
		&"sniper":
			decision_interval = 0.12
			evade_radius = 215.0
			evade_ttc = 0.68
			aim_jitter_deg = 3.2
			aim_fire_tolerance_deg = 6.5
			fire_delay_bonus = 0.18
			enable_ricochet = true
			ricochet_check_chance = 1.0
			ricochet_max_range = 440.0
			preferred_range = 250.0
			max_burst_bullets = 3
			patrol_chance = 0.12
		&"evader":
			decision_interval = 0.10
			evade_radius = 265.0
			evade_ttc = 0.85
			aim_jitter_deg = 4.5
			aim_fire_tolerance_deg = 8.0
			fire_delay_bonus = 0.26
			enable_ricochet = true
			ricochet_check_chance = 0.50
			ricochet_max_range = 360.0
			preferred_range = 300.0
			max_burst_bullets = 3
			patrol_chance = 0.25


## Binds the controller to its Tank and optional scene references.
func setup(
	tank: Tank,
	maze: MazeGenerator = null,
	tanks_container: Node2D = null,
	bullets_container: Node2D = null
) -> void:
	_tank = tank
	_maze = maze
	_tanks_container = tanks_container
	_bullets_container = bullets_container
	if is_instance_valid(_tank):
		_last_progress_pos = _tank.global_position
		_desired_angle = _tank.rotation
	_decision_timer = _rng.randf_range(0.0, decision_interval)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_tank) or not _tank.is_alive:
		return

	_fire_bonus_timer = maxf(0.0, _fire_bonus_timer - delta)
	_jitter_timer = maxf(0.0, _jitter_timer - delta)
	_nav_repath_timer = maxf(0.0, _nav_repath_timer - delta)
	_weave_timer = maxf(0.0, _weave_timer - delta)

	if _unstuck_remaining > 0.0:
		_unstuck_remaining -= delta
		current_state = State.UNSTUCK
		_tank.set_control_input(_unstuck_move, _unstuck_turn)
		if _unstuck_remaining <= 0.0:
			_nav_path = PackedVector2Array()
			_stuck_timer = 0.0
			_last_progress_pos = _tank.global_position
		return

	if absf(_desired_move) > 0.25:
		_stuck_timer += delta
		if _tank.global_position.distance_to(_last_progress_pos) >= stuck_min_displacement:
			_stuck_timer = 0.0
			_last_progress_pos = _tank.global_position
		elif _stuck_timer >= stuck_check_window:
			_unstuck_remaining = unstuck_duration
			_unstuck_move = -0.85
			_unstuck_turn = -1.0 if _rng.randf() < 0.5 else 1.0
			_stuck_timer = 0.0
			_nav_path = PackedVector2Array()
			current_state = State.UNSTUCK
			_tank.set_control_input(_unstuck_move, _unstuck_turn)
			return
	else:
		_stuck_timer = 0.0
		_last_progress_pos = _tank.global_position

	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = decision_interval
		_make_tactical_decision()

	var turn_cmd: float = 0.0
	var angle_err: float = 0.0
	if _has_desired_angle:
		angle_err = wrapf(_desired_angle - _tank.rotation, -PI, PI)
		turn_cmd = clampf(angle_err / 0.35, -1.0, 1.0)

	_tank.set_control_input(_desired_move, turn_cmd)

	if (
		_wants_to_fire
		and _has_desired_angle
		and absf(angle_err) <= deg_to_rad(aim_fire_tolerance_deg)
		and _fire_bonus_timer <= 0.0
		and (_tank.has_special_weapon() or _tank.active_bullet_count < max_burst_bullets)
		and _tank.can_fire()
	):
		var forward: Vector2 = Vector2.RIGHT.rotated(_tank.rotation)
		if _is_shot_safe(forward):
			var fired_bullet: Bullet = _tank.fire()
			if fired_bullet != null or not _tank.fire_cooldown_timer.is_stopped():
				_fire_bonus_timer = fire_delay_bonus
				_jitter_timer = 0.0
		_wants_to_fire = false


func _make_tactical_decision() -> void:
	_wants_to_fire = false
	_has_desired_angle = false

	if _try_evade():
		return

	var enemies: Array[Tank] = _get_alive_enemies()
	if enemies.is_empty():
		_desired_move = 0.0
		current_state = State.NAVIGATE
		return

	if _try_engage_direct(enemies):
		return

	if _try_engage_ricochet(enemies):
		return

	_navigate_maze(enemies)


func _try_evade() -> bool:
	var bullets: Array = _get_active_bullets()
	if bullets.is_empty():
		return false

	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var best_ttc: float = evade_ttc + 1.0
	var best_dir: Vector2 = Vector2.ZERO
	var best_to_me: Vector2 = Vector2.ZERO
	var found: bool = false
	var max_scan_dist: float = maxf(evade_radius, evade_ricochet_range)
	var hit_margin: float = GameConfig.TANK_RADIUS + GameConfig.BULLET_RADIUS + 14.0

	for item: Variant in bullets:
		if not (item is Bullet):
			continue
		var b: Bullet = item as Bullet
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue

		var speed_sq: float = b.velocity.length_squared()
		if speed_sq < 1.0:
			continue

		var to_me: Vector2 = _tank.global_position - b.global_position
		var dist: float = to_me.length()
		if dist > max_scan_dist:
			continue

		var b_speed: float = sqrt(speed_sq)
		var v_dir: Vector2 = b.velocity / b_speed
		var is_own_fresh: bool = b.owner_tank == _tank and float(b.get("_age")) < b.self_hit_grace_time + 0.04

		# 1. Direct bullet trajectory check
		if not is_own_fresh and dist <= evade_radius:
			var proj: float = to_me.dot(v_dir)
			if proj > 0.0:
				var ttc: float = proj / b_speed
				if ttc <= evade_ttc and absf(to_me.cross(v_dir)) <= hit_margin:
					var wall_ray := PhysicsRayQueryParameters2D.create(
						b.global_position,
						_tank.global_position,
						GameConfig.LAYER_WALLS
					)
					if space_state.intersect_ray(wall_ray).is_empty() and ttc < best_ttc:
						best_ttc = ttc
						best_dir = v_dir
						best_to_me = to_me
						found = true

		# 2. 1-bounce reflected bullet prediction
		var max_travel: float = b_speed * evade_ttc
		var bounce_ray_len: float = minf(max_travel, evade_ricochet_range)
		if bounce_ray_len > 16.0:
			var first_ray := PhysicsRayQueryParameters2D.create(
				b.global_position,
				b.global_position + v_dir * bounce_ray_len,
				GameConfig.LAYER_WALLS
			)
			first_ray.hit_from_inside = false
			var wall_hit: Dictionary = space_state.intersect_ray(first_ray)
			if not wall_hit.is_empty():
				var hit_pos: Vector2 = wall_hit["position"]
				var hit_normal: Vector2 = wall_hit["normal"]
				var seg1_len: float = b.global_position.distance_to(hit_pos)
				var rem_travel: float = max_travel - seg1_len
				if rem_travel > 12.0:
					var ref_dir: Vector2 = v_dir.bounce(hit_normal).normalized()
					var bounce_origin: Vector2 = hit_pos + hit_normal * 2.0
					var to_me_ref: Vector2 = _tank.global_position - bounce_origin
					var proj_ref: float = to_me_ref.dot(ref_dir)
					if proj_ref > 0.0 and proj_ref <= rem_travel and absf(to_me_ref.cross(ref_dir)) <= hit_margin:
						var seg2_wall_ray := PhysicsRayQueryParameters2D.create(
							bounce_origin,
							_tank.global_position,
							GameConfig.LAYER_WALLS
						)
						if space_state.intersect_ray(seg2_wall_ray).is_empty():
							var total_ttc: float = (seg1_len + proj_ref) / b_speed
							if total_ttc < best_ttc:
								best_ttc = total_ttc
								best_dir = ref_dir
								best_to_me = to_me_ref
								found = true

	if not found:
		return false

	var perp_a := Vector2(-best_dir.y, best_dir.x)
	var perp_b: Vector2 = -perp_a
	var clear_a: float = _measure_wall_clearance(perp_a, 64.0)
	var clear_b: float = _measure_wall_clearance(perp_b, 64.0)

	var escape_dir: Vector2 = perp_a if clear_a > clear_b + 8.0 else (
		perp_b if clear_b > clear_a + 8.0 else (
			perp_a if best_to_me.dot(perp_a) >= 0.0 else perp_b
		)
	)

	var angle_diff: float = absf(wrapf(escape_dir.angle() - _tank.rotation, -PI, PI))
	if angle_diff > PI * 0.55:
		_desired_angle = (-escape_dir).angle()
		_desired_move = -1.0
	else:
		_desired_angle = escape_dir.angle()
		_desired_move = 1.0

	_has_desired_angle = true
	current_state = State.EVADE
	return true


func _try_engage_direct(enemies: Array[Tank]) -> bool:
	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var best_enemy: Tank = null
	var best_dist: float = INF

	for enemy: Tank in enemies:
		var d: float = _tank.global_position.distance_to(enemy.global_position)
		if d >= best_dist:
			continue
		var ray := PhysicsRayQueryParameters2D.create(
			_tank.global_position,
			enemy.global_position,
			GameConfig.LAYER_WALLS
		)
		if space_state.intersect_ray(ray).is_empty():
			best_dist = d
			best_enemy = enemy

	if best_enemy == null:
		return false

	if _jitter_timer <= 0.0:
		var jitter_rad: float = deg_to_rad(aim_jitter_deg)
		_current_jitter_rad = _rng.randf_range(-jitter_rad, jitter_rad)
		_jitter_timer = 0.55

	var to_enemy: Vector2 = best_enemy.global_position - _tank.global_position
	var fwd: Vector2 = Vector2.RIGHT.rotated(_tank.rotation)
	var mid_range_weave: bool = false

	if best_dist > preferred_range + 45.0:
		_desired_move = 0.85 if _measure_wall_clearance(fwd, 42.0) > 36.0 else 0.0
	elif best_dist < preferred_range - 45.0:
		_desired_move = -0.7 if _measure_wall_clearance(-fwd, 42.0) > 36.0 else 0.0
	else:
		mid_range_weave = true
		if _weave_timer <= 0.0:
			_weave_dir = -_weave_dir
			_weave_timer = _rng.randf_range(engage_weave_interval * 0.75, engage_weave_interval * 1.35)
		var fwd_clear: float = _measure_wall_clearance(fwd, 48.0)
		var back_clear: float = _measure_wall_clearance(-fwd, 48.0)
		if _weave_dir > 0.0:
			if fwd_clear > 38.0:
				_desired_move = engage_weave_speed
			elif back_clear > 38.0:
				_weave_dir = -1.0
				_desired_move = -engage_weave_speed * 0.85
			else:
				_desired_move = 0.0
		else:
			if back_clear > 38.0:
				_desired_move = -engage_weave_speed * 0.85
			elif fwd_clear > 38.0:
				_weave_dir = 1.0
				_desired_move = engage_weave_speed
			else:
				_desired_move = 0.0

	var aim_offset: float = 0.0
	if mid_range_weave and (_fire_bonus_timer > 0.0 or not _tank.can_fire()):
		aim_offset = deg_to_rad(18.0) * _weave_dir

	_desired_angle = wrapf(to_enemy.angle() + _current_jitter_rad + aim_offset, -PI, PI)
	_has_desired_angle = true
	_wants_to_fire = true
	current_state = State.ENGAGE_DIRECT
	return true


func _try_engage_ricochet(enemies: Array[Tank]) -> bool:
	if not enable_ricochet or _tank.active_bullet_count >= max_burst_bullets:
		return false
	if _rng.randf() > ricochet_check_chance:
		return false

	var closest_enemy: Tank = null
	var closest_dist: float = ricochet_max_range
	for enemy: Tank in enemies:
		var d: float = _tank.global_position.distance_to(enemy.global_position)
		if d <= closest_dist:
			closest_dist = d
			closest_enemy = enemy

	if closest_enemy == null:
		return false

	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var mask: int = GameConfig.LAYER_WALLS | GameConfig.LAYER_TANKS
	var exclude: Array[RID] = [_tank.get_rid()]
	var phase_offset: float = (TAU / float(ricochet_sample_count * 3)) * float(_ricochet_phase)
	_ricochet_phase = (_ricochet_phase + 1) % 3

	for i: int in range(ricochet_sample_count):
		var angle: float = phase_offset + (TAU * float(i)) / float(ricochet_sample_count)
		var dir: Vector2 = Vector2.RIGHT.rotated(angle)

		var ray1 := PhysicsRayQueryParameters2D.create(
			_tank.global_position,
			_tank.global_position + dir * 700.0,
			mask,
			exclude
		)
		var hit1: Dictionary = space_state.intersect_ray(ray1)
		if hit1.is_empty():
			continue

		var collider1: Object = hit1["collider"]
		if collider1 is Node2D and (collider1 as Node2D).is_in_group(GameConfig.GROUP_TANKS):
			continue

		var hit1_pos: Vector2 = hit1["position"]
		if hit1_pos.distance_to(_tank.global_position) < 36.0:
			continue

		var hit1_normal: Vector2 = hit1["normal"]
		var reflected: Vector2 = dir.bounce(hit1_normal).normalized()

		# Avoid dangerous self-bounce lines when wall is relatively close
		if _point_to_ray_distance(_tank.global_position, hit1_pos, reflected) < GameConfig.TANK_RADIUS + 18.0:
			if hit1_pos.distance_to(_tank.global_position) < 120.0 or reflected.dot(-dir) > 0.85:
				continue

		var ray2_start: Vector2 = hit1_pos + hit1_normal * 2.0
		var ray2 := PhysicsRayQueryParameters2D.create(
			ray2_start,
			ray2_start + reflected * 700.0,
			mask
		)
		ray2.hit_from_inside = false
		var hit2: Dictionary = space_state.intersect_ray(ray2)
		if hit2.is_empty():
			continue

		var collider2: Object = hit2["collider"]
		if collider2 is Node2D:
			var target_node: Node2D = collider2 as Node2D
			if target_node != _tank and target_node.is_in_group(GameConfig.GROUP_TANKS) and bool(target_node.get("is_alive")):
				_desired_angle = wrapf(angle, -PI, PI)
				_has_desired_angle = true
				_desired_move = 0.0
				_wants_to_fire = true
				current_state = State.ENGAGE_RICOCHET
				return true

	return false


func _navigate_maze(enemies: Array[Tank]) -> void:
	current_state = State.NAVIGATE

	var target_enemy: Tank = enemies[0]
	var best_dist: float = _tank.global_position.distance_to(target_enemy.global_position)
	for enemy: Tank in enemies:
		var d: float = _tank.global_position.distance_to(enemy.global_position)
		if d < best_dist:
			best_dist = d
			target_enemy = enemy

	if _maze != null and (_nav_repath_timer <= 0.0 or _nav_path.is_empty() or _nav_index >= _nav_path.size()):
		_nav_repath_timer = 0.45
		var target_pos: Vector2 = target_enemy.global_position
		if patrol_chance > 0.0 and best_dist > 380.0 and _rng.randf() < patrol_chance:
			var neighbor_cells: Array[Vector2i] = _maze.get_open_neighbors(_maze.world_to_cell(target_pos))
			if not neighbor_cells.is_empty():
				target_pos = _maze.cell_to_world(neighbor_cells[_rng.randi_range(0, neighbor_cells.size() - 1)])
		_nav_path = _maze.get_nav_path(_tank.global_position, target_pos)
		_nav_index = 1 if _nav_path.size() > 1 else 0

	while _nav_index < _nav_path.size() - 1 and _tank.global_position.distance_to(_nav_path[_nav_index]) < 28.0:
		_nav_index += 1

	var waypoint: Vector2 = _nav_path[_nav_index] if _nav_index < _nav_path.size() else target_enemy.global_position
	var base_angle: float = (waypoint - _tank.global_position).angle()

	# Corner-whisker wall avoidance
	var left_clear: float = _measure_wall_clearance(Vector2.RIGHT.rotated(base_angle - deg_to_rad(30.0)), 36.0)
	var right_clear: float = _measure_wall_clearance(Vector2.RIGHT.rotated(base_angle + deg_to_rad(30.0)), 36.0)
	if left_clear < 30.0 and right_clear > left_clear + 4.0:
		base_angle += 0.35
	elif right_clear < 30.0 and left_clear > right_clear + 4.0:
		base_angle -= 0.35

	_desired_angle = wrapf(base_angle, -PI, PI)
	_has_desired_angle = true

	var angle_err: float = absf(wrapf(_desired_angle - _tank.rotation, -PI, PI))
	if angle_err < 0.55:
		_desired_move = 1.0
	elif angle_err < 1.15:
		_desired_move = 0.55
	else:
		_desired_move = 0.0


func _is_shot_safe(forward: Vector2) -> bool:
	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var ray := PhysicsRayQueryParameters2D.create(
		_tank.global_position,
		_tank.global_position + forward * 58.0,
		GameConfig.LAYER_WALLS
	)
	var hit: Dictionary = space_state.intersect_ray(ray)
	if hit.is_empty():
		return true
	var normal: Vector2 = hit["normal"]
	var reflected: Vector2 = forward.bounce(normal).normalized()
	return reflected.dot(-forward) <= 0.72


func _measure_wall_clearance(dir: Vector2, max_dist: float) -> float:
	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var norm_dir: Vector2 = dir.normalized()
	var ray := PhysicsRayQueryParameters2D.create(
		_tank.global_position,
		_tank.global_position + norm_dir * max_dist,
		GameConfig.LAYER_WALLS
	)
	var hit: Dictionary = space_state.intersect_ray(ray)
	if hit.is_empty():
		return max_dist
	return _tank.global_position.distance_to(hit["position"])


func _get_alive_enemies() -> Array[Tank]:
	var result: Array[Tank] = []
	var nodes: Array = _tanks_container.get_children() if is_instance_valid(_tanks_container) else get_tree().get_nodes_in_group(GameConfig.GROUP_TANKS)
	for node: Variant in nodes:
		if node is Tank:
			var t: Tank = node as Tank
			if is_instance_valid(t) and t != _tank and t.is_alive and not t.is_queued_for_deletion():
				result.append(t)
	return result


func _get_active_bullets() -> Array:
	if is_instance_valid(_bullets_container):
		return _bullets_container.get_children()
	return get_tree().get_nodes_in_group(GameConfig.GROUP_BULLETS)


func _point_to_ray_distance(point: Vector2, ray_origin: Vector2, ray_dir: Vector2) -> float:
	var to_point: Vector2 = point - ray_origin
	var proj: float = maxf(0.0, to_point.dot(ray_dir))
	var closest: Vector2 = ray_origin + ray_dir * proj
	return point.distance_to(closest)
