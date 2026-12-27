extends RefCounted
# Collects one plant: a single list of corners and three lists of triangles, one per level of detail.
var points=PackedVector3Array()
var normals=PackedVector3Array()
var colors=PackedColorArray()
var uvs=PackedVector2Array()
var uv2s=PackedVector2Array()
var levels=[PackedInt32Array(),PackedInt32Array(),PackedInt32Array()]
# How many metres of shape each coarser level gives up: the engine takes it once that is under a pixel.
const LOSS=[.030,.11]

func dot(p:Vector3,n:Vector3,c:Color,uv:=Vector2.ZERO,uv2:=Vector2.ZERO)->int:
	points.append(p)
	normals.append(n)
	colors.append(c)
	uvs.append(uv)
	uv2s.append(uv2)
	return points.size()-1

# Triangle turned towards `out`; till: the coarsest level that still has it.
func face(a:int,b:int,c:int,out:Vector3,till:=2,from:=0):
	if (points[c]-points[a]).cross(points[b]-points[a]).dot(out)<0.:
		var q=b
		b=c
		c=q
	for l in range(from,till+1): levels[l].append_array([a,b,c])

# Flat facet with its own corners.
func flat(a:Vector3,b:Vector3,c:Vector3,out:Vector3,ca:Color,cb:Color,cc:Color,till:=2,uv2:=Vector2.ZERO,grain:=Vector2.ZERO):
	var n=(c-a).cross(b-a)
	if n.length_squared()<1e-12: return
	n=n.normalized()
	if n.dot(out)<0.: n=-n
	var ids=[]
	for q in [[a,ca],[b,cb],[c,cc]]: ids.append(dot(q[0],n,q[1],grain+Vector2(q[0].x+q[0].z,q[0].y)*.6,uv2))
	face(ids[0],ids[1],ids[2],out,till)

# Another mesh made of plain coloured facets (Shapes).
func take(st:SurfaceTool,xf:=Transform3D.IDENTITY,till:=2):
	var a=st.commit_to_arrays()
	var p=a[Mesh.ARRAY_VERTEX]
	if p==null: return
	for i in p.size():
		var id=dot(xf*p[i],(xf.basis*a[Mesh.ARRAY_NORMAL][i]).normalized(),a[Mesh.ARRAY_COLOR][i])
		for l in till+1: levels[l].append(id)

func mesh()->ArrayMesh:
	var a=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=points
	a[Mesh.ARRAY_NORMAL]=normals
	a[Mesh.ARRAY_COLOR]=colors
	a[Mesh.ARRAY_TEX_UV]=uvs
	a[Mesh.ARRAY_TEX_UV2]=uv2s
	a[Mesh.ARRAY_INDEX]=levels[0]
	var lods={}
	for i in 2: if levels[i+1].size()>0 and levels[i+1].size()<levels[i].size()*.9: lods[LOSS[i]]=levels[i+1]
	var m=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods)
	return m
func shrink(k:float): for i in points.size(): points[i]*=k
func triangles()->Array: return levels.map(func(q): return q.size()/3)
