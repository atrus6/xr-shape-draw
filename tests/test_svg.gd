extends SceneTree

# Run: godot --headless -s res://tests/test_svg.gd

var _rng := RandomNumberGenerator.new()
var _failures := 0


func _init() -> void:
	_rng.seed = 42
	_test_parser()
	_test_folder()
	_test_matching()
	_test_drawer()
	print("\nFAILURES: %d" % _failures)
	quit(1 if _failures else 0)


func _check(cond : bool, msg : String) -> void:
	if not cond:
		_failures += 1
		print("  FAIL: ", msg)


func _near(a : Vector2, b : Vector2) -> bool:
	return a.distance_to(b) < 0.01


func _svg(body : String) -> Array[PackedVector2Array]:
	return SvgShapeLoader.parse_string('<svg xmlns="http://www.w3.org/2000/svg">%s</svg>' % body)


func _test_parser() -> void:
	print("== parser ==")
	# Packed numbers, implicit lineto, y flipped to +Y up
	var s := _svg('<path d="M1.5.5-1-2L1e1,0"/>')
	_check(s.size() == 1 and s[0].size() == 3, "packed numbers: %s" % [s])
	if s.size() == 1 and s[0].size() == 3:
		_check(_near(s[0][0], Vector2(1.5, -0.5)) and _near(s[0][1], Vector2(-1, 2)) and _near(s[0][2], Vector2(10, 0)), "packed values %s" % s[0])

	# Relative H/V and close path
	s = _svg('<path d="m10 10 h5 v5 H10 z"/>')
	_check(s.size() == 1 and _near(s[0][1], Vector2(15, -10)) and _near(s[0][2], Vector2(15, -15)) and _near(s[0][s[0].size() - 1], Vector2(10, -10)), "H/V/z: %s" % [s])

	# Arc: semicircle bulging up on screen (y-down), so +Y after flipping
	s = _svg('<path d="M0 0 A10 10 0 0 1 20 0"/>')
	var ok := s.size() == 1
	if ok:
		for p in s[0]:
			ok = ok and absf(p.distance_to(Vector2(10, 0)) - 10.0) < 0.01 and p.y >= -0.01
		ok = ok and _near(s[0][s[0].size() - 1], Vector2(20, 0))
	_check(ok, "semicircle arc")

	# Packed arc flags ("0110" = flags 0,1 then x=10)
	s = _svg('<path d="M0 0a10 10 0 0110 10"/>')
	_check(s.size() == 1 and _near(s[0][s[0].size() - 1], Vector2(10, -10)), "packed arc flags: %s" % [s])

	# Smooth cubic and quadratic curves end where they should
	s = _svg('<path d="M0 0 C0 10 10 10 10 0 S20 -10 20 0 Q25 10 30 0 T40 0"/>')
	_check(s.size() == 1 and _near(s[0][s[0].size() - 1], Vector2(40, 0)), "C/S/Q/T")

	# Group + element transforms compose
	s = _svg('<g transform="translate(10,0) scale(2)"><line x1="0" y1="0" x2="1" y2="0" transform="rotate(90)"/></g>')
	_check(s.size() == 1 and _near(s[0][0], Vector2(10, 0)) and _near(s[0][1], Vector2(10, -2)), "transforms: %s" % [s])

	# Shapes; defs, hidden and text are skipped
	s = _svg('<defs><circle r="5"/></defs><rect x="0" y="0" width="2" height="1"/><circle cx="0" cy="0" r="1" style="display: none"/><ellipse cx="0" cy="0" rx="2" ry="1"/><polygon points="0,0 1,0 1,1"/>')
	_check(s.size() == 3, "element count: %d" % s.size())
	_check(s.size() == 3 and s[0].size() == 5 and s[2].size() == 4, "rect/polygon closed")

	# Several subpaths -> several strokes
	s = _svg('<path d="M0 0 L1 1 M5 5 L6 6"/>')
	_check(s.size() == 2, "subpaths become strokes")

	# Garbage doesn't crash
	_check(_svg('<path d="L oops"/>').is_empty(), "bad path ignored")
	_check(SvgShapeLoader.parse_string("not xml at all <<<").is_empty(), "bad xml ignored")


func _test_folder() -> void:
	print("== folder ==")
	var shapes := SvgShapeLoader.load_folder("res://shapes")
	var names := []
	for t in shapes:
		names.append(t.shape_name)
	names.sort()
	print("  ", names)
	_check(names == ["arrow_right", "check", "circle", "diamond", "heart", "lightning", "spiral", "square", "star", "triangle", "zigzag"], "names from filenames")
	for t in shapes:
		if t.shape_name == "arrow_right":
			_check(t.get_strokes().size() == 2, "arrow has two strokes")


# A wobbly single-stroke drawing of a template, as a person would draw it
# (several strokes are joined, like drawing without lifting the pen)
func _hand_drawn(t : ShapeTemplate) -> PackedVector2Array:
	var joined := PackedVector2Array()
	for s in t.get_strokes():
		joined.append_array(s)
	var lo := joined[0]
	var hi := joined[0]
	for p in joined:
		lo = lo.min(p)
		hi = hi.max(p)
	var size := maxf(hi.x - lo.x, hi.y - lo.y)
	var rot := deg_to_rad(_rng.randf_range(-10, 10))
	var stretch := _rng.randf_range(0.85, 1.15)
	var phase := _rng.randf() * TAU
	var out := PackedVector2Array()
	for k in joined.size():
		var p := (joined[k] - lo) / size * Vector2(stretch, 1.0)
		p += Vector2(sin(k * 0.3 + phase), cos(k * 0.21 + phase)) * 0.03
		out.append(p.rotated(rot))
	if _rng.randf() < 0.5:
		out.reverse()
	return out


func _test_matching() -> void:
	print("== matching hand-drawn strokes against the SVGs ==")
	var r := PointCloudRecognizer.new()
	var shapes := SvgShapeLoader.load_folder("res://shapes")
	for t in shapes:
		r.add_template_strokes(t.shape_name, t.get_strokes())
	for t in shapes:
		var ok := 0
		var confs := []
		for trial in 20:
			var res := r.recognize(_hand_drawn(t))
			confs.append(res.confidence)
			if res.shape_name == t.shape_name:
				ok += 1
		confs.sort()
		print("  %-12s %2d/20 correct, confidence min %.0f%% median %.0f%%" % [t.shape_name, ok, confs[0], confs[10]])
		_check(ok >= 19, "%s matched only %d/20" % [t.shape_name, ok])


func _test_drawer() -> void:
	print("== drawer + folder ==")
	var d := XRShapeDrawer.new()
	_check(d.builtin_shapes == 0, "built-ins off by default")
	var names := Array(d.get_shape_names())
	names.sort()
	_check(names.size() == 11 and names.has("lightning"), "drawer loads res://shapes by default: %s" % [names])

	# Runtime folder in user://
	var dir := "user://test_shapes"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	var f := FileAccess.open(dir.path_join("wave.svg"), FileAccess.WRITE)
	f.store_string('<svg xmlns="http://www.w3.org/2000/svg"><path d="M0 50 Q25 0 50 50 T100 50"/></svg>')
	f.close()
	d.shape_folder = dir
	_check(Array(d.get_shape_names()) == ["wave"], "user:// folder")

	f = FileAccess.open(dir.path_join("vee.svg"), FileAccess.WRITE)
	f.store_string('<svg xmlns="http://www.w3.org/2000/svg"><polyline points="0,0 50,100 100,0"/></svg>')
	f.close()
	_check(Array(d.get_shape_names()) == ["wave"], "cached until reload")
	d.reload_shapes()
	_check(d.get_shape_names().size() == 2, "reload picks up new file")

	d.set_shape_enabled("vee", false)
	_check(Array(d.get_shape_names()) == ["wave"], "disable folder shape")
	d.set_shape_enabled("vee", true)
	d.remove_shape("wave")
	_check(Array(d.get_shape_names()) == ["vee"], "remove folder shape")

	var res := d.recognize(_to_3d(BuiltinShapes.get_points("zigzag")))
	print("  zigzag vs vee only: ", res, " (threshold %.0f%%)" % d.minimum_confidence)
	d.free()


func _to_3d(points : PackedVector2Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in points:
		out.append(Vector3(p.x * 0.2, 1.5 + p.y * 0.2, -0.5))
	return out
