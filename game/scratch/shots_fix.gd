extends Node
# Снимки правок главы 1 (в окне): инвентарь, угол гаража, падение, имена, шкаф. Аргумент: папка
var out := ""

func _ready() -> void:
	_start.call_deferred()

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + n + ".png")
	print("SHOT ", n)

func _start() -> void:
	out = OS.get_cmdline_user_args()[0]
	reparent(get_tree().root)
	GameManager.reset_state()
	GameManager.active_map_path = "res://scenes/Шоссе.json"
	GameManager.wake_in_basement = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await wait(3.0)
	var ch: Node = get_tree().current_scene.get_node("HighwayChapter")
	var p: CharacterBody3D = GameManager.player_ref
	while p.get("is_in_cutscene") == true:
		await wait(0.1)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for k in ["porch", "called", "father", "father_room", "sam", "memory", "names", "hidden", "creature_gone"]:
		ch._done[k] = true
	GameManager.has_flashlight = true
	GameManager.has_crowbar = true
	GameManager.keys_by_id.assign([1, 5])
	GameManager.ui_ref.call("_refresh_hotbar")
	GameManager.ui_ref.call("_flash_hotbar")
	p.global_position = ch.SAM_WARDROBE + Vector3(2.4, 0.1, 1.0)
	p.rotation.y = atan2(p.global_position.x + 69.75, p.global_position.z + 230.7)
	await wait(1.0)
	await shot("1_sam")
	p.global_position = Vector3(-50.4, 0.35, -225.0)
	p.rotation.y = -PI / 2.0
	Input.action_press("move_forward")
	while not ch._done.has("tripped"):
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await wait(0.3)
	await shot("2_fall")
	await wait(0.6)
	await shot("3_ground")
	while p.get("is_in_cutscene") == true:
		await wait(0.1)
	p.global_position = Vector3(-56.5, 0.35, -212.0)
	p.rotation.y = atan2(-3.0, -7.5)
	while is_instance_valid(ch._creature) == false:
		await wait(0.1)
	var t := 0.0
	while not is_instance_valid(ch._peek_spot) and t < 25.0:
		await wait(0.2)
		t += 0.2
	ch._done["at_garage"] = true
	p.global_position = Vector3(-56.5, 0.35, -212.0)
	p.rotation.y = atan2(-3.0, -7.5)
	await wait(0.6)
	await shot("4_corner")
	ch._on_peek()
	await wait(1.8)
	await shot("5_peek")
	get_tree().quit()
