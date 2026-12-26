extends RefCounted
# Credits. The line for every track is a condition of its licence, CC BY 4.0: assets/music/LICENSE.txt.
const Look=preload("res://rts/ui/skin.gd")
const Bank=preload("res://rts/sound/bank.gd")
const WIDE=1500.

static func tracks()->Array:
	var music:Dictionary=Bank.cfg().music
	return (music.calm+music.battle).map(func(q): return q.file)

# As LICENSE.txt words it, one track one line.
static func lines()->Array:
	return tracks().map(func(t): return "\"%s\" Kevin MacLeod (incompetech.com)" % t)

static func draw(p):
	p.backdrop(.2)
	var x=150+p.left()
	p.say("Титры",x-3,130,52,Look.TXT,800)
	p.slab(Rect2(x,210,WIDE,640),24.,Look.own(),.1,.12)
	p.say("Музыка",x+34,252,22,Look.TXT,800)
	var all=lines()
	for i in all.size():
		var y=306+i*42
		p.say(all[i],x+34,y,18,Look.TXT,500)
		p.say("Licensed under Creative Commons: By Attribution 4.0 License",x+640,y,15,Look.DIM)
	p.say("http://creativecommons.org/licenses/by/4.0/",x+34,306+all.size()*42+24,16,Look.DIM)
	p.button(Rect2(x,886,280,60),"back","Назад",20)
