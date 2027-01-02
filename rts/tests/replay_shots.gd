extends SceneTree
# Brief 413, the game around the replays.
#   --headless ... -- owner                          the owner's own match writes itself; the last twenty stay
#   --resolution 1920x1080 --position -4000,-4000 ... -- shots <replay> <folder>     pictures of the menu and of a replay
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Tape=preload("res://rts/replay/tape.gd")
const Page=preload("res://rts/ui/page_replays.gd")
var world
var shell
var folder:=""
var passed:=0
var failed:=0

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	# these checks empty the folder of the replays: never the one with somebody's matches in it
	if not OS.get_user_data_dir().replace("\\","/").begins_with("D:/Temp/"):
		print("END BAD run with APPDATA under D:/Temp, not ",OS.get_user_data_dir())
		quit(1)
		return
	print("INFO replays folder ",ProjectSettings.globalize_path(Tape.DIR))
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	if args[0]=="owner": await owner_match()
	else:
		folder=args[2]
		DirAccess.make_dir_recursive_absolute(folder)
		await shots(args[1])
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

func mine()->Array: return Array(DirAccess.get_files_at(Tape.DIR)).filter(func(n): return n.begins_with(Tape.AUTO) and n.ends_with(".r4e"))

func owner_match():
	DirAccess.make_dir_recursive_absolute(Tape.DIR)
	for n in DirAccess.get_files_at(Tape.DIR): DirAccess.remove_absolute(Tape.DIR.path_join(n))
	for i in 24: FileAccess.open(Tape.DIR.path_join("%s2026-01-%02d.r4e"%[Tape.AUTO,i+1]),FileAccess.WRITE).store_string("old")
	FileAccess.open(Tape.DIR.path_join("боты_из_облака.r4e"),FileAccess.WRITE).store_string("sent by somebody")
	shell.play=true              # only headless: nothing of the screen or the mouse is touched
	shell.options.recording=true
	shell.options.saving=false
	shell.profile.saving=false
	await shell.begin()
	shell.session.set_process(false)
	var sim=shell.session.sim
	for i in 1800: sim.step(1./30.)
	shell.surrender()
	var list:=mine()
	list.sort()
	ok("старые свои повторы: остаётся 20",list.size()==20,str(list.size()))
	ok("чужой файл не тронут",FileAccess.file_exists(Tape.DIR.path_join("боты_из_облака.r4e")))
	var fresh:String=list[-1]
	var q:=Tape.read(Tape.DIR.path_join(fresh))
	ok("партия владельца записана сама",not q.has("error") and not q.cut and q.head.who=="ты",str(q.get("error",q.get("foot",{}))))
	ok("длина около минуты",not q.has("error") and absf(q.foot.length-60.)<2.,str(q.get("foot",{}).get("length")))
	shell.open_menu()
	shell.options.recording=false
	await shell.begin()
	ok("галочка снята: не пишется",not shell.session.sim.has_meta("tape") and mine().size()==20)
	shell.close_match()
	for n in DirAccess.get_files_at(Tape.DIR): DirAccess.remove_absolute(Tape.DIR.path_join(n))

func mouse(v,at:Vector2,down:bool):
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.position=v.get_global_transform_with_canvas()*(at*v.k())
	e.global_position=e.position
	root.push_input(e,true)
func drag(v,at:Vector2):
	var e:=InputEventMouseMotion.new()
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.position=v.get_global_transform_with_canvas()*(at*v.k())
	e.global_position=e.position
	root.push_input(e,true)

func frames(n:int):
	for i in n: await process_frame
func snap(name:String):
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name+".png"))
	print("shot ",name)

func shots(path:String):
	DirAccess.make_dir_recursive_absolute(Tape.DIR)
	for n in DirAccess.get_files_at(Tape.DIR): DirAccess.remove_absolute(Tape.DIR.path_join(n))
	DirAccess.copy_absolute(path,Tape.DIR.path_join("боты_проба.r4e"))
	FileAccess.open(Tape.DIR.path_join("битый.r4e"),FileAccess.WRITE).store_string("не повтор")
	await frames(240)
	await snap("1_menu")
	shell.screens.act("replays")
	await frames(30)
	await snap("2_list")
	var bad:=0
	var good:=0
	for i in Page.list.size(): if Page.list[i].words!="": bad=i
	else: good=i
	shell.screens.act("replay:%d"%bad)
	await frames(10)
	await snap("3_bad_file")
	ok("битый файл: надпись, а не партия",shell.replay==null and Page.said!="",Page.said)
	shell.screens.act("replay:%d"%good)
	for i in 3000:
		await process_frame
		if shell.replay and shell.replay.deck and not shell.building and shell.screens.page=="": break
	var v=shell.replay
	ok("повтор открылся из списка",v!=null and v.deck!=null)
	var film=v.film
	v.deck.playing=false
	v.go(45000.)
	await frames(60)
	await snap("4_start")
	var battle:Array=film.marks.filter(func(m): return m[1]=="battle")
	var when:float=battle[0][0]+6000. if battle else film.length*.7
	v.go(when)
	# the camera goes where the shooting is
	var at:=Vector2.ZERO
	var n:=0
	for e in film.shots:
		if e[1]=="shot" and absf(e[0]-when)<4000.:
			at+=Vector2(e[3].x,e[3].z)
			n+=1
	if n:
		v.deck.cam.goal_size=44.
		v.deck.cam.look_at_point(at/n,true)
	v.deck.playing=true
	var from:float=v.deck.now
	var t0:=Time.get_ticks_msec()
	var count:=0
	while Time.get_ticks_msec()-t0<4000:
		await process_frame
		count+=1
	print("INFO fps in a battle ",count/4, " moved ",v.deck.now-from," ms of replay")
	await snap("5_battle")
	var sounds=v.deck.get_node_or_null("Sound")
	var said={}
	if sounds: for h in sounds.heard: said[h[0]]=int(said.get(h[0],0))+1
	ok("звук в повторе: выстрелы и взрывы слышны",said.keys().any(func(n): return n.begins_with("shot_")),str(said))
	v.act("speed:5")
	await frames(120)
	await snap("6_battle_x8")
	v.deck.playing=false
	v.look(0)
	v.go(when)
	await frames(40)
	await snap("7_eyes_side0")
	v.look(1)
	await frames(40)
	await snap("8_eyes_side1")
	v.look(-1)
	v.go(film.length)
	var home=null
	for u in v.deck.dead_homes.values(): home=u
	if home: v.deck.cam.look_at_point(home.at,true)
	await frames(60)
	await snap("9_end")
	v.go(30000.)
	await frames(30)
	await snap("10_rewound")
	# the mouse, the way a player does it
	var line:Rect2=v.boxes.line
	mouse(v,line.position+Vector2(line.size.x*.25,line.size.y*.5),true)
	await frames(2)
	mouse(v,line.position+Vector2(line.size.x*.25,line.size.y*.5),false)
	await frames(2)
	ok("щелчок по полосе: четверть партии",absf(v.deck.now/film.length-.25)<.02,"%.3f"%(v.deck.now/film.length))
	mouse(v,line.position+Vector2(line.size.x*.25,line.size.y*.5),true)
	for f in [.4,.6,.75]:
		drag(v,line.position+Vector2(line.size.x*f,line.size.y*.5))
		await frames(2)
	mouse(v,line.position+Vector2(line.size.x*.75,line.size.y*.5),false)
	await frames(2)
	ok("тащить ползунок вперёд",absf(v.deck.now/film.length-.75)<.02 and not v.dragging,"%.3f"%(v.deck.now/film.length))
	for id in ["speed:4","play","view:1"]:
		var z=v.zone_of(id)
		if z==null: continue
		mouse(v,z.rect.get_center(),true)
		await frames(2)
		mouse(v,z.rect.get_center(),false)
		await frames(2)
	print("INFO zones ",v.zones.map(func(q): return q.id))
	ok("кнопки мышью: ×4 (пускает), пауза, глазами стороны",v.deck.speed==4. and not v.deck.playing and v.view==1,str([v.deck.speed,v.deck.playing,v.view]))
	var was:Vector3=v.deck.cam.focus
	var small:Rect2=v.boxes.map
	mouse(v,small.position+small.size*Vector2(.2,.2),true)
	mouse(v,small.position+small.size*Vector2(.2,.2),false)
	await frames(40)
	ok("щелчок по карте двигает камеру",v.deck.cam.focus.distance_to(was)>10.,str(v.deck.cam.focus.distance_to(was)))
	v.act("out")
	await frames(60)
	await snap("11_back_to_list")
	ok("выход из повтора",shell.replay==null and shell.screens.page=="replays",shell.screens.page)
	for f in DirAccess.get_files_at(Tape.DIR): DirAccess.remove_absolute(Tape.DIR.path_join(f))
