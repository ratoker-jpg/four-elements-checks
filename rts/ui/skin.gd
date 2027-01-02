extends RefCounted
# The look of the interface: colours, factions, the font, pictures of the models, icons drawn to the exact pixel size.
const TXT=Color("f3f9fa")
const DIM=Color("d0dcdf")
const LINE=Color(.90,.97,1.,.20)
const HAIR=Color(.90,.97,1.,.11)
const OFF=Color(.88,.95,.98,.42)
const MINERAL=Color("8fd6ff")
const RAW=Color("cdd6da")
const ENERGY=Color("ffc24a")              # energy, and everything that is lacking
const SHADE=Color(.42,.48,.52)          # a picture of what is not open yet
const FACTIONS=["cyan","green","yellow","purple"]
static var COATS={"cyan":Color("45cdf2"),"green":Color("6fd257"),"yellow":Color("f6cc3b"),"purple":Color("b57cf2")}
static var TITLES={"cyan":"Голубые","green":"Зелёные","yellow":"Жёлтые","purple":"Фиолетовые"}
const HERE="res://rts/ui/"
const MIN_PX=11                           # no text is ever smaller on the screen

static var sides=["green","purple","cyan","yellow"]    # factions by team; the first is not always the player
static var me=0
static var atlas:Texture2D
static var places={}

static func own()->Color: return COATS[sides[me]]
static func coat(team:int)->Color: return COATS[sides[team]]
static func ink(team:int)->Color: return coat(team).darkened(.84)
# Small words over a number: the colour of the side, light enough to read.
static func label()->Color: return own().lerp(Color("eef8fa"),.52)
static func tint(what:String)->Color: return {"mineral":MINERAL,"energy":ENERGY}.get(what,own())
static func dress(factions:Array,player:=0):
	sides=factions.duplicate()
	me=player

# ---------- pictures of the models, see bake_pictures.gd ----------
static func load_atlas():
	var book=JSON.parse_string(FileAccess.get_file_as_string(HERE+"pictures/atlas.json"))
	places=book.at
	var im=Image.new()
	im.load_png_from_buffer(FileAccess.get_file_as_bytes(HERE+"pictures/atlas.png"))
	im.generate_mipmaps()
	atlas=ImageTexture.create_from_image(im)
# Where in the atlas the thing of this side is, or null.
static func picture(name:String,team:=0):
	if atlas==null: load_atlas()
	var at=places.get(name+"_"+sides[team],places.get(name))
	if Tank.own_models: at=places.get("own_"+name+"_"+sides[team],at)      # the tank in the picture is the one of the game
	return Rect2(at[0],at[1],at[2],at[3]) if at!=null else null

static var fonts={}
static var files=[]
static var pictures={}
static var sources={}

# Manrope of one weight, 200..800: the Latin file, Cyrillic as its fallback.
static func font(weight:int)->Font:
	if fonts.has(weight): return fonts[weight]
	if files.is_empty():
		for name in ["latin","cyrillic"]:
			var f=FontFile.new()
			f.data=FileAccess.get_file_as_bytes(HERE+"fonts/manrope-%s.woff2"%name)
			f.antialiasing=TextServer.FONT_ANTIALIASING_GRAY
			f.hinting=TextServer.HINTING_NONE
			f.subpixel_positioning=TextServer.SUBPIXEL_POSITIONING_AUTO
			files.append(f)
	var tag=TextServerManager.get_primary_interface().name_to_tag("wght")
	var pair=[]
	for f in files:
		var v=FontVariation.new()
		v.base_font=f
		v.variation_opentype={tag:weight}
		pair.append(v)
	pair[0].fallbacks=[pair[1]] as Array[Font]
	fonts[weight]=pair[0]
	return pair[0]

# White picture of an icon, "wide" pixels across.
static func icon(name:String,wide:int)->Texture2D:
	if name=="element": name="element_"+sides[me]
	var key=name+str(wide)
	if pictures.has(key): return pictures[key]
	var im=Image.new()
	im.load_svg_from_buffer(source(name)[0],wide/source(name)[1].x)
	im.generate_mipmaps()
	var t=ImageTexture.create_from_image(im)
	pictures[key]=t
	return t

# Coloured picture of a resource, "wide" pixels across: icons of ui/art.
static func art(name:String,wide:int)->Texture2D:
	if name=="element": name="element_"+sides[me]
	var key="art/"+name+str(wide)
	if pictures.has(key): return pictures[key]
	var im=Image.new()
	im.load_svg_from_buffer(FileAccess.get_file_as_bytes(HERE+"art/"+name+".svg"),wide/48.)
	im.fix_alpha_edges()
	im.generate_mipmaps()
	pictures[key]=ImageTexture.create_from_image(im)
	return pictures[key]

# Drawn icon of a command, "wide" pixels across, or null: the atlas of tools/icons/make.py. Brought down once for every size
# with a sharp filter; the card itself would only smear it.
static var command_atlas:Image
static var perk_atlas:Image           # the halves of the pairs, larger
static var buff_atlas:Image           # the signs of the buffs on the objects, tools/icons/objects.py
static var command_places={}
const COMMAND_NAMES={"back":"deliver","energy":"energy_low",
	# the pairs of brief 102 borrow drawn icons until their own are made
	"harvester_cargo":"gather","harvester_speed":"move","builder_floor":"outpost_plot","builder_fast":"build","laboratory_fast":"research",
	"laboratory_cheap":"separator_elements","reactor_long":"clock","reactor_strong":"move","shield_wide":"titan_cover","shield_hard":"wasp_steady",
	# the three pairs of brief 196, the same way
	"flamethrower_soot":"vulcan_cool","flamethrower_scorch":"vulcan_fury","dictator_tower":"wasp_eye","dictator_shield":"railgun_whole",
	"thunder_wide":"viking_close","thunder_narrow":"smoky_crit",
	"twins_spin":"smoky_reload","twins_ball":"smoky_crit","ricochet_next":"titan_return","ricochet_straight":"railgun_quick"}
static func drawn(name:String,wide:int)->Texture2D:
	if command_atlas==null:
		command_places=JSON.parse_string(FileAccess.get_file_as_string(HERE+"commands/atlas.json")).at
		command_atlas=Image.new()
		command_atlas.load_png_from_buffer(FileAccess.get_file_as_bytes(HERE+"commands/atlas.png"))
		perk_atlas=Image.new()
		perk_atlas.load_png_from_buffer(FileAccess.get_file_as_bytes(HERE+"commands/perks.png"))
		var more=JSON.parse_string(FileAccess.get_file_as_string(HERE+"commands/perks.json")).at
		for n in more: command_places[n]=more[n]+[1]
		buff_atlas=Image.new()
		buff_atlas.load_png_from_buffer(FileAccess.get_file_as_bytes(HERE+"commands/objects.png"))
		more=JSON.parse_string(FileAccess.get_file_as_string(HERE+"commands/objects.json")).at
		for n in more: command_places[n]=more[n]+[2]
	name=COMMAND_NAMES.get(name,name)
	if not command_places.has(name): name+="_"+sides[me]
	if not command_places.has(name): return null
	var key="drawn/"+name+str(wide)
	if not pictures.has(key):
		var at=command_places[name]
		var im=(command_atlas if at.size()<5 else [perk_atlas,buff_atlas][at[4]-1]).get_region(Rect2i(at[0],at[1],at[2],at[3]))
		im.premultiply_alpha()
		im.resize(wide,wide,Image.INTERPOLATE_LANCZOS)
		for y in wide:
			for x in wide:
				var c=im.get_pixel(x,y)
				if c.a>0.: im.set_pixel(x,y,Color(minf(1.,c.r/c.a),minf(1.,c.g/c.a),minf(1.,c.b/c.a),c.a))
		im.fix_alpha_edges()
		pictures[key]=ImageTexture.create_from_image(im)
	return pictures[key]

# [bytes of the svg, its size]
static func source(name:String)->Array:
	if sources.has(name): return sources[name]
	var path=HERE+"icons/"+name+".svg"
	if not FileAccess.file_exists(path):
		push_error("no icon "+name)
		path=HERE+"icons/alert.svg"
	var bytes=FileAccess.get_file_as_bytes(path)
	var head=bytes.get_string_from_utf8()
	var wh=head.split("viewBox=\"0 0 ")[1].split("\"")[0].split(" ")
	sources[name]=[bytes,Vector2(float(wh[0]),float(wh[1]))]
	return sources[name]

static func clock(seconds:float)->String: return "%d:%02d"%[int(seconds)/60,int(seconds)%60]
static func comma(v:float)->String: return ("%.1f"%v).replace(".",",")
