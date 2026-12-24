extends LandMap
# Runtime occupancy is separate from cached terrain and symmetric map generation.
var wrecks={}
# Baked by auto/field.gd. Where a half-metre square is plain (one kind of ground, no edges)
# height and surface come from these tables, elsewhere from the exact functions.
const FOOT=["grass","road","bridge","stone","ford","water","ramp"]
var fast:PackedFloat32Array
var plain:PackedByteArray
var ground_kind:PackedByteArray
var ox:=0.
var oz:=0.

# land_map.gd gives the rows to all threads. The game works them out in one: see share() of auto/field.gd for why. It stands here
# because a change in land_map.gd would make every map of the cache a new one.
func share(work:Callable)->Array: return work.call(0,gz)

# The same as in land_map.gd, with types: asked thousands of times a frame.
func sample(a:PackedFloat32Array,p:Vector2)->float:
	var q:=((p-org)/STEP).clamp(Vector2.ZERO,Vector2(gx-1.001,gz-1.001))
	var c:=q.floor()
	var u:=q-c
	var k:=int(c.y)*gx+int(c.x)
	if u.x>u.y: return a[k]*(1.-u.x)+a[k+1]*(u.x-u.y)+a[k+gx+1]*u.y
	return a[k]*(1.-u.y)+a[k+gx]*(u.y-u.x)+a[k+gx+1]*u.x

func height_at(p:Vector2)->float:
	if fast.is_empty(): return super.height_at(p)
	var fx:=clampf((p.x-ox)*2.,0.,gx-1.001)
	var fz:=clampf((p.y-oz)*2.,0.,gz-1.001)
	var x:=int(fx)
	var z:=int(fz)
	var k:=z*gx+x
	if plain[k]==0: return super.height_at(p)
	fx-=x
	fz-=z
	if fx>fz: return fast[k]*(1.-fx)+fast[k+1]*(fx-fz)+fast[k+gx+1]*fz
	return fast[k]*(1.-fz)+fast[k+gx]*(fz-fx)+fast[k+gx+1]*fx

# Is it the level ground of the map, height nought, for two metres round the point? Looked up once for every half-metre
# square somebody drives over.
var _level={}
func level_at(p:Vector2)->bool:
	if fast.is_empty(): return false
	var x:=int((p.x-ox)*2.)
	var z:=int((p.y-oz)*2.)
	var k:=z*gx+x
	var known=_level.get(k)
	if known!=null: return known
	var out:=false
	if x>=5 and z>=5 and x<gx-6 and z<gz-6:
		out=true
		for j in range(-5,7):
			var row:=k+j*gx
			for i in range(row-5,row+7):
				if fast[i]!=0. or plain[i]==0:
					out=false
					break
			if not out: break
	_level[k]=out
	return out

# The kind of ground under a track: like surface_at, but slopes of the ramps are named too.
func footing(p:Vector2)->String:
	if not fast.is_empty():
		var k:=int(clampf((p.y-oz)*2.,0.,gz-2.))*gx+int(clampf((p.x-ox)*2.,0.,gx-2.))
		if plain[k]==2: return FOOT[ground_kind[k]]
	var key=surface_at(p)
	if key=="grass" or key=="road":
		if sample(slope_f,p)>0.: return "ramp"
	return key

# 0 or 1, grass or road, where the half-metre square is all of that kind and none of it lies under the water; else -1:
# there the exact functions have to be asked.
func dry_kind(p:Vector2)->int:
	if fast.is_empty(): return -1
	var k:=int(clampf((p.y-oz)*2.,0.,gz-2.))*gx+int(clampf((p.x-ox)*2.,0.,gx-2.))
	if plain[k]!=2 or ground_kind[k]>1 or fast[k]<WATER or fast[k+1]<WATER or fast[k+gx]<WATER or fast[k+gx+1]<WATER: return -1
	return ground_kind[k]

# The same as a number of FOOT where the half-metre square is all of one kind, -1 where only the exact functions know.
func plain_kind(p:Vector2)->int:
	if fast.is_empty(): return -1
	var k:=int(clampf((p.y-oz)*2.,0.,gz-2.))*gx+int(clampf((p.x-ox)*2.,0.,gx-2.))
	return ground_kind[k] if plain[k]==2 else -1

func open_at(p:Vector2)->bool:
	for pos in wrecks.values():
		if pos.distance_squared_to(p)<3.24: return false
	return super.open_at(p)

func passable(cell:Vector2i)->bool:
	for pos in wrecks.values():
		if Vector2i((pos/CELL).floor())==cell: return false
	return super.passable(cell)

# While the deposits are put down one by one, their table for the shader waits for the last of them.
var whole=false
func paint_ores():
	if not whole and ores.size()<data.ores.size(): return
	whole=true
	hold()
	super.paint_ores()

# Somebody who reads the ground on another thread (vfx/movement.gd reckons the tracks while the frame is drawn). An array
# must not be changed or replaced under his eyes, the game falls down from it: whoever changes `solid` or `bald` calls
# hold() first and lets him finish. It costs nothing when nobody reads.
var reader:WeakRef=null
func hold():
	var who=reader.get_ref() if reader else null
	if who: who.wait()
func occupy(p:Vector2,r:float,kind:int,shadow:=.42,body:=1.):
	hold()
	super.occupy(p,r,kind,shadow,body)
func release(o:Dictionary):
	hold()
	super.release(o)
