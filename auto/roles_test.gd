extends SceneTree
# Shared arena for headless role checks and the off-screen film.
class World extends "res://main.gd":
	var sim
	var fight
	var hud
	var title
	var note
	var readout
	var plate
	var centre
	var shooter
	var target_unit
	var other
	var key
	var index=-1
	var tick_no=0
	var rocks=[]
	var base_cover
	func label_at(parent,pos,font_size,ink):
		var l=Label.new()
		parent.add_child(l)
		l.position=pos
		l.add_theme_font_size_override("font_size",font_size)
		l.add_theme_color_override("font_color",Color(ink))
		l.add_theme_constant_override("outline_size",5)
		l.add_theme_color_override("font_outline_color",Color("101915cf"))
		return l
	func _ready():
		setup()
		mode="fly"
		stage("res://map_duel.json")
		if DisplayServer.get_name()!="headless": effects=preload("res://vfx/movement.gd").new(self)
		sim=preload("res://auto/battle.gd").new()
		add_child(sim)
		sim.start(self,"parade")
		fight=sim.fight
		base_cover=sim.field.cover.duplicate()
		var best=-INF
		for x in range(-65,66,2):
			for z in range(-65,66,2):
				var p=Vector2(x,z)
				var room=sim.field.space(p)
				if room>best and map.height_at(p)<1. and map.height_at(p)>=0.:
					centre=Vector3(x,map.height_at(p),z)
					best=room
		print("SET ",centre," room ",best)
		tests()
	func unit(k,x,z,team=1,h="hunter"):
		var t=sim.make_tank(team,[h,k,3,3])
		t.max_hp=400.
		t.hp=t.max_hp
		var c=sim.enlist(t,team,Vector2(centre.x+x,centre.z+z),Vector2.RIGHT if team==0 else Vector2.LEFT)
		c.hold=false
		return c
	func stone(x,z,r):
		var n=MeshInstance3D.new()
		n.mesh=Shapes.stone(0)
		var mat=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		n.material_override=mat
		add_child(n)
		n.position=centre+Vector3(x,0,z)
		n.scale=Vector3.ONE*r
		rocks.append(n)
		var g=sim.field
		for i in range(-3,4):
			for j in range(-3,4):
				var ix=roundi((n.position.x-g.ox)*2)+i
				var iz=roundi((n.position.z-g.oz)*2)+j
				if absf(i)*.5<r and absf(j)*.5<r: g.cover[iz*g.gx+ix]=centre.y+r*1.35
	func scene(k,h="wasp",span=5.,enemy="smoky"):
		for c in fight.crews.duplicate():
			fight.remove(c)
			sim.fleet.remove(c.m)
			c.tank.queue_free()
		fight.shots.clear()
		for r in rocks: r.queue_free()
		rocks.clear()
		sim.field.cover=base_cover.duplicate()
		key=k
		var z=2. if k=="ricochet" else 0.
		shooter=unit(k,-span,z,0,h)
		target_unit=unit(enemy,span,z)
		target_unit.hold=true
		target_unit.m.pinned=k!="freeze"
		other=null
		if k=="ricochet":
			stone(0,2.,1.4)
			stone(0,-3.5,1.8)
		if k in ["railgun","shotgun","flamethrower"]:
			stone(-span+2.,-2.8,1.6)
		if k=="isida":
			other=unit("smoky",-span+4.4,z,0,"mammoth")
			other.hold=true
			other.tank.hp*=.4
		if h=="mammoth" and k=="thunder":
			other=unit("vulcan",-span-5.,3.,0,"wasp")
		for c in fight.crews:
			c.tank.max_hp*=15.
			c.tank.hp*=15.
			c.look=0.
			c.post=0.
	func tick(dt):
		fight.step(dt)
		sim.fleet.step(dt)
	var bad=0
	var passed=0
	func check(ok,label):
		if ok: passed+=1
		else: bad+=1
		print("PASS " if ok else "BAD ",label)
	func trial(seconds):
		var c=shooter
		var start=c.m.p
		var d=start.distance_to(target_unit.m.p)
		var prev=c.m.p-target_unit.m.p
		var angle=0.
		var back=false
		var away=false
		var empty=false
		var healing=0
		var behind=0
		var shots=0
		var moving=0
		var hits=0
		var pause=seconds
		var hidden=false
		var last_shells=c.tank.shells
		for i in int(seconds*60):
			var hp=c.tank.hp
			var cooldown=c.tank.cooldown
			var hp2=other.tank.hp if other else 0.
			tick(1./60.)
			if hp>c.tank.hp: hits+=1
			var v=c.m.p-target_unit.m.p
			if not away: angle+=prev.angle_to(v)
			prev=v
			if c.tank.empty_lock: empty=true
			if c.state in ["withdraw","reload"] and (key!="flamethrower" or empty or (target_unit.tank.heat>=fight.rules.burning and c.tank.reserve<=fight.rules.remnant+.03)):
				if key!="shotgun" or not last_shells: away=true
				if not c.clear: hidden=true
			if away and not c.pending and c.fighting==0. and c.state in ["attack","approach"] and c.dealt>0.: back=true
			if c.tank.cooldown>cooldown and c.tank.cooldown>0.:
				shots+=1
				if c.m.v.length()>.5: moving+=1
			if c.pause: pause=minf(pause,i/60.)
			if other and other.tank.hp>hp2:
				healing+=1
				if absf((c.m.p-other.m.p).angle_to(target_unit.m.p-other.m.p))>deg_to_rad(120.): behind+=1
			last_shells=c.tank.shells
		return {
			"away":away,"back":back,"degrees":absf(rad_to_deg(angle)),"hits":hits,
			"behind":behind/float(maxi(1,healing)),"gain":prev.length()-d,
			"shots":shots,"moving":moving,"pause":pause,"travel":start.distance_to(c.m.p),
			"hidden":hidden
		}
	func tests():
		scene("flamethrower","wasp",3.)
		var a=trial(26.)
		check(a.away and a.back and a.travel>1.,"Firebird "+str(a))
		scene("freeze","wasp",2.5,"twins")
		a=trial(9.)
		scene("freeze","wasp",2.5,"twins")
		shooter.hold=true
		var b=trial(9.)
		check(a.degrees>=120. and a.hits<b.hits,"Freeze "+str(a)+" static "+str(b.hits))
		scene("freeze","hunter",3.)
		target_unit.team=0
		target_unit.m.team=0
		target_unit.tank.heat=.9
		trial(1.6)
		var left=shooter.tank.reserve
		trial(.5)
		check(target_unit.tank.heat==0. and shooter.tank.reserve>left,"cool ally and stop")
		scene("isida","hunter",5.)
		a=trial(6.)
		check(a.behind>=.7,"Isida behind "+str(a.behind))
		other.tank.hp=other.tank.max_hp
		trial(6.)
		check(shooter.dealt>0.,"Isida attack")
		scene("railgun","hornet",7.)
		a=trial(12.)
		check(a.away and a.gain>0. and a.hidden and shooter.dealt>0.,"Railgun "+str(a))
		scene("thunder","hunter",2.)
		a=trial(3.)
		check(a.gain>1.,"Thunder "+str(a.gain))
		scene("shotgun","hunter",3.)
		a=trial(8.)
		check(a.away and a.shots>=3 and a.hidden,"Hammer "+str(a))
		scene("twins","wasp",5.)
		a=trial(6.)
		check(a.shots>=10 and a.moving>0 and not a.away,"Twins "+str(a))
		scene("ricochet","hunter",5.)
		a=trial(4.)
		check(a.travel<1. and not shooter.clear and shooter.dealt>0.,"Ricochet "+str(a)+" dealt "+str(shooter.dealt))
		scene("vulcan","wasp",6.)
		a=trial(16.)
		scene("vulcan","mammoth",6.)
		b=trial(16.)
		check(a.pause<b.pause,"Vulcan "+str([a.pause,b.pause]))
		scene("thunder","mammoth",8.)
		trial(6.)
		check(shooter.m.p.distance_to(target_unit.m.p)<other.m.p.distance_to(target_unit.m.p),"front")
		scene("smoky","hunter",4.,"freeze")
		var rival=unit("freeze",4.,3.)
		fight.choose(shooter)
		var seen=shooter.foe
		shooter.foe=null
		target_unit.tank.empty_lock=true
		target_unit.tank.reserve=0.
		fight.choose(shooter)
		check(seen==target_unit.tank and shooter.foe==seen,"enemy reserve")
		target_unit.tank.position.y=5.
		fight.choose(shooter)
		check(shooter.foe==rival.tank,"hidden enemy excluded")
		scene("flamethrower","hunter",4.)
		shooter.tank.reserve=.65
		fight.choose(shooter)
		fight.think(shooter)
		check(not shooter.committed,"wait below raid threshold")
		shooter.tank.reserve=.85
		fight.think(shooter)
		check(shooter.committed,"commit with charge and route")
		shooter.state="withdraw"
		shooter.until=fight.clock+10.
		shooter.pending=true
		shooter.home=shooter.m.p
		shooter.m.go(shooter.m.p+Vector2(4,0))
		fight.think(shooter)
		check(shooter.state=="approach" and shooter.pending,"return before arrival")
		shooter.since=fight.clock-3.
		shooter.pending=false
		shooter.tank.reserve=.1
		target_unit.tank.heat=.95
		fight.think(shooter)
		check(shooter.state=="withdraw","hot target and low reserve")
		scene("flamethrower","hunter",4.)
		fight.choose(shooter)
		shooter.tank.reserve=0.
		shooter.tank.empty_lock=true
		shooter.since=fight.clock-3.
		fight.think(shooter)
		check(shooter.state=="withdraw","empty cylinder")
		scene("railgun","hunter",7.)
		fight.choose(shooter)
		shooter.since=fight.clock-3.
		shooter.clear=false
		shooter.request=true
		shooter.shots=1
		fight.tactics(shooter,target_unit.tank)
		check(shooter.state!="withdraw","already hidden")
		shooter.clear=true
		shooter.last_move=1
		shooter.shots=2
		shooter.request=true
		fight.tactics(shooter,target_unit.tank)
		check(shooter.state!="withdraw","skip consecutive moves")
		scene("thunder","mammoth",8.)
		other.tank.hp=other.tank.max_hp*.2
		sim.fleet.look(shooter.m)
		fight.choose(shooter)
		fight.think(shooter)
		check(shooter.m.why=="screen" and shooter.m.goal.distance_to(target_unit.m.p)<other.m.p.distance_to(target_unit.m.p),"screen weak ally")
		print("END PASS ",passed," BAD ",bad)
		get_tree().quit()
func _initialize(): root.add_child.call_deferred(World.new())
