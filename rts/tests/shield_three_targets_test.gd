extends SceneTree
# Real ward.gd commands with fake state; no Match or game, both seats.
const Ward=preload("res://rts/late_ward.gd")
class Purse:
	var minerals=200.
	var elements=40.
	var low=false
	func deficit()->bool: return low
	func tank_price(_h,_g)->float: return 60.
class Tech:
	func built_gain(b,key,neutral=0.): return b.job.get(key,neutral)
	func refitting(b)->bool: return bool(b.job.get("refitting",false))
	func speed(_b)->float: return 1.
class Crew:
	var team
	var tank={"hp":100.,"max_hp":100.}
	func _init(n:int): team=n
class Unit:
	var id:int
	var team:int
	var kind:String
	var alive=true
	var progress=1.
	var job={}
	var c
	var body={"hull_type":"wasp","turret_type":"smoky","hull_mod":0,"turret_mod":0}
	func _init(id_:int,team_:int,kind_:String):
		id=id_;team=team_;kind=kind_
		if kind=="tank": c=Crew.new(team)
	func combat()->bool: return kind=="tank"
class Sim:
	var diagnostic_full:Callable
	var units={}
	var purses=[Purse.new(),Purse.new()]
	var works={"tech":Tech.new()}
	var clock=0.
	var blind=true
	func add(u): units[u.id]=u
class Late:
	signal event(team,what,u)
	var sim=Sim.new()
	var cfg
	func _init():
		cfg=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).late
	func standing(team:int,kind:String)->Array:
		return sim.units.values().filter(func(u):return u.team==team and u.alive and u.kind==kind and u.progress>=1.)
	func works(_b)->bool: return true
var n=0
var bad=0
func ok(label:String,yes:bool):
	n+=1
	if not yes:
		bad+=1
		push_error(label)
func run_case(flag:bool,team:int,wide:int,hard:float):
	var l=Late.new()
	l.cfg.shield.three_targets=flag
	var sim=l.sim
	var w=Ward.new(l)
	var g=Unit.new(1,team,"shield")
	g.job.tanks=wide
	g.job.strength=hard
	sim.add(g)
	var tanks=[]
	for i in 8:
		var u=Unit.new(10+i,team,"tank")
		tanks.append(u)
		sim.add(u)
	var foe=Unit.new(100,1-team,"tank")
	sim.add(foe)
	var amount= (3 if flag else 6)+wide
	var full=200.*(1.+hard)
	var p=sim.purses[team]
	var before=[p.minerals,p.elements]
	var result=w.give(team,tanks+[foe],[g])
	ok("team%d flag%s perk%d: expected recipients"%[team,flag,wide],result.done.size()==amount and w.on.size()==amount and w.tanks_of(g)==amount)
	ok("team%d: no hostile shield"%team,not w.on.has(foe.c) and result.done.all(func(u):return u.team==team))
	ok("team%d: original cost/HP/90s/60s and UI facts"%team,result.reason=="" and before==[p.minerals,p.elements] and g.job.rest==60. and w.strength_of(g)==full and w.view(g).tanks==amount and w.view(g).strength==roundi(full) and w.view(g).life==90 and w.on.values().all(func(q):return q.left==full and q.full==full and q.till==90.))
	var c=result.done[0].c
	ok("team%d: exact absorption unchanged"%team,w.soak(c,full+7.,null)==7. and not w.on.has(c))
	sim.clock=59.
	w.step(59.)
	ok("team%d: cannot activate before sixty seconds"%team,w.can(team,[g])!="")
	sim.clock=60.
	w.step(1.)
	ok("team%d: ready after original cooldown"%team,w.can(team,[g])=="")
	sim.clock=90.
	w.step(30.)
	ok("team%d: unused shield expires after90"%team,w.on.is_empty())
func _initialize():
	var l=Late.new()
	ok("default flag is OFF",not l.cfg.shield.three_targets)
	for team in [0,1]:
		run_case(false,team,0,0.)
		run_case(true,team,0,0.)
		run_case(true,team,1,0.)
		run_case(true,team,0,.2)
	print("SHIELD THREE TARGETS ",n-bad,"/",n)
	quit(1 if bad else 0)
