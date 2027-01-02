extends "res://rts/session.gd"
# A replay on the stage (brief 413): the session of a match with nothing reckoned in it. The match is a puppet: its units are
# made, moved and taken away by the record, and the fog, the camera and the look of a match work on them as ever.
const Film=preload("res://rts/replay/film.gd")
const HullHp=preload("res://rts/hull_hp.gd")
const Tape=preload("res://rts/replay/tape.gd")
const Unit=preload("res://rts/unit.gd")
const Mover=preload("res://auto/mover.gd")
const Crew=preload("res://auto/crew.gd")
const Drone=preload("res://rts/drone.gd")
const Burn=preload("res://rts/burn.gd")
const Ruin=preload("res://rts/ruin.gd")
const State=preload("res://rts/house_state.gd")
const Traits=preload("res://rts/traits.gd")
const JUMP=1500                 # ms: farther than that in one frame is a jump, not a passage of time

var film:Film
var now:=0.                     # ms of the replay
var speed:=1.
var held:=false                 # the camera stands: a mark is being drawn over the picture
var playing:=true
var at:=-1                      # the moment last shown
var live:={}                    # id -> {u or body, state of what was applied}
var wrecks:=[]                  # [node, ms to go]
var next_shot:=0
var felled:={}                  # tree -> down, as shown
var pressed:={}
var left_ore:={}
var a:=PackedInt32Array()
var b:=PackedInt32Array()

func open(main,film_:Film):
	film=film_
	a.resize(Tape.FIELDS)
	b.resize(Tape.FIELDS)
	camera_apart=true
	var sides=[]
	for q in film.head.sides: sides.append({"faction":q.faction,"hq":q.hq,"ally":q.ally,"stance":""})
	day_mode=film.head.get("day","")
	start(main,"bare",0,sides)
	marks.houses=null
	sim.traits=Traits.new(sim,true)
	sim.fleet.water.traits=sim.traits
	sim.rate=speed
	sim.eyes_open=true
	controls.locked="Повтор: приказы не отдаются"
	text.get_parent().visible=false
	# the objects on the flanks: their places are the map's, so an old record has them too, in a light that says nothing
	if not sim.blind and bool(sim.objects.cfg.on): sim.objects.paint()
	# the headquarters stand already: they get the numbers of the record
	var homes={}
	for u in sim.units.values(): homes[u.team]=u
	for t in film.order:
		if t.kind!="house" or t.info[4]!="hq" or not homes.has(t.team): continue
		var u=homes[t.team]
		sim.units.erase(u.id)
		u.id=t.id
		sim.units[u.id]=u
		live[t.id]={"u":u}
	seek(0.)

func advance(dt:float):
	# slower than the match the whole engine is slowed, so that what moves by itself (effects, smoke) slows with the
	# record; `dt` comes slowed too, and the camera and the keys go by real seconds
	if slowed!=1.: dt/=slowed
	dt=minf(dt,.1)
	slow(speed if playing and speed<1. and speed>=.1 else 1.)
	if playing:
		now=minf(now+dt*speed*1000.,film.length)
		if now>=film.length: playing=false
	sim.paused=false
	sim.rate=speed if playing else 0.
	show_moment(int(now),dt*(speed if playing else 0.))
	if not held: cam.update(dt)
	controls.tick(dt)
	sim.look_from()          # what is near the camera: only there are the bars of strength drawn
	marks.update(dt)
	ghost.update()

var slowed:=1.                  # what this deck has set Engine.time_scale to
func slow(k:float):
	if slowed==k: return
	slowed=k
	Engine.time_scale=k
func _exit_tree(): slow(1.)
func finish():
	slow(1.)
	super.finish()
func seek(ms:float):
	now=clampf(ms,0.,film.length)
	at=-1
	show_moment(int(now),0.)

# ---------- one moment ----------
func show_moment(ms:int,dt:float):
	var jumped:=at<0 or ms<at or ms-at>int(JUMP*maxf(1.,speed))
	if jumped: clear_passing()
	sim.clock=ms/1000.
	sim.day.clock=sim.clock
	sim.day.step(0.)
	purses()
	come_and_go(ms,jumped)
	for id in live:
		var t=film.things.get(id)
		if t==null: continue
		match t.kind:
			"tank": tank(id,t,ms,dt,jumped)
			"gate": gate_tank(id,ms)
			"worker": worker(id,t,ms,dt,jumped)
			"house": house(id,t,ms,dt,jumped)
			"drone": drone(id,ms)
	flanks(ms)
	land(ms,jumped)
	if not jumped: effects(at,ms)
	next_shot=film.shots.bsearch_custom(ms,func(row,m): return row[0]<=m,true) if jumped else next_shot
	at=ms
	if dt>0. and not sim.blind:
		sim.flames(dt)
		stage.effects.finish(dt)
		sim.woods.animate(dt)
		sim.drones.animate(dt)
	elif not sim.blind: sim.drones.animate(0.)
	for i in range(wrecks.size()-1,-1,-1):
		if ms<wrecks[i][1] and ms>=wrecks[i][1]-8000: continue
		if is_instance_valid(wrecks[i][0]): wrecks[i][0].queue_free()
		wrecks.remove_at(i)

# What lives only a moment is thrown away at a jump.
func clear_passing():
	for q in wrecks: if is_instance_valid(q[0]): q[0].queue_free()
	wrecks.clear()
	for d in get_tree().get_nodes_in_group("blast27"): d.queue_free()
	for c in get_children_of_ruins(): c.queue_free()
	if stage.effects: stage.effects.cut()
func get_children_of_ruins()->Array: return sim.get_children().filter(func(n): return n.get_script()==Ruin)

func purses():
	var i:=Film.index(film.money,int(now))
	var rows=film.money[maxi(0,i)][1] if film.money else []
	for team in mini(rows.size(),sim.purses.size()):
		var p=sim.purses[team]
		p.minerals=float(rows[team][0])
		p.elements=float(rows[team][1])
		p.tier=rows[team][4]
func account(team:int)->Array:
	var i:=Film.index(film.money,int(now))
	return film.money[maxi(0,i)][1][team] if film.money else [0,0,0,0,1,0,0]

# ---------- who is there ----------
func come_and_go(ms:int,jumped:bool):
	for t in film.order:
		var there:bool=ms>=t.born and ms<t.gone
		if there==live.has(t.id): continue
		if there: make(t,ms)
		else: take_away(t,not jumped and t.killed and ms>=t.gone)

func make(t,ms:int):
	var u=null
	var e:Array=t.info
	match t.kind:
		"tank":
			var body=sim.make_tank(t.team,[e[4],e[5],e[6],e[7]])
			sim.next_id=t.id
			u=sim.add_unit(t.team,"tank",body)
			u.m=mover(body,t.team)
			u.c=Crew.new()
			u.c.tank=body
			u.c.m=u.m
			u.c.team=t.team
			sim.fight.crews.append(u.c)      # for what listens to the guns: the sound, the marks
			sim.fight.of[body]=u.c
			live[t.id]={"u":u,"mods":[e[6],e[7]]}
		"gate":
			live[t.id]={"body":sim.make_tank(t.team,[e[4],e[5],e[6],e[7]])}
		"worker":
			var body=stage.add_worker(e[4],sim.book.worker.mass[e[4]])
			body.rig.set_color(sim.color(t.team))
			body.rig.set_process(false)
			sim.next_id=t.id
			u=sim.add_unit(t.team,e[4],body)
			u.m=mover(body,t.team)
			u.full=sim.book.worker.hp[e[4]]
			u.hp_left=u.full
			live[t.id]={"u":u,"state":""}
		"house":
			# a headquarters is the map's node: taken off the stage (a moment before it was built, or after its fall) it comes back
			if e[4]=="hq":
				var home=dead_homes.get(t.id)
				if home==null: return
				dead_homes.erase(t.id)
				home.alive=true
				sim.units[home.id]=home
				sim.of_body[home.body]=home
				home.body.transform=home.get_meta("rest")
				home.body.show()
				live[t.id]={"u":home}
				sim.unit_added.emit(home)
				return
			var node=load("res://"+e[4]+".tscn").instantiate()
			stage.add_child(node)
			var p:=Vector2(e[5],e[6])/32.
			node.position=stage.place(p)
			node.rotation_degrees.y=e[7]
			node.set_color(sim.color(t.team))
			node.set_process(false)
			node.set_build_progress(0.)
			sim.next_id=t.id
			u=sim.add_unit(t.team,e[4],node)
			u.at=p
			u.half=e[8]/32.
			u.tall=e[9]/32.
			u.progress=0.
			u.full=float(sim.econ.hp[e[4]])
			u.hp_left=u.full*.1
			u.job.yaw=float(e[7])
			u.set_meta("front",sim.works.build.front(float(e[7])))
			sim.works.blocks.add(u.id,sim.works.build.rect_at(p,u.half))
			if sim.woods.view: sim.woods.view.mow(sim.works.build.rect_at(p,u.half).grow(.5))
			if not sim.blind:
				var burn=Burn.new()
				sim.add_child(burn)
				burn.start(u,sim)
			live[t.id]={"u":u}
		"drone":
			var d=Drone.new()
			d.team=t.team
			d.seat=e[4]
			d.full=float(sim.drones.cfg.hp)
			d.hp_left=d.full
			d.lift=float(sim.drones.cfg.lift)
			if not sim.blind: sim.add_child(d.build(sim.color(t.team)))
			sim.drones.list.append(d)
			live[t.id]={"d":d}

func mover(body,team:int):
	var m=Mover.new()
	m.body=body
	m.tank=body as Tank
	m.team=team
	return m

# `boom`: it died on the screen just now, else it is simply not there any more (a jump, a sale, a sight of the past).
func take_away(t,boom:bool):
	var q=live[t.id]
	live.erase(t.id)
	var ms:=int(now)
	if t.kind=="drone":
		sim.drones.list.erase(q.d)
		if q.d.body: q.d.body.queue_free()
		return
	if t.kind=="gate":
		q.body.queue_free()
		return
	var u=q.u
	if u.kind=="hq":                      # its node is the map's: hidden, and shown again by a jump back
		u.set_meta("rest",u.body.transform)
		if boom: sim.works.ruin(u)
		else: u.body.hide()
		sim.units.erase(u.id)
		sim.of_body.erase(u.body)
		sim.unit_gone.emit(u)
		dead_homes[t.id]=u
		return
	var body=u.body
	if u.kind=="tank":
		if boom: sim.died.emit(body)
		sim.works.late.ward.on.erase(u.c)
		sim.fight.crews.erase(u.c)
		sim.fight.of.erase(body)
	u.alive=false
	sim.units.erase(u.id)
	sim.of_body.erase(body)
	if sim.fight.fx and u.kind=="tank":
		sim.fight.fx.stream_forget(body)
		sim.fight.fx.status_clear(body)
	sim.unit_gone.emit(u)
	if u.kind=="tank":
		if boom and not sim.blind:
			body.destroy()
			wrecks.append([body,ms+5500])
		else: body.queue_free()
	elif u.building():
		if boom and not sim.blind:
			if u.kind=="turret": body.douse()
			var r=Ruin.new()
			sim.add_child(r)
			r.start(u,sim)
		else: body.queue_free()
	else:
		if boom and not sim.blind:
			body.destroy()
			wrecks.append([body,ms+5500])
		else: body.queue_free()
var dead_homes:={}

# ---------- machines ----------
static func ang(x:int,y:int,k:float)->float: return lerp_angle(x*TAU/4096.,y*TAU/4096.,k)
func place(body:Node3D,k:float):
	var p:=Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),k)/32.
	var r:=Vector3(ang(a[4],b[4],k),ang(a[3],b[3],k),ang(a[5],b[5],k))
	body.transform=Transform3D(Basis.from_euler(r),p)

func tank(id:int,t,ms:int,dt:float,jumped:bool):
	var q=live[id]
	var u=q.u
	var gear=film.gear.get(id)
	var mods:=[t.info[6],t.info[7]]
	if gear:
		var i:=Film.index(gear,ms)
		if i>=0: mods=[gear[i][1],gear[i][2]]
	if mods!=q.mods: rebuild(u,mods)
	q.mods=mods
	var k:=film.sample(id,ms,a,b)
	if k<0.: return
	var body:Tank=u.body
	var before:=body.position
	place(body,k)
	body.turret.rotation.y=ang(a[6],b[6],k)
	body.turret.rotation.x=wrapf(ang(a[7],b[7],k),-PI,PI)
	body.visual.rotation.z=wrapf(ang(a[8],b[8],k),-PI,PI)
	body.visual.position.y=lerpf(a[9],b[9],k)/32.
	body.hp=body.max_hp*a[10]/200.
	var store:=sim.works.late.ward.on as Dictionary
	var wards=film.wards.get(id)
	var kept:int=wards[Film.index(wards,ms)][1] if wards and Film.index(wards,ms)>=0 else 0
	if kept>0: store[u.c]={"left":kept/200.,"full":1.,"till":INF}
	elif not store.is_empty(): store.erase(u.c)
	var flags:=a[11]
	body.down=flags&1!=0
	u.c.firing=flags&8!=0 and playing
	u.m.p=Vector2(body.position.x,body.position.z)
	var on:=-body.basis.z
	u.m.dir=Vector2(on.x,on.z).normalized()
	var step:=body.position-before
	body.speed=on.dot(step)/dt if dt>0. and not jumped and step.length()<3. else 0.
	u.m.v=u.m.dir*body.speed
	if sim.blind: return
	if flags!=q.get("flags",0):
		q.flags=flags
		body.heat=.6 if flags&2 else (-.6 if flags&4 else 0.)
		if sim.fight.fx:
			sim.fight.fx.status_update(body,"burn",flags&2!=0)
			sim.fight.fx.status_update(body,"freeze",flags&4!=0)
	if sim.fight.fx and body.turret_type in ["flamethrower","freeze","isida"]:
		var on_:=flags&8!=0 and playing
		var to:=Vector3.ZERO
		var jet=film.jets.get(id)
		if on_ and jet:
			var i:=Film.index(jet,ms)
			if i>=0: to=jet[i][1]
		if on_ or q.get("jet",false): sim.fight.fx.stream_update(body,on_,body.weapon_range,to,"heal" if flags&16 else "damage")
		q.jet=on_
	if body.visible and dt>0.:
		stage.effects.tank(body,dt)
		if body.own(): body.live(dt,"grass")
	else: body.ride_belt()

# A level taken: the same machine in the new armour.
func rebuild(u,mods:Array):
	var t=u.body
	if sim.fight.fx:
		sim.fight.fx.stream_forget(t)
		sim.fight.fx.status_clear(t)
	t.lean.get_parent().remove_child(t.lean)
	t.lean.queue_free()
	t.meshes.clear()
	t._muzzle_anchor=null
	t.setup(t.hull_type,t.turret_type,t.faction_color,mods[0],mods[1])
	t.max_hp=HullHp.full(sim.hulls,t.hull_type,t.hull_mod)
	t.equip()

func gate_tank(id:int,ms:int):
	var k:=film.sample(id,ms,a,b)
	if k<0.: return
	place(live[id].body,k)
	var u=sim.units.get(id-2000000)
	if u: live[id].body.visible=sim.eyes_open or u.body.visible

func worker(id:int,_t,ms:int,dt:float,jumped:bool):
	var q=live[id]
	var u=q.u
	var k:=film.sample(id,ms,a,b)
	if k<0.: return
	var body=u.body
	var before:Vector3=body.position
	place(body,k)
	u.hp_left=u.full*a[10]/200.
	u.m.p=Vector2(body.position.x,body.position.z)
	var on:Vector3=-body.basis.z
	u.m.dir=Vector2(on.x,on.z).normalized()
	var state:String=["","to site","turn","back","build","leave","dig","dump"][clampi(a[11],0,7)]
	var was:String=q.state
	q.state=state
	if u.kind=="harvester":
		var harvest=sim.works.harvest
		var dep=sim.works.deposits.list[a[7]] if a[7]>=0 and a[7]<sim.works.deposits.list.size() else null
		if state=="dig" and dep==null: state=""
		var load_:float=a[6]/100.*harvest.capacity(u)
		var long:=float(sim.econ.get("scoop_time" if state=="dig" else "dump_time",1.))
		u.job.state=state
		u.job.dep=dep
		u.job.load=load_
		u.job.t=lerpf(a[8],b[8],k)/20.*long
		if state!=was or jumped:
			body.rig.set_load(a[6])
			if not body.rig.has_method("follow"):
				body.rig.action=""
				if state=="dig": body.rig.mine()
				elif state=="dump": body.rig.unload()
		elif state!="dig": body.rig.set_load(a[6])
	elif state!=was or (jumped and state=="build"):
		if was=="build" and body.rig.action!="": body.rig.stop()
		if state=="build" and not sim.blind:
			var site=nearest_site(u)
			if site: body.rig.raise(site.body,float(sim.econ.time[site.kind]))
	if sim.blind: return
	var step:Vector3=body.position-before
	if dt>0.:
		body.rig._process(dt)
		if not jumped and step.length()<3. and body.visible: body.step(stage.effects,dt)

func nearest_site(w):
	var best=INF
	var pick=null
	for u in sim.units.values():
		if u.team!=w.team or not u.building() or u.progress>=1. or u.kind=="hq": continue
		var d:float=u.at.distance_squared_to(w.pos())
		if d<best:
			best=d
			pick=u
	return pick

func drone(id:int,ms:int):
	var d=live[id].d
	var k:=film.sample(id,ms,a,b)
	if k<0.: return
	d.at=Vector2(lerpf(a[0],b[0],k),lerpf(a[2],b[2],k))/32.
	d.mending=a[11]!=0
	d.target=sim.units.get(a[6])
	if d.target==null: d.mending=false

# ---------- houses ----------
func house(id:int,_t,ms:int,dt:float,jumped:bool):
	var q=live[id]
	var u=q.u
	var rows=film.states.get(id)
	if rows:
		var i:=Film.index(rows,ms)
		if i>=0 and (jumped or q.get("row",-1)!=i):
			apply_house(u,q,rows[i],jumped)
			q.row=i
	if not sim.blind and dt>0. and u.body.has_method("advance") and u.body.visible: u.body.advance(dt)

# [ms, built of 200, strength of 200, lamps, states, tier, level, aim, lamp of the laboratory, factory, reactor]
func apply_house(u,q:Dictionary,r:Array,jumped:bool):
	var body=u.body
	var progress:float=r[1]/200.
	if jumped or u.progress!=progress:
		u.progress=progress
		body.set_build_progress(progress)
	u.hp_left=u.full*r[2]/200.
	if body.has_method("set_tier") and r[5]>0 and body.tier!=r[5]: body.set_tier(r[5])
	if body.has_method("hurt"):
		body.hurt(1.-r[2]/200.)
		body.weather(sim.clock)
	if "working" in body: body.working=r[3]&1!=0
	if "powered" in body: body.powered=r[3]&2!=0
	var shown:Dictionary=r[4]
	for k in State.of(body):
		if not shown.has(k): State.off(body,k)
	for k in shown:
		if State.of(body).get(k)!=shown[k]: State.put(body,k,shown[k],not jumped)
	if u.kind=="laboratory" and body.has_method("set_section"): body.set_section(r[8],jumped)
	if u.kind=="turret" and progress>=1.:
		var level:int=r[6]/100
		var grow:int=r[6]%100
		u.job.level=level
		if level==2 and body.rank!=2: body.set_level(2)
		elif level==1 and body.rank!=1: body.set_level(1)
		elif level==1 and grow>0: body.follow(grow/99.,r[7]/20.)
		u.job.aim=wrapf(deg_to_rad(u.job.yaw)+r[7]/20.,-PI,PI)
		body.aim(Vector2(r[7]/20.,0.))
	if u.kind in ["factory","hq"] and body.has_method("start_production"):
		var busy:bool=r[9]==1 or r[9]==2
		if busy!=q.get("busy",false):
			q.busy=busy
			if busy: body.start_production()
			else: body.finish_production()
	if u.kind=="reactor" and not sim.blind:
		var fire:int=r[10]
		if fire>=0:
			if not q.get("lit",false): body.ignite()
			body.danger(fire/20.)
		elif q.get("lit",false): body.reset()
		q.lit=fire>=0

# What the objects hold and whose buffs work, as rts/objects.gd keeps it: its picture and its words read it from there.
func flanks(ms:int):
	var things=sim.objects
	for i in film.pads:
		if i>=things.pads.size(): continue
		var p=things.pads[i]
		var r:Array=film.pad_at(i,ms)
		p.buff=r[0]
		p.owner=r[1]
		p.holder=r[2]
		p.hold=r[3]*float(things.cfg.capture)
		p.wait=r[4]
	things.effects.clear()
	for key in film.buffs:
		var j:=Film.index(film.buffs[key],ms)
		if j<0: continue
		var r:Array=film.buffs[key][j]
		var left:int=r[1]-(ms-r[0])
		var id:String=key.get_slice(":",1)
		if left>0 and things.cfg.buffs.has(id): things.effects.append({"team":key.get_slice(":",0).to_int(),"buff":id,"key":"","mult":1.,"left":left/1000.,"by":r[2]})

# ---------- the land ----------
func land(ms:int,jumped:bool):
	var woods=sim.woods
	for i in film.trees:
		var rows=film.trees[i]
		var j:=Film.index(rows,ms)
		var down:bool=j>=0 and rows[j][1]!=0
		if down==felled.get(i,false) or i<0 or i>=woods.list.size(): continue
		felled[i]=down
		var tree=woods.list[i]
		if down:
			tree.state=woods.STANDS
			woods.fell(i,rows[j][2])
		else:
			tree.state=woods.STANDS
			tree.hp=woods.strength(tree.kind)
			woods.ground(i,true)
			if woods.view: woods.view.stand(i)
	woods.lying.clear()          # nothing grows by itself here
	for i in film.bushes:
		var rows=film.bushes[i]
		var j:=Film.index(rows,ms)
		var flat:bool=j>=0 and rows[j][1]!=0
		if flat==pressed.get(i,false) or i<0 or i>=woods.bushes.size(): continue
		pressed[i]=flat
		if flat: woods.press(i,Vector2.ZERO)
		elif woods.view: woods.view.bush_back(i)
	var list=sim.works.deposits.list
	for i in film.ore:
		var rows=film.ore[i]
		var j:=Film.index(rows,ms)
		var left:int=rows[j][1] if j>=0 else 64
		if left==left_ore.get(i,64) or i<0 or i>=list.size(): continue
		left_ore[i]=left
		list[i].dead=left==0
		if is_instance_valid(list[i].node): list[i].node.set_amount(left/64.)

# ---------- what is only seen once ----------
func effects(from:int,to:int):
	var i:int=film.shots.bsearch_custom(from,func(row,m): return row[0]<=m,true)
	while i<film.shots.size() and film.shots[i][0]<=to:
		var e:Array=film.shots[i]
		i+=1
		if sim.blind: continue
		var q=live.get(e[2])
		match e[1]:
			"shot","charge":
				if q==null or not q.has("u") or not q.u.combat() or not q.u.body.visible or not sim.fight.fx: continue
				var t:Tank=q.u.body
				if e[1]=="charge":
					sim.fight.fx.charge(t)
					continue
				q.u.c.shots+=1
				t.muzzle_side*=-1
				sim.fight.fx.shot(t,e[3],null,Callable(),false)
				t.show_life()
				t.gun_life.y=1.
			"tsh":
				if q and q.has("u") and q.u.kind=="turret" and q.u.progress>=1. and q.u.body.visible:
					q.u.body.aim_at(stage.place(e[3])+Vector3.UP*1.2)
					q.u.body.shoot()
			"late":
				if q and q.has("u") and q.u.kind=="reactor" and e[3]=="blast": q.u.body.explode()
