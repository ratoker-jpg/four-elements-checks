extends Control
# The pencil of a mark (brief 417): the left button draws a red line over the frame taken at the key. The strokes are kept
# in pixels of the screen; the map places and what was circled are reckoned from what was known at that moment.
# Only the left button is taken, and only while a mark is open: the other buttons go where they always went.
const RED=Color(.96,.13,.09)
const WIDE=7.                  # of a 1080 screen
const STEP=3.                  # a new point no nearer than this
const NEAR=60.                 # "near" the line, of a 1080 screen
const ENDS=100.                # "at the end" of an arrow
var mark
var strokes:=[]                # PackedVector2Array: what the hand did
var ground:=[]                 # for every stroke: its places on the map (null: past the land)
var drawing:=false
var frame:Texture2D            # the still frame under the strokes
var picked:=[]                 # ids of what the last told() named

func _init():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	visible=false

func thick()->float: return WIDE*get_viewport_rect().size.y/1080.

func open(picture:Image):
	strokes=[]
	ground=[]
	drawing=false
	frame=ImageTexture.create_from_image(picture) if picture and picture.get_width()>8 else null
	position=Vector2.ZERO
	size=get_viewport_rect().size
	visible=true
	queue_redraw()
func shut():
	visible=false
	drawing=false
	frame=null

func undo()->bool:
	if strokes.is_empty(): return false
	strokes.pop_back()
	ground.pop_back()
	drawing=false
	queue_redraw()
	return true

func _input(e):
	if not mark.typing or not e is InputEventMouse: return
	if e is InputEventMouseButton:
		if e.button_index!=MOUSE_BUTTON_LEFT:
			# while a mark is open the match gets no mouse: no order given blind, no camera turned off the frame
			if not mark.holds_point(e.position): get_viewport().set_input_as_handled()
			return
		if e.pressed:
			if mark.holds_point(e.position): return      # the plate of the mark: its words and its buttons
			drawing=true
			strokes.append(PackedVector2Array([e.position]))
			ground.append([])
		elif drawing:
			add(e.position)
			finish()
		else: return
	elif drawing:
		if not e.button_mask&MOUSE_BUTTON_MASK_LEFT: finish()      # the release never came
		else: add(e.position)
	else: return
	queue_redraw()
	get_viewport().set_input_as_handled()

func add(p:Vector2):
	var s:PackedVector2Array=strokes[-1]
	if s[-1].distance_to(p)>=STEP:
		s.append(p)
		strokes[-1]=s
func finish():
	drawing=false
	ground[-1]=Array(strokes[-1]).map(func(p): return mark.ground_at(p))

func _draw():
	if frame: draw_texture_rect(frame,Rect2(Vector2.ZERO,size),false)
	var w:=thick()
	for s in strokes:
		var line:=smooth(s)
		if line.size()>1: draw_polyline(line,RED,w,true)
		draw_circle(line[0],w*.5,RED,true,-1.,true)
		draw_circle(line[-1],w*.5,RED,true,-1.,true)
		# round the joints: a thick polyline shows gaps where it turns sharply
		for i in range(1,line.size()-1): draw_circle(line[i],w*.5,RED,true,-1.,true)

# The hand shakes: points averaged with their neighbours, then a curve through them. The ends stay where they were.
static func smooth(raw:PackedVector2Array)->PackedVector2Array:
	if raw.size()<3: return raw
	var p:=raw.duplicate()
	for pass_ in 2:
		var q:=p.duplicate()
		for i in range(1,p.size()-1): q[i]=(p[i-1]+p[i]*2.+p[i+1])*.25
		p=q
	var out:=PackedVector2Array()
	for i in p.size()-1:
		var a:=p[maxi(0,i-1)]
		var b:=p[i]
		var c:=p[i+1]
		var d:=p[mini(p.size()-1,i+2)]
		var parts:=clampi(int(b.distance_to(c)/4.),1,12)
		for n in parts: out.append(b.cubic_interpolate(c,a,d,float(n)/parts))
	out.append(p[-1])
	return out

# The strokes laid into a picture, soft at the edges. Reckoned by hand: the same with a picture and without one.
func paint_into(img:Image):
	if img==null: return
	if img.get_format()!=Image.FORMAT_RGBA8: img.convert(Image.FORMAT_RGBA8)
	var k:=Vector2(img.get_size())/get_viewport_rect().size
	var r:=thick()*.5*k.x
	for s in strokes:
		var line:=smooth(s)
		var cover:={}          # pixel -> how much of it the line covers: joints are not laid twice
		for i in maxi(1,line.size()-1):
			var a:=line[i]*k
			var b:=line[mini(i+1,line.size()-1)]*k
			var from:=Vector2i((a.min(b)-Vector2.ONE*(r+1.)).floor()).max(Vector2i.ZERO)
			var to:=Vector2i((a.max(b)+Vector2.ONE*(r+1.)).ceil()).min(img.get_size()-Vector2i.ONE)
			for y in range(from.y,to.y+1):
				for x in range(from.x,to.x+1):
					var at:=Vector2(x+.5,y+.5)
					var c:=r+.5-at.distance_to(Geometry2D.get_closest_point_to_segment(at,a,b))
					if c>0.:
						var key:=Vector2i(x,y)
						if c>cover.get(key,0.): cover[key]=minf(c,1.)
		for key in cover: img.set_pixelv(key,img.get_pixelv(key).lerp(Color(RED,1.),cover[key]))

# ---------- what was pointed out ----------
static func length(s:PackedVector2Array)->float:
	var n:=0.
	for i in s.size()-1: n+=s[i].distance_to(s[i+1])
	return n
static func bounds(s:PackedVector2Array)->Rect2:
	var r:=Rect2(s[0],Vector2.ZERO)
	for p in s: r=r.expand(p)
	return r
# A ring drawn by hand: its ends meet, or its tail crosses its beginning.
static func closed(s:PackedVector2Array)->bool:
	if s.size()<6: return false
	var long_:=length(s)
	var box:=bounds(s)
	if long_<60. or minf(box.size.x,box.size.y)<18.: return false
	if s[0].distance_to(s[-1])<maxf(28.,long_*.15): return true
	var part:=maxi(2,s.size()/4)
	for i in part:
		for j in range(s.size()-1-part,s.size()-1):
			if j>i+1 and Geometry2D.segment_intersects_segment(s[i],s[i+1],s[j],s[j+1])!=null: return true
	return false
static func to_rect(p:Vector2,r:Rect2)->float: return p.distance_to(p.clamp(r.position,r.end))
static func line_to_rect(s:PackedVector2Array,r:Rect2)->float:
	var best:=INF
	for i in s.size():
		best=minf(best,to_rect(s[i],r))
		if i+1<s.size():
			var c:=Geometry2D.get_closest_point_to_segment(r.get_center(),s[i],s[i+1])
			best=minf(best,to_rect(c,r))
	return best

# things: [{words, base, mid, rect}] as they stood at the key. Lines of text for the mark.
func told(things:Array)->PackedStringArray:
	var out:=PackedStringArray()
	picked=[]
	var k:=get_viewport_rect().size.y/1080.
	for n in strokes.size():
		var s:=smooth(strokes[n])
		var head:="штрих %d: "%(n+1)
		if closed(s):
			var inside:=things.filter(func(t): return Geometry2D.is_point_in_polygon(t.base,s) or Geometry2D.is_point_in_polygon(t.mid,s))
			out.append(head+"замкнут, внутри обведённого: "+("ничего из машин и домов" if inside.is_empty() else str(inside.size())))
			for t in inside: out.append("  внутри: "+t.words)
			for t in inside: pick_(t)
			# a ring on the roof of a big house holds none of its marks: the thing under the ring is named, as that
			var box:=bounds(s)
			for t in things:
				if not t in inside and t.rect.has_point(box.get_center()):
					out.append("  обведено место на (не внутри целиком): "+t.words)
					pick_(t)
		else:
			out.append(head+"не замкнут (стрелка или черта). Это «рядом» с линией, а не «внутри»")
			var said:=[]
			for end in [["начала",s[0]],["конца",s[-1]]]:
				var near:=things.filter(func(t): return to_rect(end[1],t.rect)<=ENDS*k)
				near.sort_custom(func(a,b): return to_rect(end[1],a.rect)<to_rect(end[1],b.rect) if to_rect(end[1],a.rect)!=to_rect(end[1],b.rect) else end[1].distance_to(a.mid)<end[1].distance_to(b.mid))
				for t in near.slice(0,4):
					out.append("  рядом, у %s: %s"%[end[0],t.words])
					said.append(t)
					pick_(t)
			var along:=things.filter(func(t): return not t in said and line_to_rect(s,t.rect)<=NEAR*k)
			for t in along.slice(0,8): out.append("  рядом, вдоль линии: "+t.words)
			for t in along.slice(0,8): pick_(t)
			if said.is_empty() and along.is_empty(): out.append("  рядом ни машин, ни домов")
		out.append("  на земле: "+places(ground[n] if n<ground.size() else []))
	return out
func pick_(t:Dictionary):
	if t.has("id") and not t.id in picked: picked.append(t.id)
static func places(list:Array)->String:
	var good:=list.filter(func(g): return g!=null)
	if good.is_empty(): return "мимо земли"
	var every:=maxi(1,ceili(good.size()/16.))
	var out:=PackedStringArray()
	for i in range(0,good.size(),every): out.append("(%.1f, %.1f)"%[good[i].x,good[i].y])
	if (good.size()-1)%every: out.append("(%.1f, %.1f)"%[good[-1].x,good[-1].y])
	return " ".join(out)
