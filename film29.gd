extends RefCounted
# Reproducible starting positions for six camera takes. All motion and fire use the simulation.
const CUT=[0,390,780,1260,1710,2220,2700]
const AT=[Vector2(-54,-24),Vector2(-54,8),Vector2(-54,36),Vector2(-17,5),Vector2.ZERO,Vector2(-54,-42)]
const SIZE=[22.,25.,21.,22.,24.,22.]
const YAW=[32.,-36.,49.,-42.,32.,68.]
var take=-1
var group=[]
var sim
var base

func add(team,p,hull,gun,dir):
	var t=Tank.new()
	sim.stage.add_child(t)
	var level=0 if hull=="wasp" else 3
	t.setup(hull,gun,["cyan","yellow"][team],level,3)
	t.max_hp=sim.hulls.hulls[hull].hp*sim.hulls.m_level_multipliers[str(level)].hp
	t.hp=t.max_hp
	var stats=sim.guns[t.vfx_weapon]
	t.weapon_range=stats.max_range*2.
	t.damage=stats.get("direct_damage",stats.get("damage_per_second"))[3]
	t.hit_handler=sim.combat.hit
	var wanted=p
	for j in 100:
		if sim.drive.clear(p,t.width+.1) and sim.drive.vacant(p): break
		p=wanted+Vector2.RIGHT.rotated(j*2.4)*sqrt(j+1)*.86
	sim.stage.stand(t,p,dir)
	sim.drive.register(t,[base+dir*6.])
	sim.slots.append({"t":t,"delay":0.})
	group.append(t)
	if take==5: print("rail position ",t.position)
	return t

func setup(n):
	take=n
	base=AT[n]
	for t in sim.drive.cars:
		sim.combat.remove(t)
		t.alive=false
		t.hide()
		sim.retired.append([t,sim.elapsed])
	sim.drive.cars.clear()
	sim.drive.rebuild()
	sim.slots.clear()
	group.clear()
	print("take ",take," hits ",sim.combat.hits," deaths ",sim.kills)
	if n==5:
		for x in [-2.,2.]:
			var a=add(0,base+Vector2(x,-11.),"mammoth","railgun",Vector2.DOWN)
			var b=add(1,base+Vector2(x,11.),"titan","railgun",Vector2.UP)
			sim.attack(a,b)
			sim.attack(b,a)
			sim.drive.cars[a].hold=true
			sim.drive.cars[b].hold=true
		var scout=add(1,base+Vector2(7,-15),"hornet","smoky",Vector2.LEFT)
		sim.stop(scout)
		return
	if n<2:
		for i in (9 if n==0 else 6):
			var dir=Vector2.DOWN if n==0 or i<3 else Vector2.UP
			var lane=(i%3-1)*3.8 if n==0 else -dir.y*1.1
			var row=(floori(i/3.)*5. if n==0 else i%3*5.)
			var p=base+Vector2(lane,0)-dir*(7+row)
			var t=add(0 if dir.y>0 else 1,p,"dictator" if n==0 else "hunter",["smoky","thunder","twins"][i%3],dir)
			sim.move_to(t,p+dir*64.)
		return
	for team in 2:
		var dir=Vector2.DOWN if team==0 else Vector2.UP
		for i in (9 if n==4 else 6):
			var p=base+Vector2((i%3-1)*(4.6 if n==4 else 3.8),0)-dir*(6.4+floori(i/3.)*4.4)
			var weapons=["twins","flamethrower","smoky","railgun","thunder","vulcan","isida","ricochet","freeze"]
			add(team,p,"wasp" if i==1 else Tank.HULLS[(i+n+2*team)%7],weapons[(i+team*2+n)%9],dir)

func frame(world):
	sim=world
	if sim.tick==CUT[-1]:
		print("end hits ",sim.combat.hits," up ",sim.combat.low," down ",sim.combat.high)
		sim.get_tree().quit()
		return
	if sim.tick in CUT: setup(CUT.find(sim.tick))
	var f=float(sim.tick-CUT[take])/(CUT[take+1]-CUT[take])
	var p=base
	if take==0:
		p.y=0.
		for u in group: p.y+=u.position.z/group.size()
	elif take==1: p.y+=lerpf(-2.,2.,f)
	sim.stage.view(Vector3(p.x,2. if take==5 else 0.,p.y),SIZE[take]-f*2.,-49.,YAW[take]+f*6.)

