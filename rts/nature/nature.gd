extends RefCounted
# The land close by (brief 106): baked pictures for the ground and the rock, weathered stones in place of the cut ones, laid over a map
# that is ready. Every thing stays where it was and takes the same room; nothing here is part of the baked maps or of the fight.
# Pictures and shapes come from blender/nature/, bake.gd puts the shapes into stones.res. RTS_NATURE=off leaves everything as it was.
const Looks=preload("res://rts/nature/looks.gd")
# Nests of the deposits, in units of a third of the diameter as in ore_forms.gd. floor: flat stones under the crystals [x, z, size].
# rings: [how many, radius, size in front, size behind, kinds, share left out, share of the triangles]
const ROUND=["stone0","stone1","stone7","boulder0"]
const Deadwood=preload("res://rts/nature/deadwood.gd")
const Grass=preload("res://rts/nature/grass.gd")
const FINE=["stone2","stone5","stone0"]
const NESTS={
	"tiny":{"variants":3,"floor":[],"rings":[[4,.72,.30,.42,ROUND,.15,.35],[6,1.05,.12,.16,FINE,.25,.12]]},
	"small":{"variants":3,"floor":[[0,0,.75]],"rings":[[7,1.05,.34,.55,ROUND,.12,.35],[8,1.42,.15,.24,FINE,.25,.15]]},
	"medium":{"variants":6,"floor":[[0,0,.8],[.5,.3,.5]],"rings":[[9,1.12,.36,.66,ROUND,.0,.35],[11,1.50,.18,.30,FINE,.2,.18]]},
	"large":{"variants":2,"floor":[[-.4,0,.75],[.45,0,.75]],"rings":[[12,1.18,.32,.60,ROUND,.0,.35],[15,1.52,.15,.26,FINE,.15,.16]]},
	"huge":{"variants":2,"floor":[[-.45,.1,.7],[.45,.1,.7],[0,-.4,.6]],"rings":[[15,1.20,.28,.54,ROUND,.0,.32],[19,1.54,.13,.24,FINE,.12,.15]]},
	"endless":{"variants":1,"floor":[[-.4,0,.8],[.45,0,.8]],"rings":[[14,1.20,.34,.74,ROUND,.0,.40],[17,1.54,.15,.28,FINE,.1,.18]]}}
# Heaps of rts/dressing/models.gd that are laid anew of the same rock, and how many kinds of each there are.
const LOOSE={"scree":3,"pebbles":4}
static func wanted(stage)->bool:
	var told=OS.get_environment("RTS_NATURE")
	return told!="off" and Looks.has(stage.biome)
static func dress(stage):
	var on=wanted(stage)
	for m in [stage.ground,stage.solid,stage.skins.get("far_ground"),stage.skins.get("far_rock")]:
		if m==null: continue
		if on:
			m.set_shader_parameter("coat",picture(stage.biome))
			m.set_shader_parameter("field_map",preload("res://rts/nature/drift.png"))
		m.set_shader_parameter("nature",1. if on else 0.)
	for m in [stage.leaf,stage.skins.get("far_leaf")]: wood(m,on,stage.biome)
	paint(stage,on)
	var gem=preload("res://deposit.gd").gem_material()
	if on: gem.set_shader_parameter("coat",picture(stage.biome))
	gem.set_shader_parameter("nature",1. if on else 0.)
	stones(stage,on)
	nests(stage,on)
	grass(stage,on)
	bridges(stage,on)
# Bridges are laid of hewn stone and wear the material of the rocks: they keep it, without moss and with shallower cracks.
# Stones sit in the ground: a dark rim of earth under each, one batch for a part of the land.
const PART=40.
static func feet(stage,on:bool):
	var home=stage.scenery.get_node_or_null("nature_feet")
	if home==null and on:
		home=Node3D.new()
		home.name="nature_feet"
		var parts={}
		var lay=func(at:Vector3,half:Vector2,turn:float,top:float):
			# only what stands out of the ground: a pebble that went under the slope has no shade
			var out=clampf((top-stage.map.height_at(Vector2(at.x,at.z)))/maxf(.03,minf(half.x,half.y)*.45),0.,1.)
			if minf(half.x,half.y)<.11 or out<.25 or absf(stage.map.height_at(Vector2(at.x,at.z))-at.y)>.25 or stage.map.bridge_at(Vector2(at.x,at.z),.6): return
			var cell=Vector2i((Vector2(at.x,at.z)/PART).floor())
			if not parts.has(cell): parts[cell]=[]
			var small=minf(half.x,half.y)
			parts[cell].append([Transform3D(Basis(Vector3.UP,turn),Vector3(at.x,stage.map.height_at(Vector2(at.x,at.z))+.035,at.z)),Color(half.x*.86,half.y*.86,.07+small*.42,.88*out)])
		for n in stage.scenery.get_children():
			if not n.has_meta("cut"): continue
			var title:String=n.get_meta("cut")[2]
			var solid=title.begins_with("stone") or title.begins_with("boulder")
			if not solid and not title.left(-1) in LOOSE: continue
			var mesh=shape(title)
			var box:AABB=mesh.get_aabb()
			for i in n.multimesh.instance_count:
				var xf:Transform3D=n.multimesh.get_instance_transform(i)
				var size=xf.basis.x.length()
				if size<.02: continue
				var turn=atan2(-xf.basis.x.z,xf.basis.x.x)
				if solid: lay.call(xf*(box.get_center()*Vector3(1,0,1)),Vector2(box.size.x,box.size.z)*.5*size*.92,turn,xf.origin.y+box.end.y*xf.basis.y.length())
				else: for q in mesh.get_meta("seats"): lay.call(xf*(q[0]*Vector3(1,0,1)),Vector2(q[1].x,q[1].z)*size,turn,xf.origin.y+maxf(q[1].y*2./1.15,maxf(q[1].x,q[1].z)*.55)*.80*size)
		var flat=PlaneMesh.new()
		flat.size=Vector2.ONE
		for cell in parts:
			var mm=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_custom_data=true
			mm.mesh=flat
			mm.instance_count=parts[cell].size()
			for i in parts[cell].size():
				mm.set_instance_transform(i,parts[cell][i][0])
				mm.set_instance_custom_data(i,parts[cell][i][1])
			var node=MultiMeshInstance3D.new()
			node.multimesh=mm
			node.material_override=foot()
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.extra_cull_margin=3.
			home.add_child(node)
		stage.scenery.add_child(home)
	if home: home.visible=on
static func foot()->ShaderMaterial:
	if not skins.has("FOOT"):
		skins.FOOT=ShaderMaterial.new()
		skins.FOOT.shader=preload("res://rts/nature/foot.gdshader")
		skins.FOOT.set_shader_parameter("field_map",preload("res://rts/nature/drift.png"))
		skins.FOOT.render_priority=-2
	return skins.FOOT
static func by_bridge(map,p:Vector2,room:float)->bool:
	for b in map.bridges: if absf((p-b.at).dot(b.dir))<b.long*.5+room and absf((p-b.at).dot(b.side))<b.half+room: return true
	return false
# Is this piece of rock masonry: does all of it lie by bridges? By any of them, not by one: a map that is alike from four sides is cut into
# squares of 56 m (chunks.gd), one square holds halves of two bridges, and the middle of such a piece is far from both.
static func of_bridges(map,mesh:Mesh)->bool:
	var box:AABB=mesh.get_aabb()
	var room=Rect2(box.position.x,box.position.z,box.size.x,box.size.z).grow(3.)
	if not map.bridges.any(func(b): return room.intersects(Rect2(b.at,Vector2.ZERO).grow(b.long*.5+b.half))): return false
	var p=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for many in [60,900]:          # a cliff is refused by the first look, the second makes sure
		for i in range(0,p.size(),maxi(1,p.size()/many)): if not by_bridge(map,Vector2(p[i].x,p[i].z),2.5): return false
	return true
static func bridges(stage,on:bool):
	if stage.scenery==null or stage.map.bridges.is_empty(): return
	if not stage.scenery.has_meta("masonry"):          # on the scene, not on the stage: a change of maps takes both away
		var list=[]
		for n in stage.pieces():
			if not n is MeshInstance3D or n.get_meta("skin","")!="rock": continue
			if of_bridges(stage.map,n.mesh): list.append(n)
		stage.scenery.set_meta("masonry",list)
		print("nature: pieces of bridges ",list.size()," of ",stage.map.bridges.size())
		skins.MASONRY=stage.solid.duplicate()               # anew for every map: the rock it comes from has other paint
		skins.MASONRY.set_shader_parameter("mossy",0.)
		skins.MASONRY.set_shader_parameter("worn",.42)
	for n in stage.scenery.get_meta("masonry"): n.material_override=skins.MASONRY if on else stage.solid
# Plants share one material: bark gets its grain, the yellow tops of the crowns are a little calmer beside the new grass.
static func wood(m,on:bool,country:="green"):
	if m==null: return
	if on: m.set_shader_parameter("coat",picture(country))
	m.set_shader_parameter("calm",1. if on and country=="green" else 0.)
# The picture of one country, held as long as its map is on the stage: a change of maps lets the old one go.
static var held={}
static func picture(country:String)->Texture:
	if not held.has(country): held={country:load(Looks.of(country,"picture"))}
	return held[country]
static var before={}          # what a colour was before the new look came, by name
static func paint(stage,on:bool):
	var Table=preload("res://rts/biomes.gd").table()
	for title in Looks.of(stage.biome,"ground",{}):
		var v=Looks.of(stage.biome,"ground")[title]
		if not on:
			v=Table[stage.biome].get("ground",{}).get(title,[.42,.36,.115] if title=="straw" else 1.)
		for m in [stage.ground,stage.skins.get("far_ground")]: if m: m.set_shader_parameter(title,Vector3(v[0],v[1],v[2]) if v is Array else v)
	var look=Looks.of(stage.biome,"stone",{})
	var nest=Looks.of(stage.biome,"nest",[.66,.67,.74])
	var all=[skin(),skin("BED"),skin("FLOOR"),stage.solid,stage.skins.get("far_rock")]
	for i in all.size():
		if all[i]==null: continue
		if i<3: all[i].set_shader_parameter("coat",picture(stage.biome))
		for title in look:
			if i>2 and title in ["rock","soil","beds"]: continue         # the cliffs bring their colour with them
			var v=look[title]
			all[i].set_shader_parameter(title,Vector3(v[0],v[1],v[2]) if v is Array else v)
		all[i].set_shader_parameter("nest",Vector3(nest[0],nest[1],nest[2]))
static func grass(stage,on:bool):
	if stage.scenery==null: return
	var home=stage.scenery.get_node_or_null("nature_grass")
	if home==null and on:
		home=preload("res://rts/nature/grass.gd").new().lay(stage)
		stage.scenery.add_child(home)
	if home: home.visible=on
static var skins={}
# kind: "" a stone, "BED" a nest, "FLOOR" pebbles that make room for the plates of a base.
static func skin(kind:="")->ShaderMaterial:
	if not skins.has(kind):
		var m=ShaderMaterial.new()
		m.shader=preload("res://rts/nature/stone.gdshader")
		if kind:
			m.shader=Shader.new()
			m.shader.code=preload("res://rts/nature/stone.gdshader").code.replace("shader_type spatial;","shader_type spatial;\n#define %s\n"%kind+("render_mode cull_disabled;\n" if kind=="BED" else ""))
		m.set_shader_parameter("stones",preload("res://rts/nature/stones.png"))
		skins[kind]=m
	return skins[kind]
static var shapes=null
static func shape(title:String)->ArrayMesh:
	if shapes==null: shapes=load("res://rts/nature/stones.res")
	return shapes.get_meta(title)
# The cut stones are known by the number of their corners: the baked scene keeps the shapes, not the names.
static var known={}
static var known_of=""
static func title_of(stage,mesh:Mesh)->String:
	if known_of!=stage.biome:        # every country has shapes of its own
		known_of=stage.biome
		known={}
	if known.is_empty(): for i in Shapes.STONES: known[Vector2i(stage.Biomes.stone(i).surface_get_array_len(0),stage.Biomes.stone(i).surface_get_array_index_len(0))]="stone%d"%i
	if not known.has("tufts"):
		known.tufts=true
		# the plain tufts of the first set give way to the live ones, one for one
		for q in [[stage.Biomes.Flora.model("tuft",0),"mid0"],[stage.Biomes.Flora.model("tuft",1),"mid1"],[stage.Biomes.tuft(false),"low0"],[stage.Biomes.tuft(true),"daisy0"],[stage.Biomes.reed(false),"reed0"],[stage.Biomes.reed(true),"sedge0"],[stage.Biomes.wood(stage.Biomes.DRY),"dead"],[stage.Biomes.wood(stage.Biomes.STUMP),"stump"]]:
			if stage.biome=="sand" and q[1] in ["dead","stump"]: continue
			known[Vector2i(q[0].surface_get_array_len(0),q[0].surface_get_array_index_len(0))]=q[1]
	if mesh==null or mesh.get_surface_count()!=1: return ""
	var Models=preload("res://rts/dressing/models.gd")
	for i in Models.BOULDERS: if Models.made.get(Models.land()+"boulder"+str(i))==mesh: return "boulder%d"%i
	for q in LOOSE: for i in LOOSE[q]: if Models.made.get(Models.land()+q+str(i))==mesh: return q+str(i)
	var title=known.get(Vector2i(mesh.surface_get_array_len(0),mesh.surface_get_array_index_len(0)),"")
	if title=="sedge0":          # green and dry reeds have as many corners: told apart by the paint
		var c:Color=mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR][0]
		if c.g>c.r: title="reed0"
	return title
const HEWN=["stone","boulder","scree","pebbles"]
static func hewn(title:String)->bool: return HEWN.any(func(q): return title.begins_with(q))
# What a thing of the scene wears while bases lay their floor (rts/undergrowth.gd): `leaf` for the plants, the stone with a floor for
# the stones. Asked again in every match on the same map, so it goes by the name of the thing.
static func under_floor(n:Node,leaf:Material)->Material:
	return skin("FLOOR") if n.has_meta("cut") and hewn(n.get_meta("cut")[2]) and n.multimesh.mesh!=n.get_meta("cut")[0] else leaf
static func stones(stage,on:bool):
	if stage.scenery==null: return
	Grass.land=stage.biome
	var changed=0
	var kinds={}
	# flat strips of old tracks (rts/dressing) were drawn for the smooth road: this one has ruts pressed into it
	var Models=preload("res://rts/dressing/models.gd")
	var strips=range(8).map(func(k): return Models.made.get(Models.land()+"tread"+str(k)))
	for n in stage.scenery.get_children():
		if not n is MultiMeshInstance3D: continue
		if n.multimesh.mesh!=null and n.multimesh.mesh in strips:
			n.visible=not on
			continue
		if not n.has_meta("cut"):
			var title=title_of(stage,n.multimesh.mesh)
			if title=="": continue
			n.set_meta("cut",[n.multimesh.mesh,n.material_override,title])
		var was=n.get_meta("cut")
		var tuft=not hewn(was[2])
		if was[2] in ["dead","stump"]: n.multimesh.mesh=Deadwood.model(was[2],stage.biome,was[0].get_aabb().end.y) if on else was[0]
		else: n.multimesh.mesh=(Grass.model(was[2].left(-1),int(was[2].right(1))) if tuft else shape(was[2])) if on else was[0]
		if not tuft: n.material_override=skin() if on else was[1]
		changed+=1
		kinds[was[2]]=kinds.get(was[2],0)+n.multimesh.instance_count
	feet(stage,on)
	if on and not stage.scenery.has_meta("nature_told"): print("nature: batches of stones ",changed," ",kinds)
	stage.scenery.set_meta("nature_told",true)
static func nests(stage,on:bool):
	var Ore=preload("res://deposit.gd")
	if Ore.grown!=on:
		Ore.grown=on
		Ore.looks.clear()
		if on:          # grown beforehand by bake.gd
			shape("stone0")
			for q in shapes.get_meta("ore"): Ore.looks[q]=shapes.get_meta("ore")[q].duplicate() if shapes.get_meta("ore")[q] is Array else shapes.get_meta("ore")[q]
	for d in stage.find_children("*","Node3D",true,false):
		if d.get_script()!=preload("res://deposit.gd") or d.rock==null: continue
		if not d.has_meta("cut"): d.set_meta("cut",[d.rock.mesh,d.rock.material_override])
		var was=d.get_meta("cut")
		var klass=d.klass if d.klass else "medium"
		d.rock.mesh=shape("nest_%s%d"%[klass,int(d.variant)%int(NESTS[klass].variants)]) if on else was[0]
		d.rock.material_override=skin("BED") if on else was[1]
		if on or d.has_meta("regrown"):
			d.regrow()
			d.set_meta("regrown",true)
