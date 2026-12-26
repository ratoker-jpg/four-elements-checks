extends "res://rts/tests/kit.gd"
# Five errands of a player with nothing but the mouse and what the screen shows: auto/run.ps1 check_walk
# Every press is counted. A real match with the real interface; only the money and the finished houses are given.
const Laboratory=preload("res://rts/ui/study.gd")
const Shell=preload("res://rts/ui/shell.gd")
var shell
var hud
var presses=0
var path=[]

func _initialize(): go.call_deferred()
# The panels are fed by time, not by frames: a long wait lasts a quarter of a second as well.
func wait(n:=3):
	var till=Time.get_ticks_msec()+(250 if n>=10 else 0)
	for i in n: await process_frame
	while Time.get_ticks_msec()<till: await process_frame
func mouse(at:Vector2):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	send(e)
func press(at:Vector2,index:int,down:bool):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=index
	e.pressed=down
	send(e)
func tap(at:Vector2,what:String,index:=MOUSE_BUTTON_LEFT):
	presses+=1
	path.append(what)
	mouse(at)
	press(at,index,true)
	press(at,index,false)
	await wait()
func strike(name:String,what:String,ctrl:=false):
	presses+=1
	path.append(what)
	key(name,ctrl)
	await wait()
func spot(id:String)->Vector2:
	for p in hud.panes:
		if not p.visible: continue
		var z=p.zone_of(id)
		if z: return p.position+z.rect.get_center()*p.k()
	return Vector2.INF
func has(id:String)->bool: return spot(id).is_finite()
func on(u)->Vector2: return s.cam.project(world.place(u.at if u.building() else u.pos()))
func look(p:Vector2):
	s.cam.look_at_point(p,true)
	s.cam.place()
	await wait()
# The way to a thing that is somewhere else: what the interface offers, else a click on the map and a click on the thing.
func reach(u,care:String,what:String):
	if has(care): await tap(spot(care),"значок «%s»"%what)
	else:
		await tap(hud.minimap.position+hud.minimap.spot(u.pos() if not u.building() else u.at),"карта")
		await look(u.at if u.building() else u.pos())
		await tap(on(u),what)
func builder():
	if has("care:builder"):
		await tap(spot("care:builder"),"значок «строитель ждёт»")
		return
	await tap(spot("cmd:idle_worker"),"свободный рабочий")
	for i in 4:
		if s.selection.picked and s.selection.picked[0].kind=="builder": break
		await tap(spot("cmd:idle_worker"),"ещё раз: нужен строитель")
func rest():
	s.controls.set_mode("")
	s.selection.clear()
	await look(Vector2.ZERO)
	presses=0
	path=[]
func told(title:String,yes:bool): ok(title,yes,"действий %d: %s"%[presses,", ".join(path)])
func hint_of(id:String)->String:
	mouse(spot(id))
	await wait()
	if not hud.hint.visible: return ""
	var d=hud.hint.data
	return "%s [%s] %s | %s | %s"%[d.title,d.key,d.get("about",""),", ".join(d.get("cost",[]).map(func(q): return q[0]+" "+q[1]+("!" if q[2] else ""))),"; ".join(d.lines.map(func(l): return l[0]))]

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var args=OS.get_cmdline_user_args()
	var tall=int(args[1]) if args.size()>1 and args[1].is_valid_int() else 1080
	root.size=Vector2i(tall*16/9,tall)
	await stage()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.motion=false
	shell.kind="duel"
	if args.size()>0 and args[0]=="lab":
		await laboratory()
		print("END PASS ",passed," BAD ",failed)
		quit()
		return
	shell.begin()
	hud=shell.hud
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	rich()
	await wait(8)

	await rest()
	var home=hq().at
	var place=cell("powerplant")
	await builder()
	var first=s.selection.picked.size()==1
	await tap(spot("cmd:build_menu"),"строить")
	print("  hint: ",await hint_of("cmd:build_powerplant"))
	await tap(spot("cmd:build_powerplant"),"электростанция")
	await look(works.build.centre(place))
	mouse(s.cam.project(world.place(works.build.centre(place))))
	await tap(s.cam.project(world.place(works.build.centre(place))),"место")
	var b=of("builder")[0]
	told("поставить здание",first and b.order.type=="build")

	put(0,"powerplant",cell("powerplant"))
	var f=put(0,"factory",cell("factory"))
	await wait(20)
	await rest()
	await reach(f,"care:factory","завод")
	ok("  завод выбран",s.selection.picked==[f])
	await tap(spot("cmd:hull_hornet"),"корпус")
	await tap(spot("cmd:gun_railgun"),"пушка")
	print("  hint: ",await hint_of("cmd:assemble"))
	await tap(spot("cmd:assemble"),"собрать")
	await tap(spot("cmd:assemble"),"ещё один")
	await tap(spot("cmd:assemble"),"ещё один")
	told("собрать танк и очередь из трёх",f.job.queue.size()==3 and f.job.queue[0].hull=="hornet")

	var front=hq().get_meta("front")
	var army=[]
	for i in 4: army.append(sim.spawn_tank(0,["viking","twins",0,0],home+front*26.+Vector2(i*5.,0),front))
	army[1].xp=300.
	await wait(20)
	await rest()
	if has("care:ready"): await tap(spot("care:ready"),"значок «пора улучшать»")
	else: await tap(spot("cmd:army"),"вся армия")
	print("  hint: ",await hint_of("cmd:upgrade_hull"))
	await tap(spot("cmd:upgrade_hull"),"улучшить корпус")
	told("улучшить танк",army[1].body.hull_mod==1)

	# taking a building down is a button that is held, not clicked
	var spare=put(0,"powerplant",cell("powerplant"))
	await wait(10)
	await rest()
	await look(spare.at)
	await tap(on(spare),"электростанция")
	await wait(10)
	s.controls.command("demolish_start")
	await create_timer(1.6).timeout      # it has to be held for a second, however fast the frames come
	told("снести здание",not spare.alive)

	await rest()
	var mid=Vector2.ZERO
	for u in army: mid+=u.pos()/4.
	await look(mid)
	var from=Vector2(1e9,1e9)
	var to=-from
	for u in army:
		from=from.min(on(u)-Vector2(50,60))
		to=to.max(on(u)+Vector2(50,60))
	presses+=1
	path.append("рамка")
	mouse(from)
	press(from,MOUSE_BUTTON_LEFT,true)
	mouse(from.lerp(to,.5))
	mouse(to)
	press(to,MOUSE_BUTTON_LEFT,false)
	await wait()
	await strike("1","Ctrl+1",true)
	await tap(spot("cmd:attack_move"),"атака")
	await tap(hud.minimap.position+hud.minimap.spot(Vector2.ZERO),"место на карте")
	told("группа и атака с ходу",s.selection.groups[1].size()==4 and army.all(func(u): return u.order.type=="attack_move"))

	purse().minerals=3.
	await rest()
	s.selection.set_units([f])
	await wait(12)
	var why=await hint_of("cmd:assemble")
	print("  hint: ",why)
	told("почему нельзя собрать: видно на кнопке и в подсказке","минерал" in why and hud.card.texts.any(func(t): return "минерал" in t[1]))
	why=await hint_of("cmd:hull_titan")
	print("  hint: ",why)
	ok("почему закрыта Цитадель","T3" in why,why)
	s.selection.set_units([of("builder")[0]])
	await wait(12)
	await tap(spot("cmd:build_menu"),"строить")
	why=await hint_of("cmd:build_factory")
	print("  hint: ",why)
	ok("почему нельзя завод","минерал" in why,why)
	purse().minerals=500.
	await wait(12)
	await tap(spot("cmd:build_factory"),"завод")
	await look(home)
	mouse(on(hq()))
	await wait(14)
	ok("отказ сказан строкой",hud.message.visible,str(hud.message.data.text) if hud.message.visible else "молчит")
	s.controls.set_mode("")
	purse().minerals=0.
	var mute=[]
	for u in [army[0],of("harvester")[0],of("builder")[0],hq(),f]:
		s.selection.set_units([u])
		await wait(12)
		for z in hud.actions.zones.duplicate():
			if not z.id.begins_with("cmd:") or z.id.begins_with("cmd:cancel_queue"): continue
			await hint_of(z.id)
			var d=hud.hint.data if hud.hint.visible else null
			# the cross has no key: an order is taken back by hand only
			if d==null or (d.key=="")!=(z.id=="cmd:cancel_order") or d.get("about","")=="" or (z.off and d.lines.is_empty()): mute.append(z.id)
	ok("у каждой кнопки: что делает, клавиша, причина отказа",mute.is_empty(),str(mute))
	# a message leads to its place
	purse().minerals=500.
	sim.note_at=Vector2(30,-20)
	sim.note.emit(0,"Проверка места")
	await wait(12)
	mouse(Vector2(960,300))
	hud.said_until=0          # the last refusal of a button stays longer than a second otherwise
	hud.refresh()
	await wait()
	await tap(hud.message.position+hud.message.size*.5,"сообщение")
	ok("клик по сообщению ведёт камеру",Vector2(s.cam.goal.x,s.cam.goal.z).distance_to(Vector2(30,-20))<3.,str(s.cam.goal))
	for i in 8: works.finished_building(put(0,"separator",cell("separator"))) if cell("separator").x!=-999 else null
	await wait(12)
	ok("нехватка энергии видна",hud.warning.visible and purse().deficit(),str(purse().used()))
	s.cam.look_at_point(Vector2.ZERO,true)
	await tap(hud.warning.position+hud.warning.size*.5,"нехватка энергии")
	ok("клик ведёт к тому, что стоит",Vector2(s.cam.goal.x,s.cam.goal.z).length()>20.)
	f.job.queue.clear()
	await wait(12)
	ok("простаивающий завод виден",has("care:factory"))
	var sep=of("separator")[0]
	sep.job.store=200.
	await wait(12)
	ok("скопившееся сырьё видно",has("care:separator"))
	# all hints of the starting screens, for the eye
	s.selection.set_units([of("builder")[0]])
	await wait(12)
	for z in hud.actions.zones.duplicate(): print("  hint: ",await hint_of(z.id))
	s.selection.set_units([hq()])
	await wait(12)
	for z in hud.actions.zones.duplicate(): print("  hint: ",await hint_of(z.id))
	await laboratory()
	print("END PASS ",passed," BAD ",failed)
	quit()

# A new match: T2, the laboratory, a gun, a tank with it, the factory M1 and a tank of it. The rules are real, only the money is given.
# The other sides sleep, and the seconds are played through at once.
func pass_time(seconds:float,done:Callable):
	run(seconds,done)
	s.ui.refresh()
	hud.refresh()
	await wait(12)
# Pictures of the same walk, when it has a window: auto/run.ps1 walk_shots lab [height] -> results/78/match/<height>/
# The percents that follow a perk live in the card of the taken half: the upper one for Smoky, the lower one and all
# five variants for Isida. Picked with the mouse; nothing is cut off with the longest words there are.
func percents(b):
	var keys=func(of): return works.tech.view(0).items.values().filter(func(q): return q.kind=="percent" and q.of==of).map(func(q): return "study:"+q.id)
	ok("  после перка у Гвоздя три процента",keys.call("smoky").size()==3 and keys.call("smoky").all(func(id): return has(id)),str(keys.call("smoky")))
	purse().elements+=100.
	works.tech.learn(0,"open_isida")
	await tap(spot("node:isida"),"Тесла")
	await wait(12)
	ok("  у Теслы без перка процентов нет",keys.call("isida").size()==5 and not keys.call("isida").any(func(id): return has(id)))
	await shot("p1_before")
	works.tech.learn(0,"isida_vampire")
	await wait(12)
	var list=keys.call("isida")
	var card=hud.lab.zone_of("study:isida_vampire").rect
	ok("  после перка пять процентов внутри карточки взятой половины",list.all(func(id): return has(id) and card.encloses(hud.lab.zone_of(id).rect)),str(card))
	var cut=[]
	for id in list:
		var q=Laboratory.face(works.tech.view(0).items[id.trim_prefix("study:")])
		var room:float=hud.lab.zone_of(id).rect.size.x-6.
		if hud.lab.width(q.chip,14,800)>room or hud.lab.width(q.gain,13,700)>room: cut.append(q.chip+" "+q.gain)
		if hud.lab.width(q.what,14,500)>card.size.x-70.: cut.append(q.what)
	for q in works.tech.view(0).items.values():
		if q.kind!="perk" or keys.call(q.of).is_empty(): continue
		var face_=Laboratory.face(q)
		if hud.lab.width(face_.title,18,800)+12.+hud.lab.width(face_.brief,14,500)>card.size.x-50.-36.-12.-hud.lab.width("взято",14,700): cut.append(face_.title+": "+face_.brief)
	ok("  ни одно название и число не обрезано",cut.is_empty(),str(cut))
	var plate=Rect2(hud.lab.position,hud.lab.units*hud.lab.k())
	ok("  панель целиком на экране",Rect2(Vector2.ZERO,Vector2(root.size)).encloses(plate),str(plate))
	print("  hint: ",await hint_of("study:isida_plus_vampire"))
	await shot("p2_five")
	var had=purse().elements
	await tap(spot("study:isida_plus_medic"),"Медик")
	await wait(12)
	ok("  после заказа ветка легла",not hud.lab.raised())
	await tap(spot("node:isida"),"Изида")
	await wait(12)
	ok("  выбран мышью, остальные погасли",b.job.queue.size()==1 and b.job.queue[0].study=="isida_plus_medic" and had-purse().elements==25. and list.filter(func(id): return not id.ends_with("medic")).all(func(id): return hud.lab.zone_of(id)==null or hud.lab.zone_of(id).off),str(b.job.queue.map(func(q): return q.study)))
	run(10.)
	await shot("p3_studying")
	await pass_time(40.,func(): return b.job.queue.is_empty())
	ok("  в карточке остался только выбранный",works.tech.known(0,"isida_plus_medic") and list.filter(func(id): return has(id))==["study:isida_plus_medic"],str(list.filter(func(id): return has(id))))
	await shot("p4_chosen")
	await tap(spot("node:smoky"),"Гвоздь")
	await wait(12)
	await tap(spot("study:smoky_plus_damage"),"урон Гвоздя")
	await pass_time(40.,func(): return b.job.queue.is_empty())
	await tap(spot("node:smoky"),"Смоки")
	await wait(12)
	told("взять процент",works.tech.known(0,"smoky_plus_damage") and has("study:smoky_plus_damage") and not has("study:smoky_plus_reload"))
	await shot("p5_top")
func shot(name:String):
	if DisplayServer.get_name()=="headless": return
	s.ui.refresh()
	hud.refresh()
	await wait(30)
	hud.settle()
	await wait(3)
	await RenderingServer.frame_post_draw
	var folder="res://results/78/match/%d/"%root.size.y
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)
func news(text:String)->bool: return hud.news.any(func(q): return q.data.text==text)
func words(pane)->Array: return pane.texts.map(func(t): return t[1])
func laboratory():
	shell.begin()
	hud=shell.hud
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	sim.parts=sim.parts.filter(func(p): return not "bot" in str(p.get_script().resource_path))
	rich()
	put(0,"powerplant",cell("powerplant"))
	var f=put(0,"factory",cell("factory"))
	await wait(12)
	await rest()
	# before T2 the button says what it waits for
	s.selection.set_units([of("builder")[0]])
	await wait(12)
	await tap(spot("cmd:build_menu"),"строить")
	var why=await hint_of("cmd:build_laboratory")
	print("  hint: ",why)
	ok("лаборатория ждёт T2 и говорит об этом","Нужен T2" in why,why)
	await rest()
	await tap(hud.minimap.position+hud.minimap.spot(hq().at),"карта")
	await look(hq().at)
	await tap(on(hq()),"штаб")
	await wait(12)
	await tap(spot("cmd:research"),"изучить T2")
	await pass_time(float(sim.econ.tier.research["2"].time)+15.,func(): return purse().tier==2)
	told("дойти до T2",purse().tier==2)

	await rest()
	var place=cell("laboratory")
	await builder()
	await tap(spot("cmd:build_menu"),"строить")
	print("  hint: ",await hint_of("cmd:build_laboratory"))
	await tap(spot("cmd:build_laboratory"),"лаборатория")
	await look(works.build.centre(place))
	mouse(s.cam.project(world.place(works.build.centre(place))))
	await shot("1_place")
	await tap(s.cam.project(world.place(works.build.centre(place))),"место")
	await pass_time(120.,func(): return of("laboratory").any(func(u): return u.progress>=1.))
	var labs=of("laboratory")
	told("построить лабораторию",labs.size()==1 and labs[0].progress>=1.)
	if labs.is_empty(): return
	var b=labs[0]

	await rest()
	await reach(b,"care:laboratory","лаборатория")
	ok("  панель лаборатории открыта",s.selection.picked==[b] and hud.lab.visible and not hud.card.visible)
	s.cam.focus=s.cam.goal
	s.cam.place()
	var seen=on(b).y
	ok("  здание стоит над панелью, а не под ней",seen>150. and seen<hud.lab.position.y-60.,"%d, панель с %d"%[seen,hud.lab.position.y])
	ok("  десять пушек, без пустых обещаний",hud.lab.data.nodes.size()==10 and not "без перков" in words(hud.lab),str(words(hud.lab)))
	await tap(spot("node:freeze"),"Стужа")
	print("  hint: ",await hint_of("study:open_freeze"))
	var had=purse().elements
	await tap(spot("study:open_freeze"),"открыть")
	await wait(12)
	told("открыть пушку",b.job.queue.size()==1 and b.job.queue[0].study=="open_freeze" and purse().elements==had-8. and hud.lab.data.now!=null)
	ok("  очередь и отмена на виду",has("cmd:cancel_queue_0") and has("cmd:cancel_order"))
	# Esc closes, one thing at a time, and never takes the study back
	await tap(spot("node:isida"),"Тесла")
	await wait(12)
	key("Escape")
	await wait(12)
	ok("  Esc складывает ветку, заказ цел",not hud.lab.raised() and hud.lab.visible and b.job.queue.size()==1,"%s %s %d"%[hud.lab.raised(),hud.lab.visible,b.job.queue.size()])
	key("Escape")
	await wait(12)
	ok("  второй Esc закрывает панель, заказ цел",not hud.lab.visible and s.selection.picked.is_empty() and b.job.queue.size()==1)
	key("Escape")
	ok("  третий ничего не отменяет",b.job.queue.size()==1)
	hud.ore=s.stage.map.ores[0]
	hud.dirty=true
	await wait(12)
	var told_=hud.state.deposit!=null
	key("Escape")
	await wait(12)
	ok("  и панель залежи закрывает тоже он",told_ and hud.ore==null and hud.state.deposit==null)
	s.selection.set_units([b])
	s.ui.refresh()
	await wait(12)
	run(6.)
	await shot("2_open_freeze")
	await pass_time(20.,func(): return b.job.queue.is_empty())
	ok("  открыта, и об этом сказано",works.tech.opened(0,"freeze") and news("Изучено: Стужа") and hud.lab.data.got.any(func(q): return q.id=="open_freeze") and "Лаборатория свободна" in words(hud.lab),str(hud.news.map(func(q): return q.data.text)))

	await rest()
	await reach(f,"care:factory","завод")
	await shot("3_factory_freeze")
	await tap(spot("cmd:gun_twins"),"закрытые Близнецы")
	await wait(12)
	ok("  закрытая пушка ведёт к своей ветке в лаборатории",s.selection.picked==[b] and hud.lab.visible and hud.lab.node().of=="twins")
	await rest()
	await reach(f,"care:factory","завод")
	await tap(spot("cmd:hull_hornet"),"корпус")
	await tap(spot("cmd:gun_freeze"),"Стужа")
	await tap(spot("cmd:assemble"),"собрать")
	var fresh=func(gun,mod): return sim.units_of(0).filter(func(u): return u.combat() and u.body.turret_type==gun and u.body.hull_mod==mod and u.body.turret_mod==mod)
	await pass_time(40.,func(): return not fresh.call("freeze",0).is_empty() and f.job.queue.is_empty())
	told("собрать танк с открытой пушкой",fresh.call("freeze",0).size()==1)

	await rest()
	await reach(b,"care:laboratory","лаборатория")
	await tap(spot("tab:buildings"),"здания")
	ok("  панель открывается низкой, поле видно",not hud.lab.raised() and hud.lab.units.y<230.,"%d"%hud.lab.units.y)
	await tap(spot("node:factory"),"Завод")
	await wait(12)
	print("  hint: ",await hint_of("study:factory_m1"))
	await tap(spot("study:factory_m1"),"завод M1")
	await wait(12)
	ok("  после заказа ветка легла",not hud.lab.raised())
	told("заказать завод M1",b.job.queue.size()==1 and b.job.queue[0].study=="factory_m1")
	run(15.)
	await shot("4_factory_m1")
	await tap(spot("node:factory"),"Завод")
	await wait(12)
	why=await hint_of("study:factory_m2")
	print("  hint: ",why)
	ok("  M2 говорит, чего ждёт","T3" in why,why)
	await pass_time(50.,func(): return b.job.queue.is_empty())
	ok("  изучено, значок в верхней строке",hud.lab.data.got.any(func(q): return q.id=="factory_m1") and news("Изучено: Завод M1"),str(hud.news.map(func(q): return q.data.text)))

	# the letters belong to the page that is open: what is not drawn cannot be ordered
	sim.paused=true           # what has begun gives back only three quarters
	var spent=[]
	for page in ["buildings","workers","guns","hulls"]:
		await tap(spot("tab:"+page),page)
		for name in "QWERTYUASDFGHJKLZ".split(""):
			var elements=purse().elements
			key(name)
			await wait(1)
			if b.job.queue.is_empty(): continue
			spent.append([page,name,b.job.queue[-1].study])
			while not b.job.queue.is_empty(): works.produce.cancel(b)
			if purse().elements!=elements: spent.append("money")
	ok("  буквы заказывают только то, что нарисовано на вкладке",spent==[["guns","D","open_flamethrower"],["guns","G","open_isida"],["guns","H","open_twins"],["hulls","E","open_hunter"],["hulls","R","open_viking"],["hulls","T","open_dictator"]],str(spent))
	sim.paused=false
	await tap(spot("tab:guns"),"пушки")

	await rest()
	await reach(f,"care:factory","завод")
	ok("  на заводе есть выбор M0 и M1",has("modification:0") and has("modification:1"))
	await tap(spot("cmd:gun_smoky"),"Гвоздь")
	var dear=int(hud.state.factory.choice.minerals)
	await tap(spot("cmd:assemble"),"собрать M1")
	await shot("5_factory_choice")
	await tap(spot("modification:0"),"переключить на M0")
	await wait(12)
	var cheap=int(hud.state.factory.choice.minerals)
	await tap(spot("cmd:assemble"),"собрать M0")
	ok("  M1 дороже, цена на кнопке настоящая",dear==13 and cheap==12 and f.job.queue.map(func(q): return int(q.cost))==[13,12],"%d, %d, %s"%[dear,cheap,f.job.queue.map(func(q): return q.cost)])
	var old=fresh.call("smoky",0).size()
	await pass_time(60.,func(): return f.job.queue.is_empty())
	told("собрать M1 и M0",fresh.call("smoky",1).size()==1 and fresh.call("smoky",0).size()==old+1)

	await rest()
	s.selection.set_units(fresh.call("smoky",1))
	await look(fresh.call("smoky",1)[0].pos())
	await wait(12)
	await shot("6_tank_m1")
	await perks(b,f)
	# the laboratory switched off in the rules: no empty plate, an ordinary building
	works.tech.free=true
	s.selection.set_units([b])
	await wait(12)
	ok("лаборатория выключена правилами: пустой панели нет",not hud.lab.visible and hud.card.visible and hud.state.tech==null)
	s.selection.set_units([f])
	await wait(12)
	ok("  и на заводе всё открыто",hud.state.factory.guns.all(func(q): return q.get("study","")=="") and hud.card.visible)
	works.tech.free=false

# The same match goes on: 600 dealt, a half taken, a pair for the separator, a quicker building.
# A free place on the level of the own headquarters, not under a cliff.
func open_ground()->Vector2:
	var level=world.map.height_at(hq().at)
	var best=Vector2.INF
	for x in range(-40,41,4):
		for y in range(-40,41,4):
			var p:Vector2=hq().at+Vector2(x,y)
			if p.distance_to(hq().at)<22. or absf(world.map.height_at(p)-level)>.3 or sim.field.space(p)<4.: continue
			if not best.is_finite() or p.distance_to(hq().at)<best.distance_to(hq().at): best=p
	return best
func perks(b,f):
	purse().earn(1000.)
	purse().elements+=100.
	put(0,"powerplant",cell("powerplant"))
	var foe=sim.spawn_tank(1,["mammoth","smoky",0,0],open_ground(),-hq().get_meta("front"))
	foe.c.look=1e9            # a target that does not shoot
	foe.body.max_hp=9000.
	foe.body.hp=9000.
	await rest()
	hud.news.clear()
	await tap(spot("cmd:army"),"вся армия")
	await look(foe.pos())
	await tap(on(foe),"цель",MOUSE_BUTTON_RIGHT)
	var have=func(): return works.tech.view(0).items.smoky_crit.count.have
	await pass_time(12.,func(): return have.call()>=150)
	sim.paused=true           # the fight goes on otherwise while the plate is being read
	var part=have.call()
	hud.to_lab("smoky","guns")
	await wait(12)
	ok("  накопленное видно на стволе ветки",part>0 and part<600 and "%d / 600"%part in words(hud.lab) and has("study:smoky_crit") and hud.lab.zone_of("study:smoky_crit").off,"%d"%part)
	await shot("7_gathering")
	sim.paused=false
	await pass_time(180.,func(): return have.call()>=600)
	run(1.2)
	s.ui.refresh()
	hud.refresh()
	await wait(12)
	ok("  600 набрано боем, и об этом сказано",news("Гвоздь: выбери перк"),"%d; %s"%[have.call(),str(hud.news.map(func(q): return q.data.text))])
	foe.body.hp=1.
	run(6.,func(): return not foe.alive)
	await rest()
	await reach(b,"care:laboratory","лаборатория")
	await tap(spot("tab:guns"),"пушки")
	await tap(spot("node:smoky"),"Гвоздь")
	await wait(12)
	var crit=await hint_of("study:smoky_crit")
	print("  hint: ",crit)
	ok("  подсказка Крита говорит, что издали он слабее","издали слабее" in crit,crit)
	print("  hint: ",await hint_of("study:smoky_reload"))
	await shot("8_choice")
	ok("  до перка процентов не видно",not has("study:smoky_plus_damage") and not has("study:smoky_plus_reload"))
	await tap(spot("study:smoky_crit"),"Крит")
	await pass_time(55.,func(): return b.job.queue.is_empty())
	await tap(spot("node:smoky"),"Смоки")
	await wait(12)
	told("взять половину",works.tech.known(0,"smoky_crit") and "взято" in words(hud.lab) and "потеряно" in words(hud.lab))
	await shot("9_taken")
	await percents(b)

	await rest()
	await reach(f,"care:factory","завод")
	ok("  перк виден на заводе",hud.card.data.guns.filter(func(q): return q.perk=="smoky_crit").size()==1 and "Перк: Крит" in str(hud.card.zone_of("cmd:gun_smoky").more))
	await shot("10_factory_perk")
	var mine=sim.units_of(0).filter(func(u): return u.combat() and u.body.turret_type=="smoky")[0]
	await rest()
	await look(mine.pos())
	await tap(on(mine),"танк с Гвоздём")
	await wait(12)
	ok("  и в карточке танка, и на самом танке",s.selection.picked==[mine] and hud.card.zone_of("perk:smoky_crit")!=null and mine.c.gun_half=="smoky_crit",str(hud.card.data))
	await shot("11_tank_perk")

	await rest()
	await reach(b,"care:laboratory","лаборатория")
	await tap(spot("tab:buildings"),"здания")
	await tap(spot("node:separator"),"Сепаратор")
	print("  hint: ",await hint_of("study:separator_minerals"))
	await tap(spot("study:separator_minerals"),"Больше минералов")
	await pass_time(45.,func(): return b.job.queue.is_empty())
	told("изучить пару сепаратора",works.tech.known(0,"separator_minerals"))
	var sep=put(0,"separator",cell("separator"))
	sep.job.store=300.
	await rest()
	await look(sep.at)
	await tap(on(sep),"сепаратор")
	await wait(12)
	ok("  сепаратор предлагает перестройку и скорость",hud.fit.visible and hud.pace.visible and "10 минералов" in words(hud.card),str(words(hud.card)))
	print("  hint: ",await hint_of("refit"))
	var paid=purse().spent         # not what is left: the harvesters go on bringing
	await tap(spot("refit"),"перестроить")
	await wait(12)
	ok("  перестраивается, можно отменить",works.tech.refitting(sep) and purse().spent-paid>=50. and has("cmd:cancel_order"),"%s, заплачено %d, кнопка %s"%[works.tech.refitting(sep),purse().spent-paid,has("cmd:cancel_order")])
	run(7.)
	await shot("12_refit")
	await pass_time(20.,func(): return not works.tech.refitting(sep))
	told("перестроить сепаратор",works.tech.fit(sep)=="separator_minerals" and preload("res://rts/names.gd").minerals(int(works.tech.book.separator_minerals.gives.minerals)) in words(hud.card) and "Поставлено" in words(hud.fit))

	await rest()
	await look(sep.at)
	await tap(on(sep),"сепаратор")
	await wait(12)
	print("  hint: ",await hint_of("pace:1"))
	var used=purse().used()
	await tap(spot("pace:1"),"разогнать")
	await wait(12)
	told("разогнать здание",int(sep.job.pace)==1 and purse().used()==used+4 and int(hud.pace.data.now)==1)
	ok("  верхняя плашка знает новую скорость",int(hud.state.raw.could)==180,str(hud.state.raw.could))
	await shot("13_pace")
	# no energy left for one more
	await tap(spot("pace:0"),"обычная скорость")
	purse().reserve("q9001",purse().spare())
	await wait(12)
	var why=await hint_of("pace:1")
	print("  hint: ",why)
	ok("  без энергии разгон закрыт и сказано почему",hud.pace.zone_of("pace:1").off and "энерги" in why,why)
	purse().release("q9001")
	await wait(12)
