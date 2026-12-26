extends RefCounted
# Circles on the ground that say how far a building reaches, following the land: round a selected turret or radar
# (marks.gd) and under the cursor while one is being placed (ghost.gd).
const Day=preload("res://rts/day.gd")
const SEGMENTS=128
const LIFT=.3

# The bands of a building of this kind: [radius in metres, width, opacity, dashed]. `u` is null while it is placed.
static func bands(sim,kind:String,u=null)->Array:
	if kind=="turret": return [[sim.posts.reach(u) if u else float(sim.traits.rule("turret").range),.45,.8,false]]
	# the radar: what it sees, and dashed, how far it hears
	if kind=="radar": return [[Day.cells_of("radar")*LandMap.CELL,.45,.8,false],[sim.posts.ring(u),1.1,.5,true]]
	return []

# Pieces that would hang past the edge of the map are left out.
static func mesh(sim,at:Vector2,radius:float,width:float,dashed:bool)->ArrayMesh:
	var map=sim.stage.map
	var land=Rect2(map.org,Vector2(map.gx-1,map.gz-1)*LandMap.STEP).grow(-.5)
	var n=SEGMENTS if radius<60. else SEGMENTS*2
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var drawn=0
	for i in n:
		if dashed and i%4>1: continue
		var places=[]
		var inside=true
		for k in [i,i+1]:
			for r in [radius,radius-width]:
				var p:Vector2=at+Vector2.from_angle(k*TAU/n)*r
				inside=inside and land.has_point(p)
				if inside: places.append(sim.stage.place(p)+Vector3.UP*LIFT)
		if not inside: continue
		for j in [0,1,2,1,3,2]: st.add_vertex(places[j])
		drawn+=1
	return st.commit() if drawn else null

static func node(sim,at:Vector2,kind:String,colour:Color,u=null)->Node3D:
	var root=Node3D.new()
	for q in bands(sim,kind,u):
		var m=MeshInstance3D.new()
		m.mesh=mesh(sim,at,q[0],q[1],q[3])
		var ink=StandardMaterial3D.new()
		ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.cull_mode=BaseMaterial3D.CULL_DISABLED
		ink.albedo_color=Color(colour.lightened(.2),q[2])
		m.material_override=ink
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
	return root
