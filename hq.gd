extends "res://structure.gd"
var porch=OmniLight3D.new()
# The radar on the roof climbs a mast with every level of the side, and slowly while the next one is being studied:
# whoever looks at the base sees it. Set by the match (rts/works.gd): 0 T1, 1 T2, 2 T3, between them the share studied.
const MAST=1.15            # metres a level
var grown:=0.
var risen:=0.              # where it is now, it moves softly
var mast:MeshInstance3D

func setup_effects():
	porch.position=Vector3(4.44,1.52,4.44)
	porch.light_color=Color(.14,.83,1.)
	porch.omni_range=2.86
	porch.light_specular=0.
	add_child(porch)
	mast=MeshInstance3D.new()
	mast.mesh=CylinderMesh.new()
	mast.mesh.top_radius=.09
	mast.mesh.bottom_radius=.15
	mast.mesh.height=1.
	mast.mesh.radial_segments=10
	mast.mesh.rings=1
	var steel=StandardMaterial3D.new()
	steel.albedo_color=Color("8d989c")
	steel.metallic=.6
	steel.roughness=.5
	mast.material_override=steel
	mast.hide()
	add_child(mast)

func animate():
	porch.visible=level>0.
	porch.light_energy=(.94+.09*sin(clock*2.))*level
	var studies:=absf(grown-roundf(grown))>.0001
	# while it climbs the lamps of the dish breathe slowly
	moving.Radar.set_instance_shader_parameter("glow",(.64+(.36*sin(clock*2.1) if studies else 0.))*smoothstep(0.,1.,level))
	if progress==1.: moving.Radar.rotation.y=-clock*.69
	if progress<1. or risen==grown and mast.visible==(risen>0.): return
	risen=grown if absf(grown-risen)>1.5 else move_toward(risen,grown,.02)
	var up:=risen*MAST
	moving.Radar.position.y=foot()+up
	mast.visible=up>0.
	if up>0.:
		mast.position=Vector3(moving.Radar.position.x,foot()+up*.5+BOTTOM,moving.Radar.position.z)
		mast.scale=Vector3(1.,up+.1,1.)

const BOTTOM=0.            # of the dish above its own origin, see foot()
var foot_:=INF
func foot()->float:
	if foot_==INF:
		for a in parts: if a[0]==moving.Radar: foot_=a[1].origin.y
	return foot_

func validate_motion():
	assert(porch.visible==(level>0.))
	if progress<1.: return
	if risen>0.: return
	var n=moving.Radar
	for p in n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var v=n.transform*p
		if v.y<=7.9:
			assert(Vector2(v.x,v.z).length()<.61 and v.y>=7.81)
		else: assert(Vector2(v.x,v.z).length()<1.08)

