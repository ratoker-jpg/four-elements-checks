extends RefCounted
# The colours of a side with a colour of its own (a bot of the tournament, brief 423). A side still sits in one of the four
# colour places of the game ("green", "purple" ..): icons and baked pictures are those of the place, the paint of machines
# and houses, the panels, the name and the emblem are the participant's. Empty: the game is as it always was.
const Look=preload("res://rts/ui/skin.gd")
static var own:={}          # place -> {team: paint of the plates, flag: lights and panels}
static var inks:={}         # place -> the colour of its words, lines and dots on the dark glass and the small map, see settle()
static var plates:=[]       # [{team, place, at: Vector2 of the headquarters, emblem: Texture2D or null, title, sub}]
static var kept:={}         # what skin.gd said before

static func clear():
	own.clear()
	inks.clear()
	plates.clear()
	if kept.is_empty(): return
	Look.TITLES=kept.titles
	Look.COATS=kept.coats
	kept={}

static func lamp_of(colour:Color)->Color: return Color.from_hsv(colour.h,minf(colour.s,.85),maxf(colour.v,.92))
static func put(place:String,colour:Color,title:String):
	if kept.is_empty():
		kept={"titles":Look.TITLES,"coats":Look.COATS}
		Look.TITLES=Look.TITLES.duplicate()
		Look.COATS=Look.COATS.duplicate()
	var flag:=lamp_of(colour)
	own[place]={"team":colour.darkened(.12),"flag":flag}
	Look.TITLES[place]=title
	Look.COATS[place]=flag.lerp(Color.WHITE,.12)

# A dark colour cannot be read on the dark glass, and two violets there are one: once every side has its paint, the lines and
# words of a participant are made lighter, and turned a little away, until they stand off the glass and off every other side.
# The machines and houses keep the colour that was chosen. places: of all the sides of the match.
const READ=.24               # luminance
const APART=.20              # distance in OKLab; green and yellow are .2 apart, our violet and the light of Astra .05
static func settle(places:Array):
	var lamps:={}
	for p in places: if own.has(p): lamps[p]=own[p].flag
	inks=readable(places,lamps)
	for p in inks: Look.COATS[p]=inks[p].lerp(Color.WHITE,.12)
# lamps: place -> the light of a participant; the places without one have the usual colours.
static func readable(places:Array,lamps:Dictionary)->Dictionary:
	var out:={}
	var others:=[]
	for p in places: if not lamps.has(p): others.append(USUAL.get(p,Color.WHITE))
	for p in places:
		if not lamps.has(p): continue
		var flag_:Color=lamps[p]
		var best:=flag_
		for i in 41:
			var c:=flag_
			if i>0 and others:
				var near:Color=others[0]
				for o in others: if far(o,c)<far(near,c): near=o
				if far(near,c)<APART: c.h=fposmod(c.h+(.03 if wrapf(c.h-near.h,-.5,.5)>=0. else -.03)*minf(1.,i/10.),1.)
			c=c.lerp(Color.WHITE,i*.02)
			best=c
			if c.srgb_to_linear().get_luminance()>=READ and others.all(func(o): return far(o,c)>=APART): break
		out[p]=best
		others.append(best)
	return out
const USUAL={"cyan":Color("00e1ef"),"green":Color("56e557"),"yellow":Color("ffbf16"),"purple":Color("bc63ff")}
static func oklab(c:Color)->Vector3:
	var v:=c.srgb_to_linear()
	var l:=pow(.4122214708*v.r+.5363325363*v.g+.0514459929*v.b,1./3.)
	var m:=pow(.2119034982*v.r+.6806995451*v.g+.1073969566*v.b,1./3.)
	var s:=pow(.0883024619*v.r+.2817188376*v.g+.6299787005*v.b,1./3.)
	return Vector3(.2104542553*l+.7936177850*m-.0040720468*s,1.9779984951*l-2.4285922050*m+.4505937099*s,.0259040371*l+.7827717662*m-.8086757660*s)
static func far(a:Color,b:Color)->float: return oklab(a).distance_to(oklab(b))
static func ink(place:String,usual:Color)->Color: return inks.get(place,flag(place,usual))

static func team(place:String,usual:Color)->Color: return own[place].team if own.has(place) else usual
static func flag(place:String,usual:Color)->Color: return own[place].flag if own.has(place) else usual
# Added to the key of a cached paint: "" for a place with its usual colour.
static func mark(place:String)->String: return "#"+own[place].team.to_html(false) if own.has(place) else ""
