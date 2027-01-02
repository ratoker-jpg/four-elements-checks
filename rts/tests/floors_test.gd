extends "res://rts/tests/kit.gd"
# The third floor and a map of bases: auto/run.ps1 check_floors [ground|army|workers|fight|reach|srules|match1..[,..]], the map is RTS_MAP or "bases".
#   ground:  heights of the floors, one way home, stocks, places for houses, none on a ramp or at an edge
#   army:    a light, a middle and a heavy tank from one headquarters to the other over all the ramps, the time of the middle one
#   workers: harvesters and builders go to every base and come home
#   fight:   what is seen from where, the rule of height on all pairs of floors, a shot down from every edge
#   srules:  the rules of rts/balance/profile_s.json on this map: stocks, an outpost and two turrets at every base
#   match1:  two hard bots for a quarter of an hour, the number is the seed: who gets where, who stands on a ramp
#   reach:   how near to the foot of a cliff a barrel over its edge reaches; for any map, "RTS_MAP=duel" too
const Vision_=preload("res://rts/vision.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
var map

func _initialize(): go.call_deferred()

func go():
	if not OS.has_environment("RTS_MAP"): map_name="bases"
	var args=OS.get_cmdline_user_args()
	var parts=args[0].split(",") if args.size()>0 and args[0]!="" else PackedStringArray(["ground","army","workers","fight","reach"])
	await stage()
	map=world.map
	for part in parts:
		if part.begins_with("match"):
			test_match(int(part.trim_prefix("match")))
			await close()
			continue
		if part=="srules":
			if not FileAccess.file_exists("res://rts/balance/profile_s.json"):
				ok("skipped: this branch has no rules S",true)
				continue
			RulesMode.use("s")
			open("duel")
			test_srules()
			await close()
			RulesMode.use("")
			continue
		open("bare")
		call("test_"+part)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit()

func base_of(team:int,n:int)->Vector2:
	for q in map.data.bases: if int(q.seat)==team and int(q.n)==n: return map.pt(q.at)
	return Vector2.INF
func long(line:PackedVector2Array)->float:
	var sum=0.
	for i in line.size()-1: sum+=line[i].distance_to(line[i+1])
	return sum
func gate(team:int,far:=12.)->Vector2: return hq(team).at+hq(team).get_meta("front")*far
func reaches(a:Vector2,b:Vector2)->bool:
	var line=sim.field.route(a,b)
	return not line.is_empty() and line[-1].distance_to(b)<7.

func test_ground():
	var want={1:8.,2:4.,3:0.,4:4.,5:0.}
	var off=[]
	for t in 2: for n in want:
		var p=base_of(t,n)
		if absf(map.height_at(p)-want[n])>.01 or absf(map.ground(p)-want[n])>.01: off.append([t,n,map.height_at(p)])
	ok("every base lies on its floor",off.is_empty(),str(off))
	# the table of the match against the exact functions, all over the map
	var worst=0.
	var where=Vector2.ZERO
	for i in range(0,map.count,7):
		var p:Vector2=map.node(i)+Vector2(.13,.21)
		if not map.inside(p,1.): continue
		var d=absf(map.height_at(p)-map.ground(p))
		if d>worst:
			worst=d
			where=p
	ok("the quick height is the exact one",worst<.05,"%.3f at %s"%[worst,where])
	# nobody climbs out of the home or into it beside the ramp
	for t in 2:
		var home=[]
		var second=[]
		for r in map.ramps:
			if r.top.distance_to(base_of(t,1))<50. and r.base>0.: home.append(r)
			elif r.base==0. and r.top.distance_to(base_of(t,2))<75. and signf(r.top.x)==signf(base_of(t,2).x) and absf(r.top.x)>30.: second.append(r)
		ok("side %d: one ramp at home, one way out of the second base"%t,home.size()==1 and second.size()==1,"%d %d"%[home.size(),second.size()])
		var wall=func(r):
			var out=[]
			for x in range(-6,7): for y in range(0,int(r.long),2): out.append(r.top+r.down*y+r.side*x*2.)
			return out
		ok("side %d: with the ramp of the home shut there is no other way"%t,sim.field.route(gate(t),base_of(t,2),wall.call(home[0]))[-1].distance_to(base_of(t,2))>12. and reaches(gate(t),base_of(t,2)))
		ok("side %d: with the door of the second base shut nobody comes out"%t,sim.field.route(gate(t),Vector2.ZERO,wall.call(second[0]))[-1].distance_to(Vector2.ZERO)>30. and reaches(gate(t),Vector2.ZERO))
	# the stock is the one of the file, whatever the rules of the stock say
	var d=works.deposits
	var sums={}
	for q in map.data.bases: sums["%d/%d"%[q.seat,q.n]]=[roundi(d.list.filter(func(o): return o.at.distance_to(map.pt(q.at))<27.).reduce(func(a,o): return a+o.full,0.)),int(q.stock)]
	ok("every base has the raw of the map file",sums.values().all(func(v): return v[0]==v[1]),str(sums))
	var was=d.list.map(func(o): return o.full)
	d.cfg=d.cfg.duplicate(true)
	d.cfg.r2.on=true
	d.cfg.r2.stock_groups.on=true
	d.stock_home()
	ok("neither home_stock nor stock_groups counts it anew",d.list.map(func(o): return o.full)==was)
	ok("no endless deposit",d.list.all(func(o): return not o.endless))
	ok("one point, in the middle",sim.objects.pads.size()==1 and sim.objects.pads[0].at==Vector2.ZERO)
	# houses: everywhere on the floors, nowhere on a ramp or over an edge
	for t in 2: purse(t).tier=3
	rich(0,20000.,2000.)
	rich(1,20000.,2000.)
	var wrong=[]
	for r in map.ramps:
		for a in [2.,r.long*.5,r.long-2.]:
			var c=works.build.cell_of(r.top+r.down*a)
			if works.build.ground_reason(Rect2(works.build.centre(c)-Vector2.ONE*4.,Vector2.ONE*8.))=="": wrong.append(["ramp",r.top,a])
	var edges=0
	for i in range(0,map.count,41):
		if absf(map.peak[i])>.5 or not map.inside(map.node(i),6.): continue
		edges+=1
		if works.build.ground_reason(Rect2(map.node(i)-Vector2.ONE*4.,Vector2.ONE*8.))=="": wrong.append(["edge",map.node(i)])
	ok("no house on a ramp or across an edge of the third floor",wrong.is_empty() and edges>20,"%d places tried %s"%[edges,str(wrong.slice(0,3))])
	var list={1:["separator","separator","factory","factory","factory","powerplant","laboratory","workshop","powerplant","radar"],2:["outpost","separator","separator","factory","factory","factory","powerplant","market","turret","turret"],
		3:["outpost","separator","separator","turret","turret"],4:["outpost","separator","separator","turret","turret"],5:["outpost","separator","separator","turret","turret"]}
	for t in 2: for n in list:
		var stood=0
		var level=map.ground(base_of(t,n))
		var hung=[]
		for type in list[n]:
			var c=near(type,t,base_of(t,n),38. if n<3 else 30.)
			if c.x==-999: continue
			var u=put(t,type,c)
			if absf(u.body.position.y-level)>.3: hung.append([type,u.body.position.y])
			stood+=1
		ok("side %d, base %d: the houses find their places"%[t,n],stood==list[n].size() and hung.is_empty(),"%d of %d %s"%[stood,list[n].size(),str(hung)])
# As cell() of the kit, for a place far from the headquarters: what the rule of land says is not asked, only the ground and the neighbours.
func near(type:String,team:int,from:Vector2,far:float)->Vector2i:
	var b=works.build
	var best=INF
	var pick=Vector2i(-999,-999)
	var half=float(b.cfg.size[type][0])
	var mine=b.taken()
	for x in range(-10,11): for y in range(-10,11):
		var c=b.cell_of(from)+Vector2i(x,y)
		var at=b.centre(c)
		var d=at.distance_to(from)
		if d>=best or d>far: continue
		var r=Rect2(at-Vector2.ONE*half,Vector2.ONE*half*2.)
		if b.ground_reason(r)!="" or mine.any(func(q): return q[0].grow(1.).intersects(r) or q[1].intersects(r)): continue
		if not type in b.GATELESS:
			var yaw=maxf(0.,b.auto_yaw(team,type,c))
			var lane=b.apron(type,at,yaw)
			if b.ground_reason(lane.grow(-.6))!="" or mine.any(func(q): return q[0].intersects(lane)): continue
		best=d
		pick=c
	return pick

# How far a machine is from the ground under it, the tilt of the hull on a slope taken into account by the middle alone.
var deepest=[0.,""]
var highest=[0.,""]
var still={}
var stuck=[0.,""]
func watch(list:Array,dt:float):
	for u in list:
		var gap:float=u.body.position.y-map.height_at(u.pos())
		if gap<deepest[0]: deepest=[gap,"%s at %s"%[u.kind,u.pos().round()]]
		if gap>highest[0]: highest=[gap,"%s at %s"%[u.kind,u.pos().round()]]
		still[u.id]=still.get(u.id,0.)+dt if not u.m.arrived and u.m.v.length()<.3 and absf(u.m.spin)<.1 else 0.
		if still[u.id]>stuck[0]: stuck=[still[u.id],"%s at %s"%[u.kind,u.pos().round()]]
func fresh():
	deepest=[0.,""]; highest=[0.,""]; stuck=[0.,""]
	still.clear()
func told(who:String):
	ok(who+": nobody sinks and nobody hangs",deepest[0]>-.35 and highest[0]<.35,"%.2f %s, %.2f %s"%[deepest[0],deepest[1],highest[0],highest[1]])
	ok(who+": nobody stands on the way longer than 8 s",stuck[0]<=8.,"%.1f s %s"%stuck)

func test_army():
	fresh()
	var kits=[["wasp","smoky",0,0],["hunter","smoky",0,0],["titan","smoky",0,0],["mammoth","smoky",0,0]]
	var squads=[]
	var all=[]
	for t in 2:
		var front:Vector2=hq(t).get_meta("front")
		var side=Vector2(-front.y,front.x)
		var q=[]
		# both on one side: nobody shoots
		for i in 4: q.append(sim.spawn_tank(0,kits[i],gate(t,15.)+side*(i*5.-7.5),front))
		squads.append(q)
		all+=q
	var clock={}
	var at=[0.]
	var drive=func(goal:Callable,limit:float,what:String):
		for t in 2: issue(squads[t],{"type":"move","point":sim.field.settle(goal.call(t),3.)})
		at[0]=0.
		clock.clear()
		var spent=run(limit,func(): return all.all(func(u): return u.idle()),func(dt):
			at[0]+=dt
			watch(all,dt)
			for u in all: if u.idle() and not clock.has(u.id): clock[u.id]=at[0])
		var late=all.filter(func(u): return not u.idle() or u.pos().distance_to(goal.call(0 if u in squads[0] else 1))>22.)
		ok("tanks drive "+what,late.is_empty() and spent<limit,"%.0f s %s"%[spent,str(late.map(func(u): return [u.body.hull_type,u.pos().round()]))])
	drive.call(func(t): return gate(1-t,15.),150.,"from home to the other home")
	ok("from home to home, light, middle, heavy, the heaviest, both ways",true,str(range(4).map(func(i): return "%s %.0f and %.0f s"%[kits[i][0],clock.get(squads[0][i].id,-1.),clock.get(squads[1][i].id,-1.)])))
	for n in [5,4,3,2]: drive.call(func(t): return base_of(t,n).move_toward(base_of(t,n)*.9,8.),130.,"to base %d"%n)
	# each ramp by itself, up and down
	var left=[]
	for r in map.ramps:
		for way in [[r.top-r.down*7.,r.top+r.down*(r.long+7.)],[r.top+r.down*(r.long+7.),r.top-r.down*7.]]:
			var line=sim.field.route(way[0],way[1])
			if line.is_empty() or long(line)>r.long+32.: left.append([r.top,roundi(long(line))])
	ok("every ramp is the straight way up and down",left.is_empty(),str(left))
	told("tanks")

func test_workers():
	fresh()
	var crew=[[],[]]
	for t in 2:
		var out:Vector2=hq(t).get_meta("front")
		var flat=Vector2(-out.y,out.x)
		crew[t].append(sim.spawn_worker(t,"builder",gate(t,14.)+flat*5.,out))
		for i in 2: crew[t].append(sim.spawn_worker(t,"harvester",gate(t,14.+i*6.)-flat*4.,out))
	var all=crew[0]+crew[1]
	for n in [4,5,3,2,1]:
		for t in 2:
			var to=gate(t,16.) if n==1 else base_of(t,n).move_toward(base_of(t,n)*.9,8.)
			issue(crew[t],{"type":"move","point":sim.field.settle(to,2.5)},false,t)
		var spent=run(160.,func(): return all.all(func(u): return u.m.arrived and not u.m.goal.is_finite() or u.idle()),func(dt): watch(all,dt))
		var late=[]
		for t in 2:
			var to=gate(t,16.) if n==1 else base_of(t,n)
			for u in crew[t]: if u.pos().distance_to(to)>22.: late.append([u.kind,t,u.pos().round()])
		ok("harvesters and builders drive to base %d"%n,late.is_empty(),"%.0f s %s"%[spent,str(late)])
	told("workers")
	# and dig there: one goes down to the third base and brings a load up to the second
	rich(0,3000.,300.)
	purse(0).tier=2
	var c=near("separator",0,base_of(0,2),36.)
	put(0,"powerplant",cell("powerplant"))
	put(0,"separator",c)
	var h=crew[0][1]
	var deps=works.deposits.list.filter(func(o): return o.at.distance_to(base_of(0,2))<27.)
	issue([h],{"type":"gather","point":deps[0].at},false,0)
	var had=deps.reduce(func(a,o): return a+o.left,0.)
	var mined=purse(0).mined
	run(110.,func(): return purse(0).mined>mined,func(dt): watch([h],dt))
	ok("a harvester digs on the second floor and brings it in",deps.reduce(func(a,o): return a+o.left,0.)<had and purse(0).mined>mined,"%d taken"%int(had-deps.reduce(func(a,o): return a+o.left,0.)))

func test_fight():
	# heights of what is under fire: every pair of floors
	var p={2:base_of(0,1)+Vector2(14,14),1:base_of(0,2)+Vector2(14,0),0:Vector2(0,12)}
	var bad=[]
	for a in p: for b in p:
		var want=1. if a==b else (1.15 if a>b else .85)
		if absf(sim.height_damage(p[a],p[b])-want)>.001: bad.append([a+1,b+1,sim.height_damage(p[a],p[b])])
	ok("down 1.15, up 0.85, level 1 on all nine pairs of floors",bad.is_empty(),str(bad))
	# what eyes see: nobody looks up over an edge, everybody looks down
	var v=Vision_.from_map(map)
	var see=func(from:Vector2,to:Vector2)->bool:
		v.set_sources(0,PackedVector4Array([Vector4(from.x,from.y,40.,map.ground(from))]))
		v.refresh()
		return v.sees(0,to)
	# places by an edge: the third floor over the second (the south rim of the home), over the lowest ground (its east rim), the second over the first
	var pairs=[]
	for q in [["3 and 2",Vector2(-104,-64),Vector2(0,1)],["3 and 1",Vector2(-47,-102),Vector2(1,0)],["2 and 1",Vector2(-96,-9),Vector2(0,1)]]:
		var k:Vector2=q[1]
		# to the real edge of the cliff
		for i in 80:
			var g=q[1]+q[2]*(i*.25-10.)
			if map.ground(g)<map.ground(q[1]-q[2]*10.)-2.: k=g; break
		pairs.append([q[0],k-q[2]*6.,k+q[2]*8.,k,q[2]])
	for q in pairs:
		ok("floors %s: from above everything below is seen, from below nothing above"%q[0],see.call(q[1],q[2]) and not see.call(q[2],q[1]),"%.1f over %.1f"%[map.ground(q[1]),map.ground(q[2])])
	# the sight of the match is the same rule for tanks
	for q in pairs:
		# from the wall of 8 m a gun of 23 m has hardly a place left: nearer the barrel does not bend, farther it does not reach
		var up=sim.spawn_tank(0,["hunter","railgun" if q[0]=="3 and 1" else "smoky",0,0],sim.field.settle(q[1],1.6),q[4])
		var down=sim.spawn_tank(1,["hunter","smoky",0,0],sim.field.settle(q[3]+q[4]*(19. if q[0]=="3 and 1" else 13.),1.6),-q[4])      # nearer than 15 m to the foot of the high wall no barrel bends
		sim.sight=Callable()
		ok("floors %s: a tank below is a target, a tank above is none until a friend stands up there"%q[0],sim.fight.spotted(up.c,down.c) and not sim.fight.spotted(down.c,up.c),"y %.2f and %.2f"%[up.body.position.y,down.body.position.y])
		# and a real duel: the one above fires and hits
		up.m.team=0
		issue([up],{"type":"attack","target":down})
		var hp=down.body.hp
		sim.sight=func(_t,_u): return true
		run(14.,func(): return down.body.hp<hp)
		ok("floors %s: the one above hits the one below"%q[0],down.body.hp<hp,"%.0f of %.0f, they stand %.1f m apart"%[down.body.hp,hp,up.pos().distance_to(down.pos())])
		for u in [up,down]: sim.fight.damage(u.body,1e9,null)
		run(1.)

# Along every edge, each few metres: a tank as near behind it as it can stand, the target farther and farther from the foot.
func test_reach():
	var found={}
	var tanks={}
	for gun in ["smoky","railgun"]: tanks[gun]=sim.make_tank(0,["hunter",gun,0,0])
	for field in ([map.hi,map.peak] if map.three else [map.hi]):
		for at in edge_of(field): probe(at,tanks,found)
	for t in tanks.values(): t.queue_free()
	for what in found:
		var v=found[what]
		var hit=v.filter(func(d): return d>=0.)
		hit.sort()
		var some:bool=hit.size()>v.size()*.5 or not map.three
		ok("floors %s: a barrel over the edge reaches the ground below"%what,some,"%d places, in %d of them it does; from %.1f m off the edge at best, %.1f in the middle of the list"%[v.size(),hit.size(),hit[0] if hit else -1.,hit[hit.size()/2] if hit else -1.])
# A map from the cache has no outlines: the nodes where the field of an edge changes its sign, thinned.
func edge_of(field:PackedFloat32Array)->Array:
	var out=[]
	for z in range(12,map.gz-12,8): for x in range(12,map.gx-12):
		var k:int=z*map.gx+x
		if (field[k]>0.)!=(field[k+1]>0.): out.append(map.node(k))
	for x in range(12,map.gx-12,8): for z in range(12,map.gz-12):
		var k:int=z*map.gx+x
		if (field[k]>0.)!=(field[k+map.gx]>0.): out.append(map.node(k))
	return out
func probe(at:Vector2,tanks:Dictionary,found:Dictionary):
	if not map.inside(at,14.): return
	# which way is down, by the heights round the place
	var out=Vector2.ZERO
	for a in 16:
		var v=Vector2.from_angle(a*TAU/16.)
		out-=v*map.ground(at+v*3.)
	if out.length()<2.: return
	out=out.normalized()
	var top:float=map.ground(at-out*4.)
	var foot:float=map.ground(at+out*4.)
	if top-foot<3.5 or map.sample(map.slope_f,at+out*3.)>-1. : return
	var stand=Vector2.INF
	for i in range(3,24):
		if sim.field.space(at-out*i*.25)>=1.35:
			stand=at-out*i*.25
			break
	if not stand.is_finite(): return
	var what="%d and %d"%[roundi(top/4.)+1,roundi(maxf(foot,0.)/4.)+1]
	for gun in tanks:
		var tank=tanks[gun]
		var least=-1.
		for i in range(4,int(tank.weapon_range*4.)):
			var g=at+out*i*.25
			if stand.distance_to(g)>tank.weapon_range or not map.inside(g,3.): break
			if absf(map.ground(g)-foot)>.3: break
			if sim.field.space(g)<1.2: continue
			var eye=Vector3(stand.x,map.height_at(stand)+tank.height+.25,stand.y)
			var aim=Vector3(g.x,map.height_at(g)+1.,g.y)
			if rad_to_deg(atan2(map.height_at(stand)+tank.height-aim.y,stand.distance_to(g)))>float(sim.fight.cfg.elevation)*.97: continue
			if not sim.field.blocked(eye,aim).is_finite():
				least=i*.25
				break
		var key="%s (%s)"%[what,gun]
		if not found.has(key): found[key]=[]
		found[key].append(least)

func test_match(seed_:int):
	Economy.lifted=0
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	for team in 2: Bot.join(sim,team,"hard",seed_)
	fresh()
	var stood={}                     # unit -> seconds without moving on a ramp while it has somewhere to go
	var worst=[0.,""]
	var far=[{},{}]                  # the deepest place of the other side its tanks came to -> how many
	var onto=[0.]
	while sim.clock<900. and sim.winner<0:
		sim.step(DT)
		onto[0]+=DT
		if onto[0]<.5: continue
		onto[0]=0.
		for u in sim.units.values():
			if u.m==null or not u.alive or u.kind=="drone": continue
			var p:Vector2=u.pos()
			var on_:bool=map.ramps.any(func(r):
				var q=map.ramp_local(r,p)
				return q.x>0. and q.x<r.long and absf(q.y)<r.half)
			var halted:bool=on_ and not u.m.arrived and u.m.v.length()<.3 and absf(u.m.spin)<.1 and not (u.combat() and u.body.target!=null)
			stood[u.id]=stood.get(u.id,0.)+.5 if halted else 0.
			if stood[u.id]>worst[0]: worst=[stood[u.id],"%s of side %d at %s, minute %.1f"%[u.kind,u.team,p.round(),sim.clock/60.]]
			if not u.combat() or u.team>1: continue
			var foe:int=1-u.team
			for place in [["centre",Vector2.ZERO,22.],["second",base_of(foe,2),45.],["home",base_of(foe,1),38.]]:
				if p.distance_to(place[1])<place[2]: far[u.team].get_or_add(place[0],{})[u.id]=true
	var tell=far.map(func(q): return q.keys().map(func(k): return "%s %d"%[k,q[k].size()]))
	ok("seed %d: armies get to the other side"%seed_,far.any(func(q): return q.has("second")),"%.0f s, tanks that came to the centre, to the foe's second base, to his home: %s; winner %d"%[sim.clock,str(tell),sim.winner])
	ok("seed %d: nobody is stuck on a ramp"%seed_,worst[0]<=15.,"%.1f s %s"%worst)
	Economy.lifted=3

func test_srules():
	var d=works.deposits
	var off=[]
	for q in map.data.bases:
		var got=roundi(d.list.filter(func(o): return o.at.distance_to(map.pt(q.at))<27.).reduce(func(a,o): return a+o.left,0.))
		if got!=int(q.stock): off.append([q.seat,q.n,got])
	ok("S: every base holds what the map says",off.is_empty(),str(off))
	ok("S: the prices are those of S",float(sim.econ.price.outpost)==80.,str(sim.econ.price.outpost))
	for t in 2:
		rich(t,30000.,3000.)
		purse(t).gift=900
		put(t,"factory",cell("factory",t))
	var say=func(type:String,t:int,c:Vector2i)->String: return works.build.can_build(t,type,c,-1.,false)
	var bad=[]
	for t in 2: for n in range(1,6):
		var at=base_of(t,n)
		if n>1:
			var c=cell("outpost",t,at)
			if c.x==-999 or works.build.centre(c).distance_to(at)>14.:
				bad.append(["outpost",t,n,say.call("outpost",t,works.build.cell_of(at))])
				continue
			put(t,"outpost",c)
			run(.2)
		purse(t).tier=3
		for i in 2:
			var c=cell("turret",t,at)
			if c.x==-999: bad.append(["turret",t,n,i,say.call("turret",t,works.build.cell_of(at+Vector2(10,10)))])
			else: put(t,"turret",c)
		if n>1:
			for i in 2:
				var c=cell("separator",t,at)
				if c.x==-999: bad.append(["separator",t,n,i])
				else: put(t,"separator",c)
	ok("S: an outpost, two turrets and two separators stand at every base",bad.is_empty(),str(bad))
	ok("S: a third turret is refused",cell("turret",0,base_of(0,2)).x==-999,say.call("turret",0,works.build.cell_of(base_of(0,2)+Vector2(14,0))))
