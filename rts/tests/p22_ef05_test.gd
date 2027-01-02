extends SceneTree
# Static-prepared regression: native Ward.give with pre-staged state, same fixture style as shield_three_targets_test.gd.
# godot --headless --path . --script rts/tests/p22_ef05_test.gd
const Ward=preload("res://rts/late_ward.gd")
class Purse:
	func deficit()->bool: return false
	func tank_price(_h,_g)->float: return 60.
class Tech:
	func built_gain(b,key,neutral=0.): return b.job.get(key,neutral)
	func refitting(b)->bool: return false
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
		cfg.shield.three_targets=true
	func standing(team:int,kind:String)->Array:
		return sim.units.values().filter(func(u):return u.team==team and u.alive and u.kind==kind and u.progress>=1.)
var bad=0
var n=0
func ok(label:String,yes:bool):
	n+=1
	if not yes:
		bad+=1
		push_error(label)
func run_case(team:int,wide:int,duplicate:bool):
	var late=Late.new()
	var sim=late.sim
	var ward=Ward.new(late)
	var gen=Unit.new(1,team,"shield")
	gen.job.tanks=wide
	sim.add(gen)
	var tanks=[]
	for i in range(3+wide):
		var u=Unit.new(10+i,team,"tank")
		tanks.append(u)
		sim.add(u)
	var foe=Unit.new(100,1-team,"tank")
	sim.add(foe)
	# This is the native combined actor+target list delivered to Ward.give by Orders.issue_actual.
	var candidates=[tanks[0]]+tanks+[foe] if duplicate else tanks+[foe]
	var r=ward.give(team,candidates,[gen])
	ok("all distinct eligible tanks receive one shield",r.reason=="" and r.done==tanks and ward.on.size()==tanks.size() and tanks.all(func(u):return ward.on.has(u.c)))
	ok("enemy filtered, generator consumes one cooldown",not ward.on.has(foe.c) and gen.job.rest==float(ward.cfg.pause))
	ok("existing shields remain nonstacking",ward.give(team,tanks,[gen]).done.is_empty())
func _initialize():
	for team in [0,1]:
		for wide in [0,1]:
			run_case(team,wide,false)
			run_case(team,wide,true)
	print("END PASS ",n-bad," BAD ",bad)
	quit(1 if bad else 0)
