extends "res://rts/tests/kit.gd"
# A builder puts up a separator in a real match, for review of rts/raise (window off the screen).
#   auto/run.ps1 raise draft <styles>       a picture every half second of the film
#   auto/run.ps1 raise close|game <styles>  all frames: the narrow panel, sped up | the camera of the game, true speed
#   auto/run.ps1 raise mend <style>         repair by the drones, a picture every half second
#   auto/run.ps1 raise wide|weld|lost 1     film: the camera of the game, sped up | repair | the machine is shot, another goes on
#   auto/run.ps1 raise parade 1             four sides in a row next to a Harvester and a tank, then four at work; all frames
#   auto/run.ps1 raise crowd 8              cost of a frame with so many machines printing; 0: the same view with them idle
#   auto/run.ps1 raise litter 1             the print: all buildings, broken off, cancelled, machine lost; nothing may stay
#   the third word is the building: separator (default), powerplant, factory; for mend also hq
#   auto/run.ps1 raise bench <style>        cost of a frame; style 0 is the old show, 9 a builder at rest
const FAST=2.8
var mode="draft"
var kind=1
var what="separator"
var folder=""
var count=0
var shots=0
var hits=0
var worst=0.
var spent=[]

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	mode=args[0]
	if args.size()>2 and args[2] in ["powerplant","factory","hq"]: what=args[2]
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	for k in args[1].split(","):
		kind=int(k) if k!="9" else -1
		if mode=="check": await check()
		elif mode=="litter": await litter()
		elif mode=="parade": await parade()
		elif mode=="crowd": await crowd(kind)
		else: await scene()
		s.finish()
		for i in 5: await process_frame
	print("END")
	quit()

func scene():
	count=0
	shots=0
	hits=0
	worst=0.
	folder=OS.get_environment("RTS_RUN_DIR")+"/%s%d%s"%[mode,kind,"" if what=="separator" else what]
	DirAccess.make_dir_recursive_absolute(folder)
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	sim=s.sim
	works=sim.works
	rich(0,600.,60.)
	var out=hq().get_meta("front")
	var pick=place_for_film(hq().at+out*14.)
	var c=works.build.centre(pick)
	for h in of("harvester")+of("tank"):
		h.m.p=hq().at-out*14.+Vector2(-out.y,out.x)*(h.id%5*4.-8.)
		sim.fleet.place(h.m)
		issue([h],{"type":"hold"})
	var b=of("builder")[0]
	b.m.p=c+Vector2(-1.5,13.)
	b.m.dir=Vector2.DOWN
	sim.fleet.place(b.m)
	s.selection.set_units([])
	s.cam.look_at_point(c+(Vector2(0.,1.6) if not mode in ["game","bench","wide"] else Vector2.ZERO),true)
	s.cam.size=17.5 if not mode in ["game","bench","wide"] else 34.
	s.cam.goal_size=s.cam.size
	for i in 60: await process_frame
	if mode in ["mend","weld"]:
		var done=put(0,what,pick,0.) if what!="hq" else hq()
		if what=="hq": s.cam.look_at_point(done.at+Vector2(1,4),true)
		sim.hurt(done,done.full*.6)      # the drones come by themselves (rules v2)
		if mode=="weld": s.cam.look_at_point(c+Vector2(-1.,3.6),true)
		for i in 480 if mode=="mend" else 330:
			await process_frame
			if i%30==0 or mode=="weld": await save()
		finish()
		return
	if kind>=0:
		var p=works.build.place(0,what,pick,0.)
		if p.reason!="": print("BAD ",p.reason)
		issue([b],{"type":"build","plan":p.plan,"what":what})
		sim.drill.start(b,{"type":"build","plan":p.plan,"what":what})
		while b.job.state!="back": await process_frame
		if mode!="bench": while b.m.p.distance_to(b.job.spot)>1.6: await process_frame
	if mode=="bench":
		await bench(b)
		return
	var tail=0
	sim.rate=FAST if mode!="game" else 1.
	var limit=80 if mode!="game" else 110
	if mode=="lost":
		await lost(b,pick)
		return
	while tail<limit:
		await process_frame
		if of(what) and of(what)[0].progress>=1.: tail+=1
		watch(b)
		if count%{"draft":30,"game":2}.get(mode,1)==0: await save()
		count+=1
	finish()

func lost(b,_pick):
	var u=null
	while u==null or u.progress<.42:
		await process_frame
		if of(what): u=of(what)[0]
	sim.rate=1.
	for i in 60:
		await process_frame
		await save()
	sim.hurt(b,1e9)
	for i in 170:
		await process_frame
		await save()
	var next=sim.spawn_worker(0,"builder",u.at+Vector2(1.5,15.),Vector2.DOWN)
	issue([next],{"type":"build","target":u,"what":what})
	sim.rate=FAST
	var after=0
	while u.progress<1. or after<70:
		await process_frame
		if u.progress>=1.: after+=1
		await save()
	finish()

func bare():
	open("bare")
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()

# A free field: machines and buildings are set by hand, only the picture works.
func printer(faction:int,at:Vector2,face:Vector2,type:="",kind_:="builder"):
	var w=world.add_worker(kind_,1850.)
	w.rig.set_color(faction)
	w.rig.set_process(false)
	w.position=world.place(at)
	w.rotation.y=atan2(-face.x,-face.y)
	var h=null
	if type!="":
		h=load("res://"+type+".tscn").instantiate()
		world.add_child(h)
		h.position=world.place(at-face*6.15)
		h.set_color(faction)
		h.set_process(false)
		h.set_build_progress(0.)
	return {"w":w,"h":h}

# Largest calm meadow near the middle: every point level and dry.
func meadow(w:float,l:float)->Vector2:
	var best=INF
	var pick=Vector2.ZERO
	for x in range(-24,25):
		for y in range(-24,25):
			var p=Vector2(x,y)*3.
			if p.length()>=best: continue
			var ok_=true
			for i in 9:
				for k in 7:
					if ok_ and sim.field.space(p+Vector2((i/8.-.5)*w,(k/6.-.5)*l))<1.: ok_=false
			if ok_:
				best=p.length()
				pick=p
	print("SHOT meadow ",pick," ",best)
	return pick

func parade():
	folder=OS.get_environment("RTS_RUN_DIR")+"/parade"
	DirAccess.make_dir_recursive_absolute(folder)
	shots=0
	bare()
	var c=meadow(30.,14.)
	var set_=[]
	var front=Vector2(.35,.94).normalized()
	for i in 4: set_.append(printer(i,c+Vector2(-9.+i*4.6,0),front))
	set_.append(printer(1,c+Vector2(9.6,0),front,"","harvester"))
	sim.spawn_tank(0,["hunter","smoky",0,0],c+Vector2(14.,0),front)
	s.set_process(false)
	s.cam.look_at_point(c+Vector2(2.,0),true)
	s.cam.size=11.
	s.cam.goal_size=11.
	for i in 210:
		world.view(world.place(c+Vector2(2.6,-1.2)),lerpf(16.5,14.5,smoothstep(0.,1.,i/209.)))
		for q in set_:
			q.w.rig._process(1./60.)
			q.w.step(world.effects,1./60.)
		# they show the portal once
		if i==45: set_[3].w.rig.build()
		if i==150: set_[3].w.rig.stop()
		await process_frame
		await save()
	print("SHOT parade ",shots)

func crowd(many:int):
	bare()
	var c=meadow(30.,14.)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	s.set_process(false)
	var list=[]
	for i in 8:
		var q=printer(i%4,c+Vector2(-18.+i%4*12.,-3. if i<4 else 13.),Vector2.DOWN,["separator","powerplant","factory"][i%3])
		list.append(q)
		if many>i: q.w.rig.raise(q.h,22.)
	world.view(world.place(c),46.)
	var clock=0.
	var gpu=0.
	var cpu=0.
	var anim=0.
	var calls=0.
	var n=0
	var from=0
	var last=Time.get_ticks_usec()
	while clock<20.:
		await process_frame
		var now=Time.get_ticks_usec()
		var dt=minf(.05,(now-last)/1e6)
		last=now
		clock+=dt
		var t=Time.get_ticks_usec()
		for q in list:
			if q.w.rig.work: q.h.set_build_progress(minf(.9,.1+clock/25.))
			q.w.rig._process(dt)
		if clock<3.: continue
		if n==0: from=now
		anim+=(Time.get_ticks_usec()-t)/1000.
		n+=1
		calls+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		gpu+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		cpu+=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
	print("FPS crowd ",many," ",snappedf(n*1e6/(last-from),.1)," card ms ",snappedf(gpu/n,.01)," drawing ms ",snappedf(cpu/n,.01)," animation ms ",snappedf(anim/n,.001)," calls ",int(calls/n)," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OS.get_environment("RTS_RUN_DIR")+"/crowd")
	root.get_texture().get_image().save_jpg(OS.get_environment("RTS_RUN_DIR")+"/crowd/%d.jpg"%many,.92)
	for q in list:
		q.w.rig.stop()
		q.h.queue_free()
		q.w.queue_free()

# Every side the machine can stand on, work broken off and taken up again, other buildings, a building shot down.
func check():
	open("duel")
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	rich(0,3000.,300.)
	var out=hq().get_meta("front")
	var b=of("builder")[0]
	var pick=place_for_film(hq().at+out*14.)
	var c=works.build.centre(pick)
	var home=[Vector2(5.5,10.5),Vector2(-10.5,5.5),Vector2(-5.5,-10.5),Vector2(10.5,-5.5)]
	for i in 4:
		hits=0
		worst=0.
		var u=await start(b,"separator",pick,c,home[i])
		if not u: continue
		var way=b.m.dir
		await until(func(): return u.progress>=1.,b)
		ok("style %d side %d"%[kind,i],u.progress>=1. and hits==0 and u.body.raiser==null,"frame through %d, faces %s"%[hits,way.round()])
		await until(func(): return b.job.state=="idle",b,20.)
		ok("style %d side %d left tidy"%[kind,i],b.body.rig.work==null and u.body.merged.visible and u.body.merged.material_override==u.body.paint)
		sim.hurt(u,1e9)
		for k in 200: tick()
	if OS.get_cmdline_user_args().size()>2 and OS.get_cmdline_user_args()[2]=="sides": return
	for share in [.2,.5,.8]:
		var u=await start(b,"separator",pick,c,home[0])
		await until(func(): return u.progress>share,b)
		issue([b],{"type":"stop"})
		await until(func(): return false,b,2.)
		var stood=u.progress
		ok("style %d broken off at %.1f"%[kind,share],b.body.rig.work==null and stood<1.)
		issue([b],{"type":"build","target":u,"what":"separator"})
		await until(func(): return u.progress>=1.,b)
		ok("style %d taken up again"%kind,u.progress>=1.)
		await until(func(): return b.job.state=="idle",b,20.)
		sim.hurt(u,1e9)
		for k in 200: tick()
	for type in ["powerplant","factory"]:
		var u=await start(b,type,pick,c,home[0])
		if not u: continue
		hits=0
		await until(func(): return u.progress>=1.,b)
		ok("style %d %s"%[kind,type],u.progress>=1. and hits==0,"frame through %d"%hits)
		await until(func(): return b.job.state=="idle",b,20.)
		sim.hurt(u,1e9)
		for k in 200: tick()
	var u=await start(b,"separator",pick,c,home[0])
	await until(func(): return u.progress>.5,b)
	sim.hurt(u,1e9)
	await until(func(): return b.job.state=="idle",b,20.)
	ok("style %d the site is shot down"%kind,b.body.rig.work==null)
	print("SHOT style ",kind," PASS ",passed," BAD ",failed)

# What the works leave in the scene: props of a work, slabs of a building.
func left_over()->Array:
	var n=0
	var slabs=0
	for q in root.find_children("*","Node3D",true,false):
		if q.is_queued_for_deletion(): continue
		if q.get_script()==preload("res://builder_site.gd") and q.get_parent()==world: n+=1
		if str(q.name).begins_with("PrintBed"): slabs+=1
	return [n,slabs]

func litter():
	open("duel")
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	rich(0,9000.,900.)
	var out=hq().get_meta("front")
	var b=of("builder")[0]
	var pick=place_for_film(hq().at+out*14.)
	var c=works.build.centre(pick)
	var orphans=Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for type in ["separator","powerplant","factory"]:
		var u=await start(b,type,pick,c,Vector2(5.5,10.5))
		if not u: continue
		hits=0
		await until(func(): return u.progress>.4,b)
		issue([b],{"type":"stop"})
		await until(func(): return false,b,1.)
		for k in 170: await process_frame       # the cooling goes by the frames
		var stay=left_over()
		ok("%s broken off: only the slabs of the site"%type,stay[0]==0 and b.body.rig.work==null and u.body.raiser.fresh.get_shader_parameter("heat")<.05,"%s, heat %.2f"%[stay,u.body.raiser.fresh.get_shader_parameter("heat")])
		# another machine goes on, and is lost
		var second=sim.spawn_worker(0,"builder",c+Vector2(-11,5.5),Vector2.LEFT)
		issue([second],{"type":"build","target":u,"what":type})
		await until(func(): return u.progress>.6,second,80.)
		ok("%s another machine goes on"%type,u.progress>.6)
		sim.hurt(second,1e9)
		await until(func(): return false,b,1.)
		stay=left_over()
		ok("%s machine lost at the print"%type,stay[0]==0 and not second.alive and u.alive,str(stay))
		issue([b],{"type":"build","target":u,"what":type})
		await until(func(): return u.progress>=1.,b,90.)
		await until(func(): return b.job.state=="idle",b,20.)
		stay=left_over()
		ok("%s finished clean"%type,u.progress>=1. and hits==0 and stay==[0,0] and u.body.merged.visible and u.body.merged.material_override==u.body.paint and u.body.raiser==null,"%s, bad poses %d"%[stay,hits])
		# rules v2: the drones of the headquarters repair, not the builder
		sim.hurt(u,u.full*.3)
		var low=u.hp_left
		await until(func(): return u.hp_left>low+u.full*.02,b,40.)
		ok("%s is mended by the drones, the builder stays out of it"%type,u.hp_left>low+u.full*.02 and b.body.rig.work==null and left_over()==[0,0] and u.body.merged.material_override==u.body.paint,"%.0f -> %.0f of %.0f"%[low,u.hp_left,u.full])
		sim.hurt(u,1e9)
		for k in 200: tick()
		# cancelled by the player half way
		u=await start(b,type,pick,c,Vector2(5.5,10.5))
		await until(func(): return u.progress>.5,b)
		issue([u],{"type":"cancel"})
		await until(func(): return b.job.state=="idle",b,20.)
		for k in 400: tick()
		await process_frame
		await process_frame
		ok("%s cancelled"%type,left_over()==[0,0] and of(type).is_empty() and b.body.rig.work==null,str(left_over()))
		for k in 400: tick()
		await process_frame
	await process_frame
	var more=Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)-orphans
	ok("no lost nodes in memory",more<=0,str(more))
	print("SHOT litter PASS ",passed," BAD ",failed)

func tick(): sim.frame(1./20.)

func start(b,type:String,pick:Vector2i,c:Vector2,from:Vector2):
	issue([b],{"type":"stop"})
	b.m.p=c+from
	b.m.dir=from.normalized()
	sim.fleet.place(b.m)
	var p=works.build.place(0,type,pick,0.)
	if p.reason!="":
		ok("style %d place %s"%[kind,type],false,p.reason)
		return null
	sim.drill.start(b,{"type":"build","plan":p.plan,"what":type})
	await until(func(): return b.job.state=="build",b,60.)
	return b.order.get("target")

func until(done:Callable,b,limit:=60.):
	var t=0.
	while t<limit and not done.call():
		tick()
		t+=1./20.
		watch(b)
		count+=1
		if count%40==0: await process_frame

func finish():
	print("SHOT ",mode," ",kind," frames ",shots," frame through the building ",hits," frames")

func save():
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(folder+"/%04d.jpg"%shots,.94)
	shots+=1

# Open ground with the machine on the side of the viewer.
func place_for_film(near:Vector2)->Vector2i:
	var best=INF
	var pick=Vector2i.ZERO
	var from=works.build.cell_of(near)
	for x in range(-9,10):
		for y in range(-9,10):
			var q=from+Vector2i(x,y)
			var c=works.build.centre(q)
			if c.distance_to(near)>=best or works.build.can_build(0,"separator",q,0.,false)!="": continue
			var open=true
			for p in [Vector2(5.5,4.75),Vector2(5.5,9),Vector2(1,7),Vector2(-1,9),Vector2(-5,5),Vector2(8,0)]: if sim.field.space(c+p)<1.9: open=false
			if not open: continue
			best=c.distance_to(near)
			pick=q
	return pick

# The tool against everything that stands; it answers for itself.
func watch(b):
	var rig=b.body.rig
	if not rig.work or not rig.tool: return
	if rig.tool.get("crane"): worst=maxf(worst,rig.tool.crane.length)
	var bad=rig.tool.fault()
	if bad!="":
		hits+=1
		if hits<4: print("SHOT   ",bad," ",snappedf(worst,.1)," at ",snappedf(rig.work.q,.001)," style ",kind)

func bench(b):
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	s.set_process(false)
	var gpu=0.
	var cpu=0.
	var game=0.
	var rigs=0.
	var n=0
	var calls=0.
	var last=Time.get_ticks_usec()
	var from=last
	while true:
		await process_frame
		var now=Time.get_ticks_usec()
		sim.frame(minf(.05,(now-last)/1e6))
		game+=(Time.get_ticks_usec()-now)/1000.
		last=now
		if b.job.state!="build" and kind>=0:
			if n: break
			from=now
			game=0.
			continue
		var t=Time.get_ticks_usec()
		b.body.rig._process(0.)
		rigs+=(Time.get_ticks_usec()-t)/1000.
		n+=1
		calls+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		gpu+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		cpu+=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		if kind<0 and now-from>12e6: break
	print("FPS style ",kind," ",snappedf(n*1e6/(last-from),.1)," card ms ",snappedf(gpu/n,.01)," drawing ms ",snappedf(cpu/n,.01)," game ms ",snappedf(game/n,.01)," animation ms ",snappedf(rigs/n,.001)," calls ",int(calls/n))
