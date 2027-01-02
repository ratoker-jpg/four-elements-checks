extends "res://rts/ui/pane.gd"
# The glass of the developer's window: a column at the right side. It is its own "hud" for the shared drawing.
const WIDE=360.
const TOP=118.
const CHIP=206.                 # the small button the window is in the menu
var dev
var folded=false
var chip=false                  # on the menu page, closed: one button that opens it
var tipped=null                 # the zone under the mouse
var motion=false
var over=false                  # more to say than the screen holds

func _ready():
	hud=self
	super._ready()
	visible=false
	get_viewport().size_changed.connect(queue_redraw)
func k()->float:
	var s=get_viewport_rect().size
	return minf(s.y/1080.,s.x/1500.)
func moving()->bool: return false
func passing()->bool: return false
func tip(_pane,z):
	tipped=z
	queue_redraw()
func refuse(reason): dev.say(str(reason))

func show_as(window:bool,button:bool,folded_:bool):
	var on=window or button
	if button!=chip or folded_!=folded or on!=visible:
		chip=button
		folded=folded_
		visible=on
		tipped=null
		queue_redraw()
	if on: fit()
func fit():
	var w=get_viewport_rect().size.x/k()
	var at=Vector2((w-units.x-12.)*k(),top()*k()).round()
	var wide=(units*k()).ceil()
	if position!=at or size!=wide:
		position=at
		home=at
		size=wide
		queue_redraw()

func menu()->bool: return dev.page()=="menu"
func top()->float: return 16. if menu() else TOP       # in the menu nothing stands over it: the window opens out of its button
func height()->float:
	if chip: return 58.
	if folded: return 52.
	var h=52.+(0. if dev.stand.on else 46.)
	for r in dev.rows():
		match r[0]:
			"head": h+=24.
			"text": h+=24.*laid(r[1],WIDE-36,15,3).size()+4.
			"pick","duo","bot": h+=44.
			"keys": h+=ceili(r[2].size()/float(r[1]))*46.+4.
			"mind":
				h+=25.
				for line in r[2]: h+=18.*laid(line,WIDE-44,13,4).size()
	# the thoughts of a bot can be long: the window never goes under the edge of the screen
	var room=get_viewport_rect().size.y/k()-top()-8.
	over=h+foot()>room
	return minf(h+foot(),room)
# (on the platform nothing is counted anyway: only what was said takes room there)
func told()->Array: return laid(dev.said,WIDE-36,14,2) if dev.said else []
func foot()->float: return (58. if (dev.shell.cheated and not dev.stand.on) or dev.said else 10.)+18.*maxi(0,told().size()-1)

func paint():
	units=Vector2(CHIP if chip else WIDE,height())
	plain()
	fit()
	plate(.2,.2)
	if chip:
		var f=button_face(Rect2(8,8,CHIP-16,42),CARD,"window",false,false)
		icon("repair",Vector2(f.position.x+24,f.get_center().y),20)
		say("Разработчик",f.position.x+42,f.get_center().y,16,Look.TXT,700)
		say("F3",f.end.x-14,f.get_center().y+1,13,Look.DIM,700,1.)
		zone(Rect2(8,8,CHIP-16,42),"window","Окно разработчика: боты, площадка, метка","F3",func(_e): dev.act("window"))
		return
	var stand:bool=dev.stand.on
	say("Площадка" if stand else "Разработчик",18,27,20,Look.TXT,800)
	say("F3",164,28,13,Look.DIM,700)
	# in the menu closed and folded are one thing: the small button
	if menu(): lit_key(Rect2(WIDE-48,8,38,36),["window","−","F3","Свернуть в кнопку",false,false])
	else:
		lit_key(Rect2(WIDE-92,8,38,36),["fold","+" if folded else "−","","Свернуть или развернуть",false,false])
		lit_key(Rect2(WIDE-48,8,38,36),["window","×","F3","Закрыть окно",false,false])
	if not folded:
		var tabs=[] if stand else dev.tabs()
		var w=(WIDE-20.)/maxi(1,tabs.size())
		for i in tabs.size(): lit_key(Rect2(10+i*w,50,w-4,38),["tab:"+tabs[i][0],tabs[i][1],"","Раздел «%s»"%tabs[i][1],dev.tab==tabs[i][0],false],14)
		var y=52. if stand else 98.
		var cut=false
		for r in dev.rows():
			match r[0]:
				"head":
					say(r[1],18,y+12,13,Look.label(),700)
					y+=24.
				"text":
					for words in laid(r[1],WIDE-36,15,3):
						say(words,18,y+12,15,Look.DIM,500,0.,WIDE-30)
						y+=24.
					y+=4.
				"pick":
					lit_key(Rect2(14,y,42,38),[r[2]+":-1","‹","","Предыдущее",false,false],22)
					lit_key(Rect2(WIDE-56,y,42,38),[r[2]+":1","›","","Следующее",false,false],22)
					well(Rect2(60,y,WIDE-120,38),CARD)
					say(r[1],WIDE*.5,y+19,16,Look.TXT,700,.5,WIDE-132)
					y+=44.
				"bot":
					lit_key(Rect2(14,y,42,38),[r[2]+":-1","‹","","Предыдущее",false,false],22)
					lit_key(Rect2(WIDE-56,y,42,38),[r[2]+":1","›","","Следующее",false,false],22)
					well(Rect2(60,y,WIDE-120,38),CARD)
					picture(r[3],Rect2(66,y+4,30,30),Color(1,1,1,.35 if r[4] else 1.))
					say(r[1],WIDE*.5,y+19,16,Look.OFF if r[4] else Look.TXT,700,.5,WIDE-200 if r[3] else WIDE-132)
					y+=44.
				"duo":
					var half=(WIDE-28.+6.)*.5
					for i in 2:
						var x=14.+i*half
						var wide=half-6.
						lit_key(Rect2(x,y,30,38),[r[i+1][1]+":-1","‹","","Предыдущее",false,false],20)
						lit_key(Rect2(x+wide-30,y,30,38),[r[i+1][1]+":1","›","","Следующее",false,false],20)
						well(Rect2(x+32,y,wide-64,38),CARD)
						say(r[i+1][0],x+wide*.5,y+19,14,Look.TXT,700,.5,wide-68)
					y+=44.
				"keys":
					var per=int(r[1])
					var each=(WIDE-28.+6.)/per
					for i in r[2].size(): lit_key(Rect2(14+(i%per)*each,y+(i/per)*46,each-6,40),r[2][i])
					y+=ceili(r[2].size()/float(per))*46.+4.
				"mind":
					var low=units.y-foot()+(-18. if over else .5)
					if y+39.>low: cut=true
					if cut: continue
					say(r[1],18,y+10,13,Look.label(),700,0.,WIDE-30)
					y+=21.
					for line in r[2]:
						for words in laid(line,WIDE-44,13,4):
							if y+18.>low: cut=true
							if cut: break
							say(words,22,y+9,13,Look.TXT,500,0.,WIDE-34)
							y+=18.
					y+=4.
		if cut:
			say("… дальше не влезло",22,y+9,13,Look.DIM,700)
			y+=18.
		var lines=told()
		for i in lines.size(): say(lines[i],18,y+12+18*i,14,Look.TXT,600,0.,WIDE-30)
		if dev.shell.cheated and not stand: say("Партия не в зачёт",18,y+20+18*lines.size() if dev.said else y+14,14,Look.ENERGY,800)
	# the hint of what is under the mouse, to the left of the window
	if tipped and tipped.title:
		var words=tipped.title+("  ·  "+tipped.key if tipped.key else "")
		var w=width(words,14,600)+28.
		var y=clampf(tipped.rect.position.y,0.,units.y-36.)
		slab(Rect2(-w-8,y,w,36),CARD,Color.TRANSPARENT,.3,.1)
		say(words,-w+6,y+18,14,Look.TXT,600)

# b: [id, words, key, hint, lit, off]
func lit_key(r:Rect2,b:Array,size_:=15.):
	var id:String=b[0]
	var face=button_face(r,KEY,id,b[4],b[5])
	say(b[1],face.get_center().x,face.get_center().y,size_,Look.OFF if b[5] else Look.TXT,700,.5,r.size.x-8)
	zone(r,id,b[3],b[2],func(_e): dev.act(id),b[5],b[3])
