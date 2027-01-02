extends RefCounted
# What is selected, the sub-group under Tab and the groups 0-9. Pure lists: no screen, no input.
signal changed
var sim
var team=0
var picked:Array=[]
var groups:Array=[[],[],[],[],[],[],[],[],[],[]]
var sub=""                 # type under Tab

func _init(match_,side:=0):
	sim=match_
	team=side
	sim.unit_gone.connect(prune)

# Own selection can be large; somebody else's is one unit, to look at.
func own()->bool: return not picked.is_empty() and picked[0].team==team
func mine()->Array: return picked.filter(func(u): return u.team==team)

func set_units(list:Array):
	var friends=list.filter(func(u): return u.alive and u.team==team)
	if friends.is_empty(): friends=list.filter(func(u): return u.alive and sim.seen(team,u)).slice(0,1)
	picked=friends
	order()
	sub=picked[0].type() if picked else ""
	changed.emit()

func order():
	picked.sort_custom(func(a,b): return a.rank()<b.rank() or (a.rank()==b.rank() and (a.type()<b.type() or (a.type()==b.type() and a.id<b.id))))

# Shift: what is already in goes out, what is new comes in. Somebody else's never joins own units.
func toggle(list:Array):
	if list.is_empty(): return
	if not own():
		set_units(list)
		return
	var friends=list.filter(func(u): return u.alive and u.team==team)
	if friends.is_empty(): return
	if friends.all(func(u): return u in picked): picked=picked.filter(func(u): return not u in friends)
	else:
		for u in friends: if not u in picked: picked.append(u)
	order()
	keep_sub()
	changed.emit()

func click(u,shift:=false):
	if u==null: return
	if shift: toggle([u])
	else: set_units([u])

# Box: own fighting units beat workers, workers beat buildings.
func box(list:Array,shift:=false):
	var friends=list.filter(func(u): return u.alive and u.team==team)
	if friends:
		var best=friends.map(func(u): return u.rank()).min()
		list=friends.filter(func(u): return u.rank()==best)
		if shift and own():
			for u in list: if not u in picked: picked.append(u)
			order()
			keep_sub()
			changed.emit()
		else: set_units(list)
	elif list and not shift: set_units(list)

func prune_hidden():
	# Own selection is never cleared by fog; a foreign inspection needs current sight.
	if not picked.is_empty() and not own():
		var u=picked[0]
		if not u.alive or not sim.seen(team,u): clear()

func clear():
	picked=[]
	sub=""
	changed.emit()

# ---------- Tab ----------
func types()->Array:
	var out=[]
	for u in picked: if not u.type() in out: out.append(u.type())
	return out
func keep_sub():
	var list=types()
	if not sub in list: sub=list[0] if list else ""
func next_type():
	var list=types()
	if list.is_empty(): return
	sub=list[(list.find(sub)+1)%list.size()]
	changed.emit()
# The part of the selection whose commands are shown.
func active()->Array: return picked.filter(func(u): return u.type()==sub)

# ---------- groups ----------
func assign(n:int):
	if own(): groups[n]=picked.duplicate()
	changed.emit()
func append(n:int):
	if not own(): return
	for u in picked: if not u in groups[n]: groups[n].append(u)
	changed.emit()
func recall(n:int)->bool:
	if groups[n].is_empty(): return false
	set_units(groups[n].duplicate())
	return not picked.is_empty()

func prune(u):
	for g in groups: g.erase(u)
	if u in picked:
		picked.erase(u)
		keep_sub()
	changed.emit()

# ---------- quick picks ----------
var worker_at=0
# F1: the next worker with nothing to do.
func idle_worker():
	var free=sim.units_of(team).filter(func(u): return u.worker() and u.idle())
	if free.is_empty(): return null
	free.sort_custom(func(a,b): return a.id<b.id)
	var u=free[worker_at%free.size()]
	worker_at+=1
	set_units([u])
	return u
# F2: the whole army.
func army():
	var list=sim.units_of(team).filter(func(u): return u.combat())
	if list: set_units(list)
	return list
