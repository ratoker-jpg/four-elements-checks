extends RefCounted
# The bot and the objects with buffs (rts/objects.gd): a small detachment goes to an open one and stands on it.
# It knows what a player knows: where the objects are and whether they are open (objects.view), and the enemies in
# sight (view.gd). Who is taking one it sees only where its side looks.
const CHECK=2.
const PATIENCE=60.           # seconds given to one object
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
	squad.clear()
	pad=-1
	next=war.view.now()+maxf(wait,CHECK)

func step():
	var view=war.view
	var sim=war.sim
	var now=view.now()
	if not sim.objects.on: return
	# the base comes first: defend() gives its order once in a few seconds, in between nobody is sent back to the object
	if not war.threats().is_empty():
		if pad>=0: dismiss(10.)
		return
	if now<next: return
	next=now+CHECK
	var pads:Array=sim.objects.view(war.bot.team)
	if pad>=0:
		var p=pads[pad]
		var alive=view.of("tank").filter(func(u): return squad.has(u.id))
		if p.left>0.: dismiss()
		elif alive.is_empty() or now>until or outgunned(p.at,alive): dismiss(25.)
		else: send(alive,p.at)
		return
	var free=war.tanks().filter(func(u): return not war.wave.has(u.id) and not war.ambush.has(u.id))
	if free.size()<3: return
	# the nearest one that is open or about to; one a rival is standing on counts as nearer
	var home=view.home().at
	var best=-1
	var least=INF
	for i in pads.size():
		var p=pads[i]
		if p.left>8.: continue
		var d:float=home.distance_to(p.at)*(.6 if p.holder>=0 and sim.hostile(war.bot.team,p.holder) else 1.)
		if d<least:
			least=d
			best=i
	if best<0: return
	var at:Vector2=pads[best].at
	free.sort_custom(func(a,b): return a.pos().distance_squared_to(at)<b.pos().distance_squared_to(at))
	var pick=free.slice(0,mini(3,free.size()-1))
	if outgunned(at,pick) or way_shut(pick,at): return
	for u in pick: squad[u.id]=true
	pad=best
	until=now+PATIENCE
	went+=1
	send(pick,at)

func outgunned(at:Vector2,list:Array)->bool:
	var foes=war.view.foe_tanks().filter(func(u): return u.pos().distance_to(at)<35.)
	return war.power(foes)>war.power(list)*1.2

# Those in sight along the road count too: a detachment is not fed one by one to guns that shut the way down.
func way_shut(list:Array,at:Vector2)->bool:
	var foes=war.view.foe_tanks()
	if foes.is_empty(): return false
	var from:Vector2=list[0].pos()
	var way:=PackedVector2Array([from])
	way.append_array(war.sim.field.route(from,at))
	if way.size()<2: return true
	var by=foes.filter(func(u):
		var p:Vector2=u.pos()
		for i in way.size()-1: if Geometry2D.get_closest_point_to_segment(p,way[i],way[i+1]).distance_to(p)<25.: return true
		return false)
	return war.power(by)>war.power(list)*1.2

func send(list:Array,at:Vector2):
	war.drive(war.astray(list,at,2.),"attack_move",at)
