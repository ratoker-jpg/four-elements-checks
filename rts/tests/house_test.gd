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
	ok("outpost: the painted house stands alone",n.moving.has("Flag") and n.spares.is_empty() and n.crown>n.plan.tall+.2,"crown %.2f tall %.2f"%[n.crown,n.plan.tall])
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
	for q in [[f,[1],["factory_fine","factory_fine","factory_fine"]],[f,[1,2],["factory_fine","factory_t2_fine","factory_t2_fine"]],[f,[1,3],["factory_fine","factory_fine","factory_t3_fine"]],[f,[],["factory","factory","factory"]],
		[p,[1,2,3],["generator_fine","generator_t2_fine","generator_t3_fine"]],[h,[1],["hq_fine","hq","hq"]],[h,[1,2],["hq_fine","hq_t2_fine","hq_t2_fine"]],[h,[1,2,3],["hq_fine","hq_t2_fine","hq_t3_fine"]],[h,[1,3],["hq_fine","hq","hq_t3_fine"]],
		[l,[],["laboratory","laboratory","laboratory"]],[l,[2],["laboratory_t2_fine","laboratory_t2_fine","laboratory_t2_fine"]],[l,[3],["laboratory_t3_fine","laboratory_t3_fine","laboratory_t3_fine"]]]:
		q[0].have=q[1]
		var got=[1,2,3].map(q[0].file_for)
		ok("looks: %s with the models of levels %s"%[q[0].id,q[1]],got==q[2],str(got))
	for n in [f,h,p,l]: n.free()
	# as the files lie now: only the headquarters changes
	for kind in ["factory","separator","powerplant","hq"]:
		var b=load("res://"+kind+".tscn").instantiate()
		root.add_child(b)
		b.set_process(false)
		if b.have.is_empty() or b.have!=[1]:      # the public copy has no newer houses
			b.free()
			continue
		var first=b.look
		var changed=[b.set_tier(2),b.set_tier(3)]
		ok("looks: %s on T2 and T3"%kind,changed==[kind=="hq",false] and b.young()==(kind!="hq") and b.look==(kind if kind=="hq" else first),"%s, then %s"%[first,b.look])
		b.set_tier(1)
		ok("looks: %s back on T1"%kind,b.look==first and b.young())
		b.free()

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
