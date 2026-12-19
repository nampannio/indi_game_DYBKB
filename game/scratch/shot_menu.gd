extends Node

# Снимок главного меню с сохранением. Запуск: res://scratch/shot_menu.tscn -- out=<папка>
func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	reparent(get_tree().root)
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	var save := preload("res://scripts/SaveGame.gd")
	save.reach("ch3")
	get_tree().change_scene_to_file("res://scenes/Menu.tscn")
	await get_tree().create_timer(2.5).timeout
	get_viewport().get_texture().get_image().save_png(out.path_join("menu.png"))
	save.clear()
	get_tree().quit()
