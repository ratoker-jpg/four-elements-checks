extends RefCounted
# Which build this is: build.json at the root of the game, written by scripts/coord/release_game.sh (brief 266).
# {"number":3,"date":"28.12.2026","releases":{"<id of a release in news.json>":3}}. A copy that was not released has none.
static func friend()->bool: return OS.has_feature("friend")
const HULLS=["wasp","hornet"]
const GUNS=["smoky","railgun"]
static func part(id:String)->bool: return id in HULLS or id in GUNS
static func available(q:Dictionary)->bool:
	return not friend() or (q.get("hull","wasp") in HULLS and q.get("gun","smoky") in GUNS and q.get("mod",0) in [0,1])

const FILE="res://build.json"
static var file=FILE                  # a check may put its own here
static var told=null

static func data()->Dictionary:
	if told==null:
		told={}
		var q=JSON.new()
		if FileAccess.file_exists(file) and q.parse(FileAccess.get_file_as_string(file))==OK and q.data is Dictionary: told=q.data
	return told
static func number(v)->int: return int(v) if v is float or v is int else 0
# the small line in the corner of the menu; empty where there is nothing to say
static func label()->String:
	var n=number(data().get("number"))
	if n<=0: return ""
	var date=data().get("date")
	return "сборка %d"%n+(" от "+date if date is String and date!="" else "")
# the build that first carried this release of "Что нового", 0 when unknown
static func of(release:String)->int:
	var list=data().get("releases")
	return number(list.get(release)) if list is Dictionary else 0
