extends Node
## Main match orchestrator: TITLE (live attract demo) -> PLAYING -> ROUND_OVER -> MATCH_OVER.

enum GameState { TITLE, PLAYING, ROUND_OVER, MATCH_OVER }

signal state_changed(new_state: GameState)
signal scores_changed(scores: Dictionary)
signal round_started(round_num: int)
signal round_countdown_started(duration: float)
signal round_finished(winner_id: int, is_draw: bool, winner_name: String, winner_color: Color)
signal match_finished(winner_id: int, winner_name: String, winner_color: Color, scores: Dictionary)
signal player_ammo_changed(remaining: int, maximum: int)
signal pause_changed(is_paused: bool)

@export var tank_scene: PackedScene = preload("res://scenes/tank/tank.tscn")
@export var target_score: int = 5
@export var round_end_delay: float = 2.5
@export var next_round_banner_delay: float = 1.6

@export_group("Feedback")
@export var shake_shoot_strength: float = 1.6
@export var shake_explosion_strength: float = 9.0
@export var shake_decay: float = 26.0
@export var hitstop_kill_duration: float = 0.04
@export var hitstop_time_scale: float = 0.08

var current_state: GameState = GameState.TITLE
var round_number: int = 0
var scores: Dictionary = {0: 0, 1: 0, 2: 0, 3: 0}

var _player_tank: Tank = null
var _shake_strength: float = 0.0
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _hitstop_token: int = 0
var _countdown_tick_bucket: int = -1

@onready var maze_generator: MazeGenerator = $Arena/MazeRoot
@onready var tanks_container: Node2D = $Arena/TanksContainer
@onready var bullets_container: Node2D = $Arena/BulletsContainer
@onready var fx_manager: FXManager = $Arena/FXContainer
@onready var camera: Camera2D = $Arena/Camera2D
@onready var round_delay_timer: Timer = $RoundDelayTimer
@onready var next_round_timer: Timer = $NextRoundTimer
@onready var attract_reset_timer: Timer = $AttractResetTimer
@onready var vignette_rect: ColorRect = $CanvasLayer/VignetteRect
@onready var hud: HUD = $CanvasLayer/HUD
@onready var transition_rect: ColorRect = $CanvasLayer/TransitionRect
@onready var menu_overlay: MenuOverlay = $CanvasLayer/MenuOverlay


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shake_rng.randomize()
	round_delay_timer.one_shot = true
	round_delay_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	round_delay_timer.timeout.connect(_on_round_delay_timeout)

	next_round_timer.one_shot = true
	next_round_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	next_round_timer.timeout.connect(_on_next_round_timeout)

	attract_reset_timer.one_shot = true
	attract_reset_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	attract_reset_timer.timeout.connect(_on_attract_reset_timeout)

	_connect_menu_signals()
	return_to_title()


func _exit_tree() -> void:
	_reset_hitstop()


func _process(delta: float) -> void:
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
	else:
		_set_vignette_danger(0.0)
		_countdown_tick_bucket = -1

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
		if current_state == GameState.PLAYING or current_state == GameState.ROUND_OVER:
			toggle_pause()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart"):
		if (current_state == GameState.PLAYING or current_state == GameState.ROUND_OVER) and not get_tree().paused:
			skip_current_round()
			get_viewport().set_input_as_handled()


func _connect_menu_signals() -> void:
	menu_overlay.start_match_requested.connect(start_new_match)
	menu_overlay.resume_requested.connect(func() -> void:
		if get_tree().paused:
			toggle_pause()
	)
	menu_overlay.skip_round_requested.connect(skip_current_round)
	menu_overlay.restart_match_requested.connect(func() -> void: start_new_match(target_score))
	menu_overlay.return_to_title_requested.connect(return_to_title)


## Returns to the title screen with a live AI attract-mode demo battle behind the menu.
func return_to_title() -> void:
	get_tree().paused = false
	_reset_hitstop()
	_set_vignette_danger(0.0)
	round_delay_timer.stop()
	next_round_timer.stop()
	attract_reset_timer.stop()
	hud.hide_countdown()
	hud.hide_round_result()
	hud.set_visible_for_match(false)
	_set_state(GameState.TITLE)
	_spawn_preview_arena()
	menu_overlay.show_title(target_score)
	pause_changed.emit(false)


## Starts a fresh match to target_score wins.
func start_new_match(p_target_score: int = -1) -> void:
	if p_target_score > 0:
		target_score = clampi(p_target_score, 1, 15)
	get_tree().paused = false
	_reset_hitstop()
	_set_vignette_danger(0.0)
	round_delay_timer.stop()
	next_round_timer.stop()
	attract_reset_timer.stop()
	scores = {0: 0, 1: 0, 2: 0, 3: 0}
	round_number = 0
	menu_overlay.hide_all()
	hud.set_visible_for_match(true)
	hud.update_scores(scores, target_score)
	scores_changed.emit(scores)
	pause_changed.emit(false)
	start_next_round()


## Skips the active round without changing scores (regenerates maze and respawns).
func skip_current_round() -> void:
	get_tree().paused = false
	_reset_hitstop()
	menu_overlay.hide_all()
	pause_changed.emit(false)
	round_number = maxi(0, round_number - 1)
	start_next_round()


## Generates a fresh random maze and starts the next round.
func start_next_round() -> void:
	get_tree().paused = false
	_reset_hitstop()
	_set_vignette_danger(0.0)
	_countdown_tick_bucket = -1
	round_delay_timer.stop()
	next_round_timer.stop()
	attract_reset_timer.stop()
	round_number += 1

	_clear_children(tanks_container)
	_clear_children(bullets_container)
	fx_manager.clear_all()
	_reset_camera_shake()
	_player_tank = null

	hud.hide_countdown()
	hud.hide_round_result()
	hud.reset_all_alive()
	hud.set_round_number(round_number, target_score)
	hud.update_scores(scores, target_score)

	_play_round_transition()
	maze_generator.generate()
	maze_generator.fit_camera(camera, Vector2(1280.0, 720.0), GameConfig.HUD_TOP_BAR_HEIGHT)
	var spawns: Array[Dictionary] = _spawn_combatants(false)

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
	pause_changed.emit(new_paused)


func _spawn_preview_arena() -> void:
	attract_reset_timer.stop()
	_clear_children(tanks_container)
	_clear_children(bullets_container)
	fx_manager.clear_all()
	_reset_camera_shake()
	_player_tank = null
	maze_generator.generate()
	maze_generator.fit_camera(camera, Vector2(1280.0, 720.0), GameConfig.HUD_TOP_BAR_HEIGHT)
	_spawn_combatants(true)


func _spawn_combatants(demo_mode: bool) -> Array[Dictionary]:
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
		tank.track_stamped.connect(_on_tank_track_stamped)
		tank.tank_destroyed.connect(_on_any_tank_destroyed)

		if (not demo_mode) and bool(slot["is_player"]):
			var player_ctrl := PlayerController.new()
			player_ctrl.name = "PlayerController"
			tank.set_controller(player_ctrl)
			tank.active_bullets_changed.connect(_on_player_bullets_changed)
			tank.set_player_indicator(true)
			tank.show_spawn_beacon("P1", 1.6)
			_player_tank = tank
			_on_player_bullets_changed(0, tank.max_active_bullets)
		else:
			var bot_ctrl := BotController.new()
			var p_name: StringName = &"aggro" if bool(slot["is_player"]) else (slot["personality"] as StringName)
			bot_ctrl.name = "BotController_%s" % String(p_name)
			bot_ctrl.apply_personality(p_name)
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


func add_camera_shake(amount: float) -> void:
	_shake_strength = minf(14.0, maxf(_shake_strength, amount))


func _reset_camera_shake() -> void:
	_shake_strength = 0.0
	if is_instance_valid(camera):
		camera.offset = Vector2.ZERO


func _trigger_hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	_hitstop_token += 1
	var token: int = _hitstop_token
	Engine.time_scale = hitstop_time_scale
	var timer: SceneTreeTimer = get_tree().create_timer(duration, true, false, true)
	timer.timeout.connect(func() -> void:
		if _hitstop_token == token:
			Engine.time_scale = 1.0
	)


func _reset_hitstop() -> void:
	_hitstop_token += 1
	Engine.time_scale = 1.0


func _set_vignette_danger(intensity: float) -> void:
	if is_instance_valid(vignette_rect) and vignette_rect.material is ShaderMaterial:
		(vignette_rect.material as ShaderMaterial).set_shader_parameter("danger_intensity", clampf(intensity, 0.0, 1.0))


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


func _on_any_tank_fired(bullet: Bullet, tank: Tank) -> void:
	if is_instance_valid(tank) and is_instance_valid(fx_manager):
		fx_manager.spawn_muzzle_flash(tank.muzzle.global_position, tank.rotation)
		if current_state != GameState.TITLE and tank.tank_id == 0:
			add_camera_shake(shake_shoot_strength)
	if current_state != GameState.TITLE:
		SfxManager.play_shoot()
	if is_instance_valid(bullet):
		bullet.bounced.connect(_on_bullet_bounced)
		bullet.timed_out.connect(_on_bullet_timed_out)


func _on_bullet_bounced(hit_position: Vector2, normal: Vector2) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_ricochet_spark(hit_position, normal)
	if current_state != GameState.TITLE:
		SfxManager.play_bounce()


func _on_bullet_timed_out(world_pos: Vector2) -> void:
	if is_instance_valid(fx_manager):
		fx_manager.spawn_bullet_expire_puff(world_pos)
	if current_state != GameState.TITLE:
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
	if current_state == GameState.TITLE:
		if alive.size() <= 1 and attract_reset_timer.is_stopped():
			attract_reset_timer.start(2.0)
		return

	SfxManager.play_explode()
	add_camera_shake(shake_explosion_strength)
	if current_state == GameState.PLAYING:
		_trigger_hitstop(hitstop_kill_duration * (1.25 if alive.size() <= 1 else 1.0))

	if current_state != GameState.PLAYING:
		return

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


func _on_attract_reset_timeout() -> void:
	if current_state == GameState.TITLE:
		_spawn_preview_arena()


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
	_set_vignette_danger(0.0)

	if winner_tank != null:
		var winner_id: int = winner_tank.tank_id
		var slot: Dictionary = GameConfig.TANK_SLOTS[winner_id]
		var winner_name: String = str(slot["name"])
		var winner_color: Color = slot["color"]
		scores[winner_id] = int(scores.get(winner_id, 0)) + 1
		hud.update_scores(scores, target_score)
		scores_changed.emit(scores)
		round_finished.emit(winner_id, false, winner_name, winner_color)
		SfxManager.play_round_win()

		if int(scores[winner_id]) >= target_score:
			_set_state(GameState.MATCH_OVER)
			match_finished.emit(winner_id, winner_name, winner_color, scores)
			menu_overlay.show_victory(winner_name, winner_color, scores, target_score)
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
