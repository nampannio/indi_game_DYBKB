extends Node

# Концовка целиком: лес → Сэм → очаг → плохая концовка и возврат → череп → рассвет → заправка → меню.
# Прицел наводится по-настоящему (луч игрока), кат-сцены пропускаются (как Esc).
# Запуск (нужно окно): --path game res://scratch/test_ending.tscn -- out=<папка>
# С ключом secret: в финале игрок оборачивается.
const SaveGame := preload("res://scripts/SaveGame.gd")
const MAIN := "res://scenes/Main.tscn"
const MENU := "res://scenes/Menu.tscn"
var failures := 0
var out_dir := ""
var secret := false


func check(value: bool, message: String) -> void:
	print(("PASS: " if value else "FAIL: ") + message)
	if not value:
		failures += 1


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func shot(file: String) -> void:
	if out_dir != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))


func scene() -> Node:
	return get_tree().current_scene


func player() -> Node3D:
	return GameManager.player_ref if is_instance_valid(GameManager.player_ref) else null


func free_to_move() -> bool:
	return player() != null and player().get("is_in_cutscene") != true


# Ждёт условия, пропуская кат-сцены (в том числе поверх игры). Записывает, какие были
var seen: Array[String] = []
func until(cond: Callable, timeout := 60.0) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		for n in get_tree().root.get_children():
			if n is Cutscene and not n.skipping and n.t > 0.4:
				seen.append(String(n.name))
				n.skip()
		await wait(0.1)
		t += 0.1
	return false


func aim(target: Vector3, from: Vector3) -> Node:
	var p := player()
	p.global_position = from
	p.set("velocity", Vector3.ZERO)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var view := get_viewport().get_camera_3d()
	var d := target - view.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	(p.get("head") as Node3D).rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	for i in 4:
		await get_tree().physics_frame
	return p.call("_get_interactable")


func use(spot: Node, target: Vector3, from: Vector3, label: String) -> void:
	var got := await aim(target, from)
	check(got == spot, "Прицел берёт: %s (%s, «%s», %s)" % [label, got, got.get("hint") if got else "", got.get("global_position") if got else ""])
	spot.call("interact", player())


# Без окна кадры не рисуются, а смена сцен ждёт нарисованного кадра
func _process(_d: float) -> void:
	if DisplayServer.get_name() == "headless":
		RenderingServer.frame_post_draw.emit()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out_dir = a.substr(4)
		if a == "secret":
			secret = true
	_start.call_deferred()


func _start() -> void:
	reparent(get_tree().root)
	GameManager.active_map_path = "res://scenes/Лесная_тропа.json"
	get_tree().change_scene_to_file(MAIN)
	check(await until(func(): return scene() and scene().get_node_or_null("CraneHouseHearth") != null and player() != null), "Лес главы 4 загружен")
	await wait(1.5)
	var sam: Node = scene().get_node("CraneHouseSam")
	var h: Node = scene().get_node("CraneHouseHearth")
	check(h.phase == 0 and h._hearth == null, "До освобождения Сэма очаг не работает")

	await use(sam._spot, CraneHouse.ELDER + Vector3(0, 0.9, 0), Vector3(-0.9, 0.15, -1.7), "Сэм")
	check(await until(func(): return h.phase == 1 and free_to_move()), "Сэм свободен, началась глава 5")
	await wait(1.0)
	check(h._missions.current_text() == "Собери сухие доски для очага", "Задача: %s" % h._missions.current_text())
	await shot("01_hearth_cold.png")

	# Из дома не выйти
	player().global_position = Vector3(2.3, 0.15, 1.2)
	player().rotation.y = -PI * 0.5
	Input.action_press("move_forward")
	await wait(1.5)
	Input.action_release("move_forward")
	check(player().global_position.x < 3.0, "Дверь закрыта, пока снаружи оно (x=%.2f)" % player().global_position.x)

	# Без досок огня нет
	var at_hearth := Vector3(-1.5, 0.15, 0.95)
	await use(h._hearth, Vector3(-2.35, 0.8, 0.0), at_hearth, "холодный очаг")
	await wait(0.5)
	check(h._fuel == 0 and h.phase == 1 and h._sub.text.contains("доски"), "Без досок очаг не горит: %s" % h._sub.text)
	var stand := {"board_window": Vector3(-0.55, 0.15, -1.45), "board_door": Vector3(2.15, 0.15, -1.0), "board_wall": Vector3(1.3, 0.15, 1.5)}
	for key: String in stand:
		var at: Vector3 = h.BOARDS[key][0] + Vector3(0, 0.1, 0)
		await aim(at, stand[key])
		await shot("01_%s.png" % key)
		await use(h.spots[key], at, stand[key], key)
		await wait(0.4)
		if h.boards == 2:
			check(is_instance_valid(h._deer), "После второй доски в окне олень")
			var eyes: Vector3 = h._deer_eyes
			await aim(eyes, Vector3(1.7, 0.15, -1.0) if eyes.z > 0.0 else Vector3(1.7, 0.15, 1.2))
			await wait(0.35)
			await shot("01_deer.png")
			check(await until(func(): return not is_instance_valid(h._deer), 3.0), "Посмотрел — его уже нет")
	check(h.boards == 3 and h._missions.current_text() == "Разожги очаг", "Доски собраны, задача: %s" % h._missions.current_text())
	for i in 5:
		await use(h._hearth, Vector3(-2.35, 0.8, 0.0), at_hearth, "очаг: %s" % h._hearth.hint)
		await wait(0.15)
		await shot("01_light_%d.png" % i)
		await until(func(): return not h._busy, 5.0)
	check(await until(func(): return h.phase == 2), "С третьего раза занялось, зовут голоса")
	h._hearth.interact()
	check(h.phase == 2 and not h.hot, "Пока огонь слабый, череп не бросить")
	await wait(1.9)
	check(h._voices.playing and h._sub.text.begins_with("ГОЛОС"), "Голоса звучат, есть субтитр: %s" % h._sub.text)
	await aim(Vector3(-2.5, 0.7, 0.0), Vector3(-1.3, 0.15, 1.2))
	await shot("02_hearth_fire.png")
	check((h._hearth.get_interaction_hint() as String).contains("Бросить череп"), "У очага: бросить череп")
	check(await until(func(): return h.hot, 12.0), "Огонь набрал силу")
	await wait(1.0)
	check(h._missions.current_text() == "Брось череп в огонь", "Задача: %s" % h._missions.current_text())

	# Плохая концовка и возврат
	await use(h._answers[0], Vector3(2.72, 1.2, 1.2), Vector3(1.7, 0.15, 1.6), "дверь: ответить")
	check(await until(func(): return h._choice.visible), "Ответил: плохая концовка, потом выбор")
	check("BadEnding" in seen, "Сыграла BadEnding")
	await wait(0.6)
	check(Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE, "Курсор виден, кнопки можно нажать")
	await shot("03_choice.png")
	(h._choice.get_child(0) as Button).pressed.emit()
	await wait(1.2)
	check(free_to_move() and h.phase == 2 and h._black.color.a < 0.05, "Вернулся к очагу")
	for i in 2:
		var w: Vector3 = [CraneHouse.WIN_L, CraneHouse.WIN_R][i]
		var got := await aim(w, Vector3(w.x - 0.1, 0.15, signf(w.z) * 1.55))
		check(got == h._answers[i + 1], "Прицел берёт: окно %d (%s)" % [i + 1, got])

	# Хорошая: череп в огонь → Крейн → рассвет → заправка
	await use(h._hearth, Vector3(-2.35, 0.8, 0.0), Vector3(-1.5, 0.15, 0.95), "очаг: череп")
	check(await until(func(): return scene() and scene().get_node_or_null("FinaleStation") != null and player() != null, 120.0), "Дошли до финала на заправке")
	check("Ch5Crane" in seen and "Ch5Dawn" in seen, "Сыграли Ch5Crane и Ch5Dawn")
	var f: Node = scene().get_node("FinaleStation")
	await wait(6.4)
	check(free_to_move() and f._black.color.a < 0.05, "На заправке управление у игрока")
	check((f.car.get_node_or_null("SamAsleep") as Node3D) != null and String(f._sub.text).contains("Сэм спит"), "Сэм спит в машине, Итан говорит об этом")
	check(f.station.clock == SaveGame.CHAPTERS["finale"]["clock"], "Часы в магазине идут вместе с историей: %s" % f.station.clock)
	await shot("04_station.png")
	# Объявление о Сэме снимать не обязательно
	await use(f._poster_spot, GasStation.SAM_POSTER, Vector3(20.6, 0.15, 2.7), "объявление о Сэме")
	await wait(0.2)
	check(not f._poster.visible and f.phase == 0, "Объявление снято, история ждёт")
	check(await aim(GasStation.SAM_POSTER, Vector3(20.6, 0.15, 2.7)) != f._poster_spot, "Второй раз снять нечего")
	await use(f._door_out, Vector3(21.78, 1.3, -3.3), Vector3(20.6, 0.15, -3.3), "вход в магазин")
	check(await until(func(): return f.phase == 1 and not f._busy), "Вошёл в магазин")
	await use(f._counter, Vector3(24.86, 1.4, 1.45), Vector3(23.6, 0.2, 1.4), "прилавок")
	check(await until(func(): return f.phase == 2 and not f._busy), "Заплатил, вышел")
	await wait(0.3)
	check(not String(GameManager.ui_ref.interact_lbl.text).contains("деньги"), "Подсказка у прилавка погасла: «%s»" % GameManager.ui_ref.interact_lbl.text)
	# Идёт к машине спиной к лесу
	var to: Vector3 = f.Fin.CAR_DOOR
	player().global_position = to + Vector3(4.6, 0.2, 0.0)
	player().rotation.y = PI * 0.5
	check(await until(func(): return f.phase == 3, 5.0), "На полпути позвали: «Марта…»")
	if secret:
		await wait(1.0)
		var d: Vector3 = f.Fin.DEER_AT - player().global_position
		player().rotation.y = atan2(-d.x, -d.z)
	else:
		await wait(1.0)
		check(f.phase == 3, "Не обернулся: секрет не сработал")
		await use(f._car_spot, f.Fin.CAR_AT + Vector3(0.9, 1.2, 0.3), to + Vector3(0.9, 0.25, 0.2), "машина")
	check(await until(func(): return scene() and scene().scene_file_path == MENU, 60.0), "«КОНЕЦ», главное меню")
	check(GameManager.get_meta("finale_secret") == secret, "Концовка: %s" % ("обернулся" if secret else "уехал"))
	check("Credits" in seen, "После финала идут титры")
	check(SaveGame.saved() == "", "Сохранение стёрто: продолжать нечего")
	var found := SaveGame.endings()
	check("family" in found and ("turned" if secret else "away") in found and found.size() == 2, "Концовки запомнены: %s" % [found])
	await wait(1.5)
	check(Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE, "В меню виден курсор")
	print("Кат-сцены: ", seen)
	print("ИТОГ: %s, ошибок %d" % ["OK" if failures == 0 else "ЕСТЬ ОШИБКИ", failures])
	get_tree().quit(failures)
