extends "res://rts/ui/pane.gd"
# The studied half of a pair, to be built into the selected building: a picture, what it gives, the price; then how far it is.
# data: Study.face() of the half with "state" of the building: ready, short, active, taken
const PIC=98.
# What stands while the house is rebuilt: not all of it, and not the same in each.
const STOPS={"factory":"Пока перестраивается, новые танки не собираются","outpost":"Пока перестраивается, сырьё здесь не принимают","laboratory":"Пока перестраивается, изучение стоит",
	"turret":"Пока перестраивается, не стреляет","radar":"Пока перестраивается, не слышит","separator":"Пока перестраивается, не перерабатывает","shield":"Пока перестраивается, щит не даёт","reactor":"Пока перестраивается, форсаж не запустить"}
func _init(): rises=Vector2(0,10)
func face_of(): return data.id
func measure():
	units=Vector2(328,118)
	plain()
func paint():
	plate(.2,.4)
	var id="refit"
	var busy:bool=data.state in ["active","taken"]
	if not busy: button_face(Rect2(5,5,units.x-10,units.y-10),CARD,id,false,data.state!="ready")
	var c=Vector2(12+PIC*.5,units.y*.5)
	var t=Look.drawn(data.id,maxi(64,roundi(PIC*k())))
	if t: draw_texture(t,(c*k()-t.get_size()*.5).round(),Color.WHITE if data.state!="short" else Color(.75,.79,.82,.8))
	if data.state=="active": ring(c,PIC*.5+1,soft("part",data.done,.2),Look.own().lightened(.2),5.)
	var x=PIC+24.
	var w=units.x-x-14
	say(data.title,x,25,17,Look.TXT,800,0.,w)
	var list=laid(data.what.get_slice(", обычно",0),w,13,2) if k()>=.85 else [data.brief]
	for i in list.size(): say(list[i],x,47+i*17,13,Look.DIM,500,0.,w)
	match data.state:
		"taken":
			command("ready",Vector2(x+11,95),24)
			say("Поставлено",x+28,95,15,Look.own().lightened(.35),700)
		"active": say("Перестраивается, %d с"%data.left,x,95,15,Look.own().lightened(.35),700,0.,w)
		_:
			art("mineral",Vector2(x+10,95),22)
			var a=x+24+say(str(int(data.price.minerals)),x+24,95,18,Look.ENERGY if data.lacks.minerals else Look.TXT,800)+16
			icon("clock",Vector2(a+8,95),17,Look.DIM)
			say("%d с"%data.time,a+20,95,15,Look.DIM,700)
	zone(Rect2(Vector2.ZERO,units),id,"Перестроить: "+data.title.to_lower() if not busy else data.title,"",func(_e): hud.send(id,false) if not busy else null,data.state=="short",data.reason,STOPS.get(data.of,"На это время здание не работает") if not busy else "")
