extends SceneTree
# godot --path . --script rts/run.gd -- [sandbox] [map <name>] [play | quit <seconds>]
# "play" is the owner's full screen with the mouse kept inside; without it the run closes by itself.
const World=preload("res://rts/world.gd")
const Session=preload("res://rts/session.gd")

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var play="play" in args
	var headless=DisplayServer.get_name()=="headless"
	if not headless:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.title="4 элемента"
		if play:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var world=World.new()
	if args.find("map")>=0: world.map_name=args[args.find("map")+1]
	root.add_child(world)
	await world.build()
	var session=Session.new()
	root.add_child(session)
	session.start(world,"sandbox" if "sandbox" in args else "duel")
	if play:
		Input.mouse_mode=Input.MOUSE_MODE_CONFINED
	else:
		session.cam.edge_scroll=false
		var i=args.find("quit")
		var seconds=float(args[i+1]) if i>=0 else 8.
		await create_timer(seconds).timeout
		print("END duel clock ",snappedf(session.sim.clock,.1)," units ",session.sim.units.size()," fps ",Engine.get_frames_per_second())
		quit()
