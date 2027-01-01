extends SceneTree
# The new look in the second match and after a change of maps: auto/run.ps1 check_nature. Without a picture the engine reads no scene,
# so a small one is put together here out of the same shapes the baked maps hold.
const Nature=preload("res://rts/nature/nature.gd")
const Biomes=preload("res://rts/biomes.gd")
const Models=preload("res://rts/dressing/models.gd")
const Grass=preload("res://rts/nature/grass.gd")
var passed=0
var failed=0
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

class Bridge:
	var bridges=[{"at":Vector2.ZERO,"dir":Vector2.RIGHT,"side":Vector2.DOWN,"long":12.,"half":4.}]
	func bridge_at(_p,_m:=0.): return null
	func height_at(_p): return 0.
class Stage extends Node3D:
	var Biomes=preload("res://rts/biomes.gd")
	var biome="green"
	var map_name="duel"
	var ground=ShaderMaterial.new()
	var solid=ShaderMaterial.new()
	var leaf=ShaderMaterial.new()
	var skins={}
	var scenery:Node3D
	var map=Bridge.new()
	func pieces()->Array: return scenery.get_children()

var stage
func batch(mesh:Mesh,skin:String)->MultiMeshInstance3D:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=1
	var n=MultiMeshInstance3D.new()
	n.multimesh=mm
	n.set_meta("skin",skin)
	n.material_override=stage.leaf if skin=="leaf" else stage.solid
	stage.scenery.add_child(n)
	return n
# The things of one country as a baked map holds them -> name -> batch.
func open(country:String)->Dictionary:
	if stage.scenery:
		stage.remove_child(stage.scenery)
		stage.scenery.free()
	stage.biome=country
	Biomes.now=country
	Biomes.Flora.land=country
	stage.scenery=Node3D.new()
	stage.add_child(stage.scenery)
	var lawn=Node3D.new()              # the live grass needs a real map, it is not what is asked here
	lawn.name="nature_grass"
	stage.scenery.add_child(lawn)
	var out={}
	for i in 8: out["stone%d"%i]=batch(Biomes.stone(i),"rock")
	out.pebble=batch(Biomes.stone(3),"leaf")
	out.mid0=batch(Biomes.Flora.model("tuft",0),"leaf")
	out.low0=batch(Biomes.tuft(false),"leaf")
	out.daisy0=batch(Biomes.tuft(true),"leaf")
	out.boulder0=batch(Models.model("boulder",0),"leaf")
	out.scree1=batch(Models.model("scree",1),"leaf")
	var brick=MeshInstance3D.new()
	var box=BoxMesh.new()
	box.size=Vector3(6,1,4)
	var a=ArrayMesh.new()
	a.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,box.get_mesh_arrays())
	brick.mesh=a
	brick.set_meta("skin","rock")
	stage.scenery.add_child(brick)
	out.brick=brick
	return out

# On GitHub the shapes of the stones are not sent, as no model is. What is asked here is names, materials and lists, not shapes:
# boxes stand in for them, and the log says so.
func stand_in():
	print("  stones.res is not here: boxes stand in for the stones")
	var box=Resource.new()
	var names=range(8).map(func(i): return "stone%d"%i)+range(Models.BOULDERS).map(func(i): return "boulder%d"%i)
	for q in Nature.LOOSE: for i in Nature.LOOSE[q]: names.append(q+str(i))
	for title in names:
		var m=ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,BoxMesh.new().get_mesh_arrays())
		m.set_meta("seats",[[Vector3.ZERO,Vector3.ONE*.2]])
		box.set_meta(title,m)
	box.set_meta("ore",{})
	Nature.shapes=box

# The bridges of every map there is, laid and cut as main.gd does it (stage, show_mesh): each piece of each has to be stone, and the
# rocks beside it have to stay rocks. A made-up bridge in the middle of nowhere did not show that half of them were lost (25.12.2026).
func real_bridges():
	var Maps=preload("res://rts/maps.gd")
	var asked=0
	for title in Maps.names():
		var file=Maps.path(title)
		var head=JSON.parse_string(FileAccess.get_file_as_string(file))
		if head.has("land"): file=head.land
		var drawn=JSON.parse_string(FileAccess.get_file_as_string(file)).get("bridges",[]).size()
		if drawn==0: continue
		asked+=1
		var map=preload("res://traffic27.gd").new(file)
		stage.map=map
		stage.biome=str(head.get("biome","green"))
		stage.remove_child(stage.scenery)
		stage.scenery.free()
		stage.scenery=Node3D.new()
		stage.add_child(stage.scenery)
		var st=Shapes.begin()
		map.masonry(st)
		var whole=st.commit()
		var parts=[whole]
		if map.rotational and whole.get_aabb().get_longest_axis_size()>64.: parts=preload("res://chunks.gd").split(whole,map)
		var put=func(mesh):
			var n=MeshInstance3D.new()
			n.mesh=mesh
			n.set_meta("skin","rock")
			n.material_override=stage.solid
			stage.scenery.add_child(n)
			return n
		var laid=parts.map(put)
		# a rock that begins at a bridge and runs on along the bank
		var b=map.bridges[0]
		var bank=SurfaceTool.new()
		bank.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 90: for k in 3:
			var p:Vector2=b.at+b.side*(i*.4+k*.1)
			bank.add_vertex(Vector3(p.x,k*.3,p.y))
		var rock=put.call(bank.commit())
		Nature.bridges(stage,true)
		var stone=laid.filter(func(n): return n.material_override==Nature.skins.MASONRY and n.material_override.get_shader_parameter("mossy")==0.)
		ok(title+": every bridge is of stone, nothing grows on it",map.bridges.size()==drawn and stone.size()==laid.size() and laid.size()>0,"%d of %d pieces, bridges %d"%[stone.size(),laid.size(),map.bridges.size()])
		ok(title+": the rock beside the bridge stays a rock",rock.material_override==stage.solid)
	ok("maps with bridges were asked",asked>0,str(asked))

# The wind moves what grows and nothing else: all wear one paint, what is built says so in UV2.y (Models.still).
func still_things():
	var Marks=preload("res://rts/dressing/marks.gd")
	var Lands=preload("res://rts/dressing/landmarks.gd")
	var held=func(mesh:Mesh)->bool:
		var uv2=mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		return Array(uv2).all(func(q): return q.y<0.)
	var moving=Marks.KINDS.filter(func(kind):
		var mesh=Lands.parts(kind)[0]
		return mesh!=null and not held.call(mesh))
	ok("of the landmarks only the living tree sways",moving==["old_tree"],", ".join(moving))
	var others={"ferry":Lands.model("ferry"),"boulder":Models.model("boulder",0),"wreck":Models.model("hulk",0),"felled spruce":Lands.felled(0),
		"broken wall":preload("res://rts/dressing/crush.gd").wreckage("wall",0)}
	var loose=others.keys().filter(func(q): return not held.call(others[q]))
	ok("what else is built or felled stands still",loose.is_empty(),", ".join(loose))
	ok("a living spruce sways",not held.call(Biomes.Flora.model("spruce",0)))
	ok("the shader of the plants leaves what stands still alone",FileAccess.get_file_as_string("res://rts/flora/flora.gdshader").contains("if(UV2.y<0.)"))

func _initialize():
	stage=Stage.new()
	root.add_child(stage)
	stage.solid.shader=preload("res://rock.gdshader")
	stage.ground.shader=preload("res://land.gdshader")
	stage.leaf.shader=preload("res://rts/flora/flora.gdshader")
	Nature.known={}
	if not ResourceLoader.exists("res://rts/nature/stones.res"): stand_in()
	# the order matters: a country of its own first, the green one after it, then back
	for country in ["snow","green","sand","ash","green"]:
		var things=open(country)
		Nature.dress(stage)
		if not Nature.wanted(stage):
			ok(country+": left as it was",things.stone0.material_override==stage.solid)
			continue
		var wrong=[]
		for title in things:
			if title in ["brick","pebble"]: continue
			var n=things[title]
			var got=n.get_meta("cut")[2] if n.has_meta("cut") else "nothing"
			# a bare lawn of a country without flowers has the same tuft for both
			if got!=title and not (title in ["low0","daisy0"] and country!="green" and got in ["low0","daisy0"]): wrong.append(title+" is "+got)
		ok(country+": every thing is known by its own name",wrong.is_empty(),", ".join(wrong))
		if country=="green": ok("green: grass is grass and flowers are flowers",things.low0.multimesh.mesh==Grass.model("low",0) and things.daisy0.multimesh.mesh==Grass.model("daisy",0))
		# bases lay their floor in every match on the same map
		var leaf_=ShaderMaterial.new()
		for game in 3:
			for n in things.values(): if n is MultiMeshInstance3D and n.get_meta("skin")=="leaf": n.material_override=Nature.under_floor(n,leaf_)
			var good=[things.pebble,things.boulder0,things.scree1].all(func(n): return n.material_override==Nature.skin("FLOOR"))
			ok("%s: stones stay stones in match %d"%[country,game+1],good and things.mid0.material_override==leaf_)
		var list=stage.scenery.get_meta("masonry")
		ok(country+": the bridge has its own stone",list.size()==1 and is_instance_valid(list[0]) and things.brick.material_override==Nature.skins.MASONRY and Nature.skins.MASONRY.get_shader_parameter("mossy")==0.)
		var coat=stage.solid.get_shader_parameter("coat")
		ok(country+": all of it wears the picture of this country",coat!=null and coat==Nature.skins.MASONRY.get_shader_parameter("coat") and coat==Nature.skin().get_shader_parameter("coat"))
	# fold.gd and undergrowth.gd find their place in the shader by this line: without it the wood blinks again, in silence
	var Fold=preload("res://rts/flora/fold.gd")
	ok("the shader of the plants folds them",FileAccess.get_file_as_string("res://rts/flora/flora.gdshader").count(Fold.LINE)==1)
	real_bridges()
	still_things()
	print("END PASS %d BAD %d"%[passed,failed])
	quit(0 if failed==0 else 1)
