extends "res://rts/tests/kit.gd"
# Pictures of a map from the height of the game: auto/run.ps1 map_shots <map> [bake|preview|all|cyan|green|yellow|purple]
# -> results/44/<map>_overview.png, _base, _center; maps/preview/<map>.png. "bake" only fills the cache.
# "bake" and "preview" take a list, "a,b,c": one window and one turn at the screen for all of them.
# A faction instead: the base of that one alone, _base_<faction>.png, to see whether its floor and tanks stand out.
const FogView=preload("res://rts/fog_view.gd")
const Maps=preload("res://rts/maps.gd")
var folder="res://results/44/"

func _initialize(): go.call_deferred()

func shot(file:String,size:=Vector2i.ZERO):
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	if size!=Vector2i.ZERO:
		# the middle square of the frame
		im=im.get_region(Rect2i((im.get_width()-im.get_height())/2,0,im.get_height(),im.get_height()))
		im.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
	im.save_png(ProjectSettings.globalize_path(file))
	print("SHOT ",file)

func begin():
	open("duel")
	s.cam.set_process(false)
	s.text.get_parent().visible=false
	s.marks.visible=false

# straight from above, the way the lobby shows it: north up, the whole square; then the whole land from the side
func above(title:String):
	var wide=world.map.cells.x*4.
	world.apron.visible=false
	world.view(Vector3(0,0,0),wide,-90.,0.)
	await shot("res://maps/preview/%s.png"%title,Vector2i(640,640))
	world.view(Vector3(0,-4,0),wide*.90,-35.,35.)
	await shot(folder+title+"_overview.png")
	world.apron.visible=true

func go():
	var args=OS.get_cmdline_user_args()
	var names=args[0].split(",")
	map_name=names[0]
	var what=args[1] if args.size()>1 and args[1]!="" else "all"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://maps/preview"))
	var t=Time.get_ticks_msec()
	await stage()
	print("FPS loading ms ",Time.get_ticks_msec()-t)
	if what=="bake":
		print("FPS baked ",map_name," stored ",world.stored(map_name))
		for id in names.slice(1):
			var from=Time.get_ticks_msec()
			await world.change(id)
			print("FPS baked ",id," ms ",Time.get_ticks_msec()-from," stored ",world.stored(id))
		await preload("res://rts/farewell.gd").leave(self)
		return
	if what=="preview":
		for id in names:
			if id!=map_name: await world.change(id)
			begin()
			await above(id)
			await close()
		await preload("res://rts/farewell.gd").leave(self)
		return
	begin()
	var guest=what in sim.book.factions
	if guest:
		sim.sides[0].faction=what
		hq().body.set_color(sim.color(0))
		for u in sim.units_of(0): if u.worker(): u.body.rig.set_color(sim.color(0))
	if what!="look" and not guest: await above(map_name)
	# a lived-in base: the first buildings and the floor of the faction around them
	var view=FogView.new()
	root.add_child(view)
	view.setup(world,0,sim.sides.map(func(q): return sim.book.factions.find(q.faction)))
	world.cam.compositor=null
	for team in sim.sides.size():
		rich(team)
		for type in ["powerplant","separator","factory"]:
			var c=cell(type,team)
			if c.x!=-999: put(team,type,c)
	var k=0
	for u in sim.units.values():
		if not u.building(): continue
		var a=Vector2i(((u.at-Vector2.ONE*u.half)/4.).round())
		var cells=[]
		for x in int(u.half/2.): for y in int(u.half/2.): cells.append(a+Vector2i(x,y))
		view.territory.add("b%d"%k,u.team,cells,view.plate_radius(u.kind),true)
		k+=1
	var kits=[["wasp","smoky",0,0],["hornet","railgun",0,0],["viking","twins",1,1],["mammoth","thunder",2,2]]
	var front=hq().get_meta("front")
	for i in 4: sim.spawn_tank(0,kits[i],hq().at+front*20.+Vector2(-front.y,front.x)*(i*5.-8.),front)
	var gate=sim.field.settle(Vector2(9,9),2.)
	for team in sim.sides.size():
		for i in 2: sim.spawn_tank(team,kits[i+1],world.map.images(gate)[mini(team,world.map.sym.size()-1)]+Vector2(i*5.,0),Vector2(0,1))
	run(4.)
	for i in 90: 
		await process_frame
		sim.frame(1./60.)
	world.view(world.place(hq().at+front*7.),46.)
	await shot(folder+map_name+("_base_%s.png"%what if guest else "_base.png"))
	if guest:
		quit()
		return
	world.view(world.place(Vector2.ZERO)+Vector3(0,1,0),46.)
	await shot(folder+map_name+"_center.png")
	# the edge of a wood: many different plants and open ground beside them
	var w=sim.woods
	var best=-INF
	var edge=Vector2.ZERO
	for q in w.bushes:
		var kinds={}
		var trees=0
		for j in w.around(w.tree_cells,q.at,14.):
			if w.list[j].at.distance_to(q.at)>14.: continue
			kinds[w.list[j].kind]=true
			trees+=1
		var more=w.around(w.bush_cells,q.at,12.).size()
		var score=kinds.size()*2.+minf(more,12.)-absf(trees-14.)*.6-(20. if q.at.length()<30. or q.at.length()>world.map.cells.x*1.6 else 0.)
		if score>best:
			best=score
			edge=q.at
	world.view(world.place(edge)+Vector3(0,1,0),34.)
	await shot(folder+map_name+"_woods.png")
	var list=world.map.data.get("views",{})
	if list is Dictionary and args.size()>2:
		var q=args[2].split(",")
		world.view(world.place(Vector2(float(q[0]),float(q[1]))*4.),float(q[2]))
		await shot(folder+map_name+"_look.png")
	quit()
