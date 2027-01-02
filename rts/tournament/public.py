"""What of the rules is public: used by build.py (the participants' folders) and broker.py (BOOK of a match)."""
import re

# keys of the rules that belong to our own bot or to the screen, never to a participant
SECRET = re.compile(r"^(note|_note|hard_.*|bot|bot_.*|.*_hard_.*|hard_only|finish_hq|build_tool|p11_.*)$")
CONTROL = ("minerals", "factions", "start", "out", "hq", "worker", "move", "stance")

def clean(value):
    if isinstance(value, dict):
        return {k: clean(v) for k, v in value.items() if not SECRET.match(k)}
    if isinstance(value, list):
        return [clean(v) for v in value]
    return value


def public_rules(rules):
    rules = dict(rules)
    rules["control"] = {k: v for k, v in rules["control"].items() if k in CONTROL}
    rules["economy"] = {k: v for k, v in rules["economy"].items() if not (k == "r2" and not v.get("on"))}
    rules.pop("frames", None)
    rules.pop("traits", None)      # faction bonuses are off in the tournament
    return clean(rules)
