extends Node
## M1 entry scene controller: builds the closed test arena and spawns the player tank.

@export var tank_scene: PackedScene = preload("res://scenes/tank/tank.tscn")
@export var arena_size: Vector2 = Vector2(960.0, 576.0)
@export var wall_thickness: float = 8.0
@export var respawn_delay: float = 1.8
@export var show_grid_lines: bool = true

var _player_tank: Tank = null

@onready var maze_root: Node2D = $Arena/MazeRoot
@onready var tanks_container: Node2D = $Arena/TanksContainer
@onready var bullets_container: Node2D = $Arena/BulletsContainer
@onready var camera: Camera2D = $Arena/Camera2D
@onready var respawn_timer: Timer = $RespawnTimer
@onready var status_label: Label = $CanvasLayer/StatusLabel
@onready var center_notice_label: Label = $CanvasLayer/CenterNoticeLabel


func _ready() -> void:
	respawn_timer.one_shot = true
	respawn_timer.timeout.connect(_on_respawn_timer_timeout)
	camera.position = Vector2.ZERO
	_build_m1_test_arena()
	restart_test_arena()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		restart_test_arena()
		get_viewport().set_input_as_handled()


## Resets tanks and bullets in the M1 test arena and respawns the player at center.
func restart_test_arena() -> void:
	respawn_timer.stop()
	_clear_children(tanks_container)
	_clear_children(bullets_container)
	_player_tank = null
	center_notice_label.visible = false

	if tank_scene == null:
		push_error("Main: tank_scene is not assigned.")
		return

	var tank: Tank = tank_scene.instantiate() as Tank
	if tank == null:
		push_error("Main: Failed to instantiate Tank scene.")
		return

	tank.tank_id = 0
	tank.display_name = "P1"
	tank.team_color = GameConfig.COLOR_BLUE
	tank.position = Vector2.ZERO
	tank.rotation = 0.0
	tank.bullets_container = bullets_container
	tanks_container.add_child(tank)

	var controller: PlayerController = PlayerController.new()
	controller.name = "PlayerController"
	tank.set_controller(controller)

	tank.active_bullets_changed.connect(_on_player_bullets_changed)
	tank.tank_destroyed.connect(_on_player_tank_destroyed)
	_player_tank = tank
	_update_status_label(0, tank.max_active_bullets)


func _build_m1_test_arena() -> void:
	_clear_children(maze_root)

	var half_w: float = arena_size.x * 0.5
	var half_h: float = arena_size.y * 0.5
	var t: float = wall_thickness

	var floor_poly := Polygon2D.new()
	floor_poly.name = "Floor"
	floor_poly.z_index = -2
	floor_poly.color = GameConfig.COLOR_FLOOR
	floor_poly.polygon = PackedVector2Array([
		Vector2(-half_w, -half_h),
		Vector2(half_w, -half_h),
		Vector2(half_w, half_h),
		Vector2(-half_w, half_h),
	])
	maze_root.add_child(floor_poly)

	if show_grid_lines:
		_build_grid_lines(half_w, half_h)

	# Outer closed boundary walls overlapping cleanly at corners
	_create_wall("OuterWallTop", Vector2(0.0, -half_h - t * 0.5), Vector2(arena_size.x + 2.0 * t, t))
	_create_wall("OuterWallBottom", Vector2(0.0, half_h + t * 0.5), Vector2(arena_size.x + 2.0 * t, t))
	_create_wall("OuterWallLeft", Vector2(-half_w - t * 0.5, 0.0), Vector2(t, arena_size.y + 2.0 * t))
	_create_wall("OuterWallRight", Vector2(half_w + t * 0.5, 0.0), Vector2(t, arena_size.y + 2.0 * t))

	# Interior test baffles for verifying ricochets and corner bounces
	_create_wall("BaffleRight", Vector2(240.0, 0.0), Vector2(t, 288.0))
	_create_wall("BaffleLeft", Vector2(-240.0, 0.0), Vector2(t, 288.0))
	_create_wall("BaffleTop", Vector2(0.0, -144.0), Vector2(192.0, t))
	_create_wall("BaffleBottom", Vector2(0.0, 144.0), Vector2(192.0, t))


func _build_grid_lines(half_w: float, half_h: float) -> void:
	var grid_root := Node2D.new()
	grid_root.name = "GridLines"
	grid_root.z_index = -1
	maze_root.add_child(grid_root)

	var step: float = GameConfig.CELL_SIZE
	var x: float = -half_w + step
	while x < half_w:
		var v_line := Line2D.new()
		v_line.width = 1.0
		v_line.default_color = GameConfig.COLOR_GRID_LINE
		v_line.points = PackedVector2Array([Vector2(x, -half_h), Vector2(x, half_h)])
		grid_root.add_child(v_line)
		x += step

	var y: float = -half_h + step
	while y < half_h:
		var h_line := Line2D.new()
		h_line.width = 1.0
		h_line.default_color = GameConfig.COLOR_GRID_LINE
		h_line.points = PackedVector2Array([Vector2(-half_w, y), Vector2(half_w, y)])
		grid_root.add_child(h_line)
		y += step


func _create_wall(wall_name: String, center_pos: Vector2, wall_size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = wall_name
	body.position = center_pos
	body.collision_layer = GameConfig.LAYER_WALLS
	body.collision_mask = 0
	body.add_to_group(GameConfig.GROUP_WALLS)

	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = wall_size
	collider.shape = shape
	body.add_child(collider)

	var visual := Polygon2D.new()
	var hx: float = wall_size.x * 0.5
	var hy: float = wall_size.y * 0.5
	visual.polygon = PackedVector2Array([
		Vector2(-hx, -hy),
		Vector2(hx, -hy),
		Vector2(hx, hy),
		Vector2(-hx, hy),
	])
	visual.color = GameConfig.COLOR_WALL
	body.add_child(visual)

	maze_root.add_child(body)
	return body


func _clear_children(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _update_status_label(active_bullets: int, maximum_bullets: int) -> void:
	var remaining: int = maxi(0, maximum_bullets - active_bullets)
	status_label.text = "WASD / 方向键: 移动转向  |  Space / J / Enter: 开火  |  R: 重开    [弹匣: %d / %d]" % [remaining, maximum_bullets]


func _on_player_bullets_changed(current: int, maximum: int) -> void:
	_update_status_label(current, maximum)


func _on_player_tank_destroyed(_tank: Tank) -> void:
	center_notice_label.text = "坦克已被击毁！按 R 立即重开（%.1f 秒后自动重生）" % respawn_delay
	center_notice_label.visible = true
	respawn_timer.start(respawn_delay)


func _on_respawn_timer_timeout() -> void:
	restart_test_arena()
