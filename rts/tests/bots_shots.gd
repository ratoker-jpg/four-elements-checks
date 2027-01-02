extends SceneTree
# Pictures of the bots of the tournament in the game (brief 423), in a window off the screen:
#   python rts/tests/bots_fixtures.py D:\Temp\rts\423\fx
#   godot --path . --resolution 1920x1080 --script rts/tests/bots_shots.gd -- D:/Temp/rts/423/fx D:/Temp/rts/423/shots
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Live=preload("res://rts/tournament/live.gd")
var world
var shell
var dev
var out:=""

func _initialize():
	create_timer(280.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func seconds(s:float):
	var till=Time.get_ticks_msec()+int(s*1000)
	while Time.get_ticks_msec()<till: await process_frame
func shot(name_:String):
	await seconds(.8)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name_+".png"))
	print("SHOT ",name_)

func go():
	var args=OS.get_cmdline_user_args()
	OS.set_environment("RTS_ENTRANTS",str(args[0]).path_join("game/rts/tournament/entrants"))
	out=args[1]
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	await seconds(1.)
	dev=shell.dev
	dev.read_entrants()
	dev.levels[0]="bot:Opus/3"
	dev.levels[1]="bot:Astra/1"
	dev.tab="bots"
	dev.open=true
	dev.folded=false
	await shot("1_list")
	await dev.bot_match()
	while shell.building or shell.session==null: await process_frame
	await seconds(1.)
	var s=shell.session
	var sim=s.sim
	dev.open=false
	var hq=sim.bases[0]
	s.cam.goal_size=48.
	s.cam.size=48.
	s.cam.look_at_point(hq.at,true)
	dev.act("speed:6")
	while sim.clock<14.: await process_frame
	dev.act("speed:3")
	await shot("2_hq")
	dev.act("speed:6")
	var till=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<till:
		await process_frame
		var tanks=sim.units.values().filter(func(u): return u.combat() and u.alive)
		var near=tanks.filter(func(u): return tanks.any(func(v): return v.team!=u.team and u.pos().distance_to(v.pos())<22.))
		if near.size()>=3 and sim.clock>25.:
			s.cam.goal_size=46.
			s.cam.size=46.
			s.cam.look_at_point(near[0].pos(),true)
			break
	dev.act("speed:3")
	await shot("3_fight")
	shell.options.minds=true      # the thoughts are hidden until asked for (424)
	dev.open=true
	dev.folded=false
	await shot("4_fight_window")
	shell.close_match()
	shell.open_menu()
	await seconds(1.)
	var job:Dictionary=dev.quick_job()
	job.limit=120.
	dev.quick.start(job)
	while dev.quick.state=="running": await process_frame
	if shell.replay==null: dev.quick_open()
	while shell.replay==null or shell.building or shell.replay.thinking==null: await process_frame
	var v=shell.replay
	v.deck.playing=false
	v.deck.seek(100000.)
	var q=v.deck.sim.bases[1]
	v.deck.cam.goal_size=55.
	v.deck.cam.size=55.
	v.deck.cam.look_at_point(q.at,true)
	await seconds(1.5)
	await shot("5_replay")
	var path:String=v.film.path
	v.close()
	await seconds(.5)
	for f in [path,preload("res://rts/replay/log.gd").beside(path),preload("res://rts/replay/minds.gd").beside(path)]: DirAccess.remove_absolute(f)
	print("END shots")
	quit()
