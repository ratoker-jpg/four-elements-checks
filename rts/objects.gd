extends RefCounted
# Objects with buffs on the flanks of the map. A "part" of the match: step(dt).
# A tank of one alliance stands on an object with no enemy in the drawn circle for `capture` seconds: its side gets what lay there, the
# object shuts for `pause` seconds and opens with something else. All open objects hold different things.
# Numbers and the buffs themselves: rts/rules.json, "objects"; one more buff is one more record there.
# Places: "objects": [{"at": [x, z]}] of the map (cells), for the six older maps rts/objects_pads.json.
#
# The one way in for the picture and the interface:
# Under the rules S the only point of a map lives by the clock (economy.s.center_bonus): it wakes at `first`, then every `every` seconds,
# what comes next is told to everybody `warn` seconds before, and only the strong bonuses of `offer` lie there. An untaken one waits.
#
#   sim.objects.view(team)       what that side knows of every object (fog is kept here)
#   sim.objects.active(team)     what runs on that side now
#   sim.objects.laid(team)       what it has laid on its rivals
#   sim.objects.mult(team,key)   what the rules multiply by now
#   signals taken(index,team,buff), opened(index)
const Traits=preload("res://rts/traits.gd")
const SRules=preload("res://rts/s_rules.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const PADS="res://rts/objects_pads.json"
const LOOK=.2                # how often the objects look around
const BACK=7.4               # metres from the middle to the beacon: the middle is free to stand on
const HALF=1.5               # half of what the beacon shuts for the machines
const ROOM=6.                # nobody builds this near to the middle
signal taken(index,team,buff)
signal opened(index)

var sim
var cfg:Dictionary
var on=false
var heart=false              # a map of bases: one point in its middle, known to everybody from the start and seen from afar
var timed:Dictionary={}      # the clock of that point; empty: the usual rules
var pads=[]                  # {at,buff,last,owner,holder,hold,wait,seen,stuck}, stuck: sides that stand on it with a rival
var effects=[]               # {team,buff,key,mult,left,by}, by: the side that took the object
var log=[]                   # [second,team,buff,object]
var rng=RandomNumberGenerator.new()
var seeded=false
var since=0.
var picture=null             # rts/objects/picture.gd, only when the match is watched

func _init(match_):
	sim=match_
	cfg=Traits.rule("objects").duplicate()      # the numbers of Traits are shared by every match
	cfg.buffs=settled(cfg.buffs,sim.econ)
	heart=sim.stage!=null and sim.stage.map!=null and sim.stage.map.data.has("bases") and places().size()==1
	if heart and SRules.on(sim.econ,"center_bonus"):
		timed=sim.econ.s.center_bonus
		stronger()
	# checks on bare ground switch it on by hand; RTS_OBJECTS=off: series of bots without them
	on=bool(cfg.on) and sim.mode!="bare" and OS.get_environment("RTS_OBJECTS")!="off"
	settle(on)

# Profile S, the strong bonuses of the middle point (docs 31, item 9): only where a map has one.
func stronger():
	cfg=cfg.duplicate(true)
	var q:Dictionary=sim.econ.s.center_bonus
	cfg.buffs.klad.amount=q.klad
	cfg.buffs.klad.about="%d минералов сразу на склад"%int(q.klad)
	cfg.buffs.zhila.amount=q.zhila
	cfg.buffs.zhila.about="%d элементов сразу"%int(q.zhila)
	cfg.buffs.fury.time=q.fury
	cfg.buffs.assembly.time=q.assembly
	cfg.pause=q.every
# What may lie on a point: without experience there is none to hand out.
func offered()->Array: return timed.offer if timed else cfg.buffs.keys().filter(func(k): return not (SRules.no_xp(sim.econ) and cfg.buffs[k].get("give","")=="xp"))
# The buffs as they read under the rules of this match: "paid" of a record lies over it under paid modifications,
# where experience gives nothing (brief 430). A copy, the numbers that came in are not touched.
static func settled(buffs:Dictionary,econ:Dictionary)->Dictionary:
	var out:=buffs.duplicate(true)
	for id in out:
		var q:Dictionary=out[id]
		var paid:Dictionary=q.get("paid",{})
		q.erase("paid")
		if PaidMods.on(econ): q.merge(paid,true)
	return out

# The landings, the beacons beside them, and with `open` no crown between a landing and the camera.
const Site=preload("res://rts/objects/site.gd")
func settle(open:bool):
	var spots=places()
	if open and sim.woods: sim.woods.clear(Site.veils(sim.stage.map,sim.woods.list,spots,sim.stage.YAW,sim.stage.PITCH))
	var stands=Site.stands(sim.field,sim.stage.YAW,spots,BACK)
	pads.clear()
	for i in spots.size(): add_pad(spots[i],stands[i])

# Where the map puts them, in metres.
func places()->Array:
	var map=sim.stage.map
	var list=map.data.get("objects",[])
	if list.is_empty():
		var old=JSON.parse_string(FileAccess.get_file_as_string(PADS))
		list=old.get(sim.stage.map_file.get_file().get_basename().trim_prefix("map_"),[])
	return list.map(func(q): return map.pt(q.at))

func add_pad(at:Vector2,stand:Vector2):
	pads.append({"at":at,"stand":stand,"buff":"","last":"","owner":-1,"holder":-1,"hold":0.,"wait":0.,"seen":{},"stuck":[]})

# The beacons stand on the ground of the match: machines go round them, shells stop at them.
func root_posts():
	for i in pads.size():
		var p:Vector2=pads[i].stand
		var half:=HALF*(1.4 if heart else 1.)
		sim.works.blocks.add(-1-i,Rect2(p-Vector2.ONE*half,Vector2.ONE*half*2.))
		# where it lies is no secret, what lies there has to be looked at
		if heart and sim.vision: for team in sim.sides.size(): sim.vision.reveal(team,p,.5,16.)
		if sim.woods: sim.woods.site(Rect2(pads[i].at-Vector2.ONE*4.,Vector2.ONE*8.))

# Is this place for a building taken by an object? (construct.gd)
func holds(r:Rect2)->bool:
	return on and pads.any(func(p): return p.at.distance_to(p.at.clamp(r.position,r.end))<ROOM or r.grow(HALF+1.).has_point(p.stand))

# What is where, decided by chance once per match. Not in _init: a series of bots moves the seed after the start.
func reseed():
	seeded=true
	root_posts()
	if sim.blind: rng.seed=sim.rng.seed*31+7
	else: rng.randomize()
	for i in pads.size():
		if timed: pads[i].wait=maxf(0.,float(timed.first)-sim.clock)
		if pads[i].wait<=0.: roll(i)

# Something that no other open object holds and that this one did not hold the last time.
func roll(i:int):
	var p=pads[i]
	var used=pads.map(func(q): return q.buff)
	var free=offered().filter(func(k): return not k in used and k!=p.last)
	if free.is_empty(): free=offered().filter(func(k): return not k in used)
	p.buff=free[rng.randi()%free.size()] if free else ""
	p.seen={}

# Seconds to the next mark of the clock. One so near that nobody could be warned is let go by.
func to_next()->float:
	var n:=ceilf((sim.clock+float(timed.warn)-float(timed.first))/float(timed.every))
	return float(timed.first)+maxf(0.,n)*float(timed.every)-sim.clock
func soon(p:Dictionary)->bool: return not timed.is_empty() and p.wait>0. and p.wait<=float(timed.warn)
func foretell(i:int):
	var b=cfg.buffs[pads[i].buff]
	for n in sim.sides.size():
		if sim.out(n): continue
		sim.note_at=pads[i].at
		sim.note.emit(n,"Объект в центре откроется через %d с. %s: %s%s"%[roundi(pads[i].wait),b.title,b.about,", %d с"%int(b.time) if b.has("time") else ""])

func step(dt:float):
	var over=false
	for e in effects:
		e.left-=dt
		if e.left<=0.: over=true
	if over: effects=effects.filter(func(e): return e.left>0.)
	if not on or pads.is_empty(): return
	if not seeded: reseed()
	since+=dt
	if since<LOOK: return
	var span=since
	since=0.
	for i in pads.size(): tick(i,span)
	if not sim.blind: paint()

func tick(i:int,span:float):
	var p=pads[i]
	p.stuck=[]
	if p.wait>0.:
		p.wait-=span
		if soon(p) and p.buff=="":
			roll(i)
			foretell(i)
		if p.wait>0.: return
		p.wait=0.
		p.owner=-1
		if p.buff=="": roll(i)
		opened.emit(i)
	look(i)
	var near={}              # team -> its tanks on the object
	var about={}             # alliances with a tank close by
	for u in sim.units.values():
		if not u.alive or not u.combat() or sim.out(u.team): continue
		var d:float=u.pos().distance_to(p.at)
		if d>float(cfg.clear): continue
		about[sim.camps[u.team]]=true
		if d<=float(cfg.radius) and not u.body.down: near[u.team]=near.get(u.team,0)+1
	if near.is_empty() or about.size()>1:
		p.stuck=near.keys()              # they stand on it and get nothing: a rival is there too
		p.holder=-1
		p.hold=0.
		return
	var team:int=p.holder
	if not near.has(team):
		var best=near.keys()
		best.sort_custom(func(a,b): return near[a]>near[b] or (near[a]==near[b] and a<b))
		# an ally going on where the other one left off keeps the count
		if team<0 or sim.hostile(team,best[0]): p.hold=0.
		team=best[0]
		p.holder=team
	p.hold+=span
	if p.hold>=float(cfg.capture)-.001: take(i,team)

# A side that has had the object in sight while it was open knows what lies there.
func look(i:int):
	var p=pads[i]
	for team in sim.sides.size():
		if not p.seen.has(team) and sees(team,p.at): p.seen[team]=true

func sees(team:int,at:Vector2)->bool: return sim.vision==null or sim.vision.sees(team,at)
func knows(team:int,i:int)->bool:
	if timed: return pads[i].buff!=""
	return pads[i].wait<=0. and (sim.vision==null or pads[i].seen.has(team))

func take(i:int,team:int):
	var p=pads[i]
	var id:String=p.buff
	if id=="": return
	var first=sim.units_of(team).filter(func(u): return u.alive and u.combat() and u.pos().distance_to(p.at)<=float(cfg.radius))
	tell(i,team,id)
	p.owner=team
	p.wait=to_next() if timed else float(cfg.pause)
	p.holder=-1
	p.hold=0.
	p.last=id
	p.buff=""
	give(team,id,first)
	log.append([snappedf(sim.clock,.1),team,id,i])
	taken.emit(i,team,id)

# Everybody hears of a capture. A rival is told what it was only when it had seen it, or when it hits them.
func tell(i:int,team:int,id:String):
	var b=cfg.buffs[id]
	for n in sim.sides.size():
		if sim.out(n): continue
		var text="Соперник взял объект в центре" if heart else "Соперник взял объект на фланге"
		if n==team: text="Объект ваш. %s: %s"%[b.title,b.about]
		elif not sim.hostile(n,team): text="Союзник взял объект: %s"%b.title
		elif b.get("enemy",false): text="Соперник взял объект: на вас «%s», %d с"%[b.title,int(b.time)]
		elif knows(n,i): text="Соперник взял объект: %s"%b.title
		sim.note_at=pads[i].at
		sim.note.emit(n,text)

# `first`: the tanks that took it.
func give(team:int,id:String,first:Array=[]):
	var b=cfg.buffs[id]
	match str(b.get("give","")):
		"minerals": sim.purses[team].earn(float(b.amount))
		"elements": sim.purses[team].elements+=float(b.amount)
		"xp": study(team,b,first)
		"mod": outfit(team,b,first)
		"repair":
			for u in sim.units_of(team):
				if u.alive and u.combat(): u.body.hp=u.body.max_hp
	if not b.has("effect"): return
	for n in sim.sides.size():
		if not sim.out(n) and (sim.hostile(team,n) if b.get("enemy",false) else n==team): apply(n,id,team)

# A timed effect; the same buff taken again starts over, it does not add up.
func apply(team:int,id:String,by:=-1):
	var b=cfg.buffs[id]
	effects=effects.filter(func(e): return e.team!=team or e.buff!=id)
	effects.append({"team":team,"buff":id,"key":str(b.effect),"mult":float(b.mult),"left":float(b.time),"by":by})

# Experience for some tanks that can still use it.
func study(team:int,b:Dictionary,first:Array):
	var can=sim.units_of(team).filter(func(u): return u.alive and u.combat() and sim.works.room_to(u,sim.works.top_mod(team))>0)
	for u in choose(team,can,first).slice(0,int(b.tanks)): u.xp+=float(b.amount)

# A step of M for nothing, at once: to the lower of the hull and the gun, to the gun when they are level, never above
# the ceiling of the side. No study and no time are asked. A tank with a paid installation under way is left alone:
# a step under its feet would call the installation off. Nobody to give it to: minerals.
func outfit(team:int,b:Dictionary,first:Array):
	var top:int=sim.works.top_mod(team)
	var can=sim.units_of(team).filter(func(u): return u.alive and u.kind=="tank" and u.body.alive and u.job.get("paid_install")==null and mini(u.body.hull_mod,u.body.turret_mod)<top)
	var chosen:Array=choose(team,can,first).slice(0,int(b.tanks))
	if chosen.is_empty(): sim.purses[team].earn(float(b.minerals))
	for u in chosen:
		var hull:bool=u.body.hull_mod<u.body.turret_mod
		sim.works.apply_paid_mods(u,{"hull_to":u.body.hull_mod+int(hull),"gun_to":u.body.turret_mod+int(not hull)})

# Who is served first: those that took the object, then the dearest.
func choose(team:int,can:Array,first:Array)->Array:
	var purse=sim.purses[team]
	can.sort_custom(func(a,c):
		if (a in first)!=(c in first): return a in first
		var x:float=purse.tank_price(a.body.hull_type,a.body.turret_type)
		var y:float=purse.tank_price(c.body.hull_type,c.body.turret_type)
		return x>y or (x==y and a.id<c.id))
	return can

# A side is out while its ally fights on: what it held is nobody's, what it had set going goes out.
func forsake(team:int):
	for p in pads:
		if p.owner==team: p.owner=-1
		if p.holder==team:
			p.holder=-1
			p.hold=0.
	effects=effects.filter(func(e): return e.team!=team and e.by!=team)

func mult(team:int,key:String)->float:
	var out=1.
	for e in effects:
		if e.team==team and e.key==key: out*=e.mult
	return out

# ---------- for the interface, the picture and the bot ----------
# whole: how long it stays shut in all, soon: shut, but what opens is known already.
# at: metres. owner: who took it last, while it is shut. left: seconds till it opens, 0 when open. holder, hold (0..1):
# who is taking it, only while this side sees the place. contest: ours stand on it and a rival in the circle does not
# let them. buff, title, about: empty while this side does not know.
# all: whoever only watches sees and knows everything.
func view(team:int,all:=false)->Array:
	var out=[]
	for i in pads.size():
		var p=pads[i]
		var here=all or sees(team,p.at)
		var id:String=p.buff if (p.wait<=0. or not timed.is_empty() if all else knows(team,i)) else ""
		var b:Dictionary=cfg.buffs.get(id,{})
		out.append({"at":p.at,"owner":p.owner,"left":p.wait,"whole":maxf(float(cfg.pause),p.wait),"soon":soon(p),
			"contest":here and p.stuck.any(func(n): return not sim.hostile(team,n)),
			"holder":p.holder if here else -1,"hold":p.hold/float(cfg.capture) if here else 0.,
			"buff":id,"title":b.get("title",""),"about":b.get("about","")})
	return out

func active(team:int)->Array:
	return effects.filter(func(e): return e.team==team).map(func(e):
		return {"buff":e.buff,"title":cfg.buffs[e.buff].title,"about":cfg.buffs[e.buff].about,"left":e.left,"bad":bool(cfg.buffs[e.buff].get("enemy",false))})

# What this side has laid on its rivals (one line for a buff, however many it hit): they pay, the giver counts the seconds.
func laid(team:int)->Array:
	var out=[]
	for e in effects:
		if e.by<0 or sim.hostile(team,e.by) or not sim.hostile(team,e.team): continue
		var same=out.filter(func(q): return q.buff==e.buff)
		if same: same[0].left=maxf(same[0].left,e.left)
		else: out.append({"buff":e.buff,"title":cfg.buffs[e.buff].title,"about":cfg.buffs[e.buff].about,"left":e.left})
	return out

# ---------- the picture ----------
# rts/objects/picture.gd draws everything; made at the first look, when the match is watched.
func paint():
	if picture: return
	picture=preload("res://rts/objects/picture.gd").new()
	sim.add_child(picture)
	picture.start(self)
