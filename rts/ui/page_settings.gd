extends RefCounted
# Settings: the game on the left, the picture on the right. graphics.gd puts the right side to work.
const Look=preload("res://rts/ui/skin.gd")
const Graphics=preload("res://rts/ui/graphics.gd")
const WIDE=770.
const STEP=68.

static func draw(p):
	p.backdrop(.2)
	var o=p.shell.options
	var x=150+p.left()
	p.say("Настройки",x-3,130,52,Look.TXT,800)
	var a=column(p,x,"Игра",8)
	slide(p,a,0,"volume","Громкость","%d %%"%roundi(o.volume*100))
	slide(p,a,1,"effects","Звуки боя","%d %%"%roundi(o.effects*100))
	slide(p,a,2,"interface","Звуки меню","%d %%"%roundi(o.interface*100))
	slide(p,a,3,"music","Музыка","%d %%"%roundi(o.music*100) if o.music>0. else "Выкл")
	slide(p,a,4,"scroll","Прокрутка карты","×"+Look.comma(o.scroll))
	slide(p,a,5,"zoom","Размер интерфейса","%d %%"%roundi(o.zoom*100))
	pick(p,a,6,"Движение интерфейса","motion",[[true,"Есть"],[false,"Нет"]],o.motion)
	pick(p,a,7,"Стекло панелей","glass",[[true,"Да"],[false,"Проще"]],o.glass)
	var b=column(p,x+WIDE+80,"Графика",8)
	pick(p,b,0,"Полный экран","full",[[true,"Да"],[false,"Нет"]],o.full)
	pick(p,b,1,"Качество","quality",[[0,"Низкое"],[1,"Среднее"],[2,"Высокое"]],o.quality)
	pick(p,b,2,"Тени","shadows",[[0,"Низкие"],[1,"Средние"],[2,"Высокие"]],o.shadows)
	pick(p,b,3,"Тени облаков","clouds",[[true,"Да"],[false,"Нет"]],o.clouds)
	slide(p,b,4,"render","Чёткость картинки","%d %%"%roundi(o.render*100))
	pick(p,b,5,"Предел кадров","fps",[[60,"60"],[120,"120"],[144,"144"],[165,"165"],[0,"Нет"]],o.fps)
	pick(p,b,6,"Вертикальная синхр.","vsync",[[true,"Да"],[false,"Нет"]],o.vsync)
	var many=Graphics.screens()
	pick(p,b,7,"Монитор","screen",range(many).map(func(i): return [i,"%d, главный"%(i+1) if many>1 and i==DisplayServer.get_primary_screen() else str(i+1)]),Graphics.number(o))
	p.button(Rect2(x,886,280,60),"back","Готово",20)
	p.button(Rect2(x+300,886,280,60),"credits","Титры",20)

static func column(p,x:float,title:String,rows:int)->Vector2:
	p.slab(Rect2(x,210,WIDE,rows*STEP+100),24.,Look.own(),.1,.12)
	p.say(title,x+34,252,22,Look.TXT,800)
	return Vector2(x,296)
static func row(p,at:Vector2,i:int,title:String)->float:
	var y=at.y+i*STEP+STEP*.5
	p.line(Vector2(at.x+34,y-STEP*.5),Vector2(at.x+WIDE-34,y-STEP*.5),Look.HAIR)
	p.say(title,at.x+34,y,18,Look.TXT,500)
	return y
static func slide(p,at:Vector2,i:int,name:String,title:String,value:String):
	var y=row(p,at,i,title)
	p.slider(name,at.x+300,y,330,p.shell.options.part(name))
	p.num(value,at.x+WIDE-34,y,18,Look.TXT,700,1.)
static func pick(p,at:Vector2,i:int,title:String,name:String,list:Array,now):
	var y=row(p,at,i,title)
	var w=(WIDE-34-300+6)/list.size()
	for n in list.size(): p.option(Rect2(at.x+300+n*w,y-21,w-6,42),"set:%s:%s"%[name,var_to_str(list[n][0])],list[n][1],list[n][0]==now,16)
