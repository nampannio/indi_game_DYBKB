extends Node
# Глава 1, прятки: вышел из шкафа, пока существо входит, — поймали один раз, причина видна,
# задача вернулась к шкафу, второй заход идёт один и проходит. Плюс поимка в шкафу на кухне.
var fails := 0

func _process(_d: float) -> void:
	RenderingServer.frame_post_draw.emit()

func _ready() -> void:
	_start.call_deferred()

func check(ok: bool, what: String) -> void:
	print("PASS: " if ok else "FAIL: ", what)
	if not ok:
		fails += 1

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while not cond.call() and t < limit:
		await wait(0.05)
		t += 0.05
	return cond.call()

func models() -> int:
	var n := 0
	for c in get_tree().current_scene.get_children():
		if c is SkinwalkerModel and not c.is_queued_for_deletion():
			n += 1
	return n

func spots_near(at: Vector3, r: float) -> Node3D:
	for n in get_tree().current_scene.find_children("*", "StaticBody3D", true, false):
		if n.get_node_or_null("HideAnchor") and (n as Node3D).global_position.distance_to(at) < r:
			return n
	return null

func _start() -> void:
	reparent(get_tree().root)
	GameManager.reset_state()
	GameManager.active_map_path = "res://scenes/Шоссе.json"
	GameManager.wake_in_basement = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await wait(2.0)
	var ch: Node = get_tree().current_scene.get_node("HighwayChapter")
	var p: CharacterBody3D = GameManager.player_ref
	await until(func(): return p.get("is_in_cutscene") != true, 20.0)
	var blood = ch.get_node_or_null("BloodMessage")
	check(blood != null and not blood.visible, "До находки имён предупреждения не видно")
	for k in ["porch", "called", "father", "father_room", "sam", "names"]:
		ch._done[k] = true
	p.global_position = ch.SAM_WARDROBE + Vector3(1.4, 0.1, 0.4)
	await wait(0.8)
	check(ch._missions.current_text() == "Прислушайся", "Имена найдены, угрозы ещё нет: «%s»" % ch._missions.current_text())
	ch._run_hooves(true)
	await until(func(): return p.get("is_in_cutscene") == true, 5.0)
	await until(func(): return p.get("is_in_cutscene") != true, 20.0)
	await wait(0.9)
	check(ch._missions.current_text() == ch.HIDE_TASK, "После сцены копыт: «%s»" % ch._missions.current_text())
	var w := spots_near(ch.SAM_WARDROBE, 1.5)
	p.call("enter_hiding", w)
	await until(func(): return ch._hide_watch, 25.0)
	await wait(0.4)
	# 1. Вышел, пока оно входит
	p.call("exit_hiding")
	check(await until(func(): return ch._caught, 1.0), "Вышел из шкафа: увидело")
	check(await until(func(): return "увидело" in ch._sub.text and ch._black.color.a > 0.9, 8.0), "Причина на чёрном экране: «%s»" % ch._sub.text)
	await until(func(): return p.get("is_in_cutscene") != true, 12.0)
	await wait(0.9)
	check(ch._missions.current_text() == ch.HIDE_TASK, "Задача вернулась: «%s»" % ch._missions.current_text())
	await until(func(): return p.get("is_in_cutscene") == true, 8.0)
	await until(func(): return p.get("is_in_cutscene") != true, 20.0)
	p.call("enter_hiding", w)
	var most := 0
	var again := false
	Input.action_press("hold_breath")
	var t := 0.0
	while not ch._done.has("creature_gone") and t < 40.0:
		await wait(0.05)
		t += 0.05
		most = maxi(most, models())
		again = again or ch._caught
		if ch._hide_watch:
			Input.action_press("hold_breath")
		else:
			Input.action_release("hold_breath")
	Input.action_release("hold_breath")
	check(ch._done.has("creature_gone") and not again, "Второй заход прошёл без новой поимки (%.0f с)" % t)
	check(most <= 1, "По комнате ходит одно существо (было %d)" % most)
	# 2. Побежал, а поймали в шкафу на первом этаже
	p.call("exit_hiding")
	await wait(0.3)
	var low: Node3D = null
	for n in get_tree().current_scene.find_children("*", "StaticBody3D", true, false):
		if n.get_node_or_null("HideAnchor") and (n as Node3D).global_position.y < 2.0 and (n as Node3D).global_position.y > -1.0 and (n as Node3D).global_position.x < -53.0:
			low = n
	if low:
		p.call("enter_hiding", low)
		await wait(0.2)
		ch._on_heard_running()
		check(await until(func(): return "шагом" in ch._sub.text, 8.0), "Причина: «%s»" % ch._sub.text)
		await until(func(): return p.get("is_in_cutscene") != true, 12.0)
		check(p.get("is_hiding") != true and not p.col_node.disabled and p.global_position.y > 3.0, "Из кухонного шкафа вышел, стоит в комнате Сэма")
	else:
		print("нет укрытия на первом этаже")
	print("FAILURES: ", fails)
	get_tree().quit(fails)
