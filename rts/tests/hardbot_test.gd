extends "res://rts/tests/kit.gd"
# The hard bot (brief 95): every part of it is measured with it and without it.
# auto/run.ps1 check_hardbot [rules|eager|focus, comma separated]
# checkseries_hard <map>.<half>: matches against the medium one, only on GitHub ("check.sh <branch> checkseries_hard").
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Focus=preload("res://rts/bot/focus.gd")
const Match=preload("res://rts/match.gd")
const STEP=.04
const PAIRS=[["cyan","green"],["cyan","yellow"],["cyan","purple"],["green","yellow"],["green","purple"],["yellow","purple"]]

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var parts=Array(args[0].split(",")) if args.size()>0 and args[0]!="" else ["rules","eager","focus"]
	if "." in parts[0]: map_name=parts[0].split(".")[0]
	await stage()
	for name in parts:
		print("  ---- ",name)
		if name.begins_with("p-"): await plain_chain(name.substr(2))
		elif name.begins_with("c-"): await chain(name.substr(2))
		elif name.begins_with("none-"): await none(int(name.split("-")[1]))
		elif name=="left": await left()
		elif "." in name: await series(int(name.split(".")[1]))
		else: await call("check_"+name)
	print("END PASS ",passed," BAD ",failed)
	quit()

func begin(seed_:=1):
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)

func go_on(seconds:float,each:=Callable()):
	var until=sim.clock+seconds
	while sim.clock<until and sim.winner<0:
		sim.step(STEP)
		if each.is_valid(): each.call()

func untouchable(team:int):
	var u=hq(team)
	u.full=1e9
	u.hp_left=1e9
	u.seen_hp=1e9

# ---------- the levels ----------
func check_rules():
	begin()
	var parts=func(name:String):
		var b=Bot.new(sim,1,name,1)
		return [b.level,b.eager!=null,b.focus!=null,int(b.cfg.apm),int(b.cfg.get("builders",1))]
	var medium:Array=parts.call("medium")
	var easy:Array=parts.call("easy")
	ok("the medium and the easy one have no part of the hard one",medium==["medium",false,false,120,1] and easy==["easy",false,false,40,1],"%s %s"%[medium,easy])
	var hard:Array=parts.call("hard")
	ok("the hard one is eager and gathers its fire: 180 orders a minute and two builders",hard==["hard",true,true,180,2],str(hard))
	ok("a part is switched off by name",parts.call("hard-eager")==["hard",false,true,120,1] and parts.call("hard-focus")==["hard",true,false,180,2],"%s %s"%[parts.call("hard-eager"),parts.call("hard-focus")])
	ok("the lobby lets the hard one be chosen",not Lobby.soon("hard"))
	# a setting given to the medium one later reaches the hard one too: base.gd asks for some of them without a default
	var levels:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://rts/bot/bot.json")).levels
	var missing:Array=levels.medium.keys().filter(func(key): return not levels.hard.has(key))
	ok("the hard one has every setting of the medium one",missing.is_empty(),str(missing))
	await close()

# ---------- money does not lie (item 1) ----------
# Side 0 of the level against the medium one, the headquarters of both out of harm's way, fifteen minutes.
func household(level:String,seed_:int)->Dictionary:
	begin(seed_)
	untouchable(0)
	untouchable(1)
	if look_now: seen_state={"own":own_state(),"prices":open_prices(),"kids":kids()}
	var bot=Bot.join(sim,0,level,seed_)
	bot.war=WarOld.new(bot)          # the war module of before d0bdd23: its chained matches are the ones that differed
	Bot.join(sim,1,"medium",seed_)
	var out={"idle":0.,"time":0.,"banked":[],"held":0.,"apm":0.,"tanks":0,"sped":0,"over":0,"peak":0.}
	var mark=[1.,60.]
	go_on(900.,func():
		if sim.clock<mark[0]: return
		mark[0]+=1.
		for f in of("factory"):
			if f.progress<1.: continue
			out.time+=1.
			if f.job.queue.is_empty(): out.idle+=1.
		if sim.clock>=mark[1]:
			mark[1]+=60.
			out.banked.append(int(purse(0).minerals)))
	# in hand on average from the fifth to the tenth minute
	for m in range(4,10): out.held+=out.banked[m]/6.
	out.tanks=works.stats[0].tanks
	out.apm=bot.count/(sim.clock/60.)
	out.sped=bot.eager.sped if bot.eager else 0
	out.over=bot.over[0]
	out.peak=bot.own_peak/1000.
	await close()
	return out

func check_eager():
	var sums={}
	for level in ["hard","hard-eager"]:
		var sum={"idle":0.,"time":0.,"held":0.,"tanks":0,"money":[],"apm":0.,"sped":0,"over":0,"peak":0.}
		for seed_ in [1,2]:
			# a new stage for every match: what one leaves on it changes the next
			world.queue_free()
			await process_frame
			await process_frame
			await stage()
			var q:Dictionary=await household("hard-eager",seed_)
			sum.idle+=q.idle
			sum.time+=q.time
			sum.held+=q.held*.5
			sum.tanks+=q.tanks
			sum.money.append(q.banked)
			sum.apm+=q.apm*.5
			sum.sped+=q.sped
			sum.over+=q.over
			sum.peak=maxf(sum.peak,q.peak)
		sums[level]=sum
		print("  %s: gates idle %.1f %%, minerals in hand in minutes 5-10 %d, tanks %d, orders/min %.0f, speed orders %d, thinking over 4 ms %d, peak %.1f ms"%[level,100.*sum.idle/maxf(1.,sum.time),sum.held,sum.tanks,sum.apm,sum.sped,sum.over,sum.peak])
		print("  minerals by minute: ",sum.money)
	var with_:Dictionary=sums["hard"]
	var without:Dictionary=sums["hard-eager"]
	var idle=func(q): return 100.*q.idle/maxf(1.,q.time)
	# two matches: Windows and Linux play the same code into different ones, 6.7 and 8.9 % on the same commit, so the line
	# is above that spread and the part is held to what it does against itself switched off
	ok("with it the gates stand idle less than 11 % of the time and a third less than without",idle.call(with_)<11. and idle.call(with_)<idle.call(without)*.67,"%.1f %% against %.1f %% without"%[idle.call(with_),idle.call(without)])
	# the mean of minutes 5-10, not one instant: the purse swings by hundreds in a minute, at the tenth alone 5 pairs of 12 were red
	ok("with it less than 250 minerals lie in hand on average from the fifth to the tenth minute",with_.held<250.,"%d against %d without"%[with_.held,without.held])
	ok("and more tanks are made",with_.tanks>without.tanks,"%d against %d"%[with_.tanks,without.tanks])

# ---------- gathered fire (item 3) ----------
# Two equal squads, one of them gathers its fire; then the same from the other side. What is left tells who won.
func duel(side:int,seed_:int,gathers:bool)->Dictionary:
	begin(seed_)
	untouchable(0)
	untouchable(1)
	var bot=Bot.new(sim,side,"hard",seed_)
	var from:Array=[sim.field.settle(hq(0).at.lerp(hq(1).at,.34),4.),sim.field.settle(hq(0).at.lerp(hq(1).at,.66),4.)]
	for u in sim.units_of(0)+sim.units_of(1): if u.combat(): sim.fight.damage(u.body,1e9,null)      # sim.hurt leaves a tank alone
	for team in 2:
		var dir:Vector2=(from[1-team]-from[team]).normalized()
		for i in 10:
			var kit=[["hunter","smoky",1,1],["viking","smoky",1,1],["hornet","railgun",1,1],["hunter","smoky",1,1],["viking","isida",1,1]][i%5]
			var at:Vector2=from[team]-dir*float(i/5)*6.+dir.orthogonal()*(i%5-2)*6.
			sim.spawn_tank(team,kit,sim.field.settle(at,2.5),dir)
	var think=[0.,0.]
	var until=sim.clock+150.
	while sim.clock<until:
		sim.step(STEP)
		think[0]-=STEP
		think[1]-=STEP
		if think[0]<=0.:
			think[0]=.5
			bot.view.refresh()
		bot.view.seen=bot.view.seen.filter(func(u): return u.alive)
		if gathers: bot.focus.step(STEP)
		if think[1]>0.: continue
		think[1]=1.
		var alive=[0,0]
		for team in 2:
			var tanks=sim.units_of(team).filter(func(u): return u.kind=="tank" and u.alive)
			alive[team]=tanks.size()
			var idle=tanks.filter(func(u): return u.order.type=="idle")
			var foes=sim.units_of(1-team).filter(func(u): return u.kind=="tank" and u.alive)
			if idle and foes: issue(idle,{"type":"attack_move","point":foes[0].pos()},false,team)
		if alive[0]==0 or alive[1]==0: break
	var out={"mine":sim.army_of(side),"theirs":sim.army_of(1-side),"killed":works.stats[1-side].lost,"lost":works.stats[side].lost,"volleys":bot.focus.volleys}
	out.won=int(out.mine>out.theirs)
	await close()
	return out

func check_focus():
	var sums={}
	for gathers in [true,false]:
		var sum={"won":0,"mine":0.,"theirs":0.,"killed":0,"lost":0,"volleys":0}
		for side in 2:
			for seed_ in range(1,11):
				var q:Dictionary=await duel(side,seed_,gathers)
				for k in sum: sum[k]+=q[k]
		sums[gathers]=sum
		print("  gathered fire %s: won %d of 20, value left %d against %d, destroyed %d, lost %d, volleys %d"%[gathers,sum.won,sum.mine,sum.theirs,sum.killed,sum.lost,sum.volleys])
	var a:Dictionary=sums[true]
	ok("with it the side gets the better of an equal squad: more is left and more is destroyed than lost",a.mine>a.theirs and a.killed>a.lost and a.volleys>0,"%d against %d, %d for %d"%[a.mine,a.theirs,a.killed,a.lost])
	ok("and more than the same side gets without it",a.mine-a.theirs>sums[false].mine-sums[false].theirs,"%d against %d without"%[a.mine-a.theirs,sums[false].mine-sums[false].theirs])

# ---------- matches against the medium one ----------
# One half of the six pairs of factions; the hard one takes each side in turn.
func series(half:int):
	for i in range(half*3,half*3+3):
		var pair:Array=PAIRS[i]
		var side=i%2
		var seed_=95+i
		Match.forced=pair if side==0 else [pair[1],pair[0]]
		begin(seed_)
		var levels=["medium","medium"]
		levels[side]="hard"+(OS.get_environment("RTS_HARD_OFF") if OS.has_environment("RTS_HARD_OFF") else "")
		var bots=[Bot.join(sim,0,levels[0],seed_),Bot.join(sim,1,levels[1],seed_)]
		var started=Time.get_ticks_msec()
		var dug=[0,0]
		sim.unit_gone.connect(func(u): if u.kind=="harvester": dug[u.team]+=1)
		go_on(1800.)
		var who="hard" if sim.winner==side else ("medium" if sim.winner==1-side else "nobody")
		var h=bots[side]
		print("  GAME map=%s hard=%s medium=%s side=%d winner=%s at=%d tanks=%d/%d lost=%d/%d damage=%d/%d harvesters_lost=%d/%d thinking_peak=%.1f over4ms=%d wall=%d"%[map_name,pair[0],pair[1],side,who,sim.clock,
			works.stats[side].tanks,works.stats[1-side].tanks,works.stats[side].lost,works.stats[1-side].lost,works.stats[side].damage,works.stats[1-side].damage,
			dug[side],dug[1-side],h.own_peak/1000.,h.over[0],(Time.get_ticks_msec()-started)/1000])
		ok("match %d is played out"%i,sim.clock>0.,who)
		await close()

# ---------- probe: the same measure without the eagerness, more seeds, each on a new stage ----------
func none(block:int):
	for k in 4:
		world.queue_free()
		await process_frame
		await process_frame
		await stage()
		var seed_=block*4+k+1
		var q:Dictionary=await household("hard-eager",seed_)
		print("  NONE seed=%d held=%d banked=%s"%[seed_,q.held,str(q.banked)])
	ok("probe played",true)

# ---------- probe: what a match leaves on the stage ----------
func snap()->Dictionary:
	var f=sim.field
	var map=world.map
	var d={}
	for name in ["room","bare","cover"]: d["field."+name]=hash(f.get(name))
	for name in ["paths","bare_paths"]:
		var g=f.get(name)
		var shut=[]
		var price=[]
		for x in range(-f.span,f.span+1):
			for y in range(-f.span,f.span+1):
				var c=Vector2i(x,y)
				shut.append(g.is_point_solid(c))
				price.append(g.get_point_weight_scale(c))
		d[name+".shut"]=hash(shut)
		d[name+".price"]=hash(price)
	d["field.flipped"]=f.flipped
	for name in ["solid","fast","ground_kind","plain","wet","heights"]:
		if name in map: d["map."+name]=hash(map.get(name))
	d["map.ores order"]=hash(map.ores.map(func(o): return o.at))
	d["map.ores"]=hash(map.ores.map(func(o): var c=o.duplicate(); c.erase("node"); return str(c)))
	d["map.trees"]=hash(str(map.trees))
	d["map.bushes"]=hash(str(map.bushes))
	d["map.wrecks"]=map.wrecks.size()
	d["map.data"]=hash(str(map.data))
	d["stage children"]=world.get_child_count()
	d["map children"]=map.get_child_count() if map is Node else -1
	d["stage.units"]=world.units.map(func(u): return str(u.global_position if u.is_inside_tree() else u.position)+str(u.visible)).hash()
	d["nodes"]=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	return d

func played(seed_:int,label:String):
	var q:Dictionary=await household("hard",seed_)
	print("  LEFT %s seed=%d held=%d banked=%s"%[label,seed_,q.held,str(q.banked)])

func fresh():
	world.queue_free()
	await process_frame
	await process_frame
	await stage()

const WarOld=preload("res://rts/bot/war_old.gd")
# the prices of the open nodes and the names of the stage's own children
func open_prices()->Dictionary:
	var out={}
	for name in ["paths","bare_paths"]:
		var f=sim.field
		var g=f.get(name)
		for x in range(-f.span,f.span+1):
			for y in range(-f.span,f.span+1):
				var c=Vector2i(x,y)
				if not g.is_point_solid(c): out[[name,c]]=g.get_point_weight_scale(c)
	return out
func kids()->Array: return world.get_children().map(func(n): return n.get_class()+":"+(n.get_script().resource_path if n.get_script() else str(n.name)))

func shot()->Dictionary:
	begin(2)
	var d={"prices":open_prices(),"kids":kids(),"snap":snap()}
	await close()
	return d

func compare(a:Dictionary,b:Dictionary,label:String):
	var n=0
	var shown=[]
	for k in a.prices:
		if b.prices.has(k) and absf(a.prices[k]-b.prices[k])>.001:
			n+=1
			if shown.size()<6: shown.append("%s %s %.2f->%.2f"%[k[0],str(k[1]*2),a.prices[k],b.prices[k]])
	var extra=b.kids.duplicate()
	for q in a.kids: extra.erase(q)
	var other=[]
	for k in a.snap: if str(a.snap[k])!=str(b.snap.get(k)) and not k.ends_with(".price"): other.append(k)
	print("  DIFF %s: open nodes with another price %d of %d %s | left on the stage %s | else %s"%[label,n,a.prices.size(),str(shown),str(extra),str(other)])

func left():
	await fresh()
	var before=await shot()
	await played(2,"new-stage")
	await fresh()
	await played(1,"first")
	compare(before,await shot(),"one match")
	await played(2,"after-one-as-the-game-does")
	await fresh()
	var was=await shot()
	await played(1,"first")
	begin(2)
	for k in was.prices: if not sim.field.get(k[0]).is_point_solid(k[1]): sim.field.get(k[0]).set_point_weight_scale(k[1],was.prices[k])
	await close()
	compare(before,await shot(),"prices put back")
	await played(2,"after-one-prices-put-back")
	await fresh()
	await played(1,"first")
	preload("res://rts/match.gd").duel_field=null
	compare(before,await shot(),"field rebuilt")
	await played(2,"after-one-field-rebuilt")
	await fresh()
	await played(1,"first")
	await world.change("duel")
	compare(before,await shot(),"world changed")
	await played(2,"after-one-world-changed")
	ok("probe played",true)

var look_now:=false
var seen_state={}
# every plain variable of the ground, the map and the match's field, hashed
func own_state()->Dictionary:
	var d={}
	for pair in [["map",world.map],["field",sim.field],["stage",world],["blocks",sim.works.blocks]]:
		for p in pair[1].get_property_list():
			if not p.usage&PROPERTY_USAGE_SCRIPT_VARIABLE: continue
			var v=pair[1].get(p.name)
			if typeof(v)==TYPE_OBJECT or typeof(v)==TYPE_CALLABLE: continue
			d[pair[0]+"."+p.name]=hash(str(v))
	return d

func chain(kind:String):
	await fresh()
	look_now=true
	await played(2,"new-stage")
	var before:Dictionary=seen_state
	look_now=false
	await fresh()
	await played(1,"first")
	if kind=="shot":
		begin(2)
		await close()
	if kind=="rebuilt": preload("res://rts/match.gd").duel_field=null
	if kind=="world": await world.change("duel")
	look_now=true
	await played(2,"after-one-"+kind)
	var diff=[]
	for k in before.own: if before.own[k]!=seen_state.own.get(k): diff.append(k)
	var n=0
	for k in before.prices: if absf(before.prices[k]-seen_state.prices.get(k,-1.))>.001: n+=1
	var extra=seen_state.kids.duplicate()
	for q in before.kids: extra.erase(q)
	print("  STATE %s: differs %s | open nodes with another price or shut %d | extra on the stage %s"%[kind,str(diff),n,str(extra)])
	ok("probe played",true)

# the chain exactly as the old check ran it: on the first stage of the process, one match after another, nothing between
func plain_chain(seeds:String):
	for i in seeds.length():
		look_now=i==seeds.length()-1
		await played(int(seeds[i]),"chain-"+seeds.substr(0,i+1))
	var open_:Array=seen_state.prices.values()
	print("  HASH %s prices %d %d own %s"%[seeds,seen_state.prices.size(),hash(str(open_)),str(seen_state.own)])
	print("  KIDS %s %d"%[seeds,seen_state.kids.size()])
	ok("probe played",true)
