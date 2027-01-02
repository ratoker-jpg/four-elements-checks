extends RefCounted
# What the sliders of the paint panel turn (brief 204). A slider stands at 0..1; where the game stands now is read from the shader and from
# tank.gd at the start, nothing of it is written here. The first number of a list is what the slider is about: gone from the shader, the slider is dead.
#   ends: what a number becomes at the left and at the right edge; in the middle it is as in the game.
const LIST=[
	{"id":"hue","title":"Оттенок","paint":true},
	{"id":"rich","title":"Сочность","paint":true},
	{"id":"light","title":"Светлота","paint":true},
	{"id":"volume","title":"Объём","low":"плоский","high":"гранёный","ends":{"wall":[1.,.36],"hold":[.2,1.],"lift":[1.,1.2]}},
	{"id":"joints","title":"Тени в стыках","low":"почти нет","high":"глубокие","ends":{"joints":[-1.5,1.],"under":[.9,.2],"steel_deep":[.5,2.8]}},
	{"id":"edges","title":"Светлые кромки","low":"не видны","high":"яркие","ends":{"bare_gain":[1.,5.6],"edge":[0.,2.4]}},
	{"id":"gloss","title":"Блеск","low":"матовый","high":"блестит","ends":{"sheen":[0.,.11],"gleam":[0.,3.6]}},
	{"id":"sun","title":"Высота солнца","low":"низко","high":"высоко","sun":[26.,74.]},
]
# joints goes below 0, but never over 1: there the light in a dark corner falls under nothing and a patch of the opposite colour comes out.
# Why below 0: the corner shade of the match (SSAO acts on the sun by .85) takes most of it over, between 0 and 1 the eye sees nothing.
const HUE=.085                       # how far the tint goes either way, of a whole circle
const RICH=[.25,1.]
const STICK=.018                     # so near the mark the knob falls on it

static func of(id:String)->Dictionary:
	for q in LIST: if q.id==id: return q
	return {}
static func names()->Array:
	var out=[]
	for q in LIST: out+=q.get("ends",{}).keys()
	return out

# ---------- the paint: [tint, richness, lightness] as the eye has them (OKHSL) ----------
static func parts(hex:String)->Array:
	var c=Color(hex)
	return [c.ok_hsl_h,c.ok_hsl_s,c.ok_hsl_l]
static func hex(p:Array)->String: return Color.from_ok_hsl(fposmod(p[0],1.),clampf(p[1],0.,1.),clampf(p[2],0.,1.)).to_html(false)
# The edges of the lightness: never black, never white.
static func shades(game:Array)->Array: return [game[2]*.58,game[2]+(1.-game[2])*.38]
# spans: [how far the line of the tint goes to either side of the game, the edges of the lightness], see pult.gd spans().
static func place(id:String,p:Array,game:Array,spans:Array)->float:
	match id:
		"hue": return clampf(inverse_lerp(spans[0][0],spans[0][1],wrapf(p[0]-game[0],-.5,.5)),0.,1.)
		"rich": return clampf(inverse_lerp(RICH[0],RICH[1],p[1]),0.,1.)
	return clampf(inverse_lerp(spans[1][0],spans[1][1],p[2]),0.,1.)
static func put(id:String,at:float,p:Array,game:Array,spans:Array)->Array:
	var out=p.duplicate()
	match id:
		"hue": out[0]=game[0]+lerpf(spans[0][0],spans[0][1],at)
		"rich": out[1]=lerpf(RICH[0],RICH[1],at)
		"light": out[2]=lerpf(spans[1][0],spans[1][1],at)
	return out

# ---------- the numbers of the shader ----------
static func number(end:Array,game:float,at:float)->float:
	return game if at==.5 else snappedf(lerpf(end[0],game,at*2.) if at<.5 else lerpf(game,end[1],at*2.-1.),.0001)
