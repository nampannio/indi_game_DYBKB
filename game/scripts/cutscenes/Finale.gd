extends Cutscene

# ФИНАЛ · заправка, через несколько дней. Пасмурный день.
#  talk   — Итан кладёт деньги на прилавок: «Вы были правы. Во всём». Бабушка долго
#           смотрит, кивает: «А мой муж? Ты его там не видел?» Если игрок нашёл в лесу куртку
#           Уолтера, Итан кладёт на прилавок снимок: «Он знал. И всё равно пошёл». Иначе качает
#           головой. «Езжай, сынок. И не оборачивайся».
#  walk   — (в игре это геймплей) идёт к машине; из леса за заправкой: «Марта… Марта…»
#  drive  — Итан не оборачивается, заводит машину и уезжает. Последний кадр — с капота:
#           он за рулём, Сэм спит, а в заднем окне посреди пустой дороги стоит чёрный олень.
#           Итан его не видит. КОНЕЦ. ТЫ НЕ ОБЕРНУЛСЯ.
#  secret — если обернулся: на опушке чёрный олень смотрит человеческими глазами,
#           экран гаснет. КОНЕЦ. ТЫ ОБЕРНУЛСЯ. Титры потом тоже другие (Credits.gd).
#
# args.part: "all" (talk → walk → drive, по умолчанию), "talk", "walk", "drive", "secret",
# "walk_secret" (talk → walk → secret). Заправка и бабушка — GasStation.gd / CashierModel.gd (Досым).
# Машина — старый отцовский пикап из гаража (FatherCar), на пассажирском сиденье спит Сэм.
# Она стоит у колонки носом на юг (Итан едет обратно в город), водительская дверь — к магазину:
# по дороге от магазина к двери лес с голосом всё время остаётся за спиной.
#
# В игре финал идёт на карте «Заправка» (FinaleStation.gd): оттуда приходят
#   {"part": "talk", "from_gameplay": true}                      — игрок положил деньги на прилавок
#   {"part": "drive", "from_gameplay": true}                     — сел в машину, не обернувшись
#   {"part": "secret", "cam_pos": …, "cam_dir": …, "cam_fov": …} — обернулся: кадр продолжает его взгляд

const COUNTER_CAM := Vector3(24.05, 1.6, 1.3)
const CASHIER_HEAD := Vector3(25.72, 1.5, 1.8)
const DOOR_IN := Vector3(21.96, 1.6, -3.3)
const DOOR_OUT := Vector3(20.6, 1.62, -4.4)
const CAR_AT := Vector3(11.3, 0.0, -3.4)
const CAR_DOOR := Vector3(12.2, 0.0, -3.1)        # водительская дверь пикапа (FatherCar), со стороны островка
const FOREST_VOICE := Vector3(40.0, 2.0, -12.0)
const DEER_AT := Vector3(37.5, 0.0, -21.0)
const PHOTO := preload("res://assets/textures/house/photo_tommy.png")
const SaveGame := preload("res://scripts/SaveGame.gd")
const MORNING := "08:20"      # часы в магазине, те же, что у главы в SaveGame

var station: GasStation
var car: Node3D
var deer_node: Node3D
var money: Node3D         # рука Итана: с купюрами, потом со снимком
var ethan: PlayerModel      # за рулём, только в отъезде
var _bills: Node3D
var _photo: Node3D
var path: Curve3D
var _drive := false
var _drive_s := 0.0
var _speed := 0.0
var _hood := false          # камера стоит на капоте и едет вместе с машиной


func build() -> void:
	sky_env(Color(0.5, 0.54, 0.6), Color(0.72, 0.71, 0.68), Color(0.2, 0.2, 0.19), 0.85)
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.64, 0.66)
	env.fog_density = 0.0035
	env.adjustment_saturation = 0.75
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.95, 0.9, 0.82)
	sun.light_energy = 0.9
	sun.rotation_degrees = Vector3(-30, -150, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	station = GasStation.new()
	station.build_environment = false
	station.build_forest = true
	station.clock = MORNING
	add_child(station)
	car = father_car(self)
	ethan = CutsceneCast.ethan()
	car.add_child(ethan)
	ethan.position = Vector3(-0.38, 0.37, 0.02)
	ethan.rotation.y = PI
	CutsceneCast.pose(ethan, _at_wheel())
	ethan.visible = false
	# Чёрный олень на опушке за заправкой (виден, только если обернуться)
	deer_node = forest_deer(self)
	deer_node.visible = false
	# Деньги в руке
	money = Node3D.new()
	cam.add_child(money)
	money.position = Vector3(0.12, -0.42, -0.42)
	var h := CutsceneCast.hand(false)
	money.add_child(h)
	h.curl = 0.5
	_bills = CutsceneKit.node(money, Vector3.ZERO)
	var bill := CutsceneKit.mat(Color(0.52, 0.58, 0.5), 0.9)
	for i in 3:
		CutsceneKit.box(_bills, Vector3(0.07, 0.002, 0.14), Vector3(0.0, 0.016 + i * 0.002, -0.07), bill, Vector3(0, i * 9, 0))
	_photo = _snapshot(money)
	_photo.position = Vector3(-0.005, 0.02, -0.085)
	_photo.rotation_degrees = Vector3(-62, 6, 0)
	_photo.visible = false
	money.visible = false
	# Путь отъезда — обратно в город: вдоль островка на юг, через южный съезд, на дальнюю полосу
	path = Curve3D.new()
	for p in [CAR_AT, Vector3(11.3, 0, 3.5), Vector3(10.0, 0, 8.0), Vector3(6.0, 0, 10.6), Vector3(1.5, 0, 11.4), Vector3(-1.2, 0, 14.5), Vector3(-1.75, 0, 22.0), Vector3(-1.75, 0, 160.0)]:
		path.add_point(p)
	path.bake_interval = 0.25


# Снимок из куртки Уолтера: мужчина и мальчик у озера. Лицом по +Z
static func _snapshot(parent: Node) -> Node3D:
	var root := CutsceneKit.node(parent, Vector3.ZERO)
	var m := StandardMaterial3D.new()
	m.albedo_texture = PHOTO
	m.uv1_scale = Vector3(0.5, 1.0, 1.0)      # в файле рядом лицевая сторона и оборот
	m.roughness = 0.55
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	CutsceneKit.quad(root, Vector2(0.09, 0.13), Vector3.ZERO, m)
	return root


# Отцовская машина у колонки и олень на опушке: те же, что ставит в игре FinaleStation.gd
# Отцовский пикап из гаража (FatherCar, Досым): те же set_lights / set_motion, что у EthanCar
static func father_car(parent: Node) -> Node3D:
	var c: Node3D = load("res://scripts/models/FatherCar.gd").new()
	# Стёкла у модели глухие; здесь сквозь них должно быть видно Сэма
	var glass: StandardMaterial3D = (c.get("_mats") as Dictionary)["glass"]
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.05, 0.065, 0.07, 0.42)
	glass.metallic = 0.0
	glass.metallic_specular = 0.7
	parent.add_child(c)
	c.position = CAR_AT
	c.rotation.y = PI
	c.call("set_lights", false, 0.0)
	_sam_asleep(c)
	return c


# Сэм спит на пассажирском сиденье: голова у стекла, на плечах отцовский плед
static func _sam_asleep(c: Node3D) -> void:
	# Кузов у модели сплошной по самые окна: сверху он закрыт сиденьем
	CutsceneKit.box(c, Vector3(1.5, 0.04, 0.98), Vector3(0, 1.165, -0.26), CutsceneKit.mat(Color(0.045, 0.04, 0.036), 0.95))
	var sam := CutsceneCast.sam()
	sam.name = "SamAsleep"
	c.add_child(sam)
	sam.position = Vector3(0.38, 0.315, -0.1)
	sam.rotation.y = PI
	CutsceneCast.pose(sam, CutsceneCast.with(CutsceneCast.sit_table(), {
		"spineA": Vector3(-0.2, 0, 0.1), "chest": Vector3(-0.02, 0.1, 0.1), "neck": Vector3(0.2, 0.12, 0.2), "head": Vector3(0.24, 0.2, 0.3),
		"shL": Vector3(-0.1, 0, -0.05), "elL": Vector3(-1.2, 0, 0), "shR": Vector3(-0.1, 0, 0.05), "elR": Vector3(-1.2, 0, 0),
	}))
	CutsceneCast.eyes(sam, "closed")
	_plaid(c, Vector3(0.4, -0.05, -0.12))


# Плед: от воротника по груди и коленям, со складками. x — поперёк машины, вперёд — по -Z
static func _plaid(c: Node3D, at: Vector3) -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var col := Color(0.23, 0.05, 0.04)
			for k: int in [x, y]:
				if k % 32 < 9:
					col = col.lerp(Color(0.03, 0.03, 0.035), 0.55)
				elif k % 32 in [20, 21]:
					col = col.lerp(Color(0.5, 0.44, 0.3), 0.5)
			img.set_pixel(x, y, col * (0.86 if (x + y) % 3 == 0 else 1.0))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var nu := 26
	var nv := 22
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nv + 1:
		var v := float(j) / nv
		for i in nu + 1:
			var u := float(i) / nu * 2.0 - 1.0
			var lap := smoothstep(0.3, 0.75, v)
			var p := Vector3(u * lerpf(0.2, 0.33, smoothstep(0.0, 0.5, v)), 0, 0)
			p.y = lerpf(1.435, 1.235, smoothstep(0.0, 0.72, v)) - u * u * lerpf(0.07, 0.05, v)
			p.z = lerpf(-0.1, -0.24, smoothstep(0.0, 0.45, v)) - lap * 0.42 + u * u * 0.12 * (1.0 - lap)
			var fold := sin(u * 8.0 + v * 5.0) * 0.011 + sin(u * 17.0 - v * 6.0) * 0.006 + sin(v * 13.0 + u * 2.0) * 0.007
			p += Vector3(0, fold * (0.4 + 0.6 * lap), -fold * (1.0 - lap))
			st.set_uv(Vector2(u * 1.1, v * 2.6))
			st.add_vertex(p)
	for j in nv:
		for i in nu:
			var a := j * (nu + 1) + i
			for k: int in [a, a + 1, a + nu + 1, a + 1, a + nu + 2, a + nu + 1]:
				st.add_index(k)
	st.generate_normals()
	CutsceneKit.mesh_node(c, st.commit(), at, m)


static func forest_deer(parent: Node) -> Node3D:
	var d := CutsceneKit.deer(parent, 2.25)
	d.position = DEER_AT
	d.rotation_degrees = Vector3(0, -60, 0)
	# Дымка делала его серым, как всё вокруг. Он чёрный, и туман его не берёт
	for mi: MeshInstance3D in d.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as BaseMaterial3D
		if m:
			m.disable_fog = true
			m.rim_enabled = false
	return d


# Руки на руле, взгляд на дорогу
static func _at_wheel(turn := 0.0) -> Dictionary:
	return CutsceneCast.with(CutsceneCast.sit_table(), {
		"spineA": Vector3(-0.06, 0, 0), "chest": Vector3(0.02, 0, 0), "neck": Vector3(0.05, turn * 0.4, 0), "head": Vector3(0.03, turn * 0.6, 0),
		"shL": Vector3(-0.95, 0, -0.05), "elL": Vector3(-0.75, 0, 0), "shR": Vector3(-0.95, 0, 0.05), "elR": Vector3(-0.75, 0, 0),
	})


# Середина между глазами оленя (узел "Eyes" у BlackDeerModel); без модели — голова на глаз
func _deer_eyes() -> Vector3:
	var eyes := deer_node.find_child("Eyes", true, false) as Node3D
	if eyes and eyes.get_child_count() >= 2:
		return ((eyes.get_child(0) as Node3D).global_position + (eyes.get_child(1) as Node3D).global_position) * 0.5
	return DEER_AT + Vector3(0, 1.9, 0)


func tick(delta: float) -> void:
	if not _drive:
		return
	_speed = minf(_speed + delta * 3.2, 15.0)
	_drive_s += _speed * delta
	var len := path.get_baked_length()
	var s := minf(_drive_s, len - 0.01)
	var p := path.sample_baked(s)
	var q := path.sample_baked(minf(s + 1.5, len))
	car.position = p
	if q.distance_to(p) > 0.01:
		car.look_at_from_position(p, q, Vector3.UP)
	car.call("set_motion", delta, _speed, 0.0)
	if _hood:
		var bump := sin(t * 13.0) * 0.004 + sin(t * 5.3) * 0.006
		cam_pos = car.to_global(Vector3(0.03, 1.64 + bump, -1.95))
		cam_look = car.to_global(Vector3(0.03, 1.42, 0.3))


func run() -> void:
	var part: String = args.get("part", "all")
	var from_game: bool = args.get("from_gameplay", false)
	if part in ["all", "talk", "walk_secret"]:
		await _talk(from_game and part == "talk")
	if part in ["all", "walk", "walk_secret"]:
		await _walk(part == "walk_secret")
	if part in ["all", "drive"]:
		await _drive_off()
	if part in ["secret", "walk_secret"]:
		await _secret(part == "secret")


func _talk(quick: bool) -> void:
	var room := loop("res://assets/audio/intro/shop_room.wav", -16.0, 0.5)
	var radio := loop("res://assets/audio/intro/shop_radio.wav", -26.0, 0.5, Vector3(25.3, 1.6, 3.4), 3.0)
	station.cashier.set_look_target(Vector3(25.0, 0.95, 3.0))
	shot(COUNTER_CAM, CASHIER_HEAD + Vector3(0, -0.05, 0), 48.0)
	handheld = 0.25
	breathe = 0.6
	fade_in(0.4 if quick else 1.4)
	await wait(1.0)
	# Деньги на прилавок
	money.visible = true
	tween_prop(money, "position", Vector3(0.03, -0.3, -0.5), 0.6)
	look_to(Vector3(24.75, 0.98, 1.45), 0.7)
	await wait(0.6)
	sfx("money_counter", -6.0, 1.0, Vector3(24.75, 1.0, 1.45), 3.0)
	await wait(0.5)
	tween_prop(money, "position", Vector3(0.12, -0.6, -0.4), 0.5)
	var bills := CutsceneKit.node(self, Vector3(24.75, 0.985, 1.45), Vector3(0, 20, 0))
	for i in 2:
		CutsceneKit.box(bills, Vector3(0.07, 0.002, 0.14), Vector3(i * 0.02, i * 0.002, i * 0.01), CutsceneKit.mat(Color(0.52, 0.58, 0.5), 0.9), Vector3(0, i * 12, 0))
	look_to(CASHIER_HEAD + Vector3(0, -0.05, 0), 0.8)
	await wait(0.9)
	money.visible = false
	await line("ethan_right", "ИТАН", "Вы были правы. Во всём.", 0.4)
	# Бабушка долго смотрит на него. Потом кивает
	station.cashier.set_look_target(cam_pos)
	await wait(2.6)
	station.cashier.set_look_target(cam_pos + Vector3(0, -0.45, 0))
	await wait(0.4)
	station.cashier.set_look_target(cam_pos)
	await wait(0.8)
	var husband := voice_stream("grandma_husband")
	var hl := husband.get_length() if husband else 3.5
	station.cashier.say("А мой муж? Ты его там не видел?", hl * 0.9)
	await line("grandma_husband", "БАБУШКА", "А мой муж?.. Ты его там не видел?", 0.6, CASHIER_HEAD, 2.0, 4.0)
	if "photo" in SaveGame.kept or args.get("photo", false):
		await _give_photo(radio)
	else:
		# Итан не знает, что ответить. Качает головой
		for i in 2:
			look_to(CASHIER_HEAD + Vector3(0, -0.12, 0.16), 0.22)
			await wait(0.22)
			look_to(CASHIER_HEAD + Vector3(0, -0.12, -0.16), 0.22)
			await wait(0.22)
		look_to(CASHIER_HEAD + Vector3(0, -0.15, 0), 0.3)
		await wait(1.0)
	await line("grandma_go", "БАБУШКА", "Езжай, сынок. И не оборачивайся.", 0.2)
	await wait(0.9)
	look_to(DOOR_IN + Vector3(0, -0.1, 0), 1.0)
	await wait(0.5)
	move_to(DOOR_IN + Vector3(0.4, 0, 0.6), 1.8)
	sfx("res://assets/audio/intro/steps_concrete.wav", -14.0)
	await wait(1.6)
	sfx("res://assets/audio/intro/door_bell.wav", -8.0, 1.0, DOOR_IN, 4.0)
	fade_out(0.6)
	stop(room, 0.6)
	if is_instance_valid(radio):      # со снимком радио замолкает раньше
		stop(radio, 0.6)
	await wait(0.8)


# Он молча кладёт на прилавок снимок. Радио замолкает
func _give_photo(radio: Node) -> void:
	var at := Vector3(24.8, 0.986, 1.74)
	await wait(0.7)
	_bills.visible = false
	_photo.visible = true
	money.position = Vector3(0.12, -0.42, -0.42)
	money.visible = true
	tween_prop(money, "position", Vector3(0.02, -0.2, -0.46), 0.8)
	sfx("finger_dust", -14.0)
	await wait(1.7)
	look_to(at, 0.8)
	tween_prop(money, "position", Vector3(0.0, -0.09, -0.74), 0.7)
	await wait(0.75)
	_photo.visible = false
	var laid := _snapshot(self)
	laid.position = at
	laid.rotation_degrees = Vector3(-90, -114, 0)
	sfx("res://assets/audio/intro/map_paper.wav", -16.0, 1.2, at, 3.0)
	tween_prop(money, "position", Vector3(0.12, -0.7, -0.4), 0.5)
	tween_prop(self, "cam_fov", 12.5, 1.6)
	station.cashier.set_look_target(at)
	stop(radio, 1.2)
	await wait(2.9)
	money.visible = false
	look_to(CASHIER_HEAD + Vector3(0, -0.12, 0), 1.2)
	tween_prop(self, "cam_fov", 31.0, 1.6)
	await wait(2.6)
	await line("grandma_knew", "БАБУШКА", "Он знал. И всё равно пошёл.", 1.3)
	station.cashier.set_look_target(cam_pos)
	await wait(0.7)


func _walk(stop_halfway: bool) -> void:
	var wind := loop("amb_night_wind", -18.0, 0.6)
	shot(DOOR_OUT, CAR_AT + Vector3(0, 1.0, 0), 58.0)
	handheld = 0.6
	breathe = 0.8
	fade_in(0.6)
	# Пикап выше хэтчбека: останавливаемся чуть дальше, чтобы в кадре была дверь, а не одно тёмное стекло
	var target := CAR_DOOR + Vector3(1.3, 1.8, -0.15)
	move_to(target, 7.0, Tween.TRANS_LINEAR)
	for i in 4:
		sfx("res://assets/audio/intro/step_gravel_%d.wav" % (i + 1), -14.0)
		await wait(0.85)
	# На полпути из леса за заправкой — далёкий мужской голос
	var voice_len := say_line("forest_marta", "ГОЛОС ИЗ ЛЕСА", "Марта… Марта…", FOREST_VOICE, 10.0, 30.0)
	if stop_halfway:
		await wait(1.6)
		return
	breathe = 1.4
	for i in 4:
		sfx("res://assets/audio/intro/step_gravel_%d.wav" % ((i + 2) % 4 + 1), -14.0)
		await wait(0.85)
	await wait(maxf(0.0, voice_len - 3.4))
	stop(wind, 1.0)


func _drive_off() -> void:
	# Итан не оборачивается. Садится, заводит машину и уезжает
	sfx("res://assets/audio/intro/car_door.wav", -6.0, 1.0, CAR_AT, 5.0)
	black(1.0)
	await wait(0.8)
	var wide := Vector3(-8.5, 1.65, 14.5)
	shot(wide, CAR_AT + Vector3(4.0, 1.4, -2.0), 42.0)
	handheld = 0.0
	breathe = 0.0
	fade_in(1.0)
	var eng := sfx("res://assets/audio/intro/engine_start.wav", -6.0, 1.0, CAR_AT, 8.0)
	car.call("set_lights", true, 0.0)
	ethan.visible = true
	await wait(2.4)
	var idle := loop("res://assets/audio/intro/engine_ext.wav", -12.0, 0.4, CAR_AT, 8.0)
	_drive = true
	glide(wide + Vector3(0, 0, 0.5), Vector3(-1.75, 1.0, 70.0), 9.0, 38.0)
	var follow_t := 0.0
	while follow_t < 7.5 and not skipping:
		follow_t += get_process_delta_time()
		if idle:
			(idle as Node3D).global_position = car.global_position
		await get_tree().process_frame
	await _look_back(idle)
	if idle:
		fade(idle, -60.0, 2.5)
	fade_out(2.5)
	await wait(2.8)
	await card("КОНЕЦ", "ТЫ НЕ ОБЕРНУЛСЯ", 3.0, 1.2)
	if eng:
		stop(eng, 0.1)


# С капота: Итан ведёт, косится на брата и снова смотрит вперёд. Назад он не посмотрит
func _look_back(idle: Node) -> void:
	if skipping:
		return
	deer_node.visible = true
	deer_node.position = car.position + Vector3(0.7, 0.0, -11.0)
	deer_node.rotation_degrees = Vector3(0, 58, 0)
	_speed = 9.0
	_hood = true
	((car.get("_mats") as Dictionary)["glass"] as StandardMaterial3D).albedo_color.a = 0.2
	cam_fov = 41.0
	if idle:
		(idle as Node3D).global_position = car.global_position
	var u := 0.0
	var e := 0.0
	while e < 5.2 and not skipping:
		var dt := get_process_delta_time()
		e += dt
		u = move_toward(u, 1.0 if e > 1.3 and e < 2.7 else 0.0, dt * 1.7)
		CutsceneCast.pose(ethan, _at_wheel(-0.75 * smoothstep(0.0, 1.0, u)))
		_speed = minf(_speed, 9.0)
		if idle:
			(idle as Node3D).global_position = car.global_position
		await get_tree().process_frame


func _secret(standalone: bool) -> void:
	var seen = args.get("cam_pos")
	if standalone and seen is Vector3:
		# Из игры: игрок уже обернулся сам, голос уже прозвучал. Кадр продолжает его взгляд
		var dir: Vector3 = args.get("cam_dir", Vector3(1, 0, 0))
		loop("amb_night_wind", -18.0, 0.0)
		shot(seen, seen + dir * 12.0, args.get("cam_fov", 70.0))
		handheld = 0.6
		black(0.0)
		var st := voice_stream("forest_marta")
		var at: float = args.get("voice_pos", -1.0)
		if st and at >= 0.0 and at < st.get_length():
			_play3d(st, FOREST_VOICE, 10.0, 30.0, BUS_VOICE).seek(at)
	elif standalone:
		shot(CAR_DOOR + Vector3(3.6, 1.62, -1.0), CAR_AT + Vector3(0, 1.0, 0), 58.0)
		handheld = 0.6
		fade_in(0.6)
		say_line("forest_marta", "ГОЛОС ИЗ ЛЕСА", "Марта… Марта…", FOREST_VOICE, 10.0, 30.0)
		await wait(2.2)
	# Обернулся: на опушке — чёрный олень, глаза человеческие
	deer_node.visible = true
	look_to(DEER_AT + Vector3(0, 1.35, 0), 0.9, Tween.TRANS_QUAD, Tween.EASE_IN_OUT)
	await wait(1.0)
	silence(0.2)
	clear_subtitle()
	# Наезд: олень стоит далеко, поэтому кадр сужается, пока он не займёт треть экрана
	handheld = 0.15
	tween_prop(self, "cam_fov", 13.0, 2.4, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	await wait(2.7)
	# Новая модель оленя (Досым): глаза настоящего размера, издалека их не видно.
	# Последний рывок камеры — прямо в человеческие глаза
	var eyes_at := _deer_eyes()
	handheld = 0.05
	look_to(eyes_at, 0.3, Tween.TRANS_QUAD, Tween.EASE_OUT)
	tween_prop(self, "cam_fov", 1.6, 0.3, Tween.TRANS_QUAD, Tween.EASE_OUT)
	await wait(1.3)
	sfx("stinger_hit", -2.0)
	black(1.0)
	await wait(2.0)
	await card("КОНЕЦ", "ТЫ ОБЕРНУЛСЯ", 3.0, 1.2)
