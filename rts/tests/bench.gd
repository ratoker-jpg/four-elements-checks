extends SceneTree
# Frame rate of the sandbox while both armies fight and drive: auto/run.ps1 duel_bench. Run it alone.
const World=preload("res://rts/world.gd")
const Session=preload("res://rts/session.gd")
const GATHER=6.
const LONG=30.

func _initialize(): go.call_deferred()

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var world=World.new()
	root.add_child(world)
	await world.build()
	var s=Session.new()
	root.add_child(s)
	s.start(world,"sandbox")
	s.cam.edge_scroll=false
	var sim=s.sim
	var army=[]
	var there=Vector2.ZERO
	var here=Vector2.ZERO
	for u in sim.units_of(1): if u.combat(): there+=u.pos()/12.
	for u in sim.units_of(0):
		if u.combat():
			army.append(u)
			here+=u.pos()/12.
	s.selection.set_units(army)
	# nobody falls during the measure: the load stays the full 12 a side
	for u in sim.units.values():
		if u.combat():
			u.body.max_hp*=50.
			u.body.hp=u.body.max_hp
			u.seen_hp=u.body.hp
	sim.orders.issue(0,army,{"type":"attack_move","point":there},false)
	var t=0.
	var last=0
	var times=[]
	var shot=false
	var skip=0           # the frames around the screenshot are its own cost, not the game's
	while t<GATHER+LONG:
		await process_frame
		var now=Time.get_ticks_usec()
		var dt=(now-last)/1e6 if last else 0.
		last=now
		t+=dt
		# the camera stays where the most is going on
		var mid=Vector2.ZERO
		for u in army: mid+=u.pos()/army.size()
		s.cam.look_at_point(mid.lerp(there,clampf(t/20.,0.,.6)))
		s.cam.goal_size=44.
		if t>GATHER and dt>0. and skip<=0:
			times.append(dt*1000.)
			if dt>.03: print("slow ms ",snappedf(dt*1000.,.1)," at ",snappedf(t,.1))
		skip-=1
		if not shot and t>GATHER+LONG*.6:
			shot=true
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://results/33/bench.png"))
			skip=3
	times.sort()
	var sum=0.
	for v in times: sum+=v
	var n=maxi(1,times.size()/100)
	var slow=0.
	for v in times.slice(-n): slow+=v
	print("FPS mean ",snappedf(1000.*times.size()/sum,.1)," low1 ",snappedf(1000.*n/slow,.1)," worst frame ms ",snappedf(times[-1],.1)," frames ",times.size()," size ",root.get_texture().get_size()," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," units ",sim.units.size())
	quit()
