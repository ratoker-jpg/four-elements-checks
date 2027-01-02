extends SceneTree
# Draws the first picture of the game, rts/ui/splash.png: the logo of the menu on its dark ground. auto/run.ps1 ui_splash
const Crest=preload("res://rts/ui/menu/crest.gd")
const SIZE=Vector2i(2560,1440)
func _initialize(): go.call_deferred()
func go():
	# the ground without the dust of the dithering would show steps, so it is baked with it
	var flat=SubViewport.new()
	flat.size=SIZE
	flat.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(flat)
	var ground=ColorRect.new()
	ground.size=SIZE
	ground.material=ShaderMaterial.new()
	ground.material.shader=preload("res://rts/ui/blind.gdshader")
	flat.add_child(ground)
	# twice as large and brought down: smooth edges
	var room=Crest.room(SIZE*2,20.)
	root.add_child(room.view)
	var logo=Crest.logo()
	room.view.add_child(logo.node)
	logo.four.scale=Vector3.ONE*1.62
	logo.four.position=Vector3(-4.35,-.31,0)
	logo.word.position=Vector3(.98,0,0)
	for q in logo.steel:
		q.material_override.set_shader_parameter("sweep",-100.)
		q.material_override.set_shader_parameter("show",1.)
	room.cam.position=Vector3(.0,.42,37.)
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	var im=flat.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	var top=room.view.get_texture().get_image()
	top.convert(Image.FORMAT_RGBA8)
	top.resize(SIZE.x,SIZE.y,Image.INTERPOLATE_LANCZOS)
	im.blend_rect(top,Rect2i(Vector2i.ZERO,SIZE),Vector2i.ZERO)
	im.convert(Image.FORMAT_RGB8)
	im.save_png("res://rts/ui/splash.png")
	print("END splash")
	quit()
