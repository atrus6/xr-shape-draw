extends GXDKStageBase

## Demo: pull either trigger (or pinch, with hand tracking) to draw with that
## index finger. Thumbsticks: up/down moves forward/backward, left/right
## rotates. The label shows the recognized shape and its confidence.

@onready var _drawers : Array[XRShapeDrawer] = [
	$GXDKCharacterBody3D/XROrigin3D/LeftCollisionHand/IndexTipAttachment/XRShapeDrawer,
	$GXDKCharacterBody3D/XROrigin3D/RightCollisionHand/IndexTipAttachment/XRShapeDrawer,
]
@onready var _drawer : XRShapeDrawer = _drawers[1]
@onready var _label : Label3D = $ResultLabel


func _ready() -> void:
	super()
	for drawer in _drawers:
		drawer.stroke_started.connect(_on_stroke_started)
		drawer.length_changed.connect(_on_length_changed)
		drawer.shape_recognized.connect(_on_shape_recognized)
		drawer.shape_rejected.connect(_on_shape_rejected)
	_label.text = "Pull a trigger to draw a shape:\n%s" % ", ".join(_drawer.get_shape_names())


func _on_stroke_started() -> void:
	_label.modulate = Color.WHITE
	_label.text = "Drawing..."


func _on_length_changed(length : float) -> void:
	_label.text = "Drawing... %.2f m" % length


func _on_shape_recognized(shape_name : String, confidence : float, _result : ShapeMatchResult) -> void:
	_label.modulate = _drawer.recognized_color
	_label.text = "%s\n%.0f%%" % [shape_name.capitalize(), confidence]


func _on_shape_rejected(result : ShapeMatchResult) -> void:
	_label.modulate = _drawer.rejected_color
	_label.text = "No match\n(closest: %s %.0f%%, need %.0f%%)" % [
		result.shape_name.capitalize(), result.confidence, _drawer.minimum_confidence]
