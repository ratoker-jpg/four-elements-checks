extends "res://rts/tests/kit.gd"
# The K4 balance (rules.json, economy.k4), every part behind its own switch.   auto/run.ps1 check_k4
const Rules=preload("res://rts/rules.gd")
const Names=preload("res://rts/names.gd")

func _initialize(): go.call_deferred()

func go():
	await stage()
	for part in ["off","parts"]:
		open("bare")
		if part!="off": sim.econ.k4.parts_cost.on=true
		call("test_"+part)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func factory():
	var at=cell("factory")
	ok("setup: room for a factory",at.x!=-999)
	put(0,"powerplant",cell("powerplant"))
	return put(0,"factory",cell("factory"))

func test_off():
	ok("off: economy.k4 is off in rules.json",not purse().parts_on())
	ok("off: a tank costs the minerals of before and no elements",purse().tank_price("wasp","smoky")==11. and purse().tank_elements("viking","ricochet")==0.)
	ok("off: balance/k4.json fits rules.json",Rules.merge(Rules.all(),JSON.parse_string(FileAccess.get_file_as_string("res://rts/balance/k4.json")),"")=="")

func test_parts():
	var table:Dictionary=sim.econ.k4.parts_cost
	ok("parts: a price for every hull and gun",Names.HULLS.keys().all(func(k): return table.hull.has(k)) and Names.GUNS.keys().all(func(k): return table.gun.has(k)))
	ok("parts: Варяг with Гвоздь, 85 minerals and 3 elements",purse().tank_price("viking","smoky")==85. and purse().tank_elements("viking","smoky")==3.)
	var f=factory()
	purse().tier=2
	works.tech.free=true
	purse().earn(1000.)
	var got:String=works.produce.order_tank(f,"viking","smoky")
	ok("parts: with no elements the tank is refused",got.begins_with("Не хватает"),got)
	purse().elements=10.
	var money:float=purse().minerals
	got=works.produce.order_tank(f,"viking","smoky")
	ok("parts: ordered, both are taken",got=="" and purse().minerals==money-85. and purse().elements==7.,got)
	works.produce.order_tank(f,"viking","smoky")
	ok("parts: every tank pays",purse().elements==4.)
	works.produce.cancel(f)
	ok("parts: cancelled, both come back",purse().minerals==money-85. and purse().elements==7.)
