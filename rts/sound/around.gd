extends RefCounted
# What the land itself says where the camera looks (brief 184): the river, the wood, the lava. Numbers: sound.json, "nature".
# A grid of points over the screen, twice a second; only what the player has explored is heard.
const Woods=preload("res://rts/woods.gd")
const Landmarks=preload("res://rts/dressing/landmarks.gd")
var sim
var me:int
var cfg:Dictionary
var cone:Array[Vector2]=[]       # the volcanoes of this map: the lava the ground shader does not draw

func _init(the_sim,team:int,numbers:Dictionary):
	sim=the_sim
	me=team
	cfg=numbers
	# without a picture the land is not dressed and there is no volcano; a mark left from an earlier map does not count
	var mark:Array=Landmarks.PLACES.get(sim.stage.map_name,[""])
	if mark[0]=="volcano" and str(sim.stage.get_meta("landmark",""))=="volcano":
		for q in Landmarks.stood:
			var at:=Vector2(q[1].origin.x,q[1].origin.z)
			if not at in cone: cone.append(at)

# "water", "forest", "lava" -> [gain 0..1, side -0.6..0.6]; what is not in sight is not in the answer.
func look(focus:Vector2,right:Vector2,down:Vector2,size:float)->Dictionary:
	var map=sim.stage.map
	var green:bool=sim.stage.biome=="green"
	var ash:bool=sim.stage.biome=="ash"
	var sum={"water":0.,"forest":0.,"lava":0.}
	var side={"water":0.,"forest":0.,"lava":0.}
	for x in range(-3,4):
		for y in range(-2,3):
			var p:Vector2=focus+right*(x*size*.27)+down*(y*size*.3)
			if not (sim.explored.is_null() or sim.explored.call(me,p)): continue
			var here={}
			if map.surface_at(p) in ["water","ford"]: here.water=1.
			if green: here.forest=wood(p)
			if ash: here.lava=lava(p)
			for name in here:
				sum[name]+=here[name]
				side[name]+=here[name]*x/3.
	var out={}
	for name in sum:
		if sum[name]>0.: out[name]=[clampf(sqrt(sum[name]/float(cfg.full[name])),0.,1.),clampf(side[name]/sum[name],-.6,.6)]
	return out

# 0..1: how thick the standing wood is around a point; felled, dry trees and stumps say nothing.
func wood(p:Vector2)->float:
	var woods=sim.woods
	var reach:=float(cfg.tree_reach_m)
	var n:=0
	for i in Woods.around(woods.tree_cells,p,reach):
		var t=woods.list[i]
		if t.state==Woods.STANDS and t.kind<Woods.DRY and p.distance_squared_to(t.at)<reach*reach:
			n+=1
			if n>=int(cfg.trees_thick): break
	return float(n)/float(cfg.trees_thick)

# 0..1: the glowing seams of the ash country, by the same rule as land.gdshader draws them.
func lava(p:Vector2)->float:
	var reach:=float(cfg.volcano_m)
	for at in cone: if p.distance_squared_to(at)<reach*reach: return 1.
	var glow:=smoothstep(.62,.72,noise(p*.062+Vector2(51,51))*.8+noise(p*.21+Vector2(8,8))*.2)
	if glow<=0.: return 0.
	var map=sim.stage.map
	if map.surface_at(p)!="grass": return 0.
	# as the mesh of the ground has it: on a plateau only the mouth of a ramp counts as a road and there is no water
	if map.sample(map.hi,p)>0.: return glow*smoothstep(2.2,4.5,map.sample(map.dirt_top,p))
	return glow*smoothstep(2.2,4.5,map.sample(map.dirt,p))*smoothstep(2.,4.,map.sample(map.wet,p))

# n() of land.gdshader
static func noise(p:Vector2)->float:
	var i:=p.floor()
	var u:=p-i
	u=u*u*(Vector2(3,3)-2.*u)
	return lerpf(lerpf(spot(i),spot(i+Vector2(1,0)),u.x),lerpf(spot(i+Vector2(0,1)),spot(i+Vector2.ONE),u.x),u.y)
static func spot(p:Vector2)->float:
	var x:=((int(p.x)&0xffffffff)*1597334673)&0xffffffff
	var y:=((int(p.y)&0xffffffff)*3812015801)&0xffffffff
	var h:=((x^y)*1597334673)&0xffffffff
	return float((h^(h>>15))&0xffff)/65535.
