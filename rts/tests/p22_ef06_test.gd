extends SceneTree
# Native Controls.beside + LateWard.ready/tanks_of on pre-staged fixture, no gameplay.
# godot --headless --path . --script rts/tests/p22_ef06_test.gd
const Ward=preload("res://rts/late_ward.gd")
const Controls=preload("res://rts/controls.gd")
class Unit:
	var id:int
	var team:int=0
	var kind:String
	var alive=true
	var progress=1.
	var c
	var job={}
	var at:=Vector2.ZERO
	func _init(id_:int,kind_:String,at_:Vector2=Vector2.ZERO):
		id=id_;kind=kind_;at=at_
		if kind=="tank": c=RefCounted.new()
	func combat()->bool: return kind=="tank"
	func pos()->Vector2: return at
class Tech:
	func built_gain(b,key,neutral=0.): return b.job.get(key,neutral)
	func refitting(b)->bool: return false
class Sim:
	var units=[]
	var works={"tech":Tech.new(),"late":{}}
	func units_of(team:int)->Array: return units.filter(func(u):return u.team==team)
class Late:
	var sim=Sim.new()
	var cfg
	func _init():
		cfg=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).late
		cfg.shield.three_targets=true
	func standing(team:int,kind:String)->Array:
		return sim.units_of(team).filter(func(u):return u.kind==kind)
class Selection:
	var selected=[]
	func mine()->Array: return selected
var bad=0
var n=0
func ok(label:String,yes:bool):
	n+=1
	if not yes:
		bad+=1
		push_error(label)
func _initialize():
	var l=Late.new()
	var sim=l.sim
	var ward=Ward.new(l)
	sim.works.late.ward=ward
	var normal=Unit.new(1,"shield")
	var wide=Unit.new(2,"shield")
	wide.job.tanks=1
	sim.units.append_array([normal,wide])
	var tanks=[]
	for i in 6:
		var u=Unit.new(10+i,"tank",Vector2(2*i,0))
		tanks.append(u)
		sim.units.append(u)
	var pick=Controls.new()
	pick.sim=sim
	pick.selection=Selection.new()
	pick.team=0
	ok("raw config remains 6; actual S normal 3, wide 4",int(ward.cfg.tanks)==6 and ward.tanks_of(normal)==3 and ward.tanks_of(wide)==4)
	pick.selection.selected=[normal]
	ok("ordinary selected ready generator names nearest 3",pick.beside(tanks[0])==tanks.slice(0,3))
	pick.selection.selected=[wide]
	ok("wide selected ready generator names nearest 4",pick.beside(tanks[0])==tanks.slice(0,4))
	pick.selection.selected=[]
	ok("no explicit generator: widest ready capacity",pick.beside(tanks[0])==tanks.slice(0,4))
	pick.selection.selected=[normal]
	normal.job.rest=1.
	ok("no selected ready generator preserves native refusal path",pick.beside(tanks[0])==[tanks[0]])
	normal.job.rest=0.
	ward.cfg.three_targets=false
	ok("legacy ordinary 6 unchanged",pick.beside(tanks[0])==tanks)
	pick.free()
	print("END PASS ",n-bad," BAD ",bad)
	quit(1 if bad else 0)
