extends "res://rts/ui/pane.gd"
# Full-screen pages: menu, setup, pause, settings, keys, victory and defeat. Draws over the living map.
const PageLobby=preload("res://rts/ui/page_lobby.gd")
const PageMaps=preload("res://rts/ui/page_maps.gd")
const PageSettings=preload("res://rts/ui/page_settings.gd")
const PageCredits=preload("res://rts/ui/page_credits.gd")
const PageResult=preload("res://rts/ui/page_result.gd")
const PageLoading=preload("res://rts/ui/page_loading.gd")
const PageLessons=preload("res://rts/ui/page_lessons.gd")
const PageNews=preload("res://rts/ui/page_news.gd")
const PageReplays=preload("res://rts/ui/page_replays.gd")
const LEVELS={"easy":"соперник лёгкий","medium":"соперник средний","hard":"соперник сложный"}
var shell
var zoom=1.
var labels=false
var motion=true
var page=""
var from=""                       # where "back" leads
var doubt=""                      # what the page "sure" asks about: restart, surrender, menu
const YES={"restart":"Да, начать заново","surrender":"Да, сдаться","menu":"Да, выйти в меню"}
var pointer=0                     # item under the keyboard
var keyed=false                   # the arrows were used on this page
var loading={"part":0.,"text":"","tip":"","first":false}      # page_loading.gd
var news=null                     # the cards of "Что нового", news_cards.gd
var result={}                     # {won, time, rows:[[name,mine,theirs]]}

func _ready():
	hud=self
	rises=Vector2.ZERO                # a page only fades in: its backdrop stands still
	super._ready()
	get_viewport().size_changed.connect(fit)

# the page plays the part of the hud for the shared drawing code
func k()->float: return minf(size.y/1080.,size.x/1600.) if size.y>0 else 1.
func passing()->bool: return false
func tip(_p,_z): pass
func refuse(_r): pass
func fit():
	size=get_viewport_rect().size
	units=size/k()
	outline=PackedVector2Array([Vector2.ZERO,Vector2(units.x,0),units,Vector2(0,units.y)])
	queue_redraw()
func left()->float: return maxf(0.,(units.x-1920.)*.5)

func open(name:String,back:=""):
	page=name
	from=back
	hot=""
	pointer=0
	keyed=false
	visible=name!=""
	fit()
	if visible: appear()
	PageNews.turn(self,name=="news")

func paint():
	if page: call("draw_"+page)

# ---------- pieces ----------
func backdrop(veil:float): backing().cover(size,k(),Look.own(),veil)
func items()->Array:
	match page:
		"menu": return [["play","Играть",""],["replays","Повторы",""],["lessons","Обучение",""],["settings","Настройки",""],["news","Что нового",""],["quit","Выход",""]]
		"pause":
			if shell.tutor: return [["resume","Вернуться к уроку",""],["lessons","Все уроки",""],["keys","Клавиши",""],["settings","Настройки",""]]+([["dev","Окно разработчика",""]] if shell.dev else [])+[["restart","Урок заново","",GAP],["menu","В меню",""]]
			return [["resume","Вернуться в бой",""],["keys","Клавиши",""],["settings","Настройки",""]]+([["dev","Окно разработчика",""]] if shell.dev else [])+[["restart","Начать заново","",GAP],["surrender","Сдаться",""],["menu","В меню",""]]
		"sure": return [["back","Нет, назад",""],["yes",YES[doubt],""]]
	return []
const ROW=3                       # from here the items of the menu stand in a row, hangar.gd
const GAP=22.                     # what ends the match stands apart from the rest
# The items of a page one under another; the one under the mouse or the arrows is the big button.
func column(x:float,y:float,w:float):
	var list=items()
	for i in list.size():
		var q=list[i]
		var id:String=q[0]
		if q.size()>3:
			line(Vector2(x+24,y+i*64.+q[3]*.5-4),Vector2(x+w-24,y+i*64.+q[3]*.5-4),Look.HAIR)
			y+=q[3]
		var r=Rect2(x,y+i*64.,w,56)
		var on=soft("item"+id,1. if hot==id or (hot=="" and pointer==i) else 0.,.18)
		if on>.5: r=main_face(r,CARD,id)
		else:
			soft(id+"over",0.)
			if on>0.: sheet(r,CARD,Color(1,1,1,.16*on),Color(1,1,1,.05*on))
		say(q[1],x+24+on*6.,r.get_center().y,24,Look.ink(Look.me) if on>.5 else Look.TXT,700)
		zone(Rect2(x,y+i*64.-4,w,64),id,"","",func(_e): act(id))

func button(r:Rect2,id:String,text:String,size_:=20.,off:=false):
	if off:
		sheet(r,CARD,Color(0,.02,.03,.42))
		rim(r,CARD,Look.LINE,Look.HAIR)
	else: r=main_face(r,CARD,id)
	say(text,r.get_center().x,r.get_center().y,size_,Look.OFF if off else Look.ink(Look.me),800,.5)
	zone(r,id,"","",func(_e): act(id),off)
func link(x:float,y:float,id:String,text:String):
	var w=width(text,18,700)
	var r=button_face(Rect2(x,y-29,w+52,58),CARD,id,false,false)
	say(text,r.get_center().x,r.get_center().y,18,Look.TXT,700,.5)
	zone(r,id,"","",func(_e): act(id))
# One of several: the chosen key is lit.
func option(r:Rect2,id:String,text:String,on:bool,size_:=17.,dim:=false):
	r=button_face(r,KEY,id,on,false,Color.TRANSPARENT,.35 if dim else 1.)
	say(text,r.get_center().x,r.get_center().y,size_,Look.TXT if on or hot==id else Look.DIM,700,.5)
	zone(r,id,"","",func(_e): act(id))
func arrow(r:Rect2,id:String,name:String):
	r=button_face(r,CARD,id,false,false)
	icon(name,r.get_center(),24)
	zone(r,id,"","",func(_e): act(id))

# ---------- pages ----------
func draw_menu(): if shell.scene: shell.scene.paint(self)

func draw_setup(): PageLobby.draw(self)
func draw_maps(): PageMaps.draw(self)
var record_status=""
func draw_settings(): PageSettings.draw(self)
func draw_credits(): PageCredits.draw(self)
func draw_lessons(): PageLessons.draw(self)
func draw_first(): PageLessons.first(self)
func draw_news(): PageNews.draw(self)
func draw_replays(): PageReplays.draw(self)
func draw_result(): PageResult.draw(self)
func draw_loading(): PageLoading.draw(self)

# The field stays in sight: the plate stands at the left, only its side of the screen is shaded.
func draw_pause():
	backing().cover(size,k(),Look.own(),.12,true)
	var x=100.
	var y=units.y*.5-294
	slab(Rect2(x-40,y,480,588+GAP+(64 if shell.dev else 0)),24.,Color.TRANSPARENT,.2,.2)
	art("element",Vector2(x+28,y+72),60)
	say("Пауза",x+74,y+62,42,Look.TXT,800)
	say(Look.clock(shell.clock())+", "+("обучение" if shell.tutor else "соперник "+shell.facing if shell.facing else LEVELS[shell.choice.level]),x+76,y+100,16,Look.DIM)
	column(x,y+158,400)

# One slip of the mouse does not end a match.
func draw_sure():
	backing().cover(size,k(),Look.own(),.12,true)
	var x=100.
	var y=units.y*.5-294
	slab(Rect2(x-40,y,480,318),24.,Color.TRANSPARENT,.2,.2)
	art("element",Vector2(x+28,y+72),60)
	say("Точно?",x+74,y+62,42,Look.TXT,800)
	say("Партия идёт "+Look.clock(shell.clock()),x+76,y+100,16,Look.DIM)
	column(x,y+158,400)

func slider(name:String,x:float,y:float,w:float,part:float):
	var id="slider:"+name
	bar(x,y-4,w,part,Look.own(),8)
	var r=13. if hot==id or held==id else 11.
	var q=Rect2(x+w*part-r,y-r,r*2,r*2)
	halo(q,r,Color(0,.03,.04,.5),6.)
	sheet(q,r,Color.WHITE,Color("c9d8dc"))
	zone(Rect2(x-14,y-26,w+28,52),id)

# The second leaf of the settings.
func draw_keys():
	backdrop(.2)
	PageSettings.head(self)
	var boxes=PageSettings.layout(units)
	var x0=boxes.game.position.x+28
	slab(Rect2(x0-28,KEYS-34,1158,546),24.,Look.own(),.1,.1)
	slab(Rect2(x0+1150,KEYS-34,boxes.video.end.x-x0-1150,546),24.,Look.own(),.1,.1)
	key_row(x0,0,0,[["Esc","закрыть"]])
	key_row(x0,0,2,[["F1","свобод.\nрабочий"],["F2","вся\nармия"]])
	key_row(x0,0,4,[["F4","все\nлаборат."]])
	key_row(x0,0,6,[["F5","точка\nкамеры"],["F6","точка\nкамеры"],["F7","точка\nкамеры"],["F8","точка\nкамеры"]])
	key_row(x0,0,11,[["F10","меню,\nпауза"]])
	key_row(x0,1,0,[["`","все\nзаводы"]])
	key_row(x0,1,1,Array("1234567890".split("")).map(func(d): return [d,"группа"])+[["Backspace","штаб",1.6]])
	key_row(x0,2,0,[["Tab","ещё танк,\nслед. тип",1.5],["Q","корпус,\nфорпост"],["W","корпус,\nцех"],["E","корпус,\nстанция"],["R","поворот,\nулучшить"],["T","тир,\nтурель"],["Y",""],["U",""],["I",""],["O",""],["P",""]])
	key_row(x0,3,0,[["Caps Lock","штаб",1.75],["A","атака,\nлаборат."],["S","стоп,\nсепарат."],["D","держать,\nрадар"],["F","патруль,\nзавод"],["G","копать,\nщит"],["H",""],["J",""],["K",""],["L",""],["Enter","собрать танк",1.6]])
	key_row(x0,4,0,[["Shift","очередь приказов",2.25],["Z","корпус,\nмедленнее"],["X","пушка,\nбыстрее"],["C","груз,\nрынок"],["V","сбор,\nреактор"],["B","стройка,\nпушка"],["N",""],["M","ехать"]])
	key_row(x0,5,0,[["Ctrl","+ цифра: группа,\n+ D: снести",2.25]])
	key_row(x0,5,2.35,[["Alt","подписи",1.5]])
	key_row(x0,5,3.9,[["Пробел","к последней тревоге",5.2]])
	var x=x0+1182
	say("Мышь",x,KEYS,20,Look.TXT,800)
	var mouse=[["Левая","выбрать, рамкой — несколько"],["Двойной клик","все такие же на экране"],["Правая","ехать, атаковать, копать, достроить"],["Колесо","ближе и дальше"],["Зажать среднюю","двигать карту"],["Край экрана","двигать карту"]]
	for i in 6:
		var y=KEYS+30.+i*78
		line(Vector2(x,y),Vector2(boxes.video.end.x-32,y),Look.HAIR)
		say(mouse[i][0],x,y+25,17,Look.TXT,700)
		say(mouse[i][1],x,y+51,15,Look.DIM)
	var notes=["Отовсюду: ` (Ё) все заводы, F4 лаборатория, Caps Lock штаб. Та же клавиша ещё раз подряд: камера к следующему.",
		"Завод: Q–T корпус (Титан и Мамонт: Shift+Q и W), A–G и Z–B пушка. Tab: собрать, с Shift пять. Shift+R улучшить, Z, X темп, V сбор.",
		"Лаборатория: буква вещи выбирает её, та же ещё раз изучает дальше. T следующий тир, Tab вкладка. На вкладке корпусов Диктатор: Shift+T.",
		"Здания: R улучшить, Z медленнее, X быстрее, а где буква занята, с Shift. Штаб и Форпост: C сборщик, B строитель. Снести: Ctrl+D.",
		"После B: S сепаратор, E станция, F завод, A лаборатория, Q форпост, C рынок, V реактор, T турель, D радар, W цех, G щит."]
	for i in notes.size(): say(notes[i],x0-22,KEYS+536+i*27,16,Look.DIM,500,0.,boxes.video.end.x-x0)
	button(Rect2(boxes.done.position.x,KEYS+672,280,60),"back","Готово",20)

const KEYS=214.                    # the height of the first row
func key_row(x0:float,row:int,at:float,list:Array):
	for q in list:
		var w=q[2] if q.size()>2 else 1.
		var r=Rect2(x0+at*88,KEYS+row*82,w*88-7,74)
		at+=w
		if q[1]:
			sheet(r,KEY,Color(1,1,1,.17),Color(1,1,1,.07))
			rim(r,KEY,Color(1,1,1,.38),Color(1,1,1,.10))
		else: sheet(r,KEY,Color(0,.02,.03,.16))
		key_name(q[0],r.position.x+8,r.position.y+16,15,Look.TXT if q[1] else Color(Look.TXT,.36),700)
		var words=q[1].split("\n")
		for i in words.size(): if words[i]: say(words[i],r.position.x+8,r.position.y+35+i*16,13,Look.TXT,500)

# ---------- doing ----------
const LEAVES=["settings","keys"]
func act(id:String):
	Journal.note("меню",id+" на странице "+page)
	match id:
		"play": open("setup","menu")
		"replays":
			PageReplays.look()
			open("replays",page)
		"keys","settings":
			# two leaves of one page: "back" leads where it led, nothing fades
			if page in LEAVES: page=id
			else: open(id,page)
		"news","lessons": open(id,page)
		"teach": shell.teach(0)
		"alone":
			shell.profile.asked=true
			shell.profile.save()
			open("menu")
		"maps":
			if shell.lobby.rival()!="": return      # a bot of the tournament plays on its own map
			shell.lobby.open_maps()
			open("maps","setup")
		"record":
			shell.options.recording=not shell.options.recording
			shell.options.save()
			shell.sync_recording()
			record_status="Не удалось начать запись" if shell.play and shell.options.recording and Journal.live==null else ""
		"share": record_status=Journal.share()
		"credits": open("credits",from)          # keeps where the settings lead back to
		"back":
			if page=="credits": open("settings",from)
			else: open(from,"" if from!="setup" else "menu")
		"start": if shell.lobby.reason()=="": shell.begin()
		"restart","surrender","menu":
			if page=="pause":
				doubt=id
				open("sure","pause")
			elif id=="restart": shell.begin()
			elif id=="menu": shell.open_menu()
		"yes":
			match doubt:
				"restart": shell.begin()
				"surrender": shell.surrender()
				"menu": shell.open_menu()
		"resume": shell.resume()
		"dev": shell.dev.from_pause()
		"quit": shell.leave()
		_:
			if id.begins_with("replay"): PageReplays.act(self,id.split(":"))
			else: choose(id.split(":"))
	queue_redraw()

func choose(q:PackedStringArray):
	var l=shell.lobby
	match q[0]:
		"lesson":
			shell.teach(int(q[1]))
			return
		"preset": l.preset(q[1])
		"who": l.set_who(int(q[1]),q[2])
		"rival": l.set_rival(q[1])
		"faction": l.set_faction(int(q[1]),q[2])
		"team": l.set_team(int(q[1]),int(q[2]))
		"seats","kind","leaf":
			if q[0]=="seats": l.seats_shown=int(q[1])
			elif q[0]=="kind": l.kind_shown=q[1]
			l.leaf=l.leaf+int(q[1]) if q[0]=="leaf" else 0
			return
		"take":
			l.take(int(q[1]))
			open("setup","menu")
		"hours": l.hours=q[1]
		"rules":
			shell.options.rules=q[1]
			shell.options.save()
			return
		"set":
			shell.options.set(q[1],str_to_var(q[2]))
			shell.apply()
			return
		_: return
	shell.chosen()

func _gui_input(e):
	# the window of the news: a press past it closes it, the wheel turns the cards wherever the mouse is
	if page=="news" and news and e is InputEventMouseButton and e.pressed:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]: news.roll(-150. if e.button_index==MOUSE_BUTTON_WHEEL_UP else 150.)
		elif not PageNews.box(self).has_point(e.position/k()):
			act("back")
			accept_event()
			return
	super._gui_input(e)
	if page=="maps" and e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		act("leaf:-1" if e.button_index==MOUSE_BUTTON_WHEEL_UP else "leaf:1")
	if page=="menu" and shell.scene: shell.scene.input(e)
	if held.begins_with("slider:") and (e is InputEventMouseMotion or e is InputEventMouseButton):
		var z=zone_of(held)
		if z==null: return
		shell.options.put(held.trim_prefix("slider:"),(e.position.x/k()-z.rect.position.x-14)/(z.rect.size.x-28))
		shell.apply()
		queue_redraw()

# Every key stops here while a page is open.
func _input(e):
	if not visible or not e is InputEventKey: return
	if get_viewport().gui_get_focus_owner() is TextEdit: return      # a mark is being written over the page (417): the words are its own
	get_viewport().set_input_as_handled()
	if not e.pressed or e.echo: return
	var list=items()
	if page=="news" and PageNews.key(self,e.physical_keycode if e.physical_keycode else e.keycode): return
	match e.physical_keycode if e.physical_keycode else e.keycode:
		KEY_ESCAPE,KEY_F10:
			if page=="menu" and shell.scene and shell.scene.trophies: shell.scene.show_wall(false)
			if page=="pause": act("resume")
			elif page in ["setup","keys","settings","maps","sure","credits","news","lessons","replays"]: act("back")
			elif page=="first": act("alone")
		KEY_UP,KEY_DOWN:
			if list.is_empty(): return
			var step=1 if e.physical_keycode==KEY_DOWN else -1
			hot=""
			if not keyed: pointer=-1 if step==1 and page=="menu" else pointer
			keyed=true
			# the row of small keys is one line: up from it is the last word
			pointer=ROW-1 if page=="menu" and step==-1 and pointer>=ROW else posmod(pointer+step,list.size())
			while list[pointer][2]!="": pointer=posmod(pointer+step,list.size())
			queue_redraw()
		KEY_LEFT,KEY_RIGHT,KEY_TAB:
			var code=e.physical_keycode if e.physical_keycode else e.keycode
			if page in LEAVES:
				var to:String=LEAVES[1-LEAVES.find(page)] if code==KEY_TAB else LEAVES[int(code==KEY_RIGHT)]
				if to!=page: act(to)
			elif page=="menu" and keyed and pointer>=ROW and code!=KEY_TAB:
				hot=""
				pointer=clampi(pointer+(1 if code==KEY_RIGHT else -1),ROW,list.size()-1)
				queue_redraw()
		KEY_ENTER,KEY_KP_ENTER:
			if list: act(list[pointer][0])
			elif page=="first": act("teach")
			elif page=="lessons": act("lesson:%d"%PageLessons.next(self))
			elif page=="setup": act("start")
			elif page=="result": act("restart")
			elif page in ["keys","settings","credits","news"]: act("back")
