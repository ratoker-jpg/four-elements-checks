extends SceneTree
# The training as a newcomer plays it: only the mouse and the keys (hand_kit.gd). auto/run.ps1 check_tutorial [part]
# With a window the same way gives the pictures: auto/run.ps1 tutorial_shots [part] -> results/293/*.png
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Lessons=preload("res://rts/tutorial/lessons.gd")
const Ways=preload("res://rts/tests/tutorial_ways.gd")
const PARTS=["mouse","keys","trouble","menu","scale"]
var passed=0
var failed=0
var shell
var kit
var ways
var shots=DisplayServer.get_name()!="headless"
var folder="res://results/293/"
func _initialize(): go.call_deferred()
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
var t:
	get: return shell.tutor
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	if not shots: root.size=Vector2i(1920,1080)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	kit=preload("res://rts/tests/hand_kit.gd").new()
	kit.shell=shell
	kit.folder=ProjectSettings.globalize_path(folder)
	root.add_child(kit)
	kit.next_shot=INF
	ways=Ways.new(self)
	var args=Array(OS.get_cmdline_user_args()).filter(func(a): return a not in ["","tutorial_shots"])
	var parts=Array(args[0].split(",")) if args else PARTS
	for p in parts:
		if ways.has_method("part_"+p): await ways.call("part_"+p)
		else:
			# a lesson by its name, opened from the list
			await ways.open(ways.place_in(p.trim_suffix("+")))
			ways.by_keys=p.ends_with("+")
			await ways.play()
	for q in kit.out: print("  рука: ",q)
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)
func shot(name:String):
	if not shots: return
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(folder+name+".jpg",.93)
	print("SHOT ",name)
