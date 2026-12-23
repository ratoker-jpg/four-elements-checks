extends SceneTree
# The floor of the factions in a real match: auto/run.ps1 floor <map> <factions,comma> <tag>  -> results/72/<tag>/
#   <map>_<faction>.png        the view of the game, <map>_<faction>_edge.png the nearest camera at the rim; tag "...night": by night
#   factions "bench": the price of the frame with the whole screen under the floor and without it, by turns
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
var shell
var world
var folder=""
func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func shot(name:String):
	await wait(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)
func look(p:Vector2,size:float):
	var cam=shell.session.cam
	cam.look_at_point(p,true)
	cam.goal_size=size
	for i in 80: cam.update(.1)
func go():
	var args=OS.get_cmdline_user_args()
	if args.size()<3 or args[2]=="":
		print("ERROR: floor <map> <factions> <tag>")
		quit(1)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	folder=ProjectSettings.globalize_path("res://results/72/%s/"%args[2])
	DirAccess.make_dir_recursive_absolute(folder)
	world=World.new()
	world.map_name=args[0]
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	var l=shell.lobby
	l.hours="night" if "night" in args[2] else "day"
	for i in l.maps.size(): if l.maps[i].id==args[0]: l.map=i
	var bench=args[1]=="bench"
	for f in (["green"] if bench else args[1].split(",")):
		l.set_faction(0,f)
		shell.chosen()
		shell.kind="duel"
		await shell.begin()
		shell.hud.visible=false
		shell.session.cam.edge_scroll=false
		var sim=shell.session.sim
		var home:Vector2=sim.bases[0].at
		await wait(90)
		if bench: await price(home)
		else:
			look(home+Vector2(-2,2),34.)
			await wait(20)
			await shot("%s_%s"%[args[0],f])
			look(rim(home),17.)
			await wait(20)
			await shot("%s_%s_edge"%[args[0],f])
			if "tracks" in args[2]: await tracks(home,"%s_%s_tracks"%[args[0],f])
	print("END floor")
	quit()
# Three tanks have just driven over the plates.
func tracks(home:Vector2,name:String):
	var sim=shell.session.sim
	var front:Vector2=sim.bases[0].get_meta("front")
	var side=Vector2(-front.y,front.x)
	var from=home+front*13.-side*13.
	var list=[]
	for i in 3: list.append(sim.spawn_tank(0,[["wasp","smoky",0,0],["viking","twins",1,1],["mammoth","thunder",2,2]][i],from+front*(i*3.6-3.6),side))
	for u in list: sim.orders.issue(0,[u],{"type":"move","point":u.pos()+side*22.},false)
	look(home+front*13.,20.)
	for i in 600:
		await process_frame
		if list[1].pos().distance_to(from)>15.: break
	await shot(name)
# The rim of the floor towards the viewer, on open ground.
func rim(home:Vector2)->Vector2:
	var t=shell.sight.view.territory
	var best=home
	var most=-INF
	for a in 32:
		var d=Vector2.from_angle(a*TAU/32.)
		var r=8.
		while r<34. and t.land_at(home+d*r).x==0: r+=1.
		var p=home+d*r
		var score=-r+d.dot(Vector2(-.6,.8))*3.
		for q in 8: if world.map.solid[world.map.nearest(p+Vector2.from_angle(q)*4.)]>0 or world.map.sample(world.map.dirt,p+Vector2.from_angle(q)*3.)<.5: score-=6.
		if score>most:
			most=score
			best=p
	return best
func price(home:Vector2):
	var v=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(v,true)
	shell.session.sim.paused=true
	look(home+Vector2(7,-9),17.)
	var list={true:[],false:[]}
	for turn in 12:
		var on=turn%2==0
		world.ground.set_shader_parameter("floor_on",on)
		await wait(12)
		for i in 90:
			await process_frame
			list[on].append(RenderingServer.viewport_get_measured_render_time_gpu(v))
	for on in list: list[on].sort()
	var mid=func(a): return a[a.size()/2]
	print("COST floor on %.3f ms, off %.3f ms, the floor %.3f ms"%[mid.call(list[true]),mid.call(list[false]),mid.call(list[true])-mid.call(list[false])])
	print("T other godot: watch D:/Temp/rts/QUIET")
