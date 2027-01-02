extends Node3D
# Stage for a piece of map. Modes: corner_hero, corner_game, close, kit, ore_stages, format_test, bench, movie.
const Biomes=preload("res://rts/biomes.gd")
const PITCH=-35.
const YAW=35.
var cam=Camera3D.new()
var sun=DirectionalLight3D.new()
var mode="corner_hero"
var biome="green"
var map:LandMap
var rng=RandomNumberGenerator.new()
var units=[]
var ore
var works=[]
var water=ShaderMaterial.new()
var leaf=ShaderMaterial.new()
var ground=ShaderMaterial.new()
var solid=ShaderMaterial.new()
var batches={}
var frame=0
var timer
var started=Time.get_ticks_msec()

func view(pos,sz,pitch=PITCH,yaw=YAW):
	cam.size=sz
	cam.rotation_degrees=Vector3(pitch,yaw,0)
	var d=maxf(26.,sz*1.25)
	cam.position=pos+cam.basis.z*d
	cam.near=.5
	cam.far=d+sz*1.6+18.
	sun.directional_shadow_max_distance=cam.far

func setup():
	add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	sun.rotation_degrees=Vector3(-50,-24,0)
	sun.shadow_enabled=true
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias=.06
	sun.shadow_normal_bias=1.2
	add_child(sun)
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0.07,0.08,0.09)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.glow_enabled=true
	env.glow_intensity=0.7
	env.glow_strength=1.0
	env.glow_bloom=0.0
	env.glow_hdr_threshold=1.0
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_SCREEN
	for i in 5: env.set_glow_level(i,[0.,1.,1.,.6,0.][i])
	cam.environment=env
	Biomes.light(self,"green")
	solid.shader=preload("res://rock.gdshader")
	leaf.shader=Biomes.Flora.shader()
	ground.shader=preload("res://land.gdshader")
	water.shader=preload("res://river.gdshader")

var scenery:Node3D        # everything generated for a big map, saved to disk as one scene
var apron:Node3D          # the part of it beyond the rim
var beyond=false
var skins={}              # name -> material, a saved scene keeps only the names
func parent_for()->Node: return apron if beyond else (scenery if scenery else self)
func dress(node,mat):
	var title="rock" if mat==solid else ("leaf" if mat==leaf else ("ground" if mat==ground else "water"))
	if beyond: title="far_"+title
	if scenery: node.set_meta("skin",title)
	node.material_override=skins[title] if beyond else mat

func show_mesh(mesh,mat,shadow:=true):
	if mode=="audit26": return
	if map and map.rotational and mesh.get_aabb().get_longest_axis_size()>64.:
		for piece in preload("res://chunks.gd").split(mesh,map): draw_piece(piece,mat,shadow)
		return
	return draw_piece(mesh,mat,shadow)

func draw_piece(mesh,mat,shadow):
	var n=MeshInstance3D.new()
	n.mesh=mesh
	dress(n,mat)
	if not shadow: n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_for().add_child(n)
	return n

func region_of(xf:Transform3D)->Vector2i: return Vector2i(((Vector2(xf.origin.x,xf.origin.z)-map.org)/preload("res://chunks.gd").side_of(map)).floor())
func put(mesh,xf:Transform3D,mat=null,tint:=Color.WHITE):
	var region=Vector2i.ZERO
	if map and map.rotational: region=region_of(xf)
	if not batches.has(region): batches[region]={}
	var batch=batches[region]
	if not batch.has(mesh): batch[mesh]=[mat if mat else solid,[]]
	batch[mesh][1].append([xf,tint,-1])
func put_tree(mesh,xf:Transform3D,blocked:float):
	put(mesh,xf,leaf,tint())
	var region=region_of(xf)
	batches[region][mesh][1][-1][2]=map.trees.size()
	map.trees.append([xf.origin.x,xf.origin.z,blocked,"",-1,pines.find(mesh) if mesh in pines else 10+woods.find(mesh)])
# Any machine drives over a bush: they are counted apart, [x, z, radius, name of the MultiMesh, number in it].
func put_bush(mesh,xf:Transform3D):
	put(mesh,xf,leaf,tint())
	batches[region_of(xf)][mesh][1][-1][2]=-2-map.bushes.size()
	map.bushes.append([xf.origin.x,xf.origin.z,.85*xf.basis.x.length(),"",-1])
var flushed=0
func flush():
	for region in batches.values(): flush_region(region)
	batches.clear()

func flush_region(region):
	for mesh in region:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=mesh
		var arr=region[mesh][1]
		mm.instance_count=arr.size()
		for i in arr.size():
			mm.set_instance_transform(i,arr[i][0])
			mm.set_instance_color(i,arr[i][1])
		var node=MultiMeshInstance3D.new()
		if scenery:
			flushed+=1
			node.name="plants_%d"%flushed
			for i in arr.size():
				if arr[i][2]==-1: continue
				var one=map.trees[arr[i][2]] if arr[i][2]>=0 else map.bushes[-2-arr[i][2]]
				one[3]=String(node.name)
				one[4]=i
		node.multimesh=mm
		dress(node,region[mesh][0])
		# blades and pebbles: their shadows cost a second pass and are hardly seen
		if scenery and mesh.get_meta("small",false): 
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end=190.     # a couple of pixels from that far
		parent_for().add_child(node)
func spot(p:Vector2,size:float,yaw:float)->Transform3D:
	return Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size),place(p))
func place(p:Vector2)->Vector3: return Vector3(p.x,map.height_at(p),p.y)
func tint(v:=.05)->Color:
	var k=rng.randf_range(1.-v,1.+v)
	return Color(k*rng.randf_range(.97,1.03),k,k*rng.randf_range(.95,1.04))

var pines=[]
var woods=[]
var stones=[]
func meshes():
	for list in [pines,woods,stones]: list.clear()
	for i in Biomes.PINES: pines.append(Biomes.pine(i))
	for i in Biomes.BUSH+Biomes.BUSHES: woods.append(Biomes.wood(i))
	for i in Shapes.STONES: stones.append(Biomes.stone(i))

# Room for a plant: level ground, away from roads, water, rock and everything already placed.
func roomy(p:Vector2,r:float)->bool:
	if map.rotational and r>=.8 and map.near_ore(p,r*.5): return false
	if map.sample(map.dirt,p)<r+.5 or map.bridge_at(p,r+1.) or map.ford_at(p,r+.6): return false
	var h=map.height_at(p)
	for i in 8:
		var q=p+Vector2.from_angle(i*TAU/8)*r
		if absf(map.height_at(q)-h)>.12 or map.solid[map.nearest(q)]>0: return false
	return map.solid[map.nearest(p)]==0 and (map.sample(map.wet,p)>1.4 or h>3.)

func populate():
	settle()
	greenery()
	garrison()
func settle():
	for q in map.data.buildings:
		var p=map.pt(q.at)
		var obj=load("res://"+q.type+".tscn").instantiate()
		add_child(obj)
		obj.position=place(p)
		obj.rotation_degrees.y=q.get("yaw",0.)
		obj.set_color(int(q.get("team",1)))
		if obj.has_method("set_working"): obj.set_working(true)
		obj.clock=4.1
		obj.advance(1.)
		works.append(obj)
		if map.rotational:
			var n=3 if q.type=="hq" else 2
			for x in n:
				for z in n:
					var at=p+(Vector2(x,z)-Vector2.ONE*((n-1)*.5))*4.
					for dx in [-1.95,0.,1.95]:
						for dz in [-1.95,0.,1.95]:
							var qpos=at+Vector2(dx,dz)
							if absf(map.height_at(qpos)-map.height_at(p))>.001 or map.solid[map.nearest(qpos)] in [1,2,4]: push_error("blocked building "+str(qpos))
					map.occupy(at,2.75,3,.5 if q.get("shade",true) else 1.)       # houses of the first demos, not put up in a match: no shade
			continue
		for c in [Vector2(-2.2,-2.2),Vector2(2.2,-2.2),Vector2(-2.2,2.2),Vector2(2.2,2.2),Vector2.ZERO]: map.occupy(p+c,2.6,3,.5)
	for q in map.data.ores:
		var p=map.pt(q.at)
		var d=preload("res://deposit.gd").new()
		if q.has("class"): d.of_class(q["class"])
		else: d.diameter=q.diameter
		d.variant=int(q.variant)
		if not d.klass: d.endless=q.get("endless",false)
		add_child(d)
		d.position=place(p)
		map.add_ore(p,d.diameter*.53,d)
		if not ore: ore=d
func greenery():
	for q in map.data.stones: map.stone_at(map.pt(q),q[2],int(q[3]))
	for f in map.data.forests:
		var c=map.pt(f.at)
		var got=[]
		for i in int(f.count)*9:
			if got.size()>=f.count: break
			var p=c+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*f.radius*4.
			var leafy=rng.randf()<f.get("leafy",0.)
			var big=got.size()<f.count*.6
			var gap=2.5 if leafy else (2.1 if big else 1.5)
			if not roomy(p,1.2): continue
			var ok=true
			for g in got: ok=ok and p.distance_to(g)>gap
			if not ok: continue
			got.append(p)
			if leafy: put(woods[rng.randi()%Biomes.LEAFY],spot(p,rng.randf_range(.8,1.05),rng.randf()*TAU),leaf,tint())
			else: put(pines[[0,2,1,0,2][rng.randi()%5] if big else [1,3][rng.randi()%2]],spot(p,rng.randf_range(.86,1.12),rng.randf()*TAU),leaf,tint())
		for g in got: map.occupy(g,1.35,2,.55,.5)
		for i in int(f.count)/3:
			var p=c+Vector2.from_angle(rng.randf()*TAU)*f.radius*4.*rng.randf_range(.7,1.2)
			if roomy(p,.8):
				put(woods[Biomes.BUSH+rng.randi()%Biomes.BUSHES],spot(p,rng.randf_range(.75,1.1),rng.randf()*TAU),leaf,tint())
				map.occupy(p,.8,2,.6,.6)
	if map.rotational:
		groups()
		belts()
		thicket()
	var flower=Biomes.tuft(true)
	var grass=Biomes.tuft(false)
	for m in [flower,grass]: m.set_meta("small",true)
	var span=Vector2(map.gx,map.gz)*LandMap.STEP
	for i in int(map.data.flowers)*4:
		var c=map.org+Vector2(rng.randf(),rng.randf())*span
		if not roomy(c,1.): continue
		for j in rng.randi_range(4,8):
			var p=c+Vector2(rng.randfn(),rng.randfn())*.6
			if roomy(p,.3): put(flower if i%2==0 and j%3<2 else grass,spot(p,rng.randf_range(.75,1.15),rng.randf()*TAU),leaf,tint())
	for q in map.stones:
		# grass hugs the stones that stand on land
		if q[1]>-.2 and q[3]>.6:
			for j in 4:
				var a=rng.randf()*TAU
				var p=Vector2(q[0],q[2])+Vector2.from_angle(a)*q[3]*rng.randf_range(.95,1.2)
				if map.sample(map.dirt,p)>.5 and map.sample(map.wet,p)>1.3 and absf(map.ground(p)-q[1])<.2: put(grass,Transform3D(Basis(Vector3.UP,rng.randf()*TAU),Vector3(p.x,map.ground(p),p.y)),leaf,tint())
	for q in map.stones: put(stones[q[4]],Transform3D(Basis(Vector3.UP,q[5]).scaled(Vector3.ONE*q[3]),Vector3(q[0],q[1],q[2])),null,tint(.04))
func garrison():
	for q in map.data.tanks:
		var t=add_tank([q.hull,q.gun],"purple" if q.get("team",1)==3 else "green")
		t.position=place(map.pt(q.at))
		t.rotation_degrees.y=q.yaw
func add_tank(kit:Array,color:="green")->Tank:
	var t=Tank.new()
	add_child(t)
	t.setup(kit[0],kit[1],color)
	units.append(t)
	return t

# A big map is generated once, then read from cache. Any change of the map file or of the code below makes a new one.
const SOURCES=["land_map.gd","shapes.gd","main.gd","chunks.gd","apron.gd","ore_classes.json","ore_forms.gd","rts/biomes.gd","rts/biome_plants.gd","rts/biomes.json","rts/flora/flora.gd","rts/flora/sheaf.gd"]
var stamp=""               # of the map on the stage: whatever is baked from it keeps this name
var map_file=""
# The same on every copy of the project, whatever git did to the line ends.
const MapCache=preload("res://rts/map_cache.gd")
static func print_of(file:String)->String:
	if file.ends_with(".gd") and MapCache.Build.friend(): return FileAccess.get_md5(file+"c")
	var s:=FileAccess.get_file_as_string(file).replace("\r","").md5_text()
	return str(same_prints().get(s,s))
# An edit that only makes the code faster gives the same maps: here stands the print of the new text -> that of the text they
# were baked with. Written by tools/same_maps.py, after check_relief has found no difference. Any other edit makes new maps by itself.
static var same_=null
static func same_prints()->Dictionary:
	if same_==null:
		var q=JSON.parse_string(FileAccess.get_file_as_string("res://rts/same_prints.json")) if FileAccess.file_exists("res://rts/same_prints.json") else null
		same_=q if q is Dictionary else {}
	return same_
func stage(file:String):
	# a file in maps/ may be only the header of a land kept elsewhere
	var head=JSON.parse_string(FileAccess.get_file_as_string(file))
	if head.has("land"): file=head.land
	map_file=file
	Biomes.dress(self,str(head.get("biome","green")))
	var big=FileAccess.get_file_as_string(file).contains('"rotation"')
	stamp=print_of(file)
	for q in SOURCES: stamp+=print_of("res://"+q)
	stamp=stamp.md5_text()
	var box=MapCache.box(file,stamp)
	if big and restore(file,box,stamp): return
	map=preload("res://traffic27.gd").new(file)
	map.skin=ground
	rng.seed=map.rng.seed+3
	meshes()
	if big:
		scenery=Node3D.new()
		apron=Node3D.new()
		scenery.add_child(apron)
		add_child(scenery)
		far_skins()
	var rock=Shapes.begin()
	map.cliffs(rock)
	map.banks(rock)
	var brick=Shapes.begin()
	map.masonry(brick)
	map.ford_stones(rock)
	populate()
	map.even_out()
	map.build()
	map.border(rock)
	show_mesh(rock.commit(),solid)
	if map.bridges: show_mesh(brick.commit(),solid)
	for k in ["low","ramp","top","peak","turf"]:
		if map.sheets.get(k): show_mesh(map.sheets[k],ground,k!="low")
	if map.sheets.get("water"): show_mesh(map.sheets.water,water,false)
	flush()
	if not big: return
	beyond=true
	preload("res://apron.gd").new().build(self)
	flush()
	beyond=false
	if mode!="audit26": preserve(box,stamp)

func far_skins():
	skins={"rock":solid,"leaf":leaf,"ground":ground,"water":water}
	var half=Vector2(map.gx-1,map.gz-1)*LandMap.STEP*.5
	for k in ["rock","leaf","ground","water"]:
		var m=ShaderMaterial.new()
		m.shader=Shader.new()
		m.shader.code=skins[k].shader.code.replace("shader_type spatial;","shader_type spatial;\n#define HAZE")
		Biomes.paint_skin(m,k,biome)
		m.set_shader_parameter("haze",Biomes.table()[biome].sky)
		m.set_shader_parameter("haze_box",Vector4(map.org.x+half.x,map.org.y+half.y,half.x,half.y))
		skins["far_"+k]=m

func pieces()->Array: return scenery.get_children().filter(func(n): return n!=apron)+apron.get_children()
# Without a picture the engine keeps no meshes: such a run saves and reads only the numbers (.dat), the scene (.scn)
# comes from runs with a window. Written aside and renamed, so two runs at once never leave a torn file.
func preserve(box,stamp):
	MapCache.ready(box)
	store(box+".dat",{"stamp":stamp,"map":map.memory(),"planted":planted})
	if DisplayServer.get_name()=="headless": return
	apron.name="apron"
	apron.owner=scenery
	for n in pieces():
		n.owner=scenery
		n.material_override=null
	var pack=PackedScene.new()
	pack.pack(scenery)
	var aside=box+".%d.scn"%OS.get_process_id()
	var err=ResourceSaver.save(pack,aside)
	for n in pieces(): n.material_override=skins[n.get_meta("skin")]
	if err: return
	MapCache.settle(aside,box+".scn")
	# the stamp goes last: a half-written copy never counts
	var f=FileAccess.open(box+".key",FileAccess.WRITE)
	f.store_string(stamp)
static func store(file:String,what):
	var aside=file+".%d"%OS.get_process_id()
	var f=FileAccess.open(aside,FileAccess.WRITE)
	f.store_var(what)
	f.close()
	MapCache.settle(aside,file)
func restore(file,box,stamp)->bool:
	var blind=DisplayServer.get_name()=="headless"
	if not blind and (not FileAccess.file_exists(box+".key") or FileAccess.get_file_as_string(box+".key")!=stamp): return false
	var f=FileAccess.open(box+".dat",FileAccess.READ)
	if f==null: return false
	var saved=f.get_var()
	if not saved is Dictionary or saved.get("stamp","")!=stamp: return false
	var pack=null if blind else ResourceLoader.load(box+".scn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	if pack==null and not blind: return false
	map=preload("res://traffic27.gd").new(file,saved.map)
	map.skin=ground
	planted=saved.planted
	settle()
	garrison()
	far_skins()
	if blind:
		scenery=Node3D.new()
		apron=Node3D.new()
		apron.name="apron"
		scenery.add_child(apron)
	else:
		scenery=pack.instantiate()
		apron=scenery.get_node("apron")
		for n in pieces(): n.material_override=skins[n.get_meta("skin")]
	add_child(scenery)
	MapCache.used(box)
	print("from cache")
	return true

# Everything of this map goes away, the camera and the light stay: another one may be staged after that.
func strip():
	for n in get_children():
		if n!=cam and n!=sun and n!=veil:
			remove_child(n)
			n.free()
	for list in [units,works,workers,planted,pines,woods,stones]: list.clear()
	for table in [batches,skins,pending_steps]: table.clear()
	map=null
	ore=null
	scenery=null
	apron=null
	effects=null
	flushed=0
	for m in [ground,leaf,solid,water]:
		for q in RenderingServer.get_shader_parameter_list(m.shader.get_rid()): m.set_shader_parameter(q.name,null)

var effects
var workers=[]
func add_worker(kind:String,mass_kg:float):
	var worker=preload("res://vfx/worker.gd").new()
	add_child(worker)
	worker.setup(kind,mass_kg)
	workers.append(worker)
	worker.tree_exiting.connect(func(): workers.erase(worker),CONNECT_ONE_SHOT)
	return worker

var pending_steps={}
func surface_step(dt):
	for worker in workers:
		if worker.visible and not worker.has_meta("wreck"): worker.step(effects,dt)
	for i in units.size():
		var unit=units[i]
		if unit.has_meta("wreck"): continue
		var step=dt
		if map.rotational and units.size()>10:
			# Keep continuous trails at the same spacing. Batch distant poses.
			step+=pending_steps.get(unit,0.)
			if (frame+i)%6 and step<.095 and not cam.is_position_in_frustum(unit.position+Vector3.UP):
				pending_steps[unit]=step
				continue
			pending_steps.erase(unit)
		effects.tank(unit,step)
	effects.finish(dt)

var veil:CanvasLayer
func curtain():
	veil=CanvasLayer.new()
	veil.layer=20
	var back=ColorRect.new()
	back.color=Color("223038")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	var text=Label.new()
	text.text="Собираю карту"
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size",44)
	text.add_theme_color_override("font_color",Color("e8e4d6"))
	veil.add_child(back)
	veil.add_child(text)
	add_child(veil)
	# two drawn frames, so the words are on the screen before the long work starts
	for i in 2: await RenderingServer.frame_post_draw
	if mode=="flytest": shot("res://_work/fly_wait.png")
var director
func _ready():
	var args=OS.get_cmdline_user_args()
	if args: mode=args[0]
	setup()
	if mode=="classes":
		classes_row()
		return
	if mode in ["kit","ore_stages"]:
		meshes()
		gallery()
		return
	var file="res://map_test.json" if mode=="format_test" else "res://map.json"
	if mode.ends_with("26") or mode in ["fly","flytest"]: file="res://map_duel.json"
	if mode in ["fly","flytest"]: await curtain()
	if mode in ["fly","flytest"] and args.size()>1 and args[1]!="":
		file="res://"+args[1].get_file().get_basename()+".json"
		if not FileAccess.file_exists(file):
			push_warning("no such map: "+file)
			file="res://map.json"
	stage(file)
	if mode=="fly" and map.rotational: await preload("res://auto/battle.gd").warm(self)
	if mode.ends_with("27"):
		var run=load("res://demo27.gd").new()
		add_child(run)
		run.start(self)
		return
	print("stage ms ",Time.get_ticks_msec()-started," since launch ",Time.get_ticks_msec())
	if mode.ends_with("26"):
		print("built ms ",Time.get_ticks_msec()-started)
		if mode!="audit26": effects=preload("res://vfx/movement.gd").new(self)
		var run=load("res://duel_run.gd").new()
		add_child(run)
		run.start(self)
		return
	if mode in ["fly","flytest","movie","test25","film25","round25","workers25","check25"]:
		effects=preload("res://vfx/movement.gd").new(self)
	if mode in ["test25","film25","round25","workers25","check25"]:
		director=load("res://vfx/director.gd").new(self,args)
		return
	if mode in ["fly","flytest"]:
		var fly=load("res://fly.gd").new()
		add_child(fly)
		fly.start(self,file,mode=="flytest")
		veil.queue_free()
		if mode=="flytest":
			if get_tree().has_meta("flytest_again"):
				print("PASS R starts again")
				for i in 10: await get_tree().process_frame
				print("now Esc")
				var e=InputEventKey.new()
				e.physical_keycode=KEY_ESCAPE
				e.pressed=true
				Input.parse_input_event(e)
				for i in 30: await get_tree().process_frame
				print("FAIL Esc does not quit")
			else:
				var t=load("res://flytest.gd").new()
				add_child(t)
				t.run(fly)
		return
	print("built in ",Time.get_ticks_msec()-started," ms")
	hero()
	if mode in ["bench","corner_game"]: view(Vector3(-5,2,-1.5),24,PITCH,YAW)
	if mode=="format_test": view(Vector3(4,1,-2),52,-42,YAW)
	if mode=="close": close_view(0)
	if mode=="look": view(Vector3(float(args[1]),float(args[2]),float(args[3])),float(args[4]),float(args[5]) if args.size()>5 else PITCH,float(args[6]) if args.size()>6 else YAW)
	if mode=="look_ford":
		view(map_point(map.fords[0].at),13.)
		stand(units[0],map.fords[0].at+map.fords[0].side*1.5,map.fords[0].dir)
		stand(units[1],map.fords[0].at+map.fords[0].dir*(map.fords[0].shore+1.)-map.fords[0].side*1.5,-map.fords[0].dir)
	if mode=="bench" or mode=="format_test": check_fords()
	if mode=="bench": validate()
func map_point(p:Vector2)->Vector3: return Vector3(p.x,0,p.y)
func check_fords():
	for f in map.fords:
		var deepest=0.
		var steep=0.
		var kinds={}
		var shut=0
		var tall=0.
		for i in range(int(-f.reach*10),int(f.reach*10)):
			for w in [-f.half+.3,-1.2,0.,1.2,f.half-.3]:
				var p=f.at+f.dir*i*.1+f.side*w
				var h=map.height_at(p)
				deepest=maxf(deepest,LandMap.WATER-h)
				steep=maxf(steep,absf(map.height_at(p+f.dir*.25)-map.height_at(p-f.dir*.25))/.5)
				var k=map.surface_at(p)
				kinds[k]=kinds.get(k,0)+1
				if map.solid[map.nearest(p)]>0: shut+=1
		var open=0
		var wet_open=0
		for z in map.cells.y: for x in map.cells.x:
			var c=Vector2i(x,z)+Vector2i(map.org/4.)
			var p=(Vector2(c)+Vector2(.5,.5))*4.
			if not map.passable(c): continue
			if map.ford_at(p): open+=1
			elif map.surface_at(p)=="water": wet_open+=1
		print("ford at ",f.at.snappedf(.1),": depth ",snappedf(deepest,.01)," m, steepest ",snappedf(rad_to_deg(atan(steep)),.1)," deg, surfaces ",kinds,", blocked points ",shut,", open cells in the lane ",open,", open cells in deep water ",wet_open)
func hero(): view(Vector3(-3.2,2,-1.8),31,PITCH,YAW)

func gallery():
	var bed=PlaneMesh.new()
	bed.size=Vector2(160,160)
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color("97958a")
	show_mesh(bed,mat)
	var stages=mode=="ore_stages"
	if stages:
		var st=Shapes.begin()
		for v in [Vector3(-80,.01,-80),Vector3(80,.01,-80),Vector3(80,.01,80),Vector3(-80,.01,-80),Vector3(80,.01,80),Vector3(-80,.01,80)]:
			st.set_color(Color(1,1,1))
			st.set_uv(Vector2(99,99))
			st.set_uv2(Vector2(99,1))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
		show_mesh(st.commit(),ground)
	var spots=PackedVector4Array()
	var state=PackedVector2Array()
	view(Vector3(0,1.85,0),40,-36,0)
	for i in (40 if stages else 35):
		var col=i%8
		var row=floori(i/8.)
		var p=Vector3((col-3.5)*8.6,0,(row-2)*13.2)
		if stages or i>=27:
			var k=col if stages else i-27
			var gem=preload("res://deposit.gd").new()
			gem.variant=k
			gem.diameter=[3.,3.2,3.4,4.2,4.4,4.6,5.3,5.6][k]
			spots.append(Vector4(p.x,p.z,gem.diameter*.53,0))
			state.append(Vector2(0,1) if row==4 else Vector2(1,0))
			if stages and row==4:   # worked out: only the spot is left
				gem.free()
				continue
			add_child(gem)
			gem.position=p
			gem.set_amount(1-row*.25 if stages else 1.)
		elif i<4: put(pines[i],Transform3D(Basis().scaled(Vector3.ONE*.95),p),leaf)
		elif i<16: put(woods[i-4],Transform3D(Basis().scaled(Vector3.ONE*(1.05 if i<12 else 1.7)),p),leaf)
		elif i<24: put(stones[i-16],Transform3D(Basis().scaled(Vector3.ONE*1.9),p))
		else:
			for j in i-21:
				var q=[[0,0,2.1],[2.2,.9,1.1],[-1.9,1.2,.9],[.6,2.2,.7],[-.6,-1.7,1.5]][j]
				put(stones[[[0,7,2,4,1],[3,1,5,0,2],[6,2,4,1,7]][i-24][j]],Transform3D(Basis(Vector3.UP,j*1.9).scaled(Vector3.ONE*q[2]),p+Vector3(q[0],0,q[1])))
	if stages:
		ground.set_shader_parameter("spots",spots)
		ground.set_shader_parameter("spot_state",state)
		ground.set_shader_parameter("spot_count",40)
	flush()

# All ore classes side by side with a tank; the back row shows another form of each.
func classes_row():
	meshes()
	var st=Shapes.begin()
	for v in [Vector3(-90,0,-60),Vector3(90,0,-60),Vector3(90,0,60),Vector3(-90,0,-60),Vector3(90,0,60),Vector3(-90,0,60)]:
		st.set_color(Color(1,1,0))
		st.set_uv(Vector2(99,99))
		st.set_uv2(Vector2(99,1))
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	show_mesh(st.commit(),ground)
	var spots=PackedVector4Array()
	var state=PackedVector2Array()
	var names=["tiny","small","medium","large","huge","endless"]
	var xs=[-31.5,-26.5,-19.,-8.5,5.,22.5]
	for row in 2:
		for i in 6:
			if row==1 and i==5: continue
			var d=preload("res://deposit.gd").new()
			d.of_class(names[i])
			d.variant=row
			add_child(d)
			d.position=Vector3(xs[i],0,[8.,-13.][row])
			if OS.get_cmdline_user_args().size()>1 and OS.get_cmdline_user_args()[1]=="half": d.set_amount(.5)
			spots.append(Vector4(d.position.x,d.position.z,d.diameter*.53,0))
			state.append(Vector2(1,0))
	spots.resize(96)
	state.resize(96)
	ground.set_shader_parameter("spots",spots)
	ground.set_shader_parameter("spot_state",state)
	ground.set_shader_parameter("spot_count",11)
	var t=add_tank(["mammoth","thunder"])
	t.position=Vector3(-36.5,0,8)
	t.rotation_degrees.y=200.
	view(Vector3(-4.5,2.5,-.5),41.,-35.,0.)
	cam.environment.background_color=Color("9db7c9")
func close_view(i):
	var o=ore.position
	var c=[[Vector3(10,1.5,4),11],[Vector3(-6,0,21.4),14],[Vector3(-6,1,7),15],[Vector3(20,-.5,27.5),14],[o+Vector3.UP*1.5,9],[Vector3(-7,0,29.5),10]][i]
	view(c[0],c[1])

func belt(tank,s):
	tank.belt_phase=Vector2.ZERO
	tank.roll_belt(Vector2.ONE*s)

# Puts a tank on the ground at p, heading dir. Pitch and roll come from four contact points.
func stand(tank,p:Vector2,dir:Vector2):
	var side=Vector2(-dir.y,dir.x)
	var half_length=1.05 if tank is Tank else tank.reach*.70
	var half_width=.75 if tank is Tank else tank.arm
	var f=dir*half_length
	var w=side*half_width
	var a=(map.height_at(p+f+w)+map.height_at(p+f-w))*.5
	var b=(map.height_at(p-f+w)+map.height_at(p-f-w))*.5
	var l=(map.height_at(p+f-w)+map.height_at(p-f-w))*.5
	var r=(map.height_at(p+f+w)+map.height_at(p-f+w))*.5
	var ahead=Vector3(f.x*2.,a-b,f.y*2.).normalized()
	var right=Vector3(w.x*2.,r-l,w.y*2.).normalized()
	var up=right.cross(ahead).normalized()
	tank.basis=Basis(ahead.cross(up).normalized(),up,-ahead)
	var y=((a+b)*.5+map.height_at(p))*.5
	tank.position=Vector3(p.x,y+.01,p.y)
func walk(line:PackedVector2Array,s:float)->Array:
	var i=clampi(int(s/.8),0,line.size()-2)
	var p=line[i].lerp(line[i+1],s/.8-i)
	var a=line[clampi(i-1,0,line.size()-1)].lerp(line[i],s/.8-i)
	var b=line[i+1].lerp(line[mini(i+2,line.size()-1)],s/.8-i)
	return [p,(b-a).normalized()]
func along(z:float)->float:   # walked length of the road where it passes row z
	var line=map.roads[0].line
	for i in line.size()-1:
		if (line[i].y-z)*(line[i+1].y-z)<=0: return (i+(z-line[i].y)/(line[i+1].y-line[i].y))*.8
	return 0.
func drive(i,s):
	var q=walk(map.roads[0].line,s)
	stand(units[i],q[0],q[1])
	belt(units[i],s)

func validate():
	var tops=[]
	for k in ["low","ramp","top"]:
		if map.sheets[k]: tops.append(map.sheets[k].generate_triangle_mesh())
	var deck=null
	if map.deck_faces:
		deck=TriangleMesh.new()
		deck.create_from_faces(map.deck_faces)
		tops.append(deck)
	var worst=0.
	var sum=0.
	var where=[]
	var misses=0
	var kinds={}
	var line=map.roads[0].line
	for j in 400:
		var p=map.org+Vector2(rng.randf(),rng.randf())*Vector2(map.gx-1,map.gz-1)*LandMap.STEP
		if j>=200: p=walk(line,rng.randf_range(along(37.),along(-26.)))[0]+Vector2(rng.randf_range(-1.2,1.2),rng.randf_range(-1.2,1.2))
		var y=-INF
		for m in tops:
			var hit=m.intersect_ray(Vector3(p.x,20,p.y),Vector3.DOWN)
			if hit: y=maxf(y,hit.position.y)
		if y==-INF:
			misses+=1
			continue
		var k=map.surface_at(p)
		kinds[k]=kinds.get(k,0)+1
		var e=absf(y-map.height_at(p))
		if e>worst: where=[p,k]
		worst=maxf(worst,e)
		sum+=e
	print("400 points: worst ",snappedf(worst,.0001)," m at ",where,", mean ",snappedf(sum/400.,.00001)," m, misses ",misses,", surfaces ",kinds)
	var blocked={}
	var steep=0.
	for s in range(int(along(37.)),int(along(-26.))):
		var q=walk(line,s)
		var c=Vector2i((q[0]/4.).floor())
		if not map.passable(c): blocked[c]=map.surface_at(q[0])
		steep=maxf(steep,absf(map.height_at(q[0]+q[1]*.5)-map.height_at(q[0]-q[1]*.5)))
	print("route cells blocked ",blocked,", steepest ",snappedf(rad_to_deg(atan(steep)),.1)," deg")
	# gap between the belts and the ground along the whole drive: bridge road, then ford road
	for n in mini(2,map.roads.size()):
		var path=map.roads[n].line
		var from=along(33.) if n==0 else 12.
		var to=along(-17.5) if n==0 else path.size()*.8-12.
		var gap=[0.,0.]
		var jump=0.
		var old=null
		for j in range(int(from*10),int(to*10)):
			var q=walk(path,j*.1)
			var t=units[0]
			stand(t,q[0],q[1])
			if old!=null: jump=maxf(jump,absf(t.position.y-old))
			old=t.position.y
			for side in [-.75,.75]:
				for e in 9:
					var v=t.transform*Vector3(side,0,-1.2+e*.3)
					var g=v.y-map.height_at(Vector2(v.x,v.z))
					gap=[minf(gap[0],g),maxf(gap[1],g)]
		print("belts, road ",n,": deepest ",snappedf(gap[0],.001)," m, highest ",snappedf(gap[1],.001)," m, largest height change per 10 cm ",snappedf(jump,.001)," m")
	units[0].position=place(map.pt(map.data.tanks[0].at))
	units[0].rotation_degrees=Vector3(0,map.data.tanks[0].yaw,0)
	var rows=[]
	for z in map.cells.y:
		var row=""
		for x in map.cells.x: row+="." if map.passable(Vector2i(x,z)+Vector2i(map.org/4.)) else "#"
		rows.append(row)
	print("\n".join(rows))

# 30 s: overview, river, tank up the ramp, tank over the bridge, ore runs out, the rock crumbles, clear ground.
var shots=[0.,4.5,9.5,16.,21.5,30.]
func ease_in(a,b,t): return smoothstep(0.,1.,clampf((t-a)/(b-a),0.,1.))
# Cells around the deposit before and after it runs out.
func check_ore():
	var p=map.pt(map.data.ores[0].at)
	var report=func(title):
		var shut=0
		var home=Vector2i((p/4.).floor())
		for z in range(-2,3):
			for x in range(-2,3): shut+=int(not map.passable(home+Vector2i(x,z)))
		print(title,": home cell passable ",map.passable(home),", closed cells in 5x5 ",shut,", surface ",map.surface_at(p),", ore nodes ",map.solid.count(4),", spots ",map.ores.map(func(o): return [snappedf(o.shade,.01),snappedf(o.bare,.01)]))
	var got=[0]
	ore.depleted.connect(func(): got[0]+=1)
	report.call("ore full")
	ore.set_amount(.01)
	report.call("ore 1%")
	ore.set_amount(0.)
	for i in 60: ore._process(1./60.)
	report.call("crumbling 1.0 s")
	for i in 60: if ore.is_processing(): ore._process(1./60.)
	report.call("gone, depleted sent %d" % got[0])
	for i in 60: map.tick(.21)
	report.call("12.6 s later")
	for i in 60: map.tick(.21)
	report.call("25.2 s later")
	var eternal=preload("res://deposit.gd").new()
	eternal.endless=true
	add_child(eternal)
	eternal.set_amount(0.)
	print("endless: crystals visible ",eternal.gems.filter(func(g): return g.visible).size()," of ",eternal.gems.size(),", dying ",eternal.dying>=0.,", extract ",eternal.extract())
func movie(t):
	if t<shots[1]:
		works[1].clock=3.1+t*.42   # the overview shows the separator charged
		var k=ease_in(.8,4.6,t)
		view(Vector3(-3.2,2,-1.8).lerp(Vector3(-4,2,-.5),k),lerpf(31.,26.,k))
	elif t<shots[2]:
		var k=ease_in(shots[1]-.6,shots[2]+.6,t)
		view(Vector3(-25,0,12.5).lerp(Vector3(18,0,26.5),k),16.5)
	elif t<shots[3]:
		var k=clampf((t-shots[2])/(shots[3]-shots[2]),0.,1.)
		# the camera lags behind the tank, the side walls stay in frame and show the rise
		drive(0,lerpf(along(13.),along(-17.5),k))
		view(Vector3(-7.,1.,7.).lerp(Vector3(-6.5,3.4,-10.5),smoothstep(0.,1.,k)),13.5,-31.,YAW)
	elif t<shots[4]:
		var k=clampf((t-shots[3])/(shots[4]-shots[3]),0.,1.)
		drive(1,lerpf(along(38.),along(7.5),k))
		view(Vector3(-9.5,0,28.5).lerp(Vector3(-6.5,.4,14.),k),13.5,-31.,YAW)
	else:
		if is_instance_valid(ore): ore.set_amount(1.-smoothstep(shots[4]+.4,shots[4]+4.4,t))
		view(place(map.pt(map.data.ores[0].at))+Vector3.UP*1.2,10.,-34.,YAW+2.*(t-shots[4]))

func shot(path):
	get_viewport().get_texture().get_image().save_png(path)
func _process(dt):
	frame+=1
	if map: map.tick(dt)
	var t=frame/60. if not director else frame/director.rate
	water.set_shader_parameter("time",t)
	if skins.has("far_water"): skins.far_water.set_shader_parameter("time",t)
	leaf.set_shader_parameter("time",t)
	if mode.ends_with("27") or mode.ends_with("26") or mode in ["fly","flytest"]: return
	if director:
		if mode=="test25": director.bench(frame)
		else: director.animate(t)
		surface_step(1./60. if mode=="test25" else 1./director.rate)
		return
	if mode=="movie":
		movie(t)
		surface_step(dt)
		return
	if mode=="bench":
		if frame==60: timer=Time.get_ticks_usec()
		if frame==360:
			print("FPS ",300e6/(Time.get_ticks_usec()-timer)," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," size ",get_viewport().get_texture().get_size())
			check_ore()
			get_tree().quit()
		return
	if mode=="close":
		if frame%12==0:
			var i=frame/12-1
			shot("res://_work/c%d.png"%i)
			if i==5: get_tree().quit()
			else: close_view(i+1)
		return
	if frame==18:
		shot("res://_work/d26/classes.png" if mode=="classes" else "res://_work/look.png" if mode.begins_with("look") else "res://results/"+mode+".png")
		get_tree().quit()

var planted=[]
# Large groups in the open fields, each with its own character. Both halves get the same plants turned by 180 degrees.
func groups():
	var tall=[Biomes.reed(false),Biomes.reed(true)]
	for m in tall: m.set_meta("small",true)
	for g in map.data.groups:
		var c=map.pt(g.at)
		var wide=g.radius*LandMap.CELL
		var got=[]
		var around=func(k): return c+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*wide*k
		if g.kind!="grass":
			var gap={"grove":3.,"pines":2.5,"dead":4.2}[g.kind]
			for i in 220:
				var p=around.call(1.)
				var twins=map.images(p)
				if twins.any(func(q): return map.sample(map.dirt,q)<4.8): continue
				if not twins.all(func(q): return roomy(q,1.5)): continue
				if not map.legacy and crowded(twins,gap): continue
				if got.any(func(q): return q.distance_to(p)<gap): continue
				got.append(p)
				var mesh=woods[rng.randi()%Biomes.LEAFY] if g.kind=="grove" else (pines[rng.randi()%Biomes.PINES] if g.kind=="pines" else woods[Biomes.DRY if got.size()%4 else Biomes.STUMP])
				var size=rng.randf_range(.95,1.3)*(1.35 if g.kind=="dead" else 1.)
				for q in twins: put_tree(mesh,spot(q,size,rng.randf()*TAU),1.4*.65)
			for p in got:
				for q in map.images(p):
					map.occupy(q,1.4,2,.55,.65)
					planted.append(q)
			# undergrowth along the rim of the group
			for i in int(wide*1.6):
				var p=c+Vector2.from_angle(rng.randf()*TAU)*wide*rng.randf_range(.8,1.15)
				for q in map.images(p):
					if not roomy(q,.8): continue
					if g.kind=="dead" and i%3: map.stone_at(q,rng.randf_range(.3,.7))
					else:
						put_bush(woods[Biomes.BUSH+rng.randi()%Biomes.BUSHES],spot(q,rng.randf_range(.7,1.1),rng.randf()*TAU))
						map.occupy(q,.8,0,.65)
		if g.kind in ["grass","dead"]:
			for i in int(wide*wide*(6. if g.kind=="grass" else 1.4)):
				var p=around.call(1.15)
				# thick in the middle, torn at the rim
				if map.fine.get_noise_2dv(p*.45)>.35 or map.sample(map.dirt,p)<.9: continue
				for q in map.images(p):
					if roomy(q,.3): put(tall[1 if g.kind=="dead" or i%5==0 else 0],spot(q,rng.randf_range(.95,1.6),rng.randf()*TAU),leaf,tint())
# Twins that meet at the border of two parts would grow into each other.
func crowded(twins:Array,gap:float)->bool:
	for i in range(1,twins.size()): if twins[0].distance_to(twins[i])<gap: return true
	return false
# Bushes along the woods and at the rocks, small stones and tall blades: all of it is driven over, nothing here shuts the way.
# It draws lots of its own, so the lay of the land does not depend on it, and every part of the map gets the same.
func thicket():
	var lot=RandomNumberGenerator.new()
	lot.seed=map.rng.seed+62
	var blade=[Biomes.Flora.model("tuft",0),Biomes.Flora.model("tuft",1)]
	for m in blade: m.set_meta("small",true)
	var many=map.images(Vector2.ONE).size()/(map.gx*map.gz/201601.)       # as thick on a large map as on the Duel
	var put_all=func(p:Vector2,room:float,what:Callable):
		var twins=map.images(p)
		if not twins.all(func(q): return roomy(q,room)): return false
		var turn=lot.randf()*TAU
		for n in twins.size(): what.call(twins[n],turn+n*TAU/twins.size())
		return true
	var bush=func(p:Vector2,size:float):
		var mesh=woods[Biomes.BUSH+lot.randi()%Biomes.BUSHES]
		return put_all.call(p,.7,func(q,turn):
			put_bush(mesh,spot(q,size,turn))
			map.occupy(q,.8*size,0,.7))
	var pebble=func(p:Vector2,size:float):
		var mesh=stones[lot.randi()%stones.size()]
		return put_all.call(p,size*.9,func(q,turn): put(mesh,spot(q,size,turn),leaf,tint(.04)))     # as the grass it goes under the floor of a base
	var grass=func(p:Vector2):
		var mesh=blade[lot.randi()%2]
		var size=lot.randf_range(.8,1.25)
		put_all.call(p,.3,func(q,turn): put(mesh,spot(q,size,turn),leaf,tint()))
	var left=int(BUSHES_MORE/many)
	for i in left*8:
		if left<=0 or planted.is_empty(): break
		var p:Vector2=planted[lot.randi()%planted.size()]+Vector2.from_angle(lot.randf()*TAU)*lot.randf_range(2.1,4.6)
		if not bush.call(p,lot.randf_range(.75,1.2)): continue
		left-=1
		if lot.randf()<.5: bush.call(p+Vector2.from_angle(lot.randf()*TAU)*lot.randf_range(1.,1.5),lot.randf_range(.55,.85))
		if lot.randf()<.4: pebble.call(p+Vector2.from_angle(lot.randf()*TAU)*lot.randf_range(1.1,1.8),lot.randf_range(.22,.42))
		for j in 2: grass.call(p+Vector2.from_angle(lot.randf()*TAU)*lot.randf_range(.9,1.8))
	# handfuls of stones in the open, now and then with a bush among them
	left=int(HEAPS/many)
	var span=Vector2(map.gx,map.gz)*LandMap.STEP
	for i in left*10:
		if left<=0: break
		var p=map.org+Vector2(lot.randf(),lot.randf())*span
		if not pebble.call(p,lot.randf_range(.38,.6)): continue
		left-=1
		for j in lot.randi_range(2,4): pebble.call(p+Vector2.from_angle(lot.randf()*TAU)*lot.randf_range(.7,1.7),lot.randf_range(.14,.34))
		if lot.randf()<.45: bush.call(p+Vector2.from_angle(lot.randf()*TAU)*lot.randf_range(1.2,1.9),lot.randf_range(.6,1.))
		for j in 2: grass.call(p+Vector2.from_angle(lot.randf()*TAU)*lot.randf_range(.6,1.5))
const BUSHES_MORE=190.   # on a map of 224 m, before their neighbours
const HEAPS=130.
func belts():
	var grouped=planted.size()
	for cell in map.data.belts:
		var c=map.pt(cell)
		if planted.size()-grouped>=int(map.data.get("belt_count",280)): break
		if not map.inside(c,1.9) or map.sample(map.dirt,c)<5.4: continue
		var twins=map.images(c)
		if not twins.all(func(q): return roomy(q,1.9)) or (not map.legacy and crowded(twins,3.4)): continue
		if absf(map.sample(map.hi,c))<2.4 or (map.three and absf(map.sample(map.peak,c))<2.4): continue
		var delta=Vector2.from_angle(rng.randf()*TAU)*1.12
		for n in twins.size():
			var center:Vector2=twins[n]
			planted.append(center)
			# the pair lies in every part of the map as it does in the first, or one seat has a tree nearer to its road;
			# half a turn brings the pair onto itself
			var lie:Vector2=map.sym[n]*delta if not map.legacy else delta
			if lie.is_equal_approx(-delta): lie=delta
			for p in [center+lie,center-lie]:
				var mesh=pines[rng.randi()%Biomes.PINES] if rng.randf()<.79 else woods[rng.randi()%Biomes.LEAFY]
				put_tree(mesh,spot(p,rng.randf_range(.8,1.13),rng.randf()*TAU),1.4*.65)
				map.occupy(p,1.4,2,.55,.65)
	print("forest cells ",planted.size())
	var grass=Biomes.tuft(false)
	grass.set_meta("small",true)
	for r in map.ramps:
		for s in [-1,1]:
			for i in 70:
				var p=r.top+r.down*rng.randf_range(.2,r.long)+r.side*s*(r.half+rng.randf_range(.04,.61))
				if absf(map.height_at(p)-map.ramp_height(r,map.ramp_local(r,p).x))>.22: continue
				if i%2: put(grass,spot(p,rng.randf_range(.7,1.4),i),leaf,tint())
				else: put(stones[i%stones.size()],spot(p,rng.randf_range(.08,.27)*(1.7 if i%9==0 else 1.),i),solid,tint())

