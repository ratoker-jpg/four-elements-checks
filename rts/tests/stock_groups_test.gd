extends "res://rts/tests/kit.gd"
# Start contracts only: compare R2 with and without the candidate, then K4, and missing/tied groups.
const Rules=preload("res://rts/rules.gd")
var original:Dictionary

func _initialize(): go.call_deferred()

func profile(name:String)->Dictionary:
	var r=original.duplicate(true)
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://rts/balance/"+name+".json"))
	var error=Rules.merge(r,data,"")
	ok(name+" overlay fits rules.json",error=="",error)
	return r

func banks()->Array:
	return sim.purses.map(func(p): return [p.minerals,p.elements,p.stock,p.income,p.mined,p.brought,p.converted])

# Independent test geometry: nearest active HQ at start; exact ties favor the first valid team.
func assignment(d)->Array:
	var owner=-1
	var far=INF
	for team in sim.bases.size():
		var b=hq(team)
		if b==null or not b.alive or sim.lost[team]: continue
		var distance:float=d.at.distance_to(b.at)
		if distance<far:
			far=distance
			owner=team
	return [owner,"home" if far<60. else ("near" if far<80. else "far")]

func stocks()->Array:
	var out=[]
	for team in sim.bases.size(): out.append({"home":0.,"near":0.,"far":0.,"n_home":0,"n_near":0,"n_far":0})
	for d in works.deposits.list:
		if d.endless: continue
		var a=assignment(d)
		if a[0]<0: continue
		out[a[0]][a[1]]+=float(d.full)
		out[a[0]]["n_"+a[1]]+=1
	return out

func stock_snapshot()->Array:
	return works.deposits.list.map(func(d): return [d.at,d.full,d.left,d.dead,d.get("stock_team",-1),d.get("stock_group","")])

func check_grouped(label:String,old_counts:Array):
	var dep=works.deposits
	ok(label+": active grouping was applied at start",dep.stock_grouped and dep.stock_groups_on())
	var data=stocks()
	for team in data.size():
		var s=data[team]
		print("STOCK ",label," seat ",team," ",JSON.stringify(s))
		ok(label+" seat %d: exactly 1920 / 1920 / 2400"%team,absf(s.home-1920.)<.000001 and absf(s.near-1920.)<.000001 and absf(s.far-2400.)<.000001,str(s))
		ok(label+" seat %d: grouping creates no deposits"%team,s.n_home==old_counts[team].n_home and s.n_near==old_counts[team].n_near and s.n_far==old_counts[team].n_far)
	var finite=dep.list.filter(func(d): return not d.endless)
	ok(label+": nearest valid HQ and correct zone",finite.all(func(d):
		var a=assignment(d)
		return d.get("stock_team",-1)==a[0] and d.get("stock_group","")==a[1]))
	ok(label+": full and left initialized identically",finite.all(func(d): return is_equal_approx(d.full,d.left) and d.full>0.))
	ok(label+": infinity untouched",dep.list.filter(func(d): return d.endless).all(func(d): return d.full==0. and d.left==0. and not d.has("stock_team") and not d.has("stock_group") and not d.dead))

func go():
	await stage()
	original=Rules.all()
	ok("default stock group subflag is OFF",not original.economy.r2.stock_groups.on)
	var r2=profile("r2")
	var r2_new=profile("r2_stock_groups_candidate")
	var k4=profile("k4")
	var k4_new=profile("k4_stock_groups_candidate")
	# Grouping OFF under the original R2 profile.
	Rules.all_=r2.duplicate(true)
	open("duel")
	var legacy=stocks()
	var bank=banks()
	print("STOCK legacy R2 ",JSON.stringify(legacy))
	ok("legacy R2: only home normalized, outer ore retains class stocks",not works.deposits.stock_grouped and legacy.all(func(s): return absf(s.home-1920.)<.000001 and s.near>1920. and s.far>2400.))
	ok("legacy: no new group metadata",works.deposits.list.all(func(d): return not d.has("stock_team") and not d.has("stock_group")))
	var legacy_snap=stock_snapshot()
	await close()
	# The subflag alone must not alter a non-R2 match. Same map and home target.
	Rules.all_=r2_new.duplicate(true)
	Rules.all_.economy.r2.on=false
	open("duel")
	ok("R2 OFF vetoes group flag, exact deposit snapshot unchanged",not works.deposits.stock_grouped and stock_snapshot()==legacy_snap)
	await close()
	# Enabled at real start, not a re-scaling after mining begins.
	Rules.all_=r2_new.duplicate(true)
	open("duel")
	check_grouped("R2",legacy)
	ok("the R2 grouping created no purse minerals, elements, raw or income",banks()==bank)
	var dep=works.deposits
	var d=dep.list.filter(func(x): return x.get("stock_team",-1)==0 and x.get("stock_group","")=="far")[0]
	var before:float=d.left
	var took:float=dep.take(d,minf(20.,before*.5))
	ok("normal finite extraction still subtracts only extracted raw",took>0. and is_equal_approx(d.left,before-took) and banks()==bank)
	var saved=stock_snapshot()
	dep.stock_home()
	ok("repeat call cannot reset partly mined ore or reassign groups",stock_snapshot()==saved)
	sim.hurt(hq(0),hq(0).hp_left)
	ok("fixture: first headquarters lost",sim.lost[0])
	dep.stock_home()
	ok("lost HQ cannot reassign or refill any finite deposit",stock_snapshot()==saved)
	await close()
	# Verify K4 as its own rules candidate, not an R2 production comparison.
	Rules.all_=k4.duplicate(true)
	open("duel")
	var k4_bank=banks()
	await close()
	Rules.all_=k4_new.duplicate(true)
	open("duel")
	check_grouped("K4",legacy)
	ok("K4 candidate grouping alone gives no free purse resources",banks()==k4_bank)
	await close()
	# Missing zones and an exact tie are a tiny synthetic grouping fixture; no map asset is changed.
	Rules.all_=r2.duplicate(true)
	open("duel")
	dep=works.deposits
	var all=dep.list
	var home=all.filter(func(x): return not x.endless and x.at.distance_to(hq(0).at)<60.)[0]
	var tie=all.filter(func(x): return not x.endless and x!=home)[0]
	var centre=all.filter(func(x): return x.endless)[0]
	var tie_at=tie.at
	tie.at=(hq(0).at+hq(1).at)*.5
	dep.list=[home,tie,centre]
	var empty_bank=banks()
	dep.cfg.r2.stock_groups.on=true
	dep.stock_home()
	ok("equal distance resolves once to lowest valid seat",tie.stock_team==0 and tie.stock_group=="far" and is_equal_approx(tie.full,2400.))
	ok("absent near and opposite groups create nothing",dep.list.size()==3 and is_equal_approx(home.full,1920.) and is_equal_approx(home.left,1920.) and centre.full==0. and centre.left==0. and banks()==empty_bank)
	tie.at=tie_at
	dep.list=all
	await close()
	Rules.all_=original
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
