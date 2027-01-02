extends "res://rts/tests/factory_scene.gd"
# Frames for the cards of "Что нового" taken from the real match (briefs 275, 278), window off the screen:
#   RTS_OWN_TANKS=1 RTS_ENGINE="--script rts/tests/news_frames.gd" auto/run.ps1 look   -> RTS_RUN_DIR/houses/*.jpg

func go():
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
	at_hour("day",.5)
	var out:Vector2=hq().at+hq().get_meta("front")*24.
	for u in of("harvester")+of("builder"): u.m.p=out+Vector2(60,60); sim.fleet.place(u.m)
	var face:=Vector2(1,.55).normalized()
	hq().body.hide()      # nothing but the machines in these two pictures
	# Raider on the left, the new Corsair M0 on the right
	var far:Vector2=out+Vector2(-14.,8.)
	sim.spawn_tank(0,["wasp","smoky",0,0],far+Vector2(-2.3,1.4),face)
	sim.spawn_tank(0,["hornet","smoky",0,0],far+Vector2(2.3,-1.4),face)
	look(far,7.5)
	await shot("korsar",90)
	# what is still old: Corsair M1, the builder, the harvester
	sim.spawn_tank(0,["hornet","smoky",1,1],out+Vector2(3.6,-.6),face)
	var b=of("builder")
	if b.size():
		b[0].m.p=out+Vector2(-3.8,1.4); b[0].m.dir=face; sim.fleet.place(b[0].m)
	var w=of("harvester")
	if w.size():
		w[0].m.p=out+Vector2(.2,2.2); w[0].m.dir=face; sim.fleet.place(w[0].m)
	look(out,11.)
	await shot("old",8)
	print("END PASS 2 BAD 0")
	quit()
