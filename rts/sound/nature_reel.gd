extends Node
# Brief 184: how the land sounds in a match, for the owner. Two takes: RTS_NATURE=0 is the green map (river, wood,
# a fight by the river), 1 the ash map (lava). The level is the game's own; the music is off.
const FPS=30
const Bank=preload("res://rts/sound/bank.gd")
var film
var sim
var cam
var snd
var take:int
var n:=0
var river:Vector2
var wood:Vector2
var bare:Vector2
var burning:Vector2
var cold:Vector2
var battle:Vector2
var stops:=0
# take 2: one scene at one of three loudnesses, RTS_LEVEL=0,1,2: a run each, so all else is the same (brief 184)
const LEVELS=[[-48.,"1  тише"],[-44.,"2  средне"],[-40.,"3  громче"]]
var spot:Vector2
var movers:=[]
var mover
var target
var music
var shots_were:=0
var lane:=0.               # how far down the screen the passing tank has a clear road

func start(scene,which:int):
	film=scene
	sim=film.sim
	cam=film.session.cam
	snd=film.snd
	take=which
	film.shell.options.music=0.
	film.shell.apply()
	for team in sim.bases.size(): if team!=sim.player: sim.purses[team].minerals=0.
	var home:Vector2=sim.bases[sim.player].at
	cam.size=20.
	cam.goal_size=20.
	snd.ear()
	if take==2:
		levels_start()
	elif take==0:
		river=nearest(home,func(q): return q.has("water") and q.water[0]>.55 and not q.has("forest"))
		if river==Vector2.INF: river=nearest(home,func(q): return q.has("water") and q.water[0]>.5)
		wood=nearest(home,func(q): return q.has("forest") and q.forest[0]>.95 and not q.has("water"))
		if wood==Vector2.INF: wood=nearest(home,func(q): return q.has("forest") and q.forest[0]>.7 and not q.has("water"))
		bare=nearest(wood,func(q): return q.is_empty())
		scout(river)
		scout(wood)
		scout(bare)
		cam.look_at_point(river,true)
	elif take==1:
		burning=nearest(home,func(q): return q.has("lava") and q.lava[0]>.6 and not q.has("water"))
		cold=nearest(burning,func(q): return q.is_empty())
		scout(burning)
		scout(cold)
		cam.look_at_point(burning,true)
	print("SHOT spots ",[river,wood,bare,burning,cold,spot]," volcano ",snd.land.cone)

# The point closest to `from` whose surroundings answer the question; asked before the fog is told of it.
func nearest(from:Vector2,want:Callable)->Vector2:
	var seen:Callable=sim.explored
	sim.explored=Callable()
	var best:=Vector2.INF
	for x in range(-90,91,4):
		for y in range(-90,91,4):
			var p:=Vector2(x,y)
			if (best==Vector2.INF or p.distance_to(from)<best.distance_to(from)) and want.call(snd.land.look(p,snd.right,snd.down,20.)): best=p
	sim.explored=seen
	return best

# Own tanks around the spot open the fog over the whole screen.
func scout(p:Vector2):
	for o in [Vector2(-9,-6),Vector2(9,-6),Vector2(-9,6),Vector2(9,6),Vector2(1,1)]:
		var q:Vector2=sim.field.settle(p+o,2.)
		var u=sim.spawn_tank(sim.player,["wasp","smoky",1,1],q,cam.right())
		if u:
			sim.drill.start(u,{"type":"hold"})
			u.body.cooldown=1e6

func fight():
	var across:Vector2=cam.right()
	battle=sim.field.settle(river+Vector2(0,1),3.)
	var target=sim.spawn_tank(1-sim.player,["mammoth","smoky",3,3],sim.field.settle(battle+across*6.,2.),-across)
	target.body.max_hp=100000.
	target.body.hp=100000.
	target.body.cooldown=1.
	sim.drill.start(target,{"type":"hold"})
	for i in 3:
		var u=sim.spawn_tank(sim.player,["viking",["smoky","thunder","twins"][i],1,1],sim.field.settle(battle-across*5.+cam.down()*(i*4.-4.),2.),across)
		sim.drill.start(u,{"type":"hold"})
	stops=sim.fight.crews.size()

func say(text:String): film.title.text=text

func _process(_dt):
	if take==2:
		levels_step()
		return
	var t:=float(n)/FPS
	var end:=0.
	if take==0:
		end=36.
		if t<9.:
			say("Река")
			cam.look_at_point(river+cam.right()*(t-4.5)*.4)
		elif t<18.:
			say("Лес")
			cam.look_at_point(wood)
		elif t<24.:
			say("Пустое место: только прежний ветер")
			cam.look_at_point(wood.lerp(bare,smoothstep(18.,20.,t)))
		else:
			say("Бой у реки: природа отступает")
			if n==24*FPS:
				cam.look_at_point(river,true)
				fight()
			cam.look_at_point(river)
	else:
		end=13.
		say("Лава" if t<9. else "Лавы в кадре нет")
		cam.look_at_point(burning.lerp(cold,smoothstep(9.,11.,t)))
	if n%(2*FPS)==0: print("SHOT ",n," ",snd.voices.busy().filter(func(v): return v.loop).map(func(v): return "%s %.2f"%[v.name,v.gain]))
	n+=1
	if n>=int(end*FPS):
		print("END nature reel ",take)
		get_tree().quit()

# River and trees in the frame at the usual camera height, the music of a usual match.
func levels_start():
	film.shell.options.music=0. if OS.has_environment("RTS_NOMUSIC") else .8
	film.shell.apply()
	for q in film.shell.get_children(): if q.name=="Music": music=q
	cam.size=34.
	cam.goal_size=34.
	snd.ear()
	var home:Vector2=sim.bases[sim.player].at
	# where river and wood are heard most together: the levels are told at what they are set to
	spot=richest()
	cam.size=34.
	lane=road(spot)
	cam.look_at_point(spot,true)
	# the whole screen is scouted, clear of the road: what is not explored is not heard
	for x in [-26.,-13.,0.,13.,26.]:
		for y in [-15.,-6.,4.,15.]:
			if absf(y-lane)<4. or absf(y-lane-7.)<3.: continue
			var u=sim.spawn_tank(sim.player,["wasp","smoky",1,1],sim.field.settle(spot+cam.right()*x+cam.down()*y,2.),cam.right())
			if u:
				sim.drill.start(u,{"type":"hold"})
				u.body.cooldown=1e6
	var across:Vector2=cam.right()
	target=sim.spawn_tank(1-sim.player,["mammoth","smoky",3,3],sim.field.settle(spot-across*9.+cam.down()*(lane+8.),2.),-across)
	target.body.max_hp=100000.
	target.body.hp=100000.
	target.body.cooldown=1e6
	sim.drill.start(target,{"type":"hold"})
	# the tank that will pass waits just off the screen
	for i in 1:
		var u=sim.spawn_tank(sim.player,["viking","smoky",1,1],sim.field.settle(spot-across*31.+cam.down()*lane,2.),across)
		u.body.cooldown=1e6
		sim.drill.start(u,{"type":"hold"})
		movers.append(u)
	film.title.position=Vector2(0,120)
	film.title.size=Vector2(1920,120)
	film.title.add_theme_font_size_override("font_size",84)
	film.title.add_theme_constant_override("outline_size",16)

func richest()->Vector2:
	var seen:Callable=sim.explored
	sim.explored=Callable()
	var best:=Vector2.ZERO
	var most:=0.
	for x in range(-90,91,3):
		for y in range(-90,91,3):
			var q:Dictionary=snd.land.look(Vector2(x,y),snd.right,snd.down,34.)
			if not (q.has("water") and q.has("forest")) or minf(q.water[0],q.forest[0])<.3: continue
			var both:float=Vector2(q.water[0],q.forest[0]).length()
			if both>most and road(Vector2(x,y))<INF:
				most=both
				best=Vector2(x,y)
	sim.explored=seen
	print("SHOT together ",most," at ",best)
	return best

# A straight dry road across the screen near a spot: how far down it lies, INF when there is none.
func road(p:Vector2)->float:
	for d in [6.,9.,3.,-6.,-9.,12.,-12.,0.]:
		var clear:=true
		for i in range(-10,11):
			var q:Vector2=p+cam.right()*(i*4.)+cam.down()*d
			if sim.field.space(q)<1.4 or sim.stage.map.surface_at(q) in ["water","ford","stone"]:
				clear=false
				break
		if clear: return d
	return INF

func levels_step():
	var k:=clampi(OS.get_environment("RTS_LEVEL").to_int(),0,2)
	var t:=float(n)/FPS
	if n>=8*FPS:
		print("END nature reel 2 level ",k)
		get_tree().quit()
		return
	var across:Vector2=cam.right()
	if n==0:
		say(LEVELS[k][1])
		for name in ["water_loop","forest_loop","lava_loop"]:
			var db:float=LEVELS[k][0]+26.
			Bank.cfg().events[name].db=db
			for v in snd.voices.list: if v.name==name: v.db=db
		# the music of a usual match, the same track from the same place every time
		if music:
			var deck=music.decks.calm
			deck.track="Sincerely"
			deck.p.stream=music.load_track(deck.track)
			deck.length=deck.p.stream.get_length()
			deck.at=30.
			deck.p.play(30.)
	if n==4*FPS:
		mover=movers[0]
		shots_were=mover.c.shots
		# it comes from just beyond the left edge and drives across
		sim.orders.issue(sim.player,[mover],{"type":"move","point":spot+across*40.+cam.down()*lane})
	if mover!=null and n==int(4.8*FPS): mover.body.cooldown=0.
	if mover!=null and mover.c.shots!=shots_were: mover.body.cooldown=1e6
	if mover!=null and mover.c.shots!=shots_were and t>=4.:
		print("SHOT fired in ",k+1," at ",t)
		shots_were=mover.c.shots
	if n%FPS==0:
		print("SHOT ",n," ",snd.voices.busy().map(func(v): return "%s %.2f %.0f"%[v.name,v.gain,v.db]))
		if mover!=null: print("SHOT mover at ",mover.m.p-spot," speed ",mover.m.v.length()," shots ",mover.c.shots," heard ",snd.hear(mover.m.p,true))
	n+=1
