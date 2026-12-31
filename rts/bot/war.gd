extends RefCounted
# The army: gathering, scouting, waves, falling back, defending the base and the harvesters, raids and the finish.
var bot
var sim
var view
var state="hold"         # hold | attack | back
var wave={}              # ids of the machines sent out
var waves=0
var since=0.             # when the state began
var next_wave=0.
var scout=-1
var scouted={}           # team -> time its start was last looked at, by eyes that got there
var sent={}              # team -> when somebody was last sent to look
var raiders={}           # id -> time to come home
var next_raid=200.
var ambush={}            # ids of those who lie in wait in the wood by the road
var lain=0               # how many times somebody went there
var rounds=0             # raids that took a way round
var defended=0.
var threat_at=Vector2.INF
var attacks=[]           # [time, machines] of every launch
var home=Vector2.INF
var aim=-1               # the side the last wave was aimed at
var chosen=-1
var sieges=0
var grab                  # the detachment for the objects with buffs (grab.gd)
var posts={}             # id -> place it holds in a blockade
var sieged=-999.         # when the last one began
var hunted=0.            # when an enemy digger was last seen during it
var exits_={}            # start -> the ways down from that base
var shut=INF             # since when the fist is being gathered
var lines_={}            # [start, goal] -> the two roads between them
var routed={}            # id -> [side it was sent at, the point of the other road it goes by, INF for the short one]
var detours=0            # packs sent by the other road
var followed=[]          # [time, machines] of every pack that went after a wave: no launch, and an attack all the same

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	grab=preload("res://rts/bot/grab.gd").new(self)

# A free patch in front of the base, off the lane of the harvesters.
func gather_point()->Vector2:
	if home.is_finite(): return home
	var hq=view.home()
	var front:Vector2=hq.get_meta("front")
	var inward=hq.at.direction_to(Vector2.ZERO)
	for turn in [0.,.3,-.3,.6,-.6,1.,-1.,1.5,-1.5]:
		for far in [34.,28.,42.]:
			var p:Vector2=hq.at+(inward*.7+front*.3).normalized().rotated(turn)*far
			if sim.field.space(p)<6.: continue
			if not bot.base.spots.clear_of_lanes(p,5.) or bot.base.spots.blocks_dock(p,5.): continue
			if sim.field.route(hq.at+front*9.,p).is_empty(): continue
			home=p
			return home
	home=sim.field.settle(hq.at+front*30.,3.)
	return home

# The ways out of a base: the feet of the ramps by it, the nearest to the other side first. A flat base has no ramps:
# there the road to the other base is followed, and then the one that is left when the first way out is shut.
const NEAR=70.
const LEAVES=45.          # metres of road from the base to the way out
const APART=26.           # so far from the first one is the second
func exits(of_base:Vector2,towards:Vector2)->Array:
	var key=[of_base,towards]
	if exits_.has(key): return exits_[key]
	var map=sim.stage.map
	var out=[]
	for q in map.data.get("ramps",[]):
		var c:Vector2=map.pt([float(q.cell[0])+float(q.size[0])*.5,float(q.cell[1])+float(q.size[1])*.5])
		if c.distance_to(of_base)>NEAR: continue
		var down:Vector2={"+x":Vector2.RIGHT,"-x":Vector2.LEFT,"+z":Vector2.DOWN,"-z":Vector2.UP}[q.down]
		var long=float(q.size[0] if down.x!=0. else q.size[1])*4.
		var foot:Vector2=sim.field.settle(c+down*(long*.5+8.),2.5)
		# down and away from the base: a ramp inside it leads nowhere out
		if foot.distance_to(of_base)<c.distance_to(of_base): continue
		if not out.any(func(o): return o.distance_to(foot)<25.): out.append(foot)
	var plain=way_out(of_base,towards,[])
	if out.is_empty() and plain: out.append(sim.field.settle(plain[0],2.5))
	if out.size()==1 and plain:
		var wall=[]
		var r=int(APART*.5)
		for x in range(-r,r+1):
			for y in range(-r,r+1): if x*x+y*y<=r*r: wall.append(out[0]+Vector2(x,y)*2.)
		var other=way_out(of_base,towards,wall)
		# a road all round the map is no way out worth guarding
		if other and other[1]<plain[1]*2.:
			var p:Vector2=sim.field.settle(other[0],2.5)
			if p.distance_to(out[0])>=APART-4.: out.append(p)
	out.sort_custom(func(a,b): return a.distance_squared_to(towards)<b.distance_squared_to(towards))
	exits_[key]=out
	return out

# Where the road between two bases leaves the first one, and how long the road is; [] when there is none.
func way_out(a:Vector2,b:Vector2,shut:Array)->Array:
	var line=sim.field.route(a+a.direction_to(b)*14.,b+b.direction_to(a)*14.,shut)
	# the net gives the nearest it can get to when the way is closed
	if line.is_empty() or line[-1].distance_to(b)>40.: return []
	var run=0.
	var at=null
	for i in line.size()-1:
		run+=line[i].distance_to(line[i+1])
		if at==null and run>=LEAVES: at=line[i+1]
	return [at,run] if at!=null else []

func drive(list:Array,type:String,p:Vector2,stay:=false)->bool:
	if list.is_empty(): return false
	return not bot.order(list,{"type":type,"point":sim.field.settle(p,2.5),"stay":stay}).done.is_empty()

const WALLS=11.          # metres from the middle of a headquarters to the place a push drives to
# Those who are not already going there. drive_in: how near the end of a plain drive has to be, for a headquarters: who
# drives to its walls is going to it. Called back to "stand and fight" in every other decision, the waves danced about in
# front of the base and hardly ever got to shoot at it.
func astray(list:Array,p:Vector2,slack:float,drive_in:=0.)->Array:
	return list.filter(func(u):
		if u.order.type=="attack": return false
		if u.order.type in ["attack_move","move"]: return u.order.get("click",u.order.point).distance_to(p)>(slack if u.order.type=="attack_move" else maxf(slack,drive_in))
		return u.pos().distance_to(p)>slack+6.)

func power(list:Array)->float:
	var sum=0.
	for u in list: sum+=view.value(u)
	return sum

func tanks()->Array: return view.of("tank").filter(func(u): return u.id!=scout and not raiders.has(u.id) and not grab.has(u.id))

# ---------- one decision ----------
func step():
	if view.home()==null: return
	if defend():
		# the step ends here: the detachment is called off now, or it turns back when the enemy slips out of sight
		if grab.pad>=0: grab.dismiss(10.)
		return
	grab.step()
	if state=="hold": hold()
	elif state=="siege": siege()
	elif state=="attack": attack()
	else: fall_back()

# ---------- the decisive push ----------
# The match has gone on long: everything goes to the other headquarters, past the guards, and nothing turns back.
# Two such waves make a race to the walls, so a match between equals still ends.
func decisive()->bool: return view.now()>=float(bot.cfg.all_in)

# ---------- defence ----------
# Enemy tanks near anything of the own; with nothing to fear at home, near anything of an ally.
func threats()->Array:
	var reach=float(bot.cfg.defend)
	var mine=view.buildings()+view.of("harvester")+view.of("builder")
	var foes=view.foe_tanks()
	var near=foes.filter(func(u):
		return mine.any(func(v): return v.pos().distance_to(u.pos())<reach))
	if near.is_empty() and state!="attack":
		near=foes.filter(func(u):
			return view.friends.any(func(v): return v.pos().distance_to(u.pos())<reach))
	return near

func at_their_base()->bool:
	var p=target()
	return p.is_finite() and view.of("tank").filter(func(u): return wave.has(u.id) and u.pos().distance_to(p)<60.).size()>=3

func defend()->bool:
	var near=threats()
	if near.is_empty():
		threat_at=Vector2.INF
		bot.tell("guard",[])
		return false
	var hq=view.home()
	near.sort_custom(func(a,b): return a.pos().distance_squared_to(hq.at)<b.pos().distance_squared_to(hq.at))
	var p:Vector2=near[0].pos()
	# the scout goes on: called back a step before the goal it left the bot sure that there was nobody
	var all=view.of("tank").filter(func(u): return u.id!=scout)
	# an ambush stays hidden until the enemy is upon it or has got past to the base
	var sprung:bool=ambush.is_empty() or p.distance_to(bot.cover.hideout)<20. or p.distance_to(hq.at)<30.
	var at_home=all.filter(func(u): return not wave.has(u.id) and (sprung or not ambush.has(u.id)))
	bot.tell("guard",["enemy",near.size(),p,at_home.size()])
	if breakout(near,at_home): return true
	# the wave comes back only when the base itself cannot hold and the enemy's is still far
	if state=="attack" and bot.cfg.smart and not decisive() and p.distance_to(hq.at)<45. and near.size()>=3 and power(near)>power(at_home)*1.3 and not at_their_base():
		state="back"
		since=view.now()
		next_wave=view.now()+float(bot.cfg.rest)
		wave.clear()
		at_home=all
		bot.tell("back",["recall",near.size()])
	if at_home.is_empty(): return false
	if threat_at.is_finite() and threat_at.distance_to(p)<14. and view.now()-defended<6.: return false
	var list=astray(at_home,p,14.)
	if list.is_empty(): return false
	if drive(list,"attack_move",p):
		threat_at=p
		defended=view.now()
		return true
	return false

const SHUT=60.
# Shut in: the enemy stands at a way down. Not one by one into it: the fist is gathered first and goes at once.
func breakout(near:Array,at_home:Array)->bool:
	var hq=view.home()
	var p:Vector2=near[0].pos()
	# waiting is for a while only, and not in the decisive phase: two bots each waiting for the other drew a match
	if not bot.cfg.smart or decisive() or p.distance_to(hq.at)<40. or at_home.is_empty(): return false
	var ways=exits(hq.at,Vector2.ZERO)
	if not ways.any(func(w): return w.distance_to(p)<30.): return false
	if view.buildings().any(func(b): return near.any(func(f): return f.pos().distance_to(b.pos())<22.)): return false
	var there=near.filter(func(f): return f.pos().distance_to(p)<35.)
	if view.now()-shut>SHUT*3.: shut=INF
	# who stood there a moment ago and has stepped out of sight stands there still: counted by what is in sight alone the
	# tanks went in at two, turned home at seven, lost sight of the five and went in again, one after another
	var hidden=0.
	var ids=there.map(func(f): return f.id)
	if shut!=INF: for id in view.ghosts:
		var seen_=view.ghosts[id]
		if seen_.kind=="tank" and seen_.pos.distance_to(p)<35. and not id in ids: hidden+=seen_.value
	if power(at_home)<(power(there)+hidden)*1.15:
		if shut==INF: shut=view.now()
		if view.now()-shut>SHUT: return false
		var g=gather_point()
		bot.tell("guard",["gather",near.size(),p,at_home.size(),there.size()])
		# Whoever was sent at the enemy is called back, however near to the gathering place that enemy stands; whoever is
		# idle is told to wait there ("stay"), or it runs off to help one that is being shot at (rts/defend.gd).
		var out_=at_home.filter(func(u):
			if u.order.type=="idle" and not u.order.get("stay",false): return true
			if u.order.type=="attack_move":
				var to:Vector2=u.order.get("click",u.order.point)
				if to.distance_to(p)<to.distance_to(g): return true
			return not astray([u],g,15.).is_empty())
		return drive(out_,"move",g,true) if out_ else true
	var list=astray(at_home,p,14.)
	return drive(list,"attack_move",p) if list else true

# ---------- the blockade ----------
# Much stronger than what is known of the other side: before storming, hold the ways down from its base, kill the
# diggers and take the endless ore. Choked, or after two and a half minutes, everything goes in.
const SIEGE=150.
const DRY_SIEGE=60.
const PACK=4
func siege_worth(list:Array)->bool:
	if not bot.cfg.smart or decisive() or view.now()-sieged<240. or list.size()<PACK*3: return false
	if power(list)<view.known_power()*1.6: return false
	var p=target()
	return p.is_finite() and not exits(p,view.home().at).is_empty()

func siege():
	var out=view.of("tank").filter(func(u): return wave.has(u.id))
	var p=target()
	if not p.is_finite() or out.size()<PACK*2 or decisive():
		if decisive() and out: state="attack"
		else: finish_wave("siege_small")
		return
	var ways=exits(p,view.home().at)
	var places=ways.slice(0,clampi(out.size()/PACK,1,ways.size()))
	# the rich places nobody can dig dry, the nearest to that base first, while there are machines to spare: some maps
	# have three of them, and with all three taken nobody was left for the main way
	var rich=sim.works.deposits.list.filter(func(d): return d.endless)
	rich.sort_custom(func(a,b): return a.at.distance_squared_to(p)<b.at.distance_squared_to(p))
	for d in rich:
		if out.size()>=(places.size()+1)*PACK: places.append(d.at+d.at.direction_to(view.home().at)*(d.r+6.))
	for g in view.ghosts.values():
		if g.kind=="harvester" and view.now()-g.time<5.: hunted=view.now()
	# the target may have changed in the middle of the siege, and a base may have no way out and no endless ore by it
	if places.is_empty() or view.now()-since>SIEGE or view.now()-since>DRY_SIEGE and view.now()-hunted>DRY_SIEGE:
		state="attack"
		posts.clear()
		return
	# at the main way the weaker side gets no time to gather: outgunned there, back home
	var at_main=view.foe_tanks().filter(func(f): return f.pos().distance_to(places[0])<35.)
	if power(at_main)>power(out)*1.1:
		finish_wave("siege_weak")
		return
	for id in posts.keys():
		if not wave.has(id) or posts[id]>=places.size(): posts.erase(id)
	for i in places.size():
		var held=out.filter(func(u): return posts.get(u.id,-1)==i)
		# the first place takes the rest
		var want=PACK if i>0 else out.size()-PACK*(places.size()-1)
		for u in out:
			if held.size()>=want: break
			if not posts.has(u.id):
				posts[u.id]=i
				held.append(u)
		if held.is_empty(): continue
		var prey=view.seen.filter(func(e): return e.kind=="harvester" and e.pos().distance_to(places[i])<45.)
		if prey:
			var list=held.filter(func(u): return not (u.order.type=="attack" and u.order.get("target")==prey[0]))
			if list and not bot.order(list,{"type":"attack","target":prey[0]}).done.is_empty(): return
		var list_=astray(held,places[i],10.)
		if list_ and drive(list_,"attack_move",places[i]): return
	# reinforcements from home
	var waiting=tanks().filter(func(u): return not wave.has(u.id) and u.pos().distance_to(gather_point())<25.)
	if waiting.size()>=PACK:
		followed.append([snappedf(view.now(),.1),waiting.size()])
		for u in waiting: wave[u.id]=true

# ---------- at home ----------
func hold():
	var g=gather_point()
	if scouting(): return
	if raid(): return
	if lie_in_wait(): return
	var list=tanks()
	var n=list.size()
	if n>0 and launch_now(list):
		wave={}
		ambush.clear()
		for u in list: wave[u.id]=true
		if scout>=0 and not bot.cfg.smart: scout=-1
		var choke=siege_worth(list)
		state="siege" if choke else "attack"
		since=view.now()
		if choke:
			sieged=since
			hunted=since
			posts.clear()
			sieges+=1
		waves+=1
		attacks.append([snappedf(view.now(),.1),n])
		bot.tell("wave",["siege" if choke else "attack",n])
		if choke: siege()
		else: attack()
		return
	var late=list.filter(func(u): return not ambush.has(u.id) and u.order.type=="idle" and not u.order.has("help") and u.pos().distance_to(g)>18.)
	if late: drive(late,"attack_move",g)

# A third of those at home, three at most, stands behind trees by the road to the base. Long guns and medics do not.
func lie_in_wait()->bool:
	var p:Vector2=bot.cover.hideout
	if not p.is_finite():
		ambush.clear()
		return false
	var fit=tanks().filter(func(u): return not u.body.turret_type in ["railgun","isida"])
	for id in ambush.keys(): if not fit.any(func(u): return u.id==id): ambush.erase(id)
	var many=0 if tanks().size()<5 else mini(int(bot.cfg.cover.squad),fit.size()/3)
	if ambush.size()<many:
		fit.sort_custom(func(a,b): return a.pos().distance_squared_to(p)<b.pos().distance_squared_to(p) or (a.pos()==b.pos() and a.id<b.id))
		for u in fit: if ambush.size()<many and not ambush.has(u.id): ambush[u.id]=true
	var list=astray(fit.filter(func(u): return ambush.has(u.id)),p,3.)
	if list.is_empty(): return false
	lain+=1
	return drive(list,"move",p,true)

# The answer of launch_now() with its numbers kept for the window of the developer.
func told(go:bool,why:Array)->bool:
	bot.tell("launch",why)
	return go
func launch_now(list:Array)->bool:
	var n=list.size()
	var now=view.now()
	# no big wave before this time (bot.json, "big_after"): the pairs of raid() go all the same
	if now<float(bot.cfg.get("big_after",0)): return told(false,["early",float(bot.cfg.get("big_after",0))-now])
	# no wave leaves a base that is being fought over
	if now<next_wave or not threats().is_empty(): return told(false,["rest",next_wave-now] if now<next_wave else ["threat"])
	# never wait for more than the energy lets be built
	var need:int=mini(bot.plan("wave"),n+int(maxi(0,view.purse.spare())/2.6))
	need=maxi(need,3)
	var first:float=bot.plan("first")
	var mine=power(list)
	var theirs=view.known_power()
	# a side that shows next to nothing is punished early
	if bot.cfg.smart and waves==0 and now>150. and not blind_night() and n>=5 and theirs<mine*.3 and scouted.size()>0: return told(true,["punish",n,mine,theirs])
	if now<first: return told(false,["first",first-now,n,need])
	if not bot.cfg.smart: return told(n>=need,["go" if n>=need else "few",n,need])
	var full=view.purse.spare()<3
	# in the dark a far attack leaves only when somebody has looked there lately, or with strength to spare
	if blind_night() and not decisive():
		var go:bool=n>=need and mine>=theirs*float(bot.cfg.margin)*float(bot.cfg.night.margin) and now-since>60.
		return told(go,["go" if go else "dark",n,need,mine,theirs])
	# late in the match only everything at once breaks a defended base
	var capped=full and view.purse.supply()>=view.purse.cap()
	if decisive():
		var go:bool=n>=8 and (capped or n>=int(bot.cfg.wave_max) or mine>theirs*1.5 or (full and now-since>120.))
		return told(go,["go" if go else "all_in",n,8,mine,theirs])
	# the defender fights at home with his reinforcements: go only when clearly stronger, or with no room to grow
	if n>=need and mine>=theirs*float(bot.cfg.margin): return told(true,["go",n,need,mine,theirs])
	var go:bool=n>=8 and (full or now-since>180.) and mine>=theirs*.8
	return told(go,["go" if go else ("few" if n<need else "weak"),n,need,mine,theirs,float(bot.cfg.margin)])

# Night, and the news from the enemy's side is old.
func blind_night()->bool:
	if not bot.cfg.has("night") or view.daylight()>=.5: return false
	return not scouted.values().any(func(t): return view.now()-t<float(bot.cfg.night.news))

# The starts of the rivals, the nearest first; of two equally far the one met first going round from the own
# front. In the order of the map every side of a free-for-all went to look at, and to raid, the first seat.
func rivals()->Array:
	var hq=view.home()
	var front:Vector2=hq.get_meta("front")
	var key=func(q): return Vector2(roundf(hq.at.distance_to(q.pos)/10.),front.angle_to(q.pos-hq.at)*sim.works.build.hand(bot.team))
	var out=view.starts()
	out.sort_custom(func(a,b): return key.call(a)<key.call(b))
	return out

# ---------- the wave ----------
func target()->Vector2:
	var hq=view.home()
	var best=INF
	var pick=Vector2.INF
	# the nearest headquarters wins the match: the marked starts of those still playing
	var starts=rivals()
	for s in starts:
		var d=s.pos.distance_to(hq.at)
		# of several rivals the weaker is worth a longer road: what was seen of each
		if bot.cfg.smart and starts.size()>1:
			var strength=0.
			for g in view.ghosts.values(): if g.kind=="tank" and g.team==s.team: strength+=g.value
			d*=1.+minf(1.,strength/200.)*.5
			if s.team==aim: d*=.8          # a choice made is not thrown away for a small difference
		if d<best:
			best=d
			pick=s.pos
			chosen=s.team
	aim=chosen
	return pick

func attack():
	var out=view.of("tank").filter(func(u): return wave.has(u.id))
	var p=target()
	if not p.is_finite() or out.is_empty() or (bot.cfg.smart and not decisive() and out.size()<maxi(2,int(bot.plan("wave")*.3)) and view.now()-since>20.):
		finish_wave("no_target" if not p.is_finite() else ("lost" if out.is_empty() else "thin"))
		return
	# reinforcements leave in a bunch, not one by one
	# in the decisive push nobody stands about: an idle crowd left by the way would block the others for good
	var waiting=tanks().filter(func(u): return not wave.has(u.id) and (u.pos().distance_to(gather_point())<25. or decisive() and u.order.type=="idle"))
	if waiting.size()>=(4 if bot.cfg.smart else 99):
		for u in waiting: wave[u.id]=true
		followed.append([snappedf(view.now(),.1),waiting.size()])
		out.append_array(waiting)
	var foes=view.foe_tanks()
	if finish_off(out,foes): return
	# at the enemy's base there is no turning back
	if bot.cfg.retreat>0. and foes and not at_their_base() and not decisive():
		var front=out[0]
		var close=INF
		for u in out:
			for f in foes:
				var d=u.pos().distance_squared_to(f.pos())
				if d<close:
					close=d
					front=u
		if close<28.*28.:
			var here=front.pos()
			var ours=out.filter(func(u): return u.pos().distance_to(here)<36.)
			var them=foes.filter(func(u): return u.pos().distance_to(here)<36.)
			if power(ours)<power(them)*float(bot.cfg.retreat):
				finish_wave("stronger")
				return
	if push_through(out,p): return
	if bot.cfg.smart and not decisive() and formation(out,p): return
	if by_other_road(out,p): return
	var list=astray(out.filter(func(u): return not aside(u)),p,9.,WALLS+3.)
	if list: drive(list,"attack_move",p)

# ---------- the other road ----------
# Late in a match of many two neighbours send their machines at each other along one and the same road, as many each: the
# packs meet halfway, and for ten minutes nobody sees the walls of anybody. A pack that knows of a crowd on the short
# road takes the other one, when there is one not much longer.
const ASIDE=30.           # metres between the middle of one road and the other road
const LONGER=1.4
const FRESH=40.           # seconds the news of a tank on a road is good for
const CROWDED=60.         # what has to stand there: some five light tanks
func by_other_road(out:Array,p:Vector2)->bool:
	if not decisive() or not bot.cfg.get("other_road",false) or view.starts().size()<2: return false
	for id in routed.keys(): if not wave.has(id): routed.erase(id)
	var new_=out.filter(func(u): return not routed.has(u.id) or routed[u.id][0]!=aim)
	if new_.is_empty(): return false
	# one choice for a pack, made at home; who is under way already goes on
	var g=gather_point()
	var pack=new_.filter(func(u): return u.pos().distance_to(g)<40.)
	var via=other_road(view.home().at,p) if pack else Vector2.INF
	if via.is_finite() and not drive(pack,"move",via): return false
	for u in new_: routed[u.id]=[aim,via if u in pack else Vector2.INF]
	if not via.is_finite(): return false
	bot.order(pack,{"type":"attack_move","point":sim.field.settle(p,2.5)},true)
	detours+=1
	return true
# Still on its way round.
func aside(u)->bool: return routed.has(u.id) and routed[u.id][1].is_finite() and u.order.type=="move"

# The middle of the other road, INF when the short one is free, the other is no better or there is none.
func other_road(a:Vector2,b:Vector2)->Vector2:
	var two=roads(a,b)
	if two[1].is_empty(): return Vector2.INF
	var here=crowd(two[0])
	return middle(two[1]) if here>=CROWDED and crowd(two[1])<here*.6 else Vector2.INF

# The strength of the enemies seen lately on the middle half of a road.
func crowd(line:Array)->float:
	var part=line.slice(line.size()/4,line.size()*3/4)
	var sum=0.
	for g in view.ghosts.values():
		if g.kind=="tank" and view.now()-g.time<FRESH and part.any(func(q): return q.distance_to(g.pos)<ASIDE): sum+=g.value
	return sum

# The short road and the one that is left when the middle of it is shut, a point every eight metres; [] for none.
func roads(a:Vector2,b:Vector2)->Array:
	var key=[a,b]
	if lines_.has(key): return lines_[key]
	var from=a+a.direction_to(b)*14.
	var to=b+b.direction_to(a)*14.
	var one=beads(sim.field.route(from,to))
	var two=[]
	if one:
		var wall=[]
		var r=int(ASIDE*.5)
		for x in range(-r,r+1):
			for y in range(-r,r+1): if x*x+y*y<=r*r: wall.append(middle(one)+Vector2(x,y)*2.)
		two=beads(sim.field.route(from,to,wall))
		if two and (two[-1].distance_to(b)>40. or two.size()>one.size()*LONGER): two=[]
	lines_[key]=[one,two]
	return lines_[key]
func beads(line:PackedVector2Array)->Array:
	var out=[]
	var run=8.
	for i in line.size():
		if i: run+=line[i-1].distance_to(line[i])
		if run<8.: continue
		run=0.
		out.append(line[i])
	return out
func middle(line:Array)->Vector2: return line[line.size()/2]

# The headquarters is in sight and nobody guards it: all guns on it.
func finish_off(out:Array,foes:Array)->bool:
	for u in view.seen:
		if not u.building() or u.kind!="hq": continue
		var close=out.filter(func(v): return v.pos().distance_to(u.at)<50.)
		var near=close.filter(func(v): return not (v.order.type=="attack" and v.order.target==u))
		if near.is_empty(): return false
		# guards are dealt with first only while they are clearly stronger and the walls still whole
		var guards=foes.filter(func(f): return f.pos().distance_to(u.at)<30.)
		if not decisive() and power(close)<power(guards)*(.4 if bot.cfg.smart else 1.2) and u.hp_left>u.full*.5: return false
		return not bot.order(near,{"type":"attack","target":u}).done.is_empty()
	return false

# At the enemy's base with the headquarters still out of sight: past the guards, to the walls.
func push_through(out:Array,p:Vector2)->bool:
	if view.seen.any(func(u): return u.building() and u.kind=="hq" and u.at.distance_to(p)<8.): return false
	var close=out.filter(func(u): return u.pos().distance_to(p)<65.)
	if close.size()<(1 if decisive() else maxi(3,int(out.size()*.4))): return false
	var spot=p.move_toward(view.home().at,WALLS)
	var list=close.filter(func(u): return not (u.order.type=="move" and u.order.click.distance_to(spot)<9.) and u.pos().distance_to(spot)>12.)
	return drive(list,"move",spot)

# Short guns lead, long ones keep behind, the medic stays with the heaviest.
func formation(out:Array,p:Vector2)->bool:
	var back=[]
	var medics=[]
	var front=[]
	for u in out:
		if u.body.turret_type=="railgun": back.append(u)
		elif u.body.turret_type=="isida": medics.append(u)
		else: front.append(u)
	if front.is_empty(): return false
	var list=astray(front,p,9.,WALLS+3.)
	if list: return drive(list,"attack_move",p)
	front.sort_custom(func(a,b): return a.max_hp()>b.max_hp())
	var lead=Vector2.ZERO
	for u in front: lead+=u.pos()
	lead/=front.size()
	var behind=lead.move_toward(gather_point(),10.)
	if p.distance_to(lead)<30.: behind=p.move_toward(lead,17.)
	list=astray(back,behind,13.)
	if list: return drive(list,"attack_move",behind)
	var heavy:Vector2=front[0].pos()
	list=astray(medics,heavy,12.)
	if list: return drive(list,"attack_move",heavy)
	return false

func finish_wave(why:=""):
	bot.tell("back",[why])
	var out=view.of("tank").filter(func(u): return wave.has(u.id))
	wave.clear()
	state="back"
	since=view.now()
	next_wave=view.now()+float(bot.cfg.rest)
	bot.grow+=int(bot.cfg.wave_step)
	drive(out,"move",gather_point())

func fall_back():
	var g=gather_point()
	var far=tanks().filter(func(u): return u.pos().distance_to(g)>25.)
	if far.is_empty() or view.now()-since>30.:
		state="hold"
		return
	var idle=far.filter(func(u): return u.order.type=="idle")
	if idle: drive(idle,"move",g)

# ---------- eyes ----------
func scouting()->bool:
	if not bot.cfg.smart: return false
	var mine=view.of("tank")
	var unit=null
	for u in mine: if u.id==scout: unit=u
	var starts=rivals()
	if unit!=null:
		for s in starts:
			# near enough to have looked
			if unit.pos().distance_to(s.pos)<30. or view.in_sight(s.pos):
				if view.now()-scouted.get(s.team,-99.)>20.:
					scouted[s.team]=view.now()
					scout=-1
					bot.tell("scout",["seen",s.team])
					return drive([unit],"move",gather_point())
		if unit.order.type=="idle": scout=-1
		return false
	scout=-1
	if view.now()<60. or starts.is_empty() or mine.size()<1: return false
	var old=starts.filter(func(s): return view.now()-maxf(scouted.get(s.team,-999.),sent.get(s.team,-999.))>(float(bot.cfg.night.news) if view.daylight()<.5 else 150.))
	if old.is_empty(): return false
	var fast=mine.filter(func(u): return not grab.has(u.id) and u.body.hull_type in ["wasp","hornet"] and u.body.turret_type!="railgun")
	if fast.is_empty(): return false
	var s=old[0]
	if drive([fast[0]],"move",s.pos.move_toward(view.home().at,20.)):
		scout=fast[0].id
		bot.tell("scout",["go",s.team])
		# if it dies on the way another is not fed at once
		sent[s.team]=view.now()-30.
		return true
	return false

# A pair of fast machines goes for the harvesters.
func raid()->bool:
	if not bot.cfg.smart: return false
	for id in raiders.keys():
		var alive=view.of("tank").filter(func(u): return u.id==id)
		if alive.is_empty(): raiders.erase(id)
		elif view.now()>raiders[id]:
			raiders.erase(id)
			return drive(alive,"move",gather_point())
	if view.now()<next_raid or raiders: return false
	var fast=tanks().filter(func(u): return u.body.hull_type in ["wasp","hornet"])
	if fast.size()<2 or tanks().size()<bot.plan("wave")*.6+2: return false
	var p=Vector2.INF
	for g in view.ghosts.values():
		if g.kind=="harvester" and view.now()-g.time<40.: p=g.pos
	if not p.is_finite():
		var starts=rivals()
		if starts.is_empty(): return false
		# ore near the enemy start: where harvesters go
		var best=INF
		for d in sim.works.deposits.list:
			# the places of the ore are on the map; what is left in them is not looked up
			if d.endless or d.at.distance_to(starts[0].pos)<22.: continue
			var w=d.at.distance_to(starts[0].pos)
			if w<best:
				best=w
				p=d.at+d.at.direction_to(view.home().at)*(d.r+5.)
	if not p.is_finite(): return false
	var pair=[fast[0],fast[1]]
	# behind the woods, when that shows them to fewer eyes
	var via=bot.cover.round_(pair[0].pos(),p)
	if via==null: return false
	next_raid=view.now()+110.
	bot.tell("raid",[p])
	if via.is_finite() and drive(pair,"move",via):
		bot.order(pair,{"type":"attack_move","point":sim.field.settle(p,2.5)},true)
		rounds+=1
		for u in pair: raiders[u.id]=view.now()+65.
		return true
	if drive(pair,"attack_move",p):
		for u in pair: raiders[u.id]=view.now()+45.
		return true
	return false
