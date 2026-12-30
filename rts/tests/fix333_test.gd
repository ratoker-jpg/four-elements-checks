extends "res://rts/tests/kit.gd"
# Brief 333: the findings of reports 331 ("A") and 332 ("B"). auto/run.ps1 check_fix333 [part,part]
const Feed=preload("res://rts/ui/economy_feed.gd")
const Bot=preload("res://rts/bot/bot.gd")

func _initialize():
	create_timer(170.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		print("END PASS ",passed," BAD ",failed+1)
		quit(1))
	go.call_deferred()

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	await stage()
	var parts={"fight":["b1","a1","a3"],"orders":["a2","b6","b15","b16","b14","b13"],
		"houses":["lab","turret","radar","outpost","shield","factory","reactor","separator"],"bot":["bot_one","bot_near"]}
	var args=OS.get_cmdline_user_args()
	var names=Array(args[0].split(",",false)) if args.size()>0 and args[0]!="" else parts.keys()
	for part in names:
		for name in parts.get(part,[part]):
			var t=Time.get_ticks_msec()
			open("bare")
			rich(0,5000.,500.)
			rich(1,5000.,500.)
			for team in 2: sim.purses[team].tier=3          # or a building of T2 has no place to stand
			await call(name)
			await close()
			print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

# Two points with a clear way between them, `far` apart, away from both headquarters.
func lane(far:=20.)->Array:
	for x in range(-60,61,4):
		for y in range(-60,61,4):
			var a=Vector2(x,y)
			var b=a+Vector2(far,0)
			if a.distance_to(hq(0).at)<30. or a.distance_to(hq(1).at)<30. or b.distance_to(hq(1).at)<30.: continue
			if sim.field.space(a)<3. or sim.field.space(b)<3. or not sim.field.straight(a,b,3.): continue
			if absf(world.map.height_at(a)-world.map.height_at(b))>.2: continue
			return [a,b]
	return [Vector2.ZERO,Vector2(far,0)]
func tank(team:int,p:Vector2,gun:="smoky",mod:=1,hull:="hunter",dir:=Vector2.RIGHT): return sim.spawn_tank(team,[hull,gun,mod,mod],p,dir)

# ---------- fight ----------
# B1: a shell of a tank that has been taken out of the fight lands.
func b1():
	var p=lane(10.)
	var a=tank(0,p[0],"twins")
	var b=tank(1,p[1],"smoky",1,"hunter",Vector2.LEFT)
	sim.step(DT)          # both stand on the ground, their nodes with them
	sim.fight.shots.clear()
	b.body.hp=b.body.max_hp
	var muzzle:Vector3=a.body.rule_muzzle()
	var aim:Vector3=b.body.global_position+Vector3.UP
	sim.fight.launch(a.c,muzzle.direction_to(Vector3(aim.x,muzzle.y,aim.z)),Vector3.ZERO)
	a.body.hp=0.
	a.body.alive=false
	sim.bury()
	var crew=b.c
	for i in 120:
		if sim.fight.shots.is_empty(): break
		sim.fight.advance(DT)
	ok("b1: the shell of the fallen tank still hurts",b.body.hp<b.body.max_hp,"%.0f of %.0f"%[b.body.hp,b.body.max_hp])
	ok("b1: the dead crew is not written down as the last to hit",crew.last_hit==null or crew.last_hit in sim.fight.crews)
	# its node goes, then the target is finished off by nobody: no script error, the side loses the tank
	sim.retired.clear()
	a.body.free()
	sim.fight.damage(b.body,1e6,null)
	sim.bury()
	ok("b1: finished off with no author",not crew in sim.fight.crews and not b.id in sim.units)

# A1: the order comes between the death of a tank and the step that takes it out.
func a1():
	var t=tank(0,lane()[0])
	t.xp=1e5
	ok("a1: an upgrade is waiting",works.pending(t)>0,str(works.pending(t)))
	var best:Dictionary=works.tech.sides[0].best.duplicate()
	sim.fight.damage(t.body,1e6,null)
	var r=issue([t],{"type":"upgrade","part":"hull"})
	ok("a1: a dead tank is not grown",r.done.is_empty() and works.tech.sides[0].best==best,"done %d, best %s"%[r.done.size(),works.tech.sides[0].best])

# A3 = B3: the ruins of a reactor that blew up, seen on the screen, go after their time.
func a3():
	var u=put(0,"reactor",cell("reactor"))
	var r=issue([u],{"type":"ignite"})
	var node=u.body
	sim.blind=false
	sim.fall(u)
	var kept:int=sim.retired.size()
	sim.clock+=float(sim.works.late.drive.cfg.ruin)+1.
	sim.bury()
	sim.blind=true
	ok("a3: it was lit and the ruins were set aside",r.done==[u] and kept>0,r.reason)
	ok("a3: the ruins are gone after their time",not is_instance_valid(node) or node.is_queued_for_deletion())

# ---------- orders ----------
func pick(list:Array,first=null):
	s.selection.set_units(list)
	if first!=null: s.selection.sub=first.type()

# A2 = B5: the upgrade of a tank is no order to the turret selected with it.
func a2():
	var t=tank(0,lane()[0])
	t.xp=1e5
	var gun=put(0,"turret",cell("turret"))
	for id in ["upgrade_hull","upgrade_gun"]:
		pick([t,gun],t)
		s.controls.command(id)
		ok("a2: "+id+" of the tank leaves the turret alone",float(gun.job.get("growing",0.))==0.,str(gun.job.get("growing",0.)))
	ok("a2: the tank itself has grown",t.ups>0,str(t.ups))
	var r=issue([gun],{"type":"upgrade","part":"hull"})
	ok("a2: a turret has no hull",r.done.is_empty() and float(gun.job.get("growing",0.))==0.,r.reason)
	pick([t,gun],gun)
	s.controls.command("upgrade_gun")
	ok("a2: the card of the turret still grows it",float(gun.job.get("growing",0.))>0.)
	# B5 as well: buildings of two kinds with their pairs studied, one button rebuilds the kind on the card only
	works.tech.sides[0].half.radar="radar_far"
	works.tech.sides[0].half.separator="separator_minerals"
	var radar=put(0,"radar",cell("radar"))
	var sep=put(0,"separator",cell("separator"))
	pick([radar,sep],radar)
	s.controls.command("refit")
	ok("b5: refit goes to the kind on the card",works.tech.refitting(radar) and not works.tech.refitting(sep))

# B6: a click on a place of a queue takes back that order and no other, in that laboratory and no other.
func b6():
	works.tech.free=false
	var one=put(0,"laboratory",cell("laboratory"))
	var two=put(0,"laboratory",cell("laboratory"))
	var ids=works.tech.book.keys().filter(func(k): return k.begins_with("open_"))
	var n=0
	for lab_ in [one,two]:
		for i in 2:
			while n<ids.size() and issue([lab_],{"type":"study","what":ids[n]}).done.is_empty(): n+=1
			n+=1
	if one.job.queue.size()<2 or two.job.queue.size()<2:
		ok("b6 setup: two queues",false,"%d %d"%[one.job.queue.size(),two.job.queue.size()])
		return
	pick([one])
	var click:String=Feed.line(one,works,3)[0].cancel
	var second:Dictionary=one.job.queue[1]
	one.job.queue.pop_front()          # the first was finished while the button was held
	s.controls.command(click)
	ok("b6: the finished study's place does not cancel the next",second in one.job.queue,"%d left"%one.job.queue.size())
	click=Feed.line(one,works,3)[0].cancel
	var other:Array=two.job.queue.duplicate()
	pick([two])
	s.controls.command(click)
	ok("b6: another laboratory selected meanwhile keeps its queue",two.job.queue==other,"%d of %d"%[two.job.queue.size(),other.size()])
	ok("b6: the order clicked is the one cancelled",not second in one.job.queue)
	pick([two])
	s.controls.command(Feed.line(two,works,3)[1].cancel)
	ok("b6: an ordinary click still cancels",two.job.queue==[other[0]])

# B15: a trade centre still being built trades nothing.
func b15():
	var done_=put(0,"market",cell("market"))
	var site=works.raise_building(0,"market",works.build.centre(cell("market")),0.,0.)
	var have:float=purse().elements
	var r=issue([site],{"type":"trade","to":"elements"})
	ok("b15: a site refuses",r.done.is_empty() and purse().elements==have,r.reason)
	r=issue([site,done_],{"type":"trade","to":"elements"})
	ok("b15: with both selected the finished one trades",r.done==[done_] and purse().elements>have,"%s, %s"%[r.done.map(func(u): return u.id),r.reason])

# B16: the right button on the outpost takes the load there.
func b16():
	var post=put(0,"outpost",cell("outpost"))
	var h=sim.spawn_worker(0,"harvester",sim.field.settle(post.at+Vector2(14,0),2.),Vector2.LEFT)
	h.job.load=10.
	pick([h])
	s.cam.look_at_point(post.pos())
	for i in 3: await process_frame
	var sp:Vector2=screen_of(post)
	ok("b16 setup: the outpost is under the pointer",s.controls.pick.at(sp,0)==post)
	s.controls.smart(sp,false)
	ok("b16: the order is to hand in the load",h.order.type=="return_cargo",h.order.type)
	run(2.)
	ok("b16: and it goes to the outpost clicked",h.job.get("dock")==post,"dock %s"%(h.job.get("dock").kind if h.job.get("dock")!=null else "none"))

# B14: the button of the selected generator tells what that generator can do.
func b14():
	var g=put(0,"shield",cell("shield"))
	put(0,"shield",cell("shield"))
	g.job.rest=30.
	pick([g])
	var b=s.ui.commands().filter(func(q): return q.id=="ward")
	ok("b14: the generator that gathers strength shows it",b.size()==1 and not b[0].enabled,str(b))
	tank(0,lane()[0])
	s.controls.command("ward")
	ok("b14: and asks for no target",s.controls.mode!="ward",s.controls.mode)

# B13: the wide generator gives its seventh shield by a click as well.
func b13():
	var g=put(0,"shield",cell("shield"))
	g.job.fit="shield_wide"
	var p=lane()[0]
	var list=[]
	for i in 9:
		var t=tank(0,sim.field.settle(p+Vector2(i%3,i/3)*3.6,1.6))
		if t!=null: list.append(t)
	var want:int=works.late.ward.tanks_of(g)
	ok("b13 setup: nine tanks, seven shields",list.size()>=8 and want==7,"%d tanks, %d"%[list.size(),want])
	var near=s.controls.beside(list[0])
	ok("b13: as many are named as the generator takes",near.size()==want,"%d of %d"%[near.size(),want])
	works.late.ward.on[list[0].c]={"left":1.,"full":1.,"till":1e9}
	near=s.controls.beside(list[0])
	ok("b13: a tank already shielded takes no place",near.size()==want and not list[0] in near,"%d"%near.size())

# ---------- A7 = B11: a building being rebuilt stands ----------
func house(kind:String,half:String):
	var c=cell(kind)
	var u=put(0,kind,c)
	works.tech.sides[0].half[kind]=half
	return u
func rebuild(u,kind:String):
	var spare:int=purse().spare()
	var r:String=works.tech.order_refit(u)
	ok(kind+": the rebuilding is taken",r=="" and works.tech.refitting(u),r)
	ok(kind+": the energy of the side is as it was",purse().spare()==spare,"%d -> %d"%[spare,purse().spare()])
func finish_rebuild(u,kind:String):
	run(25.,func(): return not works.tech.refitting(u))
	ok(kind+": rebuilt",not works.tech.refitting(u) and works.tech.fit(u)!="")

func lab():
	works.tech.free=false
	var u=house("laboratory","laboratory_cheap")
	var id=""
	for k in works.tech.book.keys():
		if k.begins_with("open_") and issue([u],{"type":"study","what":k}).done:
			id=k
			break
	run(1.)
	var q:Dictionary=u.job.queue[0]
	var at:float=q.left
	ok("lab before: it studies",at<q.time,str(at))
	rebuild(u,"lab")
	run(5.)
	ok("lab during: the study waits",u.job.queue.size()==1 and q.left==at,"%.2f -> %.2f"%[at,q.left])
	finish_rebuild(u,"lab")
	run(1.)
	ok("lab after: goes on from the same place",q.left<at and q.left>at-2.,"%.2f"%q.left)

# A spot this far from a house, on the side away from the headquarters.
func away(u,far:float)->Vector2: return sim.field.settle(u.at+hq(0).at.direction_to(u.at)*far,2.)

func turret():
	var u=house("turret","turret_heavy")
	u.full=1e6          # it must live through the fire of the whole check
	u.hp_left=1e6
	u.seen_hp=1e6
	var foe=tank(1,away(u,14.),"smoky",1,"mammoth",Vector2.LEFT)
	foe.body.max_hp=1e5
	foe.body.hp=1e5
	foe.seen_hp=1e5
	issue([foe],{"type":"hold"},false,1)
	run(8.,func(): return foe.body.hp<1e5)
	ok("turret before: it shoots",foe.body.hp<1e5)
	rebuild(u,"turret")
	var hp:float=foe.body.hp
	var yaw:float=u.job.get("yaw",0.)
	var mine:float=u.hp_left
	foe.m.p=sim.field.settle(u.at+Vector2.from_angle(hq(0).at.direction_to(u.at).angle()+1.2)*14.,2.)
	sim.fleet.place(foe.m)
	run(8.)
	ok("turret during: no shot and no turning",foe.body.hp==hp and u.job.get("yaw",0.)==yaw,"hp %.0f -> %.0f, yaw %.2f -> %.2f"%[hp,foe.body.hp,yaw,u.job.get("yaw",0.)])
	sim.hurt(u,50.)
	ok("turret during: takes harm as ever",u.hp_left<mine)
	finish_rebuild(u,"turret")
	hp=foe.body.hp
	run(8.,func(): return foe.body.hp<hp)
	ok("turret after: it shoots again",foe.body.hp<hp)
	# the second gun put in while it is rebuilt waits too
	var v=put(0,"turret",cell("turret"))
	works.upgrade(v,"gun")
	var left:float=v.job.growing
	works.tech.order_refit(v)
	run(5.)
	ok("turret during: the second gun waits",v.job.growing==left,"%.2f -> %.2f"%[left,v.job.growing])

func radar():
	var u=house("radar","radar_count")
	sim.sight=func(_team,_u): return false          # bare ground has no fog: nothing would be left to hear
	var foe=tank(1,sim.field.settle(u.at+u.at.direction_to(hq(1).at)*90.,3.))
	issue([foe],{"type":"hold"},false,1)
	run(4.)
	ok("radar before: it hears",not sim.posts.blips_of(0).is_empty(),"at %.0f"%u.at.distance_to(foe.pos()))
	rebuild(u,"radar")
	sim.posts.blips[0].clear()
	run(12.)
	ok("radar during: hears nothing",sim.posts.blips_of(0).is_empty(),str(sim.posts.blips_of(0).size()))
	finish_rebuild(u,"radar")
	run(5.)
	ok("radar after: hears again",not sim.posts.blips_of(0).is_empty())

func outpost():
	var u=house("outpost","outpost_plot")
	var h=sim.spawn_worker(0,"harvester",away(u,9.),Vector2.LEFT)
	ok("outpost before: it is where the load goes",works.harvest.dock_of(h)==u)
	# one already unloading there
	h.job.load=10.
	h.job.dock=u
	h.job.state="dump"
	h.job.t=0.
	h.order={"type":"return_cargo"}
	rebuild(u,"outpost")
	ok("outpost during: no new load is taken there",works.harvest.dock_of(h)!=u)
	var money:float=purse().handed
	for i in 300: works.harvest.step(h,DT)
	ok("outpost during: the unloading waits",h.job.load==10. and h.job.t==0. and purse().handed==money,"load %.0f, t %.2f"%[h.job.load,h.job.t])
	finish_rebuild(u,"outpost")
	ok("outpost after: the load goes there again",works.harvest.dock_of(h)==u)
	for i in 300:
		if h.job.load==0.: break
		works.harvest.step(h,DT)
	ok("outpost after: the waiting load is taken",h.job.load==0.,"load %.0f"%h.job.load)

func shield():
	var u=house("shield","shield_hard")
	var p=lane()[0]
	var a=tank(0,p)
	var b=tank(0,sim.field.settle(p+Vector2(5,0),2.))
	ok("shield before: gives",issue([a],{"type":"ward"}).done==[a])
	run(1.)
	var rest:float=u.job.rest
	ok("shield before: gathers strength",rest<float(works.late.ward.cfg.pause),str(rest))
	var worn:float=works.late.ward.on[a.c].left
	rebuild(u,"shield")
	run(5.)
	ok("shield during: the strength waits",u.job.rest==rest,"%.2f -> %.2f"%[rest,u.job.rest])
	ok("shield during: the shield given lives on",works.late.ward.on.has(a.c) and works.late.ward.on[a.c].left==worn)
	u.job.rest=0.
	var r=issue([b],{"type":"ward"})
	ok("shield during: gives none",r.done.is_empty() and not works.late.ward.on.has(b.c),r.reason)
	finish_rebuild(u,"shield")
	ok("shield after: gives at once",issue([b],{"type":"ward"}).done==[b])

func factory():
	var u=house("factory","factory_temper")
	ok("factory before: takes the order",works.produce.order_tank(u,"wasp","smoky")=="")
	run(2.)
	var left:float=u.job.left
	ok("factory before: builds",u.job.phase=="make" and left<u.job.queue[0].time)
	var spare:int=purse().spare()
	ok("factory: the rebuilding is taken",works.tech.order_refit(u)=="" and purse().spare()==spare)
	run(5.)
	ok("factory during: the tank in the hall waits",u.job.left==left and u.job.queue.size()==1,"%.2f -> %.2f"%[left,u.job.left])
	finish_rebuild(u,"factory")
	run(1.)
	ok("factory after: goes on",u.job.left<left and u.job.left>left-3.)

func reactor():
	var u=house("reactor","reactor_long")
	rebuild(u,"reactor")
	var r=issue([u],{"type":"ignite"})
	ok("reactor during: cannot be lit",r.done.is_empty() and not works.late.drive.burning(u),r.reason)
	finish_rebuild(u,"reactor")
	ok("reactor after: lit",issue([u],{"type":"ignite"}).done==[u])
	ok("reactor burning: no rebuilding",works.tech.order_refit(u)!="")

func separator():
	var u=house("separator","separator_minerals")
	u.job.store=200.
	run(1.)
	var at:float=u.job.cycle
	ok("separator before: works",at>0.)
	rebuild(u,"separator")
	run(5.)
	ok("separator during: the cycle waits",u.job.cycle==at,"%.2f -> %.2f"%[at,u.job.cycle])
	finish_rebuild(u,"separator")
	run(.5)
	ok("separator after: goes on",u.job.cycle!=at or u.job.cycle==0.)

# ---------- the bot ----------
func bot_one():
	var bot=Bot.new(sim,0,"hard",1)
	var sep=put(0,"separator",cell("separator"))
	var fac=put(0,"factory",cell("factory"))
	works.tech.sides[0].half.separator="separator_minerals"
	works.tech.sides[0].half.factory="factory_temper"
	bot.view.refresh()
	ok("bot: rebuilds a house",bot.study.refits() and (works.tech.refitting(sep) or works.tech.refitting(fac)))
	bot.study.refits()
	ok("bot: and no second one while the first stands",not (works.tech.refitting(sep) and works.tech.refitting(fac)))

func bot_near():
	var bot=Bot.new(sim,0,"hard",1)
	var gun=put(0,"turret",cell("turret"))
	works.tech.sides[0].half.turret="turret_heavy"
	var foe=tank(1,sim.field.settle(gun.at+Vector2(24,0),2.))
	bot.view.refresh()
	bot.study.refits()
	ok("bot: no turret rebuilt with an enemy at hand",not works.tech.refitting(gun))
	foe.body.hp=0.
	foe.body.alive=false
	sim.bury()
	bot.view.refresh()
	bot.study.refits()
	ok("bot: rebuilt once it is gone",works.tech.refitting(gun))
