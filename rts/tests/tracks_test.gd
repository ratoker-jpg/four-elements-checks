extends "res://rts/tests/kit.gd"
# The tracks and the dust are reckoned on a worker thread (vfx/movement.gd) which reads the ground, and the ground changes:
# ore crumbles, trees fall. The game must not go down from it: auto/run.ps1 check_tracks [seconds], no picture needed.
#   A fall shows as a run without its END line. RTS_HOLD=off takes the guard away: then it does fall, within seconds.
const Movement=preload("res://vfx/movement.gd")
func _initialize(): go.call_deferred()
func go():
	var long=float(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args() and OS.get_cmdline_user_args()[0].is_valid_float() else 15.
	pictures()
	await stage()
	open("bare")
	var map=world.map
	var fx=Movement.new(world)
	var from=Time.get_ticks_usec()
	fx.prime()
	print("  the first questions took ms ",snappedf((Time.get_ticks_usec()-from)/1000.,.1))
	if OS.get_environment("RTS_HOLD")=="off": map.reader=null
	var tanks=[]
	for i in 60:
		var u=sim.spawn_tank(i%2,[["viking","twins"],["hunter","smoky"],["titan","thunder"]][i%3]+[1,1],sim.field.settle(Vector2(-60.+i%12*10.,-30.+i/12*12.),4.),Vector2.DOWN)
		if u: tanks.append(u.body)
	# half of the deposits have lost their grass: the thread goes through the list of them for every track
	for i in map.ores.size(): map.ores[i].bare=.5 if i%2 else 0.
	map.paint_ores()
	var bald=map.bald.size()
	var met=0
	var laps=0
	var gone=0
	var t=Time.get_ticks_msec()
	while Time.get_ticks_msec()-t<long*1000.:
		laps+=1
		for b in tanks:
			b.position.x+=.3*sin(laps*.05)
			b.position.z+=.3*cos(laps*.05)
			b.rotation.y+=.05
			b.visible=true
			fx.tank(b,.05)
		fx.finish(.05)
		# what the rest of a frame may do meanwhile, each at a moment of its own
		OS.delay_usec(laps*37%900)
		if fx.task>=0 and not WorkerThreadPool.is_task_completed(fx.task): met+=1
		for i in 12:
			match (laps+i)%3:
				0: map.paint_ores()
				1: map.occupy(Vector2(-20.+i,-20.),1.2,2,.6)
				2:
					var o=map.ores[laps%map.ores.size()]
					if gone<3 and laps%400==5:
						map.release(o)
						gone+=1
					else: map.paint_ores()
		if laps%200==0: await process_frame
	fx.wait()
	ok("the ground changed %d times while the tracks were being reckoned, and nothing fell"%met,met>100,"%d frames, %d tanks, %d bare spots"%[laps,tanks.size(),bald])
	ok("the map was asked about every kind of ground before the thread began",["grass","road","bridge","stone","ramp"].all(func(k): return fx.met.has(k)) and (fx.met.has("ford") or fx.met.has("water")),str(fx.met.keys()))
	ok("the tracks were really laid",fx.prints.jobs.size()+fx.total>0,"particles %d"%fx.total)
	fx.cut()
	await matches()
	print("END PASS ",passed," BAD ",failed)
	quit()

# Three matches on one map, each with its answers of the world (vfx/touch.gd) as Match.start() makes them: nothing stays.
# Every picture of the effects is one we have leave to use, and every one the profiles name lies in its place.
func pictures():
	var banned:Array=JSON.parse_string(FileAccess.get_file_as_string("res://rts/tests/not_ours.json")).sha256
	var foreign=[]
	var there=[]
	var ways=["res://vfx/textures"]
	while ways:
		var way:String=ways.pop_back()
		for d in DirAccess.get_directories_at(way): ways.append(way+"/"+d)
		for f in DirAccess.get_files_at(way):
			if not f.ends_with(".png"): continue
			there.append((way+"/"+f).trim_prefix("res://vfx/textures/").trim_suffix(".png"))
			if FileAccess.get_sha256(way+"/"+f) in banned: foreign.append(there[-1])
	ok("no picture of TanksTestingTool among the effects",foreign.is_empty() and banned.size()==60 and there.size()>50,"%d pictures, foreign %s"%[there.size(),foreign])
	var named={}
	var find=RegEx.create_from_string("\"([a-z]+/[a-z0-9]+/[a-z0-9_]+)\"")
	for m in find.search_all(FileAccess.get_file_as_string("res://vfx/vfx_profiles.json")): named[m.get_string(1)]=true
	var layouts:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://vfx/vfx_textures.json"))
	var lost=named.keys().filter(func(k): return not k in there or not layouts.has(k))
	ok("every picture the shots name is there, with its frames",lost.is_empty() and named.size()>30,"%d named, lost %s"%[named.size(),lost])

func matches():
	const Touch=preload("res://vfx/touch.gd")
	await close()
	var before=world.get_child_count()
	if world.effects==null: world.effects=Movement.new(world)
	var own=world.get_child_count()
	for n in 3:
		open("bare")
		var touch=Touch.new(world.effects,world)
		world.effects.touch=touch
		world.effects.floor_at=func(_p): return sim!=null
		touch.house_at=func(_p): return hq(0)
		for i in 6:
			touch.hit("thunder",world.place(hq(0).at)+Vector3(6.,2.,0.),Vector3(-1,0,0),"wall")
			touch.hit("thunder",world.place(hq(0).at+Vector2(14,0)),Vector3(-1,0,0),"land")
			world.effects.finish(.03)
		if n==0: ok("there was something to take away",world.get_child_count()>own,str(world.get_child_count()-own))
		await close()
		await process_frame
	ok("three matches leave nothing of their hits on the map",world.get_child_count()==own and world.effects.touch==null and not world.effects.floor_at.is_valid(),"%d nodes more, %d before"%[world.get_child_count()-own,before])
