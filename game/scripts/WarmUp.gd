extends Node

# Пока игрок в меню, загружает в фоне то, без чего не строится ни одна глава: скрипты, модели
# и текстуры. Раньше это происходило на экране «ЗАГРУЗКА» и занимало больше половины времени.
# Ресурсы остаются в памяти, поэтому следующие главы тоже открываются быстрее.

const LIST := [
	"res://scenes/Main.tscn",
	"res://scenes/Player.tscn",
	"res://scenes/UI.tscn",
	"res://scenes/Enemy.tscn",
	"res://scripts/HighwayChapter.gd",
	"res://scripts/BasementChapter.gd",
	"res://scripts/HouseChapter3.gd",
	"res://scripts/HouseFurniture.gd",
	"res://scripts/ApartmentScene.gd",
	"res://scripts/PrologueApartment.gd",
	"res://scripts/CityStreetScene.gd",
	"res://scripts/cutscenes/StreetCar.gd",
	"res://scripts/CraneHouseMap.gd",
	"res://scripts/ForestWalk.gd",
	"res://scripts/cutscenes/CraneHouseSam.gd",
	"res://scripts/cutscenes/CraneHouseHearth.gd",
	"res://scripts/cutscenes/FinaleStation.gd",
	"res://scripts/GasStationDay.gd",
	"res://scenes/IntroCutscene.tscn",
]
const FOLDERS := [
	"res://assets/textures/player_character/baked",
	"res://assets/textures/surface",
	"res://assets/textures/house",
	"res://assets/textures/nature",
	"res://assets/textures/road",
]
# Обстановка карт: эти скрипты главы подключают уже по ходу постройки
const KITS := ["Apartment", "House", "Crane", "Father", "Forest", "Highway", "GasStation"]

static var kept: Array = []
static var ready_all := false

var _queue: Array = []
var _now := ""


static func start(host: Node) -> void:
	if not kept.is_empty() or ready_all:
		return
	var w: Node = load("res://scripts/WarmUp.gd").new()
	w.name = "WarmUp"
	w.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(w)


func _ready() -> void:
	_queue = LIST.duplicate()
	for f in ResourceLoader.list_directory("res://scripts"):
		if f.get_extension() == "gd" and KITS.any(func(k: String) -> bool: return f.begins_with(k)):
			_queue.append("res://scripts/" + f)
	for dir: String in FOLDERS:
		for f in ResourceLoader.list_directory(dir):
			if f.get_extension() in ["png", "jpg", "webp"]:
				_queue.append(dir + "/" + f)


# По одному: меню при этом не дёргается, а «Играть» ждёт самое большее один файл
func _process(_delta: float) -> void:
	if _now != "":
		var state := ResourceLoader.load_threaded_get_status(_now)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if state == ResourceLoader.THREAD_LOAD_LOADED:
			kept.append(ResourceLoader.load_threaded_get(_now))
		_now = ""
	while _now == "":
		if _queue.is_empty():
			ready_all = true
			queue_free()
			return
		var path: String = _queue.pop_front()
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_now = path
