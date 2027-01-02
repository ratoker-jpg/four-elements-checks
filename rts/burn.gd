extends Node3D
# A damaged building smokes below half of its strength and burns below a quarter.
const PUFFS=40
var unit
var sim
var cloud=MultiMesh.new()
var clock=0.
var light=OmniLight3D.new()
static var mesh:QuadMesh

static func quad()->QuadMesh:
	if mesh==null:
		mesh=QuadMesh.new()
		mesh.material=ShaderMaterial.new()
		mesh.material.shader=preload("res://blast.gdshader")
	return mesh

func start(u,match_):
	unit=u
	sim=match_
	position=u.body.position
	cloud.transform_format=MultiMesh.TRANSFORM_3D
	cloud.use_custom_data=true
	cloud.mesh=quad()
	cloud.instance_count=PUFFS
	cloud.visible_instance_count=0
	var batch=MultiMeshInstance3D.new()
	batch.multimesh=cloud
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.extra_cull_margin=16.
	add_child(batch)
	light.light_color=Color("ff8027")
	light.omni_range=9.
	light.light_specular=0.
	light.position.y=u.tall*.7
	light.visible=false
	add_child(light)

func _process(dt):
	if not unit.alive:
		queue_free()
		return
	# Smoke and light are separate scene children; never update them from hidden enemy HP.
	if not sim.seen(sim.player,unit):
		visible=false
		cloud.visible_instance_count=0
		light.visible=false
		return
	if sim.paused: return
	clock+=dt
	var share=unit.hp_left/unit.full
	var shown=unit.progress>=1. and share<.5
	visible=shown
	if not shown: return
	var fire=share<.25
	var n=0
	# a house that names the places of its roof (assets/*.json, "fires") burns there, turned with the house
	var about=unit.body.get("plan")
	var roof:Array=about.get("fires",[]) if about is Dictionary else []
	var heart=Vector3.ZERO
	for q in roof: heart+=unit.body.basis*Vector3(q[0],q[1],q[2])/roof.size()
	for i in (PUFFS if fire else 18):
		var burning=fire and i>=18
		var life=.9 if burning else 2.6
		var age=fposmod(clock/life+i*.618,1.)
		var seat=Vector3(sin(i%5*2.4),0,cos(i%5*2.4))*unit.half*(.35+.08*(i%5))
		var p=seat+Vector3.UP*(unit.tall*.7+age*(1.6 if burning else 4.5))
		if roof:
			var q:Array=roof[i%roof.size()]
			p=unit.body.basis*Vector3(q[0],q[1],q[2])+Vector3(sin(i*2.4),0,cos(i*2.4))*.35+Vector3.UP*age*(1.6 if burning else 4.5)
		var size=(1.6*(1.-age)+.3) if burning else (.9+age*2.2)
		size*=minf(1.,unit.half/4.)      # small houses, small fires
		var c=Color(3.9,1.23,.035).lerp(Color(1.26,.045,.004),sqrt(age)) if burning else Color(.03,.027,.028).lerp(Color(.2,.18,.17),age)
		var alpha=(1.-age*age) if burning else (1.-age)*.85
		cloud.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,size*(1.5 if burning else 1.),1)),p))
		cloud.set_instance_custom_data(n,Color(c.r,c.g,c.b,alpha))
		n+=1
	cloud.visible_instance_count=n
	light.visible=fire
	light.position=heart+Vector3.UP*.8 if roof else Vector3(0,unit.tall*.7,0)
	if fire: light.light_energy=2.+.4*sin(clock*23.)
