extends "res://rts/tests/match_test.gd"
# A whole match with the real interface, fog and ground, led by the scripted player: auto/run.ps1 tour film
# Pictures at marked moments go to results/tour, the film is sped up while the base grows.
const Shell=preload("res://rts/ui/shell.gd")
var shell
var folder="res://results/50/tour/"
var taken={}
var over=0.

func shot(name:String):
	if taken.has(name): return
	taken[name]=true
	if shell.session and shell.hud: shell.hud.settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(folder+name+".png"))
	print("SHOT ",name," t ",int(sim.clock) if sim else 0)

func pick(list:Array): if list: s.selection.set_units(list)

func go():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	world=World.new()
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	for i in 90: await process_frame
	await shot("0_menu")
	shell.kind="duel"
	shell.begin()
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	var home=hq().at+hq().get_meta("front")*9.
	var slow=0.
	var look=home
	while over<4. and sim.clock<900.:
		await process_frame
		if sim.winner>=0:
			over+=1./60.
			continue
		think-=sim.rate/60.
		if think<=0.:
			think=1.
			play()
		var t=sim.clock
		var f=of("factory")
		var a=army()
		sim.rate=1. if t<8. else 6.
		if t<30.: pick(of("builder"))
		elif t<90.: pick(of("harvester").slice(0,1) if t<55. else of("separator"))
		elif attacked<0.: pick(f)
		if attacked>=0. and a:
			var front=a.filter(func(u): return u.pos().distance_to(hq(1).at)<75.)
			sim.rate=4. if front.is_empty() else (1.6 if hq(1).hp_left<700. or taken.size()<9 else 3.)
			pick(a)
			var mid=Vector2.ZERO
			for u in (front if front else a): mid+=u.pos()/(front if front else a).size()
			look=look.lerp(mid,.04)
			s.cam.look_at_point(look,true)
			if front.size()>3: await shot("6_fight")
			if hq(1).hp_left<1200.: await shot("7_siege")
		elif t<1.: s.cam.look_at_point(home,true)
		if t>3.: await shot("1_start")
		if t>42.: await shot("2_building")
		if t>85.: await shot("3_base")
		if f and f[0].progress>=1. and f[0].job.queue: await shot("4_factory")
		if attacked>=0. and t>attacked+6.: await shot("5_march")
	await shot("8_result")
	print("END tour winner ",sim.winner," clock ",int(sim.clock))
	quit()
