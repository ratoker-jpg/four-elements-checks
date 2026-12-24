extends "res://rts/tests/speed.gd"
# The price of the shadows of trees in a real match (brief 65): auto/run.ps1 sight_speed four 2x2 40 2
# The same match with them and without, by turns of a second and a half, so whatever else runs on the PC falls on both alike.
# The fight goes on at the edge of a thick wood, not on the bare middle of the map.
var wood_=Vector2.INF
func middle()->Vector2:
	if wood_.is_finite(): return wood_
	var best=-INF
	for q in sim.woods.list:
		var room=sim.field.space(q.at+q.at.direction_to(Vector2.ZERO)*9.)
		var score=minf(q.near.size(),30.)+minf(room,6.)*2.-q.at.length()*.12
		if q.kind<sim.woods.DRY and score>best:
			best=score
			wood_=q.at+q.at.direction_to(Vector2.ZERO)*9.
	wood_=sim.field.settle(wood_,4.)
	print("T the fight is at ",wood_," trees within 20 m ",sim.woods.list.filter(func(q): return q.at.distance_to(wood_)<20.).size())
	return wood_

func measure(title:String,seconds:float):
	for i in 200:
		await process_frame
		turn(1./60.)
	var vision=sight.view.vision
	var shade=vision.shade
	var got=[{"n":0,"ms":0.,"card":0.,"fog":0.,"seen":0.,"match":0.,"all":[],"fogs":[]},{"n":0,"ms":0.,"card":0.,"fog":0.,"seen":0.,"match":0.,"all":[],"fogs":[]}]
	last=0
	for lap_ in int(seconds)*8:
		var on=int(lap_%2==0)
		vision.shade=shade if on else null
		var t=0.
		var skip=24          # frames to forget the other way
		var dt=1./120.
		while t<1500.:
			await process_frame
			var now=Time.get_ticks_usec()
			if last:
				dt=(now-last)/1e6
				t+=dt*1000.
				if skip>0: skip-=1
				else:
					var g=got[on]
					g.n+=1
					g.ms+=dt*1000.
					g.all.append(dt*1000.)
					g.card+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
					g.fog+=spent.get("fog",0)/1000.
					g.fogs.append(spent.get("fog",0)/1000.)
					g.seen+=spent.get("who is seen",0)/1000.
					g.match+=spent.get("match",0)/1000.
			last=now
			spent.clear()
			sim.prof.clear()
			turn(minf(dt,.1))
	vision.shade=shade
	for on in 2:
		var g=got[on]
		g.all.sort()
		g.fogs.sort()
		print("COST ",title," shadows ",["off","on"][on],": frame median ",snappedf(g.all[g.n/2],.001)," mean ",snappedf(g.ms/g.n,.001)," card ",snappedf(g.card/g.n,.01)," fog mean ",snappedf(g.fog/g.n,.001)," median ",snappedf(g.fogs[g.n/2],.001)," 99% ",snappedf(g.fogs[int(g.n*.99)],.01)," worst ",snappedf(g.fogs[-1],.01)," who is seen ",snappedf(g.seen/g.n,.001)," match ",snappedf(g.match/g.n,.001)," frames ",g.n)
