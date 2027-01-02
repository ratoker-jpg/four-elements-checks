extends "res://rts/tests/own_film.gd"
# Eleven seconds of our own gun with turning barrels in a real match: spin up, fire, run down; close, then from the usual height with the turret following.
# RTS_OWN_TANKS=1 RTS_LEVEL=0 auto/run.ps1 own_gun_film -> RTS_RUN_DIR/own.avi
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
	s=Session.new()
	s.day_mode=OS.get_environment("RTS_HOUR") if OS.has_environment("RTS_HOUR") else "day"
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	line=find()
	var l=int(OS.get_environment("RTS_LEVEL"))
	hero=sim.spawn_tank(0,["viking","vulcan",l,l],line[2],Vector2(.707,-.707))
	foe=sim.spawn_tank(1,["viking","thunder",l,l],line[2]+Vector2(.707,-.707)*9.5,Vector2(-.707,.707))
	for u in [hero,foe]:
		u.body.max_hp*=1000.
		u.body.hp=u.body.max_hp
	issue([foe],{"type":"stop"},false,1)
	issue([hero],{"type":"stop"})
	process_frame.connect(tick)
func tick():
	clock+=1./60.
	var b=hero.body
	var close=clock<7.
	var size=4.6 if close else 11.
	s.cam.size=size
	s.cam.goal_size=size
	s.cam.look_at_point(Vector2(b.position.x,b.position.z)+(Vector2(.707,-.707)*(.4 if close else 3.)),true)
	if stage_==0 and clock>1.2:
		stage_=1
		issue([hero],{"type":"attack","target":foe})
	if stage_==1 and clock>9.:
		stage_=2
		issue([hero],{"type":"stop"})
		foe.body.position.y-=50.
	frame+=1
	if frame%20==0: print("LIFE ",snappedf(clock,.01)," spin ",snappedf(b.spin,.01)," work ",b.work.snapped(Vector4.ONE*.01)," gun ",b.turret_file," visible ",b.visible)
	if clock>11.5:
		process_frame.disconnect(tick)
		print("END film")
		quit()
