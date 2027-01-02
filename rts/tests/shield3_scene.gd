extends "res://rts/tests/shield_scene.gd"
# The shield generator of T3 in its new look on the real map, window off the screen (brief 396 in the game, 398):
#   auto/run.ps1 shield3_shots [two|open|turns|life|built|far]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m
const Field=preload("res://rts/shield.gd")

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
	sim.purses[0].tier=3
	await call({"two":"with_tank","open":"petals","built":"make_it","life":"off","far":"far3"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func house():
	var u=put_down("shield",open_place())
	u.body.set_color(sim.color(0))
	return u

# The petals held where the picture wants them.
func held(b,open:float):
	b.set_process(false)
	b.set_working(open>0.)
	b.open=open
	b.level=1. if open>0. else 0.
	b.advance(0.)

var before:Camera3D
# A camera of its own; degrees: 0 is the front.
func eye(u,at:Vector3,az:float,el:float,size:float)->Camera3D:
	var cam=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=size
	world.add_child(cam)
	var t:Vector3=u.body.global_transform*at
	var a=deg_to_rad(az)
	var e=deg_to_rad(el)
	cam.look_at_from_position(t+Vector3(sin(a)*cos(e),sin(e),cos(a)*cos(e))*40.,t)
	before=root.get_camera_3d()
	cam.current=true
	return cam

func back(cam:Camera3D):
	before.current=true
	cam.queue_free()

# The house with a tank beside it, day and night, at the heights of the game.
func with_tank():
	var u=house()
	var b=u.body
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=u.at+Vector2(-1.5,6.2)
		sim.fleet.place(tank[0].m)
	await frames(240)
	check("the house of T3 stands with a tank, new model",b.look=="shield_t3_fine" and b.young() and b.merged.visible and tank.size()>0 and b.open==1.,"%s, %d triangles"%[b.look,b.plan.triangles])
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at+Vector2(0,1.5),13.)
		await shot("two_"+hour,60)
		look(u.at+Vector2(0,1.5),34.)
		await shot("two_%s_34"%hour,20)

# Closed, half open, open; then the field it gives to a tank.
func petals():
	var u=house()
	var b=u.body
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=u.at+Vector2(0,6.6)
		sim.fleet.place(tank[0].m)
	at_hour("day",.5)
	look(u.at+Vector2(0,1.),13.)
	await frames(200)
	var high=[]
	for i in 3:
		held(b,i*.5)
		high.append(b.moving.Petal0.transform.basis.get_euler().x)
		await shot("petals_%d"%i,12)
		var cam=eye(u,Vector3(0,2.4,0),30.,35.,9.5)
		await shot("petals_close_%d"%i,4)
		back(cam)
	check("closed, half open and open differ; the rods stand by the petals",absf(high[2]-high[0])>.35 and absf(high[1]-high[0])>.1 and b.moving.has("Rod7"),str(high))
	b.validate_motion()
	b.set_process(true)
	await frames(60)
	var given=0
	for t in tank.slice(0,1):
		Field.on(t.body,sim.color(0))
		b.give()
		given+=1
	await shot("field_day",90)
	at_hour("night",.4)
	await shot("field_night",30)
	check("the field stands over the tank",given==1 and Field.of(tank[0].body)!=null)

# Four colours, four turns of the house, the two boxes at the back close.
func turns():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(200)
	for i in 4:
		b.set_color(i)
		await shot("t3_colour_%d"%i,8)
	at_hour("night",.4)
	for i in 4:
		b.set_color(i)
		await shot("t3_colour_night_%d"%i,20)
	b.set_color(sim.color(0))
	at_hour("day",.5)
	var was:float=b.rotation.y
	for i in 4:
		b.rotation.y=was+i*PI/2.
		await shot("t3_turn_%d"%i,8)
	b.rotation.y=was
	for i in 2:
		var cam=eye(u,Vector3(0,1.6,0),[140.,220.][i],28.,8.6)
		await shot("back_%d"%i,8)
		back(cam)

# Without energy, hurt.
func off():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(360)
	sim.purses[0].reserve("test",999)
	await shot("nopower_day",220)
	at_hour("night",.4)
	await shot("nopower_night",60)
	check("without energy the petals close and the core is dark",b.open==0. and not b.core.visible and b.level==0.,"open %.2f level %.2f"%[b.open,b.level])
	sim.purses[0].release("test")
	at_hour("day",.5)
	await frames(200)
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
	var u=await work_("shield")
	check("the builder prints the house of T3",u!=null and u.body.look=="shield_t3_fine" and u.body.merged.visible and u.body.moving.Rod3.visible)
	if u:
		look(u.at,14.)
		await shot("build_done",60)

# Near and far view of the same house from the same place: close, and where the game really changes them.
func far3():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at,19.)
	await frames(360)
	check("T3 with its far view",b.look=="shield_t3_fine" and b.far!=null)
	b.set_process(false)      # petals stand where they are for both
	for size in [13,50]:
		look(u.at,float(size))
		for q in [["near",1e6],["far",1.]]:
			b.merged.visibility_range_end=q[1]
			b.far.visibility_range_begin=q[1]
			for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
			await shot("switch_%s_%d"%[q[0],size],30)
	b.ranges()
	b.set_process(true)
	for size in [34.,70.]:
		look(u.at,size)
		await shot("far_%d"%int(size),20)
