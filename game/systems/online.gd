extends Node
const Person = preload("res://actors/person.gd")
const URL = "wss://nexus-city-multiplayer.onrender.com/ws"
var game
var socket := WebSocketPeer.new()
var active := false
var joined := false
var code := ""
var elapsed := 0.0
var peers := {}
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
	for peer in peers.values(): peer.node.queue_free()
	peers.clear()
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
		socket.send_text(JSON.stringify({"room":code}))
		joined=true
	while socket.get_available_packet_count()>0:
		var data: Variant=JSON.parse_string(socket.get_packet().get_string_from_utf8())
		if data is Dictionary: receive(data)
	elapsed+=dt
	if elapsed>=.08 and game.playing and is_instance_valid(game.player):
		elapsed=0.0
		var actor: Node3D=game.vehicle if is_instance_valid(game.vehicle) else game.player
		var p:=actor.global_position
		socket.send_text(JSON.stringify({"p":[p.x,p.y,p.z],"yaw":actor.rotation.y,"interior":game.world.interior}))
	for peer in peers.values():
		var node: Node3D=peer.node
		node.visible=game.playing and peer.room==game.world.interior
		node.position=node.position.lerp(peer.target,minf(dt*12.0,1.0))
		node.rotation.y=lerp_angle(node.rotation.y,peer.yaw,minf(dt*12.0,1.0))
func receive(data: Dictionary) -> void:
	var id:=str(data.get("id",""))
	match data.get("type",""):
		"welcome": game.hud.toast("Онлайн: комната "+code)
		"leave":
			if peers.has(id):
				peers[id].node.queue_free()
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
