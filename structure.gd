extends Node3D
# Static parts share a baked draw. Dynamic pieces stay separate after completion.
@export var id:String
var plan:Dictionary
var parts=[]
var moving={}
var merged:MeshInstance3D
var powered=true
var working=false
var active=false
var clock=0.
var level=0.   # lamps follow the orders softly: 0 dark, 1 working
const FADE=.8
var progress=1.
var raiser=null    # rts/raise: while a builder works, it decides where the parts are
var flare=0.       # the lamps blaze up when the building is ready
var color_index=0
var dim=1.                  # of the lamps in the colour of the side, less when it is held back
var tempo=1.                # of its work: driven or held back (rts/house_state.gd)
var paint:ShaderMaterial
static var paints={}
static var lamp:ShaderMaterial   # glow in the faction colour, shared by all buildings

func _ready():
	id=scene_file_path.get_file().get_basename()
	plan=JSON.parse_string(FileAccess.get_file_as_string("res://assets/"+id+".json"))
	if not paints.has(id):
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://building.gdshader")
		for pair in [["atlas","_paint"],["occlusion","_ao"]]:
			mat.set_shader_parameter(pair[0],load("res://assets/"+id+pair[1]+".png"))
		paints[id]=mat
	paint=paints[id]
	merged=$Model.find_child("Merged")
	merged.material_override=paint
	var count={}
	var seen={}
	for d in plan.parts: count[d.stage]=count.get(d.stage,0)+1
	for d in plan.parts:
		var n=$Model.find_child(d.name)
		n.material_override=paint
		var i=seen.get(d.stage,0)
		seen[d.stage]=i+1
		var start=(d.stage-1.+.58*i/maxf(count[d.stage]-1.,1.))*.2
		parts.append([n,n.transform,d,start,Vector3(d.off[0],0,d.off[2])])
		if d.dynamic: moving[d.name]=n
	setup_effects()
	set_color(0)
	set_build_progress(1.)

# Parts that glow in the colour of the owner. Windows and slits stay blue in building.gdshader.
func light_up(node):
	if not lamp:
		lamp=ShaderMaterial.new()
		lamp.shader=preload("res://lamp.gdshader")
	node.material_override=lamp

func tint(node,glow:float):
	node.set_instance_shader_parameter("faction",coat(color_index))
	node.set_instance_shader_parameter("glow",glow*dim)

func beam(at:Vector3,reach:float)->OmniLight3D:
	var l=OmniLight3D.new()
	l.position=at
	l.omni_range=reach
	l.light_specular=0.
	add_child(l)
	return l

func setup_effects(): pass
func animate(): pass
func validate_motion(): pass

static func coat(i:int)->Color:
	# Leave headroom for the blue channel on sunlit violet trim.
	var c=[Color("00e1ef"),Color("56e557"),Color("ffbf16"),Color("bc63ff")][i]
	if i==3: c.b=.983
	if i==2: c.b=.084
	return c

func set_color(i:int):
	color_index=clampi(i,0,3)
	for n in $Model.get_children():
		if n is MeshInstance3D and n.material_override==paint:
			n.set_instance_shader_parameter("faction",coat(color_index))
	advance(0.)

func set_build_progress(value:float):
	progress=clampf(value,0.,1.)
	if raiser:
		if progress<1.:
			advance(0.)
			return
		raiser.restore()
		raiser=null
	merged.visible=progress==1.
	for a in parts:
		var n=a[0]
		n.transform=a[1]
		if merged.visible:
			n.visible=a[2].dynamic
		else:
			var q=clampf((progress-a[3])/.084,0.,1.)
			n.visible=q>0.
			n.position+=Vector3.UP*(2.2*(1.-smoothstep(0.,.78,q)))+a[4]*(1.-smoothstep(.55,1.,q))
			n.scale=Vector3.ONE*maxf(.02,smoothstep(0.,.16,q))
			if n.material_override==paint: n.set_instance_shader_parameter("glow",0.)
	advance(0.)

func blaze()->float: return load("res://rts/raise/raise.gd").blaze(flare) if flare>0. else 0.

func set_power(on:bool):
	powered=on
	advance(0.)

func set_working(on:bool):
	working=on
	advance(0.)

func _process(dt): advance(dt)

func advance(dt:float):
	active=progress==1. and working and powered
	if active: clock+=dt*tempo
	level=0. if progress<1. else move_toward(level,float(active),dt/FADE)
	flare=move_toward(flare,0.,dt/2.5)
	merged.set_instance_shader_parameter("glow",maxf(.64*smoothstep(0.,1.,level),1.2*blaze()))
	animate()

