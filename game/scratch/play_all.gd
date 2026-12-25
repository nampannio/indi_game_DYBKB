extends Node

# Прохождение всей игры одним заходом, как игрок: бот сам ищет дорогу по физике карты, идёт с W,
# наводит прицел, жмёт [E] и прячется. Кат-сцены не пропускает. Если что-то не вышло честно,
# пишет «ПРОБЛЕМА» и помогает себе, чтобы прогон дошёл до конца.
#   без окна и быстро:  --headless --fixed-fps 60 --path game res://scratch/play_all.tscn
#   со снимками:        --path game --resolution 1280x720 res://scratch/play_all.tscn -- out=<папка>
#   кусок игры:         -- from=ch2 to=ch3   (new, flat, street, ch1, ch2, ch3, ch3b, ch4, ch5, finale)
const MAIN := "res://scenes/Main.tscn"
const MENU := "res://scenes/Menu.tscn"
const FLOW := preload("res://scripts/cutscenes/PrologueFlow.gd")

var out := ""
var from := "new"
var to_part := ""
var clock := 0.0
var problems: PackedStringArray = []
var _shot_t := 0.0
var _shot_i := 0
var _last_task := ""
var _last_sub := ""
var _scene_at := 0.0
var _scene_name := ""
var _catches := 0


# ── Журнал ──
func note(s: String) -> void:
	print("[%6.1f] %s" % [clock, s])


func problem(s: String) -> void:
	problems.append("[%.1f] %s" % [clock, s])
	note("ПРОБЛЕМА: " + s)
	snap("problem_%02d" % problems.size())


func snap(file: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(640, 360)
	img.save_jpg(out.path_join(file + ".jpg"), 0.85)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func scene() -> Node:
	return get_tree().current_scene


func node(n: String) -> Node:
	return scene().get_node_or_null(n) if scene() else null


func pl() -> CharacterBody3D:
	return GameManager.player_ref if is_instance_valid(GameManager.player_ref) else null


func free_now() -> bool:
	return pl() != null and pl().is_inside_tree() and pl().get("is_in_cutscene") != true


func until(cond: Callable, label: String, timeout := 60.0) -> bool:
	var t0 := clock
	while clock - t0 < timeout:
		if cond.call():
			return true
		await get_tree().process_frame
	if label != "":
		problem("не дождался за %d с: %s" % [int(timeout), label])
	return false


# ── Наблюдатель: нажимает подсказки кат-сцен, следит за задачами и репликами ──
func _process(delta: float) -> void:
	clock += delta
	if DisplayServer.get_name() == "headless":
		RenderingServer.frame_post_draw.emit()   # без окна кадры не рисуются, а смена сцены их ждёт
	for n in get_tree().root.get_children() + ([scene()] if scene() else []):
		if n is Cutscene and n._prompt_waiting and n._prompt_t > 1.2:
			note("кат-сцена просит: " + n._prompt_label.text)
			var ev := InputEventAction.new()
			ev.action = n._prompt_action
			ev.pressed = true
			Input.parse_input_event(ev)
			var up := ev.duplicate() as InputEventAction
			up.pressed = false
			Input.parse_input_event(up)
	var now := scene().scene_file_path.get_file() if scene() else ""
	if now != _scene_name:
		if _scene_name != "":
			note("── %s длилась %.0f с" % [_scene_name, clock - _scene_at])
		_scene_name = now
		_scene_at = clock
	for t in get_tree().root.find_children("*", "MissionTracker", true, false):
		if t.visible and not t.is_queued_for_deletion() and t._index < t._steps.size() and t.current_text() != "" and t.current_text() != _last_task:
			_last_task = t.current_text()
			note("ЗАДАЧА: " + _last_task)
	if int(clock / 6.0) != int((clock - delta) / 6.0) and node("HouseChapter3") and node("HouseChapter3").escape and pl():
		var e = node("HouseChapter3").escape
		print("      · %.0f [%d] бегство, шаг %d: игрок %s, существо %s" % [clock, e.catches, e.step, _v(pl().global_position), _v(e.enemy.global_position) if e.enemy.visible else "не видно"])
	elif int(clock / 6.0) != int((clock - delta) / 6.0) and node("HouseChapter3") and node("HouseChapter3").creature and pl():
		var c = node("HouseChapter3").creature
		print("      · %.0f [%d] игрок %s%s, существо %s %s ИИ=%s, обход %d, видит=%s" % [clock, c.catches, _v(pl().global_position), " спрятан" if pl().get("is_hiding") else "", _v(c.enemy.global_position), c.mode, c.enemy.get("state"), c.route_i, c.enemy.call("_can_see_player")])
	_shot_t += delta
	if _shot_t > 10.0:
		_shot_t = 0.0
		snap("t%03d_%04d" % [_shot_i, int(clock)])
		_shot_i += 1


# ── Поиск дороги: A* по лучам и капсуле, двери считаются проходимыми ──
func _is_door(n: Object) -> bool:
	var x := n as Node
	while x:
		if x.has_method("get_door_info") or x.is_in_group("doors"):
			var c = x.call("_door_controller") if x.has_method("_door_controller") else x
			return _doors_soft or c.get("is_open") != true
		x = x.get_parent()
	return false


var _why := ""
# Открытая створка твёрдая: её обходят. Если иначе никак (узкий проём), протискивается вдоль неё
var _doors_soft := false
var _solid_shape: CapsuleShape3D
func _clear(space: PhysicsDirectSpaceState3D, at: Vector3, skip: Array[RID]) -> bool:
	if _solid_shape == null:
		_solid_shape = CapsuleShape3D.new()
		_solid_shape.radius = 0.262
		_solid_shape.height = 1.2
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _solid_shape
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0))
	q.collision_mask = 1
	for i in 5:
		q.exclude = skip
		var hits := space.intersect_shape(q, 4)
		if hits.is_empty():
			return true
		for h in hits:
			if _is_door(h.collider):
				skip.append(h.rid)
			else:
				return false
	return true


func _floor(space: PhysicsDirectSpaceState3D, at: Vector3, skip: Array[RID]) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.45, 0), at + Vector3(0, -0.75, 0), 1, skip)
	for i in 4:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return -999.0
		if _is_door(hit.collider):
			skip.append(hit.rid)
			q.exclude = skip
			continue
		return hit.position.y
	return -999.0


func find_path(to: Vector3, reach: float, check_y := true) -> Array:
	var p := pl()
	var space := p.get_world_3d().direct_space_state
	var skip: Array[RID] = [p.get_rid()]
	for g in ["enemy", "enemies"]:
		for e in get_tree().get_nodes_in_group(g):
			if e is CollisionObject3D:
				skip.append(e.get_rid())
	if is_instance_valid(GameManager.enemy_ref) and GameManager.enemy_ref is CollisionObject3D:
		skip.append(GameManager.enemy_ref.get_rid())
	var start := p.global_position
	var cell := 0.25 if Vector2(start.x - to.x, start.z - to.z).length() < 40.0 else 0.5
	var key := func(v: Vector3) -> Vector3i:
		return Vector3i(roundi(v.x / cell), roundi(v.y / 0.6), roundi(v.z / cell))
	var open: Array = [[0.0, start]]
	var came := {}
	var cost := {key.call(start): 0.0}
	var at := {key.call(start): start}
	var best: Vector3 = start
	var best_d := INF
	var steps := 0
	while not open.is_empty() and steps < 60000:
		# двоичная куча
		var top: Array = open[0]
		var last: Array = open.pop_back()
		if not open.is_empty():
			var i := 0
			while true:
				var c := i * 2 + 1
				if c >= open.size():
					break
				if c + 1 < open.size() and open[c + 1][0] < open[c][0]:
					c += 1
				if open[c][0] >= last[0]:
					break
				open[i] = open[c]
				i = c
			open[i] = last
		steps += 1
		if steps % 1500 == 0:
			await get_tree().physics_frame
			if not is_instance_valid(p):
				return []
		var v: Vector3 = top[1]
		var k: Vector3i = key.call(v)
		var d := Vector2(v.x - to.x, v.z - to.z).length() + (absf(v.y - to.y) * 2.0 if check_y and absf(v.y - to.y) > 1.6 else 0.0)
		if d < best_d:
			best_d = d
			best = v
		if d <= reach:
			break
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				if dx == 0 and dz == 0:
					continue
				var n := Vector3(v.x + dx * cell, v.y, v.z + dz * cell)
				var y := _floor(space, n, skip)
				if y < -900.0 or y - v.y > 0.27:
					continue
				n.y = y
				var nk: Vector3i = key.call(n)
				var nc: float = cost[k] + cell * (1.414 if dx != 0 and dz != 0 else 1.0)
				if cost.has(nk) and cost[nk] <= nc + 0.001:
					continue
				if not _clear(space, n, skip):
					continue
				cost[nk] = nc
				came[nk] = k
				at[nk] = n
				var f: float = nc + 1.15 * (Vector2(n.x - to.x, n.z - to.z).length() + (absf(n.y - to.y) if check_y else 0.0))
				open.append([f, n])
				var j := open.size() - 1
				while j > 0:
					var par := (j - 1) >> 1
					if open[par][0] <= open[j][0]:
						break
					var tmp: Array = open[par]
					open[par] = open[j]
					open[j] = tmp
					j = par
	_why = "осмотрел %d мест, ближе всего %s" % [steps, _v(best)]
	if best_d > maxf(reach, 0.5) + 0.6:
		return []
	var path: Array = []
	var bk: Vector3i = key.call(best)
	while came.has(bk):
		path.push_front(at[bk])
		bk = came[bk]
	return path


# ── Ходьба ──
func face(target: Vector3) -> void:
	var view := get_viewport().get_camera_3d()
	var eye: Vector3 = view.global_position if view else pl().global_position + Vector3(0, 1.6, 0)
	var to := target - eye
	if Vector2(to.x, to.z).length() < 0.02:
		return
	pl().rotation.y = atan2(-to.x, -to.z)
	(pl().get("head") as Node3D).rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.4, 1.4)


func stop_keys() -> void:
	for a in ["move_forward", "sprint"]:
		Input.action_release(a)


# stop: досрочно выйти (например, существо спускается)
func walk(to: Vector3, label: String, reach := 0.45, stop := Callable(), run := false, quiet := false) -> bool:
	var t0 := clock
	for attempt in 4:
		if pl() == null:
			return false
		var path: Array = await find_path(to, reach)
		if path.is_empty():
			_doors_soft = true
			path = await find_path(to, reach)
			_doors_soft = false
		if path.is_empty():
			var near := Vector2(pl().global_position.x - to.x, pl().global_position.z - to.z).length()
			if near <= reach + 0.6:
				return true
			if not quiet:
				problem("нет дороги: %s (стою %s, цель %s; %s)" % [label, _v(pl().global_position), _v(to), _why])
			return false
		var i := 0
		var stuck_at := pl().global_position
		var stuck_t := 0.0
		var jammed := false
		while i < path.size():
			if pl() == null or (stop.is_valid() and stop.call()):
				stop_keys()
				return false
			if not free_now() or GameManager.is_backpack_open:
				stop_keys()
				await get_tree().physics_frame
				stuck_t = 0.0
				if pl() and pl().global_position.distance_to(stuck_at) > 4.0:
					jammed = true     # перенесли (поймали): искать дорогу заново
					break
				continue
			var p := pl().global_position
			var w: Vector3 = path[i]
			if Vector2(w.x - p.x, w.z - p.z).length() < 0.3:
				i += 1
				continue
			face(Vector3(w.x, pl().get("head").global_position.y - 0.1, w.z))
			Input.action_press("move_forward")
			if run:
				Input.action_press("sprint")
			await get_tree().physics_frame
			if pl() == null:
				return false
			stuck_t += get_physics_process_delta_time()
			if stuck_t > 0.9:
				if pl().global_position.distance_to(stuck_at) < 0.2:
					stop_keys()
					var got: Node = pl().call("_get_interactable")
					if got and _is_door(got):
						await press()
						await wait(0.9)
					else:
						jammed = true
						break
				elif pl().global_position.distance_to(stuck_at) > 12.0:
					jammed = true
					break
				stuck_at = pl().global_position
				stuck_t = 0.0
		stop_keys()
		if not jammed:
			await wait(0.1)
			return true
		if clock - t0 > 150.0:
			break
		if attempt > 0:
			note("  упёрся в %s по пути к «%s»" % [_v(pl().global_position), label])
			# шаг назад и снова
			Input.action_press("move_back")
			await wait(0.35)
			Input.action_release("move_back")
	problem("не дошёл: %s (стою %s)" % [label, _v(pl().global_position) if pl() else "?"])
	return false


func _v(v: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]


func press(hold := 0.0) -> void:
	Input.action_press("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
	if hold > 0.0:
		await wait(hold)
	Input.action_release("interact")
	await get_tree().physics_frame


# Подойти и навести прицел на точку действия. Ищет место, откуда луч игрока берёт именно её
func aim_at(spot: Node3D, label: String, stop := Callable()) -> bool:
	if not is_instance_valid(spot):
		return false
	var c := spot.global_position
	var size := Vector3(0.3, 0.3, 0.3)
	for s in spot.find_children("*", "CollisionShape3D", true, false):
		if s.shape is BoxShape3D:
			size = s.shape.size
			break
	var points: Array[Vector3] = [c, c + Vector3(0, size.y * 0.4, 0), c - Vector3(0, size.y * 0.3, 0)]
	for sx in [-0.35, 0.35]:
		points.append(c + spot.global_basis * Vector3(size.x * sx, size.y * 0.2, 0))
		points.append(c + spot.global_basis * Vector3(0, size.y * 0.2, size.z * sx))
	for stand in stands(spot, c):
		if not await walk(stand, label, 0.25, stop, false, true):
			if stop.is_valid() and stop.call():
				return false
			continue
		for pt in points:
			if not is_instance_valid(spot) or pl() == null:
				return false
			face(pt)
			for i in 3:
				await get_tree().physics_frame
			if pl() and pl().call("_get_interactable") == spot:
				return true
	# Вокруг не подойти (узкая кухня): просто встать ближе
	for reach in [1.7, 1.2, 0.8, 2.2]:
		if not await walk(Vector3(c.x, pl().global_position.y, c.z), label, reach, stop, false, true):
			if stop.is_valid() and stop.call():
				return false
			continue
		for pt in points:
			if not is_instance_valid(spot) or pl() == null:
				return false
			face(pt)
			for i in 3:
				await get_tree().physics_frame
			if pl() and pl().call("_get_interactable") == spot:
				return true
	return false


# Места вокруг точки, где можно стоять и откуда её видно, ближние к игроку первыми
func stands(spot: Node3D, c: Vector3) -> Array:
	var space := pl().get_world_3d().direct_space_state
	var res: Array = []
	for rad in [0.7, 1.1, 1.5, 1.9]:
		for k in 16:
			var a := TAU * k / 16.0
			var at := c + Vector3(cos(a) * rad, 0.0, sin(a) * rad)
			var skip: Array[RID] = [pl().get_rid()]
			var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, c.y + 0.25, at.z), Vector3(at.x, c.y - 2.9, at.z), 1, skip)
			var fl := space.intersect_ray(ray)
			if fl.is_empty() or not _clear(space, fl.position, skip):
				continue
			var eye: Vector3 = fl.position + Vector3(0, 1.6, 0)
			var see := PhysicsRayQueryParameters3D.create(eye, c, pl().interact_ray.collision_mask, [pl().get_rid()])
			see.collide_with_areas = true
			var hit := space.intersect_ray(see)
			if not hit.is_empty() and hit.collider != spot and not spot.is_ancestor_of(hit.collider) and (hit.position as Vector3).distance_to(c) > 0.45:
				continue
			if eye.distance_to(c) > 2.9:
				continue
			res.append(fl.position)
	var me := pl().global_position
	res.sort_custom(func(x, y): return me.distance_to(x) + absf(x.distance_to(c) - 1.4) < me.distance_to(y) + absf(y.distance_to(c) - 1.4))
	return res.slice(0, 1) + res.slice(1, res.size()).filter(func(x): return not res.is_empty() and x.distance_to(res[0]) > 0.5).slice(0, 8)


# Выполнить действие у точки и дождаться результата
func act(get_spot: Callable, done: Callable, label: String, stop := Callable(), tries := 4) -> bool:
	var t0 := clock
	for i in tries:
		if done.call():
			return true
		var spot = get_spot.call()
		if not is_instance_valid(spot):
			await wait(0.4)
			continue
		if not await aim_at(spot, label, stop):
			if stop.is_valid() and stop.call():
				return false
			if done.call():
				return true
			if stop.is_valid():
				var seen_at := _v(pl().global_position) if pl() else "?"
				note("  не навёлся: %s (стою %s)" % [label, seen_at])
				await wait(0.5)
				continue
			problem("прицел не берёт: %s (стою %s, вижу %s)" % [label, _v(pl().global_position) if pl() else "?", pl().call("_get_interactable") if pl() else "?"])
			spot.call("interact", pl())
			await wait(0.3)
			continue
		var hold: bool = pl().call("_needs_hold", spot)
		await press(1.15 if hold else 0.0)
		var w0 := clock
		while clock - w0 < 2.5 and not done.call():
			await get_tree().process_frame
		if done.call():
			note("сделал: %s (%.0f с)" % [label, clock - t0])
			return true
	if not done.call():
		problem("не получилось: " + label)
	return done.call()


func spot_of(chapter: Node, key: String) -> Callable:
	return func(): return chapter.spots.get(key) if is_instance_valid(chapter) else null


# Читает окно с запиской и закрывает его клавишей E
func read_paper(ch: Node) -> void:
	await wait(1.5)
	for i in 4:
		if not is_instance_valid(ch) or ch.modal_open != true:
			return
		key(KEY_E)
		await wait(0.4)


func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code as Key
		e.keycode = code as Key
		e.pressed = down
		Input.parse_input_event(e)


# ══ Прогон ══
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("from="):
			from = a.substr(5)
		elif a.begins_with("to="):
			to_part = a.substr(3)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start.call_deferred()


func _start() -> void:
	reparent(get_tree().root)
	var sd := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed="):
			sd = int(a.substr(5))
	seed(sd)
	GameManager.reset_state()
	var order := ["new", "flat", "street", "ch1", "ch2", "ch3", "ch3b", "ch4", "ch5", "finale"]
	var first := order.find(from)
	if from in ["ch3", "ch3b"]:
		pass   # главу 3 и бегство открывают play_ch3 и play_escape через сохранение
	elif from == "ch5":
		preload("res://scripts/SaveGame.gd").open("ch5")
	elif first > 0:
		GameManager.active_map_path = "res://scenes/" + ["", "Квартира", "Улица", "Шоссе", "Шоссе", "Шоссе", "Шоссе", "Лесная_тропа", "Лесная_тропа", "Заправка"][first] + ".json"
		GameManager.wake_in_basement = from in ["ch2", "ch3"]
		get_tree().change_scene_to_file(MAIN)
	else:
		FLOW.start_new_game(get_tree())
	for i in range(maxi(first, 1), order.size()):
		note("══ %s ══" % order[i])
		match order[i]:
			"flat": await play_flat()
			"street": await play_street()
			"ch1": await play_ch1()
			"ch2": await play_ch2()
			"ch3": await play_ch3(from == "ch3")
			"ch3b": await play_escape(from == "ch3b")
			"ch4": await play_ch4()
			"ch5": await play_ch5()
			"finale": await play_finale()
		if order[i] == to_part:
			break
	print("")
	print("ИТОГ: время %.0f мин %02d с, поимок %d, проблем %d" % [floorf(clock / 60.0), int(clock) % 60, _catches, problems.size()])
	for p in problems:
		print("  " + p)
	get_tree().quit(problems.size())


func play_flat() -> void:
	if not await until(func(): return node("PrologueApartment") != null and free_now(), "квартира", 240.0):
		return
	var ch := node("PrologueApartment")
	await wait(1.5)
	for i in 3:
		await act(spot_of(ch, "pizza"), func(): return ch.pizza_slices > i, "пицца %d" % (i + 1))
		await wait(7.3)
		await until(func(): return Time.get_ticks_msec() / 1000.0 > ch._pizza_ready_at, "прожевать", 600.0)
	await act(spot_of(ch, "turka"), func(): return ch.coffee_started, "кофе")
	await until(func(): return ch.coffee_spilled, "кофе убежал", 20.0)
	await act(spot_of(ch, "stove"), func(): return ch.wipes >= 4, "плита", Callable(), 8)
	for c in ["shirt", "jeans", "hoodie", "socks"]:
		await act(spot_of(ch, c), func(): return not ch.spots.has(c), c)
	await act(spot_of(ch, "washer"), func(): return ch.washer_running, "стиралка")
	await act(spot_of(ch, "sofa"), func(): return ch.on_sofa, "диван")
	if not await until(func(): return Phone.is_ringing(), "звонок", 90.0):
		return
	await wait(1.5)
	Phone._answer_btn.pressed.emit()


func play_street() -> void:
	if not await until(func(): return node("StreetCar") != null and free_now(), "улица", 200.0):
		return
	var st := node("StreetCar")
	await wait(6.5)
	var list: Array = []
	var car: Node = null
	for n in scene().get_children():
		if n.has_method("get_interaction_hint"):
			if "объявление" in n.get_interaction_hint():
				list.append(n)
			elif "машину" in n.get_interaction_hint():
				car = n
	note("объявлений на улице: %d" % list.size())
	list.sort_custom(func(a, b): return a.global_position.distance_to(pl().global_position) < b.global_position.distance_to(pl().global_position))
	for i in mini(2, list.size()):
		await act(func(): return list[i], func(): return st._seen > i, "объявление %d" % (i + 1))
		await wait(2.5)
	await act(func(): return car, func(): return not is_instance_valid(st) or st._leaving, "машина")


func ch1_spot(ch: Node, words: String) -> Callable:
	return func():
		for s in ch.get_children():
			if s.has_method("get_interaction_hint") and not s.is_queued_for_deletion() and words in s.get_interaction_hint():
				return s
		return null


func play_ch1() -> void:
	if not await until(func(): return node("HighwayChapter") != null and free_now(), "глава 1", 600.0):
		return
	var ch := node("HighwayChapter")
	var d: Dictionary = ch._done
	await wait(1.0)
	await walk(Vector3(-48.0, 0.2, -225.0), "крыльцо", 1.0)
	await until(func(): return d.has("porch"), "задача «дойди до дома»", 5.0)
	await act(ch1_spot(ch, "Позвать"), func(): return d.has("called"), "позвать у двери")
	await wait(2.0)
	await walk(Vector3(-65.5, 3.5, -222.0), "комната отца", 0.6)
	await act(ch1_spot(ch, "кровать"), func(): return d.has("father"), "кровать отца")
	for w in ["фотографию", "дневник", "календарь", "диктофон"]:
		var s = ch1_spot(ch, w).call()
		await act(func(): return s, func(): return not is_instance_valid(s) or s.is_queued_for_deletion() or ch._sub.text != "", w)
		await wait(4.0)
	await walk(Vector3(-64.8, 3.5, -228.5), "комната Сэма", 0.5)
	await until(func(): return d.has("sam"), "вход в комнату Сэма", 8.0)
	await until(func(): return is_instance_valid(ch._names_spot), "", 5.0)
	await act(func(): return ch._names_spot, func(): return d.has("names"), "угол с именами", Callable(), 6)
	await until(func(): return not free_now(), "сцена копыт", 25.0)
	await until(free_now, "конец сцены копыт", 40.0)
	await hide_in(ch.SAM_WARDROBE, "шкаф Сэма")
	# Пока существо слушает, держит дыхание
	await until(func(): return ch._hide_watch, "дверь открылась", 30.0)
	Input.action_press("hold_breath")
	await until(func(): return not ch._hide_watch, "существо отошло", 30.0)
	Input.action_release("hold_breath")
	if not await until(func(): return d.has("creature_gone"), "существо ушло", 60.0):
		_catches += 1
	await leave_hiding()
	await wait(0.5)
	await walk(Vector3(-49.0, 0.2, -224.5), "наружу", 0.8)
	await until(func(): return d.has("tripped"), "споткнулся", 15.0)
	await until(free_now, "встал", 15.0)
	await walk(ch.GARAGE_PEEK, "за гараж", 0.9)
	await until(func(): return d.has("at_garage"), "задача «спрячься за гаражом»", 10.0)
	await act(func(): return ch._peek_spot, func(): return d.has("peeked") or not free_now(), "выглянуть")
	await until(func(): return d.has("peeked") and free_now(), "выглянул", 30.0)
	if not ch._ending:
		for z in [-209.0, -211.0, -213.0, -214.5]:
			if is_instance_valid(ch) and not ch._ending:
				await walk(Vector3(-54.0, 0.2, z), "вдоль стены", 0.5, func(): return not is_instance_valid(ch) or ch._ending)
	await until(func(): return not is_instance_valid(ch) or ch._ending, "конец главы 1", 20.0)


func hide_in(at: Vector3, label: String) -> bool:
	if pl().get("is_hiding") == true:
		return true
	var best: Node3D = null
	var best_d := 2.0
	for s in scene().find_children("*", "Node3D", true, false):
		if pl().call("_find_hiding_spot_in_hierarchy", s) == s:
			var dd := (s as Node3D).global_position.distance_to(at)
			if dd < best_d:
				best_d = dd
				best = s
	if best == null:
		problem("нет укрытия: " + label)
		return false
	var t0 := clock
	for reach in [1.6, 1.1, 1.3]:
		await walk(best.global_position, label, reach, Callable(), true)
		for h in [1.0, 0.6, 1.5]:
			if pl().get("is_hiding") == true:
				break
			face(best.global_position + Vector3(0, h, 0))
			for i in 3:
				await get_tree().physics_frame
			var got: Node = pl().call("_get_interactable")
			var found = pl().call("_find_hiding_spot_in_hierarchy", got) if got else null
			if found is Node3D and found.global_position.distance_to(best.global_position) < 0.6:
				await press()
				await wait(0.5)
		if pl().get("is_hiding") == true:
			note("спрятался: %s за %.1f с" % [label, clock - t0])
			return true
	problem("не смог залезть: " + label)
	pl().call("enter_hiding", best)
	return false


func leave_hiding() -> void:
	for i in 3:
		if pl().get("is_hiding") != true:
			return
		await press()
		await wait(0.8)
	if pl().get("is_hiding") == true:
		problem("E не выводит из укрытия")
		pl().call("exit_hiding")


# ── Подвал ──
func danger(ch: Node) -> Callable:
	return func(): return is_instance_valid(ch) and ch.creature and ch.creature.phase in [6, 7, 8] and not ch._busy


func basement_safe(ch: Node) -> void:
	if not danger(ch).call():
		return
	note("существо спускается — прячусь")
	await hide_in(ch.creature.WARDROBE, "шкаф в подвале")
	await until(func(): return ch.creature.phase == 0 or pl().get("is_hiding") != true, "существо ушло наверх", 90.0)
	if ch.creature.phase != 0:
		var e = ch.creature.enemy
		note("выгнали из шкафа: фаза %d, ИИ %s, до существа %.1f м, поимок %d" % [ch.creature.phase, e.get("state"), e.global_position.distance_to(pl().global_position), ch.creature.catches])
	while ch.modal_open:
		await read_paper(ch)
	await leave_hiding()


func b_act(ch: Node, key_name: String, done: Callable, label: String) -> void:
	for i in 4:
		if done.call():
			return
		await basement_safe(ch)
		await act(spot_of(ch, key_name), done, label, danger(ch), 3)
		if ch.modal_open and not done.call():
			return


func play_ch2() -> void:
	if not await until(func(): return node("BasementChapter") != null and node("BasementChapter").creature != null and free_now(), "подвал", 240.0):
		return
	var ch := node("BasementChapter")
	var t0 := clock
	await wait(1.0)
	await until(free_now, "", 40.0)
	await hide_in(ch.creature.WARDROBE, "шкаф в подвале")
	await until(func(): return ch.creature.opening_done or ch.creature.catches > 0, "первый визит", 80.0)
	while ch.modal_open:
		await read_paper(ch)
	await leave_hiding()
	if ch.creature.catches > 0:
		note("поймало в начале подвала")
		await wait(3.0)
		await hide_in(ch.creature.WARDROBE, "шкаф в подвале (повтор)")
		await until(func(): return ch.creature.opening_done, "первый визит, повтор", 80.0)
		await leave_hiding()
	await b_act(ch, "toolbox", func(): return ch.has_fuse, "предохранитель")
	await b_act(ch, "fusebox", func(): return ch.lit or ch.modal_open, "щиток")
	await wait(1.0)
	if not ch.lit:
		ch._pull_switch(ch.RIGHT_SWITCH)
	for i in range(1, 6):
		var k := "note%d" % i
		await b_act(ch, k, func(): return ch.modal_open, "записка %d" % (i + 1))
		await read_paper(ch)
	await b_act(ch, "post", func(): return ch.post_seen, "столб")
	await read_paper(ch)
	await b_act(ch, "chest", func(): return ch.modal_open, "сундук")
	for digit in "1815":
		ch._press_digit(digit)
		await wait(0.25)
	await read_paper(ch)
	await b_act(ch, "soldier", func(): return not ch.spots.has("soldier"), "солдатик")
	await until(free_now, "воспоминание", 25.0)
	await b_act(ch, "candle", func(): return ch.has_candle, "свеча")
	await b_act(ch, "cutters", func(): return ch.has_cutters, "болторезы")
	for i in 6:
		await basement_safe(ch)
		await walk(Vector3(-68.6, -4.15, -228.0), "где дует", 0.35, danger(ch))
		if await until(func(): return ch.draft_found, "", 2.0):
			break
	if not ch.draft_found:
		problem("сквозняк не найден у стеллажа (стою %s, свеча %s, пламя %s)" % [_v(pl().global_position), ch.has_candle, is_instance_valid(ch._candle_flame)])
	for i in ch._jar_nodes.size():
		var k := "jar%d" % i
		await b_act(ch, k, func(): return not ch.spots.has(k), "банка %d" % (i + 1))
		await wait(0.75)
	await b_act(ch, "shelf", func(): return ch.shelf_moved or ch._busy, "стеллаж")
	await until(func(): return ch.shelf_moved, "стеллаж отъехал", 10.0)
	for i in 14:
		if ch.chain_cut:
			break
		var hits: int = ch.chain_hits
		await b_act(ch, "hatch", func(): return ch.chain_hits > hits or ch.chain_cut, "цепь %d" % (hits + 1))
		await wait(1.0)
	_catches += ch.creature.catches
	note("подвал: поимок %d, визитов %d, %.0f с" % [ch.creature.catches, ch.creature.visits, clock - t0])
	await b_act(ch, "hatch", func(): return ch.escaped, "люк")


# ── Дом ночью ──
# Осторожный игрок: крадётся, а если существо рядом и между ними нет стены, лезет в ближайшее укрытие
var _hides: Array = []
var _window_t := -100.0


func house_threat(ch: Node) -> bool:
	if not is_instance_valid(ch) or ch.creature == null or pl() == null or pl().get("is_hiding") == true:
		return false
	var e: Node3D = ch.creature.enemy
	if not is_instance_valid(e) or not e.visible or not ch.inside:
		return false
	var d := e.global_position.distance_to(pl().global_position)
	if d > 11.0:
		return false
	return d < 3.5 or bool(e.call("_ray_visible", pl().global_position + Vector3.UP * 0.9, pl()))


func log_house(ch: Node) -> void:
	var e = ch.creature.enemy
	GameManager.noise_made.connect(func(p, r): if is_instance_valid(e) and e.global_position.distance_to(p) < r: print("        %.1f слышит шум %s r=%.1f с %.1f м" % [clock, _v(p), r, e.global_position.distance_to(p)]))
	GameManager.door_state_changed.connect(func(d, o): if is_instance_valid(e) and e.global_position.distance_to(d.global_position) > 2.6: print("        %.1f дверь %s открыта=%s, до существа %.1f" % [clock, _v(d.global_position), o, e.global_position.distance_to(d.global_position)]))


func house_stop(ch: Node) -> Callable:
	var c: int = ch.creature.catches if ch.creature else 0
	return func(): return is_instance_valid(ch) and ch.creature and (ch.creature.catches > c or house_threat(ch))


func house_hide(ch: Node) -> void:
	if _hides.is_empty():
		for s in scene().find_children("*", "Node3D", true, false):
			if s.has_meta("hiding_type") and s.global_position.x > -71.5 and s.global_position.x < -53.0 and s.global_position.z > -231.5 and s.global_position.z < -218.5 and s.global_position.y > -1.0:
				_hides.append(s)
		note("укрытия в доме: %s" % [_hides.map(func(x): return _v(x.global_position))])
	var me := pl().global_position
	var best: Node3D = null
	var best_d := 9.0
	for s in _hides:
		if is_instance_valid(s):
			var d: float = s.global_position.distance_to(me) + absf(s.global_position.y - me.y) * 3.0
			if d < best_d:
				best_d = d
				best = s
	Input.action_release("crouch")
	if best == null:
		# Прятаться негде: замереть и ждать, пока уйдёт
		await until(func(): return not house_threat(ch), "", 8.0)
		return
	var c: int = ch.creature.catches
	for i in 3:
		await walk(best.global_position, "укрытие", 1.3, func(): return ch.creature.catches > c, true, true)
		if ch.creature.catches > c:
			return
		face(best.global_position + Vector3(0, 0.8, 0))
		for k in 3:
			await get_tree().physics_frame
		var got: Node = pl().call("_get_interactable")
		if got and pl().call("_find_hiding_spot_in_hierarchy", got) != null:
			await press()
			await wait(0.4)
		if pl().get("is_hiding") == true:
			break
	if pl().get("is_hiding") != true:
		return
	var calm := [0.0]
	await until(func():
		var e: Node3D = ch.creature.enemy
		# Встало у шкафа и слушает: задержать дыхание
		if int(e.get("state")) == 9:
			Input.action_press("hold_breath")
		else:
			Input.action_release("hold_breath")
		var far: bool = e.global_position.distance_to(pl().global_position) > 7.5 or absf(e.global_position.y - pl().global_position.y) > 2.0
		# Внизу ждёт, пока копыта уйдут в комнату Сэма: только тогда лестница и коридор свободны
		if pl().global_position.y < 2.0:
			var p: Vector3 = e.global_position
			return pl().get("is_hiding") != true or (ch.creature.mode == "patrol" and p.y > 3.0 and int(ch.creature.route_i) == 5 and p.x < -58.8)
		calm[0] = calm[0] + get_process_delta_time() if far and ch.creature.mode == "patrol" else 0.0
		return calm[0] > 1.0 or pl().get("is_hiding") != true, "", 90.0)
	_window_t = clock
	Input.action_release("hold_breath")
	await leave_hiding()


func h_act(ch: Node, key_name: String, done: Callable, label: String) -> void:
	for i in 60:
		if not is_instance_valid(ch) or done.call():
			return
		await until(free_now, "", 6.0)
		if ch._busy:
			await wait(0.5)
			continue
		# Край кровати рядом с местом «спрятаться под кровать»: залез по ошибке — вылезает
		if pl().get("is_hiding") == true:
			note("  залез в укрытие вместо дела: " + label)
			await leave_hiding()
		if house_threat(ch):
			await house_hide(ch)
		var c: int = ch.creature.catches
		if ch.inside:
			Input.action_press("crouch")
		await act(spot_of(ch, key_name), done, label, house_stop(ch), 2)
		Input.action_release("crouch")
		await wait(0.3)
		if is_instance_valid(ch) and ch.creature.catches > c:
			note("поймало по пути: %s (поимка %d), вернуло в %s" % [label, ch.creature.catches, _v(ch.creature.checkpoint)])
			await wait(1.5)
	if is_instance_valid(ch) and not done.call():
		problem("дом: не вышло за 60 попыток: " + label)


func house_walk(ch: Node, to: Vector3, reach: float, done: Callable, label: String) -> void:
	for i in 25:
		if done.call():
			return
		await until(free_now, "", 6.0)
		if house_threat(ch):
			await house_hide(ch)
		var c: int = ch.creature.catches
		# Окно короткое: идёт обычным шагом, иначе крадётся
		if clock - _window_t > 3.0:
			Input.action_press("crouch")
		await walk(to, label, reach, house_stop(ch), false, true)
		Input.action_release("crouch")
		if ch.creature.catches > c:
			note("поймало по пути: %s (поимка %d)" % [label, ch.creature.catches])
			await wait(1.5)
		await wait(0.3)
	problem("дом: не дошёл: " + label)


# К отцу в комнату: переждать за стеной в гостиной, пока существо спустится и уйдёт на кухню
func sneak_up(ch: Node) -> void:
	var corner := Vector3(-60.2, 0.2, -224.2)
	var cr = ch.creature
	for i in 10:
		await until(free_now, "", 6.0)
		if ch.in_father_room:
			return
		var c: int = cr.catches
		# Пока копыта наверху, перейти из кухни в гостиную
		await until(func(): return cr.mode == "patrol" and cr.enemy.global_position.y > 2.5 or cr.catches > c, "", 60.0)
		await until(free_now, "", 6.0)
		c = cr.catches
		await walk(corner, "гостиная", 0.4, house_stop(ch), false, true)
		Input.action_press("crouch")
		await until(func():
			var p: Vector3 = cr.enemy.global_position
			return cr.catches > c or (cr.mode == "patrol" and p.y < 1.0 and p.x < -59.4 and p.z < -227.0), "", 80.0)
		Input.action_release("crouch")
		if cr.catches == c:
			await walk(Vector3(-62.5, 3.5, -221.6), "комната отца", 0.5, func(): return cr.catches > c or ch.in_father_room, false, true)
		if ch.in_father_room:
			note("дошёл до комнаты отца с попытки %d, поимок %d" % [i + 1, cr.catches])
			return
	problem("дом: не дошёл до комнаты отца")


func play_ch3(jump := false) -> void:
	if jump:
		preload("res://scripts/SaveGame.gd").open("ch3")
		await wait(1.0)
	if not await until(func(): return node("HouseChapter3") != null and node("HouseChapter3").creature != null and free_now(), "глава 3", 120.0):
		return
	var ch := node("HouseChapter3")
	var t0 := clock
	await wait(1.0)
	await h_act(ch, "crowbar", func(): return ch.has_crowbar, "монтировка")
	for i in 3:
		await h_act(ch, "board%d" % i, func(): return not ch.spots.has("board%d" % i), "доска окна %d" % (i + 1))
		await wait(1.4)
	await until(func(): return not ch._creature_near_window(), "существо отошло от окна", 60.0)
	await h_act(ch, "window", func(): return ch.inside, "окно")
	log_house(ch)
	# Внутри первым делом прячется и слушает, куда уйдут копыта
	await house_hide(ch)
	await sneak_up(ch)
	await h_act(ch, "dresser", func(): return ch.has_rags, "тряпки")
	for i in 4:
		await h_act(ch, "bed", func(): return ch.rags_placed > i, "тряпка %d" % (i + 1))
	await h_act(ch, "bed", func(): return ch.bed_moved, "кровать")
	# Карта проходов помнит кровать на старом месте: до края досок по ней, дальше прямо
	await house_walk(ch, ch._props.PLANK_AT + Vector3(1.1, 0, 0), 0.35, func(): return ch.board_found or flat_dist(pl().global_position, ch._props.PLANK_AT) < 1.6, "светлые доски")
	for i in 60:
		if ch.board_found:
			break
		face(ch._props.PLANK_AT)
		Input.action_press("move_forward")
		await get_tree().physics_frame
	stop_keys()
	if not ch.board_found:
		problem("скрипучая доска не сработала от ходьбы")
		ch._find_board()
	await h_act(ch, "creaky", func(): return ch.board_lifted, "поднять доску")
	await h_act(ch, "letters", func(): return ch.letters_read, "письма Сэма")
	await read_paper(ch)
	await h_act(ch, "clock", func(): return ch._cuckoo_open_at >= 0.0, "часы")
	if not ch.has_key:
		await press()
		await until(func(): return ch.has_key, "ключ", 5.0)
	note("ключ: часы %s" % ("пробили" if ch.clock_rang else "промолчали"))
	await h_act(ch, "box", func(): return ch.box_open, "коробка")
	await read_paper(ch)
	_catches += ch.creature.catches
	note("дом: поимок %d, %.0f с" % [ch.creature.catches, clock - t0])
	await h_act(ch, "box", func(): return not is_instance_valid(ch) or ch.skull_taken, "череп")


# Бегство: доски с окна, гараж, крыша, карта с керосином, ограда
func play_escape(jump := false) -> void:
	if jump:
		preload("res://scripts/SaveGame.gd").open("ch3b")
		await wait(1.0)
	if not await until(func(): return node("HouseChapter3") != null and node("HouseChapter3").escape != null and not node("HouseChapter3")._busy and free_now(), "бегство", 240.0):
		return
	var ch := node("HouseChapter3")
	var e: Node = ch.escape
	var t0 := clock
	for i in 3:
		await act(spot_of(ch, "win%d" % i), func(): return not ch.spots.has("win%d" % i), "доска на окне отца %d" % (i + 1))
		await wait(1.2)
	await act(spot_of(ch, "win_out"), func(): return e.step >= e.Step.YARD, "вылезти в окно")
	await until(free_now, "приземлился", 10.0)
	note("дверь продержалась бы ещё %.0f с" % (e._door_time - (clock - t0)))
	while e.step == e.Step.YARD:
		await walk(Vector3(-47.0, 0.12, -214.7), "к воротам гаража", 0.35, Callable(), true)
		face(Vector3(-47.0, 1.4, -212.0))
		Input.action_press("crouch")
		Input.action_press("move_forward")
		await until(func(): return e.step == e.Step.GATE and pl().global_position.z > -212.0, "", 6.0)
		Input.action_release("move_forward")
		Input.action_release("crouch")
		await wait(0.4)
	note("в гараже за %.1f с, существо выйдет через %.1f с" % [e._t, e._comes_out() - e._t])
	await act(spot_of(ch, "gate_down"), func(): return e.step >= e.Step.ROOF, "опустить ворота")
	await until(func(): return e.step == e.Step.GARAGE, "ушло с крыши", 40.0)
	await act(spot_of(ch, "map"), func(): return e.has_map, "карта леса")
	await read_paper(ch)
	await act(spot_of(ch, "kerosene"), func(): return e.has_kerosene, "керосин")
	await act(spot_of(ch, "gate_up"), func(): return e.step >= e.Step.READY, "поднять ворота")
	await wait(1.7)
	await walk(Vector3(-55.7, 0.12, -214.4), "из гаража", 0.6, Callable(), true)
	await walk(Vector3(-57.0, 0.12, -201.6), "к ограде", 0.7, Callable(), true)
	await act(spot_of(ch, "fence"), func(): return not is_instance_valid(e) or e.step == e.Step.DONE, "через ограду")
	_catches += e.catches if is_instance_valid(e) else 0
	note("бегство: поимок %d, %.0f с" % [e.catches if is_instance_valid(e) else 0, clock - t0])


func play_ch4() -> void:
	if not await until(func(): return node("CraneHouseSam") != null and node("ForestWalk") != null and free_now(), "лес", 240.0):
		return
	var sam := node("CraneHouseSam")
	var f := node("ForestWalk")
	await until(func(): return f.is_physics_processing(), "лес ожил", 20.0)
	note("старт леса: %s" % _v(pl().global_position))
	var t0 := clock
	# По линии тропы, как ведут метки: не оборачиваясь, не отвечая и не останавливаясь
	var home: Vector3 = f.point(400.0)
	for go in 12:
		var here: float = f.along(pl().global_position)
		var from := int(here / 5.0) + 1
		var fails: int = f.fails
		for k in range(from, 42):
			var goal: Vector3 = f.point(k * 5.0)
			await walk(Vector3(goal.x, 0.2, goal.z), "тропа", 1.6)
			if f.fails != fails or not free_now():
				break
		if f.fails == fails and flat_dist(pl().global_position, home) < 6.0:
			break
		await until(free_now, "снова у метки", 20.0)
	if flat_dist(pl().global_position, home) >= 6.0:
		problem("не прошёл лес: стоит на %.0f м" % f.along(pl().global_position))
	note("лес: %.0f с, поимок %d" % [clock - t0, f.fails])
	_catches += f.fails
	await act(func(): return sam._spot, func(): return sam.freed or sam._busy, "перерезать ремни")


func play_ch5() -> void:
	if not await until(func(): return node("CraneHouseHearth") != null and node("CraneHouseHearth").phase == 1 and free_now(), "Сэм свободен", 240.0):
		return
	var h := node("CraneHouseHearth")
	await wait(1.0)
	for key in ["board_window", "board_door", "board_wall"]:
		await act(spot_of(h, key), func(): return not h.spots.has(key), "доски: " + key)
	for i in 5:
		await act(func(): return h._hearth, func(): return h._busy or h.phase == 2, "очаг: " + h._hearth.hint)
		await until(func(): return not h._busy, "очаг", 8.0)
	await until(func(): return h.hot, "огонь набрал силу", 30.0)
	await act(func(): return h._hearth, func(): return h.phase == 3, "бросить череп в огонь")


func play_finale() -> void:
	if not await until(func(): return node("FinaleStation") != null and free_now(), "заправка", 240.0):
		return
	var f := node("FinaleStation")
	await until(func(): return f._black.color.a < 0.05, "титр заправки", 20.0)
	await act(func(): return f._door_out, func(): return f.phase >= 1 or f._busy, "дверь магазина")
	await until(func(): return f.phase == 1 and not f._busy, "внутри", 15.0)
	await act(func(): return f._counter, func(): return f.phase >= 2 or f._busy, "прилавок")
	await until(func(): return f.phase == 2 and not f._busy and free_now(), "вышел на улицу", 90.0)
	await act(func(): return f._car_spot, func(): return not is_instance_valid(f) or f.phase == 4, "к машине, не оборачиваясь")
	await until(func(): return scene() and scene().scene_file_path == MENU, "титры и меню", 120.0)


func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
