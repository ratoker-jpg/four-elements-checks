extends "res://rts/tests/kit.gd"
# Kinds of shadows side by side on one place, each with its price: auto/run.ps1 shades [map] -> results/46/shade_*.png
const Sight=preload("res://rts/ui/sight.gd")
const Contact=preload("res://rts/contact.gd")
func _initialize(): go.call_deferred()
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	map_name=OS.get_cmdline_user_args()[0]
	var folder=ProjectSettings.globalize_path("res://results/46/")
	DirAccess.make_dir_recursive_absolute(folder)
	preload("res://rts/match.gd").forced=["yellow"] if map_name=="pass" else []
	await stage()
	s=Session.new()
	root.add_child(s)
	s.day_mode="cycle"
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	var sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	rich()
	for type in ["powerplant","separator","factory","powerplant"]: put(0,type,cell(type))
	var front:Vector2=hq().get_meta("front")
	for i in 8: sim.spawn_tank(0,[["viking","twins"],["hunter","smoky"],["wasp","railgun"],["mammoth","thunder"]][i%4]+[1,1],hq().at+front*(18.+6.*(i/4))+front.orthogonal()*((i%4)*5.-7.),front)
	run(4.)
	if "places" in OS.get_cmdline_user_args():
		await places(folder,sight)
		return
	if "still" in OS.get_cmdline_user_args():
		await still(folder)
		return
	sight.view.territory.step(40.)
	s.cam.look_at_point(hq().at+front*7.,true)
	s.cam.size=30.
	s.cam.goal_size=30.
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for i in 60: await process_frame
	sim.paused=true
	for hour in [["day",210.],["sunset",388.],["night",500.]]:
		for kind in ["low","medium","high"]:
			sim.day.clock=hour[1]-float(sim.day.rules.start)
			sim.daylight=sim.day.daylight()
			Contact.light(world.sun,world.cam.environment,["low","medium","high"].find(kind))
			for i in 40: await process_frame
			var card=0.
			for i in 150:
				await process_frame
				card+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())/150.
			print("FPS ",hour[0]," ",kind," card ms ",snappedf(card,.01))
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"shade_%s_%s_%s.png"%[map_name,hour[0],kind])
	print("END shades")
	await preload("res://rts/farewell.gd").leave(self)

func at_hour(clock:float):
	sim.day.clock=clock-float(sim.day.rules.start)
	sim.daylight=sim.day.daylight()

# Close looks: a wood, rocks, a deposit, a tank in the water, at a drop, on its back; medium and high.
func places(folder:String,sight):
	var map=world.map
	var spots_=[]
	var tree=map.trees[map.trees.size()/3]
	spots_.append(["wood",Vector2(tree[0],tree[1]),null])
	spots_.append(["deposit",works.deposits.list.filter(func(d): return d.klass=="large" or d.klass=="medium")[0].at,null])
	var drop=null
	var wet=null
	for i in 40000:
		var p=map.org+Vector2(i*7%(map.gx-1),i*13%(map.gz-1))*.5
		var room:float=sim.field.space(p)
		if drop==null and map.sample(map.hi,p)>1. and map.sample(map.hi,p)<2.4 and room>1.7 and room<2.2: drop=p
		if wet==null and sim.fleet.water.at(p) and room>3.: wet=p
		if drop!=null and wet!=null: break
	if drop!=null: spots_.append(["drop",drop,["hunter","smoky",1,1]])
	if wet!=null: spots_.append(["water",wet,["viking","twins",1,1]])
	spots_.append(["back",sim.field.settle(hq().at+hq().get_meta("front")*34.,4.),["wasp","smoky",1,1]])
	at_hour(210.)
	for q in spots_:
		if q[2]:
			var u=sim.spawn_tank(0,q[2],q[1],Vector2(.8,.6))
			if u and q[0]=="back":
				u.body.roll=PI
				u.body.down=true
				u.body.down_time=0.
				u.body.visual.rotation.z=PI
				u.body.visual.position.y=u.body.height+.62
		sight.view.vision.reveal(0,q[1],99.,40.)
		s.cam.look_at_point(q[1],true)
		s.cam.size=17.
		s.cam.goal_size=17.
		sim.paused=false
		for i in 70: await process_frame
		sim.paused=true
		for kind in [Contact.MEDIUM,Contact.HIGH]:
			Contact.light(world.sun,world.cam.environment,kind)
			for i in 12: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"place_%s_%s_%d.png"%[map_name,q[0],kind])
	print("END shades")
	await preload("res://rts/farewell.gd").leave(self)

# Does anything crawl or shiver: forty frames while the sun goes at its true pace, forty while the picture slides by whole pixels.
func still(folder:String):
	DirAccess.make_dir_recursive_absolute(folder+"still")
	s.cam.look_at_point(hq().at+hq().get_meta("front")*7.,true)
	at_hour(372.)
	for i in 60: await process_frame
	sim.paused=true
	s.set_process(false)
	for kind in ([Contact.HIGH] if "high" in OS.get_cmdline_user_args() else range(3)):
		Contact.light(world.sun,world.cam.environment,kind)
		for i in 20: await process_frame
		for i in 40:
			sim.day.clock+=1./60.
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().get_region(Rect2i(400,200,1100,700)).save_png(folder+"still/sun%d_%02d.png"%[kind,i])
		var from=world.cam.position
		for i in 40:
			world.cam.position=from+world.cam.basis.x*(i*4*world.cam.size/1080.)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().get_region(Rect2i(400,200,1100,700)).save_png(folder+"still/pan%d_%02d.png"%[kind,i])
		world.cam.position=from
	print("END shades")
	await preload("res://rts/farewell.gd").leave(self)
