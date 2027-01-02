extends RefCounted
# The wood while the wheel turns (brief 181). A plant has three meshes, each coarser one lacks some strokes of the one before
# (sheaf.gd). An orthographic camera sees all plants at one scale, so all of them changed their mesh in one frame, and the wood
# blinked. Now the strokes that the next mesh lacks draw in to their roots on the way out, and only when both meshes look the
# same the wood goes over to the lighter one.
# For low, medium and high quality: at how many metres of picture the second and the third mesh take over. The numbers are
# those at which the engine did it before, so the card draws no more than it did. 0: from the nearest view, 1e6: never.
const OVER=[[0.,29.6],[0.,59.],[33.,1e6]]
const WAY=.27            # the strokes draw in over this part of the size before that
# Metres of shape at which a plant stands on its second and third mesh (sheaf.gd, LOSS: .03 and .11).
const EVEN=[.04,.2]
# The line of flora.gdshader that folds. undergrowth.gd has to put its own after it: what sinks under a floor sinks folded.
const LINE="	VERTEX+=CUSTOM0.xyz*(CUSTOM0.w>2.5?fold.z:CUSTOM0.w>1.5?fold.y:fold.x);"

# Every stroke that a coarser mesh lacks learns the way to its root and which mesh that is: CUSTOM0.
static func prepare(stage):
	var done={}
	var list=[]
	for n in stage.pieces():
		if not String(n.get_meta("skin","")) in ["leaf","far_leaf"]: continue
		var mesh=n.multimesh.mesh if n is MultiMeshInstance3D else n.mesh
		if not done.has(mesh): done[mesh]=teach(mesh)
		if done[mesh]:
			list.append(n)
			n.set_meta("folds",done[mesh])
	stage.set_meta("folding",list)
	stage.set_meta("folded",Vector3(-1,0,0))
	stage.set_meta("fold_wear",[stage.skins.get("leaf"),stage.skins.get("far_leaf")].filter(func(m): return m!=null))

# A copy of the material of the plants, made for a match, folds with the rest.
static func wear(stage,mat:ShaderMaterial):
	var kept=stage.get_meta("fold_wear",[]).filter(func(m): return m in [stage.skins.get("leaf"),stage.skins.get("far_leaf")])
	stage.set_meta("fold_wear",kept+[mat])

# -> 0: no such levels; 2: what has leaves; 3: boards, logs, stones and dead wood. The third mesh of those is almost an empty place,
# and low quality takes it in the usual view: there they stay on the second, or they would melt away before the eyes.
# The third mesh of a spruce is a bare cone, on low as before: to keep the needles there cost .22 to .38 ms.
static func teach(mesh)->int:
	if not mesh is ArrayMesh or mesh.get_surface_count()!=1: return 0
	if mesh.has_meta("folds"): return mesh.get_meta("folds")
	var raw=RenderingServer.mesh_get_surface(mesh.get_rid(),0)
	var lods={}
	var level=[null,null]
	for l in raw.get("lods",[]):
		var ids:=numbers(l.index_data,raw.vertex_count)
		lods[l.edge_length]=ids
		# baked stones have levels of another kind (rts/nature/bake.gd): whole shapes, not left out strokes
		if absf(l.edge_length-.03)<.001: level[0]=ids
		elif absf(l.edge_length-.11)<.001: level[1]=ids
		else: return 0
	if lods.is_empty(): return 0
	var a=mesh.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	# what most of it is made of (UV2.x, see flora.gdshader): there is moss on boards too
	var leaves:=0
	if a[Mesh.ARRAY_TEX_UV2]!=null: for q in a[Mesh.ARRAY_TEX_UV2]: if q.x>.5: leaves+=1
	var most:=3 if leaves<p.size()*.4 else 2
	var last:=PackedByteArray()          # the coarsest mesh that still has this corner
	last.resize(p.size())
	if level[0]!=null: for i in level[0]: last[i]=1
	else: last.fill(1)
	if level[1]!=null: for i in level[1]: last[i]=2
	else: for i in p.size(): if last[i]==1: last[i]=2
	var way:=PackedFloat32Array()
	way.resize(p.size()*4)
	# Triangles of one stroke follow one another and touch; one that touches nothing so far begins the next stroke.
	# Its root is its first corner: the painters of flora.gd begin there.
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var root:=Vector3.ZERO
	var stage_:=0
	var met={}
	for t in range(0,ids.size(),3):
		var goes:=mini(last[ids[t]],mini(last[ids[t+1]],last[ids[t+2]]))+1
		if goes>2: continue
		if goes!=stage_ or not (met.has(p[ids[t]]) or met.has(p[ids[t+1]]) or met.has(p[ids[t+2]])):
			stage_=goes
			met.clear()
			root=p[ids[t]]
			for k in 3: if ids[t+k]<ids[t]: root=p[ids[t+k]]
		for k in 3:
			var i:=ids[t+k]
			met[p[i]]=true
			if last[i]+1!=goes: continue
			var d:=root-p[i]
			way[i*4]=d.x
			way[i*4+1]=d.y
			way[i*4+2]=d.z
			way[i*4+3]=most if goes==2 else 1
	a[Mesh.ARRAY_CUSTOM0]=way
	var kept=[mesh.surface_get_material(0),mesh.surface_get_name(0),mesh.custom_aabb]
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods,Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0,kept[0])
	mesh.surface_set_name(0,kept[1])
	mesh.custom_aabb=kept[2]
	mesh.set_meta("folds",most)
	return most

static func numbers(b:PackedByteArray,points:int)->PackedInt32Array:
	if points>65536: return b.to_int32_array()
	var out:=PackedInt32Array()
	out.resize(b.size()/2)
	for i in out.size(): out[i]=b.decode_u16(i*2)
	return out

static func folded(size:float,over:float)->float:
	return 1. if over<=0. else smoothstep(over*(1.-WAY),over*.985,size)

# Every frame of the camera. loss: metres of shape all meshes may give up, kind: the quality (camera.gd).
static func turn(stage,size:float,loss:float,kind:int):
	if not stage.has_meta("folding"): return
	var over:Array=OVER[kind]
	var fold:=Vector3(folded(size,over[0]),folded(size,over[1]),0. if kind==0 else folded(size,over[1]))
	for m in stage.get_meta("fold_wear"): m.set_shader_parameter("fold",fold)
	var step:=float(size>=over[0])+float(size>=over[1])
	var now:=Vector3(step,loss,kind)
	if stage.get_meta("folded")==now: return
	stage.set_meta("folded",now)
	for n in stage.get_meta("folding"): if is_instance_valid(n): n.lod_bias=bias(n,int(step),loss,kind)
static func bias(n,step:int,loss:float,kind:int)->float:
	if kind==0 and n.get_meta("folds")==3: step=mini(step,1)
	return 1. if step==0 else loss/EVEN[step-1]
