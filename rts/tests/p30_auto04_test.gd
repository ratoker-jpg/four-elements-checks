extends "res://rts/tests/kit.gd"
# A harvester that twice cannot reach the ore the player named says so once; the order itself is not changed.
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func fail_arrival(u,d):
	# a controlled sample of no progress for seven seconds, not a claim about the path finder
	u.job.dep=d
	u.job.state="to ore"
	u.job.spot=u.pos()+Vector2(12.,0.)
	works.deposits.claim(d,u,u.job.spot)
	u.m.halt()
	u.job.still=7.1
	works.harvest.arrive(u,0.1)
func go():
	RulesMode.use("s")
	await stage()
	open("duel")
	var workers=of("harvester")
	var ores=works.deposits.list.filter(func(d): return not d.dead and not d.endless)
	ok("fixture setup",not workers.is_empty() and not ores.is_empty())
	if not workers.is_empty() and not ores.is_empty():
		var u=workers[0]
		var d=ores[0]
		var notes=[]
		sim.note.connect(func(team:int,text:String):
			if team==0 and text.contains("не подъедет"): notes.append(text))
		issue([u],{"type":"gather","point":d.at})
		fail_arrival(u,d)
		ok("one failure says nothing",notes.is_empty())
		fail_arrival(u,d)
		ok("the second is said, the order stays",notes.size()==1 and u.order.type=="gather" and u.order.get("dep")==d,str(notes.size()))
		fail_arrival(u,d)
		ok("said once for one order",notes.size()==1,str(notes.size()))
		works.harvest.seek(u)
		ok("it goes on trying",u.job.state=="to ore" and u.order.get("dep")==d,u.job.state)
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
