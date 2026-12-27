extends "res://rts/tests/kit.gd"

const ALL=["last_builder","queued_ore","patrol_credit","rescue_cancel"]

func _initialize(): go.call_deferred()

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=ALL
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for part in parts:
		open("bare")
		rich()
		call("test_"+part)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit()

func worker(kind:String):
	var front:Vector2=hq().get_meta("front")
	return sim.spawn_worker(0,kind,hq().at+front*14.,front)

# Заказ уже оплачен к моменту потери последнего строителя и станции.
func test_last_builder():
	var b=worker("builder")
	var at=cell("powerplant")
	if at.x==-999:
		ok("last_builder setup: room for power plant",false)
		return
	var plant=put(0,"powerplant",at)
	at=cell("factory")
	if at.x==-999:
		ok("last_builder setup: room for factory",false)
		return
	var f=put(0,"factory",at)
	issue([f],{"type":"train","what":"harvester"})
	issue([f],{"type":"train","what":"builder"})
	var line=f.job.queue
	if line.size()!=2 or line[0].kind!="harvester" or line[1].kind!="builder":
		ok("last_builder setup: both workers queued in order",false)
		return
	purse().reserve("other",purse().spare())
	sim.hurt(plant,plant.hp_left)
	sim.hurt(b,b.hp_left)
	if not purse().deficit() or not of("builder").is_empty():
		ok("last_builder setup: deficit and no living builder",false)
		return
	run(float(sim.traits.rule("builder").respawn)+2.*float(sim.econ.time.builder))
	var head="empty" if line.is_empty() else line[0].kind
	ok("last_builder: the paid builder comes out first during a deficit",
		of("builder").size()==1 and of("harvester").is_empty(),"%d left, first %s, phase %s"%[line.size(),head,f.job.phase])

# Другой сборщик исчерпал первую залежь, пока наш к ней ехал.
func test_queued_ore():
	var h=worker("harvester")
	var choice=works.deposits.choose(h)
	var endless=works.deposits.list.filter(func(d): return d.endless)
	if choice.is_empty() or choice[0].endless or endless.is_empty():
		ok("queued_ore setup: finite and endless deposits",false)
		return
	var first=choice[0]
	var second=endless[0]
	issue([h],{"type":"gather","point":first.at})
	issue([h],{"type":"gather","point":second.at},true)
	run(DT)
	if h.job.dep!=first or h.queue.size()!=1 or h.queue[0].get("dep")!=second:
		ok("queued_ore setup: both manual orders accepted",false)
		return
	works.deposits.take(first,first.left)
	run(1.)
	ok("queued_ore: the Shift order takes precedence over automatic mining",
		h.order.get("dep")==second and h.queue.is_empty(),"%s, %d still queued"%[h.job.state,h.queue.size()])

# Станция за бессрочным патрулём не даёт энергии для нового приказа без Shift.
func test_patrol_credit():
	var b=worker("builder")
	var p=purse()
	p.reserve("other",p.spare())
	issue([b],{"type":"patrol","point":b.pos()+hq().get_meta("front")*12.})
	issue([b],{"type":"build","what":"powerplant","cell":cell("powerplant")},true)
	var at=cell("factory")
	if b.order.type!="patrol" or b.queue.size()!=1 or b.queue[0].get("what")!="powerplant" or at.x==-999:
		ok("patrol_credit setup: station behind patrol and room for factory",false)
		return
	var money=p.minerals
	var r=issue([b],{"type":"build","what":"factory","cell":at},false)
	ok("patrol_credit: no payment against an unreachable power plant",
		r.done.is_empty() and p.minerals==money,"paid %.2f, %d queued"%[money-p.minerals,b.queue.size()])

# Сначала страховка, затем платное исследование. Отменяем последний заказ.
func test_rescue_cancel():
	works.produce.rescue=true
	run(DT)
	var line=hq().job.queue
	var r=issue([hq()],{"type":"research"})
	run(DT)
	var study=works.research[0]
	if line.size()!=1 or not line[0].get("rescue",false) or study==null or study.left>=study.time:
		ok("rescue_cancel setup: rescue and research both running",false,r.reason)
		return
	var p=purse()
	var money=p.minerals
	var elements=p.elements
	var share=float(sim.econ.refund_started)
	var cancel=issue([hq()],{"type":"cancel"})
	ok("rescue_cancel: cancel the study, refund both resources and keep the rescue",
		works.research[0]==null and line.size()==1 and line[0].get("rescue",false)
		and absf(p.minerals-money-study.minerals*share)<.001
		and absf(p.elements-elements-study.elements*share)<.001,cancel.reason)
