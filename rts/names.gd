extends RefCounted
# How the player calls the hulls, the guns, the workers and the buildings. The one list: the hangar, the factory, the cards, the hints and the results take
# the names from here. The keys are what the files, the fight and the saved settings know them by, they never change.
const HULLS={"wasp":"Рейдер","hornet":"Корсар","hunter":"Страж","viking":"Варяг","dictator":"Крейсер","titan":"Цитадель","mammoth":"Монолит"}
const GUNS={"smoky":"Гвоздь","railgun":"Рельса","flamethrower":"Пламя","freeze":"Стужа","thunder":"Фугас","isida":"Тесла","twins":"Близнецы","ricochet":"Рикошет","shotgun":"Картечь","vulcan":"Шквал"}
# A word said about one of them ends as its name does: who is not here is "he" (Готов Рейдер, Готова Цитадель, Пламя открыто, Близнецы открыты).
const SHE=["titan","railgun","freeze","isida","shotgun"]
const IT=["flamethrower"]
const THEY=["twins"]
static func agree(id:String,he:String,she:String,it:String,they:String)->String: return she if id in SHE else (it if id in IT else (they if id in THEY else he))
const WORKERS={"builder":"Строитель","harvester":"Сборщик"}
const BUILDINGS={"hq":"Штаб","separator":"Сепаратор","powerplant":"Электростанция","factory":"Завод","laboratory":"Лаборатория","turret":"Турель","radar":"Радар","outpost":"Форпост","workshop":"Оружейный цех","market":"Торговый центр","reactor":"Форсажный реактор","shield":"Генератор щита"}
# The same workers inside a sentence: who, whom (also "there is no"), many of them ("not more than three").
const CASES={"builder":["строитель","строителя","строителей"],"harvester":["сборщик","сборщика","сборщиков"]}
# What is under fire, in the words of the alarm. The headquarters is the match itself, then the other buildings, then the machines.
const UNDER_FIRE={"hq":"Штаб под огнём","separator":"Ломают сепаратор","powerplant":"Ломают электростанцию","factory":"Ломают завод","laboratory":"Ломают лабораторию",
	"turret":"Ломают турель","radar":"Ломают радар","outpost":"Ломают Форпост","workshop":"Ломают оружейный цех","market":"Ломают Торговый центр","reactor":"Ломают реактор","shield":"Ломают генератор щита"}
static func alarm(kind:String)->String: return UNDER_FIRE.get(kind,"Нас атакуют")
static func weight(text:String)->int: return 2 if text==UNDER_FIRE.hq else (1 if text in UNDER_FIRE.values() else 0)
# "Whom" is to be raised: what a perk asks for.
const WHOM={"smoky":"Гвоздь","railgun":"Рельсу","flamethrower":"Пламя","freeze":"Стужу","thunder":"Фугас","isida":"Теслу","twins":"Близнецов","ricochet":"Рикошет","shotgun":"Картечь","vulcan":"Шквал",
	"wasp":"Рейдера","hornet":"Корсара","hunter":"Стража","viking":"Варяга","dictator":"Крейсер","titan":"Цитадель","mammoth":"Монолит"}
static func raise(id:String,level:int)->String: return "Сначала доведи %s до M%d"%[WHOM.get(id,of(id)),level]
# The halves of the pairs: the name and what it does; {x} are the numbers of the rules (reports/59_contract.md), "|" the same without them "|" the same for a small screen.
const PERKS={"smoky_crit":["Крит","в среднем {chance} на удар ×{damage}, шанс растёт до крита, издали слабее|шанс растёт, пока не ударит вдвое|в среднем {chance}, удар ×{damage}"],"smoky_reload":["Скорострел","перезарядка быстрее на {reload}|быстрее перезаряжается|перезарядка −{reload}"],
	"railgun_quick":["Быстрый спуск","выстрел раньше на {charge}|меньше ждёт перед выстрелом|задержка −{charge}"],"railgun_whole":["Первый удар","+{damage} урона, если корпус и щит целы|сильнее, пока корпус и щит целы|по целым +{damage}"],
	"isida_revive":["Реанимация","поднимает подбитый танк, {hp} прочности|поднимает подбитый танк|вернёт {hp}"],"isida_vampire":["Вампир","лечит себя на {heal} урона|лечит себя своим уроном|лечится на {heal}"],
	"wasp_steady":["Устойчивость","толчки слабее на {shake}|труднее опрокинуть|толчки −{shake}"],"wasp_eye":["Глазастый","видит дальше на {sight}|видит дальше|обзор +{sight}"],
	"viking_ram":["Таран","таран: основа {damage} урона, по лёгким и с разгона больше, раз в {pause} с|таранит с разгона|таран {damage}, раз в {pause} с"],"viking_close":["Нахрап","вблизи урон по нему меньше на {armour}|чем ближе враг, тем крепче|вблизи −{armour}"],
	"titan_cover":["Прикрытие","соседу в {radius} м урона меньше на {share}, сама получает {felt} удара|прикрывает соседа рядом|соседу −{share}"],"titan_return":["Обратка","возвращает {share} урона|возвращает часть урона|вернёт {share}"],
	"freeze_brittle":["Хрупкость","замороженный получает до +{damage} урона от всех|замороженный получает больше урона от всех|по мёрзлым +{damage}"],"freeze_deep":["Глубокий холод","враг оттаивает на {thaw} медленнее|враг дольше не оттаивает|оттаивание −{thaw}"],
	"shotgun_last":["Последний патрон","последний выстрел обоймы сильнее на {damage}|последний выстрел обоймы сильнее|последний +{damage}"],"shotgun_clip":["Быстрая обойма","обойма набивается быстрее на {charge}|обойма набивается быстрее|обойма −{charge}"],
	"vulcan_fury":["Ярость","перегретый бьёт сильнее на {damage}|перегретый бьёт сильнее|в перегреве +{damage}"],"vulcan_cool":["Выдержка","стреляет до перегрева дольше на {time}|дольше стреляет до перегрева|до перегрева +{time}"],
	"hornet_dodge":["Увёртка","на ходу получает урона меньше, до −{armour}|на ходу получает меньше урона|на ходу до −{armour}"],"hornet_rover":["Вездеход","по траве быстрее на {speed}, как по дороге, вода не тормозит|трава и вода не тормозят|по траве +{speed}"],
	"hunter_aim":["Стабилизатор","попадания сбивают прицел слабее на {shake}|попадания слабее сбивают прицел|тряска −{shake}"],"hunter_agile":["Манёвр","разгон, тормоз и поворот быстрее на {turn}|быстрее разгоняется и поворачивает|манёвр +{turn}"],
	"mammoth_march":["Марш","едет быстрее на {speed}|едет быстрее|ход +{speed}"],"mammoth_coffin":["Гроб","получает урона на {armour} меньше, ход −{speed}, Тесла лечит на {heal} слабее|крепче, но ползёт, Тесла лечит слабее|крепкий, но ползёт"],
	"flamethrower_soot":["Копоть","пока враг горит, Тесла чинит его на {heal} слабее|горящего Тесла чинит хуже|починка −{heal}"],"flamethrower_scorch":["Выжженная земля","чужая земля под огнём выгорает на {time} с|огонь выжигает чужую землю|земля на {time} с"],
	"dictator_tower":["Вышка","из низины видит тех, кто на высоте, и сам виден им|видит тех, кто на высоте|видит высоту"],"dictator_shield":["Щит","свой щит {strength} прочности, через {quiet} с без попаданий набирается снова|щит, который набирается без попаданий|щит {strength}"],
	"thunder_wide":["Широкий взрыв","взрыв шире на {blast}, урон меньше на {damage}|взрыв шире, урон меньше|взрыв +{blast}"],"thunder_narrow":["Тугой заряд","урон больше на {damage}, взрыв уже на {blast}|бьёт больнее, взрыв уже|урон +{damage}"],
	"twins_spin":["Раскрутка","по одной цели стреляют всё чаще, перезарядка до {reload} быстрее|по одной цели стреляют всё чаще|по одной цели −{reload}"],"twins_ball":["Мощный шар","с шансом {chance} шар бьёт на {damage} сильнее|иногда вылетает шар посильнее|{chance}: урон +{damage}"],
	"ricochet_next":["В соседа","после танка шар отскакивает в ближнего врага до {radius} м, урон там меньше на {share}|от танка отскакивает в соседнего врага|соседу −{share} урона"],"ricochet_straight":["Прямой удар","урон больше на {damage}, шар не отскакивает|бьёт больнее, но без отскока|урон +{damage}"],
	"separator_elements":["Больше элементов","из {raw} сырья {elements_n} и {minerals_n}, обычно {usual_e} и {usual_m}|больше элементов, меньше минералов|+{elements_more}"],"separator_minerals":["Больше минералов","из {raw} сырья {minerals_n} и {elements_n}, обычно {usual_m} и {usual_e}|больше минералов, меньше элементов|+{minerals_more}"],
	"turret_light":["Против лёгких","по лёгким корпусам урон сильнее на {damage}|бьёт лёгкие корпуса сильнее|по лёгким +{damage}"],"turret_heavy":["Против тяжёлых","по тяжёлым корпусам урон сильнее на {damage}|бьёт тяжёлые корпуса сильнее|по тяжёлым +{damage}"],
	"radar_far":["Дальний слух","слышит врага дальше на {ring}|слышит дальше|слух +{ring}"],"radar_count":["Счёт целей","называет, сколько примерно машин идёт|называет число машин|число машин"],
	"outpost_fast":["Широкая земля","земля растёт заново и дальше, на {cells} клеток|земли станет больше|земля {cells} клеток"],"outpost_plot":["Готовый участок","земля радиусом {cells} клеток появляется сразу|участок сразу|радиус {cells} клеток"],
	"factory_belt":["Конвейер","сборка танка короче на {time}, выезд тот же|танки собираются быстрее|сборка −{time}"],"factory_temper":["Закалка","новый танк уже с опытом {xp}|новый танк уже с опытом|опыт {xp}"],
	# paid modifications: experience gives nothing there, so the same half gives a level of the gun (brief 430)
	"factory_temper_paid":["Закалка","новый танк сразу с пушкой M{gun_mod}|новый танк сразу с пушкой M{gun_mod}|пушка M{gun_mod}"],
	"harvester_cargo":["Большой кузов","возит за раз на {cargo} больше|возит за раз больше|кузов +{cargo}"],"harvester_speed":["Быстрый ход","ездит на {speed} быстрее|ездит быстрее|ход +{speed}"],
	# the body that cannot grow (R2.fixed_cargo): the same half makes the digging and the dumping quicker (brief 430)
	"harvester_cargo_fixed":["Быстрая погрузка","копает и выгружает на {work} быстрее|копает и выгружает быстрее|погрузка +{work}"],
	"builder_floor":["Вездеход","на чужой земле тормозит меньше на {floor}|на чужой земле тормозит меньше|чужая земля −{floor}"],"builder_fast":["Быстрая стройка","строит на {build} быстрее|строит быстрее|стройка +{build}"],
	"laboratory_fast":["Быстрая наука","изучает на {speed} быстрее|изучает быстрее|наука +{speed}"],"laboratory_cheap":["Дешёвая наука","элементы на {discount} дешевле|исследования дешевле|цена −{discount}"],
	"reactor_long":["Долгий разгон","разгон длится {time} с|разгон длится дольше|разгон {time} с"],"reactor_strong":["Сильный разгон","разгоняет здания на {boost}|разгоняет сильнее|разгон +{boost}"],
	"shield_wide":["Широкий щит","щит ещё на один танк|щит на большее число танков|+1 танк"],"shield_hard":["Крепкий щит","щит крепче на {strength}|щит крепче|крепость +{strength}"]}
# A percent after a perk (percents.gd): the name on its key, what it gives in short, what it does in words.
const PERCENTS={"damage":["Урон","+{damage}","Урон больше на {damage}"],"reload":["Перезарядка","−{reload}","Перезаряжается быстрее на {reload}"],
	"refill":["Перезарядка","−{reload}","Запас пополняется: время меньше на {reload}"],"turret":["Башня","+{turret}","Башня поворачивается быстрее на {turret}"],
	"deep":["Мороз","холод +{chill}","Замораживает быстрее на {chill}, конус уже на {cone}"],"wide":["Конус","шире +{cone}","Струя шире на {cone} и холодит соседей, холод слабее на {chill}"],
	"longburn":["Угли","горит +{stay}","Враг горит дольше на {stay}, загорается медленнее на {ignite}"],"quickburn":["Искра","жжёт +{ignite}","Поджигает быстрее на {ignite}, тухнет быстрее на {stay}"],
	"recharge":["Заряд","+{recharge}","Запас восстанавливается быстрее на {recharge}"],
	"cooling":["Обдув","+{time}","До перегрева стреляет дольше на {time}"],
	"medic":["Медик","ремонт +{heal}","Чинит своих сильнее на {heal}, себя лечит на {vampire} слабее"],"vampire":["Кровосос","урон +{damage}","Урон +{damage}, лечит себя на {self} больше, своих на {heal} слабее"],
	"hp":["Прочность","+{hp}","Прочности больше на {hp}"],"speed":["Скорость","+{speed}","Едет быстрее на {speed}"],
	"turn":["Поворот","+{turn}","Корпус поворачивает быстрее на {turn}"],"grip":["Сцепление","+{grip}","Меньше заносит, толчки слабее на {grip}"]}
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
