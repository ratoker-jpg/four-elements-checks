extends "res://rts/tests/kit.gd"
# The outpost, the turret and the radar (briefs/91). auto/run.ps1 check_step3 [build|outpost|turret|radar|bot|repeat, comma separated]
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const Feed=preload("res://rts/ui/feed.gd")
const Pane=preload("res://rts/ui/pane.gd")
const Look=preload("res://rts/ui/skin.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Study=preload("res://rts/ui/study.gd")
const Reach=preload("res://rts/reach.gd")
const Screen=preload("res://rts/ui/sight.gd")
const STEP=.04

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var parts=["build","outpost","turret","radar","bot","repeat","life","pairs"]
	if args.size()>0 and args[0]!="": parts=args[0].split(",")
	await stage()
	for name in parts:
		print("  ---- ",name)
		await call("check_"+name)
	print("END PASS ",passed," BAD ",failed)
	quit()

func begin(tier:=2,seed_:=1):
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2],[sim.posts.rng,3]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	for k in sim.sides.size(): purse(k).tier=tier

func go_on(seconds:float,done:=Callable(),watch:=Callable()):
	var until=sim.clock+seconds
	while sim.clock<until and sim.winner<0:
		sim.step(STEP)
		if watch.is_valid(): watch.call()
		if done.is_valid() and done.call(): return

# A machine that dies as in battle.
func kill(u):
	u.body.hp=0.
	u.body.alive=false
func disarm(team:int):
	for u in sim.units_of(team): if u.combat(): kill(u)
	go_on(.2)

func tank(team:int,at:Vector2,hull:="hunter",gun:="smoky",mod:=1):
	return sim.spawn_tank(team,[hull,gun,mod,mod],sim.field.settle(at,2.5),at.direction_to(hq(0).at))

# A finished building of side `team` near a point, or near its headquarters; null when there is no place.
func raise(team:int,type:String,near=null,skip:=[]):
	var c=cell(type,team,near,skip)
	return null if c.x==-999 else put(team,type,c)

# The open ground in front of the headquarters of side 0.
func ahead(far:float,side:=0.)->Vector2:
	var f:Vector2=hq(0).get_meta("front")
	return hq(0).at+f*far+Vector2(-f.y,f.x)*side

# The deposit far from both headquarters that is nearest to the own one.
func far_ore():
	var best=INF
	var pick=null
	for d in works.deposits.list:
		var here:float=d.at.distance_to(hq(0).at)
		if here>75. and here<best and d.at.distance_to(hq(1).at)>60.:
			best=here
			pick=d
	return pick

# ---------- numbers, switches, places, the build menu ----------
func check_build():
	begin(1)
	for type in ["turret","radar","outpost"]:
		var said:String=works.build.can_build(0,type,works.build.cell_of(ahead(20.)),-1.,false)
		ok("%s waits for the second level"%type,said=="Нужен T2",said)
	purse(0).tier=2
	rich(0,1000,0)
	var numbers={"turret":[45,18,2],"radar":[60,20,2],"outpost":[50,20,0]}
	for type in numbers:
		var want:Array=numbers[type]
		var had:float=purse(0).minerals
		var spot=cell(type)
		var placed=works.build.place(0,type,spot) if spot.x!=-999 else {"reason":"no place"}
		var paid=had-purse(0).minerals
		ok("%s: %d minerals, %d s, %d energy"%[type,want[0],want[1],want[2]],placed.get("reason","")=="" and is_equal_approx(paid,float(want[0])) and int(sim.econ.time[type])==want[1] and purse(0).energy_of(type)==want[2],"%s paid %d"%[placed.get("reason",""),int(paid)])
		if placed.has("id"): works.build.plans=works.build.plans.filter(func(q): return q.team!=0)
	await close()

	# a builder puts each of them up from the order to the last wall
	begin()
	rich(0,1000,0)
	for type in numbers:
		var spot=cell(type)
		var builder=of("builder")[0]
		var said=issue([builder],{"type":"build","what":type,"cell":spot})
		go_on(120.,func(): return not of(type).is_empty() and of(type)[0].progress>=1.)
		ok("a builder raises the %s"%type,not of(type).is_empty() and of(type)[0].progress>=1.,"%s, %d s"%[said.reason,int(sim.clock)])
	await close()

	begin()
	rich(0,3000,0)
	var own:Array=[]
	for i in 4:
		var t=raise(0,"turret")
		if t: own.append(t)
	var fifth=works.build.plainly_no(0,"turret",cell("powerplant"),works.build.taken())
	ok("four turrets a side, the fifth is refused",own.size()==4 and fifth=="Турелей не больше 4","%d stand, then: %s"%[own.size(),fifth])
	sim.fall(own[0])
	ok("one falls and there is room for another",cell("turret").x!=-999)
	# off the own ground, at the far ore: an outpost may, a turret may not
	var d=far_ore()
	var dark:String=works.build.can_build(0,"outpost",works.build.cell_of(d.at+d.at.direction_to(hq(0).at)*(d.r+9.)),-1.,false)
	ok("an outpost wants a scouted place, as any building",dark=="Эта земля ещё не разведана",dark)
	sim.explored=func(_team,_p): return true
	var at=cell("outpost",0,d.at+d.at.direction_to(hq(0).at)*(d.r+9.))
	ok("an outpost may stand off the own ground, by the far ore",at.x!=-999 and works.build.centre(at).distance_to(d.at)<30. and not sim.traits.own_ground(0,works.build.centre(at)),"cell %s, %d m from the ore, %d from the base, ore at %d, own ground %s"%[at,int(works.build.centre(at).distance_to(d.at)),int(works.build.centre(at).distance_to(hq(0).at)),int(d.at.distance_to(hq(0).at)),sim.traits.own_ground(0,works.build.centre(at))])
	var said:String=works.build.can_build(0,"turret",at,-1.,false) if at.x!=-999 else ""
	ok("a turret may not",said=="Турель ставится только на своей земле",said)
	for type in numbers:
		var rule:Dictionary=sim.traits.rule(type)
		rule.on=false
		var no:String=works.build.can_build(0,type,cell("powerplant"),-1.,false)
		s.selection.set_units(of("builder"))
		s.controls.set_mode("build")
		s.ui.refresh()
		var listed=s.ui.state.commands.any(func(b): return b.id=="build_"+type)
		ok("switched off, there is no %s to build"%type,no=="Такого здания нет" and not listed,no)
		rule.on=true
		s.controls.set_mode("")
	s.selection.set_units(of("builder"))
	s.controls.set_mode("build")
	s.ui.refresh()
	var menu=s.ui.state.commands.filter(func(b): return b.id in ["build_turret","build_radar","build_outpost"])
	var drawn=func(b): return b.get("icon","")!="" and (Look.picture(b.icon)!=null if b.icon in Pane.SHOTS else Look.drawn(b.icon,26)!=null)
	ok("the build menu shows all three, each with a key and a sign the tile can draw",menu.size()==3 and menu.all(func(b): return b.key!="" and drawn.call(b)),str(menu.map(func(b): return [b.id,b.key,b.get("icon","")])))
	for type in numbers:
		s.controls.command("build_"+type)
		s.ui.refresh()
		var full=Feed.live(s.ui.state,sim,s.selection,s.controls)
		ok("placing the %s: the card names it"%type,s.controls.mode=="place" and full.build!=null and full.build.id==type and full.build.name!="")
	await close()

# ---------- the outpost ----------
# A harvester sent to dig at a deposit; true once it has unloaded.
func trip(d,seconds:=200.):
	var h=of("harvester")[0]
	var brought:float=purse(0).brought
	issue([h],{"type":"gather","point":d.at})
	go_on(seconds,func(): return purse(0).brought>brought)
	return purse(0).brought-brought

func check_outpost():
	begin()
	disarm(1)
	sim.explored=func(_team,_p): return true
	var sep=raise(0,"separator")
	var plant=raise(0,"powerplant")
	var d=far_ore()
	var post=raise(0,"outpost",d.at+d.at.direction_to(hq(0).at)*(d.r+9.))
	ok("an outpost stands by the far ore",sep!=null and plant!=null and post!=null and post.at.distance_to(d.at)<30.,"sep %s plant %s post %s, %d m from the ore"%[sep!=null,plant!=null,post!=null,int(post.at.distance_to(d.at)) if post else -1])
	for h in of("harvester").slice(1): kill_worker(h)
	var money:float=purse(0).minerals
	var elements:float=purse(0).elements
	var handed:float=purse(0).handed
	var load_=trip(d)
	var got:float=purse(0).minerals-money
	ok("the harvester unloads at the outpost, not at the separator far behind",load_>0. and purse(0).handed-handed>=load_-.01 and sep.job.store<=0.,"load %d, separator holds %d"%[int(load_),int(sep.job.store)])
	ok("for half of a mineral a unit of ore and no element",is_equal_approx(got,load_*.5) and purse(0).elements==elements,"%d ore -> %.1f minerals, elements %.1f -> %.1f"%[int(load_),got,elements,purse(0).elements])
	# by the ore of the base the separator is nearer
	var near=works.deposits.ranked(0)[0][1]
	var h=of("harvester")[0]
	h.job.load=0.
	var before:float=purse(0).converted+sep.job.store
	trip(near)
	ok("by the base it still goes to the separator",purse(0).converted+sep.job.store>before,"separator took %d"%int(purse(0).converted+sep.job.store-before))
	go_on(40.)
	var off:Vector2=post.at+post.at.direction_to(d.at).orthogonal()*(post.half+4.)
	ok("the land of the side grows round the outpost",sim.traits.own_ground(0,post.at+Vector2(post.half+3.,0.)) or sim.traits.own_ground(0,off))
	await close()

func kill_worker(u): sim.fall(u)

# ---------- the turret ----------
# Fires at what stands before it, with the own tanks gone. Returns [hp lost by the target, shots time].
func harm(target,seconds:float)->float:
	var had:float=target.hp()
	go_on(seconds)
	return had-target.hp()

# A turret 24 metres in front of the headquarters, nothing else of side 0 armed.
func post(type:="turret",far:=24.):
	disarm(0)
	disarm(1)
	var t=raise(0,type,ahead(far))
	raise(0,"powerplant")
	return t

# A target that does not answer and does not die.
func dummy(at:Vector2,team:=1):
	var u=tank(team,at,"mammoth","smoky",1)
	u.body.max_hp=1e6
	u.body.hp=1e6
	sim.drill.start(u,{"type":"hold"})
	return u

# Tanks of side 1 sent at a turret. Returns [turrets left, tanks left, share of the turret's health left].
func storm(turrets:int,tanks:int,seed_:int)->Array:
	begin(2,seed_)
	disarm(0)
	disarm(1)
	sim.sight=func(_team,_u): return true
	raise(0,"powerplant")
	var own=[]
	for i in turrets: own.append(raise(0,"turret",ahead(26.,i*12.-6.*(turrets-1))))
	var list=[]
	for i in tanks: list.append(tank(1,ahead(58.+floori(i/4.)*6.,(i%4)*5.-7.5)))
	for u in list: issue([u],{"type":"attack","target":own[u.id%own.size()]},false,1)
	# who is done with its target goes for the next
	go_on(90.,func(): return own.all(func(t): return not t.alive) or list.all(func(u): return not u.alive),func():
		var left=own.filter(func(t): return t.alive)
		if left.is_empty(): return
		for u in list: if u.alive and u.order.type=="idle": issue([u],{"type":"attack","target":left[0]},false,1))
	var share:float=own[0].hp_left/own[0].full if own[0].alive else 0.
	var out=[own.filter(func(t): return t.alive).size(),list.filter(func(u): return u.alive).size(),share]
	await close()
	return out

func check_turret():
	begin()
	var t=post()
	ok("a turret stands on the own ground",t!=null)
	# the dummy answers fire: in these checks of what it does the turret does not die
	t.full=1e9
	t.hp_left=1e9
	t.seen_hp=1e9
	var u=dummy(t.at+hq(0).get_meta("front")*16.)
	var lost=harm(u,6.)
	ok("it shoots an enemy machine in reach",lost>40.,"%d in 6 s"%int(lost))
	var out=dummy(t.at+hq(0).get_meta("front")*34.)
	kill(u)
	go_on(.5)
	lost=harm(out,6.)
	ok("not one out of reach",lost==0.,"%d"%int(lost))
	kill(out)
	u=dummy(t.at+hq(0).get_meta("front")*16.)
	var seeing=sim.sight
	sim.sight=func(_team,_u): return false
	go_on(.5)
	lost=harm(u,4.)
	ok("not one the side does not see",lost==0.,"%d"%int(lost))
	sim.sight=seeing
	var wall=works.raise_building(0,"factory",t.at+hq(0).get_meta("front")*8.,0.,0.)
	wall.progress=1.
	wall.body.set_build_progress(1.)
	ok("a house stands between them",Geometry2D.get_closest_point_to_segment(wall.at,t.at,u.pos()).distance_to(wall.at)<wall.half and u.pos().distance_to(t.at)<=sim.posts.reach(t))
	go_on(.5)
	lost=harm(u,4.)
	ok("nor one behind a house",lost==0.,"%d"%int(lost))
	sim.fall(wall)
	go_on(.5)
	# without energy it stands dumb
	purse(0).reserve("test",999)
	lost=harm(u,4.)
	ok("without energy it stands dumb",lost==0.,"%d"%int(lost))
	purse(0).release("test")
	go_on(1.)
	var one=harm(u,20.)
	var had_money:float=purse(0).minerals
	rich(0,100,0)
	had_money=purse(0).minerals
	var reach:float=sim.posts.reach(t)
	var sight:float=sim.day.day_cells(t)
	var said=issue([t],{"type":"upgrade","part":"gun"})
	ok("the second gun costs 45 minerals",said.reason=="" and is_equal_approx(had_money-purse(0).minerals,45.),said.reason)
	lost=harm(u,8.)
	ok("it does not fire while it grows",lost==0.,"%d"%int(lost))
	go_on(4.)
	var two=harm(u,20.)
	ok("two guns: about twice the harm",sim.posts.level(t)==2 and two>one*1.6,"%d against %d in 20 s"%[int(two),int(one)])
	ok("it sees and reaches farther",sim.day.day_cells(t)>sight and sim.posts.reach(t)>reach,"cells %.0f -> %.0f, reach %.0f -> %.0f"%[sight,sim.day.day_cells(t),reach,sim.posts.reach(t)])
	ok("no third level",issue([t],{"type":"upgrade","part":"gun"}).reason!="")
	said=issue([t],{"type":"pace","to":1})
	var fast=harm(u,20.)
	ok("driven, it fires faster, as any building works faster",said.reason=="" and fast>two*1.08,"%d against %d %s"%[int(fast),int(two),said.reason])
	had_money=purse(0).minerals
	issue([t],{"type":"demolish"})
	ok("torn down, half of all that went into it comes back",is_equal_approx(purse(0).minerals-had_money,45.),"%.1f"%(purse(0).minerals-had_money))
	await close()

	var alone=[]
	for seed_ in [1,2,3]: alone.append(await storm(1,1,seed_))
	ok("one turret against one medium tank M1: about equal, the turret has the better of it",alone.filter(func(r): return r[0]==1 and r[1]==0 and r[2]<.75).size()>=2,str(alone.map(func(r): return [r[0],r[1],snappedf(r[2],.01)])))
	var pair=[]
	for seed_ in [1,2,3]: pair.append(await storm(1,2,seed_))
	ok("two tanks take one turret",pair.all(func(r): return r[0]==0 and r[1]>=1),str(pair.map(func(r): return [r[0],r[1]])))
	var wave=[]
	for seed_ in [1,2]: wave.append(await storm(2,8,seed_))
	ok("two turrets do not hold a wave of eight",wave.all(func(r): return r[0]==0 and r[1]>=5),str(wave.map(func(r): return [r[0],r[1]])))

# ---------- the radar ----------
func check_radar():
	begin()
	var r=post("radar",14.)
	ok("a radar stands",r!=null)
	ok("it sees far round itself",sim.day.day_cells(r)>=10. and sim.day.day_cells(r)>sim.day.day_cells(of("powerplant")[0]))
	var toward:Vector2=r.at.direction_to(hq(1).at)
	var u=dummy(r.at+toward*80.)
	var first=sim.clock
	go_on(6.,func(): return not sim.posts.blips_of(0).is_empty())
	var list:Array=sim.posts.blips_of(0)
	ok("a machine in the fog is heard within a few seconds",not sim.visible_to(0,u) and not list.is_empty() and sim.clock-first<=4.2,"%d blips after %.1f s, seen %s"%[list.size(),sim.clock-first,sim.visible_to(0,u)])
	ok("a place and a moment, no name and no kind",not list.is_empty() and list[0].keys()==["at","time"] and list[0].at.distance_to(u.pos())<1.)
	ok("the other side hears nothing of it",sim.posts.blips_of(1).is_empty())
	var n=0
	var seen={}
	go_on(20.,Callable(),func(): for q in sim.posts.blips_of(0): seen[q.time]=true)
	ok("once in a few seconds, not all the time",seen.size()>=4 and seen.size()<=7,"%d soundings in 20 s"%seen.size())
	kill(u)
	go_on(6.)
	ok("old dots fade",sim.posts.blips_of(0).is_empty())
	var far=dummy(r.at+toward*(float(sim.traits.rule("radar").ring)+25.))
	go_on(10.)
	ok("beyond the ring nothing is heard",sim.posts.blips_of(0).is_empty() and far.pos().distance_to(r.at)>float(sim.traits.rule("radar").ring),"at %d m"%int(far.pos().distance_to(r.at)))
	kill(far)
	u=dummy(r.at+toward*80.)
	purse(0).reserve("test",999)
	go_on(10.)
	ok("without energy it is deaf",sim.posts.blips_of(0).is_empty())
	purse(0).release("test")
	sim.fall(r)
	go_on(10.)
	ok("torn down it hears nothing",sim.posts.blips_of(0).is_empty())
	await close()

	# a wave on the march: how long before it is at the base is it heard?
	begin()
	r=post("radar",14.)
	var line=sim.field.route(ahead(24.),sim.field.settle(hq(1).at+hq(1).get_meta("front")*24.,3.))
	var long=0.
	var from:Vector2=line[-1]
	for i in line.size()-1:
		long+=line[i].distance_to(line[i+1])
		if long>=170.:
			from=line[i+1]
			break
	var wave=[]
	for i in 8: wave.append(tank(1,from+Vector2((i%4)*5.-7.,floori(i/4.)*6.)))
	issue(wave,{"type":"attack_move","point":sim.field.settle(ahead(20.),3.)},false,1)
	var at={"heard":0.,"there":0.}
	go_on(90.,func(): return at.there>0.,func():
		if at.heard==0. and not sim.posts.blips_of(0).is_empty(): at.heard=sim.clock
		if at.there==0. and wave.any(func(q): return q.alive and q.pos().distance_to(ahead(14.))<30.): at.there=sim.clock)
	ok("a wave is heard 9 to 17 seconds before it is at the base",at.heard>0. and at.there-at.heard>=9. and at.there-at.heard<=17.,"%.1f s of warning, started %d m away"%[at.there-at.heard,int(from.distance_to(r.at))])
	await close()

# ---------- the bot ----------
func check_bot():
	begin()
	disarm(1)
	# nobody to fight back: without this the bot razes the other base and the match is over before it gets to building
	var other=hq(1)
	other.full=1e9
	other.hp_left=1e9
	other.seen_hp=1e9
	var bot=Bot.join(sim,0,"medium",3,"economy")
	rich(0,1500,0)
	for d in works.deposits.list: if d.at.distance_to(hq(0).at)<60.: d.left=minf(d.left,200.)
	# the far ore has been seen, as by a scout that passed
	var passed_=tank(0,far_ore().at)
	go_on(2.)
	kill(passed_)
	go_on(260.,func(): return not of("outpost").is_empty() and not of("radar").is_empty())
	var posts=of("outpost")
	var p=purse(0)
	var state="tier %d, minerals %d, energy %d of %d, ceiling %d, wants '%s', far ore %s, winner %d, buildings %s"%[p.tier,int(p.minerals),p.used(),p.supply(),p.cap(),bot.base.posts.wanted(),bot.base.posts.far_ore()!=null,sim.winner,str(sim.units_of(0).filter(func(u): return u.building()).map(func(u): return u.kind))]
	var ore=posts.is_empty() or works.deposits.list.any(func(d): return d.at.distance_to(posts[0].at)<30. and d.at.distance_to(hq(0).at)>60.)
	ok("the ore of the base runs out: an outpost by the far ore",posts.size()==1 and ore,"%d outposts at %d s; %s"%[posts.size(),int(sim.clock),state])
	ok("with minerals to spare: a radar",of("radar").size()==1)
	ok("nobody has hit it: no turret",of("turret").is_empty() and works.build.count_of(0,"turret")==0)
	# two machines at the gate, then gone
	var foes=[dummy(ahead(30.,-8.)),dummy(ahead(30.,8.))]
	go_on(8.)
	for u in foes: kill(u)
	rich(0,500,0)
	go_on(150.,func(): return of("turret").filter(func(t): return t.progress>=1.).size()>=2)
	var turrets=of("turret")
	var front:Vector2=hq(0).at.direction_to(hq(1).at)
	ok("after a hit: turrets at the way in",turrets.size()>=1 and turrets.all(func(t): return (t.at-hq(0).at).dot(front)>0. and t.at.distance_to(hq(0).at)<50.),"%d, at %s"%[turrets.size(),str(turrets.map(func(t): return int(t.at.distance_to(hq(0).at))))])
	ok("still one outpost and one radar, not one after another",of("outpost").size()==1 and of("radar").size()==1,"%d and %d at %d s"%[of("outpost").size(),of("radar").size(),int(sim.clock)])
	await close()

# ---------- one seed, one match ----------
func print_of()->Array:
	var out=[]
	for u in sim.units.values(): out.append([u.id,u.team,u.kind,u.pos().snapped(Vector2.ONE*.01),snappedf(u.hp(),.1)])
	return [out,purse(0).minerals,purse(1).minerals,works.stats[0].damage,works.stats[1].damage]

func match_()->Array:
	begin(2,7)
	for k in 2:
		Bot.join(sim,k,"medium",11+k,"rush")
		rich(k,600,0)
		raise(k,"powerplant")
		raise(k,"turret",hq(k).at+hq(k).get_meta("front")*22.)
		raise(k,"radar")
	go_on(240.)
	var out=print_of()
	await close()
	return out

func check_repeat():
	var a=await match_()
	var b=await match_()
	ok("one seed gives one match, turrets and radars in it",a==b,"%d and %d units"%[a[0].size(),b[0].size()])

# ---------- what every building goes through: drones, the fog, the blasts of a side that is out ----------
const THREE=["turret","radar","outpost"]
func check_life():
	await never_scouted()
	await drones_mend()
	await in_the_fog()
	await blown_up()

func drones_mend():
	for type in THREE:
		begin()
		disarm(1)
		sim.explored=func(_team,_p): return true
		var b=raise(0,type)
		b.hp_left=b.full*.6
		b.seen_hp=b.hp_left
		var far:float=b.at.distance_to(hq(0).at)
		go_on(90.,func(): return b.hp_left>=b.full-.5)
		ok("the drones of the headquarters mend a hurt %s"%type,b.hp_left>=b.full-.5,"%d of %d, %d m from the headquarters, after %d s"%[int(b.hp_left),int(b.full),int(far),int(sim.clock)])
		await close()

# Nobody has been there: what the screen draws, what the corner map marks and what the bot knows of the other side.
func never_scouted():
	begin()
	sim.explored=func(_team,_p): return true
	var theirs={}
	var skip=[]
	for type in THREE:
		var b=raise(1,type,null,skip)
		theirs[type]=b
		skip.append(works.build.cell_of(b.at))
	var bot=Bot.join(sim,0,"medium",3,"economy")
	bot.judged=1e9
	var scout_=[INF]
	go_on(8.,Callable(),func(): for u in sim.units_of(0): for b in theirs.values(): scout_[0]=minf(scout_[0],u.pos().distance_to(b.at)))
	# the code of the screen itself (ui/sight.gd), fed with the fog of this match
	var screen=Screen.new()
	screen.sim=sim
	screen.me=0
	screen.view={"vision":sim.vision}
	screen.senses=sim.parts.filter(func(q): return q.get_script()==Senses)[0]
	screen.show_units()
	bot.view.refresh()
	for type in THREE:
		var b=theirs[type]
		var said={"seen":sim.visible_to(0,b),"remembered (the dot on the corner map)":sim.vision.remembered(0).has(b.id),"drawn on the screen":b.body.visible,
			"known to the bot":bot.view.seen.has(b) or bot.view.foe_buildings().any(func(q): return q.pos==b.at)}
		ok("their %s that nobody has scouted: not seen, not drawn, not on the map, unknown to the bot"%type,not said.values().has(true),"%s; the nearest of mine came within %d m"%[said,int(scout_[0])])
	screen.free()
	await close()

func in_the_fog():
	begin()
	disarm(0)
	disarm(1)
	sim.explored=func(_team,_p): return true
	var theirs={}
	var skip=[]
	for type in THREE:
		var b=raise(1,type,null,skip)
		theirs[type]=b
		skip.append(works.build.cell_of(b.at))
	go_on(1.)
	# asked before any scout goes: one sent to the first may catch sight of the next
	var dark={}
	for type in THREE: dark[type]=not sim.visible_to(0,theirs[type]) and not sim.vision.remembered(0).has(theirs[type].id)
	for type in THREE:
		var b=theirs[type]
		var unseen:bool=dark[type]
		var scout=tank(0,b.at+b.at.direction_to(hq(0).at)*(b.half+9.),"wasp")
		sim.drill.start(scout,{"type":"hold"})
		# the turret of theirs would shoot it before it has looked
		scout.body.max_hp=1e6
		scout.body.hp=1e6
		go_on(1.)
		var seen:bool=sim.visible_to(0,b)
		kill(scout)
		go_on(5.)
		ok("their %s: unseen in the fog, seen by a scout, remembered when he is gone"%type,unseen and seen and not sim.visible_to(0,b) and sim.vision.remembered(0).has(b.id),"unseen %s, seen %s"%[unseen,seen])
	await close()
	# and each sees for its own side: nothing else of the side stands near
	for type in THREE:
		begin()
		disarm(0)
		disarm(1)
		sim.explored=func(_team,_p): return true
		var d=far_ore()
		# far from the base, wherever the rules would let it stand
		var b=put(0,type,cell("outpost",0,d.at+d.at.direction_to(hq(0).at)*(d.r+9.)))
		var out:Vector2=b.at+b.at.direction_to(hq(1).at)*(b.half+10.)
		var foe=tank(1,out)
		sim.drill.start(foe,{"type":"hold"})
		go_on(.6)
		var seen:bool=sim.visible_to(0,foe)
		sim.fall(b)
		go_on(5.)
		ok("own %s sees the enemy beside it, and not once it is gone"%type,seen and not sim.visible_to(0,foe),"%d m from the headquarters, seen %s then %s"%[int(b.at.distance_to(hq(0).at)),seen,sim.visible_to(0,foe)])
		await close()

# Four players, every one for itself: one headquarters falls and the match goes on.
func blown_up():
	await world.change("four")
	var l=Lobby.new()
	l.set_faction(0,"green")
	for i in l.maps.size(): if l.maps[i].id=="four": l.map=i
	l.preset("ffa")
	for i in l.maps.size(): if l.maps[i].id=="four": l.map=i
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel",0,l.sides().duplicate(true))
	s.set_process(false)
	sim=s.sim
	works=sim.works
	Senses.headless(sim)
	sim.explored=func(_team,_p): return true
	var theirs={}
	var skip=[]
	for type in THREE:
		purse(1).tier=2
		var b=raise(1,type,null,skip)
		if b:
			theirs[type]=b
			skip.append(works.build.cell_of(b.at))
	var turret_=theirs.get("turret")
	var watcher=null
	if turret_:
		var p:Vector2=sim.field.settle(turret_.at+turret_.at.direction_to(Vector2.ZERO)*12.,3.)
		watcher=tank(0,p,"mammoth")
		sim.drill.start(watcher,{"type":"hold"})
	go_on(.04)
	var whole:float=watcher.hp() if watcher else 0.
	sim.hurt(sim.bases[1],1e9)
	go_on(.04)
	var hurt_before:float=whole-watcher.hp() if watcher else -1.
	go_on(5.)
	for type in THREE:
		ok("a side is out: its %s blows up with the rest"%type,theirs.has(type) and not theirs[type].alive and sim.winner<0,"stood %s"%theirs.has(type))
	ok("and till its turn the turret of the gone side shoots nobody",watcher!=null and watcher.hp()==whole,"%d of %d, %.0f at once"%[int(watcher.hp()) if watcher else -1,int(whole),hurt_before])
	await close()

# ---------- the pairs of the three buildings (laboratory, then every building is rebuilt) ----------
const HALVES={"turret":["turret_light","turret_heavy"],"radar":["radar_far","radar_count"],"outpost":["outpost_fast","outpost_plot"]}
func check_pairs():
	await bought()
	await against_hulls()
	await heard_farther_and_counted()
	await wider_land()
	await bot_takes()

# The half is in force on this building without the walk through the laboratory.
func give(b,half:String):
	works.tech.sides[b.team].done[half]=true
	works.tech.sides[b.team].half[b.kind]=half
	b.job.fit=half
	if b.kind=="outpost": sim.posts.fitted(b)

func bought():
	begin()
	disarm(1)
	sim.explored=func(_team,_p): return true
	rich(0,2000,200)
	var items:Dictionary=works.tech.view(0).items
	var all=[]
	for type in HALVES: all.append_array(HALVES[type])
	ok("six halves in the section of buildings, 20 elements and 40 s each",all.all(func(id): return items.has(id) and items[id].section=="buildings" and items[id].price.elements==20 and items[id].price.minerals==0 and int(items[id].time)==40),str(all.filter(func(id): return not items.has(id))))
	ok("each has a name, words for its card and a picture",all.all(func(id): var f=Study.face(items[id]); return f.title!=id and f.what!="" and not "{" in f.what and Look.drawn(id,40)!=null),str(all.map(func(id): return Study.face(items[id]).what)))
	var lab=raise(0,"laboratory")
	raise(0,"powerplant")
	var t=raise(0,"turret")
	var radar=raise(0,"radar")
	var said=issue([lab],{"type":"study","what":"turret_heavy"})
	go_on(60.,func(): return works.tech.known(0,"turret_heavy"))
	ok("studied in the laboratory, the other half is lost for good",said.reason=="" and works.tech.known(0,"turret_heavy") and works.tech.view(0).items.turret_light.state=="lost",said.reason)
	var fit:Dictionary=works.tech.unit_view(t).get("fit",{})
	ok("the turret may be rebuilt with it, the radar has nothing yet",fit.get("state","")=="ready" and int(fit.price.minerals)==50 and int(fit.time)==20 and not works.tech.unit_view(radar).has("fit"))
	var had:float=purse(0).minerals
	said=issue([t],{"type":"refit"})
	var paid:float=had-purse(0).minerals
	go_on(12.)
	var early:String=works.tech.fit(t)
	go_on(10.)
	ok("50 minerals and 20 s on the building",said.reason=="" and is_equal_approx(paid,50.) and early=="" and works.tech.fit(t)=="turret_heavy","%s, paid %d"%[said.reason,int(paid)])
	said=issue([radar],{"type":"pace","to":1})
	ok("the radar, which lives on energy, may be driven faster",said.reason=="" and int(radar.job.get("pace",0))==1,said.reason)
	await close()

# Twenty seconds of fire on a machine of this hull.
func fire_at(half:String,hull:String)->float:
	begin()
	var t=post()
	t.full=1e9
	t.hp_left=1e9
	t.seen_hp=1e9
	if half!="": give(t,half)
	var u=tank(1,t.at+hq(0).get_meta("front")*16.,hull)
	u.body.max_hp=1e6
	u.body.hp=1e6
	sim.drill.start(u,{"type":"hold"})
	var out=harm(u,20.)
	await close()
	return out

func against_hulls():
	var light=[await fire_at("","wasp"),await fire_at("turret_light","wasp"),await fire_at("turret_heavy","wasp")]
	var heavy=[await fire_at("","mammoth"),await fire_at("turret_light","mammoth"),await fire_at("turret_heavy","mammoth")]
	ok("against light: a Wasp takes a third more, a Mammoth as before",light[1]>light[0]*1.2 and absf(heavy[1]-heavy[0])<heavy[0]*.1,"Wasp %d -> %d, Mammoth %d -> %d"%[int(light[0]),int(light[1]),int(heavy[0]),int(heavy[1])])
	ok("against heavy: the other way round",heavy[2]>heavy[0]*1.2 and absf(light[2]-light[0])<light[0]*.1,"Mammoth %d -> %d, Wasp %d -> %d"%[int(heavy[0]),int(heavy[2]),int(light[0]),int(light[2])])

func heard_farther_and_counted():
	begin()
	var r=post("radar",14.)
	var base_:float=sim.posts.ring(r)
	var far=dummy(r.at+r.at.direction_to(hq(1).at)*base_*1.12)
	go_on(10.)
	var before:int=sim.posts.blips_of(0).size()
	give(r,"radar_far")
	go_on(5.)
	# a dot lasts 4 s and the radar listens every 3: for a second the old dot of a machine fades beside the new one
	var dots:Array=sim.posts.blips_of(0)
	var times={}
	for q in dots: times[q.time]=times.get(q.time,0)+1
	ok("one machine, one dot a sounding, all where it stands",not dots.is_empty() and dots.all(func(q): return q.at.distance_to(far.pos())<1.) and times.values().all(func(n): return n==1),"%d dots of %d soundings"%[dots.size(),times.size()])
	ok("far ears: a machine past the old ring is heard",before==0 and not sim.posts.blips_of(0).is_empty() and sim.posts.ring(r)>base_*1.2,"ring %d -> %d, heard %d -> %d"%[int(base_),int(sim.posts.ring(r)),before,sim.posts.blips_of(0).size()])
	ok("and the dashed circle grows with it",is_equal_approx(Reach.bands(sim,"radar",r)[1][0],sim.posts.ring(r)))
	ok("a radar that does not count names no number",sim.posts.tally_of(0).is_empty())
	kill(far)
	await close()
	begin()
	r=post("radar",14.)
	give(r,"radar_count")
	var words=[]
	sim.alarm.connect(func(team,_p,text): if team==0 and text.begins_with("Радар"): words.append(text))
	var toward:Vector2=r.at.direction_to(hq(1).at)
	for i in 6: dummy(r.at+toward*(80.+(i/3)*7.)+Vector2(-toward.y,toward.x)*(i%3-1)*8.)
	go_on(6.)
	var q:Dictionary=sim.posts.tally_of(0)
	ok("counting: about how many are coming, said aloud and by the dots",not q.is_empty() and q.n==7 and not words.is_empty() and words[0].ends_with("около 7"),"%s, %s"%[q.get("n",0),str(words)])
	await close()

# Cells of the own floor round the building, within ten cells of it.
func land(b)->int:
	var n=0
	for x in range(-10,11):
		for y in range(-10,11):
			if sim.traits.own_ground(0,b.at+Vector2(x,y)*4.): n+=1
	return n

func far_post():
	begin()
	disarm(1)
	sim.explored=func(_team,_p): return true
	var d=far_ore()
	var b=raise(0,"outpost",d.at+d.at.direction_to(hq(0).at)*(d.r+9.))
	go_on(40.)
	return b

func wider_land():
	var b=far_post()
	var plain=land(b)
	go_on(30.)
	ok("an outpost as built has its ground and it stands still",plain>0 and land(b)==plain,"%d cells"%plain)
	give(b,"outpost_plot")
	go_on(.2)
	var at_once=land(b)
	ok("a ready plot: the land is there at once",at_once>plain*1.3,"%d -> %d cells"%[plain,at_once])
	sim.fall(b)
	go_on(30.)
	ok("and it goes with the outpost",land(b)==0,"%d cells"%land(b))
	await close()
	b=far_post()
	give(b,"outpost_fast")
	go_on(.2)
	var soon=land(b)
	var dipped=[1e9]
	go_on(20.,Callable(),func(): dipped[0]=minf(dipped[0],land(b)))
	var later=land(b)
	ok("wide land: it grows, without losing what it had, to more than the plot",dipped[0]>=plain and soon<at_once and later>at_once,"%d at once, never under %d, %d in 20 s (plot %d)"%[soon,int(dipped[0]),later,at_once])
	await close()

func bot_takes():
	begin()
	disarm(1)
	var bot=Bot.join(sim,0,"medium",3,"economy")
	raise(0,"powerplant")
	var t=raise(0,"turret")
	go_on(3.)
	var wishes:Array=bot.study.wishes()
	var half:String=bot.study.half_of("turret")
	ok("the bot wants the half of a turret it has, not of a radar it has not",half in wishes and not HALVES.radar.any(func(id): return id in wishes),str(wishes.slice(-3)))
	works.tech.learn(0,half)
	rich(0,1000,0)
	go_on(60.,func(): return works.tech.fit(t)==half)
	ok("and rebuilds the turret with it",works.tech.fit(t)==half,works.tech.fit(t))
	await close()
