extends Node
# Глава 1: лента рвётся, когда Итан входит, простыня лежит на кровати
func _process(_d: float) -> void:
	RenderingServer.frame_post_draw.emit()

func _ready() -> void:
	_start.call_deferred()

func check(ok: bool, what: String) -> void:
	print("PASS: " if ok else "FAIL: ", what)

func _start() -> void:
	reparent(get_tree().root)
	GameManager.reset_state()
	GameManager.active_map_path = "res://scenes/Шоссе.json"
	GameManager.wake_in_basement = "late" in OS.get_cmdline_user_args()
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await get_tree().create_timer(3.0).timeout
	var ch: Node = get_tree().current_scene.get_node("HighwayChapter")
	if "late" in OS.get_cmdline_user_args():
		check(low_tape(ch), "После главы 1 лента лежит на крыльце")
		get_tree().quit()
		return
	var p: CharacterBody3D = GameManager.player_ref
	while p.get("is_in_cutscene") == true:
		await get_tree().create_timer(0.2).timeout
	check(low_tape(ch), "Лента лежит на крыльце, в проёме не висит")
	var sheet: Node = ch.get_node_or_null("CrumpledSheet")
	check(sheet != null, "Простыня на месте")
	if sheet:
		var box: AABB = sheet.global_transform * sheet.mesh.get_aabb()
		print("простыня ", box)
		var nrm: PackedVector3Array = sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		check(nrm[1200].y > 0.0, "Нормали смотрят вверх")
	p.global_position = Vector3(-50.8, 0.4, -225.0)
	p.rotation.y = PI / 2.0
	await get_tree().create_timer(0.5).timeout
	Input.action_press("move_forward")
	await get_tree().create_timer(1.2).timeout
	Input.action_release("move_forward")
	print("игрок ", p.global_position)
	check(p.global_position.x < -53.2, "Вошёл в дверь")
	get_tree().quit()


func low_tape(ch: Node) -> bool:
	var all := ch.find_children("PoliceTape*", "MeshInstance3D", true, false)
	return all.size() >= 1 and all.all(func(t): return t.global_position.y > 0.4 and t.global_position.y < 0.45)
