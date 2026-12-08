class_name FXManager
extends Node2D
## Manages combat FX (additive flashes/sparks, shockwaves, explosions, tread marks) and scorch/wreckage.

@export var use_sprite_fx: bool = true

@export_group("Muzzle Flash")
@export var muzzle_flash_duration: float = 0.085
@export var muzzle_flash_scale: float = 0.42

@export_group("Ricochet & Impact")
@export var ricochet_spark_duration: float = 0.14
@export var ricochet_spark_scale: float = 0.40
@export var ricochet_particle_count: int = 7
@export var impact_spark_duration: float = 0.14
@export var impact_spark_scale: float = 0.65

@export_group("Tank Explosion")
@export var explosion_fps: float = 15.0
@export var explosion_scale: float = 1.15
@export var explosion_debris_count: int = 16
@export var explosion_smoke_count: int = 10
@export var scorch_scale: float = 0.82
@export var scorch_alpha: float = 0.72
@export var max_scorch_marks: int = 24

@export_group("Tread Marks")
@export var max_track_marks: int = 160
@export var track_mark_lifetime: float = 4.8
@export var track_mark_color: Color = Color(0.14, 0.17, 0.22, 0.20)

var _tex_explosion: Texture2D = null
var _tex_muzzle: Texture2D = null
var _tex_spark_ricochet: Texture2D = null
var _tex_spark_impact: Texture2D = null
var _tex_scorch: Texture2D = null
var _tex_proj_laser: Texture2D = null
var _tex_soot_radial: ImageTexture = null
var _add_material: CanvasItemMaterial = null

var _scorch_nodes: Array = []
var _track_nodes: Array = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_add_material = CanvasItemMaterial.new()
	_add_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_load_textures()
	_tex_soot_radial = _generate_radial_soot_texture(64)


func _load_textures() -> void:
	_tex_explosion = _try_load(GameConfig.TEXTURE_EXPLOSION_SHEET)
	_tex_muzzle = _try_load(GameConfig.TEXTURE_MUZZLE_FLASH)
	_tex_spark_ricochet = _try_load(GameConfig.TEXTURE_SPARK_RICOCHET)
	_tex_spark_impact = _try_load(GameConfig.TEXTURE_SPARK_IMPACT)
	_tex_scorch = _try_load(GameConfig.TEXTURE_SCORCH_MARK)
	_tex_proj_laser = _try_load(GameConfig.TEXTURE_PROJ_LASER)


func _try_load(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path) as Texture2D


func _generate_radial_soot_texture(size_px: int) -> ImageTexture:
	var img: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var half: float = float(size_px) * 0.5
	for y: int in range(size_px):
		for x: int in range(size_px):
			var dx: float = (float(x) + 0.5 - half) / half
			var dy: float = (float(y) + 0.5 - half) / half
			var r: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(pow(maxf(0.0, 1.0 - r), 1.65) * 0.62, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.07, 0.08, 0.10, a))
	return ImageTexture.create_from_image(img)


## Spawns a directional additive muzzle flash and tiny drifting barrel smoke wisp.
func spawn_muzzle_flash(world_pos: Vector2, angle: float) -> Node2D:
	var node: Node2D
	if use_sprite_fx and _tex_muzzle != null:
		var sp := Sprite2D.new()
		sp.texture = _tex_muzzle
		sp.offset = Vector2(14.0, 0.0)
		node = sp
	else:
		var poly := Polygon2D.new()
		poly.color = Color("#FFD166")
		poly.polygon = PackedVector2Array([
			Vector2(0.0, -6.0),
			Vector2(20.0, 0.0),
			Vector2(0.0, 6.0),
		])
		node = poly

	node.name = "MuzzleFlash"
	node.z_index = 6
	node.material = _add_material
	add_child(node)
	node.global_position = world_pos
	node.rotation = angle
	node.scale = Vector2(muzzle_flash_scale * 0.85, muzzle_flash_scale * 0.85)

	var tw: Tween = node.create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "scale", Vector2(muzzle_flash_scale * 1.15, muzzle_flash_scale * 1.15), muzzle_flash_duration)
	tw.tween_property(node, "modulate:a", 0.0, muzzle_flash_duration)
	tw.chain().tween_callback(node.queue_free)

	_spawn_muzzle_smoke(world_pos, angle)
	return node


func _spawn_muzzle_smoke(world_pos: Vector2, angle: float) -> void:
	var smoke := _create_burst_particles(
		"MuzzleSmoke",
		6,
		3,
		0.26,
		0.9,
		Vector2.RIGHT.rotated(angle),
		28.0,
		32.0,
		68.0,
		110.0,
		160.0,
		2.5,
		4.8,
		Color(0.65, 0.69, 0.75, 0.42),
		Color(0.65, 0.69, 0.75, 0.0)
	)
	smoke.global_position = world_pos
	smoke.emitting = true


## Spawns a brief pale smoke puff when a bullet expires at the end of its lifetime.
func spawn_bullet_expire_puff(world_pos: Vector2) -> void:
	var puff := _create_burst_particles(
		"BulletExpirePuff",
		5,
		5,
		0.22,
		1.0,
		Vector2.RIGHT,
		180.0,
		18.0,
		52.0,
		130.0,
		180.0,
		2.5,
		4.5,
		Color(0.75, 0.78, 0.84, 0.55),
		Color(0.75, 0.78, 0.84, 0.0)
	)
	puff.global_position = world_pos
	puff.emitting = true


## Updates theme-dependent surface FX colors (e.g. tank tread impression color).
func set_theme_colors(p_track_color: Color) -> void:
	track_mark_color = p_track_color


## Stamps a fading tank tread impression onto the arena floor.
func spawn_track_mark(world_pos: Vector2, angle: float) -> Node2D:
	var mark := Node2D.new()
	mark.name = "TrackMark"
	mark.z_index = -2

	var tread_col: Color = track_mark_color
	for offset_y: float in [-12.5, 12.5]:
		var pad := Polygon2D.new()
		pad.position = Vector2(0.0, offset_y)
		pad.color = tread_col
		pad.polygon = PackedVector2Array([
			Vector2(-5.5, -2.0),
			Vector2(5.5, -2.0),
			Vector2(5.5, 2.0),
			Vector2(-5.5, 2.0),
		])
		mark.add_child(pad)

	add_child(mark)
	mark.global_position = world_pos
	mark.rotation = angle
	_track_nodes.append(mark)

	var tw: Tween = mark.create_tween()
	tw.tween_property(mark, "modulate:a", 0.0, track_mark_lifetime)
	tw.tween_callback(mark.queue_free)

	_prune_and_cap(_track_nodes, max_track_marks)
	return mark


## Spawns an additive outward wall-bounce spark sprite plus golden spark particles.
func spawn_ricochet_spark(world_pos: Vector2, normal: Vector2) -> Node2D:
	var safe_normal: Vector2 = normal.normalized() if normal.length_squared() > 0.0001 else Vector2.UP

	var spark_node: Node2D
	if use_sprite_fx and _tex_spark_ricochet != null:
		var sp := Sprite2D.new()
		sp.texture = _tex_spark_ricochet
		sp.offset = Vector2(-10.0, 0.0)
		spark_node = sp
	else:
		var poly := Polygon2D.new()
		poly.color = Color("#FFD166")
		poly.polygon = PackedVector2Array([
			Vector2(0.0, -4.0),
			Vector2(-14.0, 0.0),
			Vector2(0.0, 4.0),
		])
		spark_node = poly

	spark_node.name = "RicochetSpark"
	spark_node.z_index = 5
	spark_node.material = _add_material
	add_child(spark_node)
	spark_node.global_position = world_pos
	# spark_ricochet.png sprays left (-X), so rotate by normal.angle() + PI to point outward.
	spark_node.rotation = wrapf(safe_normal.angle() + PI, -PI, PI)
	spark_node.scale = Vector2(ricochet_spark_scale * 0.8, ricochet_spark_scale * 0.8)

	var tw: Tween = spark_node.create_tween()
	tw.set_parallel(true)
	tw.tween_property(spark_node, "scale", Vector2(ricochet_spark_scale * 1.2, ricochet_spark_scale * 1.2), ricochet_spark_duration)
	tw.tween_property(spark_node, "modulate:a", 0.0, ricochet_spark_duration)
	tw.chain().tween_callback(spark_node.queue_free)

	var particles := _create_burst_particles(
		"RicochetParticles",
		5,
		ricochet_particle_count,
		0.18,
		1.0,
		safe_normal,
		58.0,
		90.0,
		190.0,
		240.0,
		320.0,
		2.0,
		3.5,
		Color("#FFE082"),
		Color("#FF9F1C", 0.0)
	)
	particles.global_position = world_pos
	particles.emitting = true

	return spark_node


## Spawns a multi-bounce additive laser beam, bounce sparks, and laser projectile bolt visuals.
func spawn_laser_beam(points: PackedVector2Array, tint: Color, bounce_points: Array = []) -> void:
	if points.size() < 2:
		return
	var outer := Line2D.new()
	outer.name = "LaserBeamOuter"
	outer.z_index = 7
	outer.width = 11.0
	outer.default_color = Color(1.0, 0.23, 0.45, 0.72).lerp(tint, 0.15)
	outer.material = _add_material
	outer.begin_cap_mode = Line2D.LINE_CAP_ROUND
	outer.end_cap_mode = Line2D.LINE_CAP_ROUND
	outer.joint_mode = Line2D.LINE_JOINT_ROUND
	outer.points = points
	add_child(outer)

	var core := Line2D.new()
	core.name = "LaserBeamCore"
	core.z_index = 8
	core.width = 3.6
	core.default_color = Color(1.0, 0.94, 0.96, 0.98)
	core.material = _add_material
	core.begin_cap_mode = Line2D.LINE_CAP_ROUND
	core.end_cap_mode = Line2D.LINE_CAP_ROUND
	core.joint_mode = Line2D.LINE_JOINT_ROUND
	core.points = points
	add_child(core)

	for beam_line: Line2D in [outer, core]:
		var tw: Tween = beam_line.create_tween()
		tw.set_parallel(true)
		tw.tween_property(beam_line, "width", 0.4, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(beam_line, "modulate:a", 0.0, 0.24)
		tw.chain().tween_callback(beam_line.queue_free)

	if use_sprite_fx and _tex_proj_laser != null:
		for i: int in range(points.size() - 1):
			var seg_a: Vector2 = points[i]
			var seg_b: Vector2 = points[i + 1]
			if seg_a.distance_squared_to(seg_b) < 25.0:
				continue
			var bolt := Sprite2D.new()
			bolt.name = "LaserBoltSprite"
			bolt.texture = _tex_proj_laser
			bolt.material = _add_material
			bolt.z_index = 8
			bolt.scale = Vector2(0.55, 0.44)
			bolt.rotation = (seg_b - seg_a).angle()
			bolt.global_position = seg_a
			add_child(bolt)
			var btw: Tween = bolt.create_tween()
			btw.set_parallel(true)
			btw.tween_property(bolt, "global_position", seg_b, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			btw.tween_property(bolt, "modulate:a", 0.0, 0.20)
			btw.chain().tween_callback(bolt.queue_free)

	for bp_var: Variant in bounce_points:
		if bp_var is Dictionary:
			var bp: Dictionary = bp_var as Dictionary
			spawn_ricochet_spark(bp.get("pos", Vector2.ZERO) as Vector2, bp.get("normal", Vector2.UP) as Vector2)


## Spawns an orange frag shell detonation burst.
func spawn_frag_burst(world_pos: Vector2) -> void:
	_spawn_shockwave_ring(world_pos, Color("#FF9F1C"))
	_spawn_impact_star(world_pos)
	var burst := _create_burst_particles(
		"FragBurstParticles",
		7,
		14,
		0.32,
		1.0,
		Vector2.RIGHT,
		180.0,
		120.0,
		260.0,
		280.0,
		360.0,
		3.0,
		5.5,
		Color("#FFD166"),
		Color("#FF6B35", 0.0)
	)
	burst.global_position = world_pos
	burst.emitting = true


## Spawns a cyan crystalline shatter wave when a tank's shield absorbs a hit.
func spawn_shield_break(world_pos: Vector2) -> void:
	_spawn_shockwave_ring(world_pos, Color("#38BDF8"))
	var shards := _create_burst_particles(
		"ShieldBreakParticles",
		7,
		14,
		0.36,
		1.0,
		Vector2.RIGHT,
		180.0,
		90.0,
		210.0,
		260.0,
		340.0,
		2.8,
		5.0,
		Color("#BAE6FD"),
		Color("#38BDF8", 0.0)
	)
	shards.global_position = world_pos
	shards.emitting = true


## Spawns a glowing pickup collection ring and floating status text.
func spawn_pickup_fx(world_pos: Vector2, col: Color, label_text: String) -> void:
	_spawn_shockwave_ring(world_pos, col)
	if label_text.is_empty():
		return
	var holder := Node2D.new()
	holder.name = "PickupText"
	holder.z_index = 9
	add_child(holder)
	holder.global_position = world_pos + Vector2(0.0, -18.0)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.position = Vector2(-60.0, -12.0)
	lbl.size = Vector2(120.0, 24.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", col.lightened(0.30))
	lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.05, 0.08, 0.85))
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	holder.add_child(lbl)

	var tw: Tween = holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "global_position:y", holder.global_position.y - 26.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 0.0, 0.65).set_delay(0.15)
	tw.chain().tween_callback(holder.queue_free)


## Spawns a glowing lotus-aqua warp ripple + sparkle burst when a tank or bullet uses a portal.
func spawn_portal_fx(world_pos: Vector2, accent: Color = Color("#5EEAD4")) -> void:
	var ring := Line2D.new()
	ring.name = "PortalWarpRing"
	ring.z_index = 6
	ring.width = 4.5
	ring.closed = true
	ring.default_color = accent.lightened(0.22)
	ring.material = _add_material
	ring.points = _make_circle_polygon(14.0, 20)
	ring.global_position = world_pos
	ring.scale = Vector2(0.55, 0.55)
	add_child(ring)

	var tw: Tween = ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector2(2.35, 2.35), 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "width", 0.6, 0.30)
	tw.tween_property(ring, "modulate:a", 0.0, 0.32)
	tw.chain().tween_callback(ring.queue_free)

	var sparks := _create_burst_particles(
		"PortalSparks",
		6,
		10,
		0.28,
		1.0,
		Vector2.RIGHT,
		180.0,
		45.0,
		115.0,
		160.0,
		240.0,
		2.2,
		4.0,
		accent.lightened(0.35),
		Color(accent.r, accent.g, accent.b, 0.0)
	)
	sparks.global_position = world_pos
	sparks.emitting = true


## Spawns a festive red-gold blast wave when a New Year firecracker/lantern barrel explodes.
func spawn_barrel_explosion(world_pos: Vector2, blast_radius: float = 115.0) -> void:
	_spawn_scorch_mark(world_pos, _rng.randf_range(-PI, PI), null)
	_spawn_impact_star(world_pos)
	_spawn_explosion_anim(world_pos)

	var blast_fill := Polygon2D.new()
	blast_fill.name = "BarrelBlastFill"
	blast_fill.z_index = 5
	blast_fill.color = Color(1.0, 0.38, 0.16, 0.34)
	blast_fill.material = _add_material
	blast_fill.polygon = _make_circle_polygon(blast_radius, 28)
	blast_fill.global_position = world_pos
	blast_fill.scale = Vector2(0.18, 0.18)
	add_child(blast_fill)

	var ftw: Tween = blast_fill.create_tween()
	ftw.set_parallel(true)
	ftw.tween_property(blast_fill, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ftw.tween_property(blast_fill, "modulate:a", 0.0, 0.32).set_delay(0.04)
	ftw.chain().tween_callback(blast_fill.queue_free)

	var ring := Line2D.new()
	ring.name = "BarrelBlastRing"
	ring.z_index = 7
	ring.width = 7.0
	ring.closed = true
	ring.default_color = Color("#FFD166")
	ring.material = _add_material
	ring.points = _make_circle_polygon(blast_radius, 28)
	ring.global_position = world_pos
	ring.scale = Vector2(0.16, 0.16)
	add_child(ring)

	var rtw: Tween = ring.create_tween()
	rtw.set_parallel(true)
	rtw.tween_property(ring, "scale", Vector2(1.06, 1.06), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rtw.tween_property(ring, "width", 1.0, 0.28)
	rtw.tween_property(ring, "modulate:a", 0.0, 0.30)
	rtw.chain().tween_callback(ring.queue_free)

	var sparks := _create_burst_particles(
		"BarrelSparks",
		8,
		22,
		0.45,
		0.95,
		Vector2.RIGHT,
		180.0,
		110.0,
		290.0,
		240.0,
		340.0,
		2.8,
		5.2,
		Color("#FFE066"),
		Color("#EF233C", 0.0)
	)
	sparks.global_position = world_pos
	sparks.emitting = true

	var smoke := _create_burst_particles(
		"BarrelSmoke",
		6,
		12,
		0.62,
		0.85,
		Vector2.RIGHT,
		180.0,
		35.0,
		120.0,
		130.0,
		190.0,
		6.0,
		13.0,
		Color("#4A3535", 0.72),
		Color("#3B424D", 0.0)
	)
	smoke.global_position = world_pos
	smoke.emitting = true


## Spawns a crisp mid-air burst when a homing missile is shot down or detonates early.
func spawn_missile_intercept_fx(world_pos: Vector2) -> void:
	var ring := Line2D.new()
	ring.name = "MissileInterceptRing"
	ring.z_index = 7
	ring.width = 4.5
	ring.closed = true
	ring.default_color = Color("#FF9F43")
	ring.material = _add_material
	ring.points = _make_circle_polygon(16.0, 16)
	ring.global_position = world_pos
	ring.scale = Vector2(0.4, 0.4)
	add_child(ring)

	var tw: Tween = ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector2(2.2, 2.2), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, 0.24)
	tw.chain().tween_callback(ring.queue_free)

	var sparks := _create_burst_particles(
		"MissileSparks",
		8,
		14,
		0.30,
		1.0,
		Vector2.RIGHT,
		180.0,
		85.0,
		210.0,
		240.0,
		320.0,
		2.2,
		4.2,
		Color("#FFF3B0"),
		Color("#FF4D4F", 0.0)
	)
	sparks.global_position = world_pos
	sparks.emitting = true


## Spawns a tank explosion: scorch + wreckage, impact star, shockwave, 6-frame sheet, debris, and smoke.
func spawn_tank_explosion(
	world_pos: Vector2,
	faction_color: Color,
	tank_angle: float = 0.0,
	tank_texture: Texture2D = null
) -> void:
	_spawn_scorch_mark(world_pos, tank_angle, tank_texture)
	_spawn_impact_star(world_pos)
	_spawn_shockwave_ring(world_pos, faction_color)
	_spawn_explosion_anim(world_pos)
	_spawn_debris_particles(world_pos, faction_color)
	_spawn_smoke_particles(world_pos)


func _spawn_scorch_mark(world_pos: Vector2, tank_angle: float, tank_texture: Texture2D) -> void:
	var scorch := Node2D.new()
	scorch.name = "ScorchMark"
	scorch.z_index = -1

	if _tex_soot_radial != null:
		var soot_sprite := Sprite2D.new()
		soot_sprite.name = "RadialSoot"
		soot_sprite.texture = _tex_soot_radial
		soot_sprite.scale = Vector2(0.95, 0.95)
		scorch.add_child(soot_sprite)
	else:
		var soot := Polygon2D.new()
		soot.color = Color(0.10, 0.11, 0.13, 0.42)
		soot.polygon = _make_circle_polygon(18.0, 12)
		scorch.add_child(soot)

	if use_sprite_fx and _tex_scorch != null:
		var sp := Sprite2D.new()
		sp.texture = _tex_scorch
		sp.rotation = _rng.randf_range(-PI, PI)
		sp.scale = Vector2(scorch_scale, scorch_scale)
		sp.modulate = Color(0.28, 0.28, 0.30, scorch_alpha)
		scorch.add_child(sp)

	if use_sprite_fx and tank_texture != null:
		var wreck := Sprite2D.new()
		wreck.name = "WreckageSprite"
		wreck.texture = tank_texture
		wreck.position = Vector2(4.0, 0.5).rotated(tank_angle)
		wreck.rotation = tank_angle + _rng.randf_range(-0.22, 0.22)
		wreck.scale = Vector2(0.78, 0.78)
		wreck.modulate = Color(0.22, 0.22, 0.24, 0.86)
		scorch.add_child(wreck)

	add_child(scorch)
	scorch.global_position = world_pos
	_scorch_nodes.append(scorch)
	_prune_and_cap(_scorch_nodes, max_scorch_marks)


func _spawn_impact_star(world_pos: Vector2) -> void:
	var star: Node2D
	if use_sprite_fx and _tex_spark_impact != null:
		var sp := Sprite2D.new()
		sp.texture = _tex_spark_impact
		star = sp
	else:
		var poly := Polygon2D.new()
		poly.color = Color("#7CE8FF")
		poly.polygon = _make_circle_polygon(14.0, 8)
		star = poly

	star.name = "ImpactSpark"
	star.z_index = 7
	star.material = _add_material
	add_child(star)
	star.global_position = world_pos
	star.rotation = _rng.randf_range(-PI, PI)
	star.scale = Vector2(impact_spark_scale * 0.7, impact_spark_scale * 0.7)

	var tw: Tween = star.create_tween()
	tw.set_parallel(true)
	tw.tween_property(star, "scale", Vector2(impact_spark_scale * 1.25, impact_spark_scale * 1.25), impact_spark_duration)
	tw.tween_property(star, "modulate:a", 0.0, impact_spark_duration)
	tw.chain().tween_callback(star.queue_free)


func _spawn_shockwave_ring(world_pos: Vector2, faction_color: Color) -> void:
	var ring := Line2D.new()
	ring.name = "ShockwaveRing"
	ring.z_index = 7
	ring.closed = true
	ring.width = 4.5
	ring.default_color = faction_color.lightened(0.45)
	ring.material = _add_material
	ring.points = _make_circle_polygon(36.0, 28)

	add_child(ring)
	ring.global_position = world_pos
	ring.scale = Vector2(0.22, 0.22)
	ring.modulate.a = 0.85

	var tw: Tween = ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector2(1.45, 1.45), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, 0.24)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_explosion_anim(world_pos: Vector2) -> void:
	if use_sprite_fx and _tex_explosion != null:
		var exp_sprite := Sprite2D.new()
		exp_sprite.name = "ExplosionSprite"
		exp_sprite.texture = _tex_explosion
		exp_sprite.hframes = 6
		exp_sprite.vframes = 1
		exp_sprite.frame = 0
		exp_sprite.z_index = 8
		add_child(exp_sprite)
		exp_sprite.global_position = world_pos
		exp_sprite.rotation = _rng.randf_range(-0.28, 0.28)
		exp_sprite.scale = Vector2(explosion_scale, explosion_scale)

		var frame_dt: float = 1.0 / maxf(explosion_fps, 1.0)
		var tw: Tween = exp_sprite.create_tween()
		for f_idx: int in range(1, 6):
			tw.tween_interval(frame_dt)
			tw.tween_callback(func() -> void: exp_sprite.frame = f_idx)
		tw.tween_interval(frame_dt)
		tw.tween_callback(exp_sprite.queue_free)
		return

	var fallback := Polygon2D.new()
	fallback.name = "ExplosionFallback"
	fallback.z_index = 8
	fallback.color = Color("#FF6B35")
	fallback.polygon = _make_circle_polygon(24.0, 12)
	add_child(fallback)
	fallback.global_position = world_pos
	fallback.scale = Vector2(0.4, 0.4)

	var ftw: Tween = fallback.create_tween()
	ftw.set_parallel(true)
	ftw.tween_property(fallback, "scale", Vector2(1.4, 1.4), 0.35)
	ftw.tween_property(fallback, "modulate:a", 0.0, 0.35)
	ftw.chain().tween_callback(fallback.queue_free)


func _spawn_debris_particles(world_pos: Vector2, faction_color: Color) -> void:
	var end_color := faction_color.darkened(0.35)
	end_color.a = 0.0
	var debris := _create_burst_particles(
		"ExplosionDebris",
		7,
		explosion_debris_count,
		0.55,
		0.95,
		Vector2.RIGHT,
		180.0,
		95.0,
		260.0,
		280.0,
		380.0,
		3.5,
		6.5,
		faction_color.lightened(0.15),
		end_color
	)
	debris.angular_velocity_min = -360.0
	debris.angular_velocity_max = 360.0
	debris.global_position = world_pos
	debris.emitting = true


func _spawn_smoke_particles(world_pos: Vector2) -> void:
	var smoke := _create_burst_particles(
		"ExplosionSmoke",
		6,
		explosion_smoke_count,
		0.68,
		0.85,
		Vector2.RIGHT,
		180.0,
		28.0,
		92.0,
		120.0,
		170.0,
		6.0,
		12.0,
		Color("#3B424D", 0.8),
		Color("#3B424D", 0.0)
	)
	smoke.global_position = world_pos
	smoke.emitting = true


func _create_burst_particles(
	p_name: String,
	p_z_index: int,
	p_amount: int,
	p_lifetime: float,
	p_explosiveness: float,
	p_direction: Vector2,
	p_spread: float,
	p_vel_min: float,
	p_vel_max: float,
	p_damp_min: float,
	p_damp_max: float,
	p_scale_min: float,
	p_scale_max: float,
	p_col_start: Color,
	p_col_end: Color
) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.name = p_name
	particles.z_index = p_z_index
	particles.one_shot = true
	particles.explosiveness = p_explosiveness
	particles.amount = p_amount
	particles.lifetime = p_lifetime
	particles.direction = p_direction
	particles.spread = p_spread
	particles.initial_velocity_min = p_vel_min
	particles.initial_velocity_max = p_vel_max
	particles.gravity = Vector2.ZERO
	particles.damping_min = p_damp_min
	particles.damping_max = p_damp_max
	particles.scale_amount_min = p_scale_min
	particles.scale_amount_max = p_scale_max
	particles.color_ramp = _make_fade_gradient(p_col_start, p_col_end)
	particles.finished.connect(particles.queue_free)
	add_child(particles)
	return particles


func _make_fade_gradient(start_col: Color, end_col: Color) -> Gradient:
	var grad := Gradient.new()
	grad.set_color(0, start_col)
	grad.set_color(1, end_col)
	return grad


func _make_circle_polygon(radius: float, segments: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i: int in range(segments):
		var ang: float = TAU * float(i) / float(segments)
		pts.append(Vector2(cos(ang), sin(ang)) * radius)
	return pts


func get_scorch_count() -> int:
	_prune_and_cap(_scorch_nodes, max_scorch_marks)
	return _scorch_nodes.size()


func get_track_count() -> int:
	_prune_and_cap(_track_nodes, max_track_marks)
	return _track_nodes.size()


func _prune_and_cap(list: Array, cap: int) -> void:
	var kept: Array = []
	for item: Variant in list:
		if is_instance_valid(item):
			var node: Node2D = item as Node2D
			if not node.is_queued_for_deletion():
				kept.append(node)
	while kept.size() > cap:
		var oldest_var: Variant = kept.pop_front()
		if is_instance_valid(oldest_var):
			var oldest: Node2D = oldest_var as Node2D
			if oldest.get_parent() == self:
				remove_child(oldest)
			oldest.queue_free()
	list.clear()
	list.append_array(kept)


func clear_all() -> void:
	_scorch_nodes.clear()
	_track_nodes.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
