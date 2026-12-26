extends "res://rts/tests/kit.gd"
# What it costs to let trees hide what is behind them (brief 65, step 1). Headless: auto/run.ps1 sight_price [map] [seconds]
# Real maps and real trees, eyes in the thickest woods, two camps, 170 frames a second. Nothing of the game is changed.
const FPS=170.
const WAYS=["now","grid1","grid2","wedge","wedge+still"]
class Tried extends Vision:
	var way="now"
	var blocked1=PackedByteArray()
	var blocked2=PackedByteArray()
	var spot={}
	func _count(n:int):
		if way in ["now","wedge+still"]:
			super._count(n)
			return
		var end=mini(_at+n,_work.size())
		while _at<end:
			var q=_work[_at]
			_at+=1
			var hid:PackedInt64Array
			match way:
				"grid1": hid=cast(q[1],q[2],q[3],1,blocked1)
				"grid2": hid=cast(q[1],q[2],q[3],2,blocked2)
				"wedge": hid=shade.dark(q[5],q[3],q[6])
			_stamp_shaded(sides[q[0]],q[1],q[2],q[3],_below[q[4]],hid)
	# Shadow casting over the squares, eight sectors, rows outwards; gives back what is hidden.
	const TURN=[[1,0,0,1],[0,1,1,0],[0,-1,1,0],[-1,0,0,1],[-1,0,0,-1],[0,-1,-1,0],[0,1,-1,0],[1,0,0,-1]]
	func cast(cx:int,cy:int,r:int,size:int,wall:PackedByteArray)->PackedInt64Array:
		var lit:=PackedInt64Array()
		lit.resize(Shade.SIDE)
		var ox:=cx/size
		var oy:=cy/size
		var gw:=w/size
		var gh:=h/size
		var reach:=r/size
		lit[Shade.R]|=1<<Shade.R
		for t in TURN:
			var stack=[[1,1.,0.]]
			while stack:
				var job=stack.pop_back()
				var start:float=job[1]
				var stop:float=job[2]
				for j in range(job[0],reach+1):
					var shut:=false
					var fresh:=start
					for i in range(-j,1):
						var left:=(i-.5)/(-j+.5)
						var right:=(i+.5)/(-j-.5)
						if start<right: continue
						if stop>left: break
						var x:int=i*t[0]+ -j*t[1]
						var y:int=i*t[2]+ -j*t[3]
						var gx:=ox+x
						var gy:=oy+y
						if gx<0 or gy<0 or gx>=gw or gy>=gh: continue
						if i*i+j*j<=reach*reach:
							if size==1: lit[y+Shade.R]|=1<<(x+Shade.R)
							else:
								var bx:=clampi(x*2+Shade.R,0,Shade.SIDE-2)
								var by:=clampi(y*2+Shade.R,0,Shade.SIDE-2)
								lit[by]|=3<<bx
								lit[by+1]|=3<<bx
						var stands_:=wall[gy*gw+gx]!=0
						if shut:
							if stands_: fresh=right
							else:
								shut=false
								start=fresh
						elif stands_ and j<reach:
							shut=true
							stack.append([j+1,start,left])
							fresh=right
					if shut: break
		for i in Shade.SIDE: lit[i]=~lit[i]
		return lit

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	map_name=args[0] if args.size()>0 and args[0]!="" else "four"
	var seconds=float(args[1]) if args.size()>1 and args[1]!="" else 2.
	await stage()
	var map=world.map
	var before=OS.get_static_memory_usage()
	var v=Tried.new(Vector2.ZERO,1,1,PackedFloat32Array([0.]))
	var plain=Vision.from_map(map)
	print("T memory of the sight as it is, KB ",(OS.get_static_memory_usage()-before)/1024)
	v=Tried.new(map.org,plain.w,plain.h,plain.heights)
	before=OS.get_static_memory_usage()
	var from=Time.get_ticks_usec()
	var shade=Shade.new()
	for q in map.trees: if int(q[5])<16: shade.add(Vector2(q[0],q[1]),map.ground(Vector2(q[0],q[1])))
	shade.prepare()
	print("T trees ",shade.at.size()," wedges made in ms ",(Time.get_ticks_usec()-from)/1000," memory KB ",(OS.get_static_memory_usage()-before)/1024)
	v.blocked1.resize(v.w*v.h)
	v.blocked2.resize((v.w/2)*(v.h/2))
	for p in shade.at:
		var a=p-map.org
		v.blocked1[int(a.y)*v.w+int(a.x)]=1
		v.blocked2[int(a.y/2.)*(v.w/2)+int(a.x/2.)]=1
	same(v,shade)
	# the thickest places of the map
	var crowd=range(shade.at.size())
	var many={}
	for i in crowd: many[i]=0
	for i in crowd: for j in crowd: if shade.at[i].distance_squared_to(shade.at[j])<400.: many[i]+=1
	crowd.sort_custom(func(a,b): return many[a]>many[b] or (many[a]==many[b] and a<b))
	print("T trees within 20 m of a trunk: most ",many[crowd[0]],", a quarter of the wood has more than ",many[crowd[crowd.size()/4]])
	for n in [40,80,150]:
		for night in [false,true]:
			var line=[]
			var base=0.
			for way in WAYS:
				var got=price(v,way,n,night,crowd,shade,seconds)
				if way=="now": base=got[0]
				line.append([way]+got)
				print("PRICE ",map_name," eyes ",n," ","night" if night else "day"," ",way,": frame ms ",snappedf(got[0],.001)," (",("%+.3f"%(got[0]-base)),") worst ",snappedf(got[1],.01)," 99% ",snappedf(got[2],.01)," update ms ",snappedf(got[3],.01)," lit ",got[4])
	print("END price")
	quit()

# Do the two ways of counting agree with plain geometry? A square is hidden when a trunk stands across the line to it.
func same(v,shade):
	var rng=RandomNumberGenerator.new()
	rng.seed=4
	var agree=[0,0,0]
	var total=0
	for k in 60:
		var p=shade.at[rng.randi()%shade.at.size()]+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(2.2,7.)
		var c=Vector2i((p-v.org).floor())
		if c.x<32 or c.y<32 or c.x>v.w-33 or c.y>v.h-33: continue
		var ways=[shade.dark(p,20.,-99.),v.cast(c.x,c.y,20,1,v.blocked1),v.cast(c.x,c.y,20,2,v.blocked2)]
		for y in range(-19,20): for x in range(-19,20):
			if x*x+y*y>361: continue
			var to=v.org+Vector2(c)+Vector2(x+.5,y+.5)
			var hid=false
			for i in shade.near(Vector2i((p/Shade.CELL).floor())):
				if shade.at[i].distance_squared_to(p)>450.: continue
				var q=Geometry2D.get_closest_point_to_segment(shade.at[i],p,to)
				if q.distance_to(shade.at[i])<shade.wide and to.distance_to(p)>shade.at[i].distance_to(p)+shade.behind:
					hid=true
					break
			total+=1
			for w in 3: agree[w]+=int((ways[w][y+Shade.R]>>(x+Shade.R)&1==1)==hid)
	print("T agrees with plain geometry, %% of squares: wedges %.1f, squares of 1 m %.1f, of 2 m %.1f"%[agree[0]*100./total,agree[1]*100./total,agree[2]*100./total])

func price(v,way:String,n:int,night:bool,crowd:Array,shade,seconds:float)->Array:
	v.way=way
	v.shade=null if way=="now" else shade
	v.set_count(2)
	v.forget()
	shade.turn()
	shade.put(0,false)
	shade.put(0,true)
	var rng=RandomNumberGenerator.new()
	rng.seed=65
	var half=Vector2(v.w,v.h)*.5-Vector2.ONE*6.
	var middle=v.org+Vector2(v.w,v.h)*.5
	var eyes=[]
	for i in n:
		var p=shade.at[crowd[rng.randi()%(crowd.size()/4)]]+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(2.2,6.)
		# seven of ten drive, the others stand
		eyes.append([p,Vector2.from_angle(rng.randf()*TAU)*(6. if i%10<7 else 0.),(28. if i%5==0 else 20.)*(.62 if night else 1.)])
	var spent=PackedInt64Array()
	var updates=0
	var serial=v.serial
	var feed=func():
		for side in 2:
			var list=PackedVector4Array()
			for i in range(side,n,2):
				var q=eyes[i]
				list.append(Vector4(q[0].x,q[0].y,q[2],world.map.ground(q[0])))
			v.set_sources(side,list)
	feed.call()
	v.refresh()
	for f in int(seconds*FPS)+34:
		var t=Time.get_ticks_usec()
		if v.serial!=serial:
			serial=v.serial
			updates+=1
			v.bytes(0,false)
			v.bytes(0,true)
		else: v.step(1./FPS)
		t=Time.get_ticks_usec()-t
		if f>=34: spent.append(t)
		for q in eyes:
			q[0]+=q[1]/FPS
			if absf(q[0].x-middle.x)>half.x or absf(q[0].y-middle.y)>half.y: q[1]=-q[1]
		if v.wants_eyes(1./FPS): feed.call()
	var lit=0
	for m in v.sides[0].visible:
		var x=m
		while x!=0:
			x&=x-1
			lit+=1
	var sum=0.
	for s in spent: sum+=s/1000.
	spent.sort()
	return [sum/spent.size(),spent[-1]/1000.,spent[int(spent.size()*.99)]/1000.,sum/maxf(1.,updates),lit]
