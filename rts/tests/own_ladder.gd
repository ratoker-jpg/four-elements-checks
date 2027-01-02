extends "res://rts/tests/kit.gd"
# The four levels of our own tank side by side in a real match: they come towards the camera, stop, fire together, then from the usual height.
# RTS_OWN_TANKS=1 auto/run.ps1 own_ladder -> RTS_RUN_DIR/own.avi
const NEAR=13.5
const GAP=5.2
var row=[]
var signs=[]
var foe
var clock=0.
var stage_=0
var middle=Vector2.ZERO
var ahead=Vector2(.707,.707)          # towards the camera, which looks from +x +z
var across=Vector2(.707,-.707)

func _initialize(): go.call_deferred()

# Everything that stands on the ground, by cells of a metre: plants, stones, crystals. 1 low, 2 tall.
func standing()->Dictionary:
	var out={}
	for n in world.find_children("*","MultiMeshInstance3D",true,false):
		var mm=n.multimesh
		if mm==null or mm.mesh==null or mm.transform_format!=MultiMesh.TRANSFORM_3D: continue
		var high=mm.mesh.get_aabb().end.y
		for i in mm.instance_count:
			var t=n.global_transform*mm.get_instance_transform(i)
			var h=high*t.basis.get_scale().y
			if h<.45: continue
			var c=Vector2i(roundi(t.origin.x),roundi(t.origin.z))
			out[c]=maxi(out.get(c,0),2 if h>1.8 else 1)
	return out

# A wide clean place: the row, its way and room round it.
func find()->Vector2:
	var full=standing()
	var rng=RandomNumberGenerator.new()
	rng.seed=5
	var best=Vector2.ZERO
	var least=1e9
	for i in 6000:
		var a=Vector2(rng.randf_range(-60,60),rng.randf_range(-60,60))
		var cost=0.
		for k in range(-4,22):
			for x in range(-11,12):
				var p=a+ahead*k+across*x
				var inner=k<=14
				if inner and (not world.map.open_at(p) or world.map.surface_at(p) in ["water","ford","bridge"]):
					cost=1e9
					break
				var f=full.get(Vector2i(roundi(p.x),roundi(p.y)),0)
				if f and inner: cost+=5.
				elif f==2: cost+=1.
			if cost>=least: break
		if cost<least:
			least=cost
			best=a
	print("SHOT place ",best," in the way ",least," of ",full.size())
	return best

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
	s=Session.new()
	s.day_mode=OS.get_environment("RTS_HOUR") if OS.has_environment("RTS_HOUR") else "day"
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	middle=find()
	var layer=CanvasLayer.new()
	root.add_child(layer)
	for k in 4:
		var u=sim.spawn_tank(0,["viking","thunder",k,k],middle+across*(k-1.5)*GAP,ahead)
		u.body.max_hp*=100.
		u.body.hp=u.body.max_hp
		row.append(u)
		var l=Label.new()
		l.text="M%d"%k
		l.add_theme_font_size_override("font_size",34)
		l.add_theme_constant_override("outline_size",9)
		l.add_theme_color_override("font_outline_color",Color(0,0,0,.8))
		layer.add_child(l)
		signs.append(l)
	if OS.has_environment("RTS_STILL"):
		s.cam.size=NEAR
		s.cam.goal_size=NEAR
		process_frame.connect(tick)
		return
	foe=sim.spawn_tank(1,["viking","thunder",0,0],middle+ahead*30.+across*6.,-ahead)
	foe.body.max_hp*=100.
	foe.body.hp=foe.body.max_hp
	issue([foe],{"type":"stop"},false,1)
	s.cam.size=NEAR
	s.cam.goal_size=NEAR
	for k in 4: issue([row[k]],{"type":"move","point":middle+across*(k-1.5)*GAP+ahead*11.})
	process_frame.connect(tick)

var kept={}
# stills for the sheet: RTS_RUN_DIR/own/match_<hour>_near.png and _usual.png
func keep(file:String):
	if kept.has(file): return
	kept[file]=1
	await RenderingServer.frame_post_draw
	var d=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/own/"
	DirAccess.make_dir_recursive_absolute(d)
	root.get_texture().get_image().save_png(d+"match_%s_%s.png"%[s.day_mode,file])

func tick():
	clock+=1./60.
	if OS.has_environment("RTS_STILL"):
		if clock>1.5: keep("near")
		if clock>1.7: s.cam.goal_size=34.
		if clock>4.5: keep("usual")
		if clock>4.8:
			process_frame.disconnect(tick)
			print("END ladder")
			quit()
	var at=Vector2.ZERO
	for u in row: at+=Vector2(u.body.position.x,u.body.position.z)*.25
	s.cam.look_at_point(at,clock<.1)
	for k in 4:
		var q=s.cam.unproject_position(row[k].body.position+Vector3(0,2.1,0)) if s.cam is Camera3D else root.get_camera_3d().unproject_position(row[k].body.position+Vector3(0,2.1,0))
		signs[k].position=q-Vector2(24,60)
	if stage_==0 and clock>5.:
		stage_=1
		for u in row: issue([u],{"type":"attack","target":foe})
	if stage_==1 and clock>9.5:
		stage_=2
		for u in row: issue([u],{"type":"stop"})
		s.cam.goal_size=34.
	if clock>13.:
		process_frame.disconnect(tick)
		print("END ladder")
		quit()
