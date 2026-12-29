extends "res://rts/ui/pane.gd"
# The commander: his face, one thought at a time, the keys of it, and two ways out.
# data: {face,name,title,text,keys:[],steps,at,buttons:[[id,text]]}
const Face=preload("res://rts/tutorial/face.gd")
const WIDE=544.
const PIC=150.
const SIZE=19.
const ROW=26.
signal asked(id)
var lines=[]
var last=""
func measure():
	lines=laid(data.text,WIDE-PIC-48,SIZE,5)
	var tall=46+lines.size()*ROW+(50. if data.keys else 0.)
	units=Vector2(WIDE,maxf(PIC*Face.TALL+24,tall+10)+(62. if data.buttons else 38.))
	plain()
func face_of(): return "end" if data.buttons else "step"
func paint():
	if last!=data.text:
		last=data.text
		spark("words")
	plate(.34,.12)
	Face.draw(self,Vector2(14,14),PIC,data.face)
	var x=PIC+30.
	say(data.name,x,25,16,Look.own().lightened(.3),800)
	say(data.title,x,46,13,Look.DIM,600,0.,WIDE-x-14)
	# new words come up quickly, and their strip lights up for a moment
	var fresh=glow("words",.45)
	var y=74.
	for l in lines:
		say(l,x+fresh*10.,y,SIZE,Color(Look.TXT,1.-fresh),600)
		y+=ROW
	if data.keys:
		y+=8
		var at=x
		for key in data.keys:
			var w=maxf(width(key,17,800)+20.,32.)
			sheet(Rect2(at,y-13,w,31),7.,Color(0,.02,.03,.8))
			sheet(Rect2(at,y-16,w,31),7.,Color("f4fafb"),Color("cfdade"))
			say(key,at+w*.5,y-.5,17,Color("14242b"),800,.5)
			at+=w+7.
	var foot=units.y-(56. if data.buttons else 32.)
	if data.buttons:
		var at=14.
		for i in data.buttons.size():
			var q=data.buttons[i]
			var w=width(q[1],16,800)+36.
			var r=Rect2(at,foot,w,42)
			var b=main_face(r,KEY+2,q[0]) if i==0 else button_face(r,KEY+2,q[0],false,false)
			say(q[1],b.get_center().x,b.get_center().y,16,Look.ink(Look.me) if i==0 else Look.TXT,800,.5)
			zone(r,q[0],"","",func(_e): asked.emit(q[0]))
			at+=w+10.
		return
	line(Vector2(14,foot-5),Vector2(units.x-14,foot-5),Look.HAIR)
	# how far the lesson is, a dot for a step
	for i in data.steps:
		var c=Vector2(22+i*12.,foot+12)
		var on:bool=i<=data.at
		draw_circle(c*k(),(4.4 if i==data.at else 3.2)*k(),Color(Look.own().lightened(.2),1.) if on else Color(Look.TXT,.28),true,-1.,true)
	var right=units.x-10.
	for q in [["leave","Закончить обучение"],["skip","Пропустить шаг"]]:
		var w=width(q[1],13,600)+20.
		var r=Rect2(right-w,foot-2,w,28)
		if hot==q[0]: sheet(r,CHIP_,Color(1,1,1,.13))
		say(q[1],r.get_center().x,r.get_center().y,13,Look.TXT if hot==q[0] else Look.DIM,600,.5)
		zone(r,q[0],"","",func(_e): asked.emit(q[0]))
		right-=w+2.
