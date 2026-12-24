extends "res://rts/tests/kit.gd"
# Pictures and prices of the hours: auto/run.ps1 day <map> shots|fight|film|bench [hud]
#   shots  a lived-in base and a skirmish line at the four times -> RTS_RUN_DIR/shots/<map>_<time>.png
#   fight  the same place by night with guns at work, five frames
#   water  the middle of the map by day and by night
#   still  40 frames of a still scene at the true pace of the sun
#   ui     the setup page, the warning and the plates by night
#   film   a whole circle in 30 s
#   bench  25 on 25, always day against always night, by turns in one run
const Sight=preload("res://rts/ui/sight.gd")
const Hud=preload("res://rts/ui/hud.gd")
const TIMES={"morning":["dawn",.62],"day":["day",.5],"sunset":["dusk",.36],"night":["night",.5]}
const KITS=[["wasp","smoky",0,0],["hornet","railgun",1,1],["viking","twins",1,1],["mammoth","thunder",2,2],["hunter","flamethrower",2,2],["titan","vulcan",1,1],["dictator","ricochet",1,1],["hunter","freeze",1,1]]
var folder:String
var sight
var hud
var last=0

func _initialize(): go.call_deferred()

func at_hour(name:String,share:float):
	var d=sim.day
	var t=0.
	for p in d.PHASES:
		if p==name: break
		t+=float(d.rules.length[p])
	d.clock=t+float(d.rules.length[name])*share-float(d.rules.start)
	while d.clock<0.: d.clock+=d.round_
	sim.daylight=d.daylight()

func shot(file:String):
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+file+".png")
	print("SHOT ",folder+file)

func go():
	var args=OS.get_cmdline_user_args()
	map_name=args[0]
	var what=args[1]
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/shots/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	await stage()
	preload("res://rts/contact.gd").light(world.sun,world.cam.environment,2)      # as the settings have it by default
	if what=="ui":
		await plates()
		return
	s=Session.new()
	root.add_child(s)
	if what=="bench": s.day_mode=args[2] if args.size()>2 and args[2]!="" else "day"
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	if what=="bench":
		await bench()
		return
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	if "hud" in args:
		hud=Hud.new()
		root.add_child(hud)
		hud.start(s,sight.view)
	for team in 2:
		rich(team,4000.,300.)
		for type in ["powerplant","separator","factory"]:
			var c=cell(type,team)
			if c.x!=-999: put(team,type,c)
	var front:Vector2=hq().get_meta("front")
	var side=Vector2(-front.y,front.x)
	for i in KITS.size(): sim.spawn_tank(0,KITS[i],hq().at+front*(20.+6.*(i/4))+side*((i%4)*5.-7.),front)
	run(30.)
	sight.view.territory.step(25.)
	await shots() if what=="shots" else (await fight() if what=="fight" else (await still() if what=="still" else (await river() if what=="water" else await film())))
	print("END day")
	quit()

# The setup page and the plates of the interface over the night, with the warning before it.
func plates():
	var shell=preload("res://rts/ui/shell.gd").new()
	root.add_child(shell)
	shell.start(world)
	shell.screens.open("setup","menu")
	await frames(20)
	await shot("ui_lobby")
	shell.kind="sandbox"
	shell.begin()
	s=shell.session
	sim=s.sim
	s.cam.edge_scroll=false
	s.selection.set_units(sim.units_of(0).filter(func(u): return u.combat()))
	s.cam.look_at_point(s.selection.picked[0].pos(),true)
	for q in [["ui_warning","dusk",.68],["ui_night","night",.3]]:
		at_hour(q[1],q[2])
		await frames(70)
		await shot(q[0])
	print("END day")
	quit()

func frames(n:int): for i in n: await process_frame

func shots():
	var front:Vector2=hq().get_meta("front")
	var at:Vector2=hq().at+front*13.
	s.cam.look_at_point(at,true)
	s.cam.size=40.
	s.cam.goal_size=40.
	for name in TIMES:
		at_hour(TIMES[name][0],TIMES[name][1])
		await frames(40)
		await shot(map_name+"_"+name)

# Two lines in reach of each other near the middle of the map; nobody falls.
func lines(each:int,at:Vector2):
	var dir=at.direction_to(hq(1).at)
	var right=Vector2(-dir.y,dir.x)
	var out=[]
	for team in 2:
		var way=dir if team==0 else -dir
		for i in each:
			var u=sim.spawn_tank(team,KITS[i%KITS.size()],at-way*(6.5+5.*(i/6))+right*((i%6)-2.5)*4.4,way)
			if u==null: continue
			u.body.max_hp*=50.
			u.body.hp=u.body.max_hp
			u.seen_hp=u.body.hp
			sim.drill.start(u,{"type":"hold"})
			out.append(u)
	return out

func fight():
	var at=sim.field.settle(hq().at+hq().get_meta("front")*52.,5.)
	lines(8,at)
	s.cam.look_at_point(at,true)
	at_hour("night",.5)
	await frames(200)
	for i in 5:
		await frames(23)
		await shot(map_name+"_fight%d"%i)
	at_hour("day",.5)
	await frames(60)
	await shot(map_name+"_fight_day")

# The middle of the map, where the water is, with both sides on it.
func river():
	lines(6,sim.field.settle(Vector2(9,9),4.))
	s.cam.look_at_point(Vector2.ZERO,true)
	s.cam.size=44.
	s.cam.goal_size=44.
	for name in ["day","night"]:
		at_hour(name,.5)
		await frames(90)
		await shot(map_name+"_water_"+name)

# Do shadows creep or shiver: everything stands, only the hour goes at its true pace; 40 frames of the base at sunset.
func still():
	s.cam.look_at_point(hq().at+hq().get_meta("front")*6.,true)
	at_hour("dusk",.2)
	await frames(30)
	sim.paused=true
	DirAccess.make_dir_recursive_absolute(folder+"still")
	for i in 40:
		sim.day.clock+=1./60.
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder+"still/%02d.png"%i)

func film():
	# the first seconds of the movie are the loading: the cutter looks for this mark
	var front:Vector2=hq().get_meta("front")
	var at=sim.field.settle(hq().at+front*30.,4.)
	lines(6,sim.field.settle(hq().at+front*50.,5.))
	s.cam.look_at_point(at,true)
	s.cam.size=46.
	s.cam.goal_size=46.
	await frames(30)
	print("T film starts at frame ",Engine.get_frames_drawn())
	var from=float(sim.day.rules.start)
	for i in 1800:
		sim.day.clock=i/1800.*sim.day.round_
		await process_frame

func bench():
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	for team in 2:
		rich(team,5000.,500.)
		for type in ["powerplant","separator","factory"]: put(team,type,cell(type,team))
	lines(25,sim.field.settle(Vector2.ZERO,6.))
	s.cam.look_at_point(Vector2.ZERO,true)
	s.cam.size=44.
	s.cam.goal_size=44.
	await frames(360)
	var got={"day":[],"night":[]}
	var lamps=0.
	for turn in 8:
		var name=["day","night"][turn%2]
		sim.day.mode=name
		await frames(60)
		last=0
		var t=0.
		while t<5000.:
			await process_frame
			var now=Time.get_ticks_usec()
			if last:
				got[name].append((now-last)/1000.)
				t+=(now-last)/1000.
				if name=="night": lamps+=s.sky.lamps.spent/1000.
			last=now
	for name in got:
		var list:Array=got[name]
		list.sort()
		var sum=0.
		for v in list: sum+=v
		var n=list.size()
		print("FPS ",name," mean ms ",snappedf(sum/n,.01)," fps ",snappedf(1000.*n/sum,.1)," median ",snappedf(list[n/2],.01)," worst 1% ",snappedf(list[int(n*.99)],.01)," frames ",n)
	print("COST lamps on the processor, ms a frame ",snappedf(lamps/maxi(1,got.night.size()),.01))
	print("END bench tanks ",of("tank",0).size()+of("tank",1).size())
	quit()
