extends Control
# The glass under a plate (glass.gdshader): drawn behind its owner, a little larger because of the shadow.
const ROOM=30.
static var simple=false               # without the blur, see the settings
var area=Rect2()                      # pixels
var k=1.

func _init():
	show_behind_parent=true
	mouse_filter=MOUSE_FILTER_IGNORE
	material=ShaderMaterial.new()
	material.shader=preload("res://rts/ui/glass.gdshader")
func choose():
	var want=preload("res://rts/ui/glass_plain.gdshader") if simple else preload("res://rts/ui/glass.gdshader")
	if material.shader!=want: material.shader=want
	visible=true

func lay(r:Rect2,radii:Vector4,scale_:float,colour:Color,deep:=0.,glow:=0.):
	choose()
	area=r
	k=scale_
	var m:ShaderMaterial=material
	m.set_shader_parameter("kind",0)
	m.set_shader_parameter("box",Vector4(r.position.x,r.position.y,r.size.x,r.size.y))
	m.set_shader_parameter("round_",radii)
	m.set_shader_parameter("k",k)
	m.set_shader_parameter("coat",colour)
	m.set_shader_parameter("deep",deep)
	m.set_shader_parameter("glow",glow)
	queue_redraw()
# The whole screen behind a page. side: only a soft shade on the left, for the menu.
func cover(size_:Vector2,scale_:float,colour:Color,veil:float,side:=false):
	choose()
	area=Rect2(Vector2.ZERO,size_)
	k=scale_
	material.set_shader_parameter("kind",2 if side else 1)
	material.set_shader_parameter("k",scale_)
	material.set_shader_parameter("coat",colour)
	material.set_shader_parameter("veil",veil)
	queue_redraw()
func _draw(): draw_rect(area.grow(ROOM*k),Color.WHITE)
