extends "res://rts/tests/own_machine.gd"
# The painter's look at a machine of nodes (brief 262): the stand of poses, but on clean grass beside the landing (its trodden earth lay over the wheels), close pictures of the places that matter,
# and beside every picture its camera (<name>.json), so the lightness of each material can be measured in the frame: blender/own/frame_tone.py.
#   RTS_ONLY as there; near: the close pictures. RTS_PAD: how light the shoes of the track are (Tank.TREAD_PAD).
var posed:="road"

func place(kind:String,wide:float,deep:float,taken:Dictionary,not_near:=Vector2.INF)->Vector2:
	return super.place(kind,wide,deep,taken,not_near)-ahead*6.

func belt_()->ShaderMaterial:
	var m=super.belt_()
	if OS.has_environment("RTS_PAD"): m.set_shader_parameter("pad",float(OS.get_environment("RTS_PAD")))
	return m

func set_pose(pose:String,travel:=0.):
	posed=pose
	super.set_pose(pose,travel)

func shoot(file:String):
	await super.shoot(file)
	var c:Camera3D=root.get_camera_3d()
	var t:=c.global_transform
	var h:=holder.global_transform
	var row=func(v): return [v.x,v.y,v.z]
	FileAccess.open(folder+file+".json",FileAccess.WRITE).store_string(JSON.stringify({pose=posed,size=c.size,keep=c.keep_aspect,projection=c.projection,fov=c.fov,
		eye=[row.call(t.basis.x),row.call(t.basis.y),row.call(t.basis.z),row.call(t.origin)],body=[row.call(h.basis.x),row.call(h.basis.y),row.call(h.basis.z),row.call(h.origin)]}))

# where: metres in the axes of the machine (nose to -z)
func near(name_:String,turn:float,where:Vector3,size:float,dark:=false):
	if not wanted(name_): return
	set_pose("road")
	turn_to(turn)
	buddy.body.visible=false
	if dark: night(true)
	world.view(holder.global_transform*where,size,-35.,world.YAW)
	await shoot(name_)
	if dark: night(false)

func poses(pose:String):
	await super.poses(pose)
	if pose!="road": return
	await near("near_cab",-128.,Vector3(-.3,1.2,-1.4),2.4)
	await near("near_frame",-128.,Vector3(.3,1.7,.5),3.2)
	await near("near_track",-110.,Vector3(1.,.5,-.3),2.6)
	await near("near_rear",-40.,Vector3(.5,1.,1.4),3.)
	await near("near_cabnight",-128.,Vector3(-.3,1.2,-1.4),2.4,true)
	if wanted("near_raider"):
		buddy.body.visible=true
		put_tank(buddy,here,world.YAW-110.)
		holder.visible=false
		world.view(Vector3(here.x,holder.position.y+.6,here.y),3.2,-35.,world.YAW)
		await shoot("near_raider")
		holder.visible=true
