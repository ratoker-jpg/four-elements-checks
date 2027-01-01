extends SceneTree
# Pure rule test; no world/map, no match. Research fixtures use invented dummy numbers only to test arithmetic.
const Quotes=preload("res://rts/paid_mod_quotes.gd")
const Rules=preload("res://rts/rules.gd")
var passed=0
var failed=0
func ok(name:String,yes:bool):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",name)
func amount(q,want:float)->bool: return q.ok and absf(float(q.elements)-want)<1e-8
func _initialize():
	var rules=Rules.all()
	var econ=rules.economy
	var q=econ.k4.paid_mods
	ok("default disabled and no base research costs",not Quotes.on(econ) and q.research_base.is_empty() and q.research_discount=="unresolved")
	ok("off returns no quotes",Quotes.quote_piece(econ,"new",0,1,1).reason=="disabled" and Quotes.quote_research(econ,3,1).reason=="disabled")
	var next=JSON.parse_string('{"economy":{"k4":{"paid_mods":{"on":true}}}}')
	ok("real JSON overlay merges",Rules.merge(rules,next,"")=="")
	ok("T1 new/live M1",amount(Quotes.quote_piece(econ,"new",0,1,1),2.) and amount(Quotes.quote_piece(econ,"retrofit",0,1,1),1.))
	ok("T2 candidate 50% M1 cumulative",amount(Quotes.quote_piece(econ,"new",0,2,2),5.) and amount(Quotes.quote_piece(econ,"retrofit",0,2,2),2.5))
	ok("T3 75/50/0 cumulative new/live",amount(Quotes.quote_piece(econ,"new",0,3,3),8.5) and amount(Quotes.quote_piece(econ,"retrofit",0,3,3),4.25))
	ok("T3 catchup to M2 2.5 vs 1.25",amount(Quotes.quote_piece(econ,"new",0,2,3),2.5) and amount(Quotes.quote_piece(econ,"retrofit",0,2,3),1.25))
	var p=Quotes.quote_piece(econ,"retrofit",1,2,3)
	ok("live uses only missing step, exact fractional ledger",amount(p,1.) and p.steps.size()==1 and p.steps[0].from==1 and p.steps[0].discount_pct==50.)
	p=Quotes.quote_piece(econ,"retrofit",0,1,3)
	ok("quarter element not rounded",amount(p,.25) and p.steps[0].elements==.25)
	var old=JSON.parse_string('{"hull":0,"gun":0}')
	var wanted=JSON.parse_string('{"hull":2,"gun":1}')
	ok("both pieces independent cumulative quote",amount(Quotes.quote_kit(econ,"new",old,wanted,3),3.) and old.hull==0 and old.gun==0)
	ok("partial existing state independent",amount(Quotes.quote_kit(econ,"retrofit",{"hull":1,"gun":0},{"hull":2,"gun":2},3),2.25))
	ok("M gate rejects tier, reverse, fractional and nonzero new starting stage",not Quotes.quote_piece(econ,"new",0,3,2).ok and not Quotes.quote_piece(econ,"retrofit",2,1,3).ok and not Quotes.quote_piece(econ,"retrofit",0,1.5,3).ok and not Quotes.quote_piece(econ,"new",1,2,3).ok)
	ok("invalid part invalidates quote",not Quotes.quote_kit(econ,"new",old,{"hull":2,"gun":4},3).ok)
	ok("same current target zero quote, not a command",amount(Quotes.quote_piece(econ,"retrofit",2,2,3),0.))
	ok("research base not supplied: fail closed",Quotes.quote_research(econ,3,1).reason=="research_base_missing")
	ok("no implicit currency choice",Quotes.quote_research(econ,3,1,[10,3,7]).reason=="research_discount_unresolved")
	q=econ.k4.paid_mods
	q.research_discount="elements"
	var lab=Quotes.quote_research(econ,3,1,[10,3,7]) # dummy fixture, not proposed research cost
	ok("research dummy quote E-only with full minerals/time",amount(lab,.75) and lab.minerals==10. and lab.seconds==7.)
	q.research_discount="both"
	var overlay=JSON.parse_string('{"economy":{"k4":{"paid_mods":{"research_base":[[10,3,7],[20,5,11],[30,7,13]]}}}}')
	ok("explicit research rows merge",Rules.merge(rules,overlay,"")=="")
	lab=Quotes.quote_research(econ,3,1)
	ok("explicit dummy both-currency research quote",amount(lab,.75) and lab.minerals==2.5 and lab.seconds==7.)
	ok("malformed research row rejects",not Quotes.quote_research(econ,3,1,[-10,3,7]).ok and not Quotes.quote_research(econ,3,1,[10,3,0]).ok)
	q.new_steps=[-1,4,6]
	ok("negative install cost rejected",not Quotes.quote_piece(econ,"new",0,1,3).ok)
	q.new_steps=[2,4,6]
	q.discount_pct=[[0,0,0],[50,0,0],[101,50,0]]
	ok("invalid discount rejected",not Quotes.quote_piece(econ,"new",0,1,3).ok)
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
