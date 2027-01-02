extends "res://rts/tests/own_paint.gd"
# The paint panel (brief 204): the owner turns the paint of our own tank and the sun with sliders and sees it as in a match, then saves what he liked.
#   RTS_OWN_TANKS=1  godot --path . --fullscreen --script rts/pult/pult.gd          D:\RTS-2026\play has a .cmd for it
# The stage is that of rts/tests/own_paint.gd itself, not a copy of it: the same places, camera, light, corner shade, dress() and arm(), so a saved
# variant given to that script draws the same frame. Nothing of the game is changed from here: what is saved is a wish in data/pult (store.gd).
# The checks (check.gd) turn everything by the mouse and the keys of a script.
const Knobs=preload("res://rts/pult/knobs.gd")
const Store=preload("res://rts/pult/store.gd")
const Strip=preload("res://rts/pult/panel.gd")
const Words=preload("res://rts/pult/words.gd")
const Look=preload("res://rts/ui/skin.gd")
const Forms=preload("res://rts/ui/forms.gd")
const Near=[2.75,.52]                 # height of the picture in metres, how high over the ground it looks: "ladder" and "far" of own_paint.gd
const Far=[34.,.4]
const FIRST="V"                       # the green the owner chose on 26.12: the panel opens with it
const TURN=-128.                      # how the tank stands there
const EDGE=20.
const OPEN=3.3                        # near on the screen: a little farther than in the saved picture, the strip takes a quarter of the width

# The match without the parade behind the curtain that warms up every tank and house there is: here is one tank, and memory is dear.
class Stage extends "res://rts/world.gd":
	func warm(): Match.duel_ground(self)
	func fetch_paint(): pass
# What a plate asks of its owner (rts/ui/pane.gd).
class Host extends RefCounted:
	var k=1.
	var motion=true
	var labels=false
	var side="green"                  # the glass is tinted by the side of the tank
	var said:Callable
	func tip(_plate,_zone): pass
	func passing()->bool: return false
	func refuse(why:String): said.call(why)
class Ears extends Node:
	var p
	func _input(e): if e is InputEventKey: p.typed(e)
	# Alt+Tab with the space bar held: its release never comes here
	func _notification(what): if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT] and p and p.ready_: p.let_go()
class Curtain extends Control:
	var part=0.
	var text=""
	func _draw():
		var k=size.y/1080.
		draw_rect(Rect2(Vector2.ZERO,size),Color("141c20"))
		var f=Look.font(800)
		var c=size*.5
		for q in [["Пульт краски",44,-60.,Look.TXT],[text,18,46.,Look.DIM]]:
			var p=int(q[1]*k)
			draw_string(f,Vector2(c.x-f.get_string_size(q[0],HORIZONTAL_ALIGNMENT_LEFT,-1,p).x*.5,c.y+q[2]*k),q[0],HORIZONTAL_ALIGNMENT_LEFT,-1,p,q[3])
		var r=Rect2(c.x-220*k,c.y-6*k,440*k,8*k)
		Forms.sheet(get_canvas_item(),r,4*k,Color(1,1,1,.14),Color(1,1,1,.10))
		r.size.x=maxf(8*k,r.size.x*part)
		Forms.sheet(get_canvas_item(),r,4*k,Look.COATS.green.lightened(.3),Look.COATS.green)

var store
var host=Host.new()
var layer:CanvasLayer
var curtain
var field:Control                     # the free part of the screen: the mouse turns the tank there
var panel
var line_                             # big words over the field
var hint
var tank_                             # the machine
var mats=[]                           # its materials of own_tank.gdshader
var there=[]                          # numbers the shader has now
var game={}                           # number -> as in the game
var colours={}                        # side -> hex as in the game
var ready_=false
var leaving=false                     # Esc was pressed while the map was loading
# ---------- what the owner has chosen ----------
var side="green"
var sheet=""                          # "": the sheets of the game, "A", "B", "V", "G": of a ready set
var knobs={}                          # slider of the shape or of the sun -> 0..1
var paints={}                         # side -> {"p":[tint,rich,light],"hex"}
var was=false                         # the game is shown instead, while a key is held
var ground="grass"
var night=false
var saved=""                          # the last recipe that is on the disk
# ---------- the camera and the turn ----------
var size_=OPEN
var size_goal=OPEN
var turn=0.
var turn_goal=0.
var busy=false
var said_till=0.
var asked=false                       # Esc was pressed once over something not saved

func go():
	DisplayServer.window_set_title("Пульт краски")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X                     # "high" of rts/ui/graphics.gd, as own_paint.gd has it
	root.mesh_lod_threshold=1.
	layer=CanvasLayer.new()
	layer.layer=10
	root.add_child(layer)
	curtain=Curtain.new()
	curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(curtain)
	var ears=Ears.new()
	ears.p=self
	root.add_child(ears)
	wait(0.,"Достаю чертежи")
	for i in 2: await process_frame
	store=Store.new()
	store.load_all()
	world=Stage.new()
	world.map_name=map_name                           # "duel": the smallest map of all, 56x56
	world.report=wait
	root.add_child(world)
	await world.build()
	if leaving: return await out_()
	wait(.8,"Выкатываю танк")
	await process_frame
	s=Session.new()
	s.day_mode="day"
	root.add_child(s)
	s.start(world,"duel")
	s.text.get_parent().visible=false
	Contact.light(world.sun,world.cam.environment,Contact.HIGH)
	s.cam.edge_scroll=false
	s.controls.set_process_unhandled_input(false)      # the mouse and the keys are ours
	sim=s.sim
	works=sim.works
	var b=Basis(Vector3.UP,deg_to_rad(world.YAW))
	across=Vector2(b.x.x,b.x.z)
	ahead=Vector2(b.z.x,b.z.z)
	print("T start ",Time.get_ticks_msec()," the match stands")
	if leaving: return await out_()
	places()
	for i in 20: await process_frame
	s.set_process(false)
	tank_=sim.spawn_tank(0,["viking","thunder",0,0],grass_,ahead)
	machines=[tank_]
	sim.eye_at=grass_                                  # without it the match thinks the tank is out of sight and lays no soft shade under it
	rig({},world.cam.environment)
	learn()
	if store.sets[FIRST].ok:
		store.sets[FIRST].green=colours.green      # the chosen set follows the game: since then the owner has turned its paint further
		put_on(FIRST)
	wear()
	raise()
	ready_=true
	frame(0.)
	for i in 12: await process_frame                   # the first frames build programs of the card behind the curtain
	if leaving: return await out_()
	curtain.queue_free()
	print("T start ",Time.get_ticks_msec()," open")
	await opened()

# The search of own_paint.gd takes half a minute; it depends on the map and on that script alone, so its answer is kept.
func places():
	var file=store.folder+"files/places.json"
	var code=FileAccess.get_file_as_string("res://rts/tests/own_paint.gd")
	var mark=world.stamp+(code.get_slice("func full()",1).get_slice("\nfunc go()",0)).md5_text()      # only the search itself: the rest of that script is changed often
	var q=Store.json(file)
	if not q is Dictionary or q.get("mark","")!=mark:
		wait(.9,"Ищу ровное место, один раз")
		var taken=full()
		var a=place("grass",10.,8.,taken)
		var b=place("road",9.,2.,taken,a)
		q={"mark":mark,"grass":var_to_str(a),"road":var_to_str(b)}
		var f=FileAccess.open(file,FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(q))
	grass_=str_to_var(q.grass)
	road_=str_to_var(q.road)

func out_():
	ready_=false
	await preload("res://rts/farewell.gd").leave(self)

func opened(): pass                   # check.gd goes on from here

func wait(part:float,text:String):
	if not is_instance_valid(curtain): return
	if leaving: text="Выхожу"
	if text!=curtain.text: print("T start ",Time.get_ticks_msec()," ",text)
	curtain.part=part
	curtain.text=text
	curtain.queue_redraw()

# ---------- how it is in the game now ----------
func hull_paint()->ShaderMaterial:
	for m in tank_.body.meshes:
		if tank_.body.turret.is_ancestor_of(m): continue
		for i in m.mesh.get_surface_count():
			var q=m.material_override if m.material_override else m.get_surface_override_material(i)
			if q is ShaderMaterial and q.shader.resource_path.ends_with("own_tank.gdshader"): return q
	return null
func learn():
	var q=hull_paint()
	if q==null: print("BAD no own tank: RTS_OWN_TANKS=1 is not set or the model is gone")
	var gone=OS.get_environment("RTS_PULT_LOSE").split(",",false)      # checks: as if the shader had lost them
	if q: there=q.shader.get_shader_uniform_list().map(func(u): return u.name).filter(func(n): return not n in gone)
	for n in Knobs.names():
		if not n in there: continue
		var v=q.get_shader_parameter(n)
		if v==null: v=RenderingServer.shader_get_parameter_default(q.shader.get_rid(),n)
		if v==null: there.erase(n)
		else: game[n]=float(v)
	var own=own_sides()
	for c in SIDES:
		colours[c]=own[c].to_html(false)
		paints[c]={"p":Knobs.parts(colours[c]),"hex":colours[c]}
	for q_ in Knobs.LIST: if not q_.has("paint"): knobs[q_.id]=mark_of(q_.id)
	print("SHOT game ",game," ",colours)
	print("T start ",Time.get_ticks_msec()," the paint is read")

# The lines of the tint and of the lightness of the green side hold every ready green with room on both sides of each, always the same line whichever is taken.
var lines={}                          # side -> its lines: the strip asks for them a hundred times in one drawing
func spans()->Array:
	if not lines.has(side): lines[side]=measured()
	return lines[side]
func measured()->Array:
	var out=[-Knobs.HUE,Knobs.HUE]
	var light=Knobs.shades(Knobs.parts(colours[side]))
	if side!="green": return [out,light]
	var from=Knobs.parts(colours.green)[0]
	for k in store.sets:
		if not store.sets[k].ok: continue
		var its=Knobs.parts(store.sets[k].green)
		var off=wrapf(its[0]-from,-.5,.5)
		light=[minf(light[0],Knobs.shades(its)[0]),maxf(light[1],Knobs.shades(its)[1])]
		out=[minf(out[0],off-Knobs.HUE),maxf(out[1],off+Knobs.HUE)]
	return [out,light]

func dead(id:String)->String:
	var q=Knobs.of(id)
	if id=="sun": return "ночью солнца нет" if night else ""
	return "" if (("team" if q.has("paint") else q.ends.keys()[0]) in there) else "в игре этого сейчас нет"
func mark_of(id:String)->float:
	if id=="sun":
		var r=Knobs.of(id).sun
		return clampf(inverse_lerp(r[0],r[1],-plain[0].x),0.,1.)
	return Knobs.place(id,Knobs.parts(colours[side]),Knobs.parts(colours[side]),spans()) if Knobs.of(id).has("paint") else .5
func at(id:String)->float:
	if was: return mark_of(id)
	return Knobs.place(id,paints[side].p,Knobs.parts(colours[side]),spans()) if Knobs.of(id).has("paint") else knobs[id]
func would(id:String,to:float)->String: return Knobs.hex(Knobs.put(id,to,Knobs.parts(colours[side]) if was else paints[side].p,Knobs.parts(colours[side]),spans()))
func paint_now()->String: return colours[side] if was else paints[side].hex
func told(id:String)->String:
	var m=mark_of(id)
	var a=at(id)
	var d=0 if a==m else roundi((a-m)/((1.-m) if a>m else m)*100.)      # a hundred is the edge, wherever the mark stands
	if id=="sun" and d: return "%d°"%roundi(sun_height())
	return "как в игре" if d==0 else ("%+d"%d).replace("-","−")
func sun_height()->float:
	var r=Knobs.of("sun").sun
	return -plain[0].x if was or knobs.sun==mark_of("sun") else snappedf(lerpf(r[0],r[1],knobs.sun),.1)

func untouched()->bool:                # the shape and the sun, and the paints beside the set
	for q in Knobs.LIST: if not q.has("paint") and absf(knobs[q.id]-mark_of(q.id))>.0005: return false
	for c in SIDES: if paints[c].hex!=(store.sets[sheet].green if sheet and c=="green" else colours[c]): return false
	return true
func same()->bool: return sheet=="" and untouched()
func state_word()->String:
	if was: return "так в игре"
	if same(): return "всё как в игре"
	return "изменено" if sheet=="" else "набор "+Store.LETTER[sheet]+("" if untouched() else ", изменён")

# ---------- what the tank wears: the very words own_paint.gd understands ----------
# The bare edges are of each side its own (Tank.OWN_EDGES), the rest is one for all.
func as_in_game(n:String)->float:
	var k=["bare_gain","edge"].find(n)
	var edges=own_edges(side)
	return float(edges[k]) if k>=0 and k<edges.size() else game[n]
func numbers()->Dictionary:
	var out={}
	for q in Knobs.LIST:
		if not q.has("ends") or dead(q.id): continue
		for n in q.ends: if n in there: out[n]=Knobs.number(q.ends[n],as_in_game(n),knobs[q.id])
	return out
func recipe(of_game:=false)->Dictionary:
	var v={"name":"pult","views":["ladder"],"side":side,"params":{},"gun":store.gun.duplicate()}
	if "flag" in there:                # the lamps of the tank are of its side; the stand leaves them to the side that owns the machine
		var c:Color=load("res://tank.gd").get_script_constant_map().SIDES[side]
		if not of_game and side=="green" and sheet and store.sets[sheet].flag and store.sets[sheet].green!=colours.green: c=Color(store.sets[sheet].flag)
		c=c.srgb_to_linear()
		v.params.flag=[c.r,c.g,c.b]
	if of_game: return v
	v.colours={}
	for c in SIDES: v.colours[c]=paints[c].hex
	v.params.merge(numbers())
	if sheet:
		v.sheet=store.sets[sheet].sheet
		if v.gun: v.gun.sheet=v.sheet
	v.light={"sun":[-sun_height(),plain[0].y,plain[1],[plain[2].r,plain[2].g,plain[2].b]]}
	return v

func wear():
	var v=recipe(was)
	dress(tank_,v,side)
	arm(tank_,v)
	mats.clear()
	for m in tank_.body.meshes:
		for i in m.mesh.get_surface_count():
			var q=m.material_override if m.material_override else m.get_surface_override_material(i)
			if q is ShaderMaterial and "team" in q.shader.get_shader_uniform_list().map(func(u): return u.name) and not q in mats: mats.append(q)
	shine()
	redraw()
# A slider goes: only numbers change, the materials stay.
func rub():
	var n=numbers()
	for q in mats:
		q.set_shader_parameter("team",Color(paints[side].hex))
		q.set_shader_parameter("night_green",own_night(side))
		for name in n: q.set_shader_parameter(name,n[name])
	shine()
	redraw()
func shine():
	if not night: world.sun.rotation_degrees=Vector3(-sun_height(),plain[0].y,0)
func redraw():
	host.side=side
	if panel: for q in [panel,hint,line_]: q.queue_redraw()

# ---------- what the panel asks for ----------
func move(id:String,to:float):
	if dead(id) or was or busy: return
	asked=false
	var m=mark_of(id)
	if absf(to-m)<Knobs.STICK: to=m
	if Knobs.of(id).has("paint"):
		var base=Knobs.parts(colours[side])
		var q=paints[side]
		q.p=Knobs.put(id,to,q.p,base,spans())
		if to==m: q.p[["hue","rich","light"].find(id)]=base[["hue","rich","light"].find(id)]
		q.hex=colours[side] if q.p==base else Knobs.hex(q.p)
	else: knobs[id]=to
	rub()
func home(id:String): move(id,mark_of(id))
func take(k:String):
	if not store.sets[k].ok or busy: return
	put_on(k)
	wear()
func put_on(k:String):
	sheet=k
	side="green"
	paints.green={"p":Knobs.parts(store.sets[k].green),"hex":store.sets[k].green}
func turn_side(c:String):
	if busy: return
	side=c
	wear()
func back_all():
	if busy: return
	sheet=""
	for c in SIDES: paints[c]={"p":Knobs.parts(colours[c]),"hex":colours[c]}
	for id in knobs: knobs[id]=mark_of(id)
	wear()
	say("Всё как в игре",1.6)
func show_was(on:bool):
	if on==was or busy: return
	was=on
	wear()
	say("Так в игре сейчас" if on else "",0. if on else .01)
func let_go():
	panel.held=""
	show_was(false)
	redraw()
func near()->bool: return size_goal<9.
func come(close_:bool): size_goal=OPEN if close_ else Far[0]
func stand_on(what:String):
	if busy: return
	ground=what
	sim.eye_at=point_()
	redraw()
func dark(on:bool):
	if busy: return
	hours(on)
	wear()
func hours(on:bool):
	night=on
	sim.day.mode="night" if on else "day"
	sim.daylight=sim.day.daylight()
	s.sky.paint(true)
func point_()->Vector2: return grass_ if ground=="grass" else road_

# ---------- words over the field ----------
func say(text:String,seconds:=2.5):    # 0: until the next words
	line_.feed({"text":text} if seconds!=.01 else null)
	said_till=INF if seconds==0. else Time.get_ticks_msec()+seconds*1000.
	lay()

func raise():
	host.said=func(why): say(why,3.)
	Look.dress(SIDES)
	field=Control.new()
	field.set_anchors_preset(Control.PRESET_FULL_RECT)
	field.gui_input.connect(pulled)
	field.mouse_default_cursor_shape=Control.CURSOR_DRAG
	layer.add_child(field)
	layer.move_child(field,0)
	hint=Words.new()
	line_=Words.new()
	line_.big_=true
	panel=Strip.new()
	panel.p=self
	for q in [hint,line_,panel]:
		q.hud=host
		layer.add_child(q)
		layer.move_child(q,layer.get_child_count()-2)      # under the curtain
	root.size_changed.connect(lay)
	hint.feed({"text":"Тяни мышью: танк поворачивается. Колесо: ближе и дальше. Esc: выход"})
	panel.feed(1)
	line_.visible=false
	lay()
func lay():
	var w=Vector2(root.size)
	host.k=minf(w.y/1080.,w.x/1500.)
	for q in [hint,line_,panel]: if q.data!=null: q.measure()
	var u=w/host.k
	panel.put(Vector2(u.x-panel.units.x-EDGE,(u.y-panel.units.y)*.5))
	var middle=(u.x-panel.units.x-EDGE)*.5
	hint.put(Vector2(middle-hint.units.x*.5,u.y-hint.units.y-EDGE))
	line_.put(Vector2(middle-line_.units.x*.5,EDGE+14))
	redraw()
	hint.queue_redraw()
	line_.queue_redraw()

func pulled(e):
	if busy: return
	if e is InputEventMouseMotion and e.button_mask&(MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_RIGHT): turn_goal+=e.relative.x*360./(1300.*host.k)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP: size_goal=maxf(1.5,size_goal/1.14)
		elif e.button_index==MOUSE_BUTTON_WHEEL_DOWN: size_goal=minf(44.,size_goal*1.14)
		elif e.double_click: turn_goal=roundf(turn_goal/360.)*360.
		redraw()

func typed(e:InputEventKey):
	if not ready_:
		if e.pressed and e.physical_keycode==KEY_ESCAPE and is_instance_valid(curtain): leaving=true      # the map is half built: it is left as soon as it stands
		if leaving: wait(curtain.part if is_instance_valid(curtain) else 1.,"Выхожу")
		return
	if e.physical_keycode==KEY_SPACE:
		if not e.echo: show_was(e.pressed)
		return
	if not e.pressed: return
	match e.physical_keycode:
		KEY_ESCAPE: if not e.echo: leave_()
		KEY_UP,KEY_DOWN: panel.step(-1 if e.physical_keycode==KEY_UP else 1)
		KEY_LEFT,KEY_RIGHT: if panel.chosen: nudge(-1. if e.physical_keycode==KEY_LEFT else 1.)
		KEY_ENTER,KEY_KP_ENTER: if not e.echo: keep()
# From the mark the arrows step past the place where the knob sticks to it.
func nudge(way:float):
	var id=panel.chosen
	var to=clampf(at(id)+way*.02,0.,1.)
	move(id,to)

func leave_():
	if busy: return
	if not same() and not (sheet==FIRST and untouched()) and not asked and saved!=JSON.stringify(recipe()):
		asked=true
		say("Не сохранено. Ещё раз Esc: выйти",4.)
		return
	await out_()

# ---------- every frame ----------
func _process(dt)->bool:
	if ready_: frame(dt)
	return false
func frame(dt:float):
	if busy: return
	size_*=pow(size_goal/size_,1.-exp(-dt*11.))
	if absf(size_/size_goal-1.)<.0005: size_=size_goal
	turn=lerpf(turn,turn_goal,1.-exp(-dt*16.))
	if absf(turn-turn_goal)<.01: turn=turn_goal
	stand(point_(),turn,size_)
	# the middle of the picture is the middle of what the strip leaves free
	world.cam.h_offset=(panel.units.x+EDGE)*host.k*.5*size_/root.size.y if panel and panel.visible else 0.
	if Time.get_ticks_msec()>said_till:
		said_till=INF
		asked=false
		line_.feed(null)
func stand(p:Vector2,turn_:float,high:float):
	put_tank(tank_,p,world.YAW+TURN+turn_)
	look(p,high,-35.,lerpf(Near[1],Far[1],clampf(inverse_lerp(log(Near[0]),log(Far[0]),log(high)),0.,1.)))

# ---------- saving ----------
# Two pictures without the panel, always the same way: by day, on the grass, the tank as it stands at the start, 1920x1080 on any screen, so that
# saved variants can be laid beside each other. Meanwhile the screen holds its last frame.
func keep():
	if busy or was: return
	busy=true
	redraw()
	await RenderingServer.frame_post_draw
	var still=CanvasLayer.new()
	still.layer=50
	var held=TextureRect.new()
	held.texture=ImageTexture.create_from_image(root.get_texture().get_image())
	still.add_child(held)
	root.add_child(still)
	var dark_=night
	if dark_: hours(false)
	sim.eye_at=grass_
	shine()
	var pictures=await shots()
	if dark_: hours(true)
	sim.eye_at=point_()
	shine()
	var n=store.next()
	var v=recipe()
	var plain_=JSON.stringify(v)
	v.name="pult_%02d"%n
	if sheet=="":                       # the sheets of the game are changed by and by: the variant keeps those it was seen with
		var own=store.keep([Store.HULL,Store.HULL+"_n"].map(func(f): return ProjectSettings.globalize_path("res://assets/textures/own/%s.png"%f)))
		if own: v.sheet=own
	v.shader=store.keep([ProjectSettings.globalize_path("res://vfx/own_tank.gdshader")])+"/own_tank.gdshader"
	v.pult=facts(n,dark_)
	var bad=store.save(n,v,pictures,"- %s | пульт | владелец сохранил вариант %d (%s, %s): %s"%[stamp(),n,{"green":"зелёный","cyan":"голубой","yellow":"жёлтый","purple":"фиолетовый"}[side],state_word(),(store.folder+"%02d.json"%n).trim_prefix(store.home).replace("/","\\")])
	still.queue_free()
	busy=false
	if bad: say("Не сохранено: "+bad if bad.begins_with("п") or bad.begins_with("не") else "Внимание: "+bad,8.)
	else:
		saved=plain_
		say("Сохранено, вариант %d"%n+("\nснимки сделаны днём, на траве" if night or ground=="road" else ""),4.)
	redraw()
	print("SHOT saved ",n," ",bad)
static func stamp()->String:
	var t=Time.get_datetime_dict_from_system()
	return "%02d.%02d %02d:%02d"%[t.day,t.month,t.hour,t.minute]

func facts(n:int,dark_:bool)->Dictionary:
	var sliders={}
	for q in Knobs.LIST: sliders[q.title]="нет в шейдере" if dead(q.id) and q.id!="sun" else {"стоит":snappedf(at(q.id),.001),"в игре":snappedf(mark_of(q.id),.001)}
	var sums={"own_tank.gdshader":FileAccess.get_md5("res://vfx/own_tank.gdshader"),"own_varyag2_m0.glb":FileAccess.get_md5("res://assets/models/hulls/own_varyag2_m0.glb")}
	var from=store.sets[sheet].sheet+"/" if sheet else "res://assets/textures/own/"
	for f in [Store.HULL+".png",Store.HULL+"_n.png"]: sums[f]=FileAccess.get_md5(from+f)
	if store.gun: for f in [Store.GUN+".png",Store.GUN+"_n.png"]: sums[f]=FileAccess.get_md5((from if sheet else store.gun.sheet+"/")+f)
	return {"номер":n,"время":Time.get_datetime_string_from_system(false,true),"набор":Store.LETTER[sheet] if sheet else "листы игры","солнце":sun_height(),"ползунки":sliders,"на экране было":{"земля":ground,"ночь":dark_},"md5":sums,
		"как посмотреть":"RTS_OWN_TANKS=1 RTS_PAINT=этот файл, --script rts/tests/own_paint.gd"}

# A view of its own with the settings of the window: the strip and the words are not in it and nothing has to be hidden.
func shots()->Array:
	var view=SubViewport.new()
	view.size=Vector2i(1920,1080)
	view.world_3d=root.world_3d
	view.msaa_3d=root.msaa_3d
	view.mesh_lod_threshold=root.mesh_lod_threshold
	view.use_debanding=root.use_debanding
	view.anisotropic_filtering_level=root.anisotropic_filtering_level
	view.positional_shadow_atlas_size=root.positional_shadow_atlas_size
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var eye=Camera3D.new()
	view.add_child(eye)
	eye.environment=world.cam.environment
	eye.cull_mask=world.cam.cull_mask
	world.cam.h_offset=0.
	var out=[]
	for q in [["close",Near],["usual",Far]]:
		stand(grass_,0.,q[1][0])
		eye.projection=world.cam.projection
		eye.size=world.cam.size
		eye.near=world.cam.near
		eye.far=world.cam.far
		eye.global_transform=world.cam.global_transform
		eye.make_current()
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		out.append([q[0],view.get_texture().get_image()])
	view.queue_free()
	return out
