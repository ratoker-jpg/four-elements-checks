extends "res://rts/tests/kit.gd"
# Our own builder in the match (builder_own.gd, brief 281): auto/run.ps1 check_builder [parts]
#   pose     the poses of the rig against the poses of the model (the .json of the export)
#   drive    six wheels and the links go by the same road, no sliding
#   build    a house put up: the pose at the start, the middle and the end; the frame never inside the house
#   broken   the work stopped and the machine lost half way: nothing is left in the air
#   bare     without the file of the model the old builder, and no error
#   same     120 s of a match of bots go as with the old builder
const Own=preload("res://builder_own.gd")
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
var mine

func _initialize(): go.call_deferred()

func go():
	preload("res://machine_own.gd").on=true
	await stage()
	var args=OS.get_cmdline_user_args()
	var list=["pose","drive","build","broken","bare","same"]
	if args.size()>0 and args[0]!="": list=Array(args[0].split(","))
	for name in list:
		var t=Time.get_ticks_msec()
		await call("part_"+name)
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

# A match with nobody in it, and a builder on a free piece of ground.
func yard():
	open("bare")
	sim.blind=false          # the rig is told to work, as on the screen
	if not world.effects: world.effects=preload("res://vfx/movement.gd").new(world)      # none without a screen: it rolls the tracks
	mine=sim.spawn_worker(0,"builder",clear_spot(),Vector2.RIGHT)
	sim.purses[0].minerals=100000.

func clear_spot()->Vector2:
	var best:=Vector2.ZERO
	var room:=-INF
	for x in range(-60,61,4):
		for z in range(-60,61,4):
			var p:=Vector2(x,z)
			var h:float=world.map.height_at(p)
			if h<0. or h>1.: continue
			var free:=INF
			for d in [Vector2.ZERO,Vector2(8,0),Vector2(-8,0),Vector2(0,8),Vector2(0,-8),Vector2(8,8),Vector2(-8,-8),Vector2(14,0)]:
				free=minf(free,sim.field.space(p+d) if absf(world.map.height_at(p+d)-h)<.3 else 0.)
			if free>room:
				room=free
				best=p
	return best

# One step of the match and of the picture of the builder, as the screen does them.
func tick():
	sim.step(DT)
	if mine.alive:
		mine.body.step(world.effects,DT)
		mine.body.rig._process(DT)

func part_pose():
	var about:Dictionary=Own.info()
	var rig=Own.new()
	root.add_child(rig)
	rig.set_process(false)
	var poses={"legs":{"yaw":105.,"twist":90.,"tilt":35.,"squat":.1},"up":{"yaw":105.,"twist":90.,"tilt":35.,"squat":.1,"lift":6.25},
		"open":{"yaw":105.,"twist":90.,"tilt":35.,"squat":.1,"lift":6.25,"wide":3.16,"out":8.69,"run":.905},"mid":{"yaw":105.,"twist":90.,"tilt":17.5,"squat":.05,"lift":2.}}
	ok("71 nodes, six wheels a side",rig.parts.size()==71 and rig.radii.size()==12,"%d, %d"%[rig.parts.size(),rig.radii.size()])
	for name in poses:
		rig.set_pose(poses[name])
		var worst:=0.
		var turn:=0.
		var who:=""
		for n in about.poses[name]:
			if String(n).begins_with("Wheel"): continue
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
	rig.set_pose({})
	var back:=0.
	for n in rig.parts: back=maxf(back,rig.parts[n].transform.origin.distance_to(rig.road[n].origin))
	ok("and back to the road",back<.005,"%.1f mm"%(back*1000.))
	rig.queue_free()

func part_drive():
	yard()
	var rig=mine.body.rig
	ok("our own rig is in the match",rig.get_script()==Own)
	ok("the sizes of the rules are those of the old builder",mine.body.arm==mine.body.old_sizes("builder").x and mine.body.reach==mine.body.old_sizes("builder").z and mine.m.half_l==mine.body.reach,"half %.3f x %.3f m, the picture %.2f x %.2f"%[mine.m.half_w,mine.m.half_l,Own.HALF_WIDE,Own.HALF_LONG])
	for i in 6: tick()
	var from:Vector2=mine.m.p
	var travel0:Vector2=rig.travel
	var goal:Vector2=from+mine.m.dir*12.
	sim.orders.issue(0,[mine],{"type":"move","point":goal},false)
	var slide:=0.
	var turned:=0.
	for i in 150:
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
	ok("it drives",gone>8.,"%.1f m"%gone)
	ok("the belt and the wheels go by the road of the machine",absf((rig.travel.x-travel0.x+rig.travel.y-travel0.y)*.5-gone)<.15*gone,"belt %.1f / %.1f m, machine %.1f m"%[rig.travel.x-travel0.x,rig.travel.y-travel0.y,gone])
	ok("wheels and links do not slide",slide<.002 and turned>5.,"%.2f mm over %.1f m"%[slide*1000.,turned])
	ok("the small rear wheel turns faster than the rest",rig.radii.WheelL5<rig.radii.WheelL0*.7,"%.3f, %.3f m"%[rig.radii.WheelL5,rig.radii.WheelL0])
	await close()

# The frame against the house as it stands now: the lowest face of every part of the frame, sampled, above what is under it.
func inside()->float:
	var rig=mine.body.rig
	if not rig.work or not rig.tool.yards: return 0.
	var deep:=0.
	for n in rig.parts:
		if not (n.begins_with("Front") or n.begins_with("Far") or n.begins_with("Near") or n.begins_with("Rail") or n.begins_with("Carr") or n.begins_with("Shoe")): continue
		var m:MeshInstance3D=rig.parts[n]
		var a:AABB=m.mesh.get_aabb()
		var box:AABB=m.global_transform*a
		for i in 9:
			for j in 9:
				var p:=Vector3(box.position.x+box.size.x*i/8.,box.position.y,box.position.z+box.size.z*j/8.)
				deep=maxf(deep,minf(rig.tool.yards.top(p),rig.work.head.at.y)-p.y)
	return deep

# A house is ordered, the builder drives up and starts.
func order_house(type:String)->bool:
	var build=works.build
	var here:Vector2i=build.cell_of(mine.pos())
	for ring in range(3,12):
		for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1)]:
			var c:Vector2i=here+d*ring
			if build.can_build(0,type,c)!="": continue
			var r=sim.orders.issue(0,[mine],{"type":"build","what":type,"cell":c},false)
			if not r.done.is_empty(): return true
	return false

func started()->bool:
	for i in 1500:
		tick()
		if mine.job.state=="build": return true
	return false

func power():
	# a network for the houses that need one
	var build=works.build
	for u in sim.units_of(0):
		if u.building(): u.progress=1.

func part_build():
	for type in ["powerplant","separator","factory"]:
		yard()
		var rig=mine.body.rig
		var ordered:=order_house(type)
		ok("%s: ordered and begun"%type,ordered and started(),mine.job.state)
		if mine.job.state!="build":
			await close()
			continue
		var tool=rig.tool
		var house=mine.order.target.body
		var tall:float=house.merged.get_aabb().end.y
		var seen:={}
		var deep:=0.
		var jump:=0.
		var snatch:=0.
		var last:={}
		var went:={}
		var where:=""
		for i in int(90./DT):
			tick()
			var p:Dictionary=rig.pose
			var q:float=house.get("build_progress") if "build_progress" in house else house.progress
			if not seen.has("start") and tool.u>0. and tool.u<.15: seen.start={"u":tool.u,"lift":p.lift,"out":p.out,"yaw":p.yaw,"tilt":p.tilt}
			if not seen.has("middle") and q>.5: seen.middle={"u":tool.u,"lift":p.lift,"out":p.out,"yaw":p.yaw,"tilt":p.tilt,"wide":p.wide}
			for n in ["FarR","Mast7","CarrMid","KnuckleR"]:
				var at_:Vector3=rig.parts[n].position
				if last.has(n):
					var step:Vector3=at_-last[n]
					jump=maxf(jump,step.length())
					# a jump is a change of speed from one step to the next, not speed itself
					if went.has(n) and step.distance_to(went[n])>snatch:
						snatch=step.distance_to(went[n])
						where="%s at u %.2f q %.2f"%[n,tool.u,q]
					went[n]=step
				last[n]=at_
			deep=maxf(deep,inside())
			if mine.job.state!="build": break
		ok("%s: at the start the frame still lies folded"%type,seen.has("start") and seen.start.lift<.05 and seen.start.out==0.,str(seen.get("start")))
		ok("%s: half way all is out, the frame over the roof"%type,seen.has("middle") and seen.middle.u>.99 and seen.middle.out>5. and seen.middle.yaw>104. and seen.middle.tilt>34. and seen.middle.wide>3.1,str(seen.get("middle")))
		ok("%s: the frame is never inside what stands of the house"%type,deep<.03,"%.0f mm, roof %.1f m"%[deep*1000.,tall])
		ok("%s: no jumps"%type,jump<.65 and snatch<.2,"most in 1/30 s: way %.2f m, change of it %.2f m (%s)"%[jump,snatch,where])
		var was:float=tool.u
		for i in int(3./DT): tick()
		ok("%s: done, folded to the road"%type,house.raiser!=mine.body.rig or tool.u==0.,"u %.2f at the end of the house, then %.2f"%[was,tool.u])
		ok("%s: folded to the road"%type,tool.u==0. and rig.pose.yaw==0. and rig.pose.lift==0. and rig.pose.out==0.)
		# no rule of the match sends a builder to mend today, the rig can all the same (rts/raise/mend.gd)
		if type=="separator":
			rig.mend(house,2.)
			for i in int(6./DT): tick()
			ok("mending: a narrow tongue of the frame goes out, not the whole frame",tool.u>.99 and rig.pose.wide==0. and rig.pose.out>0.,"u %.2f, wide %.2f, out %.2f"%[tool.u,rig.pose.wide,rig.pose.out])
			rig.stop()
			for i in int(3./DT): tick()
			ok("mending: folded after it",tool.u==0. and rig.pose==Own.REST)
		await close()

func part_broken():
	for how in ["stop","lost","stop, lost"]:
		yard()
		var rig=mine.body.rig
		ok("%s: begun"%how,order_house("factory") and started())
		if mine.job.state!="build":
			await close()
			continue
		for i in int(8./DT): tick()
		var tool=rig.tool
		ok("%s: the frame is up before"%how,tool.u>.99 and rig.pose.out>5. and rig.pose.lift>.4,"u %.2f, lift %.1f"%[tool.u,rig.pose.lift])
		if how=="stop":
			sim.orders.issue(0,[mine],{"type":"stop"},false)
			var last:float=rig.pose.lift
			var jump:=0.
			for i in int(2./DT):
				tick()
				jump=maxf(jump,absf(rig.pose.lift-last))
				last=rig.pose.lift
			ok("stop: folded in two seconds, without a jump",tool.u==0. and rig.pose==Own.REST and jump<.45,"u %.2f, most of a step %.2f m"%[tool.u,jump])
			ok("stop: nothing of the work is left on the machine",rig.action=="" and tool.veil.all(func(v): return not v.visible))
		else:
			# killed while the frame is still folding after "stop"
			if how=="stop, lost":
				sim.orders.issue(0,[mine],{"type":"stop"},false)
				for i in 6: tick()
				ok("stop, lost: the frame is still folding",rig.action=="" and tool.u>.1,"u %.2f"%tool.u)
			var body=mine.body
			sim.hurt(mine,1e9)
			for i in 3: sim.step(DT)
			ok("%s: the frame is down at once"%how,tool.u==0. and rig.pose==Own.REST and tool.veil.all(func(v): return not v.visible),"u %.2f"%tool.u)
			ok("%s: the wreck burns"%how,body.has_meta("wreck"))
		await close()

func part_bare():
	var was:String=Own.folder
	Own.folder="res://assets/nothing/"
	yard()
	var rig=mine.body.rig
	ok("no file of the model: the old builder",not Own.usable() and rig.get_script()!=Own and rig.parts.has("Portal"))
	ok("and it builds",order_house("powerplant") and started())
	for i in 200: tick()
	ok("with its old frame",rig.tool.u>.5)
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
		print("  ",("own" if folder==was else "old")," ",int(sim.clock)," s, machines and houses ",sim.units.size(),", builders ",sim.units.values().filter(func(u): return u.kind=="builder").size())
		await close()
	Own.folder=was
	var part=-1
	for i in mini(lines[0].size(),lines[1].size()): if lines[0][i]!=lines[1][i]:
		part=i
		break
	ok("120 s of a match go as with the old builder",part<0 and lines[0].size()==lines[1].size(),"%d steps"%lines[0].size() if part<0 else "parts at %.2f s"%(part*.04))
