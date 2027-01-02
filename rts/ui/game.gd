extends SceneTree
# "4 elements": the menu and the matches. play_4elements.cmd starts it with "play" (the owner's full screen).
# Without "play" it closes by itself after "quit <seconds>".
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")

const Splash=preload("res://rts/ui/splash.gd")
const Farewell=preload("res://rts/farewell.gd")
const Journal=preload("res://rts/journal.gd")

func _initialize():
	# the engine puts the icon of the project on later, after the first scene; until then its own would be on the taskbar
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_ICON): DisplayServer.set_native_icon("res://rts/ui/icon.ico")
	go.call_deferred()

func go():
	start(self,"play" in OS.get_cmdline_user_args())

static func start(tree:SceneTree,play:bool):
	var viewport=tree.root
	var args=OS.get_cmdline_user_args()
	var window=play and DisplayServer.get_name()!="headless"
	viewport.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	viewport.msaa_2d=Viewport.MSAA_4X
	viewport.title="4 элемента"
	if window and DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_FULLSCREEN: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	RenderingServer.set_default_clear_color(Color(.030,.042,.052))
	var splash=Splash.new()
	viewport.add_child(splash)
	var world=World.new()
	viewport.add_child(world)
	# the land is built by the first match (shell.begin): the menu is there at once
	var shell=Shell.new()
	viewport.add_child(shell)
	# out through one door: at once the engine may hang (rts/farewell.gd)
	var out=func():
		if tree.has_meta("leaving"): return
		tree.set_meta("leaving",true)
		if Journal.live!=null: Journal.live.close()
		# Until the first battle these two nodes do not belong to the scene tree.
		if world.cam.get_parent()==null: world.cam.free()
		if world.sun.get_parent()==null: world.sun.free()
		if window: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		Farewell.leave(tree)
	shell.leaving.connect(out)
	tree.auto_accept_quit=false
	viewport.close_requested.connect(func(): shell.leave())
	shell.start(world,play)
	if DisplayServer.get_name()!="headless": splash.melt(shell.scene)
	else: splash.queue_free()
	if play and preload("res://rts/ui/build.gd").friend(): return
	# a check: into a match and out of the game the moment it is on the screen
	if "leave" in args:
		await shell.begin()
		await tree.process_frame
		shell.leave()
		return
	if not play:
		var i=args.find("quit")
		await tree.create_timer(float(args[i+1]) if i>=0 else 5.).timeout
		print("END game ",shell.screens.page)
		Farewell.leave(tree)
