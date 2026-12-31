extends SceneTree
# Shared by the headless checks of the economy: a match, helpers, PASS / BAD lines.
const World=preload("res://rts/world.gd")
const Session=preload("res://rts/session.gd")
const DT=1./30.
const Economy=preload("res://rts/economy.gd")
var world
var s
var sim
var works
var passed=0
var map_name=OS.get_environment("RTS_MAP") if OS.has_environment("RTS_MAP") else "duel"    # which map the checks run on
var failed=0

# The checks play the whole game, T2 and T3 with it: the ceiling of the wave (rules.json, economy.tier.max) is off for
# them. A check of the ceiling itself, and the series of matches, set Economy.lifted back to 0.
func _init(): Economy.lifted=3

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func stage():
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()

func open(kind:String):
	s=Session.new()
	root.add_child(s)
	s.start(world,kind)
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works

func close():
	s.finish()
	await process_frame
	await process_frame

func run(seconds:float,done:=Callable(),watch:=Callable())->float:
	var t=0.
	while t<seconds:
		sim.step(DT)
		t+=DT
		if watch.is_valid(): watch.call(DT)
		if done.is_valid() and done.call(): break
	return t

func purse(team:=0): return sim.purses[team]
func hq(team:=0): return sim.bases[team]
func of(kind:String,team:=0)->Array: return sim.units_of(team).filter(func(u): return u.kind==kind)
func issue(units:Array,order:Dictionary,queued:=false,team:=0)->Dictionary: return sim.orders.issue(team,units,order,queued)
func rich(team:=0,money:=2000.,elements:=200.):
	purse(team).earn(money)
	purse(team).elements+=elements

# A cell where the building may stand, nearest to the own headquarters (or to `near`), away from the gate of it.
func cell(type:String,team:=0,near=null,skip:=[])->Vector2i:
	var from:Vector2=near if near!=null else hq(team).at
	var best=INF
	var pick=Vector2i(-999,-999)
	var centre=works.build.cell_of(from)
	for x in range(-12,13):
		for y in range(-12,13):
			var c=centre+Vector2i(x,y)
			var d=works.build.centre(c).distance_to(from)
			if d>=best or c in skip: continue
			if works.build.can_build(team,type,c,-1.,false)!="": continue
			best=d
			pick=c
	return pick

# A finished building without a builder.
func put(team:int,type:String,c:Vector2i,yaw:=-1.):
	if yaw<0.: yaw=maxf(0.,works.build.auto_yaw(team,type,c))
	var u=works.raise_building(team,type,works.build.centre(c),yaw,purse(team).price(type))
	u.progress=1.
	u.hp_left=u.full
	u.seen_hp=u.full
	u.body.set_build_progress(1.)
	works.finished_building(u)
	return u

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
func click(at:Vector2,index:=MOUSE_BUTTON_LEFT,shift:=false):
	var m=InputEventMouseMotion.new()
	m.position=at
	m.global_position=at
	send(m)
	for down in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=at
		e.global_position=at
		e.button_index=index
		e.pressed=down
		e.shift_pressed=shift
		send(e)
func screen_of(u)->Vector2: return s.controls.pick.rect(u).get_center()
func screen_at(p:Vector2)->Vector2: return s.cam.project(world.place(p))
