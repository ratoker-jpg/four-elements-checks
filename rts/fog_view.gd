extends Node
# Glue of the module: owns Territory and Vision, feeds the fog pass and the land texture.
# land_texture(): RGBA8, one texel per map cell of 4 m (56x56), as the watched side knows it.
#   R fill 0..1, G faction+1 of 255 (0 nobody; 1 cyan, 2 green, 3 yellow, 4 purple), B side+1 of 255,
#   A 255 while the cell has energy, 0 when its building is lost. Read without filtering.
#   Texel (0,0) is the cell at world corner land_origin(). Own cells are live, foreign ones as last seen.
#   var view=preload("res://rts/fog_view.gd").new()
#   add_child(view)
#   view.setup(main,0)                                   # after main.stage(), 0 = the side we watch
#   view.territory.add("hq0",0,cells,view.plate_radius("hq"))
#   view.vision.set_sources(0,PackedVector4Array([view.eye(tank.position,"tank")]))   # every frame

const Fog=preload("res://rts/fog.gd")
var rules:Dictionary
var territory:Territory
var vision:Vision
var fog
var side=0
var main
var tiles:ImageTexture
var tile_bytes=PackedByteArray()
var stale={}             # cells whose foreign plate changed out of sight
var _look_again=false
var _serial=-1
var _since=0.
var _tiles_wait=0.
var hold=false           # the count may wait a frame (rts/ui/sight.gd)
var wait_dt=0.

var factions=[1,3,2,0]   # side -> faction, the numbers of structure.gd coat()
var plating:Plating      # the drawn floor
var look={}              # cell -> [faction, birth, dark, sink] as drawn for the watched side
var waiting={}           # cell -> clock: falling apart, may be taken anew only after that

func setup(stage,watching:=0,sides:=[1,3,2,0],camps:=[]):
	for part in pieces(stage,watching,sides,camps): part.call()

# The same work cut into pieces: the loading page draws a frame between them. Call them all, in this order.
var _fine=PackedFloat32Array()
func _heights(from:int,to:int):
	var wide=vision.w*2
	for y in range(from,to):
		for x in wide: _fine[y*wide+x]=main.map.ground(main.map.org+Vector2(x+.5,y+.5)*.5)
const BANDS=6
func pieces(stage,watching:=0,sides:=[1,3,2,0],camps:=[])->Array:
	main=stage
	factions=sides
	side=watching
	rules=JSON.parse_string(FileAccess.get_file_as_string("res://rts/vision_rules.json"))
	process_priority=100      # after whatever moves the units
	var out=[func(): territory=Territory.from_map(main.map,rules.territory),
		func():
			vision=Vision.from_map(main.map,territory,rules.vision)
			vision.set_count(sides.size())
			if not camps.is_empty(): vision.ally(camps)
			_fine.resize(vision.w*vision.h*4)]
	for i in BANDS: out.append(func(): _heights(vision.h*2*i/BANDS,vision.h*2*(i+1)/BANDS))
	# the shadows of trees are cut out beforehand, once in a run of the program
	if rules.get("trees",{}).get("on",false):
		var cutter=Shade.new(rules.trees)
		for i in 8: out.append(func(): cutter.prepare(Shade.N*Shade.N*i/8,Shade.N*Shade.N*(i+1)/8))
	return out+[func():
			fog=Fog.new()
			fog.setup(vision,_fine)
			_fine=PackedFloat32Array()
			tile_bytes.resize(territory.size.x*territory.size.y*4)
			tiles=ImageTexture.create_from_image(_tile_image()),
		func(): plating=Plating.new(main.map,rules.get("floor",{})),
		func(): plating.dress(main.ground),
		func(): preload("res://rts/undergrowth.gd").new().dress(main,plating),
		func():
			var compositor=Compositor.new()
			compositor.compositor_effects=[fog]
			main.cam.compositor=compositor]

# The data for whoever draws the land of a side.
func land_texture()->ImageTexture: return tiles
func land_origin()->Vector2: return Vector2(territory.origin)*LandMap.CELL

func eye(pos:Vector3,kind:String)->Vector4:
	return Vector4(pos.x,pos.z,float(rules.sight_cells[kind])*LandMap.CELL,pos.y)
func plate_radius(kind:String)->float:
	return float(rules.plate_radius_cells.get(kind,rules.plate_radius_cells.building))

# New match.
func reset():
	territory.clear()
	vision.forget()
	tile_bytes.fill(0)
	stale.clear()
	wipe()

# Look at the map as another side.
func watch(other:int):
	side=other
	tile_bytes.fill(0)
	stale.clear()
	wipe()
	for k in territory.fill.size(): territory.touched[k]=true
	_serial=-1

func wipe():
	look.clear()
	waiting.clear()
	if plating: plating.clear()

# What is drawn on a cell follows the truth, but a floor that began to fall apart is let to finish.
func draw_floor(k:int):
	if plating==null: return
	var t=territory
	var owner=t.team[k]
	var have=look.get(k)
	if have:
		if have[3]<Territory.NEVER:
			if t.clock<have[3]+Plating.GONE:
				waiting[k]=have[3]+Plating.GONE
				return
			look.erase(k)
			plating.show(k,-1,0.,0.,0.,Vector2.ZERO,rim.bind(k))
		elif owner>=0 and have[0]==factions[owner] and t.sunk[k]==Territory.NEVER:
			if have[2]!=t.dark[k]:
				have[2]=t.dark[k]
				plating.show(k,have[0],have[1],have[2],have[3],t.flow[k],rim.bind(k))
			return
		else:
			have[3]=t.sunk[k] if t.sunk[k]<Territory.NEVER else t.clock
			have[2]=minf(t.dark[k],have[3])
			plating.show(k,have[0],have[1],have[2],have[3],t.flow[k],rim.bind(k))
			waiting[k]=have[3]+Plating.GONE
			return
	if owner<0 or t.sunk[k]<Territory.NEVER: return
	var birth=t.born[k]
	if have and birth>have[3] and t.clock-birth<Plating.GONE*2.: birth=t.clock
	look[k]=[factions[owner],birth,t.dark[k],Territory.NEVER]
	plating.show(k,factions[owner],birth,t.dark[k],Territory.NEVER,t.flow[k],rim.bind(k))
	# plates left out on the old rim are inside now
	for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
		var q=beside(k,d)
		if look.has(q) and look[q][0]==factions[owner] and look[q][3]==Territory.NEVER:
			plating.show(q,look[q][0],maxf(look[q][1],birth),look[q][2],look[q][3],t.flow[q],rim.bind(q),true)

func beside(k:int,d:Vector2i)->int:
	var c=Vector2i(k%territory.size.x,k/territory.size.x)+d
	return c.y*territory.size.x+c.x if c.x>=0 and c.y>=0 and c.x<territory.size.x and c.y<territory.size.y else -1
func rim(d:Vector2i,k:int)->bool:
	var q=beside(k,d)
	return look.has(q) and look[q][0]==look[k][0]

func _tile_image()->Image:
	return Image.create_from_data(territory.size.x,territory.size.y,false,Image.FORMAT_RGBA8,tile_bytes)

# Own plates are always up to date, foreign ones stay as they were last seen (kept in "stale").
func paint(cells:Array):
	var changed=false
	for k in cells:
		var owner=territory.team[k]
		var was=tile_bytes[k*4+2]
		if (owner>=0 and owner!=side) or (was!=0 and was!=side+1 and owner!=side):
			var corner=(Vector2(territory.origin+Vector2i(k%territory.size.x,k/territory.size.x))+Vector2(.25,.25))*LandMap.CELL
			if not (vision.sees(side,corner) or vision.sees(side,corner+Vector2(2,0)) or vision.sees(side,corner+Vector2(0,2)) or vision.sees(side,corner+Vector2(2,2))):
				stale[k]=true
				continue
		stale.erase(k)
		draw_floor(k)
		var level=int(territory.fill[k]*255.) if owner>=0 else 0
		var kind=factions[owner]+1 if owner>=0 else 0
		var power=255 if owner>=0 and territory.dark[k]==Territory.NEVER else 0
		if tile_bytes[k*4]==level and was==owner+1 and tile_bytes[k*4+3]==power: continue
		tile_bytes[k*4]=level
		tile_bytes[k*4+1]=kind
		tile_bytes[k*4+2]=owner+1
		tile_bytes[k*4+3]=power
		changed=true
	if changed: tiles.update(_tile_image())

func publish():
	_serial=vision.serial
	fog.push(vision.bytes(side,false),vision.bytes(side,true))
	_since=0.

# How fast the time of the match goes for the ground: rts/ui/sight.gd sets it, 0 on a pause.
var pace:=1.
# The ground is reckoned this many times a second: a pass goes over every cell of the map, and a plate takes seconds to
# rise. The time between is saved up, never lost, and what is drawn still moves with every frame.
const LAND_HZ=15.
var land_owed:=0.
func _process(dt):
	if pace>0.: land_owed+=minf(dt,.1)*pace      # no longer a step than the match itself takes
	if land_owed>=1./LAND_HZ:
		territory.step(land_owed)
		land_owed=0.
	for k in waiting.keys():
		if territory.clock>=waiting[k]:
			waiting.erase(k)
			territory.touched[k]=true
	plating.step(territory.clock+land_owed)
	_since+=dt
	_tiles_wait+=dt
	# the bytes, the plates and the count never share a frame more than they must
	if vision.serial!=_serial:
		publish()
		_look_again=true
	else:
		# the plates move slowly, 30 times a second is smooth
		if _tiles_wait>=1./30. and not territory.touched.is_empty():
			_tiles_wait=0.
			paint(territory.touched.keys())
			territory.touched.clear()
		elif _look_again and not stale.is_empty():
			_look_again=false
			paint(stale.keys())     # newly seen ground may show foreign plates
		wait_dt+=dt
		if not hold:
			vision.step(wait_dt)
			wait_dt=0.
	fog.blend=_since*vision.cfg.update_hz
