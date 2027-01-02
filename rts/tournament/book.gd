extends RefCounted
# What a player can read off the screen and the cards, for a bot to reckon a fight with: the numbers of the machines and
# houses as this match has them, and the ground of the map. Nothing of what either side does or owns.
const Tank=preload("res://tank.gd")
const Rules=preload("res://rts/rules.gd")
const STEP=2.        # metres a cell of the ground

static func parts(sim)->Dictionary:
	var q:Dictionary=sim.econ.get("k4",{}).get("parts_cost",{})
	if q.get("on",false): return {"hull":q.hull,"gun":q.gun}
	var out:={"hull":{},"gun":{}}
	for kind in out: for id in sim.econ.price[kind]: out[kind][id]=[sim.econ.price[kind][id],0]
	return out

static func numbers(sim)->Dictionary:
	var cost:=parts(sim)
	var hulls:={}
	for id in sim.econ.price.hull:
		var levels:=[]
		for m in 4:
			var t=sim.make_tank(0,[id,"smoky",m,0])
			var mover=sim.fleet.add(t,0,sim.open_spot(sim.bases[0].at+Vector2(12,12)),Vector2.DOWN)
			levels.append({"hp":snappedf(t.max_hp,.1),"speed":snappedf(mover.top,.01)})
			sim.fleet.remove(mover)
			t.hide()
			t.queue_free()
		hulls[id]={"minerals":cost.hull[id][0],"elements":cost.hull[id][1],"tier":sim.econ.tier.hull.get(id,1),"energy":sim.econ.energy.hull.get(id,0),"levels":levels}
	var guns:={}
	for id in sim.econ.price.gun:
		var levels:=[]
		for m in 4:
			var t=sim.make_tank(0,["wasp",id,0,m])
			var row:Dictionary=t.stats.duplicate()
			row.range_m=snappedf(t.weapon_range,.1)
			row.damage_mean=snappedf(t.damage,.1)
			levels.append(row)
			t.hide()
			t.queue_free()
		guns[id]={"minerals":cost.gun[id][0],"elements":cost.gun[id][1],"tier":sim.econ.tier.gun.get(id,1),"levels":levels}
	var buildings:={}
	for id in sim.works.build.TYPES+["hq"]:
		buildings[id]={"minerals":sim.econ.price.get(id,0),"elements":sim.econ.elements.get(id,0),"energy":sim.econ.energy.get(id,0),
			"seconds":sim.econ.time.get(id,0),"hp":sim.econ.hp.get(id,sim.book.hq.hp if id=="hq" else 0),"tier":sim.econ.tier.building.get(id,1)}
	var all:=Rules.all()
	var height:Dictionary=all.height.duplicate()
	height.step=sim.step_
	return {"hulls":hulls,"guns":guns,"buildings":buildings,"turret":all.turret,"height":height,
		"range_scale":Tank.rules.scale,"objects":sim.objects.cfg.buffs,"bases":bases(sim),"ramps":ramps(sim)}

# The map as its author drew it, known to both sides before the start, as a player knows a map of StarCraft: where a base
# can be put down, how much ore lies there at the start and on which floor (1 the ground, 2 and 3 above it); and the ramps,
# the only ways between the floors. What is left of the ore later is told only for ground in sight (state.ore).
static func floor_at(map,p:Vector2)->int: return int(map.level_of(Vector2i(((p-map.org)/float(map.CELL)).floor())))+1
static func bases(sim)->Array:
	var map=sim.stage.map
	var out:=[]
	var drawn:Array=map.data.get("bases",[])
	if drawn.is_empty(): drawn=sim.works.deposits.base_rules().get("zones",[])
	for q in drawn:
		var p:Vector2=map.pt(q.at)
		out.append({"point":[snappedf(p.x,.1),snappedf(p.y,.1)],"stock":int(q.stock),"floor":floor_at(map,p)})
	return out
static func ramps(sim)->Array:
	var out:=[]
	for r in sim.stage.map.ramps:
		var top:Vector2=r.top
		var foot:Vector2=top+r.down*float(r.long)
		var low:=2 if float(r.base)>0. else 1
		out.append({"top":[snappedf(top.x,.1),snappedf(top.y,.1)],"foot":[snappedf(foot.x,.1),snappedf(foot.y,.1)],"width":snappedf(float(r.half)*2.,.1),"low_floor":low,"high_floor":low+1})
	return out

# The ground as it lies at the start: height as the rule of high ground reads it, and where a machine can stand.
static func land(sim)->Dictionary:
	var map=sim.stage.map
	var size:Vector2=Vector2(map.gx-1,map.gz-1)*float(map.STEP)
	var w:=int(size.x/STEP)
	var h:=int(size.y/STEP)
	var ground:=[]
	var open_:=PackedStringArray()
	for z in h:
		for x in w:
			var p:Vector2=map.org+(Vector2(x,z)+Vector2(.5,.5))*STEP
			ground.append(snappedf(map.ground(p),.1))
			open_.append("1" if map.open_at(p) else "0")
	var things=sim.objects.places().map(func(p): return [snappedf(p.x,.1),snappedf(p.y,.1)])
	var trees=sim.woods.list.map(func(q): return [snappedf(q.at.x,.1),snappedf(q.at.y,.1)]) if sim.woods else []
	return {"objects":things,"trees":trees,"origin":[map.org.x,map.org.y],"step":STEP,"width":w,"height":h,"ground":ground,"open":"".join(open_)}
