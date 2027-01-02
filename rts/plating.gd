class_name Plating
extends RefCounted
# The factory floor under a base: which plates of the pattern lie where, and since when.
# Only the picture of the ground: no geometry, no heights, no collisions. The drawing is rts/plating.gdshaderinc.
# Every plate of the map has one texel in `table`: birth, energy lost, falling apart (seconds of the clock), code.
#   code: 0 bare ground, else faction+1; +8 torn soil only, no plate; +16 the level of the ground is the plateau;
#         +32 the plate borders on open ground or on another faction
# The shader plays all the stages from these times, so the table changes only when a cell changes hands.

const FOLDER="res://rts/creep/"
const NEVER=1e9
const WIDE=256
const GONE=5.5          # seconds from "falls apart" to clean grass, see the shader
var numbers={"spread":3.2,"scatter":.9,"rim_gap":.35}   # seconds inside a cell, random part of it, share of plates missing on the rim
var plan                # plates.json
var tile=32.
var grid:Vector2i       # tiles of the pattern on the map
var origin:Vector2
var cells:Vector2i
var floats:PackedFloat32Array
var image:ImageTexture
var skin:Array=[]       # materials that draw the floor
var level:PackedInt32Array      # of every plate: 1 plateau, -1 low ground, 0 the edge runs through it
var fits:PackedByteArray        # a whole plate may lie here
var used:PackedByteArray        # this number exists
var of_cell=[]                  # cell index -> plates
var dirty=false
var near:PackedByteArray        # cells with a floor on them or next to them
var near_image:ImageTexture
static var art={}

func _init(map,rules:={}):
	numbers.merge(rules,true)
	plan=JSON.parse_string(FileAccess.get_file_as_string(FOLDER+"plates.json"))
	tile=plan.tile
	origin=map.org
	cells=map.cells
	grid=Vector2i((Vector2(cells)*LandMap.CELL/tile).ceil())
	var n=WIDE*grid.x*grid.y
	floats.resize(n*4)
	level.resize(n)
	fits.resize(n)
	used.resize(n)
	of_cell.resize(cells.x*cells.y)
	for i in of_cell.size(): of_cell[i]=PackedInt32Array()
	place(map)
	image=ImageTexture.create_from_image(picture())
	near.resize(cells.x*cells.y)
	near_image=ImageTexture.create_from_image(near_picture())

func picture()->Image: return Image.create_from_data(WIDE,grid.x*grid.y,false,Image.FORMAT_RGBAF,floats.to_byte_array())
func near_picture()->Image: return Image.create_from_data(cells.x,cells.y,false,Image.FORMAT_R8,near)
static func chance(i:int)->float: return float(hash(i*7919+17)%997)/997.
func middle(i:int)->Vector2:
	var t=i/WIDE
	var m=plan.mid[i%WIDE]
	return origin+Vector2(t%grid.x,t/grid.x)*tile+Vector2(m[0],m[1])

# A plate needs one level under the whole of it, and room from water, rocks, deposits and trunks.
func place(map):
	var trunks={}
	for q in map.trees:
		var key=Vector2i((Vector2(q[0],q[1])/2.).floor())
		if not trunks.has(key): trunks[key]=[]
		trunks[key].append(Vector2(q[0],q[1]))
	var around=[Vector2.ZERO]
	for a in 6: around.append(Vector2.from_angle(a*TAU/6.)*.9)
	var last=origin+Vector2(cells)*LandMap.CELL
	for t in grid.x*grid.y:
		var corner=origin+Vector2(t%grid.x,t/grid.x)*tile
		for j in plan.mid.size():
			var i=t*WIDE+j
			used[i]=1
			var up=0
			var down=0
			var crown=0          # on the third floor
			var good=true
			for b in plan.body[j]:
				for a in around:
					var p=corner+Vector2(b[0],b[1])+a
					if p.x<origin.x or p.y<origin.y or p.x>last.x or p.y>last.y:
						good=false
						continue
					var k=map.nearest(p)
					if map.hi[k]>0.: up+=1
					else: down+=1
					if map.three:
						if map.peak[k]>0.: crown+=1
						if absf(map.peak[k])<.3: good=false
					if absf(map.hi[k])<.3 or (map.wet[k]<1.3 and map.hi[k]<0.) or map.solid[k] in [1,4]: good=false
					if good and trunks.has(Vector2i((p/2.).floor())):
						for q in trunks[Vector2i((p/2.).floor())]: if q.distance_to(p)<.5: good=false
			level[i]=1 if down==0 else (-1 if up==0 else 0)
			if crown>0 and crown<up+down: good=false
			fits[i]=int(good and level[i]!=0)
			# the cell is taken a little beside the middle: the border does not follow the 4 m squares
			var c=Vector2i(((middle(i)+Vector2(chance(i*3)-.5,chance(i*5)-.5)*2.6-origin)/LandMap.CELL).floor())
			if c.x>=0 and c.y>=0 and c.x<cells.x and c.y<cells.y: of_cell[c.y*cells.x+c.x].append(i)

# Textures are shared by all matches.
static func pictures()->Dictionary:
	if art: return art
	var one=func(name):
		var q=Image.new()
		q.load_png_from_buffer(FileAccess.get_file_as_bytes(FOLDER+name+".png"))
		if name!="plan": q.generate_mipmaps()
		return q
	for name in ["plan","form","relief","grain","moss"]: art["floor_"+name]=ImageTexture.create_from_image(one.call(name))
	var skins:Array[Image]=[]
	for i in 4:
		var q:Image=one.call("skin_%d"%i)
		q.convert(Image.FORMAT_RGBA8)
		skins.append(q)
	var layers=Texture2DArray.new()
	layers.create_from_images(skins)
	art["floor_skin"]=layers
	return art

func dress(material:ShaderMaterial):
	var all=pictures()
	for k in all: material.set_shader_parameter(k,all[k])
	material.set_shader_parameter("floor_table",image)
	material.set_shader_parameter("floor_near",near_image)
	material.set_shader_parameter("floor_origin",origin)
	material.set_shader_parameter("floor_grid",grid)
	var earth=material.get_shader_parameter("soil_deep")      # the dug up belt takes the earth of the country
	material.set_shader_parameter("floor_ground",(earth if earth is Vector3 else Vector3(.36,.245,.125))*.42)
	material.set_shader_parameter("floor_on",true)
	skin.append(material)

func clear():
	floats.fill(0.)
	near.fill(0)
	dirty=true

func code(i:int)->int: return int(floats[i*4+3])
func whole(i:int)->bool: return code(i)>0 and code(i)&8==0

# A cell of the map as it should look now. faction <0: nothing there at all.
#   flow: seconds per metre, which side of the cell the wave comes from; rim(d): is the cell in direction d also ours
func show(k:int,faction:int,birth:float,dark:float,sink:float,flow:Vector2,rim:Callable,only_new:=false):
	dirty=true
	var mid=origin+(Vector2(k%cells.x,k/cells.x)+Vector2(.5,.5))*LandMap.CELL
	# a plate and the soil round it reach two cells from its own one
	for y in range(maxi(0,k/cells.x-2),mini(cells.y,k/cells.x+3)):
		for x in range(maxi(0,k%cells.x-2),mini(cells.x,k%cells.x+3)): near[y*cells.x+x]=255
	var changed=[]
	for i in of_cell[k]:
		if faction<0:
			if not whole(i): continue
			write(i,0.,0.,0.,0)
			changed.append(i)
			continue
		if not fits[i] or (only_new and whole(i)): continue
		var off=middle(i)-mid
		if not whole(i) and chance(i*11)<numbers.rim_gap:
			var d=Vector2i(int(signf(off.x)),0) if absf(off.x)>absf(off.y) else Vector2i(0,int(signf(off.y)))
			if not rim.call(d): continue
		var wait=clampf(.5+flow.dot(off)/maxf(.1,flow.length()*5.),0.,1.)*numbers.spread*clampf(flow.length()*1.6,.35,1.)+chance(i)*numbers.scatter
		var early=(1.-clampf(.5+flow.dot(off)/maxf(.1,flow.length()*5.),0.,1.))*.9+chance(i)*.5
		var b=birth+wait
		if whole(i) and code(i)&7==faction+1 and floats[i*4]<=birth+numbers.spread+numbers.scatter and floats[i*4]>=birth: b=floats[i*4]
		write(i,b,dark+chance(i)*.4 if dark<NEVER else NEVER,sink+early if sink<NEVER else NEVER,(faction+1)|(16 if level[i]>0 else 0))
		changed.append(i)
	var ring={}
	for i in changed:
		for q in neighbours(i): if not whole(q): ring[q]=true
		if not whole(i): ring[i]=true
	for i in ring: soil(i)
	var near_ones={}
	for i in changed:
		near_ones[i]=true
		for q in neighbours(i): near_ones[q]=true
	for i in near_ones:
		if not whole(i): continue
		var c=code(i)&31
		for q in neighbours(i):
			if not whole(q) or code(q)&7!=c&7:
				c|=32
				break
		floats[i*4+3]=c

func write(i:int,b:float,d:float,s:float,c:int):
	floats[i*4]=b
	floats[i*4+1]=d
	floats[i*4+2]=s
	floats[i*4+3]=c

func neighbours(i:int)->Array:
	var t=i/WIDE
	var at=Vector2i(t%grid.x,t/grid.x)
	var out=[]
	for q in plan.near[i%WIDE]:
		var o=at+Vector2i(q[1],q[2])
		if o.x>=0 and o.y>=0 and o.x<grid.x and o.y<grid.y: out.append((o.y*grid.x+o.x)*WIDE+int(q[0]))
	return out

# Torn soil round the plates: it comes and goes with its neighbours.
func soil(i:int):
	var b=NEVER
	var s=-NEVER
	var kind=0
	for q in neighbours(i):
		if not whole(q): continue
		if level[i]!=0 and level[i]!=level[q]: continue
		if floats[q*4]<b:
			b=floats[q*4]
			kind=code(q)&23
		s=maxf(s,floats[q*4+2])
	if kind==0: write(i,0.,0.,0.,0)
	else: write(i,b+.5,NEVER,s+.4 if s<NEVER else NEVER,kind|8)

# Every frame: the clock of the territory, the table when it changed.
func step(clock:float):
	for m in skin: m.set_shader_parameter("floor_clock",clock)
	if not dirty: return
	dirty=false
	image.update(picture())
	near_image.update(near_picture())
