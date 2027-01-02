extends RefCounted
# Lesson 8: the headquarters of the rival, weak for this once, with two on guard.
static func lesson()->Dictionary: return {"id":"win","title":"Победа","about":"Снести вражеский штаб","needs":["builder","harvester","powerplant","separator","factory"],
	"tanks":[["wasp","smoky"],["wasp","smoky"],["wasp","smoky"],["hornet","railgun"],["hornet","railgun"]],
	"begin":func(t): t.weaken(),"steps":[
	{"id":"win.army","face":"point","keys":["assemble"],"cost":15,"say":"Пора сносить вражеский штаб. Туда ходят толпой: собери шесть танков.",
		"again":"Щёлкни по заводу и жми «Собрать», пока не наберёшь шесть. Старые тоже считаются.",
		"more":"Завод, потом {assemble} несколько раз. Зажмёшь Shift, закажет сразу пять.",
		"good":"С такими и к чёрту в гости можно.",
		"done":func(t): return t.army().size()>=6,
		"show":func(t): return {} if t.enough(6) else t.zone("cmd:assemble") if t.picked("factory") else t.on(t.first(t.mine("factory")))},
	{"id":"win.go","face":"point","keys":["army","attack_move"],"cost":15,"say":"Штаб на том конце карты, я его уже пощипал. Бери всех, жми {attack_move} и щёлкни по нему на маленькой карте.",
		"again":"{army}, {attack_move}, щелчок в дальний угол маленькой карты. Доедут и сами начнут.",
		"more":"Танки кончаются? Собери новых и веди опять кучей. Штаб чинится медленно, успеешь.",
		"done":func(t): return t.sim.winner>=0,
		"show":func(t): return t.at_army() if not t.picked("tank") else t.enemy_home()},
]}
