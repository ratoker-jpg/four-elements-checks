extends RefCounted
# How the world answers a gun: the air under the muzzle and what flies off the thing that was hit. Only a picture: the fight
# never asks it anything, and its chance is its own.
#   blow(gun, p, d)             a shot left the barrel at p along d: dust, lumps, ripples of the ground below
#   hit(gun, p, d, what)        a shot came to p along d. what: "armour", "wall", "wood", or "land" - then the ground tells
# Everything is one draw: a ring of quads that the card moves by itself (vfx/movement.gdshader). A shot costs the processor
# only the moment it is born; what is out of the picture costs nothing, and from high above there is less of it.
const ROOM=3072
const FRAME=220            # new quads in one frame, no more: a volley of a whole army is thinned out
# How hard a gun strikes, 1 the thunder. Sizes, numbers and heights all follow it.
const POWER={"thunder":1.,"railgun":.78,"hammer":.55,"pellet":.13,"smoky":.52,"turret":.62,"ricochet":.36,"twins":.32,"vulcan":.15}
const LOUD={"thunder":1.,"railgun":.85,"shotgun":.75,"smoky":.5,"turret":.6,"ricochet":.3,"twins":.24,"vulcan":.12}
# Only a heavy blow drives a ring over the ground, this wide against the thunder; the light guns have none (the owner, 24.12).
const RING={"thunder":1.,"railgun":.85,"shotgun":.6,"turret":.5,"smoky":.38}
var move                   # vfx/movement.gd: knows the soil
var map:LandMap
var pool:=MultiMesh.new()
var mat:=ShaderMaterial.new()
var rng:=RandomNumberGenerator.new()
var total:=0
var left:=FRAME
var near:=1.               # 1 close, less from far away
var seen:=Callable()       # (Vector2) -> bool: is it in the picture
var home:Node              # where its nodes hang
var house_at:=Callable()    # (Vector3) -> the building whose wall is there, or null
var paint_of:=Callable()    # (building) -> the colour of its side

func _init(movement,scene):
	move=movement
	home=scene
	map=scene.map
	rng.seed=105
	pool.transform_format=MultiMesh.TRANSFORM_3D
	pool.use_custom_data=true
	pool.use_colors=true
	pool.mesh=QuadMesh.new()
	pool.instance_count=ROOM
	pool.visible_instance_count=0
	pool.custom_aabb=AABB(Vector3(map.org.x-10.,-5.,map.org.y-10.),Vector3(map.cells.x*4.+20.,25.,map.cells.y*4.+20.))
	mat.shader=preload("res://vfx/movement.gdshader")
	mat.render_priority=4
	var node=MultiMeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh=pool
	node.material_override=mat
	scene.add_child(node)
	nodes.append(node)

# The match is over: the map stays for the next one, nothing of this one may.
func close():
	for node in nodes: if is_instance_valid(node): node.queue_free()
	nodes.clear()
	under=null
	marks=null
	owners.clear()
	seen=Callable()
	house_at=Callable()
	paint_of=Callable()
	bursts.clear()
var nodes=[]               # what it has hung on the map
var under                  # vfx/under.gd: shadows and light of what is in the air
func finish(time:float):
	mat.set_shader_parameter("clock",time)
	left=FRAME
	if marks: tidy()
func zoom(size:float): near=clampf(1.25-size/70.,.45,1.)
func level(p:Vector3)->float: return maxf(map.height_at(flat(p)),LandMap.WATER)
func over_water(p:Vector3)->bool: return map.height_at(flat(p))<LandMap.WATER-.02 and p.y<LandMap.WATER+.8 and map.bridge_at(flat(p),0.)==null

# As movement.gd emit(), and born `wait` seconds from now.
func emit(kind:int,p:Vector3,v:Vector3,life:float,size:float,color:Color,wait:=0.,dir:=Vector2.RIGHT):
	if left<=0: return
	left-=1
	var i:=total%ROOM
	total+=1
	pool.set_instance_transform(i,Transform3D(Basis(Vector3(dir.x,0,dir.y),Vector3.UP,v),p))
	pool.set_instance_custom_data(i,Color(move.time+wait,life,size,kind+rng.randf()*.99))
	pool.set_instance_color(i,color)
	pool.visible_instance_count=mini(ROOM,total)

func many(n:float)->int:
	n*=near
	return int(n)+int(rng.randf()<n-int(n))
# A puff in the air, beside a wall or over water: nothing under it to melt into.
func aloft(c:Color)->Color: return Color(c,.5)
func about(c:Color,by:=.12)->Color:
	var k:=rng.randf_range(1.-by,1.+by)
	return Color(c.r*k,c.g*k,c.b*k)
func flat(v:Vector3)->Vector2: return Vector2(v.x,v.z)

# Torn smoke: n balls that climb to about `up` metres while the wind takes them.
func smoke(n:int,p:Vector3,wide:float,up:float,size:float,life:float,c:Color,wait:=0.):
	for i in n:
		var a:=Vector2.RIGHT.rotated(rng.randf()*TAU)*wide*sqrt(rng.randf())
		var q:=i/float(maxi(1,n))
		var tone:=about(c,.16)
		tone.a=c.a*rng.randf_range(.8,1.)
		emit(9,p+Vector3(a.x,rng.randf_range(-.4,.4)*wide,a.y),Vector3(a.x*.6,up*rng.randf_range(.6,1.1),a.y*.6),life*rng.randf_range(.75,1.2),size*rng.randf_range(.75,1.2),tone,wait*(.4+.9*q))

# ---------- the air under the muzzle ----------
# The smoke of the barrel: as dark and as large as the ball that hung there before.
const FUME={"thunder":[8,.95,Color(.075,.078,.052,.50)],"shotgun":[6,.80,Color(.09,.09,.076,.45)]}
func fume(gun:String,p:Vector3,d:Vector3):
	var q=FUME.get(gun)
	if q==null or seen.is_valid() and not seen.call(flat(p)): return
	for i in many(q[0]):
		var c:=about(q[2],.2)
		c.a=q[2].a
		emit(9,p+d*rng.randf_range(.2,1.3)+Vector3(rng.randf_range(-.22,.22),rng.randf_range(-.15,.25),rng.randf_range(-.22,.22)),d*rng.randf_range(.3,1.5)+Vector3(rng.randf_range(-.35,.35),rng.randf_range(.25,1.1),rng.randf_range(-.35,.35)),rng.randf_range(.9,1.35),q[1]*rng.randf_range(.45,1.),c,.03+.02*i)

func blow(gun:String,p:Vector3,d:Vector3):
	var k:float=LOUD.get(gun,.3)
	var way:=flat(d).normalized()
	var at:=flat(p)+way*(.35+.55*k)
	if seen.is_valid() and not seen.call(at): return
	var h:=map.height_at(at)
	var wet:=h<LandMap.WATER-.02
	if wet: h=LandMap.WATER
	var gap:=p.y-h
	if gap>3.2 or gap<-.5: return          # over a cliff there is nothing to stir
	k*=1.-smoothstep(1.6,3.2,gap)
	var ring:float=RING.get(gun,0.)
	if wet:
		if ring<=0.:
			ripple(Vector3(at.x,h,at.y),way,.5)
			return
		for i in many(1.+1.6*ring): emit(4,Vector3(at.x,h+.03,at.y),Vector3(way.x,0,way.y)*.5,.7+.5*ring,.9+1.5*ring+.5*i,Color(.42,.60,.60),.05*i)
		for i in many(7.*k):
			var a:=way.rotated(rng.randf_range(-1.3,1.3))
			emit(1,Vector3(at.x,h+.05,at.y),Vector3(a.x,0,a.y)*rng.randf_range(.8,2.4)*(.5+k)+Vector3.UP*rng.randf_range(.8,1.9),.4,rng.randf_range(.07,.13),Color(.30,.45,.46))
		return
	var s:Dictionary=move.soil(at)
	var c:Color=s.dust
	var easy:float=s.loose
	if ring<=0.:
		for i in many(1.6*easy): haze(Vector3(at.x,h,at.y),way,s,.6)
		return
	# a low ring that runs away from under the barrel, longer ahead than aside, and a few puffs torn off it. On turf it is
	# paler than the dust itself, or nobody would see it from above
	var low:=about(c.lerp(Color(.86,.85,.70),.34*(1.-easy)),.04)
	low.a=.62
	emit(8,Vector3(at.x,h+.16,at.y),Vector3(way.x,0,way.y)*(.7+1.5*k),(.55+.50*ring)*(.85+.25*easy),(1.6+7.4*ring)*(.74+.26*easy),low,0.,way)
	if ring>.55: emit(8,Vector3(at.x,h+.16,at.y),Vector3(way.x,0,way.y)*(.4+.9*k),(.7+.5*ring)*(.85+.25*easy),(1.5+4.*ring)*(.74+.26*easy),low,.05,way)
	for i in many((1.+4.*k)*(.3+.7*easy)):
		var a:=way.rotated(rng.randf_range(-.9,.9))
		var fast:=(1.+2.4*k)*rng.randf_range(.6,1.1)
		emit(0,Vector3(at.x+a.x*.4,h+.16,at.y+a.y*.4),Vector3(a.x*fast,rng.randf_range(.1,.3),a.y*fast),rng.randf_range(.5,.9)*(.7+.45*k),rng.randf_range(.45,.8)*(.5+.6*k),about(c,.07))
	for i in many(6.*k*(1.2-.6*easy)):
		var a:=way.rotated(rng.randf_range(-1.5,1.5))
		emit(2,Vector3(at.x,h+.06,at.y),Vector3(a.x,0,a.y)*rng.randf_range(1.,3.2)*(.4+k)+Vector3.UP*rng.randf_range(.8,1.8),.36,rng.randf_range(.04,.085),about(s.clod if rng.randf()<.6 else s.clod2))

# A tank has fired: the air before the barrel and the ground under the tracks.
func fired(t,p:Vector3,d:Vector3):
	if t.turret_type=="vulcan":
		burst(t.get_instance_id(),p,d)
		return
	blow(t.turret_type,p,d)
	fume(t.turret_type,p,d)
	kick(t.turret_type,Vector2(t.position.x,t.position.z),flat(d).normalized(),t.length_z,t.width)

# A machine gun is light: its first bullets stir nothing. A long burst raises a little dust under the barrel and blows it on
# ahead, never in rings; over water small ripples run before it.
const WARM=.5              # seconds of fire before anything shows
var bursts={}              # tank -> [began, last shot]
func burst(id:int,p:Vector3,d:Vector3):
	var q=bursts.get(id)
	if q==null or move.time-q[1]>.35:
		if bursts.size()>64: bursts.clear()
		bursts[id]=[move.time,move.time]
		return
	q[1]=move.time
	var long:float=move.time-q[0]
	if long<WARM: return
	var way:=flat(d).normalized()
	var at:=flat(p)+way*rng.randf_range(.3,1.5)
	if seen.is_valid() and not seen.call(at): return
	var h:=level(Vector3(at.x,0,at.y))
	if p.y-h>2.6 or p.y-h<-.5: return
	var hard:=smoothstep(WARM,2.2,long)
	if over_water(Vector3(at.x,h,at.y)):
		if rng.randf()<.7+.3*hard: ripple(Vector3(at.x,h,at.y),way,.6+.4*hard)
		return
	var s:Dictionary=move.soil(at)
	for i in many((.8+1.5*hard)*(.35+.65*s.loose)): haze(Vector3(at.x,h,at.y),way,s,.60+.50*hard)
# A low wisp of dust that is driven ahead.
func haze(p:Vector3,way:Vector2,s:Dictionary,k:float):
	var a:=way.rotated(rng.randf_range(-.30,.30))*rng.randf_range(1.5,3.2)*k
	emit(0,p+Vector3(0,.12,0),Vector3(a.x,rng.randf_range(.06,.20),a.y),rng.randf_range(.55,1.)*(.7+.4*k),rng.randf_range(.42,.80)*(.6+.5*k),about((s.dust as Color).lerp(Color(.90,.86,.74),.16),.06))
# Short curved ripples that the wind of the shot drives over the water.
func ripple(p:Vector3,way:Vector2,k:float):
	# a gust ruffles the water: torn pale patches run ahead of it, never a circle
	for i in 2:
		var a:=way.rotated(rng.randf_range(-.4,.4))
		var q:=p+Vector3(a.x,0,a.y)*rng.randf_range(-.2,.9)*k
		emit(11,Vector3(q.x,LandMap.WATER+.03,q.z),Vector3(a.x,0,a.y)*rng.randf_range(.9,1.8)*k,rng.randf_range(.5,.9),rng.randf_range(.55,1.0)*k,Color(.66,.83,.83))

# The heavy guns push the machine back: a breath of dust from under the stern.
func kick(gun:String,at:Vector2,dir:Vector2,length:float,arm:float):
	var k:float=LOUD.get(gun,.3)
	if k<.5 or seen.is_valid() and not seen.call(at): return
	var s:Dictionary=move.soil(at)
	for side:float in [-1.,1.]:
		var p:=at-dir*length*.8+Vector2(-dir.y,dir.x)*arm*side
		var h:=map.height_at(p)
		if h<LandMap.WATER: continue
		for i in many(2.6*k*(.35+.65*s.loose)):
			emit(0,Vector3(p.x,h+.12,p.y),Vector3(-dir.x*rng.randf_range(.5,1.5),rng.randf_range(.15,.4),-dir.y*rng.randf_range(.5,1.5)),rng.randf_range(.5,.9),rng.randf_range(.4,.7)*(.6+.5*k),about(s.dust,.07))

# ---------- what burns ----------
# A tongue of flame about `size` metres high.
func flame(p:Vector3,size:float):
	emit(12,p+Vector3(rng.randf_range(-.28,.28),rng.randf_range(-.05,.12),rng.randf_range(-.28,.28))*size,Vector3(0,rng.randf_range(.25,.75)*size,0),rng.randf_range(.45,.85),size*rng.randf_range(.75,1.35),Color.WHITE)
# A column of smoke, a ball at a time. black 0..1, lit: the fire under it 0..1.
func plume(p:Vector3,size:float,black:float,tall:float,lit:=0.,wait:=0.):
	var g:=lerpf(.20,.028,black)
	emit(13,p+Vector3(rng.randf_range(-.16,.16),0,rng.randf_range(-.16,.16))*size,Vector3(rng.randf_range(-.25,.25),tall*rng.randf_range(.92,1.08),rng.randf_range(-.25,.25)),rng.randf_range(2.7,3.4),size*rng.randf_range(.85,1.25),Color(g*1.05,g,g*.96,lerpf(.40,.92,black)),wait,Vector2.RIGHT*(1.+lit))
func ember(p:Vector3,size:float): emit(7,p,Vector3(rng.randf_range(-.9,.9),rng.randf_range(2.2,4.2),rng.randf_range(-.9,.9)),rng.randf_range(.5,.9),.05*size,Color(1.,.45,.10))

# ---------- what was hit ----------
func hit(gun:String,p:Vector3,d:Vector3,what:String,tint:=Color(1.,.72,.30)):
	var at:=flat(p)
	if seen.is_valid() and not seen.call(at): return
	var k:float=POWER.get(gun,.3)
	if gun=="hammer" and what=="land": k*=.45      # the pellets have dug already
	match what:
		"armour": armour(k,p,d,tint)
		"wall": wall(k,p,d)
		"wood": wood(k,p,d)
		_:
			if over_water(p): water(k,Vector3(p.x,LandMap.WATER,p.z),d)
			elif p.y>map.height_at(at)+1.1: wall(k,p,d,true)
			else: ground(k,Vector3(p.x,map.height_at(at),p.z),d)

# Hot metal: it leaps back and up from the plate, long thin sparks; a wisp of dark smoke stays.
func armour(k:float,p:Vector3,d:Vector3,tint:Color):
	var back:=(-d+Vector3.UP*.55).normalized()
	var side:=back.cross(Vector3.UP).normalized()
	for i in many(6.+18.*k):
		var v:=(back+side*rng.randf_range(-1.05,1.05)+Vector3.UP*rng.randf_range(-.35,.7)).normalized()
		emit(7,p,v*rng.randf_range(2.6,6.6)*(.62+.55*k),rng.randf_range(.20,.46)*(.75+.4*k),rng.randf_range(.05,.095)*(.8+.5*k),Color(1.,.62,.20).lerp(tint,.3))
	if k>.3: smoke(many(1.5+4.*k),p+back*.15,.15+.45*k,.8+1.1*k,.5+1.0*k,.7+.7*k,Color(.070,.052,.036,.72),.10+.22*k)
	else: smoke(many(.4+2.*k),p+back*.1,.06,.5,.28,.5,Color(.10,.095,.09,.5),.17)      # after the flash, not over it

# Lumps go up in a crown that leans along the shot, the dust stands over the place and settles.
func ground(k:float,p:Vector3,d:Vector3):
	var s:Dictionary=move.soil(flat(p))
	var way:=flat(d).normalized()
	var lean:=Vector3(way.x,0,way.y)
	var easy:float=s.loose
	# a wave along the ground, as wide as the gun is strong; on turf it is the earth itself and thin
	var low:=about((s.dust as Color).lerp(s.get("earth2",s.clod2),.62*(1.-easy)),.05)
	low.a=0.
	emit(8,p+Vector3.UP*.16,lean*.3,(.55+.5*k)*(.8+.3*easy),(1.4+6.*k)*(.62+.38*easy),low,.05,Vector2.RIGHT.rotated(rng.randf()*TAU))
	if under and k>.45: under.cloud(p,1.0+1.7*k,1.2+1.6*k,1.1+.9*k,.34*k)
	# the dust is torn up at the rim at once and stands over the place when the fire is out
	for i in many((2.+7.*k)*(.5+.5*easy)):
		var a:=Vector2.RIGHT.rotated(rng.randf()*TAU)
		var late:=rng.randf()
		var c:=about((s.dust as Color).lerp(s.clod2,.42*(1.-easy)+.18*(1.-late)),.1)
		var from:=.25+.55*k*(1.-late)
		emit(0,p+Vector3(a.x*from,.12+.25*late,a.y*from),Vector3(a.x,0,a.y)*rng.randf_range(.3,1.)*(.4+.6*k)+lean*.25+Vector3.UP*rng.randf_range(.35,1.35)*(.35+.8*k)*(.5+late),rng.randf_range(.8,1.5)*(.6+.55*k),rng.randf_range(.42,.85)*(.45+.75*k),c,late*late*(.12+.42*k))
	smoke(many(1.+3.5*k),p+Vector3.UP*.5,.2+.5*k,.7+1.2*k,.5+.9*k,.8+.8*k,Color(.085,.070,.052,.55),.16+.2*k)
	for i in many(7.+20.*k):
		var a:=Vector2.RIGHT.rotated(rng.randf()*TAU)
		var up:=rng.randf_range(2.4,5.2)*(.5+.75*k)
		var big:=rng.randf()
		var v:=Vector3(a.x,0,a.y)*rng.randf_range(.7,2.7)*(.5+.7*k)*(1.3-.6*big)+lean*rng.randf_range(0.,1.6)*(.4+k)+Vector3.UP*up*(1.15-.35*big)
		emit(2,p+Vector3(a.x,.3,a.y)*.25,v,v.y/4.9+.08,lerpf(.08,.25,big*big)*(.65+.65*k),about(s.get("earth",s.clod) if rng.randf()<.55 else s.get("earth2",s.clod2),.2))
	if s.has("tuft"):
		for i in many(2.+7.*k):
			var a:=Vector2.RIGHT.rotated(rng.randf()*TAU)
			var up:=rng.randf_range(2.2,4.4)*(.5+.75*k)
			emit(2,p+Vector3(a.x,.4,a.y)*.3,Vector3(a.x,0,a.y)*rng.randf_range(.8,2.6)*(.5+.7*k)+lean*rng.randf_range(0.,1.2)+Vector3.UP*up,up/4.9+.08,rng.randf_range(.13,.24)*(.7+.55*k),aloft(about(s.tuft,.18)))

# A jet with strands in it, spray of every size, its top torn to mist; what falls back leaves small circles, foam stays.
func water(k:float,p:Vector3,d:Vector3):
	var way:=flat(d).normalized()*.5
	var tall:=.95+2.55*k
	var white:=Color(.60,.76,.77)
	emit(10,p+Vector3.DOWN*.05,Vector3.ZERO,.62+.42*k,tall,white)
	if k>.3: for i in 3: emit(10,p+Vector3((i-1)*.42*k+rng.randf_range(-.12,.12),-.05,rng.randf_range(0.,.35)*k),Vector3.ZERO,.5+.4*k,tall*rng.randf_range(.38,.66),white,.02+.03*i)
	for i in many(8.+24.*k):          # thrown up with it
		var a:=Vector2.RIGHT.rotated(rng.randf()*TAU)*rng.randf_range(.1,.95)
		var up:=rng.randf_range(2.4,6.4)*(.45+.66*k)
		var big:=rng.randf()
		drop(p+Vector3(a.x*.25,.05,a.y*.25),Vector3(a.x*(.5+k)+way.x,up,a.y*(.5+k)+way.y),lerpf(.07,.34,big*big)*(.65+.6*k),rng.randf()*.08,.35)
	for i in many(8.+22.*k):          # the crown
		var a:=Vector2.RIGHT.rotated(rng.randf()*TAU)
		var up:=rng.randf_range(1.2,3.1)*(.45+.6*k)
		var big:=rng.randf()
		drop(p+Vector3(a.x*.35,.04,a.y*.35),Vector3(a.x,0,a.y)*rng.randf_range(1.2,3.2)*(.4+.75*k)+Vector3.UP*up,lerpf(.06,.27,big*big)*(.6+.65*k),rng.randf()*.05,.5)
	# the top comes off as mist and the wind has it
	for i in many(2.+8.*k):
		emit(9,p+Vector3(rng.randf_range(-.5,.5)*k,tall*rng.randf_range(.25,.85),rng.randf_range(-.3,.3)*k),Vector3(way.x,rng.randf_range(-.5,.3),way.y),rng.randf_range(.7,1.2)*(.7+.4*k),rng.randf_range(.55,.95)*(.4+.8*k),Color(.80,.90,.91,.24),.10+.16*k+.025*i)
	for i in 1+many(2.2*k): emit(4,p+Vector3.UP*.03,Vector3(.35,0,.05),1.2+.8*k+.3*i,(.7+1.9*k)*(1.+.42*i)*rng.randf_range(.9,1.1),aloft(Color(.70,.85,.85)),.05+.19*i)
	emit(11,p+Vector3.UP*.035,Vector3(.8,0,.12),2.1+1.1*k,.9+1.7*k,Color(.80,.92,.92),.0)
# A drop that comes down leaves a circle, `mark` of them do.
func drop(p:Vector3,v:Vector3,size:float,wait:float,mark:float):
	var long:=v.y/4.9
	emit(1,p,v,long,size,Color(.40,.56,.57).lerp(Color(.88,.95,.94),rng.randf()),wait)
	if size>.07 and rng.randf()<mark: emit(4,Vector3(p.x+v.x*long,LandMap.WATER+.03,p.z+v.z*long),Vector3(.2,0,.03),.6+rng.randf()*.4,rng.randf_range(.22,.5)*(.6+size*3.),Color(.62,.78,.78),wait+long*.96)

# Chips of the wall and its dust, thrown off the side the shot came from. stone: a cliff, in the colours of the ground.
func wall(k:float,p:Vector3,d:Vector3,stone:=false):
	var out:=(-Vector3(d.x,0,d.z)).normalized()
	var side:=Vector3(-out.z,0,out.x)
	var light:=Color(.60,.55,.45)
	var coat:=Color(.60,.55,.45)
	var dark:=Color(.13,.14,.16)
	var haze:=Color(.47,.44,.40)
	if stone:
		light=Shapes.ink("rock",Shapes.ROCK).srgb_to_linear()
		dark=Shapes.ink("rock_dark",Color("534d55")).srgb_to_linear()
		haze=light.lerp(Color(.7,.68,.64),.4)
	var house=house_at.call(p) if not stone and house_at.is_valid() else null
	if house and paint_of.is_valid(): coat=paint_of.call(house)
	for i in many(3.+6.*k): emit(0,p+out*.2+side*rng.randf_range(-.4,.4)*(.4+k),out*rng.randf_range(.3,1.3)+side*rng.randf_range(-.9,.9)*(.4+.7*k)+Vector3.UP*rng.randf_range(-.5,.7),rng.randf_range(.7,1.4)*(.6+.5*k),rng.randf_range(.35,.68)*(.45+.75*k),aloft(about(haze.lerp(dark,.25*rng.randf()),.1)),(.35+.65*rng.randf())*(.16+.36*k))
	for i in many(6.+18.*k):
		var up:=rng.randf_range(-.2,3.)*(.5+.6*k)
		var big:=rng.randf()
		emit(2,p+out*.1,out*rng.randf_range(1.2,3.8)*(.5+.6*k)+side*rng.randf_range(-1.7,1.7)*(.5+.6*k)+Vector3.UP*up,rng.randf_range(.5,.95),lerpf(.07,.22,big*big)*(.65+.6*k),about([light,light,dark,dark,coat][rng.randi()%5],.18))
	if stone: return
	smoke(many(1.+4.*k),p+out*.25,.15+.45*k,1.+1.4*k,.45+.95*k,.8+.8*k,Color(.060,.050,.042,.66),.12+.24*k)
	if house: scar(house,p,out,k)
	for i in many(2.+7.*k):
		var v:=(out+side*rng.randf_range(-1.,1.)+Vector3.UP*rng.randf_range(-.2,.8)).normalized()
		emit(7,p+out*.05,v*rng.randf_range(2.2,5.2)*(.6+.5*k),rng.randf_range(.18,.38),rng.randf_range(.04,.07)*(.8+.5*k),Color(1.,.74,.34))

func wood(k:float,p:Vector3,d:Vector3):
	var out:=(-Vector3(d.x,0,d.z)).normalized()
	var side:=Vector3(-out.z,0,out.x)
	for i in many(4.+10.*k):
		var up:=rng.randf_range(.6,2.6)
		emit(2,p,out*rng.randf_range(.6,2.8)+side*rng.randf_range(-1.6,1.6)+Vector3.UP*up,.6,rng.randf_range(.05,.11)*(.8+.5*k),about(Color(.36,.21,.10) if rng.randf()<.6 else Color(.62,.44,.24),.15))
	for i in many(1.+2.*k): emit(0,p,out*.5+Vector3.UP*.3,.7,.45+.3*k,aloft(Color(.50,.40,.28)))

# ---------- what stays on a wall ----------
# Soot and a chip where a shell struck, vfx/scar.gdshader: a few boxes in turn, the oldest goes first. They leave with the house.
const SCARS=32
const SCAR_LIFE=75.
const NOWHERE=Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),Vector3(0,-60,0))
# Boxes 0..31 are walls, then burnt places of wrecks and houses, then the ground a stream has gone over.
const WRECKS=[32,40]       # from, how many
const STREAMS=[72,56]
const BOXES=128
var marks:MultiMesh
var ink:ShaderMaterial
var owners=[]              # of a wall: the house, or null
var turn_of={}             # range -> the next box in it
var last_scar:=0
var sweep:=0.
# A mark on the ground. how: -1 burnt, -2 the square of a house (turned by yaw), -3 rime.
func burnt(p:Vector3,wide:float,life:float,how:=-1.,yaw:=INF,range_=WRECKS):
	if marks==null: open_marks()
	var i:int=range_[0]+turn_of.get(range_,0)%int(range_[1])
	turn_of[range_]=turn_of.get(range_,0)+1
	put_mark(i,p,wide,life,how,yaw)
	return i
func put_mark(i:int,p:Vector3,wide:float,life:float,how:float,yaw:=INF):
	marks.set_instance_transform(i,Transform3D(Basis(Vector3.UP,rng.randf()*TAU if yaw==INF else yaw)*Basis.from_scale(Vector3(wide,2.2,wide)),p))
	marks.set_instance_custom_data(i,Color(move.time,life,rng.randf(),how))
# A stream of fire or of cold goes over the ground: one mark a step, a fresh one near by is enough.
var licked=[]              # [place, when]
func lick(p:Vector3,cold:bool):
	if seen.is_valid() and not seen.call(flat(p)) or over_water(p): return
	for q in licked: if q[0].distance_squared_to(p)<.7: return
	if licked.size()>24: licked.pop_front()
	licked.append([p,move.time])
	p.y=map.height_at(flat(p))
	burnt(p,rng.randf_range(1.9,2.8),16. if cold else 26.,-3. if cold else -1.,INF,STREAMS)
func scar(house,p:Vector3,out:Vector3,k:float,only_soot:=false):
	if k<.2 and rng.randf()<.7: return          # one bullet in three
	if marks==null: open_marks()
	var i:=last_scar%SCARS
	last_scar+=1
	owners[i]=house
	var wide:=(.7+2.3*k)*rng.randf_range(.85,1.15)
	var side:=out.cross(Vector3.UP).normalized()
	marks.set_instance_transform(i,Transform3D(Basis(side*wide,out*2.4,side.cross(out)*wide),p-out*.75+Vector3.UP*wide*.12))
	marks.set_instance_custom_data(i,Color(move.time,SCAR_LIFE*(1. if k>.2 else .35),rng.randf(),k if not only_soot else k+10.))      # over 10: no chip
func open_marks():
	marks=MultiMesh.new()
	marks.transform_format=MultiMesh.TRANSFORM_3D
	marks.use_custom_data=true
	marks.mesh=BoxMesh.new()
	marks.instance_count=BOXES
	for i in BOXES: marks.set_instance_transform(i,NOWHERE)
	marks.custom_aabb=pool.custom_aabb
	owners.resize(SCARS)
	ink=ShaderMaterial.new()
	ink.shader=preload("res://vfx/scar.gdshader")
	ink.render_priority=-8          # under every flash and smoke
	var node=MultiMeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh=marks
	node.material_override=ink
	home.add_child(node)
	nodes.append(node)
func tidy():
	ink.set_shader_parameter("clock",move.time)
	if move.time<sweep: return
	sweep=move.time+.25
	while licked and move.time-licked[0][1]>3.: licked.pop_front()
	for i in SCARS:
		if owners[i]==null or owners[i].alive: continue
		owners[i]=null
		marks.set_instance_transform(i,NOWHERE)
