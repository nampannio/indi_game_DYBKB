class_name HighwayChapter
extends Node3D

# Глава 1 «Возвращение домой» на карте «Шоссе», по сюжету Досыма.
# Итан приходит в себя у разбитой машины и идёт к дому отца. На двери полицейская лента,
# он зовёт в темноту. Комната отца: пустая кровать и улики. Комната Сэма, «наше место»
# с надписью кровью. Копыта: выключить фонарик и затаиться в углу. Тихий побег, гараж,
# выглянуть из-за угла, дойти до другого угла — кат-сцена Jan-ky Ch1Corner и подвал.

const WRECK_POS := Vector3(-7.2, 0.0, -247.1)
const WRECK_ROT := Vector3(-4.0, 34.0, 3.0)    # поворот «Машины Итана» на карте — та же поза, что во вступлении
const HOUSE_DIR_POS := Vector3(-60.0, 2.0, -225.0)
const BASEMENT_WAKE := Vector3(-58.0, -4.15, -227.5)   # пол подвала под домом, глава 2
const BASEMENT_LOOK := Vector3(-54.4, -4.15, -221.0)   # взгляд на лестницу к двери
const FOG_COLOR := Color(0.062, 0.082, 0.125)


var _player: CharacterBody3D
var _head: Node3D
var _t := 0.0
var _done: Dictionary = {}
var _layer: CanvasLayer
var _black: ColorRect
var _sub: Control
var _warn: Label
var _horn: AudioStreamPlayer3D
var _steam_audio: AudioStreamPlayer3D
var _steam: CPUParticles3D
var _car_light: SpotLight3D
var _ethan_car: Node
var _flicker_lights: Array[Light3D] = []
var _tv_light: OmniLight3D
var _tv_strip: MeshInstance3D
var _ending := false
var _boundary_cd := 0.0
var _interior: Array = []
var _interior_on := true
var _basement: Array = []
var _basement_on := true
var _basement_mode := false
var _missions: MissionTracker
var _doors: Dictionary = {}
var _map: Dictionary = {}
var _segments: Array = []
var _house_lights: Array[Node3D] = []
var _candle: OmniLight3D

# Глава 1
const StorySpot := preload("res://scripts/StorySpot.gd")
const PhotoView := preload("res://scripts/PhotoView.gd")
const FRONT_DOOR := Vector3(-53.0, 0.16, -225.0)
const SAM_DOOR := Vector3(-59.0, 3.48, -228.0)
const SAM_WARDROBE := Vector3(-70.48, 3.48, -229.85)   # шкаф в углу комнаты Сэма: в нём Итан прячется от существа
const GARAGE_PEEK := Vector3(-53.6, 0.2, -204.6)
const CREATURE_WAIT := Vector3(-49.4, 0.0, -201.3)   # на открытом месте во дворе: из-за угла гаража его видно, деревья не закрывают
const FATHER_LINE := "Прости меня, пап… Я обещал, что буду приезжать. Каждый раз говорил себе: в следующие выходные. А потом перестал даже звонить. Ты ждал меня, а я так и не приехал. Теперь мне некому сказать «прости»."
const SAM_LINE := "Эх, брат… Ты остался здесь один, а я сбежал. Ты взял всё на себя, а я даже не спросил, как ты. Где же ты, Сэм?.."
const RULES := "Увидишь чёрного оленя — не останавливайся.\nПозовут по имени — не отзывайся.\nИдёт следом — не оборачивайся."
var _clues := 0
var _photo_view: CanvasLayer
var _hide_watch := false
var _caught := false
var _creature: Node3D
var _creature_gait := "idle"
var _creature_speed := 0.0
var _spots: Array = []
var _breath_left := 0.0        # сколько ещё можно дышать, пока существо слушает
var _sam_at := -100.0      # когда Итан начал говорить в комнате Сэма
var _run_t := 0.0          # сколько бежит по дому во время побега
var _call_spot: StorySpot
var _names_spot: StorySpot
var _names_warning: Node3D
var _peek_spot: StorySpot
var _peeking := false
var _creature_walk: Tween


func _ready() -> void:
	name = "HighwayChapter"
	_basement_mode = GameManager.wake_in_basement
	GameManager.wake_in_basement = false
	_load_map_data()
	_build_screen()
	_setup_fog()
	_place_moon.call_deferred()
	_build_ground()
	_build_mountains()
	_build_boundaries()
	_build_trails()
	_build_crash_effects()
	_build_house_lights()
	_dress_house()
	preload("res://scripts/HouseStory.gd").build(self)
	_build_chapter_props()
	_build_forest()
	_build_grass()
	_set_items_still()
	_quiet_tv.call_deferred()
	_open_front_door.call_deferred()
	_setup_interior()
	_setup_missions()
	if _basement_mode:
		_run_basement_wake()
	else:
		_run_start()


func _say(speaker: String, line: String, hold: float) -> void:
	if speaker != "":
		hold = maxf(hold, preload("res://scripts/GameVoice.gd").play(self, line) + 0.3)
	_sub.call("say", speaker, line, hold)


func _sound(path: String, db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	if not ResourceLoader.exists(path):
		return null
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


func _wreck_xform() -> Transform3D:
	return Transform3D(Basis.from_euler(WRECK_ROT * (PI / 180.0)), WRECK_POS + Vector3(0.0, 0.05, 0.0))


func _sound_at(path: String, at: Vector3, db: float = 0.0, pitch: float = 1.0, loop: bool = false) -> AudioStreamPlayer3D:
	if not ResourceLoader.exists(path):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.volume_db = db
	p.pitch_scale = pitch
	p.max_distance = 140.0
	p.unit_size = 14.0
	add_child(p)
	p.global_position = at
	p.finished.connect(p.play if loop else p.queue_free)
	p.play()
	return p


func _once(key: String) -> bool:
	if _done.has(key):
		return false
	_done[key] = true
	return true


# ─── Построение ───────────────────────────────────────────────────────────────

func _build_screen() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_black)

	_sub = preload("res://scripts/Subtitles.gd").new()
	_layer.add_child(_sub)

	# Ниже центра: посередине надпись закрывала сам шкаф
	_warn = _label(30, Color(0.86, 0.1, 0.08))
	_warn.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_warn.offset_left = -400.0
	_warn.offset_right = 400.0
	_warn.offset_top = 82.0
	_warn.offset_bottom = 128.0
	_warn.modulate.a = 0.0
	_layer.add_child(_warn)


func _label(px: int, col: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# Внутренности дома скрыты снаружи и появляются, когда заходишь: снаружи их всё равно не видно
func _setup_interior() -> void:
	var candidates: Array = []
	candidates.append_array(get_parent().get("nav_region").get_children())
	candidates.append_array(get_parent().get_children())
	candidates.append_array(get_children())
	for n in candidates:
		if n is Node3D and n != self:
			var p: Vector3 = n.global_position
			# Подвал под домом (глава 2) живёт отдельно: его видно только из самого подвала
			if p.y < -0.3 and p.x > -71.6 and p.x < -42.6 and p.z > -243.8 and p.z < -216.0:
				_basement.append(n)
			elif p.x > -70.9 and p.x < -53.1 and p.z > -230.9 and p.z < -219.1 and p.y < 6.7:
				_interior.append(n)
	_build_exit_hatch()
	_set_interior(false)
	_set_basement(false)


# Выход из подвала: люк в потолке комнатки за дверью наверху лестницы, к нему ведут скобы,
# а выбирается Итан во двор за домом, у такого же люка в земле
const EXIT_HATCH := Vector3(-58.0, 0.0, -232.1)        # люк во дворе за задней стеной
const EXIT_HATCH_INSIDE := Vector3(-54.4, -0.78, -217.7)  # люк в потолке комнатки за дверью


func _build_exit_hatch() -> void:
	var hatch: StaticBody3D = preload("res://scripts/BasementExitHatch.gd").new()
	hatch.name = "BasementExitHatch"
	add_child(hatch)
	hatch.global_position = EXIT_HATCH_INSIDE
	_basement.append(hatch)
	var wood := StandardMaterial3D.new()
	if ResourceLoader.exists("res://assets/textures/wood_planks.png"):
		wood.albedo_texture = load("res://assets/textures/wood_planks.png")
	wood.albedo_color = Color(0.32, 0.24, 0.17)
	wood.roughness = 0.95
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.12, 0.11, 0.1)
	iron.roughness = 0.7
	iron.metallic = 0.6
	var top := Node3D.new()
	top.name = "YardHatch"
	add_child(top)
	top.global_position = EXIT_HATCH
	for part in [[Vector3(1.1, 0.05, 1.1), Vector3(0, 0.025, 0), iron], [Vector3(0.9, 0.04, 0.9), Vector3(0, 0.06, 0), wood],
			[Vector3(0.06, 0.03, 0.5), Vector3(0.2, 0.09, 0), iron], [Vector3(0.06, 0.03, 0.5), Vector3(-0.2, 0.09, 0), iron]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		bm.material = part[2]
		mi.mesh = bm
		mi.position = part[1]
		top.add_child(mi)


func _set_interior(on: bool) -> void:
	_interior_on = on
	for n in _interior:
		if is_instance_valid(n):
			n.visible = on


func _set_basement(on: bool) -> void:
	_basement_on = on
	for n in _basement:
		if is_instance_valid(n):
			n.visible = on


# Луна освещает двор, в доме и гараже заметно темнее. В подвале свой свет (BasementChapter)
const AMBIENT_OUT := 1.1
const AMBIENT_IN := 0.6
const MOON_ENERGY := 1.6

func _update_night(pos: Vector3, inside: bool) -> void:
	var node = get_parent().get("world_env_node")
	if node == null or node.environment == null:
		return
	var garage := pos.x > -53.0 and pos.x < -41.0 and pos.z > -213.0 and pos.z < -204.0
	var env: Environment = node.environment
	env.ambient_light_energy = move_toward(env.ambient_light_energy, AMBIENT_IN if inside or garage else AMBIENT_OUT, get_process_delta_time() * 0.6)


func _update_interior(pos: Vector3) -> void:
	var below := pos.y < -0.8
	var inside := pos.x > -71.0 and pos.x < -53.0 and pos.z > -231.0 and pos.z < -219.0
	var at_door := Vector2(pos.x + 53.0, pos.z + 225.0).length() < 9.0 and _door_flag(-53.0, -225.0, "is_open")
	var want := (inside or at_door) and not below
	if want != _interior_on:
		_set_interior(want)
	if below != _basement_on:
		_set_basement(below)
	if not below:
		_update_night(pos, inside)


func _setup_missions() -> void:
	_missions = MissionTracker.new()
	if _basement_mode:
		_missions.setup([
			{"text": "Выберись из подвала", "done": func(): return _pl_pos().y > -0.5},
		])
		add_child(_missions)
		return
	_missions.setup([
		{"text": "Дойди до дома отца", "done": func(): return _done.has("porch")},
		{"text": "Позови у двери", "done": func(): return _done.has("called")},
		{"text": "Осмотри комнату отца", "done": func(): return _done.has("father")},
		{"text": "Зайди в комнату Сэма", "done": func(): return _done.has("sam")},
		{"text": "Найди ваше с Сэмом место: угол у шкафа", "done": func(): return _done.has("names")},
		{"text": "Прислушайся", "done": func(): return _done.has("threat")},
		{"text": HIDE_TASK, "done": func(): return _done.has("hidden")},
		{"text": "Не шевелись", "done": func(): return _done.has("creature_gone")},
		{"text": "Тихо выйди из дома, не беги", "done": func(): return _done.has("tripped")},
		{"text": "Спрячься за гаражом: обойди его справа", "done": func(): return _done.has("at_garage")},
		{"text": "Выгляни из-за дальнего угла гаража", "done": func(): return _done.has("peeked")},
		{"text": "Иди вдоль стены к другому углу", "done": func(): return _ending},
	])
	add_child(_missions)


func _pl_pos() -> Vector3:
	return _player.global_position if is_instance_valid(_player) else Vector3(0.0, 0.0, -241.0)


func _door_flag(x: float, z: float, prop: String) -> bool:
	var key := "%d_%d" % [int(x), int(z)]
	if not _doors.has(key):
		for n in get_parent().find_children("*", "Node3D", true, false):
			if n.has_method("get_door_info") and n.name != "Panel" and absf(n.global_position.x - x) < 1.0 and absf(n.global_position.z - z) < 1.0:
				_doors[key] = n
				break
	var d = _doors.get(key)
	return is_instance_valid(d) and d.get(prop) == true


func _load_map_data() -> void:
	var file := FileAccess.open(GameManager.active_map_path, FileAccess.READ)
	if file:
		var data = JSON.parse_string(file.get_as_text())
		if data is Dictionary:
			_map = data
	# Узкая тропинка от разбитой машины через лес к тропе у проводов: «Итан пошёл через лес»
	if _map.has("trails"):
		(_map["trails"] as Array).append([[[-9.6, -242.6], [-12.4, -238.0], [-14.6, -232.6], [-15.4, -228.4], [-16.0, -225.6]], 1.3])


# Туман скрывает край мира, и дальше него ничего не рисуется: это главный выигрыш в FPS
func _setup_fog() -> void:
	_apply_fog()
	if GameManager and not GameManager.graphics_quality_changed.is_connected(_on_quality_changed):
		GameManager.graphics_quality_changed.connect(_on_quality_changed)


func _on_quality_changed(_q: String) -> void:
	call_deferred("_apply_fog")


func _apply_fog() -> void:
	var node = get_parent().get("world_env_node")
	if node == null or node.environment == null:
		return
	var env: Environment = node.environment
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = FOG_COLOR
	env.fog_light_energy = 1.0
	env.fog_density = 0.03
	env.fog_sky_affect = 0.2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.22, 0.28, 0.42)
	env.ambient_light_energy = AMBIENT_OUT
	var moon = get_parent().get("moon_light")
	if moon:
		moon.light_energy = MOON_ENERGY
	env.fog_sun_scatter = 0.0
	env.volumetric_fog_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false


func _build_ground() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900.0, 900.0)
	pm.material = NatureKit.floor_mat()
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(-40.0, 0.006, -262.0)


# Горы по кругу не зависят от тумана и закрывают пустой горизонт одной дешёвой сеткой
func _build_mountains() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 1994
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	var center := Vector3(-40.0, -4.0, -262.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for layer in range(2):
		var radius := 210.0 + layer * 70.0
		var base_h := 46.0 + layer * 30.0
		var low := Color(0.016, 0.021, 0.033) if layer == 0 else Color(0.02, 0.026, 0.041)
		var high := Color(0.01, 0.013, 0.022) if layer == 0 else Color(0.014, 0.018, 0.03)
		var v := PackedVector3Array()
		var col := PackedColorArray()
		var count := 128
		for i in range(count):
			var a0 := TAU * i / count
			var a1 := TAU * (i + 1) / count
			var h0 := base_h * (0.55 + 0.75 * absf(noise.get_noise_2d(cos(a0) * 5.0 + layer * 9.0, sin(a0) * 5.0)))
			var h1 := base_h * (0.55 + 0.75 * absf(noise.get_noise_2d(cos(a1) * 5.0 + layer * 9.0, sin(a1) * 5.0)))
			var b0 := Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
			var b1 := Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
			var t0 := b0 + Vector3.UP * h0
			var t1 := b1 + Vector3.UP * h1
			for p in [b0, t0, t1, b0, t1, b1]:
				v.append(p)
				col.append(high if p.y > 1.0 else low)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_COLOR] = col
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, m)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2000.0
		mi.ignore_occlusion_culling = true
		add_child(mi)
		mi.global_position = center


# Видимая граница: старая ограда из столбов и жердей, за ней сразу плотный лес
func _build_boundaries() -> void:
	var fence := NatureKit.Geo.new()
	var span := 2.6
	fence.box(Transform3D(Basis(), Vector3(0.0, 0.7, 0.0)), Vector3(0.13, 1.4, 0.13), Color(0.8, 0.8, 0.8))
	for y in [0.48, 0.98]:
		fence.box(Transform3D(Basis(Vector3.BACK, 0.03), Vector3(span * 0.5, y, 0.0)), Vector3(span + 0.1, 0.09, 0.045), Color.WHITE)
	var mesh := ArrayMesh.new()
	fence.commit(mesh, HouseKit.wood_mat("board_weathered.png", Color(0.62, 0.58, 0.52), 1.5))
	var xforms: Array[Transform3D] = []
	for seg in _map.get("boundary", []):
		var a := Vector3(float(seg[0]), 0.0, float(seg[1]))
		var b := Vector3(float(seg[2]), 0.0, float(seg[3]))
		_segments.append([a, b])
		var ln := a.distance_to(b)
		var dir := (b - a) / ln
		var yaw := atan2(-dir.z, dir.x)
		var body_pos := (a + b) * 0.5 + Vector3.UP * 8.0
		var wall := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(ln, 16.0, 0.6)
		col.shape = box
		wall.add_child(col)
		add_child(wall)
		wall.global_position = body_pos
		wall.rotation.y = yaw
		if bool(seg[4]):
			var count := int(ln / span)
			for i in range(count):
				var p := a + dir * (span * i)
				if absf(p.x) < 7.0 or absf(p.x + span * dir.x) < 7.0:
					continue
				var tilt := sin(float(i) * 12.9) * 0.05
				var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
				xforms.append(Transform3D(basis, p))
	if not xforms.is_empty():
		var mm := NatureKit._multimesh_of(mesh, xforms)
		mm.name = "BoundaryFence"
		mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mm)


# Тропа: мягкая лента вытоптанной земли с неровным краем, который растворяется в траве
func _build_trails() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = HouseKit.tex("dirt_path.png")
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	m.metallic_specular = 0.05
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.18
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var across := [-1.45, -0.72, 0.0, 0.72, 1.45]
	var alpha := [0.0, 0.95, 1.0, 0.95, 0.0]
	for trail in _map.get("trails", []):
		var pts: Array = trail[0]
		var width: float = float(trail[1]) * 0.5
		var curve := Curve2D.new()
		for i in range(pts.size()):
			var p := Vector2(float(pts[i][0]), float(pts[i][1]))
			var tangent := Vector2.ZERO
			if i > 0 and i < pts.size() - 1:
				tangent = (Vector2(float(pts[i + 1][0]), float(pts[i + 1][1])) - Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))) * 0.22
			curve.add_point(p, -tangent, tangent)
		curve.bake_interval = 0.8
		var baked := curve.get_baked_points()
		var dist := 0.0
		var start := v.size()
		for i in range(baked.size()):
			var cur: Vector2 = baked[i]
			var nxt: Vector2 = baked[mini(i + 1, baked.size() - 1)]
			var prev: Vector2 = baked[maxi(i - 1, 0)]
			var fwd := (nxt - prev).normalized()
			if i > 0:
				dist += cur.distance_to(prev)
			var side := Vector2(-fwd.y, fwd.x)
			var w := width * (1.0 + noise.get_noise_2d(dist, 3.0) * 0.45)
			var end_fade := minf(1.0, minf(float(i), float(baked.size() - 1 - i)) / 3.0)
			for k in range(across.size()):
				var off: float = float(across[k]) * w + noise.get_noise_2d(dist * 1.4, float(k) * 9.0) * 0.28
				var pos: Vector2 = cur + side * off
				v.append(Vector3(pos.x, 0.022, pos.y))
				n.append(Vector3.UP)
				uv.append(pos * 0.24)
				col.append(Color(1, 1, 1, alpha[k] * end_fade))
			if i > 0:
				var row := start + (i - 1) * across.size()
				for k in range(across.size() - 1):
					idx.append_array([row + k, row + k + across.size(), row + k + 1, row + k + 1, row + k + across.size(), row + k + across.size() + 1])
	if v.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.name = "Trails"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# Трава пучками только рядом с игроком: дальше её всё равно съедает темнота
func _build_grass() -> void:
	var tuft := TextureHelper.get_texture("res://assets/textures/nature/grass_tuft.png")
	if tuft == null:
		return
	var m := StandardMaterial3D.new()
	m.albedo_texture = tuft
	m.albedo_color = Color(0.55, 0.62, 0.42)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	var g := NatureKit.Geo.new()
	for a in [0.0, 1.05, 2.1]:
		var d := Vector3(cos(a), 0.0, sin(a)) * 0.45
		var nor := Vector3.UP
		g.vert(-d, nor, Color.WHITE, Vector2(0, 1))
		g.vert(-d + Vector3.UP * 0.5, nor, Color.WHITE, Vector2(0, 0))
		g.vert(d + Vector3.UP * 0.5, nor, Color.WHITE, Vector2(1, 0))
		g.vert(-d, nor, Color.WHITE, Vector2(0, 1))
		g.vert(d + Vector3.UP * 0.5, nor, Color.WHITE, Vector2(1, 0))
		g.vert(d, nor, Color.WHITE, Vector2(1, 1))
	var mesh := ArrayMesh.new()
	g.commit(mesh, m)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var cells: Dictionary = {}
	for i in range(2600):
		var x := rng.randf_range(-96.0, 16.0)
		var z := rng.randf_range(-324.0, -200.0)
		if absf(x) < 5.8 or (x > -71.5 and x < -49.5 and z > -231.5 and z < -218.5) or (x > -53.5 and x < -40.5 and z > -213.5 and z < -203.5):
			continue
		# Трава не растёт на люке выхода из подвала за домом
		if Vector2(x - EXIT_HATCH.x, z - EXIT_HATCH.z).length() < 1.6:
			continue
		if x < -78.0 and z < -262.0:
			continue
		if x > 10.0 and z < -262.0:
			continue
		var sc := rng.randf_range(0.7, 1.35)
		var cell := Vector2i(int(floor(x / 24.0)), int(floor(z / 24.0)))
		if not cells.has(cell):
			cells[cell] = []
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(x, 0.0, z))
		cells[cell].append(xf)
	for cell in cells:
		var xforms: Array[Transform3D] = []
		xforms.assign(cells[cell])
		var mm := NatureKit._multimesh_of(mesh, xforms)
		mm.visibility_range_end = 30.0
		mm.visibility_range_end_margin = 3.0
		mm.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(mm)


# Ключ и лом лежат на месте, а не парят
func _set_items_still() -> void:
	for n in get_parent().get_children():
		if n is Area3D and n.has_meta("item_type"):
			var t := str(n.get_meta("item_type"))
			if t == "key":
				n.set_meta("rest_still", true)
				n.rotation_degrees = Vector3(0.0, 35.0, 0.0)


# Телевизор в комнате Сэма включался сам через 85 секунд и звал существо к себе каждые
# 4 секунды: в главе 3 оно навсегда застревало наверху. Включить его игрок может и сам.
func _quiet_tv() -> void:
	for n in get_parent().find_children("*", "StaticBody3D", true, false):
		if n is HorrorTV:
			n.auto_turn_on_delay = 0.0


func _invisible_wall(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	add_child(body)
	body.global_position = pos


func _build_crash_effects() -> void:
	_steam = CPUParticles3D.new()
	_steam.amount = 26
	_steam.lifetime = 2.4
	_steam.direction = Vector3.UP
	_steam.spread = 16.0
	_steam.gravity = Vector3(0.25, 0.5, 0.0)
	_steam.initial_velocity_min = 0.7
	_steam.initial_velocity_max = 1.5
	_steam.scale_amount_min = 0.5
	_steam.scale_amount_max = 1.3
	_steam.color = Color(0.7, 0.72, 0.76, 0.1)
	var puff := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = grad
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	puff.width = 48
	puff.height = 48
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = puff
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 1.2)
	quad.material = mat
	_steam.mesh = quad
	add_child(_steam)
	# Точки берутся у самой машины (EthanCar): пар — из-под смятого капота
	var wreck := _wreck_xform()
	_steam.global_position = wreck * EthanCar.STEAM_POINT

	# Уцелевшая правая фара упирается в валун и мигает (левая разбита ударом)
	_car_light = SpotLight3D.new()
	_car_light.light_color = Color(1.0, 0.92, 0.72)
	_car_light.light_energy = 5.0
	_car_light.spot_range = 13.0
	_car_light.spot_angle = 32.0
	add_child(_car_light)
	var lamp := wreck * (EthanCar.wreck_point(EthanCar.HEAD_R) + Vector3(0.0, 0.0, -0.06))
	_car_light.global_position = lamp
	_car_light.look_at(lamp + wreck.basis * Vector3(0.0, -0.08, -1.0), Vector3.UP)

	# Фонарь через дорогу от аварии мигает, как в кат-сцене
	var flick := SpotLight3D.new()
	flick.light_color = Color(1.0, 0.66, 0.38)
	flick.light_energy = 2.2
	flick.spot_range = 12.0
	flick.spot_angle = 62.0
	flick.spot_attenuation = 1.25
	flick.rotation_degrees.x = -90.0
	add_child(flick)
	flick.global_position = Vector3(-3.9, 6.6, -260.0)
	_flicker_lights.append(flick)


# Свет всегда идёт от видимой лампы, свечи или телевизора
func _build_house_lights() -> void:
	_tv_light = OmniLight3D.new()
	_tv_light.light_color = Color(0.45, 0.62, 1.0)
	_tv_light.light_energy = 1.4
	_tv_light.omni_range = 6.0
	add_child(_tv_light)
	_tv_light.global_position = Vector3(-69.5, 4.75, -226.3)

	# Отсвет телевизора в щели окна второго этажа виден с дороги
	var strip_mat := StandardMaterial3D.new()
	strip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	strip_mat.albedo_color = Color(0.3, 0.42, 0.72)
	var strip_mesh := BoxMesh.new()
	strip_mesh.size = Vector3(0.006, 1.2, 1.2)
	strip_mesh.material = strip_mat
	_tv_strip = MeshInstance3D.new()
	_tv_strip.mesh = strip_mesh
	add_child(_tv_strip)
	_tv_strip.global_position = Vector3(-52.838, 5.0, -228.0)
	var yard := OmniLight3D.new()
	yard.light_color = Color(0.5, 0.62, 1.0)
	yard.light_energy = 0.9
	yard.omni_range = 8.0
	add_child(yard)
	yard.global_position = Vector3(-51.4, 5.0, -228.0)
	_flicker_lights.append(yard)

	# Висячие лампы: часть включена, часть мертва
	_ceiling_lamp(Vector3(-54.0, 3.28, -222.0), true, 0.75)
	_ceiling_lamp(Vector3(-65.0, 3.28, -222.0), false, 0.0)
	_ceiling_lamp(Vector3(-62.0, 3.28, -228.0), true, 0.55)
	_ceiling_lamp(Vector3(-68.0, 3.28, -228.0), false, 0.0)
	_ceiling_lamp(Vector3(-54.0, 6.72, -224.0), true, 0.6)
	_ceiling_lamp(Vector3(-65.0, 6.72, -222.0), false, 0.0)
	_ceiling_lamp(Vector3(-66.0, 6.72, -228.0), false, 0.0)
	_ceiling_lamp(Vector3(-47.0, 3.04, -208.5), true, 1.5)
	# Фонарь у входа подсказывает, куда идти
	_ceiling_lamp(Vector3(-51.3, 2.98, -225.0), true, 1.1)
	# Свеча на столе в гостиной
	_candle = _add_candle(Vector3(-65.6, 0.72, -222.3))


func _ceiling_lamp(top: Vector3, on: bool, energy: float) -> void:
	var cord := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.008
	cm.bottom_radius = 0.008
	cm.height = 0.34
	cm.radial_segments = 6
	cm.rings = 1
	cm.material = HouseKit.metal_mat(Color(0.05, 0.05, 0.05), 0.7)
	cord.mesh = cm
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cord)
	cord.global_position = top - Vector3.UP * 0.17
	var shade := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.05
	sm.bottom_radius = 0.2
	sm.height = 0.13
	sm.radial_segments = 14
	sm.rings = 1
	sm.material = HouseKit.metal_mat(Color(0.2, 0.19, 0.14), 0.6)
	shade.mesh = sm
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shade)
	shade.global_position = top - Vector3.UP * 0.4
	var bulb := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.042
	bm.height = 0.084
	bm.radial_segments = 10
	bm.rings = 6
	var mat := StandardMaterial3D.new()
	if on:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.82, 0.55)
	else:
		mat.albedo_color = Color(0.2, 0.19, 0.17)
		mat.roughness = 0.3
	bm.material = mat
	bulb.mesh = bm
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bulb)
	bulb.global_position = top - Vector3.UP * 0.47
	if not on:
		return
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.45)
	l.light_energy = energy
	l.omni_range = 6.5
	l.omni_attenuation = 1.3
	add_child(l)
	l.global_position = top - Vector3.UP * 0.55
	_house_lights.append(l)
	_house_lights.append(bulb)


func _add_candle(pos: Vector3) -> OmniLight3D:
	var wax := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.022
	wm.bottom_radius = 0.026
	wm.height = 0.13
	wm.radial_segments = 8
	wm.rings = 1
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.72, 0.68, 0.56)
	wm.material = wmat
	wax.mesh = wm
	wax.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wax)
	wax.global_position = pos + Vector3.UP * 0.065
	var fl := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.016
	fm.height = 0.05
	fm.radial_segments = 8
	fm.rings = 4
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.7, 0.28)
	fm.material = fmat
	fl.mesh = fm
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fl)
	fl.global_position = pos + Vector3.UP * 0.155
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.28)
	l.light_energy = 1.0
	l.omni_range = 4.5
	add_child(l)
	l.global_position = pos + Vector3.UP * 0.2
	return l


func _add_forest_tree(chunks: Dictionary, pos: Vector3, sz: Vector3, yaw: float) -> void:
	var key := [int(floor(pos.x / 30.0)), int(floor(pos.z / 30.0)), sz.y > 10.0]
	if not chunks.has(key):
		chunks[key] = []
	chunks[key].append([pos, sz, yaw])


# Текстуры полов и тёмные торцы крыш
func _dress_house() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_texture = HouseKit.tex("board_weathered.png")
	dark.albedo_color = Color(0.3, 0.27, 0.24)
	dark.uv1_triplanar = true
	dark.uv1_scale = Vector3.ONE * 0.5
	dark.roughness = 1.0
	var main := get_parent()
	for node in main.find_children("*", "MeshInstance3D", true, false):
		if node.mesh is PrismMesh:
			var p: Vector3 = node.global_position
			if p.x > -75.0 and p.x < -38.0 and p.z > -235.0 and p.z < -200.0:
				node.material_override = dark
	for node in main.find_children("floor_custom_*", "Node3D", true, false):
		var p: Vector3 = node.global_position
		if absf(p.x + 62.0) < 10.0 and absf(p.z + 225.0) < 7.0:
			TextureHelper.apply_wall_texture_to_node(node, "wood_planks", Color(0.5, 0.38, 0.28))
	for node in main.find_children("ceiling_custom_*", "Node3D", true, false):
		var p: Vector3 = node.global_position
		if absf(p.x + 56.0) < 18.0 and absf(p.z + 217.0) < 16.0:
			TextureHelper.apply_wall_texture_to_node(node, "plaster", Color(0.5, 0.48, 0.44))


# Лес рисуется участками 30 x 30 м: деревьев много, а объектов отрисовки единицы.
# Столкновения только у елей внутри зоны, за оградой туда не пройти.
func _build_forest() -> void:
	var chunks: Dictionary = {}
	var solid: Dictionary = {}
	var trees: Array = get_parent().get("highway_trees")
	for t in trees + _fill_forest(trees):
		var pos: Vector3 = t[0]
		pos.y = 0.0
		_add_forest_tree(chunks, pos, t[1], float(t[2]))
		if t[3]:
			var cell := Vector2i(int(floor(pos.x / 30.0)), int(floor(pos.z / 30.0)))
			if not solid.has(cell):
				solid[cell] = []
			solid[cell].append(pos)
	for key in chunks:
		NatureKit.add_spruce_chunk(self, chunks[key], key[2], posmod(key[0] + key[1], 3), Color.WHITE, 30.0, 95.0)
	var shape := CylinderShape3D.new()
	shape.radius = 0.38
	shape.height = 6.0
	for cell in solid:
		var body := StaticBody3D.new()
		add_child(body)
		for p in solid[cell]:
			var col := CollisionShape3D.new()
			col.shape = shape
			body.add_child(col)
			col.global_position = p + Vector3.UP * 3.0


# Между дорогой и двором был почти пустой луг, а по сюжету Итан идёт к дому через лес.
# Здесь лес загущается: ели ставятся случайно, но всегда одинаково (постоянное зерно),
# не ближе FILL_GAP друг к другу и к старым елям, не на дорогу, не на тропы, не под провода,
# не у разбитой машины и не во дворе. У тропы растут молодые ёлки, чтобы она читалась.
# Все стволы с коллизией: между ними можно пройти, но короче всего по тропе.
const FILL_SEED := 5150
const FILL_ZONES := [Rect2(-38.5, -261.0, 30.0, 60.5), Rect2(9.3, -261.0, 6.2, 60.5)]
const FILL_GAP := 3.4
const WRECK_CLEAR := Vector3(-8.6, 0.0, -249.6)


func _fill_forest(existing: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = FILL_SEED
	var taken: Array = []
	for t in existing:
		var p: Vector3 = t[0]
		taken.append(Vector3(p.x, 0.0, p.z))
	var blockers: Array = []
	for o in _map.get("objects", []):
		var kind := str(o.get("type", ""))
		if kind in ["prop_bush_foliage", "prop_bush_dead", "prop_rock_large", "prop_power_pole", "prop_streetlight"]:
			var pa: Array = o.get("position", [0, 0, 0])
			blockers.append(Vector3(float(pa[0]), 0.0, float(pa[2])))
	var wires: Array = []
	for pole in preload("res://scripts/HighwayDressing.gd").POLES:
		wires.append(Vector2((pole as Vector3).x, (pole as Vector3).z))
	var drop: Vector3 = preload("res://scripts/HighwayDressing.gd").HOUSE_DROP
	for spot in preload("res://scripts/HighwayDressing.gd").FLOOR_SPOTS:
		var c := Vector3(float(spot[1]), 0.0, float(spot[2]))
		blockers.append(c)
		if str(spot[0]) == "log":
			var d := Vector3(sin(deg_to_rad(float(spot[3]))), 0.0, cos(deg_to_rad(float(spot[3])))) * float(spot[4]) * 0.5
			blockers.append(c + d)
			blockers.append(c - d)
	wires.append(Vector2(drop.x, drop.z))
	var out: Array = []
	for zone: Rect2 in FILL_ZONES:
		for i in range(int(zone.get_area() / 5.0)):
			var p := Vector3(rng.randf_range(zone.position.x, zone.end.x), 0.0, rng.randf_range(zone.position.y, zone.end.y))
			var h := rng.randf_range(6.0, 13.8)
			var yaw := rng.randf() * TAU
			var trail_d := _trail_distance(Vector2(p.x, p.z))
			# Тропа и провода свободны; у самой тропы — только молодые ёлки
			if trail_d < 1.9 or _line_distance(Vector2(p.x, p.z), wires) < 4.3:
				continue
			var young := trail_d < 4.2
			if young:
				h = rng.randf_range(1.6, 3.4)
			if p.distance_to(WRECK_CLEAR) < 7.8:
				continue
			var gap := 2.2 if young else FILL_GAP
			var free := true
			for q: Vector3 in taken:
				if p.distance_squared_to(q) < gap * gap:
					free = false
					break
			if free:
				for b: Vector3 in blockers:
					if p.distance_squared_to(b) < 6.25:
						free = false
						break
			if not free:
				continue
			taken.append(p)
			var w := h * rng.randf_range(0.44, 0.5)
			out.append([p, Vector3(w, h, w), yaw, true])
	return out


# Расстояние от точки до ближайшей тропы карты (от её края, а не от середины)
func _trail_distance(p: Vector2) -> float:
	var best := INF
	for trail in _map.get("trails", []):
		var pts: Array = []
		for q in trail[0]:
			pts.append(Vector2(float(q[0]), float(q[1])))
		best = minf(best, _line_distance(p, pts) - float(trail[1]) * 0.5)
	return best


func _line_distance(p: Vector2, pts: Array) -> float:
	var best := INF
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


# Луна над домом: по пути от машины к дому она висит над лесом за крышей,
# и лунный свет идёт оттуда же, поэтому дом встречает Итана тёмным силуэтом.
# Луна Main стоит на севере, за туманом её не видно: здесь своя, туман её не прячет,
# она держится на одном расстоянии от камеры, как настоящая.
const MOON_DIR := Vector3(-0.887, 0.407, 0.219)   # к луне: на запад, за домом, 24° над горизонтом
const MOON_DIST := 150.0
var _moon: Node3D


func _place_moon() -> void:
	var light = get_parent().get("moon_light")
	if light is DirectionalLight3D:
		var l := light as DirectionalLight3D
		l.look_at(l.global_position - MOON_DIR, Vector3.UP)
	var sky := get_parent().get_node_or_null("SkyElements")
	if sky:
		for n in sky.get_children():
			if n is MeshInstance3D and (n as Node3D).position.distance_to(Vector3(18.0, 48.0, -75.0)) < 6.0:
				(n as Node3D).visible = false
	_moon = Node3D.new()
	_moon.name = "Moon"
	add_child(_moon)
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 3.4
	sphere.height = 6.8
	sphere.radial_segments = 28
	sphere.rings = 14
	var face := StandardMaterial3D.new()
	face.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	face.albedo_texture = TextureHelper.get_texture("res://assets/textures/moon_surface.png")
	face.albedo_color = Color(0.86, 0.9, 0.98)
	face.disable_fog = true
	sphere.material = face
	ball.mesh = sphere
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.rotation_degrees = Vector3(12.0, 40.0, 0.0)
	_moon.add_child(ball)
	var glow_tex := TextureHelper.get_texture("res://assets/textures/moon_glow.png")
	for g in [[20.0, Color(0.6, 0.74, 1.0, 0.5)], [62.0, Color(0.26, 0.4, 0.7, 0.2)]]:
		var halo := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(g[0], g[0])
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.albedo_texture = glow_tex
		gm.albedo_color = g[1]
		gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		gm.disable_fog = true
		quad.material = gm
		halo.mesh = quad
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_moon.add_child(halo)


func _add_note(pos: Vector3, text: String) -> void:
	var area := Area3D.new()
	area.set_script(load("res://scripts/Item.gd"))
	area.set_meta("item_type", "note")
	area.set_meta("note_text", text)
	add_child(area)
	area.global_position = pos




# ─── События ──────────────────────────────────────────────────────────────────

func _run_start() -> void:
	while not is_instance_valid(GameManager.player_ref) or not GameManager.player_ref.is_inside_tree():
		await get_tree().process_frame
	_player = GameManager.player_ref
	_head = _player.get("head")
	_player.set("is_in_cutscene", true)
	# Итан смотрит на разбитую машину, голова кружится
	_player.rotation.y = atan2(_player.global_position.x - WRECK_POS.x, _player.global_position.z - WRECK_POS.z)
	_head.position.y = 0.7
	_head.rotation.z = 0.25
	# Тот же заклинивший сигнал и тот же пар, что в конце вступления: кадр сменился, звук — нет
	_horn = _sound_at("res://assets/audio/intro/horn_stuck.wav", WRECK_POS + Vector3.UP, -3.0, 1.0, true)
	_steam_audio = _sound_at("res://assets/audio/intro/steam_loop.wav", WRECK_POS + Vector3.UP, -6.0, 1.0, true)
	var amb := _sound("res://assets/ambient_night.mp3", -18.0)
	if amb:
		amb.finished.disconnect(amb.queue_free)
		amb.finished.connect(amb.play)
	await get_tree().create_timer(0.3, false).timeout
	var tw := create_tween().set_parallel()
	tw.tween_property(_black, "color:a", 0.0, 1.8)
	tw.tween_property(_head, "position:y", 1.62, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_head, "rotation:z", 0.0, 2.4).set_trans(Tween.TRANS_SINE)
	await tw.finished
	_head.rotation = Vector3.ZERO
	_player.set("is_in_cutscene", false)
	_say("ИТАН", "Я знаю эти места… Отцовский дом совсем рядом.", 3.2)


# Глава 2: Итан приходит в себя на холодном полу подвала и ничего не помнит
func _run_basement_wake() -> void:
	while not is_instance_valid(GameManager.player_ref) or not GameManager.player_ref.is_inside_tree():
		await get_tree().process_frame
	_player = GameManager.player_ref
	_head = _player.get("head")
	_player.set("is_in_cutscene", true)
	_player.global_position = BASEMENT_WAKE
	_player.velocity = Vector3.ZERO
	_player.rotation.y = atan2(BASEMENT_WAKE.x - BASEMENT_LOOK.x, BASEMENT_WAKE.z - BASEMENT_LOOK.z)
	# «Продолжить» с главы 3: подвал уже позади, Итан сразу во дворе
	var save := preload("res://scripts/SaveGame.gd")
	if save.skip_basement:
		var in_escape: bool = save.entry == "ch3b"
		_player.global_position = BasementExitHatch.END_POS
		_player.rotation.y = atan2(BasementExitHatch.END_POS.x - BasementExitHatch.END_LOOK.x, BasementExitHatch.END_POS.z - BasementExitHatch.END_LOOK.z)
		_update_interior(BasementExitHatch.END_POS)
		_start_drone()
		if in_escape:
			return           # Итан в комнате отца, кадр открывает HouseChapter3
		await get_tree().create_timer(0.6).timeout
		_player.set("is_in_cutscene", false)
		create_tween().tween_property(_black, "color:a", 0.0, 1.8)
		return
	_update_interior(BASEMENT_WAKE)
	# Пробуждение — кат-сцена Jan-ky (Ch2Wake, ~12 с) поверх игры: Итан приходит в себя на полу,
	# садится, сверху копыта, дверь наверху лестницы открывается. Последний кадр — лестница,
	# и управление сразу у игрока (он уже смотрит на BASEMENT_LOOK).
	await get_tree().process_frame
	await Cutscene.overlay(self, "res://scenes/cutscenes/Ch2Wake.tscn", {"from_gameplay": true})
	_black.color.a = 0.0
	_head.position.y = 1.62
	_head.rotation = Vector3.ZERO
	_start_drone()
	_player.set("is_in_cutscene", false)


func _start_drone() -> void:
	var drone := _sound("res://assets/audio/intro/dread_drone.wav", -16.0)
	if drone:
		drone.finished.disconnect(drone.queue_free)
		drone.finished.connect(drone.play)


func _process(delta: float) -> void:
	_t += delta
	_boundary_cd = maxf(0.0, _boundary_cd - delta)
	_update_flicker()
	if is_instance_valid(_player):
		_update_interior(_player.global_position)
	if is_instance_valid(_creature):
		_creature.call("update_motion", delta, _creature_gait, _creature_speed)
	if is_instance_valid(_moon):
		var view_cam := get_viewport().get_camera_3d()
		if view_cam:
			_moon.global_position = view_cam.global_position + MOON_DIR * MOON_DIST
	if _listening and not _caught and is_instance_valid(_player):
		var breath: Variant = _player.get("breath_sys")
		if breath and not breath.call("is_breath_held"):
			_breath_left -= get_process_delta_time()
			if _breath_left <= 0.0:
				_on_caught("Оно услышало твоё дыхание. Зажми [Q] и не отпускай.")
	if _hide_watch and not _caught and is_instance_valid(_player) and not _is_hidden():
		_on_caught("Оно увидело тебя.")
	if _ending or not is_instance_valid(_player) or _player.get("is_in_cutscene") == true:
		return
	var pos := _player.global_position
	if _basement_mode:
		return
	_update_story(pos)
	_update_boundary_hints(pos)


func _update_flicker() -> void:
	var off := sin(_t * 13.0) * cos(_t * 7.3) > 0.55
	if is_instance_valid(_car_light):
		var dim := sin(_t * 23.0) < -0.85
		_car_light.light_energy = 0.8 if dim else 5.0
		# Стекло той же фары на машине мигает вместе со светом
		if not is_instance_valid(_ethan_car):
			_ethan_car = get_tree().get_first_node_in_group("ethan_car")
		if is_instance_valid(_ethan_car):
			_ethan_car.call("set_right_lamp", 0.5 if dim else 2.6)
	if _flicker_lights.size() > 0 and is_instance_valid(_flicker_lights[0]):
		_flicker_lights[0].light_energy = 0.15 if off else 2.2
	if is_instance_valid(_tv_light) and _tv_light.visible:
		var n := 0.75 + 0.5 * sin(_t * 31.0) * cos(_t * 17.0)
		_tv_light.light_energy = 1.8 * n
		if _flicker_lights.size() > 1:
			_flicker_lights[1].light_energy = 1.1 * n
	if is_instance_valid(_candle):
		_candle.light_energy = 1.0 + 0.18 * sin(_t * 11.0) + 0.1 * sin(_t * 27.0)


func _update_story(pos: Vector3) -> void:
	# Сигнал смолкает сам собой, дальше только лес
	if _t > 8.0 and _once("horn_stop"):
		if is_instance_valid(_horn):
			_horn.finished.disconnect(_horn.play)
			_horn.stop()
			_horn.queue_free()
			_sound_at("res://assets/audio/intro/horn_die.wav", WRECK_POS + Vector3.UP, -3.0)
	if pos.x < -46.0 and absf(pos.z + 225.0) < 4.0 and pos.y < 2.0 and _once("porch"):
		_say("ИТАН", "Полицейская лента… Дверь не заперта: здесь уже побывала полиция.", 3.6)

	var inside := pos.x > -71.0 and pos.x < -53.2 and pos.z > -231.0 and pos.z < -219.0
	# Вошёл, не позвав: Итан всё равно окликает дом (сюжетная реплика не пропадает)
	if inside and not _done.has("called") and pos.x < -54.5:
		_on_call()
	if inside and pos.y > 2.8 and pos.x < -59.3 and pos.z > -225.0 and _once("father_room"):
		_say("ИТАН", "Комната отца…", 1.8)
	if _done.has("father") and inside and pos.y > 2.8 and pos.x < -59.4 and pos.z < -225.3 and _once("sam"):
		_sam_at = _t
		_say("ИТАН", SAM_LINE, 7.2)
	# «Наше место» вспоминается у двери, когда Итан уже договорил про брата и повернулся к выходу
	var sam_said := _done.has("sam") and _t - _sam_at > 7.4 and preload("res://scripts/GameVoice.gd").left() <= 0.0
	if sam_said and inside and pos.y > 2.8 and pos.x > -61.4 and pos.z < -226.6 and pos.z > -229.4 and not _done.has("names") and _once("memory"):
		_say("ИТАН", "Постой… Наше место. Мы с Сэмом написали там имена — в углу, где никто не заметит.", 4.6)
	# Побег: бегом по дому нельзя, существо слышит
	if _done.has("creature_gone") and not _done.has("tripped") and not _caught and inside:
		_run_t = _run_t + get_process_delta_time() if _player.get("is_sprinting") == true else 0.0
		if _run_t > 0.35:
			_run_t = 0.0
			_on_heard_running()

	# Побег: снаружи Итан бежит и спотыкается
	if _done.has("creature_gone") and pos.x > -50.0 and pos.y < 1.5 and absf(pos.z + 223.0) < 8.0 and _once("tripped"):
		_run_trip()
	if _done.has("tripped") and pos.x > -55.4 and pos.x < -53.2 and pos.z > -212.6 and pos.z < -204.0 and _once("at_garage"):
		_say("ИТАН", "Сердце колотится… Надо увидеть, что это.", 3.0)
		# Выглянуть можно сразу: существо само встанет на место, когда игрок выглянет
		_show_peek_spot()
	if _done.has("peeked") and pos.z < -212.4 and pos.x > -55.4 and pos.x < -52.6 and _once("corner"):
		_run_corner()

func _update_boundary_hints(pos: Vector3) -> void:
	if _boundary_cd > 0.0:
		return
	if absf(pos.x) < 12.0 and pos.z < -261.0 and pos.z > -266.0:
		_say("ИТАН", "Дорогу завалило, здесь не пройти.", 2.4)
		_boundary_cd = 8.0
		return
	var p2 := Vector2(pos.x, pos.z)
	for seg in _segments:
		var a := Vector2(seg[0].x, seg[0].z)
		var b := Vector2(seg[1].x, seg[1].z)
		if Geometry2D.get_closest_point_to_segment(p2, a, b).distance_to(p2) < 2.0:
			var where := "Не туда. Сначала дом отца."
			if _done.has("creature_gone"):
				where = "Не туда. К гаражу!"
			elif _done.has("called"):
				where = "Не туда. Мне нужно в дом."
			_say("ИТАН", where, 2.4)
			_boundary_cd = 8.0
			return
















# После скримера финал из кат-сцены: Итана волокут за ворота, затем он очнётся в подвале дома отца
func _finish() -> void:
	GameManager.intro_epilogue = true
	GameManager.wake_in_basement = true
	GameManager.change_scene_fast("res://scenes/IntroCutscene.tscn")


# ─── Глава 1: дом ─────────────────────────────────────────────────────────────




func _wall_writing(what: String, at: Vector3, tilt: float, px: float, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = what
	l.font_size = 64
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = true
	add_child(l)
	l.global_position = at
	l.rotation_degrees.z = tilt
	return l


const TAPE_Y := 0.264   # верх досок крыльца 0.40, рисунок досок чуть выше


# Полоса вдоль Z, слегка волнистая: лежит на полу и местами приподнята
func _tape_mesh(length: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
	var at := func(i: int, side: float) -> Vector3:
		var z := (float(i) / n - 0.5) * length
		return Vector3(side * width * 0.5 + 0.025 * sin(z * 4.0), 0.008 + 0.008 * sin(z * 9.0 + side * 0.7), z)
	for i in n:
		for v: Vector3 in [at.call(i, -1.0), at.call(i, 1.0), at.call(i + 1, 1.0), at.call(i, -1.0), at.call(i + 1, 1.0), at.call(i + 1, -1.0)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


# Полицейская лента на входе, правила бабушки рукой отца, улики в комнате отца
func _build_chapter_props() -> void:
	var tape := StandardMaterial3D.new()
	tape.albedo_color = Color(0.86, 0.72, 0.08)
	tape.roughness = 0.6
	tape.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Полиция уже ушла, дверь приоткрыта: сорванная лента лежит на крыльце
	# (натянутая висела в воздухе перед открытой дверью)
	for k in [[1.2, -1.2, 1.5, 24.0], [0.8, 1.0, 0.9, -38.0], [1.75, -0.1, 0.6, 71.0]]:
		var band := MeshInstance3D.new()
		band.name = "PoliceTape"
		band.mesh = _tape_mesh(float(k[2]), 0.075)
		band.material_override = tape
		add_child(band)
		band.global_position = FRONT_DOOR + Vector3(float(k[0]), TAPE_Y, float(k[1]))
		band.rotation_degrees.y = float(k[3])
		if float(k[2]) > 1.0:
			var text := Label3D.new()
			text.text = "ПОЛИЦИЯ · НЕ ВХОДИТЬ"
			text.font_size = 28
			text.pixel_size = 0.0016
			text.modulate = Color(0.05, 0.04, 0.02)
			text.outline_size = 0
			text.position = Vector3(0.0, 0.022, 0.0)
			text.rotation_degrees = Vector3(-90.0, 90.0, 0.0)
			band.add_child(text)
	# Правила на стене у входа: тот же текст, что у бабушки на заправке
	var rules := Label3D.new()
	rules.text = RULES
	rules.font_size = 34
	rules.pixel_size = 0.0019
	rules.modulate = Color(0.16, 0.13, 0.11, 0.9)
	rules.outline_size = 0
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(rules)
	rules.global_position = Vector3(-53.32, 1.55, -227.2)
	rules.rotation_degrees.y = -90.0
	# «Наше место»: детские буквы на стене справа от шкафа Сэма
	_wall_writing("СЭМ", Vector3(-69.9, 4.02, -230.81), 7.0, 0.0021, Color(0.82, 0.78, 0.66))
	_wall_writing("ИТАН", Vector3(-69.62, 3.86, -230.81), -5.0, 0.0021, Color(0.82, 0.78, 0.66))
	_names_warning = get_node_or_null("BloodMessage")
	if _names_warning:
		_names_warning.visible = _basement_mode
	# Улики в комнате отца
	var paper := _flat_mat(Color(0.82, 0.78, 0.68))
	var dark := _flat_mat(Color(0.12, 0.1, 0.09))
	_prop(Vector3(0.22, 0.17, 0.02), Vector3(-67.45, 4.32, -219.5), Vector3(-12.0, 160.0, 0.0), _flat_mat(Color(0.32, 0.24, 0.16)))
	var photo := PhotoView.print_on(self, PhotoView.SCRATCHED, Vector2(0.186, 0.143))
	photo.global_position = Vector3(-67.45, 4.32, -219.5)
	photo.rotation_degrees = Vector3(-12.0, 160.0, 0.0)
	photo.position += photo.global_basis.z * 0.0115
	_prop(Vector3(0.17, 0.035, 0.24), Vector3(-64.0, 4.25, -219.5), Vector3(0.0, 12.0, 0.0), _flat_mat(Color(0.22, 0.12, 0.07)))
	_prop(Vector3(0.28, 0.4, 0.008), Vector3(-63.1, 5.05, -219.32), Vector3(0.0, 0.0, 1.5), paper)
	_prop(Vector3(0.05, 0.022, 0.11), Vector3(-63.25, 4.24, -219.62), Vector3(0.0, -30.0, 0.0), dark)
	_calendar(Vector3(-63.1, 5.05, -219.32))
	_crumple_sheet.call_deferred()


# Настенный календарь отца: ноябрь, обведена суббота, 4-е — ночь, когда Итан разбился
func _calendar(at: Vector3) -> void:
	var page := Node3D.new()
	add_child(page)
	page.global_position = at + Vector3(0.0, 0.0, -0.0052)
	page.rotation_degrees = Vector3(0.0, 180.0, -1.5)
	var ink := Color(0.13, 0.11, 0.1)
	_page_text(page, "НОЯБРЬ", Vector2(0.0, 0.145), 44, ink)
	var names := ["ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ", "ВС"]
	for d in range(7):
		var x := (float(d) - 3.0) * 0.036
		var tint := Color(0.5, 0.08, 0.06) if d > 4 else ink
		_page_text(page, names[d], Vector2(x, 0.092), 20, tint)
		for week in range(5):
			var day := week * 7 + d - 1        # первое число — среда
			if day >= 1 and day <= 30:
				_page_text(page, str(day), Vector2(x, 0.052 - 0.04 * float(week)), 26, tint)
	var ring := MeshInstance3D.new()
	var loop := TorusMesh.new()
	loop.inner_radius = 0.0155
	loop.outer_radius = 0.0185
	loop.rings = 28
	loop.ring_segments = 6
	loop.material = _flat_mat(Color(0.62, 0.04, 0.03))
	ring.mesh = loop
	page.add_child(ring)
	ring.position = Vector3(2.0 * 0.036, 0.052, 0.0)
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring.scale = Vector3(1.15, 0.2, 1.0)


func _page_text(page: Node3D, text: String, at: Vector2, px: int, tint: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = px
	l.pixel_size = 0.0008
	l.modulate = tint
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	page.add_child(l)
	l.position = Vector3(at.x, at.y, 0.001)


# Смятая простыня на кровати отца (по сюжету «как будто он встал минуту назад»).
# Высоту берём по самому матрасу (широкая плоская деталь кровати), а не по коллизии:
# коллизия кровати — коробка до верха изголовья, и простыня по ней висела в воздухе.
const FATHER_BED := Vector3(-69.3, 0.0, -220.7)
func _crumple_sheet() -> void:
	# Только в главе 1: в главе 3 (та же карта после подвала) кровать отодвигают, и складки повисли бы
	if _basement_mode:
		return
	await get_tree().process_frame
	var top := -INF
	for n in get_parent().find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		# Видимость не проверяем: пока игрок снаружи, внутренности дома скрыты (_set_interior)
		if mi.mesh == null:
			continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		var c := box.get_center()
		if Vector2(c.x - FATHER_BED.x, c.z - FATHER_BED.z).length() > 0.8 or box.position.y < 3.3 or box.end.y > 4.3:
			continue
		# Матрас: широкий (больше 1 м по обеим сторонам) и невысокий
		if box.size.x > 1.0 and box.size.z > 1.0 and box.size.y < 0.45:
			top = maxf(top, box.end.y)
	if top == -INF:
		return
	# Тон того же одеяла, что на кровати. Раньше складками были три наклонённых бруска
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.4, 0.42, 0.5)
	cloth.roughness = 0.95
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.normal_enabled = true
	cloth.normal_texture = load("res://assets/textures/surface/fabric_n.png")
	cloth.normal_scale = 0.5
	var sheet := MeshInstance3D.new()
	sheet.name = "CrumpledSheet"
	sheet.mesh = _cloth_mesh(Vector2(0.95, 1.2))
	sheet.material_override = cloth
	add_child(sheet)
	sheet.global_position = FATHER_BED + Vector3(0.5, top + 0.004, 0.0)
	sheet.rotation_degrees.y = 5.0


# Высота ткани в точке: мягкие неровные складки, к краям ложится на матрас,
# а у одного края скомкана валиком, будто одеяло откинули
func _cloth_height(u: float, v: float) -> float:
	var warp := 0.5 * sin(v * 7.0 + 1.3) + 0.3 * sin(v * 13.0 + u * 4.0)
	var folds := pow(0.5 + 0.5 * sin(u * 17.0 + warp * 2.2), 2.0) * 0.022
	folds += pow(0.5 + 0.5 * sin(v * 15.0 - u * 9.0 + 2.0), 3.0) * 0.014
	var roll := exp(-pow((u - 0.2 - 0.05 * sin(v * 6.0)) / 0.09, 2.0)) * (0.05 + 0.015 * sin(v * 11.0))
	var edge := smoothstep(0.0, 0.1, u) * smoothstep(0.0, 0.1, 1.0 - u) * smoothstep(0.0, 0.08, v) * smoothstep(0.0, 0.08, 1.0 - v)
	return (folds + roll) * edge


func _cloth_mesh(size: Vector2) -> ArrayMesh:
	var n := 48
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(n + 1):
		for k in range(n + 1):
			var u := float(i) / n
			var v := float(k) / n
			# Край неровный, а не по линейке
			var x := (u - 0.5) * size.x + 0.03 * sin(v * 9.0 + 0.7) * (2.0 * u - 1.0)
			var z := (v - 0.5) * size.y + 0.025 * sin(u * 8.0 + 2.1) * (2.0 * v - 1.0)
			st.set_uv(Vector2(u, v) * 3.0)
			st.add_vertex(Vector3(x, _cloth_height(u, v), z))
	for i in range(n):
		for k in range(n):
			var a := i * (n + 1) + k
			var b := a + n + 1
			for idx in [a, b, a + 1, b, b + 1, a + 1]:
				st.add_index(idx)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m


func _prop(size: Vector3, pos: Vector3, rot: Vector3, mat: Material, offset: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	add_child(mi)
	mi.global_position = pos
	mi.rotation_degrees = rot
	mi.position += mi.global_transform.basis * offset


func _spot(pos: Vector3, side: Vector3, action: String, use: Callable) -> StorySpot:
	var s := StorySpot.new()
	s.setup(action, use, side)
	add_child(s)
	s.global_position = pos
	_spots.append(s)
	return s


func _drop(s: Variant) -> void:
	if is_instance_valid(s):
		s.queue_free()


# Дверь не заперта: полиция сняла доски, Итан входит без лома
func _open_front_door() -> void:
	for n in get_parent().find_children("*", "Node3D", true, false):
		if n.has_method("get_door_info") and n.name != "Panel" and n.global_position.distance_to(FRONT_DOOR) < 1.2:
			n.set("door_boards_broken", true)
			n.set("requires_boards", false)
			var boards = n.get_node_or_null("Boards")
			if boards:
				boards.queue_free()
			if not _basement_mode and n.get("is_open") != true:
				n.call("open_by_enemy", null)
			break
	# Лом и ключ от калитки из старого сюжета больше не нужны
	for n in get_parent().find_children("*", "Area3D", true, false):
		if n.has_meta("item_type"):
			var p: Vector3 = (n as Node3D).global_position
			if p.distance_to(Vector3(-50.8, 1.2, -204.8)) < 1.5 or p.distance_to(Vector3(-66.5, 4.3, -230.3)) < 1.5:
				n.queue_free()
	if _basement_mode:
		return
	_call_spot = _spot(FRONT_DOOR + Vector3(0.85, 1.0, 0.0), Vector3(0.6, 2.0, 1.8), "Позвать", _on_call)
	_spot(Vector3(-69.3, 3.95, -220.7), Vector3(2.3, 1.0, 1.7), "Посмотреть на кровать", _on_father_bed)
	_spot(Vector3(-67.45, 4.32, -219.5), Vector3(0.4, 0.35, 0.3), "Взять фотографию", _on_photo)
	_spot(Vector3(-64.0, 4.26, -219.5), Vector3(0.4, 0.25, 0.4), "Открыть дневник", _on_clue.bind("Дневник отца. Последние страницы вырваны."))
	_spot(Vector3(-63.1, 5.05, -219.35), Vector3(0.45, 0.55, 0.2), "Посмотреть календарь", _on_clue.bind("Календарь. Обведено число… Это день, когда я разбился на дороге."))
	_spot(Vector3(-63.25, 4.25, -219.62), Vector3(0.3, 0.2, 0.3), "Включить диктофон", _on_tape)
	_spot(Vector3(-53.45, 1.55, -227.2), Vector3(0.25, 0.8, 1.2), "Прочитать", _on_clue.bind("Это почерк отца… Те же правила, что у бабушки на заправке. Он знал."))
	_spot(Vector3(-66.0, 5.02, -230.72), Vector3(2.1, 0.75, 0.25), "Рассмотреть снимки", _on_trailcam)
	_spot(Vector3(-66.0, 0.76, -222.36), Vector3(0.45, 0.12, 0.35), "Прочитать газету", _look_at.bind("newspaper.webp", Rect2(0, 0, 1, 1), "«Чёрный олень снова у дороги. Водителей просят не останавливаться». Отец обвёл это дважды."))
	_spot(Vector3(-60.52, 1.5, -230.03), Vector3(0.4, 0.32, 0.12), "Рассмотреть рисунок", _on_drawing)
	# Справа от шкафа, у самой стены: раньше точка была зажата в щели за шкафом, и её не находили
	_names_spot = _spot(Vector3(-69.75, 4.0, -230.7), Vector3(0.75, 0.9, 0.35), "Присмотреться к углу", _on_names)


func _on_call() -> void:
	if _done.has("called"):
		return
	_done["called"] = true
	_drop(_call_spot)
	_say("ИТАН", "Здесь кто-нибудь есть?", 2.2)
	await get_tree().create_timer(2.8, false).timeout
	_say("", "Тишина.", 1.8)


func _on_father_bed() -> void:
	if _done.has("father"):
		_say("ИТАН", "Кровать стоит криво… Её двигали. Тяжёлая.", 3.0)
		return
	_done["father"] = true
	_say("ИТАН", "Пустая… Простыня смята, будто он встал минуту назад.", 3.2)
	await get_tree().create_timer(maxf(3.8, preload("res://scripts/GameVoice.gd").left() + 0.3), false).timeout
	_say("ИТАН", FATHER_LINE, 8.5)


func _on_clue(text: String) -> void:
	_clues += 1
	_say("ИТАН", text, 3.6)


# Снимок у глаз, пока звучит реплика. Второе нажатие опускает его раньше
func _on_photo() -> void:
	if is_instance_valid(_photo_view):
		_photo_view.call("lower")
		return
	_on_clue("Семейное фото… Отец, Сэм, я. И ещё кто-то: его лицо зачёркнуто ручкой. Кто это?")
	_photo_view = PhotoView.open(self, PhotoView.SCRATCHED, maxf(5.0, preload("res://scripts/GameVoice.gd").left() + 1.0))


# Лист или снимок у глаз вместе с репликой
func _look_at(file: String, part: Rect2, text: String) -> void:
	if is_instance_valid(_photo_view):
		_photo_view.call("lower")
		return
	_on_clue(text)
	_photo_view = PhotoView.open(self, PhotoView.HOUSE + file, 5.0, part)


# Стена Сэма: отец к октябрю уже не вставал, а камера сняла его в лесу
func _on_trailcam() -> void:
	if is_instance_valid(_photo_view):
		_photo_view.call("lower")
		return
	_look_at("trailcam.webp", Rect2(0.5, 0.0, 0.25, 0.5), "Снимки с камеры 04. Олень… Снова олень. А здесь он стоит на задних ногах.")
	var first: Node = _photo_view
	await get_tree().create_timer(5.6, false).timeout
	# Опустил снимок раньше и взял другой: второй не навязываем
	if is_instance_valid(_photo_view) and _photo_view != first:
		return
	if is_instance_valid(first):
		first.queue_free()
	_photo_view = PhotoView.open(self, PhotoView.HOUSE + "trailcam.webp", 5.0, Rect2(0.25, 0.5, 0.25, 0.5))
	_say("ИТАН", "И папа. Двенадцатое октября, три часа ночи. Он ведь тогда уже не вставал.", 4.6)


func _on_drawing() -> void:
	_look_at("kid_drawing.webp", Rect2(0, 0, 1, 1), "Мой рисунок. Мне тут семь. Папа, Сэм, я… А кто держит меня за плечо?")


func _on_tape() -> void:
	_clues += 1
	_sound("res://assets/audio/tv_static.wav", -14.0, 1.4)
	await get_tree().create_timer(0.6, false).timeout
	_say("ОТЕЦ (ЗАПИСЬ)", "«Сэм, если я не вернусь до рассвета, не открывай подвал».", 4.0)


func _on_names() -> void:
	if not _done.has("sam") or _done.has("names"):
		return
	_done["names"] = true
	_drop(_names_spot)
	if is_instance_valid(_names_warning):
		_names_warning.visible = true
	_say("ИТАН", "«СЭМ» и «ИТАН»… Детский почерк. А над ними…", 3.2)
	await get_tree().create_timer(3.6, false).timeout
	_say("", "«ИТАН, ЕСЛИ ТЫ ЭТО ЧИТАЕШЬ — БЕГИ. ОНО ИДЁТ…»", 4.2)
	await get_tree().create_timer(4.8, false).timeout
	_run_hooves(false)


# ─── Глава 1: копыта и прятки ─────────────────────────────────────────────────

# Спрятался = сидит в шкафу на втором этаже
func _is_hidden() -> bool:
	if _player.get("is_hiding") != true:
		return false
	var spot = _player.get("hiding_node")
	return is_instance_valid(spot) and (spot as Node3D).global_position.y > 3.0


func _hoof(kind: String, at: Vector3, db: float) -> void:
	_sound_at("res://assets/audio/cutscenes/hoof_%s_%d.wav" % [kind, randi() % 4 + 1], at, db, randf_range(0.94, 1.04))


# Поимка начинает прятки заново, а прежний заход ещё ждёт свои таймеры. Номер захода
# не даёт ему продолжить: иначе два существа ходили по комнате разом
var _hoof_run := 0

func _run_hooves(retry: bool) -> void:
	_hoof_run += 1
	var id := _hoof_run
	var over := func() -> bool: return _caught or id != _hoof_run
	_caught = false
	_listening = false
	_hide_watch = false
	if not retry:
		# Снаружи стук: не шаги человека, а копыта
		for k in range(3):
			_hoof("ground", Vector3(-46.0 + k * 0.5, 0.2, -225.0), -2.0)
			await get_tree().create_timer(0.8, false).timeout
		_say("ИТАН", "…Это не шаги. Копыта.", 2.0)
		await get_tree().create_timer(1.4, false).timeout
	await _leg_cutscene(retry)
	_done["threat"] = true
	# Семь секунд, чтобы залезть в шкаф
	if not await _hide_countdown(HIDE_SECONDS):
		_on_caught("Оно увидело тебя. Успей в шкаф, пока оно идёт по коридору.")
		return
	_done["hidden"] = true
	# Дверь медленно открывается: в проёме когти, существо осматривает комнату
	_creature = SkinwalkerModel.new()
	get_tree().current_scene.add_child(_creature)
	_creature.global_position = SAM_DOOR + Vector3(0.9, 0.0, 0.0)
	_dim_outline(_creature)
	_creature.rotation.y = -PI * 0.5
	var door := _door_at(SAM_DOOR)
	if door:
		door.call("open_by_enemy", _creature)
	_hide_watch = true
	_warn.text = GameManager.key_names("[Q / Y, зажать]  Задержи дыхание")
	_warn.modulate.a = 1.0
	_creature_gait = "walk"
	_creature_speed = 0.5
	var tw2 := create_tween()
	tw2.tween_property(_creature, "global_position", SAM_DOOR + Vector3(-0.15, 0.0, 0.0), 1.6)
	await tw2.finished
	if over.call():
		return
	_creature_gait = "idle"
	_creature_speed = 0.0
	_sound_at("res://assets/audio/monster/monster_breath.wav", SAM_DOOR + Vector3(0.0, 2.0, 0.0), -2.0)
	# Стоит и слушает: дышать нельзя
	_breath_left = BREATH_GRACE
	_listening = true
	for look: float in [-PI * 0.25, -PI * 0.75, -PI * 0.5]:
		var turn := create_tween()
		turn.tween_property(_creature, "rotation:y", look, 1.0).set_trans(Tween.TRANS_SINE)
		await turn.finished
		await get_tree().create_timer(0.6, false).timeout
		if over.call():
			return
	_listening = false
	create_tween().tween_property(_warn, "modulate:a", 0.0, 0.4)
	# Ничего не заметило и ушло в соседнюю комнату
	_creature_gait = "walk"
	_creature_speed = 0.55
	var turn_out := create_tween()
	turn_out.tween_property(_creature, "rotation:y", 0.0, 0.6)
	await turn_out.finished
	if over.call():
		return
	var away := create_tween()
	away.tween_property(_creature, "global_position", Vector3(-58.0, 3.48, -222.6), 3.4)
	await away.finished
	if over.call():
		return
	_hide_watch = false
	_creature.queue_free()
	_creature = null
	for k in range(2):
		_hoof("muffled", Vector3(-62.0, 3.6, -222.0), -6.0)
		await get_tree().create_timer(0.9, false).timeout
		if over.call():
			return
	_done["creature_gone"] = true
	_say("ИТАН", "Ушло в соседнюю комнату… Надо выбираться. Тихо.", 3.4)


# Кат-сцена: камера у самого пола, видно только ноги существа. Копыта стучат в такт,
# оно входит в открытую дверь, поднимается по лестнице и идёт по коридору к комнате Сэма.
# При повторе после смерти показывается только последний кадр.
const HIDE_SECONDS := 7.0
const HIDE_TASK := "Спрячься в шкаф в комнате Сэма"
const BREATH_GRACE := 1.4         # столько можно дышать, пока оно слушает, потом услышит
var _listening := false
const LEG_SHOTS := [
	# откуда, куда, секунды, камера, взгляд камеры
	[Vector3(-50.6, 0.16, -225.0), Vector3(-54.15, 0.16, -225.0), 3.0, Vector3(-55.65, 0.2, -225.0), Vector3(-53.0, 0.52, -225.0)],
	# На лестнице камера идёт следом, низко у ступеней: в кадре только ноги
	[Vector3(-56.0, 0.16, -223.9), Vector3(-56.0, 3.1, -228.6), 3.2, Vector3(0.38, 0.32, 1.05), Vector3(0.0, 0.5, -0.45), true],
	[Vector3(-55.9, 3.48, -230.0), Vector3(-57.75, 3.48, -229.05), 2.6, Vector3(-58.65, 3.57, -228.15), Vector3(-56.9, 3.92, -229.55)],
]


func _leg_cutscene(short: bool) -> void:
	_player.set("is_in_cutscene", true)
	_player.velocity = Vector3.ZERO
	var ui = GameManager.ui_ref
	var ui_shown: bool = ui != null and ui.visible
	if ui:
		ui.visible = false
	if is_instance_valid(_missions):
		_missions.visible = false
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.03
	add_child(cam)
	var legs := SkinwalkerModel.new()
	get_tree().current_scene.add_child(legs)
	_dim_outline(legs)
	_creature = legs
	_creature_gait = "walk"
	_creature_speed = 0.6
	var shots: Array = LEG_SHOTS.duplicate()
	if short:
		shots = [LEG_SHOTS[2]]
	for shot: Array in shots:
		var from: Vector3 = shot[0]
		var to: Vector3 = shot[1]
		_black.color.a = 1.0
		legs.global_position = from
		legs.rotation.y = atan2(to.x - from.x, to.z - from.z)  # лицо модели вдоль +Z
		var follow: bool = shot.size() > 5 and shot[5]
		if follow:
			cam.global_position = from + (shot[3] as Vector3)
			cam.look_at(from + (shot[4] as Vector3), Vector3.UP)
		else:
			cam.global_position = shot[3]
			cam.look_at(shot[4], Vector3.UP)
		cam.make_current()
		await get_tree().process_frame
		var fade := create_tween()
		fade.tween_property(_black, "color:a", 0.0, 0.22)
		var walk := create_tween()
		walk.tween_property(legs, "global_position", to, float(shot[2]))
		var t := 0.0
		var step := 0.12
		while walk.is_running():
			await get_tree().process_frame
			t += get_process_delta_time()
			if follow:
				cam.global_position = legs.global_position + (shot[3] as Vector3)
				cam.look_at(legs.global_position + (shot[4] as Vector3), Vector3.UP)
			if t >= step:
				_hoof("wood", legs.global_position + Vector3(0.0, 0.1, 0.0), 4.0)
				step += 0.5
		await get_tree().create_timer(0.25, false).timeout
	# Последний шаг уже у самой двери, и экран гаснет
	_hoof("wood", SAM_DOOR + Vector3(0.6, 0.2, 0.0), 6.0)
	_black.color.a = 1.0
	legs.queue_free()
	_creature = null
	cam.queue_free()
	var own_cam = _player.get("camera")
	if own_cam:
		(own_cam as Camera3D).make_current()
	if ui and ui_shown:
		ui.visible = true
	if is_instance_valid(_missions):
		_missions.visible = true
	_player.set("is_in_cutscene", false)
	var back := create_tween()
	back.tween_property(_black, "color:a", 0.0, 0.3)


# Отсчёт: крупные цифры и сердце. Залез в шкаф — оно подходит к двери чуть раньше
func _hide_countdown(seconds: float) -> bool:
	# Цифр на экране нет: сколько осталось, слышно по копытам и сердцу
	_warn.text = "СПРЯЧЬСЯ В ШКАФ"
	_warn.modulate.a = 1.0
	create_tween().tween_property(_warn, "modulate:a", 0.0, 0.8).set_delay(2.2)
	var heart := _sound("res://assets/heart.mp3", -4.0, 1.25)
	var left := seconds
	var beat := 0.0
	var inside := 0.0
	while left > 0.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		left -= dt
		if is_instance_valid(heart):
			heart.pitch_scale = lerpf(1.6, 1.1, left / seconds)
		beat -= dt
		if beat <= 0.0:
			# Стук всё ближе к двери комнаты
			_hoof("wood", SAM_DOOR + Vector3(1.6 - (seconds - left) * 0.2, 0.3, -0.7), 3.0 + (seconds - left) * 0.6)
			beat = 0.85
		if _is_hidden():
			inside += dt
			if inside > 1.2:
				break
		else:
			inside = 0.0
	create_tween().tween_property(_warn, "modulate:a", 0.0, 0.3)
	if is_instance_valid(heart):
		heart.stop()
	return _is_hidden()


# В темноте видно только контур и глаза: слабый холодный свет из-за спины
func _dim_outline(model: Node3D) -> void:
	model.call("set_eye_glow", 1.0)
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.55, 0.66, 0.95)
	rim.light_energy = 1.1
	rim.omni_range = 3.2
	rim.shadow_enabled = false
	model.add_child(rim)
	rim.position = Vector3(0.0, 2.2, 0.9)


func _door_at(pos: Vector3) -> Node:
	for n in get_parent().find_children("*", "Node3D", true, false):
		if n.has_method("get_door_info") and n.name != "Panel" and n.global_position.distance_to(pos) < 1.0:
			return n
	return null


# Заметило: скример, затем снова в углу, копыта ещё раз поднимаются по лестнице
func _on_caught(reason: String) -> void:
	if _caught:
		return
	_caught = true
	_hide_watch = false
	_listening = false
	_done.erase("hidden")
	_done.erase("creature_gone")
	_missions.back_to(HIDE_TASK)
	_player.set("is_in_cutscene", true)
	_warn.modulate.a = 0.0
	var scare := SkinwalkerScare.new()
	add_child(scare)
	await scare.finished
	scare.queue_free()
	_black.color.a = 1.0
	_say("", GameManager.key_names(reason), 3.2)
	await get_tree().create_timer(3.5, false).timeout
	if is_instance_valid(_creature):
		_creature.queue_free()
	_creature = null
	var door := _door_at(SAM_DOOR)
	if door and door.get("is_open") == true and door.has_method("interact"):
		door.call("interact", null)
	_black.color.a = 1.0
	# Нашли в шкафу: выйти из укрытия, иначе ходьба и столкновения остаются выключены
	if _player.get("is_hiding") == true:
		_player.call("exit_hiding")
	_player.global_position = SAM_WARDROBE + Vector3(1.4, 0.1, 0.4)
	_player.velocity = Vector3.ZERO
	_player.set("is_in_cutscene", false)
	var fade := create_tween()
	fade.tween_property(_black, "color:a", 0.0, 1.2)
	_say("ИТАН", "Нельзя, чтобы оно меня увидело. Шкаф… Только в шкаф.", 3.2)
	await get_tree().create_timer(3.4, false).timeout
	_run_hooves(true)


# Побежал по дому после того, как существо ушло: оно слышит, всё заново из шкафа
func _on_heard_running() -> void:
	if _caught:
		return
	for k in range(3):
		_hoof("wood", Vector3(-58.0, 3.6, -222.6), 4.0)
	_on_caught("Оно услышало твои шаги. По дому — только шагом.")


# ─── Глава 1: побег ───────────────────────────────────────────────────────────

func _run_trip() -> void:
	_player.set("is_in_cutscene", true)
	# Летит вперёд туда, куда бежал: раньше камера просто опускалась на месте
	var dir := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	if dir.length() < 0.5:
		dir = -_player.global_basis.z
	dir.y = 0.0
	dir = dir.normalized()
	_player.velocity = Vector3.ZERO
	_sound("res://assets/audio/player_step.wav", 0.0, 0.55)
	var fall := create_tween().set_parallel()
	fall.tween_property(_head, "position:y", 0.36, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(_head, "rotation:x", deg_to_rad(-38.0), 0.4).set_trans(Tween.TRANS_SINE)
	fall.tween_property(_head, "rotation:z", deg_to_rad(9.0), 0.45)
	fall.tween_method(func(v: float) -> void: _player.move_and_collide(dir * v * get_process_delta_time()), 4.2, 1.6, 0.5)
	await fall.finished
	_sound("res://assets/audio/intro/body_fall.wav", -6.0, 1.1)
	# Удар о землю: короткий отскок, голова поднимается
	var hit := create_tween()
	hit.tween_property(_head, "position:y", 0.46, 0.09)
	hit.tween_property(_head, "position:y", 0.38, 0.14)
	hit.parallel().tween_property(_head, "rotation:x", deg_to_rad(-8.0), 0.5).set_trans(Tween.TRANS_SINE)
	_say("ИТАН", "Ах!..", 1.2)
	await get_tree().create_timer(0.9, false).timeout
	_say("ИТАН", "(зажимает рот) …Поздно. Оно услышало.", 2.6)
	var up := create_tween().set_parallel()
	up.tween_property(_head, "position:y", 1.62, 0.9).set_trans(Tween.TRANS_SINE)
	up.tween_property(_head, "rotation:x", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	up.tween_property(_head, "rotation:z", 0.0, 0.7)
	await up.finished
	_player.set("is_in_cutscene", false)
	# Быстрый стук копыт сверху и вниз по лестнице
	for k in range(9):
		_hoof("wood", Vector3(-56.0, lerpf(3.6, 0.4, k / 8.0), lerpf(-224.6, -228.6, k / 8.0)), 2.0)
		await get_tree().create_timer(0.24, false).timeout
	_say("ИТАН", "К гаражу!", 1.6)
	# Существо выходит во двор и обходит гараж с другой стороны
	_creature = SkinwalkerModel.new()
	get_tree().current_scene.add_child(_creature)
	_creature.global_position = FRONT_DOOR + Vector3(0.6, -0.16, 0.0)
	_dim_outline(_creature)
	_creature_gait = "walk"
	_creature_speed = 1.1
	for target: Vector3 in [Vector3(-45.0, 0.0, -219.0), Vector3(-38.6, 0.0, -212.0), Vector3(-38.6, 0.0, -202.0), CREATURE_WAIT]:
		if _peeking or _done.has("peeked"):
			return
		var from := _creature.global_position
		_creature.rotation.y = atan2(target.x - from.x, target.z - from.z)
		_creature_walk = create_tween()
		_creature_walk.tween_property(_creature, "global_position", target, from.distance_to(target) / 2.4)
		# Не await finished: если игрок выглянет раньше, шаг обрывается (kill) и сигнала не будет
		while is_instance_valid(_creature_walk) and _creature_walk.is_valid() and _creature_walk.is_running():
			await get_tree().process_frame
	if _peeking or _done.has("peeked"):
		return
	_creature_gait = "idle"
	_creature_speed = 0.0
	_show_peek_spot()


func _show_peek_spot() -> void:
	if is_instance_valid(_peek_spot) or _done.has("peeked"):
		return
	_peek_spot = _spot(GARAGE_PEEK + Vector3(0.1, 1.2, 0.3), Vector3(1.2, 2.0, 1.4), "Выглянуть из-за угла", _on_peek)
	# Метка на углу: без неё угол в темноте не находили. Живёт вместе с точкой
	var mark := Label3D.new()
	mark.text = "▼"
	mark.font_size = 64
	mark.pixel_size = 0.007
	mark.modulate = Color(0.95, 0.85, 0.5, 0.75)
	mark.outline_size = 8
	mark.outline_modulate = Color(0, 0, 0, 0.6)
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	_peek_spot.add_child(mark)
	mark.position = Vector3(0.0, 0.75, 0.0)
	var bob := mark.create_tween().set_loops()
	bob.tween_property(mark, "position:y", 0.6, 0.6).set_trans(Tween.TRANS_SINE)
	bob.tween_property(mark, "position:y", 0.75, 0.6).set_trans(Tween.TRANS_SINE)


# Лунный контровой свет и слабая подсветка спереди: силуэт видно, но не в подробностях
func _peek_lights(model: Node3D) -> void:
	for l in [[Vector3(0.0, 2.6, 2.2), Color(0.55, 0.65, 0.95), 4.0, 5.0], [Vector3(-2.0, 1.6, -1.2), Color(0.45, 0.5, 0.62), 1.3, 4.0]]:
		var o := OmniLight3D.new()
		o.light_color = l[1]
		o.light_energy = l[2]
		o.omni_range = l[3]
		o.shadow_enabled = false
		model.add_child(o)
		o.position = l[0]


func _on_peek() -> void:
	if _done.has("peeked") or not _done.has("at_garage"):
		return
	_drop(_peek_spot)
	_peeking = true
	_player.set("is_in_cutscene", true)
	if _creature_walk and _creature_walk.is_valid():
		_creature_walk.kill()
	if not is_instance_valid(_creature):
		_creature = SkinwalkerModel.new()
		get_tree().current_scene.add_child(_creature)
		_dim_outline(_creature)
	if is_instance_valid(_creature):
		_creature_gait = "idle"
		_creature_speed = 0.0
		_creature.global_position = CREATURE_WAIT
		_creature.rotation.y = atan2(-1.0, 0.0)
		_peek_lights(_creature)
	var start := _player.global_position
	var peek := Vector3(-53.25, start.y, -203.55)
	var look := CREATURE_WAIT - peek
	var tw := create_tween().set_parallel()
	tw.tween_property(_player, "global_position", peek, 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_player, "rotation:y", atan2(-look.x, -look.z), 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_head, "rotation:x", 0.12, 0.7)
	await tw.finished
	_say("ИТАН", "Высокое… чёрное… неестественно худое. Когти…", 3.0)
	await get_tree().create_timer(2.6, false).timeout
	var back := create_tween().set_parallel()
	back.tween_property(_player, "global_position", Vector3(-53.6, start.y, -205.6), 0.4).set_trans(Tween.TRANS_QUAD)
	back.tween_property(_player, "rotation:y", 0.0, 0.5)
	back.tween_property(_head, "rotation:x", 0.0, 0.4)
	await back.finished
	_done["peeked"] = true
	_player.set("is_in_cutscene", false)
	# Постояло и ушло
	if is_instance_valid(_creature):
		_creature_gait = "walk"
		_creature_speed = 1.0
		var turn := create_tween()
		turn.tween_property(_creature, "rotation:y", _creature.rotation.y - PI, 0.7).set_trans(Tween.TRANS_SINE)
		var go := create_tween()
		go.tween_property(_creature, "global_position", CREATURE_WAIT + Vector3(14.0, 0.0, -1.0), 5.0)
		go.tween_callback(_creature.queue_free)
	await get_tree().create_timer(1.4, false).timeout
	_say("ИТАН", "Ушло… Вдоль стены. Тихо.", 2.6)


# За углом его уже ждут: кат-сцена Jan-ky, потом подвал
func _run_corner() -> void:
	_ending = true
	_player.set("is_in_cutscene", true)
	_player.velocity = Vector3.ZERO
	for s in _spots:
		_drop(s)
	await Cutscene.overlay(self, "res://scenes/cutscenes/Ch1Corner.tscn", {"from_gameplay": true})
	_black.color.a = 1.0
	_finish()
