extends RefCounted
# Places for a group around the point of an order: nobody is sent to the same spot, the leaders take the front row.

# movers, their starting places (queued orders start from the previous point), the point. Returns a place per mover.
static func places(field,movers:Array,from:Array,to:Vector2,cfg)->Array:
	var n=movers.size()
	var out=[]
	out.resize(n)
	if n==0: return out
	var keep=0.
	var wide=0.
	var long=0.
	var mid=Vector2.ZERO
	for i in n:
		keep=maxf(keep,movers[i].keep)
		wide=maxf(wide,movers[i].half_w)
		long=maxf(long,movers[i].half_l)
		mid+=from[i]
	mid/=n
	var goal=field.settle(to,keep+.1)
	var dir=(goal-mid).normalized()
	if dir==Vector2.ZERO: dir=Vector2.DOWN
	var right=Vector2(-dir.y,dir.x)
	var side=wide*2.+cfg.gap_side
	var back=long*2.+cfg.gap_long
	var cols=clampi(ceili(sqrt(n*cfg.columns)),1,n)
	var rows=ceili(n/float(cols))
	# front to back by who is ahead now, left to right inside a row: nobody has to cross another
	var order=range(n)
	order.sort_custom(func(a,b): return (from[a]-mid).dot(dir)>(from[b]-mid).dot(dir))
	var taken=[]
	for r in rows:
		var row=order.slice(r*cols,mini(n,(r+1)*cols))
		row.sort_custom(func(a,b): return (from[a]-mid).dot(right)<(from[b]-mid).dot(right))
		for k in row.size():
			var want=goal+right*(k-(row.size()-1)*.5)*side+dir*((rows-1)*.5-r)*back
			var p=free_spot(field,want,goal,movers[row[k]].keep,taken,minf(side,back)*.9)
			taken.append(p)
			out[row[k]]=p
	return out

# The wanted place, or the nearest one that is open, on the same ground as the goal and not taken.
static func free_spot(field,want:Vector2,goal:Vector2,keep:float,taken:Array,gap:float)->Vector2:
	for j in 160:
		var q=want+Vector2.RIGHT.rotated(j*2.4)*sqrt(j)*1.1
		if field.space(q)<keep+.05: continue
		if taken.any(func(t): return t.distance_to(q)<gap): continue
		# in plain sight of a place already given out: reached the same way, no road to look for
		# (in a pocket by the rocks the road was searched hundreds of times for one order)
		if q.distance_to(goal)>3. and not field.straight(goal,q,.9) and not taken.any(func(t): return t.distance_to(q)<gap*3. and field.straight(t,q,.9)):
			var path=field.route(goal,q)
			if path.is_empty() or path[-1].distance_to(q)>3. or path.size()*2.>q.distance_to(goal)*2.+8.: continue
		return q
	return field.settle(want,keep)
