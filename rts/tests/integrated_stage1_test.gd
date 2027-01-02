extends "res://rts/tests/kit.gd"
const Rules=preload("res://rts/rules.gd")
const R2=preload("res://rts/r2.gd")
const F=preload("res://rts/factory_levels.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	var original=Rules.all()
	var rules=original.duplicate(true)
	var overlay=JSON.parse_string(FileAccess.get_file_as_string("res://rts/balance/k4_integrated_stage1.json"))
	ok("stage1 combined actual overlay",Rules.merge(rules,overlay,"")=="")
	Rules.all_=rules
	open("duel")
	ok("R2 fixed, stock grouping and factory enabled simultaneously",R2.on(sim.econ) and R2.fixed_cargo(sim.econ) and works.deposits.stock_grouped and F.on(sim.econ))
	ok("optional study and AI upgrade remain off",not R2.cargo_study_disabled(sim.econ) and not sim.econ.k4.factory_levels.bot_upgrade)
	var totals=[{"home":0.,"near":0.,"far":0.},{"home":0.,"near":0.,"far":0.}]
	var finite=null
	var infinite=null
	for d in works.deposits.list:
		if d.endless: infinite=d; continue
		finite=d
		totals[int(d.stock_team)][d.stock_group]+=d.full
	ok("original infinite untouched",infinite!=null and infinite.full==0. and infinite.left==0. and not infinite.dead)
	for team in [0,1]:
		var p=purse(team)
		ok("side %d raw group totals"%team,absf(totals[team].home-1920.)<.000001 and absf(totals[team].near-1920.)<.000001 and absf(totals[team].far-2400.)<.000001,str(totals[team]))
		ok("side %d no bonus resources"%team,p.minerals==200. and p.elements==0. and p.stock==0. and p.brought==0. and p.mined==0.)
		var worker=of("harvester",team)[0]
		ok("side %d actual cargo 80/160"%team,works.harvest.deposit_capacity(worker,finite)==80. and works.harvest.deposit_capacity(worker,infinite)==160.)
		ok("side %d legacy factory global mods not in tech book"%team,not works.tech.book.has("factory_m1") and not works.tech.book.has("factory_m2"))
		var pos=cell("factory",team)
		ok("side %d test placement exists"%team,pos.x!=-999)
		if pos.x!=-999:
			var f=put(team,"factory",pos)
			ok("side %d actual factory starts independent T1 M0"%team,F.level(f)==1 and works.tech.mod_of(f)==0 and works.tech.dearer(f,0)==1.)
	await close()
	Rules.all_=original
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
