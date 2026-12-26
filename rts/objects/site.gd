extends RefCounted
# Where the beacons of the objects stand. Two rules, fairness first:
#   nobody's road to any object may grow: the beacon keeps off every road from a headquarters to an object, for the machines that
#   go round the trees and for those that go through them;
#   twins alike: what one part of the map has, the others have in the same place, turned or mirrored as the map itself is.
# Among the places left: with free ground round it, and as little as can be before the landing as the player looks.
const TURNS=48
const STEPS=[0.,.6,1.2,-.5,-.9]      # metres it may stand farther or nearer when the usual place is among rocks
const FOOT=1.6               # half of its foot
const CLEAR=5.3              # metres from a road to the middle of the beacon: past that the price of the ground there is as it was
const WAY=4.4                # free ground wanted round it
const NEAR=.3                # twins are twins to this many metres

# spots: the middles of the objects. back: metres from there to the beacon. -> a place for every one
static func stands(field,yaw:float,spots:Array,back:float)->Array:
	var map=field.map
	var roads=ways(field,spots)
	var up:=-Vector2(sin(deg_to_rad(yaw)),cos(deg_to_rad(yaw)))
	var out=[]
	out.resize(spots.size())
	for i in spots.size():
		if out[i]!=null: continue
		var twins=[]             # [object, how the map turns this one into it]
		for t in map.sym:
			for j in spots.size():
				if out[j]==null and spots[j].distance_to(t*spots[i])<NEAR: twins.append([j,t])
		var best=-INF
		var pick={}
		for n in TURNS*STEPS.size():
			var far:float=STEPS[n/TURNS]
			var off:=Vector2.from_angle((n%TURNS)*TAU/TURNS)*(back+far)       # from the axes of the map: a place right on an axis is among them
			var places={}
			var score:=0.
			for q in twins:
				var p:Vector2=spots[q[0]]+q[1].basis_xform(off)
				# an object on the axis of the map is its own twin: only a place on the axis is the same for both sides
				if places.has(q[0]) and places[q[0]].distance_to(p)>NEAR: score=-100.
				places[q[0]]=p
			var clear:=CLEAR
			var free:=WAY
			var view:=1.
			for j in places:
				var p:Vector2=places[j]
				for line in roads: clear=minf(clear,away(line,p))
				free=minf(free,field.space(p))
				view=minf(view,up.dot((p-spots[j]).normalized()))
			score+=clear*10.+free*3.+view*2.-absf(far)*1.5-(30. if places.values().any(func(p): return not fits(field,p)) else 0.)
			if score<=best+.001: continue
			best=score
			pick=places
		for j in pick: out[j]=pick[j]
	return out

# ---------- trees before a landing ----------
# With a fixed camera a crown hides the ground behind it. These trees hide some of a landing; together with their twins on the
# other parts of the map, so that the ground stays the same for every side. Dry trees and stumps hide next to nothing.
const LANDING=5.4                              # half of the landing
const CROWN=[[1.2,6.4,2.1],[2.4,5.2,3.4]]      # conifers, broadleaf: lowest and highest middle of the crown, its half width
const PAIR=2.3                                 # belts are planted by twos: the twin of a tree is not nearer to its place than this
static func veils(map,trees:Array,spots:Array,yaw:float,pitch:float)->Array:
	var up:=-Vector2(sin(deg_to_rad(yaw)),cos(deg_to_rad(yaw)))
	var flat:=1./tan(deg_to_rad(-pitch))
	var out={}
	for t in trees:
		if t.kind>=16: continue
		var c:Array=CROWN[0 if t.kind<10 else 1]
		for p in spots:
			if t.at.distance_to(p)>24.: continue
			var rise:float=map.height_at(t.at)-map.height_at(p)
			var a:Vector2=t.at+up*(c[0]+rise)*flat
			var b:Vector2=t.at+up*(c[1]+rise)*flat
			if Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)<LANDING+c[2]:
				for q in map.images(t.at): out[q]=true
				break
	var ids=[]
	for i in trees.size(): if out.keys().any(func(q): return trees[i].at.distance_to(q)<PAIR): ids.append(i)
	return ids

# Is the whole foot on open ground, its corners too?
static func fits(field,p:Vector2)->bool:
	for x in [-1.,0.,1.]:
		for y in [-1.,0.,1.]: if field.space(p+Vector2(x,y)*FOOT)<.15: return false
	return true

# The roads from every headquarters of the map, taken or not, to every object.
static func ways(field,spots:Array)->Array:
	var out=[]
	for kind in 2:
		for q in field.map.data.buildings:
			if q.type!="hq": continue
			var yaw=deg_to_rad(float(q.get("yaw",0.)))
			var gate:Vector2=field.map.pt(q.at)+Vector2(sin(yaw),cos(yaw))*10.
			for p in spots: out.append(field.route(gate,p))
		field.flip()
	return out

static func away(line:PackedVector2Array,p:Vector2)->float:
	var d:=INF
	for i in line.size()-1: d=minf(d,Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1]).distance_to(p))
	return d
