@tool
@icon("res://addons/xr_shape_draw/icons/shape_drawer.svg")
class_name ShapeDebugView
extends Node3D

## Shows the 2D plane representation of a match: the flattened stroke, the
## points $P compared, the best-matching template on top, and the scores.
##
## Easiest: turn on [member XRShapeDrawer.debug_view]. Or add this node
## yourself, set [member drawer] and pick a [member placement].


## Where the panel appears
enum Placement {
	BESIDE_STROKE,	## On the stroke's plane, just to the right of it
	ON_STROKE,		## On the stroke's plane, overlapping the 3D line exactly
	AT_NODE,		## At this node's transform, [member panel_size] wide
}

## Drawer to listen to (optional; you can call [method show_result] instead)
@export var drawer : XRShapeDrawer: set = set_drawer

## Where the panel appears
@export var placement : Placement = Placement.BESIDE_STROKE

## Panel width in meters for [constant AT_NODE]
@export_range(0.05, 2.0, 0.01, "suffix:m") var panel_size : float = 0.3

## Seconds before the panel hides. 0 = keep until the next result.
@export var hide_after : float = 0.0

## Texture resolution of the panel
@export_range(128, 2048, 64) var resolution : int = 512

## Show the flattened stroke as drawn
@export var show_stroke : bool = true

## Show the resampled points $P compared
@export var show_points : bool = true

## Show the best template, scaled onto the stroke
@export var show_template : bool = true

## Show names and confidences
@export var show_scores : bool = true

## Mark the sharp corners found in the drawing
@export var show_corners : bool = true

@export_group("Colors")
@export var background_color : Color = Color(0.05, 0.06, 0.08, 0.75)
@export var axis_color : Color = Color(1, 1, 1, 0.15)
@export var stroke_color : Color = Color(0.2, 0.8, 1.0)
@export var points_color : Color = Color(1, 1, 1, 0.9)
@export var accepted_color : Color = Color(0.3, 1.0, 0.4, 0.9)
@export var rejected_color : Color = Color(1.0, 0.35, 0.35, 0.9)
@export var corner_color : Color = Color(1.0, 0.65, 0.1)

## Fraction of the panel kept empty around the stroke
const MARGIN := 0.15
const MIN_STROKE_PANEL := 0.15

## The result currently shown
var result : ShapeMatchResult

var _viewport : SubViewport
var _canvas : _Canvas
var _quad : MeshInstance3D
var _material := StandardMaterial3D.new()
var _hide_timer : SceneTreeTimer


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.size = Vector2i(resolution, resolution)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport, false, Node.INTERNAL_MODE_BACK)

	_canvas = _Canvas.new()
	_canvas.view = self
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewport.add_child(_canvas)

	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_texture = _viewport.get_texture()

	_quad = MeshInstance3D.new()
	_quad.mesh = QuadMesh.new()
	_quad.material_override = _material
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.visible = false
	add_child(_quad, false, Node.INTERNAL_MODE_BACK)

	set_drawer(drawer)


func set_drawer(value : XRShapeDrawer) -> void:
	if drawer and drawer.shape_matched.is_connected(show_result):
		drawer.shape_matched.disconnect(show_result)
	drawer = value
	if drawer and is_inside_tree() and not Engine.is_editor_hint():
		drawer.shape_matched.connect(show_result)


## Display a match result.
func show_result(p_result : ShapeMatchResult) -> void:
	result = p_result
	if not _quad or not result or result.stroke_2d.size() < 2:
		return

	var lo := result.stroke_2d[0]
	var hi := result.stroke_2d[0]
	for p in result.stroke_2d:
		lo = lo.min(p)
		hi = hi.max(p)
	var center := (lo + hi) * 0.5
	var extent := maxf(hi.x - lo.x, hi.y - lo.y)

	var side : float
	if placement == Placement.AT_NODE:
		side = panel_size
		_quad.top_level = false
		_quad.transform = Transform3D.IDENTITY
		# Fit the stroke into the panel
		_canvas.px_per_meter = resolution * (1.0 - 2.0 * MARGIN) / maxf(extent, 1e-4)
	else:
		# Same scale as the world, so ON_STROKE lines up with the 3D line
		side = maxf(extent / (1.0 - 2.0 * MARGIN), MIN_STROKE_PANEL)
		_canvas.px_per_meter = resolution / side
		var b := result.plane_basis
		var origin := result.plane_origin + b.x * center.x + b.y * center.y
		if placement == Placement.BESIDE_STROKE:
			origin += b.x * (side * 1.05)
		# Sit just behind the stroke so the 3D line stays visible
		origin -= b.z * 0.005
		_quad.top_level = true
		_quad.global_transform = Transform3D(b, origin)
	_canvas.center = center

	(_quad.mesh as QuadMesh).size = Vector2(side, side)
	_viewport.size = Vector2i(resolution, resolution)
	_canvas.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_quad.visible = true

	if _hide_timer and _hide_timer.timeout.is_connected(hide_view):
		_hide_timer.timeout.disconnect(hide_view)
	_hide_timer = null
	if hide_after > 0.0 and is_inside_tree():
		_hide_timer = get_tree().create_timer(hide_after)
		_hide_timer.timeout.connect(hide_view)


## Hide the panel.
func hide_view() -> void:
	if _quad:
		_quad.visible = false


## True while the panel is showing.
func is_showing() -> bool:
	return _quad != null and _quad.visible


## The panel's texture (e.g. to show it on a 2D UI as well).
func get_texture() -> Texture2D:
	return _viewport.get_texture() if _viewport else null


class _Canvas extends Control:
	var view : ShapeDebugView
	var px_per_meter := 1.0
	var center := Vector2.ZERO

	# Plane coordinates (meters, +Y up) to pixels
	func to_px(p : Vector2) -> Vector2:
		var d := (p - center) * px_per_meter
		return size * 0.5 + Vector2(d.x, -d.y)

	func _draw() -> void:
		var r := view.result
		if not r:
			return
		var res := size.x
		var font := ThemeDB.fallback_font
		var font_size := int(res / 18.0)
		var line_w := maxf(res / 170.0, 2.0)
		var col := view.accepted_color if r.accepted else view.rejected_color

		draw_rect(Rect2(Vector2.ZERO, size), view.background_color)
		draw_rect(Rect2(Vector2.ZERO, size), Color(col, 0.6), false, line_w)

		# Axes through the stroke's centroid: the plane's right and up
		var origin := to_px(Vector2.ZERO)
		draw_line(Vector2(0, origin.y), Vector2(res, origin.y), view.axis_color, 1.0)
		draw_line(Vector2(origin.x, 0), Vector2(origin.x, res), view.axis_color, 1.0)
		draw_string(font, Vector2(origin.x + 4, font_size * 0.8), "up", HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size * 0.6), view.axis_color * 2.0)

		if view.show_template and r.template_cloud.size() > 0:
			for p in r.template_cloud:
				draw_circle(to_px(p * r.cloud_scale + r.cloud_center), line_w * 1.6, col, false, line_w * 0.6)

		if view.show_stroke:
			var pts := PackedVector2Array()
			for p in r.stroke_2d:
				pts.append(to_px(p))
			draw_polyline(pts, view.stroke_color, line_w, true)
			draw_circle(pts[0], line_w * 2.0, view.stroke_color)

		if view.show_corners:
			for c in r.corners:
				var q := to_px(c)
				var h := line_w * 2.6
				draw_rect(Rect2(q - Vector2(h, h), Vector2(h, h) * 2.0), view.corner_color, false, line_w)

		if view.show_points:
			for p in r.candidate_cloud:
				draw_circle(to_px(p * r.cloud_scale + r.cloud_center), line_w * 0.9, view.points_color)

		if view.show_scores:
			var y := font_size * 1.2
			var title := "%s  %.0f%%" % [r.shape_name if r.shape_name else "-", r.confidence]
			draw_string(font, Vector2(font_size * 0.5, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
			y += font_size * 0.9
			var sub := "%s (need %.0f%%)" % ["recognized" if r.accepted else "rejected", r.threshold]
			draw_string(font, Vector2(font_size * 0.5, y), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size * 0.6), col)
			if view.show_corners and r.template_corners.has(r.shape_name):
				y += font_size * 0.7
				var expect : Vector2i = r.template_corners[r.shape_name]
				var want := "not checked" if expect.x < 0 else (str(expect.x) if expect.x == expect.y else "%d-%d" % [expect.x, expect.y])
				draw_string(font, Vector2(font_size * 0.5, y), "corners %d (%s expects %s)" % [r.corners.size(), r.shape_name, want],
						HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size * 0.6), view.corner_color)
			# Runners-up along the bottom
			var names := r.get_ranked_names()
			var small := int(font_size * 0.6)
			var count := mini(names.size(), 5) - 1
			y = res - font_size * 0.5 - small * (count - 1)
			for i in range(1, count + 1):
				var tc : Vector2i = r.template_corners.get(names[i], Vector2i(-1, -1))
				var tag := "" if tc.x < 0 else ("  [%d]" % tc.x if tc.x == tc.y else "  [%d-%d]" % [tc.x, tc.y])
				draw_string(font, Vector2(font_size * 0.5, y), "%s %.0f%%%s" % [names[i], r.scores[names[i]], tag],
						HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.6))
				y += small
