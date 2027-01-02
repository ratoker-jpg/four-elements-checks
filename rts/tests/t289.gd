extends "res://rts/tests/kit.gd"
# Brief 289, Raider and Corsair. Headless: -s rts/tests/t289.gd -- <part,part> [old physics.json]
#   runs   four courses on an empty field, the drive of the tank itself with the steering of the fleet, before and after
#   real   the same straight of 40 m in a match, to see that "runs" does not lie
#   group  an order to both: how far the Raider gets ahead
#   climb  a Corsair up to high ground, and off again from the middle of the way
#   hit    a Raider drives up to a Corsair, shoots and leaves
#   stuck  three Corsairs from base to base and back, past the narrow place at (-64,-66)
const DT60=1./60.
var arena:=Vector2.ZERO
var old:Dictionary={}
var fresh:Dictionary={}

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var parts=Array((args[0] if args.size() else "runs").split(","))
	fresh=Tank.cfg.hulls.duplicate(true)
	if args.size()>1: old=JSON.parse_string(FileAccess.get_file_as_string(args[1])).hulls
	if "runs" in parts: runs()
	if parts.any(func(p): return p!="runs"):
		await stage()
		for name in parts:
			if name=="runs": continue
			open("bare")
			if arena==Vector2.ZERO: find_arena()
			await call("test_"+name)
			await close()
	print("END PASS ",passed," BAD ",failed)
	quit()

# ---------- an empty field: no map, no neighbours ----------
const COURSES={"straight 60":[[0,-60]],"straight 120":[[0,-120]],
	"zigzag 4x90":[[0,-20],[20,-20],[20,-40],[40,-40],[40,-60]],"turn back 40":[[0,40]]}
func runs():
	var table={}
	for book in ([["before",old]] if not old.is_empty() else [])+[["after",fresh]]:
		Tank.cfg.hulls=book[1]
		for hull in ["wasp","hornet"]:
			for name in COURSES:
				table["%s/%s/%s"%[name,hull,book[0]]]=course(hull,0,COURSES[name])
	Tank.cfg.hulls=fresh
	for name in COURSES:
		var line="%-13s"%name
		for when in ["before","after"]:
			if not table.has("%s/wasp/%s"%[name,when]): continue
			var w:float=table["%s/wasp/%s"%[name,when]]
			var h:float=table["%s/hornet/%s"%[name,when]]
			line+="  %s: Raider %5.2f s, Corsair %5.2f s (%+.0f %%)"%[when,w,h,(h/w-1.)*100.]
		print(line)
	for hull in ["wasp","hornet"]:
		for level in 4:
			var h:Dictionary=fresh[hull][str(level)]
			var run:=Tank.run_up(h)
			print("run up %s M%d: %.2f s, %.1f m, full %.1f m/s"%[hull,level,run.x,run.y,h.maxSpeed])

# The steering of the fleet (auto/fleet.gd): the wished way smoothed, the point 8 m ahead, slower near the goal.
func course(hull:String,level:int,points:Array)->float:
	var t=Tank.new()
	t.hull_type=hull
	t.turret_type="smoky"
	t.hull_mod=level
	t._configure()
	var p:=Vector2.ZERO
	var at:=0
	var aim:=Vector2.ZERO
	var time:=0.
	while time<90.:
		var goal:=Vector2(points[at][0],points[at][1])
		var last:=at==points.size()-1
		var to:=p.distance_to(goal)
		if last and to<1.: break
		if not last and to<3.:
			at+=1
			continue
		var wish:=p.direction_to(goal)
		aim=wish if aim==Vector2.ZERO or aim.dot(wish)<-.2 else aim.lerp(wish,1.-exp(-DT60*5.)).normalized()
		var cap:float=t.h.maxSpeed
		if last and to<7.: cap=minf(cap,1.2+sqrt(maxf(0.,to-.6)*5.))
		var next:=p+aim*8.
		t.order(Vector3(next.x,0,next.y),cap)
		t.move_body(DT60)
		p=Vector2(t.position.x,t.position.z)
		time+=DT60
	t.free()
	return time

# ---------- in a match ----------
func find_arena():
	var best=-INF
	var map=world.map
	for x in range(-70,71,2):
		for z in range(-70,71,2):
			var p=Vector2(x,z)
			var h=map.height_at(p)
			if h<0. or h>1.: continue
			var room=INF
			for dx in range(-22,23,2):
				for dz in [-6.,-3.,0.,3.,6.]:
					var q=p+Vector2(dx,dz)
					room=minf(room,sim.field.space(q) if absf(map.height_at(q)-h)<.3 else 0.)
			if room>best:
				best=room
				arena=p
	print("arena ",arena," room ",snappedf(best,.1))

func unit(team:int,at:Vector2,hull:String,gun:="smoky",dir:=Vector2.RIGHT):
	return sim.spawn_tank(team,[hull,gun,0,0],at,dir)

func test_real():
	for hull in ["wasp","hornet"]:
		var u=unit(0,arena+Vector2(-20,0),hull)
		var goal:=arena+Vector2(20,0)
		issue([u],{"type":"move","point":goal})
		var half:=[-1.]
		var clock:=[0.]
		var time=run(30.,func(): return u.pos().distance_to(goal)<1.,func(dt):
			clock[0]+=dt
			if half[0]<0. and u.pos().distance_to(goal)<20.: half[0]=clock[0])
		print("real 40 m %s: %.2f s (20 m at %.2f s), replica %.2f s"%[hull,time,half[0],course(hull,0,[[0,-40]])])
		sim.forget(u)
		sim.fleet.remove(u.m)
		u.body.hide()

# An order to a Raider and a Corsair from one line: the lead of the Raider, and the same with the holding off.
func test_group():
	for holding in [false,true]:
		var whom:Dictionary=sim.book.move.wait_for.duplicate()
		if not holding: sim.book.move.wait_for={}
		var a=unit(0,arena+Vector2(-21,-3),"wasp")
		var b=unit(0,arena+Vector2(-21,3),"hornet")
		var goal:=arena+Vector2(21,0)
		issue([a,b],{"type":"move","point":goal})
		var lead:=[0.,0.,99.]          # most metres ahead, biggest drop of speed in one step, slowest of the Raider under way
		var was:=[0.]
		var time=run(30.,func(): return a.idle() and b.idle(),func(_dt):
			lead[0]=maxf(lead[0],b.pos().distance_to(b.order.get("point",b.pos()))-a.pos().distance_to(a.order.get("point",a.pos())))
			var v:float=a.body.speed
			if a.pos().distance_to(goal)>10.:
				lead[1]=maxf(lead[1],was[0]-v)
				if was[0]>3.: lead[2]=minf(lead[2],v)
			was[0]=v)
		print("group, holding %s: Raider ahead by %.1f m at most, sharpest drop %.2f m/s a step, slowest after start %.1f m/s, both there in %.1f s"%[holding,lead[0],lead[1],lead[2],time])
		if holding: ok("the Raider does not run away: under 10 m",lead[0]<10.,"%.1f m"%lead[0])
		sim.book.move.wait_for=whom
		for u in [a,b]:
			sim.forget(u)
			sim.fleet.remove(u.m)
			u.body.hide()
	var one=unit(0,arena+Vector2(-21,0),"wasp")
	var two=unit(0,arena+Vector2(-21,4),"wasp")
	issue([one,two],{"type":"move","point":arena+Vector2(21,0)})
	var top:=[0.]
	run(30.,func(): return one.idle(),func(_dt): top[0]=maxf(top[0],one.body.speed))
	ok("Raiders alone go at full speed",top[0]>11.9,"%.1f m/s"%top[0])

# Every flat spot of high ground that can be driven to from the arena.
func test_climb():
	var map=world.map
	var tops:=[]
	for x in range(-64,65,8):
		for z in range(-64,65,8):
			var p=Vector2(x,z)
			if map.height_at(p)<1.5 or sim.field.space(p)<2.5: continue
			if tops.any(func(q): return q.distance_to(p)<20.): continue
			tops.append(p)
	var done:=0
	var asked:=0
	var halfway:=0
	for top in tops.slice(0,5):
		var from=sim.field.settle(top.move_toward(Vector2.ZERO,28.),2.5)
		var line=sim.field.route(from,top)
		if line.is_empty() or line[-1].distance_to(top)>3.: continue
		asked+=1
		var u=unit(0,from,"hornet","smoky",from.direction_to(top))
		issue([u],{"type":"move","point":top})
		var low:float=map.height_at(from)
		var high:float=map.height_at(top)
		var stopped:=[false]
		run(45.,func(): return u.idle(),func(_dt):
			# half the way up: stopped there and sent again, from rest on the slope
			var h:float=map.height_at(u.pos())
			if not stopped[0] and h>lerpf(low,high,.5):
				stopped[0]=true
				issue([u],{"type":"stop"})
				u.body.speed=0.
				issue([u],{"type":"move","point":top}))
		var there:bool=u.pos().distance_to(top)<4.
		done+=int(there)
		halfway+=int(stopped[0])
		print("climb to ",top," (",snappedf(high,.1)," m from ",snappedf(low,.1),"): ",("there" if there else "NOT THERE, %.1f m short"%u.pos().distance_to(top)),", restarted on the way ",stopped[0])
		sim.forget(u)
		sim.fleet.remove(u.m)
		u.body.hide()
	ok("a Corsair gets to every high place it was sent",asked>0 and done==asked,"%d of %d, %d restarted on the slope"%[done,asked,halfway])

# Three Corsairs: from the own base past (-64,-66) to the other base and back. The longest a machine stands on the way.
func test_stuck():
	const NARROW:=Vector2(-64,-66)
	for when in ([["before",old]] if not old.is_empty() else [])+[["after",fresh]]:
		Tank.cfg.hulls=when[1]
		var bases:Array=sim.bases.filter(func(b): return b!=null)
		var front:Vector2=bases[0].get_meta("front")
		var home:Vector2=sim.field.settle(bases[0].at+front*15.,3.)
		var away:Vector2=sim.field.settle(bases[1].at+bases[1].get_meta("front")*15.,3.)
		var units:=[]
		for i in 3: units.append(unit(0,sim.field.settle(home+front.orthogonal()*(i*5.-5.),2.5),"hornet","smoky",front))
		var goals:=[sim.field.settle(NARROW,2.5),away,home]
		for k in 3: issue(units,{"type":"move","point":goals[k]},k>0)
		var still:={}
		var worst:=[0.,""]
		var near:={}
		var time=run(240.,func(): return units.all(func(u): return u.idle()),func(dt):
			for u in units:
				var m=u.m
				near[u]=minf(near.get(u,INF),m.p.distance_to(goals[0]))
				still[u]=still.get(u,0.)+dt if not u.idle() and not m.pinned and m.v.length()<.3 and absf(m.spin)<.1 else 0.
				if still[u]>worst[0]: worst=[still[u],str(m.p.round())])
		var there:=units.filter(func(u): return u.idle() and u.pos().distance_to(home)<15.).size()
		var passed:=units.filter(func(u): return near[u]<8.).size()
		print("stuck, %s: back home %d of 3, past the narrow place %d of 3, longest stand %.1f s at %s, %.1f s"%[when[0],there,passed,worst[0],worst[1],time])
		if when[0]=="after":
			ok("three Corsairs go there and back past (-64,-66)",there==3 and passed==3,"back %d, past %d"%[there,passed])
			ok("none of them stands longer than 10 s on the way",worst[0]<=10.,"%.1f s"%worst[0])
		Tank.cfg.hulls=fresh
		for u in units:
			sim.forget(u)
			sim.fleet.remove(u.m)
			if u.c: sim.fight.remove(u.c)
			u.body.hide()

# Raider with Gvozd against Corsair, both M0: drive in to CLOSE, shoot once from there, leave. Averages over a few starts.
const CLOSE:=10.
func test_hit():
	for gun in ["smoky","railgun"]:
		for when in ([["before",old]] if not old.is_empty() else [])+[["after",fresh]]:
			var sum:={"dealt":0.,"taken":0.,"shots":0,"close":0,"back":0,"speed":0.,"time":0.}
			const TIMES:=6
			for k in TIMES:
				Tank.cfg.hulls=when[1]
				var foe=unit(1,arena+Vector2(16,0),"hornet",gun,Vector2.LEFT)
				var me=unit(0,arena+Vector2(-21,k%3*1.5-1.5),"wasp")
				if when[0]=="before":
					me.body.max_hp=129.6
					me.body.hp=129.6
					foe.body.max_hp=151.2
					foe.body.hp=151.2
				sim.drill.start(foe,{"type":"hold"})
				var home:Vector2=me.pos()
				issue([me],{"type":"move","point":arena+Vector2(8,0)})
				var start_hp:float=me.body.hp
				var foe_hp:float=foe.body.hp
				var clock:=[0.,false,0.,0]      # time, turned back, speed at the close shot, shots before this step
				run(20.,func(): return me.body.hp<=0. or clock[1] and me.pos().distance_to(home)<3.,func(dt):
					clock[0]+=dt
					var shots:int=me.c.shots if me.c else 0
					if not clock[1] and shots>clock[3] and me.pos().distance_to(foe.pos())<CLOSE:
						clock[1]=true
						clock[2]=me.body.speed
						issue([me],{"type":"move","point":home})
					clock[3]=shots)
				sum.dealt+=foe_hp-maxf(0.,foe.body.hp)
				sum.taken+=start_hp-maxf(0.,me.body.hp)
				sum.shots+=me.c.shots if me.c else 0
				sum.close+=int(clock[1])
				sum.speed+=clock[2]
				sum.time+=clock[0]
				sum.back+=int(me.body.hp>0. and clock[1])
				Tank.cfg.hulls=fresh
				for u in [me,foe]:
					if u.alive:
						sim.forget(u)
						sim.fleet.remove(u.m)
						if u.c: sim.fight.remove(u.c)
					u.body.hide()
			print("hit and run vs Corsair with %s, %s: Raider dealt %.0f, took %.0f, %.1f shots, close shot in %d of %d at %.1f m/s, got back %d of %d, %.1f s"%[gun,when[0],sum.dealt/TIMES,sum.taken/TIMES,float(sum.shots)/TIMES,sum.close,TIMES,sum.speed/maxi(1,sum.close),sum.back,TIMES,sum.time/TIMES])
