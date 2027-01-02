extends RefCounted
# How trees fall and grow and bushes scatter. A standing plant is one of a large MultiMesh; while it moves its place there is
# empty and a copy of its own is on the stage. Leaves of all plants fly in one draw.
const FALL=.95           # seconds to the ground
const LIE=2.6            # when it begins to sink
const SINK=1.4
const LEAVES=360
var woods
var stage
var home={}              # tree id -> its transform in the MultiMesh
var moving={}            # tree id -> {node, way, t, base, shake}
var young={}             # tree id -> node
var bush_home={}
var pressed=[]           # [bush id, seconds]
var leaves:MultiMeshInstance3D
var flying=[]            # per leaf: null or {p, v, t, life, spin, size, floor}
var next_leaf=0
var busy=0
var stumps:MultiMeshInstance3D
var stump_of={}          # tree id -> number
var free_stumps=[]
var rng=RandomNumberGenerator.new()
# The match knows what stands, the picture shows what the watching side has seen: a tree that fell or grew out of its
# sight, or a bush crushed there, changes on the screen only when the place is seen again. Otherwise the wood would tell
# where the enemy drives.
var late={}              # trees whose picture is behind the truth
var late_bushes={}
var looked=-1            # the count of the fog the pictures were last compared with
func seen(p:Vector2)->bool:
	var v=woods.sim.vision
	return v==null or v.lit(woods.sim.player,p)>0

func _init(woods_):
	woods=woods_
	stage=woods.sim.stage
	rng.seed=62
	leaves=pool(LEAVES,leaf_mesh())
	flying.resize(LEAVES)
	stumps=pool(512,stage.Biomes.Flora.stump().mesh())
	free_stumps=range(511,-1,-1)

func pool(n:int,mesh:Mesh)->MultiMeshInstance3D:
	var node=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=n
	for i in n:
		mm.set_instance_transform(i,GONE)
		mm.set_instance_color(i,Color.WHITE)
	mm.visible_instance_count=0
	mm.custom_aabb=AABB(Vector3(-200,-20,-200),Vector3(400,60,400))
	node.multimesh=mm
	node.material_override=stage.leaf
	stage.add_child(node)
	return node
const GONE=Transform3D(Vector3(.0001,0,0),Vector3(0,.0001,0),Vector3(0,0,.0001),Vector3(0,-60,0))
func leaf_mesh()->ArrayMesh:
	var s=stage.Biomes.Flora.Sheaf.new()
	for up in [1.,-1.]:
		var c=Color.WHITE*(1. if up>0. else .75)
		c.a=1.
		s.flat(Vector3(-.5,0,0),Vector3(0,.12,.28),Vector3(.5,0,0),Vector3.UP*up,c,c,c)
		s.flat(Vector3(-.5,0,0),Vector3(0,.12,-.28),Vector3(.5,0,0),Vector3.UP*up,c,c,c)
	return s.mesh()

func batch(q)->MultiMesh:
	var node=stage.scenery.get_node_or_null(NodePath(q[3])) if q[3]!="" else null
	return node.multimesh if node else null

# ---------- trees ----------
func own(i:int)->MultiMeshInstance3D:
	var q=stage.map.trees[i]
	var from=batch(q)
	if from==null: return null
	if not home.has(i): home[i]=from.get_instance_transform(q[4])
	from.set_instance_transform(q[4],Transform3D(home[i].basis.scaled(Vector3.ONE*.0001),home[i].origin))
	var node=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=from.mesh
	mm.instance_count=1
	mm.set_instance_transform(0,Transform3D.IDENTITY)
	mm.set_instance_color(0,from.get_instance_color(q[4]))
	node.multimesh=mm
	node.material_override=stage.leaf
	stage.add_child(node)
	node.transform=home[i]
	return node

func erase(i:int):
	var q=stage.map.trees[i]
	var mm=batch(q)
	if mm==null: return
	if not home.has(i): home[i]=mm.get_instance_transform(q[4])
	mm.set_instance_transform(q[4],Transform3D(home[i].basis.scaled(Vector3.ONE*.0001),home[i].origin))

# The shade of a trunk is baked into the ground, the numbers are those of occupy() for a tree: a sheet over the place gives the ground
# its own light back. What else is shaded there, rocks and the trees that stay, keeps its shade.
var clean_sheet:MeshInstance3D
static func trunk_shade(d:float)->float: return lerpf(.55,1.,smoothstep(.77,2.96,d))
func clean(ids:Array):
	var map=stage.map
	var cells={}
	for i in ids:
		var c:Vector2=((woods.list[i].at-map.org)*2.).round()
		for z in range(-7,7):
			for x in range(-7,7): cells[Vector2i(c)+Vector2i(x,z)]=true
	var tone=func(at:Vector2i)->Color:
		var p:Vector2=map.org+Vector2(at)*.5
		var all:=1.
		var left:=1.
		for i in woods.around(woods.tree_cells,p,3.):
			var s:=trunk_shade(p.distance_to(woods.list[i].at))
			all=minf(all,s)
			if woods.list[i].back!=INF: left=minf(left,s)
		var old:float=map.ao[clampi(at.y,0,map.gz-1)*map.gx+clampi(at.x,0,map.gx-1)]
		return Color(old,maxf(old,left) if old>all-.03 else old,0)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var some=false
	for at in cells:
		if at.x<0 or at.y<0 or at.x>map.gx-2 or at.y>map.gz-2: continue
		var corner=[at,at+Vector2i(1,0),at+Vector2i(1,1),at+Vector2i(0,1)]
		var tones=corner.map(tone)
		if tones.all(func(c): return c.g-c.r<.004): continue
		var high=corner.map(func(q): return map.height_at(map.org+Vector2(q)*.5))
		if high.max()-high.min()>.5: continue
		some=true
		for k in [0,1,2,0,2,3]:
			var p:Vector2=map.org+Vector2(corner[k])*.5
			st.set_color(tones[k])
			st.add_vertex(Vector3(p.x,high[k]+.035,p.y))
	if not some: return
	clean_sheet=MeshInstance3D.new()
	clean_sheet.mesh=st.commit()
	var m=ShaderMaterial.new()
	m.shader=preload("res://rts/unshade.gdshader")
	m.render_priority=-3          # under the landings and the soft dark of the machines
	clean_sheet.material_override=m
	clean_sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(clean_sheet)

# Grass and flowers where a house goes up are put away for this match (brief 282): they stood through the floor of a house
# half built. The next match has them again. Trees and bushes are not touched here.
var mown={}            # batch -> {number: its place}
var late_mow=[]
func lawns()->Array:
	var out=[]
	if stage.scenery==null: return out
	var woody={}
	for q in stage.map.trees: woody[q[3]]=true
	for q in stage.map.bushes: woody[q[3]]=true
	for n in stage.scenery.get_children():
		if n is MultiMeshInstance3D and n.get_meta("skin","")=="leaf" and not woody.has(String(n.name)): out.append(n)
	var grass=stage.scenery.get_node_or_null("nature_grass")
	if grass: out.append_array(grass.get_children())
	return out
func mow(r:Rect2,now:=false):
	if not now and not seen(r.get_center()):
		late_mow.append(r)
		return
	for n in lawns():
		var into:Transform3D=n.global_transform
		var box:AABB=into*n.get_aabb()
		if not Rect2(box.position.x,box.position.z,box.size.x,box.size.z).intersects(r): continue
		var mm:MultiMesh=n.multimesh
		for i in mm.instance_count:
			var q=mm.get_instance_transform(i)
			var p:Vector3=into*q.origin
			if not r.has_point(Vector2(p.x,p.z)) or q.basis.x.length_squared()<1e-6: continue
			if not mown.has(n): mown[n]={}
			mown[n][i]=q
			mm.set_instance_transform(i,Transform3D(q.basis.scaled(Vector3.ONE*.0001),q.origin))

func shake(i:int,way:Vector2):
	if moving.has(i) or late.has(i) or not seen(woods.list[i].at) or not woods.sim.on_screen(woods.list[i].at): return
	var node=own(i)
	if node: moving[i]={"node":node,"way":way,"t":0.,"shake":true}
	if woods.list[i].kind<woods.DRY: burst(node,way,4,.5)

func fall(i:int,way:Vector2):
	if late.has(i) or not seen(woods.list[i].at):
		late[i]=true
		return
	if moving.has(i): moving[i].node.queue_free()
	moving.erase(i)
	var node=own(i)
	if node==null: return
	moving[i]={"node":node,"way":way,"t":0.,"shake":false,"landed":false}
	if woods.list[i].kind<woods.DRY: burst(node,way,9,.8)
	cut(i)
func cut(i:int):
	if woods.list[i].kind!=woods.STUMP and free_stumps and not stump_of.has(i):
		var k=free_stumps.pop_back()
		stump_of[i]=k
		stumps.multimesh.visible_instance_count=maxi(stumps.multimesh.visible_instance_count,k+1)
		stumps.multimesh.set_instance_transform(k,home[i])

func pose(node,i:int,way:Vector2,angle:float,sink:float):
	var axis=Vector3(way.y,0,-way.x).normalized()
	node.transform=Transform3D(Basis(axis,angle)*home[i].basis,home[i].origin+Vector3.DOWN*sink)

func sprout(i:int):
	if late.has(i) or not seen(woods.list[i].at): late[i]=true
	else: shoot(i)
func shoot(i:int):
	if moving.has(i): moving[i].node.queue_free()
	moving.erase(i)
	var node=own(i)
	if node:
		young[i]=node
		node.transform=home[i].scaled_local(Vector3.ONE*.02)
func stand(i:int):
	if late.has(i) or not seen(woods.list[i].at): late[i]=true
	else: put_up(i)
func put_up(i:int):
	if young.has(i): young[i].queue_free()
	young.erase(i)
	var q=stage.map.trees[i]
	var to=batch(q)
	if to and home.has(i): to.set_instance_transform(q[4],home[i])
	uproot(i)
# The place is seen again: the picture is what is there, with nothing played over.
func catch_up():
	var v=woods.sim.vision
	if v==null or v.serial==looked: return
	looked=v.serial
	for i in late.keys():
		if not seen(woods.list[i].at): continue
		late.erase(i)
		for old in [moving.get(i,{}).get("node"),young.get(i)]: if old: old.queue_free()
		moving.erase(i)
		young.erase(i)
		if woods.stands(i):
			put_up(i)
			continue
		var node=own(i)
		if node: node.queue_free()
		cut(i)
		if woods.list[i].state==woods.GROWS: shoot(i)
	for r in late_mow.duplicate():
		if not seen(r.get_center()): continue
		late_mow.erase(r)
		mow(r,true)
	for i in late_bushes.keys():
		if not seen(woods.bushes[i].at): continue
		late_bushes.erase(i)
		var q=stage.map.bushes[i]
		var mm=batch(q)
		if mm==null: continue
		if not bush_home.has(i): bush_home[i]=mm.get_instance_transform(q[4])
		pressed=pressed.filter(func(p): return p[0]!=i)
		var down:bool=woods.bushes[i].back>0.
		mm.set_instance_transform(q[4],Transform3D(bush_home[i].basis.scaled(Vector3.ONE*.0001),bush_home[i].origin) if down else bush_home[i])

func uproot(i:int):
	if not stump_of.has(i): return
	stumps.multimesh.set_instance_transform(stump_of[i],GONE)
	free_stumps.append(stump_of[i])
	stump_of.erase(i)

func animate(dt:float):
	if dt<=0.: return
	catch_up()
	for i in moving.keys():
		var a=moving[i]
		a.t+=dt
		var way:Vector2=a.way
		if a.shake:
			pose(a.node,i,way,.07*sin(a.t*22.)*exp(-a.t*6.)+.03*exp(-a.t*5.),0.)
			if a.t>.6:
				a.node.queue_free()
				moving.erase(i)
				put_up(i)
			continue
		var t:float=a.t
		var lean:=1.43 if woods.list[i].kind<woods.DRY else 1.5
		var angle:=lean*pow(minf(1.,t/FALL),2.4)
		if t>FALL: angle=lean-.11*absf(sin((t-FALL)*9.))*exp(-(t-FALL)*5.)      # it rocks once on its crown
		if t>FALL and not a.landed:
			a.landed=true
			land(i,way,a.node)
		pose(a.node,i,way,angle,1.9*pow(clampf((t-LIE)/SINK,0.,1.),1.6))
		if t>LIE+SINK:
			a.node.queue_free()
			moving.erase(i)
	for i in young:
		if not seen(woods.list[i].at): continue
		var g:float=woods.grown(i)
		var k:=1.-pow(1.-g,2.2)
		if g>.25: uproot(i)
		young[i].transform=home[i].scaled_local(Vector3(lerpf(.02,1.,k),lerpf(.02,1.,lerpf(g,k,.6)),lerpf(.02,1.,k)))
	for n in range(pressed.size()-1,-1,-1):
		pressed[n][1]+=dt
		var b=pressed[n][0]
		var t:float=pressed[n][1]
		var q=stage.map.bushes[b]
		var mm=batch(q)
		if mm==null or not bush_home.has(b):
			pressed.remove_at(n)
			continue
		if pressed[n][2]:          # grows again
			var k:=minf(1.,t/4.)
			mm.set_instance_transform(q[4],bush_home[b].scaled_local(Vector3.ONE*maxf(.02,1.-pow(1.-k,2.))))
			if k>=1.: pressed.remove_at(n)
			continue
		var low:=maxf(.2,1.-t*9.)
		var gone:=1.-smoothstep(1.2,2.2,t)
		mm.set_instance_transform(q[4],bush_home[b].scaled_local(Vector3((1.35-.35*low)*gone+.0001,low*gone+.0001,(1.35-.35*low)*gone+.0001)))
		if gone<=0.: pressed.remove_at(n)
	fly(dt)

# Dust and leaves where the crown hits the ground.
func land(i:int,way:Vector2,node):
	var at:Vector2=woods.list[i].at
	if not woods.sim.on_screen(at): return
	var fx=stage.effects
	var tall:float=node.multimesh.mesh.get_aabb().size.y*home[i].basis.y.length()
	if fx:
		for k in 9:
			var p=at+way*tall*rng.randf_range(.35,1.)+way.orthogonal()*rng.randf_range(-1.3,1.3)
			var out=way.orthogonal()*signf(rng.randf()-.5)*rng.randf_range(.6,1.8)+way*rng.randf_range(0.,.8)
			fx.emit(0,p,stage.map.height_at(p)+.25,Vector3(out.x,.5,out.y),rng.randf_range(.7,1.2),rng.randf_range(.7,1.3),Color(.72,.62,.42,.42))
	if woods.list[i].kind<woods.DRY:
		for k in 26:
			var p=at+way*tall*rng.randf_range(.4,1.)+way.orthogonal()*rng.randf_range(-1.4,1.4)
			leaf(Vector3(p.x,stage.map.height_at(p)+rng.randf_range(.3,1.6),p.y),Vector3(rng.randf_range(-2.4,2.4),rng.randf_range(1.5,4.),rng.randf_range(-2.4,2.4)),woods.list[i].kind<10)

# ---------- leaves ----------
func burst(node,way:Vector2,n:int,force:float):
	if node==null: return
	var box:AABB=node.multimesh.mesh.get_aabb()
	for k in n:
		var p=node.position+Vector3(rng.randf_range(-1.2,1.2),box.size.y*rng.randf_range(.55,.95),rng.randf_range(-1.2,1.2))
		leaf(p,Vector3(way.x*2.+rng.randf_range(-1.5,1.5),rng.randf_range(.5,2.),way.y*2.+rng.randf_range(-1.5,1.5))*force,box.size.x<4.)
func leaf(p:Vector3,v:Vector3,dark:=false):
	var i=next_leaf
	next_leaf=(next_leaf+1)%LEAVES
	flying[i]={"p":p,"v":v,"t":0.,"life":rng.randf_range(1.2,2.2),"spin":Vector3(rng.randf(),rng.randf(),rng.randf())*TAU,"size":rng.randf_range(.18,.34),"floor":stage.map.height_at(Vector2(p.x,p.z))+.05}
	var tone=Color("6f9a35").lerp(Color("b9c645"),rng.randf()) if not dark else Color("3f6a2c").lerp(Color("86a83a"),rng.randf())
	leaves.multimesh.set_instance_color(i,tone.lerp(foliage(),1. if stage.biome!="green" else 0.))
	busy=maxi(busy,1)
# In the other countries leaves have the colour of what grows there.
func foliage()->Color: return {"sand":Color("a89a50"),"snow":Color("dfe7ec"),"ash":Color("8a5a40")}.get(stage.biome,Color("8fae3c"))
func fly(dt:float):
	if busy==0: return
	var mm=leaves.multimesh
	mm.visible_instance_count=LEAVES
	busy=0
	for i in LEAVES:
		var a=flying[i]
		if a==null: continue
		a.t+=dt
		if a.t>a.life:
			flying[i]=null
			mm.set_instance_transform(i,GONE)
			continue
		busy+=1
		a.v.x*=1.-dt*1.6
		a.v.z*=1.-dt*1.6
		a.v.y=maxf(a.v.y-dt*7.,-1.5)
		a.p+=a.v*dt
		if a.p.y<a.floor:
			a.p.y=a.floor
			a.v=Vector3.ZERO
		else: a.spin+=Vector3(5.,3.,4.)*dt
		var k:float=a.size*(1.-smoothstep(a.life-.4,a.life,a.t))
		mm.set_instance_transform(i,Transform3D(Basis.from_euler(a.spin).scaled(Vector3.ONE*maxf(.001,k)),a.p))
	if busy==0: mm.visible_instance_count=0

# ---------- bushes ----------
func crush(i:int,v:Vector2):
	if late_bushes.has(i) or not seen(woods.bushes[i].at):
		late_bushes[i]=true
		return
	var q=stage.map.bushes[i]
	var mm=batch(q)
	if mm==null: return
	if not bush_home.has(i): bush_home[i]=mm.get_instance_transform(q[4])
	pressed.append([i,0.,false])
	if not woods.sim.on_screen(woods.bushes[i].at): return
	var p:Vector3=bush_home[i].origin
	var way=v.normalized()
	for k in 16:
		var a=rng.randf()*TAU
		var out=Vector2.from_angle(a)*rng.randf_range(1.5,3.6)+way*rng.randf_range(.5,2.5)
		leaf(p+Vector3(cos(a)*.5,rng.randf_range(.2,.8),sin(a)*.5),Vector3(out.x,rng.randf_range(1.8,4.2),out.y),rng.randf()<.5)
func bush_back(i:int):
	if late_bushes.has(i) or not seen(woods.bushes[i].at): late_bushes[i]=true
	elif bush_home.has(i): pressed.append([i,0.,true])

func finish():
	for n in mown:
		if is_instance_valid(n):
			for i in mown[n]: n.multimesh.set_instance_transform(i,mown[n][i])
	for a in moving.values(): a.node.queue_free()
	for n in young.values(): n.queue_free()
	for i in home:
		var q=stage.map.trees[i]
		batch(q).set_instance_transform(q[4],home[i])
	for i in bush_home:
		var q=stage.map.bushes[i]
		batch(q).set_instance_transform(q[4],bush_home[i])
	leaves.queue_free()
	if clean_sheet: clean_sheet.queue_free()
	stumps.queue_free()
