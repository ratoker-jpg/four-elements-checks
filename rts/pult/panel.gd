extends "res://rts/ui/pane.gd"
# The strip of the paint panel (brief 204): four ready greens, sides, eight sliders, what is looked at, saving. Plates, buttons and letters are those of
# the game (rts/ui/pane.gd). It holds no state of its own: everything is asked from pult.gd at every drawing.
const Knobs=preload("res://rts/pult/knobs.gd")
const WIDE=440.
const TALL=1021.
const IN=24.                          # from the edge of the plate
const ROW=68.                         # of a slider with words under it
const PAINT=53.                       # of one without
const NAMES=["Зелёный А","Зелёный Б","Изумрудный В","Изумрудный Г"]
const TELLS=["с рисунков зданий","с глины","глубокий, твой выбор","светлее и живее"]
var p                                 # pult.gd
var chosen=""                         # the slider of the arrow keys
func _init(): rises=Vector2(24,0)
func face_of(): return 1
func measure():
	units=Vector2(WIDE,TALL)
	plain()
func accent()->Color: return Look.COATS[p.side]

func paint():
	plate(.35,.25)
	var w=WIDE-IN*2.
	say("Пульт краски",IN,38,27,Look.TXT,800)
	say(p.state_word(),WIDE-IN,40,14,Look.DIM if p.same() else accent().lightened(.35),600,1.)
	# the ready greens, two in a row
	var y=64.
	for i in 4:
		var k_=p.store.KEYS[i]
		var s=p.store.sets[k_]
		var r=Rect2(IN+(i%2)*(w+10)*.5,y+(i/2)*61,(w-10)*.5,54)
		var on:bool=p.sheet==k_ and not p.was
		var b=button_face(r,CARD,"set"+k_,on,not s.ok,Look.COATS.green)
		if s.ok:
			var dot=Rect2(b.position.x+12,b.position.y+14,24,24)
			sheet(dot,12,Color(s.green).lightened(.12),Color(s.green))
			rim(dot,12,Color(1,1,1,.7),Color(1,1,1,.3))
		var x=b.position.x+(46 if s.ok else 14)
		say(NAMES[i],x,b.position.y+17,16,Look.TXT if s.ok else Look.OFF,700)
		say(TELLS[i] if s.ok else s.why,x,b.position.y+35,13,Look.DIM if s.ok else Look.ENERGY,500,0.,b.end.x-x-8)
		zone(r,"set"+k_,"","",func(_e): p.take(k_),not s.ok,"%s: %s"%[NAMES[i],s.why])
	# whose tank it is
	y+=124
	var words=["Зелёный","Голубой","Жёлтый","Фиолетовый"]
	var letters=words.map(func(t): return width(t,14,700))
	var air=(w-24-letters.reduce(func(a,b): return a+b))*.25
	var from=IN
	for i in 4:
		var side=["green","cyan","yellow","purple"][i]
		var r=Rect2(from,y,letters[i]+air,40)
		from+=r.size.x+8
		var b=button_face(r,KEY,"side"+side,p.side==side,false,Look.COATS[side])
		if p.side!=side: sheet(Rect2(b.position.x+KEY,b.end.y-6,b.size.x-KEY*2,3),1.5,Color(Look.COATS[side],.85))
		say(words[i],b.get_center().x,b.get_center().y,14,Look.TXT,700 if p.side==side else 500,.5,b.size.x-8)
		zone(r,"side"+side,"","",func(_e): p.turn_side(side))
	# the sliders
	y+=62
	for q in Knobs.LIST:
		knob(q,y,w)
		y+=PAINT if q.has("paint") else ROW
	y+=6
	mark(IN+7,y-8)
	say("как в игре сейчас; двойной щелчок вернёт сюда",IN+20,y-6,13,Look.DIM,500,0.,w-20)
	# what is looked at
	y+=14
	pair(y,IN,w,["Вблизи","С обычной высоты"],["near","far"],0 if p.near() else 1,func(i): p.come(i==0))
	y+=46
	pair(y,IN,(w-10)*.5,["Трава","Дорога"],["grass","road"],0 if p.ground=="grass" else 1,func(i): p.stand_on(["grass","road"][i]))
	pair(y,IN+(w+10)*.5,(w-10)*.5,["День","Ночь"],["day","night"],1 if p.night else 0,func(i): p.dark(i==1))
	# as it was, all back
	y+=54
	var a=button_face(Rect2(IN,y,w*.56,46),KEY,"was",p.was,false,Look.ENERGY)
	say("Показать, как было",a.get_center().x,a.get_center().y-(7 if k()>.6 else 0),15,Look.TXT,700,.5,a.size.x-12)
	say("пока держишь, или Пробел",a.get_center().x,a.get_center().y+11,12,Look.DIM,500,.5,a.size.x-12)
	zone(Rect2(IN,y,w*.56,46),"was")
	var r=Rect2(IN+w*.56+10,y,w*.44-10,46)
	var c=button_face(r,KEY,"back",false,p.same())
	say("Вернуть всё",c.get_center().x,c.get_center().y,15,Look.OFF if p.same() else Look.TXT,700,.5)
	zone(r,"back","","",func(_e): p.back_all(),p.same(),"Уже всё как в игре")
	# the one main thing
	y+=58
	r=Rect2(IN,y,w,56)
	var m=main_face(r,CARD,"save")
	say("Сохраняю…" if p.busy else "Сохранить",m.get_center().x,m.get_center().y,22,Color("10181a"),800,.5)
	zone(r,"save","","",func(_e): p.keep())

func main_face(r:Rect2,radius:float,id:String)->Rect2:
	var push=soft(id+"down",1. if held==id else 0.,.08)
	var over=soft(id+"over",1. if hot==id else 0.,.14)
	r.position.y+=push*2.
	var c=accent().lerp(Color.WHITE,over*.22).darkened(push*.16)
	halo(r,radius,Color(c,.30+.22*over),14.)
	sheet(r,radius,c.lightened(.26),c.darkened(.13))
	rim(r,radius,Color(1,1,1,.75),Color(1,1,1,.12))
	return r

# Two things to choose from in one trough.
func pair(y:float,x:float,w:float,words:Array,ids:Array,on:int,act:Callable):
	well(Rect2(x,y,w,38),KEY+1.)
	for i in 2:
		var r=Rect2(x+3+i*(w-6)*.5,y+3,(w-6)*.5,32)
		var id="view"+ids[i]
		if on==i: button_face(r,KEY-1.,id,true,false,accent())
		elif hot==id: sheet(r,KEY-1.,Color(1,1,1,.10))
		say(words[i],r.get_center().x,r.get_center().y,14,Look.TXT if on==i or hot==id else Look.DIM,700 if on==i else 500,.5,r.size.x-8)
		zone(r,id,"","",func(_e): act.call(i))

# The mark of the game: a small white wedge that points at the line of the slider.
func mark(x:float,y:float): shape(PackedVector2Array([Vector2(x-5,y-4),Vector2(x+5,y-4),Vector2(x,y+4)]),Color(1,1,1,.92))

func knob(q:Dictionary,y:float,w:float):
	var id="s:"+q.id
	var dead:String=p.dead(q.id)
	var at:float=p.at(q.id)
	var home_:float=p.mark_of(q.id)
	var live=dead==""
	if chosen==q.id and live: sheet(Rect2(IN-10,y-15,w+20,(PAINT if q.has("paint") else ROW)-5),KEY,Color(1,1,1,.075))
	say(q.title,IN,y,16,Look.TXT if live else Look.OFF,700)
	if not live: say(dead,WIDE-IN,y,13,Look.ENERGY,500,1.)
	else: say(p.told(q.id),WIDE-IN,y,14,Look.DIM if p.told(q.id)=="как в игре" else accent().lightened(.35),600,1.)
	var x=IN+9
	var l=w-18
	var line_=y+22
	var r=Rect2(x-4,line_-4,l+8,8)
	if q.has("paint"):
		# the line itself shows which paint waits at each place
		var n=24
		for i in n:
			var c=[Color(p.would(q.id,i/float(n))),Color(p.would(q.id,(i+1.)/n))]
			var a=x+l*i/n
			var b=x+l*(i+1.)/n
			draw_polygon(scaled(PackedVector2Array([Vector2(a,line_-4),Vector2(b,line_-4),Vector2(b,line_+4),Vector2(a,line_+4)])),PackedColorArray([c[0],c[1],c[1],c[0]]))
		for e in [[0.,x],[1.,x+l]]: draw_circle(Vector2(e[1],line_)*k(),4.*k(),Color(p.would(q.id,e[0])),true,-1.,true)
		rim(r,4.,Color(0,.02,.03,.55),Color(1,1,1,.28))
	else:
		sheet(r,4.,Color(0,.02,.03,.50),Color(0,.02,.03,.36))
		if live:
			var from=x+l*minf(at,home_)
			var f=Rect2(from,line_-3,absf(at-home_)*l,6)
			if f.size.x>1.: sheet(f,3.,accent().lightened(.34),accent())
			say(q.low,IN+1,y+41,12,Look.DIM,500)
			say(q.high,WIDE-IN-1,y+41,12,Look.DIM,500,1.)
	if live: mark(x+l*home_,line_-9)
	var big_=13. if hot==id or held==id else 10.5
	var s=soft(id+"size",big_,.1)
	var o=Rect2(x+l*at-s,line_-s,s*2,s*2)
	halo(o,s,Color(0,.03,.04,.5),6.)
	if live:
		sheet(o,s,Color.WHITE,Color("c9d8dc"))
		if q.has("paint"):
			var d=s-3.5
			sheet(Rect2(x+l*at-d,line_-d,d*2,d*2),d,Color(p.paint_now()),Color(p.paint_now()))
	else: sheet(o,s,Color("7d8a8f"),Color("6a767b"))
	zone(Rect2(x-13,line_-15,l+26,29),id,"","",Callable(),not live,"%s: %s"%[q.title,dead])

func _gui_input(e):
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		var z=zone_at(e.position)
		if e.pressed and z and z.id=="was": p.show_was(true)
		if not e.pressed and held=="was": p.show_was(false)
		if e.pressed and z and z.id.begins_with("s:") and not z.off:
			chosen=z.id.trim_prefix("s:")
			if e.double_click:
				p.home(chosen)
				held=""
				queue_redraw()
				accept_event()
				return
			held=z.id
			pull(e)
		elif not e.pressed and held.begins_with("s:"):
			held=""
			queue_redraw()
			accept_event()
			return
	elif e is InputEventMouseMotion and held.begins_with("s:"):
		pull(e)
		accept_event()
		return
	super(e)
	mouse_default_cursor_shape=CURSOR_POINTING_HAND if hot else CURSOR_ARROW

func pull(e):
	var x=IN+9
	p.move(held.trim_prefix("s:"),clampf((e.position.x/k()-x)/(WIDE-IN*2.-18),0.,1.))
func step(way:int):                    # the arrows: which slider
	var list=Knobs.LIST.map(func(q): return q.id).filter(func(i): return p.dead(i)=="")
	if list.is_empty(): return
	chosen=list[posmod(list.find(chosen)+way,list.size())] if chosen in list else list[0]
	queue_redraw()
