extends Node

# Сохранение по главам: «Продолжить» из меню открывает нужную главу, «Начать заново» — её же начало.
# Запуск: --path game --headless --fixed-fps 60 res://scratch/test_save.tscn [-- ch1,ch2]
const SAVE := preload("res://scripts/SaveGame.gd")
const MENU := "res://scenes/Menu.tscn"
const WHERE := {
	"flat": "PrologueApartment", "street": "StreetCar", "ch1": "HighwayChapter",
	"ch2": "BasementChapter", "ch3": "HouseChapter3", "ch3b": "HouseChapter3", "ch4": "ForestWalk", "ch5": "CraneHouseHearth", "finale": "FinaleStation",
}
var failures := 0


func check(value: bool, message: String) -> void:
	print(("PASS: " if value else "FAIL: ") + message)
	if not value:
		failures += 1


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _process(_d: float) -> void:
	if DisplayServer.get_name() == "headless":
		RenderingServer.frame_post_draw.emit()


func _ready() -> void:
	_start.call_deferred()


func node(n: String) -> Node:
	var s := get_tree().current_scene
	if s == null:
		return null
	var direct := s.get_node_or_null(n)
	if direct:
		return direct
	for c in s.get_children():
		var scr: Script = c.get_script()
		if scr and scr.resource_path.get_file().get_basename() == n:
			return c
	return null


func until(cond: Callable, limit := 30.0) -> bool:
	var t := 0.0
	while t < limit:
		if cond.call():
			return true
		await wait(0.1)
		t += 0.1
	return false


func menu() -> Node:
	GameManager.change_scene_fast(MENU)
	await until(func(): return get_tree().current_scene != null and get_tree().current_scene.scene_file_path == MENU)
	await wait(0.3)
	return get_tree().current_scene


func started(id: String) -> bool:
	if node(WHERE[id]) == null or not is_instance_valid(GameManager.player_ref):
		return false
	var house := node("HouseChapter3")
	if id == "ch5":
		return node("CraneHouseHearth").phase == 1     # сразу у очага, Сэм уже свободен
	if id == "ch3b":
		return house.escape != null      # не просто дом, а сразу бегство из комнаты отца
	return house == null or (id == "ch3" and house.escape == null)


func _start() -> void:
	reparent(get_tree().root)
	check(SAVE._path() != SAVE.PATH, "Проверка пишет в отдельный файл, а не в сохранение игрока")
	SAVE.clear()
	var m := await menu()
	check(m.menu_options.size() == 3 and m.menu_options[0][0] == "ИГРАТЬ", "Без сохранения меню прежнее")
	var ids: Array = SAVE.ORDER
	for a in OS.get_cmdline_user_args():
		ids = Array(a.split(","))
	for id in ids:
		SAVE.reach(id)
		GameManager.wake_in_basement = true      # как после выхода посреди главы 1
		m = await menu()
		check(m.menu_options.size() == 4 and SAVE.title(id) in m.menu_options[0][0] and m.menu_options[1][0] == "НОВАЯ ИГРА", "%s: в меню «%s»" % [id, m.menu_options[0][0]])
		m._execute_action(0)
		check(await until(started.bind(id)), id + ": открылась нужная глава")
		await wait(1.5)
		check(SAVE.saved() == id, "%s: сохранение на месте (%s)" % [id, SAVE.saved()])
		var first := get_tree().current_scene.get_instance_id()
		GameManager.ui_ref._restart_chapter() if GameManager.ui_ref else SAVE.restart()
		check(await until(func(): return get_tree().current_scene != null and get_tree().current_scene.get_instance_id() != first and started(id)), id + ": «Начать заново» открыло ту же главу")
		if id == "ch3":
			await until(func(): return GameManager.player_ref.get("is_in_cutscene") != true)
			await wait(2.5)
			var p: Vector3 = GameManager.player_ref.global_position
			check(p.distance_to(BasementExitHatch.END_POS) < 0.6, "ch3: Итан во дворе %s" % p)
			check(node("HouseChapter3").creature != null and node("HouseChapter3").creature.enemy.visible, "ch3: существо в доме")
			check(node("HighwayChapter")._black.color.a < 0.05, "ch3: экран не чёрный")
			check(GameManager.player_ref.get("flashlight_on") == true, "ch3: светит телефон")
		if id == "ch3b":
			await until(func(): return GameManager.player_ref.get("is_in_cutscene") != true)
			await wait(1.0)
			var at: Vector3 = GameManager.player_ref.global_position
			check(at.distance_to(node("HouseChapter3").escape.ROOM_START) < 0.6, "ch3b: Итан в комнате отца %s" % at)
			check(node("HouseChapter3")._black.color.a < 0.05 and node("HighwayChapter")._black.color.a < 0.05, "ch3b: экран не чёрный")
		if id == "ch5":
			await wait(1.0)
			var h: Vector3 = GameManager.player_ref.global_position
			check(h.distance_to(node("CraneHouseSam").AFTER_POS) < 0.5, "ch5: Итан рядом с Сэмом %s" % h)
			check(node("ForestWalk") == null and node("CraneHouseSam").freed, "ch5: дорога через лес позади, Сэм свободен")
	SAVE.clear()
	check(SAVE.saved() == "", "После концовки сохранения нет")
	print("ИТОГ: ошибок %d" % failures)
	get_tree().quit()
