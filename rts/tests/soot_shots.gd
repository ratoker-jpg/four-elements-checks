extends "res://rts/tests/kit.gd"
# What a burnt machine leaves on the ground: auto/run.ps1 soot <map>  -> results/73/soot_<map>_day.png, _night.png
# Left the mark as it was before, right as it is now; two sizes, a tank between them for the measure.
const Destroy=preload("res://destroy.gd")
func _initialize(): go.call_deferred()
# The recipe before 23.12.2026, for comparison.
func old()->ImageTexture:
	var n=FastNoiseLite.new()
	n.seed=11
	n.frequency=.05
	var im=Image.create(64,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p=Vector2(x-31.5,y-31.5)/31.5
			var way=p.angle()
			var r=p.length()*(1.+.5*n.get_noise_2d(cos(way)*55.+99.,sin(way)*55.))+.30*n.get_noise_2d(x*4.,y*4.)
			var a=(1.-smoothstep(.12,.88,r))*(.62+.35*n.get_noise_2d(x*7.+300.,y*7.))*(1.-smoothstep(.86,1.,p.length()))
			im.set_pixel(x,y,Color(.055,.045,.038).lerp(Color(.15,.115,.09),smoothstep(.1,.8,r))*Color(1,1,1,clampf(a,0.,.72)))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)
func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or args[0]=="": 
		print("ERROR: which map?")
		quit(1)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	map_name=args[0]
	await stage()
	open("sandbox")
	s.text.hide()
	var folder=ProjectSettings.globalize_path("res://results/73/")
	DirAccess.make_dir_recursive_absolute(folder)
	# level open ground near the headquarters, beyond its floor
	var home:Vector2=hq().at
	var best=INF
	var at=home
	for x in range(-140,141,4):
		for y in range(-140,141,4):
			var p=home+Vector2(x,y)
			if p.distance_to(home)>=best or p.distance_to(home)<34. or absf(p.x)>world.map.gx*LandMap.STEP*.5-24. or absf(p.y)>world.map.gz*LandMap.STEP*.5-24.: continue
			var level=true
			for dx in range(-16,17,4):
				for dy in range(-16,17,4):
					var q=p+Vector2(dx,dy)
					if absf(world.map.height_at(q)-world.map.height_at(p))>.05 or world.map.solid[world.map.nearest(q)]>0 or world.map.sample(world.map.wet,q)<1. or world.map.sample(world.map.dirt,q)<.5: level=false
			if level:
				best=p.distance_to(home)
				at=p
	print("T place ",at," from home ",best)
	var before=old()
	for i in 4:
		var p=at+Vector2([-10,-4.5,4.5,10][i],0).rotated(-deg_to_rad(35))
		var m=Destroy.burn_mark(world,Transform3D(Basis.IDENTITY,world.place(p)),[1.,1.5,1.5,1.][i])
		m.create_tween().tween_property(m,"modulate:a",1.,0.)
		if i<2: m.texture_albedo=before
	sim.spawn_tank(0,["hunter","smoky",1,1],at,Vector2.DOWN)
	s.cam.look_at_point(at,true)
	s.cam.goal_size=20.
	for i in 60: s.cam.update(.1)
	for hour in ["day","night"]:
		var d=sim.day
		var t=0.
		for p in d.PHASES:
			if p==hour: break
			t+=float(d.rules.length[p])
		d.clock=t+float(d.rules.length[hour])*.5-float(d.rules.start)
		while d.clock<0.: d.clock+=d.round_
		sim.daylight=d.daylight()
		if s.sky: s.sky.paint(true)
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder+"soot_%s_%s.png"%[map_name,hour])
		print("SHOT ",map_name," ",hour)
	print("END soot")
	quit()
