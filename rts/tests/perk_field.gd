extends "res://rts/tests/kit.gd"
# Perks in a real match, window off the screen:
#   auto/run.ps1 perks_field shots      bare and both halves of every pair with the camera of the game, day and night -> RTS_RUN_DIR/perks/field_*.png
#   auto/run.ps1 perks_field sheet [who,who]   every pair by itself: bare, first half, second half; green, two more on every other side -> perks/s_<who>_<side>_<size>.png
#   auto/run.ps1 perks_field read [who,who]    brief 344: the same three tanks on open ground, nobody else in the picture: four sides, night, ash and snow -> perks/s_<who>_<side>[_night|_ash|_snow]_<size>.png
#   auto/run.ps1 perks_field ill        all twelve burning, frozen and as wrecks -> RTS_RUN_DIR/perks/ill_*.png
#   auto/run.ps1 perks_field bench      40 tanks bare and dressed by turns in one run: card and processor. Only under D:\Temp\rts\QUIET
const Perks=preload("res://rts/perk_parts.gd")
const Contact=preload("res://rts/contact.gd")
var folder=""

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or not args[0] in ["shots","bench","ill","first","party","fog","sheet","read"]:
		print("END perks_field: shots | bench | ill | first | party | fog | sheet | read")
		quit(1)
		return
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/perks/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var began=Time.get_ticks_msec()
	# as in rts/ui/shell.gd, begin(): the light is chosen before the land is shown, its programs are built behind the curtain
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	world.setup()
	Contact.light(world.sun,world.cam.environment,2)
	await world.build()
	print("COST loading ",Time.get_ticks_msec()-began," ms, pictures ",snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.,.1)," MB, meshes ",snappedf(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)/1048576.,.1)," MB, memory ",snappedf(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.,.1)," MB")
	begin()
	await call(args[0])
	print("END perks_field")
	quit()

func begin():
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	sim=s.sim
	works=sim.works

func frames(n:int): for i in n: await process_frame

func at_hour(name:String,share:float):
	var d=sim.day
	var t=0.
	for p in d.PHASES:
		if p==name: break
		t+=float(d.rules.length[p])
	d.clock=t+float(d.rules.length[name])*share-float(d.rules.start)
	while d.clock<0.: d.clock+=d.round_
	sim.daylight=d.daylight()

# Level open ground for a parade.
func meadow(w:float,l:float)->Vector2:
	var best=INF
	var pick=hq().at
	for x in range(-24,25):
		for y in range(-24,25):
			var p=hq().at+Vector2(x,y)*3.
			var d=p.distance_to(hq().at)
			if d<16. or d>=best: continue
			var open_=true
			for i in 7:
				for k in 5:
					if open_ and sim.field.space(p+Vector2((i/6.-.5)*w,(k/4.-.5)*l))<1.2: open_=false
			if open_:
				best=d
				pick=p
	return pick

# The pairs on show: the first six or, with the word "second", the next six, "third": the last five and Smoky
func wave()->Array:
	var n=["","second","third"].find(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size()>1 else 0
	return Perks.PAIRS.keys().slice(12)+["smoky"] if n==2 else Perks.PAIRS.keys().slice(maxi(n,0)*6,maxi(n,0)*6+6)
func wave_ids()->Array:
	var out=[]
	for k in wave(): out.append_array(Perks.PAIRS[k])
	return out

func kit_for(id:String)->Array:
	var who=Perks.owner(id)
	return [who,"smoky"] if who in Tank.HULLS else ["hunter",who]

func shots():
	print("PASS" if sim.works.tech.perks.dressed.get_connections().size()==1 else "BAD"," the session listens to the laboratory")
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var right=Vector2(1,-1).normalized()        # across the screen
	var near=Vector2(1,1).normalized()          # towards the viewer
	var c=meadow(40.,12.)+right*14.+near*15.
	var pairs=wave()
	for i in 18:
		var who=pairs[int(i/3)]
		var gun=who in Tank.TURRETS
		var t=Tank.new()
		world.add_child(t)
		t.setup("viking" if gun else who,who if gun else "thunder" if who in ["hornet","hunter","mammoth"] else "smoky",["green","cyan","yellow","purple","cyan","green"][int(i/3)],1+int(i/3)%3,1+int(i/3)%3)
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+right*((i%6)-2.5)*3.9+near*(int(i/6)*6.4-6.4))
		var look=(near*.8+right*[-.9,.6][int(i/3)%2]).normalized()
		t.rotation.y=atan2(-look.x,-look.y)
		if i%3 and not Perks.on(t,Perks.PAIRS[who][i%3-1]): print("BAD ",who)
	s.selection.set_units([])
	s.cam.look_at_point(c,true)
	for q in [["day",.5],["night",.5]]:
		at_hour(q[0],q[1])
		for size in [34.]:
			s.cam.size=size
			s.cam.goal_size=size
			await frames(70)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"field_%s_%d.png"%[q[0],int(size)])
			print("SHOT field_%s_%d"%[q[0],int(size)])

# One pair at a time on the same ground: bare, first half, second half; as far as in the game (34) and near (11). Put together by
# tools/skins/plate.py.
const OTHERS={"cyan":["isida","titan"],"yellow":["vulcan","dictator"],"purple":["twins","hunter"]}
func sheet():
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var want=OS.get_cmdline_user_args()[1].split(",",false) if OS.get_cmdline_user_args().size()>1 else PackedStringArray()
	var right=Vector2(1,-1).normalized()
	var c=meadow(24.,14.)
	at_hour("day",.5)
	s.selection.set_units([])
	var list=Perks.PAIRS.keys().map(func(k): return [k,"green"])
	for side in OTHERS: for k in OTHERS[side]: list.append([k,side])
	for n in list.size():
		var who=list[n][0]
		if want.size()>0 and not who in want: continue
		var gun=who in Tank.TURRETS
		var three=[]
		for i in 3:
			var t=Tank.new()
			world.add_child(t)
			var m=2+n%2
			t.setup("viking" if gun else who,who if gun else "smoky",list[n][1],m,m)
			t.set_process(false)
			t.set_physics_process(false)
			t.position=world.place(c+right*(i-1)*5.2)
			var look=(Vector2(1,1).normalized()*.75-right*.65).normalized()
			t.rotation.y=atan2(-look.x,-look.y)
			if i and not Perks.on(t,Perks.PAIRS[who][i-1]): print("BAD ",who)
			three.append(t)
		for size in [34.,11.]:
			s.cam.size=size
			s.cam.goal_size=size
			s.cam.look_at_point(c,true)
			await frames(14)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"s_%s_%s_%d.png"%[who,list[n][1],int(size)])
		for t in three: t.queue_free()
		await frames(2)

# Squares of 1.5 m where something higher than the grass stands: bushes, stones, heaps of the dressing.
func cluttered()->Dictionary:
	var out={}
	var mark=func(xf:Transform3D,box:AABB):
		var b:AABB=xf*box
		if b.size.y<.38 or b.size.x>14. or b.size.z>14.: return
		for x in range(floori(b.position.x/1.5),floori(b.end.x/1.5)+1):
			for y in range(floori(b.position.z/1.5),floori(b.end.z/1.5)+1): out[Vector2i(x,y)]=true
	for n in world.find_children("*","GeometryInstance3D",true,false):
		if n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
			var box:AABB=n.multimesh.mesh.get_aabb()
			for i in n.multimesh.instance_count: mark.call(n.global_transform*n.multimesh.get_instance_transform(i),box)
		elif n is MeshInstance3D and n.mesh: mark.call(n.global_transform,n.mesh.get_aabb())
	for q in world.get_meta("scenes",[]):
		var at=q[1] if q is Array and q.size()>1 else null
		if at is Vector3: at=Vector2(at.x,at.z)
		if not at is Vector2: continue
		var cell:Vector2=(at/1.5).floor()
		for x in range(-3,4):
			for y in range(-3,4): out[Vector2i(cell)+Vector2i(x,y)]=true
	return out

# Bare ground for three tanks in a row across the screen: no road, no wood, no house, level.
func lawn(w:float,l:float)->Vector2:
	const Dressing=preload("res://rts/dressing/dressing.gd")
	var right=Vector2(1,-1).normalized()
	var near=Vector2(1,1).normalized()
	var best=-INF
	var pick=hq().at
	var full=cluttered()
	for x in range(-32,33):
		for y in range(-32,33):
			var p=hq().at+Vector2(x,y)*3.
			var d=p.distance_to(hq().at)
			if d<26. or d>96.: continue
			var room=INF
			var low=INF
			var high=-INF
			for i in 7:
				for k in 5:
					if room<.8: continue
					var q=p+right*(i/6.-.5)*w+near*(k/4.-.5)*l
					room=minf(room,minf(sim.field.space(q),Dressing.off(q,world.map.roads)))
					var h=world.place(q).y
					low=minf(low,h)
					high=maxf(high,h)
			if room<.8 or high-low>.7: continue
			var things=0
			for i in 15:
				for k in 9:
					var q:Vector2=p+right*(i/14.-.5)*w+near*(k/8.-.5)*l
					if full.has(Vector2i((q/1.5).floor())): things+=1
			var worth=minf(room,3.)*8.-d*.1-(high-low)*10.-things*4.
			if worth>best:
				best=worth
				pick=p
	print("SHOT open ground ",pick,", taken squares ",full.size(),", worth ",best)
	return pick

func three_at(c:Vector2,who:String,side:String,m:int)->Array:
	var right=Vector2(1,-1).normalized()
	var gun=who in Tank.TURRETS
	var three=[]
	for i in 3:
		var t=Tank.new()
		world.add_child(t)
		t.setup("viking" if gun else who,who if gun else "smoky",side,m,m)
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+right*(i-1)*5.2)
		var look=(Vector2(1,1).normalized()*.75-right*.65).normalized()
		t.rotation.y=atan2(-look.x,-look.y)
		if i and not Perks.on(t,Perks.PAIRS[who][i-1]): print("BAD ",who)
		three.append(t)
	return three

const READ=["railgun","smoky","shotgun","vulcan","ricochet","freeze","wasp","hornet","hunter","mammoth","titan"]
func read():
	var args=OS.get_cmdline_user_args()
	var want=args[1].split(",",false) if args.size()>1 and args[1]!="" else PackedStringArray(READ)
	for land in [["duel",""],["crater","_ash"],["icering","_snow"]]:
		if land[1]!="":
			s.finish()
			await frames(3)
			await world.change(land[0])
			begin()
		for u in sim.units.values(): if not u.building(): u.body.hide()
		s.selection.set_units([])
		var c=lawn(19.,10.)
		for hour in ["day","night"] if land[1]=="" else ["day"]:
			sim.paused=false
			at_hour(hour,.5)
			s.cam.look_at_point(c,true)
			await frames(6)
			sim.paused=true
			await frames(60)
			var sides=["green","cyan","yellow","purple"] if land[1]=="" and hour=="day" else ["green"]
			for side in sides: for who in want:
				var index=Perks.PAIRS.keys().find(who)
				for m in [2+index%2,3-index%2] if side=="green" and land[1]=="" and hour=="day" and who in ["railgun","smoky"] else [2+index%2]:
					var three=three_at(c,who,side,m)
					for size in [34.,11.]:
						if size<20. and not (side=="green" and hour=="day" and land[1]==""): continue
						s.cam.size=size
						s.cam.goal_size=size
						s.cam.look_at_point(c,true)
						await frames(8)
						await RenderingServer.frame_post_draw
						root.get_texture().get_image().save_png(folder+"s_%s%s_%s%s_%d.png"%[who,"" if m==2+index%2 else "-other",side,"_night" if hour=="night" else land[1],int(size)])
					for t in three: t.queue_free()
					await frames(2)
		print("SHOT ",land[0])

func bench():
	var c=meadow(30.,20.)
	var tanks=[]
	var guns=wave().filter(func(k): return k in Tank.TURRETS)
	var hulls=wave().filter(func(k): return k in Tank.HULLS)
	for i in 40:
		var gun=guns[i%3]
		var hull=hulls[(i/3)%3]
		var t=Tank.new()
		world.add_child(t)
		t.setup(hull,gun,["green","cyan"][i%2],i%4,i%4)
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+Vector2((i%8-3.5)*4.2,(i/8-2)*4.6))
		t.rotation.y=i*.7
		tanks.append(t)
	at_hour("day",.5)
	sim.paused=true
	s.cam.look_at_point(c,true)
	s.cam.size=34.
	s.cam.goal_size=34.
	var view=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view,true)
	await frames(200)
	var got={false:[[],[],[]],true:[[],[],[]]}
	for turn in 12:
		var worn=turn%2==1
		for i in 40:
			if worn:
				Perks.on(tanks[i],Perks.PAIRS[tanks[i].turret_type][i%2])
				Perks.on(tanks[i],Perks.PAIRS[tanks[i].hull_type][(i/2)%2])
			else: Perks.clear(tanks[i])
		await frames(60)
		for i in 260:
			await process_frame
			got[worn][0].append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			got[worn][1].append(RenderingServer.viewport_get_measured_render_time_cpu(view)+RenderingServer.get_frame_setup_time_cpu())
			got[worn][2].append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var mid=func(a:Array)->float:
		a.sort()
		return a[a.size()/2]
	for k in 3:
		var bare=mid.call(got[false][k])
		var full=mid.call(got[true][k])
		print("COST 40 tanks, 80 perks, ",["card ms","processor ms","draws"][k]," bare ",snappedf(bare,.001)," dressed ",snappedf(full,.001)," more ",snappedf(full-bare,.001))

# Burning, frozen and as wrecks, close: RTS_RUN_DIR/perks/ill_*.png
func ill():
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var ids=Perks.all()
	var right=Vector2(1,-1).normalized()
	var c=meadow(24.,12.)-right*4.5
	var near=Vector2(1,1).normalized()
	var list=[]
	for i in ids.size():
		var k=kit_for(ids[i])
		var t=Tank.new()
		world.add_child(t)
		t.setup(k[0],k[1],"green",2,2)
		t.equip()
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+right*((i/2-2.5)*4.6)+near*((i%2)*5.4-2.7))
		t.rotation.y=2.6+.8*(i%3)
		Perks.on(t,ids[i])
		list.append(t)
	at_hour("day",.5)
	s.selection.set_units([])
	s.cam.look_at_point(c,true)
	s.cam.size=16.
	s.cam.goal_size=16.
	var fx=sim.fight.fx
	var ash=load("res://destroy.gd").new()
	for q in [["burn",1.],["freeze",-1.],["soot",0.]]:
		for t in list:
			t.heat=q[1]
			if q[0]!="soot": fx.status_update(t,q[0],true)
			else:
				for m in t.meshes: m.material_override=ash.burnt(m)
		for i in 110:
			await process_frame
			for t in list: if fx._status.has(t): fx._update_status(0.)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder+"ill_%s.png"%q[0])
		print("SHOT ill_",q[0])
		for t in list: fx.status_clear(t)
		await frames(5)

# The frame in which a drawing is seen for the first time in a match, beside a frame in which nothing happens.
func first():
	var c=meadow(30.,12.)
	s.cam.look_at_point(c,true)
	var list=[]
	var ids=Perks.all()
	if OS.get_cmdline_user_args().size()>1 and OS.get_cmdline_user_args()[1]=="back": ids.reverse()      # is the first one slow because it is the first?
	for i in ids.size():
		var k=kit_for(ids[i])
		var t=Tank.new()
		world.add_child(t)
		t.setup(k[0],k[1],["cyan","green"][i%2],3-i%3,3-i%3)
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+Vector2((i%6-2.5)*4.,(i/6)*5.))
		list.append(t)
	await frames(200)
	var step=func()->float:
		var a=Time.get_ticks_usec()
		await process_frame
		await RenderingServer.frame_post_draw
		return (Time.get_ticks_usec()-a)/1000.
	var calm=[]
	for i in 120: calm.append(await step.call())
	calm.sort()
	print("COST calm frame ms: middle ",snappedf(calm[60],.01)," worst ",snappedf(calm[-1],.01))
	for i in ids.size():
		var a=Time.get_ticks_usec()
		Perks.on(list[i],ids[i])
		var put=(Time.get_ticks_usec()-a)/1000.
		var worst=0.
		for n in 4: worst=maxf(worst,await step.call())
		print("COST ",ids[i]," paint ",snappedf(put,.01)," ms, worst of four frames ",snappedf(worst+put,.01)," ms")
		await frames(20)

# A whole match of two bots seen as a player sees it: bars over the paint, the fog, tanks out of the factory. A picture every minute
# and at every fight -> RTS_RUN_DIR/perks/party_*.png
func party():
	const Bot=preload("res://rts/bot/bot.gd")
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	var bots=[Bot.join(sim,0,"medium",2),Bot.join(sim,1,"medium",2)]
	var next_=60.
	var worn={}
	var last=-99.
	# at its own pace: a wreck burns by the real clock and is taken away by that of the match, so a match run fast trips over it
	for i in 60*60*26:
		if sim.winner>=0: break
		await process_frame
		for team in 2: for u in sim.units_of(team): if u.combat(): for id in Perks.of(u.body): worn[id]=worn.get(id,0)+1
		var at=null
		var why=""
		var busy=sim.units.values().filter(func(u): return u.combat() and u.c.firing and not Perks.of(u.body).is_empty())
		if busy.size()>=4 and sim.clock-last>25.:
			at=busy[0].pos()
			why="fight"
		elif sim.clock>=next_:
			next_+=60.
			var own=sim.units_of(0).filter(func(u): return u.combat() and not Perks.of(u.body).is_empty())
			at=own[0].pos() if own else hq().at
			why="minute"
		if at!=null:
			last=sim.clock
			s.cam.look_at_point(at,true)
			s.cam.size=34.
			s.cam.goal_size=34.
			await frames(4)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"party_%04d_%s.png"%[int(sim.clock),why])
			print("SHOT party_%04d_%s"%[int(sim.clock),why])
		if sim.clock>1500.: break
	print("COST match of ",int(sim.clock)," s, seen on the tanks: ",worn)

# Painted enemies come out of the fog towards our tanks and go back: hidden, at the edge, in the light, gone -> RTS_RUN_DIR/perks/fog_*.png
func fog():
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	var sight=load("res://rts/ui/sight.gd").new()
	root.add_child(sight)
	sight.start(world,sim)
	var c=meadow(40.,12.)+Vector2(1,-1).normalized()*14.+Vector2(1,1).normalized()*15.
	works.tech.free=false
	for id in ["viking_close","railgun_whole"]: works.tech.learn(1,id)
	works.tech.learn(0,"viking_ram")
	works.tech.learn(0,"railgun_quick")
	var away=(c-hq().at).normalized()
	var ours=[]
	for i in 2: ours.append(sim.spawn_tank(0,["viking","railgun",2,2],c+away.orthogonal()*(i*5.-2.5),away))
	for u in ours: sim.drill.start(u,{"type":"hold"})
	var from_=c+away*62.
	for i in 24:
		if sim.field.space(from_)>1.5: break
		from_-=away*1.5
	var foe=sim.spawn_tank(1,["viking","railgun",2,2],from_,-away)
	at_hour("day",.5)
	s.cam.size=60.
	s.cam.goal_size=60.
	s.cam.look_at_point(c+away*22.,true)
	await frames(60)
	print("the order: ",issue([foe],{"type":"move","point":c+away*9.},false,1))
	var was=foe.body.is_visible_in_tree()
	var turns=0
	print("PASS" if not was else "BAD"," a painted enemy in the fog is not seen")
	for i in 60*40:
		await process_frame
		var now=foe.alive and foe.body.is_visible_in_tree()
		if now!=was:
			was=now
			turns+=1
			await frames(3)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"fog_%d_%s.png"%[turns,"seen" if now else "gone"])
			print("SHOT fog_%d_%s, wears "%[turns,"seen" if now else "gone"],Perks.of(foe.body))
			if turns==1:
				await frames(50)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(folder+"fog_near.png")
				issue([foe],{"type":"move","point":from_},false,1)
		if turns>=2 or not foe.alive: break
	print("PASS" if turns>=1 else "BAD"," it comes out painted, turns ",turns)
	sight.finish()
