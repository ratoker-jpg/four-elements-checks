extends RefCounted
# Optional HARD-only bridge: existing policy/order API, independent of paid M rules and previous strategic flags.
# No enemy lookup, free funds, RNG, producer or study shortcut. It asks about own army and legal quotes.
const M=preload("res://rts/paid_mods.gd")
static func on(bot)->bool:
	return M.on(bot.sim.econ) and bot.level=="hard" and bot.sim.econ.k4.paid_mods.get("bot_upgrade",false)==true

# Candidate: study details actually used by this army; largest share first, no new doctrine.
# A technology-style opener may research from its first tank, other styles need two users of the detail.
static func wishes(bot)->Array:
	if not on(bot) or bot.sim.works.tech.free: return []
	var have={}
	var uses={}
	for u in bot.view.of("tank"):
		for part in ["gun","hull"]:
			var id:String=u.body.turret_type if part=="gun" else u.body.hull_type
			var key=part+"/"+id
			have[key]=have.get(key,0)+1
			if not uses.has(key): uses[key]=[part,id]
	var choices=[]
	var sim=bot.sim
	for key in have:
		if int(have[key])<(1 if bot.style=="tech" else 2): continue
		var part:String=uses[key][0]
		var id:String=uses[key][1]
		var n=M.max_unlocked(sim,bot.team,part,id)+1
		if n>mini(3,bot.view.purse.tier): continue
		var tech_id=M.code(part,id,n)
		if sim.works.tech.book.has(tech_id) and not sim.works.tech.known(bot.team,tech_id):
			choices.append([int(have[key]),n,key,tech_id])
	choices.sort_custom(func(a,b): return a[0]>b[0] or (a[0]==b[0] and (a[1]<b[1] or (a[1]==b[1] and a[2]<b[2]))))
	return choices.map(func(q): return q[3])

# Pick the highest affordable known kit on the selected factory; do not lower the actual base-detail price.
# Tie: same total steps, gun first (the former bot's preference). No new tank timings or composition changes.
static func new_kit(bot,hull:String,gun:String,max_elements:float,gate=null)->Dictionary:
	var sim=bot.sim
	var h=M.max_unlocked(sim,bot.team,"hull",hull)
	var g=M.max_unlocked(sim,bot.team,"gun",gun)
	var free_gun:=0
	if gate!=null and bool(sim.econ.k4.paid_mods.get("free_gun_quote_v1",false)) and (sim.econ.k4.paid_mods.get("free_gun_teams",[]).is_empty() or bot.team in sim.econ.k4.paid_mods.free_gun_teams):
		# Native factory-specific waiver; never infer a team-wide free gun from a study.
		free_gun=sim.works.tech.free_gun(gate)
		g=maxi(g,free_gun)
	var choices=[]
	for hm in range(h+1):
		for gm in range(free_gun,g+1): choices.append([hm,gm])
	choices.sort_custom(func(a,b): return a[0]+a[1]>b[0]+b[1] or (a[0]+a[1]==b[0]+b[1] and a[1]>b[1]))
	for v in choices:
		var q=M.quote_new(sim,bot.team,hull,gun,v[0],v[1],free_gun)
		if q.ok and q.elements<=max_elements+.001:
			if free_gun>0:
				var without=M.quote_new(sim,bot.team,hull,gun,v[0],v[1])
				bot.tell("paid_mods",["free_gun_quote_v1",gate.id,hull,gun,q.hull_mod,q.gun_mod,free_gun,without.get("elements",0.),q.elements,max_elements,without.ok])
			return q
	if free_gun>0: bot.tell("paid_mods",["free_gun_quote_v1_no_kit",gate.id,hull,gun,free_gun,max_elements])
	return {}

# Prefer upgrading an existing legal safe unit instead of losing it to a free legacy XP upgrade.
# One existing vehicle/step pair per normal upgrade cadence; candidate chooses both if unlocked and affordable.
static func retrofit(bot,max_elements:float)->Dictionary:
	var sim=bot.sim
	for u in bot.view.of("tank"):
		var h:int=u.body.hull_mod
		var g:int=u.body.turret_mod
		var next_h=h<M.max_unlocked(sim,bot.team,"hull",u.body.hull_type)
		var next_g=g<M.max_unlocked(sim,bot.team,"gun",u.body.turret_type)
		var parts=[]
		if next_h and next_g: parts.append("both")
		if next_g: parts.append("gun")
		if next_h: parts.append("hull")
		for part in parts:
			var q=M.install_quote(sim,u,part)
			var why=""
			if not q.ok: why=q.reason
			elif q.elements>max_elements+.001: why="reserved_elements"
			else: why=M.install_refusal(sim,u,part)
			bot.tell("paid_mods",["retrofit_candidate",u.id,part,why,q.get("elements",0.),max_elements])
			if why=="": return {"unit":u,"part":part,"quote":q}
	return {}
