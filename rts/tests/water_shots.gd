extends "res://rts/tests/kit.gd"
# Three frames of the water: auto/run.ps1 duel_water -> results/45/*.png (window off the screen).

func _initialize(): go.call_deferred()

func wait(frames:int,keep:=Callable()):
	for i in frames:
		if keep.is_valid(): keep.call()
		await process_frame

func shot(name:String,keep:=Callable()):
	await wait(2,keep)
	await RenderingServer.frame_post_draw
	var folder=ProjectSettings.globalize_path("res://results/45")
	DirAccess.make_dir_recursive_absolute(folder)
	var err=root.get_texture().get_image().save_png(folder+"/"+name+".png")
	print("SHOT ",name," ",err)

func start_scene():
	s=Session.new()
	root.add_child(s)
	s.start(world,"bare")
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works

func look(p:Vector2,size:float):
	s.cam.look_at_point(p,true)
	s.cam.goal_size=size
	s.cam.size=size

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	# 1. a column on its way over the ford
	start_scene()
	var list=[]
	var hulls=["wasp","hornet","hunter","viking","titan","mammoth"]
	for i in 6: list.append(sim.spawn_tank(0,[hulls[i],"smoky",1,1],Vector2(14+(i%2)*6.,-24.-(i/2)*6.),Vector2.DOWN))
	list.append(sim.spawn_worker(0,"harvester",Vector2(11,-30),Vector2.DOWN))
	issue(list,{"type":"move","point":Vector2(16,30)})
	look(Vector2(16,-9),30.)
	await wait(200)
	var mid=Vector2.ZERO
	for u in list: mid+=u.pos()/list.size()
	look(mid,28.)
	await wait(8)
	await shot("1_ford")
	await close()
	# 2 and 3. left: in the water, right of it: the same on dry land
	for pair in [["2_steam",1.],["3_ice",-1.]]:
		start_scene()
		var tanks=[]
		var places=[Vector2(17,-7),Vector2(17,-13),Vector2(17,-24),Vector2(17,-30)]
		for i in 4:
			var u=sim.spawn_tank(0,[["hunter","viking","hunter","viking"][i],"smoky",1,1],places[i],Vector2.DOWN)
			u.body.max_hp=100000.
			u.body.hp=100000.
			tanks.append(u)
		var keep=func():
			for u in tanks: u.body.heat=pair[1]*.9
		issue(tanks,{"type":"hold"})
		look(Vector2(17,-18),24.)
		await wait(100,keep)
		# the ones in the water rock forward so that the ripples are alive
		print("  wet ",tanks.map(func(u): return u.m.wet))
		await shot(pair[0],keep)
		await close()
	print("END water shots")
	quit()
