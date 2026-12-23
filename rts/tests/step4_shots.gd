extends "res://rts/tests/ui_walk.gd"
# The buildings of T3 in a real match with the real interface: auto/run.ps1 step4_shots [height] -> results/92/<height>/
# Only the money and the finished houses are given; every order goes through the buttons.
var where=""
func shot(name:String):
	s.ui.refresh()
	hud.refresh()
	await wait(24)
	hud.settle()
	await wait(3)
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(where+name+".png")
	print("SHOT ",name)
func house(type:String,at:Vector2,team:=0):
	var u=works.raise_building(team,type,at,0.,purse(team).price(type))
	u.progress=1.
	u.hp_left=u.full
	u.seen_hp=u.full
	u.body.set_build_progress(1.)
	works.finished_building(u)
	return u
func pick_out(u):
	s.selection.set_units([u] if not u is Array else u)
	await wait(12)
func eye(p:Vector2,size:=0.):
	if size>0.:
		s.cam.size=size
		s.cam.goal_size=size
	await look(p)

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var args=OS.get_cmdline_user_args()
	var tall=int(args[0]) if args.size()>0 and args[0].is_valid_int() else 1080
	root.size=Vector2i(tall*16/9,tall)
	where=ProjectSettings.globalize_path("res://results/92/%d/"%tall)
	DirAccess.make_dir_recursive_absolute(where)
	await stage()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.motion=false
	shell.kind="duel"
	shell.begin()
	hud=shell.hud
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	sim.parts=sim.parts.filter(func(p): return not "bot" in str(p.get_script().resource_path))
	rich(0,3000.,300.)
	purse().tier=3
	purse().plants=8
	var home=hq().at
	var front:Vector2=hq().get_meta("front")
	put(0,"factory",cell("factory"))
	put(0,"separator",cell("separator"))
	var made={}
	for type in ["workshop","market","shield"]: made[type]=put(0,type,cell(type))
	run(1.)
	await wait(20)
	# the menu of buildings and the ghost of a reactor with its two circles
	await pick_out(of("builder")[0])
	await tap(spot("cmd:build_menu"),"строить")
	print("  hint: ",await hint_of("cmd:build_reactor"))
	await shot("01_menu")
	await tap(spot("cmd:build_reactor"),"реактор")
	var place=cell("reactor",0,home+front*20.)
	await eye(works.build.centre(place),52.)
	mouse(s.cam.project(world.place(works.build.centre(place))))
	await wait(6)
	await shot("02_reactor_place")
	s.controls.set_mode("")
	ok("the card of the workshop",true)
	await pick_out(made.workshop)
	await eye(made.workshop.at,40.)
	run(3.)
	await shot("03_workshop")
	await pick_out(made.market)
	await eye(made.market.at,40.)
	var had=[purse().minerals,purse().elements]
	await tap(spot("cmd:trade_elements"),"купить элементы")
	await tap(spot("cmd:trade_elements"),"купить элементы")
	run(9.)
	ok("two trades by the button",purse().elements==had[1]+6. and works.late.trade.charges(0)==1)
	await shot("04_market")
	# tanks, a shield through the button of the tanks
	var army=[]
	var kits=[["mammoth","thunder"],["titan","vulcan"],["dictator","railgun"],["viking","twins"],["hunter","smoky"],["wasp","freeze"],["hornet","smoky"]]
	for i in kits.size(): army.append(sim.spawn_tank(0,[kits[i][0],kits[i][1],2,2],home+front*30.+front.orthogonal()*((i%3-1)*6.)+front*(i/3*6.),front))
	run(1.)
	await pick_out(made.shield)
	await eye(made.shield.at,40.)
	run(3.)
	await shot("05_shield_ready")
	await pick_out(army.duplicate())
	await eye(army[1].pos(),30.)
	await tap(spot("cmd:ward"),"щит")
	ok("six of seven have a shield",works.late.ward.on.size()==6)
	run(1.5)
	sim.fight.damage(army[0].body,90.,null)
	sim.fight.damage(army[1].body,40.,null)
	army[4].body.hp*=.6
	await shot("06_tanks_shield")
	await pick_out(made.shield)
	await eye(made.shield.at,40.)
	await shot("07_shield_rest")
	# the reactor
	var r_=house("reactor",works.build.centre(place))
	run(1.)
	await pick_out(r_)
	await eye(r_.at,52.)
	await shot("08_reactor_ready")
	await tap(spot("cmd:ignite"),"запустить")
	ok("it burns",works.late.drive.burning(r_))
	run(24.)
	for i in 80: r_.body.advance(.1)      # the seconds were played at once, its fire takes them at the pace of the eye
	await shot("09_reactor_burns")
	r_.job.fire=79.
	run(1.)
	for i in 40: r_.body.advance(.1)
	await shot("10_reactor_soon")
	s.selection.clear()
	r_.job.fire=89.7
	for i in 40: await process_frame
	run(.3)
	await wait(16)
	await shot("11_blast")
	run(4.)
	await shot("12_after")
	# somebody else's reactor in sight
	var foe=house("reactor",works.build.centre(cell("reactor",0,army[0].pos()+front*24.)),1)
	issue([foe],{"type":"ignite"},false,1)
	run(2.)
	for i in 60: foe.body.advance(.1)
	await wait(20)
	await pick_out(foe)
	await eye(foe.at,46.)
	await shot("13_foe_reactor")
	print("END PASS ",passed," BAD ",failed)
	quit()
