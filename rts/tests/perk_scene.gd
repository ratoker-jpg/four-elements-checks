extends SceneTree
# Perk parts on tanks: auto/run.ps1 perks show     all twelve, close, two turns
#   auto/run.ps1 perks measure   three views of every gun and hull with a grid of 0.2 -> RTS_RUN_DIR/perks
const Perks=preload("res://rts/perk_parts.gd")
var folder=""
var cam=Camera3D.new()

func _initialize(): go.call_deferred()

func room():
	var e=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("56683a")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("a9bccb")
	e.ambient_light_energy=.55
	cam.environment=e
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	var l=DirectionalLight3D.new()
	l.rotation_degrees=Vector3(-50,-30,0)
	l.light_energy=1.3
	l.shadow_enabled=true
	root.add_child(l)

func save(file:String):
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+file+".png")

func go():
	var args=OS.get_cmdline_user_args()
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/perks/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	room()
	if args.is_empty() or not has_method(args[0]):
		print("END perks: measure | show")
		quit(1)
		return
	await call(args[0])
	print("END perks")
	quit()

func measure():
	for q in [["railgun",0],["railgun",3],["smoky",0],["smoky",3],["isida",0],["viking",0],["titan",0],["wasp",0]]:
		var hull=q[0] in ["viking","titan","wasp"]
		var t=Tank.new()
		root.add_child(t)
		t.setup(q[0] if hull else "hunter","smoky" if hull else q[0],"green",q[1],q[1])
		t.set_process(false)
		t.set_physics_process(false)
		var frame:Node3D=t.visual if hull else t.turret
		if not hull:
			for c in t.visual.get_children(): if c!=t.turret: c.hide()
		if hull: t.turret.hide()
		var box:AABB
		var first=true
		for m in frame.find_children("*","MeshInstance3D",true,false):
			if not m.is_visible_in_tree(): continue
			var b:AABB=frame.global_transform.affine_inverse()*m.global_transform*m.get_aabb()
			box=b if first else box.merge(b)
			first=false
		print("SHOT ",q[0]," m",q[1]," scale ",t.cfg.scale," box ",box," muzzle ",t.muzzle_local," socket ",t.turret.position)
		var c:Vector3=frame.global_transform*box.get_center()
		var k:float=t.cfg.scale
		for view in [["top",Vector3(-90,0,0)],["side",Vector3(0,-90,0)],["front",Vector3(0,180,0)],["game",Vector3(-35,-135,0)]]:
			cam.rotation_degrees=view[1]
			cam.position=c+cam.basis.z*20.
			cam.size=4.
			await save("%s_%d_%s"%[q[0],q[1],view[0]])
		t.queue_free()
		await process_frame

func tank_with(id:String,level:int,side:String,at:Vector3,turn:float)->Tank:
	var who=Perks.owner(id)
	var gun=who in Tank.TURRETS
	var t=Tank.new()
	root.add_child(t)
	t.setup("hunter" if gun else who,who if gun else "smoky",side,level,level)
	t.set_process(false)
	t.set_physics_process(false)
	t.position=at
	t.rotation_degrees.y=turn
	Perks.on(t,id)
	return t

func show():
	var ids=Perks.all()
	cam.rotation_degrees=Vector3(-35,45,0)
	cam.size=4.6
	for turn in [[-60.,"a"],[130.,"b"]]:
		for i in ids.size():
			var t=tank_with(ids[i],[0,1,2,3][i%4],["green","cyan","yellow","purple"][(i/2)%4],Vector3.ZERO,turn[0])
			cam.position=Vector3(0,.75,0)+cam.basis.z*20.
			await save("show_%s_%02d"%[turn[1],i])
			t.free()
