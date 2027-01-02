extends Node
# "Count it fast" (brief 417): a match of bots is counted with no picture in a second process of this very game, at full
# speed, and becomes a replay with its journal. The game goes on meanwhile. Only the starting, the watching over and the
# stopping live here; the match itself is rts/replay/quick_run.gd. Whoever shows it reads state, minute, wall, message.
signal changed
const Tape=preload("res://rts/replay/tape.gd")
const Recorder=preload("res://rts/replay/recorder.gd")
const LOOK=.4
const SILENT=180.            # seconds without a word of the other process

var state:=""                # "" none | "running" | "done" | "failed"
var minute:=0.
var wall:=0.
var message:=""
var replay:=""
var result:={}
var pid:=-1
var dir:=""
var started:=0
var heard:=0
var looked:=0
var seen:=""

func _init():
	process_mode=Node.PROCESS_MODE_ALWAYS

# job: {map, sides, levels, rules, day, seed}; "limit" and "journal" may be set too, new fields pass through.
func start(job:Dictionary)->bool:
	if state=="running": return false
	var stamp:String=Recorder.stamp()
	dir=OS.get_user_data_dir().path_join("quick/"+stamp)
	replay=ProjectSettings.globalize_path(Tape.DIR).path_join(Tape.AUTO+stamp+"_счёт.r4e")
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.make_dir_recursive_absolute(replay.get_base_dir())
	var full:=job.duplicate(true)
	full.replay=replay
	var f:=FileAccess.open(dir.path_join("job.json"),FileAccess.WRITE)
	if f==null: return fail("Не записалось задание")
	f.store_string(JSON.stringify(full))
	f.close()
	beat()
	var args:=["--headless","--no-header","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),
		"--log-file",dir.path_join("child.log"),"--script","rts/replay/quick_run.gd","--",dir]
	pid=OS.create_process(OS.get_executable_path(),args)
	if pid<0: return fail("Не запустился второй процесс игры")
	state="running"
	minute=0.
	wall=0.
	message=""
	result={}
	seen=""
	started=Time.get_ticks_msec()
	heard=started
	changed.emit()
	return true

func beat():
	var f:=FileAccess.open(dir.path_join("beat"),FileAccess.WRITE)
	if f: f.store_string(str(Time.get_ticks_msec()))

func fail(words:String)->bool:
	kill()
	state="failed"
	message=words
	changed.emit()
	return false
func kill():
	if pid>0 and OS.is_process_running(pid): OS.kill(pid)
	pid=-1

# The owner's "Отменить": the process is put down and what it had written goes.
func cancel():
	if state!="running": return
	kill()
	for path in [replay,preload("res://rts/replay/log.gd").beside(replay),preload("res://rts/replay/minds.gd").beside(replay)]: DirAccess.remove_absolute(path)
	sweep()
	state=""
	changed.emit()
func sweep():
	if dir=="" or not DirAccess.dir_exists_absolute(dir): return
	for name_ in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(name_))
	DirAccess.remove_absolute(dir)

func error_of_log()->String:
	var text:=FileAccess.get_file_as_string(dir.path_join("child.log"))
	var i:=text.find("SCRIPT ERROR")
	return "" if i<0 else text.substr(i).get_slice("\n",0)

func _process(_dt):
	# by real seconds, whatever the speed of the match on the screen
	var now:=Time.get_ticks_msec()
	if state!="running" or now-looked<LOOK*1000.: return
	looked=now
	beat()
	wall=(now-started)/1000.
	var alive:=OS.is_process_running(pid)
	var text:=FileAccess.get_file_as_string(dir.path_join("status.json"))
	var q=JSON.parse_string(text) if text!="" else null
	if q is Dictionary:
		if text!=seen:
			seen=text
			heard=now
		minute=float(q.get("minute",0.))
	var error:=error_of_log()
	if error!="": fail("Ошибка счёта: "+error)
	elif q is Dictionary and q.get("state")=="done":
		result=q
		minute=float(q.minute)
		state="done"
		pid=-1            # it leaves by itself
		sweep()
	elif q is Dictionary and q.get("state")=="failed": fail(str(q.get("message","Счёт не удался")))
	elif not alive: fail("Счёт оборвался: второй процесс закрылся сам")
	elif now-heard>SILENT*1000.: fail("Счёт молчит %d секунд, остановлен"%int(SILENT))
	changed.emit()

func _exit_tree(): kill()

# The match counted, opened as any replay; words when it cannot be.
func watch(shell)->String:
	if state!="done": return "Ещё не посчитано"
	var film=preload("res://rts/replay/film.gd").new()
	var error:String=film.load_file(replay)
	if error!="": return error
	shell.watch_replay(film)
	return ""
