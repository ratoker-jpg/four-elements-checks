extends Node
# Joins the parts: ground, movement, fight, economy and the picture. Two ways to run it:
# "skirmish" (key N): 12 a side that keep coming; "auto" (key B): bases that dig, build and send waves.
signal died(tank)
const Field=preload("res://auto/field.gd")
const Fleet=preload("res://auto/fleet.gd")
const Fight=preload("res://auto/fight.gd")
const STEP_MAX=.04
const COLORS=["green","purple"]
const WRECK_TIME=4.
static var shared        # the baked ground survives a restart of the battle
var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://autobattle.json"))
var hulls=JSON.parse_string(FileAccess.get_file_as_string("res://hulls.json"))
var rng=RandomNumberGenerator.new()
var stage
var field
var fleet
var fight
var mode=""
var blind=false          # headless: no effects, no wreck animation
var clock=0.
var ticks=0
var rate=1.
var paused=false
var losses=[0,0]
var made=[0,0]
var wrecks=[]            # [mover, free at]
var retired=[]           # [tank, free at]
var slots=[]
var saved=[]
var prof={}
var bag=[[],[]]

static func ground(stage):
	if shared==null or shared.map!=stage.map:
		shared=Field.new(stage.map,plots(),stage.stamp)
	return shared
static func plots()->Array: return []

# Everything a battle will show is loaded and drawn once behind the curtain: no hitch at the first shot.
static func warm(stage):
	ground(stage)
	if DisplayServer.get_name()=="headless": return
	preload("res://vfx/vfx.gd").preload_all()
	var cast=[]
	for team in 2:
		for i in 40:
			var t=Tank.new()
			stage.add_child(t)
			t.setup(Tank.HULLS[i%7],Tank.TURRETS[i%10],COLORS[team],floori(i/7.)%4,floori(i/10.))
			t.position=Vector3((i%8-4)*3.,20.,(floori(i/8.)-2)*3.)
			cast.append(t)
	stage.view(Vector3(0,20,0),40.)
	for i in 2: await RenderingServer.frame_post_draw
	for t in cast: t.queue_free()

func start(main,run:String,seed_add:=0):
	stage=main
	mode=run
	blind=DisplayServer.get_name()=="headless"
	rng.seed=cfg.seed+seed_add
	for u in stage.units+stage.workers:
		if u.visible and not u.is_queued_for_deletion():
			saved.append(u)
			u.hide()
	field=ground(stage)
	fleet=Fleet.new(field)
	fleet.rng.seed=rng.seed+1
	fight=Fight.new(field,fleet,cfg)
	fight.rng.seed=rng.seed+2
	if not blind:
		fight.fx=preload("res://vfx/vfx.gd").new()
		add_child(fight.fx)
		fight.fx.set_process(false)
		fight.dust=stage.effects
	setup()

func setup():
	if mode=="parade": return
	for team in 2:
		for i in (25 if mode in ["bench","stress"] else int(cfg.side)):
			var s={"team":team,"i":i,"c":null,"delay":0.}
			slots.append(s)
			if mode=="skirmish":
				# the first dozen comes in two columns, replacements drive alone
				var name=["west_bridge","east_ford"][int(i>=6)] if team==0 else ["west_ford","east_bridge"][int(i>=6)]
				var place=rally(name,team)[i%6]
				var t=make_tank(team,kit(team))
				s.c=enlist(t,team,place[0],place[1])
				s.c.route=[ring(s.c)]
				s.road=name
			else: fill(s)
	if mode=="skirmish":
		for team in 2:
			for half in 2:
				var group=slots.filter(func(s): return s.team==team and int(s.i>=6)==half)
				march(group.map(func(s): return s.c.m),cfg.roads[group[0].road],team)

func lap(k,from):
	var n=Time.get_ticks_usec()
	prof[k]=prof.get(k,0)+n-from
	return n

# ---------- tanks ----------
# Kits are drawn from a shuffled bag, so every hull and gun turns up before any repeats.
func kit(team:int)->Array:
	if bag[team].is_empty():
		var h=range(70)
		for i in 70:
			var j=rng.randi_range(i,69)
			var q=h[i]
			h[i]=h[j]
			h[j]=q
		# a balanced order: each run of 7 has all hulls, each run of 10 all guns
		var a=range(7)
		var b=range(10)
		for i in 70:
			if i%7==0: shuffle(a)
			if i%10==0: shuffle(b)
			bag[team].append([Tank.HULLS[a[i%7]],Tank.TURRETS[b[i%10]]])
	var k=bag[team].pop_back()
	return [k[0],k[1],rng.randi()%4,rng.randi()%4]
func shuffle(a):
	for i in a.size():
		var j=rng.randi_range(i,a.size()-1)
		var q=a[i]
		a[i]=a[j]
		a[j]=q

func make_tank(team:int,k:Array)->Tank:
	var t=Tank.new()
	stage.add_child(t)
	t.setup(k[0],k[1],COLORS[team],k[2],k[3])
	t.max_hp=hulls.hulls[t.hull_type].hp*hulls.m_level_multipliers[str(t.hull_mod)].hp
	t.hp=t.max_hp
	t.equip()
	return t

func enlist(t:Tank,team:int,p:Vector2,dir:Vector2):
	var m=fleet.add(t,team,p,dir)
	m.lane=rng.randf_range(-.95,.95)
	made[team]+=1
	return fight.add(t,m)

func side(team:int)->float: return 1.-2.*team
func line(name:String,team:int)->Array:
	return cfg.roads[name].slice(2).map(func(q): return node(q)*side(team))

func fill(s):
	var k=side(s.team)
	var east=s.i%3==2
	var row=floori(s.i/9.)
	var across=(int(s.i/3)%3-1)*3.9
	var p=(Vector2(-42-row*5,-66+across) if east else Vector2(-54+across,-50-row*5-15*int(s.i%3==1)))*k
	if mode in ["bench","stress"]: p=Vector2((s.i%5-2)*4.5,-9.-floori(s.i/5.)*4.5)*k
	p=open_spot(p)
	if not p.is_finite(): return
	var t=make_tank(s.team,kit(s.team))
	s.c=enlist(t,s.team,p,p.direction_to(Vector2.ZERO))
	s.c.route=line(["west_bridge","west_ford","east_ford","east_bridge"][rng.randi()%4] if not east else ["east_ford","east_bridge"][rng.randi()%2],s.team) if not mode in ["bench","stress"] else []
	s.c.route.append(ring(s.c))

# ---------- columns ----------
# Roads are drawn between named places, the same line for both directions, smoothed at the corners.
var edges={}
var roads={}
# Places of the next column at the mouth of its road: three files, the gate of the factory stays free.
func rally(name:String,team:int)->Array:
	var names=cfg.roads[name]
	var a=node(names[0])*side(team)
	var d=a.direction_to(node(names[1])*side(team))
	var out=[]
	var rows=cfg.rally_rows[names[0]]
	for i in rows.size():
		for x in ([0.,-3.9,3.9] if i<2 else [-3.9,3.9]): out.append([a+d*rows[i]+Vector2(-d.y,d.x)*x,d])
	return out
func node(name:String)->Vector2:
	var q=cfg.nodes[name.trim_prefix("-")]
	return Vector2(q[0],q[1])*(-1. if name.begins_with("-") else 1.)
func edge(a:Vector2,b:Vector2)->PackedVector2Array:
	var flip=a.x*1000.+a.y>b.x*1000.+b.y
	var from=b if flip else a
	var to=a if flip else b
	var key=[from,to]
	if not edges.has(key):
		edges[key]=PackedVector2Array([from,to]) if field.straight(from,to,4.6) else field.route(from,to)
		edges[key][0]=from
		edges[key][-1]=to
	var line=edges[key].duplicate()
	if flip: line.reverse()
	return line
func road(names:Array,team:int)->PackedVector2Array:
	var raw=PackedVector2Array()
	var k=side(team)
	for i in names.size()-1:
		var piece=edge(node(names[i])*k,node(names[i+1])*k)
		for q in piece: if raw.is_empty() or raw[-1].distance_to(q)>.1: raw.append(q)
	var line=metres(raw)
	for pass_i in 3:
		var was=line.duplicate()
		for i in range(1,line.size()-1):
			var w=mini(7,mini(i,line.size()-1-i))
			var sum=Vector2.ZERO
			for j in range(-w,w+1): sum+=was[i+j]
			line[i]=sum/(2*w+1)
	# in a gate the line goes through its middle, elsewhere it keeps off the edges
	for pass_i in 2:
		var shift=PackedFloat32Array()
		shift.resize(line.size())
		for i in line.size():
			var d=(line[mini(i+1,line.size()-1)]-line[maxi(i-1,0)]).normalized()
			var r=Vector2(-d.y,d.x)
			var a=0.
			var b=0.
			while a<6.5 and field.space(line[i]-r*(a+.25))>.2: a+=.25
			while b<6.5 and field.space(line[i]+r*(b+.25))>.2: b+=.25
			shift[i]=(b-a)*.5
		var was=line.duplicate()
		for i in range(1,line.size()-1):
			var w=mini(4,mini(i,line.size()-1-i))
			var sum=0.
			for j in range(-w,w+1): sum+=shift[i+j]
			var d=(was[i+1]-was[i-1]).normalized()
			line[i]+=Vector2(-d.y,d.x)*sum/(2*w+1)
	return metres(line)
func metres(raw:PackedVector2Array)->PackedVector2Array:
	var line=PackedVector2Array([raw[0]])
	var left=1.
	for i in raw.size()-1:
		var a=raw[i]
		var long=a.distance_to(raw[i+1])
		var s=left
		while s<=long:
			line.append(a.lerp(raw[i+1],s/long))
			s+=1.
		left=s-long
	return line
func march(movers:Array,names:Array,team:=0):
	var key=[names,team]
	if not roads.has(key): roads[key]=road(names,team)
	var c=Fleet.Convoy.new(field,fleet,roads[key],movers)
	for q in names:
		var p=node(q)*side(team)
		c.stops.append([c.locate(p,0.,c.line.size()),p])
	fleet.convoys.append(c)
	return c

func open_spot(p:Vector2)->Vector2:
	for j in 60:
		var q=p+Vector2.RIGHT.rotated(j*2.4)*sqrt(j)*1.5
		if field.space(q)>1.5 and fleet.vacant(q,3.7): return q
	return Vector2.INF

# A place near the centre, wider for long guns, mostly on the own side of the crystal.
func ring(c)->Vector2:
	var reach=clampf(8.+c.tank.weapon_range*.65,12.5,25.)
	var a=-PI*.5+rng.randf_range(-1.75,1.75)+(PI if c.team==1 else 0.)
	return field.settle(Vector2.from_angle(a)*(reach+rng.randf_range(-1.5,4.)),1.6)

# What a tank does when its route is over and nobody is in sight.
func roam(c):
	if c.route or c.foe or c.stand_by or c.hold or c.manual or not c.m.arrived: return
	if rng.randf()<.3 and c.fighting>14.:
		c.route=[field.settle(Vector2(cfg.enemy_foot[0],cfg.enemy_foot[1])*side(c.team)+Vector2(rng.randf_range(-5,5),rng.randf_range(-5,5)),1.6)]
	c.route.append(ring(c))

# ---------- orders for a script or a later player ----------
func move_to(t:Tank,point:Vector2):
	var c=fight.of[t]
	c.manual=true
	c.hold=false
	c.focus=null
	c.foe=null
	c.route=[]
	c.m.go(point)
func attack(t:Tank,enemy:Tank):
	move_to(t,fleet.of[enemy].p)
	fight.of[t].focus=enemy
func stop(t:Tank):
	var c=fight.of[t]
	c.manual=true
	c.hold=true
	c.m.halt()

# ---------- time ----------
func step(dt:float): for p in PARTS: step_part(p,dt)

# The pieces of a step, always in this order. A match on a fast screen puts them into several frames (rts/match.gd).
const PARTS=4
func step_part(p:int,dt:float):
	var u=Time.get_ticks_usec()
	match p:
		0:
			ticks+=1
			clock+=dt
			fight.begin(dt)
			fight.some(false,dt)
		1: fight.some(true,dt)
		2:
			fleet.begin(dt)
			fleet.some(false,dt)
		3:
			fleet.some(true,dt)
			u=lap("fleet",u)
			bury()
			manage(dt)
			if blind and ticks%10==0: audit()
	lap(["fight","fight","fleet","manage"][p],u)

func bury():
	for i in range(fight.crews.size()-1,-1,-1):
		var c=fight.crews[i]
		if c.tank.has_meta("wreck"): c.tank.alive=false
		if c.tank.alive: continue
		fight.remove(c)
		var m=c.m
		fleet.of.erase(c.tank)
		m.pinned=true          # the hulk stays in the way for a while
		m.v=Vector2.ZERO
		wrecks.append([m,clock+WRECK_TIME])
		losses[c.team]+=1
		died.emit(c.tank)
		gone(c)
		if blind: c.tank.hide()
		else: c.tank.destroy()
		retired.append([c.tank,clock+6.5])
	for i in range(wrecks.size()-1,-1,-1):
		if clock<wrecks[i][1]: continue
		fleet.remove(wrecks[i][0])
		wrecks.remove_at(i)
	for i in range(retired.size()-1,-1,-1):
		var t=retired[i][0]
		# a hulk still on the screen waits; what carries a third mark goes at its time whatever shows of it
		if clock<retired[i][1] or (retired[i].size()<3 and t.visible and not blind): continue
		t.queue_free()
		retired.remove_at(i)

func gone(c):
	for s in slots:
		if s.c==c:
			s.c=null
			s.delay=0. if mode in ["bench","stress"] else cfg.replacement

func manage(dt:float):
	for s in slots:
		if s.c: continue
		s.delay-=dt
		if s.delay<=0.: fill(s)
	for c in fight.crews: roam(c)

var faults={}
func fault(k): faults[k]=faults.get(k,0)+1
func audit():
	for m in fleet.units:
		if m.body==null or not is_instance_valid(m.body): continue
		if not m.body.transform.is_finite():
			fault("nan")
			continue
		if not m.pinned and field.space(m.p)<.7: fault("inside obstacle")
		if absf(stage.map.height_at(m.p)-m.body.position.y)>.9: fault("off the ground")
		if stage.map.surface_at(m.p)=="water": fault("deep water")

func frame(dt:float):
	if paused: return
	var left=minf(dt,.1)*rate
	var n=ceili(left/STEP_MAX)
	for i in n: step(left/n)
	if blind: return
	var u=Time.get_ticks_usec()
	flames(left)
	u=lap("explosions",u)
	trail(left)
	u=lap("tracks",u)
	stage.effects.finish(left)
	u=lap("prints",u)

# Shots and wrecks live by the clock of the battle: they stop with the pause and speed up with the game.
func flames(dt:float):
	fight.fx._process(dt)
	for d in get_tree().get_nodes_in_group("blast27"):
		d.set_process(false)
		d._process(dt)

# Dust and prints: every second frame near the camera, rarer outside. The passed way is never lost.
var owed={}
func trail(dt:float):
	var i=ticks
	for m in fleet.units:
		if m.pinned and not m.body is Node3D: continue
		i+=1
		var b=m.body
		if not is_instance_valid(b) or b.has_meta("wreck"): continue
		var sum=owed.get(b,0.)+dt
		var seen=stage.cam.is_position_in_frustum(b.position+Vector3.UP)
		if sum<.09 and (i%2 if seen else i%6):
			owed[b]=sum
			continue
		owed.erase(b)
		if m.tank: stage.effects.tank(b,sum)
		else: b.step(stage.effects,sum)

func finish():
	for c in fight.crews: c.tank.queue_free()
	for pair in retired: if is_instance_valid(pair[0]): pair[0].queue_free()
	for u in saved: u.show()
	for d in get_tree().get_nodes_in_group("blast27"): d.queue_free()
	stage.map.wrecks.clear()
	stage.effects.cut()
	queue_free()
