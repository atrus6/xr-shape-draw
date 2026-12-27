class_name ShapeMatchResult
extends RefCounted

## Result of matching a stroke against the shape templates.


## Name of the best matching template ("" if there were no templates)
var shape_name : String = ""

## Confidence of the best match, as a percent (0 - 100)
var confidence : float = 0.0

## True if [member confidence] reached the drawer's minimum threshold
var accepted : bool = false

## Confidence (percent) for every template name
var scores : Dictionary = {}

## The 2D (projected) stroke that was matched
var stroke_2d : PackedVector2Array = PackedVector2Array()

## The original 3D stroke in world space
var stroke_3d : PackedVector3Array = PackedVector3Array()

## Minimum confidence that was required
var threshold : float = 0.0

## Projection plane: [member stroke_2d] point p is at
## plane_origin + plane_basis.x * p.x + plane_basis.y * p.y in world space.
var plane_origin : Vector3 = Vector3.ZERO

## Projection plane axes (x = right, y = up, z = normal toward the viewer)
var plane_basis : Basis = Basis.IDENTITY

## The drawing as $P compared it: resampled and normalized
var candidate_cloud : PackedVector2Array = PackedVector2Array()

## The best-matching template cloud (normalized, rotation variant that won)
var template_cloud : PackedVector2Array = PackedVector2Array()

## Map normalized clouds back to [member stroke_2d] space:
## p * cloud_scale + cloud_center
var cloud_scale : float = 1.0

## See [member cloud_scale]
var cloud_center : Vector2 = Vector2.ZERO

## Sharp corners found in the drawing (positions in [member stroke_2d] space)
var corners : PackedVector2Array = PackedVector2Array()

## Expected corner range (Vector2i min, max) of each template's best match
## (x = -1: not checked)
var template_corners : Dictionary = {}


## Confidence as a fraction, 0.0 - 1.0
func get_ratio() -> float:
	return confidence / 100.0


## Template names sorted from most to least confident.
func get_ranked_names() -> PackedStringArray:
	var names := scores.keys()
	names.sort_custom(func(a, b): return scores[a] > scores[b])
	return PackedStringArray(names)


## Copy the matching output (not the stroke or plane) from another result.
func copy_match_from(other : ShapeMatchResult) -> void:
	scores = other.scores
	candidate_cloud = other.candidate_cloud
	template_cloud = other.template_cloud
	cloud_scale = other.cloud_scale
	cloud_center = other.cloud_center
	corners = other.corners
	template_corners = other.template_corners
	finalize()


## Pick the best entry from [member scores].
func finalize() -> void:
	shape_name = ""
	confidence = 0.0
	for n in scores:
		if shape_name == "" or scores[n] > confidence:
			shape_name = n
			confidence = scores[n]


func _to_string() -> String:
	return "%s (%.1f%%%s)" % [shape_name, confidence, "" if accepted else ", rejected"]
