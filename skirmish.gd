extends Node
signal died(tank)
var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://autobattle.json"))
var hulls=JSON.parse_string(FileAccess.get_file_as_string("res://hulls.json"))
var guns=JSON.parse_string(FileAccess.get_file_as_string("res://weapons.json")).weapons
var rng=RandomNumberGenerator.new()
var drive
var stage
var slots=[]
var tick=0
var kills=0
var mode=""
var audit=false
var combat
var elapsed=0.
var times=[]
var last=0
var retired=[]
var saved=[]
var film
var prof={}
func lap(k,from):
	var n=Time.get_ticks_usec()
	prof[k]=prof.get(k,0)+n-from
	return n

func start(main,run):
	stage=main
	mode=run
	audit=mode.begins_with("audit29") or mode=="rehearse29"
	rng.seed=cfg.seed+mode.to_int()
	for u in stage.units+stage.workers:
		if u.visible:
			saved.append(u)
			u.hide()
	drive=preload("res://drive29.gd").new(stage.map,cfg)
	combat=preload("res://combat29.gd").new(self)
	if mode in ["film29","road29","rehearse29"]:
		film=preload("res://film29.gd").new()
		return
	for team in 2:
		for i in (25 if mode=="bench29" else int(cfg.side)):
			var s={"team":team,"i":i,"t":null,"delay":0.}
			slots.append(s)
			spawn(s)
	print("START ",mode," tanks=",drive.cars.size())

func spawn(s):
	var sign_team=1-2*s.team
	var index=s.i%3
	var lane=(int(s.i/3)%3-1)*cfg.lane
	var p=Vector2(-54+lane,-50-floori(s.i/9.)*5)
	if index==2: p=Vector2(-42-floori(s.i/9.)*5,-66+lane)
	elif index==1: p.y-=15
	if mode=="bench29": p=Vector2((s.i%5-2)*4.5,-4.-floori(s.i/5.)*4.5)
	p*=sign_team
	var start_point=p
	for j in 160:
		if drive.vacant(p) and drive.clear(p,1.3): break
		p=start_point+Vector2.RIGHT.rotated(j*2.4)*sqrt(j+1)*1.55
	if not drive.vacant(p) or not drive.clear(p,1.3): return
	var t=Tank.new()
	stage.add_child(t)
	t.setup(Tank.HULLS[rng.randi()%7],Tank.TURRETS[rng.randi()%10],["cyan","yellow"][s.team],rng.randi()%4,rng.randi()%4)
	t.max_hp=hulls.hulls[t.hull_type].hp*hulls.m_level_multipliers[str(t.hull_mod)].hp
	t.hp=t.max_hp
	var stats=guns[t.vfx_weapon]
	t.weapon_range=stats.max_range*2.
	t.damage=stats.get("direct_damage",stats.get("damage_per_second"))[t.turret_mod]
	s.t=t
	var route=[]
	if mode!="bench29":
		for a in cfg.routes[index]:
			var q=Vector2(a[0],a[1])
			if q==Vector2.ZERO: q=Vector2.RIGHT.rotated(s.i*2.4)*5.
			elif q.y==-66: q.y+=lane
			else: q.x+=lane
			route.append(q*sign_team)
	else: route.append(Vector2.ZERO)
	stage.stand(t,p,p.direction_to(route[0]))
	drive.register(t,route)
	t.retarget_left=rng.randf()*cfg.reaction
	if combat: t.hit_handler=combat.hit

func move_to(t,point:Vector2):
	var s=drive.cars[t]
	s.road=[point]
	s.avoid=0.
	s.retreat=0.
	s.wait=0.
	s.manual=true
	s.hold=false
	s.focus=null
	s.path.clear()
	s.cool=0.
	t.target=null

func attack(t,enemy):
	move_to(t,drive.xy(enemy))
	drive.cars[t].focus=enemy

func stop(t):
	move_to(t,drive.xy(t))
	drive.cars[t].hold=true

func step(dt):
	tick+=1
	elapsed+=dt
	var u=Time.get_ticks_usec()
	drive.rebuild()
	u=lap("zones",u)
	combat.advance(dt)
	u=lap("hits",u)
	for s in slots:
		if not s.t:
			s.delay-=dt
			if s.delay<=.000001: spawn(s)
			continue
		var t=s.t
		if t.has_meta("wreck"): t.alive=false
		u=Time.get_ticks_usec()
		if combat and t.alive: combat.update(t,dt)
		u=lap("combat",u)
		if not t.alive:
			drive.cars.erase(t)
			if combat: combat.remove(t)
			kills+=1
			died.emit(t)
			if audit:
				stage.map.wrecks[t.get_instance_id()]=drive.xy(t)
				t.hide()
			else: t.destroy()
			retired.append([t,elapsed])
			s.t=null
			s.delay=INF if film else cfg.replacement
			if mode=="bench29":
				s.delay=0.
				spawn(s)
			continue
		u=Time.get_ticks_usec()
		drive.navigate(t,dt)
		u=lap("navigate",u)
		drive.advance(stage,t,dt)
		u=lap("advance",u)
		if not t.transform.is_finite(): push_error("NaN")
		if audit and tick%10==0:
			var p=drive.xy(t)
			if not stage.map.inside(p) or absf(stage.map.height_at(p)-t.position.y)>.9 or stage.map.surface_at(p)=="water":
				push_error("terrain "+str(t.position))
	for i in range(retired.size()-1,-1,-1):
		var item=retired[i]
		if audit and elapsed-item[1]>=4.: stage.map.wrecks.erase(item[0].get_instance_id())
		if elapsed-item[1]>5. and not item[0].visible:
			item[0].queue_free()
			retired.remove_at(i)

func finish():
	for t in drive.cars: t.queue_free()
	for u in saved: u.show()
	for pair in retired:
		pair[0].create_tween().tween_interval(5.).finished.connect(pair[0].queue_free)
	queue_free()

func frame(dt):
	if film:
		film.frame(self)
		if audit:
			step(1./60.)
			return
	elif audit:
		for i in 30: step(.05)
		if tick%1200==0: print("seconds ",tick/20," kills ",kills," jams ",drive.jams," max ",drive.worst," hits ",combat.hits," up ",combat.low," down ",combat.high," memory ",OS.get_static_memory_usage())
		if tick>=12000: get_tree().quit()
		return
	step(minf(dt,.05))
	var u=Time.get_ticks_usec()
	for t in drive.cars: stage.effects.tank(t,dt)
	u=lap("tracks",u)
	stage.effects.finish(dt)
	u=lap("prints upload",u)
	if mode=="bench29":
		stage.view(Vector3.ZERO,50)
		var now=Time.get_ticks_usec()
		if tick==180: prof.clear()
		if tick>180: times.append(now-last)
		last=now
		if tick==1080:
			for k in prof: print("ms ",k," ",prof[k]/900000.)
			print("ms vfx ",combat.fx.prof_usec/1080000.," draw ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			times.sort()
			print("1080p FPS ",1.e6*times.size()/times.reduce(func(a,b): return a+b)," low1 ",9.e6/times.slice(-9).reduce(func(a,b): return a+b)," live ",drive.cars.size()," kills ",kills)
			get_tree().quit()
	if mode=="move29" and tick==300:
		for t in drive.cars: print(drive.xy(t))
		get_tree().quit()

