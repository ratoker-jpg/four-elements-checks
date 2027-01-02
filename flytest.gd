extends Node
# Scripted run of fly.gd: feeds real input events and saves pictures. Started by `run.ps1 flytest`.
var fly
var log_lines=[]
func key(k,down):
	var e=InputEventKey.new()
	e.physical_keycode=k
	# a Russian layout: the letter differs, the position does not
	e.keycode=0x0426
	e.pressed=down
	Input.parse_input_event(e)
func tap(k):
	key(k,true)
	await wait(2)
	key(k,false)
	await wait(2)
func hold(k,frames):
	key(k,true)
	await wait(frames)
	key(k,false)
	await wait(2)
func button(b,down,at):
	var e=InputEventMouseButton.new()
	e.button_index=b
	e.pressed=down
	e.position=at
	e.global_position=at
	Input.parse_input_event(e)
func drag(by,steps,at):
	for i in steps:
		var e=InputEventMouseMotion.new()
		e.relative=by/steps
		e.position=at+by*(i+1)/steps
		e.global_position=e.position
		Input.parse_input_event(e)
		await wait(1)
func wait(n):
	for i in n: await get_tree().process_frame
func pic(n):
	await wait(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://_work/fly_%s_%s.png"%[fly.name_of_map,n])
func state()->String: return "flight %s focus %s size %.1f pos %s yaw %.1f pitch %.1f"%[fly.flight,fly.focus.snappedf(.1),fly.size,fly.pos.snappedf(.1),fly.yaw,fly.pitch]
func expect(title,ok): print("PASS " if ok else "FAIL ",title,"   ",state())

func run(f):
	fly=f
	await wait(20)
	var driver=fly.drivers[0].tank
	if fly.map.rotational:
		fly.focus=driver.position
		fly.place_camera()
		await wait(2)
	var start_pos=driver.position
	await drag(Vector2.ZERO,1,fly.cam.unproject_position(start_pos+Vector3.UP*.7))
	await tap(KEY_X)
	await wait(9)
	expect("X destroys vehicle",fly.dead.size()==1)
	if fly.dead.size():
		var victim=fly.dead.keys()[0]
		var at=victim.position
		var cell27=Vector2i((Vector2(at.x,at.z)/LandMap.CELL).floor())
		await get_tree().physics_frame
		var ray=PhysicsRayQueryParameters3D.create(at+Vector3.UP*5.,at-Vector3.UP*2.)
		var hit=victim.get_world_3d().direct_space_state.intersect_ray(ray)
		expect("wreck blocks cell and ray",not fly.map.passable(cell27) and hit and hit.collider.is_in_group("wrecks"))
		await wait(240)
		expect("wreck removed",not victim.visible and fly.map.wrecks.is_empty() and get_tree().get_nodes_in_group("wrecks").is_empty())
		await wait(60)
		expect("vehicle returned",victim.visible and fly.dead.is_empty())
	if fly.map.rotational:
		for i in 5:
			await tap(KEY_1+i)
			expect("bookmark "+str(i+1),fly.focus.distance_to(fly.main.place(fly.map.pt(fly.map.data.views[i])))<.1)
		await tap(KEY_1)
	var mid=Vector2(get_window().size)*.5
	await pic("01_game")
	var before=fly.focus
	await hold(KEY_W,25)
	await hold(KEY_D,25)
	expect("WASD moves the game camera",fly.focus.distance_to(before)>4.)
	before=fly.yaw
	await hold(KEY_Q,30)
	expect("Q turns",absf(fly.yaw-before)>20.)
	before=fly.focus
	button(MOUSE_BUTTON_MIDDLE,true,mid)
	await drag(Vector2(300,160),10,mid)
	button(MOUSE_BUTTON_MIDDLE,false,mid)
	expect("middle button drags",fly.focus.distance_to(before)>3.)
	before=fly.size
	for i in 4:
		button(MOUSE_BUTTON_WHEEL_UP,true,mid)
		button(MOUSE_BUTTON_WHEEL_UP,false,mid)
	await wait(40)
	expect("wheel zooms",fly.size<before*.7)
	await pic("02_game_near")
	for i in 14: button(MOUSE_BUTTON_WHEEL_DOWN,true,mid)
	await wait(60)
	await tap(KEY_G)
	await pic("03_grid")
	expect("grid is on",fly.grid!=null)
	before=fly.focus
	await hold(KEY_A,240)
	await hold(KEY_S,240)
	expect("focus stays on the map",fly.inside(Vector2(fly.focus.x,fly.focus.z)))
	fly.focus=before
	for i in 8: button(MOUSE_BUTTON_WHEEL_UP,true,mid)
	await wait(40)
	before=fly.focus
	await tap(KEY_TAB)
	var seen=fly.hit(fly.pos,-fly.cam.basis.z)
	expect("flight looks at the same place",fly.flight and seen!=null and seen.distance_to(before)<3.)
	await pic("04_flight")
	await tap(KEY_TAB)
	expect("and back",not fly.flight and fly.focus.distance_to(before)<3.)
	await tap(KEY_TAB)
	before=Vector2(fly.yaw,fly.pitch)
	button(MOUSE_BUTTON_RIGHT,true,mid)
	await drag(Vector2(400,-120),10,mid)
	button(MOUSE_BUTTON_RIGHT,false,mid)
	expect("right button looks around",Vector2(fly.yaw,fly.pitch).distance_to(before)>30.)
	before=fly.pos
	await hold(KEY_SPACE,30)
	expect("Space climbs",fly.pos.y>before.y+3.)
	before=fly.speed
	button(MOUSE_BUTTON_WHEEL_UP,true,mid)
	await wait(2)
	expect("wheel changes speed",fly.speed>before)
	fly.speed=70.
	key(KEY_SHIFT,true)
	await hold(KEY_CTRL,60)
	var g=Vector2(fly.pos.x,fly.pos.z)
	expect("flight stays above ground",not fly.inside(g) or fly.pos.y>fly.map.height_at(g)+1.)
	fly.pitch=20.
	await hold(KEY_W,200)
	await hold(KEY_SPACE,120)
	expect("flight stays near the map",fly.pos.y<=95. and absf(fly.pos.x)<130. and absf(fly.pos.z)<130.)
	key(KEY_SHIFT,false)
	await tap(KEY_G)
	# looks from unusual sides: border, backs of cliffs, under the bridge, behind the buildings
	var o=fly.map.org
	var e=fly.high_limit
	var c=(o+e)*.5
	var br=fly.map.bridges[0]
	var bp=Vector3(br.at.x,0,br.at.y)
	var bs=Vector3(br.side.x,0,br.side.y)
	var bd=Vector3(br.dir.x,0,br.dir.y)
	var views=[
		["05_border_front",Vector3(c.x+20,14,e.y+26),Vector3(c.x,0,e.y-8)],
		["06_border_back",Vector3(c.x-20,16,o.y-26),Vector3(c.x,1,o.y+10)],
		["07_border_left",Vector3(o.x-24,10,c.y+14),Vector3(o.x+6,0,c.y+6)],
		["08_border_right",Vector3(e.x+24,10,c.y+20),Vector3(e.x-6,0,c.y)],
		["09_bridge_under",bp+bs*13.+Vector3(0,.35,0),bp+Vector3(0,-.4,0)],
		["10_bridge_back",bp-bs*14.+bd*6.+Vector3(0,5,0),bp],
		["11_ramp_up",fly.main.place(fly.map.ramps[0].top+fly.map.ramps[0].down*(fly.map.ramps[0].long+6.))+Vector3(0,2,0),fly.main.place(fly.map.ramps[0].top)+Vector3(0,1,0)],
		["12_cliff_from_top",fly.main.place(fly.map.ramps[0].top-fly.map.ramps[0].down*7.)+Vector3(0,3.5,0),fly.main.place(fly.map.ramps[0].top+fly.map.ramps[0].down*(fly.map.ramps[0].long+10.))],
		["13_ore",fly.map.ores[0].node.position+Vector3(-7,3,-8),fly.map.ores[0].node.position+Vector3.UP],
		["14_top",Vector3(c.x,95,c.y+1),Vector3(c.x,0,c.y)]]
	for v in views:
		fly.pos=v[1]
		var d=(v[2]-v[1]).normalized()
		fly.yaw=rad_to_deg(atan2(-d.x,-d.z))
		fly.pitch=rad_to_deg(asin(d.y))
		await pic(v[0])
	# deposit under the cursor
	fly.pos=fly.map.ores[0].node.position+Vector3(6,7,8)
	var d2=(fly.map.ores[0].node.position-fly.pos).normalized()
	fly.yaw=rad_to_deg(atan2(-d2.x,-d2.z))
	fly.pitch=rad_to_deg(asin(d2.y))
	await wait(3)
	var cell=Vector2i((fly.map.ores[0].at/4.).floor())
	var shut=not fly.map.passable(cell)
	await drag(Vector2(1,1),1,fly.cam.unproject_position(fly.map.ores[0].node.position+Vector3.UP))
	await tap(KEY_G)
	await tap(KEY_K)
	expect("K starts on the deposit under the cursor",fly.drains.size()==1)
	var left=fly.map.ores[0].node
	await wait(int(60*7.0))
	for i in 5:
		await pic("15_crumble_%d"%i)
		await wait(17)
	await wait(60)
	expect("deposit is gone and its cell is open",not is_instance_valid(left) and shut and fly.map.passable(cell))
	await pic("16_clear")
	await tap(KEY_F1)
	expect("F1 hides the hint",not fly.ui.visible)
	await tap(KEY_F12)
	await wait(6)
	print("shot: ",fly.note.text)
	var moved=fly.drivers.map(func(q): return q.tank.position)
	await wait(60)
	for i in moved.size(): expect("tank %d drives"%i,fly.drivers[i].tank.position.distance_to(moved[i])>.5 or fly.drivers[i].turn>=0.)
	get_tree().set_meta("flytest_again",true)
	key(KEY_R,true)
