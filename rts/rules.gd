extends RefCounted
# The one reader of rts/rules.json. RTS_RULES=file.json lays its numbers over it, key by key and deep: sections are
# merged, a number or a list is replaced. A key that rules.json does not have is an error, never silence, and then
# nothing of the file is taken. Without RTS_RULES this is the parsed rules.json and nothing else.
# A relative path is looked for in the folder of the game. botwar.gd refuses to play with a faulty file.
# The player may pick other rules for a match (the setup page, brief 411): choose("c") lays the numbers of PROFILES over
# rules.json the same way, choose("") takes them off again. RTS_RULES still goes on top. Whoever keeps numbers of the
# rules in a static variable is reset by rts/rules_mode.gd, which is what the game calls.
const FILE="res://rts/rules.json"
const PROFILES={"c":"res://rts/balance/profile_c.json"}
static var profile:=""       # "" the usual rules
static var all_:Dictionary
static var fault_:=""
static var used:={}          # {"file","data"} of the file laid over, empty without one; written into the result of a match

# A copy of its own every time, as each reader parsed the file for itself before.
static func all()->Dictionary:
	if all_.is_empty(): load_()
	return all_.duplicate(true)
static func fault()->String:
	if all_.is_empty(): load_()
	return fault_

static func choose(name:String):
	if name!="" and not PROFILES.has(name): name=""
	if name==profile: return
	profile=name
	all_={}
	fault_=""
	used={}

# The files are read again at the next ask: what lies over them (RTS_RULES) changed.
static func reread():
	all_={}
	fault_=""
	used={}

static func load_():
	all_=JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if profile!="":
		var numbers=JSON.parse_string(FileAccess.get_file_as_string(PROFILES[profile]))
		if not numbers is Dictionary: return refuse("правила %s: нет файла или в нём не объект JSON"%profile)
		var with_:=all_.duplicate(true)
		var wrong:=merge(with_,numbers,"")
		if wrong!="": return refuse("правила %s: %s"%[profile,wrong])
		all_=with_
		used={"file":PROFILES[profile],"data":numbers}
	var name:=OS.get_environment("RTS_RULES")
	if name=="": return
	var path:="res://"+name if name.is_relative_path() else name
	if not FileAccess.file_exists(path): return refuse("RTS_RULES: нет файла "+name)
	var over=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not over is Dictionary: return refuse("RTS_RULES: в файле %s не объект JSON"%name)
	var made:=all_.duplicate(true)
	var bad:=merge(made,over,"")
	if bad!="": return refuse("RTS_RULES %s: %s"%[name,bad])
	all_=made
	used={"file":name,"data":over}
static func refuse(words:String):
	fault_=words
	push_error(words)

# Returns "" or what is wrong. `into` is changed as far as it got.
static func merge(into:Dictionary,over:Dictionary,at:String)->String:
	for key in over:
		var where:=at+("." if at!="" else "")+str(key)
		if not into.has(key): return "незнакомый ключ "+where
		var old=into[key]
		var new=over[key]
		# the raw at a base may be one number or a number for every count of players
		if key=="home_stock" and (new is Dictionary or new is float or new is int): into[key]=new
		elif old is Dictionary and new is Dictionary:
			var bad:=merge(old,new,where)
			if bad!="": return bad
		elif typeof(old)!=typeof(new) and not ((old is float or old is int) and (new is float or new is int)):
			return "не тот вид значения у "+where
		else: into[key]=new
	return ""
