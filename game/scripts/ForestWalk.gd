extends "res://scripts/StoryChapter.gd"

# Глава 4, дорога через лес (ставит Main на карте «Лесная тропа», сам лес — ForestTrail).
# По пути к дому Крейна одно за другим сбываются все три правила бабушки с заправки:
#   до ручья   — кто-то идёт следом: не оборачивайся;
#   за ручьём  — из леса зовёт голос Сэма, между елями качается луч: не отзывайся;
#   у поляны   — на тропе стоит чёрный олень: не останавливайся.
# Нарушил — темнота, это правило голосом бабушки, и Итан снова у последней белой метки:
# лес водит его кругами. С каждым разом условия мягче.
# Между ними находки: ботинок Сэма, куртка мужа бабушки, разбитый фонарик, страница дневника.
#
# Навигации в лесу нет, поэтому существо идёт прямо по линии тропы, без своего ИИ.

enum Stage { CALM, FOLLOW, STREAM, VOICE, QUIET, DEER, AFTER }

const SaveGame := preload("res://scripts/SaveGame.gd")
const Trail := preload("res://scripts/ForestTrail.gd")
const PhotoView := preload("res://scripts/PhotoView.gd")
const ENEMY_SCENE := "res://scenes/Enemy.tscn"
const INTRO := "res://assets/audio/intro/"

const RULES := {
	1: "Увидишь на дороге чёрного оленя — не останавливайся.",
	2: "Позовут по имени из леса — не отзывайся.",
	3: "Почувствуешь, что кто-то идёт следом, — не оборачивайся.",
}

# Метры от начала тропы
const FOLLOW_FROM := 24.0
const FOLLOW_TO := 97.0
const CIRCLES_AT := 117.0
const VOICE_FROM := 149.0
const VOICE_TO := 165.0
const DEER_FROM := 169.5
const DEER_AT := 188.0
const HOUSE_AT := 194.0          # поляна: здесь лес отпускает в любом случае
const AFTER_MARK := 5.0          # после поимки событие начинается через столько метров от метки

const GAP_FAR := 14.0
const GAP_NEAR := 4.2
const GAP_BREATH := 2.3          # столько остаётся, если долго стоять
const STAND_LIMIT := 6.5
const STRIDE := 1.75
const VIEW_ANGLE := 48.0         # дальше этого угла от середины экрана его не видно
const LOOK_FIRST := 1.25
const LOOK_LIMIT := 0.85
const LOOK_MORE := 0.3

const LIGHT_SIDE := 11.5
const LIGHT_NEAR := 6.0
const DEER_GRACE := 2.8
const DEER_STOP := 1.2
const DEER_MORE := 0.45
const DEER_TURNS := 12.0         # здесь моргает свет, и вместо оленя стоит оно само
const DEER_GONE := 5.6

const T_WALK := "Иди по белым меткам к дому Крейна"
const T_FOLLOW := "Не оборачивайся. Иди по меткам"
const T_VOICE := "Не отзывайся. Иди дальше"
const T_DEER := "Не останавливайся"

const PHOTO := "На снимке мальчик лет девяти сидит на велосипеде. За ним вывеска «ЗАПРАВКА».\n\nНа обороте карандашом, крупно, как пишут те, кто пишет редко:\n\n«Томми. Последнее лето.\nЕсли это правда ты, сынок, я иду»."

var stage: int = Stage.CALM
var fails := 0
var trail: Node3D

var enemy: CharacterBody3D
var deer: Node3D
var _haze: Node3D                # лунная дымка за фигурой, чтобы читался силуэт
var _from := FOLLOW_FROM         # с какого метра начинается следующее событие
var _line: Array = []
var _acc: Array = []
var _length := 0.0
var _s := 0.0
var _mark_s: Array = []

var _wind: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _prompt: Label
var _run := 0                    # после поимки старая очередь звуков молчит
var _t := 0.0

var _tail := 0.0                 # где на тропе идёт то, что сзади
var _step_left := STRIDE
var _hoof := 0
var _look := 0.0
var _looked := false
var _stand := 0.0
var _whispered := false
var _circled := false

var _lamp: Node3D
var _lamp_light: SpotLight3D
var _lamp_beam: MeshInstance3D
var _lamp_at := Vector3.ZERO
var _call := 0
var _heard := false              # правило второй раз не повторяем
var _seen_flashlight := false

var _idle := 0.0
var _turned := false
var _dark := 0.0                 # столько ещё не видно ничего: свет моргнул
var _best := 0.0                 # как близко игрок уже подошёл к оленю


func _ready() -> void:
	name = "ForestWalk"
	_build_ui()
	_prompt = _make_prompt()
	_measure()
	set_physics_process(false)
	_begin.call_deferred()


func _begin() -> void:
	while not is_instance_valid(GameManager.player_ref) or not GameManager.player_ref.is_inside_tree():
		await get_tree().process_frame
	_player = GameManager.player_ref
	var house := get_parent().get_node_or_null("CraneHouseMap")
	while house and trail == null:
		trail = house.get_node_or_null("ForestTrail")
		await get_tree().process_frame
	SaveGame.drop("photo")
	Phone.add_note("Три правила", "Старуха на заправке взяла с меня слово.\n\n%s\n\n%s\n\n%s" % [RULES[1], RULES[2], RULES[3]])
	GameManager.is_godmode = true
	_build_sounds()
	_build_finds()
	_build_creature()
	_build_lamp()
	await get_tree().create_timer(1.6, false).timeout
	set_physics_process(true)
	_say("Белые метки. Папа ходил здесь ночью.", 2.8)


# Задачи леса: дальше их продолжает CraneHouseSam («Войди в дом» …)
func mission_steps() -> Array:
	return [
		{"text": T_WALK, "done": func(): return stage >= Stage.FOLLOW},
		{"text": T_FOLLOW, "done": func(): return stage >= Stage.STREAM},
		{"text": T_WALK, "done": func(): return stage >= Stage.VOICE},
		{"text": T_VOICE, "done": func(): return stage >= Stage.QUIET},
		{"text": T_WALK, "done": func(): return stage >= Stage.DEER},
		{"text": T_DEER, "done": func(): return stage >= Stage.AFTER},
	]


# ─── Тропа: метры от начала ─────────────────────────────────

func _measure() -> void:
	var pts: Array = Trail.samples()
	for i in range(pts.size() - 1, -1, -1):
		_line.append(pts[i])
	_acc = [0.0]
	for i in range(1, _line.size()):
		_acc.append(_acc[i - 1] + (_line[i] as Vector2).distance_to(_line[i - 1]))
	_length = _acc[-1]


func along(at: Vector3) -> float:
	var q := Vector2(at.x, at.z)
	var best := 1e9
	var found := 0.0
	for i in range(_line.size() - 1):
		var a: Vector2 = _line[i]
		var b: Vector2 = _line[i + 1]
		var k := clampf((q - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		var d := q.distance_squared_to(a.lerp(b, k))
		if d < best:
			best = d
			found = float(_acc[i]) + k * a.distance_to(b)
	return found


func point(s: float) -> Vector3:
	s = clampf(s, 0.0, _length)
	for i in range(_line.size() - 1):
		if float(_acc[i + 1]) >= s:
			var k := (s - float(_acc[i])) / (float(_acc[i + 1]) - float(_acc[i]))
			var p: Vector2 = (_line[i] as Vector2).lerp(_line[i + 1], k)
			return Vector3(p.x, 0.0, p.y)
	var end: Vector2 = _line[-1]
	return Vector3(end.x, 0.0, end.y)


func ahead(s: float) -> Vector3:
	return (point(s + 1.5) - point(s - 1.5)).normalized()


# Последняя метка, мимо которой Итан уже прошёл
func _last_mark(s: float) -> float:
	var at := 2.0
	for m: float in _mark_s:
		if m < s:
			at = maxf(at, m)
	return at


# Видит ли игрок эту точку: угол от середины экрана, без учёта деревьев
func _sees(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var to := at - cam.global_position
	var look := -cam.global_basis.z
	return rad_to_deg(Vector2(look.x, look.z).angle_to(Vector2(to.x, to.z))) > -VIEW_ANGLE \
		and rad_to_deg(Vector2(look.x, look.z).angle_to(Vector2(to.x, to.z))) < VIEW_ANGLE


func _later(seconds: float, what: Callable) -> void:
	var id := _run
	get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if id == _run and is_instance_valid(self) and is_inside_tree():
			what.call())


# ─── Подготовка ─────────────────────────────────────────────

func _build_sounds() -> void:
	# Дремотная музыка общей карты в лесу не нужна: только ветер, сверчки и тишина
	for n in ["OutdoorAmbient", "Ambient"]:
		var p := get_parent().get_node_or_null(n) as AudioStreamPlayer
		if p:
			p.stop()
	_wind = _loop(CUT + "amb_night_wind.wav", -40.0)
	_crickets = _loop(INTRO + "crickets.wav", -40.0)
	_swell(_wind, -13.0, 2.0)
	_swell(_crickets, -15.0, 2.5)


# Сверчки замолкают, когда оно рядом
func _hush(on: bool) -> void:
	_swell(_crickets, -60.0 if on else -15.0, 0.7 if on else 4.0)
	_swell(_wind, -19.0 if on else -13.0, 1.2)


func _build_creature() -> void:
	enemy = load(ENEMY_SCENE).instantiate()
	enemy.name = "ForestSkinwalker"
	enemy.set_meta("scripted", true)
	get_parent().add_child(enemy)
	enemy.set("_silent", true)          # копыта по земле звучат отсюда
	GameManager.enemy_ref = enemy
	for shape in enemy.find_children("*", "CollisionShape3D", true, false):
		(shape as CollisionShape3D).disabled = true
	deer = CutsceneKit.deer(self, 2.75)
	_haze = CutsceneKit.haze(self, Vector2(15.0, 7.5), 0.8)
	_park()


func _park() -> void:
	enemy.set_physics_process(false)
	enemy.visible = false
	enemy.velocity = Vector3.ZERO
	enemy.global_position = Vector3(177.0, -30.0, 23.0)
	deer.visible = false
	_haze.visible = false


# Двигает существо без ИИ: походка берётся от скорости
func _puppet(at: Vector3, face: Vector3, speed: float, state: int, delta: float) -> void:
	enemy.visible = true
	enemy.global_position = at
	enemy.rotation.y = atan2(at.x - face.x, at.z - face.z)
	enemy.velocity = (face - at).normalized() * speed
	enemy.set("state", state)
	enemy.set("creepy_timer", 99.0)
	enemy.set("anim_t", float(enemy.get("anim_t")) + delta)
	enemy.call("_animate", delta)


func _build_lamp() -> void:
	var s := (VOICE_FROM + VOICE_TO) * 0.5 + 2.0
	var dir := ahead(s)
	_lamp_at = point(s) + Vector3(-dir.z, 0.0, dir.x) * LIGHT_SIDE + Vector3(0, 1.25, 0)
	_lamp = Node3D.new()
	add_child(_lamp)
	_lamp.global_position = _lamp_at
	_lamp_light = SpotLight3D.new()
	_lamp_light.light_color = Color(1.0, 0.9, 0.7)
	_lamp_light.light_energy = 5.0
	_lamp_light.spot_range = 17.0
	_lamp_light.spot_angle = 24.0
	_lamp.add_child(_lamp_light)
	_lamp_beam = CutsceneKit.light_shaft(_lamp, Vector3.ZERO, Vector3(0, 0, -9.0), 2.6, Color(0.95, 0.8, 0.55, 0.3))
	# Стекло фонарика: яркая точка между стволами
	var dot := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.055
	ball.height = 0.11
	dot.mesh = ball
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.albedo_color = Color(2.6, 2.3, 1.7)
	dot.material_override = glass
	_lamp.add_child(dot)
	_lamp.visible = false


# ─── Находки ────────────────────────────────────────────────

func _build_finds() -> void:
	if trail == null:
		return
	var marks: Array = trail.get("marks")
	for m: Dictionary in marks:
		_mark_s.append(along(m["pos"]))
	var things: Dictionary = trail.get("finds")
	_spot("boot", Vector3(trail.get("boot")) + Vector3(0, 0.12, 0), Vector3(0.5, 0.45, 0.5), "Осмотреть ботинок", _on_boot)
	_spot("flashlight", Vector3(trail.get("flashlight")) + Vector3(0, 0.08, 0), Vector3(0.5, 0.35, 0.5), "Осмотреть фонарик", _on_flashlight)
	_spot("jacket", trail.get("jacket"), Vector3(0.7, 1.0, 0.7), "Осмотреть куртку", _on_jacket)
	_spot("page", trail.get("page"), Vector3(0.45, 0.5, 0.45), "Прочитать страницу", _on_page)
	for key: String in things:
		_outline(key, things[key])


func _on_boot() -> void:
	_drop_spot("boot")
	_say("Ботинок Сэма. Шнурок завязан… Он его не снимал.", 3.2)


func _on_flashlight() -> void:
	_drop_spot("flashlight")
	_seen_flashlight = true
	_say("Фонарик Сэма. Стекло вдребезги, лампа разбита.", 3.0)



func _on_jacket() -> void:
	_drop_spot("jacket")
	_say("Куртка заправщика. «Уолтер»… Это её муж. В кармане что-то есть.", 3.6)
	await get_tree().create_timer(3.2, false).timeout
	if _busy or modal_open or not is_inside_tree():
		_spot("jacket", trail.get("jacket"), Vector3(0.7, 1.0, 0.7), "Проверить карман", _on_pocket)
		_outline("jacket", (trail.get("finds") as Dictionary).get("jacket"))
		return
	_on_pocket()


func _on_pocket() -> void:
	_drop_spot("jacket")
	_play(SFX + "bag_item_select.wav", -8.0)
	_show_paper("Фотография из кармана", PHOTO, func() -> void:
		SaveGame.keep("photo")
		Phone.add_note("Фотография из куртки", PHOTO)
		PhotoView.open(self, PhotoView.HOUSE + "photo_tommy.png", 3.8)
		_say("Он пошёл на голос сына. Фото отдам ей. Если выйду отсюда.", 3.6))


func _on_page() -> void:
	_play(INTRO + "map_paper.wav", -6.0)
	Phone.add_note("Страница дневника Сэма", Trail.DIARY)
	_show_paper("Страница из дневника, прибита к ели", Trail.DIARY, func() -> void:
		_say("Он знал и всё равно ответил. Прости, Сэм. Я иду за тобой.", 3.4))


# ─── Кадр ───────────────────────────────────────────────────

func _process(_delta: float) -> void:
	if modal_open:
		GameManager.is_backpack_open = true
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _physics_process(delta: float) -> void:
	if _busy or modal_open or not is_instance_valid(_player) or _player.get("is_in_cutscene") == true:
		return
	_s = along(_player.global_position)
	_t += delta
	if stage != Stage.AFTER and _s >= HOUSE_AT:
		_arrive()
		return
	match stage:
		Stage.CALM:
			if _s >= _from:
				_start_follow()
		Stage.FOLLOW:
			_follow(delta)
		Stage.STREAM:
			if _s >= _from:
				_start_voice()
			elif _s >= CIRCLES_AT and not _circled:
				_circled = true
				_circle_around()
		Stage.VOICE:
			_voice(delta)
		Stage.QUIET:
			if _s >= _from:
				_start_deer()
		Stage.DEER:
			_deer(delta)



# Вышел на поляну в обход событий: лес замолкает, в доме уже другая глава
func _arrive() -> void:
	stage = Stage.AFTER
	_run += 1
	_hide_prompt()
	_lamp.visible = false
	_park()
	_hush(false)
	GameManager.enemy_ref = null


func _speed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


func _hoof_at(at: Vector3, db: float) -> void:
	_hoof = _hoof % 4 + 1
	_play_at(CUT + "hoof_ground_%d.wav" % _hoof, db, at + Vector3(0, 0.1, 0))


# ─── Правило 3: кто-то идёт следом ──────────────────────────

func _start_follow() -> void:
	stage = Stage.FOLLOW
	_t = 0.0
	_look = 0.0
	_stand = 0.0
	_tail = maxf(0.0, _s - GAP_FAR)
	_step_left = STRIDE
	_hush(true)
	_play_at(INTRO + "twig_snap.wav", 2.0, point(_tail) + Vector3(0, 0.3, 0))
	if fails == 0:
		_later(2.6, func() -> void: _say("Шаги. Сзади.", 1.8))
		_later(5.0, func() -> void:
			_play(CUT + "voice/grandma_rule_3.wav", -9.0)
			_say_as("БАБУШКА", RULES[3], 4.3))


func _follow(delta: float) -> void:
	if _s >= FOLLOW_TO:
		_lost_it()
		return
	var body := point(_tail) + Vector3(0, 1.5, 0)
	var seen := _t > 1.0 and _sees(body)
	var gap := _s - _tail
	if seen:
		_stare(delta)
		if _busy:
			return
	else:
		_look = maxf(0.0, _look - delta * 0.6)
	# Стоишь — подходит вплотную и дышит в затылок, но само не тронет
	_stand = _stand + delta if _speed() < 0.6 else maxf(0.0, _stand - delta * 3.0)
	var part := clampf((_s - _from) / (FOLLOW_TO - _from), 0.0, 1.0)
	var want := lerpf(GAP_FAR, GAP_NEAR, sqrt(part))
	if _stand > STAND_LIMIT:
		want = GAP_BREATH
		if not _whispered:
			_whisper()
	elif not _whispered and part > 0.52:
		_whisper()
	var pace := 0.0
	if not seen and gap > want:
		pace = minf((gap - want) * 1.5, _speed() + 2.4)
		pace = maxf(pace, 0.9)
		_tail += minf(pace * delta, gap - want)
		_step_left -= pace * delta
		if _step_left <= 0.0:
			_step_left += STRIDE
			_hoof_at(point(_tail), lerpf(4.0, -3.0, clampf((gap - GAP_BREATH) / 11.0, 0.0, 1.0)))
	_puppet(point(_tail), Vector3(_player.global_position.x, 0, _player.global_position.z), pace, 0, delta)
	if seen:
		CutsceneKit.face_haze(_haze, enemy.global_position, _player.global_position)
	else:
		_haze.visible = false      # иначе свет сзади выдал бы его раньше времени
	# Пятится прямо в него
	if gap < 1.35:
		_caught(3)


# Обернулся и видит: оно замерло посреди тропы
func _stare(delta: float) -> void:
	if _look <= 0.0:
		VHSOverlay.glitch(0.85)
		_play(CUT + "freeze_hit.wav", -7.0)
	_look += delta
	var limit := (LOOK_LIMIT if _looked else LOOK_FIRST) + LOOK_MORE * fails
	if _look > limit:
		_looked = true
		_caught(3)
	elif _look > limit * 0.55 and fmod(_look, 0.16) < delta:
		VHSOverlay.glitch(0.6)


func _whisper() -> void:
	_whispered = true
	var at := _player.global_position - ahead(_s) * 1.1 + Vector3(0, 1.65, 0)
	_play_at(INTRO + "whisper_behind.wav", 3.0, at)
	_say_as("ШЁПОТ ЗА СПИНОЙ", "Итан… обернись. Посмотри на меня.", 3.2)
	var id := _run
	get_tree().create_timer(11.0, false).timeout.connect(func() -> void:
		if id == _run and is_instance_valid(self) and stage == Stage.FOLLOW:
			_whispered = false)


func _lost_it() -> void:
	stage = Stage.STREAM
	_run += 1
	_from = VOICE_FROM
	_t = 0.0
	_hoof_at(point(_tail), 1.0)
	_park()
	_later(2.2, func() -> void: _say("Тихо. За ручей оно не пошло… Или обходит.", 3.0))
	_later(4.5, func() -> void: _hush(false))


# После ручья копыта проходят стороной, по чаще: оно обошло и ждёт впереди
func _circle_around() -> void:
	for k in range(7):
		_later(0.44 * k, func() -> void:
			var s := _s + 4.0 + 3.2 * k
			var dir := ahead(s)
			_hoof_at(point(s) + Vector3(dir.z, 0.0, -dir.x) * 12.0, 1.0 - 0.9 * k))


# ─── Правило 2: голос из леса ───────────────────────────────

const CALLS := [
	["res://assets/audio/intro/voice_call.wav", "ГОЛОС ИЗ ЛЕСА", "Итан!.. Итан, я здесь!", 2.8],
	["res://assets/audio/cutscenes/voice/mimic_sam_where.wav", "ГОЛОС СЭМА", "Итан?.. Итан, куда ты ушёл?..", 2.8],
	["res://assets/audio/cutscenes/voice/sam_ethan_weak.wav", "ГОЛОС СЭМА", "Итан.", 1.6],
]


func _start_voice() -> void:
	stage = Stage.VOICE
	_t = 0.0
	_call = 0
	_hush(true)
	_lamp.visible = true
	_lamp.global_position = _lamp_at
	_later(0.7, _call_out)
	_later(4.0, func() -> void: _pulse_prompt(_prompt, 40))
	if fails == 0 or not _heard:
		_heard = true
		_later(4.4, func() -> void:
			_play(CUT + "voice/grandma_rule_2.wav", -9.0)
			_say_as("БАБУШКА", RULES[2], 3.8))
		_later(8.8, func() -> void:
			if _seen_flashlight:
				_say("(про себя) Его фонарик разбит. Чей тогда свет?", 3.0)
			else:
				_say("(про себя) Сэм… Нет. Не отвечать.", 2.6))



func _call_out() -> void:
	var c: Array = CALLS[_call % CALLS.size()]
	_call += 1
	_play_at(c[0], 7.0, _lamp.global_position)
	_say_as(c[1], c[2], c[3])
	_later(7.5, func() -> void:
		if stage == Stage.VOICE:
			_call_out())


func _voice(delta: float) -> void:
	var p := _player.global_position
	# Луч шарит между елями и каждый раз возвращается к тропе
	var to := p - _lamp.global_position
	var yaw := atan2(-to.x, -to.z) + 0.55 * sin(_t * 0.9) * (0.35 + 0.65 * absf(sin(_t * 0.31)))
	_lamp.rotation = Vector3(-0.06 + 0.07 * sin(_t * 1.7), yaw, 0.0)
	_lamp.global_position = _lamp_at + Vector3(0.12 * sin(_t * 1.1), 0.05 * sin(_t * 2.2), 0.0)
	_lamp_light.light_energy = 5.0 if fmod(_t, 5.3) > 0.12 else 1.0
	if Vector2(to.x, to.z).length() < LIGHT_NEAR:
		_caught(2)
	elif _s >= VOICE_TO:
		_passed_voice()


func _passed_voice() -> void:
	stage = Stage.QUIET
	_run += 1
	_from = DEER_FROM + 2.0
	_hide_prompt()
	_lamp.visible = false
	_play(CUT + "silence_drop.wav", -8.0)
	_play_at(MONSTER + "monster_mimic.wav", 2.0, _lamp_at)
	_say_as("ГОЛОС ИЗ ЛЕСА", "(бормочет) …я здесь… Итан… здесь… куда ты ушёл…", 3.0)


func _hide_prompt() -> void:
	if is_instance_valid(_prompt):
		_prompt.visible = false


func _input(event: InputEvent) -> void:
	if not modal_open and not _busy and _prompt.visible and stage == Stage.VOICE and is_answer(event):
		get_viewport().set_input_as_handled()
		_caught(2, true)
		return
	super(event)


# ─── Правило 1: чёрный олень ────────────────────────────────

func _start_deer() -> void:
	stage = Stage.DEER
	_t = 0.0
	_idle = 0.0
	_turned = false
	_best = 99.0
	_hush(true)
	_blink(0.3)
	_play(CUT + "freeze_hit.wav", -4.0)
	deer.visible = true
	deer.global_position = point(DEER_AT)
	_face(deer, _player.global_position)
	_later(0.9, func() -> void:
		_play(CUT + "voice/grandma_rule_1.wav", -7.0)
		_say_as("БАБУШКА", RULES[1], 4.4))


# Модель оленя смотрит вдоль +Z
func _face(n: Node3D, at: Vector3) -> void:
	n.rotation.y = atan2(at.x - n.global_position.x, at.z - n.global_position.z)


func _deer(delta: float) -> void:
	var at := point(DEER_AT)
	var p := _player.global_position
	var far := Vector2(at.x - p.x, at.z - p.z).length()
	if _dark <= 0.0:
		CutsceneKit.face_haze(_haze, at, p)
	_dark -= delta
	if not _turned:
		_face(deer, p)
		if far < DEER_TURNS:
			# Свет моргнул — на том же месте стоит оно само, во весь рост
			_turned = true
			_blink(0.34)
			_play(CUT + "body_shift.wav", 0.0)
			deer.visible = false
			_haze.visible = false
			_dark = 0.3
			VHSOverlay.glitch(0.9)
	if _turned:
		_puppet(at, Vector3(p.x, 0, p.z), 0.0, 0, delta)
	if far < DEER_GONE:
		_deer_leaves()
		return
	# Идти нужно на него: стоять и пятиться нельзя
	if far < _best - 0.02:
		_best = far
		_idle = maxf(0.0, _idle - delta * 2.0)
	elif _t > DEER_GRACE:
		_idle += delta
		if _idle > (DEER_STOP + DEER_MORE * fails) * 0.5 and fmod(_idle, 0.3) < delta:
			VHSOverlay.glitch(0.55)
	if _idle > DEER_STOP + DEER_MORE * fails:
		_caught(1)


func _deer_leaves() -> void:
	stage = Stage.AFTER
	_run += 1
	_blink(1.15)
	_play(CUT + "silence_drop.wav", -6.0)
	_play_at(CUT + "creature_breath.wav", 4.0, _player.global_position + ahead(_s) * 1.0 + Vector3(0, 1.9, 0))
	_park()
	# Галоп мимо, с обеих сторон сразу, и назад по тропе
	for k in range(8):
		_later(0.12 + 0.13 * k, func() -> void:
			_hoof_at(point(_s + 4.0 - 2.6 * k) + Vector3(0.6 if k % 2 else -0.6, 0, 0), 5.0 - 0.7 * k))
	_later(2.6, func() -> void: _say("Прошёл. Я прошёл мимо него.", 2.6))
	_later(4.0, func() -> void: _hush(false))
	GameManager.enemy_ref = null


# Свет телефона гаснет на время
func _blink(seconds: float) -> void:
	if _player.get("flashlight_on") != true:
		return
	_player.set("flashlight_on", false)
	get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if is_instance_valid(_player) and GameManager.has_flashlight and GameManager.flashlight_out:
			_player.set("flashlight_on", true))


# ─── Нарушил правило ────────────────────────────────────────

func _caught(rule: int, answered := false) -> void:
	if _busy:
		return
	_busy = true
	_run += 1
	_hide_prompt()
	_player.set("is_in_cutscene", true)
	_player.velocity = Vector3.ZERO
	if answered:
		_say("Сэм?! СЭМ!", 1.6)
		await _wait(1.5)
	match rule:
		3:
			await _rush(0.42)
		2:
			await _lamp_rush(0.5)
		1:
			await _rush(0.5)
	var scare := SkinwalkerScare.new()
	add_child(scare)
	await scare.finished
	_black.color.a = 1.0
	scare.queue_free()
	_lamp.visible = false
	_park()
	await _wait(0.5)
	_play(CUT + "voice/grandma_rule_%d.wav" % rule, -1.0)
	_say_as("БАБУШКА", RULES[rule], 4.4)
	await _wait(4.7)
	fails += 1
	_back_to_mark()
	_player.set("is_in_cutscene", false)
	await _fade(0.0, 1.3)
	_busy = false
	if fails == 1:
		_say("Та же метка… Я здесь уже проходил.", 2.8)
	elif fails == 2:
		_say("Опять она. Лес водит кругами, пока не сделаешь как надо.", 3.4)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


# Оно бросается с того места, где стоит
func _rush(seconds: float) -> void:
	var from := enemy.global_position
	if stage == Stage.DEER and not _turned:
		from = deer.global_position
		deer.visible = false
	var to := _player.global_position
	to.y = 0.0
	_play(CUT + "creature_lunge.wav", 2.0)
	VHSOverlay.glitch(1.0)
	if _player.has_method("apply_cough_camera_trauma"):
		_player.call("apply_cough_camera_trauma", seconds + 0.2, 0.05)
	var reach := from.distance_to(to)
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		var delta := get_physics_process_delta_time()
		t += delta
		var k := pow(minf(1.0, t / seconds), 1.6)
		_puppet(from.lerp(to, k * maxf(0.0, 1.0 - 1.3 / maxf(reach, 1.4))), to, maxf(8.0, reach / seconds), 3, delta)
		CutsceneKit.face_haze(_haze, enemy.global_position, to)


# Фонарик летит навстречу без единого звука шагов
func _lamp_rush(seconds: float) -> void:
	var from := _lamp.global_position
	var to := _player.global_position + Vector3(0, 1.5, 0)
	_play(CUT + "silence_drop.wav", -2.0)
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
		_lamp.global_position = from.lerp(to, pow(minf(1.0, t / seconds), 2.0) * 0.92)
		_lamp.look_at(to + Vector3(0.001, 0, 0), Vector3.UP)
	_lamp.visible = false


func _back_to_mark() -> void:
	var s := _last_mark(_s)
	var at := point(s + 0.6)
	var dir := ahead(s + 0.6)
	_player.global_position = at + Vector3(0, 0.12, 0)
	_player.velocity = Vector3.ZERO
	_player.rotation.y = atan2(-dir.x, -dir.z)
	(_player.get("head") as Node3D).rotation.x = 0.0
	if _player.get("flashlight_on") != true and GameManager.has_flashlight and GameManager.flashlight_out:
		_player.set("flashlight_on", true)
	_whispered = false
	match stage:
		Stage.FOLLOW:
			stage = Stage.CALM
			_from = maxf(FOLLOW_FROM, s + AFTER_MARK)
		Stage.VOICE:
			stage = Stage.STREAM
			_from = VOICE_FROM
		Stage.DEER:
			stage = Stage.QUIET
			_from = DEER_FROM
	_s = s
	_hush(false)
	for t in get_tree().root.find_children("*", "MissionTracker", true, false):
		(t as MissionTracker).back_to(T_WALK)
