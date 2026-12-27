extends SceneTree

# Run: godot --headless -s res://tests/test_drawer.gd

var _failures := 0
var _drawer : XRShapeDrawer
var _pen : Node3D


func _check(cond : bool, msg : String) -> void:
	if not cond:
		_failures += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _new_drawer() -> void:
	if _pen:
		_pen.queue_free()
		await process_frame
	_pen = Node3D.new()
	root.add_child(_pen)
	_drawer = XRShapeDrawer.new()
	_drawer.input_mode = XRShapeDrawer.InputMode.MANUAL
	_drawer.match_in_background = false
	# These tests use the built-in shapes, not the SVG folder
	_drawer.shape_folder = ""
	_drawer.builtin_shapes = XRShapeDrawer.ALL_BUILTIN_SHAPES
	_pen.add_child(_drawer)


# Move the pen through a 2D shape on a plane 0.5 m in front of the camera
func _draw(points : PackedVector2Array, size := 0.2) -> void:
	_pen.global_position = Vector3(points[0].x, points[0].y, 0) * size + Vector3(0, 1.5, -0.5)
	_drawer.start_stroke()
	for p in points:
		_pen.global_position = Vector3(p.x, p.y, 0) * size + Vector3(0, 1.5, -0.5)
		await process_frame


func _run() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0, 1.6, 0)
	cam.current = true

	print("== manual stroke + signals ==")
	await _new_drawer()
	var got := {}
	_drawer.shape_recognized.connect(func(n, c, _r): got["name"] = n; got["conf"] = c)
	var lengths := []
	_drawer.length_changed.connect(func(l): lengths.append(l))
	await _draw(BuiltinShapes.get_points("triangle"))
	var res := _drawer.end_stroke()
	print("  ", res, "  length %.3f m" % _drawer.current_length)
	_check(res.shape_name == "triangle" and res.accepted, "triangle recognized")
	_check(got.get("name") == "triangle", "shape_recognized emitted")
	# triangle perimeter = 3 * sqrt(3) * 0.2 m
	_check(absf(_drawer.current_length - 3.0 * sqrt(3.0) * 0.2) < 0.01, "length tracked")
	_check(lengths.size() > 10, "length_changed emitted")

	print("== threshold ==")
	# Only circles enabled; a zigzag should score low and be rejected
	_drawer.builtin_shapes = 1
	await _draw(BuiltinShapes.get_points("zigzag"))
	var rejected := []
	_drawer.shape_rejected.connect(func(r): rejected.append(r))
	res = _drawer.end_stroke()
	print("  zigzag vs circle-only: ", res)
	_check(not res.accepted and rejected.size() == 1, "below threshold is rejected")
	_drawer.builtin_shapes = XRShapeDrawer.ALL_BUILTIN_SHAPES

	print("== limit: STOP_DRAWING ==")
	_drawer.limit_length = true
	_drawer.max_length = 0.5
	_drawer.length_limit_mode = XRShapeDrawer.LengthLimitMode.STOP_DRAWING
	await _draw(BuiltinShapes.get_points("circle"))
	_check(_drawer.current_length <= 0.5 and _drawer.current_length > 0.45, "stopped at limit (%.3f)" % _drawer.current_length)
	_drawer.end_stroke()

	print("== limit: TRIM_START ==")
	_drawer.length_limit_mode = XRShapeDrawer.LengthLimitMode.TRIM_START
	await _draw(BuiltinShapes.get_points("circle"))
	_check(_drawer.current_length <= 0.5 and _drawer.current_length > 0.45, "trimmed to limit (%.3f)" % _drawer.current_length)
	_check(_drawer.get_points()[0].distance_to(Vector3(0, 1.7, -0.5)) > 0.05, "oldest points dropped")
	_drawer.end_stroke()

	print("== limit: FINISH_STROKE ==")
	_drawer.length_limit_mode = XRShapeDrawer.LengthLimitMode.FINISH_STROKE
	var finished := [0]
	_drawer.stroke_finished.connect(func(_p): finished[0] += 1)
	await _draw(BuiltinShapes.get_points("circle"))
	_check(not _drawer.is_drawing and finished[0] == 1, "stroke auto-finished")
	_drawer.limit_length = false

	print("== add / remove shapes ==")
	_drawer.builtin_shapes = 0
	_check(_drawer.get_shape_names().is_empty(), "no shapes")
	_drawer.set_shape_enabled("square", true)
	_drawer.set_shape_enabled("circle", true)
	_check(Array(_drawer.get_shape_names()) == ["circle", "square"], "enable built-ins: %s" % _drawer.get_shape_names())
	_drawer.remove_shape("circle")
	_check(Array(_drawer.get_shape_names()) == ["square"], "remove built-in")
	# Record a custom "L" in VR, then match it
	var ell := PackedVector2Array([Vector2(0, 1), Vector2(0, 0.5), Vector2(0, 0), Vector2(0.3, 0), Vector2(0.6, 0)])
	await _draw(ell)
	_drawer.shape_matching_enabled = false
	_check(_drawer.end_stroke() == null, "matching can be turned off")
	_drawer.shape_matching_enabled = true
	_drawer.add_shape_from_last_stroke("L")
	await _draw(ell, 0.3)
	res = _drawer.end_stroke()
	print("  ", res)
	_check(res.shape_name == "L" and res.confidence > 95.0, "custom recorded shape")
	_drawer.set_shape_enabled("L", false)
	_check(Array(_drawer.get_shape_names()) == ["square"], "disable custom")
	_drawer.remove_shape("L")
	_check(_drawer.custom_shapes.is_empty(), "remove custom")

	print("== background matching ==")
	_drawer.builtin_shapes = XRShapeDrawer.ALL_BUILTIN_SHAPES
	_drawer.match_in_background = true
	var bg := []
	_drawer.shape_matched.connect(func(r): bg.append(r))
	await _draw(BuiltinShapes.get_points("star"))
	var t0 := Time.get_ticks_usec()
	_check(_drawer.end_stroke() == null, "async returns null")
	print("  end_stroke took %.2f ms on main thread" % ((Time.get_ticks_usec() - t0) / 1000.0))
	for i in 60:
		if bg.size():
			break
		await process_frame
	_check(bg.size() == 1 and bg[0].shape_name == "star", "async result: %s" % [bg])

	print("== start trim ==")
	_drawer.match_in_background = false
	_check(_drawer.trim_start_points == 4, "trims 4 start points by default")
	# A 4-point tail curling into the start of a square
	var tail := PackedVector2Array([Vector2(-1.3, 0.7), Vector2(-1.2, 0.95), Vector2(-1.1, 1.1), Vector2(-1.05, 1.03)])
	var sq := BuiltinShapes.get_points("square")
	await _draw(tail + sq)
	var drawn := _drawer.get_points()
	res = _drawer.end_stroke()
	_check(res.stroke_3d.size() == drawn.size() - 4 and res.stroke_3d[0] == drawn[4], "first 4 points dropped for matching")
	_check(_drawer.get_points().size() == drawn.size(), "drawn stroke keeps all points")
	_drawer.trim_start_points = 0
	_check(_drawer.get_matching_points(drawn).size() == drawn.size(), "trim can be turned off")
	_drawer.trim_start_points = 100
	_check(_drawer.get_matching_points(drawn).size() == 2, "always keeps 2 points")
	_drawer.trim_start_points = 4

	print("== debug view ==")
	_drawer.match_in_background = false
	_drawer.debug_view = true
	var dv := _drawer.get_debug_view()
	_check(dv != null, "debug view created")
	await process_frame
	await _draw(BuiltinShapes.get_points("square"))
	res = _drawer.end_stroke()
	_check(dv.is_showing() and dv.result == res, "debug view shows the result")
	_check(res.candidate_cloud.size() == PointCloudRecognizer.NUM_POINTS and res.template_cloud.size() == PointCloudRecognizer.NUM_POINTS, "clouds exposed")
	# The plane maps stroke_2d back onto the 3D stroke
	var p0 := res.plane_origin + res.plane_basis.x * res.stroke_2d[0].x + res.plane_basis.y * res.stroke_2d[0].y
	_check(p0.distance_to(res.stroke_3d[0]) < 0.001, "plane maps 2D back to 3D")
	# Normalized clouds map back to the stroke's 2D space
	var c0 : Vector2 = res.candidate_cloud[0] * res.cloud_scale + res.cloud_center
	_check(c0.distance_to(res.stroke_2d[0]) < 0.001, "cloud maps back to stroke")
	_drawer.debug_view = false
	_check(_drawer.get_debug_view() == null, "debug view removed")

	print("== line visibility / clearing ==")
	_drawer.line_visible = false
	_check(not _drawer._line.visible, "line hidden")
	_drawer.clear_line()
	_check(_drawer._mesh.get_surface_count() == 0, "line cleared")

	print("== trigger input ==")
	var fake := FakeHand.new()
	root.add_child(fake)
	var tip := XRShapeDrawer.new()
	tip.match_in_background = false
	fake.add_child(tip)
	await process_frame
	_check(tip._input_source == fake, "finds get_input() ancestor")
	for case in [["trigger", 0.9, true], ["trigger", 0.3, false], ["trigger_click", true, true], ["trigger_click", false, false]]:
		fake.inputs = {case[0]: case[1]}
		await process_frame
		_check(tip.is_drawing == case[2], "%s=%s -> drawing %s" % case)
		fake.inputs = {}
		await process_frame
		_check(not tip.is_drawing, "released after %s" % case[0])

	print("\nFAILURES: %d" % _failures)
	quit(1 if _failures else 0)


class FakeHand extends Node3D:
	var inputs := {}
	func get_input(action):
		return inputs.get(action)
	func get_has_tracking_data() -> bool:
		return true
