extends CanvasLayer
# The game screen, variant "Corners": owns the plates, lays them out, hands them the state, sends commands.
# hud.start(session,sight) in a match. For pictures and checks: hud.mock=<state>, hud.sender=<callable>.
const Look=preload("res://rts/ui/skin.gd")
const Pane=preload("res://rts/ui/pane.gd")
const Bars=preload("res://rts/ui/bars.gd")
const Actions=preload("res://rts/ui/actions.gd")
const Card=preload("res://rts/ui/card.gd")
const Minimap=preload("res://rts/ui/minimap.gd")
const Podium=preload("res://rts/ui/podium.gd")
const Feed=preload("res://rts/ui/feed.gd")
const MARGIN=12.                       # between the plates and the rim of the screen
const ALLY=Color(1,1,1,.95)            # the rim of an ally's dot on the small map
const DEPOSITS={"tiny":"Крошечная залежь","small":"Малая залежь","medium":"Средняя залежь","large":"Большая залежь","huge":"Огромная залежь","endless":"Бесконечная залежь"}
var session
var sight                              # fog_view.gd of the match or null
var k=1.
var zoom=1.                            # the player's own scale of the interface
var labels=false                       # Alt is held
var motion=true                        # plates glide, numbers count
var state={}
var mock=null                          # a made-up state instead of the running one
var sender:Callable                    # who gets the commands, controls.command by default
var root=Control.new()
var resources=Bars.Resources.new()
var corner=Bars.Corner.new()
var groups=Bars.Groups.new()
var care=Bars.Care.new()               # who stands idle
var yards=preload("res://rts/ui/yards.gd").new()    # own factories and laboratories, what they make and how long
var minimap=Minimap.new()
var card=Card.new()
var actions=Actions.new()
var lab=preload("res://rts/ui/lab.gd").new()       # the laboratory instead of the middle plate
var pace=preload("res://rts/ui/pace.gd").new()
var fit=preload("res://rts/ui/fit.gd").new()
var goals=preload("res://rts/ui/goals.gd").new()    # three lines of the first match
var guide=false                        # whether they are shown, set by shell.gd before start()
const Objects=preload("res://rts/ui/objects.gd")
var places=Objects.Places.new()        # the objects with buffs on the flanks
var works=Objects.Works.new()          # the buffs that work now, ours and the enemies'
var alarm=Bars.Chip.new()
var warning=Bars.Chip.new()
var boom=Bars.Chip.new()               # the own reactor burns: how long till the blast
var message=Bars.Chip.new()
var mode=Bars.Chip.new()
const NEWS=2.6                         # seconds a finished tank is told; the clock waits while a hint is open
var dones=[Bars.Chip.new(),Bars.Chip.new(),Bars.Chip.new()]      # tanks that have left the factory, one above another
var done=dones[0]
var news=[]                            # [{data, left, pane}], the oldest first
var hint=Bars.Tip.new()
var hint_of=null                       # the plate whose hint is open
var podium=Podium.new()
var panes=[]
var said=""                            # own short message
var said_until=0
var ore=null                           # deposit that was clicked
var press=Vector2.INF
var screen=Vector2.ZERO
var dirty=true
var wait=0.
var time=0.
var spent=0                            # microseconds of the last frame, for the bench

func start(the_session,view=null):
	session=the_session
	sight=view
	layer=5
	Look.dress(session.sim.sides.map(func(q): return q.faction),session.selection.team)
	lab.chosen=session.controls.lab_chosen          # a letter of the keyboard raises a branch as a click does
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(root)
	add_child(podium)
	panes=[resources,corner,groups,minimap,card,actions,alarm,warning,boom,message,mode]+dones+[care,yards,goals,places,works,lab,pace,fit,hint]
	for p in panes:
		p.hud=self
		p.visible=false
	for p in panes: root.add_child(p)
	minimap.setup(session.stage.map,sight)
	session.controls.shut=lower
	minimap.visible=true
	sender=session.controls.command
	session.ui.changed.connect(func(_s): dirty=true)
	session.selection.changed.connect(func(): if not session.selection.picked.is_empty(): ore=null)
	session.sim.unit_added.connect(func(u): if u.team==session.selection.team and u.kind=="tank" and session.sim.clock>1.: ready_made(u))
	podium.ready_picture.connect(func():
		card.queue_redraw()
		yards.queue_redraw()
		actions.queue_redraw())
	listen()
	layout()
	refresh()

# Everything stands where it goes at once: for pictures and checks.
func settle():
	for p in panes: p.settle()

func ready_made(u):
	var data={"icon":"check","photo":["hull_"+u.body.hull_type],"text":Feed.UiState.Names.agree(u.body.hull_type,"Готов ","Готова ","Готово ","Готовы ")+Feed.UiState.HULLS[u.body.hull_type]+" + "+Feed.UiState.GUNS[u.body.turret_type],"act":func(_e): if is_instance_valid(u.body) and u.alive: look(u.pos()),"title":"Показать"}
	add_news(data,NEWS)

# Something has happened in the laboratory: a line that leads there.
func listen(): if session.ui.tech() and not session.ui.tech().event.is_connected(on_tech): session.ui.tech().event.connect(on_tech)
func on_tech(team:int,what:String,id:String):
	if team!=session.selection.team or session.ui.tech()==null: return
	var it=session.ui.tech().view(team).items.get(id)
	if it: tell_tech(what,it)
func tell_tech(what:String,it:Dictionary):
	add_news({"icon":"ready","photo":[Feed.Study.portrait(it)],"text":Feed.Study.news(what,it),"title":"Открыть лабораторию","act":func(_e): to_lab(it.of,it.section)},NEWS*2.)

func add_news(data:Dictionary,seconds:float):
	if news.size()==dones.size(): news.pop_front()
	var free=dones.filter(func(p): return not news.any(func(q): return q.pane==p))[0]
	news.append({"data":data,"left":seconds,"pane":free})
	dirty=true

# ---------- layout ----------
func layout():
	screen=root.get_viewport_rect().size
	k=minf(screen.y/1080.,screen.x/1500.)*zoom
	for p in panes:
		if p.visible: p.measure()
		p.queue_redraw()
	minimap.fit()
	arrange()

func arrange():
	var s=screen/k-Vector2(MARGIN,MARGIN)
	resources.put(Vector2(s.x-resources.units.x,MARGIN))
	corner.put(Vector2(MARGIN,MARGIN))
	care.put(Vector2(MARGIN,MARGIN+corner.units.y+8))
	goals.put(Vector2(MARGIN,MARGIN+corner.units.y+8+(care.units.y+8 if care.visible else 0.)))
	objects_place(s)
	minimap.put(Vector2(MARGIN,s.y-minimap.units.y))
	groups.put(Vector2(MARGIN,s.y-minimap.units.y-8-groups.units.y))
	actions.put(s-actions.units)
	# the middle plate keeps to the middle but never slides under its neighbours
	var from=MARGIN+minimap.units.x+8
	var to=s.x-actions.units.x-8
	# the row of houses stands between the small map and the middle plate; on a narrow screen it gives way to that one
	var middle:float=lab.units.x if lab.visible else (card.units.x if card.visible else 0.)
	yards.visible=yards.shown() and to-from-yards.units.x-8>=middle
	if yards.visible:
		yards.put(Vector2(from,s.y-yards.units.y))
		from+=yards.units.x+8
	card.put(Vector2(clampf(s.x*.5-card.units.x*.5,from,maxf(from,to-card.units.x)),s.y-card.units.y))
	beside(alarm,Vector2(MARGIN+(groups.units.x+8 if groups.visible else 0.),s.y-minimap.units.y-8-alarm.units.y))
	beside(warning,Vector2(s.x-warning.units.x,MARGIN+resources.units.y+8),false)
	beside(boom,Vector2(s.x-boom.units.x,MARGIN+resources.units.y+8+(warning.units.y+6 if warning.visible else 0.)),false)
	var foot=s.y-(actions.units.y+8 if actions.visible else 0.)
	for p in [pace,fit]:
		if not p.visible: continue
		p.put(Vector2(s.x-p.units.x,foot-p.units.y))
		foot-=p.units.y+8
	# the plate of the laboratory stands in the middle, on a narrow screen above its neighbours
	var lab_top=s.y-lab.units.y
	if to-from<lab.units.x: lab_top=minf(foot,s.y-minimap.units.y-8-(groups.units.y+8 if groups.visible else 0.))-lab.units.y
	if lab.visible: lab.put(Vector2(clampf(s.x*.5-lab.units.x*.5,MARGIN if to-from<lab.units.x else from,maxf(from,to-lab.units.x)),lab_top))
	for q in news: if q.pane.visible: foot=beside(q.pane,Vector2(s.x-q.pane.units.x,foot-q.pane.units.y))-6
	var y=lab_top-8 if lab.visible else s.y-(card.units.y+8 if card.visible else 0.)
	for c in [message,mode]:
		if not c.visible: continue
		y-=c.units.y
		y=beside(c,Vector2(s.x*.5-c.units.x*.5,y))-6

# The objects stand in the middle of the upper edge between the clock and the money; what works now hangs under them.
func objects_place(s:Vector2):
	var from=MARGIN+corner.units.x+8
	var to=s.x-resources.units.x-8
	var y=MARGIN
	if places.visible:
		var n:int=places.data.list.size()
		var tight:bool=n>2 or n*places.CELL+6>to-from
		if tight!=places.tight:
			places.tight=tight
			places.measure()
			places.queue_redraw()
		if places.units.x>to-from: y=MARGIN+resources.units.y+8
		places.put(Vector2(clampf(s.x*.5-places.units.x*.5,from,maxf(from,(to if y==MARGIN else s.x)-places.units.x)),y))
		y+=places.units.y+6
	if not works.visible: return
	y=maxf(y,MARGIN+resources.units.y+8 if works.units.x>to-from else y)
	var mid:float=(places.home.x/k+places.units.x*.5 if places.visible else s.x*.5)-works.units.x*.5
	# on a narrow screen what is told on the left reaches under the objects: the buffs keep to the right of it
	for p in [care,goals]:
		if p.visible and p.home.y/k<y+works.units.y+8 and p.home.y/k+p.units.y+8>y: from=maxf(from,p.home.x/k+p.units.x+8)
	works.put(Vector2(clampf(mid,from,maxf(from,s.x-works.units.x)),y))
	# no room beside: the goals go under them
	if goals.visible and from+works.units.x>s.x: goals.put(Vector2(MARGIN,maxf(goals.home.y/k,y+works.units.y+8)))

# Puts a message where it belongs, or beyond the open hint when that lies there: above it, or below. Returns its top.
func beside(p,at:Vector2,up:=true)->float:
	if hint.visible and hint_of!=p:
		var h=Rect2(hint.home/k,hint.units)
		if h.grow(6.).intersects(Rect2(at,p.units)): at.y=h.position.y-8-p.units.y if up else h.end.y+8
	p.put(at)
	return at.y

# ---------- the state ----------
func refresh():
	dirty=false
	state=Feed.complete(mock.duplicate()) if mock!=null else Feed.live(session.ui.state,session.sim,session.selection,session.controls)
	if mock==null and state.deposit==null and ore!=null and state.selected.is_empty():
		state.deposit=deposit()
		state.card=Feed.card(state)
	var looks:bool=state.get("watching",false)
	resources.feed(null if looks else {"tier":state.tier,"minerals":state.minerals if state.get("paid_mods",false) else floori(state.minerals),"elements":state.elements if state.get("paid_mods",false) else floori(state.elements),"paid_mods":state.get("paid_mods",false),"lab_tiers":state.get("lab_tiers",false),"energy":state.energy,"raw":state.raw})
	corner.feed({"clock":Look.clock(state.clock),"day":hours()})
	groups.feed(state.groups)
	care.feed(state.care)
	yards.feed(state.yards)
	if guide and mock==null and not looks: goals.renew(session.sim,session.selection.team)
	else: goals.feed(mock.get("goals") if mock!=null else null)
	places.feed({"list":state.objects.places})
	works.feed({"list":state.objects.works})
	minimap.queue_redraw()
	card.feed(state.card)
	lab.feed(null if looks else state.lab)
	pace.feed(null if looks else state.pace)
	fit.feed(null if looks else state.fit)
	podium.motion=motion
	podium.alive=state.card!=null and state.card.kind=="factory"
	if podium.alive: podium.put(state.factory.choice.hull,state.factory.choice.gun,state.factory.choice.get("hull_mod",0),state.factory.choice.get("gun_mod",0))
	var a={"commands":state.commands,"factory":null,"queue":[]}
	if state.card and state.card.kind=="factory":
		var u=state.selected[0]
		if state.factory.get("level",0)>0:
			for picked in state.selected:
				if picked.kind=="factory" and picked.get("active",false):
					u=picked
					break
		a.merge({"factory":{"queue":state.factory.queue,"queue_max":state.factory.queue_max},"title":("Завод T%d"%state.factory.level if state.factory.get("level",0)>0 else "Завод")+(" ×%d"%state.selected.size() if state.selected.size()>1 else ""),"hp":u.hp,"max_hp":u.max_hp},true)
	elif state.card and state.card.kind=="hq": a.queue=state.hq.get("queue",[])
	elif state.card and state.card.kind=="building" and state.get("post"): a.queue=state.post.queue
	if state.lab: a.queue=state.get("lab_queue",[])
	actions.feed(null if looks else a)
	# a hint goes with its plate
	if looks and hint.visible and hint_of in [resources,actions,goals,care,warning]: hint.feed(null)
	var last=latest()
	alarm.feed({"icon":"alert","text":last.text,"tint":Look.ENERGY,"key":"Пробел","wide":22.,"title":"К месту тревоги","act":func(_e): look(last.point)} if last else null)
	warning.feed({"icon":"energy","text":state.warning,"tint":Look.ENERGY,"title":"Показать, что стоит","act":func(_e): stalled()} if state.warning else null)
	var b=state.get("blast")
	boom.feed({"photo":["reactor"],"face":"boom%s"%b.soon,"text":("Взрыв через %d с: уводи машины" if b.soon else "Реактор горит, взрыв через %d с")%ceili(b.left),"tint":HOT if b.soon else Look.ENERGY,"title":"Показать реактор","act":func(_e): look(b.at)} if b else null)
	if mock==null: rivals_fire()
	var words=said if Time.get_ticks_msec()<said_until else state.message
	var note={"icon":"alert","text":words,"tint":Look.ENERGY}
	var where=session.ui.get("message_at") if words!=said and mock==null else null
	if where is Vector2 and where.is_finite(): note.merge({"title":"Показать","act":func(_e): look(where)})
	var sign_=state.objects.get("told","") if words else ""
	if sign_: note.merge({"icon":"buff_"+sign_,"tall":46.,"tint":Look.own() if words.begins_with("Объект ваш") or words.begins_with("Объект в центре") or words.begins_with("Союзник") else Objects.BAD},true)
	message.feed(note if words else null)
	mode.feed({"icon":{"attack_move":"attack","place":"build"}.get(state.mode,state.mode),"text":"Выбери, "+state.mode_text,"key":"Esc — отмена"} if state.mode and state.mode_text else null)
	tell()

const HOT=Color("ff7a4d")
# A rival's reactor that has come into sight burning: said once.
var burning={}
func rivals_fire():
	var sim=session.sim
	for id in burning.keys(): if not sim.units.has(id): burning.erase(id)
	for u in sim.units.values():
		if u.kind!="reactor" or burning.has(u.id) or not sim.hostile(session.selection.team,u.team) or not sim.works.late.drive.burning(u) or not sim.seen(session.selection.team,u): continue
		burning[u.id]=true
		add_news({"photo":["reactor"],"text":"У врага горит реактор: скоро взрыв","title":"Показать","act":func(_e): look(u.at)},NEWS*2.)

func tell():
	for p in dones:
		var mine=news.filter(func(q): return q.pane==p)
		p.feed(mine[0].data if mine else null)
	arrange()

# The hour for the plate with the clock. Null while there is no match to ask.
func hours():
	if session==null or session.sim==null or session.sim.day==null: return null
	var d=session.sim.day
	var left=d.left()
	var dark:bool=d.dark()
	var eyes=roundi(d.factor()*100.)
	return {"dark":dark,"low":not dark and d.daylight()<1.,"left":Look.clock(left) if left<INF else "","soon":not dark and left<=float(d.rules.warning),
		"title":d.title()+("" if left==INF else (", до рассвета " if dark else ", до ночи ")+Look.clock(left)),
		"more":"Обзор как обычно" if eyes>=100 else "Обзор машин и зданий %d%% от дневного. Дальность пушек прежняя. Выстрел выдаёт стрелка"%eyes}

func latest():
	return Feed.UiState.chief(state.alerts,state.clock,Feed.UiState.TOLD)

func deposit():
	var works=session.sim.get("works")
	if works:
		var d=works.deposits.at(ore.at)
		if d==null:
			ore=null
			return null
		return {"title":DEPOSITS.get(d.klass,"Залежь"),"left":d.left,"full":d.full,"endless":d.endless,"busy":d.users.size(),"slots":works.deposits.slots(d)}
	var klass=ore.node.klass if is_instance_valid(ore.node) else ""
	return {"title":DEPOSITS.get(klass,"Залежь"),"left":0,"full":0,"endless":klass=="endless"}

# ---------- every frame ----------
func _process(dt):
	var from=Time.get_ticks_usec()
	time+=dt
	wait-=dt
	if not visible: return
	if root.get_viewport_rect().size!=screen: layout()
	# what has not been read yet waits while the player reads a hint
	if hint.visible:
		if not session.sim.paused and session.sim.clock<session.ui.message_time: session.ui.message_time+=dt
	elif news:
		for q in news: q.left-=dt
		if news.any(func(q): return q.left<=0.):
			news=news.filter(func(q): return q.left>0.)
			tell()
	if dirty and (mock==null or state.is_empty()): refresh()
	if wait<=0.:
		wait=.1
		dots()
	var posts=session.sim.get("posts")
	if posts: minimap.hear(posts.blips_of(session.selection.team),session.sim.clock,float(session.sim.traits.rule("radar").keep),posts.tally_of(session.selection.team))
	minimap.follow(session.cam,time)
	spent=Time.get_ticks_usec()-from

func dots():
	var sim=session.sim
	var team=session.selection.team
	var list=[]
	for o in session.stage.map.ores:
		if o.gone or (sight and not sight.vision.explored_at(team,o.at)): continue
		list.append([o.at,"core" if is_instance_valid(o.node) and o.node.klass=="endless" else "ore",Look.MINERAL])
	var ghosts=sight.vision.remembered(team) if sight and not sim.eyes_open else {}
	for id in ghosts: list.append([ghosts[id].pos,"building",Look.coat(ghosts[id].team)])
	var coats:Array=range(sim.sides.size()).map(func(n): return Look.coat(n))
	var foes:Array=range(sim.sides.size()).map(func(n): return sim.hostile(team,n))
	var house:Color=Look.own().lightened(.12)
	var mine:Color=Look.own().lightened(.5)
	for u in sim.units.values():
		var n:int=u.team
		if u.m==null:
			if n==team: list.append([u.at,"building",house])
			elif not foes[n]: list.append([u.at,"building",coats[n],ALLY])
			elif not sight or sim.eyes_open: list.append([u.at,"building",coats[n]])
		elif n==team: list.append([u.m.p,"unit",mine])
		# an ally wears a white rim, a rival the dark one
		elif not foes[n]: list.append([u.m.p,"unit",coats[n],ALLY])
		elif sim.seen(team,u): list.append([u.m.p,"unit",coats[n]])
	var last=latest() if state else null
	minimap.renew(list,last.point if last else null)
	var circles=[]
	for u in session.selection.picked:
		if u.alive and u.kind=="radar" and u.team==team: circles.append([u.at,sim.posts.ring(u)])
	var placing:Array=session.ghost.reach_at
	if not placing.is_empty() and placing[0]=="radar": circles.append([sim.works.build.centre(placing[1]),sim.posts.ring()])
	minimap.hearing(circles)
	minimap.show_objects(state.objects.places if state else [])

# ---------- what the plates ask for ----------
func send(id:String,queued:bool):
	sender.call(id,queued)
	if mock==null and session: session.ui.refresh()      # the answer is seen at once
func group(n:int,ctrl:bool,shift:bool): session.controls.group(n,ctrl,shift)
# A press on "who stands idle": the next one of them is selected and shown.
var turn={}
func care_for(q:Dictionary):
	if mock!=null: return
	var list=q.units.filter(func(id): return session.sim.units.has(id)).map(func(id): return session.sim.units[id])
	if list.is_empty(): return
	if q.id=="ready":
		session.selection.set_units(list)
		look(list[0].pos())
		return
	turn[q.id]=turn.get(q.id,-1)+1
	var u=list[turn[q.id]%list.size()]
	session.selection.set_units([u])
	if u.kind=="laboratory": look_above(u.at)
	else: look(u.at if u.building() else u.pos())
# A press on a house of the row: it is picked; picked already, the camera goes there.
func pick_house(id:int):
	if mock!=null or not session.sim.units.has(id): return
	var u=session.sim.units[id]
	if session.selection.picked!=[u]: session.selection.set_units([u])
	elif u.kind=="laboratory": look_above(u.at)
	else: look(u.at)
# Esc: the raised branch of the laboratory lies down before the plate goes, and the plate of a deposit goes. True when there was one.
func lower()->bool:
	if ore!=null:
		ore=null
		dirty=true
		return true
	if not lab.visible or not lab.raised(): return false
	lab.lower()
	return true
# The laboratory with the shortest line, open at this section.
func to_lab(study:String,section:String):
	if mock!=null: return
	var labs=session.sim.units_of(session.selection.team).filter(func(u): return u.kind=="laboratory" and u.progress>=1.)
	if labs.is_empty():
		refuse("Сначала построй лабораторию")
		return
	labs.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
	session.controls.lab_section=section
	if study: lab.chosen[section]=study
	session.selection.set_units([labs[0]])
	session.ui.refresh()
# Not enough energy: the first of the buildings that stand because of it.
func stalled():
	if mock!=null: return
	for u in session.sim.units_of(session.selection.team):
		if u.building() and u.kind in ["factory","separator"]:
			look(u.at)
			return
func pick_type(type:String): session.selection.set_units(session.selection.picked.filter(func(u): return u.type()==type))
func portrait(hull:String,gun:String,hull_mod:int,gun_mod:int,side:int): return podium.portrait(hull,gun,hull_mod,gun_mod,side)
func podium_view()->Texture2D: return podium.stand.get_texture()
func look(p:Vector2): session.cam.look_at_point(p)
func look_above(p:Vector2):
	var foot=1.-(lab.TABS+lab.GOT+lab.TILE+lab.BRANCH+24.+MARGIN)*k/screen.y      # where the plate begins, a part of the screen
	look(p+session.cam.scale(session.cam.goal_size).y*screen.y*(.5-foot*.5)*session.cam.down())
func map_look(p:Vector2): session.cam.look_at_point(p)

# Left click on the map while a command waits for its place.
func map_order(p:Vector2,queued:bool)->bool:
	var c=session.controls
	if not c.mode in ["move","attack_move","patrol"]: return false
	var done=c.order({"type":c.mode,"point":p},queued)
	if done and not queued: c.set_mode("")
	return true
func map_smart(p:Vector2,queued:bool):
	var c=session.controls
	if c.mode:
		c.set_mode("")
		return
	if not session.selection.own(): return
	c.order({"type":"rally" if session.selection.mine().all(func(u): return u.building()) else "move","point":p},queued)

func refuse(reason:String):
	if reason=="": return
	said=reason
	if "минерал" in reason: resources.spark("lack:minerals")
	if "элемент" in reason: resources.spark("lack:elements")
	if "энерги" in reason: resources.spark("lack:energy")
	said_until=Time.get_ticks_msec()+2600
	dirty=true
	if mock!=null: refresh()

# The mouse belongs to the field while a box is being drawn or the map is dragged.
func passing()->bool: return session.controls.press.is_finite() or session.cam.dragging
func covers(p:Vector2)->bool: return visible and panes.any(func(q): return q.visible and q._has_point(p-q.position))

func tip(pane,zone):
	if zone==null or zone.title=="":
		hint.feed(null)
		arrange()
		return
	hint_of=pane
	var lines=[]
	if zone.reason and (zone.off or zone.has("rows")): lines.append([zone.reason,Look.ENERGY])
	if zone.get("more",""): lines.append([zone.more,Look.DIM])
	var price=[]
	var c=zone.get("cost",{})
	for q in [["mineral",state.get("minerals",0)],["element",state.get("elements",0)],["energy",state.energy.supply-state.energy.used if state.get("energy") else INF]]:
		if c.get(q[0],0): price.append([q[0],str(c[q[0]]).trim_suffix(".0").replace(".",",") if state.get("paid_mods",false) and q[0]!="energy" else str(int(c[q[0]])),c[q[0]]>q[1]])
	if c.get("gives",0): price.append(["energy","+%d"%int(c.gives),false])
	if c.get("time",0): price.append(["clock","%d с"%int(c.time),false])
	hint.feed({"title":zone.title,"key":zone.key,"about":zone.get("about",""),"cost":price,"lines":lines,"rows":zone.get("rows",[])})
	var s=screen/k
	var at=pane.position/k+zone.rect.position
	var y=at.y-hint.units.y-8 if at.y>s.y*.35 else at.y+zone.rect.size.y+8
	# over the lower plates it stands above the whole plate and hides no buttons
	if pane in [card,actions,lab,pace,fit,yards]: y=pane.position.y/k-hint.units.y-8
	var x=at.x+zone.rect.size.x*.5-hint.units.x*.5
	if pane in [groups,care,goals]:
		x=(pane.position.x+pane.units.x*k)/k+8
		y=at.y
	hint.put(Vector2(clampf(x,MARGIN,s.x-hint.units.x-MARGIN),clampf(y,MARGIN,s.y-hint.units.y-MARGIN)))
	arrange()

# ---------- input that is not a click on a plate ----------
func _input(e):
	if not visible: return
	if e is InputEventMouseMotion:
		# the edge of the screen scrolls under the plates too, but nothing under them is pointed at
		if covers(e.position):
			session.cam.mouse=e.position
			session.controls.mouse=Vector2(-9999,-9999)
	elif e is InputEventKey and e.keycode==KEY_ALT and not e.echo: show_labels(e.pressed)
func _notification(what):
	if what!=NOTIFICATION_APPLICATION_FOCUS_OUT: return
	show_labels(false)
	for p in panes: p.held=""          # the button of the mouse may come up outside of the window
func show_labels(on:bool):
	if labels==on: return
	labels=on
	for p in panes: p.queue_redraw()

# A click on a deposit shows what is left in it.
func _unhandled_input(e):
	if not visible or not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_LEFT: return
	var c=session.controls
	if e.pressed:
		press=e.position if c.mode=="" else Vector2.INF
		return
	if not press.is_finite() or press.distance_to(e.position)>session.sim.book.select.drag: return
	press=Vector2.INF
	if c.pick.at(e.position,session.selection.team): return
	var p=c.ground_at(e.position)
	if p==null: return
	for o in session.stage.map.ores:
		if o.gone or o.at.distance_to(p)>o.r+1.: continue
		if sight and not sight.vision.explored_at(session.selection.team,o.at): return
		session.selection.clear()
		ore=o
		dirty=true
		return
	if ore!=null:
		ore=null
		dirty=true
