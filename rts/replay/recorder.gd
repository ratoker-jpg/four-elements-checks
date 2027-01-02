extends RefCounted
# Writes the picture of a match as it goes (brief 413): where everything stands, who fired, what fell, the money. A "part" of
# the match (step(dt)). IT ONLY READS: no dice, no orders, nothing of the rules is touched, so a match with and without it is
# the same to the last shot. RTS_REPLAY=path switches it on for checks and bot series; the game does it for the owner.
const Tape=preload("res://rts/replay/tape.gd")
const Rules=preload("res://rts/rules.gd")
const PIECE_FRAMES=150               # half a minute
const GATE_ID=2000000                # a tank still in the hall of a factory: this plus the factory
const DRONE_ID=1000000
const PHASES=["idle","assemble","make","open"]
const STATES=["","to site","turn","back","build","leave","dig","dump"]
const STREAMS=["flamethrower","freeze","isida"]

var sim
var file:FileAccess
var path=""
var done=false
var frame=-1                         # the last look written
var due=0.
var piece_from=0
var moves:=PackedByteArray()         # the machines, frame by frame
var ends:=PackedInt32Array()         # where each frame of the piece ends in `moves`
var times:=PackedInt32Array()        # and the moment of it, milliseconds of the match
var events:=[]
var money:=[]                        # once a second
var was={}                           # id -> numbers of the last look
var known={}                         # id -> how it was announced
var houses={}                        # id -> the last state of a building told
var shots={}                         # id -> [shots, charging, turret cool]
var gates={}                         # factory id -> tank node in the hall
var trees:=PackedByteArray()
var ore=[]
var bushes={}
var tiers=[]                         # [team, tier, second]
var made=[]                          # team -> tanks that ever stood
var second=0.
# ---------- since brief 424: who did what, in numbers ----------
const DETAIL=2                       # said in the head: these events are there
var ids={}                           # instance of a tank -> its id, the dead ones too: their fire burns on
var dealt={}                         # id -> harm done to the foe so far
var dealt_told={}
var bank_told={}                     # team -> minerals earned, as last told
var work_told={}                     # house id -> its last "work" row

# RTS_REPLAY=path: a file, or a folder (ends with "/") where a file gets its own name. Called by match.gd at the start.
static func from_env(match_):
	var want:=OS.get_environment("RTS_REPLAY")
	if want=="" or match_.mode=="bare": return null      # "bare": nothing is reckoned, as in the showing of a replay
	if want.ends_with("/") or want.ends_with("\\"): want+="боты_%s_%d.r4e"%[stamp(),OS.get_process_id()]
	return attach(match_,want,"боты")

static func stamp()->String:
	var t:=Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d_%02d-%02d-%02d"%[t.year,t.month,t.day,t.hour,t.minute,t.second]

static func attach(match_,to:String,who:String,levels:=[]):
	var r=new()
	if not r.begin(match_,to,who,levels): return null
	match_.parts.append(r)
	match_.set_meta("tape",r)
	return r

# The commit of the sources, read from the files of git itself; an exported game has none.
static func commit()->String:
	var dir:=ProjectSettings.globalize_path("res://").trim_suffix("/")
	for i in 4:
		var git:=dir.path_join(".git")
		if FileAccess.file_exists(git): git=FileAccess.get_file_as_string(git).trim_prefix("gitdir:").strip_edges()
		var head:=FileAccess.get_file_as_string(git.path_join("HEAD")).strip_edges()
		if head!="":
			if not head.begins_with("ref:"): return head.left(12)
			var ref:=head.trim_prefix("ref:").strip_edges()
			var common:=FileAccess.get_file_as_string(git.path_join("commondir")).strip_edges()
			if common!="": common=common if common.is_absolute_path() else git.path_join(common)
			for root in [git,common]:
				if root=="": continue
				var sha:=FileAccess.get_file_as_string(root.path_join(ref)).strip_edges()
				if sha!="": return sha.left(12)
				for line in FileAccess.get_file_as_string(root.path_join("packed-refs")).split("\n"):
					if line.ends_with(" "+ref): return line.left(12)
			return ""
		dir=dir.get_base_dir()
	return ""

var who_:=""
var levels_:=[]

func begin(match_,to:String,who:String,levels:Array)->bool:
	sim=match_
	path=to
	who_=who
	levels_=levels
	# opened at once, so that a place nobody can write to is said at the start
	if DirAccess.make_dir_recursive_absolute(to.get_base_dir())!=OK and to.get_base_dir()!="": return false
	file=FileAccess.open(to,FileAccess.WRITE)
	if file==null:
		push_warning("повтор: не открылся файл "+path)
		return false
	for n in sim.sides.size(): made.append(0)
	sim.over.connect(func(_w): finish())
	sim.unit_gone.connect(gone)
	sim.unit_added.connect(func(u): if u.kind=="tank": made[u.team]+=1)
	sim.works.late.event.connect(late_event)
	sim.wounded.connect(wounded)
	for u in sim.units.values(): if u.kind=="tank": made[u.team]+=1
	if sim.woods: trees.resize(sim.woods.list.size())
	return true

# The head is written at the first step: by then the seats are taken and a series has set its seed.
var headed:=false
func write_head():
	headed=true
	var levels:=levels_.duplicate()
	if levels.is_empty():
		levels.resize(sim.sides.size())
		levels.fill("")
		for part in sim.parts:
			var s=part.get_script()
			if s and s.resource_path=="res://rts/bot/bot.gd": levels[part.team]=str(part.level)
	var sides=[]
	for n in sim.sides.size():
		var q=sim.sides[n]
		sides.append({"faction":str(q.faction),"hq":int(q.hq),"ally":int(q.get("ally",-1-n)),"who":str(levels[n]) if n<levels.size() else ""})
	var build:=""
	if ResourceLoader.exists("res://rts/ui/build.gd"): build=load("res://rts/ui/build.gd").label()
	var reader:Object=Rules
	var profile=reader.get("profile")        # the choice of rules (brief 411), absent in older sources
	var rules:=str(profile) if profile!=null else ""
	if str(Rules.used.get("file","")).get_file().to_lower() in ["profile_c.json","c_profile.json"]: rules="c"      # a series asks for it by RTS_RULES; the second name is Dot's
	if str(Rules.used.get("file","")).get_file().to_lower()=="profile_s.json": rules="s"
	var head={"detail":DETAIL,"map":str(sim.stage.map_name),"mode":str(sim.mode),"seed":int(sim.rng.seed),"date":Time.get_datetime_string_from_system(false,true),
		"match":path.get_file().get_basename(),"who":who_,"commit":commit(),"build":build,"rules":rules,"rules_file":str(Rules.used.get("file","")),
		"rules_md5":JSON.stringify(Rules.all()).md5_text(),"sides":sides,"day":str(sim.day.mode) if "mode" in sim.day else "",
		"factory_levels":bool(preload("res://rts/factory_levels.gd").on(sim.econ))}
	Tape.write_head(file,head)
	# kept after the tape is shut: a mark made after the victory still names its replay (brief 417)
	sim.set_meta("tape_key",{"file":path.get_file(),"map":head.map,"seed":str(head.seed),"date":head.date,"match":head.match})

func now()->int: return int(round(sim.clock*1000.))

# ---------- signals ----------
func gone(u):
	if done or not known.has(u.id): return
	var killed:bool
	if u.c: killed=not u.body.alive or u.body.hp<=0.
	else: killed=u.hp_left<=.001
	events.append([now(),"gone",u.id,int(killed)])
	known.erase(u.id)
	was.erase(u.id)
	houses.erase(u.id)
	shots.erase(u.id)
func late_event(team:int,what,thing):
	if done: return
	var at:=Vector2.ZERO
	var id:=-1
	if thing is Object: id=int(thing.id) if "id" in thing else -1
	if thing is Dictionary and thing.get("at") is Vector2: at=thing.at
	elif thing is Object and "at" in thing: at=thing.at
	events.append([now(),"late",team,str(what),id,int(round(at.x*32)),int(round(at.y*32))])

# Harm as it is done: to the foe only, a blow of one's own is nobody's feat. The one that leaves nothing is the kill.
func wounded(victim,by,taken:float,left:float):
	if done or victim==null: return
	var who:=0
	var side:=-1
	if by!=null:
		side=by.team
		if is_instance_valid(by.tank): who=ids.get(by.tank.get_instance_id(),0)
	if who and sim.hostile(side,victim.team): dealt[who]=dealt.get(who,0.)+taken
	if left<=.001: events.append([now(),"kill",victim.id,who,side])

# Once a second the sums that moved, every other second what the houses are busy with.
func tell_sums():
	for id in dealt:
		var v:=int(round(dealt[id]))
		if dealt_told.get(id,0)==v: continue
		dealt_told[id]=v
		events.append([now(),"dealt",id,v])
	for team in sim.sides.size():
		var v:=int(round(sim.purses[team].income))
		if bank_told.get(team,-1)==v: continue
		bank_told[team]=v
		events.append([now(),"bank",team,v])
func tell_work():
	for u in sim.units.values():
		if u.m!=null or u.progress<1. or u.combat(): continue
		var row:=busy(u)
		if work_told.get(u.id,["","",0,0])==row: continue
		work_told[u.id]=row
		events.append([now(),"work",u.id]+row)
	for id in work_told.keys(): if not sim.units.has(id): work_told.erase(id)
# [kind, what, share of 100, how many wait behind it] of a finished house; ["","",0,0] when it does nothing of the kind.
func busy(u)->Array:
	var tech=sim.works.tech
	if tech.refitting(u):
		var q=u.job.refit
		return ["refit",u.kind,share(q.left,q.time),0]
	if u.kind=="hq" and sim.works.research[u.team]!=null:
		var q=sim.works.research[u.team]
		return ["tier",str(int(q.tier)),share(q.left,q.time),0]
	var line=u.job.get("queue",[])
	if line.is_empty() or not u.kind in ["factory","hq","laboratory"]: return ["","",0,0]
	var q:Dictionary=line[0]
	if u.kind=="laboratory": return ["study",str(q.get("study","")).left(40),share(q.left,q.time),line.size()-1]
	var part:=clampi(int(round(sim.works.produce.progress(u)*100.)),0,100)
	if q.has("kind"): return ["worker",str(q.kind),part,line.size()-1]
	var mod:=int(q.get("mod",0))
	return ["tank","%s %s %d %d"%[q.hull,q.gun,int(q.get("hull_mod",mod)),int(q.get("gun_mod",mod))],part,line.size()-1]
static func share(left,time)->int: return clampi(int(round((1.-float(left)/maxf(.001,float(time)))*100.)),0,100)

# ---------- time ----------
var spent:=0                        # microseconds the recording has taken
func step(dt:float):
	if done: return
	var from:=Time.get_ticks_usec()
	if not headed: write_head()
	fire()
	second+=dt
	due-=dt
	if due<=0.:
		due+=Tape.FRAME
		look()
	spent+=Time.get_ticks_usec()-from

# Shots are seen on the step they are fired: the counters of the crews, the heat of a turret.
func fire():
	for c in sim.fight.crews:
		var t=c.tank
		var u=sim.unit_of(t)
		if u==null or not known.has(u.id): continue
		var q=shots.get(u.id)
		if q==null:
			q=[c.shots,false,0.]
			shots[u.id]=q
		var charging:bool=t.charge>=0.
		if charging and not q[1]: events.append([now(),"charge",u.id])
		q[1]=charging
		if c.shots==q[0]: continue
		q[0]=c.shots
		var to:=aimed(c)
		events.append([now(),"shot",u.id,int(round(to.x*32)),int(round(to.y*32)),int(round(to.z*32))])

# Where the gun of this crew is laid: the tank, the house, else as far as the gun carries; a wall cuts it short.
func aimed(c)->Vector3:
	var t=c.tank
	var from:Vector3=t.rule_muzzle()
	var to:Vector3
	var aim=sim.fight.aims.get(c)
	if c.foe!=null and c.foe.alive and (c.clear or aim==null): to=sim.fight.body(c.foe)
	elif aim!=null and aim.alive: to=sim.fight.aim_point(c,aim)
	else: to=from+t.barrel_forward()*t.weapon_range
	# the line goes where the barrel looks, as far as the mark
	var far:=minf(from.distance_to(to),t.weapon_range)
	return from+t.barrel_forward()*far if far>1. else to

static func q(v:float,k:float)->int: return int(round(v*k))
static func turn(v:float)->int: return posmod(int(round(v*4096./TAU)),4096)

func numbers(u)->PackedInt32Array:
	var n:=PackedInt32Array()
	n.resize(Tape.FIELDS)
	var b:Node3D=u.body
	var p:Vector3=b.position
	var r:Vector3=b.basis.get_euler()
	n[0]=q(p.x,32.); n[1]=q(p.y,32.); n[2]=q(p.z,32.)
	n[3]=turn(r.y); n[4]=turn(r.x); n[5]=turn(r.z)
	if u.c:
		var t:Tank=b
		n[6]=turn(t.turret.rotation.y)
		n[7]=turn(t.turret.rotation.x)
		n[8]=turn(t.visual.rotation.z)
		n[9]=q(t.visual.position.y,32.)
		n[10]=clampi(ceili(t.hp/maxf(1.,t.max_hp)*200.),0,200)
		var flags:=int(t.down)|(2 if t.heat>0. else 0)|(4 if t.heat<0. else 0)
		if u.c.firing and t.turret_type in STREAMS:
			flags|=8
			var friend=u.c.friend
			var at:Vector3
			if t.turret_type=="isida" and friend!=null and friend.alive:
				flags|=16
				at=sim.fight.body(friend)
			else: at=aimed(u.c)
			stream_to(u.id,at)
		n[11]=flags
	else:
		var j=u.job
		n[10]=clampi(ceili(u.hp_left/maxf(1.,u.full)*200.),0,200)
		var state:=STATES.find(str(j.get("state","")))
		n[11]=maxi(0,state)
		if u.kind=="harvester":
			n[6]=clampi(q(j.load/maxf(1.,sim.works.harvest.capacity(u)),100.),0,200)
			var dep=j.get("dep")
			n[7]=sim.works.deposits.list.find(dep) if dep!=null else -1
			var long:=float(sim.econ.get("scoop_time" if j.get("state","")=="dig" else "dump_time",1.))
			if state>=6: n[8]=clampi(q(float(j.get("t",0.))/maxf(.01,long),20.),0,20)
	return n

var streams={}          # id -> where its jet goes
func stream_to(id:int,at:Vector3):
	var v:=[q(at.x,8.),q(at.y,8.),q(at.z,8.)]
	if streams.get(id)==v: return
	streams[id]=v
	events.append([now(),"jet",id,v[0],v[1],v[2]])

func write_move(id:int,n:PackedInt32Array):
	var old=was.get(id)
	var mask:=0
	for i in Tape.FIELDS:
		var before:int=old[i] if old!=null else 0
		if n[i]!=before: mask|=1<<i
	if mask==0 and old!=null: return
	Tape.put_uint(moves,id)
	Tape.put_uint(moves,mask)
	for i in Tape.FIELDS:
		if not mask&(1<<i): continue
		var before:int=old[i] if old!=null else 0
		var d:=n[i]-before
		# angles take the short way round
		if i>=3 and i<=8 and (i<6 or known.get(id,"") in ["tank","gate"]): d=wrapi(d,-2048,2048)
		Tape.put_uint(moves,Tape.zig(d))
	was[id]=n

func announce(u):
	known[u.id]=u.kind
	var t:=now()
	if u.c:
		var b=u.body
		events.append([t,"tank",u.id,u.team,str(b.hull_type),str(b.turret_type),b.hull_mod,b.turret_mod])
		known[u.id]="tank"
		shots[u.id]=[u.c.shots,false,0.]
		ids[b.get_instance_id()]=u.id
	elif u.m!=null: events.append([t,"worker",u.id,u.team,u.kind])
	else:
		var yaw:float=u.body.rotation_degrees.y
		events.append([t,"house",u.id,u.team,u.kind,q(u.at.x,32.),q(u.at.y,32.),q(yaw,1.),q(u.half,32.),q(u.tall,32.)])

# What a building shows. Told only when it differs from the last time.
func house(u)->Array:
	var works=sim.works
	var j=u.job
	var on:bool=not sim.purses[u.team].deficit() and not works.tech.refitting(u)
	var working:=false
	var powered:=on
	var section:=""
	if u.progress>=1.:
		match u.kind:
			"separator": working=on and (works.R2.fed(sim,u) if works.R2.on(sim.econ) else j.cycle>0. or j.store>=float(works.tech.cycle(u).raw))
			"powerplant": working=true
			"outpost": working=not works.tech.refitting(u)
			"laboratory":
				working=on and not j.queue.is_empty()
				section=works.tech.section(u)
			"workshop": working=true
			"market": working=not j.queue.is_empty()
			"shield": working=j.get("rest",0.)<=0. and on
	var states={}
	var tier:=0
	var young:bool=u.body.has_method("young") and u.body.young()
	if u.progress>=1. and u.kind!="turret":
		states=works.looks.want(u)
		for k in states: states[k]=snappedf(states[k],.05)
	if u.body.has_method("set_tier"):
		var g:float=works.tech.grown(u.team)
		var levels=preload("res://rts/factory_levels.gd")
		tier=levels.level(u) if u.kind=="factory" and levels.on(works.cfg) else (1 if g<1. else (2 if g<2. else 3))
	var aim:=0
	var level:=0
	var fire_:=-1
	if u.kind=="turret" and u.progress>=1.:
		aim=q(sim.posts.aim_of(u)-deg_to_rad(float(j.get("yaw",0.))),20.)
		level=int(j.get("level",1))*100+(clampi(q(1.-float(j.growing)/maxf(.1,float(sim.traits.rule("turret").upgrade.time)),99.),0,99) if j.get("growing",0.)>0. else 0)
		var cool:float=j.get("cool",0.)
		var s=shots.get(u.id)
		if s==null:
			s=[0,false,0.]
			shots[u.id]=s
		if cool>s[2]+.05:
			var mark=sim.units.get(j.get("target",-1))
			if mark!=null: events.append([now(),"tsh",u.id,q(mark.pos().x,32.),q(mark.pos().y,32.)])
		s[2]=cool
	if u.kind=="reactor" and j.get("fire",-1.)>=0.: fire_=clampi(q(j.fire/maxf(.1,works.late.drive.span(u)),20.),0,20)
	var phase:=maxi(0,PHASES.find(str(j.get("phase","idle")))) if u.kind in ["factory","hq"] else 0
	return [q(u.progress,200.),clampi(ceili(u.hp_left/maxf(1.,u.full)*200.),0,200),int(working)|int(powered)*2,states,tier,level,aim,section,phase,fire_]

func look():
	frame+=1
	var t:=now()
	for u in sim.units.values():
		if not known.has(u.id): announce(u)
		elif u.c:
			mods(u)
			ward(u)
		if u.m!=null: write_move(u.id,numbers(u))
		else:
			var h:=house(u)
			if houses.get(u.id)!=h:
				houses[u.id]=h
				events.append([t,"b",u.id]+h)
			if u.kind=="factory": gate(u)
	for id in gates.keys(): if not sim.units.has(id): shut(id)
	drones()
	pads()
	ends.append(moves.size())
	times.append(t)
	if frame%5==0:
		accounts()
		tell_sums()
	if frame%10==0: tell_work()
	if frame%5==0: land()
	if frame-piece_from+1>=PIECE_FRAMES: flush()

# The line of the shield over the bar of a tank, as marks.gd asks for it.
var ward_told={}
func ward(u):
	var left:=clampi(ceili(maxf(sim.works.late.ward.share(u),sim.works.tech.perks.shield_share(u))*200.),0,200)
	if ward_told.get(u.id,0)==left: return
	ward_told[u.id]=left
	events.append([now(),"ward",u.id,left])
var worn={}          # id -> [hull_mod, gun_mod]
func mods(u):
	var b=u.body
	var m:=[b.hull_mod,b.turret_mod]
	if not worn.has(u.id): worn[u.id]=m
	elif worn[u.id]!=m:
		worn[u.id]=m
		events.append([now(),"mods",u.id,m[0],m[1]])

# The tank that stands and drives in the hall before it is a unit of its side.
func gate(u):
	var node=u.job.get("tank") if u.job.get("mover")!=null else null
	var id:int=GATE_ID+u.id
	if node==null or not is_instance_valid(node):
		if gates.has(u.id): shut(u.id)
		return
	if gates.get(u.id)!=node:
		if gates.has(u.id): shut(u.id)
		gates[u.id]=node
		known[id]="gate"
		events.append([now(),"gate",id,u.team,str(node.hull_type),str(node.turret_type),node.hull_mod,node.turret_mod])
	var n:=PackedInt32Array()
	n.resize(Tape.FIELDS)
	var r:Vector3=node.basis.get_euler()
	n[0]=q(node.position.x,32.); n[1]=q(node.position.y,32.); n[2]=q(node.position.z,32.)
	n[3]=turn(r.y); n[4]=turn(r.x); n[5]=turn(r.z)
	n[10]=200
	write_move(id,n)
func shut(factory:int):
	var id:int=GATE_ID+factory
	gates.erase(factory)
	known.erase(id)
	was.erase(id)
	events.append([now(),"gone",id,0])

# The objects with buffs on the flanks: what lies there, who took it last, who is taking it and how far, how long it stays shut
# (that runs by itself, so it is told once); and the buffs that work now, each when it starts and when it is cut short.
var pad_told={}
var buff_told={}                     # "team:buff" -> when it runs out, ms
func pads():
	var things=sim.objects
	if things==null or not things.on or not things.seeded: return
	for i in things.pads.size():
		var p=things.pads[i]
		var row:=[str(p.buff),int(p.owner),int(p.holder),clampi(int(round(float(p.hold)/maxf(.1,float(things.cfg.capture))*100.)),0,100)]
		if pad_told.get(i)==row: continue
		pad_told[i]=row
		events.append([now(),"pad",i]+row+[int(round(maxf(0.,p.wait)*1000.))])
	var still:={}
	for e in things.effects:
		var key:="%d:%s"%[e.team,e.buff]
		var till:=now()+int(round(e.left*1000.))
		still[key]=true
		if absi(buff_told.get(key,-100000)-till)>400: events.append([now(),"buff",int(e.team),str(e.buff),int(e.by),int(round(e.left*1000.))])
		buff_told[key]=till
	for key in buff_told.keys():
		if still.has(key): continue
		if buff_told[key]>now()+400: events.append([now(),"buff",int(key.get_slice(":",0)),key.get_slice(":",1),-1,0])
		buff_told.erase(key)

func drones():
	var seen={}
	for d in sim.drones.list:
		var id:int=DRONE_ID+d.team*10+d.seat
		seen[id]=true
		if not known.has(id):
			known[id]="drone"
			events.append([now(),"drone",id,d.team,d.seat])
		var n:=PackedInt32Array()
		n.resize(Tape.FIELDS)
		n[0]=q(d.at.x,32.); n[2]=q(d.at.y,32.)
		n[11]=int(d.mending)
		var aim=d.target
		n[6]=aim.id if aim!=null else -1
		write_move(id,n)
	for id in known.keys():
		if known[id]=="drone" and not seen.has(id):
			known.erase(id)
			was.erase(id)
			events.append([now(),"gone",id,1])

func accounts():
	var rows=[]
	for team in sim.sides.size():
		var p=sim.purses[team]
		var tanks:=0
		for u in sim.units.values(): if u.team==team and u.kind=="tank": tanks+=1
		rows.append([int(p.minerals),int(p.elements),int(p.used()),int(p.supply()),int(p.tier),tanks,int(sim.works.stats[team].lost)])
		var last:=1
		for x in tiers: if x[0]==team: last=x[1]
		if p.tier>last: tiers.append([team,int(p.tier),snappedf(sim.clock,.1)])
	money.append([now(),rows])

# Trees that fell or grew again, bushes that were crushed, what is left of the ore.
func land():
	if sim.woods:
		for i in sim.woods.list.size():
			var tree=sim.woods.list[i]
			var down:=int(tree.state!=0)
			if down==trees[i]: continue
			trees[i]=down
			var way=tree.get("way")
			if way==null: way=Vector2.RIGHT
			events.append([now(),"tree",i,down,q(way.x,100.),q(way.y,100.)])
		var flat={}
		for i in sim.woods.flat:
			flat[i]=true
			if not bushes.has(i): events.append([now(),"bush",i,1])
		for i in bushes: if not flat.has(i): events.append([now(),"bush",i,0])
		bushes=flat
	var list=sim.works.deposits.list
	while ore.size()<list.size(): ore.append(64)
	for i in list.size():
		var d=list[i]
		var left:=0 if d.dead else (64 if d.endless else clampi(ceili(d.left/maxf(.001,d.full)*64.),0,64))
		if left==ore[i]: continue
		ore[i]=left
		events.append([now(),"ore",i,left])

func flush():
	if file==null or ends.is_empty(): return
	Tape.append(file,Tape.PIECE,{"from":piece_from,"ends":ends,"times":times,"moves":moves,"events":events,"money":money})
	piece_from=frame+1
	ends=PackedInt32Array()
	times=PackedInt32Array()
	moves=PackedByteArray()
	events=[]
	money=[]

# Once: at the victory, or when the match is closed without one.
func finish():
	if done: return
	if not headed: write_head()
	due=0.
	look()
	accounts()
	tell_sums()
	done=true
	flush()
	var tanks=[]
	for team in sim.sides.size(): tanks.append([made[team],sim.units.values().filter(func(u): return u.team==team and u.kind=="tank").size()])
	if file!=null:
		Tape.append(file,Tape.FOOT,{"winner":int(sim.winner),"length":float(snappedf(sim.clock,.1)),"tiers":tiers,"tanks":tanks,"frames":frame+1,"note":""})
		var bytes:=file.get_length()
		file.close()
		file=null
		print("REPLAY ",path," %d KB, %d frames, match %.1f s, recording took %.2f s"%[bytes/1024,frame+1,sim.clock,spent/1e6])
	if sim.has_meta("tape"): sim.remove_meta("tape")
