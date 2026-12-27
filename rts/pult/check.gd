extends "res://rts/pult/pult.gd"
# The checks of the paint panel, everything by the mouse and the keys of a script (reports/204_пульт.md):
#   RTS_OWN_TANKS=1 RTS_PULT_OUT=folder RTS_PULT_DO=look,sweep,hand,speed RTS_PULT_SIZE=2560x1440 RTS_ENGINE='--script rts/pult/check.gd' auto/run.ps1 look     -> RTS_RUN_DIR/pult/*.png
#   look: frames without the panel to lay beside own_paint.gd, and the panel itself; sweep: both edges of every slider; hand: the mouse presses all there is,
#   saves three variants, leaves by Esc; speed: seconds of a frame
var to=""
func _initialize():
	to=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/pult/"
	DirAccess.make_dir_recursive_absolute(to)
	super()

func rest(n:=8): for i in n: await process_frame
func picture_(name:String):
	await rest()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(to+name+".png")
func bare(on:bool):
	for q in [panel,hint]: q.visible=not on
	line_.modulate.a=0. if on else 1.

func opened():
	if OS.has_environment("RTS_PULT_SIZE"):
		var q=OS.get_environment("RTS_PULT_SIZE").split("x")
		ok("the screen is "+str(root.size),root.size==Vector2i(int(q[0]),int(q[1])))
	for what in OS.get_environment("RTS_PULT_DO").split(",",false):
		print("SHOT part ",what)
		await call("do_"+what)
	print("END PASS ",passed," BAD ",failed)
	if ready_: await preload("res://rts/farewell.gd").leave(self)

func settle(): 
	size_=size_goal
	turn=turn_goal
	await rest(3)

func do_look():
	await picture_("start")
	back_all()
	line_.feed(null)
	await picture_("panel")
	bare(true)
	size_goal=Near[0]
	await settle()
	var words=[recipe()]
	await picture_("game_ladder")
	come(false)
	await settle()
	await picture_("game_far")
	size_goal=Near[0]
	await settle()
	for k in store.KEYS:
		take(k)
		await picture_("set%s_ladder"%k)
		words.append(recipe())
	for i in words.size(): words[i].name="game" if i==0 else "set"+store.KEYS[i-1]
	FileAccess.open(to+"recipes.json",FileAccess.WRITE).store_string(JSON.stringify(words,"",false,true))
	back_all()
	come(true)
	await settle()
	bare(false)
	line_.feed(null)
	for k in store.KEYS:
		take(k)
		await picture_("panel_"+k)
	come(false)
	await settle()
	await picture_("panel_far")
	stand_on("road")
	await picture_("panel_road")
	dark(true)
	await picture_("panel_road_night")
	come(true)
	await settle()
	await picture_("panel_night")
	dark(false)
	stand_on("grass")
	fresh()

# The hand begins with a fresh panel: look and text leave it as they found it.
func fresh():
	back_all()
	put_on(FIRST)
	wear()
	line_.feed(null)

func do_sweep():
	take("A")
	size_goal=Near[0]
	await settle()
	bare(true)
	await picture_("sweep_mid")
	for q in Knobs.LIST:
		for e in [0.,1.]:
			move(q.id,e)
			await picture_("sweep_%s_%d"%[q.id,int(e)])
		home(q.id)
	await picture_("sweep_end")
	for c in ["cyan","yellow","purple"]:
		turn_side(c)
		for q in ["hue","rich","light"]:
			for e in [0.,1.]:
				move(q,e)
				await picture_("sweep_%s_%s_%d"%[c,q,int(e)])
			home(q)
	for c in ["green","cyan","yellow","purple"]:
		turn_side(c)
		for e in [0.,1.]:
			for q in Knobs.LIST: move(q.id,e)
			await picture_("all_%s_%d"%[c,int(e)])
			for q in Knobs.LIST: ok("the edge is a hundred: "+q.id,q.id=="sun" or told(q.id) in ["как в игре","+100","−100"],told(q.id))
	turn_side("green")
	back_all()
	bare(false)

# ---------- the hand ----------
func hand_(at_:Vector2,button:=0,down:=false,twice:=false,held:=0,by:=Vector2.ZERO):
	var e
	if button:
		e=InputEventMouseButton.new()
		e.button_index=button
		e.pressed=down
		e.double_click=twice
	else:
		e=InputEventMouseMotion.new()
		e.relative=by
	e.button_mask=held
	e.position=at_
	e.global_position=at_
	root.push_input(e)
	await rest(2)
func spot_(id:String,part:=.5)->Vector2:
	var z=panel.zone_of(id)
	if z==null:
		ok("zone "+id,false)
		return Vector2(-9,-9)
	var r:Rect2=z.rect
	return panel.position+(Vector2(r.position.x+13+(r.size.x-26)*part,r.get_center().y) if id.begins_with("s:") else r.get_center())*host.k
func press_(id:String):
	var a=spot_(id)
	await hand_(a)
	await hand_(a,MOUSE_BUTTON_LEFT,true)
	await hand_(a,MOUSE_BUTTON_LEFT,false)
func pull_(id:String,from:float,till:float):
	var a=spot_("s:"+id,from)
	await hand_(a)
	await hand_(a,MOUSE_BUTTON_LEFT,true)
	for i in 5: await hand_(spot_("s:"+id,lerpf(from,till,(i+1)/5.)),0,false,false,MOUSE_BUTTON_MASK_LEFT)
	await hand_(spot_("s:"+id,till),MOUSE_BUTTON_LEFT,false)
func tap_(code:int,down:=true,up:=true):
	for d in [true,false]:
		if (d and not down) or (not d and not up): continue
		var e=InputEventKey.new()
		e.physical_keycode=code
		e.keycode=code
		e.pressed=d
		root.push_input(e)
		await rest(2)
func wait_saved():
	for i in 200:
		await process_frame
		if not busy: break
	await rest(3)

func do_hand():
	ok("starts with the green of the owner",sheet==FIRST and state_word()=="набор В" and mats[0].get_shader_parameter("team").to_html(false)==store.sets.V.green,mats[0].get_shader_parameter("team").to_html(false))
	await press_("back")
	ok("all back: as in the game",same() and state_word()=="всё как в игре")
	for q in Knobs.LIST:
		if dead(q.id): 
			await pull_(q.id,.5,.9)
			ok("a dead slider stays: "+q.id,absf(at(q.id)-mark_of(q.id))<.001)
			continue
		var m=mark_of(q.id)
		var goal=.8 if m<.7 else .3
		await pull_(q.id,m,goal)
		ok("pulled "+q.id,absf(at(q.id)-goal)<.02,"%.3f of %.3f"%[at(q.id),goal])
		var n=numbers()
		ok("reached the paint "+q.id,mats.all(func(x): return x.get_shader_parameter("team").to_html(false)==paints[side].hex and n.keys().all(func(k): return is_equal_approx(float(x.get_shader_parameter(k)),n[k]))))
		var a=spot_("s:"+q.id,goal)
		await hand_(a,MOUSE_BUTTON_LEFT,true)
		await hand_(a,MOUSE_BUTTON_LEFT,false)
		await hand_(a,MOUSE_BUTTON_LEFT,true,true)
		await hand_(a,MOUSE_BUTTON_LEFT,false)
		ok("two clicks bring it home "+q.id,at(q.id)==m)
	ok("all is as in the game again",same())
	for k in store.KEYS:
		await press_("set"+k)
		if store.sets[k].ok:
			ok("set "+k,sheet==k and paints.green.hex==store.sets[k].green and state_word()=="набор "+Store.LETTER[k],state_word())
			for q in ["hue","rich","light"]: ok("far from the edges: %s of %s"%[q,k],at(q)>.04 and at(q)<.96,"%.2f"%at(q))
		else: ok("a set that is not there does nothing: "+k,sheet=="" and line_.visible,line_.data.text if line_.data else "")
	await picture_("hand_sets")
	for c in ["cyan","yellow","purple","green"]:
		await press_("side"+c)
		ok("side "+c,side==c and mats[0].get_shader_parameter("team").to_html(false)==paints[c].hex)
		if c!="green": await picture_("hand_"+c)
	await press_("viewfar")
	ok("from the usual height",size_goal==Far[0])
	await press_("viewroad")
	ok("on the road",ground=="road")
	await press_("viewnight")
	ok("by night",night and dead("sun")!="")
	await picture_("hand_night")
	await press_("viewday")
	await press_("viewgrass")
	await press_("viewnear")
	ok("back by day on the grass, near",not night and ground=="grass" and near() and dead("sun")=="")
	# the tank under the mouse
	var c_=Vector2(root.size)*Vector2(.35,.5)
	await hand_(c_,MOUSE_BUTTON_LEFT,true)
	for i in 5: await hand_(c_+Vector2(40*(i+1),0),0,false,false,MOUSE_BUTTON_MASK_LEFT,Vector2(40,0))
	await hand_(c_+Vector2(200,0),MOUSE_BUTTON_LEFT,false)
	ok("the mouse turns the tank",absf(turn_goal-200.*360./(1300.*host.k))<.5,"%.1f"%turn_goal)
	var was_=size_goal
	await hand_(c_,MOUSE_BUTTON_WHEEL_UP,true)
	await hand_(c_,MOUSE_BUTTON_WHEEL_UP,false)
	ok("the wheel comes nearer",size_goal<was_)
	await settle()
	await pull_("volume",.5,.9)
	await picture_("hand_turned")
	# as it was, by the button and by the space bar
	var a=spot_("was")
	await hand_(a)
	await hand_(a,MOUSE_BUTTON_LEFT,true)
	ok("held: the game is seen",was and mats[0].get_shader_parameter("wall") in [null,game.get("wall")])
	await picture_("hand_was")
	await hand_(a,MOUSE_BUTTON_LEFT,false)
	ok("let go: the own one again",not was and absf(knobs.volume-.9)<.02)
	await tap_(KEY_SPACE,true,false)
	ok("space held",was)
	await tap_(KEY_SPACE,false,true)
	ok("space let go",not was)
	await tap_(KEY_SPACE,true,false)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok("another window while space is held: the own one again",not was and panel.held=="")
	await press_("back")
	ok("all back",same())
	# three variants by the button, the last by a key
	var first=store.next()
	await press_("setA")
	await pull_("volume",.5,.85)
	await pull_("hue",mark_of("hue"),.35)
	await press_("save")
	await wait_saved()
	await picture_("hand_saved")
	await press_("setB")
	await press_("sideyellow")
	await pull_("sun",mark_of("sun"),.2)
	await pull_("edges",.5,.8)
	await pull_("light",at("light"),.55)
	await press_("viewnight")
	await press_("viewroad")
	await press_("save")
	await wait_saved()
	ok("told that the pictures are by day","днём" in line_.data.text)
	await picture_("hand_saved_night")
	ok("the night stays after saving",night and ground=="road")
	await press_("viewday")
	await press_("viewgrass")
	await press_("back")
	await press_("sidepurple")
	await pull_("gloss",.5,.95)
	await pull_("joints",.5,.9)
	await pull_("rich",mark_of("rich"),.6)
	await tap_(KEY_DOWN)
	await tap_(KEY_UP)
	var chosen=panel.chosen
	var before=at(chosen)
	await tap_(KEY_LEFT)
	ok("an arrow moves the chosen slider",at(chosen)<before,chosen)
	await tap_(KEY_ENTER)
	await wait_saved()
	for i in 3: ok("files of variant %d"%(first+i),["%02d.json","%02d_close.jpg","%02d_usual.jpg"].all(func(n): return FileAccess.file_exists(store.folder+n%(first+i))))
	ok("three lines for the coordinator",FileAccess.get_file_as_string(store.inbox).count("| пульт |")>=3)
	await pull_("volume",.5,.1)
	await tap_(KEY_ESCAPE)
	ok("Esc asks first when something is not saved",ready_ and asked)
	await picture_("hand_ask")
	print("END PASS ",passed," BAD ",failed)
	await tap_(KEY_ESCAPE)
	while true: await process_frame

func do_speed():
	for q in ["near","far"]:
		come(q=="near")
		await settle()
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		await rest(60)
		var card=[]
		var all=[]
		var last=Time.get_ticks_usec()
		for i in 600:
			if i%2: move("volume",.2+.6*(i%120)/120.)      # a slider goes all the time
			await process_frame
			var now=Time.get_ticks_usec()
			all.append((now-last)/1000.)
			last=now
			card.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		all.sort()
		card.sort()
		print("T speed ",q," ",root.size," frame ms: middle ",snappedf(all[300],.01)," worst of 100 ",snappedf(all[594],.01),", card ms ",snappedf(card[300],.01),", frames a second ",roundi(1000./all[300]))
	home("volume")
	print("T memory MB: own ",OS.get_static_memory_usage()/1048576,", card ",roundi(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.),", pictures ",roundi(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1048576.))

# Every word of the strip: whole, inside of the plate, over no other word, no smaller than 11 points of the screen.
func words_of(title:String):
	await rest()
	var bad=[]
	var list=panel.texts
	for i in list.size():
		var r:Rect2=list[i][0]
		if "…" in list[i][1] and list[i][1]!="Сохраняю…": bad.append("cut "+list[i][1])
		if not Rect2(8,8,panel.units.x-16,panel.units.y-16).encloses(r): bad.append("outside "+list[i][1])
		if r.size.y*host.k/.84<10.9: bad.append("small "+list[i][1])
		for j in i: if r.grow(-.5).intersects(list[j][0].grow(-.5)): bad.append(list[i][1]+" over "+list[j][1])
	for m in RegEx.create_from_string("[A-Za-z]{2,}").search_all(" ".join(list.map(func(t): return t[1]))): bad.append("not Russian "+m.get_string())
	var b=Rect2(panel.position,panel.size)
	if not Rect2(Vector2.ZERO,Vector2(root.size)).encloses(b): bad.append("the strip leaves the screen")
	ok("words: "+title+" "+str(root.size),bad.is_empty(),"%d words %s"%[list.size(),bad])

func do_text():
	await words_of("at the start")
	await picture_("text_start")
	back_all()
	line_.feed(null)
	await words_of("as in the game")
	await picture_("text")
	if store.sets.B.ok: take("B")
	turn_side("purple")
	for q in Knobs.LIST: move(q.id,.13)
	dark(true)
	stand_on("road")
	await words_of("all turned, night")
	await picture_("text_night")
	dark(false)
	stand_on("grass")
	show_was(true)
	await words_of("the game held")
	await picture_("text_was")
	show_was(false)
	for i in store.KEYS: if not store.sets[i].ok:
		await press_("set"+i)
		ok("a set that is not there does nothing: "+i,sheet=="" and line_.visible and line_.data!=null,line_.data.text if line_.data else "")
	await picture_("text_refuse")
	back_all()

# Esc while the map loads: RTS_PULT_ESC=1.
func wait(part:float,text:String):
	super(part,text)
	if part>.3 and not leaving and OS.has_environment("RTS_PULT_ESC"):
		var e=InputEventKey.new()
		e.physical_keycode=KEY_ESCAPE
		e.pressed=true
		root.push_input(e)
		ok("Esc is heard while loading",leaving)

# One variant by the button into the folder the panel really has (RTS_PULT_INBOX keeps the line out of docs/inbox.md).
func do_save():
	var n=store.next()
	await press_("save")
	await wait_saved()
	ok("saved into "+store.folder,["%02d.json","%02d_close.jpg","%02d_usual.jpg"].all(func(f): return FileAccess.file_exists(store.folder+f%n)),str(n))
