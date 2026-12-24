extends RefCounted
# Behind the curtain every gun fires, burns and hits once, a tank and a worker blow up, the lamps of the night shine. The card
# builds its programs for all that now; left to the match, each first time would stop the picture, with an empty cache of
# programs for up to a second. world.gd calls this with the machines it has put up; everything is gone when it returns.
const Destroy=preload("res://destroy.gd")
const FRAMES=5
static func show(world,tanks:Array,tell:=Callable()):
	var told=func(part:float): if tell.is_valid(): tell.call(part)
	told.call(0.)
	var fx=preload("res://vfx/vfx.gd").new()
	world.add_child(fx)
	fx.set_process(false)
	var seen={}
	for t in tanks:
		var key=t.turret_type+str(t.turret_mod)
		if seen.has(key): continue
		seen[key]=true
		var to:Vector3=t.position+Vector3(2.,0,-3.)
		if t.turret_type in ["flamethrower","freeze","isida"]:
			for mode in (["damage","heal"] if t.turret_type=="isida" else ["damage"]): fx.stream_update(t,true,8.,to,mode)
		else:
			fx.charge(t)
			fx.shot(t,to)
			var p=fx.profile(t.turret_type,t.turret_mod)
			fx.impact(p,to,Vector3.FORWARD,to.y)
			if p.has("projectile"): fx.play(p.projectile.get("layers",[]),{"anchor":t,"ground":to.y},1.)
	var ill={"burn":tanks[0],"freeze":tanks[1],"heal":tanks[2]}
	for kind in ill:
		ill[kind].heat=1.
		fx.status_update(ill[kind],kind,true)
	fx.death(tanks[3].position,tanks[3].position.y)
	var bulb=MultiMeshInstance3D.new()
	bulb.multimesh=MultiMesh.new()
	bulb.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	bulb.multimesh.use_colors=true
	bulb.multimesh.mesh=QuadMesh.new()
	bulb.multimesh.instance_count=1
	bulb.material_override=ShaderMaterial.new()
	bulb.material_override.shader=preload("res://rts/bulb.gdshader")
	bulb.position=Vector3(0,22,0)
	world.add_child(bulb)
	# the scar of a wall
	var scar=MultiMeshInstance3D.new()
	scar.multimesh=MultiMesh.new()
	scar.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	scar.multimesh.use_custom_data=true
	scar.multimesh.mesh=BoxMesh.new()
	scar.multimesh.instance_count=1
	scar.multimesh.set_instance_custom_data(0,Color(0.,1e6,.5,1.))
	scar.material_override=ShaderMaterial.new()
	scar.material_override.shader=preload("res://vfx/scar.gdshader")
	scar.position=Vector3(3,20,0)
	world.add_child(scar)
	# machines of the economy, and the loss of one of each
	var lost=[tanks[4]]
	for kind in ["harvester","builder"]:
		var w=world.add_worker(kind,2000.)
		w.position=Vector3(-6. if kind=="builder" else 6.,20.,18.)
		lost.append(w)
	var ore=preload("res://deposit.gd").new()
	ore.of_class("small")
	world.add_child(ore)
	ore.position=Vector3(0,20.,-14.)
	ore.set_amount(.5)
	for i in 2:
		await RenderingServer.frame_post_draw
		told.call(.2*(i+1))
	ore.set_amount(0.)
	for u in lost: u.destroy()
	for i in FRAMES:
		fx._process(.05)
		ore._process(.1)
		for d in world.get_tree().get_nodes_in_group("blast27"): d._process(.05)
		await RenderingServer.frame_post_draw
		told.call(.4+.1*(i+1))
	# taken off in order: nothing may still wear a material that is gone
	for t in tanks:
		fx.stream_forget(t)
		fx.status_clear(t)
	for i in 2: await RenderingServer.frame_post_draw
	for d in world.get_tree().get_nodes_in_group("blast27"):
		for m in d.paints: if is_instance_valid(m[0]): m[0].material_override=m[1]
		d.queue_free()
	for u in lost: world.map.wrecks.erase(u.get_instance_id())
	for i in [1,2]: lost[i].queue_free()
	bulb.queue_free()
	scar.queue_free()
	ore.queue_free()
	fx.queue_free()
