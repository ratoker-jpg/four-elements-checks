extends RefCounted
# The viewing platform (brief 279): everything of T1 in rows on a flat place of a map. The things are those of
# the match: its tanks, houses, machines, shots, ruins and construction, nothing is a copy. A thing does one thing at a
# time: it is put anew, then told to drive, shoot, work, be built or die. The window of the developer draws the buttons.
const Names=preload("res://rts/names.gd")
const Look=preload("res://rts/ui/skin.gd")
const Mind=preload("res://rts/dev/mind.gd")
const Produce=preload("res://rts/produce.gd")
const Input_=preload("res://rts/dev/stand_input.gd")
const MAP="junction"
const CENTRE=Vector2(-100,-84)     # of the platform: the flattest open ground of that map
const YAW_HOUSE=0.                 # the houses stand with the front down the map, seen three quarters
const TURN_TANK=-35.               # degrees from "straight at the camera"
const HULLS=["wasp","hornet"]
const GUNS=["smoky","railgun"]
const MODS=[0,1]
# key, class, kind of the game, place: across and down the screen, metres from the middle
const PLACES=[
	["hq","house","hq",Vector2(-24,-15)],["separator","house","separator",Vector2(-9,-15)],
	["powerplant","house","powerplant",Vector2(5,-15)],["factory","house","factory",Vector2(19,-15)],
	["builder","worker","builder",Vector2(-20,3)],["harvester","worker","harvester",Vector2(0,3)],["drone","drone","drone",Vector2(-2,-7)],
	["tank1","tank","wasp smoky",Vector2(-9,18)],["tank2","tank","wasp railgun",Vector2(0,18)],
	["tank3","tank","hornet smoky",Vector2(9,18)],["tank4","tank","hornet railgun",Vector2(18,18)]]      # off the road of the map
const WORDS={"stand":"Стоит","drive":"Едет","shoot":"Стреляет","die":"Гибнет","work":"Работает","build":"Строится"}
const ACTS={"tank":["stand","drive","shoot","die"],"builder":["stand","drive","work","die"],"harvester":["stand","drive","work","die"],
	"drone":["stand","work","die"],"hq":["stand","work","die"],"separator":["stand","work","build","die"],
	"powerplant":["stand","build","die"],"factory":["stand","work","build","die"]}
const HINTS={"tank":{"drive":"Ездит вперёд и назад","shoot":"Бьёт по чужой машине перед собой, она не умирает","die":"Взрывается и горит, потом встаёт новый"},
	"builder":{"work":"Строит электростанцию перед собой, как в партии"},"harvester":{"work":"Едет к кристаллам, копает и везёт сырьё в сепаратор"},
	"drone":{"work":"Чинит побитый сепаратор","die":"Сбит: падает, потом вылетает новый"},"hq":{"work":"Собирает строителя (в партии только в беде), горят огни, открывается дверь"},
	"separator":{"work":"Перерабатывает сырьё"},"factory":{"work":"Делает танк и выпускает его из ворот"}}
const AGAIN=7.              # seconds of the match after a death until the thing is back
const SIZES={"tank":9.,"builder":11.,"harvester":12.,"drone":8.,"hq":26.,"separator":19.,"powerplant":19.,"factory":19.}   # until the thing is measured
const WIDE_VIEW=64.
const FILL=.6               # a chosen thing takes this much of the height of the frame left free by the window (brief 282)
const ACROSS=.86            # and never more than this much of its width
const TILT_UP=22.           # degrees the camera may be laid down from the view of a match
# Metres of the view while a thing does something that needs more room than the thing itself.
const ACT_SIZES={"shoot":22.,"work":18.}

var dev
var on=false
var entering=false
var things=[]              # {key, class, type, spot, u, act, dead, extra, hull, gun, mod}
var sel=""
var follow=true
var spin=false
var side=0
var across=Vector2.RIGHT
var down=Vector2.DOWN
var hq_node
var input
var eye:Camera3D
var measured={}            # what was chosen -> {at: its middle in its own frame, size: metres of the view}
var due=0                  # frames until the chosen thing is measured: a thing just put is not in its place yet
var points_={}             # body -> the points of its meshes, in its own frame
var boxes_={}              # body -> the box round them

func sim(): return dev.session.sim
func thing(key:String=""):
	var want=key if key!="" else sel
	for t in things: if t.key==want: return t
	return null

# ---------- in and out ----------
func enter():
	if entering: return
	var shell=dev.shell
	# a match still going is not thrown away by one press: the first only says so, a second within 5 s opens
	var s=shell.session
	if not on and s!=null and s.sim.winner<0 and shell.screens.page!="result" and Time.get_ticks_msec()-s.get_meta("stand_asked",-100000)>5000:
		s.set_meta("stand_asked",Time.get_ticks_msec())
		dev.say("Эта партия закончится. Нажми ещё раз, чтобы открыть площадку")
		return
	entering=true
	var l=shell.lobby
	var kept=[l.seats.duplicate(true),l.map,l.level,l.hours]
	l.choose(MAP)
	l.preset("1x1")
	l.hours="day"
	await shell.begin()
	l.seats=kept[0]
	l.map=kept[1]
	l.level=kept[2]
	l.hours=kept[3]
	dev.follow()
	entering=false
	if dev.session==null: return
	on=true
	build()

func leave():
	drop()
	dev.shell.open_menu()

# The match is gone or about to go.
func drop():
	on=false
	things=[]
	sel=""
	due=0
	measured={}
	points_={}
	boxes_={}
	if is_instance_valid(eye): eye.h_offset=0.
	eye=null
	if is_instance_valid(input): input.queue_free()
	input=null
	hq_node=null

func build():
	var s=dev.session
	var m=sim()
	dev.cheat()
	for bot in Mind.all(m): m.parts.erase(bot)
	m.works.deposits.bold.clear()
	dev.observer=false
	# what the match began with makes way
	for u in m.units.values():
		if u.m==null:
			m.forget(u)
			u.body.hide()
		else: vanish(u)
	side=m.player
	s.controls.deaf=true
	s.controls.set_mode("")
	s.selection.clear()
	var cam=s.cam
	cam.turn=0.
	cam.tilt=0.
	across=cam.right()
	down=cam.down()
	var book=cam.book.duplicate()
	book.min_size=1.
	book.max_size=90.
	cam.book=book
	cam.edge_scroll=false
	cam.close_look=true
	eye=cam.stage.cam
	m.day.mode="day"
	m.daylight=1.
	dev.reveal(true)
	dev.shell.hud.visible=false
	rich()
	var lay=CanvasLayer.new()
	lay.layer=4
	input=Input_.new()
	input.stand=self
	lay.add_child(input)
	s.add_child(lay)
	clear_trees()
	things=[]
	for p in PLACES:
		var t={"key":p[0],"class":p[1],"type":p[2],"spot":CENTRE+across*p[3].x+down*p[3].y,"u":null,"act":"stand","dead":INF,"extra":[],"hull":"","gun":"","mod":0,"hidden":[]}
		if t.class=="tank":
			t.hull=p[2].get_slice(" ",0)
			t.gun=p[2].get_slice(" ",1)
		things.append(t)
	for t in things: spawn(t)
	# no grass or flower hides the foot of a thing
	if m.woods and m.woods.view:
		for t in things:
			if t.class in ["tank","worker"]: m.woods.view.mow(Rect2(t.spot-Vector2.ONE*3.5,Vector2.ONE*7.),true)
	dev.open=true
	dev.folded=false
	choose("tank1")
	overview()

# No wood hides a thing, its lane or what it shoots at: the trees of the match round the platform are taken away for
# this match, the bushes there are pressed down for good.
const CLEAR=60.
func clear_trees():
	var m=sim()
	if not m.woods: return
	m.woods.clear(range(m.woods.list.size()).filter(func(i): return m.woods.list[i].at.distance_to(CENTRE)<CLEAR))
	m.woods.site(Rect2(CENTRE-Vector2.ONE*CLEAR,Vector2.ONE*CLEAR*2.))
	for b in m.woods.bushes:
		if b.at.distance_to(CENTRE)<CLEAR and b.back>0.: b.back=INF

func rich():
	var p=sim().purses[side]
	p.start_minerals+=99999.-p.minerals
	p.minerals=99999.
	p.elements=99999.
	p.gift=maxi(p.gift,1000)

# ---------- putting and taking ----------
func face()->Vector2: return down.rotated(deg_to_rad(TURN_TANK))

func spawn(t):
	var m=sim()
	var at:Vector2=t.spot
	match t.class:
		"tank":
			t.u=m.spawn_tank(side,[t.hull,t.gun,t.mod,t.mod],at,face())
			if t.u: pose(t.u)
		"worker":
			t.u=m.spawn_worker(side,t.type,at,face())
			pose(t.u)
		"drone":
			var list=m.drones.of(side)
			t.u=list[0] if list else null
		"house": t.u=hq(at) if t.type=="hq" else house(t.type,at,side,true)

# Nobody does anything on his own: no order, no search for ore, no shooting at what stands on the platform.
func pose(u):
	sim().drill.start(u,{"type":"pose"})
	u.anchor=u.m.p
	if u.kind=="harvester": u.job.auto=false

func house(type:String,at:Vector2,team:int,done:bool):
	var m=sim()
	var u=m.works.raise_building(team,type,at,YAW_HOUSE,0.)
	if done:
		u.progress=1.
		u.hp_left=u.full
		u.seen_hp=u.full
		u.body.set_build_progress(1.)
		m.works.finished_building(u)
	return u

# The headquarters is no building that can be raised: it is put as the map puts it.
func hq(at:Vector2):
	var m=sim()
	var node=load("res://hq.tscn").instantiate()
	m.add_child(node)          # it moves by itself, as the headquarters of a map does
	node.position=m.stage.place(at)
	node.rotation_degrees.y=YAW_HOUSE
	node.set_color(m.color(side))
	var u=m.add_unit(side,"hq",node)
	u.at=at
	u.half=float(m.econ.size.hq[0])
	u.tall=float(m.econ.size.hq[1])
	u.full=m.book.hq.hp
	u.hp_left=u.full
	u.seen_hp=u.full
	u.set_meta("front",Vector2(0,1))
	m.bases[side]=u
	m.works.blocks.add(u.id,m.works.build.rect_at(at,u.half))
	if not m.blind:
		var burn=preload("res://rts/burn.gd").new()
		m.add_child(burn)
		burn.start(u,m)
	hq_node=node
	return u

# Gone without a sound.
func vanish(u):
	var m=sim()
	if u==null or not u.alive: return
	if u.kind=="drone":
		m.drones.drop(u)
		return
	if u.c:
		var tank=u.body
		tank.alive=false          # whoever aimed at it lets go
		m.fight.remove(u.c)
		m.fleet.remove(u.m)
		m.gone(u.c)
		tank.queue_free()
	elif u.m:
		var body=u.body
		m.forget(u)
		m.fleet.remove(u.m)
		body.queue_free()
	else:
		m.forget(u)
		if u.kind=="hq": m.works.blocks.remove(u.id)
		u.body.queue_free()

# Put anew, as it stood.
func reset(t):
	for u in t.extra: vanish(u)
	t.extra=[]
	if t.class=="drone":
		if t.u and t.u.alive: t.u.hp_left=t.u.full
		var house_=thing("separator")
		if house_.u and house_.u.alive:
			house_.u.hp_left=house_.u.full
			house_.u.seen_hp=house_.u.full
	else:
		if t.u: vanish(t.u)
		t.u=null
		spawn(t)
		t.hidden=[]
	t.act="stand"
	t.dead=INF

# ---------- what a thing does ----------
func acts(t)->Array: return ACTS[t.class if t.class=="tank" else t.type]

func act(what:String):
	var t=thing()
	if t==null or not what in acts(t): return
	# one thing acts at a time: the lane in front is one for all
	for q in things: if q!=t and q.act!="stand": reset(q)
	reset(t)
	dev.said=""
	follow=true
	due=3
	dev.session.cam.anchor=Vector3.INF
	if what=="stand" or t.u==null:
		dev.session.cam.goal_size=size_of(t)
		return
	t.act=what
	dev.session.cam.goal_size=size_of(t)         # at once: a dying thing is gone before it could be measured
	var m=sim()
	var u=t.u
	rich()
	match what:
		"drive":
			t.leg=1
			drive(t)
		"shoot":
			var spot=m.open_spot(t.spot+down*19.)
			var target=m.spawn_worker(1-side,"harvester",spot if spot.is_finite() else t.spot+down*19.,-down.rotated(PI*.5))
			pose(target)
			t.extra=[target]
			# the eyes of the side may not have noted the target yet: tick() asks again until the order is taken
			m.orders.issue(side,[u],{"type":"attack","target":target},false)
		"die": die(t)
		"build":
			vanish(u)
			t.u=house(t.type,t.spot,side,false)
			var b=m.spawn_worker(side,"builder",m.field.settle(t.spot+down*11.,2.),-down)
			t.extra=[b]
			m.orders.issue(side,[b],{"type":"build","target":t.u},false)
		"work": work(t)

func drive(t):
	var at:Vector2=t.spot+down*(14. if t.leg==1 else 0.)
	var at_=sim().open_spot(at)
	sim().orders.issue(side,[t.u],{"type":"move","point":at_ if at_.is_finite() else at},false)

func work(t):
	var m=sim()
	var u=t.u
	match t.type:
		"builder":
			var site=house("powerplant",m.field.settle(t.spot+down*15.,4.),side,false)
			t.extra=[site]
			var told=m.orders.issue(side,[u],{"type":"build","target":site},false)
			if told.done.is_empty(): dev.say(told.reason)
		"harvester":
			var ore=null
			for d in m.works.deposits.list:
				if not d.dead and (ore==null or d.at.distance_squared_to(t.spot)<ore.at.distance_squared_to(t.spot)): ore=d
			if ore==null:
				dev.say("На карте нет кристаллов")
				return
			u.job.auto=true
			var told=m.orders.issue(side,[u],{"type":"gather","point":ore.at},false)
			if told.done.is_empty(): dev.say(told.reason)
		"drone":
			var house_=thing("separator")
			if house_.u==null or not house_.u.alive: reset(house_)
			house_.u.hp_left=house_.u.full*.4
			house_.u.seen_hp=house_.u.hp_left
			house_.u.hit_at=-1e9
		"separator":
			u.job.store=2000.
		"factory":
			var why=m.works.produce.order_tank(u,"wasp","smoky")
			if why!="": dev.say(why)
		"hq":
			# in a match the headquarters puts a builder together only in trouble (no builder, no factory): the same
			# piece of its line, quicker. Its lamps and door are in the model, no rule of a match turns them on.
			if u.job.queue.is_empty():
				var item=m.works.produce.worker_item("builder",0.)
				item.time=6.
				item.left=6.
				u.job.queue.append(item)
			u.body.set_working(true)

func die(t):
	var m=sim()
	var u=t.u
	if u==null or not u.alive: return
	t.dead=m.clock+AGAIN
	if t.class=="drone": m.drones.hurt(u,1e9)
	elif u.c:
		# the way a machine dies: the fight takes it out on its next step
		u.body.hp=0.
		u.body.alive=false
	elif t.type=="hq":
		# never sim.fall: a fallen headquarters ends the match
		m.works.ruin(u)
		m.works.blocks.remove(u.id)
		m.forget(u)
	else: m.fall(u)

# ---------- choosing and looking ----------
func choose(key:String):
	var t=thing(key)
	if t==null: return
	sel=key
	follow=true
	due=3
	if not t.hidden.is_empty(): show_(t,true)
	var cam=dev.session.cam
	cam.goal_size=size_of(t)
	cam.anchor=Vector3.INF
	aim()
	dev.panel.queue_redraw()

# Pixels of the frame the window takes at the right side.
func taken()->float:
	var p=dev.panel
	if not p.visible or p.folded or p.chip: return 0.
	return maxf(0.,dev.session.cam.screen().x-p.position.x)

func alive_(t)->bool: return t.u!=null and t.u.alive and is_instance_valid(t.u.body)
func shape_of(t)->String: return "%s/%s/%s/%d"%[t.key,t.hull,t.gun,t.mod]

# The points of what is drawn of a body, in its own frame, one for every 12 cm: flat sheets on the ground and what is
# not an imported model (lights, smoke) do not count.
func points(body:Node3D)->PackedVector3Array:
	var id=body.get_instance_id()
	if points_.has(id): return points_[id]
	var cells={}
	var back=body.global_transform.affine_inverse()
	for n in body.find_children("*","MeshInstance3D",true,false):
		if not n.is_visible_in_tree() or not n.mesh is ArrayMesh or n.visibility_range_begin>0.: continue
		var into:Transform3D=back*n.global_transform
		if (into*n.mesh.get_aabb()).size.y<.06: continue
		for v in n.mesh.get_faces():
			var q=into*v
			cells[Vector3i((q/.12).floor())]=q
	var out=PackedVector3Array(cells.values())
	if not out.is_empty(): points_[id]=out
	return out

# Where the middle of a thing is and how far the camera stands so that it takes its part of the frame, for the way the
# camera looks now.
func measure(t)->Dictionary:
	var body:Node3D=t.u.body
	var list=points(body)
	if list.is_empty(): return {}
	var cam=dev.session.cam
	var view=Basis.from_euler(Vector3(deg_to_rad(cam.pitch()),deg_to_rad(cam.yaw()),0))
	var frame=body.global_transform
	var low=Vector2(INF,INF)
	var high=-low
	var box=AABB(frame*list[0],Vector3.ZERO)
	for v in list:
		var q=frame*v
		var on_=Vector2(q.dot(view.x),q.dot(view.y))
		low=low.min(on_)
		high=high.max(on_)
		box=box.expand(q)
	var span=high-low
	var mid=(high+low)*.5
	var c=box.get_center()
	c+=view.x*(mid.x-c.dot(view.x))+view.y*(mid.y-c.dot(view.y))
	var scr:Vector2=cam.screen()
	var size=maxf(span.y/FILL,span.x*scr.y/((scr.x-taken())*ACROSS))
	return {"at":frame.affine_inverse()*c,"size":size,"span":span}

func size_of(t)->float:
	var own:float=measured[shape_of(t)].size if measured.has(shape_of(t)) else SIZES[t.class if t.class=="tank" else t.type]
	match t.act:
		"die": return maxf(own*1.8,9.)
		"drive": return maxf(own*1.8,9.)        # the camera goes with it
		"build": return maxf(own*1.2,19.)
		"stand": return own
	return maxf(own,ACT_SIZES.get(t.act,0.))

# The wheel comes twice closer than the view a thing is chosen with.
func nearest()->float:
	var t=thing()
	if t==null or not measured.has(shape_of(t)): return dev.session.cam.book.min_size
	return measured[shape_of(t)].size*.5

func overview():
	follow=false
	due=0
	var cam=dev.session.cam
	cam.goal_size=WIDE_VIEW
	cam.lift=1.
	cam.anchor=Vector3.INF
	cam.look_at_point(CENTRE)

# Where the camera looks: at the middle of the thing, and between the two while it shoots.
func aim():
	var t=thing()
	if t==null or t.u==null or not t.u.alive: return
	var cam=dev.session.cam
	var u=t.u
	var at:Vector2=u.at if t.class=="drone" else (u.pos() if u.m!=null else t.spot)
	var high:float=u.lift if t.class=="drone" else (u.tall*.35 if u.m==null else 1.)
	if measured.has(shape_of(t)) and alive_(t):
		var c:Vector3=u.body.global_transform*measured[shape_of(t)].at
		at=Vector2(c.x,c.z)
		high=c.y-cam.map.height_at(at)
	# the target has its half of the frame only while the whole shot is looked at: coming closer the camera goes over to the
	# tank, by the size of the view as it is now
	if t.act=="shoot" and t.extra:
		var own:float=measured[shape_of(t)].size if measured.has(shape_of(t)) else SIZES.tank
		at=at.lerp(t.extra[0].pos(),.5*clampf((cam.size-own)/maxf(ACT_SIZES.shoot-own,.1),0.,1.))
	cam.lift=high
	cam.look_at_point(at)

func pick(at:Vector2)->String:
	var s=dev.session
	var best=""
	var near=90.*s.cam.screen().y/1080.
	# a drone is small and hangs before the headquarters: it is asked for first
	var drone=thing("drone")
	if drone!=null and drone.u!=null and drone.u.alive and s.cam.project(sim().stage.place(drone.u.at)+Vector3.UP*drone.u.lift).distance_to(at)<near*.4: return "drone"
	var hit=s.controls.pick.at(at,side)
	for t in things:
		if t.u==null or not t.u.alive: continue
		if hit!=null and hit==t.u: return t.key
		var p:Vector2
		if t.class=="drone": p=s.cam.project(sim().stage.place(t.u.at)+Vector3.UP*t.u.lift)
		else: p=s.controls.pick.rect(t.u).get_center()
		if p.distance_to(at)<near:
			near=p.distance_to(at)
			best=t.key
	return best

func turn_by(by:Vector2):
	var cam=dev.session.cam
	cam.turn=wrapf(cam.turn-by.x*.45,-180.,180.)
	cam.tilt=clampf(cam.tilt-by.y*.25,-45.,TILT_UP)

# ---------- every frame ----------
func tick(dt:float):
	if not on or not is_instance_valid(dev.session): return
	var m=sim()
	if dev.shell.hud: dev.shell.hud.visible=false
	rich()
	var cam=dev.session.cam
	if spin: cam.turn=wrapf(cam.turn+22.*dt,-180.,180.)
	for t in things:
		if t.class=="drone":
			if t.u==null or not t.u.alive:
				var list=m.drones.of(side)
				if list:
					t.u=list[0]
					due=maxi(due,3 if sel==t.key else 0)
			# it circles the headquarters in a match; here it hangs at its own place, in the open
			if t.act=="stand" and t.u and t.u.alive: t.u.at=t.spot
		match t.act:
			"die": if m.clock>=t.dead: reset(t)
			"drive":
				if t.u and t.u.alive and t.u.order.type!="move":
					t.leg=-t.leg
					drive(t)
			"shoot":
				for q in t.extra:
					if q.alive: q.hp_left=q.full
				if t.u and t.u.alive and t.u.order.type!="attack" and t.extra: m.orders.issue(side,[t.u],{"type":"attack","target":t.extra[0]},false)
			"work":
				if t.type=="separator" and t.u.job.store<200.: t.u.job.store=2000.
				elif t.type in ["factory","hq"]:
					adopt(t)
					if t.u.job.queue.is_empty() and t.u.job.mover==null and t.extra.size()<3: work(t)
					while t.extra.size()>2: vanish(t.extra.pop_front())
	strays()
	if due>0:
		due-=1
		var t=thing()
		if due==0 and t!=null:
			if t.u==null or not t.u.alive: due=3
			elif alive_(t):          # (with no picture a drone has no body)
				# a house being put up is not whole yet: the measure taken when it was chosen stays
				if t.act!="build" or not measured.has(shape_of(t)):
					var q=measure(t)
					if not q.is_empty(): measured[shape_of(t)]=q
				cam.goal_size=size_of(t)
	if follow: aim()
	uncover()
	# the thing stands in the middle of what the window leaves free
	eye.h_offset=taken()*.5*cam.size/cam.screen().y
	if is_instance_valid(input): input.queue_redraw()

# What a factory or the headquarters made while it worked belongs to it and goes when it is put anew.
func adopt(t):
	var mine=known()
	for u in sim().units.values():
		if u.team==side and u.m!=null and not u.id in mine and u.pos().distance_to(t.spot)<30.: t.extra.append(u)
func known()->Array:
	var out=[]
	for t in things:
		if t.u!=null and t.class!="drone": out.append(t.u.id)
		for u in t.extra: out.append(u.id)
	return out
# The headquarters sends a new builder when its own is gone: not on a platform.
func strays():
	var mine=known()
	var busy=things.any(func(t): return t.act=="work" and t.type in ["factory","hq"])
	if busy: return
	for u in sim().units.values():
		if u.team==side and u.m!=null and not u.id in mine: vanish(u)

# ---------- nothing stands before the chosen thing ----------
# Turned round or laid low the camera can put a neighbour in front of what is looked at: that neighbour is not drawn while
# the chosen thing stands to be looked at.
func uncover():
	var t=thing()
	var cam=dev.session.cam
	var mine=Rect2()
	var near:=0.
	if t!=null and follow and t.act=="stand" and alive_(t):
		var q=screen_box(t)
		mine=q[0].grow(-q[0].size.y*.06)
		near=q[1]
	for o in things:
		if not alive_(o): continue
		var hide_:=false
		if mine.has_area() and o!=t:
			var q=screen_box(o)
			hide_=q[1]>near+1. and q[0].grow(-q[0].size.y*.12).intersects(mine)
		if hide_!=(not o.hidden.is_empty()): show_(o,not hide_)
# The parts under the body are put away, not the body: the sight of the match shows every own thing again and again.
func show_(o,yes:bool):
	if yes:
		for n in o.hidden: if is_instance_valid(n): n.visible=true
		o.hidden=[]
	else: o.hidden=o.u.body.get_children().filter(func(n): return n is Node3D and n.visible)
	for n in o.hidden: n.visible=false
# The box of a thing on the screen and how near the camera its middle is, metres along the view.
func screen_box(t)->Array:
	var body:Node3D=t.u.body
	var cam=dev.session.cam
	var box:AABB=boxes_.get(body.get_instance_id(),AABB())
	if not box.has_volume():
		var list=points(body)
		if list.is_empty(): return [Rect2(),-INF]
		box=AABB(list[0],Vector3.ZERO)
		for v in list: box=box.expand(v)
		boxes_[body.get_instance_id()]=box
	var r:=Rect2(cam.project(body.global_transform*box.get_endpoint(0)),Vector2.ZERO)
	for i in range(1,8): r=r.expand(cam.project(body.global_transform*box.get_endpoint(i)))
	var toward:Vector3=cam.stage.cam.global_transform.basis.z
	return [r,(body.global_transform*box.get_center()).dot(toward)]

# ---------- what still has the look of before ----------
func old(t)->String:
	if not alive_(t): return ""
	match t.class:
		"tank" when Tank.own_models:      # else all of them are of one kind, there is nothing to mark
			var hull:bool=t.u.body.hull_file.begins_with("own_")
			var gun:bool=t.u.body.turret_file.begins_with("own_")
			if not hull and not gun: return "прежний вид"
			if not hull: return "корпус прежнего вида"
			if not gun: return "пушка прежнего вида"
		"worker":
			if not t.u.body.rig.get_script() in [preload("res://builder_own.gd"),preload("res://harvester_own.gd")]: return "прежний вид"
	return ""
# The top of a thing on the screen: where its word is written.
func top_of(t)->Vector2:
	var cam=dev.session.cam
	var u=t.u
	if measured.has(shape_of(t)):
		var q=measured[shape_of(t)]
		var c:Vector3=u.body.global_transform*q.at
		return cam.project(c)-Vector2(0,q.span.y*.5/cam.size*cam.screen().y)
	return cam.project(sim().stage.place(u.pos())+Vector3.UP*3.)

# ---------- buttons of the window ----------
func button(q:PackedStringArray):
	var t=thing()
	var n=q[1].to_int() if q.size()>1 else 0
	match q[0]:
		"stand_sel": choose(things[posmod(things.find(t)+n,things.size())].key)
		"stand_do": act(q[1])
		"stand_hull","stand_gun","stand_mod":
			if t==null or t.class!="tank": return
			var what=t.act
			if q[0]=="stand_hull": t.hull=HULLS[posmod(HULLS.find(t.hull)+n,HULLS.size())]
			elif q[0]=="stand_gun": t.gun=GUNS[posmod(GUNS.find(t.gun)+n,GUNS.size())]
			else: t.mod=n
			reset(t)
			if what!="stand": act(what)
		"stand_color": color(q[1])
		"stand_spin": spin=not spin
		"stand_all": overview()
		"stand_leave": leave()

func color(faction:String):
	var m=sim()
	var factions:Array=m.book.factions
	for t in things: if t.class!="drone": reset_away(t)
	m.sides=m.sides.duplicate(true)
	m.sides[side].faction=faction
	if m.sides[1-side].faction==faction: m.sides[1-side].faction=factions[(factions.find(faction)+1)%factions.size()]
	for d in m.drones.list.duplicate():
		m.drones.drop(d)
	m.drones.wait.clear()
	for t in things:
		t.u=null
		t.hidden=[]
		if t.class!="drone": spawn(t)
		t.act="stand"
		t.dead=INF
	aim()
func reset_away(t):
	for u in t.extra: vanish(u)
	t.extra=[]
	if t.u: vanish(t.u)

func title(t)->String:
	match t.class:
		"tank": return "%s + %s · M%d"%[Names.HULLS[t.hull],Names.GUNS[t.gun],t.mod]
		"drone": return "Ремонтный дрон"
	return Names.BUILDINGS.get(t.type,Names.WORKERS.get(t.type,t.type))

func rows()->Array:
	var t=thing()
	if t==null: return []
	var out=[["head","Что смотрим  (или щёлкни по вещи)"],["pick",title(t),"stand_sel"]]
	if t.class=="tank":
		out.append(["pick",Names.HULLS[t.hull],"stand_hull"])
		out.append(["pick",Names.GUNS[t.gun],"stand_gun"])
		out.append(["keys",2,MODS.map(func(i): return ["stand_mod:%d"%i,"M%d"%i,"","Уровень танка M%d"%i,t.mod==i,false])])
	var before=old(t)
	if before!="": out.append(["text","Пока "+before])
	out.append(["head","Действие"])
	var hints=HINTS.get(t.class if t.class=="tank" else t.type,{})
	out.append(["keys",3,acts(t).map(func(a): return ["stand_do:"+a,WORDS[a],"",hints.get(a,WORDS[a]),t.act==a,false])])
	out.append(["head","Цвет стороны"])
	out.append(["keys",2,sim().book.factions.map(func(f): return ["stand_color:"+f,Look.TITLES[f],"","Перекрасить всё в этот цвет",sim().sides[side].faction==f,false])])
	out.append(["head","Свет и скорость"])
	out.append(["keys",3,[["light:day","День","","Свет дня",sim().day.mode=="day",false],["light:night","Ночь","","Свет ночи",sim().day.mode=="night",false],["freeze","Пауза","F4","Мир замер, смотреть можно",dev.frozen,false]]])
	out.append(["keys",4,[0,1,2,3].map(func(i): return ["speed:%d"%i,dev.SPEED_NAMES[i],"− =","Замедление: скорость "+dev.SPEED_NAMES[i],dev.speed==dev.SPEEDS[i],false])])
	out.append(["keys",2,[["stand_spin","Крутить само","","Камера сама ходит вокруг",spin,false],["stand_all","Вся площадка","","Отъехать и увидеть всё",false,false]]])
	out.append(["keys",1,[["stand_leave","Выйти в меню","Esc","Закрыть площадку",false,false]]])
	out.append(["text","Мышь: тащить — крутить, колесо — ближе и дальше"])
	return out
