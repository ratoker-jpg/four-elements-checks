extends "res://auto/fight.gd"
const Journal=preload("res://rts/journal.gd")
signal k4_actual_mend(owner:int,medic:int,patient:int,amount:float,game_time:float)
# Guns, targets and damage between tanks are untouched. What a tank does with its hull is decided by its order
# (drill.gd). Added here: fire at workers and buildings when no enemy tank is there to shoot at.
var sim
var aims={}              # crew -> worker or building it shoots at
# experience (rules v2): per tank, what enemies have done to it, what was paid for that and for mending it
var harm={}
var paid={}
var mended={}
# An Isida mends the own harvesters and builders as well (brief 430, rules.json "mend_workers"): they have no crew, so
# they are kept apart from the mates of auto/fight.gd.
var tends={}             # crew of an Isida -> the worker it mends
var seen_hp={}           # worker -> its health at the last look
var struck_at={}         # worker -> when it was last seen to lose some
const UNDER_FIRE=3.      # seconds a worker counts as being shot at
var mending=bool(preload("res://rts/traits.gd").rule("mend_workers").on)

func think(c):
	sim.drill.think(c)

func friends(a:int,b:int)->bool: return not sim.hostile(a,b)

# For the sound (rts/sound): a shell or a bullet struck the ground or a wall.
signal landed(point)
func debris(v:Vector3):
	super.debris(v)
	landed.emit(v)

func character(c):
	if c.hull_half=="viking_ram" and sim.works.tech.perks.charge(c): return
	super.think(c)

# Fog comes later: what a side does not see it does not shoot at.
func spotted(c,u)->bool:
	# a side written off has lost its headquarters: that is asked first, it is one look at a list
	if sim.lost[c.team] and sim.written_off(c.team): return false
	# from below the high ground is another question; on the level there is none
	var target=sim.of_body.get(u.tank)
	if u.tank.position.y>=3.8 and c.tank.position.y<floor_line(u.tank.position.y) and not super.spotted(c,u) and (target==null or not sim.works.tech.perks.tower_sees(c.team,target)): return false
	if target==null: return true
	# nor at what only waits for its blast: a shell there does no harm, and the living get a rest meanwhile
	return not (sim.lost[target.team] and sim.written_off(target.team)) and sim.visible_to(c.team,target)

# In a duel the enemy base is the goal.
func forbidden(_team:int,_p:Vector2)->bool: return false

# ---------- workers and buildings ----------
# The point of it that is nearest to the gun; a building is aimed at just outside its wall.
func edge(u,from:Vector2)->Vector2:
	if not u.building(): return u.pos()
	var r=Rect2(u.at-Vector2.ONE*u.half,Vector2.ONE*u.half*2.)
	return from.clamp(r.position,r.end)
const WORKER_HALF:=1.       # metres from the middle of a worker to its side
func aim_point(c,u)->Vector3:
	var p:Vector2=edge(u,c.m.p)
	if u.building(): p+=p.direction_to(c.m.p)*.8
	return Vector3(p.x,map.height_at(p)+(1.8 if u.building() else (u.lift if u.kind=="drone" else 1.)),p.y)
func in_sight(c,u)->bool: return not field.blocked(eye(c.tank),aim_point(c,u)).is_finite()
func reach_to(c,u)->float: return c.m.p.distance_to(edge(u,c.m.p))

# An explicit order first; else, with no enemy tank that can be shot: the workers, then the buildings.
func pick_siege(c):
	var me=sim.unit_of(c.tank)
	if me==null or sim.written_off(c.team): return null
	var o=me.order
	if o.type=="fell": return sim.woods.mark(o.tree) if sim.woods.stands(o.tree) else null
	if o.type=="attack":
		var t=o.target
		var chosen=t if t.alive and not t.combat() and sim.visible_to(c.team,t) else null
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("siege_choice_reason",c.team,"DuelFight.pick_siege",{"unit":me.id,"reason":"manual_attack_order","requested":sim.diagnostic_ref(t),"selected":sim.diagnostic_ref(chosen)})
		return chosen
	if (c.foe and c.clear) or c.friend or not o.type in ["idle","hold","move","attack_move","patrol"]:
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("siege_choice_reason",c.team,"DuelFight.pick_siege",{"unit":me.id,"reason":"tank_target_friend_or_incompatible_order","enemy_tank":c.foe!=null,"line_clear":c.clear,"friend":c.friend!=null,"order":o.type})
		return null
	var limit=aware(c.tank)
	var best=INF
	var pick=null
	for u in sim.units.values():
		if u.c!=null or not u.alive or sim.written_off(u.team) or not sim.hostile(c.team,u.team): continue
		var d=reach_to(c,u)
		if d>limit: continue
		var score=d+(1000. if u.building() else 0.)-(600. if u.kind=="turret" else 0.)-(3. if aims.get(c)==u else 0.)      # what shoots back comes before the walls
		if score>=best or not sim.visible_to(c.team,u) or not in_sight(c,u): continue      # the dear questions go last
		best=score
		pick=u
	# the short guns reach for the repair drones as well
	if sim.drones.short_gun(c.tank.turret_type):
		for d in sim.drones.list:
			if not sim.hostile(c.team,d.team) or sim.written_off(d.team) or not sim.visible_to(c.team,d): continue
			var far=reach_to(c,d)
			if far>limit or far>=best or not in_sight(c,d): continue
			best=far
			pick=d
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("siege_choice_reason",c.team,"DuelFight.pick_siege",{"unit":me.id,"reason":"lowest_score_of_visible_reachable_candidates" if pick!=null else "no_eligible_target","selected":sim.diagnostic_ref(pick),"score":best,"distance_limit":limit})
	return pick

# Who comes first: a badly hurt tank, then a hurt worker, then a scratched tank. The worst of a kind, the one it has
# already before the others. With an enemy tank to fight only a worker that is being shot at takes its place.
func pick_worker(c):
	if not mending or c.manual or c.tank.turret_type!="isida" or sim.written_off(c.team): return null
	var t:Tank=c.tank
	var mate:Tank=c.friend
	if mate:
		var k:float=mate.hp/mate.max_hp
		if mate.heat!=0.: k=minf(k,1.-absf(mate.heat))
		if k<float(rules.injured): return null
	var foe:Tank=c.foe
	# as for a mate: badly hurt itself and with an enemy all but beaten, it finishes him
	if foe and t.hp<t.max_hp*rules.injured and foe.hp<foe.max_hp*rules.weak and t.position.distance_to(foe.position)<t.weapon_range: return null
	var below:=float(rules.get("injured_calm",rules.injured))
	var had=tends.get(c)
	var pick=null
	var worst:=INF
	for u in sim.units.values():
		if not u.worker() or not u.alive or not friends(u.team,c.team): continue
		var k:float=u.hp_left/u.full
		if u.hp_left<seen_hp.get(u,u.full)-.01: struck_at[u]=clock
		seen_hp[u]=u.hp_left
		# the one it has is mended to the end, a new one is taken from the same line as a scratched tank
		if k>=(.999 if u==had else below): continue
		if c.m.p.distance_to(u.pos())>=rules.near: continue
		if foe and c.clear and clock-float(struck_at.get(u,-1e9))>UNDER_FIRE: continue
		var score:float=k-(.2 if u==had else 0.)
		if score<worst and in_sight(c,u):
			worst=score
			pick=u
	return pick

# One step of the beam on a worker.
func tend(c,u,dt:float):
	var t=c.tank
	thermal(c,dt)
	if not t.alive: return
	c.fighting+=dt
	var end:=aim_point(c,u)
	var local=t.visual.global_basis.orthonormalized().inverse()*(end-t.rule_pivot())
	var yaw=atan2(-local.x,-local.z)
	var limit=deg_to_rad(cfg.elevation)
	var angle=atan2(local.y-t.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length())
	# a house is a wall: a barrel pressed against it on the same floor cannot rise to the height aimed at and need
	# not, at its limit it still hits the wall (454: at 2 m from the wall no gun fired)
	if u.building() and absf(map.height_at(Vector2(end.x,end.z))-map.height_at(c.m.p))<1.: angle=clampf(angle,-limit,limit)
	t.turret.rotation.x=move_toward(t.turret.rotation.x,clampf(angle,-limit,limit),dt*2.)
	var tolerance=deg_to_rad(t.stats.cone_angle*.5) if t.stats.has("cone_angle") else Tank.cfg.turn_tol
	var ready=t.steer(wrapf(yaw-t.turret.rotation.y,-PI,PI),dt,true)<tolerance
	ready=ready and not t.down and reach_to(c,u)<=t.weapon_range and absf(angle)<=limit and absf(t.turret.rotation.x-angle)<.08 and in_sight(c,u)
	if c.state in ["withdraw","reload"] and not c.stuck: ready=false
	c.firing=false
	var active=t.stream_time(ready,true,dt)
	if fx: fx.stream_update(t,active>0.,t.weapon_range,end,"heal")
	if active<=0.: return
	c.firing=true
	c.fighting=0.
	var give:=minf(u.full-u.hp_left,float(t.stats.heal_per_sec)*dt)
	healed+=give
	u.hp_left+=give

# Called at every look of the crew, after its think: a tank that has no order of the player drives up to its worker,
# never further from its post than it would go for a tank.
func tend_drive(c,u):
	var me=sim.unit_of(c.tank)
	if me==null or me.order.type!="idle" or c.hold or c.foe and c.clear: return
	if me.anchor.distance_to(u.pos())>=rules.near: return
	if reach_to(c,u)<=c.tank.weapon_range*.8 and in_sight(c,u):
		if not c.m.arrived: c.m.halt()
		return
	var spot:Vector2=sim.field.settle(u.pos()+u.pos().direction_to(c.m.p)*4.,c.m.keep)
	c.m.go(spot,.6)
	c.m.why="mend"

func choose(c):
	super.choose(c)
	var ward=pick_worker(c)
	if ward:
		tends[c]=ward
		c.friend=null
	else: tends.erase(c)
	if sim.diagnostic_isida.is_valid() and c.tank.turret_type=="isida": sim.diagnostic_isida.call("selection",c,c.friend,0.,0.,0.)
	var u=pick_siege(c)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("siege_target_selected",c.team,"DuelFight.choose",{"unit":sim.diagnostic_ref(sim.unit_of(c.tank)),"previous":sim.diagnostic_ref(aims.get(c)),"target":sim.diagnostic_ref(u),"manual":c.manual,"clear":c.clear})
	if u: aims[c]=u
	else: aims.erase(c)

func remove(c):
	if sim.diagnostic_tank.is_valid() and not c.tank.alive:
		sim.diagnostic_tank.call("loss",sim.unit_of(c.tank),{"last_hit":c.last_hit,"posthumous":c.tank.get_meta("posthumous",[]),"state":c.state,"pending":c.pending})
	aims.erase(c)
	tends.erase(c)
	for book in [harm,paid,mended]: book.erase(c.tank)
	sim.works.tech.perks.removed(c)
	sim.works.late.ward.removed(c)
	super.remove(c)

func update(c,dt:float):
	var ward=tends.get(c)
	if ward!=null and ward.alive and ward.hp_left<ward.full-.01 and not c.manual:
		c.look-=dt
		if c.look<=0. and looks>0:
			looks-=1
			c.look=maxf(c.look+LOOK,LOOK*.5)
			choose(c)
			think(c)
			ward=tends.get(c)
			if ward==null: return
			tend_drive(c,ward)
		tend(c,ward,dt)
		return
	if ward!=null:
		tends.erase(c)
		c.look=0.
	var u=aims.get(c)
	if u==null or not u.alive or (c.foe and c.clear) or c.friend:
		if u!=null and not u.alive:
			aims.erase(c)
			c.look=0.
		super.update(c,dt)
		return
	var t=c.tank
	thermal(c,dt)
	if not t.alive: return
	c.fighting+=dt
	c.look-=dt
	if c.look<=0. and looks>0:
		looks-=1
		c.look=maxf(c.look+LOOK,LOOK*.5)
		choose(c)
		think(c)
		u=aims.get(c)
		if u==null or (c.foe and c.clear) or c.friend: return
	var end=aim_point(c,u)
	var local=t.visual.global_basis.orthonormalized().inverse()*(end-t.rule_pivot())
	var yaw=atan2(-local.x,-local.z)
	var limit=deg_to_rad(cfg.elevation)
	var angle=atan2(local.y-t.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length())
	# a house is a wall: a barrel pressed against it on the same floor cannot rise to the height aimed at and need
	# not, at its limit it still hits the wall (454: at 2 m from the wall no gun fired)
	if u.building() and absf(map.height_at(Vector2(end.x,end.z))-map.height_at(c.m.p))<1.: angle=clampf(angle,-limit,limit)
	t.turret.rotation.x=move_toward(t.turret.rotation.x,clampf(angle,-limit,limit),dt*2.)
	var tolerance=deg_to_rad(t.stats.cone_angle*.5) if t.stats.has("cone_angle") else Tank.cfg.turn_tol
	# a worker under way is led and taken within its width, as a tank is (454): aimed at where it was, the turret
	# trails a hair behind for ever and a gun of single shots never fires at it
	var lead:=0.
	if not u.building() and u.m!=null and t.turret_type in aim.only:
		if aim.lead and dt>0.:
			var next=t.visual.global_basis.orthonormalized().inverse()*(end+Vector3(u.m.v.x,0,u.m.v.y)*dt-t.rule_pivot())
			lead=wrapf(atan2(-next.x,-next.z)-yaw,-PI,PI)/dt
		if aim.window>0. and not t.stats.has("cone_angle"): tolerance=maxf(tolerance,aim.window*atan2(WORKER_HALF,reach_to(c,u)))
	var ready=t.steer(wrapf(yaw-t.turret.rotation.y,-PI,PI),dt,true,lead,tolerance)<tolerance
	var d=reach_to(c,u)
	ready=ready and not t.down and d<=t.weapon_range and absf(angle)<=limit and absf(t.turret.rotation.x-angle)<.08 and in_sight(c,u)
	if t.turret_type=="vulcan" and vulcan_waits(c): ready=false
	c.firing=false
	fire_siege(c,u,end,d,ready,dt)

func fire_siege(c,u,end:Vector3,d:float,ready:bool,dt:float):
	var t=c.tank
	var a=t.stats
	if t.turret_type in ["flamethrower","freeze","isida"]:
		var active=t.stream_time(ready,false,dt)
		if fx: fx.stream_update(t,active>0.,t.weapon_range,end,"damage")
		if active<=0.: return
		c.firing=true
		c.fighting=0.
		if c.gun_half=="flamethrower_scorch": sim.works.tech.perks.scorch_way(c,Vector2(end.x,end.z))
		var amount=t.damage*active*t.falloff(d)
		var taken=sim.hurt(u,amount,c)
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("siege_fire",c.team,"DuelFight.fire_siege",{"unit":sim.diagnostic_ref(sim.unit_of(c.tank)),"target":sim.diagnostic_ref(u),"active_seconds":active,"damage":taken})
		if t.turret_type=="isida": t.hp=minf(t.max_hp,t.hp+taken*a.self_heal_pct/100.)
		return
	var weight=maxf(0.,dt-(1.-t.spin)*a.spinup) if t.turret_type=="vulcan" else 1.
	if t.turret_type=="vulcan": ready=vulcan_heats(c,ready,dt)
	var before=t.charge
	t.tracer_wait-=dt
	var result=t.trigger(null,ready,dt)
	if fx and before<0. and t.charge>=0.: fx.charge(t)
	if result<=0: return
	c.shots+=1
	c.fighting=0.
	var amount=t.damage
	if a.has("damage_min"): amount=rng.randf_range(a.damage_min,a.damage_max)
	match t.turret_type:
		"vulcan": amount*=weight
		"smoky":
			if rng.randf()*100.<t.crit:
				amount=a.crit_damage
				t.crit=a.crit_chance_pct
			else: t.crit+=a.crit_chance_growth
		"shotgun": amount=a.pellets*a.damage_per_pellet*(1. if u.building() else .6)
	if fx and (t.turret_type!="vulcan" or t.tracer_wait<=0.):
		t.muzzle_side*=-1
		fx.shot(t,end,null,Callable(),false)
		t.muzzle_side*=-1
		if t.turret_type=="vulcan": t.tracer_wait=.095
	var dealt=amount*t.falloff(d)*t.house_share()
	if c.gun_half!="": dealt*=sim.works.tech.perks.edge(c,u.hp_left>=u.full-.01)
	if c.gun_half=="twins_ball" and rng.randf()<float(sim.works.tech.perks.gives("twins_ball").chance): dealt*=1.+float(sim.works.tech.perks.gives("twins_ball").damage)
	sim.hurt(u,dealt,c)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("siege_fire",c.team,"DuelFight.fire_siege",{"unit":sim.diagnostic_ref(sim.unit_of(c.tank)),"target":sim.diagnostic_ref(u),"trigger_result":result,"requested_damage":dealt})
	if c.gun_half=="twins_spin": sim.works.tech.perks.spun(c,u.id)
	if t.turret_type=="thunder": splash_ground(c,end,u,amount)

var ramming:=false       # this blow is of the hull, not of the gun
var covering:=false      # this one was meant for a neighbour
func damage(t:Tank,value:float,by:Crew):
	var c=of.get(t)
	# a side that is out neither harms nor is harmed: what is left of it blows up by itself
	if by and c and (sim.written_off(c.team) or sim.written_off(by.team)): return
	if c and t.alive and value>0. and preload("res://rts/paid_mod_quotes.gd").on(sim.econ): preload("res://rts/paid_mods.gd").contact(sim,sim.unit_of(t))
	var foe:bool=by!=null and c!=null and sim.hostile(by.team,c.team)
	var tech=sim.works.tech
	if foe and not covering:
		value*=sim.height_damage(by.m.p,c.m.p)*sim.objects.mult(by.team,"damage")*sim.objects.mult(c.team,"exposed")
		value=tech.perks.soften(by,c,value)
		var shield_=tech.perks.guard(c)
		if shield_:
			var part:float=value*float(tech.perks.gives("titan_cover").share)
			value-=part
			covering=true
			damage(shield_.tank,part*float(tech.perks.cfg.cover.felt),by)
			covering=false
	if c: value=sim.works.late.ward.soak(c,value,by)
	if c and not tech.perks.shields.is_empty(): value=tech.perks.absorb(c,value,by)
	var was:=t.hp
	var victim_=sim.unit_of(t)
	super.damage(t,value,by)
	var taken:=was-t.hp
	if taken>0.: sim.wounded.emit(victim_,by,taken,t.hp)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("tank_hp_change",c.team if c!=null else -1,"DuelFight.damage",{"target":sim.diagnostic_ref(sim.unit_of(t)),"source":sim.diagnostic_ref(sim.unit_of(by.tank)) if by!=null else {},"damage":taken,"hp_before":was,"hp_after":t.hp,"ramming":ramming})
	if c and taken>0.: sim.works.late.ward.worn.erase(c)      # the hull tells it by itself now
	if c and taken>0. and Journal.live!=null: Journal.live.hit(t,by,ramming)
	if not by or not c: return
	# harm to the own side, the own fire of a gun included, is nobody's achievement
	if not foe:
		by.dealt-=taken
		return
	var struck=sim.unit_of(t)
	if struck: sim.defend.struck(struck,by)
	if c.hull_half=="titan_return" and by.tank.alive:
		var back:float=sim.works.late.ward.soak(by,taken*float(tech.perks.gives("titan_return").share),c)
		if not tech.perks.shields.is_empty(): back=tech.perks.absorb(by,back,c)      # the own shield of the striker, as for any blow
		super.damage(by.tank,back,null)      # nobody's achievement
	harm[t]=harm.get(t,0.)+taken
	# one machine gives no more experience in one life than its full strength, however often it is mended
	var due:=clampf(t.max_hp-paid.get(t,0.),0.,taken)
	paid[t]=paid.get(t,0.)+due
	by.earned+=due

# Mending is worth as much experience as harm: but no more for one machine than enemies have done to it.
func stream(c,u:Tank,heal:bool,dt:float):
	var was:=u.hp
	var cold:=u.heat
	super.stream(c,u,heal,dt)
	var perks=sim.works.tech.perks
	if u.heat<cold and u.heat<0. and c.tank.turret_type=="freeze": perks.chill(c,of[u])
	if not heal and c.tank.turret_type=="flamethrower":
		if u.heat>0.: perks.flame(c,of[u])
		if c.gun_half=="flamethrower_scorch": perks.scorch_way(c,of[u].m.p)
	if not heal and c.tank.turret_type=="freeze" and c.tank.stats.has("spill"): spill(c,u,dt)
	# soot on a burning tank: the mending gets through worse
	if heal and u.hp>was and of[u].soot: u.hp=was+(u.hp-was)*perks.mending(of[u],cold)
	# hardly anything of the mending gets through that armour
	if heal and u.hp>was and of[u].hull_half=="mammoth_coffin": u.hp=was+(u.hp-was)*(1.+float(sim.works.tech.perks.gives("mammoth_coffin").heal))
	if not heal or c.tank.turret_type!="isida": return
	# After both RTS mending modifiers, before XP accounting (which can be smaller than real healing).
	if sim.diagnostic_isida.is_valid(): sim.diagnostic_isida.call("beam",c,u,was,dt,cold)
	if u.hp>was and k4_actual_mend.has_connections():
		var from=sim.unit_of(c.tank)
		var to=sim.unit_of(u)
		if from!=null and to!=null and from.team==to.team: k4_actual_mend.emit(from.team,from.id,to.id,u.hp-was,sim.clock)
	var due:=clampf(u.hp-was,0.,harm.get(u,0.)-mended.get(u,0.))
	mended[u]=mended.get(u,0.)+due
	c.earned+=due

# The halves of the two guns that throw balls, on a shell in the air (auto/fight.gd).
func born(s,c):
	sim.works.tech.perks.born(s,c)
func struck(s,u:Tank)->bool:
	return sim.works.tech.perks.struck(s,u)

# A wide cone of cold (a percent of the Freeze): the enemies beside the one aimed at are chilled too, not harmed.
func spill(c,u:Tank,dt:float):
	var t=c.tank
	var way:=Vector2(u.position.x-t.position.x,u.position.z-t.position.z)
	var half:=deg_to_rad(float(t.stats.cone_angle)*.5)
	var from:Vector3=t.position
	var far:float=t.weapon_range
	# only the other side; the distance first, the ray last
	if sorted_at!=clock or sorted_n!=crews.size() or not foes_.has(c.team): sort_out()
	for other in foes_[c.team]:
		var v:Tank=other.tank
		var q:=Vector2(v.position.x-from.x,v.position.z-from.z)
		if q.length()>far: continue
		if v==u or not v.alive or v.heat>0. or not sim.hostile(c.team,other.team): continue
		if absf(way.angle_to(q))>half or field.blocked(eye(t),body(v)).is_finite(): continue
		var was:=v.heat
		v.heat=maxf(-1.,v.heat-Tank.rules.cold_rate*soak(v,"cold")*dt*float(t.stats.get("chill",1.)))
		if v.heat<was: sim.works.tech.perks.chill(c,other)

# Splash reaches workers and buildings as well.
func splash(c,p:Vector3,direct,amount:float):
	super.splash(c,p,direct,amount)
	splash_ground(c,p,null,amount)
func splash_ground(c,p:Vector3,direct,amount:float):
	var at=Vector2(p.x,p.z)
	var blast:float=c.tank.stats.get("blast",Tank.rules.blast)
	sim.woods.blast(at,amount)
	for u in sim.units.values():
		if u==direct or u.combat() or not sim.hostile(c.team,u.team) or not u.alive: continue
		var d=at.distance_to(edge(u,at))
		if d<=blast: sim.hurt(u,amount*lerpf(1.,c.tank.stats.splash_weak_damage_pct/100.,d/blast),c)
