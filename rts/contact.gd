extends MultiMeshInstance3D
# Soft dark spots where houses and machines stand on the ground (contact.gdshader): one draw for all of them. Rocks, trees and
# deposits have theirs in the ground itself (land_map.gd, occupy). Here are also the three kinds of shadows of the settings.
const MOST=256
const LOW=0
const MEDIUM=1
const HIGH=2
var sim

func start(match_):
	sim=match_
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data=true
	var flat=PlaneMesh.new()
	flat.size=Vector2.ONE
	multimesh.mesh=flat
	multimesh.instance_count=MOST
	multimesh.visible_instance_count=0
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb=AABB(Vector3(-400,-20,-400),Vector3(800,80,800))
	material_override=ShaderMaterial.new()
	material_override.shader=preload("res://rts/contact.gdshader")
	material_override.render_priority=-1

func _process(_dt): if sim and is_instance_valid(sim) and visible: renew()
func renew():
	var n:=0
	var field=sim.field
	for u in sim.units.values():
		if n>=MOST: break
		if not is_instance_valid(u.body): continue      # the match is being put away
		var body:Node3D=u.body
		if not body.visible: continue
		var p:Vector2=u.at if u.building() else u.m.p
		if not sim.on_screen(p): continue
		var c:Color
		if u.building(): c=Color(u.half*.86,u.half*.86,3.2,.92*smoothstep(0.,.35,u.progress))
		else:
			# the water has no ground to be dark on
			if u.m.wet: continue
			# a wall of rock, a drop or a bank near by: the spot ends before it, or it would hang in the air
			var free:=maxf(.15,field.space(p)-u.m.half_w)
			if u.c:
				# rolling over, the hull leaves the ground; on its back it lies on it again
				var roll:float=body.visual.rotation.z
				c=Color(body.width,body.length_z*.95,minf(1.25,free),.95*absf(cos(roll)))
			else: c=Color((body.see_arm if "see_arm" in body else body.arm)+.3,(body.see_reach if "see_reach" in body else body.reach)*.95,minf(1.3,free),.95)
		var turn:=body.global_basis.orthonormalized()
		multimesh.set_instance_transform(n,Transform3D(turn,body.global_position+turn.y*.07))
		multimesh.set_instance_custom_data(n,c)
		n+=1
	multimesh.visible_instance_count=n

# The light of a kind of shadows. Low: a cheap hard edge. Medium: the edge grows softer away from the wall. High: corners and
# the foot of everything are shaded as well. In none of them is a shadow black: the light of the sky stays in it.
static func light(sun:DirectionalLight3D,e:Environment,kind:int):
	RenderingServer.directional_shadow_atlas_set_size([2048,4096,4096][kind],true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_LOW,RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][kind])
	sun.light_angular_distance=1.6 if kind>LOW else 0.
	sun.shadow_opacity=.86
	if e==null: return
	e.ssao_enabled=kind==HIGH
	if kind!=HIGH: return
	e.ssao_radius=3.2
	e.ssao_intensity=4.5
	e.ssao_power=1.25
	e.ssao_light_affect=.85
	e.ssao_ao_channel_affect=0.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM,true,.5,2,50.,300.)
