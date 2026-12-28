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
	["builder","worker","builder",Vector2(-14,0)],["harvester","worker","harvester",Vector2(-1,0)],["drone","drone","drone",Vector2(-21,-6)],
	["tank1","tank","wasp smoky",Vector2(-15,12)],["tank2","tank","wasp railgun",Vector2(-5,12)],
	["tank3","tank","hornet smoky",Vector2(5,12)],["tank4","tank","hornet railgun",Vector2(15,12)]]
const WORDS={"stand":"Стоит","drive":"Едет","shoot":"Стреляет","die":"Гибнет","work":"Работает","build":"Строится"}
const ACTS={"tank":["stand","drive","shoot","die"],"builder":["stand","drive","work","die"],"harvester":["stand","drive","work","die"],
	"drone":["stand","work","die"],"hq":["stand","work","die"],"separator":["stand","work","build","die"],
	"powerplant":["stand","build","die"],"factory":["stand","work","build","die"]}
const HINTS={"tank":{"drive":"Ездит вперёд и назад","shoot":"Бьёт по чужой машине перед собой, она не умирает","die":"Взрывается и горит, потом встаёт новый"},
	"builder":{"work":"Строит электростанцию перед собой, как в партии"},"harvester":{"work":"Едет к кристаллам, копает и везёт сырьё в сепаратор"},
	"drone":{"work":"Чинит побитый сепаратор","die":"Сбит: падает, потом вылетает новый"},"hq":{"work":"Собирает строителя (в партии только в беде), горят огни, открывается дверь"},
	"separator":{"work":"Перерабатывает сырьё"},"factory":{"work":"Делает танк и выпускает его из ворот"}}
const AGAIN=7.              # seconds of the match after a death until the thing is back
const SIZES={"tank":9.,"builder":11.,"harvester":12.,"drone":8.,"hq":26.,"separator":19.,"powerplant":19.,"factory":19.}
const WIDE_VIEW=64.
# Metres of the view while a thing does something that needs more room than the thing itself.
const ACT_SIZES={"shoot":28.,"drive":15.,"work":18.}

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
var was_book               # the camera numbers of the match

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
	book.min_size=5.
	book.max_size=90.
	cam.book=book
	cam.edge_scroll=false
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
		var t={"key":p[0],"class":p[1],"type":p[2],"spot":CENTRE+across*p[3].x+down*p[3].y,"u":null,"act":"stand","dead":INF,"extra":[],"hull":"","gun":"","mod":0}
		if t.class=="tank":
			t.hull=p[2].get_slice(" ",0)
			t.gun=p[2].get_slice(" ",1)
		things.append(t)
	for t in things: spawn(t)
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
	if what=="stand" or t.u==null:
		dev.session.cam.goal_size=size_of(t)
		return
	t.act=what
	follow=true
	dev.session.cam.goal_size=size_of(t)
	dev.session.cam.anchor=Vector3.INF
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
	var cam=dev.session.cam
	cam.goal_size=size_of(t)
	cam.anchor=Vector3.INF
	aim()
	dev.panel.queue_redraw()
func size_of(t)->float:
	var own:float=SIZES[t.class if t.class=="tank" else t.type]
	return maxf(own,ACT_SIZES.get(t.act,0.))

func overview():
	follow=false
	var cam=dev.session.cam
	cam.goal_size=WIDE_VIEW
	cam.lift=1.
	cam.anchor=Vector3.INF
	cam.look_at_point(CENTRE)

# Where the camera looks: at the thing, and at both ends while it shoots or works with another one.
func aim():
	var t=thing()
	if t==null: return
	var cam=dev.session.cam
	var at:Vector2=t.spot
	var high=0.
	var u=t.u
	if u!=null and u.alive:
		if t.class=="drone": at=u.at
		else: at=u.pos()
		high=u.lift if t.class=="drone" else (u.tall*.35 if u.m==null else 1.)
	if t.act=="shoot" and t.extra: at=at.lerp(t.extra[0].pos(),.5)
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
	cam.tilt=clampf(cam.tilt-by.y*.25,-45.,27.)

# ---------- every frame ----------
func tick(dt:float):
	if not on or not is_instance_valid(dev.session): return
	var m=sim()
	if dev.shell.hud: dev.shell.hud.visible=false
	rich()
	var cam=dev.session.cam
	if spin: cam.turn=wrapf(cam.turn+22.*dt,-180.,180.)
	for t in things:
		if t.class=="drone" and (t.u==null or not t.u.alive):
			var list=m.drones.of(side)
			if list: t.u=list[0]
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
	if follow: aim()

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
