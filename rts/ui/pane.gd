extends Control
const Journal=preload("res://rts/journal.gd")
# One plate of the interface. Everything is given in units of a 1920x1080 screen and drawn at the real pixel size.
# paint() draws and declares zones (what can be pointed at and pressed) in one go; a redraw happens only when data changed.
const Look=preload("res://rts/ui/skin.gd")
const Glass=preload("res://rts/ui/glass.gd")
const Forms=preload("res://rts/ui/forms.gd")
const UiSound=preload("res://rts/sound/ui_sound.gd")
const PLATE=18.                        # radii: a plate, a card on it, a key on it, a chip
const CARD=13.
const KEY=10.
const CHIP_=8.
const RISE=.2                        # seconds a plate takes to come up
var hud                               # shared state: k, labels, tip(), passing()
var data=null                         # what is drawn; set through feed()
var units=Vector2(100,100)            # size in design units
var outline=PackedVector2Array()      # its shape, also the shape that takes the mouse
var zones=[]                          # {rect,id,title,key,reason,off,act}
var hot=""
var held=""
var held_mark=""          # what the zone held stood for, where its id says only its place
var texts=[]                          # [rect, string] of the last drawing, for the checks
var rises=Vector2(0,14)               # where the plate comes from when it appears
var backs=[]
var used=0
var home=Vector2.ZERO                 # its place, position differs from it only while it comes up
# ---------- motion: values that glide to a new goal while the plate is drawn anew ----------
var now=0.
var glides={}                         # id -> [from, goal, since, seconds]
var sparks={}                         # id -> since
var restless=false
var born=-9.

func moving()->bool: return hud.motion
func soft(id:String,goal:float,seconds:=.15)->float:
	if not moving() or not glides.has(id):
		glides[id]=[goal,goal,-9.,seconds]
		return goal
	var g=glides[id]
	var p=clampf((now-g[2])/g[3],0.,1.)
	var at=lerpf(g[0],g[1],1.-pow(1.-p,3.))
	if g[1]!=goal:
		glides[id]=[at,goal,now,seconds]
		restless=true
		return at
	if p<1.: restless=true
	return at
# Something happened: 1 at once, 0 after "seconds".
func spark(id:String):
	sparks[id]=now
	queue_redraw()
func glow(id:String,seconds:=.5)->float:
	if not moving() or not sparks.has(id): return 0.
	var p=(now-sparks[id])/seconds
	if p>=1.:
		sparks.erase(id)
		return 0.
	restless=true
	return pow(1.-p,2.)
func settle():
	now+=60.
	place()

func _process(dt):
	now+=dt
	if born>-9.: place()
	if restless:
		restless=false
		queue_redraw()
func appear():
	born=now
	glides.clear()
	place()
func place():
	var p=clampf((now-born)/RISE,0.,1.) if moving() else 1.
	var e=1.-pow(1.-p,3.)
	position=(home+rises*k()*(1.-e)).round()
	modulate.a=e
	if p>=1.: born=-9.

func _ready():
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter=Control.MOUSE_FILTER_STOP
	focus_mode=Control.FOCUS_NONE
	mouse_exited.connect(func(): point(""))

func k()->float: return hud.k

func feed(value):
	if value==data and typeof(value)==typeof(data): return
	var was=face_of() if visible and data!=null else null
	data=value
	visible=shown()
	if visible:
		measure()
		if was==null or was!=face_of(): appear()
	queue_redraw()

# Another face means another plate: it comes up anew.
func face_of(): return ""
func shown()->bool: return data!=null
func measure(): pass                  # sets units and outline from data
func paint(): pass

# Puts the plate on the screen: anchor 0..1 of the screen, then an offset in design units.
func put(at:Vector2):
	var there=(at*k()).round()
	var wide=(units*k()).ceil()
	if there!=home or wide!=size: queue_redraw()      
	home=there
	size=wide
	place()

func _draw():
	zones.clear()
	texts.clear()
	used=0
	paint()
	for i in range(used,backs.size()): backs[i].visible=false
	if hot and not zones.any(func(z): return z.id==hot): point("")

func _has_point(p:Vector2)->bool:
	return not hud.passing() and Geometry2D.is_point_in_polygon(p/k(),outline)

# ---------- mouse ----------
func zone_at(p:Vector2):
	for i in range(zones.size()-1,-1,-1): if zones[i].rect.has_point(p/k()): return zones[i]
	return null
func zone_of(id:String):
	for z in zones: if z.id==id: return z
	return null

func point(id:String):
	if id==hot: return
	hot=id
	var z=zone_of(id) if id else null
	if z and not z.off: UiSound.play("ui_hover")
	hud.tip(self,z)
	queue_redraw()

func _gui_input(e):
	if e is InputEventMouseMotion:
		var z=zone_at(e.position)
		point(z.id if z else "")
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		var z=zone_at(e.position)
		if e.pressed:
			held=z.id if z else ""
			held_mark=z.get("mark","") if z else ""
		else:
			var same=z!=null and held==z.id and held_mark==z.get("mark","")
			held=""
			if same: press(z,e)
		queue_redraw()
	accept_event()

func press(z,e):
	Journal.note("кнопка",z.id+(" выключена: "+str(z.reason) if z.off else ""))
	UiSound.play("ui_refuse" if z.off else "ui_press")
	if z.off: hud.refuse(z.reason)
	elif z.act.is_valid():
		if z.id.begins_with("cmd:"): spark("sent:"+z.id.trim_prefix("cmd:"))
		z.act.call(e)

func zone(rect:Rect2,id:String,title:="",key:="",act:=Callable(),off:=false,reason:="",more:=""):
	zones.append({"rect":rect,"id":id,"title":title,"key":key,"act":act,"off":off,"reason":reason,"more":more})

# ---------- drawing, design units ----------
static func rounded(r:Rect2,radius:float)->PackedVector2Array: return Forms.rounded(r,radius)
func plain(): outline=rounded(Rect2(Vector2.ZERO,units),PLATE)
func scaled(points:PackedVector2Array)->PackedVector2Array: return Transform2D.IDENTITY.scaled(Vector2.ONE*k())*points
func big(r:Rect2)->Rect2: return Rect2(r.position*k(),r.size*k())
func shape(points:PackedVector2Array,c:Color): draw_colored_polygon(scaled(points),c)
# A sheet of glass behind everything that this plate draws.
func backing()->Control:
	if used==backs.size():
		backs.append(Glass.new())
		add_child(backs[-1])
		move_child(backs[-1],used)
	used+=1
	return backs[used-1]
func slab(r:Rect2,radius:=PLATE,c:=Color.TRANSPARENT,deep:=0.,glow_:=0.):
	backing().lay(big(r),Vector4.ONE*radius*k(),k(),c if c.a>0. else accent(),deep,glow_)
func accent()->Color: return Look.own()
func plate(deep:=0.,glow_:=0.,radius:=PLATE): slab(Rect2(Vector2.ZERO,units),radius,Color.TRANSPARENT,deep,glow_)
# A rounded sheet with a gradient from top to bottom, its rim, the light around it.
func sheet(r:Rect2,radius:float,top:Color,bottom:=Color(0,0,0,-1.)): Forms.sheet(get_canvas_item(),big(r),radius*k(),top,bottom if bottom.a>=0. else top)
func rim(r:Rect2,radius:float,top:Color,bottom:=Color(0,0,0,-1.),w:=1.2): Forms.rim(get_canvas_item(),big(r),radius*k(),top,bottom if bottom.a>=0. else top,maxf(1.,w*k()))
func halo(r:Rect2,radius:float,c:Color,far:=10.): Forms.halo(get_canvas_item(),big(r),radius*k(),c,far*k())
# Colour from the upper edge to the lower one, any shape.
func fade(points:PackedVector2Array,top:Color,bottom:Color):
	var p=scaled(points)
	var a=INF
	var b=-INF
	for q in p:
		a=minf(a,q.y)
		b=maxf(b,q.y)
	var list=PackedColorArray()
	for q in p: list.append(top.lerp(bottom,(q.y-a)/maxf(1.,b-a)))
	draw_polygon(p,list)
func well(r:Rect2,radius:float,dark:=.22):
	sheet(r,radius,Color(0,.02,.03,dark*1.25),Color(0,.02,.03,dark*.8))
	rim(r,radius,Color(0,0,0,dark*.8),Color(1,1,1,.07))
# A key of the interface in every state it can have. Returns where it stands now: it sinks under the mouse.
# off: cannot be pressed; on: chosen; c: the colour of the chosen one
func button_face(r:Rect2,radius:float,id:String,on:bool,off:bool,c:=Color.TRANSPARENT,strong:=1.)->Rect2:
	if c.a<=0.: c=Look.own()
	var push=soft(id+"down",1. if held==id and not off else 0.,.08)
	var over=soft(id+"over",1. if hot==id else 0.,.14)
	var chosen=soft(id+"on",1. if on else 0.,.2)*strong
	r.position.y+=push*2.
	if off:
		sheet(r,radius,Color(0,.02,.03,.20))
		if over>0.: rim(r,radius,Color(Look.ENERGY,.55*over))
	else:
		if over>0. and chosen<.5: halo(r,radius,Color(1,1,1,.10*over),7.)
		sheet(r,radius,Color(.90,.97,1.,(.105+.115*over)*(1.-.6*push)),Color(.90,.97,1.,(.04+.07*over)*(1.-.6*push)))
		rim(r,radius,Color(.93,.99,1.,.26+.36*over),Color(.93,.99,1.,.08+.16*over))
	if chosen>0.:
		var light=c.lightened(.25)
		halo(r,radius,Color(c,.34*chosen),11.)
		sheet(r,radius,Color(c.darkened(.38),.62*chosen),Color(c.darkened(.52),.74*chosen))
		rim(r,radius,Color(light,.95*chosen),Color(light,.55*chosen),1.5)
		var foot=Rect2(r.position.x+radius,r.end.y-4.,r.size.x-radius*2.,3.)
		if foot.size.x>6. and strong==1.:
			halo(foot,1.5,Color(light,.45*chosen),5.)
			sheet(foot,1.5,Color(light.lightened(.35),chosen))
	return r
# The one main button of a plate or a page: filled with the colour of the side.
func main_face(r:Rect2,radius:float,id:String)->Rect2:
	var push=soft(id+"down",1. if held==id else 0.,.08)
	var over=soft(id+"over",1. if hot==id else 0.,.14)
	r.position.y+=push*2.
	var c=Look.own().lerp(Color.WHITE,over*.22).darkened(push*.16)
	halo(r,radius,Color(c,.30+.22*over),14.)
	sheet(r,radius,c.lightened(.26),c.darkened(.13))
	rim(r,radius,Color(1,1,1,.75),Color(1,1,1,.12))
	return r
func rect(r:Rect2,c:Color): draw_rect(Rect2(r.position*k(),r.size*k()),c)
func edge(points:PackedVector2Array,c:Color,w:=1.5):
	var p=scaled(points)
	p.append(p[0])
	draw_polyline(p,c,maxf(1.,w*k()),true)
func line(a:Vector2,b:Vector2,c:Color,w:=1.): draw_line(a*k(),b*k(),c,maxf(1.,w*k()))
# A thin upright line between two cells that fades out at both ends.
func split(x:float,a:float,b:float):
	var w=maxf(1.,k())/k()
	fade(PackedVector2Array([Vector2(x,a),Vector2(x+w,a),Vector2(x+w,(a+b)*.5),Vector2(x,(a+b)*.5)]),Color(Look.LINE,0.),Look.LINE)
	fade(PackedVector2Array([Vector2(x,(a+b)*.5),Vector2(x+w,(a+b)*.5),Vector2(x+w,b),Vector2(x,b)]),Look.LINE,Color(Look.LINE,0.))

func bar(x:float,y:float,w:float,part:float,c:Color,h:=4.):
	var r=Rect2(x,y,w,h)
	sheet(r,h*.5,Color(0,.02,.03,.50),Color(0,.02,.03,.36))
	part=clampf(part,0.,1.)
	if part<=0.: return
	r.size.x=maxf(h,w*part)
	if h>=5.: halo(r,h*.5,Color(c,.30),4.)
	sheet(r,h*.5,c.lightened(.34),c.darkened(.06))

# Picture centred at a point.
func icon(name:String,centre:Vector2,wide:float,c:=Look.TXT):
	var px=maxi(1,roundi(wide*k()))
	var t=Look.icon(name,px)
	draw_texture(t,(centre*k()-t.get_size()*.5).round(),c)
# Drawn icon of a command where there is one, the line icon otherwise. light: brighter under the mouse; shut: gone pale as a whole.
func command(name:String,centre:Vector2,wide:float,light:=0.,shut:=false,c:=Look.TXT):
	var t=Look.drawn(name,maxi(1,roundi(wide*k())))
	if t==null:
		icon(name,centre,wide*.62,Look.OFF if shut else c)
		return
	var b=1.+.22*light
	draw_texture(t,(centre*k()-t.get_size()*.5).round(),Color(.72,.76,.78,.38) if shut else Color(b,b,b))
# How much of something is done, round a picture or a number.
func ring(c:Vector2,r:float,part:float,hue:=Color.TRANSPARENT,w:=6.):
	if hue.a<=0.: hue=Look.own().lightened(.18)
	draw_arc(c*k(),r*k(),0,TAU,72,Color(0,.02,.03,.45),(w+1.)*k(),true)
	if part<=0.: return
	var to=-PI*.5+TAU*minf(1.,part)
	draw_arc(c*k(),r*k(),-PI*.5,to,72,Color(hue,.22),w*2.3*k(),true)
	draw_arc(c*k(),r*k(),-PI*.5,to,72,hue,w*k(),true)
	if part<1.:
		for a in [-PI*.5,to]: draw_circle((c+Vector2.from_angle(a)*r)*k(),w*.5*k(),hue,true,-1.,true)
# Words laid out in no more than "most" lines.
func laid(text:String,w:float,size_:float,most:int)->Array:
	var lines=[""]
	for word in text.split(" "):
		if lines[-1]!="" and width(lines[-1]+" "+word,size_,500)>w and lines.size()<most: lines.append(word)
		else: lines[-1]=(lines[-1]+" "+word).strip_edges()
	return lines
# Coloured picture of a resource.
func art(name:String,centre:Vector2,wide:float,c:=Color.WHITE):
	var t=Look.art(name,maxi(1,roundi(wide*k())))
	draw_texture(t,(centre*k()-t.get_size()*.5).round(),c)
# Picture of a model fitted into a place; an icon when there is no such picture.
func photo(name:String,r:Rect2,team:=-1,tone:=Color.WHITE)->bool:
	if Tank.Edition.friend() and (name.begins_with("hull_") or name.begins_with("gun_")) and not Tank.Edition.part(name.get_slice("_",1)):
		if r.size.x>=88 and r.size.y>=38:
			say("появится",r.get_center().x,r.get_center().y-8,11,Look.DIM,600,.5,r.size.x)
			say("в обновлениях",r.get_center().x,r.get_center().y+8,11,Look.DIM,600,.5,r.size.x)
		else: icon("lock",r.get_center(),minf(20.,r.size.y))
		return true
	var from=Look.picture(name,team if team>=0 else Look.me)
	if from==null: return false
	var s=minf(r.size.x/from.size.x,r.size.y/from.size.y)
	s=minf(s,r.size.y*1.75/from.size.y)
	var size_=from.size*s
	draw_texture_rect_region(Look.atlas,Rect2(((r.get_center()-size_*.5)*k()).round(),size_*k()),from,tone)
	return true
func picture(t:Texture2D,r:Rect2,c:=Color.WHITE):
	if t: draw_texture_rect(t,Rect2(r.position*k(),r.size*k()),false,c)

# A picture with round corners.
func picture_round(t:Texture2D,r:Rect2,radius:float,c:=Color.WHITE):
	var b=big(r)
	var p=Forms.rounded(b,radius*k())
	var uv=PackedVector2Array()
	for q in p: uv.append((q-b.position)/b.size)
	draw_colored_polygon(p,c,uv,t)
	rim(r,radius,Color(1,1,1,.45),Color(1,1,1,.12))

const SMALLEST=9
var least=Look.MIN_PX                 # the words under Alt may be a pixel smaller on a small screen
func px(size_:float)->int: return maxi(least,roundi(size_*k()))
func width(s:String,size_:=15.,weight:=500)->float:
	return Look.font(weight).get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px(size_)).x/k()

# Light words lie on a soft shadow: they stay readable whatever passes under the glass.
func under(f:Font,at:Vector2,s:String,p:int,c:Color):
	if c.get_luminance()>.35: draw_string(f,at+Vector2(0,maxf(1.,k())),s,HORIZONTAL_ALIGNMENT_LEFT,-1,p,Color(0,.03,.04,.5*c.a))
# The name of a key. Long English names are drawn as the signs that are printed on the keys themselves.
const SIGNS={"Enter":"key_enter","Backspace":"key_back","Shift":"key_shift"}
func key_width(s:String,size_:=12.,weight:=700)->float: return size_*1.35 if SIGNS.has(s) else width(s,size_,weight)
func key_name(s:String,x:float,y:float,size_:=12.,c:=Look.TXT,weight:=700,side:=0.):
	if not SIGNS.has(s): say(s,x,y,size_,c,weight,side)
	else: icon(SIGNS[s],Vector2(x+key_width(s,size_)*(.5-side),y),size_*1.35,c)
# Text by its middle height. side: 0 from x to the right, 1 up to x, .5 around x. Returns the width.
func say(s:String,x:float,y:float,size_:=15.,c:=Look.TXT,weight:=500,side:=0.,most:=0.)->float:
	if s=="": return 0.
	var f=Look.font(weight)
	var p=px(size_)
	var w=width(s,size_,weight)
	# too long for its place: a little smaller first, cut only when even that does not help
	while most>0. and w>most and p>SMALLEST:
		p-=1
		w=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,p).x/k()
	if most>0. and w>most:
		var long_=func(t): return f.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,p).x/k()
		while s.length()>1 and long_.call(s+"…")>most: s=s.left(-1)
		s=s.strip_edges()+"…"
		w=long_.call(s)
	var at=Vector2(x-w*side,y)
	var there=Vector2(roundf(at.x*k()),roundf(y*k()+p*.36))
	under(f,there,s,p,c)
	draw_string(f,there,s,HORIZONTAL_ALIGNMENT_LEFT,-1,p,c)
	texts.append([Rect2(at.x,y-p*.42/k(),w,p*.84/k()),s,c])
	return w

# Whether say() gets it into this room without cutting it.
func whole(s:String,weight:int,most:float)->bool: return Look.font(weight).get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,SMALLEST).x/k()<=most

# A number whose digits all take the same room: nothing around it moves when it changes.
func digit(size_:float,weight:int)->float:
	var w=0.
	for i in 10: w=maxf(w,width(str(i),size_,weight))
	w*=.93                        # the widest digit has air on both sides
	return w
func num(s:String,x:float,y:float,size_:=20.,c:=Look.TXT,weight:=600,side:=0.)->float:
	var f=Look.font(weight)
	var p=px(size_)
	var d=digit(size_,weight)
	var w=0.
	for ch in s: w+=d if ch.is_valid_int() else width(ch,size_,weight)
	var at=x-w*side
	texts.append([Rect2(at,y-p*.42/k(),w,p*.84/k()),s,c])
	for ch in s:
		var step=d if ch.is_valid_int() else width(ch,size_,weight)
		var own=width(ch,size_,weight)
		var there=Vector2((at+(step-own)*.5)*k(),roundf(y*k()+p*.36))
		under(f,there,ch,p,c)
		draw_string(f,there,ch,HORIZONTAL_ALIGNMENT_LEFT,-1,p,c)
		at+=step
	return w

# Coloured icon and a number, one after another. Returns the width.
static func exact_amount(v)->String:
	return str(v).trim_suffix(".0").replace(".",",")
func cost(x:float,y:float,minerals,energy,c:=Look.TXT,plain:=false,elements=0)->float:
	var from=x
	for q in [["mineral",minerals],["element",elements],["energy",energy]]:
		if not q[1]: continue
		if plain: icon(q[0],Vector2(x+8,y),16,c)
		else: art(q[0],Vector2(x+9,y),20)
		x+=19 if plain else 23
		x+=num(exact_amount(q[1]) if hud!=null and hud.state.get("paid_mods",false) and q[0]!="energy" else str(int(q[1])),x,y,15,c,600)+10
	return x-from-10.

# ---------- the button, all its states ----------
# b: {id,key,label,icon,enabled,reason,selected,lack,tier,progress,accent,price,count}
const SHOTS=["builder","harvester","separator","powerplant","factory","hq","hq2","hq3","laboratory","turret","radar","outpost","workshop","market","reactor","shield"]
func tile(r:Rect2,b:Dictionary,wide:=26.):
	var id="cmd:"+b.id
	var on:bool=b.get("selected",false)
	var off:bool=not b.get("enabled",true)
	var tier:int=b.get("tier",0)
	var call_:bool=b.get("accent",false)
	r=button_face(r,KEY,id,on or call_,off)
	var c=Look.OFF if off else Look.TXT
	var flash=glow("sent:"+b.id,.32)
	if flash>0.: halo(r.grow(3.*(1.-flash)),KEY,Color(Look.own(),flash),12.)
	var words:bool=hud.labels
	var price=int(b.get("price",0))
	var middle=r.get_center()+Vector2(0,-1. if words else (1. if price else 4.))
	var shot:bool=b.icon in SHOTS or b.icon.begins_with("hull_") or b.icon.begins_with("gun_")
	var size_=wide*(1.36 if words else (1.5 if price else 1.68))
	var place_=r.get_center()+(Vector2(2,-5) if words else (Vector2(1,-2) if price else Vector2(2,3)))
	# the cross stands off its long key
	if b.icon=="cancel":
		size_*=.8
		place_+=Vector2(3,4) if not words else Vector2(4,1)
	if tier: command("lock",place_,wide*1.3,0.,true)
	elif not shot or not photo(b.icon,Rect2(middle-Vector2(24,18)+Vector2(2,-3 if price else 3),Vector2(48,36)),-1,Color(1,1,1,.45) if off else Color.WHITE): command(b.icon,place_,size_,soft(id+"over",1. if hot==id else 0.,.14),off)
	say("T%d"%tier if tier else str(b.get("key","")),r.position.x+7,r.position.y+11,12,c,700)
	var part:float=b.get("done",0.)
	if part>0.: bar(r.position.x+5,r.end.y-7,r.size.x-10,part,Look.ENERGY,5)
	var free=int(b.get("count",0))
	if free:
		var dot=Rect2(r.end.x-21,r.position.y+4,17,17)
		sheet(dot,8.5,Look.ENERGY.lightened(.2),Look.ENERGY.darkened(.1))
		say(str(free),dot.get_center().x,dot.get_center().y,12,Color("2a1c02"),800,.5)
	if words:
		least=10
		# a word that no size makes fit is not drawn at all: the picture is there and the hint has it whole
		if whole(b.get("short",b.label),500 if k()<=.8 else 600,r.size.x+4): say(b.get("short",b.label),r.get_center().x,r.end.y-8,12,c,600 if k()>.8 else 500,.5,r.size.x+4)
		least=Look.MIN_PX
	elif price:
		var lack:bool=b.get("lack",false)
		var w=width(str(price),13,800)
		say(str(price),r.end.x-7,r.end.y-10,13,Look.ENERGY if lack else c,800,1.)
		art("mineral",Vector2(r.end.x-7-w-8,r.end.y-10),14,Color(1,1,1,.6 if off and not lack else 1.))
	# under the trial rules a thing may cost elements too, or elements alone: the tile says it above the minerals
	var green:float=b.get("elements",0.)
	if not words and green>0. and hud.state.get("paid_mods",false):
		var text:=exact_amount(green)
		var y:=r.end.y-(25. if price else 10.)
		say(text,r.end.x-7,y,13,Look.ENERGY if b.get("lack",false) else c,800,1.)
		art("element",Vector2(r.end.x-7-width(text,13,800)-8,y),14,Color(1,1,1,.6 if off else 1.))
	zone(r,id,b.label,b.get("key",""),func(e): hud.send(b.id,e.shift_pressed),off,b.get("reason",""),b.get("hint",""))
	zones[-1].cost=b.get("cost",{})
	zones[-1].about=b.get("about","")
