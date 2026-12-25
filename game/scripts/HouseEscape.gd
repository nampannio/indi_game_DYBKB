extends "res://scripts/BasementCreature.gd"

# Глава 3, бегство. Итан взял череп, и существо ломится в комнату отца.
#
# Доски с окна, пока держится дверь → прыжок во двор → под ворота гаража и опустить их
# изнутри → замереть, пока оно ходит по крыше → карта леса со стены и керосин → поднять
# ворота → добежать до ограды за гаражом, где на ели белая метка. Дальше глава 4.
#
# Узел сам водит существо (как HouseCreature), предметы берёт у HouseProps и карты.
# Поймало — начинаем с начала текущего куска, и с каждым разом даём чуть больше времени.

enum Step { ROOM, BURST, YARD, GATE, ROOF, GARAGE, READY, RUN, DONE }

const INTRO := "res://assets/audio/intro/"
const SFX := "res://assets/audio/"
const KNOCKS: Array[float] = [0.08, 0.88, 1.68]     # удары в записи cellar_knock

# Комната отца
const ROOM_START := Vector3(-66.4, 3.55, -221.7)
const ROOM_DOOR := Vector3(-59.0, 3.48, -222.5)
const WINDOW_IN := 1110
const WINDOW_OUT := 1109
const WARDROBE_ID := 1214
const WINDOW_AT := Vector3(-62.0, 5.0, -219.35)
const WINDOW_BOARDS := [[0.34, 1.12, 0.15, -0.16], [0.56, 1.04, 0.12, 0.09], [0.14, 0.55, 0.1, 0.05]]
const PRY_PAUSE := 1.1
const DOOR_HOLDS := 26.0
const DOOR_MORE := 7.0
const BURST_LIMIT := 6.0

# Двор и гараж
const LANDED := Vector3(-62.6, 0.12, -217.2)
const FRONT_STEP := Vector3(-51.4, 0.45, -225.0)
const PORCH_WAY: Array[Vector3] = [Vector3(-48.7, 0.1, -225.0), Vector3(-48.2, 0.1, -220.2)]  # с крыльца в обход перил
const FRONT_DOOR := Vector3(-53.0, 0.16, -225.0)
const COMES_OUT := 11.0
const COMES_MORE := 3.0
const CHASE_SPEED := 5.4
const GATE := Vector3(-47.0, 0.1, -213.0)
const GATE_PANEL := 1234
const GATE_OUT := Vector3(-47.0, 0.1, -214.5)
const GATE_OPEN_LIMIT := 5.0
const INSIDE_GATE := Vector3(-47.0, 0.15, -212.2)
const GARAGE_MIN := Vector2(-52.85, -212.85)
const GARAGE_MAX := Vector2(-41.15, -204.15)
const PANEL_UP := Vector3(0.0, 0.42, 0.12)

# Крыша: сначала бьёт в ворота, потом ходит сверху
const ROOF_QUIET := 4.6
const ROOF_LISTEN := 6.4
const ROOF_LEAVES := 14.4
const MOVE_SPEED := 0.5
const MOVE_ALLOWED := 0.35

# К лесу
const JUMP_DOWN := Vector3(-41.7, 0.15, -216.0)
const LAMP := Vector3(-41.25, 2.72, -213.42)     # фонарь с датчиком на углу гаража
const RUN_SPEED := 6.1
const RUN_DELAY := 1.0
const FENCE := Vector3(-57.0, 0.9, -200.3)
const HELP_AFTER := 45.0

const T_BOARDS := "Оторви доски от окна"
const T_WINDOW := "Вылезай в окно"
const T_GATE_IN := "Спрячься в гараже: пролезь под ворота"
const T_GATE_DOWN := "Опусти ворота"
const T_STILL := "Не шевелись"
const T_TAKE := "Возьми карту со стены и керосин"
const T_GATE_UP := "Подними ворота"
const T_RUN := "Беги к лесу: за гараж, к ограде"

const MAP_NOTE := "Дом Крейна стоит в лесу, за ручьём. От нашей ограды к нему ведут метки на елях. Я ставил их белой краской, чтобы видеть ночью.\n\nТех, кто ему ответил, оно уводит туда и сажает за стол. Живыми. Ему нужна семья.\n\nЧереп я жёг в нашей печи три раза, огонь его не берёт. Сгорит он только в очаге Крейна, там, где всё началось. Керосин у стеллажа."

var step: int = Step.ROOM
var checkpoint := ROOM_START
var fails := 0
var boards_left := 0
var gate_down := false
var has_map := false
var has_kerosene := false

var _run := 0                 # номер попытки: старые отложенные звуки после поимки молчат
var _knock_left := 1.2
var _door_time := DOOR_HOLDS
var _last_pry := -10.0
var _clock := 0.0
var _out := false             # существо во дворе
var _way_i := 0
var _stuck_from := Vector3.ZERO
var _stuck_t := 0.0
var _at_gate := 0.0
var _moving := 0.0
var _warned := false
var _roof_step := 0.0
var _roof_i := 0
var _roof_until := ROOF_LEAVES
var _help_left := HELP_AFTER
var _room_door: Node3D
var _room_hinge: Node3D
var _panel: Node3D
var _panel_home := Vector3.ZERO
var _slats: Array[Node3D] = []
var _gate_body: CollisionShape3D
var _lamp: SpotLight3D
var _bulb: StandardMaterial3D
var _props: Node
var _boards: Array[Node3D] = []


func _ready() -> void:
	name = "HouseEscape"
	set_physics_process(false)


func start(player: CharacterBody3D, props: Node, was: CharacterBody3D) -> void:
	_player = player
	_props = props
	GameManager.is_godmode = true
	enemy = was
	if not is_instance_valid(enemy):
		enemy = load(ENEMY_SCENE).instantiate()
		enemy.name = "HouseSkinwalker"
		chapter.get_parent().add_child(enemy)
		enemy.set_meta("scripted", true)
	GameManager.enemy_ref = enemy
	_park()
	_prepare_room()
	_prepare_gate()
	_missions()
	_place(ROOM_START, ROOM_DOOR)
	_t = 0.0
	set_physics_process(true)
	_later(1.6, func() -> void: chapter.call("_say", "В дверь нельзя. Окно!", 2.4))


func after_black() -> void:
	_park()
	fails += 1
	_run += 1
	_t = 0.0
	_at_gate = 0.0
	_out = false
	match step:
		Step.ROOM, Step.BURST:
			step = Step.ROOM
			_door_time = DOOR_HOLDS + DOOR_MORE * float(fails)
			_knock_left = 2.0
			_swing(_room_hinge, 0.0, 0.01)
			_look_later(ROOM_START, ROOM_DOOR)
		Step.YARD, Step.GATE:
			step = Step.YARD
			chapter.call("_drop_spot", "gate_down")
			(chapter.get("_missions") as MissionTracker).back_to(T_GATE_IN)
			_look_later(LANDED, GATE)
			_steps_down()
		Step.ROOF:
			_warned = false
			_moving = 0.0
			_roof_i = 0
			_roof_until = ROOF_LEAVES
			_t = ROOF_QUIET - 1.0
			_look_later(INSIDE_GATE, GATE)
		Step.READY, Step.RUN:
			step = Step.READY
			_lamp_power(0.0)
			_look_later(INSIDE_GATE, GATE)


# ─── Помощники ──────────────────────────────────────────────

func _missions() -> void:
	var m := MissionTracker.new()
	m.setup([
		{"text": T_BOARDS, "done": func(): return boards_left <= 0},
		{"text": T_WINDOW, "done": func(): return step >= Step.YARD},
		{"text": T_GATE_IN, "done": func(): return step >= Step.GATE},
		{"text": T_GATE_DOWN, "done": func(): return step >= Step.ROOF},
		{"text": T_STILL, "done": func(): return step >= Step.GARAGE},
		{"text": T_TAKE, "done": func(): return has_map and has_kerosene},
		{"text": T_GATE_UP, "done": func(): return step >= Step.READY},
		{"text": T_RUN, "done": func(): return step == Step.DONE},
	])
	chapter.add_child(m)
	chapter.set("_missions", m)


func _place(at: Vector3, look: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.rotation.y = atan2(at.x - look.x, at.z - look.z)
	(_player.get("head") as Node3D).rotation.x = 0.0


# caught() ставит Итана на точку сама, но не поворачивает
func _look_later(at: Vector3, look: Vector3) -> void:
	_player.rotation.y = atan2(at.x - look.x, at.z - look.z)


func _obj(id: int) -> Node3D:
	return (chapter.get("_objects") as Dictionary).get(id) as Node3D


func _door_at(at: Vector3) -> Node3D:
	for n in chapter.get_parent().find_children("*", "Node3D", true, false):
		if n.has_method("get_door_info") and n.name != "Panel" and (n as Node3D).global_position.distance_to(at) < 1.0:
			return n
	return null


func _hinge_of(door: Node3D) -> Node3D:
	if door == null:
		return null
	if door.get("hinge_node") == null and door.has_method("_find_hinge"):
		door.call("_find_hinge")
	return door.get("hinge_node") if door.get("hinge_node") != null else door


# Угол, при котором дверь распахнута в сторону от точки from
func _open_angle(door: Node3D, from: Vector3, angle: float) -> float:
	var side: Vector3 = door.global_transform.affine_inverse() * from
	return angle * (-1.0 if side.z < 0.0 else 1.0)


func _set_door(door: Node3D, angle: float) -> void:
	if door == null:
		return
	var open := absf(angle) > 8.0
	door.set("is_open", open)
	door.set("current_open_angle", angle)
	for ch in door.get_children():
		if ch.has_method("open_by_enemy"):
			ch.set("is_open", open)


func _swing(hinge: Node3D, angle: float, seconds: float) -> void:
	if is_instance_valid(hinge):
		create_tween().tween_property(hinge, "rotation_degrees:y", angle, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _shake(node: Node3D, prop: String, amount: float) -> void:
	if not is_instance_valid(node):
		return
	var home: float = node.get_indexed(prop)
	var tw := create_tween()
	tw.tween_property(node, prop, home + amount, 0.04)
	tw.tween_property(node, prop, home - amount * 0.3, 0.07)
	tw.tween_property(node, prop, home, 0.12)


func _dust(at: Vector3, ext: Vector3, amount: int) -> void:
	var p := CutsceneKit.debris(chapter.get_parent(), at, ext, amount, Color(0.34, 0.31, 0.26), 0.014, 1.3)
	p.emitting = true
	get_tree().create_timer(3.0, false).timeout.connect(p.queue_free)


func _jolt(strength: float) -> void:
	if _player.has_method("apply_cough_camera_trauma"):
		_player.call("apply_cough_camera_trauma", 0.4, strength)


# Отложенный вызов; после поимки старая очередь не срабатывает
func _later(seconds: float, what: Callable) -> void:
	var id := _run
	get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if id == _run and is_instance_valid(self) and step != Step.DONE:
			what.call())


func _in_garage() -> bool:
	var p := _player.global_position
	return p.y < 2.0 and p.x > GARAGE_MIN.x and p.x < GARAGE_MAX.x and p.z > GARAGE_MIN.y and p.z < GARAGE_MAX.y


# ─── Кадр ───────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(enemy):
		return
	if bool(chapter.get("_busy")) or bool(chapter.get("modal_open")):
		return
	_t += delta
	_clock += delta
	match step:
		Step.ROOM: _room(delta)
		Step.BURST: _burst(delta)
		Step.YARD: _yard(delta)
		Step.GATE: _open_gate(delta)
		Step.ROOF: _roof(delta)
		Step.GARAGE: _garage(delta)
		Step.READY: _ready_to_run()
		Step.RUN: _run_to_fence(delta)
	if step != Step.DONE:
		_check_catch(delta)


func _caught(how: String = "touch") -> void:
	catches += 1
	enemy.velocity = Vector3.ZERO
	chapter.call("caught", checkpoint, how)


# ─── Комната отца ───────────────────────────────────────────

func _prepare_room() -> void:
	_room_door = _door_at(ROOM_DOOR)
	_room_hinge = _hinge_of(_room_door)
	_set_door(_room_door, 0.0)
	if _room_hinge:
		_room_hinge.rotation_degrees.y = 0.0
	chapter.call("_spot", "room_door", ROOM_DOOR + Vector3(-0.28, 1.15, 0.0), Vector3(0.2, 2.4, 1.7), "Открыть дверь", func() -> void:
		chapter.call("_say", "Нет. Оно там.", 1.8))
	# Прятаться поздно: оно знает, где Итан
	var wardrobe := _obj(WARDROBE_ID)
	if wardrobe:
		wardrobe.set_meta("busy_with_task", true)
	var inner := _window(WINDOW_IN)
	var outer := _window(WINDOW_OUT)
	if outer:
		outer.mesh = HouseKit.window_mesh(2, true)
	if inner == null:
		return
	inner.mesh = HouseKit.window_mesh(3, true)
	for i in WINDOW_BOARDS.size():
		var b: Array = WINDOW_BOARDS[i]
		var board := MeshInstance3D.new()
		board.mesh = HouseKit.loose_board_mesh(b[1], b[2], 0.86 + 0.14 * sin(float(i) * 2.1 + 3.0))
		inner.add_child(board)
		board.position = Vector3(0.0, b[0], 0.075 + float(i) * 0.024)
		board.rotation.z = b[3]
		_boards.append(board)
		boards_left += 1
		var key := "win%d" % i
		chapter.call("_spot", key, board.global_position + Vector3(0, 0, -0.1), Vector3(1.6, 0.26, 0.34), "Оторвать доску", _on_board.bind(i))
		chapter.call("_outline", key, board)


func _window(id: int) -> MeshInstance3D:
	var root := _obj(id)
	return root.find_child("WindowBoarded", true, false) as MeshInstance3D if root else null


func _room(delta: float) -> void:
	_knock_left -= delta
	if _knock_left <= 0.0:
		_knock_left = lerpf(4.6, 3.0, clampf(_t / _door_time, 0.0, 1.0))
		_play_at(SFX + "cellar_knock.wav", 4.0, ROOM_DOOR + Vector3(0, 1.2, 0))
		for at in KNOCKS:
			_later(at, _knock)
	if _t > _door_time * 0.55 and _t - delta <= _door_time * 0.55:
		chapter.call("_say", "Дверь не выдержит.", 2.0)
	if _t > _door_time:
		_door_breaks()


func _knock() -> void:
	if step != Step.ROOM:
		return
	_shake(_room_hinge, "rotation_degrees:y", _open_angle(_room_door, ROOM_DOOR + Vector3(0.9, 0, 0), 2.6) if _room_door else 2.6)
	_dust(ROOM_DOOR + Vector3(-0.15, 2.25, 0.0), Vector3(0.05, 0.02, 0.55), 12)
	_jolt(0.035)


func _door_breaks() -> void:
	step = Step.BURST
	_t = 0.0
	_play_at(INTRO + "gate_slam.wav", 2.0, ROOM_DOOR + Vector3(0, 1.2, 0))
	_play_at(INTRO + "creature_shriek.wav", 2.0, ROOM_DOOR + Vector3(0, 1.8, 0))
	_jolt(0.08)
	var angle := _open_angle(_room_door, ROOM_DOOR + Vector3(0.9, 0, 0), 100.0) if _room_door else 100.0
	_set_door(_room_door, angle)
	_swing(_room_hinge, angle, 0.16)
	_appear(ROOM_DOOR + Vector3(1.1, 0.0, 0.0))
	_set_ai(false)


func _burst(delta: float) -> void:
	_puppet(delta, _player.global_position, CHASE_SPEED)
	if _t > BURST_LIMIT:
		_caught()


func _on_board(index: int) -> void:
	if _clock - _last_pry < PRY_PAUSE:
		return
	_last_pry = _clock
	chapter.call("_drop_spot", "win%d" % index)
	_play(CUT + "chair_scrape.wav", -6.0)
	var board := _boards[index]
	var at := board.global_transform
	board.reparent(chapter.get_parent())
	board.global_transform = at
	var tw := create_tween().set_parallel(true)
	tw.tween_property(board, "rotation_degrees", Vector3(74.0, board.rotation_degrees.y + randf_range(-22.0, 22.0), board.rotation_degrees.z), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(board, "global_position", Vector3(at.origin.x + randf_range(-0.25, 0.25), ROOM_DOOR.y + 0.04 + 0.03 * float(index), at.origin.z - 0.45 - 0.16 * float(index)), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_play.bind(CUT + "hoof_wood_3.wav", -14.0))
	boards_left -= 1
	if boards_left <= 0:
		chapter.call("_spot", "win_out", WINDOW_AT, Vector3(1.3, 1.4, 0.5), "Вылезти в окно", _on_window_out)


func _on_window_out() -> void:
	if bool(chapter.get("_busy")):
		return
	chapter.set("_busy", true)
	for key in ["win_out", "room_door"]:
		chapter.call("_drop_spot", key)
	_player.set("is_in_cutscene", true)
	_play(CUT + "window_smash.wav", -5.0)
	await chapter.call("_fade", 1.0, 0.3)
	_run += 1
	_park()
	_play(CUT + "ethan_gasp.wav", -8.0)
	await get_tree().create_timer(0.55, false).timeout
	_play(INTRO + "body_fall.wav", -1.0)
	_play(CUT + "grass_rustle.wav", -8.0)
	fails = 0
	checkpoint = LANDED
	step = Step.YARD
	_t = 0.0
	_out = false
	_place(LANDED, GATE)
	await get_tree().create_timer(0.5, false).timeout
	_play(CUT + "ethan_groan.wav", -8.0)
	# Дверь наверху всё-таки вылетела
	_play_at(INTRO + "gate_slam.wav", 0.0, ROOM_DOOR + Vector3(0, 1.2, 0))
	_set_door(_room_door, 100.0)
	_steps_down()
	_jolt(0.05)
	await chapter.call("_fade", 0.0, 0.7)
	_player.set("is_in_cutscene", false)
	chapter.set("_busy", false)
	chapter.call("_say", "Гараж. Под ворота пролезу.", 2.6)


# ─── Двор ───────────────────────────────────────────────────

func _comes_out() -> float:
	return COMES_OUT + COMES_MORE * float(fails)


# Крик в окне и копыта вниз по лестнице: слышно, сколько осталось
func _steps_down() -> void:
	_later(1.4, func() -> void: _play_at(SFX + "skinwalker_scream.wav", 0.0, Vector3(-62.0, 5.2, -220.0)))
	var from := Vector3(-58.0, 3.6, -223.0)
	var to := Vector3(-54.0, 0.4, -225.0)
	var begin_at := _comes_out() - 4.4
	for i in range(11):
		var k := float(i) / 10.0
		_later(begin_at + k * 4.0, _play_at.bind(CUT + "hoof_wood_%d.wav" % (i % 4 + 1), 3.0, from.lerp(to, k)))


func _yard(delta: float) -> void:
	var p := _player.global_position
	if not _out and _t > _comes_out():
		_comes()
	if _out:
		_chase(delta, p)
	if _in_garage():
		step = Step.GATE
		_at_gate = 0.0
		chapter.call("_spot", "gate_down", GATE + Vector3(0.0, 1.75, 0.32), Vector3(3.6, 1.5, 0.5), "Опустить ворота", _on_gate_down)
	elif absf(p.x - GATE.x) < 2.0 and p.z < GATE.z and p.z > GATE.z - 2.6 and _player.get("is_crouching") != true and GameManager.ui_ref:
		GameManager.ui_ref.call("show_hint", "[C]  Пригнуться", 0.4)


func _comes() -> void:
	_out = true
	var door := _door_at(FRONT_DOOR)
	if door:
		var angle := _open_angle(door, FRONT_DOOR + Vector3(-0.9, 0, 0), 100.0)
		_set_door(door, angle)
		_swing(_hinge_of(door), angle, 0.15)
	_play_at(INTRO + "gate_slam.wav", 2.0, FRONT_DOOR + Vector3(0, 1.2, 0))
	_play_at(INTRO + "creature_shriek.wav", 3.0, FRONT_STEP + Vector3(0, 1.8, 0))
	_appear(FRONT_STEP)
	_set_ai(false)
	_way_i = 0
	_stuck_t = 0.0
	_stuck_from = FRONT_STEP


# С крыльца — по точкам, дальше напрямик
func _chase(delta: float, target: Vector3) -> void:
	if _way_i < PORCH_WAY.size() and _flat(enemy.global_position, _player.global_position) > 3.0:
		_puppet(delta, PORCH_WAY[_way_i], CHASE_SPEED)
		if _flat(enemy.global_position, PORCH_WAY[_way_i]) < 0.7:
			_way_i += 1
		return
	_way_i = PORCH_WAY.size()
	_puppet(delta, target, CHASE_SPEED)
	_leap_if_stuck(delta, target)


# Упёрлось в забор или сарай — перемахивает и приземляется рядом с целью
func _leap_if_stuck(delta: float, target: Vector3) -> void:
	_stuck_t += delta
	if _stuck_t < 1.4:
		return
	var moved := _flat(enemy.global_position, _stuck_from)
	_stuck_t = 0.0
	_stuck_from = enemy.global_position
	if moved > 1.0 or _flat(enemy.global_position, target) < 1.6:
		return
	var nav: RefCounted = enemy.get("navigator")
	var toward := atan2(enemy.global_position.x - target.x, enemy.global_position.z - target.z)
	for k in range(12):
		var a := toward + TAU * float((k + 1) / 2) / 12.0 * (1.0 if k % 2 == 0 else -1.0)
		var spot := target + Vector3(sin(a), 0.0, cos(a)) * 4.2
		var ground: Variant = nav.call("floor_at", spot)
		if ground == null or not nav.call("body_clear", ground) or not nav.call("segment_clear", ground, target, false, true):
			continue
		_appear(ground)
		_set_ai(false)
		_stuck_from = ground
		_play_at(INTRO + "body_fall.wav", 3.0, ground)
		_play_at(CUT + "hoof_ground_2.wav", 3.0, ground)
		_dust(ground + Vector3(0, 0.1, 0), Vector3(0.5, 0.05, 0.5), 22)
		_jolt(0.04)
		return


# ─── Ворота ─────────────────────────────────────────────────

# Ворота складные: две нижние секции спрятаны за висящей верхней
func _prepare_gate() -> void:
	_panel = _obj(GATE_PANEL)
	if _panel:
		_panel_home = _panel.position
	var steel: Material = null
	if _panel:
		for m in _panel.find_children("*", "MeshInstance3D", true, false):
			steel = (m as MeshInstance3D).get_active_material(0)
			break
	if steel == null:
		steel = HouseKit.metal_mat(Color(0.35, 0.37, 0.39), 0.7)
	for k in range(2):
		var slat := Node3D.new()
		chapter.get_parent().add_child(slat)
		slat.global_position = GATE + Vector3(0.0, 2.1, 0.09 + 0.05 * float(k))
		_slab(slat, Vector3(3.66, 0.86, 0.035), Vector3.ZERO, steel)
		for y in [-0.36, 0.0, 0.36]:
			_slab(slat, Vector3(3.66, 0.05, 0.02), Vector3(0.0, y, 0.026), steel)
		if k == 1:
			_slab(slat, Vector3(0.34, 0.03, 0.05), Vector3(0.0, -0.3, 0.05), HouseKit.metal_mat(Color(0.12, 0.12, 0.13), 0.5))
		_slats.append(slat)
	var body := StaticBody3D.new()
	_gate_body = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.8, 1.8, 0.16)
	_gate_body.shape = box
	_gate_body.disabled = true
	body.add_child(_gate_body)
	chapter.get_parent().add_child(body)
	body.global_position = GATE + Vector3(0.0, 0.9, 0.1)


	_build_lamp()


# Уличный фонарь с датчиком движения. Его задевает само существо, когда спрыгивает с крыши
func _build_lamp() -> void:
	var root := Node3D.new()
	chapter.get_parent().add_child(root)
	root.global_position = LAMP
	var black := HouseKit.metal_mat(Color(0.08, 0.08, 0.09), 0.6)
	_slab(root, Vector3(0.1, 0.14, 0.24), Vector3(0.0, 0.05, 0.12), black)
	_slab(root, Vector3(0.2, 0.05, 0.16), Vector3(0.0, 0.0, -0.06), black)
	_bulb = StandardMaterial3D.new()
	_bulb.albedo_color = Color(0.3, 0.29, 0.26)
	_bulb.emission_enabled = true
	_bulb.emission = Color(1.0, 0.86, 0.62)
	_bulb.emission_energy_multiplier = 0.0
	_slab(root, Vector3(0.14, 0.02, 0.1), Vector3(0.0, -0.034, -0.06), _bulb)
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.86, 0.62)
	_lamp.light_energy = 0.0
	_lamp.spot_range = 13.0
	_lamp.spot_angle = 52.0
	_lamp.shadow_enabled = true
	root.add_child(_lamp)
	_lamp.position = Vector3(0.0, -0.06, -0.06)
	_lamp.look_at(JUMP_DOWN + Vector3(-0.8, 0.9, 0.0), Vector3.UP)


func _lamp_power(k: float) -> void:
	_lamp.light_energy = 11.0 * k
	_bulb.emission_energy_multiplier = 3.0 * k


func _lamp_on() -> void:
	_play_at(SFX + "switch_pull.wav", 2.0, LAMP)
	_play_at(INTRO + "lamp_buzz.wav", -8.0, LAMP)
	var tw := create_tween()
	for k: float in [1.0, 0.1, 0.9, 0.0, 1.0, 0.75, 1.0]:
		tw.tween_callback(_lamp_power.bind(k))
		tw.tween_interval(0.07)


func _slab(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	parent.add_child(m)
	m.position = at


func _open_gate(delta: float) -> void:
	if not _out and _t > _comes_out():
		_comes()
	if not _in_garage() and _player.global_position.z < GATE.z - 0.2:
		step = Step.YARD         # выглянул обратно
		chapter.call("_drop_spot", "gate_down")
		(chapter.get("_missions") as MissionTracker).back_to(T_GATE_IN)
		return
	if not _out:
		return
	_chase(delta, GATE_OUT)
	if _flat(enemy.global_position, GATE_OUT) < 1.2:
		_at_gate += delta
		if _at_gate > GATE_OPEN_LIMIT:
			_caught("gate")


func _on_gate_down() -> void:
	if gate_down or bool(chapter.get("_busy")):
		return
	gate_down = true
	chapter.call("_drop_spot", "gate_down")
	# Стоит прямо под воротами — шагнуть внутрь, иначе секция опустится на него
	if _player.global_position.z < GATE.z + 0.6:
		create_tween().tween_property(_player, "global_position:z", GATE.z + 0.75, 0.25)
	_play_at(INTRO + "gate_slam.wav", 1.0, GATE + Vector3(0, 1.0, 0))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_slats[0], "global_position:y", GATE.y + 1.22, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_slats[1], "global_position:y", GATE.y + 0.43, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_gate_body.set_deferred("disabled", false)
	_run += 1
	_park()
	checkpoint = INSIDE_GATE
	fails = 0
	step = Step.ROOF
	_t = 0.0
	_moving = 0.0
	_warned = false
	_roof_i = 0
	_roof_until = ROOF_LEAVES
	_dust(GATE + Vector3(0, 1.7, 0.2), Vector3(1.6, 0.02, 0.05), 24)
	_later(1.3, _hit_gate)


func _hit_gate() -> void:
	_play_at(SFX + "cellar_knock.wav", 6.0, GATE + Vector3(0, 1.0, -0.3))
	_play_at(MONSTER + "monster_growl.wav", 0.0, GATE + Vector3(0, 1.6, -1.0))
	for at in KNOCKS:
		_later(at, func() -> void:
			for s in _slats:
				_shake(s, "position:z", 0.05)
			_dust(GATE + Vector3(0, 2.6, 0.25), Vector3(1.6, 0.02, 0.05), 20)
			_jolt(0.05))


# ─── Крыша ──────────────────────────────────────────────────

func _roof(delta: float) -> void:
	if _t >= ROOF_QUIET and _t - delta < ROOF_QUIET:
		_play(CUT + "silence_drop.wav", -10.0)
	if _t >= ROOF_LISTEN - 0.9 and _t - delta < ROOF_LISTEN - 0.9:
		chapter.call("_say", "Тихо… Оно на крыше.", 2.4)
	if _t < ROOF_LISTEN - 1.2:
		return
	_roof_step -= delta
	if _roof_step <= 0.0 and _t < _roof_until - 1.2:
		_roof_step = randf_range(0.62, 0.95)
		_roof_hoof()
	if _t < ROOF_LISTEN:
		return
	var v := _player.velocity
	if Vector2(v.x, v.z).length() > MOVE_SPEED:
		_moving += delta
		if _moving > MOVE_ALLOWED:
			_heard()
	else:
		_moving = maxf(0.0, _moving - delta * 2.0)
	if step == Step.ROOF and _t > _roof_until:
		_leaves()


# Ходит от ворот к дальней стене и обратно к Итану: пыль сыплется там, где копыто
func _roof_hoof() -> void:
	_roof_i += 1
	var k := 0.5 - 0.5 * cos(float(_roof_i) * 0.55)
	var over := _player.global_position
	var at := Vector3(lerpf(-43.5, over.x, k), 3.0, lerpf(-206.0, over.z, k))
	_play_at(CUT + "hoof_wood_%d.wav" % (_roof_i % 4 + 1), 5.0, at + Vector3(0, 0.4, 0))
	_dust(at, Vector3(0.22, 0.02, 0.22), 14)


func _heard() -> void:
	_moving = 0.0
	_play_at(MONSTER + "monster_breath.wav", 4.0, _player.global_position + Vector3(0, 3.2, 0))
	if not _warned:
		_warned = true
		_roof_step = 2.6                 # остановилось и слушает
		_roof_until = maxf(_roof_until, _t + 6.0)
		chapter.call("_say", "Услышало. Замри.", 1.8)
		return
	_play_at(INTRO + "gate_slam.wav", 3.0, _player.global_position + Vector3(0, 3.0, 0))
	_dust(_player.global_position + Vector3(0, 2.9, 0), Vector3(0.6, 0.02, 0.6), 50)
	_caught("roof")


func _leaves() -> void:
	step = Step.GARAGE
	_t = 0.0
	_help_left = HELP_AFTER
	_play_at(INTRO + "body_fall.wav", 4.0, Vector3(-39.5, 0.5, -209.0))
	for i in range(6):
		_later(0.7 + 0.45 * float(i), _play_at.bind(CUT + "hoof_ground_%d.wav" % (i % 4 + 1), 2.0 - 2.5 * float(i), Vector3(-39.0 + 1.5 * float(i), 0.2, -214.0 - 3.0 * float(i))))
	_later(2.6, func() -> void: chapter.call("_say", "Ушло… Ненадолго.", 2.2))
	if _props:
		var map: Node3D = _props.get("forest_map")
		chapter.call("_spot", "map", map.global_position + Vector3(0, 0, -0.1), Vector3(0.75, 0.6, 0.3), "Снять карту", _on_map)
		chapter.call("_outline", "map", map)
		var can: Node3D = _props.get("kerosene")
		chapter.call("_spot", "kerosene", can.global_position + Vector3(0, 0.18, 0), Vector3(0.45, 0.5, 0.45), "Взять керосин", _on_kerosene)
		chapter.call("_outline", "kerosene", can)
	else:
		has_map = true
		has_kerosene = true
	chapter.call("_spot", "gate_up", GATE + Vector3(0.0, 0.95, 0.3), Vector3(3.6, 1.8, 0.4), "Поднять ворота", _on_gate_up)


# ─── Гараж ──────────────────────────────────────────────────

func _garage(delta: float) -> void:
	if has_map and has_kerosene:
		return
	_help_left -= delta
	if _help_left <= 0.0:
		_help_left = HELP_AFTER
		if not has_map:
			chapter.call("_say", "Отцовская карта висит на задней стене, у верстака.", 3.4)
		else:
			chapter.call("_say", "Керосин должен стоять у стеллажа, в углу.", 3.4)


func _on_map() -> void:
	has_map = true
	chapter.call("_drop_spot", "map")
	_props.call("take_map")
	_play(INTRO + "map_paper.wav", -4.0)
	Phone.add_note("Карта отца", MAP_NOTE)
	_show_map()


func _show_map() -> void:
	var ink := Color(0.13, 0.1, 0.07)
	var column: VBoxContainer = chapter.call("_panel", 640.0, true)
	chapter.set("_modal_is_paper", true)
	column.add_theme_constant_override("separation", 10)
	var pic := TextureRect.new()
	pic.texture = _props.call("_forest_map_texture")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(0.0, 262.0)
	column.add_child(pic)
	column.add_child(chapter.call("_text", MAP_NOTE, 17, ink))
	var gap := Control.new()
	gap.custom_minimum_size.y = 6.0
	column.add_child(gap)
	column.add_child(chapter.call("_text", GameManager.key_names("[Esc / E / ЛКМ]  Закрыть"), 14, Color(0.36, 0.28, 0.18)))
	chapter.set("_after_modal", _after_map)


func _after_map() -> void:
	chapter.call("_say", "За столом… Живыми. Сэм там.", 3.0)
	_both()


func _on_kerosene() -> void:
	has_kerosene = true
	chapter.call("_drop_spot", "kerosene")
	_props.call("take_kerosene")
	_play(SFX + "bag_item_select.wav", -6.0)
	chapter.call("_toast", "Керосин")
	_both()


func _both() -> void:
	if has_map and has_kerosene:
		_later(3.4, func() -> void:
			if step == Step.GARAGE:
				chapter.call("_say", "За гаражом ограда. Оттуда — по белым меткам.", 3.4))


func _on_gate_up() -> void:
	if not has_map:
		chapter.call("_say", "Сначала карта. Без неё я в лесу пропаду.", 2.8)
		return
	if not has_kerosene:
		chapter.call("_say", "Керосин. Без него череп не сжечь.", 2.6)
		return
	if step != Step.GARAGE:
		return
	step = Step.READY
	fails = 0
	_t = 0.0
	chapter.call("_drop_spot", "gate_up")
	_play_at(INTRO + "gate_creak.wav", 2.0, GATE + Vector3(0, 1.4, 0))
	var tw := create_tween().set_parallel(true)
	for s in _slats:
		tw.tween_property(s, "global_position:y", GATE.y + 2.1 + PANEL_UP.y, 1.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(s, "global_position:z", s.global_position.z + PANEL_UP.z, 0.3)
	if _panel:
		tw.tween_property(_panel, "position", _panel_home + PANEL_UP, 1.5).set_trans(Tween.TRANS_SINE)
	_gate_body.set_deferred("disabled", true)
	chapter.call("_spot", "fence", FENCE, Vector3(3.6, 1.6, 0.9), "Перелезть через ограду", _on_fence)
	_later(1.7, func() -> void: _play_at(INTRO + "twig_snap.wav", 2.0, Vector3(-39.0, 3.0, -212.0)))


# ─── К лесу ─────────────────────────────────────────────────

# Оно ждало на крыше: спрыгивает справа, путь к лесу остаётся слева, вдоль поленницы
func _ready_to_run() -> void:
	if _player.global_position.z > GATE.z - 0.9:
		return
	step = Step.RUN
	_t = 0.0
	_appear(JUMP_DOWN)
	_set_ai(false)
	_play_at(INTRO + "body_fall.wav", 5.0, JUMP_DOWN)
	_play_at(SFX + "skinwalker_scream.wav", 4.0, JUMP_DOWN + Vector3(0, 1.8, 0))
	_dust(JUMP_DOWN + Vector3(0, 0.1, 0), Vector3(0.6, 0.05, 0.6), 30)
	_jolt(0.06)
	_lamp_on()


func _run_to_fence(delta: float) -> void:
	if _t < RUN_DELAY + 0.8 * float(fails):
		_puppet(delta, null, 0.0)
		return
	_puppet(delta, _player.global_position, RUN_SPEED)


func _on_fence() -> void:
	if bool(chapter.get("_busy")) or step == Step.DONE:
		return
	chapter.set("_busy", true)
	step = Step.DONE
	_run += 1
	chapter.call("_drop_spot", "fence")
	_player.set("is_in_cutscene", true)
	_play(CUT + "body_shift.wav", -6.0)
	_play(CUT + "grass_rustle.wav", -4.0)
	await chapter.call("_fade", 1.0, 0.45)
	_park()
	_play_at(INTRO + "creature_shriek.wav", -2.0, FENCE + Vector3(0, 1.0, -3.0))
	for i in range(5):
		await get_tree().create_timer(0.36, false).timeout
		_play(CUT + "step_grass_%d.wav" % (i % 4 + 1), -8.0 - 2.0 * float(i))
	await _card("КОНЕЦ ГЛАВЫ 3")
	GameManager.is_godmode = false
	GameManager.active_map_path = chapter.NEXT_MAP
	GameManager.change_scene_fast(chapter.MAIN_SCENE)


func _card(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_color", Color(0.9, 0.91, 0.93))
	l.modulate.a = 0.0
	(chapter.get("_layer") as CanvasLayer).add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.8)
	tw.tween_interval(2.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	await tw.finished
