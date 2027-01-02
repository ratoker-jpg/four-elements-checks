extends RefCounted
# Keeps the baked ground true while buildings appear and fall and deposits run out. Only the ground around the change is redone.
const REACH=8.           # clearance is exact this far from a change, farther nobody cares
var field
var map
var rects={}             # id -> Rect2 of a building
var base_room:PackedFloat32Array    # the ground without any building put up during the match
var base_cover:PackedFloat32Array
var first_room:PackedFloat32Array
var first_cover:PackedFloat32Array
var first_solid:PackedByteArray
var first_shut={}        # path nodes closed at the start
var first_price={}       # what the open ones cost
var other={}             # the same six for the ground without trees (field.flip)
const SIDES=["base_room","first_room","first_shut","first_price"]

func _init(ground):
	field=ground
	map=field.map
	base_cover=field.cover.duplicate()
	first_cover=field.cover.duplicate()
	first_solid=map.solid.duplicate()
	other={"base_room":null,"first_room":null,"first_shut":null,"first_price":null}
	remember()
	flip()
	remember()
	flip()

func remember():
	base_room=field.room.duplicate()
	first_room=field.room.duplicate()
	first_shut={}
	first_price={}
	for x in range(-field.span,field.span+1):
		for y in range(-field.span,field.span+1):
			var c=Vector2i(x,y)
			if field.paths.is_point_solid(c): first_shut[c]=true
			else: first_price[c]=field.paths.get_point_weight_scale(c)

# Every change is written twice: for those who go round the trees and for those who go through them.
func flip():
	field.flip()
	for k in SIDES:
		var a=get(k)
		if other[k]!=null: set(k,other[k])
		other[k]=a
func both(f:Callable):
	f.call()
	flip()
	f.call()
	flip()
func there(f:Callable):
	flip()
	f.call()
	flip()

func window(r:Rect2)->Rect2i:
	var a=((r.position-map.org)*2.).floor()
	var b=((r.end-map.org)*2.).ceil()
	var from=Vector2i(clampi(int(a.x),1,field.gx-2),clampi(int(a.y),1,field.gz-2))
	var to=Vector2i(clampi(int(b.x),1,field.gx-2),clampi(int(b.y),1,field.gz-2))
	return Rect2i(from,to-from+Vector2i.ONE)

static func away(r:Rect2,p:Vector2)->float:
	return Vector2(maxf(0.,maxf(r.position.x-p.x,p.x-r.end.x)),maxf(0.,maxf(r.position.y-p.y,p.y-r.end.y))).length()

func add(id:int,r:Rect2):
	rects[id]=r
	shut(r)
	jobs.append(there.bind(shut.bind(r)))      # the heavy ones hear of it a step later: a frame carries one half
func shut(r:Rect2):
	var w=window(r.grow(REACH))
	for z in range(w.position.y,w.end.y):
		for x in range(w.position.x,w.end.x):
			var k=z*field.gx+x
			var d=away(r,map.org+Vector2(x,z)*.5)
			if d<field.room[k]: field.room[k]=d
			if d==0.: field.cover[k]=maxf(field.cover[k],maxf(map.fast[k],LandMap.WATER)+5.)
	paths(r.grow(REACH),CLOSED)

func remove(id:int):
	if not rects.has(id): return
	var r:Rect2=rects[id]
	rects.erase(id)
	refresh(r.grow(REACH+.5),CLOSED)
	jobs.append(there.bind(refresh.bind(r.grow(REACH+.5),CLOSED)))

func refresh(area:Rect2,opening:int):
	var w:=window(area)
	ground_strip(area,w.position.y,w.end.y)
	paths(area,opening)

# Rows of the half-metre grid between two lines, from the ground without buildings and the buildings near by.
func ground_strip(area:Rect2,from:int,to:int):
	var near=rects.values().filter(func(o): return o.grow(REACH).intersects(area))
	var w:=window(area)
	for z in range(from,to):
		for x in range(w.position.x,w.end.x):
			var k:int=z*field.gx+x
			var p:Vector2=map.org+Vector2(x,z)*.5
			var room:=base_room[k]
			var cover:=base_cover[k]
			for r:Rect2 in near:
				var d:=away(r,p)
				room=minf(room,d)
				if d==0.: cover=maxf(cover,maxf(map.fast[k],LandMap.WATER)+5.)
			field.room[k]=room
			field.cover[k]=cover

# Pockets, the places nobody could reach at the start: they stay closed; or a deposit has just opened the way there;
# or a tree has, and then only those that the trees alone had cut off.
enum{CLOSED,DEPOSIT,TREE}
func paths(area:Rect2,opening:int):
	var a=(area.position*.5).floor()
	var b=(area.end*.5).ceil()
	for x in range(maxi(-field.span,int(a.x)),mini(field.span,int(b.x))+1):
		for y in range(maxi(-field.span,int(a.y)),mini(field.span,int(b.y))+1):
			var c=Vector2i(x,y)
			var p=Vector2(c)*2.
			var r=field.space(p)
			var closed=r<field.HULL
			if not closed and opening!=DEPOSIT and first_shut.has(c) and first_room[node_index(p)]>=field.HULL:
				closed=opening==CLOSED or field.flipped or other.first_shut.has(c)
			field.paths.set_point_solid(c,closed)
			if not closed: field.paths.set_point_weight_scale(c,field.price(p,r))

func node_index(p:Vector2)->int:
	var x=clampi(roundi((p.x-map.org.x)*2.),0,field.gx-1)
	var z=clampi(roundi((p.y-map.org.y)*2.),0,field.gz-1)
	return z*field.gx+x

# Work that would make a long frame is cut into pieces, one for each step of the match: the ground of a deposit that ran out
# opens over a dozen steps instead of at once. The order never changes, so the match stays the same for the same seed.
var jobs:Array[Callable]=[]
func step(): if not jobs.is_empty(): jobs.pop_front().call()
func flush(): while not jobs.is_empty(): jobs.pop_front().call()      # for checks that cannot wait

# A deposit is gone: its cells are open again and the clearance around it grows.
const STRIP=10
func open_deposit(o:Dictionary,then:=Callable()):
	if not o.gone: map.release(o)
	for f in opening(o): jobs.append(f)
	if then.is_valid(): jobs.append(then)
	for f in opening(o): jobs.append(there.bind(f))
func opening(o:Dictionary)->Array:
	var w={}
	var out=[clear_cells.bind(o),measure.bind(o,w,0),measure.bind(o,w,1),write_back.bind(o,w)]
	var near_r:float=o.r+REACH
	var area:=Rect2(o.at-Vector2.ONE*near_r,Vector2.ONE*near_r*2.)
	var rows:=window(area)
	for z in range(rows.position.y,rows.end.y,STRIP): out.append(ground_strip.bind(area,z,mini(z+STRIP,rows.end.y)))
	var x:=area.position.x
	while x<area.end.x:
		out.append(paths.bind(Rect2(x,area.position.y,minf(8.,area.end.x-x),area.size.y),DEPOSIT))
		x+=8.
	return out

# ---------- trees ----------
# The clearance of the ground with trees is that of the ground without them, cut by those that stand. So a tree that fell and
# grew again leaves the same ground behind, whatever the order. `near`: standing trees round this one, [place, radius].
const WOOD=6.
func tree(at:Vector2,r:float,near:Array,stands:bool):
	jobs.append(wood_room.bind(at,r,near,stands))
	jobs.append(wood_ways.bind(at,r,stands))
func wood_room(at:Vector2,r:float,near:Array,stands:bool):
	var area:=Rect2(at-Vector2.ONE*(r+WOOD),Vector2.ONE*(r+WOOD)*2.)
	var w:=window(area)
	var bald:PackedFloat32Array=other.base_room
	for z in range(w.position.y,w.end.y):
		for x in range(w.position.x,w.end.x):
			var k:int=z*field.gx+x
			var p:Vector2=map.org+Vector2(x,z)*.5
			var mine:=wood_gap(p.distance_to(at),r)
			if stands:
				if mine<base_room[k]: base_room[k]=mine
				continue
			if base_room[k]<mine-.6: continue        # something else is nearer
			var v:=bald[k]
			for q in near: v=minf(v,wood_gap(p.distance_to(q[0]),q[1]))
			base_room[k]=v
	ground_strip(area,w.position.y,w.end.y)
func wood_gap(d:float,r:float)->float: return 0. if d<r else maxf(.05,d-r+.1)
func wood_ways(at:Vector2,r:float,stands:bool):
	both(paths.bind(Rect2(at-Vector2.ONE*(r+3.5),Vector2.ONE*(r+3.5)*2.),CLOSED if stands else TREE))

func clear_cells(o:Dictionary):
	var r:float=o.r
	var gx:int=field.gx
	var inner:=window(Rect2(o.at-Vector2.ONE*(r+1.5),Vector2.ONE*(r+1.5)*2.))
	for z in range(inner.position.y,inner.end.y):
		for x in range(inner.position.x,inner.end.x):
			var k:=z*gx+x
			if base_room[k]!=0.: continue
			var p:Vector2=map.org+Vector2(x,z)*.5
			if x<5 or z<5 or x>gx-6 or z>field.gz-6 or not map.open_at(p): continue
			var steep:=false
			for d in [1,-1,gx,-gx]: steep=steep or absf(map.fast[k+d]-map.fast[k])>.5
			if steep: continue
			base_room[k]=.01             # open; the sweep below gives it its real value
			base_cover[k]=maxf(map.fast[k],LandMap.WATER)

# Two sweeps of the nearest closed point, there and back.
func measure(o:Dictionary,box:Dictionary,pass_i:int):
	var near_r:float=o.r+REACH
	var gx:int=field.gx
	if pass_i==0:
		box.outer=window(Rect2(o.at-Vector2.ONE*(near_r+4.),Vector2.ONE*(near_r+4.)*2.))
		var n_:PackedInt32Array=[]
		var d_:PackedFloat32Array=[]
		for j in box.outer.size.y:
			for i in box.outer.size.x:
				var shut:bool=base_room[(box.outer.position.y+j)*gx+box.outer.position.x+i]==0.
				n_.append(j*box.outer.size.x+i if shut else -1)
				d_.append(0. if shut else 1e6)
		box.near=n_
		box.dist=d_
	var w:int=box.outer.size.x
	var many:int=w*box.outer.size.y
	var near:PackedInt32Array=box.near
	var dist:PackedFloat32Array=box.dist
	var ds:PackedInt32Array=[-1,-w,-w-1,-w+1] if pass_i==0 else [1,w,w+1,w-1]
	for n in many:
		var i:=n if pass_i==0 else many-1-n
		var v:=dist[i]
		if v==0.: continue
		var x:=i%w
		var z:=i/w
		for d in ds:
			var j:=i+d
			if j<0 or j>=many: continue
			var s:=near[j]
			if s<0: continue
			var q:=Vector2(x-s%w,z-s/w).length()*.5
			if q<v:
				v=q
				near[i]=s
		dist[i]=v
	box.near=near
	box.dist=dist

func write_back(o:Dictionary,box:Dictionary):
	var near_r:float=o.r+REACH
	var gx:int=field.gx
	var outer:Rect2i=box.outer
	var dist:PackedFloat32Array=box.dist
	var write:=window(Rect2(o.at-Vector2.ONE*near_r,Vector2.ONE*near_r*2.))
	for z in range(write.position.y,write.end.y):
		for x in range(write.position.x,write.end.x):
			var k:=z*gx+x
			if base_room[k]==0.: continue
			var v:=dist[(z-outer.position.y)*outer.size.x+x-outer.position.x]
			base_room[k]=v if base_room[k]==.01 else maxf(base_room[k],v)

# The ground as it was before the match.
func restore():
	jobs.clear()
	rects.clear()
	both(put_back)
	field.cover=first_cover.duplicate()
	map.hold()
	map.solid=first_solid.duplicate()
func put_back():
	base_room=first_room.duplicate()
	field.room=first_room.duplicate()
	for x in range(-field.span,field.span+1):
		for y in range(-field.span,field.span+1):
			var c=Vector2i(x,y)
			field.paths.set_point_solid(c,first_shut.has(c))
			if first_price.has(c): field.paths.set_point_weight_scale(c,first_price[c])
