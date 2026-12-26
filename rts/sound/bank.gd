extends RefCounted
# What there is to play (sound.json and assets/sound) and the buses it goes through.
# The wav files are read as they are: nothing to import. The folder is made by assets/sound/make.py.
const FOLDER="res://assets/sound/"
# Where a voice stands between the ears: a bus each, a player of the engine has no pan of its own.
const PANS=["PanL2","PanL1","Effects","PanR1","PanR2"]
const SPREAD=[-.7,-.35,0.,.35,.7]
static var data:Dictionary={}
static var streams={}            # event -> [AudioStreamWAV]
static var ready_=false

static func cfg()->Dictionary:
	if data.is_empty(): data=JSON.parse_string(FileAccess.get_file_as_string("res://rts/sound/sound.json"))
	return data
static func event(name:String)->Dictionary: return cfg().events.get(name,{})

static func stream(file:String,loop:bool)->AudioStreamWAV:
	var path=ProjectSettings.globalize_path(FOLDER+file+".wav")
	if not FileAccess.file_exists(path):
		push_error("sound file missing: "+file)
		return null
	var s=AudioStreamWAV.load_from_file(path)
	if loop:
		s.loop_mode=AudioStreamWAV.LOOP_FORWARD
		s.loop_begin=0
		s.loop_end=int(s.data.size()/2)        # 16 bit, one channel
	return s

static func of(name:String)->Array:
	if not streams.has(name):
		var q=event(name)
		var list=[]
		for file in q.get("files",[name]):
			var s=stream(file,q.get("loop",false))
			if s: list.append(s)
		streams[name]=list
	return streams[name]

# Everything is read before the fight, not at the first shot.
static func warm():
	buses()
	for name in cfg().events: of(name)

static func buses():
	if ready_: return
	ready_=true
	# one limiter for everything: a big battle gets quieter instead of cracking
	var limiter=AudioEffectHardLimiter.new()
	limiter.ceiling_db=-1.
	AudioServer.add_bus_effect(0,limiter)
	add_bus("Effects","Master")
	add_bus("Interface","Master")
	add_bus("Music","Master")
	for i in PANS.size():
		if SPREAD[i]==0.: continue
		add_bus(PANS[i],"Effects")
		var pan=AudioEffectPanner.new()
		pan.pan=SPREAD[i]
		AudioServer.add_bus_effect(AudioServer.get_bus_index(PANS[i]),pan)
static func add_bus(name:String,into:String):
	if AudioServer.get_bus_index(name)>=0: return
	AudioServer.add_bus()
	var i=AudioServer.bus_count-1
	AudioServer.set_bus_name(i,name)
	AudioServer.set_bus_send(i,into)

static func pan_bus(pan:float)->String: return PANS[clampi(roundi((pan+1.)*2.),0,4)]

# The three sliders of the settings; the common volume stays on the master bus.
static func volumes(effects:float,interface:float,music:float=1.):
	buses()
	for q in [["Effects",effects],["Interface",interface],["Music",music]]:
		var i=AudioServer.get_bus_index(q[0])
		AudioServer.set_bus_volume_db(i,linear_to_db(maxf(.0001,q[1])))
		AudioServer.set_bus_mute(i,q[1]<=0.)
