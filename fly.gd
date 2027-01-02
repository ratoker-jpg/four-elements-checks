extends Node
# Free look at a map. Two cameras: "game" (orthographic) and "flight" (perspective). Keys are read by position, so any layout works.
const FOV=55.
const DRAIN=7.          # seconds for K to empty a deposit
const TANK_SPEED=5.
const BLOCK=Color(1.,.12,.08,.38)
var main
var map:LandMap
var cam:Camera3D
var flight=false
var focus=Vector3.ZERO  # game camera looks here
var yaw=35.
var size=26.
var goal_size=26.
var pos=Vector3.ZERO    # flight camera
var pitch=-35.
var speed=14.
var mouse=Vector2.ZERO
var panning=false
var looking=false
var ui:Label
var note:Label
var note_left=0.
var layer=CanvasLayer.new()
var hint=true
var grid:Node3D
var drains=[]
var drivers=[]
var test=false          # scripted run: never grabs the real mouse
var name_of_map=""
var low_limit:Vector2
var high_limit:Vector2

func start(stage,file:String,scripted:bool):
	main=stage
	map=main.map
	cam=main.cam
	test=scripted
	name_of_map=file.get_file().get_basename()
	get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	get_window().title="RTS-2026: осмотр карты "+name_of_map
	cam.environment.background_color=Color("9db7c9")
	low_limit=map.org+Vector2(1,1)
	high_limit=map.org+Vector2(map.gx-1,map.gz-1)*LandMap.STEP-Vector2(1,1)
	var mid=(low_limit+high_limit)*.5
	if name_of_map=="map": mid=Vector2(-3.2,-1.8)
	focus=main.place(mid)
	size=31. if name_of_map=="map" else 44.
	goal_size=size
	hire()
	if map.rotational: bookmark(0)
	interface()
	var args=OS.get_cmdline_user_args()
	if args.size()>2 and args[2] in ["skirmish","bench","auto","stress","film","look"]:
		fight(args[2],args)
	if args.size()>2 and args[2]=="keys":
		if get_tree().has_meta("again"):
			print("PASS R starts again")
			get_tree().quit()
		else:
			get_tree().set_meta("again",true)
			var t=load("res://auto/keys.gd").new()
			add_child(t)
			t.run(self)
	place_camera()

func interface():
	add_child(layer)
	ui=Label.new()
	note=Label.new()
	for l in [ui,note]:
		layer.add_child(l)
		var k=get_window().size.y/1080.
		l.add_theme_font_size_override("font_size",int(17*k))
		l.add_theme_color_override("font_color",Color(1,1,.95))
		l.add_theme_color_override("font_outline_color",Color(0,0,0,.75))
		l.add_theme_constant_override("outline_size",int(6*k))
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.grow_vertical=Control.GROW_DIRECTION_BEGIN
		l.offset_bottom=-10*k
	note.offset_bottom=-72*get_window().size.y/1080.
func say(s:String):
	note.text=s
	note_left=3.

# ---------- cameras ----------
func place_camera():
	if main.apron: main.apron.visible=not flight     # in flight the map is a neat cut slab
	var sun=main.sun
	if flight:
		cam.projection=Camera3D.PROJECTION_PERSPECTIVE
		cam.fov=FOV
		cam.near=.15
		cam.far=600.
		cam.rotation_degrees=Vector3(pitch,yaw,0)
		cam.position=pos
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance=170.
	else:
		cam.projection=Camera3D.PROJECTION_ORTHOGONAL
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
		main.view(focus,size,main.PITCH,yaw)

func inside(p:Vector2)->bool: return p.x>=map.org.x and p.y>=map.org.y and p.x<=high_limit.x+1 and p.y<=high_limit.y+1
# Highest ground close to a point, so the camera never dips into a cliff.
func floor_at(p:Vector2)->float:
	var h=-1.
	for d in [Vector2.ZERO,Vector2(.9,0),Vector2(-.9,0),Vector2(0,.9),Vector2(0,-.9)]:
		if inside(p+d): h=maxf(h,map.height_at(p+d))
	return h+1.3
func keep_flight():
	var margin=16. if map.rotational else 30.
	pos.x=clampf(pos.x,low_limit.x-margin,high_limit.x+margin)
	pos.z=clampf(pos.z,low_limit.y-margin,high_limit.y+margin)
	pos.y=clampf(pos.y,maxf(1.5,floor_at(Vector2(pos.x,pos.z))),95.)
# On a big map the wide view stops earlier, so its corners never leave the hazy country outside.
func keep_focus():
	if main.apron:
		var turn=deg_to_rad(yaw)
		var w=size*.89
		var h=size*.5/sin(deg_to_rad(-main.PITCH))
		var m=Vector2(absf(cos(turn))*w+absf(sin(turn))*h,absf(sin(turn))*w+absf(cos(turn))*h)-Vector2.ONE*52.
		m=m.max(Vector2.ZERO)
		focus.x=clampf(focus.x,low_limit.x+m.x,high_limit.x-m.x)
		focus.z=clampf(focus.z,low_limit.y+m.y,high_limit.y-m.y)
		return
	focus.x=clampf(focus.x,low_limit.x,high_limit.x)
	focus.z=clampf(focus.z,low_limit.y,high_limit.y)

func ray(at:Vector2)->Array: return [cam.project_ray_origin(at),cam.project_ray_normal(at)]
# First ground point on a ray, or null.
func hit(from:Vector3,dir:Vector3):
	var t=0.
	while t<420.:
		var p=from+dir*t
		var q=Vector2(p.x,p.z)
		if inside(q) and p.y<=map.height_at(q):
			var a=t-.5
			for i in 8:
				var m=(a+t)*.5
				var v=from+dir*m
				if v.y<=map.height_at(Vector2(v.x,v.z)): t=m
				else: a=m
			return from+dir*t
		t+=.5
	return null

# The other camera looks at the same place from the same side.
func swap():
	if flight:
		var back=cam.basis.z
		var spot=hit(pos,-back)
		if spot==null:
			var q=Vector2(pos.x,pos.z)-Vector2(back.x,back.z).normalized()*22.
			q=q.clamp(low_limit,high_limit)
			spot=main.place(q)
		focus=spot
		keep_focus()
		size=clampf(2.*pos.distance_to(spot)*tan(deg_to_rad(FOV*.5)),10.,70.)
		goal_size=size
	else:
		pitch=main.PITCH
		var b=Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0))
		pos=focus+b.z*size*.5/tan(deg_to_rad(FOV*.5))
		keep_flight()
		# a raised camera must still aim at the place
		var d=focus-pos
		pitch=rad_to_deg(atan2(d.y,Vector2(d.x,d.z).length()))
	flight=not flight
	look_mode(false)
	panning=false
	place_camera()

func look_mode(on:bool):
	looking=on
	if not test: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

func held(k)->float: return float(Input.is_physical_key_pressed(k))
func move(dt:float):
	var side=held(KEY_D)-held(KEY_A)
	var ahead=held(KEY_W)-held(KEY_S)
	if flight:
		var b=Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0))
		var v=b.x*side-b.z*ahead+Vector3.UP*(held(KEY_SPACE)-held(KEY_CTRL))
		yaw+=(held(KEY_Q)-held(KEY_E))*75.*dt
		if v.length()>0.: pos+=v.normalized()*speed*(3. if held(KEY_SHIFT)>0. else 1.)*dt
		keep_flight()
	else:
		yaw+=(held(KEY_Q)-held(KEY_E))*75.*dt
		var b=Basis(Vector3.UP,deg_to_rad(yaw))
		focus+=(b.x*side-b.z*ahead*1.35).limit_length(1.35)*size*.75*(2. if held(KEY_SHIFT)>0. else 1.)*dt
		keep_focus()
		focus.y=lerpf(focus.y,map.height_at(Vector2(focus.x,focus.z)),1.-exp(-5.*dt))
		size=lerpf(size,goal_size,1.-exp(-12.*dt))
	yaw=wrapf(yaw,-180.,180.)

# ---------- the battle ----------
var battle
const HOT=9.           # the camera that follows the fight looks for a new place this often
var chase=false
var hot_left=0.
var hot=Vector3.ZERO
var loud=true          # the lines on top
func pace(up:bool):
	if battle==null: return
	var steps=[.25,.5,1.,2.,4.]
	battle.rate=steps[clampi(steps.find(battle.rate)+(1 if up else -1),0,4)]
	say("Скорость ×"+str(battle.rate))
# Goes where most barrels are busy, stays there for a while, drifts with the fight.
func follow(dt:float):
	if not chase or battle==null or flight: return
	hot_left-=dt
	if hot_left<=0.:
		hot_left=HOT
		var best=0.
		for c in battle.fight.crews:
			var value=0.
			for u in battle.fight.crews:
				var d=u.m.p.distance_to(c.m.p)
				if d<17.: value+=(1. if u.fighting<2.5 else .12)*(1.-d/24.)
			if c.m.p.distance_to(Vector2(hot.x,hot.z))<14.: value*=1.25
			if value>best:
				best=value
				hot=c.tank.position
	var sum=Vector2.ZERO
	var n=0
	for c in battle.fight.crews:
		if c.fighting<4. and c.m.p.distance_to(Vector2(hot.x,hot.z))<15.:
			sum+=c.m.p
			n+=1
	if n: hot=hot.lerp(Vector3(sum.x/n,hot.y,sum.y/n),1.-exp(-dt*.6))
	focus=focus.lerp(hot,1.-exp(-dt*(1.6 if focus.distance_to(hot)<30. else 2.6)))
	keep_focus()
func fight(run:String,args=[]):
	if battle:
		var same=battle.mode==run
		battle.finish()
		battle=null
		if same: return
	if name_of_map!="map_duel": return
	battle=load("res://auto/%s.gd"%("battle" if run in ["skirmish","bench"] else "economy_battle")).new()
	add_child(battle)
	battle.start(main,run,args[3].to_int() if args.size()>3 else 0)
	if run!="bench" and run!="look":
		var hud=load("res://auto/hud.gd").new()
		battle.add_child(hud)
		hud.start(battle,self)
	if run in ["bench","stress","film","look"]:
		var judge=load("res://auto/%s.gd"%(run if run in ["film","look"] else "bench")).new()
		battle.add_child(judge)
		judge.start(self,battle)

func _input(e):
	if e is InputEventMouseMotion:
		mouse=e.position
		if flight and looking:
			yaw-=e.relative.x*.13
			pitch=clampf(pitch-e.relative.y*.13,-89.,80.)
		elif not flight and panning:
			var k=size/get_window().size.y
			var b=Basis(Vector3.UP,deg_to_rad(yaw))
			focus-=b.x*e.relative.x*k+b.z*e.relative.y*k/sin(deg_to_rad(-main.PITCH))
			keep_focus()
	elif e is InputEventMouseButton:
		mouse=e.position
		match e.button_index:
			MOUSE_BUTTON_RIGHT: if flight: look_mode(e.pressed)
			MOUSE_BUTTON_MIDDLE: panning=e.pressed and not flight
			MOUSE_BUTTON_WHEEL_UP: if e.pressed: wheel(1.)
			MOUSE_BUTTON_WHEEL_DOWN: if e.pressed: wheel(-1.)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5: bookmark(e.physical_keycode-KEY_1)
			KEY_TAB: swap()
			KEY_G: toggle_grid()
			KEY_K: drain()
			KEY_B: fight("auto")
			KEY_N: fight("skirmish")
			KEY_X: explode_at(mouse)
			KEY_P: if battle: battle.paused=not battle.paused
			KEY_BRACKETLEFT: pace(false)
			KEY_BRACKETRIGHT: pace(true)
			KEY_T: loud=not loud
			KEY_C:
				chase=not chase
				hot_left=0.
				if chase and flight: swap()
				if chase: goal_size=30.
				say("Камера следит за боем" if chase else "Камера свободна")
			KEY_R: get_tree().reload_current_scene()
			KEY_F1: hint=not hint
			KEY_F12: snap()
			KEY_ESCAPE:
				look_mode(false)
				get_tree().quit()
func wheel(s:float):
	if flight:
		speed=clampf(speed*pow(1.25,s),2.,70.)
		say("Скорость полёта: %d м/с" % roundi(speed))
	else: goal_size=clampf(goal_size*pow(.87,s),10.,70.)
func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and ui:
		look_mode(false)
		panning=false

# ---------- grid ----------
func toggle_grid():
	if grid:
		grid.queue_free()
		grid=null
	else: draw_grid()
func overlay()->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo=true
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m
func up(p:Vector2,h:float)->Vector3: return Vector3(p.x,maxf(map.height_at(p),LandMap.WATER)+h,p.y)
func draw_grid():
	grid=Node3D.new()
	add_child(grid)
	var line=Shapes.begin()
	var fill=Shapes.begin()
	var any=false
	var base=Vector2i((map.org/LandMap.CELL).round())
	line.set_normal(Vector3.UP)
	fill.set_normal(Vector3.UP)
	var ink=Color(1,1,1,.5)
	for dir in 2:
		var along=map.cells.x if dir==0 else map.cells.y
		var count=map.cells.y if dir==0 else map.cells.x
		for i in count+1:
			for j in along*8:
				var a=Vector2(j*.5,i*4.) if dir==0 else Vector2(i*4.,j*.5)
				var b=a+(Vector2(.5,0) if dir==0 else Vector2(0,.5))
				a+=map.org
				b+=map.org
				var w=Vector2(0,.045) if dir==0 else Vector2(.045,0)
				var p=up(a,.07)
				var q=up(b,.07)
				if absf(p.y-q.y)>1.2: continue      # nothing on the face of a cliff
				var s=Vector3(w.x,0,w.y)
				for v in [p-s,q-s,q+s,p-s,q+s,p+s]:
					line.set_color(ink)
					line.add_vertex(v)
	for z in map.cells.y:
		for x in map.cells.x:
			var c=base+Vector2i(x,z)
			if map.passable(c): continue
			any=true
			var o=Vector2(c)*LandMap.CELL+Vector2(.12,.12)
			for u in 4:
				for v in 4:
					var k=3.76/4.
					var a=o+Vector2(u,v)*k
					var q=[up(a,.1),up(a+Vector2(k,0),.1),up(a+Vector2(k,k),.1),up(a+Vector2(0,k),.1)]
					var hs=q.map(func(w): return w.y)
					if hs.max()-hs.min()>1.2: continue
					for n in [0,1,2,0,2,3]:
						fill.set_color(BLOCK)
						fill.add_vertex(q[n])
	for pair in [[line,false],[fill,true]]:
		if pair[1] and not any: continue
		var m=MeshInstance3D.new()
		m.mesh=pair[0].commit()
		m.material_override=overlay()
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grid.add_child(m)

# ---------- deposits ----------
func drain():
	var at=get_viewport().get_visible_rect().size*.5 if looking else mouse
	var r=ray(at)
	var best=null
	var near=1e9
	for o in map.ores:
		if o.gone or not is_instance_valid(o.node): continue
		var c=o.node.global_position+Vector3.UP*1.2
		var t=(c-r[0]).dot(r[1])
		if t<0.: continue
		var d=c.distance_to(r[0]+r[1]*t)
		if d<o.r*1.1 and t<near:
			near=t
			best=o.node
	if best==null: say("Под курсором нет залежи")
	elif best.endless: say("Эта залежь бесконечная")
	elif best.dying<0. and not drains.any(func(q): return q[0]==best):
		drains.append([best,1.])
		best.depleted.connect(func(): if grid:
			toggle_grid()
			toggle_grid())
		say("Залежь вырабатывается")
func work(dt:float):
	for q in drains:
		if is_instance_valid(q[0]) and q[1]>0.:
			q[1]=maxf(0.,q[1]-dt/DRAIN)
			q[0].set_amount(q[1])
	drains=drains.filter(func(q): return is_instance_valid(q[0]) and q[1]>0.)

# ---------- tanks ----------
# Each tank runs to and fro on its road, keeping to the right, over the longest stretch that is free.
func bookmark(i):
	if not map.rotational: return
	look_mode(false)
	flight=false
	yaw=-145. if i==1 else 35.
	focus=main.place(map.pt(map.data.views[i]))
	size=[42.,42.,30.,25.,16.][i]
	goal_size=size
	place_camera()

func hire():
	if map.rotational:
		var index=0
		for spec in map.data.patrols:
			var vehicle
			if spec.kind=="tank":
				vehicle=main.units[index]
				index+=1
			else:
				vehicle=main.add_worker(spec.kind,1850. if spec.kind=="builder" else 2800.)
				vehicle.rig.set_color(int(spec.team))
			var line=map.spline(spec.line)
			var end=(line.size()-2)*.8
			drivers.append({"tank":vehicle,"line":line,"a":0.,"b":end,"s":end*spec.start,"way":1.,"turn":-1.,"run":0.,"v":0.,"kind":spec.kind})
		patrol(0.)
		return
	if map.roads.is_empty(): return
	while main.units.size()<2: main.add_tank([["wasp","smoky"],["mammoth","thunder"]][main.units.size()])
	for i in main.units.size():
		var spec=map.data.tanks[i] if i<map.data.tanks.size() else {}
		var line=map.roads[clampi(int(spec.get("road",i%map.roads.size())),0,map.roads.size()-1)].line
		var best=[0,0]
		var first=-1
		for k in line.size():
			var ok=k<line.size()-1
			if ok:
				var t=(line[k+1]-line[k]).normalized()
				var side=Vector2(-t.y,t.x)
				for w in [-2.4,-1.2,0.,1.2,2.4]:
					var p=line[k]+side*w
					if not inside(p.move_toward(Vector2.ZERO,-3.)) or not map.open_at(p): ok=false
			if ok and first<0: first=k
			if not ok and first>=0:
				if k-first>best[1]-best[0]: best=[first,k-1]
				first=-1
		var from=best[0]*.8+1.5
		var to=best[1]*.8-1.5
		if to-from<8.: continue
		drivers.append({"tank":main.units[i],"line":line,"a":from,"b":to,"s":lerpf(from,to,.25+.5*(i%2)),"way":1. if i%2==0 else -1.,"turn":-1.,"run":0.,"v":0.})
		# The main map routes road 0 over the bridge and road 1 through the ford.
		if name_of_map=="map" and i<2:
			var worker=main.add_worker("builder",1850.) if i==0 else main.add_worker("harvester",2800.)
			if i==1: worker.rig.set_load(100)
			var escort=drivers.back().duplicate()
			escort.tank=worker
			escort.way*=-1.
			# Turn before the junction with the bridge road.
			if i==1: escort.b-=10.
			escort.s=from+escort.b-escort.s
			escort.partner=drivers.back()
			drivers.append(escort)

var dead={}

func explode_at(at):
	var r=ray(at)
	var best=INF
	var target
	for u in (battle.fight.crews.map(func(c): return c.tank) if battle else main.units+main.workers):
		if dead.has(u) or not u.visible: continue
		var inv=u.global_transform.affine_inverse()
		var half=Vector3(u.width,u.height*.5+.35,u.length_z) if u is Tank else Vector3(u.arm+.35,1.25,u.reach)
		var point=AABB(Vector3(-half.x,0,-half.z),half*2.).intersects_ray(inv*r[0],inv.basis*r[1])
		if point==null: continue
		var dist=point.distance_to(inv*r[0])
		if dist<best:
			best=dist
			target=u
	if target:
		if battle:
			target.alive=false
			return
		dead[target]=0.
		target.destroy()
		main.effects.forget(target.get_instance_id())

func patrol(dt:float):
	for u in dead.keys():
		dead[u]+=dt
		if dead[u]>=5.:
			dead.erase(u)
			u.remove_meta("wreck")
			u.show()
	for d in drivers:
		if dead.has(d.tank): continue
		var left=(d.b-d.s) if d.way>0. else (d.s-d.a)
		var limit=d.get("speed",TANK_SPEED) if d.tank is Tank else TANK_SPEED*d.tank.speed_factor()
		if d.has("partner"):
			# Stay half a lap apart even with a shorter route and uphill speed loss.
			var partner=d.partner
			var fraction=(partner.s-partner.a)/(partner.b-partner.a)
			var target=lerpf(d.b,d.a,fraction)
			var cruise=TANK_SPEED*(d.b-d.a)/(partner.b-partner.a)
			limit=minf(limit,maxf(1.,cruise+(target-d.s)*d.way*.32))
		var want=0. if d.turn>=0. else minf(limit,.4+sqrt(maxf(0.,left)*5.))
		d.v=move_toward(d.v,want,4.*dt)
		d.s=clampf(d.s+d.way*d.v*dt,d.a,d.b)
		d.run+=d.v*dt
		if d.turn<0. and left<.05: d.turn=0.
		var q=main.walk(d.line,d.s)
		var dir=q[1]*d.way
		var lane=Vector2(-q[1].y,q[1].x)*(.56 if map.rotational else 1.35)
		var shift=lane*d.way
		if d.turn>=0.:
			d.turn+=dt/2.6
			var k=smoothstep(0.,1.,d.turn)
			dir=dir.rotated(PI*k)
			shift=lane*d.way*(1.-2.*k)
			if d.turn>=1.:
				d.turn=-1.
				d.way*=-1.
				if d.get("kind")=="harvester": d.tank.rig.set_load(100 if d.way<0 else 0)
				d.v=0.
				dir=q[1]*d.way
				shift=lane*d.way
		for u in dead:
			if not u.visible: continue
			var delta=Vector2(u.position.x,u.position.z)-q[0]
			var lateral=Vector2(-dir.y,dir.x)
			var gap=delta.dot(lateral)
			var along=absf(delta.dot(dir))
			if along>9. or absf(gap-shift.dot(lateral))>3.6: continue
			var offset=gap+(-3.65 if gap>shift.dot(lateral) else 3.65)
			var bypass=lateral*offset
			if map.open_at(q[0]+bypass):
				shift=shift.lerp(bypass,1.-smoothstep(4.,9.,along))
			elif along<5.:
				d.s=clampf(d.s-d.way*d.v*dt,d.a,d.b)
				d.v=0.
				break
		if d.v==0. and d.turn<0. and not dead.is_empty(): continue
		main.stand(d.tank,q[0]+shift,dir)
		if d.tank is Tank: main.belt(d.tank,d.run)

# ---------- screenshots ----------
func snap():
	var t=Time.get_datetime_dict_from_system()
	var place_name="igra_x%.1f_z%.1f_yaw%d_size%.1f"%[focus.x,focus.z,roundi(yaw),size]
	if flight: place_name="polet_x%.1f_y%.1f_z%.1f_yaw%d_pitch%d"%[pos.x,pos.y,pos.z,roundi(yaw),roundi(pitch)]
	var file="%s_%s_%02d%02d%02d.png"%[name_of_map,place_name,t.hour,t.minute,t.second]
	var folder=ProjectSettings.globalize_path("res://_work/shots" if test else "res://results/shots")
	DirAccess.make_dir_recursive_absolute(folder)
	layer.visible=false
	await RenderingServer.frame_post_draw
	var err=get_viewport().get_texture().get_image().save_png(folder+"/"+file)
	layer.visible=true
	say("Снимок сохранён: results\\shots\\"+file if err==OK else "Снимок не сохранился, ошибка %d"%err)

func _process(dt:float):
	if main==null: return
	move(minf(dt,.1))
	if chase and held(KEY_W)+held(KEY_A)+held(KEY_S)+held(KEY_D)>0.: chase=false
	follow(minf(dt,.1))
	place_camera()
	if battle:
		battle.frame(dt)
	else:
		work(dt)
		patrol(minf(dt,.1))
		main.surface_step(minf(dt,.1))
	note_left-=dt
	note.visible=note_left>0.
	ui.visible=hint
	if hint:
		ui.text=("ПОЛЁТ   WASD лететь · правая кнопка + мышь смотреть · Space/Ctrl вверх, вниз · Shift быстрее · колесо скорость" if flight else "ИГРА   WASD двигать · колесо ближе, дальше · Q/E повернуть · средняя кнопка тащить")+"\nB автобой · N скирмиш · C камера за боем · P пауза · [ ] скорость · T строки сверху\nX взорвать машину · Tab другая камера · G сетка · K выработать залежь под курсором · R сначала · F12 снимок · F1 скрыть · Esc выход      %d к/с"%Engine.get_frames_per_second()
		if map.rotational: ui.text+="\n1–2 Базы · 3 Центр · 4 Мост · 5 Брод"
