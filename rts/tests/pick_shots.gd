extends SceneTree
# A player opens a map with the mouse: menu, "Играть", the sheet of maps, the kind of land, the picture, "Начать", the first
# seconds of the match. auto/run.ps1 map_pick <map[,map]> [seconds]  -> results/64/pick/<map>_1_maps, _2_setup, _3_start, _4_play.png
# Only made-up events go to the window, the owner's own mouse is never moved.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Maps=preload("res://rts/maps.gd")
var shell
var folder="res://results/64/pick/"
var good=0
var bad=0

func _initialize(): go.call_deferred()
func ok(title:String,yes:bool,more:=""):
	if yes: good+=1
	else: bad+=1
	print("PASS " if yes else "BAD ",title,"" if more=="" else "  ("+more+")")
func wait(n:int): for i in n: await process_frame
func mouse(at:Vector2):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	root.push_input(e,true)
# Presses what the page itself has drawn under this name; false when there is no such thing on the page.
func tap(id:String)->bool:
	var z=shell.screens.zone_of(id)
	if z==null:
		print("  nothing on the page \"",shell.screens.page,"\" is called ",id)
		return false
	var at:Vector2=z.rect.get_center()*shell.screens.k()
	mouse(at)
	await wait(12)
	for down in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=at
		e.global_position=at
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		root.push_input(e,true)
		await wait(3)
	await wait(30)
	return true
func shot(name:String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(folder+name+".png"))
	print("SHOT ",name)

func go():
	var args=OS.get_cmdline_user_args()
	var long=float(args[1]) if args.size()>1 and args[1]!="" else 6.
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	mouse(Vector2(5,5))
	await wait(150)
	for title in args[0].split(","): await one(world,title,long)
	print("END PASS ",good," BAD ",bad)
	await preload("res://rts/farewell.gd").leave(self)

func one(world,title:String,long:float):
	var info=Maps.info(title)
	ok(title+": the menu leads to the setup page",await tap("play") and shell.screens.page=="setup",shell.screens.page)
	if int(info.seats)>2: await tap("preset:ffa")
	ok(title+": the map in the setup opens the sheet of maps",await tap("maps") and shell.screens.page=="maps",shell.screens.page)
	await tap("kind:"+str(info.layers[1]))
	var l=shell.lobby
	var i=range(l.maps.size()).filter(func(k): return l.maps[k].id==title)[0]
	var turns=0
	while shell.screens.zone_of("take:%d"%i)==null and turns<4 and await tap("leaf:1"): turns+=1
	mouse(shell.screens.zone_of("take:%d"%i).rect.get_center()*shell.screens.k() if shell.screens.zone_of("take:%d"%i) else Vector2(5,5))
	await wait(20)
	await shot(title+"_1_maps")
	ok(title+": a click on its picture takes it",await tap("take:%d"%i) and l.maps[l.map].id==title and shell.screens.page=="setup","%s on the page %s"%[l.maps[l.map].id,shell.screens.page])
	await shot(title+"_2_setup")
	var from=Time.get_ticks_msec()
	var pressed=await tap("start")
	while (shell.building or shell.screens.page=="loading" or shell.session==null) and Time.get_ticks_msec()-from<120000: await process_frame
	ok(title+": \"Начать\" brings the match on that map",pressed and shell.session!=null and world.map_name==title,"%.1f s"%((Time.get_ticks_msec()-from)/1000.))
	await wait(40)
	await shot(title+"_3_start")
	var till=Time.get_ticks_msec()+int(long*1000.)
	while Time.get_ticks_msec()<till: await process_frame
	await shot(title+"_4_play")
	var sim=shell.session.sim if shell.session else null
	ok(title+": the match goes on, the harvesters are at work",sim!=null and sim.clock>long*.5 and sim.units_of(0).any(func(u): return u.kind=="harvester" and u.job.dep!=null),"%.1f s of the match"%(sim.clock if sim else 0.))
	shell.open_menu()
	await wait(120)
