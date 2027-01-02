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

static func use(name:String):
	if name!="" and not Rules.PROFILES.has(name): name=""
	if name==Rules.profile: return
	Rules.choose(name)
	Traits.rules_={}
	Traits.all_={}
	Day.rules_={}
	Match.height_={}
	Perks.tables={}
	var all:=Rules.all()
	Feed.tiers=all.economy.tier
	Feed.reusable_reactor=bool(all.late.reactor.get("reusable",{}).get("on",false))
	Feed.top={}
	Study.rules=all
