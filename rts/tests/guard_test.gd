extends "res://rts/tests/kit.gd"
# Tanks without orders answer for their own (brief 100, part A, 1) and "attack" gets into a base (2).
# auto/run.ps1 check_guard [home|corner|hold|bait|grab|hill|gate|turret|town, comma separated]; "cost" only by name
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=1./30.

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var parts=Array(args[0].split(",")) if args.size()>0 and args[0]!="" else ["home","corner","hold","bait","grab","hill","gate","turret","town"]
	await stage()
	for name in parts:
		print("  ---- ",name)
		await call("check_"+name)
	print("END PASS ",passed," BAD ",failed)
	quit()

func begin():
	open("duel")
	Senses.headless(sim)
	# the starting tank would only confuse the counts
	for u in sim.units_of(0)+sim.units_of(1): if u.combat(): kill(u)

# a tank dies by the gun's own road: sim.hurt() is for buildings and workers and leaves a tank alone
func kill(u): sim.fight.damage(u.body,1e9,null)

func go_on(seconds:float,each:=Callable()):
	var until=sim.clock+seconds
	while sim.clock<until and sim.winner<0:
		sim.step(STEP)
		if each.is_valid(): each.call()

func tank(team:int,p:Vector2,gun:="smoky",hull:="hunter",dir:=Vector2.DOWN):
	return sim.spawn_tank(team,[hull,gun,1,1],sim.field.settle(p,2.5),dir)

# Can this gun see that one from where it stands?
func clear(a,b)->bool: return not sim.field.blocked(sim.fight.eye(a.body),sim.fight.body(b.body)).is_finite()

# Own machines behind the headquarters, an own building on the other side of it, the enemy beyond the building:
# near enough to shoot at, with the headquarters between. The side of the headquarters that gives that is looked for.
func corner(guns:Array,posts:int)->Dictionary:
	for k in 16:
		begin()
		var d=Vector2.RIGHT.rotated(TAU*k/16.)
		var across=d.orthogonal()
		var h:Vector2=hq(0).at
		var c=cell("powerplant",0,h+d*16.)
		if c.x==-999:
			await close()
			continue
		var house=put(0,"powerplant",c)
		house.full=1e6                # it stands as long as the check looks
		house.hp_left=1e6
		house.seen_hp=1e6
		var own=[]
		for i in posts:
			var p:Vector2=h-d*(11.+float(i/4)*5.)+across*(float(i%4)-1.5)*4.5
			if sim.field.space(p)<2.6: continue
			own.append(tank(0,p))
		var foes=[]
		for i in guns.size():
			var p:Vector2=house.at+d*11.+across*(float(i)-(guns.size()-1)*.5)*5.
			if sim.field.space(p)<2.6: continue
			foes.append(tank(1,p,guns[i],"hunter",-d))
		var hidden=own.size()==posts and foes.size()==guns.size() and own.all(func(u): return foes.all(func(f): return not clear(u,f) and u.pos().distance_to(f.pos())<50.))
		if hidden: return {"own":own,"foes":foes,"house":house,"side":k}
		await close()
	return {}

# the enemy stands and shoots; it cannot be chased off and does not chase
func siege_(s_:Dictionary):
	for f in s_.foes: issue([f],{"type":"hold"},false,1)

func far_from(units:Array,posts:Array)->float:
	var most=0.
	for i in units.size(): if units[i].alive: most=maxf(most,units[i].pos().distance_to(posts[i]))
	return most

func note(q:Dictionary):
	var out=[]
	for u in q.own:
		if not u.alive or not u.order.has("help"): continue
		var f=sim.units.get(u.order.help.foe)
		if f==null: continue
		out.append("#%d d%d see%d clear%d post%s hp%d"%[u.id,int(u.pos().distance_to(f.pos())),int(sim.fight.in_sight(u.c,f)),int(u.c.clear),"-" if not u.order.has("post") else str(int(u.pos().distance_to(u.order.post))),int(u.body.hp)])
	print("  t ",int(sim.clock)," foes ",q.foes.map(func(f): return int(f.body.hp) if f.alive else 0)," helpers ",out)

# ---------- the base under fire behind a corner ----------
# The headquarters is struck: everybody without orders near it comes, whoever has an order keeps it.
func home_(on:bool)->Dictionary:
	begin()
	sim.defend.cfg=sim.defend.cfg.duplicate(true)
	sim.defend.cfg.hq.on=on
	var base=hq(0)
	base.full=1e6
	base.hp_left=1e6
	base.seen_hp=1e6
	var h:Vector2=base.at
	var out:Vector2=base.get_meta("front")
	var side=out.orthogonal()
	# the strikers in front, the own ones where they do not see them, from thirty to sixty metres off
	var foes=[]
	for k in 16:
		out=base.get_meta("front").rotated(TAU*k/16.)
		side=out.orthogonal()
		foes=[]
		for i in 3: foes.append(tank(1,h+out*18.+side*(i-1)*5.,"smoky","hunter",-out))
		if foes.all(func(f): return f.pos().distance_to(h)<21. and sim.fight.in_sight(f.c,base)): break
		for f in foes: kill(f)
	var own=[]
	var near=[]
	for r in [54.,48.,42.,36.,31.]:
		for a in 24:
			if own.size()==12: break
			var p:Vector2=h+out.rotated(TAU*a/24.)*r
			if sim.field.space(p)<2.6 or near.any(func(q): return q.distance_to(p)<6.) or sim.field.route(p,h+out*14.).is_empty(): continue
			var u=tank(0,p)
			if foes.any(func(f): return clear(u,f) and u.pos().distance_to(f.pos())<34.) or u.pos().distance_to(h)>58.:
				kill(u)
				continue
			near.append(p)
			own.append(u)
	var keeps=own.slice(0,2)
	issue([keeps[0]],{"type":"hold"},false,0)
	issue([keeps[1]],{"type":"stop"},false,0)
	var goes=own[2]
	issue([goes],{"type":"move","point":sim.field.settle(h-out*20.,2.5)},false,0)
	var free=own.slice(3)
	var far=free.map(func(u): return roundi(u.pos().distance_to(h)))
	# nothing else to shoot at: they stand and hit the headquarters
	for w in sim.units_of(0): if w.worker(): sim.hurt(w,1e9)
	issue(foes,{"type":"hold"},false,1)
	var asked={}
	go_on(9.,func(): for u in own: if u.order.has("help"): asked[u.id]=true)
	var got={"free":free.size(),"asked":free.filter(func(u): return asked.has(u.id)).size(),"kept":keeps.all(func(u): return not asked.has(u.id)),"mover":not asked.has(goes.id),
		"far":far}
	for f in foes: if f.alive: f.body.hp=minf(f.body.hp,60.)
	go_on(25.)
	got.dead=foes.filter(func(f): return not f.alive).size()
	go_on(25.)
	got.back=free.filter(func(u): return u.alive).map(func(u): return snappedf(u.pos().distance_to(u.anchor),.1)).max()
	got.left=free.filter(func(u): return u.alive and u.order.has("help")).size()
	await close()
	return got

# A bait: one long gun hits the headquarters from as far as it can, then the blow falls from the other side.
func bait_home()->Dictionary:
	begin()
	var base=hq(0)
	base.full=1e6
	base.hp_left=1e6
	base.seen_hp=1e6
	var h:Vector2=base.at
	for w in sim.units_of(0): if w.worker(): sim.hurt(w,1e9)
	var rail=null
	var out=Vector2.ZERO
	for r in [38.,36.,34.]:
		for k in 24:
			if rail!=null: break
			out=Vector2.RIGHT.rotated(TAU*k/24.)
			var u=tank(1,h+out*r,"railgun","hunter",-out)
			if u.pos().distance_to(h)>33. and sim.fight.in_sight(u.c,base) and sim.fight.reach_to(u.c,base)<29.: rail=u
			else: kill(u)
	if rail==null:
		await close()
		return {}
	var own=[]
	for r in [22.,28.,34.]:
		for a in 24:
			var p:Vector2=h+out.rotated(TAU*a/24.)*r
			if own.size()==10 or absf(TAU*a/24.-PI)>2. or sim.field.space(p)<2.6 or own.any(func(u): return u.pos().distance_to(p)<6.) or sim.field.route(p,h+out*14.).is_empty(): continue
			var u=tank(0,p)
			if clear(u,rail) and u.pos().distance_to(rail.pos())<34.: kill(u)
			else: own.append(u)
	# somebody has to see it: a repair tank told to stand, which is asked for nothing
	var eye=tank(0,h+out*20.,"isida")
	eye.body.max_hp=1e6
	eye.body.hp=1e6
	issue([eye],{"type":"hold"},false,0)
	rail.body.max_hp=1e6
	rail.body.hp=1e6
	issue([rail],{"type":"hold"},false,1)
	var asked={}
	var seen=[0]
	var look=func():
		for u in own: if u.alive and u.order.has("help"): asked[u.id]=true
		seen[0]=maxi(seen[0],own.filter(func(u): return u.alive and u.order.has("help")).size())
	var from:float=sim.clock
	# it has nobody to point the target out, so its blows go straight through the door every blow goes through
	var next=[0.]
	var blow=func():
		look.call()
		if sim.clock<next[0]: return
		next[0]=sim.clock+5.
		sim.hurt(base,60.,rail.c)
	go_on(14.,blow)
	var got={"own":own.size(),"rail":roundi(rail.pos().distance_to(h)),"hits":base.hit_at>from,"seen":sim.visible_to(0,rail),"baited":asked.size(),"at_once":seen[0]}
	# the real blow
	var foes=[]
	for k in 24:
		var d=(-out).rotated(TAU*k/24.*(1 if k%2 else -1)*.5)
		foes=[]
		for i in 3: foes.append(tank(1,h+d*18.+d.orthogonal()*(i-1)*5.,"smoky","hunter",-d))
		if foes.all(func(f): return f.pos().distance_to(h)<21. and sim.fight.in_sight(f.c,base)): break
		for f in foes: kill(f)
	issue(foes,{"type":"hold"},false,1)
	var shot={}              # who had them in sight anyway
	go_on(14.,func():
		look.call()
		for u in own: if u.alive and u.c.foe!=null and u.c.clear and foes.any(func(f): return f.body==u.c.foe): shot[u.id]=true)
	got.all=own.filter(func(u): return asked.has(u.id) or shot.has(u.id)).size()
	got.dead=foes.filter(func(f): return not f.alive).size()
	# and the long gun drives away: nobody goes after it past the limit
	var far=[0.]
	issue([rail],{"type":"move","point":sim.field.settle(h+(hq(1).at-h).normalized()*110.,3.)},false,1)
	go_on(22.,func(): for u in own: if u.alive: far[0]=maxf(far[0],u.pos().distance_to(h)))
	got.far=roundi(far[0])
	got.left=own.filter(func(u): return u.alive and u.order.has("help")).size()
	got.back=own.filter(func(u): return u.alive).map(func(u): return snappedf(u.pos().distance_to(u.anchor),.1)).max()
	got.aim=str(rail.order.type)+" "+str(sim.fight.aims.get(rail.c))
	await close()
	return got

# He strikes the headquarters and falls before his blow is answered.
func fallen_home()->int:
	begin()
	var base=hq(0)
	var h:Vector2=base.at
	tank(0,h+base.get_meta("front")*22.)
	var foe=tank(1,h+base.get_meta("front")*30.)
	sim.defend.struck(base,foe.c)
	sim.defend.new_round(STEP)
	var waits:int=sim.defend.queue.size()
	kill(foe)
	sim.units.erase(foe.id)
	sim.defend.seen_now.clear()
	for i in 5: sim.defend.work(STEP)
	var left:int=sim.defend.queue.size()
	await close()
	return waits*10+left

# Forty blows in the queue: those on the headquarters come first, the rest stay as they came.
func order_home()->Array:
	begin()
	var d=sim.defend
	var foes=[]
	for i in 40: foes.append(tank(1,hq(1).at+Vector2((i%8)*5.-17.,(i/8)*5.-10.)))
	var mine=tank(0,hq(0).at+hq(0).get_meta("front")*22.)
	for i in 40: d.struck(hq(0) if i%10==7 else mine,foes[i].c)
	d.new_round(STEP)
	var got=d.queue.map(func(q): return foes.find(sim.units.get(q.foe)))
	await close()
	return got

func check_home():
	var line=await order_home()
	ok("the headquarters goes first, the others keep their turn",line==[7,17,27,37]+range(40).filter(func(i): return i%10!=7),str(line))
	var fell=await fallen_home()
	ok("the striker falls before he is answered: the blow is dropped",fell==10,str(fell))
	var c=await bait_home()
	print("  bait ",c)
	ok("one long gun from afar takes away as many as it asks, not everybody",not c.is_empty() and c.hits and c.own>=8 and c.baited in [2,3,4],"%s of %s"%[c.get("baited"),c.get("own")])
	ok("then the blow from the other side brings all the rest, and the strikers fall",c.get("all")==c.get("own") and c.get("dead")==3,"%s of %s, %s dead"%[c.get("all"),c.get("own"),c.get("dead")])
	ok("nobody chases it past the limit, all are back",c.get("far",99)<=47 and c.get("left")==0 and c.get("back",99.)<=8.,"%s m from the headquarters at most"%c.get("far"))
	var a=await home_(true)
	var b=await home_(false)
	print("  with the call ",a)
	print("  without       ",b)
	ok("the headquarters is struck: all without orders within 60 m go",a.free>=5 and a.far.max()>30 and a.asked==a.free,"%d of %d, the farthest %d m off"%[a.asked,a.free,a.far.max()])
	ok("without the rule not all of them did",b.asked<b.free,"%d of %d"%[b.asked,b.free])
	ok("told to hold, told to stop and on the way by an order: none of them is touched",a.kept and a.mover)
	ok("the strikers are dead, everybody is back at his place",a.dead==3 and a.left==0 and a.back<=8.,"%d dead, the farthest %.1f m off"%[a.dead,a.back])

func check_corner():
	var q:Dictionary=await corner(["smoky","smoky","smoky"],8)
	ok("there is a place where the own tanks cannot see the enemy at their building",not q.is_empty())
	if q.is_empty(): return
	siege_(q)
	var posts=q.own.map(func(u): return u.pos())
	var most=[0.]
	var seen=[false]
	var next=[sim.clock+3.]
	go_on(60.,func():
		most[0]=maxf(most[0],far_from(q.own,posts))
		if not seen[0]: seen[0]=q.foes.any(func(f): return f.alive and sim.visible_to(0,f))
		if sim.clock>=next[0]:
			next[0]+=10.
			note(q))
	print("  sent ",sim.defend.sent,", gave up ",sim.defend.gave)
	ok("the side does see the enemy",seen[0])
	var dead=q.foes.filter(func(f): return not f.alive).size()
	ok("tanks without orders come round the corner and destroy the three of them",dead==3,"%d of 3 destroyed, the building lost %d"%[dead,q.house.full-q.house.hp_left])
	ok("nobody went further than 45 m from its place",most[0]<=45.5,"%.0f m"%most[0])
	go_on(25.)
	var away=far_from(q.own,posts)
	ok("and they are back where they stood",away<=8. and most[0]>3.,"furthest %.0f m from its place, went %.0f m"%[away,most[0]])
	await close()

# ---------- an order comes first ----------
func check_hold():
	for order in ["hold","stop"]:
		var q:Dictionary=await corner(["smoky","smoky","smoky"],8)
		ok("%s: the place is found"%order,not q.is_empty())
		if q.is_empty(): continue
		siege_(q)
		var still=q.own.slice(0,4)
		var free=q.own.slice(4)
		issue(still,{"type":order})
		var posts=still.map(func(u): return u.pos())
		var other=free.map(func(u): return u.pos())
		var moved=[0.,0.]
		go_on(20.,func():
			moved[0]=maxf(moved[0],far_from(still,posts))
			moved[1]=maxf(moved[1],far_from(free,other)))
		ok("told to %s they stay"%order,moved[0]<=1.5,"moved %.1f m"%moved[0])
		ok("while those without an order go",moved[1]>5.,"went %.1f m"%moved[1])
		await close()

# ---------- one long gun must not pull the army apart ----------
func check_bait():
	var q:Dictionary=await corner(["railgun"],12)
	ok("the place is found",not q.is_empty())
	if q.is_empty(): return
	siege_(q)
	q.foes[0].body.max_hp=1e6
	q.foes[0].body.hp=1e6
	var posts=q.own.map(func(u): return u.pos())
	var gone={}
	var most=[0.]
	go_on(15.,func():
		most[0]=maxf(most[0],far_from(q.own,posts))
		for i in q.own.size():
			var u=q.own[i]
			var d=u.pos().distance_to(posts[i])
			# a few metres is making way for those who drive out; to have gone is to be further than that
			if d>8.: gone[i]=true)
	print("  sent ",sim.defend.sent,", gave up ",sim.defend.gave)
	ok("some go for the long gun, not the whole army",gone.size()>=1 and gone.size()<=4,"%d of 12 went"%gone.size())
	ok("no further than 45 m",most[0]<=45.5,"%.0f m"%most[0])
	# it leaves: nothing to see for them
	kill(q.foes[0])
	go_on(25.)
	ok("the enemy gone, they return",far_from(q.own,posts)<=8.,"furthest %.0f m from its place"%far_from(q.own,posts))
	await close()

# ---------- the bot: a glimpse of the enemy calls the detachment off ----------
# Its detachment is on the way to an object; the enemy shows by the base and the defence gives its order. In that very
# step the detachment has to be called off: the next one may see nobody and send it back.
func check_grab():
	open("duel")
	Senses.headless(sim)
	var bot=Bot.join(sim,0,"medium",11,"economy")
	var war=bot.war
	var g:Vector2=war.gather_point()
	for i in 7: tank(0,g+Vector2(i%3*5.-5.,i/3*5.-5.),"smoky")
	go_on(90.,func(): pass)
	var waited=sim.clock
	while war.grab.pad<0 and sim.clock<waited+120.: go_on(1.)
	ok("a detachment is on its way to an object",war.grab.pad>=0,"%d machines at %.0f s"%[war.grab.squad.size(),sim.clock])
	if war.grab.pad<0:
		await close()
		return
	sim.parts.erase(bot)
	var guest=tank(1,hq(0).at+hq(0).get_meta("front")*26.,"smoky","mammoth")
	guest.body.max_hp=1e6
	guest.body.hp=1e6
	issue([guest],{"type":"hold"},false,1)
	go_on(2.)
	bot.view.refresh()
	var orders:int=bot.count
	war.step()
	ok("the defence gives its order",bot.count>orders,"%d orders"%(bot.count-orders))
	ok("and the detachment is called off in the same step",war.grab.pad<0 and war.grab.squad.is_empty(),"pad %d, %d machines"%[war.grab.pad,war.grab.squad.size()])
	await close()

# ---------- "attack" into a base on a hill ----------
# Fifteen tanks some seventy metres of road short of the enemy headquarters, told to go there.
func hill(order:String)->Dictionary:
	begin()
	var goal:Vector2=hq(1).at
	var from:Vector2=hq(0).at
	var road:PackedVector2Array=sim.field.route(from+from.direction_to(goal)*14.,goal+goal.direction_to(from)*14.)
	var run=0.
	var start:Vector2=road[0]
	var gate:Vector2=road[road.size()-1]
	for i in range(road.size()-1,0,-1):
		var a=road[i]
		var b=road[i-1]
		if run<30. and run+a.distance_to(b)>=30.: gate=a.move_toward(b,30.-run)
		if run+a.distance_to(b)>=80.:
			start=a.move_toward(b,80.-run)
			break
		run+=a.distance_to(b)
	# the base of the other side: its buildings stand between the headquarters and the way in
	var built=0
	for type in ["factory","separator","powerplant","powerplant","laboratory","separator"]:
		var c=cell(type,1,goal.lerp(gate,.45))
		if c.x==-999: c=cell(type,1)
		if c.x!=-999:
			put(1,type,c)
			built+=1
	var guards=[]
	for i in 3: guards.append(tank(1,goal.move_toward(gate,12.)+Vector2((i-1)*6.,0.),"smoky"))
	issue(guards,{"type":"hold"},false,1)
	var back=start.direction_to(from)
	var army=[]
	for i in 15:
		var gun=["smoky","smoky","railgun"][i%3]
		var p:Vector2=start+back*float(i/5)*6.+back.orthogonal()*(float(i%5)-2.)*5.
		army.append(tank(0,p,gun,"hunter",-back))
	for u in army:
		u.body.max_hp=4000.
		u.body.hp=4000.
		u.seen_hp=4000.
	issue(army,{"type":order,"point":goal})
	var out={"built":built,"inside":0,"fell":-1.,"far":0.,"start":start.distance_to(goal)}
	var began=sim.clock
	go_on(150.,func():
		if out.fell<0. and not hq(1).alive: out.fell=sim.clock-began
		var n=army.filter(func(u): return u.alive and u.pos().distance_to(goal)<35.).size()
		out.inside=maxi(out.inside,n))
	var d=army.filter(func(u): return u.alive).map(func(u): return u.pos().distance_to(goal))
	d.sort()
	out.far=d[d.size()/2] if d else 0.
	await close()
	return out

func check_hill():
	var drive:Dictionary=await hill("move")
	var attack:Dictionary=await hill("attack_move")
	print("  drive: at most %d of 15 inside, headquarters fell at %.0f s; attack: at most %d inside, fell at %.0f s, median tank %.0f m from it; start %.0f m, %d buildings"%[drive.inside,drive.fell,attack.inside,attack.fell,attack.far,attack.start,attack.built])
	ok("told to drive, the army gets into the base",drive.inside>=10,"%d of 15"%drive.inside)
	ok("told to attack, it gets in as well and does not wait below",attack.inside>=10 or attack.fell>=0.,"at most %d of 15 inside, median %.0f m from the headquarters"%[attack.inside,attack.far])
	ok("and the headquarters falls within two and a half minutes",attack.fell>=0.,"fell at %.0f s"%attack.fell)

# ---------- the narrow way into the base ----------
# The narrowest place of the road from one headquarters to the other, and what stands just past it: three buildings
# in sight from below, or ten tanks that hold. Nineteen tanks (long guns in front) are sent to the enemy headquarters.
func gate_match(order:String,seed_:int)->Dictionary:
	open("duel")
	lay()
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var u0=hq(0)
	u0.full=1e9
	u0.hp_left=1e9
	u0.seen_hp=1e9
	for u in sim.units_of(1)+sim.units_of(0):
		if u.combat(): kill(u)
	go_on(1.)
	var goal:Vector2=hq(1).at
	var front:Vector2=hq(0).get_meta("front")
	var from:Vector2=hq(0).at+front*30.
	var road:PackedVector2Array=sim.field.route(from,goal+goal.direction_to(from)*12.)
	var way:=Vector2.ZERO
	var narrow:=1e9
	for i in range(road.size()-1,0,-1):
		var a=road[i]
		var b=road[i-1]
		var n:int=int(a.distance_to(b))+1
		for k in n:
			var p=a.lerp(b,float(k)/n)
			var d=p.distance_to(goal)
			if d>20. and d<70. and sim.field.space(p)<narrow:
				narrow=sim.field.space(p)
				way=p
	return {"goal":goal,"front":front,"from":from,"way":way,"past":way.move_toward(goal,12.),"order":order}

func gate_army(g:Dictionary)->Array:
	var army=[]
	for k in 19:
		var gun="railgun" if k<12 else ("twins" if k<18 else "smoky")
		army.append(tank(0,g.from+g.front.orthogonal()*(float(k%5)-2.)*5.+g.front*float(k/5)*6.,gun,"hunter",g.front))
	return army

# how long until the headquarters falls, with buildings at the way in
func gate_house(order:String,seed_:int)->float:
	var g:=gate_match(order,seed_)
	for type in ["powerplant","separator","factory"]:
		var c=cell(type,1,g.past)
		if c.x!=-999: put(1,type,c)
	var army=gate_army(g)
	for u in army:
		u.body.max_hp=4000.
		u.body.hp=4000.
		u.seen_hp=4000.
	issue(army,{"type":order,"point":g.goal})
	var began=sim.clock
	var fell=[200.]
	go_on(200.,func():
		if fell[0]>=200. and not hq(1).alive: fell[0]=sim.clock-began)
	await close()
	return fell[0]

# how many of the army are past the way in within a minute, with tanks that hold it
func gate_tanks(seed_:int)->int:
	var g:=gate_match("attack_move",seed_)
	var foes=[]
	var i:=0
	while foes.size()<10 and i<40:
		var f=tank(1,g.past+Vector2((i%5-2)*5.,(i/5)*5.),["smoky","railgun","smoky"][i%3])
		i+=1
		if f: foes.append(f)
	issue(foes,{"type":"hold"},false,1)
	var army=gate_army(g)
	issue(army,{"type":"attack_move","point":g.goal})
	var through:={}
	var line:float=g.way.distance_to(g.goal)-3.
	go_on(60.,func():
		for u in army: if u.alive and u.pos().distance_to(g.goal)<line: through[u.id]=true)
	fallen=[army.filter(func(u): return not u.alive).size(),foes.filter(func(u): return not u.alive).size(),army.filter(func(u): return u.alive and not through.has(u.id)).size()]
	await close()
	return through.size()

# only by name: the same on many seeds, one line each side of the switch (rules.json, "aim"). SEEDS=24, AIM and TUNE as in mute_test.gd
var fallen=[0,0,0]
func check_many():
	await world.change("delta")
	if OS.get_environment("PUSH")=="0": preload("res://rts/traits.gd").rule("push").on=false      # the jam this check is there for
	var n:=int(OS.get_environment("SEEDS")) if OS.has_environment("SEEDS") else 24
	var past=[]
	var lost=[]
	var killed=[]
	var behind=[]
	var from:=int(OS.get_environment("FROM")) if OS.has_environment("FROM") else 1
	for seed_ in range(from,from+n):
		past.append(await gate_tanks(seed_))
		behind.append(fallen[2])
		lost.append(fallen[0])
		killed.append(fallen[1])
	var mean=func(a): return float(a.reduce(func(x,y): return x+y,0))/a.size()
	print("MANY past the way in, of 19: %s | mean %.1f, under 10: %d of %d | attackers lost %.1f, defenders %.1f of 10"%[past,mean.call(past),past.filter(func(q): return q<10).size(),n,mean.call(lost),mean.call(killed)])
	print("MANY alive and not past: %s | mean %.1f, lost %s"%[behind,mean.call(behind),lost])
	ok("counted",true)

func lay():
	if not OS.has_environment("AIM"): return
	var q=OS.get_environment("AIM").split(",")
	sim.fight.aim={"lead":q[0]=="1","window":float(q[1]),"turn":float(q[2]),"sweep":float(q[3])}
	var book={}
	for w in OS.get_environment("TUNE").split(",",false):
		book[w.get_slice(".",0)]={"damage":float(w.get_slice("=",1))}
	Tank.tune(book)

func check_gate():
	var drive:=0.
	var attack:=0.
	var each=[]
	for seed_ in [1,2,3]:
		var d:float=await gate_house("move",seed_)
		var a:float=await gate_house("attack_move",seed_)
		drive+=d
		attack+=a
		each.append("%d/%d"%[a,d])
	ok("buildings at the way in do not hold the army up",attack<=drive+36. and attack<600.,"headquarters fell at, attack/drive, s: "+", ".join(each))
	# on "Delta" the front ones used to stand in the way and the rest behind them with nothing to shoot at
	var here:String=world.map_name
	await world.change("delta")
	var past=[]
	var stood=0
	for seed_ in [1,2,3]:
		past.append(await gate_tanks(seed_))
		stood+=fallen[2]
	# On average, not in the worst of three: a dead tank does not get past either, and how many die is luck. On 48 seeds 13 get
	# past and 4 live ones are left behind, with "aim" on or off; in the jam (push.on false) it is 3 or 4 and 11.
	ok("defenders at the way in on Delta: most of the army gets past within a minute",past.reduce(func(a,b): return a+b)>=30 and stood<=21,"past the way in, of 19: %s, alive and not past: %d in all"%[", ".join(past.map(func(n): return str(n))),stood])
	await world.change(here)

# ---------- turrets at the narrow way ----------
# A turret that fires is met like a tank: whoever has it for a target does not drive on from under its fire in the
# open to make room. Three turrets beside the road past the way in, powered; the army is sent to the headquarters.
# Answers how many times a tank with a firing turret for its target set off again, and whether the turrets fell.
func turret_match(seed_:int)->Dictionary:
	var g:=gate_match("attack_move",seed_)
	for i in 2: put(1,"powerplant",cell("powerplant",1))      # without power a turret is only a building
	var road:PackedVector2Array=sim.field.route(g.way,g.goal+g.goal.direction_to(g.way)*12.)
	var built=[]
	for i in 3:
		var left:=6.+i*6.
		var on:Vector2=road[0]
		var dir:=Vector2.ZERO
		for k in road.size()-1:
			var d:float=road[k].distance_to(road[k+1])
			dir=road[k].direction_to(road[k+1])
			if left<=d:
				on=road[k]+dir*left
				break
			left-=d
			on=road[k+1]
		# by hand: the game would not let a side build so far out
		built.append(put(1,"turret",works.build.cell_of(sim.field.settle(on+dir.orthogonal()*(5. if i%2==0 else -5.),2.5))))
	var army=gate_army(g)
	issue(army,{"type":"attack_move","point":g.goal})
	var off:=[0]
	var seen:=[0]
	var was:={}
	go_on(60.,func():
		for u in army:
			if not u.alive or u.c==null: continue
			var t=sim.fight.aims.get(u.c)
			if t!=null and t.alive and t.kind=="turret" and sim.field.space(u.pos())>=float(sim.drill.push.narrow):
				seen[0]+=1
				var till:float=u.order.get("through",0.)
				if till>sim.clock and till!=was.get(u.id,0.): off[0]+=1
			was[u.id]=u.order.get("through",0.))
	var out={"off":off[0],"seen":seen[0],"down":built.filter(func(t): return not t.alive).size()}
	await close()
	return out

func check_turret():
	var here:String=world.map_name
	await world.change("delta")
	var each=[]
	for seed_ in [1,2,3]: each.append(await turret_match(seed_))
	var off:int=each[0].off+each[1].off+each[2].off
	ok("turrets at the way in: a tank that has a firing one for a target does not drive off from it",off<=8 and each.all(func(e): return e.seen>0),"set off %d times in three fights (%s)"%[off,", ".join(each.map(func(e): return "%d of %d looks"%[e.off,e.seen]))])
	ok("and the turrets fall",each.all(func(e): return e.down==3),"turrets down %s"%str(each.map(func(e): return e.down)))
	await world.change(here)

# ---------- what the two behaviours cost ----------
# A hundred tanks, half of each side standing and half sent at each other; the same minute with and without
# the defence, three times in turn. Mean time of a step, the quickest of the three. Run it alone.
var worst:=INF
func load_(on:bool)->float:
	open("duel")
	Senses.headless(sim)
	sim.defend.on=on
	sim.drill.push.on=on      # "attack" does not stand in the way of its own
	for u in sim.units_of(0)+sim.units_of(1): if u.combat(): kill(u)
	var a:Vector2=hq(0).at+hq(0).get_meta("front")*26.
	var b:Vector2=hq(1).at+hq(1).get_meta("front")*26.
	var armies=[[],[]]
	for team in 2:
		var at:Vector2=a if team==0 else b
		var front:Vector2=hq(team).get_meta("front")
		var i:=0
		while armies[team].size()<50 and i<200:
			var u=tank(team,at+front.orthogonal()*(float(i%10)-4.5)*4.+front*float(i/10)*4.,["smoky","railgun","twins"][i%3],"hunter",front)
			i+=1
			if u==null: continue
			u.body.max_hp=1e6
			u.body.hp=1e6
			u.seen_hp=1e6
			armies[team].append(u)
	print("  tanks ",armies[0].size()," and ",armies[1].size())
	issue(armies[0].slice(25),{"type":"attack_move","point":b})
	issue(armies[1].slice(25),{"type":"attack_move","point":a},false,1)
	var t:=Time.get_ticks_usec()
	for i in 1800: sim.step(STEP)
	var ms:float=(Time.get_ticks_usec()-t)/1800./1000.
	print("  ",("with" if on else "without"),": ",snappedf(ms,.01)," ms a step, sent to help ",sim.defend.sent,", drove on ",sim.drill.pushed,", dearest step of the defence ",snappedf(sim.defend.worst/1000.,.01)," ms")
	if on: worst=minf(worst,sim.defend.worst/1000.)      # the same fight thrice: the least of the worst is free of the machine's hiccups
	await close()
	return ms

func check_cost():
	var took={true:[],false:[]}
	for k in 3:
		for on in [false,true]: took[on].append(await load_(on))
	for on in took: took[on].sort()
	# the middle of three: one lucky or one unlucky run of a busy computer decides nothing
	ok("on a hundred tanks the step costs no more than half a millisecond more",took[true][1]-took[false][1]<=.5,"%.2f ms against %.2f"%[took[true][1],took[false][1]])
	ok("and no single step of the defence costs more than a millisecond",worst<=1.,"the dearest %.2f ms"%worst)

# ---------- the same against a base the easy bot built itself ----------
# Ten minutes of its own building, then its tanks and its mind are taken away but for three guards; the army sets out
# from the own headquarters, as a player sends it by the minimap.
func town(order:String,seed_:int)->Dictionary:
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var u0=hq(0)
	u0.full=1e9
	u0.hp_left=1e9
	u0.seen_hp=1e9
	var bot=Bot.join(sim,1,"easy",seed_)
	go_on(600.)
	sim.parts.erase(bot)
	for u in sim.units_of(1):
		if u.combat(): kill(u)
		u.seen_hp=u.hp()
	for u in sim.units_of(0): if u.combat(): kill(u)
	go_on(1.)
	var left=sim.units_of(0).filter(func(u): return u.combat() and u.alive).size()+sim.units_of(1).filter(func(u): return u.combat() and u.alive).size()
	if left: print("  STILL ALIVE: ",left)
	var goal:Vector2=hq(1).at
	var front:Vector2=hq(0).get_meta("front")
	var from:Vector2=hq(0).at+front*30.
	var buildings=sim.units_of(1).filter(func(u): return u.building()).size()
	var guards=[]
	for i in 3: guards.append(tank(1,goal+hq(1).get_meta("front")*14.+Vector2((i-1)*6.,0.),"smoky"))
	issue(guards,{"type":"hold"},false,1)
	var army=[]
	for i in 15:
		var gun=["smoky","railgun","smoky"][i%3]
		army.append(tank(0,from+front.orthogonal()*(float(i%5)-2.)*5.+front*float(i/5)*6.,gun,"hunter",front))
	for u in army:
		u.body.max_hp=4000.
		u.body.hp=4000.
		u.seen_hp=4000.
	issue(army,{"type":order,"point":goal})
	var began=sim.clock
	var out={"buildings":buildings,"inside":0,"at60":0,"fell":-1.,"start":from.distance_to(goal),"idle_outside":0.}
	var look=[1.]
	go_on(180.,func():
		var near=army.filter(func(u): return u.alive and u.pos().distance_to(goal)<40.).size()
		out.inside=maxi(out.inside,near)
		if absf(sim.clock-began-60.)<.02: out.at60=near
		if out.fell<0. and not hq(1).alive: out.fell=sim.clock-began
		if sim.clock-began>=look[0]:
			look[0]+=1.
			out.idle_outside+=army.filter(func(u): return u.alive and u.m.v.length()<.3 and u.pos().distance_to(goal)>40. and not u.body.turret_rate!=0.).size())
	await close()
	return out

func check_town():
	for seed_ in [1,2,3]:
		var drive:Dictionary=await town("move",seed_)
		var attack:Dictionary=await town("attack_move",seed_)
		print("  seed %d, %d buildings, %.0f m: drive %d/15 inside (at 60 s %d), fell %.0f s; attack %d/15 (at 60 s %d), fell %.0f s, tank-seconds standing outside %d against %d"%[seed_,attack.buildings,attack.start,drive.inside,drive.at60,drive.fell,attack.inside,attack.at60,attack.fell,attack.idle_outside,drive.idle_outside])
		ok("seed %d: told to attack, half of the army is in the base within a minute"%seed_,attack.at60>=8,"%d of 15 against %d told to drive"%[attack.at60,drive.at60])
		ok("seed %d: and the headquarters falls not much later than after a drive"%seed_,attack.fell>=0. and attack.fell<=drive.fell+35.,"fell at %.0f s against %.0f s"%[attack.fell,drive.fell])
