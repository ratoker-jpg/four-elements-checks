class_name Factory
extends "res://rts/tiered.gd"
# Factory assembled from kit parts. Gate looks along +Z, footprint 8x8 m, origin in the centre on the ground.
# Two houses in one node (rts/tiered.gd): the painted one (assets/factory_fine.*) with a crane over the gate, and the older one.
# RTS_NEW_FACTORY=0 keeps the older one for comparison.
signal gate_opened
const COLORS=[Color("00e1ef"),Color("56e557"),Color("ffbf16"),Color("bc63ff")]
const STANDBY=.18          # lamps while idle
const GATE_TIME=1.5        # seconds for a full gate travel
const DROP=2.2             # parts come down from this height
const STAGES=5
static var spark_paint:StandardMaterial3D
const NEW_STANDBY=.64      # the hall of the painted house is lit while it rests (brief 234)
const STATIONS=[-.75,.55,1.35,-.35]   # where the crane stops over the gate, metres from its place
const CYCLE=2.4            # seconds: half of it to get there, half to let the claw down and up
const OLD_TALL=4.5         # the older house is taller than the rules say now: the bar of health hangs over its roof
var doors=[]
var hall=OmniLight3D.new()
var porch=OmniLight3D.new()    # falls on the ground before the gate during production
var gate=1.0               # 0 closed, 1 raised
var gate_goal=1.0
var glow=STANDBY
var producing=false
var build_progress=1.0
var bursts=[]
var car=0.                 # the crane: along the beam, and the claw let down
var dip=0.
var station=0
var wait=0.
var crown=0.

func keeps_moving(_part:String)->bool: return true       # the gate and the crane are not in the far model
func looks()->Array: return LOOKS+["doors"]

func skin_of(file:String,detailed:bool)->ShaderMaterial:
	if not detailed:
		var old=ShaderMaterial.new()
		old.shader=preload("res://building.gdshader")
		old.set_shader_parameter("atlas",preload("res://assets/buildings.png"))
		old.set_shader_parameter("occlusion",preload("res://assets/factory_ao.png"))
		return old
	var mat=super.skin_of(file,detailed)
	mat.set_shader_parameter("shop",Vector4(1.75,-3.1,2.65,1.))      # half width, back, front of the hall
	return mat

func fit(file:String):
	super.fit(file)
	var count={}
	for d in plan.parts: count[d.stage]=count.get(d.stage,0)+1
	var seen={}
	parts=[]
	doors=[]
	for d in plan.parts:
		var n=$Model.find_child(d.name) as MeshInstance3D
		var k=seen.get(d.stage,0)
		seen[d.stage]=k+1
		var length=.42/STAGES
		var start=(d.stage-1.)/STAGES+(1./STAGES-length)*k/maxf(1.,count[d.stage]-1.)
		parts.append([n,n.position,d,start,start+length])
		if d.lift>0: doors.append(n)

# What the gate and the crane sweep: the one box of the house takes it in.
func swung(box:AABB)->AABB:
	for p in parts:
		var n:MeshInstance3D=p[0]
		var rest:AABB=n.transform*n.mesh.get_aabb()
		if p[2].lift>0: box=box.merge(AABB(rest.position+Vector3.UP*p[2].lift,rest.size))
		if not p[2].get("keep",false): continue
		for x in plan.moves.car.range:
			for y in plan.moves.claw.range: box=box.merge(AABB(rest.position+along(x)+Vector3.DOWN*y,rest.size))
	return box

func lit()->Array: return [merged]+parts.map(func(p): return p[0])

func setup_effects():
	hall.omni_attenuation=.8
	hall.light_specular=0.
	add_child(hall)
	porch.omni_range=4.2
	porch.omni_attenuation=1.1
	porch.light_specular=0.
	add_child(porch)
	for l in [hall,porch]:
		l.distance_fade_enabled=true
		l.distance_fade_begin=160.
		l.distance_fade_shadow=60.
	place_lamps()

func place_lamps():
	var fresh=young()
	hall.position=Vector3(0,1.7,1.2) if fresh else Vector3(0,1.75,.5)
	hall.omni_range=3.4
	porch.position=Vector3(0,2.3,4.9)
	hall.shadow_enabled=fresh       # without it the light comes through the walls as a green rim
	porch.shadow_enabled=fresh
	hall.light_color=coat(color_index) if fresh else Color(.35,.9,1.)
	porch.light_color=coat(color_index) if fresh else Color(.25,.9,1.)
	crown=common.end.y+CROWN if fresh else OLD_TALL+.6

func leave_young():
	car=0.
	dip=0.
	wait=0.
	station=0
	pose_crane()

# ---- orders ----
func set_color(i:int)->void:
	super.set_color(i)
	if not young():
		for n in lit(): n.set_instance_shader_parameter("faction",COLORS[color_index])
	else:
		hall.light_color=coat(color_index)
		porch.light_color=coat(color_index)

func start_production()->void:
	if build_progress<1.: return
	producing=true
	gate_goal=0.
	clock=0.

func finish_production()->void:
	producing=false
	gate_goal=1.

# ---- gate, crane and lamps ----
func advance(dt:float)->void:
	tick=dt
	clock+=dt*tempo
	var was=gate
	# without energy the gate stays where it is
	if powered: gate=move_toward(gate,gate_goal,dt/GATE_TIME)
	if was!=gate:
		set_gate(gate)
		if gate==1.: gate_opened.emit()
	var fresh=young()
	var want=0. if not powered or build_progress<1. else (NEW_STANDBY if fresh else STANDBY)
	if producing and powered: want=.97+.05*sin(clock*TAU/2.6) if fresh else .99+.12*sin(clock*TAU/2.6)
	glow=lerpf(glow,want,1.-exp(-dt*5.))
	if flare>0.:
		flare=move_toward(flare,0.,dt/2.5)
		glow=maxf(glow if flare<.5 else 0.,load("res://rts/raise/raise.gd").blaze(flare))
	_lamps()
	_sparks(dt)
	if fresh: crane(dt)
	if plan.get("fine",false) and alarmed==powered:
		alarmed=not powered
		tell("alarm",float(alarmed))

func _lamps():
	for n in lit():
		if n.visible: n.set_instance_shader_parameter("glow",glow)
	var fresh=young()
	var rest:=NEW_STANDBY if fresh else STANDBY
	if far: far.set_instance_shader_parameter("glow",glow)
	hall.light_energy=.2+.55*glow if fresh else minf(1.,glow*5.)*.55+glow*1.1
	hall.visible=glow>.02 and build_progress>=1.
	porch.light_energy=maxf(0.,glow-rest)*(3. if fresh else 1.5)
	porch.visible=glow>rest+.02 and build_progress>=1.
	if pools:
		pools.visible=night>.02 and glow>.02 and build_progress>=1.
		if pools.visible: pools.set_instance_shader_parameter("power",minf(glow,1.)*night*(1.-.5*wound))

# Behind the shut gate the crane puts the tank together: along the beam to a place, the claw down and up, on to the next.
# Without energy it stands as it is. The claw is up again long before the gate has opened and the tank drives out under it.
func crane(dt:float):
	if not powered or not plan.has("moves"): return
	var was:=Vector2(car,dip)
	# where it stops and how deep the claw goes there (1 whole, 0 not at all): a house with one hatch says so in its .json
	var stops:Array=plan.moves.car.get("stations",STATIONS.map(func(x): return [x,1.]))
	if producing and gate<=0. and build_progress>=1.:
		wait+=dt*tempo
		var half:=CYCLE*.5
		if wait<half: car=move_toward(car,stops[station][0],dt*tempo*2.4)
		dip=plan.moves.claw.range[1]*stops[station][1]*sin(clampf((wait-half)/half,0.,1.)*PI)
		if wait>=CYCLE:
			wait=0.
			station=(station+1)%stops.size()
	else:
		dip=move_toward(dip,0.,dt*2.5)
		if dip==0.: car=move_toward(car,0.,dt*1.5)
		wait=0.
		station=0
	if was!=Vector2(car,dip): pose_crane()

# The way of the crane: across the house (T1, T2) or along it ("axis": "z", T3).
func along(x:float)->Vector3: return Vector3(0,0,x) if plan.moves.car.get("axis","x")=="z" else Vector3(x,0,0)

func pose_crane():
	for p in parts:
		if not p[2].get("keep",false): continue
		p[0].position=p[1]+along(car)+Vector3.DOWN*dip*plan.moves.claw.nodes.get(p[2].name,0.)
		if far: seat(p[0])

# The bottom section rises first and picks up the next one when it reaches it.
func set_gate(t:float)->void:
	gate=t
	var low=doors[0]
	var s=t*t*(3.-2.*t)
	var base=_rest(low)
	low.position.y=base.y+_lift(low)*s
	for i in [1,2]: doors[i].position.y=maxf(_rest(doors[i]).y,low.position.y)
	if far:
		for d in doors: seat(d)

func _rest(n)->Vector3:
	for p in parts: if p[0]==n: return p[1]
	return Vector3.ZERO
func _lift(n)->float:
	for p in parts: if p[0]==n: return p[2].lift
	return 0.

# ---- construction ----
func set_build_progress(value:float)->void:
	var before=build_progress
	build_progress=clampf(value,0.,1.)
	progress=build_progress
	ranges()
	var done=build_progress>=1.
	car=0.
	dip=0.
	if raiser:
		if not done:
			producing=false
			gate=1.
			gate_goal=1.
			glow=0.
			_lamps()
			return
		raiser.restore()
		raiser=null
		# printed shut; it opens for the first time
		gate=0.
	merged.visible=done
	if not done:
		producing=false
		gate=1.
		gate_goal=1.
	for p in parts:
		var n=p[0]
		var door=p[2].lift>0
		if done:
			n.visible=door or p[2].get("keep",false)
			n.position=p[1]
			n.scale=Vector3.ONE
			continue
		var q=clampf((build_progress-p[3])/(p[4]-p[3]),0.,1.)
		n.visible=q>0.
		var down=smoothstep(0.,.78,q)
		var inward=smoothstep(.55,1.,q)
		var off=Vector3(p[2].off[0],0,p[2].off[2])
		n.position=p[1]+Vector3.UP*(DROP*(1.-down)+(p[2].lift if door else 0.))+off*(1.-inward)
		n.scale=Vector3.ONE*maxf(.02,smoothstep(0.,.16,q))
		# a spark only when time runs forward over the moment of contact
		if before<p[4] and build_progress>=p[4] and build_progress-before<.1: _burst(p)
	if done: set_gate(gate)
	_lamps()

func _burst(p):
	if bursts.size()>=6: return
	if not spark_paint:
		spark_paint=StandardMaterial3D.new()
		spark_paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_paint.albedo_color=Color(1.,.66,.24)
	var b=Node3D.new()
	add_child(b)
	var box:AABB=p[0].mesh.get_aabb()
	b.transform=Transform3D(p[0].basis,p[1]+(Vector3.UP*p[2].lift))
	for i in 10:
		var s=MeshInstance3D.new()
		s.mesh=BoxMesh.new()
		s.mesh.size=Vector3(.028,.028,.2)
		s.material_override=spark_paint
		s.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var k=Vector3(float(i%2),0.,1.)
		s.set_meta("from",box.position+box.size*k)
		s.set_meta("dir",Vector3((k.x-.5)*1.6+.5*sin(i*5.1),1.+.5*sin(i*2.3),.9+.6*sin(i*3.7)))
		s.hide()
		b.add_child(s)
	b.set_meta("age",0.)
	bursts.append(b)

func _sparks(dt):
	for b in bursts.duplicate():
		var t:float=b.get_meta("age")+dt
		b.set_meta("age",t)
		if t>.38:
			bursts.erase(b)
			b.queue_free()
			continue
		for s in b.get_children():
			var dir:Vector3=s.get_meta("dir")
			var v=dir*1.7+Vector3.DOWN*7.*t
			s.position=s.get_meta("from")+dir*1.7*t+Vector3.DOWN*3.5*t*t
			s.basis=Basis.looking_at(v.normalized(),Vector3.RIGHT if absf(v.normalized().y)>.98 else Vector3.UP).scaled_local(Vector3.ONE*maxf(.05,1.-t/.38))
			s.show()
