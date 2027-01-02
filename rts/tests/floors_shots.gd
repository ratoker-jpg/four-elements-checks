extends "res://rts/tests/kit.gd"
# The map of bases from the height of the game: auto/run.ps1 floors_shots [what,..] -> RTS_SHOTS or results/433/<map>_<what>.png
# what: top, over, home, second, exit, hill, center, ramp, stairs, third, rim, far, mini (the small map of the interface); nothing: all of them
const FogView=preload("res://rts/fog_view.gd")
var folder="res://results/433/"
func _initialize(): go.call_deferred()
func shot(what:String):
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var file=folder+map_name+"_"+what+".png"
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(file) if file.begins_with("res://") else file)
	print("SHOT ",file)
func at(v:Vector2,size:float,up:=0.,pitch:=-35.): world.view(world.place(v)+Vector3(0,up,0),size,pitch)
func go():
	if not OS.has_environment("RTS_MAP"): map_name="bases"
	var args=OS.get_cmdline_user_args()
	if OS.has_environment("RTS_SHOTS"): folder=OS.get_environment("RTS_SHOTS").trim_suffix("/")+"/"
	var want=args[0].split(",") if args.size()>0 and args[0]!="" else PackedStringArray(["top","over","home","second","exit","hill","center","ramp","third","rim","far","mini"])
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder) if folder.begins_with("res://") else folder)
	await stage()
	open("bare")
	sim.objects.on=true
	sim.objects.settle(true)
	s.cam.set_process(false)
	s.text.get_parent().visible=false
	s.marks.visible=false
	var map=world.map
	var b={}
	for q in map.data.bases: b["%d%d"%[q.seat,q.n]]=map.pt(q.at)
	# lived-in: houses at home and a second base
	var view=FogView.new()
	root.add_child(view)
	view.setup(world,0,sim.sides.map(func(q): return sim.book.factions.find(q.faction)))
	world.cam.compositor=null
	for t in sim.sides.size():
		rich(t,9000.,900.)
		purse(t).tier=3
		for type in ["powerplant","separator","separator","factory","laboratory"]:
			var c=cell(type,t)
			if c.x!=-999: put(t,type,c)
		for type in ["outpost","separator","turret"]:
			var c=Vector2i(-999,0)
			var near=INF
			var mid=works.build.cell_of(b["%d2"%t])
			for x in range(-6,7): for y in range(-6,7):
				var q=mid+Vector2i(x,y)
				var half=float(works.build.cfg.size[type][0])
				var r=Rect2(works.build.centre(q)-Vector2.ONE*half,Vector2.ONE*half*2.)
				var d=works.build.centre(q).distance_to(b["%d2"%t])
				if d<near and works.build.ground_reason(r)=="" and not works.build.taken().any(func(o): return o[0].grow(3.).intersects(r) or o[1].intersects(r)):
					near=d
					c=q
			if c.x!=-999: put(t,type,c)
	var k=0
	for u in sim.units.values():
		if not u.building(): continue
		var a=Vector2i(((u.at-Vector2.ONE*u.half)/4.).round())
		var cells=[]
		for x in int(u.half/2.): for y in int(u.half/2.): cells.append(a+Vector2i(x,y))
		view.territory.add("b%d"%k,u.team,cells,view.plate_radius(u.kind),true)
		k+=1
	# a fight on the ramp of the second base: some hold the top, some come up
	var door=map.ramps.filter(func(r): return r.base==0. and absf(r.top.x)>30. and signf(r.top.x)==signf(b["02"].x) and r.top.distance_to(b["02"])<75.)[0]
	var kits=[["hunter","smoky",0,0],["viking","twins",1,1],["titan","smoky",1,1],["hornet","railgun",0,0]]
	for i in 4: sim.spawn_tank(0,kits[i],door.top-door.down*(5.+i%2*6.)+door.side*(i*4.-6.),door.down)
	for i in 4: sim.spawn_tank(1,kits[(i+1)%4],door.top+door.down*(door.long*(.45 if i<2 else 1.)+(0. if i<2 else 6.))+door.side*((i%2)*7.-3.5),-door.down)
	# a column comes down from the home
	var stairs=map.ramps.filter(func(r): return r.base>0. and r.top.distance_to(b["01"])<50.)[0]
	for i in 3: sim.spawn_tank(0,kits[i],stairs.top+stairs.down*(2.+i*7.),stairs.down)
	sim.sight=func(_a,_u): return true
	sim.eyes_open=true
	run(1.6)
	for i in 90:
		await process_frame
		sim.frame(1./60.)
	for what in want:
		world.apron.visible=what!="top"
		if what=="mini":
			var im:Image=preload("res://rts/ui/map_image.gd").of(map).get_image()
			im.save_png(ProjectSettings.globalize_path(folder) +"/"+map_name+"_mini.png" if folder.begins_with("res://") else folder+map_name+"_mini.png")
			continue
		match what:
			"top": world.view(Vector3.ZERO,map.cells.x*4.,-90.,0.)
			"over": world.view(Vector3(0,-4,0),map.cells.x*4.*.90)
			"home": at(b["01"]+Vector2(12,10),62.)
			"second": at(b["02"]+Vector2(18,-2),62.)
			"exit": at(door.top+door.down*8.,46.)
			"hill": at(b["04"]+Vector2(14,26),80.)
			"center": at(Vector2.ZERO,52.)
			"point": at(Vector2(-20,-16),110.)
			"ramp": at(door.top+door.down*6.,24.,1.)
			"stairs": at(stairs.top+stairs.down*8.,34.,1.)
			"third": at(b["03"]+Vector2(8,-4),56.)
			"rim": at(Vector2(-47,-98),40.)
			"far": at(Vector2(-60,-50),110.)
		await shot(what)
	quit()
