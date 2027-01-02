extends RefCounted
# "Повторы" (brief 413): the replays of the folder and any file chosen by hand. A row: when, the map, the sides, how long,
# who won, whose match it was. A bad file is refused with words and nothing else happens.
const Look=preload("res://rts/ui/skin.gd")
const Tape=preload("res://rts/replay/tape.gd")
const Viewer=preload("res://rts/replay/viewer.gd")
const Maps=preload("res://rts/maps.gd")
const ROWS=8
static var list:=[]            # {path, head, foot, words}
static var page_:=0
static var said:=""

# Read anew every time the page is opened.
static func look()->void:
	list=[]
	page_=0
	said=""
	if not DirAccess.dir_exists_absolute(Tape.DIR): return
	for n in DirAccess.get_files_at(Tape.DIR):
		if not n.ends_with(".r4e"): continue
		var path:String=Tape.DIR.path_join(n)
		var q:=Tape.read(path,true)
		list.append({"path":path,"head":q.get("head",{}),"foot":q.get("foot",{}),"words":q.get("error",""),"time":FileAccess.get_modified_time(path),"name":n})
	list.sort_custom(func(a,b): return a.time>b.time)

static func title(id:String)->String:
	var q:=Maps.info(id)
	return str(q.get("name",q.get("title",id)))

static func line_of(e:Dictionary)->Array:
	if e.words!="": return [e.name,e.words,"","",""]
	var h:Dictionary=e.head
	var sides:String=" · ".join(h.sides.map(func(q): return Look.TITLES[q.faction]))
	var long:="—"
	var won:="не дописана"
	if e.foot:
		long="%d:%02d"%[int(e.foot.length)/60,int(e.foot.length)%60]
		var w:int=e.foot.winner
		won="победили "+Look.TITLES[h.sides[w].faction].to_lower() if w>=0 and w<h.sides.size() else "без победителя"
	var mark:="моя партия" if h.who=="ты" else "боты"
	if h.rules=="c": mark+=", Профиль C"
	return [str(h.date).left(16),title(h.map),sides,long,won+"  ·  "+mark]

static func draw(p):
	p.backdrop(.3)
	var wide:=1500.
	var x:float=(p.units.x-wide)*.5
	p.say("Повторы",x,108,52,Look.TXT,800)
	p.slab(Rect2(x-28,150,wide+56,ROWS*74+92),24.,Look.own(),.1,.12)
	var cols:=[0.,250.,560.,960.,1090.]
	for i in 5: p.say(["Когда","Карта","Фракции","Длина","Кто победил"][i],x+cols[i]+20,188,16,Look.DIM,700)
	if list.is_empty(): p.say("Повторов пока нет: твоя следующая партия запишется сама.",x+20,262,22,Look.TXT,600)
	var from:=page_*ROWS
	for k in range(from,mini(list.size(),from+ROWS)):
		var id:="replay:%d"%k
		var r:=Rect2(x,214+(k-from)*74.,wide,66)
		var b:Rect2=p.button_face(r,p.CARD,id,false,list[k].words!="")
		var words:=line_of(list[k])
		for i in 5: p.say(words[i],b.position.x+cols[i]+20,b.get_center().y,19,Look.TXT if i<3 else Look.DIM,700 if i==1 else 500,0.,(cols[i+1]-cols[i] if i<4 else wide-cols[4])-24.)
		p.zone(r,id,"","",func(_e): p.act(id))
	var y:=150.+ROWS*74+92+34
	p.button(Rect2(x-28,y,240,60),"back","Назад",19)
	p.button(Rect2(x+232,y,280,60),"replayfile","Открыть файл",19)
	p.option(Rect2(x+532,y,280,60),"replayfolder","Папка повторов",false,19)
	if list.size()>ROWS:
		p.option(Rect2(x+wide-220,y,100,60),"replaypage:-1","‹",false,24)
		p.option(Rect2(x+wide-110,y,100,60),"replaypage:1","›",false,24)
	p.say(said,x,y+96,19,Look.TXT,700,0.,wide)

static func open(p,path:String):
	var got:=Viewer.read(path)
	if got[0]!="":
		said=got[0]
		p.queue_redraw()
		return
	p.shell.watch_replay(got[1])

static func act(p,q:PackedStringArray):
	match q[0]:
		"replay":
			var k:=int(q[1])
			if k>=0 and k<list.size(): open(p,list[k].path)
		"replaypage": page_=clampi(page_+int(q[1]),0,maxi(0,(list.size()-1)/ROWS))
		"replayfolder":
			DirAccess.make_dir_recursive_absolute(Tape.DIR)
			if DisplayServer.get_name()!="headless": OS.shell_open(ProjectSettings.globalize_path(Tape.DIR))
		"replayfile":
			var pick:=FileDialog.new()
			pick.file_mode=FileDialog.FILE_MODE_OPEN_FILE
			pick.access=FileDialog.ACCESS_FILESYSTEM
			pick.use_native_dialog=true
			pick.filters=PackedStringArray(["*.r4e ; Повторы"])
			pick.title="Открыть повтор"
			p.shell.add_child(pick)
			pick.file_selected.connect(func(path):
				open(p,path)
				pick.queue_free())
			pick.canceled.connect(pick.queue_free)
			pick.popup_centered(Vector2i(900,600))
	p.queue_redraw()
