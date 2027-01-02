extends "res://rts/tests/house2_scene.gd"
# The generator of T3 on the real map, window off the screen (brief 390):
#   auto/run.ps1 generator3_shots [two|upgrade|turns|life|built|far]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "two"
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/houses/"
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
	rich(0,4000.,300.)
	for t in 2: sim.purses[t].gift+=300
	if part=="two":
		sim.purses[0].tier=2
		sim.purses[1].tier=3
		await two("powerplant","gen3","generator_t2_fine","generator_t3_fine")
	else:
		sim.purses[0].tier=3
		if part=="upgrade": sim.purses[0].tier=2
		await call({"built":"make_it","life":"off","far":"far3"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func ring(b)->float: return rad_to_deg(b.moving.Flywheel.rotation.y)

func upgrade():
	var u=house("powerplant",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.8),13.)
	await shot("up_1_t2",90)
	sim.hurt(u,u.full*.2)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	await frames(30)
	var was=[u.hp_left,b.crown]
	sim.purses[0].tier=3
	await frames(8)
	await save("up_2_flash","jpg")
	await shot("up_3_t3",90)
	check("the house of T3 takes its place, health and pick stay, the bar goes up",b.look=="generator_t3_fine" and b.merged.visible and u.hp_left==was[0] and s.selection.picked.has(u) and b.crown>was[1],"%s, bar %.2f -> %.2f"%[b.look,was[1],b.crown])
	s.selection.set_units([])
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	u.hp_left=u.full
	await frames(200)
	look(u.at+Vector2(0,.3),10.)
	var seen=[]
	for i in 3:
		await shot("ring_%d"%(i+1),50)
		seen.append(ring(b))
	check("in the match the ring turns",b.pace>.99 and absf(wrapf(seen[2]-seen[0],-180.,180.))>10.,"angles %s, pace %.2f"%[str(seen.map(func(q): return snappedf(q,.1))),b.pace])

# Four colours, four turns of the house (the camera of the game does not turn), day and night.
func turns():
	var u=house("powerplant",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.5),12.)
	await frames(90)
	for i in 4:
		b.set_color(i)
		await shot("t3_colour_%d"%i,8)
	at_hour("night",.4)
	for i in 4:
		b.set_color(i)
		await shot("t3_colour_night_%d"%i,20)
	clear_colour(u)
	at_hour("day",.5)
	var was:float=b.rotation.y
	for i in 4:
		b.rotation.y=was+i*PI/2.
		await shot("t3_turn_%d"%i,8)
	b.rotation.y=was

func off():
	var u=house("powerplant",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(240)
	sim.purses[0].reserve("test",999)
	await shot("nopower_day",150)
	check("short of energy the generator works on, the ring too",b.powered and b.pace>.99,"pace %.2f"%b.pace)
	sim.purses[0].release("test")
	b.set_process(false)      # the match gives the energy back at once: the house is switched off by hand
	b.set_power(false)
	for i in 240: b.advance(1./60.)
	var at:=ring(b)
	await shot("off_day",20)
	at_hour("night",.4)
	await shot("off_night",10)
	check("switched off the ring stands and the lamps are dark",b.pace==0. and b.level<.05 and ring(b)==at,"pace %.2f level %.2f"%[b.pace,b.level])
	b.set_power(true)
	b.set_process(true)
	at_hour("day",.5)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	await frames(60)
	sim.hurt(u,u.full*.35)
	await shot("hurt_1",90)
	sim.hurt(u,u.full*.5)
	await shot("hurt_2",150)
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()

func make_it():
	at_hour("day",.5)
	var u=await work_("powerplant")
	if u==null:
		check("built",false)
		return
	check("the builder prints the house of T3",u.body.look=="generator_t3_fine" and u.body.merged.visible,u.body.look)
	await shot("build_done",40)

# Near and far view of the same house from the same place: close, and where the game really changes them.
func far3():
	var u=house("powerplant",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,19.)
	await frames(240)
	check("T3 with its far view",b.look=="generator_t3_fine" and b.far!=null)
	b.set_process(false)      # the ring stands where it is for both pictures
	for size in [13,50]:
		look(u.at,float(size))
		for q in [["near",1e6],["far",1.]]:
			b.merged.visibility_range_end=q[1]
			b.far.visibility_range_begin=q[1]
			for k in b.moving: b.moving[k].visibility_range_end=q[1]
			await shot("switch_%s_%d"%[q[0],size],30)
	b.ranges()
	b.set_process(true)
	for size in [34.,70.]:
		look(u.at,size)
		await shot("far_%d"%int(size),20)
