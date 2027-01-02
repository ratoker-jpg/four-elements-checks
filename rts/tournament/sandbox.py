"""The lock of a tournament bot. The bot's text is never executed as it is. It is parsed to a tree, and a NEW tree is
built from it out of a fixed set of forms (Translator): every name of the bot gets a prefix, every call, attribute,
index and growing operation goes through a checking helper, every block counts its steps. Only plain values exist in there
(numbers, text, lists, dicts, sets, tuples), the bot's own functions and a fixed list of built-ins. There is no import, no
attribute of an object except the listed methods, no file, no process, no network. A second layer (an audit hook) forbids
those in the whole process anyway, and the broker adds a memory limit and a wall clock from outside.

Run by broker.py:  python -I -S -u sandbox.py     (talks JSON lines on stdin/stdout, never reads the bot's file itself)
"""
import ast, base64, json, math, sys

SIZE_LIST = 100_000
SIZE_TEXT = 200_000
INT_BITS = 1000
DEPTH = 40
SOURCE = 256 * 1024


class BotError(Exception):
    pass


class Budget(BaseException):      # not an Exception: a bot cannot catch it
    pass


class Brk(BaseException):
    pass


class Cnt(BaseException):
    pass


class Ret(BaseException):
    def __init__(self, value):
        self.value = value


METHODS = {
    list: {"append", "extend", "insert", "pop", "remove", "index", "count", "sort", "reverse", "copy", "clear"},
    dict: {"get", "keys", "values", "items", "pop", "setdefault", "update", "copy", "clear"},
    set: {"add", "discard", "remove", "union", "intersection", "difference", "symmetric_difference", "issubset",
          "issuperset", "isdisjoint", "copy", "pop", "clear", "update"},
    str: {"split", "rsplit", "join", "startswith", "endswith", "lower", "upper", "strip", "lstrip", "rstrip",
          "replace", "find", "count", "isdigit"},
    tuple: {"count", "index"},
}
MATH = ("sqrt", "hypot", "floor", "ceil", "atan2", "sin", "cos", "pi", "inf", "isfinite", "fabs", "log", "exp", "dist")


class MathBox:
    pass


def sized(value):
    if isinstance(value, str):
        if len(value) > SIZE_TEXT:
            raise BotError("слишком длинная строка")
    elif isinstance(value, (list, tuple, dict, set)):
        if len(value) > SIZE_LIST:
            raise BotError("слишком большой список")
    elif isinstance(value, int) and value.bit_length() > INT_BITS:
        raise BotError("слишком большое число")
    return value


LONG = (str, list, tuple, dict, set, range)


def length(value):
    return len(value) if isinstance(value, (str, list, tuple, dict, set, range)) else 0


class BoundMethod:
    def __init__(self, box, name):
        self.box = box
        self.name = name

    def __call__(self, *a, **k):        # used as key= of sorted and the like
        return getattr(self.box, self.name)(*a, **k)


class BotFunction:
    """A function of the bot: its keyword names are given the same prefix as everything else of the bot."""
    def __init__(self, machine, fn):
        self.m, self.fn = machine, fn

    def __call__(self, *args, **kwargs):
        m = self.m
        m.charge(2)
        if m.depth >= DEPTH:
            raise BotError("слишком глубокая рекурсия")
        m.depth += 1
        try:
            if kwargs:
                return self.fn(*args, **{"b_" + k: v for k, v in kwargs.items()})
            return self.fn(*args)
        finally:
            m.depth -= 1


# ---------- the translation: a NEW tree is built out of a fixed set of forms, nothing of the bot's tree passes as it is ----------
# Every name of the bot gets the prefix "b_", so it can never name a helper ("_h_...") or anything of Python ("__...__").
# No attribute and no index of the bot is left bare: they go through the helpers, which check the kind of the value.
def _name(text, store=False):
    return ast.Name(id=text, ctx=ast.Store() if store else ast.Load())


def _call(helper, *args):
    return ast.Call(func=_name("_h_" + helper), args=list(args), keywords=[])


def _const(v):
    return ast.Constant(value=v)


def _list(items):
    return ast.List(elts=list(items), ctx=ast.Load())


def cost(*nodes):
    return sum(1 for n in nodes if n is not None for x in ast.walk(n) if isinstance(x, (ast.expr, ast.keyword)))


def own_cost(node):
    """The price of a statement without the blocks inside it: they pay for themselves each time they run."""
    t = type(node)
    if t in (ast.If, ast.While):
        return 1 + (cost(node.test) if t is ast.If else 0)
    if t is ast.For:
        return 1 + cost(node.iter)
    if t in (ast.FunctionDef, ast.Try):
        return 1
    return 1 + cost(*ast.iter_child_nodes(node))


class Translator:
    PLAIN = (ast.Sub, ast.Div, ast.FloorDiv)
    CHECKED = {ast.Add: "add", ast.Mult: "mul", ast.Mod: "mod", ast.Pow: "pow", ast.BitOr: "bor", ast.BitAnd: "band",
               ast.BitXor: "bxor"}
    COMPARE = (ast.Eq, ast.NotEq, ast.Lt, ast.LtE, ast.Gt, ast.GtE, ast.Is, ast.IsNot, ast.In, ast.NotIn)

    def __init__(self):
        self.temps = 0

    def temp(self):
        self.temps += 1
        return "_h_t%d" % self.temps

    def module(self, tree):
        out = ast.Module(body=self.block(tree.body) or [ast.Pass()], type_ignores=[])
        return ast.fix_missing_locations(out)

    def block(self, body, extra=0):
        out = []
        price = extra + sum(own_cost(n) for n in body)
        if price:
            out.append(ast.Expr(value=_call("c", _const(price))))
        for node in body:
            try:
                made = self.stmt(node)
            except BotError as e:
                if not hasattr(e, "line"):
                    e.line = node.lineno
                raise
            for m in made:
                ast.copy_location(m, node)
            out.extend(made)
        return out

    def stmt(self, node):
        t = type(node)
        if t is ast.Expr:
            return [ast.Expr(value=self.expr(node.value))]
        if t is ast.Assign:
            if len(node.targets) == 1:
                return self.assign(node.targets[0], self.expr(node.value))
            keep = self.temp()
            out = [ast.Assign(targets=[_name(keep, True)], value=self.expr(node.value))]
            for target in node.targets:
                out += self.assign(target, _name(keep))
            return out
        if t is ast.AnnAssign:
            return self.assign(node.target, self.expr(node.value)) if node.value is not None else [ast.Pass()]
        if t is ast.AugAssign:
            return self.augment(node)
        if t is ast.If:
            return [ast.If(test=self.expr(node.test), body=self.block(node.body) or [ast.Pass()], orelse=self.block(node.orelse))]
        if t is ast.While:
            return [ast.While(test=self.expr(node.test), body=self.block(node.body, 1 + cost(node.test)),
                              orelse=self.block(node.orelse))]
        if t is ast.For:
            before = []
            if type(node.target) is ast.Name:
                target = _name("b_" + node.target.id, True)
            else:
                keep = self.temp()
                target, before = _name(keep, True), self.assign(node.target, _name(keep))
            body = self.block(node.body, 1 + cost(node.target))
            for m in before:
                ast.copy_location(m, node)
            return [ast.For(target=target, iter=_call("iter", self.expr(node.iter)), body=before + body,
                            orelse=self.block(node.orelse))]
        if t is ast.FunctionDef:
            if node.decorator_list:
                raise BotError("декораторы не поддерживаются")
            name = "b_" + node.name
            made = ast.FunctionDef(name=name, args=self.arguments(node.args), body=self.block(node.body) or [ast.Pass()],
                                   decorator_list=[], returns=None)
            return [made, ast.Assign(targets=[_name(name, True)], value=_call("fn", _name(name)))]
        if t is ast.Return:
            return [ast.Return(value=None if node.value is None else self.expr(node.value))]
        if t in (ast.Break, ast.Continue, ast.Pass):
            return [t()]
        if t in (ast.Global, ast.Nonlocal):
            return [t(names=["b_" + n for n in node.names])]
        if t is ast.Import:
            if any(a.name != "math" or a.asname for a in node.names):
                raise BotError("import запрещён (есть только math)")
            return [ast.Pass()]
        if t is ast.Delete:
            if not all(type(x) is ast.Subscript for x in node.targets):
                raise BotError("del только для элементов списка или словаря")
            return [ast.Delete(targets=[ast.Subscript(value=_call("box", self.expr(x.value)), slice=self.index(x.slice),
                                                      ctx=ast.Del())]) for x in node.targets]
        if t is ast.Raise:
            value = _const(None) if node.exc is None else self.expr(node.exc)
            return [ast.Raise(exc=_call("err", value), cause=None)]
        if t is ast.Assert:
            return [ast.If(test=ast.UnaryOp(op=ast.Not(), operand=self.expr(node.test)),
                           body=[ast.Raise(exc=_call("err", _const("assert")), cause=None)], orelse=[])]
        if t is ast.Try:
            return [self.attempt(node)]
        raise BotError("не поддерживается: %s" % t.__name__)

    def attempt(self, node):
        # a jump out of "finally" would swallow the end of the turn's quota
        for part in node.finalbody:
            if any(isinstance(x, (ast.Return, ast.Break, ast.Continue)) for x in ast.walk(part)):
                raise BotError("return, break и continue внутри finally не поддерживаются")
        handlers = []
        if node.handlers:
            first = node.handlers[0]
            keep = self.temp()
            body = [ast.Expr(value=_call("caught", _name(keep)))]
            if first.name:
                body.append(ast.Assign(targets=[_name("b_" + first.name, True)], value=_call("word", _name(keep))))
            for m in body:
                ast.copy_location(m, first)
            handlers.append(ast.ExceptHandler(type=_name("_h_Exception"), name=keep, body=body + self.block(first.body)))
            ast.copy_location(handlers[0], first)
        return ast.Try(body=self.block(node.body) or [ast.Pass()], handlers=handlers,
                       orelse=self.block(node.orelse) if handlers else [], finalbody=self.block(node.finalbody))

    def arguments(self, a):
        if a.vararg or a.kwarg or a.posonlyargs:
            raise BotError("*args и **kwargs в своих функциях не поддерживаются")
        plain = lambda x: ast.arg(arg="b_" + x.arg, annotation=None)
        return ast.arguments(posonlyargs=[], args=[plain(x) for x in a.args], vararg=None,
                             kwonlyargs=[plain(x) for x in a.kwonlyargs],
                             kw_defaults=[None if d is None else self.expr(d) for d in a.kw_defaults], kwarg=None,
                             defaults=[self.expr(d) for d in a.defaults])

    def assign(self, target, value):
        t = type(target)
        if t is ast.Name:
            return [ast.Assign(targets=[_name("b_" + target.id, True)], value=value)]
        if t is ast.Subscript:
            keep = self.temp()
            return [ast.Assign(targets=[_name(keep, True)], value=value),
                    ast.Expr(value=_call("set", self.expr(target.value), self.index(target.slice), _name(keep)))]
        if t in (ast.Tuple, ast.List):
            names, rest = [], []
            for e in target.elts:
                keep = self.temp()
                if type(e) is ast.Starred:
                    names.append(ast.Starred(value=_name(keep, True), ctx=ast.Store()))
                    rest += self.assign(e.value, _name(keep))
                else:
                    names.append(_name(keep, True))
                    rest += self.assign(e, _name(keep))
            return [ast.Assign(targets=[ast.Tuple(elts=names, ctx=ast.Store())], value=_call("unpack", value))] + rest
        raise BotError("присваивать свойствам объектов нельзя")

    def augment(self, node):
        op = type(node.op)
        if op not in self.PLAIN and op not in self.CHECKED:
            raise BotError("такая операция не поддерживается")

        def combine(old, new):
            if op is ast.Add:
                return _call("iadd", old, new)
            if op in self.CHECKED:
                return _call(self.CHECKED[op], old, new)
            return ast.BinOp(left=old, op=op(), right=new)

        target = node.target
        if type(target) is ast.Name:
            name = "b_" + target.id
            return [ast.Assign(targets=[_name(name, True)], value=combine(_name(name), self.expr(node.value)))]
        if type(target) is ast.Subscript:
            box, key = self.temp(), self.temp()
            return [ast.Assign(targets=[_name(box, True)], value=self.expr(target.value)),
                    ast.Assign(targets=[_name(key, True)], value=self.index(target.slice)),
                    ast.Expr(value=_call("set", _name(box), _name(key),
                                         combine(_call("get", _name(box), _name(key)), self.expr(node.value))))]
        raise BotError("присваивать свойствам объектов нельзя")

    def index(self, node):
        if type(node) is ast.Slice:
            return _call("slice", *[_const(None) if x is None else self.expr(x) for x in (node.lower, node.upper, node.step)])
        return self.expr(node)

    def items(self, elts):
        return [ast.Starred(value=_call("iter", self.expr(e.value)), ctx=ast.Load()) if type(e) is ast.Starred else self.expr(e)
                for e in elts]

    def generators(self, gens):
        out = []
        for g in gens:
            if g.is_async:
                raise BotError("async не поддерживается")
            ifs = [_call("c", _const(1 + cost(*g.ifs)))] + [self.expr(c) for c in g.ifs]
            out.append(ast.comprehension(target=self.target(g.target), iter=_call("iter", self.expr(g.iter)), ifs=ifs, is_async=0))
        return out

    def target(self, node):
        if type(node) is ast.Name:
            return _name("b_" + node.id, True)
        if type(node) in (ast.Tuple, ast.List):
            return ast.Tuple(elts=[self.target(e) for e in node.elts], ctx=ast.Store())
        if type(node) is ast.Starred:
            return ast.Starred(value=self.target(node.value), ctx=ast.Store())
        raise BotError("во включении можно присваивать только именам")

    def expr(self, node):
        made = self.make(node)
        return ast.copy_location(made, node)

    def make(self, node):
        t = type(node)
        if t is ast.Constant:
            if node.value is None or type(node.value) in (int, float, str, bool):
                return _const(sized(node.value))
            raise BotError("такая константа не поддерживается")
        if t is ast.Name:
            return _name("b_" + node.id)
        if t is ast.BinOp:
            op = type(node.op)
            if op in self.PLAIN:
                return ast.BinOp(left=self.expr(node.left), op=op(), right=self.expr(node.right))
            if op in self.CHECKED:
                return _call(self.CHECKED[op], self.expr(node.left), self.expr(node.right))
            raise BotError("такая операция не поддерживается")
        if t is ast.UnaryOp:
            op = type(node.op)
            if op in (ast.Not, ast.USub, ast.UAdd):
                return ast.UnaryOp(op=op(), operand=self.expr(node.operand))
            raise BotError("такая операция не поддерживается")
        if t is ast.BoolOp:
            return ast.BoolOp(op=type(node.op)(), values=[self.expr(e) for e in node.values])
        if t is ast.Compare:
            if not all(type(op) in self.COMPARE for op in node.ops):
                raise BotError("такая операция не поддерживается")
            if len(node.ops) == 1 and type(node.ops[0]) in (ast.In, ast.NotIn):
                return _call("in" if type(node.ops[0]) is ast.In else "notin", self.expr(node.left), self.expr(node.comparators[0]))
            return ast.Compare(left=self.expr(node.left), ops=[type(op)() for op in node.ops],
                               comparators=[self.expr(e) for e in node.comparators])
        if t is ast.IfExp:
            return ast.IfExp(test=self.expr(node.test), body=self.expr(node.body), orelse=self.expr(node.orelse))
        if t is ast.Call:
            args = _list(self.items(node.args))
            keys, values = [], []
            for k in node.keywords:
                keys.append(None if k.arg is None else _const(k.arg))
                values.append(self.expr(k.value))
            more = [ast.Dict(keys=keys, values=values)] if keys else []
            if type(node.func) is ast.Attribute:
                return _call("method", self.expr(node.func.value), _const(node.func.attr), args, *more)
            return _call("call", self.expr(node.func), args, *more)
        if t is ast.Attribute:
            return _call("attr", self.expr(node.value), _const(node.attr))
        if t is ast.Subscript:
            return _call("get", self.expr(node.value), self.index(node.slice))
        if t is ast.List:
            return _list(self.items(node.elts))
        if t is ast.Tuple:
            return ast.Tuple(elts=self.items(node.elts), ctx=ast.Load())
        if t is ast.Set:
            return ast.Set(elts=self.items(node.elts))
        if t is ast.Dict:
            return ast.Dict(keys=[None if k is None else self.expr(k) for k in node.keys], values=[self.expr(v) for v in node.values])
        if t in (ast.ListComp, ast.GeneratorExp, ast.SetComp):
            kind = ast.SetComp if t is ast.SetComp else ast.ListComp
            return _call("sized", kind(elt=self.expr(node.elt), generators=self.generators(node.generators)))
        if t is ast.DictComp:
            return _call("sized", ast.DictComp(key=self.expr(node.key), value=self.expr(node.value),
                                               generators=self.generators(node.generators)))
        if t is ast.JoinedStr:
            return _call("join", _list(self.expr(v) for v in node.values))
        if t is ast.FormattedValue:
            spec = _const("") if node.format_spec is None else self.expr(node.format_spec)
            return _call("fmt", self.expr(node.value), spec)
        if t is ast.Lambda:
            body = ast.Subscript(value=ast.Tuple(elts=[_call("c", _const(1 + cost(node.body))), self.expr(node.body)], ctx=ast.Load()),
                                 slice=_const(1), ctx=ast.Load())
            return _call("fn", ast.Lambda(args=self.arguments(node.args), body=body))
        if t is ast.NamedExpr:
            return ast.NamedExpr(target=_name("b_" + node.target.id, True), value=self.expr(node.value))
        raise BotError("не поддерживается: %s" % t.__name__)


class Machine:
    def __init__(self, steps):
        self.limit = steps
        self.left = steps
        self.depth = 0
        self.prints = []
        self.allowed = set()       # the built-in callables a bot may call
        self.approved = None       # the one code object the audit hook lets run
        self.env = {"__builtins__": {}, "__name__": "bot"}
        self.install()

    def charge(self, n=1):
        self.left -= n
        if self.left < 0:
            raise Budget("кончился запас шагов на ход (%d)" % self.limit)
        return True

    def reset(self):
        self.left = self.limit
        self.depth = 0

    # ---------- built-ins ----------
    def put(self, name, value):
        self.env["b_" + name] = value

    def give(self, name, fn):
        self.put(name, fn)
        self.allowed.add(fn)

    def get(self, name):
        return self.env.get("b_" + name)

    def install(self):
        def rng(*a):
            r = range(*a)
            if len(r) > SIZE_LIST:
                raise BotError("слишком длинный range")
            return r

        def power(a, b, m=None):
            self.guard_pow(a, b)
            return pow(a, b) if m is None else pow(a, b, m)

        def show(*a, sep=" "):
            if len(self.prints) < 20:
                self.prints.append(str(sep).join(self.text(x) for x in a)[:300])

        plain = {
            "len": len, "min": min, "max": max, "sum": sum, "abs": abs, "round": round, "int": int, "float": float,
            "bool": bool, "list": list, "dict": dict, "tuple": tuple, "set": set, "sorted": sorted, "any": any,
            "all": all, "divmod": divmod, "isinstance": isinstance,
            "range": rng, "pow": power, "print": show, "str": str,
            "reversed": lambda x: list(reversed(x)),
            "enumerate": lambda x, start=0: list(enumerate(x, start)),
            "zip": lambda *a: list(zip(*a)),
            "map": lambda f, *a: list(map(f, *a)),
            "filter": lambda f, x: list(filter(f, x)),
        }
        for name, fn in plain.items():
            self.give(name, fn)
        box = MathBox()
        self.math = box
        self.put("math", box)
        self.mathfns = {}
        for name in MATH:
            value = getattr(math, name)
            self.mathfns[name] = value
            if callable(value):
                self.allowed.add(value)
        self.give("ValueError", lambda *a: BotError(" ".join(self.text(x) for x in a)))
        self.give("Exception", lambda *a: BotError(" ".join(self.text(x) for x in a)))
        for name in ("c", "call", "method", "attr", "get", "set", "box", "slice", "iter", "unpack", "sized", "join", "fmt",
                     "add", "iadd", "mul", "mod", "pow", "bor", "band", "bxor", "in", "notin", "err", "caught", "word"):
            self.env["_h_" + name] = getattr(self, "h_" + name)
        self.env["_h_fn"] = lambda fn: BotFunction(self, fn)
        self.env["_h_Exception"] = Exception

    def text(self, value):
        # depth-limited str: nested shared lists would take forever to print
        def walk(v, d):
            self.charge()
            if d > 6:
                return "..."
            if isinstance(v, (list, tuple)):
                return "[" + ", ".join(walk(x, d + 1) for x in list(v)[:100]) + "]"
            if isinstance(v, dict):
                return "{" + ", ".join(walk(k, d + 1) + ": " + walk(x, d + 1) for k, x in list(v.items())[:100]) + "}"
            if isinstance(v, str):
                return v[:1000]
            if v is None or isinstance(v, (bool, int, float)):
                return str(v)
            if isinstance(v, BotError):
                return str(v)[:300]
            return "<...>"
        return walk(value, 0)[:SIZE_TEXT]

    def guard_pow(self, a, b):
        if isinstance(a, int) and isinstance(b, int) and abs(a) > 1 and (b > 200 or a.bit_length() * b > INT_BITS):
            raise BotError("слишком большая степень")

    # ---------- what the translated text calls ----------
    h_c = charge

    def h_attr(self, box, name):
        if box is self.math:
            if name in self.mathfns:
                return self.mathfns[name]
            raise BotError("в math нет '%s'" % name)
        if name not in METHODS.get(type(box), ()):
            raise BotError("свойство '%s' недоступно (у словарей берите d['key'])" % name)
        return BoundMethod(box, name)

    def h_method(self, box, name, args, kwargs=None):
        kind = type(box)
        # the short way for the methods bots call most: same checks, no object made for the call
        if kind in (list, dict) and name in ("append", "get") and not kwargs:
            self.left -= 1
            if name == "get" and kind is dict:
                return box.get(*args)
            if name == "append" and kind is list and len(box) < SIZE_LIST:
                box.append(*args)
                return None
        return self.h_call(self.h_attr(box, name), args, kwargs)

    def h_call(self, fn, args, kwargs=None):
        big = 0
        for a in args:
            if type(a) in LONG:
                big += len(a)
        if big >= 10:
            self.charge(big // 10)
        kind = type(fn)
        if kind is BotFunction:
            return fn(*args, **kwargs) if kwargs else fn(*args)
        if kind is BoundMethod:
            box = fn.box
            self.charge(length(box) // 10)
            if fn.name in ("extend", "join", "update"):
                for a in args:
                    if type(a) is range:
                        self.charge(len(a) // 10)
            out = getattr(box, fn.name)(*args, **(kwargs or {}))
            sized(box)
            return sized(out)
        try:
            known = fn in self.allowed
        except TypeError:
            known = False
        if not known:
            raise BotError("это нельзя вызвать")
        if fn is str:
            return self.text(args[0]) if args else ""
        return sized(fn(*args, **(kwargs or {})))

    def h_get(self, box, key):
        if type(box) not in (list, tuple, dict, str, range):
            raise BotError("по индексу берут из списка, словаря или строки")
        value = box[key]
        if type(key) is slice:
            self.charge(length(value) // 10)
        return value

    def h_box(self, box):
        if type(box) not in (list, dict):
            raise BotError("присваивать можно только в список или словарь")
        return box

    def h_set(self, box, key, value):
        self.h_box(box)[key] = value
        sized(box)

    def h_slice(self, a, b, c):
        return slice(a, b, c)

    def h_iter(self, value):
        kind = type(value)
        if kind is range:
            return value
        if kind in (list, tuple, str, dict, set) or kind.__name__ in ("dict_keys", "dict_values", "dict_items"):
            return list(value)
        raise BotError("это нельзя перебрать")

    def h_unpack(self, value):
        return self.h_iter(value)

    def h_sized(self, value):
        return sized(value)

    def h_join(self, parts):
        return sized("".join(x if type(x) is str else self.text(x) for x in parts))

    def h_fmt(self, value, spec):
        if spec:
            if len(spec) > 12 or any(int(n) > 100 for n in "".join(c if c.isdigit() else " " for c in spec).split()):
                raise BotError("слишком широкий формат")
            if type(value) not in (int, float, str, bool):
                raise BotError("формат только для числа или строки")
            return format(value, spec)
        return self.text(value)

    def checked(self, out, a, b):
        kind = type(out)
        if kind is float or kind is bool:
            return out
        if kind is not int:
            self.charge((length(a) + length(b)) // 10)
        return sized(out)

    def h_add(self, a, b):
        return self.checked(a + b, a, b)

    def h_iadd(self, a, b):
        if type(a) is list:      # like Python: the same list grows
            self.charge((length(a) + length(b)) // 10)
            a.extend(self.h_iter(b))
            return sized(a)
        return self.checked(a + b, a, b)

    def h_mul(self, a, b):
        if type(a) is not float and type(b) is not float:
            for seq, n in ((a, b), (b, a)):
                if isinstance(seq, (str, list, tuple)) and isinstance(n, int):
                    if len(seq) * n > (SIZE_TEXT if isinstance(seq, str) else SIZE_LIST):
                        raise BotError("слишком большой результат")
        return self.checked(a * b, a, b)

    def h_mod(self, a, b):
        if isinstance(a, str):
            raise BotError("формат через % не поддерживается, есть f-строки")
        return self.checked(a % b, a, b)

    def h_pow(self, a, b):
        self.guard_pow(a, b)
        return self.checked(a ** b, a, b)

    def h_bor(self, a, b):
        return self.checked(a | b, a, b)

    def h_band(self, a, b):
        return self.checked(a & b, a, b)

    def h_bxor(self, a, b):
        return self.checked(a ^ b, a, b)

    def h_in(self, a, b):
        if type(b) is list or type(b) is str or type(b) is tuple:
            self.charge(len(b) // 10)
        return a in b

    def h_notin(self, a, b):
        return not self.h_in(a, b)

    def h_err(self, value):
        return value if isinstance(value, BotError) else BotError("raise" if value is None else self.text(value))

    def h_caught(self, e):
        if isinstance(e, (MemoryError, RecursionError)):
            raise e

    def h_word(self, e):
        return complaint(e)

    # ---------- loading and running ----------
    def load(self, source):
        if len(source) > SOURCE:
            raise BotError("файл бота больше %d КиБ" % (SOURCE // 1024))
        tree = ast.parse(source, "bot.py")
        built = Translator().module(tree)
        RUNNING.append(built)
        return compile(built, "bot.py", "exec")

    def run(self, code):
        self.approved = code
        RUNNING.append(code)
        exec(code, self.env)


def complaint(e):
    if isinstance(e, NameError) and "'b_" in str(e):
        return "нет имени '%s'" % str(e).split("'b_", 1)[1].split("'")[0]
    text = str(e)[:300] if isinstance(e, BotError) else "%s: %s" % (type(e).__name__, str(e)[:200])
    return text.replace("'b_", "'").replace(" b_", " ")


def line_of(e):
    line, tb = getattr(e, "line", None), e.__traceback__
    while tb is not None:
        if tb.tb_frame.f_code.co_filename == "bot.py":
            line = tb.tb_lineno
        tb = tb.tb_next
    return line if line is not None else "?"


RUNNING = []      # translated trees and their code: all the audit hook lets be compiled and executed


def plain(value, depth=0, budget=None):
    """Only JSON values leave the sandbox."""
    budget = budget if budget is not None else [2000]
    budget[0] -= 1
    if budget[0] < 0 or depth > 5:
        raise BotError("приказ слишком большой")
    if value is None or type(value) in (bool, str):
        return value[:300] if type(value) is str else value
    if type(value) is int:
        return sized(value)
    if type(value) is float:
        if not math.isfinite(value):
            raise BotError("в приказе не число")
        return value
    if type(value) in (list, tuple):
        return [plain(v, depth + 1, budget) for v in value]
    if type(value) is dict:
        return {str(k)[:40]: plain(v, depth + 1, budget) for k, v in value.items() if type(k) is str}
    raise BotError("в приказе можно только числа, строки, списки и словари")


class Player:
    def __init__(self, source, limits, book=None):
        self.limits = limits
        self.m = Machine(int(limits["steps_per_turn"]) * int(limits["think_turns"]))
        self.orders = []
        self.think = None
        self.skipped = 0
        self.fog = None
        self.m.give("order", self.order)
        self.m.give("thought", self.thought)
        self.m.give("visible", lambda p: self.seen(p, "visible"))
        self.m.give("explored", lambda p: self.seen(p, "explored"))
        self.m.give("dist", lambda a, b: math.hypot(a[0] - b[0], a[1] - b[1]))
        book = book or {}
        self.land = book.get("map")
        self.height_rule = book.get("book", {}).get("height", {})
        self.m.put("BOOK", book.get("book", {}))
        self.m.give("height", self.height)
        self.m.give("passable", self.passable)
        self.m.give("high_ground", self.high_ground)
        self.tree = self.m.load(source)
        self.loaded = False

    def order(self, type, units, queued=False, **params):
        if len(self.orders) >= int(self.limits["commands_per_turn"]):
            self.skipped += 1
            return False
        if isinstance(units, str):
            units = [units]
        self.orders.append(plain({"units": units, "queued": bool(queued), "order": {**params, "type": type}}))
        return True

    # ---------- the ground, which a player sees too ----------
    def cell(self, p):
        land = self.land
        if not land:
            return -1
        x = int((p[0] - land["origin"][0]) // land["step"])
        z = int((p[1] - land["origin"][1]) // land["step"])
        return z * land["width"] + x if 0 <= x < land["width"] and 0 <= z < land["height"] else -1

    def height(self, p):
        i = self.cell(p)
        return self.land["ground"][i] if i >= 0 else 0.0

    def passable(self, p):
        i = self.cell(p)
        return i >= 0 and self.land["open"][i] == "1"

    def high_ground(self, shooter, target):
        """The multiplier of damage by the difference of height."""
        rule = self.height_rule
        if not rule.get("on"):
            return 1.0
        rise = self.height(shooter) - self.height(target)
        return rule["down"] if rise > rule["step"] else rule["up"] if rise < -rule["step"] else 1.0

    # ---------- the thought shown to the spectator ----------
    def thought(self, goal, why="", need="", plans=None, chosen="", steps=None, changed=""):
        short = lambda v, n=300: self.m.text(v)[:n]
        out = {"goal": short(goal), "why": short(why), "need": short(need)}
        if plans is not None:
            rows = []
            for p in list(plans)[:16]:
                if type(p) is dict:
                    rows.append({"plan": short(p.get("plan", "")), "expect": short(p.get("expect", ""))})
                elif type(p) in (list, tuple):
                    rows.append({"plan": short(p[0] if p else ""), "expect": short(p[1] if len(p) > 1 else "")})
                else:
                    rows.append({"plan": short(p), "expect": ""})
            out["plans"] = rows
        if chosen != "":
            out["chosen"] = short(chosen)
        if steps is not None:
            out["steps"] = [short(x, 200) for x in list(steps)[:24]]
        if changed:
            out["changed"] = short(changed, 600)      # why the bot changed its mind
        self.think = out

    def seen(self, p, which):
        f = self.fog
        if not f:
            return False
        x = int(math.floor(p[0] - f["origin"][0]))
        z = int(math.floor(p[1] - f["origin"][1]))
        if not (0 <= x < f["width"] and 0 <= z < f["height"]):
            return False
        i = (z * f["words"]) * 64 + x
        return bool(f[which][i >> 3] >> (i & 7) & 1)

    def turn(self, state):
        self.orders, self.think, self.skipped = [], None, 0
        self.m.prints = []
        self.m.reset()
        fog = state.pop("fog", None)
        self.fog = None
        if fog:
            self.fog = {"origin": fog["origin"], "width": fog["width"], "height": fog["height"], "words": fog["words_per_row"],
                        "visible": base64.b64decode(fog["visible"]), "explored": base64.b64decode(fog["explored"])}
        error = ""
        try:
            if not self.loaded:
                self.m.run(self.tree)
                self.loaded = True
            fn = self.m.get("turn")
            if type(fn) is not BotFunction:
                raise BotError("в боте нет функции turn(state)")
            fn(state)
        except Budget as e:
            error = str(e)
        except BotError as e:
            error = "строка %s: %s" % (line_of(e), complaint(e))
        except RecursionError:
            error = "слишком глубокая вложенность"
        except MemoryError:
            error = "не хватило памяти"
        except Exception as e:
            error = "строка %s: %s" % (line_of(e), complaint(e))
        # a turn that went wrong orders nothing: the side stands
        return {"orders": [] if error else self.orders, "thought": self.think, "error": error,
                "prints": self.m.prints, "skipped": self.skipped, "steps": self.m.limit - max(self.m.left, 0)}


# ---------- the process ----------
BANNED = ("open", "os.", "subprocess.", "socket.", "ctypes.", "winreg.", "import", "shutil.", "glob.", "_winapi.",
          "msvcrt.", "exec", "compile", "pty.", "webbrowser.", "urllib.", "http.", "ftplib.", "smtplib.", "mmap.",
          "tempfile.", "signal.", "syslog.", "sys._getframe", "sys.settrace", "sys.setprofile", "fcntl.", "resource.")


def lockdown():
    """From here on the process may only read its pipe and write to it: a second wall, should the first one leak."""
    def hook(event, args):
        # parsing the bot's own text is the one compile left
        if event == "compile" and len(args) > 1 and args[1] == "bot.py":
            return
        if event in ("compile", "exec") and args and any(args[0] is c for c in RUNNING):
            return
        if event.startswith(BANNED):
            raise PermissionError("запрещено в замке: " + event)
    sys.addaudithook(hook)


def main():
    sys.stdin.reconfigure(encoding="utf-8")
    sys.stdout.reconfigure(encoding="utf-8")
    sys.setrecursionlimit(3000)
    out = sys.stdout
    sys.stdout = sys.stderr
    first = json.loads(sys.stdin.readline())
    json.dumps({"warm": "ё"})
    lockdown()
    player, broken = None, ""
    try:
        player = Player(first["source"], first["limits"], first.get("book"))
    except (SyntaxError, ValueError) as e:
        broken = "ошибка в тексте бота: %s" % str(e)[:200]
    except BotError as e:
        broken = str(e)
    except (RecursionError, MemoryError):
        broken = "бот слишком сложный, не разобрать"
    for line in sys.stdin:
        state = json.loads(line)
        if player is None:
            reply = {"orders": [], "thought": None, "error": broken, "prints": [], "skipped": 0, "steps": 0}
        else:
            reply = player.turn(state)
        out.write(json.dumps(reply) + "\n")
        out.flush()


if __name__ == "__main__":
    main()
