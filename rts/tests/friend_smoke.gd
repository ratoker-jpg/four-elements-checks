extends Node
# Loaded by override.cfg in a disposable copy. No test hooks in the game or in the PCK.
var failed=false

func _ready():
	go.call_deferred()

func check(ok:bool,what:String):
	if not ok:
		failed=true
		print("BAD ",what)
	else: print("PASS ",what)

func frames(n:=3):
	for i in n: await get_tree().process_frame

func settings_fit(page)->bool:
	var zoom=page.shell.options.zoom
	var ok=true
	for percent in range(80,121,5):
		page.shell.options.zoom=percent/100.
		for screen in [Vector2(1280,720),Vector2(1440,1080),Vector2(1920,1080),Vector2(2560,1080)]:
			var scale=minf(screen.y/1080.,screen.x/1600.)
			var units=screen/scale
			var b=page.PageSettings.layout(units)
			var canvas=Rect2(Vector2.ZERO,units)
			for r in [b.game,b.video,b.rec,b.done,b.credits]:
				ok=ok and canvas.encloses(r)
			ok=ok and (b.rec.position.y-b.video.end.y)*scale>=20.
			ok=ok and (b.video.position.x-b.game.end.x)*scale>=20.
			ok=ok and b.done.position.y>b.game.end.y and b.credits.position.x>b.done.end.x
			ok=ok and b.credits.end.x<b.rec.position.x and b.credits.position.y>b.game.end.y
			for r in [b.record,b.share,b.info,b.status]: ok=ok and b.rec.encloses(r)
			ok=ok and b.record.end.x<b.share.position.x and b.record.position.y>b.rec.position.y+68.
			ok=ok and maxf(b.share.end.y,b.record.end.y)+2.<b.info.position.y and b.info.end.y<b.status.position.y
	page.shell.options.zoom=zoom
	return ok

func go():
	var main=ProjectSettings.get_setting_with_override("application/run/main_scene")
	var recording="record" in OS.get_cmdline_user_args()
	print("BOOT ",main," path ",OS.get_user_data_dir())
	check(OS.has_feature("friend") and OS.has_feature("release"),"friend release")
	check(main=="res://rts/ui/play.tscn","main")
	check(not FileAccess.file_exists("user://4elements.cfg"),"clean")
	await frames(12)
	var shell=null
	for node in get_tree().root.get_children():
		if "screens" in node: shell=node
	if shell==null:
		print("BAD shell")
		get_tree().quit(1)
		return
	var page=shell.screens
	var stones=load("res://rts/nature/stones.res")
	check(stones!=null and not stones.get_meta_list().is_empty(),"stones loaded")
	var news=page.PageNews.News.releases()
	check(not news.is_empty() and news.all(func(r): return r.cards.all(func(c): return c.check=="" and c.before!="28_12_tank_before.jpg")),"news without tester tasks or retired picture")
	check(page.page=="first" and not shell.profile.asked,"first question")
	check(shell.dev==null and not shell.lobby.maps.any(func(q): return q.id=="random"),"no dev or random")
	check(not shell.options.recording,"recording off")
	check(load("res://rts/tutorial/lessons.gd").LIST.size()==8,"eight lessons")
	page.act("teach")
	await frames(8)
	check(shell.tutor!=null and shell.lesson==0,"lesson 1 started")
	shell.open_menu()
	await frames()
	page.open("menu")
	check(page.items().any(func(row): return row[0]=="lessons"),"training in menu")
	page.act("lessons")
	await frames()
	page.act("back")
	var opts=shell.Options.new()
	opts.hull="mammoth"
	opts.gun="thunder"
	opts.mod=3
	opts.save()
	opts.load_file()
	check(opts.hull=="wasp" and opts.gun=="smoky" and opts.mod==1,"saved T3 reset")
	shell.scene.change({"gun":"thunder","mod":2})
	check(shell.scene.bench.kit.gun=="smoky" and shell.scene.bench.kit.mod==1,"locked selection")
	shell.scene.change({"hull":"hornet","gun":"railgun","mod":0})
	var tank=shell.scene.bench.tank
	check(tank.hull_file=="own_korsar_m0" and tank.turret_file=="own_relsa_m0","own M0")
	var look=load("res://rts/ui/skin.gd")
	for id in ["hull_wasp","hull_hornet","gun_smoky","gun_railgun"]:
		check(look.picture(id)!=null,"picture "+id)
	page.act("settings")
	await frames()
	check(settings_fit(page),"settings geometry 80-120%, 36 cases")
	if recording: page.act("record")
	page.act("back")
	page.act("play")
	shell.lobby.choose("duel")
	shell.go_easy()
	page.act("start")
	await frames(6)
	var sim=shell.session.sim
	check(shell.world.map_name=="duel" and shell.seats[1].level=="easy" and sim.parts.any(func(p): return p.get_script()==shell.Bot),"duel easy bot")
	check(not sim.works.tech.opened(0,"viking") and not sim.works.tech.opened(0,"thunder"),"factory locks")
	var builder=sim.units_of(sim.player).filter(func(u): return u.kind=="builder")[0]
	shell.session.controls.issue([builder],{"type":"move","point":builder.pos()+Vector2(4,4)},false)
	while shell.clock()<60.: await get_tree().process_frame
	print("DUEL ",shell.clock())
	if recording:
		shell.open_menu()
		await frames()
		page.open("settings","menu")
		page.act("share")
		check(FileAccess.file_exists("user://Запись партии/Партия.txt.gz"),"share")
		page.act("record")
		check(not shell.options.recording,"stop")
		await frames()
	else: check(not DirAccess.dir_exists_absolute("user://журнал"),"no journal written")
	if not failed: print("FRIEND_OK")
	shell.leave()
