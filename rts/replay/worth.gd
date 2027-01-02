extends RefCounted
# What things cost by the rules of the match itself (brief 424), for the board of a replay and of a live match of bots.
# A price is Vector2(minerals, elements). One number of it: an element counts for as many minerals as a separator of
# those rules gives up to make one element more (economy.r2.modes: 25+1 against 15+2, so ten).
const Quotes=preload("res://rts/paid_mod_quotes.gd")
const Economy=preload("res://rts/economy.gd")
var econ:Dictionary
var purse
var rate:=0.

func _init(economy:Dictionary):
	econ=economy
	purse=Economy.new(econ)
	var m:Dictionary=econ.r2.modes
	rate=(float(m.minerals.minerals)-float(m.elements.minerals))/maxf(.001,float(m.elements.elements)-float(m.minerals.elements))

func one(v:Vector2)->float: return v.x+v.y*rate

# A tank as it left the factory. Levels are money only where the rules sell them (paid_mods): else they come with battle.
func tank(hull:String,gun:String,hull_mod:int,gun_mod:int,tier:int)->Vector2:
	if not econ.price.hull.has(hull) or not econ.price.gun.has(gun): return Vector2.ZERO
	return Vector2(purse.tank_price(hull,gun),purse.tank_elements(hull,gun)+mods("new",0,0,hull_mod,gun_mod,tier))
func retrofit(h0:int,g0:int,h1:int,g1:int,tier:int)->Vector2: return Vector2(0.,mods("retrofit",h0,g0,h1,g1,tier))
func mods(way:String,h0:int,g0:int,h1:int,g1:int,tier:int)->float:
	var out:=0.
	for q in [[h0,h1],[g0,g1]]:
		if q[1]<=q[0]: continue
		# a level above the headquarters could not have been bought: priced as soon as it may be
		var got:Dictionary=Quotes.quote_piece(econ,way,q[0],q[1],maxi(tier,q[1]))
		if got.ok: out+=got.elements
	return out
func thing(kind:String)->Vector2:
	if not econ.price.has(kind) or econ.price[kind] is Dictionary: return Vector2.ZERO
	return Vector2(purse.price(kind),purse.elements_of(kind) if not kind in ["builder","harvester"] else 0.)
# Minerals of a level of a house and of a level of the headquarters, 0 where the rules sell none.
func level(kind:String,to:int)->float:
	var k4:Dictionary=econ.get("k4",{})
	var book={"factory":k4.get("factory_levels",{}),"laboratory":k4.get("lab_levels",{}),"radar":k4.get("radar_levels",{}),"separator":econ.r2}.get(kind,{})
	return float(book.get("upgrade",{}).get(str(to),{}).get("minerals",0.))
func research(tier:int)->float: return float(econ.tier.research.get(str(tier),{}).get("minerals",0.))
