extends Control

var glyph: String
var ink: Color

static func icon(id: String, tint: Color, side := 19) -> Control:
	var node := new()
	node.custom_minimum_size = Vector2.ONE * side
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.update_mark(id, tint)
	return node


func update_mark(id: String, tint: Color) -> void:
	if id != glyph or tint != ink:
		glyph = id
		ink = tint
		queue_redraw()


func _draw() -> void:
	var scale_factor := minf(size.x, size.y) / 24.0
	draw_set_transform(size * 0.5, 0.0, Vector2.ONE * scale_factor)
	match glyph:
		"day":
			draw_circle(Vector2.ZERO, 5, ink, true, -1, true)
			for i in 8:
				var dir := Vector2.RIGHT.rotated(i * TAU / 8)
				draw_line(dir * 7, dir * 10, ink, 1.75, true)
		"night":
			var moon := PackedVector2Array()
			for i in 23:
				moon.append(Vector2.RIGHT.rotated(-1.35 - i * 4.08 / 22) * 9.0)
			for i in 23:
				moon.append(Vector2(5, -2) + Vector2.RIGHT.rotated(1.47 + i * 2.85 / 22) * 7.3)
			draw_colored_polygon(moon, ink)
		"horizon", "dusk":
			draw_arc(Vector2(0, 2), 7, PI, TAU, 20, ink, 2, true)
			for i in 3:
				draw_line(Vector2(-10 + i * 3, 2 + i * 3), Vector2(10 - i * 3, 2 + i * 3), ink, 1.45, true)
		"reticle":
			for i in 4:
				draw_arc(Vector2.ZERO, 8.8, i * PI / 2 - 0.21, i * PI / 2 + 0.21, 5, ink, 1.42, true)
		"radio":
			draw_circle(Vector2.ZERO, 2.6, ink)
			for i in 2:
				for r in [6, 10]:
					draw_arc(Vector2.ZERO, r, i * PI - 0.92, i * PI + 0.92, 14, ink, 1.6, true)
		"生命":
			draw_line(Vector2(-8, 0), Vector2(8, 0), ink, 5, true)
			draw_line(Vector2(0, -8), Vector2(0, 8), ink, 5, true)
		"饥饿":
			draw_line(Vector2(-6, 9), Vector2(5, -8), ink, 1.8, true)
			for i in 3:
				for s: float in [-1, 1]:
					var p := Vector2(-3 + i * 3, 5 - i * 4)
					draw_line(p, p + Vector2(s * 4 - 1, -4 + s), ink, 2.7, true)
		"口渴":
			draw_circle(Vector2(0, 3), 6, ink, true, -1, true)
			draw_colored_polygon(PackedVector2Array([Vector2(-5.6, 1), Vector2(0, -10), Vector2(5.6, 1)]), ink)
		"torch":
			draw_line(Vector2(-5, 10), Vector2(1, -3), ink, 3, true)
			draw_circle(Vector2(2, -4), 4, ink, true, -1, true)
			draw_line(Vector2(3, -4), Vector2(5, -10), ink, 2, true)
		"wooden_spear", "iron_dagger":
			draw_line(Vector2(-8, 8), Vector2(5, -5), ink, 2, true)
			draw_colored_polygon(PackedVector2Array([Vector2(-1, -4), Vector2(10, -10), Vector2(4, 1)]), ink)
			if glyph == "iron_dagger":
				draw_line(Vector2(-8, -1), Vector2(1, 8), ink, 2, true)
		_:
			draw_line(Vector2(-4, 10), Vector2(4, -10), ink, 2.5, true)
			draw_colored_polygon(PackedVector2Array([Vector2(-7, -10), Vector2(8, -5), Vector2(6, 0), Vector2(-2, -3), Vector2(-10, -2)]), ink)
