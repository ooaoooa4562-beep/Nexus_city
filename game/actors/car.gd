extends CharacterBody3D
const Atlas = preload("res://world/atlas.gd")
const MODELS = [preload("res://assets/caldera.glb"),preload("res://assets/taxi.glb"),preload("res://assets/estate.glb"),preload("res://assets/patrol.glb")]
const NAMES := ["Caldera S","Lumen Taxi","Marée GT","Патруль 09"]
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

func setup(model: int, p: Vector3, yaw: float, ai_driver := false) -> void:
	position = p
	rotation.y = yaw
	kind = model
	autonomous = ai_driver
	rig = MODELS[kind].instantiate()
	add_child(rig)
	for key in ["FrontL","FrontR","RearL","RearR"]:
		wheels.append(rig.find_child(key,true,false))
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.91,1.08,4.33)
	col.shape = shape
	col.position.y = .68
	add_child(col)
	floor_snap_length = .35
	var origin := Vector3(roundf(p.x/Atlas.BLOCK)*Atlas.BLOCK,0,roundf(p.z/Atlas.BLOCK)*Atlas.BLOCK)
	for corner in [Vector3(3,0,3),Vector3(69,0,3),Vector3(69,0,69),Vector3(3,0,69)]:
		drive_line.append(origin+corner)
	next = 1

func tick(throttle: float, steer: float, brake: bool, dt: float, slick: bool) -> float:
	impact = maxf(impact-dt,0)
	var cap := lerpf(10,30,hp/100.0)
	if hp<=0: throttle=0
	var acceleration := 8.6 if throttle*speed>=0 else 18.0
	speed = move_toward(speed,maxf(throttle,0)*cap+minf(throttle,0)*8,dt*(acceleration if absf(throttle)>.05 else 3.4))
	if brake: speed = move_toward(speed,0,dt*22)
	wheel_turn = move_toward(wheel_turn,-steer*.56,dt*2.8)
	rotation.y += wheel_turn*clampf(speed/3.4,-2.9,2.9)*dt
	var front := -transform.basis.z
	var desired := front*speed
	var grip := 3.7 if slick else 7.2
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
			speed *= -.20
			velocity += n*2
			impact = .9
			break
	for i in wheels.size():
		wheels[i].rotate_x(-speed*dt/.38)
	rig.rotation.z = lerpf(rig.rotation.z,-steer*clampf(speed/160,-.07,.07),minf(1,dt*6))
	rig.rotation.x = lerpf(rig.rotation.x,.06 if hp<28 else 0.0,minf(1,dt*3))
	return hit

func traffic(dt: float, obstacles: Array, slick: bool) -> void:
	var dest := drive_line[next]
	if Vector2(position.x-dest.x,position.z-dest.z).length()<5:
		next=(next+1)%drive_line.size()
		dest=drive_line[next]
	var diff := dest-position
	var yaw := atan2(-diff.x,-diff.z)
	var turn := angle_difference(rotation.y,yaw)
	var blocked := false
	for other in obstacles:
		if other==self or not other.visible: continue
		var local := to_local(other.global_position)
		if local.z<0 and local.z>-(4.6+absf(speed)*.38) and absf(local.x)<1.7:
			blocked=true
			break
	if absf(turn)>.67 and absf(speed)<4 and not blocked: rotation.y=rotate_toward(rotation.y,yaw,dt*1.3)
	tick(0 if blocked else (.12 if absf(turn)>.60 else .32),clampf(-turn*1.8,-1,1),blocked,dt,slick)
