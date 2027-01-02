extends "res://rts/tests/bot_test.gd"
# The scout of the bot (review 80): auto/run.ps1 check_scout [recall|blind|punish, comma separated]
#   recall   an alarm at home does not call back the one who is on his way to look at the rival
#   blind    nobody has got there: "nothing is known of him" is no reason to attack early
#   punish   somebody has, and there was nothing: then the early attack is right

func _init():
	super()
	parts=["recall","blind","punish"]

func fall_silent(u):          # dies as from a shot
	u.body.hp=0.
	u.body.alive=false

func check_recall():
	begin(11)
	untouchable(1)
	var bot=Bot.join(sim,0,"medium",11,"economy")
	army(0,3,bot.war.gather_point())
	go_on(90.,func(): return bot.war.scout>=0)
	var eye=sim.units.get(bot.war.scout)
	ok("a scout leaves in the second minute",eye!=null,"%.1f s"%sim.clock)
	if eye==null:
		await close()
		return
	go_on(4.)
	var goal:Vector2=eye.order.point
	# somebody shows himself at the base and stays there
	var guest=sim.spawn_tank(1,["mammoth","smoky",0,0],hq(0).at+hq(0).get_meta("front")*26.,Vector2.UP)
	guest.body.max_hp=1e6
	guest.body.hp=1e6
	sim.drill.start(guest,{"type":"hold"})
	var raised=[false]
	var left=[false]
	var there=[false]
	go_on(70.,func(): return there[0] or not eye.alive,func():
		if of("tank").any(func(u): return u!=eye and u.order.type in ["attack_move","attack"]): raised[0]=true
		if bot.war.scouted.has(1): there[0]=true
		elif eye.alive and (eye.order.type!="move" or eye.order.point!=goal): left[0]=true)
	ok("the alarm is raised at home",raised[0] and not bot.war.threats().is_empty())
	ok("the scout does not turn back for it",not left[0],"order %s"%eye.order.type)
	ok("and gets there: only now the place counts as looked at",there[0],"%.1f s, scouted %s"%[sim.clock,str(bot.war.scouted)])
	await close()

func check_blind():
	begin(12)
	untouchable(1)
	var bot=Bot.join(sim,0,"medium",12,"economy")
	army(0,6,bot.war.gather_point())
	var fallen=[0]
	go_on(260.,func(): return not bot.war.attacks.is_empty(),func():
		var u=sim.units.get(bot.war.scout)
		if u and u.alive and u.pos().distance_to(hq(0).at)>50.:
			fallen[0]+=1
			fall_silent(u))
	ok("every scout fell on the way",fallen[0]>=1 and bot.war.scouted.is_empty(),"%d fell, scouted %s"%[fallen[0],str(bot.war.scouted)])
	ok("with five machines and more and nothing known the bot still does not strike blindly",bot.war.attacks.is_empty() and of("tank").size()>=5 and sim.clock>=259.,"attacks %s, %d tanks, %.0f s"%[str(bot.war.attacks),of("tank").size(),sim.clock])
	ok("another scout is not fed at once",fallen[0]<=2,"%d in 260 s"%fallen[0])
	await close()

func check_punish():
	begin(13)
	untouchable(1)
	for u in of("tank",1): fall_silent(u)
	var bot=Bot.join(sim,0,"medium",13,"economy")
	army(0,6,bot.war.gather_point())
	go_on(300.,func(): return not bot.war.attacks.is_empty())
	ok("the start was looked at and stood bare: struck early",bot.war.scouted.has(1) and not bot.war.attacks.is_empty() and sim.clock<300.,"scouted %s, attacks %s"%[str(bot.war.scouted),str(bot.war.attacks)])
	await close()
