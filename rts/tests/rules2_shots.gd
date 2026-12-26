extends SceneTree
# Pictures of the new rules: auto/run.ps1 rules2_shots -> results/57/*.png
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
var shell
var folder=""

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func shot(name:String):
	await wait(3)
	if shell.hud: shell.hud.settle()
	shell.screens.settle()
	await wait(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	root.size=Vector2i(1920,1080)
	folder=ProjectSettings.globalize_path("res://results/57/")
	DirAccess.make_dir_recursive_absolute(folder)
	var world=World.new()
	world.map_name="duel"
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	var l=shell.lobby
	l.preset("ffa")
	shell.chosen()
	shell.screens.open("setup","menu")
	await wait(30)
	await shot("lobby_factions")
	l.preset("1x1")
	shell.chosen()
	shell.kind="duel"
	for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id=="duel": shell.lobby.map=i
	shell.begin()
	var hud=shell.hud
	var s=shell.session
	var sim=s.sim
	s.cam.edge_scroll=false
	for p in sim.purses:
		p.earn(3000.)
		p.elements+=100.
	await wait(60)
	var hq=sim.bases[0]
	var front:Vector2=hq.get_meta("front")
	# a hurt power plant beside the headquarters and the drones at it
	var build=sim.works.build
	var spot=Vector2i(-999,-999)
	var best=INF
	for x in range(-8,9):
		for y in range(-8,9):
			var c=build.cell_of(hq.at)+Vector2i(x,y)
			var d=build.centre(c).distance_to(hq.at)
			if d<best and build.can_build(0,"powerplant",c,-1.,false)=="":
				best=d
				spot=c
	var plant=sim.works.raise_building(0,"powerplant",build.centre(spot),0.,35.)
	plant.progress=1.
	plant.hp_left=plant.full
	plant.body.set_build_progress(1.)
	sim.works.finished_building(plant)
	await wait(120)
	sim.hurt(plant,plant.full*.55)
	s.cam.look_at_point(plant.at.lerp(hq.at,.4),true)
	await wait(60*9)
	await shot("drone_mends")
	# taking a building down: the button under the mouse, half way through the hold
	s.selection.set_units([plant])
	s.cam.look_at_point(plant.at,true)
	hud.dirty=true
	await wait(20)
	hud.refresh()
	await wait(10)
	hud.actions.point("cmd:demolish")
	s.controls.command("demolish_start")
	await wait(33)
	await shot("demolish_hold")
	s.controls.command("demolish_stop")
	hud.actions.point("")
	# hull or gun: what each gives, in numbers
	var tank=sim.units_of(0).filter(func(u): return u.combat())[0]
	tank.xp=300.
	await wait(30)
	s.selection.set_units([tank])
	s.cam.look_at_point(tank.pos(),true)
	await wait(20)
	for part in ["hull","gun"]:
		hud.refresh()
		await wait(10)
		hud.actions.point("cmd:upgrade_"+part)
		await wait(20)
		await shot("choice_"+part)
		hud.actions.point("")
	print("END shots")
	quit()
