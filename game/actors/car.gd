extends CharacterBody3D
const Finish = preload("res://actors/finish.gd")
const Atlas = preload("res://world/atlas.gd")
const MODELS = [preload("res://assets/caldera.glb"),preload("res://assets/taxi.glb"),preload("res://assets/estate.glb"),preload("res://assets/patrol.glb")]
const NAMES := ["Caldera S","Lumen Taxi","Marée GT","Патруль 09","Nexus Minibus","Vortex Jet","Ridge SUV","Cargo Van","Sprint Compact"]
const TOP_SPEED := [32.0,25.0,36.0,31.0,23.0,48.0,30.0,24.0,34.0]
const ACCELERATION := [9.4,7.2,11.0,10.0,5.8,15.0,8.0,6.0,10.5]
const ROAD_GRIP := [7.4,6.8,8.2,7.8,5.8,9.0,7.0,6.1,8.5]
var boost_left := 0.0
var boost_cooldown := 0.0
var crush := Vector3.ZERO
var damage_yaw := 0.0
var rig: Node3D
var wheels: Array[Node3D] = []
var speed := 0.0
var gear := 1
var indicator := 0
var signal_lamps: Array[MeshInstance3D] = []
var hp := 100.0
var impact := 0.0
var occupied := false
var autonomous := false
var kind := 0
var wheel_turn := 0.0
var drive_line := PackedVector3Array()
var next := 0
var brake_lamps: Array[MeshInstance3D] = []
var traffic_target := Vector2i.ZERO
var route_serial := 0
var claimed := false
var chase_node := Vector3.ZERO
var route_time := 0.0
var body_skin: Node3D
var people_struck := 0
var passing: Array[CharacterBody3D] = []
var dashboard := MeshInstance3D.new()

func setup(model: int, p: Vector3, yaw: float, ai_driver := false) -> void:
	position = p
	rotation.y = yaw
	kind = clampi(model, 0, NAMES.size() - 1)
	autonomous = ai_driver
	rig = MODELS[kind].instantiate() if kind<4 else custom_car()
	add_child(rig)
	Finish.dress(rig)
	Finish.contact(self,1.04,2.19)
	body_skin=rig.find_child("Coachwork",true,false)
	var panel:=BoxMesh.new()
	panel.size=Vector3(1.56,.18,.58)
	var trim:=StandardMaterial3D.new()
	trim.albedo_color=Color("293f47")
	panel.material=trim
	dashboard.mesh=panel
	dashboard.position=Vector3(0,.97,-1.01)
	add_child(dashboard)
	dashboard.hide()
	for key in ["FrontL","FrontR","RearL","RearR"]:
		wheels.append(rig.find_child(key,true,false))
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.91,1.08,4.33)
	col.shape = shape
	col.position.y = .54
	add_child(col)
	floor_snap_length = .35
	var origin := Vector3(roundf(p.x/Atlas.BLOCK)*Atlas.BLOCK,0,roundf(p.z/Atlas.BLOCK)*Atlas.BLOCK)
	for corner in [Vector3(3,0,3),Vector3(69,0,3),Vector3(69,0,69),Vector3(3,0,69)]:
		drive_line.append(origin+corner)
	next = 1
	traffic_target=Atlas.cell(p)
	add_vehicle_details()
	add_cabin()
	if kind>=4:
		shape.size=Vector3(1.95,1.65 if kind in [4,7] else 1.15,4.7 if kind in [4,7] else 4.1)
		col.position.y=shape.size.y*.5

func tick(throttle: float, steer: float, brake: bool, dt: float, slick: bool) -> float:
	impact = maxf(impact-dt,0)
	boost_left=maxf(0.0,boost_left-dt)
	boost_cooldown=maxf(0.0,boost_cooldown-dt)
	gear=clampi(1+floori(absf(speed)/7.0),1,5) if speed>=0 else -1
	indicator=0 if absf(steer)<.18 else (1 if steer>0 else -1)
	for i in signal_lamps.size():
		var mat := signal_lamps[i].material_override as StandardMaterial3D
		mat.emission_enabled=indicator==(-1 if i==0 else 1) and fmod(Time.get_ticks_msec()/1000.0,1.0)<.5
	var cap := lerpf(10.0, TOP_SPEED[kind], hp/100.0)
	if boost_left>0 and hp>0:
		cap+=24.0
		throttle=1.0
	if hp<=0: throttle=0
	var acceleration: float = ACCELERATION[kind] if throttle*speed>=0 else 18.0
	speed = move_toward(speed,maxf(throttle,0)*cap+minf(throttle,0)*8,dt*(acceleration*(1.0-.09*maxi(gear-1,0)) if absf(throttle)>.05 else 3.4))
	if boost_left>0 and hp>0: speed=move_toward(speed,cap,dt*35.0)
	if brake: speed = move_toward(speed,0,dt*22)
	wheel_turn = move_toward(wheel_turn,-steer*.56,dt*2.8)
	rotation.y += wheel_turn*clampf(speed/3.4,-2.9,2.9)*dt
	var front := -transform.basis.z
	var desired := front*speed
	var grip: float = ROAD_GRIP[kind] * (0.52 if slick else 1.0) * lerpf(.65,1.0,hp/100.0)
	if brake: grip*=.60
	velocity.x = lerpf(velocity.x,desired.x,minf(1,grip*dt))
	velocity.z = lerpf(velocity.z,desired.z,minf(1,grip*dt))
	velocity.y = maxf(-18,velocity.y-dt*18)
	people_struck=0
	for person in passing.duplicate():
		if not is_instance_valid(person): passing.erase(person)
		elif position.distance_to(person.position)>3.5 or person.fall_left<=0.0:
			remove_collision_exception_with(person)
			passing.erase(person)
	move_and_slide()
	position = Atlas.clamp_world(position)
	var hit := 0.0
	for i in get_slide_collision_count():
		var crash := get_slide_collision(i)
		var n := crash.get_normal()
		var force := maxf(0,-desired.dot(n))
		var person = crash.get_collider()
		if person is CharacterBody3D and person.is_in_group("pedestrians"):
			if person.knock_down(desired,force):
				people_struck+=1
				passing.append(person)
				add_collision_exception_with(person)
				speed*=.87
			continue
		if absf(n.y)<.6 and force>3.2 and impact<=0:
			hit = force
			var collider := crash.get_collider() as Node
			if collider and collider.is_in_group("spark_metal"):
				metal_sparks(crash.get_position(),n)
			hp = maxf(0,hp-maxf(0,force-4.5)*2.4)
			var local_normal := global_transform.basis.inverse() * n
			var severity := clampf((force-4.5)/35.0,0.0,0.55)
			crush.x = clampf(crush.x + absf(local_normal.x)*severity,0.0,0.35)
			crush.z = clampf(crush.z + absf(local_normal.z)*severity,0.0,0.42)
			damage_yaw = clampf(damage_yaw + local_normal.x*severity*.18,-.12,.12)
			speed *= -.20
			velocity += n*2
			impact = .9
			break
	for i in wheels.size():
		if is_instance_valid(wheels[i]):
			wheels[i].rotate_x(-speed*dt/.38)
	for lamp in brake_lamps:
		var mat := lamp.material_override as StandardMaterial3D
		mat.emission_energy_multiplier=2.2 if brake else .25
	rig.rotation.z = lerpf(rig.rotation.z,-steer*clampf(speed/160,-.07,.07),minf(1,dt*6))
	if hp >= 99.9:
		crush = Vector3.ZERO
		damage_yaw = 0.0
	if is_instance_valid(body_skin):
		body_skin.scale.x = 1.0-crush.x
		body_skin.scale.z = 1.0-maxf(crush.z,.094*(1-hp/100.0))
		body_skin.rotation.y = damage_yaw
		body_skin.position.y=-.052*(1-hp/100.0)
	rig.rotation.x = lerpf(rig.rotation.x,.06 if hp<28 else 0.0,minf(1,dt*3))
	return hit

func traffic(dt: float, obstacles: Array, slick: bool) -> void:
	if drive_line.is_empty():
		tick(0.0, 0.0, true, dt, slick)
		return
	next = posmod(next, drive_line.size())
	var dest := drive_line[next]
	if Vector2(position.x-dest.x,position.z-dest.z).length()<5:
		next+=1
		if next>=drive_line.size():
			refresh_traffic_route()
		dest=drive_line[next]
	var diff := dest-position
	var yaw := atan2(-diff.x,-diff.z)
	var turn := angle_difference(rotation.y,yaw)
	var blocked := false
	var forward := -global_transform.basis.z
	var along_x := absf(forward.x)>absf(forward.z)
	var crossing := Vector2i(roundi(position.x/Atlas.BLOCK),roundi(position.z/Atlas.BLOCK))
	var center := Vector3(crossing.x*Atlas.BLOCK,position.y,crossing.y*Atlas.BLOCK)
	var approach := center-position
	var ahead := approach.dot(forward)
	var lateral := absf(approach.dot(global_transform.basis.x))
	if ahead>4.0 and ahead<maxf(9.0,absf(speed)*1.1+6.0) and lateral<7.0 and not Atlas.signal_allows(crossing,along_x):
		blocked=true
	for other in obstacles:
		if not is_instance_valid(other) or other==self or not other.visible: continue
		var local := to_local(other.global_position)
		if local.z<0 and local.z>-(4.6+absf(speed)*.38) and absf(local.x)<1.7:
			blocked=true
			break
	if absf(turn)>.67 and absf(speed)<4 and not blocked: rotation.y=rotate_toward(rotation.y,yaw,dt*1.3)
	tick(0 if blocked else (.12 if absf(turn)>.60 else .42),clampf(-turn*1.8,-1,1),blocked,dt,slick)

func pursue(target: Vector3,dt: float,slick: bool) -> void:
	route_time-=dt
	if route_time<=0 or position.distance_to(chase_node)<3.6:
		route_time=.42
		chase_node=target
		var route:=Atlas.route(Vector2(position.x,position.z),Vector2(target.x,target.z))
		if position.distance_to(target)>14:
			for i in range(1,route.size()):
				var point:=Vector3(route[i].x,position.y,route[i].y)
				if position.distance_to(point)>5:
					chase_node=point
					break
	var heading:=chase_node-position
	var turn:=angle_difference(rotation.y,atan2(-heading.x,-heading.z))
	if absf(turn)>.9 and absf(speed)<3: rotation.y=rotate_toward(rotation.y,rotation.y+turn,dt*1.45)
	tick(.15 if absf(turn)>.63 else .69,clampf(-turn*1.7,-1,1),position.distance_to(target)<4,dt,slick)

func refresh_traffic_route() -> void:
	route_serial+=1
	var cell_id := Atlas.cell(position)
	var offsets := [Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)]
	traffic_target=(cell_id+offsets[posmod(route_serial+kind,4)]).clamp(Vector2i(-7,-7),Vector2i(6,6))
	var target := Vector2(traffic_target.x*Atlas.BLOCK+3,traffic_target.y*Atlas.BLOCK+3)
	var route := Atlas.route(Vector2(position.x,position.z),target)
	drive_line.clear()
	for point in route:
		drive_line.append(Vector3(point.x,0,point.y))
	if drive_line.is_empty(): drive_line.append(position)
	next=mini(1,drive_line.size()-1)

func add_vehicle_details() -> void:
	for side in [-1.0,1.0]:
		for rear in [false,true]:
			var lamp := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size=Vector3(.31,.09,.035)
			lamp.mesh=mesh
			lamp.position=Vector3(side*.62,.64,2.18 if rear else -2.28)
			var mat := StandardMaterial3D.new()
			mat.albedo_color=Color("e72c25") if rear else Color("e8f0ff")
			mat.emission_enabled=true
			mat.emission=mat.albedo_color
			mat.emission_energy_multiplier=.25
			lamp.material_override=mat
			rig.add_child(lamp)
			if rear: brake_lamps.append(lamp)

func add_cabin() -> void:
	for side in [-1.0,1.0]:
		var lamp := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size=Vector3(.15,.08,.04)
		lamp.mesh=mesh
		lamp.position=Vector3(side*.84,.65,2.19)
		var mat := StandardMaterial3D.new()
		mat.albedo_color=Color("aa6824")
		mat.emission=Color("ffae22")
		mat.emission_energy_multiplier=2.0
		lamp.material_override=mat
		rig.add_child(lamp)
		signal_lamps.append(lamp)
	for side in [-1.0,1.0]:
		var seat := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size=Vector3(.53,.25,.62)
		seat.mesh=mesh
		seat.position=Vector3(side*.39,-.33,.67)
		dashboard.add_child(seat)
	var wheel := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius=.13
	ring.outer_radius=.18
	wheel.mesh=ring
	wheel.rotation.x=PI*.35
	wheel.position=Vector3(-.38,.13,.36)
	dashboard.add_child(wheel)

func metal_sparks(point: Vector3,normal: Vector3) -> void:
	var sparks := CPUParticles3D.new()
	sparks.amount=22
	sparks.lifetime=.38
	sparks.one_shot=true
	sparks.explosiveness=1.0
	sparks.direction=normal+Vector3.UP*.6
	sparks.spread=55.0
	sparks.initial_velocity_min=2.0
	sparks.initial_velocity_max=7.0
	sparks.gravity=Vector3(0,-12,0)
	var mesh := BoxMesh.new()
	mesh.size=Vector3(.025,.025,.10)
	var mat := StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("ffb447")
	mesh.material=mat
	sparks.mesh=mesh
	get_tree().current_scene.add_child(sparks)
	sparks.global_position=point
	sparks.emitting=true
	sparks.finished.connect(sparks.queue_free)

func activate_boost() -> bool:
	if kind!=5 or boost_cooldown>0 or hp<=0: return false
	boost_left=2.0
	boost_cooldown=8.0
	return true

func custom_part(parent: Node3D, p: Vector3, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size=dimensions
	var mat := StandardMaterial3D.new()
	mat.albedo_color=tint
	mesh.material=mat
	part.mesh=mesh
	part.position=p
	parent.add_child(part)
	return part

func custom_car() -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name="Coachwork"
	root.add_child(body)
	var paint: Color=[Color("d9dce5"),Color("d94745"),Color("45634b"),Color("bd9c68"),Color("3988b5")][kind-4]
	var glass := Color("294653")
	var tall := kind in [4,7]
	var length := 4.7 if tall else 4.1
	custom_part(body,Vector3(0,.52,0),Vector3(1.8,.48,length),paint)
	match kind:
		4:
			custom_part(body,Vector3(0,1.22,.15),Vector3(1.78,1.0,3.7),paint)
			for side in [-1,1]:
				for i in 3:
					custom_part(body,Vector3(side*.9,1.35,-1.1+i*1.1),Vector3(.035,.5,.88),glass)
		5:
			custom_part(body,Vector3(0,.91,.15),Vector3(1.12,.38,1.45),glass)
			for side in [-1,1]:
				custom_part(body,Vector3(side*.76,.7,-.9),Vector3(.38,.25,2.1),paint)
				custom_part(body,Vector3(side*.6,.8,1.65),Vector3(.45,.45,.6),Color("555e67"))
			custom_part(body,Vector3(0,1.1,1.65),Vector3(1.9,.13,.5),paint)
		6:
			custom_part(body,Vector3(0,1.08,.25),Vector3(1.68,.75,2.6),paint)
			custom_part(body,Vector3(0,1.5,.25),Vector3(1.6,.12,2.5),Color("313b39"))
		7:
			custom_part(body,Vector3(0,1.22,.65),Vector3(1.78,1.1,2.8),paint)
			custom_part(body,Vector3(0,1.0,-1.25),Vector3(1.7,.7,1.15),glass)
		8:
			custom_part(body,Vector3(0,1.0,.3),Vector3(1.55,.62,1.9),paint)
			custom_part(body,Vector3(0,.97,-.68),Vector3(1.4,.38,.08),glass)
	if kind!=5:
		custom_part(body,Vector3(0,1.23,-1.35 if tall else -.95),Vector3(1.55,.48,.07),glass)
	for i in 4:
		var wheel := Node3D.new()
		wheel.name=["FrontL","FrontR","RearL","RearR"][i]
		wheel.position=Vector3(-.94 if i%2==0 else .94,.37,-length*.32 if i<2 else length*.32)
		root.add_child(wheel)
		var tire := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius=.37
		cylinder.bottom_radius=.37
		cylinder.height=.26
		cylinder.radial_segments=16
		var rubber := StandardMaterial3D.new()
		rubber.albedo_color=Color("22252a")
		cylinder.material=rubber
		tire.mesh=cylinder
		tire.rotation.z=PI*.5
		wheel.add_child(tire)
	return root
