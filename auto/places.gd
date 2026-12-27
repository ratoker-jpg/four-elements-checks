extends SceneTree
# Where and when the two sides meet: counts busy tanks at the crossings.
class World extends "res://main.gd":
	func _ready():
		setup()
		mode="check"
		stage("res://map_duel.json")
		var sim=load("res://auto/economy_battle.gd").new()
		add_child(sim)
		sim.start(self,"auto",OS.get_cmdline_user_args()[0].to_int())
		var film=load("res://auto/film.gd").new()
		film.battle=sim
		while sim.clock<1200.:
			for i in 60: sim.step(1./30.)
			var line=""
			for q in [["bridge",Vector2(-54,36)],["bridge2",Vector2(54,-36)],["ford",Vector2(-18,0)],["ford2",Vector2(18,0)],["heart",Vector2.ZERO]]:
				var h=film.hot(q[1],30. if q[0]=="heart" else 15.)
				if h[0]>=2: line+=" %s %d of %d"%[q[0],h[0],h[1]]
			if line: print(int(sim.clock),line)
		get_tree().quit()
func _initialize(): root.add_child.call_deferred(World.new())
