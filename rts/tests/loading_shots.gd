extends SceneTree
# The road from the engine to a match as the player sees it: auto/run.ps1 ui_loading [map] [height]
#   -> results/68/<height>/: splash.png, menu.png, loading_*.png, match.png, and "T" lines: when every step of the bar came.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Splash=preload("res://rts/ui/splash.gd")
var shell
var folder=""
func _initialize(): go.call_deferred()
func shot(name:String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)
func go():
	var args=OS.get_cmdline_user_args()
	var title=args[0] if args.size() and args[0] else "duel"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	folder=ProjectSettings.globalize_path("res://results/68/%d/"%root.size.y)
	DirAccess.make_dir_recursive_absolute(folder)
	RenderingServer.set_default_clear_color(Color(.030,.042,.052))
	var splash=Splash.new()
	root.add_child(splash)
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	await shot("splash")
	await splash.melt(shell.scene)
	await create_timer(1.5).timeout
	await shot("menu")
	var l=shell.lobby
	l.preset("2x2" if title in ["four","pass","crater"] else "1x1")
	for i in l.maps.size(): if l.maps[i].id==title: l.map=i
	shell.chosen()
	shell.screens.open("setup","menu")
	await create_timer(.4).timeout
	# every frame of the loading: how far the bar is and how long the picture stood
	var from=Time.get_ticks_msec()
	var trace=[]
	var last=[from]
	var watch=func():
		var now=Time.get_ticks_msec()
		trace.append([now-from,shell.screens.loading.part,now-last[0],shell.screens.loading.text])
		last[0]=now
	RenderingServer.frame_post_draw.connect(watch)
	shell.begin()
	var want=[.02,.3,.6,.85]
	var shots=[]
	while shell.building or shell.screens.page=="loading":
		if want and "shots" in args and shell.screens.loading.part>=want[0]:
			shots.append(root.get_texture().get_image())
			want.pop_front()
		await RenderingServer.frame_post_draw
	RenderingServer.frame_post_draw.disconnect(watch)
	for i in shots.size(): shots[i].save_png(folder+"loading_%s_%d.png"%[title,i])
	var worst=trace.reduce(func(a,b): return a if a[2]>b[2] else b)
	var jump=0.
	var seen=""
	for i in trace.size():
		if i: jump=maxf(jump,trace[i][1]-trace[i-1][1])
		if trace[i][3]!=seen:
			seen=trace[i][3]
			print("T %6d ms  %.2f  %s"%[trace[i][0],trace[i][1],seen])
	for q in trace: if q[2]>300: print("T stood ",q[2]," ms at ",snappedf(q[1],.01)," before: ",q[3])
	print("END loading ",title," ms ",trace[-1][0]," frames ",trace.size()," longest ",worst[2]," biggest step ",snappedf(jump,.01))
	await create_timer(.5).timeout
	await shot("match_"+title)
	quit()
