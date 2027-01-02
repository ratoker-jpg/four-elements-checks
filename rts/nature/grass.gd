extends RefCounted
# Live grass over the painted one (brief 106): families of tufts, tall in the middle and low at the rim, thick at stones, trees and water,
# thin in the open; flowers in families. Only to be seen: nothing hides in it or is stopped by it, the plates of a base push it aside
# like every other plant (rts/undergrowth.gd). It draws lots of its own.
const Sheaf=preload("res://rts/flora/sheaf.gd")
const KINDS=["low","mid","tall","dry","daisy","gold","leafy","reed","sedge","thorn","sprout"]
const SHAPES=2
const PART=36.          # metres of land in one batch
static var made={}
static var land="green"
# What each country has in place of a kind, "" nothing; thick: share of the families of the green one.
const WILD={
	"green":{"thick":1.,"foot":"3d5a1c","tip":"a6c247","dry_foot":"6b5f2a","dry_tip":"c2ac58"},
	"snow":{"thick":.22,"foot":"4e4735","tip":"a59a7c","dry_foot":"564c38","dry_tip":"b3a686","daisy":"dry","gold":"dry","leafy":"low","tall":"sedge","mid":"dry","reed":"sedge"},
	"sand":{"thick":.30,"foot":"6d5a30","tip":"b9a35c","dry_foot":"7a6236","dry_tip":"d6bd7c","daisy":"thorn","gold":"thorn","leafy":"thorn","tall":"dry","reed":"sedge"},
	"ash":{"thick":.24,"foot":"2c2624","tip":"6b5d54","dry_foot":"332b28","dry_tip":"8a786a","daisy":"sprout","gold":"low","leafy":"sprout","tall":"dry","reed":"sedge"}}
static func kind_of(kind:String)->String: return WILD[land].get(kind,kind)
static func hue(title:String)->Color: return Color(WILD[land][title])
var stage
var map
var lot=RandomNumberGenerator.new()
var parts={}            # part of the land -> kind -> [transforms, tints]
var count=0

static func ink(a:String,b:String,t:float)->Color: return Color(a).lerp(Color(b),t)
# A leaf of three pieces that bends over: root dark, tip light. The light sees the lawn, not the leaf, so no blade flickers.
static func blade(s:Sheaf,root:Vector3,yaw:float,tall:float,wide:float,lean:float,foot:Color,tip:Color,till:int,both:=true):
	var v=Vector3(cos(yaw),0,sin(yaw))
	var side=Vector3(-v.z,0,v.x)*wide*.5
	var n=(Vector3.UP*1.4+v*.55).normalized()
	var at=[root,root+v*tall*lean*.34+Vector3.UP*tall*.62,root+v*tall*lean+Vector3.UP*tall*(1.-.42*lean)]
	var ids=[]
	for i in 2:
		var c=foot.lerp(tip,[0.,.52][i])
		for k in [-1.,1.]: ids.append(s.dot(at[i]+side*k*[.8,1.][i],n,c,Vector2(at[i].x*.6+k*.03,at[i].y*.6)+Vector2(.3,.2),Vector2(0,[0.,.4][i])))
	ids.append(s.dot(at[2],n,tip,Vector2(at[2].x*.6,at[2].y*.6)+Vector2(.3,.2),Vector2(0,1.)))
	for out in ([v+Vector3.UP*.4,-v-Vector3.UP*.4] if both else [Vector3.UP+v*.3]):
		for f in [[0,1,2],[1,3,2],[2,3,4]]: s.face(ids[f[0]],ids[f[1]],ids[f[2]],out,till)

static func model(kind:String,k:int)->ArrayMesh:
	kind=kind_of(kind)
	var key=land+kind+str(k)
	if made.has(key): return made[key]
	var rng=RandomNumberGenerator.new()
	rng.seed=10600+hash(kind)%977+k*31
	var s=Sheaf.new()
	var book={"low":[14,.20,.35,.062,.78],"mid":[17,.36,.60,.064,.56],"tall":[14,.58,.94,.056,.42],"dry":[13,.38,.68,.050,.50],"daisy":[7,.14,.24,.045,.8],"gold":[7,.14,.26,.045,.8],"leafy":[0,0,0,0,0],"reed":[15,.66,1.18,.070,.40],"sedge":[14,.60,1.10,.062,.46],"thorn":[0,0,0,0,0],"sprout":[0,0,0,0,0]}[kind]
	var foot=hue("foot") if not kind in ["dry","sedge"] else hue("dry_foot")
	var tip=hue("tip") if not kind in ["dry","sedge"] else hue("dry_tip")
	for i in book[0]:
		var far=sqrt((i+.5)/book[0])
		var a=i*2.39996+rng.randf_range(-.3,.3)
		var tall=lerpf(book[2],book[1],far)*rng.randf_range(.8,1.15)
		var t=rng.randf_range(-.10,.10)
		blade(s,Vector3(cos(a),0,sin(a))*far*(.05+.30*book[1]),a+rng.randf_range(-.5,.5),tall,book[3]*rng.randf_range(.8,1.2),book[4]*rng.randf_range(.45,1.1)*(.35+.65*far),Shapes.shade(foot,1.+t),Shapes.shade(tip,1.+t),2 if i%3==0 else (1 if i%2==0 else 0),kind in ["mid","tall","dry","reed","sedge"])
	match kind:
		"tall","dry","reed","sedge":        # ears
			for i in 4:
				var a=i*1.7+k
				var h=book[2]*rng.randf_range(.92,1.12)
				var top=Vector3(cos(a)*h*.18,h,sin(a)*h*.18)
				var ear=Shapes.shade(hue("dry_tip"),1.1) if kind in ["dry","sedge"] or land!="green" else Color("b9bd63")
				blade(s,Vector3(cos(a),0,sin(a))*.03,a,h*1.02,.022,.18,foot,ear,1)
				blade(s,top-Vector3.UP*.10,a,.17,.055,.35,Shapes.shade(ear,.82),Shapes.shade(ear,1.1),1)
		"daisy","gold":
			var petal=Color("f6f1e2") if kind=="daisy" else Color("f2c53d")
			var heart=Color("e8ac2e") if kind=="daisy" else Color("b8741d")
			for i in 5:
				var a=i*2.4+k
				var r=rng.randf_range(.05,.24)
				var h=rng.randf_range(.26,.42)
				var c=Vector3(cos(a)*r,h,sin(a)*r)
				blade(s,Vector3(cos(a)*r*.6,0,sin(a)*r*.6),a,h,.018,.25,foot,Color("7f9a3a"),0)
				var tilt=Vector3(cos(a)*.35,1.,sin(a)*.35).normalized()
				var x=tilt.cross(Vector3.FORWARD).normalized()
				var z=x.cross(tilt)
				var size=rng.randf_range(.080,.108)*(1. if kind=="daisy" else .85)
				var petals=7 if kind=="daisy" else 5
				for j in petals:
					var b=j*TAU/petals+a
					var d=x*cos(b)+z*sin(b)
					var w=x*cos(b+PI/2)+z*sin(b+PI/2)
					var shade=rng.randf_range(.90,1.04)
					s.flat(c+d*size*.22-w*size*.12,c+d*size+w*size*.20,c+d*size*.92-w*size*.24,tilt,Shapes.shade(petal,shade*.80),Shapes.shade(petal,shade),Shapes.shade(petal,shade),1)
					s.flat(c+d*size*.22-w*size*.12,c+d*size*.22+w*size*.14,c+d*size+w*size*.20,tilt,Shapes.shade(petal,shade*.80),Shapes.shade(petal,shade*.80),Shapes.shade(petal,shade),1)
				for j in 5:
					var b=j*TAU/5
					s.flat(c+tilt*size*.22,c+(x*cos(b)+z*sin(b))*size*.32+tilt*size*.06,c+(x*cos(b+TAU/5)+z*sin(b+TAU/5))*size*.32+tilt*size*.06,tilt,Shapes.shade(heart,1.12),Shapes.shade(heart,.85),Shapes.shade(heart,.85),1)
		"thorn":             # a dry bush no higher than a boot: crooked twigs, thorns, no leaf
			var bark=Color("7d6444").lerp(Color("a48a60"),.3*k)
			for i in 9:
				var a=i*2.39996+k
				var v=Vector3(cos(a),0,sin(a))
				var from=v*.02
				var knee=v*rng.randf_range(.10,.20)+Vector3.UP*rng.randf_range(.10,.22)
				var end=knee+v.rotated(Vector3.UP,rng.randf_range(-.8,.8))*rng.randf_range(.12,.24)+Vector3.UP*rng.randf_range(.04,.16)
				for q in [[from,knee,.030],[knee,end,.018]]:
					var side=(q[1]-q[0]).cross(Vector3.UP).normalized()*q[2]
					s.flat(q[0]-side,q[0]+side,q[1],Vector3.UP,Shapes.shade(bark,.7),Shapes.shade(bark,.8),Shapes.shade(bark,1.15),2)
					s.flat(q[0]-Vector3.UP*q[2],q[0]+Vector3.UP*q[2],q[1],v.cross(Vector3.UP),Shapes.shade(bark,.6),Shapes.shade(bark,1.),Shapes.shade(bark,1.1),1)
				for j in 3:
					var at=from.lerp(knee,.4+.3*j) if j<2 else knee.lerp(end,.5)
					var out=Vector3(rng.randfn(),absf(rng.randfn()),rng.randfn()).normalized()*rng.randf_range(.05,.09)
					var side=out.cross(Vector3.UP).normalized()*.010
					s.flat(at-side,at+side,at+out,Vector3.UP,bark,bark,Shapes.shade(bark,1.35),0)
		"sprout":            # the first green after the fire: a few pairs of small leaves
			for i in 4:
				var a=i*2.4+k
				var c=Vector3(cos(a),0,sin(a))*(.04+.05*i)
				var high=rng.randf_range(.07,.16)
				for w in [0.,PI]:
					var v=Vector3(cos(a*2.+w),.55,sin(a*2.+w)).normalized()
					var side=Vector3(-v.z,0,v.x)*.045
					var from=c+Vector3.UP*high*.5
					var leaf=ink("6f9a35","a7cc4e",rng.randf())
					s.flat(from,from+v*.07+side,from+v*.17,Vector3.UP,Shapes.shade(leaf,.65),leaf,Shapes.shade(leaf,1.15),2)
					s.flat(from,from+v*.07-side,from+v*.17,Vector3.UP,Shapes.shade(leaf,.6),Shapes.shade(leaf,.9),Shapes.shade(leaf,1.08),2)
		"leafy":             # broad leaves close to the ground
			for i in 9:
				var a=i*2.39996+k
				var v=Vector3(cos(a),0,sin(a))
				var side=Vector3(-v.z,0,v.x)
				var long=rng.randf_range(.17,.30)*(1.-.04*i)
				var up=.05+.022*i
				var c=ink("55792c","7fa03b",rng.randf())
				var from=v*.02+Vector3.UP*.02
				var mid=v*long*.55+Vector3.UP*(up+.05)
				var tip2=v*long+Vector3.UP*up*.75
				var n1=(Vector3.UP+side*.35).normalized()
				for w in [-1.,1.]:
					var q=mid+side*w*long*.27+Vector3.UP*.022
					var one=(Vector3.UP+side*w*.30).normalized()
					var ids=[]
					for e in [[from,.60],[mid,.92],[q,1.10 if w<0. else .92],[tip2,1.12]]: ids.append(s.dot(e[0],one,Shapes.shade(c,e[1]),Vector2(e[0].x,e[0].z)*1.2+Vector2(.3,.2),Vector2(0,.1)))
					s.face(ids[0],ids[1],ids[2],Vector3.UP,2 if i<5 else 1)
					s.face(ids[1],ids[3],ids[2],Vector3.UP,2 if i<5 else 1)
	made[key]=s.mesh()
	return made[key]

# ---------- where it grows ----------
func grows(p:Vector2)->bool:
	if not map.inside(p,.6) or map.bridge_at(p,.8): return false
	var high=map.sample(map.hi,p)
	if absf(high)<.9 or map.sample(map.slope_f,p)>-.4: return false           # rims and ramps
	if map.three and absf(map.sample(map.peak,p))<.9: return false
	if map.sample(map.dirt_top if high>0. else map.dirt,p)<.22: return false
	if high<=0. and map.sample(map.wet,p)<1.15: return false
	return not map.solid[map.nearest(p)] in [3,4] and not map.near_ore(p,.2)
func put(kind:String,p:Vector2,size:float,warm:=0.):
	if not grows(p): return
	var cell=Vector2i(((p-map.org)/PART).floor())
	if not parts.has(cell): parts[cell]={}
	var key=[kind,lot.randi()%SHAPES]
	if not parts[cell].has(key): parts[cell][key]=[[],[]]
	var k=lot.randf_range(.90,1.10)
	parts[cell][key][0].append(Transform3D(Basis(Vector3.UP,lot.randf()*TAU).scaled(Vector3(size,size*lot.randf_range(.88,1.14),size)),Vector3(p.x,map.height_at(p)-.015,p.y)))
	parts[cell][key][1].append(Color(k*(1.+.10*warm),k*(1.+.02*warm),k*(1.-.10*warm)))
	count+=1
func away()->Vector2: return Vector2.from_angle(lot.randf()*TAU)
# A family: the tallest in the middle, low ones run out from it.
func family(p:Vector2,r:float,many:int,kinds:Array,warm:=0.):
	for i in many:
		var far=sqrt(lot.randf())
		put(kinds[mini(int(far*kinds.size()+lot.randf_range(-.25,.25)),kinds.size()-1)],p+away()*r*far,lerpf(1.12,.72,far)*lot.randf_range(.88,1.12),warm)
func lay(main)->Node3D:
	stage=main
	map=main.map
	lot.seed=int(map.rng.seed)*3+106
	land=stage.biome if WILD.has(stage.biome) else "green"
	var thick:float=WILD[land].thick
	var t=Time.get_ticks_msec()
	var wave=FastNoiseLite.new()
	wave.seed=int(map.rng.seed)+7
	wave.frequency=.035
	for q in map.stones:
		if q[1]<-.3: continue
		var p=Vector2(q[0],q[2])
		for i in int((4.+q[3]*9.)*lerpf(.35,1.,thick)):
			put(["mid","low","low","leafy","mid","tall"][lot.randi()%6],p+away()*q[3]*lot.randf_range(.92,1.30),lot.randf_range(.7,1.05))
	for q in map.trees:
		if lot.randf()<1.-.70*thick: continue
		var p=Vector2(q[0],q[1])+away()*lot.randf_range(1.2,2.8)
		if lot.randf()<.35: family(p,.55,4,["leafy","low"],-.4)
		else: family(p,.8,6,["tall","mid","low"],-.2)
	var span=Vector2(map.gx,map.gz)*LandMap.STEP
	var area=span.x*span.y
	for i in int(area/8.*thick):
		var p=map.org+Vector2(lot.randf(),lot.randf())*span
		var rich=wave.get_noise_2dv(p)
		var road=map.sample(map.dirt,p)
		var wet=map.sample(map.wet,p)
		if wet>1.2 and wet<2.8 and lot.randf()<.55: family(p,.6,4,["tall","mid","low"],-.1)
		elif road>.3 and road<1.5 and lot.randf()<.45: family(p,.55,4,["low","dry","low"],.5)
		elif rich>.05 and lot.randf()<.50:
			var warm=clampf(wave.get_noise_2dv(p*2.3+Vector2(90,40))*2.,-.6,1.)
			if lot.randf()<.13: family(p,1.7,15,["daisy","daisy","low","daisy"] if lot.randf()<.6 else ["gold","gold","low","gold"],warm)
			elif warm>.45: family(p,1.2,8,["dry","mid","low"],warm)
			else: family(p,1.3,12,["tall","mid","mid","low","low"] if lot.randf()<.4 else ["mid","mid","low","low"],warm)
		elif lot.randf()<.09: family(p,.5,4,["low","leafy"])
	var home=Node3D.new()
	home.name="nature_grass"
	for cell in parts:
		for key in parts[cell]:
			var mm=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_colors=true
			mm.mesh=model(key[0],key[1])
			var list=parts[cell][key]
			mm.instance_count=list[0].size()
			for i in list[0].size():
				mm.set_instance_transform(i,list[0][i])
				mm.set_instance_color(i,list[1][i])
			var n=MultiMeshInstance3D.new()
			n.multimesh=mm
			n.material_override=stage.leaf
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.set_meta("skin","leaf")
			home.add_child(n)
	print("nature: tufts ",count," batches ",home.get_child_count()," in ",Time.get_ticks_msec()-t," ms")
	return home
