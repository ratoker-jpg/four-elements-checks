extends Node
# What the player does, so that a fault he meets can be found (273): a file per launch in the folder «журнал» beside the
# build, a line per event, seconds from the start. Only what reaches the window of the game, nothing is sent anywhere.
# Started by rts/ui/game.gd for a real launch ("play" with a window), so checks have none. RTS_JOURNAL=0 switches it off.
# A failure to write stops the journal and nothing else. It watches the game and asks little of it: the game tells it of
# a button of a plate, a page of the menu, a command and an order (note, order); the rest is looked at once a frame.
# The course of a match is written by rts/journal_match.gd (288). The files of launches with a match are kept for good.
const Build=preload("res://rts/ui/build.gd")
const Match_=preload("res://rts/journal_match.gd")
const HEAD="журнал_"
const KEEP=20                        # launches without a match kept, this one among them
const MOST=200*1024*1024             # all of those together
const MARK="_партия"                 # in the name of a file with a match of a minute or more: never removed by the game
const FULL=2*1024*1024*1024          # past this all together the journal says so, and removes nothing all the same
const BUSY=30                        # seconds: a file written to so lately may belong to another game still running
const ONE=60*1024*1024               # one launch writes no more than this
const MOVE_EVERY=.1                  # seconds between two lines of a moving pointer
const SLOW=50.                       # milliseconds: a frame longer than this gets its own line
static var live=null

var shell
var path=""
var file:FileAccess
var lines:=PackedStringArray()
const FRESH=30.                      # seconds of the last lines kept in memory, for a mark of the developer's window
var fresh:=[]                        # [seconds from the start, line]
var written:=0
var from:=0                          # ticks at the start, microseconds
var last:=0                          # ticks of the last frame
var second:=0.
var frames:=0
var worst:=0.
var moved_at:=-1.
var menu:="?"
var session=null
var seen:={}                         # the last told state of what is watched
var course=null                      # rts/journal_match.gd of the match that is followed

static func note(what:String,more:String=""):
	if live!=null: live.put(what,more)

# The journal of a launch, or null: switched off, or nowhere to write.
static func begin(tree:SceneTree,shell_,folder:String=""):
	if not shell_.options.recording or OS.get_environment("RTS_JOURNAL")=="0": return null
	var j=new()
	j.shell=shell_
	for dir in ([folder] if folder!="" else folders()):
		if j.open(dir): break
	if j.file==null:
		j.free()
		return null
	tree.root.add_child(j)
	live=j
	j.header()
	var all:=total(j.path.get_base_dir())
	if all>FULL: j.put("место на диске","журналы занимают %.1f ГБ, больше 2: сам ничего с партиями не стираю, решает директор"%(all/1073741824.))
	return j
# Beside the build, not inside it: a fresh build replaces its folder whole (scripts/coord/fresh.sh).
static func beside()->String:
	var here:=OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir()
	return here.path_join("журнал")
static func folders()->Array:
	var local=ProjectSettings.globalize_path("user://"+"журнал")
	return [local] if Build.friend() else [beside(),local]

# Only gameplay rows of the last match. Never include the launch header, keys or free-form notes.
static func gameplay(what:String)->bool:
	return what in ["партия начата","партия","событие","ход","партия окончена","партия закрыта"] or what.begins_with("приказ ")

static func last_match(text:String)->String:
	var at=text.rfind("  партия начата:")
	if at<10: return ""
	var rows=PackedStringArray()
	for row in text.substr(at-10).split("\n",false):
		var what=row.substr(12).get_slice(":",0)
		if not gameplay(what): continue
		var path=row.replace("\\","/").to_lower()
		if ":/" in path or "/users/" in path or "//" in path: continue
		rows.append(row)
		if what=="партия закрыта": break
	return "\n".join(rows)+"\n" if not rows.is_empty() and "партия начата:" in rows[0] else ""

static func pack_last(dirs:Array,dest:String)->String:
	if live!=null: live.flush()
	var files=[]
	for dir in dirs:
		if not DirAccess.dir_exists_absolute(dir): continue
		for n in ours(dir): files.append(dir.path_join(n))
	files.sort_custom(func(a,b): return a.get_file()>b.get_file())
	for source in files:
		var text=last_match(text_of(source))
		if text=="": continue
		if DirAccess.make_dir_recursive_absolute(dest)!=OK: return "Не удалось создать папку"
		var target=dest.path_join("Партия"+".txt.gz")
		var f=FileAccess.open(target+".part",FileAccess.WRITE)
		if f==null: return "Не удалось записать файл"
		var ok=f.store_buffer(text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
		f.close()
		if ok and DirAccess.rename_absolute(target+".part",target)==OK: return ""
		DirAccess.remove_absolute(target+".part")
		return "Не удалось записать файл"
	return "Записанных партий пока нет"

static func share()->String:
	var dest=ProjectSettings.globalize_path("user://"+"Запись партии")
	var error=pack_last(folders(),dest)
	if error!="": return error
	if DisplayServer.get_name()!="headless" and OS.shell_open(dest)!=OK: return "Не удалось открыть папку"
	return "Готово: файл «Партия» в открытой папке"

static func ours(dir:String)->Array:
	var names:=Array(DirAccess.get_files_at(dir)).filter(func(n): return n.begins_with(HEAD) and (n.ends_with(".txt") or n.ends_with(".txt.gz")))
	names.sort()
	return names
static func size_of(path_:String)->int:
	var f:=FileAccess.open(path_,FileAccess.READ)
	return f.get_length() if f else 0

# The oldest launches without a match go, so that with the one to come there are no more than KEEP and MOST. A file
# with a match is never removed, and only files of the journal are touched.
static func prune(dir:String,keep:=KEEP,room:=MOST-ONE):
	var names:=ours(dir).filter(func(n): return not MARK in n)
	var sizes:=names.map(func(n): return size_of(dir.path_join(n)))
	var total:=0
	for s in sizes: total+=s
	while not names.is_empty() and (names.size()>keep-1 or total>room):
		total-=sizes.pop_front()
		DirAccess.remove_absolute(dir.path_join(names.pop_front()))

# The text of a journal, packed or not; a file cut off in the middle gives its whole lines.
static func text_of(path_:String)->String:
	var bytes:=FileAccess.get_file_as_bytes(path_)
	if path_.ends_with(".gz"): bytes=bytes.decompress_dynamic(-1,FileAccess.COMPRESSION_GZIP) if bytes.size()>18 else PackedByteArray()
	return bytes.slice(0,bytes.rfind(10)+1).get_string_from_utf8()

# A journal of before the marks (273) with a match of a minute or more in it: it gets the mark now.
static func had_match(text:String)->bool:
	var at:=text.find("  партия начата")
	if at<10: return false
	var rows:=text.substr(text.rfind("\n",text.length()-2)+1)
	return rows.left(10).to_float()-text.substr(at-10,10).to_float()>=60.

# The files of the launches before this one: marked if they hold a match, then packed.
static func tidy(dir:String,still:=BUSY):
	for n in ours(dir):
		if not n.ends_with(".txt"): continue
		var from_:=dir.path_join(n)
		if Time.get_unix_time_from_system()-FileAccess.get_modified_time(from_)<still: continue
		var bytes:=FileAccess.get_file_as_bytes(from_)
		if bytes.is_empty(): continue
		var to:String=n
		if not MARK in n and had_match(text_of(from_)): to=n.trim_suffix(".txt")+MARK+".txt"
		var packed:=dir.path_join(to+".gz")
		var f:=FileAccess.open(packed+".part",FileAccess.WRITE)
		if f==null: continue
		var whole:=f.store_buffer(bytes.compress(FileAccess.COMPRESSION_GZIP))
		f.close()
		# the old one goes only when the packed one stands whole in its place
		if whole and DirAccess.rename_absolute(packed+".part",packed)==OK: DirAccess.remove_absolute(from_)
		else: DirAccess.remove_absolute(packed+".part")

static func total(dir:String)->int:
	var sum:=0
	for n in ours(dir): sum+=size_of(dir.path_join(n))
	return sum

func open(dir:String)->bool:
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return false
	tidy(dir)
	prune(dir)
	var t:=Time.get_datetime_dict_from_system()
	path=dir.path_join("%s%04d-%02d-%02d_%02d-%02d-%02d_%d.txt"%[HEAD,t.year,t.month,t.day,t.hour,t.minute,t.second,OS.get_process_id()])
	if FileAccess.file_exists(path) or FileAccess.file_exists(path.trim_suffix(".txt")+MARK+".txt"):
		path=path.trim_suffix(".txt")+"_%d.txt"%Time.get_ticks_usec()
	file=FileAccess.open(path,FileAccess.WRITE)
	return file!=null

# A match has gone on for a minute: the file of this launch gets the mark in its name and goes on.
func keep():
	if file==null or MARK in path: return
	flush()
	if file==null: return
	var to:=path.trim_suffix(".txt")+MARK+".txt"
	file=null
	if DirAccess.rename_absolute(path,to)==OK: path=to
	file=FileAccess.open(path,FileAccess.READ_WRITE)
	if file: file.seek_end()

func _init():
	name="Journal"
	process_mode=Node.PROCESS_MODE_ALWAYS
	from=Time.get_ticks_usec()
	last=from

func header():
	var screen:=DisplayServer.window_get_current_screen()
	var size:=DisplayServer.window_get_size()
	var full:=DisplayServer.screen_get_size(screen)
	put("ЖУРНАЛ «4 элемента»",Time.get_datetime_string_from_system(false,true))
	put("сборка",Build.label() if Build.label()!="" else "без номера")
	put("карта","— (пишется в начале партии)")
	put("режим","меню (режим партии пишется в её начале)")
	put("экран","монитор %d из %d, %d×%d %d Гц; окно %d×%d, режим окна %d"%[screen+1,DisplayServer.get_screen_count(),full.x,full.y,int(DisplayServer.screen_get_refresh_rate(screen)),size.x,size.y,DisplayServer.window_get_mode()])
	put("система","%s, %s, свои танки %s"%[OS.get_name(),RenderingServer.get_video_adapter_name(),"вкл" if Tank.own_models else "выкл"])
	flush()

func put(what:String,more:String=""):
	if Build.friend() and not gameplay(what): return
	if file==null: return
	var t:=(Time.get_ticks_usec()-from)/1e6
	lines.append("%10.3f  %s%s"%[t,what,"" if more=="" else ": "+more])
	fresh.append([t,lines[-1]])
	while fresh[0][0]<t-FRESH: fresh.pop_front()

func flush():
	if file==null or lines.is_empty(): return
	var block:="\n".join(lines)+"\n"
	lines.clear()
	written+=block.to_utf8_buffer().size()
	file.store_string(block)
	file.flush()
	if file.get_error()!=OK or written>ONE:
		if written>ONE: file.store_string("дальше не пишется: файл больше %d МБ\n"%(ONE/1024/1024))
		file=null

func close():
	if course!=null: course.leave(true)
	course=null
	put("выход из игры")
	flush()
	file=null
	if live==self: live=null
func _exit_tree():
	if live==self: close()

# ---------- what the player does ----------
func _input(e):
	if Build.friend(): return
	if e is InputEventKey:
		if e.echo: return
		var code:int=e.physical_keycode if e.physical_keycode else e.keycode
		put("клавиша %s"%("вниз" if e.pressed else "вверх"),"%s%s%s%s маска=%d"%["Ctrl+" if e.ctrl_pressed and code!=KEY_CTRL else "","Shift+" if e.shift_pressed and code!=KEY_SHIFT else "",
			"Alt+" if e.alt_pressed and code!=KEY_ALT else "",OS.get_keycode_string(code),Input.get_mouse_button_mask()])
	elif e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:
			if e.pressed: put("колесо %s"%["вверх","вниз","влево","вправо"][e.button_index-MOUSE_BUTTON_WHEEL_UP],"%s маска=%d, под курсором %s"%[at(e.position),e.button_mask,under(e.position)])
			return
		var which:String={MOUSE_BUTTON_LEFT:"левая",MOUSE_BUTTON_RIGHT:"правая",MOUSE_BUTTON_MIDDLE:"средняя"}.get(e.button_index,"кнопка %d"%e.button_index)
		put("мышь %s %s%s"%[which,"вниз" if e.pressed else "вверх"," (двойной)" if e.double_click else ""],"%s маска=%d, под курсором %s"%[at(e.position),e.button_mask,under(e.position)])
	elif e is InputEventMouseMotion:
		var now:=(Time.get_ticks_usec()-from)/1e6
		if now-moved_at<MOVE_EVERY: return
		moved_at=now
		put("курсор","%s маска=%d, под курсором %s"%[at(e.position),e.button_mask,under(e.position)])

static func at(p:Vector2)->String: return "(%d,%d)"%[int(p.x),int(p.y)]
# What lies under the pointer: a button of a page or a plate, else a machine or a house, else the ground.
func under(p:Vector2)->String:
	if shell==null: return "—"
	var page=shell.screens
	if page.visible and page.page!="":
		var z=page.zone_at(p-page.position)
		return "меню %s, %s"%[page.page,"кнопка "+z.id if z else "пусто"]
	var s=shell.session
	if not is_instance_valid(s):
		return "зал меню"
	if shell.hud and shell.hud.visible:
		for q in shell.hud.panes:
			if q.visible and Geometry2D.is_point_in_polygon((p-q.position)/q.k(),q.outline):
				var z=q.zone_at(p-q.position)
				return "плашка %s%s"%[q.get_script().resource_path.get_file().get_basename(),", кнопка "+z.id if z else ""]
	var u=s.controls.pick.at(p,s.selection.team)
	if u: return "%s #%d стороны %d"%[u.kind,u.id,u.team]
	var g=s.controls.ground_at(p)
	return "земля (%.0f,%.0f)"%[g.x,g.y] if g!=null else "пусто"

# An order of the player and what the game answered (rts/controls.gd issue).
func order(list:Array,o:Dictionary,queued:bool,answer:Dictionary):
	var words:PackedStringArray=[]
	for k in o:
		if k=="type": continue
		var v=o[k]
		if v is Object: v="%s #%d"%[v.kind,v.id] if "kind" in v else "предмет"
		elif v is Array: v="%d шт."%v.size()
		words.append("%s=%s"%[k,v])
	var told:="принят: %d из %d"%[answer.done.size(),list.size()]
	if answer.reason!="": told+=(", отказ части: " if not answer.done.is_empty() else ", отказ: ")+answer.reason
	put("приказ %s%s"%[o.get("type","?")," в очередь" if queued else ""],"%s -> %s"%[" ".join(words),told])

# Harm between tanks, told by rts/duel_fight.gd.
func hit(t,by,ramming:bool):
	if course!=null: course.hit(t,by,ramming)

# ---------- what is watched ----------
func changed(key:String,value)->bool:
	if seen.has(key) and seen[key]==value: return false
	seen[key]=value
	return true

func _notification(what):
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT: put("окно потеряло фокус")
		NOTIFICATION_APPLICATION_FOCUS_IN: put("окно получило фокус")
		NOTIFICATION_WM_MOUSE_EXIT: put("курсор ушёл из окна")
		NOTIFICATION_WM_MOUSE_ENTER: put("курсор вернулся в окно")
		NOTIFICATION_WM_CLOSE_REQUEST: put("просьба закрыть окно")

func _process(_delta):
	# the last child of the root is the first to get an event, before a page of the menu takes a key for itself
	var top:=get_tree().root
	if get_index()<top.get_child_count()-1: top.move_child.call_deferred(self,-1)
	var now:=Time.get_ticks_usec()
	var ms:=(now-last)/1000.
	last=now
	frames+=1
	worst=maxf(worst,ms)
	second+=ms/1000.
	if ms>SLOW: put("провал кадра","%.0f мс"%ms)
	watch()
	if second>=1.:
		put("кадры","%.0f в секунду, худший %.0f мс"%[frames/second,worst])
		if is_instance_valid(session): put("камера",camera())
		second=0.
		frames=0
		worst=0.
		flush()

func camera()->String:
	var c=session.cam
	return "место (%.1f,%.1f) масштаб %.1f протяжка=%s край=%s замок_края=%s мышь камеры %s"%[c.focus.x,c.focus.z,c.size,c.dragging,c.edge_of(c.mouse) if c.mouse.x>=0. else "вне окна",c.edge_lock,at(c.mouse)]

func watch():
	if shell==null: return
	var page:String=shell.screens.page if shell.screens.visible else ""
	if changed("page",page):
		put("экран меню",page if page!="" else "закрыт")
		if page=="result":
			var r:Dictionary=shell.screens.result
			put("партия окончена","%s, %s, %d:%02d"%["победа" if r.get("won") else "поражение",r.get("text",""),int(r.get("time",0))/60,int(r.get("time",0))%60])
			if course!=null: course.finish(r)
	# a match still being put together behind the loading page has no bots yet: it is followed once it is whole
	var s=shell.session if is_instance_valid(shell.session) and shell.session.sim!=null and shell.session.controls!=null and not shell.building else null
	if s!=session: follow(s)
	if s==null: return
	if course!=null: course.step()
	var c=s.controls
	if changed("paused",c.paused): put("пауза" if c.paused else "игра идёт")
	var cam=s.cam
	if changed("drag",cam.dragging): put("камера: протяжка "+("началась" if cam.dragging else "кончилась"),camera())
	var v:Vector2=cam.push()
	if changed("push",v):
		if v==Vector2.ZERO: put("камера: прокрутка стоп")
		else:
			var edge:Vector2=cam.edge_of(cam.mouse) if cam.edge_scroll and cam.mouse.x>=0. and not cam.dragging and not cam.edge_lock else Vector2.ZERO
			put("камера: прокрутка %s"%v,("край экрана %s "%edge if edge!=Vector2.ZERO else "")+("клавиши" if v!=edge else "")+" мышь камеры "+at(cam.mouse))
	if changed("lock",cam.edge_lock): put("камера: замок края "+("включён" if cam.edge_lock else "снят"))

func follow(s):
	if course!=null: course.leave(false)
	course=null
	if session!=null: put("партия закрыта")
	session=s
	for key in ["paused","drag","push","lock","picked"]: seen.erase(key)
	if s==null: return
	seen.merge({"paused":false,"drag":false,"push":Vector2.ZERO,"lock":false,"picked":[]})
	var sim=s.sim
	var sides:=range(sim.sides.size()).map(func(n): return "%d %s %s"%[n,sim.sides[n].get("faction","?"),"ты" if n==sim.player else str(shell.seats[n].level) if n<shell.seats.size() else "?"])
	put("партия начата","карта=%s режим=%s стороны: %s"%[shell.world.map_name,shell.kind,", ".join(sides)])
	s.controls.note.connect(func(text): put("игра говорит",text))
	s.controls.mode_changed.connect(func(m): put("режим приказа",m if m!="" else "обычный"))
	s.selection.changed.connect(picked.bind(s))
	course=Match_.new(self,shell,s)

func picked(s):
	var list:Array=s.selection.picked
	var ids:=list.map(func(u): return u.id)
	if not changed("picked",ids): return
	put("выбор",", ".join(list.slice(0,12).map(func(u): return "%s #%d стороны %d"%[u.kind,u.id,u.team]))+("" if list.size()<=12 else " и ещё %d"%(list.size()-12)) if list else "пусто")
