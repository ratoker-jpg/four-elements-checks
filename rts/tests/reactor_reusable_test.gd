extends SceneTree
# Real reusable drive code, dummy buildings and clock; no game, no Match or damage simulation.
const Drive=preload("res://rts/late_reactor.gd")
class Tech:
	func built_gain(u,key,neutral=0.): return u.job.get("perk_"+key,neutral)
	func refitting(u)->bool: return bool(u.job.get("refitting",false))
class Works:
	var tech=Tech.new()
	func log_once(_team,_what): pass
class Traits:
	var factors=[1.,1.]
	func num(team,key,neutral):
		return factors[team] if key=="reactor_heat" else neutral
class Fight:
	func edge(b,_p)->Vector2: return b.at
class U:
	var id:int
	var team:int
	var kind:String
	var at:Vector2
	var alive=true
	var progress=1.
	var job={}
	var body={}
	func _init(id_:int,team_:int,kind_:String,at_:Vector2):
		id=id_;team=team_;kind=kind_;at=at_
	func building()->bool:return true
class Sim:
	var diagnostic_full:Callable
	signal surrendered(team)
	signal note(team,words)
	var works=Works.new()
	var traits=Traits.new()
	var fight=Fight.new()
	var clock=0.
	var player=0
	var out_=[false,false]
	var units={}
	var note_at=Vector2.ZERO
	var blind=true
	var fall_calls=0
	func add(u): units[u.id]=u
	func out(team:int)->bool:return out_[team]
	func fall(_u):fall_calls+=1
class Late:
	signal event(team,what,u)
	var sim=Sim.new()
	var cfg
	var events=[]
	func _init():
		cfg=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).late
		event.connect(func(team,what,u):events.append([team,what,u.id]))
var passed=0
var failed=0
func ok(label:String,good:bool):
	if good: passed+=1
	else: failed+=1;push_error(label)
func cleanup(l):
	for q in l.sim.surrendered.get_connections(): l.sim.surrendered.disconnect(q.callable)
	for q in l.event.get_connections(): l.event.disconnect(q.callable)
func tick(s,r,seconds:float):
	for i in roundi(seconds/.25):
		s.clock+=.25
		r.step(.25)
func run_team(team:int):
	var l=Late.new()
	l.cfg.reactor.reusable.on=true
	var s=l.sim
	s.player=team
	var d=Drive.new(l)
	var r=U.new(1,team,"reactor",Vector2.ZERO)
	var a=U.new(2,team,"factory",Vector2(15,0))
	var far=U.new(3,team,"factory",Vector2(23,0))
	var enemy=U.new(4,1-team,"factory",Vector2(10,0))
	var held=U.new(5,team,"factory",Vector2(16,0))
	held.job.pace=-1
	for u in [r,a,far,enemy,held]:s.add(u)
	ok("team%d: only one, counts include plan/incomplete caller"%team,d.construction_refusal(0)=="" and d.construction_refusal(1)!="" and d.construction_refusal(2)!="")
	ok("team%d: first cycle ready and reserved to230s"%team,d.ignite(r)=="" and d.burning(r) and is_equal_approx(d.rest(team),230.))
	tick(s,d,.25)
	ok("team%d: 1.4 only within22 own active buildings"%team,is_equal_approx(d.speed(a,1.),1.4) and d.speed(far,1.)==1. and d.speed(enemy,1.)==1. and d.speed(held,.8)==.8 and d.ignite(r)!="")
	tick(s,d,89.75)
	ok("team%d: normal finish90s, reactor survives no blast"%team,r.alive and not d.burning(r) and s.fall_calls==0 and d.blasts.is_empty() and not l.events.any(func(x):return x[1] in ["blast","warn"]))
	ok("team%d: only previously driven chilled at half,20s"%team,is_equal_approx(d.speed(a,1.),.5) and is_equal_approx(float(a.job.chill),20.) and d.speed(far,1.)==1. and d.speed(enemy,1.)==1. and not held.job.has("chill"))
	ok("team%d: own UI shows cooldown, enemy no hidden readiness"%team,d.view(r).reusable and d.view(r).rest==140. and d.view(r).chill_left==20.)
	s.player=1-team
	ok("team%d: enemy view no own cooldown details"%team,not d.view(r).has("rest"))
	s.player=team
	tick(s,d,19.75)
	ok("team%d: debuff still active before20"%team,is_equal_approx(d.speed(a,1.),.5))
	tick(s,d,.25)
	ok("team%d: debuff expires, 120s recharge still pending"%team,d.speed(a,1.)==1. and d.rest(team)==120. and d.can_ignite(r)!="")
	tick(s,d,119.75)
	ok("team%d: no early cooldown completion"%team,d.can_ignite(r)!="")
	tick(s,d,.25)
	ok("team%d: exact full cooldown, repeat without paying/rebuilding"%team,d.rest(team)==0. and d.ignite(r)=="" and d.burning(r))
	# Rebuild/demolition during active cycle: preserve original later deadline, no blast.
	tick(s,d,10.)
	var before:float=d.ready_at[team]
	r.alive=false
	s.units.erase(r.id)
	ok("team%d: destruction a normal ruin, no damage event"%team,not d.fell(r) and d.blasts.is_empty() and not d.burning(r) and a.job.chill==20.)
	var new_=U.new(6,team,"reactor",Vector2.ZERO)
	s.add(new_)
	ok("team%d: destroyed reactor cooldown reservation survives re-build"%team,d.ready_at[team]>=before and d.ignite(new_)!="" and not d.burning(new_))
	tick(s,d,140.)
	ok("team%d: cannot bypass original full deadline by early destruction"%team,d.rest(team)>0. and d.can_ignite(new_)!="")
	tick(s,d,d.ready_at[team]-s.clock)
	ok("team%d: replacement can activate after team deadline"%team,d.ignite(new_)=="" and d.burning(new_))
	# Defeat while active also causes no blast or fall call from the drive.
	s.out_[team]=true
	tick(s,d,.25)
	ok("team%d: defeat safe stop"%team,not d.burning(new_) and s.fall_calls==0 and d.blasts.is_empty())
	cleanup(l)
func _initialize():
	var l=Late.new()
	var s=l.sim
	var d=Drive.new(l)
	var r=U.new(1,0,"reactor",Vector2.ZERO)
	s.add(r)
	ok("default OFF: old build count not restricted and no reusable view",not d.reusable_on() and d.construction_refusal(5)=="" and not d.view(r).has("reusable"))
	ok("OFF: legacy ignition allowed, no team deadline",d.ignite(r)=="" and d.ready_at.is_empty())
	tick(s,d,90.)
	ok("OFF: expiration follows original fall/blast path",s.fall_calls==1)
	cleanup(l)
	for team in [0,1]:run_team(team)
	# Opposite teams activate independently; preserve old perk variations.
	l=Late.new()
	l.cfg.reactor.reusable.on=true
	s=l.sim
	d=Drive.new(l)
	var a=U.new(1,0,"reactor",Vector2.ZERO)
	var b=U.new(2,1,"reactor",Vector2(100,0))
	a.job.perk_time=125.
	b.job.perk_boost=.55
	s.add(a);s.add(b)
	ok("perks: legacy longer/stronger base behavior preserved",d.span(a)==125. and is_equal_approx(d.strong(b),1.55))
	ok("both seats activate and separate deadlines",d.ignite(a)=="" and d.ignite(b)=="" and d.ready_at[0]==265. and d.ready_at[1]==230.)
	s.traits.factors[1]=.9
	ok("existing faction heat resistance retained",is_equal_approx(d.chilled(0),.5) and is_equal_approx(d.chilled(1),.55))
	cleanup(l)
	print("REUSABLE REACTOR ",passed,"/",passed+failed)
	quit(1 if failed>0 else 0)
