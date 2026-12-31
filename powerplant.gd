extends "res://rts/tiered.gd"
# Two houses in one node (rts/tiered.gd): the painted one (assets/generator_fine.*) with clear glass over a turning coil, and the
# older one with its steam. RTS_NEW_POWERPLANT=0 keeps the older one for comparison.
const MOUTHS=[Vector3(-1.89,6.43,-1.82),Vector3(1.89,5.49,-1.82)]
const PUFFS=9            # per tower
const LIFE=5.4           # seconds from the mouth to nothing
const PULSE=3.6          # shared breathing of all coils
const TURN=12.           # seconds for one turn of the coils of the painted house
const WHEEL=20.          # seconds for one turn of the ring of the house of T3
const COAST=3.           # seconds for the ring to stop without energy, and to get to speed again
const GEAR=8.            # turns of a roller for one of the ring, backwards
# The rollers under the ring: each turns about its own axis, outwards from the middle of the house.
const AXES={"RollerA":Vector3(.809,0,-.5878),"RollerB":Vector3(.1045,0,-.9945),"RollerC":Vector3(-.9945,0,.1045),"RollerD":Vector3(-.5878,0,.809)}
static var clear:ShaderMaterial    # its glass: the far wall and then the near one
static var grain:ImageTexture
var mist=[]
var bay:OmniLight3D
var swing=0.               # angle of the ring
var pace=0.                # its speed, 0..1 of the full one
var crown=0.               # metres the marks of the match have to stay above, 0: the height of the rules will do

func stem()->String: return "generator"

func glass_skin()->ShaderMaterial:
	if not clear:
		clear=ShaderMaterial.new()
		clear.shader=preload("res://house_glass.gdshader")
		clear.set_shader_parameter("far_side",1.)
		clear.render_priority=-1
		var near=ShaderMaterial.new()
		near.shader=clear.shader
		clear.next_pass=near
	return clear

func leave_young():
	pace=0.
	swing=0.

func place_lamps():
	var fresh=young()
	bay.position=Vector3(2.97,1.6,2.97) if fresh else Vector3(0,1.95,3.35)
	bay.omni_range=2.6 if fresh else 2.3
	bay.shadow_enabled=fresh       # without it a green rim comes through the arch
	if fresh:
		moving.Glass.material_override=glass_skin()
		moving.Glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crown=common.end.y+CROWN
		for n in mist: n.visible=false
	else:
		light_up(moving.Coils)
		crown=0.

func setup_effects():
	bay=beam(Vector3.ZERO,2.3)
	bay.distance_fade_enabled=true
	bay.distance_fade_begin=160.
	bay.distance_fade_shadow=60.
	var quad=QuadMesh.new()
	quad.material=ShaderMaterial.new()
	quad.material.shader=preload("res://steam.gdshader")
	if not grain:
		var field=FastNoiseLite.new()
		field.seed=5
		field.frequency=.018
		var img=field.get_seamless_image(256,256)
		img.generate_mipmaps()
		grain=ImageTexture.create_from_image(img)
	quad.material.set_shader_parameter("grain",grain)
	for i in PUFFS*2:
		var n=MeshInstance3D.new()
		n.mesh=quad
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.set_instance_shader_parameter("seed",i*3.7)
		add_child(n)
		mist.append(n)
	place_lamps()

func animate():
	var breath=(.89+.11*sin(clock*TAU/PULSE))*smoothstep(0.,1.,maxf(level,blaze()))
	bay.visible=breath>0.
	bay.light_color=coat(color_index)
	if young():
		bay.light_energy=breath
		tint(moving.Glass,.75*breath)
		shine_parts(["Coils","Flywheel"]+AXES.keys())
		for n in mist: n.visible=false
		if progress==1.:
			moving.Coils.rotation.y=clock*TAU/TURN
			seat(moving.Coils)
			if moving.has("Flywheel"): roll()
		return
	tint(moving.Coils,breath)
	bay.light_energy=3.4*breath
	for i in mist.size():
		var n=mist[i]
		n.visible=level>0.
		if not n.visible: continue
		var side=0 if i<PUFFS else 1
		var q=fposmod(clock/LIFE+float(i%PUFFS)/PUFFS+side*.43,1.)
		# slow rise, light drift to one side, growth, long fade
		n.position=MOUTHS[side]+Vector3(.75*q*q+.10*sin(i*2.1+q*3.),-.25+2.5*q,.12*cos(i*1.7+q*2.))
		n.scale=Vector3.ONE*(1.05+1.35*sqrt(clampf(q,0.,1.)))
		n.set_instance_shader_parameter("fade",smoothstep(0.,.22,q)*(1.-smoothstep(.30,1.,q))*level)
		n.set_instance_shader_parameter("age",q)

# The house of T3: the ring goes round the core on four rollers. It has a clock of its own, for it coasts.
func roll():
	pace=move_toward(pace,float(active),tick/COAST)
	swing=fposmod(swing+tick*tempo*pace*TAU/WHEEL,TAU)
	moving.Flywheel.rotation.y=swing
	seat(moving.Flywheel)
	for k in AXES:
		moving[k].basis=Basis(AXES[k].normalized(),-GEAR*swing)
		seat(moving[k])

func validate_motion():
	if young():
		assert(mist.all(func(n): return not n.visible))
		return
	for i in mist.size():
		assert(mist[i].visible==(level>0.))
		if level>0.: assert(mist[i].position.y>MOUTHS[0 if i<PUFFS else 1].y-.3)
