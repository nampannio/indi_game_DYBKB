extends Node

# Прохождение главы 1 «Возвращение домой» как игрок: ходьба клавишами, прицел, [E].
# Запуск: --path game res://scratch/play_chapter1.tscn -- out=<папка для снимков>
const MAIN := "res://scenes/Main.tscn"
const MAP := "res://scenes/Шоссе.json"
var out := ""
var player: CharacterBody3D
var ch: Node
var t0 := 0.0
var log_lines: PackedStringArray = []


func note(s: String) -> void:
	var line := "[%6.1f] %s" % [Time.get_ticks_msec() / 1000.0 - t0, s]
	print(line)
	log_lines.append(line)


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func shot(file: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + file)
	note("снимок " + file)


func pos() -> Vector3:
	return player.global_position


func face(target: Vector3) -> void:
	var head: Node3D = player.get("head")
	var from := pos() + Vector3(0, head.position.y, 0)
	var to := target - from
	player.rotation.y = atan2(-to.x, -to.z)
	head.rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.3, 1.3)


# Идёт к точке, держа W. Возвращает true, если дошёл.
func walk_to(target: Vector3, label: String, timeout := 25.0, radius := 0.6) -> bool:
	var stuck_t := 0.0
	var last := pos()
	var tt := 0.0
	while true:
		var cs := 0.0
		while player.get("is_in_cutscene") == true and cs < 40.0:
			Input.action_release("move_forward")
			await get_tree().physics_frame
			cs += get_physics_process_delta_time()
		if cs >= 40.0:
			note("  ВИСИТ is_in_cutscene=true 12 с (paused=%s, hiding=%s, note=%s)" % [get_tree().paused, player.get("is_hiding"), GameManager.is_reading_note])
			player.set("is_in_cutscene", false)
		var flat := Vector2(target.x - pos().x, target.z - pos().z)
		if flat.length() < radius:
			break
		var look := Vector3(target.x, pos().y + 1.5, target.z)
		face(look)
		Input.action_press("move_forward")
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		tt += dt
		stuck_t += dt
		if stuck_t > 1.0:
			if pos().distance_to(last) < 0.15:
				# Упёрся: может, закрытая дверь впереди
				Input.action_release("move_forward")
				var got: Node = player.call("_get_interactable")
				if got and got.has_method("get_door_info"):
					note("  дверь на пути к «%s», открываю" % label)
					press_e()
					await wait(1.0)
				else:
					Input.action_release("move_forward")
					note("  ЗАСТРЯЛ на пути к «%s» в %s" % [label, _v(pos())])
					return false
			last = pos()
			stuck_t = 0.0
		if tt > timeout:
			Input.action_release("move_forward")
			note("  НЕ ДОШЁЛ за %d с до «%s», стою в %s" % [int(timeout), label, _v(pos())])
			return false
	Input.action_release("move_forward")
	await wait(0.15)
	note("дошёл: %s %s" % [label, _v(pos())])
	return true


func walk_path(points: Array, label: String) -> bool:
	for i in points.size():
		if not await walk_to(points[i], "%s #%d" % [label, i]):
			return false
	return true


func press_e(hold := 0.0) -> void:
	Input.action_press("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
	if hold > 0.0:
		await wait(hold)
	Input.action_release("interact")


# Навести прицел на точку и нажать E; вернуть подсказку, которую увидел игрок
func use_at(target: Vector3, label: String) -> String:
	face(target)
	await wait(0.3)
	var got: Node = player.call("_get_interactable")
	var hint := ""
	if got and got.has_method("get_interaction_hint"):
		hint = str(got.call("get_interaction_hint"))
	if got == null:
		note("  ПРИЦЕЛ ПУСТ: «%s» (стою %s)" % [label, _v(pos())])
		return ""
	note("прицел: «%s» → %s" % [label, hint])
	var need_hold: bool = player.call("_needs_hold", got)
	await press_e(1.2 if need_hold else 0.0)
	await wait(0.3)
	return hint


func _v(v: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]


func missions() -> String:
	var mt = ch.get("_missions")
	if mt == null:
		return "?"
	var parts := []
	for c in mt.find_children("*", "Label", true, false):
		if (c as Label).visible and (c as Label).text.strip_edges() != "":
			parts.append((c as Label).text.strip_edges())
	return " | ".join(parts)


func done_keys() -> String:
	return ", ".join(PackedStringArray((ch.get("_done") as Dictionary).keys()))


func subtitle() -> String:
	var l: Label = ch.get("_line")
	return l.text if l else ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	_start.call_deferred()


func _start() -> void:
	reparent(get_tree().root)
	t0 = Time.get_ticks_msec() / 1000.0
	GameManager.reset_state()
	GameManager.active_map_path = MAP
	GameManager.wake_in_basement = false
	get_tree().change_scene_to_file(MAIN)
	await wait(2.0)
	var scene := get_tree().current_scene
	ch = scene.get_node_or_null("HighwayChapter")
	player = GameManager.player_ref
	note("старт: %s, глава=%s" % [_v(pos()), ch != null])
	await shot("01_wake.png")
	var guard := 0.0
	while player.get("is_in_cutscene") == true and guard < 10.0:
		await wait(0.2)
		guard += 0.2
	await wait(0.5)
	note("субтитр: " + subtitle())
	await shot("02_after_wake.png")
	note("задачи: " + missions())

	# 1. От машины к дому
	var wreck_view := pos()
	face(Vector3(-60.0, 2.0, -225.0))
	await wait(0.4)
	await shot("03_look_house.png")
	var ok := await walk_path([Vector3(-30.0, 0, -238.0), Vector3(-45.0, 0, -226.0), Vector3(-48.0, 0, -225.0)], "к дому")
	note("задачи: " + missions() + " | done: " + done_keys())
	note("субтитр: " + subtitle())
	await shot("04_porch.png")
	if not ok:
		player.global_position = Vector3(-48.0, 0.3, -225.0)
		await wait(0.5)
		note("ТЕЛЕПОРТ к крыльцу")

	# 2. Не зовём у двери: Итан должен окликнуть дом сам, когда войдёт
	# 3. Внутрь и по лестнице
	ok = await walk_path([Vector3(-51.6, 0, -225.0), Vector3(-54.6, 0, -225.0), Vector3(-56.0, 0, -223.6)], "в дом")
	await wait(0.3)
	note("ПРОВЕРКА зов без кнопки: called=%s, субтитр: %s" % [ch.get("_done").has("called"), subtitle()])
	await shot("06_inside.png")
	ok = ok and await walk_path([Vector3(-56.0, 0, -228.8), Vector3(-56.2, 0, -230.0)], "лестница")
	note("после лестницы y=%.2f" % pos().y)
	if pos().y < 2.8:
		note("НЕ ПОДНЯЛСЯ на второй этаж — телепорт")
		player.global_position = Vector3(-56.5, 3.55, -230.0)
		await wait(0.4)
	await shot("07_upstairs.png")

	# 4. Комната отца
	ok = await walk_path([Vector3(-58.0, 0, -229.0), Vector3(-58.5, 0, -224.0), Vector3(-61.5, 0, -222.5), Vector3(-65.5, 0, -222.0)], "комната отца")
	note("субтитр: " + subtitle())
	if not (pos().x < -59.3 and pos().z > -225.0):
		note("НЕ ЗАШЁЛ в комнату отца — телепорт")
		player.global_position = Vector3(-65.5, 3.55, -222.0)
		await wait(0.4)
	await shot("08_father_room.png")
	await walk_to(Vector3(-67.4, 0, -221.6), "к кровати", 6.0, 0.4)
	await use_at(Vector3(-69.3, 3.95, -220.7), "кровать")
	await wait(1.0)
	note("субтитр: " + subtitle())
	await shot("09_bed.png")
	note("ПРОВЕРКА подсказка не налезает: снимок 09_bed")
	for c in [[Vector3(-67.45, 4.32, -219.5), "фото"], [Vector3(-64.0, 4.26, -219.5), "дневник"], [Vector3(-63.1, 5.05, -219.35), "календарь"], [Vector3(-63.25, 4.25, -219.62), "диктофон"]]:
		await walk_to(Vector3(c[0].x, 0, -221.2), c[1], 6.0, 0.5)
		await use_at(c[0], c[1])
		await wait(0.8)
		note("субтитр: " + subtitle())
	await shot("10_clues.png")
	await wait(6.0)
	note("задачи: " + missions() + " | done: " + done_keys())

	# 5. Комната Сэма
	ok = await walk_path([Vector3(-61.2, 0, -222.5), Vector3(-58.4, 0, -222.6), Vector3(-58.2, 0, -228.0), Vector3(-61.0, 0, -228.1), Vector3(-65.0, 0, -228.5)], "комната Сэма")
	note("субтитр: " + subtitle() + " | done: " + done_keys())
	await wait(1.5)
	note("ПРОВЕРКА реплика про брата цела через 1.5 с: %s" % subtitle().begins_with("Эх, брат"))
	if not ch.get("_done").has("sam"):
		note("НЕ СРАБОТАЛ вход в комнату Сэма — телепорт")
		player.global_position = Vector3(-65.0, 3.55, -228.5)
		await wait(0.5)
	await shot("11_sam_room.png")
	await wait(6.5)
	# «Наше место»: отойти к двери, вспомнить, потом угол
	await walk_to(Vector3(-60.8, 0, -228.0), "к двери Сэма", 8.0, 0.4)
	await wait(0.5)
	note("субтитр: " + subtitle() + " | done: " + done_keys())
	if not await walk_path([Vector3(-66.0, 0, -230.8), Vector3(-68.9, 0, -230.9)], "к углу"):
		player.global_position = Vector3(-68.9, 3.55, -230.9)
		await wait(0.4)
		note("ТЕЛЕПОРТ к углу")
	await use_at(Vector3(-70.45, 3.7, -230.55), "угол с именами")
	await wait(0.5)
	note("субтитр: " + subtitle())
	await shot("12_names.png")
	await wait(3.8)
	note("субтитр: " + subtitle())
	await shot("13_blood.png")

	# 6. Копыта: кат-сцена ног, отсчёт, шкаф
	guard = 0.0
	while player.get("is_in_cutscene") != true and guard < 12.0:
		await wait(0.2)
		guard += 0.2
	note("кат-сцена копыт началась: %s" % (player.get("is_in_cutscene") == true))
	await wait(2.0)
	await shot("14_legs.png")
	guard = 0.0
	while player.get("is_in_cutscene") == true and guard < 15.0:
		await wait(0.2)
		guard += 0.2
	note("кат-сцена копыт закончилась за ~%.1f с" % (guard + 2.0))
	await wait(0.3)
	await shot("15_countdown.png")
	# Ищем шкаф
	var wardrobe: Node3D = null
	var best := 99.0
	for s in get_tree().current_scene.find_children("*", "Node3D", true, false):
		if player.call("_find_hiding_spot_in_hierarchy", s) != s:
			continue
		var d := (s as Node3D).global_position.distance_to(ch.SAM_WARDROBE)
		if d < best:
			best = d
			wardrobe = s
	note("шкаф найден: %s (%.2f м от SAM_WARDROBE)" % [wardrobe != null, best])
	await walk_to(Vector3(ch.SAM_WARDROBE.x + 1.2, 0, ch.SAM_WARDROBE.z + 0.3), "к шкафу", 5.0, 0.5)
	if wardrobe:
		await use_at(wardrobe.global_position + Vector3(0, 1.0, 0), "шкаф")
	await wait(0.6)
	note("спрятался: %s" % player.get("is_hiding"))
	if player.get("is_hiding") != true and wardrobe:
		note("E по шкафу не спрятал — прячу напрямую")
		player.call("enter_hiding", wardrobe)
	await wait(3.0)
	await shot("16_in_wardrobe.png")
	guard = 0.0
	while not ch.get("_done").has("creature_gone") and guard < 25.0:
		if ch.get("_hide_watch"):
			Input.action_press("hold_breath")
		else:
			Input.action_release("hold_breath")
		await wait(0.5)
		guard += 0.5
	note("существо ушло: %s за %.1f с | субтитр: %s" % [ch.get("_done").has("creature_gone"), guard, subtitle()])
	note("пойман: %s" % ch.get("_caught"))

	# 7. Выход из шкафа и побег
	await press_e()
	await wait(0.8)
	if player.get("is_hiding") == true:
		note("E не вывел из шкафа — выхожу напрямую")
		player.call("exit_hiding")
	await wait(1.0)
	note("вышел из шкафа: %s, %s" % [player.get("is_hiding") != true, _v(pos())])
	await shot("17_out.png")
	# Побежать по комнате: существо должно услышать
	face(Vector3(-63.0, 4.5, -229.0))
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await wait(1.2)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await wait(0.4)
	note("ПРОВЕРКА бег услышан: caught=%s, creature_gone=%s, субтитр: %s" % [ch.get("_caught"), ch.get("_done").has("creature_gone"), subtitle()])
	guard = 0.0
	while player.get("is_in_cutscene") != true and guard < 8.0:
		await wait(0.2)
		guard += 0.2
	while player.get("is_in_cutscene") == true and guard < 30.0:
		await wait(0.2)
		guard += 0.2
	await wait(0.4)
	await shot("17b_caught_retry.png")
	note("после поимки: стою %s, отсчёт идёт" % _v(pos()))
	if wardrobe:
		face(wardrobe.global_position + Vector3(0, 1.0, 0))
		await wait(0.3)
		player.call("enter_hiding", wardrobe)
	guard = 0.0
	while not ch.get("_done").has("creature_gone") and guard < 30.0:
		if ch.get("_hide_watch"):
			Input.action_press("hold_breath")
		else:
			Input.action_release("hold_breath")
		await wait(0.5)
		guard += 0.5
	note("ПРОВЕРКА повтор пряток: существо снова ушло=%s за %.1f с, пойман=%s" % [ch.get("_done").has("creature_gone"), guard, ch.get("_caught")])
	await press_e()
	await wait(0.8)
	if player.get("is_hiding") == true:
		player.call("exit_hiding")
	await wait(0.5)
	ok = await walk_path([Vector3(-61.0, 0, -228.1), Vector3(-58.2, 0, -228.0), Vector3(-56.2, 0, -229.8), Vector3(-56.0, 0, -224.0), Vector3(-54.6, 0, -225.0), Vector3(-49.0, 0, -224.5)], "вниз и наружу")
	if not ok:
		player.global_position = Vector3(-49.0, 0.3, -224.5)
		await wait(0.4)
		note("ТЕЛЕПОРТ на крыльцо")
	await wait(0.3)
	note("done: " + done_keys() + " | субтитр: " + subtitle())
	await wait(3.5)
	await shot("18_tripped.png")
	ok = await walk_path([Vector3(-49.0, 0, -214.0), Vector3(-54.3, 0, -211.0), Vector3(-54.3, 0, -206.0)], "к гаражу")
	note("done: " + done_keys())
	guard = 0.0
	while not ch.get("_spots").any(func(s): return is_instance_valid(s) and str(s.hint).ends_with("Выглянуть из-за угла")) and guard < 15.0:
		await wait(0.3)
		guard += 0.3
	note("ПРОВЕРКА точка «Выглянуть» появилась через %.1f с (ждём ~0)" % guard)
	await shot("19_garage.png")
	await use_at(ch.GARAGE_PEEK + Vector3(0.1, 1.2, 0.3), "выглянуть")
	await wait(1.0)
	await shot("20_peek.png")
	var cr: Node3D = ch.get("_creature")
	note("ПРОВЕРКА существо при выглядывании: есть=%s, где=%s" % [is_instance_valid(cr), _v(cr.global_position) if is_instance_valid(cr) else "-"])
	await wait(4.0)
	note("done: " + done_keys() + " | субтитр: " + subtitle())
	ok = await walk_path([Vector3(-54.0, 0, -209.0), Vector3(-54.0, 0, -213.0)], "вдоль стены")
	await wait(1.0)
	note("финал главы: _ending=%s" % ch.get("_ending"))
	await wait(3.0)
	await shot("21_corner.png")
	guard = 0.0
	while is_instance_valid(get_tree().current_scene) and get_tree().current_scene.scene_file_path == MAIN and guard < 40.0:
		await wait(0.5)
		guard += 0.5
	note("после кат-сцены сцена: %s, wake_in_basement=%s" % [get_tree().current_scene.scene_file_path if get_tree().current_scene else "?", GameManager.wake_in_basement])
	await wait(1.0)
	await shot("22_next.png")
	if out != "":
		var f := FileAccess.open(out + "/log.txt", FileAccess.WRITE)
		f.store_string("\n".join(log_lines))
	get_tree().quit()
