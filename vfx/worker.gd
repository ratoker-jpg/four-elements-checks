extends Node3D
# Keep the p06 rig intact. Suspension moves the sprung assembly only.
const PAYLOAD_KG=1450.
var rig
var arm
var width
var reach
var mass
var chassis=[]
var rest_y
var body=[]
# What the picture reckons with (tracks and prints; blot of shade, ring of selection, click, lamps), metres. arm, width and reach are the sizes
# of the rules (auto/fleet.gd): for our own machines they stay those of the old ones, only the picture changed.
const OWN={"builder":preload("res://builder_own.gd"),"harvester":preload("res://harvester_own.gd")}
var lamp_shift=0.
var look_arm
var look_width
var look_reach
var see_arm
var see_reach
var lamps=PackedVector3Array()      # where the lights of the nose are, in the axes of the rig; empty: by arm and reach (rts/night_lamps.gd)
static var sizes={}                 # arm, width, reach of the old scene of a kind

# Kept once read: a scene nobody holds is read from the disk again for every new machine.
static var scenes={}
static func scene(kind:String)->PackedScene:
	if not scenes.has(kind): scenes[kind]=load("res://"+kind+".tscn")
	return scenes[kind]

func setup(kind:String,kg:float):
	mass=kg
	var own=OWN.has(kind) and OWN[kind].usable()
	rig=OWN[kind].new() if own else scene(kind).instantiate()
	add_child(rig)
	rig.set_color(1)
	if own:
		var was=old_sizes(kind)
		arm=was.x
		width=was.y
		reach=was.z
		rest_y=0.
		look_arm=rig.BELT_ARM
		look_width=rig.BELT_WIDE
		look_reach=rig.BELT_LONG
		see_arm=rig.HALF_WIDE-.27
		see_reach=rig.HALF_LONG
		lamps=PackedVector3Array(rig.LAMPS)
	else:
		var track=rig.parts.TrackL
		var box=track.get_aabb()
		arm=absf(track.position.x+box.get_center().x)
		width=box.size.x
		reach=-box.position.z-track.position.z
		rest_y=-box.position.y-track.position.y-.01
		look_arm=arm
		look_width=width
		look_reach=reach
		see_arm=arm
		see_reach=reach
	for key in rig.parts:
		var part=rig.parts[key]
		# our own builder has the frames of its tracks as a part of their own ("Ground"): they stay on the ground with the wheels
		if key.begins_with("Wheel") or key.begins_with("Track") or (own and key=="Ground"):
			chassis.append([part,part.transform])
		if part is MeshInstance3D: body.append(part)

static func old_sizes(kind:String)->Vector3:
	if not sizes.has(kind):
		var was=scene(kind).instantiate()
		var track=was.find_child("TrackL",true,false)
		var box=track.get_aabb()
		sizes[kind]=Vector3(absf(track.position.x+box.get_center().x),box.size.x,-box.position.z-track.position.z)
		was.free()
	return sizes[kind]

func payload():
	return rig.load_level*.01 if rig.has_method("set_load") else 0.

func speed_factor():
	return 1./(1.+payload()*maxf(0.,-basis.z.y)*2.1)

func step(effects,dt):
	var load_fraction=payload()
	var state=effects.update_vehicle(self,dt,mass+PAYLOAD_KG*load_fraction,look_arm,look_width,look_reach)
	rig.position.y=rest_y-(rig.sag if "sag" in rig else .065)*load_fraction-(rig.squat if "squat" in rig else 0.)
	rig.rotation.x=state.pitch
	var contact=rig.transform.affine_inverse()
	for pair in chassis:
		var pose=pair[1]
		pose.origin.y+=rest_y
		if "shift" in rig: pose.origin.z-=rig.shift          # our harvester goes ahead of its place into the ore
		pair[0].position=contact*pose.origin
		if pair[0].name.begins_with("Track") or pair[0].name=="Ground": pair[0].rotation.x=-state.pitch
	for part in body:
		part.set_instance_shader_parameter("wetness",state.wet)
		part.set_instance_shader_parameter("chassis_y",global_position.y)
	rig.travel=Vector2(state.lanes[0].phase,state.lanes[1].phase)
	if "shift" in rig and rig.shift!=lamp_shift:
		lamp_shift=rig.shift
		lamps=PackedVector3Array(rig.LAMPS.map(func(l): return l-Vector3(0,0,lamp_shift)))
	rig.roll(0.)

func destroy():
	preload("res://destroy.gd").begin(self)
