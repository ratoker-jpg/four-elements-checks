extends SceneTree
# Parts of the perks on every modification: auto/run.ps1 check_perk_parts [part of a name]
#   a part does not go through its own gun, hull or barrel, turns with its gun, leaves the muzzle free, comes on and off at any time.
const Perks=preload("res://rts/perk_parts.gd")
var passed=0
var failed=0

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func _initialize(): go.call_deferred()

func tank(hull:String,gun:String,m:int)->Tank:
	var t=Tank.new()
	root.add_child(t)
	t.setup(hull,gun,"green",m,m)
	return t

func points(n:MeshInstance3D)->Array:
	var seen={}
	for i in n.mesh.get_surface_count():
		for p in n.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]: seen[(n.global_transform*p).snapped(Vector3.ONE*.005)]=true
	return seen.keys()

# Solid models of a tank as [triangle mesh, back to its frame].
func solids(top:Node)->Array:
	var out=[]
	for n in top.find_children("*","MeshInstance3D",true,false):
		if str(n.name).begins_with("Perk"): continue
		out.append([n.mesh.generate_triangle_mesh(),n.global_transform.affine_inverse()])
	return out

# How deep the point lies under the upper face of the model that stands over it; 0 outside. Rays from above and from below.
func depth(solid:Array,p:Vector3)->float:
	var worst=0.
	for q in solid:
		var a:Vector3=q[1]*(p+Vector3.UP*6.)
		var b:Vector3=q[1]*(p+Vector3.DOWN*6.)
		var down=q[0].intersect_ray(a,(b-a).normalized())
		if not down: continue
		var up=q[0].intersect_ray(b,(a-b).normalized())
		if not up: continue
		var top:float=(q[1].affine_inverse()*down.position).y
		var low:float=(q[1].affine_inverse()*up.position).y
		if p.y<top and p.y>low: worst=maxf(worst,minf(top-p.y,p.y-low))
	return worst

func go():
	var args=OS.get_cmdline_user_args()
	var want=args[0] if args.size()>0 else ""
	var ids=Perks.all().filter(func(id): return want=="" or want in id)
	for id in ids: part(id)
	manners()
	print("END PASS ",passed," BAD ",failed)
	quit()

func part(id:String):
	var who=Perks.owner(id)
	var gun=who in Tank.TURRETS
	var stands=true
	var free=true
	var clean=0.
	var other=""
	for m in 4:
		var t=tank("hunter" if gun else who,who if gun else "smoky",m)
		if not Perks.on(t,id): stands=false
		var n=Perks.node(t,id)
		if n==null:
			stands=false
			continue
		# standing on the tank and not in the air: something of it lies within the model
		var pts=points(n)
		var own=solids(t.turret if gun else t.visual)
		if gun:
			own=solids(t.turret)
		if not pts.any(func(p): return depth(own,p)>.01): stands=false
		# the way of the shell and the room round the muzzle
		var muzzle:Vector3=t.muzzle_position()
		var ahead:Vector3=t.barrel_forward()
		for p in pts:
			var along:float=(p-muzzle).dot(ahead)
			if gun and along>-.35 and ((p-muzzle)-ahead*along).length()<.16: free=false
		t.free()
	ok(id+": stands on M0-M3",stands)
	if gun:
		ok(id+": the muzzle is free",free)
		# turns with the gun, over every hull
		for hull in Tank.HULLS:
			var t=tank(hull,who,3)
			Perks.on(t,id)
			var n=Perks.node(t,id)
			var before:Transform3D=t.turret.global_transform.affine_inverse()*n.global_transform
			var body=[]
			for q in t.visual.get_children(): if q!=t.turret: body.append_array(solids(q))
			for turn in 8:
				t.turret.rotation.y=turn*TAU/8.
				for p in points(n):
					var d=depth(body,p)
					if d>clean:
						clean=d
						other=hull
			ok(id+": goes round with the gun on "+hull,(t.turret.global_transform.affine_inverse()*n.global_transform).is_equal_approx(before)) if hull=="wasp" else null
			t.free()
		ok(id+": does not go through any hull",clean<.06,"%.2f m %s"%[clean,other])
	else:
		for g in Tank.TURRETS:
			for m in [0,3]:
				var t=tank(who,g,m)
				Perks.on(t,id)
				var pts=points(Perks.node(t,id))
				for turn in 16:
					t.turret.rotation.y=turn*TAU/16.
					var s=solids(t.turret)
					for p in pts:
						var d=depth(s,p)
						if d>clean:
							clean=d
							other="%s m%d at %d"%[g,m,turn*22]
				t.free()
		ok(id+": no gun touches it on its way round",clean<.02,"%.2f m %s"%[clean,other])

func manners():
	var t=tank("viking","railgun",1)
	var many=t.meshes.size()
	ok("a part of another gun is refused",not Perks.on(t,"smoky_crit") and not Perks.on(t,"nothing") and Perks.of(t).is_empty())
	ok("both a hull and a gun may wear theirs",Perks.on(t,"railgun_quick") and Perks.on(t,"viking_ram") and Perks.of(t).size()==2 and t.meshes.size()==many+2)
	Perks.on(t,"railgun_quick")
	ok("twice is once",t.meshes.size()==many+2)
	Perks.on(t,"railgun_whole")
	ok("one half of a pair takes the other off",Perks.of(t)==["viking_ram","railgun_whole"] and t.meshes.size()==many+2 and Perks.node(t,"railgun_quick")==null)
	ok("one mesh and one draw, no shadow of its own",Perks.node(t,"viking_ram").mesh.get_surface_count()==1 and Perks.node(t,"viking_ram").cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var b=tank("viking","railgun",3)
	Perks.on(b,"viking_ram")
	ok("the same mesh and paint for all",Perks.node(b,"viking_ram").mesh==Perks.node(t,"viking_ram").mesh and Perks.node(b,"viking_ram").material_override==Perks.node(t,"viking_ram").material_override)
	var ash=load("res://destroy.gd").new()
	var black=ash.burnt(Perks.node(b,"viking_ram"))
	ok("a wreck wears it burnt",black is ShaderMaterial and black.get_shader_parameter("paint")==load("res://assets/perks_paint.png"))
	ash.free()
	# a tank is made anew when its modification goes up (rts/works.gd, upgrade)
	t.lean.get_parent().remove_child(t.lean)
	t.lean.queue_free()
	t.meshes.clear()
	t._muzzle_anchor=null
	t.setup("viking","railgun","purple",2,2)
	ok("a new modification keeps the parts",Perks.node(t,"viking_ram")!=null and Perks.node(t,"railgun_whole")!=null and t.meshes.size()==many+2)
	Perks.clear(t)
	ok("and all of it comes off",Perks.of(t).is_empty() and t.meshes.size()==many and Perks.node(t,"viking_ram")==null and not t.has_meta("perks"))
	t.free()
	b.free()
