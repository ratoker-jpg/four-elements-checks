extends SceneTree
# The hangar: auto/run.ps1 menu_shots <what,comma> [height] [width]  -> results/61/<height or WxH>/*.png
#   home play hulls guns sides wall kit hours        "film" : the whole show, run.ps1 writes the frames
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
var shell
var h
var folder=""
var mouse_at=Vector2(5,5)     # made-up events only: the owner's own mouse is never moved
func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func seconds(s:float): await wait(int(s*60.))
func mouse(at:Vector2):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	root.push_input(e,true)
	mouse_at=at
func button(at:Vector2,index:int,down:bool):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=index
	e.pressed=down
	root.push_input(e,true)
func spot(id:String)->Vector2:
	var z=shell.screens.zone_of(id)
	return z.rect.get_center()*shell.screens.k() if z else Vector2(5,5)
func shot(name:String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)
# Straight to a direction, for pictures: yaw of the barrel in the hall, height.
func aim(yaw:float,up:=0.):
	h.used=true
	h.bench.touched=true
	h.bench.tank.turret.rotation=Vector3(up,wrapf(yaw-h.bench.tank.rotation.y,-PI,PI),0)
const RANGE=-.955            # the yaw at which the barrel looks at the target
func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or args[0]=="":
		print("ERROR: say what to take: home play hulls guns sides wall kit hours film")
		quit(1)
		return
	var what=args[0].split(",")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var tall=int(args[1]) if args.size()>1 and args[1] else 1080
	var wide=int(args[2]) if args.size()>2 and args[2] else tall*16/9
	if root.size!=Vector2i(wide,tall):
		print("ERROR: the window is ",root.size," instead of ",Vector2i(wide,tall))
		quit(1)
		return
	folder=ProjectSettings.globalize_path("res://results/61/%s/"%(str(tall) if wide==tall*16/9 else "%dx%d"%[wide,tall]))
	DirAccess.make_dir_recursive_absolute(folder)
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	for q in ["crest_green","crest_purple","barrel","tracks","plate","crossed","lamp"]: shell.profile.got.append(q)
	shell.profile.shelf=["crest_green","barrel","plate","crest_purple","tracks","crossed","lamp","","",""]
	preload("res://rts/ui/menu/hangar.gd").with_trophies="wall" in what
	var from=Time.get_ticks_msec()
	shell.start(world)
	h=shell.scene
	await RenderingServer.frame_post_draw
	print("FPS hangar is up after ms ",Time.get_ticks_msec()-from)
	h.hall.set_hour(18.)
	mouse(Vector2(5,5))
	if "film" in what: await film()
	else:
		await seconds(2.6)
		for q in what: await call("show_"+q)
	print("END hangar")
	quit()
func show_home(): await shot("home")
# What the living name costs the card, by turns in one run.
func show_price():
	var v=h.view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(v,true)
	var list={true:[],false:[]}
	var things=[h.logo.plane]
	for f in h.logo.stones: things+=h.logo.stones[f]
	for turn in 16:
		for n in things: n.visible=turn%2==0
		await wait(10)
		for i in 60:
			await process_frame
			list[turn%2==0].append(RenderingServer.viewport_get_measured_render_time_gpu(v))
	for k in list: list[k].sort()
	var mid=func(l): return l[l.size()/2]
	print("COST living name %.3f ms, the hangar %.3f, textures %.1f MB"%[mid.call(list[true])-mid.call(list[false]),mid.call(list[true]),h.Living.weight()])
# Twelve seconds of the name over the gate: at rest, then the mouse on each element.
func show_logo():
	h.zoom_to=1.
	await seconds(4.)
	for q in [Vector2(.42,.34),Vector2(.30,.64),Vector2(.66,.30),Vector2(.74,.66)]:
		for i in 40:          # the camera leans after the mouse
			mouse(h.cam.unproject_position(h.logo.plane.global_transform*Vector3((q.x-.5)*1.27,(.5-q.y)*1.27,0)))
			await wait(1)
		await seconds(.4)
		print("T over ",h.logo.living.over," alive ",h.logo.living.alive)
		await shot("logo_%d"%h.logo.living.over)
		await seconds(.9)
	mouse(Vector2(5,5))
	await seconds(.6)
func show_play():
	mouse(spot("play"))
	await seconds(1.6)
	await shot("play")
	mouse(Vector2(5,5))
	await seconds(1.)
func show_kit():
	h.pinned=true
	await seconds(.6)
	await shot("kit")
	h.pinned=false
	await seconds(.6)
func show_hulls():
	h.bench.tank.rotation.y=2.45
	h.used=true
	for i in 7:
		h.change({"hull":Tank.HULLS[i],"gun":Tank.TURRETS[i]})
		await seconds(.9)
		await shot("hull_"+Tank.HULLS[i])
func show_guns(list:=Tank.TURRETS):
	h.change({"hull":"hunter","side":"green"})
	h.bench.tank.rotation.y=2.9
	for g in list:
		h.change({"gun":g})
		await seconds(.8)
		aim(RANGE,.03)
		h.fire_right=true
		await wait(4)
		h.bench.touched=true
		# railgun and vulcan need their time, a jet has to reach the wall
		var n=0
		var was=h.bench.shots_fired
		while h.bench.shots_fired==was and n<200:
			await process_frame
			n+=1
		await wait({"flamethrower":45,"freeze":45,"isida":20,"twins":14,"ricochet":14,"smoky":4,"vulcan":12}.get(g,2))
		await shot("gun_"+g)
		h.fire_right=false
		await seconds(.5)
func show_thunder(): await show_guns(["thunder"])
func show_sides():
	h.change({"hull":"titan","gun":"twins"})
	for f in ["cyan","green","yellow","purple"]:
		h.change({"side":f})
		await seconds(.9)
		await shot("side_"+f)
func show_gate():
	h.change({"hull":"viking","gun":"thunder"})
	await seconds(.7)
	aim(0.,.03)
	h.gate_until=h.t+9.
	await seconds(1.4)
	h.fire_right=true
	await wait(3)
	await shot("gate")
	h.fire_right=false
func show_wall():
	h.show_wall(true)
	await seconds(1.6)
	await shot("wall")
	h.place=7
	await seconds(.4)
	await shot("wall_place")
	h.show_wall(false)
	await seconds(1.4)
func show_hours():
	mouse(spot("play"))
	for q in [[6.,"morning"],[12.,"day"],[18.,"dusk"],[23.,"night"]]:
		h.hall.set_hour(q[0])
		await seconds(1.4)
		await shot("hour_"+q[1])
	mouse(Vector2(5,5))

# ---------- the show ----------
func glide(to:Vector2,time:float):
	var from=mouse_at
	var n=maxi(1,int(time*60.))
	for i in n:
		mouse(from.lerp(to,smoothstep(0.,1.,(i+1.)/n)))
		await process_frame
func press(id:String,time:=.35):
	await glide(spot(id),time)
	await wait(5)
	button(mouse_at,MOUSE_BUTTON_LEFT,true)
	await wait(5)
	button(mouse_at,MOUSE_BUTTON_LEFT,false)
func drag(from:Vector2,to:Vector2,time:float):
	await glide(from,.4)
	button(from,MOUSE_BUTTON_LEFT,true)
	await wait(3)
	await glide(to,time)
	button(to,MOUSE_BUTTON_LEFT,false)
# Turns the gun as a hand would, to a yaw of the hall.
func swing(yaw:float,up:float,time:float):
	h.used=true
	h.bench.touched=true
	var t=h.bench.tank.turret
	var a=t.rotation.y
	var to=wrapf(yaw-h.bench.tank.rotation.y,-PI,PI)
	var x=t.rotation.x
	var n=int(time*60.)
	for i in n:
		var k=smoothstep(0.,1.,(i+1.)/n)
		h.bench.tank.turret.rotation.y=lerp_angle(a,to,k)
		h.bench.tank.turret.rotation.x=lerpf(x,up,k)
		await process_frame
func burst(time:float):
	h.fire_right=true
	await seconds(time)
	h.fire_right=false
func on_tank(part:String)->Vector2:
	var b=h.bench.boxes[part]
	var n=h.bench.tank.visual if part=="hull" else h.bench.tank.turret
	return h.cam.unproject_position(n.global_transform*(b.get_center()+Vector3(0,b.size.y*(-.1 if part=="hull" else .2),0)))
func film():
	await seconds(2.2)
	await glide(spot("play"),.5)
	await seconds(1.7)
	await drag(on_tank("hull"),on_tank("hull")+Vector2(330,0),1.1)
	await seconds(.3)
	await drag(on_tank("gun"),on_tank("gun")+Vector2(-300,-60),1.)
	await seconds(.3)
	h.pinned=true
	await glide(spot("bench"),.3)
	await seconds(.4)
	for q in ["kit:hull:titan","kit:gun:railgun","kit:side:purple"]:
		await press(q)
		await seconds(.65)
	h.pinned=false
	await glide(Vector2(1200,420),.3)
	await swing(RANGE,.03,.8)
	await burst(1.6)
	await seconds(.4)
	h.pinned=true
	for q in [["thunder",.5],["ricochet",1.3],["flamethrower",1.3],["vulcan",2.3]]:
		await seconds(.25)
		await press("kit:gun:"+q[0],.3)
		await glide(Vector2(1200,420),.2)
		await swing(RANGE+(.10 if q[0]=="vulcan" else (-.05 if q[0]=="ricochet" else 0.)),.05,.35)
		await burst(q[1])
		await seconds(.25)
	h.pinned=false
	h.change({"gun":"thunder","side":"green","hull":"viking"})
	await seconds(.4)
	h.gate_until=h.t+4.5
	await swing(0.,.03,.8)
	await burst(2.9)
	await seconds(.5)
	await seconds(1.)
# The parts of the perks in the light of the hall. The menu itself does not put them on.
func show_perks():
	var Perks=load("res://rts/perk_parts.gd")
	for q in [["viking","railgun","viking_ram","railgun_quick"],["titan","smoky","titan_cover","smoky_reload"],["wasp","isida","wasp_eye","isida_revive"]]:
		h.change({"hull":q[0],"gun":q[1]})
		await seconds(1.6)
		for id in [q[2],q[3]]: if not Perks.on(h.bench.tank,id): print("ERROR: ",id," ",h.bench.tank.hull_type," ",h.bench.tank.turret_type)
		await seconds(.4)
		await shot("perks_"+q[0])
