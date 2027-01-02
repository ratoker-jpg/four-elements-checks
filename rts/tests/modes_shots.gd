extends SceneTree
# Pictures and the price of a frame with several sides, through the real menu and interface:
#   auto/run.ps1 modes_shots shots              lobby, 2x2 on the pass, four factions, the result pages
#   auto/run.ps1 modes_shots bench <map> <preset>   frames a second after six minutes of bots (run it alone)
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04
var shell
var world
var sim
var folder:String

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func shot(name:String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)

func go():
	var args=Array(OS.get_cmdline_user_args()).filter(func(a): return a!="")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	root.size=Vector2i(1920,1080)
	folder=ProjectSettings.globalize_path("res://results/43/")
	DirAccess.make_dir_recursive_absolute(folder)
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.motion=false
	shell.apply()
	if args[0]=="bench": await bench(args[1],args[2])
	else: await shots()
	print("END modes")
	quit()

func lobby(map:String,preset:String,me:String):
	var l=shell.lobby
	l.set_faction(0,me)
	l.preset(preset)
	for i in l.maps.size(): if l.maps[i].id==map: l.map=i
	shell.chosen()

# A match from the lobby; the player's side is led by a bot too, so that all four live.
func start():
	await shell.begin()
	sim=shell.session.sim
	shell.session.cam.edge_scroll=false
	Bot.join(sim,0,"medium",5)

# Time goes by faster than the screen could show it; shots and wrecks go by with it.
func play(seconds:float):
	var until=sim.clock+seconds
	var n=0
	while sim.clock<until and sim.winner<0:
		sim.step(STEP)
		shell.sight.senses.step(STEP)
		sim.flames(STEP)
		n+=1
		if n%50==0: await process_frame
	await wait(30)

func look(p:Vector2,size:=0.):
	var cam=shell.session.cam
	cam.look_at_point(p,true)
	if size>0.: cam.size=size
	cam.place()

func busiest()->Vector2:
	var tanks=sim.units.values().filter(func(u): return u.kind=="tank")
	var best=Vector2.ZERO
	var most=-1.
	for u in tanks:
		var near=tanks.filter(func(v): return v.pos().distance_to(u.pos())<30.)
		var sides={}
		for v in near: sides[sim.camps[v.team]]=true
		var score=near.size()*(3. if sides.size()>1 else 1.)
		if score>most:
			most=score
			best=u.pos()
	return best

func shots():
	for q in [["lobby_2x2","pass","2x2","yellow"],["lobby_1x2","four","1x2","cyan"],["lobby_ffa","crater","ffa","purple"]]:
		lobby(q[1],q[2],q[3])
		shell.screens.open("setup","menu")
		await wait(30)
		await shot(q[0])
	lobby("pass","2x2","yellow")
	await start()
	await play(330.)
	var me=shell.session.selection.team
	shell.hud.settle()
	# each faction at home; the fog is lifted over a rival's base for the picture
	for team in sim.sides.size():
		var hq=sim.bases[team]
		if sim.hostile(me,team): shell.sight.view.vision.reveal(me,hq.at,30.,60.)
		var front:Vector2=hq.get_meta("front")
		look(hq.at+front*9.,44.)
		await wait(90)
		await shot("base_%s_%s"%[sim.sides[team].faction,"own" if team==me else ("ally" if not sim.hostile(me,team) else "foe")])
	# friends and rivals side by side: the bars and the small map tell them apart
	var at=sim.bases[me].at+sim.bases[me].get_meta("front")*30.
	var kits=[[me,Vector2(-6,0)],[sim.allies(me)[1],Vector2(0,4)],[range(sim.sides.size()).filter(func(n): return sim.hostile(me,n))[0],Vector2(9,-3)]]
	for k in kits:
		var t=sim.spawn_tank(k[0],["hunter","smoky",1,1],at+k[1],Vector2.DOWN)
		if t: t.body.hp=t.body.max_hp*.7
	look(at,30.)
	await wait(20)
	shell.session.selection.set_units(sim.units_of(me).filter(func(u): return u.combat()))
	await wait(20)
	await shot("friend_and_foe")
	shell.session.selection.clear()
	await play(150.)
	for team in sim.sides.size(): shell.sight.view.vision.reveal(me,busiest(),30.,50.)
	look(busiest(),52.)
	await wait(90)
	await shot("battle")
	# my headquarters falls, the ally holds
	sim.hurt(sim.bases[me],1e9)
	await play(8.)
	look(sim.bases[me].at,44.)
	await wait(60)
	await shot("my_hq_down")
	for n in sim.sides.size(): if sim.hostile(me,n): sim.hurt(sim.bases[n],1e9)
	await create_timer(3.).timeout
	await wait(20)
	await shot("result_2x2_win")
	# every side for itself, and the player falls first
	shell.open_menu()
	lobby("crater","ffa","purple")
	await start()
	await play(240.)
	sim.hurt(sim.bases[shell.session.selection.team],1e9)
	await create_timer(3.).timeout
	await wait(20)
	await shot("result_ffa_lose")
	# once more and back to the menu: nothing is left over
	await shell.begin()
	await wait(30)
	print("T restart units ",shell.session.sim.units.size()," clock ",snappedf(shell.session.sim.clock,.1))
	shell.open_menu()
	lobby("duel","1x1","green")
	await shell.begin()
	await wait(60)
	print("T duel again: map ",world.map_name," sides ",shell.session.sim.sides.size())
	await shot("duel_after")
	shell.open_menu()
	await wait(20)
	print("T menu nodes ",Performance.get_monitor(Performance.OBJECT_NODE_COUNT)," orphans ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

func bench(map:String,preset:String):
	lobby(map,preset,"green")
	await start()
	await play(360.)
	var tanks=sim.units.values().filter(func(u): return u.kind=="tank").size()
	for q in [["base",sim.bases[0].at+sim.bases[0].get_meta("front")*9.],["battle",busiest()]]:
		look(q[1],46.)
		for i in 120: await process_frame
		var from=Time.get_ticks_usec()
		var n=0
		while Time.get_ticks_usec()-from<6e6:
			await process_frame
			n+=1
		print("FPS ",map," ",preset," ",q[0]," ",snappedf(n*1e6/(Time.get_ticks_usec()-from),.1)," units ",sim.units.size()," tanks ",tanks)
