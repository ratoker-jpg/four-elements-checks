extends Node3D
# Simple feedback: rings under the selected, health bars, marks of orders, queue lines, the box and the cursor.
const MOVE=Color("6dff74")
const ATTACK=Color("ffd23a")
var sim
var selection
var controls
var cam
var rings={}              # unit -> node
var reaches={}            # turret or radar picked -> [what it was drawn for, its circles]
const Reach=preload("res://rts/reach.gd")
var pings=[]              # [node, age]
var canvas=Control.new()
var layer=CanvasLayer.new()
var meshes={}
var materials=[]
var cursors={}
var cursor=""
var hover=null
var nets={}               # unit -> node: the frame of a site that nobody works at
var nets_left=0.
const Look=preload("res://rts/ui/skin.gd")
const HouseBars=preload("res://rts/ui/house_bars.gd")
var houses               # the plates over the houses; null in a replay, where nobody knows the orders (replay/deck.gd)

func start(match_,selection_,controls_,camera_):
	sim=match_
	selection=selection_
	controls=controls_
	cam=camera_
	houses=HouseBars.new(sim,selection,cam)
	for team in sim.sides.size(): materials.append(flat(sim.ink(team)))
	layer.layer=2
	add_child(layer)
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(draw)
	layer.add_child(canvas)
	selection.changed.connect(sync)
	controls.ordered.connect(ping)
	for name in ["arrow","move","attack","no"]: cursors[name]=picture(name)
	set_cursor("arrow")
	sync()

func flat(c:Color)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color=c
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

# A thin flat band lying on the ground.
func band(radius:float,width:float)->ArrayMesh:
	var key=snappedf(radius,.05)
	if meshes.has([key,width]): return meshes[[key,width]]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 49:
		var v=Vector3(cos(i*TAU/48.),0,sin(i*TAU/48.))
		st.add_vertex(v*radius)
		st.add_vertex(v*(radius-width))
	var mesh=st.commit()
	meshes[[key,width]]=mesh
	return mesh

func radius(u)->float:
	if u.building(): return u.half*1.25
	if u.c: return maxf(u.body.length_z,u.body.width)+.35
	return (maxf(u.body.see_reach,u.body.see_arm) if "see_reach" in u.body else maxf(u.body.reach,u.body.arm))+.45

func sync():
	for u in rings.keys():
		if not u in selection.picked:
			rings[u].queue_free()
			rings.erase(u)
	for u in selection.picked:
		if rings.has(u): continue
		var n=MeshInstance3D.new()
		n.mesh=band(radius(u),.14)
		n.material_override=materials[u.team]
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		rings[u]=n
		settle(u,n)
		if u.kind=="reactor" and u.team==selection.team: n.add_child(preload("res://rts/circles.gd").both(sim,u.at))

# The ring follows the ground under the machine, tilted with it on a ramp.
func settle(u,n):
	if u.building():
		n.position=u.body.global_position+Vector3.UP*.12
		return
	var up=u.body.global_basis.y.normalized()
	if up.y<.8: up=Vector3.UP
	var side=up.cross(Vector3.BACK).normalized()
	n.transform=Transform3D(Basis(side,up,side.cross(up)),u.body.global_position+up*.16)

# A begun building without its builder looks nearly whole: it stands in a cage of the colour of its side.
func cage(half:float,tall:float)->ArrayMesh:
	var key=["cage",half,tall]
	if meshes.has(key): return meshes[key]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r=half+.5
	var rod=func(a:Vector3,b:Vector3,w:float):
		var box=BoxMesh.new()
		box.size=(b-a).abs()+Vector3.ONE*w
		st.append_from(box,0,Transform3D(Basis.IDENTITY,(a+b)*.5))
	for i in 5:
		var at=lerpf(-r,r,i/4.)
		var w=.16 if i in [0,4] else .05
		for side in [-r,r]:
			rod.call(Vector3(at,0,side),Vector3(at,tall,side),w)
			if i in [1,2,3]: rod.call(Vector3(side,0,at),Vector3(side,tall,at),w)
	for i in 4:
		var y=tall*(i+1)/4.
		var w=.16 if i==3 else .05
		for side in [-r,r]:
			rod.call(Vector3(-r,y,side),Vector3(r,y,side),w)
			rod.call(Vector3(side,y,-r),Vector3(side,y,r),w)
	meshes[key]=st.commit()
	return meshes[key]
func fence(dt:float):
	nets_left-=dt
	if nets_left>0.: return
	nets_left=.2
	var want={}
	for u in sim.units.values():
		if u.building() and u.progress>0. and u.progress<1. and u.alive and u.body.visible and sim.seen(selection.team,u) and not sim.works.build.at_work(u): want[u]=true
	for u in nets.keys():
		if want.has(u): continue
		nets[u].queue_free()
		nets.erase(u)
	for u in want:
		if nets.has(u): continue
		var n=MeshInstance3D.new()
		n.mesh=cage(u.half,u.tall)
		n.material_override=flat(Color(sim.ink(u.team).lightened(.3),.85))
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		n.position=u.body.global_position
		n.rotation.y=u.body.rotation.y
		nets[u]=n
# How far it is, over its bar.
func share_of_site(u,top:Vector2,k:float):
	var words="Не достроено, %d %%"%int(u.progress*100.)
	var f=Look.font(700)
	var size:=maxi(1,int(15.*k))
	var wide:=f.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var at:=Vector2(roundf(top.x-wide*.5),roundf(top.y-12.*k))
	canvas.draw_string_outline(f,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,size,int(5.*k),Color(0,.03,.04,.8))
	canvas.draw_string(f,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,size,Look.ENERGY)

func ping(p:Vector2,kind:String):
	var n=MeshInstance3D.new()
	n.mesh=band(1.3,.24)
	n.material_override=flat(ATTACK if kind=="attack" else MOVE)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	n.position=sim.stage.place(p)+Vector3.UP*.15
	var dot=MeshInstance3D.new()
	dot.mesh=band(.35,.35)
	dot.material_override=n.material_override
	n.add_child(dot)
	pings.append([n,0.])

# How far a picked turret or radar reaches, as long as it is picked.
func circles():
	var wanted={}
	for u in selection.picked:
		if u.alive and u.building() and u.kind in ["turret","radar"] and u.progress>=1. and sim.seen(selection.team,u): wanted[u]=[u.kind,int(u.job.get("level",1)),u.job.get("fit","")]
	for u in reaches.keys():
		if wanted.get(u)!=reaches[u][0]:
			reaches[u][1].queue_free()
			reaches.erase(u)
	for u in wanted:
		if reaches.has(u): continue
		var n=Reach.node(sim,u.at,u.kind,sim.ink(u.team),u)
		add_child(n)
		reaches[u]=[wanted[u],n]

func update(dt:float):
	for u in rings: if u.alive: settle(u,rings[u])
	if not sim.blind: circles()
	fence(dt)
	for i in range(pings.size()-1,-1,-1):
		var p=pings[i]
		p[1]+=dt
		var k=p[1]/.9
		if k>=1.:
			p[0].queue_free()
			pings.remove_at(i)
			continue
		p[0].scale=Vector3.ONE*(1.5-.6*minf(1.,k*2.5))
		p[0].material_override.albedo_color.a=1.-smoothstep(.55,1.,k)
	hover=controls.pick.at(controls.mouse,selection.team) if not controls.boxing else null
	var want="arrow"
	if controls.mode=="attack_move": want="attack"
	elif controls.mode!="" and controls.mode!="build": want="move"
	elif selection.own() and hover and sim.hostile(selection.team,hover.team): want="attack" if selection.mine().any(func(u): return u.combat()) else "no"
	set_cursor(want)
	canvas.queue_redraw()

# ---------- on the screen ----------
var bars:=0               # drawn the last time, for the checks
func draw():
	bars=0
	var k=canvas.size.y/1080.
	var screen=Rect2(Vector2(-80,-80),canvas.size+Vector2(160,160))
	queues(k)
	if houses: houses.draw(canvas,hover)
	for u in sim.units.values():
		# the cheap questions first: most of them are whole and need no bar
		if not u.alive or not u.body.visible: continue
		var share:float=u.hp()/u.max_hp()
		var ward:float=maxf(sim.works.late.ward.share(u),sim.works.tech.perks.shield_share(u))
		if not (share<.999 or ward>0. or u==hover or rings.has(u) or nets.has(u)): continue
		if not sim.on_screen(u.pos()) or not sim.seen(selection.team,u): continue
		var up:float=u.tall+.6 if u.building() else 2.5
		if u.building() and "crown" in u.body: up=maxf(up,u.body.crown)      # the lamp of the mast stands higher than the rules
		if u.building() and "low" in u.body and u.body.low>0.: up=u.body.low      # a house much lower than the rules say
		var top=cam.project(u.body.global_position+Vector3.UP*up)
		if not screen.has_point(top): continue
		if nets.has(u):
			top=cam.project(u.body.global_position+Vector3.UP*(u.tall+2.6))      # over the cage
			if not sim.hostile(selection.team,u.team) and not (houses and houses.shows(u,hover)): share_of_site(u,top,k)
		bars+=1
		var w=clampf(radius(u)*34./cam.size*30.,30.,160.)*k
		var h=clampf(w*.09,3.,6.)*k
		canvas.draw_rect(Rect2(top-Vector2(w*.5+1,h+1),Vector2(w+2,h+2)),Color(0,0,0,.65))
		# whose it is: an ally's bar in a white frame, a rival's underlined in the colour of its side
		if u.team!=selection.team:
			if sim.hostile(selection.team,u.team): canvas.draw_rect(Rect2(top+Vector2(-w*.5-1,1),Vector2(w+2,maxf(2.,2.*k))),sim.ink(u.team))
			else: canvas.draw_rect(Rect2(top-Vector2(w*.5+2,h+2),Vector2(w+4,h+4)),Color(1,1,1,.9),false,maxf(1.,1.5*k))
		canvas.draw_rect(Rect2(top-Vector2(w*.5,h),Vector2(w*clampf(share,0.,1.),h)),Color("7ee04a") if share>.6 else (Color("ffc23a") if share>.3 else Color("ff5a3c")))
		# the store of the shield, a line of its own over the strength of the hull
		if ward>0.:
			var over=top-Vector2(0,h+3.*k)
			canvas.draw_rect(Rect2(over-Vector2(w*.5+1,h+1),Vector2(w+2,h+2)),Color(0,0,0,.65))
			canvas.draw_rect(Rect2(over-Vector2(w*.5,h),Vector2(w*ward,h)),Color("62dcff"))
	height_hint(k)
	if controls.boxing:
		canvas.draw_rect(controls.box,Color(sim.ink(selection.team),.12))
		canvas.draw_rect(controls.box,sim.ink(selection.team),false,maxf(1.,1.5*k))

# Under the cursor on an enemy: whether the height between the leading tank and it is for or against.
func height_words()->String:
	if hover==null or not selection.own() or not sim.hostile(selection.team,hover.team): return ""
	var mine=selection.mine().filter(func(u): return u.combat())
	if mine.is_empty(): return ""
	var share:float=sim.height_damage(mine[0].pos(),hover.pos())
	if share==1.: return ""
	return ("Враг ниже: урон +%d %%" if share>1. else "Враг выше: урон −%d %%")%roundi(absf(share-1.)*100.)

func height_hint(k:float):
	var words=height_words()
	if words=="": return
	var size:=int(17.*k)
	var font:=ThemeDB.fallback_font
	var wide:=font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var at:Vector2=controls.mouse+Vector2(22,30)*k
	canvas.draw_rect(Rect2(at-Vector2(8,size)*1.,Vector2(wide+16,size*1.5)),Color(0,0,0,.72))
	canvas.draw_string(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,size,MOVE if words.contains("+") else ATTACK)

# Where the selected are going: one line from the middle of those who share a route, not one per machine.
func queues(k:float):
	var shown=Input.is_physical_key_pressed(KEY_SHIFT) or selection.mine().any(func(u): return u.queue.size()>0)
	if not shown: return
	var routes={}              # the pointed places -> {from:[], steps:[]}
	for u in selection.mine():
		if u.m==null: continue
		var steps=[]
		for o in [u.order]+u.queue:
			var p=null
			if o.has("click"): p=o.click
			elif o.has("point"): p=o.point
			elif o.has("target") and o.target.alive: p=o.target.pos()
			if p!=null: steps.append([p,o.type in ["attack","attack_move","fell"]])
		if steps.is_empty(): continue
		var key=str(steps)
		if not routes.has(key): routes[key]={"from":[],"steps":steps}
		routes[key].from.append(u.body.global_position)
	for r in routes.values():
		var mid=Vector3.ZERO
		for p in r.from: mid+=p
		var from=cam.project(mid/r.from.size())
		for step in r.steps:
			var to=cam.project(sim.stage.place(step[0]))
			var ink=ATTACK if step[1] else MOVE
			canvas.draw_line(from,to,Color(0,0,0,.35),4.*k,true)
			canvas.draw_line(from,to,Color(ink,.85),2.*k,true)
			canvas.draw_circle(to,6.*k,Color(0,0,0,.55))
			canvas.draw_circle(to,4.*k,ink)
			from=to

# ---------- cursor ----------
func picture(name:String)->ImageTexture:
	var img=Image.create(32,32,false,Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var p=Vector2(x+.5,y+.5)
			var ink=Color(0,0,0,0)
			if name=="arrow":
				if inside_arrow(p,0.): ink=Color.WHITE
				elif inside_arrow(p,1.8): ink=Color(0,0,0,.85)
			else:
				var c=ATTACK if name=="attack" else (MOVE if name=="move" else Color("ff5a3c"))
				var d=p.distance_to(Vector2(16,16))
				var on=absf(d-10.)<1.6 or (name!="no" and (absf(p.x-16)<1.2 or absf(p.y-16)<1.2) and d>5. and d<15.)
				if name=="no": on=on or (absf(p.x-p.y)<1.8 and d<10.)
				if name=="move": on=on or d<2.5
				if on: ink=c
				elif absf(d-10.)<3.: ink=Color(0,0,0,.55)
			img.set_pixel(x,y,ink)
	return ImageTexture.create_from_image(img)

func inside_arrow(p:Vector2,grow:float)->bool:
	var shape=PackedVector2Array([Vector2(3,2),Vector2(3,24),Vector2(9,19),Vector2(13,28),Vector2(18,26),Vector2(14,17),Vector2(22,17)])
	if Geometry2D.is_point_in_polygon(p,shape): return true
	if grow<=0.: return false
	for i in shape.size():
		if Geometry2D.get_closest_point_to_segment(p,shape[i],shape[(i+1)%shape.size()]).distance_to(p)<grow: return true
	return false

func set_cursor(name:String):
	if name==cursor: return
	cursor=name
	if DisplayServer.get_name()=="headless": return
	Input.set_custom_mouse_cursor(cursors[name],Input.CURSOR_ARROW,Vector2(3,2) if name=="arrow" else Vector2(16,16))

func _exit_tree():
	if DisplayServer.get_name()!="headless": Input.set_custom_mouse_cursor(null)
