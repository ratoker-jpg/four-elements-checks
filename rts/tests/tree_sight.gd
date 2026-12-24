extends "res://rts/tests/day_scene.gd"
# Pictures of brief 65, trees hide what is behind them: auto/run.ps1 tree_sight shots|film
#   hidden       trees and a bush fall, grow and are crushed out of sight: the picture waits, PASS/BAD, shots/hidden_*.png
#   place        the ghost of a building over a busy place, frame after frame -> shots/place.png
#   gate [name]  a tank in the gate of an enemy factory out of sight -> shots/gate_<name>.png
#   shots  -> RTS_RUN_DIR/shots/sight_*.png    film -> RTS_RUN_DIR/tree_sight.avi, 30 a second
var c:Vector2

func go():
	var args=OS.get_cmdline_user_args()
	var film_=args.size()>0 and args[0]=="film"
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/shots/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	map_name="duel"
	await stage()
	preload("res://rts/contact.gd").light(world.sun,world.cam.environment,2)
	s=Session.new()
	root.add_child(s)
	s.start(world,"bare")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	if args.size()>1 and args[1]=="sharp": sight.view.fog.ease_=1.      # without the soft following, to compare
	at_hour("day",.5)
	sim.day.mode="day"
	var field=sim.field
	# the country is known already: only what is hidden now is dim
	for e in sim.vision.sides: e.explored.fill(-1)
	if args.size()>0 and args[0]=="hidden":
		await hidden_()
		return
	if args.size()>0 and args[0]=="place":
		await place_()
		return
	if args.size()>0 and args[0]=="gate":
		await gate(args[1] if args.size()>1 else "")
		return
	right=Vector2(cos(deg_to_rad(world.YAW)),-sin(deg_to_rad(world.YAW)))
	down=Vector2(-right.y,right.x)
	c=grove()
	look(c,40.)
	var u=tank(0,["hunter","smoky",1,1],at(-9.5,1.5),right)
	var foe=tank(1,["viking","thunder",1,1],at(8.5,-1.),-right)
	var mate=null
	await frames(60)
	if not film_: await shot("sight_1_alone")
	print("T starts at frame ",Engine.get_frames_drawn()," sees him ",sim.visible_to(0,foe))
	# along the wood and back: the shadows swing
	for k in 5:
		var a=PI-.35-k*.42
		sim.orders.issue(0,[u],{"type":"move","point":field.settle(at(cos(a)*11.,sin(a)*11.),1.6)},k>0)
	for i in 9:
		await frames(26)
		if not film_ and i in [4,7,8]: await shot("sight_2_drive%d"%i)
	await wait_idle(u,240)
	print("T from below the grove sees him ",sim.visible_to(0,foe))
	# back to where the grove stands between them
	sim.orders.issue(0,[u],{"type":"move","point":field.settle(at(-9.5,1.5),1.6)},false)
	await wait_idle(u,400)
	await frames(40)
	mate=tank(0,["wasp","smoky",0,0],at(1.,-12.),down)
	await frames(70)
	print("T with a neighbour sees him ",sim.visible_to(0,foe))
	if not film_: await shot("sight_4_neighbour")
	sim.forget(mate)
	sim.fleet.remove(mate.m)
	sim.fight.remove(mate.c)
	mate.body.hide()
	await frames(50)
	# the trees between them fall
	var n=0
	for i in sim.woods.list.size():
		var t=sim.woods.list[i]
		if sim.woods.stands(i) and Geometry2D.get_closest_point_to_segment(t.at,u.pos(),foe.pos()).distance_to(t.at)<3.2:
			sim.woods.fell(i,u.pos().direction_to(foe.pos()))
			n+=1
	await frames(110)
	print("T felled ",n," sees him ",sim.visible_to(0,foe))
	if not film_: await shot("sight_5_felled")
	print("END sight")
	quit()

var right:Vector2
var down:Vector2
func at(x:float,y:float)->Vector2: return c+right*x+down*y
# A few trees together with open ground all round them.
func grove()->Vector2:
	var w=sim.woods
	var best=-1e9
	var pick=Vector2.ZERO
	for t in w.list:
		if t.kind>=w.DRY or t.at.length()>85.: continue
		var close_=t.near.filter(func(j): return w.list[j].kind<w.DRY and w.list[j].at.distance_to(t.at)<5.5)
		var mid:Vector2=t.at
		for j in close_: mid+=w.list[j].at
		mid/=close_.size()+1
		var far=0
		for q in w.list: if q.at.distance_to(mid)>7. and q.at.distance_to(mid)<19.: far+=1
		var open_=0
		sim.field.flip()
		for a in 24:
			var p:Vector2=mid+Vector2.from_angle(a*TAU/24.)*11.
			if sim.field.space(p)>2. and absf(world.map.ground(p)-world.map.ground(mid))<.4: open_+=1
		sim.field.flip()
		var score=open_*2.-far*1.5+minf(close_.size(),4.)*2.-(20. if close_.size()<2 else 0.)
		if score>best:
			best=score
			pick=mid
	print("T grove ",pick," score ",best)
	return pick

func tank(team:int,kit_:Array,p:Vector2,dir:Vector2):
	var u=sim.spawn_tank(team,kit_,sim.field.settle(p,1.8),dir.normalized())
	u.body.max_hp=1e6
	u.body.hp=1e6
	sim.drill.start(u,{"type":"hold"})
	return u
func wait_idle(u,most:int):
	for i in most:
		if u.idle(): return
		await process_frame
func look(p:Vector2,size:float):
	s.cam.look_at_point(p,true)
	s.cam.size=size
	s.cam.goal_size=size

# An enemy factory that was seen once and is out of sight now; its new tank drives out of the hall.
func gate(title:String):
	rich(1,5000.,500.)
	var f=put(1,"factory",cell("factory",1))
	var out:Vector2=works.build.front(f.job.yaw)
	look(f.at+out*4.,20.)
	var u=sim.spawn_tank(0,["wasp","smoky",0,0],f.at+out*15.,-out)
	await frames(40)
	u.body.hide()
	sim.forget(u)
	sim.fleet.remove(u.m)
	sim.fight.remove(u.c)
	works.produce.order_tank(f,"wasp","smoky")
	for i in 3000:
		await process_frame
		if f.job.mover!=null: break
	for i in 900:
		if f.job.mover==null or f.job.mover.p.distance_to(f.at)>f.half+2.5: break
		await process_frame
	print("T in the gate ",f.job.mover!=null," shown ",f.job.tank.visible if f.job.mover!=null else null," lit ",sim.vision.lit(0,f.job.mover.p) if f.job.mover!=null else -1)
	await shot("gate_"+title)
	quit()

# The pointer drives over the headquarters with a factory in hand: what the search takes of a frame, does the ghost jump.
func place_():
	rich(0,5000.,500.)
	for type in ["powerplant","separator"]: put(0,type,cell(type))
	look(hq().at,46.)
	await frames(60)
	s.selection.set_units([sim.spawn_worker(0,"builder",hq().at+hq().get_meta("front")*12.,Vector2.DOWN)])
	s.controls.place_type="factory"
	s.controls.set_mode("place")
	var moves=[]
	var ms=[]
	for i in 240:
		var p:Vector2=hq().at+right*lerpf(-14.,14.,i/240.)
		s.controls.mouse=s.cam.project(world.place(p))
		await process_frame
		var q=s.controls.siting
		if q==null: continue
		ms.append(q.longest)
		q.longest=0
		var g=q.shown
		if g and (moves.is_empty() or moves[-1][1]!=g.cell): moves.append([i,g.cell,g.reason])
		if i==120: await shot("place")
	ms.sort()
	print("T ghost moved ",moves.size()," times over 28 m: ",moves)
	print("T share of the search in a frame, ms: 99%% %.2f longest %.2f"%[ms[int(ms.size()*.99)]/1000.,ms[-1]/1000.])
	quit()

func hidden_():
	var w=sim.woods
	right=Vector2(cos(deg_to_rad(world.YAW)),-sin(deg_to_rad(world.YAW)))
	down=Vector2(-right.y,right.x)
	c=grove()
	look(c,30.)
	var u=tank(0,["wasp","smoky",0,0],at(-10.,3.),right)
	await frames(40)
	var trees_=range(w.list.size()).filter(func(i): return w.list[i].kind<w.DRY and w.list[i].at.distance_to(c)<7.)
	var bushes_=range(w.bushes.size()).filter(func(i): return w.bushes[i].at.distance_to(c)<9.)
	var drawn=func(i):
		var q=world.map.trees[i]
		return w.view.batch(q).get_instance_transform(q[4]).basis.x.length()>.1
	var bush=func(i):
		var q=world.map.bushes[i]
		return w.view.batch(q).get_instance_transform(q[4]).basis.x.length()>.1
	# he leaves, then the wood falls
	var home=sim.field.settle(hq().at+hq().get_meta("front")*14.,2.)
	u.m.p=home
	sim.fleet.place(u.m)
	sim.drill.start(u,{"type":"hold"})      # it holds the new place
	await frames(60)
	await shot("hidden_1_before")
	for i in trees_: w.fell(i,right)
	for i in bushes_: w.press(i,right)
	await frames(80)
	ok("felled out of sight the trees stand on the screen",trees_.all(func(i): return drawn.call(i) and not w.stands(i)) and w.view.moving.is_empty() and w.view.stump_of.is_empty(),"%d trees"%trees_.size())
	ok("so do the crushed bushes",bushes_.all(func(i): return bush.call(i)),"%d"%bushes_.size())
	ok("the rules know the truth",trees_.all(func(i): return sim.field.space(w.list[i].at)>.8))
	await shot("hidden_2_felled_unseen")
	u.m.p=sim.field.settle(at(-10.,3.),1.8)
	sim.fleet.place(u.m)
	sim.drill.start(u,{"type":"hold"})      # it holds the new place
	await frames(60)
	ok("seen again they are gone, stumps are left",trees_.all(func(i): return not seen_(i) or not drawn.call(i)) and w.view.stump_of.size()>0,"%d stumps"%w.view.stump_of.size())
	await shot("hidden_3_seen")
	# they grow while nobody looks
	u.m.p=home
	sim.fleet.place(u.m)
	sim.drill.start(u,{"type":"hold"})      # it holds the new place
	await frames(40)
	var known=trees_.filter(func(i): return not drawn.call(i))
	for i in trees_: w.list[i].back=sim.clock+1.
	for i in 1500:
		await process_frame
		if trees_.all(func(j): return w.stands(j)): break
	await frames(30)
	ok("grown out of sight they are not on the screen yet",known.size()>0 and known.all(func(i): return w.stands(i) and not drawn.call(i)))
	u.m.p=sim.field.settle(at(-10.,3.),1.8)
	sim.fleet.place(u.m)
	sim.drill.start(u,{"type":"hold"})      # it holds the new place
	await frames(60)
	ok("seen they stand",known.all(func(i): return not seen_(i) or drawn.call(i)) and known.any(func(i): return drawn.call(i)))
	await shot("hidden_4_grown")
	w.finish()
	ok("the next match has every tree in its place",trees_.all(func(i): return drawn.call(i)))
	print("END PASS ",passed," BAD ",failed)
	quit()
func seen_(i:int)->bool: return sim.vision.lit(0,sim.woods.list[i].at)>0
