extends "res://rts/tests/economy_test.gd"
# Бриф 455: проверка сторожа подменой. Пять (и больше) нарочных поломок, каждую он обязан поймать; та же сцена без
# поломки не должна поднять тревогу. И отдельно: партия со сторожем и без него сходится до последнего выстрела.
#   godot --headless --path . --script rts/tests/hunt_test.gd -- [gun,money,stuck,paid,perk,plant,harvester,flap,regroup,same]
const RulesMode=preload("res://rts/rules_mode.gd")
const Hunt=preload("res://rts/watch/hunt.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const EVERY:=["gun","money","stuck","paid","perk","plant","harvester","flap","regroup","same"]
const STEP_:=1./25.

var hunt

func go():
	RulesMode.use("s")
	await stage()
	var args:=OS.get_cmdline_user_args()
	var parts:Array=Array(args[0].split(",")) if args.size()>0 and args[0]!="" else EVERY
	var false_alarms:=0
	for name in parts:
		if name=="same":
			await same()
			continue
		if name=="regroup":
			await regroup()
			continue
		for broken in [false,true]:
			open("bare" if name in ["gun","money","stuck","paid","harvester","flap"] else "duel")
			if arena==Vector2.ZERO: find_arena()
			sim.drones.on=false
			hunt=Hunt.attach(sim)
			var want:Array=call("case_"+name,broken)
			hunt.gun_alarms()
			var seen:Dictionary=hunt.tally
			if broken:
				ok("%s: the breakage is caught"%name,want.all(func(r): return seen.has(r)),"wanted %s, got %s"%[str(want),str(seen)])
				for line in hunt.lines(): if line.begins_with("  HUNT "): print(line)
			else:
				var extra:=0
				for r in seen: extra+=seen[r]
				false_alarms+=extra
				ok("%s: without the breakage it is quiet"%name,extra==0,str(seen))
				for line in hunt.lines(): if line.begins_with("  HUNT "): print(line)
			await close()
	print("  false alarms in the unbroken scenes: ",false_alarms)
	print("END PASS ",passed," BAD ",failed)
	quit()

func play(seconds:float,each:=Callable()):
	var t:=0.
	while t<seconds:
		if each.is_valid(): each.call()
		sim.step(STEP_)
		t+=STEP_

# 1. «Шквал» сегодняшней ошибки: без упреждения он по едущей цели молчит.
func case_gun(broken:bool)->Array:
	var from:Vector2=lane()
	var me=tank(0,from,"vulcan","hornet",3)
	var foe=tank(1,from+Vector2(15,0),"smoky","wasp",3)
	var f=sim.fight
	if broken:
		f.aim=f.aim.duplicate(true)
		f.aim.only=f.aim.only.filter(func(g): return g!="vulcan")
	issue([me],{"type":"hold"})
	issue([foe],{"type":"hold"},false,1)
	play(40.)
	# настоящая езда: патруль туда и обратно, в дальности всё время
	issue([foe],{"type":"patrol","point":foe.m.p+Vector2(0,10)},false,1)
	play(45.)
	return ["gun_moving","silent"]

# Ровное свободное место, где цель может ехать поперёк линии огня, а не дёргаться в тесноте.
func lane()->Vector2:
	var best:Vector2=arena-Vector2(8,0)
	var room:=-INF
	for x in range(-64,49,4):
		for z in range(-52,53,4):
			var a:=Vector2(x,z)
			var y:float=world.map.height_at(a)
			var least:=INF
			for dz in range(-12,13,3):
				for q in [a+Vector2(0,dz*.25),a+Vector2(7,dz*.5),a+Vector2(15,dz),a+Vector2(18,dz)]:
					least=minf(least,sim.field.space(q) if absf(world.map.height_at(q)-y)<.3 else 0.)
				if least<=room: break
			if least>room:
				room=least
				best=a
	print("  lane ",best," room ",snappedf(room,.1))
	return best

# 2. Деньги из воздуха.
func case_money(broken:bool)->Array:
	play(2.)
	purse(0).earn(100.)
	if broken: purse(0).minerals+=500.
	play(3.)
	return ["money_gap"]

# 3. Приказ есть, а танк не едет.
func case_stuck(broken:bool)->Array:
	var me=tank(0,arena-Vector2(12,0),"smoky","hornet",3)
	issue([me],{"type":"move","point":arena+Vector2(14,0)})
	if broken: me.m.top=0.
	play(25.)
	return ["stuck"]

# 4. Заказ пропал из очереди без возврата денег.
func case_paid(broken:bool)->Array:
	rich(0,3000.,100.)
	var b=put(0,"factory",cell("factory"))
	play(1.)
	works.produce.order_tank(b,"hornet","smoky")
	play(3.)
	if broken: b.job.queue.pop_front()
	play(6.)
	if not broken: works.produce.cancel(b)
	play(3.)
	return ["paid_nothing","energy_leak"]

# 5. Изучен перк, а на танке его нет.
func case_perk(broken:bool)->Array:
	var t=sim.units_of(0).filter(func(u): return u.kind=="tank")[0]
	var gun:String=t.body.turret_type
	var tech=works.tech
	var pick:=""
	for id in tech.book:
		if tech.book[id].get("kind","")=="perk" and tech.book[id].of==gun:
			pick=id
			break
	tech.sides[0].half[gun]=pick
	tech.sides[0].done[pick]=true
	if not broken: tech.perks.dress_all(0,gun)
	play(6.)
	return ["perk_not_worn"]

# 6. Электростанции нет, а энергия за неё считается.
func case_plant(broken:bool)->Array:
	rich(0,3000.,100.)
	put(0,"powerplant",cell("powerplant"))
	play(1.)
	if broken: purse(0).plants+=1
	play(5.)
	return ["effect_after_house"]

# 7. Сборщику сказали стоять при живой руде и без врага.
func case_harvester(broken:bool)->Array:
	var w=harvester(hq(0).at+hq(0).get_meta("front")*14.)
	issue([w],{"type":"stop" if broken else "gather"})
	play(45.)
	return ["idle_harvester"]

# 8. Двое спорят за танк: приказы чередуются.
func case_flap(broken:bool)->Array:
	var me=tank(0,arena-Vector2(12,0),"smoky","hornet",3)
	var ends:=[arena+Vector2(14,0),arena-Vector2(14,6)]
	issue([me],{"type":"move","point":ends[0]})
	var n:=[0.,0]
	var pull:=func():
		n[0]+=STEP_
		if n[0]<.8: return
		n[0]=0.
		n[1]+=1
		if broken: issue([me],{"type":"move","point":ends[n[1]%2]})
		else: issue([me],{"type":"move","point":ends[0]})
	play(14.,pull)
	return ["order_flapping"]

# Находка 455: hard отзывал волну домой, а отряд за точкой брал из неё же трёх танков; минуту они ездили туда-сюда.
func regroup():
	open("duel")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	var bot=Bot.join(sim,0,"hard",1)
	var war=bot.war
	hunt=Hunt.attach(sim)
	play(3.)
	var mine:=[]
	var foe_home:Vector2=sim.bases[1].at
	var out:Vector2=war.gather_point().lerp(foe_home,.5)
	for i in 8: mine.append(tank(0,out+Vector2(i%4*4-6,i/4*4-2),"smoky","hornet",3))
	var ids:=mine.map(func(u): return u.id)
	war.grab.dismiss()
	war.wave.clear()
	for id in ids: war.wave[id]=true
	war.state="attack"
	war.finish_wave("test")
	var taken:={}
	play(25.,func(): for id in war.grab.squad: if war.state=="back" and war.k4_intel.returning.has(id): taken[id]=true)
	ok("regroup: the detachment is not picked from the wave that is going home",taken.is_empty(),"taken %s, open points %d"%[str(taken.keys()),sim.objects.pads.size()])
	ok("regroup: no tank is ordered to and fro",not hunt.tally.has("order_flapping"),str(hunt.tally))
	for line in hunt.lines(): if line.begins_with("  HUNT order"): print(line)
	await close()

# Сторож только читает: партия с ним и без него одна и та же.
func same():
	var prints:=[]
	for watched in [false,true]:
		s=Session.new()
		root.add_child(s)
		var homes:Array=world.map.data.buildings.filter(func(q): return q.type=="hq").map(func(q): return int(q.team))
		homes.sort()
		s.start(world,"duel",0,[{"faction":"green","hq":homes[0],"ally":0},{"faction":"purple","hq":homes[1],"ally":1}])
		s.set_process(false)
		s.cam.edge_scroll=false
		sim=s.sim
		works=sim.works
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=3*1009+pair[1]
		Senses.headless(sim)
		for team in 2: Bot.join(sim,team,"hard",3)
		var h=Hunt.attach(sim) if watched else null
		var marks:=[]
		var next:=30.
		while sim.clock<420. and sim.winner<0:
			sim.step(.04)
			if sim.clock<next: continue
			next+=30.
			var out:=PackedStringArray()
			var ids:Array=sim.units.keys()
			ids.sort()
			for id in ids:
				var u=sim.units[id]
				out.append("%d %s %.4f %.4f %.3f"%[id,u.kind,u.pos().x,u.pos().y,u.body.hp if u.c else u.hp_left])
			for p in sim.purses: out.append("%.3f %.3f %d"%[p.minerals,p.elements,p.tier])
			for r in [sim.rng,sim.fleet.rng,sim.fight.rng]: out.append(str(r.state))
			marks.append("\n".join(out).md5_text())
		prints.append(marks)
		if h: print("  watched match: ",h.lines()[-1])
		await close()
	ok("the watched match is the same as the unwatched one",prints[0]==prints[1],"%d marks"%prints[0].size())
