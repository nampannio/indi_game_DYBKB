extends Node
# Глава 1, шкаф Сэма: задержал дыхание — существо уходит, не задержал — находит
# Аргумент breathe: не задерживать
func _process(_d: float) -> void:
	RenderingServer.frame_post_draw.emit()

func _ready() -> void:
	_start.call_deferred()

func check(ok: bool, what: String) -> void:
	print("PASS: " if ok else "FAIL: ", what)

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _start() -> void:
	var breathe := "breathe" in OS.get_cmdline_user_args()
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
	for k in ["porch", "called", "father", "father_room", "sam", "memory", "names"]:
		ch._done[k] = true
	p.global_position = ch.SAM_WARDROBE + Vector3(1.4, 0.1, 0.4)
	await wait(0.5)
	ch._run_hooves(true)
	var w: Node3D = null
	for n in get_tree().current_scene.find_children("*", "StaticBody3D", true, false):
		if n.get_node_or_null("HideAnchor") and (n as Node3D).global_position.distance_to(ch.SAM_WARDROBE) < 1.5:
			w = n
	check(w != null and w.get_node_or_null("DoorL") != null, "Шкаф Сэма с открывающимися створками")
	await wait(0.5)
	while p.get("is_in_cutscene") == true:
		await wait(0.1)
	p.call("enter_hiding", w)
	var t := 0.0
	while not ch._hide_watch and t < 25.0:
		await wait(0.1)
		t += 0.1
	check(ch._hide_watch, "Дверь открылась")
	check(str(ch._warn.text).contains("дыхание") and ch._warn.modulate.a > 0.5, "На экране подсказка про дыхание")
	if not breathe:
		Input.action_press("hold_breath")
	t = 0.0
	while not ch._caught and not ch._done.has("creature_gone") and t < 25.0:
		await wait(0.1)
		t += 0.1
	if breathe:
		check(ch._caught, "Дышал: нашло")
		t = 0.0
		while p.get("is_in_cutscene") == true and t < 15.0:
			await wait(0.1)
			t += 0.1
		check(p.get("is_hiding") != true and not p.col_node.disabled, "После поимки вышел из шкафа, столкновения включены")
		var from: Vector3 = p.global_position
		Input.action_press("move_back")
		Input.action_press("move_right")
		await wait(1.0)
		Input.action_release("move_back")
		Input.action_release("move_right")
		var gone: float = Vector2(p.global_position.x - from.x, p.global_position.z - from.z).length()
		check(gone > 0.3 and absf(p.global_position.y - from.y) < 0.6, "После поимки можно ходить (%.2f м)" % gone)
		# Вторая попытка целиком
		t = 0.0
		while p.get("is_in_cutscene") != true and t < 6.0:
			await wait(0.1)
			t += 0.1
		while p.get("is_in_cutscene") == true:
			await wait(0.1)
		p.call("enter_hiding", w)
		check(p.get("is_hiding") == true, "Со второго раза снова спрятался")
		while not ch._hide_watch and t < 40.0:
			await wait(0.1)
			t += 0.1
		Input.action_press("hold_breath")
		while not ch._caught and not ch._done.has("creature_gone") and t < 60.0:
			await wait(0.1)
			t += 0.1
		check(ch._done.has("creature_gone") and not ch._caught, "Со второго раза задержал дыхание: ушло")
		p.call("exit_hiding")
	else:
		check(ch._done.has("creature_gone") and not ch._caught, "Не дышал: ушло")
		check(p.get("is_hiding") == true, "Воздуха хватило, из шкафа не вывалился")
	get_tree().quit()
