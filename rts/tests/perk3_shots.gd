extends "res://rts/tests/kit.gd"
# Pictures of what the new perks put into the world (brief 196): the scorched floor with its fire, the shield of a Dictator.
# auto/run.ps1 perk3_shots -> results/196/*.png
var folder=""
func _initialize(): go.call_deferred()
func wait(seconds:float): for i in int(seconds*60): await process_frame
func shot(name:String,at:Vector2,size:float):
	s.cam.look_at_point(at,true)
	s.cam.size=size
	s.cam.goal_size=size
	await wait(.1)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)

func go():
	root.size=Vector2i(1600,900)
	folder=ProjectSettings.globalize_path("res://results/196/")
	DirAccess.make_dir_recursive_absolute(folder)
	await stage()
	open("duel")      # a match with painted floors and the fog
	works.tech.free=false
	sim.drones.on=false
	s.set_process(true)
	# the eyes and the painted floors, as the game joins them (rts/ui/game.gd)
	var sight=preload("res://rts/ui/sight.gd").new()
	s.add_child(sight)
	sight.start(world,sim)
	works.tech.learn(0,"flamethrower_scorch")
	works.tech.learn(0,"dictator_shield")
	# on the floor of the enemy, near his headquarters; the flame burns what stands there
	var foe=hq(1)
	var front:Vector2=foe.get_meta("front")
	var spot:Vector2=foe.at+front*16.
	var side:=front.orthogonal()
	var flamer=sim.spawn_tank(0,["viking","flamethrower",1,1],spot+side*-6.,side)
	var target=sim.spawn_tank(1,["mammoth","smoky",3,0],spot+side*3.,-side)
	var keeper=sim.spawn_tank(0,["dictator","smoky",1,1],spot+side*-4.+front*6.,side)
	for u in [flamer,target,keeper]:
		u.body.max_hp=100000.
		u.body.hp=100000.
		u.seen_hp=100000.
	print("territory ",sim.territory!=null," hq ",foe.at," spot ",spot)
	var ground=func(label:String):
		var t=sim.territory
		var mine:=0
		var burnt:=0
		for x in range(-4,5): for y in range(-4,5):
			var c=Vector2i((spot/LandMap.CELL).floor())+Vector2i(x,y)
			if t.owner_of(c)==1: mine+=1
			if t.burnt(c): burnt+=1
		print("CARD ",label,": enemy cells ",mine,", burnt ",burnt)
	await wait(3.)
	ground.call("before")
	await shot("1_ground_before",spot,30.)
	issue([flamer],{"type":"attack","target":target})
	await wait(3.)
	ground.call("burning")
	await shot("2_burning",spot,30.)
	issue([flamer],{"type":"move","point":spot+side*-22.})
	await wait(5.)
	ground.call("after")
	await shot("3_scorched",spot,30.)
	sim.fight.damage(keeper.body,30.,target.c)
	await wait(.1)
	await shot("4_shield_hit",keeper.pos(),16.)
	await wait(2.)
	await shot("5_shield",keeper.pos(),16.)
	print("END shots")
	quit()
