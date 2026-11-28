extends RefCounted
# type, location, HUD task, radio line, payout
const CHAPTERS := [
	["Частота прилива", [
		["desk","radio","Зайдите в студию и возьмите эфирную катушку.","Мара: Через час голос порта умолкнет. На этой катушке — запись того, кто глушит эфир.",0],
		["drive","depot","Привезите катушку на машине в депо.","Ина: Печать подлинная. В порту закрывают старые частоты. Держи плату за рейс.",140]]],
	["Запасной контур", [
		["buy","shop","Купите плавкую вставку в магазине «Маяк».","Продавец: Последняя вставка со склада. С ней старый передатчик снова оживёт.",0],
		["desk","mast","Установите вставку внутри северной вышки.","Мара: Слышишь второй канал? Это не шум моря. Городские архивы всё ещё передают.",190]]],
	["Чёрный реестр", [
		["desk","archive","В архиве получите реестр закрытых частот.","Архивист: Три улицы лишились связи до шторма. Отнеси реестр журналистам. Патруль уже рядом.",0],
		["clear","press","Сбросьте розыск и передайте реестр в редакцию.","Редактор: Дата, подпись, живые свидетели. Завтрашний номер будет о порте.",240]]],
	["Дежурный рейс", [
		["desk","clinic","Заберите аккумулятор для парома в клинике.","Диспетчер: Батарея держит заряд три минуты. На пристани ждут ночного рейса.",0],
		["timed","ferry","Доставьте аккумулятор на паром за 180 секунд.","Капитан: Огни вернулись. Я подтвержу в эфире всё, что видел в ту ночь.",260]]],
	["Открытый эфир", [
		["pulse","mast","Погасите три помеховых узла у вышки импульсом.","Ина: Спектр чист. Остался один голос. Твой.",0],
		["desk","radio","Вернитесь в студию и запустите прямой эфир.","Мара: Весь порт на связи. Слушатели сами назвали новую сеть — NEXUS. Мы в эфире.",450]]],
]
const CONTRACTS := [
	["Почтовый круг","depot","press",110],["Рецепты с причала","ferry","clinic",175],["Запчасти для Ины","shop","garage",95]
]
var chapter := 0
var step := 0
var timer := 0.0
var node_mask := 0
var nodes_hit: int:
	get: return (node_mask&1)+((node_mask>>1)&1)+((node_mask>>2)&1)
var side := -1
var parcels := 0

func done() -> bool: return chapter>=CHAPTERS.size()

func task() -> Array:
	return [] if done() else CHAPTERS[chapter][1][step]

func title() -> String: return "Город на связи" if done() else CHAPTERS[chapter][0]

func advance() -> void:
	if done(): return
	step += 1
	timer=0
	node_mask=0
	if step>=CHAPTERS[chapter][1].size():
		step=0
		chapter+=1
	if not done() and task()[0]=="timed": timer=180

func data() -> Dictionary:
	return {"chapter":chapter,"step":step,"timer":timer,"mask":node_mask,"side":side,"parcels":parcels}

func restore(s: Dictionary) -> void:
	chapter=clampi(int(s.get("chapter",0)),0,CHAPTERS.size())
	step=0 if done() else clampi(int(s.get("step",0)),0,CHAPTERS[chapter][1].size()-1)
	timer=clampf(float(s.get("timer",0)),0,180)
	node_mask=clampi(int(s.get("mask",(1<<clampi(int(s.get("hit",0)),0,2))-1)),0,6)
	side=clampi(int(s.get("side",-1)),-1,CONTRACTS.size()-1)
	parcels=maxi(0,int(s.get("parcels",0)))
