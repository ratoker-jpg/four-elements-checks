class_name Shade
extends RefCounted
# What the trees hide from one pair of eyes. A tree cuts a wedge out of the circle of sight, everything behind it.
# The wedges are ready-made: for each place of a tree round the eyes (steps of half a metre) there is a list of rows, 63
# squares of 1 m to a row, one bit each. So a wood costs a few OR operations for every trunk. Pure data, no nodes.
const R=31               # the farthest eyes, metres
const SIDE=R*2+1         # squares in a row: it fits a word with the sign to spare
const N=R*4+1            # places of a tree along one axis, half a metre apart
const CELL=8.
var wide:=.9              # how thick a tree is for the eyes
var behind:=.8            # the tree itself and a step behind it are still seen
var over:=2.5             # eyes standing this much higher than the foot of a tree look over it
var at=PackedVector2Array()
var foot=PackedFloat32Array()
var stands=PackedByteArray()
var version=0            # grows when a tree falls or stands again
var _cells={}            # Vector2i of 8 m -> ids of trees whose shadow may matter there
static var _wedges:Array=[]        # [first row, row, row...]; the same for every map
static var _made_for=Vector2(-1,-1)
var _kept={}             # what eyes standing still counted the last time: they need not count again
var _before={}
var _kept_version=-1
var _ids={}              # place -> id

func _init(rules:={}):
	wide=float(rules.get("tree_wide",wide))
	behind=float(rules.get("tree_behind",behind))
	over=float(rules.get("tree_over",over))
	if _made_for!=Vector2(wide,behind):
		_made_for=Vector2(wide,behind)
		_wedges=[]
		_wedges.resize(N*N)

func add(p:Vector2,ground:float)->int:
	at.append(p)
	foot.append(ground)
	stands.append(1)
	_ids[p]=at.size()-1
	_cells.clear()
	return at.size()-1
func put(i:int,up:bool):
	if stands[i]==int(up): return
	stands[i]=int(up)
	version+=1
# The one event of rts/woods.gd: a tree fell or stands again.
func changed(p:Vector2,_r:float,up:bool): if _ids.has(p): put(_ids[p],up)

# Everything of a match that hides: living trees. Dry ones, stumps and bushes do not.
static func of(woods,map,rules:={})->Shade:
	var s=Shade.new(rules)
	for t in woods.list: if t.kind<woods.DRY:
		s.add(t.at,map.ground(t.at))
		s.stands[-1]=int(t.state==woods.STANDS)
	woods.changed.connect(s.changed)
	return s

# Trees that reach into the circle of somebody in this square of 8 m, the nearest first.
func near(cell:Vector2i)->PackedInt32Array:
	var have=_cells.get(cell)
	if have!=null: return have
	var c=(Vector2(cell)+Vector2(.5,.5))*CELL
	var list=[]
	for i in at.size():
		var d=at[i].distance_squared_to(c)
		if d<(R+CELL)*(R+CELL): list.append(Vector2(d,i))
	list.sort()
	var out=PackedInt32Array()
	for q in list: out.append(int(q.y))
	_cells[cell]=out
	return out

# Rows hidden by a tree at this offset, given in half metres.
func wedge(ox:int,oy:int)->PackedInt64Array:
	# the last metre past the farthest eyes: such a tree hides only what nobody asks for, and the table has no place for it
	if absi(ox)>R*2 or absi(oy)>R*2: return PackedInt64Array()
	var k=(oy+R*2)*N+ox+R*2
	var have=_wedges[k]
	if have==null:
		have=cut(ox*.5,oy*.5)
		_wedges[k]=have
	return have
func cut(dx:float,dy:float)->PackedInt64Array:
	var out=PackedInt64Array()
	var long:=sqrt(dx*dx+dy*dy)
	if long<.4 or long>R+1.: return out
	var ux:=dx/long
	var uy:=dy/long
	var k:=wide/maxf(long,wide*1.2)
	# a square is hidden when s=x*ux+y*uy is beyond the tree and |y*ux-x*uy| is within k*s: three straight borders
	var a:PackedFloat64Array=[ux,uy+k*ux,-uy+k*ux]
	var first:=-1
	for row in SIDE:
		var y:=float(row-R)
		var b:PackedFloat64Array=[long+behind-y*uy,y*ux-k*y*uy,-y*ux-k*y*uy]
		var lo:=-float(R)
		var hi:=float(R)
		for i in 3:
			if absf(a[i])<1e-6:
				if b[i]>0.: hi=-1e9
			elif a[i]>0.: lo=maxf(lo,b[i]/a[i])
			else: hi=minf(hi,b[i]/a[i])
		var x0:=ceili(lo)
		var x1:=floori(hi) if hi>-1e8 else -R-1
		if x1<x0:
			if first>=0: break
			continue
		if first<0:
			first=row
			out.append(row)
		out.append(((1<<(x1-x0+1))-1)<<(x0+R))
	return out
# All the wedges at once, a piece at a time: for the loading page or another thread.
func prepare(from:=0,to:=N*N):
	for k in range(from,to): if _wedges[k]==null: _wedges[k]=cut((k%N-R*2)*.5,(k/N-R*2)*.5)

# A new count begins.
func turn():
	_before=_kept if _kept_version==version else {}
	_kept={}
	_kept_version=version
# The same as dark(), remembered: eyes are taken to the nearest half metre. level: any number that stands for the height.
func seen_from(p:Vector2,r:float,height:float,level:int)->PackedInt64Array:
	var key:=Vector4i(roundi(p.x*2.),roundi(p.y*2.),int(r),level)
	var had=_kept.get(key)
	if had==null: had=_before.get(key)
	if had==null: had=dark(Vector2(key.x,key.y)*.5,r,height)
	_kept[key]=had
	return had
# Is the line between two points cut by a standing tree? For those who choose a place, not for the fog.
func between(a:Vector2,b:Vector2)->bool:
	var way:=b-a
	var long:=way.length()
	if long<.1: return false
	way/=long
	for i:int in near(Vector2i((a/CELL).floor())):
		if stands[i]==0: continue
		var d:Vector2=at[i]-a
		var s:=d.dot(way)
		if s>0. and s<long-behind and absf(d.cross(way))<wide: return true
	return false

# The squares hidden from eyes at p on ground of this height: 63 rows.
func dark(p:Vector2,r:float,height:float)->PackedInt64Array:
	var out:=PackedInt64Array()
	out.resize(SIDE)
	var reach:=(r+1.)*(r+1.)
	var limit:=height-over
	var far:=(r+CELL)*(r+CELL)
	for i:int in near(Vector2i((p/CELL).floor())):
		if stands[i]==0: continue
		var d:Vector2=at[i]-p
		if d.length_squared()>reach:
			if d.length_squared()>far+400.: break
			continue
		if foot[i]<limit: continue
		var w:PackedInt64Array=wedge(roundi(d.x*2.),roundi(d.y*2.))
		var n:=w.size()
		if n<2: continue
		var first:=w[0]-1
		for j in range(1,n): out[first+j]|=w[j]
	return out
