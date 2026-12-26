extends SceneTree
# What the interface costs: the same standing sandbox with the plates on and off by turns. auto/run.ps1 ui_bench, alone.
# "all" is with the state refreshed ten times a second and the clock running; the worst case, a factory, is measured too.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Mock=preload("res://rts/ui/mock_state.gd")
const TURN=2.
const ROUNDS=4

func _initialize(): go.call_deferred()
func mean(a:Array)->float:
	var s=0.
	for v in a: s+=v
	return s/maxf(1.,a.size())

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var world=World.new()
	root.add_child(world)
	await world.build()
	var shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.kind="sandbox"
	shell.begin()
	var hud=shell.hud
	var s=shell.session
	s.cam.edge_scroll=false
	s.selection.set_units(s.sim.units_of(0).filter(func(u): return u.combat()))
	s.cam.look_at_point(s.selection.picked[0].pos(),true)
	# "plain": the setting for weak cards, without the blur
	for name in ["army","factory","plain"]:
		shell.options.glass=name!="plain"
		shell.apply()
		hud.mock=null
		if name!="army":
			hud.mock=Mock.make("factory")
			hud.refresh()
		for i in 90: await process_frame
		var times={true:[],false:[]}
		var own=[]
		for turn in ROUNDS*2:
			var on=turn%2==0
			hud.visible=on
			for i in 12: await process_frame
			var last=Time.get_ticks_usec()
			var t=0.
			while t<TURN:
				await process_frame
				var now=Time.get_ticks_usec()
				times[on].append((now-last)/1000.)
				t+=(now-last)/1e6
				last=now
				if on:
					if hud.mock!=null and Engine.get_process_frames()%30==0:
						hud.mock.clock+=1
						hud.refresh()
					own.append(hud.spent/1000.)
		for a in times.values(): a.sort()
		own.sort()
		var half=func(a): return a[a.size()/2]
		print("FPS ",name,": frame with ",snappedf(mean(times[true]),.001)," ms, without ",snappedf(mean(times[false]),.001)," ms, price ",snappedf(mean(times[true])-mean(times[false]),.001)," ms (median ",snappedf(half.call(times[true])-half.call(times[false]),.001),"); script mean ",snappedf(mean(own),.001)," p99 ",snappedf(own[int(own.size()*.99)],.001)," frames ",times[true].size(),"+",times[false].size())
	print("END bench")
	quit()
