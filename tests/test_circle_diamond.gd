extends SceneTree

# Run: godot --headless -s res://tests/test_circle_diamond.gd
# Sloppy circles and diamonds against the SVG shapes, with the corner check
# off (plain $P) and on (default).

var _failures := 0


func _check(cond : bool, msg : String) -> void:
	if not cond:
		_failures += 1
		print("  FAIL: ", msg)


func _init() -> void:
	var shapes := SvgShapeLoader.load_folder("res://shapes")
	var off := _measure(shapes, false)
	var on := _measure(shapes, true)
	for kind in ["circle", "diamond"]:
		_check(on[kind].ok >= 95, "%s accuracy with corners: %d" % [kind, on[kind].ok])
		_check(on[kind].gap_median >= off[kind].gap_median + 10.0, "%s gap should widen (%.0f -> %.0f)" % [kind, off[kind].gap_median, on[kind].gap_median])
		_check(on[kind].gap_p5 > off[kind].gap_p5, "%s worst-case gap should widen" % kind)
	_check(on.wrong_accepted <= off.wrong_accepted, "confident mistakes should not increase")
	print("\nFAILURES: %d" % _failures)
	quit(1 if _failures else 0)


func _measure(shapes : Array[ShapeTemplate], corners : bool) -> Dictionary:
	var r := PointCloudRecognizer.new()
	if not corners:
		r.corner_weight = 0.0
	for t in shapes:
		r.add_template_strokes(t.shape_name, t.get_strokes())
	var gen := SloppyShapes.new(11)
	var stats := {"wrong_accepted": 0}
	for kind in ["circle", "diamond"]:
		var other := "diamond" if kind == "circle" else "circle"
		var ok := 0
		var gaps := []
		for i in 100:
			var res := r.recognize(gen.circle() if kind == "circle" else gen.diamond())
			if res.shape_name == kind:
				ok += 1
			elif res.confidence >= 65.0:
				stats.wrong_accepted += 1
			gaps.append(res.scores[kind] - res.scores[other])
		gaps.sort()
		stats[kind] = {"ok": ok, "gap_p5": gaps[5], "gap_median": gaps[50]}
		print("corners %-3s %-8s %3d/100 correct | lead over %s: worst 5%% %+.0f, median %+.0f" % [
			"on" if corners else "off", kind, ok, other, gaps[5], gaps[50]])
	print("corners %-3s confident mistakes (wrong and >= 65%%): %d" % ["on" if corners else "off", stats.wrong_accepted])
	return stats
