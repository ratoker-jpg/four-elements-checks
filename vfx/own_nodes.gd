@tool
extends EditorScenePostImport
# A machine of nodes of our own (blender/own/stroitel_mesh.py): a mesh for every part that moves. Set as import script in own_*.glb.import.
# Levels for the distance: COLOR.b says up to which level a body is seen (0, .33, .67, 1), the levels are only other lists of triangles over the same points.
# Every node gets one common box that holds the machine in every pose of its .json: a part far from its place is not dropped at the edge of the screen.
const LEVELS := [[.2, 2.9], [.5, 4.7], [.85, 40.]]        # least COLOR.b of a level, units of the model in one point of the screen (as blender/own/levels.py)

func _post_import(scene: Node) -> Object:
	var nodes: Array = scene.find_children("*", "MeshInstance3D", true, false)
	var counts := [0, 0, 0, 0]
	for n: MeshInstance3D in nodes: n.mesh = _with_levels(n.mesh, counts)
	var file := get_source_file().get_basename()+".json"
	var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	var places := []                                       # where every node stands, in every pose
	for n: MeshInstance3D in nodes:
		var all := [_local(n, scene)]
		for pose: Dictionary in about.poses.values():
			if not pose.has(String(n.name)): continue
			var q: Dictionary = pose[String(n.name)]
			var t: Array = q.turn                          # rows
			var turn := Basis(Vector3(t[0][0], t[1][0], t[2][0]), Vector3(t[0][1], t[1][1], t[2][1]), Vector3(t[0][2], t[1][2], t[2][2]))
			all.append(Transform3D(turn*_local(n, scene).basis, Vector3(q.at[0], q.at[1], q.at[2])))
		places.append(all)
	var box := AABB()
	var first := true
	for i in nodes.size():
		for t: Transform3D in places[i]:
			var b: AABB = t*nodes[i].mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
	for i in nodes.size():
		var mine := AABB()
		for k in places[i].size():
			var b: AABB = places[i][k].affine_inverse()*box
			mine = b if k == 0 else mine.merge(b)
		nodes[i].custom_aabb = mine
	print("own_nodes ", get_source_file().get_file(), ": nodes ", nodes.size(), ", triangles by level ", counts, ", box of all poses ", box)
	return scene

func _local(n: Node3D, top: Node) -> Transform3D:
	var out := n.transform
	var p := n.get_parent()
	while p != top:
		out = (p as Node3D).transform*out
		p = p.get_parent()
	return out

func _with_levels(was: ArrayMesh, counts: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.resource_name = was.resource_name
	for i in was.get_surface_count():
		var material := was.surface_get_material(i)
		var all := was.surface_get_arrays(i)
		var index: PackedInt32Array = all[Mesh.ARRAY_INDEX]
		var lods := {}
		if material.resource_name == "paint":
			var colour: PackedColorArray = all[Mesh.ARRAY_COLOR]
			counts[0] += index.size()/3
			for l in LEVELS.size():
				var kept := PackedInt32Array()
				for k in range(0, index.size(), 3):
					if minf(colour[index[k]].b, minf(colour[index[k+1]].b, colour[index[k+2]].b)) >= LEVELS[l][0]:
						kept.append_array(index.slice(k, k+3))
				counts[l+1] += kept.size()/3
				if kept.is_empty(): kept = PackedInt32Array([0, 0, 0])       # nothing of this node is seen from so far: the engine takes no empty list
				if kept.size() < index.size(): lods[LEVELS[l][1]] = kept        # a level that keeps everything is the full list; the engine refuses it as a level
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all, [], lods, was.surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		out.surface_set_material(i, material)
		out.surface_set_name(i, was.surface_get_name(i))
	return out
