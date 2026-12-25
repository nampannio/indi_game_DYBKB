extends Node3D

# Общее для глав, которые ведёт один сценарий (подвал, дом ночью, лес): слой с
# субтитрами и затемнением, реплики, звуки, бумажные окна, точки действия.
# Глава наследует этот файл и пишет только свой сюжет.

const StorySpot := preload("res://scripts/StorySpot.gd")
const SFX := "res://assets/audio/"
const CUT := "res://assets/audio/cutscenes/"
const MONSTER := "res://assets/audio/monster/"

var spots: Dictionary = {}
var modal_open := false

var _player: CharacterBody3D
var _missions: MissionTracker
var _busy := false               # идёт постановка: поимка, лаз, переход
var _layer: CanvasLayer
var _black: ColorRect
var _sub: Control
var _modal: Control
var _modal_is_paper := false     # бумагу закрывают ещё и E, и щелчком
var _after_modal: Callable


# ─── Точки действия ─────────────────────────────────────────

func _spot(key: String, pos: Vector3, side: Vector3, action: String, use: Callable) -> void:
	var s := StorySpot.new()
	s.setup(action, use, side)
	add_child(s)
	s.global_position = pos
	spots[key] = s


func _drop_spot(key: String) -> void:
	if spots.has(key):
		(spots[key] as Node).queue_free()
		spots.erase(key)


# Что обводить, когда игрок смотрит на точку
func _outline(key: String, node: Variant) -> void:
	if spots.has(key) and node is Node and is_instance_valid(node):
		(spots[key] as StorySpot).highlight = node


# ─── Окна ───────────────────────────────────────────────────

func _open_modal(panel: Control) -> void:
	_close_modal()
	modal_open = true
	_modal_is_paper = false
	GameManager.is_backpack_open = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(centre)
	centre.add_child(panel)
	_layer.add_child(dim)
	_modal = dim


func _close_modal() -> void:
	if not modal_open:
		return
	modal_open = false
	if is_instance_valid(_modal):
		_modal.queue_free()
	_release_player()


# Игрок опрашивает клавиши в физическом кадре. Если отпустить его сразу, то же нажатие
# E снова откроет записку, а Esc выпустит мышь из окна.
func _release_player() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if modal_open:
		return
	GameManager.is_backpack_open = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _input(event: InputEvent) -> void:
	if not modal_open:
		return
	if _modal_key(event):
		get_viewport().set_input_as_handled()
		return
	# Физическая клавиша: на русской раскладке keycode у E другой
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE, KEY_E, KEY_TAB, KEY_X]:
		if event.physical_keycode == KEY_ESCAPE or (event.physical_keycode == KEY_E and _modal_is_paper):
			_finish_modal()
		get_viewport().set_input_as_handled()
	elif _modal_is_paper and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_finish_modal()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		_finish_modal()
		get_viewport().set_input_as_handled()


# Клавиши самого окна (цифры кодового замка). Истина — нажатие уже разобрано
func _modal_key(_event: InputEvent) -> bool:
	return false


func _finish_modal() -> void:
	_close_modal()
	if _after_modal.is_valid():
		var after := _after_modal
		_after_modal = Callable()
		after.call()


func _panel(width: float, paper: bool) -> VBoxContainer:
	return _panel_with(width, Color(0.82, 0.77, 0.62) if paper else Color(0.09, 0.09, 0.1))


func _panel_with(width: float, color: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = width
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	style.set_content_margin_all(26)
	card.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	card.add_child(column)
	_open_modal(card)
	return column


func _text(value: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = value
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	return l


func _show_paper(title: String, body: String, after: Callable = Callable()) -> void:
	var ink := Color(0.13, 0.1, 0.07)
	var column := _panel(560.0, true)
	_modal_is_paper = true
	column.add_child(_text(title, 15, Color(0.36, 0.28, 0.18)))
	column.add_child(_text(body, 21, ink))
	column.add_child(_text(GameManager.key_names("[Esc / E / ЛКМ]  Закрыть"), 14, Color(0.36, 0.28, 0.18)))
	_after_modal = after


# ─── Звук, реплики, затемнение ──────────────────────────────

func _play(path: String, db: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


# Звук из своего места: шаги наверху, копыта на лестнице, голос у него за спиной
func _play_at(path: String, db: float, at: Vector3) -> void:
	if not ResourceLoader.exists(path):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.volume_db = db
	p.unit_size = 6.0
	p.max_distance = 34.0
	add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)


# Звук по кругу: ветер, сверчки. Громкость потом меняют через _swell
func _loop(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = db
	add_child(p)
	if ResourceLoader.exists(path):
		var stream: AudioStream = load(path)
		if stream is AudioStreamWAV and (stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED:
			stream = stream.duplicate()
			(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(stream as AudioStreamWAV).loop_end = int(stream.get_length() * (stream as AudioStreamWAV).mix_rate)
		p.stream = stream
		p.play()
	return p


func _swell(p: AudioStreamPlayer, db: float, seconds: float) -> void:
	if is_instance_valid(p):
		create_tween().tween_property(p, "volume_db", db, seconds)


# ─── «Ответить»: ловушка, на которую лучше не нажимать ──────

func _make_prompt() -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color(0.95, 0.9, 0.82))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	# Под прицелом, но выше красной строки про дыхание (0.61–0.68)
	l.anchor_top = 0.545
	l.anchor_bottom = 0.545
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	_layer.add_child(l)
	return l


func _pulse_prompt(l: Label, loops: int) -> void:
	l.text = "[Y]  Ответить" if GameManager.is_gamepad else "[Пробел]  Ответить"
	l.visible = true
	l.modulate.a = 0.0
	var tw := l.create_tween().set_loops(loops)
	tw.tween_property(l, "modulate:a", 1.0, 0.7)
	tw.tween_property(l, "modulate:a", 0.45, 0.7)


static func is_answer(event: InputEvent) -> bool:
	return (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE) \
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y)


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 70
	add_child(_layer)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_black)
	_sub = preload("res://scripts/Subtitles.gd").new()
	_layer.add_child(_sub)


func _fade(alpha: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", alpha, seconds)
	await tw.finished


func _say(text: String, hold: float) -> void:
	_say_as("ИТАН", text, hold)


func _say_as(who: String, text: String, hold: float) -> void:
	hold = maxf(hold, preload("res://scripts/GameVoice.gd").play(self, text) + 0.3)
	_sub.call("say", who, text, hold)


func _toast(item: String) -> void:
	if GameManager.ui_ref and GameManager.ui_ref.has_method("show_hint"):
		GameManager.ui_ref.call("show_hint", "Взято: " + item, 2.0)
