extends RefCounted
# How the player calls the hulls, the guns, the workers and the buildings. The one list: the hangar, the factory, the cards, the hints and the results take
# the names from here. The keys are what the files, the fight and the saved settings know them by, they never change.
const HULLS={"wasp":"Васп","hornet":"Хорнет","hunter":"Хантер","viking":"Викинг","dictator":"Диктатор","titan":"Титан","mammoth":"Мамонт"}
const GUNS={"smoky":"Смоки","railgun":"Рельса","flamethrower":"Огнемёт","freeze":"Фриз","thunder":"Гром","isida":"Изида","twins":"Твинс","ricochet":"Рикошет","shotgun":"Молот","vulcan":"Вулкан"}
const WORKERS={"builder":"Строитель","harvester":"Сборщик"}
const BUILDINGS={"hq":"Штаб","separator":"Сепаратор","powerplant":"Электростанция","factory":"Завод","laboratory":"Лаборатория"}
# The same workers inside a sentence: who, whom (also "there is no"), many of them ("not more than three").
const CASES={"builder":["строитель","строителя","строителей"],"harvester":["сборщик","сборщика","сборщиков"]}
# What is under fire, in the words of the alarm. The headquarters is the match itself, then the other buildings, then the machines.
const UNDER_FIRE={"hq":"Штаб под огнём","separator":"Ломают сепаратор","powerplant":"Ломают электростанцию","factory":"Ломают завод","laboratory":"Ломают лабораторию",
	"turret":"Ломают турель","radar":"Ломают радар","outpost":"Ломают Форпост","workshop":"Ломают оружейный цех","market":"Ломают Торговый центр","reactor":"Ломают реактор","shield":"Ломают генератор щита"}
static func alarm(kind:String)->String: return UNDER_FIRE.get(kind,"Нас атакуют")
static func weight(text:String)->int: return 2 if text==UNDER_FIRE.hq else (1 if text in UNDER_FIRE.values() else 0)
# "By what": the damage of all guns of a kind, the blows taken by all hulls of a kind.
const BY={"smoky":"Смоки","railgun":"Рельсой","flamethrower":"Огнемётом","freeze":"Фризом","thunder":"Громом","isida":"Изидой","twins":"Твинсом","ricochet":"Рикошетом","shotgun":"Молотом","vulcan":"Вулканом",
	"wasp":"Васпами","hornet":"Хорнетами","hunter":"Хантерами","viking":"Викингами","dictator":"Диктаторами","titan":"Титанами","mammoth":"Мамонтами"}
# The halves of the pairs: the name and what it does; {x} are the numbers of the rules (reports/59_contract.md), "|" the same without them "|" the same for a small screen.
const PERKS={"smoky_crit":["Крит","{chance} на удар ×{damage}, издали слабее|иногда бьёт вдвое|{chance}, удар ×{damage}"],"smoky_reload":["Скорострел","перезарядка быстрее на {reload}|быстрее перезаряжается|перезарядка −{reload}"],
	"railgun_quick":["Быстрый спуск","выстрел раньше на {charge}|меньше ждёт перед выстрелом|задержка −{charge}"],"railgun_whole":["Первый удар","+{damage} урона по целому танку|сильнее бьёт по целому танку|по целым +{damage}"],
	"isida_revive":["Реанимация","поднимает подбитый танк, {hp} прочности|поднимает подбитый танк|вернёт {hp}"],"isida_vampire":["Вампир","лечит себя на {heal} урона|лечит себя своим уроном|лечится на {heal}"],
	"wasp_steady":["Устойчивость","толчки слабее на {shake}|труднее опрокинуть|толчки −{shake}"],"wasp_eye":["Глазастый","видит дальше на {sight}|видит дальше|обзор +{sight}"],
	"viking_ram":["Таран","бьёт корпусом с разгона, {damage} урона|бьёт корпусом с разгона|удар корпусом: {damage}"],"viking_close":["Нахрап","вблизи урон по нему меньше на {armour}|чем ближе враг, тем крепче|вблизи −{armour}"],
	"titan_cover":["Прикрытие","берёт на себя {share} урона соседей|берёт на себя урон соседей|закроет от {share}"],"titan_return":["Обратка","возвращает {share} урона|возвращает часть урона|вернёт {share}"],
	"freeze_brittle":["Хрупкость","замороженный получает до +{damage} урона от всех|замороженный получает больше урона от всех|по мёрзлым +{damage}"],"freeze_deep":["Глубокий холод","враг оттаивает на {thaw} медленнее|враг дольше не оттаивает|оттаивание −{thaw}"],
	"shotgun_last":["Последний патрон","последний выстрел обоймы сильнее на {damage}|последний выстрел обоймы сильнее|последний +{damage}"],"shotgun_clip":["Быстрая обойма","обойма набивается быстрее на {charge}|обойма набивается быстрее|обойма −{charge}"],
	"vulcan_fury":["Ярость","перегретый бьёт сильнее на {damage}|перегретый бьёт сильнее|в перегреве +{damage}"],"vulcan_cool":["Выдержка","стреляет до перегрева дольше на {time}|дольше стреляет до перегрева|до перегрева +{time}"],
	"hornet_dodge":["Увёртка","на ходу получает урона меньше, до −{armour}|на ходу получает меньше урона|на ходу до −{armour}"],"hornet_rover":["Вездеход","по траве быстрее на {speed}, как по дороге, вода не тормозит|трава и вода не тормозят|трава и вода +{speed}"],
	"hunter_aim":["Стабилизатор","попадания сбивают прицел слабее на {shake}|попадания слабее сбивают прицел|тряска −{shake}"],"hunter_agile":["Манёвр","разгон, тормоз и поворот быстрее на {turn}|быстрее разгоняется и поворачивает|манёвр +{turn}"],
	"mammoth_march":["Марш","едет быстрее на {speed}|едет быстрее|ход +{speed}"],"mammoth_coffin":["Гроб","получает урона на {armour} меньше, ход −{speed}, Изида лечит на {heal} слабее|крепче, но ползёт, Изида лечит слабее|крепкий, но ползёт"],
	"separator_elements":["Больше элементов","из {raw} сырья {elements_n} и {minerals_n}, обычно {usual_e} и {usual_m}|больше элементов, меньше минералов|+{elements_more}"],"separator_minerals":["Больше минералов","из {raw} сырья {minerals_n} и {elements_n}, обычно {usual_m} и {usual_e}|больше минералов, меньше элементов|+{minerals_more}"],
	"factory_belt":["Конвейер","танки быстрее на {time}|танки собираются быстрее|сборка −{time}"],"factory_temper":["Закалка","новый танк уже с опытом {xp}|новый танк уже с опытом|опыт {xp}"]}
static func plural(n:int,one:String,few:String,many_:String)->String:
	var t=n%100
	if t>10 and t<15: return "%d %s"%[n,many_]
	return "%d %s"%[n,one if n%10==1 else (few if n%10 in [2,3,4] else many_)]
static func elements(n:int)->String: return plural(n,"элемент","элемента","элементов")
static func minerals(n:int)->String: return plural(n,"минерал","минерала","минералов")
static func who(kind:String)->String: return CASES[kind][0]
static func whom(kind:String)->String: return CASES[kind][1]
static func many(kind:String)->String: return CASES[kind][2]
static func of(id:String)->String: return HULLS.get(id,GUNS.get(id,WORKERS.get(id,BUILDINGS.get(id,id))))
static func kit(hull:String,gun:String)->String: return HULLS[hull]+" + "+GUNS[gun]
