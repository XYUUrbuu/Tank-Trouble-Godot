extends Node
## M3 entry scene controller: builds procedural maze and spawns 1 Player + 3 personality AI bots.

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


## Generates a fresh random maze, fits camera, and spawns 1P + 3 AI tanks at safe cells.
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

	var spawns: Array[Dictionary] = maze_generator.pick_spawn_points(GameConfig.TANK_SLOTS.size())
	for i: int in range(GameConfig.TANK_SLOTS.size()):
		var slot: Dictionary = GameConfig.TANK_SLOTS[i]
		var spawn_info: Dictionary = spawns[i]
		var tank: Tank = tank_scene.instantiate() as Tank
		if tank == null:
			continue

		tank.tank_id = int(slot["id"])
		tank.display_name = str(slot["short_name"])
		tank.position = spawn_info["position"]
		tank.rotation = float(spawn_info["rotation"])
		tank.bullets_container = bullets_container
		tanks_container.add_child(tank)
		tank.set_faction_visual(slot["color"], str(slot["texture"]))
		tank.tank_destroyed.connect(_on_any_tank_destroyed)

		if bool(slot["is_player"]):
			var player_ctrl := PlayerController.new()
			player_ctrl.name = "PlayerController"
			tank.set_controller(player_ctrl)
			tank.active_bullets_changed.connect(_on_player_bullets_changed)
			_player_tank = tank
			_update_status_label(0, tank.max_active_bullets)
		else:
			var bot_ctrl := BotController.new()
			bot_ctrl.name = "BotController_%s" % str(slot["personality"])
			bot_ctrl.apply_personality(slot["personality"])
			tank.set_controller(bot_ctrl)
			bot_ctrl.setup(tank, maze_generator, tanks_container, bullets_container)


func _clear_children(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _update_status_label(active_bullets: int, maximum_bullets: int) -> void:
	var remaining: int = maxi(0, maximum_bullets - active_bullets)
	status_label.text = "M3 1P vs 3 AI 测试 | WASD/方向键: 移动  Space/J/Enter: 开火  R: 新回合  [弹匣: %d/%d]" % [
		remaining,
		maximum_bullets,
	]


func _on_player_bullets_changed(current: int, maximum: int) -> void:
	_update_status_label(current, maximum)


func _on_any_tank_destroyed(destroyed_tank: Tank) -> void:
	var alive_tanks: Array[Tank] = []
	for child: Node in tanks_container.get_children():
		if child is Tank:
			var t: Tank = child as Tank
			if is_instance_valid(t) and t != destroyed_tank and t.is_alive:
				alive_tanks.append(t)

	if alive_tanks.size() <= 1 and respawn_timer.is_stopped():
		var msg: String = "回合结束！平局（同归于尽）" if alive_tanks.is_empty() else "回合结束！%s 存活获胜" % alive_tanks[0].display_name
		center_notice_label.text = "%s — 按 R 立即下一局" % msg
		center_notice_label.visible = true
		respawn_timer.start(respawn_delay)


func _on_respawn_timer_timeout() -> void:
	restart_test_arena()
