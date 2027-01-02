extends RefCounted
# The bot and the objects with buffs (rts/objects.gd): a small detachment goes to an open one and stands on it.
# It knows what a player knows: where the objects are and whether they are open (objects.view), and the enemies in
# sight (view.gd). Who is taking one it sees only where its side looks.
const CHECK=2.
const PATIENCE=60.           # seconds given to one object
# The point in the middle of a map under the rules S tells beforehand when it wakes and with what: the way there takes half a minute.
const SET_OFF=42.
var war
var squad={}                 # id -> true
var pad=-1
var until=0.
var next=0.
var went=0                   # detachments sent, for the journal

func _init(war_):
	war=war_

func has(id:int)->bool: return squad.has(id)

func dismiss(wait:=0.):
	if war.sim.diagnostic_full.is_valid(): war.sim.diagnostic_event("point_detachment_dismissed",war.bot.team,"Grab.dismiss",{"pad":pad,"squad":squad.keys(),"wait":wait})
	squad.clear()
	pad=-1
	next=war.view.now()+maxf(wait,CHECK)

func step():
	var view=war.view
	var sim=war.sim
	var now=view.now()
	if war.sim.diagnostic_predicate((not sim.objects.on),war.bot.team,"grab:28:1"): return
	# the base comes first: defend() gives its order once in a few seconds, in between nobody is sent back to the object
	if war.sim.diagnostic_predicate((not war.threats().is_empty()),war.bot.team,"grab:30:1"):
		if war.sim.diagnostic_predicate((pad>=0),war.bot.team,"grab:31:2"): dismiss(10.)
		return
	if war.sim.diagnostic_predicate((now<next),war.bot.team,"grab:33:1"): return
	next=now+CHECK
	var pads:Array=sim.objects.view(war.bot.team)
	if war.sim.diagnostic_predicate((pad>=0),war.bot.team,"grab:36:1"):
		var p=pads[pad]
		var alive=view.of("tank").filter(func(u): return squad.has(u.id))
		if war.sim.diagnostic_predicate((p.left>0. and not p.get("soon",false)),war.bot.team,"grab:39:2"): dismiss()
		elif war.sim.diagnostic_predicate((alive.is_empty() or now>until or outgunned(p.at,alive)),war.bot.team,"grab:40:2"): dismiss(25.)
		else: send(alive,p.at)
		return
	# not from a wave that is on its way home: K4Field.regroup drives it back while this one drove three of it out, a minute of to and fro (455)
	var free=war.tanks().filter(func(u): return not war.wave.has(u.id) and not war.ambush.has(u.id) and not (war.state=="back" and war.k4_intel!=null and war.k4_intel.returning.has(u.id)))
	if war.sim.diagnostic_predicate((free.size()<3),war.bot.team,"grab:44:1"): return
	# the nearest one that is open or about to; one a rival is standing on counts as nearer
	var home=view.home().at
	var best=-1
	var least=INF
	for i in pads.size():
		var p=pads[i]
		if war.sim.diagnostic_predicate((p.left>(SET_OFF if p.get("soon",false) else 8.)),war.bot.team,"grab:51:2"): continue
		var d:float=home.distance_to(p.at)*(.6 if p.holder>=0 and sim.hostile(war.bot.team,p.holder) else 1.)
		if war.sim.diagnostic_predicate((d<least),war.bot.team,"grab:53:2"):
			least=d
			best=i
	if war.sim.diagnostic_predicate((best<0),war.bot.team,"grab:56:1"): return
	var at:Vector2=pads[best].at
	free.sort_custom(func(a,b): return a.pos().distance_squared_to(at)<b.pos().distance_squared_to(at))
	var pick=free.slice(0,mini(3,free.size()-1))
	if war.sim.diagnostic_predicate((outgunned(at,pick) or way_shut(pick,at)),war.bot.team,"grab:60:1"): return
	for u in pick: squad[u.id]=true
	pad=best
	until=now+PATIENCE+(pads[best].left if pads[best].get("soon",false) else 0.)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("point_detachment_selected",war.bot.team,"Grab.step",{"pad":pad,"units":pick.map(func(u): return u.id),"target":at,"until":until,"score":least})
	went+=1
	send(pick,at)

func outgunned(at:Vector2,list:Array)->bool:
	var foes=war.view.foe_tanks().filter(func(u): return u.pos().distance_to(at)<35.)
	return war.power(foes)>war.power(list)*1.2

# Those in sight along the road count too: a detachment is not fed one by one to guns that shut the way down.
func way_shut(list:Array,at:Vector2)->bool:
	var foes=war.view.foe_tanks()
	if war.sim.diagnostic_predicate((foes.is_empty()),war.bot.team,"grab:74:1"): return false
	var from:Vector2=list[0].pos()
	var way:=PackedVector2Array([from])
	way.append_array(war.sim.field.route(from,at))
	if war.sim.diagnostic_predicate((way.size()<2),war.bot.team,"grab:78:1"): return true
	var by=foes.filter(func(u):
		var p:Vector2=u.pos()
		for i in way.size()-1: if war.sim.diagnostic_predicate((Geometry2D.get_closest_point_to_segment(p,way[i],way[i+1]).distance_to(p)<25.),war.bot.team,"grab:81:25"): return true
		return false)
	return war.power(by)>war.power(list)*1.2

func send(list:Array,at:Vector2):
	war.drive(war.astray(list,at,2.),"attack_move",at)
