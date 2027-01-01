extends "res://rts/ui/pane.gd"
# The screen of a replay (brief 413): both sides' money and tiers above, the line of time with its marks below, a small map.
# Space pause, 1 2 3 4 the speed, arrows ten seconds, [ ] to the mark before and after, Tab whose eyes, Esc out.
const Deck=preload("res://rts/replay/deck.gd")
const Film=preload("res://rts/replay/film.gd")
const Notes=preload("res://rts/replay/notes.gd")
const NOTES_SHOWN=8
const NOTE_RED=Color(.96,.22,.16)
const Sight=preload("res://rts/ui/sight.gd")
const Maps=preload("res://rts/maps.gd")
const Names=preload("res://rts/names.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
const SPEEDS=[.25,.5,1.,2.,4.,8.]
const SPEED_WORDS=["×0,25","×0,5","×1","×2","×4","×8"]
const EYES_EVERY=5000          # ms between the positions a remembered fog is built from
signal closed

var shell
var film:Film
var deck:Deck
var sight
var layer:CanvasLayer
var view:=-1                   # whose eyes; -1 the whole map
var speed_at:=2
var dragging:=false
var map_picture:Texture2D
var fog_effect:Compositor
var boxes:={}
var notes:=[]                  # the owner's marks of this match, see notes.gd
var note_from:=0               # the first row of the list on the screen

# Reads the file first: a bad one gives words and changes nothing.
static func read(path:String)->Array:
	var f=Film.new()
	var error:=f.load_file(path)
	return [error,null if error!="" else f]

func run(shell_,film_:Film):
	shell=shell_
	film=film_
	hud=shell.screens
	var world=shell.world
	shell.close_match()
	RulesMode.use(str(film.head.rules))
	film.find_marks()                # the tiers of tanks are those of the rules of that match
	notes=Notes.of(film.path,film.head)
	if shell.scene:
		shell.scene.finish()
		shell.scene=null
	shell.building=true
	world.crew=film.head.sides.map(func(q): return q.faction)
	if world.cam.get_parent()==null:
		world.setup()
		shell.graphics.emit(shell.options)
	if world.map==null or world.map_name!=film.head.map:
		await shell.curtain(film.head.map)
		if world.map==null:
			world.map_name=film.head.map
			await world.build()
		else: await world.change(film.head.map)
		world.report=Callable()
	deck=Deck.new()
	shell.add_child(deck)
	deck.open(world,film)
	if DisplayServer.get_name()!="headless":
		sight=Sight.new()
		shell.add_child(sight)
		sight.start(world,deck.sim)
		fog_effect=world.cam.compositor
		map_picture=Maps.preview(film.head.map)
	layer=CanvasLayer.new()
	layer.layer=9
	shell.add_child(layer)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(self)
	modulate.a=1.
	look(-1)
	var homes:Array=deck.sim.bases.filter(func(x): return x!=null)      # the film starts at the first headquarters
	deck.cam.goal_size=55.
	deck.cam.size=55.
	if homes: deck.cam.look_at_point(homes[0].at,true)
	shell.building=false
	if shell.screens.page=="loading": await shell.uncover()
	shell.screens.open("")
	shell.apply()
	shell.free_mouse(false)

func close():
	shell.free_mouse(true)
	if sight: sight.finish()
	sight=null
	# the machines of the puppet are nobody's in the books of the match: they go here
	for id in deck.live:
		var q=deck.live[id]
		if q.has("d"):
			if q.d.body: q.d.body.queue_free()
		elif q.has("body"): q.body.queue_free()
		elif q.u.kind=="tank": q.u.body.queue_free()
	deck.clear_passing()
	deck.finish()
	deck=null
	layer.queue_free()
	RulesMode.use("")
	closed.emit()

# ---------- whose eyes ----------
func look(team:int):
	view=team
	if sight==null: return
	var sim=deck.sim
	var cam=shell.world.cam
	sim.eyes_open=team<0
	if team<0:
		if cam.compositor!=null: fog_effect=cam.compositor
		cam.compositor=null
	else:
		cam.compositor=fog_effect
		sim.player=team
		sight.me=team
		sight.view.watch(team)
		remember()
		settle_land()
	sight.show_units()

# What that side has already seen, gathered anew from where its machines and houses were: the same after any jump.
func remember():
	if sight==null or view<0: return
	var sim=deck.sim
	var vision=sight.view.vision
	vision.forget()
	var sa:=PackedInt32Array()
	var sb:=PackedInt32Array()
	sa.resize(13)
	sb.resize(13)
	var ms:=0
	var hour:float=sim.day.factor()
	var radius:float=8.
	var map=sim.stage.map
	while ms<int(deck.now):
		var lists:Array=sim.sides.map(func(_q): return PackedVector4Array())
		vision.buildings.clear()      # the houses that stood then: what was seen of them is remembered
		for t in film.order:
			if ms<t.born or ms>=t.gone or not t.kind in ["tank","worker","house"]: continue
			var p:Vector2
			if t.kind=="house":
				p=Vector2(t.info[5],t.info[6])/32.
				vision.building(t.id,t.team,p,t.info[8]/32.,{"kind":t.info[4]})
			else:
				if film.sample(t.id,ms,sa,sb)<0.: continue
				p=Vector2(sa[0],sa[2])/32.
			lists[t.team].append(Vector4(p.x,p.y,radius*hour*LandMap.CELL,map.ground(p)))
		for i in lists.size(): vision.set_sources(i,lists[i])
		vision.refresh()
		ms+=EYES_EVERY
	vision.buildings.clear()
	for u in sim.units.values(): if u.building(): vision.building(u.id,u.team,u.at,float(u.half),{"kind":u.kind})

# The drawn floor after a jump: it spreads with time in a match, here it is laid at once under what stands now.
func settle_land():
	if sight==null: return
	var sim=deck.sim
	var senses=sight.senses
	var land=senses.territory
	land.clear()
	senses.fresh.clear()
	var radius:Dictionary=senses.rules.plate_radius_cells
	for u in sim.units.values():
		if not u.building(): continue
		senses.vision.building(u.id,u.team,u.at,float(u.half),{"kind":u.kind})
		land.add(u.id,u.team,senses.cells_under(u),float(radius.get(u.kind,radius.building)),true,sim.traits.spread(u.team))
	land.step(1.)
	sight.view.watch(sight.view.side)

func go(ms:float):
	var back:=ms<deck.now
	var far:=absf(ms-deck.now)>EYES_EVERY
	deck.seek(ms)
	if back or far:
		remember()
		settle_land()
		deck.seek(ms)
	if sight:
		sight.fresh=true

# ---------- keys ----------
func _input(e):
	if deck==null or not e is InputEventKey or not e.pressed: return
	if shell.dev!=null and shell.dev.mark.typing: return      # a mark is being written over the replay: the keys are its own
	var code:int=e.physical_keycode if e.physical_keycode else e.keycode
	match code:
		KEY_SPACE: act("play")
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6: act("speed:%d"%(code-KEY_1))
		KEY_LEFT: go(deck.now-10000.)
		KEY_RIGHT: go(deck.now+10000.)
		KEY_BRACKETLEFT: act("mark:-1")
		KEY_BRACKETRIGHT: act("mark:1")
		KEY_TAB:
			if not e.echo: act("eyes")
		KEY_ESCAPE,KEY_F10: act("out")
		_: return
	get_viewport().set_input_as_handled()

func act(id:String):
	var q=id.split(":")
	match q[0]:
		"play":
			if deck.now>=film.length: go(0.)
			deck.playing=not deck.playing
		"speed":
			speed_at=int(q[1])
			deck.speed=SPEEDS[speed_at]
			deck.playing=true
		"eyes": look(-1 if view+1>=film.head.sides.size() else view+1)
		"view": look(int(q[1]))
		"mark":
			var step:=int(q[1])
			var list:Array=film.marks.filter(func(m): return m[0]>deck.now+1500) if step>0 else film.marks.filter(func(m): return m[0]<deck.now-6000)
			if list: go(maxf(0.,(list[0] if step>0 else list[-1])[0]-4000.))
		"jump": go(maxf(0.,float(q[1])-4000.))
		"note": show_note(int(q[1]))
		"out": close()
	queue_redraw()

# To the very moment of a mark, standing, with the camera where it was.
func show_note(i:int):
	var q:Dictionary=notes[i]
	deck.playing=false
	go(minf(q.ms,film.length))
	if q.zoom>0.:
		deck.cam.goal_size=q.zoom
		deck.cam.size=q.zoom
		deck.cam.look_at_point(Vector2(q.x,q.z),true)

func _process(dt):
	now+=dt/Engine.time_scale if Engine.time_scale>0. else dt      # the plates go by real seconds in slow motion too
	if deck==null: return
	var size_:=get_viewport_rect().size
	if size!=size_: size=size_
	units=size/k()
	queue_redraw()

func _has_point(p:Vector2)->bool:
	var at:=p/k()
	return boxes.values().any(func(r): return r.has_point(at))

func _gui_input(e):
	var at:Vector2=e.position/k() if e is InputEventMouse else Vector2.ZERO
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and boxes.get("notes",Rect2()).has_point(at):
		if e.pressed: note_from=clampi(note_from+(1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),0,maxi(0,notes.size()-NOTES_SHOWN))
		queue_redraw()
		accept_event()
		return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		# a press on the mark of an event goes to it, a press on the bare line drags as ever
		if e.pressed and boxes.has("line") and boxes.line.grow_individual(6,0,6,0).has_point(at) and near_event(at)!=null:
			act("jump:%d"%near_event(at)[0])
			accept_event()
			return
		if e.pressed and boxes.get("line",Rect2()).has_point(at):
			dragging=true
			scrub(at.x)
			accept_event()
			return
		if e.pressed and boxes.get("map",Rect2()).has_point(at):
			var r:Rect2=boxes.map
			deck.cam.minimap_click((at-r.position)/r.size)
			accept_event()
			return
		if not e.pressed and dragging:
			dragging=false
			remember()
			settle_land()
			accept_event()
			return
	if e is InputEventMouseMotion and dragging:
		scrub(at.x)
		accept_event()
		return
	super._gui_input(e)
# The event marked on the line under this point, else null.
func near_event(at:Vector2):
	var r:Rect2=boxes.line
	if absf(at.y-r.get_center().y)>=18.: return null
	var best=null
	var far:=6.
	for m in film.marks:
		var d:float=absf(at.x-(r.position.x+r.size.x*m[0]/maxf(1.,film.length)))
		if d<far:
			far=d
			best=m
	return best
func scrub(x:float):
	var r:Rect2=boxes.line
	deck.seek(clampf((x-r.position.x)/r.size.x,0.,1.)*film.length)
	if sight: sight.fresh=true

static func clock_words(ms:float)->String: return "%d:%02d"%[int(ms/1000.)/60,int(ms/1000.)%60]

# ---------- drawing ----------
func k()->float: return shell.screens.k()

func paint():
	if deck==null: return
	boxes.clear()
	var w:float=units.x
	var h:float=units.y
	# the sides
	var sides:Array=film.head.sides
	var wide:=minf(440.,(w-220.)/sides.size())
	var x:float=(w-wide*sides.size())*.5
	for team in sides.size():
		var q=deck.account(team)
		var r:=Rect2(x+team*wide+6,8,wide-12,78)
		boxes["side%d"%team]=r
		var ink:Color=Color(str(deck.sim.book.ink[sides[team].faction]))
		sheet(r,CARD,Color(0,.04,.06,.82))
		rim(r,CARD,Color(ink,.9 if view==team else .35),Color(ink,.15),2.4 if view==team else 1.2)
		say_(Look.TITLES[sides[team].faction]+("  "+who(sides[team].who) if sides[team].who!="" else ""),r.position.x+16,r.position.y+22,18,ink,800)
		say_("Т%d"%q[4],r.end.x-16,r.position.y+22,22,Look.TXT,800,1.)
		say_("мин. %d   эл. %d"%[q[0],q[1]],r.position.x+16,r.position.y+48,17,Look.TXT,700)
		say_("энергия %d/%d   танков %d   потеряно %d"%[q[2],q[3],q[5],q[6]],r.position.x+16,r.position.y+68,14,Look.DIM,500)
		zone(r,"view:%d"%team,"","",func(_e): act("view:%d"%team))
	# the bottom bar
	var bar_:=Rect2(12,h-132,w-24,120)
	boxes.bar=bar_
	sheet(bar_,PLATE,Color(0,.04,.06,.86))
	var bx:float=bar_.position.x+14
	var by:float=bar_.position.y+62
	bx=key_(bx,by,92,"play","Пауза" if deck.playing else "Пуск",false)
	for i in SPEEDS.size(): bx=key_(bx,by,62 if SPEEDS[i]<1. else 46,"speed:%d"%i,SPEED_WORDS[i],speed_at==i)
	bx+=16
	bx=key_(bx,by,130,"view:-1","Вся карта",view<0)
	for team in sides.size(): bx=key_(bx,by,130,"view:%d"%team,Look.TITLES[sides[team].faction],view==team)
	bx+=16
	bx=key_(bx,by,54,"mark:-1","‹",false)
	bx=key_(bx,by,54,"mark:1","›",false)
	key_(bar_.end.x-118,by,104,"out","Выйти",false)
	# the line of time
	var line_:=Rect2(bar_.position.x+96,bar_.position.y+14,bar_.size.x-192,34)
	boxes.line=line_
	say_(clock_words(deck.now),bar_.position.x+18,line_.get_center().y,20,Look.TXT,800)
	say_(clock_words(film.length),bar_.end.x-18,line_.get_center().y,16,Look.DIM,700,1.)
	var mid:float=line_.get_center().y
	rect(Rect2(line_.position.x,mid-3,line_.size.x,6),Color(1,1,1,.16))
	var done:float=deck.now/maxf(1.,film.length)
	rect(Rect2(line_.position.x,mid-3,line_.size.x*done,6),Look.own())
	var mouse:=get_local_mouse_position()/k()
	var near=near_event(mouse)
	for m in film.marks:
		var mx:float=line_.position.x+line_.size.x*m[0]/maxf(1.,film.length)
		var c:=Color(1,.82,.3) if m[1]=="battle" else (Color(str(deck.sim.book.ink[sides[m[2]].faction])) if m[2]>=0 and m[2]<sides.size() else Color.WHITE)
		var tall:=24. if m[1] in ["tier","hq","end","battle"] else 15.
		rect(Rect2(mx-1.5,mid-tall*.5,3,tall),c)
	rect(Rect2(line_.position.x+line_.size.x*done-3,mid-15,6,30),Color.WHITE)
	var noted:=-1                      # the mark under the mouse, on the line or in the list
	for i in notes.size():
		var mx:float=line_.position.x+line_.size.x*minf(notes[i].ms,film.length)/maxf(1.,film.length)
		var top:=bar_.position.y+2.
		shape(PackedVector2Array([Vector2(mx,top),Vector2(mx+7,top+8),Vector2(mx,top+17),Vector2(mx-7,top+8)]),NOTE_RED)
		var spot:=Rect2(mx-9,top-2,18,20)
		zone(spot,"note:%d"%i,"","",func(_e): act("note:%d"%i))
		if spot.has_point(mouse): noted=i
	if notes: noted=note_list(bar_.position.y,noted)
	# what the nearest mark means, else the last thing that happened
	var told=near
	if told==null and noted<0:
		for m in film.marks: if m[0]<=deck.now and m[0]>deck.now-7000: told=m
	if told:
		var s:String="%s  %s"%[clock_words(told[0]),told[3]]
		if near!=null: s+="  ·  щёлкни: перейти (за 4 с до)"
		var ww:=width(s,18,700)+32
		var r:=Rect2((w-ww)*.5,bar_.position.y-44,ww,36)
		sheet(r,CARD,Color(0,.04,.06,.86))
		say_(s,r.get_center().x,r.get_center().y,18,Look.TXT,700,.5)
	# the whole words of the owner's mark: under the mouse, else the one just passed
	if noted<0:
		for i in notes.size(): if notes[i].ms<=deck.now+1 and notes[i].ms>deck.now-7000: noted=i
	if noted>=0:
		var lines:Array=[]
		for part in str(notes[noted].words if notes[noted].words!="" else "(без слов)").split("\n"): lines.append_array(laid(part,640.,17,8))
		lines=lines.slice(0,8)
		var ww:=0.
		for s in lines: ww=maxf(ww,width(s,17,700))
		ww=minf(ww,640.)+32.
		var r:=Rect2((w-ww)*.5,bar_.position.y-20-lines.size()*24-(44 if told else 0),ww,lines.size()*24+12)
		sheet(r,CARD,Color(.10,.02,.02,.92))
		rim(r,CARD,Color(NOTE_RED,.9),Color(NOTE_RED,.4),1.6)
		for i in lines.size(): say_(lines[i],r.get_center().x,r.position.y+18+i*24,17,Look.TXT,700,.5)
	# the small map
	if map_picture:
		var side:=250.
		var r:=Rect2(w-side-14,bar_.position.y-side-10,side,side)
		boxes.map=r
		picture(map_picture,r)
		var sim=deck.sim
		var land=sim.stage.map
		var full:Vector2=Vector2(land.gx-1,land.gz-1)*LandMap.STEP
		for u in sim.units.values():
			if not u.body.visible: continue
			var p:Vector2=(u.pos()-land.org)/full
			if p.x<0. or p.y<0. or p.x>1. or p.y>1.: continue
			var d:=8. if u.building() else 5.
			rect(Rect2(r.position+p*r.size-Vector2.ONE*d*.5,Vector2.ONE*d),sim.ink(u.team))
		var seen:Vector2=(Vector2(deck.cam.focus.x,deck.cam.focus.z)-land.org)/full
		rim(Rect2(r.position+seen.clamp(Vector2.ZERO,Vector2.ONE)*r.size-Vector2(14,10),Vector2(28,20)),2.,Color.WHITE)
		rim(r,4.,Color(1,1,1,.35))

# The owner's marks at the left: the time and the beginning of the words, a click goes there.
func note_list(bottom:float,noted:int)->int:
	var shown:=mini(notes.size(),NOTES_SHOWN)
	var r:=Rect2(12,bottom-52-shown*36,330,42+shown*36)
	boxes.notes=r
	sheet(r,CARD,Color(0,.04,.06,.86))
	rim(r,CARD,Color(NOTE_RED,.5),Color(NOTE_RED,.15))
	say_("Твои метки: %d"%notes.size(),r.position.x+14,r.position.y+20,16,Look.TXT,800)
	if notes.size()>shown: say_("колесо: ещё",r.end.x-14,r.position.y+20,13,Look.DIM,600,1.)
	var mouse:=get_local_mouse_position()/k()
	note_from=clampi(note_from,0,notes.size()-shown)
	for n in shown:
		var i:int=note_from+n
		var row:=Rect2(r.position.x+8,r.position.y+36+n*36,r.size.x-16,32)
		var face:=button_face(row,KEY,"note:%d"%i,absf(deck.now-notes[i].ms)<500.,false)
		say_(clock_words(notes[i].ms),face.position.x+10,face.get_center().y,15,NOTE_RED.lightened(.35),800)
		var words:String=str(notes[i].words).replace("\n"," ")
		var fit:Array=laid(words if words!="" else "(без слов)",face.size.x-90,15,2)      # the beginning in full size, not all of it tiny
		say(fit[0]+("…" if fit.size()>1 else ""),face.position.x+62,face.get_center().y,15,Look.TXT,600,0.,face.size.x-70)
		zone(row,"note:%d"%i,"","",func(_e): act("note:%d"%i))
		if row.has_point(mouse): noted=i
	return noted

static func who(level:String)->String:
	return {"easy":"лёгкий","medium":"средний","hard":"сложный","ты":"ты","":""}.get(level.get_slice(".",0),level)
func say_(text:String,x:float,y:float,size_:float,c:Color,weight:int,align:=0.): say(text,x,y,size_,c,weight,align)
func key_(x:float,y:float,w:float,id:String,text:String,on:bool)->float:
	var r:=button_face(Rect2(x,y,w,44),KEY,id,on,false)
	say_(text,r.get_center().x,r.get_center().y,17,Look.TXT,700,.5)
	zone(Rect2(x,y,w,44),id,"","",func(_e): act(id))
	return x+w+6
