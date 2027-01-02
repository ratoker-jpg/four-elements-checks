extends RefCounted
# The plates of the objects with buffs: what stands on the flanks and what works now. Everything comes from rts/objects.gd,
# view() and active(), so nothing is told that the side does not know.
const Pane=preload("res://rts/ui/pane.gd")
const Look=preload("res://rts/ui/skin.gd")
const BAD=Color("ff6a52")                # what the enemies have laid on us
# What a buff does, in two words: the key of the rules -> the words
const DOES={"damage":"урон +%d %%","exposed":"по вам +%d %%","production":"сборка ×%d","mining":"добыча ×%d","construction":"стройка ×%d"}
const LAID={"exposed":"по врагу +%d %%"}      # the same, for those who laid it on somebody

static func brief(title:String)->String:           # "Ударный конвейер" -> "Конвейер"
	var w=title.get_slice(" ",title.get_slice_count(" ")-1)
	return w.left(1).to_upper()+w.substr(1)
static func does(b:Dictionary,words:=DOES)->String:
	if not words.has(b.get("effect","")): return ""
	var m=float(b.mult)
	return words[b.effect]%roundi((m-1.)*100. if b.effect in ["damage","exposed"] else m)

# The state of the match -> the state of the plates. null where there is nothing to show.
static func read(objects,me:int,friends:Array)->Dictionary:
	var out={"places":[],"works":[]}
	if objects==null or not objects.on: return out
	var cfg=objects.cfg
	for v in objects.view(me):
		var q={"at":v.at,"buff":v.buff,"title":v.title,"about":v.about,"left":ceili(v.left),"part":v.left/float(v.whole),"team":v.owner}
		q.state="shut" if v.left>0. else ("known" if v.buff else "open")
		if v.soon:                   # shut, but told beforehand (rules S, the point in the middle)
			q.state="soon"
			q.team=-1
			q.part=v.left/float(objects.timed.warn)
		q.warn=int(objects.timed.warn) if objects.timed else 0
		q.capture=int(cfg.capture)
		if v.left<=0. and v.holder>=0:
			q.state="taking"
			q.team=v.holder
			q.left=ceili((1.-v.hold)*float(cfg.capture))
			q.part=snappedf(v.hold,.01)
		elif v.left<=0. and v.contest: q.state="stuck"
		q.who="" if q.team<0 else ("me" if q.team==me else ("friend" if q.team in friends else "foe"))
		out.places.append(q)
	for a in objects.active(me):
		var b=cfg.buffs[a.buff]
		out.works.append({"buff":a.buff,"title":brief(a.title),"does":does(b),"about":a.about,"left":ceili(a.left),"part":snappedf(a.left/float(b.time),.005),"bad":a.bad})
	for a in objects.laid(me):
		var b=cfg.buffs[a.buff]
		out.works.append({"buff":a.buff,"title":brief(a.title),"does":does(b,LAID),"about":a.about,"left":ceili(a.left),"part":snappedf(a.left/float(b.time),.005),"bad":false,"laid":true})
	return out

# ---------- the objects themselves, one cell for each ----------
# Two objects: a sign, a name, a word. Four of them, or a narrow screen: a sign and one word or number.
class Places extends Pane:
	const TALL=49.
	const CELL=146.
	const TIGHT=92.
	var tight=false
	func _init(): rises=Vector2(0,-14)
	func shown(): return data!=null and not data.list.is_empty()
	func cell()->float: return TIGHT if tight else CELL
	func measure():
		units=Vector2(cell()*data.list.size()+6.,TALL)
		plain()
	func paint():
		plate()
		for i in data.list.size():
			place_cell(i,data.list[i],Rect2(3.+i*cell(),0,cell(),TALL))
			if i: split(3.+i*cell(),10,TALL-10)
	func place_cell(i:int,q:Dictionary,r:Rect2):
		var id="place%d"%i
		var over=soft(id+"over",1. if hot==id else 0.,.14)
		var c:Color=Look.coat(q.team) if q.team>=0 else Look.TXT
		var inner=r.grow_individual(-1,-4,-1,-4)
		if q.state=="taking":
			sheet(inner,CARD,Color(c.darkened(.45),.55),Color(c.darkened(.6),.55))
			rim(inner,CARD,Color(c.lightened(.2),.95),Color(c,.5),1.6)
		if over>0.: sheet(inner,CARD,Color(1,1,1,.12*over),Color(1,1,1,.05*over))
		var mid=Vector2(r.position.x+23.,TALL*.5)
		var words=mid.x+22.
		var room=r.end.x-words-4.
		if q.state=="shut":
			ring(mid,15.5,q.part,Color(c,.95),4.)
			command("lock",mid+Vector2(1,0),20.)
		elif q.state=="taking":
			command("buff_"+(q.buff if q.buff else "unknown"),mid,25.,over)
			ring(mid,15.5,q.part,c.lightened(.25),4.)
		elif q.state=="soon":
			command("buff_"+q.buff,mid,25.,over)
			ring(mid,15.5,q.part,Look.ENERGY,4.)
		elif q.state=="stuck":
			command("buff_"+(q.buff if q.buff else "unknown"),mid,25.,over)
			ring(mid,15.5,1.,Look.ENERGY,4.)
		else: command("buff_"+(q.buff if q.buff else "unknown"),mid,36.,over)
		var y=TALL*.5 if tight else 17.
		if q.state=="shut" or (tight and q.state=="soon"): num(Look.clock(q.left),words,y,18,Look.TXT,800)
		elif q.state=="taking": num("%d с"%q.left,words,y,20,Look.TXT,800)
		elif tight and q.state=="stuck": say("Враг",words,y,13,Look.ENERGY,700,0.,room)
		# on a small screen the word would be cut: a tick says the same, the hint has the words
		elif tight and not whole("Открыт",700,room): icon("check",Vector2(words+10.,y),22,Look.TXT)
		elif tight: say("Открыт",words,y,13,Look.TXT,700,0.,room)
		else: say(short(q.title) if q.title else "Открыт",words,y,16,Look.TXT,800,0.,room)
		if not tight:
			var low={"shut":"до открытия","known":"открыт","open":"не разведан","soon":"через %d с"%q.left,"stuck":"мешает враг"}.get(q.state,{"me":"берём","friend":"берёт союзник","foe":"берёт враг"}.get(q.who,""))
			say(low,words,35,13,Look.ENERGY if q.state in ["stuck","soon"] or q.state=="taking" and q.who=="foe" else Look.DIM,700,0.,room)
		var title={"shut":"Объект закрыт","open":"Объект открыт","known":q.title,"soon":q.title,"taking":q.title if q.title else "Объект берут","stuck":q.title if q.title else "Объект открыт"}[q.state]
		var more={"shut":"Откроется через %s. Что внутри, скажут обоим за %d с"%[Look.clock(q.left),q.warn] if q.get("warn",0) else "Откроется через %s, с другим бустом"%Look.clock(q.left),"soon":"Откроется через %s, враг это тоже знает. Возьмёт танк: %d с в круге, где нет врага"%[Look.clock(q.left),q.get("capture",0)],"open":"Что внутри, покажет разведка","stuck":"Захват сброшен: в круге враг. Выбей его, и отсчёт начнётся заново"}.get(q.state,"Возьмёт танк: %d с в круге, где нет врага"%q.get("capture",0))
		zone(r,id,title,"",func(_e): hud.look(q.at),false,"",more)
		zones[-1].about=q.about
	func short(t:String)->String: return load("res://rts/ui/objects.gd").brief(t)

# ---------- what works now: for us and against us ----------
class Works extends Pane:
	const TALL=44.
	const GAP=6.
	func _init(): rises=Vector2(0,-10)
	func shown(): return data!=null and not data.list.is_empty()
	func wide(q)->float: return 47.+maxf(width(q.does,13,700),digit(19,800)*2.+width(" с",19,800))+13.
	func measure():
		var w=-GAP
		for q in data.list: w+=wide(q)+GAP
		units=Vector2(w,TALL)
		plain()
	func face_of(): return ",".join(data.list.map(func(q): return q.buff+("!" if q.get("laid",false) else "")))
	func paint():
		var x=0.
		var bad:Color=load("res://rts/ui/objects.gd").BAD
		for q in data.list:
			var r=Rect2(x,0,wide(q),TALL)
			slab(r,PLATE,bad if q.bad else Color.TRANSPARENT,.30,.35)
			if q.bad:
				sheet(r.grow(-3.),PLATE-3.,Color(bad.darkened(.62),.50),Color(bad.darkened(.72),.50))
				rim(r.grow(-1.),PLATE-1.,Color(bad,.95),Color(bad,.45),1.8)
			var mid=Vector2(x+24,TALL*.5)
			ring(mid,17.5,q.part,bad if q.bad else Look.own().lightened(.18),3.6)
			command("buff_"+q.buff,mid,27.)
			num("%d с"%q.left,x+47,15,19,Look.TXT,800)
			say(q.does,x+47,32,13,bad.lightened(.45) if q.bad else Look.label(),700)
			zone(r,"works:"+("laid_" if q.get("laid",false) else "")+q.buff,q.title+(": повесил враг" if q.bad else (": на враге" if q.get("laid",false) else "")),"",Callable(),false,"","Ещё %d с"%q.left)
			zones[-1].about=q.about
			x+=wide(q)+GAP
