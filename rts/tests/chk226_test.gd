extends "res://rts/tests/t1fight.gd"
# Independent probe of the review 226: how the barrel of a rail and of a smoky follows a mark in the real match. Prints only.
const TICK:=1./60.
const OFF={"lead":false,"window":0.,"turn":0.,"far":0.,"only":[]}
var lane={}

func go():
	await stage()
	var parts=Array(OS.get_cmdline_user_args()[0].split(","))
	open("bare")
	find_arena()
	lane=find_lane()
	print("  arena ",arena," lane ",lane)
	await close()
	for name in parts: await call("p_"+name)
	print("END PASS 1 BAD 0")
	quit()

func begin_(on:bool):
	open("bare")
	aside()
	if not on: sim.fight.aim=OFF

func gun_of(u)->Dictionary: return {"acc":u.body.gun.turretTurnAcceleration,"lim":u.body.gun.turret_turn_speed}
func off_by(t,end:Vector3)->float:
	var local=t.visual.global_basis.orthonormalized().inverse()*(end-t.turret.global_position)
	return absf(wrapf(atan2(-local.x,-local.z)-t.turret.rotation.y,-PI,PI))
func aim_at(u)->Vector3: return sim.fight.body(u.body) if u.c else Vector3(u.pos().x,world.map.height_at(u.pos())+1.,u.pos().y)

# to and fro between two places, by plain drives
func ferry(u,a:Vector2,b:Vector2,st:Dictionary):
	if u.order.type!="idle" and st.has("n"): return
	st.n=st.get("n",0)+1
	issue([u],{"type":"move","point":a if st.n%2 else b},false,u.team)

# One watch: `each` is called before every step; the bearing error is of `mark.call()`.
func watch(shooter,mark:Callable,seconds:float,each:=Callable(),skip:=3.)->Dictionary:
	var t=shooter.body
	var g=gun_of(shooter)
	var q={"n":0,"on":0,"stop":0,"jump":0,"most":0.,"worst":0.,"sum":0.,"flips":0,"t":0.,"lost":0}
	var was:float=t.turret_rate
	var foe=null
	var shots0:int=shooter.c.shots
	var dealt0:float=shooter.c.dealt
	while q.t<seconds and sim.winner<0:
		if each.is_valid(): each.call(q.t)
		sim.step(TICK)
		q.t+=TICK
		var rate:float=t.turret_rate
		if q.t>skip:
			var m=mark.call()
			var err=off_by(t,aim_at(m))
			var half=atan2(m.body.width if m.c else 1.,t.position.distance_to(aim_at(m)))
			q.n+=1
			q.on+=int(err<half)
			q.sum+=err
			q.worst=maxf(q.worst,err)
			q.stop+=int(rate==0.)
			q.lost+=int(shooter.c.foe==null)
			var d:=absf(rate-was)
			q.most=maxf(q.most,d)
			q.jump+=int(d>g.acc*TICK*2.)
			if shooter.c.foe!=foe:
				if foe!=null: q.flips+=1
				foe=shooter.c.foe
		was=rate
	return {"on%":snappedf(100.*q.on/maxi(1,q.n),.1),"mean_deg":snappedf(rad_to_deg(q.sum/maxi(1,q.n)),.01),"worst_deg":snappedf(rad_to_deg(q.worst),.1),"stops%":snappedf(100.*q.stop/maxi(1,q.n),.1),
		"jumps":q.jump,"most_jump_deg_s":snappedf(rad_to_deg(q.most),.1),"foe_changes":q.flips,"no_foe%":snappedf(100.*q.lost/maxi(1,q.n),.1),"shots":shooter.c.shots-shots0,"dealt":roundi(shooter.c.dealt-dealt0)}

func say(title:String,q:Dictionary): print("  ROW ",title," ",JSON.stringify(q))

# ---------- a mark that drives across, turns round at the ends ----------
func p_cross():
	for gun in ["railgun","smoky"]: for hull in ["wasp","hunter"]: for d in [10.,15.]: for on in [true,false]:
		begin_(on)
		var me=tank(0,sim.field.settle(arena+Vector2(0,-8),1.5),gun,"hunter",0)
		var it=tank(1,sim.field.settle(arena+Vector2(-15,-8+d),1.5),"smoky",hull,0)
		it.c.look=1e9
		issue([me],{"type":"hold"})
		var st={}
		var q=watch(me,func(): return it,60.,func(_t): ferry(it,arena+Vector2(15,-8+d),arena+Vector2(-15,-8+d),st))
		say("cross %s vs %s %dm aim=%s"%[gun,hull,d,on],q)
		await close()

# ---------- the shooter itself drives and turns, the mark stands ----------
func p_self():
	for gun in ["railgun","smoky"]: for on in [true,false]:
		begin_(on)
		var me=tank(0,sim.field.settle(arena+Vector2(-10,-7),1.5),gun,"wasp",0)
		var it=tank(1,sim.field.settle(arena+Vector2(0,7),1.5),"smoky","mammoth",0)
		it.c.look=1e9
		issue([it],{"type":"hold"},false,1)
		var st={}
		say("self-driving %s aim=%s"%[gun,on],watch(me,func(): return it,60.,func(_t): ferry(me,arena+Vector2(12,-7),arena+Vector2(-12,-7),st)))
		await close()

# ---------- another mark by order, every five seconds; and a mark that vanishes and is back elsewhere ----------
func p_switch():
	for gun in ["railgun","smoky"]: for on in [true,false]:
		begin_(on)
		var me=tank(0,sim.field.settle(arena+Vector2(0,-7),1.5),gun,"hunter",0)
		var two=[tank(1,sim.field.settle(arena+Vector2(-14,6),1.5),"smoky","hunter",0),tank(1,sim.field.settle(arena+Vector2(14,6),1.5),"smoky","hunter",0)]
		for u in two:
			u.c.look=1e9
			issue([u],{"type":"hold"},false,1)
		var now=[-1]
		say("switch %s aim=%s"%[gun,on],watch(me,func(): return two[maxi(0,now[0])%2],60.,func(t):
			if int(t/5.)!=now[0]:
				now[0]=int(t/5.)
				issue([me],{"type":"attack","target":two[now[0]%2]})))
		await close()
		begin_(on)
		me=tank(0,sim.field.settle(arena+Vector2(0,-7),1.5),gun,"hunter",0)
		var it=tank(1,sim.field.settle(arena+Vector2(-14,5),1.5),"smoky","wasp",0)
		it.c.look=1e9
		issue([me],{"type":"hold"})
		var st={}
		# for .6 s of every five the gun has no mark at all
		say("pause %s aim=%s"%[gun,on],watch(me,func(): return it,60.,func(t):
			ferry(it,arena+Vector2(14,5),arena+Vector2(-14,5),st)
			if fmod(t,5.)<.6:
				me.c.foe=null
				me.c.look=.05))
		await close()

# ---------- the edge of the range: one ahead in and out of it, another behind within it ----------
func p_edge():
	for gun in ["railgun","smoky"]: for mode in ["stands out","in and out"]: for on in [true,false]:
		begin_(on)
		var at:Vector2=lane.a+lane.dir*14.
		var me=sim.spawn_tank(0,["hunter",gun,0,0],at,lane.dir)
		var reach:float=me.body.weapon_range
		if reach+4.>float(lane.len)-14.:
			print("  lane too short for ",gun," ",reach)
			await close()
			continue
		var back=tank(1,lane.a+lane.dir*2.,"smoky","hunter",0)
		var ahead=tank(1,at+lane.dir*(reach+1.2),"smoky","hunter" if mode=="stands out" else "wasp",0)
		for u in [back,ahead]: u.c.look=1e9
		issue([back],{"type":"hold"},false,1)
		issue([me],{"type":"hold"})
		var st={}
		var dist=[INF,0.]
		var q=watch(me,func(): return back,60.,func(_t):
			if mode!="stands out": ferry(ahead,at+lane.dir*(reach-3.),at+lane.dir*(reach+3.),st)
			var d:float=ahead.pos().distance_to(me.pos())
			dist[0]=minf(dist[0],d)
			dist[1]=maxf(dist[1],d))
		q.reach=reach
		q.ahead=[snappedf(dist[0],.1),snappedf(dist[1],.1)]
		q.hit_back=roundi(100000.-back.body.hp)
		q.hit_ahead=roundi(100000.-ahead.body.hp)
		say("edge %s, %s aim=%s"%[gun,mode,on],q)
		await close()

# ---------- a building, from a stand and on the drive, and a tank that comes by meanwhile ----------
func p_house():
	for gun in ["railgun","smoky"]: for mode in ["stand","drive","guest"]: for on in [true,false]:
		open("bare")
		if not on: sim.fight.aim=OFF
		var h=hq(1)
		h.full=1e9
		h.hp_left=1e9
		h.seen_hp=1e9
		var front:Vector2=h.get_meta("front")
		var side:Vector2=front.orthogonal()
		var at:Vector2=sim.field.settle(h.at+front*22.,2.)
		var me=sim.spawn_tank(0,["hunter",gun,0,0],at,front)
		me.body.max_hp=1e5
		me.body.hp=1e5
		if mode!="drive": issue([me],{"type":"hold"})
		var st={}
		var guest=[null]
		var q=watch(me,func(): return guest[0] if guest[0] else h,60.,func(t):
			if mode=="drive": ferry(me,sim.field.settle(at+side*7.,2.),sim.field.settle(at-side*7.,2.),st)
			if mode=="guest" and t>20. and guest[0]==null:
				guest[0]=tank(1,sim.field.settle(at+side*9.+front*5.,2.),"smoky","wasp",0)
				guest[0].c.look=1e9
			if guest[0]: ferry(guest[0],sim.field.settle(at-side*9.+front*5.,2.),sim.field.settle(at+side*9.+front*5.,2.),st))
		q.house=roundi(1e9-h.hp_left)
		say("house %s %s aim=%s"%[gun,mode,on],q)
		await close()

# ---------- finding 3 of 229: a harvester that drives across, against a tank on the same road ----------
func p_worker():
	for d in [10.,15.]: for gun in ["smoky","railgun","twins","thunder","ricochet"]: for kind in ["harvester","wasp"]:
		begin_(true)
		var me=tank(0,sim.field.settle(arena+Vector2(0,-8),1.5),gun,"hunter",0)
		var from=sim.field.settle(arena+Vector2(-15,-8+d),1.5)
		var it
		if kind=="harvester":
			it=harvester(from,1)
			it.full=1e6
			it.hp_left=1e6
			it.seen_hp=1e6
		else:
			it=tank(1,from,"smoky",kind,0)
			it.c.look=1e9
		issue([me],{"type":"hold"})
		var st={}
		var far=[0.]
		var last=[it.pos()]
		var q=watch(me,func(): return it,60.,func(_t):
			ferry(it,arena+Vector2(15,-8+d),arena+Vector2(-15,-8+d),st)
			far[0]+=it.pos().distance_to(last[0])
			last[0]=it.pos())
		q.mean_speed=snappedf(far[0]/60.,.1)
		q.harm=roundi((1e6-it.hp_left) if kind=="harvester" else 1e5-it.body.hp)
		say("worker %s %dm vs %s"%[gun,d,kind],q)
		await close()

# ---------- a match that is won, driven by the frames of the game ----------
func p_won():
	for spread_ in [false,true]: for dt in [.004,1./60.,.05,.12]:
		open("duel")
		sim.spread=spread_
		for i in 60: sim.frame(1./60.)
		var h=hq(1)
		h.hp_left=1.
		var me=sim.spawn_tank(0,["hunter","smoky",0,0],sim.field.settle(h.at+h.get_meta("front")*20.,2.),-h.get_meta("front"))
		var n=0
		while sim.winner<0 and n<20000:
			sim.frame(dt)
			n+=1
		var at:float=sim.clock
		var worst=0
		for i in 600:
			var t0=Time.get_ticks_usec()
			sim.frame(dt)
			worst=maxi(worst,Time.get_ticks_usec()-t0)
		print("  ROW won spread=",spread_," dt=",snappedf(dt,.001)," winner ",sim.winner," after ",n," frames; 600 more frames came back, longest ",worst," us, clock moved ",sim.clock-at,", half done ",sim.half_done)
		await close()
