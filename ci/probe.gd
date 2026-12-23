extends "res://rts/tests/botwar.gd"
# The same match as botwar.gd, with a line of checksums after every step, to find where two machines part.
# RTS_PROBE_OUT: the file; RTS_DUMP="a-b": the full state of every unit on the steps a..b as well.
# Numbers only. It reads the match and changes nothing in it.

class Trace:
	var test
	var out:FileAccess
	var n:=0
	var from:=-1
	var to:=-1

	static func h(x)->String: return "%08x"%hash(var_to_bytes(x))

	# the same numbers to a thousandth: tells a last-bit difference from a real one
	static func rough(a:Array)->Array: return a.map(func(x): return snappedf(x,.001))

	func begin():
		var sim=test.sim
		var map=test.world.map
		var d:Dictionary=map.memory()
		var keys=d.keys()
		keys.sort()
		for k in keys: line("MAP %s %s"%[k,h(d[k])])
		for k in ["room","bare","cover"]: line("FIELD %s %s"%[k,h(sim.field.get(k))])
		for k in ["plain","ground_kind","fast"]: line("FIELD %s %s"%[k,h(map.get(k))])
		line("PLANTED %s"%h(test.world.get("planted")))
		# the woods themselves, to count how many of them differ
		for q in d.get("trees",[]): out.store_line("TREE %.4f %.4f %.3f %d"%[q[0],q[1],q[2],q[5]])
		for q in d.get("bushes",[]): out.store_line("BUSH %.4f %.4f %.3f"%[q[0],q[1],q[2]])
		var deps:=[]
		for o in test.works.deposits.list: deps.append([o.at.x,o.at.y,o.left])
		line("DEPOSITS %s"%h(deps))

	func line(s:String):
		out.store_line(s)
		if s.begins_with("MAP ") or s.begins_with("FIELD ") or s.begins_with("PLANTED") or s.begins_with("DEPOSITS"): print("PROBE ",s)

	func step(_dt:float):
		var sim=test.sim
		n+=1
		var ids=sim.units.keys()
		ids.sort()
		var place:=[]
		var aim:=[]
		var health:=[]
		var doing:=[]
		var guns:=[]
		for id in ids:
			var u=sim.units[id]
			var p:Vector2=u.pos()
			place.append_array([id,p.x,p.y])
			if u.m:
				aim.append_array([u.m.dir.x,u.m.dir.y,u.m.v.x,u.m.v.y])
			health.append(u.hp())
			doing.append([id,u.kind,u.order.type,u.queue.size(),u.progress])
			if u.c and u.body.turret: guns.append_array([u.body.turret.rotation.y,u.body.cooldown,u.body.charge,u.body.heat])
		var money:=[]
		for p in sim.purses: money.append_array([p.minerals,p.elements,p.income,p.tier])
		var dice:=[sim.rng.state,sim.fleet.rng.state,sim.fight.rng.state]
		for q in sim.parts: if "team" in q and "rng" in q: dice.append(q.rng.state)
		out.store_line("%d %.2f place=%s near=%s aim=%s hp=%s do=%s gun=%s money=%s dice=%s units=%d"%[n,sim.clock,h(place),h(rough(place)),h(aim),h(health),h(doing),h(guns),h(money),h(dice),ids.size()])
		if n>=from and n<=to:
			for id in ids:
				var u=sim.units[id]
				var p:Vector2=u.pos()
				var row=[u.team,u.kind,u.order.type,p.x,p.y,u.hp()]
				if u.m: row.append_array([u.m.dir.x,u.m.dir.y,u.m.v.x,u.m.v.y,u.m.goal.x,u.m.goal.y,u.m.path.size(),u.m.at])
				if u.c and u.body.turret: row.append_array([u.body.turret.rotation.y,u.body.cooldown])
				out.store_line("U %d %d %s"%[n,id,var_to_str(row).replace("\n","")])
			for i in sim.purses.size(): out.store_line("P %d %d %s"%[n,i,var_to_str([sim.purses[i].minerals,sim.purses[i].elements])])

var trace:Trace

func open(kind:String):
	super.open(kind)
	trace=Trace.new()
	trace.test=self
	trace.out=FileAccess.open(OS.get_environment("RTS_PROBE_OUT"),FileAccess.WRITE)
	var window=OS.get_environment("RTS_DUMP").split("-",false)
	if window.size()==2:
		trace.from=int(window[0])
		trace.to=int(window[1])
	trace.begin()
	sim.parts.append(trace)
