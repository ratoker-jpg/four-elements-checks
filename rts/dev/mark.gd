extends "res://rts/ui/pane.gd"
# "Mark": the picture stands, the owner writes a few words, and a folder gets the frame with the interface and without it,
# his words, where the camera and the pointer were and what was under it, and the last half minute of the journal.
# The folder «метки» lies beside the journal (play/метки). Nothing is sent anywhere. RTS_MARKS moves it, for the checks.
const Build=preload("res://rts/ui/build.gd")
const Names=preload("res://rts/names.gd")
const UiState=preload("res://rts/ui_state.gd")
const WIDE=760.
const TALL=150.
const PIC=".png"
const TEXT=".txt"
var dev
var typing=false
var busy=false              # the frames are being taken
var edit=LineEdit.new()
var last=""                 # the folder of the last mark
var shot_with:Image
var shot_bare:Image
var facts=PackedStringArray()
var tail=PackedStringArray()
var stood=false             # the world was still already

func _ready():
	hud=self
	super._ready()
	visible=false
	edit.placeholder_text="Что не так? Пара слов"
	edit.add_theme_font_override("font",Look.font(600))
	edit.context_menu_enabled=false
	add_child(edit)
func k()->float:
	var s=get_viewport_rect().size
	return minf(s.y/1080.,s.x/1500.)
func moving()->bool: return false
func passing()->bool: return false
func tip(_pane,_z): pass
func refuse(_r): pass

func paint():
	plate(.35,.2)
	say("Метка: мир стоит",22,28,20,Look.TXT,800)
	say("Enter: сохранить  ·  Esc: отмена",WIDE-22,28,14,Look.DIM,600,1.)
	for b in [["save","Сохранить",WIDE-352],["drop","Отмена",WIDE-180]]:
		var r=button_face(Rect2(b[2],98,158,40),KEY,b[0],b[0]=="save",false)
		say(b[1],r.get_center().x,r.get_center().y,16,Look.TXT,700,.5)
		var id:String=b[0]
		zone(Rect2(b[2],98,158,40),id,"","",func(_e): save() if id=="save" else drop())

func lay():
	units=Vector2(WIDE,TALL)
	plain()
	var view=get_viewport_rect().size
	position=Vector2((view.x-WIDE*k())*.5,view.y*.62).round()
	home=position
	size=(units*k()).ceil()
	edit.position=Vector2(20,48)*k()
	edit.size=Vector2(WIDE-40,42)*k()
	edit.add_theme_font_size_override("font_size",maxi(11,roundi(20*k())))
	queue_redraw()

func grab()->Image:
	if DisplayServer.get_name()=="headless": return Image.create(4,4,false,Image.FORMAT_RGB8)
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

func begin():
	if typing or busy or dev.shell.building: return
	busy=true
	stood=dev.frozen
	if dev.session:
		if not stood: dev.freeze(true)
		dev.session.controls.deaf=true
		dev.session.controls.release()
	facts=tell()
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
	lay()
	edit.grab_focus()

func drop():
	if not typing: return
	typing=false
	visible=false
	edit.release_focus()
	if dev.session and is_instance_valid(dev.session):
		dev.session.controls.deaf=false
		if not stood and dev.frozen: dev.freeze(false)

static func folder()->String:
	var set_:=OS.get_environment("RTS_MARKS")
	return set_ if set_!="" else Journal.beside().get_base_dir().path_join("метки")

func save():
	if not typing: return
	var words=edit.text.strip_edges()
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
		var f=FileAccess.open(dir.path_join("метка"+TEXT),FileAccess.WRITE)
		made=f!=null
		if f:
			f.store_string(words+"\n\n"+"\n".join(facts)+"\n")
			f=FileAccess.open(dir.path_join("журнал_30с"+TEXT),FileAccess.WRITE)
			f.store_string("\n".join(tail)+"\n" if tail else "Журнал в этом запуске не пишется.\n")
	last=dir.get_file() if made else ""
	Journal.note("метка",dir+": "+words)
	drop()
	dev.say("Метка сохранена" if made else "Метка не записалась: "+dir)

# What is known of the moment the key was pressed.
func tell()->PackedStringArray:
	var out=PackedStringArray()
	out.append("сборка: "+(Build.label() if Build.label()!="" else "без номера"))
	out.append("когда: "+Time.get_datetime_string_from_system(false,true))
	out.append("скорость кадра: %d в секунду"%int(Engine.get_frames_per_second()))
	var s=dev.session
	if s==null:
		out.append("место: меню")
		return out
	var sim=s.sim
	var mouse:Vector2=get_viewport().get_mouse_position()
	out.append("карта: "+str(dev.shell.world.map_name))
	out.append("минута партии: %d:%02d"%[int(sim.clock)/60,int(sim.clock)%60])
	out.append("скорость партии: ×%s%s"%[str(dev.speed).replace(".",","),", наблюдатель" if dev.observer else ""])
	out.append("камера: место (%.1f, %.1f), масштаб %.1f"%[s.cam.focus.x,s.cam.focus.z,s.cam.size])
	var g=s.controls.ground_at(mouse)
	out.append("курсор: на экране (%d, %d), на земле %s"%[mouse.x,mouse.y,"(%.1f, %.1f)"%[g.x,g.y] if g!=null else "мимо земли"])
	var u=s.controls.pick.at(mouse,s.selection.team)
	out.append("под курсором: "+(unit_words(u) if u else "пусто"))
	for q in s.selection.picked.slice(0,8): out.append("выделено: "+unit_words(q))
	return out
func unit_words(u)->String:
	var sim=dev.session.sim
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
	var order=str(u.order.get("type","нет"))
	return "%s #%d, сторона %d (%s)%s, прочность %s, приказ %s%s, в (%.1f, %.1f)"%[what,u.id,u.team,sim.sides[u.team].faction,level,hp,order,
		", построено на %d %%"%int(u.progress*100) if u.building() and u.progress<1. else "",u.pos().x,u.pos().y]
