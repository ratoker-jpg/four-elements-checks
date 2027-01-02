extends Node
# The words of the menu as pictures: letters four times larger than on the screen, with all the smaller sizes ready (mipmaps).
# Drawn once at the start; word.gdshader puts them into the hall.
const Look=preload("res://rts/ui/skin.gd")
const BIG=256                 # pixels of the letters
const PAD=48.
class Sheet extends Control:
	var text=""
	func _draw(): draw_string(Look.font(800),Vector2(PAD,PAD+Look.font(800).get_ascent(BIG)),text,HORIZONTAL_ALIGNMENT_LEFT,-1,BIG,Color.WHITE)
var pictures={}               # text -> Texture2D

func make(list:Array):
	if DisplayServer.get_name()=="headless": return
	var rooms=[]
	for text in list:
		var v=SubViewport.new()
		v.size=Vector2i((measure(text)+Vector2(PAD,PAD)*2.).ceil())
		v.transparent_bg=true
		v.disable_3d=true
		v.render_target_update_mode=SubViewport.UPDATE_ONCE
		var s=Sheet.new()
		s.text=text
		s.size=v.size
		v.add_child(s)
		add_child(v)
		rooms.append(v)
	await RenderingServer.frame_post_draw
	for i in list.size():
		if not is_inside_tree(): return
		var im=rooms[i].get_texture().get_image()
		# only the shape matters: white everywhere, or the smaller sizes would grow a dark rim
		im.convert(Image.FORMAT_RGBA8)
		im.fix_alpha_edges()
		im.generate_mipmaps()
		pictures[list[i]]=ImageTexture.create_from_image(im)
		rooms[i].queue_free()
# From the line the letters stand on up to the middle of their row, for letters of this size.
static func rise(em:float)->float: return (Look.font(800).get_ascent(BIG)-Look.font(800).get_descent(BIG))*.5*em/BIG
static func measure(text:String)->Vector2: return Look.font(800).get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,BIG)
# Where the picture lies on the plane of its sign: letters begin at x, their line has its middle at y, em is their size there.
static func place(text:String,x:float,y:float,em:float)->Vector4:
	var k=em/BIG
	var s=measure(text)
	return Vector4(x-PAD*k,y+(s.y*.5+PAD)*k,(s.x+PAD*2.)*k,(s.y+PAD*2.)*k)
