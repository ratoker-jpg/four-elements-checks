extends RefCounted
# Where a baked map lies: <map>.dat .key .scn and field_<map>.dat. Every copy of the game has a folder of its own, cache/. The
# work copies (.../wt/<name>) share one more beside them, .../cache_maps: there the mark of the land stands in the name, so
# branches with different land do not push each other out, and a new work copy finds everything ready.
#   A copy of its own with the right mark goes first; what is baked anew by a work copy goes to the common folder.
#   wt/next and the game of the player know only their own folder: that is what a release is made of (tools/maps_cache.py own).
# RTS_MAP_CACHE: another common folder, "own": none.
const Build=preload("res://rts/ui/build.gd")
static var OWN="user://cache/" if Build.friend() else "res://cache/"
static var common_=null
static func common()->String:
	if Build.friend(): return ""
	if common_==null:
		common_=OS.get_environment("RTS_MAP_CACHE").replace("\\","/")
		var here:=ProjectSettings.globalize_path("res://").trim_suffix("/")
		if common_=="" and here.get_base_dir().get_file()=="wt" and here.get_file()!="next": common_=here.get_base_dir().get_base_dir()+"/cache_maps"
		if common_=="own": common_=""
		if common_!="": common_=common_.trim_suffix("/")+"/"
	return common_
# The beginning of the names of a map's files.
static func box(file:String,mark:String)->String:
	var title:=file.get_file().get_basename()
	if common()=="" or (FileAccess.file_exists(OWN+title+".key") and FileAccess.get_file_as_string(OWN+title+".key")==mark): return OWN+title
	return common()+title+"."+mark.left(12)
# The ground to drive by of a match, "" without a common folder. `title` has the seats left empty in it, `key` all it depends on.
static func field(title:String,mark:String,key:String)->String:
	return "" if common()=="" else common()+"field_"+title+"."+mark.left(12)+"."+key.md5_text().left(8)+".dat"
static func ready(folder:String):
	if folder.begins_with(OWN):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OWN))
		if not FileAccess.file_exists(OWN+".gdignore"): FileAccess.open(OWN+".gdignore",FileAccess.WRITE)
	else: DirAccess.make_dir_recursive_absolute(common())
# A thing of the common folder was needed today: tools/maps_cache.py clean takes away what nobody has asked for in days.
static func used(file:String):
	if common()=="" or not file.begins_with(common()): return
	var sign_:=file+".used"
	if FileAccess.file_exists(sign_) and Time.get_unix_time_from_system()-FileAccess.get_modified_time(sign_)<43200.: return
	var f:=FileAccess.open(sign_,FileAccess.WRITE)
	if f: f.store_string("1")
# Two runs may bake the same at once: each writes aside, the first to be ready is the one that stays when the other's is being read.
static func settle(aside:String,file:String):
	var from:=ProjectSettings.globalize_path(aside)
	if DirAccess.rename_absolute(from,ProjectSettings.globalize_path(file))!=OK: DirAccess.remove_absolute(from)
