class_name PickupSpawner
extends Node2D
## Periodically spawns tactical weapon/shield crates onto free maze cells during rounds.

signal pickup_spawned(pickup: Pickup)
signal pickup_collected(collector: Tank, pickup_type: StringName, world_pos: Vector2)

@export var pickup_scene: PackedScene = preload("res://scenes/pickup/pickup.tscn")
@export var initial_spawn_delay: float = 4.0
@export var spawn_interval: float = 8.5
@export var max_active_pickups: int = 3
@export var min_tank_distance: float = 92.0
@export var enabled_types: Array[StringName] = [&"laser", &"frag", &"shield", &"missile"]

var _maze: MazeGenerator = null
var _tanks_container: Node2D = null
var _active: bool = false
var _spawn_timer: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func _process(delta: float) -> void:
	if not _active or _maze == null:
		return
	if get_active_pickups().size() >= max_active_pickups:
		_spawn_timer = minf(_spawn_timer, spawn_interval * 0.5)
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = spawn_interval
		spawn_pickup()


## Starts periodic pickup spawning for a new combat round.
func start_round(maze: MazeGenerator, tanks_container: Node2D) -> void:
	stop_and_clear()
	_maze = maze
	_tanks_container = tanks_container
	_active = _maze != null and not enabled_types.is_empty()
	_spawn_timer = initial_spawn_delay


## Halts spawning and removes all active pickups from the arena.
func stop_and_clear() -> void:
	_active = false
	_maze = null
	_tanks_container = null
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


## Spawns a pickup crate of p_type (random if empty) at world_pos (or random free maze cell if INF).
func spawn_pickup(p_type: StringName = &"", world_pos: Vector2 = Vector2.INF) -> Pickup:
	if pickup_scene == null or enabled_types.is_empty():
		return null
	if get_active_pickups().size() >= max_active_pickups and world_pos == Vector2.INF:
		return null

	var chosen_type: StringName = p_type
	if chosen_type == &"":
		chosen_type = enabled_types[_rng.randi_range(0, enabled_types.size() - 1)]

	var spawn_pos: Vector2 = world_pos
	if spawn_pos == Vector2.INF:
		spawn_pos = _pick_spawn_position()
		if spawn_pos == Vector2.INF:
			return null

	var pickup: Pickup = pickup_scene.instantiate() as Pickup
	if pickup == null:
		return null

	pickup.position = spawn_pos
	add_child(pickup)
	pickup.setup(chosen_type)
	pickup.collected.connect(_on_pickup_collected)
	pickup_spawned.emit(pickup)
	return pickup


func get_active_pickups() -> Array[Pickup]:
	var result: Array[Pickup] = []
	for child: Node in get_children():
		if is_instance_valid(child) and child is Pickup and not child.is_queued_for_deletion():
			result.append(child as Pickup)
	return result


func _on_pickup_collected(_pickup: Pickup, collector: Tank, pickup_type: StringName) -> void:
	var pos: Vector2 = _pickup.global_position if is_instance_valid(_pickup) else Vector2.ZERO
	pickup_collected.emit(collector, pickup_type, pos)


func _pick_spawn_position() -> Vector2:
	if _maze == null:
		return Vector2.INF

	var existing: Array[Pickup] = get_active_pickups()
	var alive_tanks: Array[Tank] = []
	if is_instance_valid(_tanks_container):
		for child: Node in _tanks_container.get_children():
			if is_instance_valid(child) and child is Tank:
				var t: Tank = child as Tank
				if t.is_alive and not t.is_queued_for_deletion():
					alive_tanks.append(t)

	var candidates: Array[Vector2] = []
	var fallback: Array[Vector2] = []
	var occupied_thresh: float = _maze.cell_size * 0.45

	for y: int in range(_maze.rows):
		for x: int in range(_maze.cols):
			var pos: Vector2 = _maze.cell_to_world(Vector2i(x, y))
			var occupied: bool = false
			for p: Pickup in existing:
				if p.position.distance_to(pos) < occupied_thresh:
					occupied = true
					break
			if occupied:
				continue
			fallback.append(pos)

			var clear_of_tanks: bool = true
			for t: Tank in alive_tanks:
				if t.global_position.distance_to(pos) < min_tank_distance:
					clear_of_tanks = false
					break
			if clear_of_tanks:
				candidates.append(pos)

	if not candidates.is_empty():
		return candidates[_rng.randi_range(0, candidates.size() - 1)]
	if not fallback.is_empty():
		return fallback[_rng.randi_range(0, fallback.size() - 1)]
	return Vector2.INF
