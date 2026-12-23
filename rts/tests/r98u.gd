extends "res://rts/tests/kit.gd"
# Review 98, control 7d6b64d: does "push" touch other orders, and does the group fall apart? check_r98u orders | line.<seed>
const Senses=preload("res://rts/senses.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	var a=OS.get_cmdline_user_args()[0].split(".")
	if a[0]=="orders": await orders_()
	else: await line_(int(a[1]))
	print("END PASS ",passed," BAD ",failed)
	quit()
var f:Vector2
var side:Vector2
func begin(on:bool,seed_:int):
	open("duel")
	for q in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: q[0].seed+=seed_*1009+q[1]
	sim.drill.push=sim.drill.push.duplicate()
	sim.drill.push.on=on
	Senses.headless(sim)
	for u in sim.units_of(0)+sim.units_of(1): if u.combat(): sim.fight.damage(u.body,1e9,null)
	run(.3)
# A long straight free stretch: [from, to]
func stretch(long:float)->Array:
	for room in [7.,5.,4.,3.]:
		for x in range(-100,101,4): for y in range(-100,101,4):
			var p=Vector2(x,y)
			if sim.field.space(p)<room or p.distance_to(hq(0).at)<40. or p.distance_to(hq(1).at)<40.: continue
			for k in 24:
				var q=p+Vector2.from_angle(k*TAU/24.)*long
				if sim.field.space(q)<room or q.distance_to(hq(0).at)<40. or q.distance_to(hq(1).at)<40.: continue
				if not sim.field.straight(p,q,room*.8): continue
				return [p,q,room]
	return []
const KIT=[["mammoth","smoky"],["wasp","smoky"],["hunter","smoky"],["hornet","railgun"],["viking","twins"],["titan","thunder"],["hunter","ricochet"],["wasp","railgun"],["viking","flamethrower"],["dictator","smoky"],["hornet","smoky"],["hunter","twins"]]
func army(team:int,n:int,at:Vector2,dir:Vector2,deep:=3)->Array:
	var out=[]
	var across=Vector2(-dir.y,dir.x)
	for i in n:
		var u=sim.spawn_tank(team,[KIT[i%12][0],KIT[i%12][1],1,1],sim.field.settle(at-dir*(i/deep)*6.+across*(i%deep-(deep-1)*.5)*5.,2.),dir)
		if u: out.append(u)
	return out
func print_()->int:
	var all=[]
	for u in sim.units.values(): all.append([u.id,u.pos(),u.hp(),u.order.type])
	return hash(all)
func orders_():
	for type in ["hold","stop","patrol","move","attack","attack_move alone"]:
		var got=[]
		var note_=[]
		var fought=[]
		for on in [false,true]:
			begin(on,3)
			var way=stretch(56.)
			if way.is_empty():
				ok("there is room for it",false)
				return
			var d:Vector2=way[0].direction_to(way[1])
			var mine=army(0,9,way[0],d)
			var foes=army(1,4,way[1] if type in ["patrol","move","attack_move alone"] else way[0]+d*(19. if type!="attack" else 44.),-d,4)
			if type=="attack":
				sim.vision.reveal(0,foes[0].pos(),30.,12.)
				run(.3)
			var said={"done":[1],"reason":""}
			for u in foes: sim.drill.start(u,{"type":"hold"})
			if type=="attack_move alone": for u in mine: issue([u],{"type":"attack_move","point":way[1]})
			elif type=="attack": said=issue(mine,{"type":"attack","target":foes[0]})
			elif type in ["patrol","move"]: issue(mine,{"type":type,"point":way[1]})
			else: issue(mine,{"type":type})
			run(25.)
			got.append(print_())
			fought.append(int(sim.works.stats[0].damage+sim.works.stats[1].damage) if said.done else -1)
			note_.append(sim.drill.pushed)
			await close()
		ok("%s: the same with the switch and without"%type,got[0]==got[1] and fought.min()>0,"%s, drove on %s, damage done in the fight %s"%[got,note_,fought])
func line_(seed_:int):
	for scene in ["nobody","a building","six defenders"]:
		var rows=[]
		for on in [false,true]:
			begin(on,seed_)
			var way=stretch(64.)
			if way.is_empty():
				ok("there is room for it",false)
				return
			var d:Vector2=way[0].direction_to(way[1])
			var mine=army(0,12,way[0],d)
			var mid:Vector2=way[0]+d*38.
			var house=null
			if scene=="a building":
				house=works.raise_building(1,"separator",works.build.centre(works.build.cell_of(mid+Vector2(-d.y,d.x)*12.)),0.,40.)
				house.progress=1.
				house.hp_left=house.full
			var foes=[]
			if scene=="six defenders":
				foes=army(1,6,way[1]-d*8.,-d,3)
				for u in foes: sim.drill.start(u,{"type":"hold"})
			issue(mine,{"type":"attack_move","point":way[1]})
			var spread=0.
			var sum=0.
			var n=0
			var there=INF
			var t=0.
			while t<45.:
				sim.step(DT)
				t+=DT
				var live=mine.filter(func(u): return u.alive)
				if live.is_empty(): break
				var along=live.map(func(u): return (u.pos()-way[0]).dot(d))
				var s_:float=along.max()-along.min()
				if t>3.:
					spread=maxf(spread,s_)
					sum+=s_
					n+=1
				if there==INF and live.filter(func(u): return u.pos().distance_to(way[1])<16.).size()>=live.size()*.75: there=t
			rows.append([snappedf(sum/maxi(1,n),.1),snappedf(spread,.1),snappedf(there,.1),mine.filter(func(u): return u.alive).size(),foes.filter(func(u): return u.alive).size(),int(house.full-(house.hp_left if house.alive else 0.)) if house else 0,sim.drill.pushed])
			await close()
		print("  ",scene,", seed ",seed_,": [length of the column on the average, longest, m; three quarters are there, s; own alive of 12; enemies alive of 6; harm to the building; drove on] without ",rows[0]," with ",rows[1])
		if scene=="nobody": ok("nobody in the way: the switch changes nothing",rows[0]==rows[1])
		else: ok("%s: the column is no longer than by a third"%scene,rows[1][0]<=rows[0][0]*1.34+1.,"%.1f and %.1f m"%[rows[0][0],rows[1][0]])
