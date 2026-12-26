extends RefCounted
# The living numeral of the logo: its pictures, its clocks and what wakes under the mouse. The drawing is living.gdshaderinc.
const HERE="res://rts/ui/logo/"
const ORDER=["cyan","green","yellow","purple"]      # water, leaf, sun, flame: the numbers of the shader
static var pictures={}
static var chart:Image
var material=ShaderMaterial.new()
var clocks=Vector4(3.,5.,2.,7.)
var alive=Vector4.ZERO
var over=-1                    # which element the mouse is on

static func load_():
	if pictures: return
	for name in ["four","map","drop"]:
		var im=Image.new()
		im.load_png_from_buffer(FileAccess.get_file_as_bytes(HERE+name+".png"))
		if name=="map": chart=im.duplicate()
		else: im.generate_mipmaps()
		pictures[name]=ImageTexture.create_from_image(im)
static func weight()->float:       # megabytes on the card
	load_()
	var n=0
	for k in pictures: n+=pictures[k].get_image().get_data_size()
	return n/1048576.

func _init(flat:=false):
	load_()
	material.shader=preload("res://rts/ui/menu/living_flat.gdshader") if flat else preload("res://rts/ui/menu/living.gdshader")
	material.set_shader_parameter("picture",pictures.four)
	material.set_shader_parameter("map",pictures.map)
	material.set_shader_parameter("drop",pictures.drop)

# Which element lies at this place of the picture (0..1), -1 beside it.
static func at(uv:Vector2)->int:
	load_()
	if uv.x<0. or uv.y<0. or uv.x>=1. or uv.y>=1.: return -1
	var c=chart.get_pixelv(Vector2i(uv*Vector2(chart.get_size())))
	return roundi(c.r*3.) if c.a>.4 else -1

func step(dt:float,moving:=true):
	for i in 4:
		alive[i]=lerpf(alive[i],1. if over==i else 0.,1.-exp(-dt*(6. if over==i else 2.5)))
		clocks[i]+=dt*(1.+.9*alive[i])
	material.set_shader_parameter("clocks",clocks)
	material.set_shader_parameter("alive",alive)
	material.set_shader_parameter("still",0. if moving else 1.)
