extends "res://rts/tests/kit.gd"
# Frames of the economy for review: auto/run.ps1 duel_shots36 -> results/36/*.png (window off the screen).

func _initialize(): go.call_deferred()

func wait(frames:int):
	for i in frames: await process_frame

func shot(name:String):
	await wait(3)
	await RenderingServer.frame_post_draw
	var folder=ProjectSettings.globalize_path("res://results/36")
	DirAccess.make_dir_recursive_absolute(folder)
	var err=root.get_texture().get_image().save_png(folder+"/"+name+".png")
	print("SHOT ",name," ",err)

func look(p:Vector2,size:=30.):
	s.cam.look_at_point(p,true)
	s.cam.goal_size=size

func point(p:Vector2):
	var m=InputEventMouseMotion.new()
	m.position=screen_at(p)
	m.global_position=m.position
	send(m)

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	rich(0,600.,60.)
	var base:Vector2=hq().at
	var builder=of("builder")
	# 1-2. the ghost: may and may not
	var plant=cell("powerplant")
	s.selection.set_units(builder)
	look(works.build.centre(plant).lerp(base,.4),34.)
	await wait(50)
	s.controls.command("build_powerplant")
	point(works.build.centre(plant))
	await shot("1_ghost_can")
	point(base+Vector2(2,1))
	await wait(3)
	await shot("2_ghost_cannot")
	s.controls.set_mode("")
	# 3. construction
	issue(builder,{"type":"build","what":"powerplant","cell":plant})
	for i in 4000:
		await process_frame
		var up=of("powerplant")
		if up and up[0].progress>.55: break
	s.selection.set_units(of("powerplant"))
	look(works.build.centre(plant),22.)
	await wait(30)
	await shot("3_construction")
	# 4. the factory with its queue
	var f=put(0,"factory",cell("factory"))
	put(0,"powerplant",cell("powerplant"))
	for k in [["wasp","smoky"],["hornet","smoky"],["wasp","railgun"],["wasp","twins"]]: issue([f],{"type":"produce","hull":k[0],"gun":k[1]})
	issue([f],{"type":"rally","point":sim.field.settle(base+hq().get_meta("front")*26.,2.5)})
	s.selection.set_units([f])
	look(f.at,30.)
	await wait(240)
	await shot("4_factory_queue")
	# 5. a burning building
	var sep=put(0,"separator",cell("separator"))
	sim.hurt(sep,sep.full*.82)
	s.selection.set_units([sep])
	look(sep.at,22.)
	await wait(200)
	await shot("5_burning")
	# 6. debris
	sim.hurt(sep,1e9)
	await wait(40)
	await shot("6_debris")
	await wait(200)
	await shot("6b_debris_later")
	# 7. victory
	var foe=hq(1)
	sim.hurt(foe,foe.full*.7)
	look(foe.at,34.)
	await wait(90)
	sim.hurt(foe,1e9)
	await wait(60)
	await shot("7_victory")
	print("END shots")
	quit()
