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
	# ---------- Profile S on "Плато" (brief 437) ----------
	var book:Dictionary=Book.numbers(sim)
	ok("the bot knows the map's bases with their ore and floor, and the ramps",map_name=="bases" and book.bases.size()==10 and book.ramps.size()==10
		and book.bases.all(func(q): return q.stock>0 and q.floor>=1 and q.floor<=3) and book.bases.filter(func(q): return q.floor==3).size()==2,str(book.bases.size()))
	ok("the laboratory studies T2 for the side, the headquarters no more",sim.works.tech.book.has("tier2") and not "research" in orders_of() and not "factory_level" in orders_of(),str(orders_of().keys()))
	every_order()
	# what the turn of a bot costs the game's own thread: the snapshot and the book of commands
	run(60.)
	tank=first(gate.snapshot(0),"own","tank")
	var began:=Time.get_ticks_usec()
	for i in 40: gate.snapshot(i+1)
	var snap:=(Time.get_ticks_usec()-began)/40000.
	began=Time.get_ticks_usec()
	for i in 40: gate.apply([cmd([tank],{"type":"stop"}),cmd([tank],{"type":"stop"}),cmd([tank],{"type":"stop"})])
	print("COST snapshot ms ",snappedf(snap,.01),"  three commands ms ",snappedf((Time.get_ticks_usec()-began)/40000.,.01),"  units ",sim.units.size(),"  state bytes ",JSON.stringify(gate.snapshot(99)).length())
	print("END PASS %d BAD %d"%[passed,failed])
	await close()
	quit(1 if failed else 0)

# Every order that ORDERS.md names must be able to pass the gate: a rich side with every house, each order tried until the
# game takes it once.
var got_ok:={}
var why:={}
func give(gate,kind:String,order:Dictionary,all:=false):
	var type:String=order.type
	if got_ok.has(type): return
	var ids:Array=gate.own.keys().filter(func(k): return gate.own[k].alive and gate.own[k].kind==kind)
	for id in ids:
		var r:Dictionary=gate.apply([cmd([id],order)])[0]
		why[type]=str(r.get("reason",r.status))
		if r.status=="OK":
			got_ok[type]=true
			return
		if not all: return

func every_order():
	var limits_=limits
	var gate=Gateway.new(sim,0,limits_)
	var home:Vector2=hq(0).at
	var ahead:Vector2=hq(0).get_meta("front")
	purse(0).earn(20000.)
	purse(0).elements+=2000.
	# T2 is studied first, while it is not yet had
	purse(0).tier=1
	for q in ["powerplant","powerplant","factory","laboratory","separator"]:
		var c:=cell(q,0)
		if c!=Vector2i(-999,-999): put(0,q,c)
	gate.snapshot(0)
	give(gate,"laboratory",{"type":"study","what":"tier2"},true)
	give(gate,"laboratory",{"type":"cancel"},true)
	purse(0).tier=3
	# the home plateau is small: what does not fit there goes to the second base, which needs an eye first
	var spots:Array=Book.bases(sim).map(func(q): return Vector2(q.point[0],q.point[1]))
	spots.sort_custom(func(a,b): return a.distance_squared_to(home)<b.distance_squared_to(home))
	var second_base:Vector2=spots[1]
	sim.spawn_tank(0,["hornet","smoky",0,0],sim.field.settle(second_base+(home-second_base).normalized()*6.,2.5),ahead)
	run(1.)
	for q in ["outpost","workshop","turret","radar","market","reactor","shield","powerplant","powerplant"]:
		var c:=cell(q,0,second_base) if q=="outpost" else cell(q,0)
		if c==Vector2i(-999,-999): c=cell(q,0,second_base)
		if c!=Vector2i(-999,-999): put(0,q,c)
		run(4.)
	var stood:=["factory","laboratory","separator","outpost","workshop","turret","radar","market","reactor","shield"].filter(func(q): return of(q,0).is_empty())
	ok("every house of S stands for the check",stood.is_empty(),str(stood))
	var out:Vector2=home+ahead*13.
	var tank_=sim.spawn_tank(0,["wasp","smoky",0,0],sim.field.settle(out,2.5),ahead)
	var second=sim.spawn_tank(0,["wasp","smoky",0,0],sim.field.settle(out+Vector2(5,5),2.5),ahead)
	var foe=sim.spawn_tank(1,["wasp","smoky",0,0],sim.field.settle(out+ahead*14.,2.5),-ahead)
	foe.order={"type":"hold"}
	for i in 2: sim.spawn_worker(0,"harvester",sim.field.settle(home+ahead*9.+Vector2(3*i,0),1.5),Vector2.DOWN)
	sim.works.tech.sides[0].done["paid_mod_gun_smoky_1"]=true
	run(1.)
	var state:Dictionary=gate.snapshot(1)
	var enemy:=first(state,"enemies","tank")
	var near:=[out.x,out.y]
	var spot:=[snappedf(out.x,.1)+6.,snappedf(out.y,.1)]
	give(gate,"tank",{"type":"move","point":near})
	give(gate,"tank",{"type":"attack_move","point":spot})
	give(gate,"tank",{"type":"patrol","point":spot})
	give(gate,"tank",{"type":"hold"})
	give(gate,"tank",{"type":"stop"})
	if enemy!="": give(gate,"tank",{"type":"attack","target":enemy},true)
	var ore:Array=gate.ore()
	if ore:
		give(gate,"harvester",{"type":"gather","point":ore[0].point},true)
	for u in of("harvester",0): u.job.load=10.
	give(gate,"harvester",{"type":"return_cargo"},true)
	var builder_at:Vector2=of("builder",0)[0].pos()
	var from:Vector2i=works.build.cell_of(builder_at)
	for x in range(-6,7):
		for z in range(-6,7):
			if not got_ok.has("build"): give(gate,"builder",{"type":"build","what":"powerplant","cell":[from.x+x,from.y+z]},true)
	give(gate,"hq",{"type":"rally","point":near})
	give(gate,"factory",{"type":"produce","hull":"wasp","gun":"smoky"},true)
	give(gate,"hq",{"type":"train","what":"harvester"},true)
	var from_post:bool=gate.apply([cmd([gate.own.keys().filter(func(k): return gate.own[k].kind=="outpost")[0]],{"type":"train","what":"harvester"})])[0].status=="OK" if not of("outpost",0).is_empty() else false
	ok("an outpost makes a worker as the headquarters does",from_post)
	var trees:Array=sim.woods.list.filter(func(q): return q.at.distance_to(home)<40.) if sim.woods else []
	for q in trees:
		sim.spawn_tank(0,["wasp","smoky",0,0],sim.field.settle(q.at+(home-q.at).normalized()*6.,2.5),Vector2.DOWN)
		run(.2)
		gate.snapshot(2)
		give(gate,"tank",{"type":"fell","point":[q.at.x,q.at.y]},true)
		if got_ok.has("fell"): break
	for type in [["separator",{"type":"modification","to":1}],["factory",{"type":"pace","to":1}],["separator",{"type":"refit"}],["laboratory",{"type":"refit"}],
		["market",{"type":"trade","to":"elements"}],["reactor",{"type":"ignite"}]]:
		give(gate,type[0],type[1],true)
	var tanks:Array=gate.own.keys().filter(func(k): return gate.own[k].alive and gate.own[k].kind=="tank")
	give(gate,"shield",{"type":"ward","targets":tanks.slice(0,1)},true)
	give(gate,"radar",{"type":"demolish"},true)
	# a level is put on a machine that has stood quiet away from the fight for a while
	foe.body.hp=0.
	sim.forget(foe)
	run(8.)
	gate.snapshot(3)
	give(gate,"tank",{"type":"upgrade","part":"gun","gun_mod":1},true)
	var missing:Array=orders_of().keys().filter(func(t): return not got_ok.has(t))
	ok("every order of ORDERS.md passes the gate at least once (%d of %d)"%[got_ok.size(),orders_of().size()],missing.is_empty(),
		", ".join(missing.map(func(t): return "%s: %s"%[t,why.get(t,"не пробовали")])))
