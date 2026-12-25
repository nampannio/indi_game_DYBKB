extends "res://scripts/ApartmentKit.gd"

# Мягкая мебель вместо коробок: диван и кресло для PrefabBuilder («prop_sofa», «prop_armchair»).
# Спинка смотрит на -Z, низ на y = 0. Размеры те же, что были у коробок, коллизии ставит PrefabBuilder.

const LEATHER := Color(0.2, 0.085, 0.06)
const CORD := Color(0.07, 0.085, 0.062)
const LEG := Color(0.12, 0.08, 0.05)


static func add(parent: Node3D, armchair: bool) -> void:
	var made: Node3D = load("res://scripts/HouseFurniture.gd").new()
	made.name = "Upholstery"
	parent.add_child(made)
	if armchair:
		made.call("_armchair")
	else:
		made.call("_sofa")


# Старый кожаный диван: просиженные сиденья, пухлые валики, пуговицы на спинке
func _sofa() -> void:
	_softbox(Vector3(2.12, 0.24, 0.9), _xf(Vector3(0, 0.22, 0)), LEATHER.darkened(0.25), 0.22)
	_softbox(Vector3(1.84, 0.62, 0.2), _xf(Vector3(0, 0.58, -0.36), Vector3(-6, 0, 0)), LEATHER.darkened(0.12), 0.3)
	for s: float in [-1.0, 1.0]:
		_softbox(Vector3(0.2, 0.46, 0.88), _xf(Vector3(s * 0.99, 0.36, 0)), LEATHER.darkened(0.1), 0.28)
		_softbox(Vector3(0.25, 0.22, 0.93), _xf(Vector3(s * 0.99, 0.59, 0.01)), LEATHER, 0.66, 0.0, 0.3)
		_softbox(Vector3(0.87, 0.18, 0.72), _xf(Vector3(s * 0.437, 0.4, 0.09), Vector3(2.0, 0, -s * 2.0)), LEATHER.lightened(0.03), 0.3, 0.2)
		_softbox(Vector3(0.86, 0.19, 0.5), _xf(Vector3(s * 0.437, 0.69, -0.2), Vector3(76, 0, 0)), LEATHER, 0.34, 0.3)
	_flush(_vmat(0.46, 0.0, false, "fabric"), true)
	for x in [-0.66, -0.22, 0.22, 0.66]:
		_bl(Vector3(0.016, 0.016, 0.01), Vector3(x, 0.76, -0.077), LEATHER.darkened(0.5))
	_legs(0.95, 0.36)
	_flush(_vmat(0.7))


# Кресло отца: вельвет, вытертые подлокотники, вмятина на сиденье
func _armchair() -> void:
	_softbox(Vector3(0.9, 0.24, 0.84), _xf(Vector3(0, 0.22, 0)), CORD.darkened(0.25), 0.24)
	_softbox(Vector3(0.68, 0.74, 0.2), _xf(Vector3(0, 0.62, -0.33), Vector3(-9, 0, 0)), CORD.darkened(0.1), 0.34)
	_softbox(Vector3(0.6, 0.2, 0.56), _xf(Vector3(0, 0.72, -0.21), Vector3(73, 0, 0)), CORD, 0.4, 0.3)
	_softbox(Vector3(0.62, 0.17, 0.68), _xf(Vector3(0, 0.4, 0.1), Vector3(3, 0, 0)), CORD.lightened(0.04), 0.32, 0.14)
	for s: float in [-1.0, 1.0]:
		_softbox(Vector3(0.17, 0.42, 0.8), _xf(Vector3(s * 0.4, 0.38, 0.02)), CORD.darkened(0.08), 0.3)
		_softbox(Vector3(0.21, 0.19, 0.84), _xf(Vector3(s * 0.4, 0.59, 0.03)), CORD.lerp(Color(0.16, 0.15, 0.11), 0.4), 0.66, 0.0, 0.35)
	_flush(_vmat(0.95, 0.0, false, "fabric"), true)
	_legs(0.36, 0.34)
	_flush(_vmat(0.7))


func _legs(x: float, z: float) -> void:
	for sx in [-x, x]:
		for sz in [-z, z]:
			_cy(0.032, 0.022, 0.12, Vector3(sx, 0.06, sz), LEG, Vector3.ZERO, 10)
