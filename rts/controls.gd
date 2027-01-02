extends Node
const R2=preload("res://rts/r2.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const SRules=preload("res://rts/s_rules.gd")
const Journal=preload("res://rts/journal.gd")
const Names=preload("res://rts/names.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")
const BULK=5      # tanks at once with Shift on the "assemble" button
# Turns mouse and keys into selection, orders and camera moves. Keys are read by position, so any layout works.
# Everything a button of the interface can do goes through command(), the same as its key.
signal mode_changed(mode)
signal note(text)                    # a short message for the player, mostly refusals
signal ordered(point,color_kind)     # a mark on the ground: "move" or "attack"
signal issued(list,order,queued,answer)      # every order of the player with the answer of the game (rts/tutorial)
var sim
var selection
var cam
var pick
var team=0
var keys={}                          # action -> physical keycode
# The old letters on the right of the keyboard go on working where nothing on the left wants the same key (468).
const ALSO={"hold":KEY_H,"patrol":KEY_P,"ward":KEY_D,"build_laboratory":KEY_L,"build_outpost":KEY_O,"build_market":KEY_M,"build_reactor":KEY_K,
	"trade_minerals":KEY_M,"base":KEY_BACKSPACE,"hull_titan":KEY_Y,"hull_mammoth":KEY_U,"gun_twins":KEY_H,"gun_ricochet":KEY_J,"gun_thunder":KEY_K,"gun_shotgun":KEY_L}
const DEMOLISH_LEFT=KEY_D      # with Ctrl: the left hand's Delete
var mode=""                          # "" | move | attack_move | patrol | gather | rally | build | place
var place_type=""                    # the building under the cursor in mode "place"
var turned=-1.                       # its gate as turned with R; below zero: chosen by the ground
var paid_kit={"hull":0,"gun":0}
var kit={"hull":"wasp","gun":"smoky"}   # what the factory is asked to make
var press=Vector2.INF                # where the left button went down
var mouse=Vector2.ZERO
var seen=Vector2(-1,-1)    # where the pointer was last, also under a plate or a page of the menu
var box=Rect2()
var boxing=false
var last_group=-1
var last_group_at=-10000
var camera_after_group=false
var paused=false
var quit_on_menu=true
# set by the window of the developer: why no order is given now ("" they are), the world stands still with no menu, a text is
# being typed and the keys of the game are silent
var locked=""
var still=false
var deaf=false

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
	clicked=[]
	click_line.clear()
	if siting: siting.stop()
	mode=m
	mode_changed.emit(m)

# ---------- orders ----------
# Every order of the player goes through here: the journal keeps it with the answer of the game.
func issue(list:Array,o:Dictionary,queued:bool)->Dictionary:
	var r:Dictionary=sim.orders.issue(team,list,o,queued) if locked=="" else {"done":[],"reason":locked}
	if Journal.live!=null: Journal.live.order(list,o,queued,r)
	issued.emit(list,o,queued,r)
	return r
# Sends to everybody selected who can; says why not if nobody could.
func order(o:Dictionary,queued:bool,list=null)->Array:
	var r=issue(selection.mine() if list==null else list,o,queued)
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
			var r=issue(armed,{"type":"attack","target":u},queued)
			if r.done: ordered.emit(u.pos(),"attack")
			elif r.reason: note.emit(r.reason)
		var rest=mine.filter(func(a): return not a.combat() and not a.building())
		if rest: issue(rest,{"type":"move","point":u.pos()},queued)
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
		var post:bool=u!=null and u.kind=="outpost" and u.progress>=1.
		var unload=diggers.filter(func(a): return a.job.load>0.) if u and u.building() and (R2.takes_raw(sim.econ,u.kind) or post) else []
		if d!=null or unload:
			var o={"type":"return_cargo"} if unload else {"type":"gather","point":p}
			if unload and post: o.dock=u.id
			var r=issue(unload if unload else diggers,o,queued)
			if r.done: ordered.emit(p,"move")
			elif r.reason: note.emit(r.reason)
			mine=mine.filter(func(a): return a.kind!="harvester")
			if mine.is_empty(): return
	var r=issue(mine,{"type":"move","point":p},queued)
	if r.done: ordered.emit(p,"move")
	elif r.reason: note.emit(r.reason)

# Taking a building down has to be held: seconds the key or the button has been down, below zero when it is not.
var demolishing=-1.
var doomed=[]                  # what the card shows as coming down, taken when it was pressed: only that may go
# Only the ready buildings of the card under Tab: the rest of a mixed selection is not touched.
func demolition_targets()->Array:
	if mode!="" or not selection.own() or not sim.traits.rule("demolish").on: return []
	return selection.active().filter(func(u): return u.alive and u.team==team and u.building() and u.kind!="hq" and u.progress>=1. and not sim.works.late.drive.burning(u))
# "Завод ×2"
func demolition_names(list:Array)->String:
	if list.is_empty(): return ""
	return Names.BUILDINGS.get(list[0].kind,list[0].kind)+(" ×%d"%list.size() if list.size()>1 else "")
func doom():
	doomed=demolition_targets()
	demolishing=0. if doomed else -1.
	if doomed: note.emit("Держи, чтобы снести: "+demolition_names(doomed))
func spare():
	demolishing=-1.
	doomed=[]
func tick(dt:float):
	if demolishing<0.: return
	# another card or selection, or one of them gone: the key has to be pressed anew
	if paused or demolition_targets()!=doomed:
		spare()
		return
	demolishing+=dt
	if demolishing>=float(sim.traits.rule("demolish").hold):
		var targets=doomed.duplicate()
		spare()
		order({"type":"demolish"},false,targets)
var siting               # where the ghost stands, rts/siting.gd
var clicked=[]           # head: a pending click, [world point, with shift]
var click_line=[]         # further Shift clicks, in input order
# Where the ghost stands and what the ground says about it: {cell, yaw, reason}; with "waiting" the answer is still
# being looked for and it only shows where the pointer is.
func ghost(at:Vector2)->Dictionary:
	var p=clicked[0] if clicked else ground_at(at) # a pending click is already in world space
	if p==null: return {}
	return ghost_world(p)
func ghost_world(p:Vector2)->Dictionary:
	if siting==null: siting=preload("res://rts/siting.gd").new(sim)
	var build=sim.works.build
	# looking round is not free: it goes on a little every frame (siting.gd), meanwhile the ghost stays where it was
	var got:Dictionary=siting.ask(team,place_type,build.cell_of(p),turned)
	if siting.waiting(): return {"cell":build.cell_of(p),"yaw":turned if turned>=0. else 0.,"reason":"","waiting":true}
	if got.is_empty(): return {}
	return {"cell":got.cell,"yaw":got.yaw,"reason":got.reason if got.reason!="" else build.unpaid(team,place_type,build.credit(selection.mine()))}

# Once a frame, before the ghost is drawn.
func look_round():
	if siting==null or mode!="place": return
	siting.step()
	if clicked and not siting.busy:
		place_world(clicked[0],clicked[1])
		if mode=="place" and clicked.is_empty() and not click_line.is_empty():
			clicked=click_line.pop_front()
func place(at:Vector2,queued:bool):
	var p=ground_at(at)
	if p==null: return
	if clicked:
		if queued:
			if click_line.size()+1>=int(sim.book.move.queue):
				note.emit("Слишком много щелчков подряд")
				return
			click_line.append([p,queued])
			return
		if clicked==[p,queued]: return
		# An ordinary click replaces unsubmitted input. Already issued orders are native.
		clicked=[]
		click_line.clear()
		if siting: siting.stop()
	place_world(p,queued)
func place_world(p:Vector2,queued:bool):
	var g=ghost_world(p)
	if siting.busy:
		clicked=[p,queued]
		return
	clicked=[]
	if g.is_empty(): return
	var r=issue(selection.mine(),{"type":"build","what":place_type,"cell":g.cell,"yaw":turned},queued)
	if r.done.is_empty():
		note.emit(r.reason)
		return
	ordered.emit(sim.works.build.centre(g.cell),"move")
	if sim.works.build.plans.any(func(p): return p.cell==g.cell and p.team==team and p.has("waits")): note.emit("Сначала станция, потом эта стройка")
	siting.asked=[]              # that place is taken now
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

# The tank that was pointed at and the nearest ones around it, as many as one shield is enough for.
func beside(u)->Array:
	var ward=sim.works.late.ward
	var near=sim.units_of(team).filter(func(v): return v.combat() and v.alive and v.pos().distance_to(u.pos())<16. and not ward.on.has(v.c))
	near.sort_custom(func(a,b): return a.pos().distance_squared_to(u.pos())<b.pos().distance_squared_to(u.pos()) or (a.pos()==b.pos() and a.id<b.id))
	if near.is_empty(): return [u]      # all of them shielded: the refusal says so
	# as many as the widest of the generators that would answer takes
	var only=selection.mine().filter(func(v): return v.kind=="shield")
	var most:=0
	for g in ward.ready(team): if only.is_empty() or g in only: most=maxi(most,ward.tanks_of(g))
	if most<=0: return [u]      # let the native command report why no generator is ready
	return near.slice(0,most)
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
		"ward":
			if u and u.combat() and u.team==team: done=order({"type":"ward","targets":beside(u)},false)
			else: note.emit("Щёлкни по своему танку")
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
var lab_section="guns"         # what is open on the plate of the laboratory
const LAB_SECTIONS=["guns","hulls","buildings","workers"]
var lab_chosen={}              # section -> whose branch is raised in the plate of the laboratory; the plate shares it (hud.gd)
# The letter of a gun or a hull in the laboratory: it picks the thing, opened ones too; the same letter again studies on.
# A thing that is still closed is opened at once, as before. A perk is chosen for good: never by a letter.
func lab_press(of:String):
	var was:bool=lab_chosen.get(lab_section,"")==of
	lab_chosen[lab_section]=of
	var mine=sim.works.tech.view(team).items.values().filter(func(it): return it.section==lab_section and str(it.of)==of)
	for it in mine:
		if it.kind=="open" and it.state in ["ready","short","closed"]:
			order({"type":"study","what":it.id},false)
			return
	if not was:
		note.emit("")
		return
	var next=mine.filter(func(it): return it.kind in ["mod","paid_mod"] and it.state in ["ready","short","closed"])
	next.sort_custom(func(a,b): return str(a.id)<str(b.id))
	if next: order({"type":"study","what":next[0].id},false)
	elif mine.any(func(it): return it.state in ["ready","short"]): note.emit("Дальше только перк: он навсегда, выбери мышью")
	else: note.emit("Здесь изучать больше нечего")
# T: the next level of the side.
func next_tier():
	var tiers=sim.works.tech.view(team).items.values().filter(func(it): return it.kind=="tier" and it.state in ["ready","short","closed"])
	tiers.sort_custom(func(a,b): return int(a.level)<int(b.level))
	if tiers: order({"type":"study","what":tiers[0].id},false)
	else: note.emit("Следующий тир уже изучен или изучается")
# ` and F4: all factories or laboratories at once, the camera stays; the same key again at once brings it to the next one.
var last_every=""
var last_every_at=-10000
var every_at=0
func every(kind:String):
	var list=sim.units_of(team).filter(func(u): return u.kind==kind and u.alive and u.progress>=1.)
	if list.is_empty():
		note.emit("Готового завода нет" if kind=="factory" else "Готовой лаборатории нет")
		return
	list.sort_custom(func(a,b): return a.id<b.id)
	var now:=Time.get_ticks_msec()
	var again:bool=last_every==kind and now-last_every_at<=sim.book.select.double_ms
	last_every=kind
	last_every_at=now
	set_mode("")
	selection.set_units(list)
	if again:
		cam.look_at_point(list[every_at%list.size()].at)
		every_at+=1
	else: every_at=0
func at_lab()->bool:
	var active=selection.active() if selection.own() else []
	return not active.is_empty() and active[0].kind=="laboratory" and active[0].progress>=1. and not sim.works.tech.free
func command(id:String,queued:=false):
	Journal.note("команда",id+(" в очередь" if queued else ""))
	if id.begins_with("cancel_queue_"):
		# the queue on the screen is that of the last one of the active type (ui/economy_feed.gd): nobody else gives up anything
		var at:=id.trim_prefix("cancel_queue_")
		if not "@" in at:
			order({"type":"cancel","at":at.to_int()},false,selection.active().slice(-1))
			return
		# the place names its building and its order: nothing else goes when the queue has moved or another is selected
		var who:=at.get_slice("@",1)
		var b=sim.units.get(who.get_slice(".",0).to_int())
		var i:=-1
		if b!=null and b.team==team:
			for n in b.job.queue.size(): if b.job.queue[n].id==who.get_slice(".",1).to_int(): i=n
		if i<0: note.emit("Этого заказа уже нет")
		else: order({"type":"cancel","at":i},false,[b])
		return
	# the laboratory, the pace and the pairs: reports/59_contract.md
	if id.begins_with("lab:"):
		lab_section=id.trim_prefix("lab:")
		return
	if id.begins_with("study:"):
		order({"type":"study","what":id.trim_prefix("study:")},false)
		return
	if id.begins_with("modification:") or id.begins_with("pace:"):
		order({"type":id.get_slice(":",0),"to":id.get_slice(":",1).to_int()},false,selection.active())
		return
	if id.begins_with("paid_stage:") and PaidMods.on(sim.econ):
		var part=id.get_slice(":",1)
		var raw=id.get_slice(":",2)
		if not part in ["hull","gun"] or not raw.is_valid_int(): return
		var stage=raw.to_int()
		var no=PaidMods.refusal(sim,team,part,kit[part],stage)
		if no!="": note.emit(no)
		else:
			paid_kit[part]=stage
			note.emit("")
		return
	if id=="factory_level":
		order({"type":"factory_level"},false,selection.active())
		return
	if id=="refit":
		order({"type":"refit"},false,selection.active())      # one kind of house at a press, the one on the card
		return
	for part in ["hull","gun"]:
		if id.begins_with(part+"_") and at_lab():
			if lab_section==part+"s": lab_press(id.trim_prefix(part+"_"))
			return
		if id.begins_with(part+"_"):
			kit[part]=id.trim_prefix(part+"_")
			if PaidMods.on(sim.econ): paid_kit[part]=0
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
		"trade_elements","trade_minerals": order({"type":"trade","to":id.trim_prefix("trade_")},false)
		"ignite": order({"type":"ignite"},false)
		# tanks that are selected get it at once; from the generator the player points at them
		"ward":
			if selection.mine().any(func(u): return u.combat()): order({"type":"ward"},false)
			else:
				var why:String=sim.works.late.ward.can(team,selection.mine().filter(func(u): return u.kind=="shield"))
				if why=="": set_mode("ward")
				else: note.emit(why)
		"build_menu": if selection.mine().any(func(u): return u.kind=="builder"): set_mode("build")
		"build_separator","build_powerplant","build_factory","build_laboratory","build_turret","build_radar","build_outpost","build_workshop","build_market","build_reactor","build_shield":
			if selection.mine().any(func(u): return u.kind=="builder"):
				place_type=id.trim_prefix("build_")
				turned=-1.
				set_mode("")
				set_mode("place")
		"rotate":
			var g=ghost(mouse)
			turned=fmod((turned if turned>=0. else (g.yaw if g else 0.))+90.,360.)
		# Esc closes what is open, one thing at a time, and never takes back an order: for that there is the cross
		"cancel":
			if mode!="": set_mode("")
			elif shut.is_valid() and shut.call(): pass
			elif selection.active().any(func(u): return u.building()): selection.clear()
		"cancel_order":
			var list=selection.active()
			if PaidMods.on(sim.econ) and list and list[0].kind=="tank":
				order({"type":"cancel"},false,[list[0]])
				return
			list.reverse()          # the one on the screen first
			order({"type":"cancel"},false,list)
		"demolish","demolish_start": doom()
		"demolish_stop": spare()
		"rally": if selection.mine().any(func(u): return sim.orders.can(u.kind,"rally")): set_mode("rally")
		"train_harvester","train_builder": order({"type":"train","what":id.trim_prefix("train_")},false)
		# the card is of the active kind: a turret on it takes its second gun; else the tanks grow, all of them and nothing else
		"upgrade_hull","upgrade_gun","upgrade_both":
			var list=selection.active()
			if id=="upgrade_both" and (not PaidMods.on(sim.econ) or list.is_empty() or list[0].kind!="tank"): return
			if PaidMods.on(sim.econ) and list and list[0].kind=="tank":
				order({"type":"upgrade","part":id.trim_prefix("upgrade_")},false,[list[0]])
				return
			if list.is_empty() or list[0].kind!="turret": list=selection.mine().filter(func(u): return u.combat())
			order({"type":"upgrade","part":id.trim_prefix("upgrade_")},false,list)
		"assemble":
			for i in (BULK if queued else 1):
				var q={"type":"produce","hull":kit.hull,"gun":kit.gun}
				if PaidMods.on(sim.econ): q.merge({"hull_mod":paid_kit.hull,"gun_mod":paid_kit.gun})
				if order(q,false).is_empty(): break
		"subgroup":
			if at_lab() and selection.types().size()<2: lab_section=LAB_SECTIONS[(LAB_SECTIONS.find(lab_section)+1)%4]
			else: selection.next_type()
		"idle_worker":
			var u=selection.idle_worker()
			if u: cam.look_at_point(u.pos())
			else: note.emit("Нет свободного рабочего")
		"army": selection.army()
		"base":
			if sim.bases[team] and sim.bases[team].alive:
				set_mode("")
				selection.set_units([sim.bases[team]])
				cam.look_at_point(sim.bases[team].at)
		"factories": every("factory")
		"labs": every("laboratory")
		"tier_next": next_tier()
		"pace_slower","pace_faster":
			var list=selection.active()
			if list.is_empty(): return
			var to:int=int(list[0].job.get("pace",0))+(1 if id=="pace_faster" else -1)
			if absi(to)>1: note.emit("Быстрее некуда" if to>0 else "Медленнее некуда")
			else: order({"type":"pace","to":to},false,list)
		"menu":
			paused=not paused
			sim.paused=paused
			if paused and cam.dragging: let_go(seen)
			elif not paused and seen.x>=0.: cam.mouse=seen      # what moved under the menu did not reach the camera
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
var shut:Callable              # -> true when the interface had something of its own to close, given by the hud

# Where the plain letter is taken by a gun, a hull or an upgrade, the building listens to it with Shift.
static func shifted(kind:String,section:String,econ,name_:String)->bool:
	if name_=="refit": return kind=="factory" or (kind=="laboratory" and section=="hulls")
	# Z and X are guns in the factory and on the guns of the laboratory
	if name_=="pace_slower": return kind=="factory" or (kind=="laboratory" and section=="guns")
	if name_=="pace_faster": return kind=="factory" or (kind=="laboratory" and section=="guns") or (kind=="turret" and not SRules.on(econ,"turret_bases"))
	# and V, C, B of the factory are guns too
	if name_ in ["rally","train_harvester","train_builder"]: return kind=="factory"
	return false
# Keys of the buildings, looked at before the letters of the factory and the laboratory.
func house_key(code:int,shift:bool,u)->String:
	if code==keys.subgroup and u.kind=="factory" and u.progress>=1. and selection.types().size()<2: return "assemble"
	# in the hulls of the laboratory Shift+T is the hull of that letter
	if at_lab() and code==keys.tier_next and not (shift and lab_section=="hulls"): return "tier_next"
	if not u.building() or u.progress<1.: return ""
	if code==keys.refit and u.kind=="factory" and shift and FactoryLevels.on(sim.econ): return "factory_level"
	if u.kind=="factory" and shift:
		for n in ["rally"] if SRules.local_workers(sim.econ) else ["rally","train_harvester","train_builder"]:
			if code==keys[n]: return n
	if code==keys.refit and u.kind in ["separator","radar","laboratory"] and shift==shifted(u.kind,lab_section,sim.econ,"refit"): return "refit"
	if sim.works.tech.paced(u):
		for n in ["pace_slower","pace_faster"]:
			if code==keys[n] and shift==shifted(u.kind,lab_section,sim.econ,n): return n
	return ""

# The command whose key this is, among what makes sense for the selection now.
func action_of(code:int,shift:=false)->String:
	var names=["menu","subgroup","idle_worker","army","base","factories","labs"]
	var buildings=sim.works.build.TYPES.map(func(q): return "build_"+q)
	if mode=="build": names=["cancel"]+buildings+names
	elif mode=="place": names=["cancel","rotate"]+buildings+names
	else:
		var active=selection.active() if selection.own() else []
		var kinds=active.map(func(u): return u.kind)
		if active:
			var house:=house_key(code,shift,active[0])
			if house!="": return house
		if not demolition_targets().is_empty(): names.append("demolish")
		names.append("cancel")
		if "builder" in kinds: names+=["build_menu"]
		if "harvester" in kinds: names+=["gather","return_cargo"]
		if "tank" in kinds: names+=["upgrade_hull","upgrade_gun"]+(["ward"] if not sim.works.late.standing(team,"shield").is_empty() else [])
		if "market" in kinds: names+=["trade_elements","trade_minerals"]
		if "reactor" in kinds: names+=["ignite"]
		if "shield" in kinds: names+=["ward"]
		if "turret" in kinds: names+=["upgrade_gun"]
		if "factory" in kinds:
			names+=["assemble"]      # its rally and workers are on Shift: house_key
			for k in keys:
				if k.begins_with("hull_") or k.begins_with("gun_"): names.append(k)
		# in a laboratory only the keys that are drawn on the open page: guns or hulls that are still closed
		var part={"guns":"gun_","hulls":"hull_"}.get(lab_section,"")
		if at_lab() and part!="": for k in keys: if k.begins_with(part): names.append(k)
		if "hq" in kinds: names+=["rally"] if SRules.lab_tiers(sim.econ) else ["research","rally"]
		if SRules.local_workers(sim.econ) and ("hq" in kinds or "outpost" in kinds): names+=["train_harvester","train_builder","rally"]
		if active.any(func(u): return u.m!=null): names+=["move","attack_move","stop","hold","patrol"]
	if shift: for n in names: if keys.get(n)==(code|KEY_MASK_SHIFT): return n      # Titan and Mammoth
	for n in names: if keys.get(n)==code: return n
	for n in names: if ALSO.get(n)==code: return n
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
	if e.ctrl_pressed and code==DEMOLISH_LEFT and not demolition_targets().is_empty():
		command("demolish")
		return
	var a=action_of(code,e.shift_pressed)
	if a: command(a,e.shift_pressed)

# The end of a drag of the map must not be lost on the way: a plate, a page of the menu or the pause may take the events
# before _unhandled_input (272). Nothing is marked as handled here.
func _input(e):
	if cam==null or not e is InputEventMouse: return
	seen=e.position
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_MIDDLE and not e.pressed and cam.dragging: let_go(e.position)
	# the release never came: the move itself says that the button is up
	elif cam.dragging and not e.button_mask&MOUSE_BUTTON_MASK_MIDDLE: let_go(e.position)
# Let go at the edge, the pointer must not send the camera off: it scrolls again after the pointer has left the edge.
func let_go(at:Vector2):
	cam.dragging=false
	cam.mouse=at
	cam.edge_lock=cam.edge_of(at)!=Vector2.ZERO

func _unhandled_input(e):
	if e is InputEventKey:
		if deaf: return
		if e.pressed and not e.echo: key(e)
		elif not e.pressed and e.physical_keycode in [keys.demolish,DEMOLISH_LEFT,KEY_CTRL]: spare()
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
	spare()
	press=Vector2.INF
	boxing=false
	cam.dragging=false
	cam.mouse=Vector2(-1,-1)
	seen=Vector2(-1,-1)
