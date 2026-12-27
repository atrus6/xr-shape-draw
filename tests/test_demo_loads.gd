extends SceneTree

# Run: godot --headless -s res://tests/test_demo_loads.gd

func _initialize() -> void:
	var scene : PackedScene = load("res://demo/draw_stage.tscn")
	var stage := scene.instantiate()
	root.add_child(stage)
	await process_frame
	await process_frame
	var ok := true
	for side in ["Left", "Right"]:
		var hand := stage.get_node("GXDKCharacterBody3D/XROrigin3D/%sCollisionHand" % side)
		var drawer := hand.get_node("IndexTipAttachment/XRShapeDrawer") as XRShapeDrawer
		var move := hand.get_node("GXDKDirectMovement") as GXDKDirectMovement
		print("%s: drawer source %s, move action '%s' fwd %.1f m/s rot %.0f deg/s" % [side,
			drawer._input_source.name, move.movement_action, move.forward_movement_speed, rad_to_deg(move.rotation_speed)])
		ok = ok and drawer._input_source == hand and move.movement_action == "move" \
			and move.forward_movement_speed > 0.0 and move.rotation_speed > 0.0 and move.strafe_movement_speed == 0.0
	print("label: ", stage.get_node("ResultLabel").text.replace("\n", " | "))
	print("DEMO OK" if ok else "DEMO FAIL")
	quit(0 if ok else 1)
