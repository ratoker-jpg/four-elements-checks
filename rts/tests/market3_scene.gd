extends "res://rts/tests/market_scene.gd"
# The trade centre of T3 in its new look (392, placed by 408), window off the screen:
#   auto/run.ps1 market3_shots [deal|game|fire|stage|far]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m
# What market_shots shows already (both ways by day and night, the four colours, no energy, death, building) is not repeated.

const SIDES=["cyan","green","yellow","purple"]

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "deal"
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
	await call({"game":"beside","stage":"stages","far":"far3"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func house():
	var u=put_down("market",open_place())
	u.body.set_color(sim.color(0))
	return u

# A deal made by the order of the card, in the running match.
func deal():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	sim.rate=1.
	look(u.at,12.)
	await frames(240)
	check("the trade centre of T3 stands in its new look",b.look=="market_t3_fine" and b.young() and b.plan.triangles<12000 and b.spares.is_empty(),"%s, %d triangles"%[b.look,b.plan.triangles])
	# a fresh market runs on its own until its first deal (as before T3): put it to rest first
	b.trade(0)
	var still=0
	while b.t>0. and still<900:
		await process_frame
		still+=1
	var axis:float=b.plan.scales.axis[1]
	for way in [["elements",1,"ab"],["minerals",-1,"ba"]]:
		var why:String=works.late.trade.order(u,way[0])
		check("the deal for %s is taken"%way[0],why=="",why)
		var lean=0.
		var seen={}
		var marks=[.25,.46,.72]
		var waited=0
		while waited<900:
			await process_frame
			waited+=1
			b.validate_motion()
			var d:float=b.moving.PanR.position.y-axis
			if absf(d)>absf(lean): lean=d
			for k in ["PulseL","PulseR"]: if b.moving[k].visible: seen[k]=b.moving[k].position.y
			if marks and b.t>=marks[0]:
				await save("deal_%s_%02d"%[way[2],roundi(marks[0]*100)],"jpg")
				marks.pop_front()
			if waited>60 and b.t==0.: break
		check("%s: the scales move the way of the deal"%way[0],lean*way[1]>.05,"%.3f m"%lean)
		check("%s: both rings run at the new height"%way[0],seen.size()==2 and seen.values().all(func(y): return absf(y-2.77)<.01),str(seen))

# Beside a tank, four colours by day and by night, four turns.
func beside():
	var u=house()
	var b=u.body
	var t=Tank.new()
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at,14.)
		await frames(200)
		for i in 4:
			b.set_color(i)
			t.free()
			t=Tank.new()
			world.add_child(t)
			t.setup("wasp","smoky",SIDES[i],0,0)
			t.position=world.place(u.at+Vector2(.5,7.).rotated(-deg_to_rad(world.YAW)))
			t.rotation.y=deg_to_rad(world.YAW+120.)
			look(u.at+Vector2(0,1.4),15.)
			await shot("tank_%s_%d"%[hour,i],30)
		b.set_color(sim.color(0))
	at_hour("day",.5)
	t.free()
	look(u.at,13.)
	var was:float=b.rotation.y
	for i in 4:
		b.rotation.y=was+i*PI/2.
		await shot("turn_%d"%i,10)
	b.rotation.y=was

# Hurt: the flames must be seen over the roof from every side.
func fire():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,-.6),13.)
	await frames(240)
	sim.hurt(u,u.full*.6)
	await shot("smoke",150)
	sim.hurt(u,u.full*.22)
	await shot("fire",200)
	at_hour("night",.4)
	await shot("fire_night",60)
	at_hour("day",.5)
	var was:float=b.rotation.y
	for i in 4:
		b.rotation.y=was+i*PI/2.
		await shot("fire_turn_%d"%i,60)

func stages():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at,13.)
	await frames(200)
	for i in 5:
		b.set_build_progress([.19,.39,.59,.79,.97][i])
		b.advance(.5)
		await shot("stage_%d"%(i+1),8)
	b.set_build_progress(1.)
	check("after the stages the house is whole",b.merged.visible and b.moving.Ore.visible)

# Near and far view of the same house from the same place.
func far3():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at,13.)
	await frames(360)
	check("the house of T3 has its far view",b.young() and b.far!=null)
	b.set_process(false)
	to(b,1,.25)
	for size in [13.,50.]:
		look(u.at,size)
		for q in [["near",1e6],["far",1.]]:
			b.merged.visibility_range_end=q[1]
			b.far.visibility_range_begin=q[1]
			for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
			await shot("switch_%s_%d"%[q[0],int(size)],30)
	b.ranges()
	b.set_process(true)
	for size in [34.,70.]:
		look(u.at,size)
		await shot("far_%d"%int(size),20)
