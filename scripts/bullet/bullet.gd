class_name Bullet
extends CharacterBody2D
## Ricochet projectile using CharacterBody2D.move_and_collide() for deterministic wall bounces.

signal bounced(hit_position: Vector2, normal: Vector2)
signal hit_tank(tank: Node2D, hit_position: Vector2)
signal bullet_expired(bullet: Bullet)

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

var owner_tank: Node2D = null

var _age: float = 0.0
var _owner_exception_active: bool = false
var _is_destroyed: bool = false

@onready var visual: Polygon2D = $Visual
@onready var sprite: Sprite2D = $Sprite
@onready var life_timer: Timer = $LifeTimer


func _ready() -> void:
	add_to_group(GameConfig.GROUP_BULLETS)
	motion_mode = MOTION_MODE_FLOATING
	_refresh_visual_mode()
	_apply_owner_exception()
	life_timer.timeout.connect(_on_life_timer_timeout)
	life_timer.wait_time = lifetime
	life_timer.one_shot = true
	life_timer.start(lifetime)


## Initializes bullet velocity, facing, and owner self-hit grace exception.
func setup(p_direction: Vector2, p_owner: Node2D, p_speed: float = -1.0) -> void:
	owner_tank = p_owner
	if p_speed > 0.0:
		speed = p_speed
	var dir: Vector2 = p_direction.normalized() if p_direction.length_squared() > 0.0001 else Vector2.RIGHT
	velocity = dir * speed
	rotation = dir.angle()
	_apply_owner_exception()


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
	visual.visible = not show_sprite


func _physics_process(delta: float) -> void:
	if _is_destroyed:
		return

	_age += delta
	if _owner_exception_active and _age >= self_hit_grace_time:
		_clear_owner_exception()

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
					collider_node.call("die")
					hit_tank.emit(collider_node, collision.get_position())
				_destroy()
				return

		var normal: Vector2 = collision.get_normal()
		velocity = velocity.bounce(normal)
		if velocity.length_squared() > 0.0001:
			velocity = velocity.normalized() * speed
		rotation = velocity.angle()
		bounced.emit(collision.get_position(), normal)
		motion = collision.get_remainder().bounce(normal)
		bounces_this_step += 1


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
	if blink_before_expire > 0.0 and not life_timer.is_stopped() and life_timer.time_left <= blink_before_expire:
		var pulse_on: bool = sin(life_timer.time_left * TAU * blink_frequency) >= 0.0
		target_modulate = Color.WHITE if pulse_on else Color(1.0, 0.55, 0.45, 0.28)
	if is_instance_valid(visual):
		visual.modulate = target_modulate
	if is_instance_valid(sprite):
		sprite.modulate = target_modulate


func _on_life_timer_timeout() -> void:
	_destroy()


func _destroy() -> void:
	if _is_destroyed:
		return
	_is_destroyed = true
	if is_instance_valid(life_timer):
		life_timer.stop()
	bullet_expired.emit(self)
	queue_free()
