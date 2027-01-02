extends "res://rts/replay/plates.gd"
# The screen of a replay (briefs 413, 424): above the board of who leads, below the chart of the match over its line of time and a
# small map; on request the best tanks, what is being made, the thoughts of the bots. What is still to come is not told.
# Space pause, 1..6 the speed, arrows ten seconds, [ ] to the mark before and after, Tab whose eyes, Esc out,
# G the chart, T the best tanks, B what is being made, M the thoughts, V the whole match at once, H everything away and back.
const Notes=preload("res://rts/replay/notes.gd")
const NOTES_SHOWN=8
const NOTE_RED=Color(.96,.22,.16)
const Sight=preload("res://rts/ui/sight.gd")
const Maps=preload("res://rts/maps.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
const Paint=preload("res://rts/paint.gd")
const Minds=preload("res://rts/ui/minds.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const Reader=preload("res://rts/replay/minds.gd")
const SPEEDS=[.25,.5,1.,2.,4.,8.]
const SPEED_WORDS=["×0,25","×0,5","×1","×2","×4","×8"]
const EYES_EVERY=5000          # ms between the positions a remembered fog is built from
signal closed

var sight
var layer:CanvasLayer
var view:=-1                   # whose eyes; -1 the whole map
var speed_at:=2
var dragging:=false
var mouse_at:=Vector2(-1,-1)    # pixels, as the last event of the mouse had it
var fog_effect:Compositor
var notes:=[]                  # the owner's marks of this match, see notes.gd
var note_from:=0               # the first row of the list on the screen
var minds:={}                  # the thoughts of the bots of the tournament, see minds.gd
var thinking                   # their cards (rts/ui/minds.gd)
var graph:Graph
var bare:=false                # everything is put away: only the field
var bare_since:=-9.
var painted:=-9.               # when it was drawn last, real seconds
var boarded:=[]                # what the board was last told for
var dressed:=[]                # what Look.dress() had before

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
	story=Story.new(film,preload("res://rts/rules.gd").all().economy)
	notes=Notes.of(film.path,film.head)
	if shell.scene:
		shell.scene.finish()
		shell.scene=null
	shell.building=true
	world.crew=film.head.sides.map(func(q): return q.faction)
	minds=Reader.read(film.path)
	dress_bots()
	# the pictures of machines are asked for by the side of this match; the keys keep the colour they have in the menu
	dressed=[Look.sides,Look.me]
	Look.dress(film.head.sides.map(func(q): return q.faction)+[Look.sides[Look.me]],film.head.sides.size())
	names=Score.who_plays(film.head.sides)
	for m in film.marks: if m[2]>=0 and m[2]<names.size(): m[3]=str(m[3]).replace(Paint.kept.get("titles",Look.TITLES)[film.head.sides[m[2]].faction],names[m[2]].short)
	place_a.resize(13)
	place_b.resize(13)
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
	graph=Graph.new()
	graph.hud=hud
	graph.story=story
	graph.film=film
	graph.inks=range(names.size()).map(func(n): return deck.sim.ink(n))
	graph.edges=film.head.sides.map(func(q): return Color(Paint.own[q.faction].flag.darkened(.45),.9) if Paint.inks.get(q.faction)!=null and Paint.inks[q.faction]!=Paint.own[q.faction].flag else Color(0,.02,.03,.55))
	layer.add_child(graph)
	score=Score.new()
	score.hud=hud
	score.chosen=func(team): act("view:%d"%(-1 if view==team else team))
	layer.add_child(score)
	modulate.a=1.
	look(-1)
	if Paint.plates: show_minds()          # the emblems over the headquarters; the cards only where the thoughts were kept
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
	if thinking: thinking.queue_free()
	thinking=null
	Paint.clear()
	if dressed: Look.dress(dressed[0],dressed[1])
	RulesMode.use("")
	closed.emit()

# ---------- the bots of the tournament (brief 423) ----------
# Who is in the game dresses as he does now, whatever the record says: its colours may be of an older day. A record of the arena
# has no thoughts beside it, there the head says who played: "opus v11".
func dress_bots():
	Paint.clear()
	var told:={}
	for q in minds.get("bots",[]): told[int(q.get("team",-1))]=q
	for p in Entrants.played(film.head.sides,told).plates:
		Paint.put(p.place,p.colour,p.title)
		Paint.plates.append(p)
	Paint.settle(film.head.sides.map(func(q): return q.faction))
func board()->Dictionary:
	var s:int=story.second(deck.now)
	var rows:=[]
	for n in names.size():
		var q:Array=deck.account(n)
		rows.append({"team":n,"name":names[n].name,"sub":names[n].sub,"emblem":names[n].emblem,"buffs":Score.buffs_of(deck.sim,n),"ink":deck.sim.ink(n),"army":story.army[n][s],"iron":story.iron[n][s],"green":story.green[n][s],
			"tanks":story.tanks[n][s],"killed":story.killed[n][s] if story.killed[n]!=null else null,"lost":story.lost[n][s],"income":story.income[n][s],"rough":story.rough_income,
			"diggers":story.diggers[n][s],"tier":q[4],"minerals":q[0],"elements":q[1]})
	var l:Dictionary=story.lead(deck.now)
	l.merge({"name":camp_name(l.camp) if l.camp>=0 else "","ink":deck.sim.ink(l.camp) if l.camp>=0 else Color.WHITE,"shares":range(names.size()).map(func(n): return story.army[n][s])})
	return {"rows":rows,"lead":l,"on":view,"rate":story.worth.rate}
# The plates that draw themselves only when something of theirs changed.
func tend():
	graph.visible=opt("graph") and not bare
	deck.marks.canvas.visible=not bare          # the bars of strength
	if bare:
		score.feed(null)
		return
	var key:=[story.second(deck.now),view]       # the numbers stand for a second
	if key!=boarded or score.data==null:
		boarded=key
		score.feed(board())
	score.put(Vector2(maxf(0.,(size.x/k()-score.units.x)*.5),8))
	if graph.visible:
		var tall:=BAR_H+GRAPH_H
		graph.units=Vector2(size.x/k()-24-(MAP+10. if map_picture else 0.),GRAPH_H-6)
		graph.put(Vector2(12,size.y/k()-12-tall+50))
		graph.metric=shell.options.replay_metric
		graph.last=story.second(limit())
		graph.show_it([graph.metric,graph.last,graph.units,k()])

# The thought of each as it stood at this moment of the replay.
func cards_now()->Array:
	var t:float=deck.now/1000.
	var out:=[]
	for plate in Paint.plates:
		if not minds.get("bots",[]).any(func(q): return int(q.get("team",-1))==plate.team): continue
		var think:={}
		var changed:=""
		var since:=INF
		var error:=""
		for q in minds.lines:
			if float(q.t)>t: break
			if int(q.team)!=plate.team: continue
			if q.thought is Dictionary:
				think=q.thought
				var why:=str(think.get("changed",""))
				if why!="" and why!=changed: since=float(q.t)
				changed=why
			error=str(q.get("error",""))
		out.append(Minds.card(plate,think,changed,t-since,"Ошибка бота: "+error if error!="" else "",""))
	return out
func show_minds():
	thinking=(load("res://rts/ui/minds.gd") as GDScript).new()
	thinking.cards=func(): return cards_now() if shell.options.minds and not bare else []
	thinking.top=func(): return (below_board()+(20.+names.size()*make_row() if opt("make") else 0.))*k()/thinking.face.k()
	thinking.plates=func(): return [] if bare else Minds.signs(deck.sim)
	thinking.camera=func(): return shell.world.cam
	thinking.shown=func(): return shell.screens.page=="" and deck!=null
	shell.add_child(thinking)

# ---------- whose eyes ----------
func look(team:int):
	view=team
	if sight==null: return
	var sim=deck.sim
	var cam=shell.world.cam
	sim.eyes_open=team<0
	deck.selection.team=maxi(0,team)            # whose bars are plain and whose have a line under them: as in a match of bots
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
	queue_redraw()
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
	if e is InputEventMouse:
		mouse_at=e.position
		queue_redraw()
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
		KEY_G: act("toggle:graph")
		KEY_T: act("toggle:best")
		KEY_B: act("toggle:make")
		KEY_M: act("toggle:minds")
		KEY_V: act("toggle:whole")
		KEY_H:
			if not e.echo: act("hide")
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
		"toggle":
			var name_:String="minds" if q[1]=="minds" else "replay_"+q[1]
			if (q[1]=="minds" and minds.is_empty()) or (q[1]=="best" and not story.has_feats): return
			shell.options.set(name_,not shell.options.get(name_))
			shell.options.save()
		"metric":
			shell.options.replay_metric=q[1]
			shell.options.save()
		"hide":
			bare=not bare
			bare_since=now
			point("")
		"tank": follow(int(q[1]))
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
	keep_up()
	tend()
	# thirty times a second is enough for words and a line that creeps; the mouse and the keys are answered at once
	if now-painted>=.03 or dragging or graph.visible!=boxes.has("chart"):
		painted=now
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
		# a press on a fight of the chart goes a little before it, a press elsewhere to that very moment
		if e.pressed and boxes.get("chart",Rect2()).has_point(at):
			var r:Rect2=boxes.chart
			var ms:float=clampf((at.x-r.position.x)/r.size.x,0.,1.)*film.length
			var q=null if ahead(ms) else fight_near(ms,r.size.x/maxf(1.,film.length))
			go(maxf(0.,q.from-2000.) if q!=null else ms)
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
	if not boxes.has("line"): return null
	var r:Rect2=boxes.line
	if absf(at.y-r.get_center().y)>=18.: return null
	var best=null
	var far:=6.
	for m in film.marks:
		if ahead(m[0]): continue
		var d:float=absf(at.x-(r.position.x+r.size.x*m[0]/maxf(1.,film.length)))
		if d<far:
			far=d
			best=m
	return best
func scrub(x:float):
	var r:Rect2=boxes.line
	deck.seek(clampf((x-r.position.x)/r.size.x,0.,1.)*film.length)
	if sight: sight.fresh=true


# ---------- drawing ----------
const BAR_H=156.                # the bottom plate without the chart
const GRAPH_H=128.
func paint():
	boxes.clear()
	if deck==null or units.x<800.: return      # before the first frame its size is not known
	if bare:
		var left:float=4.-(now-bare_since)        # how to get it back, for a moment
		if left>0.:
			var c:=Color(1,1,1,minf(1.,left))
			sheet(Rect2(units.x*.5-130,units.y-56,260,36),CARD,Color(0,.04,.06,.7*c.a))
			say_("H: вернуть всё на место",units.x*.5,units.y-38,16,c,700,.5)
		return
	var w:float=units.x
	var h:float=units.y
	var sides:Array=film.head.sides
	var mouse:=mouse_at/k()
	# the bottom plate: what is open, the chart, the line of time, the keys
	var open_:=opt("graph")
	var tall:=BAR_H+(GRAPH_H if open_ else 0.)
	var bar_:=Rect2(12,h-12-tall,w-24-(MAP+10. if map_picture else 0.),tall)
	boxes.bar=bar_
	slab(bar_,PLATE,DARK,.86)
	tabs(bar_)
	var line_:=Rect2(bar_.position.x+84,bar_.end.y-106,bar_.size.x-168,34)
	boxes.line=line_
	var mid:float=line_.get_center().y
	var span:float=line_.size.x/maxf(1.,film.length)
	var chart:=Rect2(line_.position.x,bar_.position.y+50,line_.size.x,GRAPH_H-6)
	if open_: boxes.chart=chart
	var inside:bool=open_ and chart.has_point(mouse) and not dragging
	var hover:float=clampf((mouse.x-line_.position.x)/span,0.,film.length) if inside or line_.has_point(mouse) else -1.
	timeline(line_,mid,span,bar_)
	var bx:float=bar_.position.x+14
	var by:float=bar_.end.y-58
	var eye:=minf(130.,(bar_.size.x-760.)/(sides.size()+1))
	bx=key_(bx,by,92,"play","Пауза" if deck.playing else "Пуск",false)
	for i in SPEEDS.size(): bx=key_(bx,by,62 if SPEEDS[i]<1. else 46,"speed:%d"%i,SPEED_WORDS[i],speed_at==i)
	bx+=12
	bx=key_(bx,by,eye,"view:-1","Вся карта",view<0)
	for team in sides.size(): bx=key_(bx,by,eye,"view:%d"%team,names[team].short,view==team)
	bx+=12
	bx=key_(bx,by,46,"mark:-1","‹",false)
	bx=key_(bx,by,46,"mark:1","›",false)
	key_(bar_.end.x-112,by,98,"out","Выйти",false)
	# the lines of now and of the mouse go through the chart too
	if open_:
		if opt("whole"): rect(Rect2(line_.position.x+deck.now*span,chart.position.y,line_.size.x-deck.now*span,chart.size.y),Color(0,.02,.03,.34))      # still to come
		rect(Rect2(line_.position.x+deck.now*span-1,chart.position.y,2,chart.size.y),Color(1,1,1,.75))
		if hover>=0.: rect(Rect2(line_.position.x+hover*span-.5,chart.position.y,1,chart.size.y),Color(1,1,1,.55))
	# what is told lies over the plate, one above another
	var above:float=bar_.position.y-8.
	var near=near_event(mouse)
	var fight=null
	if inside:
		above=at_moment(hover,above,line_.position.x+hover*span)
		if not ahead(hover): fight=fight_near(hover,span)
	if fight==null: for q in story.fights: if deck.now>=q.to and deck.now<q.to+6000.*maxf(1.,deck.speed): fight=q
	if fight!=null: above=told_fight(fight,above,line_.position.x+hover*span if inside and not ahead(hover) and fight_near(hover,span)==fight else -1.)
	var noted:=-1                      # the mark of the owner under the mouse, in the list or on the line
	if notes: noted=note_list(bar_.position.y,noted)
	for i in notes.size():
		var spot:=note_spot(i,line_,span)
		zone(spot,"note:%d"%i,"","",func(_e): act("note:%d"%i))
		if spot.has_point(mouse): noted=i
	# what the nearest mark means, else the last thing that happened
	var told=near
	if told==null and noted<0 and not inside:
		for m in film.marks: if m[0]<=deck.now and m[0]>deck.now-7000 and m[1]!="battle" and (told==null or told[1]!="end"): told=m      # the end is told over whatever fell with it
	if told and told[1]=="end" and near==null:
		var big:=width(told[3],26,800)+56
		var r:=Rect2((w-big)*.5,above-54,big,54)
		slab(r,CARD,DARK,.9)
		say_(told[3],r.get_center().x,r.get_center().y,26,deck.sim.ink(told[2]).lerp(Color.WHITE,.3) if told[2]>=0 else Look.TXT,800,.5)
		above-=62.
	elif told:
		var s:String="%s  %s"%[clock_words(told[0]),told[3]]
		if near!=null: s+="  ·  щёлкни: перейти (за 4 с до)"
		var ww:=width(s,18,700)+32
		var r:=Rect2((w-ww)*.5,above-36,ww,36)
		slab(r,CARD,DARK,.86)
		say_(s,r.get_center().x,r.get_center().y,18,Look.TXT,700,.5)
		above-=44.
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
		var r:=Rect2((w-ww)*.5,above-12-lines.size()*24,ww,lines.size()*24+12)
		sheet(r,CARD,Color(.10,.02,.02,.92))
		rim(r,CARD,Color(NOTE_RED,.9),Color(NOTE_RED,.4),1.6)
		for i in lines.size(): say_(lines[i],r.get_center().x,r.position.y+18+i*24,17,Look.TXT,700,.5)
	small_map()
	if opt("make"): making()
	if opt("best"): champions()

# The keys over the chart: what it shows, what else is open.
func tabs(bar_:Rect2):
	var y:=bar_.position.y+10
	var x:=bar_.position.x+14
	if opt("graph"):
		for id in Graph.METRICS: x=tab(x,y,82,"metric:"+id,Graph.METRICS[id],shell.options.replay_metric==id)
		x+=12
	var right:float=bar_.end.x-14
	for q in [["hide","Спрятать всё","H",false,138],["toggle:whole","Весь матч","V",opt("whole"),118],["toggle:minds","Мысли","M",shell.options.minds,88],["toggle:make","Что делают","B",opt("make"),126],["toggle:best","Лучшие танки","T",opt("best"),142],["toggle:graph","График","G",opt("graph"),96]]:
		if q[0]=="toggle:minds" and minds.is_empty(): continue
		if q[0]=="toggle:best" and not story.has_feats: continue
		right-=q[4]
		tab(right,y,q[4]-6,q[0],q[1],q[3],q[2])
	# which line is whose
	if not opt("graph"): return
	var room:=(right-x-10.)/names.size()
	if room<70.: return
	for n in names.size():
		var c:Color=deck.sim.ink(n)
		var d:Array=Graph.DASHES[n%4]
		var from:=x+n*room
		if d.is_empty(): rect(Rect2(from,y+14,26,3),c)
		else:
			var at:=0.
			var i:=0
			while at<26.:
				if i%2==0: rect(Rect2(from+at,y+14,minf(d[i%d.size()],26.-at),3),c)
				at+=d[i%d.size()]
				i+=1
		say(names[n].short,from+33,y+16,15,c.lerp(Color.WHITE,.3),700,0.,room-42)
func tab(x:float,y:float,w:float,id:String,text:String,on:bool,key:="")->float:
	var r:=button_face(Rect2(x,y,w,30),KEY,id,on,false)
	if small(): key=""      # no room for the letter of the key
	var kw:=14. if key!="" else 0.
	say_(text,r.position.x+(r.size.x-kw)*.5,r.get_center().y,14,Look.TXT,700,.5)
	if key!="": say_(key,r.end.x-9,r.get_center().y,11,Look.DIM,700,1.)
	zone(Rect2(x,y,w,30),id,"","",func(_e): act(id))
	return x+w+6

func note_spot(i:int,line_:Rect2,span:float)->Rect2: return Rect2(line_.position.x+minf(notes[i].ms,film.length)*span-9,line_.position.y-7,18,20)
func timeline(line_:Rect2,mid:float,span:float,bar_:Rect2):
	say_(clock_words(deck.now),bar_.position.x+14,mid,20,Look.TXT,800)
	say_(clock_words(film.length),bar_.end.x-16,mid,16,Look.DIM,700,1.)
	rect(Rect2(line_.position.x,mid-3,line_.size.x,6),Color(1,1,1,.16))
	rect(Rect2(line_.position.x,mid-3,deck.now*span,6),Color(.86,.93,.95,.85))
	var sides:int=film.head.sides.size()
	for m in film.marks:
		if ahead(m[0]): continue
		var c:Color=Graph.FIGHT if m[1]=="battle" else (deck.sim.ink(m[2]) if m[2]>=0 and m[2]<sides else Color.WHITE)
		var tall:=24. if m[1] in ["tier","hq","end","battle"] else 15.
		rect(Rect2(line_.position.x+m[0]*span-1.5,mid-tall*.5,3,tall),c)
	rect(Rect2(line_.position.x+deck.now*span-3,mid-15,6,30),Color.WHITE)
	for i in notes.size():
		var c:=note_spot(i,line_,span).get_center()
		shape(PackedVector2Array([c+Vector2(0,-8),c+Vector2(7,0),c+Vector2(0,9),c+Vector2(-7,0)]),NOTE_RED)

func small_map():
	if map_picture==null: return
	var r:=Rect2(units.x-MAP-12,units.y-MAP-12,MAP,MAP)
	boxes.map=r
	picture_round(map_picture,r,CARD)
	var sim=deck.sim
	var land=sim.stage.map
	var full:Vector2=Vector2(land.gx-1,land.gz-1)*LandMap.STEP
	# the objects with buffs, as on the small map of a match: the sign of what lies there, the rim in the colour of who took it or takes it
	if bool(sim.objects.cfg.on):
		for v in sim.objects.view(0,true):
			var c:Vector2=r.position+(v.at-land.org)/full*r.size
			var open_:bool=v.left<=0.
			var who:int=v.holder if open_ else v.owner
			var hue:Color=sim.ink(who) if who>=0 else Color("eaf6fb")
			draw_circle(c*k(),10.5*k(),Color(0,.02,.03,.75),true,-1.,true)
			draw_circle(c*k(),9.*k(),Color(.09,.13,.15) if open_ else hue.darkened(.62),true,-1.,true)
			draw_arc(c*k(),9.*k(),0,TAU,36,Color(hue,.95),1.8*k(),true)
			if open_ or v.soon: command("buff_"+(v.buff if v.buff else "unknown"),c,15.)
	for u in sim.units.values():
		if not u.body.visible: continue
		var p:Vector2=(u.pos()-land.org)/full
		if p.x<0. or p.y<0. or p.x>1. or p.y>1.: continue
		var d:=8. if u.building() else 5.
		rect(Rect2(r.position+p*r.size-Vector2.ONE*d*.5,Vector2.ONE*d),sim.ink(u.team))
	var seen:Vector2=(Vector2(deck.cam.focus.x,deck.cam.focus.z)-land.org)/full
	rim(Rect2(r.position+seen.clamp(Vector2.ZERO,Vector2.ONE)*(r.size-Vector2(28,20)),Vector2(28,20)),2.,Color.WHITE)

# The owner's marks at the left: the time and the beginning of the words, a click goes there.
func note_list(bottom:float,noted:int)->int:
	var shown:=mini(notes.size(),NOTES_SHOWN)
	var r:=Rect2(12,bottom-52-shown*36,330,42+shown*36)
	boxes.notes=r
	slab(r,CARD,DARK,.86)
	rim(r,CARD,Color(NOTE_RED,.5),Color(NOTE_RED,.15))
	say_("Твои метки: %d"%notes.size(),r.position.x+14,r.position.y+20,16,Look.TXT,800)
	if notes.size()>shown: say_("колесо: ещё",r.end.x-14,r.position.y+20,13,Look.DIM,600,1.)
	var mouse:=mouse_at/k()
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

