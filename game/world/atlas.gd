extends RefCounted

const BLOCK := 72.0
const EDGE := 8
const SPAWN := Vector3(22, 0.25, 8)
const PLACES := {
	"square": [Vector2i(-1,-1),"Соборная площадь","СОБОРНАЯ ПЛОЩАДЬ"],
	"dealer": [Vector2i(1,2),"Автосалон Nexus Motors","NEXUS MOTORS"],
	"school": [Vector2i(4,2),"Городская школа","ШКОЛА / 03"],
	"nightclub": [Vector2i(1, 0), "Ночной клуб Nexus", "NEXUS NIGHT CLUB"],
	"airport": [Vector2i(3,-6),"Аэропорт Nexus","NEXUS AIRPORT"],
	"armory": [Vector2i(2, 0), "Магазин снаряжения", "АРСЕНАЛ / 12"],
	"radio": [Vector2i(0, 0), "Радио «Волна»", "ВОЛНА  /  91.6"],
	"shop": [Vector2i(-1, 0), "Кооператив «Маяк»", "МАЯК  /  МАРКЕТ"],
	"depot": [Vector2i(2, 1), "Депо прилива", "ДЕПО  /  04"],
	"archive": [Vector2i(-2, -2), "Архив порта", "ПОРТОВЫЙ АРХИВ"],
	"mast": [Vector2i(1, -4), "Северная вышка", "РЕЛЕ  /  СЕВЕР"],
	"ferry": [Vector2i(-4, 2), "Паромная контора", "ПАРОМ  /  07"],
	"clinic": [Vector2i(3, -1), "Клиника «Линия»", "ЛИНИЯ  /  КЛИНИКА"],
	"garage": [Vector2i(0, 2), "Мастерская Ины", "ИНА  /  СЕРВИС"],
	"press": [Vector2i(-3, -4), "Редакция «Утро»", "УТРО  /  ПЕЧАТЬ"],
}
const POINT := Vector2(30, 12)
const DISTRICTS := ["Старый порт", "Медный квартал", "Северный эфир", "Соляные сады"]

static func door(id: String) -> Vector3:
	if id=="square": return Vector3(-36,.2,-33)
	if id=="airport": return Vector3(252,.15,-387)
	if not PLACES.has(id):
		var parts := id.split(":")
		var cell_id := Vector2i(int(parts[1]),int(parts[2]))
		var lot := int(parts[3])
		var rng := RandomNumberGenerator.new()
		rng.seed = (cell_id.x+17)*7717+(cell_id.y+22)*391
		var depth := 0.0
		for i in range(lot+1):
			rng.randf_range(15,21)
			depth = rng.randf_range(15,22)
			rng.randf_range(7,18)
			if cell_id.x>=0 and cell_id.y<0: rng.randf_range(4,31)
			rng.randi()
		return Vector3(cell_id.x*BLOCK+24+(lot%2)*26,.12,cell_id.y*BLOCK+26+floori(lot/2.0)*24-depth*.5-1.0)
	var a: Vector2i = PLACES[id][0]
	return Vector3(a.x * BLOCK + POINT.x, 0.12, a.y * BLOCK + POINT.y)

static func district(p: Vector3) -> String:
	return DISTRICTS[int(p.x >= 0.0) + 2 * int(p.z < 0.0)]

static func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / BLOCK), floori(p.z / BLOCK))

static func clamp_world(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -EDGE*BLOCK+1, EDGE*BLOCK-1), p.y, clampf(p.z, -EDGE*BLOCK+1, EDGE*BLOCK-1))

# The blocks are closed to traffic. Project both ends to their closest street,
# then select the shorter pair of connecting intersections.
static func street(p: Vector2) -> Array[Vector2]:
	var nearest := (p / BLOCK).round() * BLOCK
	if absf(nearest.x-p.x) < absf(nearest.y-p.y):
		var base := Vector2(nearest.x, floorf(p.y/BLOCK)*BLOCK)
		return [Vector2(nearest.x,p.y), base, base+Vector2.DOWN*BLOCK]
	var base := Vector2(floorf(p.x/BLOCK)*BLOCK,nearest.y)
	return [Vector2(p.x, nearest.y),base,base+Vector2.RIGHT*BLOCK]

static func route(start: Vector2, end: Vector2) -> PackedVector2Array:
	var a := street(start)
	var b := street(end)
	var points := PackedVector2Array([start, a[0]])
	if not (is_equal_approx(a[0].x,b[0].x) and is_equal_approx(fmod(a[0].x,BLOCK),0)) and not (is_equal_approx(a[0].y,b[0].y) and is_equal_approx(fmod(a[0].y,BLOCK),0)):
		var best := INF
		var pair := Vector2i(1,1)
		for i in [1,2]:
			for j in [1,2]:
				var cost := a[0].distance_to(a[i]) + absf(a[i].x-b[j].x) + absf(a[i].y-b[j].y) + b[0].distance_to(b[j])
				if cost < best:
					best = cost
					pair = Vector2i(i,j)
		points.append(a[pair.x])
		points.append(Vector2(b[pair.y].x,a[pair.x].y))
		points.append(b[pair.y])
	points.append(b[0])
	points.append(end)
	return points

static func building_id(cell_id: Vector2i, lot: int) -> String:
	return "building:%d:%d:%d"%[cell_id.x,cell_id.y,lot]

static func valid_room(id: String) -> bool:
	if PLACES.has(id): return id!="square"
	var p := id.split(":")
	if p.size()!=4 or p[0]!="building": return false
	for i in range(1,4):
		if not p[i].is_valid_int(): return false
	return int(p[1])>=-EDGE and int(p[1])<EDGE and int(p[2])>=-EDGE and int(p[2])<EDGE and int(p[3])>=0 and int(p[3])<4

static func room_name(id: String) -> String:
	if PLACES.has(id): return PLACES[id][1]
	var p := id.split(":")
	return ["Жилой дом","Кафе","Офис","Магазин"][posmod(int(p[1])+int(p[2])+int(p[3]),4)]

static func signal_phase(cell_id: Vector2i) -> int:
	var t := fmod(Time.get_ticks_msec()/1000.0 + posmod(cell_id.x*3+cell_id.y*5,12),28.0)
	return 0 if t<11.0 else (1 if t<13.0 else (2 if t<14.0 else (3 if t<25.0 else (4 if t<27.0 else 5))))

static func signal_allows(cell_id: Vector2i, along_x: bool) -> bool:
	var phase := signal_phase(cell_id)
	return phase==0 if along_x else phase==3
