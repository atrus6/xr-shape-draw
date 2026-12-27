class_name BuiltinShapes
extends RefCounted

## Procedurally generated shapes that ship with the plugin.
##
## The order of [constant NAMES] matches the bit flags of
## [member XRShapeDrawer.builtin_shapes].


const NAMES : PackedStringArray = [
	"circle",
	"triangle",
	"square",
	"diamond",
	"star",
	"check",
	"zigzag",
	"horizontal_line",
	"vertical_line",
	"spiral",
	"heart",
	"arrow_right",
]


## Templates for every bit set in [param flags].
static func get_templates(flags : int) -> Array[ShapeTemplate]:
	var out : Array[ShapeTemplate] = []
	for i in NAMES.size():
		if flags & (1 << i):
			out.append(ShapeTemplate.create(NAMES[i], get_points(NAMES[i])))
	return out


## Points for one built-in shape (empty if the name is unknown).
static func get_points(shape : String) -> PackedVector2Array:
	match shape:
		"circle":
			return _ellipse(1.0, 1.0, 64)
		"triangle":
			return _polyline([Vector2(0, 1), Vector2(-0.866, -0.5), Vector2(0.866, -0.5), Vector2(0, 1)])
		"square":
			return _polyline([Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
		"diamond":
			return _polyline([Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0), Vector2(0, 1)])
		"star":
			var pts : Array = []
			for k in 6:
				var a := PI / 2.0 + k * TAU * 2.0 / 5.0
				pts.append(Vector2(cos(a), sin(a)))
			return _polyline(pts)
		"check":
			return _polyline([Vector2(-1, 0), Vector2(-0.4, -0.7), Vector2(1, 1)])
		"zigzag":
			return _polyline([Vector2(-1, 0.5), Vector2(-0.5, -0.5), Vector2(0, 0.5), Vector2(0.5, -0.5), Vector2(1, 0.5)])
		"horizontal_line":
			return _polyline([Vector2(-1, 0), Vector2(1, 0)])
		"vertical_line":
			return _polyline([Vector2(0, 1), Vector2(0, -1)])
		"spiral":
			var out := PackedVector2Array()
			for k in 97:
				var t := k / 96.0
				var a := t * TAU * 2.5
				out.append(Vector2(cos(a), sin(a)) * (0.1 + 0.9 * t))
			return out
		"heart":
			var out := PackedVector2Array()
			for k in 65:
				var t := k / 64.0 * TAU
				out.append(Vector2(16.0 * pow(sin(t), 3),
					13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)))
			return out
		"arrow_right":
			return _polyline([Vector2(-1, 0), Vector2(1, 0), Vector2(0.5, 0.4), Vector2(1, 0), Vector2(0.5, -0.4)])
	return PackedVector2Array()


static func _ellipse(rx : float, ry : float, segments : int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in segments + 1:
		var a := PI / 2.0 + k * TAU / segments
		out.append(Vector2(cos(a) * rx, sin(a) * ry))
	return out


# Densify a polyline so corners don't dominate resampling
static func _polyline(corners : Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in corners.size() - 1:
		for s in 16:
			out.append(corners[k].lerp(corners[k + 1], s / 16.0))
	out.append(corners[corners.size() - 1])
	return out
