extends RefCounted
# Cheap country beyond the rim of a big map: the ground and the river run on from the edge, with woods and rocks fading into haze.
# Only the game camera shows it. Nothing here is passable or asked about by the game.
const WIDE=64.
const ROWS=[0.,1.,3.,6.,10.,15.,21.,28.,36.,45.,54.,64.]
var map:LandMap
var lo:Vector2
var hi:Vector2

# The place on the rim whose section a point outside repeats. Near the river it slides along the rim,
# so the stream leaves the map in its own direction instead of turning at the edge.
var ends=[]     # where a river crosses the rim: point, shift along the rim per metre outwards
func foot(p:Vector2)->Vector2:
	var c=p.clamp(lo,hi)
	var d=p.distance_to(c)
	if d==0.: return c
	for e in ends:
		if absf(c.x-e[0].x)>1.: continue
		var slide=e[1]*(12.*(1.-exp(-d/12.))+1.6*sin(d*.16)*smoothstep(0.,15.,d))
		c.y=clampf(c.y-slide*(1.-smoothstep(25.,60.,absf(c.y-e[0].y))),lo.y,hi.y)
	return c
func away(p:Vector2)->float: return p.distance_to(p.clamp(lo,hi))
func on_top(p:Vector2)->bool: return map.sample(map.hi,foot(p))>0.
# 0, 1 or 2: the floor the country beyond the rim goes on with
func storey(p:Vector2)->int: return 2 if map.three and map.sample(map.peak,foot(p))>0. else int(on_top(p))
func water(p:Vector2)->float: return LandMap.FAR if on_top(p) else map.sample(map.wet,foot(p))
func level(p:Vector2)->float:
	var q=foot(p)
	var h=LandMap.TOP*storey(p) if on_top(p) else map.below(q)
	var hill=maxf(0.,map.wave.get_noise_2d(p.x*.42+300.,p.y*.42)+.25)*3.4
	return h+hill*smoothstep(4.,34.,away(p))*smoothstep(1.,9.,water(p))

func build(s):
	map=s.map
	lo=map.org
	hi=lo+Vector2(map.gx-1,map.gz-1)*LandMap.STEP
	for r in map.rivers:
		for i in r.line.size()-1:
			for rim in [lo.x,hi.x]:
				var a=r.line[i]
				var b=r.line[i+1]
				if (a.x<rim)!=(b.x<rim): ends.append([a.lerp(b,(rim-a.x)/(b.x-a.x)),(b.y-a.y)/(b.x-a.x)*(1. if rim==hi.x else -1.)])
	ground(s)
	var rng=s.rng
	# rocks follow the edge of high ground outwards
	for side in [[lo,Vector2.RIGHT,Vector2.UP],[Vector2(lo.x,hi.y),Vector2.RIGHT,Vector2.DOWN],[lo,Vector2.DOWN,Vector2.LEFT],[Vector2(hi.x,lo.y),Vector2.DOWN,Vector2.RIGHT]]:
		var last=storey(side[0])
		for i in range(1,int(hi.x-lo.x)):
			var now=storey(side[0]+side[1]*i)
			if now!=last:
				var d=1.2
				var base=LandMap.TOP*mini(now,last)
				var tall=absi(now-last)
				while d<WIDE-8.:
					var size=rng.randf_range(2.1,3.3)
					var p=side[0]+side[1]*(i-.5+(-1. if now>last else 1.)*rng.randf_range(0.,1.1))+side[2]*d
					s.put(s.stones[[4,7,3,7,0][rng.randi()%5]],Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size,size*1.15*tall,size)),Vector3(p.x,rng.randf_range(-.2,.7)+base,p.y)),null,s.tint(.05))
					d+=size*.95
			last=now
	var z=lo.y-WIDE
	while z<hi.y+WIDE:
		var x=lo.x-WIDE
		while x<hi.x+WIDE:
			var p=Vector2(x+rng.randf_range(-1.6,1.6),z+rng.randf_range(-1.6,1.6))
			x+=4.3
			var d=away(p)
			if d<1.6 or d>WIDE-5. or water(p)<2.4: continue
			var step=absf(level(p+Vector2(2,0))-level(p-Vector2(2,0)))+absf(level(p+Vector2(0,2))-level(p-Vector2(0,2)))
			if step>2.2: continue
			var kind=map.wave.get_noise_2d(p.x*.6+70.,p.y*.6-40.)
			if rng.randf()>.92-.5*smoothstep(.1,.45,kind): continue
			var xf=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.85,1.3)),Vector3(p.x,level(p)-.05,p.y))
			if rng.randf()<.07: s.put(s.stones[rng.randi()%s.stones.size()],xf.scaled_local(Vector3.ONE*rng.randf_range(.9,2.2)),null,s.tint(.05))
			elif rng.randf()<(.8 if kind<.0 else .5): s.put(s.pines[rng.randi()%s.Biomes.PINES],xf,s.leaf,s.tint())
			else: s.put(s.woods[rng.randi()%s.Biomes.LEAFY],xf,s.leaf,s.tint())
		z+=4.3

func ground(s):
	var xs=[]
	for k in range(ROWS.size()-1,0,-1): xs.append(-ROWS[k])
	var inner=int(hi.x-lo.x)
	for i in inner+1: xs.append(float(i))
	for k in range(1,ROWS.size()): xs.append(inner+ROWS[k])
	var edge=ROWS.size()-1
	var land=SurfaceTool.new()
	var river=SurfaceTool.new()
	for st in [land,river]: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in xs.size()-1:
		for ix in xs.size()-1:
			if ix>=edge and ix<edge+inner and iz>=edge and iz<edge+inner: continue
			var q=[]
			for c in [[0,0],[1,0],[1,1],[0,1]]: q.append(lo+Vector2(xs[ix+c[0]],xs[iz+c[1]]))
			var wet=q.map(water)
			for k in [0,1,2,0,2,3]:
				var p=q[k]
				var h=level(p)
				land.set_color(Color(1,1 if on_top(p) else 0,0))
				land.set_uv(Vector2(LandMap.FAR,LandMap.FAR))
				land.set_uv2(Vector2(wet[k],h/LandMap.TOP))
				land.set_normal(Vector3(level(p-Vector2(1,0))-level(p+Vector2(1,0)),3.,level(p-Vector2(0,1))-level(p+Vector2(0,1))).normalized())
				land.add_vertex(Vector3(p.x,h,p.y))
			if wet.min()>.5: continue
			for k in [0,1,2,0,2,3]:
				var p=q[k]
				var c=foot(p)
				var along=map.sample(map.wet_s,c)
				river.set_color(Color(0,clampf((LandMap.WATER-map.below(c))*.5,0.,1.),0))
				river.set_uv(Vector2(along+(-1. if along<40. else 1.)*away(p),map.sample(map.wet_t,c)))
				river.set_uv2(Vector2(-wet[k],LandMap.FAR))
				river.set_normal(Vector3.UP)
				river.add_vertex(Vector3(p.x,LandMap.WATER,p.y))
	s.show_mesh(land.commit(),s.ground)
	s.show_mesh(river.commit(),s.water,false)
