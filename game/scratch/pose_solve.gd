extends Node
# Подбирает углы правой руки так, чтобы трубка легла к уху (сцена звонка на диване)

func _ready() -> void:
	var m := CutsceneCast.ethan()
	add_child(m)
	await get_tree().process_frame
	var base: Dictionary = load("res://scripts/cutscenes/PoliceCall.gd").new()._phone_pose()
	var sk := m.skeleton
	var g := func(b: String) -> Transform3D: return sk.get_bone_global_pose(sk.find_bone(b))
	CutsceneCast.apply_pose_raw(m, base)
	for b in ["head", "shR", "elR", "handR"]:
		print(b, " ", g.call(b).origin if sk.find_bone(b) >= 0 else "нет")
	print("кости ", range(sk.get_bone_count()).map(func(i): return sk.get_bone_name(i)))
	var side: float = signf(g.call("shR").origin.x)
	var head: Transform3D = g.call("head")
	var goal: Vector3 = head * Vector3(side * 0.118, -0.02, 0.05)
	var fwd: Vector3 = head.basis.z
	var best := 1e9
	var bp := {}
	seed(4)
	for i in 60000:
		var p := base.duplicate()
		if i < 30000 or bp.is_empty():
			p.shR = Vector3(randf_range(-1.8, 0.4), randf_range(-1.2, 1.2), randf_range(-1.3, 1.3))
			p.elR = Vector3(randf_range(-2.65, -1.4), 0, 0)
			p.wrR = Vector3(randf_range(-0.4, 0.5), randf_range(-1.0, 1.0), randf_range(-0.4, 0.4))
		else:
			var j := randf_range(0.005, 0.15)
			p.shR = bp.shR + Vector3(randfn(0, j), randfn(0, j), randfn(0, j))
			p.elR = Vector3(clampf(bp.elR.x + randfn(0, j), -2.65, -1.2), 0, 0)
			p.wrR = (bp.wrR + Vector3(randfn(0, j), randfn(0, j), randfn(0, j))).clamp(Vector3(-0.4, -1.0, -0.4), Vector3(0.5, 1.0, 0.4))
		for b in ["shR", "elR", "wrR"]:
			var k := sk.find_bone(b)
			if k >= 0:
				sk.set_bone_pose_rotation(k, Quaternion(Basis.from_euler(p[b], EULER_ORDER_XYZ)))
		var h: Transform3D = g.call("handR")
		var e: Vector3 = g.call("elR").origin
		var s: Vector3 = g.call("shR").origin
		var palm: Vector3 = h * Vector3(0.0, -0.05, 0.0)
		var cost := palm.distance_to(goal) * 10.0
		# Локоть ниже плеча, вперёд и наружу; пальцы вверх, ладонь к щеке
		cost += maxf(0.0, e.y - s.y + 0.03) * 4.0
		cost += maxf(0.0, 0.04 - (e.x - s.x) * side) * 8.0 + maxf(0.0, (e.x - s.x) * side - 0.2) * 4.0
		cost += maxf(0.0, 0.04 - (e.z - s.z)) * 4.0
		cost += maxf(0.0, 0.85 + h.basis.y.y) * 1.0
		cost += maxf(0.0, 0.7 - h.basis.x.x) * 0.8
		cost += (p.wrR as Vector3).length() * 0.12
		if cost < best and is_finite(cost):
			best = cost
			bp = p
	print("ИТОГ ", best, " shR ", bp.shR, " elR ", bp.elR, " wrR ", bp.wrR)
	CutsceneCast.apply_pose_raw(m, bp)
	print("плечо ", g.call("shR").origin, " палец ", g.call("handR") * Vector3(0, -0.1, 0))
	print("цель ", goal, " локоть ", g.call("elR").origin, " кисть ", g.call("handR").origin, " оси кисти ", g.call("handR").basis)
	get_tree().quit()
