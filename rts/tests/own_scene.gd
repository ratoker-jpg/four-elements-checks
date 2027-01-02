extends SceneTree
# Our own tanks beside the present ones: RTS_OWN_TANKS=1 auto/run.ps1 own look    -> RTS_RUN_DIR/own/*.png
#   pair   old and new from the game height and close;  sides  four colours with the harvester and the builder;  tilt  the gun at its limits
var folder=""
static var LEVEL:=int(OS.get_environment("RTS_LEVEL"))       # M0 to M3
var cam=Camera3D.new()
var sun=DirectionalLight3D.new()
func _initialize(): go.call_deferred()
func room():
	var e=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("56683a")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("a9bccb")
	e.ambient_light_energy=.55
	cam.environment=e
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.far=200.
	root.add_child(cam)
	sun.rotation_degrees=Vector3(-50,-30,0)
	sun.light_energy=1.3
	sun.shadow_enabled=true
	root.add_child(sun)
	var floor_=MeshInstance3D.new()
	floor_.mesh=PlaneMesh.new()
	floor_.mesh.size=Vector2(80,80)
	var m=StandardMaterial3D.new()
	m.albedo_color=Color("6f7a4c")
	m.roughness=1.
	floor_.material_override=m
	root.add_child(floor_)
func save(file:String):
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+file+".png")
func tank(at:Vector3,own:bool,color:String,yaw:=0.,hull:="viking",gun:="thunder",level:=LEVEL):
	Tank.own_models=own
	var t=Tank.new()
	root.add_child(t)
	# RTS_HULL3: a hull for the gun M3 while its own is not ready
	var under=int(OS.get_environment("RTS_HULL3")) if own and level==3 and OS.has_environment("RTS_HULL3") else level
	if own and OS.has_environment("RTS_HULL_LEVEL"): under=int(OS.get_environment("RTS_HULL_LEVEL"))      # the hull of another level than the gun
	t.setup(hull,gun,color,under,level)
	t.set_process(false)
	t.set_physics_process(false)
	t.position=at
	t.rotation.y=deg_to_rad(yaw)
	return t
func aim(at:Vector3,size:float,yaw:=45.,pitch:=-35.):
	cam.rotation_degrees=Vector3(pitch,yaw,0)
	cam.position=at+cam.basis.z*60.
	cam.size=size
func clear():
	for n in root.get_children(): if n is Tank or n.has_meta("prop"): n.free()
# RTS_LADDER=1: the four levels in one row from four sides, in the four colours, and low from the ground, where a gap would show
func ladder():
	var r=Vector3(1,0,-1).normalized()
	for yaw in [150,60,-30,240]:
		for k in 4: tank(r*(k-1.5)*(4.1 if yaw in [150,-30] else 4.4),true,"green",yaw,"viking","thunder",k)
		aim(Vector3(0,.4,0),9.6)
		await save("row_%d"%yaw)
		clear()
	var i=0
	for c in ["cyan","green","yellow","purple"]:
		for k in 4: tank(r*(k-1.5)*4.6+Vector3(1,0,1).normalized()*(i-1.5)*6.2,true,c,150.,"viking","thunder",k)
		i+=1
	aim(Vector3(0,.4,0),17.)
	await save("colours")
	clear()
	for q in [["front",45.,-4.],["corner",0.,-7.],["side",-45.,-4.],["back",225.,-6.],["above",20.,-60.]]:
		tank(Vector3.ZERO,true,"green",225.)
		aim(Vector3(0,.42,0),2.9 if q[0] in ["front","back"] else 4.)
		cam.rotation_degrees=Vector3(q[2],q[1],0)
		cam.position=Vector3(0,.42,0)+cam.basis.z*60.
		await save("low_"+q[0])
		clear()
	print("END own")
	quit()
func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/own/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	room()
	if OS.has_environment("RTS_LADDER"):
		await ladder()
		return
	# old left, new right
	var r=Vector3(1,0,-1).normalized()
	for yaw in [180.,60.]:
		tank(-r*2.4,false,"green",yaw)
		tank(r*2.4,true,"green",yaw)
		aim(Vector3(0,.5,0),5.6)
		await save("pair_%d"%yaw)
		aim(Vector3(0,.5,0),34.)
		await save("game_%d"%yaw)
		clear()
	# the hull alone from the two views of the drawing, to lay beside it (blender/own/clay2.py: draw, drawback)
	for q in [["draw",128.,-30.],["back",45.,-35.]]:
		var t=tank(Vector3.ZERO,true,"green",45.-q[1])
		t.turret.visible=false
		aim(Vector3(0,.4,0),2.7,45.,q[2])
		await save("sheet_"+q[0])
		clear()
	# the levels that are ready, side by side from the usual height and close
	var ready_=range(4).filter(func(k): return ResourceLoader.exists("res://assets/models/hulls/own_varyag_m%d.glb"%k))
	for size in [34.,13.]:
		for k in ready_: tank(r*(k-(ready_.size()-1)*.5)*4.6,true,"green",150.,"viking","thunder",k)
		aim(Vector3(0,.5,0),size)
		await save("steps_%d"%(34 if size>20. else 11))
		clear()
	# four sides, harvester and builder of the same colour behind
	var i=0
	for c in ["cyan","green","yellow","purple"]:
		var p=r*(i-1.5)*4.6
		tank(p,true,c,160.)
		var h=load("res://harvester.tscn").instantiate()
		h.set_meta("prop",1)
		root.add_child(h)
		h.position=p-Vector3(1,0,1).normalized()*6.4
		h.rotation.y=deg_to_rad(160.)
		h.set_color(i)
		i+=1
	aim(Vector3(-2.2,.5,-2.2),13.)
	await save("sides")
	clear()
	for q in [26.,0.,-26.]:
		var t=tank(r*q/26.*5.,true,"green",135.)
		t.turret.rotation.x=deg_to_rad(q)
		t.show_tilt()
		if t.belt_mesh: t.belt_mesh.set_instance_shader_parameter("belt_phase",Vector2(.5,.5))
	aim(Vector3(0,.8,0),8.5,45.,-14.)
	await save("tilt")
	clear()
	# what the card draws for one tank from every height of the camera; the game goes from 14 to 62. With and without its shadow.
	for own in [false,true]:
		var t=tank(Vector3.ZERO,own,"green",150.)
		for size in ([34.] if not own else [5.,10.,14.,16.,18.,20.,24.,27.,30.,34.,40.,50.,62.]):
			aim(Vector3(0,.5,0),size)
			var got=[]
			for shadow in [true,false]:
				sun.shadow_enabled=shadow
				t.show()
				for k in 4: await process_frame
				if shadow and size in [14.,34.,62.]: await save("far_%s_%d"%["own" if own else "old",size])
				var with_=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
				t.hide()
				for k in 4: await process_frame
				got.append(with_-RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			sun.shadow_enabled=true
			t.show()
			print("SHOT ","own" if own else "old"," size ",size," triangles ",got[1]," and its shadow ",got[0]-got[1])
		t.free()
	# the three levels side by side at one size, forced: is there a jump between them
	for size in [16.,28.]:
		var row=[]
		for k in 3:
			var t=tank(r*(k-1)*4.6,true,"green",150.)
			for m in t.meshes: m.lod_bias=[1000.,3.6*size/28.,.12][k]
			row.append(t)
		aim(Vector3(0,.5,0),size)
		await save("levels_%d"%size)
		for t in row: t.free()
	# the same angle as the drawings; the barrel at its lowest over the bonnet and over the deck
	tank(Vector3.ZERO,true,"green",-84.)
	aim(Vector3(0,.42,0),3.5)
	await save("angle")
	clear()
	for q in [[-1.,0.],[1.,180.]]:
		var t=tank(r*q[0]*2.6,true,"green",135.)
		t.turret.rotation=Vector3(deg_to_rad(-11.),deg_to_rad(q[1]),0)
		t.show_tilt()
	aim(Vector3(0,.5,0),5.6,45.,-22.)
	await save("low")
	clear()
	# the far level looked at closely, for its faults
	for k in 2:
		var t=tank(r*(k*2-1)*2.4,true,"green",150. if k else 30.)
		for m in t.meshes: m.lod_bias=.02
		if k==1: t.turret.hide()
	aim(Vector3(0,.5,0),5.6)
	await save("far_close")
	clear()
	# burnt out, and the moving parts pushed to their limits
	var wreck=load("res://destroy.gd").new()
	var b=tank(-r*2.4,true,"green",150.)
	for m in b.meshes: m.material_override=wreck.burnt(m)
	var l=tank(r*2.4,true,"green",150.)
	l.gun_life=Vector4(0,1,.9,-.5)
	l.hull_life=Vector4(1,.9,0,0)
	l.show_life()
	aim(Vector3(0,.5,0),5.6)
	await save("burnt_life")
	l.free()
	aim(-r*2.4+Vector3(0,.45,0),3.7)
	await save("burnt")
	wreck.free()
	print("END own")
	quit()
