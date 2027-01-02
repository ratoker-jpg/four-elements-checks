"""The organizer's side of the tournament. Run it from the game's folder, through scripts/coord/heavy_wait.sh.

    python rts/tournament/arbiter.py submit D:\\Arena\\opus          keep the version in submit/ as the next one
    python rts/tournament/arbiter.py match D:\\Arena\\opus           play what submit/request.json asks for
    python rts/tournament/arbiter.py duel D:\\Arena\\opus D:\\Arena\\astra [--round 1 | --pairs 1]
    python rts/tournament/arbiter.py exchange D:\\Arena\\opus D:\\Arena\\astra --round 1    each gets the other's version of that round as "partner"
    python rts/tournament/arbiter.py stage after1                                        the step the training matches belong to
    python rts/tournament/arbiter.py play <side0> <side1> <seed> <out>      one bare match
    python rts/tournament/arbiter.py score D:\\Arena\\opus
    python rts/tournament/arbiter.py exam D:\\Arena\\opus height [--seat 1]      the organizer's exam, against the mannequin
    python rts/tournament/arbiter.py show 7                      the replay of match 7 into the owner's "Повторы"
    python rts/tournament/arbiter.py github on                   matches of `match` and `duel` are played on GitHub (off, status)

A side of `play`: easy, medium, hard or a bot file. Versions, the count of matches, full journals and the meta live in
_organizer next to the participants' folders, never inside one. A participant gets only his own side of a match, and of
his partner's version only the playing of it: its code, thoughts and record stay with the organizer.
RTS_GODOT: the Godot executable. The positions of the exam are rts/tournament/scenarios: they never go to a participant.
"""
import argparse, colorsys, json, os, random, re, shutil, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import emblem, sandbox, version  # noqa: E402
try:
    import meta  # noqa: E402
except ImportError:      # the snapshot on GitHub carries the programs of a match only: no meta is kept there
    meta = None

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

GODOT = r"D:\Games\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
OURS = ("easy", "medium", "hard")
REFUSED, FAILED = 4, 3      # exit codes: the participant's request was refused; the arena itself broke
# The plan of the tournament: counted training matches of each step, and the pairs of matches of each round (places change
# in a pair, every match has its own seed). The step a folder is on is the organizer's: _organizer/stage.json.
PLAN = {"training": {"start": 20, "after1": 10, "after2": 10}, "pairs": {1: 3, 2: 3, 3: 10}}
BUDGET = PLAN["training"]
TRAINED = ("mannequin", "hard")      # the opponents anyone may ask for, besides his own versions, sparring and partner
ARENA = os.environ.get("RTS_ARENA", r"D:\Arena")
REPLAYS = os.environ.get("RTS_REPLAYS", r"D:\RTS-2026\play\user\replays")      # the folder of the owner's game
CI = os.environ.get("RTS_CI", r"D:\RTS-2026\scripts\ci")      # tour_send.py: the way to GitHub


class ArenaFailure(Exception):
    pass


def load(path, default=None):
    if not os.path.isfile(path):
        return default
    with open(path, encoding="utf-8-sig") as f:
        return json.load(f)


def save(path, value):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(value, f, ensure_ascii=False, indent=1)


def inside(path, root):
    path, root = os.path.normcase(os.path.realpath(path)), os.path.normcase(os.path.realpath(root))
    return path.startswith(root + os.sep)


def house(folder):
    """Where the organizer keeps what belongs to one participant."""
    folder = os.path.abspath(folder)
    path = os.path.join(os.path.dirname(folder), "_organizer", os.path.basename(folder))
    os.makedirs(path, exist_ok=True)
    return path


def versions(folder):
    path = os.path.join(house(folder), "versions")
    os.makedirs(path, exist_ok=True)
    return sorted(int(n) for n in os.listdir(path) if n.isdigit())


def version_dir(folder, n):
    return os.path.join(house(folder), "versions", str(n))


def organizer_of(folder):
    return os.path.dirname(house(folder))


def stage_of(folder):
    got = load(os.path.join(organizer_of(folder), "stage.json"), {}).get("stage", "start")
    return got if got in BUDGET else "start"


def set_stage(name):
    if name not in BUDGET:
        sys.exit("этап: " + ", ".join(BUDGET))
    os.makedirs(os.path.join(ARENA, "_organizer"), exist_ok=True)
    save(os.path.join(ARENA, "_organizer", "stage.json"), {"stage": name})
    print("этап:", name, "зачётных учебных матчей:", BUDGET[name])


def exchange(a, b, number):
    """Each participant gets the version the other played round `number` with, as a partner to play against."""
    rounds = [r for r in load(os.path.join(organizer_of(a), "rounds.json"), []) if r["round"] == number]
    if not rounds:
        sys.exit("раунд %d ещё не сыгран" % number)
    played = rounds[-1]["versions"]
    for me, other in ((a, b), (b, a)):
        who = os.path.basename(os.path.abspath(other))
        save(os.path.join(house(me), "partner.json"), {"who": who, "version": played[who], "round": number})
        print("партнёр для", os.path.basename(os.path.abspath(me)), ":", who, "версия", played[who])


def partner(folder):
    """The bot file of the partner: in the organizer's house of the other participant, never in this folder."""
    got = load(os.path.join(house(folder), "partner.json"))
    if not got or not str(got.get("who", "")).isalnum() or not isinstance(got.get("version"), int):
        sys.exit("соперника-партнёра пока нет: он появится после первого раунда")
    path = os.path.join(organizer_of(folder), got["who"], "versions", str(got["version"]), "bot.py")
    if not os.path.isfile(path):
        sys.exit("версия партнёра пропала: сообщи организатору")
    return path


def submit(folder):
    src = os.path.join(folder, "submit")
    bot = os.path.join(src, "bot.py")
    for name in ("bot.py", "faction.json", "emblem.svg"):
        path = os.path.join(src, name)
        if not os.path.isfile(path) or not inside(path, folder):
            sys.exit("нет файла submit/" + name)
    with open(bot, "rb") as f:
        source = f.read()
    try:
        sandbox.Machine(1).load(source.decode("utf-8-sig"))
    except (SyntaxError, ValueError, sandbox.BotError) as e:
        sys.exit("бот не разбирается: %s" % e)
    with open(os.path.join(src, "emblem.svg"), "rb") as f:
        wrong = emblem.problem(f.read())
    if wrong:
        sys.exit("эмблема: " + wrong)
    faction = load(os.path.join(src, "faction.json"))
    if not isinstance(faction, dict) or not all(isinstance(faction.get(k), str) and faction[k] for k in ("name", "color", "color2")):
        sys.exit("faction.json: нужны name, color и color2")
    for k in ("color", "color2"):
        if rgb(faction[k]) is None:
            sys.exit("faction.json: %s должен быть вида #rrggbb" % k)
    n = (versions(folder) or [0])[-1] + 1
    os.makedirs(version_dir(folder, n))
    for name in ("bot.py", "faction.json", "emblem.svg"):
        shutil.copy(os.path.join(src, name), version_dir(folder, n))
    built = load(os.path.join(house(folder), "built.json"), {})
    save(os.path.join(version_dir(folder, n), "built.json"), built)
    if built.get("hash") != version.version()["hash"]:
        print("ВНИМАНИЕ: папка собрана под другие правила, пересобери её (build.py)")
    print("принята версия", n)
    return n


def rgb(text):
    text = text.strip().lstrip("#")
    if len(text) != 6 or any(c not in "0123456789abcdefABCDEF" for c in text):
        return None
    return tuple(int(text[i:i + 2], 16) / 255 for i in (0, 2, 4))


def alike(a, b):
    ha, hb = colorsys.rgb_to_hsv(*a), colorsys.rgb_to_hsv(*b)
    hue = min(abs(ha[0] - hb[0]), 1 - abs(ha[0] - hb[0]))
    return hue < 0.08 and abs(ha[2] - hb[2]) < 0.35 or sum((x - y) ** 2 for x, y in zip(a, b)) < 0.06


def colours(factions, seed):
    """Two alike colours: by lot one of the two takes his spare one."""
    out = [f.get("color", "") for f in factions]
    if all(rgb(c) for c in out) and alike(rgb(out[0]), rgb(out[1])):
        second = random.Random(seed).randrange(2)
        out[second] = factions[second].get("color2", out[second])
    return out


def label(side):
    """The name of a side in the replay and its journal."""
    if side in OURS:
        return side
    parts = side.replace("\\", "/").split("/")
    if "versions" in parts and parts.index("versions") >= 1:
        return "%s v%s" % (parts[parts.index("versions") - 1], parts[parts.index("versions") + 1])
    return "mannequin" if "mannequin" in parts else os.path.splitext(parts[-1])[0]


def show(number, name=""):
    """Put the replay of a match of _organizer/matches into the owner's game (menu "Повторы")."""
    source = number if os.path.isdir(number) else os.path.join(ARENA, "_organizer", "matches", "%04d" % int(number))
    result = load(os.path.join(source, "result.json"))
    os.makedirs(REPLAYS, exist_ok=True)
    stem = "турнир_%s_%s" % (os.path.basename(os.path.normpath(source)), name or "_против_".join(result.get("names", [])).replace(" ", "-"))
    stem = "".join(c for c in stem if c.isalnum() or c in "_-")
    for ours, theirs in (("match.r4e", ".r4e"), ("match.журнал.txt", ".журнал.txt")):
        if os.path.isfile(os.path.join(source, ours)):
            shutil.copy(os.path.join(source, ours), os.path.join(REPLAYS, stem + theirs))
    print("повтор для меню «Повторы»:", os.path.join(REPLAYS, stem + ".r4e"))


# The owner plays on this PC: a match is not started over their game, and one it spoiled is played again. Every run of
# ours is headless or off the screen, so any other Godot is theirs; play_guard.ps1 says the same of their other games.
OUR_RUN = re.compile(r"--headless|--audio-driver Dummy|-4000")
QUIET = r"D:\Temp\rts\QUIET"
LATE = ("превышено время хода", "процесс бота упал", "процесс бота не отвечает")      # what a crowded PC does to a match


def owner_plays():
    if os.name != "nt":
        return False
    try:
        with open(QUIET, encoding="utf-8", errors="replace") as f:
            if f.read().lstrip("\ufeff").startswith("play_guard"):
                return True
    except OSError:
        pass
    try:
        out = subprocess.run(["powershell", "-NoProfile", "-Command",
                              "Get-CimInstance Win32_Process -Filter \"name like 'godot%'\" | ForEach-Object CommandLine"],
                             capture_output=True, text=True, errors="replace", timeout=30, creationflags=0x08000000).stdout
    except (OSError, subprocess.TimeoutExpired):
        return False
    return any(line.strip() and not OUR_RUN.search(line) for line in out.splitlines())


def organizer_note(words):
    """A line in the referee's journal, for the organizer only."""
    try:
        with open(os.path.join(ARENA, "_organizer", "referee.log"), "a", encoding="utf-8") as f:
            f.write(time.strftime("%d.%m %H:%M:%S ") + words + "\n")
    except OSError:
        pass


def wait_for_owner():
    said = False
    while owner_plays():
        if not said:
            organizer_note("ждёт: владелец играет, матч не начат")
            said = True
        time.sleep(20)
    if said:
        organizer_note("дальше: игра владельца закрыта")


def run_over_owner(args, **kw):
    """The run of a match; returns its code and whether the owner's game was open at any moment of it."""
    process = subprocess.Popen(args, **kw)
    seen = False
    while True:
        try:
            return process.wait(timeout=20), seen or owner_plays()
        except subprocess.TimeoutExpired:
            seen = seen or owner_plays()


def spoiled(out):
    for name in ("organizer.jsonl", "side0/record.jsonl", "side1/record.jsonl"):
        try:
            with open(os.path.join(out, name), encoding="utf-8", errors="replace") as f:
                if any(mark in line for line in f for mark in LATE):
                    return True
        except OSError:
            pass
    return False


def play(a, b, seed, out, labels=None):
    """One match. Returns the result of the organizer; raises SystemExit when the game itself failed."""
    os.makedirs(out, exist_ok=True)
    engine = os.environ.get("RTS_GODOT", GODOT)
    sides = [s if s in OURS else os.path.abspath(s).replace("\\", "/") for s in (a, b)]
    log = os.path.join(out, "engine.log")
    now = version.version()
    env = dict(os.environ, RTS_PYTHON=sys.executable, RTS_RULES_VERSION=json.dumps(now), RTS_LABELS=",".join(labels or [label(s) for s in sides]))
    for key in ("RTS_REPLAY", "RTS_JOURNAL"):
        env.pop(key, None)
    for attempt in range(4):
        wait_for_owner()
        began = time.time()
        with open(log, "w", encoding="utf-8", errors="replace") as f:
            code, over = run_over_owner([engine, "--headless", "--path", GAME, "--script", "rts/tournament/arena.gd", "--", sides[0], sides[1],
                                         str(seed), os.path.abspath(out).replace("\\", "/")], stdout=f, stderr=subprocess.STDOUT, env=env)
        with open(log, encoding="utf-8", errors="replace") as f:
            text = f.read()
        broken = code != 0 or "SCRIPT ERROR" in text or not os.path.isfile(os.path.join(out, "result.json")) or spoiled(out)
        if not (over and broken) or attempt == 3:
            break
        organizer_note("переигран: матч %s шёл поверх игры владельца и сорван" % os.path.basename(os.path.normpath(out)))
        shutil.rmtree(out)
        os.makedirs(out)
    return settle(sides, out, labels, code, round(time.time() - began, 1))


def settle(sides, out, labels=None, code=0, wall=None):
    """The folder of a played match taken into the books: checked, named, counted into the meta."""
    log = os.path.join(out, "engine.log")
    text = ""
    if os.path.isfile(log):
        with open(log, encoding="utf-8", errors="replace") as f:
            text = f.read()
    for line in [x for x in text.splitlines() if x.startswith(("END ", "BAD "))][-3:]:
        print(line)
    if "SCRIPT ERROR" in text or code or not os.path.isfile(os.path.join(out, "result.json")):
        at = text.find("SCRIPT ERROR")
        raise ArenaFailure("BAD матч не дошёл чисто (код %d), журнал %s\n%s" % (code, log, text[at:at + 600] if at >= 0 else ""))
    result = load(os.path.join(out, "result.json"))
    now = version.version()
    # a submitted bot knows the rules it was built under: a match on other rules says so
    stale = []
    for seat, side in enumerate(sides):
        built = load(os.path.join(os.path.dirname(side), "built.json")) if side not in OURS else None
        if built is not None and built.get("hash") != now["hash"]:
            stale.append(seat)
    if stale:
        print("ПОМЕТКА: бот места", stale, "собран под другие правила")
    result["stale_rules"] = stale
    if wall is not None:
        result["wall_total"] = wall
    times = load(os.path.join(out, "turn_times.json"))      # the longest turn of each bot, ms (the limit is wall_ms)
    if times:
        result["turn_times"] = times
    result["names"] = labels or [label(s) for s in sides]
    save(os.path.join(out, "result.json"), result)
    # the meta of strategies: beside the matches, in the organizer's house; a training position is not a match
    if meta and not os.environ.get("RTS_SCENARIO"):
        meta.add(result, os.path.basename(os.path.normpath(out)), os.environ.get("RTS_META_FILE") or os.path.join(ARENA, "_organizer", "meta", "meta.jsonl"))
    for seat in (0, 1):
        own = os.path.join(out, "side%d" % seat, "result.json")
        if os.path.isfile(own):
            mine = load(own)
            mine["built_for_other_rules"] = seat in stale
            save(own, mine)
    return result


# ---------- on GitHub (brief 447): the same folder of a match comes back, the participant sees no difference ----------
def switch_file():
    return os.path.join(ARENA, "_organizer", "github.json")


def github():
    return load(switch_file(), {}).get("on") is True


def tour():
    sys.path.insert(0, CI)
    import tour_send
    return tour_send


def committed():
    """The commit of the game's folder: GitHub gets what is committed, so nothing else may lie there changed."""
    git = lambda *a: subprocess.run(["git", "-C", GAME, *a], capture_output=True, text=True, check=True).stdout.strip()
    if git("status", "--porcelain", "--untracked-files=no"):
        raise ArenaFailure("BAD в папке игры есть незакоммиченное: на GitHub уехала бы другая игра, чем здесь")
    return git("rev-parse", "HEAD")


def land():
    return str(load(os.path.join(HERE, "limits.json"), {}).get("map", "duel"))


def send_out(games, seconds=None):
    """All matches at once, each on a machine of its own; their folders are filled. seconds: a short trial, not a match."""
    way = tour()
    matches = []
    for a, b, seed, out in games:
        sides = [s if s in OURS else os.path.abspath(s) for s in (a, b)]
        matches.append({"seed": seed, "sides": sides, "labels": [label(s.replace("\\", "/")) for s in sides], "out": out, "seconds": seconds})
    try:
        way.play(committed(), land(), version.version(), matches)
    except way.Lost as e:
        raise ArenaFailure("BAD матч на GitHub не сыгран и не засчитан: %s" % e)


def take_in(a, b, out):
    got = load(os.path.join(out, "status.json"), {})
    if not got.get("ok"):
        raise ArenaFailure("BAD матч на GitHub не дошёл чисто, папка %s\n%s" % (out, got.get("error", "")[-1500:]))
    return settle([s if s in OURS else os.path.abspath(s).replace("\\", "/") for s in (a, b)], out)


def play_all(games):
    """games: (side0, side1, seed, out), one by one. Here each is played as it comes; on GitHub all are sent at once
    and then taken in one by one: a result that never came raises before the first of them is counted."""
    if not github():
        for game in games:
            yield play(*game)
        return
    games = list(games)
    send_out(games)
    for a, b, _, out in games:
        yield take_in(a, b, out)


def hand_over(match_dir, seat, folder, extra):
    """The own side of a match into the participant's folder, and nothing else."""
    target = os.path.join(folder, "results", os.path.basename(match_dir))
    os.makedirs(os.path.join(folder, "results"), exist_ok=True)
    if not inside(os.path.join(folder, "results"), folder):
        sys.exit("папка results ведёт наружу")
    os.makedirs(target, exist_ok=True)
    side = os.path.join(match_dir, "side%d" % seat)
    for name in ("record.jsonl", "result.json"):
        shutil.copy(os.path.join(side, name), target)
    mine = load(os.path.join(target, "result.json"))
    mine.update(extra)
    save(os.path.join(target, "result.json"), mine)
    return target


def new_match_dir(folder):
    root = os.path.join(os.path.dirname(os.path.abspath(folder)), "_organizer", "matches")
    os.makedirs(root, exist_ok=True)
    while True:      # two participants' matches may be numbered at the same moment
        n = 1 + max([int(x) for x in os.listdir(root) if x.isdigit()] or [0])
        try:
            os.makedirs(os.path.join(root, "%04d" % n))
            return os.path.join(root, "%04d" % n), n
        except FileExistsError:
            pass


def opponent(folder, name):
    if name == "hard":
        return name
    if name == "mannequin":
        return os.path.join(HERE, "mannequin", "bot.py")
    if name == "partner":
        return partner(folder)
    if name.startswith("version:") and name[8:].isdigit() and int(name[8:]) in versions(folder):
        return os.path.join(version_dir(folder, int(name[8:])), "bot.py")
    path = os.path.join(folder, name)
    if name.startswith("sparring/") and path.endswith(".py") and os.path.isfile(path) and inside(path, os.path.join(folder, "sparring")):
        return path
    sys.exit("нет такого соперника: " + name)


def position(folder, request, against):
    """A position of the exam: free, and never against our own bots. Nothing of it goes to the participant."""
    name = str(request.get("scenario", ""))
    path = os.path.join(HERE, "scenarios", name + ".json")
    if not name.isalnum() or not os.path.isfile(path):
        sys.exit("нет такого учебного положения: " + name)
    if against in OURS:
        sys.exit("учебные положения против закрытых ботов не играются")
    if not versions(folder):
        sys.exit("сначала сдай версию (submit)")
    n = versions(folder)[-1]
    seat = 1 if request.get("seat") == 1 else 0
    bots = [os.path.join(version_dir(folder, n), "bot.py"), opponent(folder, against)]
    os.environ["RTS_SCENARIO"] = path.replace("\\", "/")
    out, number = new_match_dir(folder)
    play(bots[seat], bots[1 - seat], number, out)
    print("итог в папке организатора:", out)


def match(folder, against=None, pairs=True):
    request = load(os.path.join(folder, "submit", "request.json"), {})
    against = against or request.get("against", "")
    stage = stage_of(folder)
    if not versions(folder):
        sys.exit("сначала сдай версию (submit)")
    n = versions(folder)[-1]
    mine = os.path.join(version_dir(folder, n), "bot.py")
    other = opponent(folder, against)
    ledger_file = os.path.join(house(folder), "matches.json")
    ledger = load(ledger_file, [])
    left = BUDGET[stage] - sum(1 for m in ledger if m["stage"] == stage)
    games = 2 if pairs else 1          # the two games of a pair change seats
    if left < games:
        sys.exit("зачётные матчи этапа %s кончились: осталось %d" % (stage, left))
    plan = []

    def coming():
        for game in range(games):
            seat = (len(ledger) + game) % 2 if not pairs else game
            out, number = new_match_dir(folder)
            plan.append((seat, out, number))
            yield (*((mine, other) if seat == 0 else (other, mine)), number, out)

    for game, result in enumerate(play_all(coming())):
        seat, out, number = plan[game]
        ledger.append({"match": number, "stage": stage, "against": against, "version": n, "seat": seat, "winner": result["winner"]})
        save(ledger_file, ledger)
        left -= 1
        print("итог:", hand_over(out, seat, folder, {"against": against, "version": n, "stage": stage, "matches_left": left}))


def duel(a, b, pairs, number=None):
    """A round (or a trial pair): places change in every pair, every match has its own seed."""
    bots = []
    used = {}
    for folder in (a, b):
        if not versions(folder):
            sys.exit("нет сданной версии: " + folder)
        used[os.path.basename(os.path.abspath(folder))] = versions(folder)[-1]
        bots.append(version_dir(folder, versions(folder)[-1]))
    factions = [load(os.path.join(d, "faction.json")) for d in bots]
    score = [0, 0, 0]
    played = []
    pairs = pairs or PLAN["pairs"][number]
    plan = []

    def coming():
        for game in range(pairs * 2):
            order = [0, 1] if game % 2 == 0 else [1, 0]
            out, number_ = new_match_dir(a)
            plan.append((order, out, number_))
            yield (os.path.join(bots[order[0]], "bot.py"), os.path.join(bots[order[1]], "bot.py"), number_, out)

    for game, result in enumerate(play_all(coming())):
        order, out, number_ = plan[game]
        colour = colours(factions, number_)
        save(os.path.join(out, "factions.json"), {"sides": [factions[i].get("name") for i in order], "colors": [colour[i] for i in order]})
        show(out)
        score[order[result["winner"]] if result["winner"] >= 0 else 2] += 1
        played.append(number_)
        for seat, who in enumerate(order):
            extra = {"against": "participant", "color": colour[who]}
            if number:
                extra["round"] = number
            hand_over(out, seat, (a, b)[who], extra)
    if number:
        path = os.path.join(organizer_of(a), "rounds.json")
        done = [r for r in load(path, []) if r["round"] != number]
        save(path, done + [{"round": number, "versions": used, "matches": played, "score": score}])
    print("счёт: %s %d, %s %d, ничьих %d" % (a, score[0], b, score[1], score[2]))


def switch(what):
    if what == "on":
        way = tour()
        way.put_secret()
        st = way.ensure(committed(), land())      # the long part, before the switch is thrown: nobody waits for it in a match
        os.makedirs(os.path.dirname(switch_file()), exist_ok=True)
        save(switch_file(), {"on": True})
        print("GitHub включён: игра подготовлена (прогон %s, %s)" % (st["ready"], st["made"]))
    elif what == "off":
        save(switch_file(), {"on": False})
        print("GitHub выключен: матчи снова на этом компьютере")
    elif what == "status":
        print("GitHub:", "включён" if github() else "выключен")
        print("подготовлено:", json.dumps(tour().state(), ensure_ascii=False))
    else:
        sys.exit("github on | off | status")


def main():
    try:
        command()
    except ArenaFailure as e:
        print(e)
        sys.exit(FAILED)
    except SystemExit as e:
        if not isinstance(e.code, str):
            raise
        print("ОТКАЗ: " + e.code)      # words for the participant: no path of the organizer in them
        sys.exit(REFUSED)


def command():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("what", choices=("submit", "match", "duel", "play", "score", "show", "request", "exam", "exchange", "stage", "github"))
    ap.add_argument("args", nargs="+")
    ap.add_argument("--against")
    ap.add_argument("--round", type=int, choices=tuple(PLAN["pairs"]))
    ap.add_argument("--pairs", type=int)
    ap.add_argument("--seat", type=int, choices=(0, 1), default=0)
    a = ap.parse_args()
    if a.what == "submit":
        submit(a.args[0])
    elif a.what == "match":
        match(a.args[0], a.against)
    elif a.what == "duel":
        duel(a.args[0], a.args[1], a.pairs if a.pairs or a.round else 1, a.round)
    elif a.what == "exchange":
        if not a.round:
            sys.exit("какой раунд: --round N")
        exchange(a.args[0], a.args[1], a.round)
    elif a.what == "stage":
        set_stage(a.args[0])
    elif a.what == "github":
        switch(a.args[0])
    elif a.what == "request":      # the referee's: <folder> <the request it took>
        match(a.args[0], load(a.args[1], {}).get("against"))
    elif a.what == "exam":
        position(a.args[0], {"scenario": a.args[1], "seat": a.seat}, "mannequin")
    elif a.what == "show":
        show(a.args[0])
    elif a.what == "play":
        t = time.time()
        play(a.args[0], a.args[1], int(a.args[2]), a.args[3])
        print("настоящих секунд:", round(time.time() - t))
    else:
        ledger = load(os.path.join(house(a.args[0]), "matches.json"), [])
        for m in ledger:
            print(m)
        print("этап:", stage_of(a.args[0]))
        for stage, most in BUDGET.items():
            print(stage, "осталось", most - sum(1 for m in ledger if m["stage"] == stage))


if __name__ == "__main__":
    main()
