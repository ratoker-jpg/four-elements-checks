extends RefCounted
# The player's settings and the last result, kept in user://4elements.cfg.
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
var film=true                    # the menu plays its film, else one frame of it
# graphics: kept here, put to work by whoever listens to shell.graphics
var quality=2                    # 0..2
var shadows=2                    # 0 low, 1 medium, 2 high: rts/contact.gd
var clouds=true                  # their shadows drift over the ground: rts/clouds/clouds.gd
var render=1.                    # part of the full resolution
var fps=0                        # 0 without a limit
var vsync=true
var screen=-1                    # which monitor, -1 the main one of the system
# the tank in the hangar and the colour the player takes first
var hull="viking"
var gun="thunder"
var mod=3
var faction="green"
var last=""
var goals=true                   # the three lines of the first match; off for good once a match is over or by their cross
const CHOICES={"goals":[true,false],"full":[true,false],"motion":[true,false],"glass":[true,false],"clouds":[true,false],"film":[true,false],"quality":[0,1,2],"shadows":[0,1,2],"fps":[60,120,144,165,0],"screen":[-1,0,1,2,3],"vsync":[true,false],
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
# Nobody has finished a match here yet.
func novice()->bool: return last==""
func save():
	if not saving: return
	var c=ConfigFile.new()
	for n in RANGE.keys()+CHOICES.keys()+["last"]: c.set_value("game",n,get(n))
	c.save(FILE)
func put(name:String,part:float):
	var r=RANGE[name]
	set(name,snappedf(lerpf(r[0],r[1],clampf(part,0.,1.)),r[2]))
func part(name:String)->float: return inverse_lerp(RANGE[name][0],RANGE[name][1],get(name))
