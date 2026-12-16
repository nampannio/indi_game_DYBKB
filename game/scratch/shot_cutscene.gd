extends Node

# Проигрывает кат-сцену целиком, без пропуска, и снимает кадр каждые N секунд.
# Запуск: --path game res://scratch/shot_cutscene.tscn -- scene=Ch5Crane every=4 out=<папка>
func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	var id := "Ch5Crane"
	var every := 4.0
	var out := "user://"
	var extra := {"autoplay": true}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("scene="):
			id = a.substr(6)
		elif a.begins_with("every="):
			every = float(a.substr(6))
		elif a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("part="):
			extra["part"] = a.substr(5)
	reparent(get_tree().root)
	Cutscene._request_next = "none"
	Cutscene._request_args = extra
	var cs: Cutscene = (load("res://scenes/cutscenes/%s.tscn" % id) as PackedScene).instantiate()
	var over := [false]
	cs.finished.connect(func(): over[0] = true)
	get_tree().root.add_child(cs)
	var i := 0
	var next := every * 0.5
	while not over[0]:
		await get_tree().process_frame
		if not over[0] and cs.t >= next:
			next += every
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.resize(640, 360)
			img.save_jpg(out.path_join("%s_%02d.jpg" % [id, i]), 0.85)
			i += 1
	print("ГОТОВО: %s, %.1f c, кадров %d" % [id, cs.t, i])
	get_tree().quit()
