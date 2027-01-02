extends "res://rts/tests/kit.gd"
# Real all-on profile and both actual Hard controllers before a single simulation tick.
const Rules=preload("res://rts/rules.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const R2=preload("res://rts/r2.gd")
const F=preload("res://rts/factory_levels.gd")
const M=preload("res://rts/paid_mods.gd")
const P=preload("res://rts/bot/paid_mods.gd")
const C=preload("res://rts/bot/k4_capacity.gd")
const Flags=preload("res://rts/bot/k4_hard_flags.gd")
const Progression=preload("res://rts/bot/k4_progression.gd")
const T3=preload("res://rts/bot/k4_t3_support.gd")
func _initialize(): go.call_deferred()
func go():
	ok("actual Rules loader accepted full profile",Rules.fault()=="",Rules.fault())
	await stage()
	open("duel")
	Senses.headless(sim)
	ok("actual stock/cargo and all-on economy live",R2.on(sim.econ) and R2.fixed_cargo(sim.econ) and works.deposits.stock_grouped and R2.fixed_docks(sim.econ) and F.on(sim.econ) and M.on(sim.econ) and Economy.workshop_perks_on(sim.econ) and works.late.drive.reusable_on())
	for team in [0,1]:
		var bot=Bot.join(sim,team,"hard",1)
		var purse_=purse(team)
		ok("team%d: actual Hard and no free funds"%team,bot.level=="hard" and purse_.minerals==200. and purse_.elements==0. and purse_.stock==0. and works.deposits.controller_levels[team]=="hard")
		ok("team%d: paid M/Hard progression/independent factory upgrade active"%team,P.on(bot) and Progression.on(bot) and bool(sim.econ.k4.factory_levels.bot_upgrade))
		for key in ["bot_capacity","bot_opening","bot_field_support","bot_research_access","bot_center"]:
			ok("team%d: actual %s active"%[team,key],C.enabled(bot,key))
		ok("team%d: actual finite scouting and late center active"%team,works.deposits.bot_policy_enabled(team,"bot_ore_visibility") and works.deposits.bot_late_expansion_enabled(team) and bot.base.posts.center!=null)
		for key in ["hard_strategy_v1","hard_formation_v1","hard_care_v1","hard_factions_v1"]:
			ok("team%d: actual %s active"%[team,key],Flags.active(sim.econ,key,bot.level,team,sim.sides.size()))
		ok("team%d: real strategy/care/faction objects installed"%team,bot.war.k4_intel!=null and bot.war.k4_care!=null and bot.war.k4_faction!=null)
		for key in ["turret","shield","reactor","market"]:
			ok("team%d actual hard T3 support %s"%[team,key],T3.active(bot,key))
		ok("team%d: standard early center and HQ finish experiment remain off"%team,not bool(sim.econ.k4.get("bot_early_center",{}).get("on",false)) and not bool(sim.econ.k4.finish_hq.on))
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
