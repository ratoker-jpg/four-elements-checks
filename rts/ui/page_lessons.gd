extends RefCounted
# The pages of the training: the question of the very first start and the list of lessons, any of them can be opened at any time.
const Look=preload("res://rts/ui/skin.gd")
const Lessons=preload("res://rts/tutorial/lessons.gd")
const Face=preload("res://rts/tutorial/face.gd")
const WIDE=760.
const ROW=64.
static func done(p,i:int)->bool: return Lessons.LIST[i].lesson().id in p.shell.profile.lessons
# The first lesson that is not done yet, the first of all when all are.
static func next(p)->int:
	for i in Lessons.LIST.size(): if not done(p,i): return i
	return 0
static func draw(p):
	p.backdrop(.5)
	var n=Lessons.LIST.size()
	var tall=n*ROW+250.
	var x=(p.units.x-WIDE)*.5
	var y=(p.units.y-tall)*.5
	p.slab(Rect2(x-36,y,WIDE+72,tall),28.,Color.TRANSPARENT,.24,.2)
	Face.draw(p,Vector2(x,y+22),96.,"calm")
	p.say("Обучение",x+116,y+62,42,Look.TXT,800)
	p.say("Все уроки по порядку, минут на десять. Можно открыть любой.",x+118,y+103,17,Look.DIM,500)
	var want=next(p)
	for i in n:
		var q=Lessons.LIST[i].lesson()
		var r=Rect2(x,y+146+i*ROW,WIDE,ROW-8)
		var id="lesson:%d"%i
		var b=p.button_face(r,p.CARD,id,i==want,false,Color.TRANSPARENT,.45)
		var c=Vector2(b.position.x+34,b.get_center().y)
		if done(p,i): p.icon("check",c,24,Look.own().lightened(.3))
		else: p.say(str(i+1),c.x,c.y,22,Look.TXT if i==want else Look.DIM,800,.5)
		p.say(q.title,b.position.x+70,c.y,21,Look.TXT,700)
		p.say(q.about,b.end.x-22,c.y,16,Look.DIM,500,1.)
		p.zone(r,id,"","",func(_e): p.act(id))
	p.link(x,y+tall-50,"back","Назад")
	p.button(Rect2(x+WIDE-330,y+tall-79,330,58),"lesson:%d"%want,"Начать" if want==0 else "Продолжить: урок %d"%(want+1),20)
static func first(p):
	p.backdrop(.5)
	var x=(p.units.x-WIDE)*.5
	var y=p.units.y*.5-150
	p.slab(Rect2(x-36,y,WIDE+72,300),28.,Color.TRANSPARENT,.24,.2)
	Face.draw(p,Vector2(x,y+30),210.,"glad")
	p.say("Показать, как играть?",x+240,y+66,38,Look.TXT,800)
	p.say("Я %s. Минут за десять построим базу, соберём танки"%Lessons.NAME,x+242,y+116,18,Look.DIM,500)
	p.say("и возьмём вражеский штаб. Надоем, пропустишь.",x+242,y+142,18,Look.DIM,500)
	p.button(Rect2(x+240,y+206,250,60),"teach","Да, показывай")
	p.link(x+508,y+236,"alone","Нет, разберусь сам")
