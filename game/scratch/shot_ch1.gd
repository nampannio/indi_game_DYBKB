extends Node

# Снимки двух мест главы 1: кровать отца и «выглянуть из-за угла».
# Запуск: --path game res://scratch/shot_ch1.tscn -- out=<папка>
var out := ""


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + file)
	print("снимок ", file)


func face(player: Node3D, target: Vector3) -> void:
	var head: Node3D = player.get("head")
	var to := target - (player.global_position + Vector3(0, head.position.y, 0))
	player.rotation.y = atan2(-to.x, -to.z)
	head.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	_start.call_deferred()


func _start() -> void:
	reparent(get_tree().root)
	GameManager.reset_state()
	GameManager.active_map_path = "res://scenes/Шоссе.json"
	GameManager.wake_in_basement = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await wait(2.0)
	var ch: Node = get_tree().current_scene.get_node("HighwayChapter")
	var player: CharacterBody3D = GameManager.player_ref
	while player.get("is_in_cutscene") == true:
		await wait(0.2)
	# Кровать отца: какие меши рядом
	for n in get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		var c := box.get_center()
		if Vector2(c.x + 69.3, c.z + 220.7).length() < 1.3 and c.y > 3.3 and c.y < 4.6:
			print("меш у кровати: ", mi.get_path(), " низ=", snappedf(box.position.y, 0.01), " верх=", snappedf(box.end.y, 0.01), " размер=", box.size, " видим=", mi.is_visible_in_tree())
	player.global_position = Vector3(-66.6, 3.55, -222.3)
	face(player, Vector3(-69.0, 3.9, -220.7))
	await wait(0.8)
	await shot("bed.png")
	player.global_position = Vector3(-68.2, 3.55, -222.6)
	face(player, Vector3(-68.6, 3.8, -220.7))
	await wait(0.5)
	await shot("bed_close.png")
	# Гараж: как после побега
	ch.get("_done")["creature_gone"] = true
	ch.get("_done")["tripped"] = true
	player.global_position = Vector3(-54.3, 0.3, -206.0)
	await wait(0.6)
	print("at_garage=", ch.get("_done").has("at_garage"))
	ch.call("_on_peek")
	await wait(0.75)
	await shot("peek_a.png")
	await wait(0.8)
	await shot("peek_b.png")
	var cr: Node3D = ch.get("_creature")
	print("существо: ", is_instance_valid(cr), " ", cr.global_position if is_instance_valid(cr) else Vector3.ZERO, " игрок ", player.global_position)
	if is_instance_valid(cr):
		var cam := Camera3D.new()
		get_tree().current_scene.add_child(cam)
		cam.global_position = cr.global_position + Vector3(-3.0, 1.6, -1.5)
		cam.look_at(cr.global_position + Vector3(0, 1.3, 0), Vector3.UP)
		cam.make_current()
		await wait(0.2)
		await shot("peek_debugcam.png")
	get_tree().quit()
