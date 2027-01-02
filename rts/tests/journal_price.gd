extends SceneTree
# The price of the journal of the player and its size (288). Not part of the circle of checks.
#   auto/run.ps1 journalprice price          two hundred frames with and without in turn, a hundred tanks (with a picture)
#   auto/run.ps1 journalprice sample [min]   a match of two bots with made-up clicks, its journal for play_report.py
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Journal=preload("res://rts/journal.gd")
const Bot=preload("res://rts/bot/bot.gd")
var shell
var j
var folder=""
func _initialize(): go.call_deferred()
func wait(n:=2): for i in n: await process_frame

func go():
	var args=OS.get_cmdline_user_args()
	var mode:String=args[0] if args else "price"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	folder=ProjectSettings.globalize_path("user://journal_price")
	DirAccess.make_dir_recursive_absolute(folder)
	for n in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(n))
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	j=Journal.begin(self,shell,folder)
	await shell.begin()
	await wait(20)
	if mode=="sample": await sample(float(args[1]) if args.size()>1 else 10.)
	else: await price()
	print("END PASS 0 BAD 0")
	quit()

# A hundred tanks face to face. Blocks of frames with the journal and without, in turn: the whole frame, and by itself
# the time the journal takes of it (its step is called from here, so that it can be timed).
func price():
	var s=shell.session
	var sim=s.sim
	var hulls=["wasp","hornet","hunter","viking","titan"]
	var guns=["smoky","thunder","railgun","twins","ricochet"]
	var mid=Vector2.ZERO
	for u in sim.bases: mid+=u.at
	mid/=sim.bases.size()
	var way:Vector2=sim.bases[0].at.direction_to(sim.bases[1].at)
	var right:=way.orthogonal()
	for team in 2:
		var face:=way if team==0 else -way
		var list:=[]
		for i in 50:
			var u=sim.spawn_tank(team,[hulls[i%5],guns[(i/5)%5],0,0],mid-face*(18.+(i/10)*5.)+right*(i%10-4.5)*4.6,face)
			if u: list.append(u)
		sim.orders.issue(team,list,{"type":"attack_move","point":mid+face*30.},false)
	s.cam.look_at_point(mid,true)
	print("T tanks ",sim.units.values().filter(func(u): return u.kind=="tank").size())
	j.process_mode=Node.PROCESS_MODE_DISABLED
	var frames:={true:[],false:[]}
	var own:=[]
	await wait(60)
	var last:=Time.get_ticks_usec()
	for block in 120:      # short blocks in ABBA order: the match drifts, both get the same of it
		var on:=block%2==(block/2)%2
		Journal.live=j if on else null
		for i in 20:
			await process_frame
			if on:
				var a:=Time.get_ticks_usec()
				j._process(0.)
				own.append(Time.get_ticks_usec()-a)
			var now:=Time.get_ticks_usec()
			if i>1: frames[on].append(now-last)
			last=now
	report("fighting",frames)
	# the same with the match standing still: every frame is the same work, so the difference is read more surely
	s.sim.paused=true
	frames={true:[],false:[]}
	await wait(30)
	last=Time.get_ticks_usec()
	for block in 80:
		var on:=block%2==(block/2)%2
		Journal.live=j if on else null
		for i in 20:
			await process_frame
			if on: j._process(0.)
			var now:=Time.get_ticks_usec()
			if i>1: frames[on].append(now-last)
			last=now
	report("standing",frames)
	s.sim.paused=false
	Journal.live=j
	own.sort()
	var all:=0
	for v in own: all+=v
	print("PRICE own time of the journal: mean %.1f us a frame, median %d us, 99%% %d us, worst %d us"%[float(all)/own.size(),own[own.size()/2],own[own.size()*99/100],own[-1]])
	var t=sim.units.values().filter(func(u): return u.kind=="tank")
	var crew=t[-1].c
	var a:=Time.get_ticks_usec()
	for i in 20000: j.hit(t[0].body,crew,false)
	print("PRICE one hit told: %.2f us"%[(Time.get_ticks_usec()-a)/20000.])
	var parts:={"the step of the match follower":j.course.step,"the watch of 273":j.watch,"shots of the Corsairs":j.course.shots.bind(sim.clock),"marks of the developer":j.course.developer}
	for k in parts:
		a=Time.get_ticks_usec()
		for i in 2000: parts[k].call()
		print("PRICE %s: %.1f us"%[k,(Time.get_ticks_usec()-a)/2000.])
	a=Time.get_ticks_usec()
	for i in 100: j.course.course()
	print("PRICE one line of the course (all sides): %.0f us, tanks left %d"%[(Time.get_ticks_usec()-a)/100.,t.size()])

func report(title:String,frames:Dictionary):
	for on in frames:
		var f:Array=frames[on]
		f.sort()
		var sum:=0
		for v in f: sum+=v
		print("PRICE %s, journal %s: frames %d, mean %.3f ms, median %.3f ms, 99%% %.3f ms"%[title,"on" if on else "off",f.size(),sum/1000./f.size(),f[f.size()/2]/1000.,f[f.size()*99/100]/1000.])

# Two bots play; the player's side clicks now and then as a hand would.
func sample(minutes:float):
	var s=shell.session
	var sim=s.sim
	Bot.join(sim,sim.player,"medium",7)
	s.process_mode=Node.PROCESS_MODE_DISABLED
	s.cam.edge_scroll=false
	var rng:=RandomNumberGenerator.new()
	rng.seed=288
	var next:=8.
	var began:=Time.get_ticks_msec()
	while sim.clock<minutes*60. and sim.winner<0 and Time.get_ticks_msec()-began<150000:
		for i in 8: sim.step(sim.TICK)
		await process_frame
		if sim.clock<next: continue
		next+=rng.randf_range(8.,20.)
		var at:=Vector2(rng.randf_range(500,1400),rng.randf_range(250,750))
		var mine=sim.units_of(sim.player).filter(func(u): return u.kind=="tank")
		match rng.randi()%4:
			0: click(at,MOUSE_BUTTON_LEFT)
			1:
				for i in 3: click(at,MOUSE_BUTTON_RIGHT)
			2:
				if mine:
					s.selection.set_units([mine[0]])
					s.controls.issue([mine[0]],{"type":"move","point":mine[0].pos()+Vector2(30,30)},false)
			3:
				s.controls.issue([sim.bases[sim.player]],{"type":"move","point":Vector2.ZERO},false)
	print("T game seconds ",int(sim.clock),", winner ",sim.winner)
	if sim.winner>=0: shell.finish(sim.won(sim.player),shell.ending(sim.won(sim.player)))
	await wait(3)
	j.close()
	var text:=Journal.text_of(j.path)
	var match_bytes:=0
	var rows:=0
	for r in text.split("\n",false):
		if "  ход: " in r or "  событие: " in r:
			match_bytes+=r.to_utf8_buffer().size()+1
			rows+=1
	print("T file ",text.to_utf8_buffer().size()," bytes, lines of the match ",rows,", their bytes ",match_bytes,", packed ",text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP).size())
	print("T path ",j.path)

func click(at:Vector2,index:int):
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=at
		e.global_position=at
		e.button_index=index
		e.pressed=down
		root.push_input(e,true)
