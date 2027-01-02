"""One map from its recipe and seed, checked."""
import json
from pathlib import Path
from .check import inspect
from .decor import finish
from .compose import compose
from .layers import parse, why_not
from .recipes import RECIPES
from .bases import PLANS, draw_bases


def draw(name, seed):
    """name: a recipe of the first maps or a choice of layers, 'turn2.river.terraces.fat.green'."""
    if name in PLANS:
        return draw_bases(name, seed)
    if name in RECIPES:
        return finish(RECIPES[name](seed))
    words = parse(name)
    if why_not(words):
        raise AssertionError(why_not(words))
    L = compose(words, seed)
    data = finish(L)
    data['pieces'] = [[q[0], round(q[1], 1), round(q[2], 1)] for q in L.pieces]
    if L.riches == 'fat' and sum(q['class'] == 'endless' for q in data['ores']) < 3:
        raise AssertionError('в середине не хватило места богатству')
    if not L.objects:
        raise AssertionError('не нашлось места под объект')
    if L.height == 'terraces' and not L.summits:
        raise AssertionError('не нашлось места под горки')
    if len(data['pieces']) < 4:
        raise AssertionError('меньше четырёх кусочков на долю')
    return data


def make(name, seed):
    data = draw(name, seed)
    bad, facts = inspect(data)
    return data, bad, facts


def good(name, seed, tries=12):
    """The first map of this choice that passes, looking on from the seed. Returns (seed or None, data, facts, refusals)."""
    refused = []
    for s in range(seed, seed + tries):
        _, _, bad, facts, data = trial((name, s, None), True)
        if not bad:
            return s, data, facts, refused
        refused.append(bad)
    return None, None, {}, refused


def trial(job, whole=False):
    name, seed, folder = job
    try:
        data, bad, facts = make(name, seed)
    except AssertionError as e:
        return (name, seed, [f'рецепт: {e}'], {}) + ((None,) if whole else ())
    if folder:
        Path(folder, f'{name}_{seed}.json').write_text(json.dumps(data, ensure_ascii=False), encoding='utf8')
    return (name, seed, bad, facts) + ((data,) if whole else ())


def luck(job):
    """One more try of random(): a choice of its own and a seed of its own."""
    name, seed = job
    return good(name, seed, 1)
