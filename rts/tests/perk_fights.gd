extends "res://rts/tests/economy_test.gd"
# Two halves of a perk against each other in small battles: auto/run.ps1 perk_fights <what> <size 5|10> <seeds> <pairing ab|a0|b0> 
# Both sides have the same machines, only the half differs; every seed is fought twice with the places swapped.
# RTS_GIVES="viking_ram.damage=30,revive.pause=30" tries other numbers. RTS_LEVEL: the level of the machines.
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
}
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
	var level=int(OS.get_environment("RTS_LEVEL")) if OS.has_environment("RTS_LEVEL") else (2 if of in ["titan","mammoth","vulcan","shotgun"] else 1)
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
		tech.perks.cfg=tech.cfg.perk
		tech.write_book()
		if OS.has_environment("RTS_GIVES"): change(tech)
		Perks.tables.clear()
		if arena==Vector2.ZERO: find_arena()
		if names.is_empty():
			for id in tech.book: if tech.book[id].kind=="perk" and tech.book[id].of==of: names.append(id)
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=(i/2)*1009+pair[1]+77
		var first=i%2              # the side of the half A
		var half=[names[0] if pairing[0]=="a" else names[1],"" if pairing[1]=="0" else names[1]]
		for n in 2: if half[n]!="": tech.sides[first if n==0 else 1-first].half[of]=half[n]
		if of=="wasp": Senses.headless(sim)      # eyes are worth something only in the fog
		for team in 2:
			purse(team).tier=3
			var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
			for k in size:
				var kit=KITS[of][k%5]
				sim.spawn_tank(team,[kit[0],kit[1],level,level],arena-dir*(17.+k/5*4.)+Vector2(0,(k%5-2)*3.6),dir)
		for team in 2: issue(of_tanks(team),{"type":"attack_move","point":arena+(Vector2(14,0) if team==0 else Vector2(-14,0))},false,team)
		long+=run(150.,func(): return of_tanks(0).is_empty() or of_tanks(1).is_empty())
		var worth=[0.,0.]
		for team in 2: for u in of_tanks(team): worth[team]+=u.body.hp/u.body.max_hp
		var d=(worth[first]-worth[1-first])/size
		left+=d
		won[0 if d>.02 else (1 if d<-.02 else 2)]+=1
		await close()
	var n=seeds*2
	return "%-8s %2d a side  %s against %s: %d - %d (%d even), %.0f%%, left over %+.2f, %.0f s"%[of,size,names[0 if pairing[0]=="a" else 1],"nothing" if pairing[1]=="0" else names[1],won[0],won[1],won[2],100.*(won[0]+won[2]*.5)/n,left/n,long/n]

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
