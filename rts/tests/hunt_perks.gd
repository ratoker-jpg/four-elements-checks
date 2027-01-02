extends "res://rts/tests/economy_test.gd"
# "The text promises one thing, the game does another": every perk, pair half and percent under the rules S, one by one.
# The same scene twice, without it and with it, the condition of the promise met, and the effect itself measured.
#   godot --headless --path . --script rts/tests/hunt_perks.gd -- <part | id>[,...]
# Parts: guns1 guns2 guns3 hulls1 hulls2 pairs (no argument: all of them).
# A line: "  id | what is promised [what is measured] | expected | without | with | verdict". Expected: "x0.70" the number
# with is so many times the number without; "=5" the number with; "-10" so much less than without; "less", "more".
# SUSPECT: off by more than 15 %, or by more than a third of the promised change. NOEFFECT: with is what without was.
const RulesMode=preload("res://rts/rules_mode.gd")
const Senses=preload("res://rts/senses.gd")
const Study=preload("res://rts/ui/study.gd")

const GROUPS={"guns1":["smoky","railgun","isida","freeze"],"guns2":["shotgun","vulcan","flamethrower"],"guns3":["thunder","twins","ricochet"],
	"hulls1":["wasp","hornet","hunter","viking"],"hulls2":["titan","mammoth","dictator"],
	"pairs":["factory","turret","outpost","radar","separator","laboratory","harvester","builder","reactor","shield"]}
# the half that stands under a percent in both scenes, and the tank that carries it: [half, hull, gun]
const OWNERS={"smoky":["smoky_reload","hunter","smoky"],"railgun":["railgun_whole","hunter","railgun"],"isida":["isida_vampire","viking","isida"],
	"wasp":["wasp_steady","wasp","twins"],"viking":["viking_close","viking","twins"],"titan":["titan_return","titan","twins"],
	"freeze":["freeze_deep","hunter","freeze"],"shotgun":["shotgun_clip","hunter","shotgun"],"vulcan":["vulcan_cool","mammoth","vulcan"],
	"hornet":["hornet_rover","hornet","twins"],"hunter":["hunter_aim","hunter","twins"],"mammoth":["mammoth_march","mammoth","twins"],
	"flamethrower":["flamethrower_soot","viking","flamethrower"],"thunder":["thunder_wide","titan","thunder"],"dictator":["dictator_tower","dictator","twins"],
	"twins":["twins_spin","viking","twins"],"ricochet":["ricochet_next","hunter","ricochet"]}
const FAR={"smoky":6.,"railgun":12.,"isida":6.,"freeze":5.,"shotgun":5.,"vulcan":8.,"flamethrower":6.,"thunder":12.,"twins":8.,"ricochet":10.}
const STREAMS=["flamethrower","freeze","isida"]
const WHATS=["damage","reload","refill","recharge","turret","deep","wide","cooling","longburn","quickburn","medic","vampire","hp","speed","turn","grip"]

var tech
var hits=[]          # [victim unit, crew that dealt it (or null), how much, clock]
var out={}           # the measures of the scene at hand: label -> [value, kind, expected]

func go():
	RulesMode.use("s")
	await stage()
	var args=OS.get_cmdline_user_args()
	var asked=[]
	if args.size()>0 and args[0]!="": asked=Array(args[0].split(","))
	fresh()
	find_arena()
	var list=[]
	for id in tech.book:
		var it=tech.book[id]
		if it.kind in ["perk","pair","percent"]: list.append(it.duplicate(true))
	await close()
	var count={"perk":0,"pair":0,"percent":0}
	for it in list:
		count[it.kind]+=1
		var covered=has_method("c_"+it.id)
		if it.kind=="percent": covered=WHATS.has(what_of(it)) and OWNERS.has(it.of)
		if not covered: print("  NOCHECK ",it.id," (",it.kind,"): no behaviour check")
		if group_of(it.of)=="": print("  NOPART ",it.id,": in no part")
	print("  book of the rules S: ",count.perk," perk halves, ",count.pair," pair halves, ",count.percent," percents")
	print("  id | what is promised [measured] | expected | without | with | verdict")
	for it in list:
		if not asked.is_empty() and not it.id in asked and not group_of(it.of) in asked: continue
		if it.kind!="percent" and not has_method("c_"+it.id): continue
		var started=Time.get_ticks_msec()
		var got=[]
		for on in [false,true]:
			fresh()
			out={}
			if it.kind=="percent": percent(on,it)
			else: call("c_"+it.id,on)
			got.append(out.duplicate(true))
			await close()
		report(it,got[0],got[1])
		var took=(Time.get_ticks_msec()-started)/1000.
		if took>20.: print("  # ",it.id," took ",snappedf(took,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

func group_of(owner_:String)->String:
	for g in GROUPS: if owner_ in GROUPS[g]: return g
	return ""
func what_of(it)->String: return str(it.id).get_slice("_plus_",1)

func report(it,off,on):
	var words=Study.what(it)
	if words=="": words=str(it.gives)
	if on.is_empty() or off.is_empty():
		failed+=1
		print("  ",it.id," | ",words," | ERROR: the scene gave no measures (see the script error above)")
		return
	for label in on:
		if not off.has(label):
			failed+=1
			print("  ",it.id," | ",words," [",label,"] | ERROR: no measure without it")
			continue
		var a=float(off[label][0])
		var b=float(on[label][0])
		var kind=str(on[label][1])
		var want=float(on[label][2])
		var shown={"x":"x%.3f"%want,"v":"=%.3f"%want,"d":"-%.3f"%want,"less":"less","more":"more","under":"<%.3f"%want}[kind]
		var said=verdict(kind,want,a,b)
		if said=="OK": passed+=1
		else: failed+=1
		print("  %s | %s [%s] | %s | %.3f | %.3f | %s"%[it.id,words,label,shown,a,b,said])

func verdict(kind:String,want:float,a:float,b:float)->String:
	var same=absf(a-b)<=.005*maxf(maxf(absf(a),absf(b)),.000001)
	match kind:
		"x":
			if same and absf(want-1.)>.001: return "NOEFFECT"
			if absf(a)<.000001: return "OK" if same else "SUSPECT"
			var g=b/a
			if absf(g-want)/maxf(absf(want),.000001)>.15: return "SUSPECT"
			if absf(want-1.)>.001 and absf(g-want)>.35*absf(want-1.): return "SUSPECT"
			return "OK"
		"v":
			var near=absf(b-want)<=maxf(.15*absf(want),.000001)
			if near: return "OK"
			return "NOEFFECT" if same else "SUSPECT"
		"d":
			if same and absf(want)>.001: return "NOEFFECT"
			return "OK" if absf((a-b)-want)<=maxf(.15*absf(want),.5) else "SUSPECT"
		"less":
			if same: return "NOEFFECT"
			return "OK" if b<a else "SUSPECT"
		"more":
			if same: return "NOEFFECT"
			return "OK" if b>a else "SUSPECT"
		"under":
			if same: return "NOEFFECT"
			return "OK" if b<want else "SUSPECT"
	return "SUSPECT"

# ---------- helpers ----------
func note_(label:String,value:float,kind:String,want:float): out[label]=[value,kind,want]

func fresh():
	open("bare")
	tech=works.tech
	tech.free=false          # bare ground, but with the laboratory of a real match
	sim.drones.on=false
	hits=[]
	sim.wounded.connect(func(v,by,taken,_left): hits.append([v,by,taken,sim.clock]))

func gives(id:String)->Dictionary: return tech.book[id].gives
func learn(on:bool,id:String,team:=0):
	if on: tech.learn(team,id)

func unit(team:int,at:Vector2,hull:String,gun:String,level:=1,tough:=true): return tank(team,at,gun,hull,level,tough)
func hold(u): issue([u],{"type":"hold"},false,u.team)
func mute(u): u.body.cooldown=1.e9
func kill(u):
	if u.body.alive: sim.fight.damage(u.body,1.e9,null)
func move_to(u,p:Vector2):
	u.m.p=p
	u.anchor=p
	u.m.stake=p
	sim.fleet.place(u.m)

# The game runs: `before` each step, `after` it; `after` answering true ends it. Returns the seconds gone.
func loop(seconds:float,before:=Callable(),after:=Callable(),dt:=DT)->float:
	var t=0.
	while t<seconds-.000001:
		if before.is_valid(): before.call()
		sim.step(dt)
		t+=dt
		if after.is_valid():
			var stop=after.call()
			if stop is bool and stop: break
	return t

func harm(by,on_,from:=0)->float:
	var sum=0.
	for i in range(from,hits.size()):
		var h=hits[i]
		if h[0]==on_ and (by==null or h[1]==by.c): sum+=h[2]
	return sum
func blows(by,on_,from:=0)->Array:
	var list=[]
	for i in range(from,hits.size()):
		var h=hits[i]
		if h[0]==on_ and (by==null or h[1]==by.c): list.append(float(h[2]))
	return list
static func mean(list:Array)->float:
	if list.is_empty(): return 0.
	var sum=0.
	for v in list: sum+=float(v)
	return sum/list.size()

# A gun of team 0 (with whatever it has studied) and a mute tank of team 1 in front of it, both holding.
func duel(gun:String,far:float,hull:="hunter",foe_hull:="hunter")->Array:
	var me=unit(0,arena+Vector2(-far*.5,0),hull,gun)
	var foe=unit(1,me.m.p+Vector2(far,0),foe_hull,"smoky")
	hold(me)
	hold(foe)
	mute(foe)
	return [me,foe]
# A tank of team 0 (the one with the half) that does not shoot, and one of team 1 that shoots at it.
func shot_at(hull:String,far:float,gun:="smoky",owner_gun:="smoky")->Array:
	var me=unit(0,arena+Vector2(-far*.5,0),hull,owner_gun)
	var foe=unit(1,me.m.p+Vector2(far,0),"hunter",gun)
	hold(me)
	hold(foe)
	mute(me)
	return [me,foe]
func feed(me,foe)->Callable:
	var step_=func():
		mute(foe)
		me.body.reserve=1.
		me.body.empty_lock=false
		me.c.committed=true
	return step_

# The seconds at which a gun fired, over `seconds` of play.
func shot_times(me,seconds:float,before:Callable,dt:=DT)->Array:
	var times=[]
	var last=[me.c.shots]
	var t=[0.]
	var after=func():
		t[0]+=dt
		if me.c.shots>last[0]:
			times.append(t[0])
			last[0]=me.c.shots
	loop(seconds,before,after,dt)
	return times
static func gaps(times:Array)->Array:
	var list=[]
	for i in range(1,times.size()): list.append(times[i]-times[i-1])
	return list

# A straight drive: peak speed, seconds to half and to nearly full of `full`, the quickest turn of the hull.
func drive(u,to:Vector2,seconds:float,full:float)->Dictionary:
	var box={"peak":0.,"half":-1.,"full":-1.,"turn":0.,"t":0.}
	issue([u],{"type":"move","point":to},false,u.team)
	var after=func():
		box.t+=DT
		var v:float=u.body.speed if u.body is Tank else u.m.v.length()
		box.peak=maxf(box.peak,v)
		if u.body is Tank: box.turn=maxf(box.turn,absf(u.body.yaw_rate))
		if box.half<0. and v>=full*.5: box.half=box.t
		if box.full<0. and v>=full*.98: box.full=box.t
	loop(seconds,Callable(),after)
	return box
func run_peak(hull:String,gun:="smoky")->Dictionary:
	var u=unit(0,arena+Vector2(-16,0),hull,gun)
	mute(u)
	var full:float=Tank.cfg.hulls[hull]["1"].maxSpeed
	return drive(u,arena+Vector2(18,0),6.,full)

# A blow through the middle of a hull from its side: no torque, only a shove.
func shove(u,strength:float):
	var t=u.body
	var point:Vector3=t.visual.global_position+t.visual.global_basis.y.normalized()*float(.5*t.height+Tank.cfg.origin_offset)
	t.impulse(point,t.global_basis.x.normalized()*strength)
# A blow at the nose from the side: it turns the hull.
func twist(u,strength:float):
	var t=u.body
	var point:Vector3=t.visual.global_position+t.visual.global_basis.y.normalized()*float(.5*t.height+Tank.cfg.origin_offset)
	t.impulse(point-t.global_basis.z.normalized()*t.length_z,t.global_basis.x.normalized()*strength)

# Damage until it dies: its strength as the fight counts it.
func strength_of_hull(u)->float:
	var n=0
	while u.body.alive and n<4000:
		sim.fight.damage(u.body,1.,null)
		n+=1
	return float(n)

# ---------- Гвоздь ----------
func c_smoky_crit(on:bool):
	var q=gives("smoky_crit")
	learn(on,"smoky_crit")
	var d=duel("smoky",6.)
	var me=d[0]
	var foe=d[1]
	var before=func(): mute(foe)
	loop(300.,before)
	var list=blows(me,foe)
	var top:float=me.body.stats.damage_max*1.02
	var crits=list.filter(func(v): return v>top)
	var usual=list.filter(func(v): return v<=top)
	var share=float(crits.size())/maxf(1.,list.size())
	print("  # smoky_crit: ",list.size()," shots at 6 m")
	note_("share of heavy blows at 6 m",share,"v",float(q.chance) if on else 0.)
	note_("heavy blow, times the usual",mean(crits)/maxf(.001,mean(usual)),"v",float(q.damage) if on else 0.)
	move_to(foe,me.m.p+Vector2(19,0))
	var from=hits.size()
	loop(150.,before)
	var far_max=0.
	for v in blows(me,foe,from): far_max=maxf(far_max,v)
	# without the perk there is no heavy blow at all: 0
	note_("heaviest blow from 19 m, share of a heavy blow at 6 m (weaker from afar)",far_max/mean(crits) if not crits.is_empty() else 0.,"under",.95)

func c_smoky_reload(on:bool):
	var q=gives("smoky_reload")
	learn(on,"smoky_reload")
	var d=duel("smoky",6.)
	var foe=d[1]
	var times=shot_times(d[0],60.,func(): mute(foe))
	note_("seconds between shots",mean(gaps(times)),"x",1.+float(q.reload))

# ---------- Рельса ----------
func c_railgun_quick(on:bool):
	var q=gives("railgun_quick")
	learn(on,"railgun_quick")
	var d=duel("railgun",12.)
	var me=d[0]
	var foe=d[1]
	var box={"t":0.,"from":-1.,"shots":me.c.shots}
	var waits=[]
	var after=func():
		box.t+=DT
		if me.body.charge>=0. and box.from<0.: box.from=box.t-DT
		if me.c.shots>box.shots:
			box.shots=me.c.shots
			if box.from>=0.: waits.append(box.t-box.from)
			box.from=-1.
	loop(50.,func(): mute(foe),after)
	note_("seconds from the start of the charge to the shot",mean(waits),"x",1.+float(q.charge))

func c_railgun_whole(on:bool):
	var q=gives("railgun_whole")
	learn(on,"railgun_whole")
	var d=duel("railgun",12.)
	var me=d[0]
	var foe=d[1]
	var whole=func():
		mute(foe)
		foe.body.hp=foe.body.max_hp
	loop(40.,whole)
	var a=blows(me,foe)
	note_("harm of a shot, target whole",mean(a),"x",1.+float(q.damage))
	var from=hits.size()
	var scratched=func():
		mute(foe)
		foe.body.hp=foe.body.max_hp-500.
	loop(40.,scratched)
	note_("harm of a shot, target damaged",mean(blows(me,foe,from)),"x",1.)

# ---------- Тесла ----------
func c_isida_revive(on:bool):
	var q=gives("isida_revive")
	learn(on,"isida_revive")
	var me=unit(0,arena,"viking","isida")
	var pal=unit(0,arena+Vector2(0,6),"hunter","smoky",1,false)
	var foe=unit(1,arena+Vector2(28,0),"hunter","smoky")
	hold(me)
	hold(pal)
	hold(foe)
	var old=pal.id
	sim.fight.damage(pal.body,1.e6,foe.c)
	var seen={"n":0,"share":0.}
	var after=func():
		if seen.n>0: return false
		for u in of("tank"):
			if u!=me and u.id!=old and u.body.alive:
				seen.n+=1
				seen.share=u.body.hp/u.body.max_hp
		return seen.n>0
	loop(10.,func(): mute(foe),after)
	note_("tanks that get up again",float(seen.n),"v",1. if on else 0.)
	note_("share of strength it gets up with",seen.share,"v",float(q.hp) if on else 0.)

func c_isida_vampire(on:bool):
	var q=gives("isida_vampire")
	learn(on,"isida_vampire")
	var d=duel("isida",6.,"viking")
	var me=d[0]
	var foe=d[1]
	var box={"healed":0.}
	var before=func():
		mute(foe)
		me.body.reserve=1.
		me.body.empty_lock=false
		me.c.committed=true
		me.body.hp=me.body.max_hp*.5
	var after=func(): box.healed+=me.body.hp-me.body.max_hp*.5
	loop(6.,before,after)
	var dealt=harm(me,foe)
	note_("mends itself, share of the harm it does",box.healed/maxf(.001,dealt),"v",float(q.heal) if on else .39)

# ---------- Стужа ----------
func c_freeze_brittle(on:bool):
	var q=gives("freeze_brittle")
	learn(on,"freeze_brittle")
	var d=duel("freeze",5.)
	var me=d[0]
	var foe=d[1]
	var other=unit(0,me.m.p+Vector2(0,7),"hunter","smoky")
	hold(other)
	var quiet=func():
		mute(foe)
		mute(other)
		me.body.reserve=1.
		me.body.empty_lock=false
		me.c.committed=true
	loop(6.,quiet)
	other.body.cooldown=0.
	var from=hits.size()
	var frozen=func():
		mute(foe)
		me.body.reserve=1.
		me.body.empty_lock=false
		me.c.committed=true
	loop(30.,frozen)
	note_("harm of another tank's shot on the frozen one",mean(blows(other,foe,from)),"x",1.+float(q.damage))
	note_("harm of the Freeze itself on the frozen one, 30 s",harm(me,foe,from),"x",1.+float(q.damage))

func c_freeze_deep(on:bool):
	var q=gives("freeze_deep")
	learn(on,"freeze_deep")
	var d=duel("freeze",5.)
	var me=d[0]
	var foe=d[1]
	loop(6.,feed(me,foe))
	var cold=-foe.body.heat
	kill(me)
	var seconds=loop(20.,func(): mute(foe),func(): return foe.body.heat>=0.)
	print("  # freeze_deep: thawing from ",snappedf(cold,.01))
	note_("seconds to thaw",seconds,"x",1./(1.-float(q.thaw)))

# ---------- Картечь ----------
func c_shotgun_last(on:bool):
	var q=gives("shotgun_last")
	learn(on,"shotgun_last")
	var d=duel("shotgun",5.)
	var me=d[0]
	var foe=d[1]
	var last=[]
	var earlier=[]
	var watch=func(v,by,taken,_left):
		if by==me.c and v==foe:
			if me.body.shells==0: last.append(taken)
			else: earlier.append(taken)
	sim.wounded.connect(watch)
	loop(60.,func(): mute(foe))
	note_("harm of the last shot of a clip",mean(last),"x",1.+float(q.damage))
	note_("harm of the other shots",mean(earlier),"x",1.)

func c_shotgun_clip(on:bool):
	var q=gives("shotgun_clip")
	learn(on,"shotgun_clip")
	var d=duel("shotgun",5.)
	var me=d[0]
	var foe=d[1]
	var box={"t":0.,"from":-1.}
	var waits=[]
	var after=func():
		box.t+=DT
		if me.body.shells==0 and box.from<0.: box.from=box.t
		if me.body.shells>0 and box.from>=0.:
			waits.append(box.t-box.from)
			box.from=-1.
	loop(60.,func(): mute(foe),after)
	note_("seconds to fill an empty clip",mean(waits),"x",1.+float(q.charge))

# ---------- Шквал ----------
func c_vulcan_fury(on:bool):
	var q=gives("vulcan_fury")
	learn(on,"vulcan_fury")
	var d=duel("vulcan",8.,"mammoth")
	var me=d[0]
	var foe=d[1]
	var hot=[]
	var cold=[]
	var watch=func(v,by,taken,_left):
		if by==me.c and v==foe:
			if me.body.heat>.05: hot.append(taken)
			elif me.body.heat<=0. and me.body.spin>.99: cold.append(taken)
	sim.wounded.connect(watch)
	loop(25.,func(): mute(foe))
	print("  # vulcan_fury: ",hot.size()," hits overheated, ",cold.size()," cool")
	note_("harm of a hit while overheated",mean(hot),"x",1.+float(q.damage))
	note_("harm of a hit while cool",mean(cold),"x",1.)

func pour_time(me,foe)->float:
	var box={"t":0.,"first":-1.,"hot":-1.,"shots":me.c.shots}
	var after=func():
		box.t+=DT
		if box.first<0. and me.c.shots>box.shots: box.first=box.t
		if box.hot<0. and me.body.heat>0.: box.hot=box.t
		return box.hot>=0.
	loop(30.,func(): mute(foe),after)
	return box.hot-box.first if box.hot>=0. and box.first>=0. else 0.

func c_vulcan_cool(on:bool):
	var q=gives("vulcan_cool")
	learn(on,"vulcan_cool")
	var d=duel("vulcan",8.,"mammoth")
	note_("seconds of fire before it overheats",pour_time(d[0],d[1]),"x",1.+float(q.time))

# ---------- Пламя ----------
func c_flamethrower_soot(on:bool):
	var q=gives("flamethrower_soot")
	learn(on,"flamethrower_soot")
	var d=duel("flamethrower",6.,"viking","viking")
	var me=d[0]
	var foe=d[1]
	var medic=unit(1,foe.m.p+Vector2(3,0),"viking","isida")
	hold(medic)
	var box={"healed":0.,"set":0.,"n":0}
	var before=func():
		mute(foe)
		me.body.reserve=1.
		me.body.empty_lock=false
		me.c.committed=true
		medic.body.reserve=1.
		medic.body.empty_lock=false
		medic.c.committed=true
		foe.body.hp=foe.body.max_hp*.5
		box.set=foe.body.hp
		box.n=hits.size()
	loop(2.,before)
	box.healed=0.
	var after=func(): box.healed+=foe.body.hp-box.set+harm(null,foe,box.n)
	loop(4.,before,after)
	note_("Tesla mends a burning tank, a second",box.healed/4.,"x",1.+float(q.heal))

func c_flamethrower_scorch(on:bool):
	var q=gives("flamethrower_scorch")
	learn(on,"flamethrower_scorch")
	Senses.headless(sim)
	var d=duel("flamethrower",8.,"viking","viking")
	var me=d[0]
	var foe=d[1]
	var land=sim.territory
	land.add("painted",1,[Vector2i((foe.m.p/LandMap.CELL).floor())],6.,true)
	var seen={"burnt":0}
	loop(2.,feed(me,foe),func(): seen.burnt=maxi(seen.burnt,land.scorched.size()))
	kill(me)
	kill(foe)
	var seconds=loop(60.,Callable(),func(): return land.scorched.is_empty())
	note_("cells of enemy ground set burning",float(seen.burnt),"more" if on else "x",0. if on else 1.)
	note_("seconds the ground stays burnt out",seconds if seen.burnt>0 else 0.,"v",float(q.time) if on else 0.)

# ---------- Фугас ----------
func burst_of(id:String,on:bool):
	var q=gives(id)
	learn(on,id)
	var d=duel("thunder",14.,"titan","viking")
	var me=d[0]
	var foe=d[1]
	loop(30.,func(): mute(foe))
	note_("harm of a direct hit",mean(blows(me,foe)),"x",1.+float(q.damage))
	var near=unit(1,foe.m.p+Vector2(0,12),"viking","smoky")
	var low=0.
	var high=15.
	for i in 12:
		var r=(low+high)*.5
		move_to(near,foe.m.p+Vector2(0,r))
		var hp:float=near.body.hp
		sim.fight.splash(me.c,sim.fight.body(foe.body),foe.body,me.body.damage)
		if near.body.hp<hp-.001: low=r
		else: high=r
	note_("how far the blast reaches a neighbour, m",low,"x",1.+float(q.blast))
func c_thunder_wide(on:bool): burst_of("thunder_wide",on)
func c_thunder_narrow(on:bool): burst_of("thunder_narrow",on)

# ---------- Близнецы ----------
func c_twins_spin(on:bool):
	var q=gives("twins_spin")
	learn(on,"twins_spin")
	var d=duel("twins",8.,"viking")
	var me=d[0]
	var foe=d[1]
	loop(6.,func(): mute(foe),Callable(),1./120.)
	var times=shot_times(me,20.,func(): mute(foe),1./120.)
	note_("seconds between balls on one target, spun up",mean(gaps(times)),"x",1.+float(q.reload))

func c_twins_ball(on:bool):
	var q=gives("twins_ball")
	learn(on,"twins_ball")
	var d=duel("twins",8.,"viking")
	var me=d[0]
	var foe=d[1]
	loop(300.,func(): mute(foe))
	var list=blows(me,foe)
	var sorted_=list.duplicate()
	sorted_.sort()
	var middle:float=sorted_[sorted_.size()/2] if not sorted_.is_empty() else 0.
	var big=list.filter(func(v): return v>middle*1.5)
	print("  # twins_ball: ",list.size()," hits")
	note_("share of heavy balls",float(big.size())/maxf(1.,list.size()),"v",float(q.chance) if on else 0.)
	note_("heavy ball, times the usual",mean(big)/maxf(.001,middle),"v",1.+float(q.damage) if on else 0.)

# ---------- Рикошет ----------
func c_ricochet_next(on:bool):
	var q=gives("ricochet_next")
	learn(on,"ricochet_next")
	var d=duel("ricochet",9.)
	var me=d[0]
	var foe=d[1]
	var near=unit(1,foe.m.p+Vector2(0,8),"hunter","smoky")
	hold(near)
	var before=func():
		mute(foe)
		mute(near)
		me.body.energy=me.body.stats.energy_capacity
	for row in [[3.5,1.-float(q.share)],[5.5,1.-float(q.share)],[7.5,0.]]:
		move_to(near,foe.m.p+Vector2(0,row[0]))
		near.m.stake=near.m.p
		loop(1.,before)
		var from=hits.size()
		loop(15.,before)
		note_("neighbour %.1f m off, harm against the target's"%row[0],harm(me,near,from)/maxf(.001,harm(me,foe,from)),"v",float(row[1]) if on else 0.)

func c_ricochet_straight(on:bool):
	var q=gives("ricochet_straight")
	learn(on,"ricochet_straight")
	var d=duel("ricochet",10.)
	var me=d[0]
	var foe=d[1]
	var seen={"left":0}
	var after=func():
		for s in sim.fight.shots:
			if s.c==me.c: seen.left=maxi(seen.left,int(s.left))
	loop(30.,func(): mute(foe),after)
	note_("harm of a ball",mean(blows(me,foe)),"x",1.+float(q.damage))
	note_("bounces off walls a ball has",float(seen.left),"v",0. if on else float(Tank.rules.bounces))

# ---------- Рейдер ----------
func c_wasp_steady(on:bool):
	var q=gives("wasp_steady")
	learn(on,"wasp_steady")
	var u=unit(0,arena,"wasp","smoky")
	loop(.5)
	shove(u,4000.)
	note_("speed a shove gives it",u.body.drift.length(),"x",1.+float(q.shake))
	loop(3.)
	twist(u,1500.)
	note_("spin a blow at the nose gives it",absf(u.body.yaw_kick),"x",1.+float(q.shake))

# How far the side sees: along 32 ways from the tank, the last lit point; the middle one of them.
func sight_of(u)->float:
	var list=[]
	for a in 32:
		var way=Vector2.RIGHT.rotated(a*TAU/32.)
		var last=0.
		var r=1.
		while r<80.:
			if sim.vision.lit(0,u.m.p+way*r)<Senses.PART: break
			last=r
			r+=.5
		list.append(last)
	list.sort()
	return list[int(list.size()*.6)]

func c_wasp_eye(on:bool):
	var q=gives("wasp_eye")
	learn(on,"wasp_eye")
	sim.day.mode="day"
	sim.daylight=1.
	Senses.headless(sim)
	var u=unit(0,arena,"wasp","smoky")
	hold(u)
	loop(2.)
	note_("how far it sees, m",sight_of(u),"x",1.+float(q.sight))

# ---------- Варяг ----------
func c_viking_ram(on:bool):
	var q=gives("viking_ram")
	learn(on,"viking_ram")
	var me=unit(0,arena+Vector2(-6,0),"viking","smoky")
	var foe=unit(1,arena+Vector2(5,0),"viking","smoky")
	hold(foe)
	var before=func():
		mute(me)
		mute(foe)
	loop(30.,before)
	var list=blows(me,foe)
	note_("rams in 30 s",float(list.size()),"more" if on else "x",0. if on else 1.)
	note_("harm of the first ram, an equal hull",list[0] if not list.is_empty() else 0.,"v",float(q.damage) if on else 0.)

func c_viking_close(on:bool):
	var q=gives("viking_close")
	learn(on,"viking_close")
	var d=shot_at("viking",4.5)
	var me=d[0]
	var foe=d[1]
	loop(15.,func(): mute(me))
	note_("harm of a hit from 4.5 m",mean(blows(foe,me)),"x",1.-float(q.armour))
	move_to(foe,me.m.p+Vector2(19,0))
	foe.m.stake=foe.m.p
	loop(2.,func(): mute(me))
	var from=hits.size()
	loop(15.,func(): mute(me))
	note_("harm of a hit from 19 m",mean(blows(foe,me,from)),"x",1.)

# ---------- Цитадель ----------
func c_titan_cover(on:bool):
	var q=gives("titan_cover")
	learn(on,"titan_cover")
	var pal=unit(0,arena+Vector2(-2,0),"hunter","smoky")
	var me=unit(0,pal.m.p+Vector2(-6,4),"titan","smoky")
	var foe=unit(1,pal.m.p+Vector2(9,0),"hunter","smoky")
	hold(pal)
	hold(me)
	hold(foe)
	var before=func():
		mute(pal)
		mute(me)
	loop(30.,before)
	var a=harm(foe,pal)
	var b=harm(foe,me)
	note_("harm of a hit on the neighbour",mean(blows(foe,pal)),"x",1.-float(q.share))
	note_("part of the blow the Citadel takes on itself",b/maxf(.001,a+a*(float(q.share)/(1.-float(q.share)) if on else 0.)),"v",float(q.share) if on else 0.)

func c_titan_return(on:bool):
	var q=gives("titan_return")
	learn(on,"titan_return")
	var d=shot_at("titan",7.)
	var me=d[0]
	var foe=d[1]
	var hp:float=foe.body.hp
	loop(30.,func(): mute(me))
	note_("harm back to the shooter, share of what it dealt",(hp-foe.body.hp)/maxf(.001,harm(foe,me)),"v",float(q.share) if on else 0.)

# ---------- Корсар ----------
func c_hornet_dodge(on:bool):
	var q=gives("hornet_dodge")
	learn(on,"hornet_dodge")
	var me=unit(0,arena,"hornet","smoky")
	var foe=unit(1,arena+Vector2(10,0),"hunter","smoky")
	hold(foe)
	loop(15.,func(): mute(me))
	var still=mean(blows(foe,me))
	var from=hits.size()
	var home:Vector2=me.m.p
	var box={"at":0.,"way":1.}
	var top:float=me.m.top
	var before=func():
		mute(me)
		box.at+=box.way*top*DT
		if absf(box.at)>=4.: box.way=-box.way
		var p=home+Vector2(0,box.at)
		me.m.p=p
		me.anchor=p
		me.m.v=Vector2(0,box.way)*top
		me.body.position=Vector3(p.x,world.map.height_at(p),p.y)
	loop(40.,before)
	note_("harm of a hit, standing",still,"x",1.)
	note_("harm of a hit at full speed",mean(blows(foe,me,from)),"x",1.-float(q.armour))

# A straight of one kind of ground: {"from","way","long"}, empty when the map has none.
func straight(wet:bool)->Dictionary:
	for long in [24,18,14,10,7,5]:
		for x in range(-70,71,2):
			for z in range(-70,71,2):
				var p=Vector2(x,z)
				for way in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
					var fits=true
					for i in long+1:
						var q=p+way*float(i)
						var kind_ok=sim.fleet.water.at(q) if wet else (not sim.fleet.water.at(q) and not sim.fleet.water.paved(q) and world.map.footing(q)=="grass")
						if not kind_ok or sim.field.space(q)<1.8:
							fits=false
							break
					if fits: return {"from":p,"way":way,"long":float(long)}
	return {}

func on_ground(wet:bool,hull:String)->Dictionary:
	var road=straight(wet)
	if road.is_empty(): return {}
	var u=tank(0,road.from,"smoky",hull,1,true)
	mute(u)
	var way:Vector2=road.way
	var from:Vector2=u.m.p
	sim.fleet.place(u.m)
	u.m.dir=way
	sim.fleet.place(u.m)
	var box={"peak":0.,"wade":[]}
	issue([u],{"type":"move","point":from+way*(road.long+4.)})
	var after=func():
		var gone:float=(u.m.p-from).dot(way)
		if gone>1. and gone<road.long:
			box.peak=maxf(box.peak,u.body.speed)
			box.wade.append(u.m.wade)
		return gone>=road.long
	loop(15.,Callable(),after)
	return {"peak":box.peak,"wade":box.wade[-1] if not box.wade.is_empty() else 0.,"long":road.long}

func c_hornet_rover(on:bool):
	var q=gives("hornet_rover")
	learn(on,"hornet_rover")
	var grass=on_ground(false,"hornet")
	if grass.is_empty():
		print("  # hornet_rover: no straight of grass on the map")
	else:
		note_("speed factor on grass",grass.wade,"x",1.+float(q.speed))
		note_("top speed over %d m of grass"%int(grass.long),grass.peak,"x",1.+float(q.speed))
	for u in of("tank"): kill(u)
	loop(.5)
	var water=on_ground(true,"hornet")
	if water.is_empty():
		print("  # hornet_rover: no straight of water on the map")
	else:
		note_("speed factor in water (water does not slow)",water.wade,"v",1. if on else .8)

# ---------- Страж ----------
func c_hunter_aim(on:bool):
	var q=gives("hunter_aim")
	learn(on,"hunter_aim")
	var u=unit(0,arena,"hunter","smoky")
	loop(.5)
	var from:float=u.body.kick_turn
	twist(u,1500.)
	note_("how hard a hit throws the hull off its aim, rad/s",absf(u.body.yaw_kick),"x",1.+float(q.shake))
	loop(3.)
	note_("degrees it is turned by that hit",rad_to_deg(absf(u.body.kick_turn-from)),"less" if on else "x",0. if on else 1.)

func c_hunter_agile(on:bool):
	var q=gives("hunter_agile")
	learn(on,"hunter_agile")
	var u=unit(0,arena+Vector2(-16,0),"hunter","smoky")
	mute(u)
	var full:float=Tank.cfg.hulls.hunter["1"].maxSpeed
	var box=drive(u,arena+Vector2(18,0),2.6,full)
	var k=1./(1.+float(q.turn))
	note_("seconds to half speed",box.half,"x",k)
	note_("seconds to full speed",box.full,"x",k)
	issue([u],{"type":"stop"})
	var seconds=loop(5.,func(): mute(u),func(): return u.body.speed<.05,1./120.)
	note_("seconds to brake",seconds,"x",k)
	loop(1.)
	move_to(u,arena)
	var turn=drive(u,arena+Vector2(-14,7),2.,full)
	note_("quickest turn of the hull, rad/s",turn.turn,"x",1.+float(q.turn))

# ---------- Монолит ----------
func c_mammoth_march(on:bool):
	var q=gives("mammoth_march")
	learn(on,"mammoth_march")
	note_("top speed",run_peak("mammoth").peak,"x",1.+float(q.speed))

func c_mammoth_coffin(on:bool):
	var q=gives("mammoth_coffin")
	learn(on,"mammoth_coffin")
	var me=unit(0,arena,"mammoth","smoky")
	var medic=unit(0,arena+Vector2(5,0),"viking","isida")
	hold(me)
	hold(medic)
	var box={"healed":0.}
	var before=func():
		mute(me)
		medic.body.reserve=1.
		medic.body.empty_lock=false
		medic.c.committed=true
		me.body.hp=me.body.max_hp*.5
	loop(1.,before)
	loop(4.,before,func(): box.healed+=me.body.hp-me.body.max_hp*.5)
	note_("Tesla mends it, a second",box.healed/4.,"x",1.+float(q.heal))
	kill(medic)
	me.body.hp=me.body.max_hp
	var foe=unit(1,me.m.p+Vector2(8,0),"hunter","smoky")
	hold(foe)
	loop(15.,func(): mute(me))
	note_("harm of a hit",mean(blows(foe,me)),"x",1.-float(q.armour))
	kill(foe)
	loop(.5)
	move_to(me,arena+Vector2(-16,0))
	var full:float=Tank.cfg.hulls.mammoth["1"].maxSpeed
	var run_=drive(me,arena+Vector2(18,0),7.,full)
	note_("top speed",run_.peak,"x",1.+float(q.speed))

# ---------- Крейсер ----------
func height_pair()->Array:
	var map=world.map
	var best=[]
	var far=INF
	for x in range(-70,71,2):
		for z in range(-70,71,2):
			var up=Vector2(x,z)
			var h=map.ground(up)
			if h<4. or sim.field.space(up)<2.: continue
			for a in 16:
				var down=up+Vector2.RIGHT.rotated(a*TAU/16.)*14.
				if map.ground(down)>h-3. or map.ground(down)<-.5 or sim.field.space(down)<2.: continue
				var score=absf(h-4.)+a*.001
				if score<far:
					far=score
					best=[up,down]
	return best

func c_dictator_tower(on:bool):
	learn(on,"dictator_tower")
	sim.day.mode="day"
	sim.daylight=1.
	Senses.headless(sim)
	var pair=height_pair()
	if pair.is_empty():
		print("  # dictator_tower: no height on the map")
		return
	var me=unit(0,pair[1],"dictator","smoky")
	var up=unit(1,pair[0],"hunter","smoky")
	var before=func():
		mute(me)
		mute(up)
	hold(me)
	hold(up)
	loop(1.5,before)
	note_("the one below sees the one on the height (1 yes)",1. if sim.visible_to(0,up) else 0.,"v",1. if on else 0.)
	note_("its gun may take that target (1 yes)",1. if sim.visible_to(0,up) and sim.fight.spotted(me.c,up.c) else 0.,"v",1. if on else 0.)

func c_dictator_shield(on:bool):
	var q=gives("dictator_shield")
	learn(on,"dictator_shield")
	var d=shot_at("dictator",7.)
	var me=d[0]
	var foe=d[1]
	loop(12.,func(): mute(me))       # the same shots in both scenes: the same seeds, the same time
	var hull=me.body.max_hp-me.body.hp
	kill(foe)
	print("  # dictator_shield: ",blows(foe,me).size()," blows reached the hull")
	note_("harm to the hull in 12 s under fire",hull,"d",float(q.strength) if on else 0.)
	var shields=sim.works.tech.perks.shields
	var last_left={"v":shields[me.c].left if shields.has(me.c) else 0.,"t":0.,"start":-1.,"full":-1.}
	var quiet_from:float=shields[me.c].till-float(q.quiet) if shields.has(me.c) else sim.fight.clock
	var after=func():
		if not shields.has(me.c): return true
		var q2=shields[me.c]
		if last_left.start<0. and q2.left>last_left.v+.001: last_left.start=sim.fight.clock-quiet_from
		if last_left.full<0. and q2.left>=q2.full-.001: last_left.full=sim.fight.clock-quiet_from
		return last_left.full>=0.
	loop(20.,Callable(),after)
	note_("seconds after the last hit until it fills again",maxf(0.,last_left.start),"v",float(q.quiet) if on else 0.)

# ---------- the pairs of buildings and machines ----------
func base():
	purse().tier=3          # the place of a T3 house is asked of the rules (kit.cell)
	rich(0,3000,300)
	put(0,"powerplant",cell("powerplant"))
# The half is studied, and the building is rebuilt with it as a player does it.
func rebuild(on:bool,id:String,b):
	if on:
		tech.learn(0,id)
		var said:String=tech.order_refit(b)
		if said!="": print("  # ",id,": the rebuilding was refused: ",said)
	loop(22.)

func make(f,hull:="wasp",gun:="smoky")->String:
	return works.produce.order_tank(f,hull,gun,0,0)

func c_factory_belt(on:bool):
	var q=gives("factory_belt")
	base()
	var f=put(0,"factory",cell("factory"))
	rebuild(on,"factory_belt",f)
	var said=make(f)
	if said!="": print("  # factory_belt: order refused: ",said)
	var seconds=loop(40.,Callable(),func(): return f.job.phase=="open")
	note_("seconds to build a tank",seconds,"x",1.+float(q.time))

func c_factory_temper(on:bool):
	var q=gives("factory_temper")
	base()
	var f=put(0,"factory",cell("factory"))
	rebuild(on,"factory_temper",f)
	var money:float=purse().minerals
	var el:float=purse().elements
	var said=make(f)
	if said!="": print("  # factory_temper: order refused: ",said)
	var paid_m=money-purse().minerals
	var paid_e=el-purse().elements
	loop(60.,Callable(),func(): return works.stats[0].tanks>=1)
	var made=of("tank")
	if made.is_empty():
		print("  # factory_temper: no tank came out")
		return
	var u=made[-1]
	note_("level of the gun of a new tank",float(u.body.turret_mod),"v",float(q.gun_mod) if on else 0.)
	note_("price of the order, minerals and elements",paid_m+paid_e,"x",1.)
	hold(u)
	var foe=unit(1,u.m.p+Vector2(7,0),"hunter","smoky")
	hold(foe)
	loop(25.,func(): mute(foe))
	note_("harm of its hit",mean(blows(u,foe)),"more" if on else "x",0. if on else 1.)

func turret_pair(on:bool,id:String):
	var q=gives(id)
	rich(0,3000,300)
	var t=put(0,"turret",works.build.cell_of(arena+Vector2(-6,0)))
	rebuild(on,id,t)
	for row in [["hunter","a light hull (Hunter)",id=="turret_light"],["titan","a heavy hull (Citadel)",id=="turret_heavy"]]:
		var foe=unit(1,t.at+Vector2(11,0),row[0],"smoky")
		hold(foe)
		var from=hits.size()
		loop(20.,func(): mute(foe))
		note_("harm of a shell on "+row[1],mean(blows(null,foe,from)),"x",1.+float(q.damage) if row[2] else 1.)
		kill(foe)
		loop(1.)
func c_turret_light(on:bool): turret_pair(on,"turret_light")
func c_turret_heavy(on:bool): turret_pair(on,"turret_heavy")

# How many cells the land of the side reaches from the outpost.
func land_of(o)->Vector2:
	var under=Senses.cells_under(o)
	var far=0.
	var n=0
	for c in sim.territory.owned(0):
		var p=(Vector2(c)+Vector2(.5,.5))*LandMap.CELL
		if p.distance_to(hq(0).at)<30.: continue
		var best=INF
		for a in under: best=minf(best,Vector2(c-a).length())
		if best>10.: continue
		far=maxf(far,best)
		n+=1
	return Vector2(far,n)

func outpost_pair(on:bool,id:String):
	var q=gives(id)
	Senses.headless(sim)
	rich(0,3000,300)
	var o=put(0,"outpost",works.build.cell_of(arena))
	loop(35.)
	if on:
		tech.learn(0,id)
		var said:String=tech.order_refit(o)
		if said!="": print("  # ",id,": the rebuilding was refused: ",said)
		loop(40.,Callable(),func(): return tech.fit(o)!="")
	else: loop(20.)
	loop(1.5)
	var soon=land_of(o)
	loop(45.)
	var late=land_of(o)
	var cells_=float(q.cells)
	if id=="outpost_plot": note_("reach of its land 1.5 s after the rebuilding, cells",soon.x,"v",cells_ if on else 3.)
	note_("reach of its land 45 s later, cells",late.x,"v",cells_ if on else 3.)
	note_("cells of land 45 s later",late.y,"more" if on else "x",0. if on else 1.)
func c_outpost_fast(on:bool): outpost_pair(on,"outpost_fast")
func c_outpost_plot(on:bool): outpost_pair(on,"outpost_plot")

# One trip of a harvester: seconds of digging and of dumping, and the load it came with.
func trip(on:bool,id:String):
	learn(on,id)
	var best=null
	for d in works.deposits.list:
		if d.dead or d.endless: continue
		if best==null or d.at.distance_to(hq(0).at)<best.at.distance_to(hq(0).at): best=d
	var from:Vector2=best.at+best.at.direction_to(hq(0).at)*(best.r+6.)
	var h=harvester(from)
	issue([h],{"type":"gather","point":best.at})
	var box={"dig":0.,"dump":0.,"load":0.}
	var after=func():
		var now_:String=h.job.state
		if now_=="dig": box.dig+=DT
		if now_=="dump":
			box.dump+=DT
			box.load=maxf(box.load,h.job.load)
		return now_=="leave"
	loop(150.,Callable(),after)
	return box
func c_harvester_cargo(on:bool):
	var q=gives("harvester_cargo")
	var box=trip(on,"harvester_cargo")
	var k=1./(1.+float(q.work))
	note_("seconds of digging a load",box.dig,"x",k)
	note_("seconds of dumping it",box.dump,"x",k)
	note_("load carried",box.load,"x",1.)

func c_harvester_speed(on:bool):
	var q=gives("harvester_speed")
	learn(on,"harvester_speed")
	var h=harvester(arena+Vector2(-16,0))
	var box=drive(h,arena+Vector2(18,0),9.,5.2)
	note_("top speed",box.peak,"x",1.+float(q.speed))

func c_builder_floor(on:bool):
	var q=gives("builder_floor")
	learn(on,"builder_floor")
	Senses.headless(sim)
	var b=builder(arena+Vector2(-16,0))
	loop(1.)
	var seen={"wade":1.,"peak":0.}
	issue([b],{"type":"move","point":arena+Vector2(18,0)})
	var after=func():
		if b.m.v.length()>.5:
			seen.wade=minf(seen.wade,b.m.wade)
			seen.peak=maxf(seen.peak,b.m.v.length())
	loop(9.,Callable(),after)
	note_("share of speed lost on ground that is not its own",1.-seen.wade,"x",1.+float(q.floor))
	note_("top speed there",seen.peak,"more" if on else "x",0. if on else 1.)

func c_builder_fast(on:bool):
	var q=gives("builder_fast")
	learn(on,"builder_fast")
	rich(0,3000,300)
	var b=builder(hq(0).at+Vector2(10,10))
	var spot=cell("powerplant")
	var said=issue([b],{"type":"build","what":"powerplant","cell":spot})
	var box={"t":0.}
	var after=func():
		var list=of("powerplant")
		if list.is_empty(): return false
		var p=list[0]
		if p.progress>0. and p.progress<1.: box.t+=DT
		return p.progress>=1.
	loop(90.,Callable(),after)
	if box.t==0.: print("  # builder_fast: nothing was built: ",said.reason)
	note_("seconds of building a power plant",box.t,"x",1./(1.+float(q.build)))

# A factory and a reactor beside it, the reactor rebuilt with the half.
func hot_house(on:bool,id:String)->Array:
	base()
	var f=put(0,"factory",cell("factory"))
	var r=put(0,"reactor",cell("reactor",0,f.at))
	rebuild(on,id,r)
	var said:String=works.late.drive.ignite(r)
	if said!="": print("  # ",id,": the reactor would not light: ",said)
	return [f,r]
func c_reactor_long(on:bool):
	var q=gives("reactor_long")
	var pair=hot_house(on,"reactor_long")
	var f=pair[0]
	var box={"t":0.}
	var after=func():
		if f.job.has("boost"): box.t+=DT
		return box.t>0. and not f.job.has("boost")
	loop(170.,Callable(),after)
	note_("seconds the factory is driven",box.t,"v",float(q.time) if on else 90.)
func c_reactor_strong(on:bool):
	var q=gives("reactor_strong")
	var pair=hot_house(on,"reactor_strong")
	var f=pair[0]
	var said=make(f)
	if said!="": print("  # reactor_strong: order refused: ",said)
	var seconds=loop(40.,Callable(),func(): return f.job.phase=="open")
	note_("pace of the driven factory, times the usual",float(sim.econ.time.tank)/maxf(.001,seconds),"v",1.+float(q.boost) if on else 1.4)

func warded(on:bool,id:String)->Array:
	base()
	var g=put(0,"shield",cell("shield"))
	rebuild(on,id,g)
	var list=[]
	for i in 6: list.append(unit(0,arena+Vector2(-12+i*5,0),"hunter","smoky"))
	var said=works.late.ward.give(0,list)
	if said.reason!="": print("  # ",id,": the shield was refused: ",said.reason)
	return said.done
func c_shield_wide(on:bool):
	var q=gives("shield_wide")
	var done=warded(on,"shield_wide")
	note_("tanks shielded at once",float(done.size()),"v",3.+(float(q.tanks) if on else 0.))
func c_shield_hard(on:bool):
	var q=gives("shield_hard")
	var done=warded(on,"shield_hard")
	if done.is_empty(): return
	var u=done[0]
	var foe=unit(1,arena+Vector2(0,30),"hunter","smoky")
	var hp:float=u.body.hp
	sim.fight.damage(u.body,1000.,foe.c)
	note_("harm the shield takes before the hull",1000.-(hp-u.body.hp),"x",1.+float(q.strength))

# ---------- the percents ----------
func percent(on:bool,it):
	var of_:String=it.of
	var what=what_of(it)
	var row=OWNERS.get(of_)
	if row==null or not what in WHATS: return
	tech.learn(0,row[0])
	if on: tech.learn(0,it.id)
	var g:Dictionary=it.gives
	var hull:String=row[1]
	var gun:String=row[2]
	match what:
		"damage": pct_damage(g,hull,gun)
		"reload": pct_reload(g,hull,gun)
		"refill": pct_refill(g,hull,gun)
		"recharge": pct_recharge(g,hull,gun)
		"turret": pct_turret(g,hull,gun)
		"cooling":
			var d=duel(gun,8.,hull)
			note_("seconds of fire before it overheats",pour_time(d[0],d[1]),"x",1.+float(g.time))
		"deep","wide": pct_cold(on,what,g,hull,gun)
		"longburn","quickburn": pct_flame(g,hull,gun)
		"medic","vampire": pct_isida(what,g,hull,gun)
		"hp":
			var u=unit(0,arena,hull,"smoky",1,false)
			note_("harm it takes to kill it",strength_of_hull(u),"x",1.+float(g.hp))
		"speed": note_("top speed",run_peak(hull).peak,"x",1.+float(g.speed))
		"turn":
			var u=unit(0,arena,hull,"smoky")
			mute(u)
			var box=drive(u,arena+Vector2(-14,7),3.,Tank.cfg.hulls[hull]["1"].maxSpeed)
			note_("quickest turn of the hull, rad/s",box.turn,"x",1.+float(g.turn))
		"grip":
			var u=unit(0,arena,hull,"smoky")
			mute(u)
			loop(.5)
			var from:Vector2=u.m.p
			shove(u,6000.)
			note_("speed a shove gives it",u.body.drift.length(),"x",1.-float(g.grip))
			loop(3.,func(): mute(u),Callable(),1./120.)
			note_("metres it skids from that shove",u.m.p.distance_to(from),"less" if on else "x",0. if on else 1.)

func pct_damage(g:Dictionary,hull:String,gun:String):
	var d=duel(gun,float(FAR[gun]),hull)
	var me=d[0]
	var foe=d[1]
	var before=func(): mute(foe)
	if gun in STREAMS: before=feed(me,foe)
	loop(8. if gun in STREAMS else 30.,before)
	note_("harm done in the same time",harm(me,foe),"x",1.+float(g.damage))

func pct_reload(g:Dictionary,hull:String,gun:String):
	var k=1.+float(g.reload)
	var dt=1./120.
	var d=duel(gun,float(FAR[gun]),hull)
	var me=d[0]
	var foe=d[1]
	if gun=="railgun":
		var box={"t":0.,"shot":-1.,"shots":me.c.shots}
		var waits=[]
		var after=func():
			box.t+=dt
			if box.shot>=0. and me.body.charge>=0.:
				waits.append(box.t-box.shot)
				box.shot=-1.
			if me.c.shots>box.shots:
				box.shots=me.c.shots
				box.shot=box.t
		loop(45.,func(): mute(foe),after,dt)
		note_("seconds of reloading after a shot",mean(waits),"x",k)
		return
	if gun=="twins": loop(6.,func(): mute(foe),Callable(),dt)
	var list=gaps(shot_times(me,45.,func(): mute(foe),dt))
	if gun=="shotgun":
		note_("seconds between shots of a clip",mean(list.filter(func(v): return v<3.8)),"x",k)
		note_("seconds to the next clip",mean(list.filter(func(v): return v>=3.8)),"x",k)
		return
	note_("seconds between shots",mean(list),"x",k)

func pct_refill(g:Dictionary,hull:String,gun:String):
	var me=unit(0,arena,hull,gun)
	hold(me)
	loop(.5)
	me.body.reserve=0.
	me.body.empty_lock=true
	var seconds=loop(30.,Callable(),func(): return me.body.reserve>=.999)
	note_("seconds to refill an empty tank of the gun",seconds,"x",1.+float(g.reload))

func pct_recharge(g:Dictionary,hull:String,gun:String):
	var me=unit(0,arena,hull,gun)
	hold(me)
	loop(.5)
	me.body.energy=0.
	var seconds=loop(30.,Callable(),func(): return me.body.energy>=me.body.gun.energyCapacity*.999)
	note_("seconds to recharge from empty",seconds,"x",1./(1.+float(g.recharge)))

func pct_turret(g:Dictionary,hull:String,gun:String):
	var me=unit(0,arena,hull,gun)
	var foe=unit(1,arena+Vector2(-float(FAR[gun]),0),"hunter","smoky")
	hold(me)
	hold(foe)
	var seen={"rate":0.}
	loop(4.,func(): mute(foe),func(): seen.rate=maxf(seen.rate,absf(me.body.turret_rate)),1./120.)
	note_("quickest turn of the turret, rad/s",seen.rate,"x",1.+float(g.turret))

# The widest angle off the mark at which the stream still opens, degrees.
func cone_edge(me,foe)->float:
	var low=0.
	var high=40.
	var t=me.body
	for i in 14:
		var mid=(low+high)*.5
		var end_:Vector3=sim.fight.body(foe.body)
		var local:Vector3=t.visual.global_basis.orthonormalized().inverse()*(end_-t.rule_pivot())
		t.turret.rotation.y=atan2(-local.x,-local.z)-deg_to_rad(mid)
		t.turret_rate=0.
		t.reserve=1.
		t.empty_lock=false
		me.c.committed=true
		foe.body.heat=0.
		mute(foe)
		sim.step(.002)
		if me.c.firing: low=mid
		else: high=mid
	return low

func pct_cold(on:bool,what:String,g:Dictionary,hull:String,gun:String):
	var d=duel(gun,5.,hull)
	var me=d[0]
	var foe=d[1]
	var seconds=loop(8.,feed(me,foe),func(): return foe.body.heat<=-.999,1./120.)
	note_("seconds to freeze a target through",seconds,"x",1./(1.+float(g.chill)))
	note_("half of the cone of the stream, degrees",cone_edge(me,foe),"x",1.+float(g.cone))
	if what!="wide": return
	for row in [[11.,1.],[13.,0.]]:
		var near=unit(1,me.m.p+Vector2(0,14),"hunter","smoky")
		move_to(near,me.m.p+Vector2.from_angle(deg_to_rad(row[0]))*8.)
		hold(near)
		var seen={"cold":0.}
		var before=func():
			mute(foe)
			mute(near)
			me.body.reserve=1.
			me.body.empty_lock=false
			me.c.committed=true
		loop(3.,before,func(): seen.cold=minf(seen.cold,near.body.heat))
		note_("neighbour %d degrees off is chilled (1 yes)"%int(row[0]),1. if seen.cold<-.05 else 0.,"v",float(row[1]) if on else 0.)
		kill(near)
		loop(.5,feed(me,foe))

func pct_flame(g:Dictionary,hull:String,gun:String):
	var d=duel(gun,6.,hull)
	var me=d[0]
	var foe=d[1]
	var seconds=loop(8.,feed(me,foe),func(): return foe.body.heat>=.999,1./120.)
	note_("seconds to set a target fully alight",seconds,"x",1./(1.+float(g.ignite)))
	kill(me)
	var burns=loop(20.,func(): mute(foe),func(): return foe.body.heat<=0.,1./120.)
	note_("seconds it burns on after the flame",burns,"x",1.+float(g.stay))

func pct_isida(what:String,g:Dictionary,hull:String,gun:String):
	var d=duel(gun,6.,hull)
	var me=d[0]
	var foe=d[1]
	var box={"self":0.}
	var before=func():
		mute(foe)
		me.body.reserve=1.
		me.body.empty_lock=false
		me.c.committed=true
		me.body.hp=me.body.max_hp*.5
	loop(1.,before)
	var from=hits.size()
	loop(5.,before,func(): box.self+=me.body.hp-me.body.max_hp*.5)
	var dealt=harm(me,foe,from)
	# the words of "vampire": harm AND the mending of itself grow by 20 %; of "medic": it mends itself 10 % weaker
	note_("mends itself, in 5 s of attacking",box.self,"x",1.+float(g.get("damage",g.vampire)))
	note_("harm done in 5 s",dealt,"x",1.+float(g.get("damage",0.)))
	kill(foe)
	loop(1.)
	var pal=unit(0,me.m.p+Vector2(0,5),"hunter","smoky")
	hold(pal)
	var healed={"v":0.}
	var mend=func():
		mute(pal)
		me.body.reserve=1.
		me.body.empty_lock=false
		me.c.committed=true
		pal.body.hp=pal.body.max_hp*.5
	loop(2.,mend)
	loop(5.,mend,func(): healed.v+=pal.body.hp-pal.body.max_hp*.5)
	note_("mends a friend, in 5 s",healed.v,"x",1.+float(g.heal))
