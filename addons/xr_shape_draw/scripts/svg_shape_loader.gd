class_name SvgShapeLoader
extends RefCounted

## Turns SVG files into [ShapeTemplate]s.
##
## Every drawable element becomes one or more strokes: path (all commands,
## including arcs), line, polyline, polygon, rect, circle and ellipse.
## Transforms on elements and groups are applied. Fills, strokes widths and
## styles are ignored - only the geometry matters, so centerline (stroked)
## drawings work best. Y is flipped so the result is +Y up.


const _SKIP_ELEMENTS := ["defs", "clipPath", "mask", "symbol", "marker", "pattern",
		"title", "desc", "metadata", "style", "script", "text"]
const _CURVE_SEGMENTS := 16
const _ELLIPSE_SEGMENTS := 64


## Load every .svg in [param folder] (and its subfolders). The file name
## without extension is the shape name.
static func load_folder(folder : String, recursive : bool = true) -> Array[ShapeTemplate]:
	var out : Array[ShapeTemplate] = []
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):
		return out

	var files := DirAccess.get_files_at(folder)
	for file in files:
		var path := folder.path_join(file)
		if file.get_extension().to_lower() == "svg":
			var t := load_file(path)
			if t:
				out.append(t)
		elif file.ends_with(".svg.import") and not FileAccess.file_exists(path.trim_suffix(".import")):
			# Exported build without the raw SVG
			push_warning("SvgShapeLoader: %s was not exported. Is the XR Shape Draw plugin enabled and the folder listed in Project Settings > xr_shape_draw/svg_shape_folders?" % path.trim_suffix(".import"))

	if recursive:
		for dir in DirAccess.get_directories_at(folder):
			out.append_array(load_folder(folder.path_join(dir), true))
	return out


## Load one SVG file. Returns null if it has nothing drawable.
static func load_file(path : String) -> ShapeTemplate:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_warning("SvgShapeLoader: could not read %s" % path)
		return null
	var strokes := parse_string(text)
	if strokes.is_empty():
		push_warning("SvgShapeLoader: no drawable geometry in %s" % path)
		return null
	var t := ShapeTemplate.create_from_strokes(path.get_file().get_basename(), strokes)
	t.source_path = path
	return t


## Parse SVG text into strokes (+Y up).
static func parse_string(text : String) -> Array[PackedVector2Array]:
	var strokes : Array[PackedVector2Array] = []
	var parser := XMLParser.new()
	if parser.open_buffer(text.to_utf8_buffer()) != OK:
		return strokes

	# Stack of [element name, transform] for open container elements
	var stack : Array = [["", Transform2D.IDENTITY]]
	var skip_depth := 0

	while parser.read() == OK:
		var type := parser.get_node_type()
		if type == XMLParser.NODE_ELEMENT:
			var name := parser.get_node_name()
			var empty := parser.is_empty()
			if skip_depth > 0 or name in _SKIP_ELEMENTS or _is_hidden(parser):
				if not empty:
					skip_depth += 1
				continue

			var xform : Transform2D = stack[-1][1] * parse_transform(parser.get_named_attribute_value_safe("transform"))
			var element_strokes := _element_strokes(name, parser)
			for s in element_strokes:
				if s.size() < 2:
					continue
				var t := PackedVector2Array()
				t.resize(s.size())
				for k in s.size():
					var p : Vector2 = xform * s[k]
					t[k] = Vector2(p.x, -p.y)
				strokes.append(t)

			if not empty:
				stack.append([name, xform])
		elif type == XMLParser.NODE_ELEMENT_END:
			if skip_depth > 0:
				skip_depth -= 1
			elif stack.size() > 1:
				stack.pop_back()
	return strokes


## Parse an SVG transform attribute.
static func parse_transform(value : String) -> Transform2D:
	var result := Transform2D.IDENTITY
	var regex := RegEx.create_from_string("(matrix|translate|scale|rotate|skewX|skewY)\\s*\\(([^)]*)\\)")
	for m in regex.search_all(value):
		var args := _parse_numbers(m.get_string(2))
		var t := Transform2D.IDENTITY
		match m.get_string(1):
			"matrix":
				if args.size() >= 6:
					t = Transform2D(Vector2(args[0], args[1]), Vector2(args[2], args[3]), Vector2(args[4], args[5]))
			"translate":
				if args.size() >= 1:
					t.origin = Vector2(args[0], args[1] if args.size() > 1 else 0.0)
			"scale":
				if args.size() >= 1:
					t = Transform2D.IDENTITY.scaled(Vector2(args[0], args[1] if args.size() > 1 else args[0]))
			"rotate":
				if args.size() >= 1:
					t = Transform2D(deg_to_rad(args[0]), Vector2.ZERO)
					if args.size() >= 3:
						var c := Vector2(args[1], args[2])
						t = Transform2D(0.0, c) * t * Transform2D(0.0, -c)
			"skewX":
				if args.size() >= 1:
					t = Transform2D(Vector2(1, 0), Vector2(tan(deg_to_rad(args[0])), 1), Vector2.ZERO)
			"skewY":
				if args.size() >= 1:
					t = Transform2D(Vector2(1, tan(deg_to_rad(args[0]))), Vector2(0, 1), Vector2.ZERO)
		result = result * t
	return result


## Parse SVG path data ("d" attribute) into strokes (SVG coordinates, +Y down).
static func parse_path(d : String) -> Array[PackedVector2Array]:
	var strokes : Array[PackedVector2Array] = []
	var c := _Cursor.new(d)
	var current := PackedVector2Array()
	var pos := Vector2.ZERO
	var start := Vector2.ZERO
	var last_control := Vector2.ZERO
	var last_cmd := ""
	var cmd := ""

	while true:
		c.skip_separators()
		if c.at_end():
			break
		if c.peek_is_command():
			cmd = c.next_char()
		elif cmd.is_empty():
			break # garbage before the first command
		elif cmd == "M":
			cmd = "L" # implicit lineto after moveto
		elif cmd == "m":
			cmd = "l"
		elif cmd in ["Z", "z"]:
			break # numbers after Z are invalid

		var rel := cmd == cmd.to_lower()
		var base := pos if rel else Vector2.ZERO
		match cmd.to_upper():
			"M":
				if current.size() >= 2:
					strokes.append(current)
				pos = base + c.read_point()
				start = pos
				current = PackedVector2Array([pos])
			"L":
				pos = base + c.read_point()
				current.append(pos)
			"H":
				pos = Vector2((pos.x if rel else 0.0) + c.read_number(), pos.y)
				current.append(pos)
			"V":
				pos = Vector2(pos.x, (pos.y if rel else 0.0) + c.read_number())
				current.append(pos)
			"C", "S":
				var c1 : Vector2
				if cmd.to_upper() == "C":
					c1 = base + c.read_point()
				else:
					c1 = pos * 2.0 - last_control if last_cmd in ["C", "S"] else pos
				var c2 := base + c.read_point()
				var p := base + c.read_point()
				for k in range(1, _CURVE_SEGMENTS + 1):
					current.append(pos.bezier_interpolate(c1, c2, p, float(k) / _CURVE_SEGMENTS))
				last_control = c2
				pos = p
			"Q", "T":
				var q : Vector2
				if cmd.to_upper() == "Q":
					q = base + c.read_point()
				else:
					q = pos * 2.0 - last_control if last_cmd in ["Q", "T"] else pos
				var p := base + c.read_point()
				for k in range(1, _CURVE_SEGMENTS + 1):
					var t := float(k) / _CURVE_SEGMENTS
					current.append(pos.lerp(q, t).lerp(q.lerp(p, t), t))
				last_control = q
				pos = p
			"A":
				var rx := c.read_number()
				var ry := c.read_number()
				var phi := deg_to_rad(c.read_number())
				var large := c.read_flag()
				var sweep := c.read_flag()
				var p := base + c.read_point()
				current.append_array(_arc_points(pos, rx, ry, phi, large, sweep, p))
				pos = p
			"Z":
				if current.size() > 0:
					current.append(start)
				if current.size() >= 2:
					strokes.append(current)
				pos = start
				current = PackedVector2Array([pos])
			_:
				break

		if c.failed:
			break
		last_cmd = cmd.to_upper()

	if current.size() >= 2:
		strokes.append(current)
	return strokes


static func _element_strokes(name : String, parser : XMLParser) -> Array[PackedVector2Array]:
	var out : Array[PackedVector2Array] = []
	var attr := func(n : String) -> float:
		return _parse_length(parser.get_named_attribute_value_safe(n))
	match name:
		"path":
			out = parse_path(parser.get_named_attribute_value_safe("d"))
		"line":
			out.append(PackedVector2Array([Vector2(attr.call("x1"), attr.call("y1")), Vector2(attr.call("x2"), attr.call("y2"))]))
		"polyline", "polygon":
			var nums := _parse_numbers(parser.get_named_attribute_value_safe("points"))
			var pts := PackedVector2Array()
			for k in range(0, nums.size() - 1, 2):
				pts.append(Vector2(nums[k], nums[k + 1]))
			if name == "polygon" and pts.size() > 2:
				pts.append(pts[0])
			out.append(pts)
		"rect":
			var x : float = attr.call("x")
			var y : float = attr.call("y")
			var w : float = attr.call("width")
			var h : float = attr.call("height")
			if w > 0.0 and h > 0.0:
				out.append(PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h), Vector2(x, y)]))
		"circle", "ellipse":
			var center := Vector2(attr.call("cx"), attr.call("cy"))
			var r : Vector2 = Vector2.ONE * attr.call("r") if name == "circle" else Vector2(attr.call("rx"), attr.call("ry"))
			if r.x > 0.0 and r.y > 0.0:
				var pts := PackedVector2Array()
				for k in _ELLIPSE_SEGMENTS + 1:
					var a := TAU * k / _ELLIPSE_SEGMENTS
					pts.append(center + Vector2(cos(a), sin(a)) * r)
				out.append(pts)
	return out


# SVG spec F.6.5: endpoint to center parameterization
static func _arc_points(p1 : Vector2, rx : float, ry : float, phi : float, large : bool, sweep : bool, p2 : Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	rx = absf(rx)
	ry = absf(ry)
	if p1.is_equal_approx(p2):
		return out
	if rx == 0.0 or ry == 0.0:
		out.append(p2)
		return out

	var cp := cos(phi)
	var sp := sin(phi)
	var d := (p1 - p2) * 0.5
	var x1p := cp * d.x + sp * d.y
	var y1p := -sp * d.x + cp * d.y
	var lambda := (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
	if lambda > 1.0:
		rx *= sqrt(lambda)
		ry *= sqrt(lambda)
	var num := rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
	var den := rx * rx * y1p * y1p + ry * ry * x1p * x1p
	var coef := sqrt(maxf(0.0, num / den)) * (-1.0 if large == sweep else 1.0)
	var cxp := coef * rx * y1p / ry
	var cyp := -coef * ry * x1p / rx
	var center := Vector2(cp * cxp - sp * cyp, sp * cxp + cp * cyp) + (p1 + p2) * 0.5

	var u := Vector2((x1p - cxp) / rx, (y1p - cyp) / ry)
	var v := Vector2((-x1p - cxp) / rx, (-y1p - cyp) / ry)
	var theta1 := Vector2.RIGHT.angle_to(u)
	var dtheta := u.angle_to(v)
	if not sweep and dtheta > 0.0:
		dtheta -= TAU
	elif sweep and dtheta < 0.0:
		dtheta += TAU

	var segments := maxi(2, ceili(absf(dtheta) / TAU * _ELLIPSE_SEGMENTS))
	for k in range(1, segments + 1):
		var t := theta1 + dtheta * k / segments
		out.append(center + Vector2(rx * cp * cos(t) - ry * sp * sin(t), rx * sp * cos(t) + ry * cp * sin(t)))
	out[out.size() - 1] = p2
	return out


static func _is_hidden(parser : XMLParser) -> bool:
	if parser.get_named_attribute_value_safe("display") == "none":
		return true
	var style := parser.get_named_attribute_value_safe("style").replace(" ", "")
	return style.contains("display:none")


static func _parse_length(value : String) -> float:
	# Strips units like "px"; percentages are treated as plain numbers
	var nums := _parse_numbers(value)
	return nums[0] if nums.size() > 0 else 0.0


static func _parse_numbers(value : String) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var c := _Cursor.new(value)
	while true:
		c.skip_separators()
		if c.at_end() or not c.peek_is_number():
			break
		out.append(c.read_number())
	return out


# Tokenizer for path data and number lists
class _Cursor:
	var s : String
	var i := 0
	var failed := false

	func _init(text : String) -> void:
		s = text

	func at_end() -> bool:
		return i >= s.length()

	func skip_separators() -> void:
		while i < s.length() and s[i] in " \t\r\n,":
			i += 1

	func peek_is_command() -> bool:
		return not at_end() and s[i] in "MmLlHhVvCcSsQqTtAaZz"

	func peek_is_number() -> bool:
		return not at_end() and s[i] in "+-.0123456789"

	func next_char() -> String:
		i += 1
		return s[i - 1]

	func read_number() -> float:
		skip_separators()
		var begin := i
		if i < s.length() and s[i] in "+-":
			i += 1
		var seen_dot := false
		var seen_digit := false
		while i < s.length():
			var ch := s[i]
			if ch >= "0" and ch <= "9":
				seen_digit = true
			elif ch == "." and not seen_dot:
				seen_dot = true
			else:
				break
			i += 1
		if seen_digit and i < s.length() and s[i] in "eE":
			var j := i + 1
			if j < s.length() and s[j] in "+-":
				j += 1
			if j < s.length() and s[j] >= "0" and s[j] <= "9":
				i = j
				while i < s.length() and s[i] >= "0" and s[i] <= "9":
					i += 1
		if not seen_digit:
			failed = true
			i = s.length()
			return 0.0
		return s.substr(begin, i - begin).to_float()

	func read_point() -> Vector2:
		var x := read_number()
		var y := read_number()
		return Vector2(x, y)

	# Arc flags may be packed without separators ("a1 1 0 011 1")
	func read_flag() -> bool:
		skip_separators()
		if at_end() or not s[i] in "01":
			failed = true
			i = s.length()
			return false
		i += 1
		return s[i - 1] == "1"
