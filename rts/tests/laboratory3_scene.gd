extends "res://rts/tests/separator3_scene.gd"
# The laboratory of T3 on the real map, window off the screen (brief 384 in the game, 397):
#   auto/run.ps1 laboratory3_shots [two|upgrade|work|turns|life|built|far]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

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
	sim.purses[0].tier=2 if part in ["two","upgrade"] else 3
	await call({"two":"pair","work":"at_work","built":"make_it","life":"off","far":"far3"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

# The rules (rts/works.gd) let it work only over a study: one of this section that never ends, "" - none.
func study(u,section:String):
	u.job.queue.clear()
	var book:Dictionary=works.tech.book
	for id in book:
		if book[id].section!=section: continue
		u.job.queue.append({"id":works.produce.next_item,"study":id,"cost":0.,"elements":0.,"time":1e9,"left":1e9})
		works.produce.next_item+=1
		break
	u.body.set_section(section,true)

func lab(c:Vector2i,team:=0,section:="guns"):
	var u=put_down("laboratory",c,team)
	study(u,section)
	return u

# T2 of the player and T3 of the other side (in the colour of the player), both over a study, a tank between them.
func pair():
	sim.purses[1].tier=3
	var a=lab(open_place())
	var c=works.build.cell_of(a.at)
	var b=null
	for d in [Vector2i(3,0),Vector2i(-3,0),Vector2i(3,1),Vector2i(-3,1),Vector2i(3,-1),Vector2i(4,0),Vector2i(-4,0),Vector2i(0,3)]:
		if works.build.can_build(0,"laboratory",c+d,-1.,false)=="":
			b=lab(c+d,1,"hulls")
			break
	if b==null: b=lab(open_place(),1,"hulls")
	clear_colour(b)
	var mid:Vector2=(a.at+b.at)*.5
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=mid+Vector2(0,4.6)
		sim.fleet.place(tank[0].m)
	await frames(240)
	check("T2 and T3 stand side by side with a tank",a.body.look=="laboratory_t2_fine" and b.body.look=="laboratory_t3_fine" and tank.size()>0,"%s %s"%[a.body.look,b.body.look])
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(mid,19.)
		await shot("two_"+hour,60)
		look(mid,34.)
		await shot("two_%s_34"%hour,20)

# The level of the side rises over a study.
func upgrade():
	var u=lab(open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.5),13.)
	await shot("up_1_t2",180)
	sim.hurt(u,u.full*.2)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	await frames(30)
	var was=[u.hp_left,b.low]
	sim.purses[0].tier=3
	await frames(8)
	await save("up_2_flash","jpg")
	await shot("up_3_t3",90)
	await shot("up_4_t3",150)
	check("the house of T3 takes its place over the study; health and pick stay, the arch rides",b.look=="laboratory_t3_fine" and b.merged.visible and u.hp_left==was[0] and s.selection.picked.has(u) and b.section=="guns" and b.way>.05 and b.curtain>.99,"%s, way %.2f, curtain %.2f"%[b.look,b.way,b.curtain])
	s.selection.set_units([])
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	u.hp_left=u.full

# At work and at rest, the arch at three places.
func at_work():
	var u=lab(open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(150)
	var places=[]
	for i in 3:
		b.way=[.005,.25,.495][i]
		await shot("arch_%d"%i,4)
		places.append(snappedf(b.moving.Arch.position.z,.01))
		var cam=eye(u,Vector3(1.3,3.4,1.5),20.,35.,4.6)
		await shot("arch_close_%d"%i,4)
		back(cam)
	check("the arch at its stand, half way and at the far end",places[1]>places[0]+.5 and places[2]>places[1]+.5,str(places))
	b.way=.25
	at_hour("night",.4)
	var cam=eye(u,Vector3(1.3,3.4,1.5),20.,35.,4.6)
	await shot("curtain_night",30)
	back(cam)
	await shot("study_night",10)
	at_hour("day",.5)
	cam=eye(u,Vector3(1.3,3.4,1.5),20.,35.,4.6)
	b.way=.25
	await shot("curtain_1",4)
	b.way=.25
	await shot("curtain_2",18)
	back(cam)
	study(u,"")
	await frames(1000)
	await shot("idle_day",10)
	check("with nothing to study the arch is at its stand and dark",b.way==0. and b.curtain==0.,"way %.2f curtain %.2f"%[b.way,b.curtain])
	at_hour("night",.4)
	await shot("idle_night",10)

# Four colours, four turns of the house, day and night.
func turns():
	var u=lab(open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(200)
	for i in 4:
		b.set_color(i)
		b.way=.25
		await shot("t3_colour_%d"%i,8)
	at_hour("night",.4)
	for i in 4:
		b.set_color(i)
		b.way=.25
		await shot("t3_colour_night_%d"%i,20)
	clear_colour(u)
	at_hour("day",.5)
	var was:float=b.rotation.y
	for i in 4:
		b.rotation.y=was+i*PI/2.
		b.way=.25
		await shot("t3_turn_%d"%i,8)
	b.rotation.y=was

# Without energy, hurt.
func off():
	var u=lab(open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(360)
	sim.purses[0].reserve("test",999)
	await shot("nopower_day",180)
	var stands:float=b.moving.Arch.position.z
	at_hour("night",.4)
	await shot("nopower_night",60)
	check("without energy it goes dark, the arch comes to a halt and stands",not b.working and b.level<.05 and b.curtain==0. and b.moving.Arch.position.z==stands,"level %.2f, z %.3f %.3f"%[b.level,stands,b.moving.Arch.position.z])
	sim.purses[0].release("test")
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
	var u=await work_("laboratory")
	if u==null:
		check("built",false)
		return
	check("the builder prints the house of T3",u.body.look=="laboratory_t3_fine" and u.body.merged.visible,u.body.look)
	await shot("build_done",40)

# Near and far view of the same house from the same place: close, and where the game really changes them.
func far3():
	var u=lab(open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,19.)
	await frames(360)
	check("T3 with its far view",b.look=="laboratory_t3_fine" and b.far!=null)
	b.set_process(false)      # arch and pictures stand where they are for both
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
