extends "res://rts/tests/kit.gd"
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize(): go.call_deferred()
func finish_worker(base):
	var prev=of("harvester")
	var result=issue([base],{"type":"train","what":"harvester"})
	if result.done.is_empty():
		ok("paid order accepted",false,result.reason)
		return null
	# Controlled readiness boundary: exercise native completion, not the unrelated simulation clock.
	works.produce.turn_out(base)
	var born=of("harvester").filter(func(u): return not prev.has(u))
	ok("one new worker",born.size()==1)
	return born[0] if born.size()==1 else null
func go():
	RulesMode.use("s")
	await stage()
	open("duel")
	rich()
	purse().gift=30
	sim.explored=func(_team,_point): return true
	var ores=works.deposits.list.filter(func(d): return not d.dead and not d.endless)
	ok("live finite ores",ores.size()>=2)
	if ores.size()>=2:
		var base=hq()
		issue([base],{"type":"rally","point":ores[0].at})
		works.deposits.take(ores[0],ores[0].left)
		var a=finish_worker(base)
		if a!=null: ok("depleted rally remains auto gather",a.order.type=="gather" and a.order.get("dep")==null and a.job.auto)
		issue([base],{"type":"rally","point":ores[1].at})
		var b=finish_worker(base)
		if b!=null: ok("healthy rally unchanged",b.order.type=="gather" and b.order.get("dep")==ores[1])
		var p:Vector2=hq().at
		ok("ground rally control",works.deposits.at(p)==null)
		issue([base],{"type":"rally","point":p})
		var c=finish_worker(base)
		if c!=null: ok("ground rally stays move",c.order.type=="move" and not c.job.auto)
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
