extends RefCounted
# Optional FULL observer only. Every input is an existing local policy value or a passive snapshot of a
# known own object at the event. Never call factory legality, tech wishes, view discovery or RNG.
static func active(bot)->bool: return bot.sim.diagnostic_full.is_valid()
static func gate(b)->Dictionary:
	if b==null: return {}
	var j:Dictionary=b.job
	var line=[]
	for item in j.queue:
		line.append({"id":item.get("id"),"kind":item.get("kind"),"hull":item.get("hull"),"gun":item.get("gun"),"hull_mod":item.get("hull_mod"),"gun_mod":item.get("gun_mod")})
	var refit=j.get("refit")
	return {"id":b.id,"level":int(j.get("level",1)),"queue_size":j.queue.size(),"queue":line,"phase":j.get("phase"),"refit":refit.duplicate(true) if refit is Dictionary else refit}
static func purse(p)->Dictionary:
	return {} if p==null else {"hq_tier":p.tier,"minerals":p.minerals,"elements":p.elements}
static func gates(list:Array)->Array: return list.map(func(b): return gate(b))
static func refusal_class(text:String)->String:
	if text.begins_with("Не хватает") and text.ends_with("минералов"): return "shortage_minerals"
	if text.begins_with("Не хватает") and text.ends_with("элементов"): return "shortage_elements"
	return "rule_refusal"
# Each real upgrade_gate return path emits exactly once; null means that its input was short-circuited.
static func candidate(bot,reason:String,p=null,own_count=null,list=null,b=null,why=null,quote=null,shortage=null):
	if not active(bot): return
	bot.sim.diagnostic_event("factory_upgrade_candidate",bot.team,"Army.upgrade_gate",{
		"reason":reason,"bank":purse(p),"base_saving":bot.base.saving,"own_tank_count_evaluated":own_count,
		"finished_gates_evaluated":gates(list) if list!=null else null,"selected_highest":gate(b) if b!=null else null,
		"rule_refusal_evaluated":why,"quote_evaluated":quote.duplicate(true) if quote is Dictionary else quote,
		"shortage_evaluated":shortage,"selected":reason in ["candidate_ready","candidate_wait_queue"]})
static func early(bot,reason:String,p,inputs:Dictionary):
	if not active(bot): return
	bot.sim.diagnostic_event("factory_upgrade_not_evaluated",bot.team,"Army.produce",{
		"reason":reason,"bank":purse(p),"base_saving":bot.base.saving,"inputs":inputs})
static func filtered(bot,p,kit:Array,checked:Array,finished:Array,grow):
	if not active(bot): return
	bot.sim.diagnostic_event("kit_filtered_no_factory",bot.team,"Army.produce",{
		"hull":kit[0],"gun":kit[1],"required_tier":checked[0].required_tier if checked else null,
		"checked_available_gates":checked,"all_finished_gate_snapshots":gates(finished),
		"drain_gate_id":grow.id if grow!=null else null,"bank":purse(p)})
static func study_block(bot,p,id:String,it:Dictionary,lab,cost:Dictionary,keep:float,wishes:Array,index:int,line:Dictionary,reason:String,actual_refusal=null):
	if not active(bot): return
	# Later candidates are only the already returned wish list; their legality/affordability has NOT been evaluated.
	var later=wishes.slice(index+1)
	bot.sim.diagnostic_event("study_head_of_line_refusal",bot.team,"Study.step",{
		"reason":reason,"candidate_id":id,"candidate_kind":it.kind,"candidate_of":it.of,
		"candidate_index":index,"lab_id":lab.id,"quote":cost.duplicate(true),"elements_kept":keep,
		"bank":purse(p),"base_saving":bot.base.saving,"actual_refusal":actual_refusal,
		"later_wish_ids_unevaluated":later,"later_open_wish_ids_unevaluated":later.filter(func(x): return str(x).begins_with("open_")),
		"ordered_ids_at_scan":line.keys()})
