extends RefCounted
# The country as somebody has lived in it (docs/15): boulders with moss, roads that thin out into a path, a reason for every
# clearing, young trees and fallen leaves at the edge of a wood, scree under a cliff, mud at a ford.
# It is laid over a map that is ready, only where there is a picture. Nothing here shuts the way, fells a tree or draws lots of
# the map: the baked land, its mark and the ground to drive by are the same with it and without. RTS_DRESS=off: on no map.
#   await Dressing.new().lay(stage)    once a map stands; everything goes away with stage.scenery
# On the ground it paints a picture of its own, a point every half metre as the grid of the map, read by land.gdshader:
#   R how many metres the edge of a road has drawn back (0..4), G bare earth where there was none, B wet, A burnt
const Models=preload("res://rts/dressing/models.gd")
const Flora=preload("res://rts/flora/flora.gd")
const Landmarks=preload("res://rts/dressing/landmarks.gd")
const Props=preload("res://rts/dressing/props.gd")
const DUFF={"green":1.0,"snow":.95,"sand":.90,"ash":.80}      # how dark the floor of a wood is against its leaves
const TRAIL=13.          # metres over which a road that leads nowhere narrows
var main
var map
var lot=RandomNumberGenerator.new()
var wear:PackedByteArray
var floor_:PackedByteArray      # two values a point. The floor of a wood: 0 meadow, 255 needles and old leaves; and where no ruts are drawn
var count={}             # what was laid, how many
var told_=[]             # [what, place, the way it faces]: for whoever wants to look at the scenes
var used_={}
var kept=[]              # [place, radius] of the scenes: nothing else is strewn there

# breath: called between the parts with the share that is done, so the bar of the loading does not stand still for a second.
func lay(stage,breath:=Callable()):
	var told=OS.get_environment("RTS_DRESS")
	if stage.scenery==null or told=="off": return
	main=stage
	map=stage.map
	lot.seed=int(map.rng.seed)*7+107
	wear.resize(map.gx*map.gz*4)
	floor_.resize(map.gx*map.gz*2)
	main.flushed=maxi(main.flushed,100000)      # names of its own: a felled tree is looked for by the name of its batch
	Flora.land=main.biome
	var t=Time.get_ticks_msec()
	var parts=[taken,boulders,mouths,landings,blunt,roads,yards,edges,cliffs,shores,fords,func(): if Props.wanted(main): Props.lay(self)]
	var clock=t
	for i in parts.size():
		parts[i].call()
		if breath.is_valid() and Time.get_ticks_msec()-clock>60:
			await breath.call(float(i)/parts.size())
			clock=Time.get_ticks_msec()
	var before=main.scenery.get_child_count()
	main.flush()
	var crush=preload("res://rts/dressing/crush.gd").new()
	crush.take(main,main.scenery.get_children().slice(before))
	main.scenery.add_child(crush)
	main.set_meta("crush",crush)
	Landmarks.lay(self,main.map_name)
	before=main.scenery.get_child_count()
	main.flush()
	# they are no plants: no floor of a faction swallows them
	for n in main.scenery.get_children().slice(before): n.set_meta("skin","landmark")
	main.set_meta("scenes",told_)
	paint()
	print("dressed in ",Time.get_ticks_msec()-t," ms ",count)

var pads=[]
# Landings of the beacons, headquarters: no scene there.
func taken():
	var list=map.data.get("objects",[])
	if list.is_empty() and FileAccess.file_exists("res://rts/objects_pads.json"):
		list=JSON.parse_string(FileAccess.get_file_as_string("res://rts/objects_pads.json")).get(main.map_file.get_file().get_basename().trim_prefix("map_"),[])
	for q in list:
		kept.append([map.pt(q.at),10.])
		pads.append([map.pt(q.at)])
	for b in map.data.buildings: if b.type=="hq": kept.append([map.pt(b.at),12.])

# ---------- hands ----------
# The same thing on every part of the map, turned as the part is.
func put(kind:String,k:int,p:Vector2,size:float,dir:Vector2,shadow:=false,sink:=0.):
	var mesh=Models.model(kind,k)
	if not shadow: mesh.set_meta("small",true)
	# small, but a thing one looks at: no quality leaves it out (graphics.gd, blades)
	if not kind in ["pebbles","litter","tread","stripe"]: mesh.set_meta("thing",true)
	place(mesh,p,size,dir,sink)
	count[kind]=count.get(kind,0)+1
func place(mesh:ArrayMesh,p:Vector2,size:float,dir:Vector2,sink:=0.,lean:=false,skin=null):
	var ink=1.+lot.randf_range(-.05,.05)
	for m in map.sym:
		var q:Vector2=m*p
		var d:Vector2=m*dir
		if not map.inside(q,.6): continue
		var at=Vector3(q.x,map.height_at(q)-sink,q.y)
		var turned=Basis(Vector3.UP,atan2(-d.y,d.x))
		if lean:
			var x=map.height_at(q+d*.7)-map.height_at(q-d*.7)
			var side=d.orthogonal()
			var z=map.height_at(q+side*.8)-map.height_at(q-side*.8)
			var up=(Vector3.UP-Vector3(d.x,0,d.y)*x/1.4-Vector3(side.x,0,side.y)*z/1.6).normalized()
			var fore=(Vector3(d.x,0,d.y)-up*up.dot(Vector3(d.x,0,d.y))).normalized()
			turned=Basis(fore,up,fore.cross(up))
		main.put(mesh,Transform3D(turned.scaled(Vector3.ONE*size),at),skin if skin else main.leaf,Color(ink,ink,ink))
func any()->Vector2: return Vector2.from_angle(lot.randf()*TAU)
# The print of a tank that drove here: from p, `long` metres, turning by `bend` a metre. Worn: how much of it is gone.
func roll(p:Vector2,dir:Vector2,long:float,bend:=0.,worn:=.30,road_only:=false):
	var s=0.
	while s<long:
		# at both ends it comes out of nothing and goes into nothing
		var thin=maxf(worn,.75*maxf(1.-s/3.5,1.-(long-s)/3.5))
		if lot.randf()>=thin and map.inside(p,1.5) and (not road_only or dirt(p)<-.9) and map.solid[map.nearest(p)]==0 and map.sample(map.wet,p)>-.4:
			var m=Models.model("tread",lot.randi()%4+(4 if dirt(p)+wear[(int((p.y-map.org.y)*2.)*map.gx+int((p.x-map.org.x)*2.))*4]/64.>.2 else 0))
			m.set_meta("small",true)
			place(m,p,1.,dir,0.,true)
			count.tread=count.get("tread",0)+1
		dir=dir.rotated(bend*1.5+lot.randf_range(-.02,.02))
		p+=dir*1.5
		s+=1.5
func dirt(p:Vector2)->float: return map.sample(map.dirt_top if map.sample(map.hi,p)>0. else map.dirt,p)
# Level ground round a point, dry, with nothing standing on it.
func open(p:Vector2,r:float)->bool:
	if not map.inside(p,r+1.) or map.near_ore(p,r*.6): return false
	var h=map.height_at(p)
	if map.solid[map.nearest(p)]>0 or (map.sample(map.wet,p)<1.5 and h<3.) or map.bridge_at(p,1.): return false
	for i in 6:
		var q=p+Vector2.from_angle(i*TAU/6)*r
		if absf(map.height_at(q)-h)>.14 or map.solid[map.nearest(q)] in [1,3]: return false
	return not kept.any(func(k): return k[0].distance_to(p)<k[1]+r)
func keep(p:Vector2,r:float): for q in map.images(p): kept.append([q,r])
# Paints a round of the picture: ink(distance, place) gives the four values, the larger of the old and the new stays.
func brush(p:Vector2,r:float,ink:Callable):
	for m in map.sym:
		var q:Vector2=m*p
		var a=((q-map.org-Vector2(r,r))*2.).ceil().max(Vector2.ZERO)
		var b=((q-map.org+Vector2(r,r))*2.).floor().min(Vector2(map.gx-1,map.gz-1))
		var back:Transform2D=m.affine_inverse()
		for z in range(int(a.y),int(b.y)+1):
			for x in range(int(a.x),int(b.x)+1):
				var at=map.org+Vector2(x,z)*.5
				var far=at.distance_to(q)
				if far>r: continue
				var v:Color=ink.call(far,back*at)
				var k=(z*map.gx+x)*4
				for i in 4: if v[i]>0.: wear[k+i]=maxi(wear[k+i],int(clampf(v[i],0.,1.)*255.))
func paint():
	var im=Image.create_from_data(map.gx,map.gz,false,Image.FORMAT_RGBA8,wear)
	var picture=ImageTexture.create_from_image(im)
	main.ground.set_shader_parameter("wear",picture)
	main.ground.set_shader_parameter("wood_floor",ImageTexture.create_from_image(Image.create_from_data(map.gx,map.gz,false,Image.FORMAT_RG8,floor_)))
	var inks=Models.FALLEN[main.biome].map(func(q): return Color(q).srgb_to_linear())
	main.ground.set_shader_parameter("duff_deep",Vector3(inks[0].r,inks[0].g,inks[0].b)*DUFF[main.biome])
	main.ground.set_shader_parameter("duff_light",Vector3(inks[1].r,inks[1].g,inks[1].b)*DUFF[main.biome]*1.25)
	main.ground.set_shader_parameter("wear_box",Vector4(map.org.x-.25,map.org.y-.25,2./map.gx,2./map.gz))
static func clean(stage):
	stage.ground.set_shader_parameter("wear_box",Vector4.ZERO)
	stage.set_meta("scenes",[])
	if stage.has_meta("crush"): stage.remove_meta("crush")
# A match begins: what was run over in the last one is whole again.
static func follow(stage,sim):
	if stage.has_meta("crush"): stage.get_meta("crush").follow(sim)

func tufts(p:Vector2,r:float,many:int,size:=1.):
	for i in many:
		var q=p+any()*r*lot.randf_range(.88,1.25)
		if dirt(q)<.4 or absf(map.height_at(q)-map.height_at(p))>.25: continue
		place(tuft(lot.randi()%2),q,size*lot.randf_range(.65,1.15),any())
func tuft(k:int)->ArrayMesh:
	var m=Flora.model("tuft",k)
	m.set_meta("small",true)
	return m

# ---------- boulders ----------
# The round boulder of the first set (kind 0) came out a cube. Its instances are found by their places and give way.
func boulders():
	var spots={}
	for q in map.stones: if int(q[4])==0: spots[Vector2i(roundi(q[0]*20.),roundi(q[2]*20.))]=q
	var gone=0
	for n in main.scenery.get_children():
		if not n is MultiMeshInstance3D or n.get_meta("skin","")!="rock": continue
		var mm:MultiMesh=n.multimesh
		for i in mm.instance_count:
			var xf=mm.get_instance_transform(i)
			var key=Vector2i(roundi(xf.origin.x*20.),roundi(xf.origin.z*20.))
			if not spots.has(key) or absf(xf.origin.y-spots[key][1])>.05: continue
			mm.set_instance_transform(i,Transform3D(xf.basis.scaled(Vector3.ONE*.0001),xf.origin))
			gone+=1
	count.cubes=gone
	for q in spots.values():
		var p=Vector2(q[0],q[2])
		var size:float=q[3]
		var k=lot.randi()%Models.BOULDERS
		var ink=1.+lot.randf_range(-.04,.04)
		var dir=any()
		var mesh=Models.model("boulder",k)
		main.put(mesh,Transform3D(Basis(Vector3.UP,atan2(-dir.y,dir.x)).scaled(Vector3.ONE*size*1.04),Vector3(p.x,q[1]-.10*size,p.y)),main.leaf,Color(ink,ink,ink))
		foot(p,size)

# What gathers at the foot of a stone: grass, a couple of chips, on snow and sand a drift on the lee side.
func foot(p:Vector2,size:float):
	var h=map.height_at(p)
	for i in int(3.+size*3.):
		var q=p+any()*size*lot.randf_range(.92,1.22)
		if dirt(q)<.3 or map.sample(map.wet,q)<1.2 and h<3. or absf(map.height_at(q)-h)>.2: continue
		one(tuft(lot.randi()%2),q,lot.randf_range(.6,1.05)*minf(1.2,.6+size*.3),any())
	if main.biome in ["snow","sand"] and size>.7:
		var q=p+Vector2(.55,.83)*size*.80
		if absf(map.height_at(q)-h)<.15 and dirt(q)>.8: one(Models.model("drift",lot.randi()%2),q,size*.85,Vector2(.83,-.55))
# One thing in one place only.
func one(mesh:ArrayMesh,p:Vector2,size:float,dir:Vector2):
	var ink=1.+lot.randf_range(-.05,.05)
	main.put(mesh,Transform3D(Basis(Vector3.UP,atan2(-dir.y,dir.x)).scaled(Vector3.ONE*size),Vector3(p.x,map.height_at(p),p.y)),main.leaf,Color(ink,ink,ink))

# The foot of a ramp ends like a board: the corners are worn round, tanks have rolled up and down in their own lines, stones
# have come off its edges.
func mouths():
	var list=[]
	for r in map.ramps: list.append([r.top+r.down*r.long,r])
	for q in firsts(list):
		var r=q[1]
		for side in [-1.,1.]:
			var c:Vector2=q[0]+r.side*side*(r.half+.2)
			brush(c+r.down*.3,2.9,func(far,_at): return Color(.80*(1.-smoothstep(.9,2.8,far)),0,0,0))
			# outside, along the whole wall
			var a=r.long+1.6
			while a>-1.:
				var p=r.top+r.down*a+r.side*side*(r.half+lot.randf_range(2.1,3.0))
				a-=lot.randf_range(1.5,2.6)
				if map.height_at(p)>r.base+.6 or map.sample(map.slope_f,p)>-.25 or map.solid[map.nearest(p)]==3 or map.near_ore(p,.5): continue
				put("scree",lot.randi()%3,p-r.side*side*.35,lot.randf_range(.9,1.5),r.down*side)
				if lot.randf()<.6: tufts(p,.8,2,.95)
			# inside, what has rolled down to the wheels
			for n in int(r.long*.9):
				var p=r.top+r.down*lot.randf_range(.6,r.long)+r.side*side*(r.half-lot.randf_range(.1,1.0))
				var m=Models.model("pebbles",lot.randi()%3)
				m.set_meta("small",true)
				place(m,p,lot.randf_range(.45,.95),any(),0.,true)
		var lanes=1
		for n in 2:
			var from:Vector2=r.top-r.down*2.+r.side*lerpf(-r.half+1.7,r.half-1.7,float(n)/lanes)+r.side*lot.randf_range(-.4,.4)
			roll(from,r.down.rotated(lot.randf_range(-.07,.07)),r.long+lot.randf_range(3.,6.),lot.randf_range(-.014,.014),.52,true)

# ---------- landings ----------
# The clearing where a beacon comes down: level and empty in the middle, but not unused. Old paint round it, tracks of those who
# fought for it, a puddle that has stood since autumn.
func landings():
	for q in firsts(pads):
		var c:Vector2=q[0]
		var spin=lot.randf()*TAU
		for i in 22:
			if lot.randf()<.34: continue
			var v=Vector2.from_angle(spin+i*TAU/22.)
			if dirt(c+v*6.6)<1.: put("stripe",0,c+v*6.6,1.35,v.orthogonal())
		for i in 4:
			var v=Vector2.from_angle(spin+.4+i*TAU/4.)
			for n in 3: if lot.randf()<.75 and dirt(c+v*(7.6+n*1.15))<1.: put("stripe",1,c+v*(7.6+n*1.15),1.,v)
		var v0=Vector2.from_angle(spin+1.1)
		roll(c+v0*10.5,-v0.rotated(.25),20.,-.018,.28)
		roll(c-v0.orthogonal()*10.,v0.orthogonal().rotated(-.35),13.,.075,.42)
		roll(c+v0.rotated(2.1)*7.4,v0.rotated(2.1).orthogonal(),15.,.128,.40)
		var p=c+v0.rotated(-.9)*4.3
		if main.biome=="snow":
			put("ice",0,p,1.25,v0)
			put("ice",1,c+v0.rotated(2.5)*7.8,.80,v0.rotated(.8))
		else:
			for w in [[p,2.2],[c+v0.rotated(2.5)*7.4,1.5]]: brush(w[0],w[1],func(far,_at): return Color(0,0,1.-smoothstep(w[1]*.35,w[1],far),0))
		brush(c+v0.rotated(3.6)*5.2,2.6,func(far,_at): return Color(0,0,0,.42*(1.-smoothstep(.6,2.5,far))))
		count.landings=count.get("landings",0)+1

# The pattern of ruts follows a road round its end like a hairpin. Nobody drives so: past the end there is none.
func blunt():
	for r in map.roads:
		for e in 2:
			var end:Vector2=r.line[0 if e==0 else -1]
			var next:Vector2=r.line[mini(3,r.line.size()-1) if e==0 else maxi(0,r.line.size()-4)]
			var out=(end-next).normalized()
			if map.roads.any(func(o): return o!=r and map.nearest_on(o.line,end)<4.): continue
			var a=((end-map.org-Vector2(5,5))*2.).ceil().max(Vector2.ZERO)
			var b=((end-map.org+Vector2(5,5))*2.).floor().min(Vector2(map.gx-1,map.gz-1))
			for z in range(int(a.y),int(b.y)+1):
				for x in range(int(a.x),int(b.x)+1):
					var past=(map.org+Vector2(x,z)*.5-end).dot(out)
					if past>-3.: floor_[(z*map.gx+x)*2+1]=int(255.*smoothstep(-3.,-.6,past))

# ---------- roads ----------
# Ends of roads that lead nowhere: [end, the way out of it, points from the end inwards, half width]
static func loose(the_map)->Array:
	var out=[]
	var yards_=the_map.data.get("yards",[])
	for r in the_map.roads:
		for e in 2:
			var line=Array(r.line) if e==0 else Array(r.line).slice(0,r.line.size())
			if e==1: line.reverse()
			var p:Vector2=line[0]
			if not the_map.inside(p,3.): continue
			if the_map.roads.any(func(o): return o!=r and the_map.nearest_on(o.line,p)<pow(o.half+3.,2.)): continue
			if yards_.any(func(y): return ((p-the_map.pt(y.at))/(the_map.pt(y.size)+Vector2(3,3))).length()<1.): continue
			if the_map.data.buildings.any(func(b): return b.type=="hq" and the_map.pt(b.at).distance_to(p)<13.): continue
			if the_map.near_ore(p,3.) or the_map.ford_at(p,4.) or the_map.bridge_at(p,4.) or the_map.sample(the_map.wet,p)<4. or the_map.sample(the_map.slope_f,p)>-1.: continue
			out.append([p,(p-line[mini(4,line.size()-1)]).normalized(),line,r.half])
	return out
# Of every set of twins the first.
func firsts(list:Array)->Array:
	var out=[]
	for q in list: if not out.any(func(o): return map.images(o[0]).any(func(t): return t.distance_to(q[0])<2.)): out.append(q)
	return out
func roads():
	for q in firsts(loose(map)):
		var line:Array=q[2]
		var half:float=q[3]
		var walked=0.
		var i=0
		while i<line.size()-1 and walked<TRAIL:
			var p:Vector2=line[i]
			var here=walked
			brush(p,half+1.9,func(far,at):
				var k=1.-here/TRAIL
				return Color((half+.7)*pow(k,1.15)*.25*(1. if far<half+1.9 else 0.),0,0,0))
			walked+=line[i].distance_to(line[i+1])*2.
			i+=2
		var goal=clearing(q[0]+q[1]*lot.randf_range(6.,8.5),2.6)
		if goal!=Vector2.INF: scene(goal,(goal-q[0]).normalized(),2.6)
		else: goal=q[0]+q[1]*7.
		path(line[mini(8,line.size()-1)],q[0],goal)
		count.ends=count.get("ends",0)+1
# A trodden thread from the last of the road to what it was made for, thinner with every step.
func path(from:Vector2,over:Vector2,to:Vector2):
	var side=(to-from).orthogonal().normalized()*lot.randf_range(-1.6,1.6)
	var long=from.distance_to(over)+over.distance_to(to)
	var n=int(long/.55)
	for i in n:
		var t=float(i)/n
		var p=from.bezier_interpolate(over+side,over.lerp(to,.5)-side,to,t)
		var gone=smoothstep(1.,.35,t)
		brush(p,1.7,func(far,_at): return Color(0,lerpf(.45,.60,gone)*(1.-smoothstep(.30,1.7,far)*.62),0,0))
		if lot.randf()<.20 and dirt(p)>.6: tufts(p+(to-from).orthogonal().normalized()*(1.2 if lot.randf()<.5 else -1.2),.3,2)

# ---------- clearings ----------
func yards():
	var list=[]
	for y in map.data.get("yards",[]): list.append([map.pt(y.at),map.pt(y.size)])
	for q in firsts(list):
		var c:Vector2=q[0]
		var size:Vector2=q[1]
		var gap=(c-nearest_road(c)[0]).abs()/(size+Vector2(1.5,1.5))
		if gap.length()>1.: alone(c,size)
		else: used(c,size)
		count.yards=count.get("yards",0)+1
# A place on the nearest road, and that road.
func nearest_road(p:Vector2)->Array:
	var best=[Vector2.INF,null]
	for r in map.roads: for a in r.line: if a.distance_squared_to(p)<best[0].distance_squared_to(p): best=[a,r]
	return best
# No road comes here any more: it has grown over but for the middle, and a path leads in from the road.
func alone(c:Vector2,size:Vector2):
	var wide=maxf(size.x,size.y)
	var p=clearing(c+any()*wide*.15,1.5)
	if p==Vector2.INF: p=c
	var hold=minf(4.4,minf(size.x,size.y)*.62)
	brush(c,wide+2.5,func(_far,at): return Color(smoothstep(hold*.75,hold*1.5,at.distance_to(p)+1.4*sin(at.x*.9+at.y*.7)+.9*sin(at.y*1.7-at.x*1.1)),0,0,0))
	var from:Vector2=nearest_road(p)[0]
	var way=(p-from).normalized()
	if from.distance_to(p)<46.: path(from+way*.6,from.lerp(p,.5),p-way*2.2)
	for i in int(wide*1.4): tufts(c+any()*wide*lot.randf_range(.45,.95),.5,2,.9)
	scene(p,way,minf(size.x,size.y))
func used(c:Vector2,size:Vector2):
	var ph=[lot.randf()*TAU,lot.randf()*TAU]
	# the oval gets bays, and the grass has begun to come back
	var near=bits(c,maxf(size.x,size.y)+8.)
	brush(c,maxf(size.x,size.y)+2.5,func(_far,at):
		var v=(at-c)/size
		var a=v.angle()
		var bay=maxf(0.,.55*sin(a*2.+ph[0])+.6*sin(a*5.+ph[1])+.15)
		return Color(bay*1.9*smoothstep(.45,.95,v.length())*.25*smoothstep(.6,2.2,off(at,near)),0,0,0))
	for i in clampi(int(size.x*size.y/14.),3,9):
		var p=c+any()*size*lot.randf_range(.45,.90)
		var r=lot.randf_range(.8,1.5)
		if off_road(p)<1.2+r*.6: continue
		brush(p,r+.6,func(far,_at): return Color(.62*(1.-smoothstep(r*.4,r+.6,far)),0,0,0))
		tufts(p,.4,3,.9)
	var dir=any()
	scene(c+dir*minf(size.x,size.y)*.30,dir,minf(size.x,size.y))
	if main.biome in ["snow","sand"]:
		for i in 5:
			var v=any()
			var p=c+v*(size+Vector2(1.,1.))
			if open(p,.8) and off_road(p)>2.5: put("drift",i%2,p,lot.randf_range(1.1,1.7),v.orthogonal())
# Why somebody came here. Near a crystal they dug, near a wood they felled, near a base they built; otherwise by turns.
func scene(p:Vector2,dir:Vector2,_room:float):
	var near_ore=map.ores.any(func(o): return o.at.distance_to(p)<15.) if map.ores else false
	var near_wood=0
	for t in map.trees: if Vector2(t[0],t[1]).distance_to(p)<21.: near_wood+=1
	var hq=INF
	for b in map.data.buildings: if b.type=="hq": hq=minf(hq,map.pt(b.at).distance_to(p))
	# what fits the place best, and has been told least often on this map
	var fit={"works":1.75 if hq<100. else -.4,"saw":1.65 if near_wood>9 else -2.,"dig":1.9 if near_ore else -2.,"camp":1.,"wreck":1.1,"shelled":.9}
	if hq<30.: fit.works=-3.      # beside a headquarters it would pass for a house of the match
	var pick=""
	var best=-INF
	# whoever films them may ask for certain ones first: RTS_DRESS_PICK=saw,camp
	var asked=OS.get_environment("RTS_DRESS_PICK").split(",",false)
	if told_.size()<asked.size(): fit={asked[told_.size()]:9.}
	for k in fit:
		var v:float=fit[k]-1.6*used_.get(k,0)+lot.randf_range(0.,.35)
		if v>best:
			best=v
			pick=k
	p=clearing(p,1.5)
	if p==Vector2.INF: return
	used_[pick]=used_.get(pick,0)+1
	told_.append([pick,p,dir])
	call(pick,p,dir)
	keep(p,4.6)
	count[pick]=count.get(pick,0)+1
# The place itself or a step aside when it is taken; never on a road where somebody drives.
func clearing(p:Vector2,r:float)->Vector2:
	var from=p
	for i in 60:
		if open(p,r) and off_road(p)>2.6: return p
		p=from+any()*(1.+i*.16)
	return Vector2.INF
# How far a place is from the edge of the nearest road that is a road.
func off_road(p:Vector2)->float: return off(p,map.roads)
static func off(p:Vector2,roads_:Array)->float:
	var d=INF
	for r in roads_: for a in r.line: d=minf(d,p.distance_to(a)-r.half)
	return d
# Only the bits of road round a place: asked for every point of the picture there.
func bits(p:Vector2,r:float)->Array:
	var out=[]
	for q in map.roads:
		var line=PackedVector2Array()
		for a in q.line: if a.distance_to(p)<r: line.append(a)
		if not line.is_empty(): out.append({"line":line,"half":q.half})
	return out
func beside(p:Vector2,dir:Vector2,ahead:float,side:float)->Vector2: return p+dir*ahead+dir.orthogonal()*side
func lie(kind:String,k:int,p:Vector2,size:float,dir:Vector2):
	if map.solid[map.nearest(p)]==0 and not map.near_ore(p,.4): put(kind,k,p,size,dir)
func camp(p:Vector2,dir:Vector2):
	lie("fire",0,p,1.55,dir)
	brush(p,3.0,func(far,_at): return Color(0,.60*(1.-smoothstep(1.7,3.0,far)),0,.95*(1.-smoothstep(.6,1.8,far))))
	lie("log",0,beside(p,dir,.2,2.45),1.25,dir.rotated(.2))
	lie("log",1,beside(p,dir,-2.5,.1),1.2,dir.orthogonal().rotated(-.25))
	lie("log",2,beside(p,dir,.9,-2.5),1.15,dir.rotated(-.35))
	lie("stores",0,beside(p,dir,3.0,-1.5),1.45,dir.rotated(.7))
	lie("stores",0,beside(p,dir,3.3,.5),1.15,dir.rotated(-.9))
	lie("planks",0,beside(p,dir,-3.4,-2.4),1.3,dir.rotated(.4))
	roll(beside(p,dir,-4.,-4.6),dir.rotated(.12),10.,.03,.15)
	for i in 4: tufts(beside(p,dir,lot.randf_range(-3.6,3.6),lot.randf_range(-3.6,3.6)),.4,2)
func shelled(p:Vector2,dir:Vector2):
	for q in [[0.,0.,1.55],[4.9,2.4,1.0],[-3.4,4.4,.72]]:
		var c=beside(p,dir,q[0],q[1])
		if q[0]!=0. and not open(c,1.): continue
		lie("crater",0 if q[2]>1.2 else 1,c,q[2],any())
		brush(c,3.4*q[2],func(far,_at):
			var k=far/q[2]
			return Color(0,.66*(1.-smoothstep(1.3,2.8,k)),0,.50*(1.-smoothstep(1.2,3.3,k))))
func dig(p:Vector2,dir:Vector2):
	brush(p,4.6,func(far,at):
		var v=at-p
		var k=Vector2(v.dot(dir)*.70,v.dot(dir.orthogonal())).length()
		return Color(0,.68*(1.-smoothstep(2.0,3.4,k)),.5*(1.-smoothstep(1.2,2.6,k)),0))
	lie("dug",0,p,1.15,dir)
	lie("spoil",0,beside(p,dir,-1.4,3.3),1.0,dir.rotated(.2))
	roll(beside(p,dir,3.6,.1),dir,7.5,lot.randf_range(-.05,.05),.15)
	tufts(p,3.3,7)
func works(p:Vector2,dir:Vector2):
	brush(p,5.0,func(far,at):
		var v=at-p
		var k=maxf(absf(v.dot(dir))/3.3,absf(v.dot(dir.orthogonal()))/2.5)
		return Color(0,(.62-.10*sin(at.x*1.9)*sin(at.y*1.6))*(1.-smoothstep(.70,1.30,k)),0,0))
	# three walls of four, more gaps than stones
	for q in [[-2.9,-2.0,1.,0.,5],[-2.9,-1.4,0.,1.,4],[-2.2,2.0,1.,0.,3],[2.7,-1.3,0.,1.,2]]:
		for n in q[4]:
			if lot.randf()<.24: continue
			var at=beside(p,dir,q[0]+q[2]*n*1.12+lot.randf_range(-.12,.12),q[1]+q[3]*n*1.02+lot.randf_range(-.12,.12))
			lie("block",lot.randi()%4,at,lot.randf_range(.85,1.15),(dir if q[2]>0. else dir.orthogonal()).rotated(lot.randf_range(-.16,.16)))
	for n in 5: lie("block",1+lot.randi()%3,beside(p,dir,lot.randf_range(-2.,3.4),lot.randf_range(-1.4,2.8)),lot.randf_range(.6,.95),any())
	lie("sand",0,beside(p,dir,.9,-.5),1.,dir)
	lie("planks",1,beside(p,dir,-.6,3.3),1.2,dir.rotated(-.3))
	for q in [[-3.8,-2.8],[3.7,2.6]]: if dirt(beside(p,dir,q[0],q[1]))>.3: lie("peg",0,beside(p,dir,q[0],q[1]),1.2,any())
	for i in 4: tufts(beside(p,dir,lot.randf_range(-2.2,1.8),lot.randf_range(-1.4,1.4)),.5,4,1.05)
	tufts(p,3.2,10)
func wreck(p:Vector2,dir:Vector2):
	brush(p,4.8,func(far,_at): return Color(0,.60*(1.-smoothstep(2.4,4.6,far)),0,.80*(1.-smoothstep(1.4,4.2,far))))
	lie("hulk",0,p,1.10,dir)
	lie("links",0,beside(p,dir,-.6,3.0),1.50,dir.rotated(.1))
	lie("plate",0,beside(p,dir,-3.4,-1.6),1.6,dir.rotated(1.1))
	lie("plate",1,beside(p,dir,3.4,-1.9),1.2,dir.rotated(-.6))
	roll(beside(p,dir,-3.6,.2),-dir,10.,.03,.15)
	tufts(p,2.4,7)
func saw(p:Vector2,dir:Vector2):
	brush(p,4.2,func(far,_at): return Color(0,.56*(1.-smoothstep(1.4,4.,far)),0,0))
	lie("sawn",0,p,1.45,any())
	for q in [[2.2,1.9,1.25],[-2.5,1.2,1.15],[.6,3.1,1.3]]: lie("sawn",1,beside(p,dir,q[0],q[1]),q[2],any())
	for i in 3: lie("log",2,beside(p,dir,.2+i*.08,-1.9-i*.52),1.12,dir.rotated(lot.randf_range(-.05,.05)))
	for i in 3: lie("litter",i,beside(p,dir,lot.randf_range(-1.6,1.6),lot.randf_range(-1.2,1.6)),1.3,any())
	roll(beside(p,dir,1.4,-4.2),dir,9.,-.03,.15)
# ---------- the edge of a wood ----------
func carpet(p:Vector2,r:float,much:float):
	for m in map.sym:
		var q:Vector2=m*p
		var a=((q-map.org-Vector2(r,r))*2.).ceil().max(Vector2.ZERO)
		var b=((q-map.org+Vector2(r,r))*2.).floor().min(Vector2(map.gx-1,map.gz-1))
		for z in range(int(a.y),int(b.y)+1):
			for x in range(int(a.x),int(b.x)+1):
				var far=(map.org+Vector2(x,z)*.5).distance_to(q)
				if far>r: continue
				var k=(z*map.gx+x)*2
				floor_[k]=maxi(floor_[k],int(255.*much*(1.-smoothstep(r*.25,r,far))))
# A tank never comes nearer to a standing trunk than two metres: young trees and stumps within that are in nobody's way.
func edges():
	var trees=[]
	for t in map.trees: trees.append(Vector2(t[0],t[1]))
	var cells={}
	for i in trees.size():
		var key=Vector2i((trees[i]/6.).floor())
		if not cells.has(key): cells[key]=[]
		cells[key].append(i)
	var round_=func(p:Vector2,r:float)->Array:
		var out=[]
		var c=Vector2i((p/6.).floor())
		for x in range(c.x-1,c.x+2): for y in range(c.y-1,c.y+2): for i in cells.get(Vector2i(x,y),[]): if trees[i].distance_to(p)<r: out.append(i)
		return out
	var young=[main.Biomes.pine(1),main.Biomes.pine(3),main.Biomes.wood(2),main.Biomes.wood(0)]
	var done={}
	for i in trees.size():
		if done.has(i): continue
		var p:Vector2=trees[i]
		for q in map.images(p): for j in round_.call(q,.5): done[j]=true
		var kind:int=int(map.trees[i][5])
		var near=round_.call(p,6.)
		var mid=Vector2.ZERO
		for j in near: mid+=trees[j]/near.size()
		var out:Vector2=(p-mid).normalized() if p.distance_to(mid)>.4 else any()
		var rim:bool=near.size()<7
		# the floor of the wood runs out past the last trunk in tongues
		var wide=lot.randf_range(2.6,4.4)*(1. if kind<16 else .6)
		var strong=lot.randf_range(.72,1.)
		carpet(p+out*lot.randf_range(0.,.8),wide,strong)
		if lot.randf()<(.85 if rim else .5):
			var q=p+any()*lot.randf_range(.3,1.5)
			if dirt(q)>.8 and absf(map.height_at(q)-map.height_at(p))<.12: put("litter",lot.randi()%3,q,lot.randf_range(1.05,1.6),any())
		for n in (2 if rim and lot.randf()<.45 else (1 if rim and lot.randf()<.75 else 0)):
			var q=p+out.rotated(lot.randf_range(-1.1,1.1))*lot.randf_range(1.15,1.75)
			if dirt(q)>1.4 and round_.call(q,1.).is_empty() and absf(map.height_at(q)-map.height_at(p))<.12 and map.sample(map.wet,q)>1.6:
				var pine:bool=kind<10 or lot.randf()<.25
				place(young[lot.randi()%2+(0 if pine else 2)],q,lot.randf_range(.28,.56),any())
				count.young=count.get("young",0)+1
				if lot.randf()<.5: tufts(q,.5,2)
		if lot.randf()<.085:
			var q=p+any()*lot.randf_range(1.2,1.6)
			if dirt(q)>1.4 and round_.call(q,1.1).is_empty() and absf(map.height_at(q)-map.height_at(p))<.12: put("sawn",lot.randi()%2,q,lot.randf_range(.8,1.1),any())
		elif rim and lot.randf()<.07:
			var d=out.orthogonal().rotated(lot.randf_range(-.3,.3))
			var q=p+out*1.05
			if dirt(q)>2. and absf(map.height_at(q+d*1.2)-map.height_at(q-d*1.2))<.12: put("log",lot.randi()%3,q,lot.randf_range(.8,1.),d)

# ---------- under the cliffs ----------
func cliffs():
	var got={}
	var near=func(p:Vector2)->bool:
		var c=Vector2i((p/1.7).floor())
		for x in range(c.x-1,c.x+2): for y in range(c.y-1,c.y+2): for q in got.get(Vector2i(x,y),[]): if q.distance_to(p)<1.7: return true
		return false
	feet(map.hi,0.,got,near)
	if map.three: feet(map.peak,LandMap.TOP,got,near)
# base: the height of the ground these cliffs stand on
func feet(hi:PackedFloat32Array,base:float,got:Dictionary,near:Callable):
	for z in range(4,map.gz-4,2):
		for x in range(4,map.gx-4,2):
			var k=z*map.gx+x
			var d:float=hi[k]
			if d>-2.0 or d<-3.0 or lot.randf()<.35: continue
			var out=-Vector2(hi[k+2]-hi[k-2],hi[k+2*map.gx]-hi[k-2*map.gx])
			if out.length()<.5: continue
			out=out.normalized()
			var p=map.org+Vector2(x,z)*.5+out*lot.randf_range(-.2,.5)
			if near.call(p) or not map.inside(p,1.) or map.sample(map.slope_f,p)>-1.6 or dirt(p)<1.2 or map.sample(map.wet,p)<1.6 or map.near_ore(p,.6) or map.height_at(p)>base+.6 or map.height_at(p)<base-2.: continue
			for q in map.images(p):
				var c=Vector2i((q/1.7).floor())
				if not got.has(c): got[c]=[]
				got[c].append(q)
			var t=out.orthogonal()
			var m=lot.randf()
			if m<.60: put("scree",lot.randi()%3,p-out*.45,lot.randf_range(.85,1.55),-t)
			elif main.biome in ["snow","sand"] and m<.85: put("drift",lot.randi()%2,p-out*.6,lot.randf_range(.8,1.3),t)
			if lot.randf()<.75: tufts(p,.8,lot.randi_range(1,3),.95)

# ---------- water ----------
# Gravel along the brink, thick here and thin there; a trunk the flood has left, reeds in the quiet places.
func shores():
	if map.rivers.is_empty(): return
	var got={}
	for z in range(3,map.gz-3,2):
		for x in range(3,map.gx-3,2):
			var k=z*map.gx+x
			var w:float=map.wet[k]
			if w<.05 or w>.95 or map.hi[k]>0.: continue
			var p:Vector2=map.org+Vector2(x,z)*.5
			var c=Vector2i((p/1.5).floor())
			if got.has(c) or map.bridge_at(p,1.) or map.near_ore(p,.2) or map.solid[k]>0: continue
			for q in map.images(p): got[Vector2i((q/1.5).floor())]=true
			var thick=map.wave.get_noise_2dv(p*1.4)*.5+.5
			if lot.randf()>.30+thick*.75: continue
			var out=Vector2(map.wet[k+1]-map.wet[k-1],map.wet[k+map.gx]-map.wet[k-map.gx]).normalized()
			put("pebbles",lot.randi()%4,p+out*lot.randf_range(.0,.35),lot.randf_range(.85,1.35),out.orthogonal())
			var m=lot.randf()
			if m<.10: for n in 3: place(main.Biomes.reed(n==0),p+out*lot.randf_range(-.3,.5)+any()*.5,lot.randf_range(.8,1.2),any())
			elif m<.125: put("log",lot.randi()%3,p+out*.7,lot.randf_range(.7,.95),out.orthogonal().rotated(lot.randf_range(-.4,.4)))
# ---------- fords ----------
# Where a road goes into the water: wet earth, ruts filled with mud, washed pebbles and a few blades to the sides.
func fords():
	var got=[]
	for r in map.roads:
		var line:PackedVector2Array=r.line
		for i in range(1,line.size()):
			var a=map.sample(map.wet,line[i-1])
			var b=map.sample(map.wet,line[i])
			if (a<.9)==(b<.9) or map.bridge_at(line[i],3.) or not map.ford_at(line[i],5.): continue
			var p:Vector2=line[i]
			if got.any(func(q): return q.distance_to(p)<4.): continue
			for q in map.images(p): got.append(q)
			var dir:Vector2=(line[i]-line[i-1]).normalized()*(1. if b>a else -1.)
			var j=i
			var s=0.
			while s<13. and j>0 and j<line.size()-1:
				var here=line[j]
				var k=1.-s/13.
				var step=1 if b>a else -1
				var d2:Vector2=(line[j+step]-line[j]).normalized()
				brush(here,r.half+2.6,func(far,at):
					var side=absf((at-here).dot(d2.orthogonal()))
					var rut=1.-smoothstep(.20,.62,absf(side-.86))
					return Color(0,.60*(1.-smoothstep(r.half*.8,r.half+1.6,far))*smoothstep(0.,.35,k),k*(.42+.62*rut)*(1.-smoothstep(r.half*.7,r.half+2.4,far+s*.10)),0))
				s+=line[j].distance_to(line[j+step])
				j+=step
			roll(p-dir*.6,dir,10.,0.,.10)
			roll(p+dir.orthogonal()*1.1,dir.rotated(.10),7.,.02,.22)
			for side in [-1.,1.]:
				for n in 3:
					var q=p+dir*lot.randf_range(-.2,2.4)+dir.orthogonal()*side*(r.half+lot.randf_range(1.,3.4))
					if map.sample(map.wet,q)<.55: continue
					put("scree",n,q,lot.randf_range(.45,.75),any())
				for n in 7:
					var q=p+dir*lot.randf_range(-.6,1.6)+dir.orthogonal()*side*(r.half+lot.randf_range(1.6,5.))
					if map.sample(map.wet,q)>.3 and map.sample(map.wet,q)<2.6: place(main.Biomes.reed(n%3==0),q,lot.randf_range(.8,1.25),any())
			count.fords=count.get("fords",0)+1
