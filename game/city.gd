extends Node3D
const Flight = preload("res://actors/flight.gd")
const Atlas = preload("res://world/atlas.gd")
const World = preload("res://world/city_world.gd")
const Car = preload("res://actors/car.gd")
const Person = preload("res://actors/person.gd")
const Story = preload("res://systems/story.gd")
const Store = preload("res://systems/store.gd")
const Overlay = preload("res://ui/overlay.gd")
const Sound = preload("res://systems/sound.gd")

var online = preload("res://systems/online.gd").new()
var flight := Flight.new()
var flying: Node3D
var world := World.new()
var sounds := Sound.new()
var hud := Overlay.new()
var camera := Camera3D.new()
var player: Person
var vehicles: Array[Car] = []
var people: Array[Person] = []
var vehicle: Car
var last_car: Car
var story := Story.new()
var beacon := MeshInstance3D.new()
var jammer: Node3D
var playing := false
var death_timer := 0.0
var money := 90
var flight_climb := 0.0
var flight_descend := 0.0
var train_driving := false
var train_entry := Vector3.ZERO
var health := 100.0
var fight_delay := 0.0
var combo := 0
var combo_time := 0.0
var opponent: Person
var retaliation := 0.0
var kits := 1
var fuses := 0
var heat := 0.0
var pursuit_memory := 0.0
var boarding_car: Car
var boarding_driver: Person
var boarding_time := 0.0
var drive_look := false
var cooldown := 0.0
var injury_time := 0.0
var foot_time := 0.0
var spawn_time := 0.0
var save_time := 0.0
var preview_time := 0.0
var flash_left := 0.0
var view_yaw := -1.85
var view_pitch := -.09
var first_person := false
var manual_look := 0.0
var brake_time := 0.0
var gps := ""
var dialogue_index := 0
var pulse_upgrade := false
var options := {"quality":0,"resolution":1,"shadows":0,"effects":1,"sound":1}
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed=916
	online.game=self
	add_child(online)
	add_child(world)
	add_child(camera)
	camera.current=true
	camera.near=.12
	add_child(sounds)
	var layer:=CanvasLayer.new()
	add_child(layer)
	hud.game=self
	layer.add_child(hud)
	var saved:=Store.read_dict(Store.OPTIONS)
	for field in options:
		options[field]=clampi(int(saved.get(field,options[field])),0,2 if field in ["quality","resolution"] else 1)
	apply_options()
	var ring:=TorusMesh.new()
	ring.inner_radius=1.0
	ring.outer_radius=1.17
	ring.rings=24
	ring.ring_segments=6
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("55e7c0")
	ring.material=mat
	beacon.mesh=ring
	add_child(beacon)
	beacon.visible=false
	world.stream(Atlas.SPAWN,true)
	preview_camera()
	hud.show_page("main")
	get_tree().auto_accept_quit=false

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		if playing: save_game()
		get_tree().quit()
	elif what==NOTIFICATION_APPLICATION_PAUSED and playing: save_game()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST and hud.is_inside_tree(): command("pause")

func apply_options() -> void:
	world.radius=2+int(options.quality)
	world.focus=Vector2i(999,999)
	world.sun.shadow_enabled=bool(options.shadows)
	world.effects=bool(options.effects)
	camera.far=[290.0,390.0,510.0][int(options.quality)]
	get_viewport().scaling_3d_scale=[.65,.8,1.0][int(options.resolution)]
	AudioServer.set_bus_mute(0,not bool(options.sound))

func cycle_option(key: String, count: int) -> void:
	options[key]=(int(options[key])+1)%count
	apply_options()
	var data:=options.duplicate()
	data.version=1
	Store.write(Store.OPTIONS,data)

func has_save() -> bool: return not Store.read_dict(Store.FILE).is_empty()

func cleanup() -> void:
	online.disconnect_room()
	train_driving=false
	world.rail_manual=false
	opponent=null
	combo=0
	fight_delay=0.0
	combo_time=0.0
	if is_instance_valid(flying): flying.remove_meta("piloted")
	flying=null
	if world.interior!="": world.close_room()
	for c in vehicles: c.queue_free()
	vehicles.clear()
	for p in people: p.queue_free()
	people.clear()
	if player: player.queue_free()
	if jammer: jammer.queue_free()
	jammer=null
	vehicle=null
	last_car=null

func start_game(resume: bool) -> void:
	var s:=Store.read_dict(Store.FILE) if resume else {}
	cleanup()
	story=Story.new()
	story.restore(s.get("story",{}))
	money=maxi(0,int(s.get("money",90)))
	pulse_upgrade=bool(s.get("pulse_upgrade",false))
	kits=maxi(0,int(s.get("kits",1)))
	fuses=maxi(0,int(s.get("fuses",0)))
	health=clampf(float(s.get("hp",100)),1,100)
	heat=clampf(float(s.get("heat",0)),0,100)
	first_person=bool(s.get("first",false))
	gps=str(s.get("gps",""))
	if not Atlas.PLACES.has(gps): gps=""
	view_yaw=float(s.get("yaw",-1.52))
	view_pitch=-.10
	world.hour=clampf(float(s.get("hour",8.2)),0,23.999)
	world.weather=clampi(int(s.get("weather",0)),0,2)
	world.climate_time=clampf(float(s.get("climate_time",0)),0,100)
	world.climate_step=0
	var p:=read_position(s.get("position",[]),Atlas.SPAWN)
	world.stream(p,true)
	player=Person.new()
	player.setup(0,p)
	player.rotation.y=view_yaw
	add_child(player)
	var car_data: Dictionary=s.get("car",{})
	last_car=add_car(clampi(int(car_data.get("kind",0)),0,Car.NAMES.size()-1),read_position(car_data.get("p",[]),Vector3(25,.035,4.6)),float(car_data.get("yaw",-PI/2)))
	last_car.hp=clampf(float(car_data.get("hp",100)),0,100)
	last_car.claimed=true
	if bool(s.get("driving",false)): board(last_car,false)
	elif Atlas.valid_room(str(s.get("room",""))):
		player.position=world.open_room(s.room)
		view_yaw=0
	playing=true
	death_timer=0.0
	save_time=0
	injury_time=2
	spawn_time=0
	cooldown=0
	foot_time=0
	hud.show_page("")
	hud.toast("Мара: Курьер, приём. Дверь с бирюзовым кольцом — наша студия. Загляни к стойке." if s.is_empty() else "Радио «Волна». Смена продолжена.")
	update_goal()
	camera_follow(1)
	if s.is_empty():
		sounds.speak("intro")
		save_game()
	print("NEXUS CITY entered playable district")

func add_car(kind: int,p: Vector3,yaw: float,ai:=false) -> Car:
	var c:=Car.new()
	c.setup(kind,p,yaw,ai)
	vehicles.append(c)
	add_child(c)
	return c

func read_position(value: Variant,fallback: Vector3) -> Vector3:
	if value is not Array or value.size()!=3: return fallback
	for n in value:
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(n)): return fallback
	var p:=Atlas.clamp_world(Vector3(value[0],clampf(value[1],.1,3),value[2]))
	return p

func vec(p: Vector3) -> Array: return [p.x,p.y,p.z]

func save_game() -> bool:
	if not playing or not player or not last_car: return false
	var data: Dictionary={"version":1,"pulse_upgrade":pulse_upgrade,"money":money,"hp":health,"kits":kits,"fuses":fuses,"heat":heat,"first":first_person,"yaw":view_yaw,
		"hour":world.hour,"weather":world.weather,"climate_time":world.climate_time,"story":story.data(),"gps":gps,"room":world.interior,"position":vec(outdoor_position()),
		"driving":vehicle!=null,"car":{"kind":last_car.kind,"p":vec(last_car.position),"yaw":last_car.rotation.y,"hp":last_car.hp}}
	save_time=0
	var written:=Store.write(Store.FILE,data)
	if not written: hud.toast("Запись сохранения недоступна.")
	return written

func leave_to_menu() -> void:
	if not save_game(): return
	playing=false
	cleanup()
	beacon.hide()
	world.stream(Atlas.SPAWN,true)
	preview_camera()
	hud.show_page("main")

func outdoor_position() -> Vector3:
	if is_instance_valid(flying): return flying.position
	if world.interior!="": return Atlas.door(world.interior)
	if vehicle: return vehicle.position
	return player.position if player else Atlas.SPAWN

func stars() -> int: return clampi(ceili(heat/20),0,5)

func target_id() -> String:
	if gps!="": return gps
	if not story.done(): return story.task()[1]
	if story.side>=0: return story.CONTRACTS[story.side][2]
	return ""

func task_text() -> String:
	if story.done():
		return "Свободная смена. Поручения ждут у стоек города." if story.side<0 else "Доставка: "+str(Atlas.PLACES[story.CONTRACTS[story.side][2]][1])
	var value: String=story.task()[2]
	if story.task()[0]=="timed": value+="  %d с"%ceili(story.timer)
	if story.task()[0]=="pulse": value+="  %d / 3"%story.nodes_hit
	return value

func cargo_text() -> String:
	if story.done(): return "Пресс-карта независимой сети «Волна»."
	var items:=["Эфирная катушка","Комплект для реле","Архивный реестр","Аккумулятор","Ключ прямого эфира"]
	return "Груз: "+str(items[story.chapter]) if story.step==1 else "Сумка готова к приёму груза."

func near_door() -> String:
	var p:=outdoor_position()
	for id in Atlas.PLACES:
		if id!="square" and p.distance_to(Atlas.door(id))<4.9: return id
	for block in world.blocks.values():
		var entrances: Dictionary = block.get_meta("building_entrances", {})
		for key in entrances:
			if p.distance_to(entrances[key])<3.2: return str(key)
	return ""

func near_car() -> Car:
	if not player or world.interior!="": return null
	var best: Car=null
	var distance:=4.5
	for c in vehicles:
		var d:=player.position.distance_to(c.position)
		if d<distance and absf(c.speed)<6:
			best=c
			distance=d
	return best

func near_person() -> Person:
	if vehicle or world.interior!="": return null
	var best: Person=null
	var distance:=3.2
	for actor in people:
		if actor.stagger>0 or actor.fright>0 or (actor.role==3 and stars()>0): continue
		var d:=player.position.distance_to(actor.position)
		if d<distance:
			best=actor
			distance=d
	return best

func talk(actor: Person) -> void:
	var lines := ["Добрый день! Часы на Соборной площади снова идут.", "Если хотите увидеть весь центр, садитесь на кольцевую электричку.", "На площади играют музыканты. Через мост и налево.", "Слышали новости по радио?", "Добрый день. Соблюдайте правила движения.", "Патруль следит за порядком."]
	var index := 4+dialogue_index%2 if actor.role==3 else dialogue_index%4
	var duration := sounds.speak("street_%d"%index)
	actor.wait_time=duration
	actor.talk_time=duration
	var heading:=player.position-actor.position
	actor.rotation.y=atan2(-heading.x,-heading.z)
	hud.toast(lines[index],duration+.5)
	dialogue_index+=1

func prompt() -> String:
	if train_driving: return "ПОЕЗД • %d км/ч • Тяга %d%% • %s"%[roundi(absf(world.rail_speed)*3.6),roundi(world.rail_power*100),"R" if world.rail_reverse else "F"]
	if near_train(): return "F • Управлять поездом"
	if is_instance_valid(flying): return "W/S — тяга • A/D — поворот • SPACE — вверх • E — вниз • F — выход"
	if nearby_aircraft(): return "F • Пилотировать"
	if not player: return ""
	if world.interior!="":
		var rel:=player.position-world.room.position
		if rel.z>3: return "E   •   Выйти на улицу"
		if rel.z<-.65: return "E   •   Стойка — "+Atlas.room_name(world.interior)
		return "Стойка в глубине зала"
	var id:=near_door()
	if id!="": return "E   •   "+Atlas.room_name(id)
	if not vehicle:
		var c:=near_car()
		if c: return "F   •   За руль "+str(Car.NAMES[c.kind])
		if near_person(): return "E   •   Поговорить"
	return ""

func _input(event: InputEvent) -> void:
	if not hud.is_inside_tree(): return
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and hud.handle_touch(hud.make_input_local(event)):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key=event.physical_keycode
		if key==KEY_ESCAPE:
			command("pause")
		elif playing:
			if key==KEY_M: command("map")
			elif key==KEY_I: command("bag")
			elif hud.page=="":
				match key:
					KEY_E: command("use")
					KEY_F: command("car")
					KEY_V: command("fight")
					KEY_C: command("view")
					KEY_B: command("boost")
					KEY_R: command("rail_reverse")
					KEY_W: command("rail_up")
					KEY_S: command("rail_down")
					KEY_SPACE: command("brake")
			else: return
		else: return
	elif playing and hud.page.is_empty():
		if event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: look(event.relative)
		elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not hud.touch: command("pulse")

func look(delta: Vector2) -> void:
	view_yaw-=delta.x*.003
	view_pitch=clampf(view_pitch-delta.y*.0025,-1.05,.65)
	manual_look=1.6

func command(action: String) -> void:
	if death_timer>0.0 or is_instance_valid(boarding_car): return
	if action=="pause":
		if not playing:
			if hud.page!="main": hud.show_page("main")
		elif hud.page=="": hud.show_page("pause")
		else: hud.show_page("")
		return
	if not playing: return
	if action in ["map","bag"]:
		hud.show_page("" if hud.page==action else action)
		return
	if hud.page!="": return
	if is_instance_valid(flying):
		match action:
			"brake","flight_up": flight_climb=.8
			"flight_down": flight_descend=.8
			"car": leave_aircraft()
		return
	if train_driving:
		match action:
			"rail_up": world.rail_power=minf(1.0,world.rail_power+.25)
			"rail_down": world.rail_power=maxf(0.0,world.rail_power-.25)
			"brake": world.rail_power=0.0
			"rail_reverse":
				if absf(world.rail_speed)<.5: world.rail_reverse=not world.rail_reverse
			"car": leave_train()
		return
	match action:
		"view":
			first_person=not first_person
			camera_follow(1)
		"brake":
			if vehicle or is_instance_valid(flying): brake_time=.65
			elif player.is_on_floor(): player.velocity.y=6.4
		"use":
			if not is_instance_valid(flying): interact()
		"car":
			if is_instance_valid(flying): leave_aircraft()
			elif near_train(): enter_train()
			elif nearby_aircraft(): enter_aircraft(nearby_aircraft())
			elif vehicle: dismount()
			elif near_car(): begin_boarding(near_car())
		"pulse": pulse()
		"fight": fight()
		"boost":
			if vehicle and vehicle.activate_boost(): hud.toast("JET BOOST!",2.0)

func board(c: Car, alarm:=true) -> void:
	if alarm and c.autonomous:
		heat=minf(100,heat+21)
		hud.toast("Водитель вызвал патруль.")
	c.autonomous=false
	c.occupied=true
	c.claimed=true
	vehicle=c
	last_car=c
	player.hide()
	player.collision_layer=0
	player.collision_mask=0
	view_yaw=c.rotation.y
	view_pitch=-.12
	hud.queue_redraw()

func dismount() -> void:
	hud.pedal=0.0
	hud.pedal_id=-1
	if absf(vehicle.speed)>5:
		hud.toast("Снизьте скорость, чтобы выйти.",2)
		return
	var spot:=Vector3.ZERO
	var found:=false
	for offset in [Vector3(-2,0,0),Vector3(2,0,0),Vector3(0,0,3.3),Vector3(0,0,-3.3)]:
		var p:=vehicle.to_global(offset)+Vector3.UP*.15
		var query:=PhysicsShapeQueryParameters3D.new()
		var space:=CapsuleShape3D.new()
		space.radius=.36
		space.height=1.72
		query.shape=space
		query.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*.9)
		query.exclude=[vehicle.get_rid(),player.get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
			spot=p
			found=true
			break
	if not found:
		hud.toast("Оставьте место рядом с дверью.",2)
		return
	vehicle.occupied=false
	vehicle.rig.show()
	vehicle.dashboard.hide()
	vehicle.speed=0
	vehicle.velocity=Vector3.ZERO
	vehicle=null
	player.position=Atlas.clamp_world(spot)
	player.velocity=Vector3.ZERO
	player.show()
	player.collision_layer=1
	player.collision_mask=1

func interact() -> void:
	if world.interior!="":
		var rel:=player.position-world.room.position
		if rel.z>3:
			player.position=world.close_room()
			player.velocity=Vector3.ZERO
			view_yaw=0
			update_goal()
		elif rel.z<-.65:
			var id:=world.interior
			if not story.done() and story.task()[1]==id:
				var mode: String=story.task()[0]
				if mode=="clear" and stars()>0:
					hud.toast("Редакция ждёт, пока патруль отзовут.")
					return
				if mode in ["desk","clear"]:
					if story.chapter==1 and story.step==1: fuses=maxi(0,fuses-1)
					complete_task()
					return
			hud.show_page("counter")
		return
	var id:=near_door()
	if id=="":
		var actor:=near_person()
		if actor: talk(actor)
		return
	if not story.done() and story.task()[1]==id:
		var mode: String=story.task()[0]
		if mode in ["drive","timed"]:
			if mode=="drive" and not vehicle:
				hud.toast("Депо принимает катушку у машины. Подъедьте к двери.")
				return
			complete_task()
			return
	if vehicle:
		hud.toast("Остановитесь и выйдите из машины клавишей F.")
		return
	player.position=world.open_room(id)
	player.velocity=Vector3.ZERO
	view_yaw=0
	view_pitch=-.06
	update_goal()
	hud.toast("Подойдите к стойке в глубине зала. Выход — у противоположной стены.",3.5)

func complete_task() -> void:
	var t:=story.task()
	if t.is_empty(): return
	var duration := sounds.speak("story_%d"%(story.chapter*2+story.step))
	money+=int(t[4])
	if story.chapter==2 and story.step==0: heat=maxf(heat,35)
	story.advance()
	gps=""
	sounds.cue("tune")
	hud.toast(t[3]+("  +%d ₦"%t[4] if t[4]>0 else ""),maxf(8.5,duration+.5))
	update_goal()
	save_game()
	if story.done(): hud.show_page("ending")

func buy(item: String) -> void:
	var price:=35 if item=="fuse" else 40
	if money<price:
		hud.toast("Недостаточно средств. Заказы с оплатой есть в депо, «Маяке» и на пароме.")
		return
	money-=price
	if item=="fuse": fuses+=1
	else: kits+=1
	sounds.cue("coin")
	hud.toast("Покупка в сумке.")
	if item=="fuse" and not story.done() and story.task()[0]=="buy": complete_task()
	else: save_game()

func buy_pulse_upgrade() -> void:
	if world.interior!="armory" or pulse_upgrade: return
	if money<120:
		hud.toast("Недостаточно средств.")
		return
	money-=120
	pulse_upgrade=true
	sounds.cue("coin")
	hud.toast("Игровой импульсный модуль улучшен.")
	save_game()

func repair() -> void:
	if not last_car or last_car.position.distance_to(Atlas.door("garage"))>30: hud.toast("Припаркуйте машину в 30 метрах от мастерской.")
	elif last_car.hp>=99.9: hud.toast("Машина уже исправна.")
	elif money<65: hud.toast("Для ремонта нужно 65 ₦.")
	else:
		money-=65
		last_car.hp=100
		hud.toast("Ина: Машина готова.")
		save_game()

func heal() -> void:
	if health<100 and kits>0:
		kits-=1
		health=minf(100,health+55)
		sounds.cue("coin")
		save_game()

func accept_job(i: int) -> void:
	story.side=i
	gps=story.CONTRACTS[i][2]
	hud.toast("Заказ принят. Вручите посылку у стойки. Адрес отмечен на карте.")
	update_goal()
	save_game()

func finish_job() -> void:
	var reward: int=story.CONTRACTS[story.side][3]
	money+=reward
	story.side=-1
	story.parcels+=1
	gps=""
	hud.toast("Посылка вручена.  +%d ₦"%reward)
	sounds.cue("coin")
	update_goal()
	save_game()

func update_goal() -> void:
	beacon.visible=playing and world.interior=="" and target_id()!=""
	if beacon.visible: beacon.position=Atlas.door(target_id())+Vector3.UP*.05
	if jammer: jammer.queue_free()
	jammer=null
	if not story.done() and story.task()[0]=="pulse" and world.interior=="":
		jammer=Node3D.new()
		add_child(jammer)
		var geo:=PrismMesh.new()
		geo.size=Vector3(.9,1.4,.8)
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("ff815e")
		mat.emission_enabled=true
		mat.emission=Color("d65b35")
		geo.material=mat
		for i in 3:
			if story.node_mask & (1<<i): continue
			var node:=MeshInstance3D.new()
			node.set_meta("channel",i)
			node.mesh=geo
			node.position=Atlas.door("mast")+Vector3(-4+4*i,1.6,-2.6)
			jammer.add_child(node)

func pulse() -> void:
	if vehicle or cooldown>0: return
	cooldown=.45 if pulse_upgrade else .65
	flash_left=.16
	sounds.cue("pulse")
	var p:=player.position+Vector3.UP
	var aim:=-camera.global_transform.basis.z
	if jammer:
		for node in jammer.get_children():
			var dir: Vector3=node.global_position-p
			if dir.length()<8 and dir.normalized().dot(aim)>.30:
				story.node_mask |= 1<<int(node.get_meta("channel"))
				if story.nodes_hit>=3: complete_task()
				else:
					update_goal()
					save_game()
				return
	if world.interior!="": return
	var nearest: Person=null
	var d:=6.0
	for actor in people:
		var dir:=actor.position+Vector3.UP-p
		if dir.length()<d and dir.normalized().dot(aim)>.45:
			var ray:=PhysicsRayQueryParameters3D.create(p,actor.position+Vector3.UP)
			ray.exclude=[player.get_rid()]
			var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
			if hit.is_empty() or hit.collider==actor:
				nearest=actor
				d=dir.length()
	if nearest:
		nearest.stagger=4
		heat=minf(100,heat+(32 if nearest.role==3 else 21))
		hud.toast("Импульс оглушил цель. Портовый патруль получил вызов.",2)
		for actor in people:
			if actor.position.distance_to(p)<13: actor.fright=6

func preview_camera() -> void:
	var p:=Vector3(40+sin(preview_time*.065)*10,19, -17+cos(preview_time*.065)*7)
	camera.position=p
	camera.look_at(Vector3(-4,7,43))

func camera_follow(dt: float) -> void:
	if not player: return
	var subject: Vector3=vehicle.position if vehicle else player.position
	var yaw_basis:=Basis(Vector3.UP,view_yaw)
	var basis3:=yaw_basis*Basis(Vector3.RIGHT,view_pitch)
	var eye:=1.56 if not vehicle else 1.19
	player.rig.visible=not first_person
	if vehicle:
		vehicle.rig.visible=not first_person
		vehicle.dashboard.visible=first_person
	if first_person:
		camera.position=subject+Vector3.UP*eye
		if vehicle: camera.position+=vehicle.transform.basis*Vector3(-.38,0,-.49)
		camera.basis=basis3
	else:
		var pivot:=subject+Vector3.UP*(1.48 if not vehicle else 1.38)
		var length:=6.6 if vehicle else 3.45
		var offset:=basis3*Vector3(.45 if not vehicle else 0,.72 if not vehicle else 1.45,length)
		var query:=PhysicsRayQueryParameters3D.create(pivot,pivot+offset)
		query.exclude=[player.get_rid()]
		if vehicle: query.exclude=[player.get_rid(),vehicle.get_rid()]
		var hit:=get_world_3d().direct_space_state.intersect_ray(query)
		var desired: Vector3=pivot+offset if hit.is_empty() else hit.position-offset.normalized()*.18
		camera.position=camera.position.lerp(desired,minf(1,dt*16)) if camera.position.distance_to(desired)<12 else desired
		camera.look_at(pivot-basis3.z*3)
	camera.fov=lerpf(camera.fov,79 if vehicle and absf(vehicle.speed)>18 else 70,minf(1,dt*3))

func spawn_population() -> void:
	var p:=outdoor_position()
	for a in people.duplicate():
		if a.position.distance_to(p)>142 or (a.role==3 and stars()==0):
			people.erase(a)
			a.queue_free()
	for c in vehicles.duplicate():
		if c!=last_car and c!=vehicle and c.position.distance_to(p)>155:
			vehicles.erase(c)
			c.queue_free()
	var cops:=0
	for a in people:
		if a.role==3: cops+=1
	var base:=Atlas.cell(p)
	for i in 4:
		var id:=base+Vector2i(rng.randi_range(-1,1),rng.randi_range(-1,1))
		id=id.clamp(Vector2i(-8,-8),Vector2i(7,7))
		var origin:=Vector3(id.x*Atlas.BLOCK,0,id.y*Atlas.BLOCK)
		if people.size()<18+stars():
			var kind:=rng.randi_range(1,2)
			if cops<stars():
				kind=3
				cops+=1
			var a:=Person.new()
			var spawn:=origin+Vector3(rng.randf_range(10,62),.18,9)
			if kind==3:
				var road:=Atlas.street(Vector2(p.x,p.z))
				var delta:=road[1]-road[2]
				spawn=Atlas.clamp_world(Vector3(road[0].x,.18,road[0].y)+Vector3(delta.x,0,delta.y).normalized()*rng.randf_range(24,42))
			a.setup(kind,spawn)
			add_child(a)
			people.append(a)
		if not online.guest() and vehicles.size()<12+stars():
			var spawn_car:=origin+Vector3(rng.randf_range(10,33),.18,3)
			var clear:=true
			for c in vehicles:
				if c.position.distance_to(spawn_car)<8: clear=false
			if clear and spawn_car.distance_to(p)>12:
				add_car(3 if stars()>=2 and rng.randf()<float(stars())*.15 else [0,1,2,4,5,6,7,8][rng.randi_range(0,7)],spawn_car,-PI/2,true)

func respawn() -> void:
	boarding_car=null
	boarding_driver=null
	pursuit_memory=0.0
	if vehicle:
		vehicle.rig.show()
		vehicle.dashboard.hide()
		vehicle.occupied=false
		vehicle.speed=0
		vehicle=null
	if world.interior!="": world.close_room()
	player.position=Atlas.door("clinic")
	player.velocity=Vector3.ZERO
	player.collision_layer=1
	player.collision_mask=1
	player.show()
	heat=0
	health=100
	money=maxi(0,money-45)
	injury_time=4
	hud.toast("Клиника «Линия». Вы снова на ногах. Счёт за помощь — до 45 ₦.",6)
	update_goal()
	save_game()

func _physics_process(dt: float) -> void:
	if not playing:
		if hud.page=="main":
			preview_time+=dt
			preview_camera()
		return
	if death_timer>0.0:
		death_timer=maxf(0.0,death_timer-dt)
		hud.queue_redraw()
		if death_timer<=0.0: respawn()
		return
	if not hud.page.is_empty(): return
	if is_instance_valid(boarding_car):
		advance_boarding(dt)
		camera_follow(dt)
		return
	if train_driving:
		world.update_climate(dt)
		var coach := world.rail_train.get_child(0) as Node3D
		player.position=coach.global_position
		world.stream(player.position)
		camera.position=coach.to_global(Vector3(0,5,13))
		camera.look_at(coach.global_position+Vector3.UP)
		hud.queue_redraw()
		return
	var movement:=hud.stick
	movement+=Vector2(int(key_down(KEY_D,KEY_RIGHT))-int(key_down(KEY_A,KEY_LEFT)),int(key_down(KEY_S,KEY_DOWN))-int(key_down(KEY_W,KEY_UP)))
	movement=movement.limit_length(1)
	if is_instance_valid(flying):
		flight_climb=maxf(0.0,flight_climb-dt)
		flight_descend=maxf(0.0,flight_descend-dt)
		var previous := flying.position
		flight.step(flying,bool(flying.get_meta("helicopter",false)),movement,Input.is_physical_key_pressed(KEY_SPACE) or flight_climb>0,Input.is_physical_key_pressed(KEY_E) or flight_descend>0,dt)
		var ray := PhysicsRayQueryParameters3D.create(previous,flying.position)
		ray.exclude=[player.get_rid()]
		if previous.distance_squared_to(flying.position)>.001 and not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			flying.position=previous
			if absf(flight.speed)>8.0: health=maxf(1.0,health-8.0)
			flight.speed=0.0
			flight.vertical=0.0
		brake_time=maxf(0.0,brake_time-dt)
		world.stream(flying.position)
		world.update_climate(dt)
		camera.position=flying.position+flying.transform.basis*Vector3(0,5,15)
		camera.look_at(flying.position)
		hud.queue_redraw()
		return
	world.update_climate(dt)
	world.stream(outdoor_position())
	manual_look-=dt
	cooldown-=dt
	injury_time-=dt
	foot_time-=dt
	brake_time-=dt
	flash_left=maxf(flash_left-dt,0)
	if vehicle:
		var hit:=vehicle.tick(hud.pedal if hud.touch else -movement.y,movement.x,Input.is_physical_key_pressed(KEY_SPACE) or brake_time>0,dt,world.weather==2)
		if hit>4:
			sounds.cue("bump")
			health=maxf(0,health-maxf(0,hit-11)*1.2)
		if vehicle.people_struck>0:
			sounds.cue("bump")
			heat=minf(100,heat+22*vehicle.people_struck)
		if manual_look<=0 and absf(vehicle.speed)>2: view_yaw=lerp_angle(view_yaw,vehicle.rotation.y,dt*3.2)
	else:
		var dir:=Basis(Vector3.UP,view_yaw)*Vector3(movement.x,0,movement.y)
		var run:=Input.is_physical_key_pressed(KEY_SHIFT) or hud.stick.length()>.86
		player.walk(dir,6.7 if run else 3.6,dt,not first_person)
		if first_person: player.rotation.y=view_yaw
		if world.interior=="": player.position=Atlas.clamp_world(player.position)
		if dir.length()>.2 and foot_time<=0 and player.is_on_floor():
			sounds.cue("step")
			foot_time=.30 if run else .46
	update_fight(dt)
	var cops_close:=false
	if world.interior=="":
		spawn_time-=dt
		if spawn_time<=0:
			spawn_time=1.1
			spawn_population()
		var obs: Array=[]
		obs.append_array(vehicles)
		if not vehicle: obs.append(player)
		for c in vehicles:
			if c.autonomous:
				if c.kind==3 and stars()>=2:
					c.pursue(outdoor_position(),dt,world.weather==2)
					if c.position.distance_to(outdoor_position())<20: cops_close=true
				else: c.traffic(dt,obs,world.weather==2)
		for a in people:
			var distance:=a.position.distance_to(outdoor_position())
			if distance<100: a.ai(outdoor_position(),stars()>0,dt)
			if a.role==3 and a.stagger<=0 and distance<15 and stars()>0:
				cops_close=true
				if distance<2.4 and injury_time<=0:
					health-=9+stars()*2
					injury_time=1.5
					sounds.cue("bump")
	else:
		if player.position.y < world.room.position.y-3: player.position=world.room.position+Vector3(0,1,4.5)
	if cops_close: pursuit_memory=8.0+stars()*3.0
	else: pursuit_memory=maxf(0.0,pursuit_memory-dt)
	if heat>0 and pursuit_memory<=0.0: heat=maxf(0,heat-dt*(1.6 if world.interior=="" else .85))
	if health<=0:
		death_timer=3.5
		sounds.loops(false,0,false)
		hud.queue_redraw()
		return
	if not story.done() and story.task()[0]=="timed":
		story.timer-=dt
		if story.timer<=0:
			story.step=0
			story.timer=0
			gps=""
			update_goal()
			save_game()
			hud.toast("Заряд иссяк. В клинике подготовили сменную батарею.")
	if target_id()!="" and world.interior=="":
		beacon.show()
		beacon.position=Atlas.door(target_id())+Vector3.UP*(.10+.05*sin(Time.get_ticks_msec()*.003))
	camera_follow(dt)
	sounds.loops(vehicle!=null,vehicle.speed if vehicle else 0.0,cops_close)
	save_time+=dt
	if save_time>=20: save_game()

func key_down(a: Key,b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)

func nearby_aircraft() -> Node3D:
	if not player or vehicle or world.interior!="": return null
	for craft in world.aircraft:
		if craft.position.y<2.0 and craft.position.distance_to(player.position)<8.0: return craft
	return null

func enter_aircraft(craft: Node3D) -> void:
	flying=craft
	flight=Flight.new()
	craft.set_meta("piloted",true)
	player.hide()
	player.collision_layer=0
	player.collision_mask=0
	hud.toast("Управление полётом: W/S, A/D, SPACE, E.")

func leave_aircraft() -> void:
	if not flight.grounded or absf(flight.speed)>3.0:
		hud.toast("Сначала приземлитесь и остановитесь.")
		return
	player.position=flying.position+Vector3(4,.1,0)
	player.show()
	player.collision_layer=1
	player.collision_mask=1
	flying.remove_meta("piloted")
	flying=null

func begin_boarding(c: Car) -> void:
	if not c.autonomous:
		board(c)
		return
	if absf(c.speed)>5.0:
		hud.toast("Подождите, пока машина остановится.")
		return
	boarding_car=c
	boarding_time=0.0
	c.autonomous=false
	c.speed=0.0
	c.velocity=Vector3.ZERO
	boarding_driver=Person.new()
	boarding_driver.setup(3 if c.kind==3 else 1,c.to_global(Vector3(-.65,.1,-.4)))
	add_child(boarding_driver)
	boarding_driver.collision_layer=0
	boarding_driver.collision_mask=0
	player.position=c.to_global(Vector3(-1.7,.1,-.4))
	player.rotation.y=c.rotation.y-PI*.5

func advance_boarding(dt: float) -> void:
	boarding_time+=dt
	var c := boarding_car
	if boarding_time<.65:
		player.rig.rotation.z=sin(boarding_time/.65*PI)*.20
		if is_instance_valid(boarding_driver):
			boarding_driver.position=c.to_global(Vector3(lerpf(-.65,-2.2,boarding_time/.65),.1,-.4))
	elif boarding_time<1.15:
		player.rig.rotation.z=0.0
		if is_instance_valid(boarding_driver):
			boarding_driver.rig.rotation.z=lerpf(0.0,.45,(boarding_time-.65)/.5)
	else:
		if is_instance_valid(boarding_driver):
			boarding_driver.rig.rotation.z=0.0
			boarding_driver.collision_layer=1
			boarding_driver.collision_mask=1
			boarding_driver.fright=8.0
			people.append(boarding_driver)
		boarding_driver=null
		boarding_car=null
		heat=minf(100.0,heat+21.0)
		board(c,false)
		hud.toast("Угон замечен. Полиция предупреждена.")

func fight() -> void:
	if not is_instance_valid(player) or vehicle or is_instance_valid(flying) or world.interior!="" or fight_delay>0: return
	var target: Person
	var reach := 2.6
	for actor in people:
		if actor.stagger>1.0: continue
		var d := player.position.distance_to(actor.position)
		if d<reach:
			target=actor
			reach=d
	if not is_instance_valid(target): return
	combo=combo+1 if combo_time>0 else 1
	combo_time=2.0
	fight_delay=.42
	var heading := target.position-player.position
	heading.y=0
	player.rotation.y=atan2(-heading.x,-heading.z)
	var heavy := combo>=3
	var arm: Node3D = player.limbs[combo%2]
	if is_instance_valid(arm):
		var punch := arm.create_tween()
		punch.tween_property(arm,"rotation:x",-1.5,.10)
		punch.tween_property(arm,"rotation:x",0.0,.23)
	target.stagger=.25
	opponent=target
	retaliation=.65
	sounds.cue("bump")
	heat=minf(100,heat+3)
	if heavy:
		combo=0
		fight_delay=1.0
		if player.is_on_floor(): player.velocity.y=5.0
		var flip := player.rig.create_tween()
		flip.tween_property(player.rig,"rotation:x",TAU,.65)
		flip.tween_property(player.rig,"rotation:x",0.0,0.0)
		target.stagger=2.0
		target.move_and_collide(heading.normalized()*1.6)
		fight_aura(target.global_position+Vector3.UP)
		hud.toast("SUPER COMBO!")
	else:
		hud.toast("COMBO %d / 3"%combo,1.0)

func update_fight(dt: float) -> void:
	fight_delay=maxf(0.0,fight_delay-dt)
	combo_time=maxf(0.0,combo_time-dt)
	if not is_instance_valid(opponent) or vehicle or world.interior!="": return
	retaliation-=dt
	if retaliation>0 or opponent.stagger>0: return
	if opponent.position.distance_to(player.position)>3.5:
		opponent=null
		return
	var heading := player.position-opponent.position
	opponent.rotation.y=atan2(-heading.x,-heading.z)
	if heading.length()<2.7:
		health=maxf(0.0,health-7.0)
		sounds.cue("bump")
		var arm: Node3D = opponent.limbs[0]
		if is_instance_valid(arm):
			var punch := arm.create_tween()
			punch.tween_property(arm,"rotation:x",-1.3,.12)
			punch.tween_property(arm,"rotation:x",0.0,.25)
	retaliation=1.1

func fight_aura(point: Vector3) -> void:
	var effect := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius=.65
	ring.outer_radius=.78
	ring.rings=16
	ring.ring_segments=8
	effect.mesh=ring
	var mat := StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("69dfff")
	effect.material_override=mat
	add_child(effect)
	effect.global_position=point
	var wave := effect.create_tween()
	wave.tween_property(effect,"scale",Vector3.ONE*3.5,.35)
	wave.tween_callback(effect.queue_free)

func near_train() -> bool:
	if not is_instance_valid(player) or vehicle or is_instance_valid(flying) or world.interior!="" or not is_instance_valid(world.rail_train): return false
	var coach := world.rail_train.get_child(0) as Node3D
	var delta := coach.global_position-player.global_position
	return Vector2(delta.x,delta.z).length()<12.0

func enter_train() -> void:
	train_entry=player.position
	train_driving=true
	world.rail_manual=true
	world.rail_power=clampf(absf(world.rail_speed)/24.0,0.0,1.0)
	player.hide()
	player.collision_layer=0
	player.collision_mask=0

func leave_train() -> void:
	if absf(world.rail_speed)>.5:
		hud.toast("Сначала остановите поезд.")
		return
	train_driving=false
	world.rail_manual=false
	player.position=train_entry
	player.velocity=Vector3.ZERO
	player.show()
	player.collision_layer=1
	player.collision_mask=1

func purchase_car(kind: int, price: int) -> void:
	if world.interior!="dealer" or kind<0 or kind>=Car.NAMES.size(): return
	if money<price:
		hud.toast("Недостаточно средств.")
		return
	var spot := Atlas.door("dealer")+Vector3(0,.1,-9)
	for car in vehicles:
		if car.position.distance_to(spot)<4.0:
			hud.toast("Освободите площадку выдачи.")
			return
	money-=price
	last_car=add_car(kind,spot,-PI/2)
	last_car.claimed=true
	sounds.cue("coin")
	hud.toast("Автомобиль куплен. Заберите его у входа.")
	save_game()
