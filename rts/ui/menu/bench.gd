extends Node3D
# The tank in the hangar: turned and aimed by hand, put together of any parts, and it really fires. The trigger, the reload,
# the recoil and the rocking are Tank's own, the pictures are Vfx's, the numbers come from guns.json: the same as in a match.
# Only what a shell meets is counted here, against the boxes of the hall (solids).
const Fx=preload("res://vfx/vfx.gd")
const UP=26.                  # degrees the barrel may look up, as in a fight (autobattle.json), and down
const DOWN=-9.
const JOIN=.17                # seconds: the old one goes, the hull comes down, the gun comes down
const MARKS=44
const OFF_WALL=.45            # metres
signal landed_(part)          # a part has come down: the ring flashes
var fx=Fx.new()
var tank=null
var kit={"hull":"viking","gun":"thunder","mod":3,"side":"green"}
var home=Vector3.ZERO         # where the tank stands
var solids=[]                 # {box:AABB, at:Transform3D, name}
var held=false                # the trigger
var shots_fired=0
var met=[]                    # names of what the last shells met, for the checks
var off=Vector3.ZERO          # how far the recoil has pushed it
var hull_left=0.              # what is still to be turned: motion goes on softly
var gun_left=Vector2.ZERO
var touched=false             # the player has aimed: the gun no longer follows the words
var old=null
var since=9.
var fresh_hull=true
var seat=0.
var shots=[]                  # shells of the bouncing guns in flight
var marks=[]
var boxes={}
var kept={}                   # what has been loaded ahead
var rng=RandomNumberGenerator.new()
var time=0.
var scar=0.

func _ready():
	add_child(fx)
	rng.seed=5

# ---------- what it is made of ----------
func files(q:Dictionary)->Array:
	var out=[]
	if Tank.Edition.friend(): return out
	var skin=Tank.cfg.visuals.get(q.gun,q.gun)
	for pair in [["hulls",q.hull],["turrets",skin]]:
		out.append("res://assets/textures/%s/%s/%s_m%d.png"%[pair[0],pair[1],Tank.SHEET,q.mod])
	return out
# Read on another thread before it is asked for: the change then does not cost a frame.
func fetch(q:Dictionary):
	for f in files(q): if not kept.has(f) and ResourceLoader.exists(f):
		kept[f]=null
		ResourceLoader.load_threaded_request(f)
# A model may be listed and not be there: the public copy of the project goes with stand-ins, one of them without its import
# (own_korsar_m0.glb). Reading it ahead would only write an error.
static func read_in(file:String)->bool:
	var told:=ConfigFile.new()
	return told.load(file+".import")!=OK or FileAccess.file_exists(told.get_value("remap","path",""))
# The bodies of all hulls and guns, and what every gun draws, are read ahead in the same way, one at a time.
var bodies=[]
var drawn=[]
func stock():
	if bodies.is_empty() and drawn.is_empty():
		for kind in ["hulls","turrets"]:
			for f in ResourceLoader.list_directory("res://assets/models/"+kind): if f.ends_with(".glb") and read_in("res://assets/models/%s/%s"%[kind,f]): bodies.append("res://assets/models/%s/%s"%[kind,f])
		for gun in (Tank.Edition.GUNS if Tank.Edition.friend() else Tank.TURRETS): names_of(Fx.profile(gun,kit.mod),drawn)
	if bodies and bodies[-1]!="":
		var f=bodies.pop_back()
		if not kept.has(f):
			kept[f]=null
			ResourceLoader.load_threaded_request(f)
		if bodies.is_empty(): bodies=[""]
	elif work<0 and drawn:
		# a picture is unpacked by a helper thread and only handed to the card here
		var id=drawn.pop_back()
		if Fx._tex_cache.has(id): return
		parcel=[id,null]
		work=WorkerThreadPool.add_task(unpack.bind("res://vfx/textures/%s.png"%id,parcel))
	elif work>=0 and WorkerThreadPool.is_task_completed(work): take_in()
var work=-1
var parcel=[]
static func unpack(path:String,into:Array):
	var im=Image.load_from_file(path)
	if im==null: return
	if im.get_format()!=Image.FORMAT_RGBA8: im.convert(Image.FORMAT_RGBA8)
	im.generate_mipmaps()
	into[1]=im
func take_in():
	WorkerThreadPool.wait_for_task_completion(work)
	work=-1
	if parcel[1] and not Fx._tex_cache.has(parcel[0]): Fx._tex_cache[parcel[0]]=ImageTexture.create_from_image(parcel[1])
static func names_of(v,out:Array):
	if v is Dictionary:
		if v.get("tex") is String and not v.tex in out: out.append(v.tex)
		for k in v: if not str(k).begins_with("_"): names_of(v[k],out)
	elif v is Array: for x in v: names_of(x,out)
func gather():
	for f in kept: if kept[f]==null and ResourceLoader.load_threaded_get_status(f)==ResourceLoader.THREAD_LOAD_LOADED: kept[f]=ResourceLoader.load_threaded_get(f)

# The first shot must not stop the picture: every kind of effect is drawn once under the floor while the menu is still coming up,
# so the card has its programs ready (rts/warm.gd does the same for a match).
func rehearse():
	if DisplayServer.get_name()=="headless": return
	var stand:=Node3D.new()
	add_child(stand)
	stand.position=Vector3(0,-2.5,0)
	var p:=stand.global_position
	var ctx:={"anchor":stand,"pos":p,"dir":Vector3.FORWARD,"ground":p.y,"a":p,"b":p+Vector3(0,0,-3.)}
	var jets:=[]
	for gun in (Tank.Edition.GUNS if Tank.Edition.friend() else [kit.gun,"smoky","flamethrower","freeze"]):
		var q=Fx.profile(gun,kit.mod)
		fx.play(q.get("muzzle",[]),ctx,.3)
		fx.play(q.get("beam",[]),ctx,.3)
		fx.impact(q,p,Vector3.FORWARD,p.y)
		var stream=q.get("stream_damage",q.get("stream",{}))
		for each in stream.get("particles",[])+q.get("status",{}).get("particles",[]):
			var jet=fx._particles_for(each,"rehearsal"+gun,8.)
			jet.global_position=p
			jet.emitting=true
			jets.append(jet)
	for i in 4: await get_tree().process_frame
	for jet in jets:
		jet.emitting=false
		fx._free_particles(jet)
	stand.queue_free()

func put(q:Dictionary,soft:=true):
	q=kit.merged(q,true)
	if tank!=null and q==kit: return
	fresh_hull=tank==null or q.hull!=kit.hull or q.side!=kit.side or q.mod!=kit.mod
	var yaw=tank.rotation.y if tank else 2.45
	var aim=tank.turret.rotation if tank else Vector3.ZERO
	for f in files(q): if kept.has(f) and kept[f]==null: kept[f]=ResourceLoader.load_threaded_get(f)
	if tank:
		calm()
		if old: old.queue_free()
		old=tank if soft else null
		if not soft: tank.queue_free()
	kit=q
	tank=Tank.new()
	tank.setup(q.hull,q.gun,q.side,q.mod,q.mod)
	tank.process_mode=Node.PROCESS_MODE_DISABLED
	add_child(tank)
	tank.equip()
	tank.rotation.y=yaw
	tank.turret.rotation=aim
	tank.position=home+off
	seat=tank.turret.position.y
	boxes={"hull":measure(tank.visual,tank.turret),"gun":measure(tank.turret,null)}
	since=0. if soft else 9.
	pose()
# Effects that hang on the tank go before it does.
func calm():
	fx.stream_forget(tank)
	fx.status_clear(tank)
	for s in shots:
		fx.kill(s.nodes)
		s.node.queue_free()
	shots.clear()

func measure(root:Node3D,skip)->AABB:
	var out=AABB()
	var first=true
	var back=root.global_transform.affine_inverse()
	for n in root.find_children("*","MeshInstance3D",true,false):
		if skip and skip.is_ancestor_of(n): continue
		var b=back*n.global_transform*n.get_aabb()
		out=b if first else out.merge(b)
		first=false
	return out

static func ease_(p:float)->float: return 1.-pow(1.-clampf(p,0.,1.),3.)
func pose():
	var a=ease_((since-JOIN*.7)/JOIN) if fresh_hull else 1.
	var b=ease_((since-(JOIN*1.45 if fresh_hull else JOIN*1.02))/JOIN)
	tank.lean.position.y=(1.-a)*1.1
	tank.lean.visible=a>0.
	tank.turret.position.y=seat+(1.-b)*1.3/float(Tank.cfg.scale)
	tank.turret.visible=b>0.
	if old:
		var c=clampf(since/JOIN,0.,1.)
		# only what changes leaves: the gun goes up, the hull sinks into the stand
		old.turret.position.y+=c*.35/float(Tank.cfg.scale)*.5
		old.lean.visible=c<1.
		if fresh_hull: old.lean.position.y=-c*c*1.3
		else:
			for n in old.visual.get_children(): n.visible=n==old.turret
		if c>=1.:
			old.queue_free()
			old=null
func ready_()->bool: return since>JOIN*2.6

# ---------- turning ----------
# Which part the mouse has taken: the hull, else the gun, also beside it.
func pick(from:Vector3,dir:Vector3)->String:
	var best={}
	for q in [["hull",tank.visual],["gun",tank.turret]]:
		var back=q[1].global_transform.affine_inverse()
		var hit=boxes[q[0]].intersects_ray(back*from,(back.basis*dir).normalized())
		if hit!=null: best[q[0]]=(q[1].global_transform*hit).distance_to(from)
	return "hull" if best.has("hull") and best.hull<best.get("gun",INF) else "gun"
func turn_hull(d:float): hull_left+=d
func turn_gun(d:Vector2):
	touched=true
	gun_left+=d
# Towards a point of the hall, for the words of the menu.
func look_at_(p:Vector3,dt:float):
	if touched or not ready_(): return
	var d=p-tank.turret.global_position
	var yaw=wrapf(atan2(-d.x,-d.z)-tank.rotation.y,-PI,PI)
	tank.turret.rotation.y=lerp_angle(tank.turret.rotation.y,yaw,1.-exp(-dt*3.2))
	tank.turret.rotation.x=lerpf(tank.turret.rotation.x,0.,1.-exp(-dt*3.))
func rest_(dt:float):
	if touched or not ready_(): return
	for a in ["x","y"]: tank.turret.rotation[a]=lerp_angle(tank.turret.rotation[a],0.,1.-exp(-dt*1.6))

func step(dt:float):
	time+=dt
	gather()
	if tank==null: return
	var before=since
	since+=dt
	if since<1.: pose()
	for part in [["hull",JOIN*1.7],["gun",JOIN*2.45]]:
		if before<part[1] and since>=part[1] and (part[0]=="gun" or fresh_hull):
			if part[0]=="hull": tank.pitch_rate+=.35
			landed_.emit(part[0])
	var k=1.-exp(-dt*11.)
	tank.rotation.y+=hull_left*k
	hull_left-=hull_left*k
	tank.turret.rotation.y=wrapf(tank.turret.rotation.y+gun_left.x*k,-PI,PI)
	tank.turret.rotation.x=clampf(tank.turret.rotation.x+gun_left.y*k,deg_to_rad(DOWN),deg_to_rad(UP))
	gun_left-=gun_left*k
	tank.advance_gun(dt)
	tank.settle(dt)      # after the tilt, before the shot: the barrel is back on the frame of the flash and only then starts out
	fire(dt)
	fly(dt)
	tank.move_body(dt)
	# the push of the shot: the stand brings the tank back
	var push=Vector3(tank.drift.x,0,tank.drift.z)
	push+=(-off*70.-push*9.)*dt
	off+=push*dt
	tank.drift=push
	tank.position=home+off
	for i in range(marks.size()-1,-1,-1): fade(marks[i],i)

# ---------- fire ----------
# The first thing on the way: {at, normal, name, d}; name is empty when nothing is.
func trace(p:Vector3,d:Vector3,reach:float)->Dictionary:
	var best={"at":p+d*reach,"normal":-d,"name":"","d":reach}
	for s in solids:
		var back:Transform3D=s.at.affine_inverse()
		var a=back*p
		if s.box.has_point(a): continue
		var hit=s.box.intersects_ray(a,back.basis*d)
		if hit==null: continue
		var there:Vector3=s.at*hit
		var far=there.distance_to(p)
		if far>=best.d: continue
		var q=(hit-s.box.get_center())/(s.box.size*.5)
		var n=Vector3.ZERO
		n[q.abs().max_axis_index()]=signf(q[q.abs().max_axis_index()])
		best={"at":there,"normal":(s.at.basis*n).normalized(),"name":s.name,"d":far}
	return best

func fire(dt:float):
	var t=tank
	var ready=held and ready_() and not t.down
	var from=t.muzzle_position()
	var d=t.barrel_forward()
	if t.turret_type in ["flamethrower","freeze","isida"]:
		var hit=trace(from,d,t.weapon_range)
		var active=t.stream_time(ready,false,dt)
		# the jet is as long as the way to the wall
		fx.stream_update(t,active>0.,clampf(hit.d,1.5,t.weapon_range),hit.at,"damage")
		if active>0.:
			scar-=dt
			if scar<=0.:
				scar=.16
				shots_fired+=1
				if hit.name: leave(hit)
		return
	if t.turret_type=="vulcan":
		if ready:
			var firing=maxf(0.,dt-(1.-t.spin)*t.stats.spinup)
			t.burst+=firing
			if t.burst>t.stats.time_to_overheat: t.heat=minf(t.stats.temperature_limit,t.heat+t.stats.self_heat*firing)
		else: t.burst=maxf(0.,t.burst-dt*t.stats.time_to_overheat/t.stats.spindown)
		t.heat=move_toward(t.heat,0.,Tank.rules.decay*dt*(0. if ready else 1.))
		fx.status_update(t,"burn",t.heat>0.)
	var before=t.charge
	t.tracer_wait-=dt
	var result=t.trigger(null,ready,dt)
	if before<0. and t.charge>=0.: fx.charge(t)
	if result<=0: return
	shots_fired+=1
	if t.stats.has("projectile_speed"):
		launch()
		return
	if t.tracer_wait>0.: return
	var hit=trace(from,d,t.weapon_range)
	var gun=t.turret_type
	t.muzzle_side*=-1
	# the flash stands before the wall, not half inside of it
	fx.shot(t,before_wall(hit,d,gun) if hit.name else hit.at,null,func(): if hit.name: leave(hit,gun),hit.name=="")
	t.muzzle_side*=-1
	if gun=="vulcan": t.tracer_wait=.095
	if hit.name and gun=="shotgun":
		for i in 7:
			var h=trace(from,(d+Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1))*.045).normalized(),t.weapon_range)
			if h.name: leave(h,"pellet")

# Thunder's flash is wider than its way to the wall: it is moved along the look of the player, so on the screen it stays on the
# spot that was hit and the wall no longer cuts it.
var eye=Vector3.INF           # where the camera is, metres
func before_wall(hit:Dictionary,d:Vector3,gun:String)->Vector3:
	if gun!="thunder" or not eye.is_finite(): return hit.at-d*minf(OFF_WALL,hit.d*.5)
	return hit.at.move_toward(eye,minf(2.4,hit.at.distance_to(eye)*.4))

# Twins and Ricochet: the shell lives its own life, as auto/fight.gd launch() and travel() have it.
func launch():
	var t=tank
	t.muzzle_side*=-1
	var v=Fx.profile(t.turret_type,t.turret_mod)
	fx.play(v.get("muzzle",[]),fx.muzzle_ctx(t))
	var s={"p":t.muzzle_position(),"d":t.barrel_forward(),"gone":0.,"left":int(Tank.rules.bounces) if t.turret_type=="ricochet" else 0,"node":Node3D.new(),"trail":[],"v":v,"gun":t.turret_type,"speed":float(t.stats.projectile_speed),"range":t.weapon_range,"ground":home.y}
	fx.add_child(s.node)
	s.node.global_position=s.p
	if t.turret_type=="ricochet":
		s.trail=v.projectile.trail.duplicate(true)
		for layer in s.trail:
			layer.mode="beam"
			layer.fade_out=1.
	s.nodes=fx.play(v.projectile.layers,{"anchor":s.node,"ground":home.y},1.e6)
	t.muzzle_side*=-1
	shots.append(s)
func fly(dt:float):
	for i in range(shots.size()-1,-1,-1):
		if travel(shots[i],dt*shots[i].speed): continue
		fx.kill(shots[i].nodes)
		shots[i].node.queue_free()
		shots.remove_at(i)
func travel(s:Dictionary,way:float)->bool:
	way=minf(way,s.range-s.gone)
	while way>.00001:
		var p:Vector3=s.p
		var hit=trace(p,s.d,way)
		s.p=hit.at
		if s.trail and hit.d>.001: fx.play(s.trail,{"a":p,"b":s.p,"pos":p,"dir":s.d,"ground":s.ground},Tank.rules.trail_seconds)
		s.gone+=hit.d
		way-=hit.d
		if hit.name=="": break
		leave(hit,s.gun)
		if s.left<=0:
			fx.impact(s.v,s.p-s.d*OFF_WALL,s.d,s.ground)
			return false
		s.left-=1
		s.d=s.d.bounce(hit.normal)
		s.p=hit.at+hit.normal*.02
	s.node.global_position=s.p
	var part=1. if s.gun=="ricochet" else clampf((1.-s.gone/s.range)/(1.-Tank.rules.fade_start),0.,1.)
	s.node.scale=Vector3.ONE*maxf(.001,part)
	for n in s.nodes: if n is GeometryInstance3D: n.transparency=1.-part
	return s.gone<s.range-.00001

# ---------- what stays on the wall ----------
# gun: size in metres, soot (0) or frost (1), how hot at first, seconds it stays
const SCARS={"smoky":[.62,0,1.,26.],"railgun":[.50,0,2.4,34.],"thunder":[1.55,0,1.3,34.],"flamethrower":[.95,0,.7,20.],"freeze":[1.05,1,.0,20.],"isida":[.55,0,.5,14.],"twins":[.42,0,.8,20.],"ricochet":[.34,0,.7,20.],"shotgun":[.40,0,.8,24.],"pellet":[.20,0,.6,22.],"vulcan":[.26,0,.7,20.]}
static var soot={}
static func stain(kind:int,hot:bool)->Texture2D:
	var key=kind*2+int(hot)
	if soot.has(key): return soot[key]
	var n=FastNoiseLite.new()
	n.seed=11+kind
	n.frequency=.045
	var im=Image.create(128,128,false,Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var p=Vector2(x-63.5,y-63.5)/63.5
			var r=p.length()*(1.+.45*n.get_noise_2d(cos(p.angle())*60.+99.,sin(p.angle())*60.))+.22*n.get_noise_2d(x*2.,y*2.)
			if hot: im.set_pixel(x,y,Color(1,1,1)*Color(1,1,1,1.-smoothstep(.02,.34,r)))
			elif kind==0: im.set_pixel(x,y,Color(.018,.016,.015).lerp(Color(.09,.075,.065),smoothstep(.2,.9,r))*Color(1,1,1,(1.-smoothstep(.28,1.,r))*.96))
			else: im.set_pixel(x,y,Color(.78,.90,1.)*Color(1,1,1,(1.-smoothstep(.15,1.,r))*.85))
	if hot:
		for y in 128: for x in 128:
			var c=im.get_pixel(x,y)
			im.set_pixel(x,y,Color(c.a,c.a*c.a*.55,c.a*c.a*c.a*.18,1.))
	im.generate_mipmaps()
	soot[key]=ImageTexture.create_from_image(im)
	return soot[key]

func leave(hit:Dictionary,gun:=""):
	if gun=="": gun=tank.turret_type
	met.append(hit.name)
	if met.size()>60: met.pop_front()
	var q=SCARS[gun]
	var n:Decal
	if marks.size()>=MARKS:
		n=marks[0].n
		marks.remove_at(0)
	else:
		n=Decal.new()
		n.cull_mask=1
		add_child(n)
	n.texture_albedo=stain(q[1],false)
	n.texture_emission=stain(q[1],true) if q[2]>0. else null
	var up=Vector3.UP if absf(hit.normal.y)<.9 else Vector3.FORWARD
	var side=up.cross(hit.normal).normalized()
	n.global_transform=Transform3D(Basis(side,hit.normal,side.cross(hit.normal)).rotated(hit.normal,rng.randf()*TAU),hit.at)
	var w=q[0]*rng.randf_range(.88,1.14)
	n.size=Vector3(w,.5,w)
	n.upper_fade=.02
	n.lower_fade=.02
	marks.append({"n":n,"since":time,"hot":q[2],"stay":q[3]})
	fade(marks[-1],-1)
func fade(m:Dictionary,i:int):
	var age=time-m.since
	m.n.emission_energy=m.hot*5.*exp(-age*1.5)
	m.n.modulate=Color(1,1,1,1.-smoothstep(m.stay*.45,m.stay,age))
	if age>m.stay and i>=0:
		m.n.queue_free()
		marks.remove_at(i)

func shut():
	if work>=0: take_in()
	if tank: calm()
