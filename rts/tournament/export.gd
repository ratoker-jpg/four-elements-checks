extends "res://rts/tournament/base.gd"
# The facts a participant's folder is made of, taken from the game itself: the rules as the match reads them and the
# state a bot gets on its first turn. godot --headless --path . --script rts/tournament/export.gd -- <out.json>
const Senses=preload("res://rts/senses.gd")
const Rules=preload("res://rts/rules.gd")
const Names=preload("res://rts/names.gd")
const Gateway=preload("res://rts/tournament/gateway.gd")

func _initialize(): go.call_deferred()

func spawn_builder():
	var home:Vector2=hq(0).at
	sim.spawn_worker(0,"builder",home+(-home).normalized()*9.,Vector2.DOWN)

func go():
	var args=OS.get_cmdline_user_args()
	var limits=JSON.parse_string(FileAccess.get_file_as_string("res://rts/tournament/limits.json"))
	rules_of_the_tournament(limits)
	if args.is_empty() or Rules.fault()!="":
		print("END export refused: ",Rules.fault())
		quit(1)
		return
	await stage()
	Economy.lifted=0
	open("duel")
	Senses.headless(sim)
	Rules.all_.objects.buffs=sim.objects.cfg.buffs      # the points as this match has them, not as rules.json writes them
	var home:Vector2=hq(0).at
	var toward:=(-home).normalized()
	var side:=Vector2(-toward.y,toward.x)
	var at=func(ahead:float,across:float)->Array:
		var p:Vector2=home+toward*ahead+side*across
		return [p.x,p.y]
	var tank=func(gun:String,ahead:float,across:float,hp:float)->Dictionary:
		return {"hull":"wasp","gun":gun,"m":0,"at":at.call(ahead,across),"hp":hp}
	var wrong:String=set_scene({"sides":[
		{"minerals":400,"elements":60,"buildings":[{"type":"powerplant","at":at.call(4.,18.)},{"type":"separator","at":at.call(4.,-18.)},{"type":"factory","at":at.call(18.,14.)},{"type":"laboratory","at":at.call(18.,-14.)}],
			"harvesters":[at.call(10.,6.),at.call(10.,-6.)],"tanks":[tank.call("smoky",34.,0.,1.),tank.call("smoky",34.,6.,.6),tank.call("railgun",30.,-6.,1.)]},
		{"minerals":400,"harvesters":[at.call(52.,-8.)],"tanks":[tank.call("smoky",46.,2.,1.),tank.call("isida",49.,8.,1.)]}]})
	if wrong!="":
		print("END export refused: ",wrong)
		quit(1)
		return
	spawn_builder()
	var gate=Gateway.new(sim,0,limits)
	run(1.)
	gate.snapshot(0)
	var ids=func(kind:String)->Array: return gate.own.keys().filter(func(k): return gate.own[k].kind==kind)
	var items:Dictionary=sim.works.tech.view(0).items
	var open_=items.keys().filter(func(k): return items[k].state=="ready")
	var study:String=open_[0] if open_ else ""
	gate.apply([{"units":ids.call("factory").slice(0,1),"order":{"type":"produce","hull":"wasp","gun":"smoky"}},
		{"units":ids.call("laboratory").slice(0,1),"order":{"type":"study","what":study}},
		{"units":ids.call("tank").slice(0,2),"order":{"type":"attack_move","point":at.call(52.,0.)}}])
	run(2.)
	var state:Dictionary=gate.snapshot(1)
	state.map={"origin":Gateway.point(sim.vision.org),"width":sim.vision.w,"height":sim.vision.h,"cell":4.,"cell_origin":Gateway.point(sim.stage.map.org),"headquarters":sim.bases.map(func(b): return Gateway.point(b.at))}
	var names={"hulls":Names.HULLS,"guns":Names.GUNS,"buildings":Names.BUILDINGS,"workers":Names.WORKERS}
	# the halves and buffs that mean something else under the rules of the tournament: written as this match has them
	var rules:Dictionary=Rules.all()
	var book_:Dictionary=sim.works.tech.book
	for id in ["factory_temper","harvester_cargo"]:
		if book_.has(id): rules.tech.pair[book_[id].of][id]=book_[id].gives
	FileAccess.open(args[0],FileAccess.WRITE).store_string(JSON.stringify({"rules":rules,"state":state,"names":names,"book":Book.numbers(sim),"map":Book.land(sim)},"\t"))
	print("END export ",args[0])
	await close()
	quit()
