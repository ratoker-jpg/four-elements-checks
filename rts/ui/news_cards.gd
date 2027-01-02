extends "res://rts/ui/news_pics.gd"
# The cards of one release: a large picture, its name, a line or two, and what to check. A window of its own that cuts what
# goes past its edges and rolls by the wheel, by the keys and by the strip on the right.
const PAD=10.                         # from the edge of a card to its picture
const GAP=22.
const SIDE=26.                        # the strip on the right
const INNER=18.
const NAME=27.
const BODY=19.
const STEP=28.                        # from line to line
var list=[]                           # all the releases
var chosen=0
var fresh=[]                          # ids that were new when the window was opened
var blocks=[]                         # [{card, r, pic, name, text, check}], places on the long sheet
var high=0.                           # of the whole sheet
var to=0.                             # where the sheet is going, and where it is
var at=0.
var laid_for=[]
var zoom                              # news_zoom.gd

func _ready():
	super._ready()
	clip_contents=true
	rises=Vector2.ZERO

func begin():
	visible=true
	chosen=0
	last_lit=0
	roll_to(0.,true)
	appear()
func choose(i:int):
	if i==chosen or i<0 or i>=list.size(): return
	chosen=i
	last_lit=0
	roll_to(0.,true)
	appear()
func opened(card): zoom.begin(list[chosen].cards,card)

# Puts the window at its place on the page.
func set_room(r:Rect2):
	var there=(r.position*k()).round()
	var wide=(r.size*k()).ceil()
	units=r.size
	outline=PackedVector2Array([Vector2.ZERO,Vector2(units.x,0),units,Vector2(0,units.y)])
	if there!=home or wide!=size:
		home=there
		size=wide
		position=there
		queue_redraw()
	arrange()

# Where everything lies. Two narrow cards share a row and are of one height.
func arrange():
	if list.is_empty(): return
	var key=[list[chosen].id,units,k()]
	if key==laid_for: return
	laid_for=key
	blocks.clear()
	var w=units.x-SIDE
	var half=(w-GAP)*.5
	var y=0.
	var cards=list[chosen].cards
	var i=0
	while i<cards.size():
		if cards[i].wide or i+1>=cards.size() or cards[i+1].wide:
			blocks.append(broad(cards[i],Rect2(0,y,w,0)))
			i+=1
		else:
			var a=narrow(cards[i],Rect2(0,y,half,0))
			var b=narrow(cards[i+1],Rect2(half+GAP,y,half,0))
			var h=maxf(a.r.size.y,b.r.size.y)
			for q in [a,b]:
				q.check.position.y+=h-q.r.size.y
				q.r.size.y=h
			blocks.append_array([a,b])
			i+=2
		y=blocks[-1].r.end.y+GAP
	high=y-GAP
	roll_to(to,true)
func narrow(card:Dictionary,r:Rect2)->Dictionary:
	var pic=Rect2()
	var y=r.position.y+PAD
	if News.good(card.image):
		pic=Rect2(r.position.x+PAD,y,r.size.x-PAD*2.,roundf((r.size.x-PAD*2.)*9./16.))
		y=pic.end.y
	var x=r.position.x+PAD+8
	var w=r.size.x-PAD*2.-16
	var q={"card":card,"pic":pic,"name":lines_of(card.title,w,NAME,800),"text":lines_of(card.text,w,BODY),"x":x,"y":y+16}
	y=q.y+q.name.size()*34.+6+q.text.size()*STEP+16
	q.check=Rect2(r.position.x+PAD,y,r.size.x-PAD*2.,check_high(card,r.size.x-PAD*2.))
	q.r=Rect2(r.position,Vector2(r.size.x,q.check.end.y+PAD-r.position.y))
	return q
# Over the whole width: the words on the left, what to check on the right.
func broad(card:Dictionary,r:Rect2)->Dictionary:
	var pic=Rect2()
	var y=r.position.y+PAD
	if News.good(card.image):
		pic=Rect2(r.position.x+PAD,y,r.size.x-PAD*2.,roundf((r.size.x-PAD*2.)*.5))
		y=pic.end.y+PAD
	var half=(r.size.x-PAD*3.)*.5
	var x=r.position.x+PAD+8
	var text_width=r.size.x-2.*PAD-16 if News.Build.friend() else half-24
	var q={"card":card,"pic":pic,"name":lines_of(card.title,text_width,NAME,800),"text":lines_of(card.text,text_width,BODY),"x":x,"y":y+6}
	var h=maxf(12+q.name.size()*34.+6+q.text.size()*STEP,check_high(card,half))
	q.check=Rect2(r.position.x+PAD*2.+half,y,half,h)
	q.r=Rect2(r.position,Vector2(r.size.x,y+h+PAD-r.position.y))
	return q
const WORD="Проверь:"
const HANG=34.                        # the words stand clear of the sign
static func word_of(card:Dictionary)->String: return card.word if card.word else WORD
func check_lines(card:Dictionary,w:float)->Array: return lines_of(card.check,w-INNER*2.-HANG,BODY,600,width(word_of(card),BODY,800)+8.)
func check_high(card:Dictionary,w:float)->float: return 0. if card.check=="" else check_lines(card,w).size()*STEP+26.

func most()->float: return maxf(0.,high-units.y)
func roll_to(y:float,now_:=false):
	to=clampf(y,0.,most())
	if now_ or not moving(): at=to
	queue_redraw()
func roll(by:float): roll_to(to+by)
func reach(i:int): if i<blocks.size(): roll_to(blocks[i].r.position.y)
# The card that is being read: the names on the left light up after it.
func reading()->int:
	if most()>0. and at>=most()-2.:
		return mini(blocks.size()-1,maxi(first_seen(),last_lit))
	return first_seen()
var last_lit=0                        # the one asked for by name, when the sheet has no room to bring it to the top
func first_seen()->int:
	for i in blocks.size(): if blocks[i].r.position.y+blocks[i].r.size.y*.5>at: return i
	return 0
func _process(dt):
	super._process(dt)
	if visible and at!=to:
		at=lerpf(at,to,1.-exp(-dt*16.))
		if absf(at-to)<.4: at=to
		queue_redraw()
		hud.queue_redraw()

func paint():
	shots.clear()
	if blocks.is_empty(): return
	for i in blocks.size():
		var q=blocks[i]
		if q.r.end.y<at-4. or q.r.position.y>at+units.y+4.: continue
		one(q,i)
	# what goes on past the edge fades out
	var w=units.x-SIDE+2
	var dark=Color(.045,.085,.09,.85)
	var up=minf(1.,at/40.)
	var down=minf(1.,(most()-at)/40.)
	if up>0.: fade(PackedVector2Array([Vector2(0,0),Vector2(w,0),Vector2(w,22),Vector2(0,22)]),Color(dark,dark.a*up),Color(dark,0.))
	if down>0.: fade(PackedVector2Array([Vector2(0,units.y-34),Vector2(w,units.y-34),Vector2(w,units.y),Vector2(0,units.y)]),Color(dark,0.),Color(dark,dark.a*down))
	if most()>0.:
		var r=strip()
		sheet(Rect2(units.x-10,0,8,units.y),4,Color(0,.02,.03,.34))
		var over=soft("strip",1. if hot=="strip" or held=="strip" else 0.)
		sheet(r,4,Color(Look.own().lerp(Color.WHITE,.25+.35*over),.75+.25*over),Color(Look.own(),.65+.35*over))
		zone(Rect2(units.x-20,0,20,units.y),"strip")
func strip()->Rect2:
	var h=maxf(60.,units.y*units.y/high)
	return Rect2(units.x-10,(units.y-h)*at/maxf(1.,most()),8,h)

func one(q:Dictionary,i:int):
	var up=Vector2(0,-at)
	var r=Rect2(q.r.position+up,q.r.size)
	sheet(r,PLATE+2,Color(.90,.97,1.,.085),Color(.90,.97,1.,.045))
	rim(r,PLATE+2,Color(.93,.99,1.,.22),Color(.93,.99,1.,.07))
	if q.pic.size.x>0.: show_card(q.card,Rect2(q.pic.position+up,q.pic.size),CARD,"pic:%d"%i)
	var y=q.y-at+17
	for s in q.name:
		say(s,q.x,y,NAME,Look.TXT,800)
		y+=34
	y+=4
	for s in q.text:
		say(s,q.x,y,BODY,Look.DIM,500)
		y+=STEP
	if q.card.check=="": return
	var b=Rect2(q.check.position+up,q.check.size)
	var c=Look.ENERGY if q.card.word else Look.own()      # amber: this one is not to be checked
	sheet(b,CARD,Color(c,.20),Color(c,.12))
	rim(b,CARD,Color(c.lightened(.2),.60),Color(c,.26))
	var lines=check_lines(q.card,b.size.x)
	y=b.position.y+(b.size.y-(lines.size()-1)*STEP)*.5
	icon("alert" if q.card.word else "check",Vector2(b.position.x+INNER+11,y),24,c.lightened(.35))
	var first=say(word_of(q.card),b.position.x+INNER+HANG,y,BODY,c.lightened(.42),800)+8.
	for j in lines.size(): say(lines[j],b.position.x+INNER+HANG+(first if j==0 else 0.),y+j*STEP,BODY,Look.TXT,600)

func _gui_input(e):
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		roll(-150. if e.button_index==MOUSE_BUTTON_WHEEL_UP else 150.)
		accept_event()
		return
	super._gui_input(e)
	if held=="strip" and (e is InputEventMouseMotion or e is InputEventMouseButton):
		var h=strip().size.y
		roll_to((e.position.y/k()-h*.5)/maxf(1.,units.y-h)*most(),true)
		hud.queue_redraw()
