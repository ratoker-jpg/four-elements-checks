class_name Territory
extends RefCounted
# Coloured plates around buildings. Pure data, no nodes. Cells are signed map cells (4 m), like LandMap.
# A building paints a wave from itself outwards; a lost one takes its plates back, far first.

const DIRS=[Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1)]

var cfg={"wave_time":30.,"cell_rise":1.2,"fade_speed":3.,"near_power":1.6,"ragged":.09}
var origin:Vector2i
var size:Vector2i
var open:PackedByteArray      # 0 water: never painted
var links:PackedByteArray     # bit per DIRS[0..3]: no cliff between the two cells
var fill:PackedFloat32Array   # 0..1
var team:PackedInt32Array     # -1 nobody
var version=0                 # grows when the set of seen (owned) cells changes
var touched={}                # cells to redraw; emptied by whoever draws
var clock=0.
var sources={}                # id -> {team, start, age, rate, dead, cells:PackedInt32Array, at:PackedFloat32Array}
var scorched={}               # cell index -> second of `clock` when it may be painted again (a scorching flame)
var _lit=PackedByteArray()
# When things happened to a cell, seconds of `clock`: enough to draw any stage without asking every frame.
const NEVER=1e9
var born:PackedFloat32Array      # taken by its owner
var dark:PackedFloat32Array      # its last building was lost: no more energy
var sunk:PackedFloat32Array      # began to fade
var flow:PackedVector2Array      # where the wave runs across the cell, seconds per metre
var _calm=false                  # nothing grows or fades: a step costs nothing

func _init(cell_origin:Vector2i,cell_size:Vector2i,open_cells:PackedByteArray,link_bits:PackedByteArray,rules:={}):
	origin=cell_origin
	size=cell_size
	open=open_cells
	links=link_bits
	cfg.merge(rules,true)
	var n=size.x*size.y
	fill.resize(n)
	team.resize(n)
	team.fill(-1)
	_lit.resize(n)
	born.resize(n)
	dark.resize(n)
	sunk.resize(n)
	flow.resize(n)
	dark.fill(NEVER)
	sunk.fill(NEVER)

# Water and cliffs read from a built LandMap. A link holds when the ground between two centres has no step.
static func from_map(map,rules:={})->Territory:
	var o=Vector2i((map.org/LandMap.CELL).round())
	var s:Vector2i=map.cells
	var cell_open=PackedByteArray()
	var link=PackedByteArray()
	cell_open.resize(s.x*s.y)
	link.resize(s.x*s.y)
	for y in s.y:
		for x in s.x:
			var p=(Vector2(o+Vector2i(x,y))+Vector2(.5,.5))*LandMap.CELL
			var wet=map.sample(map.wet,p)<.2 and map.sample(map.hi,p)<0. and map.sample(map.slope_f,p)<0.
			cell_open[y*s.x+x]=0 if wet else 1
	for y in s.y:
		for x in s.x:
			var p=(Vector2(o+Vector2i(x,y))+Vector2(.5,.5))*LandMap.CELL
			var bits=0
			for i in 2:
				var d:Vector2i=DIRS[i*2]      # +x and +y, the other two are mirrored below
				if x+d.x>=s.x or y+d.y>=s.y: continue
				var last=map.ground(p)
				var whole=true
				for j in range(1,9):
					var h=map.ground(p+Vector2(d)*LandMap.CELL*j/8.)
					if absf(h-last)>.6: whole=false
					last=h
				if not whole: continue
				bits|=1<<(i*2)
				link[(y+d.y)*s.x+x+d.x]|=1<<(i*2+1)
			link[y*s.x+x]|=bits
	return Territory.new(o,s,cell_open,link,rules)

func index(cell:Vector2i)->int:
	var c=cell-origin
	if c.x<0 or c.y<0 or c.x>=size.x or c.y>=size.y: return -1
	return c.y*size.x+c.x

func _passes(a:Vector2i,d:Vector2i)->bool:
	# a, a+d are local cells; a diagonal step needs both ways round the corner
	var b=a+d
	if b.x<0 or b.y<0 or b.x>=size.x or b.y>=size.y: return false
	if d.x!=0 and d.y!=0:
		var h=Vector2i(d.x,0)
		var v=Vector2i(0,d.y)
		return _passes(a,h) and _passes(a+h,v) and _passes(a,v) and _passes(a+v,h)
	var i=(0 if d.x>0 else 1) if d.x!=0 else (2 if d.y>0 else 3)
	return links[a.y*size.x+a.x]&(1<<i)!=0 and open[b.y*size.x+b.x]!=0

# cells: map cells under the building, radius in cells. instant: already painted (start of a match).
func add(id,side:int,cells:Array,radius:float,instant:=false,rate:=1.):
	var dist={}
	var queue=[]
	for c in cells:
		var k=index(c)
		if k<0: continue
		dist[k]=0.
		queue.append(k)
	var limit=radius+.45
	while not queue.is_empty():
		var best=0
		for i in queue.size():
			if dist[queue[i]]<dist[queue[best]]: best=i
		var k:int=queue[best]
		queue[best]=queue[-1]
		queue.pop_back()
		var a=Vector2i(k%size.x,k/size.x)
		for d in DIRS:
			if not _passes(a,d): continue
			var j=(a.y+d.y)*size.x+a.x+d.x
			var far=dist[k]+Vector2(d).length()
			if far>limit or (dist.has(j) and dist[j]<=far): continue
			if not dist.has(j): queue.append(j)
			dist[j]=far
	var far_end=.001
	for k in dist: far_end=maxf(far_end,dist[k])
	var list=PackedInt32Array()
	var at=PackedFloat32Array()
	var span=maxf(0.,cfg.wave_time-cfg.cell_rise)
	for k in dist:
		var d:float=dist[k]
		# the front is a little uneven, the same every game; the farthest cells close exactly at wave_time
		var bump=0. if d<=0. or d>=far_end else (_noise(k)-.5)*2.*cfg.ragged
		list.append(k)
		at.append(clampf(pow(d/far_end,cfg.near_power)+bump*(d/far_end),0.,1.)*span)
	sources[id]={"team":side,"start":clock,"age":0.,"rate":rate,"dead":false,"cells":list,"at":at}
	_calm=false
	for i in list.size():
		var k=list[i]
		if team[k]==side and sunk[k]==NEVER and dark[k]<NEVER:
			dark[k]=NEVER
			touched[k]=true
	if instant:
		sources[id].age=float(cfg.wave_time)
		sources[id].start=clock-cfg.wave_time
		for k in list:
			if team[k]==-1 or team[k]==side:
				if team[k]==-1:
					born[k]=clock-1000.
					dark[k]=NEVER
					sunk[k]=NEVER
				team[k]=side
				fill[k]=1.
		for k in list: touched[k]=true
		_relight()

func remove(id):
	if not sources.has(id): return
	var s=sources[id]
	s.dead=true
	s.age=minf(s.age,cfg.wave_time)
	_calm=false
	var lit={}
	for other in sources.values():
		if other.team==s.team and not other.dead: for k in other.cells: lit[k]=true
	for k in s.cells:
		if team[k]==s.team and not lit.has(k) and dark[k]==NEVER:
			dark[k]=clock
			touched[k]=true

func clear():
	sources.clear()
	scorched.clear()
	fill.fill(0.)
	team.fill(-1)
	born.fill(-1000.)
	dark.fill(NEVER)
	sunk.fill(NEVER)
	for k in fill.size(): touched[k]=true
	_relight()

func _noise(k:int)->float:
	return float(hash(k*7919+13)%1000)/1000.

func step(dt:float):
	clock+=dt
	if _calm: return
	var burnt_:=not scorched.is_empty()
	if burnt_:
		for k in scorched.keys(): if scorched[k]<=clock: scorched.erase(k)
	var target:=PackedFloat32Array()
	target.resize(fill.size())
	var claim={}       # free cell -> [arrival, team]
	var gone=[]
	for id in sources:
		var s=sources[id]
		if s.dead:
			s.age-=dt*cfg.fade_speed
			if s.age<=0.: gone.append(id)
		else: s.age=minf(s.age+dt*s.rate,cfg.wave_time)
		var cells:PackedInt32Array=s.cells
		var at:PackedFloat32Array=s.at
		var age:float=s.age
		var rise:float=cfg.cell_rise
		var mine:int=s.team
		for i in cells.size():
			var v:float=(age-at[i])/rise
			if v<=0.: continue
			var k:=cells[i]
			if burnt_ and scorched.has(k): continue
			var owner:=team[k]
			if owner==mine: target[k]=maxf(target[k],minf(v,1.))
			elif owner<0:
				var when=s.start+at[i]/s.rate
				if not claim.has(k) or when<claim[k][0]: claim[k]=[when,s.team,id]
	for id in gone: sources.erase(id)
	for k in claim:
		_take(k,claim[k][1],sources[claim[k][2]])
		team[k]=claim[k][1]      # first to arrive keeps the plate until it fades out
	var up=dt/cfg.cell_rise
	var down=up*cfg.fade_speed
	var changed=false
	var moved=false
	for k in fill.size():
		if team[k]<0: continue
		var have:=fill[k]
		if claim.has(k):
			fill[k]=minf(up,1.)
		else:
			var want=target[k]
			if want>have: fill[k]=minf(want,have+up)
			elif want<have:
				fill[k]=maxf(want,have-down)
				if sunk[k]==NEVER: sunk[k]=clock
			# taken again before it was gone
			if want>have and sunk[k]<NEVER:
				born[k]=clock
				dark[k]=NEVER
				sunk[k]=NEVER
		if fill[k]<=0. and target[k]<=0. and not claim.has(k): team[k]=-1
		if fill[k]!=have:
			touched[k]=true
			moved=true
		if int(fill[k]>=.5 and team[k]>=0)!=int(_lit[k]>0): changed=true
	if changed: _relight()
	_calm=not moved and gone.is_empty() and scorched.is_empty() and sources.values().all(func(s): return not s.dead and s.age>=cfg.wave_time)

# A cell burnt out: it fades to nobody's and is not painted for so many seconds. True when it was not burnt yet.
func scorch(cell:Vector2i,seconds:float)->bool:
	var k=index(cell)
	if k<0: return false
	var fresh=not scorched.has(k)
	scorched[k]=clock+seconds
	_calm=false
	return fresh
func burnt(cell:Vector2i)->bool: return scorched.has(index(cell))

func _take(k:int,_side:int,source):
	born[k]=clock
	dark[k]=NEVER
	sunk[k]=NEVER
	var g=Vector2.ZERO
	var here:float=source.at[source.cells.find(k)]
	for d in DIRS:
		if absi(d.x)+absi(d.y)>1: continue
		var i:int=source.cells.find(k+d.x+d.y*size.x)
		if i>=0: g+=Vector2(d)*(source.at[i]-here)
	flow[k]=g/8.

# The cheap question for the rules of the game: whose ground is under a world point and how ready it is.
# x: side, -1 nobody. y: 0..1, 1 when the floor there is finished and has energy; falls back when it is lost.
const SETTLE=6.
func land_at(p:Vector2)->Vector2:
	var k=index(Vector2i((p/LandMap.CELL).floor()))
	if k<0 or team[k]<0: return Vector2(-1,0)
	return Vector2(team[k],minf(fill[k],clampf((clock-born[k])/SETTLE,0.,1.)))

func _relight():
	for k in fill.size(): _lit[k]=team[k]+1 if team[k]>=0 and fill[k]>=.5 else 0
	version+=1

func owner_of(cell:Vector2i)->int:
	var k=index(cell)
	return team[k] if k>=0 else -1
func fill_of(cell:Vector2i)->float:
	var k=index(cell)
	return fill[k] if k>=0 else 0.

# Cells of a team that are painted at least by half: these give sight.
func owned(side:int)->Array:
	var out=[]
	for k in _lit.size():
		if _lit[k]==side+1: out.append(origin+Vector2i(k%size.x,k/size.x))
	return out
func owned_indices(side:int)->PackedInt32Array:
	var out=PackedInt32Array()
	for k in _lit.size():
		if _lit[k]==side+1: out.append(k)
	return out
