extends "res://rts/tests/kit.gd"
# Science and production. Run all five or pass a comma-separated list after --.
const PARTS=["builder","premium","refit","labs","percents"]
var rules=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json"))

func _initialize(): go.call_deferred()

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	if parts[0].begins_with("m_"): parts=PARTS
	for part in parts:
		if part not in PARTS:
			print("BAD no such part: ",part)
			quit(1)
			return
		open("bare")
		works.tech.free=false
		rich()
		purse().tier=2
		call("test_"+part)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

# Only one emergency order for the whole side, even with two factories (06, §3).
func test_builder():
	var a=put(0,"factory",cell("factory"))
	var b=put(0,"factory",cell("factory"))
	var p=purse()
	p.reserve("test",p.spare()+1)
	var order={"type":"train","what":"builder"}
	var money=p.minerals
	var used=p.used()
	var first=issue([a],order)
	var second=issue([b],order)
	var paid_once=p.minerals==money-rules.economy.price.builder and p.used()==used+rules.economy.energy.worker
	ok("builder: only one factory can bypass the deficit",first.done==[a] and paid_once
		and second.reason.begins_with("Нет энергии") and b.job.queue.is_empty(),second.reason)
	issue([a],{"type":"cancel"})
	ok("builder: cancellation frees the exception for the other factory",issue([b],order).done==[b])

# A purse that covers M0 alone must not buy M1 (brief 59, §3).
func test_premium():
	var f=put(0,"factory",cell("factory"))
	works.tech.learn(0,"factory_m1")
	var p=purse()
	var base=rules.economy.price.hull.wasp+rules.economy.price.gun.smoky
	var cost=roundf(base*(1.+rules.tech.mod.extra))
	p.pay(p.minerals-base)
	var used=p.used()
	var order={"type":"produce","hull":"wasp","gun":"smoky"}
	var r=issue([f],order)
	ok("premium: M1 refused at the M0 price",r.reason.begins_with("Не хватает") and f.job.queue.is_empty()
		and p.minerals==base and p.used()==used,r.reason)
	p.earn(cost-base)
	ok("premium: exact M1 price accepted",issue([f],order).done==[f] and p.minerals==0. and p.used()==used+rules.economy.energy.hull.wasp)

# A refit pauses a tank in progress. Cancel the refit, not the paid tank.
func test_refit():
	var f=put(0,"factory",cell("factory"))
	works.tech.learn(0,"factory_temper")
	issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	works.produce.step(DT) # idle -> make
	works.produce.step(1.)
	var money=purse().minerals
	var left=rules.economy.time.tank-1.
	var r=issue([f],{"type":"refit"})
	works.produce.step(1.)
	ok("refit: assembly stays at one second",r.done==[f] and f.job.phase=="make" and is_equal_approx(f.job.left,left),str(f.job.left))
	issue([f],{"type":"cancel"})
	works.produce.step(1.)
	var spent=rules.tech.pair.refit.minerals*(1.-rules.economy.refund_started)
	ok("refit: cancel resumes the same tank and refunds only the refit",not works.tech.refitting(f)
		and f.job.queue.size()==1 and is_equal_approx(f.job.left,left-1.) and is_equal_approx(purse().minerals,money-spent))

# A discount breaks ties only. With unequal queues even the shortage follows the shorter one.
func test_labs():
	var plain=put(0,"laboratory",cell("laboratory"))
	var cheap=put(0,"laboratory",cell("laboratory"))
	works.tech.learn(0,"laboratory_cheap")
	issue([cheap],{"type":"refit"})
	works.produce.step(rules.tech.pair.refit.time)
	issue([cheap],{"type":"study","what":"open_hunter"})
	var full=rules.tech.open["2"].elements
	var reduced=ceili(full*(1.-rules.tech.pair.laboratory.laboratory_cheap.discount))
	purse().elements=reduced
	var labs=[plain,cheap]
	var order={"type":"study","what":"open_twins"}
	var it=works.tech.view(0,labs).items.open_twins
	var r=issue(labs,order)
	ok("labs: the idle lab sets both price and shortage",it.price.elements==full and it.state=="short"
		and r.reason.begins_with("Не хватает") and purse().elements==reduced,r.reason)
	ok("labs: the busy lab alone accepts the discounted price",issue([cheap],order).done==[cheap] and purse().elements==0.)

# The lock on a queued percent follows its gun across laboratories (12, §2).
func test_percents():
	var a=put(0,"laboratory",cell("laboratory"))
	var b=put(0,"laboratory",cell("laboratory"))
	works.tech.learn(0,"smoky_reload")
	works.tech.learn(0,"railgun_whole")
	issue([a],{"type":"study","what":"open_hunter"})
	var before=purse().elements
	var first=issue([a],{"type":"study","what":"smoky_plus_damage"})
	var rival=issue([b],{"type":"study","what":"smoky_plus_reload"})
	var other=issue([b],{"type":"study","what":"railgun_plus_damage"})
	ok("percents: queued Smoky blocks its rival in the second lab",first.done==[a] and a.job.queue.size()==2
		and rival.done.is_empty() and rival.reason=="Заказана другая половина",rival.reason)
	ok("percents: Railgun can study damage in parallel",other.done==[b] and b.job.queue.size()==1
		and before-purse().elements==2*rules.tech.percent.elements,other.reason)
