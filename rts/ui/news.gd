extends RefCounted
# What the window "Что нового" tells: news/news.json and the pictures beside it. A new release is a change of data only, see
# news/как_добавить.md. Everything is read straight from the disk (no import), and nothing here can bring the menu down:
# a torn file gives an empty list, a missing picture gives a card without one.
const Build=preload("res://rts/ui/build.gd")
const HOME="res://rts/ui/news/"
static var home=HOME                  # a check may put its own folder here
static var pictures={}                # name -> Texture2D or null
static var tasks={}                   # name -> [number of the task, the box it leaves the Image in]
static var sound_={}                  # name -> whether the file is whole

# [{id, date, title, cards:[{title, text, check, image, before, labels, wide, word, split}]}], the newest first.
static func releases()->Array:
	var q=JSON.new()
	if not FileAccess.file_exists(home+"news.json") or q.parse(FileAccess.get_file_as_string(home+"news.json"))!=OK: return []
	if not q.data is Dictionary or not q.data.get("releases") is Array: return []
	var list=[]
	for r in q.data.releases:
		if not r is Dictionary or not r.get("cards") is Array: continue
		var cards=[]
		for c in r.cards:
			if not c is Dictionary or word(c,"title")=="" or not fits(word(c,"only")): continue
			var names=c.get("labels")
			if not names is Array or names.size()!=2: names=["Было","Стало"]
			cards.append({"title":word(c,"title"),"text":word(c,"text"),"check":word(c,"check"),"image":word(c,"image"),"before":word(c,"before"),"labels":[str(names[0]),str(names[1])],"wide":c.get("wide") is bool and c.wide,"word":word(c,"word"),"split":clampf(c.split,.05,.95) if c.get("split") is float else .5})
		if cards.is_empty() or word(r,"id")=="": continue
		list.append({"build":Build.of(word(r,"id")),"id":word(r,"id"),"date":word(r,"date"),"title":word(r,"title"),"cards":cards})
	return list
# "only": a card that is true of some builds: "own" our own tanks stand in the game, "old" those of the reference game do, "t1" the game stops
# at T1, "t3" all three levels are open.
static func fits(only:String)->bool:
	match only:
		"own": return Tank.own_models
		"old": return not Tank.own_models
		"t1": return load("res://rts/ui/feed.gd").ceiling()<2
		"t3": return load("res://rts/ui/feed.gd").ceiling()>=3
	return true
static func word(q:Dictionary,key:String)->String: return q[key].strip_edges() if q.get(key) is String else ""

# The ids the player has not opened yet. seen is what the profile remembers; an unknown one means only the newest is new.
static func unseen(list:Array,seen:String)->Array:
	if list.is_empty(): return []
	var at=-1
	for i in list.size(): if list[i].id==seen: at=i
	return list.slice(0,at if at>=0 else 1).map(func(r): return r.id)

# Is there such a picture, whole. A torn jpg is known by its ends, before the decoder has a chance to complain.
static func good(name:String)->bool:
	if name=="": return false
	if not sound_.has(name):
		var f=FileAccess.open(home+name.get_file(),FileAccess.READ)
		var yes=f!=null and f.get_length()>256
		if yes:
			yes=f.get_8()==0xFF and f.get_8()==0xD8
			f.seek(f.get_length()-2)
			yes=yes and f.get_8()==0xFF and f.get_8()==0xD9
		sound_[name]=yes
	return sound_[name]
# The picture, or null while it is still being unpacked beside the game: the window opens without a hitch.
static func picture(name:String)->Texture2D:
	if not good(name): return null
	if pictures.has(name): return pictures[name]
	if not tasks.has(name):
		var box=[null]
		var path=home+name.get_file()
		tasks[name]=[WorkerThreadPool.add_task(func(): box[0]=unpack(path)),box]
	elif WorkerThreadPool.is_task_completed(tasks[name][0]):
		WorkerThreadPool.wait_for_task_completion(tasks[name][0])
		var im=tasks[name][1][0]
		tasks.erase(name)
		pictures[name]=ImageTexture.create_from_image(im) if im else null
		return pictures[name]
	return null
static func unpack(path:String)->Image:
	var im=Image.new()
	if im.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path))!=OK or im.is_empty(): return null
	im.generate_mipmaps()
	return im
static func forget():
	for name in tasks: WorkerThreadPool.wait_for_task_completion(tasks[name][0])
	tasks.clear()
	pictures.clear()
	sound_.clear()
