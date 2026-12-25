extends Node

# Сквозная проверка переходов между главами, как при игре с «Новой игры».
# Кат-сцены пропускаются (как Esc у игрока), действия внутри глав вызываются напрямую.
# Запуск: --path game --headless res://scratch/test_flow.tscn
const MAIN := "res://scenes/Main.tscn"
const FLOW := preload("res://scripts/cutscenes/PrologueFlow.gd")
var failures := 0


func check(value: bool, message: String) -> void:
	print(("PASS: " if value else "FAIL: ") + message)
	if not value:
		failures += 1


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func scene() -> Node:
	return get_tree().current_scene


func in_main(child: String) -> bool:
	var s := scene()
	return s != null and s.scene_file_path == MAIN and s.get_node_or_null(child) != null and is_instance_valid(GameManager.player_ref)


# Пропускает любые кат-сцены, пока не выполнится условие
func until(cond: Callable, label: String, timeout := 90.0) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			await wait(0.5)
			return true
		var s := scene()
		if s:
			for n in [s] + s.find_children("*", "Node", true, false):
				if n.has_method("skip") and n.get("skipping") == false and n.get("t") != null and float(n.get("t")) > 0.3:
					n.call("skip")
				elif n.scene_file_path == "res://scenes/IntroCutscene.tscn" and n.get("_finished") == false and float(n.get("_t")) > 0.5:
					n.call("_finish")
		await wait(0.25)
		t += 0.25
	if label != "":
			print("  (не дождались: %s; сцена %s)" % [label, scene().scene_file_path if scene() else "?"])
	return false


func player_free(seconds := 20.0) -> bool:
	var t := 0.0
	while t < seconds:
		var p = GameManager.player_ref
		if is_instance_valid(p) and p.get("is_in_cutscene") != true:
			return true
		await until(func(): return false, "", 0.25)
		t += 0.25
	return false


# Без окна кадры не рисуются, а смена сцен ждёт нарисованного кадра
func _process(_d: float) -> void:
	if DisplayServer.get_name() == "headless":
		RenderingServer.frame_post_draw.emit()


func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	reparent(get_tree().root)
	GameManager.reset_state()

	# 1. Новая игра → предыстория → квартира
	FLOW.start_new_game(get_tree())
	check(await until(func(): return in_main("PrologueApartment"), "квартира"), "Новая игра: предыстория, потом квартира Итана")
	check(GameManager.active_map_path.ends_with("Квартира.json"), "Карта квартиры")

	# 2. Звонок → кат-сцена «Звонок» → улица
	FLOW.answer_call(get_tree())
	check(await until(func(): return in_main("StreetCar"), "улица"), "Ответил на звонок: кат-сцена, потом улица")

	# 3. Сел в машину → дорога, заправка, авария → «Шоссе», глава 1
	FLOW.drive_away(get_tree())
	check(await until(func(): return in_main("HighwayChapter") and scene().get_node_or_null("BasementChapter") == null, "шоссе"), "Дорога и авария, потом глава 1 у разбитой машины")
	check(await player_free(), "Глава 1: игрок может ходить")
	var p: Node3D = GameManager.player_ref
	check(p.global_position.distance_to(Vector3(-4.4, 0.6, -241.6)) < 6.0, "Глава 1 начинается у машины (%s)" % p.global_position)
	check(GameManager.has_flashlight, "Фонарик с собой")

	# 4. Конец главы 1 → эпилог (волокут) → подвал, глава 2
	scene().get_node("HighwayChapter").call("_finish")
	check(await until(func(): return in_main("BasementChapter"), "подвал"), "Конец главы 1: эпилог, потом подвал")
	check(await player_free(30.0), "Глава 2: кат-сцена пробуждения кончилась, игрок свободен")
	p = GameManager.player_ref
	check(p.global_position.y < -2.0, "Игрок в подвале (y=%.1f)" % p.global_position.y)

	# 5. Выход через люк → кат-сцена «Лаз» → двор, глава 3
	var basement: Node = scene().get_node("BasementChapter")
	basement.call("_escape")
	check(await until(func(): return scene().get_node_or_null("HouseChapter3") != null, "глава 3"), "Люк: кат-сцена «Лаз», потом глава 3")
	check(await player_free(30.0), "Глава 3: игрок свободен")
	p = GameManager.player_ref
	check(p.global_position.y > -1.0, "Игрок вылез во двор (y=%.1f)" % p.global_position.y)

	# 6. Череп взят → «Это… моё» → бегство из дома → лес, глава 4
	var ch3: Node = scene().get_node("HouseChapter3")
	ch3.call("_on_skull")
	check(await until(func(): return ch3.escape != null and not ch3._busy, "бегство"), "Череп: кат-сцена «Это… моё», потом бегство")
	ch3.escape.call("_on_fence")
	check(await until(func(): return in_main("CraneHouseSam"), "лес"), "Ограда: титр главы 3, потом лес главы 4")
	check(GameManager.active_map_path.ends_with("Лесная_тропа.json"), "Карта «Лесная тропа»")
	check(await player_free(), "Глава 4: игрок свободен")

	print("ИТОГ: %s, ошибок %d" % ["OK" if failures == 0 else "ЕСТЬ ОШИБКИ", failures])
	get_tree().quit(failures)
