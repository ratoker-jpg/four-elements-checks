extends RefCounted
# What the halves studied in the laboratory do to the tanks: all of that hull or that gun, on the field and yet to come.
# Who has what is known to tech.gd; numbers: rules.json, "tech.perk". Nothing here is drawn by lot, so a match repeats.
signal dressed(unit,gun_half:String,hull_half:String)      # the parts on the model listen here
var sim
var tech
var cfg:Dictionary
var covers={}              # team -> crews of Titans that cover their neighbours
var lying=[]               # tanks an Isida is putting back on their tracks
static var tables={}       # "gun/level/half" -> its numbers, one for all such tanks

func _init(tech_):
	tech=tech_
	sim=tech.sim
	cfg=tech.cfg.perk
	sim.fleet.ram=rammed      # only those are asked about who have the half

func on()->bool: return cfg.on and not tech.free
func half(team:int,of:String)->String: return tech.sides[team].half.get(of,"") if on() else ""
func gives(id:String)->Dictionary: return tech.book[id].gives

# ---------- numbers of a tank ----------
# Called when a tank joins, when its level changes and when a half has been studied.
func dress(u):
	if u.c==null or not on(): return
	var t=u.body
	var c=u.c
	c.gun_half=half(u.team,t.turret_type)
	c.hull_half=half(u.team,t.hull_type)
	t.stats=table(t,c.gun_half)
	match t.turret_type:
		"smoky":
			t.gun.reload=1000.*t.stats.reload
			t.crit=maxf(t.crit,t.stats.crit_chance_pct) if c.gun_half=="smoky_crit" else 0.
		"railgun": t.gun.chargingTimeMsec=1000.*t.stats.shot_delay
	hull(u,c.hull_half)
	if c.hull_half=="titan_cover":
		if not covers.has(u.team): covers[u.team]=[]
		if not c in covers[u.team]: covers[u.team].append(c)
	tech.percents.dress(u)
	dressed.emit(u,c.gun_half,c.hull_half)
# The hull starts from the numbers of the rules every time: dressing twice changes nothing.
func hull(u,id:String):
	var t=u.body
	t.steady=1.+float(gives(id).shake) if id=="wasp_steady" else 1.
	t.firm=1.+float(gives(id).shake) if id=="hunter_aim" else 1.
	u.m.ram=id=="viking_ram"
	u.m.rover=1.+float(gives(id).speed) if id=="hornet_rover" else 0.
	if not id in ["hunter_agile","mammoth_march","mammoth_coffin"]: return
	var h:Dictionary=Tank.cfg.hulls[t.hull_type][str(t.hull_mod)].duplicate()
	if id=="hunter_agile": for k in ["acceleration","power","maxTurnSpeed","turnAcceleration","reverseTurnAcceleration"]: h[k]*=1.+float(gives(id).turn)
	else: h.maxSpeed*=1.+float(gives(id).speed)
	t.h=h
	u.m.top=h.maxSpeed
	u.m.turn=h.maxTurnSpeed
func dress_all(team:int,of:String):
	for u in sim.units_of(team): if u.c and (u.body.hull_type==of or u.body.turret_type==of): dress(u)

func table(t,id:String)->Dictionary:
	var key="%s/%d/%s"%[t.turret_type,t.turret_mod,id]
	if tables.has(key): return tables[key]
	var a:Dictionary=Tank.rules.types[t.turret_type].levels[t.turret_mod]
	if t.turret_type=="smoky" or id!="":
		a=a.duplicate()
		if t.turret_type=="smoky" and id!="smoky_crit": a.merge({"crit_chance_pct":0.,"crit_chance_growth":0.},true)
		match id:
			"smoky_crit":
				for k in ["crit_chance_pct","crit_chance_growth"]: a[k]*=float(cfg.crit.share)
				if cfg.crit.fades: a.crit_fades=true      # a heavy blow loses with the distance as any other does
			"smoky_reload": a.reload*=1.+float(gives(id).reload)
			"railgun_quick": a.shot_delay*=1.+float(gives(id).charge)
			"shotgun_clip": a.charge*=1.+float(gives(id).charge)
			"vulcan_cool": a.time_to_overheat*=1.+float(gives(id).time)
			"isida_vampire": a.self_heal_pct=100.*float(gives(id).heal)
	tables[key]=a
	return a

# How often a Smoky really hits hard: the chance grows with every shot until it does. [share of shots, times the usual]
static func crit_facts(share:float,level:=1)->Dictionary:
	var a=Tank.rules.types.smoky.levels[level]
	var left=1.
	var shots=0.
	var k=float(a.crit_chance_pct)*share
	while left>.0001:
		shots+=left
		left*=1.-minf(1.,k*.01)
		k+=float(a.crit_chance_growth)*share
	return {"chance":snappedf(1./shots,.01),"damage":snappedf(a.crit_damage*2./(a.damage_min+a.damage_max),.1)}

func sight(u)->float: return 1.+float(gives("wasp_eye").sight) if u.c and u.c.hull_half=="wasp_eye" else 1.

# ---------- a blow ----------
# What is left of a blow of an enemy by the time it reaches the tank `c`.
func soften(by,c,value:float)->float:
	var t=c.tank
	if by.gun_half!="" and not sim.fight.ramming: value*=edge(by,t.hp>=t.max_hp-.01 and sim.works.late.ward.whole(c))      # a whole shield is a whole tank
	if t.heat<0. and c.brittle!=0.: value*=1.-c.brittle*t.heat
	match c.hull_half:
		# the faster it goes the harder it is to hit; standing it is a tank like any other
		"hornet_dodge": value*=1.-float(gives("hornet_dodge").armour)*clampf(c.m.v.length()/(c.m.top*float(cfg.dodge.full)),0.,1.)
		"mammoth_coffin": value*=1.-float(gives("mammoth_coffin").armour)
	if c.hull_half=="viking_close":
		var q=cfg.close
		value*=1.-float(gives("viking_close").armour)*clampf(inverse_lerp(float(q.far),float(q.near),by.m.p.distance_to(c.m.p)),0.,1.)
	return value

# What the half of its gun adds to a shot of this moment, at tanks, workers and walls alike.
func edge(by,whole:bool)->float:
	match by.gun_half:
		"railgun_whole": if whole: return 1.+float(gives("railgun_whole").damage)
		"shotgun_last": if by.tank.shells==0: return 1.+float(gives("shotgun_last").damage)      # the clip is empty after this one
		"vulcan_fury": if by.tank.heat>float(cfg.fury.heat): return 1.+float(gives("vulcan_fury").damage)
	return 1.
# The cold of a Freeze with a half: brittle for whoever hits, or slow to thaw. The last one that blew on it decides.
func chill(by,c):
	c.brittle=float(gives("freeze_brittle").damage) if by.gun_half=="freeze_brittle" else 0.
	c.tank.thaw=1.-float(gives("freeze_deep").thaw) if by.gun_half=="freeze_deep" else 1.

# The Titan that takes a part of this blow on itself: the nearest one; they do not cover each other.
func guard(c):
	var list=covers.get(c.team)
	if list==null or c.hull_half=="titan_cover": return null
	var best:float=pow(float(cfg.cover.radius),2.)
	var pick=null
	for a in list:
		if not a.tank.alive or a.hull_half!="titan_cover": continue
		var d:float=a.m.p.distance_squared_to(c.m.p)
		if d<best:
			best=d
			pick=a
	return pick
func removed(c): if covers.has(c.team): covers[c.team].erase(c)

# ---------- the ram ----------
# What it weighs. A worker counts for more among the machines that push each other (auto/fleet.gd): the ram asks for the real weight.
func weight(u)->float: return u.mass if u.tank else float(u.body.mass)
# Two hulls met at speed. The lighter the other one, the worse for it; a heavier one feels nothing.
func rammed(m,u,closing:float):
	var c=sim.fight.of.get(m.tank)
	if c==null or not m.tank.alive or not sim.hostile(m.team,u.team): return
	var q=cfg.ram
	if closing<float(q.from) or sim.fight.clock<c.rammed_at+float(q.pause): return
	var v=sim.unit_of(u.body)
	var heavy:=weight(u)
	if v==null or not v.alive or heavy>m.mass*1.02: return
	c.rammed_at=sim.fight.clock
	m.prey=null
	var value=float(gives("viking_ram").damage)*clampf(closing/float(q.speed),.25,1.3)*minf(m.mass/heavy,2.)
	var way:Vector2=m.p.direction_to(u.p)
	if u.tank:
		var at:Vector3=u.tank.position+Vector3(-way.x*u.half_w,u.tank.height*float(q.high),-way.y*u.half_w)
		u.tank.impulse(at,Vector3(way.x,0,way.y)*m.mass*closing*float(q.push))
		# caught in the side at full speed, a light one is lifted over its tracks
		if closing>=float(q.tip_from) and m.mass/u.mass>=float(q.tip_mass) and absf(way.dot(u.dir))<.6: tips.append([u.tank,signf(u.tank.omega),float(q.tip_time)*u.tank.steady])
		sim.fight.ramming=true
		sim.fight.damage(u.tank,value,c)
		sim.fight.ramming=false
	# a worker that dies of it would leave the list of machines in the middle of their round: the blow lands right after it
	else: blows.append([v,value,c])

# In a fight by its own mind a ramming Viking goes for whoever is near and not heavier. True while it is on its way.
func charge(c)->bool:
	var m=c.m
	var q=cfg.ram
	var now:float=sim.fight.clock
	if m.prey!=null:
		if m.prey.tank and m.prey.tank.alive and now<c.ram_till and sim.fleet.of.has(m.prey.body):
			m.go(m.prey.p,.4)
			return true
		m.prey=null
		m.halt()
		c.rammed_at=maxf(c.rammed_at,now-float(q.pause)*.5)      # missed: not at once again
	if c.foe==null or not c.clear or now<c.rammed_at+float(q.pause) or c.tank.hp<c.tank.max_hp*float(q.least_hp): return false
	var g=sim.fleet.of.get(c.foe)
	if g==null or g.mass>m.mass*1.02: return false
	var d:float=m.p.distance_to(g.p)
	if d<float(q.near) or d>float(q.far) or not sim.field.straight(m.p,g.p,m.keep*.8): return false
	m.prey=g
	c.ram_till=now+float(q.long)
	m.go(g.p,.4)
	m.why="ram"
	return true

# ---------- back on its tracks ----------
# A tank fell near an Isida that knows how: it lies as a wreck and then drives again. `u` is out of the match already.
func fallen(u):
	if half(u.team,"isida")!="isida_revive" or sim.written_off(u.team): return
	var q=cfg.revive
	var now:float=sim.fight.clock
	var best=pow(float(q.radius),2.)
	var medic=null
	for c in sim.fight.crews:
		if c.team!=u.team or c==u.c or not c.tank.alive or c.gun_half!="isida_revive" or now<c.revive_at: continue
		var d:float=c.m.p.distance_squared_to(u.m.p)
		if d<best:
			best=d
			medic=c
	if medic==null: return
	var t=u.body
	var purse=sim.purses[u.team]
	var need:int=purse.energy_of(t.hull_type)
	if purse.spare()<need: return
	medic.revive_at=now+float(q.pause)
	purse.reserve("r%d"%u.id,need)
	lying.append({"id":u.id,"team":u.team,"kit":[t.hull_type,t.turret_type,t.hull_mod,t.turret_mod],"xp":u.xp,"ups":u.ups,"at":u.m.p,"dir":u.m.dir,"left":float(q.time),"medic":medic,"order":u.order})

var blows=[]               # [unit, damage, who rammed it]: what the ram did to workers this step
var tips=[]                # [tank, which way it goes over, seconds the push lasts]
func step(dt:float):
	var due=blows
	blows=[]
	for q in due: sim.hurt(q[0],q[1],q[2])
	for i in range(tips.size()-1,-1,-1):
		var t=tips[i][0]
		tips[i][2]-=dt
		if is_instance_valid(t) and t.alive and not t.down and tips[i][2]>0.: t.omega=tips[i][1]*maxf(absf(t.omega),8.)
		else: tips.remove_at(i)
	for i in range(lying.size()-1,-1,-1):
		var q=lying[i]
		q.left-=dt
		var gone:bool=not q.medic.tank.alive or sim.out(q.team)
		if q.left>0. and not gone: continue
		lying.remove_at(i)
		sim.purses[q.team].release("r%d"%q.id)
		if gone: continue
		var u=sim.spawn_tank(q.team,q.kit,q.at,q.dir)
		if u==null: continue
		u.body.hp=u.body.max_hp*float(gives("isida_revive").hp)
		u.seen_hp=u.body.hp
		u.xp=q.xp
		u.ups=q.ups
		u.told=sim.works.pending(u)
		if sim.fight.fx:
			sim.fight.fx.status_update(u.body,"heal",true,q.medic.tank)
			glow.append([u.body,sim.clock+1.6])
		if q.order.type in ["move","attack_move"]: sim.drill.start(u,{"type":q.order.type,"point":q.order.point,"click":q.order.get("click",q.order.point),"arrive":sim.book.move.arrive,"pace":u.m.top,"group":[u]})
		elif q.order.type=="hold": sim.drill.start(u,{"type":"hold"})
	for i in range(glow.size()-1,-1,-1):
		if sim.clock<glow[i][1]: continue
		if is_instance_valid(glow[i][0]) and glow[i][0].alive: sim.fight.fx.status_update(glow[i][0],"heal",false)
		glow.remove_at(i)
var glow=[]
