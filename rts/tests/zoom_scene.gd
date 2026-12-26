extends "res://rts/tests/kit.gd"
# The wheel turned slowly from the nearest view to the farthest and back over a wood, a row of tanks and a headquarters: nothing may
# blink on the way. auto/run.ps1 zoom <map> <tag> [plain|full|hold|cold] [quality 0..2] -> RTS_RUN_DIR/zoom_<tag>.avi,
# then scripts/coord/film_jumps.py counts the frames where the picture hops.
#   plain  the game as it is        full  every mesh at its finest level        hold  the size stands, only the camera glides
#   cold   the engine picks the levels by the size of a pixel, as it did before brief 181
const Contact=preload("res://rts/contact.gd")
const Eye=preload("res://rts/camera.gd")
const LONG=1300
func _initialize(): go.call_deferred()
func go():
	var args=Array(OS.get_cmdline_user_args())
	while args.size()<4: args.append("")
	map_name=args[0] if args[0] else "deepwood"
	var way=args[2] if args[2] else "plain"
	var quality=int(args[3]) if args[3] else 2
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
	await stage()
	open("duel")
	Contact.light(world.sun,world.cam.environment,quality)
	s.text.get_parent().visible=false
	Eye.fine(quality)
	# bushes and grass get a material of their own together with the fog
	var sight=preload("res://rts/ui/sight.gd").new()
	root.add_child(sight)
	sight.start(world,sim)
	world.cam.compositor=null           # the country without the dark of the fog
	load("res://rts/ui/graphics.gd").blades(world,quality)
	# the place with the most trees round it that has room for a few tanks
	var spot=Vector2.ZERO
	var most=-1
	for x in range(-80,81,4): for z in range(-80,81,4):
		var p=Vector2(x,z)
		if not world.map.inside(p,30.) or sim.field.space(p)<3.: continue
		var n=sim.woods.around(sim.woods.tree_cells,p,17.).size()
		if n>most:
			most=n
			spot=p
	var kits=[["viking","thunder",2,2],["hunter","smoky",1,1],["titan","twins",2,2],["hornet","railgun",1,1],["wasp","smoky",0,0],["mammoth","vulcan",2,2]]
	for i in kits.size(): sim.spawn_tank(0,kits[i],spot+Vector2(.819,-.574)*(i-2.5)*5.,Vector2(.819,-.574))
	put(0,"factory",works.build.cell_of(spot+Vector2(.574,.819)*13.),0.)
	var c=spot-Vector2(.574,.819)*2.
	print("ZOOM ",map_name," ",way," at ",c," trees near ",most)
	for i in 60: await process_frame
	var y=world.map.height_at(c)
	world.set_process(false)
	for f in LONG+30:
		var u=clampf((f-15.)/LONG,0.,1.)
		u=.5-.5*cos(u*TAU)
		var size=lerpf(log(14.),log(62.),u)
		s.cam.size=exp(size) if way!="hold" else 34.
		s.cam.goal_size=s.cam.size
		var p=c if way!="hold" else c+Vector2(u*6.,0.)
		s.cam.focus=Vector3(p.x,y,p.y)
		s.cam.goal=s.cam.focus
		if way=="full": Eye.loss=0.
		s.cam.place()
		if way=="cold":
			root.mesh_lod_threshold=[4.,2.,1.][quality]
			world.set_meta("folded",Vector3(-1,0,0))
			for n in world.get_meta("folding"): n.lod_bias=1.
			for m in world.get_meta("fold_wear"): m.set_shader_parameter("fold",Vector3.ZERO)
		if f==0: print("CUT zoom ",Engine.get_process_frames()+1," ",LONG+28)
		print("S ",s.cam.size)
		await process_frame
	print("END PASS 1 BAD 0")
	await preload("res://rts/farewell.gd").leave(self)
