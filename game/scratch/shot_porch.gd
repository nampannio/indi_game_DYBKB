extends Node
# Снимок крыльца: лента у входа. Аргумент: файл
func _ready() -> void:
	_start.call_deferred()

func _start() -> void:
	reparent(get_tree().root)
	GameManager.reset_state()
	GameManager.active_map_path = "res://scenes/Шоссе.json"
	GameManager.wake_in_basement = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await get_tree().create_timer(3.0).timeout
	var p: CharacterBody3D = GameManager.player_ref
	while p.get("is_in_cutscene") == true:
		await get_tree().create_timer(0.1).timeout
	p.global_position = Vector3(-50.3, 0.4, -225.4)
	p.rotation.y = PI / 2.0
	p.head.rotation.x = -0.45
	await get_tree().create_timer(1.0).timeout
	for x in [0.6, 1.0, 1.5, 2.0]:
		for z in [-1.0, 0.0, 1.0]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(-53.0 + x, 1.5, -225.0 + z), Vector3(-53.0 + x, -1.0, -225.0 + z))
			q.exclude = [p.get_rid()]
			var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
			print("ПОЛ ", x, " ", z, " ", hit.get("position", Vector3.ZERO).y, " ", hit.collider.name if hit else "")
	for m in get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.global_transform * m.get_aabb()
		if b.size.y < 0.4 and b.size.x < 6.0 and b.has_point(Vector3(-52.0, b.get_center().y, -225.0)) and b.end.y > 0.0 and b.end.y < 0.8:
			print("ДОСКИ ", m.name, " верх ", b.end.y, " ", b.size)
	print("пол под игроком ", p.global_position)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
