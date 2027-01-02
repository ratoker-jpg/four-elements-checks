extends RefCounted
# Optional GAME-only faction use. No edits to resource grants, speed, territory,
# repair, enemy knowledge or shared pathfinder. Every bonus read is the player's own.
const Flags=preload("res://rts/bot/k4_hard_flags.gd")
var logged=false
var profile={}
var own_name=""
static func setup(w):
	if not Flags.active(w.sim.econ,"hard_factions_v1",w.bot.level,w.bot.team,w.sim.sides.size()): return null
	var f=load("res://rts/bot/k4_faction.gd").new()
	f.profile=w.sim.traits.of_team[w.bot.team].duplicate(true)
	f.own_name=str(w.sim.sides[w.bot.team].get("faction",""))
	return f

func traits_row()->Dictionary:
	return {"faction":own_name,"own_tank_speed":float(profile.get("own_speed",1.)),
		"water_speed_override":profile.get("water_speed",null),"territory_spread":float(profile.get("spread",1.)),
		"start_mineral_bonus":float(profile.get("minerals",0.)),"reactor_penalty_factor":float(profile.get("reactor_heat",1.)),
		"first_factory_gift":profile.get("gift",[]),"righting_multiplier":float(profile.get("righting",1.)),
		"active":not profile.is_empty()}

func announce(w):
	if logged: return
	logged=true
	var data=traits_row()
	data["real_start_bank"]=w.view.purse.get("start_minerals")
	data["real_bank_now"]=w.view.purse.get("minerals")
	# The normal legal cost/territory checks already use the grant and territory.
	# Do not reserve or credit a second copy, and don't order an early unsupported build.
	var why=[]
	if profile.has("minerals"): why.append("opening_uses_real_granted_balance")
	if profile.has("reactor_heat"): why.append("native_recovery_multiplier_no_extra_ignition")
	if profile.has("spread"): why.append("actual_territory_controls_when_center_construction_is_legal")
	if profile.has("righting"): why.append("native_righting_only")
	if profile.has("gift"): why.append("own_gift_notice_and_scout_opportunity" if w.k4_intel!=null else "native_gift_strategy_off")
	if profile.has("own_speed") or profile.has("water_speed"): why.append("compare_scout_approaches_by_own_terrain_eta")
	if why.is_empty():why.append("no_faction_bonuses_active")
	w.bot.tell("k4_faction",[data,why])

# The estimates are movement-time proxies: public terrain factors, no acceleration,
# other tanks or actual traffic. Neutral estimates help isolate what THIS bonus changes.
static func route_metrics(path:PackedVector2Array,from:Vector2,to:Vector2,top:float,terrain:Callable,known_risk:Callable,own_speed:float,water_speed:float,ordinary_water:float,road_speed:float)->Dictionary:
	if path.is_empty() or path[-1].distance_to(to)>4.:return {}
	var p=from
	var normal=0.;var actual=0.;var danger=0.;var wet_m=0.;var own_m=0.
	var route=path.duplicate();route.append(to)
	for q in route:
		var dist=p.distance_to(q)
		if dist>.001:
			var steps=maxi(1,ceili(dist/3.))
			var metres=dist/steps
			for i in steps:
				var at=p.lerp(q,(float(i)+.5)/steps)
				var surface=terrain.call(at) # [wet, paved, our own controlled territory]
				var neutral:float=ordinary_water if surface[0] else (road_speed if surface[1] else 1.)
				var player:float=water_speed if surface[0] else (road_speed if surface[1] else 1.)*(own_speed if surface[2] else 1.)
				normal+=metres/maxf(.01,top*neutral)
				actual+=metres/maxf(.01,top*player)
				if surface[0]:wet_m+=metres
				elif surface[2]:own_m+=metres
				danger+=metres*float(known_risk.call(at))
		p=q
	return {"neutral_eta":normal,"faction_eta":actual,"observed_risk":danger,"wet_m":wet_m,"own_m":own_m}

static func choice(rows:Array)->Dictionary:
	if rows.is_empty() or rows[0].is_empty():return {}
	var baseline=rows[0]
	var normal=baseline
	var own=baseline
	for row in rows:
		# Don't choose a route with more currently visible danger due to a movement bonus.
		if row.is_empty() or row.observed_risk>baseline.observed_risk+.01:continue
		if row.neutral_eta<normal.neutral_eta:normal=row
		if row.faction_eta<own.faction_eta:own=row
	# Keep the normal scout approach unless the faction-aware estimate changes the
	# best candidate and still gives a material advantage over the original approach.
	if own.point==normal.point or baseline.faction_eta-own.faction_eta<maxf(1.,baseline.faction_eta*.05):return {"pick":baseline,"neutral_pick":normal.point,"reason":"no_material_faction_specific_route"}
	return {"pick":own,"neutral_pick":normal.point,"reason":"own_terrain_bonus_changes_fastest_safe_approach"}

func scout_point(w,unit,start:Dictionary,normal:Vector2)->Vector2:
	if not profile.has("own_speed") and not profile.has("water_speed"):return normal
	if not w.bot.may() or unit.m==null or unit.m.rover>0. or w.sim.fleet.water==null:return normal
	var water=w.sim.fleet.water
	var world=w.sim.field
	var from:Vector2=unit.pos()
	var home:Vector2=w.view.home().at
	var enemy:Vector2=start.pos
	var direction=enemy.direction_to(home)
	if direction.is_zero_approx():return normal
	var points:Array=[normal]
	# Same scouting destination region (<30m from the public starting location).
	# The choices are ordinary waypoints, not a way to bypass pathing.
	for side in [-1.,1.]:
		points.append(enemy+direction.rotated(side*.73)*23.)
	var known=[]
	for e in w.view.foe_tanks():known.append([e.pos(),25.])
	for e in w.view.foe_buildings():
		if e.kind=="turret":known.append([e.pos,30.])
	var terrain=func(p):return [water.at(p),water.road.on and water.paved(p),w.sim.traits.own_ground(w.bot.team,p)]
	var risk=func(p):
		var n=0
		for e in known:
			if p.distance_to(e[0])<e[1]:n+=1
		return n
	var out=[]
	var default_wet=float(water.cfg.speed)
	var default_road=float(water.road.speed) if water.road.on else 1.
	for a in points:
		var p:Vector2=world.settle(a,2.5)
		if p.distance_to(enemy)>=29. or p.distance_to(a)>5.:out.append({});continue
		var route=world.route(from,p) # standard player's physical traversal
		var row=route_metrics(route,from,p,maxf(.1,unit.m.top),terrain,risk,float(profile.get("own_speed",1.)),float(profile.get("water_speed",default_wet)),default_wet,default_road)
		if not row.is_empty():row["point"]=p
		out.append(row)
	var plan=choice(out)
	if plan.is_empty():return normal
	w.bot.tell("k4_faction_scout",["route_proxy",unit.id,start.team,plan.reason,plan.pick.point,plan.neutral_pick,out])
	return plan.pick.point
