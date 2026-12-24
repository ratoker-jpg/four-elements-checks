extends RefCounted
# The land seen from above, one pixel a metre: made once a map, the fog and the colours of the sides go over it in the shader.
const LOW=Color("5d7038")
const HIGH=Color("8c9f52")
const WOOD=Color("3c5230")
const ROCK=Color("7b7c74")
const RIVER=Color("2f7f9f")
const FORD=Color("58a9bb")
const ROAD=Color("b2935f")
const BRIDGE=Color("e4ddcf")
const CLIFF=Color("3b3f38")
static var made={}

static func of(map)->ImageTexture:
	if made.has(map): return made[map]
	made.clear()
	var w=(map.gx-1)/2
	var h=(map.gz-1)/2
	var im=Image.create(w,h,false,Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var i:int=(y*2+1)*map.gx+x*2+1
			var c=LOW
			var top:bool=map.hi[i]>0.
			if top: c=HIGH
			if map.slope_f[i]>0.: c=LOW.lerp(HIGH,.5)
			if map.wet[i]<0. and not top: c=FORD if map.shoal.size() and map.shoal[i]>.4 else RIVER
			elif (map.dirt_top if top else map.dirt)[i]<.3: c=ROAD
			# the plateaus stand up: a dark foot, a lit brow on the side of the light
			var side:float=map.hi[i]
			if side<=0. and side>-1.6 and map.slope_f[i]<=0.: c=c.lerp(CLIFF,.8)
			elif side>0. and side<1.7:
				var j=clampi(i-3-3*map.gx,0,map.hi.size()-1)
				c=c.lightened(.22) if map.hi[j]<side else c.darkened(.12)
			match map.solid[i]:
				1: c=ROCK
				2: c=WOOD
			if map.bridge_at(map.node(i))!=null: c=BRIDGE
			im.set_pixel(x,y,c)
	im.generate_mipmaps()
	made[map]=ImageTexture.create_from_image(im)
	return made[map]
