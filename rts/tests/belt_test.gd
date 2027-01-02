extends "res://rts/tests/kit.gd"
# The belts go by the ground, frame by frame: auto/run.ps1 check_belts (a window off the screen).
#   what is on the video card after every frame of a live match against the way the hull was drawn to go: forward, back, half a turn
#   on the spot, a shove from the side and from behind, a stop. The same sign, no more than 2 % off the way.
#   RTS_SHOTS=folder: twelve frames running of the forward and of the way back, the first hull.
const Movement=preload("res://vfx/movement.gd")
const SCALE=.006
func _initialize(): go.call_deferred()
# the middle of the right belt, read off the mesh itself and not from what the tank believes
func arm(t:Tank)->float:
	var low=INF
	var high=0.
	for i in t.belt_mesh.mesh.get_surface_count():
		var m=t.belt_mesh.mesh.surface_get_material(i)
		if m==null or m.resource_name!="tracks": continue
		for v in t.belt_mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			low=minf(low,absf(v.x))
			high=maxf(high,absf(v.x))
	return (low+high)*.5*t.belt_mesh.global_basis.x.length()
var was
var drawn
var worst={}
var round_to:=Vector2.ZERO
func look(t:Tank,part:String,a:float):
	var now:=t.transform
	var w=t.belt_mesh.get_instance_shader_parameter("belt_phase")
	var here:Vector2=w if w!=null else Vector2.ZERO
	if was!=null:
		var r=worst.get_or_add(part,{"frames":0,"wrong":0,"off":0,"most":0.,"way":0.,"gone":0.,"idle":0.})
		for i in 2:
			var side:=2.*i-1.
			var way:float=((now.origin+now.basis.x*a*side)-(was.origin+was.basis.x*a*side)).dot(-now.basis.z)*t.belt_cycles_per_m
			var step:float=wrapf(here[i]-drawn[i],-32.,32.)
			if absf(way)<.002:
				r.idle=maxf(r.idle,absf(step-way))
				continue
			r.frames+=1
			r.way+=absf(way)
			r.gone+=step*signf(way)
			if step*way<=0.: r.wrong+=1
			var off:=absf(step-way)
			if off>absf(way)*.02+.0015: r.off+=1
			r.most=maxf(r.most,off)
	was=now
	drawn=here
# The driving goes on whatever the camera shows; the text at the bottom is not wanted.
func ride(u,part:String,frames:int,fps:float,a:float,shots:=0):
	for i in frames:
		if part=="turn": u.m.face=round_to      # the driver of the fleet forgets it
		sim.frame(1./fps)
		look(u.body,part,a)
		if shots and i>=shots and i<shots+12:
			s.cam.set_process(false)
			world.view(u.body.position+Vector3(0,.25,0),2.,-14.,world.YAW)
			world.cam.near=24.                                # the camera stands 26 metres off: what grows before the tank is cut away
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%02d.png"%[OS.get_environment("RTS_SHOTS"),part,i-shots])
func flat()->Vector2:
	var best=-INF
	var at=Vector2.ZERO
	for x in range(-60,61,4):
		for z in range(-60,61,4):
			var room=INF
			for dx in range(-10,11,4):
				for dz in range(-10,11,4):
					var q=Vector2(x+dx,z+dz)
					room=minf(room,sim.field.space(q) if absf(world.map.height_at(q)-world.map.height_at(Vector2(x,z)))<.2 else 0.)
			if room>best:
				best=room
				at=Vector2(x,z)
	return at
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	var shots=OS.get_environment("RTS_SHOTS")
	for q in [[true,"wasp","smoky"],[true,"wasp","smoky",1],[true,"hornet","railgun"],[true,"viking","thunder"],[false,"wasp","smoky"],[false,"mammoth","twins"]]:
		for fps in [60.,120.]:
			Tank.own_models=q[0]
			open("bare")
			var p=flat()
			var u=sim.spawn_tank(0,[q[1],q[2],q[3] if q.size()>3 else 0,q[3] if q.size()>3 else 0],p-Vector2(8,0),Vector2.RIGHT)
			var t:Tank=u.body
			var a=arm(t)
			s.cam.look_at_point(p,true)
			s.cam.size=30.
			s.cam.goal_size=30.
			s.cam.place()
			worst={}
			was=null
			if s.text: s.text.visible=false
			var film=int(shots!="" and q[0] and q[1]=="wasp" and fps==60.)
			await ride(u,"stand",20,fps,a)
			issue([u],{"type":"move","point":p+Vector2(8,0)})
			await ride(u,"forward",int(fps*1.8),fps,a,60*film)
			issue([u],{"type":"stop"})
			await ride(u,"stop",int(fps*1.5),fps,a)
			# back: the point lies behind, the driver goes there without turning round
			issue([u],{"type":"move","point":u.pos()-u.m.dir*3.5})
			await ride(u,"back",int(fps*1.2),fps,a,20*film)
			issue([u],{"type":"stop"})
			await ride(u,"stop",int(fps*1.5),fps,a)
			round_to=-u.m.dir.rotated(.2)
			await ride(u,"turn",int(fps*2.),fps,a)
			u.m.face=Vector2.ZERO
			await ride(u,"stop",int(fps),fps,a)
			t.drift=t.basis.x*2.5+t.basis.z*1.5
			await ride(u,"shove",int(fps*.8),fps,a)
			await ride(u,"stop",int(fps*2.),fps,a)
			var still=t.belt_phase
			await ride(u,"rest",20,fps,a)
			var name="%s at %d a second"%[t.hull_file,int(fps)]
			for part in ["forward","back","turn","shove"]:
				var r=worst.get(part,{"frames":0,"wrong":0,"off":0,"most":0.,"way":0.,"gone":0.})
				ok("%s, %s: the belt goes with the ground"%[name,part],r.frames>=8 and r.wrong==0 and r.off==0,"%d looks, wrong way %d, over 2 %% %d, worst %.3f of a link, %.2f links of the belt over %.2f of the ground"%[r.frames,r.wrong,r.off,r.most,r.gone,r.way])
			var all_idle=0.
			for r in worst.values(): all_idle=maxf(all_idle,r.idle)
			ok("%s: a standing tank keeps its belts still"%name,all_idle<.01 and worst.get("rest",{"frames":9}).frames==0 and still==t.belt_phase,"%.4f of a link"%all_idle)
			await close()
	# where nobody asks about the ground the belts still run by the engine: menu, hangar, stands
	await process_frame
	for own in [true,false]:
		Tank.own_models=own
		var t:=Tank.new()
		root.add_child(t)
		t.setup("wasp","smoky","green",0,0)
		await process_frame
		var before=t.belt_phase
		t.order(Vector3(0,0,-50))
		for i in 90: t.move_body(1./60.)
		var w=t.belt_mesh.get_instance_shader_parameter("belt_phase")
		var way=-t.position.z*t.belt_cycles_per_m
		ok("%s without the map: the belts run by themselves"%t.hull_file,w!=null and way>1. and absf(wrapf(w.x-before.x-way,-32.,32.))<way*.02,"%.2f links of %.2f"%[fposmod(w.x-before.x,64.) if w!=null else 0.,way])
		world.belt(t,2.)
		w=t.belt_mesh.get_instance_shader_parameter("belt_phase")
		ok("%s: main.belt puts them where it is told"%t.hull_file,w!=null and absf(wrapf(w.x-2.*t.belt_cycles_per_m,-32.,32.))<.01 and w.x<64.)
		var from=Time.get_ticks_usec()
		if t.has_method("ride_belt"):
			for i in 5000:
				t.position.z-=.01
				t.ride_belt()
			print("  a look at the ground costs ",snappedf((Time.get_ticks_usec()-from)/5000.,.01)," us, ",t.hull_file)
		t.free()
	print("END PASS ",passed," BAD ",failed)
	quit()
