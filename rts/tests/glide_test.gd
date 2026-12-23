extends "res://rts/tests/kit.gd"
# The picture between the steps of the match: auto/run.ps1 check_glide (a window off the screen).
#   the match is the same whatever the frame rate; a driving tank moves evenly at 144, 120, 100 and 60 frames a second.
func _initialize(): go.call_deferred()
func army():
	var out=[]
	for i in 8:
		var u=sim.spawn_tank(0,[["viking","twins"],["hunter","smoky"],["wasp","smoky"],["titan","thunder"]][i%4]+[1,1],Vector2(-8.+i*4.4,-62.),Vector2.DOWN)
		if u: out.append(u)
	return out
func print_of()->Array:
	var out=[]
	for u in sim.units.values(): if u.m: out.append([u.id,u.m.p,u.m.dir,u.hp()])
	return out
# Frames of these lengths until the clock of the match stands at `seconds`.
func ride(seconds:float,lengths:Array,watch:=Callable(),pace:=60.):
	var i=0
	while sim.ticks<roundi(seconds*pace) or sim.half_done:
		var dt:float=lengths[i%lengths.size()]
		i+=1
		sim.frame(dt)
		if watch.is_valid(): watch.call(dt)
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	var prints=[]
	for lengths in [[1./120.],[1./60.],[1./60.],[1./120.],[1./144.],[.006,.009,.007,.011]]:
		open("bare")
		var all=army()
		var foe=sim.spawn_tank(1,["mammoth","vulcan",2,2],Vector2(6,-20),Vector2.UP)
		s.cam.look_at_point(Vector2(0,-45),true)
		s.cam.size=60.
		s.cam.goal_size=60.
		s.cam.place()
		issue(all,{"type":"attack_move","point":Vector2(4,-24)})
		ride(6.,lengths)
		sim.glide.restore()
		prints.append(print_of())
		await close()
	prints=prints.slice(2)   # the first matches of a process differ a little, whatever the frame rate
	for i in [1,2,3]: ok("the match at %s is the match at 60 frames a second"%["120","144","uneven frames"][i-1],prints[i]==prints[0],"%d machines"%prints[0].size())
	for i in [1,2,3]:
		for k in prints[0].size():
			if prints[i][k]!=prints[0][k]:
				print("  first difference ",i,": ",prints[0][k]," | ",prints[i][k])
				break
	# a big battle: long steps in quarters
	var big=[]
	for lengths in [[1./60.],[1./120.],[1./144.],[.006,.009,.007,.011]]:
		open("bare")
		for team in 2: for i in 25: sim.spawn_tank(team,[["viking","twins"],["hunter","smoky"],["wasp","ricochet"],["titan","thunder"],["hunter","freeze"]][i%5]+[1,1],Vector2(-8.+i%5*4.4,(-68.+i/5*5.) if team==0 else (-20.-i/5*5.)),Vector2.DOWN if team==0 else Vector2.UP)
		for team in 2: issue(of("tank",team),{"type":"attack_move","point":Vector2(4,-44)},false,team)
		s.cam.look_at_point(Vector2(0,-45),true)
		s.cam.size=60.
		s.cam.goal_size=60.
		s.cam.place()
		ride(5.,lengths,Callable(),30.)
		big.append(print_of())
		await close()
	for i in [1,2,3]:
		for k in mini(big[0].size(),big[i].size()):
			if big[i][k]!=big[0][k]:
				print("  first difference in the big one ",i,": ",big[0][k]," | ",big[i][k])
				break
	for i in [1,2,3]: ok("a big battle at %s is the one at 60 frames a second"%["120","144","uneven frames"][i-1],big[i]==big[0],"%d machines"%big[0].size())
	for fps in [144.,120.,100.,60.]:
		open("bare")
		# this is about the picture alone: by the road the group takes another way and one of it brakes hard behind
		# another within the measured second, which is a change of speed and not a jerk of the drawing
		sim.fleet.water.road.on=false
		var all=army()
		s.cam.look_at_point(Vector2(0,-45),true)
		s.cam.size=60.
		s.cam.goal_size=60.
		s.cam.place()
		issue(all,{"type":"move","point":Vector2(4,-24)})
		ride(2.,[1./fps])
		var was={}
		var speeds={}
		ride(3.,[1./fps],func(dt):
			for u in all:
				var p:Vector3=u.body.position
				if was.has(u):
					if not speeds.has(u): speeds[u]=[]
					speeds[u].append(p.distance_to(was[u])/dt)
				was[u]=p)
		# the change of the drawn speed from frame to frame, against the speed itself
		var worst=0.
		for u in speeds:
			var list=speeds[u]
			for i in range(1,list.size()): worst=maxf(worst,absf(list[i]-list[i-1])/maxf(3.,list[i]))
		ok("a tank glides evenly at %d frames a second"%fps,worst<.12,"largest jump of speed between two frames %.1f %%"%(worst*100.))
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit()
