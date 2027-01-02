extends RefCounted
# The file of a replay (brief 413): read and write. A file is data and nothing else: no objects, no scripts are ever loaded
# from it (bytes_to_var refuses objects), a broken or foreign one gives words, not a crash.
#   "R4E1" | u32 version | u32 length of the header | header (var_to_bytes of a Dictionary)
#   then records: u8 kind (1 a piece of the match, 2 the end) | u32 raw length | u32 packed length | 16 bytes md5 | zstd
# A piece is written every half minute of the match: a game that was cut off leaves a file that still plays.
const MAGIC="R4E1"
const Log=preload("res://rts/replay/log.gd")
const VERSION=1
const PIECE=1
const FOOT=2
const FRAME=.2                       # seconds of the match between two looks
const MOST_RAW=32*1024*1024          # no piece is larger, unpacked
const MOST_HEAD=256*1024
const MOST_FILE=128*1024*1024
const FIELDS=13                      # numbers kept for a machine, see recorder.gd
static var DIR:String=folder()      # the folder of the replays, see folder()
const AUTO="партия_"                 # files the game makes by itself; only these are ever thrown away
const KEEP=20

static func digest(bytes:PackedByteArray)->PackedByteArray:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(bytes)
	return h.finish()

# ---------- writing ----------
static func write_head(f:FileAccess,head:Dictionary):
	var bytes:=var_to_bytes(head)
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_32(VERSION)
	f.store_32(bytes.size())
	f.store_buffer(bytes)
	f.flush()

static func append(f:FileAccess,kind:int,what:Dictionary):
	var raw:=var_to_bytes(what)
	var packed:=raw.compress(FileAccess.COMPRESSION_ZSTD)
	f.store_8(kind)
	f.store_32(raw.size())
	f.store_32(packed.size())
	f.store_buffer(digest(packed))
	f.store_buffer(packed)
	f.flush()

# ---------- reading ----------
# {"error":words} or {"head":..,"pieces":[..],"foot":{} or ..,"cut":true when the end is damaged or missing}.
# light: the pieces are skipped, for the list of the menu.
static func read(path:String,light:=false)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null: return {"error":"Файл не открылся"}
	var size:=f.get_length()
	if size>MOST_FILE: return {"error":"Файл слишком большой для повтора"}
	if size<12 or f.get_buffer(4)!=MAGIC.to_ascii_buffer(): return {"error":"Это не повтор «4 элементов»"}
	var version:=f.get_32()
	if version!=VERSION: return {"error":"Повтор другой версии (%d, эта игра читает %d)"%[version,VERSION]}
	var length:=f.get_32()
	if length<8 or length>MOST_HEAD or f.get_position()+length>size: return {"error":"Повтор повреждён: не читается заголовок"}
	var head=bytes_to_var(f.get_buffer(length))
	if not head is Dictionary or not sound_head(head): return {"error":"Повтор повреждён: не читается заголовок"}
	var out={"head":head,"pieces":[],"foot":{},"cut":true}
	while f.get_position()+25<=size:
		var kind:=f.get_8()
		var raw:=f.get_32()
		var packed:=f.get_32()
		var mark:=f.get_buffer(16)
		if not kind in [PIECE,FOOT] or raw<4 or raw>MOST_RAW or packed<1 or f.get_position()+packed>size: break
		if light and kind==PIECE:
			f.seek(f.get_position()+packed)
			continue
		var bytes:=f.get_buffer(packed)
		if digest(bytes)!=mark: break
		var plain:=bytes.decompress(raw,FileAccess.COMPRESSION_ZSTD)
		if plain.size()!=raw: break
		var what=bytes_to_var(plain)
		if not what is Dictionary: break
		if kind==PIECE: out.pieces.append(what)
		else:
			if not sound_foot(what): break
			out.foot=what
			out.cut=false
			break
	return out

static func sound_head(h:Dictionary)->bool:
	for k in ["map","mode","date","who","commit","build","rules"]: if not h.get(k) is String: return false
	if not h.get("seed") is int or not h.get("sides") is Array or h.sides.is_empty() or h.sides.size()>8: return false
	for q in h.sides:
		if not q is Dictionary or not q.get("faction") in ["cyan","green","yellow","purple"]: return false
		if not q.get("hq") is int or not q.get("ally") is int: return false
		if not q.get("who") is String: return false
	return true
static func sound_foot(q:Dictionary)->bool:
	return q.get("winner") is int and q.get("length") is float and q.get("tiers") is Array and q.get("tanks") is Array

# ---------- numbers ----------
static func put_uint(out:PackedByteArray,v:int):
	while v>=128:
		out.append((v&127)|128)
		v>>=7
	out.append(v)
static func zig(v:int)->int: return v<<1 if v>=0 else ((-v)<<1)-1
static func zag(v:int)->int: return (v>>1)^-(v&1)

# ---------- the folder ----------
# The owner's own matches: the last KEEP stay. Files under another name (bots, sent by somebody) are never touched.
# The folder of the user of the game. The owner's copy keeps that under play/user (play/onelabel.ps1): there it is play/user/replays.
static func folder()->String:
	var at:=OS.get_user_data_dir().replace("\\","/")
	var i:=at.to_lower().find("/play/user/roaming/")
	return at.left(i)+"/play/user/replays" if i>=0 else "user://replays"

# A replay and its journal go together (417). A match the owner has marked is never thrown away.
static func prune(dir:String=DIR,keep:=KEEP,marked:=marked_files()):
	var names:=Array(DirAccess.get_files_at(dir)).filter(func(n): return n.begins_with(AUTO) and n.ends_with(".r4e") and not marked.has(n))
	names.sort()
	while names.size()>keep:
		var gone:String=names.pop_front()
		DirAccess.remove_absolute(dir.path_join(gone))
		DirAccess.remove_absolute(Log.beside(dir.path_join(gone)))
		DirAccess.remove_absolute(preload("res://rts/replay/minds.gd").beside(dir.path_join(gone)))
static func marked_files()->Dictionary:
	var out:={}
	var root:String=load("res://rts/replay/notes.gd").folder()      # loaded, not preloaded: notes.gd preloads this file
	if not DirAccess.dir_exists_absolute(root): return out
	for d in DirAccess.get_directories_at(root):
		var file:=root.path_join(d).path_join("повтор.json")
		if not FileAccess.file_exists(file): continue
		var q=JSON.parse_string(FileAccess.get_file_as_string(file))
		if q is Dictionary: out[str(q.get("file",""))]=true
	return out
