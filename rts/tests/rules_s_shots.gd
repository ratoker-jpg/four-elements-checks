extends "res://rts/tests/kit.gd"
# The menus of Profile S as a player sees them: auto/run.ps1 ui_rules_s -> results/434/*.png (a real match, the bot sent away).
const Shell=preload("res://rts/ui/shell.gd")
var shell
var folder=""

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame

func shot(name:String):
	await wait(4)
	shell.hud.settle()
	await wait(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)

func choose(list:Array):
	s.controls.set_mode("")
	s.selection.set_units(list)
	s.ui.refresh()
	if not list.is_empty():
		s.cam.look_at_point(list[0].pos(),true)
		s.cam.size=34.
		s.cam.goal_size=34.

func go():
	folder=ProjectSettings.globalize_path("res://results/434/")
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	root.size=Vector2i(1920,1080)
	if OS.get_environment("GITHUB_ACTIONS")!="": root.scaling_3d_scale=.25      # a software renderer: the plates are what counts
	world=World.new()
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.saving=false      # the player's file is not touched
	shell.options.rules="s"
	shell.kind="duel"
	for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id=="duel": shell.lobby.map=i
	await shell.begin()
	await wait(60)
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	sim.parts=sim.parts.filter(func(p): return not str(p.get_script().resource_path).ends_with("bot/bot.gd"))
	print("SHOT rules ",preload("res://rts/rules.gd").profile)
	rich(0,3000.,300.)
	var builder=of("builder")[0]
	# 1: the build menu with nothing built
	choose([builder])
	s.controls.set_mode("build")
	s.ui.refresh()
	await shot("build_start")
	var home=hq(0)
	put(0,"powerplant",cell("powerplant"))
	put(0,"powerplant",cell("powerplant"))
	put(0,"powerplant",cell("powerplant"))
	var gate=put(0,"factory",cell("factory"))
	var sep=put(0,"separator",cell("separator"))
	await wait(30)
	# 2: with a factory
	choose([builder])
	s.controls.set_mode("build")
	s.ui.refresh()
	await shot("build_factory")
	choose([gate])
	await shot("factory_t1")
	var lab=put(0,"laboratory",cell("laboratory"))
	var radar=put(0,"radar",cell("radar"))
	await wait(30)
	choose([lab])
	await shot("lab_guns")
	s.controls.command("lab:buildings")
	s.ui.refresh()
	await shot("lab_buildings")
	issue([lab],{"type":"study","what":"tier2"})
	await wait(120)
	await shot("lab_t2_going")
	works.tech.cancel(lab) if works.tech.has_method("cancel") else issue([lab],{"type":"cancel"})
	works.tech.learn(0,"tier2")
	await wait(20)
	choose([lab])
	await shot("lab_t2_done")
	if shell.hud.lab.data and not shell.hud.lab.data.nodes.is_empty():
		shell.hud.lab.choose(shell.hud.lab.data.nodes[0].of)
		await shot("lab_raised")
	choose([gate])
	await shot("factory_t2")
	choose([builder])
	s.controls.set_mode("build")
	s.ui.refresh()
	await shot("build_t2")
	choose([home])
	await shot("hq")
	works.produce.order_worker(home,"harvester")
	works.produce.order_worker(home,"builder")
	await wait(60)
	choose([home])
	await shot("hq_queue")
	var post=put(0,"outpost",cell("outpost",0,sim.stage.map.pt([-21.5,-4.5])))
	works.produce.order_worker(post,"harvester")
	await wait(30)
	choose([post])
	await shot("outpost")
	purse().reserve("shot",400)
	await wait(20)
	choose([gate])
	await shot("no_energy")
	purse().release("shot")
	choose([builder])
	s.controls.set_mode("build")
	s.ui.refresh()
	await shot("build_late")
	s.controls.set_mode("")
	choose([sep])
	await shot("separator")
	choose([radar])
	await shot("radar")
	var turret=put(0,"turret",cell("turret"))
	put(0,"turret",cell("turret",0,post.at))
	choose([post])
	await shot("outpost_turret")
	s.controls.set_mode("")
	var shop=put(0,"workshop",cell("workshop"))
	await wait(20)
	choose([shop])
	await shot("workshop")
	choose([lab])
	s.controls.command("lab:guns")
	s.ui.refresh()
	await wait(4)
	shell.hud.lab.choose("smoky")
	await shot("lab_smoky")
	lab.job.level=2
	s.ui.refresh()
	await shot("lab_level2")
	choose([turret])
	await shot("turret")
	for k in 3: sim.spawn_tank(0,["wasp","smoky",0,0],home.at+Vector2(14.+k*6.,14.),Vector2.RIGHT)
	await wait(20)
	var tanks=of("tank")
	choose([tanks[0]])
	await shot("tank")
	choose(tanks)
	await shot("army")
	works.tech.learn(0,"smoky_crit")
	tanks[0].body.hp*=.6
	choose([tanks[0]])
	await shot("tank_perk")
	for t in preload("res://rts/ui/page_loading.gd").tips(): print("TIP ",t)
	print("END shots")
	quit()
