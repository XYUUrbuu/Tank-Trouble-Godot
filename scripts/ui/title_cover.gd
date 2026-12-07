class_name TitleCover
extends Control

## Modern split-layout tactical cover screen with 1:1 mouse responsiveness,
## stationary interactive controls, hex spotlight shader, and live ricochet preview.

signal start_match_requested(target_score: int, map_size_preset: StringName, ai_difficulty: StringName, map_theme_preset: StringName)

@export var mouse_smooth_speed: float = 24.0
@export var mote_count: int = 16
@export var parallax_bg_strength: float = 18.0

const SCORE_PRESETS: Array[int] = [3, 5, 7, 10]
const MAP_SIZE_PRESETS: Array[Dictionary] = [
	{"id": &"random", "label": "随机尺寸"},
	{"id": &"small", "label": "小 8×6"},
	{"id": &"medium", "label": "中 10×7"},
	{"id": &"large", "label": "大 12×8"},
]
const DIFFICULTY_PRESETS: Array[Dictionary] = [
	{"id": &"normal", "label": "标准"},
	{"id": &"smart", "label": "精英 · 推荐"},
	{"id": &"master", "label": "大师 · 炼狱"},
]
const MAP_THEME_PRESETS: Array[Dictionary] = [
	{"id": &"random", "label": "随机", "full": "随机轮换 · 6 主题", "swatch": Color("#38BDF8"), "row": 0},
	{"id": &"classic", "label": "经典", "full": "经典工坊 · 装甲靶场", "swatch": Color("#64748B"), "row": 0},
	{"id": &"new_year", "label": "新年", "full": "新春佳节 · 朱墙灯笼", "swatch": Color("#E63946"), "row": 0},
	{"id": &"christmas", "label": "圣诞", "full": "圣诞雪夜 · 松林飞雪", "swatch": Color("#22C55E"), "row": 0},
	{"id": &"dragon_boat", "label": "端午", "full": "端午龙舟 · 翠竹江澜", "swatch": Color("#14B8A6"), "row": 1},
	{"id": &"west_lake", "label": "西湖", "full": "烟雨西湖 · 荷风断桥", "swatch": Color("#F288A8"), "row": 1},
	{"id": &"alpine", "label": "高山", "full": "云海高山 · 雪峰松岭", "swatch": Color("#7CA7E8"), "row": 1},
]
const DEFAULT_ACCENT: Color = Color("#38BDF8")

@onready var shader_bg: ColorRect = $ShaderBg
@onready var bg_vector_canvas: Control = $BgVectorCanvas
@onready var content_margin: MarginContainer = $ContentMargin
@onready var eyebrow_pill: PanelContainer = $ContentMargin/SplitLayout/HeroColumn/EyebrowPill
@onready var status_dot: ColorRect = $ContentMargin/SplitLayout/HeroColumn/EyebrowPill/PillMargin/PillRow/StatusDot
@onready var accent_bar: ColorRect = $ContentMargin/SplitLayout/HeroColumn/TitleStack/HeroSubRow/AccentBar
@onready var divider_track: Control = $ContentMargin/SplitLayout/HeroColumn/DividerTrack
@onready var factions_row: Container = $ContentMargin/SplitLayout/HeroColumn/FactionsSection/FactionsRow
@onready var console_panel: PanelContainer = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel
@onready var ricochet_showcase: PanelContainer = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/RicochetShowcase
@onready var showcase_canvas: Control = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/RicochetShowcase/ShowcaseCanvas
@onready var showcase_tank_pivot: Node2D = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/RicochetShowcase/ShowcaseTankPivot
@onready var showcase_caption: Label = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/RicochetShowcase/ShowcaseCaptionMargin/ShowcaseCaption
@onready var presets_box: HBoxContainer = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/ScoreGroup/ScoreControls/PresetsBox
@onready var minus_button: Button = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/ScoreGroup/ScoreControls/MinusButton
@onready var target_score_value: Label = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/ScoreGroup/ScoreHeader/TargetScoreValue
@onready var plus_button: Button = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/ScoreGroup/ScoreControls/PlusButton
@onready var map_size_presets_box: HBoxContainer = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/MapSizeGroup/MapSizePresetsBox
@onready var map_theme_value: Label = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/MapThemeGroup/MapThemeHeader/MapThemeValue
@onready var map_theme_presets_box: VBoxContainer = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/MapThemeGroup/MapThemePresetsBox
@onready var map_theme_row1: HBoxContainer = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/MapThemeGroup/MapThemePresetsBox/Row1
@onready var map_theme_row2: HBoxContainer = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/MapThemeGroup/MapThemePresetsBox/Row2
@onready var difficulty_presets_box: HBoxContainer = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/DifficultyGroup/DifficultyPresetsBox
@onready var start_button: Button = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/ActionRow/StartButton
@onready var mute_button: Button = $ContentMargin/SplitLayout/ConsoleColumn/ConsolePanel/Margin/VBox/ActionRow/MuteButton

var _target_score: int = GameConfig.DEFAULT_WIN_SCORE
var _map_size_preset: StringName = &"random"
var _map_theme_preset: StringName = &"random"
var _hovered_theme_preset: StringName = &""
var _ai_difficulty: StringName = &"smart"
var _rng := RandomNumberGenerator.new()
var _elapsed: float = 0.0
var _raw_mouse_pos: Vector2 = Vector2(640.0, 360.0)
var _smooth_mouse_pos: Vector2 = Vector2(640.0, 360.0)
var _mouse_uv: Vector2 = Vector2(0.5, 0.5)
var _using_simulated_mouse: bool = false
var _current_accent: Color = DEFAULT_ACCENT
var _target_accent: Color = DEFAULT_ACCENT
var _bg_parallax_offset: Vector2 = Vector2.ZERO
var _hovered_slot_idx: int = -1
var _pod_style_update_count: int = 0
var _is_launching: bool = false
var _launch_tween: Tween = null
var _click_timer: float = 10.0
var _click_active: float = 0.0

var _motes: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []
var _faction_pods: Array[Dictionary] = []
var _preset_buttons: Dictionary = {}
var _map_size_buttons: Dictionary = {}
var _map_theme_buttons: Dictionary = {}
var _difficulty_buttons: Dictionary = {}

var _showcase_tank_sprite: Sprite2D = null
var _showcase_shadow_sprite: Sprite2D = null
var _showcase_trace_points: PackedVector2Array = PackedVector2Array()
var _showcase_bounces: Array[Vector2] = []
var _demo_bullets: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()

	bg_vector_canvas.draw.connect(_on_bg_canvas_draw)
	divider_track.draw.connect(_on_divider_draw)
	showcase_canvas.draw.connect(_on_showcase_draw)
	ricochet_showcase.resized.connect(_update_showcase_tank_origin)

	_style_static_containers()
	_build_showcase_tank()
	_build_faction_pods()
	_build_score_presets()
	_build_map_size_presets()
	_build_map_theme_presets()
	_build_difficulty_presets()
	_setup_buttons()
	_init_ambient_motes()
	_update_showcase_tank_origin()

	var vp_size: Vector2 = _get_canvas_size()
	_raw_mouse_pos = vp_size * 0.5
	_smooth_mouse_pos = _raw_mouse_pos
	_mouse_uv = Vector2(0.5, 0.5)
	_refresh_target_score_ui()
	_refresh_map_size_ui()
	_refresh_map_theme_ui()
	_refresh_difficulty_ui()
	_refresh_mute_button()
	_update_showcase_preview()
	_sync_shader_uniforms()


func _process(delta: float) -> void:
	if not visible:
		return

	_elapsed += delta
	var vp_size: Vector2 = _get_canvas_size()
	if not _using_simulated_mouse:
		_raw_mouse_pos = get_local_mouse_position()

	var alpha: float = 1.0 - exp(-mouse_smooth_speed * delta)
	_smooth_mouse_pos = _smooth_mouse_pos.lerp(_raw_mouse_pos, alpha)
	_mouse_uv = Vector2(
		clampf(_smooth_mouse_pos.x / maxf(vp_size.x, 1.0), 0.0, 1.0),
		clampf(_smooth_mouse_pos.y / maxf(vp_size.y, 1.0), 0.0, 1.0)
	)
	_current_accent = _current_accent.lerp(_target_accent, 1.0 - exp(-11.0 * delta))
	_bg_parallax_offset = (Vector2(0.5, 0.5) - _mouse_uv) * parallax_bg_strength

	if is_instance_valid(status_dot):
		status_dot.color = _current_accent
	if is_instance_valid(accent_bar):
		accent_bar.color = _current_accent

	if _click_active > 0.5:
		_click_timer += delta
		if _click_timer >= 1.5:
			_click_active = 0.0

	_update_ambient_motes(delta, vp_size)
	_update_ripples(delta)
	_update_faction_pods(delta)
	_update_showcase_state(delta)
	_sync_shader_uniforms()

	bg_vector_canvas.queue_redraw()
	divider_track.queue_redraw()
	showcase_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or _is_launching:
		return

	if event is InputEventMouseMotion:
		_using_simulated_mouse = false
		_raw_mouse_pos = get_local_mouse_position()
		_update_hovered_slot_from_pos(_raw_mouse_pos)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var click_pos: Vector2 = get_local_mouse_position()
			_raw_mouse_pos = click_pos
			_update_hovered_slot_from_pos(click_pos)

			var vp: Viewport = get_viewport()
			var hovered: Control = vp.gui_get_hovered_control() if vp != null else null
			if hovered == ricochet_showcase:
				_spawn_showcase_bullet()
				var sfx := _get_sfx()
				if sfx != null:
					sfx.call("play_ui_click")
			elif hovered == null or hovered == self or hovered == content_margin:
				_trigger_backdrop_ripple(click_pos, _current_accent, false)


## Shows the interactive cover screen and resets visual/shader state cleanly.
func show_cover(
	current_target_score: int,
	current_map_size: StringName = &"",
	current_ai_difficulty: StringName = &"",
	current_map_theme: StringName = &""
) -> void:
	if _launch_tween != null and _launch_tween.is_valid():
		_launch_tween.kill()
		_launch_tween = null

	_is_launching = false
	_using_simulated_mouse = false
	_target_score = clampi(current_target_score, 1, 15)
	if current_map_size != &"":
		_map_size_preset = current_map_size
	if current_ai_difficulty != &"":
		_ai_difficulty = current_ai_difficulty
	if current_map_theme != &"":
		_map_theme_preset = current_map_theme
	_hovered_theme_preset = &""

	_hovered_slot_idx = -1
	for entry: Dictionary in _faction_pods:
		entry["hover_blend"] = 0.0
		(entry["card"] as PanelContainer).scale = Vector2.ONE
		if bool(entry.get("applied_hovered", false)):
			_apply_pod_hover_visuals(entry, false)

	var base_accent: Color = _get_base_accent()
	_target_accent = base_accent
	_current_accent = base_accent
	_click_active = 0.0
	_click_timer = 10.0
	_ripples.clear()
	_demo_bullets.clear()

	modulate = Color.WHITE
	scale = Vector2.ONE
	content_margin.modulate = Color.WHITE

	var vp_size: Vector2 = _get_canvas_size()
	var local_mouse: Vector2 = get_local_mouse_position()
	if Rect2(Vector2.ZERO, vp_size).has_point(local_mouse):
		_raw_mouse_pos = local_mouse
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
	_update_showcase_tank_origin()
	_update_showcase_preview()
	_refresh_target_score_ui()
	_refresh_map_size_ui()
	_refresh_map_theme_ui()
	_refresh_difficulty_ui()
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


## Test/automation helper: moves virtual pointer to pos in cover-local pixels.
func simulate_mouse_move(pos: Vector2) -> void:
	_using_simulated_mouse = true
	_raw_mouse_pos = pos
	_smooth_mouse_pos = pos
	var vp_size: Vector2 = _get_canvas_size()
	_mouse_uv = Vector2(
		clampf(pos.x / maxf(vp_size.x, 1.0), 0.0, 1.0),
		clampf(pos.y / maxf(vp_size.y, 1.0), 0.0, 1.0)
	)
	_bg_parallax_offset = (Vector2(0.5, 0.5) - _mouse_uv) * parallax_bg_strength
	_update_hovered_slot_from_pos(pos)
	_current_accent = _target_accent
	_update_showcase_preview()
	_sync_shader_uniforms()


## Test/automation helper: simulates clicking empty backdrop at pos in cover-local pixels.
func simulate_click(pos: Vector2) -> void:
	simulate_mouse_move(pos)
	_trigger_backdrop_ripple(pos, _current_accent, true)
	_sync_shader_uniforms()


func get_target_score() -> int:
	return _target_score


func get_map_size_preset() -> StringName:
	return _map_size_preset


func get_map_theme_preset() -> StringName:
	return _map_theme_preset


func get_ai_difficulty() -> StringName:
	return _ai_difficulty


func get_tank_sprite_rotations() -> Array[float]:
	var rots: Array[float] = []
	for entry: Dictionary in _faction_pods:
		var sprite: Sprite2D = entry["tank_sprite"] as Sprite2D
		rots.append(sprite.rotation)
	return rots


func get_ripple_count() -> int:
	return _ripples.size()


func get_showcase_bounce_count() -> int:
	return _showcase_bounces.size()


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
	return Vector2.ZERO


func get_bg_parallax_offset() -> Vector2:
	return _bg_parallax_offset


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


func _style_static_containers() -> void:
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.08, 0.125, 0.20, 0.78)
	pill_sb.border_color = Color(0.24, 0.62, 0.88, 0.38)
	pill_sb.set_border_width_all(1)
	pill_sb.set_corner_radius_all(99)
	eyebrow_pill.add_theme_stylebox_override("panel", pill_sb)

	var console_sb := StyleBoxFlat.new()
	console_sb.bg_color = Color(0.062, 0.090, 0.145, 0.92)
	console_sb.border_color = Color(0.22, 0.36, 0.54, 0.55)
	console_sb.set_border_width_all(1)
	console_sb.set_corner_radius_all(16)
	console_sb.shadow_color = Color(0.015, 0.025, 0.055, 0.65)
	console_sb.shadow_size = 22
	console_panel.add_theme_stylebox_override("panel", console_sb)

	var showcase_sb := StyleBoxFlat.new()
	showcase_sb.bg_color = Color(0.036, 0.056, 0.094, 0.96)
	showcase_sb.border_color = Color(0.18, 0.29, 0.44, 0.72)
	showcase_sb.set_border_width_all(1)
	showcase_sb.set_corner_radius_all(12)
	ricochet_showcase.add_theme_stylebox_override("panel", showcase_sb)
	ricochet_showcase.mouse_default_cursor_shape = Control.CURSOR_CROSS


func _build_showcase_tank() -> void:
	var tex_path: String = str(GameConfig.TANK_SLOTS[0]["texture"])
	var tex: Texture2D = load(tex_path) if ResourceLoader.exists(tex_path) else null

	_showcase_shadow_sprite = Sprite2D.new()
	_showcase_shadow_sprite.position = Vector2(4.0, 6.0)
	_showcase_shadow_sprite.scale = Vector2(0.70, 0.70)
	_showcase_shadow_sprite.modulate = Color(0.0, 0.0, 0.0, 0.42)
	if tex != null:
		_showcase_shadow_sprite.texture = tex
	showcase_tank_pivot.add_child(_showcase_shadow_sprite)

	_showcase_tank_sprite = Sprite2D.new()
	_showcase_tank_sprite.scale = Vector2(0.70, 0.70)
	if tex != null:
		_showcase_tank_sprite.texture = tex
	showcase_tank_pivot.add_child(_showcase_tank_sprite)


func _update_showcase_tank_origin() -> void:
	var sz: Vector2 = ricochet_showcase.size
	if sz.x > 40.0 and sz.y > 40.0:
		showcase_tank_pivot.position = Vector2(sz.x * 0.22, sz.y * 0.56)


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
		card.custom_minimum_size = Vector2(278.0, 96.0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.pivot_offset = Vector2(139.0, 48.0)
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.resized.connect(func() -> void: card.pivot_offset = card.size * 0.5)

		var sb_normal := StyleBoxFlat.new()
		sb_normal.bg_color = Color(0.072, 0.104, 0.165, 0.84)
		sb_normal.border_color = Color(col.r, col.g, col.b, 0.36)
		sb_normal.set_border_width_all(1)
		sb_normal.border_width_left = 3
		sb_normal.set_corner_radius_all(12)

		var sb_hover := StyleBoxFlat.new()
		sb_hover.bg_color = Color(0.095, 0.142, 0.224, 0.95)
		sb_hover.border_color = col.lightened(0.22)
		sb_hover.set_border_width_all(2)
		sb_hover.border_width_left = 4
		sb_hover.set_corner_radius_all(12)
		sb_hover.shadow_color = Color(col.r, col.g, col.b, 0.28)
		sb_hover.shadow_size = 12

		card.add_theme_stylebox_override("panel", sb_normal)
		factions_row.add_child(card)

		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 14)
		margin.add_theme_constant_override("margin_right", 14)
		margin.add_theme_constant_override("margin_top", 10)
		margin.add_theme_constant_override("margin_bottom", 10)
		card.add_child(margin)

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 12)
		margin.add_child(hbox)

		var tank_pad := PanelContainer.new()
		tank_pad.custom_minimum_size = Vector2(70.0, 70.0)
		tank_pad.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tank_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pad_sb := StyleBoxFlat.new()
		pad_sb.bg_color = Color(0.045, 0.068, 0.112, 0.90)
		pad_sb.border_color = Color(col.r, col.g, col.b, 0.28)
		pad_sb.set_border_width_all(1)
		pad_sb.set_corner_radius_all(35)
		tank_pad.add_theme_stylebox_override("panel", pad_sb)
		hbox.add_child(tank_pad)

		var pivot := Node2D.new()
		pivot.position = Vector2(35.0, 35.0)
		tank_pad.add_child(pivot)
		tank_pad.resized.connect(func() -> void: pivot.position = tank_pad.size * 0.5)

		var tex_path: String = String(slot["texture"])
		var tex: Texture2D = load(tex_path) if ResourceLoader.exists(tex_path) else null

		var shadow_sprite := Sprite2D.new()
		shadow_sprite.position = Vector2(4.0, 5.0)
		shadow_sprite.scale = Vector2(0.84, 0.84)
		shadow_sprite.modulate = Color(0.0, 0.0, 0.0, 0.42)
		if tex != null:
			shadow_sprite.texture = tex
		pivot.add_child(shadow_sprite)

		var tank_sprite := Sprite2D.new()
		tank_sprite.scale = Vector2(0.84, 0.84)
		if tex != null:
			tank_sprite.texture = tex
		pivot.add_child(tank_sprite)

		var info_vbox := VBoxContainer.new()
		info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		info_vbox.add_theme_constant_override("separation", 3)
		hbox.add_child(info_vbox)

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 8)
		info_vbox.add_child(top_row)

		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.text = String(slot["name"])
		name_lbl.add_theme_font_size_override("font_size", 18)
		name_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
		top_row.add_child(name_lbl)

		var tag_lbl := Label.new()
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag_lbl.text = "P1 玩家" if is_player else "AI BOT"
		tag_lbl.add_theme_font_size_override("font_size", 11)
		tag_lbl.add_theme_color_override("font_color", col.lightened(0.28))
		top_row.add_child(tag_lbl)

		var role_lbl := Label.new()
		role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		role_lbl.text = String(slot["role_label"])
		role_lbl.add_theme_font_size_override("font_size", 13)
		role_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
		info_vbox.add_child(role_lbl)

		var status_lbl := Label.new()
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_lbl.text = "STANDBY · 就绪"
		status_lbl.add_theme_font_size_override("font_size", 11)
		status_lbl.add_theme_color_override("font_color", Color("#64748B"))
		info_vbox.add_child(status_lbl)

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
		btn.custom_minimum_size = Vector2(0.0, 32.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%d 分" % val
		btn.add_theme_font_size_override("font_size", 13)
		var v: int = val
		btn.pressed.connect(func() -> void: _select_target_score(v))
		_bind_button_feedback(btn, false)
		presets_box.add_child(btn)
		_preset_buttons[val] = btn


func _build_map_size_presets() -> void:
	for child: Node in map_size_presets_box.get_children():
		map_size_presets_box.remove_child(child)
		child.queue_free()
	_map_size_buttons.clear()

	for spec: Dictionary in MAP_SIZE_PRESETS:
		var preset_id: StringName = spec["id"] as StringName
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0.0, 32.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = str(spec["label"])
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void: _select_map_size(preset_id))
		_bind_button_feedback(btn, false)
		map_size_presets_box.add_child(btn)
		_map_size_buttons[preset_id] = btn


func _build_map_theme_presets() -> void:
	for row_box: HBoxContainer in [map_theme_row1, map_theme_row2]:
		for child: Node in row_box.get_children():
			row_box.remove_child(child)
			child.queue_free()
	_map_theme_buttons.clear()

	for spec: Dictionary in MAP_THEME_PRESETS:
		var theme_id: StringName = spec["id"] as StringName
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0.0, 30.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = str(spec["label"])
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(func() -> void: _select_map_theme(theme_id))
		btn.mouse_entered.connect(func() -> void: _on_theme_pill_hover(theme_id, true))
		btn.mouse_exited.connect(func() -> void: _on_theme_pill_hover(theme_id, false))
		_bind_button_feedback(btn, false)
		var target_row: HBoxContainer = map_theme_row1 if int(spec["row"]) == 0 else map_theme_row2
		target_row.add_child(btn)
		_map_theme_buttons[theme_id] = btn


func _build_difficulty_presets() -> void:
	for child: Node in difficulty_presets_box.get_children():
		difficulty_presets_box.remove_child(child)
		child.queue_free()
	_difficulty_buttons.clear()

	for spec: Dictionary in DIFFICULTY_PRESETS:
		var diff_id: StringName = spec["id"] as StringName
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0.0, 32.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = str(spec["label"])
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void: _select_difficulty(diff_id))
		_bind_button_feedback(btn, false)
		difficulty_presets_box.add_child(btn)
		_difficulty_buttons[diff_id] = btn


func _setup_buttons() -> void:
	minus_button.pressed.connect(func() -> void: _select_target_score(_target_score - 1))
	plus_button.pressed.connect(func() -> void: _select_target_score(_target_score + 1))
	mute_button.pressed.connect(_on_mute_pressed)
	start_button.pressed.connect(_on_start_pressed)

	_apply_pill_style(minus_button, Color(0.09, 0.135, 0.21, 0.94), Color(0.24, 0.36, 0.52, 0.72), 8, 1)
	_apply_pill_style(plus_button, Color(0.09, 0.135, 0.21, 0.94), Color(0.24, 0.36, 0.52, 0.72), 8, 1)
	_apply_pill_style(mute_button, Color(0.09, 0.135, 0.21, 0.94), Color(0.28, 0.42, 0.58, 0.78), 10, 1)
	_apply_pill_style(start_button, Color(0.114, 0.435, 0.910, 1.0), Color("#60C5FF"), 10, 2)

	start_button.add_theme_font_size_override("font_size", 19)
	start_button.add_theme_color_override("font_color", Color("#FFFFFF"))
	mute_button.add_theme_font_size_override("font_size", 14)

	_bind_button_feedback(minus_button, false)
	_bind_button_feedback(plus_button, false)
	_bind_button_feedback(mute_button, false)
	_bind_button_feedback(start_button, true)


func _bind_button_feedback(btn: Button, accent_hover: bool) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pivot_offset = btn.custom_minimum_size * 0.5
	btn.resized.connect(func() -> void: btn.pivot_offset = btn.size * 0.5)
	btn.mouse_entered.connect(func() -> void:
		var sfx := _get_sfx()
		if sfx != null:
			sfx.call("play_ui_hover")
		if accent_hover:
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(btn, "scale", Vector2(1.015, 1.015), 0.08)
	)
	btn.mouse_exited.connect(func() -> void:
		if accent_hover:
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(btn, "scale", Vector2.ONE, 0.08)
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
	normal.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.24)
	normal.shadow_size = 8 if border_w >= 2 else 0

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.lightened(0.12)
	hover.border_color = border_col.lightened(0.22)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_col.darkened(0.14)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)


func _style_preset_pill(btn: Button, active: bool) -> void:
	if active:
		_apply_pill_style(btn, Color(0.11, 0.42, 0.72, 0.95), Color("#38BDF8"), 8, 2)
		btn.add_theme_color_override("font_color", Color("#F8FAFC"))
	else:
		_apply_pill_style(btn, Color(0.08, 0.115, 0.18, 0.85), Color(0.22, 0.34, 0.50, 0.60), 8, 1)
		btn.add_theme_color_override("font_color", Color("#94A3B8"))


func _select_target_score(new_score: int) -> void:
	_target_score = clampi(new_score, 1, 15)
	_refresh_target_score_ui()
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_ui_click")


func _refresh_target_score_ui() -> void:
	target_score_value.text = "%d 分" % _target_score
	minus_button.disabled = _target_score <= 1
	plus_button.disabled = _target_score >= 15

	for val_key: Variant in _preset_buttons.keys():
		var val: int = int(val_key)
		var btn: Button = _preset_buttons[val_key] as Button
		_style_preset_pill(btn, val == _target_score)


func _get_base_accent() -> Color:
	var active_id: StringName = _hovered_theme_preset if _hovered_theme_preset != &"" else _map_theme_preset
	if active_id == &"random" or active_id == &"classic":
		return DEFAULT_ACCENT
	var def: Dictionary = MapThemeRenderer.get_theme_def(active_id)
	return def.get("accent_color", DEFAULT_ACCENT) as Color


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


func _select_map_theme(theme_id: StringName) -> void:
	_map_theme_preset = theme_id
	_refresh_map_theme_ui()
	if _hovered_slot_idx < 0:
		_target_accent = _get_base_accent()
	showcase_canvas.queue_redraw()
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_ui_click")


func _on_theme_pill_hover(theme_id: StringName, entered: bool) -> void:
	if entered:
		_hovered_theme_preset = theme_id
	elif _hovered_theme_preset == theme_id:
		_hovered_theme_preset = &""
	else:
		return
	_refresh_map_theme_header()
	if _hovered_slot_idx < 0:
		_target_accent = _get_base_accent()
	showcase_canvas.queue_redraw()


func _refresh_map_theme_ui() -> void:
	for spec: Dictionary in MAP_THEME_PRESETS:
		var tid: StringName = spec["id"] as StringName
		if not _map_theme_buttons.has(tid):
			continue
		var btn: Button = _map_theme_buttons[tid] as Button
		var swatch: Color = spec["swatch"] as Color
		var is_active: bool = tid == _map_theme_preset
		if is_active:
			var bg: Color = swatch.darkened(0.68)
			bg.a = 0.96
			_apply_pill_style(btn, bg, swatch.lightened(0.24), 8, 2)
			btn.add_theme_color_override("font_color", Color("#F8FAFC"))
		else:
			var normal := StyleBoxFlat.new()
			normal.bg_color = Color(0.08, 0.115, 0.18, 0.86)
			normal.border_color = Color(swatch.r, swatch.g, swatch.b, 0.56)
			normal.set_border_width_all(1)
			normal.border_width_left = 4
			normal.set_corner_radius_all(8)
			var hover := normal.duplicate() as StyleBoxFlat
			hover.bg_color = Color(0.12, 0.17, 0.26, 0.94)
			hover.border_color = swatch.lightened(0.20)
			var pressed := normal.duplicate() as StyleBoxFlat
			pressed.bg_color = Color(0.06, 0.09, 0.14, 0.95)
			btn.add_theme_stylebox_override("normal", normal)
			btn.add_theme_stylebox_override("hover", hover)
			btn.add_theme_stylebox_override("focus", hover)
			btn.add_theme_stylebox_override("pressed", pressed)
			btn.add_theme_color_override("font_color", Color("#CBD5E1"))
	_refresh_map_theme_header()


func _refresh_map_theme_header() -> void:
	var active_id: StringName = _hovered_theme_preset if _hovered_theme_preset != &"" else _map_theme_preset
	var full_text: String = "随机轮换 · 6 主题"
	var accent_col: Color = DEFAULT_ACCENT
	for spec: Dictionary in MAP_THEME_PRESETS:
		if (spec["id"] as StringName) == active_id:
			full_text = str(spec["full"])
			if active_id != &"random" and active_id != &"classic":
				accent_col = MapThemeRenderer.get_theme_def(active_id).get("accent_color", DEFAULT_ACCENT) as Color
			break
	if is_instance_valid(map_theme_value):
		map_theme_value.text = full_text
		map_theme_value.add_theme_color_override("font_color", accent_col)
	if is_instance_valid(showcase_caption):
		if active_id == &"random":
			showcase_caption.text = "弹道跳弹预览  ·  点击试射"
			showcase_caption.add_theme_color_override("font_color", Color(0.55, 0.65, 0.78, 0.78))
		else:
			var t_def: Dictionary = MapThemeRenderer.get_theme_def(active_id)
			showcase_caption.text = "弹道预览 · %s · 点击试射" % str(t_def.get("label", ""))
			showcase_caption.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.92))


func _select_difficulty(diff_id: StringName) -> void:
	_ai_difficulty = diff_id
	_refresh_difficulty_ui()
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_ui_click")


func _refresh_difficulty_ui() -> void:
	for key_var: Variant in _difficulty_buttons.keys():
		var did: StringName = key_var as StringName
		var btn: Button = _difficulty_buttons[key_var] as Button
		_style_preset_pill(btn, did == _ai_difficulty)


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
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_match_start")

	if _launch_tween != null and _launch_tween.is_valid():
		_launch_tween.kill()
	_launch_tween = create_tween()
	_launch_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_launch_tween.tween_property(content_margin, "modulate:a", 0.0, 0.16)
	_launch_tween.tween_callback(func() -> void:
		start_match_requested.emit(_target_score, _map_size_preset, _ai_difficulty, _map_theme_preset)
	)


func _apply_pod_hover_visuals(entry: Dictionary, is_hovered: bool) -> void:
	entry["applied_hovered"] = is_hovered
	var card: PanelContainer = entry["card"] as PanelContainer
	var sb: StyleBoxFlat = (entry["sb_hover"] if is_hovered else entry["sb_normal"]) as StyleBoxFlat
	card.add_theme_stylebox_override("panel", sb)

	var status_lbl: Label = entry["status_lbl"] as Label
	var col: Color = entry["color"] as Color
	if is_hovered:
		status_lbl.text = "锁定瞄准 · ACTIVE"
		status_lbl.add_theme_color_override("font_color", col.lightened(0.28))
	else:
		status_lbl.text = "STANDBY · 就绪"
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
		_target_accent = _get_base_accent()


func _update_hovered_slot_from_pos(pos: Vector2) -> void:
	var hit_idx: int = -1
	for entry: Dictionary in _faction_pods:
		var card: PanelContainer = entry["card"] as PanelContainer
		if card.get_global_rect().has_point(pos):
			hit_idx = int(entry["idx"])
			break
	_set_hovered_slot(hit_idx, false)


func _init_ambient_motes() -> void:
	_motes.clear()
	var vp_size: Vector2 = _get_canvas_size()
	for _i: int in range(mote_count):
		_motes.append({
			"pos": Vector2(_rng.randf_range(40.0, vp_size.x - 40.0), _rng.randf_range(40.0, vp_size.y - 40.0)),
			"vel": Vector2.from_angle(_rng.randf_range(0.0, TAU)) * _rng.randf_range(6.0, 14.0),
			"radius": _rng.randf_range(1.4, 2.5),
			"phase": _rng.randf_range(0.0, TAU),
		})


func _update_ambient_motes(delta: float, vp_size: Vector2) -> void:
	for m: Dictionary in _motes:
		var pos: Vector2 = m["pos"] as Vector2
		var vel: Vector2 = m["vel"] as Vector2
		pos += vel * delta
		if pos.x < 24.0:
			pos.x = 24.0
			vel.x = absf(vel.x)
		elif pos.x > vp_size.x - 24.0:
			pos.x = vp_size.x - 24.0
			vel.x = -absf(vel.x)
		if pos.y < 24.0:
			pos.y = 24.0
			vel.y = absf(vel.y)
		elif pos.y > vp_size.y - 24.0:
			pos.y = vp_size.y - 24.0
			vel.y = -absf(vel.y)
		m["pos"] = pos
		m["vel"] = vel


func _trigger_backdrop_ripple(pos: Vector2, col: Color, silent: bool) -> void:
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
		"duration": 0.72,
		"max_radius": 140.0,
		"color": col,
	})

	if not silent:
		var sfx := _get_sfx()
		if sfx != null:
			sfx.call("play_radar_ping")


func _update_ripples(delta: float) -> void:
	for i: int in range(_ripples.size() - 1, -1, -1):
		var r: Dictionary = _ripples[i]
		var age: float = float(r["age"]) + delta
		r["age"] = age
		if age >= float(r["duration"]):
			_ripples.remove_at(i)


func _update_faction_pods(delta: float) -> void:
	var rate: float = 1.0 - exp(-16.0 * delta)
	var global_pointer: Vector2 = get_global_transform() * _smooth_mouse_pos

	for entry: Dictionary in _faction_pods:
		var idx: int = int(entry["idx"])
		var is_hovered: bool = idx == _hovered_slot_idx
		var blend: float = lerpf(float(entry["hover_blend"]), 1.0 if is_hovered else 0.0, rate)
		entry["hover_blend"] = blend

		var card: PanelContainer = entry["card"] as PanelContainer
		var target_scale: float = lerpf(1.0, 1.028, blend)
		if absf(card.scale.x - target_scale) >= 0.0005:
			card.scale = Vector2(target_scale, target_scale)

		var pivot: Node2D = entry["pivot"] as Node2D
		var tank_sprite: Sprite2D = entry["tank_sprite"] as Sprite2D
		var shadow_sprite: Sprite2D = entry["shadow_sprite"] as Sprite2D
		var aim_vec: Vector2 = global_pointer - pivot.global_position
		if aim_vec.length_squared() > 4.0:
			var target_angle: float = aim_vec.angle()
			tank_sprite.rotation = lerp_angle(tank_sprite.rotation, target_angle, rate)
			shadow_sprite.rotation = tank_sprite.rotation


func _get_showcase_segments() -> Array[Dictionary]:
	var sz: Vector2 = showcase_canvas.size
	if sz.x < 40.0 or sz.y < 40.0:
		sz = Vector2(416.0, 128.0)
	var p: float = 10.0
	var tl := Vector2(p, p)
	var tr := Vector2(sz.x - p, p)
	var br := Vector2(sz.x - p, sz.y - p)
	var bl := Vector2(p, sz.y - p)
	return [
		{"a": tl, "b": tr, "inner": false},
		{"a": tr, "b": br, "inner": false},
		{"a": br, "b": bl, "inner": false},
		{"a": bl, "b": tl, "inner": false},
		{"a": Vector2(sz.x * 0.56, p), "b": Vector2(sz.x * 0.56, sz.y * 0.52), "inner": true},
		{"a": Vector2(sz.x * 0.62, sz.y * 0.72), "b": Vector2(sz.x - p - 24.0, sz.y * 0.72), "inner": true},
	]


func _trace_showcase_ray(origin: Vector2, dir: Vector2, max_bounces: int = 3) -> void:
	var segs: Array[Dictionary] = _get_showcase_segments()
	var pts := PackedVector2Array([origin])
	var bounces: Array[Vector2] = []
	var cur: Vector2 = origin
	var d: Vector2 = dir.normalized()

	for _b: int in range(max_bounces + 1):
		var best_t: float = INF
		var best_normal: Vector2 = Vector2.UP
		var hit_pos: Vector2 = Vector2.ZERO
		for s: Dictionary in segs:
			var sa: Vector2 = s["a"] as Vector2
			var sb: Vector2 = s["b"] as Vector2
			var ab: Vector2 = sb - sa
			var denom: float = d.x * ab.y - d.y * ab.x
			if absf(denom) < 0.0001:
				continue
			var ac: Vector2 = sa - cur
			var t: float = (ac.x * ab.y - ac.y * ab.x) / denom
			var u: float = (ac.x * d.y - ac.y * d.x) / denom
			if t > 0.5 and u >= -0.005 and u <= 1.005 and t < best_t:
				best_t = t
				hit_pos = cur + d * t
				var norm := Vector2(-ab.y, ab.x).normalized()
				if norm.dot(d) > 0.0:
					norm = -norm
				best_normal = norm
		if best_t >= INF * 0.5:
			break
		pts.append(hit_pos)
		if bounces.size() >= max_bounces:
			break
		bounces.append(hit_pos)
		d = d.bounce(best_normal).normalized()
		cur = hit_pos + best_normal * 1.2

	_showcase_trace_points = pts
	_showcase_bounces = bounces


func _update_showcase_state(delta: float) -> void:
	_update_showcase_preview(delta)
	for i: int in range(_demo_bullets.size() - 1, -1, -1):
		var b: Dictionary = _demo_bullets[i]
		b["age"] = float(b["age"]) + delta
		if float(b["age"]) >= float(b["duration"]):
			_demo_bullets.remove_at(i)
			continue
		var pts: PackedVector2Array = b["points"] as PackedVector2Array
		var idx: int = int(b["seg_idx"])
		if idx >= pts.size() - 1:
			_demo_bullets.remove_at(i)
			continue
		var p0: Vector2 = pts[idx]
		var p1: Vector2 = pts[idx + 1]
		var seg_len: float = maxf(p0.distance_to(p1), 1.0)
		var advance: float = float(b["speed"]) * delta / seg_len
		var new_t: float = float(b["seg_t"]) + advance
		while new_t >= 1.0 and idx < pts.size() - 2:
			new_t -= 1.0
			idx += 1
		if idx >= pts.size() - 1 or new_t >= 1.0:
			_demo_bullets.remove_at(i)
			continue
		b["seg_idx"] = idx
		b["seg_t"] = new_t


func _update_showcase_preview(delta: float = 0.0) -> void:
	var tank_origin: Vector2 = showcase_tank_pivot.position
	var local_mouse: Vector2 = _smooth_mouse_pos - showcase_canvas.position
	if is_instance_valid(ricochet_showcase):
		var sc_offset: Vector2 = get_global_transform() * _smooth_mouse_pos - showcase_canvas.global_position
		if sc_offset.length_squared() > 1.0:
			local_mouse = sc_offset

	var aim_vec: Vector2 = local_mouse - tank_origin
	if aim_vec.length_squared() < 4.0:
		aim_vec = Vector2.RIGHT.rotated(-0.28)
	var target_ang: float = aim_vec.angle()
	if is_instance_valid(_showcase_tank_sprite):
		if delta > 0.0:
			var r_alpha: float = 1.0 - exp(-22.0 * delta)
			_showcase_tank_sprite.rotation = lerp_angle(_showcase_tank_sprite.rotation, target_ang, r_alpha)
		else:
			_showcase_tank_sprite.rotation = target_ang
		if is_instance_valid(_showcase_shadow_sprite):
			_showcase_shadow_sprite.rotation = _showcase_tank_sprite.rotation

	var dir: Vector2 = Vector2.RIGHT.rotated(_showcase_tank_sprite.rotation if is_instance_valid(_showcase_tank_sprite) else target_ang)
	_trace_showcase_ray(tank_origin + dir * 18.0, dir, 3)


func _spawn_showcase_bullet() -> void:
	_update_showcase_preview(0.0)
	if _showcase_trace_points.size() < 2:
		return
	while _demo_bullets.size() >= 5:
		_demo_bullets.pop_front()
	_demo_bullets.append({
		"points": _showcase_trace_points.duplicate(),
		"seg_idx": 0,
		"seg_t": 0.0,
		"speed": 360.0,
		"age": 0.0,
		"duration": 1.6,
	})


func _sync_shader_uniforms() -> void:
	var mat := shader_bg.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("resolution", _get_canvas_size())
	mat.set_shader_parameter("mouse_uv", _mouse_uv)
	mat.set_shader_parameter("accent_color", Vector3(_current_accent.r, _current_accent.g, _current_accent.b))
	var sec := _current_accent.darkened(0.48)
	mat.set_shader_parameter("secondary_color", Vector3(sec.r, sec.g, sec.b))
	mat.set_shader_parameter("click_time", _click_timer)
	mat.set_shader_parameter("click_active", _click_active)


func _on_bg_canvas_draw() -> void:
	var vp_size: Vector2 = _get_canvas_size()
	for m: Dictionary in _motes:
		var pos: Vector2 = (m["pos"] as Vector2) + _bg_parallax_offset * 0.45
		var pulse: float = 0.45 + 0.55 * sin(_elapsed * 1.4 + float(m["phase"]))
		var col := Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.14 + 0.14 * pulse)
		bg_vector_canvas.draw_circle(pos, float(m["radius"]), col)

	for r: Dictionary in _ripples:
		var t: float = clampf(float(r["age"]) / maxf(float(r["duration"]), 0.01), 0.0, 1.0)
		var rad: float = lerpf(8.0, float(r["max_radius"]), 1.0 - pow(1.0 - t, 3.0))
		var col: Color = r["color"] as Color
		var fade: float = (1.0 - t) * 0.65
		bg_vector_canvas.draw_arc(r["pos"] as Vector2, rad, 0.0, TAU, 44, Color(col.r, col.g, col.b, fade), 1.8 * (1.0 - t * 0.5), true)

	# Subtle corner L-brackets anchoring viewport frame
	var pad: float = 20.0
	var arm: float = 20.0
	var brk_col := Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.30)
	bg_vector_canvas.draw_polyline(PackedVector2Array([Vector2(pad, pad + arm), Vector2(pad, pad), Vector2(pad + arm, pad)]), brk_col, 1.4, true)
	bg_vector_canvas.draw_polyline(PackedVector2Array([Vector2(vp_size.x - pad - arm, pad), Vector2(vp_size.x - pad, pad), Vector2(vp_size.x - pad, pad + arm)]), brk_col, 1.4, true)
	bg_vector_canvas.draw_polyline(PackedVector2Array([Vector2(pad, vp_size.y - pad - arm), Vector2(pad, vp_size.y - pad), Vector2(pad + arm, vp_size.y - pad)]), brk_col, 1.4, true)
	bg_vector_canvas.draw_polyline(PackedVector2Array([Vector2(vp_size.x - pad - arm, vp_size.y - pad), Vector2(vp_size.x - pad, vp_size.y - pad), Vector2(vp_size.x - pad, vp_size.y - pad - arm)]), brk_col, 1.4, true)


func _on_divider_draw() -> void:
	var w: float = divider_track.size.x
	var h: float = divider_track.size.y
	if w < 10.0:
		return
	var y: float = h * 0.5
	divider_track.draw_line(Vector2(0.0, y), Vector2(w * 0.35, y), Color(_current_accent.r, _current_accent.g, _current_accent.b, 0.65), 1.5, true)
	divider_track.draw_line(Vector2(w * 0.35, y), Vector2(w, y), Color(0.24, 0.34, 0.48, 0.28), 1.0, true)


func _on_showcase_draw() -> void:
	var sz: Vector2 = showcase_canvas.size
	if sz.x < 40.0 or sz.y < 40.0:
		return

	var preview_id: StringName = _hovered_theme_preset if _hovered_theme_preset != &"" else _map_theme_preset
	var is_scenic: bool = preview_id != &"random" and preview_id != &"classic"
	var p_def: Dictionary = MapThemeRenderer.get_theme_def(preview_id) if is_scenic else {}
	var inner_rect := Rect2(10.0, 10.0, sz.x - 20.0, sz.y - 20.0)

	if is_scenic:
		var bg_o: Color = p_def.get("bg_outer", Color("#111827")) as Color
		var floor_c: Color = (p_def.get("floor_color", Color("#EAECEF")) as Color).lerp(bg_o, 0.18)
		showcase_canvas.draw_rect(Rect2(Vector2.ZERO, sz), bg_o, true)
		showcase_canvas.draw_rect(inner_rect, floor_c, true)

	# Subtle drafting / stone tile grid lines
	var grid_col: Color = Color(0.22, 0.34, 0.50, 0.14)
	if is_scenic:
		var gc: Color = p_def.get("grid_color", grid_col) as Color
		grid_col = Color(gc.r, gc.g, gc.b, 0.50)
	var step: float = 28.0
	var gx: float = step
	while gx < sz.x:
		showcase_canvas.draw_line(Vector2(gx, 10.0), Vector2(gx, sz.y - 10.0), grid_col, 1.0)
		gx += step
	var gy: float = step
	while gy < sz.y:
		showcase_canvas.draw_line(Vector2(10.0, gy), Vector2(sz.x - 10.0, gy), grid_col, 1.0)
		gy += step

	# Scenic miniature preview corner motifs inside RicochetShowcase
	if is_scenic:
		match preview_id:
			&"new_year":
				showcase_canvas.draw_circle(Vector2(sz.x - 28.0, 28.0), 10.5, Color(1.0, 0.48, 0.16, 0.18))
				showcase_canvas.draw_circle(Vector2(sz.x - 28.0, 28.0), 5.5, Color("#D61F2C"))
				showcase_canvas.draw_arc(Vector2(sz.x - 28.0, 28.0), 5.5, 0.0, TAU, 14, Color("#F5C852"), 1.2)
				showcase_canvas.draw_circle(Vector2(sz.x - 26.0, sz.y - 24.0), 5.5, Color("#D61F2C"))
				showcase_canvas.draw_arc(Vector2(sz.x - 26.0, sz.y - 24.0), 5.5, 0.0, TAU, 14, Color("#F5C852"), 1.2)
				showcase_canvas.draw_circle(Vector2(sz.x * 0.5, sz.y * 0.5), 22.0, Color(0.86, 0.20, 0.22, 0.12))
			&"christmas":
				for sp: Vector2 in [Vector2(sz.x - 34.0, 30.0), Vector2(sz.x - 74.0, sz.y - 30.0), Vector2(46.0, 30.0)]:
					for k: int in range(3):
						var sd := Vector2.from_angle(float(k) * PI / 3.0)
						showcase_canvas.draw_line(sp - sd * 7.0, sp + sd * 7.0, Color(0.60, 0.80, 0.96, 0.60), 1.4)
			&"dragon_boat":
				showcase_canvas.draw_arc(Vector2(sz.x - 42.0, sz.y * 0.5), 26.0, -1.0, 1.0, 16, Color(0.12, 0.55, 0.44, 0.35), 2.4)
				showcase_canvas.draw_arc(Vector2(sz.x - 28.0, sz.y * 0.5), 22.0, -1.0, 1.0, 16, Color(0.85, 0.65, 0.24, 0.35), 2.0)
			&"west_lake":
				var lp := Vector2(sz.x - 40.0, sz.y - 32.0)
				showcase_canvas.draw_circle(lp, 12.0, Color("#1E6F54"))
				showcase_canvas.draw_circle(lp + Vector2(-4.0, -4.0), 5.5, Color("#F48FB1"))
				showcase_canvas.draw_arc(Vector2(sz.x - 110.0, 44.0), 14.0, 0.0, TAU, 20, Color(0.24, 0.52, 0.56, 0.30), 1.2)
			&"alpine":
				var px: float = sz.x - 44.0
				showcase_canvas.draw_colored_polygon(PackedVector2Array([
					Vector2(px, 20.0), Vector2(px + 22.0, 56.0), Vector2(px - 22.0, 56.0)
				]), Color("#475569"))
				showcase_canvas.draw_colored_polygon(PackedVector2Array([
					Vector2(px, 20.0), Vector2(px + 10.0, 36.0), Vector2(px - 10.0, 36.0)
				]), Color("#E2EFF8"))

	# Blueprint / themed arena walls
	for s: Dictionary in _get_showcase_segments():
		var sa: Vector2 = s["a"] as Vector2
		var sb: Vector2 = s["b"] as Vector2
		var is_inner: bool = bool(s["inner"])
		if is_scenic:
			var w_col: Color = p_def.get("wall_color", Color("#3A414C")) as Color
			var hi_col: Color = p_def.get("wall_trim", Color("#F5C852")) as Color
			showcase_canvas.draw_line(sa, sb, w_col, 5.2 if is_inner else 4.0, true)
			showcase_canvas.draw_line(sa, sb, hi_col, 1.5, true)
		else:
			var w_col: Color = Color(0.42, 0.58, 0.78, 0.85) if is_inner else Color(0.26, 0.38, 0.55, 0.70)
			showcase_canvas.draw_line(sa, sb, w_col, 3.6 if is_inner else 2.2, true)

	# 3-bounce analytical dotted ricochet laser path
	if _showcase_trace_points.size() >= 2:
		var laser_accent: Color = (p_def.get("accent_color", _current_accent) as Color) if is_scenic else _current_accent
		for i: int in range(_showcase_trace_points.size() - 1):
			var p0: Vector2 = _showcase_trace_points[i]
			var p1: Vector2 = _showcase_trace_points[i + 1]
			var diff: Vector2 = p1 - p0
			var dist: float = diff.length()
			if dist < 1.0:
				continue
			var dir: Vector2 = diff / dist
			var alpha: float = maxf(0.28, 0.88 - float(i) * 0.18)
			var line_col := Color(laser_accent.r, laser_accent.g, laser_accent.b, alpha)
			var cur: float = fmod(_elapsed * 24.0, 12.0)
			while cur < dist:
				var a: Vector2 = p0 + dir * cur
				var b: Vector2 = p0 + dir * minf(cur + 6.0, dist)
				if is_scenic:
					showcase_canvas.draw_line(a, b, Color(0.05, 0.08, 0.14, 0.42), 3.0, true)
				showcase_canvas.draw_line(a, b, line_col, 1.8, true)
				cur += 12.0

		for bp: Vector2 in _showcase_bounces:
			if is_scenic:
				showcase_canvas.draw_circle(bp, 4.8, Color(0.05, 0.08, 0.14, 0.55))
			showcase_canvas.draw_circle(bp, 3.6, Color(laser_accent.r, laser_accent.g, laser_accent.b, 0.85))
			showcase_canvas.draw_circle(bp, 1.8, Color.WHITE)

	# Active demo ricochet bullets clicked by the user
	for b_item: Dictionary in _demo_bullets:
		var pts: PackedVector2Array = b_item["points"] as PackedVector2Array
		var idx: int = int(b_item["seg_idx"])
		if idx < pts.size() - 1:
			var p0: Vector2 = pts[idx]
			var p1: Vector2 = pts[idx + 1]
			var bpos: Vector2 = p0.lerp(p1, float(b_item["seg_t"]))
			var bdir: Vector2 = (p1 - p0).normalized()
			showcase_canvas.draw_line(bpos - bdir * 12.0, bpos, Color("#7CE8FF"), 2.8, true)
			showcase_canvas.draw_circle(bpos, 4.0, Color.WHITE)

	if is_scenic:
		showcase_canvas.draw_rect(Rect2(11.0, 11.0, 174.0, 19.0), Color(0.04, 0.06, 0.10, 0.58), true)
