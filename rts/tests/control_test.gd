extends SceneTree
# Headless check of the control layer: auto/run.ps1 check_control [name of one part]
const World=preload("res://rts/world.gd")
const Session=preload("res://rts/session.gd")
const DT=1./30.
var world
var s                      # the session
var sim
var passed=0
var failed=0
var arena=Vector2.ZERO     # middle of a flat open field, lying along x

func _initialize(): go.call_deferred()

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func go():
	world=World.new()
	root.add_child(world)
	await world.build()
	var args=OS.get_cmdline_user_args()
	var parts=["start","refusals","queue","groups","picking","mouse","camera","through","pace","hold","attack_move","attack","cliff","stop","patrol","bridge","death","mend"]
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		open("duel" if name in ["start"] else ("sandbox" if name in ["picking","groups"] else "bare"))
		if arena==Vector2.ZERO: find_arena()
		call("test_"+name)
		s.finish()
		await process_frame
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

func open(kind:String):
	s=Session.new()
	root.add_child(s)
	s.start(world,kind)
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim

# ---------- helpers ----------
func run(seconds:float,done:=Callable(),watch:=Callable())->float:
	var t=0.
	while t<seconds:
		sim.step(DT)
		t+=DT
		if watch.is_valid(): watch.call(DT)
		if done.is_valid() and done.call(): break
	return t

func find_arena():
	var best=-INF
	var map=world.map
	for x in range(-70,71,2):
		for z in range(-70,71,2):
			var p=Vector2(x,z)
			var h=map.height_at(p)
			if h<0. or h>1.: continue
			var room=INF
			for dx in range(-22,23,2):
				for dz in [-6.,-3.,0.,3.,6.]:
					var q=p+Vector2(dx,dz)
					room=minf(room,sim.field.space(q) if absf(map.height_at(q)-h)<.3 else 0.)
			if room>best:
				best=room
				arena=p
	print("arena ",arena," room ",snappedf(best,.1))

func tank(team:int,x:float,z:float,gun:="smoky",hull:="hunter",tough:=false):
	var u=sim.spawn_tank(team,[hull,gun,3,3],arena+Vector2(x,z),Vector2.RIGHT if team==0 else Vector2.LEFT)
	if tough:
		u.body.max_hp=100000.
		u.body.hp=100000.
		u.seen_hp=100000.
	return u
func order(units:Array,type:String,point=null,queued:=false,target=null)->Dictionary:
	var o={"type":type}
	if point!=null: o.point=point
	if target!=null: o.target=target
	return sim.orders.issue(0,units,o,queued)

# ---------- real input events ----------
func send(e:InputEvent): root.push_input(e,true)
func key(name:String,ctrl:=false,shift:=false):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.physical_keycode=OS.find_keycode_from_string(name)
		e.pressed=down
		e.ctrl_pressed=ctrl
		e.shift_pressed=shift
		send(e)
func button(at:Vector2,index:int,down:bool,shift:=false,ctrl:=false,double:=false):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=index
	e.pressed=down
	e.shift_pressed=shift
	e.ctrl_pressed=ctrl
	e.double_click=double
	send(e)
func move_mouse(at:Vector2,relative:=Vector2.ZERO,mask:=0):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	e.relative=relative
	e.button_mask=mask
	send(e)
func click(at:Vector2,index:=MOUSE_BUTTON_LEFT,shift:=false,ctrl:=false,double:=false):
	move_mouse(at)
	button(at,index,true,shift,ctrl,double)
	button(at,index,false,shift,ctrl)
func drag(a:Vector2,b:Vector2,shift:=false):
	move_mouse(a)
	button(a,MOUSE_BUTTON_LEFT,true,shift)
	move_mouse(a.lerp(b,.5))
	move_mouse(b)
	button(b,MOUSE_BUTTON_LEFT,false,shift)
func screen_of(u)->Vector2: return s.controls.pick.rect(u).get_center()
func screen_at(p:Vector2)->Vector2: return s.cam.project(world.place(p))
func picked()->Array: return s.selection.picked
func mine(kind:="tank")->Array: return sim.units_of(0).filter(func(u): return u.kind==kind)
func look(units:Array):
	var sum=Vector2.ZERO
	for u in units: sum+=u.pos()
	s.cam.look_at_point(sum/units.size(),true)

# ---------- parts ----------
# The healer with nobody to fight mends a tank that is only scratched; a whole one it leaves alone (416).
func test_mend():
	var doctor=tank(0,0,0,"isida","hornet")
	var mate=tank(0,8,0)
	mate.body.hp=mate.body.max_hp*.8
	var was:float=mate.body.hp
	run(8.)
	ok("no enemy: a tank at 80 % is mended",mate.body.hp>was+5.,"%.0f -> %.0f of %.0f"%[was,mate.body.hp,mate.body.max_hp])
	run(40.,func(): return mate.body.hp>=mate.body.max_hp-.5)
	ok("to the full",mate.body.hp>=mate.body.max_hp-.5,"%.0f of %.0f"%[mate.body.hp,mate.body.max_hp])
	run(3.)
	ok("and then it rests",of_friend(doctor)==null)
func of_friend(u): return sim.fight.of[u.body].friend if sim.fight.of.has(u.body) else null

func test_start():
	for team in 2:
		var count={}
		for u in sim.units_of(team): count[u.kind]=count.get(u.kind,0)+1
		ok("start of side %d: headquarters, 1 builder, 2 harvesters, squad"%team,count.get("hq")==1 and count.get("builder")==1 and count.get("harvester")==2 and count.get("tank")==1,str(count))
	var shown=0
	for i in world.map.data.buildings.size(): shown+=int(world.works[i].visible)
	ok("only the headquarters stand",shown==2,str(shown))
	var plot=world.map.pt(world.map.data.buildings[1].at)
	ok("the freed plots can be driven",sim.field.space(plot)>2.,"space %.1f"%sim.field.space(plot))
	var enemy=sim.units_of(1).filter(func(u): return u.combat())[0]
	var from:Vector2=enemy.pos()
	run(10.)
	ok("side 1 stands",enemy.pos().distance_to(from)<.5)

func test_refusals():
	var t=tank(0,0,0)
	var e=tank(1,10,0)
	var h=sim.spawn_worker(0,"harvester",arena+Vector2(-8,0),Vector2.RIGHT)
	var b=sim.spawn_worker(0,"builder",arena+Vector2(-14,0),Vector2.RIGHT)
	var r=sim.orders.issue(0,[e],{"type":"move","point":arena},false)
	ok("another side's machines do not obey",r.done.is_empty() and r.reason=="Чужими не командуют",r.reason)
	for q in [["return_cargo",h],["repair",b]]:
		r=order([q[1]],q[0],arena)
		ok("%s with nothing to work on is refused with words"%q[0],r.done.is_empty() and r.reason!="",r.reason)
	r=order([t],"gather",arena)
	ok("a tank cannot gather",r.done.is_empty() and r.reason!="",r.reason)
	r=order([t],"attack",null,false,t)
	ok("own unit is no target",r.done.is_empty())
	r=order([t],"attack",null,false,sim.bases[1])
	ok("an enemy building may be ordered as a target",r.done==[t],r.reason)
	order([t],"stop")
	sim.sight=func(_team,u): return u!=e
	r=order([t],"attack",null,false,e)
	ok("what is not seen cannot be ordered",r.done.is_empty(),r.reason)
	sim.sight=Callable()
	r=order([h],"attack_move",arena+Vector2(-8,6))
	ok("a worker takes attack-move as a drive",r.done==[h] and h.order.type=="move")

func test_queue():
	var t=tank(0,-18,0)
	var points=[arena+Vector2(-6,3),arena+Vector2(6,-3),arena+Vector2(18,0)]
	order([t],"move",points[0])
	order([t],"move",points[1],true)
	order([t],"move",points[2],true)
	ok("two orders wait in the queue",t.queue.size()==2)
	var seen=[INF,INF,INF]
	var when=[0.,0.,0.]
	var clock=[0.]
	run(30.,func(): return t.idle(),func(dt):
		clock[0]+=dt
		for i in 3:
			var d=t.pos().distance_to(points[i])
			if d<seen[i]:
				seen[i]=d
				when[i]=clock[0])
	ok("all three points visited in order",seen.max()<2.2 and when[0]<when[1] and when[1]<when[2],str(seen.map(func(d): return snappedf(d,.1)))+" "+str(when.map(func(d): return snappedf(d,.1))))
	ok("ends standing",t.idle())
	order([t],"stop")
	order([t],"move",points[0])
	order([t],"stop",null,true)
	order([t],"move",points[1],true)
	run(30.,func(): return t.idle())
	ok("a queued stop does not strand what follows it",t.idle() and t.pos().distance_to(points[1])<2.2,"%.1f m off"%t.pos().distance_to(points[1]))
	order([t],"move",points[0])
	order([t],"move",points[1],true)
	order([t],"move",points[2])
	ok("an order without Shift clears the queue",t.queue.is_empty() and t.order.point.distance_to(points[2])<.5)

func test_groups():
	var army=mine()
	look(army)
	key("F2")
	ok("F2 takes the whole army",picked().size()==12 and picked().all(func(u): return u.combat()))
	for n in 10:
		s.selection.set_units([army[n]])
		key(str(n),true)
	var good=true
	for n in 10:
		key(str(n))
		good=good and picked()==[army[n]]
	ok("Ctrl+0-9 assigns, 0-9 recalls",good)
	key("1")
	s.selection.set_units([army[5]])
	key("1",false,true)
	key("2")
	key("1")
	ok("Shift+digit adds to the group",picked().size()==2 and army[5] in picked() and army[1] in picked())
	var workers=sim.units_of(0).filter(func(u): return u.worker())
	s.selection.set_units(workers)
	key("7",true)
	s.selection.set_units([sim.bases[0]])
	key("8",true)
	key("7")
	var a=picked().size()
	key("8")
	ok("workers and a building make groups too",a==3 and picked()==[sim.bases[0]])
	s.cam.look_at_point(Vector2.ZERO,true)
	s.controls.last_group=-1
	key("7")
	var far=s.cam.goal
	key("7")
	var mid=Vector2.ZERO
	for u in workers: mid+=u.pos()/3.
	ok("first press leaves the camera, the second brings it",far.distance_to(world.place(Vector2.ZERO))<8. and Vector2(s.cam.goal.x,s.cam.goal.z).distance_to(mid)<8.,str(far)+" "+str(s.cam.goal))

func test_picking():
	var army=mine()
	look(army)
	click(screen_of(army[0]))
	ok("a click on the model selects it",picked()==[army[0]])
	var r=s.controls.pick.rect(army[3])
	click(Vector2(r.position.x-6.,r.get_center().y))
	ok("a click just beside the model still selects",picked().size()==1,str(picked().map(func(u): return u.type())))
	click(screen_of(army[1]),MOUSE_BUTTON_LEFT,true)
	click(screen_of(army[4]),MOUSE_BUTTON_LEFT,true)
	var n=picked().size()
	click(screen_of(army[4]),MOUSE_BUTTON_LEFT,true)
	ok("Shift click adds and removes",n==picked().size()+1 and not army[4] in picked())
	var area=Rect2(screen_of(army[0]),Vector2.ZERO)
	for u in army: area=area.expand(screen_of(u))
	drag(area.position-Vector2(30,30),area.end+Vector2(30,30))
	ok("a box takes the army",picked().size()==12 and picked().all(func(u): return u.combat()),str(picked().size()))
	s.selection.clear()
	drag(Vector2(5,5),s.cam.screen()-Vector2(5,5))
	ok("fighters beat workers and buildings in a box",picked().size()>=12 and picked().all(func(u): return u.combat() and u.team==0),str(picked().map(func(u): return u.kind).slice(0,3)))
	var workers=sim.units_of(0).filter(func(u): return u.worker())
	s.cam.look_at_point(sim.bases[0].at+Vector2(0,8),true)
	var home=s.controls.pick.rect(sim.bases[0])
	for w in workers: home=home.merge(s.controls.pick.rect(w))
	drag(home.position-Vector2(5,5),home.end+Vector2(5,5))
	ok("workers beat buildings in a box",picked().size()==3 and picked().all(func(u): return u.worker()),str(picked().map(func(u): return u.kind)))
	click(screen_of(sim.bases[0])+Vector2(0,-20))
	ok("a click on the headquarters",picked()==[sim.bases[0]])
	var h=mine("harvester")[0]
	s.cam.look_at_point(h.pos(),true)
	click(screen_of(h),MOUSE_BUTTON_LEFT,false,false,true)
	ok("double click takes all of the type on screen",picked().size()==2 and picked().all(func(u): return u.kind=="harvester"),str(picked().map(func(u): return u.kind)))
	s.selection.clear()
	look(army)
	click(screen_of(army[0]),MOUSE_BUTTON_LEFT,false,true)
	var same=army.filter(func(u): return u.type()==army[0].type()).size()
	ok("Ctrl click takes all of the type",picked().size()==same and same>1,"%d of %d"%[picked().size(),same])
	drag(area.position-Vector2(30,30),area.end+Vector2(30,30))
	var types=s.selection.types().size()
	var first=s.selection.sub
	key("Tab")
	var second=s.selection.sub
	for i in types-1: key("Tab")
	ok("Tab walks the types inside the selection",types>3 and second!=first and s.selection.sub==first,"%d types"%types)
	var foes=sim.units_of(1).filter(func(u): return u.combat())
	look(foes)
	click(screen_of(foes[0]))
	ok("an enemy can be looked at, one only",picked()==[foes[0]] and not s.selection.own())
	drag(Vector2(5,5),s.cam.screen()-Vector2(5,5))
	ok("a box over enemies takes only one",picked().size()==1 and not s.selection.own())
	var at=foes[0].pos()
	key("S")
	ok("no orders for a looked at enemy",foes[0].order.type=="hold" and foes[0].pos().distance_to(at)<.1)
	key("F1")
	var w1=picked().duplicate()
	key("F1")
	ok("F1 steps through idle workers",w1.size()==1 and w1[0].worker() and picked().size()==1 and picked()[0]!=w1[0])
	for u in workers: order([u],"patrol",u.pos()+Vector2(0,10))
	s.selection.clear()
	key("F1")
	ok("F1 skips busy workers",picked().is_empty())
	key("Backspace")
	ok("Backspace goes to the headquarters",Vector2(s.cam.goal.x,s.cam.goal.z).distance_to(sim.bases[0].at)<25.)

func test_mouse():
	var a=tank(0,-12,0)
	var b=tank(0,-12,5)
	var e=tank(1,16,0,"smoky","hunter",true)
	order([e],"hold")
	sim.drill.start(e,{"type":"hold"})
	look([a,b])
	key("F2")
	var p=arena+Vector2(-2,2)
	click(screen_at(p),MOUSE_BUTTON_RIGHT)
	ok("right click on the ground: go",a.order.type=="move" and b.order.type=="move" and a.order.point.distance_to(b.order.point)>2.5,"%.1f apart"%a.order.point.distance_to(b.order.point))
	click(screen_at(arena+Vector2(-2,-4)),MOUSE_BUTTON_RIGHT,true)
	ok("Shift right click queues",a.queue.size()==1)
	key("S")
	ok("S stops and drops the queue",a.order.type=="idle" and a.queue.is_empty())
	key("H")
	ok("H holds",a.order.type=="hold" and a.m.anchored)
	key("A")
	ok("A waits for the place",s.controls.mode=="attack_move")
	key("Escape")
	ok("Esc cancels",s.controls.mode=="")
	key("A")
	click(screen_at(p),MOUSE_BUTTON_RIGHT)
	ok("right button cancels too, no order",s.controls.mode=="" and a.order.type=="hold")
	key("A")
	click(screen_at(p))
	ok("A then click: attack-move",a.order.type=="attack_move" and s.controls.mode=="")
	key("P")
	click(screen_at(p))
	ok("P then click: patrol",a.order.type=="patrol")
	key("M")
	click(screen_at(p))
	ok("M then click: go",a.order.type=="move")
	key("A")
	click(screen_of(e))
	ok("A on an enemy: attack him",a.order.type=="attack" and a.order.target==e)
	key("S")
	click(screen_of(e),MOUSE_BUTTON_RIGHT)
	ok("right click on an enemy: attack",a.order.type=="attack" and b.order.type=="attack")
	var h=sim.spawn_worker(0,"builder",arena+Vector2(-18,0),Vector2.RIGHT)
	look([h])
	click(screen_of(h))
	key("B")
	ok("B opens the build menu",s.controls.mode=="build")
	s.ui.refresh()
	ok("the menu shows its keys",s.ui.state.commands.map(func(c): return c.key)==["S","E","F","L","T","D","O","W","M","K","G","Escape"],str(s.ui.state.commands.map(func(c): return c.key)))
	var wrong=[]
	for c in s.ui.state.commands.duplicate():
		if not c.id.begins_with("build_"): continue
		key("Escape")
		s.controls.set_mode("")
		key("B")
		key(c.key)
		if s.controls.mode!="place" or s.controls.place_type!=c.id.trim_prefix("build_"): wrong.append([c.id,c.key,s.controls.mode,s.controls.place_type])
	ok("each key on the menu puts its own building under the cursor",wrong.is_empty(),str(wrong))
	var codes={}
	var names=["cancel","rotate","menu","subgroup","idle_worker","army","base","build_separator","build_powerplant","build_factory","build_laboratory","build_turret","build_radar","build_outpost","build_workshop","build_market","build_reactor","build_shield"]
	for n in names: codes[s.controls.keys[n]]=true
	ok("and no key does two things while building",codes.size()==names.size(),"%d keys for %d doings"%[codes.size(),names.size()])
	s.controls.set_mode("")
	key("B")
	key("E")
	ok("E puts the power plant under the cursor",s.controls.mode=="place" and s.controls.place_type=="powerplant",s.controls.mode)
	key("Escape")
	s.ui.refresh()
	ok("ui_state: selection, keys, availability",s.ui.state.selected.size()==1 and s.ui.state.commands.size()==5 and s.ui.state.commands.all(func(c): return c.enabled),str(s.ui.state.commands.size()))
	ok("the text line says who and which keys",s.ui.line().contains("Строитель") and s.ui.line().contains("[B]"),s.ui.line())

func test_camera():
	var c=s.cam
	c.look_at_point(arena,true)
	var at=Vector2(1500,250)
	var before=c.ground(at)
	button(at,MOUSE_BUTTON_WHEEL_UP,true)
	button(at,MOUSE_BUTTON_WHEEL_UP,true)
	for i in 120: c.update(1./120.)
	var after=c.ground(at)
	ok("the wheel comes closer to the cursor",c.size<c.book.size-4. and before.distance_to(after)<1.5,"size %.1f, point moved %.2f m"%[c.size,before.distance_to(after)])
	var runs=[]
	for fps in [30,240]:
		c.look_at_point(arena,true)
		c.goal+=Vector3(12,0,0)
		for i in fps/3: c.update(1./fps)
		runs.append(c.focus.x)
	ok("smoothness does not depend on the frame rate",absf(runs[0]-runs[1])<.15,str(runs))
	c.look_at_point(Vector2(900,900),true)
	ok("the map has borders",absf(c.focus.x)<112. and absf(c.focus.z)<112.,str(c.focus))
	c.look_at_point(arena,true)
	c.edge_scroll=true
	move_mouse(Vector2(c.screen().x-1.,c.screen().y*.5))
	var x=c.goal
	for i in 30: c.update(DT)
	ok("the screen edge moves the camera",c.goal.distance_to(x)>5.,"%.1f m"%c.goal.distance_to(x))
	move_mouse(c.screen()*.5)
	c.edge_scroll=false
	button(c.screen()*.5,MOUSE_BUTTON_MIDDLE,true)
	x=c.goal
	move_mouse(c.screen()*.5+Vector2(200,0),Vector2(200,0),MOUSE_BUTTON_MASK_MIDDLE)
	button(c.screen()*.5,MOUSE_BUTTON_MIDDLE,false)
	ok("the middle button drags the ground",c.goal.distance_to(x)>3.)
	let_go()
	still()
	c.look_at_point(arena,true)
	key("F5",true)
	c.look_at_point(arena+Vector2(30,30),true)
	key("F5")
	ok("Ctrl+F5 writes, F5 returns",Vector2(c.goal.x,c.goal.z).distance_to(arena)<1.)
	c.minimap_click(Vector2(.5,.5))
	ok("a click on the minimap",Vector2(c.goal.x,c.goal.z).length()<3.,str(c.goal))
	tank(0,0,0)
	var u=mine()[0]
	c.look_at_point(arena+Vector2(40,40),true)
	u.body.hp-=10.
	run(.2)
	key("Space")
	ok("Space goes to the last alarm",Vector2(c.goal.x,c.goal.z).distance_to(u.pos())<12.,str(s.ui.alerts.size()))
	key("F10")
	var t=sim.clock
	sim.frame(.1)
	ok("F10 pauses",sim.paused and sim.clock==t)
	key("F10")
	ok("F10 again goes on",not sim.paused)

# The hand has stopped, so has the picture (416): the wheel's glide does not follow the pointer, and the height of the ground,
# caught up with late after a drag over a slope, is not seen.
func still():
	var c=s.cam
	var mid:Vector2=c.screen()*.5
	var ends=[]
	for moves in [false,true]:
		c.look_at_point(arena,true)
		c.goal_size=40.
		for i in 60: c.update(DT)
		move_mouse(mid+Vector2(90,50))
		c.zoom(3.,mid+Vector2(90,50))
		for i in 30:
			if moves: move_mouse(mid+Vector2(90+i*9,50-i*5),Vector2(9,-5))
			c.update(DT)
		ends.append(Vector2(c.focus.x,c.focus.z))
	ok("moving the mouse after the wheel does not move the map",ends[0].distance_to(ends[1])<.01,"%.2f m"%ends[0].distance_to(ends[1]))
	c.look_at_point(arena,true)
	for i in 60: c.update(DT)
	button(mid,MOUSE_BUTTON_MIDDLE,true)
	move_mouse(mid+Vector2(60,30),Vector2(60,30),MOUSE_BUTTON_MASK_MIDDLE)
	c.focus.y+=5.          # as after a pull down from the plateau
	c.place()
	button(mid+Vector2(60,30),MOUSE_BUTTON_MIDDLE,false)
	var mark:=Vector3(arena.x,c.map.height_at(arena),arena.y)
	var was:Vector2=c.project(mark)
	var far:=0.
	for i in 60:
		c.update(DT)
		far=maxf(far,was.distance_to(c.project(mark)))
	ok("let go after a slope: the picture stands",far<1.,"%.1f px"%far)
	ok("and the height is caught up with",absf(c.focus.y-c.map.height_at(Vector2(c.focus.x,c.focus.z)))<.1)

# The camera lets go of the middle button (272, 273). A plate of the interface stands in as a control that takes the mouse.
func let_go():
	var c=s.cam
	var mid:Vector2=c.screen()*.5
	var edge:=Vector2(1.,c.screen().y*.5)
	var held:=func():
		c.look_at_point(arena,true)
		c.dragging=false
		move_mouse(mid)
		button(mid,MOUSE_BUTTON_MIDDLE,true)
		move_mouse(mid+Vector2(20,0),Vector2(20,0),MOUSE_BUTTON_MASK_MIDDLE)
	# how far a move of the mouse with nothing held takes the camera
	var free:=func()->float:
		var was=c.goal
		move_mouse(mid+Vector2(160,40),Vector2(160,40))
		c.update(DT)
		return c.goal.distance_to(was)
	held.call()
	ok("the button is down: the ground is dragged",c.dragging)
	key("F10")
	button(mid,MOUSE_BUTTON_MIDDLE,false)
	key("F10")
	var moved:float=free.call()
	ok("paused in the middle of a drag, let go in the menu: the camera stays",not c.dragging and moved<.01,"%.1f m"%moved)
	held.call()
	key("F10")
	key("F10")
	ok("a pause drops the drag by itself",not c.dragging)
	button(mid,MOUSE_BUTTON_MIDDLE,false)
	# the release is lost altogether: the move says the button is up
	held.call()
	moved=free.call()
	ok("a lost release: the first move without the button lets go",not c.dragging and moved<.01,"%.1f m"%moved)
	c.edge_scroll=true
	held.call()
	move_mouse(edge,edge-mid,MOUSE_BUTTON_MASK_MIDDLE)
	button(edge,MOUSE_BUTTON_MIDDLE,false)
	var was=c.goal
	for i in 30: c.update(DT)
	ok("let go at the edge: the camera does not run off",c.goal.distance_to(was)<.01 and c.push()==Vector2.ZERO,"%.1f m"%c.goal.distance_to(was))
	move_mouse(edge+Vector2(2,3))
	ok("and stays while the pointer is still at the edge",c.push()==Vector2.ZERO,str(c.push()))
	move_mouse(mid)
	c.update(DT)
	move_mouse(edge)
	ok("gone in and back to the edge: it scrolls as ever",c.push().x<-.9,str(c.push()))
	move_mouse(mid)
	button(mid,MOUSE_BUTTON_MIDDLE,true)
	button(mid,MOUSE_BUTTON_MIDDLE,false)
	move_mouse(edge)
	ok("a click of the middle button away from the edge locks nothing",c.push().x<-.9,str(c.push()))
	move_mouse(mid)
	c.edge_scroll=false
	var plate:=Control.new()
	plate.position=Vector2(0,c.screen().y-200.)
	plate.size=Vector2(400,200)
	root.add_child(plate)
	var on:=plate.position+plate.size*.5
	held.call()
	button(on,MOUSE_BUTTON_MIDDLE,false)
	ok("let go over a plate of the interface",not c.dragging)
	held.call()
	button(on,MOUSE_BUTTON_LEFT,true)
	button(mid,MOUSE_BUTTON_MIDDLE,false)
	button(mid,MOUSE_BUTTON_LEFT,false)
	ok("let go while another button is held on a plate",not c.dragging)
	plate.queue_free()

func test_through():
	var group=[]
	for i in 6: group.append(tank(0,-19.-(i/3)*4.,(i%3-1)*4.,["smoky","flamethrower","isida","railgun","twins","thunder"][i],"hunter",true))
	var foes=[]
	for i in 3:
		var e=tank(1,0,(i-1)*5.5,"smoky","hunter",true)
		sim.drill.start(e,{"type":"hold"})
		foes.append(e)
	var goal=arena+Vector2(20,0)
	order(group,"move",goal)
	var still={}
	var worst=[0.]
	var moved_off=[0]
	var t=run(30.,func(): return group.all(func(u): return u.idle()),func(dt):
		for u in group:
			if u.idle(): continue
			still[u]=still.get(u,0.)+dt if u.m.v.length()<.4 else 0.
			worst[0]=maxf(worst[0],still[u])
			if u.m.why in ["post","shift","cover","orbit","chase"]: moved_off[0]+=1)
	var left=group.map(func(u): return snappedf(u.pos().distance_to(goal),.1))
	ok("move through the enemy: all arrive",group.all(func(u): return u.idle()) and left.max()<10.,"%.1f s, %s"%[t,str(left)])
	ok("nobody stops to fight",worst[0]<2.5 and moved_off[0]==0,"longest stand %.1f s"%worst[0])
	var hurt=foes.map(func(e): return 100000.-e.body.hp)
	ok("they shoot while driving",hurt.max()>0.,str(hurt.map(func(v): return int(v))))

func test_pace():
	var fast=tank(0,-20,-2,"smoky","wasp")
	var slow=tank(0,-20,2,"smoky","mammoth")
	order([fast,slow],"move",arena+Vector2(20,0))
	var apart=[0.]
	run(30.,func(): return fast.idle() and slow.idle(),func(_dt): apart[0]=maxf(apart[0],fast.pos().distance_to(slow.pos())))
	ok("a mixed group keeps together: the slow one is not left",fast.idle() and slow.idle() and apart[0]<9.,"widest %.1f m"%apart[0])

func test_hold():
	var a=tank(0,0,0,"smoky","wasp",true)
	var b=tank(0,0,4,"flamethrower","hornet",true)
	for q in [[9,-2,"thunder"],[10,3,"railgun"],[8,7,"smoky"],[30,0,"railgun"]]:
		var e=tank(1,q[0],q[1],q[2],"titan",true)
		sim.drill.start(e,{"type":"hold"})
	var other=[]
	for i in 3: other.append(tank(0,-16.,(i-1)*3.5,"smoky","mammoth",true))
	order([a,b],"hold")
	var from=[a.pos(),b.pos()]
	var far=[0.]
	order(other,"move",arena+Vector2(1,2))
	var t=run(20.,Callable(),func(_dt):
		far[0]=maxf(far[0],maxf(a.pos().distance_to(from[0]),b.pos().distance_to(from[1]))))
	ok("hold: moved less than half a metre under fire and a push",far[0]<.5,"%.2f m in %.0f s"%[far[0],t])
	ok("hold: still shoots",sim.units_of(1).any(func(u): return u.combat() and u.body.hp<100000.))

func test_attack_move():
	var group=[]
	for i in 4: group.append(tank(0,-20.-(i/2)*4.,(i%2)*4.-2.,"smoky","hunter",true))
	var e=tank(1,2,0,"smoky","wasp")
	e.body.hp=250.
	sim.drill.start(e,{"type":"hold"})
	var goal=arena+Vector2(21,0)
	order(group,"attack_move",goal)
	var fought=[false]
	var t=run(60.,func(): return group.all(func(u): return u.idle()),func(_dt):
		for u in group: fought[0]=fought[0] or u.order.get("fighting",false))
	ok("attack-move: fights on the way",fought[0] and not e.alive)
	var left=group.map(func(u): return snappedf(u.pos().distance_to(goal),.1))
	ok("then goes on to the point",group.all(func(u): return u.idle()) and left.max()<9.,"%.1f s, %s"%[t,str(left)])

func test_attack():
	var a=tank(0,-22,0,"smoky","hunter",true)
	var near=tank(1,0,6,"smoky","hunter",true)
	var far=tank(1,12,-3,"smoky","hunter",true)
	for e in [near,far]: sim.drill.start(e,{"type":"hold"})
	order([a],"attack",null,false,far)
	run(15.)
	ok("attack: the ordered one is shot, not the nearer",far.body.hp<100000. and near.body.hp==100000.,"far %d near %d"%[100000-far.body.hp,100000-near.body.hp])
	ok("came into range",a.pos().distance_to(far.pos())<=a.body.weapon_range+.5,"%.1f of %.1f"%[a.pos().distance_to(far.pos()),a.body.weapon_range])
	far.body.alive=false
	far.body.hp=0.
	run(1.)
	ok("target dead: the order is over",a.idle())

# The plateau of the "Duel" base. PIT: a strip under its cliff with no road to it. The other place, "under", is found on the map:
# low ground with a road to it, near the edge, not seen from the top. Tanks told to attack there used to stand for good.
const EDGE=Vector2(-78,-43)
const PIT=Vector2(-77,-36.5)
var top=Vector2.INF
var under=Vector2.INF
func road(a:Vector2,b:Vector2)->float:
	var line=sim.field.route(a,b)
	if line.is_empty() or line[-1].distance_to(b)>3.: return INF
	var sum=0.
	for i in range(1,line.size()): sum+=line[i].distance_to(line[i-1])
	return sum
func find_cliff(open_:=false)->bool:          # open_: the same, but the top does see it
	var map=sim.field.map
	var home:Vector2=sim.bases[0].at
	# the nearest first: a tank that is closer than .6 of its range used to take itself for arrived
	for far in ([13.,17.,20.] if open_ else [9.,11.,13.]):
		for x in range(-60,61,2):
			for y in range(-60,61,2):
				var h:Vector2=((home+Vector2(x,y))*.5).round()*2.
				if map.height_at(h)<3.8 or sim.field.space(h)<2.5: continue
				for i in 16:
					var l:Vector2=((h+Vector2.RIGHT.rotated(TAU*i/16.)*far)*.5).round()*2.
					if map.height_at(l)>.5 or map.height_at(l)<-.2 or sim.field.space(l)<2. or sim.field.paths.is_point_solid(Vector2i(l*.5)): continue
					if sim.field.blocked(Vector3(h.x,map.height_at(h)+(1.1 if open_ else 2.),h.y),Vector3(l.x,map.height_at(l)+(.7 if open_ else 1.4),l.y)).is_finite()==open_: continue
					var way=road(h,l)
					if way<22. or way>120.: continue
					top=h
					under=l
					print("  cliff: from ",h," to ",l,", ",snappedf(h.distance_to(l),.1)," m, by road ",snappedf(way,.1))
					return true
	return false
func dummy(at:Vector2,hull:="mammoth"):
	var e=sim.spawn_tank(1,[hull,"smoky",0,0],at,Vector2.DOWN)
	e.c.look=1e9            # a target that neither shoots nor moves
	e.body.max_hp=100000.
	e.body.hp=100000.
	return e
func squad(guns:Array,place=top)->Array:
	var out=[]
	for i in guns.size(): out.append(sim.spawn_tank(0,["hornet",guns[i],0,0],sim.field.settle(place+[Vector2.ZERO,Vector2(4,0),Vector2(0,4),Vector2(-4,0)][i],1.5),Vector2.DOWN))
	return out
func away(list:Array):
	for u in list:
		u.body.alive=false
		u.body.hp=0.
	run(.5)
func dealt_by(list:Array)->Array: return list.map(func(u): return roundi(u.c.dealt))
func test_cliff():
	var map=sim.field.map
	var found=find_cliff()
	ok("a road leads down to where the top does not see",found)
	if not found: return
	for guns in [["smoky","smoky","smoky","smoky"],["railgun","twins","thunder","freeze"],["flamethrower","isida","shotgun","vulcan"],["ricochet","smoky","railgun","twins"]]:
		var e=dummy(under)
		var group=squad(guns)
		order(group,"attack",null,false,e)
		var first=[-1.]
		var t0=sim.clock
		run(30.,Callable(),func(_dt): if first[0]<0. and e.body.hp<e.body.max_hp: first[0]=sim.clock-t0)
		var dealt=dealt_by(group)
		ok("attack under the cliff, %s: all four shoot"%", ".join(guns),first[0]>=0. and dealt.all(func(d): return d>0),"first hit after %.1f s, dealt %s"%[first[0],dealt])
		away(group+[e])
	# the point of attack-move is the enemy itself
	var e=dummy(under)
	var group=squad(["smoky","smoky","smoky","smoky"])
	order(group,"attack_move",under)
	run(30.)
	ok("attack-move to it: they shoot as well",dealt_by(group).count(0)==0,str(dealt_by(group)))
	away(group+[e])
	# a worker and a building down there
	# a fresh field: the wrecks of the fights above lie on the very place, so where he stands and how long the guns take
	# to get to him turned on how those fights had gone (on a clean field 30 s were never enough: reports/226)
	s.finish()
	open("bare")
	var w=sim.spawn_worker(1,"builder",under,Vector2.DOWN)
	group=squad(["smoky","twins"])
	order(group,"attack",null,false,w)
	var since:float=sim.clock
	run(45.,func(): return not w.alive)
	ok("a worker under the cliff is shot",not w.alive,"%.1f s of 45, %d hp left"%[sim.clock-since,int(w.hp_left)])
	away(group)
	# from above where there is a line: nobody drives away from it
	found=find_cliff(true)
	ok("a place that the top does see",found)
	for gun in ["smoky","railgun","thunder","vulcan"]:
		# a fresh field: the wreck of the one before lies on the very place
		s.finish()
		open("bare")
		var one=sim.spawn_tank(0,["hornet",gun,0,0],top,top.direction_to(under))
		var far=dummy(under)
		order([one],"attack",null,false,far)
		var shot=[INF,-1.]
		var from=sim.clock
		run(12.,func(): return shot[0]<INF,func(_dt):
			if shot[0]==INF and one.c.dealt>0.:
				shot[0]=sim.clock-from
				shot[1]=map.height_at(one.pos()))
		ok("from above, %s: where there is a line it fires from the top"%gun,shot[0]<8. and shot[1]>3.,"after %.1f s at the height %.1f, %.1f m from the start"%[shot[0],shot[1],one.pos().distance_to(top)])
		away([one,far])
	# the target drives on while it is hunted: the hunter goes on as well and does not take back its word
	s.finish()
	open("bare")
	found=find_cliff()
	var hunter=squad(["smoky"])[0]
	var prey=sim.spawn_tank(1,["hunter","smoky",0,0],under,Vector2.DOWN)
	prey.body.max_hp=100000.
	prey.body.hp=100000.
	prey.c.look=1e9
	var said=[0]
	sim.note.connect(func(_team,_text): said[0]+=1)
	order([hunter],"attack",null,false,prey)
	sim.orders.issue(1,[prey],{"type":"patrol","point":sim.field.settle(under+under.direction_to(Vector2.ZERO)*30.,1.5)})
	# the prey shoots back and may kill it: the order is read while it lives, a tank that has fallen keeps none (brief 333, B2)
	var living=[""]
	run(60.,Callable(),func(_dt): if hunter.alive: living[0]=hunter.order.type)
	ok("a target on the move is hunted and hit",hunter.c.dealt>0. and said[0]==0 and living[0] in ["attack","attack_move"],"dealt %d, order while it lived %s, refusals %d"%[hunter.c.dealt,living[0],said[0]])
	# no road and no line: the order ends and says why, nobody stands there silently
	e=dummy(PIT)
	var last=squad(["smoky","railgun"],EDGE)
	var notes=[]
	var hear=func(team,text): notes.append([team,text])
	sim.note.connect(hear)
	order(last,"attack",null,false,e)
	run(6.)
	sim.note.disconnect(hear)
	ok("no way to it: the order ends and says why",last.all(func(u): return u.idle()) and notes.size()==2 and notes.all(func(q): return q[0]==0 and "не достать" in q[1]),str(notes))
	away(last+[e])

func test_stop():
	var a=tank(0,-15,0)
	order([a],"move",arena+Vector2(18,0))
	run(1.5)
	var from:Vector2=a.pos()
	order([a],"stop")
	run(4.)
	ok("stop: stops at once",a.pos().distance_to(from)<5. and a.m.v.length()<.1,"%.1f m of braking"%a.pos().distance_to(from))
	var post:Vector2=a.anchor
	var e=tank(1,post.x-arena.x+a.body.weapon_range+3.,post.y-arena.y,"railgun","wasp",true)
	sim.drill.start(e,{"type":"hold"})
	a.body.max_hp=100000.
	a.body.hp=100000.
	var far=[0.]
	run(12.,Callable(),func(_dt): far[0]=maxf(far[0],a.pos().distance_to(post)))
	ok("stop: answers back and does not chase far",far[0]<=sim.book.stance.idle_leash+1.5 and e.body.hp<100000.,"went %.1f m, dealt %d"%[far[0],100000-e.body.hp])
	e.body.alive=false
	run(8.)
	ok("stop: returns to the post",a.pos().distance_to(post)<=sim.book.stance.idle_return+.5,"%.1f m off"%a.pos().distance_to(post))

func test_patrol():
	var a=tank(0,-14,0)
	var from:Vector2=a.pos()
	var to=arena+Vector2(14,0)
	order([a],"patrol",to)
	var reach=[INF,INF]
	var t=run(80.,func(): return a.order.get("laps",0)>=2,func(_dt):
		if a.order.laps>=1: 
			reach[0]=minf(reach[0],a.pos().distance_to(from))
			reach[1]=minf(reach[1],a.pos().distance_to(to)))
	ok("patrol: two laps",a.order.type=="patrol" and a.order.laps>=2 and reach[0]<2.5 and reach[1]<2.5,"%.1f s, ends %s"%[t,str(reach)])

func test_bridge():
	var map=world.map
	var from=Vector2(-54,6)
	var to=Vector2(-52,62)
	var path=sim.field.route(from,to)
	ok("the way goes over the bridge",Array(path).any(func(q): return map.bridge_at(q)!=null),"%d nodes"%path.size())
	var group=[]
	var hulls=["wasp","hornet","hunter","viking","dictator","titan","mammoth"]
	for i in 24:
		var p=from+Vector2((i%4-1.5)*4.6,-(i/4)*5.)
		var u=sim.spawn_tank(0,[hulls[i%7],"smoky",3,3],p,Vector2.DOWN)
		if u: group.append(u)
	ok("24 tanks stand on the near bank",group.size()==24 and group.all(func(u): return u.pos().y<30.),str(group.size()))
	order(group,"move",to)
	sim.fleet.jams=0
	sim.fleet.worst=0.
	var t=run(150.,func(): return group.all(func(u): return u.idle()))
	var left=group.filter(func(u): return u.pos().distance_to(to)>24. or u.pos().y<44.)
	ok("24 tanks over the bridge: all arrive",group.all(func(u): return u.idle()) and left.is_empty(),"%.1f s, busy %d, short %s"%[t,group.filter(func(u): return not u.idle()).size(),str(left.map(func(u): return u.pos().snappedf(.1)))])
	ok("nobody stuck longer than 10 s",sim.fleet.jams==0 and sim.fleet.worst<=10.,"jams %d, worst %.1f s"%[sim.fleet.jams,sim.fleet.worst])
	for q in sim.fleet.report.slice(0,3): print("stuck ",q.at," ",q.goal," ",q.why)

func test_death():
	var a=tank(0,0,0)
	var b=tank(0,0,5)
	s.selection.set_units([a,b])
	key("3",true)
	a.body.alive=false
	run(.2)
	ok("the dead leave the selection and the groups",picked()==[b] and s.selection.groups[3]==[b] and not a.alive)
	var winner=[-1]
	sim.over.connect(func(w): winner[0]=w)
	sim.damage_building(sim.bases[1],2999.)
	var before=sim.winner
	sim.damage_building(sim.bases[1],1.)
	ok("headquarters down ends the match",before==-1 and winner[0]==0 and sim.winner==0)
