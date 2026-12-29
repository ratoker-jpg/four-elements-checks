extends RefCounted
# Lesson 1: the camera. Every way counts: keys, the edge of the screen, the pressed wheel, the small map.
static func lesson()->Dictionary: return {"id":"look","title":"Осмотрись","about":"Камера и карта","needs":["builder","harvester"],"steps":[
	{"id":"look.pan","face":"calm","keys":["pan_left","pan_up","pan_down","pan_right"],"say":"Ну здравствуй. Я Батя, буду ворчать и помогать. Сперва осмотрись: подвигай камеру стрелками.",
		"again":"Можно без стрелок: упри мышь в край экрана, поедет само.",
		"more":"Ещё способ: зажми колесо мыши и тащи карту. Или щёлкни по маленькой карте внизу слева.",
		"good":"Вот, уже не слепой.",
		"done":func(t): return t.did("pan",2) or t.did("jump")},
	{"id":"look.home","face":"point","keys":["base"],"say":"Заблудишься, жми {base}: вернёшься к штабу. Снесут его, и ты проиграл.",
		"again":"Верни камеру к штабу. Клавиша {base}, она над Enter.",
		"more":"Не хочешь клавишу? Щёлкни на маленькой карте туда, куда показываю.",
		"good":"Дом на месте.",
		"start":func(t): t.memory.home_from=t.flags.get("jump",0),
		"done":func(t): return t.lived>.4 and t.near_home() and (t.flags.get("jump",0)>t.memory.home_from or t.lived>7.),
		"show":func(t): return t.on(t.sim.bases[t.me]) if not t.near_home() else {}},
	{"id":"look.near","face":"calm","say":"Теперь покрути колесо мыши. Глянь поближе, потом подальше.",
		"again":"От себя ближе, на себя дальше. Попробуй и так, и так.",
		"more":"Колесо между кнопками мыши. Сперва от себя, потом на себя.",
		"good":"Издалека воевать удобнее, вблизи красивее. Пошли работать.",
		"done":func(t): return t.did("nearer") and t.did("farther")},
]}
