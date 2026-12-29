extends "res://rts/tests/kit.gd"
# Two medium bots play, the whole map is open: auto/run.ps1 bot_film [seed]. A short film sped up (the movie is
# written by the engine) and six stills in the run folder.
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const LENGTH=85.          # seconds of film
var shots=0
var taken={}

func _initialize(): go.call_deferred()

func shot(name:String):
	if taken.has(name): return
	taken[name]=true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join(name+".png"))
	print("SHOT ",name," t ",int(sim.clock))

# The middle of the busiest fight, or nothing.
func fight_at()->Dictionary:
	var busy=sim.units.values().filter(func(u): return u.combat() and u.c.firing or (u.combat() and u.c.fighting<1.5 and u.c.shots>0))
	var best={"n":0,"at":Vector2.ZERO}
	for u in busy:
		var near=busy.filter(func(v): return v.pos().distance_to(u.pos())<26.)
		if near.size()<=best.n: continue
		var mid=Vector2.ZERO
		for v in near: mid+=v.pos()
		best={"n":near.size(),"at":mid/near.size(),"sides":near.map(func(v): return v.team)}
	return best

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	await stage()
	var args=OS.get_cmdline_user_args()
	var seed_=int(args[0]) if args.size()>0 and args[0]!="" else 2
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	s.text.get_parent().visible=false
	s.marks.visible=false
	Senses.headless(sim)
	var bots=[Bot.join(sim,0,"medium",seed_),Bot.join(sim,1,"medium",seed_)]
	var label=Label.new()
	var layer=CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(label)
	label.position=Vector2(32,24)
	label.add_theme_font_size_override("font_size",30)
	label.add_theme_color_override("font_outline_color",Color(0,0,0,.85))
	label.add_theme_constant_override("outline_size",8)
	var film=0.
	var look=Vector2.ZERO
	var size=150.
	var calm=0.
	var hold=0.
	var after=0.
	var goal=Vector2.ZERO
	var zoom=150.
	while film<LENGTH and after<3.:
		await process_frame
		var dt=1./30.
		film+=dt
		hold-=dt
		var fight=fight_at()
		if hold<=0.:
			hold=3.
			if fight.n>=3:
				goal=fight.at
				zoom=55.
			else:
				calm+=1
				var turn=int(calm)%3
				goal=Vector2.ZERO if turn==0 else sim.bases[turn-1].at*.92
				zoom=170. if turn==0 else 62.
				hold=4.5
		elif fight.n>=5 and zoom>60.:
			hold=0.
		var k=1.-exp(-dt*3.)
		look=look.lerp(goal,k)
		size=lerpf(size,zoom,k)
		world.view(world.place(look),size,-38.,45.)
		# slow enough to see a fight, fast through the building; the rest is paced to fit the film
		var left=maxf(8.,LENGTH-4.-film)
		var pace=clampf((840.-sim.clock)/left,5.,22.)
		sim.rate=minf(pace,6.) if fight.n>=3 and zoom<60. else pace
		if sim.winner>=0:
			after+=dt
		else:
			sim.frame(dt)
		label.text="%d:%02d   x%d"%[int(sim.clock)/60,int(sim.clock)%60,int(sim.rate)]
		if sim.clock>40. and zoom==62. and size<70.: await shot("1_base_nw" if goal.x<0 else "1_base_se")
		if sim.clock>240. and zoom==62. and size<66.: await shot("2_base_later_nw" if goal.x<0 else "2_base_later_se")
		if sim.clock>200. and zoom==170. and size>160.: await shot("3_map")
		if fight.n>=4 and zoom<60. and size<60.: await shot("4_fight")
		if fight.n>=8 and zoom<60. and size<60. and sim.clock>500.: await shot("5_big_fight")
		if sim.clock>700. and zoom==170. and size>160.: await shot("6_late_map")
		if sim.winner>=0 and after>1.: await shot("6_end")
	print("END film winner ",sim.winner," clock ",int(sim.clock)," film ",snappedf(film,.1)," upgrade ms ",bots.map(func(b): return b.by_order.get("upgrade",[0])[0]/1000.),
		" peaks ",bots.map(func(b): return {"think":b.own_peak/1000.,"orders":b.issue_peak/1000.,"mean":b.cost_total/1000./maxi(1,b.cost_steps),"over":b.over,"steps":b.cost_steps}))
	quit()
