extends "res://rts/tests/kit.gd"
# A shell between the steps of the match is drawn at an even speed at any speed of the screen, and after a long frame it
# may stand for a moment but never flies back: auto/run.ps1 check_shell
func _initialize(): go.call_deferred()
func go():
	await stage()
	for big in [false,true]:
		for fps in [144.,120.,60.]:
			var got=await shells(fps,big)
			ok("%s, %d frames a second: a shell flies evenly"%["a big battle" if big else "a small one",fps],got[0]<.15 and got[1]>5,"off its even way by %.0f %% of a frame at the most, frames %d"%[got[0]*100.,got[1]])
		for ms in [28.,50.,90.]:
			var got=await shells(120.,big,ms*.001)
			ok("%s, 120 frames a second and one of %d ms among every 25: no shell flies back"%["a big battle" if big else "a small one",int(ms)],got[2]==0 and got[1]>5,"%d of %d frames back, %.2f m at the most"%[got[2],got[1],got[3]])
	print("END PASS ",passed," BAD ",failed)
	quit()

func shells(fps:float,big:bool,hitch:=0.)->Array:
	open("bare")
	sim.fleet.water.road.on=false
	if big: for i in 50: sim.spawn_tank(0,["wasp","smoky",1,1],Vector2(-40.+i%8*5.,60.+i/8*5.),Vector2.DOWN)
	sim.blind=false
	var a=sim.spawn_tank(0,["hunter","ricochet",1,1],Vector2(4,-62),Vector2.DOWN)
	var b=sim.spawn_tank(1,["mammoth","vulcan",1,1],Vector2(4,-40),Vector2.UP)
	b.body.max_hp=1e7
	b.body.hp=1e7
	b.seen_hp=1e7
	issue([a],{"type":"attack","target":b})
	var flights={}
	var nodes=[]
	var way:float=a.body.stats.projectile_speed/fps
	for i in int(6.*fps):
		sim.ride(hitch if hitch>0. and i%25==24 else 1./fps)
		for q in sim.fight.shots:
			if not q.has("node"):
				q.node=Node3D.new()      # stands in for the picture of it
				root.add_child(q.node)
				nodes.append(q.node)
				q.path=[]
				flights[flights.size()]=q
			elif q.has("was") and q.left==int(Tank.rules.bounces): q.path.append(q.node.global_position)
	var worst=0.
	var n=0
	var back=0
	var most=0.
	for f in flights.values():
		var gone:=0                             # frames on its way: the first one is cut by the muzzle
		for i in range(1,f.path.size()):
			var far:float=(f.path[i]-f.path[i-1]).dot(f.d)
			if far<-.01:
				back+=1
				most=maxf(most,-far)
			if gone or absf(far)>.01: gone+=1
			if gone<2: continue
			worst=maxf(worst,absf(far-way)/way)
			n+=1
	for q in nodes: q.queue_free()
	sim.blind=true
	await close()
	return [worst,n,back,most]
