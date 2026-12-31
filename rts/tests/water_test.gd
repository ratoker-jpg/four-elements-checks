extends "res://rts/tests/kit.gd"
# Headless check of the water: auto/run.ps1 check_water [speed,bridge,thermal,crowd,detour]
const Water=preload("res://rts/water.gd")
const SOUTH=Vector2(16,-30)      # the straight over the ford: about 29 m of water
const NORTH=Vector2(16,30)
const BRIDGE=Vector2(-54,36)
var water
var arena=Vector2.ZERO

func _initialize(): go.call_deferred()

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=["speed","bridge","thermal","crowd","detour"]
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for part in parts:
		var t=Time.get_ticks_msec()
		open("bare")
		water=sim.fleet.water
		if arena==Vector2.ZERO: find_arena()
		call("test_"+part)
		await close()
		print("  part ",part," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

# a long flat dry strip lying along x
func find_arena():
	var best=-INF
	for x in range(-70,71,2):
		for z in range(-70,71,2):
			var p=Vector2(x,z)
			var h=world.map.height_at(p)
			if h<0. or h>1.: continue
			var room=INF
			for dx in range(-22,23,2):
				for dz in [-4.,0.,4.]:
					var q=p+Vector2(dx,dz)
					room=minf(room,sim.field.space(q) if absf(world.map.height_at(q)-h)<.3 else 0.)
			if room>best:
				best=room
				arena=p

func machine(kind:String,p:Vector2,dir:Vector2,team:=0):
	var u
	if kind in ["builder","harvester"]:
		u=sim.spawn_worker(team,kind,p,dir)
		u.job.auto=false
	else: u=sim.spawn_tank(team,[kind,"smoky",3,3],p,dir)
	return u

# Drives a to b and returns the best speed, in water and out of it, and the seconds in water.
func ride(u,a:Vector2,b:Vector2,seconds:=40.)->Dictionary:
	var got={"wet":0.,"dry":0.,"time":0.,"in":-1.,"full":-1.,"left":INF}
	issue([u],{"type":"move","point":b})
	var clock=[0.]
	run(seconds,func(): return u.idle(),func(dt):
		clock[0]+=dt
		var m=u.m
		var v=m.v.length()
		if m.wet:
			got.time+=dt
			if got["in"]<0.: got["in"]=clock[0]
			if got.full<0. and m.wade<=water.cfg.speed+.001: got.full=clock[0]
			if m.wade<=water.cfg.speed+.001: got.wet=maxf(got.wet,v)
		elif m.wade>=.999: got.dry=maxf(got.dry,v/m.wade))
	got.left=u.pos().distance_to(b)
	return got

func gone(u):
	sim.fleet.remove(u.m)
	if u.c: sim.fight.remove(u.c)
	sim.forget(u)
	u.body.hide()

func test_speed():
	for kind in ["wasp","mammoth","builder","harvester"]:
		var u=machine(kind,arena-Vector2(20,0),Vector2.RIGHT)
		var land=ride(u,u.pos(),arena+Vector2(20,0))
		gone(u)
		var v=machine(kind,SOUTH,Vector2.DOWN)
		var ford=ride(v,SOUTH,NORTH)
		var share:float=ford.wet/maxf(.01,land.dry)
		ok("speed %s: ford to land is 0.80"%kind,absf(share-.8)<=.03,"land %.2f, ford %.2f m/s, ratio %.3f"%[land.dry,ford.wet,share])
		ok("speed %s: crosses the ford, full slow after %.2f s"%[kind,ford.full-ford["in"]],ford.left<3. and ford.full-ford["in"]>.15 and ford.full-ford["in"]<.5,"%.0f s in water, %.1f m from the goal"%[ford.time,ford.left])
		gone(v)

func test_bridge():
	for kind in ["wasp","mammoth"]:
		var u=machine(kind,arena-Vector2(20,0),Vector2.RIGHT)
		var land=ride(u,u.pos(),arena+Vector2(20,0))
		gone(u)
		var v=machine(kind,BRIDGE+Vector2(0,-24),Vector2.DOWN)
		var over=[0.]
		var wade=[1.]
		var deck=[0.]
		issue([v],{"type":"move","point":BRIDGE+Vector2(0,24)})
		run(30.,func(): return v.idle(),func(dt):
			if world.map.bridge_at(v.m.p):
				deck[0]=maxf(deck[0],v.m.v.length())
				if v.m.wet: over[0]+=dt
				wade[0]=minf(wade[0],v.m.wade))
		var share:float=deck[0]/maxf(.01,land.dry)
		ok("bridge %s: no slowing on the deck"%kind,over[0]==0. and wade[0]==1. and share>.9,"deck %.2f, land %.2f m/s"%[deck[0],land.dry])
		gone(v)

# Seconds until the heat of a standing tank is back to 0.
func settle_heat(u,from:float)->float:
	u.body.heat=from
	return run(20.,func(): return u.body.heat==0.)

# Seconds a tank under an unbroken stream needs to reach the limit.
func under(gun,u,limit:float)->float:
	u.body.heat=0.
	var t=0.
	while t<20. and absf(u.body.heat)<limit:
		sim.fight.stream(gun.c,u.body,false,DT)
		sim.fight.thermal(u.c,DT)
		u.body.hp=u.body.max_hp
		t+=DT
	return t

# Seconds of fire in one full canister and the heat it leaves on the target.
func canister(gun,u)->Array:
	u.body.heat=0.
	gun.body.reserve=1.
	gun.body.empty_lock=false
	var t=0.
	while t<20.:
		var active=gun.body.stream_time(true,false,DT)
		if active<=0.: break
		sim.fight.stream(gun.c,u.body,false,active)
		sim.fight.thermal(u.c,DT)
		u.body.hp=u.body.max_hp
		t+=active
	return [t,absf(u.body.heat)]

func test_thermal():
	var wet=machine("hunter",Vector2(16,-6),Vector2.DOWN)
	var dry=machine("hunter",arena,Vector2.RIGHT)
	var freeze=sim.spawn_tank(1,["hunter","freeze",3,3],arena+Vector2(18,0),Vector2.LEFT)
	var fire=sim.spawn_tank(1,["hunter","flamethrower",3,3],arena+Vector2(-18,0),Vector2.RIGHT)
	for u in [wet,dry,freeze,fire]: issue([u],{"type":"hold"},false,u.team)
	# the two shooters are only a source of the stream: they never fire by themselves here
	sim.fight.crews.erase(freeze.c)
	sim.fight.crews.erase(fire.c)
	run(.5)
	ok("thermal: one stands in the ford, one on land",wet.m.wet and not dry.m.wet)
	var cool_land=settle_heat(dry,1.)
	var cool_wet=settle_heat(wet,1.)
	ok("burning cools 1.5 times faster in water, not instantly",absf(cool_land/cool_wet-1.5)<.1 and cool_wet>1.,"land %.2f s, water %.2f s"%[cool_land,cool_wet])
	var thaw_land=settle_heat(dry,-1.)
	var thaw_wet=settle_heat(wet,-1.)
	ok("frozen thaws in water as on land",absf(thaw_land-thaw_wet)<.1,"land %.2f s, water %.2f s"%[thaw_land,thaw_wet])
	# the gain of cold itself: one step of the stream
	var gain=[]
	for u in [dry,wet]:
		u.body.heat=0.
		sim.fight.stream(freeze.c,u.body,false,DT)
		gain.append(-u.body.heat)
	ok("cold builds 1.25 times faster in water",absf(gain[1]/gain[0]-1.25)<.01,"per step %.4f and %.4f"%[gain[0],gain[1]])
	var ice_land=under(freeze,dry,.99)
	var ice_wet=under(freeze,wet,.99)
	ok("full frost in water is about 1.5 times quicker",absf(ice_land/ice_wet-1.5)<.1,"to full frost with thaw counted: land %.2f s, water %.2f s"%[ice_land,ice_wet])
	# 0.98: at the cap one step of cooling keeps the heat of a wet tank at 0.9875
	var burn_land=under(fire,dry,.98)
	var burn_wet=under(fire,wet,.98)
	ok("Firebird ignites a tank in water, slower than on land",wet.body.heat>=.98 and wet.body.burn_rate>0. and burn_wet>burn_land*1.5 and burn_wet<12.,"full burn: land %.2f s, water %.2f s"%[burn_land,burn_wet])
	# one full canister, as much as a Firebird can give without a pause
	var can_land=canister(fire,dry)
	var can_wet=canister(fire,wet)
	ok("one canister: the tank in water burns, weaker than on land",can_wet[1]>.5 and can_wet[1]<can_land[1],"%.1f s of fire: heat on land %.2f, in water %.2f"%[can_wet[0],can_land[1],can_wet[1]])
	var ice_can=canister(freeze,wet)
	print("  one Freeze canister %.1f s: heat in water %.2f"%[ice_can[0],ice_can[1]])
	# ignition: the first step of fire already leaves heat above 0
	for u in [dry,wet]:
		u.body.heat=0.
		var first=under(fire,u,.001)
		print("  ignites after %.2f s (%s)"%[first,"water" if u==wet else "land"])

# 24 tanks over the ford; counts new hull touches and the longest stand without progress.
# Four different rides: one ride alone is too much a matter of luck in a jam.
const RIDES=[[Vector2(12,-56),Vector2(-12,58),6.],[Vector2(-12,56),Vector2(12,-58),6.],[Vector2(12,-58),Vector2(-20,60),5.4],[Vector2(-20,58),Vector2(12,-60),5.4]]
func crowd(wading:bool,ride_:Array)->Dictionary:
	open("bare")
	water=sim.fleet.water
	if not wading:
		sim.fleet.water=null
		sim.fight.water=null
	var list=[]
	var hulls=["wasp","hornet","hunter","viking","titan","mammoth"]
	for i in 24:
		list.append(machine(hulls[i%6],ride_[0]+Vector2((i%4-1.5),(i/4-2.5)*signf(ride_[1].y))*ride_[2],Vector2(0,signf(ride_[1].y))))
	issue(list,{"type":"move","point":ride_[1]})
	var got={"touch":0,"soaked":0,"stand":0.,"arrived":0,"time":0.,"wet":0}
	var touching={}
	var anchor={}
	var still={}
	var wetted={}
	for u in list:
		anchor[u]=u.pos()
		still[u]=0.
	got.time=run(150.,func(): return list.all(func(u): return u.idle()),func(dt):
		for i in list.size():
			var u=list[i]
			var m=u.m
			if m.wet: wetted[u]=true
			if u.idle() or anchor[u].distance_to(m.p)>1.:
				anchor[u]=m.p
				still[u]=0.
			else:
				still[u]+=dt
				got.stand=maxf(got.stand,still[u])
			for j in range(i+1,list.size()):
				var n=list[j].m
				var deep=false
				if m.p.distance_squared_to(n.p)<36.:
					var a=m.dir*(m.half_l-m.half_w*.8)
					var b=n.dir*(n.half_l-n.half_w*.8)
					var q=Geometry2D.get_closest_points_between_segments(m.p-a,m.p+a,n.p-b,n.p+b)
					deep=q[0].distance_to(q[1])<m.half_w+n.half_w-.1
				var key=i*100+j
				if deep and not touching.get(key,false):
					got.touch+=1
					if m.wade<.999 or n.wade<.999: got.soaked+=1
				touching[key]=deep)
	got.arrived=list.filter(func(u): return u.idle() and u.pos().distance_to(ride_[1])<30.).size()
	got.wet=wetted.size()
	return got

func test_crowd():
	var all=[{"arrived":0,"stand":0.,"touch":0,"soaked":0,"wet":0},{"arrived":0,"stand":0.,"touch":0,"soaked":0,"wet":0}]
	for ride_ in RIDES:
		for wading in [false,true]:
			s.finish()
			var got=crowd(wading,ride_)
			var sum=all[int(wading)]
			sum.arrived+=got.arrived
			sum.touch+=got.touch
			sum.soaked+=got.soaked
			sum.wet+=got.wet
			sum.stand=maxf(sum.stand,got.stand)
			print("  ride %s to %s %s: arrived %d, stand %.1f s, touches %d, %.0f s"%[ride_[0],ride_[1],"water" if wading else "dry",got.arrived,got.stand,got.touch,got.time])
	var dry=all[0]
	var ford=all[1]
	ok("24 tanks, four rides: all over the ford",ford.arrived==96 and ford.wet>=80,"arrived %d of 96, %d of them waded (the rest took the dry way); without water arrived %d"%[ford.arrived,ford.wet,dry.arrived])
	ok("24 tanks: nobody stood longer than 10 s",ford.stand<=10.,"longest %.1f s, without water %.1f s"%[ford.stand,dry.stand])
	# touches in water or at its edge are the water's doing; the rest happen in parking, with and without it
	ok("24 tanks: no touches in the water or at its edge",ford.soaked==0,"%d; all touches on dry ground included: %d with water, %d without"%[ford.soaked,ford.touch,dry.touch])

# ---------- the dry way round ----------
func length(path:PackedVector2Array)->float:
	var n=0.
	for i in range(1,path.size()): n+=path[i-1].distance_to(path[i])
	return n
func wet_length(path:PackedVector2Array)->float:
	var n=0.
	for i in range(1,path.size()): n+=water.span(path[i-1],path[i])
	return n

# The path grid as it is without water, and back.
func set_weights(with_water:bool):
	var paths:AStarGrid2D=sim.field.paths
	for x in range(-55,56):
		for y in range(-55,56):
			var c=Vector2i(x,y)
			var p=Vector2(c)*2.
			if paths.is_point_solid(c) or not water.at(p): continue
			var w=1.+.35*maxf(0.,3.-sim.field.space(p))
			if world.map.footing(p)=="grass": w+=.3
			paths.set_point_weight_scale(c,maxf(w,water.cfg.land_dearest)*water.cfg.route if with_water else w)

func test_detour():
	var spots=[]
	for x in range(-80,81,6):
		for z in range(-60,61,6):
			var p=Vector2(x,z)
			if sim.field.space(p)>=3. and not water.at(p): spots.append(p)
	var best={}
	for a in spots:
		for b in spots:
			var d=a.distance_to(b)
			if a.y>=b.y or d<14. or d>50. or water.span(a,b)<6.: continue
			set_weights(false)
			var old=sim.field.route(a,b)
			set_weights(true)
			if old.size()<2 or old[-1].distance_to(b)>3. or wet_length(old)<8.: continue
			var new=sim.field.route(a,b)
			if new.size()<2 or new[-1].distance_to(b)>3. or wet_length(new)>.5: continue
			var more=length(new)/length(old)
			if more>1.4: continue
			if best.is_empty() or wet_length(old)/more>best.worth: best={"a":a,"b":b,"worth":wet_length(old)/more,"old":old,"new":new}
		if not best.is_empty() and best.worth>12.: break
	set_weights(true)
	ok("a short dry way round exists and is chosen",not best.is_empty(),"" if best.is_empty() else "%s to %s: through water %.0f m (%.0f wet), dry way %.0f m"%[best.a,best.b,length(best.old),wet_length(best.old),length(best.new)])
	if not best.is_empty():
		var u=machine("hunter",best.a,best.a.direction_to(best.new[mini(3,best.new.size()-1)]))
		var got=ride(u,best.a,best.b)
		ok("the driver keeps to the dry way",got.time<.3 and got.left<3.,"%.2f s in water, %.1f m from the goal"%[got.time,got.left])
		gone(u)
	# where the way round is long, the ford is still the road
	var v=machine("hunter",SOUTH,Vector2.DOWN)
	var over=ride(v,SOUTH,NORTH)
	ok("no dry way near: goes through the ford",over.time>1. and over.left<3.,"%.1f s in water"%over.time)
