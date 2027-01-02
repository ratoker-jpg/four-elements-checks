@tool
extends EditorScenePostImport
# Puts the levels for the distance, made by blender/own/levels.py (<model>.lod), into the mesh of an own model. One draw call as before:
# all levels lie in one list of points, the card takes another list of triangles. Set as import script in own_*.glb.import.
func _post_import(scene: Node) -> Object:
	var path := get_source_file().get_basename()+".lod"
	if not FileAccess.file_exists(path):
		push_warning("no levels beside "+get_source_file())      # the empty stand-ins on GitHub have none
		return scene
	var raw := FileAccess.get_file_as_bytes(path)
	var size := raw.decode_s32(0)
	var about: Dictionary = JSON.parse_string(raw.slice(4, 4+size).get_string_from_utf8())
	raw = raw.slice(4+size)
	for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		n.mesh = _with_levels(n.mesh, about, raw)
	return scene

func _with_levels(was: ArrayMesh, about: Dictionary, raw: PackedByteArray) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.resource_name = was.resource_name
	for i in was.get_surface_count():
		var material := was.surface_get_material(i)
		var all := was.surface_get_arrays(i)
		var lods := {}
		for l: Dictionary in about.get(material.resource_name, []):
			var add := _level(l, raw)
			var base: int = all[Mesh.ARRAY_VERTEX].size()
			var turned := PackedInt32Array()
			for k in add[Mesh.ARRAY_INDEX]: turned.append(k+base)
			lods[float(l.switch)] = turned
			for k in Mesh.ARRAY_INDEX:
				if all[k] != null: all[k].append_array(add[k])
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all, [], lods, was.surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		out.surface_set_material(i, material)
		out.surface_set_name(i, was.surface_get_name(i))
	return out

func _level(l: Dictionary, raw: PackedByteArray) -> Array:
	var take := func(key: String, per: int) -> PackedFloat32Array: return raw.slice(int(l[key]), int(l[key])+int(l.points)*per*4).to_float32_array()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v: PackedFloat32Array = take.call("v", 3)
	var n: PackedFloat32Array = take.call("n", 3)
	var uv: PackedFloat32Array = take.call("uv", 2)
	var uv2: PackedFloat32Array = take.call("uv2", 2)
	var c: PackedFloat32Array = take.call("col", 4)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var sheet := PackedVector2Array()
	var part := PackedVector2Array()
	var colour := PackedColorArray()
	for i in int(l.points):
		points.append(Vector3(v[i*3], v[i*3+1], v[i*3+2]))
		normals.append(Vector3(n[i*3], n[i*3+1], n[i*3+2]))
		sheet.append(Vector2(uv[i*2], uv[i*2+1]))
		part.append(Vector2(uv2[i*2], uv2[i*2+1]))
		colour.append(Color(c[i*4], c[i*4+1], c[i*4+2], c[i*4+3]))
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_TEX_UV] = sheet
	a[Mesh.ARRAY_TEX_UV2] = part
	a[Mesh.ARRAY_COLOR] = colour
	a[Mesh.ARRAY_INDEX] = raw.slice(int(l.ix), int(l.ix)+int(l.corners)*4).to_int32_array()
	var tool := SurfaceTool.new()
	tool.create_from_arrays(a)
	tool.generate_tangents()
	return tool.commit_to_arrays()
