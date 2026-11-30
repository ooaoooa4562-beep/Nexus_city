extends Node
const Car = preload("res://actors/car.gd")
const Person = preload("res://actors/person.gd")
const URL = "wss://nexus-city-multiplayer.onrender.com/ws"
var game
var socket := WebSocketPeer.new()
var active := false
var joined := false
var code := ""
var elapsed := 0.0
var peers := {}
var traffic := {}
var self_id := ""
var host_id := ""
func guest() -> bool:
	return active and not self_id.is_empty() and self_id!=host_id
func connect_room(room_code: String) -> void:
	disconnect_room()
	code=room_code.strip_edges().to_upper()
	if code.length()!=12:
		game.hud.toast("Введите код комнаты из 12 символов.")
		return
	for ch in code:
		if not ch in "0123456789ABCDEF":
			game.hud.toast("Неверный код комнаты.")
			return
	socket=WebSocketPeer.new()
	var err := socket.connect_to_url(URL)
	active=err==OK
	game.hud.toast("Подключение к серверу..." if active else "Ошибка подключения.")
func disconnect_room() -> void:
	socket.close()
	active=false
	joined=false
	for peer in peers.values():
		peer.node.queue_free()
		if is_instance_valid(peer.get("car_node")): peer.car_node.queue_free()
	peers.clear()
	for entry in traffic.values(): entry.node.queue_free()
	traffic.clear()
	self_id=""
	host_id=""
func _process(dt: float) -> void:
	if not active: return
	socket.poll()
	var state := socket.get_ready_state()
	if state==WebSocketPeer.STATE_CLOSED:
		disconnect_room()
		game.hud.toast("Соединение закрыто.")
		return
	if state!=WebSocketPeer.STATE_OPEN: return
	if not joined:
		socket.send_text(JSON.stringify({"room":code,"version":world_signature()}))
		joined=true
	while socket.get_available_packet_count()>0:
		var data: Variant=JSON.parse_string(socket.get_packet().get_string_from_utf8())
		if data is Dictionary: receive(data)
	elapsed+=dt
	if elapsed>=.08 and game.playing and is_instance_valid(game.player):
		elapsed=0.0
		var actor: Node3D=game.vehicle if is_instance_valid(game.vehicle) else game.player
		var p:=actor.global_position
		var packet := {"p":[p.x,p.y,p.z],"yaw":actor.rotation.y,"interior":game.world.interior,"car":game.vehicle.kind if is_instance_valid(game.vehicle) else -1,"hour":game.world.hour,"weather":game.world.weather,"hp":game.vehicle.hp if is_instance_valid(game.vehicle) else 100.0}
		if self_id==host_id: packet["traffic"]=traffic_snapshot()
		socket.send_text(JSON.stringify(packet))
	for entry in traffic.values():
		var car: Node3D=entry.node
		car.position=car.position.lerp(entry.target,minf(dt*12.0,1.0))
		car.rotation.y=lerp_angle(car.rotation.y,entry.yaw,minf(dt*12.0,1.0))
		car.visible=game.world.interior==""
	for peer in peers.values():
		var node: Node3D=peer.node
		var visible_here: bool=game.playing and peer.room==game.world.interior
		node.visible=visible_here and not is_instance_valid(peer.get("car_node"))
		node.position=node.position.lerp(peer.target,minf(dt*12.0,1.0))
		node.rotation.y=lerp_angle(node.rotation.y,peer.yaw,minf(dt*12.0,1.0))
		if is_instance_valid(peer.get("car_node")):
			peer.car_node.visible=visible_here
			peer.car_node.position=node.position
			peer.car_node.rotation.y=node.rotation.y
func receive(data: Dictionary) -> void:
	var id:=str(data.get("id",""))
	match data.get("type",""):
		"mismatch": game.hud.toast("Версии карты различаются. Обновите игру.",8.0)
		"welcome":
			self_id=id
			host_id=str(data.host)
			game.hud.toast("Онлайн: комната "+code)
		"leave":
			host_id=str(data.get("host",host_id))
			if self_id==host_id:
				for entry in traffic.values(): entry.node.queue_free()
				traffic.clear()
			if peers.has(id):
				peers[id].node.queue_free()
				if is_instance_valid(peers[id].get("car_node")): peers[id].car_node.queue_free()
				peers.erase(id)
		"state":
			var p: Array=data.p
			var target:=Vector3(float(p[0]),float(p[1]),float(p[2]))
			if not peers.has(id):
				var avatar:=Person.new()
				avatar.setup(1,target)
				game.add_child(avatar)
				avatar.collision_layer=0
				avatar.collision_mask=0
				avatar.set_process(false)
				avatar.set_physics_process(false)
				var tag:=Label3D.new()
				tag.text="Друг"
				tag.position.y=2.2
				tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
				avatar.add_child(tag)
				peers[id]={"node":avatar}
			peers[id].target=target
			peers[id].yaw=float(data.yaw)
			peers[id].room=str(data.room)
			if data.has("traffic") and guest(): receive_traffic(data.traffic)
			if data.has("hour"): game.world.hour=float(data.hour)
			if data.has("weather"): game.world.weather=int(data.weather)
			var kind:=int(data.get("car",-1))
			var peer: Dictionary=peers[id]
			if kind!=int(peer.get("kind",-1)):
				if is_instance_valid(peer.get("car_node")): peer.car_node.queue_free()
				peer.car_node=null
				peer.kind=kind
				if kind>=0 and kind<Car.NAMES.size():
					var car:=Car.new()
					car.setup(kind,target,float(data.yaw),false)
					game.add_child(car)
					car.collision_layer=0
					car.collision_mask=0
					car.set_process(false)
					car.set_physics_process(false)
					peer.car_node=car
			if is_instance_valid(peer.get("car_node")): apply_damage(peer.car_node,float(data.get("hp",100)))

func world_signature() -> String:
	return (str(ProjectSettings.get_setting("application/config/version"))+":"+FileAccess.get_sha256("res://world/atlas.gd")+":"+FileAccess.get_sha256("res://world/city_world.gd")).sha256_text()

func traffic_snapshot() -> Array:
	var result: Array=[]
	for car in game.vehicles:
		if not is_instance_valid(car) or car==game.vehicle: continue
		var p: Vector3=car.position
		result.append({"id":str(car.get_instance_id()),"p":[p.x,p.y,p.z],"yaw":car.rotation.y,"kind":car.kind,"hp":car.hp,"speed":car.speed})
		if result.size()>=64: break
	return result

func receive_traffic(snapshot: Array) -> void:
	var seen := {}
	for item in snapshot:
		var id:=str(item.id)
		seen[id]=true
		var p: Array=item.p
		var target:=Vector3(float(p[0]),float(p[1]),float(p[2]))
		if not traffic.has(id):
			var car:=Car.new()
			car.setup(int(item.kind),target,float(item.yaw),false)
			game.add_child(car)
			car.collision_layer=0
			car.collision_mask=0
			car.set_process(false)
			car.set_physics_process(false)
			traffic[id]={"node":car}
		traffic[id].target=target
		traffic[id].yaw=float(item.yaw)
		apply_damage(traffic[id].node,float(item.hp))
	for id in traffic.keys():
		if not seen.has(id):
			traffic[id].node.queue_free()
			traffic.erase(id)

func apply_damage(car: Node3D, hp: float) -> void:
	car.hp=clampf(hp,0.0,100.0)
	if is_instance_valid(car.body_skin):
		var damage: float=1.0-car.hp/100.0
		car.body_skin.scale=Vector3(1.0-damage*.08,1.0-damage*.12,1.0-damage*.15)
