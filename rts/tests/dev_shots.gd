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
	create_timer(290.,true,false,true).timeout.connect(func(): quit(1))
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

# Three frames of the platform on their own: RTS_PART=three. A shot close by, a house seen from low, the builder at work.
func three():
	dev.act("stand")
	var till=Time.get_ticks_msec()+60000
	while not dev.stand.on and Time.get_ticks_msec()<till: await process_frame
	await seconds(3.)
	var st=dev.stand
	var cam=shell.session.cam
	st.choose("tank1")
	await seconds(1.3)
	dev.act("speed:1")
	st.act("shoot")
	var t=st.thing("tank1")
	for i in 10: await process_frame            # the view of the action is set a few frames after it
	cam.goal_size=st.measured[st.shape_of(t)].size*1.25
	await seconds(1.5)
	var gunner=t.u.c
	var had:int=gunner.shots
	till=Time.get_ticks_msec()+40000
	while gunner.shots==had and Time.get_ticks_msec()<till: await process_frame
	for i in 3: await process_frame
	(await grab()).save_png(out.path_join("p_shoot.png"))
	print("SHOT p_shoot, shells fired ",gunner.shots)
	dev.act("speed:3")
	st.act("stand")
	st.choose("factory")
	cam.turn=-90.
	cam.tilt=st.TILT_UP
	await seconds(1.5)
	await shot("r_factory_low")
	cam.turn=0.
	cam.tilt=0.
	st.choose("builder")
	await seconds(.5)
	st.act("work")
	dev.act("speed:4")
	var b=st.thing("builder")
	till=Time.get_ticks_msec()+60000
	while (b.extra.is_empty() or b.extra[0].progress<.35) and Time.get_ticks_msec()<till: await process_frame
	dev.act("speed:3")
	await seconds(.8)
	await shot("p_builder")
	print("SHOT builder at work: the house at %.2f, %s"%[b.extra[0].progress,b.u.job.state])

# The viewing platform alone: RTS_PART=stand.
func files()->String:
	var out_=[]
	for t in dev.stand.things:
		if t.class=="tank": out_.append("%s: %s + %s"%[t.key,t.u.body.hull_file,t.u.body.turret_file])
		elif t.class=="worker": out_.append("%s: %s"%[t.key,t.u.body.rig.get_script().resource_path.get_file()])
	return ", ".join(out_)
func close(key:String,name:String):
	dev.stand.choose(key)
	await seconds(1.3)
	await shot(name)
func lawn_left(r:Rect2)->int:
	var n=0
	for q in shell.session.sim.woods.view.lawns():
		for i in q.multimesh.instance_count:
			var tr=q.multimesh.get_instance_transform(i)
			var p:Vector3=q.global_transform*tr.origin
			if r.has_point(Vector2(p.x,p.z)) and tr.basis.x.length_squared()>1e-6: n+=1
	return n

# The viewing platform alone: RTS_PART=stand.
func platform():
	dev.act("stand")
	var till=Time.get_ticks_msec()+60000
	while not dev.stand.on and Time.get_ticks_msec()<till: await process_frame
	await seconds(3.)
	var st=dev.stand
	var cam=shell.session.cam
	var sim=shell.session.sim
	await shot("p_all")
	print("FPS platform: ",snappedf(await fps(3.),.1))
	print("SHOT models: ",files())
	for q in ["tank1","tank2","tank3","tank4","builder","harvester","drone","factory","hq","separator","powerplant"]:
		await close(q,"c_"+q)
	st.choose("tank3")
	st.button(PackedStringArray(["stand_mod","1"]))
	await seconds(1.3)
	print("SHOT tank3 M1: ",st.old(st.thing("tank3")))
	await shot("c_tank3_m1")
	st.button(PackedStringArray(["stand_mod","0"]))
	await close("tank1","c_tank1_near")
	cam.goal_size=st.nearest()
	await seconds(1.)
	await shot("c_tank1_near")
	st.choose("tank1")
	cam.turn=150.
	await seconds(1.2)
	await shot("r_tank_back")
	cam.turn=0.
	st.choose("factory")
	cam.turn=-90.
	cam.tilt=st.TILT_UP
	await seconds(1.2)
	await shot("r_factory_low")
	cam.turn=0.
	cam.tilt=-45.
	await seconds(1.2)
	await shot("r_factory_top")
	cam.tilt=0.
	# turning on itself: the step of a frame and how far the thing moves on the screen
	st.choose("tank1")
	await seconds(1.2)
	st.button(PackedStringArray(["stand_spin"]))
	var last:float=cam.turn
	var step=0.
	var off=0.
	var t1=st.thing("tank1")
	var home:Vector2=cam.project(t1.u.body.global_transform*st.measured[st.shape_of(t1)].at)
	var from=Time.get_ticks_msec()
	while Time.get_ticks_msec()<from+2000:
		await process_frame
		step=maxf(step,absf(wrapf(cam.turn-last,-180.,180.)))
		last=cam.turn
		off=maxf(off,cam.project(t1.u.body.global_transform*st.measured[st.shape_of(t1)].at).distance_to(home))
	st.button(PackedStringArray(["stand_spin"]))
	print("SHOT spin: the largest step %.2f deg, the thing moved %.1f px"%[step,off])
	cam.turn=0.
	# slowly, and the frame is taken as the shell leaves: a shot lasts a moment
	st.choose("tank1")
	await seconds(.3)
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
	await seconds(.3)
	st.act("drive")
	await seconds(1.6)
	await shot("p_drive")
	st.act("stand")
	st.choose("drone")
	await seconds(.3)
	st.act("work")
	await seconds(4.)
	await shot("p_drone")
	st.act("stand")
	st.choose("builder")
	await seconds(.3)
	st.act("work")
	dev.act("speed:5")
	await seconds(9.)
	dev.act("speed:3")
	await shot("p_builder")
	st.act("stand")
	# a house half built: no grass under it
	st.choose("factory")
	await seconds(.3)
	st.act("build")
	var fac=st.thing("factory")
	var r:Rect2=sim.works.build.rect_at(fac.spot,fac.u.half)
	print("SHOT lawn under the factory: ",lawn_left(r))
	dev.act("speed:5")
	await seconds(3.5)
	dev.act("speed:3")
	await seconds(.5)
	await shot("p_build_factory")
	st.act("stand")
	var spot=sim.field.settle(st.CENTRE+st.across*11.+st.down*7.,2.)
	var turret=st.house("turret",spot,st.side,false)
	turret.progress=.35
	turret.body.set_build_progress(.35)
	print("SHOT lawn under the turret: ",lawn_left(sim.works.build.rect_at(spot,turret.half)),", around it: ",lawn_left(sim.works.build.rect_at(spot,turret.half).grow(4.)))
	st.follow=false
	cam.look_at_point(spot)
	cam.lift=1.
	cam.goal_size=9.
	await seconds(1.3)
	await shot("p_build_turret")
	await mow_cost()

# What putting away the grass under a new factory costs a frame, on the map of the duel: the first and the second time.
func mow_cost():
	dev.stand.leave()
	await seconds(1.)
	await shell.begin()
	await seconds(3.)
	var sim=shell.session.sim
	var base=sim.bases[sim.player]
	var front:Vector2=base.get_meta("front")
	var cost=[]
	for k in [Vector2(16,0),Vector2(16,14)]:
		var r:Rect2=sim.works.build.rect_at(base.at+front*k.x+front.orthogonal()*k.y,float(sim.works.cfg.size.factory[0])).grow(.5)
		var had=lawn_left(r)
		var from=Time.get_ticks_usec()
		sim.woods.view.mow(r)
		cost.append([snappedf((Time.get_ticks_usec()-from)/1000.,.01),had,lawn_left(r)])
	print("SHOT mow on ",world.map_name,": ",cost," [ms, tufts before, after]")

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
	if OS.get_environment("RTS_PART")=="three":
		await three()
		print("END shots")
		quit()
		return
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
