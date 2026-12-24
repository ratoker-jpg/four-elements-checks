extends "res://rts/tests/frame_price.gd"
# What the video card pays for, thing by thing: auto/run.ps1 card_price <map> <preset> <tanks> [rounds], RTS_HOURS=night,day
#   CARD  milliseconds of the card and triangles with the thing and without it, blocks of frames by turns in one battle.
#         The time is that of the card alone, so what else runs on the processor hardly matters.
var kept={}
func veil(list:Array,yes:bool):
	for n in list:
		if not is_instance_valid(n): continue
		if yes: n.layers=kept.get(n,1)
		else:
			if not kept.has(n): kept[n]=n.layers
			n.layers=0
func skins(root_:Node)->Array: return root_.find_children("*","GeometryInstance3D",true,false)
func bodies(test:Callable)->Array:
	var out=[]
	for u in sim.units.values(): if test.call(u) and is_instance_valid(u.body): out.append_array(skins(u.body))
	return out
func parts()->Array:
	var fx=sim.fight.fx
	# the scene by its materials: a map is hundreds of nodes
	var names={}
	for k in world.skins: names[world.skins[k]]=str(k)
	var rest={}
	var mine={}
	for u in sim.units.values(): if is_instance_valid(u.body): for n in skins(u.body): mine[n]=true
	for n in skins(world):
		if mine.has(n) or not n.is_visible_in_tree(): continue
		var mesh=n.multimesh.mesh if n is MultiMeshInstance3D and n.multimesh else (n.mesh if n is MeshInstance3D else null)
		var ink=n.material_override
		if ink==null and mesh and mesh.get_surface_count(): ink=mesh.surface_get_material(0)
		var key:String=names.get(ink,ink.shader.resource_path.get_file() if ink is ShaderMaterial and ink.shader else "plain")
		if not rest.has(key): rest[key]=[]
		rest[key].append(n)
	var out=[["tanks",func(yes): veil(bodies(func(u): return u.c!=null),yes)],["buildings",func(yes): veil(bodies(func(u): return u.m==null),yes)],
		["all of the 3D picture",func(yes): root.disable_3d=not yes],["shadows of the sun",func(yes): world.sun.shadow_enabled=yes],["fog over the picture",func(yes): sight.view.fog.enabled=yes],
		["lamps",func(yes):
			s.sky.lamps.light.enabled=yes
			s.sky.lamps.bulbs.layers=1 if yes else 0],["shots and their lights",func(yes): fx.visible=yes],["plates",func(yes): hud.visible=yes]]
	var order=rest.keys()
	order.sort_custom(func(x,y): return rest[x].size()>rest[y].size())
	for key in order.slice(0,12): out.append(["scene: %s x%d"%[key,rest[key].size()],func(yes): veil(rest[key],yes)])
	if order.size()>12:
		var few=[]
		for key in order.slice(12): few.append_array(rest[key])
		out.append(["scene: the rest x%d"%few.size(),func(yes): veil(few,yes)])
	return out
func info(what:int)->int: return RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,what)+RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,what)
func measure(title:String,rounds:float):
	if not title.get_slice(" ",3) in hours: return
	sim.daylight=sim.day.daylight()
	s.sky.paint(true)
	for i in 120:
		await process_frame
		turn(1./60.)
	var env=world.cam.environment
	print("CARD ",title,": window ",root.size," msaa ",root.msaa_3d," tanks ",sim.fight.crews.size()," on the screen ",sim.units.values().filter(func(u): return u.c and u.body.visible and sim.on_screen(u.pos())).size())
	for thing in parts():
		var ms=[[],[]]
		var tris=[0,0]
		var calls=[0,0]
		for lap_ in int(rounds)*2:
			var on=lap_%2
			for i in 16:
				await process_frame
				# the time comes a few frames late
				if i>7: ms[on].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
				tris[on]=info(RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
				calls[on]=info(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				turn(1./60.)
				# hidden anew every frame: somebody new may have come
				thing[1].call(bool(on))
			thing[1].call(true)
		for k in 2: ms[k].sort()
		var a=ms[1][ms[1].size()/2]
		var b=ms[0][ms[0].size()/2]
		print("CARD ",title,", ",thing[0],": with ",snappedf(a,.01)," ms, costs ",snappedf(a-b,.01),", triangles ",(tris[1]-tris[0])/1000,"k of ",tris[1]/1000,"k, draws ",calls[1]-calls[0]," of ",calls[1])
