class_name TitleCover
extends Control
## Clean full-art title cover showcasing assets/art/ui/cover_bg.png with a subtle right-side
## gradient scrim, 4 minimalist faction badges, and stationary primary/secondary launch CTAs.

signal map_select_requested()
signal quick_start_requested()

@export var bg_float_strength: float = 7.0
@export var bg_float_scale: float = 1.024
@export var bg_smooth_speed: float = 8.0

@onready var cover_bg: TextureRect = $CoverBg
@onready var right_gradient_overlay: TextureRect = $RightGradientOverlay
@onready var mute_button: Button = $MuteButton
@onready var right_action_margin: MarginContainer = $RightActionMargin
@onready var eyebrow_pill: PanelContainer = $RightActionMargin/RightColumn/EyebrowPill
@onready var faction_badges_grid: GridContainer = $RightActionMargin/RightColumn/FactionBadgesGrid
@onready var select_map_button: Button = $RightActionMargin/RightColumn/SelectMapButton
@onready var quick_start_button: Button = $RightActionMargin/RightColumn/QuickStartButton

var _bg_offset: Vector2 = Vector2.ZERO
var _is_transitioning: bool = false
var _fade_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	resized.connect(_update_bg_pivot)
	_update_bg_pivot()
	_ensure_cover_texture()
	_style_static_ui()
	_build_faction_badges()
	_bind_buttons()
	_refresh_mute_button()


func _process(delta: float) -> void:
	if not visible or not is_instance_valid(cover_bg):
		return
	var vp_sz: Vector2 = size
	if vp_sz.x < 10.0 or vp_sz.y < 10.0:
		return
	var m_pos: Vector2 = get_local_mouse_position()
	var norm := Vector2(
		clampf(m_pos.x / vp_sz.x, 0.0, 1.0) - 0.5,
		clampf(m_pos.y / vp_sz.y, 0.0, 1.0) - 0.5
	)
	var target_off: Vector2 = -norm * (bg_float_strength * 2.0)
	_bg_offset = _bg_offset.lerp(target_off, 1.0 - exp(-bg_smooth_speed * delta))
	cover_bg.position = _bg_offset


## Displays the title cover with stationary UI controls and subtle background breathing.
func show_cover() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null
	_is_transitioning = false
	modulate = Color.WHITE
	right_action_margin.modulate = Color.WHITE
	_bg_offset = Vector2.ZERO
	_update_bg_pivot()
	cover_bg.position = Vector2.ZERO
	visible = true
	set_process(true)
	_refresh_mute_button()
	select_map_button.grab_focus()


## Hides the cover screen and pauses its process loop during gameplay or map selection.
func hide_cover() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null
	_is_transitioning = false
	visible = false
	set_process(false)


func get_faction_badge_count() -> int:
	return faction_badges_grid.get_child_count() if is_instance_valid(faction_badges_grid) else 0


func _get_sfx() -> Node:
	return get_node_or_null("/root/SfxManager")


func _ensure_cover_texture() -> void:
	if is_instance_valid(cover_bg) and cover_bg.texture == null:
		if ResourceLoader.exists(GameConfig.TEXTURE_COVER_BG):
			cover_bg.texture = ResourceLoader.load(GameConfig.TEXTURE_COVER_BG) as Texture2D


func _update_bg_pivot() -> void:
	if not is_instance_valid(cover_bg):
		return
	var sz: Vector2 = size if size.x > 10.0 else Vector2(1280.0, 720.0)
	cover_bg.pivot_offset = sz * 0.5
	cover_bg.scale = Vector2(bg_float_scale, bg_float_scale)


func _style_static_ui() -> void:
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.06, 0.11, 0.20, 0.72)
	pill_sb.border_color = Color(0.28, 0.72, 0.98, 0.45)
	pill_sb.set_border_width_all(1)
	pill_sb.set_corner_radius_all(99)
	eyebrow_pill.add_theme_stylebox_override("panel", pill_sb)

	_apply_button_style(
		select_map_button,
		Color("#1A6EE8"),
		Color("#6BD4FF"),
		12,
		2,
		16,
		Color(0.18, 0.65, 1.0, 0.36)
	)
	select_map_button.add_theme_font_size_override("font_size", 19)
	select_map_button.add_theme_color_override("font_color", Color("#FFFFFF"))

	_apply_button_style(
		quick_start_button,
		Color(0.08, 0.13, 0.23, 0.78),
		Color(0.42, 0.72, 0.98, 0.62),
		12,
		1,
		8,
		Color(0.02, 0.05, 0.12, 0.40)
	)
	quick_start_button.add_theme_font_size_override("font_size", 15)
	quick_start_button.add_theme_color_override("font_color", Color("#E8F2FF"))

	_apply_button_style(
		mute_button,
		Color(0.06, 0.10, 0.18, 0.76),
		Color(1.0, 1.0, 1.0, 0.22),
		10,
		1,
		8,
		Color(0.0, 0.0, 0.0, 0.32)
	)
	mute_button.add_theme_color_override("font_color", Color("#E2E8F0"))


func _apply_button_style(
	btn: Button,
	bg_col: Color,
	border_col: Color,
	radius: int,
	border_w: int,
	shadow_sz: int,
	shadow_col: Color
) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.border_color = border_col
	normal.set_border_width_all(border_w)
	normal.set_corner_radius_all(radius)
	normal.shadow_size = shadow_sz
	normal.shadow_color = shadow_col

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.lightened(0.14)
	hover.border_color = border_col.lightened(0.20)
	hover.shadow_size = shadow_sz + 4

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_col.darkened(0.14)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)


func _build_faction_badges() -> void:
	for child: Node in faction_badges_grid.get_children():
		faction_badges_grid.remove_child(child)
		child.queue_free()

	for slot: Dictionary in GameConfig.TANK_SLOTS:
		var col: Color = slot["color"] as Color
		var is_player: bool = bool(slot["is_player"])
		var tex_path: String = str(slot["texture"])

		var badge := PanelContainer.new()
		badge.custom_minimum_size = Vector2(0.0, 38.0)
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.10, 0.18, 0.72)
		sb.border_color = Color(col.r, col.g, col.b, 0.58)
		sb.set_border_width_all(1)
		sb.border_width_left = 3
		sb.set_corner_radius_all(9)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		badge.add_theme_stylebox_override("panel", sb)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		badge.add_child(row)

		if ResourceLoader.exists(tex_path):
			var icon := TextureRect.new()
			icon.texture = ResourceLoader.load(tex_path) as Texture2D
			icon.custom_minimum_size = Vector2(24.0, 24.0)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(icon)

		var name_lbl := Label.new()
		name_lbl.text = str(slot["name"])
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_lbl)

		var tag_lbl := Label.new()
		tag_lbl.text = "P1" if is_player else "AI"
		tag_lbl.add_theme_font_size_override("font_size", 11)
		tag_lbl.add_theme_color_override("font_color", col.lightened(0.28))
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(tag_lbl)

		faction_badges_grid.add_child(badge)


func _bind_buttons() -> void:
	select_map_button.pressed.connect(_on_select_map_pressed)
	quick_start_button.pressed.connect(_on_quick_start_pressed)
	mute_button.pressed.connect(_on_mute_pressed)

	_attach_hover_feedback(select_map_button, 1.024)
	_attach_hover_feedback(quick_start_button, 1.018)
	_attach_hover_feedback(mute_button, 1.0)


func _attach_hover_feedback(btn: Button, hover_scale: float) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.resized.connect(func() -> void: btn.pivot_offset = btn.size * 0.5)
	btn.mouse_entered.connect(func() -> void:
		var sfx := _get_sfx()
		if sfx != null:
			sfx.call("play_ui_hover")
		if hover_scale > 1.001:
			btn.pivot_offset = btn.size * 0.5
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(btn, "scale", Vector2(hover_scale, hover_scale), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func() -> void:
		if hover_scale > 1.001:
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(btn, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)


func _on_select_map_pressed() -> void:
	if _is_transitioning:
		return
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_ui_click")
	map_select_requested.emit()


func _on_quick_start_pressed() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_match_start")
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(right_action_margin, "modulate:a", 0.0, 0.14)
	_fade_tween.tween_callback(func() -> void:
		quick_start_requested.emit()
	)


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
