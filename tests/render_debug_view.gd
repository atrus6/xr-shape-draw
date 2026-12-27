extends SceneTree

# Renders the debug view to PNGs (needs a display, not --headless):
# godot --path . --xr-mode off -s res://tests/render_debug_view.gd -- <out_dir>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir : String = args[0] if args.size() > 0 else "user://"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.27, 0.3)
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0.15, 1.6, 0.25)
	cam.current = true

	var pen := Node3D.new()
	root.add_child(pen)
	var drawer := XRShapeDrawer.new()
	drawer.input_mode = XRShapeDrawer.InputMode.MANUAL
	drawer.match_in_background = false
	drawer.clear_delay = -1.0
	drawer.debug_view = true
	pen.add_child(drawer)
	await process_frame

	# A sloppy diamond on a plane tilted toward the viewer
	var tilt := Basis.from_euler(Vector3(deg_to_rad(-25), deg_to_rad(20), deg_to_rad(6)))
	var shape := SloppyShapes.new(5).diamond()
	for k in shape.size():
		shape[k] *= 0.6
	pen.global_position = Vector3(0, 1.5, -0.5) + tilt * Vector3(shape[0].x, shape[0].y, 0) * 0.15
	drawer.start_stroke()
	for k in shape.size():
		var p := shape[k] + Vector2(sin(k * 0.4), cos(k * 0.3)) * 0.05
		pen.global_position = Vector3(0, 1.5, -0.5) + tilt * Vector3(p.x, p.y, 0) * 0.15
		await process_frame
	var res := drawer.end_stroke()
	print("result: ", res)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	drawer.get_debug_view().get_texture().get_image().save_png(out_dir.path_join("debug_panel.png"))
	root.get_texture().get_image().save_png(out_dir.path_join("scene.png"))
	print("saved to ", out_dir)
	quit()
