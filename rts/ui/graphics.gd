extends RefCounted
# Puts the graphics settings (options.gd) to work: on the field, on the hangar behind the menu, on the window. The numbers of
# what each step costs are in reports/46_speed.md. "High" is the picture the game was made with.
const Contact=preload("res://rts/contact.gd")
const Eye=preload("res://rts/camera.gd")
const Clouds=preload("res://rts/clouds/clouds.gd")
const LIMITS=[60,120,144,165,0]
var shell
var last={}               # what is in force: a setting is touched only when it changes, some of them rebuild buffers

func _init(the_shell):
	shell=the_shell
	shell.graphics.connect(put)

func put(o):
	if DisplayServer.get_name()=="headless": return
	var root:Window=shell.get_window()
	Engine.max_fps=o.fps
	if changed("vsync",o.vsync): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if o.vsync else DisplayServer.VSYNC_DISABLED)
	if shell.play and changed("screen",o.screen): to_screen(root,o)
	view(root,o)
	Clouds.on=o.clouds
	var world=shell.world
	if world and is_instance_valid(world):
		var e:Environment=world.cam.environment
		if changed("shadows",[o.shadows,e.get_instance_id() if e else 0]): Contact.light(world.sun,e,o.shadows)
		if world.cam.environment: world.cam.environment.glow_enabled=o.quality>0
		if world.scenery: grass(world,o.quality)
	if shell.scene:
		view(shell.scene.view,o)
		hall(shell.scene,o)

func changed(name:String,value)->bool:
	if last.has(name) and last[name]==value: return false
	last[name]=value
	return true

# Smooth edges and the share of the pixels that is really drawn; the rest FSR 2 works out from the frames before.
func view(v:Viewport,o):
	var small:bool=o.render<.995
	v.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR2 if small else Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale=o.render if small else 1.
	# FSR 2 smooths the edges by itself
	v.msaa_3d=Viewport.MSAA_DISABLED if small or o.quality==0 else (Viewport.MSAA_2X if o.quality==1 else Viewport.MSAA_4X)
	v.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA if o.quality==0 and not small else (Viewport.SCREEN_SPACE_AA_SMAA if v!=shell.get_window() and o.quality==2 and not small else Viewport.SCREEN_SPACE_AA_DISABLED)
	v.mesh_lod_threshold=[4.,2.,1.][o.quality]
	# on the field the camera counts in metres, or the wood blinks as one while the wheel turns
	if v==shell.get_window(): Eye.fine(o.quality)

# Blades and flowers: all of them, near ones, none beyond a few steps from the eye.
func grass(world,quality:int):
	if not changed("grass",[world.scenery.get_instance_id(),quality]): return
	blades(world,quality)
static func blades(world,quality:int):
	for n in world.pieces():
		if not n is MultiMeshInstance3D or n.visibility_range_end<=0.: continue
		var mesh=n.get_meta("cut")[0] if n.has_meta("cut") else n.multimesh.mesh
		var far=quality==2 or (mesh!=null and mesh.has_meta("thing"))
		n.visibility_range_end=190. if far else [40.,90.][quality]
		# grass thins out over a stretch of the wheel: whole patches of it went out at once
		n.visibility_range_end_margin=0. if far else [9.,14.][quality]
		n.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED if far else GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var live=world.scenery.get_node_or_null("nature_grass")
	if live: live.visible=quality>0

func hall(scene,o):
	var e:Environment=scene.cam.environment
	if e==null: return
	e.ssr_enabled=o.quality==2
	e.ssao_enabled=o.quality>0
	e.volumetric_fog_enabled=o.quality>0
	e.glow_enabled=o.quality>0

static func screens()->int: return maxi(1,DisplayServer.get_screen_count())
# -1: the main one of the system.
static func number(o)->int:
	return o.screen if o.screen>=0 and o.screen<screens() else DisplayServer.get_primary_screen()
func to_screen(root:Window,o):
	var want=number(o)
	if root.current_screen==want: return
	var full=DisplayServer.window_get_mode()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	root.current_screen=want
	DisplayServer.window_set_mode(full)
