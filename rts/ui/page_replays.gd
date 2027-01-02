extends RefCounted
# "Повторы" (briefs 413, 424): the replays of the folder and any file chosen by hand. A row: when or which match of the tournament,
# the map, who played, how long, who won (hidden until asked for). A bad file is refused with words and nothing else happens.
const Look=preload("res://rts/ui/skin.gd")
const Tape=preload("res://rts/replay/tape.gd")
const Viewer=preload("res://rts/replay/viewer.gd")
const Maps=preload("res://rts/maps.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const Thoughts=preload("res://rts/replay/minds.gd")
const Score=preload("res://rts/ui/score.gd")
const Paint=preload("res://rts/paint.gd")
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
		var e:={"path":path,"head":q.get("head",{}),"foot":q.get("foot",{}),"words":q.get("error",""),"time":FileAccess.get_modified_time(path),"name":n}
		if e.words=="": introduce(e)
		list.append(e)
	number()
	list.sort_custom(func(a,b): return a.time>b.time or a.time==b.time and a.name>b.name)

# Who played, as the board over the replay will call them, each in its colour of the list; and of which matches it is.
static func introduce(e:Dictionary):
	var h:Dictionary=e.head
	e.cup=h.who=="турнир" or e.name.begins_with("турнир_")
	e.mine=h.who=="ты" or e.name.begins_with(Tape.AUTO)
	var got:=Entrants.played(h.sides,Thoughts.who(e.path))
	var lamps:={}
	for p in got.plates: lamps[p.place]=Paint.lamp_of(p.colour)
	var inks:=Paint.readable(h.sides.map(func(q): return q.faction),lamps)
	e.names=Score.who_plays(h.sides,got.plates)
	for n in h.sides.size(): e.names[n].ink=(inks.get(h.sides[n].faction,Look.COATS[h.sides[n].faction]) as Color).lerp(Color.WHITE,.25)
	e.round=got.round if e.cup else 0
	var number:String=e.name.trim_prefix("турнир_").get_slice("_",0)
	e.number=number.to_int() if e.name.begins_with("турнир_") and number.is_valid_int() else 0
	e.match=0
# The matches of a round follow one another: the first of them in the folder is the first.
static func number():
	var first:={}
	for e in list: if e.get("round",0)>0 and e.number>0: first[e.round]=mini(first.get(e.round,e.number),e.number)
	for e in list: if e.get("round",0)>0 and e.number>0: e.match=e.number-first[e.round]+1

static func title(id:String)->String:
	var q:=Maps.info(id)
	return str(q.get("name",q.get("title",id)))

# What the chosen tab shows: numbers of rows of the list.
static func chosen(p)->Array:
	var of:String=p.shell.options.replays_of
	return range(list.size()).filter(func(i): return of=="all" or list[i].get("cup" if of=="cup" else "mine",false))

# [when, which match it was]
static func when(e:Dictionary)->Array:
	var date:=str(e.head.date).left(16)
	var day:="%s.%s, %s"%[date.substr(8,2),date.substr(5,2),date.substr(11,5)] if date.length()==16 else date
	if e.round>0: return ["Раунд %d%s"%[e.round,", матч %d"%e.match if e.match>0 else ""],day]
	return [day,"Турнир: тренировка" if e.cup else ("Твоя партия" if e.head.who=="ты" else "Боты")]
static func length_of(e:Dictionary)->String: return "%d:%02d"%[int(e.foot.length)/60,int(e.foot.length)%60] if e.foot else "—"
# [words, team or -1]
static func result(e:Dictionary)->Array:
	if not e.foot: return ["Запись оборвана",-1]
	var w:int=e.foot.winner
	return ["Победа: "+e.names[w].short,w] if w>=0 and w<e.names.size() else ["Без победителя",-1]

static func draw(p):
	p.backdrop(.3)
	var wide:=1500.
	var x:float=(p.units.x-wide)*.5
	p.say("Повторы",x,96,52,Look.TXT,800)
	var tabs:=[["all","Все",110.],["cup","Турнир",140.],["mine","Мои",110.]]
	var tx:=x+290.
	for t in tabs:
		p.option(Rect2(tx,72,t[2],50),"replaylist:"+t[0],t[1],p.shell.options.replays_of==t[0],19)
		tx+=t[2]+10.
	var told:bool=p.shell.options.replays_told
	p.option(Rect2(x+wide-250,72,250,50),"replaytold","Показать итоги",told,19)
	p.slab(Rect2(x-28,150,wide+56,ROWS*74+92),24.,Look.own(),.1,.12)
	var cols:=[0.,250.,460.,1090.,1190.]
	for i in 5: p.say(["Когда","Карта","Кто играл","Длина","Итог"][i],x+cols[i]+20,188,16,Look.DIM,700)
	var shown:=chosen(p)
	if shown.is_empty(): p.say("Повторов пока нет: твоя следующая партия запишется сама." if list.is_empty() else "Таких повторов нет, загляни во «Все».",x+20,262,22,Look.TXT,600)
	page_=clampi(page_,0,maxi(0,(shown.size()-1)/ROWS))
	var from:=page_*ROWS
	for k in range(from,mini(shown.size(),from+ROWS)):
		var e:Dictionary=list[shown[k]]
		var id:="replay:%d"%shown[k]
		var r:=Rect2(x,214+(k-from)*74.,wide,66)
		var b:Rect2=p.button_face(r,p.CARD,id,false,e.words!="")
		var mid:=b.get_center().y
		if e.words!="":
			p.say(e.name,b.position.x+20,mid,19,Look.TXT,500,0.,420.)
			p.say(e.words,b.position.x+cols[2]+20,mid,19,Look.DIM,600,0.,900.)
		else:
			var at:=when(e)
			p.say(at[0],b.position.x+20,mid-10,19,Look.TXT,800 if e.round>0 else 600,0.,216.)
			p.say(at[1],b.position.x+20,mid+14,14,Look.DIM,500,0.,216.)
			p.say(title(e.head.map),b.position.x+cols[1]+20,mid,18,Look.DIM,600,0.,186.)
			sides(p,e,b.position.x+cols[2]+20,mid,cols[3]-cols[2]-30.)
			p.say(length_of(e),b.position.x+cols[3]+20,mid,18,Look.DIM,600)
			# who won would spoil the watching: only when asked for, or under the mouse
			var won:=result(e)
			if told or p.hot==id: p.say(won[0],b.position.x+cols[4]+20,mid,19,e.names[won[1]].ink if won[1]>=0 else Look.DIM,700,0.,wide-cols[4]-40.)
			else: p.say("скрыт, наведи мышь",b.position.x+cols[4]+20,mid,16,Look.OFF,500)
		p.zone(r,id,"","",func(_e): p.act(id))
	var y:=150.+ROWS*74+92+34
	p.button(Rect2(x-28,y,240,60),"back","Назад",19)
	p.button(Rect2(x+232,y,280,60),"replayfile","Открыть файл",19)
	p.option(Rect2(x+532,y,280,60),"replayfolder","Папка повторов",false,19)
	if shown.size()>ROWS:
		p.say("%d из %d"%[page_+1,(shown.size()-1)/ROWS+1],x+wide-250,y+30,18,Look.DIM,600,1.)
		p.option(Rect2(x+wide-220,y,100,60),"replaypage:-1","‹",false,24)
		p.option(Rect2(x+wide-110,y,100,60),"replaypage:1","›",false,24)
	p.say(said,x,y+96,19,Look.TXT,700,0.,wide)

# "Opus, версия 2 против Astra, версия 2", with the emblems, each in its colour; four of them get half the size.
static func sides(p,e:Dictionary,x:float,mid:float,room:float):
	var n:int=e.names.size()
	var two:=n==2
	var size_:=19. if two else 15.
	var pic:=30. if two else 20.
	var between:float=p.width(" против ",16,500)+14. if two else 14.
	var total:=0.
	for q in e.names: total+=p.width(full(q),size_,700)+(pic+8. if q.emblem else 0.)
	total+=between*(n-1)
	# too long together: everybody gets less
	var k:=minf(1.,(room-between*(n-1))/maxf(1.,total-between*(n-1)))
	for i in n:
		var q:Dictionary=e.names[i]
		if q.emblem:
			p.picture(q.emblem,Rect2(x,mid-pic*.5,pic,pic))
			x+=pic+8.
		x+=p.say(full(q),x,mid,size_,q.ink,700,0.,p.width(full(q),size_,700)*k+1.)
		if i==n-1: break
		if two: p.say("против",x+between*.5,mid,16,Look.DIM,500,.5)
		x+=between
# Two of one level are told apart by the colour, as on the board.
static func full(q:Dictionary)->String: return q.name if q.short==q.name or q.emblem or q.name.begins_with(q.short) else "%s (%s)"%[q.name,q.short.to_lower()]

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
		"replaypage": page_=clampi(page_+int(q[1]),0,maxi(0,(chosen(p).size()-1)/ROWS))
		"replaylist":
			p.shell.options.replays_of=q[1]
			p.shell.options.save()
			page_=0
		"replaytold":
			p.shell.options.replays_told=not p.shell.options.replays_told
			p.shell.options.save()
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
