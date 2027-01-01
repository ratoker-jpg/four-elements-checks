extends SceneTree
# Pictures of "bot against bot" with four sides (brief 415): auto/run.ps1 fourpick_shots. RTS_SHOTS: where to put them.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
var shell
var dev
var out=""

func _initialize():
	create_timer(280.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()

func seconds(s:float):
	var till=Time.get_ticks_msec()+int(s*1000)
	while Time.get_ticks_msec()<till: await process_frame
func shot(name:String):
	await seconds(1.)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name+".png"))
	print("SHOT ",name)

func go():
	out=OS.get_environment("RTS_SHOTS")
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	dev=shell.dev
	await seconds(1.)
	dev.act("window")
	dev.act("tab:bots")
	var guard=0
	while dev.map_id!="four" and guard<40:
		dev.act("map:1")
		guard+=1
	dev.bot_rules="c"
	dev.levels=["hard","hard","hard","hard"]
	dev.picks=["green","cyan","random","purple"]
	await shot("menu_ffa")
	dev.bot_mode="2x2"
	await shot("menu_2x2")
	dev.act("bots")
	var till=Time.get_ticks_msec()+150000
	while (dev.session==null or not dev.observer) and Time.get_ticks_msec()<till: await process_frame
	await seconds(3.)
	await shot("match_watch")
	dev.act("settings")
	await shot("match_settings_2x2")
	dev.bot_mode="ffa"
	await shot("match_settings_ffa")
	print("END shots")
	quit()
