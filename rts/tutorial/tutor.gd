extends Node
# The training: lessons on top of a usual match (brief 293). A lesson is a file of data beside this one (t1_2_builder.gd),
# their order is lessons.gd: a lesson of T2 is one more file and one more line there.
#
# A lesson: {id, title, about, needs:[kinds that must stand], tanks:[[hull,gun],..], begin:func(t), steps:[..]}
# A step:   {id, say, face, good, again, more, keys:[names of hotkeys.json], done:func(t)->bool, show:func(t)->target,
#            cost: money it takes, wait: true when there is nothing to press, start:func(t), least: seconds it stays}
# `done` asks what has happened, never which button was pressed: any way counts, and what was done before is counted at once.
# In the texts {name} is the key of that name.
const Journal=preload("res://rts/journal.gd")
const Lessons=preload("res://rts/tutorial/lessons.gd")
const Plate=preload("res://rts/tutorial/plate.gd")
const Spot=preload("res://rts/tutorial/spot.gd")
const Feed=preload("res://rts/ui/feed.gd")
const AGAIN=20.             # seconds without a step forward till it is said in other words
const MORE=45.              # and till it is told in full
const PRAISE=1.5            # how long "well done" stands at least, a long one stays till it is read
const POOR=3.               # seconds without the money for a step till it is given
var shell
var session
var sim
var hud
var cam
var ctl
var sel
var me=0
var layer=CanvasLayer.new()
var plate=Plate.new()
var spot=Spot.new()
var lesson=0
var step=-1
var steps=[]
var told=0                  # 0 said once, 1 in other words, 2 in full
var idle=0.                 # seconds of the player's time without a step forward
var lived=0.                # of this step
var resting=0.              # praise is on the screen
var trouble=0.              # words about something given back
var poor=0.
var over=false
var mark=""                 # what is being shown, to see that the player gets on
var target={}
var flags={}                # what the player has done, see did()
var memory={}               # what lessons keep between their steps
var spots={}                # building type -> where it is best put
var hidden_at=0.

func start(the_shell,from:=0):
	shell=the_shell
	session=shell.session
	sim=session.sim
	hud=shell.hud
	cam=session.cam
	ctl=session.controls
	sel=session.selection
	me=sel.team
	layer.layer=6          # over the plates of the game, under the pages of the menu
	add_child(layer)
	spot.tutor=self
	layer.add_child(spot)
	plate.hud=hud
	plate.rises=Vector2(0,14)
	plate.visible=false
	layer.add_child(plate)
	hud.panes.append(plate)      # it is measured, scaled and closes the field under itself as any other plate
	plate.asked.connect(ask)
	ctl.issued.connect(issued)
	sel.changed.connect(chosen)
	was_goal=cam.goal
	was_size=cam.goal_size
	quiet_rescue()
	begin(from)
# The commander himself gives a new builder at once: the free one of the headquarters would be the second (way_out in produce.gd).
func quiet_rescue():
	var saved=sim.works.produce.rescued
	while saved.size()<=me: saved.append(false)
	saved[me]=true

# ---------- lessons and steps ----------
func now()->Dictionary: return steps[step] if step>=0 and step<steps.size() else {}
func begin(n:int):
	lesson=n
	var l=Lessons.LIST[n].lesson()
	steps=l.steps
	step=-1
	supply(l,true)
	if l.has("begin"): l.begin.call(self)
	Journal.note("обучение","урок %d «%s» начат"%[n+1,l.title])
	next()
func next():
	while true:
		step+=1
		if step>=steps.size(): break
		lived=0.
		if now().has("start"): now().start.call(self)
		if now().get("least",0.)>0. or not now().done.call(self): break
		Journal.note("обучение","шаг %s засчитан сразу"%now().id)
	told=0
	idle=0.
	lived=0.
	resting=0.
	poor=0.
	mark=""
	if step>=steps.size():
		finish()
		return
	Journal.note("обучение","шаг %s начат"%now().id)
	show_words()
func finish():
	Journal.note("обучение","урок %d пройден"%[lesson+1])
	shell.profile.learned(Lessons.LIST[lesson].lesson().id)
	if lesson+1<Lessons.LIST.size(): begin(lesson+1)
	else: end()
func end():
	over=true
	target={}
	hud.refresh()
	plate.feed({"face":"glad","name":Lessons.NAME,"title":"Обучение пройдено","text":Lessons.END,"keys":[],"part":1.,"steps":0,"at":0,"buttons":[["easy","Сыграть с лёгким ботом"],["menu","В меню"]]})
# The headquarters of one side is down (shell.finish).
func ended(won:bool):
	if won:
		shell.profile.learned(Lessons.LIST[lesson].lesson().id)
		Journal.note("обучение","вражеский штаб снесён")
		end()
	else:
		over=true
		target={}
		plate.feed({"face":"alarm","name":Lessons.NAME,"title":"Штаб потерян","text":Lessons.LOST,"keys":[],"part":0.,"steps":0,"at":0,"buttons":[["again","Начать урок заново"],["menu","В меню"]]})
func ask(id:String):
	match id:
		"skip":
			Journal.note("обучение","шаг %s пропущен"%now().get("id",""))
			if now().has("skip"): now().skip.call(self)
			next()
		"leave":
			Journal.note("обучение","выход из обучения на шаге %s"%now().get("id",""))
			shell.open_menu()
		"menu": shell.open_menu()
		"again": shell.teach(lesson)
		"easy": shell.play_easy()

func leave():
	set_process(false)
	session=null
	layer.hide()
	if is_instance_valid(hud): hud.panes.erase(plate)
	queue_free()

# ---------- the words ----------
func words(text:String)->String:
	for name in ctl.keys: if "{"+name+"}" in text: text=text.replace("{"+name+"}",key(name))
	return text
func key(name:String)->String:
	var k:String=OS.get_keycode_string(ctl.keys[name]) if ctl.keys.has(name) else name
	return {"Left":"←","Right":"→","Up":"↑","Down":"↓"}.get(k,Feed.key(k))
func show_words(text:="",face:=""):
	var s=now()
	if text=="":
		text=s.say if told==0 else s.get("again",s.say) if told==1 else s.get("more",s.get("again",s.say))
		if told and face=="" and s.get("face","")!="alarm": face="point"
	plate.feed({"face":face if face else s.get("face","calm"),"name":Lessons.NAME,"title":"Урок %d из %d · %s"%[lesson+1,Lessons.LIST.size(),Lessons.LIST[lesson].lesson().title],
		"text":words(text),"keys":s.get("keys",[]).map(key),"part":0.,"steps":steps.size(),"at":step,"buttons":[]})

# ---------- time ----------
func _process(dt):
	if session==null or not is_instance_valid(session) or shell.building: return
	layer.visible=hud.visible
	if not hud.visible or sim.paused: return
	place()
	if over: return
	watch()
	if resting>0.:
		resting-=dt
		if resting<=0.: next()
		return
	if trouble>0.:
		trouble-=dt
		if trouble<=0.: show_words()
	lived+=dt
	var s=now()
	if s.is_empty(): return
	if lived>=s.get("least",0.) and s.done.call(self):
		praise(s)
		return
	target=s.show.call(self) if s.has("show") else {}
	var here=str(target.get("id",""))
	if here!=mark:
		mark=here
		idle=0.
	if not s.get("wait",false):
		idle+=dt
		var want=2 if idle>=MORE else 1 if idle>=AGAIN else 0
		if want>told or (want==0 and told>0):
			told=want
			if want: Journal.note("обучение","шаг %s: повтор %d"%[s.id,want])
			show_words()
			spot.ping()
	keep(dt,s)
func praise(s:Dictionary):
	Journal.note("обучение","шаг %s сделан за %.0f с"%[s.id,lived])
	target={}
	if s.get("good",""):
		resting=clampf(.8+words(s.good).length()*.04,PRAISE,4.)
		show_words(s.good,"glad")
	else: next()
# Over the small map at the left: it covers no button there. Groups and the alarm stand between them.
func place():
	if not plate.visible: return
	var y=hud.screen.y/hud.k-hud.MARGIN-hud.minimap.units.y-8.
	for p in [hud.groups,hud.alarm]: if p.visible: y=minf(y,p.home.y/hud.k-8.)
	plate.put(Vector2(hud.MARGIN,y-plate.units.y))

# ---------- nothing leads to a dead end ----------
func keep(dt:float,s:Dictionary):
	var given=supply(Lessons.LIST[lesson].lesson(),false)
	if given:
		trouble=5.
		show_words(given,"alarm")
		Journal.note("обучение","возвращено: "+given)
	var purse=sim.purses[me]
	poor=poor+dt if purse.minerals<float(s.get("cost",0)) else 0.
	if poor>=POOR:
		purse.minerals=float(s.cost)
		poor=0.
		trouble=5.
		show_words(Lessons.MONEY,"calm")
		Journal.note("обучение","возвращено: деньги на шаг "+s.id)
# What the lesson stands on is there. `quiet` at its start: a lesson opened from the menu finds its base ready.
func supply(l:Dictionary,quiet:bool)->String:
	var given=""
	var hq=sim.bases[me]
	if hq==null or not hq.alive: return ""
	var out:Vector2=hq.get_meta("front")
	var side=Vector2(-out.y,out.x)
	for kind in l.get("needs",[]):
		if kind in ["builder","harvester"]:
			if mine(kind).is_empty():
				sim.spawn_worker(me,kind,hq.at+out*11.+side*(5. if kind=="builder" else -4.),out)
				given=Lessons.BACK[kind]
		elif mine(kind).is_empty() and not planned(kind):
			raise(kind)
			given=Lessons.BACK["house"]
	var tanks=l.get("tanks",[])
	if tanks and army().size()<(tanks.size() if quiet else 1):
		var at=group_spot(hq,out,side,tanks.size())
		# A lesson opened from the menu: the tanks the match gave at the start join the group, the rest come new.
		# Gone on to from the lesson before it: his own tanks stay where he led them, the new ones find a free spot nearby.
		var fresh:bool=sim.clock<3.
		var have=army()
		for i in tanks.size():
			var p:Vector2=at+side*(4.-i*4.)
			if i<have.size():
				if fresh: move_to(have[i],p,out)
			elif fresh: spawn_at(tanks[i],p,out)
			else: sim.spawn_tank(me,[tanks[i][0],tanks[i][1],0,0],p,out)
		given=Lessons.BACK["tank"]
	return "" if quiet else given
# A new tank on the very spot that was checked: spawn_tank would look for a free spot itself, and may take another one.
func spawn_at(kit:Array,p:Vector2,dir:Vector2):
	var t=sim.make_tank(me,[kit[0],kit[1],0,0])
	var m=sim.fleet.add(t,me,p,dir)
	m.lane=sim.rng.randf_range(-.95,.95)
	return sim.enlist_tank(me,t,m)
func move_to(u,p:Vector2,dir:Vector2):
	# the spot was checked by clear_group, it is taken as it is
	u.m.p=p
	u.m.anchor=p
	u.m.v=Vector2.ZERO
	u.m.dir=dir
	sim.fleet.place(u.m)          # the model follows its mover
# The group of tanks stands on the ground ahead of the headquarters. It moves to the right of the screen until the plate
# of the commander (its right edge plus 30 px) is clear of every tank. "Right" is measured by the camera, not guessed.
# With no room on the right it stands where it always did.
func group_spot(hq,out:Vector2,side:Vector2,n:int)->Vector2:
	var base:Vector2=hq.at+out*17.
	var edge:float=(Plate.WIDE+hud.MARGIN)*interface_scale()+30.
	# the rightmost way on the screen first, in front of the headquarters; behind it only when the front has no room
	for front_only in [true,false]:
		for d in screen_ways(hq.at,out,front_only):
			for step in range(0,31):
				var at:Vector2=base+d*float(step)
				if clear_group(at,side,n,edge): return at
	return base
# Ground directions sorted by where they lead on the screen, to the right first. `front_only`: only those in front of the headquarters.
func screen_ways(at:Vector2,out:Vector2,front_only:bool)->Array:
	var x0:float=cam.project(shell.world.place(at)).x
	var ways:Array=[]
	for i in 16:
		var d:=Vector2.RIGHT.rotated(TAU*i/16.)
		if front_only and d.dot(out)<0.: continue
		ways.append([cam.project(shell.world.place(at+d*10.)).x-x0,d])
	ways.sort_custom(func(a,b): return a[0]>b[0])
	return ways.map(func(w): return w[1])
# The scale of the interface as the player set it. hud.k is only worked out at the next layout, so it is not read here.
func interface_scale()->float:
	var s:=screen_size()
	return minf(s.y/1080.,s.x/1500.)*shell.options.zoom
func screen_size()->Vector2: return hud.screen
func clear_group(at:Vector2,side:Vector2,n:int,edge:float)->bool:
	for i in n:
		var p:=at+side*(4.-i*4.)
		if sim.field.space(p)<=1.5: return false          # the ground there is taken: water, wall, slope
		var r:Rect2=tank_screen(p)
		if r.position.x<edge or r.end.x>screen_size().x: return false
		if not free_of_buildings(p): return false
	return true
# No tank of the group stands closer than 4 m to a building of either side, the headquarters and the enemy's included.
func free_of_buildings(p:Vector2)->bool:
	for u in sim.units.values():
		if u.alive and u.building() and p.distance_to(u.pos())<u.half+4.: return false
	return true
# A rough screen box of a tank standing at p: three metres around and a metre and a half high.
func tank_screen(p:Vector2)->Rect2:
	var out:=Rect2()
	var first:=true
	for dx in [-3.,3.]:
		for dz in [-3.,3.]:
			var w:Vector3=shell.world.place(p+Vector2(dx,dz))
			for s in [cam.project(w),cam.project(w+Vector3.UP*1.5)]:
				if first:
					out=Rect2(s,Vector2.ZERO)
					first=false
				else: out=out.expand(s)
	return out
func raise(kind:String):
	var build=sim.works.build
	var cell=build.cell_of(best_place(kind))
	var u=sim.works.raise_building(me,kind,build.centre(cell),build.auto_yaw(me,kind,cell),0.)
	u.progress=1.
	u.hp_left=u.full
	u.seen_hp=u.full
	u.body.set_build_progress(1.)
	sim.works.finished_building(u)
	spots.clear()

# ---------- what lessons ask about ----------
func mine(kind:String)->Array: return sim.units_of(me).filter(func(u): return u.kind==kind and u.alive)
func ready_(kind:String)->bool: return mine(kind).any(func(u): return u.progress>=1.)
func planned(kind:String)->bool: return sim.works.build.plans.any(func(p): return p.team==me and p.type==kind)
func going(kind:String)->bool: return planned(kind) or not mine(kind).is_empty()      # ordered, being built or ready
func army()->Array: return sim.units_of(me).filter(func(u): return u.combat() and u.alive)
func tanks(hull:String,gun:="")->Array: return army().filter(func(u): return u.kind=="tank" and u.body.hull_type==hull and (gun=="" or u.body.turret_type==gun))
func picked(kind:String)->bool: return sel.own() and sel.picked.any(func(u): return u.kind==kind)
func did(name:String,times:=1)->bool: return flags.get(name,0)>=times
func does(name:String,n:=1): flags[name]=flags.get(name,0)+n
func forget(names:Array): for n in names: flags.erase(n)
func home()->Vector2: return sim.bases[me].at
func money()->float: return sim.purses[me].minerals

# ---------- what is pointed at ----------
# The middle of a link of the commander's own plate, for the checks.
func zone_at(id:String)->Vector2: return plate.position+plate.zone_of(id).rect.get_center()*plate.k()
# {id, kind:"zone", rect in pixels} or {id, kind:"ground", at, r}
func zone(id:String)->Dictionary:
	for p in hud.panes:
		if p==plate or not p.visible: continue
		var z=p.zone_of(id)
		if z: return {"id":id,"kind":"zone","rect":Rect2(p.position+z.rect.position*p.k(),z.rect.size*p.k()),"key":z.key}
	return {}
func pane(p,id:String)->Dictionary: return {"id":id,"kind":"zone","rect":Rect2(p.position,p.units*p.k()),"key":"","soft":true} if p.visible else {}
func on(u,r:=0.)->Dictionary: return {"id":"unit%d"%u.id,"kind":"ground","at":u.pos(),"r":r if r>0. else (u.half*1.45 if u.building() else 3.2)} if u else {}
func ground(at:Vector2,r:=4.)->Dictionary: return {"id":"%d,%d"%[at.x,at.y],"kind":"ground","at":at,"r":r}
func first(list:Array): return list[0] if list else null
func nearest(list:Array,p:Vector2):
	var best=null
	for u in list: if best==null or u.pos().distance_to(p)<best.pos().distance_to(p): best=u
	return best
# The whole way to a new building: the builder, the menu, the house, the place.
func to_build(kind:String)->Dictionary:
	if ctl.mode=="place" and ctl.place_type==kind: return ground(best_place(kind),sim.works.build.cfg.size[kind][0]*1.3)
	if not picked("builder"): return on(first(mine("builder")))
	var z=zone("cmd:build_"+kind)
	return z if z else zone("cmd:build_menu")
# While a house goes up: first the counter of energy, then the house itself; a site left alone calls the builder back.
func energy_or_site(kind:String)->Dictionary:
	var site=first(mine(kind))
	if site and lived>8.: return on(site)
	var p=hud.resources
	var z=p.zone_of("energy")
	if not p.visible or z==null: return {}
	return {"id":"energy","kind":"zone","rect":Rect2(p.position+z.rect.position*p.k(),z.rect.size*p.k()),"key":"","soft":true}
func part_of(p,id:String)->Dictionary:
	var z=p.zone_of(id) if p.visible else null
	return {"id":id,"kind":"zone","rect":Rect2(p.position+z.rect.position*p.k(),z.rect.size*p.k()),"key":"","soft":true} if z else {}
func near_home()->bool: return Vector2(cam.goal.x,cam.goal.z).distance_to(home())<16.
# A deposit of a good size beside the headquarters, all of it on the screen, the same one through the whole lesson.
func at_ore()->Dictionary:
	var d=memory.get("ore")
	if d==null or d.gone:
		d=ore_near(ahead(12.,18.),1.6)
		memory.ore=d
	return ground(d.at,d.r+1.6) if d!=null else {}
func ordered(hull:String,gun:String)->bool: return mine("factory").any(func(f): return f.job.queue.any(func(q): return q is Dictionary and q.get("hull","")==hull and q.get("gun","")==gun))
func enough(n:int)->bool: return army().size()+mine("factory").reduce(func(a,f): return a+f.job.queue.filter(func(q): return q is Dictionary and q.has("hull")).size(),0)>=n
func at_army()->Dictionary:
	var u=nearest(army(),Vector2(cam.goal.x,cam.goal.z))
	if u==null: return {}
	# one ring round all who stand together
	var near=army().filter(func(v): return v.pos().distance_to(u.pos())<12.)
	var mid:Vector2=near.reduce(func(a,v): return a+v.pos(),Vector2.ZERO)/near.size()
	return {"id":"army","kind":"ground","at":mid,"r":near.reduce(func(a,v): return maxf(a,v.pos().distance_to(mid)),0.)+3.4}
# The same with an arrow to one more place: what is pressed now and where it all leads.
func also(aim:Dictionary,at:Vector2)->Dictionary:
	if aim: aim.also=at
	return aim
# Buttons side by side under one light.
func zones(ids:Array)->Dictionary:
	var out={}
	for id in ids:
		var z=zone(id)
		if z.is_empty(): continue
		if out: out.rect=out.rect.merge(z.rect)
		else: out=z
	if out: out.key=""
	return out
# A free place in front of the headquarters, so far and so much aside.
func ahead(far:float,aside:=0.)->Vector2:
	var out:Vector2=sim.bases[me].get_meta("front")
	var p=home()+out*far+Vector2(-out.y,out.x)*(aside+8.)
	var free=sim.open_spot(p)
	return free if free.is_finite() else p
var foe:
	get: return range(sim.sides.size()).filter(func(n): return sim.hostile(me,n))[0]
# Raiders come out of the fog up the road and stop at the foot of the hill, where they do not see who stands on it. The road
# is clear of trees: a click of "attack" by a tree means the tree (controls.gd, target).
func guests(n:int):
	memory.guests=[]
	for i in n:
		var u=sim.spawn_tank(foe,["wasp","smoky",0,0],ahead(98.+i*6.,-28.),Vector2.UP)
		if u==null: continue
		u.body.hp=u.body.max_hp*.8
		u.seen_hp=u.body.hp
		sim.orders.issue(foe,[u],{"type":"move","point":ahead(68.+i*6.,-28.)},false)
		sim.orders.issue(foe,[u],{"type":"hold"},true)
		memory.guests.append(u)
func guests_left()->Array: return memory.get("guests",[]).filter(func(u): return u.alive)
func fighting()->bool: return army().any(func(u): return u.order.type in ["attack","attack_move"])
func worst():
	var list=army()
	list.sort_custom(func(a,b): return a.body.hp/a.body.max_hp<b.body.hp/b.body.max_hp)
	return list[0] if list and list[0].body.hp<list[0].body.max_hp*.95 else null
# Whom to take out of the fight; if all came out whole, one of them gets a dent for the lesson.
func dented():
	if worst()==null and army():
		var u=army()[0]
		u.body.hp=u.body.max_hp*.55
		u.seen_hp=u.body.hp
	return worst()
# The most experienced one gets what it lacks to its first level.
func season():
	var list=army().filter(func(u): return u.ups==0)
	list.sort_custom(func(a,b): return a.xp>b.xp)
	memory.pupil=list[0] if list else null
	if list: list[0].xp=maxf(list[0].xp,float(sim.econ.xp.steps[0]))
func grown()->bool:
	if memory.get("pupil")!=null and not memory.pupil.alive: season()
	return memory.get("pupil")==null or army().any(func(u): return u.ups>0)
# The rival of the last lesson: a third of a headquarters and a pair on guard.
func weaken():
	var hq=sim.bases[foe]
	hq.hp_left=minf(hq.hp_left,hq.full/3.)
	hq.seen_hp=hq.hp_left
	var out:Vector2=hq.get_meta("front")
	var guard=sim.units_of(foe).filter(func(u): return u.combat()).size()
	for i in range(guard,2):
		var u=sim.spawn_tank(foe,["wasp","smoky",0,0],hq.at+out*17.+Vector2(-out.y,out.x)*(i*5.),out)
		if u: sim.drill.start(u,{"type":"hold"})
func enemy_home()->Dictionary:
	if ctl.mode=="attack_move":
		var p=hud.minimap.position+hud.minimap.spot(sim.bases[foe].at)
		return {"id":"foe_map","kind":"zone","rect":Rect2(p-Vector2.ONE*13.*hud.k,Vector2.ONE*26.*hud.k),"key":""}
	return {} if fighting() else zone("cmd:attack_move")
# The factory and what is chosen in it.
func to_make(hull:String,gun:String)->Dictionary:
	if not picked("factory"): return on(first(mine("factory")))
	if ctl.kit.hull!=hull: return zone("cmd:hull_"+hull)
	if ctl.kit.gun!=gun: return zone("cmd:gun_"+gun)
	return zone("cmd:assemble")
# A good place for a house: by the headquarters, a separator between it and the ore. Looked for once.
func best_place(kind:String)->Vector2:
	var build=sim.works.build
	if spots.has(kind) and build.can_build(me,kind,build.cell_of(spots[kind]),-1.,false)=="": return spots[kind]
	var from=home()
	var hq=sim.bases[me]
	var out:Vector2=hq.get_meta("front")
	if kind=="separator":
		var d=ore_near(from)
		if d!=null: from=from.lerp(d.at,.62)
	elif kind=="powerplant": from+=Vector2(-out.y,out.x)*build.hand(me)*20.
	# in the open before the headquarters: the whole of it is on the screen and no plate lies over it
	else: from+=Vector2(out.y,-out.x)*14.+out*9.
	var c=build.cell_of(from)
	var near=[]
	for x in range(-9,10): for y in range(-9,10): near.append(Vector2i(x,y))
	near.sort_custom(func(a,b): return a.length_squared()<b.length_squared())
	for off in near:
		if build.can_build(me,kind,c+off,-1.,false)=="":
			spots[kind]=build.centre(c+off)
			return spots[kind]
	return from
func ore_near(p:Vector2,least:=0.):
	var best=null
	for o in session.stage.map.ores: if not o.gone and o.r>=least and (best==null or o.at.distance_to(p)<best.at.distance_to(p)): best=o
	return best

# ---------- what the player does ----------
var was_goal=Vector3.ZERO
var was_size=0.
var panned=0.
func watch():
	var way=Vector2(cam.goal.x-was_goal.x,cam.goal.z-was_goal.z).length()
	if way>.01:
		if way<9.: panned+=way
		else: does("jump")          # the small map or a key
		if panned>14.:
			panned=0.
			does("pan")
	if cam.goal_size<was_size-.5: does("nearer")
	elif cam.goal_size>was_size+.5: does("farther")
	was_goal=cam.goal
	was_size=cam.goal_size
func issued(list:Array,o:Dictionary,queued:bool,r:Dictionary):
	if r.done.is_empty(): return
	var armed=list.filter(func(u): return u.combat())
	if armed.is_empty():
		does("work:"+o.type)
		return
	does(o.type)
	if queued: does("queued")
	if o.type in ["move","attack_move","attack"]: memory[o.type]=o.get("point",o.target.pos() if o.has("target") else Vector2.ZERO)
func chosen():
	if not sel.own(): return
	var n=sel.picked.filter(func(u): return u.combat()).size()
	if ctl.boxing and n>1: does("box")
	if n>1 and n==army().size(): does("everybody")
