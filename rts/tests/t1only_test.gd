extends "res://rts/tests/kit.gd"
# Brief 263, 312: the build for the friend is T1 whatever the rules allow. Neither the player nor the bot gets T2, the button says
# why; the laboratory, the guns, hulls and perks of T2 stay shut; a tank takes M1 by experience and no M2, the help to a
# side behind included; in the build of the owner all three levels are open.
# auto/run.ps1 check_t1only
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const Feed=preload("res://rts/ui/feed.gd")
const LATER=Economy.LATER

func _initialize(): go.call_deferred()

func go():
	await stage()
	Economy.lifted=0
	ok("the rules open all three levels",Economy.top(world_rules())==3)
	Tank.Edition.posed=true
	open("duel")
	shut()
	await close()
	open("duel")
	bots()
	await close()
	Tank.Edition.posed=false
	open("duel")
	lifted()
	await close()
	Economy.lifted=0
	print("END PASS ",passed," BAD ",failed)
	quit()

func world_rules()->Dictionary: return JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).economy

func command(id:String,u)->Dictionary:
	s.selection.set_units([u])
	s.ui.refresh()
	for c in s.ui.state.commands: if c.id==id: return c
	return {}

func shut():
	ok("the ceiling of the build for the friend is T1",Economy.top(sim.econ)==1,str(Economy.top(sim.econ)))
	rich()
	var p=purse()
	p.plants=10
	ok("the grid of a T1 wave has its own ceiling",p.cap()==int(sim.econ.energy.cap_only_t1) and p.supply()==p.cap(),"%d of %d"%[p.supply(),p.cap()])
	var r:String=works.produce.can_research(0)
	ok("the headquarters does not start T2",r=="T2 будет в следующем обновлении",r)
	var money:float=p.minerals
	var said=issue([hq()],{"type":"research"})
	run(2.)
	ok("the order (and the key T) is refused in the same words, nothing is paid",said.reason==r and works.research[0]==null and p.minerals==money and p.tier==1,"'%s'"%said.reason)
	var c=command("research",hq())
	ok("the button stands, is not active and says why",not c.is_empty() and not c.enabled and c.reason==r,str(c))
	c=command("research",hq(1))
	ok("the other side cannot either",works.produce.can_research(1)==r)
	for type in ["laboratory","turret","radar","outpost","workshop","market","reactor","shield"]:
		var no:String=works.build.can_build(0,type,cell("powerplant"),-1.,false)
		ok("%s is shut till the next update"%type,no==LATER,no)
	var f=put(0,"factory",cell("factory"))
	var lab=put(0,"laboratory",cell("laboratory"))
	p.plants=10
	for kit_ in [["viking","smoky"],["wasp","flamethrower"],["hunter","freeze"],["titan","thunder"]]:
		var no:String=works.produce.can_tank(0,kit_[0],kit_[1],f)
		ok("%s + %s is not made"%[kit_[0],kit_[1]],no==LATER,no)
	var tech=works.tech
	for id in ["open_viking","open_flamethrower","open_isida","factory_m2","smoky_crit","wasp_eye","separator_elements","factory_belt"]:
		if not tech.book.has(id): continue
		var no:String=tech.can_study(lab,id)
		var item:Dictionary=tech.view(0,[lab]).items[id]
		ok("study %s is shut, with the same words"%id,no==LATER and item.state=="closed" and item.need[0].what=="later","%s / %s"%[no,item.state])
	var up:String=works.closed(0,1)
	ok("a tank is not raised to M2",up=="M2 будет в следующем обновлении",up)
	experience()

# M1 comes by experience, in T1 as before: keys Z and X, how much is in, how much is asked. No M2, with help or without.
func experience():
	var t=sim.spawn_tank(0,["wasp","smoky",0,0],hq().at+Vector2(14,6),Vector2.RIGHT)
	t.xp=100.
	var c=command("upgrade_hull",t)
	ok("Z stands before the experience is in and says how much",not c.is_empty() and not c.enabled and c.reason=="Опыт 100 из 250" and "M0 → M1" in c.get("hint",""),str(c))
	c=command("upgrade_gun",t)
	ok("X the same",not c.is_empty() and not c.enabled and c.reason=="Опыт 100 из 250" and "урон" in c.get("hint",""),str(c))
	var words:String=Feed.first_level("wasp","smoky",0,0)
	ok("the card says what M1 gives",words.begins_with("M1 даст") and "(Z)" in words and "(X)" in words,words)
	t.xp=5000.
	c=command("upgrade_hull",t)
	ok("with the experience in, Z can be pressed",c.enabled,str(c))
	ok("two levels wait and no more",works.pending(t)==2,str(works.pending(t)))
	issue([t],{"type":"upgrade","part":"hull"})
	issue([t],{"type":"upgrade","part":"gun"})
	ok("the tank is M1 by experience",t.body.hull_mod==1 and t.body.turret_mod==1)
	var no:String=issue([t],{"type":"upgrade","part":"hull"}).reason
	ok("M2 is not to be had",no=="M2 будет в следующем обновлении" and works.pending(t)==0 and t.body.hull_mod==1,no)
	sim.comeback.level[0]=sim.comeback.cfg.steps.size()
	ok("nor with the help to a side behind",sim.comeback.extra_mod(0)==1 and works.top_mod(0)==1 and works.pending(t)==0,"extra %d, top %d"%[sim.comeback.extra_mod(0),works.top_mod(0)])
	c=command("upgrade_hull",t)
	ok("and the button says why",not c.enabled and c.reason=="M2 будет в следующем обновлении",str(c))
	sim.comeback.level[0]=0

# Two bots with full pockets and seasoned tanks: neither studies T2 or builds a laboratory, both take M1 and no more.
func bots():
	Senses.headless(sim)
	var list=[Bot.join(sim,0,"hard",1,"tech"),Bot.join(sim,1,"medium",1,"tech")]
	for bot in list:
		rich(bot.team,3000.,100.)
		for i in 3: sim.spawn_tank(bot.team,["wasp","smoky",0,0],hq(bot.team).at+Vector2(12+i*4,8),Vector2.RIGHT).xp=5000.
	var asked=[false,false]
	var t=run(150.,Callable(),func(_d):
		for team in 2: if works.research[team]!=null: asked[team]=true)
	for bot in list:
		var team:int=bot.team
		ok("bot %s: its target is T1, T2 is never started"%bot.level,bot.tier_target()==1 and not asked[team] and purse(team).tier==1,"target %d, tier %d after %.0f s"%[bot.tier_target(),purse(team).tier,t])
		var tanks=of("tank",team)
		var one=tanks.filter(func(u): return u.body.hull_mod==1 and u.body.turret_mod==1).size()
		var over=tanks.filter(func(u): return u.body.hull_mod>1 or u.body.turret_mod>1).size()
		ok("bot %s: raises its tanks to M1, never to M2"%bot.level,one>0 and over==0,"M1 %d, above %d, of %d"%[one,over,tanks.size()])
		ok("bot %s: no laboratory"%bot.level,of("laboratory",team).is_empty())

func lifted():
	rich()
	var p=purse()
	p.plants=10
	ok("lifted: the ceiling of T1 is the old one",p.cap()==int(sim.econ.energy.cap[0]),str(p.cap()))
	ok("lifted: T2 may be studied",works.produce.can_research(0)=="",works.produce.can_research(0))
	var c=command("research",hq())
	ok("lifted: the button is active with its price",c.enabled and float(c.price)==float(sim.econ.tier.research["2"].minerals),str(c))
	var no:String=works.build.can_build(0,"laboratory",cell("powerplant"),-1.,false)
	sim.comeback.level[0]=sim.comeback.cfg.steps.size()
	ok("lifted: a side behind is helped one level over its tier",works.top_mod(0)==2,str(works.top_mod(0)))
	sim.comeback.level[0]=0
	ok("lifted: the laboratory waits for T2",no=="Нужен T2",no)
	var f=put(0,"factory",cell("factory"))
	var lab=put(0,"laboratory",cell("laboratory"))
	p.plants=10
	ok("lifted: a T2 hull asks for T2",works.produce.can_tank(0,"viking","smoky",f)=="Нужен T2")
	ok("lifted: factory M1 asks for T2",works.tech.can_study(lab,"factory_m1")=="Нужен T2",works.tech.can_study(lab,"factory_m1"))
	issue([hq()],{"type":"research"})
	run(100.,func(): return p.tier==2)
	ok("lifted: T2 comes, and M1 opens with it",p.tier==2 and works.tech.can_study(lab,"factory_m1")=="",works.tech.can_study(lab,"factory_m1"))
