extends SceneTree
# Pictures of the window of the developer: auto/run.ps1 dev_shots. RTS_SHOTS: where to put them. Also measured: a world
# that stands does not move a pixel, and the frame rate with the window closed, with the window's node on and off.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
var world
var shell
var dev
var out=""

func _initialize():
	create_timer(280.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()

func seconds(s:float):
	var till=Time.get_ticks_msec()+int(s*1000)
	while Time.get_ticks_msec()<till: await process_frame
func grab()->Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
func shot(name:String):
	await seconds(.6)
	(await grab()).save_png(out.path_join(name+".png"))
	print("SHOT ",name)
func fps(s:float)->float:
	var n=Engine.get_frames_drawn()
	var t=Time.get_ticks_usec()
	await seconds(s)
	return (Engine.get_frames_drawn()-n)/((Time.get_ticks_usec()-t)/1e6)
func moved(a:Image,b:Image)->int:
	var n=0
	for y in range(0,a.get_height(),3):
		for x in range(0,a.get_width(),3):
			var p=a.get_pixel(x,y)
			var q=b.get_pixel(x,y)
			if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>.04: n+=1
	return n

# The viewing platform alone: RTS_PART=stand.
func platform():
	dev.act("stand")
	var till=Time.get_ticks_msec()+60000
	while not dev.stand.on and Time.get_ticks_msec()<till: await process_frame
	await seconds(3.)
	var st=dev.stand
	var cam=shell.session.cam
	await shot("p_all")
	print("FPS platform: ",snappedf(await fps(3.),.1))
	st.choose("tank1")
	await seconds(1.)
	await shot("p_tank")
	# slowly, and the frame is taken as the shell leaves: a shot lasts a moment
	st.act("shoot")
	dev.act("speed:1")
	var gunner=st.thing("tank1").u.c
	till=Time.get_ticks_msec()+20000
	while gunner.shots==0 and Time.get_ticks_msec()<till: await process_frame
	for i in 4: await process_frame
	(await grab()).save_png(out.path_join("p_shoot.png"))
	print("SHOT p_shoot, shells fired ",gunner.shots)
	dev.act("speed:3")
	st.act("die")
	await seconds(1.1)
	await shot("p_die")
	st.choose("tank4")
	st.act("drive")
	await seconds(1.6)
	await shot("p_drive")
	st.act("stand")
	st.choose("factory")
	st.act("work")
	await seconds(1.)
	dev.act("speed:5")
	await seconds(2.2)
	dev.act("speed:3")
	await shot("p_factory")
	st.choose("separator")
	st.act("build")
	dev.act("speed:5")
	await seconds(4.)
	dev.act("speed:3")
	await seconds(.5)
	await shot("p_build")
	st.act("die")
	await seconds(.7)
	await shot("p_ruin")
	st.choose("drone")
	st.act("work")
	await seconds(2.5)
	await shot("p_drone")
	st.choose("harvester")
	st.act("work")
	dev.act("speed:6")
	await seconds(3.)
	dev.act("speed:3")
	await shot("p_harvest")
	st.act("stand")
	st.choose("hq")
	cam.turn=120.
	await seconds(1.5)
	await shot("p_hq_turned")
	cam.turn=0.
	dev.act("light:night")
	st.choose("powerplant")
	await seconds(1.5)
	await shot("p_night")
	dev.act("light:day")
	st.color("purple")
	st.overview()
	await seconds(1.5)
	await shot("p_purple")
	st.color("yellow")
	st.choose("builder")
	st.act("work")
	dev.act("speed:5")
	await seconds(4.)
	dev.act("speed:3")
	await shot("p_builder")

func go():
	out=OS.get_environment("RTS_SHOTS")
	if out=="": out=ProjectSettings.globalize_path("user://dev_shots")
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("RTS_MARKS",out.path_join("метки"))
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	dev=shell.dev
	await seconds(3.)
	await shot("menu")
	if OS.get_environment("RTS_PART")=="stand":
		await platform()
		print("END shots")
		quit()
		return
	await shell.begin()
	await seconds(4.)
	print("FPS closed, node on: ",snappedf(await fps(4.),.1))
	dev.set_process(false)
	dev.set_process_input(false)
	print("FPS closed, node off: ",snappedf(await fps(4.),.1))
	dev.set_process(true)
	dev.set_process_input(true)
	var s=shell.session
	var sim=s.sim
	var army=sim.units_of(sim.player).filter(func(u): return u.combat())
	sim.orders.issue(sim.player,army,{"type":"attack_move","point":army[0].pos()+sim.bases[sim.player].get_meta("front")*30.},false)
	s.selection.set_units(army)
	await seconds(1.5)
	dev.act("window")
	dev.act("tab:time")
	await shot("time")
	for l in ["night","day","cycle"]:
		dev.act("light:"+l)
		await seconds(1.)
		if l!="cycle": await shot("light_"+l)
	dev.act("freeze")
	await seconds(1.)
	var layers=root.find_children("*","CanvasLayer",true,false).filter(func(q): return q.visible)
	for q in layers: q.visible=false
	var a=await grab()
	await seconds(2.)
	var b=await grab()
	print("FROZEN pixels moved: ",moved(a,b))
	a.save_png(out.path_join("frozen_a.png"))
	b.save_png(out.path_join("frozen_b.png"))
	dev.act("freeze")
	await seconds(2.)
	print("RUNNING pixels moved: ",moved(b,await grab()))
	for q in layers: q.visible=true
	dev.act("freeze")
	dev.act("tab:world")
	dev.act("eyes")
	dev.act("money:minerals")
	s.cam.look_at_point(sim.bases[sim.player].at.lerp(sim.bases[1-sim.player].at,.5),true)
	s.cam.goal_size=60.
	await shot("world")
	s.cam.look_at_point(sim.bases[sim.player].at+sim.bases[sim.player].get_meta("front")*18.,true)
	s.cam.goal_size=34.
	dev.act("tab:army")
	dev.act("place")
	await seconds(.8)
	dev.placing.at=root.get_visible_rect().size*Vector2(.42,.6)
	await shot("army")
	dev.act("place_off")
	dev.act("freeze")
	shell.session.controls.command("menu")
	await shot("pause")
	shell.resume()
	dev.levels=["medium","hard"]
	await dev.bot_match()
	for q in [[5,4],[6,8]]:
		dev.act("speed:%d"%q[0])
		await seconds(8.)
		var clock:float=shell.session.sim.clock
		var from=Time.get_ticks_usec()
		var rate:=await fps(4.)
		print("SPEED x%d, bots, measured: %.1f, FPS %.0f"%[q[1],(shell.session.sim.clock-clock)/((Time.get_ticks_usec()-from)/1e6),rate])
	dev.act("speed:3")
	dev.act("lines")
	s=shell.session
	sim=s.sim
	s.cam.look_at_point(sim.bases[0].at.lerp(sim.bases[1].at,.5),true)
	s.cam.goal_size=70.
	print("FPS thoughts and lines: ",snappedf(await fps(4.),.1))
	await shot("bots")
	dev.act("watch:1")
	s.cam.look_at_point(sim.bases[1].at,true)
	await shot("eyes_side")
	dev.act("watch:all")
	dev.act("settings")
	dev.panel.tipped=dev.panel.zone_of("fight")
	dev.panel.queue_redraw()
	await shot("settings")
	dev.panel.tipped=null
	dev.panel.queue_redraw()
	dev.act("settings")
	dev.act("lines")
	dev.act("passport")
	s.cam.goal_size=34.
	var tanks=sim.units_of(0).filter(func(u): return u.combat())
	for q in [["passport_tank",tanks[0] if tanks else sim.bases[0]],["passport_house",sim.bases[1]]]:
		s.cam.look_at_point(q[1].pos(),true)
		await seconds(.3)
		s.controls.seen=s.controls.pick.rect(q[1]).get_center()
		await shot(q[0])
	dev.act("passport")
	dev.act("mark")
	await seconds(.5)
	dev.mark.edit.text="башня у завода висит в воздухе"
	await shot("mark")
	dev.mark.save()
	dev.act("tab:time")
	dev.act("fold")
	await shot("folded")
	print("END shots")
	quit()
