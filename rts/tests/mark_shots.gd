extends "res://rts/tests/mark_test.gd"
# Brief 417: pictures of the mark, the fast counting and the replay. A window off the screen:
#   godot --resolution 1920x1080 --wid <owner off screen> --script rts/tests/mark_shots.gd -- <folder of marks> <folder of pictures>
var out:=""

func snap(title:String):
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(title+".png"))
	print("SNAP ",title)

func go():
	var args=OS.get_cmdline_user_args()
	dir=str(args[0]).replace("\\","/")
	out=str(args[1]).replace("\\","/")
	if not dir.begins_with("D:/Temp/") or not out.begins_with("D:/Temp/"):
		quit(1)
		return
	OS.set_environment("RTS_MARKS",dir)
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.make_dir_recursive_absolute(out)
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	dev=shell.dev
	await seconds(2.)
	var m=dev.mark
	dev.open=true
	dev.tab="bots"
	await seconds(1.)
	await snap("1_bots_window")
	var job:Dictionary=dev.quick_job()
	job.limit=420.
	dev.quick.start(job)
	while dev.quick.state=="running" and dev.quick.minute<.5: await process_frame
	await snap("2_counting")
	# the window is closed so that the replay is seen, it opens by itself
	dev.open=false
	while dev.quick.state=="running": await process_frame
	print("INFO quick ",dev.quick.state," ",dev.quick.message," ",dev.quick.result)
	for i in 6000:
		await process_frame
		if shell.replay and shell.replay.deck and not shell.building and shell.screens.page=="": break
	await seconds(1.)
	var v=shell.replay
	var d=v.deck
	# a moment with shooting
	var shots_:Array=v.film.shots
	var when:float=shots_[shots_.size()/2][0] if shots_ else 120000.
	v.go(when)
	var shooter=d.sim.units.get(shots_[shots_.size()/2][2]) if shots_ and shots_[shots_.size()/2].size()>2 else null
	var tank=shooter if shooter else d.sim.units.values().filter(func(u): return u.kind=="tank")[0]
	d.cam.goal_size=40.
	d.cam.size=40.
	d.cam.look_at_point(tank.pos(),true)
	v.act("speed:0")
	await seconds(2.)
	await snap("3_replay_x025")
	await key(KEY_F9)
	await seconds(.5)
	await snap("4_mark_empty_replay")
	await type("вот тут танк стоит и не стреляет, хотя враг прямо перед ним, а башня смотрит в другую сторону. и ещё второй подъехал и тоже просто стоит, длинная диктовка, чтобы поле выросло и стало видно, как оно переносит строки на узком окне")
	var r:Rect2=d.controls.pick.rect(tank).grow(30)
	await draw_line_(ring(r))
	await draw_line_([r.position+Vector2(-220,-120),r.position+Vector2(-20,0)])
	await snap("5_mark_drawn_long")
	await key(KEY_ENTER)
	await seconds(1.)
	var events:Array=v.film.marks
	if events:
		var line:Rect2=v.boxes.line
		var e=events[events.size()/2]
		motion(v.get_global_transform_with_canvas()*(Vector2(line.position.x+line.size.x*e[0]/v.film.length,line.get_center().y)*v.k()))
	await snap("6_replay_marks_list")
	v.act("out")
	await seconds(2.)
	dev.open=true
	dev.tab="bots"
	await snap("7_replays_after")
	print("END PASS 0 BAD 0")
	quit()
