class_name HUD
extends Control
## Match HUD showing top 4-faction scoreboard, ammo icons, OUT badges, 2.5s countdown, and animated banners.

const CARD_DEFAULT_BORDER: Color = Color(1.0, 1.0, 1.0, 0.18)

@onready var top_bar: PanelContainer = $TopBar
@onready var left_cards: HBoxContainer = $TopBar/Margin/BarHBox/LeftCards
@onready var center_card: PanelContainer = $TopBar/Margin/BarHBox/CenterCard
@onready var right_cards: HBoxContainer = $TopBar/Margin/BarHBox/RightCards
@onready var round_label: Label = $TopBar/Margin/BarHBox/CenterCard/CenterInfo/RoundLabel
@onready var ammo_icons: HBoxContainer = $TopBar/Margin/BarHBox/CenterCard/CenterInfo/AmmoIcons
@onready var ammo_label: Label = $TopBar/Margin/BarHBox/CenterCard/CenterInfo/AmmoLabel
@onready var equip_label: Label = $TopBar/Margin/BarHBox/CenterCard/CenterInfo/EquipLabel
@onready var countdown_banner: PanelContainer = $CountdownBanner
@onready var countdown_label: Label = $CountdownBanner/CountdownMargin/CountdownLabel
@onready var kill_feed_container: VBoxContainer = $KillFeedContainer
@onready var sudden_death_banner: PanelContainer = $SuddenDeathBanner
@onready var sudden_death_title: Label = $SuddenDeathBanner/SuddenDeathMargin/SuddenDeathVBox/SuddenDeathTitle
@onready var wind_badge: PanelContainer = $WindBadge
@onready var wind_label: Label = $WindBadge/WindMargin/WindLabel
@onready var mechanic_toast: PanelContainer = $MechanicToast
@onready var mechanic_label: Label = $MechanicToast/MechanicMargin/MechanicLabel
@onready var round_result_banner: PanelContainer = $RoundResultBanner
@onready var result_title_label: Label = $RoundResultBanner/ResultMargin/ResultVBox/ResultTitleLabel
@onready var result_subtitle_label: Label = $RoundResultBanner/ResultMargin/ResultVBox/ResultSubtitleLabel
@onready var spectator_banner: PanelContainer = $SpectatorBanner
@onready var spectator_label: Label = $SpectatorBanner/SpectatorMargin/SpectatorLabel
@onready var bottom_hint_label: Label = $BottomHintLabel

var _card_nodes: Dictionary = {}
var _card_styles: Dictionary = {}
var _name_labels: Dictionary = {}
var _role_labels: Dictionary = {}
var _score_labels: Dictionary = {}
var _out_badges: Dictionary = {}
var _last_scores: Dictionary = {0: 0, 1: 0, 2: 0, 3: 0}
var _ammo_icon_nodes: Array[Control] = []
var _last_ammo_remaining: int = 5
var _center_style: StyleBoxFlat = null
var _spectator_style: StyleBoxFlat = null
var _last_spectator_ff: int = -1
var _shielded_tanks: Dictionary = {}
var _player_count: int = 1
var _base_round_text: String = ""
var _sudden_death_active: bool = false
var _sudden_death_tween: Tween = null
var _mechanic_toast_tween: Tween = null
var _last_announcement_text: String = ""
var _announcement_history: Array[String] = []


func _ready() -> void:
	_style_static_panels()
	_build_faction_cards()
	_build_ammo_icons(GameConfig.TANK_MAX_BULLETS)
	hide_countdown()
	hide_round_result()
	hide_spectator_hint()
	reset_round_banners()
	set_player_mode(1)


func _style_static_panels() -> void:
	# Transparent outer container so scenic theme borders flow between floating glass cards
	top_bar.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	_center_style = StyleBoxFlat.new()
	_center_style.bg_color = Color(0.055, 0.085, 0.145, 0.78)
	_center_style.border_color = CARD_DEFAULT_BORDER
	_center_style.set_border_width_all(1)
	_center_style.set_corner_radius_all(10)
	_center_style.content_margin_left = 14
	_center_style.content_margin_right = 14
	_center_style.content_margin_top = 3
	_center_style.content_margin_bottom = 3
	_center_style.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
	_center_style.shadow_size = 10
	center_card.add_theme_stylebox_override("panel", _center_style)

	var cd_style := StyleBoxFlat.new()
	cd_style.bg_color = Color(0.11, 0.14, 0.19, 0.92)
	cd_style.border_color = GameConfig.COLOR_YELLOW
	cd_style.set_border_width_all(2)
	cd_style.set_corner_radius_all(8)
	countdown_banner.add_theme_stylebox_override("panel", cd_style)

	var sd_style := StyleBoxFlat.new()
	sd_style.bg_color = Color(0.24, 0.04, 0.06, 0.93)
	sd_style.border_color = Color("#FF4D4F")
	sd_style.set_border_width_all(2)
	sd_style.set_corner_radius_all(12)
	sd_style.shadow_color = Color(1.0, 0.22, 0.24, 0.45)
	sd_style.shadow_size = 14
	sudden_death_banner.add_theme_stylebox_override("panel", sd_style)

	var wind_style := StyleBoxFlat.new()
	wind_style.bg_color = Color(0.07, 0.16, 0.26, 0.84)
	wind_style.border_color = Color(0.62, 0.88, 1.0, 0.62)
	wind_style.set_border_width_all(1)
	wind_style.set_corner_radius_all(99)
	wind_badge.add_theme_stylebox_override("panel", wind_style)

	var toast_style := StyleBoxFlat.new()
	toast_style.bg_color = Color(0.055, 0.088, 0.145, 0.84)
	toast_style.border_color = Color(1.0, 1.0, 1.0, 0.20)
	toast_style.set_border_width_all(1)
	toast_style.set_corner_radius_all(99)
	mechanic_toast.add_theme_stylebox_override("panel", toast_style)

	_spectator_style = StyleBoxFlat.new()
	_spectator_style.bg_color = Color(0.08, 0.11, 0.16, 0.90)
	_spectator_style.border_color = Color("#38BDF8")
	_spectator_style.set_border_width_all(2)
	_spectator_style.set_corner_radius_all(8)
	spectator_banner.add_theme_stylebox_override("panel", _spectator_style)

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
	_card_styles.clear()
	_name_labels.clear()
	_role_labels.clear()
	_score_labels.clear()
	_out_badges.clear()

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
	card.custom_minimum_size = Vector2(204.0, 44.0)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.055, 0.085, 0.145, 0.78)
	card_style.border_color = CARD_DEFAULT_BORDER
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(10)
	card_style.content_margin_left = 8
	card_style.content_margin_right = 8
	card_style.content_margin_top = 3
	card_style.content_margin_bottom = 3
	card_style.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
	card_style.shadow_size = 10
	card.add_theme_stylebox_override("panel", card_style)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 7)
	card.add_child(hbox)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(4.0, 26.0)
	accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent.color = color
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(accent)

	var tex: Texture2D = ResourceLoader.load(tex_path) as Texture2D if ResourceLoader.exists(tex_path) else null
	if tex != null:
		var icon := TextureRect.new()
		icon.texture = tex
		icon.custom_minimum_size = Vector2(28.0, 28.0)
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

	var out_badge := PanelContainer.new()
	out_badge.name = "OutBadge"
	out_badge.visible = false
	out_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color("#E5484D")
	badge_style.set_corner_radius_all(4)
	badge_style.content_margin_left = 5
	badge_style.content_margin_right = 5
	badge_style.content_margin_top = 1
	badge_style.content_margin_bottom = 1
	out_badge.add_theme_stylebox_override("panel", badge_style)
	var out_lbl := Label.new()
	out_lbl.text = "OUT"
	out_lbl.add_theme_font_size_override("font_size", 10)
	out_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	out_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out_badge.add_child(out_lbl)
	hbox.add_child(out_badge)

	var score_lbl := Label.new()
	score_lbl.text = "0"
	score_lbl.custom_minimum_size = Vector2(32.0, 0.0)
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	score_lbl.add_theme_font_size_override("font_size", 20)
	score_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	score_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(score_lbl)

	_card_nodes[tank_id] = card
	_card_styles[tank_id] = card_style
	_name_labels[tank_id] = name_lbl
	_role_labels[tank_id] = role_lbl
	_score_labels[tank_id] = score_lbl
	_out_badges[tank_id] = out_badge
	return card


func _build_ammo_icons(count: int) -> void:
	_clear_container(ammo_icons)
	_ammo_icon_nodes.clear()

	var tex: Texture2D = ResourceLoader.load(GameConfig.TEXTURE_BULLET) as Texture2D if ResourceLoader.exists(GameConfig.TEXTURE_BULLET) else null
	for _i: int in range(count):
		var icon_ctrl: Control
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.custom_minimum_size = Vector2(16.0, 16.0)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_ctrl = tr
		else:
			var cr := ColorRect.new()
			cr.custom_minimum_size = Vector2(12.0, 12.0)
			cr.color = Color("#9CC8FF")
			icon_ctrl = cr
		icon_ctrl.pivot_offset = Vector2(8.0, 8.0)
		icon_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ammo_icons.add_child(icon_ctrl)
		_ammo_icon_nodes.append(icon_ctrl)


func _clear_container(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func set_visible_for_match(show_hud: bool) -> void:
	visible = show_hud


## Switches Slot 0 / Slot 1 labels and bottom key hints between 1P+3AI and local 2P+2AI modes.
func set_player_mode(player_count: int) -> void:
	_player_count = clampi(player_count, 1, 2)
	var p1_name: Label = _name_labels.get(0, null) as Label
	var p1_role: Label = _role_labels.get(0, null) as Label
	var p2_name: Label = _name_labels.get(1, null) as Label
	var p2_role: Label = _role_labels.get(1, null) as Label
	var slot0: Dictionary = GameConfig.TANK_SLOTS[0]
	var slot1: Dictionary = GameConfig.TANK_SLOTS[1]
	var col0: Color = (slot0["color"] as Color).lightened(0.25)
	var col1: Color = (slot1["color"] as Color).lightened(0.25)

	if _player_count == 2:
		if is_instance_valid(p1_name):
			p1_name.text = "玩家 1 (P1)"
		if is_instance_valid(p1_role):
			p1_role.text = "WASD + Space"
			p1_role.add_theme_color_override("font_color", col0)
		if is_instance_valid(p2_name):
			p2_name.text = "玩家 2 (P2)"
		if is_instance_valid(p2_role):
			p2_role.text = "方向键 + Enter"
			p2_role.add_theme_color_override("font_color", col1)
		if is_instance_valid(bottom_hint_label):
			bottom_hint_label.text = "P1: WASD 移动 + Space 开火  |  P2: 方向键 移动 + Enter / 右Ctrl 开火  ·  Esc: 暂停  ·  R: 换图"
	else:
		if is_instance_valid(p1_name):
			p1_name.text = "%s (%s)" % [str(slot0["name"]), str(slot0["short_name"])]
		if is_instance_valid(p1_role):
			p1_role.text = str(slot0["role_label"])
			p1_role.add_theme_color_override("font_color", col0)
		if is_instance_valid(p2_name):
			p2_name.text = str(slot1["name"])
		if is_instance_valid(p2_role):
			p2_role.text = str(slot1["role_label"])
			p2_role.add_theme_color_override("font_color", col1)
		if is_instance_valid(bottom_hint_label):
			bottom_hint_label.text = "WASD / 方向键: 移动转向  ·  Space / J / Enter: 开火  ·  Esc / P: 暂停  ·  R: 换图"


func get_card_name_text(tank_id: int) -> String:
	var lbl: Label = _name_labels.get(tank_id, null) as Label
	return lbl.text if is_instance_valid(lbl) else ""


func update_scores(scores: Dictionary, _target_score: int) -> void:
	var all_zero: bool = true
	for k: Variant in scores.keys():
		if int(scores[k]) != 0:
			all_zero = false
			break

	for key: Variant in _score_labels.keys():
		var tid: int = int(key)
		var new_val: int = int(scores.get(tid, 0))
		var prev_val: int = int(_last_scores.get(tid, 0))
		var lbl: Label = _score_labels[tid] as Label
		if is_instance_valid(lbl):
			lbl.text = str(new_val)
			if not all_zero and new_val > prev_val:
				_animate_score_gain(tid, lbl)
		_last_scores[tid] = new_val


func _animate_score_gain(tank_id: int, lbl: Label) -> void:
	lbl.pivot_offset = lbl.size * 0.5
	lbl.scale = Vector2(1.48, 1.48)
	var tw: Tween = lbl.create_tween()
	tw.tween_property(lbl, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if _card_styles.has(tank_id):
		var st: StyleBoxFlat = _card_styles[tank_id] as StyleBoxFlat
		if st != null:
			st.border_color = Color("#FFD166")
			st.set_border_width_all(2)
			var card: PanelContainer = _card_nodes[tank_id] as PanelContainer
			if is_instance_valid(card):
				var btw: Tween = card.create_tween()
				btw.tween_interval(0.45)
				btw.tween_callback(func() -> void:
					var shielded: bool = bool(_shielded_tanks.get(tank_id, false))
					st.border_color = Color("#38BDF8") if shielded else CARD_DEFAULT_BORDER
					st.set_border_width_all(2 if shielded else 1)
				)


func set_round_number(round_num: int, target_score: int, theme_label: String = "") -> void:
	if theme_label.is_empty():
		_base_round_text = "第 %d 回合  ·  先得 %d 分胜" % [round_num, target_score]
	else:
		_base_round_text = "第 %d 回合 · %s · %d分胜" % [round_num, theme_label, target_score]
	_refresh_round_label_text()


func _refresh_round_label_text() -> void:
	if not is_instance_valid(round_label):
		return
	if _sudden_death_active:
		round_label.text = "🔥 狂暴  ·  %s" % _base_round_text
		round_label.add_theme_color_override("font_color", Color("#FF7A7C"))
	else:
		round_label.text = _base_round_text
		round_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))


func set_tank_alive(tank_id: int, alive: bool) -> void:
	if _card_nodes.has(tank_id):
		var card: PanelContainer = _card_nodes[tank_id] as PanelContainer
		if is_instance_valid(card):
			card.modulate.a = 1.0 if alive else 0.45
	if _out_badges.has(tank_id):
		var badge: Control = _out_badges[tank_id] as Control
		if is_instance_valid(badge):
			badge.visible = not alive


func reset_all_alive() -> void:
	_shielded_tanks.clear()
	for key: Variant in _card_nodes.keys():
		var card: PanelContainer = _card_nodes[key] as PanelContainer
		if is_instance_valid(card):
			card.modulate.a = 1.0
	for key: Variant in _card_styles.keys():
		var st: StyleBoxFlat = _card_styles[key] as StyleBoxFlat
		if st != null:
			st.border_color = CARD_DEFAULT_BORDER
			st.set_border_width_all(1)
	for key: Variant in _out_badges.keys():
		var badge: Control = _out_badges[key] as Control
		if is_instance_valid(badge):
			badge.visible = false
	update_player_equipment(&"", false)
	update_slot_equipment(1, &"", false)


func set_tank_shield(tank_id: int, active: bool) -> void:
	_shielded_tanks[tank_id] = active
	if _card_styles.has(tank_id):
		var st: StyleBoxFlat = _card_styles[tank_id] as StyleBoxFlat
		if st != null:
			st.border_color = Color("#38BDF8") if active else CARD_DEFAULT_BORDER
			st.set_border_width_all(2 if active else 1)


func update_player_equipment(weapon_type: StringName, has_shield: bool) -> void:
	if not is_instance_valid(equip_label):
		return
	var fmt: Dictionary = _format_equipment_text(weapon_type, has_shield)
	var text_str: String = str(fmt["text"])
	if text_str.is_empty():
		equip_label.visible = false
	else:
		equip_label.visible = true
		equip_label.text = ("P1: " + text_str) if _player_count == 2 else text_str
		equip_label.add_theme_color_override("font_color", fmt["color"] as Color)


## Updates P2's compact role/equipment line in 2P mode so both players see ready pickups clearly.
func update_slot_equipment(tank_id: int, weapon_type: StringName, has_shield: bool) -> void:
	if tank_id != 1 or _player_count != 2:
		return
	var role_lbl: Label = _role_labels.get(1, null) as Label
	if not is_instance_valid(role_lbl):
		return
	var fmt: Dictionary = _format_equipment_text(weapon_type, has_shield)
	var text_str: String = str(fmt["text"])
	if text_str.is_empty():
		var col1: Color = (GameConfig.TANK_SLOTS[1]["color"] as Color).lightened(0.25)
		role_lbl.text = "方向键 + Enter"
		role_lbl.add_theme_color_override("font_color", col1)
	else:
		role_lbl.text = text_str
		role_lbl.add_theme_color_override("font_color", fmt["color"] as Color)


func _format_equipment_text(weapon_type: StringName, has_shield: bool) -> Dictionary:
	var parts: Array[String] = []
	var col: Color = Color("#38BDF8")
	if weapon_type == &"laser":
		parts.append("激光束 [就绪]")
		col = Color("#FF4D79")
	elif weapon_type == &"frag":
		parts.append("破片弹 [就绪]")
		col = Color("#FFB74D")
	elif weapon_type == &"missile":
		parts.append("追踪导弹 [就绪]")
		col = Color("#FF6B6B")
	if has_shield:
		parts.append("护盾")
		if weapon_type == &"":
			col = Color("#5CE1FF")
	return {"text": " · ".join(parts), "color": col}


func update_player_ammo(remaining: int, maximum: int) -> void:
	var clamped_max: int = maxi(1, maximum)
	var clamped_rem: int = clampi(remaining, 0, clamped_max)
	ammo_label.text = "弹匣: %d / %d" % [clamped_rem, clamped_max]

	if _ammo_icon_nodes.size() != clamped_max:
		_build_ammo_icons(clamped_max)

	for i: int in range(_ammo_icon_nodes.size()):
		var icon: Control = _ammo_icon_nodes[i]
		if not is_instance_valid(icon):
			continue
		var filled: bool = i < clamped_rem
		icon.modulate = Color(1.0, 1.0, 1.0, 1.0) if filled else Color(0.35, 0.40, 0.48, 0.35)
		if filled and clamped_rem > _last_ammo_remaining and i == clamped_rem - 1:
			icon.scale = Vector2(1.38, 1.38)
			var tw: Tween = icon.create_tween()
			tw.tween_property(icon, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_last_ammo_remaining = clamped_rem


func get_ammo_icon_count() -> int:
	return _ammo_icon_nodes.size()


func is_out_badge_visible(tank_id: int) -> bool:
	if _out_badges.has(tank_id):
		var badge: Control = _out_badges[tank_id] as Control
		if is_instance_valid(badge):
			return badge.visible
	return false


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
	round_result_banner.pivot_offset = round_result_banner.size * 0.5
	round_result_banner.scale = Vector2(0.86, 0.86)
	round_result_banner.modulate.a = 0.0
	var tw: Tween = round_result_banner.create_tween()
	tw.set_parallel(true)
	tw.tween_property(round_result_banner, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(round_result_banner, "modulate:a", 1.0, 0.16)


func hide_round_result() -> void:
	round_result_banner.visible = false


func show_spectator_hint(fast_forward: bool, speed_scale: float = 2.5) -> void:
	if is_instance_valid(mechanic_toast) and mechanic_toast.visible:
		mechanic_toast.visible = false
	spectator_banner.visible = true
	var state_key: int = 1 if fast_forward else 0
	if state_key == _last_spectator_ff:
		return
	_last_spectator_ff = state_key
	if fast_forward:
		if _spectator_style != null:
			_spectator_style.border_color = Color("#F5A623")
		spectator_label.text = ">> %.1fx 倍速观战中（松开恢复）  |  按 R 跳过本回合" % speed_scale
		spectator_label.add_theme_color_override("font_color", Color("#FFD166"))
	else:
		if _spectator_style != null:
			_spectator_style.border_color = Color("#38BDF8")
		spectator_label.text = "观战中 · 按住 Space / Shift 开启 %.1fx 倍速  |  按 R 跳过本回合" % speed_scale
		spectator_label.add_theme_color_override("font_color", Color("#BAE6FD"))


func hide_spectator_hint() -> void:
	spectator_banner.visible = false
	_last_spectator_ff = -1


## Clears transient round banners (Sudden Death, wind badge, mechanic toast, kill announcements).
func reset_round_banners() -> void:
	_sudden_death_active = false
	if _sudden_death_tween != null and _sudden_death_tween.is_valid():
		_sudden_death_tween.kill()
	_sudden_death_tween = null
	if is_instance_valid(sudden_death_banner):
		sudden_death_banner.visible = false
		sudden_death_banner.modulate.a = 1.0
		sudden_death_banner.scale = Vector2.ONE
	if _center_style != null:
		_center_style.border_color = CARD_DEFAULT_BORDER
		_center_style.set_border_width_all(1)
	_refresh_round_label_text()

	if is_instance_valid(wind_badge):
		wind_badge.visible = false
	if _mechanic_toast_tween != null and _mechanic_toast_tween.is_valid():
		_mechanic_toast_tween.kill()
	_mechanic_toast_tween = null
	if is_instance_valid(mechanic_toast):
		mechanic_toast.visible = false
		mechanic_toast.modulate.a = 1.0
	if is_instance_valid(kill_feed_container):
		_clear_container(kill_feed_container)
	_last_announcement_text = ""
	_announcement_history.clear()


## Flashes the crimson Sudden Death warning banner and highlights the top round pill.
func show_sudden_death_banner(duration: float = 2.4) -> void:
	_sudden_death_active = true
	if _center_style != null:
		_center_style.border_color = Color("#FF4D4F")
		_center_style.set_border_width_all(2)
	_refresh_round_label_text()

	if not is_instance_valid(sudden_death_banner):
		return
	if _sudden_death_tween != null and _sudden_death_tween.is_valid():
		_sudden_death_tween.kill()
	sudden_death_banner.visible = true
	sudden_death_banner.pivot_offset = sudden_death_banner.size * 0.5
	sudden_death_banner.scale = Vector2(0.76, 0.76)
	sudden_death_banner.modulate.a = 0.0
	var hold_t: float = maxf(0.4, duration - 0.62)
	var tw: Tween = sudden_death_banner.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sudden_death_banner, "scale", Vector2(1.04, 1.04), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(sudden_death_banner, "modulate:a", 1.0, 0.16)
	tw.chain().tween_property(sudden_death_banner, "scale", Vector2.ONE, 0.12)
	tw.chain().tween_interval(hold_t)
	tw.chain().tween_property(sudden_death_banner, "modulate:a", 0.0, 0.40)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(sudden_death_banner):
			sudden_death_banner.visible = false
	)
	_sudden_death_tween = tw


func is_sudden_death_active() -> bool:
	return _sudden_death_active


func get_sudden_death_banner_text() -> String:
	return sudden_death_title.text if is_instance_valid(sudden_death_title) else ""


## Briefly displays the active map's terrain mechanic hint at the start of a round.
func show_mechanic_hint(text: String, duration: float = 2.8) -> void:
	if not is_instance_valid(mechanic_toast) or not is_instance_valid(mechanic_label):
		return
	if text.is_empty():
		mechanic_toast.visible = false
		return
	if _mechanic_toast_tween != null and _mechanic_toast_tween.is_valid():
		_mechanic_toast_tween.kill()
	mechanic_label.text = text
	mechanic_toast.visible = true
	mechanic_toast.modulate.a = 0.0
	var tw: Tween = mechanic_toast.create_tween()
	tw.tween_property(mechanic_toast, "modulate:a", 1.0, 0.20)
	tw.tween_interval(maxf(0.5, duration - 0.65))
	tw.tween_property(mechanic_toast, "modulate:a", 0.0, 0.45)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mechanic_toast):
			mechanic_toast.visible = false
	)
	_mechanic_toast_tween = tw


## Shows or hides the Alpine mountain wind direction indicator badge.
func set_wind_indicator(active: bool, dir_x: float = 1.0) -> void:
	if not is_instance_valid(wind_badge) or not is_instance_valid(wind_label):
		return
	wind_badge.visible = active
	if active:
		wind_label.text = "🌬 山风 ▸▸" if dir_x >= 0.0 else "◂◂ 山风 🌬"


## Pops up a playful 1.5s floating banner near the top-center for special kills.
func show_kill_announcement(
	title: String,
	subtitle: String = "",
	accent: Color = Color("#FFD166"),
	duration: float = 1.5
) -> void:
	_last_announcement_text = title
	_announcement_history.append(title)
	if _announcement_history.size() > 16:
		_announcement_history.pop_front()

	if not is_instance_valid(kill_feed_container):
		return

	while kill_feed_container.get_child_count() >= 3:
		var oldest: Node = kill_feed_container.get_child(0)
		kill_feed_container.remove_child(oldest)
		oldest.queue_free()

	var pill := PanelContainer.new()
	pill.name = "KillAnnouncementPill"
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.15, 0.92)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(99)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.36)
	sb.shadow_size = 10
	pill.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 8)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(hbox)

	var title_lbl := Label.new()
	title_lbl.text = title
	title_lbl.add_theme_font_size_override("font_size", 17)
	title_lbl.add_theme_color_override("font_color", accent.lightened(0.22))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.09, 0.92))
	title_lbl.add_theme_constant_override("outline_size", 3)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(title_lbl)

	if not subtitle.is_empty():
		var sub_lbl := Label.new()
		sub_lbl.text = subtitle
		sub_lbl.add_theme_font_size_override("font_size", 12)
		sub_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(sub_lbl)

	kill_feed_container.add_child(pill)
	pill.pivot_offset = Vector2(120.0, 18.0)
	pill.scale = Vector2(0.76, 0.76)
	pill.modulate.a = 0.0

	var fade_in: float = 0.16
	var fade_out: float = 0.34
	var hold_t: float = maxf(0.15, duration - fade_in - fade_out)
	var tw: Tween = pill.create_tween()
	tw.set_parallel(true)
	tw.tween_property(pill, "scale", Vector2.ONE, fade_in).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pill, "modulate:a", 1.0, fade_in * 0.85)
	tw.chain().tween_interval(hold_t)
	tw.chain().tween_property(pill, "modulate:a", 0.0, fade_out).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(pill.queue_free)


func get_last_announcement_text() -> String:
	return _last_announcement_text


func get_announcement_history() -> Array[String]:
	return _announcement_history.duplicate()
