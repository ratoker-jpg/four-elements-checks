extends RefCounted
# The takes of the film in their order. Each has a function of its name that puts the machines on the map and gives orders.
# Heights of the camera are absolute: low ground is 0, a plateau 4, water -1.
const Match=preload("res://rts/match.gd")
var d            # director
var sim
var world

static func seat(faction:String,hq:int)->Dictionary: return {"faction":faction,"hq":hq,"stance":"hold"}
static func line(a:Vector3,b:Vector3,k:float)->Vector3: return a.lerp(b,k)

static func all()->Array:
	return [
		{"name":"march","map":"duel","sides":[seat("green",1),seat("purple",3)],"lead":10.6,"long":5.,"sun":[-60.,-34.],"dust":.3,
			"cam":func(k,_t): return [line(Vector3(-63,2.5,61),Vector3(-62,1.9,58),k),line(Vector3(-51,.6,43),Vector3(-50,.6,45),k),42.]},
		{"name":"ford","map":"delta","sides":[seat("yellow",1),seat("purple",3)],"lead":6.,"long":5.,"sun":[40.,-36.],
			"cam":func(k,_t): return [line(Vector3(10.5,1.2,21.5),Vector3(11,.8,19.5),k),line(Vector3(13.5,-.6,2),Vector3(14.5,-.6,3),k),46.]},
		{"name":"snow_base","map":"pass","sides":[seat("cyan",1),seat("purple",3),seat("yellow",0),seat("green",2)],"floor":true,"lead":30.,"long":5.5,"sun":[-50.,-30.],"key":"ffecd4","dust":.6,"sky":["c8dcf0","3372b6","f3ece2"],
			"cam":func(k,_t): return [line(Vector3(-108,8,-101),Vector3(-112,7,-101),k),line(Vector3(-130,3,-131),Vector3(-131,3,-131),k),42.]},
		{"name":"snow_fight","map":"pass","sides":[seat("cyan",1),seat("purple",3),seat("yellow",0),seat("green",2)],"lead":7.,"long":5.,"sun":[-50.,-30.],"key":"ffecd4","dust":.45,"sky":["c8dcf0","3372b6","f3ece2"],
			"cam":func(k,_t): return [line(Vector3(-68,2.6,-25),Vector3(-65,2.1,-27),k),line(Vector3(-67,.9,-42),Vector3(-63,.9,-42),k),46.]},
		{"name":"sand_gate","map":"canyon","sides":[seat("yellow",1),seat("green",3)],"floor":true,"lead":22.,"long":4.4,"sun":[-40.,-36.],"key":"ffd8a0","dust":.6,
			"cam":func(k,_t): return [line(Vector3(-92,5.9,-41),Vector3(-90,5.5,-44),k),line(Vector3(-86,5.6,-66),Vector3(-85,5.6,-66),k),42.]},
		{"name":"sand_fight","map":"canyon","sides":[seat("yellow",1),seat("green",3)],"lead":8.,"long":7.,"sun":[-40.,-34.],"key":"ffd8a0","dust":.6,
			"cam":func(k,_t): return [line(Vector3(-31,3.,-4),Vector3(-34,2.6,-5.5),k),line(Vector3(-45,.8,-22),Vector3(-45,.8,-22),k),46.]},
		{"name":"lava_march","map":"crater","sides":[seat("purple",1),seat("cyan",3),seat("yellow",0),seat("green",2)],"lead":7.,"long":5.5,"sun":[-60.,-28.],"key":"ffbe84","sky":["ff9d5c","46509c","ffd9b0"],
			"cam":func(k,_t): return [line(Vector3(-119,6.6,143),Vector3(-117,6.,139),k),line(Vector3(-108,4.4,120),Vector3(-107,4.4,120),k),42.]},
		{"name":"wide","map":"delta","sides":[seat("green",1),seat("purple",3)],"lead":9.,"long":7.5,"sun":[50.,-38.],
			"cam":func(k,_t): return [line(Vector3(54,24,-42),Vector3(33,9.5,-23),smoothstep(0.,1.,k)),line(Vector3(9,0,3),Vector3(14,0,1),k),42.]},
	]

func _init(director):
	d=director
	sim=d.sim
	world=d.world

# ---------- hands ----------
func rank(team:int,at:Vector2,face:Vector2,kits:Array,cols:=3,side:=5.,back:=6.)->Array:
	var f=face.normalized()
	var r=Vector2(-f.y,f.x)
	var out=[]
	for i in kits.size():
		var u=sim.spawn_tank(team,kits[i],at+r*(i%cols-(cols-1)*.5)*side-f*(i/cols)*back,f)
		if u: out.append(u)
	return out
func order(team:int,list:Array,type:String,point:Vector2,queued:=false): sim.orders.issue(team,list,{"type":type,"point":point},queued)
# A column on a line of its own through the given points, with the road driving of the game.
func column(team:int,points:Array,kits:Array,gap:=7.)->Array:
	var names=[]
	for i in points.size():
		var key="film%d_%d"%[team,i]
		sim.cfg.nodes[key]=[points[i].x,points[i].y]
		names.append(key)
	var way=sim.road(names,0)
	var list=[]
	for i in kits.size():
		var s=clampi(int((kits.size()-1-i)*gap)+3,1,way.size()-2)
		var u=sim.spawn_tank(team,kits[i],way[s],(way[s+1]-way[s-1]).normalized())
		if u: list.append(u)
	sim.march(list.map(func(u): return u.m),names,0)
	d.watch.append(func(_dt): for u in list: if u.alive: u.anchor=u.pos())
	return list
func put(team:int,type:String,near:Vector2,yaw:=-1.):
	var best=INF
	var pick=null
	var b=sim.works.build
	var c0=b.cell_of(near)
	for x in range(-6,7): for y in range(-6,7):
		var c=c0+Vector2i(x,y)
		var away=b.centre(c).distance_to(near)
		if away<best and b.can_build(team,type,c,yaw,false)=="":
			best=away
			pick=c
	if pick==null:
		print("  no room for ",type)
		return null
	var u=sim.works.raise_building(team,type,b.centre(pick),yaw if yaw>=0. else maxf(0.,b.auto_yaw(team,type,pick)),sim.purses[team].price(type))
	u.progress=1.
	u.hp_left=u.full
	u.seen_hp=u.full
	u.body.set_build_progress(1.)
	sim.works.finished_building(u)
	print("  ",type," at ",u.at," yaw ",u.job.get("yaw",0))
	return u
func rich(team:int):
	sim.purses[team].earn(3000.)
	sim.purses[team].elements+=300.
func hq(team:int): return sim.bases[team]

# ---------- takes ----------
func march():
	column(0,[Vector2(-54,-34),Vector2(-54,10),Vector2(-54,54),Vector2(-40,64),Vector2(0,66)],
		[["wasp","smoky",3,3],["hunter","thunder",3,3],["viking","twins",3,3],["mammoth","vulcan",3,3],["titan","ricochet",3,3],["hornet","railgun",3,3],["dictator","thunder",3,3],["hunter","smoky",3,3],["viking","railgun",3,3]],6.5)

func ford():
	var a=rank(0,Vector2(14,-26),Vector2(0,1),[["hunter","smoky",3,3],["viking","thunder",3,3],["hornet","railgun",3,3],["dictator","twins",3,3],["wasp","smoky",3,3],["titan","shotgun",3,3]],2,6.,7.)
	order(0,a,"move",Vector2(20,34))

func snow_base():
	rich(0)
	for q in [["separator",Vector2(-112,-124)],["powerplant",Vector2(-148,-126)],["powerplant",Vector2(-150,-114)],["factory",Vector2(-114,-146)]]: put(0,q[0],q[1])
	for at in [Vector2(-150,-140),Vector2(-128,-120),Vector2(-140,-150),Vector2(-134,-116)]:
		sim.orders.issue(0,[sim.spawn_worker(0,"harvester",at,Vector2(0,1))],{"type":"gather"})
	rank(0,Vector2(-122,-108),Vector2(.6,1),[["hunter","railgun",3,3],["viking","thunder",3,3]],2)

func snow_fight():
	var a=rank(0,Vector2(-94,-42),Vector2(1,0),[["hunter","railgun",3,3],["viking","thunder",3,3],["hornet","smoky",3,3],["titan","vulcan",3,3],["dictator","freeze",3,3]],3)
	var b=rank(1,Vector2(-40,-38),Vector2(-1,0),[["hunter","twins",2,2],["viking","flamethrower",2,2],["wasp","smoky",1,1],["titan","ricochet",2,2],["mammoth","thunder",2,2]],3)
	order(0,a,"attack_move",Vector2(-64,-38))
	order(1,b,"attack_move",Vector2(-70,-38))

# The factories hand out tanks one after another, as in a match.
func sand_gate():
	rich(0)
	sim.purses[0].tier=3
	for at in [Vector2(-104,-72),Vector2(-104,-60),Vector2(-60,-94)]: put(0,"powerplant",at)
	var n=0
	for at in [Vector2(-72,-68),Vector2(-86,-64)]:
		var f=put(0,"factory",at,0.)
		if f==null: continue
		sim.orders.issue(0,[f],{"type":"rally","point":Vector2(-78-n*5,-37+n*1.)})
		for k in [["hunter","thunder"],["viking","twins"],["titan","vulcan"],["mammoth","shotgun"],["hunter","railgun"]]:
			var why=sim.orders.issue(0,[f],{"type":"produce","hull":k[0],"gun":k[1]}).reason
			if why: print("  ",why)
		n+=1

func sand_fight():
	var kits=[["hunter","railgun",3,3],["viking","thunder",3,3],["hornet","smoky",3,3],["titan","vulcan",3,3],["dictator","twins",3,3],["mammoth","shotgun",3,3],["wasp","flamethrower",3,3],["hunter","ricochet",3,3]]
	var a=rank(0,Vector2(-66,-22),Vector2(1,.1),kits,4)
	var b=rank(1,Vector2(-18,-13),Vector2(-1,-.1),kits,4)
	order(0,a,"attack_move",Vector2(-38,-17))
	order(1,b,"attack_move",Vector2(-46,-18))

func lava_march():
	column(0,[Vector2(-130,68),Vector2(-126,92),Vector2(-113,112),Vector2(-109,132),Vector2(-104,152)],[["mammoth","thunder",3,3],["titan","vulcan",3,3],["dictator","shotgun",3,3],["viking","flamethrower",3,3],["hunter","railgun",3,3],["titan","ricochet",3,3],["mammoth","twins",3,3]],7.)

func wide():
	var kits=[["hunter","railgun",3,3],["viking","thunder",3,3],["hornet","smoky",3,3],["titan","vulcan",3,3],["dictator","twins",3,3],["wasp","smoky",3,3],["mammoth","thunder",3,3],["hunter","ricochet",3,3]]
	order(0,rank(0,Vector2(14,-28),Vector2(0,1),kits,4),"attack_move",Vector2(15,2))
	order(1,rank(1,Vector2(8,36),Vector2(0,-1),kits,4),"attack_move",Vector2(15,-2))
