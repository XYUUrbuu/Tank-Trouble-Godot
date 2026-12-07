class_name TitleCover
extends Control

## High-tech interactive tactical cover screen with mouse-reactive shader,
## magnetic constellation network, targeting reticle, and live-aiming faction pods.

signal start_match_requested(target_score: int, map_size_preset: StringName)

@export var mouse_smooth_speed: float = 14.0
@export var node_count: int = 38
@export var constellation_link_dist: float = 155.0
@export var cursor_influence_radius: float = 185.0
@export var parallax_hero_strength: float = 14.0
@export var parallax_bg_strength: float = 28.0

const SCORE_PRESETS: Array[int] = [3, 5, 7, 10]
const MAP_SIZE_PRESETS: Array[Dictionary] = [
	{"id": &"random", "label": "随机 (8×6~12×8)"},
	{"id": &"small", "label": "小 8×6"},
	{"id": &"medium", "label": "中 10×7"},
	{"id": &"large", "label": "大 12×8"},
]
const DEFAULT_ACCENT: Color = Color("#38BDF8")
const DEFAULT_SECONDARY: Color = Color("#1D5B9E")
const TRAIL_MAX_POINTS: int = 14

@onready var shader_bg: ColorRect = $ShaderBg
@onready var bg_vector_canvas: Control = $BgVectorCanvas
@onready var corner_hud: Control = $CornerHud
@onready var hero_parallax_root: Control = $HeroParallaxRoot
@onready var divider_track: Control = $HeroParallaxRoot/HeroCenter/MainColumn/BrandBox/DividerTrack
@onready var factions_row: HBoxContainer = $HeroParallaxRoot/HeroCenter/MainColumn/FactionsRow
@onready var console_panel: PanelContainer = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel
@onready var presets_box: HBoxContainer = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel/Margin/VBox/ScoreRow/PresetsBox
@onready var minus_button: Button = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel/Margin/VBox/ScoreRow/MinusButton
@onready var target_score_value: Label = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel/Margin/VBox/ScoreRow/TargetScoreValue
@onready var plus_button: Button = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel/Margin/VBox/ScoreRow/PlusButton
@onready var map_size_presets_box: HBoxContainer = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel/Margin/VBox/MapSizeRow/MapSizePresetsBox
@onready var start_button: Button = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel/Margin/VBox/ActionRow/StartButton
@onready var sheen_bar: ColorRect = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel/Margin/VBox/ActionRow/StartButton/SheenBar
@onready var mute_button: Button = $HeroParallaxRoot/HeroCenter/MainColumn/ConsolePanel/Margin/VBox/ActionRow/MuteButton
@onready var fg_reticle_canvas: Control = $FgReticleCanvas

var _target_score: int = GameConfig.DEFAULT_WIN_SCORE
var _map_size_preset: StringName = &"random"
var _rng := RandomNumberGenerator.new()
var _elapsed: float = 0.0
var _raw_mouse_pos: Vector2 = Vector2(640.0, 360.0)
var _smooth_mouse_pos: Vector2 = Vector2(640.0, 360.0)
var _mouse_uv: Vector2 = Vector2(0.5, 0.5)
var _current_accent: Color = DEFAULT_ACCENT
var _target_accent: Color = DEFAULT_ACCENT
var _hero_offset: Vector2 = Vector2.ZERO
var _hovered_slot_idx: int = -1
var _pod_style_update_count: int = 0
var _is_launching: bool = false
var _launch_tween: Tween = null
var _click_timer: float = 10.0
var _click_active: float = 0.0

var _nodes: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _trail_points: Array[Vector2] = []
var _faction_pods: Array[Dictionary] = []
var _preset_buttons: Dictionary = {}
var _map_size_buttons: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()

	bg_vector_canvas.draw.connect(_on_bg_canvas_draw)
	fg_reticle_canvas.draw.connect(_on_fg_canvas_draw)
	divider_track.draw.connect(_on_divider_draw)

	_style_console_panel()
	_build_faction_pods()
	_build_score_presets()
	_build_map_size_presets()
	_setup_buttons()
	_init_constellation_nodes()

	var vp_size: Vector2 = _get_canvas_size()
	_raw_mouse_pos = vp_size * 0.5
	_smooth_mouse_pos = _raw_mouse_pos
	_mouse_uv = Vector2(0.5, 0.5)
	_refresh_target_score_ui()
	_refresh_map_size_ui()
	_refresh_mute_button()
	_sync_shader_uniforms()


func _process(delta: float) -> void:
	if not visible:
		return

	_elapsed += delta
	var vp_size: Vector2 = _get_canvas_size()
	var smooth_alpha: float = minf(1.0, delta * mouse_smooth_speed)
	_smooth_mouse_pos = _smooth_mouse_pos.lerp(_raw_mouse_pos, smooth_alpha)
	_mouse_uv = Vector2(
		clampf(_smooth_mouse_pos.x / maxf(vp_size.x, 1.0), 0.0, 1.0),
		clampf(_smooth_mouse_pos.y / maxf(vp_size.y, 1.0), 0.0, 1.0)
	)
	_current_accent = _current_accent.lerp(_target_accent, minf(1.0, delta * 9.0))

	if _click_active > 0.5:
		_click_timer += delta
		if _click_timer >= 2.0:
			_click_active = 0.0

	var centered: Vector2 = Vector2(0.5, 0.5) - _mouse_uv
	_hero_offset = centered * parallax_hero_strength
	if not _is_launching:
		hero_parallax_root.position = _hero_offset

	_update_constellation_nodes(delta, vp_size)
	_update_ripples_and_sparks(delta)
	_update_trail_points()
	_update_faction_pods(delta)
	_update_sheen_sweep()
	_sync_shader_uniforms()

	bg_vector_canvas.queue_redraw()
	fg_reticle_canvas.queue_redraw()
	divider_track.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or _is_launching:
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_raw_mouse_pos = mm.position
		_update_hovered_slot_from_pos(_raw_mouse_pos)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_raw_mouse_pos = mb.position
			_update_hovered_slot_from_pos(_raw_mouse_pos)
			_trigger_click_fx(mb.position, _current_accent, false)


## Shows the interactive cover screen and resets input/shader state cleanly.
func show_cover(current_target_score: int, current_map_size: StringName = &"") -> void:
	if _launch_tween != null and _launch_tween.is_valid():
		_launch_tween.kill()
		_launch_tween = null

	_is_launching = false
	_target_score = clampi(current_target_score, 1, 15)
	if current_map_size != &"":
		_map_size_preset = current_map_size
	_hovered_slot_idx = -1
	for entry: Dictionary in _faction_pods:
		entry["hover_blend"] = 0.0
		(entry["card"] as PanelContainer).scale = Vector2.ONE
		if bool(entry.get("applied_hovered", false)):
			_apply_pod_hover_visuals(entry, false)
	_target_accent = DEFAULT_ACCENT
	_current_accent = DEFAULT_ACCENT
	_click_active = 0.0
	_click_timer = 10.0
	_ripples.clear()
	_sparks.clear()
	_trail_points.clear()

	modulate = Color.WHITE
	scale = Vector2.ONE
	hero_parallax_root.modulate = Color.WHITE
	hero_parallax_root.scale = Vector2.ONE
	hero_parallax_root.position = Vector2.ZERO

	var vp_size: Vector2 = _get_canvas_size()
	var global_mouse: Vector2 = get_viewport().get_mouse_position() if get_viewport() != null else vp_size * 0.5
	if global_mouse.x > 0.0 or global_mouse.y > 0.0:
		_raw_mouse_pos = global_mouse
	else:
		_raw_mouse_pos = vp_size * 0.5
	_smooth_mouse_pos = _raw_mouse_pos
	_mouse_uv = Vector2(
		clampf(_smooth_mouse_pos.x / maxf(vp_size.x, 1.0), 0.0, 1.0),
		clampf(_smooth_mouse_pos.y / maxf(vp_size.y, 1.0), 0.0, 1.0)
	)

	visible = true
	set_process(true)
	set_process_input(true)
	_refresh_target_score_ui()
	_refresh_map_size_ui()
	_refresh_mute_button()
	_sync_shader_uniforms()
	start_button.grab_focus()


## Hides the cover screen and halts shader/canvas updates so combat has zero overhead.
func hide_cover() -> void:
	if _launch_tween != null and _launch_tween.is_valid():
		_launch_tween.kill()
		_launch_tween = null
	_is_launching = false
	visible = false
	set_process(false)
	set_process_input(false)


## Test/automation helper: simulates cursor movement to pos in screen pixels.
func simulate_mouse_move(pos: Vector2) -> void:
	_raw_mouse_pos = pos
	_smooth_mouse_pos = pos
	var vp_size: Vector2 = _get_canvas_size()
	_mouse_uv = Vector2(
		clampf(pos.x / maxf(vp_size.x, 1.0), 0.0, 1.0),
		clampf(pos.y / maxf(vp_size.y, 1.0), 0.0, 1.0)
	)
	_update_hovered_slot_from_pos(pos)
	_current_accent = _target_accent
	_sync_shader_uniforms()


## Test/automation helper: simulates a left mouse click at pos in screen pixels.
func simulate_click(pos: Vector2) -> void:
	simulate_mouse_move(pos)
	_trigger_click_fx(pos, _current_accent, true)
	_sync_shader_uniforms()


func get_target_score() -> int:
	return _target_score


func get_map_size_preset() -> StringName:
	return _map_size_preset


func get_tank_sprite_rotations() -> Array[float]:
	var rots: Array[float] = []
	for entry: Dictionary in _faction_pods:
		var sprite: Sprite2D = entry["tank_sprite"] as Sprite2D
		rots.append(sprite.rotation)
	return rots


func get_ripple_count() -> int:
	return _ripples.size()


func get_shader_mouse_uv() -> Vector2:
	var mat: ShaderMaterial = shader_bg.material as ShaderMaterial
	if mat != null:
		return mat.get_shader_parameter("mouse_uv") as Vector2
	return _mouse_uv


func get_shader_accent_color() -> Color:
	var mat: ShaderMaterial = shader_bg.material as ShaderMaterial
	if mat != null:
		var param: Variant = mat.get_shader_parameter("accent_color")
		if param is Color:
			return param as Color
		if param is Vector3:
			var v: Vector3 = param as Vector3
			return Color(v.x, v.y, v.z, 1.0)
	return _current_accent


func get_hero_offset() -> Vector2:
	return _hero_offset


func get_pod_style_update_count() -> int:
	return _pod_style_update_count


func _get_sfx() -> Node:
	return get_node_or_null("/root/SfxManager")


func _get_canvas_size() -> Vector2:
	var s: Vector2 = size
	if s.x < 10.0 or s.y < 10.0:
		var vp: Viewport = get_viewport()
		if vp != null:
			s = vp.get_visible_rect().size
	if s.x < 10.0 or s.y < 10.0:
		s = Vector2(1280.0, 720.0)
	return s


func _style_console_panel() -> void:
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.055, 0.082, 0.135, 0.86)
	panel_sb.border_color = Color(0.22, 0.72, 0.98, 0.45)
	panel_sb.set_border_width_all(1)
	panel_sb.set_corner_radius_all(12)
	panel_sb.shadow_color = Color(0.02, 0.04, 0.09, 0.55)
	panel_sb.shadow_size = 18
	console_panel.add_theme_stylebox_override("panel", panel_sb)


func _build_faction_pods() -> void:
	for child: Node in factions_row.get_children():
		factions_row.remove_child(child)
		child.queue_free()
	_faction_pods.clear()

	for i: int in range(GameConfig.TANK_SLOTS.size()):
		var slot: Dictionary = GameConfig.TANK_SLOTS[i]
		var col: Color = slot["color"] as Color
		var is_player: bool = bool(slot["is_player"])

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(212.0, 128.0)
		card.pivot_offset = Vector2(106.0, 64.0)
		card.mouse_filter = Control.MOUSE_FILTER_PASS

		var sb_normal := StyleBoxFlat.new()
		sb_normal.bg_color = Color(0.065, 0.098, 0.158, 0.78)
		sb_normal.border_color = Color(col.r, col.g, col.b, 0.42)
		sb_normal.set_border_width_all(1)
		sb_normal.set_corner_radius_all(10)

		var sb_hover := StyleBoxFlat.new()
		sb_hover.bg_color = Color(0.085, 0.132, 0.212, 0.92)
		sb_hover.border_color = col.lightened(0.22)
		sb_hover.set_border_width_all(2)
		sb_hover.set_corner_radius_all(10)
		sb_hover.shadow_color = Color(col.r, col.g, col.b, 0.32)
		sb_hover.shadow_size = 10

		card.add_theme_stylebox_override("panel", sb_normal)
		factions_row.add_child(card)

		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 12)
		margin.add_theme_constant_override("margin_right", 12)
		margin.add_theme_constant_override("margin_top", 9)
		margin.add_theme_constant_override("margin_bottom", 9)
		card.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 2)
		margin.add_child(vbox)

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 6)
		vbox.add_child(top_row)

		var tag_lbl := Label.new()
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_lbl.text = "0%d // %s" % [i + 1, "PLAYER" if is_player else "AI BOT"]
		tag_lbl.add_theme_font_size_override("font_size", 11)
		tag_lbl.add_theme_color_override("font_color", col.lightened(0.28))
		top_row.add_child(tag_lbl)

		var role_lbl := Label.new()
		role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		role_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		role_lbl.text = String(slot["role_label"])
		role_lbl.add_theme_font_size_override("font_size", 12)
		role_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
		top_row.add_child(role_lbl)

		var tank_viewport := Control.new()
		tank_viewport.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tank_viewport.custom_minimum_size = Vector2(180.0, 58.0)
		tank_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(tank_viewport)

		var pivot := Node2D.new()
		pivot.position = Vector2(90.0, 29.0)
		tank_viewport.add_child(pivot)

		tank_viewport.resized.connect(func() -> void:
			pivot.position = tank_viewport.size * 0.5
		)

		var tex_path: String = String(slot["texture"])
		var tex: Texture2D = load(tex_path) if ResourceLoader.exists(tex_path) else null

		var shadow_sprite := Sprite2D.new()
		shadow_sprite.position = Vector2(4.0, 6.0)
		shadow_sprite.scale = Vector2(0.76, 0.76)
		shadow_sprite.modulate = Color(0.0, 0.0, 0.0, 0.40)
		if tex != null:
			shadow_sprite.texture = tex
		pivot.add_child(shadow_sprite)

		var tank_sprite := Sprite2D.new()
		tank_sprite.scale = Vector2(0.76, 0.76)
		if tex != null:
			tank_sprite.texture = tex
		pivot.add_child(tank_sprite)

		var bottom_row := HBoxContainer.new()
		bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bottom_row.add_theme_constant_override("separation", 6)
		vbox.add_child(bottom_row)

		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.text = String(slot["name"])
		name_lbl.add_theme_font_size_override("font_size", 16)
		name_lbl.add_theme_color_override("font_color", Color("#F1F5F9"))
		bottom_row.add_child(name_lbl)

		var status_lbl := Label.new()
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		status_lbl.text = "AIMING"
		status_lbl.add_theme_font_size_override("font_size", 11)
		status_lbl.add_theme_color_override("font_color", Color("#64748B"))
		bottom_row.add_child(status_lbl)

		var idx: int = i
		card.mouse_entered.connect(func() -> void: _set_hovered_slot(idx, true))
		card.mouse_exited.connect(func() -> void:
			if _hovered_slot_idx == idx:
				_set_hovered_slot(-1, false)
		)

		_faction_pods.append({
			"idx": idx,
			"card": card,
			"sb_normal": sb_normal,
			"sb_hover": sb_hover,
			"pivot": pivot,
			"tank_sprite": tank_sprite,
			"shadow_sprite": shadow_sprite,
			"status_lbl": status_lbl,
			"color": col,
			"hover_blend": 0.0,
			"applied_hovered": false,
		})


func _build_score_presets() -> void:
	for child: Node in presets_box.get_children():
		presets_box.remove_child(child)
		child.queue_free()
	_preset_buttons.clear()

	for val: int in SCORE_PRESETS:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(54.0, 34.0)
		btn.text = "%d 分" % val
		btn.add_theme_font_size_override("font_size", 14)
		var v: int = val
		btn.pressed.connect(func() -> void: _select_target_score(v))
		_bind_button_feedback(btn, false)
		presets_box.add_child(btn)
		_preset_buttons[val] = btn


func _build_map_size_presets() -> void:
	if not is_instance_valid(map_size_presets_box):
		return
	for child: Node in map_size_presets_box.get_children():
		map_size_presets_box.remove_child(child)
		child.queue_free()
	_map_size_buttons.clear()

	for spec: Dictionary in MAP_SIZE_PRESETS:
		var preset_id: StringName = spec["id"] as StringName
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(138.0 if preset_id == &"random" else 82.0, 34.0)
		btn.text = str(spec["label"])
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void: _select_map_size(preset_id))
		_bind_button_feedback(btn, false)
		map_size_presets_box.add_child(btn)
		_map_size_buttons[preset_id] = btn


func _setup_buttons() -> void:
	minus_button.pressed.connect(func() -> void: _select_target_score(_target_score - 1))
	plus_button.pressed.connect(func() -> void: _select_target_score(_target_score + 1))
	mute_button.pressed.connect(_on_mute_pressed)
	start_button.pressed.connect(_on_start_pressed)

	_apply_pill_style(minus_button, Color(0.10, 0.145, 0.225, 0.92), Color(0.26, 0.45, 0.68, 0.72), 7, 1)
	_apply_pill_style(plus_button, Color(0.10, 0.145, 0.225, 0.92), Color(0.26, 0.45, 0.68, 0.72), 7, 1)
	_apply_pill_style(mute_button, Color(0.10, 0.145, 0.225, 0.92), Color(0.32, 0.48, 0.68, 0.75), 9, 1)
	_apply_pill_style(start_button, Color(0.09, 0.42, 0.78, 0.96), Color("#5CE1FF"), 10, 2)

	start_button.add_theme_font_size_override("font_size", 20)
	start_button.add_theme_color_override("font_color", Color("#F8FAFC"))
	mute_button.add_theme_font_size_override("font_size", 15)

	_bind_button_feedback(minus_button, false)
	_bind_button_feedback(plus_button, false)
	_bind_button_feedback(mute_button, false)
	_bind_button_feedback(start_button, true)


func _bind_button_feedback(btn: Button, accent_hover: bool) -> void:
	btn.pivot_offset = btn.custom_minimum_size * 0.5
	btn.resized.connect(func() -> void: btn.pivot_offset = btn.size * 0.5)
	btn.mouse_entered.connect(func() -> void:
		var sfx := _get_sfx()
		if sfx != null:
			sfx.call("play_ui_hover")
		if accent_hover:
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(btn, "scale", Vector2(1.03, 1.03), 0.10)
	)
	btn.mouse_exited.connect(func() -> void:
		if accent_hover:
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(btn, "scale", Vector2.ONE, 0.10)
	)


func _apply_pill_style(
	btn: Button,
	bg_col: Color,
	border_col: Color,
	corner_radius: int = 8,
	border_w: int = 1
) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.border_color = border_col
	normal.set_border_width_all(border_w)
	normal.set_corner_radius_all(corner_radius)
	normal.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.22)
	normal.shadow_size = 6 if border_w >= 2 else 0

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.lightened(0.14)
	hover.border_color = border_col.lightened(0.25)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_col.darkened(0.14)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)


func _select_target_score(new_score: int) -> void:
	_target_score = clampi(new_score, 1, 15)
	_refresh_target_score_ui()
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_ui_click")


func _style_preset_pill(btn: Button, active: bool) -> void:
	if active:
		_apply_pill_style(btn, Color(0.11, 0.42, 0.72, 0.95), Color("#38BDF8"), 7, 2)
		btn.add_theme_color_override("font_color", Color("#F8FAFC"))
	else:
		_apply_pill_style(btn, Color(0.08, 0.115, 0.18, 0.85), Color(0.22, 0.34, 0.50, 0.65), 7, 1)
		btn.add_theme_color_override("font_color", Color("#94A3B8"))


func _refresh_target_score_ui() -> void:
	target_score_value.text = "%d 分" % _target_score
	minus_button.disabled = _target_score <= 1
	plus_button.disabled = _target_score >= 15

	for val_key: Variant in _preset_buttons.keys():
		var val: int = int(val_key)
		var btn: Button = _preset_buttons[val_key] as Button
		_style_preset_pill(btn, val == _target_score)


func _select_map_size(preset_id: StringName) -> void:
	_map_size_preset = preset_id
	_refresh_map_size_ui()
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_ui_click")


func _refresh_map_size_ui() -> void:
	for key_var: Variant in _map_size_buttons.keys():
		var pid: StringName = key_var as StringName
		var btn: Button = _map_size_buttons[key_var] as Button
		_style_preset_pill(btn, pid == _map_size_preset)


func _on_mute_pressed() -> void:
	var sfx := _get_sfx()
	if sfx != null:
		var now_muted: bool = bool(sfx.call("toggle_mute"))
		if not now_muted:
			sfx.call("play_ui_click")
	_refresh_mute_button()


func _refresh_mute_button() -> void:
	var sfx := _get_sfx()
	var muted: bool = bool(sfx.get("is_muted")) if sfx != null else false
	mute_button.text = "音效: 关" if muted else "音效: 开"


func _on_start_pressed() -> void:
	if _is_launching:
		return
	_is_launching = true
	var center_pos: Vector2 = start_button.global_position + start_button.size * 0.5
	_trigger_click_fx(center_pos, Color("#38BDF8"), true)

	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_match_start")

	if _launch_tween != null and _launch_tween.is_valid():
		_launch_tween.kill()
	hero_parallax_root.pivot_offset = _get_canvas_size() * 0.5
	_launch_tween = create_tween()
	_launch_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_launch_tween.set_parallel(true)
	_launch_tween.tween_property(hero_parallax_root, "scale", Vector2(1.03, 1.03), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_launch_tween.tween_property(hero_parallax_root, "modulate:a", 0.0, 0.20)
	_launch_tween.chain().tween_callback(func() -> void:
		start_match_requested.emit(_target_score, _map_size_preset)
	)


func _apply_pod_hover_visuals(entry: Dictionary, is_hovered: bool) -> void:
	entry["applied_hovered"] = is_hovered
	var card: PanelContainer = entry["card"] as PanelContainer
	var sb: StyleBoxFlat = (entry["sb_hover"] if is_hovered else entry["sb_normal"]) as StyleBoxFlat
	card.add_theme_stylebox_override("panel", sb)

	var status_lbl: Label = entry["status_lbl"] as Label
	var col: Color = entry["color"] as Color
	if is_hovered:
		status_lbl.text = "锁定追踪 · ACTIVE"
		status_lbl.add_theme_color_override("font_color", col.lightened(0.28))
	else:
		status_lbl.text = "AIMING"
		status_lbl.add_theme_color_override("font_color", Color("#64748B"))
	_pod_style_update_count += 1


func _set_hovered_slot(idx: int, play_sound: bool) -> void:
	var prev_idx: int = _hovered_slot_idx
	if prev_idx == idx:
		return
	_hovered_slot_idx = idx
	if prev_idx >= 0 and prev_idx < _faction_pods.size():
		_apply_pod_hover_visuals(_faction_pods[prev_idx], false)
	if idx >= 0 and idx < _faction_pods.size():
		_apply_pod_hover_visuals(_faction_pods[idx], true)
		var col: Color = _faction_pods[idx]["color"] as Color
		_target_accent = col.lightened(0.18)
		if play_sound:
			var sfx := _get_sfx()
			if sfx != null:
				sfx.call("play_ui_hover")
	else:
		_target_accent = DEFAULT_ACCENT


func _update_hovered_slot_from_pos(pos: Vector2) -> void:
	var hit_idx: int = -1
	for entry: Dictionary in _faction_pods:
		var card: PanelContainer = entry["card"] as PanelContainer
		if card.get_global_rect().has_point(pos):
			hit_idx = int(entry["idx"])
			break
	_set_hovered_slot(hit_idx, false)


func _init_constellation_nodes() -> void:
	_nodes.clear()
	var vp_size: Vector2 = _get_canvas_size()
	for _i: int in range(node_count):
		var home := Vector2(
			_rng.randf_range(36.0, vp_size.x - 36.0),
			_rng.randf_range(36.0, vp_size.y - 36.0)
		)
		var vel := Vector2.from_angle(_rng.randf_range(0.0, TAU)) * _rng.randf_range(10.0, 26.0)
		_nodes.append({
			"home": home,
			"pos": home,
			"vel": vel,
			"radius": _rng.randf_range(1.8, 3.3),
			"phase": _rng.randf_range(0.0, TAU),
		})


func _update_constellation_nodes(delta: float, vp_size: Vector2) -> void:
	var bg_shift: Vector2 = (Vector2(0.5, 0.5) - _mouse_uv) * parallax_bg_strength * 0.45
	for n: Dictionary in _nodes:
		var home: Vector2 = n["home"] as Vector2
		var vel: Vector2 = n["vel"] as Vector2
		home += vel * delta
		if home.x < 24.0:
			home.x = 24.0
			vel.x = absf(vel.x)
		elif home.x > vp_size.x - 24.0:
			home.x = vp_size.x - 24.0
			vel.x = -absf(vel.x)
		if home.y < 24.0:
			home.y = 24.0
			vel.y = absf(vel.y)
		elif home.y > vp_size.y - 24.0:
			home.y = vp_size.y - 24.0
			vel.y = -absf(vel.y)

		n["home"] = home
		n["vel"] = vel

		var target_pos: Vector2 = home + bg_shift
		var to_mouse: Vector2 = _smooth_mouse_pos - target_pos
		var dist: float = to_mouse.length()
		if dist > 1.0 and dist < cursor_influence_radius:
			var t: float = 1.0 - (dist / cursor_influence_radius)
			target_pos += to_mouse.normalized() * (t * t * 34.0)

		n["pos"] = (n["pos"] as Vector2).lerp(target_pos, minf(1.0, delta * 9.0))


func _trigger_click_fx(pos: Vector2, col: Color, silent: bool) -> void:
	var vp_size: Vector2 = _get_canvas_size()
	_click_timer = 0.0
	_click_active = 1.0
	if shader_bg.material is ShaderMaterial:
		var mat := shader_bg.material as ShaderMaterial
		mat.set_shader_parameter("click_uv", Vector2(
			clampf(pos.x / maxf(vp_size.x, 1.0), 0.0, 1.0),
			clampf(pos.y / maxf(vp_size.y, 1.0), 0.0, 1.0)
		))

	_ripples.append({
		"pos": pos,
		"age": 0.0,
		"duration": 0.85,
		"max_radius": 175.0,
		"color": col,
	})
	for i: int in range(10):
		var ang: float = (TAU / 10.0) * float(i) + _rng.randf_range(-0.22, 0.22)
		var spd: float = _rng.randf_range(95.0, 220.0)
		_sparks.append({
			"pos": pos,
			"vel": Vector2.from_angle(ang) * spd,
			"age": 0.0,
			"duration": _rng.randf_range(0.32, 0.52),
			"color": col.lightened(0.25),
		})

	if not silent:
		var sfx := _get_sfx()
		if sfx != null:
			sfx.call("play_radar_ping")


func _update_ripples_and_sparks(delta: float) -> void:
	for i: int in range(_ripples.size() - 1, -1, -1):
		var r: Dictionary = _ripples[i]
		var age: float = float(r["age"]) + delta
		r["age"] = age
		if age >= float(r["duration"]):
			_ripples.remove_at(i)

	for i: int in range(_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _sparks[i]
		var age: float = float(sp["age"]) + delta
		sp["age"] = age
		if age >= float(sp["duration"]):
			_sparks.remove_at(i)
			continue
		var vel: Vector2 = (sp["vel"] as Vector2) * (1.0 - minf(delta * 4.5, 0.9))
		sp["vel"] = vel
		sp["pos"] = (sp["pos"] as Vector2) + vel * delta


func _update_trail_points() -> void:
	if _trail_points.is_empty():
		_trail_points.append(_smooth_mouse_pos)
		return
	var last_pt: Vector2 = _trail_points[_trail_points.size() - 1]
	if last_pt.distance_to(_smooth_mouse_pos) >= 2.0:
		_trail_points.append(_smooth_mouse_pos)
	elif _trail_points.size() > 1:
		_trail_points.pop_front()
	while _trail_points.size() > TRAIL_MAX_POINTS:
		_trail_points.pop_front()


func _update_faction_pods(delta: float) -> void:
	for entry: Dictionary in _faction_pods:
		var idx: int = int(entry["idx"])
		var is_hovered: bool = idx == _hovered_slot_idx
		var blend: float = lerpf(float(entry["hover_blend"]), 1.0 if is_hovered else 0.0, minf(1.0, delta * 12.0))
		entry["hover_blend"] = blend

		var card: PanelContainer = entry["card"] as PanelContainer
		var target_scale: float = lerpf(1.0, 1.045, blend)
		if absf(card.scale.x - target_scale) >= 0.0005:
			card.scale = Vector2(target_scale, target_scale)

		var pivot: Node2D = entry["pivot"] as Node2D
		var tank_sprite: Sprite2D = entry["tank_sprite"] as Sprite2D
		var shadow_sprite: Sprite2D = entry["shadow_sprite"] as Sprite2D
		var aim_vec: Vector2 = _smooth_mouse_pos - pivot.global_position
		if aim_vec.length_squared() > 4.0:
			var target_angle: float = aim_vec.angle()
			tank_sprite.rotation = lerp_angle(tank_sprite.rotation, target_angle, minf(1.0, delta * 12.0))
			shadow_sprite.rotation = tank_sprite.rotation


func _update_sheen_sweep() -> void:
	var btn_w: float = maxf(start_button.size.x, start_button.custom_minimum_size.x)
	var btn_h: float = maxf(start_button.size.y, start_button.custom_minimum_size.y)
	var t: float = fmod(_elapsed * 0.65, 1.8) / 1.1
	sheen_bar.size = Vector2(54.0, btn_h + 8.0)
	if t <= 1.0:
		sheen_bar.visible = true
		sheen_bar.position = Vector2(lerpf(-64.0, btn_w + 16.0, t), -4.0)
	else:
		sheen_bar.visible = false


func _sync_shader_uniforms() -> void:
	var mat := shader_bg.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("resolution", _get_canvas_size())
	mat.set_shader_parameter("mouse_uv", _mouse_uv)
	mat.set_shader_parameter("accent_color", Vector3(_current_accent.r, _current_accent.g, _current_accent.b))
	var sec := _current_accent.darkened(0.45)
	mat.set_shader_parameter("secondary_color", Vector3(sec.r, sec.g, sec.b))
	mat.set_shader_parameter("click_time", _click_timer)
	mat.set_shader_parameter("click_active", _click_active)


func _on_bg_canvas_draw() -> void:
	var vp_size: Vector2 = _get_canvas_size()
	var bg_shift: Vector2 = (Vector2(0.5, 0.5) - _mouse_uv) * parallax_bg_strength
	var center: Vector2 = vp_size * 0.5 + bg_shift * 0.65

	# Counter-rotating tactical radar rings centered behind hero title
	var outer_r: float = minf(vp_size.x, vp_size.y) * 0.42
	var inner_r: float = outer_r * 0.72
	var ring_col := Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.14)
	var dim_col := Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.08)

	bg_vector_canvas.draw_arc(center, outer_r, 0.0, TAU, 72, dim_col, 1.2, true)
	for seg: int in range(4):
		var a0: float = _elapsed * 0.16 + float(seg) * (TAU * 0.25)
		bg_vector_canvas.draw_arc(center, outer_r + 6.0, a0, a0 + 0.75, 20, ring_col, 2.0, true)

	bg_vector_canvas.draw_arc(center, inner_r, 0.0, TAU, 56, dim_col, 1.0, true)
	for seg: int in range(6):
		var b0: float = -_elapsed * 0.24 + float(seg) * (TAU / 6.0)
		bg_vector_canvas.draw_arc(center, inner_r - 5.0, b0, b0 + 0.42, 14, ring_col, 1.8, true)

	# Magnetic constellation network & cursor tethers
	var link_sq: float = constellation_link_dist * constellation_link_dist
	for i: int in range(_nodes.size()):
		var pi: Vector2 = _nodes[i]["pos"] as Vector2
		for j: int in range(i + 1, _nodes.size()):
			var pj: Vector2 = _nodes[j]["pos"] as Vector2
			var d_sq: float = pi.distance_squared_to(pj)
			if d_sq < link_sq:
				var alpha: float = (1.0 - sqrt(d_sq) / constellation_link_dist) * 0.22
				bg_vector_canvas.draw_line(pi, pj, Color(_current_accent.r, _current_accent.g, _current_accent.b, alpha), 1.0, true)

		var d_mouse: float = pi.distance_to(_smooth_mouse_pos)
		if d_mouse < cursor_influence_radius:
			var m_alpha: float = (1.0 - d_mouse / cursor_influence_radius) * 0.45
			bg_vector_canvas.draw_line(pi, _smooth_mouse_pos, Color(_current_accent.r, _current_accent.g, _current_accent.b, m_alpha), 1.1, true)

		var pulse: float = 0.65 + 0.35 * sin(_elapsed * 2.5 + float(_nodes[i]["phase"]))
		var node_alpha: float = 0.26 + (0.55 * maxf(0.0, 1.0 - d_mouse / cursor_influence_radius))
		var r_pt: float = float(_nodes[i]["radius"]) * pulse
		bg_vector_canvas.draw_circle(pi, r_pt, Color(_current_accent.r, _current_accent.g, _current_accent.b, node_alpha))

	# Click shockwave rings & radial sparks
	for r: Dictionary in _ripples:
		var t: float = clampf(float(r["age"]) / maxf(float(r["duration"]), 0.01), 0.0, 1.0)
		var rad: float = lerpf(10.0, float(r["max_radius"]), 1.0 - pow(1.0 - t, 3.0))
		var col: Color = r["color"] as Color
		var fade: float = (1.0 - t) * 0.85
		bg_vector_canvas.draw_arc(r["pos"] as Vector2, rad, 0.0, TAU, 48, Color(col.r, col.g, col.b, fade), 2.2 * (1.0 - t * 0.6), true)
		bg_vector_canvas.draw_arc(r["pos"] as Vector2, rad * 0.62, 0.0, TAU, 36, Color(col.r, col.g, col.b, fade * 0.5), 1.2, true)

	for sp: Dictionary in _sparks:
		var st: float = clampf(float(sp["age"]) / maxf(float(sp["duration"]), 0.01), 0.0, 1.0)
		var spos: Vector2 = sp["pos"] as Vector2
		var svel: Vector2 = sp["vel"] as Vector2
		var scol: Color = sp["color"] as Color
		var sfade: float = 1.0 - st
		bg_vector_canvas.draw_line(spos, spos - svel * 0.032, Color(scol.r, scol.g, scol.b, sfade), 2.0, true)

	# Outer tactical HUD frame brackets
	var pad: float = 18.0
	var arm: float = 28.0
	var brk_col := Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.42)
	bg_vector_canvas.draw_polyline(PackedVector2Array([Vector2(pad, pad + arm), Vector2(pad, pad), Vector2(pad + arm, pad)]), brk_col, 1.6, true)
	bg_vector_canvas.draw_polyline(PackedVector2Array([Vector2(vp_size.x - pad - arm, pad), Vector2(vp_size.x - pad, pad), Vector2(vp_size.x - pad, pad + arm)]), brk_col, 1.6, true)
	bg_vector_canvas.draw_polyline(PackedVector2Array([Vector2(pad, vp_size.y - pad - arm), Vector2(pad, vp_size.y - pad), Vector2(pad + arm, vp_size.y - pad)]), brk_col, 1.6, true)
	bg_vector_canvas.draw_polyline(PackedVector2Array([Vector2(vp_size.x - pad - arm, vp_size.y - pad), Vector2(vp_size.x - pad, vp_size.y - pad), Vector2(vp_size.x - pad, vp_size.y - pad - arm)]), brk_col, 1.6, true)


func _on_divider_draw() -> void:
	var w: float = divider_track.size.x
	var h: float = divider_track.size.y
	if w < 10.0:
		return
	var mid_y: float = h * 0.5
	var base_col := Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.35)
	divider_track.draw_line(Vector2(0.0, mid_y), Vector2(w, mid_y), base_col, 1.2, true)
	divider_track.draw_circle(Vector2(0.0, mid_y), 3.0, _current_accent)
	divider_track.draw_circle(Vector2(w, mid_y), 3.0, _current_accent)

	var sweep_x: float = fmod(_elapsed * 165.0, w)
	divider_track.draw_line(Vector2(maxf(0.0, sweep_x - 36.0), mid_y), Vector2(sweep_x, mid_y), _current_accent.lightened(0.35), 2.4, true)
	divider_track.draw_circle(Vector2(sweep_x, mid_y), 3.6, Color.WHITE)


func _on_fg_canvas_draw() -> void:
	# 1. Tapered cursor motion trail
	var pts_count: int = _trail_points.size()
	if pts_count >= 2:
		for i: int in range(pts_count - 1):
			var frac: float = float(i + 1) / float(pts_count)
			var col := Color(_current_accent.r, _current_accent.g, _current_accent.b, frac * 0.36)
			fg_reticle_canvas.draw_line(_trail_points[i], _trail_points[i + 1], col, maxf(1.0, frac * 2.6), true)

	# 2. Dotted tactical laser sight from hovered (or nearest) tank showcase pivot toward cursor
	var target_entry: Dictionary = {}
	if _hovered_slot_idx >= 0 and _hovered_slot_idx < _faction_pods.size():
		target_entry = _faction_pods[_hovered_slot_idx]
	elif not _faction_pods.is_empty():
		var best_dist: float = 280.0
		for entry: Dictionary in _faction_pods:
			var p: Node2D = entry["pivot"] as Node2D
			var d: float = p.global_position.distance_to(_smooth_mouse_pos)
			if d < best_dist:
				best_dist = d
				target_entry = entry

	if not target_entry.is_empty():
		var pivot: Node2D = target_entry["pivot"] as Node2D
		var pod_col: Color = target_entry["color"] as Color
		var origin: Vector2 = pivot.global_position
		var vec: Vector2 = _smooth_mouse_pos - origin
		var dist: float = vec.length()
		if dist > 26.0:
			var dir: Vector2 = vec / dist
			var muzzle_start: Vector2 = origin + dir * 24.0
			var laser_end: Vector2 = _smooth_mouse_pos - dir * 18.0
			if muzzle_start.distance_to(_smooth_mouse_pos) > 22.0 and laser_end.distance_to(origin) > 24.0:
				var seg_len: float = 8.0
				var step_len: float = 14.0
				var cur: float = 0.0
				var total: float = muzzle_start.distance_to(laser_end)
				while cur < total:
					var p0: Vector2 = muzzle_start + dir * cur
					var p1: Vector2 = muzzle_start + dir * minf(cur + seg_len, total)
					fg_reticle_canvas.draw_line(p0, p1, Color(pod_col.r, pod_col.g, pod_col.b, 0.52), 1.4, true)
					cur += step_len

	# 3. Rotating holographic targeting reticle at cursor
	var mp: Vector2 = _smooth_mouse_pos
	var ret_col := Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.82)
	var soft_ret := Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.30)

	fg_reticle_canvas.draw_circle(mp, 2.2, ret_col)
	fg_reticle_canvas.draw_arc(mp, 16.0, 0.0, TAU, 32, soft_ret, 1.0, true)
	for seg: int in range(3):
		var a: float = _elapsed * 1.4 + float(seg) * (TAU / 3.0)
		fg_reticle_canvas.draw_arc(mp, 16.0, a, a + 0.85, 14, ret_col, 1.7, true)

	var cross_gap: float = 9.0
	var cross_outer: float = 22.0
	fg_reticle_canvas.draw_line(mp + Vector2(cross_gap, 0.0), mp + Vector2(cross_outer, 0.0), ret_col, 1.2, true)
	fg_reticle_canvas.draw_line(mp - Vector2(cross_gap, 0.0), mp - Vector2(cross_outer, 0.0), ret_col, 1.2, true)
	fg_reticle_canvas.draw_line(mp + Vector2(0.0, cross_gap), mp + Vector2(0.0, cross_outer), ret_col, 1.2, true)
	fg_reticle_canvas.draw_line(mp - Vector2(0.0, cross_gap), mp - Vector2(0.0, cross_outer), ret_col, 1.2, true)

	var coord_font: Font = get_theme_default_font()
	if coord_font != null:
		var coord_txt: String = "X:%04d Y:%04d" % [int(round(mp.x)), int(round(mp.y))]
		fg_reticle_canvas.draw_string(coord_font, mp + Vector2(22.0, -14.0), coord_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.72))
