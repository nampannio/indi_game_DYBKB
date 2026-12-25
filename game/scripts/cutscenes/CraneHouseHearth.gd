extends "res://scripts/StoryChapter.gd"

# Глава 5 в игре: очаг в доме Крейна (ставит Main рядом с CraneHouseSam на картах
# «Дом Крейна» и «Лесная тропа»). Начинается по сигналу CraneHouseSam.sam_freed.
#   1. «Собери сухие доски»: три места в доме. Снаружи вокруг дома ходят копыта, выйти
#      нельзя; после второй доски в окно заглядывает чёрный олень.
#   2. «Разожги очаг»: доски, керосин отца, зажигалка из подвала (не с первого раза).
#   3. Огонь набирает силу, а за стенами зовут голоса отца и Сэма (voices_outside). Выбор:
#        — у очага «Бросить череп в огонь» → кат-сцена Ch5Crane (реплика «Ты не мой отец»,
#          бросок, «Назвать имя») → Ch5Dawn → карта «Заправка» (FinaleStation) → «КОНЕЦ»;
#        — у двери или окна «Ответить» → BadEnding. После неё можно вернуться к очагу
#          или выйти в меню.
# Реплики голосов — те же, что записаны в voices_outside.wav (generate_cutscene_audio.js).

signal ended(good: bool)

enum Phase { WAIT, LIGHT, VOICES, END }
enum Fuel { NONE, WOOD, KEROSENE }

const CRANE := "res://scenes/cutscenes/Ch5Crane.tscn"
const DAWN := "res://scenes/cutscenes/Ch5Dawn.tscn"
const SaveGame := preload("res://scripts/SaveGame.gd")
const BAD := "res://scenes/cutscenes/BadEnding.tscn"
const MAIN := "res://scenes/Main.tscn"
const MENU := "res://scenes/Menu.tscn"
const FINALE_MAP := "res://scenes/Заправка.json"

const PhotoView := preload("res://scripts/PhotoView.gd")

const FIRE_AT := Vector3(-2.68, 0.1, 0.0)
const BY_HEARTH := Vector3(-1.6, 0.15, 1.0)    # куда игрок возвращается после плохой концовки
const VOICES_EVERY := 13.0
const HOT_AFTER := 9.0          # столько огонь разгорается: голоса успевают позвать
const FLICKS := 3               # с какого раза загорается зажигалка
# Где лежат сухие доски: место и поворот
const BOARDS := {
	"board_window": [Vector3(-1.15, 0.03, -2.1), 8.0],
	"board_door": [Vector3(2.5, 0.03, 0.0), 84.0],
	"board_wall": [Vector3(0.55, 0.03, 2.1), -5.0],
}
# [секунда внутри записи, кто, что]
const VOICE_LINES := [
	[0.2, "ГОЛОС ОТЦА", "Ответь мне, сынок. Один раз."],
	[2.2, "ГОЛОС СЭМА", "Брат, мне страшно. Не бросай меня опять."],
	[4.6, "ГОЛОС ОТЦА", "Итан, сынок. Это же я."],
]

var phase: int = Phase.WAIT
var fire: CutsceneKit.Fire
var boards := 0
var hot := false                 # огонь набрал силу, череп можно бросать

var _hearth: StorySpot
var _answers: Array[Area3D] = []
var _choice: VBoxContainer
var _fire_snd: AudioStreamPlayer3D
var _voices: AudioStreamPlayer
var _fuel: int = Fuel.NONE
var _flicks := 0
var _fire_t := 0.0
var _voice_t := 0.0
var _voice_line := 0
var _voice_on := false
var _hoof_t := 1.5
var _hoof_a := 0.0
var _hoof_i := 0
var _piles: Dictionary = {}
var _deer: Node3D
var _deer_eyes := Vector3.ZERO
var _watched := 0.0
var _door_t := 0.0
var _photo_view: CanvasLayer
var _snapshot_seen := false


func _ready() -> void:
	name = "CraneHouseHearth"
	_build_ui()
	_layer.layer = 90
	_build_choice()
	_voices = AudioStreamPlayer.new()
	if ResourceLoader.exists(CUT + "voices_outside.wav"):
		_voices.stream = load(CUT + "voices_outside.wav")
	_voices.volume_db = -7.0
	add_child(_voices)
	_build_boards()
	var photo := CraneHouse.snapshot(self)
	_spot("snapshot", CraneHouse.SNAPSHOT + Vector3(0.05, 0.0, 0.0), Vector3(0.16, 0.2, 0.26), "Рассмотреть снимок", _on_snapshot)
	_outline("snapshot", photo)
	var sam := get_parent().get_node_or_null("CraneHouseSam")
	if sam:
		sam.connect("sam_freed", start)


# Сэм освобождён: начинается глава 5
func start() -> void:
	if phase != Phase.WAIT:
		return
	phase = Phase.LIGHT
	_player = GameManager.player_ref
	_block_door()
	_spot("hearth", Vector3(-2.2, 0.75, 0.0), Vector3(0.3, 1.3, 1.3), "Разжечь огонь", _on_hearth)
	_hearth = spots["hearth"]
	for key: String in BOARDS:
		_spot(key, BOARDS[key][0] + Vector3(0, 0.12, 0), Vector3(0.8, 0.34, 0.5) if key != "board_door" else Vector3(0.5, 0.34, 0.8), "Взять доски", _on_board.bind(key))
		_outline(key, _piles[key])
	# Список задач главы 4 ещё гаснет на том же месте
	await get_tree().create_timer(0.7, false).timeout
	if phase == Phase.END:
		return
	_missions = MissionTracker.new()
	_missions.setup([
		{"text": "Собери сухие доски для очага", "done": func(): return boards >= BOARDS.size()},
		{"text": "Разожги очаг", "done": func(): return phase >= Phase.VOICES},
		{"text": "Не отвечай голосам. Жди, пока огонь наберёт силу", "done": func(): return hot},
		{"text": "Брось череп в огонь", "done": func(): return phase == Phase.END},
	])
	add_child(_missions)


func _process(delta: float) -> void:
	if phase == Phase.WAIT or phase == Phase.END:
		return
	_watch_deer(delta)
	if _busy:
		return
	_hooves(delta)
	if phase == Phase.LIGHT:
		_at_door(delta)
	else:
		_call_voices(delta)
		_fire_t += delta
		if not hot and _fire_t >= HOT_AFTER:
			hot = true
			create_tween().tween_property(fire, "level", 1.35, 1.2)
			_play_at(CUT + "fire_ignite.wav", -10.0, FIRE_AT)


# Такой же снимок, как в комнате отца, только лицо никто не зачёркивал
func _on_snapshot() -> void:
	if _busy:
		return
	if is_instance_valid(_photo_view):
		_photo_view.call("lower")
		return
	_photo_view = PhotoView.open(self, PhotoView.BEFORE, 8.6)
	_say("Наш снимок. Такой же, как у папы. Только здесь лицо никто не зачёркивал.", 4.2)
	if _snapshot_seen:
		return
	_snapshot_seen = true
	await get_tree().create_timer(4.6, false).timeout
	if is_instance_valid(_photo_view) and not _busy:
		_say("Я не знаю этого человека. А он держит меня за плечо.", 3.8)


# ── Доски ──
func _on_board(key: String) -> void:
	if not spots.has(key):
		return
	_drop_spot(key)
	(_piles[key] as Node3D).visible = false
	boards += 1
	_play_at(CUT + "hand_slide_wood.wav", -2.0, BOARDS[key][0])
	_play(SFX + "bag_item_select.wav", -10.0)
	match boards:
		1:
			_say("Сухие. Гореть будут.", 1.8)
		2:
			_peek()
		3:
			_say("Хватит. К очагу.", 1.8)


# Копыта смолкают, и в окно смотрит чёрный олень. Взгляд на него ничего не меняет:
# бабушка велела не останавливаться
func _peek() -> void:
	var eye := _player.global_position + Vector3(0, 1.6, 0)
	var left: bool = eye.distance_to(CraneHouse.WIN_L) > eye.distance_to(CraneHouse.WIN_R)
	var win := CraneHouse.WIN_L if left else CraneHouse.WIN_R
	var out := -1.0 if left else 1.0
	_deer = CutsceneKit.deer(self, 2.25)
	var model := _deer.get_child(0)
	var points: Array = model.get("eye_points")
	var at: Vector3 = (points[0] + points[1]) * 0.5
	_deer.rotation.y = 0.0 if left else PI
	_deer_eyes = Vector3(win.x, at.y, win.z + out * 0.16)
	# Глаза оказываются в проёме окна, всё остальное за стеной
	_deer.position = _deer_eyes - _deer.basis * at
	# Лунная дымка за окном: без неё чёрная морда сливается с ночью
	var haze := CutsceneKit.haze(_deer, Vector2(4.0, 3.0), 0.75)
	CutsceneKit.face_haze(haze, _deer_eyes, _player.global_position)
	_watched = 0.0
	_hoof_t = 7.0
	_play_at(CUT + "grass_rustle.wav", 4.0, _deer_eyes)
	get_tree().create_timer(0.8, false).timeout.connect(func() -> void:
		if is_instance_valid(_deer):
			_play_at(CUT + "creature_breath.wav", 4.0, _deer_eyes))


func _watch_deer(delta: float) -> void:
	if not is_instance_valid(_deer):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var to := _deer_eyes - cam.global_position
	if (-cam.global_basis.z).angle_to(to) < deg_to_rad(26.0):
		_watched += delta
	if _watched < 0.9 and to.length() > 1.3:
		return
	_deer.queue_free()
	_deer = null
	VHSOverlay.glitch(0.9)
	_play(CUT + "freeze_hit.wav", -8.0)
	_play_at(CUT + "body_shift.wav", 2.0, _deer_eyes)
	_say("(про себя) Не останавливаться.", 2.0)
	_hoof_t = 1.6


# Наружу нельзя: проём пустой, но за ним ходят копыта
func _at_door(delta: float) -> void:
	_door_t -= delta
	if _door_t > 0.0 or not is_instance_valid(_player):
		return
	var p := _player.global_position
	if p.x > 2.3 and absf(p.z - CraneHouse.DOOR.z) < 0.55:
		_door_t = 14.0
		_say("Оно ходит у самого порога. Наружу нельзя.", 2.4)


# ── Очаг ──
func _on_hearth() -> void:
	if _busy:
		return
	if phase == Phase.LIGHT:
		_light()
	elif phase == Phase.VOICES:
		if hot:
			_throw_skull()
		else:
			_say("Рано. Пусть разгорится.", 1.8)


func _light() -> void:
	if boards < BOARDS.size():
		_say("Одну золу не разжечь. Нужны сухие доски.", 2.4)
		return
	_busy = true
	match _fuel:
		Fuel.NONE:
			_lay_wood()
			_play_at(CUT + "lid_push.wav", -4.0, FIRE_AT)
			await get_tree().create_timer(0.7, false).timeout
			_fuel = Fuel.WOOD
			_hearth.hint = "[ЛКМ / E]  Облить керосином"
		Fuel.WOOD:
			_play_at(SFX + "kerosene_pour.wav", -2.0, FIRE_AT)
			_say("Папин керосин. Займётся сразу.", 2.2)
			await get_tree().create_timer(2.0, false).timeout
			_fuel = Fuel.KEROSENE
			_hearth.hint = "[ЛКМ / E]  Чиркнуть зажигалкой"
		Fuel.KEROSENE:
			await _flick()
	_busy = false


# Искра есть, огня нет. На второй раз в стену бьёт снаружи
func _flick() -> void:
	_flicks += 1
	_play_at(SFX + "lighter_flick.wav", 0.0, FIRE_AT + Vector3(0.35, 0.4, 0))
	var spark := OmniLight3D.new()
	spark.light_color = Color(1.0, 0.72, 0.4)
	spark.light_energy = 2.2
	spark.omni_range = 2.4
	add_child(spark)
	spark.position = FIRE_AT + Vector3(0.45, 0.45, 0.0)
	var tw := create_tween()
	tw.tween_property(spark, "light_energy", 0.0, 0.22).set_delay(0.06)
	tw.tween_callback(spark.queue_free)
	if _flicks >= FLICKS:
		await get_tree().create_timer(0.2, false).timeout
		await _ignite()
		return
	await get_tree().create_timer(0.45, false).timeout
	if _flicks == 2:
		_play_at(CUT + "hoof_wood_2.wav", 9.0, CraneHouse.DOOR + Vector3(0, 1.2, 0))
		_play_at(CUT + "body_slump.wav", 5.0, CraneHouse.DOOR + Vector3(0, 1.2, 0))
		CutsceneKit.debris(self, Vector3(-0.4, 2.3, 0.4), Vector3(1.8, 0.05, 1.6), 60, Color(0.3, 0.27, 0.23), 0.014, 1.4).emitting = true
		if _player.has_method("apply_cough_camera_trauma"):
			_player.call("apply_cough_camera_trauma", 0.35, 0.5)
		_say("Ну же… Ну!", 1.4)


func _ignite() -> void:
	if is_instance_valid(_deer):
		_deer.queue_free()
	_play_at(CUT + "fire_ignite.wav", -2.0, FIRE_AT)
	fire = CutsceneKit.fire(self, FIRE_AT, 1.0)
	fire.level = 0.1
	create_tween().tween_property(fire, "level", 0.85, 1.4)
	_fire_snd = _fire_loop()
	await get_tree().create_timer(1.6, false).timeout
	_hearth.hint = "[ЛКМ / E]  Бросить череп в огонь"
	var i := 0
	for at in [[Vector3(2.72, 1.1, CraneHouse.DOOR.z), Vector3(0.2, 2.0, 1.0)], [CraneHouse.WIN_L + Vector3(0, 0, 0.28), Vector3(1.1, 1.1, 0.2)], [CraneHouse.WIN_R + Vector3(0, 0, -0.28), Vector3(1.1, 1.1, 0.2)]]:
		_spot("answer_%d" % i, at[0], at[1], "Ответить", _on_answer)
		_answers.append(spots["answer_%d" % i])
		i += 1
	phase = Phase.VOICES
	_voice_t = VOICES_EVERY - 1.0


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
	SaveGame.add_ending("family")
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
	if is_instance_valid(_player):
		_player.global_position = BY_HEARTH
		_player.rotation.y = atan2(BY_HEARTH.x - FIRE_AT.x, BY_HEARTH.z - FIRE_AT.z)
		var head = _player.get("head")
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
			_say_as(l[1], l[2], 1.9)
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
	_play_at(CUT + "hoof_ground_%d.wav" % (_hoof_i % 4 + 1), -5.0, Vector3(cos(_hoof_a) * 4.6, 0.1, sin(_hoof_a) * 4.1))


func _hush() -> void:
	_voice_on = false
	_voices.stop()
	if _fire_snd:
		_fire_snd.stop()
	_sub.call("clear")


# ── Мелочи ──
func _lock(on: bool) -> void:
	if is_instance_valid(_player):
		_player.set("is_in_cutscene", on)
		_player.set("velocity", Vector3.ZERO)


func _fire_loop() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var w := (load(CUT + "fire_loop.wav") as AudioStreamWAV).duplicate() as AudioStreamWAV
	if w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = int(w.get_length() * w.mix_rate)
	p.stream = w
	p.volume_db = -8.0
	p.unit_size = 6.0
	p.max_distance = 60.0
	add_child(p)
	p.position = FIRE_AT
	p.play()
	return p


# ── Постройка ──
func _wood() -> StandardMaterial3D:
	return CutsceneKit.tmat("board_weathered.png", Color(0.42, 0.34, 0.27), 1.6)


# Три кучки обломков крыши и ставен: сухие, лежат внутри
func _build_boards() -> void:
	var wood := _wood()
	for key: String in BOARDS:
		var pile := CutsceneKit.node(self, BOARDS[key][0], Vector3(0, BOARDS[key][1], 0), key)
		for b in [[0.78, 0.13, Vector3(0, 0.0, -0.07), 3.0], [0.66, 0.1, Vector3(0.05, 0.0, 0.09), -7.0], [0.7, 0.11, Vector3(-0.02, 0.036, 0.01), 14.0]]:
			CutsceneKit.box(pile, Vector3(b[0], 0.032, b[1]), b[2], wood, Vector3(0, b[3], 0))
		_piles[key] = pile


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
	var wood := _wood()
	for i in 4:
		CutsceneKit.box(self, Vector3(0.46, 0.05, 0.08), FIRE_AT + Vector3(0.02, 0.02 + i * 0.045, -0.12 + i * 0.08), wood, Vector3(0, 60 + i * 37, 0))


func _build_choice() -> void:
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
