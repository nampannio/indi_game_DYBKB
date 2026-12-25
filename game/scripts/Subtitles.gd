extends VBoxContainer

# Субтитры в игре: одни на все главы и в том же виде, что в кат-сценах — имя мелко,
# реплика под ним. Нижний край стоит над строкой [ЛКМ / E], длинная реплика растёт вверх.

const WIDTH := 760.0
const BOTTOM := -114.0

var _who: Label
var _line: Label
var _tween: Tween
var _said := ""

# «ИМЯ: реплика» — то, что сейчас на экране
var text: String:
	get:
		return _said if _who.text == "" else "%s: %s" % [_who.text, _said]


# Делит длинную реплику на ровные строки. Обычный перенос заполнял первую до края
# и бросал на второй одно слово: «Мы не можем его / найти.»
static func balance(line: String, label: Label, width: float) -> String:
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	var out := PackedStringArray()
	for part in line.split("\n"):
		var words := part.split(" ", false)
		var sizes := PackedFloat32Array()
		var gap := font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var total := 0.0
		for w in words:
			sizes.append(font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
			total += sizes[-1] + gap
		if total - gap <= width:
			out.append(part)
			continue
		var rows := _wrap(words, sizes, gap, width).size()
		var low := total / rows
		var high := width
		for i in 9:
			var mid := (low + high) * 0.5
			if _wrap(words, sizes, gap, mid).size() <= rows:
				high = mid
			else:
				low = mid
		out.append_array(_wrap(words, sizes, gap, high))
	return "\n".join(out)


static func _wrap(words: PackedStringArray, sizes: PackedFloat32Array, gap: float, width: float) -> PackedStringArray:
	var rows := PackedStringArray()
	var row := ""
	var used := 0.0
	for i in words.size():
		if row != "" and used + gap + sizes[i] > width:
			rows.append(row)
			row = ""
			used = 0.0
		used += sizes[i] + (gap if row != "" else 0.0)
		row += (" " if row != "" else "") + words[i]
	rows.append(row)
	return rows


func _init() -> void:
	name = "Subtitles"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_top = BOTTOM
	offset_bottom = BOTTOM
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 2)
	modulate.a = 0.0
	_who = _label(15, Color(0.62, 0.7, 0.82))
	_line = _label(24, Color(0.95, 0.95, 0.92))


func _ready() -> void:
	_who.add_theme_font_override("font", VHSOverlay.tracked_font(3))


func _label(px: int, col: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func say(who: String, line: String, hold: float) -> void:
	_who.text = who
	_who.visible = who != ""
	# «(зажимает рот) …Поздно»: ремарка нужна озвучке, а на экране она лишняя
	_said = line.substr(line.find(")") + 1).strip_edges() if line.begins_with("(") else line
	_line.text = balance(_said, _line, WIDTH)
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.2)
	_tween.tween_interval(hold)
	_tween.tween_property(self, "modulate:a", 0.0, 0.4)


func clear() -> void:
	if _tween:
		_tween.kill()
	modulate.a = 0.0
