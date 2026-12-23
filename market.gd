extends "res://structure.gd"
# Trade centre. The arm takes from one bowl and puts into the other: trade(1) minerals into elements - a crystal melts in the
# pool; trade(-1) elements into minerals - a drop of the pool falls among the crystals and grows into one; trade(0) - rest.
signal moved(way:int)      # one portion is over
const TRIP=5.6             # seconds there and back
const GEMS=26
const MOTES=18             # 6 trail behind the portion, 12 spring up where it lands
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
var motes:MultiMesh
var mote_bed:MultiMeshInstance3D
var glow:OmniLight3D
var shoulder:Vector3
var links:Array
var held:float
var left:Vector3           # the middle of the minerals
var right:Vector3
static var liquid:ShaderMaterial
static var gem:ShaderMaterial
static var ball:SphereMesh

func setup_effects():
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
	motes=MultiMesh.new()
	motes.transform_format=MultiMesh.TRANSFORM_3D
	motes.use_custom_data=true
	motes.mesh=preload("res://rts/burn.gd").quad()
	motes.instance_count=MOTES
	mote_bed=MultiMeshInstance3D.new()
	mote_bed.multimesh=motes
	mote_bed.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mote_bed.custom_aabb=AABB(Vector3(-4,0,-4),Vector3(8,8,8))
	add_child(mote_bed)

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
		if was<.60 and t>=.60:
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
	sparkle(whole)

# Light goes over with the portion and splashes up where it lands, in the colour of what it has become.
func sparkle(whole:bool):
	var since=drop if way>0 else grown
	var go=whole and (full() or since<1.3)
	mote_bed.visible=go
	if not go: return
	var ink=coat(color_index)
	var blue=Color(.30,.75,1.)
	var from_=blue if way>0 else ink
	var to=ink if way>0 else blue
	var goal=(right if way>0 else left)+Vector3.UP*(.15 if way>0 else .7)
	for i in MOTES:
		var p=Vector3.ZERO
		var size=0.
		var power=0.
		var c=from_
		if i<6:
			var back=t-.012-(i+fposmod(beat*3.,1.))*.011
			if full() and back>.13:
				p=grab_at(back)+Vector3(sin(beat*3.+i*2.1),-.6+.5*sin(beat*2.3+i),cos(beat*2.7+i*1.7))*.16
				size=.17*(1.-i/8.)
				power=.9*(1.-i/6.)
		elif since<1.3:
			c=to
			var life=.7+.1*(i%6)
			var q=since/life
			if q<1.:
				var a=i*2.39996
				var u=Vector3(cos(a)*(1.0+.25*(i%4)),2.6+.5*(i%3),sin(a)*(1.0+.25*(i%4)))
				p=goal+u*since+Vector3.DOWN*2.4*since*since
				size=(.17+.06*(i%3))*(1.-q*q)
				power=1.-q*q
		motes.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(maxf(size,.0001),maxf(size,.0001),1.)),p))
		motes.set_instance_custom_data(i,Color(c.r*1.9+.25,c.g*1.9+.25,c.b*1.9+.25,power))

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
	# the wrist stays within reach, the grab over the bowls
	var tip=grab_at(t)
	assert((tip+Vector3.UP*held-shoulder).length()<links[0]+links[1]-.02)
	assert(tip.y>1.3)
	var from_tower=Vector2(tip.x,tip.z).distance_to(Vector2(-.742,-.742))
	assert(from_tower>1.95 or tip.y>4.3)
