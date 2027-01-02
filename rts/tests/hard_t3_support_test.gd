extends SceneTree
# No match, RNG, production assets or scenario: actual policy scripts against deterministic own/visible-view doubles.
const S=preload("res://rts/bot/k4_t3_support.gd")
const T=preload("res://rts/bot/k4_turret_support.gd")
const BotLate=preload("res://rts/bot/late.gd")
const BotPosts=preload("res://rts/bot/posts.gd")
const BotClear=preload("res://rts/bot/clear.gd")
var passed=0
var failed=0
func ck(value:bool,what:String):
	if value: passed+=1
	else:
		failed+=1
		printerr("FAIL: ",what)

class Obj:
	var id:int
	var team:int
	var kind:String
	var at:Vector2
	var half=4.
	var alive=true
	var progress=1.
	var job={"queue":[],"phase":"idle"}
	var c
	var body={"hp":100.,"max_hp":100.,"hull_type":"raider","turret_type":"smoky","hull_mod":0,"turret_mod":0}
	func _init(id_,team_,kind_,at_):
		id=id_; team=team_; kind=kind_; at=at_; c=id_
	func pos(): return at
	func combat(): return kind=="tank"

class Purse:
	var tier=3
	var minerals=600.
	var elements=3.
	var energy=100
	func tank_price(_h,_g): return 60.
	func tank_elements(_h,_g): return 5.
	func tank_tier(_h,_g): return 3
	func energy_of(_k): return 2
	func no_energy(n): return "energy" if n>energy else ""
	func deficit(): return energy<0
	func price(k): return 120. if k=="market" else 90.
	func elements_of(_k): return 0.

class Tech:
	var studied=true
	func known(_team,_id): return studied
	func closed_kit(_team,_h,_g): return ""
	func refitting(_b): return false

class Produce:
	func tank_offer(_b,_h,_g): return {"minerals":60.,"elements":5.}

class Traits:
	func rule(_kind): return {"on":true,"range":22.}

class Build:
	var plans=[]
	var legal=true
	func centre(c): return Vector2(c)
	func on_own(_t,_c,_h): return legal

class Ward:
	var on={}
	var refusal=""
	func can(_team): return refusal

class Drive:
	var refusal=""
	var targets=[]
	func held(b): return b.job.get("pace",0)<0
	func reached(_u): return targets
	func can_ignite(_u): return refusal
	func burning(_u): return true
	func left(_u): return 1.

class Trade:
	var refusal=""
	func deal(to): return {"minerals":60.,"elements":3.} if to=="elements" else {"minerals":20.,"elements":3.}
	func can(_team,_to): return refusal

class Late:
	var ward=Ward.new()
	var drive=Drive.new()
	var trade=Trade.new()
	var cfg={"reactor":{"radius":22.,"warn":15.,"blast":{"radius":10.},"reusable":{"on":true}}}
	var free=false
	func closed(_k): return ""

class Sim:
	var diagnostic_full:Callable
	func diagnostic_predicate(value,_team:int,_site:String): return value
	func diagnostic_choice(value,_team:int,_source:String,_inputs:Dictionary): return value
	var sides=[{},{}]
	var econ={"k4":{"turret_rule":{"on":true},"hard_t3_support":{}},"size":{"turret":[2.]}}
	var works={"late":Late.new(),"tech":Tech.new(),"produce":Produce.new(),"build":Build.new()}
	var traits=Traits.new()
	var hidden=[]
	func visible_to(_t,e): return not e.id in hidden

class View:
	var purse=Purse.new()
	var own={}
	var seen=[]
	var friends=[]
	var timestamp=120.
	var scout=true
	func now(): return timestamp
	func of(k): return own.get(k,[]).filter(func(u): return u.alive)
	func done(k): return of(k).filter(func(u): return u.progress>=1.)
	func hq(): return own.hq[0]
	func foe_tanks(): return seen.filter(func(u): return u.combat())
	func explored(_c): return scout
	func buildings():
		var out=[]
		for k in own:
			if k in ["tank","harvester"]: continue
			out.append_array(of(k))
		return out

class Base:
	var view
	var no_room={}
	var saving=0.
	var lacks_separator=false
	func count(k): return view.of(k).size()
	func no_separator(): return lacks_separator
	func plans(_k): return 0

class Army:
	func wanted(): return [["raider","smoky",1.]]

class Bot:
	var sim=Sim.new()
	var view=View.new()
	var base=Base.new()
	var army=Army.new()
	var level="hard"
	var team:int
	var cfg={"smart":true,"queue":3}
	var book={"late":{"clear":{"fight":25.,"room":1.5},"shield_minerals":260.,"reactor_minerals":180.,"rich_minerals":260.,"rich_elements":60.,"poor_elements":25.,"poor_minerals":60.,"shield_tanks":8,"shield_after":30.}}
	var war={"state":"hold","since":0.,"wave":[],"defended":0.}
	var orders=[]
	var notes={}
	var accept=true
	func _init(team_):
		team=team_; base.view=view
	func tell(topic,data): notes[topic]=data
	func order(list,o):
		orders.append([list.map(func(u): return u.id),o])
		if not accept: return {"done":[],"reason":"refused"}
		if o.type=="trade":
			var q=sim.works.late.trade.deal(o.to)
			if o.to=="elements":
				view.purse.minerals-=q.minerals
				view.purse.elements+=q.elements
			else:
				view.purse.minerals+=q.minerals
				view.purse.elements-=q.elements
		return {"done":list,"reason":""}

func seat(team:int):
	var bot=Bot.new(team)
	var view=bot.view
	var sim=bot.sim
	var q={"turret":true,"shield":true,"reactor":true,"market":true,"teams":[float(team)]}
	sim.econ.k4.hard_t3_support=JSON.parse_string(JSON.stringify(q))
	for flag in ["turret","shield","reactor","market"]: ck(S.active(bot,flag),"JSON numeric mask "+flag)
	bot.level="medium"; ck(not S.active(bot,"shield"),"medium unchanged"); bot.level="hard"
	sim.econ.k4.hard_t3_support.teams=[]; ck(S.active(bot,"shield"),"empty mask means both")
	sim.econ.k4.hard_t3_support.teams=[str(team)]; ck(not S.active(bot,"shield"),"numeric string rejected")
	sim.econ.k4.hard_t3_support.teams=[float(team)]
	sim.econ.k4.hard_t3_support.shield=1; ck(not S.active(bot,"shield"),"non-boolean flag rejected"); sim.econ.k4.hard_t3_support.shield=true
	sim.econ.k4.hard_t3_support.teams=[float(team),1.5]
	ck(not S.active(bot,"shield"),"invalid later mask fails closed")
	sim.econ.k4.hard_t3_support.teams=[float(1-team)]
	ck(not S.active(bot,"turret"),"other seat unchanged")
	sim.econ.k4.hard_t3_support.teams=[float(team)]
	var a=Obj.new(1,team,"tank",Vector2(0,0))
	var b=Obj.new(2,team,"tank",Vector2(10,0))
	var c=Obj.new(3,team,"tank",Vector2(14,0))
	var d=Obj.new(4,team,"tank",Vector2(100,0))
	var e=Obj.new(5,team,"tank",Vector2(12,0))
	var foe=Obj.new(91,1-team,"tank",Vector2(18,0))
	var ghost=Obj.new(92,1-team,"tank",Vector2(100,0))
	a.body.hp=20.; b.body.hp=40.; c.body.hull_mod=2; e.body.hp=80.
	view.own.tank=[a,b,c,d,e]; view.seen=[foe,ghost]; sim.hidden=[92]
	var s=S.new(bot)
	var oldlate=BotLate.new(bot)
	ck(oldlate.shield(),"actual wrapper ward order")
	ck(bot.orders.back()[0]==[1,2,5],"three endangered own targets, hidden enemy ignored")
	ck(bot.notes.t3_shield[3]==[1,2,5],"actual accepted target IDs reported")
	sim.works.late.ward.on[1]=true
	ck(s.shield_targets().map(func(u): return u.id)==[2,5,3],"already warded excluded")
	sim.hidden=[91,92]; ck(not s.shield(),"hidden enemies cannot trigger ward")
	sim.hidden=[92]; sim.works.late.ward.refusal="cooldown"; ck(not s.shield(),"cooldown respected"); sim.works.late.ward.refusal=""
	sim.econ.k4.hard_t3_support.shield=false
	ck(not oldlate.shield(),"legacy OFF wave gate untouched")
	sim.econ.k4.hard_t3_support.shield=true

	var gate=Obj.new(10,team,"factory",Vector2(0,0))
	var empty_gate=Obj.new(11,team,"factory",Vector2(80,0))
	var reactor=Obj.new(12,team,"reactor",Vector2(5,0))
	var hq=Obj.new(13,team,"hq",Vector2(0,0))
	var post=Obj.new(14,team,"outpost",Vector2(22,0))
	var worker=Obj.new(15,team,"harvester",Vector2(22,1))
	view.own.factory=[gate,empty_gate]; view.own.hq=[hq]; view.own.outpost=[post]; view.own.harvester=[worker]
	gate.job.queue=[{},{}]
	ck(s.reactor_against()=="","paid queue warrants candidate reactor")
	ck(s.reactor_site(Vector2(5,0)) and not s.reactor_site(Vector2(200,0)),"near legal own gate filter")
	view.own.reactor=[reactor]; sim.works.late.drive.targets=[gate]
	ck(s.reactor_against()=="stands","no duplicate reactor")
	ck(oldlate.light() and bot.orders.back()[1].type=="ignite","actual wrapper ignite")
	ck(bot.notes.t3_reactor[2]==2,"paid queue evidence")
	sim.works.late.drive.refusal="cooldown"; ck(not oldlate.light(),"no reuse during cooldown"); sim.works.late.drive.refusal=""
	gate.job.queue=[]; ck(not oldlate.light(),"idle not boosted")
	sim.works.late.cfg.reactor.reusable.on=false; ck(not oldlate.light(),"explosive rule not used by reusable policy")
	sim.works.late.cfg.reactor.reusable.on=true
	var clear=BotClear.new(bot)
	clear.look(); ck(clear.fires.is_empty(),"no evac from reusable reactor")
	sim.econ.k4.hard_t3_support.reactor=false
	clear.look(); ck(clear.fires.size()==1,"legacy OFF evacuation preserved")
	sim.econ.k4.hard_t3_support.reactor=true

	var market=Obj.new(16,team,"market",Vector2(5,5))
	view.own.market=[market]
	view.purse.elements=3.; view.purse.minerals=600.
	ck(oldlate.trade() and bot.orders.back()[1].to=="elements","one paid trade unlocks needed legal tank")
	ck(view.purse.elements==6. and view.purse.minerals==540.,"exchange actual deltas")
	ck(not oldlate.trade(),"no surplus conversion loop")
	view.purse.elements=100.; view.purse.minerals=45.
	ck(oldlate.trade() and view.purse.minerals==65. and view.purse.elements==97.,"one sell enables immediate order")
	view.purse.minerals=45.; view.purse.elements=60.
	ck(not oldlate.trade(),"element reserve protected")
	view.purse.minerals=600.; view.purse.elements=3.; bot.base.saving=590.
	ck(not oldlate.trade(),"building reserve protected")
	bot.base.saving=0.; view.purse.energy=0
	ck(not oldlate.trade(),"no trade when tank energy is the bottleneck")
	view.purse.energy=100
	view.own.market=[]; ck(not s.market_need(true,60.).is_empty(),"wealthy mineral bank and real element shortage")
	view.purse.minerals=45.; view.purse.elements=100.; ck(s.market_need(true,60.).is_empty(),"no costly market for one mineral lot")

	var turret=Obj.new(17,team,"turret",Vector2(23,0))
	var ts=T.new(bot)
	var bp=BotPosts.new(bot)
	ck(bp.wanted()=="turret" and bp.anchor("turret")==post.at,"actual Posts selects defended outpost")
	ck(ts.choose(30.,240.,2) and ts.node.id==14,"working threatened outpost prioritised")
	ck(ts.site(Vector2(30,0)) and not ts.site(Vector2(100,0)),"site must cover own node")
	sim.works.build.legal=false; ck(not ts.site(Vector2(30,0)),"no territory bypass"); sim.works.build.legal=true
	view.scout=false; ck(not ts.site(Vector2(30,0)),"no unexplored placement"); view.scout=true
	view.own.turret=[turret]; ck(not ts.choose(30.,240.,2) or ts.node.id!=14,"covered node not duplicated")
	view.own.turret=[]; sim.works.build.plans=[{"team":team,"type":"turret","cell":Vector2i(23,0)}]
	ck(not ts.choose(30.,240.,2) or ts.node.id!=14,"paid plan covers node")
	sim.works.build.plans=[]; sim.hidden=[91,92]
	ck(ts.choose(30.,240.,2),"recent own visible threat remembered")
	view.timestamp+=241.; ck(not ts.choose(30.,240.,2),"old known threat expires")
	ts.last_threat={}
	ck(not ts.choose(30.,240.,2),"hidden enemy alone cannot trigger turret")
	sim.hidden=[92]; sim.works.tech.studied=false; ck(not ts.choose(30.,240.,2),"must study first")
	sim.works.tech.studied=true; view.purse.tier=2; ck(not ts.choose(30.,240.,2),"T2 cannot build")
	view.purse.tier=3; view.own.turret=[turret,Obj.new(18,team,"turret",Vector2(44,0))]
	ck(not ts.choose(30.,240.,2),"existing anti-spam count")
	sim.econ.k4.hard_t3_support={}
	for flag in ["turret","shield","reactor","market"]: ck(not S.active(bot,flag),"missing config OFF "+flag)

func _initialize():
	seat(0); seat(1)
	print("HARD T3 SUPPORT: ",passed," passed, ",failed," failed")
	quit(0 if failed==0 else 1)
