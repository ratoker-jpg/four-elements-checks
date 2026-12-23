extends "res://auto/battle.gd"
# The whole game played by itself: harvesters, builder, buildings, tanks in waves. Buildings cannot be destroyed here.
const Economy=preload("res://auto/economy.gd")
const GATE_RUN=9.5        # the new tank leaves the hall this far
const FACTORY_GATE=1.6
var sides=[]              # {eco, hq, harvesters, builder, waiting, waves, next_kit, ...}
var ores=[]               # {at, r}
var eco_cfg

static func plots()->Array:
	var c=JSON.parse_string(FileAccess.get_file_as_string("res://autobattle.json"))
	var a=[]
	for q in c.economy.extra:
		for k in [1,-1]: a.append(Vector2(q.at[0],q.at[1])*k)
	return a

func setup():
	eco_cfg=cfg.economy
	for o in stage.map.ores: if not o.gone: ores.append({"at":o.at,"r":o.r/.53*.5,"block":o.r,"busy":[]})
	for team in 2:
		var s={"team":team,"eco":Economy.new(eco_cfg),"harvesters":[],"builder":null,"waiting":[],"waves":0,"kit":kit(team),"want":rng.randi_range(4,8),"patience":0.,"sent":[]}
		sides.append(s)
		for i in stage.map.data.buildings.size():
			var b=stage.map.data.buildings[i]
			if (b.team==3)!=(team==1): continue
			var node=stage.works[i]
			if b.type=="hq":
				s.hq={"at":stage.map.pt(b.at),"yaw":deg_to_rad(b.yaw),"node":node,"type":"hq"}
				continue
			s[b.type]=[stage.map.pt(b.at),float(b.yaw),node]
		for type in eco_cfg.first:
			var q=s[type]
			s.eco.add_site(type,q[0].x,q[0].y,q[1])
			s.eco.sites[-1].node=q[2]
		for q in eco_cfg.extra:
			var at=Vector2(q.at[0],q.at[1])*side(team)
			s.eco.add_site(q.type,at.x,at.y,q.yaw+180.*team)
			var node=null
			if not blind:
				node=load("res://"+q.type+".tscn").instantiate()
				add_child(node)
				node.position=stage.place(at)
				node.rotation_degrees.y=q.yaw+180.*team
				node.set_color([1,3][team])
			s.eco.sites[-1].node=node
		for q in s.eco.sites:
			q.yaw=deg_to_rad(q.yaw)
			if not blind: pad(q,s.eco.sites.find(q)<3)
			if q.node:
				q.node.set_process(false)
				q.node.set_build_progress(0.)
		var out=front(s.hq)
		var flat=Vector2(-out.y,out.x)
		s.builder=hire(team,"builder",s.hq.at+out*10.+flat*5.,out)
		for i in 2: s.harvesters.append(hire(team,"harvester",s.hq.at+out*(10.+i*5.)-flat*4.,out))

	if mode=="stress": crowd()

# The worst case for the frame rate: finished bases, all workers, 25 tanks a side at the centre from the first second.
func crowd():
	for s in sides:
		s.harvesters.append(hire(s.team,"harvester",s.hq.at+front(s.hq)*16.,front(s.hq)))
		for q in s.eco.sites:
			q.state="done"
			q.progress=1.
			if q.node: q.node.set_build_progress(1.)
		s.eco.sites[0].store=300.
	super.setup()

# Direction a building looks to (its gate or dock).
func front(b)->Vector2: return Vector2(sin(b.yaw),cos(b.yaw))
func spot(b,x:float,z:float)->Vector2:
	var f=front(b)
	return b.at+f*z+Vector2(f.y,-f.x)*x

static var earth:ShaderMaterial
func pad(q,shown:bool):
	if earth==null:
		earth=ShaderMaterial.new()
		earth.shader=preload("res://auto/pad.gdshader")
		var noise=FastNoiseLite.new()
		noise.frequency=.02
		var img=noise.get_seamless_image(256,256)
		img.generate_mipmaps()
		earth.set_shader_parameter("grain",ImageTexture.create_from_image(img))
	var n=MeshInstance3D.new()
	n.mesh=PlaneMesh.new()
	n.mesh.size=Vector2(13,13)
	n.material_override=earth
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	n.position=stage.place(q.at)+Vector3.UP*.035
	n.visible=shown
	q.pad=n

func hire(team:int,kind:String,p:Vector2,dir:Vector2):
	var w=stage.add_worker(kind,1850. if kind=="builder" else 2800.)
	w.rig.set_color([1,3][team])
	w.rig.set_process(false)
	var m=fleet.add(w,team,open_spot(p),dir)
	m.lane=rng.randf_range(.2,.8)
	return {"kind":kind,"team":team,"m":m,"w":w,"state":"idle","t":0.,"load":0.,"scoop":0,"ore":null,"site":null,"spot":Vector2.ZERO,"face":dir,"alive":true,"trips":0}

# ---------- exact driving at a dock ----------
func turn(m,to:Vector2,dt:float)->bool:
	m.pinned=true
	m.v=Vector2.ZERO
	m.speed=0.
	var error=wrapf(to.angle()-m.dir.angle(),-PI,PI)
	m.spin=move_toward(m.spin,clampf(error*3.5,-1.7,1.7),dt*5.)
	m.dir=m.dir.rotated(m.spin*dt)
	if absf(error)<.012:
		m.dir=to
		m.spin=0.
	fleet.place(m)
	return m.dir==to
# Somebody stands where the hull is about to go. Of two that wait for each other the younger goes first.
func barred(m,d:Vector2)->bool:
	for u in fleet.units:
		if u==m or u.p.distance_squared_to(m.p)>30. or (u.p-m.p).dot(d)<.5: continue
		if u.pinned and u.v==Vector2.ZERO and u.held and u.get_instance_id()<m.get_instance_id(): continue
		var a=m.dir*(m.half_l-m.half_w*.8)
		var b=u.dir*(u.half_l-u.half_w*.8)
		var q=Geometry2D.get_closest_points_between_segments(m.p-a+d*.8,m.p+a+d*.8,u.p-b,u.p+b)
		if q[0].distance_to(q[1])<m.half_w+u.half_w+.2: return true
	return false
func crawl(m,to:Vector2,top:float,dt:float)->bool:
	m.pinned=true
	var d=to-m.p
	var left=d.length()
	m.held=left>.3 and barred(m,d/left)
	m.arrived=not m.held
	m.wait=1. if m.held else 0.       # those who stand in the way see it and step aside
	m.wish=d/left if m.held else Vector2.ZERO
	if m.held:
		m.speed=move_toward(absf(m.speed),0.,dt*6.)
		m.v=Vector2.ZERO
		return false
	m.speed=move_toward(absf(m.speed),minf(top,.12+sqrt(left*3.)),dt*3.)
	var go=minf(left,m.speed*dt)
	var old=m.p
	if left>.0001: m.p+=d/left*go
	m.v=(m.p-old)/dt
	fleet.place(m)
	if left-go>.01: return false
	m.speed=0.
	m.v=Vector2.ZERO
	return true
func release(m):
	m.pinned=false
	m.speed=0.
	m.spin=0.
	m.halt()

# ---------- harvester ----------
func dig(h,s,dt:float):
	var m=h.m
	h.t+=dt
	match h.state:
		"idle":
			h.ore=pick_ore(h,s)
			if h.ore==null: return
			m.go(h.spot,.7)
			h.state="to ore"
		"to ore":
			if not m.arrived: return
			if m.p.distance_to(h.spot)>1.2:
				m.go(h.spot,.7)
				return
			h.face=m.p.direction_to(h.ore.at)
			h.state="face"
		"face":
			if turn(m,h.face,dt):
				h.state="dig"
				h.scoop=0
				h.t=0.
				h.w.rig.mine()
		"dig":
			if h.t<3.5: return
			h.t-=3.5
			h.scoop+=1
			h.load=float(h.scoop)/eco_cfg.scoops
			if blind: h.w.rig.set_load(h.load*100.)
			if h.scoop<eco_cfg.scoops:
				h.w.rig.action=""
				h.w.rig.mine()
				return
			h.ore.busy.erase(h)
			h.ore=null
			release(m)
			h.state="home"
			h.site=null
		"home":
			if h.site==null:
				h.site=pick_dock(h,s)
				h.spot=spot(h.site,0. if h.site.type=="hq" else .18,8.6 if h.site.type=="hq" else 6.34)
				h.face=front(h.site)
			# one at a time: the others wait a little aside
			var first=h.site.get("dock")
			if first==null or first==h or not first.alive:
				h.site.dock=h
				m.go(h.spot+h.face*6.2,.8)
				if m.arrived and m.p.distance_to(h.spot+h.face*6.2)<1.3: h.state="turn"
			else:
				var f=h.face
				var q=field.settle(h.spot+f*13.+Vector2(-f.y,f.x)*[-5.5,0.,5.5][s.harvesters.find(h)%3],1.8)
				m.go(q,1.5)
		"turn":
			if turn(m,h.face,dt): h.state="line"
		"line":
			# sideways error of the stop is taken out while backing
			if crawl(m,h.spot,2.6,dt):
				h.state="dump"
				h.t=0.
				h.w.rig.action=""
				h.w.rig.unload()
				if h.site.node and h.site.type=="separator": h.site.node.external_load=true
		"dump":
			if h.t<3.: return
			if h.site.node and h.site.type=="separator": h.site.node.external_load=false
			s.eco.deliver(eco_cfg.load*h.load,null if h.site.type=="hq" else h.site)
			h.load=0.
			h.trips+=1
			if blind: h.w.rig.set_load(0)
			h.state="leave"
		"leave":
			if crawl(m,h.spot+h.face*4.6,4.,dt):
				h.site.dock=null
				release(m)
				h.state="idle"

func pick_ore(h,s):
	var base=s.hq.at
	var best=INF
	var pick=null
	for o in ores:
		if o.r<2.8 or o.busy.size()>=2: continue
		var far=o.at.distance_to(base)+o.busy.size()*6.
		if far>best or far>80.: continue
		var place=null
		var near=INF
		for i in 16:
			var q=o.at+Vector2.from_angle(i*TAU/16.)*(o.r*.86+2.95)
			if field.space(q)<h.m.keep+.1 or q.y*side(s.team)>-40.: continue
			if field.space(q+o.at.direction_to(q)*3.2)<1.5: continue      # others must be able to pass behind
			if o.busy.any(func(u): return u.spot.distance_to(q)<5.): continue
			var d=q.distance_to(s.eco.sites[0].at)+q.distance_to(h.m.p)*.2
			if d<near:
				near=d
				place=q
		if place==null: continue
		best=far
		pick=o
		h.spot=place
	if pick: pick.busy.append(h)
	return pick

func pick_dock(h,s):
	var best=INF
	var pick=s.hq
	for q in s.eco.done("separator"):
		var d=q.at.distance_to(h.m.p)+(18. if q.get("dock")!=null else 0.)+q.store*.25
		if d<best:
			best=d
			pick=q
	return pick

# ---------- builder ----------
# It backs up to a corner: the pallet stays outside, the crane swings parts over the wall.
func construct(b,s,dt:float):
	var m=b.m
	match b.state:
		"idle":
			b.site=s.eco.next_site()
			if b.site==null:
				b.state="park"
				m.go(field.settle(spot(s.hq,10.,22.),1.6),2.)
				return
			s.eco.begin(b.site)
			if not blind: b.site.pad.show()
			var best=INF
			for i in 4:
				var f=front(b.site).rotated(i*PI*.5)
				var r=Vector2(-f.y,f.x)
				var q=b.site.at-r*5.5+f*4.75
				if field.space(q+f*4.)<m.keep+.1 or field.space(q+f*1.5)<.5: continue
				var d=m.p.distance_to(q+f*4.)+(25. if i==0 else 0.)     # not in front of the gate
				if d<best:
					best=d
					b.spot=q
					b.face=f
			m.go(b.spot+b.face*4.,.8)
			b.state="to site"
		"park":
			if s.eco.next_site()!=null: b.state="idle"
		"to site":
			if m.arrived:
				if m.p.distance_to(b.spot+b.face*4.)<1.3: b.state="turn"
				else: m.go(b.spot+b.face*4.,.8)
		"turn": if turn(m,b.face,dt): b.state="back"
		"back":
			if crawl(m,b.spot,2.4,dt):
				b.state="build"
				if not blind: b.w.rig.build()
		"build":
			var ready=s.eco.build(b.site,dt)
			if b.site.node: b.site.node.set_build_progress(b.site.progress)
			if ready:
				if not blind:
					b.site.pad.set_instance_shader_parameter("chalk",0.)
					b.w.rig.stop()
				b.state="leave"
		"leave":
			if crawl(m,b.spot+b.face*4.,3.,dt):
				release(m)
				b.state="idle"

# ---------- factory ----------
func produce(f,s,dt:float):
	f.left-=dt
	var node=f.node
	match f.phase:
		"idle":
			if not s.eco.powered(): return
			if f.get("guest"):
				if f.guest.m.p.distance_to(f.at)<GATE_RUN-1.: return
				f.guest=null
			var cost=s.eco.price(s.kit)
			if population(s)>=int(cfg.max_tanks) or s.eco.minerals<cost: return
			# after a few tanks the side saves for the next building of its plan
			var begun=s.eco.sites.filter(func(q): return q.state!="plan").size()-eco_cfg.first.size()
			if begun>=0 and begun<eco_cfg.extra_after.size() and made[s.team]>=eco_cfg.extra_after[begun]: return
			s.eco.minerals-=cost
			f.kit=s.kit
			s.kit=kit(s.team)
			f.phase="make"
			f.left=float(eco_cfg.tank_time)+FACTORY_GATE
			if node and node.has_method("start_production"): node.start_production()
		"make":
			if f.left>.5 or f.get("guest"):
				if f.left>0.: return
			if not f.get("guest"):
				# half a second before the gate moves the tank already stands in the hall
				var t=make_tank(s.team,f.kit)
				f.guest=enlist(t,s.team,f.at-front(f)*.3,front(f))
				f.guest.m.pinned=true
				f.guest.stand_by=true
				f.guest.tag="%s M%d + %s M%d"%[f.kit[0],f.kit[2],f.kit[1],f.kit[3]]
				fleet.place(f.guest.m)
				return
			if node: node.finish_production()
			f.phase="open"
			f.left=FACTORY_GATE
		"open":
			if f.left>0.: return
			f.phase="exit"
			if not s.eco.log.has("first tank"): s.eco.log["first tank"]=snappedf(clock,.1)
			f.made+=1
		"exit":
			var c=f.guest
			if not is_instance_valid(c.tank) or not c.tank.alive:
				f.guest=null
				f.phase="idle"
				return
			var out=f.at+front(f)*GATE_RUN
			c.tank.tick(dt)          # the gun keeps cooling, springs settle
			if crawl(c.m,out,minf(4.,c.m.top*.7),dt):
				release(c.m)
				f.guest=null
				f.phase="idle"
				gather(c,s)

func population(s)->int:
	var n=0
	for c in fight.crews: n+=int(c.team==s.team)
	for f in s.eco.sites: n+=int(f.type=="factory" and f.phase=="make" and not f.get("guest"))
	return n

# ---------- waves ----------
func next_road(s)->String:
	var name=cfg.waves.order[s.waves%cfg.waves.order.size()]
	return name if s.team==0 else cfg.waves.mirror[name]
func gather(c,s):
	c.stand_by=true
	if not c in s.waiting: s.waiting.append(c)
	var places=rally(next_road(s),s.team)
	for q in places:
		if s.waiting.any(func(u): return u!=c and u.place.is_finite() and u.place.distance_to(q[0])<2.): continue
		c.place=q[0]
		c.m.go(q[0],.7)
		c.m.face=q[1]
		return
	# no room in the column: aside till the next one
	var mid=Vector2(cfg.waves.overflow[0],cfg.waves.overflow[1])*side(s.team)
	for i in 40:
		var q=mid+Vector2.RIGHT.rotated(i*2.4)*sqrt(i)*2.1
		if field.space(q)>1.8 and map_height(q)>3.9 and not s.waiting.any(func(u): return u!=c and u.place.is_finite() and u.place.distance_to(q)<4.6):
			c.place=q
			c.m.go(q,1.)
			return
func map_height(p:Vector2)->float: return stage.map.height_at(p)

func send(s,dt:float):
	s.waiting=s.waiting.filter(func(c): return is_instance_valid(c.tank) and c.tank.alive)
	if s.waiting.is_empty(): s.patience=0.
	else: s.patience+=dt
	# whoever has been pushed out of his place goes back to it
	for c in s.waiting:
		if c.m.arrived and c.place.is_finite() and c.m.p.distance_to(c.place)>1.: c.m.go(c.place,.7)
	var ready=s.waiting.filter(func(c): return c.m.arrived and c.m.p.distance_to(c.place)<2.5 and rally(next_road(s),s.team).any(func(q): return q[0].distance_to(c.place)<.5) and absf(wrapf(c.m.dir.angle()-c.m.face.angle(),-PI,PI))<.4)
	var n=ready.size()
	# both sides march together, so the waves meet; the weaker one gathers a bigger fist first
	var other=sides[1-s.team]
	var own=fight.crews.filter(func(c): return c.team==s.team).size()
	var weak=own*1.5<fight.crews.size()-own
	var want=int(cfg.waves.outnumbered) if weak else s.want
	var called=clock<s.get("call",-1.) and n>=4 and not weak
	if n<want and not called and not (n>=4 and s.patience>cfg.waves.patience*(1.6 if weak else 1.)): return
	if not called: other["call"]=clock+12.
	s["call"]=-1.
	var name=next_road(s)
	s.waiting=s.waiting.filter(func(c): return not c in ready)
	s.patience=0.
	s.want=rng.randi_range(int(cfg.waves.size[0]),int(cfg.waves.size[1]))
	s.waves+=1
	s.sent.append([snappedf(clock,.1),name,n])
	for c in ready:
		c.stand_by=false
		c.wave=s.waves
		c.place=Vector2.INF
		c.m.face=Vector2.ZERO
		c.route=[ring(c)] if name!="lookout" else []
	var column=march(ready.map(func(c): return c.m),cfg.roads[name],s.team)
	if name.ends_with("bridge"):
		# the column stops with its middle on the middle of the deck
		var deck=Vector2(-54,36) if name=="west_bridge" else Vector2(54,-36)
		column.stop_at=column.locate(deck*side(s.team),0.,column.line.size())+6.
		column.hold=cfg.waves.bridge_hold
	for c in s.waiting: c.place=Vector2.INF
	for c in s.waiting: gather(c,s)

func manage(dt:float):
	if mode=="stress": super.manage(dt)
	for s in sides:
		for kind in s.eco.step(dt):
			var w=hire(s.team,kind,s.hq.at+front(s.hq)*9.5+Vector2(front(s.hq).y,-front(s.hq).x)*4.,front(s.hq))
			if kind=="builder": s.builder=w
			else: s.harvesters.append(w)
		lost_workers(s)
		for h in s.harvesters: dig(h,s,dt)
		if s.builder: construct(s.builder,s,dt)
		for f in s.eco.sites: if f.type=="factory" and f.state=="done": produce(f,s,dt)
		if ticks%15==0:
			hire_more(s)
			send(s,dt*15.)
	if ticks%6==0:
		for c in fight.crews:
			if c.fighting<3. and c.m.slow<1.: c.m.slow=1.
			roam(c)

func hire_more(s):
	var eco=s.eco
	if s.builder==null and not eco.orders.any(func(q): return q[0]=="builder"): eco.order("builder")
	var n=s.harvesters.size()+eco.orders.filter(func(q): return q[0]=="harvester").size()
	if n<2 or (n<int(eco_cfg.max_harvesters) and eco.done("factory")): eco.order("harvester")

func lost_workers(s):
	for h in s.harvesters+([s.builder] if s.builder else []):
		if not h.w.has_meta("wreck"): continue
		h.alive=false
		if h.ore: h.ore.busy.erase(h)
		for q in s.eco.sites+[s.hq]: if q.get("dock")==h: q.dock=null
		fleet.remove(h.m)
		retired.append([h.w,clock+6.5])
		s.harvesters.erase(h)
		if h==s.builder: s.builder=null

# ---------- picture ----------
func frame(dt:float):
	super.frame(dt)
	if paused or blind: return
	var u=Time.get_ticks_usec()
	var left=minf(dt,.1)*rate
	for s in sides:
		for h in s.harvesters: h.w.rig._process(left)
		if s.builder: s.builder.w.rig._process(left)
		for q in s.eco.sites:
			if q.state!="done" or q.node==null: continue
			if q.type=="separator":
				q.node.working=q.cycle>0. or q.store>=eco_cfg.raw_per_cycle
			elif q.type=="powerplant": q.node.working=true
			else: q.node.powered=s.eco.powered()
			q.node.advance(left)
	lap("buildings",u)

func finish():
	for s in sides:
		for h in s.harvesters+([s.builder] if s.builder else []):
			h.w.queue_free()
		for q in s.eco.sites:
			if q.node==null or q.node.get_parent()==self: continue
			q.node.set_process(true)
			q.node.set_build_progress(1.)
			if q.node.has_method("set_working"): q.node.set_working(true)
	super.finish()

func brief()->String:
	var t=""
	for s in sides: t+=" | min %d raw %d wrk %d waves %d"%[s.eco.minerals,s.eco.raw_in,s.harvesters.size(),s.waves]
	return t
func table():
	for s in sides:
		print("side ",s.team," log ",JSON.stringify(s.eco.log)," raw per min ",snappedf(s.eco.raw_in/clock*60.,.1)," elements ",s.eco.elements," made ",made[s.team]," lost ",losses[s.team]," waves ",s.waves," trips ",s.harvesters.map(func(h): return [h.trips,h.state]))
	var kinds={}
	for s in sides:
		for q in s.sent: kinds[q[1]]=kinds.get(q[1],0)+1
	print("waves by road ",kinds)
