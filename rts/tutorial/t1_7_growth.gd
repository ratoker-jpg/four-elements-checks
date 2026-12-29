extends RefCounted
# Lesson 7: experience and the first modification. What is lacking to it is added, and he says so.
static func lesson()->Dictionary: return {"id":"growth","title":"Опыт","about":"Танк становится M1","needs":["builder","harvester","powerplant","separator","factory"],
	"tanks":[["wasp","smoky"],["wasp","smoky"],["hornet","railgun"]],"steps":[
	{"id":"growth.pick","face":"point","say":"Танк бьёт врага и набирает опыт. Этому чуть не хватало, я добавил. Щёлкни по нему.",
		"again":"Танк в кольце. Левой кнопкой.",
		"more":"Не видно его? Двигай камеру туда, куда показывает стрелка.",
		"start":func(t): t.season(),
		"done":func(t): return t.grown() or t.sel.own() and t.memory.pupil in t.sel.picked,
		"show":func(t): return t.on(t.memory.pupil)},
	{"id":"growth.up","face":"point","keys":["upgrade_hull","upgrade_gun"],"say":"Теперь выбирай: {upgrade_hull} улучшит корпус, {upgrade_gun} пушку. Бесплатно и сразу.",
		"again":"Кнопки «Корпус» и «Пушка» справа внизу. Любая, ошибиться нельзя.",
		"more":"Танк выбран? Жми {upgrade_hull}, будет крепче. Или {upgrade_gun}, будет злее.",
		"good":"Вырос! Теперь это M1, ступенью выше. Такими не разбрасывайся.",
		"done":func(t): return t.grown(),
		"show":func(t): return t.zones(["cmd:upgrade_hull","cmd:upgrade_gun"]) if t.sel.own() and t.memory.pupil in t.sel.picked else t.on(t.memory.pupil)},
]}
