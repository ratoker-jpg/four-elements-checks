"""Which version of the game's rules a folder was made for and a match was played on:  python rts/tournament/version.py
The hash covers what decides a fight: the numbers (JSON) and the code of the game, without our bot, the screen, the sound
and the tests. Line endings do not count."""
import glob, hashlib, json, os, subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(os.path.dirname(HERE))
DATA = ("guns.json", "hulls.json", "physics.json", "behaviour.json", "autobattle.json", "ore_classes.json", "map_duel.json",
        "rts/rules.json", "rts/vision_rules.json", "rts/objects_pads.json", "rts/balance/profile_c.json",
        "rts/balance/profile_s.json", "maps/bases.json",
        "rts/tournament/overlay.json", "rts/tournament/limits.json")
NOT_RULES = ("rts/bot/", "rts/tests/", "rts/ui/", "rts/sound/", "rts/film/", "rts/dev/", "rts/tournament/export.gd",
             "rts/tournament/gate_test.gd", "rts/tournament/meta.gd")


def files():
    found = [os.path.join(GAME, p) for p in DATA]
    for pattern in ("*.gd", "auto/*.gd", "rts/**/*.gd"):
        found += glob.glob(os.path.join(GAME, pattern), recursive=True)
    out = sorted({os.path.relpath(p, GAME).replace("\\", "/") for p in found if os.path.isfile(p)})
    return [p for p in out if not p.startswith(NOT_RULES)]


def version():
    h = hashlib.sha256()
    for name in files():
        with open(os.path.join(GAME, name), "rb") as f:
            h.update(name.encode() + b"\0" + f.read().replace(b"\r\n", b"\n") + b"\0")
    try:
        commit = subprocess.run(["git", "-C", GAME, "rev-parse", "--short=8", "HEAD"], capture_output=True, text=True).stdout.strip()
    except OSError:
        commit = ""
    return {"hash": h.hexdigest()[:12], "commit": commit}


if __name__ == "__main__":
    print(json.dumps(version()))
