extends SceneTree
# Isolated contract. Calls actual patched policy, opening, support and center modules; fake view/authority/world.
# Run on integrated project: copy as res://rts/tests/hard_economy_contract.gd and use --headless --script.
const Cap=preload("res://rts/bot/k4_capacity.gd")
const ActualDeposits=preload("res://rts/deposits.gd")
const Center=preload("res://rts/bot/k4_center.gd")
const Base=preload("res://rts/bot/base.gd")
const Army=preload("res://rts/bot/army.gd")
const Purse=preload("res://rts/economy.gd")
var bad=0
var yes=0
func ok(label:String,good:bool):
	if good: yes+=1
	else: bad+=1; print("FAIL ",label)
func _initialize(): run.call_deferred()

class U extends Node:
	var team:int=0
	var id:int=0
	var kind=""
	var alive=true
	var progress=1.0
	var at=Vector2.ZERO
	var job={"level":1,"pace":0,"queue":[],"load":0.0,"state":"idle"}
	var order={"type":"idle"}
	var body={"hp":100.0,"max_hp":100.0,"hull_type":"wasp","turret_type":"smoky"}
	func _init(n:int,k:String,p:=Vector2.ZERO):
		id=n; kind=k; at=p; set_meta("front",Vector2.RIGHT)
	func pos()->Vector2: return at
	func type()->String: return str(body.hull_type)+"/"+str(body.turret_type)
	func combat()->bool: return kind=="tank"

class View extends RefCounted:
	var mine={}
	var seen=[]
	var ghosts={}
	var purse
	var sim
	var fog_at=-1.0
	var blind_home=false
	func _init(s): sim=s
	func of(k:String)->Array: return mine.get(k,[]).filter(func(u): return u.alive)
	func done(k:String)->Array: return of(k).filter(func(u): return u.progress>=1.0)
	func buildings()->Array: return of("hq")+of("factory")+of("separator")+of("outpost")
	func starts()->Array: return [{"team":1,"pos":Vector2(220,0)}]
	func now()->float: return float(sim.clock)
	func hq(): return of("hq")[0]
	func explored(p:Vector2)->bool: return fog_at<0.0 or absf(p.x-fog_at)>5.0
	func in_sight(p:Vector2)->bool: return explored(p) and not (blind_home and p.x<60.0)
	func foe_tanks()->Array: return seen.filter(func(e): return e.combat())

class Tech extends RefCounted:
	var cfg={"pace":{"energy":[.5,1.0,1.5],"speed":[.7,1.0,1.2]}}
	var free=false
	func paced(_b)->bool: return true
	func energy_at(_b,p:int)->int: return int([4,8,12][p+1])
	func refitting(b)->bool: return b.job.get("refit")!=null

class Produce extends RefCounted:
	var legal=true
	func can_tank(_t,_h,_g,_b)->String: return "" if legal else "not paid/locked"
class Build extends RefCounted:
	var plans=[]
	func centre(c:Vector2i)->Vector2: return Vector2(c)*4.0
class Field extends RefCounted:
	func route(a,b)->PackedVector2Array: return PackedVector2Array([a,b])
class Deposits extends RefCounted:
	var list=[]
	var feared={}
	var center_filters={}
	func bot_visibility_enabled(_t)->bool: return true
	func bot_late_expansion_enabled(_t)->bool: return true
	func slots(_d)->int: return 5
class World extends RefCounted:
	var stage={"map":{"ores":[]}}
	var clock=60.
	var diagnostic_full:Callable
	func diagnostic_predicate(value,_team:int,_site:String): return value
	func diagnostic_event(_k:String,_team:int,_s:String,_d:Dictionary): pass
	var sides=[{},{}]
	var econ={}
	var works={"tech":Tech.new(),"produce":Produce.new(),"build":Build.new(),"deposits":Deposits.new()}
	var field=Field.new()
	var purses=[]
	var traits={"of_team":[{"gift":["wasp","smoky"]},{}],"gifted":{}}
class Study extends RefCounted:
	func mix()->Array: return [["wasp","smoky",.5],["hornet","railgun",.5]]
class Grab extends RefCounted:
	func has(_id:int)->bool: return false
	func way_shut(_l:Array,_at:Vector2)->bool: return false
class War extends RefCounted:
	var scout=-1
	var wave={}
	var raiders={}
	var ambush={}
	var grab=Grab.new()
	func decisive()->bool: return false
	func power(g:Array)->float: return float(g.size())*100.
	func gather_point()->Vector2: return Vector2(9,0)
	func astray(g:Array,at:Vector2,slack:float)->Array: return g.filter(func(u): return u.pos().distance_to(at)>slack and u.order.type=="idle")
class Bot extends RefCounted:
	var sim=World.new()
	var team=0
	var level="hard"
	var cfg={"harvesters":6,"opening":["factory","separator"],"margin":1.25}
	var book={"styles":{"economy":{"harvesters":6},"rush":{"harvesters":4},"tech":{"harvesters":5}}}
	var style="rush"
	var view
	var base
	var k4_flow=[]
	var calls=[]
	var war=War.new()
	var study=Study.new()
	var notes={}
	func _init():
		view=View.new(sim)
		base=Base.new(self)
	func plan(k:String)->int: return 5 if k=="wave" else 4
	func tell(k:String,a:Array): notes[k]=a
	func order(units:Array,o:Dictionary)->Dictionary:
		calls.append([units.map(func(u): return u.id),o.duplicate()])
		for u in units: u.order=o.duplicate()
		return {"done":units,"reason":""}

func ore(x:float,n:float,endless:=false)->Dictionary:
	return {"at":Vector2(x,0),"r":4.0,"full":n,"left":n,"endless":endless}
func add(b,k:String,id:int,x:=0.0):
	var u=U.new(id,k,Vector2(x,0)); u.team=b.team
	root.add_child(u)
	if not b.view.mine.has(k): b.view.mine[k]=[]
	b.view.mine[k].append(u)
	return u

func run():
	for seat in [0,1]: run_seat(seat)
	print("K4_HARD_ECON_COMBINED ",yes," passed, ",bad," failed. Isolated Godot; mock authorities, no completed match.")
	quit(1 if bad>0 else 0)

func run_seat(seat:int):
	var b=Bot.new()
	b.sim.traits.of_team[seat]={"gift":["wasp","smoky"]}
	var econ:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).economy
	econ.r2.on=true
	econ.tier.max=3
	econ.price.factory=120.0; econ.price.harvester=45.0
	econ.energy.hq=20
	econ.energy.hull.wasp=2
	econ.r2.speeds=[180,270,360]
	econ.k4.bot_capacity=JSON.parse_string('{"on":true,"teams":[0,1]}')
	econ.k4.bot_opening=econ.k4.bot_capacity.duplicate(true)
	econ.k4.bot_center=econ.k4.bot_capacity.duplicate(true)
	econ.k4.bot_field_support=econ.k4.bot_capacity.duplicate(true)
	econ.k4.bot_late_expansion={"on":true,"teams":[0,1],"home_fraction":.1}
	b.sim.econ=econ
	var p=Purse.new(econ,106.)
	p.elements=18.
	b.view.purse=p
	b.sim.purses=[p,p]
	for team in [0,1]:
		b.team=team
		ok("parsed team "+str(team),Cap.enabled(b,"bot_capacity"))
	b.level="medium"; ok("medium unchanged",not Cap.enabled(b,"bot_capacity"))
	b.level="hard"; b.team=seat
	econ.k4.bot_capacity.teams=[0.0,1.5]; ok("bad JSON fraction rejected",not Cap.enabled(b,"bot_capacity"))
	econ.k4.bot_capacity.teams=[0.0,"1"]; ok("string seat rejected",not Cap.enabled(b,"bot_capacity"))
	econ.k4.bot_capacity.teams=[]; ok("empty is fail closed",not Cap.enabled(b,"bot_capacity"))
	econ.k4.bot_capacity.teams=[0.0,1.0]
	add(b,"hq",1)
	var sep=add(b,"separator",2,4.0)
	var gate=add(b,"factory",3,6.0)
	var w1=add(b,"harvester",5,0.0)
	var w2=add(b,"harvester",6,4.0)
	var w3=add(b,"builder",7,1.0)
	var t1=add(b,"tank",8,5.0)
	var t2=add(b,"tank",9,6.0)
	var t3=add(b,"tank",10,8.0)
	b.sim.clock=0.; Cap.sample(b)
	b.sim.clock=60.; p.brought=158.; Cap.sample(b)
	ok("real rolling 158 / two =79 raw per hauler-minute",is_equal_approx(Cap.per_worker(b.k4_flow),79.))
	var q:=Cap.plan(b)
	ok("rush holds 45 for ready unit; stock unaffected",not q.hire and q.reason=="reserve_wave" and p.minerals==106.)
	b.style="economy"; q=Cap.plan(b)
	ok("158 projected 237 before third paid; plans extra, no invented pace",is_equal_approx(q.forecast,237.) and q.action=="separator" and not q.hire)
	gate.job.queue=[{"kind":"harvester"}]
	b.style="rush"; q=Cap.plan(b)
	ok("pending paid worker included",q.pending==1 and is_equal_approx(q.incoming,237.) and q.action=="separator")
	gate.job.queue=[]
	b.style="economy"; p.tier=2
	q=Cap.plan(b)
	ok("next level 270 covers forecast 237",q.action=="upgrade" and q.grow_id==sep.id)
	b.sim.works.build.plans=[{"team":seat,"type":"separator","cell":Vector2i(1,1)}]
	q=Cap.plan(b)
	ok("already ordered sep counted once",q.future==360.0 and q.separators==2 and q.action=="hold" and q.hire)
	b.sim.works.build.plans=[]
	b.style="tech"; p.tier=1
	b.k4_flow=[[0.,0.,0.,2,0.],[60.,190.,120.,2,80.]]
	q=Cap.plan(b)
	ok("ordinary slight surplus not reason for another building",q.action=="hold")
	b.k4_flow=[[0.,0.,0.,2,200.],[30.,60.,60.,2,200.],[60.,120.,120.,2,200.]]
	p.stock=200.
	q=Cap.plan(b)
	ok("persistent stock chooses real pace",q.action=="pace" and q.boost_id==sep.id)
	p.reserve("factory+troops",18)
	q=Cap.plan(b)
	ok("energy insufficient for real pace",q.action!="pace")
	p.release("factory+troops"); p.stock=0.
	b.style="rush"; b.view.mine.factory=[]
	p.reserve("start",5); p.reserve("sep",8); econ.energy.factory=8
	ok("old costs don't fit paid unit + gift",b.base.next_type()=="powerplant")
	p.reserve("sep",5); econ.energy.factory=6
	ok("candidate permits faction gift plus a new tank",b.base.next_type()=="factory" and b.base.why_=="gate_with_paid_unit")
	econ.energy.factory=8
	ok("gate would fit but gift fills 20/20: choose energy",b.base.next_type()=="powerplant")
	b.style="economy"; econ.energy.factory=6
	ok("economic style can choose station under same costs",b.base.next_type()=="powerplant")
	b.view.mine.factory=[gate]
	var army=Army.new(b)
	b.style="rush"; t1.body.hp=55.
	ok("wounded + researched and affordable: offer T1 medic",army.wanted()[0][1]=="isida")
	gate.job.queue=[{"hull":"hornet","gun":"isida"}]
	ok("don't double-order queued medic",army.wanted()[0][1]!="isida")
	gate.job.queue=[]; b.sim.works.produce.legal=false
	ok("illegal/unaffordable healer not offered",army.wanted()[0][1]!="isida")
	b.sim.works.produce.legal=true; t1.body.hp=100.
	var h=ore(15,1920.); var f=ore(72,200.); var d=ore(105,0.,true)
	b.sim.works.deposits.list=[h,f,d]
	var c=Center.new(b)
	ok("center enabled only with prerequisite visibility and late policy",c.active())
	b.sim.clock=100.; c.refresh()
	ok("full home blocks normal expansion",c.closed and c.center==null and not c.permitted(w1,d))
	b.view.blind_home=true; h.left=0.; b.sim.clock+=3.; c.refresh()
	ok("hidden depletion not used",c.closed)
	b.view.blind_home=false; b.sim.clock+=3.; c.refresh()
	ok("explored nearer finite preferred",not c.closed and c.center==null and c.finite==f)
	f.left=0.; b.view.fog_at=50.; b.sim.clock+=3.; c.refresh()
	ok("seen center but unexplored route rejected",c.center==d and not c.safe and not c.wants_post())
	b.view.fog_at=-1.; b.sim.clock+=3.; c.refresh()
	ok("legal center requested & one fallback worker before post",c.wants_post() and c.crew.size()==1)
	var post=add(b,"outpost",11,96.)
	b.sim.clock+=3.; c.refresh()
	ok("ready center post: 2 workers, no duplicate",not c.wants_post() and c.crew.size()==2 and c.permitted(w1,d) and c.permitted(w2,d))
	var extra1=add(b,"harvester",21,24.)
	var extra2=add(b,"harvester",22,20.)
	b.sim.clock+=3.; c.refresh()
	ok("four total workers: only three center allowed",c.crew.size()==3 and not (c.permitted(extra1,d) and c.permitted(extra2,d)))
	b.sim.clock+=3.; c.step(b.war)
	ok("at most two legal guards, leave one home",c.guards.size()==2 and b.calls[-1][1].type=="attack_move")
	var enemy=U.new(50,"harvester",Vector2(102,1)); root.add_child(enemy)
	b.view.seen=[enemy]
	b.sim.clock+=3.; c.step(b.war)
	ok("enemy harvester near post: exact visible target",b.calls[-1][1].get("target")==enemy)
	var threat=U.new(54,"tank",Vector2(100,0)); root.add_child(threat)
	b.view.seen=[threat]; w1.at=Vector2(96,0); w1.job.load=40.
	b.sim.clock+=3.; c.step(b.war)
	ok("under attack loaded center worker ordered to own HQ, no heal mutation",b.calls[-1][1].type=="return_cargo" and b.calls[-1][1].dock==1 and w1.job.load==40.)
	post.alive=false; b.view.seen=[]; b.sim.clock+=3.; c.refresh()
	ok("lost outpost: retake record, legal rebuild requested",c.occupied_before.has(d.at) and c.wants_post())
	b.sim.works.build.plans=[{"team":seat,"type":"outpost","cell":Vector2i(23,0)}]
	ok("planned center post prevents duplicate",not c.wants_post())
	var ore_engine=ActualDeposits.new(b.sim)
	var viskey="bot_ore_visibility"
	econ.k4[viskey]={"on":true,"teams":[0,1],"hard_only":true}
	ore_engine.bold[seat]=true
	ore_engine.controller_levels[seat]="medium"
	ok("A/B medium with hard_only is excluded",not ore_engine.bot_policy_enabled(seat,viskey))
	ore_engine.controller_levels[seat]="hard"
	ok("A/B selected HARD uses real parsed mask",ore_engine.bot_policy_enabled(seat,viskey))
	ore_engine.bold.erase(seat)
	ok("human seat never subject to computer filter",not ore_engine.bot_policy_enabled(seat,viskey))
	var hostile2=U.new(60,"tank",Vector2(101,2));root.add_child(hostile2)
	var hostile3=U.new(61,"tank",Vector2(102,3));root.add_child(hostile3)
	b.view.seen=[threat,hostile2,hostile3]; w1.at=Vector2.ZERO; w1.job.load=0.
	t1.at=Vector2(97,5); t2.at=Vector2(98,6); t3.at=Vector2(95,4)
	b.sim.clock+=3.; c.step(b.war)
	ok("outmatched guards recall rather than resume old attack",b.calls[-1][1].type=="move" and b.notes.k4_center_order[0]=="outmatched_return")
	# Own test objects are released; no pointer from the match to their postgame state is needed.
	c.bot=null; army.bot=null; b.base.posts.bot=null; b.base.spots.bot=null; b.base.bot=null
