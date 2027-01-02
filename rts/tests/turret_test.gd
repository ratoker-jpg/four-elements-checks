extends "res://rts/tests/step3_test.gd"
# The painted turret in the rules (brief 314): what it may fire at from its new height beside the older one, and whether what it fires at
# is hit. auto/run.ps1 check_turret
const OLD=[1.92,4.5]

func go():
	await stage()
	begin()
	var t=post()
	ok("the painted turret stands",t!=null and t.body.young())
	if t==null: quit()
	sim.sight=func(_team,_u): return true
	t.full=1e9
	t.hp_left=1e9
	var new_:float=t.body.joint(2).y
	print("  joint: level 1 %.2f was %.2f, level 2 %.2f was %.2f"%[t.body.joint(1).y,OLD[0],new_,OLD[1]])
	var f:Vector2=hq(0).get_meta("front")
	t.job.level=2
	t.body.set_level(2)
	# behind a house, 8 m from the turret, houses of several heights
	for kind in ["factory","separator","powerplant","turret"]:
		var wall=works.raise_building(0,kind,t.at+f*8.,0.,0.)
		wall.progress=1.
		wall.body.set_build_progress(1.)
		go_on(.2)
		var n=[0,0,0]
		for r in range(4,27):
			for a in 72:
				var p:Vector2=t.at+Vector2.from_angle(a*TAU/72.)*r
				if Geometry2D.get_closest_point_to_segment(wall.at,t.at,p).distance_to(wall.at)>wall.half or p.distance_to(wall.at)<wall.half+1.6 or p.distance_to(t.at)<wall.at.distance_to(t.at): continue
				n[0]+=1
				n[1]+=int(open_way(t.at,t.half,p,OLD[1]))
				n[2]+=int(open_way(t.at,t.half,p,new_))
		print("  behind %s, %.1f m high: of %d places it may fire at %d from 4.5 m, at %d from %.2f m"%[kind,wall.tall if "tall" in wall else 0.,n[0],n[1],n[2],new_])
		sim.fall(wall)
		go_on(.3)
	# from all over the map: on the level, up and down a slope
	var map=sim.stage.map
	var sum={"level":[0,0,0],"up":[0,0,0],"down":[0,0,0]}
	var rect:=Rect2(map.org,Vector2(map.gx-1,map.gz-1)*.5).grow(-6.)
	for x in range(int(rect.position.x),int(rect.end.x),8):
		for y in range(int(rect.position.y),int(rect.end.y),8):
			var at=Vector2(x,y)
			if sim.field.space(at)<2.8: continue
			for r in [8.,14.,20.,26.]:
				for a in 16:
					var p:Vector2=at+Vector2.from_angle(a*TAU/16.+.1)*r
					if not rect.has_point(p) or sim.field.space(p)<1.5: continue
					var rise:float=map.height_at(p)-map.height_at(at)
					var k="up" if rise>1. else ("down" if rise< -1. else "level")
					sum[k][0]+=1
					sum[k][1]+=int(open_way(at,2.,p,OLD[1]))
					sum[k][2]+=int(open_way(at,2.,p,new_))
	for k in sum: print("  map duel, target %s: of %d pairs it may fire at %d from 4.5 m (%.0f %%), at %d from %.2f m (%.0f %%)"%[k,sum[k][0],sum[k][1],100.*sum[k][1]/maxi(1,sum[k][0]),sum[k][2],new_,100.*sum[k][2]/maxi(1,sum[k][0])])
	# shots that are fired: every one must take its harm
	for level in [1,2]:
		t.job.level=level
		t.body.set_level(level)
		var shots=0
		var hits=0
		var spots=0
		var tried=0
		for r in [9.,15.,20.]:
			for a in 12:
				var p:Vector2=t.at+Vector2.from_angle(a*TAU/12.)*r
				if sim.field.space(p)<1.9: continue
				tried+=1
				var u=dummy(p)
				if u.pos().distance_to(p)>3.:
					kill(u)
					go_on(.1)
					continue
				var hp:float=u.body.hp
				var h=0
				var s_=0      # a shot starts the reload; the body does not count them without a picture
				var cool:float=t.job.get("cool",0.)
				for i in 100:
					sim.step(STEP)
					if u.body.hp<hp-.01: h+=1
					if t.job.get("cool",0.)>cool: s_+=1
					cool=t.job.get("cool",0.)
					hp=u.body.hp
				shots+=s_
				hits+=h
				spots+=int(s_>0)
				kill(u)
				go_on(.1)
		ok("level %d: every shot that is fired hits"%level,shots>0 and hits==shots,"%d shots, %d hits, fired at %d of %d places"%[shots,hits,spots,tried])
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit()

# rts/posts.gd clear() with another height of the barrel.
func open_way(at:Vector2,half:float,p:Vector2,up:float)->bool:
	var map=sim.stage.map
	var from:Vector2=at+at.direction_to(p)*(half+.4)
	return not sim.field.blocked(Vector3(from.x,map.height_at(at)+up,from.y),Vector3(p.x,map.height_at(p)+1.2,p.y)).is_finite()
