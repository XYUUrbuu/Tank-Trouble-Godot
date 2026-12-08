extends Node
## Main match orchestrator: TITLE (interactive TitleCover) -> PLAYING -> ROUND_OVER -> MATCH_OVER.

enum GameState { TITLE = 0, PLAYING = 1, ROUND_OVER = 2, MATCH_OVER = 3, MAP_SELECT = 4 }

signal state_changed(new_state: GameState)
signal scores_changed(scores: Dictionary)
signal round_started(round_num: int)
signal round_countdown_started(duration: float)
signal round_finished(winner_id: int, is_draw: bool, winner_name: String, winner_color: Color)
signal match_finished(winner_id: int, winner_name: String, winner_color: Color, scores: Dictionary)
signal player_ammo_changed(remaining: int, maximum: int)
signal pause_changed(is_paused: bool)

@export var tank_scene: PackedScene = preload("res://scenes/tank/tank.tscn")
@export var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")
@export var frag_shrapnel_count: int = 8
@export var target_score: int = 5
@export var round_end_delay: float = 2.5
@export var next_round_banner_delay: float = 1.6
@export var sudden_death_time: float = 35.0
@export var sudden_death_cooldown_scale: float = 0.5
@export var sudden_death_bullet_speed_scale: float = 1.3

@export_group("Feedback")
@export var shake_shoot_strength: float = 1.6
@export var shake_explosion_strength: float = 9.0
@export var shake_decay: float = 26.0
@export var hitstop_kill_duration: float = 0.04
@export var hitstop_time_scale: float = 0.08
@export var close_explosion_radius: float = 260.0
@export_range(0.0, 1.0, 0.05) var distant_shake_scale: float = 0.25
@export var spectator_speed_scale: float = 2.5

var current_state: GameState = GameState.TITLE
var round_number: int = 0
var player_count: int = 1
var map_size_preset: StringName = &"random"
var ai_difficulty: StringName = &"smart"
var map_theme_preset: StringName = &"random"
var active_map_theme: StringName = &"classic"
var round_elapsed_time: float = 0.0
var sudden_death_active: bool = false
var scores: Dictionary = {0: 0, 1: 0, 2: 0, 3: 0}

var _player_tank: Tank = null
var _player2_tank: Tank = null
var _shake_strength: float = 0.0
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _last_random_theme: StringName = &""
var _hitstop_token: int = 0
var _hitstop_active: bool = false
var _spectator_active: bool = false
var _spectator_fast_forward: bool = false
var _spectator_ff_override: bool = false
var _countdown_tick_bucket: int = -1

@onready var arena: Node2D = $Arena
@onready var maze_generator: MazeGenerator = $Arena/MazeRoot
@onready var mechanics_manager: MapMechanicsManager = $Arena/MechanicsContainer
@onready var pickup_spawner: PickupSpawner = $Arena/PickupsContainer
@onready var tanks_container: Node2D = $Arena/TanksContainer
@onready var bullets_container: Node2D = $Arena/BulletsContainer
@onready var fx_manager: FXManager = $Arena/FXContainer
@onready var camera: Camera2D = $Arena/Camera2D
@onready var round_delay_timer: Timer = $RoundDelayTimer
@onready var next_round_timer: Timer = $NextRoundTimer
@onready var vignette_rect: ColorRect = $CanvasLayer/VignetteRect
@onready var hud: HUD = $CanvasLayer/HUD
@onready var transition_rect: ColorRect = $CanvasLayer/TransitionRect
@onready var menu_overlay: MenuOverlay = $CanvasLayer/MenuOverlay
@onready var map_select_screen: MapSelectScreen = $CanvasLayer/MapSelectScreen
@onready var title_cover: TitleCover = $CanvasLayer/TitleCover


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shake_rng.randomize()
	round_delay_timer.one_shot = true
	round_delay_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	round_delay_timer.timeout.connect(_on_round_delay_timeout)

	next_round_timer.one_shot = true
	next_round_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	next_round_timer.timeout.connect(_on_next_round_timeout)

	_connect_menu_signals()
	pickup_spawner.pickup_collected.connect(_on_pickup_collected)
	if is_instance_valid(mechanics_manager):
		mechanics_manager.barrel_exploded.connect(_on_barrel_exploded)
		mechanics_manager.entity_teleported.connect(_on_entity_teleported)
		mechanics_manager.wind_state_changed.connect(_on_wind_state_changed)
		mechanics_manager.missile_intercepted.connect(_on_missile_intercepted)
	return_to_title()


func _exit_tree() -> void:
	_reset_spectator_mode()
	_reset_hitstop()


func _process(delta: float) -> void:
	if current_state == GameState.PLAYING and not get_tree().paused:
		round_elapsed_time += delta
		if not sudden_death_active and round_elapsed_time >= sudden_death_time:
			trigger_sudden_death()

	if current_state == GameState.PLAYING and not round_delay_timer.is_stopped() and not get_tree().paused:
		var left: float = round_delay_timer.time_left
		hud.show_countdown(left)
		var urgency: float = clampf(1.0 - (left / maxf(round_end_delay, 0.01)), 0.0, 1.0)
		var pulse: float = 0.45 + 0.55 * (0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.014))
		_set_vignette_danger(pulse * (0.55 + 0.45 * urgency))

		var bucket: int = int(floor(left * 2.0))
		if bucket != _countdown_tick_bucket:
			_countdown_tick_bucket = bucket
			SfxManager.play_countdown_tick(urgency)
	elif current_state == GameState.PLAYING and sudden_death_active and not get_tree().paused:
		var sd_pulse: float = 0.18 + 0.14 * (0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.009))
		_set_vignette_danger(sd_pulse)
		_countdown_tick_bucket = -1
	else:
		_set_vignette_danger(0.0)
		_countdown_tick_bucket = -1

	if current_state == GameState.PLAYING and not get_tree().paused:
		var p1_alive: bool = is_instance_valid(_player_tank) and _player_tank.is_alive and not _player_tank.is_queued_for_deletion()
		var p2_alive: bool = player_count == 2 and is_instance_valid(_player2_tank) and _player2_tank.is_alive and not _player2_tank.is_queued_for_deletion()
		var any_human_alive: bool = p1_alive or p2_alive
		var alive_count: int = _get_surviving_tanks().size()
		var should_spectate: bool = (not any_human_alive) and alive_count >= 2
		if should_spectate:
			_spectator_active = true
			var want_ff: bool = _spectator_ff_override or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT)
			if want_ff != _spectator_fast_forward:
				_spectator_fast_forward = want_ff
				_update_time_scale()
			hud.show_spectator_hint(_spectator_fast_forward, spectator_speed_scale)
		elif _spectator_active:
			_spectator_active = false
			_spectator_fast_forward = false
			_update_time_scale()
			hud.hide_spectator_hint()
	elif _spectator_active:
		hud.hide_spectator_hint()

	if not get_tree().paused and is_instance_valid(camera):
		if _shake_strength > 0.01:
			camera.offset = Vector2(
				_shake_rng.randf_range(-1.0, 1.0),
				_shake_rng.randf_range(-1.0, 1.0)
			) * _shake_strength
			_shake_strength = maxf(0.0, _shake_strength - shake_decay * delta)
		elif camera.offset != Vector2.ZERO:
			camera.offset = Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if current_state == GameState.MAP_SELECT:
			return_to_title()
			get_viewport().set_input_as_handled()
		elif current_state == GameState.PLAYING or current_state == GameState.ROUND_OVER:
			toggle_pause()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart"):
		if (current_state == GameState.PLAYING or current_state == GameState.ROUND_OVER) and not get_tree().paused:
			skip_current_round()
			get_viewport().set_input_as_handled()


func _connect_menu_signals() -> void:
	title_cover.map_select_requested.connect(open_map_select)
	title_cover.quick_start_requested.connect(_on_quick_start_requested)
	map_select_screen.back_requested.connect(return_to_title)
	map_select_screen.start_match_requested.connect(start_new_match)
	menu_overlay.resume_requested.connect(func() -> void:
		if get_tree().paused:
			toggle_pause()
	)
	menu_overlay.skip_round_requested.connect(skip_current_round)
	menu_overlay.restart_match_requested.connect(func() -> void: start_new_match(target_score))
	menu_overlay.return_to_title_requested.connect(return_to_title)


func _on_quick_start_requested() -> void:
	start_new_match(target_score, map_size_preset, ai_difficulty, &"random")


## Opens the standalone full-screen map theme selector between TITLE and PLAYING.
func open_map_select() -> void:
	get_tree().paused = false
	_reset_spectator_mode()
	_reset_hitstop()
	_set_vignette_danger(0.0)
	_set_vignette_ambient_color(Color(0.04, 0.06, 0.10, 1.0))
	round_delay_timer.stop()
	next_round_timer.stop()
	arena.visible = false
	hud.set_visible_for_match(false)
	menu_overlay.hide_all()
	title_cover.hide_cover()
	_set_state(GameState.MAP_SELECT)
	map_select_screen.show_screen(target_score, map_size_preset, ai_difficulty, map_theme_preset, player_count)
	pause_changed.emit(false)


## Returns to the full-art title cover with the gameplay arena and map selector hidden.
func return_to_title() -> void:
	get_tree().paused = false
	_reset_spectator_mode()
	_reset_hitstop()
	_set_vignette_danger(0.0)
	_set_vignette_ambient_color(Color(0.04, 0.06, 0.10, 1.0))
	round_elapsed_time = 0.0
	sudden_death_active = false
	round_delay_timer.stop()
	next_round_timer.stop()
	pickup_spawner.stop_and_clear()
	if is_instance_valid(mechanics_manager):
		mechanics_manager.clear_all()
	_clear_children(tanks_container)
	_clear_children(bullets_container)
	fx_manager.clear_all()
	_reset_camera_shake()
	_player_tank = null
	_player2_tank = null
	arena.visible = false
	hud.hide_countdown()
	hud.hide_round_result()
	hud.reset_round_banners()
	hud.set_visible_for_match(false)
	menu_overlay.hide_all()
	map_select_screen.hide_screen()
	_set_state(GameState.TITLE)
	title_cover.show_cover()
	pause_changed.emit(false)


## Validates and stores the selected map theme preset ("random" or any key in GameConfig.MAP_THEME_DEFS).
func apply_map_theme_preset(preset: StringName) -> void:
	if preset == &"random" or GameConfig.MAP_THEME_DEFS.has(preset):
		map_theme_preset = preset
	else:
		map_theme_preset = &"random"


func _resolve_next_map_theme() -> StringName:
	if map_theme_preset != &"random" and GameConfig.MAP_THEME_DEFS.has(map_theme_preset):
		return map_theme_preset
	var pool: Array[StringName] = []
	for tid: StringName in GameConfig.MAP_THEME_ORDER:
		if tid != _last_random_theme:
			pool.append(tid)
	if pool.is_empty():
		pool = GameConfig.MAP_THEME_ORDER.duplicate()
	var chosen: StringName = pool[_shake_rng.randi_range(0, pool.size() - 1)]
	_last_random_theme = chosen
	return chosen


## Applies cover map size selection to MazeGenerator dimensions.
func apply_map_size_preset(preset: StringName) -> void:
	map_size_preset = preset
	if not is_instance_valid(maze_generator):
		return
	match preset:
		&"small":
			maze_generator.randomize_dimensions = false
			maze_generator.default_cols = 8
			maze_generator.default_rows = 6
		&"medium":
			maze_generator.randomize_dimensions = false
			maze_generator.default_cols = 10
			maze_generator.default_rows = 7
		&"large":
			maze_generator.randomize_dimensions = false
			maze_generator.default_cols = 12
			maze_generator.default_rows = 8
		_:
			map_size_preset = &"random"
			maze_generator.randomize_dimensions = true
			maze_generator.min_cols = GameConfig.MIN_MAZE_COLS
			maze_generator.max_cols = GameConfig.MAX_MAZE_COLS
			maze_generator.min_rows = GameConfig.MIN_MAZE_ROWS
			maze_generator.max_rows = GameConfig.MAX_MAZE_ROWS


## Starts a fresh match to target_score wins.
func start_new_match(
	p_target_score: int = -1,
	p_map_size: StringName = &"",
	p_ai_difficulty: StringName = &"",
	p_map_theme: StringName = &"",
	p_player_count: int = -1
) -> void:
	if p_target_score > 0:
		target_score = clampi(p_target_score, 1, 15)
	if p_map_size != &"":
		map_size_preset = p_map_size
	if p_ai_difficulty != &"":
		ai_difficulty = p_ai_difficulty
	if p_map_theme != &"":
		apply_map_theme_preset(p_map_theme)
	if p_player_count == 1 or p_player_count == 2:
		player_count = p_player_count
	_last_random_theme = &""
	apply_map_size_preset(map_size_preset)
	get_tree().paused = false
	_reset_spectator_mode()
	_reset_hitstop()
	_set_vignette_danger(0.0)
	round_delay_timer.stop()
	next_round_timer.stop()
	scores = {0: 0, 1: 0, 2: 0, 3: 0}
	round_number = 0
	title_cover.hide_cover()
	map_select_screen.hide_screen()
	menu_overlay.hide_all()
	arena.visible = true
	hud.set_player_mode(player_count)
	hud.set_visible_for_match(true)
	hud.update_scores(scores, target_score)
	scores_changed.emit(scores)
	pause_changed.emit(false)
	start_next_round()


## Skips the active round without changing scores (regenerates maze and respawns).
func skip_current_round() -> void:
	get_tree().paused = false
	_reset_spectator_mode()
	_reset_hitstop()
	menu_overlay.hide_all()
	pause_changed.emit(false)
	round_number = maxi(0, round_number - 1)
	start_next_round()


## Generates a fresh random maze and starts the next round.
func start_next_round() -> void:
	get_tree().paused = false
	_reset_spectator_mode()
	_reset_hitstop()
	_set_vignette_danger(0.0)
	_countdown_tick_bucket = -1
	round_elapsed_time = 0.0
	sudden_death_active = false
	round_delay_timer.stop()
	next_round_timer.stop()
	round_number += 1
	arena.visible = true

	_clear_children(tanks_container)
	_clear_children(bullets_container)
	pickup_spawner.stop_and_clear()
	if is_instance_valid(mechanics_manager):
		mechanics_manager.clear_all()
	fx_manager.clear_all()
	_reset_camera_shake()
	_player_tank = null
	_player2_tank = null

	active_map_theme = _resolve_next_map_theme()
	var theme_def: Dictionary = MapThemeRenderer.get_theme_def(active_map_theme)
	maze_generator.map_theme = active_map_theme
	fx_manager.set_theme_colors(theme_def.get("track_color", Color(0.14, 0.17, 0.22, 0.20)) as Color)
	_set_vignette_ambient_color(theme_def.get("vignette_color", Color(0.04, 0.06, 0.10, 1.0)) as Color)
	var bg_col: Color = (theme_def.get("bg_outer", Color(0.08, 0.10, 0.14)) as Color).darkened(0.35)
	transition_rect.color = Color(bg_col.r, bg_col.g, bg_col.b, transition_rect.color.a)

	hud.hide_countdown()
	hud.hide_round_result()
	hud.reset_round_banners()
	hud.set_player_mode(player_count)
	hud.reset_all_alive()
	hud.set_round_number(round_number, target_score, str(theme_def.get("label", "")))
	hud.update_scores(scores, target_score)

	_play_round_transition()
	apply_map_size_preset(map_size_preset)
	maze_generator.generate()
	maze_generator.fit_camera(camera, Vector2(1280.0, 720.0), GameConfig.HUD_TOP_BAR_HEIGHT)
	var spawns: Array[Dictionary] = _spawn_combatants()
	var spawn_cells: Array[Vector2i] = []
	for sp: Dictionary in spawns:
		spawn_cells.append(sp["cell"] as Vector2i)
	if is_instance_valid(mechanics_manager):
		mechanics_manager.setup_round(active_map_theme, maze_generator, tanks_container, bullets_container, spawn_cells)
	var mech_hint: String = MapMechanicsManager.get_mechanic_summary(active_map_theme)
	if not mech_hint.is_empty():
		hud.show_mechanic_hint(mech_hint, 2.8)
	pickup_spawner.start_round(maze_generator, tanks_container)

	var slot_colors: Array[Color] = []
	for slot: Dictionary in GameConfig.TANK_SLOTS:
		slot_colors.append(slot["color"] as Color)
	maze_generator.spawn_pad_markers(spawns, slot_colors, 1.6)

	_set_state(GameState.PLAYING)
	round_started.emit(round_number)


## Toggles pause state during active gameplay or round-over transition.
func toggle_pause() -> void:
	if current_state != GameState.PLAYING and current_state != GameState.ROUND_OVER:
		return
	var new_paused: bool = not get_tree().paused
	get_tree().paused = new_paused
	if new_paused:
		_reset_hitstop()
		_set_vignette_danger(0.0)
		menu_overlay.show_pause()
	else:
		menu_overlay.hide_all()
	_update_time_scale()
	pause_changed.emit(new_paused)


func _spawn_combatants() -> Array[Dictionary]:
	var spawns: Array[Dictionary] = maze_generator.pick_spawn_points(GameConfig.TANK_SLOTS.size())
	if tank_scene == null:
		push_error("Main: tank_scene is not assigned.")
		return spawns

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
		tank.fired.connect(_on_any_tank_fired.bind(tank))
		tank.laser_fired.connect(_on_any_tank_laser_fired.bind(tank))
		tank.equipment_changed.connect(_on_any_tank_equipment_changed.bind(tank))
		tank.shield_broken.connect(_on_any_tank_shield_broken.bind(tank))
		tank.track_stamped.connect(_on_tank_track_stamped)
		tank.tank_destroyed.connect(_on_any_tank_destroyed)

		if tank.tank_id == 0:
			var player_ctrl := PlayerController.new()
			player_ctrl.name = "PlayerController"
			player_ctrl.control_scheme = "p1_wasd" if player_count == 2 else "single"
			tank.set_controller(player_ctrl)
			tank.active_bullets_changed.connect(_on_player_bullets_changed)
			tank.set_player_indicator(true, Color("#5EA2FF"))
			tank.show_spawn_beacon("P1", 1.6, Color("#5EA2FF"))
			_player_tank = tank
			_on_player_bullets_changed(0, tank.max_active_bullets)
		elif tank.tank_id == 1 and player_count == 2:
			var p2_ctrl := PlayerController.new()
			p2_ctrl.name = "Player2Controller"
			p2_ctrl.control_scheme = "p2_arrows"
			tank.display_name = "P2"
			tank.set_controller(p2_ctrl)
			tank.set_player_indicator(true, Color("#FF6B6F"))
			tank.show_spawn_beacon("P2", 1.6, Color("#FF6B6F"))
			_player2_tank = tank
		else:
			var bot_ctrl := BotController.new()
			var p_name: StringName = slot["personality"] as StringName
			bot_ctrl.name = "BotController_%s" % String(p_name)
			bot_ctrl.apply_personality(p_name)
			if bot_ctrl.has_method("apply_difficulty"):
				bot_ctrl.call("apply_difficulty", ai_difficulty)
			tank.set_controller(bot_ctrl)
			bot_ctrl.setup(tank, maze_generator, tanks_container, bullets_container)

	return spawns


func _clear_children(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _get_surviving_tanks(excluding: Tank = null) -> Array[Tank]:
	var alive: Array[Tank] = []
	for child: Node in tanks_container.get_children():
		if child is Tank:
			var t: Tank = child as Tank
			if is_instance_valid(t) and t != excluding and t.is_alive and not t.is_queued_for_deletion():
				alive.append(t)
	return alive


func get_shake_strength() -> float:
	return _shake_strength


func is_spectating() -> bool:
	return _spectator_active


func is_spectator_fast_forward() -> bool:
	return _spectator_fast_forward


func set_spectator_fast_forward_override(enabled: bool) -> void:
	_spectator_ff_override = enabled
	if _spectator_active:
		_spectator_fast_forward = enabled or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT)
		_update_time_scale()
		if is_instance_valid(hud):
			hud.show_spectator_hint(_spectator_fast_forward, spectator_speed_scale)


func add_camera_shake(amount: float) -> void:
	_shake_strength = minf(14.0, maxf(_shake_strength, amount))


func _reset_camera_shake() -> void:
	_shake_strength = 0.0
	if is_instance_valid(camera):
		camera.offset = Vector2.ZERO


func _update_time_scale() -> void:
	if is_inside_tree() and get_tree().paused:
		Engine.time_scale = 1.0
	elif _hitstop_active:
		Engine.time_scale = hitstop_time_scale
	elif _spectator_fast_forward:
		Engine.time_scale = spectator_speed_scale
	else:
		Engine.time_scale = 1.0


func _trigger_hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	_hitstop_token += 1
	var token: int = _hitstop_token
	_hitstop_active = true
	_update_time_scale()
	var timer: SceneTreeTimer = get_tree().create_timer(duration, true, false, true)
	timer.timeout.connect(func() -> void:
		if _hitstop_token == token:
			_hitstop_active = false
			_update_time_scale()
	)


func _reset_hitstop() -> void:
	_hitstop_token += 1
	_hitstop_active = false
	_update_time_scale()


func _reset_spectator_mode() -> void:
	_spectator_active = false
	_spectator_fast_forward = false
	_spectator_ff_override = false
	if is_instance_valid(hud):
		hud.hide_spectator_hint()
	_update_time_scale()


func _set_vignette_danger(intensity: float) -> void:
	if is_instance_valid(vignette_rect) and vignette_rect.material is ShaderMaterial:
		(vignette_rect.material as ShaderMaterial).set_shader_parameter("danger_intensity", clampf(intensity, 0.0, 1.0))


func _set_vignette_ambient_color(col: Color) -> void:
	if is_instance_valid(vignette_rect) and vignette_rect.material is ShaderMaterial:
		(vignette_rect.material as ShaderMaterial).set_shader_parameter("ambient_color", col)


func _play_round_transition() -> void:
	if not is_instance_valid(transition_rect):
		return
	transition_rect.color.a = 0.42
	var tw: Tween = transition_rect.create_tween()
	tw.tween_property(transition_rect, "color:a", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_player_bullets_changed(current: int, maximum: int) -> void:
	var remaining: int = maxi(0, maximum - current)
	hud.update_player_ammo(remaining, maximum)
	player_ammo_changed.emit(remaining, maximum)


func _on_tank_track_stamped(world_pos: Vector2, angle: float) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_track_mark(world_pos, angle)


## Activates Sudden Death (狂暴时刻): halves fire cooldown and boosts new projectile speed by +30%.
func trigger_sudden_death() -> void:
	if sudden_death_active or current_state != GameState.PLAYING:
		return
	sudden_death_active = true
	for t: Tank in _get_surviving_tanks():
		t.set_sudden_death(true, sudden_death_cooldown_scale, sudden_death_bullet_speed_scale)
	hud.show_sudden_death_banner(2.4)
	SfxManager.play_sudden_death()
	add_camera_shake(4.5)


func _is_human_tank_id(tid: int) -> bool:
	return tid == 0 or (player_count == 2 and tid == 1)


func _get_slot_display_name(tid: int) -> String:
	if player_count == 2 and tid == 0:
		return "玩家 1"
	if player_count == 2 and tid == 1:
		return "玩家 2"
	if tid >= 0 and tid < GameConfig.TANK_SLOTS.size():
		return str(GameConfig.TANK_SLOTS[tid]["name"])
	return ""


func _on_any_tank_fired(bullet: Bullet, safe_spawn_pos: Vector2, tank: Tank) -> void:
	var is_missile: bool = is_instance_valid(bullet) and bullet.projectile_kind == &"missile"
	if is_instance_valid(tank) and is_instance_valid(fx_manager):
		fx_manager.spawn_muzzle_flash(safe_spawn_pos, tank.rotation)
		if _is_human_tank_id(tank.tank_id):
			add_camera_shake(shake_shoot_strength * (1.45 if is_missile else 1.0))
	if is_missile:
		SfxManager.play_missile_fire()
	else:
		SfxManager.play_shoot()
	if is_instance_valid(bullet):
		bullet.bounced.connect(_on_bullet_bounced)
		bullet.timed_out.connect(_on_bullet_timed_out)
		if bullet.projectile_kind == &"frag":
			bullet.frag_detonated.connect(_on_frag_detonated)
		elif is_missile:
			bullet.setup_homing(maze_generator, tanks_container)


func _on_any_tank_laser_fired(beam_points: PackedVector2Array, bounce_points: Array, safe_spawn_pos: Vector2, tank: Tank) -> void:
	if is_instance_valid(tank) and is_instance_valid(fx_manager):
		fx_manager.spawn_muzzle_flash(safe_spawn_pos, tank.rotation)
		fx_manager.spawn_laser_beam(beam_points, tank.team_color, bounce_points)
		if _is_human_tank_id(tank.tank_id):
			add_camera_shake(3.2)
	SfxManager.play_laser_fire()
	if is_instance_valid(mechanics_manager) and is_instance_valid(tank):
		mechanics_manager.check_laser_barrel_hits(beam_points, tank.tank_id)


func _on_barrel_exploded(world_pos: Vector2, blast_radius: float, killer_id: int) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_barrel_explosion(world_pos, blast_radius)
	SfxManager.play_explode()
	var near_or_human: bool = _is_near_or_by_player(world_pos, killer_id)
	add_camera_shake(shake_explosion_strength if near_or_human else shake_explosion_strength * 0.42)


func _on_entity_teleported(from_pos: Vector2, to_pos: Vector2, is_tank: bool) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_portal_fx(from_pos, Color("#2DD4BF"))
		fx_manager.spawn_portal_fx(to_pos, Color("#38BDF8"))
	if is_tank or _is_near_or_by_player(from_pos, -1) or _is_near_or_by_player(to_pos, -1):
		SfxManager.play_portal_warp()


func _on_wind_state_changed(active: bool, wind_dir: Vector2) -> void:
	if is_instance_valid(hud):
		hud.set_wind_indicator(active, wind_dir.x)


func _on_missile_intercepted(world_pos: Vector2) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_missile_intercept_fx(world_pos)
	SfxManager.play_frag_burst()
	if _is_near_or_by_player(world_pos, -1):
		add_camera_shake(2.6)


func _on_frag_detonated(world_pos: Vector2, normal: Vector2, owner_ref: Node2D, p_owner_id: int, tint: Color) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_frag_burst(world_pos)
	SfxManager.play_frag_burst()
	var close_or_player: bool = _is_near_or_by_player(world_pos, p_owner_id)
	add_camera_shake(2.8 if close_or_player else 0.9)

	if bullet_scene == null or not is_instance_valid(bullets_container):
		return
	var spawn_origin: Vector2 = world_pos + (normal.normalized() * 5.0 if normal.length_squared() > 0.01 else Vector2.ZERO)
	var base_ang: float = normal.angle() if normal.length_squared() > 0.01 else 0.0
	var count: int = maxi(1, frag_shrapnel_count)
	for i: int in range(count):
		var shrapnel: Bullet = bullet_scene.instantiate() as Bullet
		if shrapnel == null:
			continue
		var dir: Vector2 = Vector2.RIGHT.rotated(base_ang + (TAU * float(i)) / float(count))
		shrapnel.configure_variant(&"shrapnel")
		bullets_container.add_child(shrapnel)
		shrapnel.global_position = spawn_origin
		var shrap_spd: float = 410.0 * (sudden_death_bullet_speed_scale if sudden_death_active else 1.0)
		shrapnel.setup(dir, owner_ref, shrap_spd, tint)
		shrapnel.owner_id = p_owner_id
		shrapnel.bounced.connect(_on_bullet_bounced)
		shrapnel.timed_out.connect(_on_bullet_timed_out)


func _on_any_tank_shield_broken(world_pos: Vector2, tank: Tank) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_shield_break(world_pos)
	SfxManager.play_shield_break()
	var actor_id: int = tank.tank_id if is_instance_valid(tank) else -1
	if _is_near_or_by_player(world_pos, actor_id):
		add_camera_shake(3.5)


func _on_any_tank_equipment_changed(weapon_type: StringName, has_shield: bool, tank: Tank) -> void:
	if not is_instance_valid(tank):
		return
	hud.set_tank_shield(tank.tank_id, has_shield)
	if tank.tank_id == 0:
		hud.update_player_equipment(weapon_type, has_shield)
	elif tank.tank_id == 1:
		hud.update_slot_equipment(1, weapon_type, has_shield)


func _on_pickup_collected(_collector: Tank, pickup_type: StringName, world_pos: Vector2) -> void:
	SfxManager.play_pickup()
	if is_instance_valid(fx_manager):
		var def: Dictionary = GameConfig.PICKUP_DEFS.get(pickup_type, {}) as Dictionary
		var col: Color = def.get("color", Color("#38BDF8")) as Color
		var label_txt: String = "+" + str(def.get("label", "道具"))
		fx_manager.spawn_pickup_fx(world_pos, col, label_txt)


func _is_near_or_by_player(world_pos: Vector2, actor_id: int, excluding: Tank = null) -> bool:
	if _is_human_tank_id(actor_id):
		return true
	if is_instance_valid(_player_tank) and _player_tank.is_alive and _player_tank != excluding:
		if world_pos.distance_to(_player_tank.global_position) < close_explosion_radius:
			return true
	if player_count == 2 and is_instance_valid(_player2_tank) and _player2_tank.is_alive and _player2_tank != excluding:
		if world_pos.distance_to(_player2_tank.global_position) < close_explosion_radius:
			return true
	return false


func _on_bullet_bounced(hit_position: Vector2, normal: Vector2) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_ricochet_spark(hit_position, normal)
	SfxManager.play_bounce()


func _on_bullet_timed_out(world_pos: Vector2) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_bullet_expire_puff(world_pos)
	SfxManager.play_bullet_expire()


func _on_any_tank_destroyed(destroyed_tank: Tank) -> void:
	if is_instance_valid(destroyed_tank) and is_instance_valid(fx_manager):
		fx_manager.spawn_tank_explosion(
			destroyed_tank.global_position,
			destroyed_tank.team_color,
			destroyed_tank.rotation,
			destroyed_tank.get_sprite_texture()
		)

	var alive: Array[Tank] = _get_surviving_tanks(destroyed_tank)
	SfxManager.play_explode()

	var is_player_involved: bool = _is_human_tank_id(destroyed_tank.tank_id) or _is_near_or_by_player(destroyed_tank.global_position, destroyed_tank.last_killer_id, destroyed_tank)
	if is_player_involved:
		add_camera_shake(shake_explosion_strength)
		if current_state == GameState.PLAYING:
			_trigger_hitstop(hitstop_kill_duration * (1.25 if alive.size() <= 1 else 1.0))
	else:
		add_camera_shake(shake_explosion_strength * distant_shake_scale)

	if current_state != GameState.PLAYING:
		return

	_emit_kill_announcements(destroyed_tank, alive.is_empty())

	hud.set_tank_alive(destroyed_tank.tank_id, false)
	if alive.size() == 1:
		if round_delay_timer.is_stopped():
			round_delay_timer.start(round_end_delay)
			hud.show_countdown(round_end_delay)
			round_countdown_started.emit(round_end_delay)
	elif alive.is_empty():
		round_delay_timer.stop()
		hud.hide_countdown()
		_set_vignette_danger(0.0)
		_settle_round(null)


func _emit_kill_announcements(destroyed_tank: Tank, all_eliminated: bool) -> void:
	if not is_instance_valid(destroyed_tank) or not is_instance_valid(hud):
		return
	var victim_name: String = _get_slot_display_name(destroyed_tank.tank_id)
	var killer_id: int = destroyed_tank.last_killer_id
	var killer_name: String = _get_slot_display_name(killer_id) if killer_id >= 0 else ""
	var is_self_kill: bool = killer_id == destroyed_tank.tank_id

	if destroyed_tank.last_kill_bounces >= 3:
		var actor: String = killer_name if not killer_name.is_empty() else victim_name
		hud.show_kill_announcement(
			"🎯 几何大师！",
			"%s · %d 次反弹击杀" % [actor, destroyed_tank.last_kill_bounces],
			Color("#38BDF8"),
			1.5
		)
	if is_self_kill:
		hud.show_kill_announcement(
			"💥 精准自爆！",
			"%s 炸毁了自己" % victim_name,
			Color("#FF6B6B"),
			1.5
		)
	if round_elapsed_time <= 3.0:
		hud.show_kill_announcement(
			"📦 落地成盒！",
			"%s 开局 %.1fs 阵亡" % [victim_name, round_elapsed_time],
			Color("#F59E0B"),
			1.5
		)
	if all_eliminated:
		hud.show_kill_announcement(
			"⚔ 同归于尽！",
			"全员阵亡 · 无人得分",
			Color("#FFD166"),
			1.5
		)


func _on_round_delay_timeout() -> void:
	if current_state != GameState.PLAYING:
		return
	hud.hide_countdown()
	_set_vignette_danger(0.0)
	var alive: Array[Tank] = _get_surviving_tanks()
	if alive.size() == 1:
		_settle_round(alive[0])
	elif alive.is_empty():
		_settle_round(null)


func _settle_round(winner_tank: Tank) -> void:
	if current_state != GameState.PLAYING:
		return

	round_delay_timer.stop()
	hud.hide_countdown()
	_reset_spectator_mode()
	_set_vignette_danger(0.0)

	if winner_tank != null:
		var winner_id: int = winner_tank.tank_id
		var slot: Dictionary = GameConfig.TANK_SLOTS[winner_id]
		var winner_name: String = _get_slot_display_name(winner_id)
		var winner_color: Color = slot["color"]
		scores[winner_id] = int(scores.get(winner_id, 0)) + 1
		hud.update_scores(scores, target_score)
		scores_changed.emit(scores)
		round_finished.emit(winner_id, false, winner_name, winner_color)
		SfxManager.play_round_win()

		if int(scores[winner_id]) >= target_score:
			_set_state(GameState.MATCH_OVER)
			match_finished.emit(winner_id, winner_name, winner_color, scores)
			menu_overlay.show_victory(winner_name, winner_color, scores, target_score, player_count)
			return

		_set_state(GameState.ROUND_OVER)
		hud.show_round_result(winner_name, winner_color, false)
		next_round_timer.start(next_round_banner_delay)
	else:
		round_finished.emit(-1, true, "", Color.WHITE)
		SfxManager.play_draw()
		_set_state(GameState.ROUND_OVER)
		hud.show_round_result("", GameConfig.COLOR_YELLOW, true)
		next_round_timer.start(next_round_banner_delay)


func _on_next_round_timeout() -> void:
	if current_state == GameState.ROUND_OVER:
		start_next_round()


func _set_state(new_state: GameState) -> void:
	current_state = new_state
	state_changed.emit(new_state)
