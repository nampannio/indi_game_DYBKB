extends Node
# Глава 1, побег: Итан падает вперёд, существо ходит лицом вперёд (ноги у двери, обход гаража, уход)
func _process(_d: float) -> void:
	RenderingServer.frame_post_draw.emit()

func _ready() -> void:
	_start.call_deferred()

func check(ok: bool, what: String) -> void:
	print("PASS: " if ok else "FAIL: ", what)

# Существо идёт: куда смотрит лицо (+Z) относительно движения. Возвращает худшее значение
func facing(ch: Node, secs: float, stop: Callable) -> float:
	var worst := 2.0
	var last := Vector3.INF
	var t := 0.0
	while t < secs and not stop.call():
		await get_tree().process_frame
		t += get_process_delta_time()
		var c: Variant = ch._creature
		if not is_instance_valid(c):
			last = Vector3.INF
			continue
		var p: Vector3 = c.global_position
		var d := p - last if last != Vector3.INF else Vector3.ZERO
		last = p
		d.y = 0.0
		if d.length() > 0.004 and d.length() < 0.3:
			worst = minf(worst, d.normalized().dot((c.global_basis.z * Vector3(1, 0, 1)).normalized()))
	return worst

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _start() -> void:
	reparent(get_tree().root)
	GameManager.reset_state()
	GameManager.active_map_path = "res://scenes/Шоссе.json"
	GameManager.wake_in_basement = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await wait(2.0)
	var ch: Node = get_tree().current_scene.get_node("HighwayChapter")
	var p: CharacterBody3D = GameManager.player_ref
	while p.get("is_in_cutscene") == true:
		await wait(0.1)
	for k in ["porch", "called", "father", "father_room", "sam", "memory", "names", "hidden"]:
		ch._done[k] = true
	ch._leg_cutscene(false)
	await wait(0.1)
	var w: float = await facing(ch, 15.0, func(): return p.get("is_in_cutscene") != true)
	check(w > 0.9 and w < 1.5, "Ноги у двери идут вперёд (%.2f)" % w)
	p.global_position = Vector3(-50.4, 0.35, -225.0)
	p.rotation.y = -PI / 2.0
	await wait(0.5)
	ch._done["creature_gone"] = true
	Input.action_press("move_forward")
	var t := 0.0
	while not ch._done.has("tripped") and t < 4.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	var at: Vector3 = p.global_position
	Input.action_release("move_forward")
	await wait(0.65)
	var low: float = p.head.position.y
	check(p.global_position.x - at.x > 0.9, "Упал вперёд на %.2f м" % (p.global_position.x - at.x))
	check(low < 0.6, "Лежит у земли (%.2f)" % low)
	t = 0.0
	while p.get("is_in_cutscene") == true and t < 8.0:
		await wait(0.1)
		t += 0.1
	check(absf(p.head.position.y - 1.62) < 0.05 and absf(p.head.rotation.x) < 0.02 and absf(p.head.rotation.z) < 0.02, "Встал ровно")
	w = await facing(ch, 22.0, func(): return is_instance_valid(ch._peek_spot))
	check(w > 0.9 and w < 1.5, "Вокруг гаража идёт лицом вперёд (%.2f)" % w)
	ch._done["at_garage"] = true
	p.global_position = Vector3(-53.6, 0.35, -205.6)
	ch._on_peek()
	t = 0.0
	while not ch._done.has("peeked") and t < 10.0:
		await wait(0.1)
		t += 0.1
	await wait(0.8)
	w = await facing(ch, 3.0, func(): return not is_instance_valid(ch._creature))
	check(w > 0.9 and w < 1.5, "Уходит от гаража лицом вперёд (%.2f)" % w)
	get_tree().quit()
