extends "res://rts/raise/raise.gd"
# The building is printed layer by layer: a bar goes to and fro over the site and the body grows under it.
# This file is the layers, the glowing cut, the cooling and the finish. Who carries the bar is the business of
# rig.tool, see tools/tool.gd. The state is a pure function of the progress, so any machine can go on with it.
const THICK=1.02            # of a layer, about
const FROM=.10              # share of the time for unfolding
const TO=.91                # and from here for folding
const TURN=.2               # of a pass: up and round
const COOL=.9               # how fast the cut goes dark, 1/s
var along:Vector2           # the way of the head in the frame of the building
var across:Vector2
var passes=[]               # {low,high,a,b,mid,half,from,to}
var relief_all
var layer=0.
var curtain
var strip
var beds=[]                 # slabs under the bodies that are open from below, they stay with the building
var head={}

func setup():
	# the bar runs away from the machine; one that comes from another side turns the layers its way
	var v=home.basis*rig.global_basis.z
	var way=Vector2(v.x,v.z).normalized().snapped(Vector2.ONE)
	if not house.has_meta("along") or absf(way.dot(house.get_meta("along")))<.5: house.set_meta("along",way)
	along=house.get_meta("along")
	across=Vector2(along.y,-along.x)
	relief_all=relief("",[])
	slice()
	house.merged.material_override=fresh
	house.merged.visible=true
	for a in rests:
		a[0].transform=a[1]
		a[0].visible=a[3]
	fresh.set_shader_parameter("along",along)
	for n in house.find_children("PrintBed*","",false,false): n.free()
	# a building with a floor of its own shape needs no slabs under it
	var own=house.get("plan")
	for a in rests:
		if own is Dictionary and own.get("floor",false): break
		var b:AABB=a[1]*a[0].get_aabb()
		if b.position.y<.05 and b.size.x*b.size.z>6.: bed(b.grow(-.08))
	var air=ShaderMaterial.new()
	air.shader=preload("res://rts/raise/tools/veil.gdshader")
	air.set_shader_parameter("hue",rig.lamps.albedo_color)
	air.set_shader_parameter("power",.62)
	curtain=box(props,Vector3.ZERO,Vector3.ONE,air)
	curtain.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip=box(props,Vector3.ZERO,Vector3.ONE,hot)
	rig.tool.take(self)

func slice():
	var tall=bounds([]).end.y+.01
	var many=clampi(roundi(tall/THICK),3,9)
	var total=0.
	for i in many:
		var low=tall*i/many
		var high=tall*(i+1)/many
		var a=INF
		var b=-INF
		var l=INF
		var r=-INF
		for d in rests:
			var it:AABB=d[1]*d[0].get_aabb()
			if it.end.y<low+.02 or it.position.y>high: continue
			for c in [it.position,it.end]:
				var p=Vector2(c.x,c.z)
				a=minf(a,p.dot(along))
				b=maxf(b,p.dot(along))
				l=minf(l,p.dot(across))
				r=maxf(r,p.dot(across))
		var w=b-a+3.2
		passes.append({"low":low,"high":high,"a":a-.1,"b":b+.1,"mid":(l+r)*.5,"half":(r-l)*.5+.1,"from":total,"to":total+w})
		total+=w
	for p in passes:
		p.from=lerpf(FROM,TO,p.from/total)
		p.to=lerpf(FROM,TO,p.to/total)

func bed(b:AABB):
	var lo=Vector2(b.position.x,b.position.z).dot(along)
	var hi=Vector2(b.end.x,b.end.z).dot(along)
	var n=box(props,Vector3.ZERO,Vector3.ONE,"464340")
	n.reparent(house,false)
	n.name="PrintBed%d"%beds.size()
	n.set_instance_shader_parameter("dims",Vector3.ONE*4.)
	beds.append([n,minf(lo,hi),maxf(lo,hi),absf(b.size.dot(Vector3(across.x,0,across.y))),b.get_center()])

func local_at(s:float,t:float,y:float)->Vector3: return Vector3(along.x*s+across.x*t,y,along.y*s+across.y*t)

func show():
	var i=0
	while i<passes.size()-1 and q>=passes[i].to: i+=1
	var p=passes[i]
	var old=passes[i-1] if i>0 else null
	var way=1. if i%2==0 else -1.
	var start=p.a if way>0. else p.b
	var end=p.b if way>0. else p.a
	# a pass: rise and turn round, then an even run
	var k=clampf((q-p.from)/(p.to-p.from),0.,1.)
	var turn=smoothstep(0.,TURN,k)
	var s=lerpf(start,end,clampf((k-TURN)/(1.-TURN),0.,1.))
	var over=q>=TO
	var first=FROM+TURN*(passes[0].to-FROM)
	var on=k>=TURN and not over
	layer=p.high if q>=first else 0.
	fresh.set_shader_parameter("low",p.low if i>0 else -.2)
	fresh.set_shader_parameter("high",p.high)
	fresh.set_shader_parameter("edge",s)
	fresh.set_shader_parameter("way",way)
	# what the last pass left hot goes on cooling under the new one
	fresh.set_shader_parameter("heat",exp(-(q-TO)/pace*1.6) if over else 1.)
	fresh.set_shader_parameter("under",old.low if old else -1e3)
	fresh.set_shader_parameter("last",(old.b if way<0. else old.a) if old else 0.)
	fresh.set_shader_parameter("ember",exp(-(q-p.from)/pace*COOL) if old else 0.)
	for a in rests:
		if a[3]:
			# lamps and glass come whole when the head has passed over them
			var b:AABB=a[1]*a[0].get_aabb()
			var c=b.get_center()
			a[0].visible=over or b.end.y<=p.low+.02 or (b.end.y<=p.high+.02 and way*(s-Vector2(c.x,c.z).dot(along))>.4)
	for b in beds:
		var a=b[1] if way>0. or i>0 else maxf(b[1],s)
		var e=b[2] if way<0. or i>0 else minf(b[2],s)
		b[0].visible=e-a>.05 and (i>0 or on)
		if b[0].visible: b[0].transform=Transform3D(Basis(Vector3(across.x,0,across.y)*b[3],Vector3.UP*.05,Vector3(along.x,0,along.y)*(e-a)),local_at((a+e)*.5,Vector2(b[4].x,b[4].z).dot(across),.04))
	var mid=p.mid
	var half=p.half
	var y=p.high
	if old:
		mid=lerpf(old.mid,p.mid,turn)
		half=lerpf(old.half,p.half,turn)
		y=lerpf(old.high,p.high,smoothstep(0.,TURN*.8,k))
		if k<TURN: s=lerpf(old.b if way<0. else old.a,s,turn)
	head={"at":site*local_at(s,mid,y),"across":site.basis*Vector3(across.x,0,across.y),"half":half,"thick":p.high-p.low,"on":on,
		"ready":clampf(q/first,0.,1.),"away":clampf((q-TO)/(.995-TO),0.,1.),"q":q}
	rig.tool.follow(head,tick,self)
	light()

# The sheet of light between the bar and the layer below.
func light():
	var on=head.on and rig.tool.ready()
	curtain.visible=on
	strip.visible=on
	if not on: return
	var eye=rig.tool.eye()
	if is_nan(eye): eye=head.at.y
	var foot=head.at.y-head.thick-.02
	var frame=Basis(head.across,Vector3.UP,head.across.cross(Vector3.UP))
	curtain.global_transform=Transform3D(frame*Basis.from_scale(Vector3(head.half*2.,eye-foot,.03)),Vector3(head.at.x,(eye+foot)*.5,head.at.z))
	curtain.material_override.set_shader_parameter("size",head.half*2.)
	strip.global_transform=Transform3D(frame*Basis.from_scale(Vector3(head.half*2.,.03,.10)),Vector3(head.at.x,eye,head.at.z))

func top(p:Vector3)->float: return minf(height(relief_all,home*p),layer)

func restore():
	super.restore()
	clean()

func clean():
	for b in beds: if is_instance_valid(b[0]): b[0].queue_free()
	beds.clear()

# Broken off: the cut goes dark by itself, the slabs wait for the next machine.
func leave():
	super.leave()
	rig.tool.drop()
	if is_instance_valid(house) and house.is_inside_tree() and house.raiser==self and done()<1.:
		var mat=fresh
		var from=1. if q<TO else 0.
		house.create_tween().tween_method(func(v): mat.set_shader_parameter("heat",v),from,0.,2.5)
