extends SceneTree

# Run against an exported pack: godot --headless --main-pack x.pck -s res://tests/test_export_shapes.gd

func _init() -> void:
	var names := []
	for t in SvgShapeLoader.load_folder("res://shapes"):
		names.append(t.shape_name)
	names.sort()
	print("exported shapes: ", names)
	print("EXPORT OK" if names.size() == 11 else "EXPORT FAIL")
	quit(0 if names.size() == 11 else 1)
