class_name SloppyShapes
extends RefCounted

## Generates hand-drawn-looking circles and diamonds for tests: lumpy or
## rounded, uneven, with gaps/overshoot, start and end hooks, and jitter.

var rng := RandomNumberGenerator.new()


func _init(seed_value : int = 7) -> void:
	rng.seed = seed_value


func circle() -> PackedVector2Array:
	var out := PackedVector2Array()
	var phase := rng.randf() * TAU
	var lump2 := rng.randf_range(-0.12, 0.12)
	var lump3 := rng.randf_range(-0.07, 0.07)
	var aspect := rng.randf_range(0.85, 1.15)
	var sweep := TAU * rng.randf_range(0.92, 1.08) * (1.0 if rng.randf() < 0.5 else -1.0)
	var n := 160
	for k in n + 1:
		var t := float(k) / n
		var a := phase + sweep * t
		var r := 1.0 + lump2 * sin(2.0 * a + phase) + lump3 * sin(3.0 * a + phase * 2.0)
		out.append(Vector2(cos(a) * aspect, sin(a)) * r)
	return _finish(out)


func diamond() -> PackedVector2Array:
	# Four perturbed vertices: top, left, bottom, right
	var v : Array[Vector2] = []
	for base in [Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0)]:
		v.append(base + Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12)))
	var fillet := rng.randf_range(0.0, 0.35)
	var pts := PackedVector2Array()
	for i in 4:
		var a := v[i]
		var b := v[(i + 1) % 4]
		var c := v[(i + 2) % 4]
		# Edge a->b, bowed slightly, stopping short of b for the rounded corner
		var bow := rng.randf_range(-0.08, 0.08)
		var normal := (b - a).orthogonal().normalized()
		var len_ab := a.distance_to(b)
		var start_t := fillet / len_ab
		var end_t := 1.0 - fillet / len_ab
		for k in 20:
			var t := lerpf(start_t, end_t, k / 20.0)
			pts.append(a.lerp(b, t) + normal * bow * sin(t * PI))
		# Rounded corner at b: quadratic curve from the edge into the next edge
		var p0 := b.lerp(a, fillet / len_ab)
		var p2 := b.lerp(c, fillet / b.distance_to(c))
		for k in 8:
			var t := k / 8.0
			pts.append(p0.lerp(b, t).lerp(b.lerp(p2, t), t))
	# Start somewhere random along the outline, with a gap or overshoot
	var start := rng.randi_range(0, pts.size() - 1)
	var extra := rng.randi_range(-8, 8)
	var out := PackedVector2Array()
	for k in pts.size() + extra:
		out.append(pts[(start + k) % pts.size()])
	if rng.randf() < 0.5:
		out.reverse()
	return _finish(out)


# Hooks at both ends and hand jitter
func _finish(pts : PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var hook := rng.randf_range(0.0, 0.06)
	var hook_dir := Vector2.from_angle(rng.randf() * TAU)
	for k in 4:
		out.append(pts[0] + hook_dir * hook * (4 - k) / 4.0)
	for p in pts:
		out.append(p + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.012)
	hook_dir = Vector2.from_angle(rng.randf() * TAU)
	for k in range(1, 5):
		out.append(pts[pts.size() - 1] + hook_dir * hook * k / 4.0)
	# Random tilt and size
	var rot := deg_to_rad(rng.randf_range(-8, 8))
	var scale := rng.randf_range(0.5, 2.0)
	for k in out.size():
		out[k] = out[k].rotated(rot) * scale
	return out
