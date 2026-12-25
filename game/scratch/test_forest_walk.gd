extends Node

# Глава 4, дорога через лес: каждое из трёх правил нарушаем, потом проходим честно.
# Идёт пешком, как игрок: клавиша «вперёд» и взгляд вдоль тропы.
# Запуск: --path game --headless --fixed-fps 60 res://scratch/test_forest_walk.tscn [-- part=a|b]
const SAVE := preload("res://scripts/SaveGame.gd")
var failures := 0
var w: Node
var pl: CharacterBody3D
var look := "ahead"        # ahead — вперёд по тропе, back — назад, stop — стоять лицом вперёд


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		failures += 1


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func until(c: Callable, t: float) -> bool:
	var t0 := 0.0
	while not c.call():
		await get_tree().physics_frame
		t0 += get_physics_process_delta_time()
		if t0 > t:
			return false
	return true


# Без окна кадры не рисуются, а смена сцены их ждёт
func _process(_d: float) -> void:
	if DisplayServer.get_name() == "headless":
		RenderingServer.frame_post_draw.emit()


func _physics_process(_d: float) -> void:
	if not is_instance_valid(w) or not is_instance_valid(pl) or w._busy or w.modal_open or pl.get("is_in_cutscene") == true:
		Input.action_release("move_forward")
		return
	var s: float = w.along(pl.global_position)
	var to: Vector3 = w.point(s + 2.5) - pl.global_position
	if look == "back":
		to = w.point(maxf(0.0, s - 6.0)) - pl.global_position
	pl.rotation.y = atan2(-to.x, -to.z)
	if look == "ahead":
		Input.action_press("move_forward")
	else:
		Input.action_release("move_forward")


func key(code: int) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = on
		Input.parse_input_event(e)


func jump_to(s: float) -> void:
	var p: Vector3 = w.point(s)
	pl.global_position = p + Vector3(0, 0.1, 0)
	pl.velocity = Vector3.ZERO


func caught(rule: String, limit: float) -> bool:
	var fails: int = w.fails
	if not await until(func(): return w._busy, limit):
		return false
	await until(func(): return w.fails > fails and not w._busy, 14.0)
	return w.fails == fails + 1 and rule != ""


func _start() -> void:
	reparent(get_tree().root)
	var part := "all"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("part="):
			part = a.substr(5)
	get_tree().set_deferred("current_scene", null)
	await get_tree().process_frame
	SAVE.open("ch4")
	while not is_instance_valid(GameManager.player_ref) or get_tree().current_scene == null or get_tree().current_scene.get_node_or_null("ForestWalk") == null:
		await get_tree().process_frame
	var main := get_tree().current_scene
	look = "stop"
	pl = GameManager.player_ref
	var walk: Node = main.get_node("ForestWalk")
	var sam: Node = main.get_node("CraneHouseSam")
	check(await until(func(): return walk.is_physics_processing(), 12.0), "лес готов")
	w = walk
	check(walk.spots.size() == 4 and walk._mark_s.size() == 8, "находок %d, меток %d" % [walk.spots.size(), walk._mark_s.size()])
	check(sam._missions.current_text() == walk.T_WALK, "задача: %s" % sam._missions.current_text())
	check(pl.global_position.distance_to(walk.point(0.0)) < 3.0, "Итан на краю леса %s" % pl.global_position)
	if part in ["all", "a"]:
		await _follow(walk, sam)
	if part in ["all", "b"]:
		await _voice_and_deer(walk, sam)
	print("ИТОГ: ошибок %d" % failures)
	get_tree().quit(1 if failures else 0)


func _follow(walk: Node, sam: Node) -> void:
	# 1. Идёт следом. Обернулся — поймало, и снова у метки
	look = "ahead"
	check(await until(func(): return walk.stage == walk.Stage.FOLLOW, 12.0), "сзади пошли шаги на %.0f м" % walk._s)
	check(await until(func(): return walk._s > 50.0, 12.0), "прошёл 50 м")
	check(walk.enemy.visible and walk._s - walk._tail < 14.0 and walk._s - walk._tail > 3.0 and walk._hoof > 0, "оно идёт сзади в %.1f м" % (walk._s - walk._tail))
	await wait(0.7)
	check(sam._missions.current_text() == walk.T_FOLLOW, "задача: %s" % sam._missions.current_text())
	look = "stop"
	var gap: float = walk._s - walk._tail
	await wait(9.0)
	check(not walk._busy and walk._s - walk._tail < gap and walk._s - walk._tail > 1.5, "стоит спиной: подошло на %.1f м, но не трогает" % (walk._s - walk._tail))
	look = "back"
	await wait(0.6)
	look = "stop"
	await wait(0.6)
	check(not walk._busy and walk.fails == 0, "короткий взгляд назад прощает")
	look = "back"
	check(await caught("3", 4.0), "обернулся и смотрел — поймало")
	look = "stop"
	check(walk.stage == walk.Stage.CALM and absf(walk.along(pl.global_position) - 42.0) < 4.0, "снова у метки: %.0f м" % walk.along(pl.global_position))
	check(not walk.enemy.visible and pl.get("flashlight_on") == true and walk._black.color.a < 0.05, "после темноты: свет горит, рядом никого")
	await wait(0.8)
	check(sam._missions.current_text() == walk.T_WALK, "задача вернулась: %s" % sam._missions.current_text())
	look = "ahead"
	check(await until(func(): return walk.stage == walk.Stage.STREAM, 30.0), "дошёл до ручья, не оборачиваясь (%.0f м), поимок %d" % [walk._s, walk.fails])
	check(not walk.enemy.visible, "за ручей оно не пошло")
	look = "stop"
	# 2. Находки
	walk.spots["boot"].interact(pl)
	check(not walk.spots.has("boot"), "ботинок осмотрен")
	jump_to(129.0)
	var home := preload("res://scripts/ForestTrail.gd").JACKET_TREE
	check(pl.global_position.distance_to(home) < 5.0, "куртка в %.1f м от тропы" % pl.global_position.distance_to(home))
	walk.spots["jacket"].interact(pl)
	check(await until(func(): return walk.modal_open, 5.0), "открылась фотография")
	key(KEY_ESCAPE)
	check(await until(func(): return not walk.modal_open and not GameManager.is_backpack_open, 2.0), "закрылась, управление вернулось")
	check("photo" in SAVE.kept, "фотография у Итана")
	SAVE.kept = []
	var cfg := ConfigFile.new()
	cfg.load(SAVE._path())
	check("photo" in Array(cfg.get_value("game", "kept", [])) and cfg.get_value("game", "chapter") == "ch4", "и в сохранении")


func _voice_and_deer(walk: Node, sam: Node) -> void:
	# 3. Голос из леса
	walk.stage = walk.Stage.STREAM
	walk._from = walk.VOICE_FROM
	walk.fails = 0
	jump_to(139.0)
	walk.spots["flashlight"].interact(pl)
	look = "ahead"
	check(await until(func(): return walk.stage == walk.Stage.VOICE, 8.0), "зовёт из леса на %.0f м" % walk._s)
	look = "stop"
	check(walk._lamp.visible and walk._lamp.global_position.distance_to(walk.point(159.0)) > 10.0, "между елями свет")
	check(await until(func(): return walk._prompt.visible, 6.0), "на экране «Ответить»")
	await wait(0.5)
	key(KEY_SPACE)
	check(await caught("2", 1.0), "ответил — поймало")
	check(walk.stage == walk.Stage.STREAM and absf(walk.along(pl.global_position) - 137.5) < 4.0 and not walk._prompt.visible, "снова у метки: %.0f м" % walk.along(pl.global_position))
	look = "ahead"
	await until(func(): return walk.stage == walk.Stage.VOICE, 8.0)
	look = "stop"
	pl.global_position = walk._lamp_at.lerp(walk.point(159.0), 0.4) * Vector3(1, 0, 1) + Vector3(0, 0.1, 0)
	check(await caught("2", 2.0), "пошёл на свет — поймало")
	look = "ahead"
	check(await until(func(): return walk.stage == walk.Stage.QUIET, 20.0), "прошёл мимо и не ответил (%.0f м)" % walk._s)
	check(not walk._lamp.visible and not walk._prompt.visible, "свет погас")
	# 4. Олень на тропе
	check(await until(func(): return walk.stage == walk.Stage.DEER, 8.0), "олень на тропе, до него %.0f м" % pl.global_position.distance_to(walk.deer.global_position))
	await wait(0.8)
	check(sam._missions.current_text() == walk.T_DEER, "задача: %s" % sam._missions.current_text())
	look = "stop"
	check(await caught("1", 10.0), "остановился — бросился")
	check(walk.stage == walk.Stage.QUIET and absf(walk.along(pl.global_position) - 161.5) < 4.0, "снова у метки: %.0f м" % walk.along(pl.global_position))
	look = "ahead"
	check(await until(func(): return walk.stage == walk.Stage.AFTER, 14.0), "прошёл мимо оленя, поимок %d" % walk.fails)
	check(walk.fails == 3, "честный проход без поимок")
	await wait(1.4)
	check(not walk.deer.visible and not walk.enemy.visible and pl.get("flashlight_on") == true, "тропа пустая, свет вернулся")
	look = "stop"
	walk.spots["page"].interact(pl)
	await wait(0.3)
	check(walk.modal_open, "страница дневника открылась")
	key(KEY_ESCAPE)
	await wait(0.4)
	look = "ahead"
	check(await until(func(): return sam._dist() < 13.0, 14.0), "вышел на поляну")
	look = "stop"
	pl.global_position = Vector3(5.0, 0.1, 1.2)
	await wait(1.0)
	check(sam._missions.current_text() == "Войди в дом", "задача: %s" % sam._missions.current_text())
