extends "res://rts/tests/kit.gd"
# Brief 474: the plates over the houses on the base of the owner's match of 2.01.2027, 21:28 (its journal), at the 5th and at the
# 9th minute, by day and by night, near and far: auto/run.ps1 ui_bars <tag> [part,part] -> results/474/<tag>_*.png
# parts: five nine crowd settings price
const Shell=preload("res://rts/ui/shell.gd")
var shell
var folder=""
var tag="a"
var home:Vector2

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func shot(name:String):
	await wait(3)
	shell.hud.settle()
	await wait(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+tag+"_"+name+".png")
	print("SHOT ",name)
func look(at:Vector2,size:float):
	s.cam.look_at_point(at,true)
	s.cam.size=size
	s.cam.goal_size=size

func go():
	var args=OS.get_cmdline_user_args()
	if args.size()>0: tag=args[0]
	var parts=args[1].split(",") if args.size()>1 else PackedStringArray(["five","nine","crowd","settings"])
	folder=ProjectSettings.globalize_path("res://results/474/")
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	root.size=Vector2i(1920,1080)
	world=World.new()
	world.map_name="bases"
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.saving=false      # the player's file is not touched
	shell.options.rules="s"
	shell.options.goals=false
	shell.options.faction="yellow"
	shell.kind="duel"
	for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id=="bases": shell.lobby.map=i
	await shell.begin()
	await wait(30)
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	s.controls.mouse=Vector2(-999,-999)
	sim.parts=sim.parts.filter(func(p): return not str(p.get_script().resource_path).ends_with("bot/bot.gd"))
	home=hq(0).at
	print("SHOT home ",home," side ",sim.sides[0].faction)
	rich(0,20000.,2000.)
	build_five()
	if "five" in parts: await five()
	if "nine" in parts or "crowd" in parts or "price" in parts: build_nine()
	if "nine" in parts: await nine()
	if "crowd" in parts: await crowd()
	if "price" in parts: await price()
	if "settings" in parts: await settings()
	print("END shots")
	quit()

func stand(type:String,at:Vector2): return put(0,type,works.build.cell_of(at))
# A site begun and grown to this share; a builder is sent on or not.
func begun(type:String,at:Vector2,share:float):
	var c=works.build.cell_of(at)
	var u=works.raise_building(0,type,works.build.centre(c),maxf(0.,works.build.auto_yaw(0,type,c)),purse().price(type))
	works.build.advance(u,float(sim.econ.time[type])*share)
	return u
func tank(yard,hull:String,gun:String,n:int): for i in n: issue([yard],{"type":"produce","hull":hull,"gun":gun})

var yard
var second
var lab
var post
func build_five():
	for q in [["separator",-92,-80],["powerplant",-84,-104],["separator",-92,-120],["powerplant",-44,-48]]: stand(q[0],Vector2(q[1],q[2]))
	yard=stand("factory",Vector2(-76,-88))
	post=stand("outpost",Vector2(-96,-36))
	lab=stand("laboratory",Vector2(-84,-40))

func five():
	tank(yard,"hornet","smoky",3)
	run(13.)
	works.tech.order_study(lab,"tier2")
	works.produce.order_worker(post,"harvester")
	second=begun("factory",Vector2(-56,-36),.54)
	var b=sim.spawn_worker(0,"builder",Vector2(-56,-26),Vector2.UP)
	issue([b],{"type":"build","what":"factory","target":second})
	run(7.)
	sim.day.mode="day"
	await wait(40)
	look(Vector2(-82,-90),34.)
	await shot("5min_day")
	look(Vector2(-76,-42),34.)
	await shot("5min_day_outpost")
	look(Vector2(-80,-66),62.)
	await shot("5min_day_far")
	look(Vector2(-78,-90),16.)
	await shot("5min_day_near")
	sim.day.mode="night"
	await wait(90)
	look(Vector2(-82,-90),34.)
	await shot("5min_night")
	s.selection.set_units([yard])
	look(Vector2(-76,-42),34.)
	await wait(60)
	await shot("5min_night_outpost")
	s.selection.clear()
	if second.progress<1.: works.build.advance(second,99.)

func build_nine():
	if second==null: second=stand("factory",Vector2(-56,-36))
	purse().tier=3
	for q in [["powerplant",-84,-52],["turret",-68,-36],["workshop",-80,-28],["turret",-68,-28]]: stand(q[0],Vector2(q[1],q[2]))

func nine():
	sim.day.mode="day"
	# as it was: both factories, the headquarters and the laboratory without work
	for u in [yard,second,lab,post,hq(0)]: u.job.queue.clear()
	works.produce.stop_factory(yard)
	works.produce.stop_factory(second)
	await wait(90)
	look(Vector2(-76,-44),34.)
	await shot("9min_day_idle")
	tank(yard,"viking","twins",2)
	tank(second,"viking","isida",5)
	works.tech.order_study(lab,"paid_mod_gun_twins_1")
	works.tech.order_study(lab,"paid_mod_hull_viking_1")
	works.produce.order_worker(hq(0),"harvester")
	works.produce.order_worker(post,"builder")
	works.tech.set_pace(second,1)
	run(8.)
	var left=begun("powerplant",Vector2(-104,-16),.4)
	await wait(40)
	look(Vector2(-76,-44),34.)
	await shot("9min_day")
	look(Vector2(-80,-62),62.)
	await shot("9min_day_far")
	sim.day.mode="night"
	await wait(90)
	look(Vector2(-76,-40),34.)
	await shot("9min_night")
	look(Vector2(-80,-62),62.)
	await shot("9min_night_far")
	# no energy
	purse().reserve("test",200)
	run(.5)
	sim.day.mode="day"
	await wait(90)
	look(Vector2(-76,-40),34.)
	await shot("9min_dark")
	purse().release("test")
	works.build.advance(left,99.)

# Twelve houses shoulder to shoulder, all of them busy, tanks between them.
func crowd():
	sim.day.mode="day"
	var all=[yard,second,lab]
	var from=Vector2(-60,-64)
	for i in 9:
		var type:String=["factory","factory","laboratory"][i%3]
		var c=cell(type,0,from)
		if c.x>-900: all.append(put(0,type,c))
	for i in 8: put(0,"powerplant",cell("powerplant",0,Vector2(-112,-60)))
	rich(0,20000.,2000.)
	for i in all.size():
		if all[i].kind=="factory": tank(all[i],["viking","hornet","wasp","titan","hunter"][i%5],["twins","smoky","isida","thunder","railgun"][i%5],1+i%5)
		run(1.5)
	var ids=["paid_mod_gun_smoky_1","paid_mod_gun_isida_1","paid_mod_hull_wasp_1","paid_mod_hull_hunter_1"]
	for u in all: if u.kind=="laboratory" and ids: works.tech.order_study(u,ids.pop_front())
	for i in 6:
		var t=sim.spawn_tank(0,["hunter","smoky",1,1],sim.field.settle(from+Vector2(i*5-12,(i%2)*6),2.5),Vector2.RIGHT)
		t.body.hp*=.35+.1*i
	run(1.)
	await wait(40)
	look(from,34.)
	await shot("crowd")
	look(from,62.)
	await shot("crowd_far")
	s.selection.set_units(of("tank"))
	look(Vector2(-20,-20),34.)
	await wait(60)
	await shot("crowd_row_army")
	s.selection.clear()

func settings():
	shell.screens.open("settings")
	await wait(30)
	await shot("settings")
	shell.screens.open("")

# The price of a frame on the base of twenty houses, with the plates and without them, turn and turn about.
func price():
	sim.day.mode="day"
	if of("factory").size()<6: await crowd()
	print("SHOT houses ",sim.units_of(0).filter(func(u): return u.building()).size())
	var bars=s.marks.houses
	look(Vector2(-66,-64),62.)
	await wait(120)
	var sums={true:[],false:[]}
	for turn in 8:
		for on in [true,false]:
			s.marks.houses=bars if on else null
			shell.hud.yards.visible=on
			await wait(20)
			for i in 100:
				var t=Time.get_ticks_usec()
				await process_frame
				sums[on].append((Time.get_ticks_usec()-t)/1000.)
	s.marks.houses=bars
	for on in sums:
		sums[on].sort()
		print("PRICE ","with" if on else "without"," median ",snappedf(sums[on][sums[on].size()/2],.01)," ms, mean ",snappedf(sums[on].reduce(func(a,b): return a+b)/sums[on].size(),.01)," ms, plates ",bars.plates.size())
	var t=Time.get_ticks_usec()
	for i in 200: for u in sim.units.values(): if u.m==null: bars.Work.of(sim,u,0)
	print("PRICE the sums alone ",snappedf((Time.get_ticks_usec()-t)/200000.,.001)," ms a frame")
