extends SceneTree
# Brief 417: the mark of the developer's window with the pencil. Everything is done with the events a mouse and a keyboard
# give; no picture is needed.
#   godot --headless --path . --script rts/tests/mark_test.gd -- <empty folder for the marks of the check>
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Recorder=preload("res://rts/replay/recorder.gd")
const Film=preload("res://rts/replay/film.gd")
const Log=preload("res://rts/replay/log.gd")
var world
var shell
var dev
var dir:=""
var passed:=0
var failed:=0

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func _initialize():
	create_timer(500.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		print("END PASS ",passed," BAD ",failed+1)
		quit(1))
	go.call_deferred()

func frames(n:int):
	for i in n: await process_frame
func seconds(s:float):
	var till=Time.get_ticks_msec()+int(s*1000)
	while Time.get_ticks_msec()<till: await process_frame

# ---------- events, as the engine would get them ----------
func key(code:int,unicode:=0,ctrl:=false,shift:=false):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.unicode=unicode
		e.ctrl_pressed=ctrl
		e.shift_pressed=shift
		e.pressed=down
		root.push_input(e,true)
	await frames(1)
func type(words:String):
	for c in words: await key(0,c.unicode_at(0))
	await frames(2)
func motion(at:Vector2,held:=false):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e,true)
func button(at:Vector2,down:bool,which:=MOUSE_BUTTON_LEFT):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=which
	e.pressed=down
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down and which==MOUSE_BUTTON_LEFT else 0
	root.push_input(e,true)
func click(at:Vector2,which:=MOUSE_BUTTON_LEFT):
	motion(at)
	await frames(2)
	button(at,true,which)
	await frames(2)
	button(at,false,which)
	await frames(3)
# The hand goes through the points with the left button held.
func draw_line_(points:Array):
	motion(points[0])
	button(points[0],true)
	for i in range(1,points.size()):
		for n in range(1,9): motion(points[i-1].lerp(points[i],n/8.),true)
	button(points[-1],false)
	await frames(3)
func ring(r:Rect2)->Array:
	var out=[]
	for i in 33: out.append(r.get_center()+Vector2(cos(i*TAU/32.)*r.size.x,sin(i*TAU/32.)*r.size.y)*.72)
	return out
func zone_click(pane,id:String)->bool:
	await frames(3)
	var z=pane.zone_of(id)
	if z==null: return false
	await click(pane.get_global_transform_with_canvas()*(z.rect.get_center()*pane.k()))
	return true

func marks()->Array: return Array(DirAccess.get_directories_at(dir))
func pages()->Array: return Array(DirAccess.get_files_at(dir)).filter(func(n): return n.begins_with("партия_") and n.ends_with(".md"))
func text(mark:String,file:="метка.txt")->String: return FileAccess.get_file_as_string(dir.path_join(mark).path_join(file))

func go():
	dir=str(OS.get_cmdline_user_args()[0]).replace("\\","/")
	if not dir.begins_with("D:/Temp/"):
		print("END BAD the folder of the check must be under D:/Temp")
		quit(1)
		return
	OS.set_environment("RTS_MARKS",dir)
	DirAccess.make_dir_recursive_absolute(dir)
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	dev=shell.dev
	await frames(3)
	dev.open=false
	await shell.begin()
	await frames(10)
	var s=shell.session
	var sim=s.sim
	var film_path:String=dir.get_base_dir().path_join("партия_проба.r4e")
	ok("запись повтора включена для проверки",Recorder.attach(sim,film_path,"ты",["ты","medium"])!=null and Log.attach(sim,film_path,"ты",["ты","medium"])!=null)
	await seconds(1.)
	var hq=sim.bases[sim.player]
	s.cam.look_at_point(hq.at,true)
	await frames(5)
	var worker=sim.units_of(sim.player).filter(func(u): return u.kind=="builder")[0]
	s.selection.set_units([worker])
	var m=dev.mark

	# ---------- 1. the pencil ----------
	await key(KEY_F9)
	await frames(5)
	ok("1 F9 открывает метку, мир замер",m.typing and dev.frozen and m.pencil.visible and m.edit.has_focus())
	await type("башня висит")
	ok("1 буквы попадают в поле",m.edit.text=="башня висит",m.edit.text)
	var around:Rect2=s.controls.pick.rect(hq)
	var before:Array=s.selection.picked.duplicate()
	await draw_line_(ring(around))
	ok("1 левая кнопка рисует штрих",m.pencil.strokes.size()==1 and m.pencil.strokes[0].size()>20)
	ok("1 рисование не доходит до игры",s.selection.picked==before and not s.controls.boxing and not s.controls.press.is_finite(),"%s %s"%[s.selection.picked.size(),s.controls.press])
	ok("1 набранное и курсор в поле на месте",m.edit.text=="башня висит" and m.edit.has_focus())
	var arrow:=[around.get_center()+Vector2(-520,-260),around.get_center()+Vector2(-40,-20)]
	await draw_line_(arrow)
	ok("1 второй штрих",m.pencil.strokes.size()==2)
	await key(KEY_Z,0,true)
	ok("1 Ctrl+Z убирает последний штрих, слова целы",m.pencil.strokes.size()==1 and m.edit.text=="башня висит",m.edit.text)
	await draw_line_(arrow)
	await click(around.get_center(),MOUSE_BUTTON_RIGHT)
	await click(m.edit.get_global_rect().get_center())
	await click(m.position+Vector2(8,8))
	ok("1 правая кнопка и щелчки по самой плашке не рисуют",m.pencil.strokes.size()==2 and m.edit.has_focus(),str(m.pencil.strokes.size()))
	await type("!")
	ok("1 после щелчка в поле буквы идут дальше",m.edit.text.contains("!") and m.edit.text.length()==12,m.edit.text)

	# ---------- 2. several lines ----------
	m.edit.set_caret_line(0)
	m.edit.set_caret_column(m.edit.text.length())
	var tall:float=m.size.y
	await key(KEY_ENTER,0,false,true)
	ok("2 Shift+Enter новая строка, метка открыта",m.typing and m.edit.get_line_count()==2)
	m.edit.insert_text_at_caret("длинная диктовка про то что штаб стоит криво и ворота завода открываются не в ту сторону а рабочий ездит кругами вокруг залежи и не копает ".repeat(3))
	await frames(8)
	ok("2 поле растёт под длинный текст",m.size.y>tall+30. and m.rows()>=4 and Rect2(Vector2.ZERO,root.get_visible_rect().size).encloses(Rect2(m.position,m.size)),"%s -> %s, строк %d"%[tall,m.size.y,m.rows()])
	ok("2 виден весь текст",m.edit.size.y>=m.rows()*m.edit.get_line_height(),"%.0f %d×%d"%[m.edit.size.y,m.rows(),m.edit.get_line_height()])
	var keeps:String=m.edit.text
	var over:=[]
	for lines_ in range(1,13):
		m.edit.text="строка\n".repeat(lines_-1)+"строка"
		await frames(4)
		var low:float=m.edit.position.y+m.edit.size.y
		var keys_top:float=(m.units.y-86.)*m.k()
		if low>keys_top: over.append("%d строк: поле до %.0f, кнопки с %.0f"%[lines_,low,keys_top])
	ok("2 поле не налезает на кнопки ни при каком числе строк",over.is_empty(),str(over))
	m.edit.text=keeps
	await frames(4)
	var focus_:float=shell.session.cam.size
	var orders_:String=str(sim.units_of(sim.player).map(func(u): return u.order.get("type","")))
	await click(Vector2(300,300),MOUSE_BUTTON_RIGHT)
	await click(Vector2(300,300),MOUSE_BUTTON_WHEEL_UP)
	ok("2 правый щелчок и колесо в игру не уходят",shell.session.cam.size==focus_ and str(sim.units_of(sim.player).map(func(u): return u.order.get("type","")))==orders_)
	var clock:float=sim.clock
	await key(KEY_ENTER)
	await frames(5)
	ok("2 Enter сохраняет",not m.typing and marks().size()==1 and not m.pencil.visible and not dev.frozen)
	var one:String=m.last
	var t:=text(one)
	ok("1 три кадра",["кадр_с_интерфейсом.png","кадр_без_интерфейса.png","кадр_со_штрихами.png"].all(func(f): return FileAccess.file_exists(dir.path_join(one).path_join(f))),str(DirAccess.get_files_at(dir.path_join(one))))
	var img:=Image.load_from_file(dir.path_join(one).path_join("кадр_со_штрихами.png"))
	var on_ring:Vector2=ring(around)[8]
	var c:=img.get_pixelv(Vector2i(on_ring)) if img else Color.BLACK
	ok("1 на третьем кадре красная линия",c.r>.7 and c.g<.35,str(c))
	ok("1 в метке: замкнут, штаб внутри со стороной, прочностью и приказом",t.contains("штрих 1: замкнут") and t.contains("  внутри: ") and t.contains("#%d, сторона %d"%[hq.id,hq.team]) and t.contains("прочность") and t.contains("приказ"),t.get_slice("нарисовано",1).left(400))
	ok("1 стрелка помечена как «рядом», не «внутри»",t.contains("штрих 2: не замкнут") and t.contains("рядом, у конца: ") and t.contains("#%d"%hq.id),t.get_slice("штрих 2",1).left(400))
	ok("1 точки штрихов переведены в места на карте",t.get_slice("на земле: ",1).begins_with("("))
	ok("2 весь текст в метке",t.begins_with("башня висит!") or t.contains("ездит кругами"))

	# ---------- 4. time and side ----------
	var re:=RegEx.create_from_string("время партии: (\\d+):(\\d\\d)\\.(\\d\\d)\\n")
	var q:=re.search(t)
	ok("4 время до сотых, момент F9",q!=null and absf(int(q.get_string(1))*60+int(q.get_string(2))+int(q.get_string(3))/100.-clock)<.02,"%s %.3f"%[q.get_string() if q else "нет",clock])
	ok("4 сторона, за которую играют",t.contains("сторона: играю за: "),t.get_slice("сторона: ",1).left(60))

	# ---------- 5. the page of the match ----------
	ok("5 файл партии",pages().size()==1,str(pages()))
	var md:=FileAccess.get_file_as_string(dir.path_join(pages()[0]))
	ok("5 в нём минута, слова и ссылка",md.contains("башня висит") and md.contains("](%s/метка.txt)"%one) and md.contains("| %s |"%q.get_string().trim_prefix("время партии: ").strip_edges()) and FileAccess.file_exists(dir.path_join(one+"/метка.txt")))

	# ---------- 1. Esc ----------
	await key(KEY_F9)
	await frames(5)
	await draw_line_(ring(around))
	await key(KEY_ESCAPE)
	ok("1 Esc отменяет: метки нет, мир идёт, рисунок убран",not m.typing and marks().size()==1 and not dev.frozen and not m.pencil.visible)
	await key(KEY_F9)
	await frames(5)
	ok("1 новая метка начинается чистой",m.pencil.strokes.is_empty() and m.edit.text=="")
	await key(KEY_ESCAPE)

	# ---------- 3. the world goes on ----------
	await frames(3)
	await key(KEY_F9)
	await frames(5)
	ok("3 по умолчанию мир замирает",dev.frozen)
	ok("3 кнопка на плашке мышью",await zone_click(m,"runs") and m.runs() and not dev.frozen and m.edit.has_focus())
	await key(KEY_ESCAPE)
	var goal:Vector2=worker.pos()+Vector2(14,10)
	sim.orders.issue(sim.player,[worker],{"type":"move","point":goal},false)
	await seconds(.4)
	var stood_at:Vector2=worker.pos()
	await key(KEY_F9)
	await frames(3)
	stood_at=worker.pos()
	var clock_3:float=m.at_clock
	var cam_at:Vector3=s.cam.focus
	var seen:Rect2=s.controls.pick.rect(worker)
	await seconds(1.5)
	ok("3 мир идёт, пока метка открыта",m.typing and not dev.frozen and sim.clock>clock_3+1. and worker.pos().distance_to(stood_at)>1.,"%.2f с, рабочий уехал на %.1f м"%[sim.clock-clock_3,worker.pos().distance_to(stood_at)])
	ok("3 камера стоит",s.cam.focus==cam_at)
	await draw_line_(ring(seen.grow(12)))
	await type("едет криво")
	await key(KEY_ENTER)
	await frames(5)
	t=text(m.last)
	var line_:=""
	for l in t.split("\n"): if l.strip_edges().begins_with("внутри:") and l.contains("#%d,"%worker.id): line_=l
	var was:=RegEx.create_from_string("в \\((-?[\\d.]+), (-?[\\d.]+)\\)$").search(line_)
	ok("3 обведённое берётся с момента F9",was!=null and Vector2(float(was.get_string(1)),float(was.get_string(2))).distance_to(stood_at)<.6,"%s; было %s, стало %s"%[line_,stood_at,worker.pos()])
	ok("5 вторая метка в том же файле партии",pages().size()==1 and FileAccess.get_file_as_string(dir.path_join(pages()[0])).count("/метка.txt)")==2)
	# the switch in the developer's window
	dev.open=true
	await frames(3)
	dev.tab="mark"
	dev.panel.queue_redraw()
	ok("3 настройка в окне разработчика",await zone_click(dev.panel,"mark_runs") and not m.runs())
	dev.open=false
	await frames(3)

	# ---------- 4. watching ----------
	dev.act("seat:none")
	await frames(5)
	await key(KEY_F9)
	await frames(5)
	await type("смотрю")
	await key(KEY_ENTER)
	await frames(3)
	ok("4 сторона наблюдателя",text(m.last).contains("сторона: смотрю за всеми"),text(m.last).get_slice("сторона: ",1).left(60))
	var three:int=marks().size()

	# ---------- 6. the replay ----------
	sim.get_meta("tape").finish()
	await key(KEY_F9)
	await frames(5)
	await type("после конца записи")
	await key(KEY_ENTER)
	await frames(3)
	ok("6 живая метка знает повтор и журнал",text(m.last).contains("повтор: партия_проба.r4e") and text(m.last).contains("журнал партии: партия_проба.журнал.txt") and text(m.last,"журнал_партии.txt").contains("| машина |"))
	ok("6 метка после конца записи тоже привязана",FileAccess.file_exists(dir.path_join(m.last+"/повтор.json")))
	var film=Film.new()
	ok("6 повтор открывается",film.load_file(film_path)=="")
	film.find_marks()
	shell.watch_replay(film)
	for i in 3000:
		await process_frame
		if shell.replay and shell.replay.deck and not shell.building and shell.screens.page=="": break
	var v=shell.replay
	await frames(10)
	ok("6 в повторе видны метки этой партии",v!=null and v.notes.size()==three+1 and v.zone_of("note:0")!=null,"%s из %d"%[v.notes.size() if v else "-",three+1])
	ok("6 слова метки на месте",v.notes[0].words.begins_with("башня висит!"),str(v.notes[0].words).left(40))
	v.deck.playing=true
	var second:Dictionary=v.notes[1]
	v.deck.cam.look_at_point(Vector2(second.x,second.z)+Vector2(25,25),true)
	ok("6 щелчок по метке в списке мышью",await zone_click(v,"note:1"))
	await frames(3)
	ok("6 перемотало на момент метки и встало",absf(v.deck.now-second.ms)<1. and not v.deck.playing,"%.0f / %.0f"%[v.deck.now,second.ms])
	ok("6 камера там, где была",Vector2(v.deck.cam.focus.x,v.deck.cam.focus.z).distance_to(Vector2(second.x,second.z))<.5)

	# ---------- 7. a mark over the replay ----------
	var d=v.deck
	var homes_:Array=d.sim.units.values().filter(func(u): return u.kind=="hq")
	ok("7 штабы в повторе стоят и после перемотки к самому началу",homes_.size()==2 and homes_.all(func(u): return u.body.visible),"%d"%homes_.size())
	var home=homes_[0]
	d.cam.look_at_point(home.at,true)
	d.playing=true
	await frames(5)
	var pages_before:=pages()
	var listed:int=v.notes.size()
	await key(KEY_F9)
	await frames(5)
	ok("7 F9 в повторе открывает метку, повтор встал",m.typing and not d.playing and m.edit.has_focus())
	await type("из повтора 2")
	await key(KEY_2,"2".unicode_at(0))
	await frames(2)
	ok("7 цифры идут в поле, а не в скорость повтора",m.edit.text.ends_with("22") and d.speed==1.,"«%s» ×%s"%[m.edit.text,d.speed])
	var held:Vector3=d.cam.focus
	await key(KEY_LEFT)
	await seconds(.3)
	ok("7 камера стоит",d.cam.focus.distance_to(held)<.01)
	await draw_line_(ring(d.controls.pick.rect(home)))
	await key(KEY_ENTER)
	await frames(5)
	ok("7 записана, повтор пошёл дальше",not m.typing and d.playing and not d.held)
	ok("7 тот же файл партии",pages()==pages_before,str(pages()))
	ok("7 сразу в списке повтора",v.notes.size()==listed+1,"%d"%v.notes.size())
	var t7:String=text(m.last)
	ok("7 обведённый дом, глаза и время",t7.contains("внутри: ") and t7.contains("#%d"%home.id) and t7.contains("повтор, вся карта") and t7.contains("номера обведённых: №%d"%home.id),t7.get_slice("нарисовано",1).left(300))
	ok("7 вырезка журнала рядом",text(m.last,"журнал_партии.txt").contains("t="))
	d.playing=false
	await key(KEY_ESCAPE)
	await frames(20)
	# another match: none of these marks
	var other=film.head.duplicate()
	other.date="2000-01-01 00:00:00"
	ok("6 чужая партия без этих меток",preload("res://rts/replay/notes.gd").of(film_path,other).is_empty())

	# ---------- 6. without recording ----------
	shell.open_menu()
	await frames(5)
	var till:=Time.get_ticks_msec()+60000
	while shell.building and Time.get_ticks_msec()<till: await process_frame      # the scene behind the menu is being put up: F9 waits
	await key(KEY_F9)
	await frames(5)
	await type("в меню")
	ok("метка из меню: буквы попадают в поле",m.typing and m.edit.text=="в меню","«%s»"%m.edit.text)
	await key(KEY_ESCAPE)
	await frames(3)
	await shell.begin()
	await frames(10)
	var count:=marks().size()
	await key(KEY_F9)
	await frames(5)
	await type("без записи")
	await key(KEY_ENTER)
	await frames(3)
	ok("6 без записи повтора метка как обычно",marks().size()==count+1 and text(m.last).begins_with("без записи") and not FileAccess.file_exists(dir.path_join(m.last+"/повтор.json")))
	ok("5 у новой партии свой файл",pages().size()==2,str(pages()))
	await quick_part()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

# ---------- 8. counted with no picture ----------
func quick_part():
	shell.open_menu()
	await frames(5)
	var till:=Time.get_ticks_msec()+60000
	while shell.building and Time.get_ticks_msec()<till: await process_frame
	var m=dev.mark
	var job:Dictionary=dev.quick_job()
	job.limit=240.
	var asked:=Time.get_ticks_msec()
	ok("8 счёт запущен",dev.quick.start(job))
	var frames_:=0
	var seen:=0.
	till=asked+600000
	while dev.quick.state=="running" and Time.get_ticks_msec()<till:
		await process_frame
		frames_+=1
		seen=maxf(seen,dev.quick.minute)
	ok("8 посчитано, меню тем временем живое",dev.quick.state!="failed" and frames_>20 and seen>0.,"%s %s, минута %.1f, %.0f с"%[dev.quick.state,dev.quick.message,seen,(Time.get_ticks_msec()-asked)/1000.])
	# in the menu with nothing on the screen the replay opens by itself
	for i in 3000:
		await process_frame
		if shell.replay and shell.replay.deck and not shell.building and shell.screens.page=="": break
	var v=shell.replay
	ok("8 повтор открылся сам",v!=null and v.deck!=null)
	if v==null: return
	var log_path:String=Log.beside(v.film.path)
	ok("8 журнал лежит рядом",FileAccess.file_exists(log_path),log_path.get_file())
	var d=v.deck
	v.go(150000.)
	d.playing=false
	await frames(5)
	var tanks=d.sim.units.values().filter(func(u): return u.kind=="tank")
	var tank=tanks[0]
	d.cam.look_at_point(tank.pos(),true)
	await frames(8)
	await key(KEY_F9)
	await frames(5)
	await type("эта машина")
	await draw_line_(ring(d.controls.pick.rect(tank)))
	var at:float=m.at_clock
	await key(KEY_ENTER)
	await frames(5)
	var said:String=text(m.last)
	var row:String=Log.orders_at(log_path,[tank.id],at).get(tank.id,"")
	var order:String=row.substr(row.find("приказ=")+7).get_slice(" | место=",0)
	ok("8 приказ обведённой машины в метке как в журнале",row!="" and said.contains("приказ по журналу: "+order) and said.contains("№%d по журналу: %s"%[tank.id,row]),"№%d: %s"%[tank.id,row])
	var cut:=Log.cut(log_path,at-30.,at+10.)
	var kept:=text(m.last,"журнал_партии.txt").strip_edges().split("\n")
	ok("8 вырезка 30 с до и 10 с после",kept.size()==cut.size() and Log.seconds_of(kept[0])>=at-30. and Log.seconds_of(kept[-1])<=at+10. and Log.seconds_of(kept[-1])>at+5.,"%d строк, %.1f..%.1f при %.1f"%[kept.size(),Log.seconds_of(kept[0]),Log.seconds_of(kept[-1]),at])

	# ---------- slow motion ----------
	# a tank on the move, shown a sixtieth of a second at a time at a quarter of the speed
	var mover_=null
	for s_ in range(10,200,5):
		v.go(s_*1000.)
		var before:={}
		for u in d.sim.units.values(): if u.kind=="tank": before[u.id]=u.pos()
		d.seek(d.now+600.)
		for u in d.sim.units.values():
			if u.kind=="tank" and before.has(u.id) and u.pos().distance_to(before[u.id])>2.: mover_=u
		if mover_: break
	ok("9 есть едущая машина",mover_!=null)
	if mover_:
		v.act("speed:0")
		await frames(3)
		ok("9 ×0,25: весь движок замедлен",is_equal_approx(Engine.time_scale,.25) and d.speed==.25)
		d.set_process(false)
		var steps:=[]
		var from_:float=d.now
		var last:Vector3=mover_.body.position
		for i in 40:
			d.advance(1./60.*.25)          # what the engine gives at a quarter
			steps.append(mover_.body.position.distance_to(last))
			last=mover_.body.position
		d.set_process(true)
		ok("9 время повтора идёт вчетверо медленнее",absf((d.now-from_)-40./60.*.25*1000.)<2.,"%.1f мс"%(d.now-from_))
		var moving:=steps.filter(func(q): return q>.0005).size()
		ok("9 положение досчитывается на каждом кадре",moving>=36 and steps.max()<.2,"%d из 40 кадров с движением, шаг до %.3f м"%[moving,steps.max()])
		v.act("play")
		await frames(3)
		ok("9 на паузе движок обычный",Engine.time_scale==1.)
		# ---------- the marks of events on the line ----------
		shell.options.replay_whole=true      # what is still to come is told only when asked for (424)
		v.film.marks.append([120000,"battle",-1,"проверочное событие"])
		v.film.marks.sort_custom(func(p_,q_): return p_[0]<q_[0])
		await frames(3)
		var r:Rect2=v.boxes.line
		var at_line:=Vector2(r.position.x+r.size.x*120000./v.film.length,r.get_center().y)
		var near_=v.near_event(at_line)
		await click(v.get_global_transform_with_canvas()*(at_line*v.k()))
		ok("10 щелчок по метке события: за 4 с до",near_!=null and absf(d.now-(near_[0]-4000.))<600.,"%.0f / %s"%[d.now,str(near_[0]) if near_ else "-"])
		var empty:=Vector2(r.position.x+r.size.x*.31,r.get_center().y)
		if v.near_event(empty)==null:
			await click(v.get_global_transform_with_canvas()*(empty*v.k()))
			ok("10 щелчок по пустой полосе как раньше",absf(d.now/v.film.length-.31)<.02,"%.3f"%(d.now/v.film.length))
	v.act("out")
	await frames(10)
	ok("9 после выхода движок обычный",Engine.time_scale==1. and shell.replay==null)
	await quick_in_match()

# Counted while a match of the owner's own is on the screen: nothing is taken from him without a second press.
func quick_in_match():
	await shell.begin()
	await frames(10)
	var live=shell.session
	var job:Dictionary=dev.quick_job()
	job.limit=600.
	dev.quick.start(job)
	var path:String=dev.quick.replay
	var pid:int=dev.quick.pid
	await seconds(3.)
	dev.act("quick_cancel")
	await seconds(1.)
	ok("11 «Отменить»: процесс убит, файлы убраны",dev.quick.state=="" and not OS.is_process_running(pid) and not FileAccess.file_exists(path))
	job.limit=30.
	await seconds(1.1)          # a file of its own: named by the second
	dev.quick.start(job)
	var till:=Time.get_ticks_msec()+200000
	while dev.quick.state=="running" and Time.get_ticks_msec()<till: await process_frame
	ok("11 в живой партии повтор сам не открывается",dev.quick.state=="done" and shell.session==live and shell.replay==null,dev.quick.state+" "+dev.quick.message)
	dev.act("quick_watch")
	await frames(3)
	ok("11 первое нажатие «Смотреть» только спрашивает",shell.session==live and shell.replay==null and str(dev.quick_rows()).contains("Закрыть партию и смотреть?"))
	dev.act("quick_watch")
	for i in 3000:
		await process_frame
		if shell.replay and shell.replay.deck and not shell.building and shell.screens.page=="": break
	ok("11 второе открывает повтор",shell.replay!=null and shell.session==null)
	if shell.replay: shell.replay.act("out")
	await frames(10)
