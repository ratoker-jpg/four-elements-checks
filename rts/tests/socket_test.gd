extends SceneTree
# The turret point of our own hulls against the number the rules use (physics.json, turret_points): auto/run.ps1 check_sockets
# Every model of our own hull has a written number; one that stands its turret elsewhere keeps that in its picture only (brief 305).
const APART:=.05          # metres: farther apart than this, the picture and the rules tell the turret in two places
var passed=0
var failed=0

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func _initialize(): go.call_deferred()

func go():
	# the check machines on GitHub get boxes in place of our models and none of their numbers: only the numbers can be looked at there
	if not FileAccess.file_exists("res://assets/models/hulls/own_korsar_m0.json"):
		print("SKIP no models of tanks here")
		for id in Tank.OWN: if id in ["wasp","hornet","viking"]: ok("%s: the turret point is written"%id,Tank.cfg.turret_points.get(id,[]).size()==3)
		print("END PASS ",passed," BAD ",failed)
		quit()
		return
	var ids={}            # our name of a hull -> the id of the hull it is worn by
	for id in Tank.OWN: ids[Tank.OWN[id]]=id
	for name in Tank.NEWER: ids[Tank.NEWER[name]]=ids[name]
	var scale_:=float(Tank.cfg.scale)
	var seen:=0
	for file in DirAccess.get_files_at("res://assets/models/hulls"):
		if not (file.begins_with("own_") and file.ends_with(".glb")): continue
		seen+=1
		var model:Node=load("res://assets/models/hulls/"+file).instantiate()
		var at:Vector3=(model.find_child("TurretSocket",true,false) as Node3D).position
		model.free()
		var id=ids.get(file.get_slice("_",1),"")
		var written=Tank.cfg.turret_points.get(id)
		var say="model %s, the rules have no number"%at
		if written!=null:
			var apart:float=at.distance_to(Vector3(written[0],written[1],written[2]))*scale_
			say="model %s, rules %s, %.3f m apart%s"%[at,written,apart,", the picture only" if apart>APART else ""]
		ok("%s: the turret point of the rules is written"%file.get_basename(),written!=null,say)
	ok("our hulls are there",seen>0,str(seen))
	# the game itself: what the rules take and what the eye sees, with our models and without
	var worn:=0
	for own in [true,false]:
		Tank.own_models=own
		for id in Tank.cfg.turret_points:
			for level in 4:
				var t=Tank.new()
				root.add_child(t)
				t.setup(id,"smoky","green",level,level)
				var model_at:Vector3=(t.visual.get_child(0).find_child("TurretSocket",true,false) as Node3D).position
				var rule:Vector3=t.visual.global_transform.affine_inverse()*t.rule_pivot()
				if t.hull_file.begins_with("own_"):
					worn+=1
					var written=Tank.cfg.turret_points[id]
					var want=Vector3(written[0],written[1],written[2])
					ok("%s: the rules take the written point, the turret stands where the model has it"%t.hull_file,rule.distance_to(want)*scale_<.001 and t.turret.position==model_at,"rules %s, seen %s"%[rule,t.turret.position])
				elif not own:
					ok("%s M%d without our models: one point for both"%[id,level],t.rule_pivot()==t.turret.global_position and t.rule_muzzle()==t.muzzle_position())
				t.free()
	ok("our hulls were worn",worn>0,str(worn))
	print("END PASS ",passed," BAD ",failed)
	quit()
