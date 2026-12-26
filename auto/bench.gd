extends Node
# Frame times over the centre: 10 s to gather, then 20 s of clean intervals.
var fly
var battle
var times=[]
var was=0
var worst=[]
var last=0
var t=0.
var from=10.
var long=20.
var stills=0
func start(f,b):
	fly=f
	battle=b
	process_priority=100
func script(): return battle.prof.values().reduce(func(a,b): return a+b,0)
func _process(dt):
	fly.focus=Vector3(0,0,0)
	fly.size=50.
	fly.goal_size=50.
	t+=dt
	var now=Time.get_ticks_usec()
	if t<from:
		battle.prof.clear()
		battle.ticks=0
	elif last: 
		times.append(now-last)
		worst.append([now-last,snappedf(t,.01),script()-was,battle.losses.duplicate(),battle.made.duplicate()])
	was=script()
	last=now
	if t>from+long*(stills+1)/4. and stills<3:
		stills+=1
		get_viewport().get_texture().get_image().save_png("res://_work/d30/%s_%d.png"%[battle.mode,stills])
		last=0
	if t<from+long: return
	var only=times.duplicate()
	worst.sort_custom(func(a,b): return a[0]>b[0])
	for q in worst.slice(0,12): print("slow us ",q)
	only.sort()
	var n=maxi(1,only.size()/100)
	print("FPS mean ",snappedf(1e6*only.size()/only.reduce(func(a,b): return a+b),.1)," low1 ",snappedf(1e6*n/only.slice(-n).reduce(func(a,b): return a+b),.1)," worst frame ms ",only[-1]/1000.," live ",battle.fight.crews.size()," units ",battle.fleet.units.size()," lost ",battle.losses," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," jams ",battle.fleet.jams)
	for k in battle.prof: print("ms per frame ",k," ",snappedf(battle.prof[k]/1000./times.size(),.001))
	if battle.fight.fx: print("vfx total ms ",battle.fight.fx.prof_usec/1000./(t*100.))
	get_tree().quit()
