extends "res://rts/ui/news_pics.gd"
# One picture of the news over the whole screen. A press, Esc or the cross closes it, the arrows lead to the next one.
var list=[]                           # the cards that have a picture
var at=0

func begin(cards:Array,card:Dictionary):
	list=cards.filter(func(c): return News.good(c.image))
	at=maxi(0,list.find(card))
	rises=Vector2.ZERO
	visible=true
	hot=""
	fit()
	appear()
	queue_redraw()
func fit():
	size=hud.size
	units=size/k()
	outline=PackedVector2Array([Vector2.ZERO,Vector2(units.x,0),units,Vector2(0,units.y)])
func close(): visible=false
func turn(by:int):
	if list.size()<2: return
	at=posmod(at+by,list.size())
	hot=""
	queue_redraw()
func opened(_card): close()

func paint():
	shots.clear()
	if list.is_empty(): return
	var card=list[at]
	rect(Rect2(Vector2.ZERO,units),Color(.012,.022,.028,.98))
	var t=News.picture(card.image)
	var room=Rect2(120,46,units.x-240,units.y-46-124)
	var real=t.get_size() if t else Vector2(16,9)
	var wide=real*minf(room.size.x/real.x,room.size.y/real.y)
	var r=Rect2(room.get_center()-wide*.5,wide)
	halo(r,18.,Color(Look.own(),.16),26.)
	show_card(card,r,18.,"zoom:pic",true)
	say(card.title,units.x*.5,units.y-78,28,Look.TXT,800,.5,units.x-200)
	say(("Шторку тяни мышью. " if paired(card) else "")+"Щелчок или Esc закрывает",units.x*.5,units.y-40,17,Look.DIM,500,.5)
	if list.size()>1:
		for q in [["left",-1,Rect2(34,units.y*.5-65,58,58)],["right",1,Rect2(units.x-92,units.y*.5-65,58,58)]]:
			var b=button_face(q[2],CARD,"zoom:"+q[0],false,false)
			icon(q[0],b.get_center(),26)
			zone(q[2],"zoom:"+q[0],"","",func(_e): turn(q[1]))
	var x=button_face(Rect2(units.x-92,34,58,58),CARD,"zoom:close",false,false)
	icon("cancel",x.get_center(),24)
	zone(Rect2(units.x-92,34,58,58),"zoom:close","","",func(_e): close())

# Anywhere past the picture and the keys closes it too.
func _gui_input(e):
	if e is InputEventMouseButton and e.pressed:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]: turn(-1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1)
		elif zone_at(e.position)==null: close()
	super._gui_input(e)
