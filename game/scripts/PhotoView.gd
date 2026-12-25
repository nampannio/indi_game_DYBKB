extends CanvasLayer

# Старый снимок у крыльца, на котором четверо. Он проходит через всю игру:
#   пролог «Предыстория» — камера едет по лицам, в конце четвёртому зачёркивают лицо;
#   квартира Итана — рамка на полке, край снимка загнут (FOLDED), видна только ладонь;
#   комната отца, глава 1 — лицо зачёркнуто (SCRATCHED);
#   дом Крейна — такой же снимок на полке очага, лицо никто не трогал (BEFORE);
#   плохая концовка — зачёркнуты все, кроме него (FAMILY).
#
# open() поднимает снимок к глазам, пока Итан говорит. Управление не отбирает: шаг
# в сторону — и рука опустилась. print_on() печатает тот же снимок на предмете.

const HOUSE := "res://assets/textures/house/"
const BEFORE := HOUSE + "photo_before.webp"
const SCRATCHED := HOUSE + "photo_family.webp"
const FAMILY := HOUSE + "photo_end.webp"
const WHOLE := Rect2(0, 0, 1, 1)
const FOLDED := Rect2(0.0, 0.0, 0.69, 1.0)
const TALL := 0.64               # какую часть высоты экрана занимает снимок
const STEP_AWAY := 0.8

var _hand: Control
var _dim: ColorRect
var _player: Node3D
var _from := Vector3.ZERO
var _left := 0.0
var _lowered := false


static func open(host: Node, path: String, hold: float, part: Rect2 = WHOLE) -> CanvasLayer:
	var v := new()
	host.add_child(v)
	v._raise(path, hold, part)
	return v


# Отпечаток на предмете: лицом вдоль +Z
static func print_on(parent: Node, path: String, size: Vector2, part: Rect2 = WHOLE, tint: Color = Color(0.46, 0.44, 0.4)) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.albedo_color = tint       # светлая бумага выгорала под фонариком добела
	m.uv1_offset = Vector3(part.position.x, part.position.y, 0.0)
	m.uv1_scale = Vector3(part.size.x, part.size.y, 1.0)
	m.roughness = 0.5
	m.metallic_specular = 0.35
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.name = "PhotoPrint"
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _raise(path: String, hold: float, part: Rect2) -> void:
	layer = 50                   # над игрой, под субтитрами (60, 70, 90)
	_left = hold
	_player = GameManager.player_ref
	if is_instance_valid(_player):
		_from = _player.global_position
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	var tex: Texture2D = load(path)
	var cut := AtlasTexture.new()
	cut.atlas = tex
	cut.region = Rect2(part.position * tex.get_size(), part.size * tex.get_size())
	var screen := get_viewport().get_visible_rect().size
	var size := Vector2(cut.region.size.x / cut.region.size.y, 1.0) * screen.y * TALL
	_hand = Control.new()
	_hand.size = size
	_hand.pivot_offset = size * 0.5
	_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand.modulate = Color(0.86, 0.84, 0.79)
	add_child(_hand)
	var pic := TextureRect.new()
	pic.texture = cut
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand.add_child(pic)
	if part.size.x < 0.999:
		_fold(size)

	var up := Vector2((screen.x - size.x) * 0.5, screen.y * 0.4 - size.y * 0.5)
	_hand.position = up + Vector2(30.0, screen.y * 0.75)
	_hand.rotation_degrees = 5.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_dim, "color:a", 0.62, 0.45)
	tw.tween_property(_hand, "position", up, 0.55)
	tw.tween_property(_hand, "rotation_degrees", -1.6, 0.6)
	_rustle(-9.0)


# Загнутый край: бумага переломлена, на сгибе светлая полоса и тень
func _fold(size: Vector2) -> void:
	for f in [[0.0, 0.028, Color(0.02, 0.015, 0.01, 0.6)], [0.028, 0.038, Color(0.95, 0.9, 0.8, 0.6)]]:
		var r := ColorRect.new()
		r.color = f[2]
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.position = Vector2(size.x * (1.0 - float(f[1])), 0.0)
		r.size = Vector2(size.x * (float(f[1]) - float(f[0])), size.y)
		_hand.add_child(r)


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 or GameManager.is_backpack_open or not is_instance_valid(_player):
		lower()
	elif _player.global_position.distance_to(_from) > STEP_AWAY:
		lower()


func lower() -> void:
	if _lowered:
		return
	_lowered = true
	set_process(false)
	_rustle(-14.0)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_dim, "color:a", 0.0, 0.35)
	tw.tween_property(_hand, "position:y", get_viewport().get_visible_rect().size.y * 1.1, 0.38)
	tw.tween_property(_hand, "rotation_degrees", 7.0, 0.38)
	tw.chain().tween_callback(queue_free)


func _rustle(db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://assets/audio/intro/map_paper.wav")
	p.volume_db = db
	add_child(p)
	p.play()
