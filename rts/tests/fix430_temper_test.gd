extends "res://rts/tests/kit.gd"
# Brief 430: the tempering factory under both sets of rules. Real match, real factory and gate, no bots.
#   godot --headless --path . --script rts/tests/fix430_temper_test.gd
const M=preload("res://rts/paid_mods.gd")
const Study=preload("res://rts/ui/study.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
var gate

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
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))

func fresh()->bool:
	open("bare")
	rich(0,5000.,500.)
	for kind in ["powerplant","powerplant","factory"]:
		var c=cell(kind,0)
		if c.x==-999:
			ok("a place for the "+kind,false)
			return false
		gate=put(0,kind,c)
	return true
func order(gun_mod:=0)->String:
	return works.produce.order_tank(gate,"wasp","smoky",0,gun_mod)
# The tank of the order, once it is out of the gate.
func born():
	var had=of("tank").map(func(u): return u.id)
	run(90.,func(): return of("tank").size()>had.size())
	var found=of("tank").filter(func(u): return not u.id in had)
	return found[0] if found else null

func old():
	if not fresh(): return
	var it=works.tech.book.factory_temper
	ok("old: the text speaks of experience",Study.title(it)=="Закалка" and Study.what(it)=="новый танк уже с опытом 100",Study.what(it))
	var plain=works.produce.tank_offer(gate,"wasp","smoky")
	gate.job.fit="factory_temper"
	var offer=works.produce.tank_offer(gate,"wasp","smoky")
	ok("old: no gun for free, the price as in a plain factory",works.tech.free_gun(gate)==0 and offer.minerals==plain.minerals and offer.elements==plain.elements)
	ok("old: ordered",order()=="")
	var u=born()
	ok("old: born with 100 of experience and M0",u!=null and near(u.xp,100.) and u.body.turret_mod==0 and u.body.hull_mod==0,"-" if u==null else "%s M%d"%[u.xp,u.body.turret_mod])
	await close()

func paid():
	if not fresh(): return
	var p=purse()
	var it=works.tech.book.factory_temper
	ok("paid: the text speaks of the gun",Study.title(it)=="Закалка" and Study.what(it)=="новый танк сразу с пушкой M1" and Study.what(it,true)=="пушка M1",Study.what(it)+" / "+Study.what(it,true))
	var base:float=p.tank_elements("wasp","smoky")
	var plain=works.produce.tank_offer(gate,"wasp","smoky")
	ok("paid: plain factory gives nothing",works.tech.free_gun(gate)==0 and plain.gun_mod==0 and near(plain.elements,base))
	ok("paid: plain factory wants the study for M1",works.produce.can_tank(0,"wasp","smoky",gate,0,1)!="")

	gate.job.fit="factory_temper"
	var zero=works.produce.tank_offer(gate,"wasp","smoky",0,0)
	var one=works.produce.tank_offer(gate,"wasp","smoky",0,1)
	ok("temper: M1 of the gun costs nothing, ordered or not",zero.gun_mod==1 and one.gun_mod==1 and near(zero.elements,base) and near(one.elements,base) and zero.minerals==plain.minerals,"%s %s / %s"%[zero.elements,one.elements,base])
	ok("temper: M1 needs no study, M2 still does",works.produce.can_tank(0,"wasp","smoky",gate,0,1)=="" and works.produce.can_tank(0,"wasp","smoky",gate,0,2)!="")
	var had:float=p.elements
	var ups:int=works.stats[0].ups
	ok("temper: ordered M0",order(0)=="")
	ok("temper: the queue shows M1, paid the bare price",gate.job.queue[0].gun_mod==1 and near(had-p.elements,base))
	works.produce.cancel(gate)
	ok("temper: cancel gives back what was paid",near(p.elements,had))
	ok("temper: ordered again",order(1)=="")
	var u=born()
	ok("temper: born with gun M1, hull M0, no experience",u!=null and u.body.turret_mod==1 and u.body.hull_mod==0 and u.xp==0.)
	ok("temper: nothing charged for it and no upgrade counted",near(had-p.elements,base) and works.stats[0].ups==ups)

	# the second step is paid, the first is not
	p.tier=2
	for n in [1,2]: works.tech.learn(0,M.code("gun","smoky",n))
	var two=works.produce.tank_offer(gate,"wasp","smoky",0,2)
	gate.job.fit=""
	var full=works.produce.tank_offer(gate,"wasp","smoky",0,2)
	var first=works.produce.tank_offer(gate,"wasp","smoky",0,1)
	ok("temper: M2 costs M2 without the step to M1",near(full.elements-two.elements,first.elements-base) and two.elements>base and two.gun_mod==2,"%s %s %s"%[base,two.elements,full.elements])

	# ordered and paid before the factory was rebuilt
	had=p.elements
	ok("before the refit: M1 ordered and paid",order(1)=="" and had-p.elements>base+.001,str(had-p.elements))
	gate.job.fit="factory_temper"
	u=born()
	ok("before the refit: the step to M1 comes back at the gate",u!=null and u.body.turret_mod==1 and near(had-p.elements,base),str(had-p.elements))

	# the hall already holds an M0 tank when the refit is done
	gate.job.fit=""
	ok("in the hall: ordered M0",order(0)=="")
	run(60.,func(): return gate.job.tank!=null)
	ok("in the hall: stands there with M0",gate.job.tank!=null and gate.job.tank.turret_mod==0)
	gate.job.fit="factory_temper"
	u=born()
	ok("in the hall: leaves with M1",u!=null and u.body.turret_mod==1 and u.body.hull_mod==0)

	# the panel of the player
	s.selection.set_units([gate])
	s.controls.command("hull_wasp")
	s.controls.command("gun_smoky")
	var cmd=s.ui.commands().filter(func(x): return x.id=="assemble")
	ok("panel: the button shows gun M1 for the bare price",cmd.size()==1 and cmd[0].gun_mod==1 and near(cmd[0].elements,base),str(cmd.map(func(x): return [x.gun_mod,x.elements])))
	var options:Array=cmd[0].stage_options.gun if cmd else []
	ok("panel: M0 is shut with the reason, M1 open",options.size()==4 and str(options[0].reason).begins_with("Закалка") and options[1].reason=="",str(options))
	await close()
