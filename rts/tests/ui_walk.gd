extends "res://rts/tests/kit.gd"
# Five errands of a player with nothing but the mouse and what the screen shows: auto/run.ps1 check_walk
# Every press is counted. A real match with the real interface; only the money and the finished houses are given.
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
	root.size=Vector2i(1920,1080)
	await stage()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.motion=false
	shell.kind="duel"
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
	ok("почему закрыт Титан","T3" in why,why)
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
			if d==null or d.key=="" or d.get("about","")=="" or (z.off and d.lines.is_empty()): mute.append(z.id)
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
	print("END PASS ",passed," BAD ",failed)
	quit()
