extends SceneTree
# Headless check of the window of the developer (briefs 277 and 279): auto/run.ps1 check_dev main -Limit 300,
# then auto/run.ps1 check_dev stand -Limit 300
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Session=preload("res://rts/session.gd")
const Journal=preload("res://rts/journal.gd")
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Mind=preload("res://rts/dev/mind.gd")
var world
var shell
var dev
var passed=0
var failed=0

func _initialize():
	# a script error stops the coroutine and leaves the engine running: it does not hold the queue
	create_timer(290.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		print("END PASS ",passed," BAD ",failed+1)
		quit(1))
	go.call_deferred()

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func frames(n:int):
	for i in n: await process_frame
func seconds(s:float):
	var till=Time.get_ticks_msec()+int(s*1000)
	while Time.get_ticks_msec()<till: await process_frame
func places()->Array:
	var list=shell.session.sim.units.values()
	list.sort_custom(func(a,b): return a.id<b.id)
	return list.map(func(u): return [u.id,u.pos(),u.hp_left if not u.combat() else u.body.hp])

# The same orders run by frames of "per" steps each, up to 600 steps.
func played(per:int)->Array:
	var s=Session.new()
	root.add_child(s)
	s.start(world,"sandbox")
	s.set_process(false)
	var sim=s.sim
	for team in 2:
		var army=sim.units_of(team).filter(func(u): return u.combat())
		var foe=sim.units_of(1-team).filter(func(u): return u.combat())
		sim.orders.issue(team,army,{"type":"attack_move","point":foe[0].pos()},false)
	sim.steady=per>1
	var guard=0
	while sim.ticks<600 and guard<2000:
		sim.frame(sim.TICK*per)
		guard+=1
	var list=sim.units.values()
	list.sort_custom(func(a,b): return a.id<b.id)
	var out=[sim.ticks,snappedf(sim.clock,.001),list.map(func(u): return "%d %s %.3f"%[u.id,u.pos(),u.body.hp if u.combat() else u.hp_left])]
	s.finish()
	await process_frame
	return out

# ---------- live events, as the engine would get them ----------
func key(code:int):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=down
		root.push_input(e,true)
	await frames(3)
func move(at:Vector2):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	root.push_input(e,true)
	await frames(3)
func click(at:Vector2,button:=MOUSE_BUTTON_LEFT):
	await move(at)
	for down in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=at
		e.global_position=at
		e.button_index=button
		e.pressed=down
		e.button_mask=MOUSE_BUTTON_MASK_LEFT if down and button==MOUSE_BUTTON_LEFT else 0
		root.push_input(e,true)
		await frames(2)
# A button of the window, pressed with the mouse.
func button(id:String)->bool:
	var z=dev.panel.zone_of(id)
	if z==null: return false
	await click(dev.panel.position+z.rect.get_center()*dev.panel.k())
	await frames(3)
	return true

func live_events():
	var s=shell.session
	var sim=s.sim
	dev.open=false
	await frames(3)
	await key(KEY_F3)
	ok("live: F3 opens",dev.open and dev.panel.visible)
	ok("live: a click on a section",await button("tab:army") and dev.tab=="army",dev.tab)
	var hq=sim.bases[sim.player]
	var spot:Vector2=sim.open_spot(hq.at+hq.get_meta("front")*24.)
	s.cam.look_at_point(spot,true)
	await frames(3)
	ok("live: the button of putting",await button("place") and dev.placing.on)
	var count=sim.units.size()
	await click(s.cam.project(world.place(spot)))
	ok("live: a click on the ground puts a tank",sim.units.size()==count+1,"%d %d %s, field %s"%[count,sim.units.size(),dev.said,dev.placing.size])
	await key(KEY_ESCAPE)
	ok("live: Esc gives up putting",not dev.placing.on and not shell.screens.visible)
	await button("place")
	await click(s.cam.project(world.place(spot)),MOUSE_BUTTON_RIGHT)
	ok("live: the right button gives up putting",not dev.placing.on and sim.units.size()==count+1)
	await key(KEY_F4)
	ok("live: F4 freezes",dev.frozen)
	await key(KEY_F4)
	ok("live: F4 goes on",not dev.frozen)
	await key(KEY_EQUAL)
	ok("live: = is faster",dev.speed==2.,str(dev.speed))
	await key(KEY_MINUS)
	ok("live: - is slower",dev.speed==1.,str(dev.speed))
	await key(KEY_F9)
	ok("live: F9 marks",dev.mark.typing)
	await key(KEY_ESCAPE)
	ok("live: Esc drops the mark",not dev.mark.typing)
	ok("live: the window closes by its cross",await button("window") and not dev.open)
	dev.open=true
	await frames(3)

func passport_checks():
	var s=shell.session
	var sim=s.sim
	var pass_=dev.passport
	dev.open=false
	var mine=sim.units_of(sim.player).filter(func(u): return u.combat())[0]
	s.cam.look_at_point(mine.pos(),true)
	await key(KEY_F12)
	ok("passport: F12 turns it on",pass_.on)
	var r:Rect2=s.controls.pick.rect(mine)
	await move(r.get_center())
	var card=Rect2(pass_.position,pass_.size)
	ok("passport: shown over a tank",pass_.visible and pass_.unit==mine and pass_.rows[0]==s.ui.name_of(mine),str(pass_.rows))
	ok("passport: your own is told in full",pass_.rows.size()>=6,str(pass_.rows))
	ok("passport: beside the thing",not card.intersects(s.controls.pick.rect(mine)),"%s %s"%[card,r])
	ok("passport: takes no click",([pass_]+pass_.find_children("*","Control",true,false)).all(func(c): return c.mouse_filter==Control.MOUSE_FILTER_IGNORE))
	s.cam.look_at_point(mine.pos()-s.cam.right()*s.cam.size*.8,true)
	await frames(3)
	r=s.controls.pick.rect(mine)
	await move(r.get_center())
	card=Rect2(pass_.position,pass_.size)
	ok("passport: at the edge it stays on the screen",pass_.visible and r.get_center().x>1500. and Rect2(0,0,1920,1080).encloses(card),"%s %s"%[card,r])
	var hq=sim.bases[sim.player]
	s.cam.look_at_point(hq.at,true)
	await frames(3)
	await move(s.controls.pick.rect(hq).get_center())
	ok("passport: a house",pass_.visible and pass_.unit==hq,str(pass_.rows))
	# the thing right beside the window: the passport does not slide under it
	dev.open=true
	await frames(3)
	s.cam.look_at_point(hq.at-s.cam.right()*s.cam.size*.45,true)
	await frames(3)
	await move(s.controls.pick.rect(hq).get_center())
	var window=Rect2(dev.panel.position,dev.panel.size)
	ok("passport: beside the window, not under it",pass_.visible and pass_.unit==hq and not window.intersects(Rect2(pass_.position,pass_.size)),"%s %s %s"%[window,Rect2(pass_.position,pass_.size),s.controls.pick.rect(hq)])
	dev.open=false
	for w in sim.units_of(sim.player).filter(func(u): return u.kind in ["builder","harvester"]):
		s.cam.look_at_point(w.pos(),true)
		await frames(3)
		await move(s.controls.pick.rect(w).get_center())
		if pass_.unit==w: ok("passport: a %s"%w.kind,pass_.rows.size()>=4,str(pass_.rows))
	# a foreign thing in a match not yet spoiled: the name, the level and the strength only
	var foe=sim.bases[1-sim.player]
	var was=shell.cheated
	shell.cheated=false
	ok("passport: a stranger is not told of",pass_.read(foe).size()==3 and not pass_.known(foe),str(pass_.read(foe)))
	shell.cheated=was
	# a builder on the way to a site left unfinished
	var w=sim.units_of(sim.player).filter(func(u): return u.kind=="builder")[0]
	var kept=[w.order,w.job.state,hq.progress]
	hq.progress=.4
	w.order={"type":"build","target":hq,"what":""}
	w.job.state="to site"
	var going:String=pass_.read(w)[-1]
	w.job.state="build"
	var busy:String=pass_.read(w)[-1]
	w.order=kept[0]
	w.job.state=kept[1]
	hq.progress=kept[2]
	ok("passport: a builder on the way is not building yet",going=="Сейчас: идёт строить — "+Mind.building("hq") and busy=="Сейчас: строит — %s, 40 %%"%Mind.building("hq"),"%s | %s"%[going,busy])
	dev.open=true
	await frames(3)
	await move(dev.panel.position+dev.panel.size*.5)
	ok("passport: none under a plate",not pass_.visible)
	await key(KEY_F12)
	ok("passport: F12 turns it off",not pass_.on and not pass_.visible)

# A field of the other side clicked with the mouse: select one tank, send it with the right button.
func sent_by_mouse(team:int)->Array:
	var s=shell.session
	var sim=s.sim
	var u=sim.units_of(team).filter(func(q): return q.combat())[0]
	s.cam.look_at_point(u.pos(),true)
	await frames(3)
	await click(s.controls.pick.rect(u).get_center())
	var picked=s.selection.picked.duplicate()
	var was:String=u.order.type
	var spot:Vector2=sim.open_spot(u.pos()+Vector2(9,9))
	await click(s.cam.project(world.place(spot)),MOUSE_BUTTON_RIGHT)
	return [u in picked,was,u.order.type]

# The fog as the side sees it: how many are drawn wrong and how many are hidden.
func fog_of(team:int)->Array:
	var sim=shell.session.sim
	var sight=shell.sight
	var known=sight.view.vision.remembered(team)
	var wrong=sim.units.values().filter(func(u): return u.body.visible!=(true if not sim.hostile(team,u.team) else known.has(u.id) if u.building() else sight.senses.sees(team,u)))
	return [wrong.size(),sim.units.values().filter(func(u): return not u.body.visible).size()]

func seat_checks():
	await shell.begin()
	await frames(10)
	var s=shell.session
	var sim=s.sim
	var bot=Mind.of(sim,1)
	ok("seat: a match against one bot",sim.player==0 and bot!=null and Mind.of(sim,0)==null and not shell.cheated)
	dev.open=true
	dev.act("tab:bots")
	await frames(3)
	ok("seat: a button for each side and for nobody",dev.seat_keys().size()==sim.sides.size()+1)
	var hud=shell.hud
	hud.ore=s.stage.map.ores[0]
	hud.add_news({"photo":["reactor"],"text":"проверка","title":"Показать","act":func(_e): pass},60.)
	hud.tell()
	var plate=hud.news[-1].pane
	var up:bool=plate.visible
	ok("live: the button of the other side",await button("seat:1"))
	await frames(5)
	ok("seat: the card of the ore and the plates of the side left are gone",up and hud.ore==null and hud.news.is_empty() and not plate.visible,str([up,hud.ore!=null,hud.news.size(),plate.visible]))
	ok("seat: you are the other side now",sim.player==1 and s.selection.team==1 and s.controls.team==1 and not dev.observer and shell.cheated and s.controls.locked=="",str([sim.player,s.selection.team,dev.said]))
	ok("seat: its bot is silent, the side left has one",Mind.of(sim,1)==null and Mind.of(sim,0)!=null and Mind.all(sim).size()==1)
	var old=sim.units_of(0).filter(func(u): return u.combat())
	var new_=sim.units_of(1).filter(func(u): return u.combat())
	ok("seat: the side left takes no order",s.controls.issue(old,{"type":"stop"},false).done.is_empty())
	ok("seat: the side taken does",not s.controls.issue(new_,{"type":"stop"},false).done.is_empty())
	var fog=fog_of(1)
	ok("seat: the fog of the new side",shell.sight.me==1 and shell.sight.view.side==1 and not sim.eyes_open and fog[0]==0 and fog[1]>0,str(fog))
	dev.open=false
	await frames(3)
	var sent=await sent_by_mouse(1)
	ok("live: a tank of the new side is picked and sent by the mouse",sent[0] and sent[2]=="move",str(sent))
	var sound=s.get_node_or_null("Sound")
	ok("seat: the ears follow",sound!=null and sound.me==1 and sound.land.me==1)
	ok("seat: the page after puts you first",shell.order[0]==1 and shell.title(1)=="Ты" and shell.title(0)=="Бот",str(shell.order))
	var asleep=bot.count
	var awake=Mind.of(sim,0)
	dev.act("speed:5")
	await seconds(6.)
	dev.act("speed:3")
	ok("seat: the bot of the side left gives orders, the silenced one does not",awake.count>0 and bot.count==asleep,"%d, %d -> %d"%[awake.count,asleep,bot.count])
	dev.open=true
	await frames(3)
	ok("live: and back",await button("seat:0") and sim.player==0 and s.selection.team==0)
	ok("seat: the old bot is back with what it knew",Mind.of(sim,1)==bot and Mind.of(sim,0)==null and sim.works.deposits.bold.has(1) and not sim.works.deposits.bold.has(0))
	dev.act("seat:none")
	await frames(5)
	ok("seat: at no side, both are bots",dev.observer and Mind.all(sim).size()==2 and s.controls.issue(sim.units_of(0).filter(func(u): return u.combat()),{"type":"stop"},false).done.is_empty())
	dev.act("seat:1")
	await frames(5)
	ok("seat: from watching into a side",not dev.observer and sim.player==1 and Mind.of(sim,1)==null and Mind.of(sim,0)!=null and s.controls.locked=="")
	# victory and defeat are of the side you sit at
	var matches=shell.profile.matches
	sim.hurt(sim.bases[0],1e9)
	for i in 600:
		if shell.screens.page=="result": break
		await process_frame
	ok("seat: the headquarters of the side left falls, you have won",shell.screens.page=="result" and shell.screens.result.won and shell.screens.result.text.ends_with("не в зачёт") and shell.profile.matches==matches,str([shell.screens.page,shell.screens.result.get("won"),shell.screens.result.get("text")]))
	await shell.begin()
	await frames(5)
	ok("seat: a new match forgets the seats",dev.seat.parked.is_empty() and not dev.observer and shell.session.sim.player==0)
	sim=shell.session.sim
	await frames(5)
	var veil=shell.world.cam.compositor
	dev.act("seat:none")
	dev.act("watch:all")          # pressed once more
	dev.act("watch:0")
	await frames(3)
	ok("watch: «Всех сразу» twice, the fog comes back",veil!=null and shell.world.cam.compositor==veil,str([veil,shell.world.cam.compositor]))
	# the side whose eyes are taken is out while the others fight on
	sim.lost[0]=true
	await seconds(3.5)
	ok("watch: the side watched is out, the watcher sees the match on",shell.screens.page=="" and shell.over_in<0. and not sim.paused,str([shell.screens.page,shell.over_in]))
	sim.lost[0]=false
	if shell.screens.page=="":
		sim.hurt(sim.bases[0],1e9)
		await until(func(): return shell.screens.page=="result",10.)
	var end_:Dictionary=shell.screens.result
	ok("watch: the last words are nobody's own",shell.screens.page=="result" and end_.get("watched",false) and end_.text.begins_with("Победили: ") and not "Твой" in end_.text and end_.sides.all(func(q): return not q.name in ["Ты","Бот"]),str([end_.get("watched"),end_.get("text"),end_.sides.map(func(q): return q.name)]))
	await shell.begin()
	await frames(5)

# Waits until "done" says yes, at most "limit" real seconds.
func until(done:Callable,limit:float)->bool:
	var till=Time.get_ticks_msec()+int(limit*1000)
	while Time.get_ticks_msec()<till:
		if done.call(): return true
		await process_frame
	return done.call()

# ---------- the viewing platform ----------
func stand_checks():
	shell.open_menu()
	dev.open=false
	await frames(5)
	ok("menu: the window is one small button",dev.panel.visible and dev.panel.chip and dev.panel.zones.size()==1 and dev.panel.units.x<220.)
	var spot_=dev.panel.position+dev.panel.size*Vector2(1,0)
	ok("menu: the button opens it, out of the same corner",await button("window") and dev.open and not dev.panel.chip and (dev.panel.position+dev.panel.size*Vector2(1,0)).distance_to(spot_)<3.)
	ok("menu: it is not empty",not dev.rows().is_empty() and dev.tab=="bots",dev.tab)
	ok("menu: open is remembered",shell.options.dev_window)
	shell.screens.act("settings")
	await frames(3)
	var gone_:bool=not dev.panel.visible
	shell.screens.act("back")
	await frames(3)
	ok("menu: other pages are without it, back in the menu it is open again",gone_ and dev.open and dev.panel.visible)
	await key(KEY_F3)
	ok("menu: F3 folds it, that is remembered too",not dev.open and dev.panel.chip and not shell.options.dev_window)
	await key(KEY_F3)
	ok("platform: its button is in the window",dev.open and dev.panel.zone_of("stand")!=null)
	await button("window")
	ok("menu: one button folds it",dev.panel.chip)
	await button("window")
	var lobby_was=str([shell.lobby.seats,shell.lobby.map,shell.lobby.hours])
	ok("live: the button of the platform",await button("stand"))
	var there=await until(func(): return dev.stand.on,60.)
	await frames(10)
	ok("platform: entered",there and shell.session!=null and dev.open and dev.panel.visible)
	if not there: return
	var st=dev.stand
	var s=shell.session
	var sim=s.sim
	var cam=s.cam
	ok("platform: the lobby is as it was",str([shell.lobby.seats,shell.lobby.map,shell.lobby.hours])==lobby_was)
	ok("platform: eleven things, all there",st.things.size()==11 and st.things.all(func(t): return t.u!=null and t.u.alive),str(st.things.map(func(t): return [t.key,t.u!=null and t.u.alive])))
	var odd=sim.units.values().filter(func(u): return not u.id in st.known())
	ok("platform: nothing else of the match",odd.is_empty() and Mind.all(sim).is_empty(),str(odd.map(func(u): return [u.team,u.kind])))
	var tier=sim.econ.tier
	ok("platform: no tree hides a thing or its lane",sim.woods.list.filter(func(q): return q.at.distance_to(st.CENTRE)<st.CLEAR and q.state!=1).is_empty())
	ok("platform: only what T1 has",st.things.all(func(t): return int(tier.hull[t.hull])==1 and int(tier.gun[t.gun])==1 if t.class=="tank" else int(tier.building.get(t.type,1))==1))
	var heights=st.things.map(func(t): return world.map.height_at(t.spot))
	ok("platform: the ground is flat under the things",heights.max()-heights.min()<.3,"%.2f .. %.2f"%[heights.min(),heights.max()])
	var shifted=st.things.filter(func(t): return t.class!="drone" and t.u.pos().distance_to(t.spot)>1.5)
	ok("platform: every thing stands on its place",shifted.is_empty(),str(shifted.map(func(t): return [t.key,snappedf(t.u.pos().distance_to(t.spot),.1)])))
	ok("platform: no plates of the match, the whole map, day",not shell.hud.visible and sim.eyes_open and sim.daylight==1. and shell.cheated)
	# a click on each thing, from the view of all
	var missed=[]
	for t in st.things:
		st.overview()
		await seconds(.6)
		var p:Vector2=cam.project(world.place(t.spot)+Vector3.UP)
		if t.class=="drone": p=cam.project(world.place(t.u.at)+Vector3.UP*t.u.lift)
		elif t.u.m!=null: p=s.controls.pick.rect(t.u).get_center()
		await click(p)
		if st.sel!=t.key: missed.append([t.key,st.sel,p])
	ok("live: a click chooses each of the things",missed.is_empty(),str(missed))
	await button("stand_sel:1")
	var after=st.sel
	await button("stand_sel:-1")
	ok("live: the arrows go round the things",after!=st.sel,"%s %s"%[after,st.sel])
	st.choose("factory")
	await seconds(1.)
	var f=st.thing("factory")
	ok("platform: the camera flies to the chosen one",Vector2(cam.goal.x,cam.goal.z).distance_to(f.u.at)<4. and st.measured.has(st.shape_of(f)) and absf(cam.size-st.measured[st.shape_of(f)].size)<.5,"%.1f m, size %.1f"%[Vector2(cam.goal.x,cam.goal.z).distance_to(f.u.at),cam.size])
	# a chosen thing takes 55-65 % of the height of the frame the window leaves free, in its middle, by its own size
	var bad=[]
	var sizes={}
	for t in st.things:
		st.choose(t.key)
		await seconds(1.2)
		if t.u.body==null: continue          # with no picture a drone has no body: its frame is seen on the pictures
		var body:Node3D=t.u.body
		var low=Vector2(INF,INF)
		var high=-low
		for v in st.points(body):
			var q:Vector2=cam.project(body.global_transform*v)
			low=low.min(q)
			high=high.max(q)
		var free:float=1920.-st.taken()
		var tall:float=(high.y-low.y)/1080.
		var wide:float=(high.x-low.x)/free
		var mid:Vector2=(low+high)*.5
		sizes[t.key]=snappedf(cam.size,.1)
		var fits:bool=(tall>.55 and tall<.65) or (wide>.80 and wide<.90 and tall<.65)
		if not fits or absf(mid.x-free*.5)>free*.06 or absf(mid.y-540.)>70.: bad.append([t.key,snappedf(tall,.01),snappedf(wide,.01),mid.round()])
	ok("framing: each thing takes its part of the free frame",bad.is_empty() and st.taken()>300.,"%s; view, m: %s"%[str(bad),str(sizes)])
	st.choose("tank1")
	await seconds(1.)
	var near:float=cam.size
	for i in 12:
		for down in [true,false]:
			var e=InputEventMouseButton.new()
			e.position=Vector2(600,540)
			e.global_position=e.position
			e.button_index=MOUSE_BUTTON_WHEEL_UP
			e.pressed=down
			root.push_input(e,true)
		await frames(2)
	await seconds(1.)
	ok("framing: the wheel comes twice closer and stops",absf(cam.size-near*.5)<near*.05,"%.2f -> %.2f"%[near,cam.size])
	# a drag all the way round, then as low and as high as it goes: the lower edge of the frame stays over the ground
	var turned=0.
	var last:float=cam.turn
	var under=[]
	for leg in [Vector2(90,0),Vector2(0,-90),Vector2(0,90)]:
		st.overview() if leg.y>0 else st.choose("factory")
		await seconds(.8)
		var at=Vector2(500,540)
		var e=InputEventMouseButton.new()
		e.position=at
		e.global_position=at
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=true
		root.push_input(e,true)
		for i in 10:
			at+=leg
			var m=InputEventMouseMotion.new()
			m.position=at
			m.global_position=at
			m.relative=leg
			m.button_mask=MOUSE_BUTTON_MASK_LEFT
			root.push_input(m,true)
			await frames(2)
			turned+=absf(wrapf(cam.turn-last,-180.,180.))
			last=cam.turn
			var foot:Vector3=cam.stage.cam.project_ray_origin(Vector2(960,1079))
			if foot.y<cam.map.height_at(Vector2(foot.x,foot.z))+.5: under.append([snappedf(cam.tilt,.1),snappedf(foot.y,.1)])
		e=e.duplicate()
		e.pressed=false
		e.position=at
		e.global_position=at
		root.push_input(e,true)
		await frames(2)
		if leg.y<0: ok("live: a drag lays the camera low",cam.tilt>st.TILT_UP-1.,"%.0f"%cam.tilt)
		elif leg.y>0: ok("live: a drag looks from above",cam.tilt<-40.,"%.0f"%cam.tilt)
	ok("live: a drag goes all the way round",turned>360.,"%.0f"%turned)
	# turned and laid low a neighbour comes in front of the factory: it is not drawn until one looks at something else
	st.choose("factory")
	cam.turn=-90.
	cam.tilt=st.TILT_UP
	await seconds(1.5)
	var away=st.things.filter(func(q): return not q.hidden.is_empty()).map(func(q): return q.key)
	ok("framing: nothing stands before the chosen thing","powerplant" in away and not "factory" in away,str(away))
	cam.turn=0.
	cam.tilt=0.
	st.overview()
	await seconds(.5)
	ok("framing: from afar everything is drawn again",st.things.all(func(q): return q.hidden.is_empty()))
	ok("framing: the camera never goes under the ground",under.is_empty(),str(under.slice(0,3)))
	cam.tilt=0.
	cam.turn=0.
	var fresh_look:bool=preload("res://harvester_own.gd").usable()          # the public copy has no models of ours
	ok("platform: what has no new model is marked",st.old(st.thing("harvester"))==("" if fresh_look else "прежний вид") and (not preload("res://tank.gd").own_models or st.old(st.thing("tank1"))==""),str(st.things.map(func(t): return [t.key,st.old(t)])))
	st.choose("factory")
	await seconds(.8)
	# the mouse turns and comes closer, and gives no order
	var from=Vector2(600,540)
	await move(from)
	var turn_=cam.turn
	for q in [[true,from],[null,from+Vector2(60,0)],[null,from+Vector2(160,20)],[false,from+Vector2(160,20)]]:
		var e=InputEventMouseMotion.new() if q[0]==null else InputEventMouseButton.new()
		e.position=q[1]
		e.global_position=q[1]
		if q[0]==null:
			e.button_mask=MOUSE_BUTTON_MASK_LEFT
			e.relative=q[1]-from
		else:
			e.button_index=MOUSE_BUTTON_LEFT
			e.pressed=q[0]
		root.push_input(e,true)
		await frames(2)
	ok("live: a drag turns the camera",absf(cam.turn-turn_)>20. and st.sel=="factory","%.0f -> %.0f"%[turn_,cam.turn])
	var size_=cam.goal_size
	var w=InputEventMouseButton.new()
	w.position=from
	w.global_position=from
	w.button_index=MOUSE_BUTTON_WHEEL_UP
	w.pressed=true
	root.push_input(w,true)
	w=w.duplicate()
	w.pressed=false
	root.push_input(w,true)
	await frames(3)
	ok("live: the wheel comes closer",cam.goal_size<size_-1.,"%.1f -> %.1f"%[size_,cam.goal_size])
	ok("platform: the mouse gave no order",st.things.all(func(t): return t.class=="drone" or t.u.m==null or t.u.order.type=="pose") and s.selection.picked.is_empty(),str([st.things.filter(func(t): return t.class!="drone" and t.u.m!=null and t.u.order.type!="pose").map(func(t): return [t.key,t.u.order.type]),s.selection.picked.size()]))
	# light, slow motion, colour
	ok("live: night",await button("light:night") and sim.day.mode=="night" and sim.daylight==0.)
	ok("live: day",await button("light:day") and sim.daylight==1.)
	ok("live: slow motion",await button("speed:1") and dev.speed==.25 and Engine.time_scale==.25)
	await button("speed:3")
	ok("live: the colour of a side",await button("stand_color:purple") and sim.sides[st.side].faction=="purple")
	await frames(5)
	ok("colour: every thing is put anew in it",st.things.all(func(t): return t.u!=null and t.u.alive) and st.thing("tank1").u.body.faction_color=="purple" and st.thing("factory").u.body.color_index==sim.color(st.side),"%s %d"%[st.thing("tank1").u.body.faction_color,st.thing("factory").u.body.color_index])
	await button("stand_color:green")
	# the choice of hull, gun and level
	st.choose("tank1")
	await frames(3)
	await button("stand_hull:1")
	await button("stand_gun:1")
	ok("live: M1",await button("stand_mod:1"))
	var t1=st.thing("tank1")
	ok("platform: hull, gun and level are chosen",t1.u.body.hull_type=="hornet" and t1.u.body.turret_type=="railgun" and t1.u.body.hull_mod==1 and t1.u.body.turret_mod==1,st.title(t1))
	await button("stand_hull:-1")
	await button("stand_gun:-1")
	await button("stand_mod:0")
	# every action of every thing
	ok("platform: the actions fit the thing",st.acts(st.thing("tank1"))==["stand","drive","shoot","die"] and not "build" in st.acts(st.thing("hq")) and "work" in st.acts(st.thing("drone")))
	dev.act("speed:5")
	for key in ["tank1","builder","harvester"]:
		st.choose(key)
		await frames(3)
		var t=st.thing(key)
		var at:Vector2=t.u.pos()
		ok("live: drive, %s"%key,await button("stand_do:drive"))
		var far=await until(func(): return t.u.pos().distance_to(t.spot)>6.,8.)
		var back=await until(func(): return t.leg==-1 and t.u.pos().distance_to(t.spot)<4.,10.)
		ok("drive: %s goes and comes back"%key,far and back,"%s %.1f m from its place, leg %d, order %s"%[far,t.u.pos().distance_to(t.spot),t.get("leg",0),t.u.order.type])
	for key in ["tank1","tank4"]:
		st.choose(key)
		await frames(3)
		var t=st.thing(key)
		var dealt:float=sim.works.stats[st.side].damage
		ok("live: shoot, %s"%key,await button("stand_do:shoot"))
		var hit=await until(func(): return sim.works.stats[st.side].damage>dealt,12.)
		await seconds(1.)
		var target=t.extra[0] if t.extra else null
		ok("shoot: %s fires and hits, the target lives"%key,hit and target!=null and target.alive and t.u.c.shots>0,"damage %.0f, shots %d"%[sim.works.stats[st.side].damage-dealt,t.u.c.shots])
		var screen:=Rect2(Vector2.ZERO,Vector2(1920,1080))
		var both=[t.u,target].all(func(q): return q!=null and screen.has_point(s.controls.pick.rect(q).get_center()))
		ok("shoot: %s and its target are both on the screen"%key,both,str([cam.size,s.controls.pick.rect(t.u).get_center(),s.controls.pick.rect(target).get_center() if target else null]))
		var wide:float=cam.goal_size
		var own:float=st.measured[st.shape_of(t)].size
		cam.goal_size=own
		await seconds(1.5)
		var middle:Vector2=cam.project(t.u.body.global_transform*st.measured[st.shape_of(t)].at)
		var free:float=1920.-st.taken()
		ok("shoot: %s is in the middle of the free frame when the view comes to its own size"%key,middle.distance_to(Vector2(free*.5,540.))<120.,"%s of %s, view %.1f -> %.1f m"%[middle.round(),Vector2(free*.5,540.),wide,cam.size])
		cam.goal_size=wide
		# (the one that shot before was put anew: every other one has not fired a shell)
		ok("shoot: the other tanks hold",st.things.filter(func(q): return q.class=="tank" and q.key!=key).all(func(q): return q.u.c.shots==0),str(st.things.filter(func(q): return q.class=="tank").map(func(q): return q.u.c.shots)))
	await button("stand_do:stand")
	ok("stand: the target is gone",st.things.all(func(q): return q.extra.is_empty()) and sim.units.values().all(func(u): return u.team==st.side))
	for t in st.things:
		st.choose(t.key)
		await frames(3)
		var old=t.u
		ok("live: die, %s"%t.key,await button("stand_do:die"))
		var fell=await until(func(): return not old.alive,3.)
		var again=await until(func(): return t.act=="stand" and t.u!=null and t.u.alive and t.u!=old,9.)
		if t.class=="drone": again=await until(func(): return t.u!=null and t.u.alive and t.u!=old,9.)
		ok("die: %s falls and stands up anew"%t.key,fell and again and shell.screens.page=="" and sim.winner<0,str([fell,again]))
	for key in ["separator","powerplant","factory"]:
		st.choose(key)
		await frames(3)
		var t=st.thing(key)
		await button("stand_do:build")
		var began:float=t.u.progress
		var grows=await until(func(): return t.u.progress>.15,20.)
		ok("build: %s grows under a builder"%key,began<.05 and grows,"%.2f -> %.2f, builder %s"%[began,t.u.progress,t.extra[0].job.state if t.extra else "none"])
		if key=="powerplant":
			dev.act("speed:6")
			ok("build: %s is finished"%key,await until(func(): return t.u.progress>=1.,20.),"%.2f"%t.u.progress)
			dev.act("speed:5")
		await button("stand_do:stand")
		ok("stand: %s whole again, the builder gone"%key,t.u.progress>=1. and t.extra.is_empty())
	var b=st.thing("builder")
	st.choose("builder")
	await frames(3)
	await button("stand_do:work")
	ok("work: the builder builds",await until(func(): return b.extra.size()>0 and b.extra[0].progress>.1,25.),"%.2f, %s"%[b.extra[0].progress if b.extra else -1.,b.u.job.state])
	await button("stand_do:stand")
	var h=st.thing("harvester")
	st.choose("harvester")
	await frames(3)
	await button("stand_do:work")
	dev.act("speed:6")
	ok("work: the harvester digs",await until(func(): return h.u.job.load>0.,30.),"load %.0f, %s"%[h.u.job.load,h.u.job.state])
	dev.act("speed:5")
	await button("stand_do:stand")
	st.choose("drone")
	await frames(3)
	await button("stand_do:work")
	var sep=st.thing("separator")
	var hurt:float=sep.u.hp_left
	ok("work: the drones mend",await until(func(): return sep.u.hp_left>hurt+5.,15.),"%.0f -> %.0f of %.0f"%[hurt,sep.u.hp_left,sep.u.full])
	await button("stand_do:stand")
	st.choose("separator")
	await frames(3)
	await button("stand_do:work")
	# (without a picture nothing turns the lamps of a house on: the store going down is the work)
	ok("work: the separator works",await until(func(): return sep.u.job.store<1990.,12.),"store %.0f"%sep.u.job.store)
	await button("stand_do:stand")
	var fac=st.thing("factory")
	st.choose("factory")
	await frames(3)
	await button("stand_do:work")
	ok("work: the factory builds a tank and lets it out",await until(func(): return fac.extra.any(func(u): return u.kind=="tank"),20.),str([fac.u.job.queue.size(),fac.extra.map(func(u): return u.kind)]))
	await button("stand_do:stand")
	var hq=st.thing("hq")
	st.choose("hq")
	await frames(3)
	await button("stand_do:work")
	ok("work: the headquarters sends out a builder, its lamps on",await until(func(): return hq.extra.any(func(u): return u.kind=="builder"),20.) and hq.u.body.working,str([hq.u.job.queue.size(),hq.extra.map(func(u): return u.kind),dev.said,hq.u.body.working]))
	await button("stand_do:stand")
	dev.act("speed:3")
	await frames(10)
	ok("platform: after all of it the same things stand",st.things.all(func(t): return t.u!=null and t.u.alive and t.act=="stand") and sim.units.values().all(func(u): return u.id in st.known()),str(sim.units.values().filter(func(u): return not u.id in st.known()).map(func(u): return u.kind)))
	ok("live: turning on itself",await button("stand_spin") and st.spin)
	turn_=cam.turn
	await seconds(.5)
	ok("spin: the camera goes round",absf(wrapf(cam.turn-turn_,-180.,180.))>5.)
	await button("stand_spin")
	await key(KEY_ESCAPE)
	await frames(10)
	ok("live: Esc leaves for the menu",shell.session==null and shell.screens.page=="menu" and not st.on and Engine.time_scale==1.,shell.screens.page)
	await shell.begin()
	await frames(10)
	s=shell.session
	ok("platform: the next match is as ever",not st.on and s.cam.turn==0. and s.cam.tilt==0. and s.cam.lift==0. and s.cam.book.min_size==14. and shell.hud.visible and not shell.cheated and not s.controls.deaf and Mind.all(s.sim).size()==1)
	dev.open=true
	await frames(3)
	dev.act("stand")
	await frames(3)
	var warned:bool=shell.session==s and not st.on and not st.entering and dev.panel.texts.any(func(t): return t[1].ends_with("площадку"))
	dev.act("stand")
	var opened=await until(func(): return st.on,60.)
	ok("platform: a live match is warned first, the second press opens",warned and opened,str([warned,opened,dev.panel.texts.map(func(t): return t[1]).slice(-3)]))
	shell.open_menu()
	await frames(5)

# Two bots, a minute of the match. "watched": the window reads their thoughts all the way.
func bots_played(watched:bool)->Dictionary:
	var s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.set_process(false)
	s.cam.edge_scroll=false
	var sim=s.sim
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed=1009+pair[1]
	Senses.headless(sim)
	var bots=[Bot.join(sim,0,"medium",3,"rush"),Bot.join(sim,1,"easy",3)]
	for b in bots: b.keep_log=true
	Bot.mute=not watched
	var next=0.
	var told=[]
	while sim.clock<60. and sim.winner<0:
		sim.step(.04)
		if watched and sim.clock>=next:
			next+=.5
			told=bots.map(func(b): return Mind.blocks(b,Mind.groups(b)))
	Bot.mute=false
	var list=sim.units.values()
	list.sort_custom(func(a,b): return a.id<b.id)
	var out={"clock":snappedf(sim.clock,.001),"units":list.map(func(u): return "%d %s %s %.3f"%[u.id,u.kind,u.pos(),u.body.hp if u.combat() else u.hp_left]),
		"orders":bots.map(func(b): return str(b.log)),"purses":sim.purses.map(func(p): return snappedf(p.minerals,.01)),"told":told}
	s.finish()
	await process_frame
	await process_frame
	return out

func go():
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	dev=shell.dev
	ok("the window is there",dev!=null)
	if dev==null:
		print("END PASS ",passed," BAD ",failed)
		quit(1)
		return
	await frames(3)
	ok("closed on its own",not dev.open and dev.panel.chip)
	# "check_dev stand": the viewing platform alone; "check_dev main": all but it. One run of everything takes too long.
	var part:="" if OS.get_cmdline_user_args().is_empty() else str(OS.get_cmdline_user_args()[0]).strip_edges()
	if part=="stand":
		await stand_checks()
		print("END PASS ",passed," BAD ",failed)
		quit(1 if failed else 0)
		return
	await shell.begin()
	await frames(10)
	ok("closed in a match",not dev.panel.visible)
	var s=shell.session
	var sim=s.sim
	dev.act("window")
	await frames(3)
	ok("opens",dev.panel.visible)
	for t in dev.tabs():
		dev.act("tab:"+t[0])
		await frames(2)
		ok("section %s has its rows"%t[1],not dev.rows().is_empty() and dev.panel.texts.size()>3)

	# ---------- the pause with no menu ----------
	await seconds(1.)
	dev.act("freeze")
	await frames(3)
	var clock=sim.clock
	var was=places()
	var eye:Vector3=s.cam.focus
	s.cam.goal+=Vector3(9,0,6)
	await seconds(1.)
	ok("frozen: the clock stands",sim.clock==clock,"%.3f %.3f"%[clock,sim.clock])
	ok("frozen: nothing moves",places()==was)
	ok("frozen: time of the engine stands",Engine.time_scale==0.)
	ok("frozen: the camera flies",s.cam.focus.distance_to(eye)>3.,"%.1f m"%s.cam.focus.distance_to(eye))
	var army=sim.units_of(sim.player).filter(func(u): return u.combat())
	s.selection.set_units(army)
	var told=s.controls.issue(army,{"type":"move","point":army[0].pos()+Vector2(5,5)},false)
	ok("frozen: selects, gives no order",s.selection.picked.size()==army.size() and told.done.is_empty() and told.reason.begins_with("Пауза"),told.reason)
	dev.act("frame")
	await frames(2)
	ok("one frame is one step",absf(sim.clock-clock-sim.TICK)<.001,"%.4f"%(sim.clock-clock))
	dev.act("freeze")
	await seconds(.5)
	ok("goes on",sim.clock>clock+.3 and Engine.time_scale==1.)
	ok("pause, camera and frame leave the match counted",not shell.cheated)

	# ---------- speed ----------
	for q in [[5,4.],[1,.25],[0,.1]]:
		dev.act("speed:%d"%q[0])
		await seconds(.3)
		clock=sim.clock
		var from=Time.get_ticks_usec()
		await seconds(2.)
		var got=(sim.clock-clock)/((Time.get_ticks_usec()-from)/1e6)
		ok("speed ×%s is real"%q[1],absf(got-q[1])<q[1]*.2,"measured ×%.2f, shown ×%.2f"%[got,dev.real_speed])
	ok("speed spoils the count",shell.cheated)
	dev.act("speed:3")
	await frames(3)
	ok("back to ×1",Engine.time_scale==1. and not sim.steady)

	# ---------- live mouse and keys ----------
	await live_events()

	# ---------- the passport ----------
	await passport_checks()

	# ---------- the thoughts in a match of your own ----------
	var spoiled=shell.cheated
	shell.cheated=false
	dev.act("tab:bots")
	dev.act("thoughts")
	await frames(5)
	ok("thoughts in your own match spoil the count",dev.thoughts and shell.cheated)
	ok("thoughts: blocks of the foe",dev.rows().filter(func(q): return q[0]=="mind").size()==5,str(dev.rows().map(func(q): return q[0])))
	dev.act("thoughts")
	shell.cheated=spoiled

	# ---------- the open map ----------
	var foe=sim.bases[1-sim.player]
	await frames(5)
	ok("the foe is in the fog",not foe.body.visible)
	dev.act("eyes")
	await frames(5)
	ok("opened: the foe is drawn and picked",foe.body.visible and s.controls.pick.shown(foe,sim.player))
	ok("opened: the rules see no more",not sim.visible_to(sim.player,foe))
	dev.act("eyes")
	await frames(5)
	ok("closed again",not foe.body.visible and not sim.eyes_open and world.cam.compositor!=null)

	# ---------- the light: day and night by the buttons of the window ----------
	dev.act("tab:time")
	ok("weather: none in the game, the window says so",dev.rows().any(func(r): return r[0]=="text" and r[1]==dev.NO_WEATHER))
	ok("light: three buttons",sim.day!=null and dev.rows().any(func(r): return r[0]=="keys" and r[2].any(func(k): return k[0]=="light:night")))
	var own:float=sim.day.hour()
	dev.act("light:night")
	await frames(5)
	ok("light: night",sim.daylight==0. and sim.day.title()=="Ночь","daylight %.2f"%sim.daylight)
	dev.act("freeze")
	dev.act("light:day")
	await frames(5)
	ok("light: day, also while the world stands",sim.daylight==1.,"daylight %.2f"%sim.daylight)
	dev.act("freeze")
	dev.act("light:cycle")
	await frames(5)
	ok("light: the hours of the match go on",sim.day.mode=="cycle" and sim.day.hour()>own-.001 and sim.day.hour()<own+3. and absf(sim.daylight-sim.day.daylight())<.001,"hour %.2f -> %.2f, daylight %.2f"%[own,sim.day.hour(),sim.daylight])

	# ---------- money ----------
	dev.side=sim.player
	var p=sim.purses[sim.player]
	var had=[p.minerals,p.elements,p.supply()]
	dev.act("money:minerals")
	dev.act("money:elements")
	dev.act("money:energy")
	ok("a thousand of each",absf(p.minerals-had[0]-1000.)<30. and p.elements-had[1]>=999. and p.supply()==had[2]+1000,str([p.minerals,p.elements,p.supply()]))
	dev.act("money:full")
	ok("full store",p.minerals>=99999. and p.elements>=99999.)

	# ---------- tanks by hand ----------
	var hq=sim.bases[sim.player]
	var spot:Vector2=sim.open_spot(hq.at+hq.get_meta("front")*24.)
	var count=sim.units.size()
	dev.hull="wasp"
	dev.gun="smoky"
	dev.mod=1
	ok("a tank is put",dev.place(spot) and sim.units.size()==count+1,dev.said)
	var made=sim.units.values().filter(func(u): return u.kind=="tank" and u.pos().distance_to(spot)<.5)
	ok("it stands where clicked, M1",made.size()==1 and made[0].body.hull_mod==1 and made[0].body.turret_mod==1)
	var wet=null
	for x in range(-100,101,4):
		for z in range(-100,101,4):
			if wet==null and sim.fleet.water.at(Vector2(x,z)): wet=Vector2(x,z)
	ok("not in water",wet!=null and not dev.place(wet),dev.said)
	ok("not on a house",not dev.place(hq.at),dev.said)
	var solid=null
	for x in range(-100,101,2):
		for z in range(-100,101,2):
			var at=Vector2(x,z)
			if solid==null and sim.field.space(at)<=.1 and not sim.fleet.water.at(at) and at.distance_to(hq.at)>30.: solid=at
	ok("not on a wall",solid!=null and not dev.place(solid),dev.said)
	dev.hull="hunter"
	var lift=load("res://rts/economy.gd").lifted
	load("res://rts/economy.gd").lifted=1            # a level above the ceiling of the build
	ok("above the ceiling of the build a tank is not put",not dev.place(sim.open_spot(hq.at+hq.get_meta("front")*40.)),dev.said)
	load("res://rts/economy.gd").lifted=lift
	dev.hull="wasp"
	count=sim.units.size()
	s.selection.set_units(made)
	dev.act("delete")
	await seconds(.5)
	ok("the picked one is taken out",sim.units.size()==count-1,"%d %d"%[count,sim.units.size()])

	# ---------- not counted ----------
	var matches=shell.profile.matches
	shell.finish(true,"проверка")
	ok("a touched match is not counted",shell.profile.matches==matches and shell.screens.result.text.ends_with("не в зачёт"))
	await shell.begin()
	await frames(5)
	ok("a new match is clean",not shell.cheated and not shell.session.sim.eyes_open and Engine.time_scale==1.)
	shell.finish(true,"проверка")
	ok("a clean match is counted",shell.profile.matches==matches+1)

	# ---------- another side ----------
	await seat_checks()

	# ---------- bot against bot ----------
	dev.levels=["medium","easy"]
	dev.map_id="duel"
	await dev.bot_match()
	await frames(5)
	s=shell.session
	sim=s.sim
	ok("bot match: watched",dev.observer and shell.cheated and sim.eyes_open)
	var bots=sim.parts.filter(func(x): return x.get_script()!=null and x.get_script().resource_path.ends_with("bot/bot.gd"))
	ok("two bots play",bots.size()==2,str(bots.size()))
	var mine=sim.units_of(0).filter(func(u): return u.combat())
	ok("no orders from the watcher",s.controls.issue(mine,{"type":"stop"},false).done.is_empty())
	ok("the lobby is as it was",shell.lobby.seats[0].who=="you" and shell.lobby.seats[1].who=="medium",str(shell.lobby.seats.map(func(q): return q.who)))
	ok("bot match: all at once, the thoughts hidden until asked for",dev.eyes<0 and not dev.thoughts)
	dev.act("thoughts")
	dev.act("watch:1")
	await frames(5)
	ok("the other side is watched",s.selection.team==1 and s.controls.team==1)
	dev.act("speed:5")
	await seconds(5.)
	ok("both bots give orders",bots.size()==2 and bots.all(func(b): return b.count>0),str(bots.map(func(b): return b.count)))
	dev.act("speed:6")
	var began=Time.get_ticks_usec()
	var clock_=sim.clock
	await seconds(3.)
	var rate=(sim.clock-clock_)/((Time.get_ticks_usec()-began)/1e6)
	ok("speed ×8 is faster than ×4",rate>4.5,"measured ×%.2f"%rate)
	dev.act("speed:3")

	# ---------- through the eyes of a side ----------
	dev.act("freeze")
	for team in [1,0]:
		dev.act("watch:%d"%team)
		await frames(5)
		var sight=shell.sight
		var known=sight.view.vision.remembered(team)
		var wrong=sim.units.values().filter(func(u): return u.body.visible!=(true if not sim.hostile(team,u.team) else known.has(u.id) if u.building() else sight.senses.sees(team,u)))
		var hidden=sim.units.values().filter(func(u): return not u.body.visible).size()
		ok("eyes of side %d: its fog"%team,not sim.eyes_open and sight.me==team and sight.view.side==team and sim.player==team and wrong.is_empty() and hidden>0,"wrong %d, hidden %d"%[wrong.size(),hidden])
	dev.act("watch:all")
	await frames(5)
	ok("all at once: everything is drawn",sim.eyes_open and sim.units.values().all(func(u): return u.body.visible))

	# ---------- the thoughts and the lines ----------
	dev.act("tab:bots")
	dev.act("lines")
	await frames(5)
	ok("lines: squads on the field",dev.lines.visible and dev.lines.shapes().size()>0,str(dev.lines.shapes().map(func(q): return q.words)))
	ok("lines: of both bots",dev.cache.groups.size()==2)
	var mind_rows=dev.rows().filter(func(q): return q[0]=="mind")
	ok("thoughts: in the window",mind_rows.size()==5 and dev.panel.texts.any(func(t): return t[1].begins_with("Деньги")))
	ok("thoughts: the window stays on the screen",dev.panel.position.y+dev.panel.size.y<=1080.,"%.0f"%(dev.panel.position.y+dev.panel.size.y))
	ok("thoughts: nothing is cut off",not dev.panel.texts.any(func(t): return t[1].begins_with("… дальше")))
	for q in mind_rows: print("  | ",q[1],": ","; ".join(q[2]))

	dev.act("settings")
	await frames(3)
	ok("new match rows open: the thoughts make room",dev.rows().filter(func(q): return q[0]=="mind").is_empty() and not dev.panel.texts.any(func(t): return t[1].begins_with("… дальше")) and dev.panel.position.y+dev.panel.size.y<=1080.)
	dev.act("settings")

	# ---------- to the fight ----------
	dev.fights.cells={}
	var a:Vector2=sim.bases[0].at.lerp(sim.bases[1].at,.35)
	var b:Vector2=sim.bases[0].at.lerp(sim.bases[1].at,.7)
	for i in 10: dev.fights.on_alarm(0,a,"Нас атакуют")
	for i in 3: dev.fights.on_alarm(1,b,"Ломают завод")
	dev.fights.on_alarm(1,b+Vector2(60,0),"Радар: противник на подходе")
	s.cam.look_at_point(sim.bases[0].at,true)
	var aim=func()->Vector2: return Vector2(s.cam.goal.x,s.cam.goal.z)
	var far=aim.call().distance_to(a)
	dev.act("fight")
	ok("fight: the hottest first",dev.said=="Бой 1 из 2",dev.said)
	await seconds(1.5)
	ok("fight: the camera went there",aim.call().distance_to(a)<minf(12.,far*.5),"%.1f of %.1f m"%[aim.call().distance_to(a),far])
	dev.act("fight")
	await seconds(1.5)
	ok("fight: pressed again, the next one",dev.said=="Бой 2 из 2" and aim.call().distance_to(b)<12.,"%s %.1f m"%[dev.said,aim.call().distance_to(b)])
	dev.fights.cells={}
	dev.act("fight")
	ok("fight: none is said so",dev.said=="Боя сейчас нет",dev.said)
	dev.act("lines")
	dev.act("freeze")

	# ---------- the mark ----------
	var dir=ProjectSettings.globalize_path("user://dev_check")
	OS.set_environment("RTS_MARKS",dir.path_join("метки"))
	Journal.begin(self,shell,dir.path_join("журнал"))
	await frames(5)
	dev.act("watch:0")
	dev.act("mark")
	await frames(5)
	clock=sim.clock
	await seconds(.5)
	ok("mark: the world stands while typing",dev.mark.typing and sim.clock==clock and s.controls.deaf)
	dev.mark.edit.text="башня висит"
	dev.mark.save()
	var at=dir.path_join("метки").path_join(dev.mark.last)
	var want=["кадр_с_интерфейсом.png","кадр_без_интерфейса.png","метка.txt","журнал_30с.txt"]
	ok("mark: every file",dev.mark.last!="" and want.all(func(f): return FileAccess.file_exists(at.path_join(f))),str(DirAccess.get_files_at(at)))
	var text=FileAccess.get_file_as_string(at.path_join("метка.txt"))
	var need=["башня висит","карта: duel","время партии","камера","под курсором","скорость кадра","сборка"]
	ok("mark: the words and the place",need.all(func(w): return w in text))
	ok("mark: the journal",FileAccess.get_file_as_string(at.path_join("журнал_30с.txt")).length()>100)
	await frames(3)
	ok("mark: the match goes on",not dev.frozen and not s.controls.deaf)
	if Journal.live!=null:
		var log=Journal.live
		log.close()
		log.queue_free()

	# ---------- the viewing platform ----------
	if part!="main": await stand_checks()

	# ---------- without the folder ----------
	var users=[]
	for f in scripts("res://"):
		if not f.begins_with("res://rts/dev/") and not f.ends_with("tests/dev_test.gd") and "rts/dev/" in FileAccess.get_file_as_string(f): users.append(f)
	ok("only the shell calls the folder, and it looks first",users==["res://rts/ui/shell.gd"] and not "preload(\"res://rts/dev" in FileAccess.get_file_as_string(users[0]),str(users))

	# ---------- ×4 is the same match ----------
	shell.open_menu()
	await frames(3)
	var plain=await bots_played(false)
	var watched=await bots_played(true)
	ok("a minute of two bots, watched or not, is the same",plain.units==watched.units and plain.orders==watched.orders and plain.purses==watched.purses and plain.clock==watched.clock,"clock %s %s, units %d %d, orders %d %d"%[plain.clock,watched.clock,plain.units.size(),watched.units.size(),plain.orders[0].length(),watched.orders[0].length()])
	ok("thoughts have something to say",watched.told.size()==2 and watched.told.all(func(t): return t.size()==5 and t.all(func(q): return not q[1].is_empty())))
	for t in watched.told: for q in t: print("  | ",q[0],": ","; ".join(q[1]))
	var one=await played(1)
	var four=await played(4)
	ok("10 s at ×4 give the state of ×1",one==four and one[0]==600,"ticks %d %d, clock %s %s, units %d %d"%[one[0],four[0],one[1],four[1],one[2].size(),four[2].size()])
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

func scripts(dir:String)->Array:
	var out=[]
	for f in DirAccess.get_files_at(dir): if f.ends_with(".gd"): out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and not d in ["_work","assets","cache"]: out.append_array(scripts(dir.path_join(d)))
	return out
