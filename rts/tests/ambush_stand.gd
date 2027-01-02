extends "res://rts/tests/economy_test.gd"
# Brief 462: does an ambush in a wood give the smaller squad the victory? Five tanks by a road against eight that drive along it,
# under rules S, the same ground with the trees and without them. Prints only, changes no number of the game.
#   auto/run.ps1 checkambush <gun>.<level>.<case>[-case].<pairs of battles>      e.g. railgun.3.open-corner-eyes.5
#   auto/run.ps1 checkambush table            what the hulls and the guns of the stand are worth
#   auto/run.ps1 checkambush circle.<gun>.<level>     a Raider driven round a Rail by orders, as a player would do it
#   auto/run.ps1 checkambush map.<name>       the trees of a map as the game plants them, one line for tools/mapgen/ambush.py
# The eight go by "attack_move" in two files. The Rail and the Nail of the five stand ("hold") 15 m from the road; the short guns wait
# 9 m from it and fall on the road when somebody they see is within 12 m or one of them is hurt. Cases:
#   open    no tree anywhere                 openeyes   the same, one of the five is a Raider on the other side of the road, 25 m off:
#                                            it sees 28 m, the others 20 m
#   corner  a wood hides them from the road up to the place where they stand; from there on the road is open
#   deep    a thin wood before them: one, two or three trees between each and the road
#   eyes    a thick wood before them, one of the five is that Raider
#   house   a thick wood, and a building behind it looks over the trees
# The eight pass by and drive on. After "_", several of them if need be: stop - they come to a stand on the road before the wood, as an army
# does that has found something to shoot at; hunt - they pass, but when they have been shot at for 3 s and see nobody they go for the place
# the shots come from, as a player would send them; move - the eight are only told to drive; night - the same at night (without it: by day); rail - the eight have the Rail; rich - the five are of the dearest hull and the eight
# of the one that makes both squads cost the same.
const RulesMode=preload("res://rts/rules_mode.gd")
const Senses=preload("res://rts/senses.gd")
const Shade_=preload("res://rts/shade.gd")
const LIMIT=75.
const EYES_AT=Vector2(-2.,-25.)
const HULLS=["wasp","hornet","hunter","viking","dictator","titan","mammoth"]
const GUNS=["railgun","smoky","freeze","shotgun"]
const STEP_=.04
var o:Vector2                # the middle of the road beside the ambush
var x_:Vector2               # along the road, the way the eight go
var y_:Vector2               # from the road to the five
var gone:=[]                 # trees of the map that stand in the way of the stand

func at(x:float,y:float)->Vector2: return o+x_*x+y_*y
func tanks(team:int)->Array: return sim.units_of(team).filter(func(u): return u.kind=="tank" and u.alive)

func go():
	var asked:Array=OS.get_cmdline_user_args()
	var q=(asked[0] if asked.size()>0 and asked[0]!="" else "railgun.0.open-corner.1").split(".")
	if q[0]=="map": map_name=q[1]
	elif not OS.has_environment("RTS_MAP"): map_name="wasteland"
	RulesMode.use("s")
	await stage()
	if q[0]=="map":
		await trees_of()
		print("END PASS ",passed," BAD ",failed)
		quit()
		return
	find_road()
	if q[0]=="table": await table()
	elif q[0]=="circle": await circles(q[1],int(q[2]))
	else: for name in q[2].split("-"): await series(q[0],int(q[1]),name,int(q[3]))
	ok("the stand has run",true)
	print("END PASS ",passed," BAD ",failed)
	quit()

# The flattest strip of 96 x 52 m without rocks and water, far from both headquarters; its trees are taken away.
func find_road():
	open("bare")
	var map=world.map
	var trees={}
	for t in sim.woods.list: trees[Vector2i((t.at/2.).round())]=true
	var best=INF
	for x in range(-80,81,8): for z in range(-80,81,8): for k in 8:
		o=Vector2(x,z)
		x_=Vector2.from_angle(k*PI/4.)
		y_=x_.orthogonal()
		if sim.bases.any(func(b): return b!=null and b.at.distance_to(o)<62.): continue
		var bad=0.
		var h:float=map.ground(o)
		for i in range(-48,49,4):
			for j in range(-26,27,4):
				var p=at(i,j)
				if not map.inside(p,3.) or absf(map.ground(p)-h)>.35 or sim.field.space(p)<1.: bad+=1. if trees.has(Vector2i((p/2.).round())) or _tree_near(p) else 6.
			if bad>=best: break
		if bad<best:
			best=bad
			gone=[o,x_,y_]
	o=gone[0]
	x_=gone[1]
	y_=gone[2]
	print("  road at ",o," along ",x_.snappedf(.01)," bad ",best," of 350, map ",map_name)
	await close()
func _tree_near(p:Vector2)->bool: return sim.woods.at(p,2.5)>=0

func table():
	open("bare")
	print("  hull | M | price M+E | strength | speed m/s | turn deg/s | sees m")
	for hull in HULLS: for level in [0,3]:
		var u=sim.spawn_tank(0,[hull,"smoky",level,level],at(0,8),x_)
		var part=purse().part_price("hull",hull)
		print("  %s | M%d | %s | %.0f | %.1f | %.0f | %.0f"%[hull,level,part,u.body.max_hp,u.m.top,rad_to_deg(u.m.get("turn") if u.m.get("turn")!=null else 0.),sim.day.day_range(u)])
		drop(u)
	print("  gun | M | price M+E | damage | reload s | range m | turret deg/s | damage a second")
	for gun in GUNS: for level in [0,3]:
		var u=sim.spawn_tank(0,["hunter",gun,level,level],at(0,8),x_)
		var t=u.body
		var s_=t.stats
		print("  %s | M%d | %s | %.1f | %.2f | %.1f | %.0f | %s"%[gun,level,purse().part_price("gun",gun),t.damage,float(s_.get("reload",0.)),t.weapon_range,float(s_.get("turret_turn_speed",0.)),s_.keys()])
		drop(u)
	await close()
# A match begins at dawn, and from dusk to dawn the flash of a shot shows the gunner through any wood (rts/day.gd): the hour stands still.
func hour(name:String):
	sim.day.mode=name
	sim.step(.001)
func drop(u):
	sim.forget(u)
	sim.fleet.remove(u.m)
	sim.fight.remove(u.c)
	u.body.hide()

# ---------- the wood ----------
func bald():
	var ids=[]
	for i in sim.woods.list.size():
		var d:Vector2=sim.woods.list[i].at-o
		if absf(d.dot(x_))<54. and d.dot(y_)>-34. and d.dot(y_)<36.: ids.append(i)
	sim.woods.clear(ids)
func plant(p:Vector2):
	var w=sim.woods
	var i:int=w.list.size()
	w.list.append({"at":p,"r":.91,"kind":0,"state":w.STANDS,"hp":w.strength(0),"since":0.,"back":0.,"near":[],"mark":null,"way":Vector2.ZERO})
	w.index(w.tree_cells,p,i)
	for j in w.around(w.tree_cells,p,14.): if j!=i and w.list[j].at.distance_to(p)<14.:
		w.list[i].near.append(j)
		w.list[j].near.append(i)
	if sim.vision and sim.vision.shade:
		var n:int=sim.vision.shade.add(p,world.map.ground(p))
		sim.vision.shade.stands[n]=0
	w.ground(i,true)
# Rows of trees along the road, as the groves of a map stand: 2,6 m apart, every other row shifted.
func belt(from:float,to:float,near:float,rows:int,lot:RandomNumberGenerator):
	for r in rows:
		var x:=from+(1.3 if r%2 else 0.)
		while x<=to:
			plant(at(x+lot.randf_range(-.35,.35),near+r*2.2+lot.randf_range(-.3,.3)))
			x+=2.6

# ---------- five against eight ----------
func price(hull:String,gun:String)->float: return purse().tank_price(hull,gun)+purse().tank_elements(hull,gun)
func series(gun:String,level:int,name:String,pairs:int):
	var mode:String=name.get_slice("_",0)
	var how:PackedStringArray=name.split("_").slice(1)
	var sum={"won":0,"lost":0,"kills":0.,"losses":0.,"before":0.,"free":0.,"sec":0.,"felled":0.,"hp5":0.,"hp8":0.}
	var costs=[0.,0.]
	for n in pairs*2:
		open("bare")
		hour("night" if "night" in how else "day")
		Senses.headless(sim)
		for hb in sim.bases: if hb!=null: hb.alive=false
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=(n/2)*1009+pair[1]+77
		var lot=RandomNumberGenerator.new()
		lot.seed=(n/2)*7919+13
		bald()
		sim.works.blocks.flush()
		var five:int=n%2
		var eight:int=1-five
		var foe_gun:="railgun" if "rail" in how else gun
		var hull5:="hunter"
		var hull8:="hunter"
		if "rich" in how:
			hull5="mammoth"
			var goal:=5.*price(hull5,gun)
			for h in HULLS: if absf(8.*price(h,foe_gun)-goal)<absf(8.*price(hull8,foe_gun)-goal): hull8=h
		costs=[5.*price(hull5,gun),8.*price(hull8,foe_gun)]
		var short_:=gun in ["freeze","shotgun"]
		var y:=9. if short_ else 15.
		match mode:
			"corner": belt(-34.,-1.,4.5,2 if short_ else 4,lot)
			"deep": for part in ([[-24.,0.],[9.,22.]] if short_ else [[-24.,22.]]): belt(part[0],part[1],4.5,1 if short_ else 2,lot)
			"eyes","house": for part in ([[-30.,0.],[9.,30.]] if short_ else [[-30.,30.]]): belt(part[0],part[1],4.5,2 if short_ else 4,lot)
		sim.works.blocks.flush()
		sim.field.flip()
		sim.field.flip()
		var gunners:=5
		if mode in ["eyes","openeyes"]:
			gunners=4
			sim.spawn_tank(five,["wasp",gun,level,level],at(EYES_AT.x,EYES_AT.y),y_)
		for k in gunners:
			var p:=at((k-(gunners-1)*.5)*4.2+lot.randf_range(-.4,.4)+(4. if mode=="corner" else (-7. if short_ else 0.)),y+lot.randf_range(-.4,.4)+(1.2 if k%2 else 0.))
			sim.spawn_tank(five,[hull5,gun,level,level],p,-y_)
		for k in 8: sim.spawn_tank(eight,[hull8,foe_gun,level,level],at(-46.+(k/2)*6.+lot.randf_range(-.6,.6),(k%2)*3.6-1.8+lot.randf_range(-.3,.3)),x_)
		var mine:=tanks(five)
		var them:=tanks(eight)
		if mine.size()!=5 or them.size()!=8:
			ok("%s: both squads stand"%name,false,"%d and %d"%[mine.size(),them.size()])
			await close()
			return
		issue(mine,{"type":"hold"},false,five)
		issue(them,{"type":"move" if "move" in how else "attack_move","point":at(6. if "stop" in how else 46.,0.)},false,eight)
		var full:=0.
		for u in them: full+=u.body.max_hp
		var hurt_before:=-1.       # what the eight had lost when they first saw one of the five
		var first_shot:=-1.
		var seen_t:=-1.
		var sprung:=false
		var hunted:=-1.
		var sent:=false
		while sim.clock<LIMIT and not tanks(0).is_empty() and not tanks(1).is_empty():
			if mode=="house": sim.vision.reveal(five,at(0.,y+9.),.5,26.)
			sim.step(STEP_)
			if short_ and not sprung and tanks(five).any(func(u): return u.body.hp<u.body.max_hp-.5 or tanks(eight).any(func(v): return v.pos().distance_to(u.pos())<12. and sim.visible_to(five,v))):
				sprung=true
				issue(tanks(five).filter(func(u): return u.body.hull_type!="wasp" or mode=="open"),{"type":"attack_move","point":at(3.,0.)},false,five)
			if hunted<0. and "hunt" in how and them.any(func(u): return u.body.hp<u.body.max_hp-.5): hunted=sim.clock+3.
			if "hunt" in how and hunted>0. and sim.clock>=hunted and not sent:
				sent=true
				if not mine.any(func(u): return u.alive and sim.visible_to(eight,u)): issue(tanks(eight),{"type":"attack_move","point":at(0.,y)},false,eight)
			if first_shot<0. and mine.any(func(u): return u.c!=null and u.c.shots>0): first_shot=sim.clock
			if first_shot<0. and short_ and them.any(func(u): return u.body.hp<u.body.max_hp-.5): first_shot=sim.clock
			if seen_t<0. and mine.any(func(u): return u.alive and sim.visible_to(eight,u)):
				seen_t=sim.clock
				hurt_before=full
				for u in them: if u.alive: hurt_before-=u.body.hp
			if "move" in how and sim.clock>20. and tanks(eight).all(func(u): return u.order.type=="idle"): break
		if seen_t<0.:
			seen_t=sim.clock
			hurt_before=full
			for u in them: if u.alive: hurt_before-=u.body.hp
		var a:=tanks(five)
		var b:=tanks(eight)
		sum.won+=int(b.is_empty())
		sum.lost+=int(a.is_empty())
		sum.kills+=8-b.size()
		sum.losses+=5-a.size()
		sum.before+=100.*hurt_before/full
		sum.free+=maxf(0.,seen_t-first_shot) if first_shot>=0. else 0.
		sum.sec+=sim.clock
		sum.felled+=sim.woods.felled
		for u in a: sum.hp5+=100.*u.body.hp/u.body.max_hp/5.
		for u in b: sum.hp8+=100.*u.body.hp/u.body.max_hp/8.
		await close()
	var m:=pairs*2.
	print("  AMBUSH %s M%d %s | five win %.0f%% | lose %.0f%% | killed %.1f of 8 | lost %.1f of 5 | strength left %.0f%% : %.0f%% | the eight hurt before they saw anybody %.0f%% | free fire %.1f s | %.0f s | felled %.1f | cost %.0f : %.0f"%[gun,level,name,100.*sum.won/m,100.*sum.lost/m,sum.kills/m,sum.losses/m,sum.hp5/m,sum.hp8/m,sum.before/m,sum.free/m,sum.sec/m,sum.felled/m,costs[0],costs[1]])

# ---------- round and round ----------
# The Raider and a Rail on a middle hull. "stand": the Raider stands at that distance; "click N": an order to drive to the next point of
# the ring every N seconds, as a player clicks; "queue": the whole ring ordered at once with the key of the queue held.
func circles(gun:String,level:int):
	print("  a Raider with %s M%d against a Rail on a Guard M%d: way | ring m | wins of 8 | strength left, Raider : Rail | shots of the Rail, hit | speed m/s | real distance m"%[gun,level,level])
	for way in ["stand","click .25","click .5","click 1.","queue"]: for ring in [4.5,6.,7.5]:
		var w=0
		var left=[0.,0.]
		var shots=0
		var hits=0
		var speed=0.
		var far=0.
		var count=0
		for n in 8:
			open("bare")
			hour("day")
			Senses.headless(sim)
			for hb in sim.bases: if hb!=null: hb.alive=false
			for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=n*1009+pair[1]+77
			bald()
			sim.works.blocks.flush()
			var c:=at(0.,11.)
			var a:float=n*TAU/8.
			var rail=sim.spawn_tank(1,["hunter","railgun",level,level],c,Vector2.from_angle(a+PI*.5))
			var me=sim.spawn_tank(0,["wasp",gun,level,level],c+Vector2.from_angle(a)*ring,Vector2.from_angle(a+PI*.5))
			issue([rail],{"type":"attack","target":me} if n%2 else {"type":"hold"},false,1)
			if way=="stand": issue([me],{"type":"hold"})
			elif way=="queue":
				for k in 20: issue([me],{"type":"move","point":c+Vector2.from_angle(a+(k+1)*PI/4.)*ring},k>0)
			var next:=0.
			var hp:float=me.body.hp
			while sim.clock<40. and me.alive and rail.alive:
				if way.begins_with("click") and sim.clock>=next:
					next+=float(way.get_slice(" ",1))
					var ahead:float=(me.pos()-rail.pos()).angle()+clampf(float(way.get_slice(" ",1))*me.m.top/ring*1.3,.7,1.6)
					issue([me],{"type":"move","point":rail.pos()+Vector2.from_angle(ahead)*ring})
				elif way=="queue" and me.idle():
					var from:float=(me.pos()-rail.pos()).angle()
					for k in 8: issue([me],{"type":"move","point":rail.pos()+Vector2.from_angle(from+(k+1)*PI/4.)*ring},k>0)
				var before:int=rail.c.shots
				sim.step(STEP_)
				shots+=rail.c.shots-before
				if me.body.hp<hp-5.: hits+=1
				hp=me.body.hp
				speed+=me.m.v.length()
				far+=me.pos().distance_to(rail.pos())
				count+=1
			w+=int(me.alive and not rail.alive)
			if me.alive: left[0]+=100.*me.body.hp/me.body.max_hp/8.
			if rail.alive: left[1]+=100.*rail.body.hp/rail.body.max_hp/8.
			await close()
		print("  CIRCLE %s M%d | %s | %.1f | %d | %.0f%% : %.0f%% | %d, %d | %.1f | %.1f"%[gun,level,way,ring,w,left[0],left[1],shots,hits,speed/count,far/count])

# The trees, the ground every 2 m and the half of the side, as one line: a run on GitHub keeps the lines with two spaces.
func trees_of():
	open("bare")
	var map=world.map
	var high=[]
	var half:int=map.data.size[0]*2
	for z in range(-half+1,half,2):
		var row=[]
		for x in range(-half+1,half,2): row.append(snappedf(map.ground(Vector2(x,z)),.1))
		high.append(row)
	print("  TREES ",JSON.stringify({"trees":map.trees.map(func(t): return [snappedf(t[0],.01),snappedf(t[1],.01),t[5]]),"ground":high,"half":half}))
	ok("the map %s is told"%map_name,map.trees.size()>0,"%d trees, %d of them hide"%[map.trees.size(),map.trees.filter(func(t): return t[5]<16).size()])
	await close()
