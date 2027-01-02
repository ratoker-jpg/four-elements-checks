extends "res://rts/ui/pane.gd"
# Pictures of the news that the hand can move: a pair is a shutter "было / стало" dragged by the mouse, a press without
# a drag opens the picture. Shared by the list of cards and by the picture over the whole screen.
const News=preload("res://rts/ui/news.gd")
const GRIP=34.                        # how near to the edge of the shutter the hand takes it at once
static var splits={}                  # picture -> where its shutter stands, 0..1
var shots={}                          # zone -> {r, card}, of the last drawing
var taken=""                          # the zone under the pressed button
var from=Vector2.ZERO
var pulling=false

func k()->float: return hud.k()

static func shutter(card:Dictionary)->float: return splits.get(card.image,card.split)
static func paired(card:Dictionary)->bool: return News.picture(card.before)!=null and News.picture(card.image)!=null

# The part of the picture that fills the place without bending it.
static func cut(t:Texture2D,r:Rect2)->Rect2:
	var a=t.get_size()
	var s=maxf(r.size.x/a.x,r.size.y/a.y)
	var part=r.size/s/a
	return Rect2((Vector2.ONE-part)*.5,part)
func filled(t:Texture2D,r:Rect2,points:PackedVector2Array):
	var c=cut(t,r)
	var uv=PackedVector2Array()
	for q in points: uv.append(c.position+(q-r.position)/r.size*c.size)
	draw_colored_polygon(scaled(points),Color.WHITE,uv,t)

func show_card(card:Dictionary,r:Rect2,radius:float,id:String,large:=false):
	var t=News.picture(card.image)
	var body=rounded(r,radius)
	if t: filled(t,r,body)
	else: sheet(r,radius,Color(0,.02,.03,.40),Color(0,.02,.03,.26))
	shots[id]={"r":r,"card":card}
	var over=soft(id+"lit",1. if hot==id or taken==id else 0.,.16)
	if paired(card):
		var x=r.position.x+r.size.x*shutter(card)
		for part in Geometry2D.intersect_polygons(body,rounded(Rect2(r.position,Vector2(maxf(.01,x-r.position.x),r.size.y)),.01)): filled(News.picture(card.before),r,part)
		var size_=19. if large else 16.
		label(card.labels[0],Vector2(r.position.x+14,r.position.y+14),size_,0.,smoothstep(20.,90.,x-r.position.x-width(card.labels[0],size_,700)-20.))
		label(card.labels[1],Vector2(r.end.x-14,r.position.y+14),size_,1.,smoothstep(20.,90.,r.end.x-x-width(card.labels[1],size_,700)-20.))
		# the edge of the shutter and its handle
		rect(Rect2(x-4,r.position.y,8,r.size.y),Color(0,.02,.03,.20))
		rect(Rect2(x-1.5,r.position.y,3,r.size.y),Color.WHITE)
		var h=(24. if large else 20.)+2.*over
		var c=Vector2(x,r.get_center().y)
		var knob=Rect2(c-Vector2(h,h),Vector2(h,h)*2.)
		halo(knob,h,Color(0,.02,.03,.55),10.)
		sheet(knob,h,Color.WHITE,Color("d5e2e5"))
		rim(knob,h,Color(Look.own(),.35+.65*over),Color(Look.own(),.35+.65*over),2.)
		for s in [-1.,1.]: shape(PackedVector2Array([c+Vector2(s*h*.62,0),c+Vector2(s*h*.24,-h*.32),c+Vector2(s*h*.24,h*.32)]),Color("16302f"))
	rim(r,radius,Color(1,1,1,.30+.35*over),Color(1,1,1,.10+.25*over))
	zone(r,id)
func label(s:String,at:Vector2,size_:float,side:float,strong:float):
	if strong<=.01: return
	var w=width(s,size_,700)+22.
	var r=Rect2(at.x-w*side,at.y,w,size_*1.8)
	sheet(r,r.size.y*.5,Color(.02,.06,.07,.74*strong),Color(.02,.06,.07,.82*strong))
	rim(r,r.size.y*.5,Color(1,1,1,.30*strong),Color(1,1,1,.12*strong))
	say(s,r.get_center().x,r.get_center().y,size_,Color(Look.TXT,strong),700,.5)

func opened(_card): pass
func _process(dt):
	super._process(dt)
	if visible and not News.tasks.is_empty(): queue_redraw()
func _gui_input(e):
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		var z=zone_at(e.position)
		if e.pressed and z and shots.has(z.id):
			taken=z.id
			from=e.position/k()
			var q=shots[taken]
			pulling=paired(q.card) and absf(from.x-q.r.position.x-q.r.size.x*shutter(q.card))<GRIP
			if pulling: drag(from)
			queue_redraw()
			accept_event()
			return
		if not e.pressed and taken:
			var q=shots.get(taken)
			var same:bool=z!=null and z.id==taken and not pulling
			taken=""
			pulling=false
			queue_redraw()
			if same and q:
				UiSound.play("ui_press")
				opened(q.card)
			accept_event()
			return
	if e is InputEventMouseMotion:
		if taken:
			var at=e.position/k()
			if not pulling and shots.has(taken) and paired(shots[taken].card) and absf(at.x-from.x)>6.: pulling=true
			if pulling: drag(at)
			accept_event()
			return
		var z=zone_at(e.position)
		mouse_default_cursor_shape=Control.CURSOR_ARROW
		if z and shots.has(z.id):
			var q=shots[z.id]
			mouse_default_cursor_shape=Control.CURSOR_HSPLIT if paired(q.card) and absf(e.position.x/k()-q.r.position.x-q.r.size.x*shutter(q.card))<GRIP else Control.CURSOR_POINTING_HAND
	super._gui_input(e)
func drag(at:Vector2):
	var q=shots.get(taken)
	if q==null: return
	splits[q.card.image]=clampf((at.x-q.r.position.x)/q.r.size.x,.02,.98)
	queue_redraw()

# Words in lines no longer than w; the first line may begin further right. Nothing is ever cut off.
func lines_of(text:String,w:float,size_:float,weight:=500,first:=0.)->Array:
	var lines=[""]
	for word in text.split(" ",false):
		var room=w-(first if lines.size()==1 else 0.)
		var next=(lines[-1]+" "+word).strip_edges()
		if lines[-1]!="" and width(next,size_,weight)>room: lines.append(word)
		else: lines[-1]=next
	return lines
