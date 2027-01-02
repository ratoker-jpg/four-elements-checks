extends "res://rts/tests/kit.gd"
# Brief 342, what a frame pays for findings B18..B22, A19, A20: microseconds of each piece of work by itself, with the
# real video card behind it. auto/run.ps1 price342
const Hud=preload("res://rts/ui/hud.gd")
const Sight=preload("res://rts/ui/sight.gd")
const UiState=preload("res://rts/ui_state.gd")
const Minimap=preload("res://rts/ui/minimap.gd")
var hud
var sight

class TimedBlips extends "res://rts/ui/minimap.gd".Blips:
	var spent:=0
	var drawn:=0
	func _draw():
		var t=Time.get_ticks_usec()
		super._draw()
		spent+=Time.get_ticks_usec()-t
		drawn+=1

func _initialize(): go.call_deferred()

# Microseconds of one call, the middle of seven rounds of `n`.
func price(what:Callable,n:=200)->float:
	var rounds=[]
	for r in 7:
		var t=Time.get_ticks_usec()
		for i in n: what.call()
		rounds.append(float(Time.get_ticks_usec()-t)/n)
	rounds.sort()
	return rounds[3]
func say(name:String,us:float,more:=""): print("PRICE ",name,": ",snappedf(us,.1)," us",more)

func tanks(team:int,n:int,at:Vector2,hull:="hunter",gun:="smoky")->Array:
	var out=[]
	for i in n:
		var u=sim.spawn_tank(team,[hull,gun,1,1],at+Vector2((i%10)*4.4-20.,(i/10)*4.4),Vector2.RIGHT)
		if u: out.append(u)
	return out

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	await stage()
	open("bare")
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	hud=Hud.new()
	root.add_child(hud)
	hud.start(s,sight.view)
	for team in 2:
		sim.purses[team].tier=3
		rich(team,100000.,100000.)
	works.tech.free=false
	var home:Vector2=hq(0).at
	var out:Vector2=(-home).normalized()
	var mine=tanks(0,50,sim.field.settle(home+out*30.,4.))
	var theirs=tanks(1,50,sim.field.settle(hq(1).at*.6,4.))
	var houses=[]
	for type in ["laboratory","radar","shield","turret","turret","turret","turret","factory","separator"]:
		var c=cell(type,0)
		if c.x!=-999: houses.append(put(0,type,c))
	print("T tanks ",mine.size(),"+",theirs.size(),", houses ",houses.size())
	sim.step(DT)
	for i in 10: await process_frame
	var lab=houses.filter(func(u): return u.kind=="laboratory")[0]
	var radar=houses.filter(func(u): return u.kind=="radar")[0]
	var shield=houses.filter(func(u): return u.kind=="shield")[0]
	var guns=houses.filter(func(u): return u.kind=="turret")

	# ---- B18: the interface when many fall at once ----
	s.selection.set_units([])
	say("B18 refresh of the interface, nothing picked",price(s.ui.refresh,30))
	s.selection.set_units(mine.slice(0,30))
	say("B18 refresh of the interface, 30 tanks picked",price(s.ui.refresh,30))
	say("B18 the book of research alone",price(func(): works.tech.view(0),30))
	s.selection.set_units([])
	var told={"n":0}
	var count=func(_st): told.n+=1
	s.ui.changed.connect(count)
	var falling=theirs.slice(0,20)
	for u in falling:
		u.body.hp=0.
		u.body.alive=false
	var t=Time.get_ticks_usec()
	sim.bury()
	var took=Time.get_ticks_usec()-t
	await process_frame
	say("B18 twenty enemies fall in one step, nothing picked",took,", interface refreshed %d times"%told.n)
	s.selection.set_units(mine.slice(0,30))
	told.n=0
	for u in mine.slice(0,10):
		u.body.hp=0.
		u.body.alive=false
	t=Time.get_ticks_usec()
	sim.bury()
	took=Time.get_ticks_usec()-t
	await process_frame
	say("B18 ten of the 30 picked fall in one step",took,", interface refreshed %d times"%told.n)
	s.ui.changed.disconnect(count)
	s.selection.set_units([])

	# ---- B19: turrets with nobody to shoot ----
	var one=guns[0]
	say("B19 one turret with nobody in reach, one step",price(func(): sim.posts.turret(one,DT),300)," x %d turrets, units in the match %d"%[guns.size(),sim.units.size()])

	# ---- B22: the dots of the radars on the minimap ----
	for n in [25,100,200]:
		var list=[]
		for i in n: list.append({"at":home+Vector2((i%20)*3.-30.,(i/20)*3.),"time":sim.clock-1.})
		var shift={"t":0.}
		say("B22 hear() with %d dots"%n,price(func():
			shift.t+=.001
			hud.minimap.hear(list,sim.clock+shift.t,4.),100))
		var dots=TimedBlips.new()
		dots.r=hud.minimap.blips.r
		dots.list=hud.minimap.blips.list.duplicate()
		dots.size=hud.minimap.blips.size
		hud.minimap.add_child(dots)
		for i in 60:
			dots.queue_redraw()
			await process_frame
		say("B22 drawing %d dots"%dots.list.size(),float(dots.spent)/maxi(1,dots.drawn)," (%d frames)"%dots.drawn)
		dots.queue_free()

	# ---- A19: houses at rest ----
	for i in 90: lab.body.advance(DT)
	lab.body.working=false
	for i in 90: lab.body.advance(DT)
	say("A19 an idle laboratory, one frame",price(func(): lab.body.advance(1./60.),500),", young %s"%lab.body.young())
	lab.body.working=true
	say("A19 a working laboratory, one frame",price(func(): lab.body.advance(1./60.),500))
	lab.body.working=false
	radar.body.working=true
	for i in 200: radar.body.advance(DT)
	say("A19 a radar with no wave out, one frame",price(func(): radar.body.advance(1./60.),500),", wave shown %s"%radar.body.moving.Wave.visible)
	say("A19 of it the four numbers of the unseen wave",price(func(): radar.body.tell_wave(1.),500))

	# ---- A20: lists and tables made anew every frame ----
	shield.body.working=true
	for i in 90: shield.body.advance(DT)
	say("A20 a shield generator, one frame",price(func(): shield.body.advance(1./60.),500),", young %s"%shield.body.young())
	say("A20 of it the list of its parts",price(func(): shield.body.moving.keys().filter(func(k): return k!="Bubble"),1000))
	say("A20 a turret at rest, one frame",price(func(): one.body.advance(1./60.),500),", young %s"%one.body.young())
	one.body.grow=.5
	say("A20 a turret being upgraded, one frame",price(func(): one.body.advance(1./60.),500),", parts %d"%one.body.moving.size())
	one.body.grow=-1.

	# ---- B20: a big group on the road ----
	hud.queue_free()
	sight.queue_free()
	await close()
	open("bare")
	var group=tanks(0,50,sim.field.settle(home+out*30.,4.),"wasp","smoky")+tanks(0,50,sim.field.settle(home+out*55.,4.),"hornet","smoky")
	issue(group,{"type":"move","point":sim.field.settle(hq(1).at*.6,4.)})
	for i in 30: sim.step(DT)
	var all=price(func(): for u in group: if u.alive: sim.drill.ahead(u,u.order),5)
	say("B20 who waits for whom, 50 Wasps and 50 Hornets, one step",all,", groups of %d"%group[0].order.get("group",[]).size())
	var t0=Time.get_ticks_usec()
	for i in 60: sim.step(DT)
	say("B20 for scale: a whole step of this match",(Time.get_ticks_usec()-t0)/60.)

	# ---- B21: many shells ----
	await close()
	open("bare")
	var a=tanks(0,50,sim.field.settle(home+out*30.,4.),"hunter","twins")
	var b=tanks(1,50,sim.field.settle(home+out*30.,4.)+Vector2(0,30.),"hunter","twins")
	sim.step(DT)
	for u in a+b: u.body.hp=u.body.max_hp*1000.
	sim.fight.shots.clear()
	for i in mini(30,a.size()):
		var muzzle:Vector3=a[i].body.rule_muzzle()
		sim.fight.launch(a[i].c,Vector3(0,0,1),Vector3.ZERO)
	var flying=sim.fight.shots.map(func(q): return {"q":q,"p":q.p,"gone":q.gone})
	say("B21 %d shells among %d crews, one step"%[sim.fight.shots.size(),sim.fight.crews.size()],price(func():
		for f in flying:
			f.q.p=f.p
			f.q.gone=f.gone
			sim.fight.travel(f.q,f.q.c.tank.stats.projectile_speed*DT*.02),20))
	var cold=sim.spawn_tank(0,["hunter","freeze",1,1],sim.field.settle(home+out*48.,4.),Vector2.RIGHT)
	cold.body.stats=cold.body.stats.duplicate()
	cold.body.stats.spill=true
	say("B21 the wide cone of one Freeze among %d, one step"%sim.fight.crews.size(),price(func(): sim.fight.spill(cold.c,b[0].body,DT),100))

	print("END price342")
	await preload("res://rts/farewell.gd").leave(self)
