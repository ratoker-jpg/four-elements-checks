extends RefCounted
# The wood while the wheel turns (brief 181). A tree has a fine mesh and one with half of its strokes left out (sheaf.gd). An
# orthographic camera sees all trees at one scale, so all of them changed their mesh in one frame, and the wood blinked. Now the
# strokes that the coarser mesh lacks draw in to their roots on the way out, from NEAR to FAR metres of picture; only after that,
# when both meshes look the same, the wood goes over to the lighter one.
const NEAR=24.
const FAR=33.
const EVEN=.04           # metres of shape at which a plant stands on its second mesh, whatever the quality (sheaf.gd, LOSS)

# Every stroke that is missing from the second mesh learns the way to its root: CUSTOM0, read by flora.gdshader.
static func prepare(stage):
	var done={}
	var list=[]
	for n in stage.pieces():
		if not String(n.get_meta("skin","")) in ["leaf","far_leaf"]: continue
		var mesh=n.multimesh.mesh if n is MultiMeshInstance3D else n.mesh
		if not done.has(mesh): done[mesh]=teach(mesh)
		if done[mesh]: list.append(n)
	stage.set_meta("folding",list)
	stage.set_meta("folded",-1.)

static func teach(mesh)->bool:
	if not mesh is ArrayMesh or mesh.get_surface_count()!=1: return false
	if mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_CUSTOM0: return true
	var raw=RenderingServer.mesh_get_surface(mesh.get_rid(),0)
	var lods={}
	for l in raw.get("lods",[]): lods[l.edge_length]=numbers(l.index_data,raw.vertex_count)
	# a dead tree or a tuft has no second mesh, only the far one: nothing of it may fold
	if lods.is_empty() or lods.keys().min()>EVEN: return false
	var a=mesh.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var stays:=PackedByteArray()
	stays.resize(p.size())
	for i in lods[lods.keys().min()]: stays[i]=1
	var way:=PackedFloat32Array()
	way.resize(p.size()*3)
	var root:=Vector3.ZERO
	var inside:=false        # corners of one stroke follow one another, its root comes first
	for i in p.size():
		if stays[i]:
			inside=false
			continue
		if not inside:
			inside=true
			root=p[i]
		var d:=root-p[i]
		way[i*3]=d.x
		way[i*3+1]=d.y
		way[i*3+2]=d.z
	a[Mesh.ARRAY_CUSTOM0]=way
	var kept=[mesh.surface_get_material(0),mesh.surface_get_name(0),mesh.custom_aabb]
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods,Mesh.ARRAY_CUSTOM_RGB_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0,kept[0])
	mesh.surface_set_name(0,kept[1])
	mesh.custom_aabb=kept[2]
	return true

static func numbers(b:PackedByteArray,points:int)->PackedInt32Array:
	if points>65536: return b.to_int32_array()
	var out:=PackedInt32Array()
	out.resize(b.size()/2)
	for i in out.size(): out[i]=b.decode_u16(i*2)
	return out

# Every frame of the camera. loss: metres of shape all meshes may give up (camera.gd).
static func turn(stage,size:float,loss:float):
	if not stage.has_meta("folding"): return
	var fine:=loss<EVEN*.5
	var fold:=smoothstep(NEAR,FAR-.5,size) if fine else 1.
	for k in ["leaf","far_leaf"]: if stage.skins.has(k): stage.skins[k].set_shader_parameter("fold",fold)
	var bias:=1. if fine and size<FAR else loss/EVEN
	if stage.get_meta("folded")==bias: return
	stage.set_meta("folded",bias)
	for n in stage.get_meta("folding"): if is_instance_valid(n): n.lod_bias=bias
