extends RefCounted

# Сохранение по главам: в начале каждой главы игра запоминает, докуда дошёл игрок.
# «Продолжить» в меню и «Начать заново» в паузе открывают начало этой главы.
# Вещи и подсказки внутри глав свои; через главы проходит только то, что в kept.

const PATH := "user://save.cfg"
const MAIN := "res://scenes/Main.tscn"
const HIGHWAY := "res://scenes/Шоссе.json"

# clock: который час в начале главы (телефон). За городом связи нет, поэтому
# позвонить в полицию из дома отца нельзя. night: уже за полночь, воскресенье.
const ORDER := ["flat", "street", "ch1", "ch2", "ch3", "ch3b", "ch4", "ch5", "finale"]
const CHAPTERS := {
	"flat":   {"title": "ПРОЛОГ",  "name": "ТРЕТЬЯ НЕДЕЛЯ", "map": "res://scenes/Квартира.json", "clock": "18:40",
		"tip": "Телефон всегда с собой: [P]."},
	"street": {"title": "ПРОЛОГ",  "name": "НОЧНАЯ ДОРОГА", "map": "res://scenes/Улица.json", "clock": "20:15", "tip": ""},
	"ch1":    {"title": "ГЛАВА 1", "name": "ДОМ ОТЦА", "map": HIGHWAY, "clock": "23:36", "far": true,
		"tip": "Бег слышно по всему дому. Шаг — почти нет."},
	"ch2":    {"title": "ГЛАВА 2", "name": "ПОДВАЛ", "map": HIGHWAY, "clock": "01:12", "far": true, "night": true,
		"tip": "Оно зовёт чужими голосами. Не отвечай."},
	"ch3":    {"title": "ГЛАВА 3", "name": "КОРОБКА", "map": HIGHWAY, "clock": "02:38", "far": true, "night": true,
		"tip": "Дверь можно приоткрыть тихо: колесо мыши."},
	"ch3b":   {"title": "ГЛАВА 3", "name": "БЕГСТВО", "map": HIGHWAY, "clock": "03:17", "far": true, "night": true,
		"tip": "Оно слышит шаги. Замри, пока оно рядом."},
	"ch4":    {"title": "ГЛАВА 4", "name": "ДОМ КРЕЙНА", "map": "res://scenes/Лесная_тропа.json", "clock": "03:51", "far": true, "night": true,
		"tip": "Белые метки на стволах оставил отец. Они ведут к дому."},
	"ch5":    {"title": "ГЛАВА 5", "name": "ОЧАГ", "map": "res://scenes/Лесная_тропа.json", "clock": "04:32", "far": true, "night": true,
		"tip": "Ему нужно одно: чтобы ты ответил."},
	"finale": {"title": "ФИНАЛ",   "name": "ЗАПРАВКА", "map": "res://scenes/Заправка.json", "clock": "08:20", "night": true, "tip": ""},
}

const ENTRIES := ["ch3b", "ch5"]

# Концовки: уехал, обернулся, ответил голосам. Какие уже видел игрок, помнит отдельный файл:
# новая игра и финал его не стирают
const ENDINGS := ["away", "turned", "family"]

# Глава 3 идёт на той же карте сразу после подвала: подвал готовится, но не проигрывается
static var skip_basement := false
# Точка внутри карты («ch3b» — бегство из дома, «ch5» — у очага): её скрипт сам забирает и стирает
static var entry := ""
# Глава, которая идёт сейчас (для «Начать заново»)
static var playing := ""
# Что Итан унёс с собой и о чём вспомнят позже («photo» — снимок из куртки в лесу)
static var kept: Array = []


static func keep(thing: String) -> void:
	if thing not in kept:
		kept.append(thing)
		_write(playing)


static func drop(thing: String) -> void:
	if thing in kept:
		kept.erase(thing)
		_write(playing)


# Проверки из scratch/ пишут в свой файл и не трогают сохранение игрока
static func _path() -> String:
	for a in OS.get_cmdline_args():
		if a.begins_with("res://scratch/"):
			return "user://save_test_%d.cfg" % OS.get_process_id()
	return PATH


# Какая глава начинается на этой карте. Пустая строка — карта не из истории.
static func chapter_of(map_path: String, in_basement: bool) -> String:
	if entry != "" and CHAPTERS[entry]["map"] == map_path:
		return entry
	if map_path == HIGHWAY:
		if not in_basement:
			return "ch1"
		return "ch3" if skip_basement else "ch2"
	for id in ORDER:
		if CHAPTERS[id]["map"] == map_path:
			return id
	return ""


# Титр на время загрузки: глава, её название и одна подсказка
static func loading_card(map_path: String, in_basement: bool) -> Dictionary:
	var id := chapter_of(map_path, in_basement)
	if id == "":
		return {}
	var ch: Dictionary = CHAPTERS[id]
	return {"title": ch["title"], "name": ch["name"], "tip": GameManager.key_names(ch["tip"])}


static func reach(id: String) -> void:
	playing = id
	if not CHAPTERS.has(id):
		return
	var ch: Dictionary = CHAPTERS[id]
	Phone.start_clock(ch["clock"])
	Phone.has_signal = not ch.has("far")
	Phone.date_text = "Воскресенье" if ch.has("night") else "Суббота"
	if id == ORDER[0]:
		kept.clear()
	_write(id)


static func _write(id: String) -> void:
	if not CHAPTERS.has(id):
		return
	var cfg := ConfigFile.new()
	cfg.set_value("game", "chapter", id)
	cfg.set_value("game", "kept", kept)
	cfg.save(_path())


static func saved() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(_path()) != OK:
		return ""
	var id := str(cfg.get_value("game", "chapter", ""))
	return id if CHAPTERS.has(id) else ""


static func title(id: String) -> String:
	return "%s. %s" % [CHAPTERS[id]["title"], CHAPTERS[id]["name"]] if CHAPTERS.has(id) else ""


# Игра пройдена: продолжать больше нечего
static func clear() -> void:
	playing = ""
	if FileAccess.file_exists(_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path()))


static func endings() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(_path().replace("save", "endings")) != OK:
		return []
	return Array(cfg.get_value("game", "endings", [])).filter(func(e): return e in ENDINGS)


static func add_ending(id: String) -> void:
	var seen := endings()
	if id not in ENDINGS or id in seen:
		return
	seen.append(id)
	var cfg := ConfigFile.new()
	cfg.set_value("game", "endings", seen)
	cfg.save(_path().replace("save", "endings"))


static func open(id: String) -> void:
	if not CHAPTERS.has(id):
		return
	var cfg := ConfigFile.new()
	kept = Array(cfg.get_value("game", "kept", [])) if cfg.load(_path()) == OK else []
	GameManager.reset_state()
	GameManager.active_map_path = CHAPTERS[id]["map"]
	GameManager.intro_cutscene_played = id not in ["flat", "street"]
	GameManager.intro_epilogue = false
	GameManager.wake_in_basement = id in ["ch2", "ch3", "ch3b"]
	skip_basement = id in ["ch3", "ch3b"]
	entry = id if id in ENTRIES else ""
	GameManager.change_scene_fast(MAIN)


# «Начать заново»: главу, а не всю карту. Истина — если это карта из истории.
static func restart() -> bool:
	if not CHAPTERS.has(playing) or GameManager.active_map_path != CHAPTERS[playing]["map"]:
		return false
	open(playing)
	return true
