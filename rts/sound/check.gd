extends "res://rts/tests/kit.gd"
# Headless check of the sound: auto/run.ps1 check_sound. Nothing is heard: the engine runs with the dummy driver.
# Events are made by hand where a fight would take long; one short real fight closes the circle.
const Bank=preload("res://rts/sound/bank.gd")
const UiSound=preload("res://rts/sound/ui_sound.gd")
const Music=preload("res://rts/sound/music.gd")
const PageCredits=preload("res://rts/ui/page_credits.gd")
const Options=preload("res://rts/ui/options.gd")
const Senses=preload("res://rts/senses.gd")
const GUNS=["smoky","twins","railgun","ricochet","shotgun","thunder","flamethrower","freeze","isida","vulcan"]
var snd
var music_
var home:Vector2

func _initialize(): go.call_deferred()

func look(p:Vector2): s.cam.look_at_point(p,true)
func step(seconds:=.16,times:=1):      # a little over the slowest look of the sound
	for i in times: snd.step(seconds)
func clear():
	snd.voices.stop_all()
	snd.voices.last.clear()
	snd.heard.clear()
func heard(event:String)->bool: return snd.heard.any(func(q): return q[0]==event)
func tank(team:int,gun:String,p:Vector2,hull:="wasp"): return sim.spawn_tank(team,[hull,gun,0,0],p,Vector2(1,0))

func go():
	preload("res://rts/economy.gd").lifted=3      # these checks play the whole game, T2 and T3 with it
	if OS.has_environment("RTS_SOUND_PRICE"):
		await price()
		quit()
		return
	await load_map("duel")
	home=hq().at+hq().get_meta("front")*24.
	look(home)
	bank()
	near_sound()
	guns()
	blows()
	base()
	await interface()
	voices()
	surroundings()
	await fog()
	fight()
	music_=Music.new()
	root.add_child(music_)
	music_.set_process(false)
	music_.session=s
	music_.finish_reading()
	cost()
	building_audio()
	music()
	music_.queue_free()
	await after()
	await ash()
	print("END PASS ",passed," BAD ",failed)
	quit()

# ---------- the files ----------
func bank():
	var output=[]
	var status=OS.execute("python",["-B",ProjectSettings.globalize_path(Bank.FOLDER+"check_tones.py")],output,true,false)
	ok("no sustained pure tones in WAV files",status==0," ".join(output))
	var missing=[]
	for name in Bank.cfg().events:
		var all=Bank.of(name)
		if all.is_empty() or all.any(func(q): return q==null or q.get_length()<=0.): missing.append(name)
	ok("every event has its sound on the disk",missing.is_empty(),", ".join(missing))
	ok("buses and the limiter are there",AudioServer.get_bus_index("Effects")>0 and AudioServer.get_bus_index("Interface")>0 and AudioServer.get_bus_effect(0,0) is AudioEffectHardLimiter)
	Bank.volumes(.5,0.)
	var e=AudioServer.get_bus_index("Effects")
	var i=AudioServer.get_bus_index("Interface")
	ok("the two sliders set their buses",absf(AudioServer.get_bus_volume_db(e)-linear_to_db(.5))<.1 and AudioServer.is_bus_mute(i) and not AudioServer.is_bus_mute(e))
	Bank.volumes(1.,1.)

func near_sound():
	var saved=s.cam.size
	look(hq().at)
	var levels=[]
	for size in [14.,34.,62.]:
		s.cam.size=size
		snd.ear()
		levels.append(snd.hear(snd.focus,true)[0])
	ok("work falls with camera height",levels[0]>levels[1] and levels[1]>levels[2] and levels[2]<.04,str(levels))
	ok("combat remains audible at 62 m",snd.hear(snd.focus)[0]>.55)
	s.cam.size=14.
	snd.ear()
	var side=s.cam.right()*8.
	ok("left and right of the ear",snd.hear(snd.focus-side,true)[1]<0. and snd.hear(snd.focus+side,true)[1]>0.)
	snd.at("shot_smoky",snd.focus)
	ok("nearby battle ducks work",snd.hear(snd.focus,true)[0]<.4)
	step(.16,5)
	var group={}
	var two=0.
	for i in 10:
		snd.merge_motor(group,"harvester_move",.6,.15)
		if i==1: two=group.harvester_move[2]
	var rise=linear_to_db(group.harvester_move[2]/two)
	ok("ten workers within 6 dB of two",group.size()==1 and rise<=6.,"%.2f dB"%rise)
	ok("idle research is silent",snd.voices.count("hq_research")==0)
	works.research[0]={"left":8.,"time":45.}
	step(.16,3)
	ok("the headquarters hums while it grows a tier",snd.voices.count("hq_research")==1 and snd.voices.count("lab_loop")==0)
	purse().reserve("sound_test",9999)
	step(.16,5)
	ok("no power, no research sound",snd.voices.count("hq_research")==0)
	purse().release("sound_test")
	works.research[0]=null
	s.cam.size=saved
	look(home)
	clear()

# ---------- ten guns ----------
func guns():
	var made={}
	var at=home
	for n in GUNS.size(): made[GUNS[n]]=tank(0,GUNS[n],at+Vector2((n%5-2)*4.,floori(n/5.)*5.))
	step()
	for gun in ["smoky","twins","railgun","ricochet","shotgun","thunder"]:
		clear()
		made[gun].c.shots+=1
		step()
		ok("shot of "+gun,heard("shot_"+gun))
	clear()
	var t=made.railgun.body
	t.charge=1.18
	step()
	ok("railgun: no early charge for a slow level",not heard("rail_charge"))
	t.charge=1.
	step()
	ok("railgun charging",heard("rail_charge"))
	ok("charge bridges the final scan",Bank.of("rail_charge")[0].get_length()>=1.015+snd.LOOK_EVERY)
	t.charge=-1.
	made.railgun.c.shots+=1
	step()
	ok("railgun: discharge follows the shot counter",heard("shot_railgun"))
	for gun in ["twins","ricochet","thunder"]:
		clear()
		var attacker=made[gun]
		made.smoky.c.last_hit=attacker.c
		made.smoky.body.hp-=10.
		step()
		if gun=="twins":
			ok("twins already contains the hit",not heard("hit_armor"))
		else:
			var sample=Bank.of("hit_armor")[1 if gun=="thunder" else 2]
			ok(gun+" uses its own impact",snd.voices.busy().any(func(v): return v.name=="hit_armor" and v.p.stream==sample))
		made.smoky.c.last_hit=null
	for gun in ["flamethrower","freeze","isida"]:
		var name=snd.STREAMS[gun]
		clear()
		made[gun].c.firing=true
		step()
		step()
		ok(gun+": start and loop",heard(name+"_start") and snd.voices.count(name+"_loop")==1)
		made[gun].c.firing=false
		step(.1,8)
		ok(gun+": end, the loop fades out",heard(name+"_end") and snd.voices.count(name+"_loop")==0)
	clear()
	var v=made.vulcan
	v.body.spin=.5
	step()
	ok("vulcan spins up",heard("vulcan_start"))
	v.body.spin=1.
	for i in 6:
		v.c.shots+=1
		step(.05)
	ok("vulcan fires: one loop",snd.voices.count("vulcan_loop")==1)
	v.body.spin=0.
	step(.1,8)
	ok("vulcan runs down, the loop fades out",heard("vulcan_end") and snd.voices.count("vulcan_loop")==0)
	# more streams than the limit, all as loud: the same three go on, none starts over
	clear()
	var many=[]
	for n in 6:
		var u=tank(0,"freeze",home+Vector2(n-3,-8))
		if u: many.append(u)
	step()
	for u in many: u.c.firing=true
	step(.1,3)
	var started=snd.voices.played.get("freeze_loop",0)
	step(.1,20)
	ok("six equal streams: three loops, none starts over",snd.voices.count("freeze_loop")==3 and snd.voices.played.get("freeze_loop",0)==started,"%d new starts"%(snd.voices.played.get("freeze_loop",0)-started))
	for u in many: sim.fight.damage(u.body,1e6,null)
	sim.step(DT)
	step(.1,8)
	# the loop of a stream dies with its tank
	clear()
	made.flamethrower.c.firing=true
	step(.1,3)
	ok("a stream before the death of the tank",snd.voices.count("flame_loop")==1)
	sim.fight.damage(made.flamethrower.body,1e6,null)
	sim.step(DT)
	step(.1,8)
	ok("the loop ends with the death of the tank",snd.voices.count("flame_loop")==0)
	ok("a tank blows up",heard("boom_tank"))
	for u in made.values(): if u.alive: sim.fight.damage(u.body,1e6,null)
	sim.step(DT)

# ---------- hits, ground, trees ----------
func blows():
	var u=tank(0,"smoky",home)
	step()
	clear()
	u.body.hp-=20.
	step()
	ok("a hit on armour",heard("hit_armor"))
	clear()
	u.body.hp-=1.
	step()
	ok("the trickle of a stream is not a hit",not heard("hit_armor"))
	clear()
	sim.fight.debris(sim.stage.place(home+Vector2(3,3)))
	ok("a shell into the ground",heard("hit_ground") or heard("splash"))
	var tree=-1
	for i in sim.woods.list.size():
		if sim.woods.stands(i) and (tree<0 or sim.woods.list[i].at.distance_to(home)<sim.woods.list[tree].at.distance_to(home)): tree=i
	clear()
	look(sim.woods.list[tree].at)
	sim.woods.fell(tree,Vector2.RIGHT)
	ok("a tree falls",heard("tree_fall"))
	look(home)
	clear()
	var far=home+Vector2(70,70) if home.x<0 else home-Vector2(70,70)
	sim.fight.debris(sim.stage.place(far))
	ok("off the screen is silent",snd.heard.is_empty() and snd.hear(far).is_empty(),str(snd.hear(far)))
	ok("nearer is louder than the edge",snd.hear(Vector2(s.cam.focus.x,s.cam.focus.z))[0]>snd.hear(Vector2(s.cam.focus.x,s.cam.focus.z)+s.cam.right()*25.)[0])
	# one hum for many
	clear()
	var more=[u]
	for n in 5: more.append(tank(0,"smoky",home+Vector2(n*4.-8.,6.),"mammoth" if n%2 else "wasp"))
	for q in more: q.m.v=Vector2(5,0)
	step(.11,6)
	ok("engines: one hum of each weight, not one a tank",snd.voices.count("engine_light")==1 and snd.voices.count("engine_heavy")==1)
	for q in more: q.m.v=Vector2.ZERO
	step(.11,8)
	ok("engines stop with the tanks",snd.voices.count("engine_light")==0 and snd.voices.count("engine_heavy")==0)
	for q in more: sim.fight.damage(q.body,1e6,null)
	sim.step(DT)

# ---------- the base ----------
func base():
	var workers=of("harvester")
	var h=workers[0]
	look(h.pos())
	clear()
	step()
	h.job.state="dig"
	step()
	ok("a harvester loads",snd.voices.count("dig_loop")==1)
	h.job.state="dump"
	step()
	ok("a harvester unloads",heard("dump"))
	h.job.state="idle"
	step(.1,8)
	ok("the loading stops",snd.voices.count("dig_loop")==0)
	rich(0)
	look(home)
	var site=works.raise_building(0,"powerplant",works.build.centre(cell("powerplant")),0.,100.)
	look(site.at)
	clear()
	step()
	site.progress=.2
	step()
	ok("the printer of a site",snd.voices.count("print_loop")==1)
	step(.1,8)
	ok("no builder, no printing",snd.voices.count("print_loop")==0)
	site.progress=1.
	site.hp_left=site.full
	works.finished_building(site)
	ok("a building is ready",heard("build_done"))
	step()
	clear()
	sim.hurt(site,30.)
	step()
	ok("a hit on a building",heard("hit_building"))
	clear()
	works.demolish(site)
	ok("a building is taken down",heard("demolish"))
	var other=works.raise_building(0,"powerplant",works.build.centre(cell("powerplant")),0.,100.)
	look(other.at)
	clear()
	sim.hurt(other,1e6)
	ok("a building blows up",heard("boom_building"))
	sim.drones.on=true
	for i in 400: sim.drones.step(.1)
	var d=sim.drones.of(0)
	if d:
		look(d[0].at)
		clear()
		d[0].mending=true
		step()
		ok("a drone mends",snd.voices.count("weld_loop")==1)
		d[0].mending=false
		sim.drones.hurt(d[0],1e6)
		step()
		ok("a drone shot down",heard("boom_small"))
	else: ok("a drone mends",false,"no drones appeared")
	var w=of("builder")[0]
	look(w.pos())
	clear()
	sim.hurt(w,1e6)
	ok("a worker blows up",heard("boom_small"))
	look(home)
	clear()
	sim.clock+=5.
	var out=tank(0,"smoky",home)
	ok("a tank comes out of the factory",heard("factory_out"))
	sim.fight.damage(out.body,1e6,null)
	sim.step(DT)

# ---------- buttons and calls ----------
func ui_played(name:String)->int: return UiSound.node.voices.played.get(name,0)
class Board:                  # what a plate of the interface asks of its hud
	func refuse(_r): pass
	func tip(_p,_z): pass
func interface():
	UiSound.play("ui_hover")
	for i in 2: await process_frame
	UiSound.node.set_process(false)
	var v=UiSound.node.voices
	var before=ui_played("ui_press")
	v.tick(1.)
	UiSound.play("ui_press")
	ok("a button",ui_played("ui_press")==before+1)
	v.tick(1.)
	before=ui_played("ui_refuse")
	s.controls.note.emit("Точка сбора поставлена")
	ok("a confirmation is silent",ui_played("ui_refuse")==before)
	s.controls.note.emit("Не хватает 6 минералов")
	ok("a refusal",ui_played("ui_refuse")==before+1)
	v.tick(1.)
	# the plates themselves: pointed at, pressed, pressed while shut
	var plate=preload("res://rts/ui/pane.gd").new()
	plate.hud=Board.new()
	plate.zone(Rect2(0,0,10,10),"open")
	plate.zone(Rect2(20,0,10,10),"shut","","",Callable(),true,"no")
	var was=[ui_played("ui_hover"),ui_played("ui_press"),ui_played("ui_refuse")]
	plate.point("open")
	v.tick(1.)
	plate.press(plate.zones[0],null)
	v.tick(1.)
	plate.press(plate.zones[1],null)
	ok("a plate: hover, press, refusal",ui_played("ui_hover")==was[0]+1 and ui_played("ui_press")==was[1]+1 and ui_played("ui_refuse")==was[2]+1)
	plate.free()
	v.tick(1.)
	before=ui_played("alarm")
	snd.time=1000.
	sim.alarm.emit(0,home,"")
	v.tick(1.)
	snd.time+=4.
	sim.alarm.emit(0,home,"")
	ok("we are attacked: once in ten seconds",ui_played("alarm")==before+1)
	snd.time+=7.
	sim.alarm.emit(0,home,"")
	ok("and again after them",ui_played("alarm")==before+2)
	v.tick(1.)
	sim.alarm.emit(1,home,"")
	ok("another side's trouble is silent",ui_played("alarm")==before+2)

# ---------- the limit ----------
func voices():
	clear()
	var v=snd.voices
	var events=Bank.cfg().events.keys().filter(func(n): return not Bank.event(n).get("loop",false) and not Bank.event(n).get("interface",false))
	for i in 12:
		for name in events: v.play(name,.8,0.)
		v.tick(.2)
	var players=0
	for n in root.find_children("*","AudioStreamPlayer",true,false): players+=1
	ok("never more than 32 players",players<=32,"%d players"%players)
	ok("never more than the voices of the match",v.busy().size()<=int(Bank.cfg().voices.match) and v.peak_busy<=int(Bank.cfg().voices.match),"busy %d, most %d"%[v.busy().size(),v.peak_busy])
	v.stop_all()
	v.last.clear()
	var before=v.played.get("shot_smoky",0)
	for i in 5: v.play("shot_smoky",.5,0.)
	ok("shots of one instant are one voice",v.played.shot_smoky==before+1 and v.count("shot_smoky")==1)
	v.stop_all()
	v.last.clear()
	for i in 40:
		v.play(["hit_ground","ping","splash","tree_fall"][i%4],1.,0.)
		v.tick(.16)
	# fill all the rest with things of middle weight, then ask for the most important one
	for name in ["shot_smoky","shot_thunder","shot_railgun","shot_shotgun","shot_twins","shot_ricochet","boom_tank","boom_small","hit_armor","tree_fall"]:
		for i in 6:
			v.last.clear()
			v.play(name,.6,0.)
	var full=v.busy().size()
	v.last.clear()
	ok("the important pushes the small out",full==int(Bank.cfg().voices.match) and v.play("boom_hq",1.,0.) and v.count("boom_hq")==1 and v.busy().size()==full,"busy before %d"%full)
	v.stop_all()

# ---------- wind and water ----------
func surroundings():
	clear()
	var light=sim.daylight
	sim.daylight=1.
	var size:float=s.cam.size
	s.cam.size=14.
	var empty:=spot(func(near): return near.is_empty())
	look(empty)
	snd.ear()
	snd.watch_around()
	var day:float=snd.around.wind[1]
	sim.daylight=0.
	snd.watch_around()
	ok("the wind is quieter at night",snd.around.wind[1]<day*.6,"%.2f against %.2f"%[snd.around.wind[1],day])
	sim.daylight=light
	var shore=Vector2.INF
	var map=sim.stage.map
	for x in range(-60,61,6):
		for y in range(-60,61,6):
			var p=Vector2(x,y)
			if shore==Vector2.INF and map.surface_at(p)=="water": shore=p
	look(shore)
	step(.6)
	ok("water is heard by the shore",snd.voices.count("water_loop")==1,str(shore))
	clear()
	look(empty)
	step(.6,3)
	ok("an empty place: no nature, the old wind alone",empty!=Vector2.INF and nature()==0 and snd.voices.count("wind_loop")==1,str(empty))
	var thick:=spot(func(near): return near.has("forest") and not near.has("water") and near.forest[0]>.4)
	look(thick)
	step(.6,6)
	ok("the wood is heard by the trees, one copy",thick!=Vector2.INF and snd.voices.count("forest_loop")==1 and snd.voices.count("water_loop")==0,str(thick))
	step(.16,20)
	ok("next to the wood the old wind is gone",snd.voices.count("wind_loop")==0)
	var calm:=voice("forest_loop").goal as float
	snd.duck_until=snd.time+30.
	step(.16,8)
	var low:=voice("forest_loop").goal as float
	ok("in a fight nature steps back by 6 to 8 dB",low<calm*.5 and low>calm*.4,"%.3f against %.3f"%[low,calm])
	snd.duck_until=-1.
	step(.16,8)
	look(empty)
	# the surroundings are looked at twice a second, then the voice sinks over 0.8 s
	var way=[]
	for i in 8:
		step(.1)
		way.append(snappedf(voice("forest_loop").gain,.001))
	ok("it leaves smoothly",way[-1]<calm and way[-1]>0. and way.any(func(g): return g<calm*.7 and g>calm*.1),"%.3f: %s"%[calm,way])
	step(.16,30)
	ok("and then is silent",snd.voices.count("forest_loop")==0)
	sim.stage.biome="snow"
	look(thick)
	snd.ear()
	ok("no wood sound in the snow",not snd.land.look(snd.focus,snd.right,snd.down,14.).has("forest"))
	sim.stage.biome="green"
	# loudness in the game: the file (nature.py -26 LUFS, the engines -17.4) and db of sound.json
	var loud:=func(name:String,file:float): return file+float(Bank.event(name).db)
	var levels:=["water_loop","forest_loop","lava_loop"].map(func(n): return loud.call(n,-26.))
	ok("nature at -48 LUFS, under a tank near by and under every shot",levels.all(func(q): return absf(q+48.)<.1 and q<=loud.call("engine_heavy",-17.5)-6. and q<=loud.call("shot_railgun",-27.)-8.),str(levels))
	var near_far:=[]
	for height in [34.,62.]:
		clear()
		s.cam.size=height
		look(shore)
		snd.ear()
		snd.watch_around()
		near_far.append(snd.around.water[1])
	var water:float=loud.call("water_loop",-26.)+linear_to_db(near_far[1])
	var engine:float=loud.call("engine_light",-17.4)+linear_to_db(maxf(.0001,snd.hear(snd.focus,true)[0]))
	ok("from high up nature is no louder than the engines",water<=engine and near_far[1]<near_far[0],"%.1f against %.1f LUFS"%[water,engine])
	s.cam.size=size
	clear()

# a point of the map whose surroundings answer the question
func spot(want:Callable)->Vector2:
	snd.ear()
	for x in range(-90,91,5):
		for y in range(-90,91,5):
			if want.call(snd.land.look(Vector2(x,y),snd.right,snd.down,14.)): return Vector2(x,y)
	return Vector2.INF
func voice(name:String)->Dictionary:
	for v in snd.voices.list: if v.name==name: return v
	return {"goal":0.,"gain":0.}
func nature()->int: return snd.voices.count("water_loop")+snd.voices.count("forest_loop")+snd.voices.count("lava_loop")

func load_map(title:String):
	if world:
		world.queue_free()
		await process_frame
	map_name=title
	await stage()
	open("duel")
	snd=s.get_node("Sound")
	snd.set_process(false)
	s.controls.set_process(false)

# ---------- the ash country ----------
func ash():
	await load_map("vent")
	s.cam.size=14.
	var burning:=spot(func(near): return near.has("lava") and near.lava[0]>.4 and not near.has("water"))
	look(burning)
	clear()
	step(.6,4)
	ok("lava is heard over the glowing seams",burning!=Vector2.INF and snd.voices.count("lava_loop")==1,str(burning))
	var cold:=spot(func(near): return not near.has("lava") and not near.has("water"))
	look(cold)
	step(.16,30)
	ok("no lava in sight, no lava sound",cold!=Vector2.INF and snd.voices.count("lava_loop")==0,str(cold))
	ok("no wood sound on the ash",spot(func(near): return near.has("forest"))==Vector2.INF)
	# no volcano is built without a picture: one is told by hand
	snd.land.cone.append(cold)
	ok("the foot of a volcano is lava",snd.land.lava(cold)==1.)
	clear()
	await close()

# ---------- the price of 100 tanks (RTS_SOUND_PRICE=1) ----------
func price():
	for title in ["duel","vent"]:
		await load_map(title)
		var p=sim.field.settle(hq().at+hq().get_meta("front")*24.,3.)
		var list=[]
		for n in 100:
			var u=tank(n%2,GUNS[n%GUNS.size()],p+Vector2((n%10-4.5)*4.,(floori(n/10.)-4.5)*4.),"wasp" if n%2 else "viking")
			if u: list.append(u)
		look(p)
		clear()
		for u in list:
			u.m.v=Vector2(4,0)
			u.c.firing=true
		step(1./60.,30)
		var spent=[]
		for frame in 1800:
			for i in list.size():
				if list[i].body.turret_type=="vulcan" or (frame+i)%20==0: list[i].c.shots+=1
			var from=Time.get_ticks_usec()
			snd.step(1./60.)
			spent.append(Time.get_ticks_usec()-from)
		var sum=0.
		for q in spent: sum+=q
		var from=Time.get_ticks_usec()
		for i in 500: snd.watch_around()
		var around_ms:float=(Time.get_ticks_usec()-from)/500./1000.
		spent.sort()
		print("  PRICE %s, %d tanks: sound mean %.3f ms a frame, 95th %.3f; surroundings %.3f ms each, twice a second"%[title,list.size(),sum/spent.size()/1000.,spent[int(spent.size()*.95)]/1000.,around_ms])
		clear()
		await close()

# ---------- fog ----------
func fog():
	var senses=Senses.headless(sim)
	var far=Vector2(10,-10)
	var best=-1.
	for x in range(-60,61,12):
		for y in range(-60,61,12):
			var p=sim.field.settle(Vector2(x,y),2.)
			var d=INF
			for u in sim.units_of(0): d=minf(d,u.pos().distance_to(p))
			if d>best:
				best=d
				far=p
	var enemy=tank(1,"smoky",far)
	senses.eyes()
	senses.vision.refresh()
	look(enemy.pos())
	step()
	clear()
	enemy.c.shots+=1
	enemy.body.hp-=20.
	step()
	sim.fight.debris(sim.stage.place(enemy.pos()))
	ok("what the fog hides is silent",not sim.visible_to(0,enemy) and snd.heard.is_empty(),str(snd.heard))
	enemy.m.v=Vector2(5,0)
	step(.11,4)
	ok("no engine in the fog",snd.voices.count("engine_light")==0)
	enemy.m.v=Vector2.ZERO
	var scout=tank(0,"smoky",enemy.pos()+Vector2(6,0))
	senses.eyes()
	senses.vision.refresh()
	step()
	clear()
	enemy.c.shots+=1
	step()
	ok("seen by a scout, it is heard",sim.visible_to(0,enemy) and heard("shot_smoky"))
	for u in [enemy,scout]: sim.fight.damage(u.body,1e6,null)
	sim.parts.erase(senses)
	sim.sight=Callable()
	sim.explored=Callable()
	sim.vision=null
	sim.step(DT)
	await process_frame

# ---------- a real fight ----------
func fight():
	for u in sim.units_of(0)+sim.units_of(1): if u.combat(): sim.fight.damage(u.body,1e6,null)
	sim.step(DT)
	var p=sim.field.settle(home,3.)
	var a=tank(0,"smoky",p)
	var b=tank(1,"smoky",sim.field.settle(p+Vector2(9,0),2.))
	look(a.pos())
	clear()
	var seen={}
	run(20.,func(): return not a.alive or not b.alive,func(dt):
		snd.step(dt)
		for q in snd.heard: seen[q[0]]=true)
	ok("in a real fight shots and hits are heard",seen.has("shot_smoky") and seen.has("hit_armor"),str(seen.keys()))
	for u in [a,b]: if u.alive: sim.fight.damage(u.body,1e6,null)
	sim.step(DT)

# ---------- the price ----------
func cost():
	var p=sim.field.settle(home,3.)
	var list=[]
	for n in 40:
		var u=tank(n%2,GUNS[n%GUNS.size()],p+Vector2((n%8-4)*4.,(floori(n/8.)-2)*4.),"wasp" if n%2 else "viking")
		if u: list.append(u)
	look(p)
	clear()
	for u in list:
		u.m.v=Vector2(4,0)
		u.c.firing=true
	step(1./60.,30)
	var spent=[]
	for frame in 600:
		for i in list.size():
			var vulcan:bool=list[i].body.turret_type=="vulcan"
			if vulcan or (frame+i)%20==0: list[i].c.shots+=1
			if (frame+i)%20==0: list[i].body.hp-=5.
		var from=Time.get_ticks_usec()
		snd.step(1./60.)
		music_.step(1./60.)
		spent.append(Time.get_ticks_usec()-from)
	var sum=0.
	for q in spent: sum+=q
	spent.sort()
	var mean=sum/spent.size()/1000.
	print("  COST sound and music, %d tanks: mean %.3f ms, median %.3f, 95th %.3f, most voices %d"%[list.size(),mean,spent[spent.size()/2]/1000.,spent[int(spent.size()*.95)]/1000.,snd.voices.peak_busy])
	ok("price on 40 tanks no more than 0.3 ms a frame",mean<=.3,"%.3f ms"%mean)

func building_audio():
	# Test-only laboratory, as in tests/house_scene.gd. No more simulation steps.
	clear()
	purse().tier=3
	purse().plants+=8
	works.cfg=works.cfg.duplicate(true)
	works.build.cfg=works.cfg
	works.cfg.size.laboratory=[4.,6.4]
	works.cfg.hp.laboratory=900.
	var lab=works.raise_building(0,"laboratory",works.build.centre(cell("powerplant")),0.,0.)
	lab.progress=1.
	lab.body.set_build_progress(1.)
	look(lab.at)
	s.cam.size=14.
	step(.16,5)
	ok("idle laboratory is silent",snd.voices.count("lab_loop")==0)
	lab.body.set_working(true)
	step(.16,3)
	ok("laboratory working",snd.voices.count("lab_loop")==1)
	ok("and the headquarters hums quieter than it",float(Bank.event("hq_research").db)<float(Bank.event("lab_loop").db))
	lab.body.set_working(false)
	step(.16,5)
	ok("laboratory stops with its order",snd.voices.count("lab_loop")==0)
	var sep=put(0,"separator",cell("separator"))
	look(sep.at)
	sep.job.cycle=1.
	step(.16,3)
	ok("separator processing",snd.voices.count("separator_loop")==1)
	purse().reserve("outage",9999)
	step(.16,5)
	ok("separator stops without power",snd.voices.count("separator_loop")==0)
	purse().release("outage")
	sep.job.cycle=0.
	step(.16,3)
	ok("empty separator silent",snd.voices.count("separator_loop")==0)

# ---------- after the match ----------
func after():
	var player_count=root.find_children("*","AudioStreamPlayer",true,false).size()
	await close()
	await process_frame
	var left=root.find_children("*","AudioStreamPlayer",true,false)
	ok("after the match nothing is left playing",left.size()==int(Bank.cfg().voices.interface) and left.all(func(p): return p.get_parent().get_parent()==UiSound.node),"%d players before, %d after"%[player_count,left.size()])
	ok("the sound of the match is gone with it",not is_instance_valid(snd))

# ---------- the music (brief 88) ----------
func hurt_for(tank_body,seconds:float,a_look:float):
	var t:=0.
	while t<seconds:
		tank_body.hp-=a_look
		tune(.5)
		t+=.5
func tune(seconds:float):
	music_.finish_reading()        # the steps here run faster than the thread reads
	for i in int(seconds/.1+.5): music_.step(.1)
func deck(list:String)->Dictionary: return music_.decks[list]

func music():
	if not FileAccess.file_exists(Music.path_of(music_.files("calm")[0])):
		print("  the music is not in this copy: its checks are skipped")
		return
	var files:Array=music_.files("calm")+music_.files("battle")
	var short=files.filter(func(f): var t=Music.load_track(f); return t==null or t.get_length()<60.)
	ok("ten tracks, all read off the disk",files.size()==10 and short.is_empty(),str(short))
	var licence=FileAccess.get_file_as_string("res://assets/music/LICENSE.txt")
	var credits=PageCredits.lines()
	ok("the credits and the licence name every track",files.all(func(f): return credits.any(func(l): return l.contains("\""+f+"\"")) and licence.contains("\""+f+"\"")))
	for list in ["calm","battle"]:
		music_.bags[list]=[]            # from the start of a round, not from what is left of one
		music_.last[list]=""
		var n:int=music_.files(list).size()
		var picked=[]
		for i in n*12:
			var f:String=music_.bag(list)[0]
			music_.bags[list].pop_front()
			music_.last[list]=f
			picked.append(f)
		var twice=range(1,picked.size()).filter(func(i): return picked[i]==picked[i-1])
		var holes=range(12).filter(func(r): var part=picked.slice(r*n,(r+1)*n); return music_.files(list).any(func(f): return not f in part))
		ok(list+": never the same twice in a row, the whole list before it starts over",twice.is_empty() and holes.is_empty(),"%d picks"%picked.size())
		music_.bags[list]=[]
		music_.last[list]=""
	var firsts={}
	for i in 40:
		var other=Music.new()
		firsts[other.bag("calm")[0]]=true
		other.free()
	ok("the first track is drawn anew",firsts.size()>1,str(firsts.keys()))

	clear()
	music_.fight.forget()           # the price run above was a fight of its own
	# the tanks of the price run still stand about home: the first free spot away from them
	var put_down=func(team:int,from:Vector2):
		for i in 60:
			var u=tank(team,"smoky",from+Vector2(i%10*9.,i/10*9.),"titan")
			if u: return u
		return null
	var mine=put_down.call(0,home+Vector2(-30,30))
	var foe=put_down.call(1,home+Vector2(30,-30))
	mine.body.max_hp=1e5
	mine.body.hp=1e5
	foe.body.max_hp=1e5
	foe.body.hp=1e5
	tune(4.)
	ok("a quiet match plays a calm one",music_.mood=="calm" and deck("calm").p.playing and deck("calm").track in music_.files("calm"),deck("calm").track)
	mine.body.hp-=600.
	tune(3.)
	ok("one stray shot does not start a battle",music_.mood=="calm")
	tune(20.)
	var kept:String=deck("calm").track
	var place:float=deck("calm").at
	hurt_for(mine.body,8.,15.)
	ok("several seconds under fire start it",music_.mood=="battle")
	ok("the change takes 2 to 4 seconds",float(music_.cfg.fade_s)>=2. and float(music_.cfg.fade_s)<=4.)
	tune(float(music_.cfg.fade_s)+.5)
	ok("a battle track is on, the calm one holds its place",deck("battle").track in music_.files("battle") and deck("battle").p.playing and deck("calm").p.stream_paused and deck("calm").weight==0.,deck("battle").track)
	var still:float=deck("calm").at
	tune(9.)
	ok("still a battle a short while after the last hit",music_.mood=="battle")
	tune(12.)
	ok("calm again after 15 to 20 seconds of quiet",music_.mood=="calm")
	tune(4.)
	ok("and from the same place",deck("calm").track==kept and still>=place and deck("calm").at>still and deck("calm").at<still+20.,"%.1f s -> %.1f s"%[still,deck("calm").at])

	# giving counts as well as taking, but only what the player sees
	var crew=func(body): return sim.fight.crews.filter(func(c): return c.tank==body)[0]
	crew.call(foe.body).last_hit=crew.call(mine.body)
	var sight_was:Callable=sim.sight
	sim.sight=func(_team,_u): return false
	hurt_for(foe.body,10.,30.)
	ok("an enemy hidden by the fog cannot start the battle music",music_.mood=="calm")
	sim.sight=sight_was
	hurt_for(foe.body,8.,30.)
	ok("own guns on a seen enemy do",music_.mood=="battle")
	tune(22.)

	# silence between calm tracks, sometimes
	music_.cfg=music_.cfg.duplicate(true)
	music_.cfg.gap_chance=1.
	tune(1.)
	deck("calm").at=deck("calm").length-.05
	tune(.2)
	var wait:float=deck("calm").wait
	ok("sometimes 10 to 30 s of silence after a calm track",deck("calm").track=="" and wait>=9.8 and wait<=30.,"%.1f s"%wait)
	var before:int=music_.history.size()
	tune(wait+1.)
	ok("then the next one",music_.history.size()==before+1 and music_.history[-1][0]=="calm" and music_.history[-1][1]!=kept,str(music_.history[-1]))
	music_.cfg.gap_chance=0.
	deck("calm").at=deck("calm").length-.05
	tune(.5)
	ok("or straight on",deck("calm").track!="")

	Bank.volumes(1.,1.,0.)
	tune(1.)
	var players=[deck("calm").p,deck("battle").p]
	ok("the music slider at nought: nothing plays",players.all(func(p): return not p.playing or p.stream_paused) and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")))
	Bank.volumes(1.,1.,.5)
	tune(1.)
	ok("and back",deck("calm").p.playing and not deck("calm").p.stream_paused)
	var o=Options.new()
	o.put("music",0.)
	ok("the slider of the settings goes down to nought",o.music==0.)

	sim.winner=0
	tune(float(music_.cfg.out_s)+.5)
	ok("victory or defeat: the music dies away",music_.mood=="over" and music_.level==0. and deck("calm").p.stream_paused)
	sim.winner=-1
	music_.session=null
	tune(float(music_.cfg.out_s)+.5)
	ok("the menu and the hangar have a calm one",music_.mood=="calm" and deck("calm").p.playing and not deck("calm").p.stream_paused)
	clear()
