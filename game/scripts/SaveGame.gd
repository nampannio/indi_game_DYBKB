extends RefCounted

# Сохранение по главам: в начале каждой главы игра запоминает, докуда дошёл игрок.
# «Продолжить» в меню и «Начать заново» в паузе открывают начало этой главы.
# Вещи и подсказки внутри глав свои, между главами переносить нечего.

const PATH := "user://save.cfg"
const MAIN := "res://scenes/Main.tscn"
const HIGHWAY := "res://scenes/Шоссе.json"

const ORDER := ["flat", "street", "ch1", "ch2", "ch3", "ch4", "finale"]
const CHAPTERS := {
	"flat":   {"title": "ПРОЛОГ",  "map": "res://scenes/Квартира.json"},
	"street": {"title": "УЛИЦА",   "map": "res://scenes/Улица.json"},
	"ch1":    {"title": "ГЛАВА 1", "map": HIGHWAY},
	"ch2":    {"title": "ГЛАВА 2", "map": HIGHWAY},
	"ch3":    {"title": "ГЛАВА 3", "map": HIGHWAY},
	"ch4":    {"title": "ГЛАВА 4", "map": "res://scenes/Лесная_тропа.json"},
	"finale": {"title": "ФИНАЛ",   "map": "res://scenes/Заправка.json"},
}

# Глава 3 идёт на той же карте сразу после подвала: подвал готовится, но не проигрывается
static var skip_basement := false
# Глава, которая идёт сейчас (для «Начать заново»)
static var playing := ""


# Проверки из scratch/ пишут в свой файл и не трогают сохранение игрока
static func _path() -> String:
	for a in OS.get_cmdline_args():
		if a.begins_with("res://scratch/"):
			return "user://save_test_%d.cfg" % OS.get_process_id()
	return PATH


# Какая глава начинается на этой карте. Пустая строка — карта не из истории.
static func chapter_of(map_path: String, in_basement: bool) -> String:
	if map_path == HIGHWAY:
		if not in_basement:
			return "ch1"
		return "ch3" if skip_basement else "ch2"
	for id in ORDER:
		if CHAPTERS[id]["map"] == map_path:
			return id
	return ""


static func reach(id: String) -> void:
	playing = id
	if not CHAPTERS.has(id):
		return
	var cfg := ConfigFile.new()
	cfg.set_value("game", "chapter", id)
	cfg.save(_path())


static func saved() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(_path()) != OK:
		return ""
	var id := str(cfg.get_value("game", "chapter", ""))
	return id if CHAPTERS.has(id) else ""


static func title(id: String) -> String:
	return str(CHAPTERS[id]["title"]) if CHAPTERS.has(id) else ""


# Игра пройдена: продолжать больше нечего
static func clear() -> void:
	playing = ""
	if FileAccess.file_exists(_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path()))


static func open(id: String) -> void:
	if not CHAPTERS.has(id):
		return
	GameManager.reset_state()
	GameManager.active_map_path = CHAPTERS[id]["map"]
	GameManager.intro_cutscene_played = id not in ["flat", "street"]
	GameManager.intro_epilogue = false
	GameManager.wake_in_basement = id in ["ch2", "ch3"]
	skip_basement = id == "ch3"
	GameManager.change_scene_fast(MAIN)


# «Начать заново»: главу, а не всю карту. Истина — если это карта из истории.
static func restart() -> bool:
	if not CHAPTERS.has(playing) or GameManager.active_map_path != CHAPTERS[playing]["map"]:
		return false
	open(playing)
	return true
