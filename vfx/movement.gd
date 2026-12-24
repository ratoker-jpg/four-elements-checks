extends RefCounted

var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://vfx/movement_profiles.json"))
var map:LandMap
var prints
var pool=MultiMesh.new()
var mat=ShaderMaterial.new()
var rng=RandomNumberGenerator.new()
var states={}
var dry_time:float=cfg.dry_time
var time=0.
const GRASS="grass"
const ROAD="road"
var total=0
var book={}                      # of the country: vfx/soil.json
var floor_at:=Callable()         # (Vector2) -> bool: do the plates of a side lie there
var thick:=1.                    # a film near the ground asks for less
var touch                        # vfx/touch.gd: hits and muzzles, when there is somebody to look

func _init(scene):
	map=scene.map
	learn(scene.biome)
	if "reader" in map: map.reader=weakref(self)      # who changes the ground waits for the thread below (traffic27.gd)
	prints=preload("res://vfx/prints.gd").new(map,scene.ground)
	rng.seed=251
	pool.transform_format=MultiMesh.TRANSFORM_3D
	pool.use_custom_data=true
	pool.use_colors=true
	pool.mesh=QuadMesh.new()
	pool.instance_count=int(cfg.capacity)
	pool.visible_instance_count=0
	pool.custom_aabb=AABB(Vector3(map.org.x-10.,-5.,map.org.y-10.),Vector3(map.cells.x*4.+20.,25.,map.cells.y*4.+20.))
	mat.render_priority=3
	mat.shader=preload("res://vfx/movement.gdshader")
	var node=MultiMeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh=pool
	node.material_override=mat
	scene.add_child(node)

func cut():
	wait()
	queue.clear()
	done.clear()
	prints.join()
	states.clear()
	pool.visible_instance_count=0
	total=0
	for i in prints.active:
		prints.tiles[i].fill(Color(0,0,0,0))
		prints.dirty[i]=true
	prints.active.clear()

# The match is over; the map and this stay for the next one.
func leave():
	if touch: touch.close()
	touch=null
	floor_at=Callable()

func finish(dt):
	settle()
	time+=dt
	mat.set_shader_parameter("clock",time)
	prints.flush(time)
	if touch: touch.finish(time)
	if queue.size():
		done=queue
		queue=[]
		if not primed: prime()
		task=WorkerThreadPool.add_task(work.bind(done))

# The tanks of a frame are gathered here and reckoned on a worker thread while the frame is drawn; what comes of it is put
# on them in the next frame. It touches nothing but their State, the numbers of the map, the prints and the particles, and
# whoever else wants a particle meanwhile waits for it.
var queue=[]             # [tank, State, place, heading, slope, dt, mass, arm, width, reach]
var done=[]
var task:=-1
var home:=OS.get_main_thread_id()
func work(list:Array):
	for q in list: roll(q[1],q[2],q[3],q[4],q[5],q[6],q[7],q[8],q[9],true)
# The first pass of an operator writes its fast form into the code of the function, and another thread that comes to the same
# place at that moment falls (see share() of auto/field.gd). The thread shares nothing with the rest of the game but the
# questions to the map, so they are asked here first, every five metres: bridges, fords, ramps and rocks are all met.
const PRIME=40
var met={}               # the kinds of ground asked about, for the check
var primed:=false
func prime():
	primed=true
	var size:=Vector2(map.gx-1,map.gz-1)*LandMap.STEP
	for i in PRIME*PRIME:
		var p:=map.org+Vector2((i%PRIME+.5)/PRIME,(i/PRIME+.5)/PRIME)*size
		met[surface(p)]=true
		met[map.surface_at(p)]=true
		map.height_at(p)
		map.ground(p)
		map.dry_kind(p)
func wait():
	if task<0 or OS.get_thread_caller_id()!=home: return
	WorkerThreadPool.wait_for_task_completion(task)
	task=-1
func settle():
	wait()
	for q in done:
		var t=q[0]
		if not is_instance_valid(t): continue
		var s:State=q[1]
		t.lean.rotation.x=s.pitch
		if t.belt_mesh:
			t.belt_mesh.set_instance_shader_parameter("wetness",s.wet)
			t.belt_mesh.set_instance_shader_parameter("belt_phase",Vector2(s.lanes[0].phase,s.lanes[1].phase)*t.belt_cycles_per_m)
	done=[]

func vec(p:Vector2,h:float)->Vector3:
	return Vector3(p.x,h,p.y)

func emit(kind,p,h,v,life,size,color,dir=Vector2.RIGHT):
	wait()
	var i=total%pool.instance_count
	total+=1
	pool.set_instance_transform(i,Transform3D(Basis(vec(dir,0),Vector3.UP,v),vec(p,h)))
	pool.set_instance_custom_data(i,Color(time,life,size,kind+rng.randf()*.99))
	pool.set_instance_color(i,color)
	pool.visible_instance_count=mini(pool.instance_count,total)

const LOOK_EVERY=.12
static var library={}
func learn(country:String):
	if library.is_empty():
		library=JSON.parse_string(FileAccess.get_file_as_string("res://vfx/soil.json"))
		library.erase("_")
		for land in library.values():
			for s in land.values():
				for k in ["dust","clod","clod2","earth","earth2","tuft"]: if s.has(k): s[k]=Color(s[k][0],s[k][1],s[k][2])
	var land=library.get(country,library.green)
	book={"grass":land.grass,"road":land.road,"ramp":land.road,"bare":land.road,"stone":land.stone,"bridge":land.stone,"ford":land.road,"water":land.road,"floor":land.floor}
# What lies there, for whatever flies up from it. On the main thread only: it may ask the match about the plates.
func soil(p:Vector2)->Dictionary:
	if floor_at.is_valid() and floor_at.call(p): return book.floor
	return book.get(surface(p),book.grass)

func surface(p:Vector2)->String:
	if map.bald.is_empty(): return map.footing(p)
	var key=map.surface_at(p)
	if key=="grass" or key=="road":
		for o in map.bald:
			if o.bare>.1 and p.distance_to(o.at)<o.r: return "bare"
		if map.sample(map.slope_f,p)>0.: return "ramp"
	return key

func forget(id): states.erase(id)

# What a track and a machine remember between two looks.
class Lane:
	var wet:=0.
	var phase:=0.
	var distance:=0.
	var dust:=0.
	var entry:=0.
	var submerged:=false
	var water:=0.
	var foam:=0.
	var trail:=0.
	var bits:=0.
	var drops:=0.
	var rate:=0.
	var scrub:=0.
class State:
	var p:Vector2
	var d:Vector2
	var v:=0.
	var pitch:=0.
	var wet:=0.
	var lanes:Array[Lane]=[Lane.new(),Lane.new()]
	var look:=0.
	var plates:=false         # does it stand on the plates of a side: asked on the main thread, the match is not for others

# A burning tank in water steams, a freezing one gathers ice at its tracks.
var mist={}
func soaked(t,dt):
	if t.ground>.9 or absf(t.heat)<.05:
		mist.erase(t.get_instance_id())
		return
	var id=t.get_instance_id()
	var due=mist.get(id,0.)+dt*(8.+22.*absf(t.heat))
	while due>=1.:
		due-=1.
		var out=t.width*(.45 if t.heat>0. else rng.randf_range(.65,1.05))
		var side=t.global_basis.x*(out if rng.randf()<.5 else -out)
		var along=-t.global_basis.z*rng.randf_range(-.45,.45)*t.length_z
		var p=t.global_position+side+along
		var at=Vector2(p.x,p.z)
		if t.heat>0.:
			emit(0,at,LandMap.WATER+rng.randf_range(.3,1.1),Vector3(rng.randf_range(-.4,.4),rng.randf_range(1.6,2.8),rng.randf_range(-.4,.4)),rng.randf_range(1.,1.7),rng.randf_range(.8,1.35),Color(.93,.96,.97))
		else:
			emit(6,at,LandMap.WATER+.06,Vector3.ZERO,rng.randf_range(1.6,2.6),rng.randf_range(1.,1.7),Color(.84,.95,1.),Vector2.from_angle(rng.randf()*TAU))
	mist[id]=due

func tank(t,dt):
	if not t.visible: return
	settle()
	soaked(t,dt)
	var spec=t.TREADS[t.hull_type]
	var width=spec[2]/spec[0]
	var p:=Vector2(t.position.x,t.position.z)
	var b:Basis=t.basis
	var d:=Vector2(-b.z.x,-b.z.z).normalized()
	queue.append([t,known(t,p,d,dt),p,d,-b.z.y,dt,t.h.mass,t.width-width*.5,width,t.length_z*.72])

# Also used by tracked support vehicles. Root faces local -Z; dimensions in metres.
func update_vehicle(root:Node3D,dt:float,mass:float,arm:float,width:float,reach:float)->State:
	wait()
	var p:=Vector2(root.position.x,root.position.z)
	var d:=Vector2(-root.basis.z.x,-root.basis.z.z).normalized()
	return roll(known(root,p,d,dt),p,d,-root.basis.z.y,dt,mass,arm,width,reach,root is Tank)

# What is remembered of a machine; from the beginning when it is new here or was put to another place.
func known(root:Node3D,p:Vector2,d:Vector2,dt:float)->State:
	var id:=root.get_instance_id()
	var s:State=states.get(id)
	if s==null or s.p.distance_to(p)>maxf(1.,dt*14.):
		s=State.new()
		s.p=p
		s.d=d
		states[id]=s
		if not root.tree_exiting.is_connected(forget.bind(id)):
			root.tree_exiting.connect(forget.bind(id),CONNECT_ONE_SHOT)
	if time>=s.look and floor_at.is_valid():
		s.look=time+LOOK_EVERY
		s.plates=floor_at.call(p)
	return s

func roll(s:State,p:Vector2,d:Vector2,slope:float,dt:float,mass:float,arm:float,width:float,reach:float,tank_:bool)->State:
	# standing on dry ground with everything settled: nothing to print, nothing to throw up
	if s.p==p and s.d==d and s.wet==0. and absf(s.pitch)<.0004:
		s.v=0.
		for a in s.lanes: a.rate=lerpf(a.rate,0.,1.-exp(-dt*10.))
		return s
	dt=maxf(dt,.00001)
	var velocity:=(p-s.p)/dt
	var speed_all:=velocity.length()
	var speed:=velocity.dot(d)
	var acc:=clampf((speed-s.v)/dt,-7.,7.)
	var turn:=s.d.angle_to(d)/dt
	var effort:=clampf(absf(acc)*.16+absf(turn)*.65,0.,1.)
	var weight:float=clampf(pow(mass/cfg.reference_mass,.65),.65,1.5)
	var moving:=speed_all>.015 or absf(turn)>.01
	s.pitch=lerpf(s.pitch,clampf(acc*.003+slope*absf(speed)*.027,-.048,.052),1.-exp(-dt*9.))
	s.wet=0.
	var bare:bool=map.bald.is_empty()
	var across:=Vector2(-d.y,d.x)
	var across_was:=Vector2(-s.d.y,s.d.x)
	var soft:=1.-exp(-dt*10.)
	for i in 2:
		var a:Lane=s.lanes[i]
		var side:=across*(2*i-1)
		var center:=p+side*arm
		var prev:Vector2=s.p+across_was*(2*i-1)*arm
		var delta:=center-prev
		var length:=delta.length()
		var travel:=delta.dot(d)
		var dir:=d if speed>=-.05 else -d
		var rear:=center-dir*reach*.86
		var nose:=center+dir*reach
		# most of the land is dry squares of one kind: one look at the table instead of four measurements
		var kind:int=map.dry_kind(center) if bare else -1
		var key:=surface(center) if kind<0 else (GRASS if kind==0 else ROAD)
		var water:=kind<0 and (key=="ford" or key=="water") and LandMap.WATER-map.height_at(center)>-.03
		var bow:bool=map.dry_kind(nose)<0 and map.height_at(nose)<LandMap.WATER
		var back:int=map.dry_kind(rear)
		var tail:bool=back<0 and map.height_at(rear)<LandMap.WATER
		a.wet=dry_time if water or tail or bow else maxf(0.,a.wet-dt)
		var wet:=a.wet/dry_time
		s.wet=maxf(s.wet,smoothstep(0.,.9,wet))
		if moving and length>.0001:
			var pressure:=clampf(weight*.85+effort*.45,.68,1.35)
			var profile:Dictionary=cfg[key]
			var prints_here:bool=profile.get("life",0)>0
			while a.distance<length:
				if prints_here:
					var u:=a.distance/length
					prints.stamp(prev.lerp(center,u),s.d.slerp(d,u),width,a.phase+travel*u,time,profile,pressure,wet*wet)
				a.distance+=.105
			# Sample pivot scuffs by swept distance, not per rendered frame.
			if map.rotational: a.scrub+=absf(turn)*dt*reach
			if absf(turn)>.5 and (not map.rotational or a.scrub>.065):
				a.scrub=0.
				# During a pivot the ends scrub sideways outside the centre arc.
				for j in range(-5,6):
					var pos=center+d*reach*j*.15
					var under=cfg[surface(pos)]
					if under.get("life",0)>0:
						prints.stamp(pos,d,width,a.phase+reach*j*.15,time,under,minf(1.48,pressure*1.28),wet*wet)
			a.distance-=length
			a.phase+=travel
		if bow and not a.submerged and moving: a.entry=.32
		a.submerged=bow
		a.entry=maxf(0.,a.entry-dt)
		if bow or water or tail:
			splash(a,nose,rear,side,dir,bow,tail,water,dt,speed_all+absf(turn)*arm,weight)
		if not moving: continue
		var earth:Dictionary=book.floor if s.plates else book[surface(rear) if back<0 or not bare else (GRASS if back==0 else ROAD)]
		var scale=weight*(.32+minf(1.4,length/dt*.18)+effort*1.35+maxf(0.,slope*3.))
		if not tank_: scale*=lerpf(.72,1.32,smoothstep(2800.,4250.,mass))
		a.rate=lerpf(a.rate,earth.rate*thick*scale*(1.-wet),soft)
		if not tail:
			a.dust+=dt*a.rate
			while a.dust>=1.:
				a.dust-=1.
				var at=rear+side*rng.randf_range(-.18,.18)
				var shade:=rng.randf_range(.92,1.07)
				var c:Color=earth.dust
				emit(0,at,map.height_at(at)+.18,vec(side*rng.randf_range(0.,.53)-dir*.95,rng.randf_range(.54,1.08)*earth.rise),1.38,rng.randf_range(.78,1.26)*earth.size,Color(c.r*shade,c.g*shade,c.b*shade))
			if earth.bits>0. and wet<.4:
				a.bits+=dt*(effort*19.*earth.bits+minf(14.,speed_all*2.6)*earth.get("fling",0.))*weight
				while a.bits>=1.:
					a.bits-=1.
					emit(2,rear,map.height_at(rear)+.12,vec(side*rng.randf_range(.4,2.1)-dir,2.15),.42,rng.randf_range(.055,.122)*earth.get("lump",1.),earth.clod if rng.randf()<.6 else earth.clod2)
			a.drops+=dt*wet*7.
			while a.drops>=1.:
				a.drops-=1.
				emit(1,rear,map.height_at(rear)+.62,vec(side*.18-dir*.37,-.43),.34,.09,Color(.11,.49,.54))
	s.p=p
	s.d=d
	s.v=speed
	return s

func splash(a,nose,rear,side,dir,bow,tail,water,dt,speed,weight):
	var k=minf(speed*.34*weight,1.16)
	var flow=Vector2(.99,.14)*cfg.ford.drift
	var h=LandMap.WATER
	if bow:
		var burst=a.entry/.32
		a.water+=dt*k*cfg.ford.spray*(1.55+burst*2.7)
		while a.water>=1.:
			a.water-=1.
			var back=rng.randf()<.38
			var v=side*rng.randf_range(1.65,5.25)*sqrt(k)*(1.+burst*.45)+dir*rng.randf_range(-1.6 if back else .6,3.55)*k
			var lift=rng.randf_range(2.1,4.75)*sqrt(k)+burst*1.1
			emit(1,nose+side*rng.randf_range(-.18,.18),h+.06,vec(v,lift),lift*.204,rng.randf_range(.16,.365),Color(.15,.26,.27).lerp(Color(.46,.61,.58),rng.randf()))
	if water or bow:
		a.foam+=dt*(1.15+cfg.ford.foam*k)
		while a.foam>=1.:
			a.foam-=1.
			if k<.04:
				emit(4,(nose+rear)*.5,h+.024,vec(flow*.38,0.),1.8,1.55,Color(.29,.42,.42))
			else:
				var at=nose if bow else (nose+rear)*.5
				if bow:
					emit(5,nose+dir*.31-side*.11,h+.16,vec(dir*1.19+side*.36,0.),.58,2.05,Color(.52,.75,.73),side)
				emit(3,at,h+.045,vec(side*rng.randf_range(1.83,2.18)+flow*1.15,0.),1.75,rng.randf_range(1.34,1.69),Color(.30,.46,.45),(dir-side*.52).normalized())
	if tail:
		a.trail+=dt*cfg.ford.foam*k
		while a.trail>=1.:
			a.trail-=1.
			emit(3,rear+side*rng.randf_range(-.19,.19),h+.035,vec(flow*2.15+side*rng.randf_range(.15,.68),0.),rng.randf_range(1.7,2.4),rng.randf_range(.67,1.35),Color(.27,.42,.41),dir.rotated(rng.randf_range(-.43,.43)))
