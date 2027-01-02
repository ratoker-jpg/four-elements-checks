extends "res://rts/tests/kit.gd"
# Short isolated native API contract; no whole match.
const RulesMode=preload("res://rts/rules_mode.gd")
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const R2=preload("res://rts/r2.gd")

func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()

func go():
	RulesMode.use("s")
	await stage()
	open("duel")
	Senses.headless(sim)
	check_case()
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func up(kind:String,near=null):
	var c:=cell(kind,0,near)
	if c==Vector2i(-999,-999):
		ok("legal fixture cell "+kind,false)
		return null
	return put(0,kind,c)

func check_case():
	rich()
	purse().gift=100
	var post=up("outpost",sim.stage.map.pt([-21.5,-4.5]))
	if post==null: return
	if up("factory")==null: return
	for u in of("builder"): sim.fall(u)
	works.produce.lost_builder.erase(0)
	ok("native HQ harvester queue legal",works.produce.order_worker(hq(),"harvester")=="")
	var bot=Bot.new(sim,0,"hard",201,"economy")
	bot.view.refresh()
	ok("native second ready queue can accept builder",works.produce.can_worker(0,"builder",post)=="" and post.job.queue.is_empty())
	bot.base.workers(hq())
	ok("Hard uses independent native queue",post.job.queue.size()==1 and post.job.queue[0].kind=="builder" and hq().job.queue.size()==1 and hq().job.queue[0].kind=="harvester")
	bot.part_over()
