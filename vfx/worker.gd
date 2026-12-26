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

# Kept once read: a scene nobody holds is read from the disk again for every new machine.
static var scenes={}
static func scene(kind:String)->PackedScene:
	if not scenes.has(kind): scenes[kind]=load("res://"+kind+".tscn")
	return scenes[kind]

func setup(kind:String,kg:float):
	mass=kg
	rig=scene(kind).instantiate()
	add_child(rig)
	rig.set_color(1)
	var track=rig.parts.TrackL
	var box=track.get_aabb()
	arm=absf(track.position.x+box.get_center().x)
	width=box.size.x
	reach=-box.position.z-track.position.z
	rest_y=-box.position.y-track.position.y-.01
	for key in rig.parts:
		var part=rig.parts[key]
		if key.begins_with("Wheel") or key.begins_with("Track"):
			chassis.append([part,part.transform])
		if part is MeshInstance3D: body.append(part)

func payload():
	return rig.load_level*.01 if rig.has_method("set_load") else 0.

func speed_factor():
	return 1./(1.+payload()*maxf(0.,-basis.z.y)*2.1)

func step(effects,dt):
	var load_fraction=payload()
	var state=effects.update_vehicle(self,dt,mass+PAYLOAD_KG*load_fraction,arm,width,reach)
	rig.position.y=rest_y-.065*load_fraction-(rig.squat if "squat" in rig else 0.)
	rig.rotation.x=state.pitch
	var contact=rig.transform.affine_inverse()
	for pair in chassis:
		var pose=pair[1]
		pose.origin.y+=rest_y
		pair[0].position=contact*pose.origin
		if pair[0].name.begins_with("Track"): pair[0].rotation.x=-state.pitch
	for part in body:
		part.set_instance_shader_parameter("wetness",state.wet)
		part.set_instance_shader_parameter("chassis_y",global_position.y)
	rig.travel=Vector2(state.lanes[0].phase,state.lanes[1].phase)
	rig.roll(0.)

func destroy():
	preload("res://destroy.gd").begin(self)
