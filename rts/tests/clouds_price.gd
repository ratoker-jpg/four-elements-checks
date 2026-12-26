extends "res://rts/tests/frame_price.gd"
# What the shadows of clouds cost: auto/run.ps1 clouds_price duel 1x1 100 [rounds], alone, no other Godot. RTS_LOW=1: the lowest settings.
# The same battle in blocks of frames with them and without by turns, so whatever else runs on the PC falls on both alike.
const Clouds=preload("res://rts/clouds/clouds.gd")
const Look=preload("res://rts/ui/graphics.gd")
func go():
	OS.set_environment("RTS_HOURS","day")
	super.go()

func lowest():
	root.msaa_3d=Viewport.MSAA_DISABLED
	root.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	world.cam.environment.glow_enabled=false
	Contact.light(world.sun,world.cam.environment,0)
	Look.blades(world,0)
	Look.Eye.fine(0)

func measure(title:String,rounds:float):
	if not title.ends_with(" day"): return
	if OS.has_environment("RTS_LOW"): lowest()
	sim.daylight=sim.day.daylight()
	s.sky.paint(true)
	# the worst that can be seen: a big cloud over the middle of the battle
	var at=middle()
	var best=INF
	for i in 1200:
		for q in s.clouds.list:
			var p:Vector2=q[1]+s.clouds.WIND*i*.5-at
			p=Vector2(wrapf(p.x,-165.,165.),wrapf(p.y,-165.,165.))
			if q[0].size.x>80. and p.length()<best:
				best=p.length()
				s.clouds.clock=i*.5
	for i in 150:
		await process_frame
		turn(1./60.)
	var card={false:[],true:[]}
	var whole={false:[],true:[]}
	var code=0
	var n=0
	last=0
	for block in int(rounds)*2:
		var with=block%2==1
		Clouds.on=with
		last=0
		var dt=1./90.
		for i in BLOCK:
			await process_frame
			var now=Time.get_ticks_usec()
			if last:
				dt=(now-last)/1e6
				if i>5:
					whole[with].append(dt*1000.)
					card[with].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			last=now
			turn(minf(dt,.05))
			if with:
				var t=Time.get_ticks_usec()
				s.clouds.place()
				code+=Time.get_ticks_usec()-t
				n+=1
	Clouds.on=true
	for q in [["card",card],["frame",whole]]:
		var a=q[1][true]
		var b=q[1][false]
		print("PRICE ",title," ","low" if OS.has_environment("RTS_LOW") else "high",", ",q[0]," ms: with ",snappedf(mean(a),.001)," without ",snappedf(mean(b),.001),", costs ",snappedf(mean(a)-mean(b),.001)," (sure to ",snappedf(2.*sqrt(spread_of(a)/a.size()+spread_of(b)/b.size()),.001),"), medians ",middle_of(a)," ",middle_of(b),", frames ",a.size())
	print("PRICE ",title,", script of the clouds ms ",snappedf(code/1000./n,.001),", clouds ",s.clouds.list.size(),", tanks ",sim.units.values().filter(func(u): return u.kind=="tank").size())
