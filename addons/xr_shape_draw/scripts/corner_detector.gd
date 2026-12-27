class_name CornerDetector
extends RefCounted

## Finds sharp corners in a stroke, based on ShortStraw (Wolin, Eoff &
## Hammond, 2008) with ideas from IStraw.
##
## The stroke is resampled at an even spacing and lightly smoothed. At each
## point the "straw" is the distance between the points [constant WINDOW]
## steps before and after it. On a straight line or a gentle curve the straw
## is about as long as the path it spans. At a corner it's much shorter.
## Measuring over a window rather than between neighbours makes this robust
## to hand jitter and small hooks.
##
## Closed shapes (end near the start) are treated cyclically, so a corner
## where the stroke started and ended still counts. Corners within
## [constant END_ZONE] steps of the ends of an open stroke are ignored, which
## ignores start/end hooks. Closed strokes have a little trimmed off each end
## for the same reason.


## Resample spacing = bounding-box diagonal / this
const RESAMPLE_DIVISOR := 40.0

## Points on each side of the straw
const WINDOW := 3

## A corner's straw is shorter than this fraction of the path it spans.
## 90 deg corners measure about 0.7, 120 deg (hexagon) about 0.87, and smooth
## curves about 0.99.
const STRAW_RATIO := 0.9

## Corners within this many points of an open stroke's ends are ignored
## (about 15% of the diagonal), so start/end hooks don't count
const END_ZONE := 2 * WINDOW

## Ends closer than this fraction of the diagonal make the stroke closed
const CLOSED_RATIO := 0.2


## Corner positions (in the stroke's coordinates).
static func find_corners(points : PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in _detect(points):
		out.append(c[0])
	return out


# Returns [[position, straw ratio], ...]
static func _detect(points : PackedVector2Array) -> Array:
	var out := []
	if points.size() < 3:
		return out

	var lo := points[0]
	var hi := points[0]
	for p in points:
		lo = lo.min(p)
		hi = hi.max(p)
	var diag := lo.distance_to(hi)
	if diag <= 0.0:
		return out
	var spacing := diag / RESAMPLE_DIVISOR

	var closed := _is_closed(points, diag)
	var src := points
	if closed:
		# Cut overshoot and the start/end hooks, then bridge the seam with a
		# straight segment so it doesn't look like a kink. A real corner at
		# the seam survives (its tip is just shaved off).
		src = _trim_ends(_trim_overshoot(points), spacing * 1.5)
		src.append(src[0])
	var pts := _resample(src, spacing)
	if closed and pts.size() > 2 and pts[0].distance_to(pts[pts.size() - 1]) < spacing * 0.5:
		pts.remove_at(pts.size() - 1)
	var n := pts.size()
	if n < 2 * END_ZONE + 1 and not closed:
		return out
	if n < 2 * WINDOW + 1:
		return out
	pts = _smooth(_smooth(pts, closed), closed)

	# Straws, as a ratio of the straight-line length they would have
	var ratio := PackedFloat32Array()
	ratio.resize(n)
	var full := 2.0 * WINDOW * spacing
	for i in n:
		# Near the ends of an open stroke, hooks would look like corners
		if not closed and (i < END_ZONE or i >= n - END_ZONE):
			ratio[i] = 1.0
			continue
		var a := pts[posmod(i - WINDOW, n)]
		var b := pts[posmod(i + WINDOW, n)]
		ratio[i] = a.distance_to(b) / full

	# One corner per run of low straws: the sharpest point in the run
	var begin := 0
	if closed:
		# Start scanning at a non-corner point so no run wraps around
		begin = -1
		for i in n:
			if ratio[i] >= STRAW_RATIO:
				begin = i
				break
		if begin < 0:
			return out # all corner? (tiny scribble) - nothing meaningful
	var best := -1
	for k in n + 1:
		var i := (begin + k) % n
		if k < n and ratio[i] < STRAW_RATIO:
			if best < 0 or ratio[i] < ratio[best]:
				best = i
		elif best >= 0:
			out.append([pts[best], ratio[best]])
			best = -1
	return out


## Total corners over several strokes.
static func count_corners(strokes : Array[PackedVector2Array]) -> int:
	var total := 0
	for s in strokes:
		total += find_corners(s).size()
	return total


static func _is_closed(points : PackedVector2Array, diag : float) -> bool:
	var length := 0.0
	for k in range(1, points.size()):
		length += points[k - 1].distance_to(points[k])
	return length > diag * 1.5 \
		and points[0].distance_to(points[points.size() - 1]) < diag * CLOSED_RATIO


# If the stroke runs past its start, cut it where it comes closest to the
# start (searching the last 30%).
static func _trim_overshoot(points : PackedVector2Array) -> PackedVector2Array:
	var n := points.size()
	var cut := n - 1
	var best := points[0].distance_to(points[n - 1])
	for k in range(int(n * 0.7), n):
		var d := points[0].distance_to(points[k])
		if d < best:
			best = d
			cut = k
	return points.slice(0, cut + 1)


# Remove [param amount] of path length from both ends.
static func _trim_ends(points : PackedVector2Array, amount : float) -> PackedVector2Array:
	var length := 0.0
	for k in range(1, points.size()):
		length += points[k - 1].distance_to(points[k])
	if length < amount * 6.0:
		return points
	var out := _cut_start(points, amount)
	out.reverse()
	out = _cut_start(out, amount)
	out.reverse()
	return out


static func _cut_start(points : PackedVector2Array, amount : float) -> PackedVector2Array:
	var walked := 0.0
	for k in range(1, points.size()):
		var d := points[k - 1].distance_to(points[k])
		if walked + d >= amount:
			var out := PackedVector2Array([points[k - 1].lerp(points[k], (amount - walked) / maxf(d, 1e-9))])
			out.append_array(points.slice(k))
			return out
		walked += d
	return points


static func _resample(points : PackedVector2Array, spacing : float) -> PackedVector2Array:
	var out := PackedVector2Array([points[0]])
	var accumulated := 0.0
	var prev := points[0]
	var i := 1
	while i < points.size():
		var curr := points[i]
		var d := prev.distance_to(curr)
		if accumulated + d >= spacing and d > 0.0:
			var q := prev.lerp(curr, (spacing - accumulated) / d)
			out.append(q)
			prev = q
			accumulated = 0.0
		else:
			accumulated += d
			prev = curr
			i += 1
	if accumulated > spacing * 0.5:
		out.append(points[points.size() - 1])
	return out


# [1 2 1] / 4 smoothing; open strokes keep their endpoints
static func _smooth(pts : PackedVector2Array, closed : bool) -> PackedVector2Array:
	var n := pts.size()
	var out := pts.duplicate()
	for i in n:
		if not closed and (i == 0 or i == n - 1):
			continue
		out[i] = (pts[posmod(i - 1, n)] + pts[i] * 2.0 + pts[(i + 1) % n]) * 0.25
	return out
