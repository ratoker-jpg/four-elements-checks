extends "res://rts/ui/pane.gd"
# "Mark": the picture stands, the owner writes a few words, and a folder gets the frame with the interface and without it,
# his words, where the camera and the pointer were and what was under it, and the last half minute of the journal.
# The folder «метки» lies beside the journal (play/метки). Nothing is sent anywhere. RTS_MARKS moves it, for the checks.
const Build=preload("res://rts/ui/build.gd")
const Names=preload("res://rts/names.gd")
const UiState=preload("res://rts/ui_state.gd")
const Pencil=preload("res://rts/dev/pencil.gd")
const Notes=preload("res://rts/replay/notes.gd")
const Log=preload("res://rts/replay/log.gd")
const WIDE=760.
const ROOM=140.              # the plate without the field
const FIELD=20.              # of the letters
const ROWS=10                # a longer dictation than this scrolls
const PIC=".png"
const TEXT=".txt"
var dev
var typing=false
var busy=false              # the frames are being taken
var edit=TextEdit.new()
var lines_shown=0
var last=""                 # the folder of the last mark
var shot_with:Image
var shot_bare:Image
var facts=PackedStringArray()
var tail=PackedStringArray()
var stood=false             # the world was still already
var pencil=Pencil.new()      # the red line over the still frame; the developer's window puts it under this plate
var view_:=Vector3.ZERO      # the camera at the key: x, z, zoom
var at_clock:=0.             # the moment of the match the key was pressed
var things:=[]               # the machines and houses of the screen as they stood at the key
var on_top=false             # the plate stands at the top: the pointer was low at the key, the place under it stays open
var orders:={}               # over a replay: id -> the row of the journal with what it was doing at that moment
var was_playing=false        # the replay was going when the key was pressed
var later:=[]                # marks of a live match whose ten seconds after the moment are not played yet

# The replay on the screen, if one is watched (its deck is a session with nothing reckoned in it).
func deck():
	var r=dev.shell.replay
	return r.deck if r!=null and is_instance_valid(r) else null
# What the mark is about: the match, else the replay, else nothing (the menu).
func scene(): return dev.session if dev.session else deck()
# The journal beside the replay on the screen; "" when there is none.
func replay_journal()->String:
	var path:String=Log.beside(dev.shell.replay.film.path)
	return path if FileAccess.file_exists(path) else ""

func _ready():
	hud=self
	super._ready()
	visible=false
	edit.placeholder_text="Что не так? Пара слов"
	edit.add_theme_font_override("font",Look.font(600))
	edit.context_menu_enabled=false
	edit.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	edit.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	edit.caret_blink=true
	add_child(edit)
	pencil.mark=self
func k()->float:
	var s=get_viewport_rect().size
	return minf(s.y/1080.,s.x/1500.)
func moving()->bool: return false
func passing()->bool: return false
func tip(_pane,_z): pass
func refuse(_r): pass

func paint():
	var tall:float=units.y
	plate(.35,.2)
	var standing:bool=(dev.session==null or dev.frozen) and (deck()==null or not deck().playing)
	say("Метка: мир стоит" if standing else "Метка: мир идёт, кадр снят в момент F9",22,28,20,Look.TXT,800)
	if scene():
		var on:=runs()
		var q=button_face(Rect2(22,tall-86,250,40),KEY,"runs",on,false)
		say("Мир при метке: "+("идёт" if on else "замирает"),q.get_center().x,q.get_center().y,15,Look.TXT,700,.5)
		zone(Rect2(22,tall-86,250,40),"runs","","",func(_e): set_runs(not runs()))
	else: say("обведи мышью, что не так",WIDE-22,28,14,Look.DIM,600,1.)
	for b in [["save","Сохранить",WIDE-352],["drop","Отмена",WIDE-180]]:
		var r=button_face(Rect2(b[2],tall-86,158,40),KEY,b[0],b[0]=="save",false)
		say(b[1],r.get_center().x,r.get_center().y,16,Look.TXT,700,.5)
		var id:String=b[0]
		zone(Rect2(b[2],tall-86,158,40),id,"","",func(_e): save() if id=="save" else drop())
	say("Левая кнопка: рисовать  ·  Ctrl+Z: убрать штрих",22,tall-26,13,Look.DIM,600)
	say("Enter: сохранить  ·  Shift+Enter: новая строка  ·  Esc: отмена",WIDE-22,tall-26,13,Look.DIM,600,1.)

# Rows of the field as they are on the screen, a wrapped line counts for each of its rows.
func rows()->int:
	var n:=0
	for i in edit.get_line_count(): n+=1+edit.get_line_wrap_count(i)
	return n
func lay():
	edit.add_theme_font_size_override("font_size",maxi(11,roundi(FIELD*k())))
	var line:=maxf(1.,edit.get_line_height())
	lines_shown=clampi(rows(),2,ROWS)
	var field:float=ceilf(lines_shown*line+edit.get_theme_stylebox("normal").get_minimum_size().y+2.)
	units=Vector2(WIDE,ROOM+field/k())
	plain()
	var view=get_viewport_rect().size
	position=Vector2((view.x-WIDE*k())*.5,10. if on_top else view.y-units.y*k()-10.).round()
	home=position
	size=(units*k()).ceil()
	edit.position=Vector2(20,46)*k()
	edit.size=Vector2(WIDE*k()-40*k(),field)
	queue_redraw()
static func cut_rows(dir:String,journal:String,clock:float):
	var f:=FileAccess.open(dir.path_join("журнал_партии"+TEXT),FileAccess.WRITE)
	if f: f.store_string("\n".join(Log.cut(journal,clock-30.,clock+10.))+"\n")
# A live match writes on: the rows are cut again when the ten seconds are over, or the match is (all: at once).
func after(all:=false):
	for q in later.duplicate():
		var there:=is_instance_valid(q.sim)
		if there and not all and q.sim.clock<float(q.at)+10.5 and q.sim.winner<0: continue
		if there and q.sim.has_meta("journal"): q.sim.get_meta("journal").flush()
		cut_rows(q.dir,q.journal,q.at)
		later.erase(q)
func _exit_tree(): after(true)

# The plate grows with the words, Handy puts a whole paragraph at once.
func _process(dt):
	super._process(dt)
	if later: after()
	if typing and clampi(rows(),2,ROWS)!=lines_shown: lay()

func grab()->Image:
	if DisplayServer.get_name()=="headless": return Image.create(int(get_viewport_rect().size.x),int(get_viewport_rect().size.y),false,Image.FORMAT_RGB8)
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

func begin():
	if typing or busy or dev.shell.building: return
	busy=true
	stood=dev.frozen
	var shown=scene()
	if dev.session:
		if not stood and not runs(): dev.freeze(true)
	elif shown:
		was_playing=shown.playing
		shown.held=true
		if not runs(): shown.playing=false
	if shown:
		shown.controls.deaf=true
		shown.controls.release()
	at_clock=shown.sim.clock if shown else 0.
	if shown: view_=Vector3(shown.cam.focus.x,shown.cam.focus.z,shown.cam.size)
	orders={}
	if deck() and replay_journal()!="": orders=Log.orders_at(replay_journal(),deck().sim.units.keys(),at_clock)
	facts=tell()
	things=seen_things()
	on_top=get_viewport().get_mouse_position().y>get_viewport_rect().size.y*.62
	tail=PackedStringArray()
	if Journal.live!=null:
		for q in Journal.live.fresh: tail.append(q[1])
	shot_with=await grab()
	# everything drawn over the world is put away for one frame or two
	var hidden=get_tree().root.find_children("*","CanvasLayer",true,false).filter(func(n): return n.visible)
	for n in hidden: n.visible=false
	if DisplayServer.get_name()!="headless": await RenderingServer.frame_post_draw
	shot_bare=await grab()
	for n in hidden: if is_instance_valid(n): n.visible=true
	busy=false
	typing=true
	visible=true
	edit.text=""
	pencil.open(shot_with)
	lay()
	edit.grab_focus()

func drop():
	if not typing: return
	typing=false
	visible=false
	pencil.shut()
	edit.release_focus()
	if dev.session and is_instance_valid(dev.session):
		dev.session.controls.deaf=false
		if not stood and dev.frozen: dev.freeze(false)
	elif deck():
		var d=deck()
		d.controls.deaf=false
		d.held=false
		d.playing=was_playing

# Whether the world goes on while a mark is written. Off as the game ships; kept beside the marks.
static func settings()->String: return folder().path_join("настройки.cfg")
static func runs()->bool:
	var c:=ConfigFile.new()
	return c.load(settings())==OK and bool(c.get_value("mark","runs",false))
func set_runs(on:bool):
	var c:=ConfigFile.new()
	c.load(settings())
	c.set_value("mark","runs",on)
	DirAccess.make_dir_recursive_absolute(folder())
	c.save(settings())
	# an open mark obeys at once; a world that stood before the key stays standing
	if typing and dev.session and is_instance_valid(dev.session) and not stood:
		dev.freeze(not on)
		edit.grab_focus()
	elif typing and deck():
		deck().playing=on and was_playing
		edit.grab_focus()
	queue_redraw()
	dev.panel.queue_redraw()

static func folder()->String: return Notes.folder()

func save():
	if not typing: return
	var words=edit.text.strip_edges()
	if pencil.drawing: pencil.finish()
	var stamp=Time.get_datetime_string_from_system(false).replace("T","_").replace(":","-")
	var dir=folder().path_join(stamp)
	var n=2
	while DirAccess.dir_exists_absolute(dir):
		dir=folder().path_join(stamp+"_%d"%n)
		n+=1
	var made=DirAccess.make_dir_recursive_absolute(dir)==OK
	if made:
		if shot_with: shot_with.save_png(dir.path_join("кадр_с_интерфейсом"+PIC))
		if shot_bare: shot_bare.save_png(dir.path_join("кадр_без_интерфейса"+PIC))
		var drawn=PackedStringArray()
		if not pencil.strokes.is_empty():
			if shot_with:
				var with_lines:Image=shot_with.duplicate()
				pencil.paint_into(with_lines)
				with_lines.save_png(dir.path_join("кадр_со_штрихами"+PIC))
			drawn=PackedStringArray(["","нарисовано (кадр_со_штрихами.png):"])
			drawn.append_array(pencil.told(things))
		else: pencil.picked=[]
		drawn.append_array(joined(dir))
		var f=FileAccess.open(dir.path_join("метка"+TEXT),FileAccess.WRITE)
		made=f!=null
		if f:
			f.store_string(words+"\n\n"+"\n".join(facts+drawn)+"\n")
			f=FileAccess.open(dir.path_join("журнал_30с"+TEXT),FileAccess.WRITE)
			f.store_string("\n".join(tail)+"\n" if tail else "Журнал в этом запуске не пишется.\n")
	last=dir.get_file() if made else ""
	if made and scene() and is_instance_valid(scene()):
		page(dir,words)
		tie(dir,words)
		var r=dev.shell.replay
		if r: r.notes=Notes.of(r.film.path,r.film.head)       # on the line and in the list at once
	Journal.note("метка",dir+": "+words)
	drop()
	dev.say("Метка сохранена" if made else "Метка не записалась: "+dir)

# The replay and the journal of the match, and the rows of it around the moment. A replay is whole, so ten seconds after
# the moment are there too; a match still going on gives what has happened.
func joined(dir:String)->PackedStringArray:
	var out:=PackedStringArray()
	var journal:=""
	var film:=""
	if deck():
		film=dev.shell.replay.film.path
		journal=replay_journal()
	elif dev.session and dev.session.sim.has_meta("tape_key"):
		film=str(dev.session.sim.get_meta("tape_key").file)
		if dev.session.sim.has_meta("journal"):
			var live=dev.session.sim.get_meta("journal")
			live.flush()
			journal=live.path
	if film=="": return out
	out.append_array(["","повтор: "+film.get_file(),"журнал партии: "+(journal.get_file() if journal!="" else "нет")])
	if journal=="": return out
	cut_rows(dir,journal,at_clock)
	if not deck(): later.append({"dir":dir,"journal":journal,"at":at_clock,"sim":dev.session.sim})
	var named:Dictionary=Log.orders_at(journal,pencil.picked,at_clock)
	if not pencil.picked.is_empty():
		out.append("номера обведённых: "+", ".join(pencil.picked.map(func(id): return "№%d"%id)))
		for id in pencil.picked: out.append("  №%d по журналу: %s"%[id,named.get(id,"строк о приказе нет (не машина)")])
	return out

# One page for a match beside its marks: the minute, the words, where the mark lies. Named by the moment the match started,
# so a mark made over its replay lands on the same page; a match with no replay: by its first mark.
func page(dir:String,words:String):
	var sim=scene().sim
	var date:=""
	if deck(): date=str(dev.shell.replay.film.head.date)
	elif sim.has_meta("tape_key"): date=str(sim.get_meta("tape_key").date)
	if date!="": sim.set_meta("marks_page",folder().path_join("партия_"+date.replace(" ","_").replace("T","_").replace(":","-")+".md"))
	elif not sim.has_meta("marks_page"): sim.set_meta("marks_page",folder().path_join("партия_"+dir.get_file()+".md"))
	var path:String=sim.get_meta("marks_page")
	var old:=FileAccess.get_file_as_string(path)
	if old=="": old="# Метки партии\n\nКарта: %s · первая метка: %s\n\n| Время партии | Слова | Метка |\n|---|---|---|\n"%[str(dev.shell.world.map_name),Time.get_datetime_string_from_system(false,true)]
	var said:=words.replace("\r","").replace("\n"," ").replace("|","/")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f: f.store_string(old+"| %s | %s | [%s](%s/метка%s) |\n"%[exact(at_clock),said if said!="" else "(без слов)",dir.get_file(),dir.get_file(),TEXT])

# What the screen of a replay needs to show this mark. Nothing when the match is not being recorded.
func tie(dir:String,words:String):
	var key={}
	if deck():
		var film=dev.shell.replay.film
		key={"file":film.path.get_file(),"map":film.head.map,"seed":str(film.head.seed),"date":film.head.date}
	else:
		var sim=dev.session.sim
		if sim.has_meta("tape_key"): key=sim.get_meta("tape_key").duplicate()
		elif sim.has_meta("tape"): key={"file":sim.get_meta("tape").path.get_file()}
	if key.is_empty(): return
	key.merge({"ms":int(round(at_clock*1000.)),"words":words,"x":view_.x,"z":view_.y,"zoom":view_.z,"picked":pencil.picked})
	var f:=FileAccess.open(dir.path_join(Notes.FILE),FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(key))

# The plate itself: the pencil does not draw where its words and buttons are.
func holds_point(p:Vector2)->bool: return visible and Rect2(position,size).has_point(p)
func ground_at(p:Vector2): return scene().controls.ground_at(p) if scene() and is_instance_valid(scene()) else null
# The camera is held while the frame is being taken and written about: the strokes lie on the same ground.
func holds_camera()->bool: return typing or busy

# The keys of an open mark; true: eaten.
func key(e:InputEventKey)->bool:
	if not e.pressed: return false
	var code=e.physical_keycode if e.physical_keycode else e.keycode
	match code:
		KEY_ESCAPE: drop()
		KEY_ENTER,KEY_KP_ENTER:
			if e.shift_pressed: edit.insert_text_at_caret("\n")
			else: save()
		KEY_Z:
			if not e.ctrl_pressed: return false
			return pencil.undo()       # no stroke left: Ctrl+Z is the words' again
		_: return false
	return true

# What could be pointed at: every machine and house on the screen that is not hidden by the fog.
func seen_things()->Array:
	var out=[]
	var s=scene()
	if s==null: return out
	var screen=get_viewport().get_visible_rect()
	for u in s.sim.units.values():
		if u.body==null or not u.body.is_visible_in_tree(): continue
		var r:Rect2=s.controls.pick.rect(u)
		if not screen.intersects(r): continue
		out.append({"id":u.id,"words":unit_words(u),"base":s.cam.project(u.body.global_position),"mid":r.get_center(),"rect":r})
	return out

# What is known of the moment the key was pressed.
func tell()->PackedStringArray:
	var out=PackedStringArray()
	out.append("сборка: "+(Build.label() if Build.label()!="" else "без номера"))
	out.append("когда: "+Time.get_datetime_string_from_system(false,true))
	out.append("скорость кадра: %d в секунду"%int(Engine.get_frames_per_second()))
	var s=scene()
	if s==null:
		out.append("место: меню")
		return out
	var sim=s.sim
	var mouse:Vector2=get_viewport().get_mouse_position()
	out.append("карта: "+str(dev.shell.world.map_name))
	out.append("время партии: "+exact(sim.clock))
	out.append("сторона: "+side_words())
	if deck():
		out.append("место: повтор "+dev.shell.replay.film.path.get_file())
		out.append("скорость повтора: ×%s%s"%[str(deck().speed).replace(".",","),"" if was_playing else ", стоял на паузе"])
	else: out.append("скорость партии: ×%s%s"%[str(dev.speed).replace(".",","),", наблюдатель" if dev.observer else ""])
	out.append("камера: место (%.1f, %.1f), масштаб %.1f"%[s.cam.focus.x,s.cam.focus.z,s.cam.size])
	var g=s.controls.ground_at(mouse)
	out.append("курсор: на экране (%d, %d), на земле %s"%[mouse.x,mouse.y,"(%.1f, %.1f)"%[g.x,g.y] if g!=null else "мимо земли"])
	var u=s.controls.pick.at(mouse,s.selection.team)
	out.append("под курсором: "+(unit_words(u) if u else "пусто"))
	for q in s.selection.picked.slice(0,8): out.append("выделено: "+unit_words(q))
	return out
static func exact(clock:float)->String:
	var cs:=int(round(clock*100.))
	return "%d:%02d.%02d"%[cs/6000,(cs/100)%60,cs%100]
# Whom the owner plays for, or through whose eyes the match is watched.
func side_words()->String:
	var s=scene()
	var name_:=func(n): return "%s (сторона %d)"%[Look.TITLES[s.sim.sides[n].faction],n]
	if deck():
		var eyes:int=dev.shell.replay.view
		return "повтор, вся карта" if eyes<0 else "повтор, смотрю глазами: "+name_.call(eyes)
	if not dev.observer: return "играю за: "+name_.call(s.selection.team)
	if dev.eyes<0: return "смотрю за всеми сразу (играют боты)"
	return "смотрю глазами: "+name_.call(dev.eyes)
func unit_words(u)->String:
	var sim=scene().sim
	var what=UiState.NAMES.get(u.kind,u.kind)
	var level=""
	var hp=""
	if u.combat():
		what="танк %s + %s"%[Names.HULLS[u.body.hull_type],Names.GUNS[u.body.turret_type]]
		level=", корпус M%d, пушка M%d"%[u.body.hull_mod,u.body.turret_mod]
		hp="%d из %d"%[u.body.hp,u.body.max_hp]
	else:
		hp="%d из %d"%[u.hp_left,u.full]
		if u.job.has("level"): level=", уровень %d"%int(u.job.level)
	var order="приказ "+str(u.order.get("type","нет"))
	# a replay keeps no orders: they are read from the journal beside it
	if deck():
		var row:String=orders.get(u.id,"")
		order="приказ по журналу: "+row.substr(row.find("приказ=")+7).get_slice(" | место=",0) if row!="" else ("приказ: в журнале нет" if u.m!=null else "")
		if order!="" and not order.begins_with("приказ"): order="приказ "+order
	return "%s #%d, сторона %d (%s)%s, прочность %s, %s%s, в (%.1f, %.1f)"%[what,u.id,u.team,sim.sides[u.team].faction,level,hp,order,
		", построено на %d %%"%int(u.progress*100) if u.building() and u.progress<1. else "",u.pos().x,u.pos().y]
