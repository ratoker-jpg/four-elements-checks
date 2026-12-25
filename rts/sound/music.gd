extends Node
# The music: a calm list and a battle list (sound.json "music"), one crossfading into the other. A child of the app
# shell, so it goes on over the menu, the hangar and the matches. Kevin MacLeod, CC BY 4.0: assets/music/LICENSE.txt,
# the credits page lists every track.
#   menu, hangar, loading, a quiet match    calm
#   the player's side really fights         battle, back to calm after a while of quiet
#   victory, defeat                         the music dies away
# Each list is shuffled and played through before it starts over; a list that was cut off goes on from the same place.
# A track is read off the disk on a thread of its own before it is due and decoded as it plays.
const Bank=preload("res://rts/sound/bank.gd")
const FOLDER="res://assets/music/"
const SILENT=-80.

var shell                     # the app; a film or a check gives `session` by hand instead
var session
var cfg:Dictionary
var rng:=RandomNumberGenerator.new()
var decks={}                  # list -> {p, track, at, length, weight, wait}
var bags={"calm":[],"battle":[]}      # what is left of the shuffled list
var last={"calm":"","battle":""}
var streams={}                # file -> AudioStreamMP3
var reading={}                # file -> [task of the thread pool, the box its track is put into]
var mood:="calm"              # "calm", "battle", "over"
var fight:=Fight.new()
var watched=0                 # id of the match the ear for fights belongs to
var level:=1.                 # down to 0 after a victory or a defeat
var duck:=1.                  # down under a big battle
var history=[]                # for checks: [list, file] of every track begun

# Is the player's side really fighting: damage it takes or gives, over several seconds, not one stray shot.
class Fight:
	const EVERY=.5
	var cfg:Dictionary
	var on:=false
	var time:=0.
	var owed:=0.
	var last_hurt:=-1e9
	var hits=[]               # [second, damage]
	var health={}             # unit id -> how much it had at the last look

	func forget():
		on=false
		hits.clear()
		health.clear()
		last_hurt=-1e9

	func step(sim,dt:float):
		time+=dt
		owed+=dt
		if owed<EVERY: return
		owed=0.
		var sum:=hurt(sim)
		if sum>.5:
			hits.append([time,sum])
			last_hurt=time
		while not hits.is_empty() and time-hits[0][0]>float(cfg.window_s): hits.pop_front()
		if not on:
			var seconds={}
			var total:=0.
			for h in hits:
				seconds[int(h[0])]=true
				total+=h[1]
			on=seconds.size()>=int(cfg.need_seconds) and total>=float(cfg.need_damage)
		elif time-last_hurt>=float(cfg.hold_s):
			on=false
			hits.clear()

	# Health lost since the last look: everything of the player, and of the enemy only what the player sees and did.
	# What the fog hides never counts, so the music cannot tell that somebody is there.
	func hurt(sim)->float:
		var me:int=sim.player
		var sum:=0.
		var mine=[]
		for u in sim.units.values():
			if u.team==me and u.combat(): mine.append(u.body.position)
		var now={}
		var foes=[]               # enemy units that lost health: [unit, how much]
		for u in sim.units.values():
			var has:float=u.body.hp if u.combat() else u.hp_left
			now[u.id]=has
			var lost:float=float(health.get(u.id,has))-has
			if lost<=.5: continue
			if u.team==me: sum+=lost
			elif sim.hostile(me,u.team) and sim.visible_to(me,u): foes.append([u,lost])
		health=now
		if foes.is_empty(): return sum
		var by={}                 # body of a tank -> whose shot hit it last
		for c in sim.fight.crews:
			if c.last_hit and is_instance_valid(c.last_hit.tank): by[c.tank]=c.last_hit.tank
		var near:=float(cfg.near_m)
		for q in foes:
			var u=q[0]
			var mine_did:=false
			if u.combat():
				var source=sim.unit_of(by.get(u.body))
				mine_did=source!=null and source.team==me
			else:
				var p:Vector2=u.at if u.building() else u.pos()
				mine_did=mine.any(func(v): return Vector2(v.x,v.z).distance_to(p)<near)
			if mine_did: sum+=q[1]
		return sum

func _init():
	name="Music"
	process_mode=Node.PROCESS_MODE_ALWAYS
	cfg=Bank.cfg().music
	fight.cfg=cfg.fight
	rng.randomize()
	Bank.buses()
	for list in bags:
		var p=AudioStreamPlayer.new()
		p.bus="Music"
		p.volume_db=SILENT
		add_child(p)
		decks[list]={"p":p,"track":"","at":0.,"length":0.,"weight":0.,"wait":0.}

# The first track of each list is read at once: not in _init, a thread of a node that never enters the tree is
# waited for by nobody.
func _ready():
	ahead("calm")
	ahead("battle")

func _exit_tree():
	for file in reading.keys(): take(file)

# ---------- the lists ----------
func files(list:String)->Array: return cfg[list].map(func(q): return q.file)
func gain(file:String)->float:
	for list in bags:
		for q in cfg[list]: if q.file==file: return float(q.db)
	return 0.

# The shuffled rest of a list; a fresh one never begins with what has just been heard.
func bag(list:String)->Array:
	if bags[list].is_empty():
		var all=files(list)
		for i in range(all.size()-1,0,-1):
			var j=rng.randi_range(0,i)
			var t=all[i]
			all[i]=all[j]
			all[j]=t
		if all.size()>1 and all[0]==last[list]:
			all[0]=all[1]
			all[1]=last[list]
		bags[list]=all
	return bags[list]

# ---------- reading ----------
static func path_of(file:String)->String: return ProjectSettings.globalize_path(FOLDER+file+".mp3")
static func load_track(file:String)->AudioStreamMP3: return AudioStreamMP3.load_from_file(path_of(file))
# The next track of a list is read before it is wanted.
func ahead(list:String):
	var file:String=bag(list)[0]
	# a copy of the game without the music is silent, not broken (the checks on GitHub get one)
	if streams.has(file) or reading.has(file) or not FileAccess.file_exists(path_of(file)): return
	var box=[null]
	reading[file]=[WorkerThreadPool.add_task(func(): box[0]=load_track(file)),box]
func take(file:String):
	WorkerThreadPool.wait_for_task_completion(reading[file][0])
	if reading[file][1][0]: streams[file]=reading[file][1][0]
	reading.erase(file)
func collect():
	for file in reading.keys(): if WorkerThreadPool.is_task_completed(reading[file][0]): take(file)
# For checks and films, which do not wait: what comes next in both lists is there when this returns.
func finish_reading():
	for list in bags: ahead(list)
	for file in reading.keys(): take(file)

# Only what plays now and what comes next is kept in memory.
func drop_old():
	var keep={}
	for list in bags:
		keep[decks[list].track]=true
		if not bags[list].is_empty(): keep[bags[list][0]]=true
	for file in streams.keys(): if not keep.has(file): streams.erase(file)

func begin(list:String)->bool:
	var file:String=bag(list)[0]
	if not streams.has(file):
		ahead(list)
		return false
	var d=decks[list]
	bags[list].pop_front()
	last[list]=file
	d.track=file
	d.at=0.
	d.length=streams[file].get_length()
	d.p.stream=streams[file]
	d.p.stream_paused=false
	d.p.volume_db=SILENT
	d.p.play()
	history.append([list,file])
	ahead(list)
	drop_old()
	return true

# ---------- what is going on ----------
func scene()->Array:
	if shell: return [shell.session,shell.screens.page]
	return [session,""]

func decide(dt:float):
	var q=scene()
	var s=q[0]
	if s==null or not is_instance_valid(s) or s.sim==null:
		fight.forget()
		watched=0
		mood="calm"
		return
	if q[1]=="result" or s.sim.winner>=0:
		fight.forget()
		mood="over"
		return
	if s.get_instance_id()!=watched:
		watched=s.get_instance_id()
		fight.forget()
	if not s.sim.paused and not s.controls.paused: fight.step(s.sim,dt)
	mood="battle" if fight.on else "calm"

# ---------- every frame ----------
func _process(dt): step(dt)

func off()->bool: return AudioServer.is_bus_mute(AudioServer.get_bus_index("Music"))

func step(dt:float):
	collect()
	decide(dt)
	if off():
		for d in decks.values(): if d.p.playing and not d.p.stream_paused: d.p.stream_paused=true
		return
	level=move_toward(level,0. if mood=="over" else 1.,dt/float(cfg.out_s))
	crowd(dt)
	for list in decks: run(list,dt)

# The music steps back while many things bang at once.
func crowd(dt:float):
	var q=scene()
	var busy:=0
	if q[0] and is_instance_valid(q[0]) and q[0].has_node("Sound"): busy=q[0].get_node("Sound").voices.active
	var d:Dictionary=cfg.duck
	var target:=lerpf(1.,float(d.to),clampf((busy-float(d.from))/(float(d.full)-float(d.from)),0.,1.))
	duck=lerpf(duck,target,1.-exp(-3.*dt))

func run(list:String,dt:float):
	var d=decks[list]
	var wanted:=mood==list
	# after a victory or a defeat the list that was playing fades with `level`
	if mood!="over": d.weight=move_toward(d.weight,1. if wanted else 0.,dt/float(cfg.fade_s))
	if d.weight<=0. or level<=0.:
		if d.p.playing and not d.p.stream_paused: d.p.stream_paused=true      # keeps the place
		return
	if d.track=="":
		if not wanted: return
		if d.wait>0.:
			d.wait-=dt
			return
		if not begin(list): return
	elif d.p.stream_paused: d.p.stream_paused=false
	d.at+=dt
	# equal power: the sum of the two lists does not sag in the middle of the change
	d.p.volume_db=float(cfg.db)+gain(d.track)+linear_to_db(maxf(.0001,sin(d.weight*PI*.5)*level*duck))
	if d.at>=d.length-.05 or (d.at>1. and not d.p.playing and not d.p.stream_paused):
		d.p.stop()
		d.track=""
		# sometimes a while of silence before the next calm one; a battle goes straight on
		if list=="calm" and rng.randf()<float(cfg.gap_chance): d.wait=rng.randf_range(float(cfg.gap_s[0]),float(cfg.gap_s[1]))
