extends RefCounted
# The houses of T3 behind the curtain of the loading: the shield round a tank, a reactor at its hottest and one that has blown up,
# an overdriven house, the exchange both ways. Each of these brings programs of its own for the card; without this the first shield
# of a match stopped the picture for an eighth of a second. world.gd puts what is returned here away with the rest.
const Shield=preload("res://rts/shield.gd")
const Overload=preload("res://rts/overload.gd")
static func show(world,tanks:Array)->Array:
	var out=[]
	var put=func(kind:String,x:float):
		var b=load("res://"+kind+".tscn").instantiate()
		world.add_child(b)
		b.position=Vector3(x,20.,-22.)
		b.set_build_progress(1.)
		if b.has_method("set_working"): b.set_working(true)
		out.append(b)
		return b
	var run=func(b,seconds:float): for i in int(seconds*20.): b.advance(.05)
	var hot=put.call("reactor",-14.)
	hot.ignite()
	run.call(hot,5.)
	hot.danger(1.)
	run.call(hot,3.)
	var ruin=put.call("reactor",-5.)
	ruin.ignite()
	run.call(ruin,5.)
	ruin.explode()
	run.call(ruin,.4)
	var market=put.call("market",4.)
	market.trade(1)
	run.call(market,3.6)
	var gen=put.call("shield",12.)
	run.call(gen,2.)
	var shop=put.call("workshop",20.)
	run.call(shop,1.)
	var o=Overload.on(shop,1.)
	for i in 60: o.step(.05)
	# whole, hit and bursting
	for i in 3:
		var s=Shield.on(tanks[i],i)
		s.step(1.)
		if i>0: s.hit(tanks[i].global_position+Vector3(1,1,1),.5)
		if i>1: s.pop()
	# the drone that mends: its first welding comes six seconds after the first damaged house
	var d=preload("res://rts/drone.gd").new()
	var body=d.build(0)
	world.add_child(body)
	body.position=Vector3(0,22.5,-6.)
	d.heat=1.
	d.burn()
	out.append(body)
	# the burnt ground a wreck leaves: the first one paints its picture, and it has to lie on something
	out.append(preload("res://destroy.gd").burn_mark(world,Transform3D(Basis.IDENTITY,tanks[0].position+Vector3.UP*.4),1.6))
	return out
