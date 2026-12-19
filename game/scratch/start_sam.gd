extends Node
# Запуск главы 1 сразу в комнате Сэма, перед «нашим местом».
# Запускать как scratch/start_sam.tscn (без res://), тогда игра сохраняется по-настоящему.
func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	reparent(get_tree().root)
	GameManager.reset_state()
	GameManager.active_map_path = "res://scenes/Шоссе.json"
	GameManager.wake_in_basement = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await get_tree().create_timer(2.0).timeout
	var ch: Node = get_tree().current_scene.get_node("HighwayChapter")
	var p: CharacterBody3D = GameManager.player_ref
	while p.get("is_in_cutscene") == true:
		await get_tree().create_timer(0.1).timeout
	for k in ["porch", "called", "father", "father_room"]:
		ch._done[k] = true
	ch._drop(ch._call_spot)
	ch._tear_police_tape()
	p.global_position = Vector3(-68.4, 3.55, -229.3)
	var to := Vector3(-69.75, 4.05, -230.8) - (p.global_position + Vector3(0, 1.62, 0))
	p.rotation.y = atan2(-to.x, -to.z)
	(p.get("head") as Node3D).rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	print("старт у места с Сэмом: ", p.global_position)
	queue_free()
