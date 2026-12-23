extends Node3D
# The wall of trophies, on the left of the hall. Ten places; what hangs where is in the profile (rts/ui/profile.gd).
# Lives in the hall, its units are the hall's.
const Crest=preload("res://rts/ui/menu/crest.gd")
const Look=preload("res://rts/ui/skin.gd")
const Hall=preload("res://rts/ui/menu/hall.gd")
const Profile=preload("res://rts/ui/profile.gd")
var hall
var profile
var places=[]                 # {node, ring, thing, name}
var lit=-1                    # the place that is pointed at or chosen
var time=0.

func build(the_hall,the_profile):
	hall=the_hall
	profile=the_profile
	position=Vector3(Hall.LEFT+.02,0,0)
	rotation.y=PI*.5
	var steel=hall.metal(Color("2a3239"),.42,.75)
	var edge=hall.metal(Color("8f999f"),.38,.7)
	for i in Profile.PLACES:
		var n=Node3D.new()
		add_child(n)
		# along the wall, the first place is the far one, next to the gate
		n.position=Vector3([8.15,5.65,2.75,.25,-2.65][i/2],5.75 if i%2==0 else 3.05,.10)
		var back=CylinderMesh.new()
		back.top_radius=1.08
		back.bottom_radius=1.15
		back.height=.14
		back.radial_segments=48
		var b=MeshInstance3D.new()
		b.mesh=back
		b.material_override=steel
		b.rotation.x=PI*.5
		n.add_child(b)
		var ring=TorusMesh.new()
		ring.inner_radius=1.06
		ring.outer_radius=1.14
		ring.rings=48
		ring.ring_segments=8
		var r=MeshInstance3D.new()
		r.mesh=ring
		r.material_override=edge.duplicate()
		r.rotation.x=PI*.5
		r.position.z=.07
		n.add_child(r)
		places.append({"node":n,"ring":r,"thing":null,"name":""})
	renew()

func renew():
	for i in places.size():
		var q=places[i]
		var name_:String=profile.shelf[i]
		if q.name==name_: continue
		q.name=name_
		if q.thing: q.thing.queue_free()
		q.thing=null
		if name_=="": continue
		q.thing=thing(name_)
		q.thing.position.z=.18
		q.node.add_child(q.thing)
		q.thing.set_meta("since",time)
		quiet(q.thing)

var shown=1.
# Crests and the glass of the lamp shine by themselves: the lamps of the hall do not dim them.
func quiet(thing_:Node3D):
	for n in thing_.find_children("*","MeshInstance3D",true,false):
		if n.material_override is ShaderMaterial and n.has_meta("shines"): n.material_override.set_shader_parameter("show",shown)

func thing(name_:String)->Node3D:
	var top=Node3D.new()
	var steel=hall.metal(Color("7f8a91"),.36,.85)
	var dark=hall.metal(Color("23292e"),.5,.8)
	if name_.begins_with("crest_"):
		var f=name_.trim_prefix("crest_")
		var c=Crest.crest(f)
		c.node.scale=Vector3.ONE*.80
		for q in [c.rim,c.studs]:
			q.material_override.set_shader_parameter("span",Vector2(-1.25,1.25))
			q.material_override.set_shader_parameter("aura",Color(Look.COATS[f],0.))
		c.sign.material_override.set_shader_parameter("fire",.55)
		top.add_child(c.node)
		for n in c.node.get_children(): n.set_meta("shines",true)
		return top
	match name_:
		"barrel":
			gun(top,"thunder","purple",Vector3(.14,-.18,.26),PI*.25,.80)
			hall.box(Vector3(.5,.14,.40),Vector3(-.50,.50,.14),steel,.03,top).rotation.z=PI*.25
		"crossed":
			gun(top,"railgun","yellow",Vector3(.36,-.42,.20),PI*.25,.66)
			gun(top,"railgun","cyan",Vector3(-.36,-.42,.40),-PI*.25,.66)
		"tracks":
			# three belts of links, bent by the fight
			for k in 3:
				for i in 9:
					var y=.98-i*.245
					var x=(k-1)*.62+.05*sin(i*.9+k*2.)
					var link=hall.box(Vector3(.50,.20,.13),Vector3(x,y,.10+.03*sin(i*1.7+k)),dark if (i+k)%2 else steel,.04,top)
					link.rotation.z=.10*cos(i*.9+k*2.)
					hall.box(Vector3(.12,.12,.12),Vector3(0,0,.10),steel,.03,link)
		"plate":
			hall.box(Vector3(1.9,1.5,.16),Vector3(0,0,.06),hall.metal(Color("b0a27c"),.34,.85),.05,top)
			for x in [-.84,.84]: for y in [-.64,.64]: hall.box(Vector3(.12,.12,.08),Vector3(x,y,.17),dark,.03,top)
			var hq=load("res://hq.tscn").instantiate()
			hq.process_mode=Node.PROCESS_MODE_DISABLED
			var side=Look.FACTIONS.find(Look.sides[Look.me])
			hq.ready.connect(func(): hq.set_color(side))
			hq.position=Vector3(0,-.56,.14)
			hq.scale=Vector3(.135,.135,.050)
			top.add_child(hq)
		"lamp":
			var body=CylinderMesh.new()
			body.top_radius=.74
			body.bottom_radius=.50
			body.height=.72
			body.radial_segments=32
			var b=MeshInstance3D.new()
			b.mesh=body
			b.material_override=dark
			var head=Node3D.new()
			top.add_child(head)
			head.position=Vector3(0,.12,.62)
			head.rotation=Vector3(PI*.5-.25,0,.35)
			head.add_child(b)
			var glass=CylinderMesh.new()
			glass.top_radius=.64
			glass.bottom_radius=.64
			glass.height=.05
			var g=MeshInstance3D.new()
			g.mesh=glass
			g.position.y=.37
			var m=ShaderMaterial.new()
			m.shader=Shader.new()
			# ribbed glass, a bright coil in the middle
			m.shader.code="shader_type spatial;render_mode unshaded;uniform float show=1.;varying vec3 p;void vertex(){p=VERTEX;}void fragment(){float r=length(p.xz)/.64;float rib=.82+.18*sin(p.x*70.);ALBEDO=(mix(vec3(.10,.14,.22),vec3(.42,.56,.86),exp(-r*r*3.2))+vec3(1.4,1.5,1.7)*exp(-r*r*46.))*rib*show;}"
			g.material_override=m
			g.set_meta("shines",true)
			head.add_child(g)
			for x in [-.70,.70]: hall.box(Vector3(.12,1.3,.16),Vector3(x,-.18,.40),steel,.03,top)
			hall.box(Vector3(1.6,.14,.5),Vector3(0,-.86,.28),steel,.03,top)
			var l=SpotLight3D.new()
			l.light_color=Color("cfe0ff")
			l.light_energy=.5
			l.spot_angle=17.
			l.spot_range=6.
			l.light_volumetric_fog_energy=1.4
			l.rotation.x=PI*.5
			head.add_child(l)
			l.position.y=.4
	return top
# A gun taken off a tank, muzzle up.
func gun(top:Node3D,kind:String,side:String,at:Vector3,turn:float,size:float):
	var t=Tank.new()
	t.setup("hunter",kind,side,1,1)
	t.process_mode=Node.PROCESS_MODE_DISABLED
	for c in t.visual.get_children(): if c!=t.turret: c.queue_free()
	t.turret.position=Vector3.ZERO
	var hold=Node3D.new()
	top.add_child(hold)
	hold.position=at
	# the barrel looks along -Z: laid against the wall and leaned
	hold.rotation=Vector3(0,0,turn)
	hold.add_child(t)
	t.rotation=Vector3(PI*.5,0,0)
	t.scale=Vector3.ONE*size

func step(dt:float,near:float):
	time+=dt
	# from afar the wall is only a quiet background of the words
	var show_=lerpf(.30,1.,smoothstep(0.,.8,near))
	if not is_equal_approx(show_,shown):
		shown=show_
		for q in places: if q.thing: quiet(q.thing)
	for i in places.size():
		var q=places[i]
		var on=1. if i==lit else 0.
		var m=q.ring.material_override
		m.emission_enabled=true
		m.emission=hall.coat
		m.emission_energy_multiplier=lerpf(m.emission_energy_multiplier if m.has_meta("on") else 0.,2.8*on+(.20 if near>.5 else 0.),1.-exp(-dt*10.))
		m.set_meta("on",true)
		if q.thing:
			var a=clampf((time-q.thing.get_meta("since"))/.35,0.,1.)
			q.thing.position.z=.18+(1.-a)*(1.-a)*1.2
			q.thing.scale=Vector3.ONE*(1.+.05*on)
