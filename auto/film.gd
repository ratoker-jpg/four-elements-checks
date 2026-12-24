extends Node
# The demo reel. Nothing is staged: the battle runs by itself, the camera skips the dull minutes.
# Each take: when it starts, how long it lasts, the speed of time, camera from -> to as [x, z, size, yaw].
var fly
var battle
var i=-1
var t=0.
var armed=0
var frames=0
var centre=Vector3.ZERO
var follow=null
var cuts=[]
var takes=[
 {"at":2.,"long":6.,"rate":1.,"from":[-80,-72,46,35],"to":[-84,-76,36,32]},
 {"at":12.5,"long":7.,"rate":1.,"from":[-95,-76,17,30],"to":[-95,-76,15.5,38]},
 {"at":70.,"long":8.,"rate":5.,"from":[-61,-78,27,30],"to":[-59,-78,24,38]},
 {"near":"gate","after":100.,"long":8.5,"rate":1.,"from":[-54,-74,20,32],"to":[-52,-70,22,38]},
 {"near":"dump","after":121.,"long":7.,"rate":1.,"size":[17,15],"yaw":[35,30]},
 {"near":"column","after":135.,"long":7.,"rate":1.,"size":[25,27],"yaw":[35,42]},
 {"near":"bridge","after":180.,"long":10.5,"rate":1.,"size":[27,23],"yaw":[35,46]},
 {"near":"ford","after":225.,"long":10.5,"rate":1.,"size":[27,24],"yaw":[35,28]},
 {"near":"heart","after":290.,"long":12.,"rate":1.,"size":[46,30],"yaw":[35,40]},
]
func start(f,b):
	fly=f
	battle=b
	process_priority=-10
	fly.hint=false
	# the frame clock runs, the game moves only when the film asks
	battle.paused=true
	next()

func next():
	i+=1
	t=0.
	armed=0
	follow=null
	if i>=takes.size():
		print("CUTS ",cuts)
		get_tree().quit()

func mean(list)->Vector2: return list.reduce(func(a,b): return a+b,Vector2.ZERO)/maxi(1,list.size())
# Busy tanks of both sides round a place.
func hot(p:Vector2,r:float)->Array:
	var n=[0,0]
	var at=[]
	for c in battle.fight.crews:
		if c.fighting<1.8 and c.m.p.distance_to(p)<r:
			n[c.team]+=1
			at.append(c.m.p)
	return [mini(n[0],n[1]),n[0]+n[1],mean(at)]

func found(k)->bool:
	if battle.clock<k.get("after",0.): return false
	match k.near:
		"dump":
			for s in battle.sides:
				for h in s.harvesters:
					if s.team==0 and h.state=="turn" and h.site.type=="separator":
						follow=h.m
						centre=fly.main.place(h.spot)
						return true
		"gate":
			return battle.sides[0].eco.sites[2].phase=="make" and battle.sides[0].eco.sites[2].left<2.
		"column":
			for s in battle.sides:
				if s.team==1: continue
				var g=battle.fight.crews.filter(func(c): return c.team==0 and c.wave==s.waves and c.wave>0).map(func(c): return c.m.p)
				if g.size()>=4 and (mean(g).y>-48. and mean(g).y<-25. or mean(g).x>-42. and mean(g).x<-20. and mean(g).y<-55.):
					centre=fly.main.place(mean(g))
					follow=s.waves
					return true
		"bridge":
			for p in [Vector2(-54,36),Vector2(54,-36)]:
				var h=hot(p,15.)
				if h[0]>=2 and h[1]>=4:
					centre=fly.main.place(h[2])
					return true
		"ford":
			for p in [Vector2(-18,0),Vector2(18,0)]:
				var h=hot(p,13.)
				if h[0]>=3 and h[1]>=6:
					centre=fly.main.place(h[2])
					return true
		"heart":
			var h=hot(Vector2.ZERO,30.)
			if h[0]>=4 and h[1]>=10:
				centre=Vector3(h[2].x,0,h[2].y)
				return true
	return false

func _process(_dt):
	frames+=1
	var k=takes[i]
	if armed==0:
		var go=false
		for j in 24:
			battle.step(1./30.)
			if j%6==5: battle.flames(.2)
			go=battle.clock>=k.at if k.has("at") else found(k)
			if go: break
		battle.trail(.2)
		if battle.clock>1500.: go=true
		if not go: return
		armed=1
		# the skipped minutes leave no dust behind
		fly.main.effects.total=0
		fly.main.effects.pool.visible_instance_count=0
		print("take ",i," clock ",snappedf(battle.clock,.1)," live ",battle.fight.crews.size())
	battle.paused=false
	battle.rate=k.rate
	armed+=1
	if armed==20: cuts.append(frames)
	if armed>20: t+=1./60.
	var f=smoothstep(0.,1.,clampf(t/k.long,0.,1.))
	if k.has("from"):
		fly.focus=fly.main.place(Vector2(lerpf(k.from[0],k.to[0],f),lerpf(k.from[1],k.to[1],f)))
		fly.size=lerpf(k.from[2],k.to[2],f)
		fly.yaw=lerpf(k.from[3],k.to[3],f)
	else:
		var want=centre
		if follow is int:
			var g=battle.fight.crews.filter(func(c): return c.team==0 and c.wave==follow).map(func(c): return c.m.p)
			if g: want=fly.main.place(mean(g))
		elif k.near in ["bridge","ford","heart"]:
			var h=hot(Vector2(centre.x,centre.z),13. if k.near!="heart" else 20.)
			if h[1]>2: want=fly.main.place(h[2])
		if armed>3: centre=centre.lerp(want,.02)
		fly.focus=centre
		fly.size=lerpf(k.size[0],k.size[1],f)
		fly.yaw=lerpf(k.yaw[0],k.yaw[1],f)
	fly.goal_size=fly.size
	if t>=k.long:
		cuts[-1]=[cuts[-1],frames]
		battle.paused=true
		battle.rate=1.
		next()
