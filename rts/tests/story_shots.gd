extends SceneTree
# Brief 424: the screen of a replay for somebody who watches, with the mouse and the keys; in a window off the screen it takes pictures.
#   godot --path . --resolution 1920x1080 --script rts/tests/story_shots.gd -- <replay> <folder> [minute of the picture of a fight]
# --headless does the same without pictures. Run with APPDATA under D:/Temp: the settings of the game are touched (not saved).
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Viewer=preload("res://rts/replay/viewer.gd")
var shell
var v
var folder:=""
var passed:=0
var failed:=0
var drawn:=DisplayServer.get_name()!="headless"
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func _initialize():
	create_timer(170.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		quit(1))
	go.call_deferred()
func frames(n:int): for i in n: await process_frame
func snap(name_:String):
	if not drawn: return
	await frames(25)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name_+".png"))
	print("SHOT ",name_)
func mouse(at:Vector2,down:bool,pane=null):
	if pane==null: pane=v
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.position=pane.get_global_transform_with_canvas()*(at*v.k())
	e.global_position=e.position
	root.push_input(e,true)
func press(at:Vector2,pane=null):
	mouse(at,true,pane)
	await frames(2)
	mouse(at,false,pane)
	await frames(2)
func move(at:Vector2,pane=null):
	if pane==null: pane=v
	var e:=InputEventMouseMotion.new()
	e.position=pane.get_global_transform_with_canvas()*(at*v.k())
	e.global_position=e.position
	root.push_input(e,true)
	await frames(2)
func key(code:int):
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.physical_keycode=code
		e.keycode=code
		e.pressed=down
		root.push_input(e,true)
	await frames(3)
func set_(name_:String,on):
	shell.options.set(name_,on)
	await frames(3)
# every word on the screen now: of the viewer and of the board
func words()->Array: return (v.texts+v.score.texts+v.graph.texts).map(func(t): return t[1])
# plates that lie one over another
func overlaps()->Array:
	var list:={}
	for n in ["bar","map","notes","best","make"]: if v.boxes.has(n): list[n]=v.boxes[n]
	if v.score.visible: list.score=Rect2(v.score.position/v.k(),v.score.units)
	if v.thinking and drawn:
		for t in v.thinking.face.panes: if str(t).begins_with("card") and v.thinking.face.panes[t].visible: list[t]=Rect2(v.thinking.face.panes[t].area.position/v.k(),v.thinking.face.panes[t].area.size/v.k())
	var out:=[]
	var ids:=list.keys()
	for i in ids.size():
		if not Rect2(Vector2.ZERO,v.units).grow(1.).encloses(list[ids[i]]): out.append(ids[i]+" за краем")
		for j in i: if list[ids[i]].grow(-1.).intersects(list[ids[j]]): out.append("%s на %s"%[ids[i],ids[j]])
	return out

func go():
	var args=OS.get_cmdline_user_args()
	folder=args[1]
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	await frames(20)
	var got:Array=Viewer.read(args[0])
	ok("повтор открывается",got[0]=="",got[0])
	if got[0]!="":
		quit(1)
		return
	shell.watch_replay(got[1])
	while shell.replay==null or shell.replay.deck==null or shell.building or shell.screens.page!="": await process_frame
	v=shell.replay
	var film=v.film
	var story=v.story
	v.deck.playing=false
	for n in ["graph","best","make","whole"]: shell.options.set("replay_"+n,n=="graph")
	shell.options.minds=false
	print("INFO names ",v.names.map(func(q): return [q.name,q.sub,q.short])," fights ",story.fights.size()," screen ",v.units)
	# ---------- a fight ----------
	var q=null
	for f in story.fights: if q==null or f.tanks.reduce(func(a,b): return a+b)>q.tanks.reduce(func(a,b): return a+b): q=f
	var mid:float=args[2].to_float()*60000. if args.size()>2 else (lerpf(q.from,q.to,.5) if q else film.length*.5)
	v.go(mid)
	var at:=Vector2.ZERO
	var n:=0
	for e in film.shots: if e[1]=="shot" and absf(e[0]-mid)<4000.:
		at+=Vector2(e[3].x,e[3].z)
		n+=1
	if n:
		v.deck.cam.goal_size=46.
		v.deck.cam.size=46.
		v.deck.cam.look_at_point(at/n,true)
	await frames(30)
	ok("победитель до конца не назван",not words().any(func(s): return "Победа" in s),str(words().filter(func(s): return "Победа" in s)))
	ok("график не рисует будущее",v.graph.last==story.second(v.deck.now) and film.marks.all(func(m): return m[0]<=v.deck.now or v.near_event(Vector2(v.boxes.line.position.x+v.boxes.line.size.x*m[0]/film.length,v.boxes.line.get_center().y)) in [null]+film.marks.filter(func(x): return x[0]<=v.deck.now)))
	ok("плашки не лежат друг на друге",overlaps().is_empty(),str(overlaps()))
	# ---------- the bars of strength: the same plates as in a match, for everybody hurt in sight ----------
	var hurt=v.deck.sim.units.values().filter(func(u): return u.alive and u.body.visible and u.hp()/u.max_hp()<.999)
	if hurt: v.deck.cam.look_at_point(hurt.filter(func(u): return hurt.all(func(o): return hurt.filter(func(x): return x.pos().distance_to(o.pos())<20.).size()<=hurt.filter(func(x): return x.pos().distance_to(u.pos())<20.).size()))[0].pos(),true)
	await frames(12)
	if drawn and hurt: ok("полоски прочности у подбитых в кадре",v.deck.marks.bars>0,"%d из %d подбитых на карте"%[v.deck.marks.bars,hurt.size()])
	var right_hp:=true
	for id in film.things:
		var t=film.things[id]
		if t.kind!="tank" or not v.deck.live.has(id) or film.sample(id,int(v.deck.now),v.place_a,v.place_b)<0.: continue
		var u=v.deck.live[id].u
		if absf(u.hp()/u.max_hp()-v.place_a[10]/200.)>.004: right_hp=false
	ok("прочность как в записи",right_hp)
	print("INFO colours ",range(v.names.size()).map(func(i): return [v.names[i].short,v.deck.sim.ink(i).to_html(false),v.names[i].emblem!=null]))
	v.deck.playing=true
	await frames(40)
	v.deck.playing=false
	await snap("1_board_in_fight")
	# ---------- the end of a fight ----------
	if q:
		v.go(q.to+1500.)
		await frames(5)
		ok("итог боя сам на экране",words().any(func(s): return s.begins_with("Бой %s–"%v.clock_words(q.from))),str(words().filter(func(s): return s.begins_with("Бой"))))
		await snap("2_fight_told")
		v.go(minf(film.length,q.to+60000.))
		await frames(5)
		var c:Rect2=v.boxes.chart
		var x:float=c.position.x+c.size.x*lerpf(q.from,q.to,.5)/film.length
		await move(Vector2(x,c.get_center().y))
		if true:
			ok("итог боя под мышью",words().any(func(s): return s.begins_with("Бой %s–"%v.clock_words(q.from))),str(v.mouse_at/v.k()))
			await snap("3_chart_under_mouse")
		await press(Vector2(x,c.get_center().y))
		ok("щелчок по бою ведёт к его началу",absf(v.deck.now-maxf(0.,q.from-2000.))<50. or story.fights.any(func(f): return absf(v.deck.now-maxf(0.,f.from-2000.))<50.),v.clock_words(v.deck.now))
	# ---------- back and forth ----------
	var rows:=[]
	var strength:=func():          # by number: who is made first after a jump is another
		var list:Array=v.deck.sim.units.values().map(func(u): return [u.id,snappedf(u.hp()/u.max_hp(),.001)]).filter(func(x): return x[1]<.999)
		list.sort()
		return str(list)
	for part in [.2,.5,.8]:
		v.go(film.length*part)
		rows.append(strength.call())
		rows.append(JSON.stringify(v.board().rows.map(func(r): return [r.army,r.tanks,r.killed,r.lost,r.income,r.tier,r.minerals])))
	for i in [2,0,1]:
		v.go(film.length*[.2,.5,.8][i])
		ok("перемотка: та же прочность на %d%%"%[20,50,80][i],rows[i*2]==strength.call(),rows[i*2].left(80))
		ok("перемотка: те же числа на %d%%"%[20,50,80][i],rows[i*2+1]==JSON.stringify(v.board().rows.map(func(r): return [r.army,r.tanks,r.killed,r.lost,r.income,r.tier,r.minerals])))
	# ---------- the whole match, the metrics ----------
	v.go(film.length*.45)
	await key(KEY_V)
	ok("«Весь матч» открывает всё",v.graph.last==story.count-1 and shell.options.replay_whole)
	await snap("4_whole_match")
	for m in ["income","lost"]:
		var z=v.zone_of("metric:"+m)
		await press(z.rect.get_center())
		ok("вкладка «%s»"%z.id,v.graph.metric==m)
		await snap("5_"+m)
	v.act("metric:army")
	await key(KEY_V)
	# ---------- the best tanks ----------
	v.go(film.length*.7)
	if story.has_feats:
		await key(KEY_T)
		ok("лучшие танки открылись",v.boxes.has("best") and overlaps().is_empty(),str(overlaps()))
		var list:Array=story.best(v.deck.now).filter(func(b): return b.alive)
		if list:
			v.follow(list[0].id)
			await frames(40)
			var u=v.deck.live[list[0].id].u
			ok("камера у танка",Vector2(v.deck.cam.focus.x,v.deck.cam.focus.z).distance_to(u.pos())<4.,str(Vector2(v.deck.cam.focus.x,v.deck.cam.focus.z).distance_to(u.pos())))
			v.deck.playing=true
			await frames(120)
			v.deck.playing=false
			ok("камера держится на нём на ходу",v.following==list[0].id and Vector2(v.deck.cam.focus.x,v.deck.cam.focus.z).distance_to(u.pos())<8.,str(Vector2(v.deck.cam.focus.x,v.deck.cam.focus.z).distance_to(u.pos())))
		await snap("6_best_tanks")
	else: ok("без журнала и точной записи списка танков нет",v.zone_of("toggle:best")==null)
	# ---------- what is being made, the thoughts ----------
	v.go(film.length*.35)
	await key(KEY_B)
	ok("что делают: плашка на месте",v.boxes.has("make") and overlaps().is_empty(),str(overlaps()))
	await snap("7_being_made")
	if v.minds:
		ok("мысли скрыты сами",v.thinking.cards.call().is_empty())
		await key(KEY_M)
		ok("мысли по клавише, ничего не закрывают",not v.thinking.cards.call().is_empty() and overlaps().is_empty(),str(overlaps()))
		await snap("8_thoughts_and_all")
		await key(KEY_M)
	else: ok("мыслей в записи нет: и кнопки нет",v.zone_of("toggle:minds")==null)
	# ---------- the objects on the flanks ----------
	var things=v.deck.sim.objects
	if drawn and things.pads and bool(things.cfg.on):
		ok("маяк на фланге стоит",things.picture!=null and things.picture.list.size()==things.pads.size())
		var moment:float=film.length*.35
		for m in film.marks: if m[1]=="pad":
			moment=m[0]+1500.
			break
		v.go(moment)
		await key(KEY_B)
		v.deck.cam.goal_size=40.
		v.deck.cam.size=40.
		var took:=0
		for i in things.pads.size(): if things.pads[i].wait>0.: took=i
		v.deck.cam.look_at_point(things.pads[took].at,true)
		await snap("12_beacon")
		await key(KEY_B)
	# ---------- everything away ----------
	await key(KEY_H)
	ok("всё спрятано",not v.deck.marks.canvas.visible and v.boxes.is_empty() and not v.score.visible and not v.graph.visible)
	await snap("9_all_away")
	await key(KEY_H)
	ok("и вернулось",v.score.visible and v.boxes.has("bar"))
	await key(KEY_G)
	ok("график свернулся",not v.graph.visible and not v.boxes.has("chart") and overlaps().is_empty(),str(overlaps()))
	await snap("10_chart_folded")
	await key(KEY_G)
	v.go(film.length)
	await frames(4)
	ok("в конце победитель назван",words().any(func(s): return "Победа" in s or "Конец" in s or "оборвана" in s))
	await snap("11_end")
	v.act("out")
	await frames(40)
	ok("выход",shell.replay==null)
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)
