extends RefCounted
var scene
var count
var timer
var rate
func _init(main,args):
	scene=main
	count=int(args[1])
	rate=float(args[2])
	while main.units.size()<(6 if main.mode in ["round25","film25"] else count): main.add_tank(["wasp","smoky"])
	for i in main.units.size(): main.units[i].visible=i<count
	print("ford ",main.map.fords[0])

var last=-1
func animate(t):
	t-=1./rate
	if scene.mode=="workers25":
		workers(snappedf(t, .000001))
		return
	if scene.mode=="check25":
		if scene.frame==1: check_idle()
		var a=t*1.25
		scene.stand(scene.units[0],Vector2(-30,39)+Vector2.from_angle(a)*4.,Vector2.from_angle(a+PI/2))
		if scene.frame==3601:
			var peak=0.
			for tile in scene.effects.prints.tiles:
				for y in 128:
					for x in 128: peak=maxf(peak,tile.get_pixel(x,y).b)
			print("60s peak ",peak," emitted ",scene.effects.total)
			scene.get_tree().quit()
		return
	if scene.mode=="round25" and count==5:
		extra(t)
		return
	if scene.mode=="round25" and count==4:
		if scene.workers.is_empty():
			scene.add_worker("harvester",2800.)
			scene.add_worker("builder",2500.)
		for unit in scene.units: unit.visible=false
		var ford=scene.map.fords[0]
		var point=ford.at+ford.dir*(8.-t*2.15)
		for i in 2: scene.stand(scene.workers[i],point+ford.side*(i*3.-1.5),-ford.dir)
		scene.view(scene.place(point)+Vector3.UP*.65,8.5,-39.,32.)
		return
	var shot=0
	var game=false
	if scene.mode=="round25":
		var index=floori((t+.00001)/3.)
		game=index%2==1
		shot=[0,1,2,3,4,5,6,7,8][index/2] if count!=3 else 4
		t=t-index*3.+[1.,1.,1.,1.,2.,.4,1.,1.,1.][shot]
		if count==3:
			game=index>=3
			t+=floori(index%3)*3.-2.
	else:
		for duration in [5.,5.,5.,5.,9.,5.]:
			if t<duration: break
			t-=duration
			shot+=1
	var cut=shot+(10 if game else 0)
	if last!=cut:
		scene.effects.cut()
		last=cut
	var f=scene.map.fords[0]
	var p=Vector2.ZERO
	var d=Vector2.UP
	var yaw=35.
	var pitch=-34.
	var zoom=5.85
	var unit=scene.units[0]
	for i in scene.units.size(): scene.units[i].visible=i==0 or shot==6
	match shot:
		0:
			d=Vector2.RIGHT
			p=Vector2(-32.+4.8*maxf(0.,t-1.)+2.4*pow(minf(t,1.),2.),36.)
			yaw=-47.
		1:
			var q=scene.walk(scene.map.roads[1].line,3.+4.4*t-2.2*pow(maxf(0.,t-4.),2.))
			p=q[0]
			d=q[1]
			yaw=-128.
		2,3:
			var downhill=shot==3
			d=Vector2.DOWN if downhill else Vector2.UP
			var distance=5.35*t-2.4*pow(maxf(0.,t-4.),2.) if downhill else 5.1*t
			p=Vector2(-6.,-14.+distance if downhill else 10.-distance)
			yaw=-127. if downhill else 51.
			pitch=-27.
			zoom=7.1
		4:
			d=-f.dir
			p=f.at+d*(2.15*t-8.5)
			yaw=139.-t*11.5
			zoom=5.95
			pitch=-23.-t*1.52
		5:
			p=Vector2(-18.,34.)
			d=Vector2.from_angle(TAU*smoothstep(.1,3.8,t))
			p+=d*1.95*pow(maxf(0.,t-3.8),2.)
			yaw=-54.+t*4.
			pitch=-51.
		6:
			for i in 6:
				var q=scene.walk(scene.map.roads[0].line,scene.along(22.)+4.1*t-i*4.85)
				scene.stand(scene.units[i],q[0],q[1])
			scene.view(scene.place(Vector2(-6,32.-4.*t)),23.)
			return
		7:
			p=Vector2(-6,28.-4.*t)
			zoom=8.
		8:
			p=Vector2(9.+1.55*t,5.)
			# Boulders are impassable. Sample the stone response on a clear test strip.
			for x in 17:
				for z in 11: scene.map.solid[scene.map.nearest(p+Vector2(x-8,z-5)*.2)]=1
			d=Vector2.RIGHT
			yaw=-43.
	scene.stand(unit,p,d)
	scene.view(unit.position+Vector3.UP*.51-Vector3(d.x,0,d.y)*(smoothstep(3.8,4.94,t)*1.5 if shot==5 else 1.15),24. if game else zoom,-35. if game else pitch,35. if game else yaw)


# Paired views of stationary vehicles and the soil exposed by mining.
func extra(t):
	if scene.frame==1: scene.ore.set_amount(0.)
	var part=floori((t+.0001)/4.)
	if part!=last:
		scene.effects.cut()
		last=part
	for i in scene.units.size(): scene.units[i].visible=i==0
	var p=scene.map.fords[0].at
	var d=Vector2.UP
	if part>=2 and part<6:
		d=Vector2.RIGHT if part<4 else Vector2.LEFT
		p=scene.map.pt(scene.map.data.ores[0].at)+d*((t-part*4.)*2.9-5.8)
	elif part>=6: p=Vector2(-30,35)
	scene.stand(scene.units[0],p,d)
	scene.view(scene.place(p)+Vector3.UP*.58,6.8 if part%2==0 else 24.,-35.,35.)
	if scene.frame%int(rate)==0:
		print("sample ",part," ",scene.effects.surface(p)," emitted ",scene.effects.total)

func check_idle():
	var fx=scene.effects
	var unit=scene.units[0]
	scene.stand(unit,Vector2(-30,36),Vector2.RIGHT)
	for i in 180: fx.tank(unit,1./60.)
	print("idle grass ",fx.total," dirty ",fx.prints.dirty.size())
	scene.stand(unit,scene.map.fords[0].at,Vector2.UP)
	for i in 180: fx.tank(unit,1./60.)
	print("idle ford ",fx.total," ripples")
	var ford=scene.map.fords[0]
	scene.stand(unit,ford.at+ford.dir*(ford.shore+.35),Vector2.RIGHT)
	fx.tank(unit,1./60.)
	print("shore ",fx.surface(ford.at+ford.dir*(ford.shore-.35))," / ",fx.surface(ford.at+ford.dir*(ford.shore+1.05)))
	scene.stand(unit,Vector2(-30,36),Vector2.RIGHT)
	fx.cut()

func bench(frame):
	var t=frame/60.
	for i in count:
		var p=Vector2(-6.+(i%10-4.5)*2.65,10.-floori(i/10.)*4.4-4.*t)
		scene.stand(scene.units[i],p,Vector2.UP)
		scene.belt(scene.units[i],4.*t)
	scene.view(Vector3(-6,2,-6),24.)
	if frame==60: timer=Time.get_ticks_usec()
	if frame==360:
		print("FPS ",300e6/(Time.get_ticks_usec()-timer)," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," size ",scene.get_viewport().get_texture().get_size())
		scene.get_tree().quit()

var distance=0.
func workers(t):
	if scene.workers.is_empty():
		for tank in scene.units: tank.hide()
		scene.add_worker("harvester",2800.)
		scene.add_worker("builder",1850.)
	var building=t>=17.
	var loaded=t>=8.5 and not building
	var u=scene.workers[1 if building else 0]
	var local=t-17. if building else fposmod(t,8.5)
	var shot=8 if building else (4 if loaded else 0)
	if not building:
		if local>=6.: shot+=3
		elif local>=2.6: shot+=2
		elif local>=1.2: shot+=1
	if last!=shot:
		scene.effects.cut()
		last=shot
		distance=0.
		for w in scene.workers: w.visible=w==u
		if not building: u.rig.set_load(100 if loaded else 0)
	var d=Vector2.UP
	var p=Vector2.ZERO
	var yaw=48.
	var pitch=-31.
	var size=6.6
	match shot:
		0,4:
			d=Vector2.RIGHT
			p=Vector2(-20.+5.*local,34.)
			yaw=-47.
		1,5:
			var q=scene.walk(scene.map.roads[1].line,3.+5.*(local-1.2))
			p=q[0]
			d=q[1]
			yaw=-128.
		2,6:
			var ford=scene.map.fords[0]
			d=-ford.dir
			p=ford.at+d*((local-2.6)*4.85-7.7)
			yaw=131.-(local-2.6)*12.
			size=8.
		3,7:
			p=Vector2(-6.,7.-distance)
			yaw=58.
			pitch=-24.
		8:
			var run=minf(local,6.1)
			p=Vector2(-6.,30.5-8.3*run+4.15*pow(maxf(0.,run-5.1),2.))
			d=d.rotated(PI*smoothstep(6.1,7.95,local))
			size=10.-3.*smoothstep(2.,5.,local)
			yaw=64.-local*3.-46.*smoothstep(5.5,8.,local)
			pitch=-30.-15.*smoothstep(5.,7.,local)
	scene.stand(u,p,d)
	if shot in [3,7]: distance+=6.*u.speed_factor()/rate
	scene.view(u.position+Vector3.UP*.8-Vector3(d.x,0,d.y)*(.0 if building else .58),size,pitch,yaw)
