extends CanvasLayer
# What the bots of the tournament think, on the screen (brief 423): a card for each at the left edge, large and short, and
# its emblem and name over its headquarters. It only draws. The match and the screen of a replay tell it what to draw:
#   cards()  [{team,title,sub,colour,emblem,think:Dictionary,changed:String,fresh:bool,trouble:String,note:String}]
#   plates() [{at:Vector3,title,sub,colour,emblem}]
#   shown()  whether to be on the screen at all
var cards:Callable
var plates:Callable
var shown:Callable
var camera:Callable
var toggle:Callable            # switches the cards on and off by a key of their own at the same edge; none: somebody else has it
var top:Callable               # where the cards begin, in units of a screen 1080 high; none: under the plates of the match
var face:=Face.new()

class Face extends Control:
	const Look=preload("res://rts/ui/skin.gd")
	const Glass=preload("res://rts/ui/glass.gd")
	const WIDE=390.
	const KEY_="key"
	var owner_
	var folded={}
	var heads={}            # team -> the header of its card: the only place that takes the mouse
	var drawn=0
	var panes={}            # key -> the glass under a card or a sign, the same sheet as the other plates of the game
	func sheet(key:String,r:Rect2,radius:float,colour:Color,s:float,deep:float,glow:=0.):
		if key not in panes:
			panes[key]=Glass.new()
			add_child(panes[key])
		panes[key].lay(r,Vector4.ONE*radius*s,s,colour,deep,glow)
	func stripe(r:Rect2,colour:Color):
		var box=StyleBoxFlat.new()
		box.bg_color=colour
		box.set_corner_radius_all(ceili(r.size.x*.5))
		draw_style_box(box,r)
	func _init():
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter=Control.MOUSE_FILTER_STOP
		texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func k()->float:
		var s=get_viewport_rect().size
		return minf(s.y/1080.,s.x/1500.)
	func _has_point(p:Vector2)->bool: return heads.values().any(func(r): return r.has_point(p))
	func _gui_input(e):
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			if heads.has(KEY_) and heads[KEY_].has_point(e.position): owner_.toggle.call()
			else: for team in heads: if heads[team].has_point(e.position): folded[team]=not folded.get(team,false)
			accept_event()
			queue_redraw()
	# words cut into lines no wider than "wide", the last one with dots when it does not fit
	func lines(words:String,wide:float,px:int,weight:int,most:int)->Array:
		var f=Look.font(weight)
		var out=[]
		var line=""
		var cut=false
		for word in words.replace("\n"," ").split(" ",false):
			var next=word if line=="" else line+" "+word
			if line!="" and f.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>wide:
				out.append(line)
				line=word
				if out.size()==most:
					cut=true
					break
			else: line=next
		if not cut and line!="": out.append(line)
		elif cut: out[-1]+=" …"
		for i in out.size():
			if f.get_string_size(out[i],HORIZONTAL_ALIGNMENT_LEFT,-1,px).x<=wide: continue
			while out[i].length()>2 and f.get_string_size(out[i]+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>wide: out[i]=out[i].left(-1)
			out[i]+="…"
		return out
	func write(words:String,x:float,y:float,px:int,weight:int,colour:Color): draw_string(Look.font(weight),Vector2(x,y),words,HORIZONTAL_ALIGNMENT_LEFT,-1,px,colour)
	# a bot names machines and houses the way the files do: on the card they have their names of the game
	const Names=preload("res://rts/names.gd")
	static var ids:RegEx
	static var said={}
	static func plain(words:String)->String:
		if said.has(words): return said[words]
		if ids==null:
			ids=RegEx.new()
			ids.compile("[A-Za-z][A-Za-z_]+")
		var out=""
		var from=0
		for m in ids.search_all(words):
			var id=m.get_string().to_lower()
			var name_=""
			for list in [Names.HULLS,Names.GUNS,Names.WORKERS,Names.BUILDINGS,{"elements":"элементы","minerals":"минералы","tank":"танк"}]:
				if list.has(id):
					name_=list[id]
					break
			if name_=="": continue
			out+=words.substr(from,m.get_start()-from)+name_
			from=m.get_end()
		if said.size()>400: said.clear()
		said[words]=out+words.substr(from)
		return said[words]
	# a bot may begin its own words with "передумал": the card has said it already
	func bare(words:String)->String:
		var w=words.strip_edges()
		return w.substr(9).lstrip(" :,.-–—") if w.to_lower().begins_with("передумал") and w.length()>11 else w
	# [[words, px, weight, colour, indent, space above]]
	func rows(q:Dictionary,s:float)->Array:
		var out=[]
		var add=func(words:String,px:int,weight:int,colour:Color,most:int,gap:=0.,indent:=0.):
			var size_=maxi(11,roundi(px*s))
			var first=true
			for line in lines(plain(words),(WIDE-36.-indent)*s,size_,weight,most):
				out.append([line,size_,weight,colour,indent*s,gap*s if first else 0.])
				first=false
		if q.trouble!="": add.call(q.trouble,16,800,Color("ff8a6a"),3,4.)
		if q.note!="": add.call(q.note,14,700,Look.ENERGY,2,4.)
		var t:Dictionary=q.think
		if q.fresh and q.changed!="": add.call("ПЕРЕДУМАЛ: "+bare(q.changed),17,800,Color("ffd25a"),3,6.)
		if t.is_empty():
			if q.trouble=="": add.call("Пока молчит",15,600,Look.DIM,1,4.)
			return out
		add.call(str(t.get("goal","")),20,800,Look.TXT,2,6.)
		add.call(str(t.get("why","")),15,500,Look.DIM,3,2.)
		var plans:Array=t.get("plans",[]) if t.get("plans",[]) is Array else []
		var chosen:=str(t.get("chosen",""))
		if plans:
			add.call("СРАВНИЛ ПЛАНЫ",12,800,Look.DIM,1,8.)
			# the chosen one is never cut off by the limit of three
			var order:Array=plans.filter(func(p): return str(p.get("plan",""))==chosen)+plans.filter(func(p): return str(p.get("plan",""))!=chosen)
			for p in order.slice(0,3):
				var mine:=str(p.get("plan",""))==chosen
				var words:=("▶ " if mine else "·  ")+str(p.get("plan",""))
				if str(p.get("expect",""))!="": words+=": "+str(p.expect)
				add.call(words,14,800 if mine else 500,Color("9df28a") if mine else Look.TXT,4 if mine else 2,2.)
			if plans.size()>3: add.call("и ещё %d, все в журнале партии"%(plans.size()-3),12,500,Look.DIM,1,2.)
		elif chosen!="": add.call("Выбрал: "+chosen,15,700,Color("9df28a"),2,4.)
		return out
	func _draw():
		heads.clear()
		drawn=0
		for key in panes: panes[key].visible=false
		if owner_.plates.is_valid(): draw_plates(k())
		if not owner_.cards.is_valid(): return
		var list:Array=owner_.cards.call()
		var screen=get_viewport_rect().size
		var s=k()
		var top=(owner_.top.call() if owner_.top.is_valid() else 124.)*s
		if owner_.toggle.is_valid():
			var px:=maxi(11,roundi(15*s))
			var words:="Скрыть мысли" if list else "Мысли ботов"
			var r:=Rect2(12.*s,top,Look.font(700).get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+28.*s,32.*s)
			heads[KEY_]=r
			sheet(KEY_,r,12.,Look.own(),s,.75)
			write(words,r.position.x+14.*s,r.get_center().y+px*.35,px,700,Look.TXT)
			top+=40.*s
		if list.is_empty(): return
		# the alerts of the match and the minimap keep the bottom of this edge
		var room=(screen.y-top-300.*s)/list.size()
		var y=top
		for q in list:
			var team:int=q.team
			var closed:bool=folded.get(team,false)
			var body=[] if closed else rows(q,s)
			var head=50.*s
			var tall=head
			var fit=[]
			for r in body:
				var h=r[5]+r[1]*1.3
				if tall+h>room-16.*s: break
				tall+=h
				fit.append(r)
			if fit: tall+=10.*s
			var box=Rect2(12.*s,y,WIDE*s,tall)
			sheet("card%d"%team,box,18.,q.colour,s,.75)
			stripe(Rect2(box.position+Vector2(8.,12.)*s,Vector2(4.*s,tall-24.*s)),q.colour)
			heads[team]=Rect2(box.position,Vector2(box.size.x,head))
			var x=box.position.x+20.*s
			if q.emblem:
				draw_texture_rect(q.emblem,Rect2(x,y+6.*s,38.*s,38.*s),false)
				x+=46.*s
			write(q.title,x,y+24.*s,maxi(11,roundi(21*s)),800,q.colour.lerp(Color.WHITE,.25))
			write(q.sub,x,y+42.*s,maxi(11,roundi(13*s)),600,Look.DIM)
			write("+" if closed else "−",box.end.x-24.*s,y+30.*s,maxi(11,roundi(22*s)),800,Look.DIM)
			var at=y+head
			for r in fit:
				at+=r[5]+r[1]*1.3
				write(r[0],box.position.x+20.*s+r[4],at-r[1]*.3,r[1],r[2],r[3])
				drawn+=1
			y+=tall+8.*s
	# the emblem on the headquarters: a flat sign over its roof
	func draw_plates(s:float):
		var cam=owner_.camera.call() if owner_.camera.is_valid() else null
		if cam==null: return
		for q in owner_.plates.call():
			if cam.is_position_behind(q.at): continue
			var p:Vector2=cam.unproject_position(q.at)
			var px=maxi(11,roundi(15*s))
			var f=Look.font(800)
			var wide=f.get_string_size(q.title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
			var side=52.*s
			var total=(side+6.*s if q.emblem else 0.)+wide+20.*s
			var box=Rect2(p-Vector2(total*.5,side+6.*s),Vector2(total,side+8.*s))
			sheet("sign"+str(q.title),box,14.,q.colour,s,.6,.6)
			var x=box.position.x+6.*s
			if q.emblem:
				draw_texture_rect(q.emblem,Rect2(x,box.position.y+4.*s,side,side),false)
				x+=side+8.*s
			write(q.title,x,box.position.y+box.size.y*.5+px*.35,px,800,q.colour.lerp(Color.WHITE,.3))

func _ready():
	layer=5
	face.owner_=self
	add_child(face)
func _process(_d):
	face.visible=not shown.is_valid() or shown.call()
	if face.visible: face.queue_redraw()

# ---------- what the cards say ----------
const Paint=preload("res://rts/paint.gd")
const Look=preload("res://rts/ui/skin.gd")
const FRESH=12.          # seconds of the match a change of mind stays marked
static func card(plate:Dictionary,think:Dictionary,changed:String,since:float,trouble:String,note:String)->Dictionary:
	return {"team":plate.team,"title":plate.title,"sub":plate.sub,"colour":Look.COATS[plate.place],"emblem":plate.emblem,
		"think":think,"changed":changed,"fresh":since<=FRESH,"trouble":trouble,"note":note}
static func signs(sim)->Array:
	var out=[]
	for q in Paint.plates:
		var hq=sim.bases[q.team]
		q.alive=hq!=null and hq.alive
		if not q.alive or hq.body==null: continue
		q.at=hq.at
		out.append({"at":hq.body.global_position+Vector3.UP*(float(hq.tall)+1.5),"title":q.title,"sub":q.sub,"colour":Look.COATS[q.place],"emblem":q.emblem})
	return out

# The cards and signs of a live match; with the session they go.
# mute: the player himself plays against the bot, so what it thinks is not shown; only its trouble is.
static func over_match(session,shell,mute:=false):
	var me=(load("res://rts/ui/minds.gd") as GDScript).new()
	var sim=session.sim
	me.cards=func():
		if not shell.options.minds and not mute: return []
		# the match may be on its way out: its names are already gone
		var list:Array=preload("res://rts/tournament/live.gd").of(sim).filter(func(b): return Paint.plates.any(func(q): return q.team==b.team)).map(func(bot):
			var plate=Paint.plates.filter(func(q): return q.team==bot.team)
			var note=""
			if bot.slow_to>0.: note="Боты не успевают за ×%d: игра идёт ×%s"%[roundi(Engine.time_scale),("%.1f"%bot.slow_to).replace(".",",")]
			elif bot.held_since and Time.get_ticks_msec()-bot.held_since>400: note="Игра придержана: бот ещё думает"
			if mute: return card(plate[0],{},"",1e9,bot.trouble(),note)
			return card(plate[0],bot.think,bot.changed,sim.clock-bot.changed_at,bot.trouble(),note))
		return list.filter(func(q): return q.trouble!="") if mute else list
	me.plates=func(): return signs(sim)
	me.camera=func(): return session.stage.cam
	var flip=func():
		shell.options.minds=not shell.options.minds
		shell.options.save()
	if not mute: me.toggle=flip
	me.shown=func(): return shell.screens.page=="" and not shell.building
	session.add_child(me)
	return me
