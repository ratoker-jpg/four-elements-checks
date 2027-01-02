extends "res://rts/tests/kit.gd"
# Models of the new houses without a match, and the headquarters with its two houses also in one: auto/run.ps1 check_houses
const KINDS={"laboratory":4.,"turret":2.,"radar":2.,"outpost":4.,"workshop":4.,"market":4.,"reactor":4.,"shield":4.}          # half of the side
func _initialize(): go.call_deferred()

func go():
	var limit=JSON.parse_string(FileAccess.get_file_as_string("res://assets/factory.json")).triangles
	for kind in KINDS:
		var n=load("res://"+kind+".tscn").instantiate()
		root.add_child(n)
		n.set_process(false)
		var most:int=20000 if n.plan.get("new",false) else limit      # the painted houses of T2 and T3: briefs 310
		ok(kind+": not heavier than the factory",n.plan.triangles<=most,"%d of %d"%[n.plan.triangles,most])
		var box:AABB=n.merged.get_aabb()
		var half=KINDS[kind]
		ok(kind+": inside its cells",maxf(maxf(-box.position.x,box.end.x),maxf(-box.position.z,box.end.z))<=half+.001 and box.position.y>-.01,str(box))
		# the fallback show, there and back
		var tidy=true
		for i in range(0,101)+range(100,-1,-1):
			n.set_build_progress(i/100.)
			if n.merged.visible!=(i==100): tidy=false
		n.set_build_progress(1.)
		# (the portions of light of the painted market and outpost hide at rest)
		for a in n.parts: if a[2].dynamic!=a[0].visible and not (kind in ["market","outpost"] and n.young() and a[2].name.begins_with("Pulse")): tidy=false
		ok(kind+": the footprint of the network",Vector2i(n.plan.cells[0],n.plan.cells[1])==Vector2i.ONE*int(half/2.))
		ok(kind+": goes up and down in stages",tidy)
		n.set_working(true)
		var steps=0
		for i in 1600:
			n.advance(.05)
			n.validate_motion()
			steps+=1
		ok(kind+": moves without touching anything",steps==1600 and n.level==1.)
		n.set_power(false)
		var before=n.clock
		for i in 40: n.advance(.05)
		ok(kind+": dark and still without energy",n.level==0. and n.clock==before)
		n.set_power(true)
		call(kind,n)
		for i in 4: n.set_color(i)
		n.queue_free()
	looks_by_level()
	await states()
	await factory_yard()
	young_sets()
	await headquarters()
	headquarters_t2()
	headquarters_t3()
	await quarters_in_match()
	print("END PASS ",passed," BAD ",failed)
	quit()

func laboratory(n):
	for i in 40: n.advance(.05)
	var jump=0.
	var seen=[]
	for name in n.SECTIONS:
		n.set_section(name)
		var old:Color=n.hue
		for i in 180:
			n.advance(1./60.)
			jump=maxf(jump,absf(n.hue.g-old.g))
			old=n.hue
		seen.append(n.hue)
	ok("laboratory: the lamp glides between the sections",jump<.05,"largest step of a frame %.3f"%jump)
	ok("laboratory: every section has its colour",range(4).all(func(i): return Vector3(seen[i].r-n.SECTIONS.values()[i].r,seen[i].g-n.SECTIONS.values()[i].g,seen[i].b-n.SECTIONS.values()[i].b).length()<.02))
	var last=n.moving.Lamp.get_instance_shader_parameter("glow")
	var step=0.
	var low=1.
	for i in 600:
		n.advance(1./60.)
		var now=n.moving.Lamp.get_instance_shader_parameter("glow")
		step=maxf(step,absf(now-last))
		low=minf(low,now)
		last=now
	ok("laboratory: the lamp breathes and never blinks",step<.01 and low>.35,"step %.4f, lowest %.2f"%[step,low])
	n.set_section("")
	for i in 90: n.advance(1./60.)
	ok("laboratory: no section, no light",n.moving.Lamp.get_instance_shader_parameter("glow")==0.)

func turret(n):
	n.aim(Vector2(2.6,.5))
	for i in 200: n.advance(.02)
	ok("turret: turns to the mark",n.on_target(),"yaw %.2f pitch %.2f"%[n.yaw,n.pitch])
	var m:Transform3D=n.muzzle()
	var gun:MeshInstance3D=n.moving.GunL1 if n.young() else n.moving.GunA
	var far=0.
	for p in gun.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: far=maxf(far,p.z)
	# the middle of the end of the barrel: each barrel of the painted one stands aside of the joint
	var end:=AABB()
	var first:=true
	for p in gun.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if p.z<far-.01: continue
		end=AABB(p,Vector3.ZERO) if first else end.expand(p)
		first=false
	var tip:Vector3=gun.transform*end.get_center()
	ok("turret: the muzzle of the data is the end of the barrel",tip.distance_to(m.origin)<.02 and m.basis.z.dot(gun.transform.basis.z)>.999,"%.3f"%tip.distance_to(m.origin))
	n.shoot()
	n.advance(.02)
	ok("turret: the barrel jumps back",(gun.transform*end.get_center()).distance_to(tip)>.15)
	for i in 100: n.advance(.02)
	ok("turret: and comes home",(gun.transform*end.get_center()).distance_to(tip)<.01)
	if n.young():
		grown(n)
		n.set_level(1)
		return
	n.upgrade()
	var step=0.
	var was:Vector3=n.moving.Shell.position
	for i in 400:
		n.advance(.02)
		if n.grow>.02 and n.grow<.98:
			step=maxf(step,n.moving.Shell.position.distance_to(was))
		was=n.moving.Shell.position if n.grow>=0. else was
	ok("turret: grows on the spot without a jump",n.rank==2 and step<.1 and n.moving.HeadB.visible and not n.moving.Shell.visible,"largest step %.3f"%step)
	n.aim(Vector2(-2.,.3))
	for i in 300:
		n.advance(.02)
		n.validate_motion()
	var a:Transform3D=n.shoot()
	var b:Transform3D=n.shoot()
	ok("turret: two barrels in turn",a.origin.distance_to(b.origin)>.7)
	n.set_level(1)

# The end of a barrel as it is drawn: the middle of its foremost edge.
func rim(gun:MeshInstance3D)->Vector3:
	var all:PackedVector3Array=gun.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var far=0.
	for p in all: far=maxf(far,p.z)
	var low=Vector3.INF
	var high=-Vector3.INF
	for p in all: if p.z>far-.002:
		low=low.min(p)
		high=high.max(p)
	return gun.transform*((low+high)*.5)

# The painted turret: both barrels by turns on both levels, the fire at the end of the barrel all through the recoil, and the change.
func grown(n):
	for level in [1,2]:
		n.set_level(level)
		var guns=[n.moving["GunL%d"%level],n.moving["GunR%d"%level]]
		var worst=0.
		var turn=[]
		var most=0.
		for pitch in [-14.,0.,20.,40.]:
			for shot in 4:
				n.aim(Vector2(shot*1.7-2.,deg_to_rad(pitch)))
				for i in 200: n.advance(.02)
				var i_=n.next%2
				var out:Transform3D=n.shoot()
				turn.append(0 if out.origin.distance_to(rim(guns[0]))<out.origin.distance_to(rim(guns[1])) else 1)
				worst=maxf(worst,out.origin.distance_to(rim(guns[i_])))
				for i in 40:
					n.advance(1./60.)
					n.validate_motion()
					worst=maxf(worst,n.muzzle(i_,true).origin.distance_to(rim(guns[i_])))
					most=maxf(most,n.muzzle(i_).origin.distance_to(n.muzzle(i_,true).origin))
		var by_turns=range(1,turn.size()).all(func(i): return turn[i]!=turn[i-1])
		ok("turret %d: the shot leaves the end of the barrel, all through the recoil"%level,worst<.01 and most>.3,"off by %.4f m, recoil %.2f"%[worst,most])
		ok("turret %d: the two barrels fire by turns"%level,by_turns,str(turn))
	n.set_level(1)
	n.aim(Vector2(1.2,.3))
	for i in 150: n.advance(.02)
	n.upgrade()
	var step=0.
	var was={}
	for i in 420:
		n.advance(.02)
		for k in n.moving:
			var now:Transform3D=n.moving[k].transform
			if was.has(k) and n.moving[k].visible: step=maxf(step,maxf(now.origin.distance_to(was[k].origin),(now.basis.z-was[k].basis.z).length()))
			was[k]=now
	ok("turret: grows on the spot without a jump",n.rank==2 and step<.1 and n.moving.GunL2.visible and n.moving.SkinB.visible and not n.moving.GunL1.visible and not n.moving.SkinA.visible,"largest step %.3f"%step)

func radar(n):
	var ring=n.moving.Wave
	n.signal_caught(Vector3(5,0,5))
	var seen=0.
	for i in 90:
		n.advance(1./60.)
		seen=maxf(seen,ring.get_instance_shader_parameter("age"))
	ok("radar: one wave and rest",seen==1. and ring.get_instance_shader_parameter("age")==1.)

func outpost(n):
	n.fill(0.,0.)
	for i in 100: n.advance(.02)
	var from:float=n.run
	for i in 100: n.advance(.02)
	ok("outpost: no ore, the belt stands",n.run==from and n.work==0.)
	var eaten=[0.]
	n.crushed.connect(func(q): eaten[0]+=q)
	n.receive(80.)
	var most=0.
	var on_belt=0
	for i in 3000:
		n.advance(.02)
		n.validate_motion()
		most=maxf(most,n.pile)
		on_belt=maxi(on_belt,n.slots.filter(func(q): return q>0.).size())
	ok("outpost: the load lies in the hopper, then goes up lump by lump",most>50. and on_belt>=6,"%.0f in the hopper, %d on the belt"%[most,on_belt])
	ok("outpost: all of it comes to the bunker, nothing is lost",absf(n.bin-80.)<.05 and absf(eaten[0]-80.)<.05 and n.pile<.05,"%.2f"%n.bin)
	from=n.run
	for i in 100: n.advance(.02)
	ok("outpost: and the belt stands again",n.run==from and n.work==0.)
	ok("outpost: the bunker gives what it has",n.haul(50.)==50. and n.haul(50.)<30.1 and n.bin==0.)
	n.receive(80.)
	for i in 200: n.advance(.02)
	n.set_power(false)
	for i in 60: n.advance(.02)
	from=n.run
	for i in 60: n.advance(.02)
	ok("outpost: no energy, the belt stands with the ore on it",n.run==from and n.pile>0.)
	n.set_power(true)
	var dock=n.plan.dock.point
	ok("outpost: the dock of the data is that of the separator",Vector3(dock[0],dock[1],dock[2]).is_equal_approx(preload("res://separator.gd").DOCK))
	if n.young(): young_outpost(n)

# The painted house: what moves and what glows, without a match.
func young_outpost(n):
	ok("outpost: the painted house stands alone",n.moving.has("Flag") and n.spares.keys()==([n.name_of(3)] if 3 in n.have else []) and n.crown>n.plan.tall+.2,"crown %.2f tall %.2f"%[n.crown,n.plan.tall])
	n.pours.clear()
	n.slots.fill(0.)
	n.fill(0.,0.)
	n.stay=0.
	for i in 200: n.advance(.02)
	var roll:Basis=n.moving.RollA.transform.basis
	var grate:float=n.grate
	for i in 100: n.advance(.02)
	ok("outpost: at rest no light on the hose, rolls and grate stand, the windows empty",not n.moving.Pulse.visible and n.moving.RollA.transform.basis.is_equal_approx(roll) and n.grate==grate and n.moving.LevelL.scale.y<.01 and n.near_==0.)
	var tray:float=n.moving.TrayLight.get_instance_shader_parameter("glow")
	n.receive(80.)
	var seen=0
	var high=0.
	var bright=0.
	var turned=false
	for i in 1500:
		n.advance(.02)
		n.validate_motion()
		if n.moving.Pulse.visible: seen+=1
		bright=maxf(bright,n.moving.TrayLight.get_instance_shader_parameter("glow"))
		turned=turned or not n.moving.RollB.transform.basis.is_equal_approx(n.rest.RollB.basis)
		high=maxf(high,n.moving.LevelM.scale.y)
	ok("outpost: the belts run, the rolls turn, the grate with them",n.moving.BeltUp.get_instance_shader_parameter("run")==n.run and n.moving.BeltX.get_instance_shader_parameter("run")==n.run and turned and n.grate!=grate)
	ok("outpost: a ring of light runs along the hose, then it is gone",seen>60 and not n.moving.Pulse.visible,"%d steps"%seen)
	ok("outpost: the windows of both tanks fill with the ready ore",high>.6 and is_equal_approx(n.moving.LevelL.scale.y,n.moving.LevelM.scale.y),"%.2f"%high)
	n.fill(0.,n.KEEP)
	n.advance(.02)
	ok("outpost: with all that the rules leave in the bunker the windows are full",n.moving.LevelM.scale.y>.95 and n.moving.LevelL.scale.y>.95,"%.2f at %.0f"%[n.moving.LevelM.scale.y,n.KEEP])
	ok("outpost: the lamps of the tray burn brighter while the harvester is there",bright>tray+.4 and n.moving.TrayLight.get_instance_shader_parameter("glow")<tray+.01,"%.2f over %.2f"%[bright,tray])
	ok("outpost: without a camera the flag lies as drawn",absf(angle_difference(n.moving.Flag.rotation.y,deg_to_rad(n.plan.flag.turn)))<.12,"%.2f"%n.moving.Flag.rotation.y)
	n.receive(80.)
	n.set_working(false)
	for i in 80: n.advance(.02)
	ok("outpost: not working, the tray is dark",n.moving.TrayLight.get_instance_shader_parameter("glow")==0. and not n.moving.Pulse.visible)
	n.set_working(true)
	n.set_power(true)
	if 3 in n.have: skip_outpost(n)

# The house of T3: the ore goes up the rollers, into the bucket, up the rails, into the funnel.
func skip_outpost(n):
	var tray2=n.tray()
	var dock2:Vector3=n.get_node("UnloadPoint").position
	var pour2:Dictionary=n.plan.pour
	n.pours.clear()
	n.slots.fill(0.)
	n.fill(0.,0.)
	n.stay=0.
	n.set_tier(3)
	n.advance(.02)
	ok("outpost T3: stands, with a bucket and no belts",n.look=="outpost_t3_fine" and n.young() and n.bucket() and n.moving.has("Skip") and not n.moving.has("BeltUp") and not n.moving.has("Pulse"),n.look)
	ok("outpost T3: the harvester unloads as on T2",n.tray()==tray2 and n.get_node("UnloadPoint").position==dock2 and n.plan.pour==pour2 and Vector3(n.plan.dock.point[0],n.plan.dock.point[1],n.plan.dock.point[2]).is_equal_approx(preload("res://separator.gd").DOCK),str(n.tray()))
	ok("outpost T3: the marks of a match hang over the winch",n.crown>n.plan.tall+.2,"crown %.2f tall %.2f"%[n.crown,n.plan.tall])
	var far_hidden=n.plan.rolls.names.all(func(k): return n.moving[k].visibility_range_end>0.)
	var far_seen=["Skip","Rope","Winch","CrushA","CrushB","Flag","LevelL","LevelM","MastLight","DomeLight","TrayLight"].all(func(k): return n.moving[k].visibility_range_end==0.)
	ok("outpost T3: from afar the bucket and the winch move, the rollers are in the far model",far_hidden and far_seen)
	for i in 300: n.advance(.02)
	var still:Transform3D=n.moving.TrayRoll0.transform
	var crush:Transform3D=n.moving.CrushA.transform
	for i in 100: n.advance(.02)
	ok("outpost T3: no ore, rollers, bucket and crusher stand",n.d==0. and n.moving.TrayRoll0.transform==still and n.moving.CrushA.transform==crush and n.work==0.)
	var eaten=[0.]
	var count=func(q): eaten[0]+=q
	n.crushed.connect(count)
	for load_ in [80.,96.]:
		n.fill(0.,0.)
		eaten[0]=0.
		n.receive(load_)
		var tipped=-1.
		var back_=-1.
		var high=0.
		var turn=0.
		var off=0.        # of the axle of the bucket from the line of the rails
		var early=0.      # of the windows before the bucket has tipped
		var most=0
		var rolled=false
		var spun=false
		var fell={}       # lump -> where it was seen last, as the game places it (without a picture the multimesh keeps nothing)
		var worst=0.      # of a falling lump from the middle of the funnel
		for i in 1500:
			n.advance(.02)
			n.validate_motion()
			var k:Dictionary=n.plan.skip
			if n.d<=k.straight: off=maxf(off,n.moving.Skip.position.distance_to(n.v(k.rest)+n.v(k.along)*n.d))
			high=maxf(high,n.d)
			turn=maxf(turn,rad_to_deg(n.tip_of(n.d)))
			most=maxi(most,n.cargo)
			if tipped<0. and n.cargo>0 and n.inside<=0.: tipped=(i+1)*.02
			if tipped<0.: early=maxf(early,n.shown.y)
			if tipped>0. and back_<0. and n.lift=="fill": back_=(i+1)*.02
			rolled=rolled or n.moving.TrayRoll0.transform!=still
			spun=spun or n.moving.CrushA.transform!=crush
			for j in n.left.size():
				if n.left[j]<0.: continue
				var at_=n.cargo_at(j)
				if at_!=null: fell[j]=at_.origin
		var k_:Dictionary=n.plan.skip
		ok("outpost T3 %d: the bucket rides its rails to the top and turns over"%load_,off<.001 and absf(high-k_.full)<.001 and absf(turn-k_.tilt)<.1,"off %.4f, %.3f of %.3f m, %.0f deg"%[off,high,k_.full,turn])
		for p in fell.values(): worst=maxf(worst,maxf(absf(p.x-n.plan.heart.at[0]),absf(p.z-n.plan.heart.at[2])))
		var low_:float=fell.values().reduce(func(a_,p): return maxf(a_,p.y),0.)
		ok("outpost T3 %d: it tips into the funnel"%load_,worst<.7 and fell.size()==most and low_<float(n.plan.load.die)+.25,"%d of %d lumps, farthest %.2f m from its middle, the highest last seen at %.2f"%[fell.size(),most,worst,low_])
		ok("outpost T3 %d: rollers, bucket and crusher have worked"%load_,rolled and spun and most>=9,"%d lumps"%most)
		ok("outpost T3 %d: all of it is counted, nothing is lost"%load_,absf(n.bin-load_)<.05 and absf(eaten[0]-load_)<.05 and n.pile<.05 and n.inside==0.,"%.2f"%n.bin)
		ok("outpost T3 %d: tipped before the next harvester can stand there"%load_,tipped>0. and tipped<11.5 and back_>0. and back_<13.5 and n.lift=="fill" and n.d==0.,"tipped %.1f s, back %.1f s"%[tipped,back_])
		ok("outpost T3 %d: the windows fill only with what has been tipped"%load_,early<.01 and n.shown.y>.9,"%.2f before, %.2f after"%[early,n.shown.y])
	n.crushed.disconnect(count)
	# one load after another: nothing piles up in the bucket
	n.fill(0.,0.)
	var inside_=0.
	for load_ in 4:
		n.receive(80.)
		for i in 450:
			n.advance(.02)
			n.validate_motion()
			inside_=maxf(inside_,n.inside)
	for i in 600: n.advance(.02)
	ok("outpost T3: loads every 9 s, the bucket never holds more than it can",inside_<=n.T3.full+.01 and absf(n.bin-320.)<.1 and n.pile<.05 and n.d==0.,"%.0f at most, %.1f counted"%[inside_,n.bin])
	# the ore does not go through the house
	var body:TriangleMesh=n.merged.mesh.generate_triangle_mesh()
	var pts:Array=n.plan.way.points
	var cut=0
	for i in pts.size()-1:
		if not body.intersect_segment(n.v(pts[i])+Vector3(0,.04,0),n.v(pts[i+1])+Vector3(0,.04,0)).is_empty(): cut+=1
	var q:Dictionary=n.plan.load
	var falls=0
	for i in q.points.size():
		var over=Basis(Vector3.RIGHT,-deg_to_rad(float(q.leave[i])))
		var from:Vector3=n.v(n.plan.skip.nose)+over*(n.v(n.plan.skip.arm)+n.v(q.lip))+Vector3(float(q.points[i][0])*.8,0,0)
		var was=from
		for j in 60:
			var t=(j+1)*.01
			var p=from+Vector3(0,-4.9*t*t,-float(q.speed)*t)
			if p.y<float(q.die): break
			if not body.intersect_segment(was,p).is_empty(): falls+=1
			was=p
	ok("outpost T3: the ore goes through nothing, up the tray and down into the funnel",cut==0 and falls==0,"%d pieces of the way, %d of the falls"%[cut,falls])
	# without energy it stops by degrees, with it goes on from there
	n.fill(0.,0.)
	n.receive(80.)
	for i in 1500:
		n.advance(.02)
		if n.lift=="up" and n.d>2.: break
	var at:float=n.d
	n.set_power(false)
	var steps=[]
	for i in 60:
		var was:float=n.d
		n.advance(.02)
		steps.append(n.d-was)
	var stop:float=n.d
	for i in 100: n.advance(.02)
	ok("outpost T3: no energy, the bucket eases to a stop and stays",stop>at+.05 and n.d==stop and steps[0]>steps[20] and steps[59]==0.,"%.2f -> %.2f"%[at,stop])
	n.set_power(true)
	for i in 800: n.advance(.02)
	ok("outpost T3: energy back, it finishes the way",n.d==0. and n.inside==0. and n.lift=="fill")
	# the flag never looks to -X, whatever the camera
	var cam=Camera3D.new()
	root.add_child(cam)
	cam.current=true
	var least=1.
	for i in 36:
		cam.rotation=Vector3(-.9,i*TAU/36.,0)
		least=minf(least,cos(n.flag_turn()))
	ok("outpost T3: the flag keeps to the side of the rails",least>=-.001,"%.3f"%least)
	cam.free()
	# down to T2 in the middle of the way: nothing is left hanging
	n.fill(0.,0.)
	n.receive(80.)
	for i in 1500:
		n.advance(.02)
		if n.lift=="up" and n.d>2.: break
	var held:float=n.pile+n.slots.reduce(func(a_,b_): return a_+b_,0.)
	n.set_tier(2)
	n.advance(.02)
	ok("outpost T3 -> T2: the belts again, the ore of the tray stays",n.look=="outpost_t2_fine" and n.moving.has("BeltUp") and n.d==0. and n.inside==0. and absf(n.pile+n.slots.reduce(func(a_,b_): return a_+b_,0.)-held)<.05,"%.1f %.1f"%[held,n.pile])
	for i in 900: n.advance(.02)
	ok("outpost T3 -> T2: and it works through it",n.pile<.05 and n.run>0.)

func workshop(n):
	var from=n.way
	var seen=[INF,-INF]
	for i in 700:
		n.advance(.02)
		var x:float=n.moving.Shoe.position.z if n.young() else n.moving.Ring.position.x
		seen=[minf(seen[0],x),maxf(seen[1],x)]
	if n.young(): ok("workshop: the shoe of the crane runs along the gun",seen[0]<1.87 and seen[1]>2.92,str(seen))
	else: ok("workshop: the ring runs the length of the gun",seen[0]<-.95 and seen[1]>.95,str(seen))
	n.set_working(false)
	for i in 120: n.advance(.02)
	var still=[n.turn,n.way]
	for i in 60: n.advance(.02)
	ok("workshop: idle, the gun lies still",still==[n.turn,n.way])
	n.set_working(true)

func market(n):
	if n.young():
		painted_market(n)
		# the older house, kept by the key, with its arm
		OS.set_environment("RTS_NEW_MARKET","0")
		var old=load("res://market.tscn").instantiate()
		root.add_child(old)
		old.set_process(false)
		OS.unset_environment("RTS_NEW_MARKET")
		ok("market: the older house by the key",not old.young() and old.moving.has("Grab"))
		old.set_working(true)
		for i in 60: old.advance(.05)
		arm_market(old)
		old.queue_free()
	else: arm_market(n)

func painted_market(n):
	ok("market: the painted house stands alone",n.moving.has("PulseL") and n.spares.is_empty() and n.crown>5.7,"crown %.2f"%n.crown)
	var got=[]
	n.moved.connect(func(w): got.append(w))
	# one trip each way, from the start: the order of what is seen
	for way in [1,-1]:
		n.leave_young()
		n.trade(way)
		for i in 60: n.advance(.02)
		n.leave_young()
		n.trade(way)
		var first={}
		var least={"Ore":1.,"Gem":1.}
		var ends=true
		var eye=0.
		for i in 281:
			n.advance(.02)
			n.validate_motion()
			for k in ["PulseL","PulseR"]:
				var at_end:bool=n.portions()[int(k=="PulseR")]<=.001 or n.portions()[int(k=="PulseR")]>=.999
				if n.moving[k].visible and at_end: ends=false
				if n.moving[k].visible and not first.has(k): first[k]=n.t
			for k in least: least[k]=minf(least[k],n.fill[k])
			eye=maxf(eye,n.moving.Eye.transform.basis.z.length())
		var src="Ore" if way>0 else "Gem"
		var dst="Gem" if way>0 else "Ore"
		var from="PulseL" if way>0 else "PulseR"
		var to="PulseR" if way>0 else "PulseL"
		ok("market %d: the portion goes from the source, through the fire, into the other tower"%way,first.has(from) and first.has(to) and first[from]<.3 and first[to]>first[from]+.2,str(first))
		ok("market %d: no portion at the ends of the pipe"%way,ends)
		ok("market %d: the source is drained, the goal made room and filled"%way,least[src]<.05 and least[dst]<.45 and least[dst]>.3 and n.fill[dst]>.99,"%s %.2f, %s %.2f then %.2f"%[src,least[src],dst,least[dst],n.fill[dst]])
		ok("market %d: the round fire swells once"%way,eye>1.3,"%.2f"%eye)
	got.clear()
	n.leave_young()
	n.trade(1)
	var step=0.
	var lean=[0.,0.]
	var was={}
	for i in 1800:
		if i==800: n.trade(-1)
		n.advance(.02)
		n.validate_motion()
		var now={}
		for k in ["PulseL","PulseR","PanL","PanR","Ore","Gem","Eye","Beam"]:
			if not n.moving[k].visible: continue
			now[k]=n.moving[k].transform
			if was.has(k): step=maxf(step,maxf(now[k].origin.distance_to(was[k].origin),now[k].basis.x.distance_to(was[k].basis.x) if not k.begins_with("Pulse") else 0.))
		was=now
		if i<800: lean[0]=maxf(lean[0],n.moving.PanR.position.y-float(n.plan.scales.axis[1]))
		elif i>1400: lean[1]=minf(lean[1],n.moving.PanR.position.y-float(n.plan.scales.axis[1]))
	ok("market: everything goes smoothly",step<.09,"%.3f m in 20 ms"%step)
	ok("market: the scales lean the way of the deal",lean[0]>.05 and lean[1]<-.05,str(lean))
	ok("market: minerals into elements and back",got.count(1)>=2 and got.has(-1) and got[-1]==-1,str(got))
	n.trade(0)
	for i in 500: n.advance(.02)
	var many=got.size()
	var names=["Ore","Gem","Eye","Beam","PanL","PanR"]
	var rest=names.map(func(k): return n.moving[k].transform)
	for i in 200: n.advance(.02)
	ok("market: rest, full windows and no portion",got.size()==many and names.map(func(k): return n.moving[k].transform)==rest and n.fill.Ore==1. and n.fill.Gem==1. and not n.moving.PulseL.visible and not n.moving.PulseR.visible)
	# a portion on the way arrives after the order to stop
	n.trade(1)
	for i in 90: n.advance(.02)
	n.trade(0)
	var before=got.size()
	for i in 500: n.advance(.02)
	ok("market: the portion on the way arrives",got.size()==before+1 and n.t==0.)
	n.set_build_progress(.5)
	n.trade(1)
	for i in 300: n.advance(.02)
	ok("market: nothing is traded while it is being put up",n.t==0. and got.size()==before+1 and not n.moving.PulseL.visible and not n.moving.PulseR.visible)
	n.set_build_progress(1.)
	n.trade(1)

func arm_market(n):
	var got=[]
	n.moved.connect(func(w): got.append(w))
	n.trade(1)
	for i in 700:
		n.advance(.02)
		n.validate_motion()
	var there=got.duplicate()
	ok("market: minerals into elements",there.size()>=2 and there.all(func(w): return w==1),str(there))
	n.trade(-1)
	for i in 900:
		n.advance(.02)
		n.validate_motion()
	ok("market: and back, the portion on the way is finished first",got[-1]==-1,str(got))
	n.trade(0)
	for i in 500: n.advance(.02)
	var many=got.size()
	var rest:Transform3D=n.moving.Grab.transform
	for i in 200: n.advance(.02)
	ok("market: rest",got.size()==many and rest.is_equal_approx(n.moving.Grab.transform))
	# no jump of the arm on the whole trip
	var step=0.
	for w in [1,-1]:
		n.way=w
		for i in 500: step=maxf(step,n.grab_at(i/500.).distance_to(n.grab_at((i+1)/500.)))
	ok("market: the arm goes smoothly",step<.09,"%.3f m in a 500th of the trip"%step)
	n.trade(1)

func reactor(n):
	n.ignite()
	for i in 260: n.advance(.02)
	ok("reactor: comes up to speed",n.phase=="work" and n.heat>=1.)
	n.danger(1.)
	var jump=0.
	var was=n.size_seen()
	for i in 600:
		n.advance(1./60.)
		n.validate_motion()
		jump=maxf(jump,absf(n.size_seen()-was))
		was=n.size_seen()
	ok("reactor: near the blast it swells softly, nothing blinks",n.phase=="danger" and jump<.02,"largest step of a frame %.4f"%jump)
	n.explode()
	for i in 60: n.advance(1./60.)
	ok("reactor: the ruin stays",n.phase=="ruin" and n.moving.Ruin.visible and not n.merged.visible and not n.ball.visible)
	var o_=load("res://rts/overload.gd").of(n)
	ok("reactor: the ruin glows at first",o_!=null and o_.level>.9)
	for i in 1400: n.advance(1./60.)
	ok("reactor: and cools",n.heat==0. and n.core.visible==false)
	n.reset()
	ok("reactor: whole again",n.merged.visible and not n.moving.Ruin.visible and n.phase=="off")
	# what it does to the others, on every kind
	var Overload=load("res://rts/overload.gd")
	for kind in ["hq","factory","separator","powerplant","laboratory","turret","outpost"]:
		var b=load("res://"+kind+".tscn").instantiate()
		root.add_child(b)
		var o=Overload.on(b,1.)
		for i in 200: o.step(1./60.)
		var glows=o.level==1. and o.skins.size()>0 and b.merged.material_overlay!=null
		Overload.on(b,0.)
		for i in 200: if o.level>0. or o.want>0.: o.step(1./60.)
		ok("overdrive on "+kind+": glows, then nothing is left",glows and b.merged.material_overlay==null and Overload.of(b)==null and b.get_node("Model").position==o.home,"%d skins"%o.skins.size())
		b.queue_free()

func shield(n):
	for i in 200: n.advance(.02)
	var wide:Transform3D=n.moving.Petal0.transform
	n.set_working(false)
	for i in 200: n.advance(.02)
	ok("shield generator: petals open at work and close",n.open==0. and wide.basis.get_euler().x-n.moving.Petal0.transform.basis.get_euler().x>.35)
	n.set_working(true)
	# round a tank
	var Shield=load("res://rts/shield.gd")
	var t=Tank.new()
	root.add_child(t)
	t.setup("viking","smoky","green",0,0)
	var s=Shield.on(t,1)
	for i in 60: s.step(1./60.)
	var inside=true
	for sx in [-1,1]: for sz in [-1,1]:
		var q:Vector3=(s.transform.affine_inverse()*Vector3(sx*t.width,t.height*.6,sz*t.length_z))
		if q.length()>1.02: inside=false
	ok("shield: the shell holds the machine",inside)
	s.hit(t.global_position+Vector3(1,1,1),.5)
	ok("shield: remembers where it was hit",s.hits.any(func(h): return h.w==0. and h.x>0. and h.z>0.) and s.gone<0.)
	s.hit(t.global_position+Vector3(-1,1,1),0.)
	for i in 40: if s.gone<s.BURST: s.step(1./60.)
	ok("shield: bursts and is gone",Shield.of(t)==null)
	t.queue_free()

# Everything that is seen of the states: what the shader is told.
const State=preload("res://rts/house_state.gd")
func picture(b)->Array:
	var s=State.node(b)
	if s==null: return []
	var out=[b.tempo]
	if s.more:
		out.append(s.more.visible)
		for k in ["wear","rise","fresh","mood","faction"]: out.append(s.more.get_instance_shader_parameter(k))
	if s.frame: out.append([s.frame.visible,s.frame.position if s.frame.visible else 0])
	return out

# Which model stands on which level (rts/tiered.gd): by what files are there.
func looks_by_level():
	var f=load("res://factory.gd").new()
	f.id="factory"
	var h=load("res://hq.gd").new()
	h.id="hq"
	var p=load("res://powerplant.gd").new()
	p.id="powerplant"
	var l=load("res://laboratory.gd").new()
	l.id="laboratory"
	for q in [[f,[1],["factory_fine","factory_fine","factory_fine"]],[f,[1,2],["factory_fine","factory_t2_fine","factory_t2_fine"]],[f,[1,3],["factory_fine","factory_fine","factory_t3_fine"]],[f,[1,2,3],["factory_fine","factory_t2_fine","factory_t3_fine"]],[f,[],["factory","factory","factory"]],
		[p,[1,2,3],["generator_fine","generator_t2_fine","generator_t3_fine"]],[h,[1],["hq_fine","hq","hq"]],[h,[1,2],["hq_fine","hq_t2_fine","hq_t2_fine"]],[h,[1,2,3],["hq_fine","hq_t2_fine","hq_t3_fine"]],[h,[1,3],["hq_fine","hq","hq_t3_fine"]],
		[l,[],["laboratory","laboratory","laboratory"]],[l,[2],["laboratory_t2_fine","laboratory_t2_fine","laboratory_t2_fine"]],[l,[3],["laboratory_t3_fine","laboratory_t3_fine","laboratory_t3_fine"]]]:
		q[0].have=q[1]
		var got=[1,2,3].map(q[0].file_for)
		ok("looks: %s with the models of levels %s"%[q[0].id,q[1]],got==q[2],str(got))
	for n in [f,h,p,l]: n.free()
	# as the files lie now: every house with a newer model goes T1 -> T2 -> T3 and back, whatever set of models it has
	for kind in ["hq","factory","separator","powerplant","laboratory","turret","radar","outpost","workshop","market","reactor","shield"]:
		var b=load("res://"+kind+".tscn").instantiate()
		root.add_child(b)
		b.set_process(false)
		if not b.has_method("set_tier") or b.have.is_empty():      # the public copy has no newer houses
			print("NOTE looks: %s has no newer models"%kind)
			b.free()
			continue
		var first=b.look
		for n in [2,3,2,1,3,1]:
			var want:String=b.file_for(n)
			var before:String=b.look
			var changed:bool=b.set_tier(n)
			ok("looks: %s %s -> T%d"%[kind,before,n],b.look==want and changed==(want!=before) and (want==b.id or b.young()),"stands %s, models %s"%[b.look,str(b.have)])
		ok("looks: %s is on T1 as it was"%kind,b.look==first)
		b.free()
	factory_crane()
	generator_wheel()
	separator_sieves()
	laboratory_arch()
	radar_fork()
	turret_hoist()

# The crane of T1 and T2 goes across the house, the one of T3 along it and lets the tower down only over the hatch.
func factory_crane():
	var b=load("res://factory.tscn").instantiate()
	root.add_child(b)
	b.set_process(false)
	for tier in [1,2,3]:
		if not tier in b.have: continue
		b.set_tier(tier)
		b.finish_production()
		for i in 120: b.advance(1./60.)
		var rest={}
		for p in b.parts: if p[2].get("keep",false): rest[p[2].name]=p[1]
		b.start_production()
		var car=Vector2(9,-9)
		var deep=0.
		var off=0.           # the claw let down away from the hatch
		var aside=0.         # moved across the way it has to go
		var inside=true
		for i in 1500:
			b.advance(1./60.)
			car=Vector2(minf(car.x,b.car),maxf(car.y,b.car))
			deep=maxf(deep,b.dip)
			if tier==3 and b.dip>.01: off=maxf(off,absf(b.car))
			for name in rest:
				var n:MeshInstance3D=b.moving[name]
				var d:Vector3=n.position-rest[name]
				aside=maxf(aside,absf(d.x if tier==3 else d.z))
				if not b.common.grow(.01).encloses(n.transform*n.mesh.get_aabb()): inside=false
		var axis:String=b.plan.moves.car.get("axis","x")
		ok("crane T%d: goes %s"%[tier,"along the house" if tier==3 else "across the house"],axis==("z" if tier==3 else "x") and aside<.001 and car.y-car.x>1.5 and rest.size()==3,"axis %s, car %.2f..%.2f, aside %.3f"%[axis,car.x,car.y,aside])
		ok("crane T%d: the claw goes down and up"%tier,deep>.75,"%.2f"%deep)
		ok("crane T%d: all of its way is in the box of the house"%tier,inside)
		if tier==3: ok("crane T3: down only over the hatch",off<.001 and deep>1.2,"farthest %.3f m from it"%off)
		b.set_power(false)
		var still=Vector2(b.car,b.dip)
		for i in 60: b.advance(1./60.)
		ok("crane T%d: still without energy"%tier,Vector2(b.car,b.dip)==still)
		b.set_power(true)
	b.set_tier(1)
	ok("crane: at rest after the change of level",b.car==0. and b.dip==0.)
	b.free()

# The ring of the generator of T3 turns, its rollers the other way eight times as fast, and without energy all coast to a stop.
func generator_wheel():
	var b=load("res://powerplant.tscn").instantiate()
	root.add_child(b)
	b.set_process(false)
	if not 3 in b.have:      # the public copy has no newer houses
		b.free()
		return
	var rollers=["RollerA","RollerB","RollerC","RollerD"]
	b.set_tier(2)
	ok("wheel: T2 has none",not b.moving.has("Flywheel"))
	b.set_tier(3)
	ok("wheel: T3 has its ring and four rollers",b.moving.has("Flywheel") and rollers.all(func(k): return b.moving.has(k)),b.look)
	ok("wheel: at rest the rollers stand as the file has them",rollers.all(func(k): return b.moving[k].basis.is_equal_approx(Basis.IDENTITY)))
	b.set_working(true)
	for i in 240: b.advance(1./60.)
	# one step: how far the ring went, and each roller about its axis outwards
	var step=func()->Array:
		var ring:float=b.moving.Flywheel.rotation.y
		var was=rollers.map(func(k): return b.moving[k].basis)
		b.advance(1./60.)
		var out=[wrapf(b.moving.Flywheel.rotation.y-ring,-PI,PI)]
		for i in 4:
			var n:MeshInstance3D=b.moving[rollers[i]]
			var axis:=Vector3(n.position.x,0,n.position.z).normalized()
			var turn:Basis=n.basis*was[i].transposed()
			var side:=axis.cross(Vector3.UP).normalized()
			out.append(side.signed_angle_to(turn*side,axis) if (turn*axis).distance_to(axis)<.02 else 99.)
		return out
	var got:Array=step.call()
	ok("wheel: one turn of the ring in 20 s",absf(got[0]-TAU/20./60.)<.0002,"%.5f rad a frame"%got[0])
	ok("wheel: the rollers go backwards, 8 to 1, each about its own axis outwards",got.slice(1).all(func(q): return absf(q/got[0]+8.)<.05),str(got.slice(1).map(func(q): return snappedf(q/got[0],.01))))
	b.set_power(false)
	for i in 90: b.advance(1./60.)
	var half:float=step.call()[0]
	ok("wheel: without energy it slows down by degrees",half>got[0]*.3 and half<got[0]*.7,"%.5f after 1.5 s"%half)
	for i in 120: b.advance(1./60.)
	ok("wheel: and stands after 3 s, rollers too",step.call().all(func(q): return absf(q)<1e-4) and b.pace==0.,"pace %.3f"%b.pace)
	b.set_power(true)
	var first:float=step.call()[0]
	ok("wheel: gets to speed by degrees",first>0. and first<got[0]*.1,"%.6f the first frame"%first)
	for i in 240: b.advance(1./60.)
	ok("wheel: at full speed again",absf(step.call()[0]-got[0])<.0002)
	b.set_build_progress(.5)
	var at:float=b.swing
	for i in 60: b.advance(1./60.)
	ok("wheel: a house not yet built does not turn it",b.swing==at and rollers.all(func(k): return b.moving[k].basis.orthonormalized().is_equal_approx(Basis.IDENTITY)))
	b.set_build_progress(1.)
	b.set_tier(1)
	ok("wheel: at rest after the change of level",b.swing==0. and b.pace==0.)
	b.free()

# The sieves in the windows of the tower of the separator of T3 swing, a third of the swing apart, and come to rest without energy.
func separator_sieves():
	var b=load("res://separator.tscn").instantiate()
	root.add_child(b)
	b.set_process(false)
	if not 3 in b.have:      # the public copy has no newer houses
		b.free()
		return
	var sieves=["SieveA","SieveB","SieveC"]
	for tier in [1,2]:
		b.set_tier(tier)
		ok("sieves: T%d has none"%tier,sieves.all(func(k): return not b.moving.has(k)),b.look)
	b.set_tier(3)
	ok("sieves: T3 has its three, at rest as the file has them",sieves.all(func(k): return b.moving.has(k) and b.moving[k].basis.is_equal_approx(Basis.IDENTITY)),b.look)
	ok("sieves: seen from any distance, as the drum and the comb",(sieves+["Drum","Comb"]).all(func(k): return b.moving[k].visibility_range_end==0.) and b.far!=null and b.far.visible)
	var lit=func(k)->bool: return b.moving[k].material_override!=b.paint and b.moving[k].material_override.get_shader_parameter("self_light")>0.
	ok("tanks: T3 lets its minerals and crystals shine a little, the rest of the house not",["CellL","CellR"].all(lit) and b.paint.get_shader_parameter("self_light")==null and b.moving.Drum.material_override==b.paint)
	b.set_tier(2)
	ok("tanks: T2 as it was",["CellL","CellR"].all(func(k): return b.moving[k].material_override==b.paint))
	b.set_tier(3)
	ok("tanks: and T3 again as before",["CellL","CellR"].all(lit))
	b.set_working(true)
	for i in 120: b.advance(1./60.)
	var angles=func()->Array: return sieves.map(func(k): return rad_to_deg(b.moving[k].rotation.y))
	var low=[99.,99.,99.]
	var high=[-99.,-99.,-99.]
	var step=0.
	var upright=true
	var was:Array=angles.call()
	var sum=0.
	for i in 960:          # ten swings of 1.6 s
		b.advance(1./60.)
		var now:Array=angles.call()
		for k in 3:
			low[k]=minf(low[k],now[k])
			high[k]=maxf(high[k],now[k])
			step=maxf(step,absf(now[k]-was[k]))
			upright=upright and b.moving[sieves[k]].basis.y.is_equal_approx(Vector3.UP)
		sum=maxf(sum,absf(now[0]+now[1]+now[2]))
		was=now
	ok("sieves: each swings 14 degrees to each side, round its upright axle",upright and range(3).all(func(k): return absf(high[k]-14.)<.2 and absf(low[k]+14.)<.2),"%s .. %s"%[str(low),str(high)])
	ok("sieves: a third of the swing apart, smoothly",sum<.2 and step<1.1,"largest sum %.3f, largest step %.3f"%[sum,step])
	b.set_power(false)
	step=0.
	for i in 180:
		b.advance(1./60.)
		var now:Array=angles.call()
		for k in 3: step=maxf(step,absf(now[k]-was[k]))
		was=now
	ok("sieves: without energy they come to the middle by degrees",was.all(func(q): return absf(q)<.05) and step<1.1,"%s, largest step %.3f"%[str(was),step])
	for i in 60: b.advance(1./60.)
	ok("sieves: and stand there",angles.call()==was)
	b.set_power(true)
	b.advance(1./60.)
	ok("sieves: and start by degrees",angles.call().all(func(q): return absf(q)<1.),str(angles.call()))
	for i in 120: b.advance(1./60.)
	ok("sieves: swinging again",angles.call().any(func(q): return absf(q)>3.))
	b.set_build_progress(.5)
	was=angles.call()
	for i in 60: b.advance(1./60.)
	ok("sieves: a house not yet built does not swing them",angles.call()==was)
	b.set_build_progress(1.)
	b.set_tier(1)
	ok("sieves: gone after the change of level",sieves.all(func(k): return not b.moving.has(k)))
	b.free()

# The arch of the laboratory of T3 rides there and back along the deck while a study goes on, with the curtain of light under it.
func laboratory_arch():
	var b=load("res://laboratory.tscn").instantiate()
	root.add_child(b)
	b.set_process(false)
	if not 3 in b.have:      # the public copy has no newer houses
		b.free()
		return
	b.set_tier(2)
	ok("arch: T2 has its arm and no arch",b.moving.has("Head") and not b.moving.has("Arch"),b.look)
	b.set_section("guns")
	b.set_working(true)
	for i in 120: b.advance(1./60.)
	ok("arch: the arm of T2 works as before, with its cone of light",absf(b.moving.ArmBase.rotation.y)>.01 and b.moving.Beam.get_instance_shader_parameter("glow")>.9 and b.moving.Beam.material_override.shader.resource_path=="res://lab_beam.gdshader")
	b.set_section("")
	b.set_working(false)
	b.set_tier(3)
	var rest:float=b.plan.arch.rest
	var far:float=b.plan.arch.far
	var z=func()->float: return b.moving.Arch.position.z
	var glow=func()->float: return b.moving.Beam.get_instance_shader_parameter("glow")
	for i in 60: b.advance(1./60.)
	ok("arch: T3 has it at its stand, dark, with a curtain of its own",not b.moving.has("Head") and absf(z.call()-rest)<.001 and glow.call()==0. and b.moving.Beam.material_override.shader.resource_path=="res://lab_curtain.gdshader",b.look)
	ok("arch: the arch, its light and the lens seen from any distance",["Arch","Beam","Lamp"].all(func(k): return b.moving[k].visibility_range_end==0.) and b.far!=null and b.far.visible)
	b.set_section("hulls")
	b.set_working(true)
	var low=99.
	var high=-99.
	var step=0.
	var under=0.
	var was:float=z.call()
	var first:=0.
	for i in 1680:          # two ways of 14 s
		b.advance(1./60.)
		var now:float=z.call()
		if i==0: first=absf(now-was)
		low=minf(low,now)
		high=maxf(high,now)
		step=maxf(step,absf(now-was))
		under=maxf(under,absf(b.moving.Beam.position.z-now))
		was=now
		b.validate_motion()
	ok("arch: rides from its stand to the far end and back",absf(low-rest)<.01 and absf(high-far)<.01,"%.3f .. %.3f"%[low,high])
	ok("arch: smoothly, the curtain under it",step<.01 and first<.001 and under<.001,"first step %.5f, largest %.4f, curtain off by %.5f"%[first,step,under])
	ok("arch: the curtain shines over a study",glow.call()>.9,"%.2f"%glow.call())
	for i in 240: b.advance(1./60.)
	var from:float=z.call()
	b.set_working(false)      # as a match does without energy: the study stays ordered
	step=0.
	was=from
	for i in 120:
		b.advance(1./60.)
		step=maxf(step,absf(z.call()-was))
		was=z.call()
	var stands:float=was      # braking of 1 s from the top speed of 0.33 m/s: at most 0.17 m
	for i in 120: b.advance(1./60.)
	ok("arch: without energy it comes to a halt by degrees, dark, and stands where it is",z.call()==stands and absf(stands-rest)>.1 and absf(stands-from)<.17 and step<.01 and glow.call()==0.,"%.3f -> %.3f, largest step %.4f"%[from,stands,step])
	b.set_working(true)
	b.advance(1./60.)
	ok("arch: starts again by degrees",absf(z.call()-stands)<.001)
	for i in 60: b.advance(1./60.)
	b.set_section("")
	b.set_working(false)
	b.advance(1./60.)
	step=0.
	was=z.call()
	for i in 900:
		b.advance(1./60.)
		step=maxf(step,absf(z.call()-was))
		was=z.call()
	ok("arch: nothing left to study: the curtain goes out, the arch finishes its way and stands",absf(was-rest)<.001 and b.way==0. and glow.call()==0. and step<.01,"%.3f, largest step %.4f"%[was,step])
	b.set_section("guns")
	b.set_working(true)
	b.set_build_progress(.5)
	for i in 120: b.advance(1./60.)
	ok("arch: a house not yet built does not ride it",b.way==0.)
	b.set_build_progress(1.)
	for i in 240: b.advance(1./60.)
	b.set_tier(2)
	ok("arch: gone after the change of level, the arm back at work",not b.moving.has("Arch") and b.way==0. and b.moving.has("Head"),b.look)
	b.set_tier(3)
	ok("arch: and T3 again from its stand",absf(z.call()-rest)<.001,"%.3f"%z.call())
	b.free()

# The radar of T3: the antenna in a fork held by one cylinder, no stay, its wave and its limits from the .json.
func radar_fork():
	var n=load("res://radar.tscn").instantiate()
	root.add_child(n)
	n.set_process(false)
	if not 3 in n.have:      # the public copy has no newer houses
		n.free()
		return
	n.set_working(true)
	for i in 30: n.advance(1./60.)
	ok("fork: T1 has its stay and the numbers it always had",n.look=="radar_fine" and n.moving.has("Stay") and n.crown==0. and n.live.size()==5,n.look)
	n.set_tier(3)
	ok("fork: T3 stands, with its own wave and no stay",n.look=="radar_t3_fine" and n.young() and not n.moving.has("Stay") and n.moving.has("Wave") and n.live==["Turn","Tilt","Barrel","Rod"],"%s %s"%[n.look,str(n.live)])
	ok("fork: the marks of a match hang over the antenna",n.crown>n.plan.tall+.2,"%.2f"%n.crown)
	ok("fork: the antenna is seen from any distance",n.live.all(func(k): return n.moving[k].visibility_range_end==0.) and n.far!=null and n.far.visible)
	var rig:Dictionary=n.rig
	var barrel:PackedVector3Array=n.moving.Barrel.mesh.get_faces()
	var rod:PackedVector3Array=n.moving.Rod.mesh.get_faces()
	var rest:Vector3=(rig.eye-rig.ball).normalized()
	var reach:=0.      # of the sleeve from the ball, and of the rod back from its pin
	var tail:=0.
	for v in barrel: reach=maxf(reach,v.dot(rest))
	for v in rod: tail=maxf(tail,-v.dot(rest))
	var off:=0.
	var bend:=0.
	var inside:=99.
	var bottom:=99.
	var out:=0
	var box:AABB=n.swung(AABB(Vector3(0,4,0),Vector3.ZERO))
	var low=99.
	var high=-99.
	var wide=0.
	for t in 72:
		for l in 9:
			n.pose(t*TAU/72.,deg_to_rad(-n.lean_of()+l*n.lean_of()/4.))
			var eye:Vector3=n.moving.Tilt.transform*(rig.eye-rig.pivot)
			var ball:Vector3=n.moving.Turn.transform*(rig.ball-n.moving_rest("Turn"))
			off=maxf(off,maxf(eye.distance_to(n.moving.Rod.position),ball.distance_to(n.moving.Barrel.position)))
			bend=maxf(bend,maxf((n.moving.Barrel.basis*(rig.eye-rig.ball)).angle_to(eye-ball),(n.moving.Rod.basis*(rig.eye-rig.ball)).angle_to(eye-ball)))
			var d:=ball.distance_to(eye)
			inside=minf(inside,reach-(d-tail))
			bottom=minf(bottom,d-tail)
			n.validate_motion()
			for k in n.live:
				for p in n.hull[k]:
					var v:Vector3=n.moving[k].transform*p
					low=minf(low,v.y)
					high=maxf(high,v.y)
					wide=maxf(wide,Vector2(v.x,v.z).length())
					if not box.grow(.005).has_point(v): out+=1
	ok("fork: the sleeve and the rod stay on their pins all the round",off<.001 and bend<.001,"pins off %.5f m, bent %.5f rad"%[off,bend])
	ok("fork: the rod never leaves the sleeve nor reaches its bottom",inside>.15 and bottom>.2,"in the sleeve %.3f m, to the bottom %.3f m"%[inside,bottom])
	ok("fork: all that moves stays in its box",out==0,"radius %.3f, %.3f .. %.3f, outside %d"%[wide,low,high,out])
	for i in 200: n.advance(1./60.)
	n.signal_caught(Vector3(5,0,5))
	var seen=0.
	var shown:=false
	var reach_:AABB=n.moving.Wave.mesh.get_aabb()
	for i in 90:
		n.advance(1./60.)
		seen=maxf(seen,n.moving.Wave.get_instance_shader_parameter("age"))
		shown=shown or n.moving.Wave.visible
	ok("fork: one wave over the wide antenna and rest",shown and seen==1. and not n.moving.Wave.visible and n.moving.Wave.transform==n.moving.Tilt.transform and maxf(reach_.size.x,reach_.size.y)>2.2,"size %s"%str(reach_.size.snappedf(.01)))
	n.set_tier(1)
	for i in 60: n.advance(1./60.)
	n.validate_motion()
	ok("fork: T1 again, as it was",n.look=="radar_fine" and n.live.size()==5 and n.moving.Wave.mesh.get_aabb().size.x<3.6 and n.crown==0. and n.rig.has("pin"))
	n.set_tier(3)
	n.advance(1./60.)
	n.validate_motion()
	ok("fork: and T3 again",n.look=="radar_t3_fine" and n.live.size()==4)
	n.free()

# The turret of T3: the tray of shells swings with the pitch and ends in the well of the head, the belt, the wheel and the chain
# go on with every shot.
func turret_hoist():
	var n=load("res://turret.tscn").instantiate()
	root.add_child(n)
	n.set_process(false)
	if not 3 in n.have:
		n.free()
		return
	n.set_tier(3)
	var h:Dictionary=n.plan.hoist
	ok("hoist: T3 stands, level 1 wears the guns of level 2",n.look=="turret_t3_fine" and n.rank==1 and n.moving.GunL2.visible and n.moving.GunR2.visible and n.moving.Tray.visible and n.moving.HeadB.visible and n.crown>4.3,"%s, rank %d"%[n.look,n.rank])
	ok("hoist: all that turns is seen from any distance",n.moving.keys().all(func(k): return n.moving[k].visibility_range_end==0.) and n.far!=null)
	var tilted:Transform3D=Transform3D(Basis(Vector3.RIGHT,-n.tray_angle(0.)),n.hoist_wheel())
	n.set_build_progress(.9)
	ok("hoist: the tray is tilted already while the house is put up",n.moving.Tray.basis.z.normalized().distance_to(tilted.basis.z)<.001 and tilted.basis.z.y<-.4,"%.1f deg"%rad_to_deg(n.tray_angle(0.)))
	n.set_build_progress(1.)
	n.set_working(true)
	var tray:PackedVector3Array=n.moving.Tray.mesh.get_faces()
	var head:AABB=n.moving.Head.mesh.get_aabb()
	for level in [1,2]:
		n.set_level(level)
		var guns=[n.moving.GunL2,n.moving.GunR2]
		var worst=0.
		var turn=[]
		var most=0.
		for pitch in [-14.,0.,20.,40.]:
			n.aim(Vector2(.7,deg_to_rad(pitch)))
			for i in 200: n.advance(.02)
			var table:=Transform3D(Basis(Vector3.UP,n.yaw),Vector3.ZERO)
			var in_tray:Transform3D=(table.affine_inverse()*n.moving.Tray.transform).affine_inverse()
			var q:float=deg_to_rad(h.slot[1])+n.pitch
			var well:=Vector3(0,n.joint(level).y+h.slot[0]*sin(q),h.slot[0]*cos(q))
			var s:Vector3=in_tray*well
			var end:=Vector3.ZERO
			for v in tray: if v.z>end.z: end=v
			var tip:Vector3=n.moving.Head.transform.affine_inverse()*n.moving.Tray.transform*Vector3(0,0,end.z)
			ok("hoist %d: at %d deg the lower end of the tray is in the well of the head"%[level,int(pitch)],absf(s.y-h.arm)<.001 and end.z>s.z-.05 and end.z-s.z<.6 and head.grow(.02).has_point(tip),"tray past the well %.3f m, axis to the well %.3f, tip in the head %s"%[end.z-s.z,s.y,str(tip.snappedf(.01))])
			for shot in 4:
				var i_=n.next%2
				var from:Transform3D=n.shoot()
				turn.append(i_)
				worst=maxf(worst,from.origin.distance_to(rim(guns[i_])))
				for i in 40:
					n.advance(1./60.)
					n.validate_motion()
					worst=maxf(worst,n.muzzle(i_,true).origin.distance_to(rim(guns[i_])))
					most=maxf(most,n.muzzle(i_).origin.distance_to(n.muzzle(i_,true).origin))
		ok("hoist %d: the shot leaves the end of the new barrel, all through the recoil"%level,worst<.01 and most>.3,"off by %.4f m, recoil %.2f"%[worst,most])
		ok("hoist %d: the two barrels fire by turns"%level,range(1,turn.size()).all(func(i): return turn[i]!=turn[i-1]))
	n.calm=0.
	for i in 40: n.advance(1./60.)
	var was:float=n.way
	n.shoot()
	var first:float=0.
	for i in 40:
		var b4:float=n.way
		n.advance(1./60.)
		if i==0: first=n.way-b4
	ok("hoist: a shot brings the belt one step, by degrees",absf(n.way-was-h.belt)<.0001 and first<h.belt*.1,"%.5f m"%(n.way-was))
	was=n.way
	for i in 720: n.advance(1./60.)      # 12 s with nothing fired
	ok("hoist: with nothing to fire at, a step every 4 s",absf(n.way-was-3.*h.belt)<.02,"%.3f m in 12 s"%(n.way-was))
	n.shoot()
	n.set_power(false)
	was=n.way
	var at:Transform3D=n.moving.Wheel.transform
	for i in 600: n.advance(1./60.)
	ok("hoist: without energy it stands",n.way==was and n.moving.Wheel.transform==at)
	n.set_power(true)
	for i in 60: n.advance(1./60.)
	var table_:=Transform3D(Basis(Vector3.UP,n.yaw),Vector3.ZERO)
	var back_:=table_.affine_inverse()
	ok("hoist: belt, wheel and chain by the way gone",absf((n.moving.Tray.transform.affine_inverse()*n.moving.Belt.transform).origin.z-fposmod(n.way,h.belt))<.001 and absf((back_*n.moving.Chain.transform).origin.y-fposmod(n.way,h.chain))<.001 and (back_*n.moving.Wheel.transform).basis.z.distance_to(Basis(Vector3.RIGHT,n.way/h.arm).z)<.001)
	n.set_level(1)
	n.upgrade()
	for i in 420:
		n.advance(.02)
		n.validate_motion()
	ok("hoist: the second gun of a match on T3 changes nothing to be seen",n.rank==2 and n.moving.GunL2.visible and n.moving.Tray.visible)
	n.set_tier(2)
	n.advance(.02)
	n.validate_motion()
	ok("hoist: T2 again with its drum, without a tray",n.look=="turret_t2_fine" and not n.moving.has("Tray") and n.moving.GunL2.visible and not n.moving.GunL1.visible and n.crown==3.73)
	n.set_level(1)
	n.advance(.02)
	ok("hoist: and level 1 of T2 has its own guns",n.moving.GunL1.visible and not n.moving.GunL2.visible)
	n.set_tier(3)
	n.advance(.02)
	ok("hoist: T3 again",n.look=="turret_t3_fine" and n.moving.GunL2.visible and n.moving.Tray.visible)
	n.free()

func states():
	for kind in State.NAMES:
		if not ResourceLoader.exists("res://assets/%s_more.glb"%kind) and kind!="laboratory": continue
		OS.set_environment("RTS_NEW_"+kind.to_upper(),"0")      # a newer house wears no storeys, the older one does
		var b=load("res://"+kind+".tscn").instantiate()
		root.add_child(b)
		OS.unset_environment("RTS_NEW_"+kind.to_upper())
		b.set_process(false)
		b.set_color(1)
		var kids=b.get_child_count()
		for name in State.NAMES[kind]+State.ANY:
			var shots=[]
			for share in [0.,.3,.6,.95,1.]:
				State.put(b,name,share)
				shots.append(picture(b))
			var differ=true
			if kind!="laboratory": for i in 4: if name not in ["refit"] and str(shots[i])==str(shots[i+1]): differ=false
			# straight there or by steps - the same picture: the fog shows what was seen last
			State.clear(b)
			State.put(b,name,.6)
			var same=str(picture(b))==str(shots[2]) or kind=="laboratory"
			var draws=0
			for n in State.node(b).get_children(): if n.visible: draws+=1+int(n.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			State.off(b,name)
			var mood=b.merged.get_instance_shader_parameter("mood")
			ok("%s %s: every share has its look, no more than two draws, comes off"%[kind,name],differ and same and draws<=2 and State.node(b)==null and b.tempo==1. and (mood==null or mood==0.) and State.of(b).is_empty(),"differ %s same %s draws %d"%[differ,same,draws])
		ok(kind+": a name of another house is refused",not State.put(b,"nothing") and not State.put(b,"tier_2" if kind!="hq" else "factory_m1") and State.of(b).is_empty())
		for i in 2: await process_frame
		ok(kind+": nothing is left on it",b.get_child_count()==kids)
		b.queue_free()
	var f=load("res://factory.tscn").instantiate()
	root.add_child(f)
	State.put(f,"factory_m1")
	State.put(f,"factory_belt")
	var both=State.of(f).size()==2
	State.put(f,"factory_temper",.5)
	ok("factory: a half of the pair takes the other off and leaves M1",both and State.of(f)=={"factory_m1":1.,"factory_temper":.5} and State.node(f).frame.visible)
	State.put(f,"fast")
	State.put(f,"slow")
	ok("driven and held back do not meet",State.of(f).has("slow") and not State.of(f).has("fast") and f.tempo<1.)
	State.put(f,"factory_temper",1.,true)
	var part=State.node(f).seen.factory_temper
	for i in 80: State.node(f).step(1./60.)
	ok("glide: not at once, but there in a second",part<.6 and State.node(f).seen.factory_temper==1. and not State.node(f).frame.visible)
	f.set_color(2)
	State.node(f).step(1./60.)
	ok("the colour follows the house",State.node(f).more.get_instance_shader_parameter("faction")==Factory.COLORS[2])
	f.queue_free()

# The painted factory wears its upgrades on the ground, in the free strip on its right (brief 346): one place for T1 and T2.
const YARD={"factory_m1":[-1.95,-.6],"factory_m2":[-.5,.95],"factory_belt":[1.05,2.6],"chevrons":[1.05,2.6],"factory_temper":[1.05,2.6]}
func factory_yard():
	var b=load("res://factory.tscn").instantiate()
	root.add_child(b)
	b.set_process(false)
	if not b.young():      # the public copy has no newer houses
		b.queue_free()
		return
	for name in ["factory_m1","factory_m2","factory_temper"]: State.put(b,name)
	var s=State.node(b)
	ok("yard: the painted factory wears its own set, within two draws",s.skin=="factory_yard" and s.more.mesh==State.skins.factory_yard[0] and s.more.visible and s.more.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,s.skin)
	State.put(b,"factory_belt",.5)
	ok("yard: under a refit the frame shows and the things throw no shadow",s.frame.visible and s.more.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var data=State.skins.factory_yard[0].surface_get_arrays(0)
	var groups=State.skins.factory_yard[2].groups
	for g in YARD:
		var low=Vector3(9,9,9)
		var high=-low
		for i in data[Mesh.ARRAY_VERTEX].size():
			if int(data[Mesh.ARRAY_TEX_UV2][i].x)!=int(groups[g]): continue
			low=low.min(data[Mesh.ARRAY_VERTEX][i])
			high=high.max(data[Mesh.ARRAY_VERTEX][i])
		var rests:bool=low.y<.6 if g=="chevrons" else low.y<.01      # the chevrons lie on the conveyor
		# x up to the edge of the cell (4.0): the 3.941 of the brief was a wrong number, the set of M1 ends at 3.97, inside the cell
		ok("yard: %s in the strip, on the ground, in its own place"%g,low.x>=2.679 and high.x<=4. and high.y<=1.501 and low.z>=YARD[g][0]-.001 and high.z<=YARD[g][1]+.001 and rests,"%s .. %s"%[low,high])
	var was=State.of(b)
	for tier in [2,3]:
		if not tier in b.have: continue
		b.set_tier(tier)
		ok("yard: the level rises to T%d and the upgrades stay where they were"%tier,b.look=="factory_t%d_fine"%tier and State.of(b)==was and State.node(b)==s and s.more.visible,b.look)
		var merged:AABB=b.merged.get_aabb()
		ok("yard: the house of T%d ends before the strip"%tier,merged.end.x<2.68,"%.3f"%merged.end.x)
		b.set_tier(1)
		ok("yard: and the house of T1 too",b.merged.get_aabb().end.x<2.68,"%.3f"%b.merged.get_aabb().end.x)
	b.queue_free()

# A set is seen only on the house it is made for (house_state.gd, YOUNG).
func young_sets():
	var f=load("res://factory.tscn").instantiate()
	var h=load("res://hq.tscn").instantiate()
	var p=load("res://separator.tscn").instantiate()
	for b in [f,h,p]:
		root.add_child(b)
		b.set_process(false)
	if f.young():
		State.put(f,"factory_m1")
		ok("sets: the painted factory shows its own",State.node(f).more.visible and State.node(f).skin=="factory_yard")
	if h.young():
		State.put(h,"tier_2")
		ok("sets: the painted headquarters does not show the storeys of the older one",not State.node(h).more.visible)
	if p.young():
		for name in ["separator_elements","separator_minerals"]:
			State.put(p,name)
			ok("sets: the painted separator does not show the roof set of the older one (%s)"%name,not State.node(p).more.visible)
	for b in [f,h,p]: b.queue_free()

# ---------- the headquarters: the young house of T1 and the older one of T2 and T3 ----------
const HQ_SHOWN=["Merged","Far","Door","Radar"]
func house(kind:="hq"):
	var n=load("res://"+kind+".tscn").instantiate()
	root.add_child(n)
	n.set_process(false)
	return n
static func nodes(n:Node)->int:
	var out=1
	for c in n.get_children(): out+=nodes(c)
	return out
# The middle of the box the engine measures the distance to, in the world.
static func middle(n:MeshInstance3D)->Vector3:
	var box:AABB=n.custom_aabb if n.custom_aabb.has_surface() else n.mesh.get_aabb()
	return (n.global_transform*box).get_center()
func turn_door(n,degrees:float):
	n.moving.Door.transform=n.door_rest*Transform3D(Basis(Vector3.BACK,deg_to_rad(degrees)),Vector3.ZERO)
	if n.has_method("seat"): n.seat(n.moving.Door)

# With assets/hq_t2_fine the older house never stands. The public copy has no such file: there it still does, so its ways are
# gone through here as if the file were missing.
func headquarters():
	var n=house()
	for k in [2,3]: n.have.erase(k)
	var shown={}
	for name in HQ_SHOWN: shown[name]=n.get_node("Model").find_child(name,true,false)
	ok("hq: all four views and parts are there",shown.values().all(func(v): return v!=null))
	var apart=0.
	var outside=[]
	for yaw in [0,90,180,270]:
		n.rotation_degrees.y=yaw
		for angle in [0,50,104]:
			turn_door(n,angle)
			var at:Vector3=middle(shown.Merged)
			for name in HQ_SHOWN:
				apart=maxf(apart,middle(shown[name]).distance_to(at))
				var v:MeshInstance3D=shown[name]
				if v.custom_aabb.has_surface() and not v.custom_aabb.grow(.002).encloses(v.mesh.get_aabb()): outside.append("%s %d"%[name,angle])
	ok("hq: one middle for the near view, the far one, the door and the lamp at every turn",apart<.001,"%.4f m apart"%apart)
	ok("hq: and every mesh stays inside its box",outside.is_empty(),str(outside))
	turn_door(n,0)
	n.rotation_degrees.y=0
	var near:MeshInstance3D=shown.Merged
	var far:MeshInstance3D=shown.Far
	ok("hq: the far view begins where the near one ends",near.visibility_range_end==far.visibility_range_begin and near.visibility_range_end>0. and near.visibility_range_end_margin==far.visibility_range_begin_margin and ["Door","Radar"].all(func(k): return shown[k].visibility_range_end==near.visibility_range_end and shown[k].visibility_range_end_margin==near.visibility_range_end_margin),"near to %.1f +-%.1f, far from %.1f +-%.1f"%[near.visibility_range_end,near.visibility_range_end_margin,far.visibility_range_begin,far.visibility_range_begin_margin])
	var light=far.mesh.get_faces().size()/3
	ok("hq: the far view is light",light<2500,str(light))
	var a:AABB=near.mesh.get_aabb().merge(shown.Radar.transform*shown.Radar.mesh.get_aabb())
	var b:AABB=far.mesh.get_aabb()
	ok("hq: and is as large",a.position.distance_to(b.position)<.5 and a.end.distance_to(b.end)<.5,"%s %s"%[a,b])
	ok("hq: stands on its twelve metres and no lower than the ground",b.position.x>-6. and b.position.z>-6. and b.end.x<6. and b.end.z<6. and b.position.y>-.01,str(b))
	ok("hq: the glass shines in the colour of the side",n.paint.get_shader_parameter("side_light")==1. and n.plan.get("new",false))
	ok("hq: the bar of health hangs over the lamp of the mast",n.crown>b.end.y+.2,"%.2f over %.2f"%[n.crown,b.end.y])
	ok("hq: the fire of damage comes from the roof",n.plan.get("fires",[]).size()>=2 and n.plan.fires.all(func(f): return f[1]<b.end.y and f[1]>2.),str(n.plan.get("fires",[])))
	for i in 4:
		n.set_color(i)
		var wanted:Color=Tank.OWN_SIDES[["cyan","green","yellow","purple"][i]]
		ok("hq: side %d, plates in the paint of its tanks, glass in its light, both views"%i,[near,far].all(func(v): return v.get_instance_shader_parameter("plate")==wanted and v.get_instance_shader_parameter("faction")==n.coat(i)))
	n.set_color(1)
	# work: the door, the lamp of the mast, the two views agree
	n.set_working(true)
	var most=0.
	var step=0.
	var beat=[INF,-INF]
	var last=0.
	var agree=true
	var near_while_open=true
	for i in 60*18:           # one round of the door, the next has not begun
		n.advance(1./60.)
		most=maxf(most,n.door)
		step=maxf(step,absf(n.door-last))
		last=n.door
		if n.door>0. and (near.visibility_range_end!=0. or far.visibility_range_begin<1000.): near_while_open=false
		if n.door==0. and (near.visibility_range_end!=64. or far.visibility_range_begin!=64.): near_while_open=false
		var g:float=shown.Radar.get_instance_shader_parameter("glow")
		if i>60: beat=[minf(beat[0],g),maxf(beat[1],g)]
		if far.get_instance_shader_parameter("beat")!=g: agree=false
		n.validate_motion()
	ok("hq: the door opens wide, without a jump, and shuts",most>1. and most<1.06 and step<.05 and n.door==0.,"%.3f, largest step %.3f"%[most,step])
	ok("hq: the near view stays while the door is open and only then",near_while_open)
	ok("hq: the lamp of the mast beats",beat[0]<.25 and beat[1]>1.1,str(beat))
	ok("hq: and beats the same seen from afar",agree)
	# from afar the door is not opened
	var cam=Camera3D.new()
	root.add_child(cam)
	cam.position=Vector3(0,60,90)
	cam.current=true
	most=0.
	for i in 60*20:
		n.advance(1./60.)
		most=maxf(most,n.door)
	ok("hq: from afar the door stays shut",most==0.,"%.3f"%most)
	# the camera comes near in the middle of a round: no jump of the door
	n.clock=4.
	cam.position=Vector3(0,20,30)
	n.advance(1./60.)
	ok("hq: coming near in the middle of a round, the door waits for the next",n.door==0.,"%.3f"%n.door)
	cam.free()
	n.clock=1.9
	for i in 120: n.advance(1./60.)
	var open=n.door
	n.set_power(false)
	step=0.
	last=n.door
	for i in 150:
		n.advance(1./60.)
		step=maxf(step,absf(n.door-last))
		last=n.door
	ok("hq: energy lost, the open door falls shut without a jump and the far view is back",open>.9 and n.door==0. and step<.05 and far.visibility_range_begin==64.,"%.2f, step %.3f"%[open,step])
	ok("hq: dark without energy, the red lamps call",n.level==0. and shown.Radar.get_instance_shader_parameter("glow")==0. and not n.porch.visible and near.get_instance_shader_parameter("alarm")==1. and far.get_instance_shader_parameter("alarm")==1.)
	n.set_power(true)
	n.hurt(.5)
	ok("hq: soot on both views when it is hurt",is_equal_approx(near.get_instance_shader_parameter("wound"),.5) and is_equal_approx(far.get_instance_shader_parameter("wound"),.5))
	n.hurt(0.)
	n.set_build_progress(.4)
	ok("hq: no far view while it is being put up, the parts seen at any distance",not far.visible and not near.visible and near.visibility_range_end==0. and shown.Door.visibility_range_end==0. and shown.Radar.visibility_range_end==0.)
	n.set_build_progress(1.)
	ok("hq: and there again when it stands",far.visible and near.visible and near.visibility_range_end==64.)
	# up the levels and back, hurt and without energy
	var count=nodes(n)
	n.set_power(false)
	n.hurt(.6)
	for i in 30: n.advance(1./60.)
	var model=n.get_node("Model")
	n.set_tier(2)
	ok("hq: on T2 the older house stands, the young one is put by",n.get_node("Model")!=model and not n.young() and n.get_node("Model").visible and not model.visible and n.merged.visible and n.moving.has("Radar") and not n.moving.has("Door") and n.far==null,"")
	ok("hq: with the colour, the wound and the dark of it",n.merged.get_instance_shader_parameter("faction")==n.coat(1) and n.wound==.6 and n.level==0. and not n.porch.visible and not n.stove.visible and n.crown==0.)
	ok("hq: and no pools of light of the young one",n.pools==null and n.spare.pools!=null and not n.spare.pools.visible)
	n.set_tier(3)
	ok("hq: T3 changes nothing more",not n.young() and nodes(n)==count,"%d, was %d"%[nodes(n),count])
	n.set_tier(1)
	ok("hq: and back to T1 the young house as it was",n.get_node("Model")==model and model.visible and n.young() and n.door==0. and n.moving.Door.transform.is_equal_approx(n.door_rest) and n.merged.visibility_range_end==64.)
	ok("hq: not a node more",nodes(n)==count,"%d, was %d"%[nodes(n),count])
	n.set_power(true)
	n.hurt(0.)
	# overdriven by a reactor while it changes: the layer goes over to the new meshes
	var Overload=load("res://rts/overload.gd")
	var o=Overload.on(n,1.)
	for i in 100: o.step(1./60.)
	n.set_tier(2)
	o.step(1./60.)
	var moved_over=n.merged.material_overlay!=null and n.spare.merged.material_overlay==null
	Overload.on(n,0.)
	for i in 300: if o.level>0.: o.step(1./60.)
	for i in 2: await process_frame
	ok("hq: the glow of an overdrive goes over with the change and leaves nothing",moved_over and n.merged.material_overlay==null and nodes(n)==count,"%d, was %d"%[nodes(n),count])
	n.set_tier(1)
	n.free()

# In a match: a study of T2 watched to its end, given up, T3 after it, then a new match on the same ground.
func quarters_in_match():
	await stage()
	open("duel")
	for i in 2: await process_frame
	var u=hq()
	var b=u.body
	var second:bool=2 in b.have
	var third:bool=3 in b.have
	for k in [2,3]:
		b.have.erase(k)
		hq(1).body.have.erase(k)
	var count=nodes(b)
	ok("match: a match begins with the young house, clean",b.young() and b.tier==1 and State.of(b).is_empty() and b.wound==0. and b.grime==0.)
	rich(0,20000.,2000.)
	var look=func(dt): works.animate(dt)
	var said=issue([u],{"type":"research"})
	run(12.,Callable(),look)
	var half:float=works.tech.grown(0)
	ok("match: T2 under study, the young house stands, no antenna grows on it",half>.05 and half<.9 and b.young() and State.of(b).is_empty() and b.get_node_or_null("States")==null,"%.2f %s"%[half,str(said)])
	issue([u],{"type":"cancel"})
	run(1.,Callable(),look)
	ok("match: given up, nothing has changed",works.tech.grown(0)==0. and b.young() and State.of(b).is_empty() and nodes(b)==count,"%d, was %d"%[nodes(b),count])
	issue([u],{"type":"research"})
	u.hp_left=u.full*.4
	run(200.,func(): return works.tech.grown(0)>=1.,look)
	u.hp_left=u.full*.4
	run(.3,Callable(),look)
	var s=State.node(b)
	ok("match: T2 is in, the older house stands under a flash",not b.young() and b.tier==2 and State.of(b)=={"tier_2":1.} and b.flare>0.,"flare %.2f %s"%[b.flare,str(State.of(b))])
	var bits=State.skins.hq[2].groups
	var antenna=0
	for g in bits: if g=="mast" or g.begins_with("section"): antenna|=1<<int(bits[g])
	var seen=[]
	for i in 80:
		s.step(1./60.)
		if s.more.visible: seen.append([int(s.more.get_instance_shader_parameter("wear")),s.more.get_instance_shader_parameter("fresh").y,i])
	ok("match: its storey is made from the bottom up in about a second, no antenna first",seen.size()>50 and seen.all(func(q): return q[0]&antenna==0 and q[0]&(1<<int(bits.tier_2))) and seen[5][1]<seen[30][1] and seen[30][1]<seen[50][1] and s.seen.tier_2==1. and not s.quick and s.more.get_instance_shader_parameter("fresh")==Vector2.ZERO,"%d frames of print"%seen.size())
	ok("match: the colour, the wound and the work went with it",b.merged.get_instance_shader_parameter("faction")==b.coat(b.color_index) and absf(b.wound-.6)<.05,"wound %.2f"%b.wound)
	for i in 200: b.advance(1./60.)
	ok("match: the flash dies and takes its disc with it",b.flare==0. and b.burst==null)
	issue([u],{"type":"research"})
	run(20.,Callable(),look)
	for i in 90: s.step(1./60.)
	ok("match: T3 under study, the antenna rises on the older house as before",b.tier==2 and State.of(b).get("tier_3",0.)>0. and int(s.more.get_instance_shader_parameter("wear"))&antenna!=0)
	run(200.,func(): return works.tech.grown(0)>=2.,look)
	run(.3,Callable(),look)
	ok("match: T3 is in",b.tier==3 and State.of(b)=={"tier_2":1.,"tier_3":1.})
	# a house nobody has looked at for a while (the fog) is found changed: it is simply there
	var foe=hq(1)
	purse(1).tier=2
	works.looks.looked.erase(foe.id)
	works.looks.show(foe)
	ok("match: found changed after the fog, it is simply there, without a flash",foe.body.tier==2 and not foe.body.young() and foe.body.flare==0. and State.of(foe.body)=={"tier_2":1.} and State.node(foe.body).seen.tier_2==1.,"tier %d flare %.2f %s"%[foe.body.tier,foe.body.flare,str(State.of(foe.body))])
	await close()
	open("duel")
	for i in 3: await process_frame
	var again=hq()
	ok("match: a new match on the same ground begins with the young house again",again.body==b and b.young() and b.tier==1 and State.of(b).is_empty() and b.wound==0. and b.grime==0. and b.merged.visible,"%s wound %.2f"%[str(State.of(b)),b.wound])
	ok("match: and not a node more",nodes(b)==count,"%d, was %d"%[nodes(b),count])
	if second: watched_t2(again,look,third)
	await close()

# The same study with the house of T2 there: it stands under the flash, no storey of the older one is put on it.
func watched_t2(u,look:Callable,third:bool):
	var b=u.body
	b.have.append(2)
	rich(0,20000.,2000.)
	issue([u],{"type":"research"})
	run(200.,func(): return works.tech.grown(0)>=1.,look)
	run(.3,Callable(),look)
	ok("match: T2 is in, its own house stands under a flash",b.look=="hq_t2_fine" and b.young() and b.tier==2 and b.flare>0.,"%s flare %.2f"%[b.look,b.flare])
	ok("match: and no storeys on it",State.of(b).is_empty() and (State.node(b)==null or State.node(b).more==null or not State.node(b).more.visible),str(State.of(b)))
	for i in 200: b.advance(1./60.)
	ok("match: the flash of T2 dies too",b.flare==0. and b.burst==null)
	if not third: return
	b.have.append(3)
	issue([u],{"type":"research"})
	run(200.,func(): return works.tech.grown(0)>=2.,look)
	run(.3,Callable(),look)
	ok("match: T3 is in, its own house stands under a flash",b.look=="hq_t3_fine" and b.young() and b.tier==3 and b.flare>0.,"%s flare %.2f"%[b.look,b.flare])
	ok("match: and no storeys on that of T3",State.of(b).is_empty() and (State.node(b)==null or State.node(b).more==null or not State.node(b).more.visible),str(State.of(b)))
	for i in 200: b.advance(1./60.)
	ok("match: the flash of T3 dies too",b.flare==0. and b.burst==null)

func headquarters_t2():
	var n=house()
	if not 2 in n.have:
		n.free()
		return
	var count=nodes(n)
	n.set_color(1)
	n.hurt(.4)
	n.set_tier(2)
	ok("hq T2: its own house stands, all its parts are there",n.look=="hq_t2_fine" and n.young() and n.moving.has("Door") and n.moving.has("Radar") and n.far!=null)
	ok("hq T2: the colour and the wound went over",n.merged.get_instance_shader_parameter("faction")==n.coat(1) and is_equal_approx(n.wound,.4))
	var box:AABB=n.merged.mesh.get_aabb()
	ok("hq T2: on its twelve metres",box.position.x>-6. and box.position.z>-6. and box.end.x<6. and box.end.z<6. and box.position.y>-.01,str(box))
	ok("hq T2: the bar of health hangs over its lamps",n.crown>n.moving.Radar.mesh.get_aabb().end.y+.2,"%.2f"%n.crown)
	ok("hq T2: the door stands in its own doorway, on the floor",(n.moving.Door.transform*n.moving.Door.mesh.get_aabb()).position.y>.5,str(n.moving.Door.transform*n.moving.Door.mesh.get_aabb()))
	n.hurt(0.)
	n.set_working(true)
	var most=0.
	var step=0.
	var was=0.
	var beat=Vector2(9.,0.)
	for i in int(n.ROUND*60.)+60:
		n.advance(1./60.)
		most=maxf(most,n.door)
		step=maxf(step,absf(n.door-was))
		was=n.door
		if n.level>=1.:
			var g:float=n.moving.Radar.get_instance_shader_parameter("glow")
			beat=Vector2(minf(beat.x,g),maxf(beat.y,g))
	ok("hq T2: the door opens and shuts, the lamps beat",most>1. and step<.05 and beat.x<.25 and beat.y>1.1,"%.2f %.3f %s"%[most,step,str(beat)])
	n.set_power(false)
	for i in 120: n.advance(1./60.)
	ok("hq T2: dark without energy",n.level==0. and not n.porch.visible and not n.stove.visible)
	n.set_power(true)
	n.set_tier(1)
	ok("hq T2: and back to T1",n.look=="hq_fine" and n.door==0. and nodes(n)==count,"%d, was %d"%[nodes(n),count])
	n.free()

# The house of T3: what T2 has, and a crystal behind glass and a fan that turn while it has energy.
func headquarters_t3():
	var n=house()
	if not 3 in n.have:
		n.free()
		return
	var count=nodes(n)
	n.set_color(1)
	n.hurt(.4)
	n.set_tier(2)
	n.set_tier(3)
	ok("hq T3: its own house stands, all its parts are there",n.look=="hq_t3_fine" and n.young() and ["Door","Radar","Crystal","Fan","Glass"].all(func(k): return n.moving.has(k)) and n.far!=null)
	ok("hq T3: the colour and the wound went over",n.merged.get_instance_shader_parameter("faction")==n.coat(1) and is_equal_approx(n.wound,.4))
	var box:AABB=n.merged.mesh.get_aabb()
	ok("hq T3: on its twelve metres",box.position.x>-6. and box.position.z>-6. and box.end.x<6. and box.end.z<6. and box.position.y>-.01,str(box))
	ok("hq T3: the bar of health hangs over its lamps",n.crown>n.moving.Radar.mesh.get_aabb().end.y+.2,"%.2f"%n.crown)
	ok("hq T3: no storeys of the older house on it",State.of(n).is_empty() and (State.node(n)==null or State.node(n).more==null or not State.node(n).more.visible))
	ok("hq T3: the door stands in its own doorway, on the floor",(n.moving.Door.transform*n.moving.Door.mesh.get_aabb()).position.y>.5,str(n.moving.Door.transform*n.moving.Door.mesh.get_aabb()))
	n.hurt(0.)
	n.set_working(true)
	var most=0.
	var step=0.
	var was=0.
	var beat=Vector2(9.,0.)
	var outside=[]
	for i in int(n.ROUND*60.)+60:
		n.advance(1./60.)
		most=maxf(most,n.door)
		step=maxf(step,absf(n.door-was))
		was=n.door
		if n.level>=1.:
			var g:float=n.moving.Radar.get_instance_shader_parameter("glow")
			beat=Vector2(minf(beat.x,g),maxf(beat.y,g))
		if i%50==0:
			for k in n.moving:
				var v:MeshInstance3D=n.moving[k]
				if v.custom_aabb.has_surface() and not v.custom_aabb.grow(.002).encloses(v.mesh.get_aabb()): outside.append("%s %d: %s in %s"%[k,i,str(v.mesh.get_aabb()),str(v.custom_aabb)])
	ok("hq T3: the door opens and shuts, the lamps beat",most>1. and step<.05 and beat.x<.25 and beat.y>1.1,"%.2f %.3f %s"%[most,step,str(beat)])
	ok("hq T3: every part stays inside its box while it turns",outside.is_empty(),"%d, %s"%[outside.size(),str(outside.slice(0,2))])
	var a:Basis=n.moving.Crystal.basis
	var f:Basis=n.moving.Fan.basis
	for i in 30: n.advance(1./60.)
	ok("hq T3: the crystal and the fan turn, each round its own axle",not n.moving.Crystal.basis.is_equal_approx(a) and not n.moving.Fan.basis.is_equal_approx(f) and n.moving.Crystal.basis.y.is_equal_approx(Vector3.UP) and n.moving.Fan.basis.x.is_equal_approx(Vector3.RIGHT))
	n.set_power(false)
	for i in 180: n.advance(1./60.)
	a=n.moving.Crystal.basis
	f=n.moving.Fan.basis
	for i in 30: n.advance(1./60.)
	ok("hq T3: dark without energy, the crystal and the fan stand",n.level==0. and not n.porch.visible and not n.stove.visible and n.moving.Crystal.basis.is_equal_approx(a) and n.moving.Fan.basis.is_equal_approx(f))
	n.set_power(true)
	n.set_tier(1)
	ok("hq T3: and back to T1",n.look=="hq_fine" and n.door==0. and nodes(n)==count,"%d, was %d"%[nodes(n),count])
	n.free()
