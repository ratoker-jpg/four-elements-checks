extends "res://rts/tests/kit.gd"
# Ten seconds of our own tank driving through the place of brief 106: along the road, over the grass past the crystals and the rocks.
# RTS_OWN_TANKS=1 auto/run.ps1 nature_film [night] -> RTS_RUN_DIR/nature.avi. RTS_NATURE=off films it as it was.
const LENGTH=10.5
const WAY=[Vector2(-38,-23.2),Vector2(-27,-21.5),Vector2(-20.,-26.5),Vector2(-13.5,-24.5)]
var hero
var clock=0.
func _initialize(): go.call_deferred()
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	await stage()
	s=Session.new()
	s.day_mode="night" if "night" in OS.get_cmdline_user_args() else "day"
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	s.marks.visible=false
	sim=s.sim
	hero=sim.spawn_tank(0,["viking","thunder",0,0],WAY[0],(WAY[1]-WAY[0]).normalized())
	for i in range(1,WAY.size()): issue([hero],{"type":"move","point":WAY[i]},i>1)
	s.cam.size=17.
	s.cam.goal_size=17.
	process_frame.connect(tick)
func tick():
	clock+=1./60.
	var b=hero.body
	var at=Vector2(b.position.x,b.position.z)
	s.cam.goal_size=lerpf(17.,12.5,smoothstep(.5,4.,clock)) if clock<7.5 else lerpf(12.5,30.,smoothstep(7.5,10.,clock))
	s.cam.size=s.cam.goal_size
	s.cam.look_at_point(at+Vector2(-b.basis.z.x,-b.basis.z.z)*1.2,clock<.1)
	if clock>LENGTH:
		process_frame.disconnect(tick)
		print("END film at ",at)
		quit()
