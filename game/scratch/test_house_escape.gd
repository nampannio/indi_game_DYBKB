extends Node

# Глава 3, бегство из дома: что будет, если не успеть на каждом шаге, и честный бег до ограды.
# Запуск: --path game --headless --fixed-fps 60 res://scratch/test_house_escape.tscn
var failures := 0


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


func _start() -> void:
	reparent(get_tree().root)
	get_tree().set_deferred("current_scene", null)
	await get_tree().process_frame
	preload("res://scripts/SaveGame.gd").open("ch3b")
	while not is_instance_valid(GameManager.player_ref) or get_tree().current_scene == null or get_tree().current_scene.get_node_or_null("HouseChapter3") == null:
		await get_tree().process_frame
	var ch: Node = get_tree().current_scene.get_node("HouseChapter3")
	while ch.escape == null or ch._busy:
		await get_tree().process_frame
	var e: Node = ch.escape
	var pl: CharacterBody3D = GameManager.player_ref
	var free := func(): return not ch._busy and pl.get("is_in_cutscene") != true
	# 1. Дверь
	check(await until(func(): return e.step == e.Step.BURST, 40.0), "дверь вылетела, не дождавшись Итана")
	check(await until(func(): return e.fails == 1, 12.0), "дверь: поймало")
	await until(free, 8.0)
	check(e.step == e.Step.ROOM and pl.global_position.distance_to(e.ROOM_START) < 0.8 and absf(e._room_hinge.rotation_degrees.y) < 6.0 and not e.enemy.visible, "дверь: снова в комнате, дверь закрыта (угол %.1f), %s" % [e._room_hinge.rotation_degrees.y, pl.global_position])
	check(e._door_time > 30.0, "дверь: времени больше (%.0f)" % e._door_time)
	# прыжок в последний момент: пока оно бежит от двери
	for i in 3:
		await wait(1.2)
		ch.spots["win%d" % i].interact(pl)
	pl.global_position = Vector3(-62.0, 3.55, -220.4)
	e._t = e._door_time
	await until(func(): return e.step == e.Step.BURST, 2.0)
	ch.spots["win_out"].interact(pl)
	check(await until(func(): return e.step == e.Step.YARD and free.call(), 6.0), "успел выпрыгнуть, когда дверь вылетела")
	# 2. Двор: стоит и ждёт
	check(await until(func(): return e._out, 20.0), "вышло во двор через %.1f с" % e._t)
	check(await until(func(): return e.fails == 1, 12.0), "двор: стоял — догнало")
	await until(free, 8.0)
	check(e.step == e.Step.YARD and pl.global_position.distance_to(e.LANDED) < 0.8 and not e.enemy.visible, "двор: снова под окном %s" % pl.global_position)
	# 3. Ворота не опустил
	pl.global_position = e.INSIDE_GATE
	check(await until(func(): return e.step == e.Step.GATE, 2.0), "в гараже")
	await until(func(): return e._out, 24.0)
	check(await until(func(): return e.fails == 2, 20.0), "ворота не опустил — забрало")
	await until(free, 8.0)
	check(e.step == e.Step.YARD and not ch.spots.has("gate_down"), "ворота: снова двор")
	check(ch._missions.current_text() == e.T_GATE_IN, "ворота: задача вернулась назад")
	# 4. Крыша
	pl.global_position = e.INSIDE_GATE
	await until(func(): return e.step == e.Step.GATE, 2.0)
	await wait(0.3)
	ch.spots["gate_down"].interact(pl)
	await until(func(): return e._t > e.ROOF_LISTEN + 0.5, 12.0)
	Input.action_press("move_right")
	check(await until(func(): return e.fails == 1, 10.0), "крыша: двигался, поймало")
	Input.action_release("move_right")
	await until(free, 8.0)
	check(e.step == e.Step.ROOF and not e._warned and pl.global_position.distance_to(e.INSIDE_GATE) < 0.8 and not e._gate_body.disabled, "крыша: заново, ворота опущены")
	check(await until(func(): return e.step == e.Step.GARAGE, 30.0), "крыша: замер — ушло")
	ch.spots["gate_up"].interact(pl)
	check(e.step == e.Step.GARAGE, "ворота не открыть без карты и керосина")
	ch.spots["map"].interact(pl)
	ch._finish_modal()
	ch.spots["kerosene"].interact(pl)
	await wait(0.3)
	ch.spots["gate_up"].interact(pl)
	await wait(1.8)
	# 5. Вышел и стоит
	pl.global_position = Vector3(-47.0, 0.12, -214.6)
	check(await until(func(): return e.step == e.Step.RUN, 2.0), "спрыгнуло")
	check(await until(func(): return e.fails == 1, 12.0), "бег: стоял — поймало")
	await until(free, 8.0)
	check(e.step == e.Step.READY and pl.global_position.distance_to(e.INSIDE_GATE) < 0.8 and e._lamp.light_energy < 0.1, "бег: снова в гараже, фонарь погас")
	# 6. Обычный бег по настоящему пути
	var way := [Vector3(-47.0, 0, -214.7), Vector3(-55.6, 0, -214.6), Vector3(-55.9, 0, -203.5), Vector3(-57.0, 0, -201.3)]
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var started := -1.0
	var least := 99.0
	for w: Vector3 in way:
		var left := 12.0
		while Vector2(pl.global_position.x - w.x, pl.global_position.z - w.z).length() > 0.7 and left > 0.0 and e.fails == 1:
			pl.rotation.y = atan2(pl.global_position.x - w.x, pl.global_position.z - w.z)
			await get_tree().physics_frame
			left -= get_physics_process_delta_time()
			if e.enemy.visible:
				least = minf(least, e.enemy.global_position.distance_to(pl.global_position))
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check(e.fails == 1 and pl.global_position.distance_to(Vector3(-57.0, 0.1, -201.3)) < 1.2, "добежал до ограды за %.1f с, ближе всего было %.1f м (%s)" % [e._t, least, pl.global_position])
	pl.get("head").rotation.x = 0.0
	pl.rotation.y = PI
	await wait(0.2)
	check(ch.spots.has("fence"), "у ограды есть действие")
	print("ИТОГ: ошибок %d" % failures)
	get_tree().quit(1 if failures else 0)


func _process(_d: float) -> void:
	if DisplayServer.get_name() == "headless":
		RenderingServer.frame_post_draw.emit()
	if Time.get_ticks_msec() > 90000:
		print("сторож: время вышло")
		get_tree().quit(9)
