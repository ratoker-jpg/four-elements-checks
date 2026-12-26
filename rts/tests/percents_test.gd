extends "res://rts/tests/economy_test.gd"
# Percents after a perk (step 5 of the concept): auto/run.ps1 check_percents [part,part]
const PARTS=["list","lab","variants","keeps","bot"]
const Match=preload("res://rts/match.gd")
# What each variant does to a number of the tank, said here apart from the rules: times the number before it.
const TIMES={"damage":{"damage":1.1},"reload":{"reload":.9},"refill":{"reload":.9},"recharge":{"recharge":1.1},"turret":{"turret":1.1},
	"deep":{"chill":1.2,"cone":.9},"wide":{"cone":1.2,"chill":.9},"cooling":{"time":1.1},"longburn":{"stay":1.2,"ignite":.9},"quickburn":{"ignite":1.2,"stay":.9},
	"medic":{"heal":1.2,"vampire":.9},"vampire":{"damage":1.2,"vampire":1.2,"heal":.9},
	"hp":{"hp":1.1},"speed":{"speed":1.1},"turn":{"turn":1.1},"grip":{"grip":1.1,"shaken":.9}}
# which perk opens them, and a tank that carries it: [perk, hull, gun]
const OWNERS={"smoky":["smoky_reload","hunter","smoky"],"railgun":["railgun_whole","hunter","railgun"],"isida":["isida_vampire","viking","isida"],
	"wasp":["wasp_eye","wasp","twins"],"viking":["viking_close","viking","twins"],"titan":["titan_return","titan","twins"],
	"freeze":["freeze_deep","hunter","freeze"],"shotgun":["shotgun_clip","hunter","shotgun"],"vulcan":["vulcan_cool","mammoth","vulcan"],
	"hornet":["hornet_rover","hornet","twins"],"hunter":["hunter_agile","hunter","twins"],"mammoth":["mammoth_march","mammoth","twins"],
	"flamethrower":["flamethrower_soot","viking","flamethrower"],"thunder":["thunder_wide","titan","thunder"],"dictator":["dictator_shield","dictator","twins"],
	"twins":["twins_ball","viking","twins"],"ricochet":["ricochet_next","hunter","ricochet"]}
var tech

func go():
	await stage()
	Match.forced=["green","cyan"]
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		fresh()
		if arena==Vector2.ZERO: find_arena()
		await call("test_"+name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

func fresh():
	open("bare")
	tech=works.tech
	tech.free=false          # bare ground, but with the laboratory of a real match
	sim.drones.on=false
func item(id:String,team:=0)->Dictionary: return tech.view(team).items[id]
func study(b,id:String): return issue([b],{"type":"study","what":id},false,b.team)
func real(team:int,at:Vector2,hull:String,gun:String,level:=0): return tank(team,at,gun,hull,level,false)
func percents()->Array: return tech.view(0).items.values().filter(func(it): return it.kind=="percent")
func ids_of(of:String)->Array: return percents().filter(func(it): return it.of==of).map(func(it): return it.id)

# Every number of a tank a percent may touch.
func numbers(u)->Dictionary:
	var t=u.body
	var a:Dictionary=t.stats
	return {"damage":t.damage,"hit":a.get("damage_min",a.get("damage_per_sec",a.get("damage_per_shot",0.))),"burn":a.get("burn_damage_per_sec",0.),
		"chill":a.get("chill",1.),"ignite":a.get("ignite",1.),"stay":a.get("stay",1.),"cone":a.get("cone_angle",0.),"time":a.get("time_to_overheat",0.),"charge":a.get("charge",0.),
		"reload":t.gun.reload if t.turret_type in ["smoky","railgun","twins"] else a.get("reload",0.),
		"recharge":t.gun.energyRechargeSpeed if t.turret_type=="ricochet" else 0.,
		"turret":t.gun.turret_turn_speed,"turret_accel":t.gun.turretTurnAcceleration,
		"heal":a.get("heal_per_sec",0.),"vampire":a.get("self_heal_pct",0.),
		"hp":t.max_hp,"speed":t.h.maxSpeed,"top":u.m.top,"turn":t.h.maxTurnSpeed,"turning":u.m.turn,"turn_accel":t.h.turnAcceleration,
		"grip":t.h.sideAcceleration,"shaken":t.steady}
# Which of them changed by other than what was said, "" when all is as said.
func off(before:Dictionary,after:Dictionary,what:String)->String:
	var said:Dictionary=TIMES[what]
	var alias={"hit":"damage","burn":"damage","charge":"reload","turret_accel":"turret","top":"speed","turning":"turn","turn_accel":"turn"}
	var wrong=[]
	for k in before:
		var times:float=said.get(alias.get(k,k),1.)
		if absf(after[k]-before[k]*times)>.0005*maxf(1.,absf(before[k])): wrong.append("%s %.3f -> %.3f"%[k,before[k],after[k]])
	for k in said:
		if before[k]==0.: wrong.append("%s has nothing to change"%k)
	return ", ".join(wrong)

# ---------- the list ----------
func test_list():
	var all=percents()
	var count={}
	for it in all: count[it.of]=count.get(it.of,0)+1
	ok("64 percents: 3 for a gun without effects, 5 for Isida, Freeze and Flame, 4 for a hull",all.size()==64 and count=={"smoky":3,"railgun":3,"isida":5,"wasp":4,"viking":4,"titan":4,"freeze":5,"shotgun":3,"vulcan":3,"hornet":4,"hunter":4,"mammoth":4,"flamethrower":5,"thunder":3,"dictator":4,"twins":3,"ricochet":3},str(count))
	ok("each 25 elements and 30 s, none is a pair",all.all(func(it): return it.price=={"elements":25,"minerals":0} and it.time==30. and it.rival=="" and not it.gives.is_empty()))
	ok("they stand in the section of their owner, after the perks",all.all(func(it): return it.section==("guns" if it.of in tech.GUNS else "hulls")) and tech.view(0).items.keys().find("smoky_plus_damage")>tech.view(0).items.keys().find("titan_return"))
	var t={}
	for it in all: t[it.of]=it.tier
	ok("from the tier of their perk",t=={"smoky":2,"railgun":2,"isida":2,"wasp":2,"viking":2,"titan":3,"freeze":2,"shotgun":3,"vulcan":3,"hornet":2,"hunter":2,"mammoth":3,"flamethrower":2,"thunder":3,"dictator":2,"twins":2,"ricochet":3},str(t))
	var rule:Dictionary=tech.cfg.percent
	rule.rest=false
	var first=load("res://rts/tech.gd").new(sim,true)
	rule.rest=true
	ok("the later percents switched off: the six of the second wave have none",not first.book.values().any(func(it): return it.kind=="percent" and it.of in rule.rest_of) and first.book.values().filter(func(it): return it.kind=="percent").size()==64-23,str(first.book.values().filter(func(it): return it.kind=="percent").size()))
	rule.on=false
	var off_=load("res://rts/tech.gd").new(sim,true)
	rule.on=true
	ok("switched off: none",off_.book.values().all(func(it): return it.kind!="percent"))

# ---------- the laboratory ----------
func test_lab():
	var p=purse()
	p.tier=2
	rich(0,2000,300)
	put(0,"powerplant",cell("powerplant"))
	var lab=put(0,"laboratory",cell("laboratory"))
	var it=item("smoky_plus_damage")
	ok("without the perk: closed, and it says so",it.state=="closed" and it.need.size()==1 and it.need[0].what=="before" and it.need[0].id=="smoky_crit",str(it.need))
	ok("and refused",study(lab,"smoky_plus_damage").reason=="Сначала изучи перк")
	tech.learn(0,"smoky_reload")
	ok("either half of the perk opens them",ids_of("smoky").all(func(id): return item(id).state=="ready"),str(ids_of("smoky").map(func(id): return item(id).state)))
	ok("only of that gun",item("railgun_plus_damage").state=="closed")
	var had=p.elements
	ok("ordered: 25 elements at once",study(lab,"smoky_plus_damage").done==[lab] and p.elements==had-25.)
	ok("the others of that gun are shut meanwhile",item("smoky_plus_reload").state=="closed" and item("smoky_plus_reload").need==[{"what":"rival"}] and study(lab,"smoky_plus_turret").done.is_empty())
	issue([lab],{"type":"cancel"})
	ok("cancelled before it began: all back, the others open again",p.elements==had and item("smoky_plus_reload").state=="ready","%.0f of %.0f"%[p.elements,had])
	study(lab,"smoky_plus_reload")
	run(29.)
	ok("29 s: still at it",item("smoky_plus_reload").state=="active")
	run(1.2)
	ok("30 s: taken",item("smoky_plus_reload").state=="taken")
	ok("one of all, for good: the others are lost",item("smoky_plus_damage").state=="lost" and item("smoky_plus_turret").state=="lost")
	had=p.elements
	var r=study(lab,"smoky_plus_damage")
	ok("and cannot be bought",r.done.is_empty() and r.reason=="Уже взят другой процент" and p.elements==had,r.reason)
	ok("the other side has none of it",item("smoky_plus_reload",1).state!="taken" and tech.percents.taken[1].is_empty())

# ---------- every variant ----------
func test_variants():
	var seen=0
	for of in OWNERS:
		var q=OWNERS[of]
		for id in ids_of(of):
			var what:String=id.get_slice("_plus_",1)
			# a match of its own for each: a side takes only one of a kind, and wrecks would crowd the place
			await close()
			fresh()
			tech.learn(0,q[0])
			var there=real(0,arena,q[1],q[2],1)
			var before=numbers(there)
			tech.learn(0,id)
			var after=numbers(there)
			var later=real(0,arena+Vector2(8,0),q[1],q[2],1)
			var wrong=off(before,after,what)
			ok("%s: on the tank in the field"%id,wrong=="",wrong)
			wrong=off(before,numbers(later),what)
			ok("%s: and on one yet to come"%id,wrong=="",wrong)
			tech.perks.dress(later)
			wrong=off(before,numbers(later),what)
			if wrong!="": ok("%s: dressing twice adds nothing"%id,false,wrong)
			seen+=1
	ok("every one of the 64 was tried",seen==64,str(seen))

# ---------- it stays ----------
func test_keeps():
	var p=purse()
	p.tier=3
	tech.learn(0,"viking_close")
	tech.learn(0,"viking_plus_hp")
	tech.learn(0,"smoky_reload")
	tech.learn(0,"smoky_plus_turret")
	var u=real(0,arena,"viking","smoky")
	var plain=real(1,arena+Vector2(0,14),"viking","smoky")
	ok("hull and gun each have their own",absf(u.body.max_hp-plain.body.max_hp*1.1)<.01 and absf(u.body.gun.turret_turn_speed-plain.body.gun.turret_turn_speed*1.1)<.001)
	ok("a new tank is whole",u.body.hp==u.body.max_hp,"%.1f of %.1f"%[u.body.hp,u.body.max_hp])
	u.body.hp=u.body.max_hp*.5
	u.xp=600.
	run(.1)
	var r=issue([u],{"type":"upgrade","part":"hull"})
	issue([u],{"type":"upgrade","part":"gun"})
	var full:float=sim.hulls.hulls.viking.hp*sim.hulls.m_level_multipliers["1"].hp*1.1
	ok("a new level keeps both, and the share of strength",u.body.hull_mod==1 and u.body.turret_mod==1 and absf(u.body.max_hp-full)<.01 and absf(u.body.hp/u.body.max_hp-.5)<.01 and u.body.gun.turret_turn_speed==deg_to_rad(u.body.stats.turret_turn_speed) and absf(u.body.stats.turret_turn_speed-Tank.rules.types.smoky.levels[1].turret_turn_speed*1.1)<.01,"%s %.0f of %.0f"%[r.reason,u.body.hp,u.body.max_hp])
	ok("the tables of the game are untouched",Tank.rules.types.smoky.levels[1].turret_turn_speed==77.3,str(Tank.rules.types.smoky.levels[1].turret_turn_speed))
	# speed, in the running of it: the same drive from the same place, without the percent and with it
	var gone=[]
	for with_ in [false,true]:
		await close()
		fresh()
		tech.learn(0,"viking_close")
		if with_: tech.learn(0,"viking_plus_speed")
		var m=real(0,arena+Vector2(-16,0),"viking","twins")
		var from:Vector2=m.pos()
		issue([m],{"type":"move","point":from+Vector2(32,0)})
		run(2.5)
		gone.append(m.pos().distance_to(from))
	ok("it drives farther in the same time",gone[1]>gone[0]*1.03,"%.2f m against %.2f"%[gone[1],gone[0]])

# ---------- the bot ----------
func test_bot():
	tech.learn(0,"smoky_crit")
	tech.learn(0,"wasp_eye")
	var want=tech.percents.wishes(0,5)
	ok("one percent of every perk it has",want.size()==2 and want.any(func(id): return id.begins_with("smoky_plus_")) and want.any(func(id): return id.begins_with("wasp_plus_")),str(want))
	ok("the same seed, the same wishes",tech.percents.wishes(0,5)==want)
	var picked={}
	for n in 60: picked[tech.percents.wishes(0,n)[0]]=true
	ok("over the seeds every variant of a gun comes up",picked.size()==3,str(picked.keys()))
	tech.learn(0,want[0])
	ok("and not a second one",tech.percents.wishes(0,5)==[want[1]],str(tech.percents.wishes(0,5)))
