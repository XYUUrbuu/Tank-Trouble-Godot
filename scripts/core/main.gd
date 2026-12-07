extends Node
## M2 entry scene controller: builds procedural maze via MazeGenerator and spawns the player tank.

@export var tank_scene: PackedScene = preload("res://scenes/tank/tank.tscn")
@export var respawn_delay: float = 1.8

var _player_tank: Tank = null

@onready var maze_generator: MazeGenerator = $Arena/MazeRoot
@onready var tanks_container: Node2D = $Arena/TanksContainer
@onready var bullets_container: Node2D = $Arena/BulletsContainer
@onready var camera: Camera2D = $Arena/Camera2D
@onready var respawn_timer: Timer = $RespawnTimer
@onready var status_label: Label = $CanvasLayer/StatusLabel
@onready var center_notice_label: Label = $CanvasLayer/CenterNoticeLabel


func _ready() -> void:
	respawn_timer.one_shot = true
	respawn_timer.timeout.connect(_on_respawn_timer_timeout)
	restart_test_arena()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		restart_test_arena()
		get_viewport().set_input_as_handled()


## Generates a fresh random maze, fits camera, and spawns the player tank at a safe cell.
func restart_test_arena() -> void:
	respawn_timer.stop()
	_clear_children(tanks_container)
	_clear_children(bullets_container)
	_player_tank = null
	center_notice_label.visible = false

	maze_generator.generate()
	maze_generator.fit_camera(camera, Vector2(1280.0, 720.0), GameConfig.HUD_TOP_BAR_HEIGHT)

	if tank_scene == null:
		push_error("Main: tank_scene is not assigned.")
		return

	var spawns: Array[Dictionary] = maze_generator.pick_spawn_points(4)
	var player_spawn: Dictionary = spawns[0]
	var slot: Dictionary = GameConfig.TANK_SLOTS[0]

	var tank: Tank = tank_scene.instantiate() as Tank
	if tank == null:
		push_error("Main: Failed to instantiate Tank scene.")
		return

	tank.tank_id = int(slot["id"])
	tank.display_name = str(slot["short_name"])
	tank.position = player_spawn["position"]
	tank.rotation = float(player_spawn["rotation"])
	tank.bullets_container = bullets_container
	tanks_container.add_child(tank)
	tank.set_faction_visual(slot["color"], str(slot["texture"]))

	var controller := PlayerController.new()
	controller.name = "PlayerController"
	tank.set_controller(controller)

	tank.active_bullets_changed.connect(_on_player_bullets_changed)
	tank.tank_destroyed.connect(_on_player_tank_destroyed)
	_player_tank = tank
	_update_status_label(0, tank.max_active_bullets)


func _clear_children(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _update_status_label(active_bullets: int, maximum_bullets: int) -> void:
	var remaining: int = maxi(0, maximum_bullets - active_bullets)
	status_label.text = "M2 迷宫测试 (%dx%d) | WASD/方向键: 移动  Space/J/Enter: 开火  R: 新迷宫  [弹匣: %d/%d]" % [
		maze_generator.cols,
		maze_generator.rows,
		remaining,
		maximum_bullets,
	]


func _on_player_bullets_changed(current: int, maximum: int) -> void:
	_update_status_label(current, maximum)


func _on_player_tank_destroyed(_tank: Tank) -> void:
	center_notice_label.text = "坦克已被击毁！按 R 生成新迷宫（%.1f 秒后自动重开）" % respawn_delay
	center_notice_label.visible = true
	respawn_timer.start(respawn_delay)


func _on_respawn_timer_timeout() -> void:
	restart_test_arena()
