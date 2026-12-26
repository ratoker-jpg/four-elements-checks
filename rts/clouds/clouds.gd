extends Node3D
# Soft shadows of clouds that drift over the map. A cloud is a decal looking straight down: it takes a part of the colour of
# whatever the sun lights below it (ground, water, leaves, stones, houses, tanks), so no material knows about it, and what
# shines by itself (crystals, lamps, shots) keeps its light. Numbers: "clouds" in rts/sky.json, power is the only one of strength.
# The pictures are made by bake.py. Seen only: sight, fog and rules never ask about it.
const SIDE=330.                # the sky repeats after so many metres; the widest view is 155 from corner to corner
const CELLS=6
const TALL=70.                 # from the river bed to the highest crown, with room
# The wave that bends grass and trees (flora.gdshader: sin(time*1.5+x*.31+z*.23)) runs this way and this fast, metres a second.
const WAVE=Vector2(.31,.23)
const WIND=-WAVE*1.5/(.31*.31+.23*.23)
static var on:=true            # the switch of the settings (ui/graphics.gd)
var stage
var sim
var cfg
var list=[]                    # [decal, where it was at the start]
var clock=0.

static func wanted(map_name:String,book:Dictionary)->bool: return book.has("clouds") and map_name in book.clouds.maps

func start(main,match_,book:Dictionary):
	stage=main
	sim=match_
	cfg=book.clouds
	var rng=RandomNumberGenerator.new()
	rng.seed=int(cfg.seed)
	var step=SIDE/CELLS
	for i in CELLS*CELLS:
		var at=Vector2(i%CELLS+.5+rng.randf_range(-.36,.36),i/CELLS+.5+rng.randf_range(-.36,.36))*step
		var size=lerpf(cfg.size[0],cfg.size[1],pow(rng.randf(),1.5))
		var wide=size*rng.randf_range(.68,.95)
		var turn=WIND.angle()+rng.randfn(0.,.45)+(PI if rng.randf()<.5 else 0.)      # drawn out along the wind, no two alike
		var gap=rng.randf()<cfg.gaps
		if gap: continue
		var d=Decal.new()
		d.texture_albedo=load("res://rts/clouds/cloud_%d.png"%(i%6))
		d.size=Vector3(size,TALL,wide)
		d.upper_fade=0.
		d.lower_fade=0.
		d.rotation.y=-turn
		add_child(d)
		list.append([d,at])
	place()

func _process(dt):
	if not is_instance_valid(sim): return
	if not sim.paused: clock+=minf(dt,.1)
	place()

# How much of the sun there is to be taken: all by day, less towards the evening, nothing at night.
func strength()->float:
	return cfg.power*smoothstep(0.,1.,sim.daylight)*clampf(stage.sun.light_energy/noon(),0.,1.)
func noon()->float: return stage.Biomes.table()[stage.biome].sun.energy

func place():
	var power=strength() if on else 0.
	visible=power>.004
	if not visible: return
	var tone=Color(cfg.tone[0],cfg.tone[1],cfg.tone[2],power)
	var eye:Vector3=stage.cam.global_position
	var look:Vector3=-stage.cam.global_basis.z
	var centre=eye+look*(eye.y/maxf(.1,-look.y))      # the ground in the middle of the screen
	for q in list:
		var p:Vector2=q[1]+WIND*clock
		q[0].position=Vector3(centre.x+wrapf(p.x-centre.x,-SIDE*.5,SIDE*.5),0.,centre.z+wrapf(p.y-centre.z,-SIDE*.5,SIDE*.5))
		q[0].modulate=tone
