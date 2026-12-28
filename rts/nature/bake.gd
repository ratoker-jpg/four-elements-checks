extends SceneTree
# Godot --headless --script rts/nature/bake.gd -- <stones.json of blender/nature/sheet.py>: light stones with their far levels
# and the nests of the deposits -> rts/nature/stones.res. Run it after the stones have been baked anew.
const Nature=preload("res://rts/nature/nature.gd")
var book:Dictionary
func _initialize():
	book=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var box=Resource.new()
	for title in book:
		var m=levels(plain(title,[]),25.)
		box.set_meta(title,m)
		print("  ",title," ",sizes(m))
	for klass in Nature.NESTS:
		for v in Nature.NESTS[klass].variants:
			var m=levels(nest(klass,v),25.)
			box.set_meta("nest_%s%d"%[klass,v],m)
			print("  nest ",klass,v," ",sizes(m))
	# scree and washed pebbles of rts/dressing: every lump gives way to a stone of the same size in the same place
	var Models=load("res://rts/dressing/models.gd")
	for q in Nature.LOOSE:
		for k in Nature.LOOSE[q]:
			var got=lumps(Models.call(q,k).points)
			var m=levels(loose(got),25.)
			m.set_meta("seats",got)
			box.set_meta(q+str(k),m)
			print("  loose ",q,k," stones ",got.size()," ",sizes(m))
	var Ore=load("res://deposit.gd")
	Ore.grown=true
	Ore.looks.clear()
	for klass in OreForms.VARIANTS:
		if klass=="medium": continue
		for v in int(OreForms.VARIANTS[klass]): Ore.look(klass,v)[0]=null
	for v in 6:
		var d=Ore.new()
		d.klass="medium"
		d.diameter=3.
		d.variant=v
		d.show_class()
		Ore.looks["gems"+str(v)]=d.gems.map(func(g): return g.mesh)
		d.free()
	box.set_meta("ore",Ore.looks)
	for q in Ore.looks: print("  ore ",q," ",(Ore.looks[q][1].surface_get_array_len(0)/3 if Ore.looks[q] is Array and Ore.looks[q][0]==null else ""))
	print("END saved ",ResourceSaver.save(box,"res://rts/nature/stones.res",ResourceSaver.FLAG_COMPRESS))
	quit()
func sizes(m)->Array:
	var s=RenderingServer.mesh_get_surface(m.get_rid(),0)
	var out=[m.surface_get_array_index_len(0)/3]
	for l in s.get("lods",[]): out.append([snappedf(l.edge_length,.001),l.index_data.size()/(2 if m.surface_get_array_len(0)<=65536 else 4)/3])
	return out
func plain(title:String,_o)->Array:
	var q=book[title]
	var a=[]
	a.resize(Mesh.ARRAY_MAX)
	var p=PackedVector3Array()
	var n=PackedVector3Array()
	var uv=PackedVector2Array()
	for i in q.v.size()/3:
		p.append(Vector3(q.v[i*3],q.v[i*3+1],q.v[i*3+2]))
		n.append(Vector3(q.n[i*3],q.n[i*3+1],q.n[i*3+2]))
		uv.append(Vector2(q.uv[i*2],q.uv[i*2+1]))
	a[Mesh.ARRAY_VERTEX]=p
	a[Mesh.ARRAY_NORMAL]=n
	a[Mesh.ARRAY_TEX_UV]=uv
	a[Mesh.ARRAY_INDEX]=turned(p,n,PackedInt32Array(q.f))
	return a
# Godot wants its triangles clockwise.
func turned(p,n,f)->PackedInt32Array:
	for i in f.size()/3:
		var a=f[i*3]
		var b=f[i*3+1]
		var c=f[i*3+2]
		if (p[c]-p[a]).cross(p[b]-p[a]).dot(n[a]+n[b]+n[c])<0.:
			f[i*3+1]=c
			f[i*3+2]=b
	return f
func levels(a:Array,angle:float)->ArrayMesh:
	var im=ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES,a)
	im.generate_lods(angle,60.,[])
	return im.get_mesh()
# A nest: stones round the crystals, higher behind, the fine ones outside; each knows how it goes under (bed of deposit.gd).
func nest(klass:String,v:int)->Array:
	var o=Nature.NESTS[klass]
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(klass)%7919+v*57
	var all=[]
	all.resize(Mesh.ARRAY_MAX)
	for i in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL]: all[i]=PackedVector3Array()
	for i in [Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]: all[i]=PackedVector2Array()
	all[Mesh.ARRAY_COLOR]=PackedColorArray()
	all[Mesh.ARRAY_INDEX]=PackedInt32Array()
	var put=func(title:String,at:Vector3,size:Vector3,much:float):
		var one=levels_of(title,much)
		var yaw=rng.randf()*TAU
		var turn=Basis(Vector3.UP,yaw)
		var from=all[Mesh.ARRAY_VERTEX].size()
		var high=0.
		for p in one[Mesh.ARRAY_VERTEX]: high=maxf(high,p.y*size.y+at.y)
		var c=Color(rng.randf_range(0.,.46),minf(1.,(high+.35)*.5),yaw/TAU,1.)
		var slump=Vector2(at.x,at.z)*rng.randf_range(-.12,.05)
		for p in one[Mesh.ARRAY_VERTEX]: all[Mesh.ARRAY_VERTEX].append(turn*(p*size)+at)
		for n in one[Mesh.ARRAY_NORMAL]: all[Mesh.ARRAY_NORMAL].append(turn*n)
		all[Mesh.ARRAY_TEX_UV].append_array(one[Mesh.ARRAY_TEX_UV])
		for i in one[Mesh.ARRAY_VERTEX].size():
			all[Mesh.ARRAY_TEX_UV2].append(slump)
			all[Mesh.ARRAY_COLOR].append(c)
		for i in one[Mesh.ARRAY_INDEX]: all[Mesh.ARRAY_INDEX].append(i+from)
	for q in o.floor: put.call("stone5",Vector3(q[0],-.06,q[1]),Vector3(q[2],q[2]*.8,q[2]),.3)
	for ring in o.rings:      # [how many, radius, size, size behind, kinds, share left out, share of the triangles]
		for i in ring[0]:
			var a=(i+rng.randf_range(-.22,.22))*TAU/ring[0]+v*.4
			if rng.randf()<ring[5]: continue
			var rear=clampf(.5-.6*sin(a+.5),0.,1.)
			var s=lerpf(ring[2],ring[3],rear)*rng.randf_range(.82,1.20)
			var r=ring[1]*rng.randf_range(.94,1.07)
			put.call(ring[4][rng.randi()%ring[4].size()],Vector3(cos(a)*r,-.10*s,sin(a)*r),Vector3(s,s*rng.randf_range(.9,1.15),s),ring[6])
	return all
var thin={}
func levels_of(title:String,much:float)->Array:
	var key=title+("t" if much<.5 else "")          # few faces, but a picture of their own (stones.py)
	if not thin.has(key): thin[key]=plain(key,[])
	return thin[key]

# A heap of separate lumps -> [middle, half sizes] of each: the corners of one lump share their places.
func lumps(points:PackedVector3Array)->Array:
	var root={}
	var find=func(a):
		while root[a]!=a: a=root[a]
		return a
	var keys=[]
	for p in points:
		var key=Vector3i((p*2000.).round())
		keys.append(key)
		if not root.has(key): root[key]=key
	for i in points.size()/3:
		for j in [1,2]:
			var a=find.call(keys[i*3])
			var b=find.call(keys[i*3+j])
			if a!=b: root[a]=b
	var boxes={}
	for i in points.size():
		var r=find.call(keys[i])
		boxes[r]=boxes[r].expand(points[i]) if boxes.has(r) else AABB(points[i],Vector3.ZERO)
	return boxes.values().map(func(b): return [b.get_center(),b.size*.5])
func loose(list:Array)->Array:
	var rng=RandomNumberGenerator.new()
	rng.seed=106
	var all=[]
	all.resize(Mesh.ARRAY_MAX)
	for i in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL]: all[i]=PackedVector3Array()
	for i in [Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]: all[i]=PackedVector2Array()
	all[Mesh.ARRAY_COLOR]=PackedColorArray()
	all[Mesh.ARRAY_INDEX]=PackedInt32Array()
	for q in list:
		var one=plain(["stone0s","stone1s","stone7s"][rng.randi()%3],[])
		var c:Vector3=q[0]
		var half:Vector3=q[1]
		var wide=maxf(half.x,half.z)/1.12
		var size=Vector3(wide,maxf(half.y*2./1.15,wide*.62),wide)
		var yaw=rng.randf()*TAU
		var turn=Basis(Vector3.UP,yaw)
		var tint=rng.randf_range(.84,1.10)
		var from=all[Mesh.ARRAY_VERTEX].size()
		for p in one[Mesh.ARRAY_VERTEX]: all[Mesh.ARRAY_VERTEX].append(turn*(p*size)+Vector3(c.x,-size.y*.26,c.z))      # a quarter of it is in the ground
		for n in one[Mesh.ARRAY_NORMAL]: all[Mesh.ARRAY_NORMAL].append(turn*n)
		all[Mesh.ARRAY_TEX_UV].append_array(one[Mesh.ARRAY_TEX_UV])
		for i in one[Mesh.ARRAY_VERTEX].size():
			all[Mesh.ARRAY_TEX_UV2].append(Vector2(-1.,yaw/TAU))
			all[Mesh.ARRAY_COLOR].append(Color(tint,tint,tint))
		for i in one[Mesh.ARRAY_INDEX]: all[Mesh.ARRAY_INDEX].append(i+from)
	return all
