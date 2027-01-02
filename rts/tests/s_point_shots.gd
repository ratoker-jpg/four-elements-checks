extends "res://rts/tests/kit.gd"
# The point in the middle under the rules S as a player sees it: auto/run.ps1 ui_s_point -> RTS_SHOTS or results/433/point_*.png
# warning: 45 s before, with the whole interface; green, purple: just taken by each side; night: the map in the dark.
const Shell=preload("res://rts/ui/shell.gd")
var shell
var folder="res://results/433/"
func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func shot(name:String,hud:=true):
	shell.hud.visible=hud
	if hud: shell.hud.settle()
	await wait(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"point_"+name+".png")
	print("SHOT ",name)
func look(p:Vector2,size:float):
	s.cam.look_at_point(p,true)
	s.cam.size=size
	s.cam.goal_size=size
func go():
	folder=(OS.get_environment("RTS_SHOTS").trim_suffix("/")+"/") if OS.has_environment("RTS_SHOTS") else ProjectSettings.globalize_path(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	root.msaa_3d=Viewport.MSAA_4X
	root.size=Vector2i(1920,1080)
	world=World.new()
	world.map_name="bases"
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.saving=false      # the player's file is not touched
	shell.options.rules="s"
	shell.kind="duel"
	for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id=="bases": shell.lobby.map=i
	await shell.begin()
	await wait(40)
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	sim.day.mode="day"
	sim.parts=sim.parts.filter(func(p): return not str(p.get_script().resource_path).ends_with("bot/bot.gd"))
	for i in 3: sim.spawn_tank(0,[["hunter","smoky",0,0],["viking","twins",0,0],["hornet","railgun",0,0]][i],sim.field.settle(Vector2(-16+i*5,-14),2.),Vector2(.5,1))
	await wait(30)
	var things=sim.objects
	sim.clock=194.
	things.pads[0].wait=46.
	look(Vector2(-2,-4),56.)
	await wait(150)
	await shot("warning")
	look(Vector2(-44,-40),118.)
	await wait(60)
	await shot("from_afar")
	# the rest is for the eye of the builder: the whole map is open
	sim.vision.reveal(0,Vector2.ZERO,999.,190.)
	look(Vector2(-10,-8),92.)
	await wait(60)
	for t in 2:
		things.pads[0].wait=0.
		things.pads[0].buff=["fury","assembly"][t]
		await wait(50)
		things.take(0,t)
		await wait(70)
		await shot(["green","purple"][t],false)
	things.pads[0].wait=30.
	things.pads[0].buff="klad"
	sim.day.mode="night"
	await wait(240)
	await shot("night",false)
	look(Vector2(-52,-46),112.)
	await wait(60)
	await shot("night_home",false)
	await preload("res://rts/farewell.gd").leave(self)
