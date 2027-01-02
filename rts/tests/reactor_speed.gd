extends "res://rts/tests/speed.gd"
# What reactors cost a base in a fight (brief 342): auto/run.ps1 reactor_speed there|back [seconds] [picture]
# A base of all the new houses of T3, every one at work, a fight beside it, the usual height of the camera. The same match
# goes through 0, 1, 3 and 6 reactors, idle and lit ("back": the other way round, so a drift of the PC falls on both).
# No bots: they would build and order by themselves and no two runs would carry the same load. Alone, no other Godot.
const SETS=[[0,false],[1,false],[3,false],[6,false],[1,true],[3,true],[6,true]]
const LAPS=3
const STEP=1./60.
const HOUSES=["factory","laboratory","market","shield","powerplant","powerplant","powerplant","powerplant","separator","outpost","workshop","radar","turret","turret"]
var base=[]
var spots=[]           # the cells of the six reactors
var reactors=[]
var hot=false
var camera_at:=Vector2.ZERO
var fight_at:=Vector2.ZERO

func go():
	var args=Array(OS.get_cmdline_user_args()).filter(func(a): return a!="")
	var back:bool=args.size()>0 and args[0]=="back"
	var seconds:float=float(args[1]) if args.size()>1 else 8.
	var picture:bool=args.size()>2 and args[2]=="picture"
	map_name="duel"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var lobby=Lobby.new()
	lobby.preset("1x1")
	for i in lobby.maps.size(): if lobby.maps[i].id==map_name: lobby.map=i
	var sides=lobby.sides()
	world=World.new()
	world.map_name=map_name
	world.crew=sides.map(func(q): return q.faction)
	root.add_child(world)
	await world.build()
	s=Session.new()
	s.day_mode="day"
	root.add_child(s)
	s.start(world,"duel",0,sides.duplicate(true))
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	hud=Hud.new()
	root.add_child(hud)
	hud.start(s,sight.view)
	Contact.light(world.sun,world.cam.environment,Contact.HIGH)
	sim.day.mode=OS.get_environment("RTS_HOUR") if OS.has_environment("RTS_HOUR") else "day"
	sim.daylight=sim.day.daylight()
	s.sky.paint(true)
	houses()
	take_apart()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	crowd(32)
	# everything that will ever be seen is shown once: no shader is built in the middle of a measurement
	set_reactors(6,true)
	await settle(8.)
	print("T base: houses ",base.size(),", of them in the frame ",base.filter(seen_on_screen).size(),", tanks in the frame ",sim.units.values().filter(func(u): return u.kind=="tank" and seen_on_screen(u)).size()," of ",sim.units.values().filter(func(u): return u.kind=="tank").size(),", no energy ",sim.purses[0].deficit(),", camera ",s.cam.size,", window ",root.size,", vsync ",DisplayServer.window_get_vsync_mode())
	# the fight settles down before anything is counted
	set_reactors(0,false)
	await settle(20.)
	var times={}
	var rows={}
	for lap in LAPS:
		var sets=SETS.duplicate()
		if (lap%2==1)!=back: sets.reverse()
		for q in sets:
			var title="%d %s"%[q[0],"lit" if q[1] else "idle"]
			set_reactors(q[0],q[1])
			await settle(2.5)
			if picture and lap==0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(OS.get_environment("RTS_RUN_DIR")+"/base_%d_%s.png"%[q[0],"lit" if q[1] else "idle"])
			if not times.has(title):
				times[title]=[]
				rows[title]={"laps":[],"card":0.,"draw":0.,"calls":0.,"parts":{},"built":0,"driven":0,"burning":0}
			await gather(times[title],rows[title],seconds)
	for q in SETS:
		var title="%d %s"%[q[0],"lit" if q[1] else "idle"]
		tell(title,times[title],rows[title])
	print("END speed")
	await preload("res://rts/farewell.gd").leave(self)

func seen_on_screen(u)->bool: return Rect2(Vector2.ZERO,Vector2(root.size)).has_point(s.cam.project(world.place(u.pos())))

# The ground under a place on the screen: parts of its width and height, 0.5 0.5 is where the camera looks.
func ground_at(x:float,y:float)->Vector2:
	var k:Vector2=s.cam.scale(s.cam.book.size)
	return camera_at+s.cam.right()*(x-.5)*root.size.x*k.x+s.cam.down()*(y-.5)*root.size.y*k.y

# A free cell that is seen on the screen above the strip of the fight, the nearest to a place on it. The zone of the side
# is not asked (put() builds without a builder): the whole base has to be in one frame.
func slot(type:String,x:float,y:float)->Vector2i:
	var half=float(sim.econ.size[type][0])
	var want=ground_at(x,y)
	var taken=works.build.taken()
	var mid:Vector2i=works.build.cell_of(want)
	var best=INF
	var pick=Vector2i(-999,-999)
	for i in range(-14,15):
		for j in range(-14,15):
			var c=mid+Vector2i(i,j)
			var p:Vector2=works.build.centre(c)
			var d=p.distance_to(want)
			if d>=best: continue
			var on:Vector2=s.cam.project(world.place(p))/Vector2(root.size)
			if on.x<.04 or on.x>.96 or on.y<.08 or on.y>.74: continue
			var r:Rect2=works.build.rect_at(p,half)
			if works.build.ground_reason(r)!="": continue
			if taken.any(func(q): return r.intersects(q[0])): continue
			best=d
			pick=c
	return pick

func house(type:String,c:Vector2i):
	var u=put(0,type,c,0.)
	u.full=1e7
	u.hp_left=1e7
	u.seen_hp=1e7
	return u

func houses():
	for team in sim.sides.size():
		sim.purses[team].tier=3
		rich(team,100000.,100000.)
	var home:Vector2=hq(0).at
	var out:Vector2=(-home).normalized()          # toward the middle of the map
	camera_at=home+out*float(OS.get_environment("RTS_OUT") if OS.has_environment("RTS_OUT") else "8")
	s.cam.look_at_point(camera_at,true)
	s.cam.size=s.cam.book.size
	s.cam.goal_size=s.cam.book.size
	s.cam.place()
	fight_at=sim.field.settle(ground_at(.5,.84),4.)
	# the six reactors take their places first, spread over the base; then they come and go on the same cells
	var held=[]
	for at in [[.12,.2],[.5,.12],[.88,.2],[.12,.62],[.5,.66],[.88,.62]]:
		var c=slot("reactor",at[0],at[1])
		if c.x==-999: continue
		spots.append(c)
		held.append(put(0,"reactor",c,0.))
	for type in HOUSES:
		var c=slot(type,.5,.42)
		if c.x==-999: print("T no place for ",type)
		else: base.append(house(type,c))
	for u in held: drop(u)
	print("T places for reactors ",spots.size(),", houses built ",base.size()," of ",HOUSES.size())
	base.append(hq(0))
	# something in every house that works only when told
	for u in base:
		match u.kind:
			"factory":
				var free:bool=works.tech.free
				works.tech.free=true
				var why:String=works.produce.order_tank(u,"hunter","smoky")
				works.tech.free=free
				if why!="": print("T factory: ",why)
				else: u.job.queue[0].time=1e5
			"laboratory":
				for id in works.tech.book:
					if works.tech.can_study(u,id)=="":
						works.tech.order_study(u,id)
						u.job.queue[0].time=1e6
						u.job.queue[0].left=5e5
						break
				if u.job.queue.is_empty(): print("T laboratory: nothing to study")

func middle()->Vector2: return fight_at

func drop(u):
	sim.forget(u)
	works.remove_building(u)
	u.body.queue_free()

func set_reactors(n:int,lit:bool):
	hot=false
	for u in reactors:
		if u.job.get("fire",-1.)>=0.:
			u.job.fire=-1.
			u.body.reset()
	while reactors.size()>n: drop(reactors.pop_back())
	while reactors.size()<n: reactors.append(house("reactor",spots[reactors.size()]))
	hot=lit
	if lit:
		for u in reactors: works.late.drive.ignite(u)
	hold()

# What would run out by itself is held: the reactors stay near the end of their burning, the ore in the separator never ends.
func hold():
	for u in base:
		if u.kind=="separator": u.job.store=200.
	if hot: for u in reactors: u.job.fire=works.late.drive.span(u)*.8

func settle(seconds:float):
	var from=Time.get_ticks_msec()
	while Time.get_ticks_msec()-from<seconds*1000.:
		await process_frame
		turn(STEP)
		hold()

func gather(times:Array,row:Dictionary,seconds:float):
	var built=pipelines()
	var t=0.
	var lap=0.
	var n=0
	last=0
	spent.clear()
	sim.prof.clear()
	while t<seconds*1000.:
		await process_frame
		var now=Time.get_ticks_usec()
		if last:
			var ms:float=(now-last)/1000.
			times.append(ms)
			t+=ms
			n+=1
			row.card+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			row.draw+=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
			row.calls+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			for k in sim.prof: spent[k]=sim.prof[k]
			for k in spent: row.parts[k]=row.parts.get(k,0)+spent[k]
		last=now
		spent.clear()
		sim.prof.clear()
		turn(STEP)
		hold()
	row.laps.append(snappedf(t/maxi(1,n),.01))
	row.built+=pipelines()-built
	row.burning=reactors.filter(func(u): return u.job.get("fire",-1.)>=0.).size()
	row.driven=base.filter(func(u): return u.job.has("boost")).size()

func tell(title:String,times:Array,row:Dictionary):
	var n=times.size()
	var sorted=times.duplicate()
	sorted.sort()
	var tail=sorted.slice(-maxi(1,n/100))
	var sum=0.
	for v in times: sum+=v
	var low=0.
	for v in tail: low+=v/tail.size()
	print("FPS reactors ",title,": mean ms ",snappedf(sum/n,.01)," worst 1% ms ",snappedf(low,.01)," median ",snappedf(sorted[n/2],.01)," over 8.3 ms ",snappedf(100.*times.filter(func(v): return v>TARGET).size()/n,.1),"% card ",snappedf(row.card/n,.01)," drawing ",snappedf(row.draw/n,.01)," draw calls ",int(row.calls/n)," frames ",n," laps ",row.laps," | burning ",row.burning,", driven houses ",row.driven,", shaders built ",row.built)
	var keys=row.parts.keys()
	keys.sort_custom(func(a,b): return row.parts[a]>row.parts[b])
	print("COST reactors ",title,": ",", ".join(keys.slice(0,12).map(func(k): return "%s %.2f"%[k,row.parts[k]/1000./n])))
