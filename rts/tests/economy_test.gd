extends "res://rts/tests/kit.gd"
# Headless check of the economy: auto/run.ps1 check_economy [part,part]
var arena=Vector2.ZERO

const ALL=["books","refusals","building","cancel","energy","tiers","factory","workers","guns","priority","levels","victory","deposits","endless","fire","keys"]

func _initialize(): go.call_deferred()

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=ALL
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		open("duel" if name in ["books","building","keys"] else "bare")
		if arena==Vector2.ZERO: find_arena()
		await call("test_"+name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

func find_arena():
	var best=-INF
	var map=world.map
	for x in range(-70,71,2):
		for z in range(-70,71,2):
			var p=Vector2(x,z)
			var h=map.height_at(p)
			if h<0. or h>1.: continue
			var room=INF
			for dx in range(-18,19,3):
				for dz in [-8.,-4.,0.,4.,8.]:
					var q=p+Vector2(dx,dz)
					room=minf(room,sim.field.space(q) if absf(map.height_at(q)-h)<.3 else 0.)
					if room<=best: break
			if room>best:
				best=room
				arena=p
	print("arena ",arena," room ",snappedf(best,.1))

func tank(team:int,at:Vector2,gun:="smoky",hull:="hunter",level:=3,tough:=true):
	var u=sim.spawn_tank(team,[hull,gun,level,level],at,Vector2.RIGHT if team==0 else Vector2.LEFT)
	if tough:
		u.body.max_hp=100000.
		u.body.hp=100000.
		u.seen_hp=100000.
	return u
func harvester(at:Vector2,team:=0): return sim.spawn_worker(team,"harvester",at,Vector2.RIGHT)
func builder(at:Vector2,team:=0): return sim.spawn_worker(team,"builder",at,Vector2.RIGHT)

func books(title:String):
	for team in 2:
		var p=purse(team)
		ok("%s: money of side %d balances to a hundredth"%[title,team],absf(p.minerals-p.balance())<.01,"%.3f in the purse, %.3f by the books"%[p.minerals,p.balance()])
		ok("%s: raw material of side %d balances"%[title,team],absf(works.raw_balance(team))<.01,"%.3f astray of %.1f mined"%[works.raw_balance(team),p.mined])

# ---------- parts ----------
func test_books():
	var p=purse()
	ok("start: 150 minerals, energy of a tank and three workers",p.minerals==150. and p.used()==5 and p.supply()==20,"%.0f, %d of %d"%[p.minerals,p.used(),p.supply()])
	var b=of("builder")[0]
	var h=of("harvester")
	run(70.)
	ok("harvesters feed the headquarters at half price without a separator",p.handed>0. and p.converted==0. and absf(p.income-p.handed*.5)<.01,"hand %.0f, money %.1f"%[p.handed,p.income])
	books("by hand")
	issue([b],{"type":"build","what":"powerplant","cell":cell("powerplant")})
	issue([b],{"type":"build","what":"separator","cell":cell("separator")},true)
	run(120.,func(): return of("separator").any(func(u): return u.progress>=1.))
	run(90.)
	ok("separator turns raw into minerals and elements",p.converted>0. and p.elements>0. and absf(p.elements-floorf(p.converted/15.))<=1.,"raw %.0f, elements %.0f"%[p.converted,p.elements])
	var gate=put(0,"factory",cell("factory"))
	issue([gate],{"type":"train","what":"harvester"})
	issue([gate],{"type":"train","what":"harvester"})
	run(3.)
	issue([gate],{"type":"cancel"})
	run(20.)
	books("after a building, a separator and orders")
	# a harvester and a separator that die take their raw with them, and the books say so
	run(60.,func(): return of("harvester").any(func(u): return u.job.load>0.))
	for u in of("harvester"): if u.job.load>0.: sim.hurt(u,1e6)
	for u in of("separator"): sim.hurt(u,1e6)
	run(5.)
	books("after losses")

func test_refusals():
	rich()
	var build=works.build
	var far=build.cell_of(hq().at)
	ok("second headquarters",build.can_build(0,"hq",far)=="Второй штаб строить нельзя")
	ok("unknown building",build.can_build(0,"tower",far)=="Такого здания нет")
	ok("off the map",build.can_build(0,"factory",Vector2i(-3,2))=="За краем карты",build.can_build(0,"factory",Vector2i(-3,2)))
	var away=build.can_build(0,"powerplant",build.cell_of(hq().at+Vector2(60,0)))
	ok("away from the own floor and builders",away=="Только у своей земли или рядом со строителем",away)
	# the scan below is about the ground itself: the whole map is as if it were the own
	var zone=sim.traits.rule("build_zone")
	zone.on=false
	var seen={}
	var map=world.map
	for x in range(1,map.cells.x-2):
		for y in range(1,map.cells.y-2):
			var r=build.can_build(0,"factory",Vector2i(x,y),-1.,false)
			if not seen.has(r): seen[r]=Vector2i(x,y)
	# trees and rocks may hide behind another reason in a big footprint, the small one finds them
	for x in range(1,map.cells.x-2):
		for y in range(1,map.cells.y-2):
			var r=build.can_build(0,"powerplant",Vector2i(x,y),-1.,false)
			if not seen.has(r): seen[r]=Vector2i(x,y)
	print("  reasons on the map: ",seen.keys())
	for want in ["Здесь залежь","Мешают деревья","Нельзя на воде","Нужна ровная площадка, тут склон","Нужна свободная клетка до соседнего здания","Это место перед воротами",""]:
		ok("cell scan: %s"%(want if want else "there is room to build"),seen.has(want))
	ok("cell scan: rocks, bridge or rim refused with words",["Здесь скалы","Нельзя на мосту","Сюда не подъехать: склон или край"].any(func(k): return seen.has(k)))
	zone.on=true
	sim.explored=func(_team,_p): return false
	var c=cell("powerplant")
	sim.explored=Callable()
	c=cell("powerplant")
	sim.explored=func(_team,_p): return false
	ok("land not explored yet",build.can_build(0,"powerplant",c)=="Эта земля ещё не разведана")
	sim.explored=Callable()
	# a gate turned into a neighbour
	var plant=put(0,"powerplant",c)
	var beside=Vector2i(-999,0)
	for step in [Vector2i(3,0),Vector2i(-3,0),Vector2i(0,3),Vector2i(0,-3)]:
		if build.can_build(0,"factory",c+step,-1.,false)=="":
			beside=step
			break
	ok("a free place near the first building",beside.x!=-999)
	if beside.x!=-999:
		var towards=Vector2(-beside).normalized()
		var yaw=fposmod(rad_to_deg(atan2(towards.x,towards.y)),360.)
		var r=build.can_build(0,"factory",c+beside,yaw,false)
		ok("gates cannot open into a neighbour",r.begins_with("Воротам некуда открыться"),r)
		ok("another side of the same place will do",build.can_build(0,"factory",c+beside,-1.,false)=="")
	# wall to wall: on every side refused, and where the ground is good for exactly this reason
	var close_=[Vector2i(2,0),Vector2i(-2,0),Vector2i(0,2),Vector2i(0,-2)].map(func(q): return build.can_build(0,"powerplant",c+q,-1.,false))
	ok("one free cell between buildings",not "" in close_ and "Нужна свободная клетка до соседнего здания" in close_,str(close_))
	var p=purse()
	var free=cell("factory")
	var money=p.minerals
	p.spent+=money-38.
	p.minerals=38.
	ok("not enough money, said in figures",build.can_build(0,"factory",free)=="Не хватает 12 минералов",build.can_build(0,"factory",free))
	# the order itself goes another way through the code (orders.gd, place): its words have to be those of the button
	var hand=builder(build.centre(free)+Vector2(14,0))
	var order=func(cell_:Vector2i)->Dictionary: return issue([hand],{"type":"build","what":"factory","cell":cell_})
	var poor=order.call(free)
	p.earn(1000.)
	p.reserve("test",p.spare())
	var r=build.can_build(0,"factory",free)
	ok("no energy, said in words",r.begins_with("Нет энергии: нужно 8, свободно 0"),r)
	ok("a power plant needs no energy",build.can_build(0,"powerplant",cell("powerplant"))=="")
	var dark=order.call(free)
	p.release("test")
	ok("the refusal of the order is the same text",poor.done.is_empty() and poor.reason=="Не хватает 12 минералов" and dark.done.is_empty() and dark.reason==r,"%s | %s"%[poor.reason,dark.reason])
	ok("and a refused order builds and costs nothing",build.plans.is_empty() and hand.order.type!="build")

func test_building():
	rich()
	var p=purse()
	var b=of("builder")[0]
	var a=cell("powerplant")
	var r=issue([b],{"type":"build","what":"powerplant","cell":a})
	var money=p.minerals
	ok("ordered: paid at once, nothing stands yet",r.done==[b] and works.build.plans.size()==1 and of("powerplant").is_empty(),r.reason)
	var c=cell("separator")
	r=issue([b],{"type":"build","what":"separator","cell":c},true)
	ok("Shift: a second building waits in the queue",r.done==[b] and b.queue.size()==1 and works.build.plans.size()==2 and p.minerals==money-40.,r.reason)
	ok("the place of an ordered building is taken",works.build.can_build(0,"powerplant",a,-1.,false)!="")
	var first=[0.]
	var t=run(150.,func():
		if first[0]==0. and of("powerplant").any(func(u): return u.progress>=1.): first[0]=sim.clock
		return of("separator").any(func(u): return u.progress>=1.))
	ok("both built one after the other",first[0]>0. and of("separator").size()==1 and of("separator")[0].progress>=1.,"plant at %.0f s, separator at %.0f s"%[first[0],sim.clock])
	ok("supply grows with the plant",p.supply()==40 and p.plants==1,str(p.supply()))
	var plant=of("powerplant")[0]
	ok("a finished building blocks the way",sim.field.space(plant.at)==0.)
	run(8.)
	ok("the builder stands free afterwards",b.idle() and not b.m.pinned,b.order.type)
	# the first builder is called away, the second one finishes
	var d=cell("powerplant")
	issue([b],{"type":"build","what":"powerplant","cell":d})
	run(60.,func(): return of("powerplant").any(func(u): return u.progress>.3 and u.progress<1.))
	var site=of("powerplant").filter(func(u): return u.progress<1.)
	ok("the site rises in parts",site.size()==1 and site[0].progress>.3,"")
	if site:
		var half=site[0]
		issue([b],{"type":"move","point":hq().at+Vector2(14,14)})
		var was=half.progress
		run(5.)
		ok("left alone it does not grow",half.progress==was)
		var second=builder(hq().at+Vector2(10,12))
		issue([second],{"type":"build","target":half})
		run(90.,func(): return half.progress>=1.)
		ok("another builder finishes it",half.progress>=1. and half.hp_left>=half.full*.99,"%.2f, %.0f hp"%[half.progress,half.hp_left])
	# something under the ghost drives away by itself
	var e=cell("powerplant")
	var at=works.build.centre(e)
	var w=of("tank")[0]
	issue([w],{"type":"move","point":at})
	run(30.,func(): return w.idle())
	issue([w],{"type":"hold"})
	var third=of("builder")[0]
	r=issue([third],{"type":"build","what":"powerplant","cell":e})
	run(60.,func(): return of("powerplant").any(func(u): return u.at==at))
	var box=works.build.rect_at(at,4.)
	ok("a tank under the ghost drives out and the walls go up",of("powerplant").any(func(u): return u.at==at) and not box.has_point(w.pos()),r.reason+" "+str(w.pos()-at))
	run(6.)
	ok("and takes its stance again",w.order.type=="hold",w.order.type)
	books("building")

func test_cancel():
	rich()
	var p=purse()
	var b=builder(hq().at+Vector2(8,14))
	var money=p.minerals
	issue([b],{"type":"build","what":"factory","cell":cell("factory")})
	ok("a factory is paid for when ordered",p.minerals==money-50.)
	issue([b],{"type":"stop"})
	run(.1)
	ok("called off before the start: all the money back",p.minerals==money and works.build.plans.is_empty() and p.used()==1,"%.1f of %.1f, energy %d"%[p.minerals,money,p.used()])
	issue([b],{"type":"build","what":"factory","cell":cell("factory")})
	run(60.,func(): return of("factory").size()>0 and of("factory")[0].progress>.2)
	var site=of("factory")[0]
	var mid=site.at
	var r=issue([site],{"type":"cancel"})
	ok("a started site is cancelled for three quarters",r.done==[site] and absf(p.minerals-(money-50.+37.5))<.01 and of("factory").is_empty(),"%.1f %s"%[p.minerals-money,r.reason])
	run(.2)
	ok("its ground is free again, energy too",sim.field.space(mid)>2. and p.used()==1 and b.idle(),"space %.1f"%sim.field.space(mid))
	p.plants=2
	var f=put(0,"factory",cell("factory"))
	money=p.minerals
	for i in 3: issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	ok("three tanks ordered, energy taken at once",f.job.queue.size()==3 and p.minerals==money-33. and p.used()==1+8+6,str(p.used()))
	run(2.)
	issue([f],{"type":"cancel"})
	ok("a waiting one comes back whole",p.minerals==money-22.,str(money-p.minerals))
	issue([f],{"type":"cancel"})
	issue([f],{"type":"cancel"})
	ok("the one being made comes back for three quarters",absf(p.minerals-(money-11.+8.25))<.01 and f.job.queue.is_empty() and f.job.mover==null and p.used()==9,"%.2f"%(money-p.minerals))
	for i in 6: r=issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	ok("the queue holds five",f.job.queue.size()==5 and r.reason=="Очередь завода полна",r.reason)
	money=p.minerals
	issue([hq()],{"type":"research"})
	issue([hq()],{"type":"cancel"})
	ok("research cancelled for three quarters",absf(p.minerals-(money-25.))<.01 and works.research[0]==null,"%.2f"%(money-p.minerals))
	# two factories picked together: one order taken back is one order, of the one whose queue is on the screen
	var f2=put(0,"factory",cell("factory"))
	p.tier=3
	p.plants=9
	while f.job.queue.size()>2: issue([f],{"type":"cancel"})
	for i in 2: issue([f2],{"type":"produce","hull":"wasp","gun":"smoky"})
	s.selection.set_units([f,f2])
	var shown=s.selection.active()[-1]
	var other=f if shown==f2 else f2
	s.controls.command("cancel_queue_1")
	ok("a click on the queue takes one order of the shown factory",shown.job.queue.size()==1 and other.job.queue.size()==2,"%d and %d"%[shown.job.queue.size(),other.job.queue.size()])
	s.controls.command("cancel_order")
	s.controls.command("cancel_order")
	ok("the cross: the shown one first, then the other, one at a time",shown.job.queue.is_empty() and other.job.queue.size()==1,"%d and %d"%[shown.job.queue.size(),other.job.queue.size()])
	books("cancel")

func test_energy():
	rich()
	var p=purse()
	var plant=put(0,"powerplant",cell("powerplant"))
	var sep=put(0,"separator",cell("separator"))
	var f=put(0,"factory",cell("factory"))
	ok("40 supplied, 16 taken",p.supply()==40 and p.used()==16,"%d of %d"%[p.used(),p.supply()])
	var tanks=[]
	for i in 6: tanks.append(tank(0,arena+Vector2(-12+i*5,0),"smoky","mammoth",0,false))
	ok("tanks of the start take energy by hull",p.used()==16+24,str(p.used()))
	var r=issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	ok("nothing new without energy",r.done.is_empty() and r.reason.begins_with("Нет энергии"),r.reason)
	for u in tanks.slice(2): sim.hurt(u,1.)
	for u in tanks.slice(2):
		u.body.alive=false
		u.body.hp=0.
	run(.5)
	ok("dead tanks give their energy back",p.used()==16+8,str(p.used()))
	sep.job.store=300.
	run(7.)
	var made=p.converted
	ok("with energy the separator works",made>0.)
	issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	run(3.)
	sim.hurt(plant,1e6)
	ok("the plant is lost: deficit",p.supply()==20 and p.used()>20 and p.deficit(),"%d of %d"%[p.used(),p.supply()])
	made=p.converted
	var left=f.job.left
	var from:Vector2=tanks[0].pos()
	issue([tanks[0]],{"type":"move","point":from+Vector2(0,6)})
	run(15.)
	ok("separator and factory stand still",p.converted==made and f.job.left==left and f.job.queue.size()==1,"%.0f %.1f"%[p.converted-made,left-f.job.left])
	ok("tanks work on",tanks[0].pos().distance_to(from)>3.)
	ok("a power plant can still be ordered",works.build.can_build(0,"powerplant",cell("powerplant"))=="")
	var h=harvester(hq().at+hq().get_meta("front")*14.)
	h.job.load=80.
	issue([h],{"type":"return_cargo"})
	var hand=p.handed
	run(60.,func(): return p.handed>hand)
	ok("in a deficit the headquarters takes the raw",p.handed==hand+80.,str(p.handed-hand))
	works.produce.lost_builder.clear()
	ok("no builder and no energy: one builder may still be ordered",works.produce.can_worker(0,"builder",f)=="",works.produce.can_worker(0,"builder",f))
	ok("a second harvester may not",works.produce.can_worker(0,"harvester",f).begins_with("Нет энергии"))
	issue([f],{"type":"train","what":"builder"})
	run(12.)
	var b=of("builder")
	ok("the builder comes out",b.size()==1)
	if b:
		issue(b,{"type":"build","what":"powerplant","cell":cell("powerplant")})
		run(90.,func(): return not p.deficit())
		ok("the new plant ends the deficit",not p.deficit() and p.supply()==40,"%d of %d"%[p.used(),p.supply()])
		run(20.)
		ok("factory and separator go on",p.converted>made and works.stats[0].tanks==1,"raw %.0f, tanks %d"%[p.converted-made,works.stats[0].tanks])
	for i in 6: put(0,"powerplant",cell("powerplant")) if cell("powerplant").x>-999 else null
	ok("supply stops at the ceiling of the level",p.supply()==65 and p.cap()==65,"%d, plants %d"%[p.supply(),p.plants])

func test_tiers():
	var p=purse()
	p.plants=10
	var f=put(0,"factory",cell("factory"))
	p.plants=10
	p.earn(1000.)
	var r=works.produce.can_tank(0,"hunter","smoky",f)
	ok("T2 hull is closed on T1",r=="Нужен T2",r)
	ok("T3 gun is closed on T1",works.produce.can_tank(0,"wasp","vulcan",f)=="Нужен T3")
	var r2:Dictionary=sim.econ.tier.research["2"]
	var asked:int=int(r2.elements)
	var long_:float=float(r2.time)
	ok("research asks for elements",works.produce.can_research(0).begins_with("Не хватает %d элементов"%asked),works.produce.can_research(0))
	p.elements=asked+45.
	var money=p.minerals
	issue([hq()],{"type":"research"})
	ok("T2: its elements and 100 minerals",p.elements==45. and p.minerals==money-100. and works.research[0].tier==2)
	ok("one research at a time",works.produce.can_research(0)=="Уже изучается")
	var t=run(long_+15.,func(): return p.tier==2)
	ok("T2 after its time, ceiling 110",p.tier==2 and absf(t-long_)<.2 and p.cap()==110,"%.1f s"%t)
	ok("T2 opens its hulls and guns",works.produce.can_tank(0,"hunter","isida",f)=="" and works.produce.can_tank(0,"titan","smoky",f)=="Нужен T3")
	issue([hq()],{"type":"research"})
	t=run(80.,func(): return p.tier==3)
	ok("T3 after 75 s, 40 elements, ceiling 180",p.tier==3 and absf(t-75.)<.2 and p.elements==5. and p.cap()==180,"%.1f s, %.0f"%[t,p.elements])
	ok("T3 opens everything",works.produce.can_tank(0,"mammoth","vulcan",f)=="")
	ok("nothing left to study",works.produce.can_research(0)=="Всё изучено")

func test_factory():
	var p=purse()
	p.plants=10
	rich()
	var f=put(0,"factory",cell("factory"))
	p.plants=10
	var front=works.build.front(f.job.yaw)
	var spot=sim.field.settle(f.at+front*22.,2.)
	issue([f],{"type":"rally","point":spot})
	for tier in [1,2,3]:
		p.tier=tier
		var hull=["wasp","viking","titan"][tier-1]
		var gun=["railgun","twins","thunder"][tier-1]
		var money=p.minerals
		var price=p.tank_price(hull,gun)
		var before=of("tank").size()
		var r=issue([f],{"type":"produce","hull":hull,"gun":gun})
		var t=run(30.,func(): return of("tank").size()>before)
		var list=of("tank")
		var u=list[-1] if list.size()>before else null
		ok("T%d: %s + %s comes out, M0, price %d"%[tier,hull,gun,price],u!=null and u.body.hull_type==hull and u.body.turret_type==gun and u.body.hull_mod==0 and u.body.turret_mod==0 and p.minerals==money-price,"%.1f s %s"%[t,r.reason])
		if u:
			run(20.,func(): return u.idle())
			ok("and drives to the rally point",u.pos().distance_to(spot)<6.,"%.1f m"%u.pos().distance_to(spot))
			issue([u],{"type":"move","point":spot+Vector2(8+tier*4,0)})
			run(8.)
	# a harvester sent to a deposit straight from the headquarters
	var d=works.deposits.ranked(0)[0][1]
	issue([f],{"type":"rally","point":d.at})
	issue([f],{"type":"train","what":"harvester"})
	run(12.,func(): return of("harvester").size()>0)
	var h=of("harvester")
	ok("rally of the factory on a deposit: the new harvester digs there",h.size()==1 and h[0].order.type=="gather" and h[0].order.get("dep")==d,"")

# Only a factory makes workers; one line with the tanks; the way out when there is neither factory nor builder.
func test_workers():
	rich()
	var p=purse()
	p.plants=10
	var r=issue([hq()],{"type":"train","what":"harvester"})
	ok("the headquarters trains nobody",r.done.is_empty() and hq().job.queue.is_empty(),r.reason)
	ok("and says why",works.produce.can_worker(0,"harvester",hq())=="Рабочих собирает только завод")
	var f=put(0,"factory",cell("factory"))
	p.plants=10
	var crew=of("harvester").size()
	var money=p.minerals
	issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	issue([f],{"type":"train","what":"harvester"})
	ok("a tank and a harvester wait in one line, at the old price",f.job.queue.size()==2 and f.job.queue[1].kind=="harvester" and absf(money-p.minerals-p.tank_price("wasp","smoky")-30.)<.01,"%d"%f.job.queue.size())
	run(40.,func(): return works.stats[0].tanks==1)
	ok("the harvester waits for the tank",of("harvester").size()==crew and f.job.queue.size()==1)
	var t=run(20.,func(): return of("harvester").size()>crew)
	ok("and comes out of the factory after 8 s",of("harvester").size()==crew+1 and absf(t-8.)<.3 and of("harvester")[-1].pos().distance_to(f.at)<14.,"%.1f s"%t)
	for i in 5: issue([f],{"type":"train","what":"harvester"})
	ok("five in the line, no more",f.job.queue.size()==5 and works.produce.can_worker(0,"harvester",f)=="Очередь завода полна",works.produce.can_worker(0,"harvester",f))
	run(2.)
	money=p.minerals
	issue([f],{"type":"cancel"},false)
	ok("a waiting worker is paid back in full",absf(p.minerals-money-30.)<.01,"%.1f"%(p.minerals-money))
	while not f.job.queue.is_empty(): works.produce.cancel(f)
	# the last builder goes first, whatever is being assembled
	for u in of("builder"): sim.hurt(u,1e6)
	works.produce.lost_builder.clear()      # the pause after a loss has its own check (check_rules2)
	issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	run(4.)
	issue([f],{"type":"train","what":"builder"})
	ok("the only builder jumps the line",f.job.queue[0].get("kind","")=="builder" and f.job.queue.size()==2 and f.job.mover==null)
	t=run(20.,func(): return of("builder").size()==1)
	ok("and is out after 8 s",of("builder").size()==1 and absf(t-8.)<.3,"%.1f s"%t)
	run(20.)
	ok("the tank follows",works.stats[0].tanks==2,str(works.stats[0].tanks))
	# the way out: no factory, no builder
	works.produce.rescue=true
	for u in of("builder"): sim.hurt(u,1e6)
	run(1.)
	ok("with a factory the headquarters stays out of it",hq().job.queue.is_empty())
	sim.hurt(f,1e9)
	p.pay(p.minerals)
	run(1.)
	ok("no factory and no builder: the headquarters assembles one for nothing",hq().job.queue.size()==1 and hq().job.queue[0].cost==0. and p.minerals<1.,"%d in the queue"%hq().job.queue.size())
	ok("it cannot be cancelled",works.produce.cancel(hq())!="" and hq().job.queue.size()==1)
	t=run(40.,func(): return of("builder").size()==1)
	ok("after 30 s the builder is there",of("builder").size()==1 and absf(t-29.)<.5,"%.1f s after the first second"%t)
	for u in of("builder"): sim.hurt(u,1e6)
	run(2.)
	ok("only once a match",hq().job.queue.is_empty())
	works.produce.rescue=false
	books("workers")

# Every one of the ten guns brings down a building and a worker.
func test_guns():
	var guns=["smoky","railgun","flamethrower","freeze","thunder","isida","twins","ricochet","shotgun","vulcan"]
	var at=works.build.cell_of(arena+Vector2(10,0))
	for gun in guns:
		var plant=put(1,"powerplant",at)
		var t=tank(0,plant.at+Vector2(-18,0),gun,"hunter",3)
		var r=issue([t],{"type":"attack","target":plant})
		var long=run(240.,func(): return not plant.alive)
		ok("%s brings down a power plant"%gun,not plant.alive,"%.0f s, %.0f left %s"%[long,plant.hp_left,r.reason])
		run(.5)
		var h=harvester(plant.at+Vector2(2,1),1)
		h.job.auto=false
		issue([t],{"type":"attack","target":h})
		long=run(120.,func(): return not h.alive)
		ok("%s kills a harvester"%gun,not h.alive,"%.0f s, %.0f left"%[long,h.hp_left])
		t.body.alive=false
		t.body.hp=0.
		run(5.)

# Who shoots whom without orders: tanks first, then workers, then buildings.
func test_priority():
	var at=works.build.cell_of(arena+Vector2(9,0))
	var plant=put(1,"powerplant",at)
	var h=harvester(plant.at+Vector2(-8,7),1)
	h.job.auto=false
	var e=tank(1,plant.at+Vector2(-10,-2),"smoky","hunter",0)
	sim.drill.start(e,{"type":"hold"})
	var t=tank(0,plant.at+Vector2(-21,0),"smoky","hunter",3)
	var got=[0.,0.,0.]
	run(8.)
	got=[100000.-e.body.hp,h.full-h.hp_left,plant.full-plant.hp_left]
	ok("with an enemy tank in view it gets the fire",got[0]>0. and got[1]==0. and got[2]==0.,str(got))
	e.body.alive=false
	e.body.hp=0.
	run(3.)
	ok("then the worker, not the building",h.full-h.hp_left>0. and plant.hp_left==plant.full,"worker %.0f, building %.0f"%[h.full-h.hp_left,plant.full-plant.hp_left])
	run(60.,func(): return not h.alive)
	run(6.)
	ok("then the building",plant.hp_left<plant.full,str(plant.hp_left))
	var away=tank(0,arena+Vector2(-18,6),"smoky","wasp",3)
	issue([away],{"type":"attack_move","point":arena+Vector2(18,6)})
	run(60.,func(): return not plant.alive or away.idle())
	ok("attack-move stops at a building and takes it down",not plant.alive,"%.0f left"%plant.hp_left)

func test_levels():
	purse().tier=3      # M3 needs T3; the ceilings of the levels have their own check (check_rules2)
	var at=works.build.cell_of(arena+Vector2(10,0))
	var plant=put(1,"powerplant",at)
	var t=tank(0,plant.at+Vector2(-16,0),"smoky","wasp",0,false)
	issue([t],{"type":"attack","target":plant})
	run(20.)
	ok("damage to buildings counts half",absf(t.xp-(plant.full-plant.hp_left)*.5)<.01 and t.xp>0.,"%.1f of %.0f"%[t.xp,plant.full-plant.hp_left])
	issue([t],{"type":"stop"})
	var xp=t.xp
	var h=harvester(t.pos()+Vector2(6,6),1)
	h.job.auto=false
	issue([t],{"type":"attack","target":h})
	run(30.,func(): return not h.alive)
	ok("damage to workers counts double",absf(t.xp-xp-h.full*2.)<.01,"%.1f"%(t.xp-xp))
	xp=t.xp
	var e=tank(1,t.pos()+Vector2(-9,0),"smoky","hunter",0)
	sim.drill.start(e,{"type":"hold"})
	t.body.max_hp=100000.
	t.body.hp=100000.
	issue([t],{"type":"attack","target":e})
	run(10.)
	ok("damage to tanks counts once",absf(t.xp-xp-(100000.-e.body.hp))<.5 and t.xp>xp,"%.1f, %.1f"%[t.xp-xp,100000.-e.body.hp])
	issue([t],{"type":"stop"})
	e.body.alive=false
	e.body.hp=0.
	run(1.)
	ok("a threshold passed: may be upgraded",works.pending(t)>0,"xp %.0f"%t.xp)
	ok("no upgrade below the threshold",issue([tank(0,arena,"smoky","wasp",0,false)],{"type":"upgrade","part":"hull"}).reason=="Опыта пока мало")
	t.body.max_hp=sim.hulls.hulls.wasp.hp*sim.hulls.m_level_multipliers["0"].hp
	t.body.hp=t.body.max_hp*.5
	var numbers=[t.body.max_hp,t.m.top,t.body.damage,t.body.weapon_range]
	var model=t.body.turret_file+t.body.hull_file
	var meshes=t.body.meshes.size()
	var r=issue([t],{"type":"upgrade","part":"hull"})
	ok("hull M1 at once, same share of health",t.body.hull_mod==1 and t.body.max_hp>numbers[0] and t.m.top>numbers[1] and absf(t.body.hp/t.body.max_hp-.5)<.001,"%s hp %.0f/%.0f"%[r.reason,t.body.hp,t.body.max_hp])
	t.xp=100000.
	r=issue([t],{"type":"upgrade","part":"gun"})
	ok("gun M1: stronger",t.body.turret_mod==1 and t.body.damage>numbers[2],"%.1f to %.1f"%[numbers[2],t.body.damage])
	ok("the model is the new one, nothing doubled",t.body.meshes.size()==meshes,"%d, %d"%[meshes,t.body.meshes.size()])
	for i in 8:
		issue([t],{"type":"upgrade","part":"hull"})
		issue([t],{"type":"upgrade","part":"gun"})
	ok("M3 is the ceiling of both",t.body.hull_mod==3 and t.body.turret_mod==3 and works.pending(t)==0 and t.ups==6,"%d %d %d"%[t.body.hull_mod,t.body.turret_mod,t.ups])
	var k=sim.spawn_tank(1,["wasp","smoky",0,0],arena+Vector2(8,4),Vector2.LEFT)
	issue([t],{"type":"attack","target":k})
	run(30.,func(): return not k.alive)
	ok("the upgraded tank fights on",not k.alive)

func test_victory():
	# the rule for any number of sides: the last one with a headquarters wins
	ok("several sides left: no winner yet",sim.last_standing([false,true,false,false])==-1)
	ok("one side left wins",sim.last_standing([true,true,false,true])==2 and sim.last_standing([false,true])==0)
	ok("the sides come from the config",sim.bases.size()==sim.sides.size() and sim.color(0)==1 and sim.color(1)==3 and sim.hostile(0,1) and not sim.hostile(1,1))
	var base=hq(1)
	var t=tank(0,base.at+base.get_meta("front")*16.,"smoky","hunter",3)
	base.hp_left=60.
	var won=[-1]
	sim.over.connect(func(w): won[0]=w)
	issue([t],{"type":"attack","target":base})
	run(60.,func(): return sim.winner>=0)
	ok("the headquarters down: victory",sim.winner==0 and won[0]==0 and not base.alive,str(sim.winner))
	var clock=sim.clock
	run(3.)
	ok("the match stands still",sim.clock==clock)
	ok("the fallen side takes no orders",sim.defeated(1) and issue(of("builder",1)+of("tank",1)+[t],{"type":"stop"},false,1).done.is_empty())
	s.ui.refresh()
	var text=s.ui.line()
	ok("summary on the screen",text.begins_with("ПОБЕДА") and text.contains("добыто") and text.contains("урон"),text)

func test_deposits():
	var deposits=works.deposits
	var order=deposits.ranked(0)
	ok("the own choice goes by the road from the base",order.size()>20 and order[0][0]<order[1][0]+.001,str(order.size()))
	var h=harvester(hq().at+hq().get_meta("front")*14.)
	issue([h],{"type":"gather"})
	run(1.)
	var d=h.job.dep
	ok("the nearest one, never the endless while others last",d!=null and not d.endless and d==deposits.choose(h)[0] if d else false)
	var mid:Vector2=d.at
	var room=sim.field.space(mid)
	var far=Vector2(100,100)
	var far_room=sim.field.space(world.map.pt([10,10]))
	deposits.take(d,1e6)
	run(1.)          # the ground opens piece by piece, a piece a step (blocks.gd)
	ok("the deposit is gone and its ground opens within a second",d.dead and d.o.gone and sim.field.space(mid)>room+1.,"%.1f to %.1f"%[room,sim.field.space(mid)])
	ok("only around it",sim.field.space(world.map.pt([10,10]))==far_room)
	var line=sim.field.route(mid+Vector2(12,0),mid)
	ok("a path leads over the freed place",line.size()>0 and line[-1].distance_to(mid)<3.,str(line.size()))
	run(1.)
	ok("gone on the way: the next one is taken",h.job.dep!=null and h.job.dep!=d,h.job.state)
	var w=works.costs.get("deposit",0.)
	ok("freeing the ground takes under 30 ms",w>0. and w<30.,"%.1f ms"%w)
	var tiny=null
	for pair in deposits.ranked(0):
		if pair[1].klass=="tiny":
			tiny=pair[1]
			break
	tiny.full=float(sim.econ.stock.tiny)      # the one at a base holds its share of economy.home_stock
	tiny.left=tiny.full
	var had:float=h.job.load
	var mined_:float=purse().mined
	var stock:float=tiny.left
	issue([h],{"type":"gather","point":tiny.at})
	ok("the order by hand names the deposit",h.order.dep==tiny)
	var trips=[0,had]
	var t=run(240.,func(): return tiny.dead,func(_dt):
		if h.job.load<trips[1]-1.: trips[0]+=1
		trips[1]=h.job.load)
	# the last load is still in the box when the place runs out
	var loads=ceili((had+stock)/float(sim.econ.cargo)-.001)
	ok("240 units run out, not one more and not one less",tiny.dead and stock==240. and absf(purse().mined-mined_-240.)<.01,"%.0f s, mined %.2f"%[t,purse().mined-mined_])
	ok("in as many loads as the box is big",trips[0]+1==loads,"%d loads, %d wanted, %.0f in the box before"%[trips[0]+1,loads,had])
	run(60.,func(): return h.job.state in ["to ore","dig"] and h.job.dep!=null and not h.job.dep.dead)
	ok("then it goes on by itself",h.order.type=="gather" and h.job.dep!=null and not h.job.dep.dead,h.order.type)
	books("deposits")

func test_endless():
	var h=harvester(hq().at+hq().get_meta("front")*14.)
	var e=works.deposits.list.filter(func(d): return d.endless)
	ok("the map has an endless deposit",e.size()>0)
	if e.is_empty(): return
	e.sort_custom(func(a,b): return a.at.distance_to(h.pos())<b.at.distance_to(h.pos()))
	var d=e[0]
	var r=issue([h],{"type":"gather","point":d.at})
	ok("it may be ordered by hand",r.done==[h] and h.order.dep==d,r.reason)
	var most=[0.]
	var t=run(200.,func(): return purse().handed>0.,func(_dt): most[0]=maxf(most[0],h.job.load))
	ok("a trip brings double",absf(most[0]-160.)<.1 and absf(purse().handed-160.)<.1,"%.0f s, load %.0f, delivered %.0f"%[t,most[0],purse().handed])
	ok("it never runs out",not d.dead)
	run(30.)
	ok("and the harvester goes back to it",h.order.get("dep")==d)
	books("endless")

func test_fire():
	var front=hq().get_meta("front")
	var h=harvester(hq().at+front*14.)
	# the near deposits are gone: the one it chooses itself lies far enough for the flight to show
	for q in works.deposits.ranked(0).filter(func(q): return q[1].at.distance_to(hq().at)<32. and not q[1].endless): works.deposits.take(q[1],1e6)
	works.blocks.flush()
	issue([h],{"type":"gather"})
	run(80.,func(): return h.job.state=="dig" and h.job.brave<=0.)      # a fresh order by hand holds it for a while
	var far:float=h.pos().distance_to(hq().at)
	ok("digging away from the base",h.job.state=="dig",h.job.state)
	sim.hurt(h,20.)
	run(.2)
	ok("shot at: drops the work and runs",h.job.state=="flee" and not h.m.pinned,h.job.state)
	run(12.,func(): return h.pos().distance_to(hq().at)<15.)
	ok("towards the base",h.pos().distance_to(hq().at)<minf(far,20.),"%.0f from %.0f"%[h.pos().distance_to(hq().at),far])
	run(20.,func(): return h.job.state!="flee")
	ok("calm again: back to work",h.job.state!="flee" and h.order.type=="gather",h.job.state)
	run(3.)
	var d=works.deposits.ranked(0)[2][1]
	sim.hurt(h,10.)
	run(.2)
	issue([h],{"type":"gather","point":d.at})
	sim.hurt(h,10.)
	run(.5)
	ok("an order by hand holds under fire",h.job.state!="flee" and h.order.get("dep")==d,h.job.state)
	issue([h],{"type":"move","point":hq().at+front*30.})
	sim.hurt(h,10.)
	run(.5)
	ok("a drive is not interrupted either",h.order.type=="move",h.order.type)
	run(30.,func(): return h.idle())
	run(10.)
	ok("after a drive it stays where it was told",h.idle(),h.order.type)

# The whole match by keys and mouse.
func test_keys():
	var b=of("builder")[0]
	rich()
	s.cam.look_at_point(b.pos(),true)
	click(screen_of(b))
	key("B")
	key("E")
	ok("B, E: the plant is under the cursor",s.controls.mode=="place" and s.controls.place_type=="powerplant")
	var c=cell("powerplant")
	var at=works.build.centre(c)
	s.cam.look_at_point(at,true)
	click(screen_at(at))
	ok("a click orders it",works.build.plans.size()==1 and s.controls.mode=="",s.ui.message)
	key("B")
	key("F")
	var turned=s.controls.ghost(screen_at(at)).get("yaw",-1.)
	key("R")
	ok("R turns the gate",s.controls.turned>=0.,str(s.controls.turned))
	key("R")
	# far from the own floor and every builder: there is nothing near it to move the ghost to either
	var bad=hq().at+hq().get_meta("front")*90.
	s.cam.look_at_point(bad,true)
	click(screen_at(bad))
	ok("a bad place: refused with words, the ghost stays",s.controls.mode=="place" and s.ui.message!="",s.ui.message)
	key("Escape")
	ok("Esc puts it away",s.controls.mode=="")
	run(60.,func(): return of("powerplant").any(func(u): return u.progress>=1.))
	var f=put(0,"factory",cell("factory"))
	s.cam.look_at_point(f.at,true)
	click(screen_of(f))
	ok("the factory is selected",s.selection.picked==[f],str(s.selection.picked.map(func(u): return u.kind)))
	key("Q")
	key("A")
	ok("Q and A choose the hull and the gun",s.controls.kit=={"hull":"wasp","gun":"smoky"})
	key("W")
	key("S")
	ok("W and S another",s.controls.kit=={"hull":"hornet","gun":"railgun"})
	key("Enter")
	ok("Enter orders it",f.job.queue.size()==1 and f.job.queue[0].hull=="hornet")
	# Esc closes and never takes an order back; for that there is the cross
	key("Escape")
	ok("Esc closes the plate, the order stands",f.job.queue.size()==1 and s.selection.picked.is_empty(),"%d in the line, %d picked"%[f.job.queue.size(),s.selection.picked.size()])
	key("Escape")
	ok("once more: still there",f.job.queue.size()==1)
	s.selection.set_units([f])
	s.controls.command("cancel_order")
	ok("the cross takes it back",f.job.queue.is_empty())
	var going=works.raise_building(0,"separator",works.build.centre(cell("separator")),0.,40.)
	going.progress=.4
	s.selection.set_units([going])
	key("Escape")
	ok("Esc on a site: the site stands",going.alive and s.selection.picked.is_empty())
	sim.forget(going)
	rich()
	s.selection.set_units([hq()])
	s.controls.command("research")
	key("Escape")
	ok("Esc on the headquarters: the study of the tier goes on",works.research[0]!=null and s.selection.picked.is_empty(),str(works.research[0]))
	s.selection.set_units([hq()])
	s.controls.command("cancel_order")
	s.selection.set_units([f])
	purse().plants=4
	key("Enter",false,true)
	ok("Shift+Enter: five",f.job.queue.size()==5,str(f.job.queue.size()))
	s.ui.refresh()
	var text=s.ui.line()
	ok("the text screen shows the queue, prices and reasons",text.contains("Очередь:") and text.contains("Q Рейдер 6") and text.contains("нужен t2") and text.contains("энергия"),text)
	key("V",false,true)
	click(screen_at(f.at+Vector2(0,14)))
	ok("Shift+V sets the rally point",f.job.rally.is_finite(),str(f.job.rally))
	for i in 2: s.controls.command("cancel_order")
	key("C",false,true)
	key("B",false,true)
	ok("factory: Shift+C a harvester, Shift+B a builder, after the tanks in one line",f.job.queue.size()==5 and f.job.queue.slice(3).map(func(q): return q.get("kind",""))==["harvester","builder"],str(f.job.queue.map(func(q): return q.get("kind","tank"))))
	s.cam.look_at_point(hq().at,true)
	click(screen_of(hq())+Vector2(0,-20))
	key("C")
	key("B")
	ok("headquarters trains nobody",hq().job.queue.is_empty(),str(hq().job.queue.size()))
	key("T")
	ok("T studies T2",works.research[0]!=null)
	var t=of("tank")[0]
	t.xp=300.
	s.cam.look_at_point(t.pos(),true)
	click(screen_of(t))
	run(.2)
	key("Z")
	ok("Z upgrades the hull of the selected tank",t.body.hull_mod==1,str(t.body.hull_mod))
	var h=of("harvester")[0]
	s.cam.look_at_point(h.pos(),true)
	click(screen_of(h))
	var d=works.deposits.ranked(0)[1][1]
	s.cam.look_at_point(d.at,true)
	click(screen_at(d.at),MOUSE_BUTTON_RIGHT)
	ok("right click on a deposit: dig it",h.order.type=="gather" and h.order.dep==d,h.order.type)
	key("G")
	click(screen_at(d.at))
	ok("G and a click too",h.order.type=="gather" and h.order.dep==d)
