extends CharacterBody3D
const Finish = preload("res://actors/finish.gd")
const Atlas = preload("res://world/atlas.gd")
const MODELS = [preload("res://assets/caldera.glb"),preload("res://assets/taxi.glb"),preload("res://assets/estate.glb"),preload("res://assets/patrol.glb")]
const NAMES := ["Caldera S","Lumen Taxi","Marée GT","Патруль 09"]
const TOP_SPEED := [32.0, 25.0, 36.0, 31.0]
const ACCELERATION := [9.4, 7.2, 11.0, 10.0]
const ROAD_GRIP := [7.4, 6.8, 8.2, 7.8]
var crush := Vector3.ZERO
var damage_yaw := 0.0
var rig: Node3D
var wheels: Array[Node3D] = []
var speed := 0.0
var hp := 100.0
var impact := 0.0
var occupied := false
var autonomous := false
var kind := 0
var wheel_turn := 0.0
var drive_line := PackedVector3Array()
var next := 0
var claimed := false
var chase_node := Vector3.ZERO
var route_time := 0.0
var body_skin: Node3D
var dashboard := MeshInstance3D.new()

func setup(model: int, p: Vector3, yaw: float, ai_driver := false) -> void:
	position = p
	rotation.y = yaw
	kind = clampi(model, 0, MODELS.size() - 1)
	autonomous = ai_driver
	rig = MODELS[kind].instantiate()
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

func tick(throttle: float, steer: float, brake: bool, dt: float, slick: bool) -> float:
	impact = maxf(impact-dt,0)
	var cap := lerpf(10.0, TOP_SPEED[kind], hp/100.0)
	if hp<=0: throttle=0
	var acceleration := ACCELERATION[kind] if throttle*speed>=0 else 18.0
	speed = move_toward(speed,maxf(throttle,0)*cap+minf(throttle,0)*8,dt*(acceleration if absf(throttle)>.05 else 3.4))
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
	move_and_slide()
	position = Atlas.clamp_world(position)
	var hit := 0.0
	for i in get_slide_collision_count():
		var crash := get_slide_collision(i)
		var n := crash.get_normal()
		var force := maxf(0,-desired.dot(n))
		if absf(n.y)<.6 and force>3.2 and impact<=0:
			hit = force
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
		next=(next+1)%drive_line.size()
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
	tick(0 if blocked else (.12 if absf(turn)>.60 else .32),clampf(-turn*1.8,-1,1),blocked,dt,slick)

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
