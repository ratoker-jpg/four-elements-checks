extends Control
# The plans of the bots on the field: a line from the middle of a squad to where it is going, and what it is up to.
# The squads come from the last reading of the thoughts (dev.cache); the tanks are followed every frame.
const Look=preload("res://rts/ui/skin.gd")
var dev

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	visible=false

func _process(_d): if visible: queue_redraw()

func on_screen(p:Vector2)->Vector2: return dev.session.cam.project(dev.shell.world.place(p))

# [{"team","words","from": the squad on the screen,"to": its goal on the screen or null}]
func shapes()->Array:
	var out=[]
	if dev.session==null: return out
	var units=dev.session.sim.units
	for team in dev.cache.groups:
		for g in dev.cache.groups[team]:
			var sum=Vector2.ZERO
			var n=0
			for id in g.ids:
				var u=units.get(id)
				if u!=null and u.alive:
					sum+=u.pos()
					n+=1
			if n==0: continue
			var middle=sum/n
			var to=on_screen(g.to) if g.to!=null and g.to.distance_to(middle)>6. else null
			out.append({"team":team,"words":g.words,"from":on_screen(middle),"to":to})
	return out

func _draw():
	if dev.session==null: return
	var k=dev.panel.k()
	var f=Look.font(700)
	var size_=maxi(12,roundi(16.*k))
	var taken:Array[Rect2]=[]
	for s in shapes():
		var c:Color=Tank.COLORS[dev.session.sim.sides[s.team].faction]
		if s.to!=null:
			draw_line(s.from,s.to,Color(0,0,0,.55),6.*k,true)
			draw_line(s.from,s.to,c,2.5*k,true)
			draw_circle(s.to,7.*k,Color(0,0,0,.55))
			draw_circle(s.to,4.5*k,c)
		draw_circle(s.from,5.*k,c)
		# captions of squads that stand together go one under another
		var box=Rect2(s.from+Vector2(10,-10)*k-Vector2(0,size_),f.get_string_size(s.words,HORIZONTAL_ALIGNMENT_LEFT,-1,size_))
		while taken.any(func(r): return r.intersects(box)): box.position.y+=box.size.y
		taken.append(box)
		var at=box.position+Vector2(0,size_)
		draw_string_outline(f,at,s.words,HORIZONTAL_ALIGNMENT_LEFT,-1,size_,maxi(3,roundi(6.*k)),Color(0,0,0,.85))
		draw_string(f,at,s.words,HORIZONTAL_ALIGNMENT_LEFT,-1,size_,c.lightened(.35))
