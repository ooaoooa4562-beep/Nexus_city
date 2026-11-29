extends CharacterBody3D
const Finish = preload("res://actors/finish.gd")
const Atlas = preload("res://world/atlas.gd")
const SKINS = [preload("res://assets/courier.glb"),preload("res://assets/resident.glb"),preload("res://assets/worker.glb"),preload("res://assets/officer.glb")]
var idle_phase := 0.0
var head: Node3D
var rig: Node3D
var limbs: Array[Node3D] = []
var pace := 0.0
var stagger := 0.0
var fright := 0.0
var gait := 1.0
var waypoint := 0
var circuit := PackedVector3Array()
var wait_time := 0.0
var role := 0

func setup(kind: int, p: Vector3) -> void:
	role = clampi(kind,0,SKINS.size()-1)
	position = p
	rig = SKINS[role].instantiate()
	add_child(rig)
	Finish.dress(rig)
	head = rig.find_child("Head",true,false)
	Finish.contact(self,.42,.34)
	for key in ["ArmL","ArmR","LegL","LegR"]:
		limbs.append(rig.find_child(key,true,false))
	var shape := CapsuleShape3D.new()
	shape.radius = .30
	shape.height = 1.69
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = .85
	add_child(col)
	floor_snap_length = .22
	var cell := Atlas.cell(p)
	var base := Vector3(cell.x*Atlas.BLOCK,0,cell.y*Atlas.BLOCK)
	for offset in [Vector3(9,0,10),Vector3(63,0,10),Vector3(63,0,63),Vector3(9,0,63)]:
		circuit.append(base+offset)
	waypoint = 0
	for i in circuit.size():
		if p.distance_squared_to(circuit[i])<p.distance_squared_to(circuit[waypoint]): waypoint=i
	gait = 1.0+fmod(absf(p.x+p.z),4)*.11

func walk(direction: Vector3, speed: float, dt: float, turn := true) -> void:
	var movement := direction.limit_length(1)*speed
	velocity.x = move_toward(velocity.x,movement.x,dt*25)
	velocity.z = move_toward(velocity.z,movement.z,dt*25)
	velocity.y = maxf(-24,velocity.y-20*dt)
	move_and_slide()
	if turn and direction.length_squared()>.01:
		rotation.y = lerp_angle(rotation.y,atan2(-direction.x,-direction.z),minf(1,dt*11))
	var moving := Vector2(velocity.x,velocity.z).length()
	pace += dt*(3+moving*2)
	for i in limbs.size():
		if is_instance_valid(limbs[i]):
			var swing: float = sin(pace)*minf(.70,moving*.16)*[1,-1,-1,1][i]
			limbs[i].rotation.x = lerpf(limbs[i].rotation.x,swing,minf(1.0,dt*12.0))
	idle_phase += dt
	rig.position.y = absf(cos(pace))*minf(.036,moving*.008) + sin(idle_phase*2.1)*.004
	if is_instance_valid(head):
		head.rotation.y = lerpf(head.rotation.y,sin(idle_phase*.8)*.16 if moving<.2 else 0.0,minf(1.0,dt*3.0))
	rig.rotation.z = move_toward(rig.rotation.z,-.48 if stagger>0 else 0.0,dt*3)

func ai(target: Vector3, wanted: bool, dt: float) -> void:
	stagger = maxf(0,stagger-dt)
	fright = maxf(0,fright-dt)
	wait_time -= dt
	if stagger>0 or wait_time>0:
		walk(Vector3.ZERO,0,dt)
		return
	if circuit.is_empty():
		walk(Vector3.ZERO,0.0,dt)
		return
	waypoint = posmod(waypoint,circuit.size())
	var dest := circuit[waypoint]
	var speed := gait
	if role==3 and wanted:
		var route := Atlas.route(Vector2(position.x,position.z),Vector2(target.x,target.z))
		dest = target
		if position.distance_to(target)>20:
			for i in range(1,route.size()):
				var v := Vector3(route[i].x,position.y,route[i].y)
				if v.distance_to(position)>3:
					dest = v
					break
		speed = 4.8
	elif fright>0:
		dest = position+(position-target).normalized()*9
		speed = 4.1
	elif Vector2(dest.x-position.x,dest.z-position.z).length()<1.5:
		waypoint = (waypoint+1)%circuit.size()
		wait_time = 2.4 if role==2 else .2
	var heading := dest-position
	heading.y = 0
	walk(heading.normalized(),speed,dt)
