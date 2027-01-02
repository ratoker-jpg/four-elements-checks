extends "res://rts/tests/kit.gd"
# Short, symmetric contract for guarded auto-choice. No full match and no bot thinking loop.
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const Rules=preload("res://rts/rules.gd")

func _initialize(): go.call_deferred()

func go():
	await stage()
	open("duel")
	ok("switch is OFF without overlay",not sim.econ.k4.bot_ore_visibility.on)
	ok("per-seat overlay accepted",Rules.merge(Rules.all(),{"economy":{"k4":{"bot_ore_visibility":{"on":true,"teams":[0]}}}},"")=="")
	await close()
	for team in [0,1]:
		open("duel")
		Senses.headless(sim)
		check_side(team)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func pick(dep,u):
	var got:Array=dep.choose(u)
	return got[0] if got else null

# Two reachable, distant ore candidates, well apart so a threat at the first does not threaten the second.
# This is a fixture of the ranked list, not a change to any match map or its economy.
func candidates(team:int,u,dep)->Array:
	var found=[]
	for pair in dep.ranked(team):
		var d=pair[1]
		if d.dead or d.endless or pair[0]>=10000. or d.at.distance_to(hq(team).at)<dep.HOME: continue
		if not dep.room(d,u) or not dep.spot(d,u).is_finite(): continue
		if found.is_empty():
			found.append(pair)
		elif d.at.distance_to(found[0][1].at)>2.*dep.WATCH+4.:
			found.append(pair)
			break
	return found

func check_side(team:int):
	var label="s%d "%team
	var dep=works.deposits
	var h=of("harvester",team)[0]
	var q:Dictionary=sim.econ.k4.bot_ore_visibility
	var other=1-team
	issue([h],{"type":"stop"},false,team)
	var pair=candidates(team,h,dep)
	ok(label+"fixture: two reachable far deposits",pair.size()==2)
	if pair.size()!=2: return
	var first=pair[0][1]
	var second=pair[1][1]
	dep.ranked_cache[team]=pair
	# Visibility is deliberately controlled in the fixture, independent of the test map fog stepping.
	var known=[]
	var lit=[false]
	sim.explored=func(_team,p): return p in known
	sim.sight=func(_team,_u): return lit[0]
	dep.bold[team]=true
	dep.careful=true
	q.on=false
	q.teams=[]
	ok(label+"OFF: legacy bold still takes unscouted ore",not dep.scouted(team,first) and pick(dep,h)==first)
	q.merge(JSON.parse_string('{"on":true,"teams":[%d]}'%other),true)
	ok(label+"parsed JSON mask: opposite seat remains legacy",not dep.bot_visibility_enabled(team) and pick(dep,h)==first)
	q.merge(JSON.parse_string('{"on":true,"teams":[%d]}'%team),true)
	ok(label+"parsed JSON own integer seat: no unscouted ore",dep.bot_visibility_enabled(team) and pick(dep,h)==null)
	q.teams=JSON.parse_string('["%d"]'%team)
	ok(label+"numeric string seat refused",not dep.bot_visibility_enabled(team) and pick(dep,h)==first)
	q.teams=JSON.parse_string('[%d,1.5]'%team)
	ok(label+"fractional seat invalidates mask",not dep.bot_visibility_enabled(team) and pick(dep,h)==first)
	q.teams=JSON.parse_string('[%d,%d]'%[team,sim.sides.size()])
	ok(label+"out-of-range seat invalidates mask",not dep.bot_visibility_enabled(team) and pick(dep,h)==first)
	q.teams=JSON.parse_string('[%d,-1]'%team)
	ok(label+"negative seat invalidates mask",not dep.bot_visibility_enabled(team) and pick(dep,h)==first)
	q.teams=JSON.parse_string('[%d,true]'%team)
	ok(label+"boolean seat invalidates mask",not dep.bot_visibility_enabled(team) and pick(dep,h)==first)
	q.teams=JSON.parse_string('[%d]'%team)
	ok(label+"valid parsed mask is active again",dep.bot_visibility_enabled(team) and pick(dep,h)==null)
	dep.careful=false
	ok(label+"ON: cannot bypass through global auto_next=false",pick(dep,h)==null)
	dep.bold.erase(team)
	ok(label+"human unchanged: global auto_next=false still uses old choice",not dep.bot_visibility_enabled(team) and pick(dep,h)==first)
	dep.careful=true
	ok(label+"human unchanged: careful auto waits",pick(dep,h)==null)
	dep.bold[team]=true
	q.teams=[]
	dep.bold[other]=true
	ok(label+"empty mask covers both computer seats",dep.bot_visibility_enabled(team) and dep.bot_visibility_enabled(other))
	dep.bold.erase(other)
	q.teams=[team]
	known.append(second.at)
	ok(label+"safe explored alternative is selected",pick(dep,h)==second)
	# A named gather may be inherited from the factory rally. On the guarded side it too must fall back.
	issue([h],{"type":"gather","point":first.at},false,team)
	works.harvest.seek(h)
	ok(label+"unscouted named rally falls back to safe explored ore",h.job.dep==second and h.order.get("dep")==null)
	issue([h],{"type":"stop"},false,team)
	known.append(first.at)
	ok(label+"both explored: normal path-ranked preference stays",pick(dep,h)==first)
	# A hidden enemy does not affect the bot's choice. Revealing the exact same enemy does.
	var front:Vector2=hq(team).get_meta("front")
	var guest=sim.spawn_tank(other,["wasp","smoky",0,0],sim.field.settle(first.at+first.at.direction_to(hq(team).at)*12.,2.5),front)
	ok(label+"fixture: enemy is near first and far from second",guest!=null and guest.pos().distance_to(first.at)<dep.WATCH and guest.pos().distance_to(second.at)>dep.WATCH)
	if guest==null: return
	ok(label+"hidden enemy is not an oracle",not sim.visible_to(team,guest) and pick(dep,h)==first)
	lit[0]=true
	ok(label+"visible threat: use known safe alternative",sim.visible_to(team,guest) and pick(dep,h)==second)
	known.erase(second.at)
	ok(label+"sole known ore unsafe: wait rather than go blind",pick(dep,h)==null)
	known.append(second.at)
	lit[0]=false
	dep.fear(team,first)
	ok(label+"own recently-fled knowledge is respected",pick(dep,h)==second)
	dep.feared.clear()
	ok(label+"after threat knowledge clears, first can be selected",pick(dep,h)==first)
	# Removal is genuine depletion. The old named target must stop being used.
	issue([h],{"type":"gather","point":first.at},false,team)
	dep.take(first,first.left)
	works.harvest.seek(h)
	ok(label+"depleted named target releases to safe alternative",first.dead and h.job.dep==second and h.order.get("dep")==null)
	# The real return-from-reactor method uses a bare gather; it must not escape the same policy.
	issue([h],{"type":"stop"},false,team)
	known.clear()
	var bot=Bot.new(sim,team,"medium",7,"economy")
	var bank=[purse(team).minerals,purse(team).elements]
	bot.clear.held[h.id]={"unit":h,"bad":[]}
	bot.clear.back_to_work()
	ok(label+"ordinary back to work order restores auto",bot.clear.held.is_empty() and h.job.auto and h.order.type=="gather")
	works.harvest.step(h,.04)
	ok(label+"no legal ore: idle with stock 3s retry, no route into fog",h.order.type=="idle" and h.job.auto and h.job.dep==null and is_equal_approx(h.job.retry,3.))
	var issued=bot.count
	known.append(second.at)
	works.harvest.step(h,1.)
	works.harvest.step(h,1.)
	ok(label+"retry does not spin or spam orders before due",h.order.type=="idle" and h.job.dep==null and bot.count==issued)
	works.harvest.step(h,1.1)
	ok(label+"newly explored safe ore resumes automatically after retry",h.order.type=="gather" and h.job.dep==second and h.job.state=="to ore" and bot.count==issued)
	issue([h],{"type":"stop"},false,team)
	known.clear()
	h.job.load=40.       # fixture: this harvester already carries part of a load
	issue([h],{"type":"gather"},false,team)
	works.harvest.step(h,.04)
	ok(label+"part load with no legal ore returns home, cargo conserved",h.job.state=="home" and is_equal_approx(h.job.load,40.))
	ok(label+"policy creates no minerals or elements",purse(team).minerals==bank[0] and purse(team).elements==bank[1])
	bot.part_over()
