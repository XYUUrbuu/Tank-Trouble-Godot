class_name MenuOverlay
extends Control
## Manages Title, Pause, and Match Victory overlay panels with smooth tweens and UI audio.

signal start_match_requested(target_score: int)
signal resume_requested()
signal skip_round_requested()
signal restart_match_requested()
signal return_to_title_requested()

var _target_score: int = 5

@onready var backdrop: ColorRect = $Backdrop
@onready var title_panel: PanelContainer = $Center/TitlePanel
@onready var factions_row: HBoxContainer = $Center/TitlePanel/Margin/VBox/FactionsRow
@onready var minus_score_btn: Button = $Center/TitlePanel/Margin/VBox/ScoreRow/MinusButton
@onready var target_score_label: Label = $Center/TitlePanel/Margin/VBox/ScoreRow/TargetScoreLabel
@onready var plus_score_btn: Button = $Center/TitlePanel/Margin/VBox/ScoreRow/PlusButton
@onready var start_button: Button = $Center/TitlePanel/Margin/VBox/StartButton

@onready var pause_panel: PanelContainer = $Center/PausePanel
@onready var resume_button: Button = $Center/PausePanel/Margin/VBox/ResumeButton
@onready var mute_button: Button = $Center/PausePanel/Margin/VBox/MuteButton
@onready var skip_round_button: Button = $Center/PausePanel/Margin/VBox/SkipRoundButton
@onready var restart_match_button: Button = $Center/PausePanel/Margin/VBox/RestartMatchButton
@onready var pause_title_button: Button = $Center/PausePanel/Margin/VBox/ReturnTitleButton

@onready var victory_panel: PanelContainer = $Center/VictoryPanel
@onready var victory_title_label: Label = $Center/VictoryPanel/Margin/VBox/VictoryTitleLabel
@onready var standings_box: VBoxContainer = $Center/VictoryPanel/Margin/VBox/StandingsBox
@onready var play_again_button: Button = $Center/VictoryPanel/Margin/VBox/ButtonsRow/PlayAgainButton
@onready var victory_title_button: Button = $Center/VictoryPanel/Margin/VBox/ButtonsRow/VictoryTitleButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_styles()
	_populate_faction_previews()
	_connect_buttons()
	_refresh_target_score_label()
	_refresh_mute_button()


func _apply_styles() -> void:
	for panel: PanelContainer in [title_panel, pause_panel, victory_panel]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#1C222D")
		style.border_color = Color("#3A4558")
		style.set_border_width_all(2)
		style.set_corner_radius_all(14)
		style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		style.shadow_size = 14
		panel.add_theme_stylebox_override("panel", style)

	_style_button(start_button, GameConfig.COLOR_BLUE)
	_style_button(resume_button, GameConfig.COLOR_BLUE)
	_style_button(play_again_button, GameConfig.COLOR_GREEN)
	for secondary: Button in [minus_score_btn, plus_score_btn, mute_button, skip_round_button, restart_match_button, pause_title_button, victory_title_button]:
		_style_button(secondary, Color("#2E3746"))


func _style_button(btn: Button, base_color: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = base_color
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = base_color.lightened(0.14)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = base_color.darkened(0.16)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", Color("#F8FAFC"))


func _populate_faction_previews() -> void:
	for child: Node in factions_row.get_children():
		factions_row.remove_child(child)
		child.queue_free()

	for slot: Dictionary in GameConfig.TANK_SLOTS:
		var badge := PanelContainer.new()
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := StyleBoxFlat.new()
		st.bg_color = Color("#242C3A")
		st.border_color = slot["color"]
		st.border_width_top = 3
		st.set_corner_radius_all(8)
		badge.add_theme_stylebox_override("panel", st)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_top", 8)
		margin.add_theme_constant_override("margin_bottom", 8)
		badge.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 4)
		margin.add_child(vbox)

		var tex_path: String = str(slot["texture"])
		var tex: Texture2D = ResourceLoader.load(tex_path) as Texture2D if ResourceLoader.exists(tex_path) else null
		if tex != null:
			var icon := TextureRect.new()
			icon.texture = tex
			icon.custom_minimum_size = Vector2(36.0, 36.0)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			vbox.add_child(icon)

		var name_lbl := Label.new()
		name_lbl.text = str(slot["name"])
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", Color("#F3F6FA"))
		vbox.add_child(name_lbl)

		var role_lbl := Label.new()
		role_lbl.text = str(slot["role_label"])
		role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		role_lbl.add_theme_font_size_override("font_size", 11)
		role_lbl.add_theme_color_override("font_color", (slot["color"] as Color).lightened(0.25))
		vbox.add_child(role_lbl)

		factions_row.add_child(badge)


func _connect_buttons() -> void:
	for btn: Button in [
		minus_score_btn, plus_score_btn, start_button,
		resume_button, mute_button, skip_round_button, restart_match_button, pause_title_button,
		play_again_button, victory_title_button,
	]:
		btn.mouse_entered.connect(func() -> void: _play_ui_sfx(&"play_ui_hover"))
		btn.pressed.connect(func() -> void: _play_ui_sfx(&"play_ui_click"))

	minus_score_btn.pressed.connect(func() -> void:
		_target_score = clampi(_target_score - 1, 1, 15)
		_refresh_target_score_label()
	)
	plus_score_btn.pressed.connect(func() -> void:
		_target_score = clampi(_target_score + 1, 1, 15)
		_refresh_target_score_label()
	)
	start_button.pressed.connect(func() -> void: start_match_requested.emit(_target_score))
	resume_button.pressed.connect(func() -> void: resume_requested.emit())
	mute_button.pressed.connect(func() -> void:
		var sfx: Node = _get_sfx()
		if sfx != null:
			sfx.call("toggle_mute")
		_refresh_mute_button()
	)
	skip_round_button.pressed.connect(func() -> void: skip_round_requested.emit())
	restart_match_button.pressed.connect(func() -> void: restart_match_requested.emit())
	pause_title_button.pressed.connect(func() -> void: return_to_title_requested.emit())
	play_again_button.pressed.connect(func() -> void: restart_match_requested.emit())
	victory_title_button.pressed.connect(func() -> void: return_to_title_requested.emit())


func _get_sfx() -> Node:
	return get_node_or_null("/root/SfxManager")


func _play_ui_sfx(method_name: StringName) -> void:
	var sfx: Node = _get_sfx()
	if sfx != null and sfx.has_method(method_name):
		sfx.call(method_name)


func _refresh_target_score_label() -> void:
	target_score_label.text = "目标胜场: %d 分" % _target_score


func _refresh_mute_button() -> void:
	var sfx: Node = _get_sfx()
	var muted: bool = bool(sfx.get("is_muted")) if sfx != null else false
	mute_button.text = "音效: 关" if muted else "音效: 开"


func _animate_panel_in(panel: PanelContainer) -> void:
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.90, 0.90)
	panel.modulate.a = 0.0
	var tw: Tween = panel.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.16)


func show_title(current_target_score: int) -> void:
	_target_score = clampi(current_target_score, 1, 15)
	_refresh_target_score_label()
	visible = true
	backdrop.visible = true
	backdrop.color = Color(0.06, 0.08, 0.12, 0.46)
	title_panel.visible = true
	pause_panel.visible = false
	victory_panel.visible = false
	_animate_panel_in(title_panel)
	start_button.grab_focus()


func show_pause() -> void:
	_refresh_mute_button()
	visible = true
	backdrop.visible = true
	backdrop.color = Color(0.06, 0.08, 0.12, 0.62)
	title_panel.visible = false
	pause_panel.visible = true
	victory_panel.visible = false
	_animate_panel_in(pause_panel)
	resume_button.grab_focus()


func show_victory(winner_name: String, winner_color: Color, scores: Dictionary, target_score: int) -> void:
	visible = true
	backdrop.visible = true
	backdrop.color = Color(0.06, 0.08, 0.12, 0.62)
	title_panel.visible = false
	pause_panel.visible = false
	victory_panel.visible = true

	victory_title_label.text = "%s 赢得整场比赛！（率先达到 %d 分）" % [winner_name, target_score]
	victory_title_label.add_theme_color_override("font_color", winner_color.lightened(0.22))
	_populate_standings(scores)
	_animate_panel_in(victory_panel)
	play_again_button.grab_focus()


func hide_all() -> void:
	visible = false
	title_panel.visible = false
	pause_panel.visible = false
	victory_panel.visible = false


func _populate_standings(scores: Dictionary) -> void:
	for child: Node in standings_box.get_children():
		standings_box.remove_child(child)
		child.queue_free()

	var ranked: Array[Dictionary] = []
	for slot: Dictionary in GameConfig.TANK_SLOTS:
		var tid: int = int(slot["id"])
		ranked.append({
			"slot": slot,
			"score": int(scores.get(tid, 0)),
			"id": tid,
		})

	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a["score"])
		var sb: int = int(b["score"])
		if sa != sb:
			return sa > sb
		return int(a["id"]) < int(b["id"])
	)

	for rank_idx: int in range(ranked.size()):
		var entry: Dictionary = ranked[rank_idx]
		var slot: Dictionary = entry["slot"]
		var score_val: int = int(entry["score"])
		var row_panel := PanelContainer.new()
		var row_style := StyleBoxFlat.new()
		row_style.bg_color = Color("#273142") if rank_idx == 0 else Color("#222936")
		row_style.border_color = slot["color"] if rank_idx == 0 else Color("#323B4B")
		row_style.set_border_width_all(2 if rank_idx == 0 else 1)
		row_style.set_corner_radius_all(8)
		row_panel.add_theme_stylebox_override("panel", row_style)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 12)
		margin.add_theme_constant_override("margin_right", 12)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		row_panel.add_child(margin)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		margin.add_child(hbox)

		var rank_lbl := Label.new()
		rank_lbl.text = "#%d" % (rank_idx + 1)
		rank_lbl.custom_minimum_size = Vector2(28.0, 0.0)
		rank_lbl.add_theme_font_size_override("font_size", 15)
		rank_lbl.add_theme_color_override("font_color", slot["color"] if rank_idx == 0 else Color("#9BA6B8"))
		hbox.add_child(rank_lbl)

		var tex_path: String = str(slot["texture"])
		var tex: Texture2D = ResourceLoader.load(tex_path) as Texture2D if ResourceLoader.exists(tex_path) else null
		if tex != null:
			var icon := TextureRect.new()
			icon.texture = tex
			icon.custom_minimum_size = Vector2(26.0, 26.0)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hbox.add_child(icon)

		var name_lbl := Label.new()
		name_lbl.text = "%s (%s)" % [str(slot["name"]), str(slot["role_label"])]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.add_theme_color_override("font_color", Color("#F3F6FA"))
		hbox.add_child(name_lbl)

		var score_lbl := Label.new()
		score_lbl.text = "%d 分%s" % [score_val, " · 胜者" if rank_idx == 0 else ""]
		score_lbl.add_theme_font_size_override("font_size", 15)
		score_lbl.add_theme_color_override("font_color", (slot["color"] as Color).lightened(0.25) if rank_idx == 0 else Color("#D0D7E2"))
		hbox.add_child(score_lbl)

		standings_box.add_child(row_panel)
