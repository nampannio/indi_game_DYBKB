extends Cutscene

# ПРОЛОГ · «Предыстория». Рассказ идёт строчками под старым снимком: отец и два брата
# у крыльца. Камера едет по лицам вплотную, четвёртого в кадре нет — только чья-то
# ладонь у плеча Итана. Когда рассказ кончается, снимок виден целиком, и кто-то
# зачёркивает лишнему лицо. Этот же снимок лежит в комнате отца в главе 1.
# Дальше — геймплей «Обычный день» (квартира Итана).

const PHOTO := "res://assets/textures/house/photo_before.webp"
const INK := "res://assets/textures/house/photo_scratch.webp"
# Чернила: четыре кадра в ряд; место кадра на снимке в долях
const INK_AT := Rect2(0.69338, 0.03621, 0.21368, 0.27855)

# Рамка камеры на снимке: x, y — что по центру, z — сколько ширины снимка влезает в экран
const VIEW_FROM := [Vector3(0.3, 0.285, 0.56), Vector3(0.413, 0.24, 0.31), Vector3(0.236, 0.39, 0.3), Vector3(0.6, 0.53, 0.26), Vector3(0.62, 0.5, 0.34)]
const VIEW_TO := [Vector3(0.345, 0.3, 0.585), Vector3(0.413, 0.215, 0.255), Vector3(0.232, 0.375, 0.26), Vector3(0.617, 0.535, 0.21), Vector3(0.5, 0.5, 1.72)]
const VIEW_FACE := Vector3(0.795, 0.2, 0.5)
const EYE_LINE := 0.43            # центр рамки чуть выше середины экрана: снизу текст

const PAGES := [
	["Когда-то в старой хижине за городом жили трое: отец и два брата.\nСтарший — Сэм, младший — Итан.", 6.0],
	["Однажды отец тяжело заболел, и за ним нужно было присматривать каждый день.\nА Итану пора было уезжать учиться.", 6.0],
	["", 0.0],
	["Итан послушал брата и уехал в город.", 3.6],
	["Сначала он иногда навещал их. Потом всё реже.\nДни сменялись неделями, недели — годами,\nи Итан так ни разу больше и не приехал.", 7.0],
]

var view := Vector3(0.5, 0.5, 1.7)

var _text: Label
var _photo: TextureRect
var _ink: TextureRect
var _ink_frame: AtlasTexture
var _shade: Control
var _view_tween: Tween


func build() -> void:
	set_env(Color(0, 0, 0), Color(0, 0, 0), 0.0)
	# Снимок и затемнение краёв лежат над чёрным фоном, но под титрами и субтитрами
	var place := _black.get_index() + 1
	_photo = TextureRect.new()
	_photo.texture = load(PHOTO)
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.modulate = Color(0, 0, 0, 1)
	_ui.add_child(_photo)
	_ui.move_child(_photo, place)
	_ink_frame = AtlasTexture.new()
	_ink_frame.atlas = load(INK)
	_ink = TextureRect.new()
	_ink.texture = _ink_frame
	_ink.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ink.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ink.visible = false
	_photo.add_child(_ink)
	_shade = _full(Control.new())
	_shade.add_child(_gradient(Vector2(0.5, EYE_LINE), Vector2(1.02, EYE_LINE), true, [0.0, 0.45, 1.0], [0.0, 0.12, 0.93]))
	_shade.add_child(_gradient(Vector2(0.5, 0.5), Vector2(0.5, 1.0), false, [0.0, 0.5, 1.0], [0.0, 0.72, 0.96]))
	_ui.add_child(_shade)
	_ui.move_child(_shade, place + 1)

	_text = _label("", 27, Color(0.9, 0.9, 0.9), 1)
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.anchor_top = 0.74
	_text.anchor_bottom = 0.93
	_text.offset_left = 120
	_text.offset_right = -120
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.modulate.a = 0.0
	_ui.add_child(_text)
	_place_photo()


func _gradient(from: Vector2, to: Vector2, radial: bool, at: Array, dark: Array) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(at)
	var cols := PackedColorArray()
	for a: float in dark:
		cols.append(Color(0, 0, 0, a))
	g.colors = cols
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
	tex.fill_from = from
	tex.fill_to = to
	var r := _full(TextureRect.new()) as TextureRect
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	return r


func _place_photo() -> void:
	var screen := get_viewport().get_visible_rect().size
	var px := Vector2(screen.x / view.z, 0.0)
	px.y = px.x * _photo.texture.get_height() / _photo.texture.get_width()
	_photo.size = px
	_photo.position = screen * Vector2(0.5, EYE_LINE) - Vector2(view.x, view.y) * px
	_ink.position = INK_AT.position * px
	_ink.size = INK_AT.size * px


func tick(_delta: float) -> void:
	_place_photo()


# Плавный проезд по снимку
func _glide(from: Vector3, to: Vector3, sec: float, ease_type: int = Tween.EASE_IN_OUT) -> void:
	if skipping:
		return
	if _view_tween and _view_tween.is_valid():
		_view_tween.kill()
	view = from
	_view_tween = create_tween()
	_view_tween.tween_property(self, "view", to, sec).set_trans(Tween.TRANS_SINE).set_ease(ease_type)


# Свет на снимке: 0 — темно
func _light(k: float, sec: float) -> void:
	if skipping:
		return
	create_tween().tween_property(_photo, "modulate", Color(k, k * 0.93, k * 0.84, 1.0), sec)


func _page(i: int) -> void:
	if skipping:
		return
	var hold: float = PAGES[i][1]
	_text.text = Subs.balance(PAGES[i][0], _text, 900.0)
	_glide(VIEW_FROM[i], VIEW_TO[i], hold + 2.4)
	_light(0.74, 1.2)
	var tw := create_tween()
	tw.tween_property(_text, "modulate:a", 1.0, 1.2)
	tw.tween_interval(hold)
	tw.tween_property(_text, "modulate:a", 0.0, 1.0)
	await wait(hold + 1.5)
	if i < PAGES.size() - 1:
		_light(0.0, 0.8)
	await wait(0.9)


# Ручкой по лицу: каждый кадр чернил гуще
func _scribble(frame: int, sound: String, db: float) -> void:
	if skipping:
		return
	var w := _ink_frame.atlas.get_width() / 4.0
	_ink_frame.region = Rect2(w * frame, 0, w, _ink_frame.atlas.get_height())
	_ink.visible = true
	if sound != "":
		sfx(sound, db)


func run() -> void:
	black(1.0)
	var wind := loop("amb_night_wind", -24.0, 3.0)
	var clock := loop("clock_tick", -30.0, 3.0)
	await wait(1.2)
	for i in PAGES.size():
		if i == 2:
			# — Езжай, брат. Учись. За отцом я сам присмотрю.
			_glide(VIEW_FROM[2], VIEW_TO[2], 5.5)
			_light(0.74, 0.9)
			await line("sam_go", "СЭМ", "Езжай, брат. Учись. За отцом я сам присмотрю.", 0.5)
			_light(0.0, 0.7)
			await wait(0.8)
			continue
		await _page(i)
	# Рассказ кончился, а снимок ещё на столе. Их четверо
	stop(clock, 0.1)
	await wait(0.9)
	var drone := loop("drone_family", -30.0, 0.2)
	fade(drone, -13.0, 2.6)
	_glide(view, VIEW_FACE, 2.5, Tween.EASE_IN)
	_light(0.92, 2.2)
	await wait(2.7)
	_scribble(0, "pen_stroke_1", -5.0)
	await wait(0.5)
	_scribble(1, "pen_stroke_2", -4.0)
	await wait(0.45)
	_scribble(2, "pen_scratch", -2.0)
	_glide(view, VIEW_FACE + Vector3(0.0, -0.02, -0.12), 1.2, Tween.EASE_OUT)
	await wait(0.42)
	_scribble(3, "", 0.0)
	await wait(0.85)
	_photo.visible = false
	_shade.visible = false
	stop(drone, 0.05)
	fade(wind, -55.0, 0.1)
	await wait(1.1)
	fade(wind, -24.0, 1.5)
	await card("ПРОШЛО ЧЕТЫРЕ ГОДА", "", 2.6, 1.2)
	stop(wind, 1.5)
	await wait(1.0)
