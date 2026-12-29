extends SceneTree
# "4 elements": the menu and the matches. play_4elements.cmd starts it with "play" (the owner's full screen).
# Without "play" it closes by itself after "quit <seconds>".
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")

const Splash=preload("res://rts/ui/splash.gd")
const Farewell=preload("res://rts/farewell.gd")
const Journal=preload("res://rts/journal.gd")
var gone=false

func _initialize():
	# the engine puts the icon of the project on later, after the first scene; until then its own would be on the taskbar
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_ICON): DisplayServer.set_native_icon("res://rts/ui/icon.ico")
	go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var play="play" in args
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	root.title="4 элемента"
	if play and DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_FULLSCREEN: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	RenderingServer.set_default_clear_color(Color(.030,.042,.052))
	var splash=Splash.new()
	root.add_child(splash)
	var world=World.new()
	root.add_child(world)
	# the land is built by the first match (shell.begin): the menu is there at once
	var shell=Shell.new()
	root.add_child(shell)
	# out through one door: at once the engine may hang (rts/farewell.gd)
	var out=func():
		if gone: return
		gone=true
		if Journal.live!=null: Journal.live.close()
		if play: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		Farewell.leave(self)
	shell.leaving.connect(out)
	auto_accept_quit=false
	root.close_requested.connect(func(): shell.leave())
	# what the owner does in his own game is written down (rts/journal.gd); a check has no "play" or no window
	if play and DisplayServer.get_name()!="headless": Journal.begin(self,shell)
	shell.start(world,play)
	splash.melt(shell.scene)
	# a check: into a match and out of the game the moment it is on the screen
	if "leave" in args:
		await shell.begin()
		await process_frame
		shell.leave()
		return
	if not play:
		var i=args.find("quit")
		await create_timer(float(args[i+1]) if i>=0 else 5.).timeout
		print("END game ",shell.screens.page)
		Farewell.leave(self)
