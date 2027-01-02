extends RefCounted
# After the match: how it went over time, the best tank, the sums. result: {won,text,time,rows,history,best}
const Look=preload("res://rts/ui/skin.gd")
const UiState=preload("res://rts/ui_state.gd")
const Feed=preload("res://rts/ui/feed.gd")

static func draw(p):
	p.backdrop(.2)
	var q=p.result
	var x=230+p.left()
	var watched:bool=q.get("watched",false)     # no side of his own: neither a victory nor a defeat
	p.art("element",Vector2(x+44,182),92,Color.WHITE if q.won or watched else Color(.62,.66,.68))
	p.say("Партия окончена" if watched else "Победа" if q.won else "Поражение",x+112,166,72,Look.TXT,800)
	p.say(q.text+". Партия шла "+Look.clock(q.time),x+116,228,19,Look.DIM)
	var h=q.get("history",{"time":[],"income":[[],[]],"army":[[],[]]})
	var sides=q.get("sides",[{"team":Look.me,"name":"Ты"},{"team":1-Look.me,"name":"Бот"}])
	chart(p,Rect2(x,286,860,256),"Добыча сырья, в минуту",h.time,h.income,sides)
	chart(p,Rect2(x,562,860,256),"Танков в строю",h.time,h.army,sides)
	if Feed.SRules.no_xp(Feed.econ): table(p,Rect2(x+884,286,576,532),q.rows,sides)      # no experience, no best tank
	else:
		best(p,Rect2(x+884,286,576,256),q.get("best"))
		table(p,Rect2(x+884,562,576,256),q.rows,sides)
	if q.get("trophies",[]) and preload("res://rts/ui/menu/hangar.gd").with_trophies:
		p.art("element",Vector2(x+900,893),40)
		p.say("Новый трофей в ангаре: "+", ".join(q.trophies),x+930,893,19,Look.ENERGY,700,0.,530)
	p.button(Rect2(x,862,280,62),"restart","Ещё партию",20)
	p.link(x+324,893,"menu","В главное меню")

static func panel(p,r:Rect2,title:String,_edge:=7):
	p.slab(r,p.PLATE+2.,Look.own(),.1)
	p.say(title,r.position.x+28,r.position.y+30,16,Look.TXT,700)

# lines: one per side, in the order of `sides`; the player's is the first.
static func chart(p,r:Rect2,title:String,time:Array,lines:Array,sides:Array):
	panel(p,r,title)
	var a=Rect2(r.position+Vector2(70,58),r.size-Vector2(100,100))
	var x=r.end.x-22
	for i in range(sides.size()-1,-1,-1):
		x-=p.width(sides[i].name,14,600)+44
		p.sheet(Rect2(x,r.position.y+27,16,6),3,Look.coat(sides[i].team))
		p.say(sides[i].name,x+22,r.position.y+30,14,Look.TXT,600)
	var most=1.
	for l in lines: for v in l: most=maxf(most,v)
	var unit=pow(10.,floorf(log(most)/log(10.)))
	for s in [1.,2.,3.,4.,6.,8.,10.]:
		if most<=unit*s:
			most=unit*s
			break
	if most<2.: most=2.
	for i in 3:
		var y=a.end.y-a.size.y*i*.5
		p.line(Vector2(a.position.x,y),Vector2(a.end.x,y),Look.LINE if i==0 else Look.HAIR)
		p.num(str(roundi(most*i*.5)),a.position.x-12,y,13,Look.DIM,600,1.)
	if time.size()<2:
		p.say("Партия была слишком короткой",a.get_center().x,a.get_center().y-24,16,Look.DIM,500,.5)
		return
	var last=float(time[-1])
	for i in 5: p.num(Look.clock(last*i*.25),a.position.x+a.size.x*i*.25,a.end.y+20,13,Look.DIM,500,[0.,.5,.5,.5,1.][i])
	# the player's line lies on top of the others
	for n in range(mini(lines.size(),sides.size())-1,-1,-1):
		var c=Look.coat(sides[n].team)
		var line=PackedVector2Array()
		for i in time.size(): line.append(Vector2(a.position.x+a.size.x*time[i]/last,a.end.y-a.size.y*minf(1.,lines[n][i]/most)))
		if n==0:
			for i in line.size()-1: p.draw_polygon(p.scaled(PackedVector2Array([line[i],line[i+1],Vector2(line[i+1].x,a.end.y),Vector2(line[i].x,a.end.y)])),PackedColorArray([Color(c,.26),Color(c,.26),Color(c,.02),Color(c,.02)]))
		p.draw_polyline(p.scaled(line),c,maxf(1.5,2.6*p.k()),true)
		p.draw_circle(line[-1]*p.k(),4.5*p.k(),c,true,-1.,true)

static func best(p,r:Rect2,q):
	panel(p,r,"Лучший танк",1)
	if q==null:
		p.say("Ни один танк не отличился",r.get_center().x,r.get_center().y,16,Look.DIM,500,.5)
		return
	var t=p.shell.portrait(q)
	if t: p.picture(t,Rect2(r.position+Vector2(10,42),Vector2(268,201)))
	var x=r.position.x+296
	var y=r.position.y+84
	p.say(UiState.HULLS[q.hull]+" M%d"%q.hull_mod,x,y,22,Look.TXT,700)
	p.say(UiState.GUNS[q.gun]+" M%d"%q.gun_mod,x,y+32,22,Look.TXT,700)
	p.num(str(int(q.xp)),x,y+82,32,Look.own(),700)
	p.say("опыта за урон",x,y+110,14,Look.DIM)
	p.say("Дошёл до конца" if q.alive else "Погиб в бою",x,y+138,14,Look.DIM)

static func table(p,r:Rect2,rows:Array,sides:Array):
	panel(p,r,"Итоги",3)
	var y0=r.position.y+62
	var step=minf(38. if r.size.y<300. else 64.,(r.size.y-72.)/maxf(1.,rows.size()))
	# columns from the right, narrower when there are more of them
	var wide=122. if sides.size()<3 else (392./sides.size() if sides.size()>2 else 122.)
	var column=func(i:int)->float: return r.end.x-28-(sides.size()-1-i)*wide
	for i in rows.size():
		var q=rows[i]
		var y=y0+i*step+step*.5-6
		if i: p.line(Vector2(r.position.x+28,y-step*.5),Vector2(r.end.x-28,y-step*.5),Look.HAIR)
		p.say(q[0],r.position.x+28,y,15,Look.DIM,500)
		for n in sides.size(): p.num(str(int(q[n+1])),column.call(n),y,17 if sides.size()<4 else 15,Look.TXT,700,1.)
	for n in sides.size():
		var side=sides[n]
		p.say(side.name,column.call(n),r.position.y+30,14 if sides.size()<4 else 12,Look.coat(side.team).lerp(Color.WHITE,.25),700,1.)
