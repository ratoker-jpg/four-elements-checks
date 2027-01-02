extends Node3D
# One object with a buff as it is seen: the landing on the ground, the old beacon at its back, the sign of what lies there, the wave.
# show_state(row,span): a row of objects.view(). Everything glides to the new state, nothing jumps and nothing blinks.
#   open     its own pale light, the sign over it
#   taking   the colour of whoever stands there rises in the lamp and runs round the landing
#   taken    a few seconds in full colour, one wave
#   shut     asleep in the colour of the last owner; the lamps round the landing go out one by one until it opens
const LOOKS={"a":{"form":0.,"sign":10.9},"b":{"form":1.,"sign":9.9},"c":{"form":2.,"sign":10.4}}
const CALM=Color(.80,.92,1.)
const STEEL=Color(.62,.64,.63)
const DARK=.07              # what is not taken yet goes nearly out: pale light would pass for the light blue side
const PROUD=4.5              # seconds in full colour after a capture
const WAVE=1.5
const STEP=.5
static var steel={}
static var lamp_paint:ShaderMaterial
static var landing_paint:ShaderMaterial
static var wave_paint:ShaderMaterial
static var beam_paint:ShaderMaterial
static var core_paint:ShaderMaterial
const GRAND=1.45            # how much larger the beacon and the sign of the only point of a map are
var beam:MeshInstance3D=null
var core:MeshInstance3D=null
static var signs={}
var look:String
var post:Node3D
var body:MeshInstance3D
var lamp:MeshInstance3D
var landing:MeshInstance3D
var sign_=MeshInstance3D.new()
var wave=MeshInstance3D.new()
var moving={}               # name -> [node, where it rests]
var book={}
var hue=CALM
var level=0.
var power=1.
var rest=1.
var shut=0.                 # 0 open .. 1 closed armour
var age=1.
var proud=0.
var was_owner=-1
var shown=""                # the sign that hangs there
var want=""
var grow=0.
var row={}
var turned=0.               # of the beam of the lighthouse
var fresh=true

# map: LandMap; at, stand: the middle of the landing and the foot of the beacon, metres
func setup(map,at:Vector2,stand:Vector2,which:String,grand:=false):
	look=which if LOOKS.has(which) else "a"
	position=Vector3(at.x,map.height_at(at),at.y)
	if lamp_paint==null:
		lamp_paint=painted("lamp")
		landing_paint=painted("landing")
		landing_paint.render_priority=-2       # the soft dark under the machines lies on it
		wave_paint=painted("wave")
	landing=quiet(MeshInstance3D.new())
	landing.mesh=sheet(map,at)
	landing.material_override=landing_paint
	add_child(landing)
	landing.set_instance_shader_parameter("form",LOOKS[look].form)
	var back:=stand-at
	landing.set_instance_shader_parameter("turn",fposmod(atan2(back.x,back.y)/TAU,1.))
	raise_post(map,at,stand)
	quiet(sign_)
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	sign_.mesh=quad
	sign_.custom_aabb=AABB(Vector3(-6,-4,-6),Vector3(12,12,12))
	sign_.position=post.position+Vector3.UP*LOOKS[look].sign
	sign_.visible=false
	add_child(sign_)
	quiet(wave)
	var box=BoxMesh.new()
	box.size=Vector3(64,30,64)
	wave.mesh=box
	wave.material_override=wave_paint
	add_child(wave)
	if grand: lift_up()
	wave.set_instance_shader_parameter("age",1.)      # drawn once and unseen, so the shader is ready

# The only point of a map, the heart of it: larger, and a pillar of light over it in the colour of whoever holds it.
func lift_up():
	post.scale=Vector3.ONE*GRAND
	sign_.position=post.position+Vector3.UP*LOOKS[look].sign*GRAND
	sign_.set_instance_shader_parameter("big",GRAND)
	sign_.custom_aabb=AABB(Vector3(-9,-6,-9),Vector3(18,18,18))
	if beam_paint==null:
		beam_paint=painted("beam")
		core_paint=painted("beam_core")
	beam=pillar(beam_paint)
	core=pillar(core_paint)
func pillar(paint_:ShaderMaterial)->MeshInstance3D:
	var n=quiet(MeshInstance3D.new())
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	n.mesh=quad
	n.custom_aabb=AABB(Vector3(-4,0,-4),Vector3(8,46,8))
	n.material_override=paint_
	n.position=post.position
	add_child(n)
	return n

static func painted(name_:String)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=load("res://rts/objects/"+name_+".gdshader")
	return m
static func quiet(n:MeshInstance3D)->MeshInstance3D:
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func raise_post(map,at:Vector2,stand:Vector2):
	var id="beacon_"+look
	book=JSON.parse_string(FileAccess.get_file_as_string("res://assets/"+id+".json"))
	if not steel.has(id):
		var m=painted("steel")
		m.set_shader_parameter("atlas",load("res://assets/"+id+"_paint.png"))
		m.set_shader_parameter("occlusion",load("res://assets/"+id+"_ao.png"))
		steel[id]=m
	post=Node3D.new()
	add_child(post)
	post.position=Vector3(stand.x,map.height_at(stand),stand.y)-position
	var to:=at-stand
	post.rotation.y=atan2(to.x,to.y)
	var scene=load("res://assets/"+id+".glb").instantiate()
	var keep=["Merged"]
	for d in book.parts: if d.dynamic: keep.append(d.name)
	for name_ in keep:
		var n:MeshInstance3D=scene.find_child(name_)
		var where=n.transform
		n.owner=null
		n.get_parent().remove_child(n)
		post.add_child(n)
		n.transform=where
		n.material_override=lamp_paint if name_=="Lamp" else steel[id]
		if name_=="Lamp": lamp=quiet(n)
		elif name_=="Merged": body=n
		moving[name_]=[n,where]
	scene.free()

# A sheet that follows the ground on the same half-metre net the ground is cut from; it ends where the ground breaks off.
func sheet(map,at:Vector2)->ArrayMesh:
	var from=((at-Vector2.ONE*9.6-map.org)/STEP).floor()
	var n=40
	var high=[]
	var middle:float=position.y
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in n+1:
		for x in n+1:
			var p:Vector2=map.org+(from+Vector2(x,z))*STEP
			high.append(map.height_at(p))
	for z in n+1:
		for x in n+1:
			var i=z*(n+1)+x
			var steep=0.
			for d in [[1,0],[-1,0],[0,1],[0,-1]]:
				if x+d[0]<0 or z+d[1]<0 or x+d[0]>n or z+d[1]>n: continue
				steep=maxf(steep,absf(high[i]-high[(z+d[1])*(n+1)+x+d[0]]))
			var p:Vector2=map.org+(from+Vector2(x,z))*STEP-at
			var wet:bool=map.surface_at(p+at) in ["water","ford"]
			st.set_color(Color(0. if wet else 1.-smoothstep(.22,.42,steep),0,0))
			var l=high[i-1] if x>0 else high[i]
			var r=high[i+1] if x<n else high[i]
			var u=high[i-n-1] if z>0 else high[i]
			var b=high[i+n+1] if z<n else high[i]
			st.set_normal(Vector3(l-r,2.*STEP,u-b).normalized())
			st.add_vertex(Vector3(p.x,high[i]-middle+.055,p.y))
	for z in n:
		for x in n:
			var i=z*(n+1)+x
			for k in [i,i+1,i+n+1,i+1,i+n+2,i+n+1]: st.add_index(k)
	return st.commit()

# The picture of a sign: one texture for all objects. "unknown" while the place has not been scouted.
static func sign_paint(name_:String)->ShaderMaterial:
	if not signs.has(name_):
		var m=painted("sign")
		m.set_shader_parameter("picture",preload("res://rts/ui/skin.gd").drawn("buff_"+name_,192))
		m.render_priority=3
		signs[name_]=m
	return signs[name_]

# row: as objects.view() gives it. ink: the colour of a side by its number. whole: seconds an object stays shut.
# seen: is the place in sight now; a capture out of sight has no wave and no triumph, only a shut object in the colour of its owner.
# found: has the ground under the beacon ever been seen; until then neither it nor its sign is there, or they would stand as
# black holes before what is lit.
func show_state(new_row:Dictionary,ink:Callable,whole:float,seen:=true,found:=true):
	row=new_row
	post.visible=found
	if beam: for n in [beam,core]: n.visible=found
	var closed:bool=row.left>0.
	if closed and row.owner>=0 and row.owner!=was_owner and not fresh and seen:
		proud=PROUD
		age=0.
		wave.set_instance_shader_parameter("hue",ink.call(row.owner))
	was_owner=row.owner if closed else -1
	var near_:bool=row.get("soon",false)
	want="" if (closed and not near_) or not found else (row.buff if row.buff else "unknown")
	row.ink=(ink.call(row.owner) if row.owner>=0 and not near_ else CALM) if closed else (ink.call(row.holder) if row.holder>=0 else hue)
	row.part=row.left/whole if closed else (row.hold if row.holder>=0 else 0.)

func _process(dt:float):
	if row.is_empty(): return
	var closed:bool=row.left>0.
	proud=maxf(0.,proud-dt)
	var full:=smoothstep(0.,1.2,proud)
	var goal:float=lerpf(row.part,1.,full) if closed else row.part
	if fresh:
		level=goal
		hue=row.ink
	# the last touch of a colour drains before another one comes in
	if row.ink!=hue:
		if level<.02 or closed: hue=row.ink
		else: goal=0.
	level=move_toward(level,goal,dt*(1.6 if goal<level else .9))
	if not closed and row.holder>=0 and row.ink==hue: level=lerpf(level,goal,1.-exp(-dt*6.))
	power=glide(power,lerpf(.34,1.,full) if closed else 1.,dt)
	rest=glide(rest,.10 if closed else (DARK if row.holder>=0 else .80),dt)
	shut=move_toward(shut,1. if closed and full<=0. else 0.,dt/1.6) if not fresh else float(closed)
	turned+=dt*(1.-shut)
	fresh=false
	paint()
	if age<1.:
		age=minf(1.,age+dt/WAVE)
		wave.set_instance_shader_parameter("age",age)
	# one sign goes, then the other one comes
	if shown!=want:
		grow=move_toward(grow,0.,dt/.25)
		if grow<=0.:
			shown=want
			if shown: sign_.material_override=sign_paint(sign_name(shown))
	elif shown: grow=move_toward(grow,1.,dt/.4)
	sign_.visible=grow>0.
	if sign_.visible: 
		var g:=1.-pow(1.-grow,3.)
		sign_.set_instance_shader_parameter("grow",g*(1.+.12*sin(grow*PI)))

static func sign_name(id:String)->String: return id
func glide(from:float,to:float,dt:float)->float: return lerpf(from,to,1.-exp(-dt*3.)) if not fresh else to

func paint():
	for n in [lamp,landing]:
		n.set_instance_shader_parameter("hue",hue)
		n.set_instance_shader_parameter("level",level)
		n.set_instance_shader_parameter("power",power)
		n.set_instance_shader_parameter("rest",rest)
	# the trim has no height to fill: it takes the colour as a whole
	var mine:=smoothstep(.02,.9,level) if row.left<=0. else 1.
	var trim:=STEEL.lerp(hue,mine)
	if row.left>0.: trim=STEEL.lerp(hue,lerpf(.62,1.,power))
	var light:=CALM.lerp(hue,mine)
	for name_ in moving:
		if name_=="Lamp": continue
		var n:MeshInstance3D=moving[name_][0]
		n.set_instance_shader_parameter("trim",trim)
		n.set_instance_shader_parameter("hue",light)
		n.set_instance_shader_parameter("glow",power*.9)
	if beam:
		# it beats while the point is about to wake
		var glow:=lerpf(power,.45,shut) if not row.get("soon",false) else .75+.45*sin(Time.get_ticks_msec()*.0042)
		for n in [beam,core]:
			n.set_instance_shader_parameter("hue",light)
			n.set_instance_shader_parameter("power",glow)
	var k:=smoothstep(0.,1.,shut)
	if moving.has("Shutter"): moving.Shutter[0].position=moving.Shutter[1].origin+Vector3.UP*float(book.shut)*k
	if moving.has("Slide"): moving.Slide[0].position=moving.Slide[1].origin+Vector3.UP*float(book.slide)*level
	if moving.has("Lantern"):
		for name_ in ["Lantern","Lamp"]: moving[name_][0].position=moving[name_][1].origin+Vector3.UP*float(book.lift)*k

# What it throws on the ground at night, for night_lamps.gd: [place, radius, colour, power] and the beam of the lighthouse.
func light()->Array:
	var mine:=smoothstep(.05,.9,level) if row.get("left",0.)<=0. else 1.
	var c:=CALM.lerp(hue,mine).srgb_to_linear()
	var p:=Vector2(global_position.x,global_position.z)
	return [p,12.5,c,power*(1.-.55*shut),Vector2.from_angle(turned*TAU/18.) if look=="a" else Vector2.ZERO,Vector2(post.global_position.x,post.global_position.z)]
