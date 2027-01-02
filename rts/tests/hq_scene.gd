extends "res://rts/tests/house_scene.gd"
# The headquarters on the real map: auto/run.ps1 hq_shots <what> -> RTS_RUN_DIR/hq/*
#   switch   the camera goes through the change of the near view for the far one in steps of 2 cm, there and back, four looks:
#            no frame may be without the house. Prints PASS / BAD and END PASS n BAD m
#   look     pictures: day and night, four turns, four colours, a tank beside, its five stages, hurt, no energy, the camera of a match
#   swap     the change to the older house as the match does it, frame by frame
#   row      the houses of T1, T2 and T3 side by side, day and night, near and from the height of a match; the crystal and the fan turning
#   RTS_HQ_TIER=2: look and switch with the house of that level of the side
#   price    what six of them cost on the video card, the young ones against the older ones
const Hq=preload("res://hq.gd")
func go():
	var args=OS.get_cmdline_user_args()
	var what:String=args[0] if args else ""
	if not what in ["switch","look","swap","price","row"]:
		print("BAD hq_shots switch | look | swap | price | row")
		quit(1)
		return
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/hq/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	Contact.light(world.sun,world.cam.environment,2)
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	sim=s.sim
	works=sim.works
	sim.purses[0].gift+=300      # energy for all the houses of the pictures
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	await call("hq_"+what)
	print("END PASS %d BAD %d"%[passed,failed])
	quit()

func see(at:Vector2,size:float):
	look(at,size)
	sim.eye_at=at        # a match that stands still does not look round by itself
	sim.eye_far=size*1.25+14.
# The house in the middle of the frame, its mast in it. That of T3 is half as high again.
func centre(c:Vector2,size:float):
	if hq().body.look=="hq_t3_fine":
		see(c+Vector2(0,-3.4).rotated(-deg_to_rad(world.YAW)),size*1.28)
		return
	see(c+Vector2(0,-1.5).rotated(-deg_to_rad(world.YAW)),size)
# The headquarters of the side, standing still, its gate turned so many degrees to the right of the viewer.
func own(turn:=41.,side:=1)->Array:
	var u=hq()
	sim.paused=true
	var b=u.body
	b.set_process(false)
	if OS.get_environment("RTS_HQ_TIER")!="": b.set_tier(int(OS.get_environment("RTS_HQ_TIER")))
	b.set_color(side)
	b.set_working(true)
	b.level=1.
	b.clock=1.16
	b.rotation.y=deg_to_rad(world.YAW+turn)
	b.advance(0.)
	return [b,u.at]

# ---------- the change of the views ----------
var ground:Image
var mask=PackedInt32Array()
func grab()->Image:
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	var side:=mini(im.get_width(),im.get_height())*7/10
	return im.get_region(Rect2i((im.get_width()-side)/2,(im.get_height()-side)/2,side,side))
static func unlike(a:Color,b:Color)->bool: return absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>.09
# The camera looks at the middle of the house from so far: the picture of an orthographic camera does not change with it.
func stand(aim:Vector3,yaw:float,far_:float):
	var cam:Camera3D=world.cam
	cam.size=18.
	cam.rotation_degrees=Vector3(world.PITCH,yaw,0)
	cam.position=aim+cam.basis.z*far_
	cam.near=.5
	cam.far=130.
	world.sun.directional_shadow_max_distance=130.
# Which share of the points where the house is seen still show something that is not the bare ground.
func there(im:Image)->float:
	var w:=im.get_width()
	var n:=0
	for p in mask: if unlike(im.get_pixel(p%w,p/w),ground.get_pixel(p%w,p/w)): n+=1
	return float(n)/maxi(1,mask.size())
func hq_switch():
	var q=own(41.)
	var b=q[0]
	at_hour("day",.5)
	await frames(60)
	s.set_process(false)       # nothing else moves the camera
	s.cam.set_process(false)
	var aim:Vector3=b.global_transform*b.common.get_center()
	for yaw in [-131.,-41.,49.,139.]:
		for open in [false,true]:
			if open and yaw!=-41. and yaw!=139.: continue
			b.clock=6. if open else 1.16
			b.set_working(open)
			b.level=0. if not open else 1.
			b.door=1. if open else 0.
			b.advance(0.)
			stand(aim,yaw,45.)
			await frames(20)
			var near=await grab()
			b.get_node("Model").hide()
			await frames(4)
			ground=await grab()
			b.get_node("Model").show()
			mask=PackedInt32Array()
			var w:=near.get_width()
			for y in range(0,near.get_height(),3):
				for x in range(0,w,3): if unlike(near.get_pixel(x,y),ground.get_pixel(x,y)): mask.append(y*w+x)
			ok("switch, look %d%s: the house is found in the picture"%[yaw," with the door open" if open else ""],mask.size()>800,"%d points"%mask.size())
			for way in [["going away",61.,67.],["coming back",67.,61.]]:
				stand(aim,yaw,way[1])
				await frames(6)
				var empty=[]
				var least=1.
				var steps=int(round(absf(way[2]-way[1])/.02))
				for i in steps+1:
					var d:float=lerpf(way[1],way[2],float(i)/steps)
					stand(aim,yaw,d)
					await process_frame
					var share:float=there(await grab())
					least=minf(least,share)
					if share<.6: empty.append(snappedf(d,.01))
					if i==steps/2 and yaw==49. and not open: (await grab()).save_png(folder+"switch_%s.png"%way[0].replace(" ","_"))
				ok("switch, look %d%s, %s: not one frame without the house"%[yaw," with the door open" if open else "",way[0]],empty.is_empty(),"%d empty of %d, from %s to %s, least %.2f"%[empty.size(),steps+1,str(empty.min()) if empty else "-",str(empty.max()) if empty else "-",least])
		# looked at first from just the limit (the fog shows it, the match puts it up): it has to be there at once
		b.clock=1.16
		b.set_working(false)
		b.door=0.
		b.level=0.
		b.advance(0.)
		for d in [62.5,63.5,64.,64.5,65.5]:
			stand(aim,yaw,45.)
			await frames(3)
			b.hide()
			stand(aim,yaw,d)
			await frames(3)
			b.show()
			await frames(3)
			var share:float=there(await grab())
			ok("switch, look %d: shown first at %.1f m, it is there"%[yaw,d],share>.6,"%.2f"%share)
# ---------- pictures ----------
func tank_by(c:Vector2,side:String,old:Tank)->Tank:
	if old: old.free()
	var t=Tank.new()
	world.add_child(t)
	t.setup("wasp","smoky",side,0,0)
	t.position=world.place(c+Vector2(6.6,6.2).rotated(-deg_to_rad(world.YAW)))
	t.rotation.y=deg_to_rad(world.YAW+120.)
	return t
func hq_look():
	var q=own()
	var b=q[0]
	var c:Vector2=q[1]
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for i in 4:
			b.rotation.y=deg_to_rad(world.YAW+41.+90.*i)
			b.advance(0.)
			centre(c,15.5)
			await frames(90 if i==0 else 8)
			b.advance(0.)
			await frames(2)
			await save("side_%s_%d"%[hour,i])
	b.rotation.y=deg_to_rad(world.YAW+41.)
	b.advance(0.)
	at_hour("day",.5)
	for k in [["gen",Vector2(-3.2,.6)],["gate",Vector2(1.6,2.4)],["mast",Vector2(1.2,-4.2)]]:
		var v:Vector2=k[1]
		see(c+v.rotated(-deg_to_rad(world.YAW)),6.6)
		await frames(10)
		await save("near_"+k[0])
	b.rotation.y+=PI
	b.clock=6.
	b.door=1.
	b.advance(0.)
	see(c+Vector2(-1.6,1.6).rotated(-deg_to_rad(world.YAW)),6.6)
	await frames(10)
	await save("near_door")
	b.clock=1.16
	b.door=0.
	b.shut()
	b.hold(false)
	b.rotation.y-=PI
	b.advance(0.)
	# with a tank of its side, day and night
	var sides=["cyan","green","yellow","purple"]
	var t:Tank=null
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for i in 4:
			b.set_color(i)
			b.advance(0.)
			t=tank_by(c,sides[i],t)
			if b.look=="hq_t3_fine": see(c+Vector2(1.2,-2.2).rotated(-deg_to_rad(world.YAW)),21.)
			else: see(c+Vector2(.8,1.2).rotated(-deg_to_rad(world.YAW)),18.)
			await frames(60 if i==0 else 25)
			b.advance(0.)      # the pools of light on the ground ask for the hour
			await frames(2)
			await save("colour_%s_%d"%[hour,i])
	t=tank_by(c,"green",t)
	b.set_color(1)
	at_hour("day",.5)
	for size in [24.,34.,50.,53.,62.]:
		see(c,size)
		await frames(10)
		await save("game_%d"%int(size))
	at_hour("night",.5)
	for size in [34.,62.]:
		see(c,size)
		await frames(30)
		await save("game_night_%d"%int(size))
	t.free()
	# the five stages
	at_hour("day",.5)
	centre(c,15.5)
	await frames(20)
	for i in 5:
		b.set_build_progress([.19,.39,.59,.79,.97][i])
		b.advance(.5)
		await frames(6)
		await save("stage_%d"%(i+1))
	b.set_build_progress(1.)
	b.level=1.
	# hurt, without energy; the bar of health
	for step in ["whole","half","hurt_80","dark"]:
		b.set_power(step!="dark")
		for i in 90: b.advance(1./60.)
		b.hurt({"half":.5,"hurt_80":.8}.get(step,0.))
		b.advance(0.)
		for size in [15.5,34.]:
			if size==15.5: centre(c,size)
			else: see(c,size)
			await frames(20)
			await save("state_%s_%d"%[step,int(size)])
	b.set_power(true)
	b.hurt(0.)
	b.level=1.
	# the same with its bar over it and its fire
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	if OS.get_environment("RTS_HQ_TIER")!="": sim.purses[0].tier=int(OS.get_environment("RTS_HQ_TIER"))      # the match puts up the house of this level
	hq().hp_left=hq().full*.2
	b.hurt(.8)
	sim.paused=false
	s.set_process(true)
	centre(c,20.)
	await frames(240)
	await save("fire")
	see(c,34.)
	await frames(60)
	await save("fire_34")
	hq().hp_left=hq().full
	b.hurt(0.)

# How it grows: the three levels in a row, and what turns on the last of them.
func hq_row():
	var c:Vector2=own()[1]+hq().get_meta("front")*20.
	hq().body.hide()
	var all=[]
	for i in 3:
		var b=six(true,c+Vector2((i-1)*15.5,0.).rotated(-deg_to_rad(world.YAW)))
		b.set_tier(i+1)
		b.rotation.y=deg_to_rad(world.YAW+41.)
		b.set_process(false)
		b.clock=1.16
		b.advance(0.)
		all.append(b)
	print("ROW ",all.map(func(b): return b.look))
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for size in [27.,45.]:
			see(c+Vector2(0,-2.).rotated(-deg_to_rad(world.YAW)),size)
			await frames(60)
			await save("row_%s_%d"%[hour,int(size)])
	at_hour("day",.5)
	var b=all[2]
	for hour in ["day","night"]:
		at_hour(hour,.5)
		see(c+Vector2(13.,-9.).rotated(-deg_to_rad(world.YAW)),9.)
		await frames(40)
		for i in 4:
			for k in 45: b.advance(1./60.)
			await frames(3)
			await save("turn_%s_%d"%[hour,i])

# Beside a tank of its side (RTS_OWN_TANKS=1: our own one): four colours by day and by night, then from the usual height.
func pair(b,c:Vector2):
	var sides=["cyan","green","yellow","purple"]
	var t:Tank=null
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for i in 4:
			b.set_color(i)
			t=tank_by(c,sides[i],t)
			see(c+Vector2(.8,1.2).rotated(-deg_to_rad(world.YAW)),18.)
			await frames(60 if i==0 else 25)
			b.advance(0.)
			await frames(2)
			await save("pair_%s_%d"%[hour,i])
		b.set_color(1)
		t=tank_by(c,"green",t)
		see(c,34.)
		await frames(25)
		b.advance(0.)
		await frames(2)
		await save("pair_%s_34"%hour)
	t.free()

# The match itself puts the older house in: the study of T2 ends, the flash, the storey printed on top.
func hq_swap():
	var q=own()
	var b=q[0]
	var c:Vector2=q[1]
	await pair(b,c)
	b.set_process(true)
	at_hour("day",.5)
	rich(0,20000.,2000.)
	centre(c,16.5)
	sim.paused=false
	await frames(90)
	issue([hq()],{"type":"research"})
	var r=works.research[0]
	if r==null:
		print("BAD the study did not begin")
		return
	r.left=r.time*.5
	await frames(30)
	await save("swap_study")
	r=works.research[0]
	r.left=.3
	var n:=0
	var before:=true
	var times=[]
	var last:=0
	var at_change:=-1
	while n<200:
		await process_frame
		var now:=Time.get_ticks_usec()
		if last: times.append((now-last)/1000.)
		last=now
		if before and b.tier==2:
			before=false
			at_change=times.size()
		if not before:
			await save("swap_%03d"%n)
			n+=1
			last=0
		elif times.size()>600: break
	ok("swap: the match has put the house of T2 in",not before and b.look==b.file_for(2) and b.tier==2,b.look)
	await frames(60)
	await save("swap_done_t2")
	issue([hq()],{"type":"research"})
	await frames(30)
	r=works.research[0]
	if r:
		r.left=r.time*.5
		await frames(90)
		await save("swap_study_t3")
		works.research[0].left=.2
		n=0
		for i in 400:
			await process_frame
			if b.tier<3: continue
			if n<60 and n%3==0: await save("swap3_%03d"%n)
			n+=1
			if n>=120: break
		await save("swap_done_t3")
	ok("swap: and T3 on top of it",b.tier==3,str(b.tier))
# The long frames round the change, with no picture taken between them.
func hq_price():
	at_hour("day",.5)
	sim.paused=true
	var c:Vector2=hq().at+hq().get_meta("front")*20.
	var view=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view,true)
	# twelve turns, the order turned round every time: a drift of the card does not fall on one of them; what counts is the
	# difference within a turn
	for size in [34.,62.]:
		see(c,size)
		var sums={"none":[],"old":[],"new":[]}
		var more=[]
		for turn in 12:
			var got={}
			var order=["none","old","new"]
			if turn%2: order.reverse()
			for what in order:
				var all=[]
				if what!="none":
					for i in 6: all.append(six(what=="new",c+Vector2((i%3)*13.-13.,(i/3)*13.-6.5)))
				await frames(40)
				var list=[]
				var calls=0
				for i in 240:
					await process_frame
					list.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
					calls=maxi(calls,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				list.sort()
				got[what]=list[120]
				sums[what].append(list[120])
				if turn==0:
					print("COST size %d %s calls %d tris %d"%[size,what,calls,int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
					if what!="none": await save("price_%s_%d"%[what,int(size)])
				for b in all: b.free()
			more.append(got["new"]-got["old"])
		for what in sums:
			sums[what].sort()
			print("COST TOTAL size %d six %s %.3f ms (%.3f..%.3f)"%[size,what,(sums[what][5]+sums[what][6])*.5,sums[what][0],sums[what][-1]])
		more.sort()
		print("COST TOTAL size %d new against old, within a turn: %+.3f ms (half of the turns %+.3f..%+.3f)"%[size,(more[5]+more[6])*.5,more[3],more[8]])
	# the change itself, six at once, against the same six left alone
	see(c,34.)
	var all=[]
	for i in 6: all.append(six(true,c+Vector2((i%3)*13.-13.,(i/3)*13.-6.5)))
	await frames(120)
	for pass_ in 3:
		var times=[]
		var last:=0
		for i in 60:
			await process_frame
			var now:=Time.get_ticks_usec()
			if last: times.append((now-last)/1000.)
			last=now
			if i==30 and pass_>0:
				var from:=Time.get_ticks_usec()
				for b in all:
					b.set_tier(2 if pass_==1 else 1)
					if pass_==1:
						b.flare=1.
						State.hatch(b,"tier_2")
					else: State.clear(b)
				print("COST change of six to T%d: %.3f ms of the processor"%[2 if pass_==1 else 1,(Time.get_ticks_usec()-from)/1000.])
		times.sort()
		print("COST frames %s: median %.2f ms, longest %.2f"%[["left alone","with the change to T2","with the change back"][pass_],times[times.size()/2],times[-1]])
func six(young:bool,at:Vector2)->Node3D:
	var b=load("res://hq.tscn").instantiate()
	world.add_child(b)
	b.set_color(1)
	b.position=world.place(at)
	b.set_working(true)
	b.level=1.
	if not young: b.set_tier(2)
	return b
