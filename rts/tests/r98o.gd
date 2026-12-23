extends "res://rts/tests/kit.gd"
# Review 98, objlook: do the beacons bar a way or favour a side? One part a map: check_r98o <map>
func _initialize(): go.call_deferred()
func go():
	map_name=OS.get_cmdline_user_args()[0]
	await stage()
	open("duel")
	var o=sim.objects
	var bases=sim.bases.filter(func(b): return b!=null)
	var way=func(a:Vector2,b:Vector2)->float:
		var line=sim.field.route(a,b)
		if line.is_empty() or line[-1].distance_to(b)>4.: return -1.
		var sum=0.
		for i in line.size()-1: sum+=line[i].distance_to(line[i+1])
		return snappedf(sum,.1)
	var all=func():
		var out=[]
		for i in bases.size():
			var from:Vector2=bases[i].at+bases[i].get_meta("front")*12.
			for p in o.pads: out.append(way.call(from,p.at))
			for k in bases.size(): if k>i: out.append(way.call(from,bases[k].at+bases[k].get_meta("front")*12.))
		return out
	var room=o.pads.map(func(p): return snappedf(sim.field.space(p.stand),.1))
	var before=all.call()
	o.root_posts()
	o.seeded=true
	for i in 40: works.blocks.step()
	var after=all.call()
	var worst=0.
	var shut_=0
	for i in before.size():
		if after[i]<0. and before[i]>=0.: shut_+=1
		else: worst=maxf(worst,after[i]-before[i])
	print("  ",map_name,": free ground where the beacons stand ",room,", roads ",before.size(),", longest detour ",snappedf(worst,.1)," m")
	ok(map_name+": no way is barred",shut_==0,"%d of %d"%[shut_,before.size()])
	ok(map_name+": no detour over 12 m",worst<=12.,"%.1f m"%worst)
	ok(map_name+": every beacon stands on free ground",room.all(func(r): return r>=2.),str(room))
	# from which side of the object the beacon covers: towards the nearest base or away from it
	print("  the beacon seen from the object, 1 towards its nearest base, -1 away: ",o.pads.map(func(p):
		var near=bases[0]
		for b in bases: if b.at.distance_to(p.at)<near.at.distance_to(p.at): near=b
		return snappedf(p.at.direction_to(p.stand).dot(p.at.direction_to(near.at)),.1)))
	print("END PASS ",passed," BAD ",failed)
	quit()
