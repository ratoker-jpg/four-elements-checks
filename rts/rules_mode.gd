extends RefCounted
# Other rules for one match (brief 411, "Profile C", a trial): the numbers of rts/rules.gd and everything that keeps them in a
# static variable are read anew. "" are the usual rules, "c" the trial ones. Call it before a match is made, never in one.
const Rules=preload("res://rts/rules.gd")
const Traits=preload("res://rts/traits.gd")
const Day=preload("res://rts/day.gd")
const Match=preload("res://rts/match.gd")
const Perks=preload("res://rts/perks.gd")
const Feed=preload("res://rts/ui/feed.gd")
const Study=preload("res://rts/ui/study.gd")

static var laid:=""          # the file this script itself laid over the rules (RTS_RULES)

# overlay: rules laid over the profile for this match alone (a match with a bot of the tournament).
static func use(name:String,overlay:=""):
	if name!="" and not Rules.PROFILES.has(name): name=""
	if name==Rules.profile and overlay==laid: return
	if overlay!=laid:
		if overlay!="": OS.set_environment("RTS_RULES",overlay)
		else: OS.unset_environment("RTS_RULES")
		laid=overlay
		Rules.reread()
	Rules.choose(name)
	Traits.rules_={}
	Traits.all_={}
	Day.rules_={}
	Match.height_={}
	Perks.tables={}
	var all:=Rules.all()
	Feed.tiers=all.economy.tier
	Feed.econ=all.economy
	Feed.reusable_reactor=bool(all.late.reactor.get("reusable",{}).get("on",false))
	Feed.top={}
	Study.rules=all
