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
		"houses":["lab","turret","radar","outpost","shield","factory","reactor","separator"],"bot":["bot_one","bot_near"],
		"memory":["groups","books","solids","records","prints","bot_books"],
		"view":["a6","a8","a9","a10","a11","a16","a17","a18","yaw"]}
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

# ---------- memory: nothing of the fallen and of a finished match stays ----------
const Drone=preload("res://rts/drone.gd")
func drop(t):
	t.body.hp=0.
	t.body.alive=false
	sim.bury()
func alive_of(refs:Dictionary)->Array: return refs.keys().filter(func(k): return refs[k].get_ref()!=null)
# The match of this part ends here and a fresh one is opened for go() to close.
func over():
	await close()
	s=null
	sim=null
	works=null
	for i in 4: await process_frame
func again():
	open("bare")

# B2: the order of a group names its members, the order of an attack its target: none of them may hold itself.
func groups():
	var p=lane(20.)
	var side=Vector2(0,5)
	var one=tank(0,p[0])
	var a=tank(0,sim.field.settle(p[0]+side,2.))
	var b=tank(0,sim.field.settle(p[0]-side,2.))
	var foe=tank(1,p[1],"smoky",1,"hunter",Vector2.LEFT)
	var hunter=tank(0,sim.field.settle(p[0]+side*2.,2.))
	var live=tank(0,sim.field.settle(p[0]-side*2.,2.))
	var mate=tank(0,sim.field.settle(p[0]-side*3.,2.))
	sim.step(DT)
	issue([one],{"type":"move","point":p[1]})
	issue([a,b],{"type":"patrol","point":p[1]})
	issue([hunter],{"type":"attack","target":foe})
	issue([foe],{"type":"attack","target":hunter},false,1)
	issue([live,mate],{"type":"move","point":p[1]})
	issue([live,mate],{"type":"move","point":p[0]},true)
	var refs={"one":weakref(one),"a":weakref(a),"b":weakref(b),"hunter":weakref(hunter),"foe":weakref(foe)}
	for t in [one,a,b,hunter,foe]: drop(t)
	one=null
	a=null
	b=null
	hunter=null
	foe=null
	for i in 4: await process_frame
	sim.step(DT)
	ok("b2: the fallen are not held by their own orders",alive_of(refs).is_empty(),str(alive_of(refs)))
	# a harvester in its dock: the two name each other through what they are busy with
	var sep=put(0,"separator",cell("separator"))
	var h=sim.spawn_worker(0,"harvester",sim.field.settle(p[0]+Vector2(0,9),2.),Vector2.RIGHT)
	h.job.dock=sep
	sep.job.docked=h
	refs={"live":weakref(live),"mate":weakref(mate),"harvester":weakref(h),"separator":weakref(sep)}
	live=null
	mate=null
	sep=null
	h=null
	await over()
	ok("b2: nor the living ones after the match",alive_of(refs).is_empty(),str(alive_of(refs)))
	again()

# A5 = B4: the books of the laboratory, the late buildings and the bots point at each other.
func books():
	var bot=Bot.join(sim,0,"hard",1)
	Bot.join(sim,1,"medium",2)
	run(20.)
	var refs={"works":weakref(works),"tech":weakref(works.tech),"perks":weakref(works.tech.perks),"percents":weakref(works.tech.percents),
		"late":weakref(works.late),"trade":weakref(works.late.trade),"drive":weakref(works.late.drive),"ward":weakref(works.late.ward)}
	refs.bot=weakref(bot)
	for k in ["view","base","army","war","cover","study","eager","focus","late","clear"]:
		if bot.get(k)!=null: refs["bot."+k]=weakref(bot.get(k))
	refs["bot.grab"]=weakref(bot.war.grab)
	refs["bot.spots"]=weakref(bot.base.spots)
	refs["bot.posts"]=weakref(bot.base.posts)
	bot=null
	await over()
	ok("a5: the books and the bots are gone with the match",alive_of(refs).is_empty(),str(alive_of(refs)))
	again()

# A12: the wave of a radar is a mesh made for this radar alone; the drones must not keep it.
func solids():
	var u=put(0,"radar",cell("radar"))
	var wave=u.body.moving.get("Wave")
	ok("a12: the radar has its wave",wave!=null)
	if wave==null: return
	wave.visible=true
	var nodes=Drone.seen(u.body)
	Drone.first(nodes,u.body.global_position+Vector3(30,1,0),u.body.global_position+Vector3(0,1,0))
	ok("a12: the walls of the radar are still found",not nodes.is_empty(),str(nodes.size()))
	ok("a12: the wave is no wall and is not kept",not wave in nodes and not Drone.solids.has(wave.mesh))

# B24: what is noted down of a machine goes when the machine goes.
func records():
	var p=lane(20.)
	var t=tank(0,p[0])
	var keep=tank(0,p[1])
	var h=sim.spawn_worker(0,"harvester",sim.field.settle(p[0]+Vector2(0,6),2.),Vector2.RIGHT)
	sim.step(DT)
	sim.trail(.001)
	var noted:int=sim.owed.size()
	var bodies=[t.body,h.body]
	ok("b24: the machines are noted for their tracks",noted>=3 and sim.owed.has(t.body) and sim.owed.has(h.body),str(noted))
	drop(t)
	sim.hurt(h,1e9)
	sim.clock+=10.
	sim.bury()
	for i in 3: await process_frame
	for i in 3: sim.trail(.001)
	var stale=sim.owed.keys().filter(func(b): return not is_instance_valid(b) or b.has_meta("wreck") or b in bodies)
	ok("b24: the tracks of the fallen are forgotten",stale.is_empty(),"%d of %d"%[stale.size(),sim.owed.size()])
	# the mist of a tank in water
	var fx=load("res://vfx/movement.gd").new(world)
	fx.mist[keep.body.get_instance_id()]=.5
	fx.forget(keep.body.get_instance_id())
	ok("b24: the mist goes with its tank",fx.mist.is_empty())
	fx.mist[7]=.5
	fx.cut()
	ok("b24: and all of it with the match",fx.mist.is_empty())
	# the lamps of the night
	var lamps=load("res://rts/night_lamps.gd").new()
	root.add_child(lamps)
	lamps.start(world,sim,JSON.parse_string(FileAccess.get_file_as_string("res://rts/sky.json")).lamps)
	lamps.on[keep.id]=1.
	var id:int=keep.id
	drop(keep)
	ok("b24: the lamps of the fallen are forgotten",not lamps.on.has(id),str(lamps.on.keys()))
	lamps.finish()
	lamps.queue_free()
	# what the buildings have been told
	var u=put(0,"separator",cell("separator"))
	u.job.pace=1
	works.looks.show(u)
	ok("b24: the building is told of its pace",works.looks.told.has(u.id))
	var h_=hq(0)
	works.looks.show(h_)
	var head:int=h_.id
	ok("b24: the headquarters is looked at",works.looks.looked.has(head))
	var house_:int=u.id
	sim.hurt(u,1e9)
	sim.fall(h_)
	ok("b24: nothing is kept of fallen buildings",not works.looks.told.has(house_) and not works.looks.looked.has(head),"%s %s"%[works.looks.told.keys(),works.looks.looked.keys()])

# B23: stamps that wait for their turn, and tiles painted but not yet sent, do not pass into the next match.
func prints():
	var fx=load("res://vfx/movement.gd").new(world)
	var pr=fx.prints
	var at:Vector2=pr.origin+Vector2(20,20)
	var soft={"life":30.,"strength":1.}
	pr.stamp(at,Vector2.RIGHT,1.,0.,1.,soft,1.,0.)
	pr.flush(1.)
	pr.join()          # painted, not yet sent
	pr.stamp(at+Vector2(4,0),Vector2.RIGHT,1.,0.,1.,soft,1.,0.)          # waits for the next flush
	var index:int=int((at.y-pr.origin.y)*pr.SCALE)/pr.SIZE*pr.grid.x+int((at.x-pr.origin.x)*pr.SCALE)/pr.SIZE
	var marked=func()->int:
		var n=0
		var img:Image=pr.tiles[index]
		for x in img.get_width():
			for y in img.get_height():
				if img.get_pixel(x,y).b>0.: n+=1
		return n
	ok("b23: there is a print to carry over",marked.call()>0,str(marked.call()))
	fx.cut()
	pr.flush(2.)
	pr.flush(3.)
	pr.join()
	ok("b23: the next match starts on clean ground",marked.call()==0 and pr.jobs.is_empty() and pr.dirty.is_empty(),"%d dots, %d waiting"%[marked.call(),pr.jobs.size()])

# B25: the notes of a bot about targets, builders, sites and places, and of the game about blasts.
func bot_books():
	var bot=Bot.join(sim,0,"hard",1)
	var p=lane(20.)
	var t=tank(0,p[0])
	var foe=tank(1,p[1],"smoky",1,"hunter",Vector2.LEFT)
	var b=sim.spawn_worker(0,"builder",sim.field.settle(p[0]+Vector2(0,8),2.),Vector2.RIGHT)
	var site=put(0,"powerplant",cell("powerplant"))
	bot.focus.aimed[t.id]=foe.id
	bot.base.stuck[b.id]=[sim.clock,Vector2i(3,3)]
	bot.base.sent[site.id]=[1,sim.clock,.5]
	var old=["factory",Vector2i(999,999)]
	bot.base.spots.refused[old]=sim.clock+1.
	var gone_:int=t.id
	var man:int=b.id
	drop(t)
	sim.hurt(b,1e9)
	run(12.)
	ok("b25: the target of a fallen tank is forgotten",not bot.focus.aimed.has(gone_))
	ok("b25: the plan of a fallen builder is forgotten",not bot.base.stuck.has(man))
	ok("b25: a finished site is forgotten",not bot.base.sent.has(site.id))
	ok("b25: a refusal whose time is out is forgotten",not bot.base.spots.refused.has(old))
	var far=put(0,"reactor",cell("reactor"))
	for i in 80:
		far.job.fire=1.
		far.hp_left=far.full
		hq(0).hp_left=hq(0).full          # the blasts must not end the match under the check
		works.late.drive.fell(far)
	ok("b25: the blasts of a match are counted, not all kept",works.late.drive.blasts.size()<=32,str(works.late.drive.blasts.size()))
	var hud=load("res://rts/ui/hud.gd").new()
	hud.session=s
	hud.burning[gone_]=true
	hud.rivals_fire()
	ok("b25: a burnt-out reactor of the rival is forgotten",hud.burning.is_empty(),str(hud.burning.keys()))
	hud.free()

# ---------- what the player sees ----------
const Shield=preload("res://rts/shield.gd")
const Overload=preload("res://rts/overload.gd")
# The picture is on: shells, barrels and flashes are made, and everything is animated whatever the camera looks at.
func seeing():
	sim.blind=false
	sim.eye_far=1e9
func played(seconds:float,done:=Callable())->float:
	return run(seconds,done,func(dt): works.animate(dt))
func tough(u):
	if u.c:
		u.body.max_hp=1e7
		u.body.hp=1e7
	else:
		u.full=1e7
		u.hp_left=1e7

# A6: a shell that is bursting is not the shell of the next shield, and one source does not burst the shell of two.
func a6():
	seeing()
	var one=put(0,"shield",cell("shield"))
	var two=put(0,"shield",cell("shield"))
	var p=lane()
	var t=tank(0,p[0])
	issue([one],{"type":"ward","targets":[t]})
	var first=Shield.of(t.body)
	sim.fight.damage(t.body,works.late.ward.on[t.c].left+1.,null)
	ok("a6: the first shield is shot through",first.gone>=0. and not works.late.ward.on.has(t.c))
	issue([two],{"type":"ward","targets":[t]})
	var shell=Shield.of(t.body)
	ok("a6: the second shield has a shell of its own",works.late.ward.on.has(t.c) and shell!=null and shell.gone<0.)
	works.tech.free=false
	works.tech.sides[0].half.dictator="dictator_shield"
	var d=tank(0,p[1],"smoky",1,"dictator")
	works.tech.perks.dress(d)
	var own:Dictionary=works.tech.perks.shields[d.c]
	two.job.rest=0.
	issue([two],{"type":"ward","targets":[d]})
	Shield.on(d.body,0)
	sim.fight.damage(d.body,works.late.ward.on[d.c].left+1.,null)
	ok("a6: the shield of the generator is gone, the own one of the Dictator keeps the shell",not works.late.ward.on.has(d.c) and own.left>0. and Shield.of(d.body)!=null and Shield.of(d.body).gone<0.,"own %.0f"%own.left)
	one.job.rest=0.
	issue([one],{"type":"ward","targets":[d]})
	works.late.ward.on[d.c].till=0.
	works.late.ward.step(DT)
	ok("a6: the shield of the generator has run out, the shell stays with the own one",Shield.of(d.body)!=null and Shield.of(d.body).gone<0.)
	one.job.rest=0.
	issue([one],{"type":"ward","targets":[d]})
	sim.fight.damage(d.body,works.late.ward.on[d.c].left-10.,null)
	own.left=0.
	sim.fight.damage(d.body,20.,null)
	ok("a6: with both empty the shell bursts",not works.late.ward.on.has(d.c) and (Shield.of(d.body)==null or Shield.of(d.body).gone>=0.))
	# and the other way round: the own one is shot through under the one of the generator
	one.job.rest=0.
	if Shield.of(d.body): Shield.of(d.body).free()
	issue([one],{"type":"ward","targets":[d]})
	own.left=1.
	works.tech.perks.absorb(d.c,5.,null)
	ok("a6: the own one is shot through, the shell of the generator stays",Shield.of(d.body)!=null and Shield.of(d.body).gone<0.)

# A8: the second gun is complete on the screen when it is complete by the rules.
func a8():
	seeing()
	var gun=put(0,"turret",cell("turret"))
	issue([gun],{"type":"upgrade","part":"gun"})
	var time:float=sim.traits.rule("turret").upgrade.time
	played(time*.85)
	ok("a8: still being fitted on the screen",gun.job.growing>0. and gun.body.rank==1 and gun.body.grow<.99,"model %.2f, rules %.1f s left"%[gun.body.grow,gun.job.growing])
	ok("a8: as far as the rules say",absf(gun.body.grow-(1.-gun.job.growing/time))<.03,"model %.2f, rules %.2f"%[gun.body.grow,1.-gun.job.growing/time])
	played(time*.3,func(): return gun.job.get("level",1)==2)
	ok("a8: done at once on both sides",gun.body.rank==2 and gun.body.grow<0.)

# A9: the first shell after the fitting leaves along the barrel that is seen.
# A spot sideways of a turret, `far` off, from which it may shoot: turned well away from the way the house looks.
func abeam(gun,far:=15.)->Vector2:
	var front:Vector2=gun.get_meta("front")
	for turn_ in [90.,-90.,110.,-110.,135.,-135.,70.,-70.]:
		var p:Vector2=sim.field.settle(gun.at+front.rotated(deg_to_rad(turn_))*far,2.5)
		if gun.at.distance_to(p)<20. and [Vector2.ZERO,Vector2(1.5,0),Vector2(-1.5,0),Vector2(0,1.5),Vector2(0,-1.5)].all(func(q): return sim.posts.clear(gun,p+q)) and absf(front.angle_to(p-gun.at))>1.: return p
	return Vector2.ZERO
# Degrees between the barrel that is seen and the way to the machine.
func off_barrel(gun,foe)->float:
	var muzzle:Transform3D=gun.body.muzzle(gun.body.shot)
	var to:Vector3=foe.body.global_position-muzzle.origin
	return rad_to_deg(absf(Vector2(muzzle.basis.z.x,muzzle.basis.z.z).angle_to(Vector2(to.x,to.z))))
func a9():
	seeing()
	var gun=put(0,"turret",cell("turret"))
	tough(gun)
	var spot:=abeam(gun)
	var foe=tank(1,spot,"smoky",1,"hunter",(gun.at-spot).normalized())
	tough(foe)
	issue([foe],{"type":"hold"},false,1)
	foe.c.manual=true
	played(8.)
	ok("a9: the turret shoots at the one abeam of it",foe.body.hp<foe.body.max_hp and off_barrel(gun,foe)<12.,"%d degrees off"%roundi(off_barrel(gun,foe)))
	for ready in [true,false]:          # a shell ready when the fitting ends, and one still being loaded
		if not ready:
			gun.job.level=1
			gun.body.set_level(1)
			played(3.)
		gun.job.cool=0. if ready else 1.5
		issue([gun],{"type":"upgrade","part":"gun"})
		var time:float=sim.traits.rule("turret").upgrade.time
		var waited:float=played(20.,func(): return gun.job.get("growing",0.)<=0.)
		var hp:float=foe.body.hp
		var first:float=played(6.,func(): return foe.body.hp<hp)
		var case:="the shell ready" if ready else "the shell loading"
		ok("a9: the turret hits after the fitting, "+case,foe.body.hp<hp,"fitted in %.2f s, hit %.2f s after"%[waited,first])
		ok("a9: and its barrel looks at the one it hits, "+case,off_barrel(gun,foe)<12.,"%d degrees off"%roundi(off_barrel(gun,foe)))

# Noted on the way (report 337): a turret kept the angle of its gun, radians, in job.yaw, where a building has its turn in
# degrees: a new turret with a turned house started from an angle of no meaning.
func yaw():
	seeing()
	for turn_ in [0.,90.,180.,270.]:
		var gun=put(0,"turret",cell("turret"),turn_)
		var before:Array=works.build.taken()
		var spot:=abeam(gun)
		var foe=tank(1,spot,"smoky",1,"hunter",(gun.at-spot).normalized())
		tough(foe)
		foe.c.manual=true
		var took:float=played(8.,func(): return foe.body.hp<foe.body.max_hp)
		ok("yaw: the first shell of a new turret leaves along the barrel that is seen",foe.body.hp<foe.body.max_hp and off_barrel(gun,foe)<12.,"house turned %d, hit after %.2f s, %d degrees off"%[int(turn_),took,roundi(off_barrel(gun,foe))])
		ok("yaw: the builder sees the same ground after the turret has aimed",str(before)==str(works.build.taken()))
		drop(foe)
		sim.hurt(gun,1e9)

# A10: on pause and under the results the effects of the match stand still.
func a10():
	seeing()
	var house_=put(0,"separator",cell("separator"))
	var t=tank(0,lane()[0])
	Shield.on(t.body,0)
	var shell=Shield.of(t.body)
	await create_timer(.2).timeout
	shell.pop()
	var glow=Overload.on(house_.body,1.)
	var told=[0.]
	house_.body.create_tween().tween_method(func(v): told[0]=v,0.,1.,.8)
	await process_frame
	await process_frame
	sim.paused=true
	sim.frame(DT)
	var gone:float=shell.gone
	var level:float=glow.level
	var at:float=told[0]
	await create_timer(1.).timeout
	ok("a10: the bursting shield waits",is_instance_valid(shell) and not shell.is_queued_for_deletion() and shell.gone==gone,"%.2f"%gone)
	ok("a10: the strain of the reactor waits",is_instance_valid(glow) and glow.level==level,"%.2f"%level)
	ok("a10: the slow cooling of the new walls waits",told[0]==at,"%.2f -> %.2f"%[at,told[0]])
	sim.paused=false
	sim.blind=true          # a match without a picture has no flames and tracks for a frame to move
	sim.frame(DT)
	await create_timer(1.).timeout
	ok("a10: and all of it goes on after",not is_instance_valid(shell) and told[0]==1.,"%.2f"%told[0])

# A11: the headquarters goes back to the map as it was, without the strain of the reactor.
func a11():
	seeing()
	var body=hq(0).body
	Overload.on(body,1.)
	body.set_meta("driven","hot")
	await over()
	ok("a11: no strain is left on the house of the map",is_instance_valid(body) and Overload.of(body)==null and not body.has_meta("driven"))
	again()

# A16: the flash of a turret does not hang over its ruin.
func a16():
	seeing()
	var gun=put(0,"turret",cell("turret"))
	gun.body.shoot()
	gun.body.advance(DT)
	ok("a16: there is a flash",gun.body.blast.visible_instance_count>0 and gun.body.glare.visible)
	var body=gun.body
	sim.hurt(gun,1e9)
	ok("a16: it goes with the turret",body.blast.visible_instance_count==0 and not body.glare.visible,"%d, light %s"%[body.blast.visible_instance_count,body.glare.visible])

# A17: the card of a foreign headquarters shows the level it stands on.
func a17():
	for level_ in [2,3]:
		hq(1).body.set_tier(level_)
		var d:Dictionary=s.ui.unit(hq(1))
		var card:Dictionary=preload("res://rts/ui/feed.gd").card({"selected":[d],"player":0,"friends":[],"own":false})
		ok("a17: the headquarters of T%d by its sign"%level_,card.icon=="hq%d"%level_,str(card.icon))

# A18: no "choose a perk" once the choice has been made.
func a18():
	works.tech.free=false
	var lab=put(0,"laboratory",cell("laboratory"))
	var said=[]
	works.tech.event.connect(func(team,what,id): if team==0 and what=="unlocked": said.append(id))
	var half=func(of:String)->String:
		for k in works.tech.book: if works.tech.book[k].kind=="perk" and works.tech.book[k].of==of: return k
		return ""
	works.tech.sides[0].best["smoky"]=2
	var why:String=works.tech.order_study(lab,half.call("smoky"))
	works.tech.since_=0.
	works.tech.tick(1.1)
	ok("a18: the half is ordered",why=="",why)
	ok("a18: and no one asks to choose it",not said.any(func(id): return works.tech.book[id].of=="smoky"),str(said))
	works.tech.sides[0].best["railgun"]=2
	works.tech.sides[0].open["railgun"]=true
	works.tech.tick(1.1)
	ok("a18: the other pair is still told of",said.any(func(id): return works.tech.book[id].of=="railgun"),str(said))
