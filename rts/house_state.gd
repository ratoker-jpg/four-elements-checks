extends Node3D
# What has been done to a building, for everybody to see. The one door for the rules:
#   State.put(body, name, share)          share 0..1, 1 done. At once, no way in between: the same name and share give the same picture
#   State.put(body, name, share, true)    glides there in about a second (an order given up: put(hq,"tier_2",0.,true), then off)
#   State.off(body, name)                 takes it off;  State.clear(body)  everything
#   State.of(body)                        {name: share}
# Names:
#   hq         tier_2, tier_3                              share<1 the antenna rises; 1 the house stays larger
#   factory    factory_m1, factory_m2, factory_belt, factory_temper. The older house wears them on its roof (assets/factory_more.*),
#              the painted one on the ground in the free strip on its right (assets/factory_yard_more.*, brief 346).
#   separator  separator_elements, separator_minerals      the painted house wears the same set on the ground at its front right
#   laboratory guns, hulls, buildings, workers              the lamp; share 0 dark
#   any        fast, slow   how strong;   refit   busy, share of the time
# The other half of a pair, fast against slow and so on come off by themselves. put() is false when the name is not for this house.
const NAMES={"hq":["tier_2","tier_3"],"factory":["factory_m1","factory_m2","factory_belt","factory_temper"],
	"separator":["separator_elements","separator_minerals"],"laboratory":["guns","hulls","buildings","workers"]}
const ANY=["fast","slow","refit"]
const RIVALS=[["factory_belt","factory_temper"],["separator_elements","separator_minerals"],["fast","slow"],["guns","hulls","buildings","workers"]]
const PAIRS=["factory_belt","factory_temper","separator_elements","separator_minerals"]
const HATCH=.88            # of the study of a tier the antenna has come up, then the new storey is made
const Overload=preload("res://rts/overload.gd")
# A set of parts (assets/<name>_more.*) is made for one house and is seen on that one only. The older house wears the set of its own
# name, as it was made. A young one wears what stands here, moved as a whole to where it sits on it; no line: it shows nothing.
# The separator has no line: its roof set would hang over the young house, and no one shift puts both halves on the ground clear of it (346).
const YOUNG={"factory":["factory_yard",Vector3.ZERO]}
static var skins={}        # house -> [mesh, material, its book]
static var frame_mesh:ArrayMesh
static var frame_skin:ShaderMaterial
static var mist:QuadMesh
var body
var kind=""
var skin=""                # which set of parts it wears: assets/<skin>_more.*
var want={}                # name -> share as it was told
var seen={}                # and as it is shown
var more:MeshInstance3D
var frame:MeshInstance3D
var puffs=[]
var box:AABB
var colour=-1
var clock=0.
var bright=-1.
var quick=false            # the storey is made on the spot: the house has just changed under it (hq.gd), no antenna first

static func kind_of(house)->String:
	if house is Factory: return "factory"
	return house.id if "id" in house else ""
static func fits(house,name:String)->bool: return name in ANY or name in NAMES.get(kind_of(house),[])
static func node(house): return house.get_node_or_null("States")
static func of(house)->Dictionary:
	var s=node(house)
	return s.want.duplicate() if s else {}

static func put(house,name:String,share:=1.,glide:=false)->bool:
	if not fits(house,name): return false
	var s=node(house)
	if s==null:
		s=load("res://rts/house_state.gd").new()
		s.name="States"
		house.add_child(s)
		s.start(house)
	s.take(name,clampf(share,0.,1.),glide)
	return true
# The storey of this tier is made in a second, from the bottom up, with no antenna before it.
static func hatch(house,name:String)->bool:
	if not put(house,name,HATCH): return false
	node(house).quick=true
	return put(house,name,1.,true)
static func off(house,name:String):
	var s=node(house)
	if s: s.drop(name)
static func clear(house):
	for name in of(house): off(house,name)

func start(house):
	body=house
	kind=kind_of(house)
	moved()

# The house under it has changed its model.
func moved():
	box=body.merged.get_aabb()
	bright=-1.
	if seen: show_all()

func take(name:String,share:float,glide:bool):
	for group in RIVALS:
		if name in group:
			for other in group: if other!=name and want.has(other):
				want.erase(other)
				seen.erase(other)
	want[name]=share
	if not glide or not seen.has(name): seen[name]=share if not glide else 0.
	if name in NAMES.laboratory:       # its lamp has a glide of its own
		seen[name]=share
		if kind=="laboratory": body.set_section(name if share>0. else "",not glide)
	show_all()

func drop(name:String):
	if not want.has(name): return
	want.erase(name)
	seen.erase(name)
	if kind=="laboratory" and name in NAMES.laboratory: body.set_section("",true)
	show_all()
	if want.is_empty():
		name_free()
func name_free():
	self.name="StatesGone"
	queue_free()

func _process(dt): step(dt)
func step(dt:float):
	clock+=dt
	var moved_=false
	for name in seen:
		if seen[name]==want[name]: continue
		seen[name]=move_toward(seen[name],want[name],dt*(1.-HATCH if quick else 1./1.1))
		if seen[name]==want[name]: quick=false
		moved_=true
	if moved_ or colour!=body.color_index: show_all()
	follow()

# ---------- the picture of `seen` ----------
func show_all():
	colour=body.color_index
	var wear=0
	var rise=0.
	var fresh=Vector2.ZERO
	var busy=-1.
	if kind in ["hq","factory","separator"] and seen.keys().any(func(k): return k in NAMES[kind]):
		dress()
		var bits=skins[skin][2].groups
		for name in seen:
			if name in ["tier_2","tier_3"]:
				if name=="tier_3": wear|=1<<int(bits.tier_2)
				var s:float=seen[name]
				if s<1. and not quick:
					rise=minf(1.,s/HATCH)
					for g in bits: if g=="mast" or g.begins_with("section"): wear|=1<<int(bits[g])
				if s>HATCH: wear|=1<<int(bits[name])
				if s>HATCH and s<1.: fresh=Vector2(bits[name],height((s-HATCH)/(1.-HATCH),name))
			elif name in NAMES[kind]:
				var parts=[name]
				if name=="factory_m2": wear|=1<<int(bits.factory_m1)
				if name=="factory_belt": parts.append("chevrons")
				if name.begins_with("separator") and bits.has(name+"_inside"): parts.append(name+"_inside")
				if seen[name]>0.:
					for g in parts: if g==name or seen[name]>=1.: wear|=1<<int(bits[g])
				if seen[name]<1.: fresh=Vector2(bits[name],height(seen[name],name))
	if more:
		var young:=is_young()
		more.visible=wear!=0 and body.merged.visible and skin==(YOUNG.get(kind,[""])[0] if young else kind)
		more.position=YOUNG[kind][1] if young and kind in YOUNG else Vector3.ZERO
		more.set_instance_shader_parameter("wear",float(wear))
		more.set_instance_shader_parameter("rise",rise)
		more.set_instance_shader_parameter("fresh",fresh)
		more.set_instance_shader_parameter("faction",Factory.COLORS[colour])
		more.set_instance_shader_parameter("plate",body.plate(colour))
	for name in seen: if name=="refit" or (name in PAIRS and seen[name]<1.): busy=seen[name]
	if busy>=0. or frame: scaffold(busy)
	# things on the ground throw a shadow; under the frame of a refit they do without: two draws, no more
	if more and is_young() and kind in YOUNG: more.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if frame and frame.visible else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var mood:float=seen.get("fast",0.)-seen.get("slow",0.)
	if busy>=0.: mood=minf(mood,-.55)
	body.tempo=1.+maxf(mood,0.)*.6+minf(mood,0.)*.65
	if "dim" in body: body.dim=1.+minf(mood,0.)*.72+maxf(mood,0.)*.12
	set_mood(mood)
	if mood>0. or puffs: steam(mood)
	bright=-1.
	follow()

# From where to where a group reaches, so that it is made from the bottom up.
func height(share:float,name:String)->float:
	var span=skins[skin][3][name]
	return lerpf(span.x,span.y,share)+.01

static func warm(kind:String):
	if not skins.has(kind):
		var scene=load("res://assets/%s_more.glb"%kind).instantiate()
		var mesh=scene.find_child("More").mesh
		scene.free()
		var book=JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s_more.json"%kind))
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://house_more.gdshader")
		mat.set_shader_parameter("atlas",load("res://assets/%s_more_paint.png"%kind))
		mat.set_shader_parameter("occlusion",load("res://assets/%s_more_ao.png"%kind))
		if book.has("lift"):
			mat.set_shader_parameter("lift_first",float(book.lift.first))
			mat.set_shader_parameter("lift_step",float(book.lift.step))
		if book.groups.has("chevrons"): mat.set_shader_parameter("runner",float(book.groups.chevrons))
		var spans={}
		var data=mesh.surface_get_arrays(0)
		for g in book.groups:
			var low=INF
			var high=-INF
			for i in data[Mesh.ARRAY_VERTEX].size():
				if int(data[Mesh.ARRAY_TEX_UV2][i].x)!=int(book.groups[g]): continue
				low=minf(low,data[Mesh.ARRAY_VERTEX][i].y)
				high=maxf(high,data[Mesh.ARRAY_VERTEX][i].y)
			spans[g]=Vector2(low,high)
		skins[kind]=[mesh,mat,book,spans]

func is_young()->bool: return body.has_method("young") and body.young()

func dress():
	if more: return
	skin=YOUNG[kind][0] if is_young() and kind in YOUNG else kind
	warm(skin)
	more=MeshInstance3D.new()
	more.name="More"
	more.mesh=skins[skin][0]
	more.material_override=skins[skin][1]
	# the headquarters throws a longer shadow than before; small things on a roof do without (things of a young house stand on the ground: show_all)
	more.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind=="hq" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	more.custom_aabb=AABB(Vector3(-6,0,-6),Vector3(12,14,12))
	add_child(more)

# Lamps of what it wears burn as those of the house.
func follow():
	if more==null: return
	var g:float=body.glow if kind=="factory" else .64*smoothstep(0.,1.,body.level)
	if absf(g-bright)<.004: return
	bright=g
	more.set_instance_shader_parameter("glow",g)

func set_mood(mood:float):
	if more: more.set_instance_shader_parameter("mood",mood)
	for n in body.get_node("Model").get_children():
		if n is MeshInstance3D and n.visible: n.set_instance_shader_parameter("mood",mood)

# Busy: a frame of light goes up along the walls, as high as the share of the work.
func scaffold(share:float):
	if frame==null:
		if frame_mesh==null: make_frame()
		frame=MeshInstance3D.new()
		frame.name="Frame"
		frame.mesh=frame_mesh
		frame.material_override=frame_skin
		frame.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(frame)
	frame.visible=share>=0. and body.merged.visible
	if not frame.visible: return
	var c=box.get_center()
	frame.scale=Vector3(box.size.x*.5+.28,1.,box.size.z*.5+.28)
	frame.position=Vector3(c.x,lerpf(.55,box.end.y+.15,share),c.z)
	frame.set_instance_shader_parameter("faction",Factory.COLORS[colour])

static func make_frame():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# UV.x 0 beam, 1 the sheet of light under it; UV.y how far down
	for side in 4:
		var turn=Basis(Vector3.UP,side*PI*.5)
		for q in [[Vector3(-1,.09,1),Vector3(1,.09,1),Vector3(1,-.09,1),Vector3(-1,-.09,1),0.],[Vector3(-1,.09,.955),Vector3(1,.09,.955),Vector3(1,.09,1),Vector3(-1,.09,1),0.],[Vector3(-1,-.09,1),Vector3(1,-.09,1),Vector3(1,-1.25,1),Vector3(-1,-1.25,1),1.]]:
			for i in [0,1,2,0,2,3]:
				st.set_uv(Vector2(q[4],0. if i<2 else 1.))
				st.add_vertex(turn*q[i])
	frame_mesh=st.commit()
	frame_skin=ShaderMaterial.new()
	frame_skin.shader=preload("res://rts/busy.gdshader")

# Driven: quick warm breath from the roof.
func steam(mood:float):
	if puffs.is_empty():
		if mist==null:
			mist=QuadMesh.new()
			mist.material=ShaderMaterial.new()
			mist.material.shader=preload("res://rts/breath.gdshader")
		var n=MultiMeshInstance3D.new()
		n.multimesh=MultiMesh.new()
		n.multimesh.transform_format=MultiMesh.TRANSFORM_3D
		n.multimesh.use_custom_data=true
		n.multimesh.mesh=mist
		n.multimesh.instance_count=6
		for i in 6:
			var a=i*2.4
			n.multimesh.set_instance_transform(i,Transform3D(Basis(),Vector3(cos(a)*box.size.x*.24,box.end.y*.80,sin(a)*box.size.z*.24)+box.get_center()*Vector3(1,0,1)))
			n.multimesh.set_instance_custom_data(i,Color(i*.618,i*.37,0,0))
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb=AABB(Vector3(-6,0,-6),Vector3(12,16,12))
		add_child(n)
		puffs.append(n)
	puffs[0].visible=mood>.02 and body.merged.visible
	puffs[0].set_instance_shader_parameter("power",clampf(mood,0.,1.))
