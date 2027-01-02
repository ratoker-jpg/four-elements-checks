extends "res://rts/tournament/base.gd"
# The facts a participant's folder is made of, taken from the game itself: the rules as the match reads them, which
# orders work under them and for whom, the studies of the laboratory, and the state a bot gets in the middle of a match
# on the map of the tournament. godot --headless --path . --script rts/tournament/export.gd -- <out.json>
const Senses=preload("res://rts/senses.gd")
const Rules=preload("res://rts/rules.gd")
const Names=preload("res://rts/names.gd")
const Gateway=preload("res://rts/tournament/gateway.gd")

func _initialize(): go.call_deferred()

func studies()->Array:
	var out:=[]
	for id in works.tech.book:
		var q:Dictionary=works.tech.book[id]
		var row:={"id":id,"kind":q.kind,"of":q.of,"tier":q.tier,"minerals":q.price.get("minerals",0),"elements":q.price.get("elements",0),"seconds":q.time,"rival":q.get("rival",""),"gives":q.get("gives",{})}
		for k in ["level","stage","part","words"]: if q.has(k): row[k]=q[k]
		out.append(row)
	return out

# A finished building near a place; "" or why it did not stand.
func stand(team:int,type:String,near:Vector2)->String:
	var c:=cell(type,team,near)
	if c==Vector2i(-999,-999): return "не встало здание "+type
	put(team,type,c)
	return ""

func tank(team:int,hull:String,gun:String,at:Vector2,share:=1.):
	var p:Vector2=sim.field.settle(at,2.5)
	var u=sim.spawn_tank(team,[hull,gun,0,0],p,(-p).normalized())
	if u!=null and share<1.:
		u.body.hp*=share
		u.seen_hp=u.body.hp
	return u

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
	var home:Vector2=hq(0).at
	var bases:=Book.bases(sim)
	var spots:=bases.map(func(q): return Vector2(q.point[0],q.point[1]))
	spots.sort_custom(func(a,b): return a.distance_squared_to(home)<b.distance_squared_to(home))
	var second:Vector2=spots[1]
	var out_of:Vector2=home+hq(0).get_meta("front")*14.
	var wrong:=""
	purse(0).tier=3
	purse(0).earn(3000.)
	purse(0).elements=200.
	# an eye at the second base first: the ground there has to be seen before anything stands on it
	var scout=tank(0,"hornet","smoky",second+(home-second).normalized()*6.)
	run(1.)
	for q in ["powerplant","powerplant","separator","factory","laboratory","workshop"]: if wrong=="": wrong=stand(0,q,home)
	if wrong=="": wrong=stand(0,"outpost",second)
	run(10.)
	if wrong=="": wrong=stand(0,"turret",home)
	var army=[tank(0,"wasp","smoky",out_of,1.),tank(0,"wasp","smoky",out_of+Vector2(5,0),.6),tank(0,"wasp","railgun",out_of+Vector2(0,5),1.)]
	for at in [out_of+Vector2(-6,3),out_of+Vector2(-3,-6)]: sim.spawn_worker(0,"harvester",sim.field.settle(at,1.5),Vector2.DOWN)
	tank(1,"wasp","smoky",out_of+hq(0).get_meta("front")*18.,1.)
	if wrong!="" or scout==null or army.has(null):
		print("END export refused: ",wrong if wrong!="" else "не встал танк")
		quit(1)
		return
	purse(0).tier=1
	purse(0).minerals=400.
	purse(0).elements=60.
	var gate=Gateway.new(sim,0,limits)
	run(1.)
	gate.snapshot(0)
	var ids=func(kind:String)->Array: return gate.own.keys().filter(func(k): return gate.own[k].kind==kind)
	gate.apply([{"units":ids.call("factory").slice(0,1),"order":{"type":"produce","hull":"hornet","gun":"smoky"}},
		{"units":ids.call("laboratory").slice(0,1),"order":{"type":"study","what":"tier2"}},
		{"units":ids.call("hq").slice(0,1),"order":{"type":"train","what":"harvester"}}])
	run(2.)
	var state:Dictionary=gate.snapshot(1)
	state.map={"origin":Gateway.point(sim.vision.org),"width":sim.vision.w,"height":sim.vision.h,"cell":4.,"cell_origin":Gateway.point(sim.stage.map.org),"headquarters":sim.bases.map(func(b): return Gateway.point(b.at))}
	var names={"hulls":Names.HULLS,"guns":Names.GUNS,"buildings":Names.BUILDINGS,"workers":Names.WORKERS,"perks":Names.PERKS}
	var needs:={}
	for q in works.build.TYPES: needs[q]={"tier":Economy.building_tier(sim.econ,q),"factory":SRules.on(sim.econ,"needs_factory") and q in sim.econ.s.needs_factory.buildings}
	var things={"buffs":sim.objects.cfg.buffs,"offered":sim.objects.offered(),"pause":sim.objects.cfg.pause,"radius":sim.objects.cfg.radius,"capture":sim.objects.cfg.capture,
		"clock":sim.objects.timed if "timed" in sim.objects else {}}
	FileAccess.open(args[0],FileAccess.WRITE).store_string(JSON.stringify({"rules":Rules.all(),"map_name":map_name,"map_title":str(sim.stage.map.data.get("title",map_name)),"map_idea":str(sim.stage.map.data.get("idea","")),"state":state,"names":names,
		"book":Book.numbers(sim),"map":Book.land(sim),"orders":orders_of(),"studies":studies(),"needs":needs,"objects":things},"\t"))
	print("END export ",args[0])
	await close()
	quit()
