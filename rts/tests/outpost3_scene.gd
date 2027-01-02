extends "res://rts/tests/house3c_scene.gd"
# The outpost of T3 on the real map, window off the screen (brief 387 in the game, 401):
#   auto/run.ps1 outpost3_shots [two|trip|upgrade|skip|turns|life|built|far]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "two"
	type="outpost"
	tag="out"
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
	for t in 2: sim.purses[t].gift+=300
	if part=="two":
		sim.purses[0].tier=2
		sim.purses[1].tier=3
		await two(type,tag,"outpost_t2_fine",new_name())
	else:
		sim.purses[0].tier=2 if part=="upgrade" else 3
		await call({"built":"make_it","life":"off","far":"far3"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

# A harvester with a full load, ordered home to the outpost: a trip of a real match.
func truck(u,from:float)->Object:
	var f:Vector2=works.build.front(u.job.yaw)
	var h=sim.spawn_worker(0,"harvester",u.at+f*from+Vector2(f.y,-f.x)*1.6,f)
	h.job.load=80.
	h.body.rig.set_load(h.job.load/works.harvest.capacity(h)*100.)
	issue([h],{"type":"return_cargo","dock":u.id})
	return h

# Follows him until the load is paid: what the purse got in that frame, and the moments on the way.
func drive(h,each:Callable)->Dictionary:
	var purse=sim.purses[0]
	var got={"money":0.,"handed":0.,"frames":0,"states":[]}
	for n in 60*60:
		var was:float=purse.minerals
		var handed:float=purse.handed
		var load_:float=h.job.load
		await process_frame
		if not got.states.has(h.job.state): got.states.append(h.job.state)
		await each.call(h.job.state,h.job.t)
		if load_>0. and h.job.load==0.:
			got.money=purse.minerals-was
			got.handed=purse.handed-handed
			got.frames=n
			break
	return got

func side(u,name_:String,az:float):
	var cam=eye(u,Vector3(.4,1.1,4.4),az,24.,7.6)
	await save(name_,"jpg")
	back(cam)

# The same trip on T2 and on T3: the money is the same, the ore goes into the bucket, up and into the funnel.
func trip():
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	var paid={}
	for tier in [3,2,3]:
		sim.purses[0].tier=tier
		await frames(30)
		b.fill(0.,0.)
		look(u.at+Vector2(0,2.4),14.)
		var taken={}
		var each=func(st:String,t:float):
			if tier!=3 or st!="dump": return
			for q in [["a",1.3],["b",2.2],["c",2.9]]:
				if t>q[1] and not taken.has(q[0]):
					taken[q[0]]=true
					await save("out_pour_"+q[0],"jpg")
					await side(u,"out_pour_left_"+q[0],-68.)
					await side(u,"out_pour_right_"+q[0],68.)
		var h=truck(u,16.)
		var got=await drive(h,each)
		paid[tier]=got
		var high:=0.
		var tipped:=false
		var carried:=false
		for i in 60*16:
			await process_frame
			if tier==3:
				high=maxf(high,b.d)
				carried=carried or b.cargo>0
				tipped=tipped or (carried and b.inside<=0.)
		var rate:float=float(sim.traits.rule("outpost").rate)
		check("T%d: the harvester of the match backs up, unloads and is paid"%tier,got.states.has("dump") and h.job.load==0. and absf(got.handed-80.)<.01 and absf(got.money-80.*rate)<.01,"%s, paid %.1f for %.0f ore"%[str(got.states),got.money,got.handed])
		if tier==3: check("T3: in the match the bucket goes to the top, tips and comes back",high>b.plan.skip.full-.001 and tipped and b.d==0. and b.lift=="fill","up %.2f, %s"%[high,b.lift])
		sim.fall(h)
		await frames(200)
	check("the income is the same on T2 and T3",absf(paid[2].money-paid[3].money)<.001 and paid[2].money>0.,"T2 %.1f, T3 %.1f"%[paid[2].money,paid[3].money])

# The level of the side rises while the harvester stands at the tray and pours.
func upgrade():
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,2.4),14.)
	await shot("out_up_1_t2",90)
	sim.hurt(u,u.full*.2)
	ui(true)
	s.selection.set_units([u])
	await frames(30)
	var was=[u.hp_left,b.crown]
	var seen={}
	var h=truck(u,13.)
	var each=func(st:String,t:float):
		if st=="dump" and t>1.6 and not seen.has("a"):
			seen.a=true
			await save("out_up_2_pour_t2","jpg")
			sim.purses[0].tier=3
		if st=="dump" and t>1.75 and not seen.has("b"):
			seen.b=true
			await save("out_up_3_flash","jpg")
		if st=="dump" and t>2.6 and not seen.has("c"):
			seen.c=true
			seen.look=b.look
			await save("out_up_4_pour_t3","jpg")
	var got=await drive(h,each)
	await shot("out_up_5_t3",240)
	check("out: the house of T3 takes its place while the harvester pours; health and pick stay, he is paid",seen.get("look","")==new_name() and b.merged.visible and u.hp_left==was[0] and s.selection.picked.has(u) and b.crown>was[1] and absf(got.handed-80.)<.01,"%s, bar %.2f -> %.2f, paid for %.0f"%[b.look,was[1],b.crown,got.handed])
	s.selection.set_units([])
	ui(false)
	u.hp_left=u.full

# The bucket at the foot, half way and turned over, from the side and as the player sees it.
func skip():
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(.3,.3),11.)
	await frames(60)
	b.receive(80.)
	var marks=["low","mid","tip"]
	var full:float=b.plan.skip.full
	for i in 1800:
		b.set_process(false)
		b.advance(1./60.)
		var now:=""
		if marks.size():
			if marks[0]=="low" and b.lift=="brake": now="low"
			elif marks[0]=="mid" and b.lift=="up" and b.d>full*.5: now="mid"
			elif marks[0]=="tip" and b.cargo>0 and b.tip_of(b.d)>deg_to_rad(80.): now="tip"
		if now=="": continue
		marks.pop_front()
		await shot("out_skip_"+now,2)
		for q in [["r",90.,14.],["b",150.,28.]]:
			var cam=eye(u,Vector3(1.6,3.,.2),q[1],q[2],7.4)
			await shot("out_skip_%s_%s"%[now,q[0]],2)
			back(cam)
		if now=="tip":
			var cam=eye(u,Vector3(2.,4.7,-1.),120.,34.,3.6)
			await shot("out_skip_tip_close",2)
			back(cam)
		if marks.is_empty(): break
	check("out: three moments of the bucket",marks.is_empty(),str(marks))
	at_hour("night",.4)
	look(u.at+Vector2(.3,.3),12.)
	await shot("out_skip_night",30)

# Without energy, hurt, being rebuilt.
func off():
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(60)
	b.receive(80.)
	var n:=0
	while not (b.lift=="up" and b.d>2.) and n<1200:
		await process_frame
		n+=1
	b.set_power(false)
	await shot("out_nopower_day",150)
	var before_:float=b.d
	await frames(120)
	check("out: without energy it goes dark, the bucket stands half way",not b.active and b.level<.05 and b.d==before_ and b.d>2.,"level %.2f, %.3f"%[b.level,b.d])
	at_hour("night",.4)
	await shot("out_nopower_night",40)
	b.set_power(true)
	await frames(600)
	at_hour("day",.5)
	ui(true)
	s.selection.set_units([u])
	await frames(60)
	sim.hurt(u,u.full*.35)
	await shot("out_hurt_1",90)
	sim.hurt(u,u.full*.5)
	await shot("out_hurt_2",150)
	ui(false)
	s.selection.set_units([])
