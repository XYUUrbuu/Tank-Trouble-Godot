class_name Pickup
extends Area2D
## Collectible tactical pickup crate (laser, frag, shield) with floating animation and expiry blink.

signal collected(pickup: Pickup, collector: Tank, pickup_type: StringName)

@export var pickup_type: StringName = &"laser"
@export var despawn_time: float = 22.0
@export var blink_before_despawn: float = 3.0

var _age: float = 0.0
var _collected: bool = false
var _accent_color: Color = Color("#38BDF8")

@onready var visuals: Node2D = $Visuals
@onready var shadow: Sprite2D = $Visuals/Shadow
@onready var glow_ring: Line2D = $Visuals/GlowRing
@onready var fallback_poly: Polygon2D = $Visuals/FallbackPoly
@onready var sprite: Sprite2D = $Visuals/Sprite


func _ready() -> void:
	add_to_group(GameConfig.GROUP_PICKUPS)
	_build_ring_points()
	body_entered.connect(_on_body_entered)
	_refresh_visuals()

	visuals.scale = Vector2(0.2, 0.2)
	var tw: Tween = visuals.create_tween()
	tw.tween_property(visuals, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func setup(p_type: StringName) -> void:
	pickup_type = p_type
	if is_node_ready():
		_refresh_visuals()


func _process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	if despawn_time > 0.0 and _age >= despawn_time:
		queue_free()
		return

	if is_instance_valid(visuals):
		visuals.position.y = sin(_age * 3.8) * 2.5
		var pulse: float = 0.96 + 0.06 * sin(_age * 5.0)
		if is_instance_valid(glow_ring):
			glow_ring.scale = Vector2(pulse, pulse)
			glow_ring.default_color.a = 0.45 + 0.25 * sin(_age * 4.5)

		if despawn_time > 0.0 and despawn_time - _age <= blink_before_despawn:
			var visible_pulse: bool = sin((despawn_time - _age) * TAU * 7.0) >= 0.0
			visuals.modulate.a = 0.95 if visible_pulse else 0.28


func _physics_process(_delta: float) -> void:
	if _collected:
		return
	for body: Node2D in get_overlapping_bodies():
		if _try_collect(body):
			break


func _on_body_entered(body: Node2D) -> void:
	_try_collect(body)


func _try_collect(body: Node2D) -> bool:
	if _collected or not (body is Tank):
		return false
	var tank: Tank = body as Tank
	if not is_instance_valid(tank) or not tank.is_alive or tank.is_queued_for_deletion():
		return false
	if not tank.apply_pickup(pickup_type):
		return false
	_collected = true
	set_deferred("monitoring", false)
	collected.emit(self, tank, pickup_type)
	queue_free()
	return true


func _build_ring_points() -> void:
	if not is_instance_valid(glow_ring):
		return
	var pts := PackedVector2Array()
	for i: int in range(24):
		var ang: float = TAU * float(i) / 24.0
		pts.append(Vector2(cos(ang), sin(ang)) * 21.0)
	glow_ring.points = pts


func _refresh_visuals() -> void:
	var def: Dictionary = GameConfig.PICKUP_DEFS.get(pickup_type, {}) as Dictionary
	_accent_color = def.get("color", Color("#38BDF8")) as Color
	var tex_path: String = str(def.get("texture", ""))
	var tex: Texture2D = ResourceLoader.load(tex_path) as Texture2D if (not tex_path.is_empty() and ResourceLoader.exists(tex_path)) else null

	if is_instance_valid(glow_ring):
		glow_ring.default_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.65)
	if is_instance_valid(fallback_poly):
		fallback_poly.color = _accent_color
		fallback_poly.visible = tex == null
	if is_instance_valid(sprite):
		sprite.texture = tex
		sprite.visible = tex != null
	if is_instance_valid(shadow):
		shadow.texture = tex
		shadow.visible = tex != null
