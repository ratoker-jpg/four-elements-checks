extends Node3D
# A damaged building: a thin thread of smoke below 70 %, a column below 45 %, black smoke and fire below a quarter. It comes out
# where a house has its grilles, windows and pipes (rts/fires.json); balls and flames go into the common cloud of vfx/touch.gd.
const THIN=.70
const THICK=.45
const FIRE=.25
const FAR=1.6              # out of the picture it is asked this seldom, seconds
var unit
var sim
var spots=[]               # [place in the world, size, way out of the wall]
var owed_smoke=0.
var owed_fire=0.
var clock=0.
var light=OmniLight3D.new()
var other=OmniLight3D.new()      # on the far side of a big house
static var mesh:QuadMesh
static var book={}

# The round ball of the great explosions (rts/ruin.gd, destroy.gd).
static func quad()->QuadMesh:
	if mesh==null:
		mesh=QuadMesh.new()
		mesh.material=ShaderMaterial.new()
		mesh.material.shader=preload("res://blast.gdshader")
	return mesh
const TURRET="res://assets/turret_fine.json"      # the fine turret knows its own places, [x, y, z] in "fires"
static func places(kind:String)->Array:
	if book.is_empty():
		book=JSON.parse_string(FileAccess.get_file_as_string("res://rts/fires.json"))
		if FileAccess.file_exists(TURRET):
			var fine=JSON.parse_string(FileAccess.get_file_as_string(TURRET))
			if fine is Dictionary and fine.get("fires",[]).size()>0: book.turret=fine.fires.map(func(q): return [q[0],q[1],q[2],.6])
	return book.get(kind,book[""])

func start(u,match_):
	unit=u
	sim=match_
	position=u.body.position
	light.light_color=Color("ff7a24")
	for l in [light,other]:
		l.light_color=light.light_color
		l.omni_range=4.+2.*u.half
		l.light_specular=0.
		l.visible=false
		add_child(l)

func settle():
	for q in places(unit.kind):
		var p:Vector3=unit.body.global_transform*Vector3(q[0],q[1],q[2])
		var out:=Vector3(p.x-unit.at.x,0,p.z-unit.at.y)
		spots.append([p,float(q[3]),out.normalized() if out.length()>.6 else Vector3.FORWARD])
	# one lamp by the fire on the side we look at, one by the fire farthest from it
	var eye=get_viewport().get_camera_3d()
	var to_eye:Vector3=eye.global_basis.z if eye else Vector3.BACK
	var a=spots[0]
	for q in spots: if (q[0]-position).dot(to_eye)>(a[0]-position).dot(to_eye): a=q
	var far=a
	for q in spots: if q[0].distance_squared_to(a[0])>far[0].distance_squared_to(a[0]): far=q
	light.global_position=a[0]+a[2]*1.9
	other.global_position=far[0]+far[2]*1.9+Vector3.UP*.4

func _process(dt):
	if sim.paused: return
	if not unit.alive:
		queue_free()
		return
	var share:float=unit.hp_left/unit.full
	var hurt:bool=unit.progress>=1. and share<THIN and unit.body.is_visible_in_tree()
	var touch=sim.fight.fx.touch if sim.fight.fx else null
	if not hurt or touch==null or not sim.on_screen(unit.at):
		light.visible=false
		other.visible=false
		return
	if spots.is_empty(): settle()
	clock+=dt
	var fire:=share<FIRE
	var black:=smoothstep(THIN,FIRE*.8,share)
	var on:=1 if share>THICK else mini(spots.size(),2+int(fire)*3)
	owed_smoke+=dt*touch.near*lerpf(5.,7.*on,black)
	while owed_smoke>=1.:
		owed_smoke-=1.
		var q=spots[touch.rng.randi()%on]
		touch.plume(q[0]+q[2]*.25+Vector3.UP*.3*q[1],q[1]*lerpf(.85,1.55,black),black,lerpf(4.6,8.2,black),float(fire)*touch.rng.randf_range(.5,1.))
	if touch.under:
		for i in mini(on,2): touch.under.column(unit.id*4+i,spots[i][0],lerpf(4.6,8.2,black),spots[i][1]*lerpf(.95,2.1,black),lerpf(.35,1.,black))
	light.visible=fire
	other.visible=fire and unit.half>=3.
	if not fire: return
	# it grows as the house comes to its end
	var hot:=lerpf(1.,1.45,1.-share/FIRE)
	owed_fire+=dt*touch.near*8.5*on
	while owed_fire>=1.:
		owed_fire-=1.
		var q=spots[touch.rng.randi()%on]
		var x:Vector3=Vector3(-q[2].z,0,q[2].x)*touch.rng.randf_range(-.5,.5)*q[1]
		touch.flame(q[0]+q[2]*.35+x,q[1]*touch.rng.randf_range(.9,1.9)*hot)
		if touch.rng.randf()<.10: touch.ember(q[0],1.+q[1])
	var dark:float=1.-sim.daylight
	light.light_energy=(3.0+.6*sin(clock*23.)+.35*sin(clock*37.+1.))*hot*(1.+2.*dark)
	other.light_energy=(2.8+.6*sin(clock*19.+2.)+.35*sin(clock*41.))*hot*(1.+2.*dark)
	if touch.under:
		for i in mini(on,4): touch.under.hearth(unit.id*4+2000000+i,spots[i][0]+spots[i][2]*1.6,(2.6+1.4*dark)*(.6+.5*spots[i][1]),hot*(1.-smoothstep(3.,7.,spots[i][0].y-position.y)*.6))
