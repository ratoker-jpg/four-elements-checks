extends "res://rts/tests/kit.gd"
# Brief 430: the buff "opyt" of the points under both sets of rules. Under paid modifications experience gives nothing,
# there one tank gets a step of M for nothing. Real match, real points and tanks, no bots.
#   godot --headless --path . --script rts/tests/fix430_point_test.gd
const M=preload("res://rts/paid_mods.gd")
const Rules=preload("res://rts/rules.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
var things
var notes:=[]

func _initialize(): go.call_deferred()
func near(a:float,b:float)->bool: return absf(a-b)<.001

func go():
	for rules in ["","c"]:
		RulesMode.use(rules)
		await stage()
		if rules=="": await old()
		else: await paid()
		world.queue_free()
		await process_frame
	# the whole way, on ground of its own
	RulesMode.use("c")
	await stage()
	await on_the_point()
	world.queue_free()
	await process_frame
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))

func fresh():
	open("bare")
	things=sim.objects
	things.on=true
	notes=[]
	sim.note.connect(func(team,text): notes.append([team,text]))
func home(i:int)->Vector2: return hq().at+hq().get_meta("front")*30.+Vector2(i*7.-14.,0)
func tank(i:int,hull:String,hull_mod:=0,gun_mod:=0):
	return sim.spawn_tank(0,[hull,"smoky",hull_mod,gun_mod],home(i),Vector2.RIGHT)
func kit_(u)->Array: return [u.body.hull_mod,u.body.turret_mod]
func kits(list:Array)->Array: return list.map(kit_)

func old():
	fresh()
	var b:Dictionary=things.cfg.buffs.opyt
	ok("old: the buff is experience",b.title=="Опыт" and b.give=="xp" and int(b.tanks)==3 and not b.has("paid"),str(b))
	var list=[tank(0,"wasp"),tank(1,"hunter"),tank(2,"titan"),tank(3,"mammoth")]
	var money:float=purse().minerals
	things.give(0,"opyt",[list[0]])
	ok("old: 400 to three tanks, M stays, no minerals",list.map(func(u): return int(u.xp))==[400,0,400,400] and kits(list)==[[0,0],[0,0],[0,0],[0,0]] and purse().minerals==money,str(list.map(func(u): return int(u.xp))))
	await close()

func paid():
	fresh()
	var b:Dictionary=things.cfg.buffs.opyt
	ok("new: the buff is a step of M",b.title=="Прокачка" and b.give=="mod" and int(b.tanks)==1 and int(b.minerals)==40 and not b.has("paid"),str(b))
	var shared:Dictionary=Rules.all().objects.buffs.opyt
	ok("new: the numbers of the rules are not touched",shared.title=="Опыт" and shared.give=="xp" and shared.has("paid"))
	var p=purse()
	p.tier=1
	var cheap=tank(0,"wasp")
	var dear=tank(1,"mammoth")
	var money:float=p.minerals
	var elements:float=p.elements
	cheap.body.hp=cheap.body.max_hp*.5
	things.give(0,"opyt",[cheap])
	ok("the one that took the point goes first, level parts: the gun",kit_(cheap)==[0,1] and kit_(dear)==[0,0],str(kits([cheap,dear])))
	ok("at once, no order and no study asked",cheap.job.get("paid_install")==null and not works.tech.known(0,M.code("gun","smoky",1)))
	ok("nothing paid, no experience, the share of health stays",p.minerals==money and p.elements==elements and cheap.xp==0. and dear.xp==0. and near(cheap.body.hp/cheap.body.max_hp,.5),str(cheap.body.hp/cheap.body.max_hp))
	things.give(0,"opyt")
	ok("nobody took it: the dearest",kit_(dear)==[0,1],str(kit_(dear)))
	things.give(0,"opyt",[cheap])
	ok("the lower part next: the hull",kit_(cheap)==[1,1],str(kit_(cheap)))
	things.give(0,"opyt",[cheap])
	ok("one at the ceiling is passed by",kit_(cheap)==[1,1] and kit_(dear)==[1,1],str(kits([cheap,dear])))
	money=p.minerals
	things.give(0,"opyt",[cheap])
	ok("T1: never above M1, nobody left gives 40 minerals",kits([cheap,dear])==[[1,1],[1,1]] and near(p.minerals-money,40.),"+%s %s"%[p.minerals-money,kits([cheap,dear])])
	p.tier=2
	things.give(0,"opyt",[cheap])
	ok("T2: the ceiling is M2, level again: the gun",kit_(cheap)==[1,2],str(kit_(cheap)))

	# a paid installation under way is left alone
	for part in [["gun","smoky"],["hull","wasp"]]:
		for n in [1,2]: works.tech.learn(0,M.code(part[0],part[1],n))
	rich(0)
	var busy=tank(2,"wasp")
	var free=tank(3,"wasp")
	run(8.)
	var refused:=M.start(sim,busy,"gun")
	ok("a paid installation is under way",refused=="" and busy.job.get("paid_install")!=null,refused)
	elements=p.elements
	things.give(0,"opyt",[busy])
	ok("the step goes to another tank",kit_(busy)==[0,0] and busy.job.get("paid_install")!=null and (kit_(free)==[0,1] or kit_(dear)==[1,2]),str(kits([busy,free,dear])))
	run(6.,func(): return busy.job.get("paid_install")==null)
	ok("the installation ends as paid for, nothing given back",kit_(busy)==[0,1] and near(p.elements,elements),"%s %s / %s"%[kit_(busy),p.elements,elements])
	await close()

# The whole way: a tank stands on a point.
func on_the_point():
	fresh()
	run(.3)
	things.pads[0].buff="opyt"
	things.pads[0].seen={}
	var u=sim.spawn_tank(0,["wasp","smoky",0,0],things.pads[0].at,Vector2.RIGHT)
	var had:int=works.stats[0].ups
	run(float(things.cfg.capture)+2.,func(): return things.pads[0].owner==0)
	ok("taken on the point: the tank comes out with M1 of the gun",things.pads[0].owner==0 and kit_(u)==[0,1] and works.stats[0].ups==had+1,"%s %s"%[things.pads[0].owner,kit_(u)])
	ok("the side is told by the new name",notes.any(func(n): return n[0]==0 and "Прокачка" in n[1]),str(notes))
	ok("the plates read the same",things.view(0)[0].owner==0 and things.cfg.buffs.opyt.about=="одному танку M даром, некому: 40 минералов")
	await close()
