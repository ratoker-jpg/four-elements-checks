extends RefCounted
# The whole economy of a match: purses, workers, buildings, queues, levels. A "part" of the match: step(dt).
signal upgrade_ready(unit)
signal built(unit)
signal upgraded(unit,part)     # a part of a tank went up a level (the journal, 288)
const Economy=preload("res://rts/economy.gd")
const Blocks=preload("res://rts/blocks.gd")
const Deposits=preload("res://rts/deposits.gd")
const Harvest=preload("res://rts/harvest.gd")
const Construct=preload("res://rts/construct.gd")
const Produce=preload("res://rts/produce.gd")
const Tech=preload("res://rts/tech.gd")
const Looks=preload("res://rts/house_looks.gd")
const Late=preload("res://rts/late.gd")
const Ruin=preload("res://rts/ruin.gd")
const Burn=preload("res://rts/burn.gd")
const R2=preload("res://rts/r2.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const SRules=preload("res://rts/s_rules.gd")
var sim
var cfg
var blocks
var deposits
var harvest
var build
var produce
var tech                    # the laboratory (tech.gd)
var looks                   # what of it is to be seen on the buildings (house_looks.gd)
var look_turn=0
var late                    # the buildings of T3 (late.gd)
var research=[]
var stats=[]
var log=[]               # team -> event -> second
var costs={}             # heavy moments: what -> longest ms

func _init(match_):
	sim=match_
	cfg=sim.econ
	for team in sim.sides.size():
		research.append(null)
		log.append({})
		sim.purses.append(Economy.new(cfg,sim.book.minerals+sim.traits.minerals(team)))
		stats.append({"built":0,"tanks":0,"workers":0,"lost":0,"killed":0,"damage":0.,"ups":0})
	blocks=Blocks.new(sim.field)
	deposits=Deposits.new(sim)
	harvest=Harvest.new(sim)
	build=Construct.new(sim)
	produce=Produce.new(sim)
	tech=Tech.new(sim,sim.mode!="bare")
	looks=Looks.new(self)
	late=Late.new(sim,sim.mode!="bare")
	sim.unit_added.connect(on_added)
	sim.unit_gone.connect(on_gone)

func cost(what:String,since:int):
	costs[what]=maxf(costs.get(what,0.),(Time.get_ticks_usec()-since)/1000.)
func log_once(team:int,key:String):
	if not log[team].has(key): log[team][key]=snappedf(sim.clock,.1)
func finished(team:int,kind:String)->Array:
	return sim.units.values().filter(func(u): return u.team==team and u.kind==kind and u.alive and u.progress>=1.)

# ---------- coming and going ----------
func on_added(u):
	var purse=sim.purses[u.team]
	match u.kind:
		"harvester":
			u.job=Harvest.fresh(sim.mode!="bare")
			if u.body.rig.has_method("follow"): u.body.rig.follow(u,sim)          # our own harvester shows the work by itself
			purse.reserve("u%d"%u.id,purse.energy_of(u.kind))
		"builder":
			u.job=Construct.fresh()
			if not sim.blind: u.body.rig.equip(cfg.build_tool)
			purse.reserve("u%d"%u.id,purse.energy_of(u.kind))
		"tank": purse.reserve("u%d"%u.id,purse.energy_of(u.body.hull_type))
		"hq": u.job=Produce.fresh()
		_:
			u.job=Produce.fresh()
			if u.kind=="factory" and FactoryLevels.on(cfg): u.job.level=1
			purse.reserve("u%d"%u.id,purse.energy_of(u.kind))

func on_gone(u):
	if PaidMods.on(cfg) and u.kind=="tank" and u.job.get("paid_install")!=null: PaidMods.cancel(sim,u,"unit_lost")
	looks.forget(u)
	var purse=sim.purses[u.team]
	purse.release("u%d"%u.id)
	if u.kind=="harvester":
		harvest.leave(u)
		purse.lost_raw+=u.job.load
		u.job.load=0.
	elif u.kind=="builder":
		build.leave(u)
		produce.lost_builder[u.team]=sim.clock
	elif u.building() and u.kind!="hq": remove_building(u)
	if not u.building() or u.kind!="hq": stats[u.team].lost+=int(u.kind=="tank")

# A new site: the walls go up from here, the ground closes now.
func raise_building(team:int,type:String,at:Vector2,yaw:float,price:float):
	var t=Time.get_ticks_usec()
	var node=load("res://"+type+".tscn").instantiate()
	sim.stage.add_child(node)
	node.position=sim.stage.place(at)
	node.rotation_degrees.y=yaw
	node.set_color(sim.color(team))
	node.set_process(false)
	if node.has_method("set_tier"): node.set_tier(1 if type=="factory" and FactoryLevels.on(cfg) else sim.purses[team].tier)
	node.set_build_progress(0.)
	var u=sim.add_unit(team,type,node)
	u.at=at
	u.half=float(cfg.size[type][0])
	u.tall=float(cfg.size[type][1])
	u.progress=0.
	u.full=float(cfg.hp[type])
	u.hp_left=u.full*.1
	u.seen_hp=u.hp_left
	u.job.yaw=yaw
	u.job.cost=price
	u.set_meta("front",build.front(yaw))
	if not sim.blind:
		var burn=Burn.new()
		sim.add_child(burn)
		burn.start(u,sim)
	blocks.add(u.id,build.rect_at(at,u.half))
	if sim.woods:
		sim.woods.site(build.rect_at(at,u.half))
		if sim.woods.view: sim.woods.view.mow(build.rect_at(at,u.half).grow(.5))
	for m in sim.fleet.units: if not m.arrived: m.due=true
	cost("building up",t)
	return u

func finished_building(u):
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("construction_completed",u.team,"Works.finished_building",{"building":sim.diagnostic_ref(u),"cost":u.job.get("cost",0.),"elements":u.job.get("elements",0.)})
	if u.kind=="powerplant": sim.purses[u.team].plants+=1
	if u.kind=="outpost": sim.purses[u.team].outposts+=1
	stats[u.team].built+=1
	log_once(u.team,"first building")
	log_once(u.team,u.kind)
	built.emit(u)
	if u.kind=="factory": sim.traits.factory_ready(u)
	late.came(u)

func remove_building(u):
	var t=Time.get_ticks_usec()
	var purse=sim.purses[u.team]
	if u.kind=="powerplant" and u.progress>=1.: purse.plants-=1
	if u.kind=="outpost" and u.progress>=1.: purse.outposts-=1
	if u.progress>=1.: late.went(u)
	purse.lost_raw+=u.job.store
	u.job.store=0.
	var work:float=u.job.get("work",0.)      # economy.r2: the portion in work goes with the separator
	if work>0.:
		purse.lost_raw+=work
		purse.burned+=work
		u.job.work=0.
	if u.kind=="laboratory": tech.razed(u)
	for q in u.job.queue:
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("production_aborted",u.team,"Works.remove_building",{"building":u.id,"item":q,"reason":"building_removed"})
		purse.release("q%d"%q.id)
	u.job.queue.clear()
	if u.job.mover!=null: produce.stop_factory(u)
	blocks.remove(u.id)
	cost("building down",t)

# A started site is given up: three quarters of the price come back.
func cancel_site(u)->String:
	if not u.alive or u.progress>=1.: return "Отменять нечего"
	sim.purses[u.team].refund(u.job.cost*float(cfg.refund_started),u.job.get("elements",0.)*float(cfg.refund_started))
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("construction_cancelled",u.team,"Works.cancel_site",{"building":u.id,"progress":u.progress,"refund_m":u.job.cost*float(cfg.refund_started),"refund_e":u.job.get("elements",0.)*float(cfg.refund_started)})
	sim.forget(u)
	u.body.hide()
	sim.retired.append([u.body,sim.clock+1.])
	return ""

# A finished building of the own is taken down: half of its price comes back, the energy with it.
func demolish(u)->String:
	var rule=sim.traits.rule("demolish")
	if not rule.on: return "Сносить нельзя"
	if not u.alive or not u.building() or u.kind=="hq": return "Штаб не снести"
	if u.progress<1.: return "Стройку не сносят, а отменяют"
	if late.drive.burning(u): return "Реактор уже не остановить"
	if tech.refitting(u): tech.cancel_refit(u)
	while u.kind!="laboratory" and not u.job.queue.is_empty():      # what a laboratory gives back: tech.gd
		if produce.cancel(u)!="": break
	sim.purses[u.team].refund(u.job.cost*float(rule.share),u.job.get("elements",0.)*float(rule.share))
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("building_demolished",u.team,"Works.demolish",{"building":u.id,"refund_m":u.job.cost*float(rule.share),"refund_e":u.job.get("elements",0.)*float(rule.share)})
	sim.forget(u)
	u.body.hide()
	sim.retired.append([u.body,sim.clock+1.])
	return ""

func ruin(u):
	var t=Time.get_ticks_usec()
	if sim.blind: u.body.hide()
	else:
		if u.kind=="turret": u.body.douse()
		var r=Ruin.new()
		sim.add_child(r)
		r.start(u,sim)
	cost("ruin",t)

# ---------- levels ----------
func pending(u)->int:
	if preload("res://rts/paid_mod_quotes.gd").on(cfg) and u.kind=="tank": return 0
	if u.c==null: return 0
	var n=0
	for need in cfg.xp.steps: n+=int(u.xp>=float(need))
	return mini(n-u.ups,room(u))

# The highest level a side may give a part of a tank: M1 in T1, M2 in T2, M3 in T3 while its workshop stands, M2 without one;
# one more for a side behind.
func top_mod(team:int)->int:
	var tier:int=sim.purses[team].tier
	var most:int=Economy.top(sim.econ)      # a level of the next wave is not given to a side behind either
	return mini(3 if most>=3 else most,(tier if tier<3 or late.mastery(team) else 2)+sim.comeback.extra_mod(team))
# Of one tank: levels collected while its side was helped stay within reach after the help is gone (brief 94).
func top_of(u)->int: return maxi(top_mod(u.team),u.held_top if u.held>0 else 0)
func room_to(u,top:int)->int: return maxi(0,top-u.body.hull_mod)+maxi(0,top-u.body.turret_mod)
# Levels it may collect or take: by the ceiling of now, or what it already holds if that is more.
func room(u)->int: return maxi(room_to(u,top_mod(u.team)),mini(u.held,room_to(u,top_of(u))))

# Why a part at this level may not go higher now, "" if it may.
func closed(team:int,level:int,u=null)->String:
	if level<(top_of(u) if u else top_mod(team)): return ""
	if level==2 and sim.purses[team].tier>=3: return "M3 откроет оружейный цех"
	if level>=3: return "Это уже M3"
	return "M%d только на T%d"%[level+1,level+1] if level+1<=Economy.top(sim.econ) else "M%d будет в следующем обновлении"%(level+1)

# The model and the numbers change at once, the share of health stays.
# The second gun of a turret: paid, grown for some seconds (posts.gd), the price goes into what a teardown gives back.
func grow_turret(u)->String:
	if SRules.on(cfg,"turret_bases"): return "У турели нет улучшения"
	var q:Dictionary=sim.traits.rule("turret").upgrade
	if u.progress<1.: return "Ещё строится"
	if u.job.get("level",1)==2 or u.job.get("growing",0.)>0.: return "Вторая пушка уже стоит"
	var purse=sim.purses[u.team]
	var reason=purse.shortage(float(q.minerals))
	if reason!="": return reason
	purse.pay(float(q.minerals))
	u.job.cost+=float(q.minerals)
	u.job.growing=float(q.time)
	if not sim.blind: u.body.upgrade()
	return ""

func upgrade(u,part:String,hull_target=null,gun_target=null)->String:
	if PaidMods.on(cfg) and u.kind=="tank": return PaidMods.start(sim,u,part,hull_target,gun_target)
	if u.kind=="turret": return "У турели нет корпуса" if part=="hull" else grow_turret(u)
	var t=u.body
	if not t.alive: return "Танк уже подбит"      # shot between two steps: not yet taken out of the list
	var full=closed(u.team,t.hull_mod if part=="hull" else t.turret_mod,u)
	if full!="": return full
	if pending(u)<=0: return "Опыта пока мало"
	var share=t.hp/t.max_hp
	var facing=t.turret.rotation
	if sim.fight.fx:
		sim.fight.fx.stream_forget(t)
		sim.fight.fx.status_clear(t)
	t.lean.get_parent().remove_child(t.lean)
	t.lean.queue_free()
	t.meshes.clear()
	t._muzzle_anchor=null
	t.setup(t.hull_type,t.turret_type,t.faction_color,t.hull_mod+int(part=="hull"),t.turret_mod+int(part=="gun"))
	t.turret.rotation=facing
	t.max_hp=sim.hulls.hulls[t.hull_type].hp*sim.hulls.m_level_multipliers[str(t.hull_mod)].hp
	t.hp=t.max_hp*share
	t.equip()
	u.seen_hp=t.hp
	u.m.top=t.h.maxSpeed
	u.m.turn=t.h.maxTurnSpeed
	u.m.mass=t.h.mass
	tech.reached(u.team,t)
	tech.perks.dress(u)
	for k in sim.fight.keys(u.c): sim.fight.tally(k)
	u.ups+=1
	stats[u.team].ups+=1
	u.held=maxi(0,u.held-1)
	u.told=mini(u.told,pending(u))
	if (t.hull_mod if part=="hull" else t.turret_mod)==3: late.grown(u)
	upgraded.emit(u,part)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("tank_upgraded",u.team,"Works.upgrade",{"unit":u.id,"part":part,"hull_mod":t.hull_mod,"gun_mod":t.turret_mod,"xp":u.xp})
	return ""

# Only used by PaidMods.step after the immutable paid transaction completes.
func apply_paid_mods(u,q:Dictionary):
	var t=u.body
	var share:float=t.hp/t.max_hp
	var facing=t.turret.rotation
	var old_h:int=t.hull_mod
	var old_g:int=t.turret_mod
	# configure/equip refresh derived stats and reset energy, shells, crit. Preserve the running values,
	# including those modified by a later perk dress. Never restore derived damage or speed.
	var runtime={}
	for key in ["reserve","empty_lock","shells","burst","crit","energy","charge","spin","cooldown","heat","burn_rate","source_id","tracer_wait","firing","muzzle_side","turret_rate","last_point","last_factor"]: runtime[key]=t.get(key)
	var bank={"at":u.c.bank_at,"point":u.c.bank_point,"target":u.c.bank_target}
	var had_shield:bool=tech.perks.shields.has(u.c)
	var shield=tech.perks.shields[u.c].duplicate(true) if had_shield else null
	if sim.fight.fx:
		sim.fight.fx.stream_forget(t)
		sim.fight.fx.status_clear(t)
	t.lean.get_parent().remove_child(t.lean)
	t.lean.queue_free()
	t.meshes.clear()
	t._muzzle_anchor=null
	t.setup(t.hull_type,t.turret_type,t.faction_color,q.hull_to,q.gun_to)
	t.turret.rotation=facing
	t.max_hp=sim.hulls.hulls[t.hull_type].hp*sim.hulls.m_level_multipliers[str(t.hull_mod)].hp
	t.hp=t.max_hp*share
	t.equip()
	u.m.top=t.h.maxSpeed
	u.m.turn=t.h.maxTurnSpeed
	u.m.mass=t.h.mass
	tech.reached(u.team,t)
	tech.perks.dress(u)
	for key in runtime: t.set(key,runtime[key])
	# Retain absolute ammo; clamp only if a new capacity is lower. Higher capacity never gives a free refill.
	if t.turret_type=="shotgun": t.shells=mini(t.shells,int(t.stats.clip_size))
	if t.turret_type=="ricochet": t.energy=minf(t.energy,float(t.stats.energy_capacity))
	t.hp=t.max_hp*share
	u.seen_hp=t.hp
	u.c.bank_at=bank.at
	u.c.bank_point=bank.point
	u.c.bank_target=bank.target
	if had_shield: tech.perks.shields[u.c]=shield
	else: tech.perks.shields.erase(u.c)
	for k in sim.fight.keys(u.c): sim.fight.tally(k)
	var steps:int=(t.hull_mod-old_h)+(t.turret_mod-old_g)
	u.ups+=steps
	stats[u.team].ups+=steps
	u.held=0
	u.told=0
	if t.hull_mod>old_h:
		if t.hull_mod==3: late.grown(u)
		upgraded.emit(u,"hull")
	if t.turret_mod>old_g:
		if t.turret_mod==3: late.grown(u)
		upgraded.emit(u,"gun")

func veterans():
	if SRules.no_xp(cfg):      # no experience at all: only the harm is counted for the summary
		for u in sim.units.values():
			var c=u.c
			if c==null or c.dealt<=u.seen_dealt: continue
			stats[u.team].damage+=c.dealt-u.seen_dealt
			u.seen_dealt=c.dealt
		return
	var tops:=[]
	for team in sim.sides.size(): tops.append(top_mod(team))
	for u in sim.units.values():
		var c=u.c
		if c==null: continue
		var d:float=c.dealt
		# nothing new since the last look: the same answer
		var mods:int=((tops[u.team]*16+u.ups)*16+u.body.hull_mod)*16+u.body.turret_mod
		if d==u.seen_dealt and c.earned==u.seen_earned and u.xp==u.weighed_xp and mods==u.weighed_mods: continue
		if d>u.seen_dealt: stats[u.team].damage+=d-u.seen_dealt
		u.seen_dealt=d
		u.xp+=(u.c.earned-u.seen_earned)*sim.comeback.boost(u.team)
		u.seen_earned=u.c.earned
		# experience past the ceiling of the level burns
		var last:int=u.ups+room(u)
		if last<cfg.xp.steps.size(): u.xp=minf(u.xp,float(cfg.xp.steps[last-1]) if last>0 else 0.)
		var n=pending(u)
		if sim.comeback.extra_mod(u.team):
			u.held=n
			u.held_top=top_mod(u.team)
		if n>u.told:
			sim.note_at=u.pos()
			sim.note.emit(u.team,"Танк набрал опыт: корпус (Z) или пушка (X)")
			upgrade_ready.emit(u)
		u.told=n
		u.weighed_xp=u.xp
		u.weighed_mods=mods

# ---------- time ----------
func step(dt:float):
	if blocks.jobs:
		var at:=Time.get_ticks_usec()
		blocks.step()
		cost("opening the ground, a piece",at)
	build.sweep()
	tech.tick(dt)
	for u in sim.units.values():
		if u.kind!="harvester" and u.kind!="builder" or sim.out(u.team): continue
		if u.kind=="harvester":
			var t:=Time.get_ticks_usec()
			harvest.step(u,dt)
			if Time.get_ticks_usec()-t>3000: cost("harvester "+u.order.type+" "+str(u.job.get("phase","")),t)
		elif u.kind=="builder" and u.order.type=="build":
			var t:=Time.get_ticks_usec()
			build.step(u,dt)
			if Time.get_ticks_usec()-t>3000: cost("builder "+u.order.type,t)
	var from:=Time.get_ticks_usec()
	produce.step(dt)
	if Time.get_ticks_usec()-from>3000: cost("factories",from)
	if R2.on(cfg): R2.step(self,dt)
	else:
		for u in sim.units.values():
			if u.kind=="separator" and u.progress>=1. and not sim.out(u.team): separate(u,dt)
	late.step(dt)
	if PaidMods.on(cfg):
		for u in sim.units.values():
			if u.kind=="tank" and u.job.get("paid_install")!=null: PaidMods.step(self,u,dt)
	veterans()

func separate(b,dt:float):
	var purse=sim.purses[b.team]
	var c=tech.cycle(b)
	var j=b.job
	if purse.deficit() or tech.refitting(b): return
	if j.cycle<=0. and j.store<float(c.raw)-.001:
		purse.sep_wait+=dt
		return
	if j.cycle<=0.:
		j.store-=float(c.raw)
		purse.converted+=float(c.raw)
	j.cycle+=dt*tech.speed(b)
	if j.cycle<float(c.time): return
	j.cycle=0.
	purse.earn(float(c.minerals))
	purse.elements+=float(c.elements)
	purse.made_elements+=float(c.elements)

# Lamps, gates, smoke of the buildings.
func animate(dt:float):
	look_turn+=1
	looks.step()
	for u in sim.units.values():
		if u.m!=null or u.progress<1.: continue
		# in the fog a foreign building stays as it was seen the last time
		if sim.hostile(sim.player,u.team) and not sim.seen(sim.player,u): continue
		if (u.id+look_turn)%6==0:      # ten times a second is enough
			looks.show(u)
			if u.body.has_method("hurt"):
				u.body.hurt(1.-u.hp_left/u.full)
				u.body.weather(sim.clock)
		if u.kind=="hq":
			late.drive.show(u)
			continue
		var on=not sim.purses[u.team].deficit() and (not tech.refitting(u) or u.kind=="separator" and R2.grows_on(cfg,u))
		if u.kind=="separator": u.body.working=on and (R2.fed(sim,u) if R2.on(cfg) else u.job.cycle>0. or u.job.store>=float(tech.cycle(u).raw))
		elif u.kind=="powerplant": u.body.working=true
		elif u.kind=="outpost":
			u.body.working=not tech.refitting(u)
			if u.body.bin>u.body.KEEP: u.body.haul(u.body.bin-u.body.KEEP)      # the bunker is emptied as it fills
		elif u.kind=="laboratory":
			u.body.working=on and not u.job.queue.is_empty()
			u.body.set_section(tech.section(u))
		elif not u.kind in late.KINDS: u.body.powered=on
		# the second gun is seen as far on as the rules have it
		if u.kind=="turret" and u.job.get("growing",0.)>0.:
			u.body.follow(1.-u.job.growing/float(sim.traits.rule("turret").upgrade.time),wrapf(sim.posts.aim_of(u)-u.body.rotation.y,-PI,PI))
		late.animate(u)
		var t:float=sim.show_time(u,dt)
		if t>0.: u.body.advance(t)

# Raw material: what left the ground is somewhere or was lost.
func raw_balance(team:int)->float:
	var purse=sim.purses[team]
	var held=0.
	for u in sim.units_of(team):
		if u.kind=="harvester": held+=u.job.load
		elif u.building(): held+=u.job.get("store",0.)
	for u in sim.units_of(team):
		if u.building(): held+=u.job.get("work",0.)
	return purse.mined-(held+purse.stock+purse.emergency_work+purse.converted+purse.handed+purse.lost_raw)

func summary(team:int)->String:
	var p=sim.purses[team]
	var s=stats[team]
	var t=int(sim.clock)
	return "Время %d:%02d · добыто сырья %d · построено зданий %d · танков сделано %d, потеряно %d · урон %d"%[t/60,t%60,int(p.mined),s.built,s.tanks,s.lost,int(s.damage)]

func finish():
	for u in sim.units.values():
		if u.kind=="builder": u.body.rig.stop()
		if u.building() and u.kind!="hq": u.body.queue_free()
		if u.kind=="factory" and u.job.mover!=null: u.job.tank.queue_free()
	deposits.restore()
	blocks.restore()

# When the match has left the tree (match.gd, _exit_tree).
func let_go():
	looks.works=null
	# the books and the late buildings name their owner, who names them: two that hold each other are never freed
	tech.perks.tech=null
	tech.percents.tech=null
	for q in [late.trade,late.drive,late.ward]: q.late=null
