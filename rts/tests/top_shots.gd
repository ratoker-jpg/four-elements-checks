extends "res://rts/tests/kit.gd"
# The upper plate in a real match: auto/run.ps1 ui_top [height] -> results/68/<height>/top_*.png
# The match is real; money and finished houses are given, minutes are run through without a picture.
const Shell=preload("res://rts/ui/shell.gd")
var shell
var folder=""
func shot(name:String):
	shell.hud.refresh()
	for i in 4: await process_frame
	shell.hud.settle()
	for i in 2: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)
func minutes(m:float):
	for i in int(m*1800.):
		sim.step(DT)
		if i%30==0: s.ui.refresh()
func hint(id:String,name:String):
	shell.hud.resources.point(id)
	await shot(name)
	shell.hud.resources.point("")
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	folder=ProjectSettings.globalize_path("res://results/68/%d/"%root.size.y)
	DirAccess.make_dir_recursive_absolute(folder)
	await stage()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.motion=false
	await shell.begin()
	s=shell.session
	s.cam.edge_scroll=false
	s.set_process(false)
	sim=s.sim
	works=sim.works
	await shot("top_start")
	await hint("raw","top_start_raw")
	rich(0,400.)
	purse().tier=2
	for i in 3: put(0,"powerplant",cell("powerplant"))
	put(0,"separator",cell("separator"))
	var f=put(0,"factory",cell("factory"))
	var from:Vector2=hq().at+hq().get_meta("front")*14.
	for i in 5: sim.spawn_worker(0,"harvester",from+Vector2(i*3.,0),Vector2.DOWN)
	for i in 4: sim.spawn_tank(0,[["viking","twins",1,1],["wasp","railgun",0,0]][i%2],from+Vector2(i*5.,14),Vector2.DOWN)
	minutes(2.5)
	purse().minerals=212.
	for i in 2: works.produce.order_tank(f,"hunter","smoky")
	s.ui.refresh()
	print("T raw ",s.ui.state.raw)
	print("T energy ",s.ui.state.energy)
	await shot("top_middle")
	await hint("raw","top_middle_raw")
	await hint("energy","top_middle_energy")
	print("END top")
	quit()
func _initialize(): go.call_deferred()
