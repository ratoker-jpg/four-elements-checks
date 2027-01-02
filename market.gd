extends "res://rts/tiered.gd"
# Trade centre. The arm takes from one bowl and puts into the other: trade(1) minerals into elements - a crystal melts in the
# pool; trade(-1) elements into minerals - a drop of the pool falls among the crystals and grows into one; trade(0) - rest.
# The painted house of T3 (young(), docs/passports/торговый_центр_зелёный.md) has no arm: a portion of light runs along the
# copper pipe from one tower into the round fire and on into the other, the scales lean the way of the deal, the heap in one
# window goes down and the one in the other grows. RTS_NEW_MARKET=0 keeps the older house and its arm.
signal moved(way:int)      # one portion is over
const TRIP=5.6             # seconds there and back
const GEMS=26
const Outpost=preload("res://outpost.gd")
var way=1
var next=1
var t=0.                   # of the trip, 0..1
var pace=0.
var beat=0.
var drop=9.
var grown=9.               # seconds since a new crystal came to the minerals
var taken=9.
var gems:MultiMesh
var cargo:MeshInstance3D
var glow:OmniLight3D
var shoulder:Vector3
var links:Array
var held:float
var left:Vector3           # the middle of the minerals
var right:Vector3
static var liquid:ShaderMaterial
static var gem:ShaderMaterial
static var ball:SphereMesh
# the painted house: how full the two windows are (1 as drawn), where its moving parts rest
const YOUNG=["Ore","Gem","Eye","Beam","PanL","PanR","PulseL","PulseR"]
const DEAL=.80             # of the trip: the portion has arrived
var crown=0.               # metres the marks of the match have to stay above, 0: the height of the rules will do
var fill={"Ore":1.,"Gem":1.}
var rest={}

func setup_effects():
	if young():
		setup_young()
		return
	shoulder=v(plan.arm.joint)
	links=plan.arm.links
	held=plan.arm.grab
	left=v(plan.minerals)
	right=v(plan.elements)
	if liquid==null:
		liquid=ShaderMaterial.new()
		liquid.shader=preload("res://pool.gdshader")
		gem=ShaderMaterial.new()
		gem.shader=preload("res://ore.gdshader")
		ball=SphereMesh.new()
		ball.radius=.20
		ball.height=.44
		ball.radial_segments=10
		ball.rings=5
	if Outpost.lump==null: Outpost.lump=Outpost.make_lump()
	moving.Pool.material_override=liquid
	for name in ["Pool","ArmB","Grab"]: moving[name].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gems=MultiMesh.new()
	gems.transform_format=MultiMesh.TRANSFORM_3D
	gems.mesh=Outpost.lump
	gems.instance_count=GEMS
	var n=MultiMeshInstance3D.new()
	n.multimesh=gems
	n.material_override=gem
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb=AABB(Vector3(-4,0,-4),Vector3(8,4,8))
	add_child(n)
	cargo=MeshInstance3D.new()
	cargo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cargo)
	glow=beam(right+Vector3.UP*.7,2.8)

static func v(q)->Vector3: return Vector3(q[0],q[1],q[2])

# -1, 0, 1. The portion on the way is finished first.
func trade(to:int): next=to

func advance(dt:float):
	beat+=dt
	drop+=dt
	grown+=dt
	taken+=dt
	var go=active and (next!=0 or t>0.)
	pace=move_toward(pace,float(go),dt/.8)
	if t==0. and next!=0 and next!=way: way=next
	if pace>0. and (t>0. or next!=0):
		var was=t
		t+=smoothstep(0.,1.,pace)*dt*tempo/TRIP
		if was<.14 and t>=.14: taken=0.
		var at=DEAL if young() else .60
		if was<at and t>=at:
			if way>0: drop=0.
			else: grown=0.
			moved.emit(way)
		if t>=1.: t=0. if next!=0 else 0.
	super.advance(dt)

func full()->bool: return t>.15 and t<.60 and progress==1.

# The way of the grab: down into the source, up, over, down into the goal, up, back.
func grab_at(q:float)->Vector3:
	var a=left if way>0 else right
	var b=right if way>0 else left
	var low_a=a.y+(.42 if way>0 else .16)
	var low_b=b.y+(.30 if way>0 else .62)
	var high=float(plan.rim)+.95
	var over=smoothstep(.22,.50,q)*(1.-smoothstep(.70,.98,q))
	var y=high
	if q<.22: y=lerpf(low_a,high,maxf(1.-smoothstep(.0,.11,q),smoothstep(.13,.22,q)))
	elif q>.48 and q<.74: y=lerpf(high,low_b,smoothstep(.49,.57,q)*(1.-smoothstep(.63,.72,q)))
	var p=a.lerp(b,over)
	# round the front, never through the tower
	var out=((a+b)*.5-Vector3(shoulder.x,0,shoulder.z))
	out.y=0.
	p+=out.normalized()*.30*sin(over*PI)
	return Vector3(p.x,y+.10*sin(over*PI),p.z)

func animate():
	if young():
		animate_young()
		return
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var whole=progress==1.
	var tip=grab_at(t)
	var wrist=tip+Vector3.UP*held
	reach(wrist,on)
	var g=moving.Grab
	g.transform=Transform3D(Basis(Vector3.UP,atan2(wrist.x-shoulder.x,wrist.z-shoulder.z)),wrist)
	g.set_instance_shader_parameter("glow",(.5+.4*float(full()))*on)
	var ink=coat(color_index)
	var pool=moving.Pool
	pool.set_instance_shader_parameter("faction",ink)
	pool.set_instance_shader_parameter("power",on)
	pool.set_instance_shader_parameter("stir",clock)
	pool.set_instance_shader_parameter("drop",minf(drop,taken if way<0 else 9.))
	glow.visible=whole and on>0.
	glow.light_color=ink
	glow.light_energy=on*(1.1+1.6*exp(-drop*2.2))
	cargo.visible=full()
	if cargo.visible:
		var melt=smoothstep(.55,.60,t)
		if way>0:
			cargo.mesh=Outpost.lump
			cargo.material_override=gem
			cargo.transform=Transform3D(Basis(Vector3.UP,t*2.).scaled(Vector3.ONE*(1.45-.7*melt)),tip+Vector3(0,-.12,0))
		else:
			cargo.mesh=ball
			light_up(cargo)
			tint(cargo,.95*on)
			var wob=.06*sin(beat*7.)
			cargo.transform=Transform3D(Basis.from_scale(Vector3(1.-wob,1.+wob*1.5,1.-wob)*(1.-.4*melt)),tip+Vector3(0,.02,0))
	heap(whole)

func reach(to:Vector3,on:float):
	var a:float=links[0]
	var b:float=links[1]
	var dir=to-shoulder
	var long=clampf(dir.length(),.4,a+b-.02)
	dir=dir.normalized()
	var side=dir.cross(Vector3.UP).normalized()
	var bend=side.cross(dir).normalized()
	if bend.y<0.: bend=-bend
	var k=(a*a-b*b+long*long)/(2.*long)
	var elbow=shoulder+dir*k+bend*sqrt(maxf(0.,a*a-k*k))
	moving.ArmA.transform=Transform3D(along(elbow-shoulder),shoulder)
	moving.ArmB.transform=Transform3D(along(shoulder+dir*long-elbow),elbow)
	for n in ["ArmA","ArmB"]: moving[n].set_instance_shader_parameter("glow",.75*on)
static func along(d:Vector3)->Basis:
	d=d.normalized()
	var x=Vector3.UP.cross(d).normalized()
	return Basis(x,d.cross(x),d)

# A druse of minerals: the tall ones in the middle. The last one is the one that comes and goes.
func heap(whole:bool):
	for i in GEMS:
		if not whole:
			gems.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.0001),left))
			continue
		var r=sqrt((i+.5)/GEMS)*float(plan.bowl)*.84
		var a=i*2.39996
		var out=Vector3(cos(a),0,sin(a))
		var size=lerpf(3.4,1.15,r/float(plan.bowl))
		if i==0:
			# taken away it grows again, brought in it springs up
			var since=taken if way>0 else grown
			size*=lerpf(.45,1.,smoothstep(0.,1.6,since)) if since<8. else 1.
		var axis=Vector3.UP.cross(out).normalized()
		gems.set_instance_transform(i,Transform3D((Basis(axis,.42*r)*Basis(Vector3.UP,i*1.7)).scaled(Vector3.ONE*size),left+out*r+Vector3.UP*.02))

func validate_motion():
	if young():
		validate_young()
		return
	# the wrist stays within reach, the grab over the bowls
	var tip=grab_at(t)
	assert((tip+Vector3.UP*held-shoulder).length()<links[0]+links[1]-.02)
	assert(tip.y>1.3)
	var from_tower=Vector2(tip.x,tip.z).distance_to(Vector2(-.742,-.742))
	assert(from_tower>1.95 or tip.y>4.3)

# ---------- the painted house ----------
func setup_young():
	# this house is the same on all tiers: the one of the scene is not needed any more
	for k in spares: spares[k].node.queue_free()
	spares.clear()
	spare={}
	for n in YOUNG: rest[n]=moving[n].transform
	for n in ["PanL","PanR","PulseL","PulseR"]: moving[n].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the light in front of the round fire
	glow=beam(v(plan.eye.at)+Vector3(1,0,1).normalized()*.6,3.4)
	crown=common.end.y+CROWN

# From afar the heaps, the round fire and the scales stay: without them the windows are empty and the fire a hole.
func keeps_moving(part:String)->bool: return young() and not part.begins_with("Pulse")

func leave_young():
	t=0.
	way=1
	next=1
	pace=0.
	fill={"Ore":1.,"Gem":1.}

static func ramp(a:float,b:float,x:float)->float: return smoothstep(a,b,x)

# Where the portion of light is on its pipe, 0 at the tower, 1 at the fire.
func portions()->Vector2:
	var first=ramp(.18,.42,t)
	var second=ramp(.55,.80,t)
	return Vector2(first,1.-second) if way>0 else Vector2(1.-second,first)

func advance_fill(dt:float):
	# the source empties while the portion leaves it and fills again when it has arrived; the goal makes room as the
	# portion goes, and grows when it comes
	var source=1.
	var goal=1.
	if t>0.:
		if t<DEAL: source=1.-ramp(.05,.35,t)
		goal=1.-.6*ramp(0.,.45,t) if t<.65 else .4+.6*ramp(.65,.95,t)
	var want={"Ore":source,"Gem":goal} if way>0 else {"Ore":goal,"Gem":source}
	for k in want: fill[k]=move_toward(fill[k],want[k],dt*(2. if want[k]<fill[k] else .7))

func animate_young():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var whole=progress==1.
	if whole: advance_fill(tick)
	var eye=ramp(.36,.46,t)*(1.-ramp(.52,.72,t))
	var tilt=float(plan.scales.tilt)*ramp(0.,.35,t)*(1.-ramp(.80,1.,t))*way
	var parts_glow=maxf(.64*smoothstep(0.,1.,level),1.2*blaze())
	shine_parts(["Ore","Gem","Beam","PanL","PanR"])
	moving.Eye.set_instance_shader_parameter("glow",parts_glow*(1.+1.0*eye))
	if whole:
		for k in ["Ore","Gem"]:
			var r:Transform3D=rest[k]
			moving[k].transform=Transform3D(r.basis,r.origin+Vector3.DOWN*float(plan.sink)*(1.-fill[k]))
		var e:Transform3D=rest.Eye
		moving.Eye.transform=Transform3D(e.basis*Basis.from_scale(Vector3(1,1,1.+float(plan.eye.grow)*eye)),e.origin)
		var b:Transform3D=rest.Beam
		moving.Beam.transform=Transform3D(b.basis*Basis(Vector3.BACK,tilt),b.origin)
		# the pans hang at the ends of the beam, always upright
		var turned=Basis(Vector3.UP,deg_to_rad(45.))
		var axis=v(plan.scales.axis)
		for q in [["PanL",-1.],["PanR",1.]]:
			var end:Vector3=axis+turned*(Basis(Vector3.BACK,tilt)*Vector3(q[1]*float(plan.scales.arm),0,0))
			moving[q[0]].transform=Transform3D(rest[q[0]].basis,end)
		for n in ["Ore","Gem","Eye","Beam","PanL","PanR"]: seat(moving[n])
	var runs=portions()
	for k in 2:
		var n=moving[["PulseL","PulseR"][k]]
		var u:float=runs[k]
		# at both ends it goes into a wall: not there
		n.visible=whole and t>0. and u>.001 and u<.999 and on>.02
		if not n.visible: continue
		var path:Array=plan.pulse[n.name]
		var i=mini(int(u*(path.size()-1)),path.size()-2)
		var part=u*(path.size()-1)-i
		var a:Array=path[i]
		var c:Array=path[i+1]
		n.transform=Transform3D(Basis(Vector3.UP,deg_to_rad(lerpf(a[3],c[3],part))),v(a).lerp(v(c),part))
		n.set_instance_shader_parameter("glow",1.2*on)
		seat(n)
	glow.visible=whole and on>0.
	glow.light_color=coat(color_index)
	glow.light_energy=on*(.5+1.8*eye)

func validate_young():
	for k in fill: assert(fill[k]>=0. and fill[k]<=1.0001)
	for n in ["PanL","PanR"]: assert(absf(moving[n].position.y-float(plan.scales.axis[1]))<=float(plan.scales.arm)*sin(float(plan.scales.tilt))+.001)
	for n in ["PulseL","PulseR"]:
		var q:Vector3=moving[n].position
		assert(maxf(absf(q.x),absf(q.z))<4. and absf(q.y-float(plan.pulse[n][0][1]))<.01)
