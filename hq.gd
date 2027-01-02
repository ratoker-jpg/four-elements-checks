extends "res://rts/tiered.gd"
# The headquarters has two houses in one node, which the map and the match hold. While its side is in T1 the newer one stands
# (assets/hq_fine.*): gate, generator and lamps shine in the colour of the side, the lamp of the mast beats while it works, the
# service door behind opens now and then. From T2 on it is the older one (assets/hq.*) with its storeys (rts/house_state.gd),
# until assets/hq_t2_fine.* and hq_t3_fine.* are there (rts/tiered.gd). set_tier() changes only what stands.
const State=preload("res://rts/house_state.gd")
const ROUND=17.              # seconds from one opening of the door to the next
const WIDE=deg_to_rad(104.)
var porch=OmniLight3D.new()
var stove:OmniLight3D        # of the generator
var burst:MeshInstance3D     # the flash under which one house gives way to the other
static var burst_mesh:ArrayMesh
# The door when shut, of the house that stands now: exchange() moves the door before place_lamps() is called, and with the
# place kept from the house before, the door of T2 and T3 went under the ground.
var door_rest:Transform3D:
	get:
		for p in parts: if p[0]==moving.get("Door"): return p[1]
		return Transform3D.IDENTITY
var door=0.                  # 0 shut .. 1 open
var turn=0.                  # seconds the crystal and the fan of the house of T3 have been turning: without energy they run down
static var vessel:ShaderMaterial    # its glass, as that of the generator: the far wall and then the near one
var halo=[]                  # of the crystal of T3: a wide soft light in the colour of the side and a white one in its heart
var crown=0.                 # metres the marks of the match have to stay above, 0: the height of the rules will do


func first_from()->int: return 2      # its growth must be seen: the house of T1 does not stay

func _ready():
	super._ready()
	State.warm("hq")      # the storeys of the older house: loaded before the battle, not in the middle of it

func setup_effects():
	porch.light_specular=0.
	add_child(porch)
	stove=beam(Vector3(-6.3,1.7,-1.1),3.4)
	place_lamps()

func glass_skin()->ShaderMaterial:
	if not vessel:
		vessel=ShaderMaterial.new()
		vessel.shader=preload("res://house_glass.gdshader")
		vessel.set_shader_parameter("low_high",Vector2(3.76,6.62))
		vessel.set_shader_parameter("far_side",1.)
		vessel.render_priority=-1
		var near=ShaderMaterial.new()
		near.shader=vessel.shader
		near.set_shader_parameter("low_high",Vector2(3.76,6.62))
		vessel.next_pass=near
	return vessel

func place_lamps():
	if young():
		if look=="hq_t2_fine":       # its gate stands further out; the second lamp is at the glass of the cooling pipes
			porch.position=Vector3(0.,1.65,5.05)
			porch.omni_range=3.1
			stove.position=Vector3(-5.75,1.3,.45)
			stove.omni_range=2.6
		elif look=="hq_t3_fine":     # the second lamp is the crystal behind the glass
			porch.position=Vector3(0.,1.65,5.65)
			porch.omni_range=3.1
			stove.position=Vector3(-.42,9.75,-.42)
			stove.omni_range=3.6
			moving.Glass.material_override=glass_skin()
			moving.Glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			porch.position=Vector3(-.07,1.75,3.95)
			porch.omni_range=3.3
			stove.position=Vector3(-6.3,1.7,-1.1)
			stove.omni_range=3.4
		crown=common.end.y+CROWN
		return
	porch.position=Vector3(4.44,1.52,4.44)
	porch.light_color=Color(.14,.83,1.)
	porch.omni_range=2.86
	stove.visible=false
	crown=0.

func leave_young():
	shut()
	unhalo()

# Two soft discs between the crystal and the eye, added to what is behind them: the pylons of the crown still hide them.
func shine_crystal(power:float):
	var cam=get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam: return
	if halo.is_empty():
		if not pool_skin:
			pool_skin=ShaderMaterial.new()
			pool_skin.shader=preload("res://rts/lamp_pool.gdshader")
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
			st.set_uv(q)
			st.add_vertex(Vector3(q.x,q.y,0.))
		var mesh=st.commit()
		for i in 2:
			var n=MeshInstance3D.new()
			n.mesh=mesh
			n.material_override=pool_skin
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(n)
			halo.append(n)
	var at:Vector3=global_transform*(moving.Crystal.position+Vector3.UP*1.1)+cam.global_basis.z*1.2
	for i in 2:
		var n:MeshInstance3D=halo[i]
		var size:Vector2=[Vector2(1.6,2.15),Vector2(.50,1.20)][i]
		n.visible=power>0.
		n.global_transform=Transform3D(cam.global_basis*Basis.from_scale(Vector3(size.x,size.y,1.)),at)
		n.set_instance_shader_parameter("hue",Color(coat(color_index).lerp(Color.WHITE,[.12,.9][i]),1.))
		n.set_instance_shader_parameter("power",[2.0,3.8][i]*power)

func unhalo():
	for n in halo: n.free()
	halo.clear()
func shut():
	door=0.
	if not moving.has("Door"): return
	moving.Door.transform=door_rest
	seat(moving.Door)

# The far model of T3 has no crystal, glass or fan: without them the tower would be empty from afar.
func keeps_moving(part:String)->bool: return look=="hq_t3_fine" and part in ["Crystal","Glass","Fan"]

# The door sweeps behind the house: the common box takes every position of it in.
func swung(box:AABB)->AABB:
	if not moving.has("Door"): return box
	var n:MeshInstance3D=moving.Door
	var rest:Transform3D=n.transform
	for i in 56: box=box.merge(rest*Transform3D(Basis(Vector3.BACK,deg_to_rad(i*2.)),Vector3.ZERO)*n.mesh.get_aabb())
	return box

# Heavy steel on two hinges: it starts slowly, swings a little past and settles; it falls shut and gives one small knock.
static func swing(t:float)->float:
	if t<2.: return 0.
	if t<5.:
		var a=t-2.
		return smoothstep(0.,1.15,a)+.045*sin((a-1.)*7.)*exp(-(a-1.)*2.6)*smoothstep(.95,1.1,a)
	if t<7.4: return 1.
	var b=(t-7.4)/1.05
	if b<1.: return 1.-b*b*(1.6-.6*b)
	return maxf(0.,.028*sin((b-1.)*9.)*exp(-(b-1.)*5.))

# From the camera to the middle of the common box, as the engine measures it.
func far_off()->bool:
	var cam=get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam!=null and cam.global_position.distance_to($Model.global_transform*common.get_center())>FAR

# The distant view knows no open door: an open one keeps the near view, and from afar it is not opened.
func work_door():
	if not moving.has("Door"): return
	var want=swing(fposmod(clock,ROUND)) if active else 0.
	if active:
		# a round begins only at its beginning, never with the door already half way
		if door<=0. and want>0. and (want>.06 or far_off()): want=0.
		door=want
	else: door=move_toward(door,0.,tick*.9)
	var pose=door_rest*Transform3D(Basis(Vector3.BACK,door*WIDE),Vector3.ZERO)
	if not pose.is_equal_approx(moving.Door.transform):
		moving.Door.transform=pose
		seat(moving.Door)
	hold(door>0.)

# One soft bright disc between the house and the eye, half a second: day or night the change is not seen as a jump.
func flash():
	var f:=smoothstep(.76,1.,flare)
	if f<=0.:
		if burst:
			burst.queue_free()
			burst=null
		return
	var cam=get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam: return
	if not burst:
		if not burst_mesh:
			var st=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for q in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
				st.set_uv(q)
				st.add_vertex(Vector3(q.x,q.y,0.)*9.)
			burst_mesh=st.commit()
		burst=MeshInstance3D.new()
		burst.mesh=burst_mesh
		burst.material_override=pool_skin
		burst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(burst)
	# an orthographic camera sees it where the house is, however much nearer to it the disc stands
	burst.global_transform=Transform3D(cam.global_basis,global_position+Vector3.UP*4.+cam.global_basis.z*11.)
	burst.set_instance_shader_parameter("hue",Color(coat(color_index).lerp(Color.WHITE,.45),1.))
	burst.set_instance_shader_parameter("power",2.3*f)

func animate():
	porch.visible=level>0.
	flash()
	if young():
		var hue=coat(color_index)
		porch.light_color=hue
		stove.light_color=hue
		stove.visible=porch.visible
		var calm:float=(1.-.55*wound)*(.94+.09*sin(clock*2.))*level
		porch.light_energy=.85*calm
		stove.light_energy=(.42+.09*sin(clock*3.1))*calm
		if moving.has("Crystal"): work_crystal(calm)
		if progress<1.: return
		var beat:float=(.16+1.05*pow(.5+.5*sin(clock*2.7),3.))*level
		if moving.has("Radar"): moving.Radar.set_instance_shader_parameter("glow",beat)
		far.set_instance_shader_parameter("beat",beat)
		work_door()
		return
	porch.light_energy=(.94+.09*sin(clock*2.))*level
	moving.Radar.set_instance_shader_parameter("glow",.64*smoothstep(0.,1.,level))
	if progress==1.: moving.Radar.rotation.y=-clock*.69

# The house of T3: the crystal turns slowly behind its glass, by day and by night, and the fan of the middle storey faster.
func work_crystal(calm:float):
	stove.light_energy=(1.25+.2*sin(clock*1.7))*calm
	moving.Crystal.set_instance_shader_parameter("glow",maxf((.98+.14*sin(clock*1.7))*level,1.2*blaze()))
	moving.Fan.set_instance_shader_parameter("glow",maxf(.64*level,1.2*blaze()))
	tint(moving.Glass,.42*maxf(calm,blaze()))
	shine_crystal(maxf(calm*(.94+.12*sin(clock*1.7)),blaze()) if progress==1. else 0.)
	if progress<1.: return
	turn+=tick*tempo*level
	moving.Crystal.rotation.y=turn*TAU/14.
	moving.Fan.rotation.x=turn*TAU/3.2
	seat(moving.Crystal)
	seat(moving.Fan)

func validate_motion():
	assert(porch.visible==(level>0.))
	if progress<1.: return
	if young():
		assert(door>=0. and door<1.06)
		return
	var n=moving.Radar
	for p in n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var v=n.transform*p
		if v.y<=7.9:
			assert(Vector2(v.x,v.z).length()<.61 and v.y>=7.81)
		else: assert(Vector2(v.x,v.z).length()<1.08)
