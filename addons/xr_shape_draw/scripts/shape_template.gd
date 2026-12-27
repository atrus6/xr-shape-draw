@tool
class_name ShapeTemplate
extends Resource

## A named 2D shape the drawer can recognize.
##
## Points are in any units with +Y up, as seen by the person drawing. Create
## them in code, load them from SVG files with [SvgShapeLoader], or record
## them in VR with [method XRShapeDrawer.add_shape_from_last_stroke].


## Name reported when this shape is matched
@export var shape_name : String = "shape"

## Turn matching for this shape on or off
@export var enabled : bool = true

## The shape's outline, +Y up (single stroke)
@export var points : PackedVector2Array = PackedVector2Array()

## Separate strokes, used instead of [member points] when not empty (e.g. an
## SVG with several paths). Gaps between strokes are not treated as lines.
@export var strokes : Array[PackedVector2Array] = []

## File this template was loaded from, if any
@export var source_path : String = ""


## The strokes to match against.
func get_strokes() -> Array[PackedVector2Array]:
	if not strokes.is_empty():
		return strokes
	var out : Array[PackedVector2Array] = [points]
	return out


static func create(p_name : String, p_points : PackedVector2Array) -> ShapeTemplate:
	var t := ShapeTemplate.new()
	t.shape_name = p_name
	t.points = p_points
	return t


static func create_from_strokes(p_name : String, p_strokes : Array[PackedVector2Array]) -> ShapeTemplate:
	var t := ShapeTemplate.new()
	t.shape_name = p_name
	if p_strokes.size() == 1:
		t.points = p_strokes[0]
	else:
		t.strokes = p_strokes
	return t
