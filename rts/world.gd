extends "res://main.gd"
# The stage of the duel: the map, the effects and the warm-up. Used by the game and by the checks.
const Perks=preload("res://rts/perk_parts.gd")
const Match=preload("res://rts/match.gd")
const Maps=preload("res://rts/maps.gd")
const Burn=preload("res://rts/burn.gd")
const Destroy=preload("res://destroy.gd")
const Dressing=preload("res://rts/dressing/dressing.gd")
const Nature=preload("res://rts/nature/nature.gd")
const Fold=preload("res://rts/flora/fold.gd")

# Who shows how far the map is: func(part:float,text:String). With it build() stops for a frame at every step.
var report=Callable()
func tell(part:float,text:String):
	if not report.is_valid(): return
	report.call(part,text)
	if DisplayServer.get_name()!="headless": await get_tree().process_frame

var models=[]
var map_name="duel"        # which map build() puts up, see rts/maps.gd
var crew=[]                # factions of the next match, when the lobby chose them

# Another map on the same stage; end the match before that. The session of the next match starts as usual.
func change(title:String):
	map_name=title
	Match.duel_field=null
	strip()
	await build()

func build():
	if not cam.get_parent(): setup()
	mode="fly"          # main.gd then only keeps water and leaves moving
	var headless=DisplayServer.get_name()=="headless"
	if not headless and not report.is_valid(): await curtain()
	await tell(PACE.models,"Достаю чертежи")
	# held for the whole run: on a map without ready-made houses the first one built would load its model in the middle of a fight
	models=preload("res://rts/construct.gd").TYPES.map(func(q): return load("res://"+q+".tscn"))
	if not headless: fetch_paint()
	if headless or not report.is_valid() or not await staged(Maps.path(map_name)): stage(Maps.path(map_name))
	own_names()
	if not headless:
		Dressing.clean(self)
		var hands=Dressing.new()      # held here: it has to outlive its own pauses
		await hands.lay(self,func(k): await tell(lerpf(PACE.put,PACE.paint,lerpf(.72,1.,k)),"Обживаю землю"))
		Nature.dress(self)
		if map.three: storeys()
		Fold.prepare(self)
		effects=preload("res://vfx/movement.gd").new(self)
		await warm()
	await tell(PACE.end,"Расставляю войска")
	if veil: veil.queue_free()

# Three floors have to be told apart at a glance: the lowest lies deeper in the shade than on a map of two. The third floor has its
# tone in the shader (land_top), and nothing else of the country changes.
func storeys():
	for m in [ground,skins.get("far_ground")]:
		if m==null: continue
		var low=m.get_shader_parameter("land_low")
		m.set_shader_parameter("land_low",(low if low is Vector3 else Vector3(.74,.86,1.10))*Vector3(.80,.86,.94))

# A map from the cache comes with the service names it was saved with (@Node3D@4517). The engine gives such names by a counter and does
# not look whether one is taken: the day the counter got there, a new node pushed the map out of its parent's list. It could not be freed
# any more and stood in the next map to the end of the program. A name of its own cannot be hit.
func own_names():
	if scenery==null: return
	scenery.name="scenery"
	var i=0
	for n in scenery.get_children():
		i+=1
		if String(n.name).begins_with("@"): n.name="piece_%d"%i

# Where every step begins on the bar: shares of the real time, measured (reports/68_owner_notes_1.md).
const PACE={"models":.0,"numbers":.02,"put":.14,"paint":.27,"tanks":.34,"warm":.50,"end":.59,"fog":.66,"bots":.92,"hud":.94}
# Is the map ready on the disk, or will it be generated first?
# Wind and water go by frames in main.gd: here they stand and crawl with the clock of the engine (the pause with no menu,
# slow motion of the developer's window). Not in main.gd: its print names the baked maps.
var held:=0.          # frames the wind and the water have stood
func _process(dt):
	super._process(dt)
	held+=1.-minf(Engine.time_scale,1.)
	if held<=0.: return
	var t=(frame-held)/60.
	water.set_shader_parameter("time",t)
	if skins.has("far_water"): skins.far_water.set_shader_parameter("time",t)
	leaf.set_shader_parameter("time",t)

func stored(title:String)->bool:
	var file=land_file(Maps.path(title))
	var mark=stamp_of(file)
	var key=MapCache.box(file,mark)+".key"
	return FileAccess.file_exists(key) and FileAccess.get_file_as_string(key)==mark
func land_file(file:String)->String: return JSON.parse_string(FileAccess.get_file_as_string(file)).get("land",file)
func stamp_of(file:String)->String:
	var s=print_of(file)
	for q in SOURCES: s+=print_of("res://"+q)
	return s.md5_text()

# stage() and restore() of main.gd for a map that lies in the cache, step by step: the heavy files are read by other threads
# and the bar goes on meanwhile. False: there is no such copy, stage() has to generate it.
func staged(file:String)->bool:
	if not stored(file): return false
	var head=JSON.parse_string(FileAccess.get_file_as_string(file))
	file=land_file(file)
	var mark=stamp_of(file)
	var box=MapCache.box(file,mark)
	MapCache.used(box)
	await tell(PACE.numbers,"Читаю карту")
	var got=[null]
	var task=WorkerThreadPool.add_task(func():
		var f=FileAccess.open(box+".dat",FileAccess.READ)
		if f: got[0]=f.get_var())
	if ResourceLoader.load_threaded_request(box+".scn","PackedScene",false,ResourceLoader.CACHE_MODE_IGNORE)!=OK:
		WorkerThreadPool.wait_for_task_completion(task)
		return false
	var part=[0.]
	while true:
		var state=ResourceLoader.load_threaded_get_status(box+".scn",part)
		var read=WorkerThreadPool.is_task_completed(task)
		if state!=ResourceLoader.THREAD_LOAD_IN_PROGRESS and read: break
		await tell(lerpf(PACE.numbers,PACE.put,part[0]),"Читаю карту" if part[0]<.3 else "Поднимаю землю и лес")
	WorkerThreadPool.wait_for_task_completion(task)
	var pack=ResourceLoader.load_threaded_get(box+".scn")
	var saved=got[0]
	if pack==null or not saved is Dictionary or saved.get("stamp","")!=mark: return false
	await tell(lerpf(PACE.numbers,PACE.put,.9),"Поднимаю землю и лес")
	map_file=file
	stamp=mark
	Biomes.dress(self,str(head.get("biome","green")))
	map=preload("res://traffic27.gd").new(file,saved.map)
	map.skin=ground
	planted=saved.planted
	await tell(PACE.put,"Ставлю мосты и залежи")
	settle()
	await tell(lerpf(PACE.put,PACE.paint,.15),"Ставлю мосты и залежи")
	garrison()
	await tell(lerpf(PACE.put,PACE.paint,.3),"Ставлю мосты и залежи")
	far_skins()
	scenery=pack.instantiate()
	await tell(lerpf(PACE.put,PACE.paint,.5),"Сажаю деревья")
	apron=scenery.get_node("apron")
	for n in pieces(): n.material_override=skins[n.get_meta("skin")]
	add_child(scenery)
	await tell(lerpf(PACE.put,PACE.paint,.7),"Сажаю деревья")
	return true

# The paint of every tank of every side comes from the disk on other threads while the map is being put up.
var paint=[]
func fetch_paint():
	if Tank.Edition.friend(): return
	for kind in ["hulls","turrets"]:
		for id in DirAccess.get_directories_at("res://assets/textures/"+kind):
			for mod in 4:
				var file="res://assets/textures/%s/%s/%s_m%d.png"%[kind,id,Tank.SHEET,mod]      # one for all sides
				if ResourceLoader.exists(file) and ResourceLoader.load_threaded_request(file)==OK: paint.append(file)
	for file in Perks.files(): if ResourceLoader.load_threaded_request(file)==OK: paint.append(file)

func factions(land:Dictionary,control:Dictionary)->Array:
	return crew.map(func(f): return {"faction":f}) if crew else Maps.sides(land,control)

# Everything a match will show is drawn once behind the curtain: no hitch at the first shot.
func warm():
	await tell(PACE.paint,"Прокладываю дороги")
	preload("res://vfx/vfx.gd").preload_all()
	Match.duel_ground(self)
	# the paint has been on its way since the start, the rest of it is waited for here
	while report.is_valid() and paint:
		var left=paint.filter(func(file): return ResourceLoader.load_threaded_get_status(file)==ResourceLoader.THREAD_LOAD_IN_PROGRESS).size()
		await tell(lerpf(PACE.tanks,PACE.paint,left/float(paint.size())),"Крашу танки")
		if left==0: break
	var held=paint.map(func(file): return ResourceLoader.load_threaded_get(file))
	paint.clear()
	var cast=[]
	var control=preload("res://rts/rules.gd").all().control
	var crews=factions(map.data,control)
	for side in crews:
		for i in (16 if Tank.Edition.friend() else 40):
			if i%8==0: await tell(lerpf(PACE.tanks,PACE.warm,cast.size()/40./crews.size()),"Выкатываю танки")
			var t=Tank.new()
			add_child(t)
			if Tank.Edition.friend():
				t.setup(Tank.Edition.HULLS[i%2],Tank.Edition.GUNS[(i>>1)%2],side.faction,(i>>2)%2,i>>3)
			else: t.setup(Tank.HULLS[i%7],Tank.TURRETS[i%10],side.faction,floori(i/7.)%4,floori(i/10.))
			t.position=Vector3((i%8-4)*3.,20.,(floori(i/8.)-2)*3.)
			cast.append(t)
	# the drawings of the perks
	for t in ([] if Tank.Edition.friend() else Perks.warm(self,crews[0].faction)):
		t.position=Vector3((cast.size()%10-5)*3.,20.,-12.)
		cast.append(t)
	# buildings, their smoke and scraps: loaded and compiled now, not when the first one goes up
	var n=0
	for type in preload("res://rts/construct.gd").TYPES:
		var b=load("res://"+type+".tscn").instantiate()
		add_child(b)
		b.position=Vector3((n-1)*10.,20.,8.)
		b.set_build_progress(.5 if n==1 else 1.)
		cast.append(b)
		n+=1
	var printed=MeshInstance3D.new()
	printed.mesh=BoxMesh.new()
	printed.material_override=ShaderMaterial.new()
	printed.material_override.shader=preload("res://rts/raise/raise.gdshader")
	printed.position=Vector3(0,20.,14.)
	add_child(printed)
	cast.append(printed)
	var cloud=MultiMeshInstance3D.new()
	cloud.multimesh=MultiMesh.new()
	cloud.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	cloud.multimesh.use_custom_data=true
	cloud.multimesh.mesh=Burn.quad()
	cloud.multimesh.instance_count=1
	cloud.multimesh.set_instance_custom_data(0,Color(1,.5,.1,1))
	cloud.position=Vector3(0,22.,0)
	add_child(cloud)
	cast.append(cloud)
	for k in 5:
		var scrap=MeshInstance3D.new()
		scrap.mesh=Destroy.scrap(k)
		scrap.material_override=Destroy.metal(k,Color("d8d2c2"))
		scrap.position=Vector3(k-2.,23.,0)
		add_child(scrap)
		cast.append(scrap)
	view(Vector3(0,20,0),40.)
	await preload("res://rts/warm.gd").show(self,cast.filter(func(t): return t is Tank),func(part): if report.is_valid(): report.call(lerpf(PACE.warm,PACE.end,part),"Пристреливаю пушки"))
	for t in cast: t.queue_free()
	held.clear()

func _ready(): pass
# Before the land is there (the menu waits for nothing) the stage must not run the old default mode, which quits.
func _init(): mode="fly"
