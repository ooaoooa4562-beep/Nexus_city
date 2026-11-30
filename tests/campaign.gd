extends SceneTree

const Atlas = preload("res://world/atlas.gd")
const Store = preload("res://systems/store.gd")
var game
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	if condition: print("PASS  ",label)
	else:
		push_error("FAIL  "+label)
		failures+=1

func door(id: String) -> void:
	if game.world.interior!="": game.player.position=game.world.close_room()
	game.player.position=Atlas.door(id)
	game.world.stream(game.player.position,true)

func counter(id: String) -> void:
	door(id)
	game.interact()
	check(game.world.interior==id,"enter "+id)
	game.player.position=game.world.room.position+Vector3(0,.15,-2.6)
	game.interact()

func check_city_update() -> void:
	game.set_physics_process(false)
	door("square")
	await physics_frame
	await physics_frame
	check(game.near_door()=="", "square GPS leads outdoors")
	var space: PhysicsDirectSpaceState3D=game.get_world_3d().direct_space_state
	var wall := PhysicsRayQueryParameters3D.create(Vector3(-36,4,-39),Vector3(-36,4,-58))
	var hit := space.intersect_ray(wall)
	check(not hit.is_empty() and hit.collider==game.world.blocks[Vector2i(-1,-1)],"clock hall stops a physical ray")
	var pedestrian=game.Person.new()
	pedestrian.setup(1,Vector3(-34,.12,-32))
	game.add_child(pedestrian)
	game.talk(pedestrian)
	check(game.sounds.speech.playing and pedestrian.talk_time>1.2 and pedestrian.head!=null,"recorded dialogue plays with a working head joint")
	var striker=game.add_car(0,Vector3(-34,.10,-25),0)
	striker.speed=16
	striker.velocity=Vector3.FORWARD*16
	var impacts:=0
	for i in 19:
		striker.tick(1,0,false,1.0/30,false)
		impacts+=striker.people_struck
		pedestrian.ai(striker.position,false,1.0/30)
	check(impacts==1 and pedestrian.fall_tilt>1 and pedestrian.position.z < -32.3,"bumper impact moves and knocks down one pedestrian")
	check(striker.speed>0 and striker.hp==100,"pedestrian impact differs from a masonry collision")
	for i in 110: pedestrian.ai(striker.position,false,1.0/30)
	check(pedestrian.fall_left==0 and pedestrian.fall_tilt==0,"pedestrian stands back up")
	game.vehicles.erase(striker)
	striker.queue_free()
	pedestrian.queue_free()
	var world=game.world
	world.rail_manual=false
	world.rail_distance=world.rail_stations[2]
	world.rail_speed=0.0
	world.rail_stop=3.0
	world.update_train(1.0)
	var coach=world.rail_train.get_child(0)
	var door_leaf: Node3D
	for node in coach.get_children():
		if node.get_meta("platform_side",false): door_leaf=node
	check(is_instance_valid(door_leaf) and absf(door_leaf.position.z)>1.3,"train opens the platform-side door at Sobornaya")
	world.rail_stop=0.0
	world.rail_station_index=3
	world.update_train(1.0)
	check(is_equal_approx(absf(door_leaf.position.z),.5) and world.rail_speed>0,"train closes doors on departure")
	for i in 10:
		var clip=load("res://assets/voice/story_%d.ogg"%i)
		check(clip is AudioStreamOggVorbis and clip.get_length()>1.0,"campaign voice clip %d"%i)

func run() -> void:
	if OS.get_environment("NEXUS_TEST_SLOT")!="1":
		printerr("Use tools/test.sh with an isolated application data directory.")
		quit(2)
		return
	game=load("res://city.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	game.start_game(false)
	await process_frame
	check(game.playing and game.hud.page=="" and game.world.blocks.size()<=25,"new shift and bounded stream")
	check(game.player.limbs.size()==4 and null not in game.player.limbs,"imported articulated mesh")
	check(game.last_car.wheels.size()==4 and null not in game.last_car.wheels,"original car with four wheels")
	game.hud.touch=true
	var finger:=InputEventScreenTouch.new()
	finger.index=2
	finger.pressed=true
	finger.position=game.hud.pad_center+Vector2(0,-48)
	game.hud.handle_touch(finger)
	check(game.hud.stick.y<-.8,"virtual joystick delivers a forward axis")
	var second:=InputEventScreenTouch.new()
	second.index=3
	second.position=Vector2(650,280)
	second.pressed=true
	game.hud.handle_touch(second)
	var swipe:=InputEventScreenDrag.new()
	swipe.index=3
	swipe.relative=Vector2(30,-20)
	var old_yaw: float=game.view_yaw
	game.hud.handle_touch(swipe)
	check(game.view_yaw!=old_yaw and game.hud.stick.y<-.8,"second finger looks while joystick remains held")
	finger.pressed=false
	game.hud.handle_touch(finger)
	second.pressed=false
	game.hud.handle_touch(second)
	check(game.hud.stick==Vector2.ZERO,"lifting movement finger stops input")
	game.hud.touch=false
	var obstacle_car=game.add_car(2,Vector3(30,.10,8),PI)
	obstacle_car.speed=20
	for tick in 20:
		obstacle_car.tick(1,0,false,1.0/30,false)
	check(obstacle_car.hp<100 and obstacle_car.position.z<14,"front impact damages the vehicle and the wall stops it")
	game.vehicles.erase(obstacle_car)
	obstacle_car.queue_free()
	game.world.climate_step=0
	game.world.hour=0
	game.world.update_climate(0)
	check(game.world.sun.light_energy<.12,"night changes actual scene lighting")
	game.world.hour=8.2
	game.world.climate_step=0
	var actor=game.Person.new()
	actor.setup(1,game.player.position+Vector3(0,0,-2.5))
	game.people.append(actor)
	game.add_child(actor)
	await physics_frame
	game.camera.basis=Basis.IDENTITY
	game.pulse()
	check(actor.stagger>0 and game.stars()>0,"pulse stuns a nearby resident and creates wanted level")
	game.heat=0
	counter("radio")
	check(game.story.step==1,"collect reel at studio counter")
	door("depot")
	game.interact()
	check(game.story.step==1,"delivery requires a vehicle")
	game.player.position=game.last_car.position+Vector3(2,.2,0)
	game.command("car")
	check(game.vehicle==game.last_car,"enter car through player action")
	var car=game.vehicle
	var start: Vector3=car.position
	for i in 20:
		car.tick(1,0,false,1.0/30,false)
	check(car.speed>3 and car.position.distance_to(start)>.8,"throttle moves physical body")
	game.command("view")
	game.camera_follow(1)
	check(not car.rig.visible,"cockpit hides exterior")
	car.position=Atlas.door("depot")
	car.speed=0
	game.interact()
	check(game.story.chapter==1 and game.money==230,"vehicle delivery awards money")
	game.command("car")
	check(game.vehicle==null and car.rig.visible,"exit restores visible parked vehicle")
	counter("shop")
	check(game.hud.page=="counter","shop opens at counter")
	game.buy("fuse")
	game.hud.show_page("")
	check(game.fuses==1 and game.money==195 and game.story.step==1,"quest purchase debits price once")
	counter("mast")
	check(game.fuses==0 and game.story.chapter==2,"repair consumes fuse")
	counter("archive")
	check(game.stars()==2,"archive triggers patrol")
	counter("press")
	check(game.story.chapter==2,"press waits for pursuit to end")
	game.heat=100
	check(game.stars()==5,"five-star ceiling")
	game.heat=0
	game.interact()
	check(game.story.chapter==3,"deliver archive after pursuit")
	counter("clinic")
	check(game.story.timer==180,"timed mission starts")
	game.story.timer=.01
	game._physics_process(.1)
	check(game.story.step==0,"expired delivery can be retried")
	game.interact()
	door("ferry")
	game.interact()
	check(game.story.chapter==4,"deliver charged battery")
	door("mast")
	game.update_goal()
	for i in 3:
		var target: Vector3=game.jammer.get_child(0).global_position
		game.player.position=target+Vector3(0,-1,2)
		game.camera.basis=Basis.IDENTITY
		game.cooldown=0
		game.pulse()
	check(game.story.step==1,"three signal nodes silenced")
	counter("radio")
	check(game.story.done() and game.hud.page=="ending","campaign reaches ending")
	game.hud.show_page("")
	counter("depot")
	game.accept_job(0)
	game.hud.show_page("")
	counter("press")
	game.finish_job()
	game.hud.show_page("")
	check(game.story.parcels==1 and game.story.side==-1,"optional paid contract completes")
	var balance: int=game.money
	check(game.save_game(),"commit progress to disk")
	game.start_game(true)
	await process_frame
	check(game.story.done() and game.money==balance and game.world.interior=="press","resume ending, balance and interior")
	game.player.position=game.world.close_room()
	game.last_car.position=Vector3(22,.2,4)
	game.player.position=game.last_car.position+Vector3(2,0,0)
	game.command("car")
	game.last_car.hp=63
	game.save_game()
	game.start_game(true)
	await process_frame
	check(game.vehicle!=null and game.vehicle.hp==63,"resume occupied damaged car")
	game.health=0
	game.respawn()
	check(game.vehicle==null and game.health==100 and game.stars()==0,"clinic recovery")
	game.save_game()
	var corrupt:=FileAccess.open(Store.FILE,FileAccess.WRITE)
	corrupt.store_string("{}")
	corrupt.close()
	check(not Store.read_dict(Store.FILE).is_empty(),"backup survives a damaged current slot")
	var path:=Atlas.route(Vector2(19,8),Vector2(-124,-134))
	check(path[0]==Vector2(19,8) and path[-1]==Vector2(-124,-134),"GPS preserves endpoints")
	game.world.stream(Vector3(-430,0,380),true)
	check(game.world.blocks.size()<=25 and game.world.blocks.has(Vector2i(-6,5)),"distant district streams within budget")
	game.health=75
	game.kits=1
	game.heal()
	check(game.health==100 and game.kits==0,"inventory healing consumes item")
	game.world.weather=1
	game.world.climate_time=99.9
	game.world.update_climate(.2)
	check(game.world.weather==2,"weather advances")
	await check_city_update()
	print("Campaign failures: ",failures)
	game.sounds.loops(false,0,false)
	for voice in game.sounds.voices: voice.stop()
	game.queue_free()
	await process_frame
	# The audio mixer retires WAV playbacks on its own wall clock. Catch-up
	# physics frames can exhaust a scene timer before the mixer runs on CI.
	var drain_until := Time.get_ticks_msec()+600
	while Time.get_ticks_msec()<drain_until:
		OS.delay_msec(12)
		await process_frame
	quit(1 if failures>0 else 0)
