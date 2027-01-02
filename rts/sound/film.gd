extends SceneTree
# The sound film of a fight for the owner: auto/run.ps1 sound_film, then ffmpeg makes the mp4.
# The engine's movie writer takes the picture and everything the buses play into one avi; nothing sounds in the room.
# A real match as the player has it (fog, interface): ten successive attackers.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const KIT=["smoky","railgun","thunder","shotgun","twins","ricochet","flamethrower","freeze","isida","vulcan"]
const NAMES=["Гвоздь","Рельса","Фугас","Картечь","Близнецы","Рикошет","Пламя","Стужа","Тесла","Шквал"]
var shell
var sim
var session
var snd
var field_:Vector2
var shooter
var target
var title=Label.new()
var frames=0
# Optional range for sequential recording on a busy machine.
var first=clampi(OS.get_environment("RTS_GUN_FIRST").to_int(),0,9)
var limit=clampi(OS.get_environment("RTS_GUN_COUNT").to_int(),1,10-first) if OS.has_environment("RTS_GUN_COUNT") else 10-first
var index=first-1

func _initialize(): go.call_deferred()

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	shell.options.volume=1.
	shell.apply()
	if OS.get_environment("RTS_NATURE")=="1":
		for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id=="vent": shell.lobby.map=i
	await shell.begin()
	session=shell.session
	sim=session.sim
	snd=session.get_node("Sound")
	session.cam.edge_scroll=false
	for team in sim.bases.size():
		if team!=sim.player: sim.purses[team].minerals=0.
	for c in sim.fight.crews: c.tank.cooldown=100.
	field_=open_ground()
	session.cam.look_at_point(field_,true)
	session.cam.goal_size=22.
	var layer=CanvasLayer.new()
	root.add_child(layer)
	layer.layer=90
	layer.add_child(title)
	title.position=Vector2(490,90)
	title.size=Vector2(300,42)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",26)
	title.add_theme_constant_override("outline_size",6)
	print("END sound film starts at frame ",Engine.get_process_frames())
	if OS.has_environment("RTS_NEAR"):
		var near=preload("res://rts/sound/near.gd").new()
		root.add_child(near)
		near.start(self,OS.get_environment("RTS_NEAR").to_int())
	elif OS.has_environment("RTS_NATURE"):
		var walk=preload("res://rts/sound/nature_reel.gd").new()
		root.add_child(walk)
		walk.start(self,OS.get_environment("RTS_NATURE").to_int())
	elif OS.has_environment("RTS_MUSIC"):
		var reel=preload("res://rts/sound/music_film.gd").new()
		root.add_child(reel)
		reel.start(self)
	else:
		process_frame.connect(frame)



func open_ground()->Vector2:
	var hq=sim.bases[sim.player].at
	var map=sim.stage.map
	var across:Vector2=session.cam.right()
	var deep:Vector2=session.cam.down()
	var best:Vector2=hq+sim.bases[sim.player].get_meta("front")*24.
	var score=-1e9
	for x in range(-12,13):
		for y in range(-12,13):
			var p=hq+Vector2(x,y)*4.
			var d=p.distance_to(hq)
			if d<20. or d>60.: continue
			var height=map.ground(p)
			var good=0.
			for i in range(-5,6):
				for j in range(-2,3):
					var q=p+across*(i*4.)+deep*(j*4.)
					if absf(map.ground(q)-height)<.6 and sim.field.space(q)>1.4 and not map.surface_at(q) in ["water","ford"]: good+=1.
			if good*3.-d*.4>score:
				score=good*3.-d*.4
				best=p
	return best

# Five seconds per weapon. Keep the opposing tank from covering the demonstration.
func frame():
	var phase=frames%150
	if phase==0 and frames<150*limit:
		index+=1
		var across:Vector2=session.cam.right()
		var deep:Vector2=session.cam.down()
		title.text="%02d   %s"%[index+1,NAMES[index]]
		if not target or not target.alive:
			target=sim.spawn_tank(1-sim.player,["mammoth","smoky",3,3],field_+across*4.,-across)
			sim.drill.start(target,{"type":"hold"})
			target.body.cooldown=100.
			target.body.max_hp=100000.
			target.body.hp=100000.
		var at=field_-across*4.5+deep*((index%3-1)*3.)
		# The three beams reach 9 m. Allow room for spawn displacement and terrain.
		if KIT[index] in ["flamethrower","freeze","isida"]:
			target.body.heat=0.
			at=target.pos()-across*6.+deep*((index%3-1)*1.6)
		shooter=sim.spawn_tank(sim.player,["viking",KIT[index],1,1],at,at.direction_to(target.pos()))
		shooter.body.cooldown=.38
		sim.drill.start(shooter,{"type":"hold"})
		session.cam.look_at_point((at+target.pos())*.5,false)
	if phase==129 and frames<150*limit:
		print("END weapon ",KIT[index]," ",JSON.stringify(snd.voices.played))
		if index<9: sim.fight.damage(shooter.body,1e6,null)
		else: sim.fight.damage(target.body,1e6,null)
	frames+=1
	if frames>=150*limit+15:
		print("END sound film, voices at most ",snd.voices.peak_busy)
		process_frame.disconnect(frame)
		quit()
