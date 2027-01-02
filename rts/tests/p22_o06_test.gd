extends "res://rts/tests/kit.gd"
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func go():
	RulesMode.use("s")
	await stage()
	open("bare")
	var b=sim.spawn_worker(0,"builder",sim.field.settle(hq().at+Vector2(12.,12.),2.),Vector2.RIGHT)
	var h=sim.spawn_worker(0,"harvester",sim.field.settle(hq().at+Vector2(12.,20.),2.),Vector2.RIGHT)
	var site=put(0,"separator",cell("separator"))
	site.progress=.5
	var cap:int=sim.book.move.queue
	for worker in [b,h]:
		issue([worker],{"type":"move","point":worker.pos()+Vector2(12.,0.)})
		for i in cap: worker.queue.append({"type":"move","point":worker.pos()+Vector2(i,0.)})
	h.job.load=10.
	var one=issue([b],{"type":"build","target":site},true)
	var two=issue([h],{"type":"return_cargo"},true)
	ok("resume capped",one.done.is_empty() and b.queue.size()==cap and one.reason=="Очередь приказов полна")
	ok("delivery capped",two.done.is_empty() and h.queue.size()==cap and two.reason=="Очередь приказов полна")
	b.queue.pop_back()
	h.queue.pop_back()
	ok("resume below cap accepted",issue([b],{"type":"build","target":site},true).done==[b] and b.queue.size()==cap)
	ok("delivery below cap accepted",issue([h],{"type":"return_cargo"},true).done==[h] and h.queue.size()==cap)
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)
