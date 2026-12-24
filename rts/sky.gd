extends Node
# The light of the hours: sun and moon, the air, the far country, and at night the lamps (night_lamps.gd).
# One directional light plays both the sun and the moon; it changes its place while it gives no light at all,
# so there is never a second set of shadows to pay for and never a jump of a shadow. Numbers: rts/sky.json.
# Always-day is exactly the light of the country as biomes.gd sets it.
const Lamps=preload("res://rts/night_lamps.gd")
const Structure=preload("res://structure.gd")
static var book:Dictionary
var stage
var sim
var day
var lamps
var keys=[]              # [second of the circle, the key]
var base={}              # the light of the country as it was before the match
var far=[]               # materials of the country beyond the rim, they fade into the sky
var fog                  # of the watched side, takes the hour as well
var last=-1.
var lamp_turn=true
var hour=0.
var night=0.             # 0 by day .. 1 in the dead of night, for the picture

func start(main,match_):
	stage=main
	sim=match_
	day=sim.day
	if book.is_empty(): book=JSON.parse_string(FileAccess.get_file_as_string("res://rts/sky.json"))
	var env=stage.cam.environment
	base={"sun":stage.sun.light_color,"power":stage.sun.light_energy,"turn":stage.sun.rotation_degrees,
		"air":env.ambient_light_color,"fill":env.ambient_light_energy,"sky":stage.Biomes.sky(stage.biome)}
	for q in book.keys: keys.append([second(q.at),q])
	for name in stage.skins: if name.begins_with("far_"): far.append(stage.skins[name])
	lamps=Lamps.new()
	add_child(lamps)
	lamps.start(stage,sim,book.lamps)
	paint(true)

func second(at:Array)->float:
	var t=0.
	for p in day.PHASES:
		if p==at[0]: return t+float(day.rules.length[p])*at[1]
		t+=float(day.rules.length[p])
	return t

func _process(_dt):
	if sim==null: return
	paint(false)
	# on a fast screen the lamps move every other frame, never in the one that carries the driving
	lamp_turn=not lamp_turn or Engine.get_frames_per_second()<90
	if lamp_turn: lamps.renew(night,light_now)

var light_now=Color(1,1,1)      # what a white wall in the open gives back, for the lamps

static func mixed(a,b,k:float)->Color: return Color(lerpf(a[0],b[0],k),lerpf(a[1],b[1],k),lerpf(a[2],b[2],k))

func paint(at_once:bool):
	hour=day.hour()
	if hour==last and not at_once: return
	last=hour
	var env:Environment=stage.cam.environment
	if day.mode=="day":
		put(base.sun,base.power,base.air,base.fill,base.sky,base.turn)
		night=0.
		return
	var i=0
	while i<keys.size()-1 and keys[i+1][0]<=hour: i+=1
	var a=keys[i]
	var b=keys[(i+1)%keys.size()]
	var span=(b[0] if i+1<keys.size() else day.round_)-a[0]
	var k=smoothstep(0.,1.,clampf((hour-a[0])/maxf(span,.001),0.,1.))
	var p=a[1]
	var q=b[1]
	var own=lerpf(p.own,q.own,k)
	var land=book.country.get(stage.biome,{"power":1.,"fill":1.})
	# the correction of a country counts only away from its own daylight
	var power=lerpf(p.power,q.power,k)*lerpf(land.power,1.,own)
	var fill=lerpf(p.fill,q.fill,k)*lerpf(land.fill,1.,own)
	var sun=mixed(p.sun,q.sun,k).lerp(base.sun,own)
	var air=mixed(p.air,q.air,k).lerp(base.air,own)
	# warm ground needs a bluer moon to look like night
	if land.has("night"): air=air.lerp(Color(air.r*land.night[0],air.g*land.night[1],air.b*land.night[2]),1.-smoothstep(0.,.8,sim.daylight))
	var tint=mixed(p.sky,q.sky,k)
	var sky=Color(base.sky.r*tint.r,base.sky.g*tint.g,base.sky.b*tint.b)
	put(sun,base.power*power,air,base.fill*fill,sky,turn())
	night=1.-smoothstep(.04,.62,sim.daylight)

# Where the light stands: a smooth bow through three marks.
func turn()->Vector3:
	for name in ["sun","moon"]:
		var q=book[name]
		var a=second(q.from)
		var b=second(q.to)
		if b<a: b+=day.round_
		var t=hour if hour>=a else hour+day.round_
		if t>b: continue
		var k=(t-a)/(b-a)
		var y=q.yaw
		var bend=2.*(y[0]+y[2]-2.*y[1])
		var yaw=y[0]+(y[2]-y[0]-bend)*k+bend*k*k
		return Vector3(-lerpf(q.low,q.high,pow(sin(PI*k),.7)),yaw,0.)
	return base.turn

func put(sun:Color,power:float,air:Color,fill:float,sky:Color,place:Vector3):
	var env:Environment=stage.cam.environment
	stage.sun.light_color=sun
	stage.sun.light_energy=power
	stage.sun.rotation_degrees=place
	env.ambient_light_color=air
	env.ambient_light_energy=fill
	env.background_color=sky
	for m in far: m.set_shader_parameter("haze",sky)
	# painted light: what shaders give off by themselves instead of being lit follows the real one
	var now=weigh(sun,power,air,fill)
	var noon=weigh(base.sun,base.power,base.air,base.fill)
	light_now=now
	# half of the tint only: white walls stay white at sunset
	var q=Vector3(now.r/noon.r,now.g/noon.g,now.b/noon.b)
	RenderingServer.global_shader_parameter_set("sky_fill",q.lerp(Vector3.ONE*q.dot(Vector3(.3,.55,.15)),.5))
	var night:float=1.-smoothstep(.0,.8,sim.daylight) if day.mode!="day" else 0.
	RenderingServer.global_shader_parameter_set("sky_night",night)
	Structure.night=night
	if fog: fog.night=1.-smoothstep(0.,.8,sim.daylight) if day.mode!="day" else 0.
static func weigh(sun:Color,power:float,air:Color,fill:float)->Color:
	var s=sun.srgb_to_linear()
	var a=air.srgb_to_linear()
	return Color(s.r*power*.62+a.r*fill,s.g*power*.62+a.g*fill,s.b*power*.62+a.b*fill)

# The match is over: the stage gets back what it had.
func finish():
	if sim==null: return
	var was=day.mode
	day.mode="day"
	fog=null
	paint(true)
	day.mode=was
	lamps.finish()
	sim=null
