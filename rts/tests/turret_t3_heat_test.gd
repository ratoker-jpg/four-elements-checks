extends SceneTree
# Pure requirements plus the real Posts.turret loop, fake target/effect and no Match.
const Rule=preload("res://rts/k4_turret.gd")
const Economy=preload("res://rts/economy.gd")
const Posts=preload("res://rts/posts.gd")
class P:
	func deficit()->bool: return false
class Tech:
	var learned=[false,false]
	func known(team:int,id:String)->bool: return learned[team] and id=="open_turret"
	func speed(_u)->float: return 1.
	func refitting(_u)->bool: return false
class Traits:
	var all
	func _init():
		all=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json"))
	func rule(k:String)->Dictionary: return all[k]
class Target:
	var id=2
	func pos()->Vector2: return Vector2(0.,15.)
class Sim:
	var diagnostic_full:Callable
	var traits=Traits.new()
	var econ=traits.all.economy.duplicate(true)
	var sides=[0,1]
	var fight={"rng":RandomNumberGenerator.new()}
	var purses=[P.new(),P.new()]
	var works={"tech":Tech.new()}
	var target=Target.new()
	var units={2:target}
	var blind=true
class FakePosts extends Posts:
	var shots=0
	var valid=true
	var powered=true
	func _init(s):
		super(s)
	func choose(_u): return sim.target if valid else null
	func prey(_u,_t)->bool: return valid
	func strike(_u,_t,_amount:float): shots+=1
	func dumb(_u)->bool: return not powered
var passed=0
var failed=0
func ok(label:String,good:bool):
	if good: passed+=1
	else: failed+=1;push_error(label)
func run_heat(team:int):
	var s=Sim.new()
	var e=s.econ
	e.k4.turret_rule.heat_on=true
	var p=FakePosts.new(s)
	var u={"team":team,"at":Vector2.ZERO,"job":{"yaw":0.},"body":{}}
	var j=u.job
	p.valid=false
	p.turret(u,.1)
	ok("team%d: no heating without a shot"%team,not j.has("turret_heat_used") and p.shots==0)
	p.valid=true
	j.look=0.
	p.turret(u,.1)
	ok("team%d: actual first shot begins heat"%team,p.shots==1 and j.get("turret_heat_fired",false) and not j.has("turret_heat_used"))
	for i in 30: p.turret(u,.1)
	var before=float(j.turret_heat_used)
	ok("team%d: aimed reload contributes actual seconds"%team,is_equal_approx(before,3.) and p.shots>=2)
	p.valid=false
	for i in 20: p.turret(u,.1)
	ok("team%d: losing target neither heats nor resets"%team,is_equal_approx(float(j.turret_heat_used),before))
	p.valid=true
	j.look=0.
	for i in 69: p.turret(u,.1)
	ok("team%d: at9.9s not overheated yet"%team,is_equal_approx(float(j.turret_heat_used),9.9) and j.get("turret_heat_rest",0.)==0.)
	p.turret(u,.1)
	var fired=p.shots
	ok("team%d: heat triggers after10s, 6s cooling"%team,j.turret_heat_rest==6. and j.turret_heat_used==0. and not j.turret_heat_fired)
	for i in 30: p.turret(u,.1)
	ok("team%d: cannot fire while cooling"%team,p.shots==fired and is_equal_approx(float(j.turret_heat_rest),3.))
	p.powered=false
	for i in 30: p.turret(u,.1)
	ok("team%d: powerless cooling still passes, no shot"%team,p.shots==fired and j.turret_heat_rest==0.)
	p.powered=true
	p.turret(u,.1)
	ok("team%d: next ready shot after full cooldown"%team,p.shots==fired+1 and j.turret_heat_fired)
	# A second physical gun uses the same per-building heat budget; no separate model or heat bypass.
	j.level=2
	for i in 100: p.turret(u,.1)
	ok("team%d: two-gun legacy upgrade still overheats"%team,j.turret_heat_rest==6.)
	j.growing=7.
	fired=p.shots
	for i in 20: p.turret(u,.1)
	ok("team%d: refit/growing cannot wipe cooling"%team,is_equal_approx(float(j.turret_heat_rest),4.) and j.growing>0. and p.shots==fired)

func _initialize():
	var s=Sim.new()
	var e=s.econ
	var t=s.works.tech
	ok("default flags OFF and old build tier",not Rule.on(e) and not Rule.heat_on(e) and Economy.building_tier(e,"turret")==2 and Rule.refusal(e,t,0,"turret")=="")
	var p=FakePosts.new(s)
	var u={"team":0,"at":Vector2.ZERO,"job":{"yaw":0.},"body":{}}
	for i in 170: p.turret(u,.1)
	ok("OFF: legacy fire has no heat state",p.shots>=8 and not u.job.has("turret_heat_rest") and not u.job.has("turret_heat_fired"))
	e.k4.turret_rule.on=true
	ok("ON T3 without changing other building tiers",Economy.building_tier(e,"turret")==3 and Economy.building_tier(e,"radar")==2)
	var item=Rule.study(e)
	ok("separate lab item candidate exact",item.id=="open_turret" and item.kind=="open" and item.section=="buildings" and item.tier==3 and item.price=={"minerals":70,"elements":0} and item.time==25.)
	for team in [0,1]:
		ok("team%d missing lab unlock refused"%team,Rule.refusal(e,t,team,"turret")!="")
	t.learned[0]=true
	ok("lab unlock only for actual own team",Rule.refusal(e,t,0,"turret")=="" and Rule.refusal(e,t,1,"turret")!="")
	ok("non-turret construction not affected",Rule.refusal(e,t,1,"radar")=="")
	for team in [0,1]: run_heat(team)
	print("TURRET T3 HEAT ",passed,"/",passed+failed)
	quit(1 if failed>0 else 0)
