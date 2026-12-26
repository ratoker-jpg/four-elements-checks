extends "res://rts/tests/kit.gd"
# The landmarks as a player meets them: a real match on every map, the camera at the height of the game, tanks that drive by or fight.
#   auto/run.ps1 places <one of SETS, or map.night.fight.near.crush,...> <tag> [still]   -> RTS_RUN_DIR/places_<tag>.avi (picture and sound)
# "CUT <map> <first frame> <frames>" in the log says where the clip lies; still: no film, three pictures of each instead, to choose by.
const Dressing=preload("res://rts/dressing/dressing.gd")
const Maps=preload("res://rts/maps.gd")
const RUN_UP=100            # frames before the clip: the tanks are on their way, the guns speak
const LONG=390
# How far up the picture the camera looks past the thing, metres: the tall ones keep their tops. And how near it may come.
const RAISE={"deepwood":7.5,"snowcrest":6.,"blackridge":3.5,"threeroads":3.,"thicket":1.5}
const NEAREST={"deepwood":27.,"thicket":25.}
const SETS={
	"meadow":"delta.near,delta.crush,threeroads",
	"woods":"thicket.night.near,deepwood.near",
	"sand":"wasteland.near,canyon,dryriver",
	"river":"oasis,boiling.near",
	"cold":"blackridge.night,snowcrest,tundra.night.near",
	"again":"snowcrest,deepwood.near,thicket.night.near",
}
var title=Label.new()
class Hold extends Node:
	var cam
	var focus=Vector3.ZERO
	var size=0.
	func _process(_dt):
		if size<=0.: return
		cam.focus=focus
		cam.size=size
		cam.place()

func _initialize(): go.call_deferred()

func go():
	var args=Array(OS.get_cmdline_user_args())
	while args.size()<3: args.append("")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	var layer=CanvasLayer.new()
	layer.layer=80
	root.add_child(layer)
	layer.add_child(title)
	title.position=Vector2(44,1016)
	title.add_theme_font_size_override("font_size",26)
	title.add_theme_color_override("font_color",Color(1,1,.95))
	title.add_theme_color_override("font_outline_color",Color(0,0,0,.75))
	title.add_theme_constant_override("outline_size",7)
	var first=true
	for word in SETS.get(args[0],args[0]).split(","):
		var part=word.split(".")
		title.text=""
		if first:
			map_name=part[0]
			await stage()
		else:
			await close()
			if part[0]!=map_name:
				map_name=part[0]
				await world.change(map_name)
		first=false
		open("duel")
		await clip(part,args[1],args[2]=="still")
	await preload("res://rts/farewell.gd").leave(self)

func night():
	var d=sim.day
	d.mode="cycle"
	var from=0.
	for p in d.PHASES:
		if p=="night": break
		from+=float(d.rules.length[p])
	d.clock=from+float(d.rules.length.night)*.5-float(d.rules.start)
	while d.clock<0.: d.clock+=d.round_
	sim.daylight=d.daylight()

# A way to drive past `c`: the straightest open strip that is nearest to it, on the side of the camera or beside it.
func lane(c:Vector2,reach:=25)->Array:
	var best=[]
	var most=-1e9
	for i in 32:
		var n=Vector2.from_angle(i*TAU/32.)
		var before=n.dot(Vector2(.707,.707))
		if before<-.35: continue
		for r in range(6,reach,1):
			var along=n.orthogonal()
			var mid=c+n*r
			var good=0
			var bent=0.
			for k in range(-10,11):
				var p=mid+along*k*2.
				if world.map.inside(p,4.) and sim.field.space(p)>2.1: good+=1
				bent+=absf(world.map.height_at(p)-world.map.height_at(mid))
			var score=good*2.2-r*.85+before*3.-minf(bent,12.)*.5
			if score>most:
				most=score
				best=[mid-along*20.,mid+along*20.,mid,good]
	if most>-1e9 and best[3]<17 and reach<32: return lane(c,34)
	return best

func clip(part:Array,tag:String,still:bool):
	var said=world.get_meta("scenes",[])
	var c=Vector2.ZERO
	for q in said: if q[0]==world.get_meta("landmark",""): c=q[1]
	var home=c
	var near="near" in part
	var crush="crush" in part
	if crush:
		# the wreck nearest to the landmark
		var list=said.filter(func(q): return q[0]=="wreck")
		list.sort_custom(func(a,b): return a[1].distance_to(home)<b[1].distance_to(home))
		if list: c=list[0][1]
	if "night" in part: night()
	s.text.get_parent().visible=false
	s.cam.edge_scroll=false
	var way=lane(c)
	if crush:
		var d=Vector2(.707,-.707)
		var free=-1.
		for i in 16:
			var v=Vector2.from_angle(i*TAU/16.)
			var sum=0.
			for k in range(-9,10): sum+=minf(sim.field.space(c+v*k*1.6),2.5)
			if sum>free:
				free=sum
				d=v
		way=[c-d*13.,c+d*13.,c,0]
	var go_=(way[1]-way[0]).normalized()
	# from the left of the screen to the right reads better than away from the eye
	if go_.dot(Vector2(.707,-.707))<0.:
		go_=-go_
		way=[way[1],way[0],way[2],way[3]]
	print("  LANE ",map_name," open ",way[3]," of 21, ",way[2].distance_to(c)," m from it")
	var team=sim.player
	var fight="fight" in part
	var kits=[["viking","thunder",2,2],["hunter","smoky",1,1],["titan","twins",2,2],["hornet","railgun",1,1],["viking","ricochet",1,1],["hunter","shotgun",2,2]]
	if fight: kits=[["viking","thunder",2,2],["titan","twins",2,2],["hunter","railgun",1,1]]
	if crush: kits=[["mammoth","twins",2,2]]
	var mine=[]
	for i in kits.size():
		var u=sim.spawn_tank(team,kits[i],way[0]+go_*(0. if crush else 5.)-go_*(i*(4.4 if fight else 6.6))+go_.orthogonal()*(1.2 if i%2 else -1.2)*(0. if crush else 1.),go_)
		if u: mine.append(u)
	if fight:
		for i in 3:
			var u=sim.spawn_tank(1-team,[["titan","ricochet",1,1],["viking","smoky",1,1],["hunter","thunder",1,1]][i],way[2]+go_*(9.+[0.,1.5,5.][i])+go_.orthogonal()*[-3.2,3.2,0.][i],-go_)
			if u:
				u.body.max_hp*=3.
				u.body.hp=u.body.max_hp
				sim.drill.start(u,{"type":"hold"})
	# in a fight they stop within range and shoot it out; otherwise the column rolls past and out of the picture
	if fight: for i in mine.size(): sim.orders.issue(team,[mine[i]],{"type":"move","point":way[2]-go_*(5.5+[0.,1.,4.][i])+go_.orthogonal()*[3.,-3.,0.][i]},false)
	else: sim.orders.issue(team,mine,{"type":"move","point":way[1]+go_*4.},false)
	# the camera: slow, along the way of the tanks; now and then it comes nearer
	var eye=c.lerp(way[2],.30) if not crush else c
	var a=eye-go_*3.2
	var b=eye+go_*3.2
	if near: b=c.lerp(way[2],.18)
	if crush:
		a=c-go_*1.5
		b=c+go_*1.5
	var size0=34. if not crush else 21.
	var size1=(21. if near else 32.) if not crush else 18.
	s.set_process(true)
	var up=Vector2(.707,.707)*(RAISE.get(map_name,0.) if not crush else 0.)
	a-=up
	b-=up
	if near and way[2].distance_to(home)>17. and map_name!="delta": b=b.lerp(way[2]-up,.14)
	if near: size1=NEAREST.get(map_name,size1)
	var before=24 if crush else RUN_UP          # the tank has to reach the wreck in the picture
	var start=0
	# the match moves its camera after this loop and pulls it to the ground under the view: at the brink of a cliff the whole
	# picture hopped by eight pixels in one frame. So the last word before a frame is drawn belongs to the film.
	var hold=Hold.new()
	hold.cam=s.cam
	hold.process_priority=1000
	root.add_child(hold)
	for f in before+LONG:
		var u=clampf((f-before)/float(LONG),0.,1.)
		var k=smoothstep(0.,1.,u) if near else u
		var p=a.lerp(b,k)
		s.cam.goal=Vector3(p.x,world.map.height_at(home)*.0+world.map.height_at(way[2]),p.y)
		s.cam.focus=s.cam.goal
		s.cam.size=lerpf(size0,size1,k)
		s.cam.goal_size=s.cam.size
		hold.focus=s.cam.goal
		hold.size=s.cam.size
		await process_frame
		if f==before-1:
			title.text="«%s»"%Maps.info(map_name).title
			start=Engine.get_process_frames()
		if still and f in [before+20,before+LONG/2,before+LONG-20]:
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://results/107/film"))
			root.get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://results/107/film/%s_%s_%d.jpg"%[tag,map_name,(f-before)/130]),.85)
	print("CUT ",map_name," ",start+2," ",LONG-6)
	title.text=""
	hold.queue_free()
	s.set_process(false)
