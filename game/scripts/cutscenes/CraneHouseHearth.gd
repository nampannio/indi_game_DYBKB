extends Node3D

# Глава 5 в игре: очаг в доме Крейна (ставит Main рядом с CraneHouseSam на картах
# «Дом Крейна» и «Лесная тропа»). Начинается по сигналу CraneHouseSam.sam_freed.
#   1. «Разожги очаг»: [ЛКМ / E] у очага. Снаружи вокруг дома ходят копыта, выйти нельзя.
#   2. За стенами зовут голоса отца и Сэма (voices_outside). Выбор игрока:
#        — у очага «Бросить череп в огонь» → кат-сцена Ch5Crane (реплика «Ты не мой отец»,
#          бросок, «Назвать имя») → Ch5Dawn → карта «Заправка» (FinaleStation) → «КОНЕЦ»;
#        — у двери или окна «Ответить» → BadEnding. Сохранений в игре нет, поэтому после неё
#          можно вернуться к очагу или выйти в меню.
# Реплики голосов — те же, что записаны в voices_outside.wav (generate_cutscene_audio.js).

signal ended(good: bool)

enum Phase { WAIT, LIGHT, VOICES, END }

const CRANE := "res://scenes/cutscenes/Ch5Crane.tscn"
const DAWN := "res://scenes/cutscenes/Ch5Dawn.tscn"
const BAD := "res://scenes/cutscenes/BadEnding.tscn"
const MAIN := "res://scenes/Main.tscn"
const MENU := "res://scenes/Menu.tscn"
const FINALE_MAP := "res://scenes/Заправка.json"
const SND := "res://assets/audio/cutscenes/"
const Spot := preload("res://scripts/StorySpot.gd")

const FIRE_AT := Vector3(-2.68, 0.1, 0.0)
const BY_HEARTH := Vector3(-1.6, 0.15, 1.0)    # куда игрок возвращается после плохой концовки
const VOICES_EVERY := 13.0
# [секунда внутри записи, кто, что]
const VOICE_LINES := [
	[0.2, "ГОЛОС ОТЦА", "Ответь мне, сынок. Один раз."],
	[2.2, "ГОЛОС СЭМА", "Брат, мне страшно. Не бросай меня опять."],
	[4.6, "ГОЛОС ОТЦА", "Итан, сынок. Это же я."],
]

var phase: int = Phase.WAIT
var fire: CutsceneKit.Fire

var _missions: MissionTracker
var _hearth: Area3D
var _answers: Array[Area3D] = []
var _layer: CanvasLayer
var _black: ColorRect
var _sub: Label
var _choice: VBoxContainer
var _sub_tween: Tween
var _fire_snd: AudioStreamPlayer3D
var _voices: AudioStreamPlayer
var _busy := false
var _voice_t := 0.0
var _voice_line := 0
var _voice_on := false
var _hoof_t := 1.5
var _hoof_a := 0.0
var _hoof_i := 0


func _ready() -> void:
	name = "CraneHouseHearth"
	_build_ui()
	var sam := get_parent().get_node_or_null("CraneHouseSam")
	if sam:
		sam.connect("sam_freed", start)


# Сэм освобождён: начинается глава 5
func start() -> void:
	if phase != Phase.WAIT:
		return
	phase = Phase.LIGHT
	_block_door()
	_hearth = _spot("Разжечь огонь", _on_hearth, Vector3(-2.2, 0.75, 0.0), Vector3(0.3, 1.3, 1.3))
	# Список задач главы 4 ещё гаснет на том же месте
	await get_tree().create_timer(0.7, false).timeout
	if phase == Phase.END:
		return
	_missions = MissionTracker.new()
	_missions.setup([
		{"text": "Разожги очаг", "done": func(): return phase >= Phase.VOICES},
		{"text": "Не отвечай голосам. Брось череп в огонь", "done": func(): return phase == Phase.END},
	])
	add_child(_missions)


func _process(delta: float) -> void:
	if phase == Phase.WAIT or phase == Phase.END or _busy:
		return
	_hooves(delta)
	if phase == Phase.VOICES:
		_call_voices(delta)


# ── Действия игрока ──
func _on_hearth() -> void:
	if _busy:
		return
	if phase == Phase.LIGHT:
		_light()
	elif phase == Phase.VOICES:
		_throw_skull()


func _light() -> void:
	_busy = true
	_lay_wood()
	_play3d("fire_ignite", FIRE_AT, -4.0)
	fire = CutsceneKit.fire(self, FIRE_AT, 1.0)
	fire.level = 0.1
	create_tween().tween_property(fire, "level", 1.0, 1.4)
	_fire_snd = _play3d("fire_loop", FIRE_AT, -8.0, true)
	await get_tree().create_timer(1.6, false).timeout
	_hearth.hint = "[ЛКМ / E]  Бросить череп в огонь"
	for at in [[Vector3(2.72, 1.1, CraneHouse.DOOR.z), Vector3(0.2, 2.0, 1.0)], [CraneHouse.WIN_L + Vector3(0, 0, 0.28), Vector3(1.1, 1.1, 0.2)], [CraneHouse.WIN_R + Vector3(0, 0, -0.28), Vector3(1.1, 1.1, 0.2)]]:
		_answers.append(_spot("Ответить", _on_answer, at[0], at[1]))
	phase = Phase.VOICES
	_voice_t = VOICES_EVERY - 1.0
	_busy = false


func _throw_skull() -> void:
	_busy = true
	phase = Phase.END
	_lock(true)
	_hush()
	await _fade(1.0, 0.4)
	await Cutscene.overlay(self, CRANE)
	_black.color.a = 1.0
	GameManager.set_meta("ch5_crane_dead", true)
	ended.emit(true)
	# Рассвет, потом финал: заправка через несколько дней
	GameManager.active_map_path = FINALE_MAP
	Cutscene.play(get_tree(), DAWN, MAIN)


func _on_answer() -> void:
	if _busy or phase != Phase.VOICES:
		return
	_busy = true
	_lock(true)
	_hush()
	await _fade(1.0, 0.25)
	await Cutscene.overlay(self, BAD)
	_black.color.a = 1.0
	ended.emit(false)
	_choice.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	(_choice.get_child(0) as Button).grab_focus()


# После плохой концовки: снова у очага, голоса ещё зовут
func _retry() -> void:
	if not _choice.visible:
		return
	_choice.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	var p = GameManager.player_ref
	if is_instance_valid(p):
		p.global_position = BY_HEARTH
		p.rotation.y = atan2(BY_HEARTH.x - FIRE_AT.x, BY_HEARTH.z - FIRE_AT.z)
		var head = p.get("head")
		if head is Node3D:
			head.rotation.x = -0.35
	_voice_t = VOICES_EVERY - 3.0
	if _fire_snd:
		_fire_snd.play()
	await _fade(0.0, 0.8)
	_lock(false)
	_busy = false


func _to_menu() -> void:
	if not _choice.visible:
		return
	_choice.visible = false
	phase = Phase.END
	GameManager.change_scene_fast(MENU)


# ── Голоса и копыта ──
func _call_voices(delta: float) -> void:
	_voice_t += delta
	if not _voice_on and _voice_t >= VOICES_EVERY:
		_voice_t = 0.0
		_voice_line = 0
		_voice_on = true
		if _voices.stream:
			_voices.play()
	if _voice_on:
		if _voice_line < VOICE_LINES.size() and _voice_t >= float(VOICE_LINES[_voice_line][0]):
			var l: Array = VOICE_LINES[_voice_line]
			_say(l[1], l[2], 1.9)
			_voice_line += 1
		if _voice_t > 7.0:
			_voice_on = false


# Медленные копыта обходят дом по кругу
func _hooves(delta: float) -> void:
	_hoof_t -= delta
	if _hoof_t > 0.0:
		return
	_hoof_i += 1
	_hoof_a += 0.13
	_hoof_t = 3.2 if _hoof_i % 9 == 0 else 0.95
	_play3d("hoof_ground_%d" % (_hoof_i % 4 + 1), Vector3(cos(_hoof_a) * 4.6, 0.1, sin(_hoof_a) * 4.1), -5.0)


func _hush() -> void:
	_voice_on = false
	_voices.stop()
	if _fire_snd:
		_fire_snd.stop()
	if _sub_tween:
		_sub_tween.kill()
	_sub.modulate.a = 0.0


# ── Мелочи ──
func _lock(on: bool) -> void:
	var p = GameManager.player_ref
	if is_instance_valid(p):
		p.set("is_in_cutscene", on)
		p.set("velocity", Vector3.ZERO)


func _fade(alpha: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", alpha, dur)
	await tw.finished


func _say(who: String, text: String, hold: float) -> void:
	_sub.text = "%s: %s" % [who, text]
	if _sub_tween:
		_sub_tween.kill()
	_sub_tween = create_tween()
	_sub_tween.tween_property(_sub, "modulate:a", 1.0, 0.2)
	_sub_tween.tween_interval(hold)
	_sub_tween.tween_property(_sub, "modulate:a", 0.0, 0.4)


func _play3d(id: String, pos: Vector3, db: float, looped: bool = false) -> AudioStreamPlayer3D:
	var path := SND + id + ".wav"
	if not ResourceLoader.exists(path):
		return null
	var st: AudioStream = load(path)
	if looped and st is AudioStreamWAV and (st as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED:
		var w := st.duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = int(w.get_length() * w.mix_rate)
		st = w
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.volume_db = db
	p.unit_size = 6.0
	p.max_distance = 60.0
	add_child(p)
	p.position = pos
	p.play()
	if not looped:
		p.finished.connect(p.queue_free)
	return p


# ── Постройка ──
func _spot(action: String, use: Callable, pos: Vector3, size: Vector3) -> Area3D:
	var s: Area3D = Spot.new()
	s.setup(action, use, size)
	add_child(s)
	s.position = pos
	return s


# Снаружи оно: дверной проём закрыт, пока глава не кончится
func _block_door() -> void:
	var body := StaticBody3D.new()
	body.name = "DoorBlock"
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.2, 2.4, 1.2)
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = CraneHouse.DOOR + Vector3(0, 1.2, 0)


# Доски в топке, как в кат-сцене Ch5Crane
func _lay_wood() -> void:
	var wood := CutsceneKit.tmat("board_weathered.png", Color(0.42, 0.34, 0.27), 1.6)
	for i in 4:
		CutsceneKit.box(self, Vector3(0.46, 0.05, 0.08), FIRE_AT + Vector3(0.02, 0.02 + i * 0.045, -0.12 + i * 0.08), wood, Vector3(0, 60 + i * 37, 0))


func _build_ui() -> void:
	_voices = AudioStreamPlayer.new()
	if ResourceLoader.exists(SND + "voices_outside.wav"):
		_voices.stream = load(SND + "voices_outside.wav")
	_voices.volume_db = -7.0
	add_child(_voices)
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", 22)
	_sub.add_theme_color_override("font_color", Color(0.95, 0.95, 0.92))
	_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_sub.add_theme_constant_override("outline_size", 4)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_sub.offset_top = -155.0     # выше строки [ЛКМ / E]
	_sub.offset_bottom = -115.0
	_sub.modulate.a = 0.0
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_sub)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_black)
	_choice = VBoxContainer.new()
	_choice.set_anchors_preset(Control.PRESET_CENTER)
	_choice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_choice.grow_vertical = Control.GROW_DIRECTION_BOTH
	_choice.add_theme_constant_override("separation", 14)
	_choice.visible = false
	_layer.add_child(_choice)
	for b in [["Вернуться к очагу", _retry], ["В главное меню", _to_menu]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.custom_minimum_size = Vector2(320, 48)
		btn.add_theme_font_size_override("font_size", 22)
		btn.pressed.connect(b[1])
		_choice.add_child(btn)
