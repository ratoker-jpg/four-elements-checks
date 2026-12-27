extends SceneTree
# What the hangar costs: auto/run.ps1 menu_bench. Standing still, firing, changing parts, the wall of trophies, at a limit of
# 120 frames a second and without one; then how long it takes to come from the menu to a match and back.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
var shell
var h
func _initialize(): go.call_deferred()
func measure(title:String,seconds:float,each:=Callable()):
	var line="FPS %s:"%title
	for limit in [120,0]:
		Engine.max_fps=limit
		for i in 30: await process_frame
		var times=[]
		var last=Time.get_ticks_usec()
		var t=0.
		while t<seconds:
			await process_frame
			var now=Time.get_ticks_usec()
			times.append((now-last)/1000.)
			t+=(now-last)/1e6
			last=now
			if each.is_valid(): each.call(t)
		times.sort()
		line+=" limit %d - %.1f fps, median %.2f ms, p99 %.2f, worst %.1f, late %.1f %%;"%[limit,times.size()/t,times[times.size()/2],times[int(times.size()*.99)],times[-1],100.*times.filter(func(v): return v>10.).size()/times.size()]
	print(line)
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.profile.got=["crest_green","barrel","plate","crossed","lamp","tracks"]
	shell.profile.shelf=["crest_green","barrel","plate","crossed","lamp","tracks","","","",""]
	var from=Time.get_ticks_msec()
	shell.start(world)
	await RenderingServer.frame_post_draw
	print("FPS up in ",Time.get_ticks_msec()-from," ms, since the launch ",Time.get_ticks_msec())
	h=shell.scene
	for i in 200: await process_frame
	await measure("rest",4.)
	h.bench.touched=true
	h.used=true
	var firsts=[]
	for gun in Tank.TURRETS:
		h.change({"gun":gun})
		for i in 40: await process_frame
		h.fire_right=true
		var worst_=0.
		var was_=Time.get_ticks_usec()
		for i in 90:
			await process_frame
			var now_=Time.get_ticks_usec()
			worst_=maxf(worst_,(now_-was_)/1000.)
			was_=now_
		h.fire_right=false
		firsts.append("%s %.0f"%[gun,worst_])
	print("FPS longest frame at the first shot, ms: ",", ".join(firsts))
	h.bench.touched=true
	h.used=true
	h.bench.tank.turret.rotation.y=wrapf(-.955-h.bench.tank.rotation.y,-PI,PI)
	h.fire_right=true
	h.change({"gun":"flamethrower"})
	await measure("Firebird burns",3.)
	h.fire_right=false
	var turn=[0,0.]
	await measure("a new part every half a second",5.,func(t):
		if t<turn[1]: turn[1]=0.
		if t-turn[1]<.5: return
		turn[1]=t
		turn[0]+=1
		h.change({"hull":Tank.HULLS[turn[0]%7],"gun":Tank.TURRETS[turn[0]%10]}))
	Engine.max_fps=0
	from=Time.get_ticks_msec()
	await shell.begin()
	await RenderingServer.frame_post_draw
	print("FPS to the match ",Time.get_ticks_msec()-from," ms")
	from=Time.get_ticks_msec()
	shell.open_menu()
	await RenderingServer.frame_post_draw
	print("FPS back to the hangar ",Time.get_ticks_msec()-from," ms")
	print("END bench")
	quit()
