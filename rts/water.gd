extends RefCounted
# Water and roads of the duel (rules, section 10): the ford and the shallows slow, a road speeds up. A match switches
# it on by giving this to its fleet and its fight; the older modes have none. Numbers: rules.json, "water" and "road".
const GRASS=.3         # what field.gd adds to the cost of a node on grass
const SLACK=1.5        # metres of extra water a shortcut may take over the path it replaces
var map:LandMap
var cfg:Dictionary
var road:Dictionary
var traits              # speed of each faction on water and on its own ground; null outside a duel

func _init(map_):
	map=map_
	var rules=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json"))
	cfg=rules.water
	road=rules.road

# Below the water line and not on a ramp, a plateau or a bridge deck. Stones on the bed are water too.
func at(p:Vector2)->bool:
	return map.sample(map.wet,p)<0. and map.sample(map.hi,p)<0. and map.sample(map.slope_f,p)<0. and not map.bridge_at(p)

# The road itself, the deck of a bridge and the paved part of a ramp.
func paved(p:Vector2)->bool:
	var under=map.footing(p)
	if under=="road" or under=="bridge": return true
	return under=="ramp" and map.sample(map.dirt_top if map.sample(map.hi,p)>0. else map.dirt,p)<0.

# Every step of every machine, docking ones included.
func step(m,dt:float):
	var p:Vector2=m.p
	if p!=m.asked:
		m.asked=p
		# most of the map is squares of one kind: grass and road, bridge, ford and water need no measuring
		var kind:int=map.plain_kind(p)
		if kind<0 or kind==3 or kind==6:
			m.wet=at(p)
			m.road=road.on and not m.wet and paved(p)
		else:
			m.wet=kind>=4
			m.road=road.on and (kind==1 or kind==2)
	var speed:float=cfg.speed
	var want:float=traits.pace(m.team,p,m.tank!=null,m.wet,speed) if traits else (speed if m.wet else 1.)
	if m.rover>0. and not m.road: want=maxf(want,1.)*(m.rover if not m.wet else 1.)      # grass like a road, water like dry land
	if m.road: want*=float(road.speed)
	if m.builder and traits: want*=traits.builder_pace(m)
	elif not m.tank and traits: want*=traits.harvester_pace(m.team)
	if m.wade!=want: m.wade=move_toward(m.wade,want,(1.-speed)*dt/float(cfg.fade))
	if m.tank: m.tank.ground=m.wade

# A route counts time: grass costs as much more than the road as the road is faster, and water costs more than any
# open land, so a road or a short dry way round wins exactly when it is quicker. Returns the former weights.
func price(p:Vector2,w:float)->float:
	if at(p): return maxf(w,cfg.land_dearest)*cfg.route
	return w-GRASS+float(road.speed)-1. if road.on and map.footing(p)=="grass" else w
func weigh(field)->Dictionary:
	field.water=self
	field.flip()
	lay(field)
	field.flip()
	return lay(field)
func lay(field)->Dictionary:
	var was={}
	var paths:AStarGrid2D=field.paths
	for x in range(paths.region.position.x,paths.region.end.x):
		for y in range(paths.region.position.y,paths.region.end.y):
			var c=Vector2i(x,y)
			if paths.is_point_solid(c): continue
			var p=Vector2(c)*2.
			var w:float=paths.get_point_weight_scale(c)
			var now:float=field.price(p,field.space(p))
			if now==w: continue
			was[c]=w
			paths.set_point_weight_scale(c,now)
	return was

# Metres of water on the straight from a to b.
func span(a:Vector2,b:Vector2)->float:
	var length=a.distance_to(b)
	var n=ceili(length)
	var wet=0.
	for i in n:
		if at(a.lerp(b,(i+.5)/n)): wet+=length/n
	return wet

# Would driving straight from p to q go through more water than following the path up to node `end`?
# Without this the drivers would cut the corner of the dry way round that the route has found.
func cuts(p:Vector2,q:Vector2,path:PackedVector2Array,start:int,end:int)->bool:
	var straight=span(p,q)
	if straight<=SLACK: return false
	var along=0.
	var from=p
	for i in range(start,mini(end+1,path.size())):
		along+=span(from,path[i])
		from=path[i]
	along+=span(from,q)
	return straight>along+SLACK
