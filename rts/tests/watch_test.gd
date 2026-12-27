extends "res://rts/tests/ui_test.gd"
# What stays on the screen of a player whose headquarters fell while his ally fights on: auto/run.ps1 check_watch
# He commands nothing, so nothing on the screen may say that he does.

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	world=World.new()
	world.map_name="four"
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.motion=false
	shell.apply()
	await match_("2x2")
	await player_out()
	for kind in ["factory","laboratory"]:
		await match_("2x2")
		await window(kind)
	await both_lost()
	await match_("2x2")
	await ally_out()
	await match_("ffa")
	await alone()
	print("END PASS ",passed," BAD ",failed)
	quit()

func match_(preset:String):
	var l=shell.lobby
	l.set_faction(0,"green")
	l.preset(preset)
	for i in l.maps.size(): if l.maps[i].id=="four": l.map=i
	shell.chosen()
	await shell.begin()
	hud=shell.hud
	s=shell.session
	s.cam.edge_scroll=false
	hud.guide=true              # as in the first matches of a player
	await wait(4)
	go_on(3.)
	await wait(2)

func go_on(seconds:float):
	var until=s.sim.clock+seconds
	while s.sim.clock<until and s.sim.winner<0: s.sim.step(.04)
func fell(team:int): s.sim.hurt(s.sim.bases[team],1e9)
func plates()->Array: return [hud.resources.visible,hud.actions.visible,hud.goals.visible]

func player_out():
	s.ui.refresh()
	await wait()
	ok("before: money, buttons and the aim of the match are there",plates()==[true,true,true] and spot(hud.actions,"cmd:army").is_finite(),str(plates()))
	# the hand is full: a tank is selected, a place is being picked, a hint is open, energy runs short
	s.selection.set_units(s.sim.units_of(0).filter(func(u): return u.kind=="builder"))
	s.controls.command("build_powerplant",false)
	hud.tip(hud.resources,hud.resources.zones[0])
	s.sim.purses[0].hq=0
	s.ui.refresh()
	await wait()
	ok("before: he picks a place and is told of the lack of energy",s.controls.mode=="place" and hud.warning.visible and hud.hint.visible,s.controls.mode)
	fell(0)
	s.ui.refresh()
	await wait()
	ok("out: no money, no energy, no buttons, no aim",plates()==[false,false,false],str(plates()))
	ok("no place is being picked, no hint and no complaint is left",s.controls.mode=="" and not hud.hint.visible and not hud.warning.visible and not hud.care.visible and not hud.mode.visible)
	go_on(8.)
	s.ui.refresh()
	await wait()
	ok("the same when all of his is gone",plates()==[false,false,false] and s.sim.units_of(0).filter(func(u): return u.alive).is_empty())
	ok("he is told why",hud.message.visible and hud.message.data.text==s.sim.ALONE,str(hud.message.data))
	ok("the clock, the menu and the map stay",hud.corner.visible and hud.minimap.visible)
	for name in ["F1","F2","B","A"]: key(name)
	await wait()
	ok("keys bring nothing back",plates()==[false,false,false] and s.controls.mode=="" and s.selection.mine().is_empty())
	# one look at an ally's building: a card, still no buttons
	s.selection.set_units([s.sim.bases[1]])
	s.ui.refresh()
	await wait()
	ok("an ally's headquarters selected: still nothing to press",not hud.actions.visible)
	key("F10")
	await wait()
	ok("he can go to the menu",s.sim.paused)
	key("F10")
	await wait()
	fell(2)
	fell(3)
	s.ui.refresh()
	await wait()
	ok("the ally won: he won, and is no longer told that the ally holds",s.sim.won(0) and s.ui.state.message!=s.sim.ALONE,s.ui.state.message)

# A building with a window of its own is open when the headquarters falls.
func window(kind:String):
	var sim=s.sim
	sim.purses[0].tier=2
	var u=sim.works.raise_building(0,kind,sim.bases[0].at+Vector2(26,0),0.,10.)
	u.progress=1.
	u.hp_left=u.full
	sim.works.finished_building(u)
	s.selection.set_units([u])
	s.ui.refresh()
	await wait()
	ok("%s: its window is open"%kind,hud.lab.visible if kind=="laboratory" else hud.actions.visible)
	fell(0)
	s.ui.refresh()
	await wait()
	ok("%s: it shuts at once, not with the blast"%kind,u.alive and not hud.actions.visible and not hud.lab.visible and not hud.pace.visible and not hud.fit.visible)

# He has been looking on, and then the ally falls too: nothing comes back on the way to the page of the result.
func both_lost():
	go_on(8.)
	fell(1)
	s.ui.refresh()
	var back=false
	var till=Time.get_ticks_msec()+6000
	while Time.get_ticks_msec()<till and hud.visible:
		await process_frame
		if true in plates(): back=true
	ok("both fell: money, buttons and the aim do not come back",s.sim.defeated(0) and not back and s.ui.state.message!=s.sim.ALONE,s.ui.state.message)
	ok("and the page of the result comes",not hud.visible)

func ally_out():
	fell(1)
	go_on(8.)
	s.ui.refresh()
	await wait()
	ok("the ally is out, the player is not: everything is on its place",plates()==[true,true,true] and s.ui.state.message!=s.sim.ALONE,str(plates()))

func alone():
	fell(2)
	go_on(8.)
	s.ui.refresh()
	await wait()
	ok("every side for itself, a rival is out: everything is on its place",plates()==[true,true,true],str(plates()))
