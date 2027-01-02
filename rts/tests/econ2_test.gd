extends "res://rts/tests/kit.gd"
# Queues of the factory, the harvester and the builder, research in the headquarters (briefs/247).
# Run all or pass a comma-separated list after --.
const ALL=["last_builder","builder_fed","builder_gate","queued_ore","queued_ore_own","queued_move","queued_patrol","queued_auto",
	"patrol_credit","hold_credit","station_first","station_patrol","rescue_cancel","two_builders","builder_takeover","rich_once","rich_twice"]

func _initialize(): go.call_deferred()

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=ALL
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for part in parts:
		if part not in ALL:
			print("BAD no such part: ",part)
			quit(1)
			return
		open("bare")
		rich()
		call("test_"+part)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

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

# ---------- строитель в очереди завода ----------
# Электростанция и завод, оба готовы. Пустой массив, если на карте нет места.
func works_yard()->Array:
	var at=cell("powerplant")
	if at.x==-999: return []
	var plant=put(0,"powerplant",at)
	at=cell("factory")
	if at.x==-999: return []
	return [plant,put(0,"factory",at)]

# Энергии хватает: заказанный строитель всё равно идёт первым (06, п. 2).
func test_builder_fed():
	var b=worker("builder")
	var yard=works_yard()
	if yard.is_empty():
		ok("builder_fed setup: room for the yard",false)
		return
	var f=yard[1]
	issue([f],{"type":"train","what":"harvester"})
	issue([f],{"type":"train","what":"builder"})
	run(3.)      # сборщик уже собирается
	if f.job.queue.size()!=2 or f.job.phase!="assemble" or f.job.queue[1].kind!="builder":
		ok("builder_fed setup: harvester in work, builder behind it",false,f.job.phase)
		return
	sim.hurt(b,b.hp_left)
	if purse().deficit() or not of("builder").is_empty():
		ok("builder_fed setup: enough energy and no living builder",false)
		return
	run(float(sim.econ.time.builder)+1.)
	ok("builder_fed: the paid builder comes out first with energy to spare too",
		of("builder").size()==1 and of("harvester").is_empty(),"%d builders, %d harvesters"%[of("builder").size(),of("harvester").size()])
	run(float(sim.econ.time.harvester)+1.)
	ok("builder_fed: the harvester follows it",of("harvester").size()==1 and f.job.queue.is_empty(),"%d left"%f.job.queue.size())

# Танк уже выезжает из ворот, когда гибнет строитель, и тут же дефицит: танк доезжает, следом строитель.
func test_builder_gate():
	var b=worker("builder")
	var yard=works_yard()
	if yard.is_empty():
		ok("builder_gate setup: room for the yard",false)
		return
	var plant=yard[0]
	var f=yard[1]
	issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	issue([f],{"type":"train","what":"harvester"})
	issue([f],{"type":"train","what":"builder"})
	run(60.,func(): return f.job.phase=="exit")
	if f.job.phase!="exit" or f.job.queue.size()!=3:
		ok("builder_gate setup: tank in the gate, two workers behind",false,f.job.phase)
		return
	purse().reserve("other",purse().spare())
	sim.hurt(plant,plant.hp_left)
	sim.hurt(b,b.hp_left)
	if not purse().deficit() or not of("builder").is_empty():
		ok("builder_gate setup: deficit and no living builder",false)
		return
	run(90.,func(): return not of("builder").is_empty() or not of("harvester").is_empty())
	ok("builder_gate: the tank drives out and the builder is next",
		works.stats[0].tanks==1 and of("builder").size()==1 and of("harvester").is_empty(),
		"%d tanks, %d builders, %d harvesters, %d left"%[works.stats[0].tanks,of("builder").size(),of("harvester").size(),f.job.queue.size()])

# ---------- приказы сборщика через Shift ----------
# Сборщик копает ближайшую конечную залежь по приказу. Пустой массив, если такой нет.
func digger()->Array:
	var h=worker("harvester")
	var choice=works.deposits.choose(h)
	if choice.is_empty() or choice[0].endless: return []
	issue([h],{"type":"gather","point":choice[0].at})
	return [h,choice[0]]

func endless_near(h):
	var list=works.deposits.list.filter(func(d): return d.endless)
	if list.is_empty(): return null
	list.sort_custom(func(a,b): return a.at.distance_to(h.pos())<b.at.distance_to(h.pos()))
	return list[0]

# Залежь выкопал сам: после последнего ковша берётся следующий приказ.
func test_queued_ore_own():
	var got=digger()
	if got.is_empty() or endless_near(got[0])==null:
		ok("queued_ore_own setup: finite and endless deposits",false)
		return
	var h=got[0]
	var first=got[1]
	var second=endless_near(h)
	issue([h],{"type":"gather","point":second.at},true)
	first.left=4.
	run(90.,func(): return first.dead)
	if not first.dead:
		ok("queued_ore_own setup: the first deposit dug out",false,h.job.state)
		return
	run(1.)
	ok("queued_ore_own: dug out by itself, the next deposit of the line",
		h.order.get("dep")==second and h.queue.is_empty(),"%s, %d still queued"%[h.job.state,h.queue.size()])

# «Ехать» и «патруль» за «копать».
func after_digging(type:String):
	var got=digger()
	if got.is_empty():
		ok("queued_"+type+" setup: a finite deposit",false)
		return
	var h=got[0]
	var first=got[1]
	var to=sim.field.settle(hq().at+hq().get_meta("front")*24.,h.m.keep+.3)
	issue([h],{"type":type,"point":to},true)
	run(DT)
	if h.job.dep!=first or h.queue.size()!=1:
		ok("queued_"+type+" setup: the order waits behind the digging",false)
		return
	works.deposits.take(first,first.left)
	run(1.)
	ok("queued_"+type+": starts when the deposit is gone",h.order.type==type and h.queue.is_empty(),
		"%s, %d still queued"%[h.order.type,h.queue.size()])

func test_queued_move(): after_digging("move")
func test_queued_patrol(): after_digging("patrol")

# Копает сам (G), залежи не названо: приказ ждёт конца рейса и не теряется.
func test_queued_auto():
	var h=worker("harvester")
	issue([h],{"type":"gather"})
	var to=sim.field.settle(hq().at+hq().get_meta("front")*24.,h.m.keep+.3)
	issue([h],{"type":"move","point":to},true)
	if h.order.type!="gather" or h.queue.size()!=1:
		ok("queued_auto setup: the order waits behind the digging",false,h.order.type)
		return
	run(150.,func(): return h.order.type=="move")
	ok("queued_auto: the trip is finished, then the order",h.order.type=="move" and purse().handed>0.,
		"%s, delivered %.0f"%[h.order.type,purse().handed])

# ---------- обещанная энергия ----------
func test_hold_credit():
	var b=worker("builder")
	var p=purse()
	p.reserve("other",p.spare())
	issue([b],{"type":"hold"})
	issue([b],{"type":"build","what":"powerplant","cell":cell("powerplant")},true)
	var at=cell("factory")
	if b.order.type!="hold" or b.queue.size()!=1 or at.x==-999:
		ok("hold_credit setup: station behind a post and room for factory",false)
		return
	var money=p.minerals
	var r=issue([b],{"type":"build","what":"factory","cell":at})
	ok("hold_credit: no payment against an unreachable power plant",
		r.done.is_empty() and p.minerals==money,"paid %.2f, %d queued"%[money-p.minerals,b.queue.size()])

# Контроль: станция впереди, патрулей нет: заказ принят и встаёт за ней.
func test_station_first():
	var b=worker("builder")
	var p=purse()
	p.reserve("other",p.spare())
	issue([b],{"type":"build","what":"powerplant","cell":cell("powerplant")})
	var at=cell("factory")
	var money=p.minerals
	var r=issue([b],{"type":"build","what":"factory","cell":at})
	ok("station_first: a station in the line is still counted",
		r.done==[b] and p.minerals<money and b.queue.size()==1 and b.queue[0].what=="factory",r.reason)

# Станция, за ней патруль: новый заказ лёг бы за патруль, до него никто не дойдёт.
func test_station_patrol():
	var b=worker("builder")
	var p=purse()
	p.reserve("other",p.spare())
	issue([b],{"type":"build","what":"powerplant","cell":cell("powerplant")})
	issue([b],{"type":"patrol","point":b.pos()+hq().get_meta("front")*12.},true)
	var at=cell("factory")
	if b.queue.size()!=1 or b.queue[0].type!="patrol" or at.x==-999:
		ok("station_patrol setup: patrol behind a station",false)
		return
	var money=p.minerals
	var r=issue([b],{"type":"build","what":"factory","cell":at})
	ok("station_patrol: nothing is paid for a place behind a patrol",
		r.done.is_empty() and p.minerals==money,"paid %.2f, %d queued"%[money-p.minerals,b.queue.size()])

# ---------- двое на одной стройке ----------
# Начатый и брошенный завод, по строителю с двух сторон, обоим приказ достроить.
func half_built()->Array:
	var at=cell("factory")
	if at.x==-999: return []
	var c=works.build.centre(at)
	var site=works.raise_building(0,"factory",c,maxf(0.,works.build.auto_yaw(0,"factory",at)),purse().price("factory"))
	var out=[site]
	for side in [-14.,14.]:
		var b=sim.spawn_worker(0,"builder",sim.field.settle(c+Vector2(side,0),2.),Vector2.DOWN)
		issue([b],{"type":"build","target":site})
		out.append(b)
	return out

func at_it(crew:Array)->int: return crew.filter(func(u): return u.job.state=="build").size()
func watch_crew(crew:Array,seen:Dictionary,dt:float):
	var n=at_it(crew)
	seen.most=maxi(seen.most,n)
	if n>0: seen.printing+=dt

func test_two_builders():
	var got=half_built()
	if got.is_empty() or got[1].order.type!="build" or got[2].order.type!="build":
		ok("two_builders setup: both told to finish the factory",false)
		return
	var site=got[0]
	var crew=[got[1],got[2]]
	var seen={"most":0,"printing":0.}
	var t=run(200.,func(): return site.progress>=1.,func(dt): watch_crew(crew,seen,dt))
	var alone=float(sim.econ.time.factory)/works.tech.build_rate(0)
	ok("two_builders: one builds, the other waits",site.progress>=1. and seen.most==1 and seen.printing>=alone*.95,
		"at once %d, printed %.1f s of %.1f, done at %.1f"%[seen.most,seen.printing,alone,t])
	run(20.)
	ok("two_builders: nobody is left standing with the order",crew.all(func(u): return u.order.type!="build"),
		"%s, %s"%[crew[0].order.type,crew[1].order.type])

# Того, кто строит, отозвали: ждавший берётся за стройку.
func test_builder_takeover():
	var got=half_built()
	if got.is_empty():
		ok("builder_takeover setup: room for factory",false)
		return
	var site=got[0]
	var crew=[got[1],got[2]]
	run(60.,func(): return at_it(crew)>0)
	if at_it(crew)==0:
		ok("builder_takeover setup: somebody prints",false)
		return
	var first=crew.filter(func(u): return u.job.state=="build")[0]
	issue([first],{"type":"move","point":hq().at+hq().get_meta("front")*30.})
	run(150.,func(): return site.progress>=1.)
	ok("builder_takeover: the one who waited finishes it",site.progress>=1. and first.order.type!="build","%.2f"%site.progress)

# ---------- двойной кузов ----------
# Сборщик взял ковши с бесконечной залежи и переведён на обычную. Пустой массив при сбое.
func topped(scoops_over:float)->Array:
	var h=worker("harvester")
	var far=endless_near(h)
	var choice=works.deposits.choose(h)
	if far==null or choice.is_empty() or choice[0].endless: return []
	issue([h],{"type":"gather","point":far.at})
	run(200.,func(): return h.job.load>scoops_over)
	if h.job.load<=scoops_over or purse().handed>0.: return []
	var seen={"most":h.job.load,"taken":h.job.load,"ore":choice[0].left}
	issue([h],{"type":"gather","point":choice[0].at})
	run(200.,func(): return purse().handed>0.,func(_dt): seen.most=maxf(seen.most,h.job.load))
	return [h,choice[0],seen]

# Один ковш (меньше обычного кузова): добирает обычную руду только до 80.
func test_rich_once():
	var got=topped(0.)
	if got.is_empty():
		ok("rich_once setup: one scoop of the endless deposit",false)
		return
	var seen=got[2]
	ok("rich_once: ordinary ore fills the ordinary body",seen.taken<80. and absf(purse().handed-80.)<.1 and seen.most<80.1,
		"had %.1f, most %.1f, delivered %.1f"%[seen.taken,seen.most,purse().handed])

# Два ковша (уже больше 80): везёт что есть, обычную залежь не трогает.
func test_rich_twice():
	var got=topped(90.)
	if got.is_empty():
		ok("rich_twice setup: two scoops of the endless deposit",false)
		return
	var d=got[1]
	var seen=got[2]
	ok("rich_twice: what it holds goes home, no ore on top",absf(purse().handed-seen.taken)<.1 and absf(d.left-seen.ore)<.001,
		"had %.1f, delivered %.1f, ore %.1f of %.1f"%[seen.taken,purse().handed,d.left,seen.ore])
