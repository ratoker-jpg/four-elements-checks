extends RefCounted
# The order of the lessons and the words of the commander that belong to none of them. A lesson of T2: its own file, one more line here.
const LIST=[
	preload("res://rts/tutorial/t1_1_look.gd"),
	preload("res://rts/tutorial/t1_2_builder.gd"),
	preload("res://rts/tutorial/t1_3_ore.gd"),
	preload("res://rts/tutorial/t1_4_factory.gd"),
	preload("res://rts/tutorial/t1_5_orders.gd"),
	preload("res://rts/tutorial/t1_6_fight.gd"),
	preload("res://rts/tutorial/t1_7_growth.gd"),
	preload("res://rts/tutorial/t1_8_win.gd"),
]
const NAME="Батя"           # the only place of his name
const MONEY="Пусто в кармане? На, держи. Но я тебе не банк."
const BACK={
	"builder":"Строителя угробили. Держи нового, этого береги.",
	"harvester":"Сборщиков не осталось. Вот новый, не теряй.",
	"house":"Здание снесли. Я поставил новое, работаем дальше.",
	"tank":"Танки кончились. Дал новых, стоят у штаба."}
const END="Снёс! Ворчать мне больше не на что. Теперь сам: начни с лёгкого бота. Проиграешь, не беда, все с этого начинали."
const LOST="Штаб потеряли. С кем не бывает. Давай этот урок ещё раз."
