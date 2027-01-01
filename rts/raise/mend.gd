extends "res://rts/raise/raise.gd"
# Repair: the machine turns its back to the building and puts out a narrow tongue of the frame. The bar runs out and
# back over the near edge and lays a thin new coat: the skin glows under it and cools. The building keeps its shape.
const RUN=2.6               # seconds for one way
const HALF=.72
const DEEP=2.7              # how far in, less where the roof goes up
var along:Vector2           # away from the machine
var across:Vector2
var from=0.                 # the edge and the end of the coat along that way
var to=0.
var far=0.                  # the end in the frame of the machine, for the tool
var aside=0.
var tall=.4
var relief_all
var clock=0.
var strip
var ray
var head={}

func repair(of,building,_half:float):
	makes=false
	begin(of,building,1.)

func setup():
	var v=home.basis*rig.global_basis.z
	along=Vector2(v.x,v.z).normalized()
	across=Vector2(along.y,-along.x)
	relief_all=relief("",[])
	var me=home*rig.global_position
	aside=Vector2(me.x,me.z).dot(across)
	var start=Vector2(me.x,me.z).dot(along)
	var s=start+1.7
	while s<start+9. and roof(s)<.35: s+=.1
	from=s+.1
	tall=roof(from)
	to=from
	# the end of the frame sticks out half a metre further than the bar goes
	while to<from+DEEP and (to<from+1.2 or roof(to+.6)<maxf(3.6,tall+.8)):
		to+=.1
		tall=maxf(tall,roof(to))
	for i in 7: tall=maxf(tall,roof(to+i*.1))
	far=to-start
	fresh.set_shader_parameter("low",1e3)
	fresh.set_shader_parameter("high",1e3)
	fresh.set_shader_parameter("along",along)
	fresh.set_shader_parameter("seam",HALF)
	fresh.set_shader_parameter("seam_dir",across)
	fresh.set_shader_parameter("seam_at",aside)
	fresh.set_shader_parameter("seam_top",tall)
	house.merged.material_override=fresh
	strip=box(props,Vector3.ZERO,Vector3.ONE,hot)
	var air=ShaderMaterial.new()
	air.shader=preload("res://rts/raise/tools/veil.gdshader")
	air.set_shader_parameter("hue",rig.lamps.albedo_color)
	air.set_shader_parameter("size",HALF*2.)
	ray=box(props,Vector3.ZERO,Vector3.ONE,air)
	ray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.tool.take(self)

func roof(s:float)->float:
	var top_=0.
	for w in [-1.,-.5,0.,.5,1.]:
		var p=along*s+across*(aside+w*(HALF+.35))
		top_=maxf(top_,height(relief_all,Vector3(p.x,0,p.y)))
	return top_

func step(dt:float):
	if not is_instance_valid(house): return
	tick=dt
	props.visible=rig.is_visible_in_tree()
	clock+=dt
	show()

func show():
	const FIRST=1.3
	var t=maxf(0.,clock-FIRST)
	var i=int(t/RUN)
	var u=t/RUN-i
	var way=1. if i%2==0 else -1.
	var k=clampf((u-.10)/.84,0.,1.)
	var s=lerpf(from,to,k if way>0. else 1.-k)
	var on=clock>FIRST and u>.10 and u<.95
	fresh.set_shader_parameter("edge",s)
	fresh.set_shader_parameter("way",way)
	fresh.set_shader_parameter("heat",smoothstep(.10,.2,u)*(1.-smoothstep(.90,1.,u)) if on else 0.)
	head={"at":site*Vector3(along.x*s+across.x*aside,tall,along.y*s+across.y*aside),"across":site.basis*Vector3(across.x,0,across.y),
		"half":HALF,"thick":.1,"on":on,"ready":clampf(clock/FIRST,0.,1.),"away":0.,"q":0.}
	rig.tool.follow(head,tick,self)
	strip.visible=on and rig.tool.ready()
	ray.visible=strip.visible
	if strip.visible:
		var eye=rig.tool.eye()
		if is_nan(eye): eye=head.at.y+.3
		var foot=site.origin.y+maxf(roof(s),.1)
		var frame=Basis(head.across,Vector3.UP,head.across.cross(Vector3.UP))
		strip.global_transform=Transform3D(frame*Basis.from_scale(Vector3(HALF*2.,.04,.05)),Vector3(head.at.x,foot+.04,head.at.z))
		# it beats: weld, pause, weld
		ray.material_override.set_shader_parameter("power",.75 if fposmod(clock*3.,1.)>.4 else .26)
		ray.global_transform=Transform3D(frame*Basis.from_scale(Vector3(HALF*2.,maxf(.05,eye-foot),.03)),Vector3(head.at.x,(eye+foot)*.5,head.at.z))

func top(p:Vector3)->float: return height(relief_all,home*p)

func restore(): pass

func leave():
	super.leave()
	rig.tool.drop()
	if is_instance_valid(house) and house.merged.material_override==fresh: house.merged.material_override=house.paint
