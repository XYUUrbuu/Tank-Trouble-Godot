class_name BotController
extends Node
## Smart personality- and difficulty-driven AI controller using BallisticsHelper for
## lead interception, analytical mirror bank shots, laser/frag tactics, pickup seeking, and MPC evasion.

enum State { NAVIGATE, ENGAGE_DIRECT, ENGAGE_RICOCHET, EVADE, UNSTUCK }

@export var personality: StringName = &"aggro"
@export var difficulty: StringName = &"smart"
@export var decision_interval: float = 0.06
@export var evade_check_interval: float = 0.035

@export_group("Evasion (MPC)")
@export var evade_radius: float = 240.0
@export var evade_ricochet_range: float = 420.0
@export var evade_ttc: float = 1.05
@export var evade_max_bounces: int = 2
@export var dodge_enemy_laser: bool = true

@export_group("Aim & Combat")
@export var lead_factor: float = 0.92
@export var aim_jitter_deg: float = 1.4
@export var aim_fire_tolerance_deg: float = 5.0
@export var fire_delay_bonus: float = 0.08
@export var enable_ricochet: bool = true
@export_range(0.0, 1.0, 0.05) var ricochet_check_chance: float = 1.0
@export var ricochet_max_range: float = 600.0
@export var max_bank_bounces: int = 2
@export var enable_3bounce_sweep: bool = true
@export var ricochet_sample_count: int = 24
@export var preferred_range: float = 180.0
@export var engage_weave_speed: float = 0.48
@export var engage_weave_interval: float = 0.65
@export var max_burst_bullets: int = 4

@export_group("Navigation")
@export var seek_pickup_enabled: bool = true
@export_range(0.0, 1.0, 0.05) var patrol_chance: float = 0.08
@export var stuck_check_window: float = 0.72
@export var stuck_min_displacement: float = 14.0
@export var unstuck_duration: float = 0.42

const EVADE_ACTIONS: Array[Vector2] = [
	Vector2(1.0, 0.0),
	Vector2(1.0, -0.55),
	Vector2(1.0, 0.55),
	Vector2(1.0, -1.0),
	Vector2(1.0, 1.0),
	Vector2(-1.0, 0.0),
	Vector2(-1.0, -0.55),
	Vector2(-1.0, 0.55),
	Vector2(-1.0, -1.0),
	Vector2(-1.0, 1.0),
	Vector2(0.0, 0.0),
]

var current_state: State = State.NAVIGATE

var _tank: Tank = null
var _maze: MazeGenerator = null
var _tanks_container: Node2D = null
var _bullets_container: Node2D = null

var _rng := RandomNumberGenerator.new()
var _decision_timer: float = 0.0
var _evade_timer: float = 0.0
var _fire_bonus_timer: float = 0.0
var _jitter_timer: float = 0.0
var _current_jitter_rad: float = 0.0
var _nav_repath_timer: float = 0.0

var _desired_move: float = 0.0
var _desired_turn_override: float = 0.0
var _use_turn_override: bool = false
var _desired_angle: float = 0.0
var _has_desired_angle: bool = false
var _wants_to_fire: bool = false

var _nav_path: PackedVector2Array = PackedVector2Array()
var _nav_index: int = 0

var _stuck_timer: float = 0.0
var _last_progress_pos: Vector2 = Vector2.ZERO
var _unstuck_remaining: float = 0.0
var _unstuck_move: float = -0.85
var _unstuck_turn: float = 1.0
var _weave_timer: float = 0.0
var _weave_dir: float = 1.0

var _enemy_prev_pos: Dictionary = {}
var _enemy_vel_cache: Dictionary = {}
var _threat_cache: Array[Dictionary] = []
var _last_evade_action := Vector2.ZERO

var _committed_shot_active: bool = false
var _committed_shot_angle: float = 0.0
var _committed_shot_timer: float = 0.0
var _committed_target_id: int = 0


func _init() -> void:
	_rng.randomize()
	_weave_dir = 1.0 if _rng.randf() < 0.5 else -1.0


## Configures baseline personality weights, then layers active difficulty modifiers.
func apply_personality(p_type: StringName) -> void:
	personality = p_type
	match p_type:
		&"aggro":
			evade_radius = 220.0
			evade_ttc = 0.88
			aim_jitter_deg = 2.6
			aim_fire_tolerance_deg = 6.0
			fire_delay_bonus = 0.05
			enable_ricochet = true
			ricochet_check_chance = 0.85
			ricochet_max_range = 520.0
			preferred_range = 120.0
			max_burst_bullets = 5
			patrol_chance = 0.04
		&"sniper":
			evade_radius = 245.0
			evade_ttc = 1.05
			aim_jitter_deg = 1.4
			aim_fire_tolerance_deg = 4.5
			fire_delay_bonus = 0.10
			enable_ricochet = true
			ricochet_check_chance = 1.0
			ricochet_max_range = 640.0
			preferred_range = 250.0
			max_burst_bullets = 4
			patrol_chance = 0.08
		&"evader":
			evade_radius = 290.0
			evade_ttc = 1.20
			aim_jitter_deg = 2.0
			aim_fire_tolerance_deg = 5.2
			fire_delay_bonus = 0.14
			enable_ricochet = true
			ricochet_check_chance = 0.92
			ricochet_max_range = 580.0
			preferred_range = 290.0
			max_burst_bullets = 4
			patrol_chance = 0.16
	_apply_difficulty_modifiers()


## Sets tactical competence tier (&"normal", &"smart", &"master") cleanly over personality.
func apply_difficulty(p_diff: StringName) -> void:
	difficulty = p_diff
	apply_personality(personality)


func _apply_difficulty_modifiers() -> void:
	match difficulty:
		&"normal":
			decision_interval = 0.09
			evade_max_bounces = 1
			evade_ttc = minf(evade_ttc, 0.72)
			lead_factor = 0.55
			max_bank_bounces = 1
			enable_3bounce_sweep = false
			aim_jitter_deg *= 1.45
			aim_fire_tolerance_deg += 1.8
			fire_delay_bonus += 0.06
			dodge_enemy_laser = false
			seek_pickup_enabled = true
		&"master":
			decision_interval = 0.045
			evade_max_bounces = 3
			evade_ttc = maxf(evade_ttc, 1.25)
			lead_factor = 1.0
			max_bank_bounces = 2
			enable_3bounce_sweep = true
			aim_jitter_deg *= 0.35
			aim_fire_tolerance_deg = maxf(3.2, aim_fire_tolerance_deg - 1.2)
			fire_delay_bonus = maxf(0.02, fire_delay_bonus - 0.03)
			ricochet_check_chance = 1.0
			ricochet_max_range = maxf(ricochet_max_range, 680.0)
			dodge_enemy_laser = true
			seek_pickup_enabled = true
		_:
			difficulty = &"smart"
			decision_interval = 0.06
			evade_max_bounces = 2
			lead_factor = 0.92
			max_bank_bounces = 2
			enable_3bounce_sweep = (personality == &"sniper")
			aim_jitter_deg *= 0.75
			dodge_enemy_laser = true
			seek_pickup_enabled = true


## Binds the controller to its Tank and scene references.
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
	_enemy_prev_pos.clear()
	_enemy_vel_cache.clear()
	_threat_cache.clear()
	_committed_shot_active = false
	if is_instance_valid(_tank):
		_last_progress_pos = _tank.global_position
		_desired_angle = _tank.rotation
	_decision_timer = _rng.randf_range(0.0, decision_interval)
	_evade_timer = _rng.randf_range(0.0, evade_check_interval)


func get_predicted_threat_count() -> int:
	return _threat_cache.size()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_tank) or not _tank.is_alive:
		return

	_fire_bonus_timer = maxf(0.0, _fire_bonus_timer - delta)
	_jitter_timer = maxf(0.0, _jitter_timer - delta)
	_nav_repath_timer = maxf(0.0, _nav_repath_timer - delta)
	_weave_timer = maxf(0.0, _weave_timer - delta)
	if _committed_shot_active:
		_committed_shot_timer -= delta
		if _committed_shot_timer <= 0.0:
			_committed_shot_active = false

	_update_enemy_velocities(delta)

	# Unstuck recovery unless an imminent bullet threat requires overriding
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
			_committed_shot_active = false
			current_state = State.UNSTUCK
			_tank.set_control_input(_unstuck_move, _unstuck_turn)
			return
	else:
		_stuck_timer = 0.0
		_last_progress_pos = _tank.global_position

	# High-frequency evasion check so sudden shots or shrapnel trigger instant reaction
	_evade_timer -= delta
	if _evade_timer <= 0.0:
		_evade_timer = evade_check_interval
		if _try_evade():
			_decision_timer = decision_interval * 0.5
			_apply_controls()
			return
		elif current_state == State.EVADE:
			_last_evade_action = Vector2.ZERO
			_use_turn_override = false
			_make_tactical_decision()

	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = decision_interval
		_make_tactical_decision()

	_apply_controls()

	var tol_deg: float = aim_fire_tolerance_deg
	if _tank.special_weapon == &"laser":
		tol_deg = minf(tol_deg, 2.2)
	elif current_state == State.ENGAGE_RICOCHET:
		tol_deg = minf(tol_deg, 2.6)

	var angle_err: float = wrapf(_desired_angle - _tank.rotation, -PI, PI) if _has_desired_angle else PI
	if (
		_wants_to_fire
		and _has_desired_angle
		and absf(angle_err) <= deg_to_rad(tol_deg)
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
				_committed_shot_active = false
		else:
			_committed_shot_active = false
		_wants_to_fire = false


func _apply_controls() -> void:
	var turn_cmd: float = 0.0
	if _use_turn_override:
		turn_cmd = _desired_turn_override
	elif _has_desired_angle:
		var angle_err: float = wrapf(_desired_angle - _tank.rotation, -PI, PI)
		turn_cmd = clampf(angle_err / 0.30, -1.0, 1.0)
	_tank.set_control_input(_desired_move, turn_cmd)


func _update_enemy_velocities(delta: float) -> void:
	if delta <= 0.0001:
		return
	var blend: float = minf(1.0, delta * 14.0)
	for enemy: Tank in _get_alive_enemies():
		var eid: int = enemy.get_instance_id()
		var pos: Vector2 = enemy.global_position
		if _enemy_prev_pos.has(eid):
			var inst_vel: Vector2 = (pos - (_enemy_prev_pos[eid] as Vector2)) / delta
			var prev_vel: Vector2 = _enemy_vel_cache.get(eid, inst_vel) as Vector2
			_enemy_vel_cache[eid] = prev_vel.lerp(inst_vel, blend)
		else:
			_enemy_vel_cache[eid] = enemy.velocity
		_enemy_prev_pos[eid] = pos


func _get_enemy_velocity(enemy: Tank) -> Vector2:
	var eid: int = enemy.get_instance_id()
	if _enemy_vel_cache.has(eid):
		return _enemy_vel_cache[eid] as Vector2
	return enemy.velocity


func _make_tactical_decision() -> void:
	_wants_to_fire = false
	_has_desired_angle = false
	_use_turn_override = false

	if _try_evade():
		return

	var enemies: Array[Tank] = _get_alive_enemies()
	if enemies.is_empty():
		_desired_move = 0.0
		current_state = State.NAVIGATE
		return

	if _try_launch_missile(enemies):
		return

	if _try_engage_direct(enemies):
		return

	if _try_engage_ricochet(enemies):
		return

	_navigate_maze(enemies)


func _try_launch_missile(enemies: Array[Tank]) -> bool:
	if _tank.special_weapon != &"missile" or not _tank.can_fire() or not is_instance_valid(_maze):
		return false
	var origin: Vector2 = _tank.global_position
	var nearest: Tank = null
	var nearest_dist: float = INF
	for e: Tank in enemies:
		var d: float = origin.distance_to(e.global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest = e
	if nearest == null or nearest_dist < 105.0 or nearest_dist > 540.0:
		return false

	var nav: PackedVector2Array = _maze.get_nav_path(origin, nearest.global_position)
	var aim_pt: Vector2 = nearest.global_position
	if nav.size() >= 2:
		aim_pt = nav[1] if origin.distance_to(nav[0]) < 48.0 else nav[0]
	var dir_to_aim: Vector2 = (aim_pt - origin).normalized()
	if _measure_wall_clearance(dir_to_aim, 52.0) < 42.0:
		return false

	_desired_angle = dir_to_aim.angle()
	_has_desired_angle = true
	_use_turn_override = false
	_desired_move = -0.35 if nearest_dist < 185.0 else 0.0
	_wants_to_fire = true
	current_state = State.ENGAGE_DIRECT
	return true


func _build_threat_cache() -> void:
	_threat_cache.clear()
	if not is_instance_valid(_tank) or not _tank.is_inside_tree():
		return
	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var max_scan: float = maxf(evade_radius, evade_ricochet_range) + 140.0
	var bullets: Array = _get_active_bullets()

	for item: Variant in bullets:
		if not (item is Bullet):
			continue
		var b: Bullet = item as Bullet
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		var speed_sq: float = b.velocity.length_squared()
		if speed_sq < 1.0:
			continue
		var d: float = b.global_position.distance_to(_tank.global_position)
		if d > max_scan:
			continue

		var horizon: float = evade_ttc
		if is_instance_valid(b.life_timer) and not b.life_timer.is_stopped():
			horizon = minf(horizon, b.life_timer.time_left)
		if horizon <= 0.05:
			continue

		var max_bounces: int = evade_max_bounces
		if b.projectile_kind == &"frag":
			var rem_bounces: int = maxi(0, b.frag_detonate_bounces - int(b.get("_bounce_count")) - 1)
			max_bounces = mini(max_bounces, rem_bounces)

		var segs: Array[Dictionary] = BallisticsHelper.trace_bullet_polyline(
			space_state,
			b.global_position,
			b.velocity,
			horizon,
			max_bounces,
			GameConfig.BULLET_RADIUS,
			GameConfig.LAYER_WALLS
		)
		if segs.is_empty():
			continue

		# Strip segment 0 if this bullet is our own fresh shot within self-grace window
		if b.owner_tank == _tank and float(b.get("_age")) < b.self_hit_grace_time + 0.04:
			if segs.size() <= 1:
				continue
			segs.remove_at(0)

		_threat_cache.append({"segs": segs, "is_laser": false})

	# Threat detection for enemies wielding aimed Laser beams
	if dodge_enemy_laser:
		var laser_thresh: float = GameConfig.TANK_RADIUS + 14.0
		for enemy: Tank in _get_alive_enemies():
			if enemy.special_weapon != &"laser":
				continue
			var l_fwd: Vector2 = Vector2.RIGHT.rotated(enemy.rotation)
			var l_orig: Vector2 = enemy._compute_safe_muzzle_position(enemy.muzzle.global_position)
			var l_res: Dictionary = enemy.compute_laser_path(l_orig, l_fwd, enemy.laser_max_bounces, enemy.laser_max_length)
			var l_pts: PackedVector2Array = l_res["points"] as PackedVector2Array
			if l_pts.size() < 2:
				continue
			var synthetic: Array[Dictionary] = []
			var hits_near_me: bool = false
			for i: int in range(l_pts.size() - 1):
				var p0: Vector2 = l_pts[i]
				var p1: Vector2 = l_pts[i + 1]
				if _point_to_segment_distance(_tank.global_position, p0, p1) <= laser_thresh:
					hits_near_me = true
				var slen: float = p0.distance_to(p1)
				if slen > 1.0:
					var s_dir: Vector2 = (p1 - p0) / slen
					synthetic.append({
						"p0": p0,
						"p1": p1 + s_dir * 36.0,
						"dir": s_dir,
						"t0": 0.0,
						"t1": 0.45,
						"speed": 0.0,
						"is_laser": true,
					})
			if hits_near_me and not synthetic.is_empty():
				_threat_cache.append({"segs": synthetic, "is_laser": true})


func _evaluate_rollout_min_clearance(move_cmd: float, turn_cmd: float, hit_margin: float) -> Dictionary:
	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var pos: Vector2 = _tank.global_position
	var rot: float = _tank.rotation
	var step_dt: float = 0.095
	var num_steps: int = 6
	var spd: float = _tank.forward_speed if move_cmd >= 0.0 else _tank.backward_speed

	var min_clear: float = INF
	var min_wall: float = INF
	var first_hit_time: float = INF

	for step: int in range(num_steps):
		var t0: float = float(step) * step_dt
		var t1: float = t0 + step_dt
		var next_rot: float = wrapf(rot + turn_cmd * _tank.turn_speed * step_dt, -PI, PI)
		var avg_rot: float = wrapf(rot + turn_cmd * _tank.turn_speed * step_dt * 0.5, -PI, PI)
		var next_pos: Vector2 = pos

		if absf(move_cmd) > 0.01:
			var vel_vec: Vector2 = Vector2.RIGHT.rotated(avg_rot) * (move_cmd * spd)
			var delta_p: Vector2 = vel_vec * step_dt
			var step_dist: float = delta_p.length()
			if step_dist > 0.5:
				var move_dir: Vector2 = delta_p / step_dist
				var wall_ray := PhysicsRayQueryParameters2D.create(
					pos,
					pos + move_dir * (step_dist + GameConfig.TANK_RADIUS + 4.0),
					GameConfig.LAYER_WALLS
				)
				wall_ray.hit_from_inside = false
				var w_hit: Dictionary = space_state.intersect_ray(wall_ray)
				if not w_hit.is_empty():
					var w_dist: float = pos.distance_to(w_hit["position"] as Vector2) - GameConfig.TANK_RADIUS - 2.0
					min_wall = minf(min_wall, w_dist)
					next_pos = pos + move_dir * maxf(0.0, minf(step_dist, w_dist))
				else:
					next_pos = pos + delta_p

		for threat: Dictionary in _threat_cache:
			var segs: Array[Dictionary] = threat["segs"] as Array[Dictionary]
			if bool(threat.get("is_laser", false)):
				for lseg: Dictionary in segs:
					var d_seg0: float = _point_to_segment_distance(pos, lseg["p0"] as Vector2, lseg["p1"] as Vector2)
					var d_seg1: float = _point_to_segment_distance(next_pos, lseg["p0"] as Vector2, lseg["p1"] as Vector2)
					# Laser fires soon: weight initial threat + escape clearance at step 2+
					var d_laser: float = d_seg0 if step == 0 else minf(d_seg0, d_seg1)
					if d_laser < min_clear:
						min_clear = d_laser
					if step == 0 and d_seg0 < hit_margin:
						first_hit_time = minf(first_hit_time, 0.05)
				continue

			var step_res: Dictionary = BallisticsHelper.min_distance_over_step(pos, next_pos, t0, t1, segs)
			var d: float = float(step_res["dist"])
			if d < min_clear:
				min_clear = d
			if d < hit_margin and float(step_res["t"]) < first_hit_time:
				first_hit_time = float(step_res["t"])

		pos = next_pos
		rot = next_rot

	return {
		"min_clear": min_clear,
		"first_hit_time": first_hit_time,
		"wall_penalty": 28.0 if min_wall < 6.0 else 0.0,
	}


func _try_evade() -> bool:
	_build_threat_cache()
	if _threat_cache.is_empty():
		return false

	var hit_margin: float = GameConfig.TANK_RADIUS + GameConfig.BULLET_RADIUS + 11.0
	var idle_eval: Dictionary = _evaluate_rollout_min_clearance(_desired_move, 0.0, hit_margin)
	if float(idle_eval["first_hit_time"]) >= INF * 0.5 and float(idle_eval["min_clear"]) > hit_margin + 12.0:
		return false

	var best_score: float = -INF
	var best_action: Vector2 = Vector2.ZERO
	for act: Vector2 in EVADE_ACTIONS:
		var ev: Dictionary = _evaluate_rollout_min_clearance(act.x, act.y, hit_margin)
		var survival: float = minf(float(ev["first_hit_time"]), 1.2)
		var clearance: float = minf(float(ev["min_clear"]), 140.0)
		var hyst: float = 4.0 if act.is_equal_approx(_last_evade_action) and _last_evade_action != Vector2.ZERO else 0.0
		var score: float = survival * 1000.0 + clearance - float(ev["wall_penalty"]) + hyst
		if score > best_score:
			best_score = score
			best_action = act

	_last_evade_action = best_action
	_desired_move = best_action.x
	_desired_turn_override = best_action.y
	_use_turn_override = true
	_has_desired_angle = false
	_wants_to_fire = false
	_committed_shot_active = false
	current_state = State.EVADE
	return true


func _is_move_safe(move_cmd: float) -> bool:
	if _threat_cache.is_empty() or absf(move_cmd) < 0.05:
		return true
	var spd: float = _tank.forward_speed if move_cmd >= 0.0 else _tank.backward_speed
	var fwd: Vector2 = Vector2.RIGHT.rotated(_tank.rotation)
	var p1: Vector2 = _tank.global_position + fwd * (move_cmd * spd * 0.28)
	var danger_r: float = GameConfig.TANK_RADIUS + GameConfig.BULLET_RADIUS + 9.0
	for threat: Dictionary in _threat_cache:
		var res: Dictionary = BallisticsHelper.min_distance_over_step(_tank.global_position, p1, 0.0, 0.28, threat["segs"] as Array[Dictionary])
		if float(res["dist"]) < danger_r:
			return false
	return true


func _try_engage_direct(enemies: Array[Tank]) -> bool:
	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var best_enemy: Tank = null
	var best_priority: float = INF
	var best_dist: float = INF
	var muzzle_len: float = _tank.muzzle.position.length() if is_instance_valid(_tank.muzzle) else 28.0
	var origin: Vector2 = _tank._compute_safe_muzzle_position(_tank.global_position + Vector2.RIGHT.rotated(_tank.rotation) * muzzle_len)

	for enemy: Tank in enemies:
		var d: float = _tank.global_position.distance_to(enemy.global_position)
		var ray := PhysicsRayQueryParameters2D.create(
			_tank.global_position,
			enemy.global_position,
			GameConfig.LAYER_WALLS
		)
		ray.hit_from_inside = false
		if not space_state.intersect_ray(ray).is_empty():
			continue

		var prio: float = d
		if enemy.has_shield:
			prio += 95.0
		if enemy.special_weapon == &"laser":
			prio -= 70.0
		if prio < best_priority:
			best_priority = prio
			best_dist = d
			best_enemy = enemy

	if best_enemy == null:
		return false

	_committed_shot_active = false
	if _jitter_timer <= 0.0:
		var jitter_rad: float = deg_to_rad(aim_jitter_deg)
		_current_jitter_rad = _rng.randf_range(-jitter_rad, jitter_rad)
		_jitter_timer = 0.45

	var aim_pos: Vector2 = best_enemy.global_position
	var proj_speed: float = 295.0 if _tank.special_weapon == &"frag" else _tank.bullet_speed
	if _tank.special_weapon != &"laser" and lead_factor > 0.01:
		var e_vel: Vector2 = _get_enemy_velocity(best_enemy)
		var t_hit: float = BallisticsHelper.solve_intercept_time(origin, best_enemy.global_position, e_vel, proj_speed, 0.95)
		var pred: Vector2 = BallisticsHelper.predict_target_position(
			space_state,
			best_enemy.global_position,
			e_vel,
			t_hit * lead_factor,
			GameConfig.LAYER_WALLS,
			GameConfig.TANK_RADIUS
		)
		var pred_ray := PhysicsRayQueryParameters2D.create(origin, pred, GameConfig.LAYER_WALLS)
		pred_ray.hit_from_inside = false
		if space_state.intersect_ray(pred_ray).is_empty() and BallisticsHelper.check_corner_clearance(
			space_state, origin, pred, GameConfig.BULLET_RADIUS, GameConfig.LAYER_WALLS
		):
			aim_pos = pred

	var fwd: Vector2 = Vector2.RIGHT.rotated(_tank.rotation)
	var mid_range_weave: bool = false
	if best_dist > preferred_range + 45.0:
		_desired_move = 0.85 if _measure_wall_clearance(fwd, 44.0) > 36.0 else 0.0
	elif best_dist < preferred_range - 45.0:
		_desired_move = -0.75 if _measure_wall_clearance(-fwd, 44.0) > 36.0 else 0.0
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

	if absf(_desired_move) > 0.1 and not _is_move_safe(_desired_move):
		_desired_move = 0.0 if not _is_move_safe(-_desired_move) else -_desired_move * 0.6

	var aim_offset: float = 0.0
	if mid_range_weave and (_fire_bonus_timer > 0.0 or not _tank.can_fire()):
		aim_offset = deg_to_rad(16.0) * _weave_dir

	var jitter: float = 0.0 if _tank.special_weapon == &"laser" else _current_jitter_rad
	_desired_angle = wrapf((aim_pos - origin).angle() + jitter + aim_offset, -PI, PI)
	_has_desired_angle = true
	_use_turn_override = false
	_wants_to_fire = true
	current_state = State.ENGAGE_DIRECT
	return true


func _try_engage_ricochet(enemies: Array[Tank]) -> bool:
	if _tank.special_weapon == &"missile":
		_committed_shot_active = false
		return false
	var has_special: bool = _tank.has_special_weapon()
	if not enable_ricochet or (not has_special and _tank.active_bullet_count >= max_burst_bullets):
		_committed_shot_active = false
		return false

	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var muzzle_len: float = _tank.muzzle.position.length() if is_instance_valid(_tank.muzzle) else 28.0
	var center_pos: Vector2 = _tank.global_position
	var is_laser: bool = _tank.special_weapon == &"laser"
	var is_frag: bool = _tank.special_weapon == &"frag"
	var proj_r: float = 0.0 if is_laser else GameConfig.BULLET_RADIUS
	var max_bounces: int = _tank.laser_max_bounces if is_laser else (1 if is_frag else max_bank_bounces)
	var max_path: float = _tank.laser_max_length if is_laser else ricochet_max_range * 1.35

	# Keep committed bank shot stable while rotating toward it
	if _committed_shot_active and _committed_shot_timer > 0.0:
		var target_alive: bool = false
		for e: Tank in enemies:
			if e.get_instance_id() == _committed_target_id:
				target_alive = true
				break
		if target_alive:
			var commit_origin: Vector2 = _tank._compute_safe_muzzle_position(center_pos + Vector2.RIGHT.rotated(_committed_shot_angle) * muzzle_len)
			var verify: Dictionary = BallisticsHelper.evaluate_shot_trajectory(
				space_state, commit_origin, _committed_shot_angle, _tank.get_rid(), center_pos,
				max_bounces, max_path, proj_r, GameConfig.LAYER_WALLS, GameConfig.LAYER_TANKS
			)
			if verify["hit_enemy"] != null and not bool(verify["self_danger"]):
				_desired_angle = _committed_shot_angle
				_has_desired_angle = true
				_use_turn_override = false
				_desired_move = 0.0
				_wants_to_fire = true
				current_state = State.ENGAGE_RICOCHET
				return true
		_committed_shot_active = false

	if not has_special and _rng.randf() > ricochet_check_chance:
		return false

	# Sort closest up to 2 enemies within ricochet range
	var sorted_enemies: Array[Tank] = []
	for e: Tank in enemies:
		if center_pos.distance_to(e.global_position) <= ricochet_max_range:
			sorted_enemies.append(e)
	if sorted_enemies.is_empty():
		return false
	sorted_enemies.sort_custom(func(a: Tank, b: Tank) -> bool:
		return center_pos.distance_squared_to(a.global_position) < center_pos.distance_squared_to(b.global_position)
	)
	if sorted_enemies.size() > 2:
		sorted_enemies = sorted_enemies.slice(0, 2)

	var best_score: float = INF
	var best_angle: float = 0.0
	var best_enemy: Tank = null
	var proj_speed: float = 295.0 if is_frag else _tank.bullet_speed

	for enemy: Tank in sorted_enemies:
		var cand_angles: Array[float] = []
		var mirror: PackedFloat32Array = BallisticsHelper.find_mirror_bank_angles(
			_maze, center_pos, enemy.global_position, mini(2, max_bounces), proj_r, max_path
		)
		for a: float in mirror:
			cand_angles.append(a)

		if enable_3bounce_sweep or is_laser or cand_angles.is_empty():
			var sweep_n: int = maxi(16, ricochet_sample_count)
			for i: int in range(sweep_n):
				cand_angles.append(wrapf((TAU * float(i)) / float(sweep_n), -PI, PI))

		for ang: float in cand_angles:
			var shot_origin: Vector2 = _tank._compute_safe_muzzle_position(center_pos + Vector2.RIGHT.rotated(ang) * muzzle_len)
			var eval: Dictionary = BallisticsHelper.evaluate_shot_trajectory(
				space_state, shot_origin, ang, _tank.get_rid(), center_pos,
				max_bounces, max_path, proj_r, GameConfig.LAYER_WALLS, GameConfig.LAYER_TANKS
			)
			if eval["hit_enemy"] == null or bool(eval["self_danger"]):
				continue

			var final_ang: float = ang
			var final_origin: Vector2 = shot_origin
			var final_eval: Dictionary = eval
			# Moving-target lead refinement on the found bank channel
			if not is_laser and lead_factor > 0.2:
				var e_vel: Vector2 = _get_enemy_velocity(enemy)
				if e_vel.length_squared() > 25.0:
					var t_flight: float = float(eval["total_dist"]) / maxf(proj_speed, 1.0)
					var pred: Vector2 = BallisticsHelper.predict_target_position(
						space_state, enemy.global_position, e_vel, t_flight * lead_factor * 0.85,
						GameConfig.LAYER_WALLS, GameConfig.TANK_RADIUS
					)
					var lead_mirrors: PackedFloat32Array = BallisticsHelper.find_mirror_bank_angles(
						_maze, center_pos, pred, mini(2, max_bounces), proj_r, max_path
					)
					for lm: float in lead_mirrors:
						if absf(angle_difference(lm, ang)) < 0.28:
							var lead_origin: Vector2 = _tank._compute_safe_muzzle_position(center_pos + Vector2.RIGHT.rotated(lm) * muzzle_len)
							var lead_eval: Dictionary = BallisticsHelper.evaluate_shot_trajectory(
								space_state, lead_origin, lm, _tank.get_rid(), center_pos,
								max_bounces, max_path, proj_r, GameConfig.LAYER_WALLS, GameConfig.LAYER_TANKS
							)
							if lead_eval["hit_enemy"] != null and not bool(lead_eval["self_danger"]):
								final_ang = lm
								final_origin = lead_origin
								final_eval = lead_eval
								break

			if not is_laser and float(final_eval["first_bounce_dist"]) > 40.0:
				var check_to: Vector2 = final_origin + Vector2.RIGHT.rotated(final_ang) * minf(120.0, float(final_eval["first_bounce_dist"]))
				if not BallisticsHelper.check_corner_clearance(space_state, final_origin, check_to, GameConfig.BULLET_RADIUS, GameConfig.LAYER_WALLS):
					continue

			var turn_cost: float = absf(wrapf(final_ang - _tank.rotation, -PI, PI)) * 42.0
			var sc: float = float(final_eval["total_dist"]) + float(final_eval["bounces"]) * 35.0 + turn_cost
			if sc < best_score:
				best_score = sc
				best_angle = final_ang
				best_enemy = final_eval["hit_enemy"] as Tank

	# Frag splash tactic around corners even without exact ray hit on enemy center
	if best_enemy == null and is_frag:
		var closest_e: Tank = sorted_enemies[0]
		for i: int in range(16):
			var ang: float = wrapf((TAU * float(i)) / 16.0, -PI, PI)
			var f_origin: Vector2 = _tank._compute_safe_muzzle_position(center_pos + Vector2.RIGHT.rotated(ang) * muzzle_len)
			var f_eval: Dictionary = BallisticsHelper.evaluate_shot_trajectory(
				space_state, f_origin, ang, _tank.get_rid(), center_pos,
				2, 420.0, GameConfig.BULLET_RADIUS, GameConfig.LAYER_WALLS, GameConfig.LAYER_TANKS
			)
			var end_p: Vector2 = f_eval["end_pos"] as Vector2
			if end_p.distance_to(closest_e.global_position) <= 135.0 and end_p.distance_to(center_pos) >= 120.0:
				var los_frag := PhysicsRayQueryParameters2D.create(end_p, closest_e.global_position, GameConfig.LAYER_WALLS)
				los_frag.hit_from_inside = false
				if space_state.intersect_ray(los_frag).is_empty():
					best_angle = ang
					best_enemy = closest_e
					break

	if best_enemy == null:
		return false

	_committed_shot_active = true
	_committed_shot_angle = best_angle
	_committed_shot_timer = 0.55
	_committed_target_id = best_enemy.get_instance_id()

	_desired_angle = best_angle
	_has_desired_angle = true
	_use_turn_override = false
	_desired_move = 0.0
	_wants_to_fire = true
	current_state = State.ENGAGE_RICOCHET
	return true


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
		_nav_repath_timer = 0.40
		var dest_pos: Vector2 = target_enemy.global_position

		# Pickup detour heuristic: collect nearby tactical crate if closer than direct chase
		if seek_pickup_enabled and _tank.is_inside_tree():
			var enemy_steps: int = _maze.get_nav_path(_tank.global_position, target_enemy.global_position).size()
			var pickup_pos: Vector2 = _find_worthwhile_pickup_pos(enemy_steps)
			if pickup_pos != Vector2.INF:
				dest_pos = pickup_pos

		if dest_pos == target_enemy.global_position and patrol_chance > 0.0 and best_dist > 380.0 and _rng.randf() < patrol_chance:
			var neighbor_cells: Array[Vector2i] = _maze.get_open_neighbors(_maze.world_to_cell(dest_pos))
			if not neighbor_cells.is_empty():
				dest_pos = _maze.cell_to_world(neighbor_cells[_rng.randi_range(0, neighbor_cells.size() - 1)])

		_nav_path = _maze.get_nav_path(_tank.global_position, dest_pos)
		_nav_index = 1 if _nav_path.size() > 1 else 0

	while _nav_index < _nav_path.size() - 1 and _tank.global_position.distance_to(_nav_path[_nav_index]) < 26.0:
		_nav_index += 1

	# String-pulling lookahead along A* waypoints when corridor clearance permits
	var waypoint: Vector2 = _nav_path[_nav_index] if _nav_index < _nav_path.size() else target_enemy.global_position
	if _nav_index < _nav_path.size():
		var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
		var look_max: int = mini(_nav_path.size() - 1, _nav_index + 3)
		for k: int in range(look_max, _nav_index, -1):
			var cand_wp: Vector2 = _nav_path[k]
			var ray_clear := PhysicsRayQueryParameters2D.create(_tank.global_position, cand_wp, GameConfig.LAYER_WALLS)
			ray_clear.hit_from_inside = false
			if space_state.intersect_ray(ray_clear).is_empty() and BallisticsHelper.check_corner_clearance(
				space_state, _tank.global_position, cand_wp, GameConfig.TANK_RADIUS + 3.0, GameConfig.LAYER_WALLS
			):
				waypoint = cand_wp
				break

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
	_use_turn_override = false

	var angle_err: float = absf(wrapf(_desired_angle - _tank.rotation, -PI, PI))
	if angle_err < 0.55:
		_desired_move = 1.0 if _is_move_safe(1.0) else 0.0
	elif angle_err < 1.15:
		_desired_move = 0.55 if _is_move_safe(0.55) else 0.0
	else:
		_desired_move = 0.0


func _find_worthwhile_pickup_pos(enemy_steps: int) -> Vector2:
	if _maze == null:
		return Vector2.INF
	var pickups: Array = get_tree().get_nodes_in_group(GameConfig.GROUP_PICKUPS)
	if pickups.is_empty():
		return Vector2.INF

	var best_pos: Vector2 = Vector2.INF
	var best_score: float = INF
	for item: Variant in pickups:
		if not is_instance_valid(item) or not (item is Pickup):
			continue
		var p: Pickup = item as Pickup
		if p.is_queued_for_deletion():
			continue
		var useful: bool = false
		if p.pickup_type == &"shield" and not _tank.has_shield:
			useful = true
		elif (p.pickup_type == &"laser" or p.pickup_type == &"frag" or p.pickup_type == &"missile") and not _tank.has_special_weapon():
			useful = true
		if not useful:
			continue

		var path: PackedVector2Array = _maze.get_nav_path(_tank.global_position, p.global_position)
		if path.is_empty():
			continue
		var steps: int = path.size()
		if steps <= 6 and (enemy_steps <= 0 or steps <= enemy_steps + 2):
			var score: float = float(steps) - (1.2 if p.pickup_type == &"laser" or p.pickup_type == &"shield" or p.pickup_type == &"missile" else 0.5)
			if score < best_score:
				best_score = score
				best_pos = p.global_position
	return best_pos


func _is_shot_safe(forward: Vector2) -> bool:
	if _tank.special_weapon == &"missile":
		return _measure_wall_clearance(forward, 44.0) >= 38.0
	var space_state: PhysicsDirectSpaceState2D = _tank.get_world_2d().direct_space_state
	var origin: Vector2 = _tank._compute_safe_muzzle_position(_tank.muzzle.global_position)
	var is_laser: bool = _tank.special_weapon == &"laser"
	var proj_r: float = 0.0 if is_laser else GameConfig.BULLET_RADIUS
	var eval: Dictionary = BallisticsHelper.evaluate_shot_trajectory(
		space_state,
		origin,
		forward.angle(),
		_tank.get_rid(),
		_tank.global_position,
		2,
		320.0,
		proj_r,
		GameConfig.LAYER_WALLS,
		GameConfig.LAYER_TANKS
	)
	if bool(eval["self_danger"]):
		return false
	if _tank.special_weapon == &"frag" and float(eval["first_bounce_dist"]) < 54.0 and eval["hit_enemy"] == null:
		return false
	return true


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
	return _tank.global_position.distance_to(hit["position"] as Vector2)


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


func _point_to_segment_distance(point: Vector2, seg_a: Vector2, seg_b: Vector2) -> float:
	var ab: Vector2 = seg_b - seg_a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.001:
		return point.distance_to(seg_a)
	var t: float = clampf((point - seg_a).dot(ab) / len_sq, 0.0, 1.0)
	return point.distance_to(seg_a + ab * t)
