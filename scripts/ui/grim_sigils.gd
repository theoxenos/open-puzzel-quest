class_name GrimSigils
extends RefCounted
## Hand-drawn vector sigils used for tokens, relics, abilities and map markers.


static func _p(c: Vector2, r: float, x: float, y: float) -> Vector2:
	return c + Vector2(x, y) * r


static func _poly(ci: CanvasItem, c: Vector2, r: float, pts: Array, color: Color) -> void:
	var arr := PackedVector2Array()
	for pt in pts:
		arr.append(c + Vector2(pt[0], pt[1]) * r)
	ci.draw_colored_polygon(arr, color)


static func _poly_rot(ci: CanvasItem, c: Vector2, r: float, pts: Array, color: Color, angle: float) -> void:
	var arr := PackedVector2Array()
	for pt in pts:
		arr.append(c + Vector2(pt[0], pt[1]).rotated(angle) * r)
	ci.draw_colored_polygon(arr, color)


static func _seg(ci: CanvasItem, c: Vector2, r: float, ax: float, ay: float, bx: float, by: float, color: Color, w: float) -> void:
	ci.draw_line(c + Vector2(ax, ay) * r, c + Vector2(bx, by) * r, color, maxf(1.0, w * r), true)


static func _circle(ci: CanvasItem, c: Vector2, r: float, x: float, y: float, rad: float, color: Color) -> void:
	ci.draw_circle(c + Vector2(x, y) * r, rad * r, color)


static func _round_rect(ci: CanvasItem, center: Vector2, size: Vector2, color: Color, radius: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(radius))
	ci.draw_style_box(sb, Rect2(center - size * 0.5, size))


static func _lens_points() -> Array:
	var pts: Array = []
	for i in 24:
		var t := TAU * float(i) / 24.0
		pts.append([0.9 * cos(t), 0.54 * sin(t)])
	return pts


static func draw_icon(ci: CanvasItem, center: Vector2, radius: float, kind: String, color: Color, cutout: Color = Color(0.06, 0.05, 0.07, 0.92), glow: bool = false) -> void:
	if radius <= 0.0:
		return
	var c := center
	var r := radius
	var neg := cutout
	var gilded := Color("#ffd985")
	match kind:
		"sword":
			_poly(ci, c, r, [[0, -0.98], [0.16, -0.7], [0.16, 0.2], [-0.16, 0.2], [-0.16, -0.7]], color)
			_seg(ci, c, r, 0.0, -0.82, 0.0, 0.1, neg, 0.055)
			_poly(ci, c, r, [[-0.44, 0.2], [0.44, 0.2], [0.44, 0.35], [-0.44, 0.35]], color)
			_poly(ci, c, r, [[-0.075, 0.35], [0.075, 0.35], [0.075, 0.7], [-0.075, 0.7]], color)
			_circle(ci, c, r, 0.0, 0.78, 0.13, color)
		"crossed_swords":
			var sword_pts: Array = [[0, -0.95], [0.17, -0.66], [0.17, 0.28], [-0.17, 0.28], [-0.17, -0.66]]
			for side in [-1.0, 1.0]:
				var angle: float = 0.72 * float(side)
				_poly_rot(ci, c, r, sword_pts, color, angle)
				_poly_rot(ci, c, r, [[-0.42, 0.26], [0.42, 0.26], [0.42, 0.42], [-0.42, 0.42]], color, angle)
				_poly_rot(ci, c, r, [[-0.09, 0.42], [0.09, 0.42], [0.09, 0.78], [-0.09, 0.78]], color, angle)
				_poly_rot(ci, c, r, [[-0.16, 0.76], [0.16, 0.76], [0.16, 0.92], [-0.16, 0.92]], color, angle)
		"shield":
			var outer: Array = [[-0.64, -0.76], [0.64, -0.76], [0.64, -0.05], [0.52, 0.36], [0.27, 0.65], [0.0, 0.84], [-0.27, 0.65], [-0.52, 0.36], [-0.64, -0.05]]
			_poly(ci, c, r, outer, color)
			var inner: Array = []
			for pt in outer:
				inner.append([pt[0] * 0.72, -0.02 + (pt[1] + 0.03) * 0.72])
			_poly(ci, c, r, inner, neg)
			_poly(ci, c, r, [[0.0, -0.42], [0.13, -0.12], [0.0, 0.36], [-0.13, -0.12]], color)
		"flame":
			var outer_f: Array = [[0.02, -0.95], [0.24, -0.5], [0.47, -0.1], [0.5, 0.27], [0.33, 0.58], [0.0, 0.72], [-0.33, 0.58], [-0.5, 0.27], [-0.4, -0.04], [-0.2, -0.22], [-0.08, -0.55]]
			_poly(ci, c, r, outer_f, color)
			var inner_f: Array = [[0.02, -0.22], [0.24, 0.16], [0.26, 0.36], [0.15, 0.56], [0.0, 0.62], [-0.15, 0.56], [-0.26, 0.36], [-0.2, 0.15], [-0.06, 0.02]]
			var inner_col := gilded if color.r > 0.55 and color.r > color.b * 1.3 else neg
			_poly(ci, c, r, inner_f, inner_col)
		"sun":
			for i in 8:
				var a := TAU * float(i) / 8.0 - PI * 0.5
				var tip := Vector2(cos(a), sin(a)) * 0.98
				var l := Vector2(cos(a - 0.22), sin(a - 0.22)) * 0.56
				var rr := Vector2(cos(a + 0.22), sin(a + 0.22)) * 0.56
				ci.draw_colored_polygon(PackedVector2Array([c + tip * r, c + l * r, c + rr * r]), color)
			_circle(ci, c, r, 0.0, 0.0, 0.46, color)
			_circle(ci, c, r, 0.0, 0.0, 0.22, neg)
			_circle(ci, c, r, 0.0, 0.0, 0.1, color)
		"eye":
			_poly(ci, c, r, _lens_points(), color)
			_circle(ci, c, r, 0.0, 0.0, 0.31, neg)
			_circle(ci, c, r, 0.0, 0.0, 0.23, color)
			_circle(ci, c, r, 0.0, 0.0, 0.095, neg)
			_circle(ci, c, r, -0.09, -0.08, 0.045, Color(1, 1, 1, 0.8))
		"arrow":
			_poly(ci, c, r, [[0, -0.98], [0.36, -0.34], [0.1, -0.34], [0.1, 0.45], [-0.1, 0.45], [-0.1, -0.34], [-0.36, -0.34]], color)
			_poly(ci, c, r, [[-0.1, 0.4], [-0.36, 0.92], [-0.36, 0.5], [-0.1, 0.22]], color)
			_poly(ci, c, r, [[0.1, 0.4], [0.36, 0.92], [0.36, 0.5], [0.1, 0.22]], color)
		"arrows":
			for i in 3:
				var ang := (float(i) - 1.0) * 0.38
				var base := Vector2(sin(ang), -cos(ang) * 0.1) * r * 0.22
				var cc := c + base
				_poly_rot(ci, cc, r * 0.72, [[0, -0.95], [0.3, -0.3], [0.0, -0.18], [-0.3, -0.3]], color, ang)
				_poly_rot(ci, cc, r * 0.72, [[-0.075, -0.25], [0.075, -0.25], [0.075, 0.62], [-0.075, 0.62]], color, ang)
		"skull":
			_circle(ci, c, r, 0.0, -0.16, 0.56, color)
			_round_rect(ci, _p(c, r, 0.0, 0.34), Vector2(0.58, 0.48) * r, color, 0.12 * r)
			_circle(ci, c, r, -0.23, -0.14, 0.155, neg)
			_circle(ci, c, r, 0.23, -0.14, 0.155, neg)
			_circle(ci, c, r, -0.23, -0.12, 0.05, color)
			_circle(ci, c, r, 0.23, -0.12, 0.05, color)
			_poly(ci, c, r, [[0.0, 0.07], [0.09, 0.24], [-0.09, 0.24]], neg)
			for tx in [-0.14, 0.0, 0.14]:
				_seg(ci, c, r, tx, 0.4, tx, 0.58, neg, 0.045)
		"crown":
			_poly(ci, c, r, [[-0.76, 0.44], [-0.86, -0.36], [-0.48, -0.02], [-0.46, -0.38], [-0.2, -0.72], [0.0, -0.26], [0.2, -0.72], [0.46, -0.38], [0.48, -0.02], [0.86, -0.36], [0.76, 0.44]], color)
			_poly(ci, c, r, [[-0.78, 0.4], [0.78, 0.4], [0.78, 0.62], [-0.78, 0.62]], color)
			for jx in [-0.45, 0.0, 0.45]:
				_circle(ci, c, r, jx, 0.51, 0.075, neg)
		"heart":
			var pts: Array = []
			for i in 36:
				var t := TAU * float(i) / 36.0
				var x := 16.0 * pow(sin(t), 3.0) / 17.0
				var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) / 17.0
				pts.append([x, y + 0.02])
			_poly(ci, c, r, pts, color)
			_circle(ci, c, r, -0.32, -0.24, 0.1, Color(1, 1, 1, 0.32))
		"coin":
			_circle(ci, c, r, 0.0, 0.0, 0.84, color)
			_circle(ci, c, r, 0.0, 0.0, 0.66, neg)
			_circle(ci, c, r, 0.0, 0.0, 0.58, Color(color.r, color.g, color.b, 0.26))
			_poly(ci, c, r, [[0.0, -0.44], [0.32, 0.0], [0.0, 0.44], [-0.32, 0.0]], color)
		"aether":
			_poly(ci, c, r, [[0.0, -0.95], [0.52, -0.18], [0.0, 0.92], [-0.52, -0.18]], color)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.95) * r, c + Vector2(0.52, -0.18) * r, c + Vector2(0.0, 0.92) * r, c + Vector2(0.07, -0.18) * r]), Color(1, 1, 1, 0.24))
			_seg(ci, c, r, -0.5, -0.18, 0.5, -0.18, neg, 0.055)
		"camp":
			_poly(ci, c, r, [[-0.84, 0.66], [0.0, -0.74], [0.84, 0.66]], color)
			_poly(ci, c, r, [[-0.23, 0.66], [0.0, 0.08], [0.23, 0.66]], neg)
			_seg(ci, c, r, 0.0, -0.74, 0.0, -0.98, color, 0.08)
			_poly(ci, c, r, [[0.0, -0.96], [0.32, -0.84], [0.0, -0.74]], color)
			_poly(ci, c, r, [[0.0, 0.28], [0.11, 0.48], [0.0, 0.66], [-0.11, 0.48]], gilded)
		"check":
			var pts2 := PackedVector2Array([c + Vector2(-0.58, 0.02) * r, c + Vector2(-0.16, 0.44) * r, c + Vector2(0.62, -0.44) * r])
			ci.draw_polyline(pts2, color, maxf(2.0, r * 0.22), true)
			ci.draw_circle(c + Vector2(-0.58, 0.02) * r, r * 0.11, color)
			ci.draw_circle(c + Vector2(0.62, -0.44) * r, r * 0.11, color)
		"lock":
			ci.draw_arc(c + Vector2(0.0, -0.18) * r, 0.38 * r, PI, TAU, 24, color, maxf(2.0, r * 0.16), true)
			_round_rect(ci, _p(c, r, 0.0, 0.32), Vector2(1.02, 0.74) * r, color, 0.14 * r)
			_circle(ci, c, r, 0.0, 0.28, 0.13, neg)
			_poly(ci, c, r, [[-0.07, 0.3], [0.07, 0.3], [0.1, 0.58], [-0.1, 0.58]], neg)
		"knight":
			_poly(ci, c, r, [[-0.66, -0.78], [0.66, -0.78], [0.66, -0.06], [0.54, 0.38], [0.28, 0.68], [0.0, 0.86], [-0.28, 0.68], [-0.54, 0.38], [-0.66, -0.06]], color)
			_poly(ci, c, r, [[-0.48, -0.6], [0.48, -0.6], [0.48, -0.08], [0.39, 0.27], [0.2, 0.5], [0.0, 0.64], [-0.2, 0.5], [-0.39, 0.27], [-0.48, -0.08]], neg)
			# Sword
			_poly(ci, c, r, [[0.0, -0.48], [0.09, -0.32], [0.09, 0.24], [-0.09, 0.24], [-0.09, -0.32]], color)
			_poly(ci, c, r, [[-0.25, 0.2], [0.25, 0.2], [0.25, 0.3], [-0.25, 0.3]], color)
			_poly(ci, c, r, [[-0.055, 0.3], [0.055, 0.3], [0.055, 0.48], [-0.055, 0.48]], color)
			_circle(ci, c, r, 0.0, 0.52, 0.075, color)
		"ranger":
			# Arrowhead with a crescent bow-horn motif
			_poly(ci, c, r, [[0.0, -0.92], [0.38, -0.22], [0.12, -0.22], [0.12, 0.34], [-0.12, 0.34], [-0.12, -0.22], [-0.38, -0.22]], color)
			_poly(ci, c, r, [[-0.12, 0.28], [-0.46, 0.82], [-0.46, 0.46], [-0.12, 0.06]], color)
			_poly(ci, c, r, [[0.12, 0.28], [0.46, 0.82], [0.46, 0.46], [0.12, 0.06]], color)
			ci.draw_arc(c + Vector2(0.0, 0.06) * r, 0.62 * r, -0.5, 0.5, 14, color, maxf(2.0, r * 0.09), true)
			ci.draw_arc(c + Vector2(0.0, 0.06) * r, 0.62 * r, PI - 0.5, PI + 0.5, 14, color, maxf(2.0, r * 0.09), true)
		"sorcerer":
			var outer_s: Array = [[0.04, -0.96], [0.3, -0.42], [0.52, 0.0], [0.5, 0.36], [0.3, 0.66], [0.0, 0.78], [-0.3, 0.66], [-0.5, 0.36], [-0.46, 0.0], [-0.26, -0.24], [-0.1, -0.56]]
			_poly(ci, c, r, outer_s, color)
			_poly(ci, c, r, _lens_points().map(func(pt): return [pt[0] * 0.6, pt[1] * 0.6 + 0.24]), neg)
			_circle(ci, c, r, 0.0, 0.24, 0.16, color)
			_circle(ci, c, r, 0.0, 0.24, 0.07, neg)
		"enemycrest":
			_poly(ci, c, r, [[-0.7, -0.24], [-0.82, -0.9], [-0.42, -0.54], [-0.38, -0.94], [-0.14, -0.56], [0.0, -0.98], [0.14, -0.56], [0.38, -0.94], [0.42, -0.54], [0.82, -0.9], [0.7, -0.24]], color)
			_circle(ci, c, r, 0.0, 0.2, 0.48, color)
			_round_rect(ci, _p(c, r, 0.0, 0.6), Vector2(0.48, 0.34) * r, color, 0.08 * r)
			_poly(ci, c, r, [[-0.26, 0.1], [-0.07, 0.2], [-0.24, 0.32]], neg)
			_poly(ci, c, r, [[0.26, 0.1], [0.07, 0.2], [0.24, 0.32]], neg)
			_poly(ci, c, r, [[0.0, 0.32], [0.07, 0.44], [-0.07, 0.44]], neg)
			for tx in [-0.11, 0.0, 0.11]:
				_seg(ci, c, r, tx, 0.6, tx, 0.72, neg, 0.04)
		"gauntlet":
			_round_rect(ci, _p(c, r, -0.02, 0.2), Vector2(0.84, 0.72) * r, color, 0.12 * r)
			for fx in [-0.34, -0.11, 0.12, 0.35]:
				_round_rect(ci, _p(c, r, fx, -0.28), Vector2(0.2, 0.48) * r, color, 0.09 * r)
			_poly(ci, c, r, [[-0.62, 0.06], [-0.36, -0.06], [-0.28, 0.2], [-0.5, 0.36]], color)
			_poly(ci, c, r, [[-0.52, 0.56], [0.48, 0.56], [0.44, 0.86], [-0.48, 0.86]], color)
			_seg(ci, c, r, -0.46, 0.7, 0.44, 0.7, neg, 0.055)
		"idol":
			_poly(ci, c, r, [[0.0, -0.86], [0.52, -0.1], [0.24, 0.24], [-0.24, 0.24], [-0.52, -0.1]], color)
			_poly(ci, c, r, [[-0.58, 0.36], [0.58, 0.36], [0.44, 0.56], [-0.44, 0.56]], color)
			_poly(ci, c, r, [[-0.68, 0.66], [0.68, 0.66], [0.56, 0.86], [-0.56, 0.86]], color)
			_poly(ci, c, r, [[-0.1, -0.44], [0.12, -0.14], [0.0, 0.08], [-0.14, -0.14]], neg)
		"feather":
			_poly_rot(ci, c, r, [[0.12, -0.92], [0.46, -0.2], [0.36, 0.46], [0.0, 0.82], [-0.36, 0.36], [-0.34, -0.32]], color, 0.42)
			_seg(ci, c, r, 0.0, -0.72, 0.0, 0.96, neg, 0.06)
			for i in 4:
				var yy := -0.46 + float(i) * 0.28
				_seg(ci, c, r, 0.0, yy, 0.24, yy + 0.14, neg, 0.04)
		"book":
			_poly(ci, c, r, [[-0.86, -0.52], [-0.06, -0.64], [-0.06, 0.66], [-0.86, 0.54]], color)
			_poly(ci, c, r, [[0.86, -0.52], [0.06, -0.64], [0.06, 0.66], [0.86, 0.54]], color)
			_poly(ci, c, r, [[-0.02, -0.6], [0.02, -0.6], [0.02, 0.64], [-0.02, 0.64]], neg)
			for i in 3:
				var yy2 := -0.3 + float(i) * 0.22
				_seg(ci, c, r, -0.66, yy2, -0.2, yy2 - 0.04, neg, 0.045)
				_seg(ci, c, r, 0.2, yy2 - 0.04, 0.66, yy2, neg, 0.045)
		"chalice", "potion":
			if kind == "potion":
				_round_rect(ci, _p(c, r, 0.0, 0.9 + 0.18), Vector2(0.32, 0.22) * r, color, 0.06 * r)
				_poly(ci, c, r, [[-0.17, -0.9], [0.17, -0.9], [0.17, -0.62], [-0.17, -0.62]], color)
				_poly(ci, c, r, [[-0.16, -0.62], [0.16, -0.62], [0.16, -0.42], [-0.16, -0.42]], color)
				_circle(ci, c, r, 0.0, 0.16, 0.56, color)
				_circle(ci, c, r, 0.0, 0.24, 0.37, neg)
				_circle(ci, c, r, 0.0, 0.32, 0.28, gilded)
				_circle(ci, c, r, -0.16, 0.12, 0.08, Color(1, 1, 1, 0.35))
			else:
				_poly(ci, c, r, [[-0.62, -0.78], [0.62, -0.78], [0.52, -0.04], [0.16, 0.24], [-0.16, 0.24], [-0.52, -0.04]], color)
				_poly(ci, c, r, [[-0.22, 0.22], [0.22, 0.22], [0.16, 0.76], [-0.16, 0.76]], color)
				_poly(ci, c, r, [[-0.5, 0.72], [0.5, 0.72], [0.56, 0.9], [-0.56, 0.9]], color)
				_poly(ci, c, r, [[-0.38, -0.6], [0.38, -0.6], [0.32, -0.14], [0.0, 0.05], [-0.32, -0.14]], neg)
		"seal":
			_circle(ci, c, r, 0.0, 0.0, 0.78, color)
			_circle(ci, c, r, 0.0, 0.0, 0.64, neg)
			_poly(ci, c, r, [[0.0, -0.46], [0.14, -0.14], [0.46, 0.0], [0.14, 0.14], [0.0, 0.46], [-0.14, 0.14], [-0.46, 0.0], [-0.14, -0.14]], color)
		"wick":
			_round_rect(ci, _p(c, r, 0.0, 0.52), Vector2(0.38, 0.7) * r, color, 0.08 * r)
			_poly(ci, c, r, [[-0.1, 0.16], [0.1, 0.16], [0.1, 0.06], [-0.1, 0.06]], neg)
			_poly(ci, c, r, [[0.02, -0.88], [0.3, -0.36], [0.26, -0.02], [0.02, 0.14], [-0.24, 0.04], [-0.3, -0.28], [-0.1, -0.44]], gilded)
			_poly(ci, c, r, [[0.02, -0.38], [0.14, -0.08], [0.04, 0.08], [-0.1, -0.06]], color)
		"hood":
			_poly(ci, c, r, [[0.0, -0.9], [0.62, -0.5], [0.76, 0.3], [0.48, 0.82], [-0.48, 0.82], [-0.76, 0.3], [-0.62, -0.5]], color)
			_poly(ci, c, r, [[0.0, -0.48], [0.37, -0.12], [0.28, 0.34], [0.0, 0.56], [-0.28, 0.34], [-0.37, -0.12]], neg)
			_circle(ci, c, r, -0.13, 0.02, 0.06, color)
			_circle(ci, c, r, 0.13, 0.02, 0.06, color)
		"fangs":
			_poly(ci, c, r, [[-0.52, -0.66], [-0.34, 0.74], [-0.04, -0.12], [0.02, 0.86], [0.36, -0.12], [0.64, 0.62], [0.5, -0.66]], color)
			_poly(ci, c, r, [[-0.08, -0.92], [0.0, -0.6], [0.08, -0.92], [0.0, -0.78]], color)
		"rose":
			for i in 4:
				var ang2 := float(i) * PI * 0.5 + PI * 0.25
				_poly_rot(ci, c, r * 0.78, [[0.0, -0.92], [0.56, 0.0], [0.0, 0.92], [-0.56, 0.0]], color, ang2)
			_circle(ci, c, r, 0.0, 0.0, 0.24, neg)
			_circle(ci, c, r, 0.0, 0.0, 0.12, color)
		"ashes":
			_poly(ci, c, r, [[-0.32, -0.56], [0.32, -0.56], [0.54, 0.2], [0.34, 0.7], [0.0, 0.86], [-0.34, 0.7], [-0.54, 0.2]], color)
			_poly(ci, c, r, [[-0.44, -0.76], [0.44, -0.76], [0.4, -0.58], [-0.4, -0.58]], color)
			_poly(ci, c, r, [[0.02, -0.34], [0.2, -0.02], [0.14, 0.24], [0.02, 0.36], [-0.14, 0.24], [-0.2, -0.04]], gilded)
			_poly(ci, c, r, [[0.02, -0.08], [0.1, 0.1], [0.0, 0.22], [-0.1, 0.1]], neg)
		"charm":
			_circle(ci, c, r, 0.0, 0.0, 0.82, color)
			_circle(ci, c, r, 0.0, 0.0, 0.66, neg)
			_poly(ci, c, r, [[0.0, -0.5], [0.36, 0.0], [0.0, 0.5], [-0.36, 0.0]], color)
			_poly(ci, c, r, [[0.0, -0.24], [0.16, 0.0], [0.0, 0.24], [-0.16, 0.0]], neg)
		_:
			_poly(ci, c, r, [[0.0, -0.86], [0.62, 0.0], [0.0, 0.86], [-0.62, 0.0]], color)
			_circle(ci, c, r, 0.0, 0.0, 0.2, neg)
	# soft glow
	if glow:
		ci.draw_arc(c, r * 1.04, 0.0, TAU, 40, Color(color.r, color.g, color.b, 0.35), maxf(1.5, r * 0.08), true)
