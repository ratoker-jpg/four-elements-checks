extends "res://rts/tests/kit.gd"
# Our own harvester in the match (harvester_own.gd, brief 285): auto/run.ps1 check_harvester [parts]
#   pose     the poses of the rig against the poses of the model (the .json of the export); the old modes' mine() and unload()
#   drive    six wheels and the links go by the same road, no sliding
#   work     a whole round: three scoops, the way home, the unloading; the pose at the start, the middle and the end; no jumps
#   broken   stopped, sent to other ore or killed in the middle: nothing is left in the air, no jumps
#   bare     without the file of the model the old harvester, and no error
#   same     120 s of a match of bots go as with the old harvester
const Own=preload("res://harvester_own.gd")
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const WATCH=["Bucket","Hopper","ArmR","ArmL","LiftRodR","TipRodL","BucketAnchor","CargoAnchor"]
var mine
var dep
var other

func _initialize(): go.call_deferred()

func go():
	preload("res://machine_own.gd").on=true
	await stage()
	var args=OS.get_cmdline_user_args()
	var list=["pose","drive","work","broken","bare","same"]
	if args.size()>0 and args[0]!="": list=Array(args[0].split(","))
	for name in list:
		var t=Time.get_ticks_msec()
		await call("part_"+name)
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

# A match with no bots; one harvester beside the ore nearest to its headquarters, the others told to stand.
func yard():
	open("duel")
	sim.blind=false          # as on the screen: a wreck burns
	if not world.effects: world.effects=preload("res://vfx/movement.gd").new(world)      # none without a screen: it rolls the tracks
	var all=of("harvester")
	mine=all[0]
	for u in all.slice(1): issue([u],{"type":"stop"})
	var near=works.deposits.list.filter(func(d): return not d.endless and not d.dead)
	near.sort_custom(func(a,b): return a.at.distance_squared_to(hq().at)<b.at.distance_squared_to(hq().at))
	dep=near[0]
	other=near[mini(3,near.size()-1)]
	issue([mine],{"type":"stop"})
	mine.m.p=sim.field.settle(dep.at+dep.at.direction_to(hq().at)*(dep.r+4.),mine.m.keep+.3)
	mine.m.dir=mine.m.p.direction_to(dep.at)
	sim.fleet.place(mine.m)

# One step of the match and of the picture of the harvester, as the screen does them.
func tick():
	sim.step(DT)
	if mine.alive:
		mine.body.step(world.effects,DT)
		mine.body.rig._process(DT)

func gather(d=null): issue([mine],{"type":"gather","point":(d if d else dep).at})

func until(state:String,u:=0.,most:=1500)->bool:
	for i in most:
		tick()
		if mine.job.state==state and mine.body.rig.mode==state and mine.body.rig.seen>=u: return true
	return false

# A point a metre ahead of the pivot of each moving part: it sees a turn as well as a way.
func probes()->Array:
	return WATCH.map(func(n):
		var t:Transform3D=mine.body.rig.parts[n].transform
		return t.origin+t.basis.orthonormalized()*Vector3(0,0,-1))

# Frames of the match with what moves watched: the most of a step, the most it changed from one step to the next, the most the hopper grew or sank.
func watch(frames_:int,done:=Callable())->Dictionary:
	var out={"jump":0.,"snatch":0.,"ore":0.,"where":"","frames":0}
	var last=probes()
	var went=[]
	var held:float=mine.body.rig.held
	for i in frames_:
		tick()
		var now=probes()
		var steps=[]
		for k in now.size():
			var step:Vector3=now[k]-last[k]
			steps.append(step)
			out.jump=maxf(out.jump,step.length())
			# a jump is a change of speed from one step to the next, not speed itself
			if went and step.distance_to(went[k])>out.snatch:
				out.snatch=step.distance_to(went[k])
				out.where="%s in %s at %.2f"%[WATCH[k],mine.job.state,mine.body.rig.seen]
		out.ore=maxf(out.ore,absf(mine.body.rig.held-held))
		held=mine.body.rig.held
		last=now
		went=steps
		out.frames+=1
		if done.is_valid() and done.call(): break
	return out

func smooth(title:String,q:Dictionary):
	ok(title+": no jumps",q.jump<.55 and q.snatch<.2 and q.ore<7.,"most in 1/30 s: way %.2f m, change of it %.2f m, hopper %.1f %% (%s)"%[q.jump,q.snatch,q.ore,q.where])

func seen_in(list:Array)->int: return list.filter(func(n): return n.visible).size()
# Crystals that show a load: 36 fill the hopper, the last one of them grows.
func crystals(load_:float)->int: return ceili(load_*.36-.02)

# The arms and the hopper stand as on the road, nothing flies, the hopper shows the load.
func settled(title:String):
	var rig=mine.body.rig
	ok(title+": arms and hopper back on the road",rig.arm==Vector2.ZERO and rig.tip==0. and rig.parts.Bucket.transform.origin.distance_to(rig.road.Bucket.origin)<.02,"arms %s, hopper %.1f"%[rig.arm,rig.tip])
	ok(title+": bucket empty, nothing in the air",seen_in(rig.bucket)==0 and seen_in(rig.grains)==0,"%d, %d"%[seen_in(rig.bucket),seen_in(rig.grains)])
	ok(title+": back on its place",rig.shift==0. and absf(rig.parts.Hull.position.z-rig.road.Hull.origin.z)<.001 and absf(rig.parts.WheelL0.position.z-rig.road.WheelL0.origin.z)<.05,"ahead %.3f m, wheel %.3f m off"%[rig.shift,rig.parts.WheelL0.position.z-rig.road.WheelL0.origin.z])
	ok(title+": the hopper shows the load",absf(rig.held-rig.load_level)<1. and seen_in(rig.cargo)==crystals(rig.load_level),"held %.1f, load %d, %d crystals"%[rig.held,rig.load_level,seen_in(rig.cargo)])

func part_pose():
	var about:Dictionary=Own.info()
	var rig=Own.new()
	root.add_child(rig)
	rig.set_process(false)
	var meshes=rig.parts.values().filter(func(n): return n is MeshInstance3D)
	ok("28 nodes, six wheels a side, three anchors",meshes.size()==28 and rig.radii.size()==12 and rig.anchors.size()==3,"%d, %d, %d"%[meshes.size(),rig.radii.size(),rig.anchors.size()])
	var marks:Dictionary=Own.angles()
	for name in ["dig","carry","pour","dump"]:
		rig.set_pose(marks[name])
		var worst:=0.
		var turn:=0.
		var who:=""
		for n in about.poses[name]:
			if String(n).begins_with("Wheel") or String(n).begins_with("Track"): continue
			var q:Dictionary=about.poses[name][n]
			var r:Array=q.turn
			var want:=Basis(Vector3(r[0][0],r[1][0],r[2][0]),Vector3(r[0][1],r[1][1],r[2][1]),Vector3(r[0][2],r[1][2],r[2][2]))
			var t:Transform3D=rig.parts[n].transform
			var d:float=t.origin.distance_to(Vector3(q.at[0],q.at[1],q.at[2]))
			var got:=t.basis.orthonormalized()
			var off:=maxf(maxf(got.x.distance_to(want.x),got.y.distance_to(want.y)),got.z.distance_to(want.z))
			if d>worst or off>turn: who=n
			worst=maxf(worst,d)
			turn=maxf(turn,off)
		ok("pose %s stands as in the model"%name,worst<.003 and turn<.003,"%.1f mm, %.4f, %s"%[worst*1000.,turn,who])
	rig.set_pose(Own.REST)
	var back:=0.
	for n in rig.road: back=maxf(back,rig.parts[n].transform.origin.distance_to(rig.road[n].origin))
	ok("and back to the road",back<.005,"%.1f mm"%(back*1000.))
	var ends:={"dig":[.24,marks.dig],"pour":[1.,marks.pour]}
	for name in ends:
		var reach:=Own.dig_arm(ends[name][0],Vector2.ZERO)
		ok("a scoop goes through the pose "+name,reach.distance_to(Vector2(ends[name][1].x,ends[name][1].y))<.01,str(reach))
	var near:=1e9
	for i in 1001: near=minf(near,Own.dig_arm(i/1000.,Vector2.ZERO).distance_to(Vector2(marks.carry.x,marks.carry.y)))
	ok("a scoop goes through the pose carry",near<.6,"%.2f deg"%near)
	# with no harvester behind it: the old modes (vfx/check_workers.gd)
	rig.set_load(0)
	rig.mine()
	for i in 212: rig._process(1./60.)
	var mined:int=rig.load_level
	ok("no match: mine() fills a third",mined>=33 and mined<=34 and seen_in(rig.cargo)==crystals(mined),"%d %%, %d crystals"%[mined,seen_in(rig.cargo)])
	rig.unload()
	for i in 182: rig._process(1./60.)
	ok("no match: unload() empties it",rig.load_level==0 and seen_in(rig.cargo)==0,"%d %%"%rig.load_level)
	rig.set_load(100)
	ok("no match: set_load() at once",seen_in(rig.cargo)==36)
	rig.queue_free()

func part_drive():
	yard()
	var rig=mine.body.rig
	ok("our own rig is in the match",rig.get_script()==Own and rig.unit()==mine)
	var old=mine.body.old_sizes("harvester")
	ok("the sizes of the rules are those of the old harvester",mine.body.arm==old.x and mine.body.reach==old.z and mine.m.half_l==mine.body.reach,"half %.3f x %.3f m, the picture %.2f x %.2f"%[mine.m.half_w,mine.m.half_l,Own.HALF_WIDE,Own.HALF_LONG])
	for i in 6: tick()
	var from:Vector2=mine.m.p
	var travel0:Vector2=rig.travel
	issue([mine],{"type":"move","point":sim.field.settle(from+from.direction_to(hq().at).rotated(.5)*12.,mine.m.keep+.3)})
	var slide:=0.
	var turned:=0.
	for i in 210:
		var was:Vector2=rig.travel
		var angle:float=rig.parts.WheelL0.rotation.x
		var small:float=rig.parts.WheelL5.rotation.x
		var phase:Vector2=rig.parts.TrackL.get_instance_shader_parameter("belt_phase")
		tick()
		var went:float=rig.travel.x-was.x
		if absf(went)>.001 and absf(went)<.2:
			var now:Vector2=rig.parts.TrackL.get_instance_shader_parameter("belt_phase")
			var belt:float=fposmod(now.x-phase.x+32.,64.)-32.
			slide=maxf(slide,absf(belt*Own.pitch()-went))
			for q in [["WheelL0",angle],["WheelL5",small]]:
				var wheel:float=angle_difference(q[1],rig.parts[q[0]].rotation.x)
				slide=maxf(slide,absf(-wheel*rig.radii[q[0]]-went))
			turned+=absf(went)
	var gone:float=mine.m.p.distance_to(from)
	ok("it drives",gone>6.,"%.1f m"%gone)
	ok("the belt and the wheels go by the road of the machine",turned>.8*gone,"belt %.1f / %.1f m, machine %.1f m"%[rig.travel.x-travel0.x,rig.travel.y-travel0.y,gone])
	ok("wheels and links do not slide",slide<.002 and turned>5.,"%.2f mm over %.1f m"%[slide*1000.,turned])
	ok("the small rear wheel turns faster than the rest",rig.radii.WheelL5<rig.radii.WheelL0*.7,"%.3f, %.3f m"%[rig.radii.WheelL5,rig.radii.WheelL0])
	await close()

func part_work():
	yard()
	var rig=mine.body.rig
	var marks:Dictionary=Own.angles()
	var carry:=Vector2(marks.carry.x,marks.carry.y)
	var pour:=Vector2(marks.pour.x,marks.pour.y)
	gather()
	ok("it digs",until("dig"),mine.job.state)
	var shots={}
	var count={"scoops":0,"load":float(mine.job.load),"unloaded":false}
	var fill_at_credit=[]
	var bite={"gap":[],"far":[],"most":0.,"end":[],"step":0.,"last":0.}
	var note:=func():
		var j=mine.job
		if j.load>count.load+.1:
			count.scoops+=1
			fill_at_credit.append([rig.held,rig.load_level])
		count.load=j.load
		bite.step=maxf(bite.step,absf(rig.shift-bite.last))
		bite.last=rig.shift
		bite.most=maxf(bite.most,rig.shift)
		if rig.mode=="dig" and rig.seen>.29 and rig.seen<.40 and bite.gap.size()==count.scoops:
			bite.gap.append(snappedf(rig.gap_to_ore(dep.node)-Own.TEETH-rig.shift,.01))
			bite.far.append(snappedf(rig.shift,.01))
		if rig.mode=="dig" and rig.seen>.9 and bite.end.size()==count.scoops: bite.end.append(snappedf(rig.shift,.001))
		if rig.mode=="dig":
			var k:="%d "%count.scoops
			var at={"u":rig.seen,"arm":rig.arm,"tip":rig.tip,"bucket":seen_in(rig.bucket),"held":rig.held,"load":rig.load_level}
			if not shots.has(k+"start") and rig.seen<.03: shots[k+"start"]=at
			if not shots.has(k+"middle") and rig.seen>=.57: shots[k+"middle"]=at
			if rig.seen>.975: shots[k+"end"]=at
		elif rig.mode=="dump":
			var at={"u":rig.seen,"arm":rig.arm,"tip":rig.tip,"held":rig.held,"load":rig.load_level,"air":seen_in(rig.grains)}
			if not shots.has("dump start") and rig.seen<.03: shots["dump start"]=at
			if not shots.has("dump middle") and rig.seen>=.5: shots["dump middle"]=at
			if rig.seen>.95: shots["dump end"]=at
		if j.state=="leave": count.unloaded=true
		return count.unloaded and rig.tip==0.
	var q:=watch(1800,note)
	ok("three scoops, then home and unload",count.scoops==3 and count.unloaded,"%d scoops, %s after %d frames"%[count.scoops,mine.job.state,q.frames])
	smooth("the whole round",q)
	ok("the teeth go into the edge of the ore as the bucket takes",bite.gap.size()==3 and bite.gap.all(func(g): return g<=0.),"gap to the edge %s m (below zero: inside), ahead %s m"%[bite.gap,bite.far])
	ok("back on its place by the end of each scoop, without a jump",bite.end.size()==3 and bite.end.all(func(e): return e<.01) and bite.step<.15,"left %s, most ahead %.2f m, most in 1/30 s %.3f m"%[bite.end,bite.most,bite.step])
	for k in 3:
		var a1=shots.get("%d start"%k)
		var b1=shots.get("%d middle"%k)
		var c1=shots.get("%d end"%k)
		ok("scoop %d: seen at the start, the middle and the end"%(k+1),a1!=null and b1!=null and c1!=null)
		if a1==null or b1==null or c1==null: continue
		if k==0: ok("scoop 1: starts from the road",a1.arm.length()<8. and a1.tip==0. and a1.bucket==0,str(a1))
		else: ok("scoop %d: starts where the last one was poured"%(k+1),a1.arm.distance_to(pour)<20. and a1.bucket==0,str(a1))
		ok("scoop %d: half way the full bucket goes over the cab"%(k+1),b1.arm.distance_to(carry)<12. and b1.bucket==14,str(b1))
		ok("scoop %d: at the end it is poured, the hopper has the new load"%(k+1),c1.arm.distance_to(pour)<1.5 and c1.bucket==0 and c1.held>(k+1)*33.3-3.,str(c1))
	ok("the hopper and the count of the match agree at every scoop",fill_at_credit.size()==3 and fill_at_credit.all(func(f): return absf(f[0]-f[1])<3.),str(fill_at_credit))
	var a=shots.get("dump start")
	var b=shots.get("dump middle")
	var c=shots.get("dump end")
	ok("unloading: seen at the start, the middle and the end",a!=null and b!=null and c!=null,str(shots.keys()))
	if a and b and c:
		ok("unloading: starts level and full, arms down",a.tip<3. and a.held>97. and a.arm==Vector2.ZERO,str(a))
		ok("unloading: half way the hopper is up and the ore goes out",b.tip>marks.dump.z-1. and b.held<60. and b.held>5. and b.air>3,str(b))
		ok("unloading: at the end empty and nearly level",c.tip<6. and c.held<1.,str(c))
	for i in 45: tick()
	settled("after the round")
	await close()

func part_broken():
	# stopped in the middle of a scoop, and sent to other ore in the middle of one
	for how in ["stop","other ore"]:
		yard()
		var r1=mine.body.rig
		gather()
		ok("%s: digging, the arms up"%how,until("dig",.6) and r1.arm.x>30. and seen_in(r1.bucket)>0,"arms %s, bucket %d"%[r1.arm,seen_in(r1.bucket)])
		if how=="stop": issue([mine],{"type":"stop"})
		else: gather(other)
		smooth(how,watch(60))
		ok(how+": the order is taken",mine.job.state!="dig",mine.job.state)
		settled(how)
		await close()
	# stopped on the way into the ore; a machine in the way keeps it at its place
	yard()
	var near_rig=mine.body.rig
	gather()
	ok("stop on the way into the ore: begun",until("dig",.18) and near_rig.shift>.1,"ahead %.2f m, of %.2f"%[near_rig.shift,near_rig.lunge])
	var in_way=of("harvester")[1]
	var stood:Vector2=in_way.m.p
	in_way.m.p=mine.m.p+mine.m.dir*3.5
	ok("another machine in front: no way ahead",near_rig.lunge_for(mine,dep)==0.,str(near_rig.lunge_for(mine,dep)))
	in_way.m.p=stood
	issue([mine],{"type":"stop"})
	smooth("stop on the way into the ore",watch(60))
	settled("stop on the way into the ore")
	await close()
	# the hopper up
	yard()
	var rig=mine.body.rig
	mine.job.load=works.harvest.capacity(mine)
	rig.set_load(100)
	gather()
	ok("stop at the dock: the hopper up",until("dump",.5,2400) and rig.tip>60. and rig.held<60.,"hopper %.1f, held %.0f, %s"%[rig.tip,rig.held,mine.job.state])
	issue([mine],{"type":"stop"})
	smooth("stop at the dock",watch(75))
	ok("stop at the dock: the load stays",rig.load_level==100)
	settled("stop at the dock")
	await close()
	for how in ["dig","dump"]:
		yard()
		var r=mine.body.rig
		if how=="dump":
			mine.job.load=works.harvest.capacity(mine)
			r.set_load(100)
		gather()
		ok("killed in %s: begun"%how,until(how,.3 if how=="dump" else .82,2400),mine.job.state)
		var was=probes()
		var body=mine.body
		sim.hurt(mine,1e9)
		for i in 3:
			sim.step(DT)
			r._process(DT)
		var moved:=0.
		var now=WATCH.map(func(n):
			var t:Transform3D=r.parts[n].transform
			return t.origin+t.basis.orthonormalized()*Vector3(0,0,-1))
		for k in now.size(): moved=maxf(moved,now[k].distance_to(was[k]))
		ok("killed in %s: stands as it was caught"%how,moved<.001 and body.has_meta("wreck"),"%.3f m"%moved)
		ok("killed in %s: nothing in the air, nothing in the bucket or the hopper"%how,seen_in(r.bucket)==0 and seen_in(r.grains)==0 and seen_in(r.cargo)==0,"%d, %d, %d"%[seen_in(r.bucket),seen_in(r.grains),seen_in(r.cargo)])
		await close()

func part_bare():
	var was:String=Own.folder
	Own.folder="res://assets/nothing/"
	yard()
	var rig=mine.body.rig
	ok("no file of the model: the old harvester",not Own.usable() and rig.get_script()!=Own and rig.parts.has("Boom"))
	gather()
	var digs:=false
	for i in 500:
		tick()
		if mine.job.load>0.: digs=true
	ok("and it digs",digs and rig.load_level>0,"load %.0f"%mine.job.load)
	await close()
	Own.folder=was

func part_same():
	var was:String=Own.folder
	var lines=[]
	for folder in [was,"res://assets/nothing/"]:
		Own.folder=folder
		open("duel")
		Senses.headless(sim)
		for k in sim.sides.size(): Bot.join(sim,k,"medium",3+k,["rush","tech"][k%2])
		var line=[]
		while sim.clock<120. and sim.winner<0:
			sim.step(.04)
			var out=[]
			for u in sim.units.values(): out.append([u.id,u.pos(),u.hp(),u.order.type])
			line.append(hash(out))
		lines.append(line)
		print("  ",("own" if folder==was else "old")," ",int(sim.clock)," s, machines and houses ",sim.units.size(),", harvesters ",sim.units.values().filter(func(u): return u.kind=="harvester").size())
		await close()
	Own.folder=was
	var part=-1
	for i in mini(lines[0].size(),lines[1].size()): if lines[0][i]!=lines[1][i]:
		part=i
		break
	ok("120 s of a match go as with the old harvester",part<0 and lines[0].size()==lines[1].size(),"%d steps"%lines[0].size() if part<0 else "parts at %.2f s"%(part*.04))
