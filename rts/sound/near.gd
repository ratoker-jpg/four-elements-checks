extends Node
# Three consecutive takes, RTS_NEAR=0,1,2. Keep the original gun reel available.
var film
var sim
var cam
var team
var works
var hq
var part:int
const FPS=15
var n:=0
var point:Vector2
var worker
var lab
var battle:Vector2

func cell(near:Vector2)->Vector2i:
	var b=works.build
	var origin=b.cell_of(near)
	var best=INF
	var found=Vector2i.ZERO
	for x in range(-10,11):
		for y in range(-10,11):
			var c=origin+Vector2i(x,y)
			var d=b.centre(c).distance_to(near)
			if d<best and b.can_build(team,"powerplant",c,-1.,false)=="":
				best=d
				found=c
	return found

func start(scene,take:int):
	film=scene
	sim=film.sim
	cam=film.session.cam
	works=sim.works
	team=sim.player
	hq=sim.bases[team]
	part=take
	sim.purses[team].earn(1000.)
	sim.purses[team].elements+=100.
	var front:Vector2=hq.get_meta("front")
	var c=cell(hq.at+front*15.)
	point=works.build.centre(c)
	match part:
		0:
			# Same demonstration building as tests/house_scene. The order belongs to HQ.
			works.cfg=works.cfg.duplicate(true)
			works.build.cfg=works.cfg
			works.cfg.size.laboratory=[4.,6.4]
			works.cfg.hp.laboratory=900.
			works.cfg.time.laboratory=22.
			lab=works.raise_building(team,"laboratory",point,0.,0.)
			lab.progress=1.
			lab.hp_left=lab.full
			lab.body.set_build_progress(1.)
			works.produce.order_research(hq)
			lab.body.set_working(works.research[team]!=null)
			film.title.text="Исследование"
		1:
			worker=sim.units_of(team).filter(func(u): return u.kind=="builder")[0]
			c=cell(worker.pos()+front*9.)
			point=works.build.centre(c)
			sim.orders.issue(team,[worker],{"type":"build","what":"powerplant","cell":c})
			film.title.text="Строительство"
		2:
			worker=sim.units_of(team).filter(func(u): return u.kind=="harvester")[0]
			point=worker.pos()
			film.title.text="Сбор кристаллов"
	cam.look_at_point(point,true)
	cam.size=34. if part==0 else 20.
	cam.goal_size=cam.size
	set_process(true)

func fight():
	var across:Vector2=cam.right()
	battle=sim.field.settle(point+across*10.,3.)
	var target=sim.spawn_tank(1-team,["mammoth","smoky",3,3],battle+across*5.,-across)
	target.body.max_hp=100000.
	target.body.hp=100000.
	sim.drill.start(target,{"type":"hold"})
	for i in 2:
		var u=sim.spawn_tank(team,["viking",["thunder","twins"][i],1,1],battle-across*5.+cam.down()*(i*5.-2.),across)
		sim.drill.start(u,{"type":"hold"})
	film.title.text="Бой у месторождения"

func _process(_dt):
	var t=float(n)/FPS
	match part:
		0:
			var k=smoothstep(3.,10.,t)
			cam.look_at_point(hq.at.lerp(point,.5+.5*k))
			cam.goal_size=lerpf(34.,14.,k)
		1:
			cam.look_at_point(worker.pos().lerp(point,.55))
			cam.goal_size=lerpf(20.,14.,smoothstep(0.,5.,t))
		2:
			if n<17*FPS: point=worker.pos()
			if n==17*FPS: fight()
			cam.look_at_point(point if n<17*FPS else battle)
			cam.goal_size=20.-6.*smoothstep(0.,3.,t)+42.*smoothstep(13.,18.,t)
	if n%(3*FPS)==0: print("SHOT ",n," ",cam.size," ",film.snd.voices.busy().map(func(v): return v.name))
	n+=1
	if n==(23 if part==2 else 18)*FPS:
		print("END near ",part," ",JSON.stringify(film.snd.voices.played))
		get_tree().quit()
