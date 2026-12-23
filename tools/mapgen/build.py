"""One map from its recipe and seed, checked."""
import json
from pathlib import Path
from .check import inspect
from .decor import finish
from .recipes import RECIPES


def make(name, seed):
    data = finish(RECIPES[name](seed))
    bad, facts = inspect(data)
    return data, bad, facts


def trial(job):
    name, seed, folder = job
    try:
        data, bad, facts = make(name, seed)
    except AssertionError as e:
        return name, seed, [f'рецепт: {e}'], {}
    if folder:
        Path(folder, f'{name}_{seed}.json').write_text(json.dumps(data, ensure_ascii=False), encoding='utf8')
    return name, seed, bad, facts
