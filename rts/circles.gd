extends RefCounted
# How far a reactor drives and how far its blast goes, as two thin circles that lie on the ground (ghost.gd, marks.gd).
const DRIVE=Color(.50,1.,.55,.80)
const BLAST=Color(1.,.42,.22,.90)
static func circle(stage,at:Vector2,radius:float,wide:float,c:Color)->MeshInstance3D:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 97:
		var d=Vector2.from_angle(i*TAU/96.)
		for r in [radius,radius-wide]:
			var p:Vector3=stage.place(at+d*r)-stage.place(at)
			st.add_vertex(p+Vector3.UP*.22)
	var n=MeshInstance3D.new()
	n.mesh=st.commit()
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color=c
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	n.material_override=m
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n
# Both, in a node that stands at the place itself.
static func both(sim,at:Vector2)->Node3D:
	var q=sim.works.late.cfg.reactor
	var out=Node3D.new()
	out.add_child(circle(sim.stage,at,float(q.radius),.28,DRIVE))
	out.add_child(circle(sim.stage,at,float(q.blast.radius),.34,BLAST))
	return out
