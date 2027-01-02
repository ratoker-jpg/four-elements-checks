extends "res://rts/tests/gensep_scene.gd"
# The generator and the separator of T2 on the real map, window off the screen (briefs 379, 380):
#   auto/run.ps1 house2_shots [two|work|life|built|far]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m
const HOUSES={"powerplant":["gen","generator"],"separator":["sep","separator"]}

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
	for t in 2: sim.purses[t].gift+=300      # energy for all the houses of the pictures
	for type in HOUSES:
		sim.purses[0].tier=1
		sim.purses[1].tier=2
		var tag:String=HOUSES[type][0]
		await call({"built":"printed","work":"busy","life":"dark"}.get(part,part),type,tag,HOUSES[type][1]+"_fine",HOUSES[type][1]+"_t2_fine")
		for u in of(type):      # forget() leaves the model standing: the next house must not stand inside it
			var body=u.body
			sim.forget(u)
			if is_instance_valid(body): body.queue_free()
		await frames(10)
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func clear_colour(u): u.body.set_color(sim.color(0))

# T1 of the player and T2 of the other side (in the colour of the player) with a tank between them.
func two(type:String,tag:String,old:String,new:String):
	var a=house(type,open_place())
	var c=works.build.cell_of(a.at)
	var b=null
	for d in [Vector2i(3,0),Vector2i(-3,0),Vector2i(3,1),Vector2i(-3,1),Vector2i(3,-1),Vector2i(4,0),Vector2i(-4,0),Vector2i(0,3)]:
		if works.build.can_build(0,type,c+d,-1.,false)=="":
			b=put_down(type,c+d,1)
			break
	if b==null: b=put_down(type,open_place(),1)
	if type=="separator": b.job.store=4000.
	clear_colour(b)
	var mid:Vector2=(a.at+b.at)*.5
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=mid+Vector2(0,4.6)
		sim.fleet.place(tank[0].m)
	await frames(30)
	check(tag+": T1 and T2 stand side by side",a.body.look==old and b.body.look==new and tank.size()>0,"%s %s"%[a.body.look,b.body.look])
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(mid,19.)
		await shot(tag+"_two_"+hour,60)
		look(mid,34.)
		await shot("%s_two_%s_34"%[tag,hour],20)
	at_hour("day",.5)

func angle(b,part:String)->float: return b.moving[part].rotation.y if part=="Coils" else b.moving[part].rotation.z

# The four colours, then the level of the side rises with the house at work; the separator also takes a load.
func busy(type:String,tag:String,old:String,new:String):
	var u=house(type,open_place())
	var b=u.body
	var moved="Coils" if type=="powerplant" else "Drum"
	at_hour("day",.5)
	look(u.at+Vector2(0,.8),13.)
	await shot(tag+"_up_t1",90)
	sim.hurt(u,u.full*.2)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	await frames(30)
	var was=[u.hp_left,b.crown if type=="powerplant" else b.low]
	sim.purses[0].tier=2
	await frames(8)
	await save(tag+"_up_flash","jpg")
	await shot(tag+"_up_t2",90)
	var bar:float=b.crown if type=="powerplant" else b.low
	check(tag+": the house of T2 takes its place, health and pick stay, the bar goes up",b.look==new and b.young() and b.merged.visible and u.hp_left==was[0] and s.selection.picked.has(u) and bar>was[1],"%s, bar %.2f -> %.2f"%[b.look,was[1],bar])
	s.selection.set_units([])
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	u.hp_left=u.full
	var a=angle(b,moved)
	await shot(tag+"_turn_1",30)
	await shot(tag+"_turn_2",45)
	check(tag+": it works on after the change",absf(wrapf(angle(b,moved)-a,-PI,PI))>.3 and b.level>.95,"%s %.2f -> %.2f, level %.2f"%[moved,a,angle(b,moved),b.level])
	for i in 4:
		b.set_color(i)
		await shot("%s_side_%d"%[tag,i],30)
	at_hour("night",.4)
	for i in 4:
		b.set_color(i)
		await shot("%s_side_night_%d"%[tag,i],20)
	clear_colour(u)
	at_hour("day",.5)
	if type=="separator":
		look(u.at+Vector2(0,2.6),13.)
		var each=func(i):
			await process_frame
			if i in [100,205,240,300]: await save("sep_tip_%d"%i,"jpg")
			if i==240: check("sep: the harvester stands at the tray and pours",not b.tray().is_empty())
		b.external_load=true
		var w=await tipping(u,each)
		b.external_load=false
		w.queue_free()

# Without energy and hurt.
func dark(type:String,tag:String,_old:String,new:String):
	sim.purses[0].tier=2
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,19.)
	await frames(60)
	sim.purses[0].reserve("test",999)
	await shot(tag+"_nopower_day",150)
	at_hour("night",.4)
	await shot(tag+"_nopower_night",10)
	if type=="separator": check("sep: without energy it goes dark",b.look==new and not b.working and b.level<.05,"working %s level %.2f"%[b.working,b.level])
	else: check("gen: short of energy the generator works on",b.look==new and b.powered and b.level>.95,"level %.2f"%b.level)
	sim.purses[0].release("test")
	at_hour("day",.5)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	await frames(60)
	sim.hurt(u,u.full*.35)
	await shot(tag+"_hurt_1",90)
	sim.hurt(u,u.full*.5)
	await shot(tag+"_hurt_2",150)
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	s.selection.set_units([])

func printed(type:String,tag:String,_old:String,new:String):
	sim.purses[0].tier=2
	at_hour("day",.5)
	var u=await work_(type)
	if u==null:
		check(tag+": built",false)
		return
	check(tag+": the builder prints the house of T2",u.body.look==new and u.body.young() and u.body.merged.visible,u.body.look)
	for q in DirAccess.get_files_at(folder):
		if q.begins_with("build_"): DirAccess.rename_absolute(folder+q,folder+tag+"_"+q)
	await shot(tag+"_done",40)

func far(type:String,tag:String,_old:String,new:String):
	sim.purses[0].tier=2
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,50.)
	await frames(60)
	check(tag+": T2 with its far view",b.look==new and b.far!=null)
	for q in [["near",1e6],["far",1.]]:
		b.merged.visibility_range_end=q[1]
		b.far.visibility_range_begin=q[1]
		for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
		await shot(tag+"_switch_"+q[0],30)
	b.ranges()
	for size in [34.,70.,95.]:
		look(u.at,size)
		await shot("%s_far_%d"%[tag,int(size)],20)

# As house_scene.gd, but the separator has no receive(): the harvester pours onto its tray, as in the match (rts/harvest.gd).
func tipping(u,each:Callable):
	var w=world.add_worker("harvester",1850.)
	w.rig.set_color(u.body.color_index)
	w.rig.set_process(false)
	w.rig.set_load(100)
	var dock=u.body.get_node("UnloadPoint")
	var stop=Vector2(dock.global_position.x,dock.global_position.z)
	w.rotation.y=PI
	for i in 320:
		w.position=world.place(stop+Vector2(0,5.2*(1.-smoothstep(0.,150.,i))))
		if i==155:
			if w.rig.has_method("aim"): w.rig.aim(u.body.tray())
			w.rig.unload()
		w.rig._process(1./60.)
		w.step(world.effects,1./60.)
		await each.call(i)
	return w
