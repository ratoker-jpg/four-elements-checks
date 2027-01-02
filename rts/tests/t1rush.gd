extends "res://rts/tests/kit.gd"
# Briefs 215 and 217: the earliest T2 a player can get by orders alone, the rival idle. Arg: "<map>[.<elements>.<seconds>.<zhila>]":
# the last three try another price of T2, another time of the research and another size of «Жила». Changes no number of the game.
# "zhila": the pad nearest to the own headquarters is made to hold «Жила» (in a match it lies there by chance).
const VARIANTS=[
	["sep",["separator"],"hq",false],
	["sep-ore",["separator"],"ore",false],
	["plant+sep",["powerplant","separator"],"ore",false],
	["2sep",["separator","powerplant","separator"],"hq",false],
	["2sep-ore",["separator","powerplant","separator"],"ore",false],
	["plant+2sep-ore",["powerplant","separator","separator"],"ore",false],
	["zhila",[],"hq",true],
	["zhila+sep",["separator"],"ore",true],
	["zhila+2sep",["separator","powerplant","separator"],"hq",true],
	["3sep",["separator","powerplant","separator","separator"],"hq",false],
	["plant+3sep-ore",["powerplant","separator","separator","separator"],"ore",false]]

func _initialize(): go.call_deferred()

var tried=[]

func go():
	var q=OS.get_cmdline_user_args()[0].split(".")
	map_name=q[0]
	if q.size()>1: tried=[int(q[1]),int(q[2]),int(q[3])]
	for v in VARIANTS: await game(v[0],v[1],v[2],v[3])
	print("END PASS 1 BAD 0")
	quit()

func game(name:String,plan:Array,where:String,zhila:bool):
	await stage()
	open("duel")
	if tried:
		sim.econ.tier.research["2"].elements=tried[0]
		sim.econ.tier.research["2"].time=tried[1]
		sim.objects.cfg.buffs.zhila.amount=tried[2]
	sim.step(1./30.)
	var home:Vector2=hq().at
	var pads=sim.objects.pads
	var pad=null
	var lay=pads.map(func(p): return p.buff)
	if zhila:
		for p in pads: if pad==null or p.at.distance_to(home)<pad.at.distance_to(home): pad=p
		for p in pads: if p!=pad and p.buff=="zhila": p.buff="klad"
		pad.buff="zhila"
		issue(of("tank"),{"type":"move","point":pad.at})
	else:
		for p in pads: if p.buff=="zhila": p.buff="klad"
	var ore=null
	for d in works.deposits.list: if ore==null or d.at.distance_to(home)<ore.at.distance_to(home): ore=d
	var b=of("builder")
	var todo=plan.duplicate()
	var queued=[false]
	var refused=[]
	var order=func():
		while todo:
			var kind:String=todo[0]
			var c=cell(kind,0,ore.at if where=="ore" else null)
			var r=issue(b,{"type":"build","what":kind,"cell":c},queued[0])
			if r.done.is_empty():
				refused.assign([[kind,r.reason]])
				return
			refused.clear()
			queued[0]=true
			todo.pop_front()
	var at={"got15":-1.,"start":-1.,"t2":-1.,"sep":-1.,"taken":-1.}
	order.call()
	var tried_at=0.
	while sim.clock<900. and at.t2<0.:
		sim.step(1./30.)
		# what there was no money for is ordered as soon as there is
		if todo and sim.clock-tried_at>=1.:
			tried_at=sim.clock
			order.call()
		if at.sep<0. and of("separator").any(func(u): return u.progress>=1.): at.sep=snappedf(sim.clock,.1)
		if at.got15<0. and purse().elements>=float(sim.econ.tier.research["2"].elements): at.got15=snappedf(sim.clock,.1)
		if at.taken<0.:
			for e in sim.objects.log: if e[1]==0 and e[2]=="zhila": at.taken=e[0]
		if at.start<0. and works.produce.can_research(0)=="":
			if not issue([hq()],{"type":"research"}).done.is_empty(): at.start=snappedf(sim.clock,.1)
		if purse().tier>=2: at.t2=snappedf(sim.clock,.1)
	at.merge({"cost":[sim.econ.tier.research["2"].elements,sim.econ.tier.research["2"].time,sim.objects.cfg.buffs.zhila.amount],"map":map_name,"variant":name,"refused":refused,"minerals":int(purse().minerals),"elements":int(purse().elements),
		"pad_m":snappedf(pad.at.distance_to(home),.1) if pad else -1.,"ore_m":snappedf(ore.at.distance_to(home),.1),"lay":lay})
	print("  DATA ",JSON.stringify(at))
	await close()
	world.queue_free()
	await process_frame
	await process_frame
