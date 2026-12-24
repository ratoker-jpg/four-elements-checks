extends "res://auto/fight.gd"
# Guns, targets and damage between tanks are untouched. What a tank does with its hull is decided by its order
# (drill.gd). Added here: fire at workers and buildings when no enemy tank is there to shoot at.
var sim
var aims={}              # crew -> worker or building it shoots at
# experience (rules v2): per tank, what enemies have done to it, what was paid for that and for mending it
var harm={}
var paid={}
var mended={}

func think(c):
	sim.drill.think(c)

func friends(a:int,b:int)->bool: return not sim.hostile(a,b)

# For the sound (rts/sound): a shell or a bullet struck the ground or a wall.
signal landed(point)
var due=[]               # [seconds left, point]: shells on their way to the ground
var flight:=0.           # of the one that was just thrown
var coming={}            # building or worker -> the clock at which a shell reaches it, for the sound
func debris(v:Vector3):
	if flight>.02: due.append([flight,v])
	else: landed.emit(v)
	flight=0.
	# what bounces or bursts on a wall has no show() of its own
	if fx and fx.touch and flyer: fx.touch.hit(flyer.c.tank.turret_type,v,flyer.d,"land")

# ---------- the picture of a shot that found no tank ----------
var flyer=null           # the shell that moves now
func show(t:Tank,point:Vector3,u):
	if not fx: return
	if u!=null:
		super.show(t,point,u)
		return
	# at the end of its reach it goes into the ground; over a cliff it is lost
	var low:float=maxf(map.height_at(Vector2(point.x,point.z)),LandMap.WATER)
	var lost:=point.y-low>3.
	if not lost and point.y-low<1.4: point.y=low+.05
	throw(t,point,true,"" if lost else "land")
func fly_time(t:Tank,d:float)->float:
	var shell=Vfx29.profile(t.turret_type,t.turret_mod).get("projectile")
	return d/float(shell.speed) if shell and not t.stats.has("projectile_speed") else 0.
func advance(dt:float):
	super.advance(dt)
	for i in range(due.size()-1,-1,-1):
		due[i][0]-=dt
		if due[i][0]<=0.:
			landed.emit(due[i][1])
			due.remove_at(i)
func throw(t:Tank,point:Vector3,missed:bool,struck:String):
	flight=fly_time(t,t.muzzle_position().distance_to(point))
	t.muzzle_side*=-1
	fx.shot(t,point,null,Callable(),missed,struck)
	t.muzzle_side*=-1
	if t.turret_type=="vulcan": t.tracer_wait=.095
# At a building, a worker or a tree.
func siege(t:Tank,point:Vector3,u):
	throw(t,point,false,"wood" if u.kind=="tree" else ("wall" if u.building() else "armour"))
	if flight>.02 and coming.get(u.id,0.)<=clock: coming[u.id]=clock+flight
	flight=0.

func launch(c,d:Vector3,j:Vector3):
	super.launch(c,d,j)
	if fx and fx.touch:
		fx.touch.fired(c.tank,shots[-1].p,d)
		if fx.touch.under: fx.touch.under.follow(shots[-1],c.tank.turret_type,c.tank,c.tank.stats.projectile_speed)

func travel(s,step:float)->bool:
	flyer=s
	var had:int=hits
	var on:bool=super.travel(s,step)
	flyer=null
	# it burst on a wall: neither a tank nor the end of its way
	if fx and not on and hits==had and s.gone<s.c.tank.weapon_range-.01:
		var v=Vfx29.profile(s.c.tank.turret_type,s.c.tank.turret_mod)
		fx.impact(v,s.p-s.d*.12,s.d,map.height_at(Vector2(s.p.x,s.p.z)),"land")
	return on

func character(c):
	if c.hull_half=="viking_ram" and sim.works.tech.perks.charge(c): return
	super.think(c)

# Fog comes later: what a side does not see it does not shoot at.
func spotted(c,u)->bool:
	# a side written off has lost its headquarters: that is asked first, it is one look at a list
	if sim.lost[c.team] and sim.written_off(c.team): return false
	# from below the high ground is another question; on the level there is none
	if u.tank.position.y>=3.8 and c.tank.position.y<3.65 and not super.spotted(c,u): return false
	var target=sim.of_body.get(u.tank)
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
		return t if t.alive and not t.combat() and sim.visible_to(c.team,t) else null
	if (c.foe and c.clear) or c.friend or not o.type in ["idle","hold","move","attack_move","patrol"]: return null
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
	return pick

func choose(c):
	super.choose(c)
	var u=pick_siege(c)
	if u: aims[c]=u
	else: aims.erase(c)

func remove(c):
	aims.erase(c)
	for book in [harm,paid,mended]: book.erase(c.tank)
	sim.works.tech.perks.removed(c)
	sim.works.late.ward.removed(c)
	super.remove(c)

func update(c,dt:float):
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
	var local=t.visual.global_basis.orthonormalized().inverse()*(end-t.turret.global_position)
	var yaw=atan2(-local.x,-local.z)
	var limit=deg_to_rad(cfg.elevation)
	var angle=atan2(local.y-t.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length())
	t.turret.rotation.x=move_toward(t.turret.rotation.x,clampf(angle,-limit,limit),dt*2.)
	var tolerance=deg_to_rad(t.stats.cone_angle*.5) if t.stats.has("cone_angle") else Tank.cfg.turn_tol
	var ready=t.steer(wrapf(yaw-t.turret.rotation.y,-PI,PI),dt,true)<tolerance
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
		var amount=t.damage*active*t.falloff(d)
		var taken=sim.hurt(u,amount,c)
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
	if fx and (t.turret_type!="vulcan" or t.tracer_wait<=0.): siege(t,end,u)
	var dealt=amount*t.falloff(d)
	if c.gun_half!="": dealt*=sim.works.tech.perks.edge(c,u.hp_left>=u.full-.01)
	sim.hurt(u,dealt,c)
	if t.turret_type=="thunder": splash_ground(c,end,u,amount)

var ramming:=false       # this blow is of the hull, not of the gun
var covering:=false      # this one was meant for a neighbour
func damage(t:Tank,value:float,by:Crew):
	var c=of.get(t)
	# a side that is out neither harms nor is harmed: what is left of it blows up by itself
	if by and c and (sim.written_off(c.team) or sim.written_off(by.team)): return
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
	var was:=t.hp
	super.damage(t,value,by)
	var taken:=was-t.hp
	if c and taken>0.: sim.works.late.ward.worn.erase(c)      # the hull tells it by itself now
	if not by or not c: return
	# harm to the own side, the own fire of a gun included, is nobody's achievement
	if not foe:
		by.dealt-=taken
		return
	var struck=sim.unit_of(t)
	if struck: sim.defend.struck(struck,by)
	if not ramming: tech.gather(by.team,by.tank.turret_type,taken)
	tech.gather(c.team,t.hull_type,taken)
	if c.hull_half=="titan_return" and by.tank.alive: super.damage(by.tank,sim.works.late.ward.soak(by,taken*float(tech.perks.gives("titan_return").share),c),null)      # nobody's achievement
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
	if u.heat<cold and u.heat<0. and c.tank.turret_type=="freeze": sim.works.tech.perks.chill(c,of[u])
	# hardly anything of the mending gets through that armour
	if heal and u.hp>was and of[u].hull_half=="mammoth_coffin": u.hp=was+(u.hp-was)*(1.+float(sim.works.tech.perks.gives("mammoth_coffin").heal))
	if not heal or c.tank.turret_type!="isida": return
	var due:=clampf(u.hp-was,0.,harm.get(u,0.)-mended.get(u,0.))
	mended[u]=mended.get(u,0.)+due
	c.earned+=due
	if sim.works.tech.cfg.perk.heal_counts: sim.works.tech.gather(c.team,"isida",due)

# Splash reaches workers and buildings as well.
func splash(c,p:Vector3,direct,amount:float):
	super.splash(c,p,direct,amount)
	splash_ground(c,p,null,amount)
func splash_ground(c,p:Vector3,direct,amount:float):
	var at=Vector2(p.x,p.z)
	sim.woods.blast(at,amount)
	for u in sim.units.values():
		if u==direct or u.combat() or not sim.hostile(c.team,u.team) or not u.alive: continue
		var d=at.distance_to(edge(u,at))
		if d<=Tank.rules.blast: sim.hurt(u,amount*lerpf(1.,c.tank.stats.splash_weak_damage_pct/100.,d/Tank.rules.blast),c)
