extends SceneTree
# Frames of the control layer for review: auto/run.ps1 duel_shots -> results/33/*.png (window off the screen).
const World=preload("res://rts/world.gd")
const Session=preload("res://rts/session.gd")
var world
var s

func _initialize(): go.call_deferred()

func wait(frames:int):
	for i in frames: await process_frame

func shot(name:String):
	await wait(2)
	await RenderingServer.frame_post_draw
	var folder=ProjectSettings.globalize_path("res://results/33")
	DirAccess.make_dir_recursive_absolute(folder)
	var err=root.get_texture().get_image().save_png(folder+"/"+name+".png")
	print("SHOT ",name," ",err)

func send(e): root.push_input(e,true)
func mouse(at:Vector2,index:=0,down:=false,shift:=false):
	var e
	if index==0: e=InputEventMouseMotion.new()
	else:
		e=InputEventMouseButton.new()
		e.button_index=index
		e.pressed=down
		e.shift_pressed=shift
	e.position=at
	e.global_position=at
	send(e)
func key(code:int,down:=true):
	var e=InputEventKey.new()
	e.physical_keycode=code
	e.pressed=down
	send(e)

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	world=World.new()
	root.add_child(world)
	await world.build()
	s=Session.new()
	root.add_child(s)
	s.start(world,"sandbox")
	s.cam.edge_scroll=false
	var sim=s.sim
	var army=sim.units_of(0).filter(func(u): return u.combat())
	var mid=Vector2.ZERO
	for u in army: mid+=u.pos()/army.size()
	s.cam.look_at_point(mid,true)
	await wait(60)
	# 1. the box
	var area=Rect2(s.controls.pick.rect(army[0]).get_center(),Vector2.ZERO)
	for u in army: area=area.merge(s.controls.pick.rect(u))
	area=area.grow(30.)
	mouse(area.position)
	mouse(area.position,MOUSE_BUTTON_LEFT,true)
	mouse(area.end)
	await shot("1_box")
	mouse(area.end,MOUSE_BUTTON_LEFT,false)
	await wait(20)
	# 2. the selected group
	army[2].body.hp*=.45
	await wait(10)
	await shot("2_selected")
	# 3. the mark of an order
	var p=s.cam.project(world.place(mid+Vector2(9,9)))
	mouse(p)
	mouse(p,MOUSE_BUTTON_RIGHT,true)
	mouse(p,MOUSE_BUTTON_RIGHT,false)
	await wait(14)
	await shot("3_order")
	# 4. the queue
	for q in [Vector2(20,6),Vector2(22,20),Vector2(8,26)]:
		var at=s.cam.project(world.place(mid+q))
		mouse(at)
		mouse(at,MOUSE_BUTTON_RIGHT,true,true)
		mouse(at,MOUSE_BUTTON_RIGHT,false,true)
		await wait(4)
	s.cam.look_at_point(mid+Vector2(10,12),true)
	s.cam.goal_size=44.
	await wait(50)
	await shot("4_queue")
	# 5. the enemy and the attack cursor state
	var foes=sim.units_of(1).filter(func(u): return u.combat())
	var there=Vector2.ZERO
	for u in foes: there+=u.pos()/foes.size()
	s.controls.command("attack_move")
	var o={"type":"attack_move","point":there}
	s.controls.order(o,false)
	s.controls.set_mode("")
	s.cam.goal_size=36.
	for i in 900:
		await process_frame
		var near=INF
		for u in army: if u.alive: near=minf(near,u.pos().distance_to(there))
		if near<18.: break
	await wait(120)
	var live=army.filter(func(u): return u.alive)
	var c=Vector2.ZERO
	for u in live: c+=u.pos()/live.size()
	s.cam.look_at_point(c.lerp(there,.5),true)
	await shot("5_fight")
	# 6. the worker and his build menu
	var builder=sim.units_of(0).filter(func(u): return u.kind=="builder")[0]
	s.selection.set_units([builder])
	s.cam.look_at_point(sim.bases[0].at+Vector2(0,10),true)
	s.cam.goal_size=30.
	await wait(40)
	s.controls.command("build_menu")
	await shot("6_builder")
	print("END shots")
	quit()
