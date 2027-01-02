extends "res://rts/tournament/base.gd"
# The gate of the tournament inside a real match: auto/run.ps1 check_arena
const Senses=preload("res://rts/senses.gd")
const Gateway=preload("res://rts/tournament/gateway.gd")
var limits:Dictionary

func _initialize(): go.call_deferred()

func cmd(units:Array,order:Dictionary)->Dictionary: return {"units":units,"queued":false,"order":order}
func first(state:Dictionary,list:String,kind:String)->String:
	for u in state[list]: if u.kind==kind: return u.id
	return ""

func go():
	limits=JSON.parse_string(FileAccess.get_file_as_string("res://rts/tournament/limits.json"))
	rules_of_the_tournament(limits)
	await stage()
	Economy.lifted=0
	open("duel")
	Senses.headless(sim)
	works.deposits.bold[0]=true
	works.deposits.bold[1]=true
	run(3.)
	ok("faction bonuses are off for both sides",range(2).all(func(n): return sim.traits.of_team[n].is_empty()) and purse(0).minerals==purse(1).minerals)
	var gate=Gateway.new(sim,0,limits)
	var other=Gateway.new(sim,1,limits)
	var state:Dictionary=gate.snapshot(0)
	var theirs:Dictionary=other.snapshot(0)
	ok("own units are all of the own side",state.own.size()==sim.units_of(0).size() and state.own.all(func(u): return u.team==0),str(state.own.size()))
	ok("no enemy out of sight is told",state.enemies.is_empty() and sim.units_of(1).size()>0)
	var text=JSON.stringify(state)
	ok("the state is plain JSON and survives the way there and back",JSON.parse_string(text) is Dictionary,str(text.length()))

	# what the side cannot see must not move a single letter of its state
	purse(1).earn(5000.)
	purse(1).elements+=50.
	hq(1).hp_left-=700.
	var foe=of("harvester",1)[0]
	foe.m.p+=Vector2(3,0)
	gate.receipts=[]
	var again:Dictionary=gate.snapshot(0)
	ok("hidden changes of the enemy leave the state as it was",JSON.stringify(again)==text)

	# a foreign, a hidden and an invented name answer alike
	var tank:=first(state,"own","tank")
	var got:Array=gate.apply([cmd([tank],{"type":"attack","target":theirs.own[0].id+"x"}),cmd(["u999"],{"type":"stop"})])
	ok("invented target and invented unit: UNAVAILABLE",got.size()==2 and got.all(func(r): return r.status=="UNAVAILABLE") and not got[0].has("reason"),str(got))
	got=gate.apply([cmd([tank],{"type":"attack","target":state.own[0].id})])
	ok("own unit is not a target of attack",got[0].status=="UNAVAILABLE",str(got))
	got=gate.apply([{"team":1,"units":[tank],"order":{"type":"stop"}},cmd([tank],{"type":"stop","team":1})])
	ok("a team named by the bot is refused",got.all(func(r): return r.status=="INVALID"),str(got))
	var before:=of("tank",1).map(func(u): return u.order.get("type","idle"))
	got=gate.apply([cmd([theirs.own.filter(func(u): return u.kind=="tank")[0].id],{"type":"move","point":[0,0]})])
	ok("the names of the other side's list move nothing of it",before==of("tank",1).map(func(u): return u.order.get("type","idle")),str(got))
	got=gate.apply([cmd([tank],{"type":"stop"}),cmd([tank],{"type":"stop"}),cmd([tank],{"type":"stop"}),cmd([tank],{"type":"stop"}),cmd([tank],{"type":"stop"})])
	ok("no more commands a turn than the limit",got.filter(func(r): return r.status=="OK").size()==int(limits.commands_per_turn) and got[-1].status=="LIMIT",str(got.size()))
	var crowd:=[]
	for i in 70: crowd.append("u%d"%i)
	got=gate.apply([cmd(crowd,{"type":"stop"}),cmd([tank,tank],{"type":"stop"}),cmd([tank],{"type":"move","point":[100000,0]})])
	ok("too big a group, a doubled unit, a point off the map are refused",got.all(func(r): return r.status!="OK"),str(got))
	got=gate.apply(["junk",{"units":[tank]},cmd([tank],{"type":"self_destruct"})])
	ok("junk commands do not break anything",got.all(func(r): return r.status=="INVALID"),str(got))

	# building: only on ground in sight, and there the game's own reason comes back
	var builder:=first(state,"own","builder")
	var far:Vector2i=works.build.cell_of(hq(1).at)
	got=gate.apply([cmd([builder],{"type":"build","what":"separator","cell":[far.x,far.y]})])
	ok("building where the side does not see is refused",got[0].status=="UNAVAILABLE",str(got))
	rich(0,2000.,100.)
	var home:Vector2i=works.build.cell_of(hq(0).at)
	var done:=false
	var last:={}
	for x in range(-6,7):
		for z in range(-6,7):
			if done: break
			last=gate.apply([cmd([builder],{"type":"build","what":"separator","cell":[home.x+x,home.y+z]})])[0]
			done=last.status=="OK"
	ok("a separator goes up by the headquarters",done,str(last))
	got=gate.apply([cmd([first(state,"own","hq")],{"type":"rally","point":[hq(0).at.x,hq(0).at.y]}),cmd([first(state,"own","harvester")],{"type":"gather","point":[hq(1).at.x,hq(1).at.y]})])
	ok("rally goes, gathering at an unknown place does not",got[0].status=="OK" and got[1].status=="UNAVAILABLE",str(got))
	var ore:Array=gate.ore()
	ok("ore: only seen now or by the own headquarters",ore.all(func(d): return d.visible or Vector2(d.point[0],d.point[1]).distance_to(hq(0).at)<61.) and ore.all(func(d): return d.visible or not d.has("remaining")),str(ore.size()))
	# what the turn of a bot costs the game's own thread: the snapshot and the book of commands
	run(60.)
	var began:=Time.get_ticks_usec()
	for i in 40: gate.snapshot(i+1)
	var snap:=(Time.get_ticks_usec()-began)/40000.
	began=Time.get_ticks_usec()
	for i in 40: gate.apply([cmd([tank],{"type":"stop"}),cmd([tank],{"type":"stop"}),cmd([tank],{"type":"stop"})])
	print("COST snapshot ms ",snappedf(snap,.01),"  three commands ms ",snappedf((Time.get_ticks_usec()-began)/40000.,.01),"  units ",sim.units.size(),"  state bytes ",JSON.stringify(gate.snapshot(99)).length())
	print("END PASS %d BAD %d"%[passed,failed])
	await close()
	quit(1 if failed else 0)
