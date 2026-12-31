extends "res://rts/tests/kit.gd"
# The drawings of the perks on the armour: auto/run.ps1 check_perk_parts
#   every half on every modification: the outline, the mesh and the number of draws stay, the old paint returns; in a match they come by themselves.
const Perks=preload("res://rts/perk_parts.gd")

func _initialize(): go.call_deferred()

func tank(hull:String,gun:String,m:int,side:="green")->Tank:
	var t=Tank.new()
	root.add_child(t)
	t.setup(hull,gun,side,m,m)
	return t

# What the tank is made of, without its paint; `shape` keeps only what the eye measures: places, boxes and draws.
func body(t:Tank,shape:=false)->Array:
	var out=[]
	for n in t.find_children("*","MeshInstance3D",true,false): out.append([box(n.mesh) if shape else n.mesh,n.global_transform,1 if shape and n.get_parent()!=null and t.turret.is_ancestor_of(n) else n.mesh.get_surface_count(),n.cast_shadow])
	return out
func box(m:Mesh)->AABB:
	var b=m.get_aabb()
	return AABB(b.position.snapped(Vector3.ONE*.5),b.size.snapped(Vector3.ONE*.5))      # units of the model, 3 mm
# The same boxes at the same places; what stands up of the armour (the slabs of the scorched earth) may add 2.4 cm.
func alike(a:Array,b:Array)->bool:
	if a.size()!=b.size(): return false
	for i in a.size():
		if a[i].slice(1)!=b[i].slice(1): return false
		var d:Vector3=(a[i][0].position-b[i][0].position).abs().max((a[i][0].end-b[i][0].end).abs())
		if d[d.max_axis_index()]>4.: return false
	return true
func corners(m:Mesh)->int:
	var out=0
	for i in m.get_surface_count(): out+=m.surface_get_array_index_len(i)
	return out
# The share of the faces of the painted body that are wound the way the game draws them. Wound the other way the armour is not seen at all.
func faces_out(m:Mesh)->float:
	var a=m.surface_get_arrays(0)
	var v=a[Mesh.ARRAY_VERTEX]
	var n=a[Mesh.ARRAY_NORMAL]
	var t=a[Mesh.ARRAY_INDEX]
	var good=0
	for i in range(0,t.size(),3):
		if (v[t[i+1]]-v[t[i]]).cross(v[t[i+2]]-v[t[i]]).dot(n[t[i]]+n[t[i+1]]+n[t[i+2]])<0.: good+=1
	return good*3./t.size()
func coats(t:Tank)->Array:
	var out=[]
	for n in t.meshes:
		out.append(n.material_override)
		for i in n.mesh.get_surface_count(): out.append(n.get_surface_override_material(i))
	return out
func paint_of(t:Tank,id:String)->Material:
	var n=Perks.node(t,id)
	return n.material_override if Perks.seat_of(t,id)==t.turret else n.get_surface_override_material(0)

func go():
	for id in Perks.all(): drawing(id)
	manners()
	await in_match()
	await everyone()
	await again()
	print("END PASS ",passed," BAD ",failed)
	quit()

func drawing(id:String):
	var who=Perks.owner(id)
	var gun=who in Tank.TURRETS
	var same=true
	var worn=true
	var back=true
	var belts=true
	var few=true
	var outward=true
	for m in 4: for side in Tank.COLORS:
		var t=tank("hunter" if gun else who,who if gun else "smoky",m,side)
		var bare=body(t)
		var shape=body(t,true)
		var small=corners(Perks.node(t,id).mesh)
		var plain=coats(t)
		if not Perks.on(t,id): worn=false
		var worn_=body(t,true)
		if not alike(worn_,shape):
			if same: for i in maxi(worn_.size(),shape.size()): if i>=worn_.size() or i>=shape.size() or worn_[i]!=shape[i]: print("  ",id," M",m," ",shape[i] if i<shape.size() else "-"," -> ",worn_[i] if i<worn_.size() else "-")
			same=false
		var more=corners(Perks.node(t,id).mesh)/3
		if faces_out(Perks.node(t,id).mesh)<.95 or Perks.node(t,id).mesh.shadow_mesh!=null: outward=false
		if more<=small/3 or more>1100 or Perks.node(t,id).mesh.get_surface_count()>2: few=false
		var p=paint_of(t,id)
		if not p is ShaderMaterial or p.shader!=preload("res://vfx/skin.gdshader") or p.get_shader_parameter("skin")==null or p.get_shader_parameter("trait")==null or p.get_shader_parameter("team")!=Tank.OWN_SIDES[side]: worn=false
		# one coat changes, the tracks and the other half of the tank do not
		var now=coats(t)
		var changed=0
		for i in now.size(): if now[i]!=plain[i]: changed+=1
		if changed!=1: belts=false
		Perks.off(t,id)
		if coats(t)!=plain or body(t)!=bare or Perks.of(t)!=[]: back=false
		t.free()
	ok(id+": worn on M0-M3 by all four sides",worn)
	ok(id+": outline, nodes and draws are those of the bare tank",same)
	ok(id+": the faces of the body look outward, its depth is its own",outward)
	ok(id+": one body with the small things in it, no more than 1100 faces",few)
	ok(id+": only its own coat changes",belts)
	ok(id+": the old paint comes back",back)

func manners():
	var t=tank("viking","railgun",1)
	var plain=coats(t)
	ok("a perk of another gun is refused",not Perks.on(t,"smoky_crit") and not Perks.on(t,"nothing") and Perks.of(t).is_empty() and coats(t)==plain)
	ok("both a hull and a gun may wear theirs",Perks.on(t,"railgun_quick") and Perks.on(t,"viking_ram") and Perks.of(t).size()==2)
	var first=coats(t)
	Perks.on(t,"railgun_quick")
	ok("twice is once",coats(t)==first)
	Perks.on(t,"railgun_whole")
	ok("one half of a pair takes the other off",Perks.of(t)==["viking_ram","railgun_whole"] and paint_of(t,"railgun_whole")!=first[0] and paint_of(t,"viking_ram")!=null)
	var b=tank("viking","railgun",1)
	Perks.on(b,"viking_ram")
	ok("one paint and one mesh for all such tanks",paint_of(b,"viking_ram")==paint_of(t,"viking_ram") and Perks.node(b,"viking_ram").mesh==Perks.node(t,"viking_ram").mesh)
	var ash=load("res://destroy.gd").new()
	var black=ash.burnt(Perks.node(b,"viking_ram"))
	ok("a wreck is burnt like any other",black is ShaderMaterial and black.get_shader_parameter("paint")==load("res://assets/textures/hulls/viking/green_m1.png"))
	ash.free()
	# a tank is made anew when its modification goes up (rts/works.gd, upgrade)
	t.lean.get_parent().remove_child(t.lean)
	t.lean.queue_free()
	t.meshes.clear()
	t._muzzle_anchor=null
	t.setup("viking","railgun","purple",2,3)
	var p=paint_of(t,"railgun_whole")
	ok("a new modification keeps the drawings",p.shader==preload("res://vfx/skin.gdshader") and "railgun_3" in p.get_shader_parameter("skin").resource_path and p.get_shader_parameter("team")==Tank.OWN_SIDES.purple and paint_of(t,"viking_ram").shader==p.shader)
	Perks.clear(t)
	ok("and all of it comes off",Perks.of(t).is_empty() and not t.has_meta("perks") and paint_of(t,"viking_ram").shader==preload("res://vfx/wet.gdshader") and paint_of(t,"railgun_quick").shader==preload("res://vfx/wet.gdshader"))
	t.free()
	b.free()

func in_match():
	await stage()
	open("duel")
	Perks.listen(sim)          # without a picture the session leaves it out
	var tech=sim.works.tech
	var u=sim.spawn_tank(0,["viking","railgun",1,1],hq(0).at+Vector2(14,0),Vector2.RIGHT)
	var foe=sim.spawn_tank(1,["viking","railgun",1,1],hq(1).at+Vector2(14,0),Vector2.RIGHT)
	ok("nothing studied, nothing drawn",Perks.of(u.body).is_empty())
	tech.free=false
	tech.learn(0,"viking_close")
	ok("a half studied shows on the field at once",Perks.of(u.body)==["viking_close"] and Perks.of(foe.body).is_empty())
	tech.learn(0,"railgun_quick")
	var v=sim.spawn_tank(0,["viking","railgun",3,3],hq(0).at+Vector2(0,14),Vector2.RIGHT)
	ok("a new tank has both from the start",Perks.of(v.body).size()==2)
	tech.sides[0].half.erase("viking")
	tech.perks.dress_all(0,"viking")
	ok("an empty name takes it off",Perks.of(u.body)==["railgun_quick"] and Perks.of(v.body)==["railgun_quick"],str(Perks.of(u.body)))
	# in the hall of the factory, before the tank belongs to the match
	var hall=hq(0)
	var t=sim.make_tank(0,["wasp","railgun",0,0])
	hall.job.tank=t
	await process_frame
	await process_frame
	ok("a tank in the hall is painted before it rolls out",Perks.of(t)==["railgun_quick"])
	await close()

# All 34 by the laboratory itself: studied, it is on the tank of the field and on one made later, at any level, and on no foreign one.
func everyone():
	open("duel")
	Perks.listen(sim)
	var tech=works.tech
	tech.free=false
	var missing=tech.GUNS+tech.HULLS
	ok("every gun and hull has its pair of drawings",Perks.all().size()==34 and missing.all(func(k): return Perks.PAIRS.has(k)),str(missing.filter(func(k): return not Perks.PAIRS.has(k))))
	ok("a drawing for every perk of the rules, by the same names",tech.book.values().filter(func(it): return it.kind=="perk").map(func(it): return it.id).all(func(id): return id in Perks.all()))
	var bad=[]
	for i in Perks.all().size():
		var id:String=Perks.all()[i]
		var who=Perks.owner(id)
		var kit=[who,"smoky"] if who in Tank.HULLS else ["viking",who]
		var at=hq(0).at+Vector2(14,0)
		var old=sim.spawn_tank(0,[kit[0],kit[1],i%4,i%4],at,Vector2.RIGHT)
		var foe=sim.spawn_tank(1,[kit[0],kit[1],i%4,i%4],hq(1).at+Vector2(14,0),Vector2.RIGHT)
		tech.learn(0,id)
		var new_=sim.spawn_tank(0,[kit[0],kit[1],(i+2)%4,(i+2)%4],at+Vector2(0,8),Vector2.RIGHT)
		for u in [old,new_]: if u==null or not id in Perks.of(u.body) or paint_of(u.body,id).shader!=preload("res://vfx/skin.gdshader"): bad.append(id)
		if foe==null or id in Perks.of(foe.body): bad.append(id+" on the foe")
		for u in [old,new_,foe]:
			if u==null: continue
			u.body.alive=false
			u.body.hp=0.
		sim.step(.05)
		for u in [old,new_,foe]: if u!=null and u.m in sim.fleet.units: sim.fleet.remove(u.m)      # the dead keep their places, 60 of them leave none
	ok("each of the 34: studied, it is on the tank of the field and on a later one, not on the foe",bad.is_empty(),str(bad))
	await close()

# Three matches in a row on the same ground: the ground forgets every one of them, and a tank of the next one is still painted.
# A script error of a match that is gone fails the run by itself (auto/run.ps1 looks for them).
func again():
	var bare=world.child_entered_tree.get_connections().size()
	var left=[]
	var painted=[]
	var heard=[]
	for i in 3:
		open("duel")
		Perks.listen(sim)
		works.tech.free=false
		works.tech.learn(0,"viking_ram")
		heard.append(world.child_entered_tree.get_connections().size()-bare)
		var t=sim.make_tank(0,["viking","railgun",0,0])
		hq(0).job.tank=t
		await process_frame
		await process_frame
		painted.append(Perks.of(t)==["viking_ram"])
		# one more tank comes to the ground in the very frame the match ends
		sim.make_tank(0,["viking","railgun",0,0])
		await close()
		left.append(world.child_entered_tree.get_connections().size()-bare)
	ok("three matches in a row: one listens, none is left behind",heard==[1,1,1] and left==[0,0,0],"%s %s"%[heard,left])
	ok("three matches in a row: each one paints its tanks",painted==[true,true,true])
	# all that is shown behind the curtain, every drawing on every model
	var cast=Perks.warm(world,"green")
	var files=Perks.files()
	ok("the loading shows every drawing once",Perks.forms.size()*2==files.size() and files.size()==92,"%d meshes %d files"%[Perks.forms.size(),files.size()])
	for t in cast: t.free()
