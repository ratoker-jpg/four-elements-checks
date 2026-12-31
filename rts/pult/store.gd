extends RefCounted
# The files of the paint panel: the four ready greens of brief 197, the saved variants. A variant is a list with one entry in the very form that
# rts/tests/own_paint.gd takes (RTS_PAINT=data/pult/03.json), so nobody has to copy numbers by hand. The sheets and the shader it was made with are
# copied beside it once, by their sums: the temporary folders they come from are cleaned some day.
#   data/pult/03.json 03_close.jpg 03_usual.jpg      data/pult/files/<sum>/...
#   RTS_PULT_OUT: another folder (checks), then the line for the coordinator goes there too. RTS_PULT_SETS: another list of the sets.
const HULL="own_varyag2_m0"
const GUN="own_shkval_m0"
var home=""                        # D:/RTS-2026/
var folder=""
var inbox=""
var gun={}                         # {scene,id,sheet,parts} of the gun as it is in the game now
var sets={}                        # "A": {ok,why,sheet,green,flag}
const KEYS=["A","B","V","G"]
const LETTER={"A":"А","B":"Б","V":"В","G":"Г"}
const LISTS=["D:/Temp/rts/197/sets_AB.json","D:/Temp/rts/197/sets_VG.json"]

func _init():
	home=ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().get_base_dir()+"/"
	var out=OS.get_environment("RTS_PULT_OUT").replace("\\","/").trim_suffix("/")
	folder=(out if out else home+"data/pult")+"/"
	inbox=folder+"inbox.md" if out else home+"docs/inbox.md"
	if OS.has_environment("RTS_PULT_INBOX"): inbox=OS.get_environment("RTS_PULT_INBOX")      # a check in the real folder must not write in the name of the owner
	DirAccess.make_dir_recursive_absolute(folder+"files")

static func json(file:String): return JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
static func sum(files:Array)->String: return "".join(files.map(func(f): return FileAccess.get_md5(f))).md5_text().left(10)

# A copy of these files by their sum; "" when one of them is not there or is broken.
func keep(files:Array)->String:
	for f in files: if not FileAccess.file_exists(f): return ""
	var to=folder+"files/"+sum(files)+"/"
	if files.all(func(f): return FileAccess.file_exists(to+f.get_file()) and FileAccess.get_md5(to+f.get_file())==FileAccess.get_md5(f)): return to.trim_suffix("/")
	for f in files: if f.ends_with(".png") and Image.load_from_file(f)==null: return ""      # caught while it is being written
	DirAccess.make_dir_recursive_absolute(to)
	for f in files: if DirAccess.copy_absolute(f,to+f.get_file())!=OK: return ""
	return to.trim_suffix("/")

func load_all():
	var seen=json(folder+"files/seen.json")
	if not seen is Dictionary: seen={}
	load_gun(seen)
	var found={}
	for file in ([OS.get_environment("RTS_PULT_SETS")] if OS.has_environment("RTS_PULT_SETS") else LISTS):
		var book=json(file)
		if book is Dictionary and book.get("sets") is Dictionary: found.merge(book.sets)
	for k in KEYS:
		if seen.has(k) and seen[k].has("flag") and DirAccess.dir_exists_absolute(seen[k].sheet):      # what is in the project already is not asked from D:/Temp again; to renew a set take it out of seen.json
			sets[k]={"ok":true,"why":"","sheet":seen[k].sheet,"green":seen[k].green,"flag":seen[k].flag}
			continue
		var q=found.get(k,{})
		var s={"ok":false,"why":"набор ещё не готов","sheet":"","green":"","flag":""}
		if q.has("sheet"):
			var green=q.colours.green
			s.green=green if green is String else str(green.paint)
			if green is Dictionary: s.flag=str(green.get("flag",""))      # the lamps of an emerald tank are emerald too
			# the list lags behind when the paint is tuned: tank.gd is the last word
			var now=load("res://tank.gd").get_script_constant_map().get({"A":"GREEN_BUILDINGS","B":"GREEN_CLAY"}.get(k,""))
			if now is Color: s.green=now.to_html(false)
			s.sheet=keep([HULL,HULL+"_n",GUN,GUN+"_n"].map(func(n): return "%s/%s.png"%[q.sheet,n]))
			s.why="нет картинок этого набора"
		if s.sheet=="" and seen.has(k) and DirAccess.dir_exists_absolute(seen[k].sheet): s.merge(seen[k],true)      # the source is gone, the copy stays
		s.ok=s.sheet!="" and s.green!=""
		if s.ok: seen[k]={"sheet":s.sheet,"green":s.green,"flag":s.flag}
		sets[k]=s
		print("SHOT set ",k," ",s)
	var f=FileAccess.open(folder+"files/seen.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(seen,"\t"))

# The gun lives in another work copy so far (wt/owngun); once it is in this one, it is taken from here.
func load_gun(seen:Dictionary):
	for root in ["res://",home+"wt/owngun/"]:
		var scene=""
		for n in DirAccess.get_files_at(root+".godot/imported"): if n.begins_with(GUN+".glb-") and n.ends_with(".scn"): scene=root+".godot/imported/"+n
		var parts=root+"assets/models/turrets/"+GUN+".json"
		var sheet=root+"assets/textures/own/"+GUN
		if scene=="" : continue
		var to=keep([scene,parts,sheet+".png",sheet+"_n.png"].map(func(p): return ProjectSettings.globalize_path(p)))
		if to=="": continue
		gun={"scene":to+"/"+scene.get_file(),"id":GUN,"sheet":to,"parts":to+"/"+parts.get_file()}
		seen.gun=gun
		return
	if seen.has("gun") and FileAccess.file_exists(seen.gun.scene): gun=seen.gun

func next()->int:
	var most=0
	for n in DirAccess.get_files_at(folder):
		var head=n.get_basename().get_slice("_",0)
		if head.is_valid_int(): most=maxi(most,int(head))
	return most+1

# Returns "" or what went wrong, in words for the owner.
func save(n:int,v:Dictionary,pictures:Array,line:String)->String:
	var name="%02d"%n
	if OS.has_environment("RTS_PULT_OUT"): for q in pictures: q[1].save_png(folder+name+"_"+q[0]+".png")      # the checks compare without the noise of jpg
	for q in pictures: if q[1].save_jpg(folder+name+"_"+q[0]+".jpg",.96)!=OK: return "не записался снимок"
	var f=FileAccess.open(folder+name+".json",FileAccess.WRITE)
	if f==null: return "папка data\\pult не открылась"
	f.store_string(JSON.stringify([v],"\t",false,true))
	f.close()
	f=FileAccess.open(inbox,FileAccess.READ_WRITE if FileAccess.file_exists(inbox) else FileAccess.WRITE)
	if f==null: return "вариант записан, но координатору строка не дошла"
	var break_=false
	if f.get_length()>0:
		f.seek(f.get_length()-1)
		break_=f.get_8()!=10
	f.seek_end()
	f.store_string(("\n" if break_ else "")+line+"\n")
	return ""
