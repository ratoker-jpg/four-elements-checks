extends RefCounted
# How the test plays the training. By default it does what a newcomer would: clicks what the commander points at.
const Lessons=preload("res://rts/tutorial/lessons.gd")
const FAST=5.
var q                        # tutorial_test.gd
var by_keys=false
var pics={}
func _init(test): q=test
var t:
	get: return q.shell.tutor
var kit:
	get: return q.kit
func open(n:int):
	await q.shell.teach(n)
	await kit.frames(12)
func id()->String: return str(t.now().get("id","")) if t and not t.over else "-"
func place_in(name:String)->int:
	for i in Lessons.LIST.size(): if Lessons.LIST[i].lesson().id==name: return i
	return -1
func pic(name:String):
	if not q.shots or pics.has(name): return
	pics[name]=true
	await kit.frames(50)
	await q.shot("%02d_%s"%[pics.size(),name.replace(".","_")])
# One action towards the end of the step.
func act():
	var aim:Dictionary=t.target
	var name=id()
	if has_method("do_"+name.replace(".","_")):
		await call("do_"+name.replace(".","_"))
		return
	if aim.is_empty():
		await fast(10)
		return
	if aim.kind=="zone":
		if by_keys and aim.get("key","")!="":
			var code=""
			for k in ["cmd:"]: code=aim.id.trim_prefix(k)
			await kit.key(OS.get_keycode_string(t.ctl.keys[code]) if t.ctl.keys.has(code) else aim.key)
		else: await kit.tap(aim.rect.get_center())
		await kit.frames(8)
	elif t.ctl.mode=="place":
		var p=kit.screen(aim.at)
		if not kit.clear_at(p):
			await kit.look(aim.at)
			p=kit.screen(aim.at)
		await kit.mouse(p)
		await kit.frames(25)
		await pic(name+".ghost")
		await kit.tap(kit.screen(aim.at))
		await kit.frames(15)
	else:
		var u=t.nearest(t.sim.units.values().filter(func(v): return v.alive and v.team==t.me),aim.at)
		if u: await kit.pick(u)
		await kit.frames(6)
func fast(n:int):
	Engine.time_scale=FAST
	await kit.frames(n)
	Engine.time_scale=1.
func everybody():
	if by_keys or t.army().size()<2: await kit.key("F2")
	else: await round_army()
func round_army():
	var list=t.army()
	await kit.look(kit.middle(list))
	var r=Rect2(kit.on(list[0]),Vector2.ZERO)
	for u in list: r=r.expand(kit.on(u))
	r=r.grow(45.)
	await kit.drag(r.position,r.end)
	await kit.frames(6)
func do_look_pan():
	if by_keys or q.shots:
		await kit.hold("Right",.6)
		await kit.hold("Down",.8)
	else: await kit.tap(kit.hud.minimap.position+kit.hud.minimap.spot(Vector2.ZERO))
	await kit.frames(8)
func do_look_near():
	await kit.mouse(Vector2(960,500))
	await kit.wheel(3)
	await kit.frames(10)
	await kit.wheel(-3)
	await kit.frames(10)
func do_look_home():
	if by_keys: await kit.key("Backspace")
	else: await kit.tap(kit.hud.minimap.position+kit.hud.minimap.spot(t.home()))
	await kit.frames(20)
func do_ore_send():
	var d=t.memory.get("ore")
	if not t.picked("harvester"): await kit.pick(t.mine("harvester")[0])
	elif d==null: await kit.frames(3)
	elif by_keys:
		await kit.key("G")
		await kit.ground(d.at,MOUSE_BUTTON_LEFT)
	else: await kit.ground(d.at)
func do_ore_left():
	if t.memory.get("ore"): await kit.ground(t.memory.ore.at,MOUSE_BUTTON_LEFT)
	await kit.frames(6)
func do_ore_idle():
	if by_keys: await kit.key("F1")
	elif t.target.get("kind","")=="zone": await kit.tap(t.target.rect.get_center())
	await kit.frames(6)
func do_orders_box(): await round_army()
func do_orders_army(): await everybody()
func do_orders_move():
	if not t.picked("tank"): await everybody()
	elif t.target.has("at"): await kit.ground(t.target.at)
func do_orders_attack():
	if not t.picked("tank"): await everybody()
	elif t.ctl.mode=="attack_move":
		if t.target.has("at"): await kit.ground(t.target.at,MOUSE_BUTTON_LEFT)
	elif not kit.clear_at(kit.screen(t.ahead(50.,-28.))): await kit.look(t.ahead(50.,-28.))
	elif by_keys: await kit.key("A")
	else: await kit.button("cmd:attack_move")
func do_orders_queue():
	if not t.picked("tank"): await everybody()
	kit.shift=true
	await kit.ground(t.target.at if t.target.has("at") else t.ahead(40.))
	kit.shift=false
	await kit.frames(6)
var sent=-99.
func do_fight_hill():
	if not t.did("everybody") or t.sel.picked.size()<t.army().size(): await kit.key("F2")
	if t.sim.clock-sent>25. or t.sim.clock<sent:
		sent=t.sim.clock
		await kit.ground(t.memory.hill)
	await fast(10)
func do_fight_first():
	if t.sim.clock-sent>12. or t.sim.clock<sent or not t.fighting():
		sent=t.sim.clock
		var at=t.guests_left()[0].pos() if t.guests_left() else t.home()
		if not kit.clear_at(kit.screen(at)): await kit.look(at)
		await kit.key("F2")
		await kit.key("A")
		await kit.frames(6)
		await pic("fight.aim")
		if t.guests_left(): await kit.ground(t.guests_left()[0].pos(),MOUSE_BUTTON_LEFT)
		await kit.frames(150)
		await pic("fight.middle")
	await fast(10)
func do_fight_back():
	var u=t.memory.hurt
	if u and t.sel.picked!=[u]: await kit.pick(u)
	elif t.sim.clock-sent>15.:
		sent=t.sim.clock
		await kit.ground(t.ahead(18.))
	await fast(10)
func do_growth_up():
	if not t.memory.pupil in t.sel.picked: await kit.pick(t.memory.pupil)
	elif by_keys: await kit.key("X")
	else: await kit.button("cmd:upgrade_gun")
	await kit.frames(6)
func do_win_go():
	if t.sim.clock-sent>45. or t.sim.clock<sent:
		sent=t.sim.clock
		await kit.key("F2")
		if by_keys: await kit.key("A")
		else: await kit.button("cmd:attack_move")
		await kit.frames(20)
		await pic("win.map")
		await kit.tap(kit.hud.minimap.position+kit.hud.minimap.spot(t.sim.bases[t.foe].at))
	await fast(12)
# Plays the running lesson to its end; `quiet` tells nothing. True when it is done.
func play(limit:=420.)->bool:
	var n=t.lesson
	var last=""
	var real=Time.get_ticks_msec()
	var till=t.sim.clock+limit
	while t and not t.over and t.lesson==n and t.sim.clock<till:
		if id()!=last or t.resting>0.:
			if t.resting>0.: await kit.frames(4)
			else:
				last=id()
				await kit.frames(4)
				if id()==last: await pic(last)
			continue
		if t.now().get("wait",false):
			Engine.time_scale=1. if q.shots and t.lived<.5 else FAST
			await kit.frames(10)
			Engine.time_scale=1.
		else: await act()
	Engine.time_scale=1.
	var good=t!=null and (t.over or t.lesson!=n)
	print("  холм %s, деньги %d, танков %d, часы %.0f"%[t.memory.get("hill"),t.money(),t.army().size(),t.sim.clock])
	q.ok("урок %d «%s» %s"%[n+1,Lessons.LIST[n].lesson().title,"клавишами" if by_keys else "мышью"],good,"" if good else "застрял на "+last+", цель "+str(t.target))
	print("  %.0f с настоящих"%((Time.get_ticks_msec()-real)/1000.))
	return good
func part_mouse():
	by_keys=false
	await open(0)
	while t and not t.over: if not await play(): return
	await pic("end")
func part_keys():
	by_keys=true
	await open(0)
	while t and not t.over: if not await play(): return
func part_trouble():
	by_keys=false
	await open(place_in("builder"))
	# nothing is done: the words change after 20 and 45 seconds
	var text=t.plate.data.text
	Engine.time_scale=FAST
	while t.idle<21. and t.told<1: await kit.frames(2)
	q.ok("через 20 секунд другими словами",t.told==1 and t.plate.data.text!=text and t.idle<21.,"%.1f с"%t.idle)
	text=t.plate.data.text
	while t.idle<46. and t.told<2: await kit.frames(2)
	q.ok("через 45 подробнее",t.told==2 and t.plate.data.text!=text)
	Engine.time_scale=1.
	await pic("again")
	# the builder is lost in the middle of the way
	var b=t.mine("builder")[0]
	t.sim.hurt(b,9999.)
	await kit.frames(20)
	q.ok("потерянный строитель вернулся",t.mine("builder").size()==1 and t.mine("builder")[0]!=b and "троител" in t.plate.data.text)
	await pic("lost_builder")
	# the purse is empty
	t.sim.purses[t.me].minerals=0.
	Engine.time_scale=FAST
	while t.now().get("cost",0)==0 and t.now().id=="builder.pick": await act()
	var end=t.sim.clock+12.
	t.sim.purses[t.me].minerals=0.
	while t.sim.clock<end and t.money()<35.: await kit.frames(2)
	Engine.time_scale=1.
	q.ok("пустой кошелёк пополнен",t.money()>=35.)
	# skipping: a step and all
	var was=id()
	await kit.tap(t.zone_at("skip"))
	await kit.frames(6)
	q.ok("шаг пропущен",id()!=was,was+" → "+id())
	# done before it was asked for
	await open(place_in("builder"))
	t.sel.set_units([t.mine("builder")[0]])
	t.sim.orders.issue(t.me,t.mine("builder"),{"type":"build","what":"powerplant","cell":t.sim.works.build.cell_of(t.best_place("powerplant")),"yaw":-1.},false)
	await kit.frames(12)
	q.ok("сделанное раньше засчитано",id()=="builder.energy" or t.resting>0.,id())
	# what was dug out in a lesson is back in the next match
	var deposits=t.sim.works.deposits
	var full=deposits.list.size()
	var tiny=deposits.list.filter(func(d): return d.klass=="tiny")[0]
	deposits.take(tiny,99999.)
	Engine.time_scale=FAST
	var last=t.sim.clock+20.
	while tiny.node.visible and t.sim.clock<last: await kit.frames(5)
	Engine.time_scale=1.
	var hidden:bool=tiny.dead and not tiny.node.visible
	await open(place_in("builder"))
	var now_=t.sim.works.deposits.list
	q.ok("выкопанная в уроке залежь в следующей партии на месте",hidden and now_.size()==full and now_.all(func(d): return d.node.visible and not d.dead and not d.o.gone),"было %d, стало %d"%[full,now_.size()])
	# gone on to the next lesson with his own tanks: they stay where they are, only the missing ones are given
	await open(place_in("orders"))
	Engine.time_scale=FAST
	while t.sim.clock<4.: await kit.frames(2)
	Engine.time_scale=1.
	var his:Array=t.army()
	var stood:Array=his.map(func(u): return u.pos())
	t.begin(place_in("win"))
	var shift:=0.
	for i in his.size(): shift=maxf(shift,his[i].pos().distance_to(stood[i]))
	q.ok("следующий урок не переставляет танки игрока, недостающих даёт",his.size()==3 and shift<.5 and t.army().size()==5,"сдвиг %.1f м, танков %d, стало %d"%[shift,his.size(),t.army().size()])
	await kit.tap(t.zone_at("leave"))
	await kit.frames(10)
	q.ok("выход из обучения в меню",q.shell.tutor==null and q.shell.session==null and q.shell.screens.page=="menu")
func part_menu():
	var shell=q.shell
	shell.lobby.choose("canyon")
	var map=shell.lobby.config().map
	shell.lobby.hours="night"
	shell.open_menu()
	await kit.frames(30)
	await pic("menu")
	shell.screens.open("first")
	await kit.frames(6)
	await pic("first")
	var z=kit.zone("teach")
	await kit.tap(z[0])
	var n=0
	while shell.tutor==null and n<4000:
		await kit.frames(1)
		n+=1
	q.ok("вопрос первого запуска ведёт в урок 1",shell.tutor!=null and t.lesson==0)
	while shell.building or shell.screens.page!="": await kit.frames(1)
	q.ok("в обучении бота нет и плашки целей нет",not shell.hud.guide and not shell.hud.goals.visible and not shell.session.sim.parts.any(func(p): return "bot" in str(p.get_script().resource_path) if p is Object and p.get_script() else false))
	await kit.key("F10")
	await kit.frames(6)
	await pic("pause")
	q.ok("пауза знает про уроки",shell.screens.page=="pause" and not kit.zone("lessons").is_empty())
	await kit.tap(kit.zone("lessons")[0])
	await kit.frames(6)
	await pic("lessons")
	await kit.key("Escape")
	await kit.frames(3)
	await kit.key("Escape")
	await kit.frames(3)
	q.ok("из списка уроков назад в урок",shell.screens.page=="" and shell.hud.visible and shell.tutor!=null)
	shell.open_menu()
	await kit.frames(6)
	q.ok("лобби игрока цело",shell.lobby.config().map==map and shell.lobby.hours=="night" and shell.lesson==-1 and shell.lobby.level!="")
	shell.lobby.choose("duel")
	await shell.begin()
	await kit.frames(10)
	q.ok("следующая партия обычная",shell.tutor==null and shell.session!=null and shell.hud.panes.all(func(p): return is_instance_valid(p)))
	q.ok("партий в зачёт не прибавилось",shell.profile.matches==0)
# The fullest screens at the smallest and the largest scale of the interface.
func part_scale():
	for z in [.8,1.2]:
		q.shell.options.zoom=z
		await open(place_in("win"))
		await kit.pick(t.mine("factory")[0])
		await kit.frames(20)
		await pic("scale%d.factory"%roundi(z*100))
		var pane=t.plate.get_rect()
		var over=q.shell.hud.panes.filter(func(p): return p!=t.plate and p.visible and p.get_rect().intersects(pane)).map(func(p): return p.get_script().resource_path.get_file())
		q.ok("масштаб %d %%: Батя никого не закрывает и сам на экране"%roundi(z*100),over.is_empty() and Rect2(Vector2.ZERO,q.shell.hud.screen).encloses(pane) and is_equal_approx(q.shell.hud.zoom,z),"%s %s"%[pane,over])
		await kit.tap(t.zone_at("skip"))
		await kit.key("F2")
		await kit.key("A")
		await kit.frames(20)
		await pic("scale%d.army"%roundi(z*100))
	q.shell.options.zoom=1.
	# 293: on the first step of lessons 5, 7 and 8 the plate covers none of our tanks, 30 px to spare
	for z in [.8,1.,1.2]:
		q.shell.options.zoom=z
		for n in ["orders","growth","win"]:
			await open(place_in(n))
			await kit.frames(20)
			await pic("scale%d.%s"%[roundi(z*100),n])
			var plate:Rect2=t.plate.get_rect()
			var tanks:Array=t.army().filter(func(u): return u.kind=="tank")
			var rects:Array=tanks.map(func(u): return q.shell.session.controls.pick.rect(u))
			var gap:=INF
			for r in rects:
				var gx:float=maxf(r.position.x-plate.end.x,plate.position.x-r.end.x)
				var gy:float=maxf(r.position.y-plate.end.y,plate.position.y-r.end.y)
				gap=minf(gap,maxf(gx,gy))
			# apart: no two tanks closer than 3 m on the ground (their screen boxes may touch and still stand apart)
			var apart:=0
			for i in tanks.size():
				for j in range(i+1,tanks.size()):
					if tanks[i].pos().distance_to(tanks[j].pos())<3.: apart+=1
			# to the nearest building edge, the headquarters and the enemy's included
			var edge_b:=INF
			for u in tanks:
				for b in t.sim.units.values():
					if b.alive and b.building(): edge_b=minf(edge_b,u.pos().distance_to(b.pos())-b.half)
			var inside:=rects.all(func(r): return Rect2(Vector2.ZERO,q.shell.hud.screen).encloses(r))
			print("  масштаб %d %%, урок %s: танков %d, ближайший зазор до плашки %.0f px, танки друг в друге %d, все на экране %s, до края здания %.1f м"%[roundi(z*100),n,rects.size(),gap if rects.size() else -1.,apart,inside,edge_b])
			q.ok("масштаб %d %%, урок «%s»: ни один свой танк не ближе 30 px к плашке Бати"%[roundi(z*100),n],not rects.is_empty() and gap>=30.,"зазор %.0f px"%gap)
			q.ok("масштаб %d %%, урок «%s»: танки стоят врозь и весь на экране"%[roundi(z*100),n],apart==0 and inside and not rects.is_empty(),"пересечений %d"%apart)
			q.ok("масштаб %d %%, урок «%s»: ни один танк не ближе 3 м к зданию"%[roundi(z*100),n],not tanks.is_empty() and edge_b>=3.,"до края здания %.1f м"%edge_b)
	q.shell.options.zoom=1.
