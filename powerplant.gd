extends "res://structure.gd"
const MOUTHS=[Vector3(-1.89,6.43,-1.82),Vector3(1.89,5.49,-1.82)]
const PUFFS=9            # per tower
const LIFE=5.4           # seconds from the mouth to nothing
const PULSE=3.6          # shared breathing of all coils
static var grain:ImageTexture
var mist=[]
var bay:OmniLight3D

func setup_effects():
	light_up(moving.Coils)
	bay=beam(Vector3(0,1.95,3.35),2.3)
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

func animate():
	var breath=(.89+.11*sin(clock*TAU/PULSE))*smoothstep(0.,1.,maxf(level,blaze()))
	tint(moving.Coils,breath)
	bay.visible=breath>0.
	bay.light_color=coat(color_index)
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

func validate_motion():
	for i in mist.size():
		assert(mist[i].visible==(level>0.))
		if level>0.: assert(mist[i].position.y>MOUTHS[0 if i<PUFFS else 1].y-.3)
