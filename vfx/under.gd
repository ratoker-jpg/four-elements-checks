extends RefCounted
# What flies, streams, shines or smokes answers on the ground under it: a shadow on the side of the sun, or a patch of light.
# Real shadows of particles are the dearest thing in a frame, so these are flat quads, one draw for all: laid once, then moved and
# put out by the GPU (vfx/under.gdshader). Nothing out of the picture, never more than FRAME new ones a frame.
# The lamps that shots carry already (vfx_profiles.json, "light") stay: they light the tanks, by day the ground hardly shows them.
const ROOM=512
const FRAME=40
const CHUNK=.20            # seconds of flight one quad covers, then the ground is asked again
const AGAIN=.10            # a stream is laid anew this often, each piece lives twice as long
const SMOKE_AGAIN=.60
const PUFF_REACH=.62        # a stream of fire or cold is seen so far of the reach of its gun
const WIND=Vector3(.85,0.,.30)      # of vfx/movement.gdshader
# shells: half length, half width, strength of the shadow. Balls shine instead
const SHELL={"smoky":[.42,.26,.58],"vulcan":[1.05,.13,.42]}
const BALL={"twins":[1.55,.95],"ricochet":[1.40,.95]}
const BULLETS=4            # one shadow for so many bullets of a Vulcan
const NOWHERE=Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),Vector3.ZERO)
var pool=MultiMesh.new()
var mat=ShaderMaterial.new()
var map:LandMap
var sun:DirectionalLight3D
var seen=Callable()
var time:=0.
var total:=0
var left:=FRAME
var flyers=[]              # {o: the shot, gun, speed, slot, until, d}
var volleys={}             # tank -> bullets since the last shadow
var columns={}             # smoke -> when it is laid again

func _init(scene):
	map=scene.map
	sun=scene.sun
	pool.transform_format=MultiMesh.TRANSFORM_3D
	pool.use_custom_data=true
	pool.use_colors=true
	pool.mesh=QuadMesh.new()
	pool.instance_count=ROOM
	pool.visible_instance_count=0
	pool.custom_aabb=AABB(Vector3(map.org.x-10.,-5.,map.org.y-10.),Vector3(map.cells.x*4.+20.,25.,map.cells.y*4.+20.))
	mat.shader=preload("res://vfx/under.gdshader")
	mat.render_priority=2      # over the tracks and the burnt ground, under everything that hangs in the air

func node()->MultiMeshInstance3D:
	var n:=MultiMeshInstance3D.new()
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.multimesh=pool
	n.material_override=mat
	return n

func lay(kind:int,p:Vector3,along:Vector3,wide:float,way:Vector3,life:float,c:Color,soft:=0.,wait:=0.)->int:
	if left<=0: return -1
	left-=1
	var i:=total%ROOM
	total+=1
	var side:=Vector3(-along.z,0,along.x).normalized()*wide
	pool.set_instance_transform(i,Transform3D(Basis(along,way,side),p))
	pool.set_instance_custom_data(i,Color(time+wait,life,kind+.5,soft))
	pool.set_instance_color(i,c)
	pool.visible_instance_count=mini(ROOM,total)
	return i

func ground(p:Vector3)->Vector3: return Vector3(p.x,maxf(map.height_at(Vector2(p.x,p.z)),LandMap.WATER),p.z)
# Where the shadow of a thing at p falls.
func cast(p:Vector3)->Vector3:
	var ray:=-sun.global_basis.z
	var h:=maxf(0.,p.y-ground(p).y)
	var k:=minf(h/maxf(-ray.y,.25),12.)
	return ground(p+Vector3(ray.x,0,ray.z)*k)

# ---------- shells and balls ----------
func follow(o:Dictionary,gun:String,tank,speed:float):
	if gun=="vulcan":
		var id:int=tank.get_instance_id()
		volleys[id]=volleys.get(id,-1)+1
		if volleys[id]%BULLETS: return
	if SHELL.has(gun) or BALL.has(gun): flyers.append({"o":o,"gun":gun,"speed":speed,"slot":-1,"serial":0,"until":0.,"d":Vector3.ZERO,"c":tint(tank)})
func tint(t)->Color:
	var v:Dictionary=Vfx.profile(t.turret_type,t.turret_mod).get("vars",{})
	return Color(v.get("color","#ffd080")).srgb_to_linear()
func wipe(f):
	if f.slot>=0 and total-f.serial<ROOM: pool.set_instance_transform(f.slot,NOWHERE)
	f.slot=-1
func step(now:float):
	time=now
	left=FRAME
	for i in range(flyers.size()-1,-1,-1):
		var f=flyers[i]
		var n=f.o.get("node")
		if f.o.get("left",1.) is float and f.o.left<=0. or not is_instance_valid(n) or n.is_queued_for_deletion():
			wipe(f)
			flyers.remove_at(i)
			continue
		var d:Vector3=f.o.d if f.o.has("d") else f.o.dir
		if now<f.until and d.dot(f.d)>.995: continue
		wipe(f)
		var p:Vector3=n.global_position
		f.until=now+CHUNK
		f.d=d
		if seen.is_valid() and not seen.call(Vector2(p.x,p.z)): continue
		var q:Vector3=p+d*float(f.speed)*CHUNK
		var h:=p.y-ground(p).y
		var weak:=1.-smoothstep(1.8,6.,h)
		if weak<=0.: continue
		var a:Vector3
		var b:Vector3
		if SHELL.has(f.gun):
			a=cast(p)
			b=cast(q)
			var s:Array=SHELL[f.gun]
			var soft:float=clampf(h/3.2,.15,1.)
			f.slot=lay(0,a,(b-a).normalized()*s[0]*(1.+.4*soft),s[1]*(1.+.7*soft),b-a,CHUNK,Color(.015,.02,.03,s[2]*weak),soft)
		else:
			a=ground(p)
			b=ground(q)
			var s:Array=BALL[f.gun]
			f.slot=lay(1,a,(b-a).normalized()*s[0]*1.25,s[0],b-a,CHUNK,Color(f.c,s[1]*weak))
		f.serial=total-1

# ---------- streams and beams ----------
# A strip on the ground from a to b in pieces: kind 2 fades by itself, 3 and 4 are laid again and again.
func strip(kind:int,a:Vector3,b:Vector3,n:int,from:float,wide0:float,wide1:float,life:float,c:Color,soft:float,power0:=1.,power1:=1.,shade:=false):
	for i in n+1:
		var x:=from+(1.-from)*i/float(n)
		var half:=(1.-from)/n
		var m:=a.lerp(b,x)
		var u:=cast(m) if shade else ground(m)
		if m.y-u.y>7.: continue
		var u0:=a.lerp(b,maxf(0.,x-half))
		var u1:=a.lerp(b,x+half)
		var g0:=cast(u0) if shade else ground(u0)
		var g1:=cast(u1) if shade else ground(u1)
		var along:=(g1-g0)*.5
		if absf(u.y-(g0.y+g1.y)*.5)>.25: along.y=0.      # on a ramp the middle lies between the ends; on a ledge it does not: flat then
		if along.length_squared()<.0004: continue
		lay(kind,u,along.normalized()*a.distance_to(b)*half,lerpf(wide0,wide1,x),Vector3.ZERO,life,Color(c,c.a*lerpf(power0,power1,x)),soft)

func stream(gun:String,mode:String,tank,mouth:Vector3,way:Vector3,to:Vector3):
	if seen.is_valid() and not seen.call(Vector2(mouth.x,mouth.z)): return
	var end:=mouth+way
	var life:=AGAIN*2.
	match gun:
		"flamethrower":      # it shines all along; the lamp at the muzzle lights its foot already. Smoke only where it is thick
			strip(4,mouth,end,2,.42,.9,1.95,life,Color(.030,.016,.010,.66),0.,.6,1.,true)
			strip(3,mouth,end,3,.18,.9,2.5,life,Color(1.,.36,.07,2.1),1.,.50,1.15)
		"freeze":
			strip(4,mouth,end,3,.10,.5,1.85,life,Color(.035,.095,.19,.66),0.,.6,1.,true)
			strip(3,mouth,end,2,.12,.9,2.2,life,Color(.10,.42,1.,1.5),.35,.9,1.2)
		"isida":
			var v:Dictionary=Vfx.profile(tank.turret_type,tank.turret_mod).get("vars",{})
			var c:=Color(v.get("hcolor" if mode=="heal" else "dcolor","#fffa81")).srgb_to_linear()
			strip(3,mouth,to,clampi(ceili(mouth.distance_to(to)/3.),2,5),.04,.62,.62,life,Color(c,1.05),.25)

# The gun is silent, its last cloud still flies.
func tail(gun:String,mouth:Vector3,way:Vector3):
	if not gun in ["flamethrower","freeze"] or seen.is_valid() and not seen.call(Vector2(mouth.x,mouth.z)): return
	strip(3,mouth+way*.45,mouth+way*1.1,2,.0,1.5,2.4,.55,Color(1.,.36,.07,1.3) if gun=="flamethrower" else Color(.10,.42,1.,1.),.8)

func ray(tank,a:Vector3,b:Vector3):
	if seen.is_valid() and not seen.call(Vector2(a.x,a.z)) and not seen.call(Vector2(b.x,b.z)): return
	strip(2,a,b,clampi(ceili(a.distance_to(b)/4.),2,7),.02,.75,.75,.85,Color(tint(tank),1.35),0.)

# ---------- smoke ----------
# The shadow of a standing column: its balls at three ages, where the wind has them by then.
func column(key:int,p:Vector3,tall:float,size:float,thick:float):
	if time<columns.get(key,0.): return
	columns[key]=time+SMOKE_AGAIN
	if columns.size()>400: columns.clear()
	if seen.is_valid() and not seen.call(Vector2(p.x,p.z)): return
	for age:float in [.10,.24,.42,.64]:
		var q:=p+Vector3.UP*tall*age*(1.45-.45*age)+WIND*3.*age*age*1.05
		var wide:=size*(.95+1.25*age)
		var ray_:=-sun.global_basis.z
		var on:=Vector3(ray_.x,0,ray_.z)
		on=on.normalized() if on.length()>.05 else Vector3.RIGHT
		lay(5,cast(q),on*wide*1.35,wide,WIND*.25,SMOKE_AGAIN*2.,Color(.02,.022,.028,.46*thick*(1.-.55*age)))
# The light of a fire on the ground before the wall it comes out of.
func hearth(key:int,p:Vector3,size:float,power:float):
	if time<columns.get(key,0.): return
	columns[key]=time+.4
	if seen.is_valid() and not seen.call(Vector2(p.x,p.z)): return
	lay(6,ground(p),Vector3.RIGHT*size,size,Vector3.ZERO,.8,Color(1.,.34,.06,2.2*power))
# A cloud that rises over a blast and is gone.
func cloud(p:Vector3,size:float,up:float,life:float,thick:float):
	if seen.is_valid() and not seen.call(Vector2(p.x,p.z)): return
	var a:=cast(p+Vector3.UP*up*.3)
	var b:=cast(p+Vector3.UP*up+WIND*life*.6)
	lay(5,a,Vector3.RIGHT*size*1.15,size,b-a,life,Color(.02,.022,.028,thick))
