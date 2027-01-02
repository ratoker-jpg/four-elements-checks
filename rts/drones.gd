extends RefCounted
# The two drones of every headquarters: they mend buildings and nothing else. A "part" of the match: step(dt).
# Only the short guns can bring one down; a new one leaves the headquarters later. Numbers: rules.json, "drones".
const Drone=preload("res://rts/drone.gd")
const Economy=preload("res://rts/economy.gd")
const CELL=4.
var sim
var cfg:Dictionary
var on=false
var list=[]              # the living
var fallen=[]            # shot down, still falling or lying
var wait={}              # [team, seat] -> seconds until the next one of that seat

func _init(match_):
	sim=match_
	cfg=sim.traits.rule("drones")
	on=cfg.on and sim.mode!="bare"          # checks on bare ground switch it on by hand

func of(team:int)->Array: return list.filter(func(d): return d.team==team)
func short_gun(gun:String)->bool: return gun in cfg.guns

func step(dt:float):
	if not on: return
	for team in sim.sides.size():
		var hq=sim.bases[team]
		if hq==null or not hq.alive or sim.out(team):
			for d in of(team): drop(d)
			continue
		for seat in int(cfg.count):
			if list.any(func(d): return d.team==team and d.seat==seat): continue
			var left:float=wait.get([team,seat],0.)-dt
			wait[[team,seat]]=left
			if left<=0.: launch(team,seat,hq)
	# what may need mending, looked for once for all of them
	hurt_ones.clear()
	for b in sim.units.values(): if b.m==null and b.hp_left<b.full-.01: hurt_ones.append(b)
	for d in list.duplicate(): fly(d,dt)
var hurt_ones=[]

func launch(team:int,seat:int,hq):
	var d=Drone.new()
	d.team=team
	d.seat=seat
	d.full=float(cfg.hp)
	d.hp_left=d.full
	d.lift=float(cfg.lift)
	d.at=idle_spot(d,hq)
	list.append(d)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("drone_launched",team,"Drones.launch",{"seat":seat,"hq":hq.id})
	if not sim.blind:
		sim.add_child(d.build(sim.color(team)))
		d.show(0.,sim.stage.place(d.at))

func drop(d):
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("drone_removed",d.team,"Drones.drop",{"seat":d.seat,"target":sim.diagnostic_ref(d.target),"hp":d.hp_left})
	d.alive=false
	d.target=null
	list.erase(d)
	if d.body: fallen.append(d)

# Shot down: the seat stays empty for a while.
func hurt(d,value:float)->float:
	if not d.alive: return 0.
	value=minf(value,d.hp_left)
	d.hp_left-=value
	if d.hp_left<=.001:
		wait[[d.team,d.seat]]=float(cfg.respawn)
		drop(d)
	return value

# Just outside the walls, corners included: a drone flies no higher than a tank can raise its gun at.
func beside(u)->float: return u.half*1.42+.5
func idle_spot(d,hq)->Vector2: return hq.at+Vector2.from_angle(sim.clock*.4+d.seat*PI)*beside(hq)

# The headquarters has numbers of its own: mended as fast as the rest it was whole again between any two attacks, and
# matches of four ended in a draw.
func calm(b)->float: return float(cfg.hq_calm if b.kind=="hq" else cfg.calm)
func rate(b)->float:
	if b.kind!="hq": return float(cfg.repair)
	# while the wave stops at T1 the headquarters is mended slower (hq_repair_only_t1): the guns of T1 did not outrun it
	if Economy.top(sim.econ)==1: return float(cfg.get("hq_repair_only_t1",cfg.hq_repair))
	return float(cfg.hq_repair)

# A building of the own near the headquarters that is hurt and has been left in peace for a while.
func fits(d,b,hq)->bool:
	return b.alive and b.building() and b.team==d.team and b.progress>=1. and b.hp_left<b.full-.01 \
		and b.at.distance_to(hq.at)<=float(cfg.radius)*CELL and rate(b)>0. and sim.clock-b.hit_at>=calm(b)

func fly(d,dt:float):
	var hq=sim.bases[d.team]
	var previous=d.target
	if d.target!=null and not fits(d,d.target,hq): d.target=null
	if d.target==null:
		var worst=1.
		for b in hurt_ones:
			if b.team!=d.team or not fits(d,b,hq) or list.any(func(q): return q!=d and q.target==b): continue
			var share:float=b.hp_left/b.full
			if share<worst:
				worst=share
				d.target=b
	if sim.diagnostic_full.is_valid() and previous!=d.target: sim.diagnostic_event("drone_target_changed",d.team,"Drones.fly",{"seat":d.seat,"previous":sim.diagnostic_ref(previous),"target":sim.diagnostic_ref(d.target)})
	var goal:Vector2
	if d.target: goal=d.target.at+d.target.at.direction_to(d.at)*beside(d.target)
	else: goal=idle_spot(d,hq)
	d.at=d.at.move_toward(goal,float(cfg.speed)*dt)
	d.mending=d.target!=null and d.at.distance_to(goal)<1.
	if d.mending:
		var b=d.target
		var before:float=b.hp_left
		b.hp_left=minf(b.full,b.hp_left+b.full*rate(b)*dt)
		b.seen_hp=b.hp_left
		if b.kind=="hq" and sim.diagnostic_hq.is_valid(): sim.diagnostic_hq.call("repair",b,b.hp_left-before,d)
		elif sim.diagnostic_full.is_valid(): sim.diagnostic_event("building_repaired",b.team,"Drones.fly",{"building":b.id,"drone_seat":d.seat,"amount":b.hp_left-before,"hp_before":before,"hp_after":b.hp_left})

# The picture: flight, welding, the fall, and the fog of the player.
func animate(dt:float):
	for d in list:
		if not d.body: continue
		d.body.visible=sim.seen(sim.player,d)
		d.show(dt,sim.stage.place(d.at))
	for d in fallen.duplicate():
		var here=Vector2(d.body.position.x,d.body.position.z)
		if d.tumble(dt,sim.stage.place(here).y): continue
		d.body.queue_free()
		fallen.erase(d)
