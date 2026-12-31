extends RefCounted
# What the player has earned, kept between runs: user://4elements_profile.json. A torn write must not cost the trophies:
# the new file is written beside, read back, and only then takes the place; the previous one stays as .bak. A file that does
# not add up is set aside as .broken and the .bak is taken.
const FILE="user://4elements_profile.json"
const PLACES=10
const TANKS=100
# id, name, what it takes
const TROPHIES=[
	["crest_cyan","Герб голубых","Победа за голубых"],
	["crest_green","Герб зелёных","Победа за зелёных"],
	["crest_yellow","Герб жёлтых","Победа за жёлтых"],
	["crest_purple","Герб фиолетовых","Победа за фиолетовых"],
	["barrel","Ствол врага","Победа над средним ботом или сильнее"],
	["tracks","Гусеницы","Уничтожить 100 танков"],
	["plate","Плита со штабом","Победа без единого потерянного здания"],
	["crossed","Скрещённые стволы","Победа одному против двоих"],
	["lamp","Прожектор","Победа ночью"]]
var file=FILE
var saving=true
var wins={"cyan":0,"green":0,"yellow":0,"purple":0}
var matches=0
var killed=0
var got=[]                    # ids of the trophies, in the order they came
var shelf=[]                  # PLACES names, "" for an empty place
var fresh=[]                  # earned and not yet looked at
var lessons=[]                # ids of the lessons of the training that are done, rts/tutorial
var asked=false               # "Показать, как играть?" has been answered
var news=""                   # the newest release of "Что нового" the player has opened, ui/news.gd

func _init():
	shelf.resize(PLACES)
	shelf.fill("")

func data()->Dictionary: return {"version":1,"wins":wins,"matches":matches,"killed":killed,"got":got,"shelf":shelf,"fresh":fresh,"news":news,"lessons":lessons,"asked":asked}
static func seal(body:String)->String: return body.sha256_text()
# The dictionary in the file, or null when the file is torn or touched.
static func read(path:String):
	if not FileAccess.file_exists(path): return null
	var text=FileAccess.get_file_as_string(path)
	var cut=text.find("\n")
	if cut<0 or text.left(cut)!=seal(text.substr(cut+1)): return null
	var q=JSON.new()
	if q.parse(text.substr(cut+1))!=OK or not q.data is Dictionary: return null
	return q.data
func load_file()->String:
	var from="new"
	var q=read(file)
	if q!=null: from="file"
	else:
		if FileAccess.file_exists(file): DirAccess.rename_absolute(ProjectSettings.globalize_path(file),ProjectSettings.globalize_path(file+".broken"))
		q=read(file+".bak")
		if q!=null: from="bak"
	if q==null: return from
	take(q)
	if from=="bak": save()
	return from
# Only what makes sense is taken over, whatever the file says.
func take(q:Dictionary):
	var ids=TROPHIES.map(func(t): return t[0])
	if q.get("wins") is Dictionary: for f in wins: wins[f]=maxi(0,int(q.wins.get(f,0)))
	matches=maxi(0,int(q.get("matches",0)))
	killed=maxi(0,int(q.get("killed",0)))
	news=q.news if q.get("news") is String else ""
	lessons=q.lessons.filter(func(t): return t is String) if q.get("lessons") is Array else []
	asked=q.get("asked",false)==true
	got=[]
	if q.get("got") is Array: for t in q.got: if t in ids and not t in got: got.append(t)
	fresh=[]
	if q.get("fresh") is Array: for t in q.fresh: if t in got and not t in fresh: fresh.append(t)
	shelf.fill("")
	if q.get("shelf") is Array: for i in mini(PLACES,q.shelf.size()): if q.shelf[i] in got and not q.shelf[i] in shelf: shelf[i]=q.shelf[i]
func save()->bool:
	if not saving: return false
	var body=JSON.stringify(data())
	var next=file+".new"
	var f=FileAccess.open(next,FileAccess.WRITE)
	if f==null: return false
	f.store_string(seal(body)+"\n"+body)
	f.close()
	if read(next)==null: return false
	var way=func(p): return ProjectSettings.globalize_path(p)
	if read(file)!=null: DirAccess.copy_absolute(way.call(file),way.call(file+".bak"))
	return DirAccess.rename_absolute(way.call(next),way.call(file))==OK

# After a match. q: {won, faction, levels:[of the bots], rivals, mates, night, lost_buildings, killed}. Returns what is new.
func record(q:Dictionary)->Array:
	matches+=1
	killed+=int(q.get("killed",0))
	var now=[]
	if killed>=TANKS: now.append("tracks")
	if q.won:
		wins[q.faction]+=1
		now.append("crest_"+q.faction)
		if q.get("levels",[]).any(func(l): return l in ["medium","hard"]): now.append("barrel")
		if int(q.get("lost_buildings",1))==0: now.append("plate")
		if int(q.get("rivals",1))==2 and int(q.get("mates",0))==0: now.append("crossed")
		if q.get("night",false): now.append("lamp")
	now=now.filter(func(t): return not t in got)
	for t in now:
		got.append(t)
		fresh.append(t)
		var i=shelf.find("")
		if i>=0: shelf[i]=t
	save()
	return now
# Hang it on a place; what hung there comes off, and it leaves its old place. The same again takes it down.
func hang(t:String,place:int):
	if not t in got or place<0 or place>=PLACES: return
	var was=shelf.find(t)
	if was==place: shelf[place]=""
	else:
		if was>=0: shelf[was]=shelf[place]
		shelf[place]=t
	save()
func learned(id:String):
	if id in lessons: return
	lessons.append(id)
	save()
func seen():
	if fresh.is_empty(): return
	fresh.clear()
	save()
static func title(t:String)->String:
	for q in TROPHIES: if q[0]==t: return q[1]
	return ""
