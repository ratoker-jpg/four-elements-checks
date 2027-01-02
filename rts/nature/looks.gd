extends RefCounted
# The new look of every country (briefs 106 and 116), laid over rts/biomes.json: that table belongs to the marks of the baked maps
# and stays as it is. RTS_NATURE=off shows it unchanged.
#   picture   skin of the land, dirt, gravel, face of a rock (blender/nature/pack.py); only the one of the map on the stage is loaded
#   ground    colours of land.gdshader, only those that differ from biomes.json
#   stone     colours of stone.gdshader and rock.gdshader: rock, foot (what lies at the foot of a stone) and cap (what lies on top of it)
#   grass     kinds of rts/nature/grass.gd and how thick they stand
const BOOK={
	"green":{"picture":"res://rts/nature/ground.png",
		"stone":{"rock":[.275,.238,.255],"soil":[.255,.180,.095],"moss_deep":[.085,.150,.016],"moss_light":[.300,.400,.060],"mossy":1.,"cover":0.,"beds":0.},
		"nest":[.66,.67,.74]},
	"snow":{"picture":"res://rts/nature/ground_snow.png",
		"ground":{"land_deep":[.545,.590,.655],"land_light":[.775,.775,.765],"land_low":[.90,.92,.97],"straw":[.235,.190,.095],"road_deep":[.205,.165,.135],"road_light":[.330,.275,.225],"bank_deep":[.34,.40,.47],"bank_light":[.52,.59,.66],"ridge_much":1.35},
		"stone":{"rock":[.200,.205,.235],"soil":[.640,.670,.715],"moss_deep":[.600,.650,.720],"moss_light":[.840,.840,.835],"mossy":.10,"cover":1.,"beds":0.},
		"nest":[.80,.82,.88]},
	"sand":{"picture":"res://rts/nature/ground_sand.png",
		"ground":{"land_deep":[.500,.320,.145],"land_light":[.755,.560,.300],"land_low":[.90,.84,.79],"soil_deep":[.330,.160,.080],"soil_light":[.480,.255,.130],"straw":[.560,.440,.200],"road_deep":[.330,.170,.085],"road_light":[.470,.275,.150],"pebble_deep":[.330,.205,.130],"pebble_light":[.560,.400,.260],"ridge_much":.45},
		"stone":{"rock":[.455,.225,.115],"soil":[.640,.455,.235],"moss_deep":[.500,.335,.165],"moss_light":[.700,.515,.275],"mossy":.20,"cover":.16,"beds":1.},
		"nest":[.80,.76,.76]},
	"ash":{"picture":"res://rts/nature/ground_ash.png",
		"ground":{"land_deep":[.112,.113,.120],"land_light":[.200,.202,.210],"land_low":[.84,.84,.86],"straw":[.290,.290,.295],"road_deep":[.270,.200,.150],"road_light":[.410,.320,.245],"pebble_deep":[.090,.082,.085],"pebble_light":[.260,.235,.225],"ridge_much":.55},
		"stone":{"rock":[.120,.104,.112],"soil":[.250,.215,.195],"moss_deep":[.200,.178,.165],"moss_light":[.360,.325,.295],"mossy":.30,"cover":.34,"beds":0.},
		"nest":[.92,.86,.88]},
}
static func has(country:String)->bool: return BOOK.has(country)
static func of(country:String,part:String,usual=null): return BOOK.get(country,{}).get(part,usual)
# A colour of the ground as the new look has it: the number of biomes.json where nothing is said here.
static func ground(country:String,title:String)->Color:
	var v=of(country,"ground",{}).get(title)
	if v==null: v=preload("res://rts/biomes.gd").table().get(country,{}).get("ground",{}).get(title,[.5,.5,.5])
	return Color(v[0],v[1],v[2])
