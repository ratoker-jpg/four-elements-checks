extends "res://rts/ui/pane.gd"
# The pace of a building: slower, as usual, faster. A knob with three stops, pulled or clicked.
# data: {now, speed:[3], energy:[3], need, reason}
const X=[48.,128.,208.]
const Y=56.
const WORDS=["Притормозить здание","Обычная скорость","Разогнать здание"]
func _init(): rises=Vector2(0,10)
func measure():
	units=Vector2(256,92)
	plain()
func paint():
	plate(.2,.25)
	say("Скорость здания",units.x*.5,16,14,Look.label(),700,.5)
	var letters:Array=data.get("keys",[])
	if letters.size()==2:
		say(letters[0],9,16,12,Look.DIM,700)
		say(letters[1],units.x-9,16,12,Look.DIM,700,1.)
	var now_=int(data.now)
	var at=soft("knob",X[now_+1],.16)
	var hue=[Look.MINERAL,Look.TXT,Look.ENERGY][now_+1]
	line(Vector2(X[0],Y),Vector2(X[2],Y),Color(0,.02,.03,.6),8.)
	sheet(Rect2(X[0]-4,Y-4,X[2]-X[0]+8,8),4,Color(1,1,1,.16),Color(1,1,1,.08))
	if absf(at-X[1])>1.: sheet(Rect2(minf(at,X[1]),Y-3,absf(at-X[1]),6),3,Color(hue,.9),Color(hue.darkened(.15),.9))
	for i in 3:
		var shut:bool=data.get("short",[false,false,false])[i]
		var id="pace:%d"%(i-1)
		var c=Look.TXT if i==now_+1 or hot==id else (Look.OFF if shut else Look.DIM)
		sheet(Rect2(X[i]-3,Y-3,6,6),3,Color(1,1,1,.55 if not shut else .2))
		var part=roundi((float(data.speed[i])-1.)*100.)
		say(("+" if part>0 else "−")+"%d %%"%absi(part) if part else "обычно",X[i],36,13,c,700,.5)
		var n=str(int(data.energy[i]))
		var w=width(n,14,700)+15
		art("energy",Vector2(X[i]-w*.5+6,77),15,Color(1,1,1,1. if not shut else .4))
		say(n,X[i]-w*.5+15,77,14,c,700)
		zone(Rect2(X[i]-39,26,78,62),id,WORDS[i],"",func(_e): hud.send(id,false),shut,data.reason,told(i))
	var r=Rect2(at-11,Y-11,22,22)
	halo(r,11,Color(0,.03,.04,.5),6.)
	if hot.begins_with("pace:"): halo(r,11,Color(1,1,1,.25),7.)
	sheet(r,11,Color.WHITE,Color("c9d8dc"))
	sheet(Rect2(at-4,Y-4,8,8),4,hue.darkened(.05))
func told(i:int)->String:
	var part=roundi((float(data.speed[i])-1.)*100.)
	if part==0: return "Энергии берёт %d"%int(data.energy[i])
	return "Работает %s на %d %%, энергии берёт %d вместо %d"%["быстрее" if part>0 else "медленнее",absi(part),int(data.energy[i]),int(data.energy[1])]
# Pulled along: every stop it passes is an order.
func _gui_input(e):
	super._gui_input(e)
	if e is InputEventMouseMotion and held.begins_with("pace:") and hot.begins_with("pace:") and hot!=held:
		held=hot
		var z=zone_of(hot)
		if z and not z.off: hud.send(hot,false)
