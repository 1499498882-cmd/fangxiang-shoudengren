class_name TowerIcon
extends Control
## 建造菜单里的小图标：程序绘制，与场上塔的造型一致

var kind: String = "lantern"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c := size * 0.5
	var s: float = minf(size.x, size.y)
	match kind:
		"lantern":
			draw_circle(c + Vector2(0, s * 0.30), s * 0.30, Color(0.35, 0.24, 0.16))
			draw_line(c + Vector2(0, -s * 0.34), c + Vector2(0, s * 0.02), Color(0.42, 0.30, 0.18), 2.0)
			draw_circle(c + Vector2(0, -s * 0.16), s * 0.26, Color(0.90, 0.26, 0.20))
			draw_circle(c + Vector2(0, -s * 0.19), s * 0.16, Color(1.0, 0.55, 0.28))
			draw_circle(c + Vector2(0, -s * 0.21), s * 0.07, Color(1.0, 0.88, 0.55))
			draw_line(Vector2(c.x - s * 0.22, c.y - s * 0.02), Vector2(c.x + s * 0.22, c.y - s * 0.02),
				Color(1.0, 0.80, 0.40), 1.6)
		"tea":
			var roof := PackedVector2Array([
				c + Vector2(-s * 0.42, -s * 0.10), c + Vector2(s * 0.42, -s * 0.10),
				c + Vector2(s * 0.28, -s * 0.38), c + Vector2(-s * 0.28, -s * 0.38),
			])
			draw_colored_polygon(roof, Color(0.30, 0.50, 0.36))
			draw_polyline(roof + PackedVector2Array([roof[0]]), Color(0.68, 0.88, 0.62), 1.4)
			draw_rect(Rect2(c + Vector2(-s * 0.30, 0.0), Vector2(s * 0.60, s * 0.16)), Color(0.42, 0.28, 0.18), true)
			draw_circle(c + Vector2(-s * 0.02, s * 0.10), s * 0.16, Color(0.90, 0.92, 0.86))
			draw_rect(Rect2(c + Vector2(s * 0.10, s * 0.02), Vector2(s * 0.14, s * 0.06)), Color(0.90, 0.92, 0.86), true)
			draw_circle(c + Vector2(s * 0.02, -s * 0.30), s * 0.05, Color(0.92, 0.98, 0.86, 0.8))
		"lacquer":
			draw_rect(Rect2(c + Vector2(-s * 0.34, -s * 0.36), Vector2(s * 0.68, s * 0.68)),
				Color(0.13, 0.09, 0.11), true)
			draw_rect(Rect2(c + Vector2(-s * 0.34, -s * 0.36), Vector2(s * 0.68, s * 0.68)),
				Color(0.72, 0.18, 0.16), false, 1.8)
			draw_circle(c, s * 0.24, Color(0.76, 0.20, 0.17))
			draw_circle(c, s * 0.15, Color(0.98, 0.76, 0.34))
			draw_circle(c, s * 0.07, Color(0.14, 0.07, 0.09))
