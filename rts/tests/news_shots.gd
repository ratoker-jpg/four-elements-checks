extends SceneTree
# Pictures of the window "Что нового": auto/run.ps1 ui_news "" [height] [width]  -> results/264/<WxH>/*.png
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const News=preload("res://rts/ui/news.gd")
var shell
var folder=""
func _initialize(): go.call_deferred()
func seconds(s:float): for i in int(s*60.): await process_frame
func shot(name:String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)
func go():
	var args=OS.get_cmdline_user_args()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	folder=ProjectSettings.globalize_path("res://results/264/%dx%d/"%[root.size.x,root.size.y])
	DirAccess.make_dir_recursive_absolute(folder)
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.options.saving=false
	shell.options.hull="wasp"
	shell.options.gun="smoky"
	shell.options.mod=0
	shell.start(world)
	shell.scene.hall.set_hour(18.)
	await seconds(2.6)
	await shot("menu")
	var p=shell.screens
	p.act("news")
	await seconds(1.)
	var n=p.news
	await shot("window_1")
	n.splits[n.blocks[1].card.image]=.36
	n.reach(1)
	await seconds(.8)
	await shot("window_2")
	n.reach(2)
	await seconds(.8)
	await shot("window_3")
	n.reach(4)
	await seconds(.8)
	await shot("window_4")
	n.roll_to(n.most())
	await seconds(.8)
	await shot("window_5")
	n.zoom.begin(n.list[0].cards,n.blocks[0].card)
	await seconds(.5)
	await shot("zoom")
	n.zoom.close()
	p.act("back")
	await seconds(.6)
	await shot("menu_seen")
	print("END news")
	quit()
