extends "res://rts/tests/kit.gd"
# Short, symmetric contract; use ordinary Godot/game objects, never a full match.
const Bot=preload("res://rts/bot/bot.gd")
const War=preload("res://rts/bot/war.gd")
const Senses=preload("res://rts/senses.gd")
const Rules=preload("res://rts/rules.gd")

func _initialize(): go.call_deferred()

func go():
	await stage()
	open("duel")
	ok("switch is OFF without overlay",not sim.econ.k4.finish_hq.on)
	# Use the actual JSON parser, not GDScript integer literals. Rules.merge replaces the array as is.
	for seat in [0,1]:
		var over=JSON.parse_string('{"economy":{"k4":{"finish_hq":{"on":true,"teams":[%d]}}}}'%seat)
		var merged=Rules.all()
		ok("JSON seat %d merges"%seat,Rules.merge(merged,over,"")=="")
		var q:Dictionary=merged.economy.k4.finish_hq
		ok("JSON seat %d enables exactly that seat"%seat,War.finish_team_enabled(q,seat,2) and not War.finish_team_enabled(q,1-seat,2))
	var both=JSON.parse_string('{"on":true,"teams":[]}')
	ok("empty JSON seat list means both",War.finish_team_enabled(both,0,2) and War.finish_team_enabled(both,1,2))
	var off=JSON.parse_string('{"on":false,"teams":[0,1]}')
	ok("OFF overrides JSON seat list",not War.finish_team_enabled(off,0,2) and not War.finish_team_enabled(off,1,2))
	for raw in ['["0"]','[0.5]','[-1]','[2]','[true]','[null]','[0,"1"]','[0,2]','null','"0"']:
		var invalid=JSON.parse_string('{"on":true,"teams":%s}'%raw)
		ok("malformed mask fails closed "+raw,not War.finish_team_enabled(invalid,0,2) and not War.finish_team_enabled(invalid,1,2))
	await close()
	for team in [0,1]:
		open("duel")
		Senses.headless(sim)
		await check_side(team)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func check_side(team:int):
	var label="s%d "%team
	var foe=hq(1-team)
	# Exercise the real order gate and current visibility, with deliberate visibility fixtures.
	sim.sight=func(_team,_u): return true
	var bot=Bot.new(sim,team,"hard",5,"rush")
	var war=bot.war
	var q:Dictionary=sim.econ.k4.finish_hq
	q.on=false
	q.teams=[]
	foe.hp_left=foe.full*.19
	bot.view.refresh()
	ok(label+"without near tanks the HQ push is not eligible",not bot.view.of("tank").any(func(u): return u.pos().distance_to(foe.at)<=float(q.near_m)))
	q.on=true
	ok(label+"no near tank means no trigger",not war.finish_step())
	var own_hq=hq(team)
	var own_front:Vector2=own_hq.get_meta("front")
	var far=sim.spawn_tank(team,["wasp","smoky",0,0],sim.field.settle(own_hq.at+own_front*28.,2.5),own_front)
	ok(label+"fixture with distant reinforcement",far!=null and far.pos().distance_to(foe.at)>float(q.near_m))
	var front:Vector2=foe.get_meta("front")
	var near=sim.spawn_tank(team,["wasp","railgun",0,0],sim.field.settle(foe.at+front*23.,2.5),-front)
	ok(label+"fixture with tank in range",near!=null and near.pos().distance_to(foe.at)<=float(q.near_m))
	if near==null:
		bot.part_over()
		return
	bot.view.refresh()
	ok(label+"friendly HQ and tank cannot qualify",not bot.view.visible_enemy_hq(hq(team)) and not bot.view.visible_enemy_hq(near))
	q.on=false
	ok(label+"OFF makes no order or state change",not war.finish_step() and bot.count==0 and war.state=="hold" and war.finish_events.is_empty())
	q.on=true
	q.teams=JSON.parse_string("[%d]"%(1-team))
	ok(label+"other seat does not get the new behavior",not war.finish_step() and war.finish_events.is_empty())
	q.teams=JSON.parse_string("[%d]"%team)
	# Cached view includes the HQ, but a fresh lookup denies visibility.
	sim.sight=func(_team,_u): return false
	ok(label+"cached HQ alone cannot trigger",not war.finish_step() and war.finish_events.is_empty())
	sim.sight=func(_team,_u): return true
	bot.view.refresh()
	foe.hp_left=foe.full*.21
	ok(label+"above threshold cannot trigger",not war.finish_step())
	foe.hp_left=foe.full*.2
	var workers=bot.view.of("harvester")+bot.view.of("builder")
	var before=workers.map(func(u): return u.order.duplicate())
	war.scout=near.id
	war.grab.squad[near.id]=true
	war.raiders[near.id]=999.
	war.step()
	var guns=bot.view.of("tank")
	ok(label+"at threshold every available tank receives HQ attack",war.finish_target==foe and guns.size()>1 and guns.all(func(u): return war.finish_ordered(u)))
	ok(label+"detachments recalled, workers untouched",war.scout==-1 and war.grab.squad.is_empty() and war.raiders.is_empty() and workers.map(func(u): return u.order)==before)
	ok(label+"journal includes current sight and accepted orders",war.finish_events.size()==2 and war.finish_events[0].visible and war.finish_events[1].accepted==guns.size())
	var count=bot.count
	sim.clock+=1.
	ok(label+"no reissue of a still-valid attack",war.finish_step() and bot.count==count)
	# The hard focus module must not swap the assault target to a nearby defender.
	var other=sim.spawn_tank(1-team,["wasp","smoky",0,0],sim.field.settle(near.pos()+Vector2(7.,0.),2.5),Vector2.DOWN)
	bot.view.refresh()
	bot.focus.step(2.)
	ok(label+"focus does not retarget HQ",bot.count==count and guns.all(func(u): return war.finish_ordered(u)))
	if other!=null: sim.fall(other)
	# Real weapon/damage path. No bot stepping; give the engines time to drive/aim/shoot.
	var hp:float=foe.hp_left
	run(18.,func(): return not foe.alive or foe.hp_left<hp-1.)
	ok(label+"direct attack reaches and damages HQ",foe.hp_left<hp-1. or not foe.alive)
	# At the first confirmed hit the HQ should still stand. Then test loss of vision and release.
	if foe.alive:
		sim.sight=func(_team,_u): return false
		sim.clock+=2.
		war.finish_step()
		ok(label+"lost sight ends commitment and hides current HP",war.finish_target==null and war.finish_events[-1].reason=="no_current_sight" and war.finish_events[-1].hp==null and not guns.any(func(u): return u.order.type=="attack" and u.order.get("target")==foe))
		# Reacquire on new sight, then simulate lack of further HP progress. The retry window blocks stale pushes.
		sim.sight=func(_team,_u): return true
		sim.clock+=float(q.retry_s)+1.
		bot.view.refresh()
		foe.hp_left=foe.full*.19
		ok(label+"can reacquire after cooldown and fresh vision",war.finish_step() and war.finish_target==foe)
		sim.clock+=float(q.stall_s)+1.
		war.finish_step()
		ok(label+"no progress ends the push",war.finish_target==null and war.finish_events[-1].reason=="no_progress")
		sim.clock+=2.
		ok(label+"no immediate re-entry on stalled target",not war.finish_step())
	else:
		ok(label+"fixture survives a single damage observation",false)
	bot.part_over()
