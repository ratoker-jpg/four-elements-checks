extends Node
# Turns mouse and keys into selection, orders and camera moves. Keys are read by position, so any layout works.
# Everything a button of the interface can do goes through command(), the same as its key.
signal mode_changed(mode)
signal note(text)                    # a short message for the player, mostly refusals
signal ordered(point,color_kind)     # a mark on the ground: "move" or "attack"
var sim
var selection
var cam
var pick
var team=0
var keys={}                          # action -> physical keycode
var mode=""                          # "" | move | attack_move | patrol | gather | rally | build | place
var place_type=""                    # the building under the cursor in mode "place"
var turned=-1.                       # its gate as turned with R; below zero: chosen by the ground
var kit={"hull":"wasp","gun":"smoky"}   # what the factory is asked to make
var press=Vector2.INF                # where the left button went down
var mouse=Vector2.ZERO
var box=Rect2()
var boxing=false
var last_group=-1
var last_group_at=-10000
var camera_after_group=false
var paused=false
var quit_on_menu=true

static func load_keys()->Dictionary:
	var raw=JSON.parse_string(FileAccess.get_file_as_string("res://rts/hotkeys.json"))
	var out={}
	for k in raw: out[k]=OS.find_keycode_from_string(raw[k])
	return out

func start(match_,selection_,camera_,pick_,hotkeys:Dictionary):
	sim=match_
	selection=selection_
	cam=camera_
	pick=pick_
	keys=hotkeys
	selection.changed.connect(func():
		if mode and (selection.mine().is_empty() or (mode in ["build","place"] and not selection.mine().any(func(u): return u.kind=="builder"))): set_mode(""))

func set_mode(m:String):
	if m==mode: return
	if m!="place": turned=-1.
	mode=m
	mode_changed.emit(m)

# ---------- orders ----------
# Sends to everybody selected who can; says why not if nobody could.
func order(o:Dictionary,queued:bool)->Array:
	var r=sim.orders.issue(team,selection.mine(),o,queued)
	if r.done.is_empty():
		if r.reason: note.emit(r.reason)
	else:
		if o.has("point"): ordered.emit(o.point,"attack" if o.type in ["attack_move","fell"] else "move")
		elif o.has("target"): ordered.emit(o.target.pos(),"attack")
	return r.done

func ground_at(p:Vector2):
	var g=cam.ground(p)
	return Vector2(g.x,g.z) if g!=null else null

# Right button: go, attack the enemy, work at what was clicked.
func smart(at:Vector2,queued:bool):
	if not selection.own(): return
	var mine=selection.mine()
	var u=pick.at(at,team)
	var p=ground_at(at)
	if u and sim.hostile(team,u.team):
		# guns go for him, the unarmed drive there
		var armed=mine.filter(func(a): return a.combat())
		if armed:
			var r=sim.orders.issue(team,armed,{"type":"attack","target":u},queued)
			if r.done: ordered.emit(u.pos(),"attack")
			elif r.reason: note.emit(r.reason)
		var rest=mine.filter(func(a): return not a.combat() and not a.building())
		if rest: sim.orders.issue(team,rest,{"type":"move","point":u.pos()},queued)
		return
	if p==null: return
	if mine.all(func(a): return a.building()):
		if order({"type":"rally","point":p},queued): note.emit("Точка сбора поставлена")
		return
	var builders=mine.filter(func(a): return a.kind=="builder")
	if u and u.building() and builders and u.progress<1.:
		if order({"type":"build","target":u},queued):
			ordered.emit(u.pos(),"move")
			return
	var diggers=mine.filter(func(a): return a.kind=="harvester")
	if diggers:
		var d=sim.works.deposits.at(p)
		var unload=diggers.filter(func(a): return a.job.load>0.) if u and u.building() and u.kind in ["hq","separator"] else []
		if d!=null or unload:
			var r=sim.orders.issue(team,unload if unload else diggers,{"type":"return_cargo"} if unload else {"type":"gather","point":p},queued)
			if r.done: ordered.emit(p,"move")
			elif r.reason: note.emit(r.reason)
			mine=mine.filter(func(a): return a.kind!="harvester")
			if mine.is_empty(): return
	var r=sim.orders.issue(team,mine,{"type":"move","point":p},queued)
	if r.done: ordered.emit(p,"move")
	elif r.reason: note.emit(r.reason)

# Taking a building down has to be held: seconds the key or the button has been down, below zero when it is not.
var demolishing=-1.
func tick(dt:float):
	if demolishing<0.: return
	demolishing+=dt
	if demolishing>=float(sim.traits.rule("demolish").hold):
		demolishing=-1.
		order({"type":"demolish"},false)
var found_for=[]
var found_at=Vector2i.ZERO
# Where the ghost stands and what the ground says about it: {cell, yaw, reason}.
func ghost(at:Vector2)->Dictionary:
	var p=ground_at(at)
	if p==null: return {}
	var build=sim.works.build
	# looking round is not free: asked again when the pointed cell changes, or a few times a second
	var key=[build.cell_of(p),place_type,turned,int(sim.clock*4.)]
	if key!=found_for:
		found_for=key
		found_at=build.nearby(team,place_type,key[0],turned)
	var cell:Vector2i=found_at
	var yaw=turned if turned>=0. else maxf(0.,build.auto_yaw(team,place_type,cell))
	return {"cell":cell,"yaw":yaw,"reason":build.can_build(team,place_type,cell,yaw)}

func place(at:Vector2,queued:bool):
	var g=ghost(at)
	if g.is_empty(): return
	var r=sim.orders.issue(team,selection.mine(),{"type":"build","what":place_type,"cell":g.cell,"yaw":turned},queued)
	if r.done.is_empty():
		note.emit(r.reason)
		return
	ordered.emit(sim.works.build.centre(g.cell),"move")
	if not queued: set_mode("")

# The tree whose trunk or crown is under the pointer, -1 when none: attack ordered there fells it.
func tree_under(at:Vector2)->int:
	var p=ground_at(at)
	if p==null: return -1
	var metre:float=1./cam.scale(cam.size).x
	var best=INF
	var pick=-1
	for i in sim.woods.around(sim.woods.tree_cells,p,8.):
		if not sim.woods.stands(i): continue
		var foot=sim.stage.place(sim.woods.list[i].at)
		var q=Geometry2D.get_closest_point_to_segment(at,cam.project(foot),cam.project(foot+Vector3.UP*4.5))
		var d=q.distance_to(at)
		if d<metre*1.1 and d<best:
			best=d
			pick=i
	return pick

# A left click while a command waits for its place.
func target(at:Vector2,queued:bool):
	var p=ground_at(at)
	var u=pick.at(at,team)
	var done=[]
	match mode:
		"place":
			place(at,queued)
			return
		"rally": if p!=null: done=order({"type":"rally","point":p},queued)
		"attack_move":
			if u and sim.hostile(team,u.team):
				done=order({"type":"attack","target":u},queued)
			elif tree_under(at)>=0: done=order({"type":"fell","point":sim.woods.list[tree_under(at)].at},queued)
			elif p!=null:
				done=order({"type":"attack_move","point":p},queued)
		"move","patrol": if p!=null: done=order({"type":mode,"point":p},queued)
		"gather": if p!=null: done=order({"type":"gather","point":p},queued)
	if done and not queued: set_mode("")

# ---------- commands ----------
func command(id:String,queued:=false):
	if id.begins_with("cancel_queue_"):
		order({"type":"cancel","at":id.trim_prefix("cancel_queue_").to_int()},false)
		return
	for part in ["hull","gun"]:
		if id.begins_with(part+"_"):
			kit[part]=id.trim_prefix(part+"_")
			note.emit("")
			return
	match id:
		"move","attack_move","patrol":
			if selection.mine().any(func(u): return sim.orders.can(u.kind,"move" if id=="attack_move" else id)): set_mode(id)
		"stop","hold":
			set_mode("")
			order({"type":id},queued)
		"return_cargo","research": order({"type":id},queued)
		"gather": if selection.mine().any(func(u): return sim.orders.can(u.kind,id)): set_mode(id)
		"build_menu": if selection.mine().any(func(u): return u.kind=="builder"): set_mode("build")
		"build_separator","build_powerplant","build_factory":
			if selection.mine().any(func(u): return u.kind=="builder"):
				place_type=id.trim_prefix("build_")
				turned=-1.
				set_mode("")
				set_mode("place")
		"rotate":
			var g=ghost(mouse)
			turned=fmod((g.yaw if g else maxf(turned,0.))+90.,360.)
		"cancel": set_mode("")
		"cancel_order": order({"type":"cancel"},false)
		"demolish","demolish_start":
			demolishing=0.
			note.emit("Держи, чтобы снести: вернётся половина цены")
		"demolish_stop": demolishing=-1.
		"rally": if selection.mine().any(func(u): return sim.orders.can(u.kind,"rally")): set_mode("rally")
		"train_harvester","train_builder": order({"type":"train","what":id.trim_prefix("train_")},false)
		"upgrade_hull","upgrade_gun": order({"type":"upgrade","part":id.trim_prefix("upgrade_")},false)
		"assemble":
			for i in (5 if queued else 1):
				if order({"type":"produce","hull":kit.hull,"gun":kit.gun},false).is_empty(): break
		"subgroup": selection.next_type()
		"idle_worker":
			var u=selection.idle_worker()
			if u: cam.look_at_point(u.pos())
			else: note.emit("Нет свободного рабочего")
		"army": selection.army()
		"base": if sim.bases[team] and sim.bases[team].alive: cam.look_at_point(sim.bases[team].at)
		"menu":
			paused=not paused
			sim.paused=paused
			set_mode("")

# Digits: recall; Ctrl assign, Shift add; the second press brings the camera.
func group(n:int,ctrl:bool,shift:bool):
	if ctrl: selection.assign(n)
	elif shift: selection.append(n)
	else:
		var now=Time.get_ticks_msec()
		var again=n==last_group and now-last_group_at<=sim.book.select.double_ms
		if not selection.recall(n): return
		last_group=n
		last_group_at=now
		if again:
			var sum=Vector2.ZERO
			for u in selection.picked: sum+=u.pos()
			cam.look_at_point(sum/selection.picked.size())

var alert_point:Callable       # -> Vector2 or null, given by ui_state

# The command whose key this is, among what makes sense for the selection now.
func action_of(code:int)->String:
	var names=["menu","subgroup","idle_worker","army","base"]
	if mode=="build": names=["cancel","build_separator","build_powerplant","build_factory"]+names
	elif mode=="place": names=["cancel","rotate","build_separator","build_powerplant","build_factory"]+names
	else:
		var active=selection.active() if selection.own() else []
		var kinds=active.map(func(u): return u.kind)
		# Esc: first the waiting command, then the last order of the selected building
		if mode=="" and active.any(func(u): return u.building() and (u.progress<1. or u.job.queue.size()>0 or (u.kind=="hq" and sim.works.research[u.team]!=null))): names.append("cancel_order")
		if mode=="" and active.any(func(u): return u.building() and u.kind!="hq" and u.progress>=1.): names.append("demolish")
		names.append("cancel")
		if "builder" in kinds: names+=["build_menu"]
		if "harvester" in kinds: names+=["gather","return_cargo"]
		if "tank" in kinds: names+=["upgrade_hull","upgrade_gun"]
		if "factory" in kinds:
			names+=["assemble","rally","train_harvester","train_builder"]
			for k in keys:
				if k.begins_with("hull_") or k.begins_with("gun_"): names.append(k)
		if "hq" in kinds: names+=["research","rally"]
		if active.any(func(u): return u.m!=null): names+=["move","attack_move","stop","hold","patrol"]
	for n in names: if keys.get(n)==code: return n
	return ""

func key(e:InputEventKey):
	var code=e.physical_keycode
	if paused:
		if code==keys.menu or code==keys.cancel: command("menu")
		elif code==keys.quit and quit_on_menu: get_tree().quit()
		return
	if code>=KEY_0 and code<=KEY_9:
		group(code-KEY_0,e.ctrl_pressed,e.shift_pressed)
		return
	for i in 4:
		if code==keys["camera_%d"%(i+1)]:
			if e.ctrl_pressed:
				cam.save_mark(i)
				note.emit("Точка камеры записана")
			elif not cam.recall_mark(i): note.emit("Точка пуста: Ctrl + эта клавиша запишет")
			return
	if code==keys.alert:
		var p=alert_point.call() if alert_point.is_valid() else null
		if p!=null: cam.look_at_point(p)
		return
	var a=action_of(code)
	if a: command(a,e.shift_pressed)

func _unhandled_input(e):
	if e is InputEventKey:
		if e.pressed and not e.echo: key(e)
		elif not e.pressed and e.physical_keycode==keys.demolish: demolishing=-1.
	elif e is InputEventMouseMotion:
		mouse=e.position
		cam.mouse=mouse
		if paused: return
		if cam.dragging: cam.drag(e.relative)
		if press.is_finite() and (boxing or press.distance_to(mouse)>sim.book.select.drag):
			boxing=true
			box=Rect2(press,Vector2.ZERO).expand(mouse)
	elif e is InputEventMouseButton:
		mouse=e.position
		cam.mouse=mouse
		if paused: return
		match e.button_index:
			MOUSE_BUTTON_LEFT: left(e)
			MOUSE_BUTTON_RIGHT:
				if not e.pressed: return
				if mode: set_mode("")
				else: smart(e.position,e.shift_pressed)
			MOUSE_BUTTON_MIDDLE: cam.dragging=e.pressed
			MOUSE_BUTTON_WHEEL_UP: if e.pressed: cam.zoom(1.,e.position)
			MOUSE_BUTTON_WHEEL_DOWN: if e.pressed: cam.zoom(-1.,e.position)

func left(e:InputEventMouseButton):
	if e.pressed:
		if mode and mode!="build":
			target(e.position,e.shift_pressed)
			return
		var u=pick.at(e.position,team)
		if u and (e.double_click or e.ctrl_pressed):
			if e.shift_pressed: selection.toggle(pick.same(u,team))
			else: selection.set_units(pick.same(u,team))
			press=Vector2.INF
			return
		press=e.position
		boxing=false
	elif press.is_finite():
		if boxing: selection.box(pick.inside(box,team),e.shift_pressed)
		else:
			var u=pick.at(e.position,team)
			if u: selection.click(u,e.shift_pressed)
		press=Vector2.INF
		boxing=false

# The window lost the mouse: nothing stays held.
func release():
	press=Vector2.INF
	boxing=false
	cam.dragging=false
	cam.mouse=Vector2(-1,-1)
