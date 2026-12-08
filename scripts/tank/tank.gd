class_name Tank
extends CharacterBody2D
## Tank body handling physics movement, rotation, firing limits, shadows, beacons, and destruction.

signal fired(bullet: Bullet, safe_spawn_pos: Vector2)
signal laser_fired(beam_points: PackedVector2Array, bounce_points: Array, safe_spawn_pos: Vector2)
signal active_bullets_changed(current: int, maximum: int)
signal equipment_changed(weapon_type: StringName, has_shield: bool)
signal shield_broken(world_pos: Vector2)
signal tank_destroyed(tank: Tank)
signal track_stamped(world_pos: Vector2, angle: float)

@export var tank_id: int = 0
@export var display_name: String = "P1"
@export var team_color: Color = Color("#2D7FF9"):
	set(value):
		team_color = value
		if is_node_ready():
			apply_team_color(team_color)

@export_group("Visuals")
@export var use_sprite_art: bool = true:
	set(value):
		use_sprite_art = value
		if is_node_ready():
			_refresh_visual_mode()
@export var sprite_texture_path: String = "res://assets/art/tanks/tank_blue.png":
	set(value):
		sprite_texture_path = value
		if is_node_ready():
			_refresh_visual_mode()

@export_group("Movement")
@export var forward_speed: float = 185.0
@export var backward_speed: float = 125.0
@export var turn_speed: float = 3.6
@export var ice_accel: float = 460.0
@export var ice_decel: float = 225.0
@export var ice_turn_inertia: float = 8.5

@export_group("Combat")
@export var max_active_bullets: int = 5
@export var fire_cooldown: float = 0.22
@export var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")
@export var bullet_speed: float = 340.0
@export var bullet_spawn_radius: float = 4.5
@export var bullet_spawn_margin: float = 1.0

@export_group("Special Weapons")
@export var laser_max_bounces: int = 3
@export var laser_max_length: float = 960.0
@export var shield_break_invuln_time: float = 0.18

@export_group("Feedback")
@export var recoil_visual_distance: float = 5.5
@export var recoil_recover_speed: float = 28.0
@export var recoil_kick_speed: float = 42.0
@export var recoil_squash_scale: Vector2 = Vector2(0.88, 1.09)
@export var shadow_offset: Vector2 = Vector2(4.0, 6.0)
@export var track_stamp_interval: float = 14.0

var move_input: float = 0.0
var turn_input: float = 0.0
var is_alive: bool = true
var last_killer_id: int = -1
var last_kill_bounces: int = 0
var last_kill_source: StringName = &""
var active_bullet_count: int = 0
var bullets_container: Node = null
var special_weapon: StringName = &""
var has_shield: bool = false
var ice_drift_enabled: bool = false
var speed_multiplier: float = 1.0
var fire_cooldown_multiplier: float = 1.0
var bullet_speed_multiplier: float = 1.0

var _bullet_cast_shape: CircleShape2D = null
var _recoil_visual_offset: float = 0.0
var _recoil_velocity: Vector2 = Vector2.ZERO
var _drive_velocity: Vector2 = Vector2.ZERO
var _angular_velocity: float = 0.0
var _player_ring_color: Color = Color("#5EA2FF")
var _track_dist_accum: float = 0.0
var _prev_pos: Vector2 = Vector2.ZERO
var _ring_pulse_time: float = 0.0
var _beacon_node: Node2D = null
var _shield_invuln_timer: float = 0.0
var _shield_visual: Node2D = null
var _shield_ring: Node2D = null
var _laser_sight: Node2D = null
var _laser_preview_points: PackedVector2Array = PackedVector2Array()
var _laser_preview_hits_tank: bool = false

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var shadow: Sprite2D = $Shadow
@onready var player_ring: Node2D = $PlayerRing
@onready var visuals: Node2D = $Visuals
@onready var body_polygon: Polygon2D = $Visuals/BodyPolygon
@onready var turret_polygon: Polygon2D = $Visuals/TurretPolygon
@onready var color_badge: Polygon2D = $Visuals/ColorBadge
@onready var sprite: Sprite2D = $Visuals/Sprite
@onready var muzzle: Marker2D = $Muzzle
@onready var fire_cooldown_timer: Timer = $FireCooldownTimer
@onready var controller_slot: Node = $ControllerSlot


func _ready() -> void:
	add_to_group(GameConfig.GROUP_TANKS)
	motion_mode = MOTION_MODE_FLOATING
	_bullet_cast_shape = CircleShape2D.new()
	_bullet_cast_shape.radius = bullet_spawn_radius + bullet_spawn_margin
	fire_cooldown_timer.one_shot = true
	fire_cooldown_timer.wait_time = fire_cooldown
	_prev_pos = global_position
	_build_player_ring()
	_build_shield_visual()
	_build_laser_sight()
	apply_team_color(team_color)
	_refresh_visual_mode()
	_update_shadow_transform()
	active_bullets_changed.emit(active_bullet_count, max_active_bullets)
	equipment_changed.emit(special_weapon, has_shield)


func _physics_process(delta: float) -> void:
	if not is_alive:
		return

	var current_speed: float = (forward_speed if move_input >= 0.0 else backward_speed) * speed_multiplier
	if ice_drift_enabled:
		var target_ang_vel: float = turn_input * turn_speed
		_angular_velocity = lerpf(_angular_velocity, target_ang_vel, minf(1.0, delta * ice_turn_inertia))
		rotation = wrapf(rotation + _angular_velocity * delta, -PI, PI)
		var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
		var target_vel: Vector2 = forward * (move_input * current_speed)
		var rate: float = ice_accel if absf(move_input) > 0.01 else ice_decel
		_drive_velocity = _drive_velocity.move_toward(target_vel, rate * delta)
		velocity = _drive_velocity + _recoil_velocity
	else:
		rotation = wrapf(rotation + turn_input * turn_speed * delta, -PI, PI)
		var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
		_drive_velocity = forward * (move_input * current_speed)
		_angular_velocity = turn_input * turn_speed
		velocity = _drive_velocity + _recoil_velocity
	move_and_slide()
	if ice_drift_enabled:
		_drive_velocity = velocity - _recoil_velocity

	_recoil_velocity = _recoil_velocity.move_toward(Vector2.ZERO, recoil_kick_speed * 11.0 * delta)
	if _recoil_visual_offset > 0.0:
		_recoil_visual_offset = lerpf(_recoil_visual_offset, 0.0, minf(1.0, delta * recoil_recover_speed))
		if _recoil_visual_offset < 0.05:
			_recoil_visual_offset = 0.0
		visuals.position = Vector2(-_recoil_visual_offset, 0.0)

	if visuals.scale != Vector2.ONE:
		visuals.scale = visuals.scale.lerp(Vector2.ONE, minf(1.0, delta * recoil_recover_speed))
		if visuals.scale.distance_squared_to(Vector2.ONE) < 0.0002:
			visuals.scale = Vector2.ONE

	_update_shadow_transform()
	_shield_invuln_timer = maxf(0.0, _shield_invuln_timer - delta)

	if has_shield and is_instance_valid(_shield_visual) and _shield_visual.visible:
		if is_instance_valid(_shield_ring):
			_shield_ring.rotation = wrapf(_shield_ring.rotation - 1.4 * delta, -PI, PI)

	if special_weapon == &"laser" and is_instance_valid(_laser_sight):
		var forward_vec: Vector2 = Vector2.RIGHT.rotated(rotation)
		var origin_pt: Vector2 = _compute_safe_muzzle_position(muzzle.global_position)
		var aim_res: Dictionary = compute_laser_path(origin_pt, forward_vec, laser_max_bounces, laser_max_length)
		_laser_preview_points = aim_res["points"] as PackedVector2Array
		_laser_preview_hits_tank = aim_res["hit_tank"] != null
		_laser_sight.visible = true
		_laser_sight.queue_redraw()
	elif is_instance_valid(_laser_sight) and _laser_sight.visible:
		_laser_sight.visible = false

	if is_instance_valid(player_ring) and player_ring.visible:
		_ring_pulse_time += delta
		player_ring.rotation = wrapf(player_ring.rotation + 0.9 * delta, -PI, PI)
		player_ring.modulate.a = 0.47 + 0.15 * sin(_ring_pulse_time * 4.5)

	if is_instance_valid(_beacon_node):
		_beacon_node.global_position = global_position + Vector2(0.0, -36.0)

	var step_dist: float = global_position.distance_to(_prev_pos)
	_prev_pos = global_position
	if step_dist > 0.05 and track_stamp_interval > 0.0:
		_track_dist_accum += step_dist
		if _track_dist_accum >= track_stamp_interval:
			_track_dist_accum = fmod(_track_dist_accum, track_stamp_interval)
			track_stamped.emit(global_position, rotation)


func _build_player_ring() -> void:
	if not is_instance_valid(player_ring):
		return
	for child: Node in player_ring.get_children():
		player_ring.remove_child(child)
		child.queue_free()

	var seg_count: int = 8
	var arc_span: float = deg_to_rad(26.0)
	var radius: float = 25.5
	for i: int in range(seg_count):
		var start_ang: float = TAU * float(i) / float(seg_count)
		var arc := Line2D.new()
		arc.width = 2.2
		arc.default_color = _player_ring_color
		arc.begin_cap_mode = Line2D.LINE_CAP_ROUND
		arc.end_cap_mode = Line2D.LINE_CAP_ROUND
		var pts := PackedVector2Array()
		for k: int in range(5):
			var a: float = start_ang + arc_span * float(k) / 4.0
			pts.append(Vector2(cos(a), sin(a)) * radius)
		arc.points = pts
		player_ring.add_child(arc)


func _update_shadow_transform() -> void:
	if is_instance_valid(shadow) and shadow.visible and is_instance_valid(sprite):
		shadow.global_position = sprite.global_position + shadow_offset
		shadow.global_rotation = global_rotation


## Updates whitebox polygons to match the assigned faction color.
func apply_team_color(color: Color) -> void:
	if not is_node_ready():
		return
	body_polygon.color = color
	turret_polygon.color = color.darkened(0.18)
	color_badge.color = color.lightened(0.35)


## Sets both faction color (whitebox fallback) and PNG sprite path.
func set_faction_visual(color: Color, texture_path: String = "") -> void:
	team_color = color
	if not texture_path.is_empty():
		sprite_texture_path = texture_path
	if is_node_ready():
		apply_team_color(team_color)
		_refresh_visual_mode()


## Enables or disables Christmas ice micro-drift inertia on movement and steering.
func set_ice_drift(enabled: bool) -> void:
	ice_drift_enabled = enabled
	if not enabled:
		_drive_velocity = Vector2.ZERO
		_angular_velocity = 0.0


## Applies or clears Sudden Death firing cooldown and projectile speed multipliers.
func set_sudden_death(enabled: bool, cd_scale: float = 0.5, spd_scale: float = 1.3) -> void:
	fire_cooldown_multiplier = clampf(cd_scale, 0.1, 2.0) if enabled else 1.0
	bullet_speed_multiplier = clampf(spd_scale, 0.5, 3.0) if enabled else 1.0


## Resets tread-mark distance tracking after instant teleportation so marks do not streak.
func reset_track_origin() -> void:
	_prev_pos = global_position
	_track_dist_accum = 0.0


## Toggles the rotating dashed locating ring around a human player tank.
func set_player_indicator(enabled: bool, ring_color: Color = Color("#5EA2FF")) -> void:
	_player_ring_color = ring_color
	if is_instance_valid(player_ring):
		for child: Node in player_ring.get_children():
			if child is Line2D:
				(child as Line2D).default_color = _player_ring_color
		player_ring.visible = enabled


## Shows a non-rotating floating spawn beacon tag above the tank for quick opening identification.
func show_spawn_beacon(tag_text: String = "P1", duration: float = 1.6, accent_color: Color = Color("#5EA2FF")) -> void:
	if is_instance_valid(_beacon_node):
		_beacon_node.queue_free()
		_beacon_node = null

	var beacon := Node2D.new()
	beacon.name = "SpawnBeacon"
	beacon.top_level = true
	beacon.z_as_relative = false
	beacon.z_index = 8
	add_child(beacon)
	beacon.global_position = global_position + Vector2(0.0, -36.0)
	_beacon_node = beacon

	var bg := Polygon2D.new()
	bg.color = Color(0.09, 0.12, 0.17, 0.88)
	bg.polygon = PackedVector2Array([
		Vector2(-18.0, -10.0),
		Vector2(18.0, -10.0),
		Vector2(18.0, 10.0),
		Vector2(-18.0, 10.0),
	])
	beacon.add_child(bg)

	var border := Line2D.new()
	border.closed = true
	border.width = 1.6
	border.default_color = accent_color
	border.points = bg.polygon
	beacon.add_child(border)

	var lbl := Label.new()
	lbl.text = tag_text
	lbl.position = Vector2(-18.0, -10.0)
	lbl.size = Vector2(36.0, 20.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", accent_color.lightened(0.32))
	beacon.add_child(lbl)

	if is_instance_valid(player_ring) and player_ring.visible:
		player_ring.scale = Vector2(1.42, 1.42)
		var ring_tw: Tween = player_ring.create_tween()
		ring_tw.tween_property(player_ring, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var tw: Tween = beacon.create_tween()
	tw.tween_property(beacon, "modulate:a", 0.0, 0.45).set_delay(maxf(0.2, duration - 0.45))
	tw.tween_callback(beacon.queue_free)


func get_sprite_texture() -> Texture2D:
	if is_instance_valid(sprite) and sprite.visible:
		return sprite.texture
	return null


func _refresh_visual_mode() -> void:
	if not is_node_ready():
		return
	var loaded_tex: Texture2D = null
	if use_sprite_art and not sprite_texture_path.is_empty() and ResourceLoader.exists(sprite_texture_path):
		loaded_tex = ResourceLoader.load(sprite_texture_path) as Texture2D

	var show_sprite: bool = loaded_tex != null
	if show_sprite:
		sprite.texture = loaded_tex
		if is_instance_valid(shadow):
			shadow.texture = loaded_tex
	sprite.visible = show_sprite
	if is_instance_valid(shadow):
		shadow.visible = show_sprite
		_update_shadow_transform()

	for child: Node in visuals.get_children():
		if child is Polygon2D:
			(child as Polygon2D).visible = not show_sprite


## Sets normalized forward/backward and turn inputs in [-1, 1].
func set_control_input(p_move: float, p_turn: float) -> void:
	move_input = clampf(p_move, -1.0, 1.0)
	turn_input = clampf(p_turn, -1.0, 1.0)


## Attaches a controller node inside ControllerSlot and binds it to this tank.
func set_controller(controller: Node) -> void:
	for child: Node in controller_slot.get_children():
		controller_slot.remove_child(child)
		child.queue_free()
	if controller == null:
		return
	controller_slot.add_child(controller)
	if controller.has_method("setup"):
		controller.call("setup", self)


func can_fire() -> bool:
	if not is_alive or not fire_cooldown_timer.is_stopped():
		return false
	if has_special_weapon():
		return true
	return bullet_scene != null and active_bullet_count < max_active_bullets


func has_special_weapon() -> bool:
	return special_weapon != &""


## Equips a collected weapon or shield; returns false if duplicate/redundant.
func apply_pickup(pickup_type: StringName) -> bool:
	if not is_alive:
		return false
	if pickup_type == &"shield":
		if has_shield:
			return false
		has_shield = true
		if is_instance_valid(_shield_visual):
			_shield_visual.visible = true
			_shield_visual.scale = Vector2(0.55, 0.55)
			var tw: Tween = _shield_visual.create_tween()
			tw.tween_property(_shield_visual, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		equipment_changed.emit(special_weapon, has_shield)
		return true
	if pickup_type == &"laser" or pickup_type == &"frag" or pickup_type == &"missile":
		if special_weapon == pickup_type:
			return false
		special_weapon = pickup_type
		if is_instance_valid(_laser_sight):
			_laser_sight.visible = special_weapon == &"laser"
		equipment_changed.emit(special_weapon, has_shield)
		return true
	return false


## Handles incoming lethal damage; breaks active shield first before destroying the tank.
func take_hit(killer_id: int = -1, bounce_count: int = 0, source: StringName = &"bullet") -> bool:
	if not is_alive or _shield_invuln_timer > 0.0:
		return false
	if has_shield:
		has_shield = false
		_shield_invuln_timer = shield_break_invuln_time
		if is_instance_valid(_shield_visual):
			_shield_visual.visible = false
		equipment_changed.emit(special_weapon, has_shield)
		shield_broken.emit(global_position)
		return false
	die(killer_id, bounce_count, source)
	return true


## Traces a bouncing laser ray from origin along direction across wall reflections.
func compute_laser_path(
	origin: Vector2,
	direction: Vector2,
	max_bounces: int = 3,
	max_length: float = 960.0
) -> Dictionary:
	var pts := PackedVector2Array([origin])
	var bounce_pts: Array = []
	var hit_target: Tank = null
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var mask: int = GameConfig.LAYER_WALLS | GameConfig.LAYER_TANKS
	var cur: Vector2 = origin
	var dir: Vector2 = direction.normalized()
	var remaining: float = max_length

	var self_exclude: Array[RID] = [get_rid()]
	for seg: int in range(max_bounces + 1):
		if remaining <= 2.0:
			break
		var ray := PhysicsRayQueryParameters2D.create(cur, cur + dir * remaining, mask)
		if seg == 0:
			ray.exclude = self_exclude
		ray.hit_from_inside = false
		var hit: Dictionary = space_state.intersect_ray(ray)
		if hit.is_empty():
			pts.append(cur + dir * remaining)
			break

		var hit_pos: Vector2 = hit["position"]
		pts.append(hit_pos)
		remaining -= cur.distance_to(hit_pos)

		var collider: Object = hit["collider"]
		if collider is Tank:
			var t: Tank = collider as Tank
			if is_instance_valid(t) and t.is_alive:
				hit_target = t
			break

		var normal: Vector2 = hit["normal"]
		bounce_pts.append({"pos": hit_pos, "normal": normal})
		dir = dir.bounce(normal).normalized()
		cur = hit_pos + normal * 2.0

	return {
		"points": pts,
		"hit_tank": hit_target,
		"bounce_points": bounce_pts,
	}


## Fires standard ricochet bullet, instant bouncing laser beam, or frag shell.
func fire() -> Bullet:
	if not can_fire():
		return null

	var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
	var spawn_pos: Vector2 = _compute_safe_muzzle_position(muzzle.global_position)

	var eff_cooldown: float = maxf(0.04, fire_cooldown * fire_cooldown_multiplier)

	if special_weapon == &"laser":
		special_weapon = &""
		if is_instance_valid(_laser_sight):
			_laser_sight.visible = false
		equipment_changed.emit(special_weapon, has_shield)

		var beam_res: Dictionary = compute_laser_path(spawn_pos, forward, laser_max_bounces, laser_max_length)
		var b_pts: Array = beam_res["bounce_points"] as Array
		fire_cooldown_timer.start(eff_cooldown)
		_recoil_visual_offset = recoil_visual_distance * 1.25
		visuals.position = Vector2(-_recoil_visual_offset, 0.0)
		visuals.scale = recoil_squash_scale
		_recoil_velocity = -forward * (recoil_kick_speed * 1.2)
		laser_fired.emit(beam_res["points"] as PackedVector2Array, b_pts, spawn_pos)

		var victim: Variant = beam_res["hit_tank"]
		if victim != null and is_instance_valid(victim) and victim is Tank:
			(victim as Tank).take_hit(tank_id, b_pts.size(), &"laser")
		return null

	var target_parent: Node = bullets_container if is_instance_valid(bullets_container) else get_parent()
	if bullet_scene == null or target_parent == null:
		return null

	var bullet: Bullet = bullet_scene.instantiate() as Bullet
	if bullet == null:
		return null

	var firing_frag: bool = special_weapon == &"frag"
	var firing_missile: bool = special_weapon == &"missile"
	if firing_frag:
		special_weapon = &""
		equipment_changed.emit(special_weapon, has_shield)
		bullet.configure_variant(&"frag")
	elif firing_missile:
		special_weapon = &""
		equipment_changed.emit(special_weapon, has_shield)
		bullet.configure_variant(&"missile")
	else:
		bullet.configure_variant(&"normal")

	target_parent.add_child(bullet)
	bullet.global_position = spawn_pos

	if firing_frag:
		bullet.setup(forward, self, 295.0 * bullet_speed_multiplier, Color("#FF9F1C"))
	elif firing_missile:
		bullet.setup(forward, self, 238.0 * bullet_speed_multiplier, Color("#FF4D4F"))
	else:
		bullet.setup(forward, self, bullet_speed * bullet_speed_multiplier, team_color.lightened(0.22))
		bullet.bullet_expired.connect(_on_bullet_expired)
		active_bullet_count += 1
		active_bullets_changed.emit(active_bullet_count, max_active_bullets)

	fire_cooldown_timer.start(eff_cooldown)
	_recoil_visual_offset = recoil_visual_distance
	visuals.position = Vector2(-_recoil_visual_offset, 0.0)
	visuals.scale = recoil_squash_scale
	_recoil_velocity = -forward * recoil_kick_speed
	fired.emit(bullet, spawn_pos)
	return bullet


func _build_shield_visual() -> void:
	_shield_visual = Node2D.new()
	_shield_visual.name = "ShieldVisual"
	_shield_visual.visible = false
	_shield_visual.z_index = 2
	add_child(_shield_visual)

	var fill := Polygon2D.new()
	fill.color = Color(0.22, 0.74, 0.97, 0.16)
	var fill_pts := PackedVector2Array()
	for i: int in range(24):
		var ang: float = TAU * float(i) / 24.0
		fill_pts.append(Vector2(cos(ang), sin(ang)) * 24.5)
	fill.polygon = fill_pts
	_shield_visual.add_child(fill)

	_shield_ring = Node2D.new()
	_shield_visual.add_child(_shield_ring)
	for i: int in range(6):
		var a0: float = TAU * float(i) / 6.0
		var arc := Line2D.new()
		arc.width = 2.4
		arc.default_color = Color("#5CE1FF")
		arc.begin_cap_mode = Line2D.LINE_CAP_ROUND
		arc.end_cap_mode = Line2D.LINE_CAP_ROUND
		var pts := PackedVector2Array()
		for k: int in range(5):
			var a: float = a0 + deg_to_rad(38.0) * float(k) / 4.0
			pts.append(Vector2(cos(a), sin(a)) * 25.0)
		arc.points = pts
		_shield_ring.add_child(arc)


func _build_laser_sight() -> void:
	_laser_sight = Node2D.new()
	_laser_sight.name = "LaserSight"
	_laser_sight.top_level = true
	_laser_sight.z_as_relative = false
	_laser_sight.z_index = 4
	_laser_sight.visible = false
	_laser_sight.draw.connect(_on_laser_sight_draw)
	add_child(_laser_sight)


func _on_laser_sight_draw() -> void:
	if _laser_preview_points.size() < 2:
		return
	var is_human: bool = tank_id == 0 or (is_instance_valid(player_ring) and player_ring.visible)
	var base_alpha: float = 0.78 if is_human else 0.42
	var line_col := Color(1.0, 0.23, 0.42, base_alpha)
	var seg_len: float = 8.0
	var step_len: float = 15.0

	for i: int in range(_laser_preview_points.size() - 1):
		var p0: Vector2 = _laser_preview_points[i]
		var p1: Vector2 = _laser_preview_points[i + 1]
		var diff: Vector2 = p1 - p0
		var dist: float = diff.length()
		if dist < 1.0:
			continue
		var dir: Vector2 = diff / dist
		var cur: float = 0.0
		while cur < dist:
			var a: Vector2 = p0 + dir * cur
			var b: Vector2 = p0 + dir * minf(cur + seg_len, dist)
			_laser_sight.draw_line(a, b, line_col, 1.8, true)
			cur += step_len
		if i < _laser_preview_points.size() - 2:
			_laser_sight.draw_circle(p1, 3.0, Color(1.0, 0.65, 0.75, base_alpha))

	var tip: Vector2 = _laser_preview_points[_laser_preview_points.size() - 1]
	_laser_sight.draw_circle(tip, 4.2 if _laser_preview_hits_tank else 2.6, Color("#FF4D79") if _laser_preview_hits_tank else line_col)


func _compute_safe_muzzle_position(target_pos: Vector2) -> Vector2:
	if _bullet_cast_shape == null:
		_bullet_cast_shape = CircleShape2D.new()
	_bullet_cast_shape.radius = bullet_spawn_radius + bullet_spawn_margin

	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = _bullet_cast_shape
	query.transform = Transform2D(0.0, global_position)
	query.motion = target_pos - global_position
	query.collision_mask = GameConfig.LAYER_WALLS
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var result: PackedFloat32Array = space_state.cast_motion(query)
	if result.size() == 2 and result[0] < 1.0:
		return global_position + query.motion * maxf(result[0] - 0.02, 0.0)
	return target_pos


## Destroys this tank once and notifies listeners via tank_destroyed.
func die(killer_id: int = -1, bounce_count: int = 0, source: StringName = &"") -> void:
	if not is_alive:
		return
	last_killer_id = killer_id
	last_kill_bounces = bounce_count
	last_kill_source = source
	is_alive = false
	special_weapon = &""
	has_shield = false
	move_input = 0.0
	turn_input = 0.0
	velocity = Vector2.ZERO
	collision_shape.set_deferred("disabled", true)
	visuals.visible = false
	if is_instance_valid(shadow):
		shadow.visible = false
	if is_instance_valid(player_ring):
		player_ring.visible = false
	if is_instance_valid(_shield_visual):
		_shield_visual.visible = false
	if is_instance_valid(_laser_sight):
		_laser_sight.visible = false
	if is_instance_valid(_beacon_node):
		_beacon_node.queue_free()
		_beacon_node = null
	tank_destroyed.emit(self)
	queue_free()


func _on_bullet_expired(bullet: Bullet) -> void:
	if is_instance_valid(bullet) and not bullet.counts_toward_ammo:
		return
	active_bullet_count = maxi(0, active_bullet_count - 1)
	active_bullets_changed.emit(active_bullet_count, max_active_bullets)
