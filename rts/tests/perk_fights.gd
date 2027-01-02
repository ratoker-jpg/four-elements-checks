extends "res://rts/tests/economy_test.gd"
# Two halves of a perk against each other in small battles: auto/run.ps1 perk_fights <what> <size 5|10> <seeds> <pairing ab|a0|b0> 
# Both sides have the same machines, only the half differs; every seed is fought twice with the places swapped.
# RTS_GIVES="viking_ram.damage=30,revive.pause=30" tries other numbers. RTS_LEVEL: the level of the machines.
# A name with a tail is another set-up of the same pair: flamethrower_noisida (no Isida on either side), dictator_ridge (one side up on
# the height holding it, the other comes from below; in the fog, so seeing matters), ricochet_rocks (the same kit among walls), ricochet_group
# (nothing but Ricochets: the worst case for the jump into a neighbour).
const Senses=preload("res://rts/senses.gd")
const Perks=preload("res://rts/perks.gd")
const KITS={
	"smoky":[["hunter","smoky"],["hornet","smoky"],["viking","smoky"],["hunter","freeze"],["dictator","twins"]],
	"railgun":[["hornet","railgun"],["hunter","railgun"],["hornet","railgun"],["viking","flamethrower"],["dictator","twins"]],
	"isida":[["viking","isida"],["hunter","smoky"],["dictator","twins"],["viking","flamethrower"],["hunter","freeze"]],
	"wasp":[["wasp","smoky"],["wasp","twins"],["wasp","railgun"],["hunter","freeze"],["hunter","smoky"]],
	"viking":[["viking","flamethrower"],["viking","smoky"],["viking","twins"],["hunter","railgun"],["hunter","freeze"]],
	"freeze":[["hunter","freeze"],["viking","freeze"],["hunter","smoky"],["dictator","twins"],["hunter","railgun"]],
	"shotgun":[["hunter","shotgun"],["viking","shotgun"],["dictator","shotgun"],["hunter","smoky"],["hunter","freeze"]],
	"vulcan":[["mammoth","vulcan"],["titan","vulcan"],["viking","flamethrower"],["hunter","railgun"],["dictator","twins"]],
	"hornet":[["hornet","smoky"],["hornet","railgun"],["hornet","twins"],["hunter","freeze"],["viking","flamethrower"]],
	"hunter":[["hunter","smoky"],["hunter","railgun"],["hunter","freeze"],["viking","flamethrower"],["dictator","twins"]],
	"mammoth":[["mammoth","vulcan"],["mammoth","thunder"],["hunter","railgun"],["viking","isida"],["dictator","twins"]],
	"titan":[["titan","thunder"],["titan","vulcan"],["hunter","railgun"],["viking","flamethrower"],["dictator","twins"]],
	"flamethrower":[["viking","flamethrower"],["viking","flamethrower"],["hunter","smoky"],["viking","isida"],["viking","flamethrower"]],
	"flamethrower_noisida":[["viking","flamethrower"],["viking","flamethrower"],["hunter","smoky"],["hunter","freeze"],["viking","flamethrower"]],
	"dictator":[["dictator","twins"],["dictator","smoky"],["dictator","railgun"],["hunter","smoky"],["viking","isida"]],
	"dictator_ridge":[["dictator","twins"],["dictator","smoky"],["dictator","railgun"],["hunter","smoky"],["viking","isida"]],
	"thunder":[["titan","thunder"],["hunter","thunder"],["mammoth","thunder"],["hunter","smoky"],["viking","isida"]],
	"twins":[["viking","twins"],["hunter","twins"],["dictator","twins"],["hunter","smoky"],["viking","isida"]],
	"ricochet":[["hunter","ricochet"],["viking","ricochet"],["titan","ricochet"],["hunter","smoky"],["viking","isida"]],
	"ricochet_rocks":[["hunter","ricochet"],["viking","ricochet"],["titan","ricochet"],["hunter","smoky"],["viking","isida"]],
	"ricochet_group":[["hunter","ricochet"],["viking","ricochet"],["titan","ricochet"],["hunter","ricochet"],["viking","ricochet"]],
}
var rocks:=Vector2.INF
var ridge=[]
func go():
	var args=OS.get_cmdline_user_args()
	if args.size()<4: 
		print("END what size seeds pairing")
		quit(1)
		return
	await stage()
	var out=[]
	for of in args[0].split("+"):
		for size in args[1].split("+"):
			for pairing in args[3].split("+"): out.append(await series(of,int(size),int(args[2]),pairing))
	for line in out: print("END ",line)
	quit()

func series(of:String,size:int,seeds:int,pairing:String)->String:
	var base:=of.get_slice("_",0)
	var level=int(OS.get_environment("RTS_LEVEL")) if OS.has_environment("RTS_LEVEL") else (2 if base in ["titan","mammoth","vulcan","shotgun","thunder","ricochet"] else 1)
	var names=[]
	var won=[0,0,0]
	var left=0.
	var long=0.
	for i in seeds*2:
		open("bare")
		var tech=works.tech
		tech.free=false
		tech.cfg=tech.cfg.duplicate(true)
		tech.cfg.perk.second_wave=true
		tech.cfg.perk.third_wave=true
		tech.cfg.perk.fourth_wave=true
		tech.perks.cfg=tech.cfg.perk
		tech.write_book()
		if OS.has_environment("RTS_GIVES"): change(tech)
		Perks.tables.clear()
		if arena==Vector2.ZERO: find_arena()
		if names.is_empty():
			for id in tech.book: if tech.book[id].kind=="perk" and tech.book[id].of==base: names.append(id)
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=(i/2)*1009+pair[1]+77
		var first=i%2              # the side of the half A
		var half=[names[0] if pairing[0]=="a" else names[1],"" if pairing[1]=="0" else names[1]]
		for n in 2: if half[n]!="": tech.sides[first if n==0 else 1-first].half[base]=half[n]
		if of=="wasp": Senses.headless(sim)      # eyes are worth something only in the fog
		if base=="flamethrower": floors()
		var high:=of=="dictator_ridge"
		if high:
			Senses.headless(sim)
			if ridge.is_empty(): ridge=find_ridge()
		var middle:Vector2=arena
		if of=="ricochet_rocks":
			if not rocks.is_finite(): rocks=find_rocks()
			middle=rocks
		for team in 2:
			purse(team).tier=3
			var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
			for k in size:
				var kit=KITS[of][k%5]
				var at:Vector2=middle-dir*(17.+k/5*4.)+Vector2(0,(k%5-2)*3.6)
				if of=="ricochet_rocks": at=sim.field.settle(at,1.8)
				if high:
					# team 0 below, team 1 on the height; rows across the way between them
					var along:Vector2=ridge[0].direction_to(ridge[1])
					at=ridge[team]+along*(k/5*3.5*(1. if team==1 else -1.))+along.orthogonal()*(k%5-2)*3.
					at=sim.field.settle(at,1.8)
					dir=along if team==0 else -along
				sim.spawn_tank(team,[kit[0],kit[1],level,level],at,dir)
		if high:
			issue(of_tanks(0),{"type":"attack_move","point":ridge[1]},false,0)
			issue(of_tanks(1),{"type":"hold"},false,1)
		else:
			for team in 2: issue(of_tanks(team),{"type":"attack_move","point":middle+(Vector2(14,0) if team==0 else Vector2(-14,0))},false,team)
		long+=run(150.,func(): return of_tanks(0).is_empty() or of_tanks(1).is_empty())
		var worth=[0.,0.]
		for team in 2: for u in of_tanks(team): worth[team]+=u.body.hp/u.body.max_hp
		var d=(worth[first]-worth[1-first])/size
		left+=d
		won[0 if d>.02 else (1 if d<-.02 else 2)]+=1
		await close()
	var n=seeds*2
	return "%-8s %2d a side  %s against %s: %d - %d (%d even), %.0f%%, left over %+.2f, %.0f s"%[of,size,names[0 if pairing[0]=="a" else 1],"nothing" if pairing[1]=="0" else names[1],won[0],won[1],won[2],100.*(won[0]+won[2]*.5)/n,left/n,long/n]

# Each side has the floor of its faction under its own half of the field, so that a scorching flame has something to burn.
func floors():
	if sim.territory==null: Senses.headless(sim)
	for team in 2:
		var at:Vector2=arena+Vector2(-18. if team==0 else 18.,0)
		sim.territory.add("floor%d"%team,team,[Vector2i((at/LandMap.CELL).floor())],7.,true)

# The place where walls stand in the most ways between the two lines.
func find_rocks()->Vector2:
	var map=world.map
	var best:=0
	var pick:Vector2=arena
	for x in range(-60,61,4):
		for z in range(-60,61,4):
			var at:=Vector2(x,z)
			var hidden:=0
			var room:=true
			for a in 5:
				var from:=at+Vector2(-13,(a-2)*3.6)
				if sim.field.space(from)<1.8 or sim.field.space(at+Vector2(13,(a-2)*3.6))<1.8: room=false
				for b in 5:
					var to:=at+Vector2(13,(b-2)*3.6)
					if sim.field.cast(Vector3(from.x,map.ground(from)+1.2,from.y),Vector3(to.x,map.ground(to)+1.2,to.y)).is_finite(): hidden+=1
			if room and hidden>best and not sim.field.route(at-Vector2(13,0),at+Vector2(13,0)).is_empty():
				best=hidden
				pick=at
	print("rocks ",pick," ways behind walls ",best," of 25")
	return pick

# [a place below, a place up on a height] with a way between them, near enough to see and fight.
func find_ridge()->Array:
	var map=world.map
	var best=[]
	var score:=INF
	for x in range(-70,71,2):
		for z in range(-70,71,2):
			var up:=Vector2(x,z)
			if map.ground(up)<3.5 or sim.field.space(up)<5.: continue
			for a in 16:
				var down:Vector2=up+Vector2.RIGHT.rotated(a*TAU/16.)*26.
				if map.ground(down)>1.2 or map.ground(down)<-.3 or sim.field.space(down)<5.: continue
				var path:PackedVector2Array=sim.field.route(down,up)
				if path.is_empty(): continue
				var long:=down.distance_to(path[0])
				for i in path.size()-1: long+=path[i].distance_to(path[i+1])
				if path[-1].distance_to(up)<3. and long<score:
					score=long
					best=[down,up]
	print("ridge ",best," way ",snappedf(score,.1))
	return best

func of_tanks(team:int)->Array: return sim.units_of(team).filter(func(u): return u.c!=null)
func change(tech):
	tech.cfg=tech.cfg.duplicate(true)
	tech.perks.cfg=tech.cfg.perk
	for q in OS.get_environment("RTS_GIVES").split(","):
		var path=q.get_slice("=",0).split(".")
		var v=float(q.get_slice("=",1))
		if tech.book.has(path[0]):
			tech.book[path[0]].gives=tech.book[path[0]].gives.duplicate()
			tech.book[path[0]].gives[path[1]]=v
		else: tech.cfg.perk[path[0]][path[1]]=v
