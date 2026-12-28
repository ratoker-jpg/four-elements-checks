extends "res://rts/tests/kit.gd"
# Objects with buffs: auto/run.ps1 check_objectives
#   check_objectives find duel,canyon      where objects could stand on those maps (how rts/objects_pads.json was chosen)
#   check_objectives probe canyon 20:-18   what stands around a point, in cells
#   check_objectives road.0|1|2|3           on every third map, 3: on random ones: does a beacon make anybody's road longer
#   check_objectives look                  only what the picture and the plates are fed with
# Pictures: rts/tests/objects_scene.gd
# Places on every map are asked by check_maps.
const Maps=preload("res://rts/maps.gd")
const Senses=preload("res://rts/senses.gd")
const Plates=preload("res://rts/ui/objects.gd")
const Face=preload("res://rts/ui/skin.gd")
var things
var notes=[]                 # [team, text]

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	if args.size()>1 and args[0]=="find":
		for title in args[1].split(","): await find(title)
	elif args.size()>2 and args[0]=="probe": await probe(args[1],args[2])
	elif args.size()>0 and args[0]=="look":
		await stage()
		await posts()
		await plates()
	elif args.size()>0 and args[0]=="room": await room()
	elif args.size()>0 and args[0].begins_with("road."): await roads(int(args[0].get_slice(".",1)))
	else:
		await stage()
		await capture()
		await buffs()
		await speeds()
		await fog()
		if args.is_empty() or args[0]!="rules":
			await posts()
			await plates()
	print("END PASS ",passed," BAD ",failed)
	quit()

# A fresh match on bare ground with the objects switched on.
func fresh(kind:="bare"):
	open(kind)
	things=sim.objects
	things.on=true
	notes=[]
	sim.note.connect(func(team,text): notes.append([team,text]))

func tank(team:int,p:Vector2,hull:="mammoth"):
	return sim.spawn_tank(team,[hull,"smoky",0,0],p,Vector2.RIGHT)
func drop(list:Array):
	for u in list:
		sim.forget(u)
		sim.fight.remove(u.c)
		sim.fleet.remove(u.m)
		u.body.queue_free()
# Puts a chosen buff on an object, as if chance had.
func lay(i:int,id:String):
	run(.3)
	things.pads[i].buff=id
	things.pads[i].seen={}

# ---------- the object itself ----------
func capture():
	fresh()
	var cfg=things.cfg
	var pads=things.pads
	ok("duel has two objects, both on passable ground",pads.size()==2 and pads.all(func(q): return sim.field.space(q.at)>=5.),str(pads.map(func(q): return (q.at/4.).snappedf(.5))))
	ok("eight buffs in rules.json",cfg.buffs.size()==8,str(cfg.buffs.keys()))
	run(.5)
	ok("open objects hold different things",pads[0].buff!="" and pads[1].buff!="" and pads[0].buff!=pads[1].buff,"%s, %s"%[pads[0].buff,pads[1].buff])
	var same=0
	var again=0
	var seen_={}
	for k in 400:
		var i=k%2
		var had:String=pads[i].buff
		pads[i].last=had
		things.roll(i)
		if pads[0].buff==pads[1].buff: same+=1
		if pads[i].buff==had: again+=1
		seen_[pads[i].buff]=seen_.get(pads[i].buff,0)+1
	ok("400 draws: never two alike, never the same twice running, all eight come up",same==0 and again==0 and seen_.size()==8,str(seen_))
	var at:Vector2=pads[0].at
	lay(0,"klad")
	var u=tank(0,at)
	var had:float=purse().minerals
	run(float(cfg.capture)-.6)
	ok("not yet at 11.4 s",pads[0].owner==-1 and pads[0].holder==0 and pads[0].hold>10.5,"%.1f s held"%pads[0].hold)
	run(1.)
	ok("taken at 12 s: the minerals are in the purse",pads[0].owner==0 and is_equal_approx(purse().minerals-had,80.),"+%d"%(purse().minerals-had))
	ok("then shut for 180 s",pads[0].wait>178. and pads[0].wait<=180. and pads[0].buff=="","%.1f"%pads[0].wait)
	ok("everybody hears of it",notes.any(func(n): return n[0]==0) and notes.any(func(n): return n[0]==1),str(notes))
	had=purse().minerals
	run(30.)
	ok("a tank on a shut object gets nothing",is_equal_approx(purse().minerals,had) and pads[0].hold==0.)
	pads[0].wait=.5
	drop([u])
	run(1.)
	ok("opens again with something else",pads[0].wait==0. and pads[0].owner==-1 and pads[0].buff!="" and pads[0].buff!="klad" and pads[0].buff!=pads[1].buff,pads[0].buff)
	# the rule is what is drawn: an enemy in the circle stops the count, one behind its rim does not; leaving starts it over
	ok("the circle that is drawn is the one that counts",is_equal_approx(float(cfg.clear),float(cfg.radius)))
	lay(0,"klad")
	u=tank(0,at)
	run(3.)
	var foe=tank(1,sim.field.settle(at+Vector2(14,0),2.5))
	foe.body.hp=1e6
	u.body.hp=1e6
	run(4.)
	var d:float=foe.pos().distance_to(at)
	ok("an enemy behind the rim does not stop it",d>float(cfg.radius) and pads[0].hold>6. and not things.view(0)[0].contest,"%.0f m away, %.1f s held"%[d,pads[0].hold])
	drop([foe])
	foe=tank(1,sim.field.settle(at+Vector2(6,0),2.5))
	foe.body.hp=1e6
	run(3.)
	d=foe.pos().distance_to(at)
	ok("an enemy in the circle does, and we are told",d<=float(cfg.radius) and pads[0].owner==-1 and pads[0].hold==0. and things.view(0)[0].contest,"%.0f m away"%d)
	drop([foe])
	run(11.)
	ok("the count starts from nothing again",pads[0].owner==-1 and pads[0].hold>9.,"%.1f"%pads[0].hold)
	drop([u])
	run(1.)
	ok("nobody on it: nothing kept",pads[0].hold==0. and pads[0].holder==-1)
	var w=sim.spawn_worker(0,"harvester",at,Vector2.RIGHT)
	run(14.)
	ok("a worker cannot take it",pads[0].owner==-1 and pads[0].hold==0.)
	sim.hurt(w,1e9)
	things.on=false
	u=tank(0,at)
	run(14.)
	ok("switched off: nothing happens",pads[0].owner==-1 and pads[0].hold==0.)
	await close()

# ---------- what they give ----------
func buffs():
	fresh()
	var p=purse()
	var had:float=p.elements
	things.give(0,"zhila")
	ok("Жила: its elements",is_equal_approx(p.elements-had,float(things.cfg.buffs.zhila.amount)))
	var home:Vector2=hq().at+hq().get_meta("front")*30.
	var list=range(4).map(func(i): return tank(0,home+Vector2(i*5.-8.,0),["wasp","hunter","titan","mammoth"][i]))
	things.give(0,"opyt",[list[0]])
	var got=list.map(func(u): return int(u.xp))
	ok("Опыт: 400 to three tanks, the ones that took it first, then the dearest",got==[400,0,400,400],str(got))
	for u in list: u.body.hp=u.body.max_hp*.3
	var foe=tank(1,hq(1).at+hq(1).get_meta("front")*20.)
	foe.body.hp=foe.body.max_hp*.5
	things.give(0,"hospital")
	ok("Госпиталь: the whole own army is whole, the enemy's is not",list.all(func(u): return u.body.hp==u.body.max_hp) and foe.body.hp<foe.body.max_hp)
	# damage
	var hit=func(on:Node3D,by) -> float:
		on.hp=on.max_hp
		var was:float=on.hp
		sim.fight.damage(on,100.,by)
		return was-on.hp
	var mine=list[1]
	var base:float=hit.call(foe.body,mine.c)
	var house:float=hq(1).hp_left
	sim.hurt(hq(1),100.,mine.c)
	var wall:float=house-hq(1).hp_left
	things.give(0,"fury")
	var fury:float=hit.call(foe.body,mine.c)
	ok("Ярость: 25 % more damage by the own tanks",is_equal_approx(fury,base*1.25),"%.1f -> %.1f"%[base,fury])
	ok("and none by the enemy's",is_equal_approx(hit.call(mine.body,foe.c),base),"%.1f"%hit.call(mine.body,foe.c))
	house=hq(1).hp_left
	sim.hurt(hq(1),100.,mine.c)
	ok("buildings feel it too",is_equal_approx(house-hq(1).hp_left,wall*1.25),"%.1f -> %.1f"%[wall,house-hq(1).hp_left])
	things.give(0,"fury")
	ok("taken twice it does not add up",things.active(0).size()==1 and is_equal_approx(things.mult(0,"damage"),1.25))
	run(31.)
	ok("gone after 30 s",things.active(0).is_empty() and is_equal_approx(hit.call(foe.body,mine.c),base))
	things.give(0,"mark")
	ok("Метка lies on the enemy, not on the giver",things.active(0).is_empty() and things.active(1).size()==1 and things.active(1)[0].bad)
	ok("he takes 25 % more",is_equal_approx(hit.call(foe.body,mine.c),base*1.25) and is_equal_approx(hit.call(mine.body,foe.c),base))
	run(44.)
	var still=things.active(1).size()
	run(2.)
	ok("for 45 s",still==1 and things.active(1).is_empty())
	await close()

# Production and mining, measured: the same work with the buff and without.
func speeds():
	var made={}
	var mined={}
	for buffed in [false,true]:
		fresh()
		rich()
		purse().plants=10
		var f=put(0,"factory",cell("factory"))
		if buffed: things.give(0,"assembly")
		issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
		made[buffed]=run(40.,func(): return of("tank").size()>0)
		issue([f],{"type":"train","what":"harvester"})
		made["w%s"%buffed]=run(40.,func(): return of("harvester").size()>0)
		await close()
		# two harvesters of the start, a separator beside the nearest deposit, a minute of work
		fresh()
		var d=works.deposits.ranked(0)[0][1]
		put(0,"separator",cell("separator",0,d.at))
		var crew=range(2).map(func(i): return sim.spawn_worker(0,"harvester",hq().at+hq().get_meta("front")*(12.+i*6.),hq().get_meta("front")))
		issue(crew,{"type":"gather","point":d.at})
		run(40.)
		if buffed:
			things.apply(0,"mining")
			things.effects[-1].left=240.
		var was:float=purse().brought
		run(240.)
		mined[buffed]=(purse().brought-was)/4.
		await close()
	ok("Конвейер: a tank leaves the factory sooner",made[true]<made[false]-2.,"%.1f s against %.1f s"%[made[true],made[false]])
	ok("and a worker is ready twice as fast",absf(made["wtrue"]*2.-made["wfalse"])<1.,"%.1f s against %.1f s"%[made["wtrue"],made["wfalse"]])
	ok("Добыча: two harvesters bring more in a minute",mined[true]>mined[false]*1.15,"%d raw a minute against %d"%[mined[true],mined[false]])

# ---------- the beacon in the world ----------
func posts():
	fresh()
	run(.5)
	for p in things.pads:
		ok("the middle is free, the beacon stands aside and is solid",sim.field.space(p.at)>=5. and sim.field.space(p.stand)==0. and p.stand.distance_to(p.at)>=things.BACK-1. and p.stand.distance_to(p.at)<things.BACK+1.3,"%.1f free"%sim.field.space(p.at))
		var there=sim.field.settle(p.at-p.stand.direction_to(p.at)*-20.,2.)
		ok("a way leads from the open side to the middle",not sim.field.route(there,p.at).is_empty())
	var c=works.build.cell_of(things.pads[0].at)
	ok("nobody builds on the landing",works.build.ground_reason(works.build.rect_at(works.build.centre(c),4.))=="Здесь объект",works.build.ground_reason(works.build.rect_at(works.build.centre(c),4.)))
	things.on=false
	ok("switched off it holds nothing",works.build.ground_reason(works.build.rect_at(works.build.centre(c),4.))!="Здесь объект")
	await close()

# Not a check, numbers for whoever moves the objects: free ground round every beacon, sizes of the trees, crowns before the landings.
func room():
	var lands=[]
	for title in (Maps.names() if OS.get_cmdline_user_args().size()<2 or OS.get_cmdline_user_args()[1]=="" else [OS.get_cmdline_user_args()[1]]):
		if world==null:
			map_name=title
			await stage()
		else: await world.change(title)
		open("bare")
		things=sim.objects
		if title=="pass":
			var roads_=things.Site.ways(sim.field,things.places())
			for p in things.pads.slice(0,2):
				for k in 16:
					var d=Vector2.from_angle(k*TAU/16.)
					print("    at ",(p.at/4.).snappedf(.1)," way ",d.snappedf(.1)," [free, from roads] at 7.4, 8, 8.6: ",[7.4,8.,8.6].map(func(b): return [snappedf(sim.field.space(p.at+d*b),.1),snappedf(roads_.map(func(l): return things.Site.away(l,p.at+d*b)).min(),.1)]))
		print("  ",title," room ",things.pads.map(func(p): return snappedf(sim.field.space(p.stand),.1)))
		if not world.biome in lands:       # crowns: [bottom, top, half of the width] at size 1
			lands.append(world.biome)
			for n in range(4)+range(10,18):
				var m=world.Biomes.pine(n) if n<10 else world.Biomes.wood(n-10)
				var v:PackedVector3Array=m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var top:=0.
				var wide:=0.
				for q in v:
					top=maxf(top,q.y)
					wide=maxf(wide,Vector2(q.x,q.z).length())
				var low:=top
				for q in v: if Vector2(q.x,q.z).length()>wide*.55: low=minf(low,q.y)
				print("    ",world.biome," kind ",n," ",[snappedf(low,.1),snappedf(top,.1),snappedf(wide,.1)])
		await close()

# ---------- the beacon is in nobody's way ----------
# Every base to every object, with the beacons and without, for the machines that go round the trees and for those that fell them.
func roads(third:int):
	var names=Maps.names()
	# 3: some of the store of random maps, spread over it: both kinds of seats and of symmetry
	if third==3: names=Maps.pool().map(func(q): return q.id).filter(func(id): return hash(id)%4==0)
	for i in names.size():
		if third<3 and i%3!=third: continue
		if world==null:
			map_name=names[i]
			await stage()
		else: await world.change(names[i])
		var now=await detours()
		ok(names[i]+": no road to an object grows by more than 1 m",now.max()<=1.,"longest by %.1f"%now.max())
		var twins=true
		for p in things.pads:
			for t in world.map.sym:
				for q in things.pads:
					if q.at.distance_to(t*p.at)<.3 and q.stand.distance_to(t*p.stand)>.7: twins=false
		ok(names[i]+": the beacons of twins stand alike",twins,str(things.pads.map(func(p): return ((p.stand-p.at)/things.BACK).snappedf(.1))))
		ok(names[i]+": and none stands in a rock",room_.all(func(q): return q),str(room_))
		ok(names[i]+": no crown before a landing, twins cleared alike",hidden==0 and cleared_[1]==0,"%d of %d trees gone, %d without a twin"%[cleared_[0],world.map.trees.size(),cleared_[1]])
		ok(names[i]+": without those trees the roads are as even as before",even)
		# always at the top of the screen, as it was: this check has to see what was wrong with it
		if names[i]=="canyon":
			var old=await detours(true)
			ok(names[i]+": the check notices the old places",old.max()>1.,"longest by %.1f"%old.max())

var room_=[]                 # does the whole foot of every beacon stand on open ground
var cleared_=[0,0]           # trees taken away; those of them whose twin still stands
var even=true                # the same roads from every base, the trees gone
var hidden=0                 # crowns still before a landing
func detours(old:=false)->Array:
	open("bare")
	things=sim.objects
	things.on=false
	things.settle(true)       # as in the game: without the trees that hide a landing
	if old: for p in things.pads: p.stand=top_of(p.at)
	else:
		var from=Time.get_ticks_usec()
		things.Site.stands(sim.field,sim.stage.YAW,things.places(),things.BACK)
		print("  ",world.map_file.get_file()," ",things.pads.size()," places are found in ",(Time.get_ticks_usec()-from)/1000," ms")
	if not old:
		room_=things.pads.map(func(p): return things.Site.fits(sim.field,p.stand))
		var list=sim.woods.list
		var gone=list.filter(func(t): return t.back==INF)
		cleared_=[gone.size(),gone.filter(func(t): return not world.map.sym.all(func(m): return gone.any(func(q): return q.at.distance_to(m*t.at)<things.Site.PAIR*2.))).size()]
		hidden=things.Site.veils(world.map,list.filter(func(t): return t.state==sim.woods.STANDS),things.places(),sim.stage.YAW,sim.stage.PITCH).size()
	var before=all_roads()
	if not old:
		var n:int=things.pads.size()
		var rows=[]
		for t in sim.sides.size():
			var row=before.slice(t*n,(t+1)*n)
			row.sort()
			rows.append(row)
		even=true
		for k in n:
			var col=rows.map(func(row): return row[k])
			even=even and col.max()-col.min()<=col.min()*.06+3.
	things.root_posts()
	works.blocks.flush()
	var after=all_roads()
	var out=range(before.size()).map(func(i): return after[i]-before[i])
	await close()
	return out
func all_roads()->Array:
	var out=[]
	for kind in 2:
		for t in sim.sides.size():
			for p in things.pads: out.append(road(hq(t).at+hq(t).get_meta("front")*10.,p.at))
		sim.field.flip()
	return out
func top_of(at:Vector2)->Vector2:
	var up=-Vector2.from_angle(PI*.5-deg_to_rad(sim.stage.YAW))
	var best=at+up*things.BACK
	var most=-1.
	for turn in [0.,.4,-.4,.8,-.8,1.2,-1.2,1.6,-1.6]:
		var p=at+up.rotated(turn)*things.BACK
		var free=minf(sim.field.space(p),4.4)
		if free<=most+.01: continue
		most=free
		best=p
	return best

# ---------- what the plates say ----------
func plates():
	fresh()
	Senses.headless(sim)
	run(.5)
	for id in things.cfg.buffs: ok("a sign for "+id,Face.drawn("buff_"+id,64)!=null)
	ok("and one for what is not known",Face.drawn("buff_unknown",64)!=null)
	lay(0,"fury")
	var see=func(me:int,i:int=0): return Plates.read(things,me,[me]).places[i]
	ok("unknown: open, no sign",see.call(0).state=="open" and see.call(0).buff=="")
	var u=tank(0,things.pads[0].at)
	run(5.)
	var q=see.call(0)
	ok("being taken: by us, the seconds that are left, the sign",q.state=="taking" and q.who=="me" and q.left in [7,8] and q.buff=="fury" and absf(q.part-.4)<.06,str(q))
	ok("a rival is told nothing of it",see.call(1).state=="open")
	run(8.)
	q=see.call(1)
	ok("shut: whose and how long, for everybody",q.state=="shut" and q.who=="foe" and q.left>170 and q.part>.9,str(q))
	var w=Plates.read(things,0,[0]).works
	ok("our buff: name, what it does, seconds",w.size()==1 and w[0].title=="Ярость" and w[0].does=="урон +25 %" and w[0].left in [29,30] and not w[0].bad,str(w))
	things.pads[1].buff="fury"
	things.pads[1].seen={}
	var pair=[tank(0,things.pads[1].at),tank(1,sim.field.settle(things.pads[1].at+Vector2(6,0),2.5))]
	for q2 in pair: q2.body.hp=1e6
	run(2.)
	q=see.call(0,1)
	ok("a rival in the circle: the plate says so",q.state=="stuck" and q.buff=="fury" and things.pads[1].hold==0.,str(q))
	drop(pair)
	run(1.)
	ok("nobody of ours there: it is just open",see.call(0,1).state=="known",str(see.call(0,1)))
	things.give(0,"mark")
	w=Plates.read(things,0,[0]).works.filter(func(m): return m.buff=="mark")
	ok("what we laid on an enemy has its seconds on our screen too",w.size()==1 and w[0].laid and not w[0].bad and w[0].does=="по врагу +25 %" and w[0].left==45,str(w))
	w=Plates.read(things,1,[1]).works
	ok("what an enemy laid on us is marked",w.size()==1 and w[0].bad and w[0].does=="по вам +25 %",str(w))
	things.give(0,"assembly")
	var line=Plates.read(things,0,[0]).works.filter(func(m): return m.buff=="assembly")[0]
	ok("long names are cut to one word",line.title=="Конвейер" and line.does=="сборка ×2")
	things.on=false
	ok("switched off: no plates",Plates.read(things,0,[0]).places.is_empty())
	drop([u])
	await close()

# ---------- what a side knows ----------
func fog():
	fresh()
	Senses.headless(sim)
	run(.5)
	lay(0,"mark")
	var at:Vector2=things.pads[0].at
	var view=things.view(0)[0]
	ok("unscouted: the place is known, what lies there is not",view.at==at and view.buff=="" and view.title=="",str(view))
	var u=tank(0,at)
	run(1.)
	ok("scouted: the side that looks knows",things.view(0)[0].buff=="mark" and things.view(1)[0].buff=="")
	ok("the other side does not even see who is standing there",things.view(1)[0].holder==-1 and things.view(1)[0].hold==0.)
	notes=[]
	run(12.)
	var theirs=notes.filter(func(n): return n[0]==1)
	ok("a rival is told what hits it",theirs.size()==1 and "Метка" in theirs[0][1],str(theirs))
	things.pads[0].wait=.3
	drop([u])
	run(6.)
	lay(0,"klad")
	u=tank(0,at)
	notes=[]
	run(13.)
	theirs=notes.filter(func(n): return n[0]==1)
	ok("but not what a gift it never saw was",theirs.size()==1 and not "Клад" in theirs[0][1],str(theirs))
	ok("who took it and when it opens is known to all",things.view(1)[0].owner==0 and things.view(1)[0].left>170.)
	await close()

func long(line:PackedVector2Array)->float:
	var sum=0.
	for i in line.size()-1: sum+=line[i].distance_to(line[i+1])
	return sum

func road(a:Vector2,b:Vector2)->float:
	var line=sim.field.route(a,b)
	return long(line) if not line.is_empty() and line[-1].distance_to(b)<6. else INF

# What stands around a point (cells): for choosing by hand.
func probe(title:String,at:String):
	map_name=title
	await stage()
	open("bare")
	var c=Vector2(float(at.split(":")[0]),float(at.split(":")[1]))*4.
	var gates=range(sim.sides.size()).map(func(t): return hq(t).at+hq(t).get_meta("front")*10.)
	for x in range(-4,5):
		for y in range(-4,5):
			var p=c+Vector2(x,y)*6.
			if sim.field.space(p)<6.: continue
			var ways=gates.map(func(g): return road(g,p))
			var near=works.deposits.list.map(func(d): return d.at.distance_to(p)-d.r).min()
			print("  at ",(p/4.).snappedf(.1)," free ",snappedf(sim.field.space(p),.1)," raw ",int(near)," ways ",ways.map(func(v): return int(minf(v,9999.))))
	await close()

# Places that are free, far from raw material and bases, the same for every seat and as far to the side as can be.
func find(title:String):
	if world==null:
		map_name=title
		await stage()
	else: await world.change(title)
	open("bare")
	var map=world.map
	var n=sim.sides.size()
	var gates=range(n).map(func(t): return hq(t).at+hq(t).get_meta("front")*10.)
	print("  ",title," hq ",range(n).map(func(t): return (hq(t).at/4.).snappedf(.1)),"  symmetry ",map.sym.size()," half ",-map.org.x)
	var reach:float=-map.org.x
	var rough=[]
	var drops={"sides":0,"ground":0,"raw":0,"base":0,"tilt":0}
	var x:=-reach+12.
	while x<reach-10.:
		var y:=-reach+12.
		while y<reach-10.:
			var p=Vector2(x,y)
			y+=4.
			var all=[]
			for q in map.images(p):
				if not all.any(func(r): return r.distance_to(q)<2.): all.append(q)
			# one for every seat, or a pair on an axis (a map for four takes two such pairs); never two side by side
			if all.size()!=n and all.size()!=2:
				drops.sides+=1
				continue
			if all.any(func(q): return all.any(func(r): return r!=q and r.distance_to(q)<40.)): continue
			if all.any(func(q): return sim.field.space(q)<6.):
				drops.ground+=1
				continue
			if all.any(func(q): return works.deposits.list.any(func(d): return d.at.distance_to(q)<d.r+11.)):
				drops.raw+=1
				continue
			if all.any(func(q): return gates.any(func(g): return g.distance_to(q)<44.)):
				drops.base+=1
				continue
			# the straight line first: the two nearest bases about as far, and off the middle
			var far=gates.map(func(g): return g.distance_to(p))
			far.sort()
			var tilt:float=(far[1]-far[0])/far[1]
			if tilt>(.25 if n==2 else .5):
				drops.tilt+=1
				continue
			rough.append([p.length()/reach-tilt,p,all])
		x+=4.
	print("  ",title," candidates ",rough.size(),"  dropped ",drops)
	rough.sort_custom(func(a,b): return a[0]>b[0])
	var best=[]
	var lost={"road":0,"uneven":0,"tilt":0}
	for q in rough:
		var all:Array=q[2]
		var ways=range(n).map(func(t): return all.map(func(p): return road(gates[t],p)))
		if ways.any(func(row): return INF in row):
			lost.road+=1
			continue
		for row in ways: row.sort()
		# every base: the same ways to the same number of objects
		var uneven=0.
		for k in all.size():
			var col=ways.map(func(row): return row[k])
			uneven=maxf(uneven,(col.max()-col.min())/col.max())
		# every object: its two nearest bases about as far
		var tilt=0.
		for p in all:
			var two=gates.map(func(g): return road(g,p))
			two.sort()
			tilt=maxf(tilt,(two[1]-two[0])/two[1])
		# on a map that only turns, a place beside a base is the rule: every base has one of its own
		if uneven>.05 or tilt>(.2 if n==2 else .5):
			if uneven>.05: lost.uneven+=1
			else: lost.tilt+=1
			continue
		best.append([q[1].length()/reach-tilt*(2. if n==2 else .5)-uneven*3.,all,snappedf(tilt,.01),snappedf(uneven,.01),ways[0].map(func(v): return int(v))])
	print("  ",title," by road: dropped ",lost)
	best.sort_custom(func(a,b): return a[0]>b[0])
	var shown=[]
	for q in best:
		if shown.any(func(s): return s[1].any(func(p): return p.distance_to(q[1][0])<28.)): continue
		shown.append(q)
		print("  ",title," score ",snappedf(q[0],.01)," tilt ",q[2]," uneven ",q[3]," ways ",q[4]," at ",q[1].map(func(p): return (p/4.).snappedf(.1)))
		if shown.size()>=14: break
	await close()
