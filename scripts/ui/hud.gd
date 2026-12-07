class_name HUD
extends Control
## Match HUD showing top 4-faction scoreboard, ammo counter, 2.5s countdown, and round result banner.

@onready var top_bar: PanelContainer = $TopBar
@onready var left_cards: HBoxContainer = $TopBar/Margin/BarHBox/LeftCards
@onready var right_cards: HBoxContainer = $TopBar/Margin/BarHBox/RightCards
@onready var round_label: Label = $TopBar/Margin/BarHBox/CenterInfo/RoundLabel
@onready var ammo_label: Label = $TopBar/Margin/BarHBox/CenterInfo/AmmoLabel
@onready var countdown_banner: PanelContainer = $CountdownBanner
@onready var countdown_label: Label = $CountdownBanner/CountdownMargin/CountdownLabel
@onready var round_result_banner: PanelContainer = $RoundResultBanner
@onready var result_title_label: Label = $RoundResultBanner/ResultMargin/ResultVBox/ResultTitleLabel
@onready var result_subtitle_label: Label = $RoundResultBanner/ResultMargin/ResultVBox/ResultSubtitleLabel
@onready var bottom_hint_label: Label = $BottomHintLabel

var _card_nodes: Dictionary = {}
var _score_labels: Dictionary = {}


func _ready() -> void:
	_style_static_panels()
	_build_faction_cards()
	hide_countdown()
	hide_round_result()


func _style_static_panels() -> void:
	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color("#1E242E")
	top_style.border_color = Color("#3A414C")
	top_style.border_width_bottom = 2
	top_bar.add_theme_stylebox_override("panel", top_style)

	var cd_style := StyleBoxFlat.new()
	cd_style.bg_color = Color(0.11, 0.14, 0.19, 0.92)
	cd_style.border_color = GameConfig.COLOR_YELLOW
	cd_style.set_border_width_all(2)
	cd_style.set_corner_radius_all(8)
	countdown_banner.add_theme_stylebox_override("panel", cd_style)

	_apply_result_banner_style(GameConfig.COLOR_BLUE)


func _apply_result_banner_style(accent: Color) -> void:
	var res_style := StyleBoxFlat.new()
	res_style.bg_color = Color(0.11, 0.14, 0.19, 0.94)
	res_style.border_color = accent
	res_style.set_border_width_all(3)
	res_style.set_corner_radius_all(12)
	round_result_banner.add_theme_stylebox_override("panel", res_style)


func _build_faction_cards() -> void:
	_clear_container(left_cards)
	_clear_container(right_cards)
	_card_nodes.clear()
	_score_labels.clear()

	for i: int in range(GameConfig.TANK_SLOTS.size()):
		var slot: Dictionary = GameConfig.TANK_SLOTS[i]
		var card: PanelContainer = _create_score_card(slot)
		var parent_box: HBoxContainer = left_cards if i < 2 else right_cards
		parent_box.add_child(card)


func _create_score_card(slot: Dictionary) -> PanelContainer:
	var tank_id: int = int(slot["id"])
	var color: Color = slot["color"]
	var tex_path: String = str(slot["texture"])

	var card := PanelContainer.new()
	card.name = "FactionCard_%d" % tank_id
	card.custom_minimum_size = Vector2(204.0, 50.0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color("#262E3B")
	card_style.border_color = Color("#343E4F")
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", card_style)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 8)
	card.add_child(hbox)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(5.0, 0.0)
	accent.color = color
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(accent)

	var tex: Texture2D = ResourceLoader.load(tex_path) as Texture2D if ResourceLoader.exists(tex_path) else null
	if tex != null:
		var icon := TextureRect.new()
		icon.texture = tex
		icon.custom_minimum_size = Vector2(30.0, 30.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(icon)
	else:
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(22.0, 22.0)
		swatch.color = color
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(swatch)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_vbox.add_theme_constant_override("separation", 0)
	info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(info_vbox)

	var name_lbl := Label.new()
	name_lbl.text = "%s (%s)" % [str(slot["name"]), str(slot["short_name"])] if bool(slot["is_player"]) else str(slot["name"])
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", Color("#F3F6FA"))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(name_lbl)

	var role_lbl := Label.new()
	role_lbl.text = str(slot["role_label"])
	role_lbl.add_theme_font_size_override("font_size", 11)
	role_lbl.add_theme_color_override("font_color", color.lightened(0.25))
	role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(role_lbl)

	var score_lbl := Label.new()
	score_lbl.text = "0"
	score_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	score_lbl.add_theme_font_size_override("font_size", 22)
	score_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	score_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(score_lbl)

	_card_nodes[tank_id] = card
	_score_labels[tank_id] = score_lbl
	return card


func _clear_container(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func set_visible_for_match(show_hud: bool) -> void:
	visible = show_hud


func update_scores(scores: Dictionary, _target_score: int) -> void:
	for key: Variant in _score_labels.keys():
		var tid: int = int(key)
		var lbl: Label = _score_labels[tid] as Label
		if is_instance_valid(lbl):
			lbl.text = str(int(scores.get(tid, 0)))


func set_round_number(round_num: int, target_score: int) -> void:
	round_label.text = "第 %d 回合  ·  先得 %d 分胜" % [round_num, target_score]


func set_tank_alive(tank_id: int, alive: bool) -> void:
	if _card_nodes.has(tank_id):
		var card: PanelContainer = _card_nodes[tank_id] as PanelContainer
		if is_instance_valid(card):
			card.modulate.a = 1.0 if alive else 0.42


func reset_all_alive() -> void:
	for key: Variant in _card_nodes.keys():
		var card: PanelContainer = _card_nodes[key] as PanelContainer
		if is_instance_valid(card):
			card.modulate.a = 1.0


func update_player_ammo(remaining: int, maximum: int) -> void:
	ammo_label.text = "弹匣: %d / %d" % [maxi(0, remaining), maxi(0, maximum)]


func show_countdown(seconds_left: float) -> void:
	countdown_label.text = "决胜倒计时 %.1fs — 小心流弹！" % maxf(0.0, seconds_left)
	countdown_banner.visible = true


func hide_countdown() -> void:
	countdown_banner.visible = false


func show_round_result(winner_name: String, winner_color: Color, is_draw: bool) -> void:
	if is_draw:
		_apply_result_banner_style(GameConfig.COLOR_YELLOW)
		result_title_label.text = "平局！同归于尽（无人得分）"
		result_title_label.add_theme_color_override("font_color", GameConfig.COLOR_YELLOW.lightened(0.2))
	else:
		_apply_result_banner_style(winner_color)
		result_title_label.text = "%s 获胜！+1 分" % winner_name
		result_title_label.add_theme_color_override("font_color", winner_color.lightened(0.25))
	result_subtitle_label.text = "即将进入下一回合..."
	round_result_banner.visible = true


func hide_round_result() -> void:
	round_result_banner.visible = false
