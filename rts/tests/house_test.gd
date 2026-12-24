extends SceneTree
# Models of the new houses without a match: auto/run.ps1 check_houses
const KINDS={"laboratory":4.,"turret":2.,"radar":2.,"outpost":4.,"workshop":4.,"market":4.,"reactor":4.,"shield":4.}          # half of the side
var passed=0
var failed=0

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func _initialize(): go.call_deferred()

func go():
	var limit=JSON.parse_string(FileAccess.get_file_as_string("res://assets/factory.json")).triangles
	for kind in KINDS:
		var n=load("res://"+kind+".tscn").instantiate()
		root.add_child(n)
		n.set_process(false)
		ok(kind+": not heavier than the factory",n.plan.triangles<=limit,"%d of %d"%[n.plan.triangles,limit])
		var box:AABB=n.merged.get_aabb()
		var half=KINDS[kind]
		ok(kind+": inside its cells",maxf(maxf(-box.position.x,box.end.x),maxf(-box.position.z,box.end.z))<half and box.position.y>-.01,str(box))
		# the fallback show, there and back
		var tidy=true
		for i in range(0,101)+range(100,-1,-1):
			n.set_build_progress(i/100.)
			if n.merged.visible!=(i==100): tidy=false
		n.set_build_progress(1.)
		for a in n.parts: if a[2].dynamic!=a[0].visible: tidy=false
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
	detailed()
	await states()
	print("END PASS ",passed," BAD ",failed)
	quit()

# Houses with a detailed model: the older one is still there and moves by the same numbers, and both halves of a pair can be worn.
func detailed():
	var Structure=load("res://structure.gd")
	var State=load("res://rts/house_state.gd")
	for kind in Structure.fine:
		var both=[]
		for on in [false,true]:
			Structure.fine[kind]=on
			var n=load("res://"+kind+".tscn").instantiate()
			root.add_child(n)
			n.set_process(false)
			both.append(n)
		var a=both[0]
		var b=both[1]
		ok(kind+": the detailed model has the joints of the older one",range(a.plan.get("levels",[]).size()).all(func(i): return a.plan.levels[i].joint==b.plan.levels[i].joint and a.plan.levels[i].pitch==b.plan.levels[i].pitch) and a.plan.cells==b.plan.cells and a.plan.stages==b.plan.stages)
		ok(kind+": and its moving parts",a.moving.keys().all(func(k): return b.moving.has(k)))
		var x:AABB=a.merged.get_aabb()
		var y:AABB=b.merged.get_aabb()
		if b.plan.get("new",false):      # another drawing: it fills the same ground and is no taller than its antenna needs
			ok(kind+": stands on the same ground",[-y.position.x,-y.position.z,y.end.x,y.end.z].all(func(v): return v>5.3 and v<6.) and y.position.y>-.01 and y.end.y<9.,str(y))
		else: ok(kind+": and its size",x.position.distance_to(y.position)<.16 and x.end.distance_to(y.end)<.16,"%s %s"%[x,y])
		ok(kind+": and is lighter",b.plan.triangles<a.plan.triangles,"%d, was %d"%[b.plan.triangles,a.plan.triangles])
		for half in State.NAMES.get(kind,[]):
			ok(kind+": wears "+half,State.put(b,half) and State.node(b).more.visible)
		if kind=="turret": alive(b)
		if kind=="hq": headquarters(b)
		for n in both: n.free()

# What moves on the detailed turret: weight, springs, cases, the look without energy and hurt.
func alive(n):
	n.set_working(true)
	n.aim(Vector2(1.2,.1))
	var top=0.
	for i in 90:
		n.advance(1./60.)
		top=maxf(top,n.yaw)
	ok("turret: swings a little past the mark and stands on it",top>1.2 and top<1.42 and n.on_target(),"%.3f of 1.2"%top)
	n.set_level(2)
	for i in 5:
		n.shoot()
		var most=0.
		for k in 40:
			n.advance(1./60.)
			most=maxf(most,absf(n.nod.x)+absf(n.lean.x))
		if i==0: ok("turret: the neck and the head give way to the shot",most>.02 and most<.25,"%.3f"%most)
	for i in 105: n.advance(1./60.)
	ok("turret: and stand again",absf(n.nod.x)<.002 and absf(n.lean.x)<.004 and n.whip.length()<.12)
	ok("turret: empty cases lie on the ground",n.thrown.size()==5 and n.thrown.all(func(c): return c[0].y>.03 and c[0].y<.5 and Vector2(c[0].x,c[0].z).length()<6.),str(n.thrown.map(func(c): return snappedf(c[0].y,.01))))
	for i in 480: n.advance(1./60.)
	ok("turret: and are gone after a while",n.thrown.is_empty() and n.cases.visible_instance_count==0)
	n.set_power(false)
	for i in 240: n.advance(1./60.)
	ok("turret: without energy it hangs its barrels and calls with the red lamp",n.pitch<deg_to_rad(-13.) and n.level==0. and n.merged.get_instance_shader_parameter("alarm")==1.)
	n.set_power(true)
	for i in 60: n.advance(1./60.)
	ok("turret: and wakes up",n.merged.get_instance_shader_parameter("alarm")==0. and n.level==1.)
	n.hurt(.8)
	ok("turret: soot when it is hurt",is_equal_approx(n.merged.get_instance_shader_parameter("wound"),.8))
	ok("turret: and chips on the edges",n.chips>=.8 and n.merged.get_instance_shader_parameter("grime").y>.6)
	n.hurt(0.)
	ok("turret: welded whole it is clean of both",n.chips==0. and n.shown_wear.y==0. and n.shown_wear.z==0.)
	n.weather(0.)
	n.weather(360.)
	var half:float=n.grime
	n.weather(3000.)
	ok("turret: dust gathers slowly and stops",half>.2 and half<.3 and is_equal_approx(n.grime,.5),"%.2f after six minutes, %.2f in the end"%[half,n.grime])
	n.hurt(.4)
	n.hurt(0.)
	ok("turret: the drone washes it",n.grime<.05)
	n.set_level(1)

func headquarters(n):
	ok("hq: the distant view takes over where the near one ends",n.far!=null and n.far.visible and n.merged.visibility_range_end==n.far.visibility_range_begin and n.far.mesh.get_faces().size()/3<2000,str(n.far.mesh.get_faces().size()/3))
	var a:AABB=n.merged.get_aabb().merge(n.moving.Radar.transform*n.moving.Radar.get_aabb())
	var b:AABB=n.far.get_aabb()
	ok("hq: and is as large",a.position.distance_to(b.position)<.5 and a.end.distance_to(b.end)<.5,"%s %s"%[a,b])
	ok("hq: the glass shines in the colour of the side, that of the turret as before",n.paint.get_shader_parameter("side_light")==1. and Structure_paint("turret_fine")!=1.)
	n.set_working(true)
	var most=0.
	var step=0.
	var beat=[INF,-INF]
	var last=0.
	for i in 60*20:
		n.advance(1./60.)
		most=maxf(most,n.door)
		step=maxf(step,absf(n.door-last))
		last=n.door
		if i>60:
			var g:float=n.moving.Radar.get_instance_shader_parameter("glow")
			beat=[minf(beat[0],g),maxf(beat[1],g)]
		n.validate_motion()
	ok("hq: the door opens wide, without a jump, and shuts",most>1. and most<1.06 and step<.05,"%.3f, largest step %.3f"%[most,step])
	ok("hq: the lamp of the antenna beats",beat[0]<.25 and beat[1]>1.1,str(beat))
	n.set_power(false)
	for i in 120: n.advance(1./60.)
	ok("hq: dark without energy, the red lamps call",n.level==0. and n.moving.Radar.get_instance_shader_parameter("glow")==0. and not n.porch.visible and n.merged.get_instance_shader_parameter("alarm")==1.)
	n.set_power(true)
	n.hurt(.5)
	ok("hq: soot on both views when it is hurt",is_equal_approx(n.merged.get_instance_shader_parameter("wound"),.5) and is_equal_approx(n.far.get_instance_shader_parameter("wound"),.5))
	n.hurt(0.)
	n.set_build_progress(.4)
	ok("hq: no distant view while it is being put up",not n.far.visible and not n.merged.visible)
	n.set_build_progress(1.)
	ok("hq: and there again when it stands",n.far.visible and n.merged.visible)
func Structure_paint(file:String):
	var p=load("res://structure.gd").paints.get(file)
	return p.get_shader_parameter("side_light") if p else null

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
	var gun:MeshInstance3D=n.moving.GunA
	var far=0.
	for p in gun.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: far=maxf(far,p.z)
	var tip:Vector3=gun.transform*Vector3(0,0,far)
	ok("turret: the muzzle of the data is the end of the barrel",tip.distance_to(m.origin)<.02 and m.basis.z.dot(gun.transform.basis.z)>.999,"%.3f"%tip.distance_to(m.origin))
	n.shoot()
	n.advance(.02)
	ok("turret: the barrel jumps back",(gun.transform*Vector3(0,0,far)).distance_to(tip)>.15)
	for i in 100: n.advance(.02)
	ok("turret: and comes home",(gun.transform*Vector3(0,0,far)).distance_to(tip)<.01)
	n.upgrade()
	var step=0.
	var was:Vector3=n.moving.Shell.position
	for i in 400:
		n.advance(.02)
		if n.grow>.02 and n.grow<.98:
			step=maxf(step,n.moving.Shell.position.distance_to(was))
		was=n.moving.Shell.position if n.grow>=0. else was
	ok("turret: grows on the spot without a jump",n.tier==2 and step<.1 and n.moving.HeadB.visible and not n.moving.Shell.visible,"largest step %.3f"%step)
	n.aim(Vector2(-2.,.3))
	for i in 300:
		n.advance(.02)
		n.validate_motion()
	var a:Transform3D=n.shoot()
	var b:Transform3D=n.shoot()
	ok("turret: two barrels in turn",a.origin.distance_to(b.origin)>.7)
	n.set_level(1)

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

func workshop(n):
	var from=n.way
	var seen=[INF,-INF]
	for i in 700:
		n.advance(.02)
		seen=[minf(seen[0],n.moving.Ring.position.x),maxf(seen[1],n.moving.Ring.position.x)]
	ok("workshop: the ring runs the length of the gun",seen[0]<-.95 and seen[1]>.95,str(seen))
	n.set_working(false)
	for i in 120: n.advance(.02)
	var still=[n.turn,n.way]
	for i in 60: n.advance(.02)
	ok("workshop: idle, the gun lies still",still==[n.turn,n.way])
	n.set_working(true)

func market(n):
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
	var was=n.ball.scale.x
	for i in 600:
		n.advance(1./60.)
		n.validate_motion()
		jump=maxf(jump,absf(n.ball.scale.x-was))
		was=n.ball.scale.x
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

func states():
	for kind in State.NAMES:
		if not ResourceLoader.exists("res://assets/%s_more.glb"%kind) and kind!="laboratory": continue
		var b=load("res://"+kind+".tscn").instantiate()
		root.add_child(b)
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
