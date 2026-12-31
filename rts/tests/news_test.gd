extends SceneTree
# Headless check of the window "Что нового": auto/run.ps1 check_news
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Profile=preload("res://rts/ui/profile.gd")
const News=preload("res://rts/ui/news.gd")
const Build=preload("res://rts/ui/build.gd")
const Page=preload("res://rts/ui/page_news.gd")
const BOOK="user://check_news_profile.json"
var passed=0
var failed=0
var shell
var p
func _initialize(): go.call_deferred()
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func wait(n:=3): for i in n: await process_frame
func key(code:int):
	var e=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	root.push_input(e,true)
func mouse(at:Vector2,index:=0,down:=false):
	var e=InputEventMouseMotion.new() if index==0 else InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	if index:
		e.button_index=index
		e.pressed=down
	root.push_input(e,true)
func click(at:Vector2):
	mouse(at)
	mouse(at,MOUSE_BUTTON_LEFT,true)
	mouse(at,MOUSE_BUTTON_LEFT,false)
func loaded():
	for i in 400:
		await process_frame
		if News.tasks.is_empty() and i>3: return
func go():
	build()
	data()
	broken()
	var world=World.new()
	root.add_child(world)
	for f in ["",".bak"]: if FileAccess.file_exists(BOOK+f): DirAccess.remove_absolute(ProjectSettings.globalize_path(BOOK+f))
	shell=Shell.new()
	shell.profile.file=BOOK
	root.add_child(shell)
	shell.start(world)
	p=shell.screens
	await wait()
	await window()
	await sizes()
	remembers()
	print("END PASS %d BAD %d"%[passed,failed])
	quit()

# the number of the build (brief 266), from a file of the check's own
func build():
	var at="user://check_build.json"
	FileAccess.open(at,FileAccess.WRITE).store_string('{"number":3,"date":"28.12.2026","releases":{"2026-12-28":2}}')
	Build.file=at
	Build.told=null
	ok("the menu says the number and the date of the build",Build.label()=="сборка 3 от 28.12.2026" and Build.of("2026-12-28")==2,Build.label())
	Build.file="user://no_such_build.json"
	Build.told=null
	ok("a copy that was not released says nothing",Build.label()=="" and Build.of("2026-12-28")==0)
	Build.file=Build.FILE
	Build.told=null

func data():
	var list=News.releases()
	ok("the releases are read",list.size()>0)
	var ids=list.map(func(r): return r.id)
	ok("every release has an id of its own, a date and a title",list.all(func(r): return ids.count(r.id)==1 and r.date!="" and r.title!=""))
	for r in list:
		var weight=0
		var bad=[]
		for c in r.cards:
			for name in [c.image,c.before]:
				if name=="": continue
				if not News.good(name): bad.append(name)
				else:
					var im=News.unpack(News.home+name)
					if im==null or im.get_width()>1280: bad.append(name)
					weight+=FileAccess.get_file_as_bytes(News.home+name).size()
			if c.check=="" or c.text=="": bad.append(c.title+": no words")
		ok("release %s: every picture is there, whole, not wider than 1280"%r.id,bad.is_empty(),", ".join(bad))
		ok("release %s: not more than 3 MB"%r.id,weight<=3000000,"%.2f MB"%(weight/1e6))
	News.sound_.clear()

func broken():
	var at="user://check_news/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(at))
	var put=func(name:String,what:PackedByteArray):
		var f=FileAccess.open(at+name,FileAccess.WRITE)
		f.store_buffer(what)
	News.home=at
	if FileAccess.file_exists(at+"news.json"): DirAccess.remove_absolute(ProjectSettings.globalize_path(at+"news.json"))
	ok("no file: nothing to tell",News.releases()==[])
	put.call("news.json","{\"releases\": [ {".to_utf8_buffer())
	ok("a torn file: nothing to tell",News.releases()==[])
	put.call("news.json","{\"releases\": [7, {\"id\":\"a\"}, {\"id\":\"b\",\"cards\":[3,{\"text\":\"x\"},{\"title\":\"Да\",\"image\":\"torn.jpg\",\"before\":5,\"labels\":\"no\"}]}]}".to_utf8_buffer())
	var list=News.releases()
	ok("only what makes sense is taken",list.size()==1 and list[0].cards.size()==1 and list[0].cards[0].labels==["Было","Стало"],str(list))
	var jpg=FileAccess.get_file_as_bytes(News.HOME+News_first())
	put.call("torn.jpg",jpg.slice(0,jpg.size()/2))
	ok("a torn picture is no picture",not News.good("torn.jpg") and News.picture("torn.jpg")==null)
	News.home=News.HOME
	News.forget()
func News_first()->String:
	News.home=News.HOME
	var name=News.releases()[0].cards[0].image
	News.home="user://check_news/"
	return name

func window():
	ok("it does not open by itself in a check",p.page=="menu")
	ok("the menu has the word",p.items().any(func(q): return q[1]=="Что нового") and shell.scene.signs.has("news"))
	ok("the mark: a release not opened yet",Page.waiting(shell))
	p.act("news")
	await wait()
	ok("the window opens",p.page=="news" and p.news.visible and p.news.blocks.size()==p.news.list[0].cards.size())
	ok("opened means seen",not Page.waiting(shell) and shell.profile.news==p.news.list[0].id)
	ok("while it is open the release is still marked new",p.news.list[0].id in p.news.fresh)
	await loaded()
	await wait()
	# a press on a picture without a pair, then on it again
	var n=p.news
	var single=-1
	var pair=-1
	for i in n.blocks.size():
		if n.blocks[i].card.before=="" and single<0: single=i
		if n.blocks[i].card.before!="" and pair<0: pair=i
	n.roll_to(n.blocks[single].r.position.y,true)
	await wait()
	click(n.position+n.shots["pic:%d"%single].r.get_center()*n.k())
	await wait()
	ok("a press opens the picture over the screen",n.zoom.visible and n.zoom.list[n.zoom.at]==n.blocks[single].card)
	click(root.get_visible_rect().size*.5)
	await wait()
	ok("one more press closes it",not n.zoom.visible and p.page=="news")
	# a release with no pair of pictures "было / стало": the shutter is checked on the nearest older one with a pair
	for back in range(1,n.list.size()):
		if pair>=0: break
		n.choose(back)
		n.arrange()
		await loaded()
		await wait()
		for i in n.blocks.size(): if n.blocks[i].card.before!="" and pair<0: pair=i
	n.roll_to(n.blocks[pair].r.position.y,true)
	await wait()
	var r=n.shots["pic:%d"%pair].r
	var card=n.blocks[pair].card
	var c=n.position+r.get_center()*n.k()
	mouse(c)
	mouse(c,MOUSE_BUTTON_LEFT,true)
	mouse(c+Vector2(-r.size.x*.3*n.k(),0))
	mouse(c+Vector2(-r.size.x*.3*n.k(),0),MOUSE_BUTTON_LEFT,false)
	await wait()
	ok("the shutter follows the hand and does not open the picture",absf(n.shutter(card)-.2)<.02 and not n.zoom.visible,"%.3f"%n.shutter(card))
	n.zoom.begin(n.list[n.chosen].cards,card)
	await wait()
	var was=n.zoom.at      # the pair may stand anywhere in the release, the last picture leads to the first
	key(KEY_RIGHT)
	await wait()
	ok("the arrows lead to the next picture",n.zoom.at==posmod(was+1,n.zoom.list.size()) and n.zoom.at!=was)
	key(KEY_ESCAPE)
	await wait()
	ok("Esc closes the picture first",not n.zoom.visible and p.page=="news")
	n.roll_to(0.,true)
	mouse(n.position+Vector2(200,200),MOUSE_BUTTON_WHEEL_DOWN,true)
	ok("the wheel turns the cards",n.to>0. or n.most()<=0.)
	key(KEY_ESCAPE)
	await wait()
	ok("Esc closes the window",p.page=="menu" and not n.visible)
	p.act("news")
	await wait()
	click(Vector2(6,6))
	await wait()
	ok("a press past the window closes it",p.page=="menu")
	p.act("news")
	await wait()
	click(p.zone_of("news:close").rect.get_center()*p.k())
	await wait()
	ok("the cross closes it",p.page=="menu")
	# the owner's screen: by itself once after an update, never again
	shell.play=true
	shell.profile.saving=true
	shell.profile.news="of long ago"
	shell.profile.asked=true        # the question of the very first start comes before the news
	shell.open_menu()
	await wait()
	ok("after an update it opens by itself",p.page=="news")
	p.act("back")
	shell.open_menu()
	await wait()
	ok("and only once",p.page=="menu")
	var again=Profile.new()
	again.file=BOOK
	again.load_file()
	ok("the next run knows it too",again.news==p.news.list[0].id)
	shell.play=false

# The words of every card stay on the card at the three sizes of the brief and at a narrow one.
func sizes():
	p.act("news")
	for size_ in [Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(1366,768),Vector2i(1280,1024)]:
		root.size=size_
		await wait(4)
		var n=p.news
		var bad=[]
		for i in n.blocks.size():
			n.roll_to(n.blocks[i].r.position.y,true)
			n.queue_redraw()
			await wait(2)
			for t in n.texts:
				if t[0].position.x<-1. or t[0].end.x>n.units.x-n.SIDE+1.: bad.append(t[1])
				if t[1].ends_with("…"): bad.append(t[1])
			var q=n.blocks[i]
			if q.check.size.y>0. and q.check.end.y>q.r.end.y+.5: bad.append(q.card.title+": the check hangs out")
			if q.y+q.name.size()*34.+6+q.text.size()*n.STEP>(q.check.position.y if not q.card.wide and q.check.size.y>0. else q.r.end.y)+1.: bad.append(q.card.title+": words over words")
		for t in p.texts: if t[1].ends_with("…"): bad.append(t[1])
		ok("%dx%d: no word is cut or runs out"%[size_.x,size_.y],bad.is_empty() and n.blocks.size()>0,", ".join(bad))
	p.act("back")

func remembers():
	var a=Profile.new()
	a.file=BOOK
	a.news="2026-12-28"
	a.wins.green=3
	ok("the profile is written",a.save())
	var b=Profile.new()
	b.file=BOOK
	ok("and read back with the release",b.load_file()=="file" and b.news=="2026-12-28" and b.wins.green==3)
	var old=a.data()
	old.erase("news")
	var c=Profile.new()
	c.take(old)
	ok("a profile of before is read, the release counts as not seen",c.wins.green==3 and c.news=="")
	var list=[{"id":"3"},{"id":"2"},{"id":"1"}]
	ok("new is what came after the seen one",News.unseen(list,"1")==["3","2"] and News.unseen(list,"3")==[] and News.unseen(list,"")==["3"] and News.unseen([],"")==[])
