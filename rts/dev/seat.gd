extends RefCounted
# "Пересесть за другую сторону" (brief 279): the side you take loses its bot (it is only put by, with all it remembers),
# the side you leave gets one. Orders, plates, fog and selection are those of the new side. The match does not count;
# victory and defeat are counted for the side you sit at.
const Bot=preload("res://rts/bot/bot.gd")
const Mind=preload("res://rts/dev/mind.gd")
var parked={}           # team -> its bot, put by

func drop(): parked.clear()

# The side sat at, -1: you only watch.
static func seated(dev)->int: return -1 if dev.observer else dev.session.selection.team

# team<0: at no side, you only watch.
func take(dev,team:int):
	var session=dev.session
	if session==null: return
	var sim=session.sim
	var was=seated(dev)
	if team==was:
		dev.say("Ты и так за эту сторону" if team>=0 else "Ты и так только смотришь")
		return
	if sim.winner>=0:
		dev.say("Партия уже кончилась")
		return
	if team>=0 and sim.out(team):
		dev.say("Эта сторона уже выбыла")
		return
	dev.cheat()
	var level=level_of(sim,team,dev.shell.choice.level)
	if team>=0: put_by(sim,team)
	if was>=0: hand_over(sim,was,level)
	session.controls.set_mode("")
	session.selection.clear()
	for i in session.selection.groups.size(): session.selection.groups[i]=[]
	dev.observer=team<0
	dev.shell.over_in=-1.
	if team<0: dev.look(-1)
	else:
		sim.player=team
		dev.look(team)
		dev.watch(team,true)
		ears(session,team)
		reorder(dev.shell,team)
		if dev.shell.hud: dev.shell.hud.guide=false
	dev.lock()
	dev.say("Ты только смотришь" if team<0 else "Теперь ты за: "+Mind.team_name(sim,team))

# The level of the bot taken is the one the side left behind gets.
func level_of(sim,team:int,fallback:String)->String:
	var bot=Mind.of(sim,team) if team>=0 else null
	if bot==null:
		var others=Mind.all(sim)
		if not others.is_empty(): bot=others[0]
	return bot.level if bot else fallback

func put_by(sim,team:int):
	var bot=Mind.of(sim,team)
	if bot:
		sim.parts.erase(bot)
		parked[team]=bot
	sim.works.deposits.bold.erase(team)      # a person looks for the ore himself and is asked

# The same bot goes on where it left, with what it knew; a side that never had one gets a new one.
func hand_over(sim,team:int,level:String):
	if Mind.of(sim,team): return
	var bot=parked.get(team)
	if bot==null:
		Bot.join(sim,team,level,randi())
		return
	parked.erase(team)
	# the minutes it slept are not minutes without income and not a reason to give up
	bot.fed=sim.clock
	bot.earned_=sim.purses[team].income
	bot.hopeless=INF
	sim.parts.append(bot)
	sim.works.deposits.bold[team]=true

# The sounds that keep the side for themselves.
func ears(session,team:int):
	var sound=session.get_node_or_null("Sound")
	if sound:
		sound.me=team
		sound.land.me=team

# The page after the match puts the player first.
func reorder(shell,team:int):
	var was:Array=shell.order
	var now:Array=range(shell.session.sim.sides.size())
	now.sort_custom(func(a,b): return shell.rank(a,team)<shell.rank(b,team))
	for k in ["income","army","mined"]:
		if shell.history.has(k): shell.history[k]=now.map(func(t): return shell.history[k][was.find(t)])
	shell.order=now
