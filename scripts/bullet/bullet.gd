class_name Bullet
extends CharacterBody2D
## Ricochet projectile with wall-corner bounces, drop shadow, owner rim ring, and tapered trail.

signal bounced(hit_position: Vector2, normal: Vector2)
signal hit_tank(tank: Node2D, hit_position: Vector2)
signal timed_out(world_pos: Vector2)
signal bullet_expired(bullet: Bullet)
signal frag_detonated(world_pos: Vector2, normal: Vector2, owner_ref: Node2D, p_owner_id: int, tint: Color)

@export var speed: float = 340.0
@export var lifetime: float = 8.0:
	set(value):
		lifetime = maxf(value, 0.05)
		if is_node_ready() and is_instance_valid(life_timer):
			life_timer.wait_time = lifetime
			life_timer.start(lifetime)
@export var self_hit_grace_time: float = 0.12
@export var blink_before_expire: float = 1.0
@export var blink_frequency: float = 12.0
@export var max_bounces_per_step: int = 4
@export var frag_detonate_bounces: int = 2
@export var missile_turn_speed: float = 6.4
@export var missile_repath_interval: float = 0.14

@export_group("Visuals")
@export var use_sprite_art: bool = true:
	set(value):
		use_sprite_art = value
		if is_node_ready():
			_refresh_visual_mode()
@export var sprite_texture_path: String = "res://assets/art/projectiles/bullet.png":
	set(value):
		sprite_texture_path = value
		if is_node_ready():
			_refresh_visual_mode()
@export var trail_max_points: int = 10
@export var shadow_offset: Vector2 = Vector2(3.0, 4.5)

var owner_tank: Node2D = null
var owner_id: int = -1
var projectile_kind: StringName = &"normal"
var counts_toward_ammo: bool = true

var _age: float = 0.0
var _owner_exception_active: bool = false
var _is_destroyed: bool = false
var _frag_exploded: bool = false
var _bounce_count: int = 0
var _base_sprite_scale: Vector2 = Vector2(0.46, 0.46)
var _trail_width: float = 5.4
var _trail_tint: Color = Color(1.0, 0.92, 0.72)
var _homing_maze: MazeGenerator = null
var _homing_tanks: Node2D = null
var _homing_target: Tank = null
var _homing_waypoints: PackedVector2Array = PackedVector2Array()
var _repath_timer: float = 0.0
var _chasing_owner: bool = false

@onready var visual: Polygon2D = $Visual
@onready var sprite: Sprite2D = $Sprite
@onready var shadow: Sprite2D = $Shadow
@onready var owner_ring: Line2D = $OwnerRing
@onready var trail: Line2D = $Trail
@onready var life_timer: Timer = $LifeTimer


func _ready() -> void:
	add_to_group(GameConfig.GROUP_BULLETS)
	motion_mode = MOTION_MODE_FLOATING
	_build_owner_ring()
	_configure_trail()
	_refresh_visual_mode()
	_apply_tint_visuals()
	_apply_owner_exception()
	_update_shadow_transform()
	life_timer.timeout.connect(_on_life_timer_timeout)
	life_timer.wait_time = lifetime
	life_timer.one_shot = true
	life_timer.start(lifetime)


## Configures specialized projectile behavior and visuals (&"normal", &"frag", &"shrapnel", &"missile").
func configure_variant(kind: StringName) -> void:
	projectile_kind = kind
	match kind:
		&"frag":
			counts_toward_ammo = false
			speed = 295.0
			lifetime = 1.65
			blink_before_expire = 0.45
			_base_sprite_scale = Vector2(0.44, 0.44)
			_trail_width = 6.5
			trail_max_points = 10
			sprite_texture_path = GameConfig.TEXTURE_PROJ_FRAG
		&"shrapnel":
			counts_toward_ammo = false
			speed = 410.0
			lifetime = 1.45
			blink_before_expire = 0.35
			self_hit_grace_time = 0.08
			_base_sprite_scale = Vector2(0.30, 0.30)
			_trail_width = 3.2
			trail_max_points = 8
			sprite_texture_path = GameConfig.TEXTURE_BULLET
		&"missile":
			counts_toward_ammo = false
			speed = 238.0
			lifetime = 6.0
			blink_before_expire = 1.0
			self_hit_grace_time = 0.35
			_base_sprite_scale = Vector2(0.56, 0.56)
			_trail_width = 6.4
			trail_max_points = 14
			sprite_texture_path = GameConfig.TEXTURE_PROJ_MISSILE
		_:
			projectile_kind = &"normal"
			counts_toward_ammo = true
			_base_sprite_scale = Vector2(0.46, 0.46)
			_trail_width = 5.4
			trail_max_points = 10
			sprite_texture_path = GameConfig.TEXTURE_BULLET
	if is_instance_valid(trail):
		trail.width = _trail_width
	if is_node_ready():
		_refresh_visual_mode()


## Binds maze AStar2D and active tanks container for homing missile navigation.
func setup_homing(maze: MazeGenerator, tanks_container: Node2D) -> void:
	_homing_maze = maze
	_homing_tanks = tanks_container
	_homing_target = null
	_homing_waypoints = PackedVector2Array()
	_repath_timer = 0.0
	_chasing_owner = false


func get_homing_target() -> Tank:
	return _homing_target


func is_chasing_owner() -> bool:
	return _chasing_owner


func get_age() -> float:
	return _age


func get_bounce_count() -> int:
	return _bounce_count


## Destroys the projectile prematurely (e.g. missile shot down or hitting a barrel).
func detonate_early() -> void:
	_destroy()


## Clears trail history right after instant portal teleportation to prevent cross-screen streaks.
func reset_trail_after_teleport() -> void:
	_reset_trail()
	_update_shadow_transform()
	if projectile_kind == &"missile":
		_repath_timer = 0.0


## Deflects velocity slightly under lateral mountain wind while preserving speed magnitude.
func apply_wind_impulse(wind_accel: Vector2, delta: float) -> void:
	if _is_destroyed or delta <= 0.0 or velocity.length_squared() <= 0.01:
		return
	var target_speed: float = velocity.length()
	var deflected: Vector2 = velocity + wind_accel * delta
	if deflected.length_squared() > 0.01:
		velocity = deflected.normalized() * target_speed
		rotation = velocity.angle()


## Initializes bullet velocity, facing, owner grace exception, and faction trail tint.
func setup(
	p_direction: Vector2,
	p_owner: Node2D,
	p_speed: float = -1.0,
	p_tint: Color = Color(1.0, 0.92, 0.72)
) -> void:
	owner_tank = p_owner
	owner_id = (p_owner as Tank).tank_id if p_owner is Tank else -1
	if p_speed > 0.0:
		speed = p_speed
	_trail_tint = p_tint
	var dir: Vector2 = p_direction.normalized() if p_direction.length_squared() > 0.0001 else Vector2.RIGHT
	velocity = dir * speed
	rotation = dir.angle()
	_apply_owner_exception()
	if is_node_ready():
		_apply_tint_visuals()
		_reset_trail()
		_update_shadow_transform()


func _build_owner_ring() -> void:
	if not is_instance_valid(owner_ring):
		return
	var pts := PackedVector2Array()
	for i: int in range(16):
		var a: float = TAU * float(i) / 16.0
		pts.append(Vector2(cos(a), sin(a)) * 6.0)
	owner_ring.points = pts


func _configure_trail() -> void:
	if not is_instance_valid(trail):
		return
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.0))
	curve.add_point(Vector2(1.0, 1.0))
	trail.width = _trail_width
	trail.width_curve = curve
	trail.clear_points()


func _apply_tint_visuals() -> void:
	if is_instance_valid(owner_ring):
		owner_ring.default_color = Color(_trail_tint.r, _trail_tint.g, _trail_tint.b, 0.48)
	if is_instance_valid(trail):
		var grad := Gradient.new()
		grad.set_color(0, Color(_trail_tint.r, _trail_tint.g, _trail_tint.b, 0.0))
		grad.set_color(1, Color(_trail_tint.r, _trail_tint.g, _trail_tint.b, 0.55))
		trail.gradient = grad


func _reset_trail() -> void:
	if is_instance_valid(trail):
		trail.clear_points()
		trail.add_point(global_position)


func _append_trail_point(pt: Vector2) -> void:
	if not is_instance_valid(trail):
		return
	if trail.get_point_count() == 0 or trail.get_point_position(trail.get_point_count() - 1).distance_squared_to(pt) > 0.5:
		trail.add_point(pt)
		while trail.get_point_count() > trail_max_points:
			trail.remove_point(0)


func _update_shadow_transform() -> void:
	if is_instance_valid(shadow) and shadow.visible:
		shadow.global_position = global_position + shadow_offset
		shadow.global_rotation = global_rotation


func _refresh_visual_mode() -> void:
	if not is_node_ready():
		return
	var loaded_tex: Texture2D = null
	if use_sprite_art and not sprite_texture_path.is_empty() and ResourceLoader.exists(sprite_texture_path):
		loaded_tex = ResourceLoader.load(sprite_texture_path) as Texture2D

	var show_sprite: bool = loaded_tex != null
	if show_sprite:
		sprite.texture = loaded_tex
		sprite.scale = _base_sprite_scale
		if is_instance_valid(shadow):
			shadow.texture = loaded_tex
			shadow.scale = _base_sprite_scale
	sprite.visible = show_sprite
	if is_instance_valid(shadow):
		shadow.visible = show_sprite
		_update_shadow_transform()
	visual.visible = not show_sprite


func _physics_process(delta: float) -> void:
	if _is_destroyed:
		return

	_age += delta
	if _owner_exception_active and _age >= self_hit_grace_time:
		_clear_owner_exception()
		if projectile_kind == &"missile":
			_repath_timer = 0.0

	if projectile_kind == &"missile":
		_update_missile_homing(delta)

	_update_expire_blink()

	var motion: Vector2 = velocity * delta
	var bounces_this_step: int = 0
	while bounces_this_step < max_bounces_per_step and motion.length_squared() > 0.0001:
		var collision: KinematicCollision2D = move_and_collide(motion)
		if collision == null:
			break

		var collider: Object = collision.get_collider()
		if collider is Node2D:
			var collider_node: Node2D = collider as Node2D
			if collider_node.is_in_group(GameConfig.GROUP_TANKS) and collider_node.has_method("die"):
				if collider_node == owner_tank and _age < self_hit_grace_time:
					break
				var target_alive: bool = bool(collider_node.get("is_alive"))
				if target_alive:
					if collider_node.has_method("take_hit"):
						collider_node.call("take_hit", owner_id, _bounce_count, projectile_kind)
					else:
						collider_node.call("die", owner_id)
					hit_tank.emit(collider_node, collision.get_position())
				if projectile_kind == &"frag":
					_detonate_frag(collision.get_position(), collision.get_normal())
				_destroy()
				return

		var normal: Vector2 = collision.get_normal()
		_bounce_count += 1
		if projectile_kind == &"frag" and _bounce_count >= frag_detonate_bounces:
			_detonate_frag(collision.get_position(), normal)
			_destroy()
			return
		velocity = velocity.bounce(normal)
		if velocity.length_squared() > 0.0001:
			velocity = velocity.normalized() * speed
		rotation = velocity.angle()
		if projectile_kind == &"missile":
			_repath_timer = 0.0
		_append_trail_point(collision.get_position())
		bounced.emit(collision.get_position(), normal)
		motion = collision.get_remainder().bounce(normal)
		bounces_this_step += 1

	_append_trail_point(global_position)
	_update_shadow_transform()


func _update_missile_homing(delta: float) -> void:
	if not is_instance_valid(_homing_tanks):
		return
	_repath_timer -= delta
	var target_invalid: bool = not is_instance_valid(_homing_target) or not _homing_target.is_alive or _homing_target.is_queued_for_deletion()
	if _repath_timer <= 0.0 or target_invalid:
		_repath_timer = missile_repath_interval
		_acquire_nearest_missile_target()

	if is_instance_valid(owner_ring):
		if _chasing_owner:
			var warn_pulse: float = 0.55 + 0.40 * (0.5 + 0.5 * sin(_age * 24.0))
			owner_ring.default_color = Color(1.0, 0.18, 0.22, warn_pulse)
			owner_ring.scale = Vector2(1.45, 1.45)
		else:
			owner_ring.default_color = Color(_trail_tint.r, _trail_tint.g, _trail_tint.b, 0.55)
			owner_ring.scale = Vector2(1.15, 1.15)

	if not is_instance_valid(_homing_target) or not _homing_target.is_alive:
		return

	var steer_pos: Vector2 = _homing_target.global_position
	var direct_clear: bool = _has_missile_corridor_los(global_position, steer_pos, 7.0)
	if not direct_clear and _homing_waypoints.size() >= 2:
		steer_pos = _pick_missile_waypoint()

	var to_steer: Vector2 = steer_pos - global_position
	if to_steer.length_squared() < 1.0:
		return
	var desired_ang: float = to_steer.angle()
	var cur_ang: float = velocity.angle() if velocity.length_squared() > 0.01 else rotation
	var diff: float = wrapf(desired_ang - cur_ang, -PI, PI)
	var max_step: float = missile_turn_speed * delta
	var next_ang: float = wrapf(cur_ang + clampf(diff, -max_step, max_step), -PI, PI)
	velocity = Vector2.RIGHT.rotated(next_ang) * speed
	rotation = next_ang


func _acquire_nearest_missile_target() -> void:
	var best_tank: Tank = null
	var best_dist: float = INF
	var best_path := PackedVector2Array()
	var allow_owner: bool = _age >= self_hit_grace_time

	for child: Node in _homing_tanks.get_children():
		if not (child is Tank):
			continue
		var candidate: Tank = child as Tank
		if not is_instance_valid(candidate) or not candidate.is_alive or candidate.is_queued_for_deletion():
			continue
		if candidate == owner_tank and not allow_owner:
			continue

		var dist: float = global_position.distance_to(candidate.global_position)
		var path := PackedVector2Array()
		if not _has_missile_corridor_los(global_position, candidate.global_position, 5.0) and is_instance_valid(_homing_maze):
			path = _homing_maze.get_nav_path(global_position, candidate.global_position)
			if path.size() >= 2:
				dist = _compute_path_distance(global_position, path, candidate.global_position)

		if dist < best_dist:
			best_dist = dist
			best_tank = candidate
			best_path = path

	_homing_target = best_tank
	_homing_waypoints = best_path
	_chasing_owner = (best_tank != null and best_tank == owner_tank)


func _pick_missile_waypoint() -> Vector2:
	var count: int = _homing_waypoints.size()
	if count == 0:
		return _homing_target.global_position
	# Advance to the furthest nearby waypoint that has clean wall-free corridor LOS
	var max_look: int = mini(count - 1, 3)
	for i: int in range(max_look, 0, -1):
		var wp: Vector2 = _homing_waypoints[i]
		if _has_missile_corridor_los(global_position, wp, 6.5):
			return wp
	for i: int in range(count):
		var wp: Vector2 = _homing_waypoints[i]
		if global_position.distance_to(wp) > 26.0:
			return wp
	return _homing_target.global_position


func _compute_path_distance(start_pos: Vector2, path: PackedVector2Array, end_pos: Vector2) -> float:
	if path.is_empty():
		return start_pos.distance_to(end_pos)
	var first_idx: int = 1 if path.size() >= 2 and start_pos.distance_to(path[0]) < 56.0 else 0
	var total: float = start_pos.distance_to(path[first_idx])
	for i: int in range(first_idx, path.size() - 1):
		total += path[i].distance_to(path[i + 1])
	total += path[path.size() - 1].distance_to(end_pos)
	return total


func _has_missile_corridor_los(from_pos: Vector2, to_pos: Vector2, half_width: float) -> bool:
	var diff: Vector2 = to_pos - from_pos
	var dist_sq: float = diff.length_squared()
	if dist_sq < 9.0:
		return true
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space_state == null:
		return true
	var perp: Vector2 = Vector2(-diff.y, diff.x).normalized() * half_width
	var offsets: Array[Vector2] = [Vector2.ZERO, perp, -perp]
	for off: Vector2 in offsets:
		var q := PhysicsRayQueryParameters2D.create(from_pos + off, to_pos + off, GameConfig.LAYER_WALLS)
		q.collide_with_bodies = true
		q.collide_with_areas = false
		if not space_state.intersect_ray(q).is_empty():
			return false
	return true


func _apply_owner_exception() -> void:
	if not _owner_exception_active and is_instance_valid(owner_tank) and owner_tank is CollisionObject2D:
		add_collision_exception_with(owner_tank)
		_owner_exception_active = true


func _clear_owner_exception() -> void:
	if _owner_exception_active:
		if is_instance_valid(owner_tank) and owner_tank is CollisionObject2D:
			remove_collision_exception_with(owner_tank)
		_owner_exception_active = false


func _update_expire_blink() -> void:
	var target_modulate: Color = Color.WHITE
	var sprite_scale: Vector2 = _base_sprite_scale
	var poly_scale := Vector2.ONE
	if blink_before_expire > 0.0 and not life_timer.is_stopped() and life_timer.time_left <= blink_before_expire:
		var pulse_on: bool = sin(life_timer.time_left * TAU * blink_frequency) >= 0.0
		if not pulse_on:
			target_modulate = Color(1.0, 0.55, 0.45, 0.28)
		else:
			sprite_scale = _base_sprite_scale * 1.2
			poly_scale = Vector2(1.2, 1.2)
	if is_instance_valid(visual):
		visual.modulate = target_modulate
		visual.scale = poly_scale
	if is_instance_valid(sprite):
		sprite.modulate = target_modulate
		sprite.scale = sprite_scale


func _on_life_timer_timeout() -> void:
	if projectile_kind == &"frag":
		_detonate_frag(global_position, Vector2.ZERO)
	else:
		timed_out.emit(global_position)
	_destroy()


func _detonate_frag(pos: Vector2, normal: Vector2) -> void:
	if _frag_exploded:
		return
	_frag_exploded = true
	frag_detonated.emit(pos, normal, owner_tank, owner_id, _trail_tint)


func _destroy() -> void:
	if _is_destroyed:
		return
	_is_destroyed = true
	if is_instance_valid(life_timer):
		life_timer.stop()
	bullet_expired.emit(self)
	queue_free()
