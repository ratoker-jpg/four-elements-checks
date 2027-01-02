extends "res://rts/tests/factory_scene.gd"
# The factory of T2 and its upgrades on the real map, window off the screen (brief 346):
#   auto/run.ps1 factory2_shots [before|two|upgrade|work|built|life|far|yard]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m
# work, built and life are those of the factory of T1 (factory_scene.gd) with the side on T2.
# lo and hi are the two levels compared: factory3_scene.gd takes 2 and 3.
var lo:=1
var hi:=2

func named(n:int)->String: return "factory_fine" if n==1 else "factory_t%d_fine"%n

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "two"
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/houses/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	Contact.light(world.sun,world.cam.environment,2)
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	sim=s.sim
	works=sim.works
	rich(0,4000.,300.)
	sim.purses[0].gift+=300      # energy for all the houses of the pictures
	if part in ["work","built","life","far"]:
		sim.purses[0].tier=hi
		await frames(4)
		await call({"work":"gate_work"}.get(part,part))
		var look_now:=named(sim.purses[0].tier)      # life() of T1 ends by lowering the level
		check("%s: the house looks as the level of its side says"%part,of("factory").is_empty() or of("factory").all(func(u): return u.body.look==look_now),str(of("factory").map(func(u): return u.body.look)))
	else: await call(part)
	print("END PASS %d BAD %d"%[good,bad])
	quit()

# Two factories of the player and of the other side, so that one stands on T1 and one on T2.
func both()->Array:
	sim.purses[0].tier=lo
	sim.purses[1].tier=hi
	var a=make()
	var c=works.build.cell_of(a.at)
	var b=null
	for d in [Vector2i(3,0),Vector2i(-3,0),Vector2i(3,1),Vector2i(-3,1),Vector2i(3,-1),Vector2i(0,3),Vector2i(4,0),Vector2i(-4,0)]:
		if works.build.can_build(0,"factory",c+d,-1.,false)=="":
			b=put_down("factory",c+d,1)
			break
	if b==null: b=put_down("factory",open_place(),1)
	b.body.set_color(sim.color(0))
	return [a,b]

func wear(u,list:Array):
	works.tech.sides[u.team].mod=0
	u.job.fit=""
	for id in list:
		if id in ["factory_m1","factory_m2"]: works.tech.learn(u.team,id)
		else: u.job.fit=id

# The roof and the yard as they were before the things were moved.
func before():
	var q=both()
	at_hour("day",.5)
	for u in q: wear(u,["factory_m1","factory_temper"])
	look((q[0].at+q[1].at)*.5,19.)
	await shot("before_m1",90)
	for u in q: wear(u,["factory_m1","factory_m2","factory_belt"])
	await shot("before_m2",90)

func two():
	var q=both()
	var mid:Vector2=(q[0].at+q[1].at)*.5
	await frames(30)
	check("T%d and T%d stand side by side"%[lo,hi],q[0].body.look==named(lo) and q[1].body.look==named(hi),"%s %s, crowns %.2f %.2f"%[q[0].body.look,q[1].body.look,q[0].body.crown,q[1].body.crown])
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(mid,19.)
		await shot("two_"+hour,60)
		look(mid,34.)
		await shot("two_%s_34"%hour,20)
	at_hour("day",.5)
	q[1].body.set_color(sim.color(0))

# The level of the side rises in the match: with the gate at rest and open, with the gate on its way and with a tank in the hall.
func upgrade():
	sim.purses[0].tier=lo
	var u=make()
	var b=u.body
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	at_hour("day",.5)
	look(u.at+Vector2(0,1.),14.)
	wear(u,["factory_m1"])
	s.selection.set_units([u])
	sim.hurt(u,u.full*.2)
	await shot("up_1_t1",60)
	var was=[u.hp_left,b.crown,State.of(b).keys()]
	sim.purses[0].tier=hi
	await frames(8)
	await save("up_2_flash","jpg")
	await shot("up_3_t2",90)
	check("open gate: the house of T%d takes its place, gate open"%hi,b.look==named(hi) and b.gate==1. and b.merged.visible,"gate %.2f"%b.gate)
	check("health, upgrade and selection stay, the bar goes up",u.hp_left==was[0] and State.of(b).keys()==was[2] and s.selection.picked.has(u) and b.crown>was[1],"crown %.2f -> %.2f, %s"%[was[1],b.crown,str(State.of(b))])
	s.selection.set_units([])
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	u.hp_left=u.full
	# the gate on its way down
	sim.purses[0].tier=lo
	await frames(20)
	u.job.queue.append({"id":9200,"hull":"mammoth","gun":"thunder","mod":0,"cost":0.,"time":8.})
	var i=0
	while (b.gate>.6 or b.gate>=1.) and i<900:
		await process_frame
		i+=1
	var at_change:float=b.gate
	sim.purses[0].tier=hi
	await frames(8)
	var low=b.doors[0]
	var t:float=b.gate
	check("gate on its way: it goes on from where it was",b.look==named(hi) and t<at_change and at_change>0. and absf(low.position.y-b._rest(low).y-b._lift(low)*t*t*(3.-2.*t))<.02,"%.2f -> %.2f"%[at_change,t])
	await shot("up_4_gate",1)
	i=0
	while b.gate>0. and i<300:
		await process_frame
		i+=1
	await frames(70)
	check("then it shuts and the crane works",b.gate==0. and absf(b.car)+b.dip>.05,"car %.2f claw %.2f"%[b.car,b.dip])
	await save("up_5_crane","jpg")
	# back to T1 with the gate shut and the crane out, then up with the tank in the hall
	sim.purses[0].tier=lo
	await frames(12)
	check("a change under a shut gate keeps it shut",b.look==named(lo) and b.gate<.01,"gate %.2f"%b.gate)
	i=0
	while not (u.job.phase=="exit" and u.job.mover!=null) and i<1500:
		await process_frame
		i+=1
	await frames(20)
	var mover=u.job.mover
	await save("up_6_tank_t1","jpg")
	var from:Vector2=mover.p
	sim.purses[0].tier=hi
	await frames(8)
	await save("up_7_tank_t2","jpg")
	check("tank in the hall: the same tank, the claw up, gate open",b.look==named(hi) and u.job.mover==mover and b.dip==0. and b.gate>.99,"gate %.2f claw %.2f"%[b.gate,b.dip])
	i=0
	while not u.job.queue.is_empty() and i<900:
		await process_frame
		i+=1
		if i==50:
			await save("up_8_drive","jpg")
			# and once more with the tank on its way through the gate
			var at_drive:float=(mover.p-u.at).length()
			sim.purses[0].tier=lo
			await frames(12)      # the match tells the houses their level a few times a second
			await save("up_8_drive_lo","jpg")
			sim.purses[0].tier=hi
			await frames(12)
			check("tank on its way out: the house changes, the gate stays open",b.look==named(hi) and b.gate>.99 and u.job.mover==mover,"tank %.1f m from the middle, gate %.2f, stands %s, same tank %s, queue %d, phase %s"%[at_drive,b.gate,b.look,str(u.job.mover==mover),u.job.queue.size(),u.job.phase])
	check("the tank drives out",u.job.queue.is_empty() and (mover.p-u.at).length()>2.,"%.1f -> %.1f m"%[(from-u.at).length(),(mover.p-u.at).length()])
	await shot("up_9_out",40)

func far():
	var u=make()
	var b=u.body
	at_hour("day",.5)
	look(u.at,50.)
	for q in [["near",1e6],["far",1.]]:
		b.merged.visibility_range_end=q[1]
		b.far.visibility_range_begin=q[1]
		for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
		await shot("switch_"+q[0],30)
	b.ranges()
	for size in [34.,70.,95.]:
		look(u.at,size)
		await shot("far_%d"%int(size),20)

# Every upgrade on both levels, from close and from the camera of the game.
func yard():
	var u=make()
	var b=u.body
	var list={"0_none":[],"1_m1":["factory_m1"],"2_m2":["factory_m1","factory_m2"],"3_belt":["factory_belt"],"4_temper":["factory_temper"],"5_m2_belt":["factory_m1","factory_m2","factory_belt"],"6_m2_temper":["factory_m1","factory_m2","factory_temper"]}
	for tier in [lo,hi]:
		sim.purses[0].tier=tier
		at_hour("day",.5)
		for k in list:
			wear(u,[])      # a step with nothing learned, so that every level of the list is told anew
			await frames(20)
			var worn=State.node(b)      # the game never takes a level away, so each picture starts from a bare house
			if worn: worn.free()
			wear(u,list[k])
			look(u.at+Vector2(1.2,0),11.5)
			await shot("yard_t%d_%s"%[tier,k],80)
			if k in ["0_none","2_m2","5_m2_belt","6_m2_temper"]:
				look(u.at,30.)
				await shot("yardfar_t%d_%s"%[tier,k],4)
		check("T%d: all the upgrades of the list are on the house"%tier,b.look==named(tier) and State.of(b).keys().has("factory_temper") and State.node(b).more.visible,"%s %s"%[b.look,str(State.of(b))])
	at_hour("night",.4)
	for k in ["2_m2","5_m2_belt","6_m2_temper"]:
		wear(u,list[k])
		look(u.at+Vector2(1.2,0),11.5)
		await shot("yard_night_"+k,80)
	for i in 4:
		b.set_color(i)
		wear(u,list["5_m2_belt"] if i%2==0 else list["6_m2_temper"])
		at_hour("day",.5)
		look(u.at+Vector2(1.2,0),12.)
		await shot("yard_side_%d"%i,60)
