extends Cutscene

# ТИТРЫ. Идут после финала (FinaleStation.gd) и из главного меню; Esc пропускает, как в любой кат-сцене.
#   secret: false — рассвет, птицы, ветер.
#   secret: true  — игрок обернулся: вместо рассвета за спиной копыта, и они всё ближе.
#                   Последним на экране остаётся правило, которое он нарушил.
# Кто что делал, записано в docs/tasks.md.

const SaveGame := preload("res://scripts/SaveGame.gd")
const ROLES := [
	["СЮЖЕТ, МОДЕЛИ, КАРТЫ", "Куро"],
	["ГЕЙМПЛЕЙ ГЛАВ 2 И 3", "thebekshdet"],
	["КАТ-СЦЕНЫ, ГЛАВА 4, ФИНАЛ", "Jan-ky"],
	["ЗВУК, ГЛАВА 5", "Bekasyl"],
]
const ENGINE := "Игра сделана на Godot Engine, лицензия MIT: godotengine.org/license\n© 2014–2026 Godot Engine contributors, © 2007–2014 Juan Linietsky, Ariel Manzur"
const GREY := Color(0.6, 0.64, 0.72)
const WHITE := Color(0.9, 0.91, 0.93)

var _rows: VBoxContainer


func build() -> void:
	set_env(Color.BLACK, Color.BLACK, 0.0)
	_rows = _full(VBoxContainer.new()) as VBoxContainer
	_rows.alignment = BoxContainer.ALIGNMENT_CENTER
	_rows.add_theme_constant_override("separation", 6)
	_ui.add_child(_rows)


func run() -> void:
	var secret: bool = args.get("secret", false)
	black(1.0)
	if secret:
		loop("amb_night_wind", -20.0, 2.0)
		_follow()
	else:
		loop("amb_dawn", -12.0, 3.0)
	await wait(1.2)
	await card("ESCAPE IN SKINWALKER", "ИГРА КОМАНДЫ DYBKB", 2.6, 1.0)
	await _team()
	await _small(ENGINE, 3.4)
	if secret:
		await _rule()
		return
	var found := SaveGame.endings().size()
	await card("СПАСИБО ЗА ИГРУ", "КОНЦОВОК НАЙДЕНО: %d ИЗ %d" % [found, SaveGame.ENDINGS.size()] if found > 0 else "", 2.8, 1.0)
	silence(1.2)
	await wait(1.2)


# Роли появляются одна за другой и гаснут вместе
func _team() -> void:
	if skipping:
		return
	_rows.modulate.a = 1.0
	for r: Array in ROLES:
		var pair := VBoxContainer.new()
		pair.add_theme_constant_override("separation", 0)
		pair.custom_minimum_size.y = 90.0
		pair.add_child(_label(r[0], 18, GREY, 3))
		pair.add_child(_label(r[1], 30, WHITE, 2))
		pair.modulate.a = 0.0
		_rows.add_child(pair)
	for pair in _rows.get_children():
		tween_prop(pair, "modulate:a", 1.0, 0.8)
		await wait(0.9)
	await wait(3.0)
	tween_prop(_rows, "modulate:a", 0.0, 1.0)
	await wait(1.1)
	_clear_rows()


func _small(text: String, hold: float) -> void:
	if skipping:
		return
	var l := _label(text, 18, GREY, 1)
	_rows.add_child(l)
	_rows.modulate.a = 0.0
	tween_prop(_rows, "modulate:a", 1.0, 0.8)
	await wait(0.8 + hold)
	tween_prop(_rows, "modulate:a", 0.0, 0.8)
	await wait(0.9)
	_clear_rows()


func _clear_rows() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()


# Идёт следом: шаг размеренный, звук за спиной и всё ближе. Последний шаг — перед самым дыханием (_rule)
func _follow() -> void:
	await wait(4.0)
	await hooves("hoof_ground", 14, 1.12, -26.0, -7.0, Vector3(1.2, 0.0, 17.0), Vector3(0.35, 0.0, 1.5))


# Третье правило бабушки. Дышит уже над ухом
func _rule() -> void:
	if skipping:
		return
	silence(1.5)
	var l := _label("Почувствуешь, что кто-то идёт следом, —\nне оборачивайся.", 27, WHITE, 1)
	_rows.add_child(l)
	_rows.modulate.a = 0.0
	tween_prop(_rows, "modulate:a", 1.0, 1.0)
	await wait(1.6)
	sfx("creature_breath", -3.0, 0.9, Vector3(0.3, 1.7, 0.5), 3.0)
	await wait(2.9)
	_rows.modulate.a = 0.0
	sfx("freeze_hit", -8.0)
	await wait(0.9)
