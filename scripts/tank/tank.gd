class_name Tank
extends CharacterBody2D
## Tank body handling physics movement, rotation, firing limits, sprite/whitebox visuals, and destruction.

signal fired(bullet: Bullet)
signal active_bullets_changed(current: int, maximum: int)
signal tank_destroyed(tank: Tank)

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

@export_group("Combat")
@export var max_active_bullets: int = 5
@export var fire_cooldown: float = 0.22
@export var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")
@export var bullet_speed: float = 340.0
@export var bullet_spawn_radius: float = 4.5
@export var bullet_spawn_margin: float = 1.0

@export_group("Feedback")
@export var recoil_visual_distance: float = 5.5
@export var recoil_recover_speed: float = 28.0
@export var recoil_kick_speed: float = 42.0

var move_input: float = 0.0
var turn_input: float = 0.0
var is_alive: bool = true
var active_bullet_count: int = 0
var bullets_container: Node = null

var _bullet_cast_shape: CircleShape2D = null
var _recoil_visual_offset: float = 0.0
var _recoil_velocity: Vector2 = Vector2.ZERO

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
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
	apply_team_color(team_color)
	_refresh_visual_mode()
	active_bullets_changed.emit(active_bullet_count, max_active_bullets)


func _physics_process(delta: float) -> void:
	if not is_alive:
		return

	rotation = wrapf(rotation + turn_input * turn_speed * delta, -PI, PI)
	var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
	var current_speed: float = forward_speed if move_input >= 0.0 else backward_speed
	velocity = forward * (move_input * current_speed) + _recoil_velocity
	move_and_slide()

	_recoil_velocity = _recoil_velocity.move_toward(Vector2.ZERO, recoil_kick_speed * 11.0 * delta)
	if _recoil_visual_offset > 0.0:
		_recoil_visual_offset = lerpf(_recoil_visual_offset, 0.0, minf(1.0, delta * recoil_recover_speed))
		if _recoil_visual_offset < 0.05:
			_recoil_visual_offset = 0.0
		visuals.position = Vector2(-_recoil_visual_offset, 0.0)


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


func _refresh_visual_mode() -> void:
	if not is_node_ready():
		return
	var loaded_tex: Texture2D = null
	if use_sprite_art and not sprite_texture_path.is_empty() and ResourceLoader.exists(sprite_texture_path):
		loaded_tex = ResourceLoader.load(sprite_texture_path) as Texture2D

	var show_sprite: bool = loaded_tex != null
	if show_sprite:
		sprite.texture = loaded_tex
	sprite.visible = show_sprite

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
	return (
		is_alive
		and bullet_scene != null
		and active_bullet_count < max_active_bullets
		and fire_cooldown_timer.is_stopped()
	)


## Spawns a ricochet bullet using wall-safe muzzle sweep detection.
func fire() -> Bullet:
	if not can_fire():
		return null

	var bullet: Bullet = bullet_scene.instantiate() as Bullet
	if bullet == null:
		return null

	var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
	var spawn_pos: Vector2 = _compute_safe_muzzle_position(muzzle.global_position)
	var target_parent: Node = bullets_container if is_instance_valid(bullets_container) else get_parent()
	if target_parent == null:
		bullet.queue_free()
		return null

	target_parent.add_child(bullet)
	bullet.global_position = spawn_pos
	bullet.setup(forward, self, bullet_speed)
	bullet.bullet_expired.connect(_on_bullet_expired)

	active_bullet_count += 1
	active_bullets_changed.emit(active_bullet_count, max_active_bullets)
	fire_cooldown_timer.start(fire_cooldown)
	_recoil_visual_offset = recoil_visual_distance
	visuals.position = Vector2(-_recoil_visual_offset, 0.0)
	_recoil_velocity = -forward * recoil_kick_speed
	fired.emit(bullet)
	return bullet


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
func die() -> void:
	if not is_alive:
		return
	is_alive = false
	move_input = 0.0
	turn_input = 0.0
	velocity = Vector2.ZERO
	collision_shape.set_deferred("disabled", true)
	visuals.visible = false
	tank_destroyed.emit(self)
	queue_free()


func _on_bullet_expired(_bullet: Bullet) -> void:
	active_bullet_count = maxi(0, active_bullet_count - 1)
	active_bullets_changed.emit(active_bullet_count, max_active_bullets)
