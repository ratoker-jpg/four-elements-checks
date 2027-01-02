extends "res://rts/tests/own_scene.gd"
# Does the flash come out of the barrel one sees (brief 220): RTS_OWN_TANKS=1 RTS_RUN_DIR=... RTS_ENGINE='--script rts/tests/own_mouth.gd --fixed-fps 60 --resolution 1920x1080' auto/run.ps1 look
# For every gun and tilt a real shot (fire + vfx.shot, the clock turned by hand) from the side and from the front, on its frames 0, 3 and 8: <gun>_<tilt>_<side|front>_<frame>_{all,gun,none,fire}.png
# all: as in the game; gun: without fire; none: nothing; fire: fire without the gun. mouth.json: where the code puts the mouth on these pictures. blender/own/mouth_check.py finds the end of the barrel
# in the pictures themselves (gun minus none), so the code does not judge itself.
const GUNS:=[["smoky",0],["thunder",0],["vulcan",0],["railgun",0]]
const FRAMES:=[0,3,8]
var fx
func shot_(name_:String):
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name_+".png")
func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/mouth/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	room()
	sun.shadow_enabled=false                         # the picture without the gun must differ by the gun only
	fx=preload("res://vfx/vfx.gd").new()
	root.add_child(fx)
	fx.set_process(false)
	var out=[]
	for q in GUNS:
		if OS.has_environment("RTS_ONLY") and not q[0] in OS.get_environment("RTS_ONLY").split(","): continue
		var t=tank(Vector3.ZERO,true,"green",0.,OS.get_environment("RTS_HULL") if OS.has_environment("RTS_HULL") else "viking",q[0],int(OS.get_environment("RTS_LEVEL")) if OS.has_environment("RTS_LEVEL") else q[1])
		var own:bool=t.turret_file.begins_with("own_")
		print("SHOT gun ",q[0]," ",t.turret_file," shot from ",t.muzzle_local," axle ",t.axle)
		for tilt in [-6.,-2.5,0.,16.]:
			for side in ["side","front"]:
				t.turret.rotation.x=deg_to_rad(tilt)
				t.gun_life=Vector4.ZERO
				t.position=Vector3.ZERO
				t.cooldown=0.
				t.energy=1e6
				t.show_life()
				t.spin=1.
				t.muzzle_side=1.
				var near:Vector3=t.muzzle_position()
				cam.rotation_degrees=Vector3(0,90,0) if side=="side" else Vector3(-12,180+24,0)
				cam.position=near+cam.basis.z*60.+(cam.basis.x*-.25 if side=="side" else Vector3.ZERO)
				cam.size=1.0
				t.cooldown=0.
				t.fire(null)
				t.muzzle_side*=-1
				fx.shot(t,near+t.barrel_forward()*20.)
				t.muzzle_side*=-1
				t.position=Vector3.ZERO
				var clock=0
				for f in FRAMES:
					while clock<f:
						t.live(1./60.,"road")
						fx._process_inner(1./60.)
						clock+=1
					var n="%s_%s_%s_%d"%[q[0],tilt,side,f]
					var p:Vector3=t.muzzle_seen()
					var d:Vector3=t.barrel_seen()
					var a:Vector3=t.muzzle_anchor().global_position
					var px=func(v): var w=cam.unproject_position(v); return [w.x,w.y]
					out.append({"name":n,"gun":q[0],"own":own,"tilt":tilt,"view":side,"frame":f,"recoil":t.gun_life.y,"seen":px.call(p),"ahead":px.call(p+d*.1),"anchor":px.call(a),"rule":px.call(t.muzzle_position()),"px_per_unit":float(root.size.y)/cam.size*float(Tank.cfg.scale)})
					await shot_(n+"_all")
					fx.visible=false
					var v=t._muzzle_anchor.visible
					t._muzzle_anchor.visible=false
					await shot_(n+"_gun")
					t.visual.visible=true
					for m in t.meshes: m.visible=false
					await shot_(n+"_none")
					fx.visible=true
					t._muzzle_anchor.visible=v
					await shot_(n+"_fire")
					for m in t.meshes: m.visible=true
				for i in 90: fx._process_inner(1./30.)      # everything burnt out before the next shot
		t.free()
	var file=FileAccess.open(folder+"mouth.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	print("END mouth ",out.size())
	quit()
