extends RefCounted
# Pure, opt-in quote foundation only. It does not open research, pay, change an army or issue an order.
# Candidates intentionally remain disconnected from the game until the research/factory decisions are made.

static func cfg(econ:Dictionary)->Dictionary: return econ.get("k4",{}).get("paid_mods",{})
static func on(econ:Dictionary)->bool:
	var v=cfg(econ).get("on")
	return typeof(v)==TYPE_BOOL and v

static func error(reason:String)->Dictionary: return {"ok":false,"reason":reason}
static func number(v)->bool: return (v is int or v is float) and is_finite(float(v))
static func whole(v,lo:int,hi:int)->bool:
	return number(v) and float(v)==floorf(float(v)) and float(v)>=lo and float(v)<=hi

static func valid_costs(rows)->bool:
	return rows is Array and rows.size()==3 and rows.all(func(v): return number(v) and float(v)>=0.)

static func valid_rates(rows)->bool:
	return rows is Array and rows.size()==3 and rows.all(func(r): return r is Array and r.size()==3 and r.all(func(v): return number(v) and float(v)>=0. and float(v)<=100.))

static func piece_state(hull,gun)->Dictionary:
	if not whole(hull,0,3) or not whole(gun,0,3): return error("invalid_stage")
	return {"ok":true,"hull":int(hull),"gun":int(gun)}

# Fractional arithmetic is intentional. No int(), round(), ceil() or implicit currency conversion on the price.
# The step list is the actual ledger of costs to sum and eventually snapshot on order.
static func quote_piece(econ:Dictionary,mode:String,current,target,tier)->Dictionary:
	if not on(econ): return error("disabled")
	if not mode in ["new","retrofit"]: return error("invalid_mode")
	if not whole(current,0,3) or not whole(target,0,3) or not whole(tier,1,3): return error("invalid_stage")
	if target<current or target>tier or (mode=="new" and current!=0): return error("stage_not_allowed")
	var q=cfg(econ)
	var costs=q.get("new_steps") if mode=="new" else q.get("retrofit_steps")
	var rates=q.get("discount_pct")
	if not valid_costs(costs) or not valid_rates(rates): return error("invalid_price_config")
	var elements=0.
	var rows=[]
	for n in range(int(current)+1,int(target)+1):
		var base=float(costs[n-1])
		var cut=float(rates[int(tier)-1][n-1])
		var cost=base*(1.-cut/100.)
		elements+=cost
		rows.append({"from":n-1,"to":n,"base_elements":base,"discount_pct":cut,"elements":cost})
	return {"ok":true,"mode":mode,"tier":int(tier),"from":int(current),"to":int(target),"elements":elements,"steps":rows}

static func quote_kit(econ:Dictionary,mode:String,current:Dictionary,wanted:Dictionary,tier)->Dictionary:
	var a=piece_state(current.get("hull"),current.get("gun"))
	var b=piece_state(wanted.get("hull"),wanted.get("gun"))
	if not a.ok or not b.ok: return error("invalid_stage")
	var hull=quote_piece(econ,mode,a.hull,b.hull,tier)
	var gun=quote_piece(econ,mode,a.gun,b.gun,tier)
	if not hull.ok: return error("hull:"+hull.reason)
	if not gun.ok: return error("gun:"+gun.reason)
	return {"ok":true,"hull":hull,"gun":gun,"elements":hull.elements+gun.elements}

# Lab research is a separate quote, not an installed piece. Its identity/scope and base price have not been agreed.
# Base row: [minerals,elements,seconds], supplied by the future caller or the configured array (empty by default).
# Discount currency must also be explicitly chosen; time is never discounted by this helper.
static func quote_research(econ:Dictionary,tier,step,provided=[])->Dictionary:
	if not on(econ): return error("disabled")
	if not whole(tier,1,3) or not whole(step,1,3) or step>tier: return error("stage_not_allowed")
	var q=cfg(econ)
	if not provided is Array: return error("invalid_research_base")
	var row=provided
	if row.is_empty():
		var table=q.get("research_base")
		if not table is Array: return error("invalid_research_base")
		if table.size()<=int(step)-1: return error("research_base_missing")
		row=table[int(step)-1]
	if not row is Array or row.size()!=3 or not row.all(func(v): return number(v)) or float(row[0])<0. or float(row[1])<0. or float(row[2])<=0.: return error("invalid_research_base")
	var scope=q.get("research_discount")
	if not scope in ["elements","both"]: return error("research_discount_unresolved")
	var rates=q.get("discount_pct")
	if not valid_rates(rates): return error("invalid_price_config")
	var cut=float(rates[int(tier)-1][int(step)-1])
	var factor=1.-cut/100.
	return {"ok":true,"step":int(step),"tier":int(tier),"base":{"minerals":float(row[0]),"elements":float(row[1]),"seconds":float(row[2])},
		"discount_pct":cut,"discount_scope":scope,"minerals":float(row[0])*factor if scope=="both" else float(row[0]),"elements":float(row[1])*factor,"seconds":float(row[2])}
