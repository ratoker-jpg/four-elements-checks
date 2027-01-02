extends SceneTree
# Recorder-only contract: fake state/real callbacks; no Match, map, game or RNG.
const D=preload("res://rts/tests/bot_diagnostics.gd")
class T:
	var hull_type="wasp"
	var turret_type="isida"
	var hull_mod=2
	var turret_mod=1
	var max_hp=100.
	var hp=100.
	var heat=0.
	var alive=true
class C:
	var tank
	var state="march"
	var pending=false
	var manual=false
	var m={"p":Vector2(1,2),"goal":Vector2(2,3),"why":"cover"}
class U:
	var id:int
	var team:int
	var kind="tank"
	var body=T.new()
	var c=C.new()
	var order={"type":"attack_move"}
	func _init(id_:int,team_:int,gun_:String,hp_:float):
		id=id_
		team=team_
		body.turret_type=gun_
		body.hp=hp_
		c.tank=body
class F:
	var diagnostic_maneuver:Callable
class S:
	var clock=0.1
	var ticks=1
	var winner=-1
	var units={}
	var sides=[{"faction":"cyan"},{"faction":"green"},{"faction":"yellow"}]
	var camps=[0,1,0]
	var lost=[false,false,false]
	var diagnostic_hq:Callable
	var diagnostic_worker:Callable
	var diagnostic_tank:Callable
	var diagnostic_isida:Callable
	var fight=F.new()
	func unit_of(t):
		for u in units.values():
			if u.body==t: return u
		return null
	func hostile(a:int,b:int)->bool: return camps[a]!=camps[b]
	func add(u): units[u.id]=u
var failed=0
var checks=0
func ok(name_:String,yes:bool):
	checks+=1
	if not yes:
		failed+=1
		push_error(name_)
func rows_of(rows:Array,kind:String,event_:="")->Array:
	return rows.filter(func(q): return q.kind==kind and (event_=="" or q.data.get("event","")==event_))
func _initialize():
	var s=S.new()
	var a=U.new(1,0,"isida",100)
	var b=U.new(2,0,"smoky",40)
	var enemy=U.new(3,1,"railgun",50)
	var ally=U.new(4,2,"smoky",99)
	for u in [a,b,enemy,ally]: s.add(u)
	var path=OS.get_environment("RTS_DIAG_TEST_FILE")
	if path=="":
		push_error("RTS_DIAG_TEST_FILE must be a unique writable JSONL path")
		quit(1)
		return
	var d=D.new(s,[],path,{"contract":"tank_preservation"})
	ok("callbacks installed",s.diagnostic_tank.is_valid() and s.diagnostic_isida.is_valid() and s.fight.diagnostic_maneuver.is_valid())
	var new_tank=U.new(5,1,"isida",100)
	s.add(new_tank)
	s.diagnostic_tank.call("enlisted",new_tank,{})
	s.diagnostic_tank.call("factory",new_tank,{"factory_id":81})
	s.diagnostic_isida.call("selection",a.c,b.body,0.,0.,0.)
	s.diagnostic_isida.call("selection",a.c,b.body,0.,0.,0.)
	s.diagnostic_isida.call("selection",a.c,null,0.,0.,0.)
	b.c.state="withdraw"
	b.c.pending=true
	s.fight.diagnostic_maneuver.call("retreat",b.c,enemy.body,{"reason":"hp","wounded_gate":true,"empty":false,"cover":Vector2(2,3)})
	b.body.hp=60.
	b.body.heat=.2
	s.diagnostic_isida.call("beam",a.c,b.body,40.,.2,.3)
	s.clock=.2
	s.ticks=2
	b.body.hp=101. # synthetic overcap endpoint: recorded HP cannot exceed the actual missing health
	s.diagnostic_isida.call("beam",a.c,b.body,98.,.1,.2)
	b.body.hp=100.
	b.body.heat=0.
	s.diagnostic_isida.call("beam",a.c,b.body,100.,.1,.2)
	# Malformed/self/enemy beams must never count even with positive HP.
	enemy.body.hp=60.
	s.diagnostic_isida.call("beam",a.c,enemy.body,50.,.1,0.)
	s.diagnostic_isida.call("beam",a.c,a.body,90.,.1,0.)
	s.diagnostic_isida.call("beam",a.c,null,0.,.1,0.)
	ally.body.hp=100.
	s.diagnostic_isida.call("beam",a.c,ally.body,99.,.1,0.)
	b.c.state="approach"
	s.fight.diagnostic_maneuver.call("return",b.c,enemy.body,{})
	b.c.pending=false
	s.fight.diagnostic_maneuver.call("reengage",b.c,enemy.body,{"healing":false})
	# A second retreat ended by a new order is not successful reengagement.
	b.body.hp=45.
	b.c.pending=true
	b.c.state="withdraw"
	s.fight.diagnostic_maneuver.call("retreat",b.c,enemy.body,{"reason":"empty","wounded_gate":false,"empty":true})
	s.fight.diagnostic_maneuver.call("reset",b.c,null,{})
	b.c.pending=false
	b.body.hp=0.
	b.body.alive=false
	s.diagnostic_tank.call("loss",b,{"last_hit":enemy.c,"posthumous":[],"state":"march","pending":false})
	s.units.erase(b.id)
	s.clock=1.1
	s.ticks=3
	d.finish()
	ok("all observer callbacks removed",not s.diagnostic_tank.is_valid() and not s.diagnostic_isida.is_valid() and not s.fight.diagnostic_maneuver.is_valid())
	var rows=[]
	for line in FileAccess.get_file_as_string(path).split("\n",false):
		var q=JSON.parse_string(line)
		if q!=null: rows.append(q)
	var init=rows_of(rows,"tank_life","initial")
	var made=rows_of(rows,"tank_life","factory")
	ok("initial not counted as production",init.size()==4 and made.size()==1)
	if made.size()==1:
		var x=made[0].data
		ok("typed production and stable id",x.tank.id==5 and x.tank.team==1 and x.tank.faction=="green" and x.tank.hull=="wasp" and x.tank.gun=="isida" and x.tank.hull_mod==2 and x.tank.gun_mod==1 and x.factory_id==81)
	ok("enlist event distinct",rows_of(rows,"tank_life","enlisted").size()==1)
	ok("selection deduped and cleared",rows_of(rows,"isida_selection").size()==2)
	var beams=rows_of(rows,"isida_beam")
	ok("only friend and ally beams recorded",beams.size()==2)
	var friend=beams.filter(func(q): return q.data.patient.id==2)
	var allies=beams.filter(func(q): return q.data.patient.id==4)
	if friend.size()==1:
		var x=friend[0].data
		ok("actual HP and cap",is_equal_approx(x.effective_hp,22.) and x.hp_before==40 and x.hp_after==100)
		ok("zero-HP beam and count",x.beam_count==3 and x.effective_count==2 and x.zero_hp_count==1 and is_equal_approx(x.beam_seconds,.4))
		ok("source and timing exact",x.healer.id==1 and x.healer.team==0 and x.first_tick==1 and x.last_tick==2)
	else: ok("friend beam bin exists",false)
	ok("allied separate seat allowed and exact HP",allies.size()==1 and allies[0].data.patient.team==2 and is_equal_approx(allies[0].data.effective_hp,1.))
	var retires=rows_of(rows,"tank_tactics","retreat")
	var returned=rows_of(rows,"tank_tactics","return")
	var reengaged=rows_of(rows,"tank_tactics","reengage")
	var reset=rows_of(rows,"tank_tactics","reset")
	ok("two retreats one true resume one reset",retires.size()==2 and returned.size()==1 and reengaged.size()==1 and reset.size()==1)
	if returned.size()==1 and reengaged.size()==1 and retires.size()==2 and reset.size()==1:
		var r=retires[0].data
		var t=returned[0].data
		var z=reengaged[0].data
		ok("retreat/return/resume exact correlation and health",r.episode.id==t.episode.id and t.episode.id==z.episode.id and r.episode.retreat_hp==40 and t.episode.return_hp==100 and z.tank.hp==100 and r.wounded_gate)
		ok("heal attributed within episode",z.episode.mending.healers["1"]==22 and z.episode.mending.hp==22)
		ok("reset different episode and no wounded false positive",reset[0].data.episode.id!=z.episode.id and not retires[1].data.wounded_gate)
	var losses=rows_of(rows,"tank_life","loss")
	ok("one actual loss; last hit distinct; life mending retained",losses.size()==1 and losses[0].data.tank.id==2 and losses[0].data.last_hit.id==3 and losses[0].data.healed.hp==22 and losses[0].data.episode==null)
	ok("survivor records only for bodies still alive",rows_of(rows,"tank_life","survivor").size()==4)
	ok("bounded attribution cap",d.MAX_HEALERS_PER_UNIT==16)
	print("TANK DIAG CONTRACT ",checks-failed,"/",checks)
	quit(1 if failed>0 else 0)
