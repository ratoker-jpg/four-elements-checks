extends RefCounted
# The commander's portrait. Faces: calm, point, glad, alarm: one picture each beside this file, all cut alike, so that the
# face does not jump when it changes. alarm is for real trouble only.
const Look=preload("res://rts/ui/skin.gd")
const TALL=475./415.        # of the pictures
const PICS={"calm":preload("res://rts/tutorial/calm.png"),"point":preload("res://rts/tutorial/point.png"),"glad":preload("res://rts/tutorial/glad.png"),"alarm":preload("res://rts/tutorial/alarm.png")}
static func draw(p,at:Vector2,wide:float,face:String):
	var r=Rect2(at,Vector2(wide,wide*TALL))
	var hue=Look.ENERGY if face=="alarm" else Look.own()
	p.picture_round(PICS[face],r,p.CARD)
	p.rim(r,p.CARD,Color(hue.lightened(.35),.95),Color(hue,.35),1.6)
