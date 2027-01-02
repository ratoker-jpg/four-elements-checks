extends "res://rts/tests/kit.gd"
# Objects with buffs as they look, window off the screen: auto/run.ps1 objects <what>
#   look a|b|c      one look in all its states, day and night, from the height of the game -> RTS_RUN_DIR/objects/*.jpg
#   chosen          the look of the game: five states by day and by night, then the four sides at two thirds
#   signs           all eight signs over the object, near and from the farthest camera
#   aura            tanks with and without the trace of a fighting buff
#   ui              the plates: open, being taken, taken, buffs on both sides; RTS_TALL=1440 for the bigger screen
#   film            a capture from the first tank to the wave, with the plates
#   dark            a tank looks at the river beyond an object nobody has scouted: no hole in the picture
#   bench           what four objects cost: with them and without, by turns
const Sight=preload("res://rts/ui/sight.gd")
const Hud=preload("res://rts/ui/hud.gd")
var folder=""
var things
var hud
var sight

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or not args[0] in ["look","signs","aura","ui","film","bench","dark","chosen"]:
		print("END objects: look | signs | aura | ui | film | bench")
		quit(1)
		return
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/objects/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	if args[0]=="look": OS.set_environment("RTS_OBJECT_LOOK",args[1])
	if args[0]=="bench": map_name="four"
	await stage()
	preload("res://rts/contact.gd").light(world.sun,world.cam.environment,2)
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	things=sim.objects
	await call(args[0],args[1] if args.size()>1 else "")
	print("END objects")
	quit()

func frames(n:int): for i in n: await process_frame
func at_hour(name:String,share:=.5):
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
func look_at(at:Vector2,size:float):
	s.cam.look_at_point(at,true)
	s.cam.size=size
	s.cam.goal_size=size
func with_plates():
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	hud=Hud.new()
	root.add_child(hud)
	hud.start(s,sight.view)
func lay(i:int,id:String):
	things.pads[i].buff=id
	things.pads[i].last=id
	things.pads[i].seen={0:true}
func tank(team:int,p:Vector2,kit:=["mammoth","smoky",1,1],way:=Vector2.RIGHT):
	var u=sim.spawn_tank(team,kit,p,way)
	sim.drill.start(u,{"type":"hold"})
	return u

# ---------- the looks ----------
func look(which:String):
	await frames(20)
	var at:Vector2=things.pads[0].at
	var centre=at+(things.pads[0].stand-at)*.45
	look_at(centre,34.)
	lay(0,"fury")
	var p=things.pads[0]
	for hour in ["day","night"]:
		at_hour(hour)
		p.wait=0.
		p.owner=-1
		lay(0,"fury")
		await frames(100)
		await shot("%s_%s_open"%[which,hour])
		var u=tank(0,at)
		await frames(20)
		p.hold=6.
		await frames(80)
		await shot("%s_%s_take"%[which,hour])
		p.hold=11.7
		await frames(56)
		await shot("%s_%s_wave"%[which,hour])
		things.effects=[]
		things.picture.list[0].proud=0.
		p.wait=float(things.cfg.pause)*.6
		await frames(150)
		await shot("%s_%s_shut"%[which,hour])
		drop([u])
		await frames(5)

func drop(list:Array):
	for u in list:
		sim.forget(u)
		sim.fight.remove(u.c)
		sim.fleet.remove(u.m)
		u.body.queue_free()

func signs(_x):
	await frames(30)
	look_at(things.pads[0].at+(things.pads[0].stand-things.pads[0].at)*.9,30.)
	for id in things.cfg.buffs:
		lay(0,id)
		await frames(70)
		await shot("sign_"+id)
	s.cam.goal_size=62.
	s.cam.size=62.
	await frames(30)
	await shot("sign_far")

# ---------- the trace on the tanks ----------
func aura(_x):
	await frames(20)
	var at:Vector2=hq().at+hq().get_meta("front")*34.
	at=sim.field.settle(at,7.)
	var kits=[["mammoth","smoky",1,1],["wasp","railgun",2,2],["titan","thunder",3,3],["hunter","twins",0,0]]
	for i in 4:
		tank(0,at+Vector2(i*6.-9.,-4.),kits[i],Vector2.DOWN)
		tank(1,at+Vector2(i*6.-9.,5.),kits[i],Vector2.UP)
	for u in sim.units.values():
		if u.combat():
			u.body.max_hp*=500.
			u.body.hp=u.body.max_hp
			sim.drill.start(u,{"type":"hold"})
	sim.paused=true
	look_at(at,22.)
	for hour in ["day","night"]:
		at_hour(hour)
		things.effects=[]
		await frames(100)
		await shot("aura_%s_off"%hour)
		things.apply(0,"fury")
		things.apply(1,"mark")
		await frames(90)
		await shot("aura_%s_on"%hour)

# ---------- the plates ----------
func ui(_x):
	with_plates()
	await frames(40)
	var at:Vector2=things.pads[0].at
	look_at(at+(things.pads[0].stand-at)*.3,34.)
	var tall=root.size.y
	things.pads[0].buff="fury"
	await frames(60)
	things.pads[0].seen={}
	await shot("ui%d_1_unknown"%tall)
	var u=tank(0,at)
	things.pads[0].buff="fury"
	await frames(20)
	things.pads[0].hold=5.
	await frames(60)
	await shot("ui%d_2_taking"%tall)
	var foe=tank(1,sim.field.settle(at+Vector2(6,0),2.5))
	foe.body.hp=1e6
	u.body.hp=1e6
	await frames(50)
	await shot("ui%d_2_stuck"%tall)
	sim.fight.damage(foe.body,1e9,null)
	await frames(20)
	things.pads[0].hold=11.7
	await frames(60)
	await shot("ui%d_3_taken"%tall)
	things.give(0,"mark",[])
	await frames(30)
	await shot("ui%d_3_laid"%tall)
	things.give(1,"mark",[])
	things.give(0,"assembly",[])
	things.take(1,1)
	await frames(90)
	await shot("ui%d_4_works"%tall)
	at_hour("night")
	await frames(80)
	await shot("ui%d_5_night"%tall)

# ---------- the film ----------
func film(_x):
	with_plates()
	var at:Vector2=things.pads[0].at
	var from:Vector2=sim.field.settle(at+(hq().at-at).normalized()*30.,3.)
	var list=[]
	for i in 3: list.append(tank(0,sim.field.settle(from+Vector2(i*5.-5.,0),2.5),[["mammoth","smoky",1,1],["hunter","railgun",1,1],["viking","twins",1,1]][i],(at-from).normalized()))
	things.pads[0].buff="fury"
	things.pads[0].seen={0:true}
	look_at(at+(things.pads[0].stand-at)*.3,36.)
	await frames(90)
	things.pads[0].buff="fury"
	print("T film starts at frame ",Engine.get_frames_drawn())
	sim.orders.issue(0,list,{"type":"attack_move","point":at})
	for i in 60*20:
		await process_frame
		if things.pads[0].owner==0 and things.pads[0].wait<things.cfg.pause-3.6: break
	print("T film ends at frame ",Engine.get_frames_drawn())

# ---------- the price ----------
func bench(_x):
	with_plates()
	await frames(30)
	var pic=things.picture
	for i in things.pads.size(): lay(i,["fury","mark","klad","zhila"][i])
	# all four in one view: they are far from each other on the map, so for the measure they are brought together
	var at:Vector2=things.pads[0].at
	look_at(at,44.)
	var shift=[Vector2.ZERO,Vector2(-22,6),Vector2(20,-8),Vector2(2,22)]
	for i in 4:
		pic.list[i].position=world.place(at+shift[i])+Vector3.UP*.3
	await frames(240)
	var got={true:[],false:[]}
	for turn in 12:
		var on=turn%2==0
		pic.visible=on
		things.on=on              # the plates and the rules go with the picture
		pic.set_process(on)
		for b in pic.list: b.set_process(on)
		await frames(40)
		var last=Time.get_ticks_usec()
		var t=0.
		while t<3500.:
			await process_frame
			var now=Time.get_ticks_usec()
			got[on].append((now-last)/1000.)
			t+=(now-last)/1000.
			last=now
	for on in [true,false]:
		var q:Array=got[on]
		q.sort()
		print("FPS ","with" if on else "without"," median ms ",snappedf(q[q.size()/2],.001)," mean ",snappedf(q.reduce(func(a,b): return a+b,0.)/q.size(),.001)," worst 1% ",snappedf(q[int(q.size()*.99)],.01)," frames ",q.size())
	things.on=true
	pic.visible=true
	for b in pic.list: b.set_process(true)
	await shot("bench")

func dark(_x):
	with_plates()
	var at:Vector2=things.pads[0].at
	tank(0,sim.field.settle(at+(hq().at-at).normalized()*26.,3.),["wasp","smoky",0,0],(at-hq().at).normalized())
	look_at(at+(things.pads[0].stand-at)*.3,36.)
	await frames(60)
	await shot("dark")

func chosen(_x):
	await frames(20)
	var p=things.pads[0]
	var b=things.picture.list[0]
	look_at(p.at+(p.stand-p.at)*.45,float(sim.book.camera.size))
	for hour in ["day","night"]:
		at_hour(hour)
		p.wait=0.
		p.owner=-1
		lay(0,"klad")
		await frames(80)
		await shot("A_%s_1_open"%hour)
		var u=tank(0,p.at)
		await frames(16)
		for part in [[3.2,"2_third"],[7.2,"3_two_thirds"]]:
			p.hold=part[0]
			await frames(45)
			await shot("A_%s_%s"%[hour,part[1]])
		p.hold=11.8
		await frames(44)
		await shot("A_%s_4_taken"%hour)
		b.proud=0.
		p.wait=float(things.cfg.pause)*.6
		await frames(130)
		await shot("A_%s_5_shut"%hour)
		drop([u])
	for hour in ["day","night"]:
		at_hour(hour)
		for side in ["cyan","green","yellow","purple"]:
			sim.sides[0].faction=side
			p.wait=0.
			p.owner=-1
			lay(0,"klad")
			await frames(70)          # the colour of the one before has gone
			var u=tank(0,p.at)
			await frames(16)
			p.hold=7.2
			await frames(45)
			await shot("side_%s_%s"%[hour,side])
			drop([u])
			p.hold=0.
			await frames(3)
