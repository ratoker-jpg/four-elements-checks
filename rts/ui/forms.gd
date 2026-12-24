extends RefCounted
# Rounded shapes as small meshes with a soft edge of one pixel: sheets with a gradient, rims, halos. All in pixels.
# The points and the triangles of a shape are kept and only moved, so a redraw costs little.
const STEPS=7                         # points in a quarter of a circle
const N=STEPS*4
static var arcs=PackedVector2Array()  # directions of the points, clockwise from the left top corner
static var shapes={}
static var fans={}
static var paints={}

# r: position and size; inset: how far inside of the outline.
static func loop(size:Vector2,radius:float,inset:float)->PackedVector2Array:
	if arcs.is_empty():
		for c in 4: for i in STEPS: arcs.append(Vector2.from_angle(PI+PI*.5*(c+float(i)/(STEPS-1))))
	radius=minf(radius,minf(size.x,size.y)*.5)
	var out=PackedVector2Array()
	var turn=maxf(0.,radius-inset)
	var dig=maxf(inset,radius)
	for c in 4:
		var middle=Vector2(size.x-dig if c in [1,2] else dig,size.y-dig if c>1 else dig)
		for i in STEPS: out.append(middle+arcs[c*STEPS+i]*turn)
	return out
static func rounded(r:Rect2,radius:float)->PackedVector2Array: return Transform2D(0.,r.position)*loop(r.size,radius,0.)

# The triangles between "rings" loops one inside another, the last one filled or not.
static func net(rings:int,filled:bool)->PackedInt32Array:
	var key=rings*2+int(filled)
	if fans.has(key): return fans[key]
	var t=PackedInt32Array()
	for q in rings-1:
		for i in N:
			var j=(i+1)%N
			var a=q*N
			var b=a+N
			t.append_array([a+i,a+j,b+j,a+i,b+j,b+i])
	if filled:
		var a=(rings-1)*N
		for i in range(1,N-1): t.append_array([a,a+i,a+i+1])
	fans[key]=t
	return t

static func points(size:Vector2,radius:float,insets:Array)->PackedVector2Array:
	var key=[size,radius,insets]
	if shapes.has(key): return shapes[key]
	if shapes.size()>900: shapes.clear()
	var p=PackedVector2Array()
	for i in insets: p.append_array(loop(size,radius,i))
	shapes[key]=p
	return p
# top and bottom: a pair of colours for every loop.
static func colours(size:Vector2,radius:float,insets:Array,pairs:Array)->PackedColorArray:
	var key=[size,radius,insets,pairs]
	if paints.has(key): return paints[key]
	if paints.size()>900: paints.clear()
	var p=points(size,radius,insets)
	var out=PackedColorArray()
	out.resize(p.size())
	for i in p.size():
		var q=pairs[i/N]
		out[i]=q[0].lerp(q[1],clampf(p[i].y/maxf(1.,size.y),0.,1.))
	paints[key]=out
	return out
static func draw(item:RID,r:Rect2,radius:float,insets:Array,pairs:Array,filled:bool):
	if r.size.x<1. or r.size.y<1.: return
	RenderingServer.canvas_item_add_triangle_array(item,net(insets.size(),filled),Transform2D(0.,r.position)*points(r.size,radius,insets),colours(r.size,radius,insets,pairs))

static func clear_(c:Color)->Color: return Color(c,0.)
static func sheet(item:RID,r:Rect2,radius:float,top:Color,bottom:Color):
	draw(item,r,radius,[-.5,.5],[[clear_(top),clear_(bottom)],[top,bottom]],true)
static func rim(item:RID,r:Rect2,radius:float,top:Color,bottom:Color,w:float):
	draw(item,r,radius,[-.5,.5,maxf(.5,w-.5),w+.5],[[clear_(top),clear_(bottom)],[top,bottom],[top,bottom],[clear_(top),clear_(bottom)]],false)
# Light around a shape, "far" pixels out of it; with a negative one inside of it.
static func halo(item:RID,r:Rect2,radius:float,c:Color,far:float):
	var a=Color(c,c.a*.42)
	draw(item,r,radius,[0.,-far*.4,-far],[[c,c],[a,a],[clear_(c),clear_(c)]],false)
