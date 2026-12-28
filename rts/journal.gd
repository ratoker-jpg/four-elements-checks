extends Node
# What the player does, so that a fault he meets can be found (273): a file per launch in the folder «журнал» beside the
# build, a line per event, seconds from the start. Only what reaches the window of the game, nothing is sent anywhere.
# Started by rts/ui/game.gd for a real launch ("play" with a window), so checks have none. RTS_JOURNAL=0 switches it off.
# A failure to write stops the journal and nothing else. It watches the game and asks little of it: the game tells it of
# a button of a plate, a page of the menu, a command and an order (note, order); the rest is looked at once a frame.
const Build=preload("res://rts/ui/build.gd")
const HEAD="журнал_"
const KEEP=20                        # launches kept, this one among them
const MOST=200*1024*1024             # all the files together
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

static func note(what:String,more:String=""):
	if live!=null: live.put(what,more)

# The journal of a launch, or null: switched off, or nowhere to write.
static func begin(tree:SceneTree,shell_,folder:String=""):
	if OS.get_environment("RTS_JOURNAL")=="0": return null
	var j=new()
	j.shell=shell_
	for dir in ([folder] if folder!="" else [beside(),ProjectSettings.globalize_path("user://"+"журнал")]):
		if j.open(dir): break
	if j.file==null:
		j.free()
		return null
	tree.root.add_child(j)
	live=j
	j.header()
	return j
# Beside the build, not inside it: a fresh build replaces its folder whole (scripts/coord/fresh.sh).
static func beside()->String:
	var here:=OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir()
	return here.path_join("журнал")
# The oldest launches go, so that with the one to come there are no more than KEEP and MOST. Only files of the journal.
static func prune(dir:String,keep:=KEEP,room:=MOST-ONE):
	var names:=Array(DirAccess.get_files_at(dir)).filter(func(n): return n.begins_with(HEAD) and n.ends_with(".txt"))
	names.sort()
	var sizes:=names.map(func(n):
		var f:=FileAccess.open(dir.path_join(n),FileAccess.READ)
		return f.get_length() if f else 0)
	var total:=0
	for s in sizes: total+=s
	while not names.is_empty() and (names.size()>keep-1 or total>room):
		total-=sizes.pop_front()
		DirAccess.remove_absolute(dir.path_join(names.pop_front()))

func open(dir:String)->bool:
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return false
	prune(dir)
	var t:=Time.get_datetime_dict_from_system()
	path=dir.path_join("%s%04d-%02d-%02d_%02d-%02d-%02d_%d.txt"%[HEAD,t.year,t.month,t.day,t.hour,t.minute,t.second,OS.get_process_id()])
	file=FileAccess.open(path,FileAccess.WRITE)
	return file!=null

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
	put("выход из игры")
	flush()
	file=null
	if live==self: live=null
func _exit_tree():
	if live==self: close()

# ---------- what the player does ----------
func _input(e):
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
	var s=shell.session if is_instance_valid(shell.session) and shell.session.sim!=null and shell.session.controls!=null else null
	if s!=session: follow(s)
	if s==null: return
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

func picked(s):
	var list:Array=s.selection.picked
	var ids:=list.map(func(u): return u.id)
	if not changed("picked",ids): return
	put("выбор",", ".join(list.slice(0,12).map(func(u): return "%s #%d стороны %d"%[u.kind,u.id,u.team]))+("" if list.size()<=12 else " и ещё %d"%(list.size()-12)) if list else "пусто")
