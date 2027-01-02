extends "res://rts/tiered.gd"
# Shield generator. At work the petals open and the core shines; give() - a shield has gone to somebody: the core flares softly.
# The shield round a tank is rts/shield.gd.
# The painted house (assets/shield_t3_fine.*) has a cylinder and a rod beside each petal: they are led by the pin on the petal, plan.rig.
# RTS_NEW_SHIELD=0 keeps the older one for comparison.
const OPEN=.52             # radians
const SWING=2.4            # seconds to open
const WIDEST=OPEN+.08      # with the sway and the flare on top
const LIVE=["Petal","Cyl","Rod"]
var open=0.
var gave=9.
var petals=[]              # node, its place when closed; of the painted house also its cylinder and rod
var held=""                # whose petals these are
var core:OmniLight3D
var at:Vector3
var crown=0.               # metres the marks of the match have to stay above, 0: the height of the rules will do
static var glass:ShaderMaterial
static var ball:ShaderMaterial

func setup_effects():
	core=beam(Vector3.ZERO,5.)
	take()
	if young():
		# this house is the same on all tiers: the one of the scene is not needed any more
		for k in spares: spares[k].node.queue_free()
		spares.clear()
		spare={}

func place_lamps(): take()

func take():
	if held==look: return
	held=look
	at=Vector3(plan.core[0],plan.core[1],plan.core[2])
	core.position=at+Vector3(0,.9,0)
	petals=[]
	for i in 8:
		var n=moving["Petal%d"%i]
		if not young(): n.mesh=moving.Petal0.mesh
		petals.append([n,n.transform,moving.get("Cyl%d"%i),moving.get("Rod%d"%i)])
	moving.Bubble.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if young():
		if ball==null:
			ball=ShaderMaterial.new()
			ball.shader=preload("res://shield_ball.gdshader")
		moving.Bubble.material_override=ball
		crown=common.end.y+CROWN
	else:
		if glass==null:
			glass=ShaderMaterial.new()
			glass.shader=preload("res://dome.gdshader")
		moving.Bubble.material_override=glass
		moving.Bubble.set_instance_shader_parameter("made",1.)
		core.light_color=Color(.20,.72,1.)
		crown=0.

func give(): gave=0.

# From afar the petals and the core stay: without them it is another house.
func keeps_moving(part:String)->bool: return part.begins_with("Petal") or part=="Bubble"
# The tips of the open petals stand higher than all the rest.
func swung(box:AABB)->AABB:
	if not plan.has("rig"): return box
	return box.merge(AABB(Vector3(-3.4,2.5,-3.4),Vector3(6.8,2.7,6.8)))

func advance(dt:float):
	open=move_toward(open,float(active),dt/SWING)
	gave+=dt
	super.advance(dt)

func animate():
	take()
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var wide=smoothstep(0.,1.,open)
	var flare=exp(-pow((gave-.25)/.28,2.))
	core.visible=on>0.
	core.light_energy=on*(.5+2.6*wide+2.6*flare)
	var b=moving.Bubble
	if young():
		core.light_color=coat(color_index)
		core.light_energy*=.7
		shine_parts(moving.keys().filter(func(k): return k!="Bubble"))
		b.set_instance_shader_parameter("faction",coat(color_index))
		b.set_instance_shader_parameter("power",on*(.55+.45*wide))
		b.set_instance_shader_parameter("flare",flare*on)
		b.set_instance_shader_parameter("sweep",clock*.9)
		if progress<1.: return       # while it is being put up its parts come down one by one
	for i in 8:
		# they do not move as one: a wave goes round
		var k=smoothstep(0.,1.,clampf(open*1.35-.05*absf(i-4.),0.,1.))
		var sway=.018*sin(clock*1.1+i*.78)*wide
		swing(petals[i],OPEN*k+sway+.06*flare*(wide if young() else 1.))
	var size=(1. if young() else float(plan.radius))*(1.+.02*sin(clock*1.6)*wide+.07*flare)
	b.transform=Transform3D(Basis(Vector3.UP,clock*.12).scaled(Vector3.ONE*size),at+Vector3.UP*(.22*wide))
	if young(): return
	b.set_instance_shader_parameter("power",clampf(on*(.6+.7*wide)+.4*flare*on,0.,1.4))
	b.set_instance_shader_parameter("sweep",clock*.9)
	b.set_instance_shader_parameter("look_a",Vector4(.3,1.,.3,(1.15*wide+.8*flare)*on))

# The petal turns on its hinge; the pin on it leads the head of the rod, the cylinder leans after it on its own pin.
func swing(q:Array,angle:float):
	q[0].transform=q[1]*Transform3D(Basis(Vector3.RIGHT,angle),Vector3.ZERO)
	if q[2]==null: return
	var r=plan.rig
	var arm=Vector2(r.lug[0]-r.hinge[0],r.lug[1]-r.hinge[1]).rotated(-angle)
	var way=Vector2(r.hinge[0],r.hinge[1])+arm-Vector2(r.foot[0],r.foot[1])      # out, up: from the foot to the pin
	var lean=q[1].basis*Basis(Vector3.RIGHT,atan2(way.x,way.y))
	q[2].transform=Transform3D(lean,q[2].position)
	q[3].transform=Transform3D(lean,q[2].position+lean.y*way.length())

func validate_motion():
	for q in petals:
		for p in q[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var v:Vector3=q[0].transform*p
			assert(maxf(absf(v.x),absf(v.z))<4.05 and v.y>.9)
		if q[2]==null: continue
		# the rod stays in its cylinder and its head on the pin of the petal
		var r=plan.rig
		var pin:Vector3=q[0].transform*Vector3(r.side,r.lug[1]-r.hinge[1],r.lug[0]-r.hinge[0])
		var out:float=q[3].position.distance_to(q[2].position)
		assert(pin.distance_to(q[3].position)<.002 and out>.82 and out<1.15)
