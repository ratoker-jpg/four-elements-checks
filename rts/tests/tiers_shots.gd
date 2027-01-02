extends "res://rts/tests/house_scene.gd"
# What the game shows with all three levels open (brief 312), window off the screen: auto/run.ps1 tiers_shots colours,ranks,bases
#   colours   the four sides one under another: a the reference game tank light and heavy, our harvester, the new factory, older houses; day and night
#   ranks     the seven hulls and the ten guns, M0..M3
#   (these two with RTS_MAP=junction: a flat open place)
#   bases     one base on T1, T2 and T3
#   gate      Mammoth M3 leaves the new factory
# -> RTS_RUN_DIR/tiers/*.png, the sheet of the colours: rts/tests/tiers_sheet.py
const ORDER=["green","cyan","yellow","purple"]
const ALONG=Vector2(.7071,-.7071)      # to the right on the screen
const DOWN=Vector2(.7071,.7071)

func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or args[0]=="":
		print("END tiers: colours,ranks,bases,gate")
		quit(1)
		return
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/tiers/"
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
	await frames(20)
	for name in args[0].split(","): await call(name)
	print("END tiers ",shots_)
	quit()

# The flattest free place not far from the middle of the map.
func open_ground(half:Vector2)->Vector2:
	if map_name=="junction": return Vector2(-100,-84)      # the flat place of the viewing platform
	var best=INF
	var at=Vector2.ZERO
	for x in range(-110,111,5):
		for y in range(-110,111,5):
			var c=Vector2(x,y)
			var low=INF
			var high=-INF
			var bad=0.
			for i in range(-4,5):
				for j in range(-2,3):
					var p=c+ALONG*half.x*i/4.+DOWN*half.y*j/2.
					var h=world.map.height_at(p)
					low=minf(low,h)
					high=maxf(high,h)
					if sim.field.space(p)<2.5: bad+=1.
			if low<.2: continue
			var cost=(high-low)*6.+bad
			if cost<best:
				best=cost
				at=c
	print("ground ",at," cost ",best)
	return at

func tank_(hull:String,gun:String,side:String,level:int,at:Vector2,yaw:float)->Tank:
	var t=Tank.new()
	sim.stage.add_child(t)
	t.setup(hull,gun,side,level,level)
	t.position=sim.stage.place(at)
	t.rotation_degrees.y=yaw
	t.process_mode=Node.PROCESS_MODE_DISABLED
	return t

func house_(type:String,side:int,at:Vector2,tier:int)->Node3D:
	var b=load("res://"+type+".tscn").instantiate()
	sim.stage.add_child(b)
	b.position=sim.stage.place(at)
	b.set_tier(tier)
	b.set_color(side)
	b.set_build_progress(1.)
	if b.has_method("set_working"): b.set_working(true)
	return b

func colours():
	var at=open_ground(Vector2(26,5))
	for name in ORDER:
		var i=["cyan","green","yellow","purple"].find(name)
		var made=[tank_("viking","thunder",name,1,at-ALONG*23.,-155.),tank_("mammoth","vulcan",name,3,at-ALONG*17.,-155.)]
		var h=preload("res://harvester_own.gd").new() if preload("res://harvester_own.gd").usable() else load("res://harvester.tscn").instantiate()
		sim.stage.add_child(h)
		h.position=sim.stage.place(at-ALONG*11.)
		h.rotation_degrees.y=-155.
		h.set_color(i)
		made.append(h)
		var x=-3.
		for type in ["factory","hq","laboratory","radar"]:
			made.append(house_(type,i,at+ALONG*x,2))
			x+={"factory":11.,"hq":10.5,"laboratory":7.5}.get(type,0.)
		look(at-ALONG*1.5,29.)
		for hour in ["day","night"]:
			at_hour(hour,.5)
			await frames(70)
			await save("side_%s_%s"%[name,hour])
		for n in made: n.queue_free()
		await frames(2)
	at_hour("day",.5)

func ranks():
	var at=open_ground(Vector2(26,9))
	var made=[]
	for i in 7: made.append(tank_(Tank.HULLS[i],Tank.TURRETS[i],"green",i%4,at+ALONG*(i-3)*6.2-DOWN*4.,-155.))
	for i in 7: made.append(tank_(Tank.HULLS[6-i],Tank.TURRETS[(i+7)%10],"green",3-i%4,at+ALONG*(i-3)*6.2+DOWN*4.5,-155.))
	look(at,25.)
	await frames(40)
	await save("row")
	for n in made: n.queue_free()
	await frames(2)

func bases():
	rich(0,9000.,900.)
	var p=purse()
	var from=works.build.cell_of(hq().at)
	for tier in [1,2,3]:
		p.tier=tier
		for type in [["separator","powerplant","factory","powerplant"],["laboratory","turret","radar","outpost"],["workshop","market","reactor","shield"]][tier-1]:
			p.tier=3
			p.minerals=9000.
			var pick=null
			var best=INF
			for x in range(-14,15):
				for y in range(-14,15):
					var c=from+Vector2i(x,y)
					var d=works.build.centre(c).distance_to(hq().at)
					if d<best and works.build.can_build(0,type,c,-1.,false)=="":
						best=d
						pick=c
			p.tier=tier
			if pick==null:
				print("no place for ",type)
				continue
			put_down(type,pick)
			run(.2)
		run(.5)
		p.plants=8
		look(hq().at,58.)
		await frames(150)
		await save("base_t%d"%tier)
		at_hour("night",.5)
		await frames(70)
		if tier==3: await save("base_t3_night")
		at_hour("day",.5)

func gate():
	var u=null
	for q in sim.units_of(0): if q.kind=="factory": u=q
	if u==null: return
	rich()
	u.job.queue.append({"id":9100,"hull":"mammoth","gun":"thunder","mod":3,"cost":0.,"time":3.})
	look(u.at+DOWN*3.,17.)
	for i in 26:
		await frames(24)
		if i>9: await save("gate_%02d"%i)
