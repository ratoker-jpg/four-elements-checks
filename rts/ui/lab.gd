extends "res://rts/ui/pane.gd"
# The plate of a laboratory as a tree. At the bottom all guns (hulls, buildings) in a row, each with a small fork of its own:
# two sockets, or the picture of the half that was taken. It opens low, with this row alone, so that the field stays in sight.
# A click on a tile raises its branch above the row, large, and over it what has been studied; one more click, or an order,
# lays it down again, and the row stays where it is. data: Study.board(). A click on a half or on "open" orders the study.
const Study=preload("res://rts/ui/study.gd")
const Feed=preload("res://rts/ui/feed.gd")
const WIDE=1120.
const TABS=54.
const GOT=50.
const TILE=150.
const SHORT={"reactor":"Реактор"}      # a name too long for a tile of the row
const BRANCH=226.
const PIC=96.                 # a half in the large branch, never under 64 dots on the screen
const TIERS=108.              # the row of the two large buttons of T2 and T3 (Profile S)
const FORK=478.               # where the trunk divides
const HALVES=536.             # where the halves begin
var chosen={}                 # section -> whose branch is raised

func raised()->bool: return data!=null and data.nodes.any(func(q): return q.of==chosen.get(data.tab,""))
func above()->float: return TIERS if data.has("tiers") else 0.
func measure():
	units=Vector2(WIDE,TABS+above()+(90. if data.nodes.is_empty() else (GOT+BRANCH+10. if raised() else 0.)+TILE)+14)
	plain()
# Opened anew it is low again.
func feed(value):
	if value==null: chosen.clear()
	super(value)
# The rim of the plate has the light of the lamp and changes slowly with it.
func accent()->Color:
	if data==null: return Look.own()
	var to:Color=Study.LAMPS.get(data.lamp,Look.own())
	return Color(soft("lamp_r",to.r,1.2),soft("lamp_g",to.g,1.2),soft("lamp_b",to.b,1.2))

func paint():
	plate(.35,.55)
	tabs()
	if data.has("tiers"): tiers_(TABS)
	if data.nodes.is_empty():
		say("Здесь пока нечего изучать",WIDE*.5,TABS+above()+44,18,Look.DIM,600,.5)
		return
	var up:=raised()
	var n=node()
	var i=data.nodes.find(n)
	var y=units.y-14-TILE
	var step=minf((WIDE-24.+6.)/data.nodes.size(),190.)
	for k_ in data.nodes.size(): tile_(data.nodes[k_],Rect2(12+k_*step,y,step-6,TILE),up and k_==i)
	if not up: return
	got(TABS+above())
	branch(n,Rect2(12,TABS+above()+GOT,WIDE-24,BRANCH),12+i*step+(step-6)*.5)

# Whose branch it is: what the player has chosen, else what is under way, else what can be chosen now.
func node()->Dictionary:
	for q in data.nodes: if q.of==chosen.get(data.tab,""): return q
	for state in ["busy","ready"]: for q in data.nodes: if q.state==state: return q
	for q in data.nodes: if q.more.any(func(p): return p.state in ["ready","active","queued"]): return q
	for q in data.nodes: if q.state=="short": return q
	for q in data.nodes: if q.open and q.open.state in ["active","queued"]: return q
	for q in data.nodes: if q.pair and q.got=="": return q
	return data.nodes[0]
func choose(of:String):
	if chosen.get(data.tab,"")==of: chosen.erase(data.tab)
	else: chosen[data.tab]=of
	fresh()
func order(id:String):
	hud.send("study:"+id,false)
	chosen.erase(data.tab)
	fresh()
func lower():
	chosen.erase(data.tab)
	fresh()
func fresh():
	measure()
	hud.arrange()
	queue_redraw()

func tabs():
	var x=12.
	for q in data.tabs:
		var c:Color=Study.LAMPS[q.id]
		var w=GAP_+24.+width(q.title,17,700)+(30. if q.ready else 14.)
		var id="tab:"+q.id
		var on:bool=q.id==data.tab
		var r=button_face(Rect2(x,9,w,38),CARD,id,on,false,c.darkened(.25),.8)
		var dot=Rect2(r.position+Vector2(12,14),Vector2(10,10))
		halo(dot,5,Color(c,.55 if on else .25),8.)
		sheet(dot,5,c if not q.empty else Color(c,.45),c.darkened(.2) if not q.empty else Color(c,.3))
		say(q.title,r.position.x+30,r.get_center().y,17,Look.TXT if on or hot==id else Look.DIM,700)
		if q.ready: badge(Vector2(r.end.x-15,r.get_center().y),q.ready)
		zone(r,id,q.title,"",func(_e): hud.send("lab:"+q.id,false),false,"","Можно изучить прямо сейчас: %d"%q.ready if q.ready else ("Здесь пока нечего изучать" if q.empty else "Сейчас ничего не доступно"))
		x+=w+6
	# what is under way
	var n=data.now
	var end=WIDE-16.
	var label: String="T%d · "%int(data.k4_level.tier) if data.has("k4_level") and not data.has("tiers") else ""
	if data.has("k4_level") and data.has("tiers") and int(data.k4_level.tier)>1: label="Уровень %d · "%int(data.k4_level.tier)      # Profile S: not the T of the side
	if n==null:
		say(label+("Перестройка, %d с"%ceili(data.k4_level.left) if data.has("k4_level") and data.k4_level.refitting else "Лаборатория свободна"),end,28,16,Look.ENERGY,700,1.)
		return
	var c:Color=Study.LAMPS[n.section]
	ring(Vector2(end-16,28),14,soft("now",n.done,.2),c,4.)
	var back=end-42-num("%d с"%n.left,end-42,28,16,Look.TXT,700,1.)-8
	say(label+n.title,back,28,16,Look.TXT,700,1.,maxf(60.,back-x-10))
	zone(Rect2(x+8,8,end-x-8,40),"now","Изучается: "+n.title,"",Callable(),false,"","Отменить можно в очереди: вернётся 75 %")
const GAP_=8.

func badge(c:Vector2,n:int):
	var r=Rect2(c-Vector2(9,9),Vector2(18,18))
	sheet(r,9,Look.own().lightened(.25),Look.own().darkened(.08))
	say(str(n),c.x,c.y,12,Look.ink(Look.me),800,.5)

# ---------- Profile S: T2 and T3, two large buttons over everything else ----------
func tiers_(y:float):
	var w=(WIDE-24.-8.)*.5
	var lettered:=false          # T studies the first level that is still to be studied: it wears the letter
	for i in data.tiers.size():
		var q=data.tiers[i]
		var id="study:"+q.id
		var r=Rect2(12+i*(w+8.),y,w,TIERS-10.)
		var got_:bool=q.state=="taken"
		var busy:bool=q.state in ["active","queued"]
		var dim:bool=q.state=="closed"
		if dim:
			sheet(r,CARD,Color(0,.02,.03,.22))
			rim(r,CARD,Color(1,1,1,.14))
		else: r=button_face(r,CARD,id,got_ or busy,false,Color.TRANSPARENT,.85 if got_ else .75)
		var tone=Look.DIM if dim else Look.TXT
		say("T%d"%q.level,r.position.x+42,r.get_center().y,34,tone,800,.5)
		if not lettered and q.state in ["ready","short","closed"]:
			say("T",r.position.x+9,r.position.y+13,13,Look.DIM,700)
			lettered=true
		var x=r.position.x+84
		var right=150.
		var room=r.end.x-right-10.-x
		say("T%d изучен"%q.level if got_ else ("T%d изучается"%q.level if q.state=="active" else "Изучить T%d"%q.level),x,r.position.y+19,19,tone,800,0.,room)
		for k_ in q.opens.size(): say(q.opens[k_],x,r.position.y+43+k_*19,14,Look.DIM,600,0.,room)
		var c=r.end.x-right*.5-4.
		if got_:
			command("ready",Vector2(c,r.get_center().y-10),36)
			say("открыто всем заводам",c,r.get_center().y+26,13,Look.DIM,600,.5,right-8)
		elif q.state=="active":
			say("%d с"%q.left,c,r.position.y+36,26,Look.TXT,800,.5)
			bar(c-right*.5+14,r.position.y+66,right-28,soft(id+"part",q.done,.2),Look.own(),9)
		elif q.state=="queued": say("в очереди",c,r.get_center().y,15,Look.own().lightened(.35),700,.5)
		else:
			price(q,c,r.position.y+30,true,.55 if dim else 1.)
			say("%d с"%q.time,c,r.position.y+55,14,Look.DIM,600,.5)
			if q.reason!="": say(q.reason,c,r.position.y+78,13,Look.ENERGY if q.state=="short" else Look.DIM,700,.5,right+30)
		act_zone(r,q)

# ---------- what has been studied, of all sections ----------
func got(y:float):
	well(Rect2(12,y,WIDE-24,GOT-8),CARD,.16)
	var x=26+say("Изучено",26,y+21,15,Look.label(),700)+16
	if data.got.is_empty():
		say("пока ничего",x,y+21,15,Look.DIM,600)
		return
	var step=minf(50.,(WIDE-26.-x)/data.got.size())
	for q in data.got:
		var r=Rect2(x,y+1,step-4,40)
		if hot=="got:"+q.id: sheet(r,CHIP_,Color(1,1,1,.14))
		if q.kind=="mod":
			photo("factory",Rect2(x+2,y+2,step-8,30),-1)
			say(str(q.id).get_slice("_",1).to_upper(),x+step-6,y+32,13,Look.TXT,800,1.)
		elif q.kind in ["open","percent"]:
			photo(("hull_" if Study.Names.HULLS.has(q.of) else "gun_")+q.of,Rect2(x,y+4,step-4,34),-1)
			if q.kind=="percent": say("%",x+step-6,y+32,13,Look.TXT,800,1.)
		else: half_picture(q.id,r.get_center(),40)
		zone(r,"got:"+q.id,q.title,"",func(_e): pass,false,"","Открыто для завода" if q.kind=="open" else Study.Names.of(q.of))
		zones[-1].about=q.what
		x+=step

func half_picture(id:String,c:Vector2,wide:float,tone:=Color.WHITE):
	var t=Look.drawn(id,maxi(1,roundi(wide*k())))
	if t: draw_texture(t,(c*k()-t.get_size()*.5).round(),tone)

# ---------- lines of the tree ----------
func bend(a:Vector2,b:Vector2,level:bool)->PackedVector2Array:
	var out=PackedVector2Array()
	var m=(a+b)*.5
	var c1=Vector2(m.x,a.y) if level else Vector2(a.x,m.y)
	var c2=Vector2(m.x,b.y) if level else Vector2(b.x,m.y)
	for i in 19: out.append(a.bezier_interpolate(c1,c2,b,i/18.)*k())
	return out
# lit: how much of it burns (0..1); lost: torn off in the middle
func twig(p:PackedVector2Array,w:float,base:Color,lit:=0.,lost:=false,hue:=Color.TRANSPARENT):
	if hue.a<=0.: hue=Look.own().lightened(.18)
	var n=p.size()
	if lost:
		draw_polyline(p.slice(0,int(n*.42)),base,maxf(1.,w*k()),true)
		draw_polyline(p.slice(int(n*.74)),Color(base,base.a*.5),maxf(1.,w*k()),true)
		return
	draw_polyline(p,base,maxf(1.,w*k()),true)
	if lit<=0.: return
	var end=clampf(lit,0.,1.)*(n-1)
	var part=p.slice(0,int(end)+1)
	if int(end)<n-1: part.append(p[int(end)].lerp(p[int(end)+1],end-int(end)))
	if part.size()<2: return
	draw_polyline(part,Color(hue,.24),w*3.4*k(),true)
	draw_polyline(part,hue,w*1.25*k(),true)

# ---------- the row ----------
func tile_(q:Dictionary,r:Rect2,on:bool):
	var id="node:"+q.of
	var o=q.open
	var shut:bool=o!=null and o.state!="taken"
	var opening:bool=shut and o.state in ["active","queued"]
	r=button_face(r,CARD,id,on,false,Color.TRANSPARENT,.75)
	# a perk in force: the tile itself has the colour of the side
	if q.got!="" and not on:
		sheet(r,CARD,Color(Look.own(),.10),Color(Look.own(),.22))
		rim(r,CARD,Color(Look.own().lightened(.2),.75),Color(Look.own(),.45),1.4)
	var over=soft(id+"over",1. if hot==id else 0.,.14)
	var c=r.get_center().x
	var y=r.position.y
	photo(q.photo,Rect2(r.position.x+5,y+10,r.size.x-10,54),-1,Color.WHITE if not shut or opening else Color(.56,.61,.65,.72+.25*over))
	say(SHORT.get(q.of,q.title),c,y+77,14,Look.TXT if not shut or opening else Look.DIM,700,.5,r.size.x-8)
	if q.key: say(q.key,r.position.x+9,y+13,13,Look.DIM,700)
	var more=""
	if opening:
		if o.state=="active":
			bar(r.position.x+12,y+112,r.size.x-24,soft(id+"part",o.done,.2),Look.own(),8)
			say("%d с"%o.left,c,y+132,13,Look.label(),700,.5)
			more="Открывается, осталось %d с"%o.left
		else:
			say("в очереди",c,y+116,13,Look.label(),700,.5)
			more="Ждёт в очереди"
	elif shut:
		var tier:bool=o.reason.begins_with("Нужен T") or o.reason==Study.Economy.LATER
		# the price in what it takes: elements, minerals or both
		var coin:="elements" if int(o.price.elements)>0 or int(o.price.minerals)<=0 else "minerals"
		var words="T%d"%o.tier if tier else str(int(o.price[coin]))
		var w=22+width(words,17,800)+(0. if tier else 24.)
		var both:bool=not tier and coin=="elements" and int(o.price.minerals)>0
		if both: w+=24+width(str(int(o.price.minerals)),17,800)+8
		icon("lock",Vector2(c-w*.5+9,y+116),18,Look.DIM)
		if not tier: art(coin.trim_suffix("s"),Vector2(c-w*.5+32,y+116),20,Color.WHITE if o.state=="ready" else Color(1,1,1,.6))
		say(words,c-w*.5+44+width(words,17,800) if both else c+w*.5,y+116,17,Look.DIM if tier else (Look.ENERGY if o.lacks[coin] else Look.TXT),800,1.)
		if both:
			art("mineral",Vector2(c+w*.5-width(str(int(o.price.minerals)),17,800)-12,y+116),20,Color.WHITE if o.state=="ready" else Color(1,1,1,.6))
			say(str(int(o.price.minerals)),c+w*.5,y+116,17,Look.ENERGY if o.lacks.minerals else Look.TXT,800,1.)
		more=o.reason if o.reason else "Можно открыть сейчас"
	elif q.pair: more=fork(q,Vector2(c,y+87),r)
	elif q.mods:
		# what the factory is able to make by now
		var top="M0"
		for m in q.mods: if m.state=="taken": top="M%d"%int(m.stage) if m.kind=="paid_mod" else str(m.id).get_slice("_",1).to_upper()
		say(top,c,y+116,19,Look.TXT,800,.5)
	# while the rules have no perks at all, what is open says so
	else: say("без перков" if data.nodes.any(func(n): return not n.pair.is_empty()) else Study.Names.agree(q.of,"открыт","открыта","открыто","открыты"),c,y+116,13,Color(Look.DIM,.7),600,.5)
	# a perk in force and a percent to take after it
	if q.got!="" and q.more.any(func(p): return p.state=="ready"):
		var mark=Rect2(r.end.x-25,y+4,20,20)
		sheet(mark,10,Look.own().lightened(.25),Look.own().darkened(.08))
		say("%",mark.get_center().x,mark.get_center().y,13,Look.ink(Look.me),800,.5)
		more+=". Можно взять процент"
	zone(r,id,q.title,q.key,func(_e):
		# a second click on what is shown already opens it
		if on and shut and o.state=="ready": order(o.id)
		else: choose(q.of),false,"",more)
	zones[-1].about=Feed.ROLES.get(q.of,"")

# The small fork under a picture: returns what the hint says about it.
func fork(q:Dictionary,from:Vector2,_r:Rect2)->String:
	var y=from.y+29
	var pale=Color(1,1,1,.30)
	if q.got!="" and q.pair.size()<2:
		half_picture(q.got,Vector2(from.x,y+3),60)
		return Study.perk_words(q.got)
	if q.got!="":
		# the taken half is large, of the lost one only a stump is left
		var side=-1. if q.pair[0].id==q.got else 1.
		var at=Vector2(from.x+side*14.,y+3)
		var stump=Vector2(from.x-side*33.,y+12)
		twig(bend(from,stump-Vector2(0,9),false),1.8,Color(1,1,1,.34),0.,true)
		var o=Rect2(stump-Vector2(9,9),Vector2(18,18))
		sheet(o,9,Color(0,.02,.03,.35))
		icon("cancel",stump,11,Color(1,1,1,.34))
		twig(bend(from,at-Vector2(0,24),false),2.,Color(1,1,1,.2),1.)
		halo(Rect2(at-Vector2(22,22),Vector2(44,44)),22,Color(Look.own(),.30),10.)
		half_picture(q.got,at,60)
		return Study.perk_words(q.got)
	var ready:bool=q.state=="ready"
	for i in q.pair.size():
		var h=q.pair[i]
		var at=Vector2(from.x+([-25.,25.][i] if q.pair.size()>1 else 0.),y+6)      # a house with one perk only (Profile S)
		var busy:bool=h.state=="active"
		twig(bend(from,at-Vector2(0,17),false),1.8,Color(Look.own().lightened(.2),.85) if ready else pale,h.done if busy else 0.)
		var s=Rect2(at-Vector2(17,17),Vector2(34,34))
		sheet(s,17,Color(0,.02,.03,.42),Color(0,.02,.03,.30))
		rim(s,17,Color(Look.own().lightened(.2),.9) if ready or busy else pale,Color(Look.own(),.5) if ready or busy else Color(1,1,1,.14),1.6)
		if busy or h.state=="queued":
			half_picture(h.id,at,34)
			if busy: ring(at,18,soft("small"+h.id,h.done,.2),Look.own().lightened(.2),4.)
	return {"ready":"Можно выбрать перк","busy":q.words}.get(q.state,q.words)

# ---------- the branch of the chosen one ----------
func branch(q:Dictionary,r:Rect2,from_x:float):
	# a stalk rises from its tile
	line(Vector2(from_x,r.end.y),Vector2(from_x,r.end.y+10),Look.own().lightened(.2),2.4)
	sheet(r,PLATE,Color(1,1,1,.085),Color(1,1,1,.035))
	rim(r,PLATE,Color(Look.own().lightened(.2),.55),Color(1,1,1,.08),1.4)
	var mid=r.get_center().y
	root_(q,Rect2(r.position+Vector2(8,8),Vector2(216,r.size.y-16)))
	if q.pair.is_empty():
		say(Feed.ROLES.get(q.of,""),r.position.x+258,mid,19,Look.DIM,600)
		return
	# the trunk: how far the best tank with it has grown, M0 to M2
	var a=Vector2(r.position.x+226,mid)
	var b=Vector2(FORK,mid)
	var open_:bool=q.open==null or q.open.state=="taken"
	var full=1.
	var n=q.count
	if n!=null: full=clampf(float(n.have)/maxf(1.,float(n.want)),0.,1.)
	var alive_:bool=q.state in ["ready","busy","taken"]
	var trunk=PackedVector2Array([a*k(),a.lerp(b,.5)*k(),b*k()])
	twig(trunk,3.,Color(1,1,1,.26 if open_ else .14),(1. if alive_ or q.state=="short" else full) if open_ else 0.,false,Look.own().lightened(.18) if alive_ else Look.ENERGY)
	if n!=null and full<1. and open_: num("M%d / M%d"%[n.have,n.want],(a.x+b.x)*.5,mid-20,18,Look.TXT,800,.5)
	var tone={"ready":Look.own().lightened(.35),"busy":Look.own().lightened(.35),"taken":Look.own().lightened(.35),"short":Look.ENERGY}.get(q.state,Look.TXT if open_ else Look.DIM)
	var words=laid(q.words,b.x-a.x-26,15,3)
	for i in words.size(): say(words[i],(a.x+b.x)*.5,mid+20+i*19,15,tone,700,.5,b.x-a.x-10)
	var tall=(r.size.y-24.)*.5
	for i in q.pair.size():
		var h=q.pair[i]
		var box=Rect2(HALVES,r.position.y+8+i*(tall+8),r.end.x-8-HALVES,tall)
		var lit={"taken":1.,"active":h.done}.get(h.state,0.)
		var pale=Color(Look.own().lightened(.25),.9) if h.state in ["ready"] else Color(1,1,1,.42 if h.state in ["short","queued"] else .17)
		twig(bend(b,Vector2(HALVES,box.get_center().y),true),3.,pale,soft("lit"+h.id,lit,.3),h.state=="lost")
		# the percents live inside the card of the taken half, so they are not seen before it is taken
		if h.id==q.got and not q.more.is_empty(): percents_(h,box,q.more)
		else: half_(h,box)
	if q.state in ["ready","short"] and q.pair.size()>1:
		var o=Rect2(Vector2(HALVES+PIC*.5+4-20,mid-12),Vector2(40,24))
		sheet(o,12,Color(.05,.09,.11,.95),Color(.03,.06,.08,.95))
		rim(o,12,Color(1,1,1,.32),Color(1,1,1,.10))
		say("или",o.get_center().x,mid,14,Look.TXT,700,.5)
	if alive_ or q.state=="short": dot_(b,Look.own().lightened(.25) if alive_ else Look.ENERGY)
func dot_(c:Vector2,hue:Color):
	var r=Rect2(c-Vector2(6,6),Vector2(12,12))
	halo(r,6,Color(hue,.4),8.)
	sheet(r,6,hue.lightened(.3),hue)

# The node itself: its picture, and how it is opened or raised.
func root_(q:Dictionary,r:Rect2):
	var o=q.open
	var shut:bool=o!=null and o.state!="taken"
	var c=r.get_center().x
	var low:bool=shut or not q.mods.is_empty()
	var y=r.position.y+(0. if low else 28.)
	photo(q.photo,Rect2(r.position.x+14,y+6,r.size.x-28,92),-1,Color.WHITE if not shut else Color(.70,.75,.79,.9))
	say(q.title,c,y+116,21,Look.TXT,800,.5)
	if q.mods and not shut:
		var wide=(r.size.x-8.-float(q.mods.size()-1)*4.)/q.mods.size()
		for i in q.mods.size(): level(q.mods[i],Rect2(r.position.x+4+i*(wide+4.),r.end.y-74,wide,70))
		return
	if not shut: return
	var b=Rect2(r.position.x+10,r.end.y-70,r.size.x-20,46)
	var id="study:"+o.id
	match o.state:
		"active":
			bar(b.position.x,b.position.y+12,b.size.x,soft("root",o.done,.2),Look.own(),10)
			say("Открывается, %d с"%o.left,c,b.position.y+38,15,Look.own().lightened(.35),700,.5)
		"queued": say("Ждёт в очереди",c,b.get_center().y,16,Look.own().lightened(.35),700,.5)
		"ready":
			b=main_face(b,CARD,id)
			var ink=Look.ink(Look.me)
			var coins=[["element",int(o.price.elements)],["mineral",int(o.price.minerals)]].filter(func(p): return p[1]>0)
			var w=width("Открыть",19,800)+14
			for p in coins: w+=24+width(str(p[1]),19,800)+8
			var x=c-w*.5+4
			x+=say("Открыть",x,b.get_center().y,19,ink,800)+14
			for p in coins:
				icon(p[0],Vector2(x+9,b.get_center().y),18,ink)
				x+=23+say(str(p[1]),x+23,b.get_center().y,19,ink,800)+8
			if q.key: say(q.key,b.end.x-12,b.get_center().y,13,Color(ink,.75),700,1.)
			act_zone(b,o)
		_:
			price(o,c,b.position.y+10,true,1. if o.state=="short" else .6)
			say(o.reason,c,b.position.y+38,15,Look.ENERGY if o.state=="short" else Look.DIM,700,.5,r.size.x-8)
			act_zone(b,o)

# A level of the factory.
func level(q:Dictionary,r:Rect2):
	var id="study:"+q.id
	var got_:bool=q.state=="taken"
	var busy:bool=q.state in ["active","queued"]
	r=button_face(r,CARD,id,got_ or busy,q.state=="closed",Color.TRANSPARENT,.75)
	var c=r.get_center().x
	say("M%d"%int(q.stage) if q.kind=="paid_mod" else str(q.id).get_slice("_",1).to_upper(),c,r.position.y+19,20,Look.TXT if q.state!="closed" else Look.DIM,800,.5)
	if got_: say("изучено",c,r.position.y+48,14,Look.TXT,700,.5)
	elif q.state=="active":
		bar(r.position.x+10,r.position.y+40,r.size.x-20,soft("lev"+q.id,q.done,.2),Look.own(),7)
		say("%d с"%q.left,c,r.position.y+58,13,Look.TXT,700,.5)
	elif busy: say("в очереди",c,r.position.y+48,14,Look.TXT,700,.5)
	elif q.kind=="paid_mod":
		var words=exact_amount(q.price.elements)+" Э"
		if q.price.minerals>0.: words+=" / "+exact_amount(q.price.minerals)+" М"
		# a stage above the level of the headquarters has no price yet: the level it waits for, not "0"
		if q.price.elements<=0. and q.price.minerals<=0.: words="нужен T%d"%q.stage
		say(words,c,r.position.y+44,12,Look.ENERGY if q.lacks.elements or q.lacks.minerals else Look.TXT,800,.5,r.size.x-3)
		say("%d с"%q.time,c,r.position.y+59,11,Look.DIM,500,.5)
	else:
		small_price("element",int(q.price.elements),q.lacks.elements,c-24,r.position.y+48,q.state)
		small_price("mineral",int(q.price.minerals),q.lacks.minerals,c+24,r.position.y+48,q.state)
	act_zone(r,q)
func small_price(pic:String,n:int,lack:bool,x:float,y:float,state:String):
	var w=17+width(str(n),14,800)
	art(pic,Vector2(x-w*.5+7,y),16,Color(1,1,1,.55 if state=="closed" else 1.))
	say(str(n),x-w*.5+17,y,14,Look.OFF if state=="closed" else (Look.ENERGY if lack else Look.TXT),800)

func half_(q:Dictionary,r:Rect2):
	var id="study:"+q.id
	var mine:bool=q.state=="taken"
	var gone:bool=q.state=="lost"
	var busy:bool=q.state in ["active","queued"]
	var shut:bool=q.state=="closed"
	var over=soft(id+"over",1. if hot==id else 0.,.14)
	if gone or shut:
		sheet(r,CARD,Color(0,.02,.03,.16 if gone else .10))
		if shut and over>0.: rim(r,CARD,Color(1,1,1,.3*over))
	else: r=button_face(r,CARD,id,mine or busy,false,Color.TRANSPARENT,.85 if mine else .6)
	var c=Vector2(r.position.x+PIC*.5+6,r.get_center().y)
	var tone=Color(1.+.15*over,1.+.15*over,1.+.15*over)
	if gone: tone=Color(.30,.34,.38,.42)
	elif shut: tone=Color(.66,.71,.75,.58+.25*over)
	half_picture(q.id,c,maxf(PIC,64./k()),tone)
	if q.state=="active": ring(c,PIC*.5-1,soft(id+"part",q.done,.2),Look.own().lightened(.2),5.)
	var x=c.x+PIC*.5+14
	var end=r.end.x-14
	var side=104. if not gone else 96.
	say(q.title,x,r.position.y+30,19,Look.OFF if gone else (Look.DIM if shut else Look.TXT),800,0.,end-side-x)
	var room=end-side-x
	var list=laid(q.what,room,14,2) if k()>=.85 or width(q.what,14,500)<=room else [q.brief]
	for i in list.size(): say(list[i],x,r.position.y+56+i*19,14,Look.OFF if gone else (Color(Look.DIM,.8) if shut else Look.DIM),500,0.,room)
	var mid=r.get_center().y
	if mine:
		command("ready",Vector2(end-46,mid-12),32)
		say("взято",end-46,mid+20,15,Look.TXT,700,.5)
	elif gone:
		icon("cancel",Vector2(end-46,mid-10),20,Look.OFF)
		say("потеряно",end-46,mid+16,14,Look.OFF,700,.5)
	elif q.state=="active": num("%d с"%q.left,end,mid,22,Look.TXT,800,1.)
	elif busy: say("в очереди",end,mid,14,Look.TXT,700,1.)
	else:
		price(q,end-34,mid-12,true,1. if not shut else .5)
		var w=width("%d с"%q.time,14,600)
		icon("clock",Vector2(end-34-w*.5-4,mid+18),15,Look.DIM if not shut else Look.OFF)
		say("%d с"%q.time,end-34-w*.5+8,mid+18,14,Look.DIM if not shut else Look.OFF,600)
	act_zone(r,q)

# A taken half with the percents that follow it: the half in a line on top, under it three to five small keys. One
# taken for good leaves the others out; while one is being studied the others only go pale, a cancel brings them back.
func percents_(q:Dictionary,r:Rect2,list:Array):
	r=button_face(r,CARD,"study:"+q.id,true,false,Color.TRANSPARENT,.85)
	act_zone(r,q)
	var y=r.position.y+20
	half_picture(q.id,Vector2(r.position.x+26,y+1),36)
	var x=r.position.x+50
	x+=say(q.title,x,y,18,Look.TXT,800)+12
	var end=r.end.x-12
	command("ready",Vector2(end-9,y),22)
	var w=say("взято",end-24,y,14,Look.TXT,700,1.)
	say(q.brief,x,y,14,Look.DIM,500,0.,end-36-w-x)
	var area=Rect2(r.position.x+6,r.position.y+39,r.size.x-12,r.size.y-45)
	for p in list: if p.state=="taken": return chosen_percent(p,area)
	var wide=(area.size.x-(list.size()-1)*6.)/list.size()
	for i in list.size(): percent_key(list[i],Rect2(area.position.x+i*(wide+6.),area.position.y,wide,area.size.y))

func percent_key(q:Dictionary,r:Rect2):
	var id="study:"+q.id
	var busy:bool=q.state in ["active","queued"]
	var dim:bool=q.state in ["closed","lost"]
	if dim: sheet(r,CHIP_,Color(0,.02,.03,.18))
	else: r=button_face(r,CHIP_,id,busy,false,Color.TRANSPARENT,.75)
	var c=r.get_center().x
	say(q.chip,c,r.position.y+11,14,Look.OFF if dim else Look.TXT,800,.5,r.size.x-6)
	say(q.gain,c,r.position.y+27,13,Look.OFF if dim else Look.DIM,700,.5,r.size.x-6)
	var y=r.position.y+44
	if q.state=="active":
		say("%d с"%q.left,c,y-2,13,Look.TXT,800,.5)
		bar(r.position.x+8,r.end.y-6,r.size.x-16,soft(id+"part",q.done,.2),Look.own(),4)
	elif q.state=="queued": say("в очереди",c,y,13,Look.TXT,700,.5)
	elif not dim:
		var parts=[]
		for p in [["element","elements"],["mineral","minerals"]]: if int(q.price[p[1]])>0: parts.append([p[0],str(int(q.price[p[1]])),q.lacks[p[1]]])
		var time="%d с"%q.time
		var all=width(time,13,600)
		for p in parts: all+=17+width(p[1],14,800)+9
		var x=c-all*.5
		for p in parts:
			art(p[0],Vector2(x+7,y),15)
			x+=17
			x+=say(p[1],x,y,14,Look.ENERGY if p[2] else Look.TXT,800)+9
		say(time,x,y,13,Look.DIM,600)
	act_zone(r,q)

func chosen_percent(q:Dictionary,r:Rect2):
	sheet(r,CHIP_,Color(Look.own(),.20),Color(Look.own(),.34))
	rim(r,CHIP_,Color(Look.own().lightened(.25),.8),Color(Look.own(),.45),1.4)
	command("ready",Vector2(r.position.x+24,r.get_center().y),30)
	var x=r.position.x+48
	var w=r.end.x-10-x
	say("%s %s"%[q.chip,q.gain] if q.gain.left(1) in ["+","−"] else "%s: %s"%[q.chip,q.gain],x,r.position.y+17,17,Look.TXT,800,0.,w)
	say(q.what,x,r.position.y+39,14,Look.DIM,500,0.,w)
	act_zone(r,q)

# Elements, then minerals; what is lacking is amber.
func price(q:Dictionary,x:float,y:float,middle:=false,pale:=1.):
	var list=[]
	for k_ in [["element","elements"],["mineral","minerals"]]: if int(q.price[k_[1]])>0: list.append([k_[0],str(int(q.price[k_[1]])),q.lacks[k_[1]]])
	var w=0.
	for p in list: w+=24+width(p[1],19,800)+10
	if middle: x-=(w-10)*.5
	for p in list:
		art(p[0],Vector2(x+10,y),22,Color(1,1,1,pale))
		x+=24
		x+=say(p[1],x,y,19,Color(Look.ENERGY if p[2] else Look.TXT,pale),800)+10

func act_zone(r:Rect2,q:Dictionary):
	var free:bool=q.state in ["ready","short"]
	var off:bool=q.state in ["short","closed","lost"]
	var part:bool=q.kind=="percent"
	var more={"taken":"Уже действует","lost":"Взят другой процент: этот больше не изучить" if part else "Взята другая половина: этого больше не изучить","active":"Изучается, осталось %d с"%q.left,"queued":"Ждёт в очереди"}.get(q.state,"")
	# a pair of a building does nothing till each house is rebuilt
	if q.state=="taken" and q.kind=="pair" and Study.Names.BUILDINGS.has(q.of): more="Изучено. Каждое здание перестраивают отдельно"
	var once="Половина выбирается навсегда" if q.kind in ["perk","pair"] and free else ("Из процентов берут только один, навсегда" if part and free else more)
	zone(r,"study:"+q.id,q.title,q.key if q.state!="taken" else "",(func(_e): order(q.id) if q.state=="ready" else hud.send("study:"+q.id,false)) if free else Callable(),off and q.reason!="",q.reason,once)
	zones[-1].about=q.what if q.what else Feed.ROLES.get(q.of,"")
	if q.state in ["ready","short","closed"]: zones[-1].cost={"element":q.price.elements if q.kind=="paid_mod" else int(q.price.elements),"mineral":q.price.minerals if q.kind=="paid_mod" else int(q.price.minerals),"time":q.time}
