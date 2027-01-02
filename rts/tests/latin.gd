extends RefCounted
# Latin words where the player reads Russian. Allowed: levels M0-M3 and T1-T3, FSR and the names of the keys.
const KEYS=["Esc","Del","Tab","Shift","Ctrl","Alt","Backspace","Enter","FSR"]
static var word=RegEx.create_from_string("[A-Za-zА-Яа-яЁё0-9_]+")
static var letter=RegEx.create_from_string("[A-Za-z]")
static var fine=RegEx.create_from_string("^(M[0-3]?|T[1-3]?|F[0-9]+|[A-Z])$")
static var russian=RegEx.create_from_string("[А-Яа-яЁё]")
static var literal=RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
static var holes=RegEx.create_from_string("\\{[a-z_]+\\}|%[-+0-9.*]*[a-z]|\\\\[nt]")

static func foreign(text:String)->Array:
	var out=[]
	for m in word.search_all(text):
		var w=m.get_string()
		if letter.search(w) and not w in KEYS and not fine.search(w): out.append(w)
	return out

# Every Russian sentence of the code and of the data files, also those that are seldom on the screen.
# rts/pult is a service panel of our own paint work (--script rts/pult/pult.gd), the game never loads it: its words name files and
# switches. used_by_game() keeps that true.
const SERVICE=["tests","film","tools","pult"]
static func files(folder:="res://rts")->Array:
	var out=[]
	for d in DirAccess.get_directories_at(folder):
		if not d in SERVICE: out+=files(folder+"/"+d)
	for f in DirAccess.get_files_at(folder): if f.get_extension() in ["gd","json"]: out.append(folder+"/"+f)
	return out
static func source()->Array:
	var bad=[]
	for path in files()+["res://maps/index.json"]:
		var n=0
		for line in FileAccess.get_file_as_string(path).split("\n"):
			n+=1
			if line.strip_edges().begins_with("#"): continue
			for m in literal.search_all(line):
				var s=m.get_string(1)
				if not russian.search(s): continue
				var words=foreign(holes.sub(s," ",true))
				if words: bad.append("%s:%d %s"%[path.trim_prefix("res://"),n,", ".join(words)])
	return bad
# Files of the game that load the service panel: it would then be a part of the game and its words the player's.
static func used_by_game()->Array:
	return files().filter(func(path): return "res://rts/pult/" in FileAccess.get_file_as_string(path))
