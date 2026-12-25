extends "res://rts/tests/speed.gd"
# What a frame costs beside the steps of the match: auto/run.ps1 frame_price <map> <preset> <tanks> [rounds], RTS_HOURS=night,day
#   PRICE  what the scripts of a frame take, piece by piece, by the clock
#   OFF    what the engine and the video card save when a thing is not drawn: blocks of frames with it and without it by
#          turns in the same battle, so whatever else runs on the PC falls on both alike. The steps are taken away.
const BLOCK=36           # frames, the first four are not counted
var skip={}
var hours=[]
func go():
	hours=Array(OS.get_environment("RTS_HOURS").split(",")) if OS.has_environment("RTS_HOURS") else ["night","day"]
	super.go()

# The frame of match.gd taken apart, in its own order.
func turn(dt:float):
	var left:float=minf(dt,.1)*sim.rate
	call_("steps and places",sim.ride.bind(left))
	call_("explosions",sim.flames.bind(left))
	call_("tracks and dust",sim.trail.bind(left))
	call_("prints to the card",sim.stage.effects.finish.bind(left))
	call_("workers",func():
		for q in sim.units.values():
			if not q.worker(): continue
			var t:float=sim.show_time(q,left)
			if t>0.: q.body.rig._process(t))
	call_("houses",sim.works.animate.bind(left))
	call_("drones",sim.drones.animate.bind(left))
	call_("woods",sim.woods.animate.bind(left))
	call_("camera",s.cam.update.bind(minf(dt,.1)))
	call_("marks",func():
		s.marks.update(dt)
		s.ghost.update())
	s.left-=dt
	if s.left<=0.:
		s.left=.1
		call_("state for the plates",s.ui.refresh)
	if skip.has("lamps"): s.sky.paint(false)
	else: call_("sky and lamps",s.sky._process.bind(dt))
	if not skip.has("plates"): call_("plates",hud._process.bind(dt))
	call_("who is seen",sight._process.bind(dt))
	call_("fog",sight.view._process.bind(dt))

func things()->Array:
	var fx=sim.fight.fx
	var out=[
		["lamps",func(yes): 
			s.sky.lamps.light.enabled=yes
			s.sky.lamps.bulbs.transparency=0. if yes else 1.],
		["plates",func(yes): hud.visible=yes],
		["fog over the picture",func(yes): sight.view.fog.enabled=yes],
		["shadows of the sun",func(yes): world.sun.shadow_enabled=yes],
		["explosions",func(yes): if fx is Node3D: fx.visible=yes],
		["dust",func(yes): for q in world.get_children(): if q is MultiMeshInstance3D and q.multimesh==world.effects.pool: q.visible=yes],
		["all of the 3D picture",func(yes): root.disable_3d=not yes],
		["everything, the scripts too",func(_yes): pass]]
	return out

func measure(title:String,rounds:float):
	if not title.get_slice(" ",3) in hours: return
	# speed.gd stands the hours still: the light has to be told
	sim.daylight=sim.day.daylight()
	s.sky.paint(true)
	for i in 120:
		await process_frame
		turn(1./60.)
	var rows={}
	var parts={}
	var frames=0
	var bare=0.
	var bare_n=0
	var all_=[]              # whole frames and what is left of them without the steps: the best tenth hardly feels other programs
	var rest=[]
	var steps=[0,0]
	var tick_=0
	var whole=0.
	var card=0.
	var draw=0.
	for lap_ in int(rounds):
		for thing in things():
			for off in [false,true]:
				skip.clear()
				if off: skip[thing[0]]=true
				thing[1].call(not off)
				var still:bool=off and thing[0].begins_with("everything")
				last=0
				var dt=1./90.
				for i in BLOCK:
					await process_frame
					var now=Time.get_ticks_usec()
					if last:
						dt=(now-last)/1e6
						if i>4:
							var step:float=sim.prof.get("fight",0)+sim.prof.get("fleet",0)+sim.prof.get("manage",0)
							var ms:float=dt*1000.-step/1000.
							var key=[thing[0],off]
							if not rows.has(key): rows[key]=[]
							rows[key].append(ms)
							if not off:
								all_.append(dt*1000.)
								rest.append(ms)
								steps[0]+=int(step)
								steps[1]+=sim.ticks-tick_
								frames+=1
								whole+=dt*1000.
								card+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
								draw+=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
								spent["steps and places"]=maxi(0,spent.get("steps and places",0)-int(step))
								spent["the steps of the match"]=int(step)
								var mine=0
								for k in spent:
									parts[k]=parts.get(k,0)+spent[k]
									mine+=spent[k]
								parts["the engine and waiting"]=parts.get("the engine and waiting",0)+int(dt*1e6)-mine
								if step==0.:
									bare+=dt*1000.
									bare_n+=1
					last=now
					spent.clear()
					sim.prof.clear()
					tick_=sim.ticks
					if not still: turn(minf(dt,.05))
				thing[1].call(true)
	skip.clear()
	print("PRICE ",title,": frame ",snappedf(whole/frames,.01)," ms, card ",snappedf(card/frames,.01),", drawing ",snappedf(draw/frames,.01),", without a step ",snappedf(bare/maxi(1,bare_n),.01)," (",bare_n," frames of ",frames,")")
	all_.sort()
	rest.sort()
	print("PRICE ",title,", the best tenth and the middle: frame ",snappedf(all_[all_.size()/10],.01)," ",snappedf(all_[all_.size()/2],.01),", without the steps ",snappedf(rest[rest.size()/10],.01)," ",snappedf(rest[rest.size()/2],.01),", ms a step ",snappedf(steps[0]/1000./maxi(1,steps[1]),.01))
	var keys=parts.keys()
	keys.sort_custom(func(a,b): return parts[a]>parts[b])
	for k in keys: print("PRICE ",title,", ",k,": ",snappedf(parts[k]/1000./frames,.01))
	for thing in things():
		var a=rows[[thing[0],false]]
		var b=rows[[thing[0],true]]
		print("OFF ",title,", ",thing[0],": with ",snappedf(mean(a),.01)," without ",snappedf(mean(b),.01)," saves ",snappedf(mean(a)-mean(b),.01)," (sure to ",snappedf(sqrt(spread_of(a)/a.size()+spread_of(b)/b.size()),.01),")")
func mean(list:Array)->float: return list.reduce(func(x,y): return x+y,0.)/list.size()
func spread_of(list:Array)->float:
	var m=mean(list)
	return list.reduce(func(x,y): return x+(y-m)*(y-m),0.)/list.size()
