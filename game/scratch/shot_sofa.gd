extends Node
# Снимок общего плана звонка: Итан на диване. Аргумент: файл
func _ready() -> void:
	_start.call_deferred()

func _start() -> void:
	reparent(get_tree().root)
	Cutscene._request_next = "none"
	Cutscene._request_args = {"autoplay": true}
	var cs: Cutscene = (load("res://scenes/cutscenes/PoliceCall.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(cs)
	await get_tree().create_timer(2.0).timeout
	cs._wide_shot()
	cs.phone_rig.visible = false
	for i in 2:
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [OS.get_cmdline_user_args()[0], i])
		if i == 0:
			cs.cam.global_position = cs.ethan.global_position + Vector3(-0.75, 1.1, -0.9)
			cs.set_process(false)
			cs.cam.look_at(cs.ethan.global_position + Vector3(0, 0.85, 0))
	get_tree().quit()
