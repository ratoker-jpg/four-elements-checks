extends CanvasLayer
# The first picture of the game. The engine shows splash.png itself while it starts (project.godot, boot_splash); this layer
# goes on showing the very same one, pixel on pixel, until the hangar behind it stands and moves, and then melts away.
const FILE="res://rts/ui/splash.png"
const MELT=.45
var picture=TextureRect.new()
func _init():
	layer=30
	var im=Image.new()
	im.load_png_from_buffer(FileAccess.get_file_as_bytes(FILE))
	picture.texture=ImageTexture.create_from_image(im)
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(picture)

# Waits for the first even frames: the first ones build the programs of the card and stand.
func melt(scene):
	var calm=0
	var from=Time.get_ticks_msec()
	while calm<4 and Time.get_ticks_msec()-from<4000:
		var t=Time.get_ticks_msec()
		await RenderingServer.frame_post_draw
		calm=calm+1 if Time.get_ticks_msec()-t<50 else 0
	if is_instance_valid(scene): scene.again()
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var w=create_tween()
	w.tween_property(picture,"modulate:a",0.,MELT)
	await w.finished
	queue_free()
