class_name MapSelectScreen
extends Control
## Standalone full-screen map theme selector (3x2 HD scenic thumbnail cards) with top-bar
## segmented match settings (score / size / AI difficulty), hover glow, double-click launch,
## and per-round random theme rotation toggle.

signal back_requested()
signal start_match_requested(target_score: int, map_size_preset: StringName, ai_difficulty: StringName, map_theme_preset: StringName, player_count: int)

const MODE_PRESETS: Array[Dictionary] = [
	{"id": 1, "label": "1P + 3 AI", "short": "1P+3AI"},
	{"id": 2, "label": "2P + 2 AI", "short": "2P+2AI"},
]
const THEME_MECHANIC_HINTS: Dictionary = {
	&"classic": "纯净竞技",
	&"christmas": "冰面微漂移",
	&"west_lake": "荷花传送池",
	&"new_year": "可爆灯笼桶",
	&"dragon_boat": "江流加速带",
	&"alpine": "阵风弹道偏移",
}
const AMBIENT_ALPHA: float = 0.32
const SCORE_PRESETS: Array[int] = [3, 5, 7, 10]
const MAP_SIZE_PRESETS: Array[Dictionary] = [
	{"id": &"random", "label": "随机", "full": "随机尺寸"},
	{"id": &"small", "label": "小", "full": "小 8×6"},
	{"id": &"medium", "label": "中", "full": "中 10×7"},
	{"id": &"large", "label": "大", "full": "大 12×8"},
]
const DIFFICULTY_PRESETS: Array[Dictionary] = [
	{"id": &"normal", "label": "休闲", "full": "休闲 AI"},
	{"id": &"smart", "label": "精英", "full": "精英 AI"},
	{"id": &"master", "label": "大师", "full": "大师 AI"},
]

@export var random_pulse_interval: float = 2.5
@export var ambient_fade_duration: float = 0.65

@onready var ambient_bg: TextureRect = $AmbientBg
@onready var ambient_bg_next: TextureRect = $AmbientBgNext
@onready var top_bar: PanelContainer = $LayoutVBox/TopBar
@onready var back_button: Button = $LayoutVBox/TopBar/TopMargin/TopRow/BackButton
@onready var mode_presets_box: HBoxContainer = $LayoutVBox/TopBar/TopMargin/TopRow/SettingsBar/ModeGroup/ModePresetsBox
@onready var score_presets_box: HBoxContainer = $LayoutVBox/TopBar/TopMargin/TopRow/SettingsBar/ScoreGroup/ScorePresetsBox
@onready var map_size_presets_box: HBoxContainer = $LayoutVBox/TopBar/TopMargin/TopRow/SettingsBar/MapSizeGroup/MapSizePresetsBox
@onready var difficulty_presets_box: HBoxContainer = $LayoutVBox/TopBar/TopMargin/TopRow/SettingsBar/DifficultyGroup/DifficultyPresetsBox
@onready var cards_grid: GridContainer = $LayoutVBox/CardsMargin/CardsGrid
@onready var bottom_bar: PanelContainer = $LayoutVBox/BottomBar
@onready var random_toggle_button: Button = $LayoutVBox/BottomBar/BottomMargin/BottomRow/RandomToggleButton
@onready var summary_label: Label = $LayoutVBox/BottomBar/BottomMargin/BottomRow/SummaryLabel
@onready var enter_battle_button: Button = $LayoutVBox/BottomBar/BottomMargin/BottomRow/EnterBattleButton

var _player_count: int = 1
var _target_score: int = GameConfig.DEFAULT_WIN_SCORE
var _map_size_preset: StringName = &"random"
var _ai_difficulty: StringName = &"smart"
var _selected_theme_id: StringName = &"new_year"
var _random_rotation: bool = true
var _hovered_theme_id: StringName = &""
var _random_pulse_idx: int = 0
var _random_pulse_elapsed: float = 0.0
var _card_style_update_count: int = 0
var _is_launching: bool = false
var _ambient_tween: Tween = null
var _current_ambient_tex: Texture2D = null

var _mode_buttons: Dictionary = {}
var _score_buttons: Dictionary = {}
var _map_size_buttons: Dictionary = {}
var _difficulty_buttons: Dictionary = {}
var _card_entries: Dictionary = {}
var _card_order: Array[StringName] = []
var _pill_style_active: StyleBoxFlat = null
var _pill_style_normal: StyleBoxFlat = null
var _pill_style_hover: StyleBoxFlat = null
var _pill_style_pressed: StyleBoxFlat = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_shared_pill_styles()
	_style_chrome_bars()
	_build_mode_pills()
	_build_score_pills()
	_build_map_size_pills()
	_build_difficulty_pills()
	_build_theme_cards()
	_bind_action_buttons()
	_refresh_all_ui(true)
	set_process(false)


func _process(delta: float) -> void:
	if not visible or not _random_rotation or _card_order.is_empty():
		return
	_random_pulse_elapsed += delta
	if _random_pulse_elapsed >= random_pulse_interval:
		_random_pulse_elapsed = 0.0
		var prev_idx: int = _random_pulse_idx
		_random_pulse_idx = (_random_pulse_idx + 1) % _card_order.size()
		_apply_card_visual(_card_order[prev_idx])
		_apply_card_visual(_card_order[_random_pulse_idx])
		if _hovered_theme_id == &"":
			_update_ambient_bg(_card_order[_random_pulse_idx])


## Opens the standalone full-screen map selection screen synced to Main's current settings.
func show_screen(
	p_target_score: int,
	p_map_size: StringName = &"",
	p_ai_difficulty: StringName = &"",
	p_map_theme: StringName = &"",
	p_player_count: int = -1
) -> void:
	_is_launching = false
	_hovered_theme_id = &""
	_target_score = clampi(p_target_score, 1, 15)
	if p_player_count == 1 or p_player_count == 2:
		_player_count = p_player_count
	if p_map_size != &"":
		_map_size_preset = p_map_size
	if p_ai_difficulty != &"":
		_ai_difficulty = p_ai_difficulty
	if p_map_theme == &"random":
		_random_rotation = true
	elif p_map_theme != &"" and GameConfig.MAP_THEME_DEFS.has(p_map_theme):
		_random_rotation = false
		_selected_theme_id = p_map_theme

	_random_pulse_elapsed = 0.0
	for tid: StringName in _card_order:
		var entry: Dictionary = _card_entries[tid] as Dictionary
		var card: PanelContainer = entry["card"] as PanelContainer
		if is_instance_valid(card):
			card.scale = Vector2.ONE
		entry["applied_state"] = &""

	visible = true
	modulate = Color.WHITE
	set_process(true)
	_refresh_all_ui(true)
	enter_battle_button.grab_focus()


## Hides the map selection screen and halts its pulse timer.
func hide_screen() -> void:
	_is_launching = false
	if _ambient_tween != null and _ambient_tween.is_valid():
		_ambient_tween.kill()
	_ambient_tween = null
	visible = false
	set_process(false)


func get_player_count() -> int:
	return _player_count


func set_player_count(count: int) -> void:
	_player_count = clampi(count, 1, 2)
	_refresh_setting_pills()
	_refresh_summary_and_cta()


func get_target_score() -> int:
	return _target_score


func get_map_size_preset() -> StringName:
	return _map_size_preset


func get_ai_difficulty() -> StringName:
	return _ai_difficulty


func get_map_theme_preset() -> StringName:
	return &"random" if _random_rotation else _selected_theme_id


func is_random_rotation_enabled() -> bool:
	return _random_rotation


func get_selected_card_theme() -> StringName:
	return _selected_theme_id


func get_card_count() -> int:
	return _card_order.size()


func get_card_node(theme_id: StringName) -> PanelContainer:
	if _card_entries.has(theme_id):
		return (_card_entries[theme_id] as Dictionary)["card"] as PanelContainer
	return null


func get_card_texture(theme_id: StringName) -> Texture2D:
	if _card_entries.has(theme_id):
		var tr: TextureRect = (_card_entries[theme_id] as Dictionary)["thumb"] as TextureRect
		if is_instance_valid(tr):
			return tr.texture
	return null


func get_card_style_update_count() -> int:
	return _card_style_update_count


## Programmatically selects a theme card (turning off random rotation).
func select_theme_card(theme_id: StringName, play_sound: bool = false) -> void:
	if not _card_entries.has(theme_id):
		return
	_random_rotation = false
	_selected_theme_id = theme_id
	_refresh_cards_visuals()
	_refresh_random_toggle_ui()
	_refresh_summary_and_cta()
	_update_ambient_bg(theme_id)
	if play_sound:
		var sfx := _get_sfx()
		if sfx != null:
			sfx.call("play_ui_click")


## Programmatically simulates hovering a theme card (pass &"" to clear hover).
func simulate_card_hover(theme_id: StringName) -> void:
	var prev: StringName = _hovered_theme_id
	if prev == theme_id:
		return
	_hovered_theme_id = theme_id
	if prev != &"" and _card_entries.has(prev):
		_apply_card_visual(prev)
		_tween_card_scale(prev, 1.0)
	if theme_id != &"" and _card_entries.has(theme_id):
		_apply_card_visual(theme_id)
		_tween_card_scale(theme_id, 1.03)
		_update_ambient_bg(theme_id)
	else:
		var fallback_id: StringName = _card_order[_random_pulse_idx] if (_random_rotation and not _card_order.is_empty()) else _selected_theme_id
		_update_ambient_bg(fallback_id)


func _get_sfx() -> Node:
	return get_node_or_null("/root/SfxManager")


func _init_shared_pill_styles() -> void:
	_pill_style_normal = StyleBoxFlat.new()
	_pill_style_normal.bg_color = Color(0.10, 0.145, 0.22, 0.86)
	_pill_style_normal.border_color = Color(1.0, 1.0, 1.0, 0.14)
	_pill_style_normal.set_border_width_all(1)
	_pill_style_normal.set_corner_radius_all(8)
	_pill_style_normal.content_margin_left = 7
	_pill_style_normal.content_margin_right = 7

	_pill_style_hover = _pill_style_normal.duplicate() as StyleBoxFlat
	_pill_style_hover.bg_color = Color(0.15, 0.21, 0.31, 0.94)
	_pill_style_hover.border_color = Color(0.45, 0.78, 0.99, 0.55)

	_pill_style_pressed = _pill_style_normal.duplicate() as StyleBoxFlat
	_pill_style_pressed.bg_color = Color(0.08, 0.11, 0.17, 0.96)

	_pill_style_active = StyleBoxFlat.new()
	_pill_style_active.bg_color = Color(0.12, 0.45, 0.80, 0.96)
	_pill_style_active.border_color = Color("#5FD2FF")
	_pill_style_active.set_border_width_all(2)
	_pill_style_active.set_corner_radius_all(8)
	_pill_style_active.content_margin_left = 7
	_pill_style_active.content_margin_right = 7


func _style_chrome_bars() -> void:
	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = Color(0.055, 0.086, 0.145, 0.92)
	top_sb.border_color = Color(1.0, 1.0, 1.0, 0.12)
	top_sb.border_width_bottom = 1
	top_bar.add_theme_stylebox_override("panel", top_sb)

	var bot_sb := StyleBoxFlat.new()
	bot_sb.bg_color = Color(0.055, 0.086, 0.145, 0.94)
	bot_sb.border_color = Color(1.0, 1.0, 1.0, 0.12)
	bot_sb.border_width_top = 1
	bottom_bar.add_theme_stylebox_override("panel", bot_sb)

	var back_sb := StyleBoxFlat.new()
	back_sb.bg_color = Color(0.10, 0.15, 0.24, 0.88)
	back_sb.border_color = Color(1.0, 1.0, 1.0, 0.20)
	back_sb.set_border_width_all(1)
	back_sb.set_corner_radius_all(9)
	var back_hover := back_sb.duplicate() as StyleBoxFlat
	back_hover.bg_color = Color(0.15, 0.22, 0.34, 0.96)
	back_hover.border_color = Color("#60C5FF")
	back_button.add_theme_stylebox_override("normal", back_sb)
	back_button.add_theme_stylebox_override("hover", back_hover)
	back_button.add_theme_stylebox_override("focus", back_hover)
	back_button.add_theme_stylebox_override("pressed", back_sb)
	back_button.add_theme_color_override("font_color", Color("#E2E8F0"))

	_apply_enter_button_style(Color("#1A6EE8"), Color("#6BD4FF"))


func _apply_enter_button_style(bg_col: Color, border_col: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.border_color = border_col
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(12)
	normal.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.34)
	normal.shadow_size = 14
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.lightened(0.14)
	hover.border_color = border_col.lightened(0.18)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_col.darkened(0.14)
	enter_battle_button.add_theme_stylebox_override("normal", normal)
	enter_battle_button.add_theme_stylebox_override("hover", hover)
	enter_battle_button.add_theme_stylebox_override("focus", hover)
	enter_battle_button.add_theme_stylebox_override("pressed", pressed)
	enter_battle_button.add_theme_color_override("font_color", Color("#FFFFFF"))


func _build_mode_pills() -> void:
	_clear_box(mode_presets_box)
	_mode_buttons.clear()
	for spec: Dictionary in MODE_PRESETS:
		var mid: int = int(spec["id"])
		var btn := _make_compact_pill(str(spec["label"]), 72.0)
		btn.pressed.connect(func() -> void:
			_player_count = mid
			_refresh_setting_pills()
			_refresh_summary_and_cta()
			_play_click()
		)
		mode_presets_box.add_child(btn)
		_mode_buttons[mid] = btn


func _build_score_pills() -> void:
	_clear_box(score_presets_box)
	_score_buttons.clear()
	for val: int in SCORE_PRESETS:
		var btn := _make_compact_pill("%d" % val, 30.0)
		var v: int = val
		btn.pressed.connect(func() -> void:
			_target_score = v
			_refresh_setting_pills()
			_refresh_summary_and_cta()
			_play_click()
		)
		score_presets_box.add_child(btn)
		_score_buttons[val] = btn


func _build_map_size_pills() -> void:
	_clear_box(map_size_presets_box)
	_map_size_buttons.clear()
	for spec: Dictionary in MAP_SIZE_PRESETS:
		var pid: StringName = spec["id"] as StringName
		var btn := _make_compact_pill(str(spec["label"]), 36.0)
		btn.pressed.connect(func() -> void:
			_map_size_preset = pid
			_refresh_setting_pills()
			_refresh_summary_and_cta()
			_play_click()
		)
		map_size_presets_box.add_child(btn)
		_map_size_buttons[pid] = btn


func _build_difficulty_pills() -> void:
	_clear_box(difficulty_presets_box)
	_difficulty_buttons.clear()
	for spec: Dictionary in DIFFICULTY_PRESETS:
		var did: StringName = spec["id"] as StringName
		var btn := _make_compact_pill(str(spec["label"]), 40.0)
		btn.pressed.connect(func() -> void:
			_ai_difficulty = did
			_refresh_setting_pills()
			_refresh_summary_and_cta()
			_play_click()
		)
		difficulty_presets_box.add_child(btn)
		_difficulty_buttons[did] = btn


func _make_compact_pill(label_text: String, min_w: float) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(min_w, 30.0)
	btn.add_theme_font_size_override("font_size", 12)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(_play_hover)
	return btn


func _build_theme_cards() -> void:
	_clear_box(cards_grid)
	_card_entries.clear()
	_card_order.clear()

	# Shared vertical dark gradient texture for bottom info bar across all 6 cards
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(0.025, 0.04, 0.08, 0.0),
		Color(0.025, 0.04, 0.08, 0.56),
		Color(0.025, 0.04, 0.08, 0.92),
	])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.width = 4
	grad_tex.height = 96
	grad_tex.fill_from = Vector2(0.5, 0.0)
	grad_tex.fill_to = Vector2(0.5, 1.0)

	for tid: StringName in GameConfig.MAP_THEME_ORDER:
		var def: Dictionary = MapThemeRenderer.get_theme_def(tid)
		var accent: Color = def.get("accent_color", Color("#38BDF8")) as Color
		var swatch: Color = def.get("swatch_color", accent) as Color
		var bg_path: String = str(def.get("bg_texture", ""))
		var tex: Texture2D = ResourceLoader.load(bg_path) as Texture2D if (not bg_path.is_empty() and ResourceLoader.exists(bg_path)) else null

		var card := PanelContainer.new()
		card.name = "ThemeCard_%s" % String(tid)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.resized.connect(func() -> void: card.pivot_offset = card.size * 0.5)

		# Pre-cached StyleBoxFlat states (zero per-frame allocations or overrides)
		var sb_normal := _make_card_border_style(Color(1.0, 1.0, 1.0, 0.16), 2, 10, Color(0.0, 0.0, 0.0, 0.40))
		var sb_hover := _make_card_border_style(accent.lightened(0.20), 3, 18, Color(accent.r, accent.g, accent.b, 0.42))
		var sb_selected := _make_card_border_style(swatch.lightened(0.22), 4, 22, Color(swatch.r, swatch.g, swatch.b, 0.52))
		var sb_random_dim := _make_card_border_style(Color(0.26, 0.58, 0.82, 0.36), 2, 10, Color(0.0, 0.0, 0.0, 0.38))
		var sb_random_pulse := _make_card_border_style(Color("#5FD2FF"), 3, 18, Color(0.22, 0.74, 0.97, 0.42))

		card.add_theme_stylebox_override("panel", sb_normal)
		cards_grid.add_child(card)

		# Inner rounded clip container (12px rounded corners clipping the HD thumbnail)
		var clip_panel := PanelContainer.new()
		clip_panel.name = "ClipPanel"
		clip_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		clip_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		clip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var clip_sb := StyleBoxFlat.new()
		clip_sb.bg_color = Color("#111827")
		clip_sb.set_corner_radius_all(12)
		clip_panel.add_theme_stylebox_override("panel", clip_sb)
		card.add_child(clip_panel)

		var content_root := Control.new()
		content_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_panel.add_child(content_root)

		var thumb := TextureRect.new()
		thumb.name = "ThumbRect"
		thumb.texture = tex
		thumb.set_anchors_preset(Control.PRESET_FULL_RECT)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content_root.add_child(thumb)

		var bottom_grad := TextureRect.new()
		bottom_grad.texture = grad_tex
		bottom_grad.anchor_left = 0.0
		bottom_grad.anchor_right = 1.0
		bottom_grad.anchor_top = 1.0
		bottom_grad.anchor_bottom = 1.0
		bottom_grad.offset_top = -88.0
		bottom_grad.offset_bottom = 0.0
		bottom_grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bottom_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content_root.add_child(bottom_grad)

		var info_margin := MarginContainer.new()
		info_margin.anchor_left = 0.0
		info_margin.anchor_right = 1.0
		info_margin.anchor_top = 1.0
		info_margin.anchor_bottom = 1.0
		info_margin.offset_top = -64.0
		info_margin.offset_bottom = 0.0
		info_margin.add_theme_constant_override("margin_left", 16)
		info_margin.add_theme_constant_override("margin_right", 14)
		info_margin.add_theme_constant_override("margin_bottom", 11)
		info_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content_root.add_child(info_margin)

		var info_row := HBoxContainer.new()
		info_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_margin.add_child(info_row)

		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_col.size_flags_vertical = Control.SIZE_SHRINK_END
		text_col.add_theme_constant_override("separation", 1)
		text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_row.add_child(text_col)

		var name_lbl := Label.new()
		name_lbl.text = str(def.get("label", ""))
		name_lbl.add_theme_font_size_override("font_size", 20)
		name_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
		name_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
		name_lbl.add_theme_constant_override("shadow_offset_y", 2)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_col.add_child(name_lbl)

		var sub_lbl := Label.new()
		sub_lbl.text = str(def.get("subtitle", ""))
		sub_lbl.add_theme_font_size_override("font_size", 12)
		sub_lbl.add_theme_color_override("font_color", accent.lightened(0.26))
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_col.add_child(sub_lbl)

		var tag_pill := PanelContainer.new()
		tag_pill.size_flags_vertical = Control.SIZE_SHRINK_END
		tag_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tag_sb := StyleBoxFlat.new()
		tag_sb.bg_color = Color(0.06, 0.09, 0.15, 0.78)
		tag_sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
		tag_sb.set_border_width_all(1)
		tag_sb.set_corner_radius_all(6)
		tag_sb.content_margin_left = 8
		tag_sb.content_margin_right = 8
		tag_sb.content_margin_top = 2
		tag_sb.content_margin_bottom = 2
		tag_pill.add_theme_stylebox_override("panel", tag_sb)
		var tag_lbl := Label.new()
		tag_lbl.text = str(THEME_MECHANIC_HINTS.get(tid, def.get("tag", "主题")))
		tag_lbl.add_theme_font_size_override("font_size", 11)
		tag_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_pill.add_child(tag_lbl)
		info_row.add_child(tag_pill)

		# Top-right status badge ("✓ 已选" or "↻ 轮换")
		var status_badge := PanelContainer.new()
		status_badge.name = "StatusBadge"
		status_badge.anchor_left = 1.0
		status_badge.anchor_right = 1.0
		status_badge.anchor_top = 0.0
		status_badge.anchor_bottom = 0.0
		status_badge.offset_left = -78.0
		status_badge.offset_top = 10.0
		status_badge.offset_right = -10.0
		status_badge.offset_bottom = 34.0
		status_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_badge.visible = false
		var badge_sb_sel := StyleBoxFlat.new()
		badge_sb_sel.bg_color = Color(swatch.r * 0.85, swatch.g * 0.85, swatch.b * 0.85, 0.94)
		badge_sb_sel.border_color = Color(1.0, 1.0, 1.0, 0.78)
		badge_sb_sel.set_border_width_all(1)
		badge_sb_sel.set_corner_radius_all(99)
		badge_sb_sel.content_margin_left = 8
		badge_sb_sel.content_margin_right = 8
		var badge_sb_rnd := StyleBoxFlat.new()
		badge_sb_rnd.bg_color = Color(0.08, 0.36, 0.62, 0.90)
		badge_sb_rnd.border_color = Color("#5FD2FF")
		badge_sb_rnd.set_border_width_all(1)
		badge_sb_rnd.set_corner_radius_all(99)
		badge_sb_rnd.content_margin_left = 8
		badge_sb_rnd.content_margin_right = 8
		var badge_lbl := Label.new()
		badge_lbl.text = "✓ 已选"
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge_lbl.add_theme_font_size_override("font_size", 11)
		badge_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_badge.add_child(badge_lbl)
		content_root.add_child(status_badge)

		var theme_key: StringName = tid
		card.mouse_entered.connect(func() -> void: _on_card_hover(theme_key, true))
		card.mouse_exited.connect(func() -> void: _on_card_hover(theme_key, false))
		card.gui_input.connect(func(event: InputEvent) -> void: _on_card_gui_input(theme_key, event))

		_card_order.append(tid)
		_card_entries[tid] = {
			"id": tid,
			"card": card,
			"thumb": thumb,
			"status_badge": status_badge,
			"badge_lbl": badge_lbl,
			"badge_sb_sel": badge_sb_sel,
			"badge_sb_rnd": badge_sb_rnd,
			"sb_normal": sb_normal,
			"sb_hover": sb_hover,
			"sb_selected": sb_selected,
			"sb_random_dim": sb_random_dim,
			"sb_random_pulse": sb_random_pulse,
			"accent": accent,
			"applied_state": &"",
			"scale_tween": null,
		}


func _make_card_border_style(border_col: Color, border_w: int, shadow_sz: int, shadow_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.13, 0.95)
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 2
	sb.content_margin_right = 2
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	sb.shadow_size = shadow_sz
	sb.shadow_color = shadow_col
	return sb


func _bind_action_buttons() -> void:
	back_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back_button.mouse_entered.connect(_play_hover)
	back_button.pressed.connect(func() -> void:
		_play_click()
		back_requested.emit()
	)

	random_toggle_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	random_toggle_button.mouse_entered.connect(_play_hover)
	random_toggle_button.pressed.connect(_on_random_toggle_pressed)

	enter_battle_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	enter_battle_button.resized.connect(func() -> void: enter_battle_button.pivot_offset = enter_battle_button.size * 0.5)
	enter_battle_button.mouse_entered.connect(func() -> void:
		_play_hover()
		enter_battle_button.pivot_offset = enter_battle_button.size * 0.5
		var tw := enter_battle_button.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(enter_battle_button, "scale", Vector2(1.028, 1.028), 0.08)
	)
	enter_battle_button.mouse_exited.connect(func() -> void:
		var tw := enter_battle_button.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(enter_battle_button, "scale", Vector2.ONE, 0.08)
	)
	enter_battle_button.pressed.connect(_launch_battle)


func _on_card_hover(tid: StringName, entered: bool) -> void:
	if entered:
		if _hovered_theme_id != tid:
			var prev: StringName = _hovered_theme_id
			_hovered_theme_id = tid
			if prev != &"" and _card_entries.has(prev):
				_apply_card_visual(prev)
				_tween_card_scale(prev, 1.0)
			_apply_card_visual(tid)
			_tween_card_scale(tid, 1.03)
			_update_ambient_bg(tid)
			_play_hover()
	elif _hovered_theme_id == tid:
		_hovered_theme_id = &""
		_apply_card_visual(tid)
		_tween_card_scale(tid, 1.0)
		var fallback_id: StringName = _card_order[_random_pulse_idx] if (_random_rotation and not _card_order.is_empty()) else _selected_theme_id
		_update_ambient_bg(fallback_id)


func _on_card_gui_input(tid: StringName, event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if mb.double_click:
				select_theme_card(tid, false)
				_launch_battle()
			else:
				select_theme_card(tid, true)


func _on_random_toggle_pressed() -> void:
	_random_rotation = not _random_rotation
	_random_pulse_elapsed = 0.0
	_refresh_cards_visuals()
	_refresh_random_toggle_ui()
	_refresh_summary_and_cta()
	if _random_rotation and not _card_order.is_empty():
		_update_ambient_bg(_card_order[_random_pulse_idx])
	else:
		_update_ambient_bg(_selected_theme_id)
	_play_click()


func _launch_battle() -> void:
	if _is_launching:
		return
	_is_launching = true
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_match_start")
	start_match_requested.emit(_target_score, _map_size_preset, _ai_difficulty, get_map_theme_preset(), _player_count)


func _tween_card_scale(tid: StringName, target_s: float) -> void:
	if not _card_entries.has(tid):
		return
	var entry: Dictionary = _card_entries[tid] as Dictionary
	var card: PanelContainer = entry["card"] as PanelContainer
	if not is_instance_valid(card):
		return
	card.pivot_offset = card.size * 0.5
	var old_tw: Variant = entry["scale_tween"]
	if old_tw is Tween and (old_tw as Tween).is_valid():
		(old_tw as Tween).kill()
	var tw := card.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(card, "scale", Vector2(target_s, target_s), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	entry["scale_tween"] = tw


func _refresh_all_ui(instant_bg: bool = false) -> void:
	_refresh_setting_pills()
	_refresh_cards_visuals()
	_refresh_random_toggle_ui()
	_refresh_summary_and_cta()
	var bg_id: StringName = _card_order[_random_pulse_idx] if (_random_rotation and not _card_order.is_empty()) else _selected_theme_id
	_update_ambient_bg(bg_id, instant_bg)


func _refresh_setting_pills() -> void:
	for k: Variant in _mode_buttons.keys():
		_apply_pill_state(_mode_buttons[k] as Button, int(k) == _player_count)
	for k: Variant in _score_buttons.keys():
		_apply_pill_state(_score_buttons[k] as Button, int(k) == _target_score)
	for k: Variant in _map_size_buttons.keys():
		_apply_pill_state(_map_size_buttons[k] as Button, (k as StringName) == _map_size_preset)
	for k: Variant in _difficulty_buttons.keys():
		_apply_pill_state(_difficulty_buttons[k] as Button, (k as StringName) == _ai_difficulty)


func _apply_pill_state(btn: Button, active: bool) -> void:
	if active:
		btn.add_theme_stylebox_override("normal", _pill_style_active)
		btn.add_theme_stylebox_override("hover", _pill_style_active)
		btn.add_theme_stylebox_override("focus", _pill_style_active)
		btn.add_theme_stylebox_override("pressed", _pill_style_active)
		btn.add_theme_color_override("font_color", Color("#FFFFFF"))
	else:
		btn.add_theme_stylebox_override("normal", _pill_style_normal)
		btn.add_theme_stylebox_override("hover", _pill_style_hover)
		btn.add_theme_stylebox_override("focus", _pill_style_hover)
		btn.add_theme_stylebox_override("pressed", _pill_style_pressed)
		btn.add_theme_color_override("font_color", Color("#B6C4D8"))


func _refresh_cards_visuals() -> void:
	for tid: StringName in _card_order:
		_apply_card_visual(tid)


func _apply_card_visual(tid: StringName) -> void:
	if not _card_entries.has(tid):
		return
	var entry: Dictionary = _card_entries[tid] as Dictionary
	var is_hovered: bool = tid == _hovered_theme_id
	var desired_state: StringName = &"normal"
	if _random_rotation:
		var pulse_id: StringName = _card_order[_random_pulse_idx] if not _card_order.is_empty() else &""
		if is_hovered:
			desired_state = &"hover"
		elif tid == pulse_id:
			desired_state = &"random_pulse"
		else:
			desired_state = &"random_dim"
	else:
		if tid == _selected_theme_id:
			desired_state = &"selected"
		elif is_hovered:
			desired_state = &"hover"
		else:
			desired_state = &"normal"

	if (entry["applied_state"] as StringName) == desired_state:
		return
	entry["applied_state"] = desired_state
	_card_style_update_count += 1

	var card: PanelContainer = entry["card"] as PanelContainer
	var badge: PanelContainer = entry["status_badge"] as PanelContainer
	var badge_lbl: Label = entry["badge_lbl"] as Label

	match desired_state:
		&"selected":
			card.add_theme_stylebox_override("panel", entry["sb_selected"] as StyleBoxFlat)
			badge.visible = true
			badge.add_theme_stylebox_override("panel", entry["badge_sb_sel"] as StyleBoxFlat)
			badge_lbl.text = "✓ 已选"
		&"hover":
			card.add_theme_stylebox_override("panel", entry["sb_hover"] as StyleBoxFlat)
			badge.visible = _random_rotation
			if _random_rotation:
				badge.add_theme_stylebox_override("panel", entry["badge_sb_rnd"] as StyleBoxFlat)
				badge_lbl.text = "点击锁定"
		&"random_pulse":
			card.add_theme_stylebox_override("panel", entry["sb_random_pulse"] as StyleBoxFlat)
			badge.visible = true
			badge.add_theme_stylebox_override("panel", entry["badge_sb_rnd"] as StyleBoxFlat)
			badge_lbl.text = "↻ 轮换"
		&"random_dim":
			card.add_theme_stylebox_override("panel", entry["sb_random_dim"] as StyleBoxFlat)
			badge.visible = false
		_:
			card.add_theme_stylebox_override("panel", entry["sb_normal"] as StyleBoxFlat)
			badge.visible = false


func _refresh_random_toggle_ui() -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	if _random_rotation:
		random_toggle_button.text = "● 每回合随机轮换主题：开"
		sb.bg_color = Color(0.09, 0.34, 0.56, 0.92)
		sb.border_color = Color("#5FD2FF")
		sb.set_border_width_all(2)
		random_toggle_button.add_theme_color_override("font_color", Color("#F0F9FF"))
	else:
		random_toggle_button.text = "○ 每回合随机轮换主题：关"
		sb.bg_color = Color(0.10, 0.145, 0.22, 0.86)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.20)
		sb.set_border_width_all(1)
		random_toggle_button.add_theme_color_override("font_color", Color("#CBD5E1"))
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = sb.bg_color.lightened(0.12)
	random_toggle_button.add_theme_stylebox_override("normal", sb)
	random_toggle_button.add_theme_stylebox_override("hover", hover)
	random_toggle_button.add_theme_stylebox_override("focus", hover)
	random_toggle_button.add_theme_stylebox_override("pressed", sb)


func _refresh_summary_and_cta() -> void:
	var size_str: String = "随机尺寸"
	for spec: Dictionary in MAP_SIZE_PRESETS:
		if (spec["id"] as StringName) == _map_size_preset:
			size_str = str(spec["full"])
			break
	var diff_str: String = "精英 AI"
	for spec: Dictionary in DIFFICULTY_PRESETS:
		if (spec["id"] as StringName) == _ai_difficulty:
			diff_str = str(spec["full"])
			break
	var mode_str: String = "2P同屏+2AI" if _player_count == 2 else "1P+3AI"
	if _random_rotation:
		summary_label.text = "随机轮换 6 大主题 · %s · %d分胜 · %s · %s" % [mode_str, _target_score, size_str, diff_str]
	else:
		var def: Dictionary = MapThemeRenderer.get_theme_def(_selected_theme_id)
		var mech: String = str(THEME_MECHANIC_HINTS.get(_selected_theme_id, ""))
		var title_text: String = "%s(%s)" % [str(def.get("label", "")), mech] if not mech.is_empty() else str(def.get("label", ""))
		summary_label.text = "已选：%s · %s · %d分胜 · %s · %s" % [title_text, mode_str, _target_score, size_str, diff_str]


func _update_ambient_bg(tid: StringName, instant: bool = false) -> void:
	if not is_instance_valid(ambient_bg):
		return
	var tex: Texture2D = get_card_texture(tid)
	if tex == null or tex == _current_ambient_tex:
		return
	_current_ambient_tex = tex

	if _ambient_tween != null and _ambient_tween.is_valid():
		_ambient_tween.kill()
		_ambient_tween = null

	if instant or ambient_bg.texture == null or not is_instance_valid(ambient_bg_next) or not is_inside_tree():
		ambient_bg.texture = tex
		ambient_bg.modulate = Color(0.32, 0.38, 0.48, AMBIENT_ALPHA)
		if is_instance_valid(ambient_bg_next):
			ambient_bg_next.modulate = Color(0.32, 0.38, 0.48, 0.0)
		return

	ambient_bg_next.texture = tex
	ambient_bg_next.modulate = Color(0.32, 0.38, 0.48, 0.0)
	var fade_dur: float = maxf(0.08, ambient_fade_duration)
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(ambient_bg_next, "modulate:a", AMBIENT_ALPHA, fade_dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(ambient_bg, "modulate:a", 0.0, fade_dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(ambient_bg):
			ambient_bg.texture = tex
			ambient_bg.modulate = Color(0.32, 0.38, 0.48, AMBIENT_ALPHA)
		if is_instance_valid(ambient_bg_next):
			ambient_bg_next.modulate = Color(0.32, 0.38, 0.48, 0.0)
		_ambient_tween = null
	)
	_ambient_tween = tw


func _clear_box(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _play_hover() -> void:
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_ui_hover")


func _play_click() -> void:
	var sfx := _get_sfx()
	if sfx != null:
		sfx.call("play_ui_click")
