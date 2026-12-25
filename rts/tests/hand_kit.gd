extends Node
# What the hand can do: only the mouse, the keys and the eyes. See hand.gd.
var shell
var folder=""
var out=[]
var last:=0
var serial=0
var slow=[]                # milliseconds of the frames since the last report
var every=25.              # seconds of the match between two pictures
var next_shot=0.
var game=""                # name of the match, for the pictures
var trail={}               # tank id -> [place, clock] for those that do not get on
var told={}
var said_last=""
var s:
	get: return shell.session
var sim:
	get: return shell.session.sim
var hud:
	get: return shell.hud
var me:
	get: return shell.session.selection.team

func tell(q): out.append(str(q))
func flush(n:int):
	var f=FileAccess.open(folder+"/out_%d.txt"%n,FileAccess.WRITE)
	f.store_string("\n".join(out)+"\n")
	f.close()
	out=[]

# ---------- time ----------
func frame():
	await get_tree().process_frame
	var now=Time.get_ticks_usec()
	var ms=(now-last)/1000.
	slow.append(ms)
	if ms>120. and s!=null and game: tell("  [%s] РЫВОК %.0f мс"%[time(),ms])
	last=now
func frames(n:=3): for i in n: await frame()
# Lets the match go on; stops early when `till` says so. A picture every `every` seconds.
func play(seconds:float,till:=Callable()):
	if s==null: return
	var end=sim.clock+seconds
	var look=0
	while s!=null and sim.clock<end and shell.screens.page=="":
		await frame()
		look+=1
		if s==null: return
		if look%30==0: watch()
		if sim.clock>=next_shot:
			next_shot=sim.clock+every
			await shot("",.5)
		if till.is_valid() and till.call(): return
# Things a player would curse at, noted by themselves.
func watch():
	print("MARK ",game," ",time())       # the errors of the engine fall between these in the log
	if hud and hud.message.visible and hud.message.data:
		var t=str(hud.message.data.text)
		if t!=said_last: tell("  [%s] СКАЗАНО: %s"%[time(),t])
		said_last=t
	else: said_last=""
	for u in sim.units_of(me):
		if u.building() or not u.alive: continue
		if u.c: silent(u)
		var going=u.order.type in ["move","attack_move","gather","return_cargo","attack"]
		var q=trail.get(u.id)
		if q==null or q[0].distance_to(u.pos())>1.5 or not going or q[2]!=u.order.type:
			trail[u.id]=[u.pos(),sim.clock,u.order.type]
			told.erase(u.id)
		elif sim.clock-q[1]>15. and not told.has(u.id) and not (u.order.type in ["gather"] and u.job.get("load",0)>0):
			told[u.id]=true
			tell("  [%s] СТОИТ 15 с: %s #%d приказ %s у %s, цель %s"%[time(),s.ui.name_of(u),u.id,u.order.type,xy(u.pos()),xy(u.order.get("point",Vector2.INF))])
# A tank with a visible rival in its range that does no harm for eight seconds.
var quiet={}
func silent(u):
	var foe=sim.units.values().filter(func(v): return v.alive and sim.hostile(me,v.team) and v.pos().distance_to(u.pos())<14. and sim.visible_to(me,v))
	var q=quiet.get(u.id)
	if foe.is_empty() or q==null or u.xp>q[0]: quiet[u.id]=[u.xp,sim.clock,false]
	elif sim.clock-q[1]>8. and not q[2]:
		q[2]=true
		tell("  [%s] МОЛЧИТ 8 с: %s #%d %s приказ %s, рядом %s"%[time(),s.ui.name_of(u),u.id,xy(u.pos()),u.order.type,", ".join(foe.map(func(v): return s.ui.name_of(v)+xy(v.pos())))])
func time()->String: return "%d:%02d"%[int(sim.clock)/60,int(sim.clock)%60]
func xy(p:Vector2)->String: return "(%d,%d)"%[p.x,p.y] if p.is_finite() else "-"

# ---------- eyes ----------
func shot(name:="",part:=.5):
	await RenderingServer.frame_post_draw
	var im=get_viewport().get_texture().get_image()
	serial+=1
	var file="%s/%s_%03d%s%s"%[folder,game,serial,"_"+time().replace(":","m") if s else "","_"+name if name else ""]
	im.save_jpg(file+".jpg",.88)
	tell("  SHOT "+file.get_file())
	last=Time.get_ticks_usec()
func speed(title:=""):
	if slow.is_empty(): return
	var list=slow.duplicate()
	list.sort()
	var sum=0.
	for q in list: sum+=q
	var n=list.size()
	var worst=0.
	for i in range(n-maxi(1,n/100),n): worst+=list[i]
	var tanks=sim.units.values().filter(func(u): return u.combat()).size() if s else 0
	tell("  СКОРОСТЬ %s: танков %d, кадров %d, средняя %.0f, худший 1%% %.0f, самый долгий %.0f мс, дольше 50 мс: %d"%[title,tanks,n,1000.*n/sum,1000.*maxi(1,n/100)/worst,list[-1],list.filter(func(q): return q>50.).size()])
	slow=[]
# What the panels say, all their words.
func words(p)->String: return " | ".join(p.texts.map(func(t): return str(t[1]))) if p.visible else ""
func state():
	if s==null:
		tell("стр. "+shell.screens.page+": "+words(shell.screens))
		return
	var p=sim.purses[me]
	tell("[%s] минералы %d, элементы %d, энергия %d/%d (потолок %d), T%d, стр. '%s' режим '%s'"%[time(),p.minerals,p.elements,p.used(),p.supply(),p.cap(),p.tier,shell.screens.page,s.controls.mode])
	for u in sim.units_of(me):
		var more=""
		if u.building():
			if u.job.has("queue") and u.job.queue: more+=" очередь %d"%u.job.queue.size()
			if u.progress<1.: more+=" строится %d%%"%(u.progress*100)
			if u.job.get("store",0)>0: more+=" сырьё %d"%u.job.store
		else: more=" %s%s"%[u.order.type," +%d"%u.queue.size() if u.queue else ""]
		if u.c: more+=" xp%d"%u.xp
		tell("  #%d %s %s hp%d/%d%s"%[u.id,s.ui.name_of(u),xy(u.pos()),u.hp(),u.max_hp(),more])
	foes()
func foes():
	var list=sim.units.values().filter(func(u): return sim.hostile(me,u.team) and sim.visible_to(me,u))
	if list: tell("  ВИЖУ: "+", ".join(list.map(func(u): return "%s/%d#%d%s hp%d"%[s.ui.name_of(u),u.team,u.id,xy(u.pos()),u.hp()])))
	var ghosts=shell.sight.view.vision.remembered(me)
	if ghosts: tell("  ПОМНЮ здания: "+", ".join(ghosts.values().map(func(g): return "%d%s"%[g.team,xy(g.pos)])))
func ores():
	for d in sim.works.deposits.list:
		if not d.dead and shell.sight.view.vision.explored_at(me,d.at): tell("  залежь %s %s осталось %d"%[d.klass,xy(d.at),d.left])
func panels():
	for p in hud.panes: if p.visible: tell("  <%s> %s   зоны: %s"%[p.get_script().resource_path.get_file(),words(p),", ".join(p.zones.map(func(z): return z.id+("(-)" if z.off else "")))])

# ---------- the hand ----------
var ctrl=false
var shift=false
func mouse(at:Vector2):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	Input.parse_input_event(e)
	await frames(2)
func press(at:Vector2,index:int,down:bool,twice:=false):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=index
	e.pressed=down
	e.shift_pressed=shift
	e.ctrl_pressed=ctrl
	e.double_click=twice
	Input.parse_input_event(e)
	await frames(1)
func tap(at:Vector2,index:=MOUSE_BUTTON_LEFT):
	await mouse(at)
	await press(at,index,true)
	await press(at,index,false)
	await frames(2)
func rtap(at:Vector2): await tap(at,MOUSE_BUTTON_RIGHT)
func drag(a:Vector2,b:Vector2):
	await mouse(a)
	await press(a,MOUSE_BUTTON_LEFT,true)
	await mouse(a.lerp(b,.5))
	await mouse(b)
	await press(b,MOUSE_BUTTON_LEFT,false)
	await frames(2)
func wheel(n:int):
	var at=get_viewport().get_visible_rect().size*.5
	await mouse(at)
	for i in absi(n): await press(at,MOUSE_BUTTON_WHEEL_UP if n>0 else MOUSE_BUTTON_WHEEL_DOWN,true)
	await frames(20)
func key(name:String,with:=""):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.physical_keycode=OS.find_keycode_from_string(name)
		e.keycode=e.physical_keycode
		e.pressed=down
		e.ctrl_pressed="c" in with
		e.shift_pressed="s" in with
		Input.parse_input_event(e)
		await frames(1)
	await frames(2)
func hold(name:String,seconds:float):
	var e=InputEventKey.new()
	e.physical_keycode=OS.find_keycode_from_string(name)
	e.keycode=e.physical_keycode
	e.pressed=true
	Input.parse_input_event(e)
	await frames(int(seconds*60))
	e=e.duplicate()
	e.pressed=false
	Input.parse_input_event(e)
	await frames(2)
# A button by its name, on a page or on a plate; says when there is none or it is grey.
func zone(id:String)->Array:
	var pages=[shell.screens] if shell.screens.page!="" else hud.panes
	for p in pages:
		if not p.visible: continue
		var z=p.zone_of(id)
		if z: return [p.position+z.rect.get_center()*p.k(),z]
	return []
func button(id:String)->bool:
	var z=zone(id)
	if z.is_empty():
		tell("  НЕТ КНОПКИ "+id)
		return false
	if z[1].off: tell("  СЕРАЯ КНОПКА %s: %s"%[id,z[1].reason])
	await tap(z[0])
	await frames(8)
	return not z[1].off
func hint(id:String):
	var z=zone(id)
	if z.is_empty():
		tell("  НЕТ КНОПКИ "+id)
		return
	await mouse(z[0])
	await frames(4)
	tell("  подсказка %s: %s"%[id,words(hud.hint)])
func screen(p:Vector2)->Vector2: return s.cam.project(shell.world.place(p))
# The camera goes there by a click on the small map, as the player does it.
func look(p:Vector2):
	await tap(hud.minimap.position+hud.minimap.spot(p))
	await frames(25)
func on(u)->Vector2: return s.controls.pick.rect(u).get_center()
func clear_at(at:Vector2)->bool: return Rect2(20,60,1880,960).has_point(at) and not hud.covers(at)
# Clicks a thing of the field; the camera goes to it when it is not on the screen or lies under a plate.
func pick(u,index:=MOUSE_BUTTON_LEFT):
	if not clear_at(on(u)): await look(u.pos())
	await tap(on(u),index)
	if index==MOUSE_BUTTON_LEFT and not u in s.selection.picked: tell("  ЩЕЛЧОК МИМО: хотел %s #%d, выбрано %s"%[s.ui.name_of(u),u.id,s.selection.picked.map(func(v): return s.ui.name_of(v))])
# A click on the ground of the field, not on the small map.
func ground(p:Vector2,index:=MOUSE_BUTTON_RIGHT):
	if not clear_at(screen(p)): await look(p)
	await tap(screen(p),index)
# An order on the small map: right click, or after a key the left one.
func order(p:Vector2,name:=""):
	if name: await key(name)
	await tap(hud.minimap.position+hud.minimap.spot(p),MOUSE_BUTTON_LEFT if name else MOUSE_BUTTON_RIGHT)
	await frames(4)
func mine(kind:String)->Array: return sim.units_of(me).filter(func(u): return u.kind==kind and u.alive)
func done(kind:String)->Array: return mine(kind).filter(func(u): return u.progress>=1.)
func army()->Array: return sim.units_of(me).filter(func(u): return u.combat())
func middle(list:Array)->Vector2:
	var sum=Vector2.ZERO
	for u in list: sum+=u.pos()
	return sum/maxi(1,list.size())
# A builder is taken, the building chosen by its key, the place clicked. `near` is where the player wants it.
func build(type:String,near:Vector2,queued:=false)->bool:
	var list=mine("builder")
	if list.is_empty():
		tell("  строителя нет")
		return false
	list.sort_custom(func(a,b): return int(a.order.type=="build")+a.queue.size()<int(b.order.type=="build")+b.queue.size())
	if s.selection.picked!=[list[0]]: await pick(list[0])
	if s.selection.picked!=[list[0]]: return false
	await button("cmd:build_menu")
	if not await button("cmd:build_"+type):
		await key("Escape")
		return false
	if not clear_at(screen(near)): await look(near)
	shift=queued
	await mouse(screen(near))
	await frames(20)
	var g=s.controls.ghost(s.controls.mouse)
	if g and g.reason: tell("  место: "+g.reason)
	var had=sim.works.build.plans.size()+mine(type).size()
	await tap(screen(near))
	await frames(20)
	shift=false
	var yes=sim.works.build.plans.size()+mine(type).size()>had
	if not yes:
		tell("  ЗДАНИЕ %s НЕ ВСТАЛО у %s: %s"%[type,xy(near),words(hud.message)])
	if s.controls.mode: await key("Escape")
	return yes
func factory(i:=0)->bool:
	var f=done("factory")
	if f.size()<=i:
		tell("  завода нет")
		return false
	if s.selection.picked!=[f[i]]: await pick(f[i])
	return s.selection.picked==[f[i]]
func train(kind:String,n:=1): if await factory(): for i in n: await button("cmd:train_"+kind)
func tanks(hull:String,gun:String,n:=1,which:=0):
	if not await factory(which): return
	await button("cmd:hull_"+hull)
	await button("cmd:gun_"+gun)
	for i in n: if not await button("cmd:assemble"): return
func go_army(p:Vector2,name:="A"):
	await key("F2")
	await order(p,name)

# ---------- a player who knows what he wants ----------
var want={"separator":2,"factory":1,"laboratory":1,"harvester":4,"builder":1,"tier":2,"tanks":40}
var kits=[["wasp","smoky"]]          # what the factories make, in turn
var made=0
var studies=[]                       # what the laboratory opens: [section, node, study]
var spare=0.                         # money left for something else
func front(near:Vector2,far:=70.)->Array: return army().filter(func(u): return u.pos().distance_to(near)<far)
func place_for(type:String)->Vector2:
	var b=sim.works.build
	var from:Vector2=sim.bases[me].at
	var best=INF
	var pick_=Vector2.INF
	var c=b.cell_of(from)
	for x in range(-12,13):
		for y in range(-12,13):
			var q=c+Vector2i(x,y)
			var d=b.centre(q).distance_to(from)
			if d<best and b.can_build(me,type,q,-1.,false)=="":
				best=d
				pick_=b.centre(q)
	return pick_
func coming(type:String)->int: return mine(type).size()+sim.works.build.plans.filter(func(p): return p.team==me and p.type==type).size()
func raising()->bool: return sim.works.build.plans.any(func(p): return p.team==me) or sim.units_of(me).any(func(u): return u.building() and u.progress<1.)
func put_up(type:String)->bool:
	var at=place_for(type)
	if not at.is_finite():
		tell("  [%s] некуда ставить %s"%[time(),type])
		return false
	return await build(type,at)
# One look over the base: at most one thing of each sort is done.
func chores():
	var p=sim.purses[me]
	var free_energy=p.supply()-p.used()
	var hq=mine("hq")
	if hq.is_empty(): return
	if not raising() and mine("builder"):
		var todo=""
		if free_energy<8 and p.supply()<p.cap(): todo="powerplant"
		else:
			for t in ["separator","factory","laboratory"]:
				if coming(t)<want[t] and (t!="laboratory" or p.tier>1):
					todo=t
					break
		if todo and p.minerals>=p.price(todo): await put_up(todo)
	elif raising() and mine("builder").all(func(u): return u.idle()) and sim.works.build.plans.is_empty():
		tell("  [%s] стройка брошена, строитель стоит"%time())
		var b=sim.units_of(me).filter(func(u): return u.building() and u.progress<1.)[0]
		await pick(mine("builder")[0]) if mine("builder") else null
		await pick(b,MOUSE_BUTTON_RIGHT)
	var fs=done("factory")
	if fs:
		if p.tier<want.tier and sim.works.produce.can_research(me)=="":
			await pick(hq[0])
			await button("cmd:research")
		for kind in ["builder","harvester"]:
			if mine(kind).size()+fs.map(func(f): return f.job.queue.filter(func(q): return q.get("kind","")==kind).size()).reduce(func(a,b): return a+b,0)<want[kind] and p.minerals>=30: await train(kind)
	var labs=done("laboratory")
	if labs and studies and labs[0].job.queue.is_empty():
		var q=studies[0]
		var it=s.ui.studies()
		if it and it.items.has(q[2]) and it.items[q[2]].state in ["ready","taken"]:
			await pick(labs[0])
			await frames(12)
			await button("tab:"+q[0])
			await button("node:"+q[1])
			var yes=await button("study:"+q[2])
			tell("  [%s] лаборатория: %s %s"%[time(),q[2],yes])
			studies.pop_front()
	for i in fs.size():
		if fs[i].job.queue.size()<2 and army().size()<want.tanks and p.minerals>=spare+14:
			var k=kits[made%kits.size()]
			made+=1
			await tanks(k[0],k[1],2,i)
	if zone("care:ready"):
		await button("care:ready")
		for part in ["hull","gun"]:
			var z=zone("cmd:upgrade_"+part)
			if z and not z[1].off:
				await button("cmd:upgrade_"+part)
				break
# Plays on and looks after the base every few seconds; `aside` is called between the looks (the war).
func manage(seconds:float,aside:=Callable(),step:=4.):
	var end=sim.clock+seconds
	while s!=null and sim.clock<end and shell.screens.page=="" and sim.winner<0:
		await chores()
		if s==null: return
		if aside.is_valid(): await aside.call()
		await play(step)
