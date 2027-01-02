extends "res://rts/ui/pane.gd"
# Right bottom corner: the command card. A factory has a flat plate with its queue instead.
# data: {commands:[...], factory: null or {...}, title, hp, max_hp}
const COLUMNS=5
const PLACE={"idle_worker":10,"army":11,"upgrade_hull":13,"upgrade_gun":14,"cancel":14,"cancel_order":14,"return_cargo":13}

# The button of taking down works while it is held, not on a click.
var holding=false
func _process(dt):
	super._process(dt)
	var down=held=="cmd:demolish"
	if down!=holding:
		holding=down
		hud.send("demolish_start" if down else "demolish_stop",false)
func press(z,e):
	if z.id!="cmd:demolish": super.press(z,e)

func face_of(): return "factory" if data.factory!=null else ("few" if flat() else "grid")

func flat()->bool: return data.commands.size()<=5 and not data.get("queue",[])
# Only the rows that have something in them.
func rows()->Array:
	var out=[[],[],[]]
	# those with a place of their own first, the rest fill what is left in their order
	var used={}
	for b in data.commands:
		if not PLACE.has(b.id): continue
		var at:int=PLACE[b.id]
		while used.has(at) and at>10: at-=1
		used[at]=b
	var free=0
	for b in data.commands:
		if PLACE.has(b.id): continue
		while used.has(free): free+=1
		if free<COLUMNS*out.size(): used[free]=b
	for at in range(COLUMNS*out.size()): if used.has(at): out[at/COLUMNS].append([at%COLUMNS,used[at]])
	if data.get("queue",[]): out[1]=["queue"]
	return out.filter(func(r): return not r.is_empty())
const PAD=9.
const KEY_=58.
const STEP=63.
func slots()->int: return data.factory.get("queue",[]).size()
func keys()->Array: return data.commands.filter(func(b): return b.id in ["rally","cancel","cancel_order","factory_level"])
# Harvester and Builder, once the factory makes them: a row of their own beside the point of gathering.
func crew()->Array: return data.commands.filter(func(b): return b.id.begins_with("train_"))

func measure():
	if data.factory!=null: units=Vector2(328,50+KEY_+PAD+(54 if slots() else 0)) if crew() else Vector2(maxf(328,24+slots()*57+keys().size()*57+(14 if slots() else 0)),112)
	elif flat(): units=Vector2(PAD*2+STEP*data.commands.size()-5,KEY_+PAD*2)
	else: units=Vector2(328,rows().size()*STEP-5+PAD*2)
	plain()

func paint():
	plate()
	if data.factory!=null: factory()
	elif flat(): for i in data.commands.size(): tile(Rect2(PAD+i*STEP,PAD,KEY_,KEY_),data.commands[i])
	else:
		var list=rows()
		for y in list.size():
			for q in list[y]:
				if q is String: queue(self,PAD,PAD+6+y*STEP,data.queue,KEY_,STEP)
				else: tile(Rect2(PAD+q[0]*STEP,PAD+y*STEP,KEY_,KEY_),q[1])

func factory():
	hp_line(self,20,16,units.x-40,data)
	var list=keys()
	if crew():
		var makers=crew()
		for i in makers.size(): tile(Rect2(PAD+i*STEP,48,KEY_,KEY_),makers[i])
		for i in list.size(): tile(Rect2(units.x-PAD-KEY_-(list.size()-1-i)*STEP,48,KEY_,KEY_),list[i],22)
		queue(self,PAD,112,data.factory.get("queue",[]),KEY_,STEP)
		return
	queue(self,12,55,data.factory.get("queue",[]),52,57)
	if slots()==0: say("Очередь пуста",24,78,15,Look.ENERGY,700)
	for i in list.size(): tile(Rect2(units.x-7-(list.size()-i)*57,54,52,48),list[i],20)

# Name on the left, strength on the right, a bar under both.
static func hp_line(p,x:float,y:float,w:float,q:Dictionary,c:=Look.own()):
	var big=19.
	while big>15. and p.width(q.title,big,700)>w-108: big-=1.
	p.say(q.title,x,y,big,Look.TXT,700,0.,w-108)
	var full=" / %d"%ceili(q.max_hp)
	var room=p.num(full,x+w,y+1,14,Look.DIM,500,1.)
	p.num(str(ceili(q.hp)),x+w-room,y+1,14,Look.TXT,700,1.)
	p.bar(x,y+17,w,p.soft("hp",q.hp/maxf(1.,q.max_hp)),c,7)

# Places of a queue; a click cancels. item: {hull,gun | kind, name, progress, begun}
static func queue(p,x:float,y:float,list:Array,w:float,step:float):
	for i in list.size():
		var q=list[i]
		var id="cmd:cancel_queue_%d"%i
		# a new order comes in from the right
		if not p.glides.has("slot%d"%i): p.glides["slot%d"%i]=[0.,1.,p.now,.18]
		var come=p.soft("slot%d"%i,1.,.18)
		var r=Rect2(x+i*step+(1.-come)*22.,y,w,46)
		var order:String=q.get("cancel","cancel_queue_%d"%i)
		var over=p.hot==id
		p.sheet(r,p.KEY,Color(1,1,1,(.16 if i==0 else .08)*come),Color(1,1,1,(.07 if i==0 else .03)*come))
		p.rim(r,p.KEY,Color(1,1,1,(.55 if over else .26)*come),Color(1,1,1,.09*come))
		var tone=Color(1,1,1,come*(.35 if over else (1. if i==0 else .72)))
		if q.has("hull"):
			var t=p.hud.portrait(q.hull,q.gun,q.get("hull_mod",0),q.get("gun_mod",0),Look.me)
			if t: p.picture(t,Rect2(r.position+Vector2(1,2),Vector2(w-2,(w-2)*.75)),tone)
			else: p.photo("hull_"+q.hull,r.grow(-2),-1,tone)
		else: p.photo(q.get("photo",q.kind),r.grow(-2),-1,tone)
		if over and order: p.command("cancel",r.get_center(),30)
		var part=float(q.get("progress",0.))
		if i==0:
			p.bar(r.position.x+7,r.end.y-8,w-14,part,Look.own(),5)
		var begun=q.get("begun",part>0.)
		p.zone(r,id,q.get("name",""),"",func(_e): p.hud.send(order,false),order=="","Бесплатного рабочего отменить нельзя" if q.get("rescue",false) else "Отменяется только последний заказ","Клик отменит, вернётся %d %%"%int(q.get("back",75 if begun else 100)) if order else "")
		p.zones[-1].mark=order      # held on one order and let go on another: nothing happens
	for i in range(list.size(),6): p.glides.erase("slot%d"%i)
