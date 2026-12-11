extends Node3D

# Проверка «живых» анимаций: Итан (стоит / идёт / бежит), люди в позах кат-сцен
# и существо (простой / поза кат-сцены). Снимает кадры и проверяет, что застывшие
# позы двигаются, а ступни не уходят под пол.
# Запуск: --path game --resolution 1280x720 res://scratch/anim_check.tscn -- out=<папка>
var out_dir := ""
var failures := 0
var cam: Camera3D
var ethan_idle: PlayerModel
var ethan_walk: PlayerModel
var ethan_run: PlayerModel
var sam_tied: PlayerModel
var phone: PlayerModel
var sw_idle: SkinwalkerModel
var sw_cast: SkinwalkerModel
var _t := 0.0


func check(v: bool, msg: String) -> void:
	print(("PASS: " if v else "FAIL: ") + msg)
	if not v:
		failures += 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out_dir = a.substr(4)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.3
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 10)
	floor_mesh.mesh = pm
	add_child(floor_mesh)
	cam = Camera3D.new()
	cam.position = Vector3(4.0, 1.4, 7.5)
	cam.fov = 50
	add_child(cam)
	cam.look_at(Vector3(4.0, 1.0, 0.0))

	ethan_idle = _put(CutsceneCast.ethan(), Vector3(-1.0, 0, 0))
	ethan_walk = _put(CutsceneCast.ethan(), Vector3(0.5, 0, 0))
	ethan_run = _put(CutsceneCast.ethan(), Vector3(2.0, 0, 0))
	phone = _put(CutsceneCast.ethan(), Vector3(3.5, 0, 0))
	sam_tied = _put(CutsceneCast.sam(), Vector3(5.0, 0, 0))
	CutsceneCast.pose(phone, CutsceneCast.with(CutsceneCast.stand(), {"shR": Vector3(-1.2, 0, 0.5), "elR": Vector3(-2.2, 0, 0)}))
	CutsceneCast.pose(sam_tied, CutsceneCast.sit_tied())
	sw_idle = SkinwalkerModel.new()
	add_child(sw_idle)
	sw_idle.position = Vector3(7.0, 0, 0)
	sw_cast = CutsceneCast.skinwalker()
	add_child(sw_cast)
	sw_cast.position = Vector3(9.0, 0, 0)
	CutsceneCast.sw_pose(sw_cast, {"pitch": 0.45, "neck": 0.3, "hx": 0.25, "hz": 0.3, "lsx": 0.1, "rsx": -0.2, "lex": -0.4, "rex": -0.6, "lkn": 0.3, "rkn": 0.25, "lth": -0.15, "rth": -0.1})
	_run.call_deferred()


func _put(m: PlayerModel, at: Vector3) -> PlayerModel:
	add_child(m)
	m.position = at
	return m


func _process(delta: float) -> void:
	_t += delta
	ethan_idle.update_motion(delta, "idle", 0.0)
	ethan_walk.update_motion(delta, "walk", 1.4)
	ethan_run.update_motion(delta, "run", 6.0)
	sw_idle.update_motion(delta, "idle", 0.0)


func _bone_q(m: Node3D, sk: Skeleton3D, bone: String) -> Quaternion:
	return sk.get_bone_pose_rotation(sk.find_bone(bone))


# Самая низкая точка ступней по костям (глобально)
func _foot_y(m: Node3D, sk: Skeleton3D) -> float:
	var y := INF
	for b in ["anL", "anR"]:
		var i := sk.find_bone(b)
		if i >= 0:
			y = minf(y, (sk.global_transform * sk.get_bone_global_pose(i)).origin.y)
	return y


func _run() -> void:
	await get_tree().create_timer(0.6).timeout
	var chest0 := _bone_q(phone, phone.skeleton, "chest")
	var head0 := _bone_q(sam_tied, sam_tied.skeleton, "head")
	var swp0 := _bone_q(sw_cast, sw_cast.skeleton, "spineB")
	var feet_idle := []
	var feet_walk := []
	for i in 8:
		await get_tree().create_timer(0.35).timeout
		feet_idle.append(_foot_y(ethan_idle, ethan_idle.skeleton))
		feet_walk.append(_foot_y(ethan_walk, ethan_walk.skeleton))
		if out_dir != "" and i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("anim_%d.png" % i))
	check(chest0.angle_to(_bone_q(phone, phone.skeleton, "chest")) > 0.002, "Итан в позе кат-сцены дышит (грудь двигается)")
	check(head0.angle_to(_bone_q(sam_tied, sam_tied.skeleton, "head")) > 0.002, "Связанный Сэм двигает головой")
	check(swp0.angle_to(_bone_q(sw_cast, sw_cast.skeleton, "spineB")) > 0.002, "Существо в позе кат-сцены дышит")
	var lo: float = feet_idle.min()
	var hi: float = feet_idle.max()
	print("ступни в простое: %.3f…%.3f" % [lo, hi])
	check(lo > -0.04 and hi < 0.25, "Ступни Итана в простое у пола")
	print("ступни на ходу: %.3f…%.3f" % [feet_walk.min(), feet_walk.max()])
	check(float(feet_walk.min()) > -0.05, "На ходу ступни не уходят под пол")
	# Ходьба снимает позу кат-сцены
	phone.update_motion(0.016, "walk", 1.4)
	check(not phone.has_meta("cast_pose"), "Ходьба снимает застывшую позу")
	print("ИТОГ: %s, ошибок %d" % ["OK" if failures == 0 else "ЕСТЬ ОШИБКИ", failures])
	get_tree().quit(failures)
