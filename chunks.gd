extends RefCounted
# Preserve the original triangles, normals and UVs at region boundaries.
const SIZE=56.     # a quarter of the 224 m map, so no thin slices at the rim
# Side of a square of the grid: about SIZE, a whole number of them on the map.
static func side_of(map)->float:
	if map==null: return SIZE
	var long=(map.gx-1)*LandMap.STEP
	return long/maxf(1.,roundf(long/SIZE))
static func split(mesh,map=null):
	var step=side_of(map)
	var corner:Vector2=map.org if map else Vector2.ZERO
	var src=mesh.surface_get_arrays(0)
	var positions:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
	var indexed=src[Mesh.ARRAY_INDEX]!=null
	var ids:PackedInt32Array=src[Mesh.ARRAY_INDEX] if indexed else PackedInt32Array()
	var groups={}
	for i in range(0,ids.size() if indexed else positions.size(),3):
		var p=positions[ids[i] if indexed else i]
		var key=Vector2i(floori((p.x-corner.x)/step),floori((p.z-corner.y)/step))
		if not groups.has(key): groups[key]=[]
		groups[key].append(i)
	var pieces=[]
	for triangles in groups.values():
		var dst=[]
		dst.resize(Mesh.ARRAY_MAX)
		var unique={}
		var indices=PackedInt32Array()
		for i in triangles:
			for k in 3:
				var id=ids[i+k] if indexed else i+k
				if not unique.has(id): unique[id]=unique.size()
				indices.append(unique[id])
		dst[Mesh.ARRAY_INDEX]=indices
		var keys=unique.keys()
		for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
			var values=src[channel]
			if values==null: continue
			var out=values.slice(0,0)
			out.resize(keys.size())
			for i in keys.size(): out[i]=values[keys[i]]
			dst[channel]=out
		var piece=ArrayMesh.new()
		piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,dst)
		pieces.append(piece)
	return pieces
