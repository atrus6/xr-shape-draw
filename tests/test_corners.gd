extends SceneTree

# Run: godot --headless -s res://tests/test_corners.gd

var _failures := 0


func _check(cond : bool, msg : String) -> void:
	if not cond:
		_failures += 1
		print("  FAIL: ", msg)


func _init() -> void:
	print("== corner counts on the SVG shapes ==")
	var expected := {"check": 1, "circle": 0, "diamond": 4, "heart": 2, "lightning": 2,
			"square": 4, "star": 5, "triangle": 3, "zigzag": 3}
	for t in SvgShapeLoader.load_folder("res://shapes"):
		if expected.has(t.shape_name):
			var c := CornerDetector.count_corners(t.get_strokes())
			_check(c == expected[t.shape_name], "%s: %d corners, expected %d" % [t.shape_name, c, expected[t.shape_name]])

	print("== invariances ==")
	# Closed shape: same count wherever the stroke starts
	var tri := BuiltinShapes.get_points("triangle")
	for start in [0, 5, 16, 24]:
		var rotated := tri.slice(start, tri.size() - 1) + tri.slice(0, start + 1)
		_check(CornerDetector.find_corners(rotated).size() == 3, "triangle starting at %d" % start)
	# Direction and scale don't matter
	var sq := BuiltinShapes.get_points("square")
	var rev := sq.duplicate()
	rev.reverse()
	var big := PackedVector2Array()
	for p in sq:
		big.append(p * 250.0)
	_check(CornerDetector.find_corners(rev).size() == 4 and CornerDetector.find_corners(big).size() == 4, "square reversed / scaled")

	# Hooks at the ends of an open stroke are not corners
	var line := PackedVector2Array([Vector2(-0.03, 0.04), Vector2(0, 0)])
	for k in range(1, 41):
		line.append(Vector2(k / 40.0, 0))
	line.append(Vector2(1.02, -0.04))
	_check(CornerDetector.find_corners(line).is_empty(), "hooked line has no corners")

	# Circle with a gap, overshoot and hooks: still no corners
	for sweep in [0.92, 1.0, 1.08]:
		var c := PackedVector2Array([Vector2(1.05, 0.06)])
		for k in 101:
			c.append(Vector2.from_angle(TAU * sweep * k / 100.0))
		_check(CornerDetector.find_corners(c).is_empty(), "circle sweep %.2f" % sweep)

	print("== expected ranges ==")
	_check(PointCloudRecognizer.corner_range(BuiltinShapes.get_points("diamond")) == Vector2i(4, 4), "diamond range is exact")
	_check(PointCloudRecognizer.corner_range(BuiltinShapes.get_points("circle")) == Vector2i(0, 0), "circle range is exact")
	var spiral := PointCloudRecognizer.corner_range(BuiltinShapes.get_points("spiral"))
	_check(spiral.y > spiral.x, "spiral range is widened: %s" % spiral)

	var r := PointCloudRecognizer.new()
	_check(is_equal_approx(r.corner_factor(4, Vector2i(4, 4)), 1.0), "inside range: no penalty")
	_check(is_equal_approx(r.corner_factor(5, Vector2i(4, 4)), 1.0), "within tolerance: no penalty")
	_check(is_equal_approx(r.corner_factor(0, Vector2i(4, 4)), 1.0 - 3 * r.corner_weight), "circle vs diamond penalty")
	_check(is_equal_approx(r.corner_factor(7, Vector2i(-1, -1)), 1.0), "unchecked template")
	r.corner_weight = 0.0
	_check(is_equal_approx(r.corner_factor(0, Vector2i(4, 4)), 1.0), "corner check off")

	print("\nFAILURES: %d" % _failures)
	quit(1 if _failures else 0)
