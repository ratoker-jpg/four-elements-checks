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
