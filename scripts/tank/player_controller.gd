class_name PlayerController
extends Node
## Reads player keyboard bindings and drives the attached Tank.

@export var allow_hold_fire: bool = false
@export var startup_fire_lock: float = 0.18

var _tank: Tank = null
var _fire_lock_remaining: float = 0.0


## Binds this controller to a target Tank instance.
func setup(tank: Tank) -> void:
	_tank = tank
	_fire_lock_remaining = startup_fire_lock


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_tank) or not _tank.is_alive:
		return

	_fire_lock_remaining = maxf(0.0, _fire_lock_remaining - delta)

	var move_axis: float = Input.get_axis("move_backward", "move_forward")
	var turn_axis: float = Input.get_axis("turn_left", "turn_right")
	_tank.set_control_input(move_axis, turn_axis)

	if _fire_lock_remaining > 0.0:
		return

	var should_fire: bool = (
		Input.is_action_pressed("fire")
		if allow_hold_fire
		else Input.is_action_just_pressed("fire")
	)
	if should_fire:
		_tank.fire()
