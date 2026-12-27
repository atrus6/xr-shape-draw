@tool
@icon("res://addons/xr_shape_draw/icons/shape_drawer.svg")
class_name XRShapeDrawer
extends Node3D

## Draw a line in 3D space with a VR hand and recognize the shape.
##
## Add this node below an input source: an [XRController3D], or an XR Tools 2
## [code]GXDKCollisionHand[/code] (e.g. under an [code]GXDKHandAttachment[/code]
## on the index fingertip). Hold [member draw_action] to draw; when it is
## released the stroke is projected onto its best-fit plane and matched with
## the $P point-cloud recognizer.
##
## The pen tip is this node's position plus [member tip_offset].


## Emitted when a new stroke begins
signal stroke_started

## Emitted for every point added to the stroke (world space)
signal stroke_point_added(point : Vector3)

## Emitted when the stroke ends, before matching
signal stroke_finished(points : PackedVector3Array)

## Emitted while drawing when [member track_length] is on
signal length_changed(length : float)

## Emitted when [member limit_length] is on and the limit is reached
signal length_limit_reached

## Emitted after every match attempt, accepted or not
signal shape_matched(result : ShapeMatchResult)

## Emitted when the best match reaches [member minimum_confidence]
signal shape_recognized(shape_name : String, confidence : float, result : ShapeMatchResult)

## Emitted when the best match is below [member minimum_confidence]
signal shape_rejected(result : ShapeMatchResult)


## How strokes are started and ended
enum InputMode {
	ACTION,	## Hold [member draw_action] on the input source
	MANUAL,	## Call [method start_stroke] / [method end_stroke] yourself
}

## What happens when the stroke reaches [member max_length]
enum LengthLimitMode {
	STOP_DRAWING,	## Ignore further movement until the stroke is released
	TRIM_START,		## Drop the oldest points so the line follows the hand
	FINISH_STROKE,	## End the stroke and match it immediately
}

## Built-in shapes, as bit flags (see [BuiltinShapes])
const ALL_BUILTIN_SHAPES := (1 << 12) - 1


@export var enabled : bool = true: set = set_enabled

@export_group("Input")

## How strokes are started and ended
@export var input_mode : InputMode = InputMode.ACTION

## Action held to draw (bool or float). "trigger" is the trigger on
## controllers and the index pinch with hand tracking.
@export var draw_action : String = "trigger"

## Second action that also draws, for controllers that only bind a click
## (e.g. the simple controller profile). Empty = none.
@export var alt_draw_action : String = "trigger_click"

## Value a float action must reach to count as held
@export_range(0.0, 1.0) var action_threshold : float = 0.6

## Node to read [member draw_action] from: an XRController3D, an
## GXDKCollisionHand, or anything with get_input(). Empty = nearest such
## ancestor.
@export var input_source_path : NodePath

## Also draw while the Godot InputMap action named [member draw_action] is
## held (handy for desktop testing).
@export var use_input_map : bool = false

## Pen tip offset in this node's local space
@export var tip_offset : Vector3 = Vector3.ZERO

## Minimum hand movement (meters) before a new point is recorded
@export_range(0.001, 0.1, 0.001, "suffix:m") var min_point_distance : float = 0.005

@export_group("Line")

## Show the drawn line
@export var line_visible : bool = true: set = set_line_visible

## Line color
@export var line_color : Color = Color(0.2, 0.8, 1.0): set = set_line_color

## Line thickness
@export_range(0.001, 0.1, 0.001, "suffix:m") var line_width : float = 0.01: set = set_line_width

## Optional material override (line_color is ignored when set)
@export var line_material : Material: set = set_line_material

## Seconds the line stays after the stroke ends. 0 = clear immediately,
## negative = keep until the next stroke.
@export var clear_delay : float = 1.0

## Tint the finished line with the match result
@export var show_result_color : bool = true

## Line color when a shape is recognized
@export var recognized_color : Color = Color(0.3, 1.0, 0.4)

## Line color when no shape is recognized
@export var rejected_color : Color = Color(1.0, 0.3, 0.3)

@export_group("Length")

## Track the stroke length and emit [signal length_changed]
@export var track_length : bool = true

## Limit how long a stroke can be
@export var limit_length : bool = false

## Maximum stroke length when [member limit_length] is on
@export_range(0.05, 20.0, 0.01, "or_greater", "suffix:m") var max_length : float = 3.0

## What to do when the limit is reached
@export var length_limit_mode : LengthLimitMode = LengthLimitMode.STOP_DRAWING

@export_group("Shape Matching")

## Match shapes when a stroke ends
@export var shape_matching_enabled : bool = true

const DEFAULT_SHAPE_FOLDER := "res://shapes"
## Shapes shipped with the addon, used while res://shapes doesn't exist.
const EXAMPLE_SHAPE_FOLDER := "res://addons/xr_shape_draw/example_shapes"

## Folder of .svg files to match against (subfolders included). Each file's
## name is the shape name: "res://shapes/lightning.svg" -> "lightning".
## user:// folders work too, for shapes added at runtime.
@export_dir var shape_folder : String = DEFAULT_SHAPE_FOLDER: set = set_shape_folder

## Minimum confidence (percent) for a shape to be recognized
@export_range(0.0, 100.0, 0.5, "suffix:%") var minimum_confidence : float = 65.0

## Built-in shapes to match in addition to the folder
@export_flags("Circle", "Triangle", "Square", "Diamond", "Star", "Check",
		"Zigzag", "Horizontal Line", "Vertical Line", "Spiral", "Heart",
		"Arrow Right") var builtin_shapes : int = 0

## Extra shapes added in the Inspector or from code
@export var custom_shapes : Array[ShapeTemplate] = []

## Strokes shorter than this (meters) are ignored
@export_range(0.0, 1.0, 0.01, "suffix:m") var min_stroke_length : float = 0.05

## Points dropped from the start of each stroke before matching, to remove
## the little tail made while the trigger/pinch engages. Points are
## [member min_point_distance] apart, so 4 is about 2 cm. The drawn line is
## not trimmed.
@export_range(0, 20) var trim_start_points : int = 4

## Match on a worker thread so releasing a stroke never drops a frame.
## When on, [method end_stroke] returns null and results arrive by signal.
@export var match_in_background : bool = true

@export_subgroup("Tuning")

## Average point distance that maps to 0% confidence. Lower = stricter.
@export_range(0.05, 1.0, 0.01) var distance_tolerance : float = 0.25

## Shapes still match when drawn tilted by up to about this many degrees
## (each template is also tried rotated by +/- this amount). 0 = off.
@export_range(0.0, 30.0, 0.5, "suffix:°") var rotation_tolerance : float = 10.0

## How much sharp corners vs. smooth curves matter (helps tell a square
## from a circle). 0 = classic $P.
@export_range(0.0, 2.0, 0.05) var corner_sensitivity : float = 0.5

## Confidence lost per sharp corner of difference between the drawing and a
## shape (e.g. a circle has 0, a diamond 4). 0 = off (plain $P).
@export_range(0.0, 0.5, 0.01) var corner_weight : float = 0.15

## Corners of difference allowed for free (hand wobble can add or hide one)
@export_range(0.0, 3.0, 0.5) var corner_tolerance : float = 1.0


@export_group("Debug")

## Show a panel with the 2D plane representation of each match: the
## flattened stroke, the points compared, the matched template and scores.
@export var debug_view : bool = false: set = set_debug_view

## Where the debug panel appears
@export var debug_view_placement : ShapeDebugView.Placement = ShapeDebugView.Placement.BESIDE_STROKE:
	set(value):
		debug_view_placement = value
		if _debug_view:
			_debug_view.placement = value


## Length of the current (or last) stroke, in meters
var current_length : float = 0.0

## True while a stroke is being drawn
var is_drawing : bool = false

## Result of the last match (null if none yet)
var last_result : ShapeMatchResult

var _points := PackedVector3Array()
var _last_stroke := PackedVector3Array()
var _limit_hit := false
var _wait_for_release := false
var _input_source : Node
var _line : MeshInstance3D
var _mesh := ImmediateMesh.new()
var _default_material := StandardMaterial3D.new()
var _clear_timer : SceneTreeTimer
var _task_id := -1
var _debug_view : ShapeDebugView
var _folder_shapes : Array[ShapeTemplate] = []
var _folder_loaded := false
var _task_result : ShapeMatchResult


func _ready() -> void:
	_default_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_default_material.albedo_color = line_color
	_default_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	_line = MeshInstance3D.new()
	_line.name = "StrokeLine"
	_line.top_level = true
	_line.mesh = _mesh
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line.visible = line_visible
	add_child(_line, false, Node.INTERNAL_MODE_BACK)
	_line.global_transform = Transform3D.IDENTITY
	_apply_material()

	if Engine.is_editor_hint():
		set_process(false)
		return

	_input_source = _find_input_source()
	_ensure_folder_loaded()
	set_debug_view(debug_view)


func _get_configuration_warnings() -> PackedStringArray:
	var w := PackedStringArray()
	if input_mode == InputMode.ACTION and not use_input_map and not _find_input_source():
		w.append("Place below an XRController3D or GXDKCollisionHand, or set input_source_path.")
	return w


func _exit_tree() -> void:
	_finish_background_match()


func _process(_delta : float) -> void:
	if _task_id >= 0 and WorkerThreadPool.is_task_completed(_task_id):
		_finish_background_match()

	if not enabled:
		return

	if input_mode == InputMode.ACTION:
		var held := _is_action_held()
		if not held:
			_wait_for_release = false
		if held and not is_drawing and not _wait_for_release:
			start_stroke()
		elif not held and is_drawing:
			end_stroke()

	if is_drawing:
		_add_point(get_tip_position())


## World-space position of the pen tip.
func get_tip_position() -> Vector3:
	return global_transform * tip_offset


## Begin a new stroke at the pen tip.
func start_stroke() -> void:
	if is_drawing:
		return
	_cancel_clear_timer()
	is_drawing = true
	_limit_hit = false
	_points.clear()
	current_length = 0.0
	_set_mesh_color(line_color)
	stroke_started.emit()
	_add_point(get_tip_position(), true)


## End the stroke and, if enabled, match it. Returns the match result, or
## null if nothing was matched or [member match_in_background] is on.
func end_stroke() -> ShapeMatchResult:
	if not is_drawing:
		return null
	is_drawing = false
	_last_stroke = _points.duplicate()
	stroke_finished.emit(_last_stroke)

	var result : ShapeMatchResult = null
	if shape_matching_enabled and current_length >= min_stroke_length:
		if match_in_background:
			_start_background_match(get_matching_points(_last_stroke))
		else:
			result = recognize(get_matching_points(_last_stroke))
			_emit_result(result)

	if clear_delay == 0.0:
		clear_line()
	elif clear_delay > 0.0:
		_clear_timer = get_tree().create_timer(clear_delay)
		_clear_timer.timeout.connect(clear_line)
	return result


## Abandon the current stroke without matching.
func cancel_stroke() -> void:
	is_drawing = false
	clear_line()


## Remove the visible line.
func clear_line() -> void:
	_cancel_clear_timer()
	if not is_drawing:
		_points.clear()
	_mesh.clear_surfaces()


## Points of the current stroke (or the last one), world space.
func get_points() -> PackedVector3Array:
	return _points if is_drawing else _last_stroke


## Match any 3D stroke against the enabled shapes (on the calling thread).
func recognize(points : PackedVector3Array) -> ShapeMatchResult:
	@warning_ignore("shadowed_variable_base_class")
	var basis := get_projection_basis(points)
	var flat := StrokeProjector.project_onto(points, basis)
	var result := _build_recognizer().recognize(flat)
	_complete_result(result, flat, points, basis)
	return result


## The part of a stroke that is matched: [param points] without the first
## [member trim_start_points] (at least 2 points are always kept).
func get_matching_points(points : PackedVector3Array) -> PackedVector3Array:
	var trim := mini(trim_start_points, points.size() - 2)
	return points.slice(trim) if trim > 0 else points


## Flatten a 3D stroke to 2D as seen from the current camera.
func project_stroke(points : PackedVector3Array) -> PackedVector2Array:
	return StrokeProjector.project_onto(points, get_projection_basis(points))


## The plane a stroke is flattened onto, as seen from the current camera.
func get_projection_basis(points : PackedVector3Array) -> Basis:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam:
		return StrokeProjector.get_plane_basis(points, StrokeProjector.get_centroid(points) + Vector3.BACK)
	return StrokeProjector.get_plane_basis(points, cam.global_position, cam.global_basis.y, -cam.global_basis.z)


## Add (or extend) a custom shape from 2D points (+Y up).
func add_shape(shape_name : String, points : PackedVector2Array) -> ShapeTemplate:
	var t := ShapeTemplate.create(shape_name, points)
	custom_shapes.append(t)
	return t


## Add a shape template resource.
func add_shape_template(template : ShapeTemplate) -> void:
	if not custom_shapes.has(template):
		custom_shapes.append(template)


## Record the last stroke as a new custom shape. Returns null if there is none.
func add_shape_from_last_stroke(shape_name : String) -> ShapeTemplate:
	if _last_stroke.size() < 2:
		return null
	return add_shape(shape_name, project_stroke(get_matching_points(_last_stroke)))


## Re-scan [member shape_folder], e.g. after adding SVGs at runtime.
func reload_shapes() -> void:
	var folder := shape_folder
	# Fall back to the bundled examples until the project has its own shapes.
	if folder == DEFAULT_SHAPE_FOLDER and not DirAccess.dir_exists_absolute(folder):
		folder = EXAMPLE_SHAPE_FOLDER
	_folder_shapes = SvgShapeLoader.load_folder(folder)
	_folder_loaded = true


## Shapes loaded from [member shape_folder].
func get_folder_shapes() -> Array[ShapeTemplate]:
	_ensure_folder_loaded()
	return _folder_shapes


## Stop matching a shape: removes custom and folder shapes (until
## [method reload_shapes]) and disables built-ins.
func remove_shape(shape_name : String) -> void:
	_ensure_folder_loaded()
	for list in [custom_shapes, _folder_shapes]:
		for i in range(list.size() - 1, -1, -1):
			if list[i] and list[i].shape_name == shape_name:
				list.remove_at(i)
	var idx := BuiltinShapes.NAMES.find(shape_name)
	if idx >= 0:
		builtin_shapes &= ~(1 << idx)


## Turn matching for a shape on or off without removing it.
func set_shape_enabled(shape_name : String, value : bool) -> void:
	_ensure_folder_loaded()
	for t in custom_shapes + _folder_shapes:
		if t and t.shape_name == shape_name:
			t.enabled = value
	var idx := BuiltinShapes.NAMES.find(shape_name)
	if idx >= 0:
		if value:
			builtin_shapes |= 1 << idx
		else:
			builtin_shapes &= ~(1 << idx)


## Names of all shapes that will currently be matched.
func get_shape_names() -> PackedStringArray:
	return _build_recognizer().get_template_names()


func set_debug_view(value : bool) -> void:
	debug_view = value
	if not is_inside_tree() or Engine.is_editor_hint():
		return
	if debug_view and not _debug_view:
		_debug_view = ShapeDebugView.new()
		_debug_view.name = "DebugView"
		_debug_view.placement = debug_view_placement
		add_child(_debug_view, false, Node.INTERNAL_MODE_BACK)
		if last_result:
			_debug_view.show_result(last_result)
	elif not debug_view and _debug_view:
		_debug_view.queue_free()
		_debug_view = null


## The debug panel, if [member debug_view] is on.
func get_debug_view() -> ShapeDebugView:
	return _debug_view


func set_shape_folder(value : String) -> void:
	shape_folder = value
	_folder_loaded = false


func set_enabled(value : bool) -> void:
	enabled = value
	if not enabled and is_drawing:
		cancel_stroke()


func set_line_visible(value : bool) -> void:
	line_visible = value
	if _line:
		_line.visible = value


func set_line_color(value : Color) -> void:
	line_color = value
	_set_mesh_color(value)


func set_line_width(value : float) -> void:
	line_width = value
	_rebuild_mesh()


func set_line_material(value : Material) -> void:
	line_material = value
	_apply_material()


func _find_input_source() -> Node:
	if input_source_path:
		return get_node_or_null(input_source_path)
	var p := get_parent()
	while p:
		if p is XRController3D or p.has_method("get_input"):
			return p
		p = p.get_parent()
	return null


func _is_action_held() -> bool:
	for action in [draw_action, alt_draw_action]:
		if action.is_empty():
			continue
		if use_input_map and InputMap.has_action(action) and Input.is_action_pressed(action):
			return true
		if _is_source_action_held(action):
			return true
	return false


func _is_source_action_held(action : String) -> bool:
	if not _input_source:
		return false
	if _input_source.has_method("get_has_tracking_data") and not _input_source.get_has_tracking_data():
		return false
	var v = _input_source.get_input(action)
	if v is bool:
		return v
	if v is float:
		return v >= action_threshold
	return false


func _add_point(p : Vector3, force := false) -> void:
	if _limit_hit:
		return
	if not force and not _points.is_empty() and p.distance_to(_points[_points.size() - 1]) < min_point_distance:
		return

	var step := 0.0 if _points.is_empty() else p.distance_to(_points[_points.size() - 1])

	if limit_length and current_length + step > max_length:
		match length_limit_mode:
			LengthLimitMode.STOP_DRAWING:
				_limit_hit = true
				length_limit_reached.emit()
				return
			LengthLimitMode.FINISH_STROKE:
				_limit_hit = true
				_wait_for_release = input_mode == InputMode.ACTION
				length_limit_reached.emit()
				end_stroke.call_deferred()
				return
			LengthLimitMode.TRIM_START:
				_points.append(p)
				current_length += step
				while _points.size() > 2 and current_length > max_length:
					current_length -= _points[0].distance_to(_points[1])
					_points.remove_at(0)
				_after_point_added(p)
				return

	_points.append(p)
	current_length += step
	_after_point_added(p)


func _after_point_added(p : Vector3) -> void:
	stroke_point_added.emit(p)
	if track_length:
		length_changed.emit(current_length)
	_rebuild_mesh()


func _start_background_match(points : PackedVector3Array) -> void:
	_finish_background_match()
	@warning_ignore("shadowed_variable_base_class")
	var basis := get_projection_basis(points)
	var flat := StrokeProjector.project_onto(points, basis)
	var recognizer := _build_recognizer()
	_task_result = ShapeMatchResult.new()
	_task_result.stroke_2d = flat
	_task_result.stroke_3d = points
	_task_result.plane_basis = basis
	var out := _task_result
	_task_id = WorkerThreadPool.add_task(func():
		out.copy_match_from(recognizer.recognize(flat)))


func _finish_background_match() -> void:
	if _task_id < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task_id)
	_task_id = -1
	var result := _task_result
	_task_result = null
	_complete_result(result, result.stroke_2d, result.stroke_3d, result.plane_basis)
	if is_inside_tree():
		_emit_result(result)


@warning_ignore("shadowed_variable_base_class")
func _complete_result(result : ShapeMatchResult, flat : PackedVector2Array, points : PackedVector3Array, basis : Basis) -> void:
	result.stroke_2d = flat
	result.stroke_3d = points
	result.plane_basis = basis
	result.plane_origin = StrokeProjector.get_centroid(points)
	result.threshold = minimum_confidence
	result.accepted = result.shape_name != "" and result.confidence >= minimum_confidence
	last_result = result


func _emit_result(result : ShapeMatchResult) -> void:
	if show_result_color and not is_drawing:
		_set_mesh_color(recognized_color if result.accepted else rejected_color)
	if _debug_view:
		_debug_view.show_result(result)
	shape_matched.emit(result)
	if result.accepted:
		shape_recognized.emit(result.shape_name, result.confidence, result)
	else:
		shape_rejected.emit(result)


# A fresh recognizer per match keeps it in sync with the exported settings
# and safe to hand to a worker thread. Building it is cheap.
func _build_recognizer() -> PointCloudRecognizer:
	var r := PointCloudRecognizer.new()
	r.distance_tolerance = distance_tolerance
	r.rotation_tolerance = rotation_tolerance
	r.turning_angle_weight = corner_sensitivity
	r.corner_weight = corner_weight
	r.corner_tolerance = corner_tolerance
	for t in BuiltinShapes.get_templates(builtin_shapes):
		r.add_template(t.shape_name, t.points)
	_ensure_folder_loaded()
	for t in _folder_shapes + custom_shapes:
		if t and t.enabled:
			r.add_template_strokes(t.shape_name, t.get_strokes())
	return r


func _ensure_folder_loaded() -> void:
	if not _folder_loaded:
		reload_shapes()


func _cancel_clear_timer() -> void:
	if _clear_timer and _clear_timer.timeout.is_connected(clear_line):
		_clear_timer.timeout.disconnect(clear_line)
	_clear_timer = null


func _apply_material() -> void:
	if _line:
		_line.material_override = line_material if line_material else _default_material


func _set_mesh_color(c : Color) -> void:
	_default_material.albedo_color = c


# Build a tube along the stroke
func _rebuild_mesh() -> void:
	if not _mesh:
		return
	_mesh.clear_surfaces()
	var pts := _points if is_drawing or not _points.is_empty() else _last_stroke
	if pts.size() < 2:
		return

	const SIDES := 6
	var radius := line_width * 0.5
	var rings : Array[PackedVector3Array] = []
	var normals : Array[PackedVector3Array] = []
	var n := Vector3.ZERO
	for i in pts.size():
		var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])
		if t.length_squared() < 1e-12:
			t = Vector3.FORWARD
		t = t.normalized()
		if i == 0:
			n = t.cross(Vector3.UP)
			if n.length_squared() < 1e-6:
				n = t.cross(Vector3.RIGHT)
		# Parallel transport keeps the tube from twisting
		n = (n - t * n.dot(t))
		if n.length_squared() < 1e-12:
			n = t.cross(Vector3.RIGHT)
		n = n.normalized()
		var b := t.cross(n)
		var ring := PackedVector3Array()
		var ring_n := PackedVector3Array()
		for s in SIDES:
			var a := TAU * s / SIDES
			var dir := n * cos(a) + b * sin(a)
			ring.append(pts[i] + dir * radius)
			ring_n.append(dir)
		rings.append(ring)
		normals.append(ring_n)

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		for s in SIDES:
			var s2 := (s + 1) % SIDES
			for v in [[i, s], [i + 1, s], [i + 1, s2], [i, s], [i + 1, s2], [i, s2]]:
				_mesh.surface_set_normal(normals[v[0]][v[1]])
				_mesh.surface_add_vertex(rings[v[0]][v[1]])
	_mesh.surface_end()
