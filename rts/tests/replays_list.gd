extends SceneTree
# Brief 424, part 6: the list "Повторы": names of the participants by their rounds, the tabs, who won hidden until asked for.
#   godot --path . --script rts/tests/replays_list.gd -- <folder for pictures>      (the folder of the replays is that of APPDATA; only read)
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Page=preload("res://rts/ui/page_replays.gd")
var passed:=0
var failed:=0
var folder:=""
var drawn:=DisplayServer.get_name()!="headless"
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func _initialize():
	create_timer(110.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		quit(1))
	go.call_deferred()
func frames(n:int): for i in n: await process_frame
func snap(name_:String):
	if not drawn: return
	await frames(40)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name_+".png"))
	print("SHOT ",name_)
func words(s)->Array: return s.texts.map(func(t): return t[1])
func go():
	folder=OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var world=World.new()
	root.add_child(world)
	var shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	await frames(120 if drawn else 20)
	var s=shell.screens
	var t0:=Time.get_ticks_msec()
	s.act("replays")
	print("INFO opened in ",Time.get_ticks_msec()-t0," ms, replays ",Page.list.size())
	await frames(20)
	for e in Page.list: print("INFO ",e.name," | ",e.words if e.words!="" else "%s | %s | %s | %s"%[Page.when(e)," против ".join(e.names.map(func(q): return Page.full(q))),Page.result(e)[0],e.names.map(func(q): return q.ink.to_html(false))])
	var row=Page.list.filter(func(e): return "0063" in e.name)
	if row: ok("0063: раунд 2, матч 1, Opus, версия 2 против Astra, версия 2",Page.when(row[0])[0]=="Раунд 2, матч 1" and row[0].names[0].name=="Opus, версия 2" and row[0].names[1].name=="Astra, версия 2",str(Page.when(row[0])))
	ok("победитель скрыт",not shell.options.replays_told and not words(s).any(func(t): return t.begins_with("Победа")),str(words(s).filter(func(t): return t.begins_with("Победа"))))
	await snap("1_all")
	s.point("replay:%d"%Page.chosen(s)[mini(1,Page.chosen(s).size()-1)])
	await frames(4)
	ok("под мышью назван только он один",words(s).filter(func(t): return t.begins_with("Победа")).size()==1)
	s.point("")
	s.act("replaylist:cup")
	await frames(4)
	ok("«Турнир»: только турнирные",Page.chosen(s).all(func(i): return Page.list[i].cup) and Page.chosen(s).size()>0,str(Page.chosen(s).size()))
	s.act("replaytold")
	await frames(4)
	ok("«Показать итоги»: названы все",words(s).filter(func(t): return t.begins_with("Победа")).size()>=mini(Page.ROWS,Page.chosen(s).size())-1)
	await snap("2_cup_told")
	s.act("replaylist:mine")
	await frames(4)
	ok("«Мои»",Page.chosen(s).all(func(i): return Page.list[i].mine))
	s.act("replaytold")
	await snap("3_mine")
	ok("после списка краска игры прежняя",preload("res://rts/paint.gd").own.is_empty())
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)
