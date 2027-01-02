extends "res://rts/tests/kit.gd"
# Pictures of the turret, the radar and the outpost on the screen: auto/run.ps1 posts_shots [height] -> results/91/<height>_<name>.png
# A real match with its interface; the bots are sent away and the scene is set by hand.
const Shell=preload("res://rts/ui/shell.gd")
var shell
var folder=""

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame

func shot(name:String):
	await wait(3)
	shell.hud.settle()
	await wait(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s%d_%s.png"%[folder,root.size.y,name])
	print("SHOT ",root.size.y," ",name)

func look(at:Vector2,size:float):
	s.cam.look_at_point(at,true)
	s.cam.size=size
	s.cam.goal_size=size

# The corner map alone, as large as it is on the screen.
func corner(name:String):
	var m=shell.hud.minimap
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2i(m.get_global_rect())).save_png("%s%d_%s.png"%[folder,root.size.y,name])
	print("SHOT ",root.size.y," ",name)

func go():
	folder=ProjectSettings.globalize_path("res://results/91/")
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var args=OS.get_cmdline_user_args()
	var tall=int(args[0]) if args.size()>0 and args[0]!="" else 1080
	root.size=Vector2i(tall*16/9,tall)
	world=World.new()
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.kind="duel"
	for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id=="duel": shell.lobby.map=i
	await shell.begin()
	await wait(60)
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	sim.parts=sim.parts.filter(func(p): return not str(p.get_script().resource_path).ends_with("bot/bot.gd"))
	for u in sim.units_of(1): if u.combat():
		u.body.hp=0.
		u.body.alive=false
	purse().tier=2
	rich(0,1500,100)
	var seen:Callable=sim.explored
	sim.explored=func(_team,_p): return true
	var home=hq(0)
	var front:Vector2=home.get_meta("front")
	var side=Vector2(-front.y,front.x)
	var at=func(far:float,off:float): return home.at+front*far+side*off
	var plant=put(0,"powerplant",cell("powerplant",0,at.call(8.,-16.)))
	var one=put(0,"turret",cell("turret",0,at.call(24.,-9.)))
	var two=put(0,"turret",cell("turret",0,at.call(24.,11.)))
	two.job.level=2
	two.body.set_level(2)
	var radar=put(0,"radar",cell("radar",0,at.call(12.,6.)))
	var far=null
	for d in works.deposits.list:
		var here:float=d.at.distance_to(home.at)
		if here>75. and here<140. and d.at.distance_to(hq(1).at)>60.: far=d
	if far: put(0,"outpost",cell("outpost",0,far.at+far.at.direction_to(home.at)*(far.r+9.)))
	sim.explored=seen
	var builder=of("builder")[0]
	await wait(200)
	# a wave in the fog, inside the ring of the radar
	var foes=[]
	var toward:Vector2=radar.at.direction_to(hq(1).at)
	for i in 6:
		var p:Vector2=sim.field.settle(radar.at+toward*(95.+floori(i/3.)*9.)+Vector2(-toward.y,toward.x)*(i%3-1)*11.,2.5)
		var u=sim.spawn_tank(1,["hunter","smoky",1,1],p,-toward)
		sim.drill.start(u,{"type":"hold"})
		foes.append(u)
	var fresh=func():
		var list:Array=sim.posts.blips_of(0)
		return not list.is_empty() and sim.clock-list[-1].time>.4 and sim.clock-list[-1].time<.9
	# a laboratory, and one half already studied: the tree of the buildings and the plate of rebuilding
	sim.explored=func(_team,_p): return true
	var lab=put(0,"laboratory",cell("laboratory",0,at.call(8.,20.)))
	sim.explored=seen
	works.tech.learn(0,"turret_light")
	issue([lab],{"type":"study","what":"radar_count"})
	for once in 1:
		s.controls.set_mode("")
		s.selection.set_units([radar])
		look(radar.at+toward*6.,62.)
		await wait(30)
		for i in 400:
			if fresh.call(): break
			await process_frame
		await shot("radar")
		await corner("map_fresh")
		await wait(120)
		await corner("map_fading")
		# the dashed circle of how far it hears lies beyond one screen: the camera goes to its edge
		look(radar.at+toward*115.,62.)
		await wait(30)
		await shot("radar_ring")
		s.selection.set_units([two])
		look(two.at,46.)
		await wait(30)
		await shot("turret2")
		s.selection.set_units([one])
		look(one.at,46.)
		await wait(30)
		await shot("turret1")
		s.selection.set_units([lab])
		s.controls.command("lab:buildings")
		look(lab.at,62.)
		await wait(30)
		await shot("lab")
		s.selection.set_units([builder])
		s.controls.set_mode("build")
		look(home.at,46.)
		await wait(30)
		await shot("menu")
		for type in ["turret","radar"]:
			s.controls.command("build_"+type)
			look(at.call(22.,0.),62.)
			await wait(10)
			for i in 40:
				s.controls.mouse=s.cam.project(sim.stage.place(at.call(30.,0.)))
				await process_frame
			await shot("place_"+type)
			s.controls.set_mode("")
		if far:
			s.selection.set_units(of("outpost"))
			look(of("outpost")[0].at,46.)
			await wait(30)
			await shot("outpost")
	print("END shots")
	quit()
