extends "res://rts/tests/economy_test.gd"
# Brief 439: on the rules S a hull has its own health for each M, and the Rail is the one of the game it is taken from:
# its own damage, no loss with distance, 15 / 5 % through a line. The usual rules and C keep what they had.
# auto/run.ps1 check_hp_s
const RulesMode=preload("res://rts/rules_mode.gd")
const Rules=preload("res://rts/rules.gd")
const Feed=preload("res://rts/ui/feed.gd")
const Book=preload("res://rts/tournament/book.gd")
# the table of the brief, written out again: the test does not read it from the rules it checks
const WIKI={"wasp":[65,105,140,180],"hornet":[98,140,181,210],"hunter":[105,160,215,285],"viking":[163,226,288,315],
	"dictator":[145,215,285,345],"titan":[169,253,336,420],"mammoth":[243,343,443,500]}
const RAIL=[[50,81],[78,120],[105,160],[133,199]]
const FINAL=[1.15,1.1,1.,1.]      # the Rail outside S: its damage as rail_final left it

func go():
	await stage()
	var hulls:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://hulls.json"))
	for mode in ["s","c",""]:
		RulesMode.use(mode)
		var tag:String="rules "+(mode if mode!="" else "usual")
		ok(tag+": load",Rules.fault()=="",Rules.fault())
		open("duel")
		var want:=func(hull,m): return float(WIKI[hull][m]) if mode=="s" else float(hulls.hulls[hull].hp)*float(hulls.m_level_multipliers[str(m)].hp)
		health(tag,want)
		rail(tag,mode,want)
		if mode=="s":
			grows(want)
			await shots()
		await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit()

# a tank of the factory, the card of the screen and the book of the tournament say one number
func health(tag:String,want:Callable):
	var wrong:=[]
	var book:Dictionary=Book.numbers(sim)
	for hull in WIKI:
		for m in 4:
			var t=sim.make_tank(0,[hull,"smoky",m,0])
			var w:float=want.call(hull,m)
			if absf(t.max_hp-w)>.01 or t.hp!=t.max_hp: wrong.append("%s M%d tank %.2f for %.2f"%[hull,m,t.max_hp,w])
			var card:float=Feed.facts(hull,"smoky",m,0).values.hp
			if absf(card-w)>.01: wrong.append("%s M%d card %.2f for %.2f"%[hull,m,card,w])
			var told:float=book.hulls[hull].levels[m].hp
			if absf(told-w)>.06: wrong.append("%s M%d book %.2f for %.2f"%[hull,m,told,w])
			t.free()
	ok(tag+": health of seven hulls at four levels, in the tank, on the card and in the book",wrong.is_empty(),", ".join(wrong.slice(0,6)))

func rail(tag:String,mode:String,want:Callable):
	var damage:=[]
	var far:=[]
	var two:=[]
	for m in 4:
		var t=sim.make_tank(0,["hornet","railgun",m,m])
		var k:float=1. if mode=="s" else FINAL[m]
		if absf(t.stats.damage_min-RAIL[m][0]*k)>.01 or absf(t.stats.damage_max-RAIL[m][1]*k)>.01: damage.append("M%d %.1f-%.1f"%[m,t.stats.damage_min,t.stats.damage_max])
		var end:float=1. if mode=="s" else .5
		if absf(t.falloff(5.)-1.)>1e-6 or absf(t.falloff(t.weapon_range)-end)>1e-6 or (mode=="s" and absf(t.falloff(29.)-1.)>1e-6): far.append("M%d %.3f %.3f"%[m,t.falloff(29.),t.falloff(t.weapon_range)])
		for hull in ["wasp","hornet","hunter"]:
			if 2.*t.damage<want.call(hull,m): two.append("%s M%d: 2 x %.1f of %d"%[hull,m,t.damage,want.call(hull,m)])
		t.free()
	ok(tag+": damage of the Rail by M",damage.is_empty(),", ".join(damage))
	ok(tag+(": the Rail loses nothing with distance" if mode=="s" else ": the Rail keeps half at the end of its range"),far.is_empty(),", ".join(far))
	var one=sim.make_tank(0,["hornet","railgun",0,0])
	ok(tag+": the Rail's range is 30 m",absf(one.weapon_range-30.)<.01,"%.2f"%one.weapon_range)
	one.free()
	ok(tag+": through a line 100 / 15 / 5 %",Tank.pierce.size()==3 and Tank.pierce[0]==1. and Tank.pierce[1]==.15 and Tank.pierce[2]==.05,str(Tank.pierce))
	if mode=="s": ok("rules s: two middle hits kill a Wasp, a Hornet and a Hunter of any M",two.is_empty(),", ".join(two))

# a raise of the hull in a fight keeps the share of health
func grows(want:Callable):
	var bad:=[]
	for hull in ["wasp","hunter","mammoth"]:
		var u=sim.spawn_tank(0,[hull,"smoky",0,0],sim.open_spot(sim.bases[0].at+Vector2(14,14)),Vector2.DOWN)
		for m in [1,2,3]:
			u.body.hp=u.body.max_hp*.4
			works.apply_paid_mods(u,{"hull_to":m,"gun_to":0})
			var w:float=want.call(hull,m)
			if absf(u.body.max_hp-w)>.01 or absf(u.body.hp-w*.4)>.01: bad.append("%s M%d %.1f of %.1f"%[hull,m,u.body.hp,u.body.max_hp])
	ok("rules s: a raise of the hull keeps the share of health",bad.is_empty(),", ".join(bad))

# one shot of the same roll from 5 and from 29 m takes the same off a Mammoth
func shots():
	var took:=[]
	for d in [5.,29.]:
		await close()
		open("duel")
		for u in sim.units.values().duplicate():
			if u.combat(): sim.forget(u)
		for hb in sim.bases: if hb!=null: hb.alive=false
		if arena==Vector2.ZERO: find_arena()
		var mark=sim.spawn_tank(1,["mammoth","smoky",3,0],arena+Vector2(d*.5,0),Vector2.LEFT)
		var gun=sim.spawn_tank(0,["hornet","railgun",0,0],arena-Vector2(d*.5,0),Vector2.RIGHT)
		mark.body.cooldown=1e9      # it does not answer: nothing else draws on the dice
		issue([mark],{"type":"hold"},false,1)
		issue([gun],{"type":"hold"},false,0)
		sim.fight.rng.seed=4390
		var t:=0.
		while t<20. and mark.body.hp>=mark.body.max_hp:
			sim.step(DT)
			t+=DT
		took.append(mark.body.max_hp-mark.body.hp)
	ok("rules s: a shot from 5 m and from 29 m takes the same",took[0]>0. and absf(took[0]-took[1])<.01,"%.2f and %.2f"%[took[0],took[1]])
	ok("rules s: and it is a roll of the Rail's own damage",took[0]>=RAIL[0][0]-.01 and took[0]<=RAIL[0][1]+.01,"%.2f"%took[0])
