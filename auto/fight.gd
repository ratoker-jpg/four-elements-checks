extends RefCounted
# Targets, firing positions, aiming, shells and damage. Auto battle uses Tank.rules.
const Crew=preload("res://auto/crew.gd")
const Field=preload("res://auto/field.gd")
const Mover=preload("res://auto/mover.gd")
const Vfx29=preload("res://vfx/vfx.gd")
const LOOK=.36
var rules=JSON.parse_string(FileAccess.get_file_as_string("res://behaviour.json"))
var last=-1.
var gap=0.
var center=[false,false]
var peak=0
var measure=false
# Empty except for the RTS botwar spectator. No tactical decision consumes this callback.
var diagnostic_maneuver:Callable
var diagnostic_full_tactics:Callable

var healed=0.
var raids=[]
var deaths=[]
var delays=[]
var moving={}

func finish(c,reason):
	if not c.trip: return
	c.trip.reason=reason
	raids.append(c.trip)
	c.trip={}

func track(c,dt):
	var t=c.tank
	var k=t.turret_type
	if c.clear and c.foe and t.position.distance_to(c.foe.position)<rules.watch:
		var h=t.hull_type
		if not moving.has(h): moving[h]=[0.,0.]
		moving[h][0]+=dt
		if c.m.v.length()>.5: moving[h][1]+=dt
	if not k in ["flamethrower","freeze","isida","twins"]: return
	if c.trip:
		if not t.alive: finish(c,"dead")
		elif t.empty_lock: finish(c,"empty")
		elif c.state in ["withdraw","reload"]: finish(c,c.reason)
		elif not c.foe or c.foe.get_instance_id()!=c.trip.id: finish(c,"lost")
	if c.committed and c.foe and c.foe.alive and t.alive and not t.empty_lock and not c.state in ["withdraw","reload"]:
		if not c.trip: c.trip={"id":c.foe.get_instance_id(),"gun":k,"reach":false,"shot":false,"spent":0.}
		if t.position.distance_to(c.foe.position)<=t.weapon_range: c.trip.reach=true

func dump():
	for c in crews: finish(c,"end")
	print("audit ",JSON.stringify([healed,raids,deaths,delays,moving]))

func record(c,dt):
	var t=c.tank
	track(c,dt)
	if c.m.p.length()<15.: center[c.team]=true
	var d=c.m.p.distance_to(fleet.of[c.foe].p)/t.weapon_range if c.foe else -1.
	var b=rules.bands[t.turret_type]
	for k in [t.hull_type,t.turret_type]:
		var a=score[k]
		a.time+=dt
		if c.m.v.length()>.5: a.move+=dt
		if d>=0.:
			a.combat+=dt
			if d>=b[0] and d<=b[1]: a.band+=dt

func fired():
	if last>=0.: gap=maxf(gap,clock-last)
	last=clock

var cfg
var field:Field
var map:LandMap
var fleet
var fx
var dust
var crews=[]
var of={}
var shots=[]
var bank_budget=0
var looks:=0              # how many may still look round in this step
var clock=0.
var hits=0
var high=0
var low=0
var rng=RandomNumberGenerator.new()
var igniters={} # keep credit for residual fire after removal
var score={}           # kind -> {n, kills, deaths, dealt, life}

func _init(ground,movers,settings):
	field=ground
	map=field.map
	fleet=movers
	cfg=settings

func add(t:Tank,m)->Crew:
	var c=Crew.new()
	c.tank=t
	c.m=m
	c.team=m.team
	c.born=clock
	c.since=clock
	c.role=0 if t.hull_type in rules.light else (2 if t.hull_type in rules.heavy else 1)
	c.look=rng.randf()*LOOK
	c.post=rng.randf()
	c.strafe=rng.randf_range(4.,9.)
	t.hit_handler=hit
	crews.append(c)
	sorted_n=-1          # the lists of friends and foes are of other crews now
	of[t]=c
	for k in keys(c): tally(k).n+=1
	return c

func keys(c)->Array: return [c.tank.hull_type,c.tank.turret_type,"M%d hull"%c.tank.hull_mod,"M%d gun"%c.tank.turret_mod]
func tally(k:String)->Dictionary:
	if not score.has(k): score[k]={"n":0,"kills":0,"deaths":0,"dealt":0.,"life":0.,"empty":0.,"time":0.,"move":0.,"combat":0.,"band":0.,"out":0,"back":0}
	return score[k]

func remove(c:Crew):
	var t=c.tank
	if measure:
		finish(c,"dead")
		var by=c.last_hit
		deaths.append([t.turret_type,by.tank.turret_type if by else t.get_meta("posthumous",["","unknown"])[1],t.position.distance_to(by.tank.position) if by else -1,c.state in ["withdraw","reload"],c.pending])
		for a in crews:
			if a.foe==t: finish(a,"kill")
	if fx:
		fx.stream_forget(t)
		fx.status_clear(t)
	if crews.any(func(a): return a.tank.heat>0. and a.tank.source_id==c.get_instance_id()):
		igniters[c.get_instance_id()]=[keys(c),clock+1./Tank.rules.decay]
	c.foe=null
	c.friend=null
	crews.erase(c)
	sorted_n=-1
	of.erase(t)
	for a in crews:
		if a.foe==t: a.foe=null
		if a.friend==t: a.friend=null
		if a.focus==t: a.focus=null
		if a.last_hit==c: a.last_hit=null
	for k in keys(c):
		var s=tally(k)
		s.deaths+=1
		s.life+=clock-c.born
	if t.has_meta("posthumous"):
		for k in t.get_meta("posthumous"): tally(k).kills+=1
	elif c.last_hit and c.last_hit!=c:
		c.last_hit.kills+=1
		for k in keys(c.last_hit): tally(k).kills+=1

	c.last_hit=null

func damage(t:Tank,value:float,by:Crew):
	if not t.alive or value<=0.: return
	value=minf(t.hp,value)
	t.hp-=value
	var c=of.get(t)
	if c:
		c.fighting=0.
		if t.empty_lock or (t.turret_type=="shotgun" and not t.shells) or (t.turret_type=="ricochet" and t.energy<t.stats.energy_per_shot):
			for k in [t.hull_type,t.turret_type]: score[k].empty+=value
		if by:
			# a shell may land after its tank has been taken out, or freed: it still hurts, but names nobody
			var there:=is_instance_valid(by.tank)
			if there and of.get(by.tank)==by: c.last_hit=by if c!=by else null
			by.dealt+=value
			if there: for k in keys(by): tally(k).dealt+=value
	if t.hp<=0.: t.alive=false

# Two sides fight as one. Every side alone here; a match with alliances says otherwise (rts/duel_fight.gd).
func friends(a:int,b:int)->bool: return a==b

# ---------- seeing ----------
# A tank on high ground is visible from below only while a friend stands up there near it.
# The height from which a tank standing at `y` is seen: that of its own floor. The third one has a line of its own, a friend on the
# second does not look over its edge.
static func floor_line(y:float)->float: return 7.65 if y>=7.8 else 3.65
func spotted(c:Crew,u:Crew)->bool:
	if u.tank.position.y<3.8: return true
	var line:=floor_line(u.tank.position.y)
	if c.tank.position.y>=line: return true
	var near:float=cfg.spot
	for a:Crew in crews:
		if a.tank.position.y>=line and a.m.p.distance_to(u.m.p)<near and friends(a.team,c.team): return true
	return false

# Who is a friend and who is not, sorted once a step for every side, in the order of the crews.
var sorted_at:=-1.
var sorted_n:=-1
var mates_={}
var foes_={}
func sort_out():
	sorted_at=clock
	sorted_n=crews.size()
	mates_.clear()
	foes_.clear()
	for c:Crew in crews: if not mates_.has(c.team):
		var mates:=[]
		var foes:=[]
		for u:Crew in crews: (mates if friends(u.team,c.team) else foes).append(u)
		mates_[c.team]=mates
		foes_[c.team]=foes

func aware(t:Tank)->float: return maxf(t.weapon_range*1.3,17.)

# How a gun is laid (rules.json, "aim"); all off is how it was. only: the guns it is for, the others lay as before. lead:
# the turret keeps up with a moving mark. window: a shell goes when the barrel is on the hull, this part of its half width
# off the middle at most. turn: metres a second of waiting for the turret costs in the choice of a target. far: metres
# added to a target out of range, on top of the longest turn there is: the turret is never turned to one out of range
# while another is within it. keep, hold: but the mark it already has is not dropped the moment it steps over the edge:
# up to keep metres beyond it and for hold seconds after it was last within, or the turret swings to and fro (check of
# brief 226). Only while there is no other to hit: with one in range and in sight the turret goes to that one, and does
# not come back to the mark it left before it has had a shot at the new one.
var aim:={"lead":false,"window":0.,"turn":0.,"far":0.,"only":[]}
func choose(c:Crew):
	var t:=c.tank
	var gun_type:=t.turret_type
	var here:=c.m.p
	var reach:=t.weapon_range
	var short_gun:=gun_type in ["flamethrower","freeze","twins","isida"]
	var saved=c.friend
	c.friend=null
	if sorted_at!=clock or sorted_n!=crews.size() or not foes_.has(c.team): sort_out()
	var foes:Array=foes_[c.team]
	if gun_type in ["isida","freeze","flamethrower"] and not c.manual:
		var previous=saved
		var worst:=1.
		var isida:=gun_type=="isida"
		var freeze:=gun_type=="freeze"
		var close:float=rules.near
		# nobody to fight: it mends whoever is scratched, not only the badly hurt ones (416: it stood among tanks at 75-85 %)
		var hurt_at:float=float(rules.get("injured_calm",rules.injured)) if isida and c.foe==null else float(rules.injured)
		for u:Crew in mates_[c.team]:
			var w:=u.tank
			var dist:=u.m.p.distance_to(here)
			if dist>=close or u==c or not w.alive: continue
			var k:=w.hp/w.max_hp
			if not isida:
				if dist>reach: continue
				if freeze and w!=previous and w.heat<rules.heat and w.turret_type!="vulcan": continue
				k=1.-w.heat if freeze else 1.+w.heat
			elif w.heat!=0. and dist<reach: k=minf(k,1.-absf(w.heat))
			if isida and w!=previous and k>hurt_at and w.heat==0.: continue
			if k<worst and not field.blocked(eye(t),body(w)).is_finite():
				worst=k
				c.friend=w
	var limit:=aware(t)
	var list:=[]
	var finish_:float=rules.finish
	var commit:float=rules.commit
	var shift:float=rules.shift
	var line_gun:=gun_type in ["railgun","thunder"]
	var rail:=gun_type=="railgun"
	var blast:float=t.stats.get("blast",Tank.rules.blast)
	# enemies in sight, for the guns that look for a second one behind the first; asked once for all of them
	var row:=[]
	var asked:=false
	var laid:bool=aim.turn>0. and gun_type in aim.only
	var way:float=t.rotation.y+t.turret.rotation.y
	var barrel:=Vector2(-sin(way),-cos(way))
	var turning:float=t.gun.turret_turn_speed
	var loading:=t.time_to_ready()
	var held:=[]      # the mark it only holds on to beyond the edge, and what that saves it
	var holds:float=aim.get("hold",0.) if laid else 0.
	var settled:bool=holds>0. and c.left!=null and c.shots==c.left_at and is_instance_valid(c.foe) and c.foe!=c.left and c.foe.alive and t.position.distance_to(c.foe.position)<=reach
	for u:Crew in foes:
		var w:=u.tank
		if c.manual and w!=c.focus: continue
		var d:=u.m.p.distance_to(here)
		if d>limit and not c.manual: continue      # the distance first: it is cheap and drops the most
		if not w.alive: continue
		if not spotted(c,u): continue
		var value:=d-(4. if w==c.foe else 0.)+6.*w.hp/w.max_hp
		# how long the loaded gun would wait for its turret
		var saved_by_hold:=0.
		if laid:
			var near:=d<=reach and not (settled and w==c.left)
			var clung:=false
			if w==c.foe:
				if near: c.reached_at=clock
				else:
					clung=d<=reach+float(aim.get("keep",0.)) and clock-c.reached_at<holds
					near=clung
			var out:float=float(aim.far)+aim.turn*PI/turning
			var cost:float=aim.turn*maxf(0.,absf(barrel.angle_to(u.m.p-here))/turning-loading) if near else out
			value+=cost
			if clung: saved_by_hold=out-cost
		if not c.manual and gun_type=="freeze" and w.heat>0.: continue
		if d<=reach and w.hp<=w.max_hp*finish_: value-=commit
		if short_gun and not c.manual:
			if w.turret_type=="railgun" and d>reach*rules.chase: continue
			if w==c.foe and d<=reach: value-=commit
			if u.foe and u.foe!=t: value-=1.5
			if w.weapon_range<=reach: value-=1.
			if c.observed.get(w.get_instance_id(),0.)>clock: value-=2.
			if d<=reach: value-=shift
			var alone:=true
			for a:Mover in u.m.near:
				if a.tank and friends(a.team,u.team):
					alone=false
					break
			if alone: value-=1.
		if line_gun:
			if not asked:
				asked=true
				# nobody farther than this can stand behind a target or beside it
				var far:=maxf(maxf(limit,d)+blast,reach)
				for a:Crew in foes: if a.m.p.distance_to(here)<=far and a.tank.alive and spotted(c,a): row.append(a)
			var line:=here.direction_to(u.m.p)
			for a:Crew in row:
				if a==u: continue
				var hit_too:bool
				if rail:
					var offset:=a.m.p-here
					hit_too=absf(line.cross(offset))<a.tank.width and offset.dot(line)>d and offset.length()<reach
				else: hit_too=a.m.p.distance_to(u.m.p)<blast
				if hit_too:
					value-=shift
					break
		list.append([value,u])
		if saved_by_hold>0.: held=[list[-1],saved_by_hold]
	# another one stands in range and in sight: nothing is held on to beyond the edge
	if held:
		for q in list:
			if q[1]!=held[0][1] and q[1].m.p.distance_to(here)<=reach and not field.blocked(eye(t),body(q[1].tank)).is_finite():
				held[0][0]+=held[1]
				break
	list.sort_custom(func(a,b): return a[0]<b[0])
	var was=c.foe
	c.foe=null
	c.clear=false
	# a charge under way stays with its mark while that one is alive, in sight and in range; a new order of the player
	# is obeyed right after the shot (brief 426)
	if t.charge>=0. and holds_mark(c,was):
		c.foe=was
		c.clear=true
	for i in (0 if c.foe else mini(3,list.size())):
		var u=list[i][1]
		if not field.blocked(eye(t),body(u.tank)).is_finite():
			c.foe=u.tank
			c.clear=true
			break
	if c.foe==null and list and gun_type=="ricochet":
		var candidate=list[0][1].tank
		if t.position.distance_to(candidate.position)<=reach and bank(c,candidate).is_finite():
			c.foe=candidate
	if c.foe==null and list and c.pending: c.foe=list[0][1].tank
	if c.foe==null and list and (c.manual or (was!=null and list.any(func(q): return q[1].tank==was))): c.foe=c.focus if c.manual else was
	if c.foe and gun_type=="isida" and t.hp<t.max_hp*rules.injured and c.foe.hp<c.foe.max_hp*rules.weak and t.position.distance_to(c.foe.position)<reach: c.friend=null
	if c.foe and c.clear: c.seen_at=clock
	if c.observed:
		for id in c.observed.keys():
			if c.observed[id]<=clock: c.observed.erase(id)
	if not c.foe or (was and was!=c.foe): c.committed=false
	if c.foe!=was:
		c.reached_at=clock if c.foe and t.position.distance_to(c.foe.position)<=reach else -1e9
		if holds>0. and is_instance_valid(was) and was.alive and c.foe and t.position.distance_to(was.position)>reach and t.position.distance_to(c.foe.position)<=reach:
			c.left=was
			c.left_at=c.shots
	t.target=c.foe
	if diagnostic_full_tactics.is_valid(): diagnostic_full_tactics.call("target_choice",c,c.foe,{"friend":c.friend,"previous":was,"clear":c.clear,"manual":c.manual,"candidate_values":list.map(func(q): return [q[0],q[1].tank])})

# The mark of a shot under way is still one to shoot at.
func holds_mark(c:Crew,w)->bool:
	if w==null or not is_instance_valid(w) or not w.alive or not of.has(w) or not spotted(c,of[w]): return false
	return c.tank.position.distance_to(w.position)<=c.tank.weapon_range and not field.blocked(eye(c.tank),body(w)).is_finite()

func eye(t:Tank)->Vector3: return t.position+Vector3.UP*(t.height+.25)
func body(t:Tank)->Vector3: return t.position+t.basis.y*(t.height*.8)

# ---------- positions ----------
func change(c,next):
	if next==c.state:
		if diagnostic_full_tactics.is_valid(): diagnostic_full_tactics.call("state_request",c,null,{"requested":next,"accepted":false,"reason":"already_in_state"})
		return
	var urgent=next=="approach" and c.state in ["withdraw","reload"]
	if next=="withdraw" and (c.tank.empty_lock or (c.tank.turret_type=="shotgun" and c.tank.shells==0)): urgent=true
	if not urgent and clock-c.since<rules.dwell:
		if diagnostic_full_tactics.is_valid(): diagnostic_full_tactics.call("state_request",c,null,{"requested":next,"accepted":false,"reason":"dwell"})
		return
	while c.changes and clock-c.changes[0]>=60.: c.changes.pop_front()
	if not urgent and c.changes.size()>=(20 if c.state in ["withdraw","reload"] else 18):
		if diagnostic_full_tactics.is_valid(): diagnostic_full_tactics.call("state_request",c,null,{"requested":next,"accepted":false,"reason":"change_rate_limit"})
		return
	c.changes.append(clock)
	peak=maxi(peak,c.changes.size())
	if diagnostic_full_tactics.is_valid(): diagnostic_full_tactics.call("state_request",c,null,{"requested":next,"accepted":true,"previous":c.state,"urgent":urgent})
	c.state=next
	c.since=clock
	c.post=0.

# Local reservations include the next leg, even before the fleet has routed it.
func conflict(m,q):
	for a in m.near:
		if not friends(a.team,m.team) or a.arrived or not a.goal.is_finite(): continue
		var b=a.goal if a.due or a.at>=a.path.size() else a.path[a.at]
		if q.distance_to(a.goal)<rules.spacing: return true
		if q.distance_to(Geometry2D.get_closest_point_to_segment(q,a.p,b))<rules.lane: return true
		if Geometry2D.segment_intersects_segment(m.p,q,a.p,b)!=null: return true
	return false

func drive_side(c,g):
	var m=c.m
	m.slow=rules.glide
	if not m.arrived and m.why=="shift" and m.wait<rules.dwell and m.p.distance_to(m.goal)>rules.exit_lane: return true
	var axis=m.dir
	if axis.dot(m.p.direction_to(g))>.4 and m.p.distance_to(g)<rules.nearby: axis=-axis
	for step in [rules.sidestep,rules.short_step]:
		for angle in [0.,PI,rules.angle_step,-rules.angle_step,PI+rules.angle_step,PI-rules.angle_step]:
			var q=m.p+axis.rotated(angle)*step
			if q.distance_to(g)>maxf(c.tank.weapon_range,m.p.distance_to(g)): continue
			if field.straight(m.p,q,m.keep) and fleet.vacant(q,rules.spacing,m) and not conflict(m,q):
				m.go(q,.35)
				m.why="shift"
				return true
	return false

func shield(c,g):
	for a in c.m.near:
		if not friends(a.team,c.team) or not a.tank or (a.tank.hp>a.tank.max_hp*rules.weak and a.tank.hull_type not in rules.light): continue
		if a.p.distance_to(g)<rules.screen+rules.spacing: continue
		var q=a.p+a.p.direction_to(g)*rules.screen
		if q.distance_to(c.m.p)<1.:
			if not c.m.arrived: c.m.halt()
			return true
		if fleet.vacant(q,rules.spacing,c.m) and field.straight(c.m.p,q,c.m.keep) and not conflict(c.m,q):
			c.m.go(q,.7)
			c.m.why="screen"
			return true
	return false

func cover(c,g):
	var m=c.m
	var away=g.direction_to(m.p)
	var allies=[]
	var threats=[]
	var fleeing=0
	c.guard=false
	for u in crews:
		if u==c: continue
		var dist=m.p.distance_to(u.m.p)
		if friends(u.team,c.team):
			if dist>rules.near: continue
			allies.append(u)
			if u.state in ["withdraw","reload"]: fleeing+=1
			if u.tank.turret_type in ["freeze","isida"]: c.guard=true
		elif dist<u.tank.weapon_range+16. and spotted(c,u) and not field.blocked(eye(u.tank),body(c.tank)).is_finite():
			threats.append(u)
	if allies and (fleeing+1)*2>allies.size()+1: return Vector2.INF
	var best=-INF
	var pick=Vector2.INF
	for i in 16:
		var rail=c.tank.turret_type=="railgun"
		var q=m.p+away.rotated((i%8)*PI/4.)*(rules.rail_step if rail else rules.distance[c.role])*(1. if i<8 else .5)
		if not fleet.vacant(q,rules.spacing,m) or forbidden(c.team,q) or field.space(q)<m.keep or not field.straight(m.p,q,m.keep): continue
		if conflict(m,q): continue
		var value=q.distance_to(g)-m.p.distance_to(g)
		if rail: value-=m.p.distance_to(q)*.8
		if c.tank.turret_type=="shotgun":
			# Prefer an exit that can be taken in reverse without turning.
			value+=rules.commit*absf(away.rotated((i%8)*PI/4.).dot(m.dir))
		var pos=Vector3(q.x,map.height_at(q)+c.tank.height,q.y)
		for a in allies:
			var d=q.distance_to(a.m.p)
			value-=maxf(0.,rules.spacing-d)*10.
			value+=maxf(0.,rules.near-d)*.15
			if a.role==2 or c.tank.turret_type=="isida":
				value-=q.distance_to(a.m.p+g.direction_to(a.m.p)*rules.behind)*(.85 if c.tank.turret_type=="isida" else .18)
		for u in threats:
			if field.blocked(eye(u.tank),pos).is_finite(): value+=22.
			elif q.distance_to(u.m.p)>u.tank.weapon_range: value+=9.
		if value>best:
			best=value
			pick=q
	return pick if best>0. else Vector2.INF

func tactics(c,goal):
	var t=c.tank
	var k=t.turret_type
	var m=c.m
	var g=fleet.of[goal].p if goal else m.p
	var d=m.p.distance_to(g)
	var stream_gun=k in ["freeze","flamethrower","isida"]
	var raider=stream_gun or k=="twins"
	if c.state in ["withdraw","reload"]:
		var done=t.time_to_ready()<=(rules.rail_peek if k=="railgun" else 0.)
		if stream_gun: done=t.ammo()>=rules.start
		elif k=="ricochet": done=t.ammo()>=rules.high
		if (clock>=c.until and not stream_gun) or (done and (stream_gun or m.arrived or c.state=="reload" or k=="railgun")):
			change(c,"approach")
		elif m.arrived or m.wait>rules.dwell:
			c.stuck=m.wait>rules.dwell
			change(c,"reload")
		if c.state in ["withdraw","reload"]:
			if c.role==0 and goal and c.clear and m.arrived and k!="railgun":
				drive_side(c,g)
			if goal: m.face=m.p.direction_to(g)
			return true
		c.returned=clock
		c.stuck=false
		if not goal or k=="railgun":
			m.go(c.home,.8)
			m.why="return"
		if diagnostic_maneuver.is_valid(): diagnostic_maneuver.call("return",c,goal,{})
		if k=="railgun" and t.cooldown>0.: return true
		c.request=false
	if not goal:
		change(c,"march")
		return false
	if raider and not c.committed:
		var ready=k=="twins" or t.ammo()>=rules.start
		var reachable=d<=t.weapon_range or field.straight(m.p,g,m.keep)
		if ready and not reachable:
			var path=field.route(m.p,g)
			reachable=not path.is_empty() and path[-1].distance_to(g)<t.weapon_range
		if ready and reachable: c.committed=true
		elif not t.empty_lock:
			if d<goal.weapon_range or goal==c.friend:
				var wait_at=cover(c,g)
				if wait_at.is_finite(): m.go(wait_at,.8)
			else: m.halt()
			return true
	var ratio=t.hp/t.max_hp
	var wounded=ratio<rules.hp[c.role] and not c.hurt
	var empty=t.empty_lock or (k=="shotgun" and t.shells==0) or (k=="ricochet" and t.ammo()<=rules.low)
	if raider:
		wounded=ratio<rules.raid_hp and not c.hurt and goal.hp>goal.max_hp*rules.finish and goal!=c.friend
	var scorched=k=="flamethrower" and goal.heat>=rules.burning and t.ammo()<=rules.remnant
	var close=k=="railgun" and d<t.weapon_range*rules.bands[k][0] and c.shots>=rules.rail_interval
	if k=="railgun" and (c.shots==0 or not c.clear or c.shots-c.last_move<rules.rail_interval or t.charge>=0.):
		c.request=false
		close=false
		wounded=false
	if k=="vulcan":
		c.guard=m.near.any(func(a): return friends(a.team,c.team) and a.tank and a.tank.turret_type in ["freeze","isida"])
	var low=stream_gun and t.ammo()<=rules.safe and goal!=c.friend and goal.hp>goal.max_hp*rules.finish
	var retreat=empty or scorched or low or c.request or close or (wounded and k!="twins")
	if diagnostic_full_tactics.is_valid(): diagnostic_full_tactics.call("retreat_evaluation",c,goal,{"retreat_requested":retreat,"empty":empty,"scorched":scorched,"low":low,"request":c.request,"close":close,"wounded":wounded,"hp_ratio":ratio,"pending":c.pending,"dwell_elapsed":clock-c.since,"dwell_required":rules.dwell,"distance":d})
	if retreat and (empty or clock-c.since>=rules.dwell) and (not c.pending or empty):
		var q=cover(c,g)
		if diagnostic_full_tactics.is_valid(): diagnostic_full_tactics.call("retreat_cover_evaluated",c,goal,{"cover":q,"finite":q.is_finite()})
		if q.is_finite():
			change(c,"withdraw")
			if c.state=="withdraw":
				if k=="railgun": c.last_move=c.shots
				c.committed=false
				c.reason="empty" if empty else ("hp" if wounded else "other")
				c.home=m.p
				c.hurt=c.hurt or wounded
				c.pending=true
				c.request=false
				c.until=clock+4.+t.stats.get("charge",t.stats.get("reload",0.))
				if k=="ricochet": c.until=clock+4.+t.stats.energy_capacity/t.stats.energy_recharge
				for key in [k,t.hull_type]: score[key].out+=1
				m.go(q,.65)
				m.why="cover"
				if diagnostic_maneuver.is_valid(): diagnostic_maneuver.call("retreat",c,goal,{"reason":c.reason,"wounded_gate":wounded,"empty":empty,"cover":q})
				return true
		else: c.request=false
	var bound=rules.bands[k][1] if c.state!="attack" else 1.
	change(c,"support" if c.friend else ("attack" if d<t.weapon_range*bound and c.clear else "approach"))
	return false

func resume(c,target=null,heal:=false):
	if not c.pending or c.state in ["withdraw","reload"]: return
	if measure and c.returned>=0.: delays.append([c.tank.turret_type,clock-c.returned])
	c.pending=false
	for k in [c.tank.hull_type,c.tank.turret_type]: score[k].back+=1
	if diagnostic_maneuver.is_valid(): diagnostic_maneuver.call("reengage",c,target,{"healing":heal})

func think(c:Crew):
	var m=c.m
	var t=c.tank
	var goal:Tank=c.friend if c.friend and t.turret_type=="isida" else c.foe
	if c.hold:
		if not m.arrived: m.halt()
		return
	if m.convoy:
		# the column lives until the enemy is in sight of the guns
		if not (c.foe and c.clear and m.p.distance_to(fleet.of[c.foe].p)<t.weapon_range*1.15): return
		m.convoy.disband()
	if m.onward:
		c.route=m.onward+c.route
		m.onward=[]
	m.slow=1.
	m.caution=rules.padding if c.foe or c.fighting<rules.nearby else 0.
	if not c.manual and m.wait>rules.stall:
		for direction in [m.dir,-m.dir,m.dir.orthogonal(),-m.dir.orthogonal()]:
			var free=m.p+direction*rules.spacing
			if fleet.vacant(free,rules.spacing,m) and field.straight(m.p,free,m.keep):
				m.go(free,.6)
				m.why="yield"
				return
	# Regroup before looking for another firing post on an empty lane.
	if not c.manual and not c.stand_by and not c.clear and clock-maxf(c.born,maxf(c.seen_at,last))>=rules.quiet and m.p.length()>rules.screen:
		m.go(field.settle(m.p.normalized()*rules.screen,m.keep),2.)
		m.why="regroup"
		return
	if not c.manual and tactics(c,goal): return
	if not c.manual and m.why=="return" and not m.arrived and t.turret_type=="railgun" and not c.clear: return
	if not c.manual and not c.stand_by:
		if c.foe and c.clear and m.near.size()>1: m.slow=rules.pace
		if c.foe and c.clear:
			var enemy=fleet.of[c.foe].p
			if c.role==2 and shield(c,enemy): return
			if c.role==0 and (not c.friend or t.turret_type!="isida") and m.p.distance_to(enemy)<t.weapon_range*rules.advance:
				var anchored=t.turret_type=="vulcan" and t.spin>0.
				if t.turret_type=="railgun" and m.p.distance_to(enemy)<t.weapon_range*rules.bands.railgun[0]: anchored=true
				if not anchored and t.turret_type!="freeze" and drive_side(c,enemy): return
	if goal and goal.alive:
		if c.committed and goal==c.foe and t.turret_type=="flamethrower" and c.clear:
			var g=fleet.of[goal].p
			var d=m.p.distance_to(g)
			if d<t.weapon_range*rules.close and not crowded(c,m.p):
				if not m.arrived: m.halt()
				return
			var q=g+g.direction_to(m.p)*rules.spacing
			if d>rules.spacing and field.straight(m.p,q,m.keep) and fleet.vacant(q,rules.spacing,m) and not conflict(m,q):
				m.go(q,.45)
				m.why="raid"
				return
		c.post-=LOOK
		c.strafe-=LOOK
		if c.post<=0. or c.shift or t.turret_type in ["freeze","isida"]:
			c.post=1.1+rng.randf()*.5
			station(c,goal)
		return
	if c.stand_by: return
	m.face=Vector2.ZERO
	# on the march: next point of the route; a wide gate, so a group does not queue for one spot
	while c.route and m.p.distance_to(c.route[0])<(9. if c.route.size()>1 else 3.5): c.route.pop_front()
	if c.route: m.go(c.route[0],3.)

func station(c:Crew,goal:Tank):
	var m:Mover=c.m
	var t:Tank=c.tank
	var g:Vector2=fleet.of[goal].p
	var reach:float=t.weapon_range
	var d:float=m.p.distance_to(g)
	var k:String=t.turret_type
	var band=rules.bands[k]
	var out:Vector2=g.direction_to(m.p)
	if k=="ricochet" and not c.clear and c.bank_point.is_finite() and clock<c.bank_at:
		m.halt()
		return
	if k=="isida" and c.friend:
		var enemy=c.foe
		if not enemy and of[goal].foe and spotted(c,of[of[goal].foe]): enemy=of[goal].foe
		var behind=fleet.of[enemy].p.direction_to(g) if enemy else out
		var q=g+behind*rules.behind
		if field.space(q)>m.keep and fleet.vacant(q,rules.spacing,m):
			m.go(q,.65)
			m.why="aid"
			return
	if k=="freeze" and d<reach and c.clear:
		if not c.side:
			var barrel=goal.barrel_forward()
			c.side=1. if Vector2(barrel.x,barrel.z).cross(out)>=0. else -1.
		for ang in [1.32,.9,.55]:
			var q=g+out.rotated(c.side*ang)*rules.orbit
			if field.space(q)>m.keep and field.straight(m.p,q,m.keep) and fleet.vacant(q,rules.spacing,m):
				m.go(q,.4)
				m.why="orbit"
				return
		c.side=-c.side
	if k=="railgun" and (t.charge>=0. or (not c.clear and t.cooldown>rules.rail_peek)):
		m.halt()
		return
	if k=="twins" and goal.turret_type=="railgun" and d>reach and c.clear:
		m.halt()
		return
	c.stuck=false
	var blast:float=t.stats.get("blast",Tank.rules.blast)
	if k=="thunder" and back_off(c,goal): return
	var heal:bool=goal==c.friend
	var fine=d<reach*band[1] and (d>reach*band[0] or k=="vulcan") and (c.clear or heal)
	if (c.shift or (c.role==0 and not k in ["flamethrower","vulcan","railgun"])) and fine and m.arrived:
		for sign_value in [1.,-1.]:
			var q=m.p+out.orthogonal()*rules.shift*sign_value
			if field.space(q)>m.keep and field.straight(m.p,q,m.keep) and fleet.vacant(q,rules.spacing,m):
				c.shift=false
				m.go(q,.6)
				m.why="shift"
				return
	if fine and m.why=="shift" and not m.arrived: return
	if fine and (c.strafe>0. or k in ["flamethrower","vulcan"]) and not crowded(c,m.p):
		if not m.arrived: m.halt()
		posture(c,g)
		return
	if m.wait>4.5 and c.clear:
		# no way through the scrum: fight from here
		m.halt()
		c.strafe=rng.randf_range(4.,8.)
		posture(c,g)
		return
	if c.strafe<=0.: c.strafe=rng.randf_range(5.,11.)
	if not m.arrived and m.why=="post" and m.goal.distance_to(g)<reach*.88 and m.p.distance_to(m.goal)>3. and rng.randf()<.75: return
	var want:float=maxf(rules.spacing,reach*lerpf(band[0],band[1],[.72,.5,.21][c.role]))
	if k=="thunder": want=maxf(want,blast+goal.length_z+1.)
	var flank:bool=(k=="flamethrower" or c.role==0) and d>reach and goal.weapon_range>reach
	var best:=INF
	var pick:=Vector2.INF
	var aim:=body(goal)
	var here:=m.p
	var keep:float=m.keep
	var places:=PackedVector2Array()
	var goals:=PackedVector2Array()
	for u:Crew in crews:
		if u==c: continue
		var ours:=friends(u.team,c.team)
		if not ours and not spotted(c,u): continue
		places.append(u.m.p)
		goals.append(u.m.goal if ours and u.m.goal.is_finite() else Vector2.INF)
	var heavies:=PackedVector2Array()
	var lights:=PackedVector2Array()
	if c.role!=1:
		for ally:Mover in m.near:
			if not ally.tank or not friends(ally.team,c.team): continue
			if c.role==0 and not flank and ally.tank.hull_type in rules.heavy: heavies.append(ally.p)
			if c.role==2 and ally.tank.hull_type in rules.light: lights.append(ally.p)
	var commit:float=rules.commit
	var long_gun:=k in ["thunder","railgun"]
	for a:float in [0.,.4,-.4,.85,-.85,1.35,-1.35,2.1,-2.1]:
		for k_factor:float in [1.,.85]:
			var q:Vector2=g+out.rotated(a+rng.randf_range(-.12,.12))*want*k_factor
			var s:=field.space(q)
			if s<keep+.15: continue
			if long_gun and want*k_factor<reach*band[0]: continue
			var h:=map.height_at(q)
			if h>3. and t.position.y<2. and forbidden(c.team,q): continue
			var cost:float=q.distance_to(here)*.34
			if conflict(m,q): cost+=commit
			for i in places.size():
				var near:=minf(places[i].distance_to(q),goals[i].distance_to(q) if goals[i]!=Vector2.INF else 99.)
				if near<4.6: cost+=(4.6-near)*2.1
			if k=="railgun": cost-=h
			for p in heavies: cost+=maxf(0.,-(q-p).dot(out))
			for p in lights: cost+=maxf(0.,(q-p).dot(out))
			if flank and absf(a)<.8 and not field.straight(here,q,keep): cost+=rules.flank
			if s<3.: cost-=1.3          # a rock at hand
			# nothing below makes a place cheaper: a dear one needs no look along the barrel
			if cost>=best: continue
			if not heal and field.blocked(Vector3(q.x,h+t.height+.25,q.y),aim).is_finite(): cost+=9.
			if cost<best:
				best=cost
				pick=q
	if pick.is_finite():
		m.go(pick,1.)
		m.why="post"
	elif not fine: m.go(g,reach*.6)

# A Thunder with `goal` so near that its own shell hurts it drives away. False: no need, or nowhere to go (c.stuck).
# A wider blast does not hurt its gunner any farther than the plain one (splash). `home`, `leash`: it takes no place
# farther than that from there.
func back_off(c:Crew,goal:Tank,home:=Vector2.ZERO,leash:=INF)->bool:
	var m:Mover=c.m
	var t:Tank=c.tank
	var g:Vector2=fleet.of[goal].p
	var d:float=m.p.distance_to(g)
	var far:float=minf(t.stats.get("blast",Tank.rules.blast),Tank.rules.blast)+goal.length_z
	c.stuck=false
	if d>=far: return false
	var retreat=g.direction_to(m.p)
	for a in [0.,.5,-.5,1.,-1.]:
		var q=m.p+retreat.rotated(a)*(far+1.-d)
		if q.distance_to(home)<=leash and field.space(q)>m.keep and field.straight(m.p,q,m.keep) and fleet.vacant(q,rules.spacing,m):
			m.go(q,.5)
			m.why="post"
			return true
	c.stuck=true
	return false

func crowded(c:Crew,p:Vector2)->bool:
	for u in c.m.near:
		if u.p.distance_to(p)<3.5 and (u.arrived or u.v.length()<.5) and u.body.get_instance_id()<c.tank.get_instance_id(): return true
	return false

# The base of the other side is not stormed.
func forbidden(team:int,p:Vector2)->bool:
	return (p.x>28. and p.y>38.) if team==0 else (p.x<-28. and p.y<-38.)

# Front armour to the enemy, or broadside behind a rock.
func posture(c:Crew,g:Vector2):
	var m=c.m
	var d=m.p.direction_to(g)
	if field.space(m.p)<2.7:
		var side=d.orthogonal()
		m.face=side if side.dot(m.dir)>=0. else -side
	else: m.face=d.rotated(.35 if c.look>.18 else .3)

# ---------- firing ----------
# Only probe when direct sight failed. A solution is a point to aim at,
# never a promised hit: the shell still has to intersect a moving hull.
func bank(c:Crew,u:Tank)->Vector3:
	if c.gun_half=="ricochet_straight": return Vector3.INF      # its shell does not bounce
	if clock<c.bank_at:
		return c.bank_point if c.bank_target==u.get_instance_id() else Vector3.INF
	if bank_budget<=0: return Vector3.INF
	bank_budget-=1
	c.bank_at=clock+Tank.rules.bank_interval
	c.bank_target=u.get_instance_id()
	c.bank_point=Vector3.INF
	var t=c.tank
	var p=t.rule_pivot()+Vector3.UP*t.muzzle_local.y*Tank.cfg.scale
	var axis=p.direction_to(body(u))
	axis.y=0.
	axis=axis.normalized()
	var step_deg=int(Tank.rules.bank_step_deg)
	for angle in range(step_deg,int(Tank.rules.bank_arc_deg)+1,step_deg):
		for side in [-1,1]:
			var d=axis.rotated(Vector3.UP,deg_to_rad(angle*side))
			var wall=field.cast(p,p+d*t.weapon_range)
			if not wall.is_finite() or p.distance_to(wall)<absf(t.muzzle_local.z*Tank.cfg.scale): continue
			var out=d.bounce(field.normal(wall,d))
			var start=wall-d*.5
			var q=ray(u,start,out,t.stats.projectile_radius)
			if not q.is_finite() or p.distance_to(wall)+start.distance_to(q)>t.weapon_range: continue
			if field.cast(start,q).is_finite(): continue
			c.bank_point=wall
			return wall
	return Vector3.INF

func step(dt:float):
	begin(dt)
	some(false,dt)
	some(true,dt)

# A step in pieces: the shells, then the first half of the crews and the second (auto/battle.gd).
var cut:=0
func some(second:bool,dt:float):
	if not second: cut=crews.size()/2
	for i in (range(cut,crews.size()) if second else range(cut)): update(crews[i],dt)
func begin(dt:float):
	bank_budget=int(Tank.rules.bank_budget)      # of a step, not of a frame: the match must not depend on the screen
	clock+=dt
	advance(dt)
	for id in igniters.keys():
		if igniters[id][1]<clock: igniters.erase(id)
	# An order to a group makes everybody look round at once. They take turns instead: half as many again as come due
	# on the average, so the longest wait is a few steps and no single step carries all of them.
	looks=ceili(crews.size()*dt/LOOK*1.5)+1

func update(c:Crew,dt:float):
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
	if measure: record(c,dt)
	var u:Tank=c.friend if c.friend and c.m.p.distance_to(fleet.of[c.friend].p)<t.weapon_range else c.foe
	var heal=u!=null and u==c.friend
	var ready=false
	var end=Vector3.ZERO
	if u and u.alive and not t.down:
		var indirect=not c.clear and t.turret_type=="ricochet" and c.bank_target==u.get_instance_id() and clock<c.bank_at and c.bank_point.is_finite()
		end=c.bank_point if indirect else body(u)
		var local=t.visual.global_basis.orthonormalized().inverse()*(end-t.rule_pivot())
		var yaw=atan2(-local.x,-local.z)
		var limit=deg_to_rad(cfg.elevation)
		var angle=atan2(local.y-t.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length())
		t.turret.rotation.x=move_toward(t.turret.rotation.x,clampf(angle,-limit,limit),dt*2.)
		# Decide to open a stream as soon as the target enters its specified cone.
		var tolerance=deg_to_rad(t.stats.cone_angle*.5) if t.stats.has("cone_angle") else Tank.cfg.turn_tol
		var lead:=0.
		# a shot off a wall is laid as before: the point on the wall jumps as it is found anew, it does not move, and a
		# barrel within half a hull of it sends the ball past (452)
		if t.turret_type in aim.only and not indirect:
			if aim.lead:
				# followed a step ago, or the lead starts from nothing: no mark, a wall under fire, its own roof on the ground
				var followed:bool=c.marked==u and dt>0. and clock-c.mark_at<dt*1.5
				c.mark_rate=lerpf(c.mark_rate,clampf(wrapf(yaw-c.mark_yaw,-PI,PI)/dt,-6.,6.),.35) if followed else 0.
				c.hull_rate=lerpf(c.hull_rate,clampf(wrapf(t.rotation.y-c.mark_heading,-PI,PI)/dt,-6.,6.),.35) if followed else 0.
				c.marked=u
				c.mark_yaw=yaw
				c.mark_heading=t.rotation.y
				c.mark_at=clock
				# charging, the turret does not turn with the hull: it leads by the mark's own turn only
				lead=c.mark_rate+(c.hull_rate if t.charge>=0. else 0.)
			if aim.window>0. and not t.stats.has("cone_angle"): tolerance=maxf(tolerance,aim.window*atan2(u.width,t.position.distance_to(u.position)))
		ready=t.steer(wrapf(yaw-t.turret.rotation.y,-PI,PI),dt,true,lead,tolerance)<tolerance
		ready=ready and (c.clear or heal or indirect) and absf(angle)<=limit and absf(t.turret.rotation.x-angle)<.05 and t.position.distance_to(u.position)<=t.weapon_range
	else:
		# gun forward on the march
		# a charge under way has no mark left: the turret stays where it is until the shot
		var rest=wrapf(-t.turret.rotation.y,-PI,PI) if t.charge<0. else 0.
		if absf(rest)>.02 or t.turret_rate!=0.: t.steer(rest,dt,true)
		if t.turret.rotation.x!=0.: t.turret.rotation.x=move_toward(t.turret.rotation.x,0.,dt)
	if t.turret_type=="vulcan" and vulcan_waits(c): ready=false
	if not c.manual and not c.hold and not c.committed and not heal and not c.stuck and t.stats.has("cone_angle"): ready=false
	c.firing=false
	fire_at(c,u,ready,heal,dt)

# The spinning gun is the same against tanks, workers and walls (rts/duel_fight.gd).
# Too hot: it waits until it has cooled.
func vulcan_waits(c:Crew)->bool:
	var t=c.tank
	var threshold=rules.patient if c.role==2 or c.guard else lerpf(rules.cool,rules.hot,t.hp/t.max_hp)
	if t.heat>=threshold*t.stats.temperature_limit: c.pause=true
	elif t.heat<=rules.cool*t.stats.temperature_limit: c.pause=false
	return c.pause
# Heats while it fires, and past its limit sets itself on fire. A dying machine stops before that. Returns `ready`.
func vulcan_heats(c:Crew,ready:bool,dt:float)->bool:
	var t=c.tank
	if t.hp<t.max_hp*Tank.rules.stop_hp and t.heat>=Tank.rules.stop_heat*t.stats.temperature_limit: ready=false
	if ready:
		var firing=maxf(0.,dt-(1.-t.spin)*t.stats.spinup)
		t.burst+=firing
		var hot=minf(firing,t.burst-t.stats.time_to_overheat)
		if hot>0. and t.heat<t.stats.temperature_limit:
			t.heat=minf(t.stats.temperature_limit,t.heat+t.stats.self_heat*hot)
			if t.heat>0.:
				t.source_id=c.get_instance_id()
				t.burn_rate=Tank.rules.self_dps
	else: t.burst=maxf(0.,t.burst-dt*t.stats.time_to_overheat/t.stats.spindown)
	return ready

# Water (rts/water.gd): a factor of the heat rules for a tank that stands in it, 1 elsewhere.
var water
func soak(t:Tank,key:String)->float:
	if water==null: return 1.
	var c=of.get(t)
	return water.cfg[key] if c and c.m.wet else 1.

func thermal(c:Crew,dt:float):
	var t=c.tank
	if not t.alive: return
	if t.heat>0.:
		var burn=minf(t.hp,t.burn_rate*t.heat*dt)
		if igniters.has(t.source_id):
			for k in igniters[t.source_id][0]: tally(k).dealt+=burn
			if burn>=t.hp: t.set_meta("posthumous",igniters[t.source_id][0])
			damage(t,burn,null)
		else:
			damage(t,burn,instance_from_id(t.source_id) if t.source_id else null)
	# a burning tank cools faster in water; a frozen one thaws as on land
	t.heat=move_toward(t.heat,0.,Tank.rules.decay*(soak(t,"cool")*t.quench if t.heat>0. else t.thaw)*dt)
	if t.heat<=0.:
		# a fire that has gone out leaves nothing behind: not the pace of cooling, and a moment later not the soot
		t.quench=1.
		if c.soot and clock>=c.soot_till: c.soot=false
	if fx and (t.heat!=0. or t.has_meta("thermal_fx")):
		if t.heat==0.: t.remove_meta("thermal_fx")
		elif not t.has_meta("thermal_fx"): t.set_meta("thermal_fx",true)
		fx.status_update(t,"burn",t.heat>0.)
		fx.status_update(t,"freeze",t.heat<0.)

func stream(c:Crew,u:Tank,heal:bool,dt:float):
	var t=c.tank
	var a=t.stats
	var amount=t.damage*dt*t.falloff(t.position.distance_to(u.position))
	match t.turret_type:
		"freeze":
			u.heat=maxf(0. if heal else -1.,u.heat-Tank.rules.cold_rate*soak(u,"cold")*dt*a.get("chill",1.)) if not heal or u.heat>0. else u.heat
		"flamethrower":
			if not heal or u.heat<0.: u.heat=minf(0. if heal else 1.,u.heat+Tank.rules.heat_rate*dt*a.get("ignite",1.))
			if not heal and u.heat>0.:
				u.burn_rate=a.burn_damage_per_sec
				u.source_id=c.get_instance_id()
		"isida":
			if heal:
				u.heat=move_toward(u.heat,0.,Tank.rules.cleanse*dt)
				healed+=minf(u.max_hp-u.hp,a.heal_per_sec*dt)
				u.hp=minf(u.max_hp,u.hp+a.heal_per_sec*dt)
			else: t.hp=minf(t.max_hp,t.hp+minf(amount,u.hp)*a.self_heal_pct/100.)
	if not heal: damage(u,amount,c)

# The mark comes on, or another enemy in sight stands nearer than it.
func threatened(c:Crew,u:Tank,distance:float)->bool:
	var mover=fleet.of.get(u)
	if mover!=null and mover.v.dot(mover.p.direction_to(c.m.p))>1.: return true
	return crews.any(func(a): return a.tank!=u and a.tank.alive and not friends(a.team,c.team) and c.m.p.distance_to(a.m.p)<distance and spotted(c,a))

func fire_at(c:Crew,u:Tank,ready:bool,heal:bool,dt:float):
	var t=c.tank
	if t.turret_type in ["flamethrower","freeze","isida"]:
		if ready and not heal and t.turret_type=="freeze" and u.heat>0.: ready=false
		if ready and heal and t.turret_type!="isida": ready=u.heat>0. if t.turret_type=="freeze" else u.heat<0.
		if c.state in ["withdraw","reload"] and not c.stuck: ready=false
		if not c.manual and not c.hold and not heal and t.ammo()<rules.safe and c.foe:
			if t.ammo()<rules.emergency or c.foe.hp>c.foe.max_hp*rules.finish: ready=false
		if heal and t.turret_type=="freeze" and clock<c.cooling_until: ready=false
		var prev=t.ammo()
		var active=t.stream_time(ready,heal,dt)
		if fx: fx.stream_update(t,active>0.,t.weapon_range,body(u) if u else Vector3.ZERO,"heal" if heal else "damage")
		if active>0.:
			c.firing=true
			if heal and t.turret_type=="freeze":
				c.pulse+=active
				if c.pulse>=rules.burst:
					c.pulse=0.
					c.cooling_until=clock+rules.cooling
			if c.trip and not heal:
				c.trip.shot=true
				c.trip.spent+=maxf(0.,prev-t.ammo())
			c.fighting=0.
			resume(c,u,heal)
			if not heal: fired()
			stream(c,u,heal,active)
		return
	if ready and t.turret_type=="thunder" and t.position.distance_to(u.position)<float(t.stats.get("blast",Tank.rules.blast))+u.length_z and not c.hold:
		# Its own shell hurts it only within the plain blast (splash): past that line a wider one fires as well.
		var near:float=minf(t.stats.get("blast",Tank.rules.blast),Tank.rules.blast)+u.length_z
		if t.position.distance_to(u.position)<near: ready=c.stuck and t.hp>t.damage and u.hp>0.
		c.post=0.
	# The Shotgun keeps its last shell only while a threat is nearer than the mark or the mark is coming on, and no
	# longer than a clip takes to reload (454). Before, it kept shells against any whole mark far off and, the clip
	# reloading only when empty, stayed silent for ever. An order to attack keeps nothing.
	if t.turret_type!="shotgun" or t.shells!=1: c.saved_at=-1.
	elif ready and fleet and not c.hold and not c.manual:
		var distance=t.position.distance_to(u.position)
		var lethal=u.hp<=t.stats.damage_per_shot*t.falloff(distance)
		if not lethal and u.hp>u.max_hp*rules.finish and distance>rules.last_shell*t.weapon_range and threatened(c,u,distance):
			if c.saved_at<0.: c.saved_at=clock
			if clock-c.saved_at<t.stats.charge: ready=false
	if t.turret_type=="ricochet" and c.state in ["withdraw","reload"] and not c.stuck: ready=false
	if t.turret_type=="vulcan": ready=vulcan_heats(c,ready,dt)
	var before=t.charge
	t.tracer_wait-=dt
	var result=t.trigger(u if ready else null,ready,dt)
	if fx and before<0. and t.charge>=0.: fx.charge(t)
	if result>0:
		if diagnostic_full_tactics.is_valid(): diagnostic_full_tactics.call("shot",c,u,{"trigger_result":result,"ready":ready,"heal":heal})
		c.shots+=1
		score[t.turret_type].shots=score[t.turret_type].get("shots",0)+1
		if t.turret_type in ["railgun","smoky","thunder"]:
			for observer in crews:
				if observer.foe==t and observer.clear and not field.blocked(eye(observer.tank),body(t)).is_finite(): observer.observed[t.get_instance_id()]=clock+t.gun.reload*.001
		if c.trip: c.trip.shot=true
		resume(c,u,false)
		if t.turret_type=="shotgun" and not t.shells: c.look=0.
		if t.turret_type=="smoky": c.shift=true
		if t.turret_type=="railgun":
			c.request=c.shots%int(rules.rail_interval)==0
			# ordered elsewhere while it was charging: it looks round again at once
			if c.manual and c.focus!=c.foe: c.look=0.
		fired()
		c.fighting=0.
	if result==1 or (result==2 and not ready):
		if t.stats.has("projectile_speed"):
			launch(c,t.barrel_forward(),t.barrel_forward()*Tank.cfg.impulse*t.gun.impact_force)
		elif t.turret_type=="railgun" and beam(c): pass
		elif t.tracer_wait<=0.:
			var to=t.rule_muzzle()+t.barrel_forward()*t.weapon_range
			var cut=field.blocked(t.rule_muzzle(),to)
			if cut.is_finite(): to=cut
			show(t,to,null)
			if t.turret_type=="thunder" and cut.is_finite(): splash(c,cut,null,t.damage)
			if dust: debris(to)

# ---------- the beam of the Rail (brief 426) ----------
# Every enemy the line of the barrel crosses within range with no wall before it, the nearest first:
# [how far along the line, tank, where the line enters it]. Its own side the beam passes through, as it always did.
func crossed(c:Crew)->Array:
	var t:Tank=c.tank
	var d:=t.barrel_forward()
	var start:=t.rule_muzzle()-d*absf(t.muzzle_local.z*Tank.cfg.scale)
	var row:=[]
	for other:Crew in crews:
		var u:=other.tank
		if friends(other.team,c.team) or not u.alive or t.position.distance_to(u.position)>t.weapon_range: continue
		var q:Vector3=ray(u,start,d)
		if q.is_finite() and not field.blocked(start,q).is_finite(): row.append([start.distance_to(q),u,q])
	row.sort_custom(func(x,y): return x[0]<y[0])
	return row

# The mark had slipped off the barrel when the charge ran out, or the line passed beside it: the beam still strikes
# whom it crosses. False: nobody is on the line.
func beam(c:Crew)->bool:
	var row:=crossed(c)
	if row.is_empty(): return false
	var t:Tank=c.tank
	var point:Vector3=row[0][2]
	t.last_point=point
	t.last_factor=t.weakening(maxf(0.,(point-t.rule_muzzle()).dot(t.barrel_forward())))
	hit(t,row[0][1],point,t.barrel_forward()*float(Tank.cfg.impulse*t.gun.impact_force*t.gun.get("pellets",1)*t.last_factor),1.)
	return true

func show(t:Tank,point:Vector3,u):
	if not fx: return
	t.muzzle_side*=-1
	fx.shot(t,point,u,Callable(),u==null)
	t.muzzle_side*=-1
	if t.turret_type=="vulcan": t.tracer_wait=.095

func splash(c:Crew,p:Vector3,direct,amount:float):
	var blast:float=c.tank.stats.get("blast",Tank.rules.blast)
	for other:Crew in crews:
		var u=other.tank
		if not u.alive or (friends(other.team,c.team) and other!=c): continue
		var d=0. if u==direct else body(u).distance_to(p)
		# its own hull is hurt within the plain blast only, however wide the shell
		var reach:float=minf(blast,Tank.rules.blast) if other==c else blast
		if d>reach or (d>0. and field.blocked(p,body(u)).is_finite()): continue
		damage(u,amount*lerpf(1.,c.tank.stats.splash_weak_damage_pct/100.,d/reach),c)

func ray(u:Tank,p:Vector3,d:Vector3,r:=0.):
	var box=AABB(Vector3(-u.width,0,-u.length_z),Vector3(u.width*2.,u.height+Tank.cfg.roof,u.length_z*2.)).grow(r)
	var tr=u.visual.global_transform.orthonormalized()
	var q=box.intersects_ray(tr.affine_inverse()*p,tr.basis.inverse()*d)
	return tr*q if q!=null else Vector3.INF

func pellets(t:Tank,u:Tank)->int:
	var count=0
	var a=t.stats
	var d=t.barrel_forward()
	var p=t.rule_muzzle()-d*absf(t.muzzle_local.z*Tank.cfg.scale)
	for i in int(a.pellets):
		var yaw=deg_to_rad(rng.randf_range(-a.spread_horizontal,a.spread_horizontal))
		var pitch=deg_to_rad(rng.randf_range(-a.spread_vertical,a.spread_vertical))
		var q=ray(u,p,d.rotated(Vector3.UP,yaw).rotated(t.turret.global_basis.x.normalized(),pitch))
		if q.is_finite() and not field.blocked(p,q).is_finite(): count+=1
	return count

func hit(t:Tank,u:Tank,point:Vector3,j:Vector3,weight:float):
	var c:Crew=of[t]
	if t.stats.has("projectile_speed"):
		launch(c,t.barrel_forward(),j)
		return
	if t.tracer_wait<=0. and t.turret_type!="railgun": show(t,point,u)
	if t.turret_type=="railgun":
		# an enemy that stands before the one aimed at takes the shot, and the one aimed at is then behind it
		var first:=crossed(c)
		var from:=t.rule_muzzle()-t.barrel_forward()*absf(t.muzzle_local.z*Tank.cfg.scale)
		if first and first[0][1]!=u and first[0][0]<from.distance_to(point)-.001:
			u=first[0][1]
			point=first[0][2]
	var d=t.position.distance_to(u.position)
	var a=t.stats
	var amount=t.damage
	var critical=false
	if a.has("damage_min"): amount=rng.randf_range(a.damage_min,a.damage_max)
	match t.turret_type:
		"vulcan": amount*=weight
		"smoky":
			if rng.randf()*100.<t.crit:
				critical=true
				amount=a.crit_damage
				t.crit=a.crit_chance_pct
			else: t.crit+=a.crit_chance_growth
		"shotgun": amount=pellets(t,u)*a.damage_per_pellet
		"railgun":
			var rest=[]
			for other:Crew in crews:
				if friends(other.team,c.team) or other.tank==u or not other.tank.alive: continue
				var q=ray(other.tank,point,t.barrel_forward())
				var dist=t.position.distance_to(other.tank.position)
				if q.is_finite() and dist>d and dist<=t.weapon_range and not field.blocked(point,q).is_finite(): rest.append([dist,other.tank])
			rest.sort_custom(func(x,y):return x[0]<y[0])
			var shares:Array=t.line_shares()
			# past the last share of the list the shot is spent: those farther on are not touched
			if not shares.is_empty(): rest=rest.slice(0,shares.size()-1)
			if fx:
				show(t,body(rest[-1][1]) if rest else point,u)
				if rest: fx.impact(Vfx29.profile(t.turret_type,t.turret_mod),point,t.barrel_forward(),u.position.y)
			if shares.is_empty():
				var power=amount
				var passed:Tank=u
				for pair in rest:
					power*=t.penetration(passed)/100.
					damage(pair[1],power*t.falloff(pair[0]),c)
					passed=pair[1]
			else:
				for i in rest.size(): damage(rest[i][1],amount*shares[i+1]*t.falloff(rest[i][0]),c)
				amount*=shares[0]      # the first one, dealt below
	impact(c,u,point,j,amount if critical and not a.has("crit_fades") else amount*t.falloff(d))

func impact(c:Crew,u:Tank,p:Vector3,j:Vector3,amount:float):
	u.impulse(p,j)
	u.drift.y=0.
	if c.tank.turret_type=="thunder": splash(c,p,u,amount)
	else: damage(u,amount,c)
	hits+=1
	if c.tank.position.y-u.position.y>2.: high+=1
	if u.position.y-c.tank.position.y>2.: low+=1

func launch(c:Crew,d:Vector3,j:Vector3):
	var t=c.tank
	t.muzzle_side*=-1
	var p=t.rule_muzzle()
	var s={"c":c,"p":p,"d":d,"j":j.length(),"gone":0.,"left":int(Tank.rules.bounces) if t.turret_type=="ricochet" else 0,"nodes":[]}
	if fx:
		var v=Vfx29.profile(t.turret_type,t.turret_mod)
		fx.play(v.get("muzzle",[]),fx.muzzle_ctx(t))
		s.node=Node3D.new()
		fx.add_child(s.node)
		# seen to leave the mouth of the model; where the turret of our hull stands off the point of the rules, it joins their way (seen_off)
		s.node.global_position=t.muzzle_position()
		if t.rule_shift!=Vector3.ZERO: s.off=s.node.global_position-p
		if t.turret_type=="ricochet":
			s.trail=v.projectile.trail.duplicate(true)
			for layer in s.trail:
				layer.mode="beam"
				layer.fade_out=1.
		s.nodes=fx.play(v.projectile.layers,{"anchor":s.node,"ground":t.position.y},1.e6)
	t.muzzle_side*=-1
	if c.gun_half!="": born(s,c)
	shots.append(s)

# What the half of its gun does to a shell as it leaves, and as it lands on a tank; True: it flies on (rts/duel_fight.gd).
func born(_s,_c): pass
func struck(_s,_u:Tank)->bool: return false

# From the way of the rules to the picture of a shell that has flown this far: it starts at the mouth one sees (launch()).
const SEEN_JOIN:=4.
func seen_off(s,gone:float)->Vector3: return s.off*maxf(0.,1.-gone/SEEN_JOIN) if s.has("off") else Vector3.ZERO

func advance(dt:float):
	for i in range(shots.size()-1,-1,-1):
		var s=shots[i]
		var t=s.c.tank
		if is_instance_valid(t) and travel(s,dt*t.stats.projectile_speed): continue
		trace(s)
		if fx:
			fx.kill(s.nodes)
			s.node.queue_free()
		shots.remove_at(i)

# The shell is drawn on its way through a step while the next one is awaited, so the trail of that way is laid when it has
# been flown: a trail runs behind its shell and never ahead of it.
func trace(s):
	if fx: for q in s.get("way",[]): fx.play(s.trail,q,Tank.rules.trail_seconds)
	s.erase("way")

func travel(s,step:float)->bool:
	var t=s.c.tank
	var a=t.stats
	s.was=s.p                # where it was a step ago, for the picture (rts/glide.gd)
	trace(s)
	var reach:float=t.weapon_range+s.get("extra",0.)      # a jump to a neighbour may go a little past the range
	step=minf(step,reach-s.gone)
	while step>.00001:
		var p:Vector3=s.p
		var d:Vector3=s.d
		var wall=field.cast(p,p+d*step)
		var nearest=minf(step,wall.distance_to(p))
		var victim=null
		for other:Crew in crews:
			var u=other.tank
			if friends(other.team,s.c.team) or not u.alive or u==s.get("skip") or u.position.distance_squared_to(p)>pow(nearest+u.length_z+u.width+a.projectile_radius,2.): continue
			var q=ray(u,p,d,a.projectile_radius)
			if q.distance_to(p)<=nearest:
				nearest=q.distance_to(p)
				victim=u
		s.p=p+d*nearest
		if fx and s.has("trail") and nearest>.001:
			var a_=p+seen_off(s,s.gone)
			s.get_or_add("way",[]).append({"a":a_,"b":s.p+seen_off(s,s.gone+nearest),"pos":a_,"dir":d,"ground":t.position.y})
		s.gone+=nearest
		step-=nearest
		if victim:
			impact(s.c,victim,s.p,d*s.j,rng.randf_range(a.damage_min,a.damage_max)*t.falloff(s.gone)*s.get("share",1.))
			if fx: fx.impact(Vfx29.profile(t.turret_type,t.turret_mod),s.p,d,victim.position.y)
			if s.c.gun_half!="" and struck(s,victim): continue
			return false
		if wall.distance_to(p)>nearest+.00001: break
		if not s.left: return false
		s.left-=1
		s.d=d.bounce(field.normal(wall,d))
		# a ball that left the gun inside a rock rattles to and fro, and the error of its way triples each time
		if absf(s.d.length_squared()-1.)>.0001: s.d=s.d.normalized()
		s.p=p+d*maxf(0.,nearest-.5)
		if dust:
			debris(wall)
			for i in 8:
				var v=Vector2.RIGHT.rotated(TAU*i/8.)
				dust.emit(1,Vector2(wall.x,wall.z),wall.y,Vector3(v.x*4.,3.,v.y*4.),.2,.15,Color(1.,.78,.18))
	if fx:
		s.node.global_position=s.p+seen_off(s,s.gone)
		var fade=1. if t.turret_type=="ricochet" else clampf((1.-s.gone/t.weapon_range)/(1.-Tank.rules.fade_start),0.,1.)
		s.node.scale=Vector3.ONE*maxf(.001,fade)*s.get("size",1.)
		for n in s.nodes:
			if n is GeometryInstance3D: n.transparency=1.-fade
	return s.gone<reach-.00001

func debris(v:Vector3):
	if not fx: return
	var p=Vector2(v.x,v.z)
	var surface=map.surface_at(p)
	var k=1 if surface in ["water","ford"] else (0 if surface=="road" else 2)
	for i in 12:
		var d=Vector2.RIGHT.rotated(i*2.4)
		dust.emit(k,p,v.y+.1,Vector3(d.x*2.,1.5+i%4,d.y*2.),.65,[.75,.22,.11][k],[Color(.84,.64,.39),Color(.38,.72,.81),Color(.21,.12,.04)][k])
