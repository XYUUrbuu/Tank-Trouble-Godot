class_name BallisticsHelper
extends RefCounted

## Stateless 2D ballistics, mirror-image bank-shot solver, and continuous collision helpers.


## Solves quadratic lead interception time for a moving target hit by constant-speed projectile.
static func solve_intercept_time(
	shooter_pos: Vector2,
	target_pos: Vector2,
	target_vel: Vector2,
	proj_speed: float,
	max_time: float = 0.95
) -> float:
	var s: float = maxf(proj_speed, 1.0)
	var rel: Vector2 = target_pos - shooter_pos
	var fallback: float = clampf(rel.length() / s, 0.0, max_time)
	if target_vel.length_squared() < 1.0:
		return fallback

	var a: float = target_vel.length_squared() - s * s
	var b: float = 2.0 * rel.dot(target_vel)
	var c: float = rel.length_squared()

	if absf(a) < 0.001:
		if absf(b) > 0.001:
			var t_lin: float = -c / b
			if t_lin > 0.0:
				return clampf(t_lin, 0.0, max_time)
		return fallback

	var disc: float = b * b - 4.0 * a * c
	if disc < 0.0:
		return fallback

	var sqrt_d: float = sqrt(disc)
	var t1: float = (-b - sqrt_d) / (2.0 * a)
	var t2: float = (-b + sqrt_d) / (2.0 * a)
	var best: float = INF
	if t1 > 0.0:
		best = t1
	if t2 > 0.0 and t2 < best:
		best = t2
	if best >= INF * 0.5:
		return fallback
	return clampf(best, 0.0, max_time)


## Predicts target position after flight_time, clamped against nearby walls.
static func predict_target_position(
	space_state: PhysicsDirectSpaceState2D,
	target_pos: Vector2,
	target_vel: Vector2,
	flight_time: float,
	wall_mask: int,
	tank_radius: float = 18.0
) -> Vector2:
	var disp: Vector2 = target_vel * maxf(0.0, flight_time)
	if disp.length_squared() < 1.0 or space_state == null:
		return target_pos

	var pred: Vector2 = target_pos + disp
	var dir: Vector2 = disp.normalized()
	var ray := PhysicsRayQueryParameters2D.create(
		target_pos,
		pred + dir * tank_radius,
		wall_mask
	)
	ray.hit_from_inside = false
	var hit: Dictionary = space_state.intersect_ray(ray)
	if not hit.is_empty():
		var hit_pos: Vector2 = hit["position"]
		var clamped: Vector2 = hit_pos - dir * (tank_radius + 2.0)
		if (clamped - target_pos).dot(dir) >= 0.0:
			return clamped
		return target_pos
	return pred


## Traces a physical bullet's center trajectory through up to max_bounces wall reflections.
static func trace_bullet_polyline(
	space_state: PhysicsDirectSpaceState2D,
	origin: Vector2,
	velocity: Vector2,
	max_time: float,
	max_bounces: int,
	bullet_radius: float,
	wall_mask: int
) -> Array[Dictionary]:
	var segs: Array[Dictionary] = []
	var spd: float = velocity.length()
	if spd < 1.0 or max_time <= 0.0 or space_state == null:
		return segs

	var dir: Vector2 = velocity / spd
	var cur: Vector2 = origin
	var t_cur: float = 0.0

	for _seg: int in range(max_bounces + 1):
		var rem_time: float = max_time - t_cur
		if rem_time <= 0.002:
			break
		var rem_dist: float = spd * rem_time
		var ray := PhysicsRayQueryParameters2D.create(
			cur,
			cur + dir * (rem_dist + bullet_radius * 2.0 + 4.0),
			wall_mask
		)
		ray.hit_from_inside = false
		var hit: Dictionary = space_state.intersect_ray(ray)
		if hit.is_empty() or cur.distance_to(hit["position"] as Vector2) > rem_dist + bullet_radius * 1.2:
			segs.append({
				"p0": cur,
				"p1": cur + dir * rem_dist,
				"dir": dir,
				"t0": t_cur,
				"t1": max_time,
				"speed": spd,
			})
			break

		var hit_pos: Vector2 = hit["position"]
		var normal: Vector2 = (hit["normal"] as Vector2).normalized()
		var cos_inc: float = maxf(0.18, absf(dir.dot(normal)))
		var bounce_center: Vector2 = hit_pos - dir * (bullet_radius / cos_inc)
		if (bounce_center - cur).dot(dir) < 0.0:
			bounce_center = hit_pos + normal * maxf(1.5, bullet_radius)

		var seg_dist: float = cur.distance_to(bounce_center)
		var seg_dt: float = seg_dist / spd
		if t_cur + seg_dt >= max_time:
			segs.append({
				"p0": cur,
				"p1": cur + dir * rem_dist,
				"dir": dir,
				"t0": t_cur,
				"t1": max_time,
				"speed": spd,
			})
			break

		segs.append({
			"p0": cur,
			"p1": bounce_center,
			"dir": dir,
			"t0": t_cur,
			"t1": t_cur + seg_dt,
			"speed": spd,
		})
		t_cur += seg_dt
		dir = dir.bounce(normal).normalized()
		cur = bounce_center + normal * 0.5

	return segs


## Returns Euclidean distance from tank_pos to the bullet position along segs at exact time t.
static func min_bullet_distance_at_time(tank_pos: Vector2, t: float, segs: Array[Dictionary]) -> float:
	for seg: Dictionary in segs:
		var t0: float = float(seg["t0"])
		var t1: float = float(seg["t1"])
		if t >= t0 and t <= t1:
			var bpos: Vector2 = (seg["p0"] as Vector2) + (seg["dir"] as Vector2) * (float(seg["speed"]) * (t - t0))
			return tank_pos.distance_to(bpos)
	return INF


## Analytically computes continuous closest distance between a moving tank step and a bullet polyline.
static func min_distance_over_step(
	tank_p0: Vector2,
	tank_p1: Vector2,
	t0: float,
	t1: float,
	segs: Array[Dictionary]
) -> Dictionary:
	var dt: float = maxf(0.0001, t1 - t0)
	var tank_v: Vector2 = (tank_p1 - tank_p0) / dt
	var best_dist: float = INF
	var best_t: float = t0

	for seg: Dictionary in segs:
		var seg_t0: float = float(seg["t0"])
		var seg_t1: float = float(seg["t1"])
		var sa: float = maxf(t0, seg_t0)
		var sb: float = minf(t1, seg_t1)
		if sb < sa:
			continue

		var s_dur: float = sb - sa
		var tank_start: Vector2 = tank_p0 + tank_v * (sa - t0)
		var bul_v: Vector2 = (seg["dir"] as Vector2) * float(seg["speed"])
		var bul_start: Vector2 = (seg["p0"] as Vector2) + bul_v * (sa - seg_t0)

		var rel_p: Vector2 = tank_start - bul_start
		var rel_v: Vector2 = tank_v - bul_v
		var rv_sq: float = rel_v.length_squared()
		var s_star: float = clampf(-rel_p.dot(rel_v) / rv_sq, 0.0, s_dur) if rv_sq > 0.0001 else 0.0
		var d: float = (rel_p + rel_v * s_star).length()
		if d < best_dist:
			best_dist = d
			best_t = sa + s_star

	return {"dist": best_dist, "t": best_t}


## Computes exact 1-bounce and 2-bounce mirror-image aim angles off maze wall planes.
static func find_mirror_bank_angles(
	maze: MazeGenerator,
	origin: Vector2,
	target_pos: Vector2,
	max_bounces: int,
	reflect_offset: float,
	max_path_len: float,
	cell_pad: int = 2
) -> PackedFloat32Array:
	var angles := PackedFloat32Array()
	if maze == null or max_bounces <= 0:
		return angles

	var rect: Rect2 = maze.get_maze_rect()
	var c0: Vector2i = maze.world_to_cell(origin)
	var c1: Vector2i = maze.world_to_cell(target_pos)
	var min_x: int = maxi(0, mini(c0.x, c1.x) - cell_pad)
	var max_x: int = mini(maze.cols - 1, maxi(c0.x, c1.x) + cell_pad)
	var min_y: int = maxi(0, mini(c0.y, c1.y) - cell_pad)
	var max_y: int = mini(maze.rows - 1, maxi(c0.y, c1.y) + cell_pad)

	var base_off: float = maze.wall_thickness * 0.5 + reflect_offset
	var planes: Array[Dictionary] = []

	for hy: int in range(min_y, max_y + 2):
		if hy < 0 or hy >= maze.h_walls.size():
			continue
		var has_seg: bool = false
		for hx: int in range(min_x, max_x + 1):
			if bool(maze.h_walls[hy][hx]):
				has_seg = true
				break
		if has_seg:
			planes.append({"is_h": true, "grid": rect.position.y + float(hy) * maze.cell_size})

	for vx: int in range(min_x, max_x + 2):
		if vx < 0 or vx > maze.cols:
			continue
		var has_seg: bool = false
		for vy: int in range(min_y, max_y + 1):
			if bool(maze.v_walls[vy][vx]):
				has_seg = true
				break
		if has_seg:
			planes.append({"is_h": false, "grid": rect.position.x + float(vx) * maze.cell_size})

	var max_len_sq: float = max_path_len * max_path_len
	var raw_angles: Array[float] = []

	# 1-bounce reflections (origin & target on same side of wall)
	for p: Dictionary in planes:
		var is_h: bool = bool(p["is_h"])
		var g: float = float(p["grid"])
		var o_coord: float = origin.y if is_h else origin.x
		var t_coord: float = target_pos.y if is_h else target_pos.x
		if absf(o_coord - g) < 4.0 or absf(t_coord - g) < 4.0:
			continue
		if (o_coord < g and t_coord < g) or (o_coord > g and t_coord > g):
			var plane_coord: float = g - base_off if o_coord < g else g + base_off
			var ref: Vector2 = _reflect_across(target_pos, is_h, plane_coord)
			if origin.distance_squared_to(ref) <= max_len_sq:
				raw_angles.append(wrapf((ref - origin).angle(), -PI, PI))

	# 2-bounce reflections: origin -> P1 -> P2 -> target
	if max_bounces >= 2:
		for i: int in range(planes.size()):
			var p1: Dictionary = planes[i]
			var h1: bool = bool(p1["is_h"])
			var g1: float = float(p1["grid"])
			var o_c1: float = origin.y if h1 else origin.x
			if absf(o_c1 - g1) < 4.0:
				continue
			var coord1: float = g1 - base_off if o_c1 < g1 else g1 + base_off

			for j: int in range(planes.size()):
				if i == j:
					continue
				var p2: Dictionary = planes[j]
				var h2: bool = bool(p2["is_h"])
				var g2: float = float(p2["grid"])
				var t_c2: float = target_pos.y if h2 else target_pos.x
				if absf(t_c2 - g2) < 4.0:
					continue
				var coord2: float = g2 - base_off if t_c2 < g2 else g2 + base_off

				var t1: Vector2 = _reflect_across(target_pos, h2, coord2)
				var t2: Vector2 = _reflect_across(t1, h1, coord1)
				if origin.distance_squared_to(t2) <= max_len_sq:
					raw_angles.append(wrapf((t2 - origin).angle(), -PI, PI))

	raw_angles.sort()
	for a: float in raw_angles:
		if angles.is_empty() or absf(angle_difference(angles[angles.size() - 1], a)) > 0.005:
			angles.append(a)
	return angles


static func _reflect_across(pt: Vector2, is_h: bool, plane_coord: float) -> Vector2:
	if is_h:
		return Vector2(pt.x, 2.0 * plane_coord - pt.y)
	return Vector2(2.0 * plane_coord - pt.x, pt.y)


## Verifies twin parallel edge rays along from_pos -> to_pos so physical bullets/tanks do not clip corners.
static func check_corner_clearance(
	space_state: PhysicsDirectSpaceState2D,
	from_pos: Vector2,
	to_pos: Vector2,
	radius: float,
	wall_mask: int
) -> bool:
	if space_state == null:
		return true
	var vec: Vector2 = to_pos - from_pos
	var dist: float = vec.length()
	if dist <= radius * 2.5 + 4.0:
		return true
	var dir: Vector2 = vec / dist
	var perp := Vector2(-dir.y, dir.x) * (radius * 0.80)
	var start_trim: Vector2 = from_pos + dir * (radius + 1.0)
	var end_trim: Vector2 = to_pos - dir * (radius + 2.0)

	for side: float in [-1.0, 1.0]:
		var off: Vector2 = perp * side
		var ray := PhysicsRayQueryParameters2D.create(start_trim + off, end_trim + off, wall_mask)
		ray.hit_from_inside = false
		if not space_state.intersect_ray(ray).is_empty():
			return false
	return true


## Evaluates a shot trajectory over up to max_bounces wall reflections, detecting enemy hits and self-danger.
static func evaluate_shot_trajectory(
	space_state: PhysicsDirectSpaceState2D,
	origin: Vector2,
	angle: float,
	shooter_rid: RID,
	shooter_pos: Vector2,
	max_bounces: int,
	max_dist: float,
	bullet_radius: float,
	wall_mask: int,
	tank_mask: int,
	self_grace_dist: float = 41.0,
	self_safe_dist: float = 320.0
) -> Dictionary:
	var result: Dictionary = {
		"hit_enemy": null,
		"bounces": 0,
		"total_dist": 0.0,
		"self_danger": false,
		"end_pos": origin,
		"first_bounce_dist": max_dist,
	}
	if space_state == null:
		return result

	var cur: Vector2 = origin
	var dir: Vector2 = Vector2.RIGHT.rotated(angle)
	var remaining: float = max_dist
	var total_dist: float = 0.0
	var mask: int = wall_mask | tank_mask
	var self_exclude: Array[RID] = [shooter_rid]

	for seg: int in range(max_bounces + 1):
		if remaining <= 4.0:
			break
		var ray := PhysicsRayQueryParameters2D.create(cur, cur + dir * remaining, mask)
		if seg == 0:
			ray.exclude = self_exclude
		ray.hit_from_inside = false
		var hit: Dictionary = space_state.intersect_ray(ray)
		if hit.is_empty():
			result["end_pos"] = cur + dir * remaining
			result["total_dist"] = total_dist + remaining
			break

		var hit_pos: Vector2 = hit["position"]
		var seg_dist: float = cur.distance_to(hit_pos)
		var collider: Object = hit["collider"]

		if seg >= 1 and total_dist + seg_dist > self_grace_dist and total_dist <= self_safe_dist:
			var proj_self: float = clampf((shooter_pos - cur).dot(dir), 0.0, seg_dist)
			var closest_self: Vector2 = cur + dir * proj_self
			if shooter_pos.distance_to(closest_self) < GameConfig.TANK_RADIUS + bullet_radius + 8.0:
				result["self_danger"] = true

		total_dist += seg_dist
		result["total_dist"] = total_dist
		result["end_pos"] = hit_pos

		if collider is Node2D and (collider as Node2D).is_in_group(GameConfig.GROUP_TANKS):
			if collider.get_rid() == shooter_rid:
				result["self_danger"] = true
			elif bool(collider.get("is_alive")):
				result["hit_enemy"] = collider
				result["bounces"] = seg
			return result

		if seg == 0:
			result["first_bounce_dist"] = seg_dist

		var normal: Vector2 = (hit["normal"] as Vector2).normalized()
		var cos_inc: float = maxf(0.18, absf(dir.dot(normal)))
		var bounce_center: Vector2 = hit_pos - dir * (bullet_radius / cos_inc)
		if (bounce_center - cur).dot(dir) < 0.0:
			bounce_center = hit_pos + normal * maxf(1.5, bullet_radius)

		remaining -= seg_dist
		dir = dir.bounce(normal).normalized()
		cur = bounce_center + normal * 1.5
		result["bounces"] = seg + 1

	return result
