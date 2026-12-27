extends SceneTree

# Run: godot --headless -s res://tests/test_recognizer.gd

var _rng := RandomNumberGenerator.new()
var _failures := 0


func _init() -> void:
	_rng.seed = 1234
	_test_2d()
	_test_scribbles()
	_test_3d_projection()
	print("\nFAILURES: %d" % _failures)
	quit(1 if _failures else 0)


func _check(cond : bool, msg : String) -> void:
	if not cond:
		_failures += 1
		print("  FAIL: ", msg)


func _make_recognizer() -> PointCloudRecognizer:
	var r := PointCloudRecognizer.new()
	for t in BuiltinShapes.get_templates((1 << 12) - 1):
		r.add_template(t.shape_name, t.points)
	return r


# Wobbly hand-drawn version of a shape
func _distort(pts : PackedVector2Array, rot_deg : float, noise : float, reverse : bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	# (stretch, rotation, wobble, jitter, scale, offset)
	var rot := deg_to_rad(_rng.randf_range(-rot_deg, rot_deg))
	var sx := _rng.randf_range(0.8, 1.2)
	var scale := _rng.randf_range(0.1, 3.0)
	var off := Vector2(_rng.randf_range(-5, 5), _rng.randf_range(-5, 5))
	var src := pts.duplicate()
	if reverse:
		src.reverse()
	var phase := _rng.randf() * TAU
	for k in src.size():
		var p := src[k] * Vector2(sx, 1.0)
		p += Vector2(sin(k * 0.3 + phase), cos(k * 0.21 + phase)) * noise
		p += Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * noise * 0.3
		out.append(p.rotated(rot) * scale + off)
	return out


func _test_2d() -> void:
	print("== 2D: distorted built-in shapes ==")
	var r := _make_recognizer()
	for shape in BuiltinShapes.NAMES:
		var ok := 0
		var confs := []
		for trial in 20:
			var res := r.recognize(_distort(BuiltinShapes.get_points(shape), 12.0, 0.06, trial % 2 == 1))
			confs.append(res.confidence)
			if res.shape_name == shape:
				ok += 1
		confs.sort()
		print("  %-16s %2d/20 correct, confidence min %.0f%% median %.0f%%" % [shape, ok, confs[0], confs[10]])
		_check(ok >= 19, "%s recognized only %d/20" % [shape, ok])
		_check(confs[1] >= 65.0, "%s: 95%% of good drawings should pass the default 65%% threshold" % shape)
	var exact := r.recognize(BuiltinShapes.get_points("circle"))
	print("  exact circle: ", exact.confidence)
	_check(exact.confidence > 99.0, "exact template should be ~100%")


func _test_scribbles() -> void:
	print("== 2D: random scribbles ==")
	var r := _make_recognizer()
	var confs := []
	for trial in 50:
		var pts := PackedVector2Array()
		var p := Vector2.ZERO
		for k in 40:
			p += Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
			pts.append(p)
		confs.append(r.recognize(pts).confidence)
	confs.sort()
	print("  scribble confidence median %.0f%% p90 %.0f%% max %.0f%%" % [confs[25], confs[45], confs[49]])
	_check(confs[49] < 50.0, "scribbles should stay well below the default 65% threshold")


func _test_3d_projection() -> void:
	print("== 3D: shapes drawn on tilted planes ==")
	var r := _make_recognizer()
	var ok := 0
	var total := 0
	for shape in ["circle", "triangle", "square", "diamond", "star", "check", "arrow_right", "vertical_line", "horizontal_line"]:
		for trial in 10:
			var view := Vector3(0, 1.6, 0)
			# Plane in front of the viewer, tilted up to 40 deg off-facing
			var b := Basis.from_euler(Vector3(deg_to_rad(_rng.randf_range(-40, 40)), deg_to_rad(_rng.randf_range(-40, 40)), 0))
			var center := view + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.3, 0.1), -0.5)
			var pts3 := PackedVector3Array()
			for p in _distort(BuiltinShapes.get_points(shape), 5.0, 0.04, trial % 2 == 0):
				pts3.append(center + b * Vector3(p.x, p.y, 0.0) * 0.15 + Vector3(0, 0, _rng.randf_range(-0.005, 0.005)))
			var flat := StrokeProjector.project(pts3, view, Vector3.UP, Vector3.FORWARD)
			var res := r.recognize(flat)
			total += 1
			if res.shape_name == shape:
				ok += 1
			else:
				print("  miss: %s -> %s" % [shape, res])
	print("  %d/%d correct" % [ok, total])
	_check(ok >= total * 0.97, "3D projection accuracy too low")

	# A shape drawn flat on a table, viewed from above, should not be mirrored
	var tri := PackedVector3Array()
	for p in BuiltinShapes.get_points("check"):
		tri.append(Vector3(p.x, 0.8, -p.y) * Vector3(0.1, 1, 0.1) + Vector3(0, 0, -0.4))
	var res := r.recognize(StrokeProjector.project(tri, Vector3(0, 1.6, 0), Vector3.UP, Vector3(0, -0.7, -0.7).normalized()))
	print("  check on table: ", res)
	_check(res.shape_name == "check", "flat check should not be mirrored")

	# Classic $P (no rotation copies, no corner feature) still works
	var classic := PointCloudRecognizer.new()
	classic.rotation_tolerance = 0.0
	classic.turning_angle_weight = 0.0
	for t in BuiltinShapes.get_templates((1 << 12) - 1):
		classic.add_template(t.shape_name, t.points)
	_check(classic.recognize(BuiltinShapes.get_points("star")).shape_name == "star", "classic $P mode")
