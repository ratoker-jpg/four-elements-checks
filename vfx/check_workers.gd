extends SceneTree
# The builder and the harvester on the roads of the main map, with no picture. The flight and the map come from the words
# after "--", without them there are no drivers:
#   godot --headless --path . --script vfx/check_workers.gd -- fly map

func _initialize():
	verify.call_deferred()

func verify():
	var stage=load("res://main.tscn").instantiate()
	# the flight hides the building of its land behind a curtain that waits for a drawn frame: with no picture none ever
	# comes and the flight never starts. Here the curtain waits for nothing.
	var plain=GDScript.new()
	plain.source_code="extends \"res://main.gd\"\nfunc curtain():\n\tveil=CanvasLayer.new()\n\tadd_child(veil)\n"
	plain.reload()
	stage.set_script(plain)
	root.add_child(stage)
	# the land is put up behind its curtain: the flight appears some frames later
	var fly
	var till=Time.get_ticks_msec()+60000
	while fly==null and Time.get_ticks_msec()<till:
		for node in stage.get_children():
			if node.has_method("patrol"): fly=node
		await process_frame
	if fly==null:
		print("FAIL workers: no flight, run with -- fly map")
		quit(1)
		return
	var seen=[{},{}]
	var minimum=1000.
	var nearest=[]
	var slowest=1.
	print("drivers ",fly.drivers.size())
	for driver in fly.drivers:
		print(driver.tank.name," ",driver.a,"..",driver.b," initial ",driver.s)
	for step in 6000:
		fly.patrol(.05)
		for i in 2:
			var w=stage.workers[i]
			var key=stage.effects.surface(Vector2(w.position.x,w.position.z))
			seen[i][key]=true
			slowest=minf(slowest,w.speed_factor())
			for tank in stage.units+[stage.workers[1-i]]:
				if w.position.distance_to(tank.position)<minimum:
					minimum=w.position.distance_to(tank.position)
					nearest=[i,stage.units.find(tank),step*.05,w.position,tank.position]
			if step<900: w.step(stage.effects,.05)
		if step<900: stage.effects.finish(.05)
	print("nearest ",nearest)
	print("surfaces ",seen," min separation ",minimum," speed factor ",slowest)
	var ok=seen[0].has("bridge") and seen[0].has("ramp") and seen[1].has("ford") and minimum>2.5
	var worker=stage.workers[1]
	var h=worker.rig
	var results=[]
	for fill in [0,100]:
		h.set_load(fill)
		stage.effects.cut()
		for frame in 80:
			var q=stage.walk(stage.map.roads[1].line,3.+frame/12.)
			stage.stand(worker,q[0],q[1])
			worker.step(stage.effects,1./60.)
			stage.effects.finish(1./60.)
			# Exclude the initial acceleration impulse from the steady-state comparison.
			if frame==8:
				for index in stage.effects.prints.active:
					stage.effects.prints.tiles[index].fill(Color(0,0,0,0))
		var peak=0.
		for tile in stage.effects.prints.tiles:
			for y in 128:
				for x in 128: peak=maxf(peak,tile.get_pixel(x,y).b)
		results.append([h.position.y,peak,stage.effects.total])
	print("road [height, peak, particles] ",results)
	ok=ok and results[0][0]>results[1][0] and results[0][1]<results[1][1] and results[0][2]<results[1][2]
	var b=stage.workers[0].rig
	h.set_load(0)
	h.mine()
	for i in 212: h._process(1./60.)
	print("mined ",h.load_level)
	ok=ok and h.load_level>0
	h.unload()
	for i in 182: h._process(1./60.)
	print("unloaded ",h.load_level)
	ok=ok and h.load_level==0
	b.build()
	for i in 1116: b._process(1./60.)
	print("build ",b.action," ",b.elapsed)            # the builder keeps no progress of its own: the house has it
	ok=ok and b.action=="build" and b.elapsed>0.
	b.repair()
	for i in 216: b._process(1./60.)
	print("repair ",b.elapsed)
	print("PASS workers" if ok else "FAIL workers")
	quit(0 if ok else 1)
