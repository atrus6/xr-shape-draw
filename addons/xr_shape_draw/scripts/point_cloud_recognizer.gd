class_name PointCloudRecognizer
extends RefCounted

## $P Point-Cloud Recognizer
##
## Implementation of the $P recognizer (Vatavu, Anthony & Wobbrock, 2012).
## Gestures are treated as unordered clouds of points, so the direction and
## starting point of a stroke do not matter. Matching is invariant to
## position and scale but NOT to rotation, so "square" and "diamond" can be
## told apart.
##
## Templates and candidates are 2D. Use [StrokeProjector] to flatten a 3D
## stroke first.
##
## On top of $P, the number of sharp corners in the drawing is compared with
## each template's (see [CornerDetector]). Each template gets an expected
## range, found by also counting corners on a few wobbly copies of it:
## polygons are stable (a diamond is always 4), but tight curves like a
## spiral's centre turn hand wobble into extra corners. Each corner outside
## the range, beyond [member corner_tolerance], lowers that template's
## confidence by [member corner_weight]. This separates
## shapes $P finds similar, such as a circle (0 corners) and a diamond (4).
##
## Optionally, each point also carries its turning angle (as in $P+,
## Vatavu 2017). This tells sharp corners from smooth curves, which plain $P
## struggles with (e.g. a sloppy square vs. a circle). Set
## [member turning_angle_weight] to 0 for classic $P.


## Number of points every cloud is resampled to
const NUM_POINTS := 32

# Sum of the $P weights (1 - k/n for k in 0..n-1), used to turn the weighted
# cloud distance into an average per-point distance.
const _WEIGHT_SUM := (NUM_POINTS + 1) / 2.0


## Average per-point distance (in unit-scaled space) that maps to 0%
## confidence. Lower values make the recognizer stricter.
var distance_tolerance : float = 0.25

## Weight of the turning-angle feature. 0 = classic $P. Takes effect for
## templates added after it is changed.
var turning_angle_weight : float = 0.5

## Each template is also stored rotated by +/- this many degrees, so slightly
## tilted drawings still match. 0 disables. Takes effect for templates added
## after it is changed.
var rotation_tolerance : float = 10.0

## Confidence lost per corner of difference between drawing and template
## (0.15 = 15% of the score per corner). 0 disables the corner check.
## Templates with several strokes are not corner-checked.
var corner_weight : float = 0.15

## Corners outside the expected range that cost nothing
var corner_tolerance : float = 1.0

## Wobbly copies per template used to find its expected corner range
const CORNER_PROBES := 8

# name -> Array[PackedVector3Array] (normalized clouds; z = weighted angle)
var _templates : Dictionary = {}

# name -> Array[Vector2i], expected corner range per cloud in _templates
# (x = min, y = max; x < 0 = don't check)
var _template_corners : Dictionary = {}


## Add a single-stroke template. Several templates may share a name; the
## best one wins.
func add_template(template_name : String, points : PackedVector2Array) -> bool:
	var strokes : Array[PackedVector2Array] = [points]
	return add_template_strokes(template_name, strokes)


## Add a template made of several strokes. As in $P, the gaps between strokes
## are not part of the shape.
func add_template_strokes(template_name : String, strokes : Array[PackedVector2Array]) -> bool:
	var count := 0
	for s in strokes:
		count += s.size()
	if count < 2:
		push_warning("PointCloudRecognizer: template '%s' needs at least 2 points" % template_name)
		return false
	if not _templates.has(template_name):
		_templates[template_name] = []
		_template_corners[template_name] = []
	var corners := corner_range(strokes[0]) if strokes.size() == 1 else Vector2i(-1, -1)
	_templates[template_name].append(normalize_strokes(strokes, turning_angle_weight))
	_template_corners[template_name].append(corners)
	if rotation_tolerance > 0.0:
		for direction : float in [-1.0, 1.0]:
			var angle := deg_to_rad(rotation_tolerance) * direction
			var rotated : Array[PackedVector2Array] = []
			for s in strokes:
				var r := PackedVector2Array()
				for p in s:
					r.append(p.rotated(angle))
				rotated.append(r)
			_templates[template_name].append(normalize_strokes(rotated, turning_angle_weight))
			_template_corners[template_name].append(corners)
	return true


## Remove every template with the given name.
func remove_template(template_name : String) -> void:
	_templates.erase(template_name)
	_template_corners.erase(template_name)


## Remove all templates.
func clear_templates() -> void:
	_templates.clear()
	_template_corners.clear()


## Return true if a template with this name exists.
func has_template(template_name : String) -> bool:
	return _templates.has(template_name)


## Names of all templates.
func get_template_names() -> PackedStringArray:
	return PackedStringArray(_templates.keys())


## Match a stroke against all templates.
func recognize(points : PackedVector2Array) -> ShapeMatchResult:
	var result := ShapeMatchResult.new()
	if points.size() < 2 or _templates.is_empty():
		return result

	var candidate := normalize(points, turning_angle_weight)
	if corner_weight > 0.0:
		result.corners = CornerDetector.find_corners(points)

	var overall := 0.0
	var best_cloud := PackedVector3Array()
	for template_name in _templates:
		var clouds : Array = _templates[template_name]
		var counts : Array = _template_corners[template_name]
		var best := 0.0
		result.template_corners[template_name] = counts[0]
		for j in clouds.size():
			var factor := corner_factor(result.corners.size(), counts[j])
			if factor <= 0.0:
				continue
			# Only finish matching if this cloud could beat the best score
			var limit := _WEIGHT_SUM * distance_tolerance * (1.0 - best / (100.0 * factor))
			var d := _greedy_cloud_match(candidate, clouds[j], limit)
			if d >= limit:
				continue
			var score := distance_to_confidence(d) * factor
			if score > best:
				best = score
				result.template_corners[template_name] = counts[j]
				if score > overall:
					overall = score
					best_cloud = clouds[j]
		result.scores[template_name] = best

	result.finalize()

	# Debug data: the clouds as $P compared them, and how to map them back
	result.candidate_cloud = _to_2d(candidate)
	result.template_cloud = _to_2d(best_cloud)
	var strokes : Array[PackedVector2Array] = [points]
	var resampled : PackedVector2Array = _resample(strokes, NUM_POINTS)[0]
	var lo := resampled[0]
	var hi := resampled[0]
	var mean := Vector2.ZERO
	for p in resampled:
		lo = lo.min(p)
		hi = hi.max(p)
		mean += p
	result.cloud_center = mean / resampled.size()
	result.cloud_scale = maxf(maxf(hi.x - lo.x, hi.y - lo.y), 1e-6)
	return result


static func _to_2d(cloud : PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(cloud.size())
	for k in cloud.size():
		out[k] = Vector2(cloud[k].x, cloud[k].y)
	return out


## Score multiplier for a drawing with [param drawn] corners against a
## template expecting [param expected].x to .y corners (x < 0 = not checked).
func corner_factor(drawn : int, expected : Vector2i) -> float:
	if corner_weight <= 0.0 or expected.x < 0:
		return 1.0
	var outside := maxi(0, maxi(expected.x - drawn, drawn - expected.y))
	var diff := maxf(0.0, outside - corner_tolerance)
	return maxf(0.0, 1.0 - corner_weight * diff)


## Expected corner range of a template: its own count, widened by the counts
## of a few copies with a hand-like wobble (deterministic).
static func corner_range(points : PackedVector2Array) -> Vector2i:
	var count := CornerDetector.find_corners(points).size()
	var lo := count
	var hi := count
	if points.size() < 3:
		return Vector2i(lo, hi)
	var bmin := points[0]
	var bmax := points[0]
	for p in points:
		bmin = bmin.min(p)
		bmax = bmax.max(p)
	var size := maxf(bmax.x - bmin.x, bmax.y - bmin.y)
	# Wobble along the path (by distance, so dense curves aren't favoured)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for probe in CORNER_PROBES:
		var phase := rng.randf() * TAU
		var wobbly := PackedVector2Array()
		var walked := 0.0
		for k in points.size():
			if k > 0:
				walked += points[k - 1].distance_to(points[k])
			var t := walked / size
			wobbly.append(points[k] + Vector2(sin(t * 12.0 + phase), cos(t * 9.0 + phase)) * size * 0.02)
		var c := CornerDetector.find_corners(wobbly).size()
		lo = mini(lo, c)
		hi = maxi(hi, c)
	return Vector2i(lo, hi)


## Convert a $P cloud distance to a percent confidence (0 - 100).
func distance_to_confidence(distance : float) -> float:
	var average := distance / _WEIGHT_SUM
	return clampf(1.0 - average / distance_tolerance, 0.0, 1.0) * 100.0


## Resample, scale and translate a stroke into $P normalized form. The z of
## each point is its turning angle (0..1) times [param angle_weight].
static func normalize(points : PackedVector2Array, angle_weight : float = 0.0) -> PackedVector3Array:
	var strokes : Array[PackedVector2Array] = [points]
	return normalize_strokes(strokes, angle_weight)


## [method normalize] for several strokes.
static func normalize_strokes(strokes : Array[PackedVector2Array], angle_weight : float = 0.0) -> PackedVector3Array:
	var resampled := _resample(strokes, NUM_POINTS)
	var pts : PackedVector2Array = resampled[0]
	var ids : PackedInt32Array = resampled[1]
	pts = _scale(pts)
	pts = _translate_to_origin(pts)
	var out := PackedVector3Array()
	out.resize(pts.size())
	for k in pts.size():
		var angle := 0.0
		if angle_weight > 0.0 and k > 0 and k < pts.size() - 1 \
				and ids[k - 1] == ids[k] and ids[k + 1] == ids[k]:
			var a := pts[k] - pts[k - 1]
			var b := pts[k + 1] - pts[k]
			if not a.is_zero_approx() and not b.is_zero_approx():
				angle = absf(a.angle_to(b)) / PI
		out[k] = Vector3(pts[k].x, pts[k].y, angle * angle_weight)
	return out


static func _greedy_cloud_match(a : PackedVector3Array, b : PackedVector3Array, best : float = INF) -> float:
	var n := a.size()
	var step := int(floor(pow(n, 0.5)))
	for i in range(0, n, step):
		best = minf(best, _cloud_distance(a, b, i, best))
		best = minf(best, _cloud_distance(b, a, i, best))
	return best


static func _cloud_distance(a : PackedVector3Array, b : PackedVector3Array, start : int, limit : float = INF) -> float:
	var n := a.size()
	var matched := PackedByteArray()
	matched.resize(n)
	var sum := 0.0
	var i := start
	while true:
		var min_d := INF
		var index := -1
		for j in n:
			if matched[j]:
				continue
			var d := a[i].distance_to(b[j])
			if d < min_d:
				min_d = d
				index = j
		matched[index] = 1
		var weight := 1.0 - float((i - start + n) % n) / n
		sum += weight * min_d
		if sum >= limit:
			break
		i = (i + 1) % n
		if i == start:
			break
	return sum


# $P resampling across strokes: n points evenly spaced along the strokes,
# never along the gaps between them. Returns [points, stroke id per point].
static func _resample(strokes : Array[PackedVector2Array], n : int) -> Array:
	var length := 0.0
	var first := -1
	for k in strokes.size():
		length += _path_length(strokes[k])
		if first < 0 and strokes[k].size() > 0:
			first = k

	var out := PackedVector2Array()
	var out_ids := PackedInt32Array()
	var origin := strokes[first][0]
	out.append(origin)
	out_ids.append(first)
	if length <= 0.0:
		for k in n - 1:
			out.append(origin)
			out_ids.append(first)
		return [out, out_ids]

	var interval := length / (n - 1)
	var accumulated := 0.0
	var last := origin
	var last_id := first
	for id in range(first, strokes.size()):
		var points := strokes[id]
		if points.is_empty():
			continue
		var prev := points[0]
		var i := 1
		while i < points.size():
			var curr := points[i]
			var d := prev.distance_to(curr)
			if accumulated + d >= interval and d > 0.0:
				var q := prev.lerp(curr, (interval - accumulated) / d)
				out.append(q)
				out_ids.append(id)
				# q becomes the new start of the remaining segment
				prev = q
				accumulated = 0.0
			else:
				accumulated += d
				prev = curr
				i += 1
		last = points[points.size() - 1]
		last_id = id

	# Rounding can leave us one short
	while out.size() < n:
		out.append(last)
		out_ids.append(last_id)
	if out.size() > n:
		out.resize(n)
		out_ids.resize(n)
	return [out, out_ids]


static func _scale(points : PackedVector2Array) -> PackedVector2Array:
	var min_p := points[0]
	var max_p := points[0]
	for p in points:
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	var size := maxf(max_p.x - min_p.x, max_p.y - min_p.y)
	if size <= 0.0:
		size = 1.0
	var out := PackedVector2Array()
	out.resize(points.size())
	for k in points.size():
		out[k] = (points[k] - min_p) / size
	return out


static func _translate_to_origin(points : PackedVector2Array) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in points:
		c += p
	c /= points.size()
	var out := PackedVector2Array()
	out.resize(points.size())
	for k in points.size():
		out[k] = points[k] - c
	return out


static func _path_length(points : PackedVector2Array) -> float:
	var d := 0.0
	for k in range(1, points.size()):
		d += points[k - 1].distance_to(points[k])
	return d
