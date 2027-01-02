extends SceneTree
# Brief 424: the numbers of the board of a replay as rows of JSON, for rts/tests/story_check.py which counts the same from
# the journal by itself. No picture.
#   godot --headless --path . --script rts/tests/story_rows.gd -- <replay> [second second ..]
const Film=preload("res://rts/replay/film.gd")
const Story=preload("res://rts/replay/story.gd")
const Rules=preload("res://rts/rules.gd")
func _initialize():
	var args=OS.get_cmdline_user_args()
	var t0:=Time.get_ticks_usec()
	var film=Film.new()
	var error:String=film.load_file(args[0])
	if error!="":
		print("BAD ",error)
		quit(1)
		return
	preload("res://rts/rules_mode.gd").use(str(film.head.rules))
	film.find_marks()
	var t1:=Time.get_ticks_usec()
	var s=Story.new(film,Rules.all().economy)
	print("INFO film %d ms, story %d ms, length %.1f s, shots %d, exact %s, by log %s, rough income %s, rate %.1f"%[(t1-t0)/1000,(Time.get_ticks_usec()-t1)/1000,film.length/1000.,film.shots.size(),film.exact,s.by_log,s.rough_income,s.worth.rate])
	var at:=Array(args).slice(1).map(func(x): return x.to_float())
	if at.is_empty(): for k in [.15,.35,.5,.75,1.]: at.append(floorf(film.length/1000.*k))
	for sec in at:
		var i:int=s.second(sec*1000.)
		for n in s.teams:
			print("ROW ",JSON.stringify({"t":sec,"team":n,"army":snappedf(s.army[n][i],.1),"minerals":s.iron[n][i],"elements":snappedf(s.green[n][i],.01),"tanks":s.tanks[n][i],"lost":snappedf(s.lost[n][i],.1),"killed":s.killed[n][i] if s.killed[n]!=null else null,"diggers":s.diggers[n][i],"income":snappedf(s.income[n][i],.1)}))
	if not s.rough_income:      # how far the income reckoned from the purse is from the true one
		var rough:Array=s.earnings(true)
		for n in s.teams:
			var sum:=0.
			var off:=0.
			for i in range(60,s.count):
				sum+=s.income[n][i]
				off+=rough[n][i]-s.income[n][i]
			print("ROUGH side %d true %.0f a minute, from the purse %.0f"%[n,sum/(s.count-60.),(sum+off)/(s.count-60.)])
	if film.exact:              # the feats out of the journal against those the record itself keeps
		film.exact=false
		var l=Story.new(film,Rules.all().economy)
		film.exact=true
		if l.by_log:
			var apart:=[]
			var total:=[0,0,0.,0.]
			for id in s.feats.keys()+l.feats.keys().filter(func(x): return not s.feats.has(x)):
				var a:Dictionary=s.feats.get(id,{"kills":[],"dealt":[]})
				var b:Dictionary=l.feats.get(id,{"kills":[],"dealt":[]})
				var da:float=a.dealt[-1][1] if a.dealt else 0.
				var db:float=b.dealt[-1][1] if b.dealt else 0.
				total=[total[0]+a.kills.size(),total[1]+b.kills.size(),total[2]+da,total[3]+db]
				if a.kills.size()!=b.kills.size() or absf(da-db)>maxf(5.,da*.05): apart.append([id,a.kills.size(),b.kills.size(),roundi(da),roundi(db)])
			print("FEATS record: kills %d, harm %.0f; journal: kills %d, harm %.0f; tanks that differ %d of %d %s"%[total[0],total[2],total[1],total[3],apart.size(),s.feats.size(),apart.slice(0,6)])
	for m in range(0,int(film.length/1000.),60):
		var q:Dictionary=s.lead(m*1000.)
		print("LEAD %d:00 %s ahead %s by %.0f since %d"%[m/60,range(s.teams).map(func(n): return roundi(s.army[n][m])),q.camp if not q.even else "even",q.by,q.since])
	for i in film.pads:
		print("PADS object %d, rows %d, now %s"%[i,film.pads[i].size(),film.pad_at(i,film.length)])
	var truth:=OS.get_environment("RTS_PADS")          # the output of record_same.gd of the same match
	if truth!="":
		var n:=0
		var bad:=0
		for row in FileAccess.get_file_as_string(truth).split("\n"):
			if not row.begins_with("PAD "): continue
			var w:=row.split(" ")
			var got:Array=film.pad_at(w[2].to_int(),roundi(w[1].to_float()*1000.)+120)      # a look comes every fifth of a second
			n+=1
			if "'%s'"%got[0]!=w[3] or got[1]!=w[5].to_int() or absf(got[4]-w[9].to_float())>1.2:
				bad+=1
				print("BAD PAD ",row," record ",got)
		print("PADS compared %d, BAD %d"%[n,bad])
	for m in film.marks: if m[1]=="pad": print("PADS %s %s"%[clock(m[0]),m[3]])
	for key in film.buffs: print("PADS buff %s %s"%[key,film.buffs[key]])
	for q in s.fights: print("FIGHT %s-%s lost %s tanks %s"%[clock(q.from),clock(q.to),q.lost.map(func(x): return roundi(x)),q.tanks])
	for q in s.best(film.length): print("BEST ",JSON.stringify(q))
	for sec in at.slice(0,3): print("DOING %d "%sec,JSON.stringify(s.doing(sec*1000.)))
	quit()
static func clock(ms:int)->String: return "%d:%02d"%[ms/60000,ms/1000%60]
