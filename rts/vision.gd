class_name Vision
extends RefCounted
# Two-layer fog of war. Pure data, no nodes. Sight grid: 1 m, a row of it is a few 64-bit words,
# so one source costs a handful of OR operations per row. Height rule: you see what is not above you.

const UNSEEN=0
const EXPLORED=1
const VISIBLE=2
const LOW=-2.          # heights are kept in steps of STEP_H metres from LOW
const STEP_H=.25
const LEVELS=32

class Eyes:
	var next:PackedInt64Array
	var visible:PackedInt64Array
	var explored:PackedInt64Array
	var painted:PackedInt64Array      # sight given by owned plates
	var painted_version=-1
	var members=[]                    # the sides that look through this pair: allies share one
	var by={}                         # member -> its sources: x, z, radius m, height m
	var sources:PackedVector4Array:
		get:
			var out=PackedVector4Array()
			for side in by: out.append_array(by[side])
			return out
	var memory={}                     # id -> last seen {team, pos, half, info}

var cfg={"cliff_tolerance":1.5,"update_hz":10.,"reveal_time":2.,"reveal_radius":6.}
var org:Vector2          # world x,z of the corner, metres
var w:int                # metres
var h:int
var words:int            # per row
var heights:PackedFloat32Array
var territory:Territory
var sides=[Eyes.new(),Eyes.new()]
var buildings={}         # id -> {team, pos, half, info}: the truth, fed by the game
var serial=0             # grows with every finished update
var _below=[]            # level -> mask of cells not higher than it
var _upto=PackedInt64Array()
var _discs={}            # radius m -> half width of every row
var _work=[]             # snapshot of the sources being counted: [side, x, y, radius, level]
var _at=0
var _quota=1
var _stage=0             # 0 wait, 1 count, 2.. finish one side per frame
var _since=1e9
var _reveals=[]          # [side, pos, seconds left]

# heights: ground height in metres at the centre of every 1 m square, row by row.
func _init(corner:Vector2,width:int,depth:int,heights:PackedFloat32Array,plates:Territory=null,rules:={}):
	org=corner
	self.heights=heights
	w=width
	h=depth
	words=(w+63)/64
	territory=plates
	cfg.merge(rules,true)
	for n in 65: _upto.append(-1 if n==64 else (9223372036854775807 if n==63 else (1<<n)-1))
	var exact=[]
	for l in LEVELS:
		var m=PackedInt64Array()
		m.resize(words*h)
		exact.append(m)
	for y in h:
		for x in w:
			var l=clampi(ceili((heights[y*w+x]-LOW)/STEP_H),0,LEVELS-1)
			exact[l][y*words+(x>>6)]|=1<<(x&63)
	var sum=PackedInt64Array()
	sum.resize(words*h)
	for l in LEVELS:
		for i in words*h: sum[i]|=exact[l][i]
		_below.append(sum.duplicate())
	for i in sides.size():
		sides[i].members=[i]
		_blank(sides[i])

func _blank(s:Eyes):
	for a in ["next","visible","explored","painted"]:
		var m=PackedInt64Array()
		m.resize(words*h)
		s.set(a,m)

# As many pairs of eyes as there are sides in the match.
func set_count(n:int):
	while sides.size()<n:
		var s=Eyes.new()
		s.members=[sides.size()]
		_blank(s)
		sides.append(s)
	if sides.size()>n: sides.resize(n)
	_bytes.resize(n*2)
	_stage=0

# camps[i]: the alliance of side i. Allies share what they see, explored and remember.
func ally(camps):
	var first={}
	for i in sides.size():
		var camp=int(camps[i])
		if not first.has(camp):
			first[camp]=sides[i]
			sides[i].members=[i]
		else:
			sides[i]=first[camp]
			sides[i].members.append(i)
	_stage=0

# One entry for every pair of eyes: the number of its first side.
func _pairs()->Array: return range(sides.size()).filter(func(i): return sides[i].members[0]==i)

# Ground of a built LandMap: the same numbers its meshes are cut from.
static func from_map(map,plates:Territory=null,rules:={})->Vision:
	var width=int(round((map.gx-1)*LandMap.STEP))
	var depth=int(round((map.gz-1)*LandMap.STEP))
	var heights=PackedFloat32Array()
	heights.resize(width*depth)
	for y in depth:
		for x in width: heights[y*width+x]=map.ground(map.org+Vector2(x+.5,y+.5))
	return Vision.new(map.org,width,depth,heights,plates,rules)

# ---------- input ----------
# All eyes of a side: Vector4(x, z, radius in metres, height of the eyes' ground).
func set_sources(side:int,list:PackedVector4Array): sides[side].by[side]=list
# Shot from above: the shooter shows for a while, whatever the height.
func reveal(side:int,pos:Vector2,seconds:=-1.,radius:=-1.):
	_reveals.append([side,pos,seconds if seconds>0 else cfg.reveal_time,radius if radius>0 else cfg.reveal_radius])
func building(id,side:int,pos:Vector2,half:float,info:={}):
	buildings[id]={"team":side,"pos":pos,"half":half,"info":info.duplicate()}
func remove_building(id): buildings.erase(id)
# New match: nothing explored, nothing remembered.
func forget():
	for s in sides:
		s.explored.fill(0)
		s.visible.fill(0)
		s.memory.clear()
		s.by.clear()
	_reveals.clear()
	buildings.clear()
	_work.clear()
	_stage=0

# ---------- output ----------
func _bit(m:PackedInt64Array,x:int,y:int)->bool: return m[y*words+(x>>6)]&(1<<(x&63))!=0
func sees(side:int,point:Vector2)->bool:
	var x=floori(point.x-org.x)
	var y=floori(point.y-org.y)
	if x<0 or y<0 or x>=w or y>=h: return false
	return _bit(sides[side].visible,x,y)
func explored_at(side:int,point:Vector2)->bool:
	var x=floori(point.x-org.x)
	var y=floori(point.y-org.y)
	if x<0 or y<0 or x>=w or y>=h: return false
	return _bit(sides[side].explored,x,y)
# cell: signed map cell of 4 m, as in LandMap. Half of its squares decide.
func state(side:int,cell:Vector2i)->int:
	var c=Vector2i((Vector2(cell)*4.-org).round())
	if c.x<0 or c.y<0 or c.x>=w or c.y>=h: return UNSEEN
	var seen=0
	var known=0
	var s:Eyes=sides[side]
	for dy in 4:
		for dx in 4:
			if _bit(s.visible,c.x+dx,c.y+dy): seen+=1
			if _bit(s.explored,c.x+dx,c.y+dy): known+=1
	return VISIBLE if seen>=8 else (EXPLORED if known>=8 else UNSEEN)
# Foreign buildings as this side saw them the last time: id -> {team, pos, half, info}.
func remembered(side:int)->Dictionary: return sides[side].memory

# ---------- counting ----------
# Call every frame. An update is spread over several frames and published about update_hz times a second.
# The sources are read when a new count begins and at no other time: true when the next step(dt) will do that.
func wants_eyes(dt:float)->bool: return _stage==0 and _since+dt>=1./cfg.update_hz-.001

func step(dt:float):
	_since+=dt
	for r in _reveals: r[2]-=dt
	_reveals=_reveals.filter(func(r): return r[2]>0.)
	if _stage==0:
		if _since<1./cfg.update_hz-.001: return
		_since=0.
		_begin()
		# leave three frames of the period for publishing
		var frames=maxi(1,int(1./cfg.update_hz/maxf(dt,.001))-3)
		_quota=maxi(1,ceili(float(_work.size())/frames))
		_stage=1
	if _stage==1:
		_count(_quota)
		if _at>=_work.size(): _stage=2
		return
	var pairs=_pairs()
	_finish(pairs[_stage-2])
	_stage+=1
	if _stage>=2+pairs.size():
		_stage=0
		serial+=1

# Everything at once: start of a match and tests.
func refresh():
	_begin()
	_count(_work.size())
	for i in _pairs(): _finish(i)
	_stage=0
	_since=0.
	serial+=1

func _begin():
	_work.clear()
	_at=0
	for i in _pairs():
		var s:Eyes=sides[i]
		s.next.fill(0)
		for q in s.sources: _queue(i,q.x,q.y,q.z,q.w)
	for r in _reveals: _queue(r[0],r[1].x,r[1].y,r[3],100.)

func _queue(side:int,x:float,z:float,radius:float,height:float):
	var level=clampi(floori((height+cfg.cliff_tolerance-LOW)/STEP_H),0,LEVELS-1)
	_work.append([side,floori(x-org.x),floori(z-org.y),int(round(radius)),level])

func _disc(r:int)->PackedInt32Array:
	if not _discs.has(r):
		var rows=PackedInt32Array()
		var rr=(r+.5)*(r+.5)
		for dy in range(-r,r+1): rows.append(int(sqrt(rr-dy*dy)))
		_discs[r]=rows
	return _discs[r]

func _count(n:int):
	var end=mini(_at+n,_work.size())
	while _at<end:
		var q=_work[_at]
		_at+=1
		_stamp(sides[q[0]],q[1],q[2],q[3],_below[q[4]])

func _stamp(s:Eyes,cx:int,cy:int,r:int,mask:PackedInt64Array):
	var rows:=_disc(r)
	var last:=w-1
	var next:=s.next
	s.next=PackedInt64Array()       # the only owner writes in place
	var upto:PackedInt64Array=_upto
	for y in range(maxi(0,cy-r),mini(h-1,cy+r)+1):
		var half:=rows[y-cy+r]
		var a:=maxi(0,cx-half)
		var b:=mini(last,cx+half)
		if a>b: continue
		var k:=a>>6
		var end:=b>>6
		var base:=y*words
		if k==end:
			next[base+k]|=upto[(b&63)+1]&~upto[a&63]&mask[base+k]
			continue
		next[base+k]|=~upto[a&63]&mask[base+k]
		k+=1
		while k<end:
			next[base+k]|=mask[base+k]
			k+=1
		next[base+end]|=upto[(b&63)+1]&mask[base+end]
	s.next=next

func _finish(side:int):
	var s:Eyes=sides[side]
	if territory and s.painted_version!=territory.version:
		s.painted_version=territory.version
		s.painted.fill(0)
		var corner=Vector2i((Vector2(territory.origin)*4.-org).round())
		var owned=[]
		for member in s.members: owned.append_array(territory.owned_indices(member))
		for k in owned:
			var x=corner.x+(k%territory.size.x)*4
			var y=corner.y+(k/territory.size.x)*4
			if x<0 or y<0 or x+4>w or y+4>h: continue
			for dy in 4: s.painted[(y+dy)*words+(x>>6)]|=15<<(x&63)
	var next:=s.next
	var painted:=s.painted
	var visible:=s.visible
	var explored:=s.explored
	s.visible=PackedInt64Array()
	s.explored=PackedInt64Array()
	for i in words*h:
		var v:=next[i]|painted[i]
		if visible[i]==v: continue          # what is lit has been explored already
		visible[i]=v
		explored[i]|=v
	s.visible=visible
	s.explored=explored
	_recall(side)

func _glimpse(side:int,pos:Vector2,half:float)->bool:
	var e=maxf(0.,half-.5)
	for off in [Vector2.ZERO,Vector2(-e,-e),Vector2(e,-e),Vector2(-e,e),Vector2(e,e),Vector2(-e,0),Vector2(e,0),Vector2(0,-e),Vector2(0,e)]:
		if sees(side,pos+off): return true
	return false

func _recall(side:int):
	var memory:Dictionary=sides[side].memory
	for id in buildings:
		var b=buildings[id]
		if not b.team in sides[side].members and _glimpse(side,b.pos,b.half): memory[id]=b.duplicate(true)
	for id in memory.keys():
		if not buildings.has(id) and _glimpse(side,memory[id].pos,memory[id].half): memory.erase(id)

# ---------- picture ----------
# One byte per square (255 lit), rows of words*64 squares: ready to be a texture.
# Only the words that changed since the last call are spread again.
static var _spread=PackedInt64Array()
var _bytes=[null,null,null,null]     # per side and layer: [bytes, words they were made from]
func bytes(side:int,old:bool)->PackedByteArray:
	if _spread.is_empty():
		for b in 256:
			var v=0
			for i in 8:
				if b&(1<<i): v|=255<<(i*8)
			_spread.append(v)
	var slot=side*2+int(old)
	if _bytes[slot]==null:
		var empty=PackedByteArray()
		empty.resize(words*64*h)
		var none=PackedInt64Array()
		none.resize(words*h)
		_bytes[slot]=[empty,none]
	var out:PackedByteArray=_bytes[slot][0]
	var was:PackedInt64Array=_bytes[slot][1]
	var m:PackedInt64Array=sides[side].explored if old else sides[side].visible
	var scratch=PackedByteArray()
	scratch.resize(8)
	for i in words*h:
		var v:=m[i]
		if v==was[i]: continue
		was[i]=v
		scratch.encode_s64(0,v)          # byte j holds squares 8j..8j+7
		for j in 8: out.encode_s64(i*64+j*8,_spread[scratch[j]])
	_bytes[slot]=[out,was]
	return out
