extends SceneTree
# Proving ground of the fog module on the Duel map.
#   auto/run.ps1 vision shots  - stills into results/34     auto/run.ps1 vision film  - 18 s movie
#   auto/run.ps1 vision bench  - frame rate with and without fog

class Stage extends "res://main.gd":
	func _ready():
		mode="fly"          # main.gd then only animates water and leaves
		setup()
		stage("res://map_duel.json")
		# the old placed buildings and tanks of the map are not part of the match
		for n in works+units: n.queue_free()
		works.clear()
		units.clear()

class Demo extends Node:
	const DT=1./60.
	var main
	var view
	var map
	var movers=[]        # {tank, path, speed, s, side, kind}
	var houses={}        # id -> {node, side, pos, born}
	var time=0.
	var running=false
	var filming=false
	var crowd=[]         # bench: extra eyes without a tank

	func _ready(): process_priority=10

	func at(cell_x:float,cell_z:float)->Vector2: return Vector2(cell_x,cell_z)*4.

	# A free flat 2x2 (3x3) place next to the wanted point; returns centre and cells.
	func place_for(kind:String,want:Vector2)->Array:
		var n=3 if kind=="hq" else 2
		for i in 400:
			var p=want+Vector2.from_angle(i*2.4)*sqrt(i)*1.3
			var corner=Vector2i((p/4.-Vector2.ONE*n*.5).round())
			var centre=(Vector2(corner)+Vector2.ONE*n*.5)*4.
			var ok=true
			var h=map.ground(centre)
			for x in n*4+1:
				for z in n*4+1:
					var q=Vector2(corner)*4.+Vector2(x,z)
					ok=ok and absf(map.ground(q)-h)<.1 and not map.solid[map.nearest(q)] in [1,2,4] and map.sample(map.wet,q)>.5
			for other in houses.values(): ok=ok and centre.distance_to(other.pos)>n*2.+8.
			if ok:
				var cells=[]
				for x in n:
					for z in n: cells.append(corner+Vector2i(x,z))
				return [centre,cells,n*2.]
		push_error("no room for "+kind)
		return [want,[],n*2.]

	func house(id:String,kind:String,side:int,want:Vector2,instant:=true,shown:=1.):
		var spot=place_for(kind,want)
		var node=load("res://%s.tscn"%kind).instantiate()
		main.add_child(node)
		node.position=main.place(spot[0])
		node.set_color(1 if side==0 else 3)
		if node.has_method("set_working"): node.set_working(true)
		node.clock=4.1
		node.advance(1.)
		node.set_build_progress(shown)
		houses[id]={"node":node,"side":side,"pos":spot[0],"kind":kind,"gone":false}
		view.vision.building(id,side,spot[0],spot[2],{"kind":kind})
		view.territory.add(id,side,spot[1],view.plate_radius(kind),instant)

	func demolish(id:String):
		houses[id].gone=true
		view.vision.remove_building(id)
		view.territory.remove(id)

	func unit(hull:String,gun:String,side:int,points:Array,speed:float,wait:=0.):
		var line=PackedVector2Array()
		for i in points.size()-1:
			var a:Vector2=points[i]
			var b:Vector2=points[i+1]
			var n=maxi(1,int(a.distance_to(b)/.5))
			for j in n: line.append(a.lerp(b,float(j)/n))
		line.append(points[-1])
		var tank=main.add_tank([hull,gun],"green" if side==0 else "purple")
		var mover={"tank":tank,"path":line,"speed":speed,"s":-wait*speed,"side":side,"kind":"wasp" if hull=="wasp" else "tank"}
		movers.append(mover)
		pose(mover)
		return mover

	func pose(m):
		var line:PackedVector2Array=m.path
		var k=clampf(m.s/.5,0.,line.size()-1.001)
		var i=int(k)
		var p=line[i].lerp(line[i+1],k-i)
		var dir=(line[mini(i+5,line.size()-1)]-line[maxi(i-4,0)]).normalized()
		main.stand(m.tank,p,dir)
		main.belt(m.tank,maxf(m.s,0.))

	func clear():
		for m in movers: m.tank.queue_free()
		for h in houses.values(): h.node.queue_free()
		for id in houses: view.vision.remove_building(id)
		movers.clear()
		houses.clear()
		view.reset()
		time=0.

	func _process(_dt):
		if not running: return
		time+=DT
		for m in movers:
			m.s=minf(m.s+m.speed*DT,(m.path.size()-1)*.5)
			pose(m)
		if filming: script()
		feed()

	func feed():
		var lists=[PackedVector4Array(),PackedVector4Array()]
		for m in movers: lists[m.side].append(view.eye(m.tank.position,m.kind))
		for h in houses.values():
			if not h.gone: lists[h.side].append(view.eye(h.node.position,"hq" if h.kind=="hq" else "building"))
		for q in crowd:
			q[0]+=q[1]*DT
			if absf(q[0].x)>105. or absf(q[0].y)>105.: q[1]=-q[1]
			lists[q[2]].append(Vector4(q[0].x,q[0].y,q[3],map.ground(q[0])))
		for i in 2: view.vision.set_sources(i,lists[i])
		hide_unseen()

	# What the game has to do with the answers: foes show only when seen, foreign buildings as remembered.
	func hide_unseen():
		var side=view.side
		for m in movers:
			if m.side!=side: m.tank.visible=view.vision.sees(side,Vector2(m.tank.position.x,m.tank.position.z))
		var memory=view.vision.remembered(side)
		for id in houses.keys():
			var h=houses[id]
			if h.side!=side:
				h.node.visible=memory.has(id)
				if h.gone and not memory.has(id):
					h.node.queue_free()
					houses.erase(id)
			elif h.gone:
				h.node.visible=false

	# ---------- the story of the movie ----------
	var done={}
	func once(name:String,when:float)->bool:
		if time<when or done.has(name): return false
		done[name]=true
		return true

	func story():
		done.clear()
		house("hq","hq",0,at(-18.5,-19.5))
		house("factory","factory",0,at(-14,-20.5))
		house("foe","separator",1,at(-9.5,-3.5))
		house("foe2","powerplant",1,at(-7,-8))
		# down the ramp to the low ground, past the foe
		unit("hunter","smoky",0,[at(-13.5,-17),at(-13.5,-8),at(-13.3,-4),at(-11,-5.8),at(-7,-5.4)],8.)
		# along the foot of the plateau and up the same ramp
		unit("wasp","smoky",0,[at(-5,-16.3),at(-8.5,-16.5),at(-8.5,-10.5),at(-13.5,-7),at(-13.5,-17)],11.)
		unit("viking","railgun",0,[at(-18,-14.5),at(-16,-16.5),at(-13,-16.3),at(-5,-16.5),at(3,-16.5)],6.5,1.)
		unit("wasp","smoky",1,[at(-4.5,5),at(-4.5,0),at(-6.6,-5),at(-10,-6),at(-13.5,-5)],4.5,4.)

	func script():
		if once("build",1.): house("plant","powerplant",0,at(-19,-13),false,1.)
		if once("lost",9.): demolish("foe2")
		if once("sold",10.5): demolish("factory")
		# the camera follows the first tank, then draws back over the base
		var lead=movers[0].tank.position
		var far=smoothstep(12.,16.5,time)
		var focus=Vector3(lead.x,2,lead.z).lerp(Vector3(-52,2,-52),far)
		main.view(focus+Vector3(4,0,2)*(1.-far),lerpf(42.,66.,far))

var stage
var demo:Demo
var view
var out="res://results/34/"

func _initialize():
	call_deferred("run")

func run():
	var args=OS.get_cmdline_user_args()
	var mode=args[0] if args else "shots"
	await process_frame
	stage=Stage.new()
	root.add_child(stage)
	view=preload("res://rts/fog_view.gd").new()
	stage.add_child(view)
	var from=Time.get_ticks_msec()
	view.setup(stage,0)
	print("BENCH setup ",Time.get_ticks_msec()-from," ms")
	demo=Demo.new()
	demo.main=stage
	demo.view=view
	demo.map=stage.map
	stage.add_child(demo)
	stage.cam.environment.background_color=Color("9db7c9")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	if mode=="film": await film()
	elif mode=="bench": await bench()
	else: await shots(args[1] if args.size()>1 else "")
	quit()

func frames(n:int):
	for i in n: await process_frame

# Play the scene for some seconds (simulated, not wall time).
func play(seconds:float):
	demo.running=true
	for i in int(seconds*60): await process_frame
	demo.running=false

func shot(name:String,focus:Vector2,size:float):
	stage.view(Vector3(focus.x,2,focus.y),size)
	demo.feed()
	view.vision.refresh()
	demo.hide_unseen()
	await frames(20)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out+name+".png")
	print("shot ",name)

func shots(only:String):
	await frames(10)
	# three layers: a tank that has come down from the base
	demo.story()
	await play(5.5)
	await shot("layers",demo.at(-11,-9),62.)
	await shot("layers_close",Vector2(demo.movers[0].tank.position.x,demo.movers[0].tank.position.z),34.)
	# memory: the tank left, the foe's building was pulled down in the fog
	await play(1.)
	demo.demolish("foe2")
	for m in demo.movers:
		if m.side==0:
			m.path=PackedVector2Array([demo.at(-18,-15),demo.at(-18,-15.2)])
			m.s=0.
			demo.pose(m)
	await play(.5)
	await shot("memory",demo.at(-10,-7),50.)
	# the edge of a plateau, from below and from above
	for part in [["rim_below",demo.at(-17.5,-7.6)],["rim_above",demo.at(-17.5,-10.6)]]:
		demo.clear()
		demo.unit("hunter","smoky",0,[part[1],part[1]+Vector2(.6,0)],.1)
		demo.unit("mammoth","thunder",1,[demo.at(-19,-10.6),demo.at(-19,-10.5)],.01)
		demo.unit("wasp","smoky",1,[demo.at(-15.8,-7.4),demo.at(-15.8,-7.3)],.01)
		await play(.4)
		await shot(part[0],demo.at(-17.5,-9),36.)
	# a base from far away
	demo.clear()
	demo.house("hq","hq",0,demo.at(-18.5,-19.5))
	demo.house("factory","factory",0,demo.at(-13.5,-20.5))
	demo.house("sep","separator",0,demo.at(-22.5,-15.5))
	demo.house("plant","powerplant",0,demo.at(-17,-13))
	demo.unit("viking","railgun",0,[demo.at(-13.5,-14),demo.at(-13.5,-8)],6.)
	await play(2.6)
	await shot("base_far",demo.at(-14,-14),70.)
	await shot("base_close",demo.at(-18,-18),36.)
	await glow()

# Glowing see-through balls, like a shot or an explosion: in the light, in remembered ground, in the unseen.
func glow():
	demo.clear()
	demo.unit("wasp","smoky",0,[demo.at(-13.5,-7),demo.at(-13.5,-6.9)],.01)
	await play(.4)
	demo.movers[0].tank.position=stage.place(demo.at(-13.5,-3))     # move on: the first spot becomes remembered
	demo.movers[0].path=PackedVector2Array([demo.at(-13.5,1),demo.at(-13.5,1.1)])
	demo.movers[0].s=0.
	demo.pose(demo.movers[0])
	await play(.4)
	var mat=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(1.,.55,.15)*4.
	var balls=[]
	for p in [demo.at(-13.5,2),demo.at(-13.5,-9.5),demo.at(-3.5,4)]:
		var ball=MeshInstance3D.new()
		ball.mesh=SphereMesh.new()
		ball.mesh.radius=1.3
		ball.mesh.height=2.6
		ball.material_override=mat
		ball.position=stage.place(p)+Vector3.UP*2.
		stage.add_child(ball)
		balls.append(ball)
	await shot("effects",demo.at(-11,-3),60.)
	print("  balls seen: ",balls.map(func(b): return [view.vision.sees(0,Vector2(b.position.x,b.position.z)),view.vision.explored_at(0,Vector2(b.position.x,b.position.z))]))
	for b in balls: b.queue_free()

func film():
	await frames(5)
	demo.story()
	demo.filming=true
	demo.script()
	demo.feed()
	view.vision.refresh()
	demo.running=true
	for i in 60*18: await process_frame
	demo.running=false

func measure(label:String,on:bool,size:float)->float:
	view.fog.enabled=on
	view.process_mode=Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	stage.ground.set_shader_parameter("floor_on",on)
	stage.view(Vector3(-40,2,-40),size)
	await frames(60)
	var from=Time.get_ticks_usec()
	for i in 400: await process_frame
	var fps=400e6/(Time.get_ticks_usec()-from)
	print("BENCH ",label," zoom ",size,": ",snappedf(fps,.1)," fps")
	return fps

func bench():
	var rng=RandomNumberGenerator.new()
	rng.seed=5
	demo.story()
	for side in 2:
		for i in 56:
			demo.crowd.append([Vector2(rng.randf_range(-100,100),rng.randf_range(-100,100)),Vector2.from_angle(rng.randf()*TAU)*6.,side,[20.,20.,28.,16.,20.][i%5]])
	demo.running=true
	await frames(200)
	for size in [40.,70.]:
		var off=0.
		var on=0.
		for i in 2:
			off+=await measure("without",false,size)
			on+=await measure("with fog",true,size)
		print("BENCH zoom ",size," loss ",snappedf((1.-on/off)*100.,.1)," %  (",snappedf(off/2.,.1)," -> ",snappedf(on/2.,.1),")")
	await cpu()

# The whole of the module's script work in one frame of a 60 fps game: plates growing, both sides counted.
func cpu():
	measure_on()
	view.set_process(false)
	for i in 6: demo.house("grow%d"%i,"powerplant",i%2,Vector2(-70+i*28,-20+(i%3)*30),false)
	var spans=[]
	for i in 900:
		await process_frame
		var from=Time.get_ticks_usec()
		view._process(1./60.)
		spans.append((Time.get_ticks_usec()-from)/1000.)
	var sum=0.
	for x in spans: sum+=x
	spans.sort()
	print("BENCH cpu per frame, 60 eyes x 2: mean ",snappedf(sum/spans.size(),.01)," ms, 99% ",snappedf(spans[int(spans.size()*.99)],.01)," ms, worst ",snappedf(spans[-1],.01)," ms")

func measure_on():
	view.fog.enabled=true
	view.process_mode=Node.PROCESS_MODE_INHERIT
	stage.ground.set_shader_parameter("floor_on",true)
