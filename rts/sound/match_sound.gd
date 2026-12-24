extends Node
# The sound of one running match. It listens to the signals of the match and looks at the machines each frame;
# the game itself is not touched. A child of the session: it goes, and every voice with it, when the match goes.
# Only what the player sees on the screen or just beside it is heard; what the fog hides is silent.
const Bank=preload("res://rts/sound/bank.gd")
const Voices=preload("res://rts/sound/voices.gd")
const UiSound=preload("res://rts/sound/ui_sound.gd")
const STREAMS={"flamethrower":"flame","freeze":"freeze","isida":"isida"}
const LIGHT=["wasp","hornet","hunter"]
const LOOK_EVERY=.06          # seconds between two looks at the guns: a shot is at most this late, too little to notice
const SLOW=.15                # and at the workers, buildings and engines
const EAR_EVERY=3             # looks: how long a sounding gun keeps its place in the ears before it is asked anew
var session
var sim
var cam
var me=0
var voices
var rules:Dictionary
class Watch:                   # what a tank did at the last look
	var shots:=0
	var hp:=0.
	var charge:=false
	var hold:=0.
	var spin:=false
	var on:=false
	var stream:=""             # "flame", "freeze", "isida" for a stream gun
	var gun:=""
	var seen:=0
	var ear:Array=[]           # [gain, pan] of its loop
	var ear_till:=0
var crews={}                  # crew -> Watch
var looks_=0
var hit_damage:=3.
var stream_hold:=.35
var things={}                 # unit id -> the same for a worker or a building
var drones=[]
var guns={}                   # key -> [event, gain, pan]: loops of the guns, anew each frame
var works_={}                 # loops of the base and the machines, anew every SLOW
var around={}                 # loops of the surroundings, anew twice a second
var wait=0.
var far_wait=0.
var attacked=-1e9
var time=0.
var heard=[]                  # for checks: the latest [event, point]
var cost_usec=0               # of the last frame
var owed=0.
# the ear, taken from the camera once a look: asking it for every sound is dear
var focus:=Vector2.ZERO
var right:=Vector2.RIGHT
var down:=Vector2.DOWN
var half:=Vector2(30,17)
var tilt:=1.
var margin:=10.
var rim_:=.35
var zoom_:=1.
var battle_near:float
var battle_power:float
var battle_floor:float
var work_near:float
var work_power:float
var work_floor:float
var work:Dictionary
var duck_until:=-1.
const WORK_SHOTS=["dump","build_done","factory_out"]

static func attach(to_session):
	var n=load("res://rts/sound/match_sound.gd").new()
	to_session.add_child(n)
	n.start(to_session)

func start(the_session):
	name="Sound"
	session=the_session
	sim=session.sim
	cam=session.cam
	me=sim.player
	rules=Bank.cfg().hearing
	work=Bank.cfg().work
	var combat:Dictionary=Bank.cfg().combat
	battle_near=combat.near_m
	battle_power=combat.falloff
	battle_floor=combat.floor
	work_near=work.near_m
	work_power=work.falloff
	work_floor=work.floor
	hit_damage=rules.hit_damage
	stream_hold=rules.stream_hold
	Bank.warm()
	voices=Voices.new(int(Bank.cfg().voices.match))
	add_child(voices)
	process_priority=60
	sim.died.connect(on_died)
	sim.unit_added.connect(on_added)
	sim.unit_gone.connect(on_gone)
	sim.alarm.connect(on_alarm)
	sim.fight.landed.connect(on_landed)
	sim.works.built.connect(on_built)
	sim.woods.changed.connect(on_tree)
	session.controls.note.connect(on_note)
	ear()

# ---------- hearing ----------
func ear():
	focus=Vector2(cam.focus.x,cam.focus.z)
	right=cam.right()
	down=cam.down()
	tilt=sin(deg_to_rad(-cam.stage.PITCH))
	var screen:Vector2=cam.screen()
	var aspect:float=screen.x/screen.y if screen.x>=320. else 16./9.
	half=Vector2(cam.size*.5*aspect,cam.size*.5)
	margin=rules.margin_m
	rim_=rules.rim
	zoom_=clampf(sqrt(float(rules.mid_size)/cam.size),rules.zoom_low,rules.zoom_high)

# How loud and on which side a point of the ground is: [gain 0..1, pan -1..1]; empty when out of earshot.
func hear(p:Vector2,working:=false)->Array:
	var d:=p-focus
	var across:=d.dot(right)
	var below:=d.dot(down)*tilt
	var x:=absf(across)-half.x
	var y:=absf(below)-half.y
	var out:=0.
	if x>0. or y>0.:
		out=Vector2(maxf(0.,x),maxf(0.,y)).length()
		if out>=margin: return []
	var edge:=minf(1.,maxf(absf(across)/half.x,absf(below)/half.y))
	var distance:=sqrt(d.length_squared()+4.*half.y*half.y)
	var level:float
	if working: level=maxf(work_floor,pow(work_near/distance,work_power))
	else: level=maxf(battle_floor,pow(battle_near/distance,battle_power))
	var gain:=(1.-rim_*edge*edge)*(1.-out/margin)*level
	if working and time<duck_until: gain*=float(work.duck)
	return [minf(1.,gain),clampf(across/half.x,-1.,1.)]

# The ground itself: a hit, a falling tree, water. Heard only where the player's side looks now.
func lit(p:Vector2)->bool: return sim.vision==null or sim.vision.sees(me,p)

func at(event:String,p:Vector2,quiet:=1.)->bool:
	var working:=event in WORK_SHOTS
	if working: ear()
	var h=hear(p,working)
	if h.is_empty(): return false
	if not voices.play(event,h[0]*quiet,h[1]): return false
	note_heard(event,p)
	return true
func note_heard(event:String,p:Vector2):
	if event.begins_with("shot_") or event.begins_with("boom_") or event.begins_with("hit_"):
		duck_until=time+float(work.hold_s)
	heard.append([event,p])
	if heard.size()>64: heard.pop_front()

func flat(v:Vector3)->Vector2: return Vector2(v.x,v.z)

# ---------- signals ----------
func on_died(tank):
	var u=sim.unit_of(tank)
	if u==null or sim.visible_to(me,u): at("boom_tank",flat(tank.position))

func on_added(u):
	# tanks at the start of a match are simply there; later they come out of a gate
	if u.kind=="tank" and sim.clock>1. and sim.visible_to(me,u): at("factory_out",flat(u.body.position))

func on_gone(u):
	things.erase(u.id)
	if u.kind=="tank": return
	if u.building():
		if not sim.visible_to(me,u): return
		if u.hp_left>.001: at("demolish",u.at)
		elif u.kind=="hq": at("boom_hq",u.at)
		else: at("boom_building",u.at)
	elif u.hp_left<=.001 and sim.visible_to(me,u): at("boom_small",u.pos())

func on_built(u):
	if sim.visible_to(me,u): at("build_done",u.at)

func on_tree(p:Vector2,_r:float,stands:bool):
	if not stands and lit(p): at("tree_fall",p)

func on_landed(v:Vector3):
	var p=flat(v)
	if not lit(p): return
	var map=sim.stage.map
	# a bouncing shell rings off the wall
	if sim.fight.shots.any(func(q): return q.c.tank.turret_type=="ricochet" and q.p.distance_squared_to(v)<4.): at("ping",p)
	else: at("splash" if map.surface_at(p) in ["water","ford"] else "hit_ground",p)

func on_alarm(team:int,point:Vector2,_text:String):
	if team!=me or time-attacked<float(rules.attack_every_s): return
	attacked=time
	UiSound.play("alarm")
	note_heard("alarm",point)

# A refusal of an order. What merely confirms something is silent.
func on_note(text:String):
	if text=="": return
	for part in Bank.cfg().quiet_notes: if part in text: return
	UiSound.play("ui_refuse")
	note_heard("ui_refuse",Vector2.ZERO)

# ---------- the guns, about fifteen times a second ----------
var blows=[]              # [when, where, which]
func clang(p:Vector2,variant:int):
	var h=hear(p)
	if h and voices.play("hit_armor",h[0],h[1],variant): note_heard("hit_armor",p)
func watch_guns(dt:float):
	for i in range(blows.size()-1,-1,-1):
		if blows[i][0]>time: continue
		clang(blows[i][1],blows[i][2])
		blows.remove_at(i)
	guns.clear()
	looks_+=1
	var all:Array=sim.fight.crews
	for c in all:
		var t=c.tank
		if not t.alive: continue
		var w:Watch=crews.get(c)
		if w==null:
			w=Watch.new()
			w.shots=c.shots
			w.hp=t.hp
			w.gun=t.turret_type
			w.stream=STREAMS.get(w.gun,"")
			w.seen=looks_
			crews[c]=w
			continue
		w.seen=looks_
		var shots:int=c.shots
		var fired:=shots!=w.shots
		w.shots=shots
		var hp:float=t.hp
		var taken:=w.hp-hp
		w.hp=hp
		if taken>hit_damage and not voices.just("hit_armor"):
			var u=sim.unit_of(t)
			if u==null or sim.visible_to(me,u):
				var source=c.last_hit
				var kind=source.tank.turret_type if source and is_instance_valid(source.tank) else ""
				# Twins already includes its impact. Streams cause continuous damage.
				if kind!="twins" and not STREAMS.has(kind):
					var variant={"thunder":1,"ricochet":2}.get(kind,0)
					# the harm is reckoned with the shot, the blow is heard when the shell is there
					var wait:float=sim.fight.fly_time(source.tank,source.m.p.distance_to(c.m.p)) if source and is_instance_valid(source.tank) else 0.
					if wait>LOOK_EVERY: blows.append([time+wait,c.m.p,variant])
					else: clang(c.m.p,variant)
		if w.stream!="":
			w.hold=stream_hold if c.firing else w.hold-dt
			var on:=w.hold>0.
			if on or w.on: own_loop(c,w,on)
		elif w.gun=="vulcan":
			var spin:bool=t.spin>.02
			if spin and not w.spin: shot(c,"vulcan_start")
			w.spin=spin
			w.hold=.15 if fired else w.hold-dt
			var on:=w.hold>0.
			if on:
				var h=placed(c,w)
				if h: guns[c]=["vulcan_loop",h[0],h[1]]
			elif w.on: shot(c,"vulcan_end")
			w.on=on
		else:
			if w.gun=="railgun":
				# Wait out the extra delay of slower gun levels. The attack itself follows c.shots.
				var charging:bool=t.charge>=0. and t.charge<=1.015
				if charging and not w.charge: shot(c,"rail_charge")
				w.charge=charging
			if fired: shot(c,"shot_"+w.gun)

# The fallen are forgotten now and then.
func forget():
	for c in crews.keys():
		if crews[c].seen!=looks_: crews.erase(c)

# What the player hears of this tank now: [gain, pan], empty when nothing.
func audible(c)->Array:
	var h=hear(c.m.p)
	if h.is_empty(): return h
	var u=sim.unit_of(c.tank)
	return h if u==null or sim.visible_to(me,u) else []
func shot(c,event:String):
	if voices.just(event): return
	var h=audible(c)
	if h and voices.play(event,h[0],h[1]): note_heard(event,c.m.p)

func placed(c,w:Watch)->Array:
	if looks_>=w.ear_till or not w.on:
		w.ear=audible(c)
		w.ear_till=looks_+EAR_EVERY
	return w.ear

func own_loop(c,w:Watch,on:bool):
	var h:=placed(c,w) if on else audible(c)
	if h:
		if on and not w.on: shot(c,w.stream+"_start")
		if on: guns[c]=[w.stream+"_loop",h[0],h[1]]
		elif w.on: shot(c,w.stream+"_end")
	w.on=on

# ---------- the base and the machines, ten times a second ----------
func watch_works():
	works_.clear()
	var engines={}
	for u in sim.units.values():
		if u.combat():
			engine(engines,u,"engine_light" if u.body.hull_type in LIGHT else "engine_heavy")
			continue
		var w=things.get(u.id)
		if w==null:
			things[u.id]={"hp":u.hp_left,"progress":u.progress,"state":""}
			continue
		if u.hp_left<w.hp-.5 and sim.fight.coming.get(u.id,0.)>sim.fight.clock: continue      # still in the air
		if u.hp_left<w.hp-.5 and sim.visible_to(me,u): at("hit_building" if u.building() else "hit_armor",u.at if u.building() else u.pos())
		w.hp=u.hp_left
		if u.building():
			if u.progress<1. and u.progress>w.progress+1e-6: place_loop(u,u.at,"print_loop")
			w.progress=u.progress
			if u.progress>=1. and u.kind in ["hq","laboratory","separator"] and not sim.out(u.team) and not sim.purses[u.team].deficit():
				if u.kind=="separator" and u.job.cycle>0.:
					place_loop(u,u.at,"separator_loop")
				elif u.kind=="laboratory" and u.body.working and u.body.powered:
					place_loop(u,u.at,"lab_loop")
				# the headquarters grows a tier: the same hum, quieter
				elif u.kind=="hq" and sim.works.research[u.team]!=null:
					place_loop(u,u.at,"hq_research")
			continue
		if u.kind in ["builder","harvester"]: engine(engines,u,u.kind+"_move")
		if u.kind=="harvester":
			var state:String=u.job.get("state","")
			if state=="dig": place_loop(u,u.pos(),"dig_loop")
			elif state=="dump" and w.state!="dump" and sim.visible_to(me,u): at("dump",u.pos())
			w.state=state
	for name in engines:
		var sum:float=engines[name][0]
		if sum>0.: works_[name]=[name,engines[name][2],engines[name][1]/sum]
	var now=[]
	for d in sim.drones.list:
		now.append(d)
		if d.mending: place_loop(d,d.at,"weld_loop")
	for d in drones:
		if not d in sim.drones.list and d.hp_left<=.001 and sim.visible_to(me,d): at("boom_small",d.at,.7)
	drones=now

# One hum for all that drive near by, not a voice each.
func engine(engines:Dictionary,u,name:String):
	if u.m==null: return
	var fast:float=u.m.v.length()
	if fast<float(rules.move_speed): return
	var h=hear(u.pos(),true)
	if h.is_empty() or not sim.visible_to(me,u): return
	var g:float=h[0]*minf(1.,.4+fast*.08)
	merge_motor(engines,name,g,h[1])

func merge_motor(engines:Dictionary,name:String,g:float,pan:float):
	# A single source at the weighted centre, as loud as the closest motor.
	var group=engines.get(name)
	if group==null:
		engines[name]=[g,g*pan,g]
		return
	group[2]=maxf(group[2],g)
	group[0]+=g
	group[1]+=pan*g

func place_loop(who,p:Vector2,event:String):
	var h=hear(p,true)
	if h.is_empty() or not sim.visible_to(me,who): return
	works_[who]=[event,h[0],h[1]]

# ---------- surroundings, twice a second ----------
func watch_around():
	var map=sim.stage.map
	var wet:=0.
	var side:=0.
	for x in range(-3,4):
		for y in range(-2,3):
			var p:Vector2=focus+right*(x*cam.size*.27)+down*(y*cam.size*.3)
			if map.surface_at(p) in ["water","ford"] and (sim.explored.is_null() or sim.explored.call(me,p)):
				wet+=1.
				side+=x/3.
	var light:float=lerpf(float(rules.night),1.,clampf(sim.daylight,0.,1.))
	around={"wind":["wind_loop",light,0.]}
	if wet>0.: around["water"]=["water_loop",clampf(sqrt(wet/12.),0.,1.)*light*zoom_,clampf(side/wet,-.6,.6)]

# ---------- every frame ----------
func _process(dt): step(dt)

func step(dt:float):
	if not is_instance_valid(sim) or sim.is_queued_for_deletion():
		voices.stop_all()
		set_process(false)
		return
	var from:=Time.get_ticks_usec()
	var paused:bool=session.controls.paused
	owed+=dt
	cost_usec=0
	if paused:
		voices.pause(true)
		owed=0.
		return
	voices.smooth(dt)
	if owed<LOOK_EVERY-.001: return
	dt=owed
	owed=0.
	voices.pause(false)
	var old_size:=half.y
	ear()
	time+=dt
	voices.tick(dt)
	var want={}
	if not sim.paused and sim.winner<0:
		watch_guns(dt)
		if not guns.is_empty(): duck_until=time+float(work.hold_s)
		wait-=dt
		if wait<=0. or absf(old_size-half.y)>.01:
			wait=SLOW
			watch_works()
		want.merge(guns)
		want.merge(works_)
	far_wait-=dt
	if far_wait<=0.:
		far_wait=.5
		watch_around()
		forget()
	want.merge(around)
	voices.loops(want,dt)
	cost_usec=Time.get_ticks_usec()-from
