extends RefCounted
# What every side of a match sees and remembers: feeds Vision and Territory from the units. Pure data, so the fog is
# the same with a picture (ui/sight.gd) and without one (headless fights of bots).
const PLATES=.5            # the floor spreads slowly and recounting it is the dear part
var sim
var vision
var territory
var rules:Dictionary
var fresh=[]              # buildings announced but not yet placed
var owed=0.
var floor_owed=0.

func _init(match_,vision_,territory_,rules_:Dictionary):
	sim=match_
	vision=vision_
	territory=territory_
	sim.territory=territory_
	rules=rules_
	if rules.get("trees",{}).get("on",false) and sim.woods: vision.shade=Shade.of(sim.woods,sim.stage.map,rules.trees)
	for u in sim.units.values(): if u.building(): settle(u)
	sim.unit_added.connect(born)
	sim.unit_gone.connect(gone)
	sim.sight=sees
	sim.explored=func(team,p): return vision.explored_at(team,p)
	sim.vision=vision
	eyes()
	vision.refresh()
	note()

# Without a picture: its own ground, stepped as a part of the match.
static func headless(match_):
	var settings=JSON.parse_string(FileAccess.get_file_as_string("res://rts/vision_rules.json"))
	var plates=Territory.from_map(match_.stage.map,settings.territory)
	var eyes_=Vision.from_map(match_.stage.map,plates,settings.vision)
	eyes_.set_count(match_.sides.size())
	eyes_.ally(match_.camps)
	# half as often as on the screen: recounting is the dearest part of a fight with no picture
	eyes_.cfg.update_hz=float(eyes_.cfg.update_hz)*.5
	var senses=load("res://rts/senses.gd").new(match_,eyes_,plates,settings)
	match_.parts.append(senses)
	return senses

func step(dt:float):
	owed+=dt
	floor_owed+=dt
	if owed>=1./vision.cfg.update_hz-.001:
		eyes()
		owed=0.
	if floor_owed>=PLATES-.001:
		territory.step(floor_owed)
		floor_owed=0.
	vision.step(dt)
	note()

# ---------- buildings ----------
# Announced before its place and its mover are written: only when settled is it known to be a building at all
# (a new tank looks like one and would paint the middle of the map).
func born(u): fresh.append(u)
# The map cells a building stands on.
static func cells_under(u)->Array:
	var half=float(u.half)
	var a=Vector2i(((u.at-Vector2.ONE*half)/LandMap.CELL).round())
	var n=int(roundf(half*2./LandMap.CELL))
	var cells=[]
	for x in n: for y in n: cells.append(a+Vector2i(x,y))
	return cells
func settle(u):
	if not u.alive or not u.building(): return
	vision.building(u.id,u.team,u.at,float(u.half),{"kind":u.kind})
	var cells=cells_under(u)
	var radius=float(rules.plate_radius_cells.get(u.kind,rules.plate_radius_cells.building))
	territory.add(u.id,u.team,cells,radius,u.kind=="hq",sim.traits.spread(u.team))
func gone(u):
	if not u.building(): return
	fresh.erase(u)
	vision.remove_building(u.id)
	territory.remove(u.id)
	territory.remove(-u.id)          # the wider land of a rebuilt outpost (posts.gd)

# ---------- sight ----------
# Who has just passed behind a trunk is not lost at once: for a moment more he counts as seen.
var seen_at={}             # number of a side * 65536 + id of a unit -> second of the match
var noted=-1
const PART=6               # squares of nine: less of a machine than that is not noticed
func note():
	if vision.serial==noted: return
	noted=vision.serial
	var linger:float=vision.cfg.linger
	if linger<=0.: return
	for key in seen_at.keys(): if sim.clock-seen_at[key]>linger: seen_at.erase(key)
	for u in sim.units.values():
		if u.building(): continue
		var p:Vector2=u.pos()
		for team in sim.sides.size():
			if sim.hostile(team,u.team) and vision.lit(team,p)>=PART: seen_at[team*65536+u.id]=sim.clock

func sees(team:int,u)->bool:
	if u.kind=="drone": return vision.sees(team,u.pos())        # they carry no number
	# whoever was just seen needs no second look: hundreds of such questions a step, and the memory answers most of them
	if not u.building(): return sim.clock-seen_at.get(team*65536+u.id,-1e9)<vision.cfg.linger or vision.lit(team,u.pos())>=PART or sim.works.tech.perks.tower_sees(team,u)
	return vision.sees_house(team,u.id,u.at) or sim.works.tech.perks.tower_sees(team,u)

func eyes():
	for u in fresh: settle(u)
	fresh.clear()
	var list=sim.sides.map(func(_q): return PackedVector4Array())
	var tall=sim.sides.map(func(_q): return PackedByteArray())
	var map=sim.stage.map
	# the hour is one for everybody (day.gd sight())
	var least:=float(sim.day.rules.least_cells)
	var hour:float=sim.day.factor()
	for u in sim.units.values():
		# what a building shows to whoever looks at it is remembered with it
		if u.kind=="laboratory" or u.kind=="hq":
			var seen=vision.buildings.get(u.id)
			if seen and u.kind=="hq": seen.info.grown=sim.works.tech.grown(u.team)
			elif seen: seen.info.section=sim.works.tech.section(u)
		var p:Vector2=u.pos()
		var full:float=sim.day.day_cells(u)*sim.works.tech.perks.sight(u)
		list[u.team].append(Vector4(p.x,p.y,minf(full,maxf(least,full*hour))*LandMap.CELL,map.ground(p)))
		# a turret of one gun looks as a tank does: the trees hide from it
		tall[u.team].append(int(u.building() and not (u.kind=="turret" and u.job.get("level",1)<2)))
	for i in list.size(): vision.set_sources(i,list[i],tall[i])
