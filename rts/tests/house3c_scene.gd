extends "res://rts/tests/separator3_scene.gd"
# The radar and the turret of T3 on the real map, window off the screen (briefs 385, 386 in the game, 399):
#   auto/run.ps1 house3c_shots <radar|turret> [two|upgrade|turns|life|built|far|wave|fire|match]  -> RTS_RUN_DIR/houses/*.jpg
const TAG={"radar":"rad","turret":"tur"}
const OLD={"radar":"radar_fine","turret":"turret_t2_fine"}
var type:="radar"
var tag:="rad"

func new_name()->String: return type+"_t3_fine"

func go():
	var args=OS.get_cmdline_user_args()
	type=args[0] if args else "radar"
	tag=TAG[type]
	var part:String=args[1] if args.size()>1 else "two"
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
		await two(type,tag,OLD[type],new_name())
	else:
		sim.purses[0].tier=2 if part=="upgrade" else 3
		await call({"built":"make_it","life":"off","far":"far3","match":"in_match"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func ui(on:bool):
	for n in s.find_children("*","CanvasLayer",true,false): n.visible=on

# The level of the side rises over a standing house.
func upgrade():
	var u=house(type,open_place())
	var b=u.body
	if type=="turret": b.aim(Vector2(.5,.1))
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await shot(tag+"_up_1_t2",150)
	sim.hurt(u,u.full*.2)
	ui(true)
	s.selection.set_units([u])
	await frames(30)
	var was:float=u.hp_left
	sim.purses[0].tier=3
	await frames(8)
	await save(tag+"_up_2_flash","jpg")
	await shot(tag+"_up_3_t3",90)
	await shot(tag+"_up_4_t3",150)
	check(tag+": the house of T3 takes its place; health and pick stay",b.look==new_name() and b.young() and b.merged.visible and u.hp_left==was and s.selection.picked.has(u) and b.crown>4.,"%s, bar %.2f"%[b.look,b.crown])
	s.selection.set_units([])
	ui(false)
	u.hp_left=u.full

# Four colours and four turns of the house, day and night, at one moment of its work.
func turns():
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	if type=="turret": b.aim(Vector2(.6,.1))
	await frames(200)
	b.set_process(false)
	if type=="radar":
		# the antenna towards the viewer
		b.pose(atan2(1.,1.)-atan2(b.rig.out.x,b.rig.out.z),0.)
	for i in 4:
		b.set_color(i)
		if type=="radar": b.pose(atan2(1.,1.)-atan2(b.rig.out.x,b.rig.out.z),0.)
		await shot("%s_colour_%d"%[tag,i],8)
	at_hour("night",.4)
	for i in 4:
		b.set_color(i)
		if type=="radar": b.pose(atan2(1.,1.)-atan2(b.rig.out.x,b.rig.out.z),0.)
		await shot("%s_colour_night_%d"%[tag,i],20)
	clear_colour(u)
	if type=="radar": b.pose(atan2(1.,1.)-atan2(b.rig.out.x,b.rig.out.z),0.)
	at_hour("day",.5)
	var was:float=b.rotation.y
	for i in 4:
		b.rotation.y=was+i*PI/2.
		await shot("%s_turn_%d"%[tag,i],8)
	b.rotation.y=was
	b.set_process(true)

# Without energy, hurt.
func off():
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(200)
	sim.purses[0].reserve("test",999)
	await shot(tag+"_nopower_day",200)
	var before_:float=b.gone if type=="radar" else b.way
	await frames(120)
	var after_:float=b.gone if type=="radar" else b.way
	check(tag+": without energy it goes dark and stands",not b.active and b.level<.05 and absf(after_-before_)<.0001,"level %.2f, %.3f -> %.3f"%[b.level,before_,after_])
	at_hour("night",.4)
	await shot(tag+"_nopower_night",40)
	sim.purses[0].release("test")
	at_hour("day",.5)
	ui(true)
	s.selection.set_units([u])
	await frames(60)
	sim.hurt(u,u.full*.35)
	await shot(tag+"_hurt_1",90)
	sim.hurt(u,u.full*.5)
	await shot(tag+"_hurt_2",150)
	ui(false)
	s.selection.set_units([])

func make_it():
	at_hour("day",.5)
	var u=await work_(type)
	if u==null:
		check(tag+": built",false)
		return
	check(tag+": the builder prints the house of T3",u.body.look==new_name() and u.body.young() and u.body.merged.visible,u.body.look)
	for q in DirAccess.get_files_at(folder):
		if q.begins_with("build_"): DirAccess.rename_absolute(folder+q,folder+tag+"_"+q)
	await shot(tag+"_done",40)

func far3():
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,19.)
	if type=="turret": b.aim(Vector2(.6,.1))
	await frames(240)
	check(tag+": T3 with its far view",b.look==new_name() and b.far!=null)
	b.set_process(false)      # what moves stands where it is for both pictures
	for size in [13,50]:
		look(u.at,float(size))
		for q in [["near",1e6],["far",1.]]:
			b.merged.visibility_range_end=q[1]
			b.far.visibility_range_begin=q[1]
			for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
			await shot("%s_switch_%s_%d"%[tag,q[0],size],30)
	b.ranges()
	b.set_process(true)
	for size in [34.,70.]:
		look(u.at,size)
		await shot("%s_far_%d"%[tag,int(size)],20)

# The wheel goes round until the antenna looks at the viewer (face 1) or away (-1).
func facing(b,face:float):
	var i:=0
	while (Basis(Vector3.UP,b.round_())*Vector3(b.rig.out.x,0,b.rig.out.z)).normalized().dot(Vector3(1,0,1).normalized())*face<.93 and i<1200:
		await process_frame
		i+=1

# The radar hears something: the wave over the grid and the rim, with the antenna facing the viewer and turned away.
func wave():
	var u=house("radar",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(-.6,-.6),9.)
	await frames(240)
	var all:=true
	for face in [1.,-1.]:
		await facing(b,face)
		var name_:="face" if face>0. else "back"
		await shot("rad_still_"+name_,1)
		b.signal_caught(b.global_position+Vector3(-40,0,40))
		for k in 4:
			await shot("rad_wave_%s_%d"%[name_,k],13)
			all=all and b.moving.Wave.is_visible_in_tree()
	check("rad: the wave is seen over the antenna",all)
	await facing(b,1.)
	at_hour("night",.4)
	b.signal_caught(b.global_position+Vector3(-40,0,40))
	await shot("rad_wave_night",25)
	at_hour("day",.5)
	await facing(b,1.)
	look(u.at,24.)
	b.signal_caught(b.global_position+Vector3(-40,0,40))
	await shot("rad_wave_game",25)

# The turret shoots down, level and up; from the side, the flash at the end of the barrel, and the hoist behind.
func fire():
	var u=house("turret",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,10.)
	await frames(60)
	var side:=90.+rad_to_deg(b.rotation.y)
	for p in [["down",-14.],["level",0.],["up",40.]]:
		b.aim(Vector2(0,deg_to_rad(p[1])))
		await frames(100)
		var cam=eye(u,Vector3(0,2.7,.4),side,6.,8.)
		await shot("tur_aim_"+p[0],6)
		var i:int=b.next%2
		var was:float=b.way
		b.shoot()
		await shot("tur_shot_%s_1"%p[0],1)
		var gap:float=b.blast.get_instance_transform(0).origin.distance_to(b.muzzle(i,true).origin)
		await shot("tur_shot_%s_2"%p[0],4)
		await frames(40)
		check("tur: %s, the flash at the end of the new barrel, the belt one step on"%p[0],gap<.2 and absf(b.way-was-b.plan.hoist.belt)<.001,"flash %.3f m from the muzzle, belt %.3f"%[gap,b.way-was])
		back(cam)
		await shot("tur_game_"+p[0],4)
		cam=eye(u,Vector3(0,3.1,-.9),side-20.,42.,4.6)
		await shot("tur_hoist_"+p[0],4)
		back(cam)

# A tank of the other side comes near: the turret of the match aims and fires by itself.
func in_match():
	var u=house(type,open_place())
	var b=u.body
	at_hour("day",.5)
	if type=="radar":
		look(u.at+Vector2(-.6,-.6),12.)
		# a tank of the other side far off; these pictures are taken with the whole map in sight, so the fog is put back for it
		var sight=sim.sight
		sim.sight=func(_team,_u): return false
		sim.spawn_tank(1,["hunter","smoky",1,1],u.at+Vector2(60,30),Vector2.LEFT)
		var k:=0
		while b.wave>b.WAVE and k<1200:
			await process_frame
			k+=1
		sim.sight=sight
		await shot("rad_match",30)
		check("rad: the radar of the match hears the other side by itself",b.wave<b.WAVE and b.moving.Wave.is_visible_in_tree(),"after %d frames, wave %.2f"%[k,b.wave])
		return
	look(u.at+Vector2(0,3.),18.)
	await frames(90)
	var was:float=b.way
	var had:int=b.next
	var foe=null
	for d in [Vector2(0,9),Vector2(9,4),Vector2(-9,4),Vector2(0,-9)]:
		foe=sim.spawn_tank(1,["hunter","smoky",1,1],u.at+d,Vector2.UP)
		for k in 420:
			await process_frame
			if b.next>had: break
		if b.next>had: break
	await shot("tur_match_1",2)
	await shot("tur_match_2",90)
	check("tur: the turret of the match fires by itself, the belt goes on",foe!=null and b.next>had and b.way>was,"shots %d, belt %.3f m"%[b.next-had,b.way-was])
