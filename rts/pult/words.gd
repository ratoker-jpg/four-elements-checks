extends "res://rts/ui/pane.gd"
# A line of words on glass over the field: what is seen now, what was saved, how to turn the tank. The mouse passes through it.
var big_=false
func _init(): rises=Vector2(0,10)
func _ready():
	super()
	mouse_filter=Control.MOUSE_FILTER_IGNORE
func accent()->Color: return Look.COATS[hud.side]
func face_of(): return data.text
func measure():
	var w=0.
	for t in data.text.split("\n"): w=maxf(w,width(t,letters(),700 if big_ else 500))
	units=Vector2(w+(64 if big_ else 36),(letters()*1.5)*data.text.split("\n").size()+(26 if big_ else 18))
	plain()
func letters()->float: return 30. if big_ else 15.
func paint():
	if data==null: return
	plate(.15,.5 if big_ else 0.)
	var list=data.text.split("\n")
	for i in list.size(): say(list[i],units.x*.5,units.y*.5+(i-(list.size()-1)*.5)*letters()*1.5,letters(),Look.TXT if big_ else Look.DIM,700 if big_ else 500,.5)
