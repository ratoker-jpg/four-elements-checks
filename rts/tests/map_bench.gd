extends "res://rts/tests/kit.gd"
# Frame rate over the base and the middle of a map, and how long it loads: auto/run.ps1 map_bench <map>. Run it alone.
# The same crowd everywhere: a headquarters, four houses and ten tanks in each picture.
func _initialize(): go.call_deferred()

func go():
	map_name=OS.get_cmdline_user_args()[0]
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var t=Time.get_ticks_msec()
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
	print("FPS ",map_name," loading s ",snappedf((Time.get_ticks_msec()-t)/1000.,.01))
	t=Time.get_ticks_msec()
	# two sides with the same machines on every map, or the four-seat maps would be measured with twice the crowd;
	# "full" as the second word brings everybody the map has seats for
	var full="full" in OS.get_cmdline_user_args()
	open("duel" if full else "bare")
	if not full:
		for team in 2:
			var out=hq(team).get_meta("front")
			var flat=Vector2(-out.y,out.x)
			sim.spawn_worker(team,"builder",hq(team).at+out*11.+flat*5.,out)
			for i in 2: sim.spawn_worker(team,"harvester",hq(team).at+out*(11.+i*5.5)-flat*4.,out)
			sim.spawn_tank(team,["wasp","smoky",0,0],hq(team).at+out*17.+flat*8.,out)
	print("FPS ",map_name," match ready s ",snappedf((Time.get_ticks_msec()-t)/1000.,.01))
	rich()
	for type in ["powerplant","separator","factory","powerplant"]: put(0,type,cell(type))
	var kits=[["wasp","smoky",0,0],["hornet","railgun",0,0],["hunter","smoky",0,0],["mammoth","smoky",0,0],["wasp","railgun",0,0]]
	var front=hq().get_meta("front")
	var side=Vector2(-front.y,front.x)
	for i in 10:
		sim.spawn_tank(0,kits[i%5],hq().at+front*(18.+i/5*5.)+side*(i%5*5.-10.),front)
		sim.spawn_tank(0,kits[i%5],Vector2.from_angle(i*TAU/10.)*15.,front)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for q in [["base",hq().at+front*7.],["center",Vector2.ZERO]]:
		world.view(world.place(q[1]),46.)
		for i in 90: await turn()
		var gpu=0.
		var cpu=0.
		spent=0.
		var from=Time.get_ticks_usec()
		var n=0
		while Time.get_ticks_usec()-from<5e6:
			await turn()
			n+=1
			gpu+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			cpu+=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		print("FPS ",map_name," ",q[0]," ",snappedf(n*1e6/(Time.get_ticks_usec()-from),.1), " card ms ",snappedf(gpu/n,.01)," drawing ms ",snappedf(cpu/n,.01)," game ms ",snappedf(spent/n,.01)," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," video MB ",int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.))
	quit()
var last=0
var spent=0.
func turn():
	await process_frame
	var now=Time.get_ticks_usec()
	sim.frame(minf(.05,(now-last)/1e6))
	spent+=(Time.get_ticks_usec()-now)/1000.
	last=now
