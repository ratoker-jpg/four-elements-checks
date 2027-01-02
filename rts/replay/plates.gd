extends "res://rts/ui/pane.gd"
# The plates of the screen of a replay that tell about the match (brief 424): what a fight cost, what stood at a moment of the
# chart, the best tanks and the camera that follows one, what is being made. viewer.gd stands on it and says when each is drawn.
const Deck=preload("res://rts/replay/deck.gd")
const Film=preload("res://rts/replay/film.gd")
const Story=preload("res://rts/replay/story.gd")
const Graph=preload("res://rts/replay/graph.gd")
const Score=preload("res://rts/ui/score.gd")
const Study=preload("res://rts/ui/study.gd")
const Names=preload("res://rts/names.gd")
const MAP=250.                 # the side of the small map in the corner
const DARK=Color(.35,.55,.62)
var shell
var film:Film
var deck:Deck
var story:Story                # the numbers of the match, second by second
var score:Score
var names:=[]                  # team -> {name, sub, short, emblem}
var map_picture:Texture2D
var boxes:={}

func k()->float: return shell.screens.k()
func act(_id:String): pass
static func clock_words(ms:float)->String: return "%d:%02d"%[int(ms/1000.)/60,int(ms/1000.)%60]
func opt(name_:String)->bool: return shell.options.get("replay_"+name_)
# The last moment that may be told of: what is still to come is the end of the film (brief 424).
func limit()->float: return float(film.length) if opt("whole") else deck.now
func ahead(ms:float)->bool: return ms>limit()+1.

# What is reckoned for a plate stands until its key changes: the plates are drawn every frame.
var reckoned:={}
func once(what:String,key:Array,make:Callable):
	if not reckoned.has(what) or reckoned[what][0]!=key: reckoned[what]=[key,make.call(key)]
	return reckoned[what][1]
func camp_name(camp:int)->String: return " и ".join(range(names.size()).filter(func(n): return story.camps[n]==camp).map(func(n): return names[n].short))

# ---------- what is told over the chart ----------
func amount(v:float)->String: return Score.amount(v)
# The fight under this moment of the chart; a short one is taken from a few pixels off.
func fight_near(ms:float,span:float):
	var best=null
	var far:=4./span
	for q in story.fights:
		if ahead(q.from): break
		var d:=maxf(0.,maxf(q.from-ms,ms-q.to))
		if d<=far:
			far=d
			best=q
	return best
func at_moment(ms:float,above:float,x:float)->float:
	var rows:=[]
	if ahead(ms): rows.append([clock_words(ms)+"  дальше не показываю, чтобы не выдать развязку. Открыть: «Весь матч»",Look.DIM])
	else:
		var s:int=story.second(ms)
		var q:Dictionary=story.lead(ms)
		rows.append([clock_words(ms)+"  "+("армии почти равны" if q.even else "впереди %s на %s"%[camp_name(q.camp),amount(q.by)]),Look.TXT])
		for n in names.size():
			var got:float=story.income[n][s]
			rows.append(["%s:  армия %s,  танков %d,  доход %s,  потеряно %s"%[names[n].short,amount(story.army[n][s]),story.tanks[n][s],"–" if got<0. else ("≈" if story.rough_income else "")+amount(got),amount(story.lost[n][s])],deck.sim.ink(n).lerp(Color.WHITE,.3)])
	return plate_of(rows,above,x)
func told_fight(q:Dictionary,above:float,x:=-1.)->float:
	var going:bool=deck.now>=q.from and deck.now<q.to and not opt("whole")
	if going: return plate_of([["Бой с %s ещё идёт"%clock_words(q.from),Graph.FIGHT]],above,x)
	var rows:=[["Бой %s–%s: кто сколько потерял"%[clock_words(q.from),clock_words(q.to)],Graph.FIGHT]]
	for n in names.size():
		if names.size()>2 and q.lost[n]<=0.: continue
		rows.append(["%s:  %s"%[names[n].short,"ничего" if q.lost[n]<=0. else Names.minerals(roundi(q.lost[n]))+("" if q.tanks[n]==0 else ", "+Names.plural(q.tanks[n],"танк","танка","танков"))+("" if q.houses[n]==0 else ", "+Names.plural(q.houses[n],"здание","здания","зданий"))],deck.sim.ink(n).lerp(Color.WHITE,.3)])
	return plate_of(rows,above,x)
# Lines of words on a plate whose foot is at `above`; returns where the next one may stand.
func plate_of(rows:Array,above:float,x:=-1.)->float:
	var ww:=0.
	for i in rows.size(): ww=maxf(ww,width(rows[i][0],17,800 if i==0 else 700))
	ww+=32.
	var hh:=12.+rows.size()*25.
	var room:float=units.x-(MAP+22. if map_picture else 0.)
	var r:=Rect2(clampf((x if x>=0. else units.x*.5)-ww*.5,12.,maxf(12.,room-ww-12.)),above-hh,ww,hh)
	slab(r,CARD,DARK,.9)
	for i in rows.size(): say_(rows[i][0],r.position.x+16,r.position.y+19+i*25,17,rows[i][1],800 if i==0 else 700)
	return above-hh-8.

# ---------- the tanks that did the most ----------
func champions():
	var top:=8.
	var wide:=322.
	var row_:=46. if small() else 40.
	# beside the board where there is room, else under it
	if score.visible and (units.x+score.units.x)*.5+8.>units.x-wide-12.: top=below_board()
	var r:=Rect2(units.x-wide-12,top,wide,0)
	var list:Array=once("best",[story.second(deck.now),clampi(int((units.y-MAP-36.-top-62.)/row_),3,10)],func(key): return story.best(key[0]*1000.,key[1]))
	r.size.y=62.+maxi(1,list.size())*row_
	boxes.best=r
	slab(r,PLATE,DARK,.86)
	say_("Лучшие танки",r.position.x+14,r.position.y+19,17,Look.TXT,800)
	say_("убил",r.end.x-88,r.position.y+40,12,Look.DIM,600,1.)
	say_("урон",r.end.x-14,r.position.y+40,12,Look.DIM,600,1.)
	say_("по журналу" if story.by_log else "с начала партии",r.position.x+14,r.position.y+40,12,Look.DIM,600)
	if list.is_empty(): say_("Пока никто не отличился",r.position.x+14,r.position.y+74,15,Look.DIM,600)
	for i in list.size():
		var q:Dictionary=list[i]
		var id:="tank:%d"%q.id
		var row:=Rect2(r.position.x+8,r.position.y+52+i*row_,r.size.x-16,row_-3.)
		var face:=button_face(row,KEY,id,following==q.id,false)
		var ink:Color=deck.sim.ink(q.team)
		sheet(Rect2(face.position+Vector2(5,6),Vector2(4,face.size.y-12)),2.,ink)
		var mid:=face.get_center().y
		var words:="%s %s"%["погиб в "+clock_words(q.gone) if not q.alive else "в строю","" if q.mods[0]+q.mods[1]==0 else "· M%d/M%d"%q.mods]
		say(Names.kit(q.hull,q.gun),face.position.x+16,mid-8,15,ink.lerp(Color.WHITE,.3) if q.alive else Look.DIM,700,0.,190)
		say(words,face.position.x+16,mid+(9. if small() else 7.),12,Look.DIM,600,0.,190)
		num(str(q.kills),r.end.x-92,mid,20,Look.TXT,800,1.)
		num(amount(q.dealt),r.end.x-18,mid,17,Look.TXT,700,1.)
		zone(row,id,"","",func(_e): act(id))

# The camera goes to a tank and stays on it; the same key again, or moving the camera by hand, lets it go.
func follow(id:int):
	if following==id:
		following=-1
		return
	var t=film.things.get(id)
	if t==null: return
	if deck.now>=t.gone:             # it is dead: to the place of its death
		following=-1
		if film.sample(id,t.gone,place_a,place_b)>=0.: deck.cam.look_at_point(Vector2(place_a[0],place_a[2])/32.)
		return
	following=id
	keep_up()
func keep_up():
	if following<0: return
	var q=deck.live.get(following)
	if q==null or not q.has("u") or deck.cam.dragging or deck.cam.push()!=Vector2.ZERO:
		following=-1
		return
	var p:Vector2=q.u.pos()
	deck.cam.look_at_point(p,Vector2(deck.cam.focus.x,deck.cam.focus.z).distance_to(p)>90.)
var following:=-1
var place_a:=PackedInt32Array()
var place_b:=PackedInt32Array()

# ---------- what is being made ----------
func below_board()->float: return 16.+(score.units.y if score.visible else 0.)
const CHIP_W=232.
func small()->bool: return k()<Score.SMALL
func make_row()->float: return 52. if small() else 44.
func making():
	var lists:Array=once("make",[int(deck.now/200.)],func(key): return story.doing(key[0]*200.).map(gathered))
	var most:float=minf(score.units.x,units.x-24.)
	var fit:=int((most-34.)/CHIP_W)
	# as wide as the longer line; it grows at once and never narrower than one thing
	var wide:float=34.+CHIP_W*clampi(lists.map(func(x): return x.size()).max(),1,fit)
	var r:=Rect2((units.x-most)*.5,below_board(),wide,12.+lists.size()*make_row())
	boxes.make=r
	slab(r,PLATE,DARK,.82)
	for n in lists.size():
		var y:=r.position.y+6.+n*make_row()
		var ink:Color=deck.sim.ink(n)
		sheet(Rect2(r.position.x+13,y+6,5,make_row()-12.),2.5,ink)
		var list:Array=lists[n]
		if list.is_empty(): say_("ничего не строит и не изучает",r.position.x+30,y+make_row()*.5,15,Look.DIM,600)
		for i in mini(fit,list.size()):
			var q:Dictionary=list[i]
			if i==fit-1 and list.size()>fit:
				say_("и ещё %d"%(list.size()-i),r.position.x+38+i*CHIP_W,y+make_row()*.5,15,Look.DIM,700)
				break
			chip(Rect2(r.position.x+28+i*CHIP_W,y+2,CHIP_W-6,make_row()-4.),q,n,ink)
# The same thing in two factories is one line with a number.
func gathered(list:Array)->Array:
	var out:=[]
	for q in list:
		var words:=words_of(q)
		var same=null
		for x in out: if x.words==words: same=x
		if same: 
			same.count+=1
			same.part=maxf(same.part,q.part)
			same.more+=q.more
		else: out.append({"words":words,"note":note_of(q),"q":q,"part":q.part,"count":1,"more":q.more})
	return out
func words_of(q:Dictionary)->String:
	match q.kind:
		"tank": return Names.kit(q.hull,q.gun)+("" if q.mods[0]+q.mods[1]==0 else " M%d/%d"%q.mods)
		"worker": return Names.WORKERS.get(q.id,"Рабочий")
		"house": return Names.BUILDINGS.get(q.id,q.id)
		"refit": return Names.BUILDINGS.get(q.id,q.id)
		"tier": return "Уровень Т"+q.id
		"section": return Study.TITLES.get(q.id,q.id)
	var it=deck.sim.works.tech.book.get(q.id)
	return Study.title(it) if it!=null else "Исследование"
func note_of(q:Dictionary)->String: return {"tank":"собирает","worker":"собирает","house":"строит","refit":"улучшает","tier":"штаб изучает"}.get(q.kind,"изучает")
func chip(r:Rect2,q:Dictionary,team:int,ink:Color):
	sheet(r,KEY,Color(1,1,1,.08),Color(1,1,1,.03))
	var spot:=Rect2(r.position.x+4,r.position.y+2,52,r.size.y-8)
	var x:=r.position.x+10.
	var what:Dictionary=q.q
	var shown:=false
	if what.kind=="tank":
		shown=photo("hull_"+what.hull,spot,team)
		if shown: shown=photo("gun_"+what.gun,Rect2(spot.position+Vector2(0,-3),spot.size),team)
	elif what.kind in ["house","refit","worker"] and what.id!="": shown=photo(what.id,spot,team)
	elif what.kind=="tier": shown=photo("hq"+what.id,spot,team)
	if shown or what.kind=="tank": x=r.position.x+62.
	else:
		icon("person" if what.kind=="worker" else "research",Vector2(r.position.x+24,r.get_center().y-2),22,Look.DIM)
		x=r.position.x+44.
	var room:=r.end.x-x-8.
	say(q.note+("" if q.count==1 else " ×%d"%q.count)+("" if q.more<=0 else ", ждут %d"%q.more),x,r.position.y+10,11,Look.DIM,600,0.,room-(34. if q.part>=0. else 0.))
	say(q.words,x,r.end.y-16.,14,Look.TXT,700,0.,room)
	if q.part>=0.:
		num("%d%%"%roundi(q.part*100.),r.end.x-8,r.position.y+10,11,Look.TXT,700,1.)
		bar(r.position.x+8,r.end.y-6,r.size.x-16,q.part,ink,4.)

func say_(text:String,x:float,y:float,size_:float,c:Color,weight:int,align:=0.): say(text,x,y,size_,c,weight,align)
func key_(x:float,y:float,w:float,id:String,text:String,on:bool)->float:
	var r:=button_face(Rect2(x,y,w,44),KEY,id,on,false)
	say(text,r.get_center().x,r.get_center().y,17,Look.TXT,700,.5,w-12.)
	zone(Rect2(x,y,w,44),id,"","",func(_e): act(id))
	return x+w+6
