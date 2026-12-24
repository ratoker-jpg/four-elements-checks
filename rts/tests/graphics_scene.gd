extends "res://rts/tests/kit.gd"
# Every graphics setting through the real menu code: its picture and its price. auto/run.ps1 graphics [map] -> results/46/set_*.png
const Shell=preload("res://rts/ui/shell.gd")
const CASES=[["high",{}],["quality_medium",{"quality":1}],["quality_low",{"quality":0}],["shadows_medium",{"shadows":1}],["shadows_low",{"shadows":0}],
	["render_75",{"render":.75}],["render_50",{"render":.5}],["lowest",{"quality":0,"shadows":0,"render":.5}],["limit_120",{"fps":120}],["limit_60",{"fps":60}],["high_again",{}]]
func _initialize(): go.call_deferred()
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var folder=ProjectSettings.globalize_path("res://results/46/")
	DirAccess.make_dir_recursive_absolute(folder)
	world=World.new()
	root.add_child(world)
	var shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	var o=shell.options
	o.vsync=false
	for i in 90: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"hangar_high.png")
	o.quality=0
	shell.apply()
	for i in 60: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"hangar_low.png")
	o.quality=2
	shell.lobby.hours="day"
	await shell.begin()
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	rich()
	for type in ["powerplant","separator","factory"]: put(0,type,cell(type))
	var front:Vector2=hq().get_meta("front")
	for i in 12: sim.spawn_tank(0,[["viking","twins"],["hunter","smoky"],["wasp","railgun"],["mammoth","thunder"]][i%4]+[1,1],hq().at+front*(20.+6.*(i/4))+front.orthogonal()*((i%4)*5.-7.),front)
	s.cam.look_at_point(hq().at+front*15.,true)
	for i in 240: await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	print("FPS vsync mode ",DisplayServer.window_get_vsync_mode()," limit ",Engine.max_fps," low power ",OS.low_processor_usage_mode," refresh ",DisplayServer.screen_get_refresh_rate())
	for q in CASES:
		var was={"quality":2,"shadows":2,"render":1.,"fps":0}
		was.merge(q[1],true)
		for k in was: o.set(k,was[k])
		shell.apply()
		for i in 60: await process_frame
		var n=0
		var card=0.
		var from=Time.get_ticks_usec()
		while Time.get_ticks_usec()-from<2.5e6:
			await process_frame
			card+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			n+=1
		print("FPS ",q[0],": ",snappedf(n*1e6/(Time.get_ticks_usec()-from),.1)," card ms ",snappedf(card/n,.01)," video MB ",int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.))
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder+"set_"+q[0]+".png")
	# pan under FSR 2: what moves must not leave a tail
	o.render=.67
	o.fps=0
	shell.apply()
	issue(of("tank"),{"type":"move","point":hq().at+front*60.})
	for i in 90:
		s.cam.goal.x+=.10
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"set_render_67_moving.png")
	print("END graphics")
	shell.open_menu()
	for i in 5: await process_frame
	quit()
