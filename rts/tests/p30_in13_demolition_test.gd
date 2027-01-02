extends "res://rts/tests/kit.gd"
# Owner-run, imported project; actual native controls/UI/orders. No match/combat steps.
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize(): go.call_deferred()

func paid_ready(kind:String):
	var c:=cell(kind)
	if c==Vector2i(-999,-999):
		ok("legal fixture site "+kind,false)
		return null
	var cost:float=purse().price(kind)
	if not purse().pay(cost,purse().elements_of(kind)):
		ok("paid fixture "+kind,false)
		return null
	var b=put(0,kind,c)
	b.job.elements=purse().elements_of(kind)
	purse().reserve("u%d"%b.id,purse().energy_of(kind))
	return b

func active(kind:String):
	for i in s.selection.types().size():
		if s.selection.sub==kind: return
		s.selection.next_type()

func tip()->String:
	for b in s.ui.commands():
		if b.id=="demolish": return b.get("hint","")
	return ""

func go():
	create_timer(200.,true,false,true).timeout.connect(func():
		print("BAD fixture watchdog; no result")
		quit(2))
	RulesMode.use("s")
	await stage()
	open("duel")
	rich(0,2000.,100.)
	purse().gift=600
	var hold:float=sim.traits.rule("demolish").hold
	var f=paid_ready("factory")
	var p=paid_ready("powerplant")
	if f!=null and p!=null:
		s.selection.set_units([hq(),f,p])
		active("factory")
		var bank:float=purse().minerals
		var text:=tip()
		ok("tooltip names the active factory only",text.contains("Завод") and not text.contains("Электростанция"),text)
		var e=InputEventKey.new()
		e.physical_keycode=s.controls.keys.demolish
		e.pressed=true
		s.controls.key(e)
		s.controls.tick(hold+.01)
		ok("Delete removes only active factory",not f.alive and p.alive and hq().alive)
		ok("refund only recorded factory cost",is_equal_approx(purse().minerals-bank,float(sim.econ.price.factory)*float(sim.traits.rule("demolish").share)))
	# A fresh pair tests that a Tab change during hold cancels, even when full selection remains.
	var f2=paid_ready("factory")
	var p2=paid_ready("powerplant")
	if f2!=null and p2!=null:
		s.selection.set_units([f2,p2])
		active("factory")
		s.controls.command("demolish_start")
		s.controls.tick(hold*.5)
		s.selection.next_type()
		s.controls.tick(hold+.01)
		ok("Tab during hold cancels",f2.alive and p2.alive)
	# The full active same-type group remains eligible, not merely its first card.
	var p3=paid_ready("powerplant")
	var p4=paid_ready("powerplant")
	if p3!=null and p4!=null:
		s.selection.set_units([p3,p4])
		var text2:=tip()
		ok("tooltip names both active stations",text2.contains("Электростанция ×2"),text2)
		s.controls.command("demolish_start")
		s.controls.tick(hold+.01)
		ok("same-type subgroup removes both",not p3.alive and not p4.alive)
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(0 if failed==0 else 1)
