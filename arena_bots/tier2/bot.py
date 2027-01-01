# собран make.py из core/core.py: не править здесь
CFG = {'name': 'tier2', 'el_buffer': 4, 'panic_army': 6, 'use_mods': True, 'defend': [-49, -49], 'home_radius': 58, 'chase_radius': 40, 'push_size': 7, 'push_time': 0, 'force_size': 10, 'force_time': 900, 'attack_ratio': 0.9, 'retreat_ratio': 0.9, 'wave': 4, 'need_step': 2, 'need_max': 11, 'cohesion': 14, 'route': [[-36, -36], [-8, -8], [16, 16], [34, 34], [50, 50], [66, 70]], 'fallback': [['hornet', 'railgun', 1.0], ['hornet', 'smoky', 0.01]], 'push_t2': 3, 'mix': [['hunter', 'twins', 0.7], ['hunter', 'railgun', 0.3]], 'goals': [['build', 'separator', 1], ['build', 'separator', 2], ['build', 'factory', 1], ['harvest', 3], ['army', 2], ['harvest', 4], ['army', 4], ['build', 'laboratory', 1], ['army', 6], ['tier', 2], ['flevel', 2], ['study', 'open_hunter'], ['study', 'open_twins'], ['build', 'factory', 2], ['harvest', 5], ['sep', 3], ['spam']]}

# Общая основа rush и tier2 (429). Из Astra v13 взяты: разбор отказов, выбор площадки, рейсы сборщиков.
# Стратегия своя и общая: список целей CFG['goals'] и состав CFG['mix']. Боты различаются только CFG.
R = BOOK["rules"]
E = R["economy"]
B = BOOK["buildings"]
H = BOOK["hulls"]
G = BOOK["guns"]
TIERS = E["tier"]["research"]
FLEVEL = E["k4"]["factory_levels"]["upgrade"]
NEWSTEPS = E["k4"]["paid_mods"]["new_steps"]
GATED = ("hq", "factory", "separator", "outpost")
# грубый урон в секунду на обычной дистанции боя (для оценки сил), M0
DPS = {"smoky": 6.5, "railgun": CFG.get("rail_dps", 13.0), "isida": 12.0, "twins": 17.0, "freeze": 21.0,
       "flamethrower": 27.0, "vulcan": 24.0, "ricochet": 22.0, "shotgun": 18.0, "thunder": 14.0}
MEM = {"bad": {}, "sent": [], "orders": {}, "born": [], "ores": {}, "seen": {}, "push": [], "wp": 0,
       "need": CFG["push_size"], "cool": 0, "weak": 0, "mode": "дома", "said": "", "busyfac": {}}


def of(units, kind):
    return [u for u in units if u["kind"] == kind]


def tank_cost(h, g):
    return E["price"]["hull"][h] + E["price"]["gun"][g]


def part_el(h, g):
    return H[h]["elements"] + G[g]["elements"]


def kit_tier(h, g):
    return max(H[h]["tier"], G[g]["tier"])


def unlocked(tech, name):
    it = tech.get("open_" + name)
    return it is None or it["state"] == "taken"


def modlevel(tech, part, name):
    n = 0
    for i in range(1, 4):
        if tech.get("paid_mod_" + part + "_" + name + "_" + str(i), {}).get("state") != "taken":
            break
        n = i
    return n


def dps(u):
    m = int(u.get("gun_mod", 0))
    return DPS.get(u["gun"], 10.0) * (1 + 0.15 * m)


def reach(u):
    return G[u["gun"]]["levels"][int(u.get("gun_mod", 0))]["range_m"]


def strength(units):
    if not units:
        return 0.0
    return math.sqrt(sum(u["hp"] for u in units) * sum(dps(u) for u in units))


def center(units, default):
    if not units:
        return default
    return [sum(u["point"][0] for u in units) / len(units), sum(u["point"][1] for u in units) / len(units)]


def inspect(s):
    for r in s["receipts"]:
        if r["status"] != "OK":
            i = int(r.get("n", 0))
            old = MEM["sent"][i] if i < len(MEM["sent"]) else ("?", {}, [])
            action = r.get("type", old[0])
            if s["time"] - MEM.get("lastbad", -99) > 20:
                print("отказ", action, r.get("reason", r["status"]), s["time"])
                MEM["lastbad"] = s["time"]
            if action == "build" and "cell" in old[1]:
                MEM["bad"][(old[1]["what"], old[1]["cell"][0], old[1]["cell"][1])] = s["turn"] + 1
            for uid in old[2]:
                MEM["orders"].pop(uid, None)
    MEM["sent"] = []


def seen_square(c, r):
    # как в игре: весь квадрат должен быть на виду (шаг клетки тумана 2 м)
    n = int(math.ceil(r / 2.0))
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            if not visible([c[0] + r * i / n, c[1] + r * j / n]):
                return False
    return True


def seen_site(p, half, kind):
    if not seen_square(p, half + 4):
        return False
    if kind in GATED:
        for f in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            if not seen_square([p[0] + f[0] * (half + 4), p[1] + f[1] * (half + 4)], 4):
                return False
    return True


def site(s, worker, kind):
    land = s["map"]
    o = land["cell_origin"]
    c = land["cell"]
    h = land["headquarters"][s["team"]]
    foe = land["headquarters"][1 - s["team"]]
    cells = []
    reachc = int(BOOK["vision"]["sight_cells"]["hq"] * 2.0 / c) + 4
    half = E["size"][kind][0]
    for i in range(-reachc, reachc + 1):
        for j in range(-reachc, reachc + 1):
            x = round((h[0] - o[0]) / c) + i
            z = round((h[1] - o[1]) / c) + j
            p = [o[0] + x * c, o[1] + z * c]
            if not visible(p) or not passable(p) or abs(height(p) - height(h)) > 0.5:
                continue
            # у штаба, завода и сепаратора есть ворота с проездом 8 м
            if any(max(abs(p[0] - u["point"][0]), abs(p[1] - u["point"][1])) < half + E["size"][u["kind"]][0] + c + (2 if u["kind"] in GATED or kind in GATED else 0) for u in s["own"] if u["kind"] in E["size"]):
                continue
            if any(dist(p, a["point"]) < a["radius"] + half + c for a in s["ore"]):
                continue
            key = (kind, x - 1, z - 1)
            if MEM["bad"].get(key, -99) > s["turn"] - 45:
                continue
            front = (p[0] - h[0]) * (foe[0] - h[0]) + (p[1] - h[1]) * (foe[1] - h[1]) > 0
            near = sum(3 for k in MEM["bad"] if k[0] == kind and abs(x - 1 - k[1]) <= 1 and abs(z - 1 - k[2]) <= 1)
            cost = dist(p, worker["point"]) * 0.5 + dist(p, h) + c * (near + (3 if front else 0))
            cells.append((cost, [x - 1, z - 1]))
    cells.sort()
    for cost, cell in cells[:60]:
        p = [o[0] + (cell[0] + 1) * c, o[1] + (cell[1] + 1) * c]
        if seen_site(p, half, kind):
            return cell
    return None


def harvest(s, todo, home):
    foe = s["map"]["headquarters"][1 - s["team"]]
    workers = of(s["own"], "harvester")
    for a in s["ore"]:
        key = (a["point"][0], a["point"][1])
        row = MEM["ores"].get(key, {"point": a["point"], "class": a["class"], "infinite": a["infinite"], "dead": False})
        if a.get("depleted", False) or (a.get("visible", False) and a.get("remaining", 1) <= 0):
            row["dead"] = True
        MEM["ores"][key] = row
    ore = [r for r in MEM["ores"].values() if not r["dead"] and dist(r["point"], home) < dist(r["point"], foe) * 1.15]
    loads = {}
    for u in workers:
        if u["order"] == "gather":
            where = MEM["orders"].get(u["id"], ("", {}))[1].get("point")
            if where:
                key = (where[0], where[1])
                loads[key] = loads.get(key, 0) + 1
    tanks = of(s["enemies"], "tank")
    idle = []
    for u in workers:
        if u["order"] == "gather":
            where = MEM["orders"].get(u["id"], ("", {}))[1].get("point")
            if where and MEM["ores"].get((where[0], where[1]), {}).get("dead"):
                idle.append(u)
            continue
        if u["order"] == "idle":
            idle.append(u)
    for u in idle[:2]:
        if u.get("load", 0) >= 40:
            todo.append((5, "return_cargo", [u["id"]], {}))
            continue
        if not ore:
            continue

        def trip(a):
            p = a["point"]
            key = (p[0], p[1])
            slots = E["slots"].get(a["class"], 1)
            congestion = loads.get(key, 0) / slots
            risk = sum(3 for e in tanks if dist(e["point"], p) < 30)
            return (dist(home, p) + 0.3 * dist(p, u["point"]) + 12) * (1 + congestion + risk) / (E["endless_factor"] if a["infinite"] else 1)

        best = min(ore, key=trip)
        p = best["point"]
        loads[(p[0], p[1])] = loads.get((p[0], p[1]), 0) + 1
        todo.append((5, "gather", [u["id"]], {"point": p}))


def worker_queue(factories, what):
    return sum(1 for f in factories for q in f.get("queue", []) if q.get("what") == what)


def queued_tanks(factories):
    return [q for f in factories for q in f.get("queue", []) if q.get("hull")]


def idle_fac(f):
    return f["progress"] >= 1 and not f.get("queue") and f.get("phase", "idle") == "idle"


def choose_kit(s, level, army, queued, el, tech, money):
    names = []
    for hull, gun, w in CFG["mix"]:
        if unlocked(tech, hull) and unlocked(tech, gun) and kit_tier(hull, gun) <= level:
            names.append((hull, gun, w))
    if not names:
        names = [(h, g, w) for h, g, w in CFG["fallback"]]
    total = len(army) + len(queued) + 1
    rows = []
    for hull, gun, w in names:
        have = sum(1 for u in army if u["gun"] == gun and u["hull"] == hull) + sum(1 for q in queued if q["gun"] == gun and q["hull"] == hull)
        rows.append((w * total - have, hull, gun))
    rows.sort(key=lambda r: -r[0])
    for need, hull, gun in rows:
        if el >= part_el(hull, gun) or money < 180:
            return (hull, gun)
    return (rows[0][1], rows[0][2])


def kit_fields(tech, hull, gun, el):
    gm = modlevel(tech, "gun", gun) if CFG.get("use_mods", True) else 0
    hm = modlevel(tech, "hull", hull) if CFG.get("use_mods", True) else 0
    base = part_el(hull, gun)
    while gm and base + sum(NEWSTEPS[:gm]) > el:
        gm -= 1
    base += sum(NEWSTEPS[:gm])
    while hm and base + sum(NEWSTEPS[:hm]) > el:
        hm -= 1
    base += sum(NEWSTEPS[:hm])
    return {"hull": hull, "gun": gun, "gun_mod": gm, "hull_mod": hm}, base


def economy(s, todo, home, threat):
    own = s["own"]
    bank = s["economy"]
    tech = s["research"]
    tier = int(bank["tier"])
    m = bank["minerals"]
    el = bank["elements"]
    army = of(own, "tank")
    factories = of(own, "factory")
    labs = of(own, "laboratory")
    seps = of(own, "separator")
    builders = of(own, "builder")
    hq = of(own, "hq")
    workers = of(own, "harvester")
    queued = queued_tanks(factories)
    born = len(MEM["born"]) - 1 + len(queued)
    pending_energy = sum(E["energy"]["hull"][q["hull"]] if q.get("hull") else E["energy"]["worker"] for f in factories for q in f.get("queue", []))
    free = bank["energy_supply"] - bank["energy_used"] - pending_energy
    constructing = [u for u in own if u["kind"] in B and u["progress"] < 1]
    builder_idle = bool(builders) and builders[0]["order"] == "idle"
    if builder_idle and constructing:
        todo.append((6, "build", [builders[0]["id"]], {"target": constructing[0]["id"]}))
        builder_idle = False
    # электростанция заранее
    plant_wanted = False
    margin = 4 if not factories else 4 + 2 * len(factories)
    if free < margin and bank["energy_supply"] < bank["energy_cap"] and not of(constructing, "powerplant") and (factories or seps):
        plant_wanted = True
    goals = list(CFG["goals"])
    if plant_wanted:
        goals.insert(0, ("build", "powerplant", len(of(own, "powerplant")) + 1))
    if threat and factories:
        goals.insert(0, ("army", CFG["panic_army"]))
    if not builders and factories:
        goals.insert(0, ("builder", 1))
    if not workers and factories:
        goals.insert(0, ("harvest", 1))
    used = []
    need_el = 0
    el_goals = 0
    built_this = False
    unmet = False
    for goal in goals:
        what = goal[0]
        if what == "sep":      # второй и следующие сепараторы: когда сырьё копится
            if len(seps) >= goal[1] or not (bank["raw"] >= 150 or len(workers) >= 3 * len(seps) + 1):
                continue
            goal = ["build", "separator", goal[1]]
            what = "build"
        if what in ("build", "harvest", "army", "tanks"):
            if what == "build" and len(of(own, goal[1])) < goal[2] and B[goal[1]]["tier"] <= tier:
                unmet = True
            if what == "harvest" and len(workers) < goal[1]:
                unmet = True
            if what == "army" and len(army) < goal[1]:
                unmet = True
        if what == "build":
            kind = goal[1]
            if len(of(own, kind)) >= goal[2]:
                continue
            if B[kind]["tier"] > tier or built_this or not builder_idle:
                continue
            cost = B[kind]["minerals"]
            cel = B[kind]["elements"]
            if kind != "powerplant" and free < B[kind]["energy"] and bank["energy_supply"] < bank["energy_cap"]:
                # не хватает энергии под дом: сперва электростанция
                if of(constructing, "powerplant"):
                    continue
                kind = "powerplant"
                cost = B[kind]["minerals"]
                cel = B[kind]["elements"]
            if m >= cost and el >= cel and (kind == "powerplant" or free >= B[kind]["energy"]):
                cell = site(s, builders[0], kind)
                if cell:
                    todo.append((6, "build", [builders[0]["id"]], {"what": kind, "cell": cell, "yaw": -1}))
                    built_this = True
                    if kind != "powerplant":
                        free -= B[kind]["energy"]
            m -= cost
            el -= cel
        elif what in ("harvest", "builder"):
            name = "harvester" if what == "harvest" else "builder"
            have = len(of(own, name)) + worker_queue(factories, name)
            if have >= goal[1] or not factories:
                continue
            f = [x for x in factories if idle_fac(x) and x["id"] not in used]
            cost = E["price"][name]
            if f and m >= cost and free >= E["energy"]["worker"]:
                todo.append((7, "train", [f[0]["id"]], {"what": name}))
                used.append(f[0]["id"])
                free -= E["energy"]["worker"]
            m -= cost
        elif what == "tier":
            if tier >= goal[1]:
                continue
            price = TIERS[str(tier + 1)]
            el_goals += price["elements"] if not unmet and el_goals < 60 else 0
            if not hq or hq[0].get("queue") or hq[0].get("phase", "idle") != "idle":
                continue
            if m >= price["minerals"] and el >= price["elements"]:
                todo.append((7, "research", [hq[0]["id"]], {}))
            m -= price["minerals"]
            el -= price["elements"]
        elif what == "flevel":
            lvl = goal[1]
            count = goal[2] if len(goal) > 2 else 1
            if len([f for f in factories if int(f.get("level", 1)) >= lvl]) >= count:
                continue
            if tier < lvl:
                continue
            price = FLEVEL[str(lvl)]
            el_goals += price["elements"] if not unmet and el_goals < 60 else 0
            cand = [f for f in factories if f["progress"] >= 1 and int(f.get("level", 1)) < lvl]
            if not cand:
                continue
            if any(q.get("hull") is None and q.get("what") not in ("harvester", "builder") for f in cand for q in f.get("queue", [])):
                continue
            f = cand[0]
            used.append(f["id"])
            if idle_fac(f) and m >= price["minerals"] and el >= price["elements"]:
                todo.append((7, "factory_level", [f["id"]], {}))
            m -= price["minerals"]
            el -= price["elements"]
        elif what == "study":
            it = tech.get(goal[1])
            if not it or it["state"] in ("taken", "lost", "queued", "active"):
                continue
            price = it["price"]
            el_goals += price["elements"] if not unmet and el_goals < 60 else 0
            if it["state"] == "closed":
                continue
            lab = [x for x in labs if x["progress"] >= 1]
            if not lab:
                continue
            if not lab[0].get("queue") and lab[0].get("phase", "idle") == "idle" and m >= price["minerals"] and el >= price["elements"]:
                todo.append((6, "study", [lab[0]["id"]], {"what": goal[1]}))
                MEM["orders"].pop(lab[0]["id"], None)
            m -= price["minerals"]
            el -= price["elements"]
        elif what in ("tanks", "army", "spam", "t2tanks"):
            if what == "tanks" and born >= goal[1]:
                continue
            if what == "army" and len(army) + len(queued) >= goal[1]:
                continue
            if not factories:
                continue
            for f in factories:
                if f["id"] in used or not idle_fac(f):
                    continue
                level = int(f.get("level", 1))
                if what == "t2tanks" and level < 2:
                    continue
                hull, gun = choose_kit(s, level, army, queued, el, tech, m)
                if what == "t2tanks" and kit_tier(hull, gun) < 2:
                    continue
                kit, kel = kit_fields(tech, hull, gun, max(0, el))
                cost = tank_cost(hull, gun)
                energy = E["energy"]["hull"][hull]
                if m >= cost and el >= kel and free >= energy:
                    todo.append((8, "produce", [f["id"]], kit))
                    used.append(f["id"])
                    free -= energy
                    queued.append({"hull": hull, "gun": gun})
                    born += 1
                m -= cost
                el -= kel
                need_el += kel
                if (what == "tanks" and born >= goal[1]) or (what == "army" and len(army) + len(queued) >= goal[1]):
                    break
    # сепараторы: элементы нужны только под ближайшие траты, по умолчанию минералы
    target = min(60, el_goals) + CFG["el_buffer"]
    ready = [u for u in seps if u["progress"] >= 1]
    if ready:
        have = bank["elements"]
        want = [0 for u in ready]
        if el_goals and have < target and (len(ready) > 1 or m > 0):
            want[0] = 1
        elif have < CFG["el_buffer"] and bank["minerals"] > 100:
            want[0] = 1
        for i, u in enumerate(ready):
            now = int(u.get("mode", 0))
            if now != want[i] and (want[i] == 1 or have >= target + 4 or not el_goals):
                todo.append((4, "modification", [u["id"]], {"to": want[i]}))
                break


def mirror(p, team):
    return [p[0], p[1]] if team == 0 else [-p[0], -p[1]]


def assign(todo, tanks, action, fields, priority):
    changed = []
    for u in tanks:
        old, prev = MEM["orders"].get(u["id"], ("", {}))
        if old == action and u["order"] != "idle":
            if fields == prev or ("point" in fields and "point" in prev and dist(fields["point"], prev["point"]) < 5):
                continue
        if action == "hold" and old == "hold":
            continue
        changed.append(u["id"])
    if changed:
        todo.append((priority, action, changed, fields))


def focus(todo, tanks, foes, priority, chase=True):
    def score(e):
        near = [t for t in tanks if dist(t["point"], e["point"]) <= reach(t) + 4]
        closest = min(dist(t["point"], e["point"]) for t in tanks)
        value = 1 + dps(e) / 10 if e["kind"] == "tank" else 0.2
        return (e["hp"] + 30) / (1 + len(near)) / value + closest * 1.2

    foes = sorted(foes, key=score)
    target = foes[0]
    last = MEM.get("target")
    for e in foes:
        if last and e["id"] == last and score(e) < score(target) * 1.35 + 3:
            target = e
    MEM["target"] = target["id"]
    close = [t for t in tanks if dist(t["point"], target["point"]) <= reach(t) + 12]
    far = [t for t in tanks if t not in close]
    assign(todo, close, "attack", {"target": target["id"]}, priority)
    if far and chase:
        assign(todo, far, "attack_move", {"point": target["point"]}, priority - 2)


def enemy_army(s):
    now = s["time"]
    ids = [e["id"] for e in s["enemies"]]
    for e in of(s["enemies"], "tank"):
        MEM["seen"][e["id"]] = (e, now)
    for uid, (e, t) in list(MEM["seen"].items()):
        if uid in ids:
            continue
        if now - t > CFG.get("forget", 90) or (now - t > 0.5 and now - t < 3 and visible(e["point"])):
            MEM["seen"].pop(uid)
    return [e for e, t in MEM["seen"].values()]


def is_t2(u):
    return kit_tier(u["hull"], u["gun"]) >= 2


def war(s, todo, home, foe):
    team = s["team"]
    now = s["time"]
    tanks = of(s["own"], "tank")
    enemies = of(s["enemies"], "tank")
    known = enemy_army(s)
    alive = [t["id"] for t in tanks]
    MEM["push"] = [i for i in MEM["push"] if i in alive]
    route = [mirror(p, team) for p in CFG["route"]]
    dpoint = mirror(CFG["defend"], team)
    workers = [u for u in s["own"] if u["kind"] in ("harvester", "builder")]
    threat = [e for e in enemies if dist(e["point"], home) < CFG["home_radius"] or any(dist(e["point"], w["point"]) < 18 for w in workers)]
    reserve = [t for t in tanks if t["id"] not in MEM["push"]]
    group = [t for t in tanks if t["id"] in MEM["push"]]
    # когда идти
    ready_t2 = len([t for t in tanks if is_t2(t)]) >= CFG.get("push_t2", 0)
    if not group:
        MEM["mode"] = "дома"
        small = strength(threat) < 0.4 * strength(reserve)
        late = now > CFG.get("force_time", 900) and len(reserve) >= CFG["force_size"] - 2
        if reserve and (len(reserve) >= MEM["need"] or late) and now >= max(CFG["push_time"], MEM["cool"]) and ready_t2 and small:
            if strength(reserve) >= CFG["attack_ratio"] * strength(known) or len(reserve) >= CFG["force_size"] or late:
                MEM["push"] = [t["id"] for t in reserve]
                MEM["wp"] = 0
                MEM["mode"] = "атака"
                print("атака", now, len(reserve), "танков", sum(1 for t in reserve if is_t2(t)), "Т2; видел врагов", len(known))
                group = reserve
                reserve = []
    else:
        MEM["mode"] = "атака"
        if len(reserve) >= CFG["wave"] and not threat:
            MEM["push"] = [t["id"] for t in tanks]
            group = tanks
            reserve = []
    # дома: отбиваться
    if threat:
        home_force = strength(reserve)
        if group and CFG.get("recall", True) and strength(threat) > home_force * 1.1:
            c = center(group, home)
            if dist(c, home) < dist(c, foe) * CFG.get("recall_dist", 1.0):
                reserve = tanks
                group = []
                MEM["push"] = []
    if reserve:
        if threat:
            deep = [e for e in threat if dist(e["point"], home) < CFG["chase_radius"]]
            if deep:
                focus(todo, reserve, deep, 11)
            else:
                far = [t for t in reserve if dist(t["point"], dpoint) > 9]
                assign(todo, far, "attack_move", {"point": dpoint}, 10)
                assign(todo, [t for t in reserve if t not in far], "hold", {}, 10)
        else:
            far = [t for t in reserve if dist(t["point"], dpoint) > 9]
            assign(todo, far, "attack_move", {"point": dpoint}, 6)
            assign(todo, [t for t in reserve if t not in far], "hold", {}, 3)
    if not group:
        return
    c = center(group, home)
    visible_foes = [e for e in enemies if any(dist(e["point"], t["point"]) <= max(28, reach(t)) + 3 for t in group)]
    buildings = [e for e in s["enemies"] if e["kind"] in B]
    ehq = [e for e in buildings if e["kind"] == "hq"]
    if visible_foes:
        near_group = [t for t in group if any(dist(e["point"], t["point"]) < 38 for e in visible_foes)]
        around = [e for e in known if dist(e["point"], center(visible_foes, c)) < 35]
        ratio = strength(near_group) * high_ground(center(near_group, c), center(visible_foes, c)) / max(1, strength(around) * high_ground(center(visible_foes, c), center(near_group, c)))
        hq_close = ehq and any(dist(ehq[0]["point"], t["point"]) < reach(t) + 6 for t in group)
        MEM["weak"] = MEM["weak"] + 1 if ratio < CFG["retreat_ratio"] else 0
        if MEM["weak"] >= 2 and dist(c, foe) > CFG.get("no_retreat", 35) and not hq_close:
            MEM["push"] = []
            MEM["weak"] = 0
            MEM["cool"] = now + CFG.get("cool", 30)
            MEM["need"] = min(CFG["need_max"], max(MEM["need"] + 1, len(group) + CFG["need_step"]))
            MEM["mode"] = "отход"
            print("отход", now, round(ratio, 2), "группа", len(group), "врагов рядом", len(around))
            assign(todo, group, "move", {"point": dpoint}, 12)
            return
        if ehq and any(dist(ehq[0]["point"], t["point"]) < reach(t) + 2 for t in group) and (len(visible_foes) <= 2 or ehq[0]["hp"] < 500):
            focus(todo, group, ehq, 12)
        else:
            focus(todo, group, visible_foes, 12)
        return
    prey = [e for e in s["enemies"] if e["kind"] in ("harvester", "builder") and dist(e["point"], c) < 30]
    if prey and CFG.get("raid", True):
        focus(todo, group, prey, 10)
        return
    if ehq and dist(c, ehq[0]["point"]) < 50:
        focus(todo, group, ehq, 11)
        return
    if buildings:
        near = [e for e in buildings if dist(e["point"], c) < 30]
        if near and dist(c, foe) > 30:
            focus(todo, group, near, 9)
            return
    wp = MEM["wp"]
    target = route[min(wp, len(route) - 1)]
    at = sum(1 for t in group if dist(t["point"], target) < CFG["cohesion"])
    if at >= max(1, int(len(group) * 0.7)) and wp < len(route) - 1:
        MEM["wp"] = wp + 1
        target = route[wp + 1]
    # кто вырвался вперёд, ждёт отставших
    ahead = [t for t in group if dist(t["point"], target) < 5 and wp < len(route) - 1]
    assign(todo, [t for t in group if t not in ahead], "attack_move", {"point": target}, 9)


def turn(s):
    inspect(s)
    team = s["team"]
    home = s["map"]["headquarters"][team]
    foe = s["map"]["headquarters"][1 - team]
    for u in of(s["own"], "tank"):
        if u["id"] not in MEM["born"]:
            MEM["born"].append(u["id"])
    todo = []
    war(s, todo, home, foe)
    threat = [e for e in of(s["enemies"], "tank") if dist(e["point"], home) < CFG["home_radius"]]
    economy(s, todo, home, threat)
    harvest(s, todo, home)
    # точка сбора заводов у рубежа обороны
    for f in of(s["own"], "factory"):
        if f["progress"] >= 1 and f["id"] not in MEM["busyfac"]:
            MEM["busyfac"][f["id"]] = True
            todo.append((2, "rally", [f["id"]], {"point": mirror(CFG["defend"], team)}))
    todo.sort(key=lambda t: -t[0])
    for priority, action, ids, fields in todo[:3]:
        order(action, ids[:64], **fields)
        MEM["sent"].append((action, fields, ids))
        for uid in ids:
            MEM["orders"][uid] = (action, fields)
    army = of(s["own"], "tank")
    say = MEM["mode"] + ": танков " + str(len(army)) + ", Т2 " + str(sum(1 for t in army if is_t2(t))) + ", штаб Т" + str(s["economy"]["tier"])
    if say != MEM["said"] or s["turn"] % 30 == 0:
        MEM["said"] = say
        thought(CFG["name"], say, "")
