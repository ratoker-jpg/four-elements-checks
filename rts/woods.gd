extends RefCounted
# Trees and bushes of a match (brief 62). A tree falls from a shot or under a heavy tank, away from the blow, frees the way
# and grows again; a bush is crushed by any machine and never was in the way. A "part" of the match: step(dt).
# What stands is decided here for every run alike, the pictures are in woods_view.gd. Numbers: rules.json, "trees".
#   changed(at, r, stands)   the one event: a tree fell or stands again. For whoever looks through the wood (brief 65)
signal changed(at:Vector2,r:float,stands:bool)
const Unit=preload("res://rts/unit.gd")
const CELL=4.
enum{STANDS,DOWN,GROWS}
# Kinds of map.trees: 0..3 conifers, 10..15 broadleaf, 16 dry, 17 stump (rts/biomes.gd).
const DRY=16
const STUMP=17
var sim
var map
var cfg:Dictionary
var list=[]              # {at, r, kind, state, hp, since, back, near:[ids], mark}
var bushes=[]            # {at, r, back}: back 0 while it stands, else the time it returns
var tree_cells={}        # Vector2i -> ids
var bush_cells={}
var lying:Array[int]=[]  # trees that are not standing
var flat:Array[int]=[]   # bushes that are not
var view                 # null without a picture
var felled=0
var rammed=0
var crushed=0
var wait_=0.
var shut_way=false       # a way may have opened to deposits nobody could reach

func _init(match_):
	sim=match_
	map=sim.stage.map
	cfg=sim.traits.rule("trees")
	if not cfg.on: return
	for q in map.trees:
		var i=list.size()
		list.append({"at":Vector2(q[0],q[1]),"r":float(q[2]),"kind":int(q[5]),"state":STANDS,"hp":strength(int(q[5])),"since":0.,"back":0.,"near":[],"mark":null,"way":Vector2.ZERO})
		index(tree_cells,list[i].at,i)
	for i in list.size():
		for j in around(tree_cells,list[i].at,14.): if j!=i and list[i].at.distance_to(list[j].at)<14.: list[i].near.append(j)
	for q in map.bushes:
		index(bush_cells,Vector2(q[0],q[1]),bushes.size())
		bushes.append({"at":Vector2(q[0],q[1]),"r":float(q[2]),"back":0.})
	if not sim.blind: view=preload("res://rts/woods_view.gd").new(self)

func strength(kind:int)->float: return float(cfg.hp)*(1. if kind<DRY else float(cfg.dead))
static func index(cells:Dictionary,p:Vector2,i:int):
	var key=Vector2i((p/CELL).floor())
	if not cells.has(key): cells[key]=[]
	cells[key].append(i)
static func around(cells:Dictionary,p:Vector2,r:float)->Array:
	var out=[]
	var a=Vector2i(((p-Vector2.ONE*r)/CELL).floor())
	var b=Vector2i(((p+Vector2.ONE*r)/CELL).floor())
	for x in range(a.x,b.x+1):
		for y in range(a.y,b.y+1):
			var got=cells.get(Vector2i(x,y))
			if got: out.append_array(got)
	return out
func stands(i:int)->bool: return list[i].state==STANDS
# The standing tree nearest to a point, -1 when there is none that near.
func at(p:Vector2,r:=1.6)->int:
	var best=r
	var pick=-1
	for i in around(tree_cells,p,r):
		var d=p.distance_to(list[i].at)
		if d<best and stands(i):
			best=d
			pick=i
	return pick
func heavy(hull:String)->bool: return hull in cfg.ram

# ---------- falling ----------
# The gun aims at this instead of a unit: it looks like a worker that stands still.
func mark(i:int):
	var t=list[i]
	if t.mark==null:
		var u=Unit.new()
		u.kind="tree"
		u.team=-1
		u.at=t.at
		u.half=.4
		u.job={"tree":i}
		t.mark=u
	t.mark.alive=stands(i)
	return t.mark

func hurt(u,value:float,by=null)->float: return blow(int(u.job.tree),value,by.m.p if by else u.at-Vector2.RIGHT)
func blow(i:int,value:float,from:Vector2)->float:
	var t=list[i]
	if t.state!=STANDS: return 0.
	value=minf(value,t.hp)
	t.hp-=value
	if t.hp<=.001: fell(i,from.direction_to(t.at))
	elif view: view.shake(i,from.direction_to(t.at))
	return value
# A blast harms every trunk it reaches, but weakly: a fight does not mow the wood.
func blast(p:Vector2,value:float):
	var r=float(Tank.rules.blast)
	for i in around(tree_cells,p,r):
		var d=p.distance_to(list[i].at)
		if d<r and stands(i): blow(i,value*float(cfg.blast)*(1.-d/r*.6),p)

func fell(i:int,way:Vector2):
	var t=list[i]
	if t.state!=STANDS: return
	t.state=DOWN
	t.way=way
	t.since=sim.clock
	t.back=sim.clock+float(cfg.regrow)
	if t.mark: t.mark.alive=false
	lying.append(i)
	felled+=1
	ground(i,false)
	if view: view.fall(i,way if way!=Vector2.ZERO else Vector2.RIGHT)

# These are not there for the whole match (rts/objects/site.gd): nothing falls, nothing grows again.
func clear(ids:Array):
	for i in ids:
		list[i].state=DOWN
		list[i].back=INF
	for i in ids:
		ground(i,false)
		if view: view.erase(i)
	if view and ids: view.clean(ids)
	sim.works.blocks.flush()

# The place opens or shuts: for building at once, for driving within two steps; those who pass here look for the way again.
func ground(i:int,shut:bool):
	var t=list[i]
	map.hold()
	var a=((t.at-map.org-Vector2.ONE*t.r)*2.).ceil().max(Vector2.ZERO)
	var b=((t.at-map.org+Vector2.ONE*t.r)*2.).floor().min(Vector2(map.gx-1,map.gz-1))
	for z in range(int(a.y),int(b.y)+1):
		for x in range(int(a.x),int(b.x)+1):
			var k:int=z*map.gx+x
			var p:Vector2=map.org+Vector2(x,z)*.5
			if p.distance_to(t.at)>=t.r: continue
			if shut:
				if map.solid[k]==0: map.solid[k]=2
			elif map.solid[k]==2 and not t.near.any(func(j): return stands(j) and p.distance_to(list[j].at)<list[j].r): map.solid[k]=0
	var near=[]
	for j in t.near: if stands(j): near.append([list[j].at,list[j].r])
	sim.works.blocks.tree(t.at,t.r,near,shut)
	sim.works.blocks.jobs.append(look_again.bind(t.at))
	shut_way=shut_way or not shut
	changed.emit(t.at,t.r,shut)

func look_again(p:Vector2):
	for m in sim.fleet.units:
		if m.arrived or m.goal==Vector2.INF: continue
		if m.wait>1. or m.p.distance_squared_to(p)<144.:
			m.due=true
			continue
		for k in range(m.at,mini(m.at+16,m.path.size())):
			if m.path[k].distance_squared_to(p)<16.:
				m.due=true
				break

# A heavy hull on the move goes over the trunks before its bow.
func ram(m):
	if m.v.length_squared()<float(cfg.pace)*float(cfg.pace): return
	var way:Vector2=m.v.normalized()
	var reach:float=m.half_l+float(cfg.touch)
	for i in around(tree_cells,m.p,reach+.6):
		var t=list[i]
		if t.state!=STANDS: continue
		var rel:Vector2=t.at-m.p
		var along:=rel.dot(way)
		if along<0. or along>reach or absf(rel.cross(way))>m.half_w+.45: continue
		rammed+=1
		fell(i,(way+rel.normalized()*.35).normalized())
		if m.tank: m.tank.speed*=float(cfg.slow)

# ---------- growing again ----------
func vacant(i:int)->bool:
	var t=list[i]
	for m in sim.fleet.units: if m.p.distance_to(t.at)<t.r+m.half_l+.8: return false
	for r in sim.works.blocks.rects.values(): if r.grow(t.r+.6).has_point(t.at): return false
	# neither where a building is ordered, nor before a gate, nor where harvesters back in
	var build=sim.works.build
	for q in build.taken():
		for r in q: if r.size!=Vector2.ZERO and r.grow(t.r+.6).has_point(t.at): return false
	for p in build.dock_lines(): if p.distance_to(t.at)<t.r+build.WIDE+.4: return false
	return true

func step(dt:float):
	crush(dt)
	wait_-=dt
	if wait_>0.: return
	wait_=.25
	var now:float=sim.clock
	for n in range(lying.size()-1,-1,-1):
		var i:=lying[n]
		var t=list[i]
		if t.back-float(cfg.grow)>now: continue
		if t.state==DOWN:
			if not vacant(i):
				t.back=now+float(cfg.grow)+3.
				continue
			t.state=GROWS
			t.since=now
			if view: view.sprout(i)
		if t.back>now: continue
		if not vacant(i):
			t.back=now+1.            # somebody stands on it: it waits, a young one
			continue
		t.state=STANDS
		t.hp=strength(t.kind)
		lying.remove_at(n)
		if t.mark: t.mark=null
		ground(i,true)
		if view: view.stand(i)
	for n in range(flat.size()-1,-1,-1):
		var b=bushes[flat[n]]
		if b.back>now or sim.works.blocks.rects.values().any(func(r): return r.grow(b.r).has_point(b.at)) or sim.fleet.units.any(func(m): return m.p.distance_to(b.at)<b.r+m.half_l): continue
		b.back=0.
		if view: view.bush_back(flat[n])
		flat.remove_at(n)
	if shut_way and sim.works.blocks.jobs.is_empty():
		shut_way=false
		sim.works.deposits.reroute()
# How far a young tree has grown, 0..1.
func grown(i:int)->float: return clampf((sim.clock-list[i].since)/float(cfg.grow),0.,1.)

# ---------- bushes ----------
var tyre=0
func crush(_dt:float):
	if bushes.is_empty(): return
	# a third of the machines at a step: none crosses a bush faster than that
	tyre+=1
	var units:Array=sim.fleet.units
	for n in range(tyre%3,units.size(),3):
		var m=units[n]
		if m.v.length_squared()<.1: continue
		for i in around(bush_cells,m.p,m.half_w+1.):
			var b=bushes[i]
			if b.back>0. or m.p.distance_to(b.at)>m.half_w+b.r*.6: continue
			press(i,m.v)
func press(i:int,way:Vector2):
	bushes[i].back=sim.clock+float(cfg.regrow)
	flat.append(i)
	crushed+=1
	if view: view.crush(i,way)
# A building goes up here.
func site(r:Rect2):
	for i in around(bush_cells,r.get_center(),r.size.length()*.5+1.):
		if bushes[i].back<=0. and r.grow(bushes[i].r*.6).has_point(bushes[i].at): press(i,Vector2.ZERO)

func animate(dt:float): if view: view.animate(dt)
func finish(): if view: view.finish()
