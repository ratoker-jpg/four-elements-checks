extends SceneTree
# How calm the driving is: turns of the hull that change side, per minute of driving; overlap of hulls.
class World extends "res://main.gd":
	func _ready():
		setup()
		mode="check"
		stage("res://map_duel.json")
		var sim=load("res://auto/economy_battle.gd").new()
		add_child(sim)
		sim.start(self,"auto",1)
		while sim.clock<300.: sim.step(1./30.)
		var was={}
		var flips=0
		var kinds={}
		var samples=[]
		var driving=0.
		var deep=0.
		var touch=0
		var pairs=0
		while sim.clock<600.:
			sim.step(1./30.)
			for m in sim.fleet.units:
				if m.tank==null or m.pinned or m.arrived: continue
				driving+=1./30.
				var r=m.tank.yaw_rate
				if absf(r)>.5:
					var last=was.get(m)
					if last!=null and last[0]*r<0. and sim.clock-last[1]<.6:
						flips+=1
						var k="%s near%d det%s back%s wait%s"%[m.why if m.why else "march",int(m.near.any(func(u): return u.p.distance_to(m.p)<6.)),m.detour>0.,m.back,m.wait>1.]
						kinds[k]=kinds.get(k,0)+1
						if not m.near and samples.size()<14: samples.append([m.p.snappedf(.1),m.wish.snappedf(.01),m.dir.snappedf(.01),m.goal.snappedf(.1),snappedf(m.tank.speed,.1),snappedf(m.cap,.1),snappedf(field_room(sim,m),.1)])
					was[m]=[signf(r),sim.clock]
			if sim.ticks%10: continue
			for m in sim.fleet.units:
				for u in m.near:
					if u.get_instance_id()<m.get_instance_id(): continue
					var a=m.dir*(m.half_l-m.half_w*.8)
					var b=u.dir*(u.half_l-u.half_w*.8)
					var q=Geometry2D.get_closest_points_between_segments(m.p-a,m.p+a,u.p-b,u.p+b)
					var over=m.half_w+u.half_w-q[0].distance_to(q[1])
					pairs+=1
					if over>.15: touch+=1
					deep=maxf(deep,over)
		print("side changes per minute of driving ",flips/driving*60.," overlap over 15 cm in ",100.*touch/pairs," % of close pairs, deepest ",deep)
		print("side ch ",kinds)
		for q in samples: print("side ch ",q)
		get_tree().quit()
	func field_room(sim,m): return sim.field.space(m.p)
func _initialize(): root.add_child.call_deferred(World.new())
