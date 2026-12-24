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

# The kind of ground under a track: like surface_at, but slopes of the ramps are named too.
func footing(p:Vector2)->String:
	if not fast.is_empty():
		var k:=int(clampf((p.y-oz)*2.,0.,gz-2.))*gx+int(clampf((p.x-ox)*2.,0.,gx-2.))
		if plain[k]==2: return FOOT[ground_kind[k]]
	var key=surface_at(p)
	if key=="grass" or key=="road":
		if sample(slope_f,p)>0.: return "ramp"
	return key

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
	super.paint_ores()
