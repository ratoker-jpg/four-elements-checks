extends "res://rts/tiered.gd"
# Laboratory. At work the instruments turn to the dome one after another, a slow light goes round inside, the lamp on the mast
# breathes in the colour of the section being studied. Idle or without energy everything goes dark.
# On every tier it is the painted house (assets/laboratory_t2_fine.*, rts/tiered.gd): an arm carries a beam over the round table,
# two pictures turn under the glass, spirals in three flasks, and the lamp is the lens on the crown of the dome.
# RTS_NEW_LABORATORY=0 brings back the older one with the eight instruments.
# The rules name the section: set_section("guns"|"hulls"|"buildings"|"workers"), "" - nothing chosen, the lamp stays dark.
const SECTIONS={"guns":Color(.86,.95,1.),"hulls":Color(1.,.10,.06),"buildings":Color(1.,.24,.62),"workers":Color(1.,.73,.46)}      # white, red, pink, beige
const LOOK=6.              # seconds from one instrument to the next
const HOLD=11.             # how long one looks inside: turns, looks, turns back
const BREATH=4.4
const UP_ANGLE=.60         # resting: outwards and up
const IN_ANGLE=.05
const MAST=Vector3(0,7.35,0)
const ORDER=[0,3,6,1,4,7,2,5]
const SWEEP=[.15,.15,17.,11.]      # of the arm: turn, radians, reach, metres, and the seconds of both
const ARM=["ArmBase","ArmLow","ArmTop","Head"]
const PICTURES={"SampleHull":26.,"SampleGun":26.,"Helix0":9.,"Helix1":9.,"Helix2":9.}      # seconds for one turn
var low=0.                 # metres where the marks of the match hang: this house is lower than the rules say; 0: as they say
var section="guns"
var hue=Color(.86,.95,1.)
var bright=1.              # of the section: 0 when none is chosen
var heads=[]               # [node, its place, direction outwards]
var halo:OmniLight3D
var seen=-1.               # the glass comes when the print has passed the top of it

func setup_effects():
	halo=beam(MAST,3.4)
	if young():
		# this house is the same on all tiers: the one of the scene is not needed any more
		for k in spares: spares[k].node.queue_free()
		spares.clear()
		spare={}
		place_lamps()
	else: older_effects()

func skin(file:String,values:={})->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=load("res://"+file+".gdshader")
	for k in values: m.set_shader_parameter(k,values[k])
	return m

# Clear glass as on the power plant: the far wall first, then the near one.
func glass_skin(span:Array)->ShaderMaterial:
	var reach:=Vector2(3.76,3.76+span[1]-span[0])       # the shader counts from the foot of the glass of the power plant
	var far_=skin("house_glass",{"far_side":1.,"low_high":reach})
	far_.render_priority=-1
	far_.next_pass=skin("house_glass",{"low_high":reach})
	return far_

func place_lamps():
	low=0.
	if not young(): return
	low=common.end.y+CROWN
	light_up(moving.Lamp)
	halo.position=Vector3(plan.lamp[0],plan.lamp[1],plan.lamp[2])
	if moving.Glass.material_override!=paint: return
	moving.Glass.material_override=glass_skin(plan.glass.dome)
	# three equal flasks and three equal spirals: one mesh each, they are drawn together
	var flask:=glass_skin(plan.glass.flask)
	var spiral:=skin("holo",{"tall":.94})
	for i in 3:
		moving["Flask%d"%i].mesh=moving.Flask0.mesh
		moving["Flask%d"%i].material_override=flask
		moving["Helix%d"%i].mesh=moving.Helix0.mesh
		moving["Helix%d"%i].material_override=spiral
	for k in ["SampleHull","SampleGun"]: moving[k].material_override=skin("holo",{"tall":.8})
	moving.Beam.material_override=skin("lab_beam")
	for k in ["Glass","Flask0","Flask1","Flask2","Beam"]+PICTURES.keys(): moving[k].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# The arm and the lens on the dome are seen from any height; the glass is in the far model.
func keeps_moving(part:String)->bool: return young() and (part in ARM or part in ["Beam","Lamp"])
func swung(box:AABB)->AABB: return box.grow(.3) if young() else box

func older_effects():
	var glass=ShaderMaterial.new()
	glass.shader=preload("res://dome.gdshader")
	moving.Dome.material_override=glass
	moving.Dome.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # the core under the glass has the same one
	light_up(moving.Lamp)
	for i in 8:
		var n=moving["Head%d"%i]
		n.mesh=moving.Head0.mesh       # one mesh: they are drawn together
		heads.append([n,n.transform])

# at_once: no glide, as the fog shows what was seen last.
func set_section(name:String,at_once:=false):
	section=name
	if not at_once: return
	bright=float(name in SECTIONS)
	hue=SECTIONS.get(name,hue)
	animate()

# How far the instrument i is turned to the dome: 0 outwards, 1 inside.
func gaze(i:int)->float:
	var t=fposmod(clock-ORDER[i]*LOOK,LOOK*8.)
	return smoothstep(0.,2.4,t)*(1.-smoothstep(HOLD-2.4,HOLD,t))

func advance(dt:float):
	var want=SECTIONS.get(section,hue)
	hue=hue.lerp(want,1.-exp(-dt*2.5))
	bright=move_toward(bright,float(section in SECTIONS),dt)
	super.advance(dt)

func animate():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	if young():
		painted(on)
		shine_lamp(on)
		return
	var dome=moving.Dome
	var looks=[Vector4.ZERO,Vector4.ZERO]
	var k=0
	for i in heads.size():
		var n=heads[i][0]
		var place:Transform3D=heads[i][1]
		var q=gaze(i)
		# the turn goes over the side, the tilt follows it
		n.transform=Transform3D(place.basis*Basis(Vector3.UP,PI*q)*Basis(Vector3.RIGHT,-lerpf(UP_ANGLE,IN_ANGLE,q)),place.origin)
		n.set_instance_shader_parameter("glow",(.88+.20*q)*on)
		if q>.5 and k<2:
			var out=Vector3(place.origin.x,0,place.origin.z).normalized()
			looks[k]=Vector4(out.x,.42,out.z,smoothstep(.62,1.,q)*on)
			k+=1
	dome.set_instance_shader_parameter("power",on)
	dome.set_instance_shader_parameter("sweep",clock*TAU/16.)
	dome.set_instance_shader_parameter("look_a",looks[0])
	dome.set_instance_shader_parameter("look_b",looks[1])
	if progress>=1. or not dome.visible: seen=-1.
	elif seen<0.: seen=progress
	dome.set_instance_shader_parameter("made",1. if seen<0. else clampf((progress-seen)/.05,0.,1.))
	shine_lamp(on)

func painted(on:float):
	shine_parts(ARM)
	tint(moving.Glass,.42*on)
	for i in 3: tint(moving["Flask%d"%i],.55*on)
	for k in PICTURES: tint(moving[k],on)
	tint(moving.Beam,on)
	if progress<1.: return
	for k in PICTURES:
		moving[k].rotation.y=clock*TAU/PICTURES[k]
		seat(moving[k])
	pose(SWEEP[0]*sin(clock*TAU/SWEEP[2]),SWEEP[1]*sin(clock*TAU/SWEEP[3]))

# The arm: the foot turns by `turn`, the wrist goes `more` metres farther out at the same height, the head and its beam look down.
# Numbers of the links are in the .json ("rig"); the same sum stands in blender/houses/laboratory/mesh/parts.py, pose().
func pose(turn:float,more:float):
	var g:Dictionary=plan.rig
	var way:=Basis(Vector3.UP,turn)
	var u:=Vector3(g.along[0],0.,g.along[2])
	var side:=u.cross(Vector3.UP).normalized()
	var foot:=Vector3(g.mount[0],0.,g.mount[2])
	var at:=func(s:float,h:float)->Vector3: return foot+way*(u*s)+Vector3.UP*h
	var s:float=g.reach+more
	var h:float=g.wrist-g.shoulder
	var d:=sqrt(s*s+h*h)
	var a:=atan2(h,s)+acos((g.low*g.low+d*d-g.top*g.top)/(2.*g.low*d))
	var e:=Vector2(cos(a),sin(a))*float(g.low)
	var b:=atan2(h-e.y,s-e.x)
	var rest:=Vector2(g.elbow[0],g.elbow[1])
	moving.ArmBase.transform=Transform3D(way,at.call(0.,g.base))
	moving.ArmLow.transform=Transform3D(way*Basis(side,a-rest.angle()),at.call(0.,g.shoulder))
	moving.ArmTop.transform=Transform3D(way*Basis(side,b-atan2(h-rest.y,g.reach-rest.x)),at.call(e.x,g.shoulder+e.y))
	moving.Head.transform=Transform3D(way,at.call(s,g.wrist))
	moving.Beam.transform=Transform3D(way,at.call(s+g.lens,g.disc))
	for k in ARM+["Beam"]: seat(moving[k])

func shine_lamp(on:float):
	var breath=.70+.30*sin(clock*TAU/BREATH)
	var lamp_on=on*bright*breath
	moving.Lamp.set_instance_shader_parameter("faction",hue)
	moving.Lamp.set_instance_shader_parameter("glow",lamp_on)
	halo.visible=lamp_on>0.
	halo.light_color=hue
	halo.light_energy=2.2*lamp_on

func validate_motion():
	if young():
		var g:Dictionary=plan.rig
		var top:Transform3D=moving.ArmTop.transform
		var rest_=Vector2(g.reach-g.elbow[0],g.wrist-g.shoulder-g.elbow[1])
		var hand:Vector3=top*(Vector3(g.along[0],0,g.along[2])*rest_.x+Vector3.UP*rest_.y)
		var knee:Vector3=moving.ArmLow.transform*(Vector3(g.along[0],0,g.along[2])*g.elbow[0]+Vector3.UP*g.elbow[1])
		assert(hand.distance_to(moving.Head.position)<.002 and knee.distance_to(top.origin)<.002)      # the pins stay in their holes
		assert(Vector2(moving.Beam.position.x-plan.table[0],moving.Beam.position.z-plan.table[2]).length()+.42<.75)      # and the light on the table
		return
	for a in heads:
		var out=Vector3(a[1].origin.x,0,a[1].origin.z).normalized()
		for p in a[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var v:Vector3=a[0].transform*p
			# neither into the glass nor over the edge of the cell
			assert(Vector3(v.x,(v.y-1.97)/.98,v.z).length()>2.56)
			assert(maxf(absf(v.x),absf(v.z))<4.)
			assert(v.y>1.98)
