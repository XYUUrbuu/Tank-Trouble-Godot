class_name PlayerController
extends Node
## Reads player keyboard bindings (1P combined, P1 WASD, or P2 Arrows) and drives the attached Tank.

@export_enum("single", "p1_wasd", "p2_arrows") var control_scheme: String = "single"
@export var allow_hold_fire: bool = false
@export var startup_fire_lock: float = 0.18

var _tank: Tank = null
var _fire_lock_remaining: float = 0.0
var _prev_fire_down: bool = false
var _right_ctrl_down: bool = false


## Binds this controller to a target Tank instance and optionally overrides the control scheme.
func setup(tank: Tank, p_control_scheme: String = "") -> void:
	_tank = tank
	if not p_control_scheme.is_empty():
		control_scheme = p_control_scheme
	_fire_lock_remaining = startup_fire_lock
	_prev_fire_down = false
	_right_ctrl_down = false


func _input(event: InputEvent) -> void:
	if control_scheme != "p2_arrows":
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.keycode == KEY_CTRL and key_ev.location == KEY_LOCATION_RIGHT:
			_right_ctrl_down = key_ev.pressed


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_tank) or not _tank.is_alive:
		return

	_fire_lock_remaining = maxf(0.0, _fire_lock_remaining - delta)

	var move_axis: float = 0.0
	var turn_axis: float = 0.0
	var fire_down: bool = false
	var should_fire: bool = false

	match control_scheme:
		"p1_wasd":
			var fwd: float = 1.0 if Input.is_physical_key_pressed(KEY_W) else 0.0
			var bwd: float = 1.0 if Input.is_physical_key_pressed(KEY_S) else 0.0
			var lft: float = 1.0 if Input.is_physical_key_pressed(KEY_A) else 0.0
			var rgt: float = 1.0 if Input.is_physical_key_pressed(KEY_D) else 0.0
			move_axis = fwd - bwd
			turn_axis = rgt - lft
			fire_down = Input.is_physical_key_pressed(KEY_SPACE)
			should_fire = fire_down if allow_hold_fire else (fire_down and not _prev_fire_down)
			_prev_fire_down = fire_down
		"p2_arrows":
			var fwd2: float = 1.0 if Input.is_key_pressed(KEY_UP) else 0.0
			var bwd2: float = 1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0
			var lft2: float = 1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0
			var rgt2: float = 1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0
			move_axis = fwd2 - bwd2
			turn_axis = rgt2 - lft2
			fire_down = (
				Input.is_key_pressed(KEY_ENTER)
				or Input.is_key_pressed(KEY_KP_ENTER)
				or _right_ctrl_down
			)
			should_fire = fire_down if allow_hold_fire else (fire_down and not _prev_fire_down)
			_prev_fire_down = fire_down
		_:
			move_axis = Input.get_axis("move_backward", "move_forward")
			turn_axis = Input.get_axis("turn_left", "turn_right")
			should_fire = (
				Input.is_action_pressed("fire")
				if allow_hold_fire
				else Input.is_action_just_pressed("fire")
			)

	_tank.set_control_input(move_axis, turn_axis)

	if _fire_lock_remaining > 0.0:
		return

	if should_fire:
		_tank.fire()
