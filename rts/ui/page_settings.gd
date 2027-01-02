extends RefCounted
# Settings: the game on the left, the picture on the right. The keys are the second leaf of the page: screens.gd, draw_keys. graphics.gd puts the right side to work.
const Look=preload("res://rts/ui/skin.gd")
const Graphics=preload("res://rts/ui/graphics.gd")
const WIDE=770.
const STEP=62.
const GAP=32.

# Screens.k() guarantees a canvas of at least 1600 x 1080, independent of HUD zoom.
static func layout(units:Vector2)->Dictionary:
	var gap=clampf(units.x-2.*WIDE-32.,GAP,80.)
	var x=(units.x-2.*WIDE-gap)*.5
	var game=Rect2(x,180,WIDE,9*STEP+100)
	var video=Rect2(x+WIDE+gap,180,WIDE,7*STEP+100)
	var rec=Rect2(video.position.x,video.end.y+GAP,WIDE,218)
	var a=rec.position
	return {"game":game,"video":video,"rec":rec,
		"record":Rect2(a+Vector2(28,78),Vector2(390,54)),"share":Rect2(a+Vector2(456,78),Vector2(280,54)),
		"info":Rect2(a+Vector2(34,143),Vector2(WIDE-68,26)),"status":Rect2(a+Vector2(34,175),Vector2(WIDE-68,26)),
		"done":Rect2(x,game.end.y+GAP,280,60),"credits":Rect2(x+300,game.end.y+GAP,280,60)}

# The title and the two leaves beside it.
static func head(p):
	var x=layout(p.units).game.position.x
	p.say("Настройки",x-3,108,52,Look.TXT,800)
	var at=x+p.width("Настройки",52,800)+40
	for q in [["settings","Основные",150.],["keys","Клавиши",138.]]:
		p.option(Rect2(at,86,q[2],46),q[0],q[1],p.page==q[0],18)
		at+=q[2]+8.

static func draw(p):
	p.backdrop(.2)
	var o=p.shell.options
	var boxes=layout(p.units)
	head(p)
	var a=column(p,boxes.game,"Игра")
	slide(p,a,0,"volume","Громкость","%d %%"%roundi(o.volume*100))
	slide(p,a,1,"effects","Звуки боя","%d %%"%roundi(o.effects*100))
	slide(p,a,2,"interface","Звуки меню","%d %%"%roundi(o.interface*100))
	slide(p,a,3,"music","Музыка","%d %%"%roundi(o.music*100) if o.music>0. else "Выкл")
	slide(p,a,4,"scroll","Прокрутка карты","×"+Look.comma(o.scroll))
	slide(p,a,5,"zoom","Размер интерфейса","%d %%"%roundi(o.zoom*100))
	pick(p,a,6,"Движение интерфейса","motion",[[true,"Есть"],[false,"Нет"]],o.motion)
	pick(p,a,7,"Стекло панелей","glass",[[true,"Да"],[false,"Проще"]],o.glass)
	pick(p,a,8,"Полоски над домами","house_bars",[["all","Всегда"],["picked","Только выбранные"]],o.house_bars)
	var b=column(p,boxes.video,"Графика")
	pick(p,b,0,"Полный экран","full",[[true,"Да"],[false,"Нет"]],o.full)
	pick(p,b,1,"Качество","quality",[[0,"Низкое"],[1,"Среднее"],[2,"Высокое"]],o.quality)
	pick(p,b,2,"Тени","shadows",[[0,"Низкие"],[1,"Средние"],[2,"Высокие"]],o.shadows)
	slide(p,b,3,"render","Чёткость картинки","%d %%"%roundi(o.render*100))
	pick(p,b,4,"Предел кадров","fps",[[60,"60"],[120,"120"],[144,"144"],[165,"165"],[0,"Нет"]],o.fps)
	pick(p,b,5,"Вертикальная синхр.","vsync",[[true,"Да"],[false,"Нет"]],o.vsync)
	var many=Graphics.screens()
	pick(p,b,6,"Монитор","screen",range(many).map(func(i): return [i,"%d, главный"%(i+1) if many>1 and i==DisplayServer.get_primary_screen() else str(i+1)]),Graphics.number(o))
	var rec=column(p,boxes.rec,"Запись партий")
	p.line(rec+Vector2(34,-18),rec+Vector2(WIDE-34,-18),Look.HAIR)
	var box=Rect2(boxes.record.position+Vector2(6,10),Vector2(34,34))
	p.button_face(box,8.,"record",o.recording,false)
	if o.recording:
		p.line(box.position+Vector2(7,17),box.position+Vector2(14,24),Look.TXT,3.)
		p.line(box.position+Vector2(14,24),box.position+Vector2(27,9),Look.TXT,3.)
	p.say("Записывать мои партии",box.end.x+14,box.get_center().y,20,Look.TXT,700)
	p.zone(boxes.record,"record","","",func(_e): p.act("record"))
	p.option(boxes.share,"share","Запись партии",false,19)
	p.say("Повтор для меню «Повторы» и ход партии без личных данных. Отправляешь сам.",boxes.info.position.x,boxes.info.get_center().y,17,Look.DIM,500,0.,boxes.info.size.x)
	p.say(p.record_status,boxes.status.position.x,boxes.status.get_center().y,18,Look.TXT,700,0.,boxes.status.size.x)
	p.button(boxes.done,"back","Готово",20)
	p.option(boxes.credits,"credits","Титры",false,20)

static func column(p,r:Rect2,title:String)->Vector2:
	p.slab(r,24.,Look.own(),.1,.12)
	p.say(title,r.position.x+34,r.position.y+40,22,Look.TXT,800)
	return r.position+Vector2(0,86)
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
