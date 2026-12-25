extends "res://rts/tests/fold_scene.gd"
# Review 98, maps2 a23941a: a second match on the same land, the quality changed in the middle of it, the grass from afar.
func again():
	for round_ in 2:
		if round_:
			sight.queue_free()
			await close()
			await second()
		crowd(12)
		print("T match ",round_+1," materials that fold ",world.get_meta("fold_wear").size()," of them alive in the scene ",world.get_meta("fold_wear").filter(func(m): return world.get_meta("folding").any(func(n): return n.material_override==m)).size())
		ok("match %d: three materials fold, no more"%(round_+1),world.get_meta("fold_wear").size()==3)
		dressed(2)
		await still(middle())
		# the setting is changed while the camera stands: all orders of the three, then back
		look("new",40.)
		var first=await shot(6)
		for q in [0,1,0,2,1,2]:
			dressed(q)
			look("new",40.)
			await shot(3)
		var last_=await shot(6)
		print("COST quality there and back, match ",round_+1,": ",differ(first,last_))
		ok("match %d: high after low and medium is the same high"%(round_+1),differ(first,last_)[0]<.05)
		# the real door of the wheel, both ways: the frame before and after the border
		for q in [2,1,0]:
			dressed(q)
			var at:float=Fold.OVER[q][0] if Fold.OVER[q][0]>14. else Fold.OVER[q][1]
			look("new",at-.004)
			var a=await shot(4)
			look("new",at+.004)
			var b=await shot(4)
			look("new",at-.004)
			var c=await shot(4)
			print("COST over the border, match ",round_+1,", quality ",q,", ",at," m: out ",differ(a,b)," back ",differ(b,c)," the same place again ",differ(a,c))
	for q in [0,1]:
		dressed(q)
		for size in [34.,62.]:
			for how in ["old","new"]:
				look(how,size)
				(await shot(5)).save_png("D:/Temp/rts/98/grass_%s_%d_%d_%s.png"%[world.map_name,q,size,how])
	paused=false
	Engine.time_scale=1.
func second():
	var lobby=Lobby.new()
	lobby.preset("1x1")
	for i in lobby.maps.size(): if lobby.maps[i].id==world.map_name: lobby.map=i
	s=Session.new()
	s.day_mode="day"
	root.add_child(s)
	s.start(world,"duel",0,lobby.sides())
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	s.set_process(false)
