extends "res://rts/tests/kit.gd"
# The point in the middle of a map of bases under the rules S (docs 31, item 9): auto/run.ps1 check_s_point [clock|gifts|others|bot|game:<seed>[,..]]
#   clock:   wakes at 4:00, every four minutes after, both sides are told 45 s before what comes
#   gifts:   each of the five bonuses does what it says for the whole side, nothing else ever lies there
#   others:  the Duel under S, this map under the usual rules and Profile C keep their points as they were
#   bot:     goes to it in time, not past a stronger enemy, not when its base is under fire
#   game:N   two hard bots, N is the seed: who took the point, how often, who won
const RulesMode=preload("res://rts/rules_mode.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const PARTS=["clock","gifts","others","bot"]
var said=[[],[]]

func _initialize(): go.call_deferred()
func go():
	map_name="bases"
	RulesMode.use("s")
	await stage()
	var args=OS.get_cmdline_user_args()
	for part in (Array(args[0].split(",")) if args.size()>0 and args[0]!="" else PARTS):
		RulesMode.use("s")
		if part.begins_with("game:"): await game(int(part.get_slice(":",1)))
		else: await call("test_"+part)
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit()

func begin():
	open("duel")
	said=[[],[]]
	sim.note.connect(func(team,text): if team<2: said[team].append([sim.clock,text]))
func o(): return sim.objects
func pad()->Dictionary: return o().pads[0]
func tank(team:int,at:Vector2,hull:="wasp")->Object: return sim.spawn_tank(team,[hull,"smoky",0,0],sim.field.settle(at,2.),Vector2.DOWN)
func gone(u):
	sim.fight.damage(u.body,1e9,null)
	run(.5)
# The clock of the match is moved on by hand: only the objects live through it.
func skip(seconds:float):
	var t=0.
	while t<seconds:
		sim.clock+=.2
		o().step(.2)
		t+=.2

func test_clock():
	begin()
	run(.5)
	ok("one point, with the clock of S",o().heart and not o().timed.is_empty() and o().pads.size()==1)
	var v=o().view(0)[0]
	ok("shut from the start, nobody knows what comes",v.left>230. and v.buff=="" and not v.soon,"%.1f s"%v.left)
	skip(190.-sim.clock)
	ok("50 s before: still nothing",o().view(0)[0].buff=="" and said.all(func(q): return not q.any(func(w): return "в центре" in w[1])),"%.1f"%sim.clock)
	skip(195.5-sim.clock)
	var a=o().view(0)[0]
	var b=o().view(1)[0]
	ok("45 s before both see the same bonus",a.soon and b.soon and a.buff!="" and a.buff==b.buff and absf(a.left-45.)<1.,"%s, %.1f s left at %.1f"%[a.title,a.left,sim.clock])
	var told=said.map(func(q): return q.filter(func(w): return w[1].begins_with("Объект в центре откроется через 45 с")))
	ok("and both are told once",told.all(func(q): return q.size()==1 and a.title in q[0][1]),str(told))
	var first:String=a.buff
	var w=tank(0,Vector2.ZERO)
	skip(239.-sim.clock)
	ok("it is not taken before it wakes",o().log.is_empty() and pad().hold==0.,"%.1f"%sim.clock)
	skip(1.6)
	ok("it wakes at 4:00 with what was told",pad().wait==0. and pad().buff==first,"%.1f"%sim.clock)
	skip(12.4)
	ok("taken in 12 s",o().log.size()==1 and o().log[0][2]==first and absf(o().log[0][0]-252.)<1.,str(o().log))
	ok("the next one at 8:00, not four minutes after the capture",absf(sim.clock+pad().wait-480.)<.5,"%.1f"%(sim.clock+pad().wait))
	skip(436.-sim.clock)
	var c=o().view(1)[0]
	ok("7:15: the next one is told, and it is another one",c.soon and c.buff!="" and c.buff!=first,c.title)
	gone(w)
	skip(600.-sim.clock)
	ok("untaken it waits open, the same",pad().wait==0. and pad().buff==c.buff)
	# taken just before a mark: that one is let go by, nobody could be warned
	skip(700.-sim.clock)
	w=tank(1,Vector2.ZERO)
	skip(13.)
	ok("taken at 11:53: the mark of 12:00 is let go by, next 16:00",absf(sim.clock+pad().wait-960.)<.5,"%.1f"%(sim.clock+pad().wait))
	# what ever lies there
	var lay={}
	for i in 200:
		o().roll(0)
		lay[pad().buff]=lay.get(pad().buff,0)+1
		pad().last=pad().buff
	var five=["assembly","fury","hospital","klad","zhila"]
	var keys=lay.keys()
	keys.sort()
	ok("only the five strong bonuses lie there, all of them, never one twice running",keys==five,str(lay))
	await close()

func test_gifts():
	begin()
	run(.5)
	var b=o().cfg.buffs
	ok("numbers: fury 60 s, assembly 90 s, vein 25, hoard 200",b.fury.time==60 and b.assembly.time==90 and b.zhila.amount==25 and b.klad.amount==200)
	ok("the words say the same numbers","200" in b.klad.about and "25" in b.zhila.about,b.klad.about+"; "+b.zhila.about)
	var near=tank(0,Vector2.ZERO)
	var far=tank(0,hq(0).at+hq(0).get_meta("front")*18.)
	var foe=tank(1,hq(1).at+hq(1).get_meta("front")*18.)
	var win=func(id:String):
		pad().wait=0.
		pad().buff=id
		o().take(0,0)
	var m:float=purse(0).minerals
	win.call("klad")
	ok("hoard: 200 minerals",is_equal_approx(purse(0).minerals-m,200.),"%.0f"%(purse(0).minerals-m))
	var e:float=purse(0).elements
	win.call("zhila")
	ok("vein: 25 elements",is_equal_approx(purse(0).elements-e,25.),"%.0f"%(purse(0).elements-e))
	for u in [near,far,foe]: u.body.hp=u.body.max_hp*.3
	win.call("hospital")
	ok("repair: the whole army, also far away, and nobody of the other side",[near,far].all(func(u): return u.body.hp==u.body.max_hp) and foe.body.hp<foe.body.max_hp*.31)
	win.call("fury")
	ok("fury: damage of the whole side +25 %",is_equal_approx(o().mult(0,"damage"),1.25) and o().mult(1,"damage")==1. and absf(o().active(0)[0].left-60.)<.3)
	win.call("assembly")
	ok("assembly: twice as fast",is_equal_approx(o().mult(0,"production"),2.) and o().mult(1,"production")==1.)
	skip(59.)
	ok("both still work after 59 s",o().mult(0,"damage")==1.25 and o().mult(0,"production")==2.)
	skip(2.)
	ok("fury is over after 60 s, assembly goes on",o().mult(0,"damage")==1. and o().mult(0,"production")==2.)
	skip(30.)
	ok("assembly is over after 90 s",o().mult(0,"production")==1. and o().active(0).is_empty())
	# a rival on the point stops the capture
	pad().wait=0.
	pad().buff="klad"
	var guest=tank(1,Vector2(3,3))
	for i in 20: o().tick(0,1.)
	ok("with a rival close by nobody takes it",pad().buff=="klad" and pad().hold==0.)
	gone(guest)
	await close()

func test_others():
	RulesMode.use("")
	begin()
	run(.5)
	ok("the usual rules on this map: open from the start, hoard 80, pause 180",o().timed.is_empty() and pad().wait==0. and int(o().cfg.buffs.klad.amount)==80 and float(o().cfg.pause)==180. and o().offered().size()==o().cfg.buffs.size())
	var w=tank(0,Vector2.ZERO)
	run(13.)
	ok("and shut for three minutes after a capture",o().log.size()==1 and absf(pad().wait-180.)<3.,"%.1f"%pad().wait)
	ok("what opens next is not told",o().view(0)[0].buff=="" and not o().view(0)[0].soon)
	await close()
	RulesMode.use("c")
	begin()
	run(.5)
	ok("Profile C on this map: the same",o().timed.is_empty() and pad().wait==0. and int(o().cfg.buffs.klad.amount)==80)
	await close()
	RulesMode.use("s")
	await world.change("duel")
	begin()
	run(.5)
	ok("the Duel under S: its two points as they were",o().pads.size()==2 and o().timed.is_empty() and o().pads.all(func(p): return p.wait==0. and p.buff!="") and int(o().cfg.buffs.klad.amount)==80)
	await close()
	await world.change("bases")

func test_bot():
	begin()
	Senses.headless(sim)
	var bot=Bot.join(sim,0,"hard",3)
	var grab=bot.war.grab
	for i in 5: tank(0,hq(0).at+hq(0).get_meta("front")*(16.+i*4.))
	run(1.)
	var ask=func():
		grab.squad.clear()
		grab.pad=-1
		grab.next=0.
		grab.step()
		return grab.squad.size()
	pad().wait=120.
	ok("two minutes before nobody goes",ask.call()==0)
	pad().wait=40.
	pad().buff="fury"
	var n:int=ask.call()
	ok("40 s before a detachment sets off",n>=2 and n<5,"%d of 5"%n)
	run(6.)
	ok("and stays on its way while the point sleeps",grab.pad==0 and grab.squad.size()>=2,"%d"%grab.squad.size())
	var near:=INF
	run(60.,func(): return not o().log.is_empty(),func(_dt): for u in sim.units_of(0): if grab.squad.has(u.id): near=minf(near,u.pos().length()))
	ok("it takes the point soon after it opens",o().log.size()==1 and o().log[0][1]==0,"%s, nearest %.0f m"%[str(o().log),near])
	# a stronger enemy beside it, in sight
	pad().wait=30.
	pad().buff="klad"
	sim.sight=func(_a,_b): return true
	var guard=[]
	for i in 7: guard.append(tank(1,Vector2(6.*i-18.,12.),"mammoth"))
	run(.5)
	ok("not past a clearly stronger enemy",ask.call()==0,"power %.0f"%bot.war.power(bot.war.view.foe_tanks()))
	for g in guard: gone(g)
	# the base comes first
	pad().wait=30.
	pad().buff="klad"
	ok("free again it would go",ask.call()>0)
	var raid=[]
	for i in 2: raid.append(tank(1,hq(0).at+Vector2(14,10+i*5)))
	run(1.)
	grab.next=0.
	grab.step()
	ok("with an enemy at home the detachment is called back",grab.squad.is_empty() and not bot.war.threats().is_empty(),"threats %d"%bot.war.threats().size())
	await close()

func game(seed_:int):
	Economy.lifted=0
	begin()
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var bots=range(2).map(func(t): return Bot.join(sim,t,"hard",seed_))
	while sim.clock<2700. and sim.winner<0: sim.step(.04)
	var marks:=int((sim.clock-240.)/240.)+1
	var by=[0,0]
	for q in o().log: if q[1]<2: by[q[1]]+=1
	print("  POINT seed %d: %d captures of %d wakings, side 0 %d, side 1 %d, detachments %s; winner %d at %d:%02d, first taken by %s"%[seed_,o().log.size(),marks,by[0],by[1],str(bots.map(func(b): return b.war.grab.went)),sim.winner,int(sim.clock)/60,int(sim.clock)%60,str(o().log[0][1]) if o().log else "nobody"])
	print("  POINT log ",o().log.map(func(q): return "%d:%02d side %d %s"%[int(q[0])/60,int(q[0])%60,q[1],q[2]]))
	ok("seed %d: the point is fought for"%seed_,not o().log.is_empty())
	ok("seed %d: the first capture is not before 4:12"%seed_,o().log.is_empty() or o().log[0][0]>=251.)
	Economy.lifted=3
	await close()
