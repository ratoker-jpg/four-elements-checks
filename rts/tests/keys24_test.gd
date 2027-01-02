extends "res://rts/tests/kit.gd"
# Brief 464: the match with the left hand. Keys and clicks on the map alone up to the second factory, T2, a better separator
# and five tanks, by the rules of the profile S; then every letter drawn on a button does what that button does.
#   godot --headless --path . --script rts/tests/keys24_test.gd
const RulesMode=preload("res://rts/rules_mode.gd")
const PROFILE="s"

func _initialize(): go.call_deferred()

func go():
	RulesMode.use(PROFILE)
	Economy.lifted=0
	await stage()
	open("duel")
	await match_part()
	keys_part()
	left_part()
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

func picked()->Array: return s.selection.picked
func kinds()->Array: return picked().map(func(u): return u.kind)
func tick(n:=6):
	for i in n: s.advance(DT)
func camera()->Vector3: return s.cam.goal
func code(name_:String)->int: return OS.find_keycode_from_string(name_)
func act(name_:String,shift:=false)->String: return s.controls.action_of(code(name_),shift)

# B, the letter of the house, a click on the ground; then the builder is waited for.
func build(letter:String,type:String)->bool:
	var had=of(type).size()
	for i in 8:
		key("F1")
		if picked() and picked()[0].kind=="builder": break
	if picked().is_empty() or picked()[0].kind!="builder":
		ok("%s: an idle builder is found by F1"%type,false,str(kinds()))
		return false
	key("B")
	key(letter)
	var tried=[]
	for i in 4:
		var c=cell(type,0,null,tried)
		if c.x<-900: break
		tried.append(c)
		var at=works.build.centre(c)
		s.cam.look_at_point(at,true)
		click(screen_at(at))
		tick()
		if s.controls.mode=="": break
	run(400.,func(): return of(type).filter(func(u): return u.progress>=1.).size()>had)
	var done:=of(type).filter(func(u): return u.progress>=1.).size()>had
	ok("%s is built: B, %s, a click on the ground"%[type,letter],done,"%s mode %s plans %d"%[s.ui.message,s.controls.mode,works.build.plans.size()])
	s.controls.set_mode("")
	return done

func match_part():
	rich(0,30000.,3000.)
	run(2.)
	if not build("E","powerplant"): return
	if not build("S","separator"): return
	# the workers of the headquarters, without moving to it by the mouse
	key("BackSpace")
	ok("Backspace picks the headquarters",picked()==[hq()],str(kinds()))
	var had:int=hq().job.queue.size()
	key("C")
	key("B")
	ok("C and B order a harvester and a builder",hq().job.queue.size()==had+2,"%d %s"%[hq().job.queue.size(),s.ui.message])
	if not build("F","factory"): return
	build("E","powerplant")
	if not build("A","laboratory"): return

	# ---------- the laboratory from anywhere ----------
	s.selection.clear()
	s.cam.look_at_point(hq().at+Vector2(40,40),true)
	var at:=camera()
	key("F4")
	var lab=of("laboratory")[0]
	ok("F4 picks the laboratory, the camera stays",picked()==[lab] and camera().is_equal_approx(at),str(kinds()))
	ok("T is the next level, on both pages of weapons and hulls",act("T")=="tier_next" and s.controls.lab_section=="guns","%s %s"%[act("T"),s.controls.lab_section])
	var line:int=lab.job.queue.size()
	key("A")
	ok("A raises the branch of that gun",s.controls.lab_chosen.get("guns","")=="smoky",str(s.controls.lab_chosen))
	s.controls.note.connect(func(t): set_meta("said",t))
	set_meta("said","")
	line=lab.job.queue.size()
	key("A")
	ok("A again studies on, or says why not",lab.job.queue.size()==line+1 or str(get_meta("said"))!="","%d %s"%[lab.job.queue.size(),get_meta("said")])
	while lab.job.queue.size()>0:
		s.selection.set_units([lab])
		s.controls.command("cancel_order")
		if lab.job.queue.size()==line+1: break
	key("Tab")
	ok("Tab turns the page",s.controls.lab_section=="hulls",s.controls.lab_section)
	ok("in the hulls T is the level and Shift+T the hull of that letter",act("T")=="tier_next" and act("T",true)=="hull_dictator","%s %s"%[act("T"),act("T",true)])
	line=lab.job.queue.size()
	key("T")
	ok("T orders T2",lab.job.queue.size()==line+1 and lab.job.queue.any(func(q): return "t2" in str(q.get("study","")).to_lower() or "tier" in str(q.get("study","")).to_lower()),
		"%s | %s"%[lab.job.queue,get_meta("said")])
	# the pace of the laboratory: Z slower (Shift where the letter is a gun), X faster
	var pace:=int(lab.job.get("pace",0))
	key("X")
	ok("X makes the building faster",int(lab.job.get("pace",0))==pace+1,"%d %s"%[int(lab.job.get("pace",0)),get_meta("said")])
	key("Z")
	ok("Z slower (in the hulls the letter is free)",int(lab.job.get("pace",0))==pace,str(lab.job.get("pace",0)))
	run(400.,func(): return purse().tier>=2)
	ok("T2 is studied",purse().tier>=2,str(purse().tier))

	# ---------- the second factory and five tanks ----------
	build("E","powerplant")
	if not build("F","factory"): return
	var yards:=of("factory")
	s.selection.clear()
	s.cam.look_at_point(hq().at+Vector2(40,40),true)
	at=camera()
	key("QuoteLeft")
	ok("` picks both factories, the camera stays",picked().size()==2 and kinds()==["factory","factory"] and camera().is_equal_approx(at),str(kinds()))
	key("QuoteLeft")
	ok("` again at once brings the camera to one of them",not camera().is_equal_approx(at))
	var first:=camera()
	key("QuoteLeft")
	ok("and once more to the next one",not camera().is_equal_approx(first))
	key("Q")
	key("A")
	ok("Q and A choose the hull and the gun",s.controls.kit=={"hull":"wasp","gun":"smoky"},str(s.controls.kit))
	key("Tab")
	key("Tab",false,true)
	var sizes:=yards.map(func(u): return u.job.queue.size())
	ok("Tab orders one, Shift+Tab five, shared evenly between the two",sizes[0]+sizes[1]==6 and absi(sizes[0]-sizes[1])<=1,str(sizes))
	key("Enter")
	ok("Enter still orders",yards[0].job.queue.size()+yards[1].job.queue.size()==7)
	key("1",true)
	s.selection.clear()
	key("1")
	ok("Ctrl+1 keeps buildings in a group",picked().size()==2 and kinds()==["factory","factory"],str(kinds()))
	run(300.,func(): return of("tank").size()>=5)
	ok("five tanks are built",of("tank").size()>=5,str(of("tank").size()))

	# ---------- the separator: picked on the map, made better by R ----------
	var sep=of("separator")[0]
	s.cam.look_at_point(sep.at,true)
	click(screen_of(sep))
	ok("a click on the separator picks it",picked()==[sep],str(kinds()))
	key("R")
	ok("R starts the better level of the separator",sep.job.get("refit")!=null,"%s"%get_meta("said"))
	pace=int(sep.job.get("pace",0))
	key("Z")
	ok("Z slows the separator",int(sep.job.get("pace",0))==pace-1,"%d %s"%[int(sep.job.get("pace",0)),get_meta("said")])
	key("X")
	key("X")
	ok("X and X make it faster than usual",int(sep.job.get("pace",0))==pace+1,str(sep.job.get("pace",0)))

# Every letter on a button leads to that button, no letter twice on one card.
func keys_part():
	var outpost=put(0,"outpost",cell("outpost"))
	var sets:={"builder":of("builder").slice(0,1),"harvester":of("harvester").slice(0,1),"tank":of("tank").slice(0,1),"tanks":of("tank"),"factories":of("factory"),
		"laboratory":of("laboratory"),"separator":of("separator"),"headquarters":[hq()],"outpost":[outpost],"headquarters and outpost":[hq(),outpost],"powerplant":of("powerplant").slice(0,1)}
	for name_ in sets:
		if sets[name_].is_empty():
			ok(name_+": there is one to look at",false)
			continue
		for page in (["guns","hulls"] if name_=="laboratory" else [""]):
			s.controls.set_mode("")
			s.selection.set_units(sets[name_])
			if page: s.controls.lab_section=page
			s.ui.refresh()
			var wrong=[]
			var seen={}
			for c in s.ui.state.commands:
				var label:=str(c.get("key",""))
				if label=="" or label=="Ctrl D": continue      # Ctrl+D is pressed for real in left_part
				var shift:=label.begins_with("Shift ")
				var got:String=s.controls.action_of(code(label.trim_prefix("Shift ")),shift)
				if got!=c.id: wrong.append("%s on %s does %s"%[label,c.id,got])
				if seen.has(label): wrong.append("%s twice: %s, %s"%[label,seen[label],c.id])
				seen[label]=c.id
			ok("%s%s: every letter on a button does what the button does"%[name_," ("+page+")" if page else ""],wrong.is_empty(),str(wrong))
			if page=="": continue
			var off=[]
			for k in s.controls.keys:
				if not k.begins_with(page.trim_suffix("s")+"_"): continue
				var c:int=s.controls.keys[k]
				var got:String=s.controls.action_of(c&~KEY_MASK_SHIFT,k=="hull_dictator" or c&KEY_MASK_SHIFT!=0)
				if got!=k: off.append("%s gives %s"%[k,got])
			ok("laboratory (%s): every letter picks its thing"%page,off.is_empty(),str(off))
	s.selection.clear()
	ok("with nothing selected the buildings' letters do nothing",act("R")=="" and act("Tab")=="subgroup" and act("T")=="" and act("Z")=="")
	ok("` and F4 and Backspace work from anywhere",act("QuoteLeft")=="factories" and act("F4")=="labs" and act("BackSpace")=="base")

# Brief 468: nothing a match needs is right of T, G, B; the old letters go on working where nothing on the left wants them.
func left_part():
	var right:=[KEY_Y,KEY_U,KEY_I,KEY_O,KEY_P,KEY_H,KEY_J,KEY_K,KEY_L,KEY_N,KEY_M,KEY_BACKSPACE,KEY_DELETE,KEY_ENTER]
	# moving is the right button, Tab assembles, Ctrl+D takes down, Esc is the menu, the camera is the mouse
	var far=[]
	for name_ in s.controls.keys:
		if name_ in ["move","assemble","demolish","menu"] or name_.begins_with("pan_") or name_.begins_with("camera_"): continue
		if (s.controls.keys[name_]&~KEY_MASK_SHIFT) in right: far.append(name_)
	ok("left: no key of a match is on the right",far.is_empty(),str(far))
	s.controls.set_mode("")
	s.selection.set_units(of("factory"))
	var got:=[]
	for pair in [["Z",false,"gun_twins"],["X",false,"gun_ricochet"],["C",false,"gun_thunder"],["V",false,"gun_shotgun"],["B",false,"gun_vulcan"],
			["Q",true,"hull_titan"],["W",true,"hull_mammoth"],["Q",false,"hull_wasp"],["H",false,"gun_twins"],["J",false,"gun_ricochet"],["K",false,"gun_thunder"],
			["L",false,"gun_shotgun"],["Y",false,"hull_titan"],["U",false,"hull_mammoth"],["V",true,"rally"],["Z",true,"pace_slower"],["X",true,"pace_faster"]]:
		if act(pair[0],pair[1])!=pair[2]: got.append("%s%s gives %s, not %s"%["Shift+" if pair[1] else "",pair[0],act(pair[0],pair[1]),pair[2]])
	ok("left: the factory",got.is_empty(),str(got))
	s.selection.set_units(of("laboratory"))
	s.controls.lab_section="guns"
	ok("left: X is Ricochet in the laboratory, Shift+X and Shift+Z are the pace",act("X")=="gun_ricochet" and act("X",true)=="pace_faster" and act("Z",true)=="pace_slower" and act("Z")=="gun_twins",
		"%s %s %s %s"%[act("X"),act("X",true),act("Z",true),act("Z")])
	s.controls.lab_section="hulls"
	ok("left: Titan and Mammoth in the laboratory",act("Q",true)=="hull_titan" and act("W",true)=="hull_mammoth" and act("Q")=="hull_wasp","%s %s %s"%[act("Q",true),act("W",true),act("Q")])
	s.selection.set_units(of("builder").slice(0,1))
	s.controls.set_mode("build")
	var menu:={"Q":"build_outpost","A":"build_laboratory","C":"build_market","V":"build_reactor","O":"build_outpost","L":"build_laboratory","M":"build_market","K":"build_reactor"}
	var wrong:=menu.keys().filter(func(l): return act(l)!=menu[l])
	ok("left: the build menu, the old letters too",wrong.is_empty(),str(wrong.map(func(l): return "%s gives %s"%[l,act(l)])))
	s.controls.set_mode("")
	s.selection.set_units(of("tank"))
	ok("left: tanks hold on D and patrol on F, H and P still do",act("D")=="hold" and act("F")=="patrol" and act("H")=="hold" and act("P")=="patrol","%s %s %s %s"%[act("D"),act("F"),act("H"),act("P")])
	ok("left: Caps Lock is the headquarters, Backspace too",act("CapsLock")=="base" and act("BackSpace")=="base")
	var house=of("powerplant").filter(func(u): return u.progress>=1.)[0]
	s.selection.set_units([house])
	var e=InputEventKey.new()
	e.physical_keycode=KEY_D
	e.ctrl_pressed=true
	e.pressed=true
	send(e)
	ok("left: Ctrl+D starts the taking down",s.controls.demolishing>=0.,str(s.controls.demolishing))
	tick(int(float(sim.traits.rule("demolish").hold)/DT)+15)
	ok("left: held, the building is taken down",not house.alive,str(house.alive))
