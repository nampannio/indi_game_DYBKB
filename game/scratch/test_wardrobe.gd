extends Node3D
# Дверцы серванта и шкафа открываются на себя, вход в шкаф заканчивается внутри, дверь сарая твёрдая
func _process(_d: float) -> void:
	RenderingServer.frame_post_draw.emit()

func check(ok: bool, what: String) -> void:
	print("PASS: " if ok else "FAIL: ", what)

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _ready() -> void:
	# Пол, чтобы игрок не падал
	var fl := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(40, 1, 40)
	fs.shape = fb
	fl.add_child(fs)
	fl.position.y = -0.5
	add_child(fl)
	var cup: Node3D = PrefabBuilder.build_prefab("prop_cupboard", Vector3.ONE, Color.WHITE, false)
	cup.position = Vector3(8, 0, 0)
	add_child(cup)
	var st: Node = cup.get_child(0)
	st.call("interact", self)
	await wait(0.6)
	var door := st.get_node("Door") as Node3D
	var edge: Vector3 = st.to_local(door.to_global(Vector3(0.76, 0, 0)))
	check(edge.z > 0.8, "Дверца серванта открылась вперёд (край z=%.2f)" % edge.z)
	var w: Node3D = PrefabBuilder.build_prefab("prop_wardrobe", Vector3.ONE, Color.WHITE, false)
	w.rotation_degrees.y = 90.0
	add_child(w)
	var cab := w.get_child(0) as Node3D
	var p: CharacterBody3D = load("res://scenes/Player.tscn").instantiate()
	add_child(p)
	p.global_position = w.to_global(Vector3(0.3, 0.05, 1.6))
	GameManager.player_ref = p
	await wait(0.5)
	var start: Vector3 = p.camera.global_position
	p.call("enter_hiding", cab)
	check(p.is_hiding, "Спрятан сразу")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var jump: float = p.camera.global_position.distance_to(start)
	check(jump < 0.15, "Камера не прыгает в начале (%.2f м)" % jump)
	var biggest := 0.0
	var opened := 0.0
	var last: Vector3 = p.camera.global_position
	while p._enter_t >= 0.0:
		await get_tree().physics_frame
		biggest = maxf(biggest, p.camera.global_position.distance_to(last))
		last = p.camera.global_position
		var l: Node3D = cab.get_node("DoorL")
		opened = maxf(opened, cab.to_local(l.to_global(Vector3(0.56, 0, 0))).z)
	check(opened > 0.8, "Створки раскрылись вперёд (край z=%.2f)" % opened)
	check(biggest < 0.12, "Камера идёт плавно (шаг до %.3f м)" % biggest)
	var local: Vector3 = cab.to_local(p.camera.global_position)
	check(absf(local.z - 0.08) < 0.03 and absf(local.x) < 0.03, "Камера внутри шкафа")
	check((-p.camera.global_basis.z).dot(cab.global_basis.z.normalized()) > 0.99, "Смотрит наружу")
	check(absf(cab.get_node("DoorL").rotation.y) < 0.01 and absf(cab.get_node("DoorR").rotation.y) < 0.01, "Створки закрылись")
	p.call("exit_hiding")
	await wait(0.9)
	check(absf(cab.get_node("DoorL").rotation.y) < 0.01 and not p.is_hiding and p.camera.position.length() < 0.2, "Вышел, створки закрылись за спиной")
	# Вытащили посреди анимации
	p.call("enter_hiding", cab)
	await wait(0.4)
	p.call("exit_hiding")
	await wait(0.9)
	check(p._enter_t < 0.0 and absf(cab.get_node("DoorL").rotation.y) < 0.01 and p.camera.near > 0.02, "Прервали на середине: всё вернулось")
	var yard := Node3D.new()
	yard.set_script(load("res://scripts/FatherYard.gd"))
	yard.position = Vector3(0, 0, 0)
	add_child(yard)
	await wait(1.5)
	var leaf := yard.find_child("ShedDoorSolid", true, false) as Node3D
	check(leaf != null, "У двери сарая есть столкновение")
	if leaf:
		var n: Vector3 = leaf.global_basis.z
		var q := PhysicsRayQueryParameters3D.create(leaf.global_position + n * 0.8, leaf.global_position - n * 0.8)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		check(hit.get("collider") == leaf, "Сквозь дверь сарая не пройти")
		print("дверь сарая ", leaf.global_position, " сарай ", yard.SHED)
	get_tree().quit()
