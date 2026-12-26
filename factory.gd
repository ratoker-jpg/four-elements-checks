class_name Factory
extends Node3D
# Factory assembled from kit parts. Gate looks along +Z, footprint 8x8 m, origin in the centre on the ground.
signal gate_opened
const COLORS=[Color("00e1ef"),Color("56e557"),Color("ffbf16"),Color("bc63ff")]
const STANDBY=.18          # lamps while idle
const GATE_TIME=1.5        # seconds for a full gate travel
const DROP=2.2             # parts come down from this height
const STAGES=5
static var paint:ShaderMaterial
static var spark_paint:StandardMaterial3D
static var plan:Array=JSON.parse_string(FileAccess.get_file_as_string("res://assets/factory.json")).parts
var parts=[]               # [node, rest position, data, start, end]
var doors=[]
var merged:MeshInstance3D
var lit=[]                 # nodes that take the glow value
var hall=OmniLight3D.new()
var porch=OmniLight3D.new()    # falls on the ground before the gate during production
var gate=1.0               # 0 closed, 1 raised
var gate_goal=1.0
var glow=STANDBY
var producing=false
var powered=true
var build_progress=1.0
var clock=0.0
var id="factory"
var raiser=null            # rts/raise: while a builder works, it decides where the parts are
var flare=0.               # the lamps blaze up when the factory is ready
var bursts=[]
var color_index=0
var tempo=1.                # rts/house_state.gd

func _ready():
	if not paint:
		paint=ShaderMaterial.new()
		paint.shader=preload("res://building.gdshader")
		paint.set_shader_parameter("atlas",preload("res://assets/buildings.png"))
		paint.set_shader_parameter("occlusion",preload("res://assets/factory_ao.png"))
	merged=$Model.find_child("Merged")
	merged.material_override=paint
	lit.append(merged)
	var count={}
	for d in plan: count[d.stage]=count.get(d.stage,0)+1
	var seen={}
	for d in plan:
		var n=$Model.find_child(d.name) as MeshInstance3D
		n.material_override=paint
		var k=seen.get(d.stage,0)
		seen[d.stage]=k+1
		var length=.42/STAGES
		var start=(d.stage-1.)/STAGES+(1./STAGES-length)*k/maxf(1.,count[d.stage]-1.)
		parts.append([n,n.position,d,start,start+length])
		if d.lift>0: doors.append(n)
		lit.append(n)
	hall.position=Vector3(0,1.75,.5)
	hall.omni_range=3.4
	hall.omni_attenuation=.8
	hall.light_color=Color(.35,.9,1.)
	hall.light_specular=0.
	add_child(hall)
	porch.position=Vector3(0,2.3,4.9)
	porch.omni_range=4.2
	porch.omni_attenuation=1.1
	porch.light_color=Color(.25,.9,1.)
	porch.light_specular=0.
	add_child(porch)
	set_color(0)
	set_build_progress(1.)
	_lamps()

# ---- orders ----
func set_color(i:int)->void:
	color_index=clampi(i,0,3)
	for n in lit: n.set_instance_shader_parameter("faction",COLORS[i])

func start_production()->void:
	if build_progress<1.: return
	producing=true
	gate_goal=0.
	clock=0.

func finish_production()->void:
	producing=false
	gate_goal=1.

func set_power(on:bool)->void:
	powered=on

# ---- gate and lamps ----
func _process(dt):
	advance(dt)

func advance(dt:float)->void:
	clock+=dt*tempo
	var was=gate
	# without energy the gate stays where it is
	if powered: gate=move_toward(gate,gate_goal,dt/GATE_TIME)
	if was!=gate:
		set_gate(gate)
		if gate==1.: gate_opened.emit()
	var want=0. if not powered or build_progress<1. else STANDBY
	if producing and powered: want=.99+.12*sin(clock*TAU/2.6)
	glow=lerpf(glow,want,1.-exp(-dt*5.))
	if flare>0.:
		flare=move_toward(flare,0.,dt/2.5)
		glow=maxf(glow if flare<.5 else 0.,load("res://rts/raise/raise.gd").blaze(flare))
	_lamps()
	_sparks(dt)

func _lamps():
	for n in lit:
		if n.visible: n.set_instance_shader_parameter("glow",glow)
	hall.light_energy=minf(1.,glow*5.)*.55+glow*1.1
	hall.visible=glow>.02 and build_progress>=1.
	porch.light_energy=maxf(0.,glow-STANDBY)*1.5
	porch.visible=glow>STANDBY+.02 and build_progress>=1.

# The bottom section rises first and picks up the next one when it reaches it.
func set_gate(t:float)->void:
	gate=t
	var low=doors[0]
	var s=t*t*(3.-2.*t)
	var base=_rest(low)
	low.position.y=base.y+_lift(low)*s
	for i in [1,2]: doors[i].position.y=maxf(_rest(doors[i]).y,low.position.y)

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
	var done=build_progress>=1.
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
			n.visible=door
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
