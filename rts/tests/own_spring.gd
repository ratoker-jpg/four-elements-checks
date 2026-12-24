extends SceneTree
# The paw of an own tank close from the side on rough ground: arm, spring, big wheel. RTS_OWN_TANKS=1 auto/run.ps1 own_spring -> RTS_RUN_DIR/spring.avi
# The ground is raised by the same rule as the wheels feel it (bump in vfx/own_life.gdshaderinc), so what one sees is what lifts the wheel.
static var KIT:=(OS.get_environment("RTS_KIT") if OS.has_environment("RTS_KIT") else "wasp,smoky").split(",")
const SECONDS=6.
var cam=Camera3D.new()
var t
var clock=0.
var way=0.
func _initialize(): go.call_deferred()
func bump(p:Vector2)->float:
	return .048*maxf(sin(p.x*5.1+p.y*2.3)*.55+sin(p.y*7.7-p.x*3.9+1.7)*.45,-.15)
func ground():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step=.06
	for i in 90:
		for k in 330:
			var a=Vector2(-2.7+i*step,-11.+k*step)
			for q in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
				var p=a+q*step
				st.add_vertex(Vector3(p.x,bump(p)-.004,p.y))
	st.generate_normals()
	var m=StandardMaterial3D.new()
	m.albedo_color=Color("7c6a4d")
	m.roughness=1.
	var g=MeshInstance3D.new()
	g.mesh=st.commit()
	g.material_override=m
	root.add_child(g)
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var e=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("3a3d42")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("a9bccb")
	e.ambient_light_energy=.7
	cam.environment=e
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=1.75
	cam.far=60.
	root.add_child(cam)
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-38,50,0)
	sun.light_energy=1.3
	sun.shadow_enabled=true
	root.add_child(sun)
	ground()
	t=Tank.new()
	root.add_child(t)
	t.setup(KIT[0],KIT[1],"green",int(OS.get_environment("RTS_LEVEL")),int(OS.get_environment("RTS_LEVEL")))
	t.set_process(false)
	t.set_physics_process(false)
	process_frame.connect(tick)
func tick():
	clock+=1./60.
	var pace=1.5*smoothstep(0.,1.,clock)*(1.-smoothstep(SECONDS-1.2,SECONDS-.4,clock))
	way+=pace/60.
	t.position=Vector3(0,0,5.-way)
	t.hull_life=Vector4(1.,clock*9.,0,0)
	t.show_life()
	var phase=fposmod(way*t.belt_cycles_per_m,1.)
	for m in t.meshes: if not t.turret.is_ancestor_of(m): m.set_instance_shader_parameter(&"belt_phase",Vector2(phase,phase))
	if t.belt_mesh: t.belt_mesh.set_instance_shader_parameter(&"belt_phase",Vector2(phase,phase))
	cam.rotation_degrees=Vector3(-12,62,0)
	cam.position=t.position+Vector3(.5,.42,-.78)+cam.basis.z*20.
	if clock>SECONDS:
		process_frame.disconnect(tick)
		print("END spring")
		quit()
