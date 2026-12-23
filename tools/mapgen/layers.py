"""What a map may be made of. One word from every layer is a choice: 'turn2.river.terraces.fat.green'.
The tables below say what does not go together; the title and the line for the lobby come from the same words."""
import itertools

SEATS = dict(turn2=2, mirror=2, turn4=4, cross=4)
MODES = dict(turn2=['1x1'], mirror=['1x1'], turn4=['ffa', '2x2', '1x2'], cross=['2x2'])
SYMMETRY = list(SEATS)
SKELETON = ['open', 'lanes', 'ring', 'river', 'pass', 'thicket']
HEIGHT = ['flat', 'terraces', 'hill', 'ledge']
RICHES = ['scatter', 'fat', 'flanks', 'between']
GROUND = ['green', 'sand', 'snow', 'ash']
LAYERS = [SYMMETRY, SKELETON, HEIGHT, RICHES, GROUND]

# (words that may not meet, why)
FORBIDDEN = [
    (('mirror', 'river'), 'на оси зеркала река была бы прямой канавой'),
    (('turn4', 'open'), 'в открытом поле до соседа меньше 40 с'),
    (('cross', 'open'), 'в открытом поле до соседа меньше 40 с'),
    (('turn2', 'between'), 'соседей нет, есть только соперник'),
    (('mirror', 'between'), 'соседей нет, есть только соперник'),
    (('river', 'hill'), 'середину занимает брод'),
    (('turn4', 'ring', 'fat', 'flat'), 'широкому кольцу не хватает 90 клеток'),
    (('turn4', 'ring', 'fat', 'terraces'), 'широкому кольцу не хватает 90 клеток'),
    (('cross', 'ring', 'fat', 'flat'), 'широкому кольцу не хватает 90 клеток'),
    (('cross', 'ring', 'hill'), 'кольцо вокруг холма открывает врагу прямую дорогу'),
    (('turn4', 'lanes', 'terraces'), 'горкам не хватает места между стенами'),
    (('cross', 'river', 'terraces'), 'горкам не хватает места между стенами'),
    (('cross', 'lanes', 'terraces'), 'горкам не хватает места между стенами'),
    (('cross', 'ring', 'terraces'), 'плато баз упирается в кольцо'),
    (('ring', 'hill', 'scatter'), 'кольцо вокруг бедного холма: в середину незачем ехать'),
    (('thicket', 'sand'), 'в пустыне чащи не бывает'),
    (('thicket', 'terraces'), 'горкам не хватает места между деревьями'),
    (('mirror', 'open'), 'без стены между соседями бой у ворот с первой минуты'),
    (('open', 'flat', 'flanks'), 'голое поле с двумя кучами: одна дорога на все партии'),
    (('lanes', 'ledge'), 'уступ закрывает среднюю дорогу'),
    (('ring', 'ledge'), 'уступ закрывает выезд на кольцо'),
    (('turn4', 'ledge'), 'место уступа занимает скала, из-за которой соседу далеко'),
    (('cross', 'ledge'), 'место уступа занимает скала, из-за которой врагу далеко'),
]


def why_not(words):
    for bad, why in FORBIDDEN:
        if all(w in words for w in bad):
            return why
    return None


def parse(text):
    words = text.split('.')
    if len(words) != 5 or any(w not in layer for w, layer in zip(words, LAYERS)):
        raise ValueError(f'not a choice: {text}')
    return tuple(words)


def every(seats=None):
    return [q for q in itertools.product(*LAYERS) if not why_not(q) and (seats is None or SEATS[q[0]] == seats)]


def different(a, b):
    """Another way to drive or another place of the riches, and one more layer besides."""
    return (a[1] != b[1] or a[3] != b[3]) and sum(x != y for x, y in zip(a, b)) >= 2


NAME = dict(
    open=dict(green='Луговина', sand='Пустошь', snow='Тундра', ash='Пепелище'),
    lanes=dict(green='Три дороги', sand='Три русла', snow='Три тропы', ash='Три разлома'),
    ring=dict(green='Кольцо', sand='Песчаный круг', snow='Ледяное кольцо', ash='Жерло'),
    river=dict(green='Броды', sand='Сухая река', snow='Студёная река', ash='Кипящая река'),
    thicket=dict(green='Чаща', sand='Чаща', snow='Зимний лес', ash='Горелый лес'))
NAME['pass'] = dict(green='Хребет', sand='Рыжий хребет', snow='Белый хребет', ash='Чёрный хребет')
# the second word tells two maps of one skeleton and ground apart
EPITHET = dict(scatter='россыпь', fat='жирный центр', flanks='богатые края', between='богатая межа')

DRIVE = dict(
    open='Поле без стен: обойти можно отовсюду.',
    lanes='Три дороги за скалами, между ними не свернуть.',
    ring='Дорога кольцом, внутрь пускают только ворота.',
    river='Река и три перехода: держи переправу.',
    thicket='Чаща: ездят по просекам, засада за поворотом.')
DRIVE['pass'] = 'Хребет: врага пускают только перевалы.'
RICH = dict(scatter='Залежи мелкие и повсюду.', fat='Всё богатство в середине.', flanks='Огромные залежи по краям.', between='Огромная залежь на меже с соседом.')
HIGH = dict(flat='', terraces='Много горок с подъёмами.', hill='Кто на холме, тот держит центр.', ledge='С уступа достают до чужих построек.')
SEAT = dict(turn2='', mirror='Базы рядом, за стеной.', turn4='', cross='Союзник под боком.')


def title(q):
    return NAME[q[1]][q[4]]


def idea(q):
    """At most three sentences: the lobby has two lines for it. The way of driving always, then what is rarer."""
    parts = [DRIVE[q[1]], RICH[q[3]], HIGH[q[2]] or SEAT[q[0]]]
    return ' '.join(p for p in parts if p)
