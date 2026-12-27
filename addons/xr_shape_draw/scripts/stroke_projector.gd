class_name StrokeProjector
extends RefCounted

## Flattens a 3D stroke onto its best-fit plane.
##
## The plane is found with principal component analysis. The 2D axes are
## chosen so the result looks the way the person drawing saw it: +X to their
## right, +Y up, and never mirrored.


## If the second principal spread is below this fraction of the first, the
## stroke is treated as a straight line and the plane faces the viewer.
const LINE_RATIO := 0.02


## Project [param points] to 2D.
## [param view_origin] is the viewer's position (the headset), [param up] is
## the up direction (usually the headset or world up) and [param forward] is
## used as "up on the page" when drawing flat on a table or ceiling.
static func project(
		points : PackedVector3Array,
		view_origin : Vector3,
		up : Vector3 = Vector3.UP,
		forward : Vector3 = Vector3.FORWARD) -> PackedVector2Array:
	var out := PackedVector2Array()
	if points.is_empty():
		return out

	return project_onto(points, get_plane_basis(points, view_origin, up, forward))


## Project onto a known plane basis, relative to the stroke's centroid.
static func project_onto(points : PackedVector3Array, basis : Basis) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := get_centroid(points)
	out.resize(points.size())
	for k in points.size():
		var d := points[k] - c
		out[k] = Vector2(d.dot(basis.x), d.dot(basis.y))
	return out


## Plane basis: x = right, y = up, z = plane normal pointing at the viewer.
static func get_plane_basis(
		points : PackedVector3Array,
		view_origin : Vector3,
		up : Vector3 = Vector3.UP,
		forward : Vector3 = Vector3.FORWARD) -> Basis:
	var c := get_centroid(points)
	var to_view := view_origin - c
	if to_view.length_squared() < 1e-8:
		to_view = -forward
	to_view = to_view.normalized()

	var eig := _principal_axes(points, c)
	var values : Array = eig[0]
	var vectors : Array = eig[1]

	var normal : Vector3
	if values[0] <= 1e-12 or values[1] < values[0] * LINE_RATIO:
		# Straight line (or a dot): no meaningful plane, so face the viewer
		# while containing the line.
		var dir : Vector3 = vectors[0]
		normal = to_view - dir * to_view.dot(dir)
		if normal.length_squared() < 1e-8:
			normal = dir.cross(up)
			if normal.length_squared() < 1e-8:
				normal = dir.cross(Vector3.RIGHT)
	else:
		normal = vectors[2]
	normal = normal.normalized()
	if normal.dot(to_view) < 0.0:
		normal = -normal

	var y_axis := up - normal * up.dot(normal)
	if y_axis.length_squared() < 0.05:
		# Drawing on a horizontal surface: "up" on the page is away from viewer
		y_axis = forward - normal * forward.dot(normal)
		if y_axis.length_squared() < 1e-6:
			y_axis = normal.cross(Vector3.RIGHT)
	y_axis = y_axis.normalized()
	var x_axis := y_axis.cross(normal).normalized()
	return Basis(x_axis, y_axis, normal)


static func get_centroid(points : PackedVector3Array) -> Vector3:
	var c := Vector3.ZERO
	for p in points:
		c += p
	return c / maxf(points.size(), 1)


# Eigen decomposition of the covariance matrix (Jacobi rotations).
# Returns [values, vectors] sorted by descending value.
static func _principal_axes(points : PackedVector3Array, c : Vector3) -> Array:
	var a := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	for p in points:
		var d := p - c
		@warning_ignore("confusable_local_declaration")
		var v := [d.x, d.y, d.z]
		for i in 3:
			for j in 3:
				a[i][j] += v[i] * v[j]
	var n := float(maxi(points.size(), 1))
	for i in 3:
		for j in 3:
			a[i][j] /= n

	var v := [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
	for sweep in 32:
		var off : float = absf(a[0][1]) + absf(a[0][2]) + absf(a[1][2])
		if off < 1e-15:
			break
		for p in 2:
			for q in range(p + 1, 3):
				if absf(a[p][q]) < 1e-18:
					continue
				var theta : float = (a[q][q] - a[p][p]) / (2.0 * a[p][q])
				var t : float = signf(theta) / (absf(theta) + sqrt(theta * theta + 1.0))
				if theta == 0.0:
					t = 1.0
				var cs : float = 1.0 / sqrt(t * t + 1.0)
				var sn : float = t * cs
				for k in 3:
					var akp : float = a[k][p]
					var akq : float = a[k][q]
					a[k][p] = cs * akp - sn * akq
					a[k][q] = sn * akp + cs * akq
				for k in 3:
					var apk : float = a[p][k]
					var aqk : float = a[q][k]
					a[p][k] = cs * apk - sn * aqk
					a[q][k] = sn * apk + cs * aqk
				for k in 3:
					var vkp : float = v[k][p]
					var vkq : float = v[k][q]
					v[k][p] = cs * vkp - sn * vkq
					v[k][q] = sn * vkp + cs * vkq

	var order := [0, 1, 2]
	order.sort_custom(func(i, j): return a[i][i] > a[j][j])
	var values := []
	var vectors := []
	for i in order:
		values.append(a[i][i])
		vectors.append(Vector3(v[0][i], v[1][i], v[2][i]))
	return [values, vectors]
