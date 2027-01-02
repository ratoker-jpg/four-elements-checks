extends SceneTree
# Headless check of the journal of the player (273): auto/run.ps1 check_journal
# A short scene by made-up events in the menu and in a match, then the lines of the file are compared with what was done.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Journal=preload("res://rts/journal.gd")
var shell
var j
var folder=""
var passed=0
var failed=0
func _initialize(): go.call_deferred()
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func wait(n:=2): for i in n: await process_frame
func send(e:InputEvent): root.push_input(e,true)
func move_to(at:Vector2,mask:=0):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	e.button_mask=mask
	send(e)
func button(at:Vector2,index:int,down:bool):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=index
	e.pressed=down
	e.button_mask=(1<<(index-1)) if down and index<4 else 0
	send(e)
func click(at:Vector2,index:=MOUSE_BUTTON_LEFT):
	move_to(at)
	button(at,index,true)
	button(at,index,false)
func key(name:String):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.physical_keycode=OS.find_keycode_from_string(name)
		e.pressed=down
		send(e)
func clear(dir:String):
	for n in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(n))
func files(dir:String)->Array:
	var a:=Array(DirAccess.get_files_at(dir))
	a.sort()
	return a
func make(dir:String,name:String,bytes:int):
	var f:=FileAccess.open(dir.path_join(name),FileAccess.WRITE)
	f.store_string("x".repeat(bytes))
	f.close()

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	folder=ProjectSettings.globalize_path("user://journal_check")
	DirAccess.make_dir_recursive_absolute(folder)
	clear(folder)
	old_ones()
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	ok("a check has no journal of its own accord",Journal.live==null)
	ok("the owner records by default",shell.options.recording)
	shell.options.recording=false
	ok("unchecked: no journal or file",Journal.begin(self,shell,folder)==null and files(folder).is_empty())
	shell.options.recording=true
	OS.set_environment("RTS_JOURNAL","0")
	ok("RTS_JOURNAL=0 switches it off",Journal.begin(self,shell,folder)==null and files(folder).is_empty())
	OS.set_environment("RTS_JOURNAL","")
	j=Journal.begin(self,shell,folder)
	ok("a file is begun",j!=null and files(folder).size()==1)
	await wait(4)
	await in_menu()
	await in_match()
	j.close()
	read_()
	ok("pack one match",Journal.pack_last([folder],folder)=="")
	var packed=Journal.text_of(folder.path_join("Партия.txt.gz"))
	ok("share gameplay only",packed.count("партия начата:")==1 and "приказ " in packed and not "клавиша " in packed and not "система:" in packed)
	var newer="     1.000  партия начата: новая\n     2.000  событие: D:"+"\\Users\\Test\\file\n"
	ok("only the latest without local paths",Journal.last_match(packed+newer)=="     1.000  партия начата: новая\n")
	clear(folder)
	storage()
	await course_()
	clear(folder)
	print("END PASS ",passed," BAD ",failed)
	quit()

# Twenty launches, two hundred megabytes: the oldest go, other files stay.
func old_ones():
	for i in 25: make(folder,"журнал_2020-01-%02d_00-00-00_1.txt"%(i+1),10)
	make(folder,"notes.txt",5)
	Journal.prune(folder)
	var left:=files(folder)
	ok("19 old launches stay beside the new one, the oldest went",left.size()==20 and left.has("notes.txt") and not left.has("журнал_2020-01-06_00-00-00_1.txt") and left.has("журнал_2020-01-07_00-00-00_1.txt"),str(left.size()))
	Journal.prune(folder,20,35)
	ok("and no more than the room given",files(folder)==["notes.txt","журнал_2020-01-23_00-00-00_1.txt","журнал_2020-01-24_00-00-00_1.txt","журнал_2020-01-25_00-00-00_1.txt"],str(files(folder)))
	clear(folder)

func in_menu():
	move_to(Vector2(300,400))
	key("Down")
	var page=shell.screens
	var play=page.zone_of("play")
	ok("the menu has its button of play",play!=null)
	click(play.rect.get_center()*page.k())
	await wait(3)
	key("Escape")
	await wait(3)

func in_match():
	await shell.begin()
	await wait(10)
	var s=shell.session
	var sim=s.sim
	var hq=sim.bases[sim.player]
	var builder=sim.units_of(sim.player).filter(func(u): return u.kind=="builder")[0]
	s.cam.edge_scroll=false
	s.cam.look_at_point(builder.pos(),true)
	await wait(3)
	click(s.controls.pick.rect(builder).get_center())
	await wait(20)
	# an order by the right button and one the game refuses
	click(s.cam.project(shell.world.place(builder.pos()+Vector2(4,4))),MOUSE_BUTTON_RIGHT)
	s.controls.issue([hq],{"type":"move","point":hq.at},false)
	key("B")
	await wait(3)
	var actions=shell.hud.actions
	var z=actions.zones.filter(func(q): return q.id.begins_with("cmd:"))
	ok("the plate of commands has buttons",not z.is_empty())
	if z: click(actions.position+z[0].rect.get_center()*actions.k())
	await wait(3)
	key("Escape")
	key("F10")
	await wait(3)
	key("F10")
	await wait(3)
	var mid:Vector2=root.size*.5
	button(mid,MOUSE_BUTTON_MIDDLE,true)
	await wait(2)
	move_to(mid+Vector2(60,0),MOUSE_BUTTON_MASK_MIDDLE)
	button(mid,MOUSE_BUTTON_MIDDLE,false)
	button(mid,MOUSE_BUTTON_WHEEL_UP,true)
	await wait(3)
	s.cam.edge_scroll=true
	move_to(Vector2(1,540))
	await wait(3)
	move_to(mid)
	await wait(3)
	j.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	j.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await wait(2)
	OS.delay_msec(120)
	# a full second of frames for the line of the rate
	var from:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-from<1200: await process_frame
	shell.finish(true,"Проверка")
	await wait(3)
	shell.open_menu()
	await wait(6)

func read_():
	var names:=files(folder)
	var text:=FileAccess.get_file_as_string(folder.path_join(names[0])) if names.size()==1 else ""
	var rows:=text.split("\n",false)
	print("  lines ",rows.size(),", bytes ",text.to_utf8_buffer().size())
	var has:=func(what:String,more:=""): return Array(rows).any(func(r): return what in r and (more=="" or more in r))      # "" is in no string
	ok("the head: build, map, mode, screen",["сборка","карта","режим","экран"].all(func(w): return has.call(w)))
	var stamped:=Array(rows).all(func(r): return r.length()>12 and r.substr(6,1)=="." and r.left(10).strip_edges().is_valid_float())
	ok("every line has its time with milliseconds",stamped)
	for q in [["keys down and up","клавиша вниз: Down"],["keys up","клавиша вверх: Down"],["the pointer","курсор: (300,400) маска=0"],["a button of the menu under the pointer","мышь левая вниз: ","кнопка play"],
		["the act of the menu","меню: play на странице menu"],["the page of the menu","экран меню: setup"],["the match begins","партия начата","карта="],
		["a left press with its mask","мышь левая вниз: ","маска=1"],["the unit under the pointer","мышь левая вниз: ","builder #"],["the choice","выбор: builder #"],
		["an order by the right button","приказ move","принят: 1 из 1"],["a refusal with its reason","приказ move","отказ: "],["the key of a command","команда: build_menu"],
		["a button of a plate","кнопка: cmd:"],["the plate under the pointer","плашка actions"],["pause","пауза"],["the game goes on","игра идёт"],
		["the middle button","мышь средняя вниз: ","маска=4"],["the drag begins","камера: протяжка началась","протяжка=true"],["and ends","камера: протяжка кончилась"],
		["the wheel","колесо вверх"],["the edge scrolls, and why","камера: прокрутка (-1","край экрана"],["and stops","камера: прокрутка стоп"],
		["focus lost","окно потеряло фокус"],["focus back","окно получило фокус"],["a slow frame","провал кадра"],["the rate","кадры: ","в секунду"],
		["the camera each second","камера: место","масштаб"],["the match ends","партия окончена: победа, Проверка"],["the match is put away","партия закрыта"],["leaving","выход из игры"]]:
		ok("written: "+q[0],has.call(q[1],q[2] if q.size()>2 else ""),q[1])
	var moves:=Array(rows).filter(func(r): return "  курсор: " in r)
	var close:=0
	for i in range(1,moves.size()): if moves[i].left(10).to_float()-moves[i-1].left(10).to_float()<.099: close+=1
	ok("a moving pointer at most ten times a second",close==0,"%d of %d"%[close,moves.size()])

# A striker as the fight knows him, for a blow that comes after his machine is gone.
class Striker:
	var tank
	var team:=1

# ---------- storage (288) ----------
func write(name:String,text:String):
	var f:=FileAccess.open(folder.path_join(name),FileAccess.WRITE)
	f.store_string(text)
	f.close()
func old_journal(seconds:float)->String:
	return "     0.010  ЖУРНАЛ «4 элемента»: тест\n    10.000  партия начата: карта=duel\n    11.000  курсор: (1,2)\n%10.3f  выход из игры\n"%(10.+seconds)
func storage():
	clear(folder)
	for i in 25: make(folder,"журнал_2020-01-%02d_00-00-00_1_партия.txt"%(i+1),10)
	for i in 25: make(folder,"журнал_2021-01-%02d_00-00-00_1.txt"%(i+1),10)
	make(folder,"журнал_2019-01-01_00-00-00_1_партия.txt.gz",500)
	Journal.prune(folder,20,35)
	var left:=files(folder)
	ok("a launch with a match is never removed, the others by the old rule",left.filter(func(n): return "_партия" in n).size()==26 and left.filter(func(n): return not "_партия" in n).size()==3,str(left.size()))
	clear(folder)
	var long:=old_journal(75.)
	var short:=old_journal(40.)
	write("журнал_2020-02-01_00-00-00_1.txt",long)
	write("журнал_2020-02-02_00-00-00_1.txt",short)
	write("журнал_2020-02-03_00-00-00_1_партия.txt",long+"    99.000  обор")
	Journal.tidy(folder)
	ok("a file written to just now is left alone",files(folder).size()==3 and files(folder).all(func(n): return n.ends_with(".txt")),str(files(folder)))
	Journal.tidy(folder,-10)
	ok("closed files are packed, an old match gets the mark",files(folder)==["журнал_2020-02-01_00-00-00_1_партия.txt.gz","журнал_2020-02-02_00-00-00_1.txt.gz","журнал_2020-02-03_00-00-00_1_партия.txt.gz"],str(files(folder)))
	ok("a packed file reads back whole",Journal.text_of(folder.path_join("журнал_2020-02-01_00-00-00_1_партия.txt.gz"))==long)
	ok("a file cut off in the middle gives its whole lines",Journal.text_of(folder.path_join("журнал_2020-02-03_00-00-00_1_партия.txt.gz"))==long)
	Journal.prune(folder,1,0)
	ok("with no room at all the matches stay",files(folder).size()==2 and files(folder).all(func(n): return "_партия" in n),str(files(folder)))
	clear(folder)

# ---------- the course of a match (288) ----------
func play(seconds:float):
	var sim=shell.session.sim
	var until:float=sim.clock+seconds
	while sim.clock<until:
		sim.step(sim.TICK)
		j.course.step()
func rows_of(what:String)->Array:
	j.flush()
	return Array(Journal.text_of(j.path).split("\n",false)).filter(func(r): return what in r)
func field(row:String,key:String)->String:
	var at:=row.find(" "+key+"=")
	if at<0: return "?"
	return row.substr(at+key.length()+2).get_slice(" |",0)
func true_line(title:String):
	var sim=shell.session.sim
	j.course.course()
	var rows:=rows_of("  ход: ")
	var wrong:=[]
	for n in sim.sides.size():
		var mine_:=rows.filter(func(r): return "| сторона=%d "%n in r or "| сторона=%d ты"%n in r)
		if mine_.is_empty():
			wrong.append("нет строки %d"%n)
			continue
		var r:String=mine_[-1]
		var purse=sim.purses[n]
		var tanks:=0
		if field(r,"танки")!="нет":
			for q in field(r,"танки").split(", "): tanks+=q.get_slice(" x",1).to_int()
		var want:={"минералы":str(int(purse.minerals)),"элементы":str(int(purse.elements)),"энергия":"%d/%d"%[purse.used(),purse.supply()],
			"тир":str(purse.tier),"сборщики":str(sim.units_of(n).filter(func(u): return u.kind=="harvester").size()),"потери":str(sim.losses[n])}
		for k in want: if field(r,k)!=want[k]: wrong.append("%d %s: %s, а в игре %s"%[n,k,field(r,k),want[k]])
		var real:int=sim.units_of(n).filter(func(u): return u.kind=="tank").size()
		if tanks!=real: wrong.append("%d танков %d, а в игре %d"%[n,tanks,real])
	ok("the line of the course is the state of the game: "+title,wrong.is_empty(),"; ".join(wrong))

func course_():
	j=Journal.begin(self,shell,folder)
	await shell.begin()
	await wait(4)
	var s=shell.session
	var sim=s.sim
	s.process_mode=Node.PROCESS_MODE_DISABLED      # the check steps the match itself
	ok("the match is followed",j.course!=null)
	ok("the head of a match: seed, bot, settings",not rows_of("партия: t=").filter(func(r): return "зерно=" in r and "medium зерно " in r).is_empty() and not rows_of("настройки: t=").is_empty())
	var me:int=sim.player
	var foe:=1-me
	var hq=sim.bases[me]
	var front:Vector2=hq.get_meta("front")
	true_line("at the start")
	var a=sim.spawn_tank(me,["hornet","thunder",0,0],hq.at+front*30.,front)
	sim.purses[me].pay(137.)
	ok("written: a tank came out",not rows_of("танк вышел | сторона=%d | танк=Корсар+Фугас M0/0"%me).is_empty())
	true_line("after a purchase and a tank")
	# a shot to the side turns the hull, a shot ahead does not
	play(.6)
	var t=a.body
	t.turret.rotation=Vector3.ZERO
	t.cooldown=0.
	j.course.step()
	t.fire()
	a.c.shots+=1
	play(1.2)
	var ahead:=rows_of("отдача | ").size()
	t.turret.rotation.y=PI/2.
	t.cooldown=0.
	t.energy=1e3
	var yaw:float=t.kick_turn
	j.course.step()
	t.fire()
	a.c.shots+=1
	play(1.2)
	var turned:=rad_to_deg(absf(t.kick_turn-yaw))
	ok("written: a side shot of a Corsair that turned the hull, and none for a shot ahead",ahead==0 and (rows_of("отдача | ").size()==1 if turned>5. else rows_of("отдача | ").is_empty()),"turned %.1f deg, lines %d"%[turned,rows_of("отдача | ").size()])
	# a tank that is told to drive and cannot
	var far:Vector2=hq.at+front*70.
	sim.orders.issue(me,[a],{"type":"move","point":far},false)
	var top_:float=a.m.top
	a.m.top=0.
	play(5.5)
	ok("written: a tank that stands with an order to drive",not rows_of("танк стоит | №=%d "%a.id).is_empty())
	a.m.top=top_
	play(4.)
	ok("written: and that it went on",not rows_of("танк поехал | №=%d "%a.id).is_empty())
	# levels, houses; the enemy comes only now, so that nobody pushed the standing one about
	var b=sim.spawn_tank(foe,["wasp","smoky",0,0],a.m.p+front*12.,-front)
	a.xp=1e6
	var why:String=sim.works.upgrade(a,"gun")
	ok("written: a level",why=="" and not rows_of("уровень | сторона=%d"%me).is_empty(),why)
	var house=sim.works.raise_building(me,"powerplant",hq.at+front.orthogonal()*26.,0.,100.)
	house.progress=1.
	sim.works.finished_building(house)
	ok("written: built",not rows_of("построено | сторона=%d | что=Электростанция"%me).is_empty())
	why=sim.works.demolish(house)
	ok("written: sold",why=="" and not rows_of("продано | сторона=%d | что=Электростанция"%me).is_empty(),why)
	var other=sim.works.raise_building(me,"powerplant",hq.at-front.orthogonal()*26.,0.,100.)
	other.progress=1.
	sim.works.finished_building(other)
	sim.fall(other,b.c)
	ok("written: destroyed",not rows_of("разрушено | сторона=%d | что=Электростанция"%me).is_empty())
	# a rail gun: how much of its aiming and of its shots the barrel stood higher than 16 degrees (brief 289)
	var rail=sim.spawn_tank(me,["wasp","railgun",0,0],b.m.p-front*9.,front)
	rail.c.foe=b.body
	rail.c.clear=true
	rail.body.turret.rotation.x=deg_to_rad(20.)
	j.course.step()
	sim.clock+=.5
	rail.c.shots+=1
	j.course.step()
	rail.body.turret.rotation.x=0.
	sim.clock+=.5
	j.course.step()
	j.course.course()
	var high:=field(rows_of("| сторона=%d ты |"%me)[-1],"рельса_выше_16")
	ok("written: the share of the rail gun above 16 degrees",high=="наведение 50% из 1 с, выстрелы 1 из 1",high)
	sim.forget(rail)
	sim.fleet.remove(rail.m)
	sim.fight.remove(rail.c)
	rail.body.hide()
	# one tank falls to another
	sim.fight.damage(a.body,1e7,b.c)
	play(.3)
	ok("written: a tank fell, where and by whose gun",not rows_of("танк погиб | сторона=%d"%me).filter(func(r): return "место=(" in r and "от=Гвоздь, Рейдер №%d стороны %d"%[b.id,foe] in r).is_empty(),str(rows_of("танк погиб")))
	ok("written: the first fight",rows_of("первая драка").size()==1)
	# a shell or a fire of one whose machine is already freed: no script error, and the journal holds no crew
	var late_=Striker.new()
	late_.tank=Node3D.new()
	late_.tank.free()
	j.course.hit(b.body,late_,false)
	var held=weakref(late_)
	late_=null
	ok("a blow of a freed machine is passed over, and nothing holds its crew",held.get_ref()==null)
	var crew_=weakref(b.c)
	j.course.hit(b.body,b.c,true)
	var strong=b.c.get_reference_count()
	j.course.struck.clear()
	ok("a crew told of is not held by the journal",b.c.get_reference_count()==strong and crew_.get_ref()!=null,"%d"%strong)
	Engine.time_scale=2.
	j.course.step()
	Engine.time_scale=1.
	s.controls.still=true
	j.course.step()
	s.controls.still=false
	j.course.step()
	ok("written: speed and a standing world are marked",rows_of("пометка | скорость=2").size()==1 and rows_of("пометка | мир стоит=да").size()==1 and rows_of("пометка | мир стоит=нет").size()==1)
	ok("no mark of the file before a minute",not "_партия" in j.path,j.path.get_file())
	play(61.-sim.clock)
	ok("a match of a minute marks its file, and it goes on",j.path.ends_with("_партия.txt") and files(folder).size()==1 and not rows_of("ЖУРНАЛ").is_empty(),str(files(folder)))
	true_line("after a minute of play")
	ok("a line of the course every five seconds",rows_of("| сторона=%d ты |"%me).size()>=13,str(rows_of("| сторона=%d ты |"%me).size()))
	s.process_mode=Node.PROCESS_MODE_INHERIT
	shell.open_menu()
	await wait(4)
	ok("written: left in the middle",rows_of("прервана | как=выход в меню").size()==1)
	await shell.begin()
	await wait(4)
	shell.session.sim.surrender(shell.session.sim.player)
	shell.finish(false,"Ты сдался")
	await wait(3)
	ok("written: the end, who won and why",not rows_of("конец | победитель=1 | итог=поражение | причина=Ты сдался").is_empty(),str(rows_of("конец | ")))
	ok("written: surrender",not rows_of("сдался | сторона=").is_empty())
	shell.open_menu()
	await wait(4)
	await shell.begin()
	await wait(4)
	j.close()
	ok("written: the game left in the middle of a match",Array(Journal.text_of(j.path).split("\n",false)).any(func(r): return "прервана | как=выход из игры" in r))
