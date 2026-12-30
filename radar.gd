extends "res://rts/tiered.gd"
# Radar. On every tier it is the painted house with the long antenna (assets/radar_fine.*): the wheel goes round, the antenna on it
# nods, a cylinder and a rear stay hold it by their pins. RTS_NEW_RADAR=0 brings back the older one with the dish.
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
var hull={}                # points of what moves, for validate_motion

func setup_effects():
	working=true
	if young():
		# this house is the same on all tiers: the one of the scene is not needed any more
		for k in spares: spares[k].node.queue_free()
		spares.clear()
		spare={}
		for k in plan.rig:
			var q=plan.rig[k]
			rig[k]=Vector3(q[0],q[1],q[2]) if q.size()==3 else Vector2(q[0],q[1])
		lay_wave()
		return
	var m=ShaderMaterial.new()
	m.shader=preload("res://rim.gdshader")
	moving.Wave.material_override=m
	moving.Wave.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# All of the antenna works in sight of any height: it is not in the far model.
func keeps_moving(_part:String)->bool: return young()
# The whole round of the antenna, nodding.
func swung(box:AABB)->AABB: return box.merge(AABB(Vector3(-1.8,2.8,-1.8),Vector3(3.6,2.32,3.6))) if young() else box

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
	for i in 8:
		var p:Vector2=ring[i]
		var r:Vector2=ring[(i+1)%8]
		for side in [[.006,-.034],[-.336,-.296]]:
			quad.call([[p*Vector2(.984,.925),side[0]],[r*Vector2(.984,.925),side[0]],[r*1.004,side[1]],[p*1.004,side[1]]],1.)
	quad.call([[Vector2(-1.55,-.30),-.008],[Vector2(1.55,-.30),-.008],[Vector2(1.55,.32),-.008],[Vector2(-1.55,.32),-.008]],0.)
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
	var on:float=smoothstep(0.,1.,maxf(level,blaze()))
	var shine:=maxf(.64*smoothstep(0.,1.,level),1.2*blaze())
	# what is heard makes the slats a little brighter for a moment
	var heard:=smoothstep(0.,.12,wave/WAVE)*(1.-smoothstep(.55,1.,wave/WAVE))*on
	for k in LIVE: moving[k].set_instance_shader_parameter("glow",shine+(.16*heard if k=="Tilt" else 0.))
	if progress==1.: pose(round_(),deg_to_rad(LEAN)*sin(gone*TAU/NOD))
	moving.Wave.visible=progress==1. and wave<WAVE and on>0.
	tell_wave(on)

# Every body of the antenna by the turn of the wheel and the lean of the antenna, in radians. The cylinder: its barrel turns on
# the ball of the wheel, its rod on the pin of the antenna, both along one line. The stay hangs on the rear pin and slides
# through the bushing of the mast.
func pose(turn:float,lean:float):
	var wheel:=Transform3D(Basis(Vector3.UP,turn),Vector3.ZERO)
	var tilt:=Basis(rig.axis,lean)
	var eye:Vector3=rig.pivot+tilt*(rig.eye-rig.pivot)
	var pin:Vector3=rig.pivot+tilt*(rig.pin-rig.pivot)
	var thrust:=Basis(rig.axis,(rig.eye-rig.ball).signed_angle_to(eye-rig.ball,rig.axis))
	var hang:=Basis(rig.axis,(rig.pin-rig.bush).signed_angle_to(pin-rig.bush,rig.axis))
	moving.Turn.transform=wheel*Transform3D(Basis(),moving_rest("Turn"))
	moving.Tilt.transform=wheel*Transform3D(tilt,rig.pivot)
	moving.Barrel.transform=wheel*Transform3D(thrust,rig.ball)
	moving.Rod.transform=wheel*Transform3D(thrust,eye)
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
	for k in LIVE:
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
			assert(Vector2(v.x,v.z).length()<2.10 and v.y>2.79 and v.y<5.12)
	# every pin stays in its hole
	var eye:Vector3=moving.Tilt.transform*(rig.eye-rig.pivot)
	var pin:Vector3=moving.Tilt.transform*(rig.pin-rig.pivot)
	var ball:Vector3=moving.Turn.transform*(rig.ball-moving_rest("Turn"))
	var bush:Vector3=moving.Turn.transform*(rig.bush-moving_rest("Turn"))
	assert(eye.distance_to(moving.Rod.position)<.001 and pin.distance_to(moving.Stay.position)<.001 and ball.distance_to(moving.Barrel.position)<.001)
	assert((moving.Barrel.basis*(rig.eye-rig.ball)).angle_to(eye-ball)<.001 and (moving.Stay.basis*(rig.pin-rig.bush)).angle_to(pin-bush)<.001)
