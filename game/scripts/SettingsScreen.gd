extends Control

# Настройки: один и тот же экран в главном меню и на паузе.
# Стрелки, мышь или геймпад меняют значение, Esc возвращает назад.

signal closed
signal hovered
signal changed(id: String)

const COLOR_DIM    := Color(0.46, 0.47, 0.45)
const COLOR_VALUE  := Color(0.72, 0.73, 0.70)
const COLOR_BRIGHT := Color(0.90, 0.91, 0.88)
const COLOR_FAINT  := Color(0.33, 0.34, 0.32)
const COLOR_ACCENT := Color(1.0, 0.07, 0.05)

const ROWS := {
	"sound":  ["ЗВУК", "Общая громкость игры."],
	"bright": ["ЯРКОСТЬ", "Если в темноте ничего не разобрать, сделай светлее."],
	"sens":   ["ЧУВСТВИТЕЛЬНОСТЬ", "Как быстро поворачивается камера от движения мыши."],
	"gfx":    ["ГРАФИКА", "Если игра тормозит, поставь значение ниже."],
	"vhs":    ["VHS", "Эффект старой кассеты: помехи, шум и строки на экране."],
	"dyn":    ["АВТО-КАЧЕСТВО", "При просадке FPS картинка рисуется мельче, а интерфейс остаётся чётким."],
	"res":    ["РАЗРЕШЕНИЕ", "АВТО — на весь экран. Остальные значения открывают игру в окне."],
	"models": ["МОДЕЛИ", "РЕАЛИЗМ — текущие модели. РЕТРО — простые, как в ранней версии."],
}
const MENU_ROWS := ["sound", "bright", "sens", "gfx", "vhs", "dyn", "res", "models"]
# На паузе нет того, что меняет окно или требует заново построить карту
const PAUSE_ROWS := ["sound", "bright", "sens", "gfx", "vhs", "dyn"]

const TOP := 262.0
const STEP := 33.0
const VALUE_X := 248.0
const BAR_X := 34.0
const SEGMENT_W := 15.0
const SEGMENT_GAP := 2.0

var ids: Array = MENU_ROWS
var index := 0

var _labels: Array[Label] = []
var _values: Array[Label] = []
var _bars: Array[ColorRect] = []
var _segments := {}          # id → [ColorRect × 10]
var _desc: Label


func _init(row_ids: Array = MENU_ROWS) -> void:
	ids = row_ids
	name = "SettingsScreen"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var title := _label("НАСТРОЙКИ", 24, COLOR_BRIGHT, 5)
	title.position = Vector2(97.0, 178.0)
	add_child(title)
	for i in range(ids.size()):
		_build_row(i)
	_desc = _label("", 14, COLOR_DIM, 1)
	_desc.position = Vector2(102.0, TOP + ids.size() * STEP + 2.0)
	add_child(_desc)
	_build_back(TOP + ids.size() * STEP + 58.0)
	refresh()


func _label(text: String, px: int, color: Color, spacing: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", VHSOverlay.tracked_font(spacing))
	return l


# Строка: красная метка слева и зона для мыши
func _row(y: float, width: float, height: float) -> Array:
	var row := Control.new()
	row.position = Vector2(82.0, y - height * 0.5)
	row.size = Vector2(width, height)
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(row)
	var bar := ColorRect.new()
	bar.position = Vector2(0.0, height * 0.5 - 9.0)
	bar.size = Vector2(3.0, 18.0)
	bar.color = COLOR_ACCENT
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.visible = false
	row.add_child(bar)
	return [row, bar]


func _build_row(i: int) -> void:
	var id: String = ids[i]
	var parts := _row(TOP + i * STEP, 640.0, STEP)
	var row: Control = parts[0]
	var name_lbl := _label(ROWS[id][0], 17, COLOR_DIM, 2)
	name_lbl.position = Vector2(20.0, 4.0)
	row.add_child(name_lbl)
	var value_lbl := _label("", 17, COLOR_VALUE, 2)
	value_lbl.position = Vector2(VALUE_X, 4.0)
	row.add_child(value_lbl)
	_labels.append(name_lbl)
	_values.append(value_lbl)
	_bars.append(parts[1])
	if id in ["sound", "bright"]:
		var list: Array = []
		for s in range(10):
			var seg := ColorRect.new()
			seg.position = Vector2(VALUE_X + BAR_X + s * (SEGMENT_W + SEGMENT_GAP), 15.0)
			seg.size = Vector2(SEGMENT_W, 2.0)
			seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(seg)
			list.append(seg)
		_segments[id] = list
	row.mouse_entered.connect(func(): select(i, true))
	row.gui_input.connect(func(ev: InputEvent): _on_mouse(i, ev))


func _build_back(y: float) -> void:
	var parts := _row(y, 160.0, 30.0)
	var row: Control = parts[0]
	var back := _label("ESC  НАЗАД", 17, COLOR_DIM, 2)
	back.position = Vector2(20.0, 3.0)
	row.add_child(back)
	row.mouse_entered.connect(func():
		back.add_theme_color_override("font_color", COLOR_BRIGHT)
		parts[1].visible = true)
	row.mouse_exited.connect(func():
		back.add_theme_color_override("font_color", COLOR_DIM)
		parts[1].visible = false)
	row.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close())
	var keys := _label("← →  ИЗМЕНИТЬ", 14, COLOR_FAINT, 2)
	keys.position = Vector2(270.0, y - 10.0)
	add_child(keys)


func open() -> void:
	visible = true
	select(0, false)


func close() -> void:
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not is_visible_in_tree():
		return
	var used := true
	if event.is_action_pressed("ui_cancel"):
		close()
	elif event.is_action_pressed("ui_up") or _key(event, KEY_W):
		select(posmod(index - 1, ids.size()), true)
	elif event.is_action_pressed("ui_down") or _key(event, KEY_S):
		select(posmod(index + 1, ids.size()), true)
	elif event.is_action_pressed("ui_left") or _key(event, KEY_A):
		_change(index, -1)
	elif event.is_action_pressed("ui_right") or _key(event, KEY_D) or event.is_action_pressed("ui_accept"):
		_change(index, 1)
	else:
		used = false
	if used and is_inside_tree():
		get_viewport().set_input_as_handled()


func _key(event: InputEvent, code: Key) -> bool:
	return event is InputEventKey and event.pressed and event.keycode == code


func select(i: int, sound: bool) -> void:
	if i == index and sound:
		return
	index = i
	if sound:
		hovered.emit()
	refresh()


func _on_mouse(i: int, ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed):
		return
	match ev.button_index:
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_DOWN:
			_change(i, -1)
		MOUSE_BUTTON_WHEEL_UP:
			_change(i, 1)
		MOUSE_BUTTON_LEFT:
			var left := VALUE_X + BAR_X
			if _segments.has(ids[i]) and ev.position.x >= left:
				var n := clampi(ceili((ev.position.x - left) / (SEGMENT_W + SEGMENT_GAP)), 1, 10)
				if ids[i] == "sound":
					GameManager.set_sound_level(n * 10)
				else:
					GameManager.set_brightness(n)
				_commit(ids[i])
			else:
				_change(i, 1)


func _change(i: int, dir: int) -> void:
	match ids[i]:
		"sound":
			GameManager.set_sound_level(clampi(GameManager.sound_level + dir * 10, 0, 100))
		"bright":
			GameManager.set_brightness(GameManager.brightness + dir)
		"sens":
			GameManager.mouse_sensitivity = clampf(snappedf(GameManager.mouse_sensitivity + dir * 0.1, 0.1), 0.3, 2.5)
		"gfx":
			var order := ["low", "medium", "high", "ultra"]
			var at := order.find(GameManager.graphics_quality)
			GameManager.set_graphics_quality(order[posmod(at + dir, order.size())])
		"vhs":
			GameManager.set_vhs_enabled(not GameManager.vhs_enabled)
			VHSOverlay.glitch(0.6)
		"dyn":
			GameManager.set_dynamic_resolution(not GameManager.dynamic_resolution)
		"res":
			var modes: Array = GameManager.RESOLUTION_MODES
			GameManager.set_resolution_mode(modes[posmod(modes.find(GameManager.resolution_mode) + dir, modes.size())])
		"models":
			GameManager.toggle_legacy_graphics()
	_commit(ids[i])


func _commit(id: String) -> void:
	GameManager.save_settings()
	refresh()
	changed.emit(id)


func _value(id: String) -> String:
	match id:
		"sound":
			return str(GameManager.sound_level)
		"bright":
			return str(GameManager.brightness)
		"sens":
			return "%.1f" % GameManager.mouse_sensitivity
		"gfx":
			var names := {"ultra": "УЛЬТРА", "high": "ВЫСОКАЯ", "medium": "СРЕДНЯЯ", "low": "НИЗКАЯ"}
			return "<  %s  >" % names.get(GameManager.graphics_quality, "ВЫСОКАЯ")
		"vhs":
			return "ВКЛ" if GameManager.vhs_enabled else "ВЫКЛ"
		"dyn":
			return "ВКЛ" if GameManager.dynamic_resolution else "ВЫКЛ"
		"res":
			return "<  %s  >" % ("АВТО" if GameManager.resolution_mode == "auto" else GameManager.resolution_mode)
		"models":
			return "<  %s  >" % ("РЕТРО" if GameManager.is_legacy_graphics else "РЕАЛИЗМ")
	return ""


func refresh() -> void:
	if _desc == null:
		return
	for i in range(ids.size()):
		var on := i == index
		_bars[i].visible = on
		_labels[i].add_theme_color_override("font_color", COLOR_BRIGHT if on else COLOR_DIM)
		_values[i].add_theme_color_override("font_color", COLOR_BRIGHT if on else COLOR_VALUE)
		_values[i].text = _value(ids[i])
	for id in _segments:
		var filled: int = ceili(GameManager.sound_level / 10.0) if id == "sound" else GameManager.brightness
		for s in range(10):
			_segments[id][s].color = COLOR_BRIGHT if s < filled else Color(1, 1, 1, 0.16)
	_desc.text = ROWS[ids[index]][1]
