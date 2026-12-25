extends Control
class_name ItemIcon

# Рисованные значки предметов для ячеек инвентаря. Поле рисунка 48×48, масштабируется под ячейку

var kind := ""
var tint := Color.WHITE
var caption := ""   # номер ключа или буква неизвестного предмета


func set_item(new_kind: String, new_tint: Color = Color.WHITE, new_caption: String = "") -> void:
	if kind == new_kind and tint == new_tint and caption == new_caption:
		return
	kind = new_kind
	tint = new_tint
	caption = new_caption
	queue_redraw()


func _draw() -> void:
	if kind == "":
		return
	var k := minf(size.x, size.y) / 48.0
	draw_set_transform(size * 0.5 - Vector2(24, 24) * k, 0.0, Vector2(k, k))
	var steel := Color(0.62, 0.66, 0.72)
	var dark := Color(0.2, 0.22, 0.26)
	match kind:
		"flashlight":
			draw_colored_polygon([Vector2(30, 12), Vector2(47, 1), Vector2(47, 22), Vector2(36, 21)], Color(1.0, 0.9, 0.55, 0.28))
			draw_line(Vector2(11, 37), Vector2(27, 21), dark, 9.0)
			draw_line(Vector2(12, 35), Vector2(26, 21), steel, 3.0)
			draw_colored_polygon([Vector2(22, 19), Vector2(29, 11), Vector2(37, 19), Vector2(29, 26)], steel)
			draw_line(Vector2(29, 11), Vector2(37, 19), Color(1.0, 0.93, 0.65), 3.0)
		"phone":
			draw_colored_polygon([Vector2(31, 8), Vector2(47, 1), Vector2(47, 21), Vector2(32, 15)], Color(0.82, 0.92, 1.0, 0.28))
			draw_rect(Rect2(13, 6, 20, 36), dark)
			draw_rect(Rect2(13, 6, 20, 36), steel, false, 2.0)
			draw_rect(Rect2(16, 10, 14, 26), Color(0.3, 0.42, 0.62))
			draw_line(Vector2(20, 39), Vector2(26, 39), steel, 1.5)
		"crowbar":
			var red := Color(0.72, 0.2, 0.16)
			draw_line(Vector2(12, 39), Vector2(32, 15), red, 4.5)
			draw_arc(Vector2(34, 18), 6.5, PI * 1.05, TAU + 0.5, 14, red, 4.5)
			draw_line(Vector2(12, 39), Vector2(8, 41), steel, 4.0)
		"key":
			draw_arc(Vector2(17, 18), 7.0, 0.0, TAU, 24, tint, 4.5)
			draw_line(Vector2(22, 23), Vector2(39, 40), tint, 4.5)
			draw_line(Vector2(33, 34), Vector2(38, 29), tint, 4.0)
			draw_line(Vector2(38, 39), Vector2(42, 35), tint, 4.0)
		"battery":
			draw_rect(Rect2(20, 9, 8, 4), steel)
			draw_rect(Rect2(15, 13, 18, 27), dark)
			draw_rect(Rect2(15, 13, 18, 9), Color(0.8, 0.6, 0.25))
			draw_line(Vector2(24, 26), Vector2(24, 35), Color.WHITE, 2.0)
			draw_line(Vector2(19.5, 30.5), Vector2(28.5, 30.5), Color.WHITE, 2.0)
		"fuse":
			draw_rect(Rect2(7, 18, 8, 13), steel)
			draw_rect(Rect2(33, 18, 8, 13), steel)
			draw_rect(Rect2(15, 19, 18, 11), Color(tint, 0.75))
			draw_line(Vector2(15, 24.5), Vector2(33, 24.5), Color.WHITE, 1.5)
		"flare":
			draw_line(Vector2(13, 38), Vector2(29, 20), Color(0.75, 0.16, 0.12), 8.0)
			draw_circle(Vector2(33, 15), 7.0, Color(1.0, 0.5, 0.15, 0.45))
			draw_circle(Vector2(33, 15), 3.5, Color(1.0, 0.92, 0.6))
		_:
			draw_rect(Rect2(12, 12, 24, 26), Color(0.42, 0.38, 0.3))
			draw_rect(Rect2(12, 12, 24, 26), Color(0.7, 0.65, 0.52), false, 2.0)
	if caption != "":
		var font := get_theme_default_font()
		draw_string_outline(font, Vector2(4, 44), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(4, 44), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.95, 0.9))
