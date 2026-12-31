extends "res://rts/tests/own_scene.gd"
# One of our own guns on our own hull: RTS_OWN_TANKS=1 RTS_GUN=vulcan RTS_LEVEL=0 auto/run.ps1 own_gun -> RTS_RUN_DIR/own/*.png
#   clay_* the views of the clay sheet;  x1..x5 close;  sides  four colours by day and by night;  tilt;  round  the turret over the hull;  fire_*  barrels, belt, cases;  hulls  on all seven
var GUN:=OS.get_environment("RTS_GUN") if OS.has_environment("RTS_GUN") else "vulcan"
const S:=.006
func one(yaw:=0.,color:="green",at:=Vector3.ZERO,hull:="viking",own:=true): return tank(at,own,color,yaw,hull,GUN)
# Look at a place of the gun (units of the clay: x right, y forward, z up from the ring) from azimuth and height as view5.py does.
func look(t,az:float,el:float,wide:float,p:Vector3):
	var at=t.turret.global_transform*Vector3(p.x,p.z,-p.y)
	cam.rotation_degrees=Vector3(-el,az,0)
	cam.position=at+cam.basis.z*60.
	cam.size=wide*S*.66
func night(on:bool):
	sun.light_energy=.25 if on else 1.3
	sun.light_color=Color("8fb0ff") if on else Color.WHITE
	cam.environment.ambient_light_energy=.35 if on else .55
	RenderingServer.global_shader_parameter_set("sky_night",1. if on else 0.)
func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/own/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	room()
	var t=one()
	print("SHOT gun ",t.turret_file," hull ",t.hull_file," axle ",t.axle)
	for v in [["clay",-35.,35.,430.,Vector3(0,10,55)],["back",20.,30.,400.,Vector3(0,0,55)],["x1",125.,40.,150.,Vector3(48,-40,75)],["x2",150.,28.,120.,Vector3(20,5,85)],["x3",160.,20.,130.,Vector3(0,150,73)],["x4",100.,12.,110.,Vector3(62,-60,45)],["x5",60.,45.,170.,Vector3(45,-110,85)]]:
		look(t,v[1],v[2],v[3],v[4])
		await save(v[0])
	# the fire frame by frame: barrels at full speed, belt and cases
	var n=0
	for i in 60:
		t.spin=1.
		t.firing=.1
		t.live(1./60.,"road")
		if i>40 and i%4==0:
			look(t,115.,24.,330.,Vector3(70,-40,20))
			await save("fire_%d"%n)
			n+=1
	for i in 60:
		t.spin=maxf(0.,1.-i/60.)
		t.live(1./60.,"road")
	print("SHOT cases done ",t.work.z==0.)
	t.free()
	var r=Vector3(1,0,-1).normalized()
	for dark in [false,true]:
		night(dark)
		var i=0
		for c in ["cyan","green","yellow","purple"]:
			one(150.,c,r*(i-1.5)*4.6)
			i+=1
		aim(Vector3(0,.5,0),11.5)
		await save("sides_night" if dark else "sides")
		clear()
	night(false)
	for q in [26.,0.,-11.]:
		var u=one(135.,"green",r*(1. if q>0 else 0. if q==0. else -1.)*4.6)
		u.turret.rotation.x=deg_to_rad(q)
		u.show_tilt()
	aim(Vector3(0,.8,0),8.5,45.,-14.)
	await save("tilt")
	clear()
	for k in 8:
		var u=one(150.,"green",r*((k%4)-1.5)*4.8+Vector3(1,0,1).normalized()*(k/4-.5)*6.)
		u.turret.rotation=Vector3(deg_to_rad(-11.),k*TAU/8.,0)
		u.show_tilt()
	aim(Vector3(0,.5,0),13.)
	await save("round")
	clear()
	var j=0
	for h in ["wasp","hornet","hunter","viking","dictator","titan","mammoth"]:
		one(150.,"green",r*((j%4)-1.5)*4.8+Vector3(1,0,1).normalized()*(j/4-.5)*6.,h)
		j+=1
	aim(Vector3(0,.5,0),13.)
	await save("hulls")
	clear()
	for own in [false,true]: one(150.,"green",r*(2.4 if own else -2.4),"viking",own)
	for size in [5.6,16.,34.]:
		aim(Vector3(0,.5,0),size)
		await save("pair_%d"%size)
	clear()
	# levels for the distance side by side, forced
	for k in 3:
		var u=one(150.,"green",r*(k-1)*4.6)
		for m in u.meshes: m.lod_bias=[1000.,.45,.02][k]
	aim(Vector3(0,.5,0),9.)
	await save("levels")
	print("END own")
	quit()
