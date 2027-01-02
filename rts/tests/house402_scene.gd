extends "res://rts/tests/factory_scene.gd"
# The headquarters and the weapons workshop of T3 in their new look on the real map, window off the screen (brief 402):
#   auto/run.ps1 house402_shots [crystal|exit|shop|turns|life|far|built]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m
# What hq_shots (look, row, swap, switch; RTS_HQ_TIER=3) and workshop_shots show already is not repeated here.

const SIDES=["cyan","green","yellow","purple"]

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "crystal"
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
	sim.purses[0].gift+=300
	sim.purses[0].tier=3
	await call({"exit":"way_out","far":"far3","built":"make_it","life":"live"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

var before:Camera3D
# A camera of its own; degrees: 0 is the front of the house.
func eye(b,at:Vector3,az:float,el:float,size:float)->Camera3D:
	var cam=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=size
	world.add_child(cam)
	var t:Vector3=b.global_transform*at
	var a=deg_to_rad(az)+b.global_rotation.y
	var e=deg_to_rad(el)
	cam.look_at_from_position(t+Vector3(sin(a)*cos(e),sin(e),cos(a)*cos(e))*40.,t)
	before=root.get_camera_3d()
	cam.current=true
	return cam

func back(cam:Camera3D):
	before.current=true
	cam.queue_free()

func tank_by(at:Vector2,off:Vector2,side:String,old:Tank)->Tank:
	if old: old.free()
	var t=Tank.new()
	world.add_child(t)
	t.setup("wasp","smoky",side,0,0)
	t.position=world.place(at+off.rotated(-deg_to_rad(world.YAW)))
	t.rotation.y=deg_to_rad(world.YAW+120.)
	return t

func head():
	var u=hq()
	var b=u.body
	b.set_tier(3)
	b.set_color(sim.color(0))
	b.set_working(true)
	return u

func smithy():
	var u=put_down("workshop",open_place())
	u.body.set_color(sim.color(0))
	return u

# The crystal close, from four sides, in four colours, by day and by night.
func crystal():
	var u=head()
	var b=u.body
	at_hour("day",.5)
	look(u.at,19.)
	await frames(300)
	check("the headquarters of T3 stands in its new look",b.look=="hq_t3_fine" and b.young() and b.plan.triangles<9000 and b.halo.size()==2 and b.moving.Crystal.visible,"%s, %d triangles"%[b.look,b.plan.triangles])
	var cam=eye(b,Vector3(-.42,10.,-.42),41.,30.,7.)
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		for i in 4:
			b.set_color(i)
			await shot("crystal_%s_%d"%[hour,i],30)
	b.set_color(sim.color(0))
	back(cam)
	for i in 4:
		at_hour("day",.5)
		cam=eye(b,Vector3(-.42,10.,-.42),41.+90.*i,30.,7.)
		await shot("crystal_side_%d"%i,8)
		back(cam)

# A worker leaves the headquarters beside its gate.
func way_out():
	var u=head()
	var b=u.body
	at_hour("day",.5)
	var front:Vector2=u.get_meta("front")
	look(u.at+front*6.,24.)
	await frames(200)
	var was=sim.units_of(0).filter(func(v): return v.kind=="harvester").size()
	var q=works.produce.worker_item("harvester",0.)
	q.left=.3
	u.job.queue.append(q)
	for i in 5:
		await shot("exit_%d"%i,20 if i else 35)
	check("the worker has left the headquarters",sim.units_of(0).filter(func(v): return v.kind=="harvester").size()==was+1 and u.job.queue.is_empty())
	at_hour("night",.4)
	await shot("exit_night",40)

# The workshop beside a tank: four colours by day and by night; the crane at both ends.
func shop():
	var u=smithy()
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,1.),13.)
	await frames(240)
	check("the workshop of T3 stands in its new look",b.look=="workshop_t3_fine" and b.young() and b.plan.triangles<9000,"%s, %d triangles"%[b.look,b.plan.triangles])
	var t:Tank=null
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		for i in 4:
			b.set_color(i)
			t=tank_by(u.at,Vector2(1.5,6.),SIDES[i],t)
			look(u.at+Vector2(0,1.6),13.)
			await shot("shop_%s_%d"%[hour,i],30)
		b.set_color(sim.color(0))
		t=tank_by(u.at,Vector2(1.5,6.),"green",t)
		look(u.at,34.)
		await shot("shop_%s_34"%hour,20)
	t.free()
	at_hour("day",.5)
	b.set_process(false)
	b.pace=1.
	b.level=1.
	for i in 2:
		b.way=float(i)
		b.turn=1.3*i
		b.advance(0.)
		b.validate_motion()
		var cam=eye(b,Vector3(.3,2.,.6),20.,28.,7.4)
		await shot("crane_%d"%i,8)
		back(cam)
		look(u.at,13.)
		await shot("crane_game_%d"%i,8)
	check("the two ends of the crane differ",absf(rad_to_deg(b.moving.Crane.transform.basis.get_euler().y))>10.)

# Four turns of each, the back of them.
func turns():
	var u=smithy()
	var b=u.body
	at_hour("day",.5)
	look(u.at,13.)
	await frames(200)
	var was:float=b.rotation.y
	for i in 4:
		b.rotation.y=was+i*PI/2.
		await shot("shop_turn_%d"%i,8)
	b.rotation.y=was

# Without energy, hurt: the fire must be seen over the roof.
func live():
	var u=smithy()
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),13.)
	await frames(300)
	sim.purses[0].reserve("test",999)
	await shot("shop_nopower_day",200)
	at_hour("night",.4)
	await shot("shop_nopower_night",40)
	check("without energy the workshop is dark and still",b.level==0. and not b.bay.visible)
	sim.purses[0].release("test")
	at_hour("day",.5)
	await frames(200)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	await frames(30)
	sim.hurt(u,u.full*.6)
	await shot("shop_hurt_1",150)
	sim.hurt(u,u.full*.22)
	await shot("shop_fire",200)
	at_hour("night",.4)
	await shot("shop_fire_night",60)
	at_hour("day",.5)
	for i in 4:
		b.rotation.y+=PI/2.
		await shot("shop_fire_turn_%d"%i,60)

func make_it():
	at_hour("day",.5)
	var u=await work_("workshop")
	check("the builder prints the workshop of T3",u!=null and u.body.look=="workshop_t3_fine" and u.body.merged.visible and u.body.moving.Gun.visible)
	if u:
		look(u.at,13.)
		await shot("shop_build_done",40)
		for i in 5:
			u.body.set_build_progress([.19,.39,.59,.79,.97][i])
			u.body.advance(.5)
			await shot("shop_stage_%d"%(i+1),8)
		u.body.set_build_progress(1.)

# Near and far view of the same house from the same place: close, and where the game really changes them.
func far3():
	at_hour("day",.5)
	var h=head()
	var w=smithy()
	await frames(360)
	for pair_ in [["hq",h,19.],["shop",w,13.]]:
		var u=pair_[1]
		var b=u.body
		look(u.at,float(pair_[2]))
		await frames(20)
		check("%s of T3 with its far view"%pair_[0],b.young() and b.far!=null)
		b.set_process(false)
		for size in [pair_[2],50.]:
			look(u.at,float(size))
			for q in [["near",1e6],["far",1.]]:
				b.merged.visibility_range_end=q[1]
				b.far.visibility_range_begin=q[1]
				for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
				await shot("%s_switch_%s_%d"%[pair_[0],q[0],size],30)
		b.ranges()
		b.set_process(true)
		for size in [34.,70.]:
			look(u.at,size)
			await shot("%s_far_%d"%[pair_[0],int(size)],20)
