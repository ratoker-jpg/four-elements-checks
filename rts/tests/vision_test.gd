extends SceneTree
# auto/run.ps1 check_vision : rules of fog, height, memory and plates, then the cost of an update.
var passed=0
var failed=0

func check(ok:bool,text:String):
	if ok: passed+=1
	else: failed+=1
	print("PASS " if ok else "BAD ",text)

# flat ground, a plateau of 4 m from x=100, a ramp up to it from x=88 where 96<z<128
func height(x:float,z:float)->float:
	if x>=100.: return 4.
	if x>=88. and z>96. and z<128.: return (x-88.)/12.*4.
	return 0.

func eyes(plates:Territory=null)->Vision:
	var h=PackedFloat32Array()
	h.resize(224*224)
	for z in 224:
		for x in 224: h[z*224+x]=height(x+.5,z+.5)
	return Vision.new(Vector2.ZERO,224,224,h,plates)

# plates on the same ground: water column at cell x=5, cliff at cell x=25
func ground(rules:={})->Territory:
	var open=PackedByteArray()
	var links=PackedByteArray()
	open.resize(56*56)
	links.resize(56*56)
	open.fill(1)
	for y in 56:
		open[y*56+5]=0
		for x in 56:
			var bits=0
			if x+1<56 and x!=24: bits|=1
			if x>0 and x!=25: bits|=2
			if y+1<56: bits|=4
			if y>0: bits|=8
			links[y*56+x]=bits
	return Territory.new(Vector2i.ZERO,Vector2i(56,56),open,links,rules)

func block(x:int,y:int,n:=2)->Array:
	var out=[]
	for i in n:
		for j in n: out.append(Vector2i(x+i,y+j))
	return out

func run_for(t:Territory,seconds:float,dt:=.1):
	for i in int(round(seconds/dt)): t.step(dt)

func total(t:Territory,side:int)->float:
	var sum=0.
	for k in t.fill.size():
		if t.team[k]==side: sum+=t.fill[k]
	return sum

func one(v:Vision,side:int,x:float,z:float,r:float,y:float):
	v.set_sources(side,PackedVector4Array([Vector4(x,z,r,y)]))
	v.refresh()

func _initialize():
	circle()
	heights()
	memory()
	wave()
	question()
	contest()
	plates_see()
	land_data()
	rare_land()
	duel_map()
	print("END PASS %d BAD %d"%[passed,failed])
	quit()

func circle():
	var v=eyes()
	one(v,0,40.5,40.5,20.,0.)
	var lit=0
	var far_in=0.
	var near_out=1e9
	for z in range(10,72):
		for x in range(10,72):
			var p=Vector2(x+.5,z+.5)
			var d=p.distance_to(Vector2(40.5,40.5))
			if v.sees(0,p):
				lit+=1
				far_in=maxf(far_in,d)
			else: near_out=minf(near_out,d)
	check(absf(lit/(PI*20.5*20.5)-1.)<.05,"circle area %d squares of %d"%[lit,int(PI*20.5*20.5)])
	check(far_in<=21. and near_out>=19.5,"circle edge: farthest lit %.1f m, nearest dark %.1f m"%[far_in,near_out])
	check(not v.sees(1,Vector2(40,40)),"the other side sees nothing")
	check(v.state(0,Vector2i(10,10))==Vision.VISIBLE and v.state(0,Vector2i(30,30))==Vision.UNSEEN,"cell state: visible and unseen")
	one(v,0,160.5,40.5,20.,4.)
	check(v.state(0,Vector2i(10,10))==Vision.EXPLORED and v.explored_at(0,Vector2(40,40)),"left ground stays explored")
	one(v,0,63.2,0.5,28.,0.)
	check(v.sees(0,Vector2(64.5,.5)) and v.sees(0,Vector2(36,1)) and not v.sees(0,Vector2(94,1)),"circle across 64-square words and the map edge")
	var out=v.bytes(0,false)
	var same=true
	for z in [0,1,20]:
		for x in 224: same=same and (out[z*256+x]==255)==v.sees(0,Vector2(x+.5,z+.5))
	check(out.size()==256*224 and same,"mask bytes repeat the bits")

func heights():
	var v=eyes()
	one(v,0,94,40,20.,0.)
	check(v.sees(0,Vector2(98,40)) and not v.sees(0,Vector2(101,40)),"from below the plateau is hidden")
	one(v,0,104,40,20.,4.)
	check(v.sees(0,Vector2(106,40)) and v.sees(0,Vector2(90,40)),"from above both levels are seen")
	one(v,0,90,112,20.,height(90,112))
	check(v.sees(0,Vector2(91,112)) and not v.sees(0,Vector2(104,112)),"ramp foot: not the top yet (at %.1f m)"%height(90,112))
	var reach=[]
	for x in [88,91,94,97]:
		one(v,0,x,112,20.,height(x,112))
		var far=x
		while v.sees(0,Vector2(far+1,112)) and far<x+18: far+=1
		reach.append(far)
	check(reach[0]<reach[1] and reach[1]<reach[2] and reach[3]>=104,"climbing opens the ramp step by step: sight ends at x=%s"%str(reach))
	v.reveal(1,Vector2(150,40),2.)
	v.set_sources(0,PackedVector4Array())
	v.refresh()
	check(v.sees(1,Vector2(150,40)) and not v.sees(0,Vector2(150,40)),"shooter above is shown to the side below that was hit")
	for i in 150: v.step(1./60.)
	check(not v.sees(1,Vector2(150,40)),"and hidden again after 2 s")

func memory():
	var v=eyes()
	var spot=Vector2(40,40)
	v.building("sep",1,spot,4.,{"kind":"separator","progress":.5})
	one(v,0,200,200,20.,4.)
	check(v.remembered(0).is_empty(),"a building never seen is not remembered")
	one(v,0,56,40,20.,0.)
	check(v.remembered(0).has("sep") and v.remembered(1).is_empty(),"seen: remembered by the foe only")
	one(v,0,200,200,20.,4.)
	v.building("sep",1,spot,4.,{"kind":"separator","progress":1.})
	v.refresh()
	check(v.remembered(0).sep.info.progress==.5,"out of sight it stays as last seen")
	v.remove_building("sep")
	v.refresh()
	check(v.remembered(0).has("sep"),"demolished in the fog: still remembered")
	one(v,0,56,40,20.,0.)
	check(not v.remembered(0).has("sep"),"forgotten once the place is seen empty")

func wave():
	var t=ground()
	t.add("a",0,block(10,10),3.)
	run_for(t,1.3)
	check(t.fill_of(Vector2i(10,10))==1. and t.fill_of(Vector2i(14,10))==0.,"under the building at once, the rim not yet")
	var last=total(t,0)
	var steps=true
	var early=0.
	var late=0.
	for s in range(2,30):
		run_for(t,1. if s<29 else .7)
		var now=total(t,0)
		steps=steps and now>=last
		if s==8: early=now
		if s==27: late=now
		last=now
	check(steps,"the wave only grows")
	check(late<last-.5,"farthest plates are still opening near the end (%.1f of %.1f at 27 s)"%[late,last])
	run_for(t,1.2)
	var count=t.owned(0).size()
	var full=true
	for c in t.owned(0): full=full and t.fill_of(c)==1.
	check(full and count>=40 and count<=64 and t.owner_of(Vector2i(15,10))<0,"at 30 s: %d plates, all full, radius 3 kept"%count)
	check(early<.6*total(t,0),"near plates open first and faster than far ones")
	var again=ground()
	again.add("a",0,block(10,10),3.)
	run_for(again,9.)
	var twin=ground()
	twin.add("a",0,block(10,10),3.)
	run_for(twin,9.)
	check(again.fill==twin.fill,"the ragged front is the same every time")
	t.add("w",0,block(6,30),3.,true)
	check(t.owner_of(Vector2i(5,30))<0 and t.owner_of(Vector2i(4,30))<0 and t.owner_of(Vector2i(9,30))==0,"water is not painted nor crossed")
	t.add("c",0,block(23,40),3.,true)
	check(t.owner_of(Vector2i(24,40))==0 and t.owner_of(Vector2i(25,40))<0,"the wave does not cross a cliff")
	t.add("h",0,block(30,30,3),5.,true)
	check(t.owner_of(Vector2i(37,31))==0 and t.owner_of(Vector2i(38,31))<0,"headquarters paints 5 cells")
	# fade: three times as fast, far plates first
	var f=ground()
	f.add("a",0,block(10,10),3.,true)
	f.remove("a")
	run_for(f,1.5)
	check(f.fill_of(Vector2i(14,12))<.5 and f.fill_of(Vector2i(10,10))==1.,"a lost building gives up the far plates first")
	run_for(f,6.5)
	check(f.owned(0).size()>0,"still fading at 8 s")
	run_for(f,2.2)
	check(total(f,0)==0. and f.owned(0).is_empty() and f.sources.is_empty(),"all gone at 10 s, three times faster than 30")

# the question for the rules of the game
func question():
	var t=ground()
	t.add("a",0,block(10,10),3.)
	var early=[]
	for i in 7:
		run_for(t,1.)
		early.append(snappedf(t.land_at(Vector2(42,42)).y,.01))
	var grows=early[0]<.35 and early[-1]==1.
	for i in range(1,7): grows=grows and early[i]>=early[i-1]
	check(grows and t.land_at(Vector2(42,42)).x==0.,"land_at: owner and readiness of a point grow %s"%str(early))
	check(t.land_at(Vector2(200,200))==Vector2(-1,0) and t.land_at(Vector2(-50,900))==Vector2(-1,0),"land_at: nobody's ground and off the map")
	run_for(t,40.)
	t.remove("a")
	t.step(.1)
	check(t.dark[t.index(Vector2i(10,10))]<Territory.NEVER and t.sunk[t.index(Vector2i(10,10))]==Territory.NEVER,"a lost building takes the energy away at once, the floor later")
	run_for(t,12.)
	check(t.land_at(Vector2(42,42)).x==-1.,"land_at: nobody's again")
	var from=Time.get_ticks_usec()
	for i in 10000: t.land_at(Vector2(i%200,42))
	var each=(Time.get_ticks_usec()-from)/10000.
	check(each<5.,"land_at costs %.2f us"%each)

func contest():
	var t=ground()
	t.add("a",0,block(10,10),3.)
	run_for(t,5.)
	t.add("b",1,block(16,10),3.)
	var middle=[Vector2i(13,10),Vector2i(13,11)]
	run_for(t,40.)
	check(t.owner_of(middle[0])==0 and t.owner_of(middle[1])==0 and t.owner_of(Vector2i(14,10))==1,"disputed plates stay with who came first")
	check(t.owner_of(Vector2i(17,10))==1 and t.owner_of(Vector2i(19,10))==1,"the later side keeps its own ground")
	t.remove("a")
	var jump=0.
	var before=t.fill.duplicate()
	for i in 200:
		t.step(.1)
		for k in t.fill.size():
			if t.team[k]>=0: jump=maxf(jump,absf(t.fill[k]-before[k]))
		before=t.fill.duplicate()
	check(t.owner_of(middle[0])==1 and jump<.27,"freed plate passes to the other side smoothly (largest step %.2f)"%jump)
	var s=ground()
	s.add("late",1,block(16,10),3.)
	s.add("early",0,block(9,10),3.)
	run_for(s,32.)
	check(s.owner_of(Vector2i(12,10))==0 and s.owner_of(Vector2i(15,10))==1,"started together: each takes what its wave reaches first")

func plates_see():
	var t=ground()
	var v=eyes(t)
	t.add("a",1,block(10,10),3.,true)
	v.refresh()
	var all=true
	for c in t.owned(1): all=all and v.state(1,c)==Vision.VISIBLE and v.sees(1,(Vector2(c)+Vector2(.95,.05))*4.)
	check(all and not t.owned(1).is_empty(),"every painted plate gives sight of its own square")
	check(not v.sees(1,Vector2(62,42)) and not v.sees(0,Vector2(42,42)),"and nothing beyond it, nor to the foe")
	t.remove("a")
	run_for(t,11.)
	v.refresh()
	check(not v.sees(1,Vector2(42,42)) and v.explored_at(1,Vector2(42,42)),"faded plates stop seeing, ground stays explored")

# the texture a land shader reads: fill and owner of every cell, foreign ones as last seen
func land_data():
	var view=preload("res://rts/fog_view.gd").new()
	view.territory=ground()
	view.vision=eyes(view.territory)
	view.tile_bytes.resize(56*56*4)
	view.tiles=ImageTexture.create_from_image(view._tile_image())
	var t:Territory=view.territory
	var draw=func():
		view.vision.refresh()
		var cells={}
		cells.merge(t.touched)
		cells.merge(view.stale)
		t.touched.clear()
		view.paint(cells.keys())
	var texel=func(x:int,y:int)->Array:
		var k=(y*56+x)*4
		return Array(view.tile_bytes.slice(k,k+4))
	t.add("own",0,block(10,10),3.)
	var seen=[]
	for i in 40:
		run_for(t,.1,1./30.)
		draw.call()
		seen.append(texel.call(10,10)[0])
	var smooth=seen[-1]==255
	for i in range(1,seen.size()): smooth=smooth and seen[i]>=seen[i-1] and seen[i]-seen[i-1]<=30
	check(smooth and texel.call(10,10)==[255,2,1,255],"land texture: own cell grows smoothly to R=255, faction 1 (G=2), side 0 (B=1), energy A=255")
	t.add("foe",1,block(30,10),3.,true)
	draw.call()
	check(texel.call(30,10)==[0,0,0,0],"foreign land never seen is not in the texture")
	one(view.vision,0,122,42,12.,4.)
	view.paint(view.stale.keys())
	check(texel.call(30,10)==[255,4,2,255],"seen: R=255, faction 3 (G=4), side 1 (B=2)")
	one(view.vision,0,20,200,8.,0.)
	t.remove("foe")
	run_for(t,12.)
	draw.call()
	check(t.owner_of(Vector2i(30,10))<0 and texel.call(30,10)==[255,4,2,255],"gone out of sight: still as last seen")
	one(view.vision,0,122,42,12.,4.)
	view.paint(view.stale.keys())
	check(texel.call(30,10)==[0,0,0,0],"seen again: cleared")
	# all four factions fit, whatever the side
	var kinds=[]
	view.factions=[2,0,3,1]
	for i in 4:
		t.add("f%d"%i,i,block(40,10+i*9),1.,true)
		one(view.vision,0,162,42+i*36,12.,4.)
		view.paint(t.touched.keys()+view.stale.keys())
		kinds.append(texel.call(40,10+i*9).slice(1,3))
	check(kinds==[[3,1],[1,2],[4,3],[2,4]],"four sides, any faction each: %s"%str(kinds))
	view.free()

# The picture reckons the ground LAND_HZ times a second, not every frame. Two grounds with the same buildings, put up and
# lost at the same moments, one goes frame by frame: the other gives the same land, two steps apart at the most (a plate
# begins a step late and ends a step late).
func rare_land():
	var step:float=1./preload("res://rts/fog_view.gd").LAND_HZ
	var frame:=1./72.
	var pair=[ground(),ground()]
	var when=[{},{}]          # cell and what became of it -> second
	var was=[pair[0].team.duplicate(),pair[1].team.duplicate()]
	var ready=[{},{}]
	var plan=[[0.,"add","a",0,block(10,10,3),7.,true,1.],[0.,"add","b",1,block(40,40,3),7.,true,1.],[1.03,"add","c",0,block(18,14),6.,false,1.],[2.61,"add","d",1,block(22,16),6.,false,1.25],
		[3.3,"add","e",1,block(17,22),6.,false,1.],[21.4,"remove","c"],[24.07,"add","f",1,block(18,14),5.,false,1.],[47.7,"remove","d"],[49.,"add","g",0,block(22,17),6.,false,1.]]
	var owed=0.
	var worst_fill=0.
	var clock=0.
	while clock<85.:
		for t in pair:
			for q in plan:
				if q[0]<=clock and q[0]>clock-frame:
					if q[1]=="add": t.add(q[2],q[3],q[4],q[5],q[6],q[7])
					else: t.remove(q[2])
		clock+=frame
		pair[0].step(frame)
		owed+=frame
		if owed>=step:
			pair[1].step(owed)
			owed=0.
		for n in 2:
			var t:Territory=pair[n]
			for k in t.team.size():
				if t.team[k]!=was[n][k]:
					was[n][k]=t.team[k]
					when[n][[k,t.team[k]]]=clock
				if t.team[k]>=0 and t.fill[k]>=1. and not ready[n].has([k,t.team[k]]): ready[n][[k,t.team[k]]]=clock
		if owed==0.: for k in pair[0].fill.size(): if pair[0].team[k]==pair[1].team[k]: worst_fill=maxf(worst_fill,absf(pair[0].fill[k]-pair[1].fill[k]))
	var late=[0.,0.]
	var lost=0
	for q in [when,ready]:
		var i=int(q[0]==ready[0])
		for key in q[0]:
			if not q[1].has(key): lost+=1
			else: late[i]=maxf(late[i],absf(q[0][key]-q[1][key]))
		for key in q[1]: if not q[0].has(key): lost+=1
	var other=0
	for k in pair[0].team.size(): if pair[0].team[k]!=pair[1].team[k] or absf(pair[0].fill[k]-pair[1].fill[k])>.001: other+=1
	check(when[0].size()>250 and lost==0 and other==0,"rare steps of the ground: the same %d takings and losses, cells that end otherwise %d"%[when[0].size(),lost+other])
	check(late[0]<=step*2.+frame*2. and late[1]<=step*2.+frame*2.,"and two steps apart at the most: taken or lost %.3f s, risen %.3f s, fill %.3f"%[late[0],late[1],worst_fill])

func duel_map():
	var map=preload("res://traffic27.gd").new("res://map_duel.json")
	var t=Territory.from_map(map)
	var v=Vision.from_map(map,t)
	check(v.w==224 and v.h==224 and t.size==Vector2i(56,56),"duel map: 224 m, 56x56 cells")
	var cliffs=0
	for k in t.links.size():
		var x=k%56
		if x<55 and t.links[k]&1==0: cliffs+=1
	check(cliffs>40,"cliffs found between cells: %d edges"%cliffs)
	var top=Vector2i(-19,-20)
	t.add("hq",0,block(top.x,top.y,3),5.,true)
	var high=true
	for c in t.owned(0): high=high and map.ground((Vector2(c)+Vector2(.5,.5))*4.)>2.
	check(high and t.owned(0).size()>60,"headquarters on the plateau paints %d plates, none below it"%t.owned(0).size())
	# 60 sources a side moving along, plates growing: what one frame costs
	var rng=RandomNumberGenerator.new()
	rng.seed=5
	var places=[[],[]]
	for side in 2:
		for i in 60:
			var p=Vector2(rng.randf_range(-100,100),rng.randf_range(-100,100))
			places[side].append([p,Vector2.from_angle(rng.randf()*TAU)*6.,[20.,20.,28.,16.,20.][i%5]])
	for i in 8:
		t.add("s%d"%i,i%2,block(-20+i*5,-10+(i%3)*8),3.)
	var spans=PackedInt64Array()
	var serial=v.serial
	var published=0
	for f in 900:
		var start=Time.get_ticks_usec()
		t.step(1./60.)
		if v.serial!=serial:
			serial=v.serial
			published+=1
			v.bytes(0,false)
			v.bytes(0,true)
		else: v.step(1./60.)
		var spent=Time.get_ticks_usec()-start
		# the game's own moving of the units is not counted
		for side in 2:
			var list=PackedVector4Array()
			for q in places[side]:
				q[0]+=q[1]/60.
				if absf(q[0].x)>105. or absf(q[0].y)>105.: q[1]=-q[1]
				list.append(Vector4(q[0].x,q[0].y,q[2],map.ground(q[0])))
			v.set_sources(side,list)
		if f>30: spans.append(spent)
	var sum=0.
	for s in spans: sum+=s
	spans.sort()
	var mean=sum/spans.size()/1000.
	var p99=spans[int(spans.size()*.99)]/1000.
	var worst=spans[-1]/1000.
	print("TIME mean %.2f ms, 99%% %.2f ms, worst %.2f ms, updates %.1f a second"%[mean,p99,worst,published/15.])
	check(mean<=1.,"60 sources x 2: mean %.2f ms a frame"%mean)
	check(worst<=3.,"60 sources x 2: worst frame %.2f ms"%worst)
	check(published/15.>=8. and published/15.<=10.5,"%.1f updates a second"%(published/15.))
