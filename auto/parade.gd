extends SceneTree
# 12 machines of all hulls come down the plateau, turn, cross the bridge and return to the ramp by the ford;
# 12 others drive the same road towards them. Nobody shoots. Counts touches, wrong headings and time.
# godot --headless --script auto/parade.gd -- astra|single|convoy
class World extends "res://main.gd":
	const KIT=["hunter","wasp","viking","hornet","dictator","titan","mammoth","hunter","wasp","dictator","viking","mammoth"]
	const A=["a0","a1","a2","a3","a4","a5","a6","-h4","-h5","a9","a8","a7","a3","a2","a1","h1","h2","h3"]
	const B=["-h2","-h3","a6","a5","a4","a3","a2","a1","h1","h2","h3"]
	const PLAIN_A=[[-54,-56],[-54,-28],[-54,16],[-54,54],[-46,61],[-18,50],[-18,14],[-18,-12],[-26,-21],[-52,-22],[-54,-34],[-54,-56],[-46,-66],[-22,-66],[10,-66]]
	const PLAIN_B=[[-10,66],[-46,61],[-54,54],[-54,16],[-54,-28],[-54,-56],[-46,-66],[-22,-66],[10,-66]]
	var way
	var film=true
	var frames=0
	var eye=Vector3.ZERO
	var list=[]
	var touching={}
	var count=[0,0]           # touches alone on the road, touches at the meeting
	var wrong={}
	var turns=0
	var clock=0.
	var sim
	var old
	var deepest=0.
	var done={}
	var first={}
	func _ready():
		way=OS.get_cmdline_user_args()[0]
		set_process(false)
		if way=="show": way="convoy"
		else: film=false
		setup()
		mode="check"
		stage("res://map_duel.json")
		if way=="astra":
			old=load("res://drive29.gd").new(map,JSON.parse_string(FileAccess.get_file_as_string("res://_v7/autobattle.json")))
		else:
			if film:
				mode="fly"
				effects=preload("res://vfx/movement.gd").new(self)
			sim=load("res://auto/battle.gd").new()
			add_child(sim)
			sim.start(self,"parade",0)
			sim.fleet.talk=way!="single"
		for team in 2:
			var group=[]
			for i in 12:
				var t=Tank.new()
				add_child(t)
				t.setup(KIT[i],"smoky",["green","purple"][team],i%4,i%4)
				var row=floori(i/3.)
				var col=(i%3-1)*4.
				var p=Vector2(-54+col,-56-row*5.4) if team==0 else Vector2(-6+row*5.4,66+col)
				var d=Vector2.DOWN if team==0 else Vector2.LEFT
				var pts=(PLAIN_A if team==0 else PLAIN_B).map(func(q): return Vector2(q[0],q[1]))
				list.append({"t":t,"team":team,"p":p})
				if way=="astra":
					stand(t,p,d)
					var lane=[-3.85,0.,3.85][i%3]
					for j in pts.size(): pts[j]+=Vector2(lane,0) if absf(pts[j].x)==54. else Vector2(0,lane)
					old.register(t,pts)
				else:
					var m=sim.fleet.add(t,0,p,d)
					m.lane=[-.9,0.,.9][i%3]
					list[-1].m=m
					list[-1].route=pts
					group.append(m)
			if way=="narrow" and team==1:
				for m in group:
					m.body.hide()
					sim.fleet.remove(m)
					done[m.body]=0.
			elif way in ["convoy","narrow"]:
				var c=sim.march(group,A if team==0 else B)
				if way=="narrow":
					# a gate 4 m wide in the middle of the bridge
					for i in c.line.size():
						if c.line[i].distance_to(Vector2(-54,36))<8.:
							c.left[i]=2.
							c.right[i]=2.
		if film:
			for n in units+workers: n.hide()
			cam.environment.background_color=Color("9db7c9")
			set_process(true)
			return
		while clock<260.:
			move_all(1./30.)
			clock+=1./30.
			measure()
			if done.size()==24: break
		print("PARADE ",way," touches before meeting ",count[0]," with oncoming near ",count[1]," deepest ",snappedf(deepest,.01)," hulls over 60 deg ",turns," arrived ",done.size()," of 24, time first ",snappedf(done.values().min() if done else 0.,.1)," last ",snappedf(clock,.1))
		get_tree().quit()
	# seen from above: down the slope, round the corner, over the bridge past the others
	func _process(dt):
		super._process(dt)
		if not film: return
		move_all(1./60.)
		sim.clock+=1./60.
		sim.ticks+=1
		sim.trail(1./60.)
		effects.finish(1./60.)
		frames+=1
		var mine=list.filter(func(q): return q.team==0 and q.m.convoy)
		if mine.is_empty() or frames>3300: get_tree().quit()
		var sum=Vector2.ZERO
		for q in mine: sum+=q.m.p/mine.size()
		var c=Vector3(sum.x,0,sum.y)
		eye=c if frames==1 else eye.lerp(c,.05)
		view(eye,34.,-62.,62.)
	func move_all(dt):
		if way=="astra":
			old.rebuild()
			for q in list:
				if not old.cars.has(q.t): continue
				old.navigate(q.t,dt)
				old.advance(self,q.t,dt)
				if not done.has(q.t) and old.cars.has(q.t) and old.cars[q.t].road.size()==0: done[q.t]=clock
			return
		if way=="single":
			for q in list:
				while q.route and q.m.p.distance_to(q.route[0])<9.: q.route.pop_front()
				if q.route: q.m.go(q.route[0],3.)
				elif not done.has(q.t): done[q.t]=clock
		sim.fleet.step(dt)
		if way in ["convoy","narrow"]:
			for q in list: if not done.has(q.t) and q.m.convoy==null: done[q.t]=clock
	# who has come to the end leaves the field
	func away():
		for q in list:
			if not done.has(q.t) or not q.t.visible or not sim and way!="astra": continue
			q.t.hide()
			if way=="astra": old.cars.erase(q.t)
			else: sim.fleet.remove(q.m)
	func measure():
		away()
		for i in list.size():
			var a=list[i]
			var t=a.t
			var p=Vector2(t.position.x,t.position.z)
			var f=-Vector2(t.basis.z.x,t.basis.z.z).normalized()
			a.v=p-a.p if a.has("p") else Vector2.ZERO
			a.now=p
			a.f=f
			a.p=p
		for i in list.size():
			var a=list[i]
			if done.has(a.t): continue
			# direction of the way: where the machine gets in the next seconds, by its own recent track
			if not a.has("track"): a.track=[]
			a.track.append(a.now)
			if a.track.size()>75: a.track.pop_front()
			var way_dir=a.track[-1]-a.track[0]
			if way_dir.length()>1.5:
				var off=absf(wrapf(a.f.angle()-way_dir.angle(),-PI,PI))
				var bad=off>PI/3. and a.v.length()<.12
				if bad and not wrong.get(a.t,false): turns+=1
				wrong[a.t]=bad
			for j in range(i+1,list.size()):
				var b=list[j]
				if done.has(b.t) or a.now.distance_squared_to(b.now)>25.: continue
				var la=a.f*(a.t.length_z-a.t.width*.8)
				var lb=b.f*(b.t.length_z-b.t.width*.8)
				var q=Geometry2D.get_closest_points_between_segments(a.now-la,a.now+la,b.now-lb,b.now+lb)
				var deep=a.t.width+b.t.width-q[0].distance_to(q[1])
				var key=i*100+j
				if deep>.03 and not touching.get(key,false):
					var other=list.any(func(c): return c.team!=a.team and c.now.distance_to(a.now)<14.)
					count[int(other)]+=1
					if way=="convoy" and count[0]+count[1]<12: print("touch ",snappedf(clock,.1)," ",a.now.snappedf(.1)," ",b.now.snappedf(.1)," ",a.t.hull_type," ",b.t.hull_type," ",a.team,b.team)
					touching[key]=true
				deepest=maxf(deepest,deep)
				if deep<-.1: touching[key]=false
func _initialize(): root.add_child.call_deferred(World.new())
