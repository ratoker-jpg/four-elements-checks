extends "res://rts/tests/house2_scene.gd"
# The separator of T3 on the real map, window off the screen (brief 383 in the game, 395):
#   auto/run.ps1 separator3_shots [two|upgrade|turns|life|built|far|comb|sieves]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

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
		await two("separator","sep3","separator_t2_fine","separator_t3_fine")
	else:
		sim.purses[0].tier=2 if part=="upgrade" else 3
		await call({"built":"make_it","life":"off","far":"far3","comb":"combine","sieves":"swing_"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

# The level of the side rises while the harvester stands at the tray and pours.
func upgrade():
	var u=house("separator",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,2.2),13.)
	await shot("up_1_t2",90)
	sim.hurt(u,u.full*.2)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	await frames(30)
	var was=[u.hp_left,b.low]
	var seen={}
	var each=func(i):
		await process_frame
		if i==225: await save("up_2_pour_t2","jpg")
		if i==232:
			sim.purses[0].tier=3
		if i==240: await save("up_3_flash","jpg")
		if i==262:
			seen.tray=b.tray()
			seen.look=b.look
			await save("up_4_pour_t3","jpg")
	b.external_load=true
	var w=await tipping(u,each)
	b.external_load=false
	w.queue_free()
	await shot("up_5_t3",60)
	check("the house of T3 takes its place while the harvester pours; health, pick and the tray stay, the bar goes up",seen.get("look","")=="separator_t3_fine" and b.merged.visible and u.hp_left==was[0] and s.selection.picked.has(u) and b.low>was[1] and not seen.get("tray",[]).is_empty(),"%s, bar %.2f -> %.2f"%[b.look,was[1],b.low])
	s.selection.set_units([])
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	u.hp_left=u.full

var before:Camera3D
# A camera of its own looks at a point of the house from the given side; degrees: 0 is the front, the side of the tray.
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

# Four colours, four turns of the house, day and night; the tanks close, to see minerals and crystals in the dark.
func turns():
	var u=house("separator",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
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
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		var cam=eye(u,Vector3(-1.5,1.7,-2.),-45.,30.,5.)
		await shot("tanks_"+hour,30)
		back(cam)

# Without energy, hurt.
func off():
	var u=house("separator",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(200)
	sim.purses[0].reserve("test",999)
	await shot("nopower_day",180)
	at_hour("night",.4)
	await shot("nopower_night",10)
	var rest=["SieveA","SieveB","SieveC"].map(func(k): return b.moving[k].rotation.y)
	check("without energy it goes dark, the sieves come to the middle and stand",not b.working and b.level<.05 and rest.all(func(q): return absf(q)<.001),"level %.2f %s"%[b.level,str(rest)])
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
	var u=await work_("separator")
	if u==null:
		check("built",false)
		return
	check("the builder prints the house of T3",u.body.look=="separator_t3_fine" and u.body.merged.visible,u.body.look)
	await shot("build_done",40)

# Near and far view of the same house from the same place: close, and where the game really changes them.
func far3():
	var u=house("separator",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,19.)
	await frames(240)
	check("T3 with its far view",b.look=="separator_t3_fine" and b.far!=null)
	b.set_process(false)      # sieves and drum stand where they are for both pictures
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

# The sieves close, at two moments half a swing apart.
func swing_():
	var u=house("separator",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,13.)
	await frames(120)
	b.set_process(false)
	var cam=eye(u,Vector3(.95,3.6,-2.35),20.,28.,3.6)
	var angles=func()->Array: return ["SieveA","SieveB","SieveC"].map(func(k): return snappedf(rad_to_deg(b.moving[k].rotation.y),.1))
	await shot("sieve_1",4)
	var got=[angles.call()]
	for k in 48: b.advance(1./60.)
	got.append(angles.call())
	await shot("sieve_2",4)
	back(cam)
	check("the sieves stand elsewhere half a swing later",range(3).all(func(k): return absf(got[0][k]+got[1][k])<.3) and range(3).any(func(k): return absf(got[0][k])>6.),str(got))

# Triangles of a mesh in the world.
func soup(n:MeshInstance3D)->PackedVector3Array:
	var out=n.mesh.get_faces()
	var t=n.global_transform
	for i in out.size(): out[i]=t*out[i]
	return out

static func box_of(a:Vector3,b:Vector3,c:Vector3)->AABB: return AABB(a,Vector3.ZERO).expand(b).expand(c).grow(.001)

# How many edges of the harvester go through the bowl or the tray of the house, by the node of the harvester.
func cuts(w,b)->Dictionary:
	var walls=[]
	var all:AABB
	for name_ in ["Bowl","Tray"]:
		var n=b.get_node("Model").find_child(name_,true,false)
		var f=soup(n)
		for i in range(0,f.size(),3):
			var q=box_of(f[i],f[i+1],f[i+2])
			walls.append([f[i],f[i+1],f[i+2],q])
			all=q if walls.size()==1 else all.merge(q)
	var out={}
	for n in w.find_children("*","MeshInstance3D",true,false):
		if not n.is_visible_in_tree() or n.mesh==null: continue
		if not (n.global_transform*n.mesh.get_aabb()).intersects(all): continue
		var f=soup(n)
		var count=0
		for i in range(0,f.size(),3):
			if not box_of(f[i],f[i+1],f[i+2]).intersects(all): continue
			for e in 3:
				var p:Vector3=f[i+e]
				var r:Vector3=f[i+(e+1)%3]
				var line=AABB(p,Vector3.ZERO).expand(r).grow(.001)
				if not line.intersects(all): continue
				for t in walls:
					if line.intersects(t[3]) and Geometry3D.segment_intersects_triangle(p,r,t[0],t[1],t[2])!=null:
						count+=1
						break
		if count: out[str(n.name)]=count
	return out

# The harvester at the tray, close from both sides, on T2 and T3: what of it goes into the walls of the bowl.
func combine():
	var u=house("separator",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,2.6),13.)
	var found={}
	for tier in [2,3]:
		sim.purses[0].tier=tier
		await frames(150)
		found[tier]={}
		var each=func(i):
			await process_frame
			if i>=150 and i%10==0:
				var got=cuts(world.workers.back(),b)
				for k in got: found[tier][k]=maxi(found[tier].get(k,0),got[k])
			if i in [150,240,300]:
				for side in [["l",-62.],["r",62.]]:
					var cam=eye(u,Vector3(.18,1.1,4.6),side[1],24.,6.6)
					await save("comb_t%d_%s_%d"%[tier,side[0],i],"jpg")
					back(cam)
		b.external_load=true
		var w=await tipping(u,each)
		b.external_load=false
		print("COST cuts T%d %s"%[tier,str(found[tier])])
		w.queue_free()
		await frames(5)
	var sum=func(d): return d.values().reduce(func(a,c): return a+c,0)
	check("the harvester cuts the walls of the bowl of T3 no more than those of T2",sum.call(found[3])<=sum.call(found[2]),"edges T2 %s, T3 %s"%[str(found[2]),str(found[3])])
