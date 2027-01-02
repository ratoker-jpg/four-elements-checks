"""Trusted go-between of the arena and the locked bot processes. One JSON line in: {"states":{"0":{...},"1":{...}}},
one line out: {"replies":{"0":{...}}}. It always answers in time: a seat that hangs or dies is killed and started anew
on its next turn (its memory is lost), and stands for this turn.

python -I -S -u broker.py limits.json book.json SEAT=bot.py [SEAT=bot.py]
(book.json: the numbers of the fight and the ground, given to every bot at its start; "-" for none)
"""
import json, os, queue, subprocess, sys, tempfile, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))


def cage(process, memory_mb):
    """Windows job object, no administrator needed: memory cap, no child processes, dies with the broker."""
    if os.name != "nt":
        return None
    import ctypes
    from ctypes import wintypes as w

    class Basic(ctypes.Structure):
        _fields_ = [("PerProcessUserTimeLimit", ctypes.c_int64), ("PerJobUserTimeLimit", ctypes.c_int64),
                    ("LimitFlags", w.DWORD), ("MinimumWorkingSetSize", ctypes.c_size_t),
                    ("MaximumWorkingSetSize", ctypes.c_size_t), ("ActiveProcessLimit", w.DWORD),
                    ("Affinity", ctypes.c_size_t), ("PriorityClass", w.DWORD), ("SchedulingClass", w.DWORD)]

    class Extended(ctypes.Structure):
        _fields_ = [("Basic", Basic), ("IoInfo", ctypes.c_uint64 * 6), ("ProcessMemoryLimit", ctypes.c_size_t),
                    ("JobMemoryLimit", ctypes.c_size_t), ("PeakProcessMemoryUsed", ctypes.c_size_t),
                    ("PeakJobMemoryUsed", ctypes.c_size_t)]

    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.CreateJobObjectW.restype = w.HANDLE
    k.SetInformationJobObject.argtypes = [w.HANDLE, ctypes.c_int, ctypes.c_void_p, w.DWORD]
    k.AssignProcessToJobObject.argtypes = [w.HANDLE, w.HANDLE]
    job = k.CreateJobObjectW(None, None)
    info = Extended()
    info.Basic.LimitFlags = 0x00000100 | 0x00000008 | 0x00002000     # process memory, active processes, kill on close
    info.Basic.ActiveProcessLimit = 1
    info.ProcessMemoryLimit = memory_mb * 1024 * 1024
    if not k.SetInformationJobObject(job, 9, ctypes.byref(info), ctypes.sizeof(info)):
        raise OSError("job object: limits refused")
    if not k.AssignProcessToJobObject(job, int(process._handle)):
        raise OSError("job object: process refused")
    return job


class Seat:
    def __init__(self, path, limits, book=None):
        with open(path, "rb") as f:
            self.source = f.read(1024 * 1024).decode("utf-8-sig", "replace")
        self.limits = limits
        self.book = book
        self.process = None
        self.fresh = True
        self.restarts = 0
        self.times = {"turns": 0, "first_ms": 0, "max_ms": 0, "late": 0}      # how long the answers took; first_ms: with the start
        self.sent = 0.0
        self.empty = tempfile.mkdtemp(prefix="arena_seat_")

    def start(self):
        env = {k: os.environ[k] for k in ("SYSTEMROOT",) if k in os.environ}
        flags = 0x08000000 if os.name == "nt" else 0                 # no console window
        self.process = subprocess.Popen([sys.executable, "-I", "-S", "-u", os.path.join(HERE, "sandbox.py")],
                                        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                        cwd=self.empty, env=env, creationflags=flags)
        self.job = cage(self.process, int(self.limits["memory_mb"]))
        self.answers = queue.Queue()
        threading.Thread(target=self.read, args=(self.process, self.answers), daemon=True).start()
        self.outbox = queue.Queue()
        threading.Thread(target=self.write, args=(self.process, self.outbox), daemon=True).start()
        self.send({"source": self.source, "limits": self.limits, "book": self.book})
        self.fresh = True

    @staticmethod
    def read(process, answers):
        while True:
            line = process.stdout.readline(1_000_000)
            answers.put((time.monotonic(), line))
            if not line:
                return

    # written from a thread of its own: a bot that stops reading must not stop the broker
    @staticmethod
    def write(process, outbox):
        while True:
            data = outbox.get()
            try:
                process.stdin.write(data)
                process.stdin.flush()
            except (OSError, ValueError):
                return

    def send(self, data):
        self.outbox.put((json.dumps(data) + "\n").encode("utf-8"))

    def ask(self, state):
        try:
            if self.process is None:
                self.start()
            wall = float(self.limits["wall_ms"]) / 1000.0 + (3.0 if self.fresh else 0.0)
            self.sent = time.monotonic()
            self.send(state)
            self.fresh = False
        except OSError as e:
            return self.fail("процесс бота не отвечает (%s)" % type(e).__name__)
        return wall

    def answer(self, deadline):
        try:
            at, line = self.answers.get(timeout=max(0.01, deadline - time.monotonic()))
        except queue.Empty:
            self.times["late"] += 1
            return self.fail("превышено время хода")
        if not line:
            return self.fail("процесс бота упал (память или вложенность)")
        key = "max_ms" if self.times["turns"] else "first_ms"
        self.times[key] = max(self.times[key], round((at - self.sent) * 1000))
        self.times["turns"] += 1
        try:
            reply = json.loads(line)
            assert isinstance(reply, dict) and isinstance(reply.get("orders"), list)
        except (ValueError, AssertionError):
            return self.fail("процесс бота ответил мусором")
        return reply

    def fail(self, why):
        self.stop()
        self.restarts += 1
        return {"orders": [], "thought": None, "error": why + ", бот запущен заново", "prints": [], "skipped": 0, "steps": 0}

    def stop(self):
        if self.process is not None:
            self.process.kill()
            self.process.wait()
            self.process = None

    def close(self):
        self.stop()
        try:
            os.rmdir(self.empty)
        except OSError:
            pass


def turn(seats, states):
    # both sides get their state before either answer is read: the same moment for both
    waiting, replies = {}, {}
    for key, state in states.items():
        got = seats[key].ask(state)
        if isinstance(got, dict):
            replies[key] = got
        else:
            waiting[key] = time.monotonic() + got
    for key, deadline in waiting.items():
        replies[key] = seats[key].answer(deadline)
    return replies


def main():
    sys.stdin.reconfigure(encoding="utf-8")
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    with open(sys.argv[1], encoding="utf-8") as f:
        limits = json.load(f)
    book = None
    if sys.argv[2] != "-":
        with open(sys.argv[2], encoding="utf-8") as f:
            book = json.load(f)
    if book is not None and "rules" in book:
        # BOOK['rules'] and BOOK['vision']: the same public numbers that lie in the participant's data/
        sys.path.insert(0, HERE)
        import public
        book["book"]["rules"] = public.public_rules(book.pop("rules"))
        with open(os.path.join(os.path.dirname(os.path.dirname(HERE)), "rts", "vision_rules.json"), encoding="utf-8") as f:
            book["book"]["vision"] = public.clean(json.load(f))
    seats = {}
    for arg in sys.argv[3:]:
        key, path = arg.split("=", 1)
        seats[key] = Seat(path, limits, book)
    print(json.dumps({"ready": sorted(seats)}), flush=True)
    # beside the book, which lies in the folder of the match: the organizer's, never a participant's
    log = None if sys.argv[2] == "-" else os.path.join(os.path.dirname(os.path.abspath(sys.argv[2])), "turn_times.json")
    written, done = None, 0
    try:
        for line in sys.stdin:
            message = json.loads(line)
            if message.get("quit"):
                break
            replies = turn(seats, message["states"])
            done += 1
            longest = [(q.times["max_ms"], q.times["first_ms"], q.times["late"]) for q in seats.values()]
            if log and (longest != written or done % 100 == 0):      # written before the reply: the match may end with it
                written = longest
                with open(log, "w", encoding="utf-8") as f:
                    json.dump({key: q.times for key, q in seats.items()}, f)
            print(json.dumps({"replies": replies}), flush=True)
    finally:
        for seat in seats.values():
            seat.close()


if __name__ == "__main__":
    main()
