extends RefCounted
# One building being put up by one machine. Everything shown is a function of the progress `q`, so work may stop
# and go on with another machine. print.gd makes a new one, mend.gd repairs.
const CELL=.5
const N=26                  # the height map covers 13 x 13 m
const Site=preload("res://builder_site.gd")
static var pictures={}      # building -> group -> height map
var rig
var house                   # the building
var site:Transform3D        # of the building
var home:Transform3D        # and back
var q=0.
var goal=0.
var pace=0.
var tick=0.
var makes=true              # false: repair, the building is whole
var props:Node3D            # belongs to the place of work, goes with the work
var rests=[]                # [node, its place, its data, lives on when the building is ready]
var fresh:ShaderMaterial    # paint of what is being made
var hot:StandardMaterial3D

func begin(of,building,seconds:float):
	rig=of
	house=building
	pace=1./seconds
	site=house.global_transform
	home=site.affine_inverse()
	q=done()
	goal=q
	props=Site.new()
	props.tint(rig.lamps.albedo_color)
	# not under the machine: a wreck would throw them about
	rig.get_parent().get_parent().add_child(props)
	props.global_transform=Transform3D.IDENTITY
	for a in house.parts:
		var alive=a[2].get("dynamic",a[2].get("lift",0.)>0. or a[2].get("keep",false))
		rests.append([a[0],a[1] if a[1] is Transform3D else Transform3D(a[0].basis.orthonormalized(),a[1]),a[2],alive])
	fresh=ShaderMaterial.new()
	fresh.shader=preload("res://rts/raise/raise.gdshader")
	for k in ["atlas","occlusion"]: fresh.set_shader_parameter(k,house.paint.get_shader_parameter(k))
	if house.paint.get_shader_parameter("relief"):
		fresh.set_shader_parameter("relief",house.paint.get_shader_parameter("relief"))
		fresh.set_shader_parameter("detailed",true)
	fresh.set_shader_parameter("to_site",Projection(home))
	hot=StandardMaterial3D.new()
	hot.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var hue:Color=rig.lamps.albedo_color
	hot.albedo_color=hue.lerp(Color.WHITE,.25)*1.5
	fresh.set_shader_parameter("hot",hue)
	if makes: house.raiser=self
	setup()
	show()

func box(parent,at:Vector3,dim:Vector3,finish):
	var n=props.piece(parent,at,dim,finish)
	if finish is Material and finish==hot: n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

# Factory has its own script and its own word for it.
func done()->float: return house.build_progress if house is Factory else house.progress

func setup(): pass
func show(): pass

func step(dt:float):
	tick=dt
	props.visible=rig.is_visible_in_tree()     # the fog hides the work with the machine
	if not is_instance_valid(house): return
	goal=done()
	# the match counts in ticks, the picture in frames
	q=clampf(q+pace*dt,goal-.02,goal+pace*.05)
	show()

# The building stands complete: its own look comes back.
func restore():
	for a in rests:
		a[0].transform=a[1]
		if a[0].material_override==fresh: a[0].material_override=house.paint
	house.merged.material_override=house.paint
	house.flare=1.

func leave():
	if is_instance_valid(props): props.queue_free()

# ---------- shapes of the parts ----------
func bounds(names)->AABB:
	var out:AABB
	var first=true
	for a in rests:
		if names and not a[2].name in names: continue
		var b=a[1]*a[0].get_aabb()
		out=b if first else out.merge(b)
		first=false
	return out

# Tops of a group of parts on a grid, once for a type of building.
func relief(key:String,names)->PackedFloat32Array:
	key=house.scene_file_path+key
	if pictures.has(key): return pictures[key]
	var map=PackedFloat32Array()
	map.resize(N*N)
	for a in rests:
		if names and not a[2].name in names: continue
		var b:AABB=a[1]*a[0].get_aabb()
		for x in range(maxi(0,int(b.position.x/CELL+N*.5)),mini(N-1,int(b.end.x/CELL+N*.5))+1):
			for z in range(maxi(0,int(b.position.z/CELL+N*.5)),mini(N-1,int(b.end.z/CELL+N*.5))+1):
				map[x+z*N]=maxf(map[x+z*N],b.end.y)
	pictures[key]=map
	return map

static func height(map:PackedFloat32Array,p:Vector3)->float:
	var x=int(floorf(p.x/CELL+N*.5))
	var z=int(floorf(p.z/CELL+N*.5))
	return map[x+z*N] if x>=0 and z>=0 and x<N and z<N else 0.

# Lamps of a building that has just been finished: two blinks, then full light that dies down. left: 1 -> 0 in 2.5 s
static func blaze(left:float)->float:
	if left<=0.: return 0.
	var t=(1.-left)*2.5
	if t<.30: return 1. if fposmod(t,.15)<.08 else .15
	return 1.-smoothstep(1.,2.5,t)

# Height of what stands at this point of the world now.
func top(_p:Vector3)->float: return 0.
