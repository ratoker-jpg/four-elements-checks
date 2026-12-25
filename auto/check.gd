extends SceneTree
# Headless runs: godot --headless --script auto/check.gd -- <what> <seed> <game minutes>
class World extends "res://main.gd":
	var sim
	var until
	var old=0
	func _ready():
		var a=OS.get_cmdline_user_args()
		setup()
		mode="check"
		stage("res://map_duel.json")
		sim=load("res://auto/%s.gd"%("economy_battle" if a[0]=="auto" else "battle")).new()
		add_child(sim)
		if sim==null: get_tree().quit()
		var t=Time.get_ticks_msec()
		sim.start(self,a[0],int(a[1]))
		print("ready ms ",Time.get_ticks_msec()-t," pockets ",sim.field.pockets)
		sim.fight.measure=true
		until=float(a[2])*60.
	func _process(_dt):
		if sim==null or until==null:
			printerr("ERROR: the battle has not started")
			get_tree().quit(1)
			set_process(false)
			return
		var u=Time.get_ticks_usec()
		for i in 60:
			sim.step(1./30.)
			light_motion()
			if i%2==0: touch()
		sim.prof["wall"]=sim.prof.get("wall",0)+Time.get_ticks_usec()-u
		if int(sim.clock/60.)>old:
			old=int(sim.clock/60.)
			print("min ",old," live ",sim.fight.crews.size()," made ",sim.made," lost ",sim.losses," jams ",sim.fleet.jams," worst ",snappedf(sim.fleet.worst,.1)," hits ",sim.fight.hits," mem ",OS.get_static_memory_usage()/1048576," nodes ",Performance.get_monitor(Performance.OBJECT_NODE_COUNT)," objects ",Performance.get_monitor(Performance.OBJECT_COUNT)," faults ",sim.faults,sim.call("brief") if sim.has_method("brief") else "")
		if sim.clock>=until:
			for q in sim.fleet.report: print("stuck ",q)
			for k in sim.prof: print("us per step ",k," ",snappedf(sim.prof[k]/float(sim.ticks),.1))
			print("BUMPS on the way ",bumps[0]," in battle ",bumps[1]," deepest ",snappedf(deepest,.01))
			var f=sim.fight
			print("visible30 ",JSON.stringify(motion))
			f.dump()
			print("metrics ",f.center," gap ",maxf(f.gap,f.clock-f.last)," peak ",f.peak)
			print("score ",JSON.stringify(sim.fight.score))
			if sim.has_method("table"): sim.table()
			print("END ok")
			get_tree().quit()
	# Count every visible opponent within 30 m, including unselected targets.
	var motion={}
	func light_motion():
		var f=sim.fight
		for c in f.crews:
			if c.role!=0: continue
			for u in f.crews:
				if c.team==u.team or c.tank.position.distance_to(u.tank.position)>=f.rules.watch: continue
				if not f.spotted(c,u) or f.field.blocked(f.eye(c.tank),f.body(u.tank)).is_finite(): continue
				var h=c.tank.hull_type
				if not motion.has(h): motion[h]=[0,0]
				motion[h][0]+=1
				if c.m.v.length()>.5: motion[h][1]+=1
				break

	# hulls in contact: in the fight (a shot in the last 6 s near by) and on the way
	var on={}
	var bumps=[0,0]
	var deepest=0.
	func touch():
		for m in sim.fleet.units:
			for u in m.near:
				if u.get_instance_id()<m.get_instance_id() or not is_instance_valid(m.body) or not is_instance_valid(u.body): continue
				if m.body.has_meta("wreck") or u.body.has_meta("wreck") or (m.tank and not m.tank.alive) or (u.tank and not u.tank.alive): continue
				var a=m.dir*(m.half_l-m.half_w*.8)
				var b=u.dir*(u.half_l-u.half_w*.8)
				var q=Geometry2D.get_closest_points_between_segments(m.p-a,m.p+a,u.p-b,u.p+b)
				var deep=m.half_w+u.half_w-q[0].distance_to(q[1])
				var key=[m,u]
				if deep>.05 and not on.has(key):
					on[key]=true
					var war=sim.fight.crews.any(func(c): return c.fighting<6. and (c.m==m or c.m==u or c.m.p.distance_to(m.p)<8.))
					bumps[int(war)]+=1
					if not war and bumps[0]<26: print("bump ",int(sim.clock)," ",m.p.snappedf(.1)," ",u.p.snappedf(.1)," ",m.why,"/",u.why," col ",m.convoy!=null,u.convoy!=null," pin ",m.pinned,u.pinned," tank ",m.tank!=null,u.tank!=null)
				elif deep<-.1: on.erase(key)
				deepest=maxf(deepest,deep)
# Without its three words it used to fail in _ready and then go on failing every frame until the time limit.
func _initialize():
	var a=OS.get_cmdline_user_args()
	if a.size()<3 or not a[1].is_valid_int() or not a[2].is_valid_float():
		printerr("ERROR: auto/run.ps1 check <auto|skirmish|bench> <seed> <game minutes>")
		quit(1)
		return
	root.add_child.call_deferred(World.new())
