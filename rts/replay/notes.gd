extends RefCounted
# The owner's marks of a match, as the screen of a replay reads them (briefs 417). The marks themselves are written by the
# window of the developer of the test build; here only their folder and the small file of each that ties it to a replay.
# A build without that window has no marks and shows nothing.
const Journal=preload("res://rts/journal.gd")
const Tape=preload("res://rts/replay/tape.gd")
const FILE="повтор.json"

static func folder()->String:
	var set_:=OS.get_environment("RTS_MARKS")
	return set_ if set_!="" else Journal.beside().get_base_dir().path_join("метки")

# The marks made in the match of this replay, in time order: {ms, words, x, z, zoom}. The match is known by what the head of
# the replay says (map, dice, moment of the start), so a renamed file keeps its marks; by the name when the head was not
# written yet at the key.
static func of(path:String,head:Dictionary)->Array:
	var out:=[]
	var root:=folder()
	if not DirAccess.dir_exists_absolute(root): return out
	for dir in DirAccess.get_directories_at(root):
		var file:=root.path_join(dir).path_join(FILE)
		if not FileAccess.file_exists(file): continue
		var q=JSON.parse_string(FileAccess.get_file_as_string(file))
		if not q is Dictionary or not q.get("ms") is float: continue
		var date:=str(q.get("date",""))
		var same:bool=date==str(head.get("date","")) and str(q.get("map",""))==str(head.get("map","")) and str(q.get("seed",""))==str(head.get("seed","")) if date!="" else str(q.get("file",""))==path.get_file()
		if not same: continue
		out.append({"ms":maxf(0.,q.ms),"words":str(q.get("words","")).left(2000),"x":float(q.get("x",0.)),"z":float(q.get("z",0.)),"zoom":float(q.get("zoom",0.))})
	out.sort_custom(func(a,b): return a.ms<b.ms)
	return out
