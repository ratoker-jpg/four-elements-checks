extends SceneTree
# The film behind the menu, shot in the game itself: auto/run.ps1 menu_film. The takes are in takes.gd.
#   board <take|map|all>   three full-size stills of a take -> results/51/board
#   sheet <take> [from to] small stills twice a second from the end of the lead-in: to choose the moment
#   color <take|map|all>   the middle of a take in every light -> <RTS_RUN_DIR>/color
#   live  <take> <frame>   one frame as the game itself would draw it at 1920x1080 -> <RTS_RUN_DIR>/live
#   film  <take|map|all>   every frame -> <RTS_RUN_DIR>/frames/<take>/00001.png
# The fight is led by the game: match.gd, orders, guns and effects. Only the camera and the light are the film's own.
const World=preload("res://rts/world.gd")
const Match=preload("res://rts/match.gd")
const Maps=preload("res://rts/maps.gd")
const FogView=preload("res://rts/fog_view.gd")
const Takes=preload("res://rts/film/takes.gd")
const FPS=60.
const WARM=1.5             # seconds drawn before the take: particles and prints need real frames
var world
var sim
var view=null
var take
var clock=0.               # of the take, negative in the lead-in
var sky=ShaderMaterial.new()
var tasks=[]
var watch=[]               # callables called every step

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var mode=args[0]
	var want=args[1] if args.size()>1 and args[1]!="" else "all"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_8X if mode!="live" else Viewport.MSAA_4X
	root.scaling_3d_scale=1.5 if not mode in ["sheet","live"] else 1.
	root.positional_shadow_atlas_size=8192
	RenderingServer.directional_shadow_atlas_set_size(8192,false)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_ULTRA,false,.5,2,50.,300.)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH,true)
	soften()
	var list=Takes.all().filter(func(q): return want=="all" or q.name in want.split("+") or q.map in want.split("+"))
	for q in list:
		if world==null:
			world=World.new()
			world.map_name=q.map
			root.add_child(world)
			await world.build()
		elif world.map_name!=q.map: await world.change(q.map)
		await shoot(q,mode,args)
	for t in tasks: WorkerThreadPool.wait_for_task_completion(t)
	print("END film")
	quit()

func shoot(q:Dictionary,mode:String,args):
	take=q
	seed(51)                  # effects and debris roll the common dice
	watch.clear()
	sim=Match.new()
	sim.sides=q.sides
	root.add_child(sim)
	sim.start(world,"bare",int(q.get("seed",0)))
	sim.rate=1.
	sim.unit_gone.connect(func(u): print("  gone ",u.kind," side ",u.team," at ",u.pos().round()," t ",snappedf(clock,.01)))
	if q.get("floor",false): lay_floor()
	# from the height of the game thick dust reads well, near the ground it hides the machines
	for soil in world.effects.cfg:
		var c=world.effects.cfg[soil]
		if not c is Dictionary or not c.has("dust"): continue
		if not c.has("full"): c.full=c.dust
		c.dust=c.full*float(q.get("dust",1.))
	var stage=Takes.new(self)
	stage.call(q.name)
	if view: settle_floor()
	light(q)
	var lead=float(q.get("lead",6.))
	var long=float(q.long)
	var from=0.
	if mode=="sheet" and args.size()>3 and args[3]!="":
		from=float(args[2])
		long=float(args[3])
	clock=-lead
	root.disable_3d=true
	var n=0
	while clock<from-WARM:
		step()
		n+=1
		if n%20==0: await process_frame
	root.disable_3d=false
	while clock<from-.0001:
		step()
		aim(q)
		await process_frame
	var folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/frames/"+q.name+"/"
	if mode=="board": folder=ProjectSettings.globalize_path("res://results/51/board/")
	if mode=="color": folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/color/"+q.name+"/"
	if mode=="live": folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/live/"+q.name+"/"
	if mode=="sheet": folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/sheet/"+q.name+"/"
	DirAccess.make_dir_recursive_absolute(folder)
	for f in DirAccess.get_files_at(folder): if not mode in ["board","live"]: DirAccess.remove_absolute(folder+f)
	var frames=roundi((long-from)*FPS)
	var marks=[2,frames/2,frames-1] if mode!="color" else [int(frames*float(q.get("still",.5)))]
	for i in frames:
		step()
		# stills: only the second before each of them is drawn
		if mode in ["board","color"] and not marks.any(func(m): return i<=m and i>m-50):
			root.disable_3d=true
			if i%20==0: await process_frame
			continue
		root.disable_3d=false
		aim(q)
		if mode=="color" and i in marks:
			# the same moment in every light
			for look in LOOKS:
				light(q,look)
				for w in 3: await RenderingServer.frame_post_draw
				save(root.get_texture().get_image(),folder+look+".png",Vector2i(1280,720))
			break
		await RenderingServer.frame_post_draw
		match mode:
			"live": if i+1==int(args[2]): save(root.get_texture().get_image(),folder+"live.png")
			"film": save(root.get_texture().get_image(),folder+"%05d.png"%(i+1))
			"sheet": if i%30==0: save(root.get_texture().get_image(),folder+"%05d.jpg"%(i/30+1),Vector2i(640,360))
			"board": if i in marks: save(root.get_texture().get_image(),folder+"%s_%d.png"%[q.name,marks.find(i)+1])
		await process_frame
	print("SHOT ",q.name," frames ",frames)
	if view:
		view.queue_free()
		view=null
		world.cam.compositor=null
	sim.finish()
	for q2 in world.get_children(): if q2 is Decal: q2.queue_free()
	for i in 3: await process_frame

# Seen from a few metres, two things of the game show their make: smoke is cut by the ground in a straight line and
# the burnt spot under a wreck is pitch black. Changed in the memory of this run only, the game keeps its own.
func soften():
	for q in [["res://vfx/movement.gdshader","if(kind==0) ",.9],["res://blast.gdshader","",.5]]:
		var sh:Shader=load(q[0])
		var code=sh.code.strip_edges()
		code=code.replace("void fragment(){","uniform sampler2D behind:hint_depth_texture,filter_nearest;\nvoid fragment(){")
		sh.code=code.trim_suffix("}")+"\n	{vec4 far=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,texture(behind,SCREEN_UV).r,1.);\n	%sALPHA*=smoothstep(0.,%.2f,VERTEX.z-far.z/far.w);}\n}\n"%[q[1],q[2]]
	var grad=Gradient.new()
	grad.colors=PackedColorArray([Color(.17,.095,.055,.42),Color(.14,.07,.03,0.)])
	grad.add_point(.5,Color(.17,.09,.05,.24))
	var stain=GradientTexture2D.new()
	stain.gradient=grad
	stain.fill=GradientTexture2D.FILL_RADIAL
	stain.fill_from=Vector2(.5,.5)
	stain.fill_to=Vector2(1.,.5)
	World.Destroy.stain=stain

func save(im:Image,file:String,size:=Vector2i.ZERO):
	while tasks.size()>8: WorkerThreadPool.wait_for_task_completion(tasks.pop_front())
	tasks.append(WorkerThreadPool.add_task(func():
		if size!=Vector2i.ZERO: im.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
		if file.ends_with("png"): im.save_png(file)
		else: im.save_jpg(file,.96)))

func step():
	clock+=1./FPS
	for f in watch: f.call(1./FPS)
	sim.frame(1./FPS)

# ---------- the floor of the bases ----------
func lay_floor():
	view=FogView.new()
	root.add_child(view)
	view.setup(world,0,sim.sides.map(func(q): return sim.book.factions.find(q.faction)))
	world.cam.compositor=null
func settle_floor():
	for u in sim.units.values():
		if not u.building() or u.progress<1.: continue
		var a=Vector2i(((u.at-Vector2.ONE*u.half)/4.).round())
		var cells=[]
		for x in int(u.half/2.): for y in int(u.half/2.): cells.append(a+Vector2i(x,y))
		view.territory.add("b%d"%u.id,u.team,cells,view.plate_radius(u.kind),true)

# ---------- picture ----------
# yaw and height of the sun in degrees, colours; every take has its own hour. LOOKS are the ways to grade it:
# LOOK is the one the film is shot in, "old" the first, too bright one, kept for comparison (mode "color").
const LOOK="film"
const LOOKS={
	"old":{"tone":Environment.TONE_MAPPER_ACES,"exposure":1.05,"white":6.,"sun":2.1,"fill":.55,"colour":1.18,"contrast":1.06,"low":1.,"glow":.55,"key":"ffdfb0","shadow":"7f9bd6","sky":["a9cbe6","2f6fc0","fff3e2"]},
	"film":{"tone":Environment.TONE_MAPPER_FILMIC,"exposure":1.08,"white":3.6,"sun":2.15,"fill":.55,"colour":1.,"contrast":1.,"low":.84,"glow":.4,"key":"ffd4a2","shadow":"86a6ea","sky":["b4d5f0","2f6fb8","f6ecdc"]},
}
func light(q:Dictionary,look:=LOOK):
	var g=LOOKS[look]
	var old=look=="old"
	var l=world.sun
	var e:Environment=world.cam.environment
	var s=q.get("sun",[-24.,-38.])
	l.rotation_degrees=Vector3(s[1]*g.low,s[0],0)
	l.light_color=Color(str(q.key if old and q.has("key") else g.key))
	l.light_energy=g.sun*q.get("power",1.)
	l.light_angular_distance=.5
	l.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	l.directional_shadow_blend_splits=true
	l.directional_shadow_max_distance=q.get("shade",150.)
	l.shadow_bias=.04
	l.shadow_normal_bias=1.
	e.ambient_light_color=Color(g.shadow)
	e.ambient_light_energy=g.fill*q.get("fill_power",1.)
	var tones=q.get("sky",g.sky) if not old else g.sky
	var low=Color(str(tones[0]))
	sky.shader=preload("res://rts/film/sky.gdshader")
	sky.set_shader_parameter("low",low)
	sky.set_shader_parameter("high",Color(str(tones[1])))
	sky.set_shader_parameter("cloud",Color(str(tones[2])))
	for n in world.skins: if n.begins_with("far_"): world.skins[n].set_shader_parameter("haze",low)
	e.background_mode=Environment.BG_SKY
	if e.sky==null:
		e.sky=Sky.new()
		e.sky.sky_material=sky
		e.sky.process_mode=Sky.PROCESS_MODE_QUALITY
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	e.fog_enabled=false
	e.tonemap_mode=g.tone
	e.tonemap_exposure=g.exposure*q.get("exposure",1.)
	e.tonemap_white=g.white
	e.ssao_enabled=true
	e.ssao_radius=1.6
	e.ssao_intensity=2.2 if old else 1.5
	e.ssao_power=1.6 if old else 1.4
	e.adjustment_enabled=true
	e.adjustment_contrast=g.contrast
	e.adjustment_saturation=g.colour*q.get("colour",1.)
	e.glow_intensity=g.glow
	var a=CameraAttributesPractical.new()
	a.dof_blur_far_enabled=q.has("focus")
	a.dof_blur_far_distance=q.get("focus",60.)
	a.dof_blur_far_transition=q.get("focus",60.)*1.4
	a.dof_blur_amount=.055
	world.cam.attributes=a
	world.cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	world.cam.near=.3
	world.cam.far=700.

# q.cam: func(k 0..1, t)->[eye, look, fov]; the points are [x, height over the ground, z]
func aim(q:Dictionary):
	var k=clampf(clock/float(q.long),-.5,1.5)
	var c=q.cam.call(k,clock)
	var eye=lift(c[0])
	var to=lift(c[1])
	world.cam.fov=c[2]
	world.cam.look_at_from_position(eye,to)
var ground_seen={}
func lift(p:Vector3)->Vector3:
	# absolute heights; only the floor under the lens is watched
	var g=world.map.height_at(Vector2(p.x,p.z)) if absf(p.x)<-world.map.org.x-1. and absf(p.z)<-world.map.org.y-1. else 0.
	return Vector3(p.x,maxf(p.y,g+.7),p.z)
