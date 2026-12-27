extends Node
# A fixed number of players. When all are busy the important pushes the small out; equal shots of one instant are one voice.
# One-shots go through play(); loops are told anew every frame through loops() and fade out when nobody asks for them.
# The clock is its own (tick), so a check may run it faster than the ears.
const Bank=preload("res://rts/sound/bank.gd")
const LOOP_YIELDS=7       # the weight from which a one-shot may take the player of a loop
var list=[]               # a voice: {p, name, prio, born, ends, loop, key, gain, goal, db, bus}
var clock=0.
var rng=RandomNumberGenerator.new()
var last={}               # event -> [second, voice] of its latest start
var played={}             # event -> how many times it really started
var peak_busy=0
var active=0              # voices taken now
var dropped=0

func _init(count:=28):
	rng.seed=79
	for i in count:
		var p=AudioStreamPlayer.new()
		add_child(p)
		list.append({"p":p,"name":"","prio":0,"born":0.,"ends":0.,"loop":false,"key":null,"gain":0.,"goal":0.,"db":0.,"bus":""})

func busy()->Array: return list.filter(func(v): return v.name!="")
func count(name:String)->int:
	var n=0
	for v in list: if v.name==name: n+=1
	return n

func free_voice(v):
	if v.name!="": active-=1
	v.p.stop()
	v.name=""
	v.key=null
	v.loop=false

# A place for a voice of this weight: a silent player, else the least important and quietest of the busy ones.
# A loop gives way only to the great ones: cut off by every shot it would start over and over.
func room(prio:int,gain:float):
	var victim=null
	for v in list:
		if v.name=="": return v
		if v.prio>prio or (v.loop and prio<LOOP_YIELDS) or (v.prio==prio and v.gain>gain): continue
		if victim==null or v.prio<victim.prio or (v.prio==victim.prio and v.gain<victim.gain): victim=v
	if victim: free_voice(victim)      # the engine fades the old sound out by itself: no click
	return victim

func start(v,name:String,q:Dictionary,stream:AudioStreamWAV,gain:float,pan:float,pitch:float,from:=0.):
	if v.name=="": active+=1
	peak_busy=maxi(peak_busy,active)
	v.name=name
	v.prio=int(q.prio)
	v.born=clock
	v.gain=gain
	v.db=float(q.db)
	v.bus="Interface" if q.get("interface",false) else Bank.pan_bus(pan)
	v.p.stream=stream
	v.p.bus=v.bus
	v.p.pitch_scale=pitch
	v.p.volume_db=v.db+linear_to_db(maxf(.0001,gain))
	v.p.stream_paused=false
	v.p.play(from)
	played[name]=played.get(name,0)+1

# Was this event started a moment ago? Then another one is the same voice and need not be worked out.
func just(name:String)->bool:
	var same=last.get(name)
	return same!=null and clock-same[0]<float(Bank.event(name).get("merge_ms",0))*.001

# gain 0..1 from the distance. Returns whether anything is heard of it.
func play(name:String,gain:=1.,pan:=0.,variant:=-1)->bool:
	var q=Bank.event(name)
	if q.is_empty() or gain<=.02: return false
	var all=Bank.of(name)
	if all.is_empty(): return false
	var same=last.get(name)
	if same and clock-same[0]<float(q.get("merge_ms",0))*.001:
		var v=same[1]
		if v.name==name and gain>v.gain:
			v.gain=gain
			v.p.volume_db=v.db+linear_to_db(gain)
		return true
	var most=int(q.get("max",4))
	var v
	if count(name)>=most:
		# the oldest or quietest of the same kind gives way
		for o in list:
			if o.name==name and (v==null or o.born<v.born): v=o
		if v.gain>gain*1.5:
			dropped+=1
			return false
		free_voice(v)
	else: v=room(int(q.prio),gain)
	if v==null:
		dropped+=1
		return false
	var spread=float(q.get("pitch",0.))
	var pitch=rng.randf_range(1.-spread,1.+spread)
	var stream=all[variant if variant>=0 else rng.randi()%all.size()]
	start(v,name,q,stream,gain,pan,pitch)
	v.ends=clock+stream.get_length()/pitch
	last[name]=[clock,v]
	return true

# want: key -> [event, gain, pan]. Loops not in it fade out; of one event only the loudest `max` sound.
func loops(want:Dictionary,_dt:float):
	var allowed={}
	var by={}
	# who sounds already keeps the place against an equal: else two loops would take turns and start over each time
	var sounding={}
	for v in list: if v.loop: sounding[v.key]=true
	for key in want:
		var w=want[key]
		if w[1]>.02: by.get_or_add(w[0],[]).append(key)
	for name in by:
		var keys:Array=by[name]
		var most=int(Bank.event(name).get("max",1))
		if keys.size()>most:
			var weight={}
			for key in keys: weight[key]=want[key][1]*(1.3 if sounding.has(key) else 1.)
			keys.sort_custom(func(a,b): return weight[a]>weight[b])
			keys.resize(most)
		for key in keys: allowed[key]=want[key]
	var going={}
	for v in list:
		if not v.loop: continue
		var w=allowed.get(v.key)
		if w and w[0]==v.name:
			going[v.key]=true
			v.goal=w[1]
			var bus=Bank.pan_bus(w[2])
			if bus!=v.bus:
				v.bus=bus
				v.p.bus=bus
		else: v.goal=0.
	for key in allowed:
		if going.has(key): continue
		var w=allowed[key]
		var q=Bank.event(w[0])
		var all=Bank.of(w[0])
		if all.is_empty(): continue
		var v=room(int(q.prio),w[1])
		if v==null: continue
		v.loop=true
		v.key=key
		v.goal=w[1]
		# from a random place: equal loops side by side must not sound as one
		start(v,w[0],q,all[0],0.,w[2],1.,0. if w[0]=="isida_loop" else rng.randf()*all[0].get_length()*.9)
		v.p.volume_db=-80.

# Follow 95% of a level change in 150 ms, including frames between scans; an event with "fade_s" takes that long instead.
func smooth(dt:float):
	var weight:=1.-exp(-20.*dt)
	for v in list:
		if not v.loop: continue
		if v.gain==v.goal and v.goal>0.: continue
		var fade:=float(Bank.event(v.name).get("fade_s",0.))
		v.gain=lerpf(v.gain,v.goal,weight if fade<=0. else 1.-exp(-3.*dt/fade))
		if absf(v.goal-v.gain)<.001: v.gain=v.goal
		if v.gain<=.001 and v.goal<=0.:
			free_voice(v)
			continue
		v.p.volume_db=v.db+linear_to_db(maxf(.0001,v.gain))

func tick(dt:float):
	clock+=dt
	for v in list:
		if v.name!="" and not v.loop and clock>=v.ends: free_voice(v)

func pause(on:bool):
	for v in list:
		if v.name!="" and v.p.stream_paused!=on: v.p.stream_paused=on

func stop_all():
	for v in list: free_voice(v)
