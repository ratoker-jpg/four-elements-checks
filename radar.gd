extends "res://rts/tiered.gd"
# Radar. The dish goes round slowly; signal_caught(from) sends one short wave of light along its rim, from the side of the find.
const ROUND=16.
const WAVE=1.1
var wave=9.
var from_=0.

func setup_effects():
	working=true
	var m=ShaderMaterial.new()
	m.shader=preload("res://rim.gdshader")
	moving.Wave.material_override=m
	moving.Wave.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# point: where it was found, in the world.
func signal_caught(point=null):
	wave=0.
	from_=0.
	if point is Vector3:
		var p=global_transform.affine_inverse()*point
		from_=wrapf(atan2(p.x,p.z)-moving.Dish.rotation.y,-PI,PI)/TAU

func advance(dt:float):
	wave+=dt
	super.advance(dt)

func animate():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var turn=Basis(Vector3.UP,-clock*TAU/ROUND) if progress==1. else Basis()
	for name in ["Dish","Wave"]: moving[name].transform=Transform3D(turn,Vector3.ZERO)
	moving.Dish.set_instance_shader_parameter("glow",.72*on)
	var w=moving.Wave
	w.set_instance_shader_parameter("power",on)
	w.set_instance_shader_parameter("start",from_)
	w.set_instance_shader_parameter("age",clampf(wave/WAVE,0.,1.))
	w.set_instance_shader_parameter("faction",coat(color_index))

func validate_motion():
	for name in ["Dish"]:
		for p in moving[name].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var v:Vector3=moving[name].transform*p
			# five metres up the rim may look a little over the line of the cell
			assert(Vector2(v.x,v.z).length()<2.10 and v.y>2.8)
