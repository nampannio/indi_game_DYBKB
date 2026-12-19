extends Node
# Бутылок нет в слотах, но бросок на G работает
func _process(_d: float) -> void:
	RenderingServer.frame_post_draw.emit()

func _ready() -> void:
	var p: Node = load("res://scenes/Player.tscn").instantiate()
	add_child(p)
	await get_tree().create_timer(1.0).timeout
	var bad := 0
	for it in GameManager.get_backpack_items():
		if it.id == "bottle":
			bad += 1
	print("PASS" if bad == 0 else "FAIL", ": бутылок в слотах нет")
	var n: int = GameManager.throwables_count
	p.call("_throw_distraction")
	await get_tree().create_timer(0.25).timeout
	print("PASS" if GameManager.throwables_count == n - 1 else "FAIL", ": бросок тратит бутылку")
	print("PASS" if get_tree().root.find_child("ThrownBottle", true, false) != null else "FAIL", ": бутылка полетела")
	get_tree().quit()
