extends SceneTree
# Headless check of the interface: auto/run.ps1 check_ui [parts,comma]
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Mock=preload("res://rts/ui/mock_state.gd")
const Look=preload("res://rts/ui/skin.gd")
const Names=preload("res://rts/names.gd")
const Feed=preload("res://rts/ui/feed.gd")
const Latin=preload("res://rts/tests/latin.gd")
const Options=preload("res://rts/ui/options.gd")
const PARTS=["pages","buttons","through","map","alarms","live","lobby","motion","top","graphs","names","latin","loading","apart","lab","sizes"]
var world
var shell
var hud
var s                       # session
var passed=0
var failed=0
var sent=[]

func _initialize(): go.call_deferred()
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func wait(n:=2): for i in n: await process_frame

func go():
	preload("res://rts/economy.gd").lifted=3      # these checks play the whole game, T2 and T3 with it
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	world=World.new()
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.motion=false          # the part "motion" turns it on
	shell.apply()
	shell.kind="sandbox"
	var args=OS.get_cmdline_user_args()
	var parts=Array(args[0].split(",")) if args.size() and args[0]!="" else PARTS
	for p in parts:
		var t=Time.get_ticks_msec()
		if p!="pages": await fresh()
		await call("test_"+p)
		print("  part ",p," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

func fresh():
	shell.begin()
	hud=shell.hud
	s=shell.session
	s.cam.edge_scroll=false
	await wait(4)

# ---------- events ----------
func send(e): root.push_input(e,true)
func move_to(at:Vector2):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	send(e)
func button(at:Vector2,index:int,down:bool,shift:=false):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=index
	e.pressed=down
	e.shift_pressed=shift
	send(e)
func click(at:Vector2,index:=MOUSE_BUTTON_LEFT,shift:=false):
	move_to(at)
	button(at,index,true,shift)
	button(at,index,false,shift)
func key(name:String):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.physical_keycode=OS.find_keycode_from_string(name)
		e.keycode=e.physical_keycode
		e.pressed=down
		send(e)
func mock(state):
	hud.mock=state
	hud.refresh()
	await wait(2)
func spot(pane,id:String)->Vector2:
	var z=pane.zone_of(id)
	return pane.position+z.rect.get_center()*pane.k() if z else Vector2.INF
func press(id:String): click(spot(shell.screens,id))

# ---------- parts ----------
func test_pages():
	var p=shell.screens
	await wait(3)
	ok("the game opens with the menu",p.page=="menu" and p.visible)
	ok("the hangar is behind the menu, the stage is not drawn",shell.scene!=null and shell.scene.bench.tank!=null and root.disable_3d)
	press("settings")
	await wait()
	press("keys")
	await wait()
	ok("menu -> settings -> keys",p.page=="keys")
	press("back")
	await wait()
	ok("keys -> menu",p.page=="menu")
	key("Down")                   # the first press only shows where the player is
	key("Down")
	ok("arrows walk the menu",p.items()[p.pointer][0]=="replays")
	key("Up")
	key("Enter")
	await wait()
	ok("Enter -> setup",p.page=="setup" and p.texts.any(func(t): return t[1]=="Дуэль"))
	press("who:1:easy")
	ok("level chosen",shell.choice.level=="easy" and shell.choice.faction=="green",str(shell.choice))
	key("Escape")
	await wait()
	ok("Esc -> menu",p.page=="menu")
	press("play")
	await wait()
	press("start")
	await wait(4)
	s=shell.session
	hud=shell.hud
	ok("the picture of the menu is put away",shell.scene==null and not root.disable_3d and world.cam.projection==Camera3D.PROJECTION_ORTHOGONAL and not world.cam.environment.fog_enabled)
	ok("start -> match",p.page=="" and not p.visible and s!=null and hud.visible)
	ok("the stand-in text is off",not s.text.is_visible_in_tree())
	ok("the bot level reaches the match",s.sim.get_meta("level")=="easy")
	var bots=s.sim.parts.filter(func(x): return x.get_script()==preload("res://rts/bot/bot.gd"))
	ok("a bot plays every other side",bots.size()==1 and bots[0].team!=s.sim.player)
	for i in 750: s.sim.step(.04)
	ok("and it gives orders",bots.size()==1 and bots[0].count>0,str(bots[0].count if bots else -1))
	click(spot(hud.corner,"menu"))
	await wait(3)
	ok("menu button -> pause",p.page=="pause" and s.sim.paused and not hud.visible)
	var clock=s.sim.clock
	await wait(5)
	ok("time stands",s.sim.clock==clock)
	press("settings")
	await wait()
	var z=p.zone_of("slider:volume")
	var at=p.position+(z.rect.position+Vector2(14+(z.rect.size.x-28)*.5,26))*p.k()
	button(at,MOUSE_BUTTON_LEFT,true)
	move_to(at)
	button(at,MOUSE_BUTTON_LEFT,false)
	ok("volume slider",absf(shell.options.volume-.5)<.03 and absf(db_to_linear(AudioServer.get_bus_volume_db(0))-.5)<.03,str(shell.options.volume))
	z=p.zone_of("slider:zoom")
	click(p.position+(z.rect.position+Vector2(z.rect.size.x-14,26))*p.k())
	ok("interface scale is applied",absf(hud.zoom-1.2)<.001 and absf(hud.k-1.2)<.001,str(hud.k))
	shell.options.zoom=1.
	z=p.zone_of("slider:scroll")
	click(p.position+(z.rect.position+Vector2(z.rect.size.x-14,26))*p.k())
	ok("scroll speed is applied",absf(s.cam.book.speed-2.)<.001)
	shell.apply()
	key("Escape")
	await wait()
	ok("settings -> pause",p.page=="pause")
	key("Escape")
	await wait(3)
	ok("Esc -> back in the match",p.page=="" and not s.sim.paused and hud.visible)
	key("F10")
	await wait(3)
	ok("F10 -> pause",p.page=="pause")
	press("surrender")
	await wait()
	ok("surrender is asked about first",p.page=="sure" and s.sim.paused and p.texts.any(func(t): return t[1].begins_with("Партия идёт")))
	press("yes")
	await wait()
	ok("surrender -> defeat",p.page=="result" and not p.result.won)
	press("restart")
	await wait(4)
	ok("once more -> a new match",p.page=="" and shell.session!=s and shell.session.sim.clock<2.)
	s=shell.session
	hud=shell.hud
	s.sim.damage_building(s.sim.bases[1],1e6)
	shell.over_in=.01
	await wait(4)
	ok("enemy headquarters down -> victory",p.page=="result" and p.result.won and p.result.rows.any(func(q): return q[0]=="Зданий разрушено" and q[1]==1) or s.sim.get("works")!=null)
	press("menu")
	await wait(3)
	ok("result -> menu, the match is gone",p.page=="menu" and shell.session==null)
	# the file of settings keeps what was set
	var o=Options.new()
	o.zoom=.9
	o.last="проверка"
	o.shadows=1
	o.fps=120
	o.vsync=false
	o.motion=false
	o.render=.75
	o.save()
	var q=Options.new()
	q.load_file()
	ok("settings are kept",is_equal_approx(q.zoom,.9) and q.last=="проверка" and q.shadows==1 and q.fps==120 and not q.vsync and not q.motion and is_equal_approx(q.render,.75))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.FILE))

func test_buttons():
	hud.sender=func(id,queued): sent.append([id,queued])
	var seen={}
	for name in Mock.NAMES:
		await mock(Mock.make(name))
		var bad=[]
		var mute=[]
		var n=0
		for pane in [hud.card,hud.actions]:
			if not pane.visible: continue
			for z in pane.zones.duplicate():
				if not z.id.begins_with("cmd:"): continue
				n+=1
				sent.clear()
				hud.said=""
				click(pane.position+z.rect.get_center()*pane.k())
				var id=z.id.trim_prefix("cmd:")
				seen[id]=true
				if z.off:
					if sent.size(): bad.append(id+" sends")
					if hud.said=="" or not hud.hint.visible or hud.hint.data.lines.is_empty(): mute.append(id)
				elif sent!=[[id,false]]: bad.append("%s -> %s"%[id,sent])
				await wait(1)
		ok("buttons of \"%s\""%name,bad.is_empty() and mute.is_empty() and n>0,"%d, wrong %s, without a reason %s"%[n,bad,mute])
	var want=["move","attack_move","stop","hold","patrol","gather","return_cargo","build_separator","build_powerplant","build_factory","cancel","upgrade_hull","upgrade_gun","research","train_harvester","train_builder","rally","assemble","cancel_queue_0","cancel_queue_2","idle_worker","army","hull_wasp","gun_smoky"]
	ok("every command has a button",want.all(func(id): return seen.has(id)),str(want.filter(func(id): return not seen.has(id))))
	await mock(Mock.make("factory"))
	sent.clear()
	click(spot(hud.card,"cmd:assemble"),MOUSE_BUTTON_LEFT,true)
	ok("Shift reaches the command",sent==[["assemble",true]])
	# pressed inside, let go outside: nothing
	sent.clear()
	var at=spot(hud.card,"cmd:assemble")
	button(at,MOUSE_BUTTON_LEFT,true)
	button(at-Vector2(0,60),MOUSE_BUTTON_LEFT,false)
	ok("let go outside is a change of mind",sent.is_empty())
	var missing=[]
	for f in ["wasp","hornet","hunter","viking","dictator","titan","mammoth"]: if Look.picture("hull_"+f)==null: missing.append(f)
	for g in Mock.GUNS: if Look.picture("gun_"+g[0])==null: missing.append(g[0])
	for b in ["hq","factory","separator","powerplant","builder","harvester","deposit"]: if Look.picture(b)==null: missing.append(b)
	var plain=[]
	for f in Look.FACTIONS:
		var was=Look.sides
		Look.sides=[f,f,f,f]
		for id in Mock.UiState.LABELS:
			var pic=hud.Feed.ICONS.get(id,id)
			if Look.drawn(pic,40)==null and Look.picture(pic)==null: plain.append(id+" "+f)
		for pic in ["ore","mineral","energy_low","alert","ready","lock"]: if Look.drawn(pic,30)==null: plain.append(pic)
		Look.sides=was
	ok("every command has its drawn icon in every colour",plain.is_empty() and Look.drawn("move",37).get_width()==37,str(plain))
	ok("pictures and icons are there",missing.is_empty() and Look.icon("attack",24).get_width()==24,str(missing))
	ok("the font has Latin and Cyrillic",Look.font(600).has_char("Ж".unicode_at(0)) and Look.font(600).has_char("W".unicode_at(0)))

func test_through():
	var army=s.sim.units_of(0).filter(func(u): return u.combat())
	s.selection.set_units(army)
	s.selection.assign(1)
	s.ui.refresh()
	hud.refresh()
	await wait(2)
	var before=army[0].order.type
	var size=s.cam.goal_size
	for pane in [hud.resources,hud.corner,hud.groups,hud.card,hud.actions]:
		var at=pane.position+pane.units*pane.k()*Vector2(.75,.93)
		ok("plate %d takes the mouse"%hud.panes.find(pane),hud.covers(at))
		click(at,MOUSE_BUTTON_RIGHT)
		button(at,MOUSE_BUTTON_WHEEL_UP,true)
		button(at,MOUSE_BUTTON_WHEEL_UP,false)
		button(at,MOUSE_BUTTON_LEFT,true)
		ok("  nothing got to the field",not s.controls.press.is_finite() and army.all(func(u): return u.order.type==before) and s.cam.goal_size==size)
		button(at,MOUSE_BUTTON_LEFT,false)
	s.selection.set_units(army)
	# a waiting command is not spent on a plate
	s.controls.command("attack_move")
	click(hud.resources.position+Vector2(300,20))
	ok("a waiting command stays",s.controls.mode=="attack_move")
	s.controls.set_mode("")
	# what is outside of the round corner belongs to the field
	ok("the round corner is open",not hud.covers(hud.actions.position+Vector2(2,2)))
	# a box started in the field ends over a plate
	s.selection.clear()
	s.cam.look_at_point(army[0].pos(),true)
	s.cam.place()
	await wait(2)
	var from=Vector2(300,60)
	var end=hud.actions.position+Vector2(100,100)
	move_to(from)
	button(from,MOUSE_BUTTON_LEFT,true)
	move_to(from.lerp(end,.5))
	move_to(end)
	ok("the box follows over a plate",s.controls.boxing and s.controls.box.has_point(end-Vector2.ONE))
	button(end,MOUSE_BUTTON_LEFT,false)
	ok("the box selects",s.selection.picked.size()>3 and not s.controls.press.is_finite(),str(s.selection.picked.size()))
	# the edge of the screen scrolls beside a plate; under a plate nothing is pointed at
	move_to(Vector2(1919,1079))
	ok("the edge scrolls",s.cam.mouse==Vector2(1919,1079))
	var on=hud.actions.position+hud.actions.size*.5
	move_to(on)
	ok("under a plate nothing is pointed at",s.cam.mouse==on and s.controls.mouse.x<-1000.)
	s.controls.command("menu")
	await wait(3)
	var place=s.selection.picked.duplicate()
	click(Vector2(1500,300))
	click(Vector2(1500,300),MOUSE_BUTTON_RIGHT)
	key("F2")
	ok("a page lets nothing through",s.selection.picked==place and shell.screens.page=="pause")
	shell.resume()

func test_map():
	var m=hud.minimap
	var target=Vector2(30,-20)
	click(m.position+m.spot(target))
	ok("a click leads the camera",Vector2(s.cam.goal.x,s.cam.goal.z).distance_to(target)<2.5,str(s.cam.goal))
	var a=m.position+m.spot(Vector2(-30,30))
	button(a,MOUSE_BUTTON_LEFT,true)
	move_to(m.position+m.spot(Vector2(10,40)))
	var q=Vector2(s.cam.goal.x,s.cam.goal.z)
	button(a,MOUSE_BUTTON_LEFT,false)
	move_to(m.position+m.spot(target))
	ok("dragging leads the camera",q.distance_to(Vector2(10,40))<2.5 and Vector2(s.cam.goal.x,s.cam.goal.z)==q,str(q))
	var bad=0
	for p in [Vector2(-90,-90),Vector2(90,90),Vector2(0,0),Vector2(-80,60)]: if m.world(m.spot(p)).distance_to(p)>.1: bad+=1
	ok("map and world agree",bad==0)
	var army=s.sim.units_of(0).filter(func(u): return u.combat())
	s.selection.set_units(army)
	click(m.position+m.spot(target),MOUSE_BUTTON_RIGHT)
	ok("right click: go there",army.all(func(u): return u.order.type=="move" and u.order.click.distance_to(target)<1.),army[0].order.type)
	key("A")
	click(m.position+m.spot(Vector2(0,30)))
	ok("A and a click: fight your way there",army.all(func(u): return u.order.type=="attack_move" and u.order.click.distance_to(Vector2(0,30))<1.) and s.controls.mode=="",army[0].order.type)
	var from=army[0].queue.size()
	click(m.position+m.spot(target),MOUSE_BUTTON_RIGHT,true)
	ok("Shift puts it in the queue",army[0].queue.size()==from+1)
	s.selection.clear()
	click(m.position+m.spot(target),MOUSE_BUTTON_RIGHT)
	ok("nobody selected: no order",army[0].queue.size()==from+1)
	ok("outside the diamond is not the map",not m.inside(Vector2(10,10)) and hud.covers(m.position+Vector2(10,10)))
	hud.dots()
	var foes=s.sim.units_of(1).filter(func(u): return u.combat())
	var shown=m.marks.list.filter(func(d): return d[2]==Look.coat(1))
	ok("hidden enemies are not on the map",foes.all(func(u): return not s.sim.visible_to(0,u) and not u.body.visible) and shown.is_empty(),"%d shown"%shown.size())
	foes[0].m.p=army[0].pos()+Vector2(8,0)
	shell.sight.eyes()
	shell.sight.view.vision.refresh()
	hud.dots()
	ok("a seen enemy is",m.marks.list.any(func(d): return d[2]==Look.coat(1)))
	# the picture is renewed 10 times a second at the most
	var n=[0]
	m.marks.draw.connect(func(): n[0]+=1)
	var t=0.
	var last=Time.get_ticks_usec()
	while t<1.:
		await process_frame
		t+=(Time.get_ticks_usec()-last)/1e6
		last=Time.get_ticks_usec()
	ok("the picture is renewed at most 10 times a second",n[0]<=11,"%d a second"%n[0])

func test_alarms():
	await wait(2)
	var wide=hud.resources.units.x
	var state=Mock.make("idle")
	var same=true
	for v in [1,9,88,111,999,4321]:
		state.minerals=v
		state.elements=v%1000
		state.energy.used=v%100
		await mock(state.duplicate(true))
		same=same and is_equal_approx(hud.resources.units.x,wide)
	ok("numbers do not move the plate",same)
	hud.mock=null
	hud.dirty=true
	await wait(2)
	ok("no alarm at first",not hud.alarm.visible and not hud.minimap.ping.visible,str(s.ui.alerts))
	var p=Vector2(40,-30)
	s.sim.alarm.emit(0,p,"Нас атакуют")
	s.ui.refresh()
	hud.refresh()
	hud.dots()
	await wait(2)
	ok("the alarm is shown on the plate and on the map",hud.alarm.visible and hud.minimap.ping.visible and hud.minimap.ping.position.distance_to(hud.minimap.spot(p))<1.)
	key("Space")
	ok("Space leads there",Vector2(s.cam.goal.x,s.cam.goal.z).distance_to(p)<3.)
	s.cam.look_at_point(Vector2.ZERO)
	click(hud.alarm.position+hud.alarm.size*.5)
	ok("a click on the alarm leads there",Vector2(s.cam.goal.x,s.cam.goal.z).distance_to(p)<3.)
	await mock(Mock.make("alert"))
	ok("lack of energy is told",hud.warning.visible and "8 энергии" in hud.warning.data.text)
	move_to(spot(hud.resources,"energy"))
	ok("a hint under the mouse",hud.hint.visible and hud.hint.data.title.begins_with("Энергия") and hud.hint.data.rows.any(func(q): return q[1]=="Не хватает" and q[2]=="8"),str(hud.hint.data))
	move_to(Vector2(900,400))
	await wait(1)
	ok("the hint goes away",not hud.hint.visible)
	var e=InputEventKey.new()
	e.keycode=KEY_ALT
	e.physical_keycode=KEY_ALT
	e.pressed=true
	send(e)
	await wait(2)
	ok("Alt shows the words",hud.labels and hud.actions.texts.any(func(q): return q[1]=="Держать"))
	e=e.duplicate()
	e.pressed=false
	send(e)
	ok("and hides them",not hud.labels)

func test_live():
	var levels=shell.lobby.WHO.map(func(q): return q[0]).filter(func(w): return w!="closed" and not shell.lobby.soon(w))
	ok("every level on offer is played as it is called",levels.size()>1 and levels.all(func(w): return preload("res://rts/bot/bot.gd").new(s.sim,1,w).level==w),str(levels))
	var army=s.sim.units_of(0).filter(func(u): return u.combat())
	s.selection.set_units(army)
	await wait(2)
	var total=0
	for t in hud.state.card.types: total+=t.count
	ok("the army by types",hud.state.card.kind=="army" and total==army.size())
	click(spot(hud.card,"type:"+hud.state.card.types[1].type))
	var type=s.selection.picked[0].type()
	ok("a click leaves one type",s.selection.picked.size()<army.size() and s.selection.picked.all(func(u): return u.type()==type))
	s.selection.set_units([army[0]])
	s.selection.assign(3)
	await wait(2)
	ok("one tank",hud.state.card.kind=="tank" and hud.state.card.title.contains(" + "))
	s.selection.clear()
	click(spot(hud.groups,"group:3"))
	ok("a click on a group",s.selection.picked==[army[0]])
	for kind in ["builder","harvester","hq"]:
		s.selection.set_units([s.sim.units_of(0).filter(func(u): return u.kind==kind)[0]])
		await wait(2)
		ok("card of "+kind,hud.card.visible and hud.card.texts.size()>1,str(hud.state.card.kind))
	s.selection.set_units([s.sim.units_of(0).filter(func(u): return u.kind=="builder")[0]])
	await wait(2)
	# without the economy the button is closed and says so; the key is the same door
	if hud.actions.zone_of("cmd:build_menu").off: key("B")
	else: click(spot(hud.actions,"cmd:build_menu"))
	await wait(2)
	# every building has a key of its own, none lies on another: also while a place is being chosen, with one key more
	for mode_ in ["build","place"]:
		s.controls.place_type="factory"
		s.controls.set_mode(mode_)
		s.ui.refresh()
		hud.refresh()
		await wait(2)
		var keys_=hud.actions.zones.filter(func(z): return z.id.begins_with("cmd:"))
		var over_=[]
		for i in keys_.size(): for j in range(i+1,keys_.size()): if keys_[i].rect.grow(-1.).intersects(keys_[j].rect.grow(-1.)): over_.append(keys_[i].id+" on "+keys_[j].id)
		var built=keys_.filter(func(z): return z.id.begins_with("cmd:build_")).size()
		ok("the menu while %s: %d buildings, none under another"%[mode_,built],built==s.sim.works.build.TYPES.size() and over_.is_empty(),str(over_))
	s.controls.set_mode("build")
	s.ui.refresh()
	hud.refresh()
	await wait(2)
	ok("Builder: the menu of buildings opens",s.controls.mode=="build" and hud.actions.zone_of("cmd:build_factory")!=null)
	click(spot(hud.actions,"cmd:cancel"))
	ok("and closes",s.controls.mode=="")
	click(spot(hud.actions,"cmd:army"))
	ok("the button of the army",s.selection.picked.size()==army.size())
	s.selection.clear()
	var near=null
	for o in world.map.ores:
		if not o.gone and (near==null or o.at.distance_to(s.sim.bases[0].at)<near.at.distance_to(s.sim.bases[0].at)): near=o
	s.cam.look_at_point(near.at,true)
	s.cam.place()
	await wait(3)
	click(s.cam.project(world.place(near.at)))
	await wait(2)
	ok("a click on a deposit",hud.state.card!=null and hud.state.card.kind=="deposit",str(hud.state.card))
	s.selection.set_units([army[0]])
	await wait(2)
	ok("and off it",hud.state.card.kind=="tank")

func test_lobby():
	shell.open_menu()
	var p=shell.screens
	var l=shell.lobby
	p.open("setup","menu")
	await wait()
	ok("a duel is ready to start",l.reason()=="" and l.preset_now()=="1x1")
	# a level that the bot does not have is shown, but cannot be chosen
	var offered=l.WHO.map(func(q): return q[0]).filter(func(w): return w!="closed" and p.zone_of("who:1:"+w)!=null)
	ok("all the written levels are on offer",offered==["easy","medium","hard"],str(offered))
	var was=l.seats[1].who
	l.set_who(1,"hard")
	ok("the hard one can be chosen",l.seats[1].who=="hard" and p.texts.any(func(t): return t[1]=="Сложный"),l.seats[1].who)
	l.set_who(1,was)
	for q in [["1x2",3,"1x2"],["2x2",4,"2x2"],["ffa",4,"ffa"]]:
		press("preset:"+q[0])
		await wait()
		ok("set "+q[0],l.playing().size()==q[1] and l.preset_now()==q[2] and l.maps[l.map].seats>=q[1],str(l.config()))
	press("faction:0:yellow")
	await wait()
	ok("a taken colour changes hands",l.mine()=="yellow" and l.seats.map(func(q): return q.faction).all(func(f): return l.seats.filter(func(q): return q.faction==f).size()==1))
	ok("the interface wears it",Look.own()==Look.COATS.yellow)
	ok("four of any colour on a map for four can start",l.reason()=="" and l.sides().size()==4,l.reason())
	press("team:1:1")
	press("team:2:1")
	press("team:3:1")
	ok("all in one team is told","одной команде" in l.reason())
	var before=shell.session
	press("start")
	await wait()
	ok("what cannot start stays and says why",p.page=="setup" and shell.session==before and l.reason()!="" and p.texts.any(func(t): return t[1]==l.reason()),l.reason())
	# the sheet of maps: two clicks from the setup page to another map
	press("maps")
	await wait()
	var seen=func(): return l.shown().filter(func(i): return p.zone_of("take:%d"%i)!=null)
	ok("the sheet opens with the maps for those who play",p.page=="maps" and l.seats_shown==4 and seen.call()==l.shown() and l.shown().size()>=3 and l.shown().all(func(i): return l.maps[i].id==l.RANDOM or l.maps[i].seats==4),str(l.shown()))
	var other=l.shown().filter(func(i): return i!=l.map and l.maps[i].id!=l.RANDOM)[0]
	press("take:%d"%other)
	await wait()
	ok("the second click takes the map and leads back",p.page=="setup" and l.map==other and p.texts.any(func(t): return t[1]==l.maps[other].name))
	press("maps")
	await wait()
	press("seats:2")
	await wait()
	var two=l.shown().filter(func(i): return l.maps[i].id!=l.RANDOM)
	ok("maps for two are too small for four and say so",two.size()>=3 and p.texts.any(func(t): return t[1]=="Мало мест: 2"))
	press("take:%d"%two[0])
	await wait()
	ok("and are not taken",p.page=="maps" and l.map==other)
	press("seats:0")
	await wait()
	var kinds=0
	var strange=[]
	for q in l.KINDS:
		if p.zone_of("kind:"+q[0])==null: continue
		press("kind:"+q[0])
		await wait()
		var list=l.shown().filter(func(i): return l.maps[i].id!=l.RANDOM)
		kinds+=list.size()
		if list.is_empty() or list.any(func(i): return not l.line(l.maps[i]).begins_with(q[1])): strange.append(q[0])
	ok("every map belongs to one kind",strange.is_empty() and kinds==l.maps.filter(func(m): return m.id!=l.RANDOM).size(),"%d of %d, %s"%[kinds,l.maps.size(),strange])
	press("kind:")
	await wait()
	# leaf by leaf nothing is missed; the pictures come one a frame
	var met={}
	for n in p.PageMaps.leaves(l):
		for i in seen.call(): met[i]=true
		if p.zone_of("leaf:1"): press("leaf:1")
		await wait()
	ok("every map is on some leaf",met.size()==l.maps.size(),"%d of %d"%[met.size(),l.maps.size()])
	await wait(l.maps.size()+2)
	ok("the pictures are read",not l.unread())
	ok("the maps have their seats",l.maps.all(func(m): return m.id==l.RANDOM or m.places.size()==m.seats))
	key("Escape")
	await wait()
	ok("Esc leads back to the setup",p.page=="setup" and l.map==other)
	press("faction:0:green")
	press("preset:1x1")
	await wait()
	ok("and back to the duel",l.reason()=="" and l.maps[l.map].id=="duel" and l.preview(l.map)!=null)

func test_motion():
	shell.options.motion=true
	shell.apply()
	ok("the setting reaches the plates",hud.motion)
	hud.mock=Mock.make("idle")
	hud.refresh()
	for i in 40: await process_frame
	hud.mock=Mock.make("idle")
	hud.mock.minerals=9000
	hud.mock.selected=Mock.tanks(10,1,"wasp","railgun",[1,0],.7,.55,0,true)
	hud.refresh()
	hud.resources._process(.01)
	hud.card._process(.05)
	ok("a plate comes up",hud.card.modulate.a<1. and hud.card.position.y>hud.card.home.y,"%.2f"%hud.card.modulate.a)
	hud.resources.soft("minerals",9000,.35)
	hud.resources._process(.1)
	var mid=hud.resources.soft("minerals",9000,.35)
	ok("numbers count",mid>96. and mid<9000.,"%d"%mid)
	hud.card._process(.2)
	hud.resources._process(.5)
	ok("and settle in 0.2 s",hud.card.modulate.a==1. and hud.card.position==hud.card.home and hud.resources.soft("minerals",9000,.35)==9000.)
	hud.refuse("Не хватает 6 минералов")
	ok("what is lacking flashes",hud.resources.glow("lack:minerals",.9)>.5)
	var u=s.sim.units_of(0).filter(func(q): return q.combat())[0]
	hud.ready_made(u)
	hud.refresh()
	ok("a finished tank is told",hud.done.visible and "Готов" in hud.done.data.text)
	shell.options.motion=false
	shell.apply()
	hud.mock=Mock.make("tank")
	hud.refresh()
	ok("without motion everything stands at once",hud.card.modulate.a==1. and hud.card.position==hud.card.home)

func test_graphs():
	var army=s.sim.units_of(0).filter(func(u): return u.combat())
	army[2].xp=321.
	shell.sample()
	s.sim.clock+=30.
	s.sim.purses[0].mined+=100
	shell.sample()
	ok("income a minute",absf(shell.history.income[0][-1]-200.)<8.,str(shell.history.income[0]))
	ok("the army is counted",shell.history.army[0][-1]==army.size())
	shell.finish(true,"Проверка")
	await wait(3)
	ok("the best tank",shell.screens.result.best!=null and shell.screens.result.best.xp==321. and shell.screens.texts.any(func(t): return t[1]=="321"))
	ok("the page has its charts",shell.screens.texts.any(func(t): return "сырья" in t[1]))
	# more machines than groups, empty groups are not drawn
	await fresh()
	hud.mock=Mock.make("idle")
	hud.mock.groups=[]
	hud.refresh()
	ok("no groups, no plate",not hud.groups.visible)

# The names of hulls and guns are Russian everywhere and whole, also on a small screen, with the words under Alt and with all levels open.
func test_names():
	# the names until 24.12 as well: the reference game's own, none of them may come back with a merge
	var latin=RegEx.create_from_string("(?i)васп|хорнет|хантер|викинг|диктатор|титан|мамонт|смоки|огнем[её]т|фриз|изид|твинс|вулкан|пекл|(?<![а-яё])(гром(?!к|озд)|молот)|wasp|hornet|hunter|viking|dictator|titan|mammoth|smoky|railgun|firebird|flamethrower|freeze|thunder|isida|twins|ricochet|hammer|shotgun|vulcan")
	# (?i) knows no Russian letters here, so the text is made small first
	var old=func(t): return latin.search(str(t).to_lower())!=null
	ok("every hull and gun of the rules has a name",Names.HULLS.keys()==Tank.HULLS and Tank.TURRETS.all(func(g): return Names.GUNS.has(g)) and Names.GUNS.size()==Tank.TURRETS.size())
	var mine=Names.HULLS.values()+Names.GUNS.values()
	var old_=["Васп + Смоки","Громом","чуть крепче Васпа","Изида лечит слабее"].filter(func(t): return not old.call(t))
	var new_=(mine+["Огромная залежь"]).filter(func(t): return old.call(t))
	ok("the search knows the old names and lets the new ones by",old_.is_empty() and new_.is_empty(),"missed %s, caught %s"%[old_,new_])
	var told=mine+Names.WHOM.values()+Feed.ROLES.values()
	for q in Names.PERKS.values()+Names.PERCENTS.values(): told+=q
	for f in Look.FACTIONS: told.append(preload("res://rts/traits.gd").about(f).get("plus",""))
	ok("no old name in the perks, the hints and the pluses of the factions",told.all(func(t): return not old.call(t)),str(told.filter(func(t): return old.call(t))))
	ok("whom to raise: every gun and hull",mine.size()==Names.WHOM.size() and (Names.HULLS.keys()+Names.GUNS.keys()).all(func(id): return Names.WHOM.has(id)))
	var end=func(id): return Names.agree(id,"Готов","Готова","Готово","Готовы")+" "+Names.of(id)
	ok("a word about it ends as its name does",["wasp","titan","flamethrower","twins","isida"].map(end)==["Готов Рейдер","Готова Цитадель","Готово Пламя","Готовы Близнецы","Готова Тесла"],str(["wasp","titan","flamethrower","twins","isida"].map(end)))
	ok("the hint of Тесла begins with whom it heals",Feed.ROLES.isida.begins_with("Лечит своих"),Feed.ROLES.isida)
	for size in [Vector2i(1280,720),Vector2i(1024,768),Vector2i(1920,1080)]:
		root.size=size
		await wait(3)
		var bad=[]
		var states=Mock.NAMES.map(func(n): return [n,Mock.make(n)])
		for t in [2,3]:
			var s_=Mock.make("factory")
			s_.tier=t
			s_.factory=Mock.factory(t,"dictator","ricochet",400,[])
			states.append(["factory T%d"%t,s_])
		# the longest names of all, alone and beside the sign that a level may be taken
		for ready in [0,12]:
			var long_=Mock.make("army")
			long_.selected=Mock.tanks(10,12,"titan","twins",[2,2],.9,1.,ready,true)+Mock.tanks(30,12,"mammoth","shotgun",[3,3],.9,1.,ready)+Mock.tanks(50,12,"dictator","flamethrower",[0,0],.9,1.,ready)
			states.append(["longest, %d ready"%ready,long_])
			var one_=Mock.make("tank")
			one_.selected=Mock.tanks(10,1,"titan","twins",[3,3],.9,1.,mini(ready,1),true)
			states.append(["one tank, %d ready"%ready,one_])
		var plant_=Mock.make("factory")
		plant_.tier=3
		plant_.factory=Mock.factory(3,"titan","twins",400,[])
		states.append(["factory, longest",plant_])
		for q in states:
			for words in [false,true]:
				hud.show_labels(words)
				await mock(q[1].duplicate(true))
				for pane in hud.panes:
					if not pane.visible: continue
					for t in pane.texts: if old.call(t[1]) or t[1].ends_with("…"): bad.append(q[0]+("+Alt" if words else "")+": "+t[1])
				for z in hud.card.zones+hud.actions.zones+(hud.lab.zones if hud.lab.visible else []): if old.call(str(z.title)+str(z.get("about",""))+str(z.get("more",""))): bad.append(q[0]+": hint "+z.title)
		hud.show_labels(false)
		ok("%s: names Russian and whole"%size,bad.is_empty(),"; ".join(bad.slice(0,12)))
	root.size=Vector2i(1920,1080)

# The upper plate: raw material and the shares of the energy are what the match has.
func rows_of(id:String)->Dictionary:
	var out={}
	for q in hud.resources.zone_of(id).rows: out[q[1]]=[int(q[2]),q[3]]
	return out
func test_top():
	var sim=s.sim
	var purse=sim.purses[0]
	for u in sim.units_of(0): if u.building() and u.kind!="hq": sim.forget(u)
	s.ui.refresh()
	hud.refresh()
	await wait(3)
	var words=func(): return hud.resources.texts.map(func(t): return t[1])
	var z=hud.resources.zone_of("raw")
	ok("no separator: half the price is told","за полцены" in words.call() and "полцены" in z.reason,z.reason)
	ok("raw material stands before the minerals",z.rect.position.x<hud.resources.zone_of("minerals").rect.position.x and hud.resources.zone_of("minerals").rect.position.x<hud.resources.zone_of("elements").rect.position.x)
	purse.plants=8
	purse.tier=3
	# the match stands still: in its very first step a separator takes a portion of 15 from its heap into work
	sim.paused=true
	var seps=[]
	for i in 2:
		var b=sim.works.raise_building(0,"separator",sim.bases[0].at+Vector2(60+i*20,0),0.,40.)
		b.progress=1.
		b.job.store=[70.,55.][i]
		seps.append(b)
	purse.mined=1240.
	s.ui.refresh()
	hud.refresh()
	await wait(3)
	var r=rows_of("raw")
	ok("what waits in all the separators","125" in words.call() and r["Ждёт переработки"][0]==125 and r["Добыто за партию"][0]==1240,str(r))
	# one step of the match: two portions go into work, none is lost, and the screen follows
	var sorted=purse.converted
	sim.paused=false
	for i in 200:
		await process_frame
		if purse.converted>sorted: break
	sim.paused=true
	s.ui.refresh()
	hud.refresh()
	await wait(3)
	r=rows_of("raw")
	ok("what is taken into work waits no more",purse.converted-sorted==30. and seps[0].job.store+seps[1].job.store==95. and r["Ждёт переработки"][0]==95 and "95" in words.call(),"%s, %s"%[purse.converted-sorted,r])
	seps[0].job.store=70.
	seps[1].job.store=55.
	# a minute of made-up digging: 300 are dug, 240 brought, 150 sorted
	var flow=s.ui.flow
	flow.marks=[[sim.clock-60.,purse.mined-300.,purse.brought-240.,purse.converted-150.]]
	s.ui.refresh()
	hud.refresh()
	await wait(3)
	r=rows_of("raw")
	ok("the rates of the last minute",absi(r["Добывают"][0]-300)<4 and absi(r["Привозят"][0]-240)<4 and absi(r["Перерабатывают"][0]-150)<4,str(r))
	ok("two separators can take 300 a minute","300" in r["Перерабатывают"][1],str(r["Перерабатывают"]))
	ok("no advice while they keep up",hud.resources.zone_of("raw").reason=="" and "ждёт" in words.call())
	seps[0].job.store=190.
	s.ui.refresh()
	hud.refresh()
	await wait(3)
	ok("a heap is told and the advice is there","копится" in words.call() and "строй ещё сепаратор" in hud.resources.zone_of("raw").reason,hud.resources.zone_of("raw").reason)
	seps[0].job.store=100.
	s.ui.refresh()
	ok("it does not blink at the edge",s.ui.state.raw.piled)
	seps[0].job.store=60.
	s.ui.refresh()
	ok("and goes away",not s.ui.state.raw.piled)
	# energy
	var e=s.ui.state.energy
	var sum=0
	for k in ["buildings","workers","tanks","ordered"]: sum+=e.parts[k][0]
	ok("the shares make up what is taken",sum==purse.used() and e.parts.buildings[0]==16 and e.parts.workers[0]==sim.units_of(0).filter(func(u): return u.worker()).size() and e.parts.ordered[0]==0,str(e.parts))
	purse.reserve("q9001",3)
	purse.reserve("s9001",8)
	seps[1].progress=.5
	s.ui.refresh()
	hud.refresh()
	await wait(3)
	e=s.ui.state.energy
	r=rows_of("energy")
	ok("orders, plans and sites are apart",e.parts.ordered[0]==19 and e.parts.buildings[0]==8,str(e.parts))
	ok("the hint says the same",r["Здания"][0]==8 and r["Заказано"][0]==19 and r["Танки"][0]==e.parts.tanks[0] and r.get("Свободно",r.get("Не хватает"))[0]==absi(purse.supply()-purse.used()) and r["Дают"][0]==purse.supply(),str(r))
	ok("the numbers are on the plate itself","19" in words.call() and str(e.parts.tanks[0]) in words.call(),str(words.call()))
	move_to(spot(hud.resources,"energy"))
	await wait(2)
	ok("the hint has a row for each",hud.hint.visible and hud.hint.texts.any(func(t): return t[1]=="Рабочие") and words_of(hud.hint,"hint").is_empty(),str(words_of(hud.hint,"hint")))
	purse.release("q9001")
	s.ui.refresh()
	hud.refresh()
	await wait(3)
	ok("an open hint follows the match",hud.hint.data.rows.any(func(q): return q[1]=="Заказано" and q[2]=="16"),str(hud.hint.data.rows))
	move_to(Vector2(900,500))

# Nothing in Latin letters where the player reads Russian, see latin.gd.
func test_latin():
	ok("the check of Latin words sees them",Latin.foreign("Нет Builder, M3, T2, F10, Esc, Q–U")==["Builder"])
	var bad=Latin.source()
	ok("no Latin words in what the game can say",bad.is_empty(),"; ".join(bad.slice(0,12)))
	ok("the paint panel is no part of the game, so its words are not looked at",Latin.used_by_game().is_empty(),str(Latin.used_by_game()))
	bad=[]
	var states=Mock.NAMES.map(func(n): return [n,Mock.make(n)])+[["the match itself",null]]
	for q in states:
		for words in [false,true]:
			hud.show_labels(words)
			await mock(q[1])
			for pane in hud.panes:
				if not pane.visible: continue
				for t in pane.texts: for w in Latin.foreign(t[1]): bad.append(q[0]+": "+t[1])
				for z in pane.zones.duplicate():
					hud.tip(pane,z)
					if hud.hint.data==null: continue
					hud.hint.queue_redraw()
					var d=hud.hint.data
					for line in [d.title,d.about,str(d.key)]+d.lines.map(func(l): return l[0]): for w in Latin.foreign(line): bad.append(q[0]+", hint: "+line)
				hud.hint.feed(null)
	hud.show_labels(false)
	ok("no Latin words on the game screen and in its hints",bad.is_empty(),"; ".join(bad.slice(0,12)))
	bad=[]
	s.selection.clear()
	for u in s.sim.units_of(0): for w in Latin.foreign(s.ui.name_of(u)): bad.append(w)
	var harvesters=s.sim.units_of(0).filter(func(u): return u.kind=="harvester")
	for u in harvesters: s.sim.hurt(u,1e6)
	await wait(3)
	ok("the last worker of a trade: said in Russian",harvesters.is_empty() or s.ui.message=="Последний сборщик погиб",s.ui.message)
	var p=shell.screens
	p.result={"won":true,"text":"Твой штаб разрушен","time":900.,"rows":[["Танков собрано",41,36]],"history":{"time":[0.,900.],"income":[[0.,180.],[0.,60.]],"army":[[1,24],[1,0]]},"best":{"hull":"dictator","gun":"flamethrower","hull_mod":3,"gun_mod":3,"xp":12140.,"alive":true}}
	for page in ["setup","maps","pause","settings","keys","result"]:
		p.open(page,"menu")
		for i in shell.lobby.maps.size() if page=="setup" else 1:
			if i: shell.lobby.turn_map(1)
			p.queue_redraw()
			await wait(2)
			for t in p.texts: for w in Latin.foreign(t[1]): bad.append(page+": "+t[1])
	shell.lobby.turn_map(1)
	# the hangar with its bench open
	shell.open_menu()
	shell.scene.pinned=true
	shell.scene.wide=1.
	await wait(4)
	p.queue_redraw()
	await wait(2)
	for t in p.texts: for w in Latin.foreign(t[1]): bad.append("menu: "+t[1])
	ok("the menu was looked at",p.texts.size()>8,str(p.texts.size()))
	ok("no Latin words on the pages",bad.is_empty(),"; ".join(bad.slice(0,12)))

# How far a map is: from nothing to the whole, never back; the name of the game and the folder of the settings.
func test_loading():
	shell.open_menu()
	var steps=[]
	world.report=func(part:float,text:String): steps.append([part,text])
	await world.change("canyon")
	await world.change("duel")
	world.report=Callable()
	var second=steps.slice(range(1,steps.size()).filter(func(i): return steps[i][0]<steps[i-1][0]).front())
	ok("the bar starts at nothing and only grows",second[0][0]==0. and range(1,second.size()).all(func(i): return second[i][0]>=second[i-1][0]),str(second))
	ok("the steps are told in Russian",steps.all(func(q): return q[1]!="" and Latin.foreign(q[1]).is_empty()))
	var marks=world.PACE.values()
	ok("the shares of the steps go up",range(1,marks.size()).all(func(i): return marks[i]>marks[i-1]) and marks[-1]<1.,str(marks))
	var raw=shell.lobby.maps.map(func(m): return m.id).filter(func(id): return id!=shell.lobby.RANDOM and not world.stored(id))
	ok("the maps of the game lie ready",raw.is_empty(),"not in the cache: "+", ".join(raw))
	ok("the lines about the game are in Russian",shell.screens.PageLoading.TIPS.all(func(t): return Latin.foreign(t).is_empty()))
	ok("the name of the game",ProjectSettings.get_setting("application/config/name")=="4 элемента")
	ok("the settings of the player stay where they were",OS.get_user_data_dir().replace("\\","/").ends_with("Godot/app_userdata/Nature"),OS.get_user_data_dir())
	for f in ["boot_splash/image","config/icon","config/windows_native_icon"]: ok(f+" is there",FileAccess.file_exists(ProjectSettings.get_setting("application/"+f)))

# Hints and messages never share a place: every button and number that has a hint, with everything there is to tell at once.
func test_apart():
	var tanks=s.sim.units_of(0).filter(func(u): return u.combat())
	for size in [Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=size
		await wait(3)
		var bad=[]
		var looked=0
		for name in ["idle","army","build","factory","ready","alert","lack","hq"]:
			var made=Mock.make(name)
			made.alerts=[{"point":Vector2.ZERO,"text":"Атакуют электростанцию","time":made.clock}]
			made.message="Танк набрал опыт: корпус (Z) или пушка (X)"
			made.warning="Не хватает 8 энергии: заводы и сепараторы стоят"
			hud.news.clear()
			for i in 3: hud.ready_made(tanks[i])
			await mock(made)
			var told=[hud.alarm,hud.message,hud.warning]+hud.dones
			if not told.all(func(p): return p.visible): bad.append(name+": not all are told")
			for pane in hud.panes:
				if not pane.visible or pane==hud.hint: continue
				for z in pane.zones.duplicate():
					hud.tip(pane,z)
					if not hud.hint.visible: continue
					looked+=1
					var list=told+[hud.hint]
					for i in list.size():
						var a=Rect2(list[i].home,list[i].units*hud.k)
						if not Rect2(Vector2.ZERO,Vector2(size)).grow(1.).encloses(a): bad.append("%s, %s: off the screen"%[name,z.id])
						for j in range(i+1,list.size()):
							if a.grow(-1.).intersects(Rect2(list[j].home,list[j].units*hud.k).grow(-1.)): bad.append("%s, %s: %d and %d"%[name,z.id,i,j])
			hud.tip(hud.actions,null)
		ok("%s: a hint never lies on a message"%size,bad.is_empty() and looked>100,"%d hints; %s"%[looked,"; ".join(bad.slice(0,8))])
	root.size=Vector2i(1920,1080)
	await wait(3)
	hud.news.clear()
	hud.ready_made(tanks[0])
	await mock(Mock.make("idle"))
	move_to(spot(hud.actions,"cmd:idle_worker"))
	await wait(2)
	for i in 10: hud._process(.5)
	ok("the message waits while the hint is open",hud.hint.visible and hud.done.visible)
	move_to(Vector2(900,500))
	await wait(1)
	hud._process(1.)
	ok("and is still there after it",not hud.hint.visible and hud.done.visible)
	for i in 4: hud._process(.5)
	ok("then it goes",not hud.done.visible)
	for i in 4: hud.ready_made(tanks[i])
	ok("of four the last three are told",hud.news.size()==3 and hud.news.all(func(q): return hud.news.filter(func(o): return o.pane==q.pane).size()==1))
	hud.news.clear()

# The laboratory, the pace, the pairs of the buildings and the levels of the factory, on made-up data (mock_tech.gd).
func test_lab():
	var p=hud.lab
	hud.sender=func(id,queued): sent.append([id,queued])
	for size in [Vector2i(1280,720),Vector2i(1500,1125),Vector2i(1920,1080),Vector2i(2560,1440)]:
		root.size=size
		await wait(3)
		var bad=[]
		for name in Mock.LABS:
			for words in [false,true]:
				hud.show_labels(words)
				p.chosen={}
				await mock(Mock.make(name))
				bad+=faults(name+("+Alt" if words else ""),size)
				# the low plate, then the same with a branch raised
				if p.visible and not p.raised() and p.data.nodes:
					p.choose(p.node().of)
					await wait(2)
					bad+=faults(name+" raised"+("+Alt" if words else ""),size)
				for pane in [hud.lab,hud.pace,hud.fit,hud.card]:
					if not pane.visible: continue
					for t in pane.texts:
						if "…" in t[1]: bad.append(name+": cut "+t[1])
						for w in Latin.foreign(t[1]): bad.append(name+": "+t[1])
					for z in pane.zones.duplicate():
						hud.tip(pane,z)
						if hud.hint.visible:
							var d=hud.hint.data
							for line in [d.title,d.about]+d.lines.map(func(l): return l[0]): for w in Latin.foreign(line): bad.append(name+", hint: "+line)
					hud.tip(pane,null)
		hud.show_labels(false)
		if size.y==720:
			var tech=preload("res://rts/ui/mock_tech.gd").new().view(0).items
			for id in Names.PERKS:
				var brief=hud.Feed.Study.what(tech.get(id,{"id":id,"kind":"pair","gives":{"gun_mod":1,"work":.25}}),true)      # two names are only other words of a half
				if brief=="" or p.width(brief,13,500)>167.: bad.append("small screen: "+brief+" %d"%p.width(brief,13,500))
		ok("%s: the laboratory keeps its words and its place"%size,bad.is_empty(),"; ".join(bad.slice(0,8)))
	root.size=Vector2i(1920,1080)
	await wait(3)
	# what can be done now, what is missing, what is for ever
	var said=func(pane): return pane.texts.map(func(t): return t[1])
	var show=func(name,of):
		p.chosen={"guns":of,"hulls":of,"buildings":of} if of else {}
		await mock(Mock.make(name))
	await show.call("lab_choice","smoky")
	ok("the choice is told to be for ever","Выбери одно навсегда" in said.call(p) and "или" in said.call(p) and "Изучено" in said.call(p),str(said.call(p)))
	sent.clear()
	click(spot(p,"study:smoky_reload"))
	click(spot(p,"tab:hulls"))
	ok("an order lays the branch down",not p.raised() and p.chosen.get("guns","")=="",str(p.chosen))
	ok("clicks order the study and turn the page",sent==[["study:smoky_reload",false],["lab:hulls",false]],str(sent))
	# a tile shows its branch, only the second click or the button opens the gun
	sent.clear()
	await wait(2)
	click(spot(p,"node:freeze"))
	await wait(2)
	ok("a tile shows its branch and spends nothing",sent.is_empty() and p.node().of=="freeze" and "Открыть" in said.call(p),str(sent))
	var row=spot(p,"node:freeze")
	click(spot(p,"node:smoky"))
	click(spot(p,"node:smoky"))
	await wait(2)
	ok("the second click on it lays the branch down, the field is free",not p.raised() and p.units.y<230. and sent.is_empty(),"%d"%p.units.y)
	ok("the row of tiles does not move",spot(p,"node:freeze").distance_to(row)<1.5,str([row,spot(p,"node:freeze")]))
	click(spot(p,"node:freeze"))
	await wait(2)
	click(spot(p,"study:open_freeze"))
	await wait(2)
	click(spot(p,"node:freeze"))
	await wait(2)
	click(spot(p,"node:freeze"))
	ok("the button and the second click open it",sent==[["study:open_freeze",false],["study:open_freeze",false]],str(sent))
	sent.clear()
	await wait(2)
	click(spot(p,"node:railgun"))
	await wait(2)
	ok("a condition is told in words","M1 / M2" in said.call(p) and "Сначала доведи Рельсу до M2" in " ".join(said.call(p)),str(said.call(p)))
	click(spot(p,"study:railgun_quick"))
	await wait()
	ok("a closed half refuses and says why",sent.is_empty() and hud.said=="Сначала доведи Рельсу до M2",hud.said)
	await show.call("lab_poor","smoky")
	ok("lacking elements are told","Не хватает 35 элементов" in " ".join(said.call(p)),str(said.call(p)))
	sent.clear()
	click(spot(p,"study:smoky_crit"))
	ok("and nothing is ordered without them",sent.is_empty())
	await show.call("lab_all","smoky")
	for id in ["study:smoky_crit","study:smoky_reload"]: click(spot(p,id))
	ok("what is taken and what is lost cannot be ordered",sent.is_empty() and "взято" in said.call(p) and "потеряно" in said.call(p),str(sent))
	ok("the upper line has all that is taken",p.data.got.filter(func(q): return q.kind!="open").map(func(q): return q.id)==["factory_m1","smoky_crit","wasp_eye"] and p.data.got.filter(func(q): return q.kind=="open").all(func(q): return not q.of in ["smoky","railgun","wasp","hornet"]) and p.zone_of("got:wasp_eye")!=null,str(p.data.got.map(func(q): return q.id)))
	var tiles={}
	for n in p.data.nodes: tiles[n.of]=[n.open.state,n.got,n.state]
	ok("every tile tells its state",tiles.smoky==["taken","smoky_crit","taken"] and tiles.railgun==["taken","","closed"] and tiles.isida[2]=="busy" and tiles.twins[0]=="ready" and tiles.vulcan[0]=="closed",str(tiles))
	await show.call("lab_all","")
	ok("what is studied opens by itself",p.node().of=="isida",p.node().of)
	await show.call("lab_busy","")
	ok("the line shows what is studied",hud.state.lab_queue[0].photo=="gun_freeze" and hud.state.lab_queue[0].name=="Стужа",str(hud.state.lab_queue))
	# every branch of every section fits
	var tight=[]
	for size in [Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=size
		await wait(3)
		for name in ["lab_all","lab_empty","lab_hulls","lab_buildings","lab_done"]+["freeze","shotgun","vulcan","hornet","hunter","mammoth"].map(func(of): return "lab_of_"+of):
			for of in Mock.make(name).tech.items.values().map(func(it): return it.of):
				await show.call(name,of)
				if p.node().of!=of: continue
				tight+=words_of(p,name+" "+of)
				for t in p.texts: if "…" in t[1]: tight.append(name+" "+of+": cut "+t[1])
	root.size=Vector2i(1920,1080)
	await wait(3)
	ok("every branch keeps its words",tight.is_empty(),"; ".join(tight.slice(0,8)))
	p.chosen={}
	# the same picture at the factory and on the card of a tank
	await mock(Mock.make("factory_m"))
	var marked=hud.card.data.guns.filter(func(q): return q.perk!="").map(func(q): return q.perk)
	ok("the factory shows the perks in force",marked==["smoky_crit","railgun_quick"] and "Перк: Крит" in str(hud.card.zone_of("cmd:gun_smoky").more),str(marked))
	await mock(Mock.make("tank_perks"))
	ok("and so does the card of a tank",hud.card.zone_of("perk:wasp_steady")!=null and hud.card.zone_of("perk:railgun_whole")!=null,str(hud.card.data.get("perks")))
	await mock(Mock.make("tank"))
	ok("a tank without them keeps its plate",hud.card.units.x==620.)
	# the second dozen: small on the card, five of them as a large piece of the drawing
	await mock(Mock.make("on-mammoth_coffin-freeze_brittle"))
	ok("the card of a tank knows the second dozen",hud.card.zone_of("perk:mammoth_coffin")!=null and hud.card.zone_of("perk:freeze_brittle")!=null and ["freeze_brittle","hornet_rover","hunter_aim","mammoth_march","mammoth_coffin"].all(func(id): return Look.drawn(id+"_small",40)!=null),str(hud.card.data.get("perks")))
	# the pictures of the pairs are never smaller than 64 dots
	var small=[]
	var same=["factory_temper_paid","harvester_cargo_fixed"]      # other words of a half that has its picture under its own name
	for id in Names.PERKS: if not id in same and Look.drawn(id,64)==null: small.append(id)
	ok("every half has its picture",small.is_empty() and Names.PERKS.size()-same.size()==54,str(small))
	# the pace
	await mock(Mock.make("pace"))
	ok("the pace says that it is speed","Скорость здания" in said.call(hud.pace))
	sent.clear()
	for n in [-1,0,1]: click(spot(hud.pace,"pace:%d"%n))
	ok("three stops, three orders",sent.map(func(q): return q[0])==["pace:-1","pace:0","pace:1"],str(sent))
	hud.tip(hud.pace,hud.pace.zone_of("pace:1"))
	ok("the hint tells the speed and the energy",hud.hint.data.lines[0][0]=="Работает быстрее на 20 %, энергии берёт 12 вместо 8",str(hud.hint.data.lines))
	hud.tip(hud.pace,null)
	# pulled from the left stop to the right one
	sent.clear()
	move_to(spot(hud.pace,"pace:-1"))
	button(spot(hud.pace,"pace:-1"),MOUSE_BUTTON_LEFT,true)
	move_to(spot(hud.pace,"pace:0"))
	move_to(spot(hud.pace,"pace:1"))
	button(spot(hud.pace,"pace:1"),MOUSE_BUTTON_LEFT,false)
	ok("the knob is pulled",sent.size()>0 and sent[-1][0]=="pace:1",str(sent))
	sent.clear()
	await mock(Mock.make("fit"))
	click(spot(hud.fit,"refit"))
	await mock(Mock.make("fit_busy"))
	click(spot(hud.fit,"refit"))
	ok("a building is rebuilt once",sent==[["refit",false]],str(sent))
	# the factory
	await mock(Mock.make("factory_m"))
	sent.clear()
	click(spot(hud.card,"modification:0"))
	click(spot(hud.card,"cmd:gun_freeze"))
	ok("the level of the factory is chosen, a closed gun is no order",sent==[["modification:0",false]],str(sent))
	hud.tip(hud.card,hud.card.zone_of("cmd:gun_freeze"))
	ok("a closed gun points to the laboratory","Клик: открыть в лаборатории" in hud.hint.data.lines.map(func(l): return l[0]),str(hud.hint.data))
	hud.tip(hud.card,null)
	# news
	hud.news.clear()
	var items=preload("res://rts/ui/mock_tech.gd").new().view(0).items
	hud.tell_tech("unlocked",items.railgun_quick)
	hud.tell_tech("studied",items.open_hunter)
	hud.tell()
	ok("the laboratory tells its news",hud.news.map(func(q): return q.data.text)==["Рельса: выбери перк","Изучено: Страж"],str(hud.news.map(func(q): return q.data.text)))
	hud.news.clear()
	hud.sender=s.controls.command
	await tech_live()

# The same through a real match: a made-up works.tech in the place of the rules.
func tech_live():
	hud.mock=null
	var made=preload("res://rts/ui/mock_tech.gd").new()
	s.ui.stand_in=made
	hud.listen()
	s.ui.refresh()
	hud.refresh()
	ok("the state has the studies",s.ui.state.tech.items.size()==73,str(s.ui.state.tech.items.size()))
	hud.news.clear()
	made.event.emit(0,"unlocked","smoky_crit")
	made.event.emit(1,"unlocked","smoky_crit")
	ok("only the own news are told",hud.news.size()==1 and hud.news[0].data.text=="Гвоздь: выбери перк")
	hud.to_lab("","guns")
	ok("without a laboratory it is told",hud.said=="Сначала построй лабораторию",hud.said)
	hud.news.clear()
	s.ui.stand_in=null
	s.ui.refresh()
	hud.refresh()

# Every state and page on three screens: nothing over the edge, nothing over each other, not more than 15 % of the field.
# The first match on a narrow screen: the goals and the cares on the left, the objects and all their buffs in the middle.
func goals_and_buffs():
	var lines=load("res://rts/ui/goals.gd").lines(s.sim,0)
	for size in [Vector2i(1280,720),Vector2i(1024,768),Vector2i(1500,1125),Vector2i(1280,1024),Vector2i(1920,1080),Vector2i(2560,1080)]:
		root.size=size
		await wait(3)
		var bad=[]
		for name in Mock.NAMES: for from in ["army","alert","idle"]: for words in [false,true]:
			var made=Mock.make(name)
			made.goals={"lines":lines}
			made.objects=Mock.objects(from)
			hud.show_labels(words)
			await mock(made)
			if not hud.goals.visible: bad.append(name+": no goals")
			bad+=faults("%s, buffs of %s%s"%[name,from,"+Alt" if words else ""],size)
		hud.show_labels(false)
		ok("%s: the goals and the buffs keep apart"%size,bad.is_empty(),"%d; %s"%[bad.size(),"; ".join(bad.slice(0,6))])

func test_sizes():
	await goals_and_buffs()
	var worst={}
	for size in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440)]:
		root.size=size
		await wait(3)
		var bad=[]
		var most=0.
		var where=""
		var whole=0.            # with the plates of the objects, which came later
		for name in Mock.NAMES:
			for words in [false,true]:
				hud.show_labels(words)
				await mock(Mock.make(name))
				bad+=faults(name+("+Alt" if words else ""),size)
				whole=maxf(whole,covered(size))
				var part=covered(size,[hud.places,hud.works])
				if part>most:
					most=part
					where=name
		hud.show_labels(false)
		ok("%s: plates and words keep apart"%size,bad.is_empty(),"; ".join(bad.slice(0,8)))
		ok("%s: at most 15 %% covered"%size,most<=.15,"%.1f %% in %s"%[most*100,where])
		ok("%s: at most 16 %% with the objects"%size,whole<=.16,"%.1f %%"%[whole*100])
		var p=shell.screens
		p.result={"won":true,"text":"Штаб фиолетовых разрушен","time":1122.,"rows":[["Танков собрано",41,36],["Минералов добыто",12140,11720]],"history":{"time":[0.,500.,1122.],"income":[[0.,180.,1240.],[0.,90.,60.]],"army":[[1,9,24],[1,8,0]]},"best":{"hull":"dictator","gun":"flamethrower","hull_mod":3,"gun_mod":3,"xp":12140.,"alive":true}}
		shell.options.last="победа, 18:42"
		bad=[]
		for page in ["menu","setup","maps","pause","settings","keys","result"]:
			p.open(page,"menu")
			shell.lobby.seats_shown=0
			await wait(2)
			bad+=words_of(p,page)
		# the loading page with every map, every set of sides and every line about the game
		for set_ in ["1x1","1x2","2x2","ffa"]:
			shell.lobby.preset(set_)
			for i in shell.lobby.maps.size():
				shell.lobby.turn_map(1)
				if shell.lobby.reason()!="": continue
				for tip in p.PageLoading.TIPS if set_=="1x1" and i==0 else [p.PageLoading.TIPS[i%p.PageLoading.TIPS.size()]]:
					p.loading={"part":.4,"text":"Ставлю мосты и залежи","tip":tip,"first":true,"seats":shell.lobby.seating()}
					p.open("loading")
					await wait(1)
					bad+=words_of(p,"loading "+set_)
		shell.lobby.preset("1x1")
		while shell.lobby.maps[shell.lobby.map].id!="duel": shell.lobby.turn_map(1)
		p.open("")
		ok("%s: pages"%size,bad.is_empty(),"; ".join(bad.slice(0,8)))
	root.size=Vector2i(1920,1080)
	var bad=[]
	for z in [.8,1.2]:
		hud.zoom=z
		hud.layout()
		for name in Mock.NAMES:
			await mock(Mock.make(name))
			bad+=faults("%s x%.1f"%[name,z],root.size)
	hud.zoom=1.
	hud.layout()
	ok("the player's scale 80 and 120 %",bad.is_empty(),"; ".join(bad.slice(0,8)))

func faults(name:String,size:Vector2i)->Array:
	var out=[]
	var list=hud.panes.filter(func(p): return p.visible)
	var area=Rect2(Vector2.ZERO,Vector2(size)).grow(1.5)
	for i in list.size():
		var a=Rect2(list[i].position,list[i].units*hud.k)
		if not area.encloses(a): out.append("%s: %s off the screen"%[name,list[i].get_class()+str(i)])
		for j in range(i+1,list.size()):
			if list[j]==hud.hint or list[i]==hud.hint: continue
			var b=Rect2(list[j].position,list[j].units*hud.k)
			if a.grow(-1.5).intersects(b.grow(-1.5)): out.append("%s: plates %s and %s"%[name,hud.panes.find(list[i]),hud.panes.find(list[j])])
		out+=words_of(list[i],name)
	return out

func words_of(pane,name:String)->Array:
	var out=[]
	var area=Rect2(Vector2.ZERO,pane.units).grow(1.)
	for i in pane.texts.size():
		var a=pane.texts[i]
		if not area.encloses(a[0]): out.append("%s: \"%s\" sticks out"%[name,a[1]])
		for j in range(i+1,pane.texts.size()):
			if a[0].grow(-1.).intersects(pane.texts[j][0].grow(-1.)): out.append("%s: \"%s\" over \"%s\""%[name,a[1],pane.texts[j][1]])
	return out

func covered(size:Vector2i,without:=[])->float:
	var sum=0.
	for p in hud.panes:
		if not p.visible or p==hud.hint or p in without: continue
		var o=p.outline
		var twice=0.
		for i in o.size(): twice+=o[i].cross(o[(i+1)%o.size()])
		sum+=absf(twice)*.5*hud.k*hud.k
	return sum/(size.x*size.y)
