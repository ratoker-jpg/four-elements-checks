extends RefCounted
# The player's settings and the last result, kept in user://4elements.cfg.
const Build=preload("res://rts/ui/build.gd")
var recording=not Build.friend()
const FILE="user://4elements.cfg"
const RANGE={"volume":[0.,1.,.05],"effects":[0.,1.,.05],"interface":[0.,1.,.05],"music":[0.,1.,.05],"scroll":[.4,2.,.1],"zoom":[.8,1.2,.05],"render":[.6,1.,.05]}
var volume=.8
var effects=1.                   # the parts of it: the battle and the buttons
var interface=1.
var music=.8                     # 0 switches it off altogether
var scroll=1.
var zoom=1.
var full=true
var motion=true
var glass=true                   # the field seen through the plates, blurred; false for weak cards
var house_bars="all"             # the plates over the houses: "all", or "picked" alone (rts/ui/house_bars.gd)
var film=true                    # the menu plays its film, else one frame of it
# graphics: kept here, put to work by whoever listens to shell.graphics
var quality=2                    # 0..2
var shadows=2                    # 0 low, 1 medium, 2 high: rts/contact.gd
var render=1.                    # part of the full resolution
var fps=0                        # 0 without a limit
var vsync=true
var screen=-1                    # which monitor, -1 the main one of the system
# the tank in the hangar and the colour the player takes first: our own one, «Гвоздь» M1 on «Рейдер»
var hull="wasp"
var gun="smoky"
var mod=1
const KIT=2                      # the number of the tank above; 1 was viking, thunder, M3 (273)
var faction="green"
var last=""
var rules="usual"               # the rules of the next match: "usual", or a trial profile, "c" or "s" (rts/rules_mode.gd)
var goals=true                   # the three lines of the first match; off for good once a match is over or by their cross
# the screen of a replay (brief 424): what is open on it, and whether what is still to come is shown; the thoughts of bots
var minds=false
var board=true                   # the board over a live match of bots
var replay_graph=true
var replay_best=false
var replay_make=false
var replay_whole=false
var replay_metric="army"
var dev_window=false             # the window of the developer stands open in the menu; else it is one small button there
# the list of the replays: which of them, and whether it tells who won
var replays_of="all"
var replays_told=false
const CHOICES={"dev_window":[true,false],"replays_of":["all","cup","mine"],"replays_told":[true,false],"minds":[true,false],"board":[true,false],"replay_graph":[true,false],"replay_best":[true,false],"replay_make":[true,false],"replay_whole":[true,false],"replay_metric":["army","income","lost"],"rules":["usual","c","s"],"recording":[true,false],"goals":[true,false],"full":[true,false],"motion":[true,false],"house_bars":["all","picked"],"glass":[true,false],"film":[true,false],"quality":[0,1,2],"shadows":[0,1,2],"fps":[60,120,144,165,0],"screen":[-1,0,1,2,3],"vsync":[true,false],
	"hull":["wasp","hornet","hunter","viking","dictator","titan","mammoth"],"gun":["smoky","railgun","flamethrower","freeze","thunder","isida","twins","ricochet","shotgun","vulcan"],"mod":[0,1,2,3],"faction":["cyan","green","yellow","purple"]}
var saving=true                  # checks do not touch the player's file

func load_file():
	var c=ConfigFile.new()
	if c.load(FILE)!=OK: return
	for n in RANGE: set(n,clampf(float(c.get_value("game",n,get(n))),RANGE[n][0],RANGE[n][1]))
	for n in CHOICES:
		var v=c.get_value("game",n,get(n))
		if v in CHOICES[n]: set(n,v)
	last=str(c.get_value("game","last",last))
	# the file held the old tank of the start as a choice, asked for or not: M3 gives way once, another choice stays
	if int(c.get_value("game","kit",1))<KIT and mod==3:
		if hull=="viking" and gun=="thunder":
			hull="wasp"
			gun="smoky"
		mod=1
	if not Build.available({"hull":hull}): hull="wasp"
	if not Build.available({"gun":gun}): gun="smoky"
	if not Build.available({"mod":mod}): mod=1
# Nobody has finished a match here yet.
func novice()->bool: return last==""
func save():
	if not saving: return
	var c=ConfigFile.new()
	for n in RANGE.keys()+CHOICES.keys()+["last"]: c.set_value("game",n,get(n))
	c.set_value("game","kit",KIT)
	c.save(FILE)
func put(name:String,part:float):
	var r=RANGE[name]
	set(name,snappedf(lerpf(r[0],r[1],clampf(part,0.,1.)),r[2]))
func part(name:String)->float: return inverse_lerp(RANGE[name][0],RANGE[name][1],get(name))
