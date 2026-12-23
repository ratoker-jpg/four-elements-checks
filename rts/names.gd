extends RefCounted
# How the player calls the hulls, the guns, the workers and the buildings. The one list: the hangar, the factory, the cards, the hints and the results take
# the names from here. The keys are what the files, the fight and the saved settings know them by, they never change.
const HULLS={"wasp":"Васп","hornet":"Хорнет","hunter":"Хантер","viking":"Викинг","dictator":"Диктатор","titan":"Титан","mammoth":"Мамонт"}
const GUNS={"smoky":"Смоки","railgun":"Рельса","flamethrower":"Огнемёт","freeze":"Фриз","thunder":"Гром","isida":"Изида","twins":"Твинс","ricochet":"Рикошет","shotgun":"Молот","vulcan":"Вулкан"}
const WORKERS={"builder":"Строитель","harvester":"Сборщик"}
const BUILDINGS={"hq":"Штаб","separator":"Сепаратор","powerplant":"Электростанция","factory":"Завод"}
# The same workers inside a sentence: who, whom (also "there is no"), many of them ("not more than three").
const CASES={"builder":["строитель","строителя","строителей"],"harvester":["сборщик","сборщика","сборщиков"]}
static func who(kind:String)->String: return CASES[kind][0]
static func whom(kind:String)->String: return CASES[kind][1]
static func many(kind:String)->String: return CASES[kind][2]
static func of(id:String)->String: return HULLS.get(id,GUNS.get(id,WORKERS.get(id,BUILDINGS.get(id,id))))
static func kit(hull:String,gun:String)->String: return HULLS[hull]+" + "+GUNS[gun]
