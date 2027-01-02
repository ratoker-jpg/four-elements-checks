extends SceneTree
# Headless check of the hangar and of what the player has earned: auto/run.ps1 check_hangar
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Profile=preload("res://rts/ui/profile.gd")
const Options=preload("res://rts/ui/options.gd")
const Hangar=preload("res://rts/ui/menu/hangar.gd")
const Look=preload("res://rts/ui/skin.gd")
var shell
var h
var p
var passed=0
var failed=0
func _initialize(): go.call_deferred()
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func wait(n:=2): for i in n: await process_frame
# The hangar lives by its own steps: a second of it does not take a second here.
func live(s:float):
	for i in int(s*60.): h._process(1./60.)
	await process_frame
func move_to(at:Vector2):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	root.push_input(e,true)
func button(at:Vector2,index:int,down:bool):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=index
	e.pressed=down
	root.push_input(e,true)
func spot(id:String)->Vector2:
	var z=p.zone_of(id)
	return z.rect.get_center()*p.k() if z else Vector2.INF
func press(id:String):
	var at=spot(id)
	if not at.is_finite():
		ok("no zone "+id,false)
		return
	move_to(at)
	button(at,MOUSE_BUTTON_LEFT,true)
	button(at,MOUSE_BUTTON_LEFT,false)
	await wait()
func on(part:String)->Vector2:
	var b=h.bench.boxes[part]
	var n=h.bench.tank.visual if part=="hull" else h.bench.tank.turret
	return h.cam.unproject_position(n.global_transform*(b.get_center()+Vector3(0,b.size.y*(-.2 if part=="hull" else .3),0)))
func drag(from:Vector2,by:Vector2):
	await live(.05)
	move_to(from)
	button(from,MOUSE_BUTTON_LEFT,true)
	await live(.05)
	for i in 8:
		move_to(from+by*(i+1)/8.)
		await live(.02)
	await live(.4)
	button(from+by,MOUSE_BUTTON_LEFT,false)
# The living numeral over the gate: the element under the mouse wakes, the others rest; its clocks never jump.
func living():
	var L=h.Living
	var right=[]
	for i in 4:
		var q=[Vector2(.42,.34),Vector2(.30,.64),Vector2(.66,.30),Vector2(.74,.66)][i]
		if L.at(q)!=i: right.append("map %d"%i)
		var was=h.logo.living.clocks
		for k in 30:
			move_to(h.cam.unproject_position(h.logo.plane.global_transform*Vector3((q.x-.5)*1.27,(.5-q.y)*1.27,0)))
			await live(.05)
		var a=h.logo.living.alive
		if h.logo.living.over!=i or a[i]<.9 or range(4).any(func(n): return n!=i and a[n]>.2): right.append("mouse %d %s"%[i,a])
		for n in 4: if h.logo.living.clocks[n]<was[n]: right.append("clock %d"%n)
	ok("each element of the numeral wakes under the mouse, alone",right.is_empty(),str(right))
	ok("beside the numeral nothing wakes",L.at(Vector2(.05,.1))==-1 and L.at(Vector2(.9,.9))==-1 and L.at(Vector2(1.4,.5))==-1)
	ok("the pictures of the logo take less than 8 MB",L.weight()<8.,"%.1f"%L.weight())
	move_to(Vector2(5,5))
	await live(2.)
	# the bar of the loading wakes them in turn
	var order=[]
	shell.awake=0.
	for part in [.0,.27,.52,.77,1.]:
		p.loading.part=part
		for k in 40: shell.kindle(.05)
		var lit=shell.living.material.get_shader_parameter("lit")
		order.append(range(4).filter(func(n): return lit[n]>.95).size())
	ok("the loading wakes the elements one after another",order==[0,1,2,3,4],str(order))
	p.loading.part=0.
func aim(yaw:float,up:=0.):
	h.bench.touched=true
	h.used=true
	h.bench.tank.turret.rotation=Vector3(up,wrapf(yaw-h.bench.tank.rotation.y,-PI,PI),0)

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	profile_()
	Hangar.with_trophies=true         # the wall is put aside in the game, its checks go on
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	h=shell.scene
	p=shell.screens
	await wait(4)
	await live(2.)
	await living()
	await lamps_()
	await turning()
	await parts()
	await guns()
	await own_gun()
	await wall()
	await round_trip()
	await aside()
	print("END PASS ",passed," BAD ",failed)
	quit()

# Three words, a row of small keys; the arrows reach all of them, and at any size of the window nothing lies on anything (428).
func tap(code:int):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=down
		root.push_input(e,true)
	await process_frame
func menu_():
	var words=["play","replays","lessons"]
	var tools=["settings","news","quit"]
	ok("three words, three small keys",h.signs.keys()==words and h.TOOLS.map(func(q): return q[0])==tools and p.items().map(func(q): return q[0])==words+tools)
	move_to(Vector2(1400,20))
	await live(.3)
	var seen=[]
	for i in 6:
		await tap(KEY_DOWN)
		await live(.05)
		seen.append(h.under_keys(p))
		if seen[-1]!=h.hover and i<3: seen.append("dark "+seen[-1])
	ok("down goes through all six",seen==words+tools,str(seen))
	await tap(KEY_LEFT)
	var a=h.under_keys(p)
	await tap(KEY_RIGHT)
	await tap(KEY_RIGHT)
	var b=h.under_keys(p)
	await tap(KEY_UP)
	ok("left, right inside the row, up out of it to the words",a=="news" and b=="quit" and h.under_keys(p)=="lessons",str([a,b,h.under_keys(p)]))
	# every page opens with Enter and gives back with Esc
	var lost=[]
	for i in 5:
		p.open("menu")
		for k in i+1: await tap(KEY_DOWN)
		await tap(KEY_ENTER)
		var there=p.page
		await tap(KEY_ESCAPE)
		if there!=["setup","replays","lessons","settings","news"][i] or p.page!="menu": lost.append([i,there,p.page])
	ok("Enter opens each page, Esc comes back",lost.is_empty(),str(lost))
	# the keys are the second leaf of the settings
	p.act("settings")
	await wait()
	await press("keys")
	var leaf=p.page
	await tap(KEY_LEFT)
	var back=p.page
	await tap(KEY_TAB)
	ok("settings: the leaf of the keys by the mouse, the arrows and Tab",leaf=="keys" and back=="settings" and p.page=="keys",str([leaf,back,p.page]))
	await tap(KEY_ESCAPE)
	ok("one Esc from the keys leads to the menu",p.page=="menu",p.page)
	var bad=[]
	for size in [Vector2i(1280,720),Vector2i(1024,768),Vector2i(1680,1050),Vector2i(1920,1080),Vector2i(2560,1080)]:
		for fresh in [true,false]:
			shell.profile.news="" if fresh else p.PageNews.News.releases()[0].id
			root.size=size
			await wait(3)
			await live(.4)
			var screen=Rect2(Vector2.ZERO,p.units)
			var list=(words+tools+["bench","fire"]).map(func(id): return p.zone_of(id))
			for i in list.size():
				if list[i]==null or not screen.grow(-8).encloses(list[i].rect): bad.append("%s %s off the screen"%[size,i])
				for k in i: if list[i] and list[k] and list[i].rect.intersects(list[k].rect): bad.append("%s %s over %s"%[size,list[i].id,list[k].id])
			# the words end before the hull
			var box=h.bench.boxes.hull
			var left=INF
			for c in 8: left=minf(left,h.cam.unproject_position(h.bench.tank.visual.global_transform*box.get_endpoint(c)).x)
			for id in words: if p.zone_of(id).rect.end.x*p.k()>left: bad.append("%s %s on the tank"%[size,id])
			for q in p.texts: if not screen.encloses(q[0]): bad.append("%s %s is cut"%[size,q[1]])
	ok("five sizes of the window, with and without news: all apart and whole",bad.is_empty(),str(bad.slice(0,8)))
	root.size=Vector2i(1920,1080)
	await wait(3)
	move_to(Vector2(5,5))
	await live(.3)

func turning():
	h.used=true
	await live(5.)                  # the gun, not aimed by hand yet, comes back from the word it looked at
	h.bench.tank.rotation.y=-.6
	await live(.1)
	var t=h.bench.tank
	var hull=t.rotation.y
	var gun=t.turret.rotation.y
	await drag(on("hull"),Vector2(200,0))
	ok("pulling the hull turns the hull",absf(angle_difference(hull,t.rotation.y))>.8 and absf(angle_difference(gun,t.turret.rotation.y))<.02,"%.2f, gun %.2f"%[angle_difference(hull,t.rotation.y),angle_difference(gun,t.turret.rotation.y)])
	hull=t.rotation.y
	gun=t.turret.rotation.y
	await drag(on("gun"),Vector2(-160,-90))
	ok("pulling the gun turns the gun only, and lifts it",absf(angle_difference(gun,t.turret.rotation.y))>.5 and absf(angle_difference(hull,t.rotation.y))<.02 and t.turret.rotation.x>.15,"%.2f up %.2f"%[angle_difference(gun,t.turret.rotation.y),t.turret.rotation.x])
	await drag(on("gun"),Vector2(0,-900) if false else Vector2(0,-300))
	await drag(on("gun"),Vector2(0,-300))
	ok("not above what the model allows",t.turret.rotation.x<=deg_to_rad(h.Bench.UP)+.001,"%.1f"%rad_to_deg(t.turret.rotation.x))
	gun=t.turret.rotation.y
	await drag(Vector2(1740,840),Vector2(100,0))
	ok("the empty place turns the gun",absf(angle_difference(gun,t.turret.rotation.y))>.3)
	var far=h.zoom_to
	for i in 4:
		button(Vector2(1200,600),MOUSE_BUTTON_WHEEL_UP,true)
		button(Vector2(1200,600),MOUSE_BUTTON_WHEEL_UP,false)
	await live(1.)
	ok("the wheel brings nearer",h.zoom<far-.15,"%.2f"%h.zoom)
	h.zoom_to=1.
	await live(1.)

# After they have come up the lamps burn evenly, whatever the player points at.
func lamps_():
	for word in ["","lessons"]:
		move_to(spot(word) if word else Vector2(1400,20))
		await live(2.5)
		var low=h.hall.lamps.map(func(q): return q[0].light_energy)
		var high=low.duplicate()
		var glow=[h.signs.lessons.glow,h.signs.lessons.glow]
		for i in 120:
			h._process(1./60.)
			for k in low.size():
				low[k]=minf(low[k],h.hall.lamps[k][0].light_energy)
				high[k]=maxf(high[k],h.hall.lamps[k][0].light_energy)
			glow=[minf(glow[0],h.signs.lessons.glow),maxf(glow[1],h.signs.lessons.glow)]
		var worst=0.
		for k in low.size(): worst=maxf(worst,high[k]-low[k])
		ok("the lamps burn evenly"+(", a word pointed at" if word else ""),worst<.001 and low.min()>0. and glow[1]-glow[0]<.01 and (word=="" or h.hover==word),"%d lamps, %.5f, word %.3f"%[low.size(),worst,glow[1]-glow[0]])
	# a word brightens in one go
	move_to(Vector2(1400,20))
	await live(2.)
	move_to(spot("replays"))
	var was=0.
	var back=0
	for i in 60:
		h._process(1./60.)
		if h.signs["replays"].glow<was-.0001: back+=1
		was=h.signs["replays"].glow
	ok("a word brightens without a tremble",back==0 and was>.9,"%d steps back"%back)
	move_to(Vector2(1400,20))
	await live(1.)

func parts():
	ok("the strip is closed at first",h.wide==0. and p.zone_of("kit:gun:railgun")==null and p.zone_of("bench")!=null)
	await press("bench")
	await live(.6)
	ok("the button opens it",h.wide==1. and p.zone_of("kit:gun:railgun")!=null)
	var tight=[]
	for size in [Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=size
		await wait(3)
		await live(.3)
		for id in Tank.HULLS+Tank.TURRETS:
			var zone=p.zone_of(("kit:hull:" if id in Tank.HULLS else "kit:gun:")+id)
			var title=preload("res://rts/names.gd").of(id)
			var text=p.texts.filter(func(t): return t[1]==title)
			if zone==null or text.is_empty() or not text.any(func(t): return zone.rect.grow_individual(-1,0,-1,0).encloses(t[0])): tight.append("%s %d"%[title,size.y])
	root.size=Vector2i(1920,1080)
	await wait(3)
	await live(.3)
	ok("the Russian names fit their tiles, 720 and 1080",tight.is_empty(),str(tight))
	var bad=[]
	for hull in Tank.HULLS:
		await press("kit:hull:"+hull)
		await live(.6)
		if h.bench.tank.hull_type!=hull or not h.bench.ready_(): bad.append(hull)
	for gun in Tank.TURRETS:
		await press("kit:gun:"+gun)
		await live(.6)
		if h.bench.tank.turret_type!=gun: bad.append(gun)
	for m in 4:
		await press("kit:mod:%d"%m)
		await live(.6)
		if h.bench.tank.hull_mod!=m or h.bench.tank.turret_mod!=m: bad.append("M%d"%m)
	ok("7 hulls, 10 guns, 4 levels by the buttons",bad.is_empty(),str(bad))
	for f in Look.FACTIONS:
		await press("kit:side:"+f)
		await live(.6)
		if h.bench.tank.faction_color!=f or shell.lobby.mine()!=f or Look.own()!=Look.COATS[f] or h.hall.coat!=Look.COATS[f]: bad.append(f)
	ok("4 sides: the tank, the hall and the setup page",bad.is_empty(),str(bad))
	ok("the seats of the others keep to different colours",shell.lobby.seats.map(func(q): return q.faction).all(func(f): return shell.lobby.seats.filter(func(q): return q.faction==f).size()==1))
	await wait(3)
	ok("no old tanks are left",h.bench.get_children().filter(func(n): return n is Tank and not n.is_queued_for_deletion()).size()==1)
	await press("bench")
	move_to(Vector2(20,900))
	await live(1.)
	ok("and closes",h.wide==0.)
	# kept between runs
	var o=Options.new()
	o.hull="mammoth"
	o.gun="ricochet"
	o.mod=1
	o.faction="yellow"
	o.save()
	var q=Options.new()
	q.load_file()
	ok("the choice is kept",[q.hull,q.gun,q.mod,q.faction]==["mammoth","ricochet",1,"yellow"])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.FILE))
	var fresh=Options.new()
	ok("the menu of a new player opens on our M1",[fresh.hull,fresh.gun,fresh.mod]==["wasp","smoky",1])
	# a file of before this default (no "kit" in it), then one of a choice made since
	var told=[]
	for q_ in [["viking","thunder",3,false],["mammoth","ricochet",3,false],["wasp","smoky",0,false],["viking","thunder",3,true]]:
		var c=ConfigFile.new()
		for n in 3: c.set_value("game",["hull","gun","mod"][n],q_[n])
		if q_[3]: c.set_value("game","kit",Options.KIT)
		c.save(Options.FILE)
		var back=Options.new()
		back.load_file()
		told.append([back.hull,back.gun,back.mod])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.FILE))
	ok("the old M3 of the start gives way once",told[0]==["wasp","smoky",1],str(told[0]))
	ok("another tank of his stays, only M3 goes down to M1",told[1]==["mammoth","ricochet",1],str(told[1]))
	ok("a choice of another level stays whole",told[2]==["wasp","smoky",0],str(told[2]))
	ok("M3 chosen since stays",told[3]==["viking","thunder",3],str(told[3]))

func guns():
	h.change({"hull":"hunter","mod":3,"side":"green"})
	await live(.8)
	var b=h.bench
	b.tank.rotation.y=-.35
	var bad=[]
	var told=[]
	for g in Tank.TURRETS:
		h.change({"gun":g})
		await live(.8)
		aim(-.954,.03)
		b.shots_fired=0
		b.met.clear()
		var before=b.marks.size()
		var kicked=0.
		h.fire_right=true
		for i in 260:
			h._process(1./60.)
			b.fx._process_inner(1./60.)
			aim(-.954,.03)
			kicked=maxf(kicked,maxf(absf(b.tank.pitch),b.off.length()))
			if b.shots_fired and b.met: break
		h.fire_right=false
		await live(.3)
		for i in 40: b.fx._process_inner(1./60.)
		told.append("%s %s %.3f"%[g,(b.met[0] if b.met else "-"),kicked])
		if b.shots_fired==0 or b.met.is_empty() or b.met[0]!="range" or b.marks.is_empty(): bad.append(g)
	ok("10 guns hit the plate and leave a mark",bad.is_empty(),"wrong %s; %s"%[bad,", ".join(told)])
	# recoil is the tank's own
	h.change({"gun":"thunder"})
	await live(.8)
	aim(-.954)
	h.fire_right=true
	var most=0.
	for i in 60:
		h._process(1./60.)
		most=maxf(most,b.off.length())
	h.fire_right=false
	ok("the shot pushes the tank back",most>.01,"%.3f m"%most)
	await live(2.)
	ok("and the stand brings it home",b.off.length()<.005)
	# the gate
	h.gate_until=-1.
	await live(1.5)
	var from=Vector3(0,1.2,0)
	ok("the closed gate stops a shell",b.trace(from,Vector3(0,0,-1),60.).name=="gate")
	aim(0.,.03)
	h.fire_right=true
	await live(.2)
	h.fire_right=false
	ok("aiming at it opens it",h.gate_until>h.t)
	await live(1.6)
	var far=b.trace(from,Vector3(0,.02,-1).normalized(),60.)
	ok("through the open gate it goes far",far.name=="" or far.d>20.,str(far))
	# ricochet leaves more than one mark by one shell
	h.change({"gun":"ricochet"})
	await live(.8)
	b.met.clear()
	aim(-1.9,.42)
	b.launch()
	for i in 90: b.step(1./60.)
	ok("Ricochet goes from wall to wall",b.met.size()>1,str(b.met))
	for m in b.marks: m.since-=100.
	await live(.1)
	ok("marks fade away",b.marks.is_empty())

func wall():
	var f=shell.profile
	f.got=["crest_green","barrel","plate","lamp","crossed","tracks"]
	f.shelf.fill("")
	f.shelf[0]="crest_green"
	h.wall.renew()
	await press("wall")
	await live(1.6)
	ok("the wall of trophies turns to the player",h.trophies and h.near>.95 and p.zone_of("place:3")!=null and p.zone_of("play")==null)
	await press("place:3")
	await press("trophy:barrel")
	ok("a trophy is hung where the player says",f.shelf[3]=="barrel" and h.wall.places[3].thing!=null)
	await press("place:5")
	await press("trophy:barrel")
	ok("it moves",f.shelf[5]=="barrel" and f.shelf[3]=="" and h.wall.places[3].thing==null)
	await press("trophy:barrel")
	ok("and is taken down",not "barrel" in f.shelf)
	await press("trophy:crest_cyan")
	ok("what is not earned does not hang",not "crest_cyan" in f.shelf)
	for t in ["plate","lamp","crossed","tracks"]: await press("trophy:"+t)
	ok("the rest find free places",f.shelf.filter(func(t): return t!="").size()==5,str(f.shelf))
	await press("wall:back")
	await live(1.6)
	ok("and back to the tank",not h.trophies and h.near<.05 and p.zone_of("play")!=null)

func life_of(m)->Vector4:
	var v=m.get_instance_shader_parameter(&"life")
	return v if v!=null else Vector4.ZERO
# Our own gun on the stand (273): lifted by hand it turns on its axle, the turret stays on the ring; after a shot the
# barrel comes back. What the video card is told is read from the parts themselves.
func own_gun():
	# a public copy carries boxes in place of our models and none of their numbers: there is nothing to tilt
	if not FileAccess.file_exists("res://assets/models/turrets/own_gvozd_m0.json"):
		print("  our own guns are not here: not checked")
		return
	var had:=Tank.own_models
	Tank.own_models=true
	for g in [["smoky",0],["smoky",1],["railgun",0],["railgun",1]]:
		h.change({"hull":"wasp","gun":g[0],"mod":g[1]})
		await live(.9)
		var b=h.bench
		var t=b.tank
		var name_="%s M%d"%g
		if not t.turret_file.begins_with("own_"):
			ok("our own %s is on the stand"%name_,false,t.turret_file)
			continue
		var turret=t.meshes.filter(func(m): return t.turret.is_ancestor_of(m))
		var told=func(): return turret.map(life_of)
		aim(-.954,deg_to_rad(b.UP))
		await live(.2)
		ok("own %s lifted by hand: the picture is told the tilt"%name_,not turret.is_empty() and told.call().all(func(v): return absf(v.x-t.turret.rotation.x)<.001),"%.3f of %.3f"%[told.call()[0].x,t.turret.rotation.x])
		var shot=b.shots_fired
		b.held=true
		for i in 420:
			b.step(1./60.)
			if b.shots_fired>shot: break
		b.held=false
		var kicked:float=told.call()[0].y
		ok("own %s: the shot throws the barrel back"%name_,b.shots_fired>shot and kicked>.2,"%.2f, shots %d"%[kicked,b.shots_fired-shot])
		for i in 90: b.step(1./60.)
		ok("own %s: and it comes back"%name_,told.call().all(func(v): return v.y<.001),"%.2f"%told.call()[0].y)
		aim(-.954,0.)
		await live(.2)
		ok("own %s lowered again: told so"%name_,told.call().all(func(v): return absf(v.x)<.001),"%.3f"%told.call()[0].x)
	Tank.own_models=had
	h.change({"hull":"hunter","gun":"thunder","mod":3})
	await live(.9)

# As the player has it now: no wall, no button, nothing about trophies after a match.
func aside():
	Hangar.with_trophies=false
	shell.scene.finish()
	shell.scene=null
	await wait(3)
	shell.open_menu()
	h=shell.scene
	await wait(3)
	await live(2.)
	ok("the flag is off: no things, no places, no button",h.wall.places.is_empty() and p.zone_of("wall")==null and p.zone_of("bench")!=null and p.zone_of("fire")!=null)
	await menu_()
	await living()
	await lamps_()
	h.show_wall(true)
	ok("and no way to the wall",not h.trophies)
	ok("the picture has the true size of the window",h.view.size==root.size and h.picture.size==Vector2(root.size),str(h.view.size))
	await shell.begin()
	await wait(4)
	shell.profile.got.clear()
	shell.finish(true,"Проверка")
	await wait(2)
	ok("the profile counts on in silence","crest_green" in shell.profile.got and not p.texts.any(func(t): return "Новый трофей" in t[1]))
	shell.open_menu()
	await wait(3)

# Into a match and back: nothing is left behind.
func round_trip():
	shell.lobby.preset("1x1")
	var was=[]
	for i in 3:
		shell.scene.finish()
		shell.scene=null
		await wait(3)
		shell.open_menu()
		await wait(3)
		was.append(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	ok("the hangar itself leaves nothing",was[2]==was[0],str(was))
	var nodes=[]
	for i in 3:
		await shell.begin()
		await wait(4)
		if i==1: for id in Node.get_orphan_node_ids(): print("  lost ",instance_from_id(id)," ",instance_from_id(id).mesh," ",instance_from_id(id).material_override.shader.resource_path if instance_from_id(id) is MeshInstance3D and instance_from_id(id).material_override is ShaderMaterial else "")
		if i==0: ok("the hangar is put away for the match",shell.scene==null and not root.disable_3d)
		shell.open_menu()
		await wait(6)
		nodes.append([root.find_children("*","",true,false).size(),Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	ok("three matches and back leave nothing",nodes[2][0]<=nodes[1][0] and nodes[2][1]<=nodes[1][1],str(nodes))
	# a won match brings trophies
	await shell.begin()
	await wait(4)
	var f=shell.profile
	f.got.clear()
	f.shelf.fill("")
	shell.finish(true,"Проверка")
	await wait(2)
	ok("a victory brings the crest, the barrel and the plate","crest_green" in f.got and "barrel" in f.got and "plate" in f.got and not "crossed" in f.got,str(f.got))
	ok("the result page tells of them",p.texts.any(func(t): return "Новый трофей" in t[1]))
	shell.open_menu()
	await wait(3)

func profile_():
	var at="user://check_profile.json"
	var way=ProjectSettings.globalize_path(at)
	var clean=func(): for e in ["",".bak",".new",".broken"]: DirAccess.remove_absolute(way+e)
	clean.call()
	var make=func():
		var f=Profile.new()
		f.file=at
		return f
	var f=make.call()
	ok("no file: a clean start",f.load_file()=="new" and f.got.is_empty())
	ok("the first victory",f.record({"won":true,"faction":"cyan","levels":["easy"],"rivals":1,"lost_buildings":2,"killed":30})==["crest_cyan"])
	ok("a defeat brings only what was destroyed",f.record({"won":false,"faction":"cyan","killed":69}).is_empty() and f.killed==99)
	var got=f.record({"won":true,"faction":"purple","levels":["hard","easy"],"rivals":2,"mates":0,"night":true,"lost_buildings":0,"killed":1})
	got.sort()
	ok("the great victory",got==["barrel","crest_purple","crossed","lamp","plate","tracks"],str(got))
	ok("two against two is not one against two",not "x" in Profile.new().record({"won":true,"faction":"green","rivals":2,"mates":1,"lost_buildings":1}) and Profile.new().record({"won":true,"faction":"green","rivals":2,"mates":1,"lost_buildings":1})==["crest_green"])
	f.hang("lamp",9)
	var g=make.call()
	ok("read back whole",g.load_file()=="file" and g.data()==f.data(),str(g.data()))
	# the main file is torn in the middle
	var text=FileAccess.get_file_as_string(at)
	var w=FileAccess.open(at,FileAccess.WRITE)
	w.store_string(text.left(text.length()/2))
	w.close()
	g=make.call()
	ok("a torn file: the copy is taken, the trophies are there",g.load_file()=="bak" and g.got.size()==7,"%d"%g.got.size())
	ok("the torn one is set aside",FileAccess.file_exists(at+".broken"))
	ok("and the file is whole again",make.call().load_file()=="file")
	# somebody wrote himself a trophy
	text=FileAccess.get_file_as_string(at).replace("\"killed\":100","\"killed\":999")
	w=FileAccess.open(at,FileAccess.WRITE)
	w.store_string(text)
	w.close()
	g=make.call()
	g.load_file()
	ok("a touched file is not believed",g.killed==100,str(g.killed))
	# both are rubbish
	for e in ["",".bak"]:
		w=FileAccess.open(at+e,FileAccess.WRITE)
		w.store_string("\u0000{[")
		w.close()
	g=make.call()
	ok("both torn: a clean start without a fall",g.load_file()=="new" and g.got.is_empty())
	# senseless but well-formed
	g.take({"got":["crest_cyan","nothing",7,"crest_cyan"],"shelf":["nothing","crest_cyan","crest_cyan"],"killed":-5,"wins":[]})
	ok("nonsense inside is dropped",g.got==["crest_cyan"] and g.shelf[1]=="crest_cyan" and g.shelf[2]=="" and g.killed==0)
	# killed between writing and renaming: the .new lies beside, the old file is good
	f.save()
	w=FileAccess.open(at+".new",FileAccess.WRITE)
	w.store_string("half")
	w.close()
	ok("an unfinished write does not touch the file",make.call().load_file()=="file")
	clean.call()
