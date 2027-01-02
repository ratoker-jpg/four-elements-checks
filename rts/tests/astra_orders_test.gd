extends "res://rts/tests/kit.gd"
# Brief 291. Each order check starts with a fresh economy.
func _initialize():
	create_timer(110.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		print("END PASS ",passed," BAD ",failed+1)
		quit(1))
	go.call_deferred()

func go():
	await stage()
	for check in [credit,ceiling,auto_fifo,auto_unload,no_ore,limit,rally]:
		open("bare")
		rich()
		check.call()
		await close()
	await messages()
	await confirmation()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

func worker(kind:String,offset:=0.):
	var front:Vector2=hq().get_meta("front")
	var at:Vector2=hq().at+front*14.+front.orthogonal()*offset
	return sim.spawn_worker(0,kind,sim.field.settle(at,2.),front)

func build(b,kind:String)->Dictionary:
	return issue([b],{"type":"build","what":kind,"cell":cell(kind)},true)

func pair()->Array:
	var a=worker("builder",-4.)
	var b=worker("builder",4.)
	purse().reserve("busy",purse().spare())
	for u in [a,b]:
		var r=build(u,"powerplant")
		if r.done!=[u]:
			ok("credit setup: two stations",false,r.reason)
			return []
	for i in 2:
		var r=build(a,"factory")
		if r.done!=[a]:
			ok("credit setup: two waiting factories",false,r.reason)
			return []
	return [a,b]

func credit():
	var crew=pair()
	if crew.is_empty(): return
	var left=works.build.promised(crew[1])
	var r=build(crew[1],"factory")
	ok("credit: B keeps its station and can order a factory",
		left==int(sim.econ.energy.plant) and r.done==[crew[1]] and crew[1].queue[0].plan.has("waits"),
		"%d, %s"%[left,r.reason])
	r=build(crew[0],"factory")
	ok("credit: A cannot borrow from B",r.done.is_empty() and r.reason.begins_with("Нет энергии"),r.reason)

func ceiling():
	purse().plants=1
	var crew=pair()
	if crew.is_empty(): return
	var left:int=purse().cap()-purse().supply()-2*purse().energy_of("factory")
	var r=build(crew[1],"factory")
	var extra=build(crew[1],"factory")
	ok("credit: both queues share the tier ceiling",r.done==[crew[1]] and extra.done.is_empty()
		and extra.reason.begins_with("Нет энергии") and works.build.promised(crew[1])==left-purse().energy_of("factory"),
		"%s / %s"%[r.reason,extra.reason])

func auto_fifo():
	var h=worker("harvester")
	issue([h],{"type":"gather"})
	run(2.,func(): return h.order.has("went"))
	var d=works.deposits.ranked(0)[0][1]
	var to=sim.field.settle(h.pos()+Vector2(12,0),h.m.keep+.3)
	issue([h],{"type":"move","point":to},true)
	var r=issue([h],{"type":"gather","point":d.at},true)
	var waits:bool=r.done==[h] and h.order.has("went") and h.order.dep==null and h.queue.size()==2 \
		and h.queue[0].type=="move" and h.queue[1].get("dep")==d
	ok("auto: trip continues, then move, then gather",waits,"waiting %d"%h.queue.size())
	if not waits: return
	run(150.,func(): return h.order.type=="move")
	var moved:bool=h.order.type=="move" and purse().handed>0.
	run(60.,func(): return h.order.get("dep")==d)
	ok("auto: delivered, drove, took the named deposit",moved and h.order.get("dep")==d and h.queue.is_empty())

# "Hand in the load" with Shift: at once while nothing waits, else behind what waits already.
func auto_unload():
	var h=worker("harvester")
	issue([h],{"type":"gather"})
	h.job.load=10.
	var to=sim.field.settle(h.pos()+Vector2(12,0),h.m.keep+.3)
	issue([h],{"type":"move","point":to},true)
	var r=issue([h],{"type":"return_cargo"},true)
	ok("auto: handing in the load keeps the queue",r.done==[h] and h.queue.map(func(o): return o.type)==["move","return_cargo"],
		"%s, waiting %s"%[h.order.type,h.queue.map(func(o): return o.type)])
	var e=worker("harvester",6.)
	issue([e],{"type":"gather"})
	e.job.load=10.
	issue([e],{"type":"return_cargo"},true)
	ok("auto: with nothing waiting the load goes home at once",e.order.type=="return_cargo" and e.queue.is_empty(),e.order.type)

func no_ore():
	var h=worker("harvester")
	var dep=works.deposits
	for pair_ in dep.ranked(0): dep.fear(0,pair_[1])
	issue([h],{"type":"gather"})
	issue([h],{"type":"move","point":h.pos()+Vector2(12,0)},true)
	var empty:bool=dep.choose(h).is_empty()
	sim.step(DT)
	ok("auto: no ore, start queued move",empty and h.order.type=="move" and h.queue.is_empty(),h.order.type)

func limit():
	var h=worker("harvester")
	var ds=works.deposits.ranked(0)
	var order={"type":"gather","point":ds[0][1].at}
	issue([h],order)
	var n=int(sim.book.move.queue)
	for i in n:
		if issue([h],order,true).done!=[h]:
			ok("limit: every slot usable",false,str(i))
			return
	var before=h.queue.duplicate()
	var r=issue([h],{"type":"gather","point":ds[1][1].at},true)
	ok("limit: refuse next gather, keep the full queue",before.size()==n and h.queue==before
		and r.done.is_empty() and r.reason=="Очередь приказов полна","waiting %d, %s"%[h.queue.size(),r.reason])

func rally():
	var d=works.deposits.ranked(0)[0][1]
	var base=hq()
	var r=issue([base],{"type":"rally","point":d.at})
	works.produce.way_out(0)
	works.produce.headquarters(base,sim.econ.rescue.time+1.)
	var builders=of("builder")
	if r.done!=[base] or builders.size()!=1:
		ok("rally setup: free builder at headquarters",false,r.reason)
		return
	var b=builders[0]
	var gate=b.pos()
	var moving:bool=b.order.type=="move" and b.order.click==d.at
	run(90.,func(): return b.idle())
	var dist=b.pos().distance_to(d.at)
	ok("rally: free builder clears gate and stops beside ore",moving and b.idle()
		and b.pos().distance_to(gate)>4. and dist>=d.r and dist<d.r+8.,
		"%s, drove %.1f, ore %.1f (radius %.1f)"%[b.order.type,b.pos().distance_to(gate),dist,d.r])

const Shell=preload("res://rts/ui/shell.gd")
var shell
var dev

func messages():
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	dev=shell.dev
	for preset in ["ffa","2x2"]:
		shell.lobby.preset(preset)
		shell.lobby.choose("four")
		shell.chosen()
		await shell.begin()
		for i in 2: await process_frame
		var game=shell.session
		game.set_process(false)
		var m=game.sim
		if preset=="ffa":
			m.defeat(0)
			ok("player: own headquarters",game.ui.words()=="Ваш штаб пал",game.ui.words())
			await shell.begin()
			for i in 2: await process_frame
			game=shell.session
			game.set_process(false)
			m=game.sim
		dev.act("seat:none")
		dev.act("watch:0")
		var title=Shell.Look.TITLES[m.sides[0].faction]
		m.defeat(0)
		var msg=game.ui.words()
		ok("observer: fallen side named in "+preset,dev.observer and title in msg and "штаб" in msg and not "Ваш" in msg,msg)
		if preset=="2x2":
			m.clock+=5.
			ok("observer: no personal reminder",not "Твой" in game.ui.words(),game.ui.words())
		else:
			m.defeat(1)
			msg=game.ui.words()
			ok("observer: another side named",Shell.Look.TITLES[m.sides[1].faction] in msg,msg)
	shell.open_menu()
	for i in 2: await process_frame

func caption()->String:
	return dev.match_rows()[-1][2][0][1]

func press_bots():
	dev.act("bots")
	while shell.building: await process_frame
	await process_frame

func confirmation():
	var normal="Начать бот против бота"
	var confirm="Закрыть партию и начать?"
	dev.map_id="duel"
	await press_bots()
	ok("menu: start at once",shell.session!=null and dev.observer)
	var old=shell.session
	await press_bots()
	ok("observer: restart at once",dev.observer and shell.session!=old)
	dev.act("seat:0")
	dev.act("settings")
	old=shell.session
	await press_bots()
	ok("player: first press keeps match and asks",shell.session==old and not dev.observer and caption()==confirm,caption())
	if shell.session!=old: return
	await create_timer(4.1,true,false,true).timeout
	await process_frame
	ok("player: caption restored after four seconds",caption()==normal and shell.session==old,caption())
	await press_bots()
	ok("player: late press asks again",shell.session==old and caption()==confirm,caption())
	await press_bots()
	ok("player: second press starts bots",shell.session!=old and dev.observer and caption()==normal,caption())
