extends "res://rts/tiered.gd"
# Radar. T1 and T2 are the painted house with the long antenna (assets/radar_fine.*): the wheel goes round, the antenna on it
# nods, a cylinder and a rear stay hold it by their pins. T3 (assets/radar_t3_fine.*) has a wide eight-cornered antenna in a fork,
# a cylinder and no stay; the numbers of its wave, box and limits stand in its .json ("wave", "swung", "motion", "tall").
# RTS_NEW_RADAR=0 brings back the older one with the dish.
# signal_caught(from) sends one short wave of light over the antenna (along the rim of the dish), from the side of the find.
const ROUND=16.
const WAVE=1.1
const NOD=20.              # seconds for one nod there and back
const LEAN=8.              # degrees to each side
const SPIN_UP=2.4          # seconds from rest to full speed and back
const LIVE=["Turn","Tilt","Barrel","Rod","Stay"]
var wave=9.
var from_=0.
var pace=0.                # 0 stands .. 1 full speed
var gone=0.                # seconds of full speed: only this turns it, so it never jumps
var rig={}                 # places of the pins, turned with the wheel (assets/radar_fine.json, "rig")
var wired=""               # the look the pins, the points and the wave are made for
var live=[]                # of LIVE the parts this look has
var crown=0.               # metres the marks of the match have to stay above, 0: the height of the rules will do
var hull={}                # points of what moves, for validate_motion

func setup_effects():
	working=true
	if young():
		# the one of the scene is not needed any more; the newer ones of the other levels stay (T3)
		if spares.has(id):
			spares[id].node.queue_free()
			spares.erase(id)
		spare={}
		wire()
		return
	var m=ShaderMaterial.new()
	m.shader=preload("res://rim.gdshader")
	moving.Wave.material_override=m
	moving.Wave.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Every look has its own pins and its own wave: read again whenever another model stands. A wave is made once for a model.
func wire():
	if wired==look: return
	wired=look
	rig={}
	hull={}
	for k in plan.rig:
		var q=plan.rig[k]
		rig[k]=Vector3(q[0],q[1],q[2]) if q.size()==3 else Vector2(q[0],q[1])
	live=LIVE.filter(func(k): return moving.has(k))
	crown=plan.tall+CROWN if plan.has("tall") else 0.
	if not moving.has("Wave"): lay_wave()

# All of the antenna works in sight of any height: it is not in the far model.
func keeps_moving(_part:String)->bool: return young()
# The whole round of the antenna, nodding.
func swung(box:AABB)->AABB:
	if not young(): return box
	var w:Dictionary=plan.get("swung",{"at":[-1.8,2.8,-1.8],"size":[3.6,2.32,3.6]})
	return box.merge(AABB(Vector3(w.at[0],w.at[1],w.at[2]),Vector3(w.size[0],w.size[1],w.size[2])))

# Two thin bands over the edges of the hoop, front and back, and a sheet in the recess over the slats.
func lay_wave():
	var a:float=rig.half.x
	var b:float=rig.half.y
	var ca:float=rig.cut.x
	var cb:float=rig.cut.y
	var ring=[Vector2(-a,-b+cb),Vector2(-a+ca,-b),Vector2(a-ca,-b),Vector2(a,-b+cb),Vector2(a,b-cb),Vector2(a-ca,b),Vector2(-a+ca,b),Vector2(-a,b-cb)]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at:=func(p:Vector2,deep:float)->Vector3: return rig.face+rig.axis*p.x+rig.up*p.y+rig.out*deep-rig.pivot
	var quad:=func(q:Array,kind:float):
		for i in [0,1,2,0,2,3]:
			st.set_uv(Vector2(clampf(q[i][0].x/a*.5+.5,0.,1.),kind))
			st.add_vertex(at.call(q[i][0],q[i][1]))
	# the numbers of the long antenna; another look brings its own
	var w:Dictionary=plan.get("wave",{})
	var rim:Dictionary=w.get("rim",{"inner":[.984,.925],"outer":1.004,"deep":[[.006,-.034],[-.336,-.296]]})
	var sheet:Dictionary=w.get("sheet",{"deep":-.008,"quads":[[[-1.55,-.30],[1.55,-.30],[1.55,.32],[-1.55,.32]]]})
	var inner:Vector2=Vector2(rim.inner[0],rim.inner[1]) if rim.inner is Array else Vector2.ONE*float(rim.inner)
	for i in 8:
		var p:Vector2=ring[i]
		var r:Vector2=ring[(i+1)%8]
		for side in rim.deep:
			quad.call([[p*inner,side[0]],[r*inner,side[0]],[r*float(rim.outer),side[1]],[p*float(rim.outer),side[1]]],1.)
	for q in sheet.quads:
		quad.call(q.map(func(c): return [Vector2(c[0],c[1]),sheet.deep]),0.)
	var n=MeshInstance3D.new()
	n.name="Wave"
	n.mesh=st.commit()
	n.material_override=ShaderMaterial.new()
	n.material_override.shader=preload("res://rim_long.gdshader")
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visible=false
	$Model.add_child(n)
	moving.Wave=n
	seat(n)

# point: where it was found, in the world.
func signal_caught(point=null):
	wave=0.
	from_=0.
	if not point is Vector3: return
	var p=global_transform.affine_inverse()*point
	if young():
		var to=Vector2(p.x,p.z).normalized()
		var way:Vector3=Basis(Vector3.UP,round_())*rig.axis
		from_=.5+.5*to.dot(Vector2(way.x,way.z).normalized())
		return
	from_=wrapf(atan2(p.x,p.z)-moving.Dish.rotation.y,-PI,PI)/TAU

func advance(dt:float):
	wave+=dt
	var go:=progress==1. and working and powered
	pace=move_toward(pace,float(go),dt/SPIN_UP) if progress==1. else 0.
	if progress==1.: gone+=dt*tempo*smoothstep(0.,1.,pace)
	else: gone=0.
	super.advance(dt)

func round_()->float: return -gone*TAU/ROUND

func animate():
	if young():
		painted()
		return
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var turn=Basis(Vector3.UP,-clock*TAU/ROUND) if progress==1. else Basis()
	for name in ["Dish","Wave"]: moving[name].transform=Transform3D(turn,Vector3.ZERO)
	moving.Dish.set_instance_shader_parameter("glow",.72*on)
	tell_wave(on)

func tell_wave(on:float):
	var w=moving.Wave
	w.set_instance_shader_parameter("power",on)
	w.set_instance_shader_parameter("start",from_)
	w.set_instance_shader_parameter("age",clampf(wave/WAVE,0.,1.))
	w.set_instance_shader_parameter("faction",coat(color_index))

func painted():
	wire()
	var on:float=smoothstep(0.,1.,maxf(level,blaze()))
	var shine:=maxf(.64*smoothstep(0.,1.,level),1.2*blaze())
	# what is heard makes the slats a little brighter for a moment
	var heard:=smoothstep(0.,.12,wave/WAVE)*(1.-smoothstep(.55,1.,wave/WAVE))*on
	for k in live: moving[k].set_instance_shader_parameter("glow",shine+(.16*heard if k=="Tilt" else 0.))
	if progress==1.: pose(round_(),deg_to_rad(lean_of())*sin(gone*TAU/NOD))
	moving.Wave.visible=progress==1. and wave<WAVE and on>0.
	tell_wave(on)

func lean_of()->float: return float(plan.get("motion",{}).get("lean",LEAN))

# Every body of the antenna by the turn of the wheel and the lean of the antenna, in radians. The cylinder: its barrel turns on
# the ball of the wheel, its rod on the pin of the antenna, both along one line. The stay (the long antenna only) hangs on the rear
# pin and slides through the bushing of the mast.
func pose(turn:float,lean:float):
	var wheel:=Transform3D(Basis(Vector3.UP,turn),Vector3.ZERO)
	var tilt:=Basis(rig.axis,lean)
	var eye:Vector3=rig.pivot+tilt*(rig.eye-rig.pivot)
	var thrust:=Basis(rig.axis,(rig.eye-rig.ball).signed_angle_to(eye-rig.ball,rig.axis))
	moving.Turn.transform=wheel*Transform3D(Basis(),moving_rest("Turn"))
	moving.Tilt.transform=wheel*Transform3D(tilt,rig.pivot)
	moving.Barrel.transform=wheel*Transform3D(thrust,rig.ball)
	moving.Rod.transform=wheel*Transform3D(thrust,eye)
	if rig.has("pin"):
		var pin:Vector3=rig.pivot+tilt*(rig.pin-rig.pivot)
		var hang:=Basis(rig.axis,(rig.pin-rig.bush).signed_angle_to(pin-rig.bush,rig.axis))
		moving.Stay.transform=wheel*Transform3D(hang,pin)
	moving.Wave.transform=moving.Tilt.transform
	for k in moving: seat(moving[k])

func moving_rest(part:String)->Vector3:
	if not rig.has(part):
		for a in parts: if a[2].name==part: rig[part]=a[1].origin
	return rig[part]

func validate_motion():
	if not young():
		for p in moving.Dish.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var v:Vector3=moving.Dish.transform*p
			# five metres up the rim may look a little over the line of the cell
			assert(Vector2(v.x,v.z).length()<2.10 and v.y>2.8)
		return
	var m:Dictionary=plan.get("motion",{"radius":2.10,"low":2.79,"high":5.12})
	for k in live:
		if not hull.has(k):
			# the farthest points to 26 sides are enough
			hull[k]=[]
			var all:PackedVector3Array=moving[k].mesh.get_faces()
			for i in 27:
				var to=Vector3(i%3-1,i/3%3-1,i/9-1)
				var best=all[0]
				for p in all: if to.dot(p)>to.dot(best): best=p
				hull[k].append(best)
		for p in hull[k]:
			var v:Vector3=moving[k].transform*p
			assert(Vector2(v.x,v.z).length()<m.radius and v.y>m.low and v.y<m.high)
	# every pin stays in its hole
	var eye:Vector3=moving.Tilt.transform*(rig.eye-rig.pivot)
	var ball:Vector3=moving.Turn.transform*(rig.ball-moving_rest("Turn"))
	assert(eye.distance_to(moving.Rod.position)<.001 and ball.distance_to(moving.Barrel.position)<.001)
	assert((moving.Barrel.basis*(rig.eye-rig.ball)).angle_to(eye-ball)<.001)
	if rig.has("pin"):
		var pin:Vector3=moving.Tilt.transform*(rig.pin-rig.pivot)
		var bush:Vector3=moving.Turn.transform*(rig.bush-moving_rest("Turn"))
		assert(pin.distance_to(moving.Stay.position)<.001 and (moving.Stay.basis*(rig.pin-rig.bush)).angle_to(pin-bush)<.001)
